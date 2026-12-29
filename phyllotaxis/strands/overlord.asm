; overlord.asm — Layer 9: Josef's Overlord hatch, inside the OS (METAL only).
;
; Ported from github.com/stealthmachines/Overlord source/stage2_19.asm (round
; 19, proven on his real RTL8168 boards): same NIC bring-up, same raw
; Ethernet protocol (EtherType 0x88B5, opcode at frame byte 14), same reply
; layouts, so his host controller (tools/remote_control.py) drives this OS.
; Differences from v19, stated plainly:
;   * 64-bit long mode; the NIC's MMIO BAR is mapped with au_map_mmio.
;   * Rings and buffers moved into the substrate's map (0x0C60000..).
;   * Staging buffer at 0x10000 (256 KB, below the payload at 0x60000):
;     in remote_control.py set  STAGE_BUF_ADDR = 0x10000  (one line).
;   * BIOS disk calls (DISK_GET_PARAMS / WRITE / READ) go long mode -> real
;     mode -> long mode through a small thunk at 0x7000, in 64-sector pieces.
;   * Remote shell: write a line to OV_CON+0x100 with WRITE32s, then WRITE32
;     a new sequence number to OV_CON+0; the OS runs the line as if typed,
;     captures what it prints into OV_CON+0x1000, then sets OV_CON+4 = that
;     sequence number and OV_CON+8 = the byte count: READ_BLOCK fetches it.
;     (Commands the payload knows: rf, audio, c64, alpine, face, genome, …)
;   * Not sealed yet: anyone on the cable can drive it. Sealing with Josef's
;     key (phimix/FOLD) comes next; build with -DNO_OVERLORD for the
;     immutable close-up and the hatch is not in the image at all.
;
;   overlord        open the hatch (also opened at boot when an RTL8168 is
;                   found); any key on the local keyboard/console closes it
;                   and returns to the shell.

OV_TXD      equ 0x0C60000                ; TX descriptor (16 B)
OV_TXB      equ 0x0C61000                ; TX frame (≤ 1.5 KB)
OV_RXD      equ 0x0C62000                ; RX ring: OV_RXN descriptors × 16 B
OV_RXB      equ 0x0C63000                ; the frame being served (copied out of the ring)
OV_RXR      equ 0x0C80000                ; RX ring buffers, 16 KB each (0x0C80000..0x0CA0000)
OV_RXN      equ 8
OV_CON      equ 0x0C68000                ; remote shell: +0 door, +4 done, +8 len, +0x100 line
OV_CONOUT   equ OV_CON + 0x1000          ;   output, ≤ 60 KB
OV_CONMAX   equ 0xF000
OV_STAGE    equ 0x10000                  ; staging buffer, 256 KB, real-mode reachable
OV_STAGESZ  equ 0x40000
OV_MAXDW    equ 368                      ; dwords per STAGE_WRITE / READ_BLOCK
OV_MAXSEC   equ 512                      ; sectors per DISK_WRITE / READ
OV_THUNK    equ 0x7000                   ; real-mode thunk (stage2 data at 0x7FD7 untouched)

; the hatch log (gate8j): every frame obeyed and a heartbeat of the wait loop,
; in RAM the H81 keeps through a reset (as the face's black box next to it).
; The first open of a boot copies the last boot's log aside: `overlord last`.
OVL_RAM     equ 0x36F08000
OVL_PREV    equ 0x36F0A000
OVL_N       equ 256                      ; entries of 16 B after a 64-byte header
OVL_BYTES   equ 64 + OVL_N * 16
OVL_CNT     equ 8                        ; frames obeyed
OVL_BEATS   equ 12                       ; heartbeats of the wait loop
OVL_TBEAT   equ 16                       ; time of the last heartbeat (TSC >> 20)
OVL_TRX     equ 20                       ; time of the last frame
OVL_IN      equ 24                       ; 0x100 | opcode being served, 0 = waiting
OVL_REARM   equ 28                       ; receive ring rebuilt after a quiet spell
OVL_TXBAD   equ 32                       ; replies the NIC never took
OVL_QUIET   equ 8192                     ; ~2.5 s of TSC >> 20 with no frame

; ── find and bring up the NIC ───────────────────────────────────────────────
; ov_init: eax = 1 if an RTL8168 (10EC:8168) is up
ov_init:
    push rbx
    push r12
    cmp  byte [rel ov_up], 0
    jne  .yes
    xor  edx, edx                        ; an Ethernet device (class 02:00)
.l: mov  eax, 0x0200
    mov  ecx, 16
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    je   .none
    xor  ecx, ecx                        ; plainly: the ring below is the
    call pci_rd32                        ;   8168's own layout, so only that
    cmp  eax, 0x816810EC                 ;   chip speaks it yet
    je   .found
    lea  edx, [rbx + 0x100]
    jmp  .l
.none:
    xor  eax, eax
    jmp  .x
.found:
    mov  [rel ov_bdf], ebx
    mov  eax, ebx
    mov  ecx, 4
    call pci_rd32
    or   eax, 6                          ; memory space + bus master
    and  eax, 0xFFFF
    mov  esi, eax
    mov  eax, ebx
    mov  ecx, 4
    call pci_wr32
    ; PCIe Device Control: clear "Enable No Snoop" (bit 11) so the NIC's
    ; DMA is cache-coherent (the same lesson the H81's HDA taught: Intel
    ; PCHs honour no-snoop). The rings are also clflushed below.
    mov  eax, ebx
    mov  ecx, 0x34
    call pci_rd32
    movzx r8d, al
.cap:
    and  r8d, 0xFC
    jz   .capd
    mov  eax, ebx
    mov  ecx, r8d
    call pci_rd32
    cmp  al, 0x10                        ; PCI Express capability
    je   .pcie
    shr  eax, 8
    movzx r8d, al
    jmp  .cap
.pcie:
    mov  eax, ebx
    lea  ecx, [r8 + 8]
    call pci_rd32
    and  eax, 0x0000F7FF                 ; no-snoop off; status bits left alone
    mov  esi, eax
    mov  eax, ebx
    lea  ecx, [r8 + 8]
    call pci_wr32
.capd:
    mov  eax, ebx
    mov  ecx, 0x18                       ; BAR2: MMIO (64-bit on the 8168)
    call pci_rd32
    mov  r12d, eax
    and  r12d, ~0xF
    xor  edx, edx
    and  eax, 6
    cmp  eax, 4
    jne  .b32
    mov  eax, ebx
    mov  ecx, 0x1C
    call pci_rd32
    mov  edx, eax
.b32:
    shl  rdx, 32
    or   r12, rdx
    mov  [rel ov_mmio], r12
    mov  rax, r12
    call au_map_mmio
    ; reset (CR 0x37 bit 4), poll
    HWST 8, [r12 + 0x37], 0x10
    mov  ecx, 1000000
.r:
    HWTEST 8, [r12 + 0x37], 0x10
    jz   .rd
    dec  ecx
    jnz  .r
.rd:
    HWRMW and, 32, [r12 + 0xF0], 0xFFF7FFFF  ; MISC: RXDV_GATED_EN off
    ; PHY: ALDPS off (page 0x0A43, reg 0x10 bit 2), back to page 0
    mov  ecx, 0x1F
    mov  edx, 0x0A43
    call ov_mdio_w
    mov  ecx, 0x10
    call ov_mdio_r
    and  eax, 0xFFFB
    mov  edx, eax
    mov  ecx, 0x10
    call ov_mdio_w
    mov  ecx, 0x1F
    xor  edx, edx
    call ov_mdio_w
    HWRMW or, 32, [r12 + 0x44], 0x0E        ; RCR: my MAC, multicast, broadcast
    ; MAC for the console
    lea  rsi, [rel ov_m_up]
    call sub_puts
    xor  ebx, ebx
.mac:
    HWLDZX 8, eax, [r12 + rbx]
    call ov_hex2
    inc  ebx
    cmp  ebx, 6
    jae  .macd
    mov  al, ':'
    call sub_putc
    jmp  .mac
.macd:
    lea  rsi, [rel ov_m_up2]
    call sub_puts
    mov  byte [rel ov_up], 1
    ; RAM survives a warm reset: the remote-shell block still holds the last
    ; line (gate7h on the H81: an old `moire templeos new` came back after
    ; every reboot). Start clean: done = door, no line, no output.
    mov  eax, [OV_CON]
    mov  [OV_CON + 4], eax
    mov  dword [OV_CON + 8], 0
    mov  byte [OV_CON + 0x100], 0
.yes:
    mov  eax, 1
.x:
    pop  r12
    pop  rbx
    ret

ov_mdio_w:                               ; ecx = reg, edx = value
    mov  rax, [rel ov_mmio]
    shl  ecx, 16
    or   ecx, 0x80000000
    movzx edx, dx
    or   ecx, edx
    HWST 32, [rax + 0x60], ecx
    mov  ecx, 1000000
.p:
    HWTEST 32, [rax + 0x60], 0x80000000
    jz   .d
    dec  ecx
    jnz  .p
.d: ret
ov_mdio_r:                               ; ecx = reg → eax
    mov  rdx, [rel ov_mmio]
    shl  ecx, 16
    HWST 32, [rdx + 0x60], ecx
    mov  ecx, 1000000
.p:
    HWLD 32, eax, [rdx + 0x60]
    test eax, 0x80000000
    jnz  .d
    dec  ecx
    jnz  .p
.d: and  eax, 0xFFFF
    ret

ov_hex2:                                 ; al → two hex digits
    push rax
    shr  al, 4
    call .n
    pop  rax
.n: and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .p
    add  al, 7
.p: jmp  sub_putc

; ── receive: one descriptor, re-armed per frame (as v19) ─────────────────────
ov_arm_rx:                               ; RX off, fresh ring, RX on
    push rcx
    mov  rdx, [rel ov_mmio]
    HWRMW and, 8, [rdx + 0x37], 0xF7        ; RX off while the ring is rebuilt
    HWST 16, [rdx + 0x3C], 0           ; no interrupts (polled machine)
    xor  ecx, ecx
.d: mov  eax, ecx
    shl  eax, 4
    add  eax, OV_RXD
    mov  dword [rax], 0x80000000 | 0x3FFF ; own, buffer size
    cmp  ecx, OV_RXN - 1
    jne  .e
    or   dword [rax], 0x40000000          ; ring end on the last
.e: mov  dword [rax + 4], 0
    push rax
    mov  eax, ecx
    shl  eax, 14
    add  eax, OV_RXR
    mov  r8d, eax
    pop  rax
    mov  [rax + 8], r8d
    mov  dword [rax + 12], 0
    inc  ecx
    cmp  ecx, OV_RXN
    jb   .d
    clflush [OV_RXD]
    clflush [OV_RXD + 64]
    mfence
    mov  dword [rel ov_rxi], 0
    HWST 32, [rdx + 0xE4], OV_RXD
    HWST 32, [rdx + 0xE8], 0
    HWST 16, [rdx + 0xDA], 0x4000
    HWST 16, [rdx + 0x3E], 0xFFFF      ; clear any stale status
    HWRMW or, 8, [rdx + 0x37], 0x08        ; RX on
    pop  rcx
    ret

; ov_rx_take: if the ring's next descriptor holds a frame, copy it to OV_RXB,
; hand the descriptor back to the NIC, eax = 1; else eax = 0.
ov_rx_take:                              ; the ark (wormhole) open with the hatch
    call ov_rx_take0                     ;   in it: hatch frames are served here,
    test eax, eax                        ;   the wormhole gets only its own
    jz   .r
    cmp  byte [rel wm_on], 0
    jne  .ark
    cmp  byte [rel ov_ark], 0            ; the ark left: the hatch closes with it
    je   .one
    mov  byte [rel ov_ark], 0
    mov  byte [rel ov_wr], 0
    jmp  .one
.ark:
    cmp  byte [rel ov_ark], 0
    je   .one
    cmp  word [OV_RXB + 12], 0xB588      ; the hatch's, or the eye's
    je   .h
    cmp  word [OV_RXB + 12], 0xB688
    jne  .one
.h: push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    call ov_stamp
    call ov_frame
    mov  dword [OVL_RAM + OVL_IN], 0
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rbp
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    jmp  ov_rx_take
.one:
    mov  eax, 1
.r: ret
ov_rx_take0:
    push rsi
    push rdi
    push rcx
    mov  edi, [rel ov_rxi]
    shl  edi, 4
    add  edi, OV_RXD
    clflush [rdi]
    mov  eax, [rdi]
    test eax, 0x80000000
    jnz  .none
    and  eax, 0x3FFF                     ; frame length (with the 4-byte CRC)
    mov  [rel ov_rxlen], eax
    mov  esi, [rdi + 8]                  ; that descriptor's buffer
    lea  ecx, [rsi + 1536]
    push rsi
.f: clflush [rsi]
    add  esi, 64
    cmp  esi, ecx
    jb   .f
    pop  rsi
    mfence
    push rdi
    mov  edi, OV_RXB
    mov  ecx, 1536 / 4
    rep  movsd
    pop  rdi
    mov  eax, 0x80000000 | 0x3FFF        ; back to the NIC
    cmp  dword [rel ov_rxi], OV_RXN - 1
    jne  .g
    or   eax, 0x40000000
.g: mov  [rdi], eax
    clflush [rdi]
    mfence
    mov  eax, [rel ov_rxi]
    inc  eax
    and  eax, OV_RXN - 1
    mov  [rel ov_rxi], eax
    mov  eax, 1
    jmp  .x
.none:
    xor  eax, eax
.x: pop  rcx
    pop  rdi
    pop  rsi
    ret

; ── transmit: header, then ov_send (ecx = frame length, ≥ 60) ────────────────
ov_hdr:                                  ; broadcast, our MAC, 0x88B5; al = opcode
    mov  rdx, [rel ov_mmio]
    mov  dword [OV_TXB], 0xFFFFFFFF
    mov  word  [OV_TXB + 4], 0xFFFF
    HWLD 32, ecx, [rdx]
    mov  [OV_TXB + 6], ecx
    HWLD 16, cx, [rdx + 4]
    mov  [OV_TXB + 10], cx
    mov  word [OV_TXB + 12], 0xB588
    mov  [OV_TXB + 14], al
    push rdi
    mov  edi, OV_TXB + 15                ; zero the minimum payload
    xor  eax, eax
    mov  ecx, 45
    rep  stosb
    pop  rdi
    ret
ov_send:
    push rbx
    cmp  ecx, 60
    jae  .s
    mov  ecx, 60
.s: cmp  byte [rel ov_seal], 0
    je   .l
    call ov_sealtx                       ; ecx += 20
.l: mov  ebx, 3                          ; retries
.a:
    mov  rdx, [rel ov_mmio]
    mov  eax, ecx
    or   eax, 0xF0000000                 ; own, ring end, first, last
    mov  [OV_TXD], eax
    mov  dword [OV_TXD + 4], 0
    mov  dword [OV_TXD + 8], OV_TXB
    mov  dword [OV_TXD + 12], 0
    push rcx                             ; frame and descriptor out to RAM
    mov  eax, OV_TXB
.f: clflush [rax]
    add  eax, 64
    cmp  eax, OV_TXB + 1536
    jb   .f
    clflush [OV_TXD]
    mfence
    pop  rcx
    HWST 32, [rdx + 0x20], OV_TXD
    HWST 32, [rdx + 0x24], 0
    HWRMW or, 8, [rdx + 0x37], 0x04        ; TX enable
    HWST 8, [rdx + 0x38], 0x40        ; NPQ doorbell
    push rcx
    mov  ecx, 1000000
.p: clflush [OV_TXD]
    test dword [OV_TXD], 0x80000000
    jz   .ok
    dec  ecx
    jnz  .p
    pop  rcx
    dec  ebx
    jnz  .a
    inc  dword [rel ov_txbad]
    cmp  byte [rel ov_logon], 0
    je   .nl
    inc  dword [OVL_RAM + OVL_TXBAD]
.nl:cmp  dword [rel ov_txbad], 4         ; say so, a few times
    ja   .q
    push rsi
    lea  rsi, [rel ov_m_txbad]
    call sub_puts
    pop  rsi
.q: pop  rbx
    ret
.ok:
    pop  rcx
    pop  rbx
    ret

; ── the sealed hatch (gate8c) ───────────────────────────────────────────────
; `overlord seal <secret>`: from now on (this boot; a reboot opens it again)
; the hatch obeys only frames that end in
;     seq (4 bytes LE, larger than the last one obeyed) || tag (16 bytes)
;     tag = phimix(key, frame[14 .. L-20] , seq)        L = frame length as
;                                                       sent (≥ 60, CRC out)
;     key = phimix(K_64 as 8 bytes LE, secret, Sigma_Omega) → 32 bytes
; so only a host that knows the secret AND this OS's identity string drives it.
; Replies carry the same 20 bytes after their usual layout (seq = the OS's
; own counter), so the host can tell the answer came from this OS.
; `overlord seal off` opens it again (typed at the H81 or over the hatch).
ov_sealcmd:
    add  rsi, 4
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  byte [rsi], 0
    je   .st
    cmp  word [rsi], 'of'
    jne  .on
    cmp  byte [rsi + 2], 'f'
    jne  .on
    cmp  byte [rsi + 3], ' '
    ja   .on
    mov  byte [rel ov_seal], 0
    lea  rsi, [rel ov_m_seal0]
    jmp  sub_puts
.on:mov  rdx, rsi                        ; secret: to the end of the word
    xor  ecx, ecx
.n: cmp  byte [rdx + rcx], ' '
    jbe  .k
    inc  ecx
    cmp  ecx, 63
    jb   .n
.k: lea  rdi, [rel ph_k64]
    mov  esi, 8
    lea  r8,  [rel ph_sigma]
    mov  r9d, 16
    lea  rax, [rel ov_key]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 32
    call zh_phimix2
    mov  dword [rel ov_rxseq], 0
    mov  dword [rel ov_refused], 0
    mov  byte [rel ov_seal], 1
    lea  rsi, [rel ov_m_seal1]
    jmp  sub_puts
.st:lea  rsi, [rel ov_m_seal0]
    cmp  byte [rel ov_seal], 0
    je   .p
    lea  rsi, [rel ov_m_sealst]
    call sub_puts
    mov  eax, [rel ov_refused]
    call sub_putdec
    lea  rsi, [rel ov_m_nl]
.p: jmp  sub_puts

; ov_tag: rdx = data, rcx = length, r8 = 4-byte seq → ov_tagbuf (16 bytes)
ov_tag:
    push rdi
    push rsi
    push r9
    lea  rdi, [rel ov_key]
    mov  esi, 32
    mov  r9d, 4
    lea  rax, [rel ov_tagbuf]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    call zh_phimix2
    pop  r9
    pop  rsi
    pop  rdi
    ret

; ov_unseal: the frame in OV_RXB → eax = 1 if its tag and sequence are good
ov_unseal:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    mov  ebx, [rel ov_rxlen]
    sub  ebx, 4                          ; CRC
    cmp  ebx, 14 + 1 + 20
    jb   .no
    cmp  ebx, 1536
    ja   .no
    mov  eax, [OV_RXB + rbx - 20]
    cmp  eax, [rel ov_rxseq]
    jbe  .no
    mov  edx, OV_RXB + 14
    lea  ecx, [rbx - 34]
    lea  r8d, [OV_RXB + rbx - 20]
    call ov_tag
    lea  rsi, [rel ov_tagbuf]
    lea  edi, [OV_RXB + rbx - 16]
    mov  ecx, 16
    repe cmpsb
    jne  .no
    mov  eax, [OV_RXB + rbx - 20]
    mov  [rel ov_rxseq], eax
    mov  eax, 1
    jmp  .x
.no:xor  eax, eax
.x: pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ov_sealtx: OV_TXB of ecx bytes → seq + tag appended, ecx += 20
ov_sealtx:
    push rdx
    push r8
    push rsi
    push rdi
    push rcx
    inc  dword [rel ov_txseq]
    mov  eax, [rel ov_txseq]
    mov  [OV_TXB + rcx], eax
    mov  edx, OV_TXB + 14
    sub  ecx, 14
    lea  r8d, [OV_TXB + rcx + 14]
    call ov_tag
    pop  rcx
    lea  rsi, [rel ov_tagbuf]
    lea  edi, [OV_TXB + rcx + 4]
    push rcx
    mov  ecx, 16
    rep  movsb
    pop  rcx
    add  ecx, 20
    pop  rdi
    pop  rsi
    pop  r8
    pop  rdx
    ret

; ── the hatch loop ──────────────────────────────────────────────────────────
ov_cmd:                                  ; rsi = line ("overlord [write|disk]")
    cmp  byte [rel ov_busy], 0           ; over the hatch itself: refused (only
    je   .loc                            ;   this keyboard opens or widens it)
    lea  rsi, [rel ov_m_remote]
    jmp  sub_puts
.loc:
    add  rsi, 8
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  dword [rsi], 'boot'             ; the hatch at boot: strands/card.asm
    je   cs_load
    cmp  dword [rsi], 'seal'
    je   ov_sealcmd
    cmp  dword [rsi], 'disk'
    je   ov_disktest
    cmp  dword [rsi], 'last'
    je   ov_lastcmd
    xor  eax, eax                        ; read-only unless 'overlord write'
    cmp  dword [rsi], 'writ'
    jne  .ro
    inc  eax
.ro:cmp  byte [rel wm_on], 0           ; in the ark: the hatch is served by the
    jne  ov_arkcmd                       ;   ark's own wait, the shell stays its
    mov  [rel ov_wr], al
    call ov_init
    test eax, eax
    jnz  ov_serve
    lea  rsi, [rel ov_m_none]
    jmp  sub_puts

; ov_arkcmd: `overlord`, `overlord write` or `overlord close` typed in the ark
; (Josef 12-29: "I need overlord to work in ark"). The NIC is already up (the
; wormhole has it); its waits serve the hatch's frames (ov_rx_take) and a line
; rung over the hatch runs between keys (ov_ark_run). Only this keyboard opens
; or widens it, as at the prompt; quit closes it with the ark.
ov_arkcmd:                               ; al = 1 for write; rsi = the word
    cmp  dword [rsi], 'clos'
    je   .c
    cmp  dword [rsi], 'off'
    je   .c
    mov  [rel ov_wr], al
    mov  byte [rel ov_ark], 1
    call ov_log_init
    call ov_corners
    lea  rsi, [rel ov_m_arkr]
    test al, al
    jz   .s
    lea  rsi, [rel ov_m_arkw]
.s: jmp  sub_puts
.c: mov  byte [rel ov_ark], 0
    mov  byte [rel ov_wr], 0
    mov  byte [rel ov_pend], 0
    call ov_corners
    lea  rsi, [rel ov_m_arkc]
    jmp  sub_puts

; ov_ark_run: a line rung over the hatch in the ark, run now (called between
; keys, from zen_rest: never inside the wormhole's own receive)
ov_ark_run:
    cmp  byte [rel ov_pend], 0
    je   .x
    cmp  byte [rel ov_busy], 0
    jne  .x
    mov  byte [rel ov_pend], 0
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    mov  byte [rel ov_busy], 1
    call ov_console
    mov  byte [rel ov_busy], 0
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rbp
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
.x: ret

; overlord disk: the BIOS-disk path the hatch uses, run locally on the boot
; drive: parameters (AH=48h), read LBA 0 into the stage (AH=42h), write it
; back unchanged (AH=43h), read again and compare. No network needed.
ov_disktest:
    push rbx
    mov  al, [0x7FD7]
    mov  [OV_RXB + 15], al               ; reuse the request layout
    mov  [rel ov_drive], al
    mov  edi, OV_THUNK + 0x300
    xor  eax, eax
    mov  ecx, 8
    rep  stosd
    mov  word [OV_THUNK + 0x300], 0x1E
    mov  byte [rel ov_ah], 0x48
    mov  dword [rel ov_si], OV_THUNK + 0x300
    call ov_bios13
    lea  rsi, [rel ov_m_dk1]
    call sub_puts
    movzx eax, byte [rel ov_drive]
    call sub_puthex32
    lea  rsi, [rel ov_m_dk2]
    call sub_puts
    mov  eax, [OV_THUNK + 0x310]
    call sub_putdec
    lea  rsi, [rel ov_m_dk3]
    call sub_puts
    movzx eax, byte [rel ov_cf]
    call sub_putdec
    mov  al, 10
    call sub_putc
    ; read LBA 0..7 into the stage
    mov  qword [OV_RXB + 16], 0
    mov  word [OV_RXB + 24], 8
    mov  byte [rel ov_ah], 0x42
    call ov_disk_local
    mov  ebx, [OV_STAGE + 510]
    lea  rsi, [rel ov_m_dk4]
    call sub_puts
    movzx eax, bx
    call sub_puthex32
    ; copy what we read, write it back, read again, compare
    push rsi
    push rdi
    mov  esi, OV_STAGE
    mov  edi, OV_STAGE + 0x20000
    mov  ecx, 8 * 128
    rep  movsd
    pop  rdi
    pop  rsi
    mov  byte [rel ov_ah], 0x43
    call ov_disk_local
    movzx ebx, byte [rel ov_cf]
    lea  rsi, [rel ov_m_dk7]
    call sub_puts
    movzx eax, word [rel ov_ax]
    call sub_puthex32
    mov  edi, OV_STAGE
    xor  eax, eax
    mov  ecx, 8 * 128
    rep  stosd
    mov  byte [rel ov_ah], 0x42
    call ov_disk_local
    push rsi
    push rdi
    mov  esi, OV_STAGE
    mov  edi, OV_STAGE + 0x20000
    mov  ecx, 8 * 128
    repe cmpsd
    pop  rdi
    pop  rsi
    lea  rsi, [rel ov_m_dk5]
    jne  .bad
    test ebx, ebx
    jnz  .bad
    lea  rsi, [rel ov_m_dk6]
.bad:
    call sub_puts
    pop  rbx
    ret
ov_disk_local:                           ; ov_disk without the reply
    push rbx
    push r12
    push r13
    push r8
    mov  byte [rel ov_local], 1
    call ov_disk.go
    mov  byte [rel ov_local], 0
    pop  r8
    pop  r13
    pop  r12
    pop  rbx
    ret

ov_serve:
    push rbx
    push r12
    push r13
    call ov_log_init
    call ov_stamp
    lea  rsi, [rel ov_m_open]
    cmp  byte [rel ov_wr], 0
    je   .om
    lea  rsi, [rel ov_m_openw]
.om:call sub_puts
    call ov_corners
    ; Drain what the shell left behind (the Enter key's release code is
    ; still in the 8042 after typing "overlord": that closed the hatch at
    ; once in gate6b, so it never seemed to re-open).
    mov  ecx, 64
.dr:
    HWIN al, 0x64
    test al, 1
    jz   .drc
    HWIN al, 0x60
    loop .dr
    mov  ecx, 64
.drc:
    mov  dx, [0x7FEC]
    test dx, dx
    jz   .dd
    add  dx, 5
    HWIN al, dx
    cmp  al, 0xFF
    je   .dd
    test al, 1
    jz   .dd
    sub  dx, 5
    HWIN al, dx
    loop .drc
.dd:
    xor  eax, eax
    mov  [rel ov_rxn], eax
    mov  [rel ov_idle], eax
    mov  [rel ov_told], eax
    call ov_arm_rx
.wait:
    call ov_halo                         ; the red halo off once no one looks
    ; local console wins: a key press (8042 make code) or a COM byte closes
    ; the hatch. Release codes, prefixes and mouse bytes are dropped.
    HWIN al, 0x64
    test al, 1
    jz   .nk
    mov  ah, al
    HWIN al, 0x60
    test ah, 0x20                        ; mouse byte
    jnz  .wait
    cmp  al, 0xE0
    jae  .wait                           ; prefixes / ack / errors
    test al, 0x80                        ; release
    jnz  .wait
    cmp  al, 0x46                        ; Scroll Lock (leaving a live face,
    je   .wait                           ; and its key repeat) never closes it
    jmp  .close
.nk:
    ; a USB keyboard is the local console too (gate8i: the hatch opened at
    ; boot used to watch only the 8042, so USB keys did nothing until a PS/2
    ; key closed it). Every 64 turns: take USB events; a key press closes the
    ; hatch and stays queued for the shell, releases alone are dropped.
    inc  dword [rel ov_usbt]
    test dword [rel ov_usbt], 63
    jnz  .nu
    cmp  byte [rel xh_up], 0
    je   .nu
    call usb_poll
    movzx ecx, byte [rel xh_cn]
    test ecx, ecx
    jz   .nu
    lea  rsi, [rel xh_cq]
.uk:lodsb
    cmp  al, 0xE0
    jae  .un
    test al, 0x80
    jnz  .un
    cmp  al, 0x46                        ; Scroll Lock never closes it
    jne  .close
.un:loop .uk
    mov  byte [rel xh_cn], 0             ; only releases/prefixes: dropped
.nu:
    mov  dx, [0x7FEC]
    test dx, dx
    jz   .nc
    add  dx, 5
    HWIN al, dx
    cmp  al, 0xFF
    je   .nc
    test al, 1
    jz   .nc
    sub  dx, 5
    HWIN al, dx
    jmp  .close
.nc:
    call ov_rx_take
    test eax, eax
    jnz  .got
    call [rel ov_tvp]                    ; the wait does real work: a run of
                                         ;   Josef's zen_orbit in registers,
                                         ;   folded into Omega (zen_rest.asm)
    inc  dword [rel ov_idle]             ; (no rest here: halting is not the cold
                                         ;   form, and it cost every frame up to a
                                         ;   timer tick, the hatch 10x slower)
    test dword [rel ov_idle], 4095       ; a heartbeat every 4096 turns; the
    jnz  .wait                           ;   quiet test is by time, not turns
.bt:call ov_beat                         ;   (a turn's length changed with USB)
    test eax, eax
    jz   .wait
    call ov_status                       ; say what the NIC sees (first times)
    call ov_arm_rx                       ; ring rebuilt, status acked, RX on:
    inc  dword [OVL_RAM + OVL_REARM]     ;   resyncs a ring the NIC stopped on
    jmp  .wait
.got:
    call ov_stamp
    mov  dword [rel ov_idle], 0
    mov  dword [rel ov_told], 0          ; after traffic, report idle state again
    inc  dword [rel ov_rxn]
    cmp  dword [rel ov_rxn], 6           ; show the first frames on screen
    ja   .q
    call ov_show_rx
.q: call ov_frame
    mov  dword [OVL_RAM + OVL_IN], 0
    jmp  .wait
.close:
    mov  byte [rel ov_wr], 0             ; closed: writing ends with it
    call ov_corners                      ;   (its corners go; the halo keeps its time)
    lea  rsi, [rel ov_m_closed]
    call sub_puts
    pop  r13
    pop  r12
    pop  rbx
    ret

; ov_tick: called from long loops. While a remote line runs, frames that
; come in are answered (ping, READ32 of done/output, ...); a new doorbell
; waits until the running line is done.
ov_tick:
    call ov_halo
    cmp  byte [rel ov_busy], 0
    je   ov_eye_tick
    cmp  byte [rel ov_ark], 0            ; in the ark its waits serve the hatch:
    jne  .x                              ;   a frame of the ark's is never taken here
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    call ov_halo
    call ov_rx_take
    test eax, eax
    jz   .p
    call ov_stamp
    mov  eax, [OVL_RAM + OVL_IN]         ; the line being run stays recorded
    push rax
    call ov_frame
    pop  rax
    mov  [OVL_RAM + OVL_IN], eax
.p: pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
.x: ret

; ── the hatch log (gate8j) ───────────────────────────────────────────────────
ov_log_init:                             ; once per boot, at the first open
    cmp  byte [rel ov_logon], 0
    jne  .r
    push rax
    push rcx
    push rsi
    push rdi
    mov  byte [rel ov_logprev], 0
    mov  rax, [rel ov_logmagic]
    cmp  [OVL_RAM], rax
    jne  .n
    mov  esi, OVL_RAM
    mov  edi, OVL_PREV
    mov  ecx, OVL_BYTES / 8
    rep  movsq
    mov  byte [rel ov_logprev], 1
.n: mov  edi, OVL_RAM
    xor  eax, eax
    mov  ecx, OVL_BYTES / 8
    rep  stosq
    mov  rax, [rel ov_logmagic]
    mov  [OVL_RAM], rax
    mov  byte [rel ov_logon], 1
    pop  rdi
    pop  rsi
    pop  rcx
    pop  rax
.r: ret

ov_stamp:                                ; a frame came in now
    push rax
    push rdx
    call hw_rdtsc
    shrd eax, edx, 20
    mov  [rel ov_rxt], eax
    mov  [OVL_RAM + OVL_TRX], eax
    pop  rdx
    pop  rax
    ret


ov_tvp:     dq zen_rest                  ; the wait's work: the vantage of zero
ov_beat:                                 ; heartbeat; eax = 1 after a quiet spell
    push rdx
    call hw_rdtsc
    shrd eax, edx, 20
    inc  dword [OVL_RAM + OVL_BEATS]
    mov  [OVL_RAM + OVL_TBEAT], eax
    mov  edx, eax
    sub  edx, [rel ov_rxt]
    cmp  edx, OVL_QUIET
    jb   .q
    mov  [rel ov_rxt], eax               ; next rebuild after another spell
    mov  eax, 1
    pop  rdx
    ret
.q: xor  eax, eax
    pop  rdx
    ret

ov_logf:                                 ; one entry per frame obeyed
    cmp  byte [rel ov_logon], 0
    je   .r
    push rax
    push rbx
    push rdi
    movzx eax, byte [OV_RXB + 14]
    or   eax, 0x100
    mov  [OVL_RAM + OVL_IN], eax
    mov  ebx, [OVL_RAM + OVL_CNT]
    and  ebx, OVL_N - 1
    shl  ebx, 4
    lea  rdi, [OVL_RAM + 64 + rbx]
    mov  [rdi], eax
    mov  eax, [OV_RXB + 15]
    mov  [rdi + 4], eax
    mov  eax, [OV_RXB + 19]
    mov  [rdi + 8], eax
    mov  eax, [rel ov_rxt]
    mov  [rdi + 12], eax
    inc  dword [OVL_RAM + OVL_CNT]
    pop  rdi
    pop  rbx
    pop  rax
.r: ret

; overlord last: the last boot's hatch log (what the hatch was doing at the reset)
ov_lastcmd:
    call ov_log_init
    cmp  byte [rel ov_logprev], 0
    jne  .h
    lea  rsi, [rel ov_m_l0]
    jmp  sub_puts
.h: push rbx
    push r12
    lea  rsi, [rel ov_m_l1]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_CNT]
    call sub_putdec
    lea  rsi, [rel ov_m_l2]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_BEATS]
    call sub_putdec
    lea  rsi, [rel ov_m_l3]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_TBEAT]
    call sub_putdec
    lea  rsi, [rel ov_m_l4]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_TRX]
    call sub_putdec
    lea  rsi, [rel ov_m_l5]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_REARM]
    call sub_putdec
    lea  rsi, [rel ov_m_l6]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_TXBAD]
    call sub_putdec
    lea  rsi, [rel ov_m_l7]
    call sub_puts
    mov  eax, [OVL_PREV + OVL_IN]
    test eax, eax
    jnz  .in
    lea  rsi, [rel ov_m_l8]
    call sub_puts
    jmp  .ls
.in:lea  rsi, [rel ov_m_l9]
    call sub_puts
    call ov_hex2
    lea  rsi, [rel ov_m_nl]
    call sub_puts
.ls:mov  r12d, [OVL_PREV + OVL_CNT]      ; the last 16 frames, oldest first
    xor  ebx, ebx
    cmp  r12d, 16
    jb   .e
    lea  ebx, [r12d - 16]
.e: cmp  ebx, r12d
    jae  .d
    mov  eax, ebx
    and  eax, OVL_N - 1
    shl  eax, 4
    lea  rdi, [OVL_PREV + 64 + rax]
    lea  rsi, [rel ov_m_la]
    call sub_puts
    mov  eax, [rdi + 12]
    call sub_putdec
    lea  rsi, [rel ov_m_lb]
    call sub_puts
    mov  al, [rdi]
    call ov_hex2
    lea  rsi, [rel ov_m_lc]
    call sub_puts
    mov  eax, [rdi + 4]
    call sub_puthex32
    lea  rsi, [rel ov_m_lc]
    call sub_puts
    mov  eax, [rdi + 8]
    call sub_puthex32
    lea  rsi, [rel ov_m_nl]
    call sub_puts
    inc  ebx
    jmp  .e
.d: pop  r12
    pop  rbx
    ret

; ov_show_rx: "[overlord] frame N: type XXXX op XX from MAC" (first frames)
ov_show_rx:
    push rbx
    lea  rsi, [rel ov_m_rx1]
    call sub_puts
    mov  eax, [rel ov_rxn]
    call sub_putdec
    lea  rsi, [rel ov_m_rx2]
    call sub_puts
    movzx eax, byte [OV_RXB + 12]
    call ov_hex2
    movzx eax, byte [OV_RXB + 13]
    call ov_hex2
    lea  rsi, [rel ov_m_rx3]
    call sub_puts
    movzx eax, byte [OV_RXB + 14]
    call ov_hex2
    lea  rsi, [rel ov_m_rx4]
    call sub_puts
    xor  ebx, ebx
.m: movzx eax, byte [OV_RXB + 6 + rbx]
    call ov_hex2
    inc  ebx
    cmp  ebx, 6
    jae  .d
    mov  al, ':'
    call sub_putc
    jmp  .m
.d: mov  al, 10
    call sub_putc
    pop  rbx
    ret

; ov_status: while nothing has arrived, say what the NIC sees (3 times)
ov_status:
    inc  dword [rel ov_told]
    cmp  dword [rel ov_told], 3
    ja   .x
    push rbx
    mov  rbx, [rel ov_mmio]
    lea  rsi, [rel ov_m_st1]
    call sub_puts
    HWLDZX 8, eax, [rbx + 0x6C]         ; PHYstatus: bit 1 link
    lea  rsi, [rel ov_m_down]
    test al, 2
    jz   .l
    lea  rsi, [rel ov_m_upl]
.l: push rax
    call sub_puts
    pop  rax
    call ov_hex2
    lea  rsi, [rel ov_m_st2]
    call sub_puts
    HWLDZX 8, eax, [rbx + 0x37]
    call ov_hex2
    lea  rsi, [rel ov_m_st3]
    call sub_puts
    HWLD 32, eax, [rbx + 0x44]
    call sub_puthex32
    lea  rsi, [rel ov_m_st4]
    call sub_puts
    mov  eax, [rel ov_rxi]
    shl  eax, 4
    mov  eax, [OV_RXD + rax]
    call sub_puthex32
    lea  rsi, [rel ov_m_st5]
    call sub_puts
    HWLDZX 16, eax, [rbx + 0x3E]
    call sub_puthex32
    lea  rsi, [rel ov_m_st6]
    call sub_puts
    mov  eax, [rel ov_rxn]
    call sub_putdec
    mov  al, 10
    call sub_putc
    pop  rbx
.x: ret

; ov_frame: one received frame at OV_RXB → act, reply
ov_frame:
    cmp  word [OV_RXB + 12], 0xB688      ; the eye: its own hatch
    je   ov_eye_frame
    cmp  word [OV_RXB + 12], 0xB588      ; ours only
    jne  .x
    cmp  byte [rel ov_seal], 0           ; sealed: a frame without the right
    je   .open                           ;   tag and a newer sequence is dropped
    call ov_unseal
    test eax, eax
    jnz  .open
    inc  dword [rel ov_refused]
    ret
.open:
    call ov_logf
    movzx eax, byte [OV_RXB + 14]
    cmp  eax, 0x5A                       ; a sealed say frame that flowed here
    jne  .nsay                           ;   over the cable (none once the
    cmp  byte [rel ark_over], 0          ;   ark epoch has ended)
    je   ov_said
    ret
.nsay:
    cmp  eax, 0x0B                       ; a reply (0x80+) or an op no hatch
    ja   .no                             ;   knows is not a ping: two open
                                         ;   hatches echoed each other's ECHO
                                         ;   for ever (X58 + Clevo, 12-28)
    ; What the hatch may do (Josef 2026-12-24): ping and the disk's size
    ; always; reading (memory, a block, PCI, disk sectors) only while the
    ; eye is open at this keyboard or writing was opened here, each read
    ; lighting the red halo; writing (memory and so every remote line, the
    ; stage, disk sectors, the boot drive, reboot) only after 'overlord
    ; write' at this keyboard, white corners all the while (the halo stays red).
    mov  edx, 1
    mov  ecx, eax
    shl  edx, cl
    test edx, (1 << 1) | (1 << 3) | (1 << 4) | (1 << 8) | (1 << 11)
    jz   .nr
    cmp  byte [rel ov_wr], 0
    jne  .rd
    cmp  byte [rel ov_eye + 4], 0
    je   .no
.rd:call ov_halo_on
    jmp  .go
.nr:test edx, (1 << 2) | (1 << 6) | (1 << 7) | (1 << 9) | (1 << 10)
    jz   .go
    cmp  byte [rel ov_wr], 0
    je   .no
.go:lea  rdx, [rel ov_ops]
    jmp  [rdx + rax*8]
.no:inc  dword [rel ov_refused]
    ret
.ping:
    mov  al, 0x80
    call ov_hdr
    mov  dword [OV_TXB + 15], 'ECHO'
    mov  byte  [OV_TXB + 19], ':'
    push rsi
    push rdi
    mov  esi, OV_RXB + 15
    mov  edi, OV_TXB + 20
    mov  ecx, 39
    rep  movsb
    pop  rdi
    pop  rsi
    mov  ecx, 60
    jmp  ov_send
.x: ret

; ov_said: a say frame off the cable, opened exactly as one off the air
ov_said:
    push rsi
    push rdi
    lea  rdi, [rel zd_out]
    xor  eax, eax
    mov  ecx, ZD_BLOCK / 4
    rep  stosd
    movzx ecx, word [OV_RXB + 15]
    cmp  ecx, ZD_BLOCK
    jbe  .l
    mov  ecx, ZD_BLOCK
.l: mov  esi, OV_RXB + 17
    lea  rdi, [rel zd_out]
    rep  movsb
    mov  byte [rel say_via], 2           ; came by cable: answered by cable
    call say_rx
    mov  byte [rel say_via], 0
    pop  rdi
    pop  rsi
    ret

ov_read32:
    mov  ebx, [OV_RXB + 15]
    xor  eax, eax
    mov  ecx, 4
    call ov_noeye                        ; the eye's ring: not through this hatch
    jc   .z
    HWLD 32, eax, [rbx]
.z:
    mov  r12d, eax
    mov  al, 0x81
    jmp  ov_reply_av
ov_write32:
    mov  ebx, [OV_RXB + 15]
    mov  eax, [OV_RXB + 19]
    mov  ecx, 4
    call ov_noeye                        ; the eye can't be opened from here
    jnc  .wr
    xor  r12d, r12d
    jmp  .r
.wr:HWST 32, [rbx], eax
    HWLD 32, r12d, [rbx]
    cmp  ebx, OV_CON                     ; the remote-shell doorbell
    jne  .r
    cmp  byte [rel ov_busy], 0           ; a line is already running: it
    jne  .r                              ; finishes first (done shows when)
    mov  al, 0x82                        ; answered at once, then the line runs;
    call ov_reply_av                     ; done (OV_CON+4) = this sequence after
    cmp  byte [rel ov_ark], 0            ; in the ark: between keys (ov_ark_run)
    je   .now
    mov  byte [rel ov_pend], 1
    ret
.now:
    mov  byte [rel ov_busy], 1
    call ov_console
    mov  byte [rel ov_busy], 0
    ret
.r: mov  al, 0x82
ov_reply_av:                             ; ebx = address, r12d = value
    call ov_hdr
    mov  [OV_TXB + 15], ebx
    mov  [OV_TXB + 19], r12d
    mov  ecx, 60
    jmp  ov_send

ov_readblk:
    mov  ebx, [OV_RXB + 15]
    movzx r12d, word [OV_RXB + 19]
    cmp  r12d, OV_MAXDW
    jbe  .c
    mov  r12d, OV_MAXDW
.c: lea  eax, [rbx + r12*4]              ; the screen being read from here: a
    cmp  eax, 0xB8000                    ;   thin red halo round it (the VGA
    jbe  .nh                             ;   border) for as long as it is read,
    cmp  ebx, 0xC0000                    ;   so the H81's screen shows that
    jae  .nh                             ;   someone is looking at it
    call ov_halo_on
.nh:lea  ecx, [r12*4]
    call ov_noeye
    jnc  .ne
    xor  r12d, r12d                      ; the eye's ring: nothing of it here
.ne:mov  al, 0x83
    call ov_hdr
    mov  [OV_TXB + 15], ebx
    mov  [OV_TXB + 19], r12w
    push rsi
    push rdi
    mov  esi, ebx
    mov  edi, OV_TXB + 21
    mov  ecx, r12d
    rep  movsd
    pop  rdi
    pop  rsi
    lea  ecx, [r12*4 + 21]
    jmp  ov_send

; ── the eye: a second hatch, read-only, opened and closed only at this
; keyboard ("eye open" / "eye close"; refused when the line came over the
; hatch). While open, the face's serial line is kept in a ring (ov_eye + 8)
; and served on its own EtherType 0x88B6: a request [14] = 1, [15] = offset →
; reply [14] = 0x81, [15] bytes so far, [19] offset, [23] count, [25..] bytes.
; The main hatch can neither read nor write the ring or the switch.
OV_EYEN     equ 65536
HIRES ov_eye, OV_EYEN + 8                ; +0 bytes so far, +4 open, +8 the ring
ov_noeye:                                ; ebx = address, ecx = bytes → CF if it
    push rax                             ;   touches the eye, or, while a network
    push rdx                             ;   adapter is lent to a face (`wifi`),
    lea  rax, [rel ov_eye]               ;   what holds its network's key: the
    mov  edx, OV_EYEN + 8                ;   face's RAM, `wifi`'s own, the line
    call .in                             ;   being typed
    jc   .y
    mov  eax, 0x36F80000                 ; GX_CRUMB: where a face was, kept
    mov  edx, 0x1010                     ;   through a reset: never this hatch's
    call .in
    jc   .y
    cmp  byte [rel ld_on], 0
    je   .n
    mov  eax, TF_GRAM
    mov  edx, GX_RAM
    call .in
    jc   .y
    mov  eax, LD_BASE
    mov  edx, 0x0E7F0000 - LD_BASE
    call .in
    jc   .y
    mov  rax, [rel sub_shbuf]
    test rax, rax
    jz   .n
    mov  edx, 1024
    call .in
    jc   .y
.n: pop  rdx
    pop  rax
    clc
    ret
.y: pop  rdx
    pop  rax
    stc
    ret
.in:                                     ; [ebx, ebx + ecx) meets [eax, eax + edx)?
    push rdx
    add  edx, eax
    push rbx
    add  ebx, ecx
    cmp  ebx, eax                        ; ends at or before it: no
    pop  rbx
    jbe  .o
    cmp  ebx, edx                        ; starts at or after its end: no
    jae  .o
    pop  rdx
    stc
    ret
.o: pop  rdx
    clc
    ret
ov_eye_frame:
    cmp  byte [rel ov_eye + 4], 0
    je   .x
    cmp  byte [OV_RXB + 14], 1
    jne  .x
    call ov_halo_on
    mov  al, 0x81
    call ov_hdr
    mov  word [OV_TXB + 12], 0xB688
    mov  eax, [rel ov_eye]
    mov  [OV_TXB + 15], eax
    mov  edx, [OV_RXB + 15]              ; from where it asks: not older than
    mov  ecx, eax                        ;   the ring holds, not past the end
    sub  ecx, OV_EYEN
    jae  .o
    xor  ecx, ecx
.o: cmp  edx, ecx
    jae  .o2
    mov  edx, ecx
.o2:mov  [OV_TXB + 19], edx
    sub  eax, edx
    jae  .o3
    xor  eax, eax
.o3:cmp  eax, 1400
    jbe  .o4
    mov  eax, 1400
.o4:mov  [OV_TXB + 23], ax
    push rsi
    push rdi
    push rax
    mov  ecx, eax
    lea  rdi, [OV_TXB + 25]
    lea  rsi, [rel ov_eye + 8]
.cp:test ecx, ecx
    jz   .cd
    mov  eax, edx
    and  eax, OV_EYEN - 1
    mov  al, [rsi + rax]
    mov  [rdi], al
    inc  rdi
    inc  edx
    dec  ecx
    jmp  .cp
.cd:pop  rax
    pop  rdi
    pop  rsi
    lea  ecx, [rax + 25]
    cmp  ecx, 60
    jae  .s
    mov  ecx, 60
.s: jmp  ov_send
.x: ret
ov_eye_tick:                             ; no line running: only the eye's
    cmp  byte [rel ov_eye + 4], 0        ;   frames are taken (the hatch itself
    je   .x                              ;   stays as it is: closed or open)
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
.t: call ov_rx_take
    test eax, eax
    jz   .p
    cmp  word [OV_RXB + 12], 0xB688
    jne  .t                              ; anything else: not now
    call ov_eye_frame
    jmp  .t
.p: pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
.x: ret
; eye_cmd: rsi = "eye open|close|show"
eye_cmd:
    cmp  byte [rel ov_busy], 0           ; a line that came over the hatch
    je   .k
    lea  rsi, [rel ov_m_eyeno]
    jmp  sub_puts
.k: add  rsi, 3
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  dword [rsi], 'open'
    jne  .c
    call ov_init                         ; the card ready (it may be already)
    mov  byte [rel ov_eye + 4], 1
    lea  rsi, [rel ov_m_eyeo]
    jmp  sub_puts
.c: cmp  dword [rsi], 'clos'
    jne  .s
    mov  byte [rel ov_eye + 4], 0
    lea  rsi, [rel ov_m_eyec]
    jmp  sub_puts
.s: cmp  dword [rsi], 'show'             ; the ring here, as the eye serves it
    jne  .h
    mov  ecx, [rel ov_eye]
    mov  edx, ecx
    sub  edx, 1600                       ; its last screenful
    jae  .s1
    xor  edx, edx
.s1:cmp  edx, ecx
    jae  .sx
    mov  eax, edx
    and  eax, OV_EYEN - 1
    lea  rsi, [rel ov_eye + 8]
    movzx eax, byte [rsi + rax]
    push rcx
    push rdx
    cmp  al, 10
    je   .s2
    cmp  al, 32
    jb   .s3
    cmp  al, 126
    ja   .s3
.s2:call sub_putc
.s3:pop  rdx
    pop  rcx
    inc  edx
    jmp  .s1
.sx:mov  al, 10
    jmp  sub_putc
.h: lea  rsi, [rel ov_m_eyeh]
    jmp  sub_puts

; ov_halo_on / ov_halo: the VGA overscan colour (attribute register 0x11):
; red while the screen or the eye is being read, yellow for at least 60 s after
; the last look (a new look turns it red again), then black
; The halo's colours, in one place (Josef 2026-12-24, item 14: red is bare
; metal's alone and nothing covers it; an instance's halo has no red in it):
OV_HALO_LOOK    equ 4                    ; bare metal, being looked at: red
OV_HALO_AFTER   equ 0x3E                 ; bare metal, the 60 s after: yellow
OV_HALO_ILOOK   equ 3                    ; an instance, being looked at: cyan
OV_HALO_IAFTER  equ 1                    ; an instance, the 60 s after: blue
OV_WR_CORNER    equ 0x0F                 ; 'overlord write' open: white corners
HIRES ov_halot, 16                       ; +0 last look (TSC), +8 the colour shown
ov_halo_on:
    push rax
    push rdx
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    or   rax, 1
    mov  [rel ov_halot], rax
    mov  al, OV_HALO_LOOK
    call ov_halo_c
    pop  rdx
    pop  rax
    ret
ov_halo_c:                               ; al = colour, written only on a change
    cmp  al, [rel ov_halot + 8]
    je   .s
    mov  [rel ov_halot + 8], al
    call ov_overscan
.s: ret
ov_halo:
    call ov_corners                      ; writing open: white corners (never the halo)
    cmp  qword [rel ov_halot], 0
    je   .x
    push rax
    push rdx
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    sub  rax, [rel ov_halot]
    mov  rdx, 8000000000                 ; ~2 s: still being looked at
    cmp  rax, rdx
    jb   .k
    mov  rdx, 250000000000               ; ≥ 60 s at this CPU's clock: yellow
    cmp  rax, rdx
    jae  .b
    mov  al, OV_HALO_AFTER
    call ov_halo_c
    jmp  .k
.b: mov  qword [rel ov_halot], 0
    xor  eax, eax
    call ov_halo_c
.k: pop  rdx
    pop  rax
.x: ret
ov_corners:                              ; the screen's four corner cells while
    push rax                             ;   writing is open, plain when it ends
    mov  al, [rel ov_wr]
    cmp  al, [rel ov_halot + 9]          ; (only on a change)
    je   .x
    mov  [rel ov_halot + 9], al
    mov  ax, (OV_WR_CORNER << 8) | 0xDB
    cmp  byte [rel ov_wr], 0
    jne  .s
    mov  ax, 0x0A20
.s: mov  [0xB8000], ax
    mov  [0xB8000 + 79 * 2], ax
    mov  [0xB8000 + 24 * 160], ax
    mov  [0xB8000 + 24 * 160 + 79 * 2], ax
.x: pop  rax
    ret
ov_overscan:                             ; al = colour
    push rax
    push rdx
    mov  ah, al
    HWIN al, 0x3DA                       ; the attribute port to its index
    mov  al, 0x31                        ; 0x11 overscan, display kept on (0x20)
    HWOUT 0x3C0, al
    mov  al, ah
    HWOUT 0x3C0, al
    pop  rdx
    pop  rax
    ret

ov_pciread:
    movzx eax, byte [OV_RXB + 15]        ; bus
    shl  eax, 16
    movzx ecx, byte [OV_RXB + 16]        ; device
    shl  ecx, 11
    or   eax, ecx
    movzx ecx, byte [OV_RXB + 17]        ; function
    shl  ecx, 8
    or   eax, ecx
    movzx ecx, byte [OV_RXB + 18]        ; register
    call pci_rd32
    mov  r12d, eax
    mov  al, 0x84
    call ov_hdr
    mov  eax, [OV_RXB + 15]
    mov  [OV_TXB + 15], eax
    mov  [OV_TXB + 19], r12d
    mov  ecx, 60
    jmp  ov_send

ov_stage:
    mov  ebx, [OV_RXB + 15]              ; offset in the staging buffer
    movzx r12d, word [OV_RXB + 19]
    cmp  r12d, OV_MAXDW
    jbe  .c
    mov  r12d, OV_MAXDW
.c: lea  eax, [rbx + r12*4]
    cmp  eax, OV_STAGESZ
    ja   .r                              ; outside the buffer: nothing written
    push rsi
    push rdi
    mov  esi, OV_RXB + 21
    lea  edi, [rbx + OV_STAGE]
    mov  ecx, r12d
    rep  movsd
    pop  rdi
    pop  rsi
.r: mov  al, 0x86
    call ov_hdr
    mov  [OV_TXB + 15], ebx
    mov  [OV_TXB + 19], r12w
    mov  ecx, 60
    jmp  ov_send

;  ov_sfold (0x0B, a read): the stage from byte 15's offset, byte 19's length
; (8-byte steps), folded into four 64-bit lanes: lane k%4 = (lane ^ q) * phi64
; (0x9E3779B97F4A7C15, the golden ratio's 64 bits); reply 0x8B: the offset,
; then at byte 23 the 32 bytes (host twin: tools/sfold.py). A 256 KB check
; is one short answer, not 256 KB read back.
ov_sfold:
    mov  al, 0x8B                        ; (the header zeroes the 32 bytes)
    call ov_hdr
    mov  ebx, [OV_RXB + 15]
    mov  ecx, [OV_RXB + 19]
    shr  ecx, 3                          ; (no bound: it reads under the same
    mov  [OV_TXB + 15], ebx              ;   gate as READ32, which reads anywhere)
    lea  esi, [rbx + OV_STAGE]
    mov  r8, 0x9E3779B97F4A7C15
    xor  edx, edx
.f: jrcxz .s
    lodsq
    xor  rax, [OV_TXB + 23 + rdx*8]
    imul rax, r8
    mov  [OV_TXB + 23 + rdx*8], rax
    inc  edx
    and  edx, 3
    loop .f
.s: mov  ecx, 60
    jmp  ov_send

ov_params:                               ; 0x05: INT 13h AH=48h
    movzx eax, byte [OV_RXB + 15]
    mov  [rel ov_drive], al
    mov  edi, OV_THUNK + 0x300           ; result buffer (real-mode reachable)
    xor  eax, eax
    mov  ecx, 8
    rep  stosd
    mov  word [OV_THUNK + 0x300], 0x1E
    mov  byte [rel ov_ah], 0x48
    mov  dword [rel ov_si], OV_THUNK + 0x300
    call ov_bios13
    mov  al, 0x85
    call ov_hdr
    mov  al, [rel ov_drive]
    mov  [OV_TXB + 15], al
    mov  al, [rel ov_cf]
    mov  [OV_TXB + 16], al
    mov  ax, [rel ov_ax]
    mov  [OV_TXB + 17], ax
    mov  eax, [OV_THUNK + 0x310]
    mov  [OV_TXB + 19], eax
    mov  eax, [OV_THUNK + 0x314]
    mov  [OV_TXB + 23], eax
    mov  ax, [OV_THUNK + 0x318]
    mov  [OV_TXB + 27], ax
    mov  ecx, 60
    jmp  ov_send

ov_dwrite:
    mov  byte [rel ov_ah], 0x43
    jmp  ov_disk
ov_dread:
    mov  byte [rel ov_ah], 0x42
ov_disk:                                 ; byte15 drive, 16..23 LBA, 24..25 count
    movzx eax, byte [OV_RXB + 15]
    mov  [rel ov_drive], al
.go:
    mov  rbx, [OV_RXB + 16]              ; LBA
    movzx r12d, word [OV_RXB + 24]
    cmp  r12d, OV_MAXSEC
    jbe  .c
    mov  r12d, OV_MAXSEC
.c: mov  r13d, r12d                      ; sectors left
    xor  r8d, r8d                        ; byte offset in the stage
    mov  byte [rel ov_cf], 0
    mov  word [rel ov_ax], 0
.piece:                                  ; 64 sectors (32 KB) per BIOS call
    test r13d, r13d
    jz   .done
    mov  ecx, 64
    cmp  r13d, ecx
    jae  .n
    mov  ecx, r13d
.n: mov  edi, OV_THUNK + 0x300           ; disk address packet
    mov  byte [rdi], 16
    mov  byte [rdi + 1], 0
    mov  [rdi + 2], cx
    mov  eax, r8d
    and  eax, 0xFFFF
    mov  [rdi + 4], ax                   ; offset
    mov  eax, r8d
    add  eax, OV_STAGE
    shr  eax, 4
    and  eax, 0xF000                     ; segment (64 KB steps)
    mov  [rdi + 6], ax
    mov  [rdi + 8], rbx
    mov  dword [rel ov_si], OV_THUNK + 0x300
    push r9                              ; every firmware disk call is one
    xor  r9d, r9d                        ;   touch on the lattice (S− read,
    cmp  byte [rel ov_ah], 0x43          ;   S+ write, rung = LBA); a user's
    jne  .rd                             ;   claim on the range refuses it
    inc  r9d
.rd:mov  eax, ebx
    call hw_disk
    pop  r9
    jnc  .ok
    mov  byte [rel ov_cf], 1
    mov  word [rel ov_ax], 0x0300        ; as the firmware says "write protected"
    jmp  .done
.ok:
    inc  dword [OV_CON + 0x14]           ; breadcrumbs (see ov_console)
    mov  [OV_CON + 0x18], ebx
    push rcx                             ; every disk this OS serves (the
    push rdx                             ;   stick on USB, SATA on AHCI): one
    push rdi                             ;   storage transform, no firmware
    mov  edi, r8d
    add  edi, OV_STAGE
    mov  al, [rel ov_ah]
    mov  dl, [rel ov_drive]
    call st_io
    pop  rdi
    pop  rdx
    pop  rcx
    cmp  eax, -1
    je   .fw
    mov  [rel ov_cf], al
    mov  word [rel ov_ax], 0
    test al, al
    jz   .fwd
    mov  word [rel ov_ax], 0x0400        ; as the firmware says "not found"
    jmp  .fwd
.fw:
    push rcx
    call ov_bios13
    pop  rcx
.fwd:
    cmp  byte [rel ov_cf], 0
    jne  .done                           ; first failure is what we report
    add  rbx, rcx
    sub  r13d, ecx
    shl  ecx, 9
    add  r8d, ecx
    jmp  .piece
.done:
    cmp  byte [rel ov_local], 0
    jne  .x
    mov  al, 0x87
    call ov_hdr
    mov  al, [rel ov_drive]
    mov  [OV_TXB + 15], al
    mov  rax, [OV_RXB + 16]
    mov  [OV_TXB + 16], rax
    mov  [OV_TXB + 24], r12w
    mov  al, [rel ov_cf]
    mov  [OV_TXB + 26], al
    mov  ax, [rel ov_ax]
    mov  [OV_TXB + 27], ax
    mov  ecx, 60
    jmp  ov_send
.x: ret

ov_bootdrv:
    mov  al, 0x89
    call ov_hdr
    mov  al, [0x7FD7]                    ; stage2's .drive: the BIOS boot drive
    mov  [OV_TXB + 15], al
    mov  ecx, 60
    jmp  ov_send

ov_reboot:
    cmp  dword [OV_RXB + 15], 0xDEADC0DE
    jne  .x
    lea  rsi, [rel ov_m_reboot]
    call sub_puts
    mov  al, 0x8A
    call ov_hdr
    mov  ecx, 60
    call ov_send
    mov  ecx, 0x0FFFFFFF
.d: dec  ecx
    jnz  .d
    wbinvd                               ; caches out to RAM before the reset
.k:
    HWIN al, 0x64
    test al, 2
    jnz  .k
    mov  al, 0xFE                        ; 8042: pulse the reset line
    HWOUT 0x64, al
.h: hlt
    jmp  .h
.x: ret

; ── remote shell ────────────────────────────────────────────────────────────
ov_console:
    push rbx
    mov  rax, [rel io_putc]
    mov  [rel ov_saved_putc], rax
    lea  rax, [rel ov_con_putc]
    mov  [rel io_putc], rax
    mov  dword [OV_CON + 8], 0
    mov  byte [OV_CON + 0x1FF], 0        ; line ≤ 255 bytes
    push rsi                             ; the frame being served is kept: a
    push rdi                             ;   line's own disk calls (sql) build
    push rcx                             ;   their requests in OV_RXB
    mov  esi, OV_RXB
    lea  rdi, [rel ov_rxkeep]
    mov  ecx, 64
    rep  movsb
    pop  rcx
    pop  rdi
    pop  rsi
    mov  dword [OV_CON + 0x10], 1        ; breadcrumbs the far side can READ32:
    mov  dword [OV_CON + 0x14], 0        ;   +0x10 1 running / 2 back, +0x14
    mov  dword [OV_CON + 0x18], 0        ;   firmware disk calls, +0x18 last LBA
    mov  esi, OV_CON + 0x100
    call sub_dispatch
    mov  dword [OV_CON + 0x10], 2
    test eax, eax
    jnz  .r
    lea  rsi, [rel ov_m_unk]
    call sub_puts
.r:
    mov  rax, [rel ov_saved_putc]
    mov  [rel io_putc], rax
    lea  rsi, [rel ov_rxkeep]
    mov  edi, OV_RXB
    mov  ecx, 64
    rep  movsb
    mov  byte [OV_CON + 0x100], 0        ; a line runs once: a doorbell whose
                                         ; line frames were lost runs nothing
    mov  eax, [OV_CON]
    mov  [OV_CON + 4], eax               ; done = the doorbell's sequence
    pop  rbx
    ret
ov_con_putc:                             ; al → OV_CONOUT and the local console
    push rcx
    mov  ecx, [OV_CON + 8]
    cmp  ecx, OV_CONMAX
    jae  .s
    mov  [OV_CONOUT + rcx], al
    inc  dword [OV_CON + 8]
.s: pop  rcx
    jmp  [rel ov_saved_putc]

; ── BIOS INT 13h from long mode: long → real → long ──────────────────────────
OVB_LEN     equ 0x88                     ; the BIOS path's bytes, .bios .. ov_back64 (the UEFI build keeps them)
; in: [ov_ah], [ov_drive], [ov_si] (DS:SI with DS = 0) → [ov_ax], [ov_cf]
ov_bios13:
    cmp  dword [0x7BFC], 'RFFW'          ; started from rfOS firmware: there is no
    jne  .bios                           ;   firmware to call, so say so plainly
    mov  byte [rel ov_cf], 1             ;   (carry, AH = 1) instead of real mode
    mov  word [rel ov_ax], 0x0100
    ret
.bios:
%ifdef RFOS_UEFI
; The UEFI door's own build only. Under the door 'RFFW' is always set, so the
; BIOS path below never runs there; in its place, in exactly its bytes (every
; address after it stays as in the BIOS build, so the modules on the stick,
; built against build/substrate.map, call the same places), the door's screen
; tick: usb_poll calls fb_wd instead of wd_tick.
fb_wd:
    call fb_tick
    jmp  wd_tick
; fb_tick: the screen's changed cells drawn, when the UEFI door handed over
; ('UE' at 0x7BFA, 'RFUEGOP1' at 0x36604000 and runtime64's scr_poll at
; 0x36604038, its complement beside it). Any other boot: nothing.
fb_tick:
    cmp  word [0x7BFA], 'UE'
    jne  .x
    push rax
    mov  rax, 'RFUEGOP1'
    cmp  [0x36604000], rax
    jne  .p
    mov  rax, [0x36604038]
    not  rax
    cmp  rax, [0x36604040]
    jne  .p
    not  rax
    cmp  rax, 0x8000                     ; inside runtime64
    jb   .p
    cmp  rax, 0x10000
    jae  .p
    call rax
.p: pop  rax
.x: ret
    times OVB_LEN - ($ - ov_bios13.bios) db 0xCC
%else
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    pushfq
    cli
    mov  rax, cr4                        ; a face session still open? close it first:
    bt   rax, 13                         ; real mode must start from the substrate's own state
    jnc  .clean
    call vx_close
.clean:
    lea  rsi, [rel ov_thunk]
    mov  edi, OV_THUNK
    mov  ecx, ov_thunk_end - ov_thunk
    rep  movsb
    mov  al, [rel ov_ah]
    mov  [OV_THUNK + (otk_ah - ov_thunk)], al
    mov  al, [rel ov_drive]
    mov  [OV_THUNK + (otk_dl - ov_thunk)], al
    mov  eax, [rel ov_si]
    mov  [OV_THUNK + (otk_si - ov_thunk)], ax
    sgdt [rel ov_gdt_save]
    sidt [rel ov_idt_save]
    mov  [OV_THUNK + (otk_rsp - ov_thunk)], rsp
    mov  rax, cr3
    mov  [OV_THUNK + (otk_cr3 - ov_thunk)], eax
    mov  eax, OV_THUNK + (otk_gdtr - ov_thunk)
    lgdt [rax]
    push qword 0x18                      ; 32-bit code
    mov  eax, OV_THUNK + (otk_pm32 - ov_thunk)
    push rax
    retfq
%endif
ov_back64:                               ; the thunk returns here (64-bit, CS 0x08)
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  fs, ax
    mov  gs, ax
    mov  rsp, [OV_THUNK + (otk_rsp - ov_thunk)]
    lgdt [rel ov_gdt_save]               ; the runtime's own GDT again (same layout 0x08/0x10)
    lidt [rel ov_idt_save]
    mov  ax, [OV_THUNK + (otk_ax - ov_thunk)]
    mov  [rel ov_ax], ax
    mov  al, [OV_THUNK + (otk_cf - ov_thunk)]
    mov  [rel ov_cf], al
    popfq
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

ov_thunk:
    align 8, db 0
otk_gdt:
    dq 0
    dq 0x00AF9A000000FFFF                ; 0x08 64-bit code
    dq 0x00CF92000000FFFF                ; 0x10 data, flat
    dq 0x00CF9A000000FFFF                ; 0x18 32-bit code, flat
    dq 0x00009A000000FFFF                ; 0x20 16-bit code, base 0
    dq 0x000092000000FFFF                ; 0x28 16-bit data, base 0
otk_gdtr:
    dw 6 * 8 - 1
    dq OV_THUNK + (otk_gdt - ov_thunk)
otk_ivt:
    dw 0x3FF
    dd 0
otk_rsp: dq 0
otk_cr3: dd 0
otk_ah:  db 0
otk_dl:  db 0
otk_si:  dw 0
otk_ax:  dw 0
otk_cf:  db 0
    align 4, db 0
[bits 32]
otk_pm32:
    mov  eax, cr0
    and  eax, 0x7FFFFFFF                 ; paging off: out of long mode
    mov  cr0, eax
    mov  ecx, 0xC0000080
    rdmsr   ; gate-ok: CPU mode switch (EFER.LME) in the firmware thunk
    and  eax, ~0x100                     ; LME off
    wrmsr   ; gate-ok: CPU mode switch (EFER.LME) in the firmware thunk
    jmp  0x20:(OV_THUNK + (otk_pm16 - ov_thunk))
[bits 16]
otk_pm16:
    mov  ax, 0x28
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  eax, cr0
    and  eax, ~1
    mov  cr0, eax
    jmp  0x0000:(OV_THUNK + (otk_rm - ov_thunk))
otk_rm:
    xor  ax, ax
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  fs, ax
    mov  gs, ax
    mov  sp, OV_THUNK - 16
    lidt [OV_THUNK + (otk_ivt - ov_thunk)]
    sti
    xor  ax, ax                          ; AL = 0: AH=43h writes without verify
    mov  ah, [OV_THUNK + (otk_ah - ov_thunk)]
    mov  dl, [OV_THUNK + (otk_dl - ov_thunk)]
    mov  si, [OV_THUNK + (otk_si - ov_thunk)]
    int  0x13
    mov  [OV_THUNK + (otk_ax - ov_thunk)], ax
    setc byte [OV_THUNK + (otk_cf - ov_thunk)]
    cli
    ; back: PAE + the runtime's page tables, LME, protection + paging
    lgdt [OV_THUNK + (otk_gdtr - ov_thunk)]
    mov  eax, cr4
    or   eax, 0x20
    mov  cr4, eax
    mov  eax, [OV_THUNK + (otk_cr3 - ov_thunk)]
    mov  cr3, eax
    mov  ecx, 0xC0000080
    rdmsr   ; gate-ok: CPU mode switch (EFER.LME) in the firmware thunk
    or   eax, 0x100
    wrmsr   ; gate-ok: CPU mode switch (EFER.LME) in the firmware thunk
    mov  eax, cr0
    or   eax, 0x80000001
    mov  cr0, eax
    jmp  dword 0x08:ov_back64
[bits 64]
ov_thunk_end:

    align 8, db 0
ov_ops:
    dq ov_frame.ping, ov_read32, ov_write32, ov_readblk, ov_pciread
    dq ov_params, ov_stage, ov_dwrite, ov_dread, ov_bootdrv, ov_reboot
    dq ov_sfold

ov_logmagic: db "ZROVLOG1"
ov_m_l0:     db "[overlord] no hatch log from the last boot in RAM",10,0
ov_m_l1:     db "[overlord] the last boot's hatch: frames obeyed ",0
ov_m_l2:     db ", heartbeats ",0
ov_m_l3:     db ", last heartbeat t=",0
ov_m_l4:     db ", last frame t=",0
ov_m_l5:     db 10,"[overlord] receive ring rebuilt after quiet ",0
ov_m_l6:     db ", replies the NIC never took ",0
ov_m_l7:     db 10,"[overlord] at the reset it was ",0
ov_m_l8:     db "waiting for a frame",10,0
ov_m_l9:     db "serving opcode ",0
ov_m_eyeno:  db "[eye] opens and closes only at this keyboard, not over the hatch",10,0
ov_m_eyeo:   db "[eye] open: the face's serial line kept and served read-only (red border while read, yellow after)",10,0
ov_m_eyec:   db "[eye] closed",10,0
ov_m_eyeh:   db "eye open | close | show",10,0
ov_m_la:     db "  t=",0
ov_m_lb:     db " op ",0
ov_m_lc:     db " ",0
ov_m_seal1:  db "[overlord] sealed: only frames tagged with the secret and this OS's identity are obeyed (until reboot)",10,0
ov_m_seal0:  db "[overlord] not sealed: 'overlord seal <secret>' seals it",10,0
ov_m_sealst: db "[overlord] sealed; frames refused so far: ",0
ov_m_nl:     db 10,0
ov_m_up:     db "[overlord] RTL8168 up, MAC ",0
ov_m_up2:    db ", EtherType 0x88B5 (Josef's Overlord, round 19 + remote shell)",10,0
ov_m_none:   db "[overlord] no RTL8168 (10EC:8168) on this machine",10,0
ov_m_open:   db "[overlord] hatch open, READ-ONLY: the ark and ping only; reading needs 'eye open' here, writing needs 'overlord write'. Any key closes it.",10,0
ov_m_openw:  db "[overlord] hatch open WITH WRITING: memory, disk, flashing and remote lines allowed; white corners while open. Any key closes it.",10,0
ov_m_remote: db "[overlord] only this keyboard opens or widens the hatch.",10,0
ov_m_arkr:   db "[overlord] open in the ark, reading only: the hatch answers while you use the ark. overlord write widens it, overlord close shuts it, quit shuts it too",10,0
ov_m_arkw:   db "[overlord] open in the ark, writing: lines sent over the hatch are typed into the ark and their answers go back. overlord close shuts it, quit shuts it too",10,0
ov_m_arkc:   db "[overlord] closed in the ark",10,0
ov_m_closed: db "[overlord] hatch closed (local key). 'overlord' opens it again.",10,0
ov_m_rx1:    db "[overlord] frame ",0
ov_m_rx2:    db ": type ",0
ov_m_rx3:    db " op ",0
ov_m_rx4:    db " from ",0
ov_m_st1:    db "[overlord] idle: link ",0
ov_m_upl:    db "UP (PHYstatus ",0
ov_m_down:   db "DOWN (PHYstatus ",0
ov_m_st2:    db "), CR ",0
ov_m_st3:    db ", RCR ",0
ov_m_st4:    db ", RX next ",0
ov_m_st5:    db ", ISR ",0
ov_m_st6:    db ", frames so far ",0
ov_m_txbad:  db "[overlord] reply not sent: the NIC never took the TX descriptor",10,0
ov_m_reboot: db "[overlord] reboot requested (0xDEADC0DE)",10,0
ov_m_unk:    db "?",10,0
ov_m_dk1:    db "[overlord] BIOS disk path from long mode: drive ",0
ov_m_dk2:    db ", ",0
ov_m_dk3:    db " sectors (AH=48h carry ",0
ov_m_dk4:    db ")",10,"[overlord] LBA 0 read back to the stage: signature ",0
ov_m_dk5:    db 10,"[overlord] write-back / re-read MISMATCH or BIOS error",10,0
ov_m_dk7:    db ", write AX ",0
ov_m_dk6:    db 10,"[overlord] LBA 0-7 rewritten unchanged, re-read identical: the hatch can write this disk",10,0

section .bss
ov_mmio:       resq 1
ov_busy:       resb 1
ov_ark:        resb 1                   ; 1 = the hatch open in the ark (ov_arkcmd)
ov_pend:       resb 1                   ; a line rung in the ark, waiting for a pause between keys
ov_wr:         resb 1                   ; 1 = 'overlord write' at this keyboard
ov_bdf:        resd 1
ov_rxn:        resd 1
ov_rxi:        resd 1
ov_idle:       resd 1
ov_usbt:       resd 1
ov_rxt:        resd 1
ov_logon:      resb 1
ov_logprev:    resb 1
ov_told:       resd 1
ov_txbad:      resd 1
ov_rxlen:      resd 1
ov_rxseq:      resd 1
ov_txseq:      resd 1
ov_refused:    resd 1
ov_seal:       resb 1
ov_key:        resb 32
ov_tagbuf:     resb 16
ov_si:         resd 1
ov_ax:         resw 1
ov_ah:         resb 1
ov_drive:      resb 1
ov_cf:         resb 1
ov_up:         resb 1
ov_local:      resb 1
               alignb 8
ov_saved_putc: resq 1
ov_rxkeep:     resb 64
ov_gdt_save:   resb 16
ov_idt_save:   resb 16
section .text
