; zen_rest.asm: every waiting loop runs the vantage of zero (gate9r-y).
;
; Josef, 2026-12-27: "'vantage of zero' ... was purring with no heat! ...
; vantages of zero was doing some REAL WORK with very little heat, it was
; more like an active recovery, or could even be described as compute-
; overunity" (zchg.org 1074, 1099). And 2026-12-28: halting, resting and
; idling are "cheap party tricks / traditionalism". Not wanted.
;
; So nothing here halts, and nothing is switched off. While the prompt waits
; for a key, and while the hatch waits for a frame, the core runs zen_orbit,
; his loop from 1099, in its own registers:
;     FIRE   (a, b) -> (a + b, a)
;     WATER  (a + b) - a == b         the exact inverse, every step
; a run of ZR_RUN steps per call, then the loop asks its sources once and
; comes back. The run's state stays in registers between calls (DR0 = a,
; DR1 = b, DR2 = its steps: the debug address registers, plain registers to
; this OS with DR7's breakpoints all off). Memory is touched only when the
; run collapses into the one Omega: every CR_FOLD steps, (a, b) is the jump
; matrix (F(n+1), F(n)), folded in as one step of Omega the same way the
; cores fold theirs (cores.asm), and counted with theirs in `cores`. So the
; core is never idle and never spinning on the devices: the keyboard, the
; serial line, the network card and the south bridge are asked once a run
; instead of millions of times a second, and the work is Omega's own
; momentum, the lattice moving while it seems at rest.
; A WATER check that fails (the silicon disagreeing with its own inverse) is
; counted in cores' cr_bad: the one other touch of memory.

ZR_RUN      equ 0x4000                   ; steps per call (~15 us): keys and
                                         ;   frames are answered at once

zen_rest:
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    call ov_ark_run                      ; a line rung over the hatch in the ark
%endif
%endif
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    mov  rax, dr0                        ; a
    mov  rdx, dr1                        ; b
    mov  rdi, dr2                        ; steps in this run
    mov  rcx, rax
    or   rcx, rdx
    jnz  .go
    mov  eax, 0x400                      ; (0, 0) only before the first run:
    mov  dr7, rax                        ;   DR7 to its reset value, every
                                         ;   breakpoint off (a firmware may
                                         ;   leave it armed), before DR0-DR2
    mov  eax, 1                          ;   ever hold the run; then seed
    xor  edi, edi                        ;   (1, 0), the unit
.go:mov  ecx, ZR_RUN
.o: lea  rsi, [rax + rdx]                ; FIRE
    sub  rsi, rax                        ; WATER
    cmp  rsi, rdx
    jne  .bad
.ok:add  rsi, rax
    mov  rdx, rax
    mov  rax, rsi
    dec  ecx
    jnz  .o
    add  rdi, ZR_RUN
    test edi, CR_FOLD - 1
    jnz  .k
    mov  rsi, rdx                        ; the run is the orbit only if its norm
    imul rsi, rdx                        ;   b^2 + ab - a^2 is +-1 (a face may
    mov  rcx, rax                        ;   have used these registers):
    imul rcx, rdx                        ;   anything else starts again, unfolded
    add  rsi, rcx
    mov  rcx, rax
    imul rcx, rax
    sub  rsi, rcx
    inc  rsi
    and  rsi, -3                         ; norm+1 is 0 or 2 (the norm is -1 or +1), nothing else
    jnz  .re
    call zr_give                         ; the collapse: into what fab carries,
    call zr_fold                         ;   then into Omega
.re:
    mov  eax, 1
    xor  edx, edx
    xor  edi, edi
.k: mov  dr0, rax
    mov  dr1, rdx
    mov  dr2, rdi
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret
.bad:
    lock inc qword [rel cr_bad]
    mov  rsi, rdx
    jmp  .ok

; zr_fold: Omega <- the run (p, q) = (rax, rdx) as one jump, as the cores do:
; a' = p*a + q*b, b' = q*a + (p - q)*b
zr_fold:
    push rbx
    push rcx
    push rdi
    push r8
    push r9
    push rsi
    mov  r8, rax
    mov  r9, rdx
    lea  rdi, [rel hw_a]                 ; Omega = hw_a:hw_b, 16-byte aligned
    mov  rax, [rdi]
    mov  rdx, [rdi + 8]
.t: mov  rbx, r8
    imul rbx, rax
    mov  rcx, r9
    imul rcx, rdx
    add  rbx, rcx
    mov  rcx, r9
    imul rcx, rax
    mov  rsi, r8
    sub  rsi, r9
    imul rsi, rdx
    add  rcx, rsi
    lock cmpxchg16b [rdi]
    jnz  .t
    lock add qword [rel cr_steps], CR_FOLD
    pop  rsi
    pop  r9
    pop  r8
    pop  rdi
    pop  rcx
    pop  rbx
    ret

; ── the fold over the fabric (gate9s-a: one fabric, fab carries kind 'F') ───
; What leaves: zr_out = every local collapse since fab last took it, composed
; into one jump of the orbit (they commute: (P,Q)(p,q) = (Pp + Qq, Pq + Qp - Qq))
; and its steps n: 24 bytes, no state, nothing that names the machine. fab
; sends it when n is not 0, then sets n to 0 and (P,Q) to (1,0) (+152).
; What comes in: zr_peer (+144), rsi = a peer's p, q, n. Folded into Omega
; only if it is the orbit: n a nonzero multiple of 65536, b^2 + ab - a^2 = +-1.
; It is never given on, so no fold comes back as one's own. eax = 1 if folded.
            align 8
zr_out:     dq 1, 0, 0
zr_pn:      dq 0                         ; peers' folds taken
zr_ps:      dq 0                         ;   and their steps
zr_give:                                 ; rax = p, rdx = q, both kept
    push rbx
    push rcx
    push rsi
    push rdi
    mov  rdi, [rel zr_out]               ; P
    mov  rsi, [rel zr_out + 8]           ; Q
    mov  rbx, rdi
    imul rbx, rax                        ; Pp
    mov  rcx, rsi
    imul rcx, rdx                        ; Qq
    add  rbx, rcx
    imul rdi, rdx                        ; Pq
    imul rsi, rax                        ; Qp
    add  rdi, rsi
    sub  rdi, rcx                        ; Pq + Qp - Qq
    mov  [rel zr_out], rbx
    mov  [rel zr_out + 8], rdi
    add  qword [rel zr_out + 16], CR_FOLD
    pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
    ret
zr_peer:
    push rcx
    push rdx
    push rsi
    xor  eax, eax
    mov  rcx, [rsi + 16]                 ; n
    test rcx, rcx
    jz   .no
    test ecx, CR_FOLD - 1
    jnz  .no
    mov  rdx, [rsi + 8]                  ; q
    mov  rax, [rsi]                      ; p
    mov  rsi, rdx                        ; the norm q^2 + pq - p^2
    imul rsi, rdx
    push rax
    imul rax, rdx
    add  rsi, rax
    pop  rax
    push rax
    imul rax, rax
    sub  rsi, rax
    pop  rax
    inc  rsi
    and  rsi, -3                         ; norm+1 is 0 or 2 (the norm is -1 or +1), nothing else
    jnz  .bad
    call zr_fold
    inc  qword [rel zr_pn]               ; folds taken from the fabric, and their
    add  [rel zr_ps], rcx                ;   steps (`cores` shows both)
    sub  rcx, CR_FOLD                    ; zr_fold counted 65536 of them
    lock add qword [rel cr_steps], rcx
    mov  eax, 1
    jmp  .no
.bad:
    xor  eax, eax
.no:
    pop  rsi
    pop  rdx
    pop  rcx
    ret
