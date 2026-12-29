; ============================================================================
; hdgl_audio_dma.asm — Layer 7: the soundcard as the RF transport, polled.
;
; No interrupts anywhere: no IDT, no PIC/APIC, no MSI. The CPU reads the
; controller's position registers (HDA LPIB, AC'97 CIV/PICB) inside the
; substrate's tick loop and refills the ring behind the DMA engine.
;
;   PCI      config mechanism #1 (0xCF8/0xCFC), class 04:03 HDA, 04:01 AC'97
;   HDA      BAR0 MMIO (32- or 64-bit BAR, mapped by au_map_mmio with 2 MB
;            uncached pages if above the boot identity map), GCTL.CRST reset,
;            CORB/RIRB verbs, codec walk (AFG → DAC / ADC / pin complexes),
;            output stream 0: cyclic BDL, 48 kHz or 44.1 kHz, 16-bit stereo
;   AC'97    NAM (mixer) + NABM (bus master) I/O BARs, PCM-out box,
;            32-entry cyclic BDL, VRA rate, CIV/PICB position
;   PTT      serial modem-control: RTS+DTR up while transmitting
;
; The stream source is a generator: au_gen(rdi = dst, ecx = frames) writes
; ecx stereo 16-bit frames. au_play runs it for au_total frames.
;
; Memory (bare metal): 0x0C10000 DMA area (CORB, RIRB, BDLs, 16 KB ring),
; 0x0C40000 page-table pool for MMIO above the first GB.
; ============================================================================

AU_DMA      equ 0x0C10000
AU_CORB     equ AU_DMA + 0x0000          ; 256 × 4 B
AU_RIRB     equ AU_DMA + 0x0400          ; 256 × 8 B
AU_BDL      equ AU_DMA + 0x0C00          ; HDA: 4 × 16 B
AU_BDL97    equ AU_DMA + 0x1000          ; AC'97: 32 × 8 B
AU_RING     equ AU_DMA + 0x10000         ; 4 periods × 4096 B
AU_BDL_IN   equ AU_DMA + 0x0E00          ; HDA capture: 4 × 16 B
AU_RING_IN  equ AU_DMA + 0x20000         ; capture ring, 4 periods × 4096 B
AU_BDL97_IN equ AU_DMA + 0x1400          ; AC'97 PCM in: 32 × 8 B
AU_PT_POOL  equ 0x0C40000                ; 8 × 4 KB page tables
AU_PER      equ 4096                     ; bytes per period (1024 frames)
AU_NPER     equ 4
AU_RINGSZ   equ AU_PER*AU_NPER
AU_PERFR    equ AU_PER/4

; HDA registers
HDA_GCAP    equ 0x00
HDA_GCTL    equ 0x08
HDA_STATESTS equ 0x0E
HDA_CORBLBASE equ 0x40
HDA_CORBUBASE equ 0x44
HDA_CORBWP  equ 0x48
HDA_CORBRP  equ 0x4A
HDA_CORBCTL equ 0x4C
HDA_CORBSIZE equ 0x4E
HDA_RIRBLBASE equ 0x50
HDA_RIRBUBASE equ 0x54
HDA_RIRBWP  equ 0x58
HDA_RINTCNT equ 0x5A
HDA_RIRBCTL equ 0x5C
HDA_RIRBSTS equ 0x5D
HDA_RIRBSIZE equ 0x5E
; stream descriptor fields (offset from SD base)
SD_CTL      equ 0x00
SD_STS      equ 0x03
SD_LPIB     equ 0x04
SD_CBL      equ 0x08
SD_LVI      equ 0x0C
SD_FMT      equ 0x12
SD_BDPL     equ 0x18
SD_BDPU     equ 0x1C

section .text

; ── PCI config: eax = bus<<16 | dev<<11 | fn<<8 (bdf), ecx = register ───────
pci_rd32:
    push rdx
    or   eax, 0x80000000
    and  ecx, 0xFC
    or   eax, ecx
    mov  dx, 0xCF8
    HWOUT dx, eax
    mov  dx, 0xCFC
    HWIN eax, dx
    pop  rdx
    ret
pci_wr32:                                ; eax = bdf, ecx = reg, esi = value
    push rdx
    or   eax, 0x80000000
    and  ecx, 0xFC
    or   eax, ecx
    mov  dx, 0xCF8
    HWOUT dx, eax
    mov  eax, esi
    mov  dx, 0xCFC
    HWOUT dx, eax
    pop  rdx
    ret

; au_probe: first HDA (04:03) and first AC'97 (04:01) on buses 0..7
au_probe:
    push rbx
    push r12
    mov  dword [rel au_hda_bdf], -1
    mov  dword [rel au_ac97_bdf], -1
    mov  eax, 0x0403
    mov  ecx, 16
    mov  edx, [rel au_hda_n]             ; from this bdf (a display's own HDA comes first on some)
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    je   .a97
    mov  [rel au_hda_bdf], ebx
    xor  ecx, ecx
    call pci_rd32
    mov  [rel au_hda_id], eax
.a97:
    mov  eax, 0x0401
    mov  ecx, 16
    xor  edx, edx
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    je   .d
    mov  [rel au_ac97_bdf], ebx
    xor  ecx, ecx
    call pci_rd32
    mov  [rel au_ac97_id], eax
.d:
    pop  r12
    pop  rbx
    ret

; au_enable: eax = bdf → PCI command |= IO | MEM | bus master
au_enable:
    push rbx
    mov  ebx, eax
    mov  ecx, 4
    call pci_rd32
    or   eax, 7
    and  eax, 0xFFFF
    mov  esi, eax
    mov  eax, ebx
    mov  ecx, 4
    call pci_wr32
    pop  rbx
    ret

; au_map_mmio: rax = physical address. If its 1 GB region has no page
; directory yet, build one (2 MB pages, PCD|PWT) and reload CR3.
au_map_mmio:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  rsi, rax
    mov  rbx, cr3
    and  rbx, ~0xFFF                     ; PML4
    mov  rcx, rsi
    shr  rcx, 39
    and  ecx, 511
    mov  rax, [rbx + rcx*8]
    test al, 1
    jnz  .pdpt
    call au_pt_alloc
    or   rax, 3
    mov  [rbx + rcx*8], rax
.pdpt:
    and  rax, ~0xFFF
    mov  rbx, 0x000FFFFFFFFFF000
    and  rax, rbx
    mov  rbx, rax                        ; PDPT
    mov  rcx, rsi
    shr  rcx, 30
    and  ecx, 511
    test byte [rbx + rcx*8], 1
    jnz  .done                           ; already mapped (boot's first GB, …)
    call au_pt_alloc
    mov  rdi, rax
    mov  rdx, rsi
    shr  rdx, 30
    shl  rdx, 30                         ; 1 GB base
    or   rdx, 0x9B                       ; P | RW | PWT | PCD | PS (2 MB)
    xor  r8d, r8d
.pd:
    mov  [rdi + r8*8], rdx
    add  rdx, 0x200000
    inc  r8d
    cmp  r8d, 512
    jb   .pd
    or   rdi, 3
    mov  [rbx + rcx*8], rdi
    mov  rax, cr3
    mov  cr3, rax                        ; flush
.done:
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

au_pt_alloc:                             ; → rax = zeroed 4 KB page
    push rcx
    push rdi
    mov  eax, [rel au_pt_used]
    inc  dword [rel au_pt_used]
    shl  rax, 12
    add  rax, AU_PT_POOL
    mov  rdi, rax
    push rax
    mov  ecx, 512
    xor  eax, eax
    rep  stosq
    pop  rax
    pop  rdi
    pop  rcx
    ret

; ════════════════════════════════════════════════════════════════════════════
; Intel HDA
; ════════════════════════════════════════════════════════════════════════════

; hda_init: eax = 1 ok (controller reset, CORB/RIRB running, codec found)
hda_init:
    push rbx
    push r12
    mov  dword [rel au_hda_step], 0
    mov  dword [rel au_statests], 0
    mov  dword [rel au_codec_vid], 0
    mov  eax, [rel au_hda_bdf]
    call au_enable
    ; Intel chipset HD Audio (PCH): DMA is not snooped unless asked, so the
    ; controller would read stale CORB/BDL lines out of memory while ours sit
    ; in the CPU cache. Clear DEVC (0x78) bit 11 NSNPEN and TCSEL (0x44) 2:0,
    ; as the PCH datasheet says. QEMU snoops anyway.
    cmp  word [rel au_hda_id], 0x8086
    jne  .nointel
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x78
    call pci_rd32
    mov  esi, eax
    and  esi, ~(1 << 11)
    and  esi, 0xFFFF                     ; DEVS (upper half) written as 0
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x78
    call pci_wr32
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x44
    call pci_rd32
    mov  esi, eax
    and  esi, ~7
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x44
    call pci_wr32
.nointel:
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x10
    call pci_rd32
    mov  ebx, eax
    and  ebx, ~0xF
    xor  edx, edx
    and  eax, 6
    cmp  eax, 4                          ; 64-bit memory BAR
    jne  .b32
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x14
    call pci_rd32
    mov  edx, eax
    mov  byte [rel au_bar64], 1
.b32:
    shl  rdx, 32
    or   rbx, rdx
    mov  [rel au_bar], rbx
    mov  rax, rbx
    call au_map_mmio
    ; controller reset: CRST 0 → 1
    HWRMW and, 32, [rbx + HDA_GCTL], ~1
    mov  ecx, 1000000
.r0:
    HWTEST 32, [rbx + HDA_GCTL], 1
    jz   .r0d
    dec  ecx
    jnz  .r0
.r0d:
    HWRMW or, 32, [rbx + HDA_GCTL], 1
    mov  dword [rel au_hda_step], 1      ; 1: controller stays in reset
    mov  ecx, 1000000
.r1:
    HWTEST 32, [rbx + HDA_GCTL], 1
    jnz  .r1d
    dec  ecx
    jnz  .r1
    jmp  .fail
.r1d:
    mov  dword [rel au_hda_step], 2      ; 2: no codec announced itself
    mov  ecx, 4000000                    ; codecs announce themselves
.st:
    HWLDZX 16, eax, [rbx + HDA_STATESTS]
    test eax, eax
    jnz  .std
    dec  ecx
    jnz  .st
    jmp  .fail
.std:
    mov  ecx, 200000                     ; let every codec finish announcing
.st2:
    HWLDZX 16, eax, [rbx + HDA_STATESTS]
    dec  ecx
    jnz  .st2
    mov  [rel au_statests], eax
    bsf  eax, eax
    mov  [rel au_cad], eax
    HWLDZX 16, eax, [rbx + HDA_GCAP]
    mov  [rel au_gcap], eax
    shr  eax, 8
    and  eax, 15                         ; ISS
    shl  eax, 5
    add  eax, 0x80
    mov  [rel au_sd], eax                ; output stream 0 descriptor
    ; CORB
    HWST 8, [rbx + HDA_CORBCTL], 0
    mov  ecx, 100000
.cs:
    HWTEST 8, [rbx + HDA_CORBCTL], 2
    jz   .csd
    dec  ecx
    jnz  .cs
.csd:
    HWST 32, [rbx + HDA_CORBLBASE], AU_CORB
    HWST 32, [rbx + HDA_CORBUBASE], 0
    HWST 8, [rbx + HDA_CORBSIZE], 2    ; 256 entries
    HWST 16, [rbx + HDA_CORBRP], 0x8000
    mov  ecx, 1000
.cr:
    HWTEST 16, [rbx + HDA_CORBRP], 0x8000
    jnz  .crd
    dec  ecx
    jnz  .cr
.crd:
    HWST 16, [rbx + HDA_CORBRP], 0
    mov  ecx, 100000
.cr2:
    HWTEST 16, [rbx + HDA_CORBRP], 0x8000
    jz   .cr2d
    dec  ecx
    jnz  .cr2
.cr2d:
    HWST 16, [rbx + HDA_CORBWP], 0
    mov  dword [rel au_corbwp], 0
    ; RIRB
    HWST 8, [rbx + HDA_RIRBCTL], 0
    mov  ecx, 100000
.rs:
    HWTEST 8, [rbx + HDA_RIRBCTL], 2
    jz   .rsd
    dec  ecx
    jnz  .rs
.rsd:
    HWST 32, [rbx + HDA_RIRBLBASE], AU_RIRB
    HWST 32, [rbx + HDA_RIRBUBASE], 0
    HWST 8, [rbx + HDA_RIRBSIZE], 2
    HWST 16, [rbx + HDA_RIRBWP], 0x8000 ; reset write pointer
    HWST 16, [rbx + HDA_RINTCNT], 255
    mov  dword [rel au_rirbrp], 0
    HWST 8, [rbx + HDA_RIRBCTL], 2     ; DMA run (no interrupt enable)
    HWST 8, [rbx + HDA_CORBCTL], 2     ; DMA run
    ; codec: vendor id, function groups. Try each codec that announced
    ; itself until one answers with an audio function group.
    mov  dword [rel au_hda_step], 3      ; 3: codec does not answer verbs
    mov  r12d, [rel au_statests]
.cad:
    test r12d, r12d
    jz   .fail
    bsf  eax, r12d
    btr  r12d, eax
    mov  [rel au_cad], eax
    xor  esi, esi                        ; nid 0
    mov  edi, 0xF00
    mov  edx, 0x00                       ; parameter: vendor id
    call hda_verb
    mov  [rel au_codec_vid], eax
    cmp  eax, -1
    je   .cad
    mov  dword [rel au_hda_step], 4      ; 4: codec has no audio function group
    call hda_walk
    cmp  dword [rel au_afg], 0
    je   .cad
    mov  dword [rel au_hda_step], 0
    call hda_walk
    cmp  dword [rel au_opin], 0          ; no way out but a screen's: the next codec
    je   .cad
    mov  eax, 1
    pop  r12
    pop  rbx
    ret
.fail:
    xor  eax, eax
    pop  r12
    pop  rbx
    ret

; hda_verb: esi = nid, edi = 12-bit verb (or 4-bit verb << 8 for 16-bit
; payloads: pass edi = verb4 << 8 and edx = 16-bit payload), edx = payload.
; → eax = response, or -1 on timeout
hda_verb:
    push rbx
    push rcx
    push r8
    mov  rbx, [rel au_bar]
    mov  eax, [rel au_cad]
    shl  eax, 28
    mov  ecx, esi
    shl  ecx, 20
    or   eax, ecx
    mov  ecx, edi
    shl  ecx, 8
    or   eax, ecx
    or   eax, edx
    mov  ecx, [rel au_corbwp]
    inc  ecx
    and  ecx, 255
    mov  [rel au_corbwp], ecx
    mov  r8d, AU_CORB
    mov  [r8 + rcx*4], eax
    clflush [r8 + rcx*4]
    mfence
    HWST 16, [rbx + HDA_CORBWP], cx
    mov  ecx, 4000000
.w:
    HWLDZX 16, eax, [rbx + HDA_RIRBWP]
    and  eax, 255
    cmp  eax, [rel au_rirbrp]
    jne  .got
    dec  ecx
    jnz  .w
    mov  eax, -1
    jmp  .x
.got:
    mov  ecx, [rel au_rirbrp]
    inc  ecx
    and  ecx, 255
    mov  [rel au_rirbrp], ecx
    mov  r8d, AU_RIRB
    clflush [r8 + rcx*8]
    mfence
    mov  eax, [r8 + rcx*8]
    HWST 8, [rbx + HDA_RIRBSTS], 5     ; clear, so the response count restarts
.x:
    pop  r8
    pop  rcx
    pop  rbx
    ret

hda_param:                               ; esi = nid, edx = parameter → eax
    mov  edi, 0xF00
    jmp  hda_verb

; hda_walk: find the audio function group, DAC, ADC, output and input pins
hda_walk:
    push rbx
    push r12
    push r13
    push r14
    mov  dword [rel au_afg], 0
    mov  dword [rel au_dac], 0
    mov  dword [rel au_adc], 0
    mov  dword [rel au_opin], 0
    mov  dword [rel au_ipin], 0
    xor  esi, esi
    mov  edx, 0x04                       ; subordinate node count
    call hda_param
    mov  r12d, eax
    shr  r12d, 16
    and  r12d, 0xFF                      ; first FG
    movzx r13d, al                       ; count
.fg:
    test r13d, r13d
    jz   .x
    mov  esi, r12d
    mov  edx, 0x05                       ; function group type
    call hda_param
    and  eax, 0xFF
    cmp  eax, 1                          ; audio FG
    je   .afg
    inc  r12d
    dec  r13d
    jmp  .fg
.afg:
    mov  [rel au_afg], r12d
    mov  dword [rel au_ipin_pick], 0
    mov  esi, r12d
    mov  edi, 0x705                      ; power D0
    xor  edx, edx
    call hda_verb
    mov  esi, r12d
    mov  edx, 0x04
    call hda_param
    mov  r13d, eax
    shr  r13d, 16
    and  r13d, 0xFF                      ; first widget
    movzx r14d, al                       ; widget count
    mov  [rel au_wfirst], r13d
    mov  [rel au_wcount], r14d
.wg:
    test r14d, r14d
    jz   .x
    mov  esi, r13d
    mov  edx, 0x09                       ; audio widget caps
    call hda_param
    mov  ebx, eax
    shr  ebx, 20
    and  ebx, 15                         ; widget type
    cmp  ebx, 0
    jne  .n0
    cmp  dword [rel au_dac], 0
    jne  .nx
    mov  [rel au_dac], r13d
    jmp  .nx
.n0:
    cmp  ebx, 1
    jne  .n1
    cmp  dword [rel au_adc], 0
    jne  .nx
    mov  [rel au_adc], r13d
    jmp  .nx
.n1:
    cmp  ebx, 4
    jne  .nx
    mov  esi, r13d
    mov  edx, 0x0C                       ; pin caps
    call hda_param
    test eax, 1 << 4                     ; output capable
    jz   .pi
    test eax, (1 << 7) | (1 << 24)       ; HDMI or DisplayPort: a screen's, not a speaker's
    jnz  .pi
    cmp  dword [rel au_opin], 0
    jne  .pi
    mov  [rel au_opin], r13d
    jmp  .nx
.pi:
    test eax, 1 << 5                     ; input capable
    jz   .nx
    cmp  dword [rel au_ipin], 0
    jne  .nx
    mov  [rel au_ipin], r13d
.nx:
    inc  r13d
    dec  r14d
    jmp  .wg
.x:
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; hda_out_gain: esi = nid → eax = output amp offset (0 dB step). A widget
; without its own amp caps (param 0x12 = 0) uses the function group's.
hda_out_gain:
    push rsi
    mov  edx, 0x12
    call hda_param
    test eax, eax
    jnz  .g
    mov  esi, [rel au_afg]
    mov  edx, 0x12
    call hda_param
.g:
    and  eax, 0x7F
    pop  rsi
    ret

; hda_fmt: au_rate → SDnFMT / converter format word (16-bit, 2 channels)
hda_fmt:
    mov  eax, 0x0011                     ; 48 kHz base, 16 bits, 2 ch
    cmp  dword [rel au_rate], 44100
    jne  .x
    mov  eax, 0x4011                     ; 44.1 kHz base
.x:
    ret

; hda_start: program DAC + pin, stream 0 with a 4-entry cyclic BDL, RUN
hda_start:
    push rbx
    push r12
    mov  rbx, [rel au_bar]
    mov  r12d, [rel au_sd]
    add  r12, rbx                        ; SD base
    ; converter: stream tag 1, channel 0; format; power; amp unmute
    mov  esi, [rel au_dac]
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, [rel au_dac]
    mov  edi, 0x706
    mov  edx, 0x10
    call hda_verb
    call hda_fmt
    mov  edx, eax
    mov  esi, [rel au_dac]
    mov  edi, 0x200                      ; set converter format (4-bit verb 2)
    call hda_verb
    mov  esi, [rel au_dac]
    call hda_out_gain                    ; output amp caps → 0 dB offset
    mov  edx, eax
    or   edx, 0xB000                     ; output, left + right, unmuted
    mov  esi, [rel au_dac]
    mov  edi, 0x300
    call hda_verb
    mov  esi, [rel au_opin]
    test esi, esi
    jz   .nopin
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, [rel au_opin]
    mov  edi, 0x707                      ; pin control: out enable
    mov  edx, 0x40
    call hda_verb
    mov  esi, [rel au_opin]
    mov  edx, 0x09
    call hda_param
    test eax, 1 << 2                     ; pin has its own output amp?
    jz   .nopin
    mov  esi, [rel au_opin]
    call hda_out_gain
    mov  edx, eax
    or   edx, 0xB000
    mov  esi, [rel au_opin]
    mov  edi, 0x300
    call hda_verb
.nopin:
    call hda_all_out                     ; and every way out the codec names
    ; stream reset
    HWLD 32, eax, [r12 + SD_CTL]
    and  eax, 0x00FFFFFF
    or   eax, 1
    HWST 32, [r12 + SD_CTL], eax
    mov  ecx, 1000000
.s1:
    HWTEST 8, [r12 + SD_CTL], 1
    jnz  .s1d
    dec  ecx
    jnz  .s1
.s1d:
    HWLD 32, eax, [r12 + SD_CTL]
    and  eax, 0x00FFFFFE
    HWST 32, [r12 + SD_CTL], eax
    mov  ecx, 1000000
.s0:
    HWTEST 8, [r12 + SD_CTL], 1
    jz   .s0d
    dec  ecx
    jnz  .s0
.s0d:
    ; BDL: 4 periods, each one entry
    mov  rdi, AU_BDL
    xor  ecx, ecx
.bd:
    mov  eax, ecx
    imul eax, AU_PER
    add  eax, AU_RING
    mov  [rdi], rax
    mov  dword [rdi + 8], AU_PER
    mov  dword [rdi + 12], 0             ; no IOC: nothing interrupts
    add  rdi, 16
    inc  ecx
    cmp  ecx, AU_NPER
    jb   .bd
    HWST 32, [r12 + SD_BDPL], AU_BDL
    HWST 32, [r12 + SD_BDPU], 0
    HWST 32, [r12 + SD_CBL], AU_RINGSZ
    HWST 16, [r12 + SD_LVI], AU_NPER - 1
    call hda_fmt
    HWST 16, [r12 + SD_FMT], ax
    ; CTL is written as one dword (some controllers, QEMU's among them,
    ; decode only whole registers): stream tag 1 in bits 23:20, status
    ; bits 28:26 written 1 to clear them, then RUN.
    HWLD 32, eax, [r12 + SD_CTL]
    and  eax, 0x000FFFFC
    or   eax, 0x1C100000
    HWST 32, [r12 + SD_CTL], eax
    or   eax, 2
    and  eax, 0x00FFFFFF
    HWST 32, [r12 + SD_CTL], eax
    pop  r12
    pop  rbx
    ret

; hda_all_out: the codec as it describes itself, every way out at once. Each
; widget of the audio group powered; every DAC on stream 1 in the one format,
; so whichever the codec wires to the speaker carries it; mixers' and
; selectors' amps open on every input; every pin whose configuration says it
; is wired (not "no connection") and is a line out, speaker or headphone:
; out enabled (headphone drive where it has it), its amp open, its external
; amplifier on (EAPD: a laptop's speakers stay silent without it).
hda_all_out:
    push rbx
    push r12
    push r13
    push r14
    mov  r12d, [rel au_wfirst]
    mov  r13d, [rel au_wcount]
.w: test r13d, r13d
    jz   .x
    mov  esi, r12d
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  edx, 0x09
    call hda_param
    mov  ebx, eax
    shr  ebx, 20
    and  ebx, 15
    cmp  ebx, 0
    jne  .mx
    mov  edi, 0x706                      ; a DAC: stream 1, channel 0
    mov  edx, 0x10
    call hda_verb
    call hda_fmt
    mov  edx, eax
    mov  edi, 0x200
    call hda_verb
    jmp  .oa
.mx:cmp  ebx, 2                          ; a mixer or selector: every input open
    je   .in
    cmp  ebx, 3
    jne  .pin
.in:mov  edx, 0x0E                       ; its connection list's length
    call hda_param
    and  eax, 0x7F
    mov  r14d, eax
    mov  edx, 0x0D                       ; input amp caps
    call hda_param
    test eax, eax
    jnz  .ic
    push rsi
    mov  esi, [rel au_afg]
    call hda_param
    pop  rsi
.ic:and  eax, 0x7F
    mov  ebx, eax
.ii:test r14d, r14d
    jz   .oa
    dec  r14d
    mov  edx, r14d
    shl  edx, 8
    or   edx, ebx
    or   edx, 0x7000                     ; input, left + right, unmuted
    mov  edi, 0x300
    call hda_verb
    jmp  .ii
.pin:
    cmp  ebx, 4
    jne  .nx
    mov  edi, 0xF1C                      ; its configuration default
    xor  edx, edx
    call hda_verb
    mov  ebx, eax
    shr  eax, 30
    cmp  eax, 1                          ; no physical connection
    je   .nx
    shr  ebx, 20
    and  ebx, 15                         ; 0 line out, 1 speaker, 2 headphone
    cmp  ebx, 2
    ja   .nx
    mov  edx, 0x0C
    call hda_param
    test eax, 1 << 4
    jz   .nx
    mov  r14d, eax
    mov  edx, 0x40                       ; out enabled
    test r14d, 1 << 3
    jz   .po
    cmp  ebx, 2
    jne  .po
    or   edx, 0x80                       ; headphone drive
.po:mov  edi, 0x707
    call hda_verb
    test r14d, 1 << 16                   ; EAPD: the external amplifier on
    jz   .oa
    mov  edi, 0x70C
    mov  edx, 2
    call hda_verb
.oa:mov  edx, 0x09                       ; its own output amp, if any, open
    call hda_param
    test eax, 1 << 2
    jz   .nx
    call hda_out_gain
    mov  edx, eax
    or   edx, 0xB000
    mov  edi, 0x300
    call hda_verb
.nx:inc  r12d
    dec  r13d
    jmp  .w
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

hda_stop:
    mov  rax, [rel au_bar]
    mov  ecx, [rel au_sd]
    add  rax, rcx
    HWLD 32, ecx, [rax + SD_CTL]
    and  ecx, 0x00FFFFFD
    HWST 32, [rax + SD_CTL], ecx
    ret

hda_pos:                                 ; → eax = LPIB (bytes into the ring)
    ; real Intel parts can return a passing value mid-update: read until
    ; two reads agree and the value lies inside the ring
    push rdx
    push r8
    mov  rax, [rel au_bar]
    mov  ecx, [rel au_sd]
    lea  r8, [rax + rcx + SD_LPIB]
    mov  ecx, 64
.again:
    HWLD 32, eax, [r8]
    HWLD 32, edx, [r8]
    cmp  eax, edx
    jne  .n
    cmp  eax, AU_RINGSZ
    jb   .ok
.n: dec  ecx
    jnz  .again
    xor  eax, eax
.ok:
    pop  r8
    pop  rdx
    ret

; ════════════════════════════════════════════════════════════════════════════
; capture (line-in / mic → ADC → DMA ring), polled like playback.
; The samples the ADC writes are handed to [au_rx] as they arrive.
; ════════════════════════════════════════════════════════════════════════════

; hda_pick_in: the input pin to record from: a connected Line In jack first,
; then a Mic jack, else the first input-capable pin (pin default config,
; verb 0xF1C: device bits 23:20, connectivity bits 31:30, 01 = none).
hda_pick_in:
    push rbx
    push r12
    push r13
    mov  r12d, [rel au_wfirst]
    mov  r13d, [rel au_wcount]
    xor  ebx, ebx                        ; best score
.w:
    test r13d, r13d
    jz   .d
    mov  esi, r12d
    mov  edx, 0x09
    call hda_param
    shr  eax, 20
    and  eax, 15
    cmp  eax, 4                          ; pin
    jne  .n
    mov  esi, r12d
    mov  edx, 0x0C
    call hda_param
    test eax, 1 << 5                     ; input capable
    jz   .n
    mov  esi, r12d
    mov  edi, 0xF1C
    xor  edx, edx
    call hda_verb
    mov  ecx, eax
    shr  ecx, 30
    cmp  ecx, 1                          ; no physical connection
    je   .n
    ; score: line in 6, mic 4 (8 when `mic` was asked for), other 2;
    ; +1 for a rear-panel jack (location bits 27:24 = 1)
    mov  edx, eax
    shr  edx, 24
    and  edx, 15
    cmp  edx, 1
    sete dl
    movzx edx, dl
    shr  eax, 20
    and  eax, 15
    mov  ecx, 2
    cmp  eax, 0xA                        ; mic
    jne  .l
    mov  ecx, 4
    cmp  byte [rel au_in_mic], 0
    je   .l
    mov  ecx, 8
.l:
    cmp  eax, 8                          ; line in
    jne  .s
    mov  ecx, 6
.s:
    add  ecx, edx
    cmp  ecx, ebx
    jbe  .n
    mov  ebx, ecx
    mov  [rel au_ipin_pick], r12d
    mov  [rel au_ipin_kind], eax
.n:
    inc  r12d
    dec  r13d
    jmp  .w
.d:
    cmp  dword [rel au_ipin_pick], 0
    jne  .x
    mov  eax, [rel au_ipin]
    mov  [rel au_ipin_pick], eax
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret

; hda_conn_index: esi = widget, edx = nid → eax = index in its connection
; list, or -1 (short-form lists, 4 entries per 0xF02 response)
hda_conn_index:
    push rbx
    push r12
    push r13
    push r14
    mov  r12d, esi
    mov  r13d, edx
    mov  edx, 0x0E
    call hda_param
    and  eax, 0x7F
    mov  r14d, eax                       ; list length
    xor  ebx, ebx
.e:
    cmp  ebx, r14d
    jae  .no
    mov  esi, r12d
    mov  edi, 0xF02
    mov  edx, ebx
    and  edx, ~3
    call hda_verb
    mov  ecx, ebx
    and  ecx, 3
    shl  ecx, 3
    shr  eax, cl
    and  eax, 0xFF
    cmp  eax, r13d
    je   .y
    inc  ebx
    jmp  .e
.y:
    mov  eax, ebx
    jmp  .x
.no:
    mov  eax, -1
.x:
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; hda_route_in: connect au_adc to au_ipin_pick, directly or through one
; selector/mixer widget in the ADC's list; unmute input amps on the way
hda_route_in:
    push rbx
    push r12
    push r13
    mov  dword [rel au_rec_mixer], 0
    mov  esi, [rel au_adc]
    mov  edx, [rel au_ipin_pick]
    call hda_conn_index
    cmp  eax, -1
    je   .via
    mov  ebx, eax
    mov  esi, [rel au_adc]
    mov  edi, 0x701                      ; select it
    mov  edx, ebx
    call hda_verb
    mov  esi, [rel au_adc]
    mov  edx, ebx
    call hda_in_unmute
    jmp  .x
.via:
    ; each entry of the ADC's list: a widget that itself lists the pin
    mov  esi, [rel au_adc]
    mov  edx, 0x0E
    call hda_param
    and  eax, 0x7F
    mov  r13d, eax
    xor  r12d, r12d
.e:
    cmp  r12d, r13d
    jae  .x
    mov  esi, [rel au_adc]
    mov  edi, 0xF02
    mov  edx, r12d
    and  edx, ~3
    call hda_verb
    mov  ecx, r12d
    and  ecx, 3
    shl  ecx, 3
    shr  eax, cl
    and  eax, 0xFF
    mov  ebx, eax                        ; candidate widget
    mov  esi, ebx
    mov  edx, [rel au_ipin_pick]
    call hda_conn_index
    cmp  eax, -1
    jne  .found
    inc  r12d
    jmp  .e
.found:
    mov  [rel au_rec_mixer], ebx
    push rax
    mov  esi, ebx                        ; power the middle widget
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, ebx                        ; selector: pick the pin
    mov  edi, 0x701
    mov  edx, [rsp]
    call hda_verb
    mov  esi, ebx                        ; mixer: unmute the pin's input
    pop  rdx
    call hda_in_unmute
    mov  esi, ebx                        ; its output amp, if any
    call hda_out_gain
    mov  edx, eax
    or   edx, 0xB000
    mov  esi, ebx
    mov  edi, 0x300
    call hda_verb
    mov  esi, [rel au_adc]               ; ADC: pick the middle widget
    mov  edi, 0x701
    mov  edx, r12d
    call hda_verb
    mov  esi, [rel au_adc]
    mov  edx, r12d
    call hda_in_unmute
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret

; hda_in_unmute: esi = widget, edx = input index → input amp unmuted at its
; 0 dB step (input amp caps, param 0x0D; the function group's if none)
hda_in_unmute:
    push rbx
    push r12
    mov  r12d, esi
    mov  ebx, edx
    mov  edx, 0x0D
    call hda_param
    test eax, eax
    jnz  .g
    mov  esi, [rel au_afg]
    mov  edx, 0x0D
    call hda_param
.g:
    and  eax, 0x7F                       ; 0 dB offset
    mov  edx, ebx
    shl  edx, 8
    or   edx, eax
    or   edx, 0x7000                     ; input, left + right, unmuted
    mov  esi, r12d
    mov  edi, 0x300
    call hda_verb
    pop  r12
    pop  rbx
    ret

; hda_rec_start: ADC + input pin, input stream 0, 4-entry cyclic BDL, RUN
hda_rec_start:
    push rbx
    push r12
    mov  rbx, [rel au_bar]
    mov  eax, [rel au_gcap]
    shr  eax, 8
    and  eax, 15                         ; input streams
    test eax, eax
    jz   .none
    mov  dword [rel au_isd], 0x80        ; input stream 0
    mov  r12d, 0x80
    add  r12, rbx
    cmp  dword [rel au_adc], 0
    je   .none
    call hda_pick_in
    mov  esi, [rel au_adc]
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, [rel au_adc]
    mov  edi, 0x706                      ; stream tag 2, channel 0
    mov  edx, 0x20
    call hda_verb
    call hda_fmt
    mov  edx, eax
    mov  esi, [rel au_adc]
    mov  edi, 0x200
    call hda_verb
    mov  esi, [rel au_ipin_pick]
    test esi, esi
    jz   .route
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, [rel au_ipin_pick]
    mov  edi, 0x707                      ; pin control: input enable, no VREF
    mov  edx, 0x20                       ;   (the other machine drives the line)
    call hda_verb
    mov  esi, [rel au_ipin_pick]
    mov  edx, 0x09
    call hda_param
    test eax, 1 << 1                     ; pin has its own input amp?
    jz   .route
    mov  esi, [rel au_ipin_pick]
    xor  edx, edx
    call hda_in_unmute
.route:
    call hda_route_in
    ; stream reset
    HWLD 32, eax, [r12 + SD_CTL]
    and  eax, 0x00FFFFFF
    or   eax, 1
    HWST 32, [r12 + SD_CTL], eax
    mov  ecx, 1000000
.s1:
    HWTEST 8, [r12 + SD_CTL], 1
    jnz  .s1d
    dec  ecx
    jnz  .s1
.s1d:
    HWLD 32, eax, [r12 + SD_CTL]
    and  eax, 0x00FFFFFE
    HWST 32, [r12 + SD_CTL], eax
    mov  ecx, 1000000
.s0:
    HWTEST 8, [r12 + SD_CTL], 1
    jz   .s0d
    dec  ecx
    jnz  .s0
.s0d:
    mov  rdi, AU_BDL_IN
    xor  ecx, ecx
.bd:
    mov  eax, ecx
    imul eax, AU_PER
    add  eax, AU_RING_IN
    mov  [rdi], rax
    mov  dword [rdi + 8], AU_PER
    mov  dword [rdi + 12], 0
    add  rdi, 16
    inc  ecx
    cmp  ecx, AU_NPER
    jb   .bd
    HWST 32, [r12 + SD_BDPL], AU_BDL_IN
    HWST 32, [r12 + SD_BDPU], 0
    HWST 32, [r12 + SD_CBL], AU_RINGSZ
    HWST 16, [r12 + SD_LVI], AU_NPER - 1
    call hda_fmt
    HWST 16, [r12 + SD_FMT], ax
    HWLD 32, eax, [r12 + SD_CTL]
    and  eax, 0x000FFFFC
    or   eax, 0x1C200000                 ; stream tag 2, clear status
    HWST 32, [r12 + SD_CTL], eax
    or   eax, 2
    and  eax, 0x00FFFFFF
    HWST 32, [r12 + SD_CTL], eax
    mov  eax, 1
    pop  r12
    pop  rbx
    ret
.none:
    xor  eax, eax
    pop  r12
    pop  rbx
    ret

hda_rec_stop:
    mov  rax, [rel au_bar]
    mov  ecx, [rel au_isd]
    add  rax, rcx
    HWLD 32, ecx, [rax + SD_CTL]
    and  ecx, 0x00FFFFFD
    HWST 32, [rax + SD_CTL], ecx
    ret

hda_rec_pos:                             ; → eax = LPIB of the capture stream
    ; real Intel parts can return a passing value mid-update: read until
    ; two reads agree and the value lies inside the ring
    push rdx
    push r8
    mov  rax, [rel au_bar]
    mov  ecx, [rel au_isd]
    lea  r8, [rax + rcx + SD_LPIB]
    mov  ecx, 64
.again:
    HWLD 32, eax, [r8]
    HWLD 32, edx, [r8]
    cmp  eax, edx
    jne  .n
    cmp  eax, AU_RINGSZ
    jb   .ok
.n: dec  ecx
    jnz  .again
    xor  eax, eax
.ok:
    pop  r8
    pop  rdx
    ret

; AC'97 capture: PCM In box (NABM + 0x00), record select line in, gain 0 dB
ac97_rec_start:
    push rbx
    mov  dword [rel au_ipin_pick], 0
    mov  dword [rel au_ipin_kind], 8     ; the codec's LINE IN
    mov  edx, [rel au_nam]
    add  edx, 0x1A                       ; record select: line in, both sides
    mov  ax, 0x0404
    cmp  byte [rel au_in_mic], 0
    je   .rs
    xor  eax, eax                        ; `mic`: record select 0 = mic
    mov  dword [rel au_ipin_kind], 0xA
.rs:
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x1C                       ; record gain, unmuted
    mov  ax, 0x0808
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x0E                       ; mic volume unmuted (some codecs feed
    mov  ax, 0x0008                      ;   capture only from mic)
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x10                       ; line in volume 0 dB, unmuted
    mov  ax, 0x0808
    HWOUT dx, ax
    cmp  dword [rel au_rate], 44100
    jne  .r
    mov  edx, [rel au_nam]
    add  edx, 0x32                       ; PCM ADC rate (VRA set by ac97_init)
    mov  ax, 44100
    HWOUT dx, ax
.r:
    ; reset the PCM In box, 32-entry BDL over the 4-period ring
    mov  edx, [rel au_nabm]
    add  edx, 0x0B
    mov  al, 2
    HWOUT dx, al
    mov  ecx, 100000
.rw:
    HWIN al, dx
    test al, 2
    jz   .rd
    dec  ecx
    jnz  .rw
.rd:
    mov  rdi, AU_BDL97_IN
    xor  ecx, ecx
.bd:
    mov  eax, ecx
    and  eax, AU_NPER - 1
    imul eax, AU_PER
    add  eax, AU_RING_IN
    mov  [rdi], eax
    mov  dword [rdi + 4], AU_PER / 2     ; samples (16-bit units), no IOC
    add  rdi, 8
    inc  ecx
    cmp  ecx, 32
    jb   .bd
    mov  edx, [rel au_nabm]
    mov  eax, AU_BDL97_IN
    HWOUT dx, eax
    add  edx, 5                          ; LVI
    mov  al, 31
    HWOUT dx, al
    mov  edx, [rel au_nabm]
    add  edx, 0x0B
    mov  al, 1                           ; run
    HWOUT dx, al
    mov  eax, 1
    pop  rbx
    ret

ac97_rec_stop:
    mov  edx, [rel au_nabm]
    add  edx, 0x0B
    xor  eax, eax
    HWOUT dx, al
    ret

ac97_rec_pos:                            ; → eax = bytes into the 4-period ring
    push rbx
.again:
    mov  edx, [rel au_nabm]
    add  edx, 4                          ; CIV
    HWIN al, dx
    movzx ebx, al
    mov  edx, [rel au_nabm]
    add  edx, 8                          ; PICB (samples left in this entry)
    HWIN ax, dx
    movzx ecx, ax
    mov  edx, [rel au_nabm]
    add  edx, 4
    HWIN al, dx
    movzx eax, al
    cmp  eax, ebx
    jne  .again                          ; CIV moved under us: read again
    push rax                             ; keep the last valid index ahead of
    add  eax, 30                         ;   the engine, so capture never halts
    and  eax, 31
    mov  edx, [rel au_nabm]
    add  edx, 5
    HWOUT dx, al
    pop  rax
    and  ebx, AU_NPER - 1
    imul ebx, AU_PER
    mov  eax, AU_PER / 2
    sub  eax, ecx
    shl  eax, 1
    add  eax, ebx
    and  eax, AU_RINGSZ - 1
    pop  rbx
    ret

; au_record: capture until [au_rx_done] says so or au_rec_limit frames.
; Every stretch the ADC has written goes to [au_rx] (rsi, ecx = frames).
; Polled inside the lattice tick, like au_play. eax = 1 if it ran.
au_record:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  qword [rel au_rec_frames], 0
    mov  dword [rel au_peak], 0
    cmp  dword [rel au_card], 2
    je   .s97
    call hda_rec_start
    jmp  .st
.s97:
    call ac97_rec_start
.st:
    test eax, eax
    jz   .out
    mov  dword [rel au_rec_last], 0
    mov  dword [rel au_rec_kicks], 0
    call hw_rdtsc                       ; time through the one gate
    shl  rdx, 32
    or   rax, rdx
    mov  [rel au_wd_t], rax              ; time of the last progress
    mov  rcx, [rel au_rec_frames]
    mov  [rel au_wd_f], rcx
.loop:
    lea  rdi, [rel sub_lattice]
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    OVTICK
    call au_rec_poll
    ; watchdog: a capture stream that stops moving (seen on QEMU's dsound
    ; input, second listen of a boot) is restarted once, then given up on,
    ; instead of waiting forever
    call hw_rdtsc                       ; time through the one gate
    shl  rdx, 32
    or   rax, rdx
    mov  rcx, [rel au_rec_frames]
    cmp  rcx, [rel au_wd_f]
    je   .still
    mov  [rel au_wd_f], rcx
    mov  [rel au_wd_t], rax
    jmp  .chk
.still:
    sub  rax, [rel au_wd_t]
    mov  rcx, 1 << 33                    ; a few seconds of TSC
    cmp  rax, rcx
    jb   .chk
    inc  dword [rel au_rec_kicks]
    cmp  dword [rel au_rec_kicks], 2
    jae  .dead
    lea  rsi, [rel au_m_kick]
    call sub_puts
    cmp  dword [rel au_card], 2
    je   .k97
    call hda_rec_stop
    call hda_rec_start
    jmp  .kd
.k97:
    call ac97_rec_stop
    call ac97_rec_start
.kd:
    mov  dword [rel au_rec_last], 0
    call hw_rdtsc                       ; time through the one gate
    shl  rdx, 32
    or   rax, rdx
    mov  [rel au_wd_t], rax
    jmp  .chk
.dead:
    lea  rsi, [rel au_m_dead]
    call sub_puts
    jmp  .stop
.chk:
    mov  rax, [rel au_rx_done]
    test rax, rax
    jz   .lim
    call rax
    test eax, eax
    jnz  .stop
.lim:
    mov  rax, [rel au_rec_limit]
    test rax, rax
    jz   .loop
    cmp  [rel au_rec_frames], rax
    jb   .loop
.stop:
    cmp  dword [rel au_card], 2
    je   .x97
    call hda_rec_stop
    jmp  .ok
.x97:
    call ac97_rec_stop
.ok:
    mov  eax, 1
.out:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; au_rec_poll: one look at the capture position; hands what the ADC wrote
; since the last look to au_rec_hand. Also called from au_play (duplex).
au_rec_poll:
    push r14
    push r15
    mov  r14d, [rel au_rec_last]
    cmp  dword [rel au_card], 2
    je   .p97
    call hda_rec_pos
    jmp  .pos
.p97:
    call ac97_rec_pos
.pos:
    and  eax, ~3
    mov  r15d, eax
    cmp  eax, r14d
    je   .x
    jb   .wrap
    mov  ecx, eax
    sub  ecx, r14d
    lea  rsi, [r14 + AU_RING_IN]
    call au_rec_hand
    jmp  .moved
.wrap:
    mov  ecx, AU_RINGSZ                  ; r14 .. end, then 0 .. eax
    sub  ecx, r14d
    lea  rsi, [r14 + AU_RING_IN]
    call au_rec_hand
    mov  ecx, r15d
    mov  rsi, AU_RING_IN
    call au_rec_hand
.moved:
    mov  [rel au_rec_last], r15d
.x:
    pop  r15
    pop  r14
    ret

; au_rec_hand: rsi = bytes, ecx = byte count → peak, frame count, [au_rx]
au_rec_hand:
    test ecx, ecx
    jz   .x
    shr  ecx, 2                          ; frames
    add  [rel au_rec_frames], rcx
    push rsi
    push rcx
.pk:
    movsx eax, word [rsi]
    cdq
    xor  eax, edx
    sub  eax, edx
    cmp  eax, [rel au_peak]
    jbe  .pn
    mov  [rel au_peak], eax
.pn:
    add  rsi, 4
    dec  ecx
    jnz  .pk
    pop  rcx
    pop  rsi
    mov  rax, [rel au_rx]
    test rax, rax
    jz   .x
    call rax
.x:
    ret

; ════════════════════════════════════════════════════════════════════════════
; AC'97
; ════════════════════════════════════════════════════════════════════════════
ac97_init:
    push rbx
    mov  eax, [rel au_ac97_bdf]
    call au_enable
    mov  eax, [rel au_ac97_bdf]
    mov  ecx, 0x10
    call pci_rd32
    and  eax, ~3
    mov  [rel au_nam], eax
    mov  eax, [rel au_ac97_bdf]
    mov  ecx, 0x14
    call pci_rd32
    and  eax, ~3
    mov  [rel au_nabm], eax
    ; cold reset via global control, then codec register reset
    mov  edx, [rel au_nabm]
    add  edx, 0x2C
    mov  eax, 2
    HWOUT dx, eax
    mov  ecx, 100000
.w:
    mov  edx, [rel au_nabm]
    add  edx, 0x30                       ; global status: primary codec ready
    HWIN eax, dx
    test eax, 1 << 8
    jnz  .rdy
    dec  ecx
    jnz  .w
.rdy:
    mov  edx, [rel au_nam]
    xor  eax, eax
    HWOUT dx, ax                          ; reset register
    mov  edx, [rel au_nam]
    add  edx, 0x02                       ; master volume: 0 dB, unmuted
    xor  eax, eax
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x18                       ; PCM out volume
    mov  eax, 0x0808
    HWOUT dx, ax
    mov  edx, [rel au_nam]               ; headphone and mono out open too: a
    add  edx, 0x04                       ;   laptop's speakers may be on either
    xor  eax, eax
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x06
    xor  eax, eax
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x26                       ; powerdown: EAPD (bit 15) cleared, the
    HWIN ax, dx                          ;   external amplifier on
    and  eax, 0x7FFF
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x2A                       ; extended audio: VRA on
    HWIN ax, dx
    or   eax, 1
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x2C                       ; front DAC rate
    mov  eax, [rel au_rate]
    HWOUT dx, ax
    mov  eax, 1
    pop  rbx
    ret

ac97_start:
    ; reset the PCM-out box, 32-entry BDL over the 4 periods, run
    mov  edx, [rel au_nabm]
    add  edx, 0x1B
    mov  al, 2
    HWOUT dx, al
    mov  ecx, 100000
.r:
    HWIN al, dx
    test al, 2
    jz   .rd
    dec  ecx
    jnz  .r
.rd:
    mov  rdi, AU_BDL97
    xor  ecx, ecx
.bd:
    mov  eax, ecx
    and  eax, AU_NPER - 1
    imul eax, AU_PER
    add  eax, AU_RING
    mov  [rdi], eax
    mov  word [rdi + 4], AU_PER/2        ; 16-bit samples
    mov  word [rdi + 6], 0               ; no IOC, no BUP
    add  rdi, 8
    inc  ecx
    cmp  ecx, 32
    jb   .bd
    mov  edx, [rel au_nabm]
    add  edx, 0x10
    mov  eax, AU_BDL97
    HWOUT dx, eax
    mov  edx, [rel au_nabm]
    add  edx, 0x15
    mov  al, 31
    HWOUT dx, al                          ; LVI
    mov  edx, [rel au_nabm]
    add  edx, 0x1B
    mov  al, 1
    HWOUT dx, al                          ; RUN
    ret

ac97_stop:
    mov  edx, [rel au_nabm]
    add  edx, 0x1B
    xor  eax, eax
    HWOUT dx, al
    ret

ac97_pos:                                ; → eax = bytes into the 4-period ring
    push rcx
    push rdx
.again:
    mov  edx, [rel au_nabm]
    add  edx, 0x14
    HWIN al, dx                          ; CIV
    movzx ecx, al
    mov  edx, [rel au_nabm]
    add  edx, 0x18
    HWIN ax, dx                          ; PICB: samples left in this entry
    movzx eax, ax
    push rax
    mov  edx, [rel au_nabm]
    add  edx, 0x14
    HWIN al, dx                          ; CIV again: PICB must belong to it
    movzx edx, al
    pop  rax
    cmp  edx, ecx
    jne  .again
    add  eax, eax
    neg  eax
    add  eax, AU_PER
    cmp  eax, AU_PER
    jb   .o
    xor  eax, eax
.o:
    mov  edx, ecx
    and  edx, AU_NPER - 1
    imul edx, AU_PER
    add  eax, edx
    ; keep the engine from reaching the last valid index
    add  ecx, 30
    and  ecx, 31
    mov  edx, [rel au_nabm]
    add  edx, 0x15
    push rax
    mov  al, cl
    HWOUT dx, al
    pop  rax
    pop  rdx
    pop  rcx
    ret

; ════════════════════════════════════════════════════════════════════════════
; PTT: RTS + DTR on the serial port's modem-control register
; ════════════════════════════════════════════════════════════════════════════
au_ptt:                                  ; eax = 1 key, 0 unkey
    push rdx
    push rcx
    mov  ecx, eax
    mov  edx, [rel au_ptt_port]
    test edx, edx
    jz   .x
    add  edx, 4                          ; MCR
    HWIN al, dx
    and  al, ~3
    test ecx, ecx
    jz   .w
    or   al, 3                           ; DTR | RTS
.w:
    HWOUT dx, al
    HWIN al, dx
    movzx eax, al
    mov  [rel au_mcr], eax
    test ecx, ecx
    jz   .x
    mov  [rel au_mcr_on], eax
.x:
    pop  rcx
    pop  rdx
    ret

; ════════════════════════════════════════════════════════════════════════════
; au_play: run the generator for au_total frames through the selected card.
; The fill happens inside the substrate tick loop: every poll iteration does
; one phi_lattice_tick on the payload's lattice, reads the DMA position, and
; refills each period the engine has finished. Underrun = the engine read past
; what was written. → eax = underruns
; ════════════════════════════════════════════════════════════════════════════
au_play:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  dword [rel au_underruns], 0
    mov  qword [rel au_polls], 0
    mov  qword [rel au_gen_done], 0
    ; prefill the whole ring
    xor  r15d, r15d
.pf:
    mov  eax, r15d
    imul eax, AU_PER
    lea  rdi, [rax + AU_RING]
    call au_fill_period
    inc  r15d
    cmp  r15d, AU_NPER
    jb   .pf
    mov  r12, AU_RINGSZ                  ; written (absolute bytes)
    xor  r13d, r13d                      ; read (absolute bytes)
    xor  r14d, r14d                      ; last ring position
    xor  r15d, r15d                      ; handed to the receiver (absolute bytes)
    mov  eax, 1
    call au_ptt
    cmp  dword [rel au_card], 2
    je   .s97
    call hda_start
    jmp  .loop
.s97:
    call ac97_start
.loop:
    lea  rdi, [rel sub_lattice]          ; one substrate tick per poll
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    OVTICK
    inc  qword [rel au_polls]
    cmp  dword [rel au_card], 2
    je   .p97
    call hda_pos
    jmp  .pos
.p97:
    call ac97_pos
.pos:
    mov  ecx, eax
    sub  eax, r14d
    jns  .d
    add  eax, AU_RINGSZ
.d:
    mov  r14d, ecx
    add  r13, rax                        ; engine's absolute read position
    cmp  r13, r12
    jbe  .rx
    inc  dword [rel au_underruns]        ; engine passed the writer
    mov  rax, r13
    and  rax, ~(AU_PER - 1)
    add  rax, AU_PER
    mov  r12, rax
.rx:
    ; duplex (rf send ... line): the receiver hears the ADC, not the ring
    cmp  byte [rel au_duplex], 0
    je   .rxr
    push r12
    push r13
    push r14
    push r15
    call au_rec_poll
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    jmp  .nu
.rxr:
    ; receiver: the stretch the engine consumed since the last poll, read
    ; out of the ring before the refill below overwrites it
    cmp  qword [rel au_rx], 0
    je   .nu
.rxl:
    mov  rax, r13
    cmp  rax, r12
    jbe  .rx1
    mov  rax, r12
.rx1:
    sub  rax, r15                        ; bytes not yet handed over
    jbe  .nu
    mov  rcx, r15
    and  ecx, AU_RINGSZ - 1
    mov  edx, AU_RINGSZ
    sub  edx, ecx                        ; up to the ring's end
    cmp  rax, rdx
    jbe  .rx2
    mov  rax, rdx
.rx2:
    add  r15, rax
    lea  rsi, [rcx + AU_RING]
    mov  ecx, eax
    shr  ecx, 2
    call [rel au_rx]
    jmp  .rxl
.nu:
    ; refill every period the engine has left behind
    mov  rax, r12
    sub  rax, r13
    cmp  rax, AU_RINGSZ - AU_PER
    ja   .chk
    mov  rax, r12
    and  eax, AU_RINGSZ - 1
    lea  rdi, [rax + AU_RING]
    call au_fill_period
    add  r12, AU_PER
    jmp  .nu
.chk:
    ; done when every generated frame has been read by the engine
    mov  rax, [rel au_total]             ; + a silent tail, so the card's own
    add  rax, [rel au_tail]              ;   output buffering drains before stop
    shl  rax, 2
    cmp  r13, rax
    jb   .loop
    cmp  dword [rel au_card], 2
    je   .x97
    call hda_stop
    jmp  .end
.x97:
    call ac97_stop
.end:
    xor  eax, eax
    call au_ptt
    mov  eax, [rel au_underruns]
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; au_fill_period: rdi = destination. Generator frames while any remain,
; silence after.
au_fill_period:
    push rbx
    push r12
    mov  rbx, rdi
    mov  r12d, AU_PERFR
    mov  rax, [rel au_total]
    sub  rax, [rel au_gen_done]
    jle  .sil
    cmp  rax, r12
    jae  .g
    mov  r12d, eax
.g:
    mov  rdi, rbx
    mov  ecx, r12d
    call [rel au_gen]
    add  [rel au_gen_done], r12
    lea  rbx, [rbx + r12*4]
    mov  eax, AU_PERFR
    sub  eax, r12d
    mov  r12d, eax
.sil:
    mov  rdi, rbx
    mov  ecx, r12d
    xor  eax, eax
    rep  stosd
    pop  r12
    pop  rbx
    ret

; ════════════════════════════════════════════════════════════════════════════
; generator: f0 calibration ladder. Rung k = f0·2^k for k = 0..6, each held
; au_rung_frames frames, DDS phase in u32 turns, sine from field.asm's table.
; f0 = 187.5 Hz → at 48 kHz the phase step is exactly 2^24 << k.
; ════════════════════════════════════════════════════════════════════════════
au_gen_ladder:                           ; rdi = dst, ecx = frames
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  r12d, ecx
.f:
    test r12d, r12d
    jz   .x
    mov  rax, [rel au_lad_i]             ; generator frame index
    sub  rax, [rel au_lead]
    jae  .on
    xor  eax, eax                        ; lead-in: silence while the card's
    mov  [rbx], eax                      ;   output path opens
    add  rbx, 4
    inc  qword [rel au_lad_i]
    dec  r12d
    jmp  .f
.on:
    xor  edx, edx
    mov  ecx, [rel au_rung_frames]
    div  rcx                             ; rax = rung
    cmp  eax, 6
    jbe  .r
    mov  eax, 6
.r:
    mov  [rel au_rung], eax
    mov  r13d, [rel au_lad_phase]
    mov  eax, r13d
    call fx_sin
    imul rax, 16383                      ; half scale
    sar  rax, 30
    mov  [rbx], ax
    mov  [rbx + 2], ax
    add  rbx, 4
    mov  ecx, [rel au_rung]
    mov  rax, [rel au_inc0]
    shl  rax, cl
    add  r13d, eax
    mov  [rel au_lad_phase], r13d
    inc  qword [rel au_lad_i]
    dec  r12d
    jmp  .f
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret

au_m_kick:   db "[audio] capture restarted",10,0
au_m_dead:   db "[audio] capture stopped: listen ended",10,0

section .bss
alignb 8
au_bar:        resq 1
au_gen:        resq 1
au_rx:         resq 1                ; nonzero: rsi = consumed frames, ecx = count
au_total:      resq 1
au_tail:       resq 1
au_lead:       resq 1
au_gen_done:   resq 1
au_polls:      resq 1
au_inc0:       resq 1
au_lad_i:      resq 1
au_lad_i0:     resq 1
au_hda_bdf:    resd 1
au_hda_n:      resd 1                ; the bdf to look for an HDA from (0 = all), as_card tries each
au_hda_id:     resd 1
au_ac97_bdf:   resd 1
au_ac97_id:    resd 1
au_card:       resd 1                    ; 1 HDA, 2 AC'97
au_rate:       resd 1
au_gcap:       resd 1
au_statests:   resd 1
au_rec_last:   resd 1
au_rec_kicks:  resd 1
               alignb 8
au_wd_t:       resq 1
au_wd_f:       resq 1
au_duplex:     resb 1
au_in_mic:     resb 1
au_hda_step:   resd 1
au_cad:        resd 1
au_sd:         resd 1
au_corbwp:     resd 1
au_rirbrp:     resd 1
au_codec_vid:  resd 1
au_afg:        resd 1
au_dac:        resd 1
au_adc:        resd 1
au_opin:       resd 1
au_ipin:       resd 1
au_nam:        resd 1
au_nabm:       resd 1
au_pt_used:    resd 1
au_underruns:  resd 1
au_ptt_port:   resd 1
au_mcr:        resd 1
au_mcr_on:     resd 1
au_rung:       resd 1
au_rung_frames: resd 1
au_lad_phase:  resd 1
au_bar64:      resb 1
alignb 4
au_wfirst:     resd 1
au_wcount:     resd 1
au_isd:        resd 1                    ; input stream 0 descriptor offset
au_ipin_pick:  resd 1                    ; input pin used for capture
au_ipin_kind:  resd 1                    ; 8 line in, 0xA mic, 0 other
au_rec_mixer:  resd 1                    ; widget between ADC and pin, or 0
au_peak:       resd 1                    ; capture: largest |sample| this window
au_rec_frames: resq 1                    ; frames captured
au_rec_limit:  resq 1                    ; stop after this many (0 = when rx done)
au_rx_done:    resq 1                    ; nonzero routine: eax = 1 when finished
section .text
