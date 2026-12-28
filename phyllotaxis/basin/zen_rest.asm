; zen_rest.asm: the waiting loops in the cool form (gate9r-r).
;
; The prompt and the hatch used to ask the keyboard, the serial line and the
; network card millions of times a second while nothing came: a core at full
; load to say "nothing yet". zen_rest lets the core stop until something
; happens. One rest = sti; hlt; cli under a small table of its own: every
; vector goes to one stub that ends the PIC's interrupt and returns. What wakes
; it: the BIOS's timer tick (IRQ0, 18.2 times a second), a key (IRQ1), and
; whatever else the PIC lets through. The loops then ask their sources once,
; as before, and rest again: about 18 questions a second instead of millions.
; The interrupt is only a bell: no BIOS handler runs, the key byte stays in
; the 8042 for the loop that reads it.
;
; zen_rest is used only where the PIC can ring: its timer unmasked, the timer
; seen pending, and the local APIC either off or passing the PIC through
; (LINT0 ExtINT, unmasked). Otherwise it is one `pause` and returns, the old
; behaviour. zr_state: 0 not yet looked, 1 rests, 2 cannot (zr_why says why).

ZR_IDT      equ 0x0C66000                ; 256 gates × 16 B, in the hatch's free page (12 MB: RAM on any machine)

zr_state:   db 0
zr_why:     db 0                         ; 1 timer masked, 2 timer never pending, 3 APIC blocks PIC
            align 8
zr_rests:   dq 0                         ; rests taken
zr_idtr:    dw 256*16-1
            dq ZR_IDT

zr_isr:                                  ; every vector: end the interrupt, return
    push rax
    mov  al, 0x20
    out  0xA0, al
    out  0x20, al
    pop  rax
    iretq

; zr_look: decide once whether resting can wake again.
zr_look:
    push rax
    push rbx
    push rcx
    push rdx
    push rdi
    mov  byte [rel zr_state], 2
    in   al, 0x21                        ; master mask: the timer must be free
    test al, 1
    mov  byte [rel zr_why], 1
    jnz  .r
    call hw_rdtsc                        ; the timer must be seen pending (IRR)
    shl  rdx, 32
    or   rax, rdx
    mov  rbx, rax
.irr:
    mov  al, 0x0A                        ; OCW3: read IRR
    out  0x20, al
    in   al, 0x20
    test al, 1
    jnz  .tick
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    sub  rax, rbx
    cmp  rax, 1 << 30                    ; up to ~0.3..1 s
    jb   .irr
    mov  byte [rel zr_why], 2
    jmp  .r
.tick:
    mov  byte [rel zr_why], 3
    mov  ecx, 0x1B                       ; IA32_APIC_BASE
    rdmsr
    test eax, 1 << 11                    ; APIC off: the PIC drives INTR itself
    jz   .ok
    and  eax, 0xFFFFF000
    mov  edi, eax
    push rdi
    call au_map_mmio                     ; its page into our tables (as cores.asm)
    pop  rdi
    mov  eax, [rdi + 0xF0]               ; spurious vector register: APIC enabled?
    test eax, 1 << 8
    jz   .ok                             ;   soft-off: LINT0 passes as wired
    mov  eax, [rdi + 0x350]              ; LVT LINT0
    test eax, 1 << 16                    ; masked: no PIC through it
    jnz  .r
    and  eax, 7 << 8
    cmp  eax, 7 << 8                     ; ExtINT
    jne  .r
.ok:
    mov  ax, cs                          ; build the table: one gate, 256 times
    lea  rbx, [rel zr_isr]
    mov  edi, ZR_IDT
    mov  ecx, 256
.g: mov  [rdi], bx                       ; offset 15:0
    mov  [rdi + 2], ax                   ; selector
    mov  word [rdi + 4], 0x8E00          ; present, ring 0, interrupt gate
    mov  rdx, rbx
    shr  rdx, 16
    mov  [rdi + 6], dx                   ; offset 31:16
    shr  rdx, 16
    mov  [rdi + 8], edx                  ; offset 63:32
    mov  dword [rdi + 12], 0
    add  rdi, 16
    loop .g
    mov  byte [rel zr_state], 1
    mov  byte [rel zr_why], 0
.r: pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

; zen_rest: one rest. Keeps every register and the caller's IDT.
zen_rest:
    cmp  byte [rel zr_state], 0
    jne  .k
    call zr_look
.k: cmp  byte [rel zr_state], 1
    jne  .spin
    cmp  dword [rel xh_ndev], 0          ; a USB keyboard or mouse: no bell rings for
    jne  .spin                           ;   it, so no rest (each key waited a tick)
    push rax
    in   al, 0x21                        ; a face may have masked the timer since
    test al, 1
    pop  rax
    jnz  .spin
    sub  rsp, 16
    sidt [rsp]
    lidt [rel zr_idtr]
    sti
    hlt
    cli
    lidt [rsp]
    add  rsp, 16
    inc  qword [rel zr_rests]
    ret
.spin:
    pause
    ret
