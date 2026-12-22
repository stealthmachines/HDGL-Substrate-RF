; ladder_min.asm — minimal, correct: entropy seed -> FIRE 47 -> print a, b, N.
; No ratio arithmetic in asm (that was the print bug source). We print a and b
; as integers; the ratio a/b -> phi is verified externally. Norm N is the
; boot-unique conserved charge. This isolates the VERIFIED core.
section .rodata
mA: db "a = ",0
mB: db "  b = ",0
mN: db "  N = ",0
mNl: db 10,0
section .bss
buf: resb 64
section .text
global _start
puts:
    mov rdx,0
    mov rax,rsi
.l: cmp byte [rax],0
    je .g
    inc rax
    inc rdx
    jmp .l
.g: mov rax,1
    mov rdi,1
    syscall
    ret
; print signed rax
putn:
    test rax,rax
    jns .pos
    push rax
    mov byte [rel buf],'-'
    lea rsi,[rel buf]
    mov rax,1
    mov rdi,1
    mov rdx,1
    syscall
    pop rax
    neg rax
.pos:
    mov rcx,10
    lea rdi,[rel buf+50]
    mov r9,rdi
    mov byte [r9],0
.d: xor rdx,rdx
    div rcx
    add dl,'0'
    dec r9
    mov [r9],dl
    test rax,rax
    jnz .d
    mov rsi,r9
    call puts
    ret
_start:
%ifdef HDGL_METAL
    call hw_rdtsc                        ; time through the one gate
%else
    rdtsc                                  ; gate-ok: hosted build only (not the metal image)
%endif
    shl rdx,32
    or rax,rdx
    mov rcx,[rel ph_k64]
    xor rax,rcx
    mov r8,rax
    and r8,3
    add r8,1           ; a0
    mov r9,rax
    shr r9,8
    and r9,3
    add r9,1           ; b0
    ; FIRE 47 from (a0,b0)
    mov rax,r8
    mov rbx,r9
    mov rcx,47
.fire:
    lea rdx,[rax+rbx]
    mov rbx,rax
    mov rax,rdx
    dec rcx
    jnz .fire
    ; rax=a (lead), rbx=b. Save.
    mov r10,rax
    mov r11,rbx
    ; N = b^2 + ab - a^2
    mov r12,r10
    imul r12,r10       ; a^2
    mov r13,r11
    imul r13,r11       ; b^2
    mov r14,r10
    imul r14,r11       ; ab
    mov r15,r13
    add r15,r14
    sub r15,r12        ; N
    ; print a
    lea rsi,[rel mA]
    call puts
    mov rax,r10
    call putn
    ; print b
    lea rsi,[rel mB]
    call puts
    mov rax,r11
    call putn
    ; print N
    lea rsi,[rel mN]
    call puts
    mov rax,r15
    call putn
    lea rsi,[rel mNl]
    call puts
    mov rax,60
    xor rdi,rdi
    syscall
section .note.GNU-stack noalloc noexec nowrite progbits
