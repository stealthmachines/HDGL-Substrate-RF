; made by shake.py from rfOS's own sources: do not edit
AU_DMA equ 0x0C10000
AU_CORB equ AU_DMA + 0x0000
AU_RIRB equ AU_DMA + 0x0400
AU_BDL_IN equ AU_DMA + 0x0E00
AU_RING_IN equ AU_DMA + 0x20000
AU_BDL97_IN equ AU_DMA + 0x1400
AU_PT_POOL equ 0x0C40000
AU_PER equ 4096
AU_NPER equ 4
AU_RINGSZ equ AU_PER*AU_NPER
HDA_GCAP equ 0x00
HDA_GCTL equ 0x08
HDA_STATESTS equ 0x0E
HDA_CORBLBASE equ 0x40
HDA_CORBUBASE equ 0x44
HDA_CORBWP equ 0x48
HDA_CORBRP equ 0x4A
HDA_CORBCTL equ 0x4C
HDA_CORBSIZE equ 0x4E
HDA_RIRBLBASE equ 0x50
HDA_RIRBUBASE equ 0x54
HDA_RIRBWP equ 0x58
HDA_RINTCNT equ 0x5A
HDA_RIRBCTL equ 0x5C
HDA_RIRBSTS equ 0x5D
HDA_RIRBSIZE equ 0x5E
SD_CTL equ 0x00
SD_LPIB equ 0x04
SD_CBL equ 0x08
SD_LVI equ 0x0C
SD_FMT equ 0x12
SD_BDPL equ 0x18
SD_BDPU equ 0x1C
ZS_P61 equ 0x1FFFFFFFFFFFFFFF
WF_N equ 256
WF_CP equ 64
WF_SYM equ WF_N + WF_CP
WF_B0 equ 4
WF_NB equ 84
WF_W equ 24
WF_BYTES equ 12
WF_AMP equ 700
WF_EARLY equ 16
RF_MAXB equ 320
RF_CAPMAX equ 786432
RF_SNR equ 20
RF_RXSYM equ 52
RF_OFFSET equ 56
RF_REGS_SZ equ 64
section .text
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
pci_wr32:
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
au_probe:
    push rbx
    push r12
    mov  dword [rel au_hda_bdf], -1
    mov  dword [rel au_ac97_bdf], -1
    mov  eax, 0x0403
    mov  ecx, 16
    xor  edx, edx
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
au_map_mmio:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  rsi, rax
    mov  rbx, cr3
    and  rbx, ~0xFFF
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
    mov  rbx, rax
    mov  rcx, rsi
    shr  rcx, 30
    and  ecx, 511
    test byte [rbx + rcx*8], 1
    jnz  .done
    call au_pt_alloc
    mov  rdi, rax
    mov  rdx, rsi
    shr  rdx, 30
    shl  rdx, 30
    or   rdx, 0x9B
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
    mov  cr3, rax
.done:
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
au_pt_alloc:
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
hda_init:
    push rbx
    push r12
    mov  dword [rel au_hda_step], 0
    mov  dword [rel au_statests], 0
    mov  dword [rel au_codec_vid], 0
    mov  eax, [rel au_hda_bdf]
    call au_enable
    cmp  word [rel au_hda_id], 0x8086
    jne  .nointel
    mov  eax, [rel au_hda_bdf]
    mov  ecx, 0x78
    call pci_rd32
    mov  esi, eax
    and  esi, ~(1 << 11)
    and  esi, 0xFFFF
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
    cmp  eax, 4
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
    HWRMW and, 32, [rbx + HDA_GCTL], ~1
    mov  ecx, 1000000
.r0:
    HWTEST 32, [rbx + HDA_GCTL], 1
    jz   .r0d
    dec  ecx
    jnz  .r0
.r0d:
    HWRMW or, 32, [rbx + HDA_GCTL], 1
    mov  dword [rel au_hda_step], 1
    mov  ecx, 1000000
.r1:
    HWTEST 32, [rbx + HDA_GCTL], 1
    jnz  .r1d
    dec  ecx
    jnz  .r1
    jmp  .fail
.r1d:
    mov  dword [rel au_hda_step], 2
    mov  ecx, 4000000
.st:
    HWLDZX 16, eax, [rbx + HDA_STATESTS]
    test eax, eax
    jnz  .std
    dec  ecx
    jnz  .st
    jmp  .fail
.std:
    mov  ecx, 200000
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
    and  eax, 15
    shl  eax, 5
    add  eax, 0x80
    mov  [rel au_sd], eax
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
    HWST 8, [rbx + HDA_CORBSIZE], 2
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
    HWST 16, [rbx + HDA_RIRBWP], 0x8000
    HWST 16, [rbx + HDA_RINTCNT], 255
    mov  dword [rel au_rirbrp], 0
    HWST 8, [rbx + HDA_RIRBCTL], 2
    HWST 8, [rbx + HDA_CORBCTL], 2
    mov  dword [rel au_hda_step], 3
    mov  r12d, [rel au_statests]
.cad:
    test r12d, r12d
    jz   .fail
    bsf  eax, r12d
    btr  r12d, eax
    mov  [rel au_cad], eax
    xor  esi, esi
    mov  edi, 0xF00
    mov  edx, 0x00
    call hda_verb
    mov  [rel au_codec_vid], eax
    cmp  eax, -1
    je   .cad
    mov  dword [rel au_hda_step], 4
    call hda_walk
    cmp  dword [rel au_afg], 0
    je   .cad
    mov  dword [rel au_hda_step], 0
    call hda_walk
    mov  eax, 1
    pop  r12
    pop  rbx
    ret
.fail:
    xor  eax, eax
    pop  r12
    pop  rbx
    ret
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
    HWST 8, [rbx + HDA_RIRBSTS], 5
.x:
    pop  r8
    pop  rcx
    pop  rbx
    ret
hda_param:
    mov  edi, 0xF00
    jmp  hda_verb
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
    mov  edx, 0x04
    call hda_param
    mov  r12d, eax
    shr  r12d, 16
    and  r12d, 0xFF
    movzx r13d, al
.fg:
    test r13d, r13d
    jz   .x
    mov  esi, r12d
    mov  edx, 0x05
    call hda_param
    and  eax, 0xFF
    cmp  eax, 1
    je   .afg
    inc  r12d
    dec  r13d
    jmp  .fg
.afg:
    mov  [rel au_afg], r12d
    mov  dword [rel au_ipin_pick], 0
    mov  esi, r12d
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, r12d
    mov  edx, 0x04
    call hda_param
    mov  r13d, eax
    shr  r13d, 16
    and  r13d, 0xFF
    movzx r14d, al
    mov  [rel au_wfirst], r13d
    mov  [rel au_wcount], r14d
.wg:
    test r14d, r14d
    jz   .x
    mov  esi, r13d
    mov  edx, 0x09
    call hda_param
    mov  ebx, eax
    shr  ebx, 20
    and  ebx, 15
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
    mov  edx, 0x0C
    call hda_param
    test eax, 1 << 4
    jz   .pi
    cmp  dword [rel au_opin], 0
    jne  .pi
    mov  [rel au_opin], r13d
    jmp  .nx
.pi:
    test eax, 1 << 5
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
hda_fmt:
    mov  eax, 0x0011
    cmp  dword [rel au_rate], 44100
    jne  .x
    mov  eax, 0x4011
.x:
    ret
hda_pick_in:
    push rbx
    push r12
    push r13
    mov  r12d, [rel au_wfirst]
    mov  r13d, [rel au_wcount]
    xor  ebx, ebx
.w:
    test r13d, r13d
    jz   .d
    mov  esi, r12d
    mov  edx, 0x09
    call hda_param
    shr  eax, 20
    and  eax, 15
    cmp  eax, 4
    jne  .n
    mov  esi, r12d
    mov  edx, 0x0C
    call hda_param
    test eax, 1 << 5
    jz   .n
    mov  esi, r12d
    mov  edi, 0xF1C
    xor  edx, edx
    call hda_verb
    mov  ecx, eax
    shr  ecx, 30
    cmp  ecx, 1
    je   .n
    mov  edx, eax
    shr  edx, 24
    and  edx, 15
    cmp  edx, 1
    sete dl
    movzx edx, dl
    shr  eax, 20
    and  eax, 15
    mov  ecx, 2
    cmp  eax, 0xA
    jne  .l
    mov  ecx, 4
    cmp  byte [rel au_in_mic], 0
    je   .l
    mov  ecx, 8
.l:
    cmp  eax, 8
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
    mov  r14d, eax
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
    mov  edi, 0x701
    mov  edx, ebx
    call hda_verb
    mov  esi, [rel au_adc]
    mov  edx, ebx
    call hda_in_unmute
    jmp  .x
.via:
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
    mov  ebx, eax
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
    mov  esi, ebx
    mov  edi, 0x705
    xor  edx, edx
    call hda_verb
    mov  esi, ebx
    mov  edi, 0x701
    mov  edx, [rsp]
    call hda_verb
    mov  esi, ebx
    pop  rdx
    call hda_in_unmute
    mov  esi, ebx
    call hda_out_gain
    mov  edx, eax
    or   edx, 0xB000
    mov  esi, ebx
    mov  edi, 0x300
    call hda_verb
    mov  esi, [rel au_adc]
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
    and  eax, 0x7F
    mov  edx, ebx
    shl  edx, 8
    or   edx, eax
    or   edx, 0x7000
    mov  esi, r12d
    mov  edi, 0x300
    call hda_verb
    pop  r12
    pop  rbx
    ret
hda_rec_start:
    push rbx
    push r12
    mov  rbx, [rel au_bar]
    mov  eax, [rel au_gcap]
    shr  eax, 8
    and  eax, 15
    test eax, eax
    jz   .none
    mov  dword [rel au_isd], 0x80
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
    mov  edi, 0x706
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
    mov  edi, 0x707
    mov  edx, 0x20
    call hda_verb
    mov  esi, [rel au_ipin_pick]
    mov  edx, 0x09
    call hda_param
    test eax, 1 << 1
    jz   .route
    mov  esi, [rel au_ipin_pick]
    xor  edx, edx
    call hda_in_unmute
.route:
    call hda_route_in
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
    or   eax, 0x1C200000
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
hda_rec_pos:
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
ac97_rec_start:
    push rbx
    mov  dword [rel au_ipin_pick], 0
    mov  dword [rel au_ipin_kind], 8
    mov  edx, [rel au_nam]
    add  edx, 0x1A
    mov  ax, 0x0404
    cmp  byte [rel au_in_mic], 0
    je   .rs
    xor  eax, eax
    mov  dword [rel au_ipin_kind], 0xA
.rs:
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x1C
    mov  ax, 0x0808
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x0E
    mov  ax, 0x0008
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x10
    mov  ax, 0x0808
    HWOUT dx, ax
    cmp  dword [rel au_rate], 44100
    jne  .r
    mov  edx, [rel au_nam]
    add  edx, 0x32
    mov  ax, 44100
    HWOUT dx, ax
.r:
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
    mov  dword [rdi + 4], AU_PER / 2
    add  rdi, 8
    inc  ecx
    cmp  ecx, 32
    jb   .bd
    mov  edx, [rel au_nabm]
    mov  eax, AU_BDL97_IN
    HWOUT dx, eax
    add  edx, 5
    mov  al, 31
    HWOUT dx, al
    mov  edx, [rel au_nabm]
    add  edx, 0x0B
    mov  al, 1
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
ac97_rec_pos:
    push rbx
.again:
    mov  edx, [rel au_nabm]
    add  edx, 4
    HWIN al, dx
    movzx ebx, al
    mov  edx, [rel au_nabm]
    add  edx, 8
    HWIN ax, dx
    movzx ecx, ax
    mov  edx, [rel au_nabm]
    add  edx, 4
    HWIN al, dx
    movzx eax, al
    cmp  eax, ebx
    jne  .again
    push rax
    add  eax, 30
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
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rel au_wd_t], rax
    mov  rcx, [rel au_rec_frames]
    mov  [rel au_wd_f], rcx
.loop:
    lea  rdi, [rel sub_lattice]
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    OVTICK
    call au_rec_poll
    call hw_rdtsc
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
    mov  rcx, 1 << 33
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
    call hw_rdtsc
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
    mov  ecx, AU_RINGSZ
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
au_rec_hand:
    test ecx, ecx
    jz   .x
    shr  ecx, 2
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
    mov  edx, [rel au_nabm]
    add  edx, 0x2C
    mov  eax, 2
    HWOUT dx, eax
    mov  ecx, 100000
.w:
    mov  edx, [rel au_nabm]
    add  edx, 0x30
    HWIN eax, dx
    test eax, 1 << 8
    jnz  .rdy
    dec  ecx
    jnz  .w
.rdy:
    mov  edx, [rel au_nam]
    xor  eax, eax
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x02
    xor  eax, eax
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x18
    mov  eax, 0x0808
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x2A
    HWIN ax, dx
    or   eax, 1
    HWOUT dx, ax
    mov  edx, [rel au_nam]
    add  edx, 0x2C
    mov  eax, [rel au_rate]
    HWOUT dx, ax
    mov  eax, 1
    pop  rbx
    ret
au_m_kick:   db "[audio] the capture stream stopped moving: restarted it",10,0
au_m_dead:   db "[audio] the capture stream stopped again: listen ended",10,0
zs_scale:
    mov  rax, [rdi]
    add  rax, [rdi + 8]
    mov  rdx, [rdi]
    mov  [rdi + 8], rdx
    mov  [rdi], rax
    inc  qword [rdi + 24]
    ret
zs_air:
    push rcx
    mov  rax, [rdi + 16]
    mul  rax
    mov  rcx, ZS_P61 - 2
    add  rax, rcx
    adc  rdx, 0
    mov  rcx, rax
    shrd rax, rdx, 61
    mov  rdx, ZS_P61
    and  rcx, rdx
    add  rax, rcx
    mov  rcx, rax
    shr  rcx, 61
    and  rax, rdx
    add  rax, rcx
    cmp  rax, rdx
    jb   .ok
    sub  rax, rdx
.ok:
    mov  [rdi + 16], rax
    pop  rcx
    ret
zs_modp:
    push rdx
    mov  rdx, ZS_P61
.l:
    cmp  rax, rdx
    jb   .d
    sub  rax, rdx
    jmp  .l
.d:
    pop  rdx
    ret
zs_reset:
    mov  qword [rdi], 1
    mov  qword [rdi + 8], 0
    mov  qword [rdi + 24], 0
    call zs_scale
    call zs_scale
    call zs_scale
    mov  rax, [rdi]
    mov  [rdi + 16], rax
    mov  qword [rdi], 1
    mov  qword [rdi + 8], 0
    mov  qword [rdi + 24], 0
    ret
zs_absorb:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13, rdx
    xor  ebx, ebx
.w:
    cmp  rbx, r13
    jae  .x
    xor  eax, eax
    xor  ecx, ecx
.b:
    cmp  ecx, 4
    jae  .wd
    lea  rdx, [rbx + rcx]
    cmp  rdx, r13
    jae  .wd
    movzx edx, byte [r12 + rdx]
    shl  ecx, 3
    shl  rdx, cl
    shr  ecx, 3
    add  rax, rdx
    inc  ecx
    jmp  .b
.wd:
    inc  rax
    add  [rdi], rax
    call zs_scale
    mov  rdx, ZS_P61
    mov  rax, [rdi]
    and  rax, rdx
    mov  rcx, [rdi + 8]
    and  rcx, rdx
    add  rax, rcx
    add  rax, [rdi + 16]
    call zs_modp
    mov  [rdi + 16], rax
    call zs_air
    call zs_scale
    add  rbx, 4
    jmp  .w
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret
zs_squeeze:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13, rdx
    xor  ebx, ebx
.o:
    cmp  rbx, r13
    jae  .x
    call zs_scale
    mov  rax, [rdi]
    mov  rdx, ZS_P61
    and  rax, rdx
    add  rax, [rdi + 16]
    call zs_modp
    mov  [rdi + 16], rax
    call zs_air
    mov  rax, [rdi + 16]
    xor  ecx, ecx
.k:
    cmp  ecx, 7
    jae  .n
    lea  rdx, [rbx + rcx]
    cmp  rdx, r13
    jae  .n
    mov  [r12 + rdx], al
    shr  rax, 8
    inc  ecx
    jmp  .k
.n:
    add  rbx, 7
    jmp  .o
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret
zs_len_in:
    sub  rsp, 8
    mov  [rsp], rax
    mov  rsi, rsp
    mov  edx, 8
    call zs_absorb
    add  rsp, 8
    ret
zh_phimix2:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov  r12, rdi
    mov  r13, rsi
    mov  r14, rdx
    mov  r15, rcx
    mov  rbx, r8
    mov  rbp, r9
    lea  rdi, [rel zh_st]
    call zs_reset
    mov  rax, r13
    call zs_len_in
    mov  rsi, r12
    mov  rdx, r13
    call zs_absorb
    mov  rsi, r14
    mov  rdx, r15
    call zs_absorb
    mov  rsi, rbx
    mov  rdx, rbp
    call zs_absorb
    lea  rax, [r15 + rbp]
    call zs_len_in
    mov  rsi, [rel zh_out]
    mov  rdx, [rel zh_olen]
    call zs_squeeze
    pop  rbp
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret
zh_phimix:
    xor  r8d, r8d
    xor  r9d, r9d
    jmp  zh_phimix2
zh_session:
    push rbx
    mov  [rel zh_salt], rdx
    mov  qword [rel zh_salt + 8], 0
    mov  rcx, rsi
    mov  rdx, rdi
    lea  rdi, [rel zh_salt]
    mov  esi, 16
    lea  rax, [rel zh_prk]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 32
    call zh_phimix
    lea  rdi, [rel zh_buf]
    lea  rsi, [rel zh_info]
    mov  ecx, 19
    rep  movsb
    mov  byte [rdi], 1
    lea  rdi, [rel zh_prk]
    mov  esi, 32
    lea  rdx, [rel zh_buf]
    mov  ecx, 20
    lea  rax, [rel zh_key]
    mov  [rel zh_out], rax
    call zh_phimix
    pop  rbx
    ret
wf_init:
    cmp  byte [rel wf_ready], 0
    jne  .x
    mov  byte [rel wf_ready], 1
    push rbx
    xor  ebx, ebx
.c: mov  eax, ebx
    shl  eax, 24
    call fx_cos
    sar  rax, 15
    cmp  rax, 32767
    jle  .k
    mov  eax, 32767
.k: lea  rdx, [rel wf_cos]
    mov  [rdx + rbx*2], ax
    inc  ebx
    cmp  ebx, WF_N
    jb   .c
    pop  rbx
.x: ret
wf_key:
    mov  word [rel wf_msg], 'WF'
    mov  [rel wf_msg + 2], eax
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel wf_msg]
    mov  ecx, 6
    lea  rax, [rel wf_k]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], WF_NB
    jmp  zh_phimix
wf_synth:
    push rbx
    push r12
    push r13
    mov  r12, rdi
    xor  ebx, ebx
.n: xor  r13d, r13d
    xor  ecx, ecx
.b: lea  eax, [rcx + WF_B0]
    imul eax, ebx
    lea  rdx, [rel wf_ph]
    movzx r8d, byte [rdx + rcx]
    add  eax, r8d
    and  eax, WF_N - 1
    lea  rdx, [rel wf_cos]
    movsx eax, word [rdx + rax*2]
    add  r13d, eax
    inc  ecx
    cmp  ecx, WF_NB
    jb   .b
    imul r13d, r13d, WF_AMP
    sar  r13d, 15
    cmp  r13d, 32767
    jle  .l
    mov  r13d, 32767
.l: cmp  r13d, -32767
    jge  .p
    mov  r13d, -32767
.p: mov  [r12 + WF_CP*2 + rbx*2], r13w
    cmp  ebx, WF_N - WF_CP
    jb   .q
    mov  [r12 + rbx*2 - (WF_N - WF_CP)*2], r13w
.q: inc  ebx
    cmp  ebx, WF_N
    jb   .n
    pop  r13
    pop  r12
    pop  rbx
    ret
wf_rx_reset:
    call wf_init
    xor  eax, eax
    call wf_key
    lea  rdi, [rel wf_ph]
    lea  rsi, [rel wf_k]
    mov  ecx, WF_NB
    rep  movsb
    lea  rdi, [rel wf_scr]
    call wf_synth
    lea  rsi, [rel wf_scr + WF_CP*2]
    lea  rdi, [rel wf_tpl]
    mov  ecx, WF_N
    rep  movsw
    xor  eax, eax
    xor  ecx, ecx
.e: lea  rdx, [rel wf_tpl]
    movsx r8, word [rdx + rcx*2]
    imul r8, r8
    add  rax, r8
    inc  ecx
    cmp  ecx, WF_N
    jb   .e
    shr  rax, 8
    mov  [rel wf_et], rax
    ret
wf_poll:
    push rbx
    cmp  dword [rel rf_st], 0
    jne  .k
    mov  rax, [rel rf_ncap]
    cmp  rax, RF_CAPMAX / 2
    jb   .k
    push rsi
    push rcx
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2 - 8192]
    mov  rdi, [rel rf_cap]
    mov  ecx, 4096
    rep  movsw
    pop  rcx
    pop  rsi
    mov  qword [rel rf_ncap], 4096
    mov  qword [rel rf_scan], 0
.k: mov  rdi, [rel rf_cap]
    mov  rax, [rel rf_ncap]
.c: test ecx, ecx
    jz   .run
    cmp  rax, RF_CAPMAX
    jae  .run
    mov  dx, [rsi]
    mov  [rdi + rax*2], dx
    inc  rax
    add  rsi, 4
    dec  ecx
    jmp  .c
.run:
    mov  [rel rf_ncap], rax
    call wf_run_rx
    pop  rbx
    ret
wf_corr:
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2]
    lea  rdi, [rel wf_tpl]
    xor  eax, eax
    xor  r8d, r8d
    xor  ecx, ecx
.m: movsx r9, word [rsi + rcx*2]
    movsx r10, word [rdi + rcx*2]
    imul r10, r9
    add  rax, r10
    imul r9, r9
    add  r8, r9
    inc  ecx
    cmp  ecx, WF_N
    jb   .m
    sar  rax, 8
    imul rax, rax
    shr  r8, 8
    jnz  .o
    inc  r8
.o: mov  rdx, r8
    ret
wf_run_rx:
    push rbx
    push r12
    push r13
    push r14
.again:
    mov  eax, [rel rf_st]
    cmp  eax, 5
    je   .x
    cmp  eax, 4
    je   .data
.s: mov  rax, [rel rf_scan]
    add  rax, WF_N + WF_SYM
    cmp  rax, [rel rf_ncap]
    ja   .x
    mov  rax, [rel rf_scan]
    call wf_corr
    mov  r8, rax
    mov  rax, [rel wf_et]
    imul rax, rdx
    xor  edx, edx
    mov  ecx, 25
    div  rcx
    shl  rax, 2
    cmp  r8, rax
    jae  .found
    inc  qword [rel rf_scan]
    jmp  .s
.found:
    mov  r12, [rel rf_scan]
    mov  r13, r12
    xor  r14d, r14d
    xor  ebx, ebx
.r: lea  rax, [r12 + rbx]
    call wf_corr
    mov  rcx, rdx
    xor  edx, edx
    div  rcx
    cmp  rax, r14
    jbe  .rn
    mov  r14, rax
    lea  r13, [r12 + rbx]
.rn:inc  ebx
    cmp  ebx, WF_SYM
    jb   .r
    mov  [rel wf_o], r13
    mov  [rel rf_regs + RF_OFFSET], r13d
    mov  rax, r14
    imul rax, rax, 10000
    xor  edx, edx
    mov  rcx, [rel wf_et]
    div  rcx
    call rf_isqrt
    mov  [rel wf_q], eax
    mov  dword [rel rf_need], 0
    mov  dword [rel wf_got], 0
    mov  dword [rel rf_st], 4
.data:
    mov  eax, [rel wf_got]
    lea  ecx, [rax + 2]
    imul rcx, rcx, WF_SYM
    add  rcx, [rel wf_o]
    sub  rcx, WF_EARLY
    add  rcx, WF_N
    cmp  rcx, [rel rf_ncap]
    ja   .x
    cmp  dword [rel wf_got], 0
    jne  .dd
    mov  eax, 1
    call wf_dft_sym
    call wf_keep_ref
.dd:
    mov  eax, [rel wf_got]
    add  eax, 2
    call wf_dft_sym
    call wf_decide
    call wf_keep_ref
    inc  dword [rel wf_got]
    cmp  dword [rel rf_need], 0
    jne  .chk
    cmp  dword [rel wf_got], 2
    jb   .again
    cmp  word [rel rf_rxb], 'ZR'
    jne  .false
    movzx ecx, word [rel rf_rxb + 3]
    add  ecx, 21
    cmp  ecx, RF_MAXB
    ja   .false
    mov  [rel rf_need], ecx
.chk:
    mov  eax, [rel wf_got]
    imul eax, eax, WF_BYTES
    cmp  eax, [rel rf_need]
    jb   .again
    mov  eax, [rel rf_need]
    mov  [rel rf_rxn], eax
    mov  eax, [rel wf_got]
    add  eax, 2
    mov  [rel rf_regs + RF_RXSYM], eax
    mov  [rel rf_symn], eax
    mov  eax, [rel wf_q]
    shl  eax, 16
    mov  [rel rf_regs + RF_SNR], eax
    call rf_rx_frame
    cmp  dword [rel rf_rx_good], 0
    jne  .fin
    mov  byte [rel rf_hadbad], 1
.false:
    mov  rax, [rel wf_o]
    add  rax, WF_SYM
    mov  [rel rf_scan], rax
    mov  dword [rel rf_st], 0
    inc  dword [rel rf_resyncs]
    jmp  .again
.fin:
    mov  dword [rel rf_st], 5
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret
wf_dft_sym:
    push rbx
    push r12
    push r13
    push r14
    mov  r14d, eax
    call wf_key
    mov  eax, r14d
    imul rax, rax, WF_SYM
    add  rax, [rel wf_o]
    sub  rax, WF_EARLY
    mov  r12, [rel rf_cap]
    lea  r12, [r12 + rax*2]
    xor  ebx, ebx
.b: xor  r13d, r13d
    xor  r13, r13
    xor  r11, r11
    xor  ecx, ecx
.n: lea  eax, [rbx + WF_B0]
    imul eax, ecx
    and  eax, WF_N - 1
    lea  rdx, [rel wf_cos]
    movsx r8, word [rdx + rax*2]
    sub  eax, 64
    and  eax, WF_N - 1
    movsx r9, word [rdx + rax*2]
    movsx r10, word [r12 + rcx*2]
    imul r8, r10
    imul r9, r10
    add  r13, r8
    sub  r11, r9
    inc  ecx
    cmp  ecx, WF_N
    jb   .n
    sar  r13, 16
    sar  r11, 16
    lea  rdx, [rel wf_k]
    movzx eax, byte [rdx + rbx]
    lea  rdx, [rel wf_cos]
    movsx r8, word [rdx + rax*2]
    sub  eax, 64
    and  eax, WF_N - 1
    movsx r9, word [rdx + rax*2]
    mov  rax, r13
    imul rax, r8
    mov  rdx, r11
    imul rdx, r9
    add  rax, rdx
    sar  rax, 15
    mov  rdx, r11
    imul rdx, r8
    mov  r10, r13
    imul r10, r9
    sub  rdx, r10
    sar  rdx, 15
    lea  r8, [rel wf_xr]
    mov  [r8 + rbx*8], rax
    lea  r8, [rel wf_xi]
    mov  [r8 + rbx*8], rdx
    inc  ebx
    cmp  ebx, WF_NB
    jb   .b
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret
wf_keep_ref:
    lea  rsi, [rel wf_xr]
    lea  rdi, [rel wf_pr]
    mov  ecx, WF_NB
    rep  movsq
    lea  rsi, [rel wf_xi]
    lea  rdi, [rel wf_pi]
    mov  ecx, WF_NB
    rep  movsq
    ret
wf_decide:
    push rbx
    xor  ebx, ebx
.b: lea  rdx, [rel wf_xr]
    mov  rax, [rdx + rbx*8]
    lea  rdx, [rel wf_xi]
    mov  r8, [rdx + rbx*8]
    lea  rdx, [rel wf_pr]
    mov  r9, [rdx + rbx*8]
    lea  rdx, [rel wf_pi]
    mov  r10, [rdx + rbx*8]
    mov  rcx, rax
    imul rcx, r9
    mov  rdx, r8
    imul rdx, r10
    add  rcx, rdx
    mov  r11, r8
    imul r11, r9
    imul rax, r10
    sub  r11, rax
    xor  eax, eax
    test rcx, rcx
    jns  .re
    or   eax, 1
.re:test r11, r11
    jns  .s
    or   eax, 2
.s: lea  rdx, [rel wf_dib]
    mov  [rdx + rbx], al
    inc  ebx
    cmp  ebx, WF_NB
    jb   .b
    mov  eax, [rel wf_got]
    imul eax, eax, WF_BYTES
    lea  rdi, [rel rf_rxb]
    add  rdi, rax
    xor  eax, eax
    mov  ecx, WF_BYTES
    push rdi
    rep  stosb
    pop  rdi
    xor  ecx, ecx
.wj:xor  r8d, r8d
    xor  r9d, r9d
.wi:imul r10d, r9d, WF_W
    add  r10d, ecx
    mov  r11d, r10d
    shr  r11d, 1
    lea  rdx, [rel wf_dib]
    movzx eax, byte [rdx + r11]
    and  r10d, 1
    push rcx
    mov  ecx, r10d
    shr  eax, cl
    pop  rcx
    and  eax, 1
    push rcx
    mov  ecx, r9d
    shl  eax, cl
    pop  rcx
    or   r8d, eax
    inc  r9d
    cmp  r9d, 7
    jb   .wi
    lea  rdx, [rel rf_ham_dec]
    movzx eax, byte [rdx + r8]
    mov  edx, ecx
    shr  edx, 1
    test ecx, 1
    jz   .lo
    shl  eax, 4
.lo:or   [rdi + rdx], al
    inc  ecx
    cmp  ecx, WF_W
    jb   .wj
    pop  rbx
    ret
rf_ham_dec:
    db 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x01, 0x01, 0x00, 0x02, 0x04, 0x08, 0x09, 0x05, 0x03, 0x01
    db 0x00, 0x02, 0x0A, 0x06, 0x07, 0x0B, 0x03, 0x01, 0x02, 0x02, 0x03, 0x02, 0x03, 0x02, 0x03, 0x03
    db 0x00, 0x0C, 0x04, 0x06, 0x07, 0x05, 0x0D, 0x01, 0x04, 0x05, 0x04, 0x04, 0x05, 0x05, 0x04, 0x05
    db 0x07, 0x06, 0x06, 0x06, 0x07, 0x07, 0x07, 0x06, 0x0E, 0x02, 0x04, 0x06, 0x07, 0x05, 0x03, 0x0F
    db 0x00, 0x0C, 0x0A, 0x08, 0x09, 0x0B, 0x0D, 0x01, 0x09, 0x08, 0x08, 0x08, 0x09, 0x09, 0x09, 0x08
    db 0x0A, 0x0B, 0x0A, 0x0A, 0x0B, 0x0B, 0x0A, 0x0B, 0x0E, 0x02, 0x0A, 0x08, 0x09, 0x0B, 0x03, 0x0F
    db 0x0C, 0x0C, 0x0D, 0x0C, 0x0D, 0x0C, 0x0D, 0x0D, 0x0E, 0x0C, 0x04, 0x08, 0x09, 0x05, 0x0D, 0x0F
    db 0x0E, 0x0C, 0x0A, 0x06, 0x07, 0x0B, 0x0D, 0x0F, 0x0E, 0x0E, 0x0E, 0x0F, 0x0E, 0x0F, 0x0F, 0x0F
section .data
zh_info:    db "hdgl-atom-select v1"
section .bss
alignb 8
au_bar:        resq 1
alignb 8
au_rx:         resq 1
alignb 8
au_hda_bdf:    resd 1
alignb 8
au_hda_id:     resd 1
alignb 8
au_ac97_bdf:   resd 1
alignb 8
au_ac97_id:    resd 1
alignb 8
au_card:       resd 1
alignb 8
au_rate:       resd 1
alignb 8
au_gcap:       resd 1
alignb 8
au_statests:   resd 1
alignb 8
au_rec_last:   resd 1
alignb 8
au_rec_kicks:  resd 1
               alignb 8
alignb 8
au_wd_t:       resq 1
alignb 8
au_wd_f:       resq 1
alignb 8
au_in_mic:     resb 1
alignb 8
au_hda_step:   resd 1
alignb 8
au_cad:        resd 1
alignb 8
au_sd:         resd 1
alignb 8
au_corbwp:     resd 1
alignb 8
au_rirbrp:     resd 1
alignb 8
au_codec_vid:  resd 1
alignb 8
au_afg:        resd 1
alignb 8
au_dac:        resd 1
alignb 8
au_adc:        resd 1
alignb 8
au_opin:       resd 1
alignb 8
au_ipin:       resd 1
alignb 8
au_nam:        resd 1
alignb 8
au_nabm:       resd 1
alignb 8
au_pt_used:    resd 1
alignb 8
au_bar64:      resb 1
alignb 4
alignb 8
au_wfirst:     resd 1
alignb 8
au_wcount:     resd 1
alignb 8
au_isd:        resd 1
alignb 8
au_ipin_pick:  resd 1
alignb 8
au_ipin_kind:  resd 1
alignb 8
au_rec_mixer:  resd 1
alignb 8
au_peak:       resd 1
alignb 8
au_rec_frames: resq 1
alignb 8
au_rec_limit:  resq 1
alignb 8
au_rx_done:    resq 1
alignb 8
zh_st:      resq 4
alignb 8
zh_out:     resq 1
alignb 8
zh_olen:    resq 1
alignb 8
zh_salt:    resq 2
alignb 8
zh_prk:     resb 32
alignb 8
zh_key:     resb 32
alignb 8
zh_dig:     resb 32
alignb 8
zh_buf:     resb 64
alignb 8
wf_o:      resq 1
alignb 8
wf_et:     resq 1
alignb 8
wf_xr:     resq WF_NB
alignb 8
wf_xi:     resq WF_NB
alignb 8
wf_pr:     resq WF_NB
alignb 8
wf_pi:     resq WF_NB
alignb 8
wf_q:      resd 1
alignb 8
wf_got:    resd 1
alignb 8
wf_msg:    resb 8
alignb 8
wf_cos:    resw WF_N
alignb 8
wf_tpl:    resw WF_N
alignb 8
wf_scr:    resw WF_SYM
alignb 8
wf_k:      resb WF_NB
alignb 8
wf_ph:     resb WF_NB
alignb 8
wf_dib:    resb WF_NB
alignb 8
wf_ready:  resb 1
alignb 8
rf_regs:     resb RF_REGS_SZ
alignb 8
rf_cap:      resq 1
alignb 8
rf_ncap:     resq 1
alignb 8
rf_scan:     resq 1
alignb 8
rf_st:       resd 1
alignb 8
rf_resyncs:  resd 1
alignb 8
rf_symn:     resd 1
alignb 8
rf_rxn:      resd 1
alignb 8
rf_need:     resd 1
alignb 8
rf_rx_good:  resd 1
alignb 8
rf_hadbad:   resb 1
alignb 8
rf_rxb:      resb RF_MAXB
