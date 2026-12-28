; ════════════════════════════════════════════════════════════════════════════
; usb_uhci.asm: the machine's UHCI controllers taken from the firmware: the
; keyboards and mice on the full- and low-speed ports, read by this OS. The
; same USB layer as usb_xhci.asm and usb_ehci.asm (bare metal only)
;
;   usb uhci       take every UHCI controller (0C:03:00) from the firmware:
;                  its SMIs and its 60h/64h traps off (the firmware's PS/2
;                  imitation of a USB keyboard ends), reset, each port
;                  reset; a boot keyboard or boot mouse found on it is read
;                  from here on, the same reports usb_xhci.asm reads
;
; Josef, 27 Dec 2026, from the X58 (ICH10): six UHCI, every one running its
; schedule nonstop with an SMI on every USB event, and 00:1d.0 trapping the
; keyboard ports 60h/64h (why its USB keyboard works only with a PS/2 one in
; as well). Here the cool form: a controller with no keyboard or mouse on it
; is left stopped (it fetches nothing); one with them runs only its periodic
; walk to their interrupt endpoints. A control transfer runs the controller
; only while it lasts. With `usb ehci` first, high-speed devices are the
; EHCI's and everything slower comes here.
;
; Polled, no interrupts: usb_poll looks at each device's one descriptor.
; Not here yet: hubs (a device behind a hub is left alone), hot-plug after
; `usb uhci` (run it again).
; ════════════════════════════════════════════════════════════════════════════

UH_BASE     equ 0x36500000               ; 64 KB of RAM for them, below 4 GB
UH_FL       equ UH_BASE                  ; frame lists, 4 KB a controller, 8
UH_QH       equ UH_BASE + 0x8000         ; 64 B a controller: +0 control queue
                                         ;   head, +16 port 0's, +32 port 1's
UH_TD       equ UH_BASE + 0x9000         ; a control transfer's descriptors
UH_NTD      equ 46                       ;   (32 B each)
UH_ITD      equ UH_BASE + 0xA000         ; a device's interrupt descriptors, 64 B
UH_SET      equ UH_BASE + 0xB000         ; a control request's 8 bytes
UH_DESC     equ UH_BASE + 0xC000         ; descriptors, 4 KB
UH_REP      equ UH_BASE + 0xD000         ; reports, 256 B a device
UH_MAXC     equ 8
UH_MAXD     equ 16
UH_DEVSZ    equ 32                       ; per device: +0 I/O base, +2 address,
                                         ; +3 kind (1 kbd 2 mouse), +4 endpoint,
                                         ; +5 max packet, +6 toggle, +7 low speed,
                                         ; +8 its queue head, +12 index,
                                         ; +16 last report (as xh_keys keeps it)
UH_ERR      equ 0x00760000               ; stalled, buffer, babble, CRC/timeout,
                                         ;   bit stuff (a NAK is no error)

%macro UIN 1                             ; ax = the register at I/O base + %1
    mov  dx, [rel uh_cio]
    add  dx, %1
    HWIN ax, dx
%endmacro
%macro UOUT 2                            ; the register at I/O base + %1 = %2
    mov  dx, [rel uh_cio]
    add  dx, %1
    mov  ax, %2
    HWOUT dx, ax
%endmacro

section .text

; uh_boot: at boot, on a machine with no xHCI: the UHCI keyboards and mice
; taken, so no PS/2 keyboard is needed, but only when the firmware is seen
; serving its boot stick at high speed on an EHCI port (enabled, owned by
; the EHCI). Taking the UHCI controllers resets their ports; a full-speed
; boot stick on one of them would be cut off, so then nothing is taken
; (`usb uhci` by hand still can)
uh_boot:
    mov  eax, 0x0C0300                   ; none here: nothing to say
    mov  ecx, 8
    xor  edx, edx
    call hw_find
    cmp  eax, -1
    je   .x
    call eh_take                         ; the EHCI first, while the firmware's
    test eax, eax                        ;   path still reads the stick: served
    jz   .no                             ;   by this OS, its schedules run only
.u: call uh_take                         ;   for a transfer (the X58's south
                                         ;   bridge cold), then the UHCI, as
                                         ;   `usb ehci` then `usb uhci` by hand
    ret
.no:lea  rsi, [rel uh_m_boot]            ; (the keyboards taken all the same)
    call sub_puts
    jmp  .u
.x: ret

; uh_take: every UHCI controller → eax = devices read from here
uh_take:
    push rbx
    push rsi
    push r12
    mov  dword [rel uh_nc], 0
    mov  dword [rel uh_nd], 0
    xor  r12d, r12d                      ; r12d: where hw_find looks next
.c: cmp  dword [rel uh_nc], UH_MAXC
    jae  .end
    mov  eax, 0x0C0300
    mov  ecx, 8
    mov  edx, r12d
    call hw_find
    cmp  eax, -1
    je   .end
    lea  r12d, [rax + 0x100]
    mov  [rel uh_bdf], eax
    call uh_ctl
    jmp  .c
.end:
    lea  rsi, [rel uh_m_sum]
    call sub_puts
    mov  eax, [rel uh_nc]
    call sub_putdec
    lea  rsi, [rel uh_m_sum2]
    call sub_puts
    mov  eax, [rel uh_nd]
    call sub_putdec
    lea  rsi, [rel uh_m_sum3]
    call sub_puts
    mov  eax, [rel uh_nd]
    pop  r12
    pop  rsi
    pop  rbx
    ret

; uh_ctl: one controller, uh_bdf: from the firmware, reset, its two ports
uh_ctl:
    push rbx
    push rdi
    push r12
    push r13
    mov  eax, [rel uh_bdf]
    call au_enable                       ; I/O space + bus master
    mov  eax, [rel uh_bdf]
    mov  ecx, 0x20                       ; BAR 4: its I/O registers
    call pci_rd32
    test al, 1
    jz   .bad
    and  eax, 0xFFE0
    jz   .bad
    mov  [rel uh_cio], ax
    lea  rsi, [rel uh_m_ctl]
    call sub_puts
    mov  eax, [rel uh_bdf]
    shr  eax, 11
    and  eax, 31
    call sub_putdec
    mov  al, '.'
    call sub_putc
    mov  eax, [rel uh_bdf]
    shr  eax, 8
    and  eax, 7
    call sub_putdec
    lea  rsi, [rel xh_m_nl]
    call sub_puts
    ; legacy support (configuration 0xC0): every SMI and the 60h/64h traps
    ; off, their status cleared; no PIRQ either (polled)
    mov  eax, [rel uh_bdf]
    mov  ecx, 0xC0
    call pci_rd32
    mov  esi, eax
    and  esi, 0xFFFF0000
    or   esi, 0x8F00
    mov  eax, [rel uh_bdf]
    mov  ecx, 0xC0
    call pci_wr32
    ; stop, global reset, host reset
    UOUT 0, 0
    mov  r13d, 100
.h: UIN  2
    test al, 0x20                        ; HCHalted
    jnz  .hd
    mov  ecx, 1
    call xh_delay_ms
    dec  r13d
    jnz  .h
.hd:UOUT 0, 4                            ; GRESET
    mov  ecx, 50
    call xh_delay_ms
    UOUT 0, 0
    mov  ecx, 10
    call xh_delay_ms
    UOUT 0, 2                            ; HCRESET
    mov  r13d, 100
.r: UIN  0
    test al, 2
    jz   .rd
    mov  ecx, 1
    call xh_delay_ms
    dec  r13d
    jnz  .r
    jmp  .bad
.rd:UOUT 4, 0                            ; no interrupts
    UOUT 2, 0x3F                         ; status cleared
    ; its frame list: every frame → port 0's queue head → port 1's → the
    ; control queue head; all empty until a device or a transfer is there
    mov  ebx, [rel uh_nc]
    shl  ebx, 6
    add  ebx, UH_QH
    mov  [rel uh_cqh], ebx
    mov  dword [rbx], 1                  ; control: the end of the walk
    mov  dword [rbx + 4], 1
    lea  eax, [rbx + 32]
    or   eax, 2
    mov  [rbx + 16], eax                 ; port 0 → port 1
    mov  dword [rbx + 20], 1
    mov  eax, ebx
    or   eax, 2
    mov  [rbx + 32], eax                 ; port 1 → control
    mov  dword [rbx + 36], 1
    mov  edi, [rel uh_nc]
    shl  edi, 12
    add  edi, UH_FL
    mov  r12d, edi
    lea  eax, [rbx + 16]
    or   eax, 2
    mov  ecx, 1024
    rep  stosd
    UOUT 6, 0                            ; frame 0
    mov  dx, [rel uh_cio]
    add  dx, 8
    mov  eax, r12d
    HWOUT dx, eax                        ; FLBASEADD
    mov  dx, [rel uh_cio]
    add  dx, 12
    mov  al, 0x40
    HWOUT dx, al                         ; SOF timing: the standard 1 ms
    mov  byte [rel uh_chid], 0
    mov  byte [rel uh_next], 1
    UOUT 0, 0x81                         ; run (64-byte packets), for the ports
    xor  r12d, r12d
.p: mov  ecx, r12d
    call uh_port
    inc  r12d
    cmp  r12d, 2
    jb   .p
    cmp  byte [rel uh_chid], 0           ; nothing to read here: stopped
    jne  .keep
    UOUT 0, 0x80
.keep:
    inc  dword [rel uh_nc]
    jmp  .x
.bad:
    lea  rsi, [rel uh_m_bad]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rdi
    pop  rbx
    ret

; uh_port: ecx = port (0, 1): reset, enabled, its device looked at
uh_port:
    push r12
    push r13
    mov  r12d, ecx
    lea  r13d, [0x10 + r12*2]            ; PORTSC
    UIN  r13w
    test al, 1                           ; something there
    jz   .no
    UOUT r13w, 0x200                     ; reset, 50 ms
    mov  ecx, 50
    call xh_delay_ms
    UOUT r13w, 0
    mov  ecx, 1
    call xh_delay_ms
    mov  r12d, 10                        ; enabled (a few tries, as it settles)
.e: UIN  r13w
    test al, 1
    jz   .no
    test al, 4
    jnz  .en
    UOUT r13w, 0x0E                      ; enable; change bits cleared
    mov  ecx, 10
    call xh_delay_ms
    dec  r12d
    jnz  .e
    jmp  .no
.en:shr  eax, 8                          ; low speed
    and  al, 1
    mov  [rel uh_cls], al
    mov  ecx, 10
    call xh_delay_ms
    lea  eax, [r13 - 0x10]               ; its queue head: +16, +32
    shl  eax, 3
    add  eax, 16
    add  eax, [rel uh_cqh]
    mov  [rel uh_pqh], eax
    call uh_look
.no:pop  r13
    pop  r12
    ret

; uh_look: the device at address 0 on a port just reset: a boot keyboard or
; a boot mouse?
uh_look:
    push rbx
    push rsi
    push rdi
    mov  byte [rel uh_caddr], 0
    mov  word [rel uh_cmps], 8
    mov  rax, 0x0008_0000_0100_0680      ; GET_DESCRIPTOR device, its 8 bytes
    mov  ecx, 8
    call uh_ctlx
    test eax, eax
    jnz  .fail
    movzx eax, byte [UH_DESC + 7]        ; endpoint 0's packet
    cmp  eax, 8
    jae  .m
    mov  eax, 8
.m: mov  [rel uh_cmps], ax
    movzx eax, byte [rel uh_next]        ; SET_ADDRESS
    cmp  eax, 127
    ja   .fail
    inc  byte [rel uh_next]
    mov  ebx, eax
    shl  rax, 16
    or   rax, 0x0500
    xor  ecx, ecx
    call uh_ctlx
    test eax, eax
    jnz  .fail
    mov  [rel uh_caddr], bl
    mov  ecx, 2
    call xh_delay_ms
    mov  rax, 0x00FF_0000_0200_0680      ; GET_DESCRIPTOR configuration, 255
    mov  ecx, 255
    call uh_ctlx
    test eax, eax
    jnz  .fail
    ; a boot interface (HID 03, subclass 01, protocol 1 or 2), its interrupt
    ; endpoint IN
    mov  byte [rel uh_kind], 0
    mov  byte [rel uh_ep], 0
    movzx ecx, word [UH_DESC + 2]
    cmp  ecx, 255
    jbe  .tl
    mov  ecx, 255
.tl:mov  esi, UH_DESC
    lea  edi, [rsi + rcx]
    xor  edx, edx                        ; dl = 1 inside the boot interface
.d: cmp  esi, edi
    jae  .dd
    movzx ecx, byte [rsi]
    test ecx, ecx
    jz   .dd
    cmp  byte [rsi + 1], 4               ; interface
    jne  .ne
    xor  edx, edx
    cmp  byte [rel uh_ep], 0             ; the first one found is taken
    jne  .nx
    cmp  word [rsi + 5], 0x0103
    jne  .nx
    mov  al, [rsi + 7]
    cmp  al, 1
    je   .bi
    cmp  al, 2
    jne  .nx
.bi:mov  [rel uh_kind], al
    mov  al, [rsi + 2]
    mov  [rel uh_ifc], al
    mov  edx, 1
    jmp  .nx
.ne:cmp  byte [rsi + 1], 5               ; endpoint
    jne  .nx
    test edx, edx
    jz   .nx
    mov  al, [rsi + 3]
    and  al, 3
    cmp  al, 3                           ; interrupt
    jne  .nx
    mov  al, [rsi + 2]
    test al, 0x80                        ; IN
    jz   .nx
    and  al, 15
    mov  [rel uh_ep], al
    mov  al, [rsi + 4]
    mov  [rel uh_emps], al
    xor  edx, edx
.nx:add  esi, ecx
    jmp  .d
.dd:cmp  byte [rel uh_ep], 0
    je   .other
    cmp  dword [rel uh_nd], UH_MAXD
    jae  .other
    movzx eax, byte [UH_DESC + 5]        ; SET_CONFIGURATION
    shl  rax, 16
    or   rax, 0x0900
    xor  ecx, ecx
    call uh_ctlx
    test eax, eax
    jnz  .fail
    movzx eax, byte [rel uh_ifc]         ; SET_PROTOCOL: boot
    shl  rax, 32
    or   rax, 0x0B21
    xor  ecx, ecx
    call uh_ctlx
    movzx eax, byte [rel uh_ifc]         ; SET_IDLE: only on a change
    shl  rax, 32
    or   rax, 0x0A21
    xor  ecx, ecx
    call uh_ctlx
    ; its record, its descriptor armed
    mov  esi, [rel uh_nd]
    shl  esi, 5
    lea  rax, [rel uh_dev]
    add  rsi, rax
    mov  rdi, rsi
    xor  eax, eax
    mov  ecx, UH_DEVSZ / 8
    rep  stosq
    mov  ax, [rel uh_cio]
    mov  [rsi], ax
    mov  al, [rel uh_caddr]
    mov  [rsi + 2], al
    mov  al, [rel uh_kind]
    mov  [rsi + 3], al
    mov  al, [rel uh_ep]
    mov  [rsi + 4], al
    mov  al, [rel uh_emps]
    cmp  al, 8
    jbe  .mp
    mov  al, 8                           ; a boot report is 8 bytes at most
.mp:test al, al
    jnz  .mq
    mov  al, 8
.mq:mov  [rsi + 5], al
    mov  al, [rel uh_cls]
    mov  [rsi + 7], al
    mov  eax, [rel uh_pqh]
    mov  [rsi + 8], eax
    mov  eax, [rel uh_nd]
    mov  [rsi + 12], al
    inc  dword [rel uh_nd]
    call uh_arm
    mov  byte [rel uh_chid], 1
    lea  rsi, [rel uh_m_mouse]
    cmp  byte [rel uh_kind], 2
    je   .say
    lea  rax, [rel usb_key]              ; the console's keys come from here now
    mov  [rel sub_keysrc], rax
    lea  rsi, [rel uh_m_kbd]
    jmp  .say
.other:
    lea  rsi, [rel uh_m_other]
    jmp  .say
.fail:
    lea  rsi, [rel uh_m_fail]
.say:
    call sub_puts
    pop  rdi
    pop  rsi
    pop  rbx
    ret

; Each device keeps UH_NQ interrupt descriptors queued one after another, so
; the controller takes report after report by itself while this OS rests;
; a key pressed and let go between two looks is not lost. Descriptor k of
; device i at UH_ITD + i·64 + k·16, its report at UH_REP + i·256 + k·64.
; Record +13: the next one to look at (they finish in order), +6: the toggle
; the next one armed gets.
UH_NQ       equ 4                        ; (a qword read of +8 once made QEMU lose
                                         ;   every key with a queue; fixed, and
                                         ;   1, 2 and 4 all type in QEMU; the
                                         ;   X58 to confirm)

; uh_td: rsi = device, ecx = k → rdi = its descriptor, eax = its report
uh_td:
    movzx edi, byte [rsi + 12]
    shl  edi, 6
    lea  edi, [rdi + rcx*8]
    lea  edi, [rdi + rcx*8 + UH_ITD]
    movzx eax, byte [rsi + 12]
    shl  eax, 8
    shl  ecx, 6
    lea  eax, [rax + rcx + UH_REP]
    shr  ecx, 6
    ret

; uh_fill: rsi = device, ecx = k: its descriptor active, at the end of the
; queue (link: none), with the next toggle → rdi = it
uh_fill:
    push rax
    push rdx
    call uh_td
    mov  qword [rax], 0
    mov  [rdi + 12], eax
    mov  dword [rdi], 1
    movzx eax, byte [rsi + 5]
    dec  eax
    shl  eax, 21
    movzx edx, byte [rsi + 6]
    xor  byte [rsi + 6], 1
    shl  edx, 19
    or   eax, edx
    movzx edx, byte [rsi + 4]
    shl  edx, 15
    or   eax, edx
    movzx edx, byte [rsi + 2]
    shl  edx, 8
    or   eax, edx
    or   eax, 0x69                       ; IN
    mov  [rdi + 8], eax
    movzx eax, byte [rsi + 7]
    shl  eax, 26
    or   eax, (3 << 27) | (1 << 23)      ; three tries, active
    mov  [rdi + 4], eax
    pop  rdx
    pop  rax
    ret

; uh_arm: rsi = device: the whole queue built afresh from the toggle at +6
uh_arm:
    push rax
    push rcx
    push rdi
    push r8
    mov  eax, [rsi + 8]                  ; its queue head: empty while built
    mov  dword [rax + 4], 1
    mfence
    xor  r8d, r8d                        ; the one before
    xor  ecx, ecx
.l: call uh_fill
    test r8d, r8d
    jz   .f
    lea  eax, [rdi + 4]                  ; linked depth first
    mov  [r8], eax
.f: mov  r8d, edi
    inc  ecx
    cmp  ecx, UH_NQ
    jb   .l
    mov  byte [rsi + 13], 0
    mfence
    xor  ecx, ecx
    call uh_td
    mov  eax, [rsi + 8]
    mov  [rax + 4], edi
    pop  r8
    pop  rdi
    pop  rcx
    pop  rax
    ret

; uh_poll: from usb_poll: each device's finished descriptors, in order: a
; report to the face or the console (the same path as an xHCI's), then that
; descriptor armed again at the end of its queue
uh_poll:
    cmp  dword [rel uh_nd], 0
    je   .r
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    xor  r8d, r8d
.l: cmp  r8d, [rel uh_nd]
    jae  .x
    mov  esi, r8d
    shl  esi, 5
    lea  rax, [rel uh_dev]
    add  rsi, rax
    mov  edx, UH_NQ                      ; at most one round
.t: movzx ecx, byte [rsi + 13]
    call uh_td
    mov  eax, [rdi + 4]
    test eax, 1 << 23                    ; still waiting (NAKed)
    jnz  .n
    test eax, UH_ERR                     ; failed: the queue again, from
    jz   .ok                             ;   that one's toggle
    mov  eax, [rdi + 8]
    shr  eax, 19
    and  al, 1
    mov  [rsi + 6], al
    call uh_arm
    jmp  .n
.ok:and  eax, 0x7FF
    cmp  eax, 0x7FF                      ; nothing in it
    je   .re
    push r8
    push rdx
    push rdi
    push rsi
    mov  edi, [rdi + 12]
    cmp  byte [rsi + 3], 2
    je   .ms
    call xh_keys
    jmp  .d
.ms:call ms_report
.d: pop  rsi
    pop  rdi
    pop  rdx
    pop  r8
.re:movzx ecx, byte [rsi + 13]           ; armed again, the last in line
    call uh_fill
    mov  eax, ecx                        ; the one before it (now last but
    add  eax, UH_NQ - 1                  ;   one) points at it
    and  eax, UH_NQ - 1
    push rdi
    mov  ecx, eax
    call uh_td
    mov  rax, rdi
    pop  rdi
    lea  ecx, [rdi + 4]
    mov  [rax], ecx
    mfence
    mov  eax, [rsi + 8]                  ; the controller at the end of the
    test dword [rax + 4], 1              ;   queue already: start it here
    jz   .nx
    mov  [rax + 4], edi
.nx:movzx eax, byte [rsi + 13]
    inc  eax
    and  eax, UH_NQ - 1
    mov  [rsi + 13], al
    dec  edx
    jnz  .t
.n: inc  r8d
    jmp  .l
.x: pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
.r: ret

; uh_ctlx: rax = the 8-byte request (data, if any, IN to UH_DESC; ecx bytes),
; to uh_caddr on the controller uh_cio → eax = 0 when it went through. The
; controller runs for it (it may have been stopped: the cool form)
uh_ctlx:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov  [UH_SET], rax
    mov  r11d, ecx
    mov  r8d, ecx                        ; bytes still to come
    movzx r9d, byte [rel uh_cls]
    shl  r9d, 26
    or   r9d, (3 << 27) | (1 << 23)      ; three tries, active
    movzx ebx, byte [rel uh_caddr]       ; endpoint 0
    shl  ebx, 8
    mov  edi, UH_TD                      ; setup, toggle 0
    lea  eax, [rdi + 32]
    or   eax, 4
    mov  [rdi], eax
    mov  [rdi + 4], r9d
    mov  eax, (7 << 21) | 0x2D
    or   eax, ebx
    mov  [rdi + 8], eax
    mov  dword [rdi + 12], UH_SET
    add  edi, 32
    mov  edx, UH_DESC
    mov  esi, 1                          ; data: toggle 1, 0, 1, …
.dt:test r8d, r8d
    jz   .st
    cmp  edi, UH_TD + (UH_NTD - 1) * 32
    jae  .st
    movzx ecx, word [rel uh_cmps]
    cmp  ecx, r8d
    jbe  .dc
    mov  ecx, r8d
.dc:lea  eax, [rdi + 32]
    or   eax, 4
    mov  [rdi], eax
    mov  eax, r9d
    or   eax, 1 << 29                    ; a short packet stops the queue
    mov  [rdi + 4], eax
    lea  eax, [rcx - 1]
    shl  eax, 21
    mov  r10d, esi
    shl  r10d, 19
    or   eax, r10d
    or   eax, ebx
    or   eax, 0x69
    mov  [rdi + 8], eax
    mov  [rdi + 12], edx
    add  edx, ecx
    sub  r8d, ecx
    xor  esi, 1
    add  edi, 32
    jmp  .dt
.st:mov  dword [rdi], 1                  ; status, toggle 1: OUT after data
    mov  [rdi + 4], r9d                  ;   in, IN when there was none
    mov  eax, (0x7FF << 21) | (1 << 19) | 0xE1
    test r11d, r11d
    jnz  .so
    mov  eax, (0x7FF << 21) | (1 << 19) | 0x69
.so:or   eax, ebx
    mov  [rdi + 8], eax
    mov  dword [rdi + 12], 0
    mfence
    mov  ebx, [rel uh_cqh]
    UIN  0
    mov  r10d, eax                       ; how it was: put back after
    or   ax, 0x81
    mov  r8w, ax
    UOUT 0, r8w                          ; run
    mov  dword [rbx + 4], UH_TD          ; the chain on the control queue
    mov  r8d, 5000                       ; at most 5 s
.w: mov  eax, [rdi + 4]
    test eax, 1 << 23                    ; the status stage done: all done
    jz   .dn
    mov  esi, UH_TD
.sc:cmp  esi, edi
    jae  .z
    mov  eax, [rsi + 4]
    test eax, 1 << 23                    ; the first still waiting: in order
    jnz  .z
    test eax, UH_ERR
    jnz  .er
    mov  edx, [rsi + 8]                  ; finished short: on to the status
    shr  edx, 21
    inc  edx
    and  edx, 0x7FF
    and  eax, 0x7FF
    inc  eax
    and  eax, 0x7FF
    cmp  eax, edx
    jae  .sn
    mov  [rbx + 4], edi
    jmp  .z
.sn:add  esi, 32
    jmp  .sc
.z: mov  ecx, 1
    call xh_delay_ms
    dec  r8d
    jnz  .w
.er:mov  esi, 1
    jmp  .off
.dn:xor  esi, esi
    test eax, UH_ERR
    jz   .off
    mov  esi, 1
.off:
    mov  dword [rbx + 4], 1              ; the control queue empty again
    mfence
    test r10b, 1                         ; it was stopped: stopped again
    jnz  .ox
    UOUT 0, 0x80
.ox:mov  eax, esi
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

uh_m_boot:  db "[usb] the boot stick is not on an EHCI here: the EHCI left to the firmware",10,0
uh_m_ctl:   db "[usb] UHCI taken from the firmware: device ",0
uh_m_bad:   db "[usb] that UHCI has no I/O registers or did not come out of reset",10,0
uh_m_kbd:   db "[usb] full/low speed: a boot keyboard, read by this OS from now on",10,0
uh_m_mouse: db "[usb] full/low speed: a boot mouse, read by this OS from now on",10,0
uh_m_other: db "[usb] full/low speed: no boot keyboard or mouse (left alone)",10,0
uh_m_fail:  db "[usb] full/low speed: a device that did not answer",10,0
uh_m_sum:   db "[usb] UHCI: ",0
uh_m_sum2:  db " controllers, ",0
uh_m_sum3:  db " keyboards and mice; a controller with none on it stays stopped",10,0

HIRES uh_dev, UH_MAXD * UH_DEVSZ
HIRES uh_nc, 4
HIRES uh_nd, 4
HIRES uh_bdf, 4
HIRES uh_cqh, 4
HIRES uh_pqh, 4
HIRES uh_cio, 2
HIRES uh_cmps, 2
HIRES uh_caddr, 1
HIRES uh_cls, 1
HIRES uh_chid, 1
HIRES uh_next, 1
HIRES uh_kind, 1
HIRES uh_ifc, 1
HIRES uh_ep, 1
HIRES uh_emps, 1
