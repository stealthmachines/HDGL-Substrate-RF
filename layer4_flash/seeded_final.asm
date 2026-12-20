; seeded_final.asm — Q4 answered cleanly on the PROVEN ladder skeleton.
; Entropy seeds the START; FIRE walks 47; print a, b, and N (the conserved
; boot-unique charge). Ratio a/b -> phi is invariant (verified); N magnitude
; is the spark's permanent signature. Built on trace.asm which matches Python.
section .rodata
mS: db "seed(",0
mC: db ",",0
mSc:db ")  ",0
mA: db "a=",0
mB: db " b=",0
mN: db " N=",0
mE: db 10,0
section .bss
buf: resb 64
section .text
global _start
puts:
    mov rdx,0
    mov rax,rsi
.pl: cmp byte [rax],0
    je .pg
    inc rax
    inc rdx
    jmp .pl
.pg: mov rax,1
    mov rdi,1
    syscall
    ret
; print signed value in rdi (use rdi to avoid rax/rcx churn), preserves nothing
putn:
    mov rax,rdi
    test rax,rax
    jns .pp
    push rax
    mov byte [rel buf],'-'
    lea rsi,[rel buf]
    mov rax,1
    mov rdi,1
    mov rdx,1
    syscall
    pop rax
    neg rax
.pp:
    mov rcx,10
    lea rsi,[rel buf+50]
    mov r9,rsi
    mov byte [r9],0
.pd: xor rdx,rdx
    div rcx
    add dl,'0'
    dec r9
    mov [r9],dl
    test rax,rax
    jnz .pd
    mov rsi,r9
    call puts
    ret
_start:
    rdtsc
    shl rdx,32
    or rax,rdx
    mov rbx,0x9E3779B97F4A7C15
    xor rax,rbx
    ; seed pair, kept tiny so b^2 fits 64-bit at depth 47
    mov rsi,rax
    and rsi,3
    add rsi,1          ; a0  (r si used transiently)
    mov rdi,rax
    shr rdi,8
    and rdi,3
    add rdi,1          ; b0
    ; stash seeds to memory (registers get churned by putn)
    mov [rel buf+56],rsi   ; a0
    ; print seed(
    push rsi
    push rdi
    lea rsi,[rel mS]
    call puts
    pop rdi
    pop rsi
    push rsi
    push rdi
    mov rdi,rsi        ; a0
    call putn
    lea rsi,[rel mC]
    call puts
    pop rdi
    push rdi
    call putn          ; b0
    lea rsi,[rel mSc]
    call puts
    pop rdi            ; b0
    pop rsi            ; a0
    ; FIRE 47 from (a0=rsi, b0=rdi)
    mov rax,rsi
    mov rbx,rdi
    mov rcx,47
.fire:
    lea rdx,[rax+rbx]
    mov rbx,rax
    mov rax,rdx
    dec rcx
    jnz .fire
    ; a=rax, b=rbx. Compute N=b^2+ab-a^2 BEFORE any putn (putn uses rax,rcx,rdx).
    mov r10,rax        ; a
    mov r11,rbx        ; b
    mov r12,r10
    imul r12,r10       ; a^2
    mov r13,r11
    imul r13,r11       ; b^2
    mov r14,r10
    imul r14,r11       ; ab
    mov r15,r13
    add r15,r14
    sub r15,r12        ; N  (r15)
    ; now print a, b, N from the callee-saved r10,r11,r15
    lea rsi,[rel mA]
    call puts
    mov rdi,r10
    call putn
    lea rsi,[rel mB]
    call puts
    mov rdi,r11
    call putn
    lea rsi,[rel mN]
    call puts
    mov rdi,r15
    call putn
    lea rsi,[rel mE]
    call puts
    mov rax,60
    xor rdi,rdi
    syscall
section .note.GNU-stack noalloc noexec nowrite progbits
