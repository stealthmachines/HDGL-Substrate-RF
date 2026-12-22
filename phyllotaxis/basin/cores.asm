; ════════════════════════════════════════════════════════════════════════════
; cores.asm — every core is more steps of the one Ω (bare metal only)
;
; Josef 2026-12-21: "abstractification is about abstracting hardware away
; from faces completely, it follows from everything else too." Golden-dome:
; "The hardware IS the genome", every parameter derives from it. The
; graph-free fabric (hdgl_fabric_6.26 / compute): "The hardware is the seed.
; The field is the computation. The OS is the result."
;
; So a core is not a host, a room or a node. The census (ACPI MADT) and the
; waking go through the one hardware gate, and the number of cores folds
; into Ω like every other hardware touch. Each core the firmware lists is
; woken (INIT-SIPI-SIPI) onto our page tables and then does only one thing:
; it advances the same Ω the gate moves, (a,b) → (a+b, a), 64 steps per
; locked exchange (Fibonacci jump), then rests. No core owns anything, no
; core keeps a heartbeat, a table or a name; nothing a face or the world can
; see says how many cores there are or which one did a step.
;
;   cores        wake the cores (first time); print how many joined Ω and
;                how many Ω steps they have added
; Other cores touch no hardware: the one gate stays one transform.
; ════════════════════════════════════════════════════════════════════════════

CR_TRAMP    equ 0x5000                   ; real-mode start page (SIPI vector 5)
CR_STACKS   equ 0x36800000               ; 16 KB per core
CR_MAX      equ 64
CR_LAPIC    equ 0xFEE00000
CR_JUMP     equ 64                       ; Ω steps per locked exchange
CR_F63      equ 6557470319842            ; Fibonacci F(63), F(64), F(65)
CR_F64      equ 10610209857723
CR_F65      equ 17167680177565
CR_REST     equ 4096                     ; pauses between jumps

section .text

; ── census: the cores the firmware lists (ACPI MADT) ────────────────────────
cr_madt:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  dword [rel cr_listed], 0
    movzx esi, word [0x40E]              ; EBDA first KB, then E0000-FFFFF
    shl  esi, 4
    mov  ecx, 1024 / 16
    call .scan
    jnc  .rsdp
    mov  esi, 0xE0000
    mov  ecx, 0x20000 / 16
    call .scan
    jc   .x
.rsdp:
    mov  esi, [rsi + 16]                 ; RSDT
    mov  eax, esi
    call au_map_mmio
    cmp  dword [rsi], 'RSDT'
    jne  .x
    mov  ecx, [rsi + 4]
    sub  ecx, 36
    shr  ecx, 2
    lea  rbx, [rsi + 36]
.t: test ecx, ecx
    jz   .x
    mov  edi, [rbx]
    mov  eax, edi
    call au_map_mmio
    cmp  dword [rdi], 'APIC'
    je   .madt
    add  rbx, 4
    dec  ecx
    jmp  .t
.madt:
    mov  ecx, [rdi + 4]
    lea  rdx, [rdi + rcx]                ; end
    add  rdi, 44
.e: cmp  rdi, rdx
    jae  .x
    movzx eax, byte [rdi + 1]
    test eax, eax
    jz   .x
    cmp  byte [rdi], 0                   ; processor local APIC
    jne  .n
    test byte [rdi + 4], 1               ; enabled
    jz   .n
    inc  dword [rel cr_listed]
.n: add  rdi, rax
    jmp  .e
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
.scan:                                   ; esi, ecx paragraphs → CF = 0, rsi found
    mov  rax, 'RSD PTR '
.s: cmp  [rsi], rax
    je   .f
    add  esi, 16
    loop .s
    stc
    ret
.f: clc
    ret

; ── waking the cores ────────────────────────────────────────────────────────
; cr_lapic_w: ecx = register offset, eax = value (through the gate)
cr_lapic_w:
    push rdx
    mov  edx, CR_LAPIC
    add  edx, ecx
    HWST 32, [rdx], eax
    pop  rdx
    ret

cr_wake:
    push rbx
    push rcx
    push rsi
    push rdi
    cmp  byte [rel cr_woken], 0
    jne  .x
    mov  byte [rel cr_woken], 1
    mov  eax, CR_LAPIC
    call au_map_mmio
    ; the start page: real mode → long mode on our page tables → cr_ap
    lea  rsi, [rel cr_tramp]
    mov  edi, CR_TRAMP
    mov  ecx, cr_tramp_end - cr_tramp
    rep  movsb
    lea  rax, [rel cr_ap]
    mov  [CR_TRAMP + (ct_entry - cr_tramp)], rax
    mov  dword [CR_TRAMP + (ct_count - cr_tramp)], 0
    mov  dword [rel cr_n], 1
    ; INIT to all but this core, then the start-up twice
    mov  ecx, 0x310
    xor  eax, eax
    call cr_lapic_w
    mov  ecx, 0x300
    mov  eax, 0x000C4500
    call cr_lapic_w
    mov  ecx, 10
    call xh_delay_ms
    mov  ebx, 2
.sipi:
    mov  ecx, 0x300
    mov  eax, 0x000C4600 | (CR_TRAMP >> 12)
    call cr_lapic_w
    mov  ecx, 1
    call xh_delay_ms
    dec  ebx
    jnz  .sipi
    mov  ecx, 100                        ; let them arrive
    call xh_delay_ms
    mov  eax, [CR_TRAMP + (ct_count - cr_tramp)]
    inc  eax
    cmp  eax, CR_MAX
    jbe  .c
    mov  eax, CR_MAX
.c: mov  [rel cr_n], eax
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
    ret

; cr_ap: every other core lands here (64-bit). It joins Ω and nothing else:
; (a,b) after 64 steps = (F65·a + F64·b, F64·a + F63·b), one cmpxchg16b.
cr_ap:
    mov  byte [CR_TRAMP + (ct_lock - cr_tramp)], 0   ; the next core may start
    lea  rdi, [rel hw_a]                 ; Ω = hw_a:hw_b, 16-byte aligned
.l: mov  rax, [rdi]
    mov  rdx, [rdi + 8]
.t: mov  rbx, CR_F65                     ; new a
    imul rbx, rax
    mov  rcx, CR_F64
    imul rcx, rdx
    add  rbx, rcx
    mov  rcx, CR_F64                     ; new b
    imul rcx, rax
    mov  rsi, CR_F63
    imul rsi, rdx
    add  rcx, rsi
    lock cmpxchg16b [rdi]                ; rdx:rax hold Ω as found on failure
    jnz  .t
    lock add qword [rel cr_steps], CR_JUMP
    mov  ecx, CR_REST
.r: pause
    dec  ecx
    jnz  .r
    jmp  .l

; ── `cores` ─────────────────────────────────────────────────────────────────
cr_cmd:
    push r9
    push r10
    push r11
    call cr_madt
    cmp  byte [rel cr_woken], 0
    jne  .p
    call cr_wake
    mov  eax, [rel cr_n]                 ; the count folds into Ω, once
    mov  r10, rax
    mov  r11, HWK_CPUID | 0xC0DE
    xor  r9d, r9d
    call hw_T
.p: lea  rsi, [rel cr_m0]
    call sub_puts
    mov  eax, [rel cr_n]
    call sub_putdec
    lea  rsi, [rel cr_m0b]
    call sub_puts
    mov  rax, [rel cr_steps]
    call sub_putdec
    lea  rsi, [rel cr_m0c]
    call sub_puts
    pop  r11
    pop  r10
    pop  r9
    ret

; ── the start page (copied to CR_TRAMP; runs at 0000:5000) ──────────────────
cr_tramp:
bits 16
    cli
    xor  ax, ax
    mov  ds, ax
.lk:mov  al, 1                           ; one core at a time on the start page
    xchg al, [CR_TRAMP + (ct_lock - cr_tramp)]
    test al, al
    jnz  .lk
    lgdt [CR_TRAMP + (ct_gdtr - cr_tramp)]
    mov  eax, cr0
    or   eax, 1
    mov  cr0, eax
    jmp  dword 0x18:(CR_TRAMP + (ct_pm - cr_tramp))
bits 32
ct_pm:
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  eax, cr4
    or   eax, 0x620                      ; PAE, SSE state
    mov  cr4, eax
    mov  eax, 0x1000                     ; the same page tables
    mov  cr3, eax
    mov  ecx, 0xC0000080
    rdmsr   ; gate-ok: CPU mode switch (EFER.LME) in the 32-bit trampoline
    or   eax, 0x100
    wrmsr   ; gate-ok: CPU mode switch (EFER.LME) in the 32-bit trampoline
    mov  eax, cr0
    or   eax, 0x80000001
    and  eax, ~0x60000000                ; caches on
    mov  cr0, eax
    jmp  0x08:(CR_TRAMP + (ct_lm - cr_tramp))
bits 64
ct_lm:
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  eax, [CR_TRAMP + (ct_count - cr_tramp)]
    inc  eax                             ; host number (1, 2, …)
    mov  [CR_TRAMP + (ct_count - cr_tramp)], eax
    mov  [CR_TRAMP + (ct_me - cr_tramp)], eax
    cmp  eax, CR_MAX - 1
    ja   .park
    mov  esp, eax
    inc  esp
    shl  esp, 14
    add  esp, CR_STACKS
    mov  rax, [CR_TRAMP + (ct_entry - cr_tramp)]
    jmp  rax                             ; cr_ap releases the lock
.park:
    mov  byte [CR_TRAMP + (ct_lock - cr_tramp)], 0
.h: cli
    hlt
    jmp  .h
align 8
ct_gdt:
    dq 0
    dq 0x00AF9A000000FFFF                ; 0x08 64-bit code
    dq 0x00CF92000000FFFF                ; 0x10 data
    dq 0x00CF9A000000FFFF                ; 0x18 32-bit code
ct_gdtr:
    dw 4*8 - 1
    dd CR_TRAMP + (ct_gdt - cr_tramp)
align 8
ct_entry: dq 0
ct_count: dd 0
ct_me:    dd 0
ct_lock:  db 0
cr_tramp_end:

section .rodata
cr_m0:   db "[cores] ",0
cr_m0b:  db " of the lattice, all stepping the one Omega; steps they added: ",0
cr_m0c:  db 10,"        (no core owns, hosts or names anything; faces and the world never see them)",10,0

section .bss
alignb 8
cr_steps:  resq 1
cr_n:      resd 1
cr_listed: resd 1
cr_woken:  resb 1

section .text
