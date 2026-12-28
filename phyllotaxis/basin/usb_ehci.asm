; ════════════════════════════════════════════════════════════════════════════
; usb_ehci.asm: the machine's EHCI controllers taken from the firmware, as
; usb_xhci.asm takes an xHCI: the same USB layer, an older controller (bare
; metal only)
;
;   usb ehci       take every EHCI controller (0C:03:20) from the firmware,
;                  reset each high-speed port, find the boot stick among
;                  them and serve its sectors from here on; full- and
;                  low-speed devices (keyboards, mice) stay on the companion
;                  UHCI controllers, still the firmware's
;
; Josef, 27 Dec 2026, from the X58 (ICH10): the firmware runs both EHCI and
; all six UHCI schedules nonstop, with an SMI on every USB event, which keeps
; the south bridge hot. Here the cool form: no periodic schedule at all, and
; the asynchronous one switched on only for the length of a transfer. Between
; transfers the controller has nothing to fetch.
;
; Taking it ends the firmware's own reading of the stick through it (INT 13h)
; until the next boot. So it is a command, until it has been proven on the
; X58; a failure on the way leaves the stick unread (`reboot`).
;
; Not here yet: the UHCI companions (keyboard and mouse), hubs, Intel's
; rate-matching hubs (7/8/9 series: those machines have xHCI, usb_xhci.asm).
; ════════════════════════════════════════════════════════════════════════════

EH_BASE     equ 0x36400000               ; 1 MB of RAM for it, below 4 GB
EH_QH       equ EH_BASE                  ; the one queue head (48 B, 32-aligned)
EH_TD       equ EH_BASE + 0x100          ; transfer descriptors, 64 B apart, 8
EH_TDSZ     equ 64                       ; (a 64-bit controller, HCCPARAMS bit 0, as
                                         ;   Intel's ICH9/10, reads 52 B: the
                                         ;   buffers' high halves at +32..+51, left 0;
                                         ;   32 B apart it took the next one's link
                                         ;   for them and DMA went above 4 GB)
EH_SET      equ EH_BASE + 0x400          ; a control request's 8 bytes
EH_CBW      equ EH_BASE + 0x500          ; command block wrapper, 31 B
EH_CSW      equ EH_BASE + 0x600          ; command status wrapper, 13 B
EH_DESC     equ EH_BASE + 0x1000         ; descriptors, 4 KB
EH_DATA     equ EH_BASE + 0x10000        ; sectors, 32 KB, page-aligned
EH_SMAX     equ 64                       ; sectors a transfer
EH_ADDR     equ 1                        ; the stick's address on its bus

section .text

; eh_regs: rbx = operational registers of the controller being served
; eh_take: → eax = 1 when the boot stick is served from here
eh_take:
    push rbx
    push r12
    push r13
    push r14
    cmp  byte [rel eh_sdisk], 0
    jne  .al
    cmp  byte [rel xh_sdisk], 0          ; the xHCI has it already
    jne  .al
    push rdi                             ; the boot disk's sector 0, read the
    xor  eax, eax                        ;   last time through the firmware
    mov  ecx, 1
    lea  rdi, [rel eh_mbr]
    call disk_read
    pop  rdi
    test eax, eax
    jnz  .nombr
    xor  r12d, r12d                      ; r12d: where hw_find looks next
.c: mov  eax, 0x0C0320
    mov  ecx, 8
    mov  edx, r12d
    call hw_find
    cmp  eax, -1
    je   .end
    lea  r12d, [rax + 0x100]
    mov  [rel eh_bdf], eax
    movzx r13d, byte [rel eh_sdisk]
    call eh_ctl                          ; every EHCI taken, the stick's and the
    test r13d, r13d                      ;   rest (their ports to the companions),
    jnz  .c                              ;   so no firmware schedule runs on
    cmp  byte [rel eh_sdisk], 0
    je   .c
    mov  rax, [rel eh_mmio]              ; the stick's controller, kept
    mov  [rel eh_smmio], rax
    mov  rax, [rel eh_op]
    mov  [rel eh_sop], rax
    mov  eax, [rel eh_bdf]
    mov  [rel eh_sbdf], eax
    jmp  .c
.end:
    cmp  byte [rel eh_sdisk], 0
    je   .end2
    mov  rax, [rel eh_smmio]
    mov  [rel eh_mmio], rax
    mov  rax, [rel eh_sop]
    mov  [rel eh_op], rax
    mov  eax, [rel eh_sbdf]
    mov  [rel eh_bdf], eax
.end2:
    xor  eax, eax
    cmp  byte [rel eh_sdisk], 0
    je   .x
    movzx eax, byte [0x7FD7]             ; the boot disk's number: ours now
    sub  eax, 0x80
    cmp  eax, ST_DISKS
    jae  .x1
    lea  rdx, [rel st_kind]
    mov  byte [rdx + rax], 3
.x1:mov  eax, 1
    jmp  .x
.al:lea  rsi, [rel eh_m_al]
    call sub_puts
    mov  eax, 1
    jmp  .x
.nombr:
    lea  rsi, [rel eh_m_nombr]
    call sub_puts
    xor  eax, eax
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; eh_hsdev: is the firmware serving a high-speed device on an EHCI port now
; (a port connected, enabled, owned by the EHCI) → eax = 1. Ports with a
; full- or low-speed device still on the EHCI side go to the companion
; (that is where `usb uhci` reads keyboards); the enabled ones are untouched
eh_hsdev:
    push rbx
    mov  byte [rel eh_hsseen], 0
    push rcx
    push rdx
    push r12
    push r13
    xor  r12d, r12d
.c: mov  eax, 0x0C0320
    mov  ecx, 8
    mov  edx, r12d
    call hw_find
    cmp  eax, -1
    je   .no
    lea  r12d, [rax + 0x100]
    mov  ecx, 0x10
    call pci_rd32
    and  eax, ~0xFF
    jz   .c
    mov  r13d, eax
    mov  rax, r13
    call au_map_mmio
    HWLDZX 8, eax, [r13]                 ; CAPLENGTH
    lea  rbx, [r13 + rax]
    HWLD 32, eax, [r13 + 4]              ; ports
    and  eax, 15
    mov  edx, eax
    HWLD 32, eax, [rbx + 0x40]           ; CONFIGFLAG: ports routed here
    test eax, 1
    jz   .c
    xor  ecx, ecx
.p: cmp  ecx, edx
    jae  .c
    HWLD 32, eax, [rbx + 0x44 + rcx*4]
    push rax
    and  eax, (1 << 13) | 5              ; owner, enabled, connected
    cmp  eax, 5
    jne  .fs
    mov  byte [rel eh_hsseen], 1         ; the firmware's high-speed device
    jmp  .pn
.fs:cmp  eax, 1                          ; connected, not enabled, still ours:
    jne  .pn                             ;   a full- or low-speed device the
    mov  eax, [rsp]                      ;   firmware left on this side, for
    and  eax, ~0x2A                      ;   its companion now (as the EHCI
    or   eax, 1 << 13                    ;   rules say)
    HWST 32, [rbx + 0x44 + rcx*4], eax
.pn:pop  rax
    inc  ecx
    jmp  .p
.no:movzx eax, byte [rel eh_hsseen]
.x: pop  r13
    pop  r12
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; eh_ctl: one controller, eh_bdf: from the firmware, reset, its ports
eh_ctl:
    push r12
    push r13
    lea  rsi, [rel eh_m_ctl]
    call sub_puts
    mov  eax, [rel eh_bdf]
    shr  eax, 11
    and  eax, 31
    call sub_putdec
    lea  rsi, [rel xh_m_nl]
    call sub_puts
    mov  eax, [rel eh_bdf]
    call au_enable                       ; memory space + bus master
    mov  eax, [rel eh_bdf]
    mov  ecx, 0x10
    call pci_rd32
    and  eax, ~0xFF
    jz   .bad
    mov  r12d, eax
    mov  rax, r12
    call au_map_mmio
    mov  [rel eh_mmio], r12
    HWLDZX 8, eax, [r12]                 ; CAPLENGTH
    lea  rbx, [r12 + rax]
    mov  [rel eh_op], rbx
    HWLD 32, eax, [r12 + 4]              ; HCSPARAMS: ports
    and  eax, 15
    mov  [rel eh_ports], eax
    ; legacy hand-off: USBLEGSUP in configuration space (HCCPARAMS EECP)
    HWLD 32, eax, [r12 + 8]
    shr  eax, 8
    movzx r13d, al
    cmp  r13d, 0x40
    jb   .noleg
    mov  eax, [rel eh_bdf]
    mov  ecx, r13d
    call pci_rd32
    cmp  al, 1
    jne  .noleg
    mov  esi, eax
    or   esi, 1 << 24                    ; HC OS Owned
    mov  eax, [rel eh_bdf]
    mov  ecx, r13d
    call pci_wr32
    mov  r14d, 1000
.lw:mov  eax, [rel eh_bdf]
    mov  ecx, r13d
    call pci_rd32
    test eax, 1 << 16                    ; HC BIOS Owned gone
    jz   .lg
    mov  ecx, 1
    call xh_delay_ms
    dec  r14d
    jnz  .lw
.lg:mov  eax, [rel eh_bdf]               ; its SMIs off, their status cleared
    lea  ecx, [r13 + 4]
    mov  esi, 0xE0000000
    call pci_wr32
.noleg:
    ; halt, reset
    HWRMW and, 32, [rbx], ~1             ; Run/Stop off
    mov  r14d, 100
.hw:HWTEST 32, [rbx + 4], 1 << 12        ; HCHalted
    jnz  .hd
    mov  ecx, 1
    call xh_delay_ms
    dec  r14d
    jnz  .hw
.hd:HWST 32, [rbx], 2                    ; HCRESET
    mov  r14d, 250
.rw:HWTEST 32, [rbx], 2
    jz   .rd
    mov  ecx, 1
    call xh_delay_ms
    dec  r14d
    jnz  .rw
    jmp  .bad
.rd:cmp  byte [rel eh_sdisk], 0          ; another EHCI, the stick served on
    jne  .x                              ;   one before: left halted, its ports
                                         ;   with the companions (reset's own
                                         ;   CONFIGFLAG 0), no schedule, cold
    HWST 32, [rbx + 8], 0                ; no interrupts: polled
    HWST 32, [rbx + 0x10], 0             ; CTRLDSSEGMENT: below 4 GB
    mov  rdi, EH_BASE                    ; our RAM clean
    mov  ecx, 0x20000 / 8
    xor  eax, eax
    rep  stosq
    mov  dword [EH_QH], EH_QH | 2        ; the queue head, alone on the list
    mov  dword [EH_QH + 16], 1
    mov  dword [EH_QH + 20], 1
    HWST 32, [rbx + 0x18], EH_QH         ; ASYNCLISTADDR
    HWST 32, [rbx], 0x00080001           ; run; no schedule on (the cool form)
    HWST 32, [rbx + 0x40], 1             ; CONFIGFLAG: the ports to EHCI
    mov  ecx, 20
    call xh_delay_ms
    xor  r12d, r12d
.p: cmp  r12d, [rel eh_ports]
    jae  .x
    cmp  byte [rel eh_sdisk], 0
    jne  .r
    mov  ecx, r12d
    call eh_port
    inc  r12d
    jmp  .p
.r: inc  r12d                            ; the stick found: every port after it
    cmp  r12d, [rel eh_ports]            ;   with a device not enabled here goes
    jae  .x                              ;   to the companion (keyboards, mice:
    mov  rbx, [rel eh_op]                ;   the UHCI's), as eh_port gives one
    lea  r13, [rbx + 0x44 + r12*4]
    HWLD 32, eax, [r13]
    test eax, 1
    jz   .r
    test eax, 4
    jnz  .r
    and  eax, ~0x2A
    or   eax, 1 << 13
    HWST 32, [r13], eax
    jmp  .r
.bad:
    lea  rsi, [rel eh_m_bad]
    call sub_puts
.x: pop  r13
    pop  r12
    ret

; eh_port: ecx = port (from 0): reset; a high-speed device is looked at,
; others go to the companion controller (the firmware's)
eh_port:
    push r12
    push r13
    mov  r12d, ecx
    mov  rbx, [rel eh_op]
    lea  r13, [rbx + 0x44 + r12*4]       ; PORTSC
    HWLD 32, eax, [r13]
    test eax, 1 << 12                    ; power it if it has a switch
    jnz  .pw
    or   eax, 1 << 12
    and  eax, ~0x2A
    HWST 32, [r13], eax
    mov  ecx, 20
    call xh_delay_ms
    HWLD 32, eax, [r13]
.pw:test eax, 1                          ; something there
    jz   .no
    mov  edx, eax
    shr  edx, 10
    and  edx, 3
    cmp  edx, 1                          ; K state: low speed, not ours
    je   .give
    and  eax, ~(0x2A | 4)                ; reset (enable off)
    or   eax, 1 << 8
    HWST 32, [r13], eax
    mov  ecx, 50
    call xh_delay_ms
    HWLD 32, eax, [r13]
    and  eax, ~(0x2A | (1 << 8))
    HWST 32, [r13], eax
    mov  r12d, 20
.rw:HWTEST 32, [r13], 1 << 8
    jz   .rd
    mov  ecx, 1
    call xh_delay_ms
    dec  r12d
    jnz  .rw
.rd:mov  ecx, 20                         ; the device's reset recovery (USB:
    call xh_delay_ms                     ;   10 ms at least)
    HWLD 32, eax, [r13]
    test eax, 4                          ; enabled: high speed, ours
    jz   .give
    mov  [rel eh_psc], r13               ; (its PORTSC, for what fails)
    call eh_dev
    jmp  .no
.give:
    HWLD 32, eax, [r13]                  ; full or low speed: the companion's
    and  eax, ~0x2A
    or   eax, 1 << 13
    HWST 32, [r13], eax
.no:pop  r13
    pop  r12
    ret

; eh_dev: the device at address 0 on a port just reset: is it the stick?
eh_dev:
    push rbx
    mov  byte [rel eh_addr], 0
    mov  word [rel eh_mps0], 64          ; high speed: 64
    mov  ebx, 3                          ; first its device descriptor at
.ga:mov  rax, 0x0012_0000_0100_0680      ;   address 0 (as the firmwares ask
    mov  ecx, 18                         ;   before an address), up to 3 times
    call eh_ctlx
    test eax, eax
    jz   .sa
    mov  ecx, 20
    call xh_delay_ms
    dec  ebx
    jnz  .ga
    jmp  .no
.sa:mov  ebx, 3
.sl:mov  rax, 0x0000_0000_0001_0500 | (EH_ADDR << 16)   ; SET_ADDRESS
    xor  ecx, ecx
    call eh_ctlx
    test eax, eax
    jz   .ad
    mov  ecx, 20
    call xh_delay_ms
    dec  ebx
    jnz  .sl
    jmp  .no
.ad:mov  byte [rel eh_addr], EH_ADDR
    mov  ecx, 10                         ; (USB: 2 ms at least)
    call xh_delay_ms
    mov  rax, 0x00FF_0000_0200_0680      ; GET_DESCRIPTOR configuration, 255
    mov  ecx, 255
    call eh_ctlx
    test eax, eax
    jnz  .no
    ; the configuration: its value, a mass-storage bulk-only interface, its
    ; bulk endpoints
    mov  al, [EH_DESC + 5]
    mov  [rel eh_cfgv], al
    mov  byte [rel eh_bin], 0
    mov  byte [rel eh_bout], 0
    movzx ecx, word [EH_DESC + 2]
    cmp  ecx, 255
    jbe  .tl
    mov  ecx, 255
.tl:mov  esi, EH_DESC
    lea  edi, [rsi + rcx]
    xor  edx, edx                        ; dl = 1 inside the storage interface
.d: cmp  esi, edi
    jae  .dd
    movzx ecx, byte [rsi]
    test ecx, ecx
    jz   .dd
    cmp  byte [rsi + 1], 4               ; interface
    jne  .ne
    xor  edx, edx
    cmp  word [rsi + 5], 0x0608          ; class 08, subclass 06
    jne  .nx
    cmp  byte [rsi + 7], 0x50            ; bulk only
    jne  .nx
    mov  edx, 1
    jmp  .nx
.ne:cmp  byte [rsi + 1], 5               ; endpoint
    jne  .nx
    test edx, edx
    jz   .nx
    mov  al, [rsi + 3]
    and  al, 3
    cmp  al, 2                           ; bulk
    jne  .nx
    mov  al, [rsi + 2]
    test al, 0x80
    jz   .eo
    mov  [rel eh_bin], al
    jmp  .nx
.eo:mov  [rel eh_bout], al
.nx:add  esi, ecx
    jmp  .d
.dd:cmp  byte [rel eh_bin], 0
    je   .nost
    cmp  byte [rel eh_bout], 0
    je   .nost
    movzx eax, byte [rel eh_cfgv]        ; SET_CONFIGURATION
    shl  rax, 16
    or   rax, 0x0900
    xor  ecx, ecx
    call eh_ctlx
    test eax, eax
    jnz  .no
    mov  byte [rel eh_tin], 0
    mov  byte [rel eh_tout], 0
    mov  ebx, 20                         ; ready? (a fresh stick: unit
.tur:mov dl, 0x00                        ;   attention first)
    push rbx
    xor  ebx, ebx
    xor  ecx, ecx
    call eh_scsi
    pop  rbx
    test eax, eax
    jz   .rdy
    push rbx
    mov  dl, 0x03
    xor  ebx, ebx
    xor  ecx, ecx
    call eh_scsi
    pop  rbx
    mov  ecx, 50
    call xh_delay_ms
    dec  ebx
    jnz  .tur
.rdy:
    mov  dl, 0x28                        ; its sector 0 against the boot disk's
    xor  ebx, ebx
    mov  ecx, 1
    call eh_scsi
    test eax, eax
    jnz  .oth
    mov  esi, EH_DATA
    lea  rdi, [rel eh_mbr]
    mov  ecx, 512
    repe cmpsb
    jne  .oth
    mov  byte [rel eh_sdisk], 1
    lea  rsi, [rel eh_m_sdisk]
    call sub_puts
    jmp  .x
.oth:
    lea  rsi, [rel eh_m_other]
    call sub_puts
    jmp  .x
.nost:
    lea  rsi, [rel eh_m_nost]
    call sub_puts
    jmp  .x
.no:lea  rsi, [rel eh_m_fail]            ; what the controller said: the
    call sub_puts                        ;   first and last descriptor, the
    mov  eax, [EH_TD + 8]                ;   queue head's own, the port
    call eh_hex32
    mov  al, ' '
    call sub_putc
    mov  eax, [EH_TD + EH_TDSZ + 8]
    call eh_hex32
    mov  al, ' '
    call sub_putc
    mov  eax, [EH_TD + 2*EH_TDSZ + 8]
    call eh_hex32
    lea  rsi, [rel eh_m_qh]
    call sub_puts
    mov  eax, [EH_QH + 24]
    call eh_hex32
    lea  rsi, [rel eh_m_psc]
    call sub_puts
    mov  rbx, [rel eh_psc]
    HWLD 32, eax, [rbx]
    call eh_hex32
    lea  rsi, [rel eh_m_sts]             ; the controller: status, command,
    call sub_puts                        ;   list address, capabilities
    mov  rbx, [rel eh_op]
    HWLD 32, eax, [rbx + 4]
    call eh_hex32
    mov  al, ' '
    call sub_putc
    HWLD 32, eax, [rbx]
    call eh_hex32
    mov  al, ' '
    call sub_putc
    HWLD 32, eax, [rbx + 0x18]
    call eh_hex32
    mov  al, ' '
    call sub_putc
    mov  rbx, [rel eh_mmio]
    HWLD 32, eax, [rbx + 8]
    call eh_hex32
    mov  al, 10
    call sub_putc
.x: pop  rbx
    ret

eh_hex32:                                ; eax → 8 hex digits
    push rax
    push rcx
    mov  ecx, 4
.h: rol  eax, 8
    call xh_hex8
    loop .h
    pop  rcx
    pop  rax
    ret

; ── transfers: the one queue head, set for each, the schedule on only while
;    it runs ─────────────────────────────────────────────────────────────────
; eh_td: edi = descriptor, eax = token (toggle, PID, bytes), edx = buffer
eh_td:
    push rcx
    push rdx
    mov  dword [rdi], 1                  ; next: none (set by the caller)
    mov  dword [rdi + 4], 1
    or   eax, (3 << 10) | 0x80           ; three tries, active
    mov  [rdi + 8], eax
    mov  [rdi + 12], edx
    and  edx, ~0xFFF
    mov  ecx, 1
.b: add  edx, 0x1000
    mov  [rdi + 12 + rcx*4], edx
    inc  ecx
    cmp  ecx, 5
    jb   .b
    pop  rdx
    pop  rcx
    ret

; eh_run: al = endpoint (bit 7 IN), ecx = its max packet, edi = last
; descriptor; the chain starts at EH_TD → eax = 0 when every one finished
eh_run:
    push rbx
    push rcx
    push rdx
    push rsi
    movzx edx, byte [rel eh_addr]
    and  eax, 15
    shl  eax, 8
    or   edx, eax
    or   edx, (2 << 12) | (1 << 14) | (1 << 15)   ; high speed, toggle from the
    shl  ecx, 16                         ;   descriptors, head of the list
    or   edx, ecx
    or   edx, 4 << 28                    ; NAK reload
    mov  [EH_QH + 4], edx
    mov  dword [EH_QH + 8], 1 << 30      ; one transaction a micro-frame
    mov  dword [EH_QH + 12], 0
    mov  dword [EH_QH + 16], EH_TD       ; the overlay: the first descriptor
    mov  dword [EH_QH + 20], 1
    mov  dword [EH_QH + 24], 0
    mfence
    mov  rbx, [rel eh_op]
    HWRMW or, 32, [rbx], 1 << 5          ; asynchronous schedule on
    mov  esi, 5000                       ; at most 5 s
.w: mov  eax, [rdi + 8]
    test eax, 0x80                       ; the last one: done
    jz   .dn
    test eax, 0x40                       ; halted somewhere on the way
    jnz  .er
    mov  eax, [EH_QH + 24]
    test eax, 0x40
    jnz  .er
    mov  ecx, 1
    call xh_delay_ms
    dec  esi
    jnz  .w
.er:mov  esi, 1
    jmp  .off
.dn:xor  esi, esi
    test eax, 0x7C                       ; its errors
    jz   .off
    mov  esi, 1
.off:
    HWRMW and, 32, [rbx], ~(1 << 5)      ; off again: nothing to fetch
    mov  ecx, 100
.ow:HWTEST 32, [rbx + 4], 1 << 15        ; the schedule really stopped
    jz   .ox
    push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    loop .ow
.ox:mov  eax, esi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; eh_ctlx: rax = the 8-byte request (data, if any, IN to EH_DESC; ecx bytes)
; → eax = 0 when it went through
eh_ctlx:
    push rdi
    push rdx
    push rcx
    mov  [EH_SET], rax
    mov  edi, EH_TD                      ; setup, toggle 0
    mov  eax, (8 << 16) | (2 << 8)
    mov  edx, EH_SET
    call eh_td
    test ecx, ecx
    jz   .st
    mov  dword [rdi], EH_TD + EH_TDSZ         ; data in, toggle 1
    add  edi, EH_TDSZ
    mov  eax, ecx
    shl  eax, 16
    or   eax, (1 << 31) | (1 << 8)
    mov  edx, EH_DESC
    call eh_td
    mov  dword [rdi + 4], EH_TD + 2*EH_TDSZ     ; a short one goes on to status
    mov  dword [rdi], EH_TD + 2*EH_TDSZ         ; status out, toggle 1
    add  edi, EH_TDSZ
    mov  eax, (1 << 31) | (0 << 8)
    xor  edx, edx
    call eh_td
    jmp  .go
.st:mov  dword [rdi], EH_TD + EH_TDSZ         ; no data: status in, toggle 1
    add  edi, EH_TDSZ
    mov  eax, (1 << 31) | (1 << 8)
    xor  edx, edx
    call eh_td
.go:movzx ecx, word [rel eh_mps0]
    xor  eax, eax                        ; endpoint 0
    call eh_run
    pop  rcx
    pop  rdx
    pop  rdi
    ret

; eh_bulk: al = endpoint, edx = buffer, ecx = bytes (≤ 32 KB) → eax = 0
; when it went through. Its toggle kept here, packet by packet
eh_bulk:
    push rbx
    push rcx
    push rdx
    push rdi
    push r8
    mov  bl, al
    lea  r8, [rel eh_tout]
    test bl, 0x80
    jz   .t
    lea  r8, [rel eh_tin]
.t: mov  edi, EH_TD
.l: mov  eax, ecx                        ; 16 KB a descriptor
    cmp  eax, 0x4000
    jbe  .n
    mov  eax, 0x4000
.n: push rcx
    push rax
    shl  eax, 16
    movzx ecx, byte [r8]
    shl  ecx, 31
    or   eax, ecx
    test bl, 0x80
    jz   .o
    or   eax, 1 << 8                     ; IN
.o: call eh_td
    pop  rax
    lea  ecx, [rax + 511]                ; packets: its toggle that many times
    shr  ecx, 9
    test ecx, ecx
    jnz  .p
    inc  ecx                             ; (an empty one is one packet)
.p: and  ecx, 1
    xor  [r8], cl
    pop  rcx
    add  edx, eax
    sub  ecx, eax
    jbe  .e
    lea  eax, [rdi + EH_TDSZ]
    mov  [rdi], eax
    mov  [rdi + 4], eax
    add  edi, EH_TDSZ
    jmp  .l
.e: mov  al, bl
    mov  ecx, 512
    call eh_run
    pop  r8
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; eh_scsi: dl = command (0x00 test unit ready, 0x03 request sense, 0x28
; read(10), 0x2A write(10)), ebx = LBA, ecx = sectors → eax = 0 when the
; stick says good. Data in EH_DATA
eh_scsi:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r9
    push r10
    mov  r10d, edx
    mov  rdi, EH_CBW
    xor  eax, eax
    mov  [rdi], rax
    mov  [rdi + 8], rax
    mov  [rdi + 16], rax
    mov  [rdi + 24], rax
    mov  dword [rdi], 0x43425355         ; USBC
    inc  dword [rel eh_tag]
    mov  eax, [rel eh_tag]
    mov  [rdi + 4], eax
    mov  r9d, ecx
    shl  r9d, 9
    mov  byte [rdi + 14], 6
    cmp  r10b, 0x03
    jne  .ns
    mov  r9d, 18
    mov  byte [rdi + 19], 18
.ns:cmp  r10b, 0x00
    jne  .nt
    xor  r9d, r9d
.nt:mov  [rdi + 8], r9d
    mov  byte [rdi + 12], 0x80           ; data in
    cmp  r10b, 0x2A
    jne  .di
    mov  byte [rdi + 12], 0
.di:mov  byte [rdi + 14], 10
    cmp  r10b, 0x28
    je   .rw
    cmp  r10b, 0x2A
    je   .rw
    mov  byte [rdi + 14], 6
    mov  [rdi + 15], r10b
    jmp  .snd
.rw:mov  [rdi + 15], r10b
    mov  eax, ebx
    bswap eax
    mov  [rdi + 17], eax
    mov  [rdi + 22], ch                  ; sectors, big-endian
    mov  [rdi + 23], cl
.snd:
    mov  al, [rel eh_bout]
    mov  edx, EH_CBW
    mov  ecx, 31
    call eh_bulk
    test eax, eax
    jnz  .x
    test r9d, r9d
    jz   .cs
    mov  al, [rel eh_bin]
    cmp  r10b, 0x2A
    jne  .dt
    mov  al, [rel eh_bout]
.dt:mov  edx, EH_DATA
    mov  ecx, r9d
    call eh_bulk
    test eax, eax
    jnz  .x
.cs:mov  al, [rel eh_bin]
    mov  edx, EH_CSW
    mov  ecx, 13
    call eh_bulk
    test eax, eax
    jnz  .x
    xor  eax, eax
    cmp  dword [EH_CSW], 0x53425355      ; USBS
    jne  .bad
    movzx eax, byte [EH_CSW + 12]        ; 0 good
    jmp  .x
.bad:
    mov  eax, 1
.x: pop  r10
    pop  r9
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; eh_disk: the storage call (st_io) for the stick on EHCI. al = 0x42 read /
; 0x43 write, rbx = LBA, ecx = sectors (≤ EH_SMAX), rdi = memory
eh_disk:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r12
    push r13
    mov  r12d, ecx
    mov  r13b, al
    cmp  al, 0x43
    jne  .go
    push rdi
    mov  rsi, rdi
    mov  edi, EH_DATA
    shl  ecx, 7
    rep  movsd
    pop  rdi
.go:mov  edx, 3
.t: push rdx
    mov  dl, 0x28
    cmp  r13b, 0x43
    jne  .op
    mov  dl, 0x2A
.op:mov  ecx, r12d
    call eh_scsi
    pop  rdx
    test eax, eax
    jz   .ok
    push rdx
    mov  dl, 0x03
    push rbx
    xor  ebx, ebx
    xor  ecx, ecx
    call eh_scsi
    pop  rbx
    pop  rdx
    dec  edx
    jnz  .t
    mov  eax, 1
    jmp  .x
.ok:cmp  r13b, 0x43
    je   .x
    mov  esi, EH_DATA
    mov  ecx, r12d
    shl  ecx, 7
    rep  movsd
    xor  eax, eax
.x: pop  r13
    pop  r12
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

eh_m_ctl:   db "[usb] EHCI taken from the firmware: device ",0
eh_m_bad:   db "[usb] that EHCI did not come out of reset",10,0
eh_m_sdisk: db "[usb] the boot disk (USB storage, high speed): its sectors served by this OS from now on; the schedule runs only while a transfer does",10,0
eh_m_other: db "[usb] high speed: USB storage, not the boot disk (left alone)",10,0
eh_m_nost:  db "[usb] high speed: a device that is no USB storage (left alone)",10,0
eh_m_fail:  db "[usb] high speed: a device that did not answer its address; descriptors ",0
eh_m_qh:    db ", queue head ",0
eh_m_psc:   db ", port ",0
eh_m_sts:   db "; status, command, list, caps ",0
eh_m_al:    db "[usb] the boot disk is already served by this OS",10,0
eh_m_nombr: db "[usb] the boot disk's first sector could not be read: EHCI left to the firmware",10,0

HIRES eh_mbr, 512
HIRES eh_mmio, 8
HIRES eh_smmio, 8
HIRES eh_sop, 8
HIRES eh_sbdf, 4
HIRES eh_op, 8
HIRES eh_psc, 8
HIRES eh_hsseen, 1
HIRES eh_bdf, 4
HIRES eh_ports, 4
HIRES eh_tag, 4
HIRES eh_mps0, 4
HIRES eh_sdisk, 1
HIRES eh_addr, 1
HIRES eh_cfgv, 1
HIRES eh_bin, 1
HIRES eh_bout, 1
HIRES eh_tin, 1
HIRES eh_tout, 1
