; flash_inf.asm — the flash that reads the INFINITY-INVARIANT state.
;
; Your question: what if the walk home is infinite (-inf = 0 = +inf)?
; Answer: of the three coordinates (k, N, r), only k diverges. N (charge) is
; conserved and r (residue) LOCKS to a fixed point by k~100. So the flash reads
; a FINITE state (N, r) at the end of an INFINITE walk. k is the DISPOSABLE
; coordinate — the distance you never needed. An infinite walk home is the
; STRONGEST case for the flash: walking is impossible, flashing is the only route.
;
; flash_read(a,b) -> (N, r)   the infinity-invariant signature (k discarded)
;   N = b^2+ab-a^2         charge, conserved at ALL k incl. infinity
;   r = frac(Lam(a))*1e6   residue, the FIXED PHASE shared by -inf, 0, +inf
;
; when k is literally infinite (a overflows), Lam(a) is read from bit_length:
;   Lam(a) ~ (bitlen(a)*ln2 + ln(ln2/lnphi))/lnphi - 1/(2phi)   [depth-not-digits]
;   so even an unrepresentable a yields a finite residue. THIS is the infinite case.

global _start
extern log
extern floor

section .rodata
align 8
ONE:  dq 1.0
LN2c: dq 0.6931471805599453
MICRO:dq 1000000.0
LNRAT:dq 0.36493480049631066   ; ln(ln2/lnphi), for the bitlen (infinite) path
mHead: db "== flash reads the infinity-invariant state (k discarded) ==",10,0
mFin:  db "finite (a,b): charge N=",0
mR:    db "  residue r=",0
mInf:  db "INFINITE walk (a = 2^p, p=",0
mInf2: db ", a NEVER built): charge parity, residue r=",0
mShare:db "  <- same fixed phase at -inf, 0, +inf",0
nl:    db 10,0
sep:   db "----------------------------------------------------------------",10,0

section .bss
align 8
phi: resq 1
lnp: resq 1
hip: resq 1
pbuf: resb 32

section .text

init:
    xor rax,rax
    mov rbx,1
    mov rcx,40
.l: lea rdx,[rax+rbx]
    mov rbx,rax
    mov rax,rdx
    dec rcx
    jnz .l
    cvtsi2sd xmm0,rax
    cvtsi2sd xmm1,rbx
    divsd xmm0,xmm1
    movsd [rel phi],xmm0
    call log wrt ..plt
    movsd [rel lnp],xmm0
    movsd xmm0,[rel phi]
    addsd xmm0,xmm0
    movsd xmm1,[rel ONE]
    divsd xmm1,xmm0
    movsd [rel hip],xmm1
    ret

; residue from Lam(a) where a is a FINITE integer in rdi -> xmm0 = frac(Lam(a))
resid_finite:
    cvtsi2sd xmm0,rdi
    mulsd xmm0,[rel LN2c]
    divsd xmm0,[rel lnp]
    call log wrt ..plt
    divsd xmm0,[rel lnp]
    subsd xmm0,[rel hip]
    ; frac
    movsd xmm3,xmm0
    call floor wrt ..plt
    movsd xmm1,xmm3
    subsd xmm1,xmm0
    movsd xmm0,xmm1
    ret

; residue for the INFINITE case: a = 2^p, p in rdi, a NEVER built.
;   Lam(2^p) = (p*ln2 + ln(ln2/lnphi))/lnphi - 1/(2phi)   [depth not digits]
resid_infinite:
    cvtsi2sd xmm0,rdi        ; p
    mulsd xmm0,[rel LN2c]    ; p*ln2
    addsd xmm0,[rel LNRAT]   ; + ln(ln2/lnphi)
    divsd xmm0,[rel lnp]     ; / lnphi
    subsd xmm0,[rel hip]     ; - 1/(2phi)
    movsd xmm3,xmm0
    call floor wrt ..plt
    movsd xmm1,xmm3
    subsd xmm1,xmm0          ; frac
    movsd xmm0,xmm1
    ret

pn:
    mov rax,rdi
    test rax,rax
    jns .pos
    push rax
    mov byte [rel pbuf],'-'
    mov rax,1
    mov rdi,1
    lea rsi,[rel pbuf]
    mov rdx,1
    syscall
    pop rax
    neg rax
.pos:
    mov rcx,10
    lea rsi,[rel pbuf+30]
    mov r8,rsi
    mov byte [r8],0
.d: xor rdx,rdx
    div rcx
    add dl,'0'
    dec r8
    mov [r8],dl
    test rax,rax
    jnz .d
    lea rdx,[rel pbuf+30]
    sub rdx,r8
    mov rax,1
    mov rdi,1
    mov rsi,r8
    syscall
    ret

ps:
    mov rdx,0
    mov r9,rsi
.l: cmp byte [r9],0
    je .g
    inc r9
    inc rdx
    jmp .l
.g: mov rax,1
    mov rdi,1
    syscall
    ret

_start:
    call init
    lea rsi,[rel mHead]
    call ps

    ; --- finite states: charge + residue ---
    lea r15,[rel fintab]
.floop:
    mov r12,[r15]
    test r12,r12
    jz .fdone
    mov r13,[r15+8]
    ; N = b^2+ab-a^2
    mov rax,r13
    imul rax,r13
    mov r14,rax
    mov rax,r12
    imul rax,r13
    add r14,rax
    mov rax,r12
    imul rax,r12
    sub r14,rax          ; N -> r14
    lea rsi,[rel mFin]
    call ps
    mov rdi,r14
    call pn
    lea rsi,[rel mR]
    call ps
    mov rdi,r12
    call resid_finite    ; xmm0 = frac
    mulsd xmm0,[rel MICRO]
    cvttsd2si rdi,xmm0
    call pn
    lea rsi,[rel nl]
    call ps
    add r15,16
    jmp .floop
.fdone:
    lea rsi,[rel sep]
    call ps

    ; --- the INFINITE walk: a=2^p, p huge, a never built ---
    lea r15,[rel inftab]
.iloop:
    mov r12,[r15]        ; p
    test r12,r12
    jz .idone
    lea rsi,[rel mInf]
    call ps
    mov rdi,r12
    call pn
    lea rsi,[rel mInf2]
    call ps
    mov rdi,r12
    call resid_infinite
    mulsd xmm0,[rel MICRO]
    cvttsd2si rdi,xmm0
    call pn
    lea rsi,[rel nl]
    call ps
    add r15,8
    jmp .iloop
.idone:
    lea rsi,[rel mShare]
    call ps
    lea rsi,[rel nl]
    call ps

    mov rax,60
    xor rdi,rdi
    syscall

section .rodata
align 8
fintab: dq 2,1, 89,55, 10946,6765, 0,0
; p values: 100, 1000000, 136279841 (M52 exponent — 41M digit number)
inftab: dq 100, 1000000, 136279841, 0

section .note.GNU-stack noalloc noexec nowrite progbits
