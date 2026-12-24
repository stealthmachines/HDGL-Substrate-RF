; face_nodes.asm — devices a face finds where it looks for them, all of them
; Omega nodes kept by the substrate (never the machine's chips):
;   - its CD drive: an ATAPI device on the second IDE channel (0x170-0x177,
;     0x376) whose disc is the ISO node already in substrate RAM
;   - its keyboard controller (0x60/0x64): answers the controller's own
;     commands; no keys yet
;   - its interrupt controllers (0x20/0x21, 0xA0/0xA1): the face's own masks
;     and vector bases, kept for when the substrate gives it interrupts
; Entry from tf_io: ebx = I/O exit qualification, edx = port, vx_g = the face's
; registers. Each node returns eax = 1 when the port is its own, 0 if not.
section .text

TFN_ISO     equ TF_ISO

; value written by an OUT, by size
%macro TFN_OUTVAL 0
    mov  eax, [rel vx_g]
%endmacro

; tfn_in: eax = value for an IN of the exit's size
tfn_in:
    mov  ecx, ebx
    and  ecx, 7
    cmp  ecx, 0
    jne  .w
    mov  [rel vx_g], al
    ret
.w: cmp  ecx, 1
    jne  .d
    mov  [rel vx_g], ax
    ret
.d: mov  [rel vx_g], eax
    mov  dword [rel vx_g + 4], 0
    ret

tfn_reset:                               ; every run: a fresh set of devices
    mov  word [rel tf_irq_pend], 0
    mov  byte [rel kb_cfg], 0x47
    mov  byte [rel kb_n], 0
    mov  byte [rel ms_n], 0
    mov  qword [rel tf_irq_given], 0
    mov  qword [rel tf_reflect], 0
    lea  rdi, [rel tfn_state]
    mov  ecx, tfn_state_end - tfn_state
    xor  eax, eax
    rep  stosb
    call at_sig
    mov  byte [rel at_stat], 0x50
    call ad_reset
    mov  byte [rel pic_mask], 0xFF
    mov  byte [rel pic_mask + 1], 0xFF
    ret

; ── dispatcher ───────────────────────────────────────────────────────────────
tf_nodes:
    test ebx, 0x10
    jnz  .str
    cmp  edx, 0x60
    je   kb_io
    cmp  edx, 0x64
    je   kb_io
    cmp  edx, 0x20
    je   pic_io
    cmp  edx, 0x21
    je   pic_io
    cmp  edx, 0xA0
    je   pic_io
    cmp  edx, 0xA1
    je   pic_io
    cmp  edx, 0x376
    je   at_io
    cmp  edx, 0xCF8                      ; its PCI configuration space
    jb   .p1
    cmp  edx, 0xCFF
    jbe  pci_io
.p1:
    cmp  edx, 0x3F6                      ; its hard disk C: (face_disk.asm)
    je   ad_io
    cmp  edx, 0x3F8                      ; its first serial port
    jb   .s1
    cmp  edx, 0x3FF
    jbe  com_io
.s1:
    cmp  edx, 0x1F0
    jb   .cd
    cmp  edx, 0x1F7
    jbe  ad_io
.cd:cmp  edx, 0x170
    jb   .no
    cmp  edx, 0x177
    jbe  at_io
.no:xor  eax, eax
    ret
.str:
    cmp  edx, 0x170
    je   at_str
    cmp  edx, 0x1F0
    je   ad_str
    xor  eax, eax
    ret

; ── serial port (COM1, 0x3F8..0x3FF) ───────────────────────────────────────
; Always ready to send, nothing received. What it sends goes out on the
; machine's own first serial port, when it has one (Linux's console=ttyS0
; shows there); boot loaders that write to it (Alpine's ISOLINUX: SERIAL 0)
; wait for "ready" before each byte. Its sender is empty again at once, and
; says so as a real one does: with the sender-empty interrupt enabled (IER
; bit 1) and OUT2 on, IRQ 4, and IIR 2 until IIR is read or a byte is sent
; (Linux's ttyS0 sends a program's words only on that interrupt).
com_kick:                                ; the line, when its interrupt is let out
    cmp  byte [rel com_reg + 7], 0
    je   .x
    test byte [rel com_reg + 2], 2
    jz   .x
    test byte [rel com_reg + 4], 8
    jz   .x
    or   word [rel tf_irq_pend], 0x10
.x: ret
com_empty:                               ; the sender is empty (again)
    mov  byte [rel com_reg + 7], 1
    jmp  com_kick
com_io:
    lea  rsi, [rel com_reg]              ; its registers: 0 DLL 1 DLM 2 IER 3 LCR
    mov  ecx, edx                        ;   4 MCR 5 SCR 6 FCR
    sub  ecx, 0x3F8                      ; 0..7
    test ebx, 8
    jz   .wr
    xor  eax, eax
    test byte [rsi + 3], 0x80            ; divisor latch open: 0, 1 are its divisor
    jz   .r0
    cmp  ecx, 1
    ja   .r0
    mov  al, [rsi + rcx]
    jmp  .r
.r0:cmp  ecx, 1
    jne  .r2
    mov  al, [rsi + 2]                   ; IER
.r2:cmp  ecx, 2
    jne  .r3
    mov  al, 1                           ; IIR: nothing pending (C0: FIFOs on)
    cmp  byte [rsi + 7], 0               ; or the sender empty (2), told once
    je   .ri
    test byte [rsi + 2], 2
    jz   .ri
    mov  al, 2
    mov  byte [rsi + 7], 0
.ri:test byte [rsi + 6], 1
    jz   .r
    or   al, 0xC0
.r3:cmp  ecx, 3
    jne  .r4
    mov  al, [rsi + 3]
.r4:cmp  ecx, 4
    jne  .r5
    mov  al, [rsi + 4]
.r5:cmp  ecx, 5
    jne  .r6
    mov  al, 0x60                        ; LSR: sender empty, nothing received
.r6:cmp  ecx, 6
    jne  .r7
    mov  al, 0xB0                        ; MSR: carrier, set ready, clear to send
    test byte [rsi + 4], 0x10            ; loopback: its own control lines back
    jz   .r
    movzx edx, byte [rsi + 4]
    xor  eax, eax
    test dl, 1
    jz   .l1
    or   al, 0x20
.l1:test dl, 2
    jz   .l2
    or   al, 0x10
.l2:test dl, 4
    jz   .l3
    or   al, 0x40
.l3:test dl, 8
    jz   .r
    or   al, 0x80
.r7:cmp  ecx, 7
    jne  .r
    mov  al, [rsi + 5]                   ; scratch
.r: call tfn_in
    mov  eax, 1
    ret
.wr:TFN_OUTVAL
    lea  rsi, [rel com_reg]
    test byte [rsi + 3], 0x80
    jz   .w0
    cmp  ecx, 1
    ja   .w0
    mov  [rsi + rcx], al                 ; the divisor
    jmp  .x
.w0:cmp  ecx, 0
    je   .tx
    cmp  ecx, 1
    jne  .w2
    mov  [rsi + 2], al
    test al, 2                           ; sender-empty interrupt on: it is empty
    jz   .x
    call com_empty
    jmp  .x
.w2:cmp  ecx, 2
    jne  .w3
    mov  [rsi + 6], al                   ; FCR
    jmp  .x
.w3:cmp  ecx, 3
    jne  .w4
    mov  [rsi + 3], al
    jmp  .x
.w4:cmp  ecx, 4
    jne  .w7
    mov  [rsi + 4], al
    call com_kick
    jmp  .x
.w7:cmp  ecx, 7
    jne  .x
    mov  [rsi + 5], al
    jmp  .x
.tx:test byte [rsi + 4], 0x10            ; (loopback: it stays inside)
    jnz  .te
    push rcx                             ; out on this OS's own serial line
    push rdx                             ;   (the runtime's COM writer)
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
%ifndef NO_OVERLORD
    cmp  byte [rel ov_eye + 4], 0        ; the eye open (only at this keyboard):
    je   .ne                             ;   the line kept in its ring as well
    mov  ecx, [rel ov_eye]
    and  ecx, OV_EYEN - 1
    lea  rdx, [rel ov_eye + 8]
    mov  [rdx + rcx], al
    inc  dword [rel ov_eye]
.ne:
    cmp  byte [rel ov_busy], 0           ; a line from the hatch running: the
    je   .sl1                            ;   face's serial goes to this screen
    call [rel ov_saved_putc]             ;   only, never into the hatch's reply
    jmp  .sl2
.sl1:
%endif
    call [rel io_putc]
%ifndef NO_OVERLORD
.sl2:
%endif
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
.te:call com_empty                       ; sent: empty again
.x: mov  eax, 1
    ret

; ── keyboard controller ─────────────────────────────────────────────────────
kb_push:                                 ; al → the keyboard's queue (a typed
    movzx ecx, byte [rel kb_n]           ;   line at a boot prompt fits)
    cmp  ecx, 128
    jae  .x
    lea  rsi, [rel kb_q]
    mov  [rsi + rcx], al
    inc  byte [rel kb_n]
.x: ret

ms_push:                                 ; al → the mouse's queue: only while its
    test byte [rel kb_cfg], 0x20         ; controller has the mouse port on and
    jnz  .x                              ; its own OS runs its controllers
    cmp  byte [rel pic_base], 0x20
    jb   .x
    movzx ecx, byte [rel ms_n]
    cmp  ecx, 16
    jae  .x
    lea  rsi, [rel ms_q]
    mov  [rsi + rcx], al
    inc  byte [rel ms_n]
.x: ret

; kb_pop: the keyboard's bytes first, then the mouse's → al (ah = 1: mouse)
kb_pop:
    push rdx
    push r8
    lea  rsi, [rel kb_q]
    lea  rdx, [rel kb_n]
    xor  ah, ah
    cmp  byte [rdx], 0
    jne  .t
    lea  rsi, [rel ms_q]
    lea  rdx, [rel ms_n]
    mov  ah, 1
.t: mov  al, [rsi]
    movzx r8d, byte [rdx]                ; as many as it holds
    push r9
    mov  r9d, r8d
    xor  ecx, ecx
.s: inc  ecx
    cmp  ecx, r9d
    jae  .d0
    mov  r8b, [rsi + rcx]
    mov  [rsi + rcx - 1], r8b
    jmp  .s
.d0:pop  r9
    dec  byte [rdx]
    pop  r8
    pop  rdx
    ret

; tf_phys: the machine's own keyboard and mouse, given to the face while it
; runs (the 8042, or the firmware's USB legacy emulation of it). Scroll Lock
; gives the keyboard back to this OS (tf_stop = 1).
tf_phys:
    mov  byte [rel hw_who], HW_FACE      ; touching it for the face's user
    call .t
    mov  byte [rel hw_who], HW_LATTICE
    ret
.t: HWIN al, 0x64
    test al, 1
    jz   .x
    mov  ah, al
    HWIN al, 0x60
    test ah, 0x20
    jnz  .m
    cmp  al, 0x46                        ; Scroll Lock down: leave the face
    je   .sl
    cmp  al, 0x58                        ; F12 down: leave it, and the console's
    jne  .k                              ;   picture
    mov  byte [rel tf_f12], 1
.sl:mov  byte [rel tf_stop], 1
    ret
.k: cmp  al, 0xC6                        ; its release: dropped
    je   .x
    call kb_push
    or   word [rel tf_irq_pend], 2
    ret
.m: call ms_push
    or   word [rel tf_irq_pend], 0x1000  ; its mouse line, IRQ 12
.x: ret

; tf_phys_on: the machine's mouse streams (aux enabled, default 3-byte packets)
tf_phys_on:
    mov  byte [rel hw_who], HW_FACE
    call .on
    mov  byte [rel hw_who], HW_LATTICE
    ret
.on:
    call .w
    mov  al, 0xA8                        ; enable aux
    HWOUT 0x64, al
    call .w
    mov  al, 0xD4
    HWOUT 0x64, al
    call .w
    mov  al, 0xF4                        ; mouse: data reporting on
    HWOUT 0x60, al
    mov  ecx, 200000                     ; its ack, dropped
.a:
    HWIN al, 0x64
    test al, 1
    jz   .an
    HWIN al, 0x60
    ret
.an:loop .a
    ret
.w: mov  ecx, 100000
.wl:
    HWIN al, 0x64
    test al, 2
    jz   .wx
    loop .wl
.wx:ret

kb_io:
    test ebx, 8
    jz   .wr
    cmp  edx, 0x64
    jne  .rd60
    mov  al, 0x1C                        ; system flag, last write was a command, unlocked
    cmp  byte [rel kb_n], 0
    jne  .kf
    cmp  byte [rel ms_n], 0
    je   .s
    or   al, 0x21                        ; output buffer full, the mouse's byte
    jmp  .s
.kf:or   al, 1                           ; output buffer full
.s: jmp  .ret
.rd60:
    xor  eax, eax
    mov  cl, [rel kb_n]
    or   cl, [rel ms_n]
    jz   .ret
    call kb_pop
    cmp  byte [rel kb_n], 0              ; more waiting: its line again
    je   .im
    or   word [rel tf_irq_pend], 2
.im:cmp  byte [rel ms_n], 0
    je   .ret
    or   word [rel tf_irq_pend], 0x1000
.ret:
    movzx eax, al
    call tfn_in
    mov  eax, 1
    ret
.wr:
    TFN_OUTVAL
    cmp  edx, 0x64
    jne  .w60
    mov  byte [rel kb_cmd], 0
    cmp  al, 0x20                        ; read the controller's config byte
    jne  .c1
    mov  al, [rel kb_cfg]
    call kb_push
    jmp  .ok
.c1:cmp  al, 0xAA                        ; self test passed
    jne  .c2
    mov  al, 0x55
    call kb_push
    jmp  .ok
.c2:cmp  al, 0xAB                        ; port test passed
    je   .pt
    cmp  al, 0xA9                        ; mouse port test passed
    jne  .c3
.pt:
    xor  eax, eax
    call kb_push
    jmp  .ok
.c3:cmp  al, 0x60                        ; next byte on 0x60 is the config byte
    je   .arg
    cmp  al, 0xD4                        ; next byte on 0x60 goes to the mouse
    je   .arg
    cmp  al, 0xD1
    je   .arg
    jmp  .ok
.arg:
    mov  [rel kb_cmd], al
    jmp  .ok
.w60:
    mov  cl, [rel kb_cmd]
    mov  byte [rel kb_cmd], 0
    cmp  cl, 0x60
    jne  .n60
    mov  [rel kb_cfg], al
    jmp  .ok
.n60:
    cmp  cl, 0xD1
    je   .ok
    cmp  cl, 0xD4
    je   .ms
    push rax
    mov  al, 0xFA                        ; keyboard acknowledges
    call kb_push
    pop  rax
    cmp  al, 0xFF                        ; reset: passed
    jne  .k2
    mov  al, 0xAA
    call kb_push
    jmp  .ok
.k2:cmp  al, 0xF2                        ; identify: MF2 keyboard
    jne  .ok
    mov  al, 0xAB
    call kb_push
    mov  al, 0x83
    call kb_push
    jmp  .ok
.ms:                                     ; a byte for its mouse: a standard
    push rax                             ; PS/2 mouse answers (the machine's
    mov  al, 0xFA                        ; own mouse streams 3-byte packets)
    call ms_push
    pop  rax
    cmp  al, 0xFF                        ; reset: passed, id 0
    jne  .m2
    mov  al, 0xAA
    call ms_push
    xor  eax, eax
    call ms_push
    jmp  .mi
.m2:cmp  al, 0xF2                        ; identify: id 0
    jne  .m3
    xor  eax, eax
    call ms_push
    jmp  .mi
.m3:cmp  al, 0xE9                        ; status: 3 bytes
    jne  .mi
    xor  eax, eax
    call ms_push
    mov  al, 2
    call ms_push
    mov  al, 100
    call ms_push
.mi:or   word [rel tf_irq_pend], 0x1000
.ok:mov  eax, 1
    ret

; ── interrupt controllers ───────────────────────────────────────────────────
pic_io:
    xor  ecx, ecx
    cmp  edx, 0xA0
    jb   .m
    mov  ecx, 1                          ; second controller
.m: lea  rsi, [rel pic_mask]
    test ebx, 8
    jz   .wr
    xor  eax, eax
    mov  al, [rsi + rcx]                 ; mask
    test edx, 1
    jnz  .r
    lea  rsi, [rel pic_isr]              ; the command port: what it is serving
    mov  al, [rsi + rcx]                 ;   (Linux reads it to tell a real IRQ 7
.r: call tfn_in                          ;   or 15 from a spurious one)
    mov  eax, 1
    ret
.wr:
    TFN_OUTVAL
    lea  rdi, [rel pic_step]
    test edx, 1
    jnz  .data
    test al, 0x18                        ; OCW2 (an end of interrupt): served
    jnz  .i1
    test al, 0x20
    jz   .ok
    lea  rsi, [rel pic_isr]
    mov  byte [rsi + rcx], 0
    jmp  .ok
.i1:test al, 0x10                        ; ICW1: an initialisation starts
    jz   .ok
    and  al, 1
    mov  [rel pic_icw4 + rcx], al
    mov  byte [rdi + rcx], 2
    jmp  .ok
.data:
    mov  dl, [rdi + rcx]
    cmp  dl, 2
    jne  .s3
    lea  rsi, [rel pic_base]
    mov  [rsi + rcx], al                 ; ICW2: its vector base
    mov  byte [rdi + rcx], 3
    jmp  .ok
.s3:cmp  dl, 3
    jne  .s4
    mov  byte [rdi + rcx], 0
    lea  rsi, [rel pic_icw4]
    cmp  byte [rsi + rcx], 0
    je   .ok
    mov  byte [rdi + rcx], 4
    jmp  .ok
.s4:cmp  dl, 4
    jne  .mask
    mov  byte [rdi + rcx], 0
    jmp  .ok
.mask:
    mov  [rsi + rcx], al
.ok:mov  eax, 1
    ret

; ── PCI configuration (0xCF8 address, 0xCFC-0xCFF data) ─────────────────────
; Two devices, so a face that looks for its disks through PCI (Linux) finds
; them where they already are: 00:00.0 a host bridge (8086:1237), 00:01.0 an
; IDE controller (8086:7010) in legacy mode, its two channels the face's C:
; (0x1F0) and CD (0x170), both decodes on. Writes are taken and forgotten.
pci_io:
    test ebx, 8
    jnz  .in
    cmp  edx, 0xCF8                      ; OUT
    jne  .ok
    mov  ecx, ebx
    and  ecx, 7
    cmp  ecx, 3
    jne  .ok
    TFN_OUTVAL
    mov  [rel pci_addr], eax
.ok:mov  eax, 1
    ret
.in:cmp  edx, 0xCF8
    jne  .dat
    mov  eax, [rel pci_addr]
    jmp  .r
.dat:
    push r8
    call .look
    pop  r8
    jmp  .r
.look:
    mov  eax, [rel pci_addr]
    or   eax, eax                        ; enable bit set?
    jns  .none
    mov  ecx, eax
    and  ecx, 0xFC                       ; register
    shr  eax, 8
    and  eax, 0xFFFF                     ; bus, device, function
    lea  rsi, [rel pci_hb]
    xor  r8d, r8d
    test eax, eax                        ; 00:00.0
    jz   .dev
    lea  rsi, [rel pci_ide]
    inc  r8d
    cmp  eax, 0x0008                     ; 00:01.0
    jne  .none
.dev:
    cmp  ecx, 0x40                       ; past what is kept: zeros
    jb   .t
    xor  eax, eax
    test r8d, r8d                        ; (the IDE timing registers: decode on)
    jz   .sh
    cmp  ecx, 0x40
    jne  .sh
    mov  eax, 0x80008000
    jmp  .sh
.t: mov  eax, ecx
    shr  eax, 2
    cmp  eax, 4                          ; registers 0x00-0x0C kept, the rest 0
    jae  .z
    mov  eax, [rsi + rcx]
    jmp  .sh
.z: xor  eax, eax
    cmp  ecx, 0x3C
    jne  .sh
    mov  eax, [rsi + 16]
    jmp  .sh
.none:
    or   eax, -1
.sh:mov  ecx, edx                        ; the byte asked for within the dword
    and  ecx, 3
    shl  ecx, 3
    shr  eax, cl
    ret
.r: call tfn_in
    mov  eax, 1
    ret
pci_hb:  dd 0x12378086, 0x00000006, 0x06000002, 0x00000000, 0x00000000
pci_ide: dd 0x70108086, 0x02800005, 0x01018000, 0x00000000, 0x0000010E

; ── CD drive: ATAPI on the second channel, the disc = the ISO node ──────────
at_sig:                                  ; the ATAPI signature (and diagnostics
    mov  byte [rel at_err], 1            ;   passed, as after any reset)
    mov  byte [rel at_cnt], 1
    mov  byte [rel at_lba0], 1
    mov  byte [rel at_lba1], 0x14
    mov  byte [rel at_lba2], 0xEB
    ret

at_unit1:                                ; ZF = 0 when unit 1 is selected (nothing there)
    test byte [rel at_dev], 0x10
    ret

at_irq:                                  ; the CD's line, IRQ 15 (unless the face
    test byte [rel at_ctl], 2            ;   turned it off with nIEN)
    jnz  .x
    or   word [rel tf_irq_pend], 0x8000
.x: ret

at_done:                                 ; command complete
    call at_irq
    mov  byte [rel at_stat], 0x50
    mov  byte [rel at_cnt], 3            ; I/O + C/D: status phase
    mov  byte [rel at_mode], 0
    ret

at_fail:                                 ; command aborted (sense: illegal request)
    call at_irq
    mov  byte [rel at_stat], 0x51
    mov  byte [rel at_err], 0x54
    mov  byte [rel at_cnt], 3
    mov  byte [rel at_mode], 0
    ret

at_chunk_start:                          ; next DRQ block of the data phase
    mov  eax, [rel at_left]
    cmp  eax, [rel at_limit]
    jbe  .c
    mov  eax, [rel at_limit]
.c: mov  [rel at_chunk], eax
    mov  [rel at_lba1], al
    mov  [rel at_lba2], ah
    call at_irq
    mov  byte [rel at_cnt], 2            ; I/O: data to the face
    mov  byte [rel at_stat], 0x58
    mov  byte [rel at_mode], 2
    ret

at_data:                                 ; rsi = source, ecx = bytes → data phase
    mov  [rel at_src], rsi
    mov  [rel at_left], ecx
    test ecx, ecx
    jz   at_done
    jmp  at_chunk_start

at_take:                                 ; → al = next data byte (0 when none)
    xor  eax, eax
    cmp  byte [rel at_mode], 2
    jne  .x
    mov  rsi, [rel at_src]
    mov  al, [rsi]
    inc  qword [rel at_src]
    dec  dword [rel at_left]
    dec  dword [rel at_chunk]
    jnz  .x
    push rax
    cmp  dword [rel at_left], 0
    je   .end
    call at_chunk_start
    pop  rax
    ret
.end:
    call at_done
    pop  rax
.x: ret

at_put:                                  ; al = byte of the 12-byte packet
    cmp  byte [rel at_mode], 1
    jne  .x
    mov  ecx, [rel at_pktn]
    lea  rsi, [rel at_pkt]
    mov  [rsi + rcx], al
    inc  ecx
    mov  [rel at_pktn], ecx
    cmp  ecx, 12
    jb   .x
    call at_packet
.x: ret

at_be32:                                 ; rsi → eax big-endian dword at [rsi]
    mov  eax, [rsi]
    bswap eax
    ret

at_packet:
    lea  rsi, [rel at_pkt]
    movzx eax, byte [rsi]
    cmp  al, 0x28
    je   .rd10
    cmp  al, 0xA8
    je   .rd12
    cmp  al, 0x25
    je   .cap
    cmp  al, 0x12
    je   .inq
    cmp  al, 0x03
    je   .sense
    cmp  al, 0x43
    je   .toc
    cmp  al, 0x46
    je   .conf
    cmp  al, 0x5A
    je   .mode
    cmp  al, 0x00
    je   at_done
    cmp  al, 0x1B
    je   at_done
    cmp  al, 0x1E
    je   at_done
    cmp  al, 0x2B
    je   at_done
    cmp  al, 0xBB
    je   at_done
    jmp  at_fail
.rd10:
    movzx ecx, word [rsi + 7]
    xchg cl, ch
    jmp  .rd
.rd12:
    mov  ecx, [rsi + 6]
    bswap ecx
.rd:
    lea  rsi, [rsi + 2]
    call at_be32                         ; eax = first block
    mov  edx, [rel tf_iso_sec]
    shr  edx, 2                          ; blocks on the disc
    mov  r8d, eax
    add  r8d, ecx
    jc   at_fail
    cmp  r8d, edx
    ja   at_fail
    shl  rax, 11
    lea  rsi, [rax + TFN_ISO]
    shl  ecx, 11
    jmp  at_data
.cap:
    lea  rdi, [rel at_buf]
    mov  eax, [rel tf_iso_sec]
    shr  eax, 2
    dec  eax
    bswap eax
    mov  [rdi], eax
    mov  dword [rdi + 4], 0x00080000     ; 2048, big-endian
    mov  rsi, rdi
    mov  ecx, 8
    jmp  at_data
.inq:
    lea  rdi, [rel at_buf]
    lea  rsi, [rel at_inq]
    mov  ecx, 36
    rep  movsb
    movzx ecx, byte [rel at_pkt + 4]
    cmp  ecx, 36
    jbe  .q
    mov  ecx, 36
.q: lea  rsi, [rel at_buf]
    jmp  at_data
.sense:
    lea  rdi, [rel at_buf]
    xor  eax, eax
    mov  ecx, 18
    rep  stosb
    mov  byte [rel at_buf], 0x70
    mov  byte [rel at_buf + 7], 10
    movzx ecx, byte [rel at_pkt + 4]
    cmp  ecx, 18
    jbe  .q
    mov  ecx, 18
    jmp  .q
.toc:                                    ; one data track from block 0
    lea  rdi, [rel at_buf]
    mov  dword [rdi], 0x01010A00         ; length 10, first 1, last 1
    mov  dword [rdi + 4], 0x00011400     ; reserved, ADR/control 0x14, track 1, reserved
    mov  dword [rdi + 8], 0
    mov  ecx, 12
.alloc:                                  ; ecx = what we have; allocation length in pkt 7..8
    movzx eax, word [rel at_pkt + 7]
    xchg al, ah
    cmp  ecx, eax
    jbe  .q
    mov  ecx, eax
    jmp  .q
.conf:                                   ; current profile: CD-ROM
    lea  rdi, [rel at_buf]
    mov  dword [rdi], 0x04000000         ; data length 4 (big-endian)
    mov  dword [rdi + 4], 0x08000000     ; reserved, profile 0x0008
    mov  ecx, 8
    jmp  .alloc
.mode:
    lea  rdi, [rel at_buf]
    mov  dword [rdi], 0x06000000         ; mode data length 6
    mov  dword [rdi + 4], 0
    mov  ecx, 8
    jmp  .alloc

at_identify:                             ; IDENTIFY PACKET DEVICE → 512 bytes
    lea  rdi, [rel at_buf]
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    lea  rdi, [rel at_buf]
    mov  word [rdi], 0x8580              ; ATAPI, CD/DVD, removable, 12-byte packets
    mov  word [rdi + 49*2], 0x0200       ; LBA
    mov  word [rdi + 53*2], 0x0006
    lea  rsi, [rel at_model]             ; model, words 27..46, ATA byte order
    lea  rdi, [rel at_buf + 27*2]
    mov  ecx, 20
.m: mov  ax, [rsi]
    xchg al, ah
    mov  [rdi], ax
    add  rsi, 2
    add  rdi, 2
    loop .m
    lea  rsi, [rel at_buf]
    mov  dword [rel at_limit], 512
    mov  ecx, 512
    call at_data
    mov  byte [rel at_cnt], 1
    ret

at_command:                              ; al = command
    mov  byte [rel at_err], 0
    cmp  al, 0xA0
    je   .pkt
    cmp  al, 0xA1
    je   at_identify
    cmp  al, 0xEC                        ; ATA IDENTIFY: not for a packet device
    je   .abort_sig
    cmp  al, 0x08
    je   .reset
    cmp  al, 0xEF
    je   at_done
    cmp  al, 0x91
    je   at_done
    cmp  al, 0xE0
    jae  .idle
    jmp  .abort
.idle:
    jmp  at_done
.pkt:
    movzx eax, byte [rel at_lba1]
    mov  ah, [rel at_lba2]
    and  eax, 0xFFFE
    jnz  .l
    mov  eax, 0xFFFE
.l: mov  [rel at_limit], eax
    mov  dword [rel at_pktn], 0
    mov  byte [rel at_mode], 1
    mov  byte [rel at_cnt], 1            ; C/D: send the packet
    mov  byte [rel at_stat], 0x58
    ret
.abort_sig:
    call at_sig
.abort:
    mov  byte [rel at_err], 0x04
    mov  byte [rel at_stat], 0x51
    mov  byte [rel at_mode], 0
    ret
.reset:
    call at_sig
    mov  byte [rel at_err], 1
    mov  byte [rel at_stat], 0x50
    mov  byte [rel at_mode], 0
    ret

at_io:
    lea  rdi, [rel at_regs]
    test ebx, 8
    jz   .wr
    ; reads
    cmp  edx, 0x376
    je   .stat
    mov  ecx, edx
    sub  ecx, 0x170
    cmp  ecx, 6
    je   .dev
    call at_unit1
    jnz  .u1
    cmp  ecx, 0
    je   .data
    cmp  ecx, 7
    je   .stat
    movzx eax, byte [rdi + rcx]          ; err / cnt / lba0..2
    jmp  .ret
.u1:cmp  ecx, 7
    je   .nost
    jmp  .none
.dev:
    movzx eax, byte [rel at_dev]
    or   al, 0xA0
    jmp  .ret
.stat:
    call at_unit1
    jnz  .nost
    movzx eax, byte [rel at_stat]
    jmp  .ret
.nost:                                   ; the slave is not there: the master
    xor  eax, eax                        ;   answers for it with 0 (ATA), so a BSY
    jmp  .ret                            ;   poll with the slave selected ends (0xFF
.none:                                   ;   kept TempleOS polling 0x177 forever
    mov  eax, 0xFFFFFFFF                 ;   after a CD reset; gate8f did C:'s)
    jmp  .ret
.data:
    mov  ecx, ebx
    and  ecx, 7
    inc  ecx                             ; bytes in this read
    xor  edx, edx
    push rbx
    mov  ebx, ecx
    xor  r8d, r8d
.db:call at_take
    movzx eax, al
    mov  ecx, r8d
    shl  eax, cl
    or   edx, eax
    add  r8d, 8
    dec  ebx
    jnz  .db
    pop  rbx
    mov  eax, edx
.ret:
    call tfn_in
    mov  eax, 1
    ret
.wr:
    TFN_OUTVAL
    cmp  edx, 0x376
    jne  .w1
    mov  [rel at_ctl], al
    test al, 4                           ; software reset
    jz   .ok
    call at_sig
    mov  byte [rel at_stat], 0x50
    mov  byte [rel at_mode], 0
    jmp  .ok
.w1:mov  ecx, edx
    sub  ecx, 0x170
    cmp  ecx, 0
    je   .wdata
    cmp  ecx, 7
    je   .cmd
    cmp  ecx, 6
    je   .wdev
    mov  [rdi + rcx], al                 ; feat / cnt / lba0..2
    jmp  .ok
.wdev:
    mov  [rel at_dev], al
    jmp  .ok
.cmd:
    call at_unit1
    jnz  .ok
    call at_command
    jmp  .ok
.wdata:
    call at_unit1
    jnz  .ok
    mov  ecx, ebx
    and  ecx, 7
    inc  ecx
    mov  edx, eax
.wb:push rcx
    push rdx
    mov  al, dl
    call at_put
    pop  rdx
    pop  rcx
    shr  edx, 8
    dec  ecx
    jnz  .wb
.ok:mov  eax, 1
    ret

; string I/O on the data port (rep insw / outsw): the face's buffer is at its
; own address (TempleOS maps its memory 1:1, so linear = face-physical)
at_str:
    call at_unit1
    jnz  .skip
    mov  ecx, ebx
    and  ecx, 7
    inc  ecx                             ; element size
    mov  r9d, ecx
    mov  r10d, 1
    test ebx, 0x20                       ; rep: count in RCX
    jz   .one
    mov  r10, [rel vx_g + 8]
.one:
    test ebx, 8
    jz   .outs
    mov  r11, [rel vx_g + 56]            ; RDI
.il:test r10, r10
    jz   .ifin
    mov  ecx, r9d
.ib:push rcx
    call at_take
    call at_gst
    pop  rcx
    jc   .ifin
    inc  r11
    loop .ib
    dec  r10
    jmp  .il
.ifin:
    mov  [rel vx_g + 56], r11
    jmp  .cnt
.outs:
    mov  r11, [rel vx_g + 48]            ; RSI
.ol:test r10, r10
    jz   .ofin
    mov  ecx, r9d
.ob:push rcx
    call at_gld
    jc   .of2
    call at_put
    pop  rcx
    inc  r11
    loop .ob
    dec  r10
    jmp  .ol
    jmp  .ofin
.of2:pop rcx
.ofin:
    mov  [rel vx_g + 48], r11
.cnt:
    test ebx, 0x20
    jz   .skip
    mov  [rel vx_g + 8], r10             ; what's left of RCX (0 when all moved)
.skip:
    mov  eax, 1
    ret

; at_gst / at_gld: al to / from the face's byte at r11, which is a linear
; address when the stepper runs it with paging on (Linux: rep insw into its
; own virtual buffer), face-physical otherwise (TempleOS maps 1:1). CF = no.
at_gst:
    push rax
    mov  dl, 1
    call at_gaddr
    jc   .x
    mov  rdx, rax
    pop  rax
    mov  [rdx], al
    clc
    ret
.x: pop  rax
    stc
    ret
at_gld:
    push rdx
    xor  edx, edx
    call at_gaddr
    pop  rdx
    jc   .x
    mov  al, [rax]
    clc
.x: ret
at_gaddr:                                ; → rax = host address of r11
    cmp  dword [rel fs_body + FB_BACK], FB_GX
    jne  .ph
    test byte [rel gx_cr0 + 3], 0x80
    jz   .ph
    mov  rax, r11                        ; (dl = 1 for a write)
    jmp  gx_xlat
.ph:cmp  r11, TF_GSIZE
    jae  .no
    lea  rax, [r11 + TF_GRAM]
    clc
    ret
.no:stc
    ret

at_inq:   db 5, 0x80, 0, 0x21, 31, 0, 0, 0
          db "HDGL    "
          db "Substrate faceCD"
          db "1.0 "
at_model: db "HDGL Substrate face CD                  "

section .bss
tfn_state:
pci_addr: resd 1
at_regs:                                 ; indexed by port - 0x170 (1..5 used)
at_x0:    resb 1
at_err:   resb 1
at_cnt:   resb 1
at_lba0:  resb 1
at_lba1:  resb 1
at_lba2:  resb 1
at_dev:   resb 1
at_stat:  resb 1
at_ctl:   resb 1
at_mode:  resb 1
at_pkt:   resb 16
alignb 8
at_pktn:  resd 1
at_limit: resd 1
at_left:  resd 1
at_chunk: resd 1
at_src:   resq 1
kb_kick:  resd 1
ms_q:     resb 16
tf_kshift: resb 1
tf_kshs:  resb 1
com_reg:  resb 8
ms_n:     resb 1
kb_cfg:   resb 1
tf_stop:  resb 1
kb_n:     resb 1
kb_cmd:   resb 1
pic_mask: resb 2
pic_base: resb 2
pic_step: resb 2
pic_isr:  resb 2
pic_icw4: resb 2
tfn_state_end:
section .text

; ── the face's own interrupts, given in face time ────────────────────────────
; Lines wait in tf_irq_pend (bit n = IRQ n of its interrupt controllers) and are
; given only as the face's own controllers allow: its masks, its vector bases,
; its IF and interrupt shadow. The machine's interrupts never reach it.
tf_inject:
    mov  edx, 0x4016
    GVR  rax
    bt   eax, 31
    jc   .ret                            ; an event is already on its way in
    call .ready                          ; eax = deliverable lines
    test eax, eax
    jz   .nowin
    mov  edx, 0x6820
    GVR  r8
    bt   r8d, 9                          ; its IF
    jnc  .win
    mov  edx, 0x4824
    GVR  r8
    test r8d, 3                          ; STI / MOV SS shadow
    jnz  .win
    bsf  ecx, eax
    cmp  ecx, 8
    jae  .sl
    movzx eax, byte [rel pic_base]
    add  eax, ecx
    jmp  .v
.sl:movzx eax, byte [rel pic_base + 1]
    lea  eax, [rax + rcx - 8]
.v: or   eax, 0x80000000                 ; external interrupt, valid
    mov  edx, 0x4016
    GVW  rax
    movzx eax, word [rel tf_irq_pend]
    btr  eax, ecx
    mov  [rel tf_irq_pend], ax
    movzx eax, word [rel pic_isr]        ; now being served (until its EOI)
    bts  eax, ecx
    cmp  ecx, 8
    jb   .is
    bts  eax, 2                          ; (the cascade, on the first)
.is:mov  [rel pic_isr], ax
    inc  qword [rel tf_irq_given]
    call .ready
    test eax, eax
    jnz  .win                            ; more waiting: exit when it can take the next
.nowin:
    mov  edx, 0x4002
    GVR  rax
    btr  eax, 2
    GVW  rax
.ret:
    ret
.win:
    mov  edx, 0x4002
    GVR  rax
    bts  eax, 2                          ; interrupt-window exiting
    GVW  rax
    ret
.ready:                                  ; → eax = pending lines its controllers let through
    xor  eax, eax
    cmp  byte [rel pic_base], 0
    je   .rx
    cmp  word [rel pic_step], 0
    jne  .rx
    movzx ecx, byte [rel pic_mask]
    movzx edx, byte [rel pic_mask + 1]
    shl  edx, 8
    or   ecx, edx
    test ecx, 4                          ; cascade masked: the second controller is silent
    jz   .c
    or   ecx, 0xFF00
.c: not  ecx
    movzx eax, word [rel tf_irq_pend]
    and  eax, ecx
.rx:ret

; an exit cut the delivery of an event short: hand it in again on the next entry
tf_idtv:
    mov  edx, 0x4408
    GVR  rax
    bt   eax, 31
    jnc  .x
    and  eax, 0x80000FFF
    mov  r8, rax
    bt   eax, 11
    jnc  .ne
    mov  edx, 0x440A
    GVR  rax
    mov  edx, 0x4018
    GVW  rax
.ne:mov  edx, 0x440C
    GVR  rax
    mov  edx, 0x401A
    GVW  rax
    mov  edx, 0x4016
    GVW  r8
.x: ret

; the substrate types into the face: text → scan codes (set 1) in its key queue
tf_type:                                 ; rsi = text (0-terminated); Enter at the end
    mov  eax, [rel tf_keyi]
    cmp  eax, [rel tf_keyn]
    jb   .l
    mov  dword [rel tf_keyi], 0          ; all given: start the queue over
    mov  dword [rel tf_keyn], 0
.l: movzx eax, byte [rsi]
    test eax, eax
    jz   .enter
    inc  rsi
    and  eax, 0x7F
    lea  rdx, [rel tf_sc1]
    movzx eax, byte [rdx + rax]
    test eax, eax
    jz   .l
    test al, 0x80
    jz   .ns
    push rax
    mov  al, 0x2A                        ; shift down
    call .put
    pop  rax
    and  eax, 0x7F
    call .key
    mov  al, 0xAA                        ; shift up
    call .put
    jmp  .l
.ns:call .key
    jmp  .l
.enter:
    mov  al, 0x1C
.key:
    push rax
    call .put
    pop  rax
    or   al, 0x80                        ; release
.put:
    mov  ecx, [rel tf_keyn]
    cmp  ecx, 1024
    jae  .px
    lea  rdx, [rel tf_keys]
    mov  [rdx + rcx], al
    inc  dword [rel tf_keyn]
.px:ret

tf_tick:                                 ; one lattice tick of face time
    or   word [rel tf_irq_pend], 1       ; its timer line
    test byte [TF_HPET + 0x10], 1        ; its HPET runs on lattice ticks
    jz   .k
    add  qword [TF_HPET + 0xF0], TF_HPET_STEP
.k: cmp  byte [rel pic_base], 0x20        ; its own OS has set its controllers up:
    jb   .x                              ; (until then typed keys wait for its
                                         ;   firmware's INT 16h: a boot menu);
                                         ; bytes left waiting get their line again,
    inc  dword [rel kb_kick]             ; every 32 ticks, so they drain (never
    test dword [rel kb_kick], 31         ; while its firmware stubs, which read
    jnz  .k0                             ; nothing, would take them)
    cmp  byte [rel ms_n], 0
    je   .kk
    or   word [rel tf_irq_pend], 0x1000
.kk:cmp  byte [rel kb_n], 0
    je   .k0
    or   word [rel tf_irq_pend], 2
.k0:cmp  byte [rel kb_n], 0              ; next key once the last one was read
    jne  .x
.k1:
    mov  ecx, [rel tf_keyi]
    cmp  ecx, [rel tf_keyn]
    jae  .x
    lea  rdx, [rel tf_keys]
    mov  al, [rdx + rcx]
    inc  dword [rel tf_keyi]
    call kb_push
    or   word [rel tf_irq_pend], 2       ; its keyboard line
.x: ret

tf_sc1:                                  ; ASCII -> scan code set 1 (bit 7 = with shift)
    db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0E, 0x0F, 0x1C, 0x00, 0x00, 0x1C, 0x00, 0x00
    db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00
    db 0x39, 0x82, 0xA8, 0x84, 0x85, 0x86, 0x88, 0x28, 0x8A, 0x8B, 0x89, 0x8D, 0x33, 0x0C, 0x34, 0x35
    db 0x0B, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0xA7, 0x27, 0xB3, 0x0D, 0xB4, 0xB5
    db 0x83, 0x9E, 0xB0, 0xAE, 0xA0, 0x92, 0xA1, 0xA2, 0xA3, 0x97, 0xA4, 0xA5, 0xA6, 0xB2, 0xB1, 0x98
    db 0x99, 0x90, 0x93, 0x9F, 0x94, 0x96, 0xAF, 0x91, 0xAD, 0x95, 0xAC, 0x1A, 0x2B, 0x1B, 0x87, 0x8C
    db 0x29, 0x1E, 0x30, 0x2E, 0x20, 0x12, 0x21, 0x22, 0x23, 0x17, 0x24, 0x25, 0x26, 0x32, 0x31, 0x18
    db 0x19, 0x10, 0x13, 0x1F, 0x14, 0x16, 0x2F, 0x11, 0x2D, 0x15, 0x2C, 0x9A, 0xAB, 0x9B, 0xA9, 0x00

section .bss
alignb 8
tf_irq_given: resq 1
tf_reflect:   resq 1
tf_keyi:      resd 1
tf_keyn:      resd 1
tf_irq_pend:  resw 1
section .text
HIRES at_buf, 512                       ; (high bss)
HIRES tf_keys, 1024                     ; (high bss: low memory is full)
HIRES kb_q, 128
HIRES tf_ixbuf, 4096

; ── the face's screen, shown in place on the machine's own screen ─────────────
; Rows 0..TF_VIEW_ROWS-1 of the monitor are the face's text screen (guest
; 0xB8000, its own characters and colours), changed only where a cell changed;
; the console keeps the rows below (BDA byte 0x4F0 tells the runtime where its
; rows start). The picture leaves the machine as analog video, as before.
TF_VIEW_ROWS equ 23

tf_view_on:
    cmp  byte [0x4F0], TF_VIEW_ROWS
    je   .x
    mov  byte [0x4F0], TF_VIEW_ROWS
    mov  byte [0x4F5], 0                 ; the console to the bottom row
    mov  edi, 0xB8000                    ; clear the face's rows once
    mov  eax, [0x4F8]                    ; blank, in this face's colours
    mov  ecx, TF_VIEW_ROWS * 80 / 2
    rep  stosd
.x: ret

tf_view_off:
    mov  byte [0x4F0], 0
    ret

tf_view:                                 ; copy the cells that changed
    cmp  byte [0x4F0], TF_VIEW_ROWS
    jne  .x
    push rdx
    mov  esi, TF_GRAM + 0xB8000
    mov  edi, 0xB8000
    mov  ecx, TF_VIEW_ROWS * 80          ; (both too: its whole screen)
.c: mov  ax, [rsi]
    test ah, 0xF0                        ; green over black is immutable rfOS's
    jnz  .g                              ;   alone: a face's own screen never
    mov  dl, ah                          ;   shows it (green → grey, bright
    and  dl, 0x07                        ;   green → white)
    cmp  dl, 2
    jne  .g
    or   ah, 0x05
.g: cmp  ax, [rdi]
    je   .n
    mov  [rdi], ax
.n: add  esi, 2
    add  edi, 2
    dec  ecx
    jnz  .c
    pop  rdx
.x: ret

; view [console|templeos]: which picture the screen shows. With no word, the
; next one: the console, then each face that has a screen (TempleOS now; the
; next faces join this list), then the console again. F12 at the console runs
; `view`. The face keeps running where it was; only the picture changes.
view_cmd:
    add  rsi, 4
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  dword [rsi], 'cons'
    je   .con
    cmp  dword [rsi], 'temp'
    je   fp_tem
    cmp  dword [rsi], 'rfos'             ; a mutable rfOS: "rfos [n]"
    je   .rf
    cmp  dword [rsi], 'spli'             ; full screen, or the greater shells below
    je   fp_split
    cmp  dword [rsi], 'down'             ; F12 pressed: the time noted
    je   fp_down
    cmp  word [rsi], 'up'                ; F12 let go: a tap or a hold
    je   fp_up
    cmp  word [rsi], 'in'                ; Shift+F12: one face inward
    jne  fp_next                         ; no word: the next picture (F12)
    cmp  byte [rsi + 2], ' '
    jbe  fp_in
    jmp  fp_next                         ; no word: the next picture (F12)
.rf:add  rsi, 4
    call ff_word
    xor  ecx, ecx
.rd:movzx eax, byte [rsi]
    sub  eax, '0'
    cmp  eax, 9
    ja   .rn
    imul ecx, ecx, 10
    add  ecx, eax
    inc  rsi
    jmp  .rd
.rn:test ecx, ecx
    jnz  .rk
    inc  ecx
.rk:cmp  ecx, [rel fp_n]
    ja   .rno
    call fp_save
    jmp  fp_go
.rno:
    lea  rsi, [rel vw_m_nrf]
    jmp  sub_puts
.con:
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; from TempleOS: page 0 as it was
    je   .c0
    call fp_save
.c0:xor  ecx, ecx
    jmp  fp_go

vw_m_con:  db "[view] immutable rfOS (F12: the next face)",10,0
vw_m_tem:  db "[view] TempleOS above, the console below (F12: immutable rfOS)",10,0
vw_m_none: db "[view] immutable rfOS; no other face is open ('moire rfos' or 'moire templeos' opens one)",10,0
vw_m_nrf:  db "[view] no such mutable rfOS ('moire rfos new' opens one)",10,0

; one status line per command; the whole report only for 'screen'
tf_status:
    lea  rsi, [rel tf_s_at]
    call sub_puts
    mov  edx, 0x681E
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_s_ex]
    call sub_puts
    mov  rax, [rel fs_body + FB_STEPS]
    call sub_putdec
    lea  rsi, [rel tf_s_irq]
    call sub_puts
    mov  rax, [rel tf_irq_given]
    call sub_putdec
    lea  rsi, [rel tf_s_flt]
    call sub_puts
    mov  rax, [rel tf_reflect]
    call sub_putdec
    lea  rsi, [rel tf_s_out]
    call sub_puts
    mov  rax, [rel vx_irqs]
    call sub_putdec
    mov  al, 10
    call sub_putc
    ret

tf_s_at:  db "[templeos] at ",0
tf_s_ex:  db " exits ",0
tf_s_irq: db " its irqs ",0
tf_s_flt: db " faults ",0
tf_s_out: db " machine irqs kept out ",0

section .bss
tf_full:  resb 1
section .text
