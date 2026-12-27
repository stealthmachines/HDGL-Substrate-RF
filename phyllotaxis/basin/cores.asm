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

; cr_ap: every other core lands here (64-bit), in wu wei form (Josef's
; hdgl_wuwei: roles by the order the cores woke, not by APIC id):
;   FIRE  steps its own cell forward,  (a,b) -> (a+b, a), checked by WATER
;   WATER steps its own cell backward, (a,b) -> (b, a-b), checked by FIRE
;   EARTH forward, checked by the norm: N = b^2 + ab - a^2 flips sign
;   WIND  backward, checked by the norm
; The cell is the HolyC world's 768-bit Z[phi] cell (12 qwords a, 12 b, the
; same ADD + 11 ADC / SUB + 11 SBB as hz_o_fire), kept in the core's own
; page, so the steps touch nothing another core touches: no lock, no shared
; line, no bus traffic (forum 1099: real work, room temperature). Seeded
; (1,0), after n steps its low limbs are (F(n+1), F(n)) mod 2^64: the jump
; matrix itself. So every CR_FOLD steps the run folds into the one Omega as
; one jump, a' = p*a + q*b, b' = q*a + (p-q)*b, one cmpxchg16b, and the cell
; starts again from (1,0). The 64-bit Omega is the low limb of the 768-bit
; Z[phi]; the wrap is seamless.
CR_FOLD     equ 0x10000                  ; steps between folds
CR_LIMBS    equ 12
CR_CELL     equ CR_LIMBS * 8             ; 96 bytes: a, b, t, d
cr_ap:
    mov  r11d, [CR_TRAMP + (ct_me - cr_tramp)]   ; read before the next core
    mov  byte [CR_TRAMP + (ct_lock - cr_tramp)], 0   ; the next core may start
    dec  r11d                            ; the first core woken is FIRE
    and  r11d, 3
    lea  r15, [rsp - 0x4000]             ; the bottom of this core's 16 KB
.seed:
    mov  rdi, r15
    xor  eax, eax
    mov  ecx, CR_CELL * 4 / 8
    rep  stosq
    mov  qword [r15], 1                  ; a = 1, b = 0
    mov  r12, r15                        ; a
    lea  r13, [r15 + CR_CELL]            ; b
    lea  r14, [r15 + CR_CELL * 2]        ; t, the free cell
    xor  ebp, ebp                        ; n, signed
.step:
    test r11d, 2                         ; EARTH / WIND: the norm before
    jz   .dir
    mov  rax, [r13]
    mov  rcx, rax
    imul rcx, rax                        ; b^2
    mov  rdx, [r12]
    imul rax, rdx                        ; ab
    add  rcx, rax
    imul rdx, rdx                        ; a^2
    sub  rcx, rdx
    mov  r10, rcx                        ; N before
.dir:
    test r11d, 1
    jnz  .back
    ; forward: t = a + b
    mov  rax, [r12]
    add  rax, [r13]
    mov  [r14], rax
%assign i 1
%rep CR_LIMBS - 1
    mov  rax, [r12 + i*8]
    adc  rax, [r13 + i*8]
    mov  [r14 + i*8], rax
%assign i i+1
%endrep
    test r11d, 2
    jnz  .fwd_ok
    ; WATER checks FIRE: t - a == b
    mov  rax, [r14]
    sub  rax, [r12]
    mov  [r15 + CR_CELL * 3], rax
%assign i 1
%rep CR_LIMBS - 1
    mov  rax, [r14 + i*8]
    sbb  rax, [r12 + i*8]
    mov  [r15 + CR_CELL * 3 + i*8], rax
%assign i i+1
%endrep
    mov  rsi, r13
    call .same
.fwd_ok:
    mov  rax, r13                        ; (a, b, t) <- (t, a, b)
    mov  r13, r12
    mov  r12, r14
    mov  r14, rax
    inc  rbp
    jmp  .after
.back:
    ; backward: t = a - b, then (a, b) <- (b, t)
    mov  rax, [r12]
    sub  rax, [r13]
    mov  [r14], rax
%assign i 1
%rep CR_LIMBS - 1
    mov  rax, [r12 + i*8]
    sbb  rax, [r13 + i*8]
    mov  [r14 + i*8], rax
%assign i i+1
%endrep
    test r11d, 2
    jnz  .bk_ok
    ; FIRE checks WATER: t + b == a
    mov  rax, [r14]
    add  rax, [r13]
    mov  [r15 + CR_CELL * 3], rax
%assign i 1
%rep CR_LIMBS - 1
    mov  rax, [r14 + i*8]
    adc  rax, [r13 + i*8]
    mov  [r15 + CR_CELL * 3 + i*8], rax
%assign i i+1
%endrep
    mov  rsi, r12
    call .same
.bk_ok:
    mov  rax, r12                        ; (a, b, t) <- (b, t, a)
    mov  r12, r13
    mov  r13, r14
    mov  r14, rax
    dec  rbp
.after:
    test r11d, 2                         ; the norm after: N' = -N
    jz   .fold
    mov  rax, [r13]
    mov  rcx, rax
    imul rcx, rax
    mov  rdx, [r12]
    imul rax, rdx
    add  rcx, rax
    imul rdx, rdx
    sub  rcx, rdx
    add  rcx, r10
    jz   .fold
    lock inc qword [rel cr_bad]
.fold:
    mov  rax, rbp
    test eax, CR_FOLD - 1
    jnz  .step
    ; fold the run into Omega: p = a, q = b (low limbs)
    mov  r8, [r12]
    mov  r9, [r13]
    lea  rdi, [rel hw_a]                 ; Omega = hw_a:hw_b, 16-byte aligned
    mov  rax, [rdi]
    mov  rdx, [rdi + 8]
.t: mov  rbx, r8                         ; a' = p*a + q*b
    imul rbx, rax
    mov  rcx, r9
    imul rcx, rdx
    add  rbx, rcx
    mov  rcx, r9                         ; b' = q*a + (p-q)*b
    imul rcx, rax
    mov  rsi, r8
    sub  rsi, r9
    imul rsi, rdx
    add  rcx, rsi
    lock cmpxchg16b [rdi]                ; rdx:rax hold Omega as found on failure
    jnz  .t
    lock add qword [rel cr_steps], CR_FOLD
    jmp  .seed
; .same: the 12 limbs at rsi equal the check cell, or one more counted
.same:
    xor  eax, eax
%assign i 0
%rep CR_LIMBS
    mov  rcx, [rsi + i*8]
    xor  rcx, [r15 + CR_CELL * 3 + i*8]
    or   rax, rcx
%assign i i+1
%endrep
    test rax, rax
    jz   .sx
    lock inc qword [rel cr_bad]
.sx:ret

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
    lea  rsi, [rel cr_m0d]
    call sub_puts
    mov  rax, [rel cr_bad]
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
cr_m0d:  db "; checks that failed: ",0
cr_m0c:  db 10,"        FIRE, WATER, EARTH and WIND in their own 768-bit cells, folded into Omega every 65536 steps",10,"        (no core owns, hosts or names anything; faces and the world never see them)",10,0

section .bss
alignb 8
cr_steps:  resq 1
cr_bad:    resq 1
cr_n:      resd 1
cr_listed: resd 1
cr_woken:  resb 1

section .text
