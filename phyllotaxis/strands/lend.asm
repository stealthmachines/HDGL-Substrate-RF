; ════════════════════════════════════════════════════════════════════════════
; lend.asm: `wifi`: a Linux face is lent one real network adapter through the
; gate, and carries rfOS's datagrams over it
;
;   wifi         the machine's wireless adapter, whoever made it: the face
;                lists the networks, asks which one and its key, joins
;   wifi wired   the same with a wired adapter rfOS has no words for
;   wifi off     the adapter comes back
;   wifi hw      the computer's model, its USB controllers, and every network
;                device: its ids, its windows, and which driver on this stick
;                knows it. Changes nothing
;   wifi help    the guide (docs/WIRELESS.md, carried in the pack): its parts;
;                `wifi help 3` one of them, `wifi more` the next page. For a
;                machine with no other way to look anything up
;
; Josef, 24 Dec 2026: universal wireless, "for any given wireless adapter on
; any given computer"; and "both": this way, and rfOS's own words for one
; card. This bends one rule on purpose, for this one device: a face sees a
; real adapter.
;
; Plainly: the face is Linux (its kernel and its makers' wireless drivers, on
; the stick: the ISO list's rider "wifi", or LBA AP_LBA), stepped by rfOS (face_gateless.asm), no VT-x.
; It never touches the machine itself:
;   - the adapter's configuration space: each access is made here. Where its
;     window sits is never changed; its interrupt pin stays off and rfOS looks
;     at its "interrupt waiting" bit instead, so the machine's own interrupts
;     never see it
;   - the adapter's window of registers: only the pages that are its own; each
;     touch folds into Ω like any other
;   - the adapter reads and writes memory by itself, by machine address. The
;     face's RAM therefore sits, for the face, where it sits for the machine
;     (gx_pm), so all it hands the adapter is its own RAM. What keeps a wrong
;     address out is Linux being right, not a wall: said here so nobody
;     thinks otherwise. (A wall would be the chipset's DMA remapping, which
;     many machines lack.)
;   - rfOS steps it 20 ms at most between two looks at the keyboard
;
; What the face gets besides: a clock of 100 ticks a real second, and a line
; to rfOS (ports 0x5E0-0x5E8): text both ways, datagrams for the relay both
; ways. No key of rfOS's goes over it: the datagrams are sealed before.
;
; A module (LBA LD_LBA, read to LD_BASE on first use), as wormhole.asm is.
; ════════════════════════════════════════════════════════════════════════════
[bits 64]
%include "wormhole_where.inc"
%include "lend_where.inc"
    org LD_BASE
%include "payload_syms.inc"
%include "hw_macros.inc"

AP_LBA      equ 524288                   ; where the 24 Dec road image had the pack (256 MB)
LG_LOW      equ 0x90000                  ; in the face's first MB: what its kernel
LG_CMD      equ LG_LOW + 0x1000          ;   is told, its command line, its first
LG_PML4     equ LG_LOW + 0x2000          ;   page tables
LG_PDPT     equ LG_LOW + 0x3000
LG_PD       equ LG_LOW + 0x4000
LG_RAM      equ 0x25000000               ; as GX_RAM
LG_BDF      equ 0x0010                   ; where the face finds it: 00:02.0
LG_IRQ      equ 11
FQ_N        equ 32                       ; frames waiting, each way
FQ_SZ       equ 2048                     ; +0 length (u16), +2 kind (u16), +4 ...

    db 'HDGLLEND'
    dq ld_open, ld_line, ld_off, ld_ev, ld_win, ld_io, ld_send, ld_recv, ld_isup

; ── `wifi` ──────────────────────────────────────────────────────────────────
ld_open:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  dword [rsi], 'off'
    jne  .no
    call ld_off
    lea  rsi, [rel m_off]
    call sub_puts
    jmp  .x
.no:cmp  word [rsi], 'hw'
    je   ld_hw
    cmp  dword [rsi], 'help'
    je   ld_help
    cmp  dword [rsi], 'more'
    je   ld_more
    mov  ebx, 0x0280                     ; network, not wired: by what it says it is
    cmp  dword [rsi], 'wire'
    jne  .c
    mov  ebx, 0x0200
.c: cmp  byte [ld_on], 0
    je   .new
    lea  rsi, [rel m_again]              ; already: back to its questions
    call sub_puts
    call ld_ask
    jmp  .x
.new:
    lea  rdi, [rel l_bss]
    mov  ecx, l_bss_end - l_bss
    xor  eax, eax
    rep  stosb
    mov  eax, ebx
    mov  ecx, 16
    xor  edx, edx
    call hw_find
    cmp  eax, -1
    jne  .hv
    call ld_usb                          ; none on PCI: one on USB, its own
    cmp  eax, -1                         ;   controller lent, holding only it
    jne  .hv
    lea  rsi, [rel m_none]
    call sub_puts
    jmp  .x
.hv:mov  [rel l_bdf], eax
    call ld_clock
    lea  rsi, [rel m_card]
    call sub_puts
    mov  eax, [rel l_bdf]
    xor  ecx, ecx
    call pci_rd32
    mov  ebx, eax
    movzx eax, bx
    mov  [rel l_vend], eax
    call ld_hex4
    mov  al, ':'
    call sub_putc
    shr  ebx, 16
    mov  eax, ebx
    call ld_hex4
    lea  rsi, [rel m_card2]
    call sub_puts
    cmp  byte [rel l_usb], 0             ; on USB: the firmware kept for USB
    je   .pk                             ;   adapters, maker 0C03 in the pack
    mov  dword [rel l_vend], 0x0C03
.pk:call ld_pack
    jc   .x
    call ld_path
    call ld_bars
    jc   .x
    call ld_boot
    mov  rax, [sub_keysrc]
    mov  [rel l_oldkeys], rax
    lea  rax, [rel ld_wait]
    mov  [sub_keysrc], rax
    mov  rax, [sub_keysrc + 48]          ; no rest at the prompt while it runs:
    mov  [rel l_zen], rax                ;   the face takes its turns only while
    mov  qword [sub_keysrc + 48], 0      ;   the prompt asks for keys, and a rest
                                         ;   there (zen_rest, +120) gave it one
                                         ;   turn a timer tick (never up)
    mov  byte [ld_on], 1
    lea  rsi, [rel m_wait]
    call sub_puts
    call ld_ask
.x: pop  rbp
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── a USB adapter: its own controller lent, with nothing of rfOS's on it ────
; Intel's chipsets (7, 8 and 9 series) put each USB connector on either the
; xHCI controller or an EHCI one (XUSB2PR, USB3_PSSEN in the xHCI's
; configuration space). rfOS keeps its keyboards, mice and the boot stick on
; the xHCI. Every other device plugged in goes over to EHCI, and the EHCI that
; now holds it is lent to the face whole: Linux's own USB drivers see only it.
; Ports 0-7 are the EHCI at 00:1D.0, 8-13 the one at 00:1A.0. A USB 3 port n
; shares its connector with USB 2 port n. → eax = the EHCI's address, or -1
ld_usb:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  ebx, -1
    cmp  byte [rel xh_up], 0
    je   .nx
    mov  eax, [rel xh_bdf]
    xor  ecx, ecx
    call pci_rd32
    cmp  ax, 0x8086
    jne  .ni
    xor  r12d, r12d                      ; r12d: rfOS's own ports (xHCI, from 0)
    xor  ecx, ecx
.k: cmp  ecx, [rel xh_ndev]
    jae  .kd
    mov  eax, ecx
    shl  eax, 5
    lea  rdx, [rel xh_dev]
    movzx eax, byte [rdx + rax + 30]
    bts  r12d, eax
    inc  ecx
    jmp  .k
.kd:cmp  byte [rel xh_sdisk], 0
    je   .pr
    mov  eax, [rel xh_sport]
    bts  r12d, eax
.pr:mov  rdx, [rel xh_mmio]              ; where USB 2 and USB 3 ports start
    xor  r14d, r14d                      ;   (r14b, r14 >> 8 = USB 2 first, count;
    xor  r15d, r15d                      ;    r15 the same for USB 3), from 1
    HWLD 32, eax, [rdx + 0x10]
    shr  eax, 16
    jz   .pd
.pc:lea  rdi, [rdx + rax*4]
    HWLD 32, ecx, [rdi]
    cmp  cl, 2                           ; supported protocol
    jne  .pn
    HWLD 32, esi, [rdi + 8]
    and  esi, 0xFFFF
    shr  ecx, 24
    cmp  cl, 2
    jne  .p3
    mov  r14d, esi
    jmp  .pn
.p3:cmp  cl, 3
    jne  .pn
    mov  r15d, esi
.pn:HWLD 32, ecx, [rdi]
    shr  ecx, 8
    movzx ecx, cl
    test ecx, ecx
    jz   .pd
    add  eax, ecx
    jmp  .pc
.pd:test r14b, r14b
    jz   .ni
    xor  r13d, r13d                      ; r13d: USB 2 ports to move, from 0
    xor  ecx, ecx
    mov  rdi, [rel xh_op]
.d: cmp  ecx, [rel xh_ports]
    jae  .dd
    cmp  ecx, 32
    jae  .dd
    bt   r12d, ecx
    jc   .dn
    mov  eax, ecx
    shl  eax, 4
    HWLD 32, eax, [rdi + 0x400 + rax]
    test eax, 1                          ; something plugged in
    jz   .dn
    movzx eax, r14b                      ; a USB 2 port?
    dec  eax
    mov  edx, ecx
    sub  edx, eax
    jb   .d3
    movzx eax, r14w
    shr  eax, 8
    cmp  edx, eax
    jb   .dy
.d3:movzx eax, r15b                      ; a USB 3 port: its connector's USB 2 one
    test eax, eax
    jz   .dn
    dec  eax
    mov  edx, ecx
    sub  edx, eax
    jb   .dn
    movzx eax, r15w
    shr  eax, 8
    cmp  edx, eax
    jae  .dn
.dy:bts  r13d, edx
    mov  [rel l_uport], ecx
.dn:inc  ecx
    jmp  .d
.dd:test r13d, r13d
    jz   .nd
    and  r13d, 0x3FFF
    bsf  ecx, r13d                       ; the first one says which EHCI
    mov  ebx, 0x1D << 11
    cmp  ecx, 8
    jb   .eh
    mov  ebx, 0x1A << 11
    and  r13d, 0x3F00                    ; one EHCI: its own ports only
    jmp  .e2
.eh:and  r13d, 0xFF
.e2:mov  eax, ebx                        ; it is there, and is EHCI
    mov  ecx, 8
    call pci_rd32
    shr  eax, 8
    cmp  eax, 0x0C0320
    jne  .ne
    mov  eax, [rel xh_bdf]               ; the move: away from the xHCI
    mov  ecx, 0xD0
    call pci_rd32
    mov  [rel l_x2pr], eax
    mov  esi, eax
    mov  eax, r13d
    not  eax
    and  esi, eax
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD0
    call pci_wr32
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD8
    call pci_rd32
    mov  [rel l_pssen], eax
    mov  esi, eax
    mov  eax, r13d
    not  eax
    and  esi, eax
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD8
    call pci_wr32
    mov  byte [rel l_usb], 1
    lea  rsi, [rel m_usb]
    call sub_puts
    mov  eax, [rel l_uport]
    inc  eax
    call sub_putdec
    lea  rsi, [rel m_usb2]
    call sub_puts
    mov  ecx, 500                        ; it comes up again over there
    call xh_delay_ms
    jmp  .x
.nx:lea  rsi, [rel m_unx]
    jmp  .say
.ni:lea  rsi, [rel m_uni]
    jmp  .say
.nd:lea  rsi, [rel m_und]
    jmp  .say
.ne:lea  rsi, [rel m_une]
.say:
    call sub_puts
    mov  ebx, -1
.x: mov  eax, ebx
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

ld_usbback:                              ; the ports back where they were
    cmp  byte [rel l_usb], 0
    je   .x
    mov  byte [rel l_usb], 0
    push rax
    push rcx
    push rsi
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD0
    mov  esi, [rel l_x2pr]
    call pci_wr32
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD8
    mov  esi, [rel l_pssen]
    call pci_wr32
    pop  rsi
    pop  rcx
    pop  rax
.x: ret

; ── `wifi hw`: what is in the machine, and who here knows it ────────────────
; (joined from ld_open, its registers saved: every way out is ld_open.x)
ld_hw:
    call ld_head                         ; no pack: the devices all the same
    setnc [rel l_haspk]
    call ld_maker
    xor  r12d, r12d                      ; how many
    xor  ebx, ebx
.l: mov  eax, ebx
    mov  ecx, 8
    call pci_rd32
    cmp  eax, -1
    je   .n
    mov  r13d, eax
    shr  eax, 24
    cmp  al, 2                           ; networks in full
    je   .net
    shr  r13d, 16
    cmp  r13d, 0x0C03                    ; what USB hangs on, in a line
    jne  .n
    lea  rsi, [rel m_husb]
    call sub_puts
    mov  eax, ebx
    xor  ecx, ecx
    call pci_rd32
    call ld_id
    mov  al, 10
    call sub_putc
    jmp  .n
.net:
    inc  r12d
    lea  rsi, [rel m_hdev]
    call sub_puts
    mov  eax, ebx
    xor  ecx, ecx
    call pci_rd32
    mov  r14d, eax
    call ld_id
    lea  rsi, [rel m_hwless]
    mov  eax, r13d
    shr  eax, 16
    cmp  eax, 0x0280
    je   .k
    lea  rsi, [rel m_hwired]
    cmp  eax, 0x0200
    je   .k
    lea  rsi, [rel m_hother]
.k: call sub_puts
    mov  eax, r13d
    shr  eax, 16
    call ld_hex4
    lea  rsi, [rel m_hrev]
    call sub_puts
    movzx eax, r13b
    call ld_hex4
    lea  rsi, [rel m_hsub]
    call sub_puts
    mov  eax, ebx
    mov  ecx, 0x2C
    call pci_rd32
    call ld_id
    lea  rsi, [rel m_hat]
    call sub_puts
    mov  eax, ebx                        ; bus and device, function
    shr  eax, 8
    call ld_hex4
    lea  rsi, [rel m_hwin]
    call sub_puts
    xor  r15d, r15d
.b: lea  ecx, [r15*4 + 0x10]
    mov  eax, ebx
    call pci_rd32
    push rax
    shr  eax, 16
    call ld_hex4
    pop  rax
    call ld_hex4
    mov  al, ' '
    call sub_putc
    inc  r15d
    cmp  r15d, 6
    jb   .b
    lea  rsi, [rel m_hdrv]
    call sub_puts
    cmp  byte [rel l_haspk], 0
    lea  rsi, [rel m_hnopk]
    je   .d
    mov  eax, r14d
    call ld_driver
.d: call sub_puts
    mov  al, 10
    call sub_putc
.n: add  ebx, 0x100
    cmp  ebx, 256 << 16
    jb   .l
    lea  rsi, [rel m_hnone]
    test r12d, r12d
    jz   .e
    lea  rsi, [rel m_hend]
.e: call sub_puts
    jmp  ld_open.x

; the computer's maker and model, from its own firmware's table (SMBIOS, types
; 1 and 2). For this screen only; its serial numbers are never read
ld_maker:
    push rbx
    push r12
    push r13
    mov  ebx, 0xF0000
.f: cmp  dword [rbx], '_SM_'
    je   .t
    cmp  dword [rbx], '_SM3'             ; (the newer kind of anchor)
    je   .t3
    add  ebx, 16
    cmp  ebx, 0x100000
    jb   .f
    jmp  .x
.t: mov  r12d, [rbx + 0x18]              ; the table, and its end
    movzx r13d, word [rbx + 0x16]
    jmp  .t4
.t3:cmp  dword [rbx + 0x14], 0           ; above 4 GB: not mapped here
    jne  .x
    mov  r12d, [rbx + 0x10]
    mov  r13d, [rbx + 0x0C]
.t4:add  r13, r12
.s: lea  rax, [r12 + 8]
    cmp  rax, r13
    jae  .x
    movzx eax, byte [r12 + 1]            ; the strings follow the fixed part
    cmp  eax, 4
    jb   .x
    lea  rbx, [r12 + rax]
    lea  rsi, [rel m_hpc]
    cmp  byte [r12], 1
    je   .p
    lea  rsi, [rel m_hboard]
    cmp  byte [r12], 2
    jne  .nx
.p: call sub_puts
    movzx ecx, byte [r12 + 4]            ; maker
    call .str
    mov  al, ' '
    call sub_putc
    movzx ecx, byte [r12 + 5]            ; model
    call .str
    mov  al, 10
    call sub_putc
.nx:cmp  rbx, r13                        ; past the strings: two zero bytes
    jae  .x
    cmp  word [rbx], 0
    lea  rbx, [rbx + 1]
    jne  .nx
    lea  r12, [rbx + 1]
    jmp  .s
.x: pop  r13
    pop  r12
    pop  rbx
    ret
.str:                                    ; string number ecx of those at rbx
    mov  rdx, rbx
.sn:test ecx, ecx
    jz   .sx
    dec  ecx
    jz   .so
.sz:cmp  rdx, r13
    jae  .sx
    inc  rdx
    cmp  byte [rdx - 1], 0
    jne  .sz
    jmp  .sn
.so:mov  ecx, 48                         ; at most, and only plain letters
.sc:cmp  rdx, r13
    jae  .sx
    mov  al, [rdx]
    cmp  al, ' '
    jb   .sx
    cmp  al, 126
    ja   .sx
    call sub_putc
    inc  rdx
    loop .sc
.sx:ret

ld_id:                                   ; eax = device:vendor → VVVV:DDDD
    push rax
    call ld_hex4
    mov  al, ':'
    call sub_putc
    pop  rax
    shr  eax, 16
    jmp  ld_hex4

; the drivers' table: 24 bytes a row, vendor and device (u16 each, device
; 0xFFFF: any), the driver's name. eax = device:vendor → rsi = its name
ld_driver:
    push rbx
    push r12
    push r13
    mov  ebx, eax
    mov  r12d, [rel l_sec + 32]
    mov  r13d, [rel l_sec + 36]
.s: test r13d, r13d
    jz   .no
    mov  eax, [rel l_ap]
    add  eax, r12d
    mov  ecx, 1
    mov  edi, l_pg
    call disk_read
    test eax, eax
    jnz  .no
    inc  r12d
    mov  ecx, 21                         ; rows a sector
    lea  rsi, [rel l_pg]
.r: cmp  [rsi], bx
    jne  .nx
    movzx eax, word [rsi + 2]
    cmp  eax, 0xFFFF
    je   .y
    mov  edx, ebx
    shr  edx, 16
    cmp  eax, edx
    je   .y
.nx:add  rsi, 24
    dec  r13d
    jz   .no
    loop .r
    jmp  .s
.no:lea  rsi, [rel m_hnodrv]
    jmp  .x
.y: add  rsi, 4
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; Where the pack is: a rider in the stick's ISO list (tools/drop-iso: plain
; text at IX_LBA, lines "name first-LBA bytes"), by the name "wifi", written
; there like any ISO, so the stick image itself doesn't carry it. A stick that
; still has it at AP_LBA (the road image of 24 Dec) is read from there.
IX_LBA      equ 4190208
ld_where:
    push rsi
    push rcx
    mov  dword [rel l_ap], AP_LBA
    mov  eax, IX_LBA
    mov  ecx, 8
    mov  edi, l_ix
    call disk_read
    test eax, eax
    jnz  .x
    mov  byte [l_ix + 4095], 0
    cmp  dword [l_ix], 'ISOS'
    jne  .x
    mov  esi, l_ix
.l: cmp  byte [rsi], 0
    je   .x
    cmp  byte [rsi], 10                  ; a line starts after each newline
    jne  .n
    cmp  dword [rsi + 1], 'wifi'
    jne  .n
    cmp  byte [rsi + 5], ' '
    jne  .n
    add  rsi, 6
    xor  eax, eax
.d: movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .e
    imul eax, eax, 10
    add  eax, ecx
    inc  rsi
    jmp  .d
.e: test eax, eax
    jz   .x
    mov  [rel l_ap], eax
    jmp  .x
.n: inc  rsi
    jmp  .l
.x: pop  rcx
    pop  rsi
    ret

ld_head:                                 ; the pack's first sector → CF=0 if there
    call ld_where
    mov  eax, [rel l_ap]
    mov  ecx, 1
    mov  edi, l_sec
    call disk_read
    test eax, eax
    jnz  .no
    mov  rax, 'RFADAPT1'
    cmp  [rel l_sec], rax
    jne  .no
    clc
    ret
.no:stc
    ret

; ── `wifi help`: the guide, from the pack ───────────────────────────────────
; plain text; a part starts at a line "## ". Read a sector at a time
ld_help:
    call ld_guide
    jc   .none
    add  rsi, 4
.sp:cmp  byte [rsi], ' '
    jne  .d
    inc  rsi
    jmp  .sp
.d: xor  ebx, ebx                        ; the number, if one is given
.g: movzx eax, byte [rsi]
    sub  eax, '0'
    cmp  eax, 9
    ja   .h
    imul ebx, ebx, 10
    add  ebx, eax
    cmp  ebx, 1000
    ja   .h
    inc  rsi
    jmp  .g
.h: xor  r12d, r12d                      ; parts met
    xor  r13d, r13d                      ; where in the text
.line:
    mov  r14d, r13d
    call ld_byte
    jc   .end
    cmp  al, '#'
    jne  .skip
    call ld_byte
    cmp  al, '#'
    jne  .skip
    call ld_byte
    cmp  al, ' '
    jne  .skip
    inc  r12d
    test ebx, ebx
    jnz  .one
    lea  rsi, [rel m_ind]                ; the list: each part's own first line
    call sub_puts
.c: call ld_byte
    jc   .end
    call sub_putc
    cmp  al, 10
    jne  .c
    jmp  .line
.one:
    cmp  r12d, ebx
    jne  .skip
    mov  [rel l_gpos], r14d
    jmp  ld_page
.skip:
    cmp  al, 10
    je   .line
    call ld_byte
    jc   .end
    jmp  .skip
.end:
    lea  rsi, [rel m_hlist]
    test ebx, ebx
    jz   .p
    lea  rsi, [rel m_hnopart]
.p: call sub_puts
    jmp  ld_open.x
.none:
    lea  rsi, [rel m_nopack]
    jmp  .p

ld_more:
    call ld_guide
    jc   ld_help.none
    cmp  dword [rel l_gpos], 0
    lea  rsi, [rel m_hlist]
    je   ld_help.p
ld_page:                                 ; 20 lines from l_gpos, to the part's end
    mov  r13d, [rel l_gpos]
    mov  ebx, 20
    mov  r12d, r13d                      ; (its own heading doesn't end it)
.line:
    mov  r14d, r13d
    call ld_byte
    jc   .over
    cmp  al, '#'
    jne  .c
    cmp  r14d, r12d
    je   .c
    call ld_byte
    cmp  al, '#'
    jne  .c1
    call ld_byte
    cmp  al, ' '
    je   .over
.c1:mov  r13d, r14d                      ; not a new part: from its start again
    call ld_byte
.c: call sub_putc
    cmp  al, 10
    je   .nl
    call ld_byte
    jnc  .c
    jmp  .over
.nl:dec  ebx
    jnz  .line
    mov  [rel l_gpos], r13d
    lea  rsi, [rel m_hmore]
    jmp  ld_help.p
.over:
    mov  dword [rel l_gpos], 0
    lea  rsi, [rel m_hover]
    jmp  ld_help.p

ld_guide:                                ; → CF=0: the pack has a guide
    push rsi
    call ld_head
    pop  rsi
    jc   .x
    mov  dword [rel l_glba], -1
    cmp  dword [rel l_sec + 28], 1       ; (CF=1 if it holds none)
.x: ret
ld_byte:                                 ; the guide's byte r13 → al, r13 + 1; CF=1 at its end
    cmp  r13d, [rel l_sec + 28]
    jae  .no
    mov  eax, r13d
    shr  eax, 9
    cmp  eax, [rel l_glba]
    je   .h
    mov  [rel l_glba], eax
    add  eax, [rel l_sec + 24]
    add  eax, [rel l_ap]
    mov  ecx, 1
    mov  edi, l_pg
    push rbx
    call disk_read
    pop  rbx
    test eax, eax
    jnz  .no
.h: mov  eax, r13d
    and  eax, 511
    lea  rdi, [rel l_pg]
    mov  al, [rdi + rax]
    inc  r13d
    clc
    ret
.no:stc
    ret

ld_ask:                                  ; lines typed go to the face
    lea  rax, [rel m_prompt]
    mov  [sub_prompt], rax
    mov  byte [ld_mode], 1
    ret
ld_unask:
    cmp  byte [ld_mode], 0
    je   .x
    mov  byte [ld_mode], 0
    mov  qword [sub_prompt], 0
.x: ret

; ── a line typed for it: rsi ────────────────────────────────────────────────
ld_line:
    cmp  qword [sub_hide], 0             ; a secret: to the face as it is, and
    je   .q                              ;   the next line is plain again
    mov  qword [sub_hide], 0
    jmp  .s
.q: cmp  dword [rsi], 'quit'             ; `exit` is `quit`
    je   .qx
    cmp  dword [rsi], 'exit'
    jne  .s
.qx:cmp  byte [rsi + 4], 0
    jne  .s
    cmp  byte [rel l_up], 0              ; online: it stays so
    jne  ld_unask
    lea  rsi, [rel m_off]
    call sub_puts
    jmp  ld_off
.s: xor  ecx, ecx
.l: cmp  byte [rsi + rcx], 0
    je   .e
    inc  ecx
    jmp  .l
.e: mov  edx, 'K'
    jmp  ld_push

; ── the adapter back to rfOS ────────────────────────────────────────────────
ld_off:
    cmp  byte [ld_on], 0
    je   .x
    push rbx
    push rsi
    push rcx
    mov  ebx, [rel l_bdf]                ; silent: no reaching into memory
    mov  eax, ebx
    mov  ecx, 4
    call pci_rd32
    movzx esi, ax
    and  esi, ~7
    or   esi, 0x400
    mov  eax, ebx
    mov  ecx, 4
    call pci_wr32
    mov  byte [ld_on], 0
    mov  byte [rel l_up], 0
    mov  qword [sub_hide], 0
    call ld_wipe
    call ld_usbback
    lea  rax, [rel ld_wait]              ; (unless something else sits on top:
    cmp  [sub_keysrc], rax               ;   then it only passes keys on)
    jne  .k
    mov  rax, [rel l_oldkeys]
    mov  [sub_keysrc], rax
.k: mov  rax, [rel l_zen]                ; the prompt's rest back as it was
    test rax, rax
    jz   .kz
    mov  [sub_keysrc + 48], rax
    mov  qword [rel l_zen], 0
.kz:call ld_unask
    pop  rcx
    pop  rsi
    pop  rbx
.x: ret

ld_isup:
    mov  al, [rel l_up]
    and  al, [ld_on]
    ret

; ── the pack: its kernel and its files into the face's RAM ──────────────────
; one sector at AP_LBA: "RFADAPT1", kernel bytes, files' bytes, where the
; kernel goes, where it starts, the guide's first sector (from AP_LBA) and
; bytes, the drivers' table's first sector and rows (u32 each), +64 its command line, +384 up to
; ten makers: PCI vendor, first sector (from AP_LBA), bytes (u32 each). Then
; the kernel, the files, each maker's firmware, each from a sector of its own.
; Only the lent adapter's maker is read.
ld_pack:
    lea  rsi, [rel m_read]
    call sub_puts
    call ld_head
    jc   .no
    mov  rdi, TF_GRAM                    ; its RAM starts clean
    mov  rcx, LG_RAM / 8
    xor  eax, eax
    rep  stosq
    mov  edi, [rel l_sec + 16]           ; the kernel
    mov  ecx, [rel l_sec + 8]
    mov  eax, [rel l_ap]
    inc  eax
    cmp  edi, TF_GRAM + 0x100000
    jb   .no
    lea  edx, [rdi + rcx]
    cmp  edx, TF_GRAM + LG_RAM / 2
    ja   .no
    call .get
    jc   .no
    mov  r8d, eax                        ; (the sector after the kernel)
    mov  edx, [rel l_vend]               ; its maker's firmware, if any
    lea  rsi, [rel l_sec + 384]
    mov  ecx, 10
.v: cmp  dword [rsi], 0
    je   .vn
    cmp  [rsi], edx
    je   .vy
    add  rsi, 12
    loop .v
.vn:lea  rsi, [rel l_novend]
.vy:mov  r9d, [rsi + 4]
    mov  r10d, [rsi + 8]
    mov  ecx, [rel l_sec + 12]           ; its files, at the end of its RAM, the
    mov  eax, LG_RAM / 4                 ;   firmware right after them
    cmp  ecx, eax
    ja   .no
    cmp  r10d, eax
    ja   .no
    add  ecx, 511
    and  ecx, -512
    lea  edx, [r10 + 511]
    and  edx, -512
    lea  eax, [rcx + rdx]
    mov  [rel l_filen], eax
    mov  edi, TF_GRAM + LG_RAM
    sub  edi, eax
    and  edi, -4096
    mov  [rel l_files], edi
    push r9
    push r10
    push rcx
    mov  eax, r8d
    call .get
    pop  rcx
    pop  r10
    pop  r9
    jc   .no
    test r10d, r10d
    jz   .in
    mov  edi, [rel l_files]
    add  edi, ecx
    mov  eax, [rel l_ap]
    add  eax, r9d
    mov  ecx, r10d
    call .get
    jc   .no
.in:
    lea  rsi, [rel m_ok]
    call sub_puts
    clc
    ret
.no:lea  rsi, [rel m_nopack]
    call sub_puts
    stc
    ret
.get:                                    ; eax = LBA, edi = to, ecx = bytes → eax = LBA after
    push rbx
    push r12
    push r13
    mov  ebx, eax
    mov  r12d, edi
    lea  r13d, [rcx + 511]
    shr  r13d, 9
.l: test r13d, r13d
    jz   .d
    mov  ecx, 256
    cmp  ecx, r13d
    cmova ecx, r13d
    push rcx
    mov  eax, ebx
    mov  edi, r12d
    call disk_read
    pop  rcx
    test eax, eax
    jnz  .bad
    add  ebx, ecx
    sub  r13d, ecx
    shl  ecx, 9
    add  r12d, ecx
    test ebx, 0x7FF                      ; a dot a megabyte
    jnz  .l
    cmp  ebx, [rel l_dot]
    je   .l
    mov  [rel l_dot], ebx
    mov  al, '.'
    call sub_putc
    jmp  .l
.d: mov  eax, ebx
    pop  r13
    pop  r12
    pop  rbx
    clc
    ret
.bad:
    pop  r13
    pop  r12
    pop  rbx
    stc
    ret

; ── the way to it: a laptop's card sits behind a bridge, and may be asleep ──
ld_path:
    push rbx
    push r12
    push r13
    mov  r12d, [rel l_bdf]
    shr  r12d, 16                        ; its bus
    xor  ebx, ebx
.l: mov  eax, ebx                        ; each bridge whose buses hold it passes
    mov  ecx, 8                          ;   memory down, and its reads and
    call pci_rd32                        ;   writes of memory up
    cmp  eax, -1
    je   .n
    shr  eax, 16
    cmp  eax, 0x0604
    jne  .n
    mov  eax, ebx
    mov  ecx, 0x18
    call pci_rd32
    movzx ecx, ah                        ; from this bus
    cmp  r12d, ecx
    jb   .n
    shr  eax, 16                         ; to this one
    movzx eax, al
    cmp  r12d, eax
    ja   .n
    mov  eax, ebx
    mov  ecx, 4
    call pci_rd32
    movzx esi, ax                        ; (its status bits: writing 0 leaves them)
    or   esi, 6
    mov  eax, ebx
    mov  ecx, 4
    call pci_wr32
.n: add  ebx, 0x100
    cmp  ebx, 256 << 16
    jb   .l
    mov  ebx, [rel l_bdf]                ; awake: power state D0
    mov  eax, ebx
    mov  ecx, 4
    call pci_rd32
    test eax, 1 << 20                    ; no list of capabilities
    jz   .x
    mov  eax, ebx
    mov  ecx, 0x34
    call pci_rd32
    mov  r13d, 48                        ; (a broken list ends all the same)
.c: movzx r12d, al
    and  r12d, 0xFC
    jz   .x
    mov  eax, ebx
    mov  ecx, r12d
    call pci_rd32
    cmp  al, 1
    je   .pm
    shr  eax, 8
    dec  r13d
    jnz  .c
    jmp  .x
.pm:mov  eax, ebx
    lea  ecx, [r12 + 4]
    call pci_rd32
    test al, 3
    jz   .x
    mov  r13d, eax
    lea  rdi, [rel l_bar]                ; waking may clear where its windows are
    xor  r12d, r12d
.s: lea  ecx, [r12*4 + 0x10]
    mov  eax, ebx
    call pci_rd32
    lea  rdi, [rel l_bar]
    mov  [rdi + r12*4], eax
    inc  r12d
    cmp  r12d, 6
    jb   .s
    mov  eax, ebx
    mov  ecx, 0x34
    call pci_rd32
.c2:movzx r12d, al                       ; (its place in the list again)
    and  r12d, 0xFC
    mov  eax, ebx
    mov  ecx, r12d
    call pci_rd32
    cmp  al, 1
    je   .w
    shr  eax, 8
    jmp  .c2
.w: mov  eax, ebx
    lea  ecx, [r12 + 4]
    mov  esi, r13d
    and  esi, 0x7FFC                     ; D0; a waiting PME stays as it is
    call pci_wr32
    mov  ecx, 20
    call xh_delay_ms
    xor  r12d, r12d
.r: lea  ecx, [r12*4 + 0x10]
    mov  eax, ebx
    lea  rdi, [rel l_bar]
    mov  esi, [rdi + r12*4]
    mov  dword [rdi + r12*4], 0
    call pci_wr32
    inc  r12d
    cmp  r12d, 6
    jb   .r
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; ── its windows: how large each is, found as any system finds it ────────────
ld_bars:
    push rbx
    push r12
    push r13
    mov  ebx, [rel l_bdf]
    mov  eax, ebx                        ; quiet while it is measured
    mov  ecx, 4
    call pci_rd32
    movzx esi, ax
    and  esi, ~7
    or   esi, 0x400
    mov  eax, ebx
    mov  ecx, 4
    call pci_wr32
    xor  r12d, r12d
.b: lea  ecx, [r12*4 + 0x10]
    mov  eax, ebx
    call pci_rd32
    mov  r13d, eax
    test al, 1                           ; ports: not shown to the face
    jnz  .n
    lea  ecx, [r12*4 + 0x10]
    mov  eax, ebx
    or   esi, -1
    call pci_wr32
    lea  ecx, [r12*4 + 0x10]
    mov  eax, ebx
    call pci_rd32
    push rax
    lea  ecx, [r12*4 + 0x10]
    mov  eax, ebx
    mov  esi, r13d
    call pci_wr32
    pop  rax
    lea  rdi, [rel l_bar]
    and  eax, 0xFFFFFFF0
    jz   .n
    mov  edx, r13d
    and  edx, 0xFFFFFFF0
    jz   .n                              ; the firmware gave it no place
    mov  [rdi + r12*4], r13d             ; as the face reads it
    mov  [rdi + r12*4 + 24], eax         ; the bits it may write
    mov  [rdi + r12*4 + 48], edx         ; where it really is
    neg  eax
    mov  [rdi + r12*4 + 72], eax         ; how large
    mov  eax, edx
    call au_map_mmio
    mov  byte [rel l_win], 1
    mov  eax, r13d
    and  eax, 6
    cmp  eax, 4                          ; 64-bit: the next one is its top half
    jne  .n
    lea  ecx, [r12*4 + 0x14]
    mov  eax, ebx
    call pci_rd32
    test eax, eax
    jnz  .high
    inc  r12d
    lea  rdi, [rel l_bar]
    mov  dword [rdi + r12*4 + 24], -1
.n: inc  r12d
    cmp  r12d, 6
    jb   .b
    cmp  byte [rel l_win], 0
    je   .high
    clc
    jmp  .x
.high:
    lea  rsi, [rel m_nowin]
    call sub_puts
    stc
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; ── the face as its kernel wants to find it: 64-bit code, one page map with
;    every address its own, and what it is told in LG_LOW ────────────────────
ld_boot:
    push rbx
    call gx_open
    call tf_ept                          ; (its APIC, IO-APIC and HPET pages)
    mov  dword [tf_nports], 0
    mov  dword [tf_nmsr], 0
    call tfn_reset
    lea  rdi, [fs_body]
    mov  ecx, FB_SZ / 4
    xor  eax, eax
    rep  stosd
    mov  qword [fs_body + FB_MEM], TF_GRAM
    mov  dword [fs_body + FB_BACK], FB_GX
    mov  byte [gx_on], 0
    mov  byte [vx_alive], 0
    and  qword [gx_hi], 0                ; a kept face's RAM above 4 GB is not this
    and  qword [gx_hi + 8], 0            ;   face's (it comes back with keep resume)
    ; page tables: the first GB, 2 MB pages
    mov  qword [TF_GRAM + LG_PML4], LG_PDPT + 7
    mov  qword [TF_GRAM + LG_PDPT], LG_PD + 7
    mov  eax, 0x87
    xor  ecx, ecx
.pd:mov  [TF_GRAM + LG_PD + rcx*8], rax
    add  rax, 0x200000
    inc  ecx
    cmp  ecx, 512
    jb   .pd
    ; what it is told (its boot protocol's page)
    mov  rbx, TF_GRAM + LG_LOW
    mov  word [rbx + 0x1FE], 0xAA55
    mov  dword [rbx + 0x202], 'HdrS'
    mov  word [rbx + 0x206], 0x020F
    mov  byte [rbx + 0x210], 0xFF
    mov  byte [rbx + 0x211], 1
    mov  eax, [rel l_files]
    mov  [rbx + 0x218], eax
    mov  eax, [rel l_filen]
    mov  [rbx + 0x21C], eax
    mov  dword [rbx + 0x228], LG_CMD
    mov  byte [rbx + 0x1E8], 2           ; its RAM: two pieces
    mov  dword [rbx + 0x2D0 + 8], 0x9F000
    mov  dword [rbx + 0x2D0 + 16], 1
    mov  dword [rbx + 0x2D0 + 20], TF_GRAM + 0x100000
    mov  dword [rbx + 0x2D0 + 28], LG_RAM - 0x100000
    mov  dword [rbx + 0x2D0 + 36], 1
    lea  rsi, [rel l_sec + 64]           ; its command line, and the machine's
    mov  rdi, TF_GRAM + LG_CMD           ;   clock rate (it cannot measure it)
    call .cp
    lea  rsi, [rel m_khz]
    call .cp
    mov  rax, [rel l_tms]
    call .dec
    mov  byte [rdi], 0
    ; its registers
    mov  eax, [rel l_sec + 20]
    mov  [gx_rip], rax
    mov  qword [vx_g + 6*8], LG_LOW      ; rsi
    mov  qword [vx_g + 4*8], LG_LOW + 0xF000
    mov  qword [gx_cr0], 0x80000011
    mov  qword [gx_cr3], LG_PML4
    mov  qword [gx_cr4], 0x20
    mov  qword [gx_efer], 0x500
    mov  qword [gx_sel + 8], 0x10
    mov  qword [gx_ar + 8], 0xA09B
    mov  qword [gx_lim + 8], 0xFFFFFFFF
    call ld_tsc
    mov  [rel l_tick], rax
    mov  [rel l_look], rax
    pop  rbx
    ret
.cp:lodsb
    test al, al
    jz   .cx
    stosb
    jmp  .cp
.cx:ret
.dec:                                    ; rax → decimal at rdi
    mov  ecx, 10
    xor  edx, edx
    div  rcx
    push rdx
    test rax, rax
    jz   .d1
    call .dec
.d1:pop  rax
    add  al, '0'
    stosb
    ret

; ── its turn: up to 20 ms, then what it said ────────────────────────────────
; (the runtime calls this for each look at the keyboard) → al = a key or 0
ld_wait:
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
    push r14
    push r15
    push rbp
    cmp  byte [ld_on], 0
    je   .x
    call ld_turn
    call ld_hear
.x: pop  rbp
    pop  r15
    pop  r14
    pop  r13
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
    mov  rax, [rel l_oldkeys]
    test rax, rax
    jz   .n
    jmp  rax
.n: xor  eax, eax
    ret

ld_turn:
    mov  byte [tf_mode], 1
    mov  byte [gx_on], 1
    lea  rdi, [fs_body]
    call gx_step
    mov  byte [gx_on], 0
    mov  byte [tf_mode], 0
    cmp  dword [fs_body + FB_STATE], 2
    jne  .x
    lea  rsi, [rel m_stop]
    call sub_puts
    call gx_say                          ; where it was, and why
    call ld_off
.x: ret

ld_hear:                                 ; its text shown, its state kept
    mov  eax, [rel l_txn]
    test eax, eax
    jz   .x
    mov  dword [rel l_txn], 0
    lea  rsi, [rel l_txt]
    mov  byte [rsi + rax], 0
    call sub_puts
.x: cmp  byte [rel l_news], 0
    je   .r
    mov  byte [rel l_news], 0
    cmp  byte [rel l_up], 0
    je   ld_ask                          ; it asks again
    jmp  ld_unask                        ; online: the shell is rfOS's again
.r: ret

; ── while it runs: its clock and the adapter's line (gx_events, each 64
;    instructions) ───────────────────────────────────────────────────────────
ld_ev:
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    cmp  rax, [rel l_look]
    jb   .x
    push rbx
    push rcx
    mov  rbx, rax
    mov  rcx, [rel l_tms]
    mov  rax, rcx                        ; five looks a millisecond
    shr  rax, 2
    add  rax, rbx
    mov  [rel l_look], rax
    cmp  rbx, [rel l_tick]
    jb   .ln
    test word [tf_irq_pend], 1           ; the last tick not taken yet: later
    jnz  .ln
    or   word [tf_irq_pend], 1
    movzx eax, word [tf_pit_rl]          ; the tick its own timer was set to
    cmp  eax, 1000                       ;   (Linux: 1193 at 1000 a second, 11932
    jb   .t10                            ;   at 100), in ms of the CPU's counter:
    imul rcx, rax                        ;   reload / 1193.18 as * 3515 >> 22
    imul rcx, rcx, 3515
    shr  rcx, 22
    jmp  .tp
.t10:lea rcx, [rcx + rcx*4]              ; not set yet: 10 ms
    add  rcx, rcx
.tp:mov  rax, [rel l_tick]
    add  rax, rcx
    mov  [rel l_tick], rax
    shl  rcx, 7                          ; more than 1.28 s behind: from now on
    add  rax, rcx
    cmp  rax, rbx
    ja   .ln
    mov  [rel l_tick], rbx
.ln:mov  eax, [rel l_bdf]
    mov  ecx, 4
    call pci_rd32
    and  word [tf_irq_pend], ~(1 << LG_IRQ)
    test byte [rel l_cmd + 1], 4         ; the face turned its line off itself
    jnz  .y
    bt   eax, 19                         ; interrupt waiting
    jnc  .y
    or   word [tf_irq_pend], 1 << LG_IRQ
.y: pop  rcx
    pop  rbx
.x: ret

; ── a touch in the adapter's window: rax = machine address as the face has
;    it, dl = 1 a write → rax = where it is; CF if it isn't the adapter's ────
ld_win:
    push rcx
    push rsi
    push rdi
    xor  ecx, ecx
    lea  rsi, [rel l_bar]
.l: mov  edi, [rsi + rcx*4 + 72]         ; size
    test edi, edi
    jz   .n
    push rax
    push rdx
    mov  edx, [rsi + rcx*4]
    and  edx, 0xFFFFFFF0
    sub  rax, rdx
    cmp  rax, rdi
    pop  rdx
    jb   .y
    pop  rax
.n: inc  ecx
    cmp  ecx, 6
    jb   .l
    stc
    jmp  .x
.y: mov  ecx, [rsi + rcx*4 + 48]
    add  rax, rcx
    pop  rcx                             ; (the address as asked)
    push r9
    push r10
    push r11
    xor  r9d, r9d
    cmp  dl, 1
    sete r9b
    mov  r11, rax
    xor  r10d, r10d
    call hw_T
    pop  r11
    pop  r10
    pop  r9
    clc
.x: pop  rdi
    pop  rsi
    pop  rcx
    ret

; ── its ports: the adapter's configuration, and its line to rfOS ────────────
; edx = port, ebx = as tf_nodes has it (bits 0-2 size - 1, 3 in, 4 string)
; → eax = 1 ours, 0 not (rbx, rdx kept)
ld_io:
    test ebx, 0x10
    jnz  .no
    cmp  edx, 0xCFC
    jb   .q
    cmp  edx, 0xCFF
    jbe  .pci
.q: cmp  edx, 0x5E0
    je   .word
    cmp  edx, 0x5E4
    je   .head
    cmp  edx, 0x5E8
    je   .done
.no:xor  eax, eax
    ret
.y: mov  eax, 1
    ret

; a word of a frame, out or in
.word:
    test ebx, 8
    jnz  .wi
    mov  ecx, [rel l_oun]
    cmp  ecx, FQ_SZ - 4
    jae  .y
    mov  eax, [vx_g]
    lea  rdi, [rel l_out]
    mov  [rdi + rcx], eax
    add  dword [rel l_oun], 4
    jmp  .y
.wi:mov  eax, [rel l_kr]                 ; the frame it is reading
    xor  ecx, ecx
    cmp  eax, [rel l_kw]
    je   .wz
    and  eax, FQ_N - 1
    imul eax, eax, FQ_SZ
    lea  rdi, [rel l_kq + 4]
    add  rdi, rax
    mov  ecx, [rel l_inp]
    cmp  ecx, FQ_SZ - 8
    ja   .wz0
    add  dword [rel l_inp], 4
    mov  ecx, [rdi + rcx]
    jmp  .wz
.wz0:xor ecx, ecx
.wz:mov  eax, ecx
.in:call tfn_in
    jmp  .y
; out: the frame is whole (kind << 16 | bytes). in: the one waiting, or 0
.head:
    test ebx, 8
    jnz  .hi
    mov  eax, [vx_g]
    movzx ecx, ax
    shr  eax, 16
    mov  dword [rel l_oun], 0
    cmp  ecx, FQ_SZ - 4
    ja   .y
    call ld_took
    jmp  .y
.hi:mov  dword [rel l_inp], 0
    mov  eax, [rel l_kr]
    cmp  eax, [rel l_kw]
    jne  .h1
    xor  eax, eax
    jmp  .in
.h1:and  eax, FQ_N - 1
    imul eax, eax, FQ_SZ
    lea  rdi, [rel l_kq]
    mov  eax, [rdi + rax]
    jmp  .in
.done:
    test ebx, 8
    jnz  .no
    mov  eax, [rel l_kr]
    cmp  eax, [rel l_kw]
    je   .y
    and  eax, FQ_N - 1                   ; the frame it has: gone from here (a
    imul eax, eax, FQ_SZ                 ;   key typed lives on only in the face)
    lea  rdi, [rel l_kq]
    add  rdi, rax
    mov  ecx, FQ_SZ / 8
    xor  eax, eax
    rep  stosq
    inc  dword [rel l_kr]
    jmp  .y

; the adapter's configuration space, at 00:02.0
.pci:
    mov  eax, [pci_addr]
    mov  ecx, eax
    shr  ecx, 8
    and  ecx, 0xFFFF
    cmp  ecx, LG_BDF
    jne  .no
    test eax, eax
    jns  .no
    push rdx
    and  eax, 0xFC
    mov  r8d, eax                        ; r8d = the dword asked for
    mov  r9d, edx
    and  r9d, 3                          ; r9d = the byte in it
    test ebx, 8
    jz   .pw
    call .see
    lea  ecx, [r9*8]
    shr  eax, cl
    call tfn_in
.py:pop  rdx
    mov  eax, 1
    ret
.see:                                    ; r8d → eax as the face sees it
    cmp  r8d, 0x30                       ; no ROM shown
    jne  .s1
    xor  eax, eax
    ret
.s1:cmp  r8d, 0x10
    jb   .sr
    cmp  r8d, 0x24
    ja   .sr
    lea  rcx, [rel l_bar]
    mov  eax, [rcx + r8 - 0x10]
    ret
.sr:mov  eax, [rel l_bdf]
    mov  ecx, r8d
    call pci_rd32
    cmp  r8d, 4
    jne  .s2
    and  eax, ~0x400                     ; its own idea of its line
    mov  ecx, [rel l_cmd]
    and  ecx, 0x400
    or   eax, ecx
    ret
.s2:cmp  r8d, 0x0C
    jne  .s3
    btr  eax, 23                         ; one function
    ret
.s3:cmp  r8d, 0x3C
    jne  .s4
    mov  ax, 0x0100 | LG_IRQ             ; line, pin A
.s4:ret
.pw:mov  eax, [vx_g]
    cmp  r8d, 0x30
    je   .py
    cmp  r8d, 0x3C
    je   .py
    cmp  r8d, 0x10
    jb   .p1
    cmp  r8d, 0x24
    ja   .p1
    mov  ecx, ebx                        ; a window: kept here, never moved
    and  ecx, 7
    cmp  ecx, 3
    jne  .py
    lea  rcx, [rel l_bar]
    and  eax, [rcx + r8 - 0x10 + 24]
    mov  esi, [rcx + r8 - 0x10]
    and  esi, 0xF
    or   eax, esi
    mov  [rcx + r8 - 0x10], eax
    jmp  .py
.p1:cmp  r8d, 4
    jne  .p2
    test r9d, r9d
    jnz  .p2
    mov  [rel l_cmd], eax
    or   eax, 0x400                      ; its pin stays off (rfOS looks instead)
.p2:mov  r10d, eax
    mov  eax, [rel l_bdf]
    or   eax, 0x80000000
    or   eax, r8d
    mov  dx, 0xCF8
    HWOUT dx, eax
    lea  edx, [r9 + 0xCFC]
    mov  eax, r10d
    mov  ecx, ebx
    and  ecx, 7
    jz   .p8
    cmp  ecx, 1
    je   .p16
    HWOUT dx, eax
    jmp  .py
.p8:HWOUT dx, al
    jmp  .py
.p16:
    HWOUT dx, ax
    jmp  .py

; ── frames ──────────────────────────────────────────────────────────────────
ld_took:                                 ; one from the face: al = kind, ecx bytes in l_out
    cmp  al, 'T'
    je   .t
    cmp  al, 'H'                         ; the next line it asks for is a secret
    jne  .nh                             ;   (its key): dots as it is typed,
    mov  qword [sub_hide], 1             ;   never remembered, wiped once given
    ret
.nh:
    cmp  al, 'S'
    je   .s
    cmp  al, 'U'
    jne  .x
    mov  eax, [rel l_uw]                 ; a datagram for rfOS
    sub  eax, [rel l_ur]
    cmp  eax, FQ_N
    jae  .x
    mov  eax, [rel l_uw]
    and  eax, FQ_N - 1
    imul eax, eax, FQ_SZ
    lea  rdi, [rel l_uq]
    add  rdi, rax
    mov  [rdi], ecx
    add  rdi, 4
    lea  rsi, [rel l_out]
    rep  movsb
    inc  dword [rel l_uw]
.x: ret
.t: mov  edx, [rel l_txn]                ; words to show
    mov  eax, L_TXSZ - 1
    sub  eax, edx
    cmp  ecx, eax
    cmova ecx, eax
    lea  rdi, [rel l_txt]
    add  rdi, rdx
    add  [rel l_txn], ecx
    lea  rsi, [rel l_out]
.c: jecxz .x                             ; (plain text only)
    lodsb
    cmp  al, 10
    je   .p
    cmp  al, 32
    jb   .q
    cmp  al, 127
    jb   .p
.q: mov  al, '?'
.p: stosb
    dec  ecx
    jmp  .c
.s: mov  al, [rel l_out]
    and  al, 1
    mov  [rel l_up], al
    mov  byte [rel l_news], 1
    ret

ld_wipe:                                 ; what was lent: nothing of it left
    push rax                             ;   (the line's frames, and the face's
    push rcx                             ;   RAM, where its network's key was)
    push rdi
    lea  rdi, [rel l_kq]
    mov  ecx, FQ_N * FQ_SZ / 8
    xor  eax, eax
    rep  stosq
    mov  edi, TF_GRAM
    mov  ecx, GX_RAM / 8
    rep  stosq
    pop  rdi
    pop  rcx
    pop  rax
    ret

ld_send:                                 ; rsi, ecx bytes: a datagram out
    mov  edx, 'U'
ld_push:                                 ; … dl = its kind: to the face
    push rdi
    cmp  ecx, FQ_SZ - 4
    ja   .x
    mov  eax, [rel l_kw]
    sub  eax, [rel l_kr]
    cmp  eax, FQ_N
    jae  .x
    mov  eax, [rel l_kw]
    and  eax, FQ_N - 1
    imul eax, eax, FQ_SZ
    lea  rdi, [rel l_kq]
    add  rdi, rax
    movzx edx, dl
    shl  edx, 16
    or   edx, ecx
    mov  [rdi], edx
    add  rdi, 4
    rep  movsb
    inc  dword [rel l_kw]
.x: pop  rdi
    ret
ld_recv:                                 ; rdi → ecx bytes (0: none)
    push rsi
    push rdi
    xor  ecx, ecx
    mov  eax, [rel l_ur]
    cmp  eax, [rel l_uw]
    je   .x
    and  eax, FQ_N - 1
    imul eax, eax, FQ_SZ
    lea  rsi, [rel l_uq]
    add  rsi, rax
    mov  ecx, [rsi]
    add  rsi, 4
    push rcx
    rep  movsb
    pop  rcx
    inc  dword [rel l_ur]
.x: pop  rdi
    pop  rsi
    ret

; ── small ───────────────────────────────────────────────────────────────────
ld_tsc:
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    ret
ld_clock:                                ; TSC ticks a millisecond, by the timer chip
    call ld_tsc
    mov  rbx, rax
    mov  ecx, 100
    call xh_delay_ms
    call ld_tsc
    sub  rax, rbx
    xor  edx, edx
    mov  ecx, 100
    div  rcx
    or   rax, 1
    mov  [rel l_tms], rax
    mov  [hz_tscms], rax
    ret
ld_hex4:                                 ; ax → four digits
    push rbx
    push rcx
    mov  ebx, eax
    mov  ecx, 4
.l: rol  bx, 4
    mov  al, bl
    and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .p
    add  al, 'a' - '0' - 10
.p: call sub_putc
    loop .l
    pop  rcx
    pop  rbx
    ret

m_prompt:  db "wifi> ",0
m_khz:     db " tsc_early_khz=",0
m_card:    db "[wifi] the adapter ",0
m_card2:   db 10,0
m_usb:     db "[wifi] none on PCI; on USB, port ",0
m_usb2:    db ": it goes over to a controller of its own, lent whole (rfOS's keyboard, mouse and stick stay on xHCI)",10,0
m_unx:     db "[wifi] none on PCI; for one on USB, rfOS's own xHCI must run first: type `usb`, then `wifi`",10,0
m_uni:     db "[wifi] none on PCI; lending a USB one needs an Intel chipset with xHCI (7, 8 or 9 series) for now",10,0
m_und:     db "[wifi] none on PCI, and nothing on USB but rfOS's own keyboard, mouse and stick",10,0
m_une:     db "[wifi] none on PCI; the USB one's EHCI controller is not where Intel puts it",10,0
m_none:    db "[wifi] no such network adapter in this machine (`wifi`: wireless, `wifi wired`: wired; `wifi hw` lists what is here)",10,0
m_read:    db "[wifi] reading the Linux face from the stick ",0
m_ok:      db " here",10,0
m_nopack:  db 10,"[wifi] no wifi pack on this stick: add wifi.pack with drop-iso",10,0
m_nowin:   db "[wifi] the firmware left this adapter without a usable window",10,0
m_wait:    db "[wifi] lent to a Linux face, stepped by rfOS. It starts now; its first question takes a minute or a few. `quit` or `exit` stops it",10,0
m_again:   db "[wifi] already lent; type for it, or `quit` (`exit`)",10,0
m_off:     db "[wifi] off: the adapter is rfOS's again",10,0
m_stop:    db 10,"[wifi] the Linux face stopped:",10,0
m_hdev:    db "[wifi] ",0
m_husb:    db "[wifi] USB controller ",0
m_hpc:     db "[wifi] this computer: ",0
m_hboard:  db "[wifi] its board: ",0
m_hwless:  db "  wireless, class ",0
m_hwired:  db "  wired, class ",0
m_hother:  db "  other network, class ",0
m_hrev:    db ", revision ",0
m_hsub:    db ", made as ",0
m_hat:     db 10,"       at ",0
m_hwin:    db ", windows ",0
m_hdrv:    db 10,"       driver on this stick: ",0
m_hnopk:   db "no adapter pack here",0
m_hnodrv:  db "none knows it (`wifi help 9`)",0
m_hnone:   db "[wifi] no network device on PCI. One on USB doesn't show here",10,0
m_hend:    db "[wifi] nothing was changed. `wifi help`: the guide",10,0
m_ind:     db "  ",0
m_hlist:   db "`wifi help 1` reads part 1, and so on",10,0
m_hnopart: db "the guide has no such part: `wifi help` lists them",10,0
m_hmore:   db "-- `wifi more` for the rest --",10,0
m_hover:   db "-- end of this part; `wifi help` lists them --",10,0
ld_file_end:

    absolute LD_BASE + LD_SECTORS * 512
    alignb 64
l_sec:     resb 512
l_pg:      resb 512
l_gpos:    resd 1                        ; the guide: where `wifi more` goes on
l_glba:    resd 1
l_haspk:   resb 1
    alignb 4
l_ap:      resd 1                        ; where the pack starts (ld_where)
l_ix:      resb 4096                     ; the stick's ISO list
    alignb 8
L_TXSZ     equ 8192
l_bss:
l_oldkeys: resq 1
l_tms:     resq 1
l_zen:     resq 1                       ; the prompt's rest (its magic), while lent
l_tick:    resq 1
l_look:    resq 1
l_bar:     resd 24                       ; 6 each: as read, writable, real, size
l_bdf:     resd 1
l_files:   resd 1
l_filen:   resd 1
l_vend:    resd 1
l_novend:  resd 3                        ; (stays zero)
l_dot:     resd 1
l_cmd:     resd 1
l_oun:     resd 1
l_inp:     resd 1
l_kr:      resd 1
l_kw:      resd 1
l_ur:      resd 1
l_uw:      resd 1
l_txn:     resd 1
l_win:     resb 1
l_usb:     resb 1
l_uport:   resd 1
l_x2pr:    resd 1
l_pssen:   resd 1
l_up:      resb 1
l_news:    resb 1
    alignb 16
l_out:     resb FQ_SZ
l_txt:     resb L_TXSZ
l_kq:      resb FQ_N * FQ_SZ
l_uq:      resb FQ_N * FQ_SZ
l_bss_end:
%if l_bss_end > 0x0E7F0000
%error "lend.asm reaches the stepper's page cache"
%endif
