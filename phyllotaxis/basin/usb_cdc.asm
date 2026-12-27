; ════════════════════════════════════════════════════════════════════════════
; usb_cdc.asm: a USB network device by its class, in the same USB layer as
; usb_xhci.asm: CDC Ethernet (ECM, class 02 subclass 06 with its data
; interface, class 0A). Phones sharing their connection and USB Ethernet
; adapters say they are this class; no driver for any one product (bare
; metal only)
;
; Josef, 27 Dec 2026: "Our path to letting hardware self-describe, let, wu
; wei ... once we find our cheat code, we won't need drivers piecemeal".
; The device describes itself in its configuration: which configuration
; speaks ECM, which interface carries the data and on which alternate
; setting, its bulk endpoints, and (in its Ethernet descriptor) where its
; own MAC address is written. That is all this file reads.
;
; Frames cross as they are: one Ethernet frame per bulk transfer, a short
; packet (or a zero-length one) ending it. One receive is always queued;
; its completion is taken by xh_poll (cd_event), the frame held until read.
;
;   usb net [a.b.c.d [e.f.g.h]]   its MAC; with an address, one ARP "who
;                       has" for it broadcast (from e.f.g.h, else a probe from
;                       0.0.0.0); then 3 s of every frame that came in
;
; Not here yet: NCM, RNDIS (Raphael: most Android phones), the hatch and
; the wormhole over it.
; ════════════════════════════════════════════════════════════════════════════

CD_OUT      equ XH_BASE + 0x60000        ; bulk OUT ring
CD_IN       equ XH_BASE + 0x61000        ; bulk IN ring
CD_TXB      equ XH_BASE + 0x62000        ; a frame out (2 KB)
CD_RXB      equ XH_BASE + 0x63000        ; a frame in (2 KB)
CD_RXMAX    equ 2048

section .text

; cd_try: rsi = device record (addressed, device descriptor read; its
; configurations counted in cd_ncfg) → eax = 1 when it is ECM, taken
cd_try:
    push r8
    push rbx
    push rcx
    push rdx
    push rdi
    push r12
    cmp  byte [rel cd_up], 0             ; one network device
    jne  .no
    xor  r12d, r12d
.c: movzx eax, byte [rel cd_ncfg]
    cmp  r12d, eax
    jae  .no
    mov  rax, 0x00FF000002000680         ; configuration r12, 255 bytes
    mov  ecx, r12d
    shl  rcx, 16
    or   rax, rcx
    call xh_ctl
    cmp  eax, 1
    je   .p
    cmp  eax, 13
    jne  .n
.p: call cd_parse
    test eax, eax
    jnz  .y
.n: inc  r12d
    jmp  .c
.y: ; its configuration, the data interface's alternate setting
    movzx eax, byte [rel cd_cfgv]
    shl  rax, 16
    or   rax, 0x0900
    call xh_ctl
    cmp  eax, 1
    jne  .fail
    movzx eax, byte [rel cd_dalt]        ; SET_INTERFACE
    shl  rax, 16
    movzx ecx, byte [rel cd_dif]
    shl  rcx, 32
    or   rax, rcx
    or   rax, 0x0B01
    call xh_ctl
    ; its MAC: the string its Ethernet descriptor names, 12 hex digits
    movzx eax, byte [rel cd_imac]
    test eax, eax
    jz   .nomac
    shl  rax, 16
    mov  rcx, 0x00FF040903000680
    or   rax, rcx
    call xh_ctl
    cmp  eax, 1
    je   .ms
    cmp  eax, 13
    jne  .nomac
.ms:xor  ecx, ecx
.mh:movzx eax, byte [XH_DESC + 2 + rcx*4]
    call cd_hex
    mov  ebx, eax
    shl  ebx, 4
    movzx eax, byte [XH_DESC + 4 + rcx*4]
    call cd_hex
    or   eax, ebx
    lea  rdx, [rel cd_mac]
    mov  [rdx + rcx], al
    inc  ecx
    cmp  ecx, 6
    jb   .mh
.nomac:
    ; the two bulk endpoints, their rings
    movzx eax, byte [rel cd_bout]        ; dci: OUT = ep·2, IN = ep·2 + 1
    and  eax, 15
    shl  eax, 1
    mov  [rel cd_dout], al
    movzx ebx, byte [rel cd_bin]
    and  ebx, 15
    lea  ebx, [rbx*2 + 1]
    mov  [rel cd_din], bl
    call xh_in_clear
    mov  eax, 1
    movzx ecx, byte [rel cd_dout]
    bts  eax, ecx
    bts  eax, ebx
    mov  [XH_IN + 4], eax
    movzx ecx, byte [rel cd_dout]        ; entries = the larger dci
    cmp  ecx, ebx
    jae  .mx
    mov  ecx, ebx
.mx:mov  r8d, [rel xh_ctx]
    lea  rdi, [XH_IN + r8]
    movzx eax, byte [rsi + 31]
    shl  eax, 12
    add  eax, XH_OUT
    mov  edx, [rax]
    and  edx, 0x07FFFFFF
    shl  ecx, 27
    or   edx, ecx
    mov  [rdi], edx
    mov  edx, [rax + 4]
    mov  [rdi + 4], edx
    mov  edx, [rax + 8]
    mov  [rdi + 8], edx
    mov  rdi, CD_OUT
    mov  ecx, 1024
    xor  eax, eax
    rep  stosq
    lea  rdi, [rel cd_ro]
    mov  dword [rdi + 4], 0
    mov  byte [rdi + 3], 1
    lea  rdi, [rel cd_ri]
    mov  dword [rdi + 4], 0
    mov  byte [rdi + 3], 1
    push qword [rel xh_bmps]
    mov  eax, [rel cd_mps]
    mov  [rel xh_bmps], eax
    movzx eax, byte [rel cd_dout]
    mov  ecx, 2                          ; bulk OUT
    mov  rdx, CD_OUT
    call xh_bulkctx
    movzx eax, byte [rel cd_din]
    mov  ecx, 6                          ; bulk IN
    mov  rdx, CD_IN
    call xh_bulkctx
    pop  rax
    mov  [rel xh_bmps], eax
    mov  rax, XH_IN
    xor  edx, edx
    mov  ecx, 12 << 10                   ; configure endpoint
    movzx r8d, byte [rsi]
    shl  r8d, 24
    or   ecx, r8d
    call xh_cmd
    cmp  eax, 1
    jne  .fail
    ; directed, broadcast and multicast frames (SET_ETHERNET_PACKET_FILTER)
    movzx eax, byte [rel cd_cif]
    shl  rax, 32
    mov  rcx, 0x000E4321
    or   rax, rcx
    call xh_ctl
    mov  al, [rsi]
    mov  [rel cd_slot], al
    inc  dword [rel xh_ndev]             ; the record stays (its slot)
    mov  byte [rel cd_up], 1
    mov  byte [rel cd_rxok], 0
    call cd_rxq
    lea  rsi, [rel cd_m_up]
    call sub_puts
    call cd_putmac
    lea  rsi, [rel xh_m_nl]
    call sub_puts
    mov  eax, 1
    jmp  .x
.fail:
    lea  rsi, [rel cd_m_fail]
    call sub_puts
.no:xor  eax, eax
.x: pop  r12
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  r8
    ret

; cd_hex: al = an ASCII hex digit → eax = 0..15
cd_hex:
    sub  eax, '0'
    cmp  eax, 9
    jbe  .x
    and  eax, ~0x20                      ; (lower case to upper)
    sub  eax, 'A' - '0' - 10
    and  eax, 15
.x: ret

; cd_parse: a configuration at XH_DESC → eax = 1 when it speaks ECM: its
; value, the control and data interfaces, the alternate setting with the
; two bulk endpoints, the MAC's string index
cd_parse:
    push rbx
    push rcx
    push rdx
    mov  al, [XH_DESC + 5]
    mov  [rel cd_cfgv], al
    mov  byte [rel cd_imac], 0
    mov  byte [rel cd_bin], 0
    mov  byte [rel cd_bout], 0
    movzx ecx, word [XH_DESC + 2]
    cmp  ecx, 255
    jbe  .t
    mov  ecx, 255
.t: xor  ebx, ebx
    xor  edx, edx                        ; dl: 1 in the ECM control interface,
.l: cmp  ebx, ecx                        ;   2 in a data interface after it
    jae  .no
    movzx eax, byte [XH_DESC + rbx]
    test eax, eax
    jz   .no
    cmp  byte [XH_DESC + rbx + 1], 4     ; interface
    jne  .fn
    cmp  word [XH_DESC + rbx + 5], 0x0602   ; communications, ECM
    jne  .da
    mov  al, [XH_DESC + rbx + 2]
    mov  [rel cd_cif], al
    mov  dl, 1
    jmp  .n
.da:test dl, dl
    jz   .n
    cmp  byte [XH_DESC + rbx + 5], 0x0A  ; data
    jne  .n
    mov  al, [XH_DESC + rbx + 2]
    mov  [rel cd_dif], al
    mov  al, [XH_DESC + rbx + 3]
    mov  [rel cd_dalt], al
    mov  byte [rel cd_bin], 0
    mov  byte [rel cd_bout], 0
    mov  dl, 2
    jmp  .n
.fn:cmp  byte [XH_DESC + rbx + 1], 0x24  ; class-specific: Ethernet (0F)
    jne  .ep
    cmp  dl, 1
    jne  .n
    cmp  byte [XH_DESC + rbx + 2], 0x0F
    jne  .n
    mov  al, [XH_DESC + rbx + 3]
    mov  [rel cd_imac], al
    jmp  .n
.ep:cmp  byte [XH_DESC + rbx + 1], 5     ; endpoint
    jne  .n
    cmp  dl, 2
    jne  .n
    mov  al, [XH_DESC + rbx + 3]
    and  al, 3
    cmp  al, 2                           ; bulk
    jne  .n
    movzx eax, word [XH_DESC + rbx + 4]
    and  eax, 0x7FF
    mov  [rel cd_mps], eax
    mov  al, [XH_DESC + rbx + 2]
    test al, 0x80
    jz   .bo
    mov  [rel cd_bin], al
    jmp  .bb
.bo:mov  [rel cd_bout], al
.bb:cmp  byte [rel cd_bin], 0
    je   .n
    cmp  byte [rel cd_bout], 0
    je   .n
    mov  eax, 1
    jmp  .x
.n: movzx eax, byte [XH_DESC + rbx]
    add  ebx, eax
    jmp  .l
.no:xor  eax, eax
.x: pop  rdx
    pop  rcx
    pop  rbx
    ret

; cd_rxq: one receive queued (a whole frame's room)
cd_rxq:
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    lea  rsi, [rel cd_ri]
    mov  rdi, CD_IN
    mov  eax, CD_RXB
    mov  edx, CD_RXMAX
    mov  ecx, (1 << 10) | (1 << 5) | (1 << 2)   ; normal, IOC, ISP
    call xh_ring_put
    movzx eax, byte [rel cd_slot]
    mov  rdi, [rel xh_db]
    lea  rdi, [rdi + rax*4]
    movzx eax, byte [rel cd_din]
    HWST 32, [rdi], eax
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; cd_ring: the receive's doorbell rung again (a device that answered NAK
; and then got a frame need not say so: the controller asks once more)
cd_ring:
    push rax
    push rdi
    movzx eax, byte [rel cd_slot]
    mov  rdi, [rel xh_db]
    lea  rdi, [rdi + rax*4]
    movzx eax, byte [rel cd_din]
    HWST 32, [rdi], eax
    pop  rdi
    pop  rax
    ret

; cd_event: from xh_poll, a transfer event; cl = slot, dl = dci → CF = 1
; when it was this device's (then taken here)
cd_event:
    cmp  byte [rel cd_up], 0
    je   .not
    cmp  cl, [rel cd_slot]
    jne  .not
    cmp  dl, [rel cd_din]
    je   .rx
    cmp  dl, [rel cd_dout]
    jne  .not
    mov  byte [rel cd_txd], 1            ; a frame went out
    stc
    ret
.rx:push rax
    mov  eax, [rel xh_ev + 8]
    shr  eax, 24
    cmp  eax, 1                          ; success, or short (a frame ends
    je   .ok                             ;   short: the usual case)
    cmp  eax, 13
    je   .ok
    pop  rax
    call cd_rxq                          ; a failed one: queued again
    stc
    ret
.ok:mov  eax, [rel xh_ev + 8]
    and  eax, 0xFFFFFF                   ; what was left of the room
    neg  eax
    add  eax, CD_RXMAX
    mov  [rel cd_rxn], eax
    mov  byte [rel cd_rxok], 1
    pop  rax
    stc
    ret
.not:
    clc
    ret

; cd_rx: rdi = a buffer (2 KB) → ecx = the frame's length, 0 when none
cd_rx:
    xor  ecx, ecx
    cmp  byte [rel cd_up], 0
    je   .x
    push rax
    push rcx
    mov  ecx, 16
.p: call xh_poll
    test eax, eax
    jz   .pd
    loop .p
.pd:pop  rcx
    pop  rax
    cmp  byte [rel cd_rxok], 0
    jne  .t
    call cd_ring                         ; nothing yet: ask once more
    jmp  .x
.t:
    push rsi
    push rdi
    mov  ecx, [rel cd_rxn]
    push rcx
    mov  esi, CD_RXB
    rep  movsb
    pop  rcx
    pop  rdi
    pop  rsi
    mov  byte [rel cd_rxok], 0
    call cd_rxq
.x: ret

; cd_tx: rsi = a frame, ecx = its length (≤ 1514; padded to 60) → eax = 0
; when it went out
cd_tx:
    push r8
    push rcx
    push rdx
    push rsi
    push rdi
    mov  eax, 1
    cmp  byte [rel cd_up], 0
    je   .x
    cmp  ecx, 1514
    ja   .x
    mov  edi, CD_TXB
    push rcx
    rep  movsb
    pop  rcx
    cmp  ecx, 60
    jae  .l
    mov  edx, ecx
.z: mov  byte [CD_TXB + rdx], 0
    inc  edx
    cmp  edx, 60
    jb   .z
    mov  ecx, 60
.l: mov  byte [rel cd_txd], 0
    lea  rsi, [rel cd_ro]
    mov  rdi, CD_OUT
    mov  eax, CD_TXB
    mov  edx, ecx
    push rcx
    mov  ecx, (1 << 10) | (1 << 5)       ; normal, IOC
    mov  r8d, [rel cd_mps]               ; a whole number of packets: a
    dec  r8d                             ;   zero-length one ends the frame
    test edx, r8d
    jnz  .one
    mov  ecx, 1 << 10                    ; (no IOC on the first)
    call xh_ring_put
    xor  eax, eax
    xor  edx, edx
    mov  ecx, (1 << 10) | (1 << 5)
.one:
    call xh_ring_put
    pop  rcx
    movzx eax, byte [rel cd_slot]
    mov  rdi, [rel xh_db]
    lea  rdi, [rdi + rax*4]
    movzx eax, byte [rel cd_dout]
    HWST 32, [rdi], eax
    mov  edx, 500                        ; until the controller says it went
.w: call xh_poll                         ;   (half a second at most)
    cmp  byte [rel cd_txd], 0
    jne  .ok
    test eax, eax
    jnz  .w
    mov  ecx, 1
    call xh_delay_ms
    dec  edx
    jnz  .w
    mov  eax, 1
    jmp  .x
.ok:xor  eax, eax
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  r8
    ret

cd_putmac:                               ; its MAC, xx:xx:xx:xx:xx:xx
    push rax
    push rcx
    push rdx
    xor  ecx, ecx
.l: lea  rdx, [rel cd_mac]
    mov  al, [rdx + rcx]
    call xh_hex8
    inc  ecx
    cmp  ecx, 6
    jae  .x
    mov  al, ':'
    call sub_putc
    jmp  .l
.x: pop  rdx
    pop  rcx
    pop  rax
    ret

; cd_ip: rbx = "a.b.c.d" → eax = its four bytes (first low), rbx past it
cd_ip:
    push rcx
    push rdx
    push rsi
    xor  esi, esi
    xor  ecx, ecx                        ; cl = which byte
.q: xor  eax, eax
.d: movzx edx, byte [rbx]
    sub  edx, '0'
    cmp  edx, 9
    ja   .qe
    imul eax, eax, 10
    add  eax, edx
    inc  rbx
    jmp  .d
.qe:and  eax, 0xFF
    shl  eax, cl
    or   esi, eax
    add  cl, 8
    cmp  byte [rbx], '.'
    jne  .x
    inc  rbx
    cmp  cl, 32
    jb   .q
.x: mov  eax, esi
    pop  rsi
    pop  rdx
    pop  rcx
    ret

; cd_cmd: rbx = past "net" in `usb net [a.b.c.d [ours]]`
cd_cmd:
    push rbx
    push r12
    push r13
    cmp  byte [rel cd_up], 0
    jne  .up
    lea  rsi, [rel cd_m_none]
    call sub_puts
    jmp  .x
.up:lea  rsi, [rel cd_m_mac]
    call sub_puts
    call cd_putmac
    lea  rsi, [rel xh_m_nl]
    call sub_puts
.sp:cmp  byte [rbx], ' '
    jne  .ip
    inc  rbx
    jmp  .sp
.ip:cmp  byte [rbx], '0'                 ; an address: one ARP "who has"
    jb   .ls
    cmp  byte [rbx], '9'
    ja   .ls
    call cd_ip
    mov  r12d, eax                       ; the one asked for
    xor  r13d, r13d                      ; ours: none, unless given
.s2:cmp  byte [rbx], ' '
    jne  .s3
    inc  rbx
    jmp  .s2
.s3:cmp  byte [rbx], '0'
    jb   .arp
    cmp  byte [rbx], '9'
    ja   .arp
    call cd_ip
    mov  r13d, eax
.arp:
    mov  rdi, CD_TXB + 0x400             ; the frame, built beside the send
    mov  dword [rdi], 0xFFFFFFFF         ;   buffer
    mov  word [rdi + 4], 0xFFFF
    lea  rsi, [rel cd_mac]
    mov  eax, [rsi]
    mov  [rdi + 6], eax
    mov  [rdi + 22], eax                 ; sender's hardware address
    mov  ax, [rsi + 4]
    mov  [rdi + 10], ax
    mov  [rdi + 26], ax
    mov  word [rdi + 12], 0x0608         ; ARP
    mov  dword [rdi + 14], 0x00080100    ; Ethernet, IPv4
    mov  dword [rdi + 18], 0x01000406    ; 6, 4, request
    mov  [rdi + 28], r13d                ; sender's address (0: a probe)
    mov  dword [rdi + 32], 0
    mov  word [rdi + 36], 0
    mov  [rdi + 38], r12d                ; the one asked for
    mov  rsi, rdi
    mov  ecx, 42
    call cd_tx
    lea  rsi, [rel cd_m_arp]
    test eax, eax
    jz   .as
    lea  rsi, [rel cd_m_txbad]
.as:call sub_puts
.ls:mov  r13d, 3000                      ; 3 s of what comes in
    xor  r12d, r12d
.lw:mov  rdi, CD_TXB + 0x800
    call cd_rx
    test ecx, ecx
    jz   .lz
    inc  r12d
    cmp  r12d, 20
    ja   .lz
    lea  rsi, [rel cd_m_rx]
    call sub_puts
    mov  eax, ecx
    call sub_putdec
    lea  rsi, [rel cd_m_rx2]
    call sub_puts
    mov  al, [CD_TXB + 0x800 + 12]
    call xh_hex8
    mov  al, [CD_TXB + 0x800 + 13]
    call xh_hex8
    lea  rsi, [rel cd_m_rx3]
    call sub_puts
    xor  ecx, ecx
.sm:mov  al, [CD_TXB + 0x800 + 6 + rcx]
    call xh_hex8
    inc  ecx
    cmp  ecx, 6
    jae  .se
    mov  al, ':'
    call sub_putc
    jmp  .sm
.se:cmp  word [CD_TXB + 0x800 + 12], 0x0608   ; an ARP answer: who has it
    jne  .nl
    cmp  word [CD_TXB + 0x800 + 20], 0x0200
    jne  .nl
    lea  rsi, [rel cd_m_is]
    call sub_puts
    xor  ecx, ecx
.ia:movzx eax, byte [CD_TXB + 0x800 + 28 + rcx]
    push rcx
    call sub_putdec
    pop  rcx
    inc  ecx
    cmp  ecx, 4
    jae  .nl
    mov  al, '.'
    call sub_putc
    jmp  .ia
.nl:lea  rsi, [rel xh_m_nl]
    call sub_puts
.lz:mov  ecx, 1
    call xh_delay_ms
    dec  r13d
    jnz  .lw
    lea  rsi, [rel cd_m_cnt]
    call sub_puts
    mov  eax, r12d
    call sub_putdec
    lea  rsi, [rel xh_m_nl]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

cd_m_up:    db "[usb] a network device by its class (CDC Ethernet): frames through this OS, MAC ",0
cd_m_fail:  db "[usb] a CDC Ethernet device that would not take its configuration",10,0
cd_m_none:  db "[usb] no CDC Ethernet device (a phone sharing its connection, a USB Ethernet adapter); run `usb` with one in",10,0
cd_m_mac:   db "[usb] net: MAC ",0
cd_m_arp:   db "[usb] net: ARP who-has sent",10,0
cd_m_txbad: db "[usb] net: the frame did not go out",10,0
cd_m_rx:    db "[usb] net: in ",0
cd_m_rx2:   db " bytes, type ",0
cd_m_rx3:   db " from ",0
cd_m_is:    db ", ARP answer for ",0
cd_m_cnt:   db "[usb] net: frames in, 3 s: ",0

HIRES cd_mac, 8
HIRES cd_ro, 8
HIRES cd_ri, 8
HIRES cd_mps, 4
HIRES cd_rxn, 4
HIRES cd_up, 1
HIRES cd_ncfg, 1
HIRES cd_cfgv, 1
HIRES cd_cif, 1
HIRES cd_dif, 1
HIRES cd_dalt, 1
HIRES cd_imac, 1
HIRES cd_bin, 1
HIRES cd_bout, 1
HIRES cd_din, 1
HIRES cd_dout, 1
HIRES cd_slot, 1
HIRES cd_rxok, 1
HIRES cd_txd, 1
