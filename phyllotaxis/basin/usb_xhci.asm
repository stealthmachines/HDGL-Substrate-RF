; ════════════════════════════════════════════════════════════════════════════
; usb_xhci.asm — the machine's USB keyboards and mice, as senses of the
; lattice (bare metal only)
;
; The H81's BIOS carries a USB keyboard into a face through its legacy 8042
; emulation, but not a USB mouse. So this OS reads them itself: the xHCI
; host controller, every register touch through the hardware gate
; (hw_gate.asm: one transform on Omega), polled (no interrupts), boot
; protocol HID (the simple fixed reports every keyboard and mouse speak).
;
;   usb            take the controller from the firmware, route the
;                  chipset's ports to it (Intel PCH: XUSB2PR / USB3_PSSEN),
;                  reset each connected root port, address the device, find
;                  its boot keyboard or boot mouse interface, start its
;                  interrupt endpoint; list what it found
;   usb watch [s]  print reports for s seconds (default 5)
;
; While a face runs (moire templeos), reports go to the face's own 8042
; node: mouse → 3-byte PS/2 packets (IRQ 12), keyboard → set-1 scancodes
; (IRQ 1). Scroll Lock hands them back, as with the firmware's path.
; Taking the controller ends the firmware's emulation until the next boot;
; the USB keyboard then reaches the console through this file too.
;
; Not here yet: hubs (devices behind a hub are skipped), EHCI-only
; machines, hot-plug after `usb` (run `usb` again).
; ════════════════════════════════════════════════════════════════════════════

XH_BASE     equ 0x36000000               ; 2 MB of RAM for the controller
XH_DCBAA    equ XH_BASE                  ; device context base addresses
XH_CMD      equ XH_BASE + 0x1000         ; command ring, 256 TRBs
XH_EVT      equ XH_BASE + 0x2000         ; event ring, 256 TRBs
XH_ERST     equ XH_BASE + 0x3000
XH_SPA      equ XH_BASE + 0x4000         ; scratchpad array
XH_IN       equ XH_BASE + 0x5000         ; input context
XH_OUT      equ XH_BASE + 0x8000         ; output contexts, 4 KB per device
XH_EP0      equ XH_BASE + 0x10000        ; control rings, 4 KB per device
XH_INT      equ XH_BASE + 0x18000        ; interrupt rings, 4 KB per device
XH_BUF      equ XH_BASE + 0x20000        ; report buffers, 64 B per device
XH_DESC     equ XH_BASE + 0x21000        ; descriptor buffer
XH_SOUT     equ XH_BASE + 0x40000        ; the stick: bulk OUT ring
XH_SIN      equ XH_BASE + 0x41000        ;            bulk IN ring
XH_SCBW     equ XH_BASE + 0x42000        ;            command block (31 B)
XH_SCSW     equ XH_BASE + 0x42100        ;            status (13 B)
XH_SSENSE   equ XH_BASE + 0x42200        ;            sense data (18 B)
XH_SDATA    equ XH_BASE + 0x50000        ;            sectors, 32 KB (64 KB aligned)
XH_SMAX     equ 64                       ; sectors per transfer
XH_SPP      equ XH_BASE + 0x100000       ; scratchpad pages
XH_MAXDEV   equ 8
XH_DEVSZ    equ 32                       ; per device: +0 slot, +1 kind (1 kbd 2 mouse),
                                         ; +2 dci, +3 cycle, +4 enq, +8 mps, +16 prev report,
                                         ; +30 root port (from 0), +31 index

section .text

; ── small helpers ───────────────────────────────────────────────────────────
xh_hex8:                                 ; al → two hex digits
    push rax
    shr  al, 4
    call .d
    pop  rax
    push rax
    and  al, 15
    call .d
    pop  rax
    ret
.d: and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .p
    add  al, 7
.p: jmp  sub_putc

xh_wait_short:                           ; a few µs of register reads
    push rcx
    mov  ecx, 2000
.l: HWLD 32, eax, [rbx]
    loop .l
    pop  rcx
    ret

xh_delay_ms:                             ; ecx = ms, by the machine's timer
    push rcx                             ; (PIT channel 0 counts down at
    push rdx                             ;  1.193 MHz; elapsed = how far it fell)
    push rax
    push r8
    imul ecx, ecx, 1193
    call .rd
    mov  r8d, eax
.l: call .rd
    mov  edx, r8d
    sub  edx, eax
    and  edx, 0xFFFF                     ; through its wrap
    mov  r8d, eax
    sub  ecx, edx
    ja   .l
    pop  r8
    pop  rax
    pop  rdx
    pop  rcx
    ret
.rd:mov  al, 0                           ; latch channel 0
    HWOUT 0x43, al
    HWIN al, 0x40
    mov  ah, al
    HWIN al, 0x40
    xchg al, ah
    movzx eax, ax
    ret

; ── find the controller, take it, start it ──────────────────────────────────
; xh_init: eax = 1 when the controller runs
xh_init:
    push rbx
    push r12
    push r13
    push r14
    cmp  byte [rel xh_up], 0
    jne  .yes
    mov  eax, 0x0C0330
    mov  ecx, 8
    xor  edx, edx
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    jne  .found
    lea  rsi, [rel xh_m_none]
    call sub_puts
    xor  eax, eax
    jmp  .x
.found:
    mov  [rel xh_bdf], ebx
    mov  eax, ebx
    call au_enable                       ; memory space + bus master
    mov  eax, ebx                        ; BAR0 (64-bit)
    mov  ecx, 0x10
    call pci_rd32
    mov  r12d, eax
    and  r12d, ~0xF
    xor  edx, edx
    and  eax, 6
    cmp  eax, 4
    jne  .b32
    mov  eax, ebx
    mov  ecx, 0x14
    call pci_rd32
    mov  edx, eax
.b32:
    shl  rdx, 32
    or   r12, rdx
    mov  [rel xh_mmio], r12
    mov  rax, r12
    call au_map_mmio
    ; Intel PCH: route the shared USB 2 ports and the USB 3 ports to xHCI
    mov  eax, ebx
    xor  ecx, ecx
    call pci_rd32
    cmp  ax, 0x8086
    jne  .noroute
    mov  eax, ebx
    mov  ecx, 0xDC                       ; USB3PRM: which may switch
    call pci_rd32
    mov  esi, eax
    mov  eax, ebx
    mov  ecx, 0xD8                       ; USB3_PSSEN
    call pci_wr32
    mov  eax, ebx
    mov  ecx, 0xD4                       ; XUSB2PRM
    call pci_rd32
    mov  esi, eax
    mov  eax, ebx
    mov  ecx, 0xD0                       ; XUSB2PR
    call pci_wr32
.noroute:
    ; zero our 2 MB
    mov  rdi, XH_BASE
    mov  ecx, 0x200000 / 8
    xor  eax, eax
    rep  stosq
    mov  rbx, r12
    HWLDZX 8, eax, [rbx]                 ; CAPLENGTH
    lea  r13, [rbx + rax]                ; operational registers
    mov  [rel xh_op], r13
    HWLD 32, eax, [rbx + 0x18]           ; RTSOFF
    and  eax, ~0x1F
    lea  rax, [rbx + rax]
    mov  [rel xh_rt], rax
    HWLD 32, eax, [rbx + 0x14]           ; DBOFF
    and  eax, ~3
    lea  rax, [rbx + rax]
    mov  [rel xh_db], rax
    HWLD 32, eax, [rbx + 0x04]           ; HCSPARAMS1
    mov  ecx, eax
    and  ecx, 0xFF
    cmp  ecx, XH_MAXDEV * 4
    jbe  .ms
    mov  ecx, XH_MAXDEV * 4
.ms:mov  [rel xh_slots], ecx
    shr  eax, 24
    mov  [rel xh_ports], eax
    HWLD 32, eax, [rbx + 0x10]           ; HCCPARAMS1
    mov  r14d, eax
    mov  dword [rel xh_ctx], 32
    test eax, 4                          ; CSZ: 64-byte contexts
    jz   .c32
    mov  dword [rel xh_ctx], 64
.c32:
    ; legacy hand-off: the firmware lets go of the controller
    shr  r14d, 16
    shl  r14d, 2
    jz   .nolegacy
.cap:
    lea  rdi, [rbx + r14]
    HWLDZX 8, eax, [rdi]
    cmp  al, 1                           ; USB Legacy Support
    jne  .capn
    HWRMW or, 8, [rdi + 3], 1            ; HC OS Owned
    mov  ecx, 1000
.own:
    HWTEST 8, [rdi + 2], 1               ; HC BIOS Owned
    jz   .owned
    push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    loop .own
.owned:
    HWLD 32, eax, [rdi + 4]              ; SMIs off, their status cleared
    and  eax, 0xE0000000
    HWST 32, [rdi + 4], eax
    jmp  .nolegacy
.capn:
    HWLDZX 8, eax, [rdi + 1]             ; next capability (dwords)
    test eax, eax
    jz   .nolegacy
    shl  eax, 2
    add  r14d, eax
    jmp  .cap
.nolegacy:
    ; stop, reset
    HWRMW and, 32, [r13], ~1
    mov  ecx, 200
.h: HWTEST 32, [r13 + 4], 1              ; HCHalted
    jnz  .hd
    push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    loop .h
.hd:
    HWST 32, [r13], 2                    ; HCRESET
    mov  ecx, 1000
.r: push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    HWTEST 32, [r13], 2
    jnz  .rn
    HWTEST 32, [r13 + 4], 0x800          ; Controller Not Ready
    jz   .rd
.rn:loop .r
    lea  rsi, [rel xh_m_rst]
    call sub_puts
    xor  eax, eax
    jmp  .x
.rd:
    mov  eax, [rel xh_slots]
    HWST 32, [r13 + 0x38], eax           ; CONFIG: slots enabled
    ; scratchpad buffers the controller asks for
    HWLD 32, eax, [rbx + 0x08]           ; HCSPARAMS2
    mov  ecx, eax
    shr  ecx, 27                         ; lo 5 bits
    shr  eax, 21
    and  eax, 0x1F
    shl  eax, 5
    or   ecx, eax
    cmp  ecx, 256
    jbe  .spn
    mov  ecx, 256
.spn:
    mov  [rel xh_nsp], ecx
    test ecx, ecx
    jz   .nosp
    xor  edx, edx
.sp:mov  eax, edx
    shl  eax, 12
    add  eax, XH_SPP
    mov  [XH_SPA + rdx*8], rax
    inc  edx
    cmp  edx, ecx
    jb   .sp
    mov  qword [XH_DCBAA], XH_SPA
.nosp:
    mov  eax, XH_DCBAA
    HWST 32, [r13 + 0x30], eax           ; DCBAAP
    HWST 32, [r13 + 0x34], 0
    ; command ring: link back to the start at the end
    mov  qword [XH_CMD + 255*16], XH_CMD
    mov  dword [XH_CMD + 255*16 + 12], (6 << 10) | 2   ; link, toggle cycle (cycle set at use)
    mov  dword [rel xh_cmd_i], 0
    mov  byte [rel xh_cmd_c], 1
    mov  eax, XH_CMD | 1
    HWST 32, [r13 + 0x18], eax           ; CRCR
    HWST 32, [r13 + 0x1C], 0
    ; event ring: one segment of 256
    mov  qword [XH_ERST], XH_EVT
    mov  dword [XH_ERST + 8], 256
    mov  dword [rel xh_evt_i], 0
    mov  byte [rel xh_evt_c], 1
    mov  rdi, [rel xh_rt]
    HWST 32, [rdi + 0x28], 1             ; ERSTSZ
    mov  eax, XH_EVT
    HWST 32, [rdi + 0x38], eax           ; ERDP
    HWST 32, [rdi + 0x3C], 0
    mov  eax, XH_ERST
    HWST 32, [rdi + 0x30], eax           ; ERSTBA (last)
    HWST 32, [rdi + 0x34], 0
    HWST 32, [r13], 1                    ; run
    mov  ecx, 100
.g: push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    HWTEST 32, [r13 + 4], 1
    jz   .run
    loop .g
.run:
    mov  byte [rel xh_up], 1
    lea  rsi, [rel xh_m_up]
    call sub_puts
    mov  eax, [rel xh_ports]
    call sub_putdec
    lea  rsi, [rel xh_m_up2]
    call sub_puts
    mov  eax, [rel xh_ctx]
    call sub_putdec
    lea  rsi, [rel xh_m_up3]
    call sub_puts
    mov  eax, [rel xh_nsp]
    call sub_putdec
    mov  al, 10
    call sub_putc
.yes:
    mov  eax, 1
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── rings ───────────────────────────────────────────────────────────────────
; xh_cmd_put: rax = parameter, edx = status, ecx = control (no cycle) → queued,
; doorbell 0 rung
xh_cmd_put:
    push rdi
    push rbx
    mov  edi, [rel xh_cmd_i]
    shl  edi, 4
    add  edi, XH_CMD
    mov  [rdi], rax
    mov  [rdi + 8], edx
    movzx ebx, byte [rel xh_cmd_c]
    or   ecx, ebx
    mov  [rdi + 12], ecx
    inc  dword [rel xh_cmd_i]
    cmp  dword [rel xh_cmd_i], 255
    jb   .d
    mov  ebx, [XH_CMD + 255*16 + 12]     ; the link takes the cycle, then flips it
    and  ebx, ~1
    movzx eax, byte [rel xh_cmd_c]
    or   ebx, eax
    mov  [XH_CMD + 255*16 + 12], ebx
    xor  byte [rel xh_cmd_c], 1
    mov  dword [rel xh_cmd_i], 0
.d: mfence
    mov  rbx, [rel xh_db]
    HWST 32, [rbx], 0
    pop  rbx
    pop  rdi
    ret

; xh_ring_put: rdi = ring base, rsi = device record (+3 cycle, +4 enq)
; rax = parameter, edx = status, ecx = control (no cycle)
xh_ring_put:
    push rbx
    push r8
    mov  r8d, [rsi + 4]
    shl  r8d, 4
    add  r8, rdi
    mov  [r8], rax
    mov  [r8 + 8], edx
    movzx ebx, byte [rsi + 3]
    or   ecx, ebx
    mov  [r8 + 12], ecx
    inc  dword [rsi + 4]
    cmp  dword [rsi + 4], 255
    jb   .d
    mov  [rdi + 255*16], rdi             ; link to the start, toggle cycle
    mov  dword [rdi + 255*16 + 8], 0
    movzx ebx, byte [rsi + 3]
    or   ebx, (6 << 10) | 2
    mov  [rdi + 255*16 + 12], ebx
    xor  byte [rsi + 3], 1
    mov  dword [rsi + 4], 0
.d: mfence
    pop  r8
    pop  rbx
    ret

; xh_poll: one event off the ring, if there is one. Transfer events of the
; running interrupt endpoints are handled here (a report); anything else is
; copied to xh_ev and xh_evt = its type. eax = 1 if an event was taken.
xh_poll:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  edi, [rel xh_evt_i]
    shl  edi, 4
    add  edi, XH_EVT
    mov  eax, [rdi + 12]
    and  eax, 1
    cmp  al, [rel xh_evt_c]
    jne  .none
    mov  rax, [rdi]
    mov  [rel xh_ev], rax
    mov  rax, [rdi + 8]
    mov  [rel xh_ev + 8], rax
    inc  dword [rel xh_evt_i]
    cmp  dword [rel xh_evt_i], 256
    jb   .dq
    mov  dword [rel xh_evt_i], 0
    xor  byte [rel xh_evt_c], 1
.dq:
    mov  eax, [rel xh_evt_i]             ; tell the controller (EHB cleared)
    shl  eax, 4
    add  eax, XH_EVT
    or   eax, 8
    mov  rbx, [rel xh_rt]
    HWST 32, [rbx + 0x38], eax
    HWST 32, [rbx + 0x3C], 0
    mov  eax, [rel xh_ev + 12]
    shr  eax, 10
    and  eax, 63
    cmp  eax, 32                         ; transfer event
    jne  .keep
    mov  ecx, [rel xh_ev + 12]
    shr  ecx, 24                         ; slot
    mov  edx, [rel xh_ev + 12]
    shr  edx, 16
    and  edx, 31                         ; dci
    cmp  edx, 1
    je   .keep                           ; control endpoint: enumeration's
    call cd_event                        ; the network device's bulk pipes
    jc   .done1
    xor  ebx, ebx
.fd:cmp  ebx, [rel xh_ndev]
    jae  .done0
    mov  esi, ebx
    shl  esi, 5
    lea  rax, [rel xh_dev]
    add  rsi, rax
    cmp  [rsi], cl
    jne  .fn
    cmp  [rsi + 2], dl
    jne  .fn
    mov  eax, [rel xh_ev + 8]
    shr  eax, 24
    cmp  eax, 1                          ; success
    je   .rep
    cmp  eax, 13                         ; short packet
    jne  .rq
.rep:
    call xh_report                       ; rsi = device, ebx = index
.rq:
    call xh_int_queue                    ; next report
    jmp  .done1
.fn:inc  ebx
    jmp  .fd
.done0:
    mov  eax, 32                         ; a transfer no interrupt endpoint
.keep:                                   ;   owns (the stick's bulk pipes)
    mov  [rel xh_evt], eax
.done1:
    mov  eax, 1
    jmp  .x
.none:
    inc  byte [rel xh_erdp_n]            ; now and then, while idle: the event
    test byte [rel xh_erdp_n], 15        ;   pointer put back where this OS
    jnz  .z                              ;   reads (a firmware's own USB code,
    mov  eax, [rel xh_evt_i]             ;   run during a BIOS call, writes its
    shl  eax, 4                          ;   own there; the controller would
    add  eax, XH_EVT                     ;   think the ring full and drop
    or   eax, 8                          ;   every event after)
    mov  rbx, [rel xh_rt]
    HWST 32, [rbx + 0x38], eax
    HWST 32, [rbx + 0x3C], 0
.z: xor  eax, eax
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; xh_wait: ecx = event type → eax = 1 when one came (copy in xh_ev)
xh_wait:
    push rbx
    push rdx
    mov  edx, ecx
    mov  dword [rel xh_evt], 0
    mov  rbx, [rel xh_op]
    mov  ecx, 300000
.l: call xh_poll
    cmp  [rel xh_evt], edx
    je   .y
    HWLD 32, eax, [rbx + 4]              ; pace by a register read
    loop .l
    xor  eax, eax
    jmp  .x
.y: mov  eax, 1
.x: pop  rdx
    pop  rbx
    ret

; xh_cmd: rax, edx, ecx as xh_cmd_put → eax = completion code, r8d = slot
xh_cmd:
    call xh_cmd_put
    mov  ecx, 33
    call xh_wait
    test eax, eax
    jz   .t
    mov  r8d, [rel xh_ev + 12]
    shr  r8d, 24
    mov  eax, [rel xh_ev + 8]
    shr  eax, 24
    ret
.t: mov  eax, -1
    ret

; xh_ctl: control transfer on EP0. rsi = device record, rax = setup packet
; (8 bytes), data to/from XH_DESC → eax = completion code
xh_ctl:
    push rbx
    push rdi
    push r9
    mov  r9, rax
    movzx edi, byte [rsi + 31]           ; device index → its control ring
    shl  edi, 12
    add  edi, XH_EP0
    mov  rbx, r9
    shr  rbx, 48                         ; wLength
    xor  ecx, ecx                        ; TRT
    test rbx, rbx
    jz   .s
    mov  ecx, 3 << 16                    ; IN data
    test r9b, 0x80
    jnz  .s
    mov  ecx, 2 << 16
.s: or   ecx, (2 << 10) | (1 << 6)       ; setup, immediate data
    mov  rax, r9
    mov  edx, 8
    push rsi
    lea  rsi, [rsi + 24]                 ; control ring state at +24/+28
    sub  rsi, 0                          ; (control ring enqueue at +24)
    pop  rsi
    call xh_ep0_put
    test rbx, rbx
    jz   .st
    mov  rax, XH_DESC
    mov  edx, ebx
    mov  ecx, 3 << 10                    ; data
    test r9b, 0x80
    jz   .dout
    or   ecx, 1 << 16                    ; IN
.dout:
    call xh_ep0_put
.st:
    mov  ecx, (4 << 10) | (1 << 5)       ; status, IOC
    test rbx, rbx
    jz   .sin
    test r9b, 0x80
    jnz  .sout
.sin:
    or   ecx, 1 << 16                    ; status IN when no data or data OUT
.sout:
    xor  eax, eax
    xor  edx, edx
    call xh_ep0_put
    movzx eax, byte [rsi]                ; doorbell[slot] = 1 (EP0)
    mov  rdi, [rel xh_db]
    lea  rdi, [rdi + rax*4]
    HWST 32, [rdi], 1
    mov  ecx, 32
    call xh_wait
    test eax, eax
    jz   .t
    mov  eax, [rel xh_ev + 8]
    shr  eax, 24
    jmp  .x
.t: mov  eax, -1
.x: pop  r9
    pop  rdi
    pop  rbx
    ret

; xh_ep0_put: as xh_ring_put on the device's control ring (enqueue +24)
xh_ep0_put:
    push rdi
    push r8
    push rbx
    movzx edi, byte [rsi + 31]
    shl  edi, 12
    add  edi, XH_EP0
    mov  r8d, [rsi + 24]
    shl  r8d, 4
    add  r8, rdi
    mov  [r8], rax
    mov  [r8 + 8], edx
    or   ecx, 1                          ; one pass only: cycle 1, no wrap
    mov  [r8 + 12], ecx
    inc  dword [rsi + 24]
    mfence
    pop  rbx
    pop  r8
    pop  rdi
    ret

; xh_int_queue: rsi = device record → one Normal TRB for its next report
xh_int_queue:
    push rax
    push rcx
    push rdx
    push rdi
    movzx edi, byte [rsi + 31]
    shl  edi, 12
    add  edi, XH_INT
    movzx eax, byte [rsi + 31]
    shl  eax, 6
    add  eax, XH_BUF
    mov  edx, [rsi + 8]                  ; max packet
    mov  ecx, (1 << 10) | (1 << 5) | (1 << 2)   ; normal, IOC, ISP
    call xh_ring_put
    movzx eax, byte [rsi]
    mov  rdi, [rel xh_db]
    lea  rdi, [rdi + rax*4]
    movzx eax, byte [rsi + 2]
    HWST 32, [rdi], eax
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; ── a device on a root port ─────────────────────────────────────────────────
; xh_port: ecx = port (0-based) → a device record when it is a boot
; keyboard or mouse
xh_port:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  r12d, ecx
    mov  rbx, [rel xh_op]
    mov  eax, r12d
    shl  eax, 4
    lea  r13, [rbx + 0x400 + rax]        ; PORTSC
    HWLD 32, eax, [r13]
    test eax, 1                          ; connected
    jz   .no
    test eax, 2                          ; enabled already (USB 3)
    jnz  .en
    and  eax, 0x0E00C3E0                 ; keep the read-write bits, clear changes
    or   eax, 1 << 4                     ; port reset
    HWST 32, [r13], eax
    mov  ecx, 200
.pr:push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    HWTEST 32, [r13], 1 << 21            ; reset change
    jnz  .prd
    loop .pr
.prd:
    HWLD 32, eax, [r13]
    and  eax, 0x0E00C3E0
    or   eax, 0x00FE0000                 ; clear the change bits
    HWST 32, [r13], eax
    mov  ecx, 20
    call xh_delay_ms
    HWLD 32, eax, [r13]
    test eax, 2
    jz   .no
.en:
    shr  eax, 10
    and  eax, 15
    mov  r14d, eax                       ; speed
    mov  ecx, [rel xh_ndev]
    cmp  ecx, XH_MAXDEV
    jae  .no
    mov  esi, ecx
    shl  esi, 5
    lea  rax, [rel xh_dev]
    add  rsi, rax
    mov  rdi, rsi
    push rcx
    mov  ecx, 4
    xor  eax, eax
    rep  stosq
    pop  rcx
    mov  [rsi + 31], cl                  ; index
    mov  [rsi + 30], r12b                ; its root port (`wifi` leaves these alone)
    mov  byte [rsi + 3], 1               ; interrupt ring cycle
    ; enable slot
    xor  eax, eax
    xor  edx, edx
    mov  ecx, 9 << 10
    call xh_cmd
    cmp  eax, 1
    jne  .no
    mov  [rsi], r8b
    mov  r15d, r8d
    ; output context for the slot
    movzx eax, byte [rsi + 31]
    shl  eax, 12
    add  eax, XH_OUT
    mov  rdi, rax
    push rcx
    mov  ecx, 512
    xor  eax, eax
    push rdi
    rep  stosq
    pop  rdi
    pop  rcx
    mov  [XH_DCBAA + r15*8], rdi
    ; input context: slot + EP0
    call xh_in_clear
    mov  dword [XH_IN + 4], 3            ; add slot, EP0
    mov  ebx, [rel xh_ctx]
    lea  rdi, [XH_IN + rbx]              ; slot context
    mov  eax, r14d
    shl  eax, 20
    or   eax, 1 << 27                    ; one context entry
    mov  [rdi], eax
    lea  eax, [r12 + 1]
    shl  eax, 16
    mov  [rdi + 4], eax                  ; root hub port
    lea  rdi, [rdi + rbx]                ; EP0 context
    mov  eax, 8                          ; max packet by speed
    cmp  r14d, 3
    jne  .m1
    mov  eax, 64
.m1:cmp  r14d, 4
    jb   .m2
    mov  eax, 512
.m2:shl  eax, 16
    or   eax, (4 << 3) | (3 << 1)        ; control, 3 errors
    mov  [rdi + 4], eax
    movzx eax, byte [rsi + 31]
    shl  eax, 12
    add  eax, XH_EP0
    or   eax, 1                          ; cycle
    mov  [rdi + 8], eax
    mov  dword [rdi + 12], 0
    mov  dword [rdi + 16], 8
    mov  dword [rsi + 24], 0
    movzx eax, byte [rsi + 31]           ; fresh control ring
    shl  eax, 12
    add  eax, XH_EP0
    mov  rdi, rax
    push rcx
    mov  ecx, 512
    xor  eax, eax
    rep  stosq
    pop  rcx
    mov  rax, XH_IN
    xor  edx, edx
    mov  ecx, (11 << 10)                 ; address device
    shl  r15d, 24
    or   ecx, r15d
    shr  r15d, 24
    call xh_cmd
    cmp  eax, 1
    jne  .fail
    ; device descriptor (18)
    mov  rax, 0x0012000001000680
    call xh_ctl
    cmp  eax, 1
    je   .dd
    cmp  eax, 13
    jne  .fail
.dd:
    mov  al, [XH_DESC + 17]              ; its configurations (CDC: any one)
    mov  [rel cd_ncfg], al
    ; configuration descriptor (first 255 bytes)
    mov  rax, 0x00FF000002000680
    call xh_ctl
    cmp  eax, 1
    je   .cd
    cmp  eax, 13
    jne  .fail
.cd:
    call xh_parse                        ; → [rsi+1] kind, epaddr/mps/interval
    cmp  byte [rsi + 1], 0
    je   .other
    cmp  byte [rsi + 1], 3
    jne  .hidcfg
    call xh_stor                         ; a USB disk: is it the boot disk?
    jmp  .no
.hidcfg:
    ; set configuration
    movzx eax, byte [rel xh_cfgv]
    shl  rax, 16
    or   rax, 0x0900
    call xh_ctl
    cmp  eax, 1
    jne  .fail
    ; boot protocol on the interface, idle 0
    movzx eax, byte [rel xh_ifn]
    shl  rax, 32
    or   rax, 0x0B21
    call xh_ctl
    movzx eax, byte [rel xh_ifn]
    shl  rax, 32
    or   rax, 0x0A21
    call xh_ctl
    ; configure the interrupt IN endpoint
    movzx eax, byte [rel xh_epa]
    and  eax, 15
    lea  eax, [rax*2 + 1]
    mov  [rsi + 2], al                   ; dci
    mov  ebx, eax
    call xh_in_clear
    mov  eax, 1
    mov  ecx, ebx
    shl  eax, cl
    or   eax, 1
    mov  [XH_IN + 4], eax                ; add slot + the endpoint
    mov  ecx, [rel xh_ctx]
    lea  rdi, [XH_IN + rcx]              ; slot context: entries = dci
    movzx eax, byte [rsi + 31]
    shl  eax, 12
    add  eax, XH_OUT
    mov  edx, [rax]                      ; the controller's slot context
    and  edx, 0x07FFFFFF
    mov  eax, ebx
    shl  eax, 27
    or   eax, edx
    mov  [rdi], eax
    movzx eax, byte [rsi + 31]
    shl  eax, 12
    add  eax, XH_OUT
    mov  edx, [rax + 4]
    mov  [rdi + 4], edx
    mov  edx, [rax + 8]
    mov  [rdi + 8], edx
    mov  eax, ebx                        ; endpoint context (dci) at (dci+1)·ctx
    inc  eax
    imul eax, ecx
    lea  rdi, [XH_IN + rax]
    movzx eax, byte [rel xh_ival]        ; interval: frames → 2^n · 125 µs
    cmp  r14d, 3
    jae  .ihs
    xor  edx, edx                        ; LS/FS: n = log2(frames) + 3
.lg:cmp  eax, 1
    jbe  .lgd
    shr  eax, 1
    inc  edx
    jmp  .lg
.lgd:
    lea  eax, [rdx + 3]
    jmp  .iv
.ihs:
    dec  eax                             ; HS/SS: bInterval - 1
.iv:
    shl  eax, 16
    mov  [rdi], eax
    mov  eax, [rel xh_mps]
    mov  [rsi + 8], eax
    shl  eax, 16
    or   eax, (7 << 3) | (3 << 1)        ; interrupt IN, 3 errors
    mov  [rdi + 4], eax
    movzx eax, byte [rsi + 31]
    shl  eax, 12
    add  eax, XH_INT
    push rdi
    mov  rdi, rax
    push rcx
    mov  ecx, 512
    push rax
    xor  eax, eax
    rep  stosq
    pop  rax
    pop  rcx
    pop  rdi
    or   eax, 1
    mov  [rdi + 8], eax
    mov  dword [rdi + 12], 0
    mov  eax, [rel xh_mps]
    mov  edx, eax
    shl  edx, 16
    or   eax, edx
    mov  [rdi + 16], eax                 ; average TRB length, max ESIT payload
    mov  dword [rsi + 4], 0
    mov  byte [rsi + 3], 1
    mov  rax, XH_IN
    xor  edx, edx
    mov  ecx, 12 << 10                   ; configure endpoint
    movzx r8d, byte [rsi]
    shl  r8d, 24
    or   ecx, r8d
    call xh_cmd
    cmp  eax, 1
    jne  .fail
    inc  dword [rel xh_ndev]
    call xh_int_queue
    lea  rsi, [rel xh_m_kbd]
    mov  rax, rsi
    jmp  .say
.other:
    call cd_try                          ; a network device by its class?
    test eax, eax
    jnz  .no
    lea  rsi, [rel xh_m_other]
    jmp  .sayp
.fail:
    push rax
    lea  rsi, [rel xh_m_fail]
    call sub_puts
    pop  rax
    call xh_hex8
    lea  rsi, [rel xh_m_nl]
.sayp:
    push rsi
    lea  rsi, [rel xh_m_port]
    call sub_puts
    lea  eax, [r12 + 1]
    call sub_putdec
    pop  rsi
    call sub_puts
    jmp  .no
.say:
    ; "[usb] port N: boot keyboard|mouse"
    push rsi
    lea  rsi, [rel xh_m_port]
    call sub_puts
    lea  eax, [r12 + 1]
    call sub_putdec
    mov  ecx, [rel xh_ndev]
    dec  ecx
    shl  ecx, 5
    lea  rax, [rel xh_dev]
    lea  rsi, [rel xh_m_kbd]
    cmp  byte [rax + rcx + 1], 2
    jne  .sk
    lea  rsi, [rel xh_m_mouse]
.sk:call sub_puts
    pop  rsi
.no:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

xh_in_clear:
    push rdi
    push rcx
    push rax
    mov  rdi, XH_IN
    mov  ecx, 0x3000 / 8
    xor  eax, eax
    rep  stosq
    pop  rax
    pop  rcx
    pop  rdi
    ret

; xh_parse: the configuration at XH_DESC → first boot keyboard/mouse
; interface and its interrupt IN endpoint. [rsi+1] = kind (0 none).
xh_parse:
    push rbx
    push rcx
    push rdx
    mov  byte [rsi + 1], 0
    mov  byte [rel xh_bin], 0
    mov  byte [rel xh_bout], 0
    mov  al, [XH_DESC + 5]
    mov  [rel xh_cfgv], al
    movzx ecx, word [XH_DESC + 2]        ; total length
    cmp  ecx, 255
    jbe  .t
    mov  ecx, 255
.t: xor  ebx, ebx
    xor  edx, edx                        ; dl = kind of the current interface
.l: cmp  ebx, ecx
    jae  .x
    movzx eax, byte [XH_DESC + rbx]
    test eax, eax
    jz   .x
    cmp  byte [XH_DESC + rbx + 1], 4     ; interface
    jne  .ep
    xor  edx, edx
    cmp  byte [XH_DESC + rbx + 5], 8     ; mass storage, SCSI, bulk-only
    jne  .hid
    cmp  byte [XH_DESC + rbx + 6], 6
    jne  .n
    cmp  byte [XH_DESC + rbx + 7], 0x50
    jne  .n
    mov  dl, 3
    jmp  .ifk
.hid:
    cmp  byte [XH_DESC + rbx + 5], 3     ; HID
    jne  .n
    cmp  byte [XH_DESC + rbx + 6], 1     ; boot subclass
    jne  .n
    mov  dl, [XH_DESC + rbx + 7]         ; 1 keyboard, 2 mouse
    cmp  dl, 2
    jbe  .ifk
    xor  edx, edx
.ifk:
    mov  al, [XH_DESC + rbx + 2]
    mov  [rel xh_ifn], al
    jmp  .n
.ep:cmp  byte [XH_DESC + rbx + 1], 5
    jne  .n
    test dl, dl
    jz   .n
    cmp  dl, 3
    je   .bulk
    test byte [XH_DESC + rbx + 2], 0x80  ; IN
    jz   .n
    mov  al, [XH_DESC + rbx + 3]
    and  al, 3
    cmp  al, 3                           ; interrupt
    jne  .n
    mov  al, [XH_DESC + rbx + 2]
    mov  [rel xh_epa], al
    movzx eax, word [XH_DESC + rbx + 4]
    and  eax, 0x7FF
    mov  [rel xh_mps], eax
    mov  al, [XH_DESC + rbx + 6]
    mov  [rel xh_ival], al
    mov  [rsi + 1], dl
    jmp  .x
.n: movzx eax, byte [XH_DESC + rbx]
    add  ebx, eax
    jmp  .l
.bulk:
    mov  al, [XH_DESC + rbx + 3]
    and  al, 3
    cmp  al, 2                           ; bulk
    jne  .n
    movzx eax, word [XH_DESC + rbx + 4]
    and  eax, 0x7FF
    mov  [rel xh_bmps], eax
    mov  al, [XH_DESC + rbx + 2]
    test al, 0x80
    jz   .bo
    mov  [rel xh_bin], al
    jmp  .bb
.bo:mov  [rel xh_bout], al
.bb:cmp  byte [rel xh_bin], 0
    je   .n
    cmp  byte [rel xh_bout], 0
    je   .n
    mov  byte [rsi + 1], 3
    jmp  .x
.x: pop  rdx
    pop  rcx
    pop  rbx
    ret


; ── the stick: USB mass storage, bulk-only, SCSI READ(10)/WRITE(10) ─────────
; The boot disk is served here, by this OS, once the controller is in the
; lattice: no firmware disk call after that. Only the disk whose sector 0
; matches the one the machine booted from is taken; others are left alone.

; xh_stor: rsi = device record (addressed, descriptors read), r12d = port
xh_stor:
    push rbx
    push r12
    cmp  byte [rel xh_sdisk], 0          ; one boot disk
    jne  .oth
    mov  [rel xh_sport], r12d            ; its root port (if it is the one)
    movzx eax, byte [rel xh_cfgv]        ; set configuration
    shl  rax, 16
    or   rax, 0x0900
    call xh_ctl
    cmp  eax, 1
    jne  .fail
    movzx eax, byte [rel xh_bout]        ; dci: OUT = ep·2, IN = ep·2 + 1
    and  eax, 15
    shl  eax, 1
    mov  [rel xh_sdo], al
    movzx ebx, byte [rel xh_bin]
    and  ebx, 15
    lea  ebx, [rbx*2 + 1]
    mov  [rel xh_sdi], bl
    mov  byte [rsi + 2], 0               ; no interrupt endpoint here
    call xh_in_clear
    mov  eax, 1                          ; add slot + both
    movzx ecx, byte [rel xh_sdo]
    bts  eax, ecx
    bts  eax, ebx
    mov  [XH_IN + 4], eax
    movzx ecx, byte [rel xh_sdo]         ; entries = the larger dci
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
    ; rings, fresh
    mov  rdi, XH_SOUT
    mov  ecx, 1024
    xor  eax, eax
    rep  stosq
    lea  rdi, [rel xh_bo]
    mov  dword [rdi + 4], 0
    mov  byte [rdi + 3], 1
    lea  rdi, [rel xh_bi]
    mov  dword [rdi + 4], 0
    mov  byte [rdi + 3], 1
    movzx eax, byte [rel xh_sdo]
    mov  ecx, 2                          ; bulk OUT
    mov  rdx, XH_SOUT
    call xh_bulkctx
    movzx eax, byte [rel xh_sdi]
    mov  ecx, 6                          ; bulk IN
    mov  rdx, XH_SIN
    call xh_bulkctx
    mov  rax, XH_IN
    xor  edx, edx
    mov  ecx, 12 << 10                   ; configure endpoint
    movzx r8d, byte [rsi]
    shl  r8d, 24
    or   ecx, r8d
    call xh_cmd
    cmp  eax, 1
    jne  .fail
    mov  al, [rsi]
    mov  [rel xh_sslot], al
    inc  dword [rel xh_ndev]             ; the record stays (its slot)
    ; ready? (a fresh stick answers "unit attention" first)
    mov  r12d, 20
.tur:
    mov  dl, 0x00
    xor  ebx, ebx
    xor  ecx, ecx
    call xh_scsi
    test eax, eax
    jz   .rdy
    call xh_sense
    mov  ecx, 50
    call xh_delay_ms
    dec  r12d
    jnz  .tur
.rdy:
    ; sector 0 against the one the machine booted from
    xor  ebx, ebx
    mov  ecx, 1
    mov  dl, 0x28
    call xh_scsi
    test eax, eax
    jnz  .nb
    cmp  byte [rel xh_mbrok], 0
    je   .nb
    push rsi
    mov  rsi, XH_SDATA
    lea  rdi, [rel xh_mbr]
    mov  ecx, 512
    repe cmpsb
    pop  rsi
    jne  .nb
    mov  byte [rel xh_sdisk], 1
    push rdx                             ; its size (READ CAPACITY)
    push rcx
    mov  dl, 0x25
    xor  ecx, ecx
    call xh_scsi
    pop  rcx
    pop  rdx
    test eax, eax
    jnz  .nocap
    mov  eax, [XH_SDATA]
    bswap eax
    inc  rax
    mov  [rel xh_scap], rax
.nocap:
    lea  rsi, [rel xh_m_sdisk]
    jmp  .say
.nb:mov  byte [rel xh_sslot], 0
    lea  rsi, [rel xh_m_sother]
    jmp  .say
.oth:
    lea  rsi, [rel xh_m_sother]
    jmp  .say
.fail:
    lea  rsi, [rel xh_m_sfail]
.say:
    push rsi
    lea  rsi, [rel xh_m_port]
    call sub_puts
    pop  rsi
    pop  r12
    push r12
    lea  eax, [r12 + 1]
    call sub_putdec
    call sub_puts
    pop  r12
    pop  rbx
    ret

; xh_bulkctx: eax = dci, ecx = type, rdx = ring → its endpoint context
xh_bulkctx:
    push rdi
    push r8
    inc  eax
    imul eax, [rel xh_ctx]
    lea  rdi, [XH_IN + rax]
    mov  dword [rdi], 0
    mov  eax, [rel xh_bmps]
    shl  eax, 16
    shl  ecx, 3
    or   eax, ecx
    or   eax, 3 << 1                     ; 3 errors
    mov  [rdi + 4], eax
    mov  rax, rdx
    or   eax, 1
    mov  [rdi + 8], eax
    mov  dword [rdi + 12], 0
    mov  dword [rdi + 16], 3072          ; average TRB length
    pop  r8
    pop  rdi
    ret

; xh_bxfer: rdi = ring, rsi = its record, rax = buffer, edx = length,
; r8d = dci → eax = completion code (-1: no answer)
xh_bxfer:
    push rcx
    push rdi
    mov  ecx, (1 << 10) | (1 << 5) | (1 << 2)   ; normal, IOC, ISP
    call xh_ring_put
    movzx eax, byte [rel xh_sslot]
    mov  rdi, [rel xh_db]
    lea  rdi, [rdi + rax*4]
    HWST 32, [rdi], r8d
    mov  ecx, 40
.w: push rcx
    mov  ecx, 32
    call xh_wait
    pop  rcx
    test eax, eax
    jnz  .g
    loop .w
    mov  eax, -1
    jmp  .x
.g: mov  eax, [rel xh_ev + 8]
    shr  eax, 24
.x: pop  rdi
    pop  rcx
    ret

; xh_scsi: dl = opcode (0x00 test unit ready, 0x03 sense, 0x28 read(10),
; 0x2A write(10)), ebx = LBA, ecx = sectors → eax = 0 when the stick says
; good. Data in XH_SDATA (sense in XH_SSENSE).
xh_scsi:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    mov  r10d, edx                       ; opcode
    mov  rdi, XH_SCBW
    xor  eax, eax
    mov  [rdi], rax
    mov  [rdi + 8], rax
    mov  [rdi + 16], rax
    mov  [rdi + 24], rax
    mov  dword [rdi], 0x43425355         ; USBC
    inc  dword [rel xh_tag]
    mov  eax, [rel xh_tag]
    mov  [rdi + 4], eax
    mov  r9d, ecx
    shl  r9d, 9                          ; bytes
    mov  byte [rdi + 14], 6
    cmp  r10b, 0x03
    jne  .ns
    mov  r9d, 18
    mov  byte [rdi + 19], 18             ; allocation length
.ns:cmp  r10b, 0x25                       ; READ CAPACITY (10): 8 bytes in
    jne  .nk
    mov  r9d, 8
.nk:cmp  r10b, 0x00
    jne  .nt
    xor  r9d, r9d
.nt:mov  [rdi + 8], r9d
    mov  byte [rdi + 12], 0x80           ; data in
    cmp  r10b, 0x2A
    jne  .ni
    mov  byte [rdi + 12], 0
.ni:mov  [rdi + 15], r10b
    cmp  r10b, 0x25
    jne  .n10
    mov  byte [rdi + 14], 10
    jmp  .cb
.n10:
    cmp  r10b, 0x28
    jb   .cb
    mov  byte [rdi + 14], 10
    mov  eax, ebx
    bswap eax
    mov  [rdi + 17], eax                 ; LBA, big endian
    mov  eax, ecx
    xchg al, ah
    mov  [rdi + 22], ax                  ; count, big endian
.cb:
    mov  rdi, XH_SOUT                    ; command
    lea  rsi, [rel xh_bo]
    mov  rax, XH_SCBW
    mov  edx, 31
    movzx r8d, byte [rel xh_sdo]
    call xh_bxfer
    cmp  eax, 1
    jne  .bad
    test r9d, r9d                        ; data
    jz   .st
    mov  rax, XH_SDATA
    cmp  r10b, 0x03
    jne  .dd
    mov  rax, XH_SSENSE
.dd:mov  edx, r9d
    cmp  r10b, 0x2A
    je   .dw
    mov  rdi, XH_SIN
    lea  rsi, [rel xh_bi]
    movzx r8d, byte [rel xh_sdi]
    jmp  .dx
.dw:mov  rdi, XH_SOUT
    lea  rsi, [rel xh_bo]
    movzx r8d, byte [rel xh_sdo]
.dx:call xh_bxfer
    cmp  eax, 1
    je   .st
    cmp  eax, 13                         ; short packet
    jne  .bad
.st:mov  dword [XH_SCSW], 0
    mov  rdi, XH_SIN                     ; status
    lea  rsi, [rel xh_bi]
    mov  rax, XH_SCSW
    mov  edx, 13
    movzx r8d, byte [rel xh_sdi]
    call xh_bxfer
    cmp  eax, 1
    je   .cs
    cmp  eax, 13
    jne  .bad
.cs:cmp  dword [XH_SCSW], 0x53425355     ; USBS
    jne  .bad
    movzx eax, byte [XH_SCSW + 12]
    jmp  .x
.bad:
    inc  dword [rel xh_serr]
    mov  eax, -1
.x: pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
xh_sense:
    push rdx
    push rbx
    push rcx
    mov  dl, 0x03
    xor  ebx, ebx
    xor  ecx, ecx
    call xh_scsi
    pop  rcx
    pop  rbx
    pop  rdx
    ret

; xh_disk: the boot disk's sectors. rbx = LBA, ecx = sectors (≤ 64),
; rdi = buffer, al = 0x42 read / 0x43 write → eax = 0 ok
xh_disk:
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
    push rdi                             ; write: the sectors to the bounce
    mov  rsi, rdi
    mov  rdi, XH_SDATA
    shl  ecx, 7
    rep  movsd
    pop  rdi
.go:mov  edx, 3                          ; tries
.t: push rdx
    mov  dl, 0x28
    cmp  r13b, 0x43
    jne  .op
    mov  dl, 0x2A
.op:mov  ecx, r12d
    call xh_scsi
    pop  rdx
    test eax, eax
    jz   .ok
    call xh_sense
    dec  edx
    jnz  .t
    mov  eax, 1
    jmp  .x
.ok:cmp  r13b, 0x43
    je   .x
    mov  rsi, XH_SDATA                   ; read: out of the bounce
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

; ── reports ─────────────────────────────────────────────────────────────────
; xh_report: rsi = device record → its report to the face (or the screen)
xh_report:
    push rax
    push rbx
    push rcx
    push rdx
    push rdi
    movzx edi, byte [rsi + 31]
    shl  edi, 6
    add  edi, XH_BUF
    cmp  byte [rel xh_watch], 0
    je   .nw
    lea  rax, [rel xh_m_rk]              ; "[usb] k|m xx xx xx …"
    cmp  byte [rsi + 1], 2
    jne  .wk
    lea  rax, [rel xh_m_rm]
.wk:push rsi
    mov  rsi, rax
    call sub_puts
    pop  rsi
    xor  ecx, ecx
.wh:mov  al, ' '
    call sub_putc
    mov  al, [rdi + rcx]
    call xh_hex8
    inc  ecx
    cmp  ecx, 8
    jb   .wh
    mov  al, 10
    call sub_putc
.nw:
    cmp  byte [rsi + 1], 2
    je   .mouse
    call xh_keys
    jmp  .x
.mouse:
    call ms_report
.x: pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

; ms_report: rdi = a mouse report, USB's shape (buttons, dx, dy; down is +),
; from any mouse: USB, or PS/2 through ps2_aux. One pointer for all of them.
ms_report:
    push rax
    push rbx
    push rcx
    push rdx
    push rdi
    call xh_pointer                      ; one pointer over both: CF = click used
    jc   .x
    cmp  byte [rel xh_face], 0
    je   .x
    movzx ecx, byte [rel ms_n]           ; whole packets only
    cmp  ecx, 13
    ja   .x
    mov  al, [rdi]                       ; buttons
    and  al, 7
    or   al, 8
    movsx ecx, byte [rdi + 1]            ; dx
    movsx edx, byte [rdi + 2]            ; dy (USB: down is +; PS/2: up is +)
    neg  edx
    cmp  edx, 127
    jle  .dy
    mov  edx, 127
.dy:test ecx, ecx
    jns  .px
    or   al, 0x10
.px:test edx, edx
    jns  .py
    or   al, 0x20
.py:push rsi
    call ms_push
    mov  al, cl
    call ms_push
    mov  al, dl
    call ms_push
    pop  rsi
    or   word [rel tf_irq_pend], 0x1000  ; IRQ 12
.x: pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

; ── PS/2: the keyboard controller's second port, as every PC has it (a mouse,
; a laptop's pad, or a USB mouse the firmware shows as PS/2). Polled, no IRQ:
; the console's key poll hands each of its bytes here (sub_auxsink). The
; device is asked only for the standard stream every PS/2 pointer speaks
; (F6 defaults, F4 on): three bytes, buttons and signs, dx, dy (up is +).
; Every touch goes through the hardware gate (hw_in_al / hw_out_al).
ps2_wi:                                  ; wait until the controller takes a byte
    push rcx
    push rdx
    mov  ecx, 100000
.w: mov  dx, 0x64
    call hw_in_al
    cmp  al, 0xFF
    je   .n
    test al, 2
    jz   .y
    dec  ecx
    jnz  .w
.n: stc
    jmp  .x
.y: clc
.x: pop  rdx
    pop  rcx
    ret
ps2_wo:                                  ; wait for a byte from it → al (CF: none)
    push rcx
    push rdx
    mov  ecx, 200000
.w: mov  dx, 0x64
    call hw_in_al
    cmp  al, 0xFF
    je   .n
    test al, 1
    jnz  .y
    dec  ecx
    jnz  .w
.n: stc
    jmp  .x
.y: mov  dx, 0x60
    call hw_in_al
    clc
.x: pop  rdx
    pop  rcx
    ret
ps2_cmd:                                 ; al → the controller (0x64)
    push rdx
    push rax
    call ps2_wi
    pop  rax
    jc   .x
    mov  dx, 0x64
    call hw_out_al
    clc
.x: pop  rdx
    ret
ps2_dat:                                 ; al → the data port (0x60)
    push rdx
    push rax
    call ps2_wi
    pop  rax
    jc   .x
    mov  dx, 0x60
    call hw_out_al
    clc
.x: pop  rdx
    ret
ps2_aux_cmd:                             ; al → the pointer; CF unless it said FA
    push rcx
    mov  cl, al
    mov  al, 0xD4
    call ps2_cmd
    jc   .x
    mov  al, cl
    call ps2_dat
    jc   .x
    mov  ecx, 4                          ; its answer (a stray byte or two first)
.r: call ps2_wo
    jc   .x
    cmp  al, 0xFA
    je   .ok
    dec  ecx
    jnz  .r
    stc
    jmp  .x
.ok:clc
.x: pop  rcx
    ret

ps2_on:
    push rax
    push rcx
    push rdx
    push rsi
    mov  ecx, 32                         ; what was waiting: dropped
.f: mov  dx, 0x64
    call hw_in_al
    cmp  al, 0xFF
    je   .no                             ; no controller here
    test al, 1
    jz   .f1
    mov  dx, 0x60
    call hw_in_al
    loop .f
.f1:mov  al, 0xA8                        ; the second port on
    call ps2_cmd
    jc   .no
    mov  al, 0x20                        ; its clock on, its IRQ off (polled)
    call ps2_cmd
    jc   .no
    call ps2_wo
    jc   .no
    and  al, ~0x22
    mov  cl, al
    mov  al, 0x60
    call ps2_cmd
    jc   .no
    mov  al, cl
    call ps2_dat
    jc   .no
    mov  al, 0xF6                        ; defaults
    call ps2_aux_cmd
    jc   .no
    mov  al, 0xF4                        ; streaming on
    call ps2_aux_cmd
    jc   .no
    mov  byte [rel ps2_n], 0
    lea  rax, [rel ps2_aux]
    mov  [rel sub_auxsink], rax
    lea  rsi, [rel ps2_m_on]
    call sub_puts
.no:pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; ps2_aux: al = one byte from the pointer. Three make a report.
ps2_aux:
    push rax
    push rcx
    push rdi
    movzx ecx, byte [rel ps2_n]
    test ecx, ecx
    jnz  .k
    test al, 8                           ; a first byte always has bit 3
    jz   .x                              ;   (out of step: wait for one)
.k: lea  rdi, [rel ps2_pk]
    mov  [rdi + rcx], al
    inc  ecx
    mov  [rel ps2_n], cl
    cmp  ecx, 3
    jb   .x
    mov  byte [rel ps2_n], 0
    mov  al, [rdi]
    test al, 0xC0                        ; overflowed: dropped
    jnz  .x
    lea  rdi, [rel ps2_rep]
    and  al, 7
    mov  [rdi], al                       ; buttons: left 1, right 2, middle 4
    movzx eax, byte [rel ps2_pk + 1]     ; dx: 9 bits, its sign in bit 4
    test byte [rel ps2_pk], 0x10
    jz   .xp
    or   eax, 0xFFFFFF00
.xp:call .clamp
    mov  [rdi + 1], al
    movzx eax, byte [rel ps2_pk + 2]     ; dy: sign in bit 5; up is +, USB's
    test byte [rel ps2_pk], 0x20         ;   down is +
    jz   .yp
    or   eax, 0xFFFFFF00
.yp:neg  eax
    call .clamp
    mov  [rdi + 2], al
    call ms_report
.x: pop  rdi
    pop  rcx
    pop  rax
    ret
.clamp:
    cmp  eax, 127
    jle  .c1
    mov  eax, 127
.c1:cmp  eax, -127
    jge  .c2
    mov  eax, -127
.c2:ret

; xh_pointer: rdi = mouse report. One pointer across the machine's screen:
; rows 0..TF_VIEW_ROWS-1 show TempleOS, the rows below are our console. A
; left click switches to the side the pointer is on: in TempleOS, a click
; on the console rows leaves it (as Scroll Lock); on the console, a click on
; TempleOS's rows types `moire templeos live` (back in, keys and mouse
; with it). Clicks on the side already in use go to it as usual.
; CF = 1 when the click was used for switching.
xh_pointer:
    push rax
    push rbx
    push rcx
    push rdx
    movsx eax, byte [rdi + 1]            ; position in 1/8 cells across,
    add  eax, [rel xh_px]                ;   1/16 cells down
    jns  .x0
    xor  eax, eax
.x0:cmp  eax, 80 * 8 - 1
    jle  .x1
    mov  eax, 80 * 8 - 1
.x1:mov  [rel xh_px], eax
    movsx eax, byte [rdi + 2]
    add  eax, [rel xh_py]
    jns  .y0
    xor  eax, eax
.y0:cmp  eax, 25 * 16 - 1
    jle  .y1
    mov  eax, 25 * 16 - 1
.y1:mov  [rel xh_py], eax
    mov  bl, [rdi]                       ; left button: its press only
    and  bl, 1
    mov  bh, [rel xh_lb]
    mov  [rel xh_lb], bl
    mov  eax, [rel xh_py]
    shr  eax, 4                          ; row
    cmp  byte [rel xh_face], 0
    je   .con
    test bl, bl                          ; in TempleOS
    jz   .no
    test bh, bh
    jnz  .no
    cmp  eax, TF_VIEW_ROWS
    jb   .no
    mov  byte [rel tf_stop], 1           ; clicked the console rows: leave
    jmp  .used
.con:
    ; On the console the whole screen is one picture: the face's rows above,
    ; ours below. Left button held and moved: select (the cells swap their
    ; colours); two left clicks: the word. Right click: copy; right click
    ; twice: paste (cb_clicks).
    ; A left click without a drag on the face's rows goes back into the face.
    call xh_undraw
    push rax
    mov  eax, [rel xh_py]
    shr  eax, 4
    imul eax, eax, 80
    mov  ecx, [rel xh_px]
    shr  ecx, 3
    add  eax, ecx                        ; the cell under the pointer
    mov  cl, [rdi]
    and  cl, 2
    mov  ch, [rel xh_rb]
    mov  [rel xh_rb], cl
    test cl, cl
    jz   .lf
    test ch, ch
    jnz  .lf
    pop  rax
    inc  byte [rel cb_rc]                ; counted; the pause after says what
    push rax                             ;   they meant
    push rdx
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rel cb_rt], rax
    pop  rdx
    pop  rax
    jmp  .du
.lf:test bl, bl
    jz   .rl
    test bh, bh
    jnz  .hd
    call sel_clear                       ; press: a new anchor
    mov  byte [rel xh_kb], 0
    mov  [rel xh_sa], eax
    mov  [rel xh_se], eax
    mov  byte [rel xh_drag], 0
    push rax
    push rdx
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  rdx, rax
    sub  rax, [rel cb_lt]
    mov  [rel cb_lt], rdx
    cmp  rax, 1 << 29                    ; the second press soon, same cell:
    pop  rdx                             ;   the word under it
    pop  rax
    jae  .l1
    cmp  eax, [rel cb_lc]
    jne  .l1
    call sel_word
    mov  byte [rel xh_drag], 1
.l1:mov  [rel cb_lc], eax
    pop  rax
    jmp  .du
.hd:cmp  eax, [rel xh_se]                ; held: the selection follows
    je   .hp
    call sel_unhl
    mov  [rel xh_se], eax
    mov  byte [rel xh_drag], 1
    call sel_hl
.hp:pop  rax
    jmp  .du
.rl:pop  rax
    test bh, bh                          ; released
    jz   .dn
    cmp  byte [rel xh_drag], 0
    jne  .du
    cmp  eax, TF_VIEW_ROWS
    jae  .dn
    cmp  byte [rel vx_alive], 0          ; no face kept (running or paused):
    je   .dn                             ;   (castle law: only the user starts a face)
    call xh_draw
    call xh_undraw                       ; clicked the face's rows: go back in
    push rsi
    lea  rsi, [rel xh_golive]
.t: lodsb
    test al, al
    jz   .td
    movzx eax, al
    call xh_sc
    jmp  .t
.td:pop  rsi
    jmp  .used
.dn:call xh_draw
    jmp  .no
.du:call xh_draw
    jmp  .used
.no:pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    clc
    ret
.used:
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    stc
    ret

; xh_draw / xh_undraw: the pointer on the console screen = its cell's colours
; swapped (the screen's memory, through the gate)
xh_draw:
    push rax
    push rcx
    call xh_undraw
    mov  eax, [rel xh_py]
    shr  eax, 4
    imul eax, eax, 80
    mov  ecx, [rel xh_px]
    shr  ecx, 3
    add  eax, ecx
    lea  eax, [rax*2 + 0xB8001]
    mov  [rel xh_pcell], eax
    HWLDZX 8, ecx, [rax]
    mov  [rel xh_pattr], cl
    rol  cl, 4                           ; swapped colours
    mov  ch, cl                          ; a blank cell (same colour both
    shr  ch, 4                           ;   ways, or none): white block
    and  cl, 0x0F
    cmp  ch, cl
    je   .wb
    shl  ch, 4
    or   cl, ch
    jmp  .sw
.wb:mov  cl, 0x70
.sw:mov  [rel xh_pnew], cl
    HWST 8, [rax], cl
    pop  rcx
    pop  rax
    ret
xh_undraw:
    push rax
    push rcx
    mov  eax, [rel xh_pcell]
    test eax, eax
    jz   .x
    HWLDZX 8, ecx, [rax]
    cmp  cl, [rel xh_pnew]               ; still ours (the text didn't move)
    jne  .c
    mov  cl, [rel xh_pattr]
    HWST 8, [rax], cl
.c: mov  dword [rel xh_pcell], 0
.x: pop  rcx
    pop  rax
    ret


; ── select, copy, paste: one clipboard for every face (Josef 2026-12-22) ────
; The screen is one picture (the face's rows and the console's), so a
; selection can take text from any face. A paste is typed, a few keys at a
; time, into whichever side has the keyboard: the console or the face.
CB_BUF  equ 0x36B40000                   ; the clipboard, 64 KB
CB_MAX  equ 0x10000 - 1

sel_range:                               ; → eax = first cell, ecx = last
    mov  eax, [rel xh_sa]
    mov  ecx, [rel xh_se]
    cmp  eax, ecx
    jbe  .o
    xchg eax, ecx
.o: cmp  byte [rel xh_kb], 0             ; from the keyboard: the cursor's own
    je   .x                              ;   cell is the edge, not selected
    dec  ecx
.x: ret

; sel_word: eax = a cell → the word around it selected (the row's
; characters up to a blank either side)
sel_word:
    push rax
    push rbx
    push rcx
    push rdx
    call sel_unhl
    mov  byte [rel xh_kb], 0
    xor  edx, edx
    mov  ecx, 80
    push rax
    div  ecx
    pop  rax
    mov  ebx, eax
    sub  ebx, edx                        ; the row's first cell
    lea  ecx, [rbx + 79]                 ; its last
    mov  edx, eax
.lt:cmp  edx, ebx
    jbe  .ld
    push rcx
    lea  ecx, [rdx*2 + 0xB8000 - 2]
    HWLDZX 8, ecx, [rcx]
    cmp  cl, 32
    pop  rcx
    jbe  .ld
    dec  edx
    jmp  .lt
.ld:mov  [rel xh_sa], edx
    mov  edx, eax
.rt:cmp  edx, ecx
    jae  .rd
    push rcx
    lea  ecx, [rdx*2 + 0xB8000 + 2]
    HWLDZX 8, ecx, [rcx]
    cmp  cl, 32
    pop  rcx
    jbe  .rd
    inc  edx
    jmp  .rt
.rd:mov  [rel xh_se], edx
    call sel_hl
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret
sel_flip:                                ; swap the colours of the range
    push rax
    push rcx
    push rdx
    call sel_range
.l: cmp  eax, ecx
    ja   .x
    lea  edx, [rax*2 + 0xB8001]
    push rcx
    HWLDZX 8, ecx, [rdx]
    rol  cl, 4
    HWST 8, [rdx], cl
    pop  rcx
    inc  eax
    jmp  .l
.x: pop  rdx
    pop  rcx
    pop  rax
    ret
sel_hl:
    cmp  byte [rel xh_hl], 0
    jne  .x
    call sel_flip
    mov  byte [rel xh_hl], 1
.x: ret
sel_unhl:
    cmp  byte [rel xh_hl], 0
    je   .x
    call sel_flip
    mov  byte [rel xh_hl], 0
.x: ret
sel_clear:
    jmp  sel_unhl


; sel_key: ecx = cells to move the selection's end (Shift+arrow). The first
; one starts at the cursor (read from the screen's own cursor registers).
sel_key:
    push rax
    push rdx
    call xh_undraw
    cmp  byte [rel xh_hl], 0
    jne  .m
    mov  byte [rel xh_kb], 1
    mov  dx, 0x3D4
    mov  al, 0x0E
    HWOUT dx, al
    inc  dx
    HWIN al, dx
    mov  ah, al
    dec  dx
    mov  al, 0x0F
    HWOUT dx, al
    inc  dx
    HWIN al, dx
    movzx eax, ax
    mov  [rel xh_sa], eax
    mov  [rel xh_se], eax
.m: call sel_unhl
    mov  eax, [rel xh_se]
    add  eax, ecx
    jns  .p
    xor  eax, eax
.p: cmp  eax, 80 * 25 - 1
    jbe  .q
    mov  eax, 80 * 25 - 1
.q: mov  [rel xh_se], eax
.s: call sel_hl
    pop  rdx
    pop  rax
    ret

; cb_clicks: the right button's clicks, once a pause (2^29 ticks, about a
; sixth of a second at 3 GHz) follows them: one copies, two paste.
cb_clicks:
    cmp  byte [rel cb_rc], 0
    je   .x
    push rax
    push rdx
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    sub  rax, [rel cb_rt]
    cmp  rax, 1 << 29
    jb   .r
    movzx eax, byte [rel cb_rc]
    mov  byte [rel cb_rc], 0
    cmp  eax, 1
    ja   .v
    call cb_copy
    jmp  .r
.v: call cb_paste
.r: pop  rdx
    pop  rax
.x: ret

; cb_copy: the selected cells' characters into the clipboard, each row's
; trailing blanks dropped, rows ended by a new line (not after the last).
cb_copy:
    cmp  byte [rel xh_hl], 0
    je   .x
    push rax
    push rbx
    push rcx
    push rdx
    push rdi
    call xh_undraw
    call sel_range
    mov  edi, CB_BUF
    mov  ebx, edi                        ; where this row's text ends
.l: cmp  eax, ecx
    ja   .e
    lea  edx, [rax*2 + 0xB8000]
    push rcx
    HWLDZX 8, ecx, [rdx]
    cmp  cl, 32
    jae  .p
    mov  cl, 32
.p: mov  [rdi], cl
    inc  edi
    cmp  cl, 32
    je   .sp
    mov  ebx, edi
.sp:pop  rcx
    inc  eax
    push rax                             ; a row ends here?
    push rcx
    push rdx
    xor  edx, edx
    mov  ecx, 80
    div  ecx
    test edx, edx
    pop  rdx
    pop  rcx
    pop  rax
    jnz  .l
    cmp  eax, ecx
    ja   .e
    mov  edi, ebx                        ; trailing blanks off, a new line
    mov  byte [rdi], 10
    inc  edi
    mov  ebx, edi
    jmp  .l
.e: mov  edi, ebx
    sub  edi, CB_BUF
    mov  [rel cb_len], edi
    call sel_unhl
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
.x: ret

; cb_paste: start typing the clipboard (cb_feed does it, a few keys a poll).
; Ctrl and Shift are let go first, so the text arrives as text.
cb_paste:
    cmp  dword [rel cb_len], 0
    je   .x
    call xh_undraw
    call sel_unhl
    push rax
    mov  byte [rel cb_inj], 1
    mov  eax, 0x9D
    call xh_sc
    mov  eax, 0xAA
    call xh_sc
    mov  eax, 0xB6
    call xh_sc
    mov  byte [rel cb_inj], 0
    mov  byte [rel cb_ctl], 0
    mov  byte [rel cb_sh], 0
    mov  dword [rel cb_pos], 0
    mov  byte [rel cb_on], 1
    pop  rax
.x: ret

; cb_feed: one character of a paste, when the side being typed into has room
cb_feed:
    cmp  byte [rel cb_on], 0
    je   .x
    push rax
    push rcx
    push rsi
    cmp  byte [rel xh_face], 0
    je   .c
    cmp  byte [rel kb_n], 8
    ja   .r
    jmp  .k
.c: cmp  byte [rel xh_cn], 56
    ja   .r
.k: mov  ecx, [rel cb_pos]
    cmp  ecx, [rel cb_len]
    jb   .ch
    mov  byte [rel cb_on], 0
    jmp  .r
.ch:inc  dword [rel cb_pos]
    movzx eax, byte [CB_BUF + rcx]
    cmp  eax, 128
    jae  .r
    lea  rsi, [rel cb_sc]
    movzx ecx, byte [rsi + rax]
    test ecx, ecx
    jz   .r                              ; no key types it
    mov  byte [rel cb_inj], 1
    test ecx, 0x80
    jz   .u
    mov  eax, 0x2A
    call xh_sc
.u: mov  eax, ecx
    and  eax, 0x7F
    call xh_sc
    or   eax, 0x80
    call xh_sc
    test ecx, 0x80
    jz   .d
    mov  eax, 0xAA
    call xh_sc
.d: mov  byte [rel cb_inj], 0
.r: pop  rsi
    pop  rcx
    pop  rax
.x: ret

cb_sc:                                   ; character → set-1 key, bit 7 = Shift
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x0F,0x1C,0x00,0x00,0x00,0x00,0x00
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    db 0x39,0x82,0xA8,0x84,0x85,0x86,0x88,0x28,0x8A,0x8B,0x89,0x8D,0x33,0x0C,0x34,0x35
    db 0x0B,0x02,0x03,0x04,0x05,0x06,0x07,0x08,0x09,0x0A,0xA7,0x27,0xB3,0x0D,0xB4,0xB5
    db 0x83,0x9E,0xB0,0xAE,0xA0,0x92,0xA1,0xA2,0xA3,0x97,0xA4,0xA5,0xA6,0xB2,0xB1,0x98
    db 0x99,0x90,0x93,0x9F,0x94,0x96,0xAF,0x91,0xAD,0x95,0xAC,0x1A,0x2B,0x1B,0x87,0x8C
    db 0x29,0x1E,0x30,0x2E,0x20,0x12,0x21,0x22,0x23,0x17,0x24,0x25,0x26,0x32,0x31,0x18
    db 0x19,0x10,0x13,0x1F,0x14,0x16,0x2F,0x11,0x2D,0x15,0x2C,0x9A,0xAB,0x9B,0xA9,0x00

; xh_keys: boot keyboard report at rdi, the last one at rsi+16 → set-1
; scancodes: modifiers, keys pressed, keys released
xh_keys:
    push rbx
    push rcx
    push rdx
    push r8
    movzx eax, byte [rdi]                ; modifiers
    movzx ebx, byte [rsi + 16]
    xor  ebx, eax                        ; changed
    xor  ecx, ecx
.mod:
    bt   ebx, ecx
    jnc  .mn
    lea  rdx, [rel xh_modsc]
    movzx edx, byte [rdx + rcx]
    bt   eax, ecx
    jc   .mk
    or   dl, 0x80
.mk:push rax
    mov  eax, edx
    call xh_sc
    pop  rax
.mn:inc  ecx
    cmp  ecx, 8
    jb   .mod
    mov  ecx, 2                          ; released: in the last, not in this
.rl:movzx eax, byte [rsi + 16 + rcx]
    cmp  eax, 3
    jbe  .rn
    lea  r8, [rdi + 2]
    call xh_has
    jnc  .rn
    call xh_usage                        ; → edx = code | 0x100 ext
    test edx, edx
    jz   .rn
    or   dl, 0x80
    mov  eax, edx
    call xh_sc
.rn:inc  ecx
    cmp  ecx, 8
    jb   .rl
    mov  ecx, 2                          ; pressed: in this, not in the last
.pl:movzx eax, byte [rdi + rcx]
    cmp  eax, 3
    jbe  .pn
    lea  r8, [rsi + 16 + 2]
    call xh_has
    jnc  .pn
    cmp  eax, 0x47                       ; Scroll Lock: back to this OS
    je   .sl
    cmp  eax, 0x45                       ; F12 too, and the console's picture
    jne  .ps
    cmp  byte [rel xh_face], 0
    je   .ps
%ifndef NO_OVERLORD
    mov  byte [rel tf_f12], 1
%endif
.sl:cmp  byte [rel xh_face], 0
    je   .ps
    mov  byte [rel tf_stop], 1
    jmp  .pn
.ps:call xh_usage
    test edx, edx
    jz   .pn
    mov  eax, edx
    call xh_sc
.pn:inc  ecx
    cmp  ecx, 8
    jb   .pl
    mov  rax, [rdi]                      ; remember this report
    mov  [rsi + 16], rax
    pop  r8
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; xh_has: al = usage, r8 = 6 keys → CF = 1 when NOT among them
xh_has:
    push rcx
    xor  ecx, ecx
.l: cmp  [r8 + rcx], al
    je   .y
    inc  ecx
    cmp  ecx, 6
    jb   .l
    pop  rcx
    stc
    ret
.y: pop  rcx
    clc
    ret

; xh_usage: eax = HID usage → edx = set-1 code (| 0x100 extended), 0 none
xh_usage:
    xor  edx, edx
    cmp  eax, 0x65
    ja   .x
    lea  rdx, [rel xh_sc1]
    movzx edx, byte [rdx + rax]
    test dl, 0x80
    jz   .x
    and  edx, 0x7F
    or   edx, 0x100
.x: ret

; xh_sc: eax = set-1 code (bit 8 = E0 prefix, bit 7 = release) → to the face
; while it runs, else the console's own keyboard queue
xh_sc:
    push rsi
    push rcx
    cmp  byte [rel cb_inj], 0            ; our own paste: straight through
    jne  .go
    mov  ecx, eax                        ; Ctrl and Shift, as they are held
    and  ecx, 0x7F
    cmp  ecx, 0x1D
    jne  .s1
    test eax, 0x80
    setz byte [rel cb_ctl]
    jmp  .go
.s1:cmp  ecx, 0x2A
    je   .s2
    cmp  ecx, 0x36
    jne  .s3
.s2:test eax, 0x80
    setz byte [rel cb_sh]
    jmp  .go
.s3:test eax, 0x80                       ; key presses only
    jnz  .go
    cmp  byte [rel cb_ctl], 0
    je   .s4
    cmp  byte [rel cb_sh], 0
    jne  .go
    cmp  eax, 0x2E                       ; Ctrl+C: copy, when something is
    jne  .s5                             ;   selected (else it goes on, as
    cmp  byte [rel xh_hl], 0             ;   the break it always was)
    je   .go
    call cb_copy
    jmp  .x
.s5:cmp  eax, 0x2F                       ; Ctrl+V: paste
    jne  .go
    cmp  dword [rel cb_len], 0
    je   .go
    call cb_paste
    jmp  .x
.s4:cmp  byte [rel cb_sh], 0             ; Shift+arrow: select from the cursor
    je   .go
    mov  ecx, -1
    cmp  eax, 0x14B
    je   .ar
    mov  ecx, 1
    cmp  eax, 0x14D
    je   .ar
    mov  ecx, -80
    cmp  eax, 0x148
    je   .ar
    mov  ecx, 80
    cmp  eax, 0x150
    jne  .go
.ar:call sel_key
    jmp  .x
.go:
    cmp  byte [rel xh_face], 0
    je   .con
    test eax, 0x100
    jz   .one
    push rax
    mov  al, 0xE0
    call kb_push
    pop  rax
.one:
    call kb_push
    or   word [rel tf_irq_pend], 2       ; IRQ 1
    jmp  .x
.con:
    movzx ecx, byte [rel xh_cn]          ; console: the runtime takes them
    cmp  ecx, 62                         ;   through the payload's key source
    jae  .x
    lea  rsi, [rel xh_cq]
    test eax, 0x100
    jz   .c1
    mov  byte [rsi + rcx], 0xE0
    inc  ecx
.c1:mov  [rsi + rcx], al
    inc  ecx
    mov  [rel xh_cn], cl
.x: pop  rcx
    pop  rsi
    ret

; usb_key: the runtime's key source (payload header +72) → al = the next
; set-1 byte from a USB keyboard, 0 if none. Polls the controller first.
usb_key:
    call usb_poll
    xor  eax, eax
    cmp  byte [rel xh_cn], 0
    je   .x
    push rsi
    push rcx
    lea  rsi, [rel xh_cq]
    mov  al, [rsi]
    movzx ecx, byte [rel xh_cn]
    dec  ecx
    mov  [rel xh_cn], cl
    jz   .d
.m: push rax
    mov  al, [rsi + 1]
    mov  [rsi], al
    pop  rax
    inc  rsi
    dec  ecx
    jnz  .m
.d: pop  rcx
    pop  rsi
.x: ret

; ── commands ────────────────────────────────────────────────────────────────
; usb_on: controller up, every root port tried once. eax = devices
usb_on:
    push rbx
    cmp  byte [rel xh_up], 0
    jne  .run
%ifndef NO_OVERLORD
    push rdi
    mov  eax, 0                          ; the boot disk's sector 0, read the
    mov  ecx, 1                          ;   last time through the firmware:
    lea  rdi, [rel xh_mbr]               ;   the stick that matches is served
    call disk_read                       ;   by this OS from here on
    pop  rdi
    test eax, eax
    jnz  .nm
    mov  byte [rel xh_mbrok], 1
.nm:
%endif
    call xh_init
    test eax, eax
    jz   .x
    mov  dword [rel xh_ndev], 0
    xor  ebx, ebx
.p: cmp  ebx, [rel xh_ports]
    jae  .run
    mov  ecx, ebx
    call xh_port
    inc  ebx
    jmp  .p
.run:
    lea  rax, [rel usb_key]              ; the console's keys come from here now
    mov  [rel sub_keysrc], rax
    mov  eax, [rel xh_ndev]
.x: pop  rbx
    ret

; usb_boot: at boot, the controller joins the lattice whole: keyboards,
; mice and the boot disk. If the boot disk is not among its devices (the
; machine booted from SATA, say), the chipset's ports go back to the
; firmware's controllers, so nothing is left unserved.
usb_boot:
    push rbx
    push rsi
    mov  eax, 0x0C0330
    mov  ecx, 8
    xor  edx, edx
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    jne  .on
    jmp  .x                              ; no xHCI: the older controllers only
.on:call usb_on
    cmp  byte [rel xh_up], 0
    je   .x
    cmp  byte [rel xh_sdisk], 0
    jne  .x
    cmp  byte [rel xh_mbrok], 0          ; nothing to compare with: keep it
    je   .x
    mov  eax, [rel xh_bdf]               ; Intel: the USB 2 / USB 3 ports
    xor  ecx, ecx                        ;   back to the firmware's side
    call pci_rd32
    cmp  ax, 0x8086
    jne  .x
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD0
    xor  esi, esi
    call pci_wr32
    mov  eax, [rel xh_bdf]
    mov  ecx, 0xD8
    xor  esi, esi
    call pci_wr32
    mov  dword [rel xh_ndev], 0
    mov  qword [rel sub_keysrc], 0
    lea  rsi, [rel xh_m_back]
    call sub_puts
.x: call uh_boot                         ; the older controllers' keyboards and
    pop  rsi                             ;   mice too, with an xHCI or without
    pop  rbx                             ;   (the X58: a NEC xHCI card on bus 1,
    ret                                  ;   the keyboard on the chipset's UHCI)

%ifdef RFOS_UEFI                         ; only in the UEFI door's own build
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
%endif

; usb_poll: from long loops: take every waiting event
usb_poll:
%ifdef RFOS_UEFI                         ; the UEFI door's build only: BIOS and ROM
    cmp  dword [0x7BFC], 'RFFW'          ;   boots keep this poll path as it was
    jne  .nfb                            ; through the UEFI door: rfOS's screen
    call fb_tick                         ;   drawn in the firmware's framebuffer
.nfb:                                    ;   (boot/fb_screen.asm)
%endif
%ifndef NO_OVERLORD
    call wd_tick                         ; the world's household keeps its day
%endif
    call cb_clicks
    call cb_feed
    call uh_poll                         ; UHCI keyboards and mice
    cmp  byte [rel xh_up], 0
    je   .x
    call xh_stick                        ; the stick still in? (else the world ends)
    push rax
    push rcx
    mov  ecx, 16
.l: call xh_poll
    test eax, eax
    jz   .d
    loop .l
.d: pop  rcx
    pop  rax
.x: ret

; xh_stick: Josef 2026-12-24, "Pulling the USB on the H81 ends the world",
; the world being the little ark world: the ark epoch. Every 256th poll, the
; boot disk's root port: when nothing is connected there any more, this ark
; epoch ends: it says so on the screen and the ark takes no more lines over
; the cable (ark_over). rfOS itself, its prompt and the keyboard go on.
xh_stick:
    cmp  byte [rel xh_sdisk], 0
    je   .x
    inc  dword [rel xh_scnt]
    test byte [rel xh_scnt], 0xFF
    jnz  .x
    push rax
    push rbx
    mov  rbx, [rel xh_op]
    mov  eax, [rel xh_sport]
    shl  eax, 4
    lea  rbx, [rbx + 0x400 + rax]        ; PORTSC
    HWLD 32, eax, [rbx]
    test eax, 1                          ; connected
    pop  rbx
    pop  rax
    jnz  .x
    cmp  byte [rel ark_over], 0
    jne  .x
    mov  byte [rel ark_over], 1
    push rsi
    lea  rsi, [rel xh_m_gone]
    call sub_puts
    pop  rsi
.x: ret

usb_cmd:                                 ; rsi = "usb [watch [s]]"
    push rbx
    push r12
    lea  rbx, [rsi + 3]
.sk:cmp  byte [rbx], ' '
    jne  .w
    inc  rbx
    jmp  .sk
.w: cmp  dword [rbx], 'ehci'             ; `usb ehci`: the older controllers
    jne  .xh
    call eh_take
    jmp  .x
.xh:cmp  dword [rbx], 'uhci'             ; `usb uhci`: their companions
    jne  .xx
    call uh_take
    jmp  .x
.xx:cmp  word [rbx], 'ne'               ; `usb net`: the CDC Ethernet device
    jne  .xo
    cmp  byte [rbx + 2], 't'
    jne  .xo
    add  rbx, 3
    call cd_cmd
    jmp  .x
.xo:call usb_on
    cmp  dword [rbx], 'watc'
    jne  .x
    add  rbx, 5
    mov  r12d, 5
.s2:cmp  byte [rbx], ' '
    jne  .n
    inc  rbx
    jmp  .s2
.n: movzx eax, byte [rbx]
    sub  eax, '0'
    cmp  eax, 9
    ja   .go
    mov  r12d, eax
    movzx eax, byte [rbx + 1]
    sub  eax, '0'
    cmp  eax, 9
    ja   .go
    imul r12d, r12d, 10
    add  r12d, eax
.go:
    mov  byte [rel xh_watch], 1
    imul r12d, r12d, 1000
    mov  rbx, [rel xh_op]
.wl:call usb_poll
    mov  ecx, 1
    call xh_delay_ms
    dec  r12d
    jnz  .wl
    mov  byte [rel xh_watch], 0
.x: pop  r12
    pop  rbx
    ret

xh_modsc:   db 0x1D, 0x2A, 0x38, 0xDB, 0x9D, 0x36, 0xB8, 0xDC   ; bit 7 here = E0
; HID usage 0x00..0x65 → set-1 (bit 7 = E0 prefix)
xh_sc1:
    db 0,0,0,0, 0x1E,0x30,0x2E,0x20,0x12,0x21,0x22,0x23,0x17,0x24,0x25,0x26 ; 00-0F
    db 0x32,0x31,0x18,0x19,0x10,0x13,0x1F,0x14,0x16,0x2F,0x11,0x2D,0x15,0x2C,0x02,0x03 ; 10-1F
    db 0x04,0x05,0x06,0x07,0x08,0x09,0x0A,0x0B,0x1C,0x01,0x0E,0x0F,0x39,0x0C,0x0D,0x1A ; 20-2F
    db 0x1B,0x2B,0x2B,0x27,0x28,0x29,0x33,0x34,0x35,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F,0x40 ; 30-3F
    db 0x41,0x42,0x43,0x44,0x57,0x58,0xB7,0x46,0,0xD2,0xC7,0xC9,0xD3,0xCF,0xD1,0xCD ; 40-4F
    db 0xCB,0xD0,0xC8,0x45,0xB5,0x37,0x4A,0x4E,0x9C,0x4F,0x50,0x51,0x4B,0x4C,0x4D,0x47 ; 50-5F
    db 0x48,0x49,0x52,0x53,0x56,0xDD                                                     ; 60-65

; `moire templeos live` + Enter, as set-1 make codes
xh_golive:  db 0x32,0x18,0x17,0x13,0x12,0x39,0x14,0x12,0x32,0x19,0x26,0x12,0x18,0x1F,0x39,0x26,0x17,0x2F,0x12,0x1C,0
xh_m_none:  db "[usb] no xHCI controller (0C:03:30) on this machine",10,0
xh_m_rst:   db "[usb] the controller did not come out of reset",10,0
xh_m_up:    db "[usb] xHCI taken from the firmware and running: ",0
xh_m_up2:   db " root ports, ",0
xh_m_up3:   db "-byte contexts, scratchpad pages ",0
xh_m_port:  db "[usb] port ",0
xh_m_kbd:   db ": boot keyboard",10,0
xh_m_mouse: db ": boot mouse",10,0
xh_m_other: db ": a device that is no boot keyboard or mouse (left alone)",10,0
xh_m_fail:  db "[usb] step failed, code ",0
xh_m_gone:  db 10,"[ark epoch] the stick was pulled: this ark epoch ends.",10,0
xh_m_sdisk: db ": the boot disk (USB storage): its sectors served by this OS from now on",10,0
xh_m_sother:db ": USB storage, not the boot disk (left alone)",10,0
ps2_m_on:   db "[ps2] the pointer on the keyboard controller is on (a mouse or a pad): one pointer with USB's",10,0
xh_m_back:  db "[usb] the boot disk is not on this controller: its ports go back to the firmware",10,0
xh_m_sfail: db ": USB storage that did not answer its setup",10,0
xh_m_nl:    db 10,0
xh_m_rk:    db "[usb] k",0
xh_m_rm:    db "[usb] m",0

section .bss
alignb 8
xh_mmio:    resq 1
xh_op:      resq 1
xh_rt:      resq 1
xh_db:      resq 1
xh_ev:      resq 2
xh_evt:     resd 1
xh_bdf:     resd 1
xh_slots:   resd 1
xh_ports:   resd 1
xh_ctx:     resd 1
xh_nsp:     resd 1
xh_cmd_i:   resd 1
xh_evt_i:   resd 1
xh_erdp_n:  resb 1
xh_ndev:    resd 1
xh_mps:     resd 1
ps2_n:      resb 1
ps2_pk:     resb 3
ps2_rep:    resb 4
xh_px:      resd 1
xh_py:      resd 1
xh_pcell:   resd 1
; xh_dev: high bss (low memory is full), with xh_mbr
xh_cn:      resb 1
xh_lb:      resb 1
xh_rb:      resb 1
xh_hl:      resb 1
xh_drag:    resb 1
cb_ctl:     resb 1
cb_sh:      resb 1
cb_inj:     resb 1
cb_on:      resb 1
cb_rc:      resb 1
xh_kb:      resb 1
alignb 4
cb_lc:      resd 1
alignb 8
cb_lt:      resq 1
alignb 8
cb_rt:      resq 1
alignb 4
xh_sa:      resd 1
xh_se:      resd 1
cb_len:     resd 1
cb_pos:     resd 1
xh_pattr:   resb 1
xh_pnew:    resb 1
xh_up:      resb 1
xh_cmd_c:   resb 1
xh_evt_c:   resb 1
xh_cfgv:    resb 1
xh_ifn:     resb 1
xh_epa:     resb 1
xh_ival:    resb 1
xh_watch:   resb 1
xh_face:    resb 1
xh_bin:     resb 1
xh_bout:    resb 1
xh_sdo:     resb 1
xh_sdi:     resb 1
xh_sslot:   resb 1
alignb 8
xh_scap:    resq 1                       ; the boot stick's sectors
xh_sdisk:   resb 1                       ; the boot disk is served here
xh_mbrok:   resb 1
            alignb 8
xh_bmps:    resd 1
xh_tag:     resd 1
xh_serr:    resd 1
section .text
HIRES xh_dev, XH_DEVSZ * XH_MAXDEV
HIRES xh_mbr, 512                        ; (high bss: low memory is full)
HIRES xh_sport, 8                        ; the boot disk's root port
HIRES xh_scnt, 8                         ; polls, for xh_stick
HIRES ark_over, 8                        ; this ark epoch has ended
HIRES xh_cq, 64                          ; keys for the console
HIRES xh_bo, 32                          ; bulk ring states (+3 cycle, +4 enq)
HIRES xh_bi, 32
