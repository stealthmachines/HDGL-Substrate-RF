; ============================================================================
; field.asm — Layer 2: the field operator 𝓛ₙ(z), in integer x86-64.
;
; No FPU, no SSE, no stored transcendental constants. Every number the field
; needs is derived at init from integers:
;   φ        = F(47)/F(46)               FIRE ladder (ADD only), then one divide
;   π        = 16·atan(1/5) − 4·atan(1/239)   integer series (Machin)
;   ln 2     = Σ 1/(k·2ᵏ)                integer series
;   2^(2^-i) = √ chain from 2            integer square roots
;   sin      = half-angle chain from the quarter turn, then angle addition
;   atan(2^-i) for CORDIC = integer series, in turns
;
; Formats
;   Q30   : signed 64-bit, 1.0 = 2^30            (field constants, trig)
;   turns : unsigned 32-bit, 2^32 = one full turn (2π)  — wraps by itself
;
; Exported (all preserve rbx, rbp, r12–r15):
;   fx_init              derive all constants + sin table
;   fx_mul      rax=a, rdi=b          → rax = a·b >> 30
;   fx_isqrt    rax=u64               → rax = ⌊√rax⌋
;   fx_sin      eax=turns             → rax = sin  (Q30)
;   fx_cos      eax=turns             → rax = cos  (Q30)
;   fx_atan2    rdi=y, rsi=x (i64)    → eax = angle in turns (CORDIC, ADD/shift)
;   fx_log2     rax=x Q30 (>0)        → rax = log2 x (Q30)
;   fx_exp2     rax=y Q30             → rax = 2^y   (Q30)
;   fx_lambda   rax=x (integer ≥1)    → rax = Λφ(x) = ln(x·ln2/lnφ)/lnφ − 1/(2φ)
;   fx_omega    rax=x (integer ≥1)    → rax = Ω(x) = (1 + sin(π·{Λφ(x)}·φ))/2
;   fx_one_eff  edi=n, esi=prime      → rax = 1 + |cos(π·{Λφ(P)}·φ)|·ln P / φ^(n+|β|)
;   fx_L        edi=n, esi=fib, edx=prime, rcx=Ω (Q30)
;                                     → rax = φ^(−1/φ)·√(F·P·2^(n+1))·Ω^(n+1)·1_eff
; ============================================================================

FX_ONE   equ (1 << 30)
FX_TAB   equ 4096                     ; sin table entries per turn

section .text

; ── fx_mul: rax = (rax·rdi) >> 30, signed ────────────────────────────────────
fx_mul:
    push rdx
    imul rdi
    shrd rax, rdx, 30
    pop  rdx
    ret

; ── fx_div: rax = (rax << 30) / rdi, signed ──────────────────────────────────
fx_div:
    push rdx
    push rcx
    mov  rdx, rax
    sar  rdx, 34                       ; high part of rax<<30 (sign-extended)
    shl  rax, 30
    idiv rdi
    pop  rcx
    pop  rdx
    ret

; ── fx_isqrt: rax = ⌊√rax⌋ (unsigned 64-bit), bit by bit, no divide ──────────
fx_isqrt:
    push rbx
    push rcx
    push rdx
    xor  rbx, rbx                      ; result
    mov  rcx, 1
    shl  rcx, 62                       ; highest power of four
.top:
    cmp  rcx, rax
    jbe  .loop
    shr  rcx, 2
    jnz  .top
.loop:
    test rcx, rcx
    jz   .done
    mov  rdx, rbx
    add  rdx, rcx
    cmp  rax, rdx
    jb   .no
    sub  rax, rdx
    shr  rbx, 1
    add  rbx, rcx
    jmp  .nx
.no:
    shr  rbx, 1
.nx:
    shr  rcx, 2
    jmp  .loop
.done:
    mov  rax, rbx
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── fx_sin / fx_cos (eax = turns) ────────────────────────────────────────────
fx_sin:                                ; table + linear interpolation
    push rcx
    push rdx
    push r8
    mov  ecx, eax
    shr  ecx, 20                       ; 4096 entries per turn
    mov  r8d, eax
    shr  r8d, 4
    and  r8d, 0xFFFF                   ; position between entries (Q16)
    lea  rdx, [rel fx_sin_tab]
    movsxd rax, dword [rdx + rcx*4]
    inc  ecx
    and  ecx, FX_TAB - 1
    movsxd rcx, dword [rdx + rcx*4]
    sub  rcx, rax
    imul rcx, r8
    sar  rcx, 16
    add  rax, rcx
    pop  r8
    pop  rdx
    pop  rcx
    ret
fx_cos:
    add  eax, 0x40000000               ; + quarter turn
    jmp  fx_sin

; ── atan series in Q60: rax = atan(1/n) · 2^60, rdi = n ──────────────────────
;   atan(1/n) = Σ (−1)^k / ((2k+1)·n^(2k+1))
fx_atan_inv_q60:
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    mov  r8, rdi
    imul r8, rdi                        ; n²
    mov  rax, 1
    shl  rax, 60
    xor  edx, edx
    div  rdi                            ; power = 2^60 / n
    mov  r9, rax                        ; r9 = 2^60 / n^(2k+1)
    xor  rbx, rbx                       ; sum
    mov  rcx, 1                         ; 2k+1
.l:
    test r9, r9
    jz   .d
    mov  rax, r9
    xor  edx, edx
    div  rcx                            ; term = power/(2k+1)
    test rcx, 2                         ; k odd ⇔ (2k+1) & 2
    jnz  .neg
    add  rbx, rax
    jmp  .nx
.neg:
    sub  rbx, rax
.nx:
    mov  rax, r9
    xor  edx, edx
    div  r8                             ; power /= n²
    mov  r9, rax
    add  rcx, 2
    jmp  .l
.d:
    mov  rax, rbx
    pop  r9
    pop  r8
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── atan(2^-i) in Q60 by series (i ≥ 1): Σ (−1)^k 2^(60−i(2k+1)) / (2k+1) ───
fx_atan_pow2_q60:                      ; edi = i  → rax
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    mov  r8d, edi
    xor  rbx, rbx                       ; sum
    mov  r9, 1                          ; 2k+1
.l:
    mov  rax, r9
    imul rax, r8                        ; i·(2k+1)
    cmp  rax, 60
    jg   .d
    mov  ecx, 60
    sub  ecx, eax
    mov  rax, 1
    shl  rax, cl                        ; 2^(60 − i(2k+1))
    xor  edx, edx
    div  r9
    test r9, 2                          ; k odd
    jnz  .neg
    add  rbx, rax
    jmp  .nx
.neg:
    sub  rbx, rax
.nx:
    add  r9, 2
    jmp  .l
.d:
    mov  rax, rbx
    pop  r9
    pop  r8
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── q60 radians → turns (u32): rax = rad·2^32 / (2π) ─────────────────────────
fx_q60rad_to_turns:
    push rdx
    push rcx
    mov  rdx, rax
    shr  rdx, 32
    shl  rax, 32
    mov  rcx, [rel fx_twopi_q60]
    div  rcx
    pop  rcx
    pop  rdx
    ret

; ── fx_atan2: eax = atan2(rdi=y, rsi=x) in turns, CORDIC vectoring ───────────
fx_atan2:
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    push r10
    mov  r8, rsi                       ; x
    mov  r9, rdi                       ; y
    xor  r10d, r10d                    ; angle (turns)
    ; scale so |x|,|y| < 2^40 (room for the CORDIC gain 1.65)
.scale:
    mov  rax, r8
    cqo
    xor  rax, rdx
    sub  rax, rdx
    mov  rbx, r9
    mov  rcx, rbx
    sar  rcx, 63
    xor  rbx, rcx
    sub  rbx, rcx
    or   rax, rbx
    shr  rax, 40
    jz   .scaled
    sar  r8, 1
    sar  r9, 1
    jmp  .scale
.scaled:
    ; small inputs: scale up so the CORDIC shifts keep their precision
.up:
    mov  rax, r8
    cqo
    xor  rax, rdx
    sub  rax, rdx
    mov  rbx, r9
    mov  rcx, rbx
    sar  rcx, 63
    xor  rbx, rcx
    sub  rbx, rcx
    or   rax, rbx
    jz   .upd
    shr  rax, 39
    jnz  .upd
    shl  r8, 1
    shl  r9, 1
    jmp  .up
.upd:
    test r8, r8
    jns  .right
    neg  r8                            ; rotate by a half turn
    neg  r9
    mov  r10d, 0x80000000
.right:
    xor  ecx, ecx
    lea  rbx, [rel fx_atan_tab]
.it:
    mov  rax, r9
    sar  rax, cl                       ; y >> i
    mov  rdx, r8
    sar  rdx, cl                       ; x >> i
    test r9, r9
    js   .yneg
    add  r8, rax                       ; x += y>>i
    sub  r9, rdx                       ; y -= x>>i
    add  r10d, [rbx + rcx*4]
    jmp  .nx
.yneg:
    sub  r8, rax
    add  r9, rdx
    sub  r10d, [rbx + rcx*4]
.nx:
    inc  ecx
    cmp  ecx, 31
    jb   .it
    mov  eax, r10d
    pop  r10
    pop  r9
    pop  r8
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── fx_log2: rax = log2(rax) for rax Q30 > 0 → Q30 ───────────────────────────
fx_log2:
    push rbx
    push rcx
    push rdx
    push rdi
    test rax, rax
    jg   .pos
    mov  rax, 0x8000000000000000       ; log of ≤ 0: most negative
    jmp  .ret
.pos:
    bsr  rcx, rax
    mov  rbx, rcx
    sub  rbx, 30                        ; integer part
    cmp  ecx, 30
    jae  .shr
    mov  edx, 30
    sub  edx, ecx
    mov  ecx, edx
    shl  rax, cl
    jmp  .norm
.shr:
    sub  ecx, 30
    shr  rax, cl
.norm:                                  ; rax in [1,2) Q30
    shl  rbx, 30
    mov  rdi, rax
    mov  ecx, 30
.bit:
    mov  rax, rdi
    mul  rdi                            ; y² (Q60 in rdx:rax)
    shrd rax, rdx, 30
    mov  rdi, rax
    dec  ecx
    mov  rdx, 1
    shl  rdx, 31                        ; 2.0 in Q30
    cmp  rdi, rdx
    jb   .z
    shr  rdi, 1
    mov  rdx, 1
    shl  rdx, cl
    add  rbx, rdx
.z:
    test ecx, ecx
    jnz  .bit
    mov  rax, rbx
.ret:
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── fx_exp2: rax = 2^(rax) for rax Q30 (signed) → Q30 ────────────────────────
fx_exp2:
    push rbx
    push rcx
    push rdx
    push rdi
    push r8
    push r9
    mov  rbx, rax
    sar  rbx, 30                        ; integer part n (floor)
    mov  r8, rax
    and  r8, FX_ONE - 1                 ; fraction f
    mov  rax, FX_ONE
    lea  r9, [rel fx_pow2_tab]          ; [i] = 2^(2^-i)
    mov  ecx, 1
.b:
    mov  edx, 30
    sub  edx, ecx                       ; bit 29 ↔ 1/2, bit 0 ↔ 2^-30
    bt   r8, rdx
    jnc  .skip
    mov  rdi, [r9 + rcx*8]
    imul rdi
    shrd rax, rdx, 30
.skip:
    inc  ecx
    cmp  ecx, 30
    jbe  .b
    test rbx, rbx                       ; × 2^n
    js   .neg
    cmp  rbx, 32
    jl   .shl
    mov  rax, 0x7FFFFFFFFFFFFFFF
    jmp  .ret
.shl:
    mov  ecx, ebx
    shl  rax, cl
    jmp  .ret
.neg:
    neg  rbx
    cmp  rbx, 63
    jl   .shr
    xor  eax, eax
    jmp  .ret
.shr:
    mov  ecx, ebx
    shr  rax, cl
.ret:
    pop  r9
    pop  r8
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── fx_lambda: rax = Λφ(x), x integer ≥ 1 ────────────────────────────────────
;   Λφ(x) = log2(x / log2φ) / log2φ − 1/(2φ)      (ln2/lnφ = 1/log2φ)
fx_lambda:
    push rdi
    push rbx
    shl  rax, 30
    call fx_log2
    sub  rax, [rel fx_log2_log2phi]
    mov  rdi, [rel fx_log2phi]
    call fx_div
    mov  rbx, [rel fx_phi_inv]
    sar  rbx, 1
    sub  rax, rbx
    pop  rbx
    pop  rdi
    ret

; {Λ} → the turn angle π·{Λ}·φ  (half a turn per unit): eax
fx_frac_angle:                          ; rax = Λ (Q30) → eax turns
    push rdi
    and  rax, FX_ONE - 1                ; {Λ} ∈ [0,1)
    mov  rdi, [rel fx_phi]
    call fx_mul                         ; {Λ}·φ   (half-turns, Q30)
    shl  rax, 1                         ; Q30 half-turns → u32 turns
    pop  rdi
    ret

; ── fx_omega: rax = Ω(x) = (1 + sin(π·{Λφ(x)}·φ)) / 2 ────────────────────────
fx_omega:
    push rdx
    call fx_lambda
    call fx_frac_angle
    call fx_sin
    add  rax, FX_ONE
    sar  rax, 1
    pop  rdx
    ret

; ── fx_one_eff: edi = n, esi = prime → rax = 1_eff ───────────────────────────
fx_one_eff:
    push rbx
    push rcx
    push rdx
    push rdi
    push rsi
    push r12
    push r13
    mov  r12d, edi                      ; n
    mov  r13d, esi                      ; P
    mov  eax, esi
    call fx_omega
    sub  rax, FX_ONE/2                  ; β = Ω(P) − ½
    mov  rbx, rax
    sar  rbx, 63
    xor  rax, rbx
    sub  rax, rbx                       ; |β|
    mov  rbx, r12
    shl  rbx, 30
    add  rbx, rax                       ; n + |β|
    mov  rax, rbx
    mov  rdi, [rel fx_log2phi]
    call fx_mul
    call fx_exp2                        ; φ^(n+|β|)
    mov  rbx, rax
    mov  eax, r13d
    call fx_lambda
    call fx_frac_angle
    call fx_cos
    mov  rcx, rax
    sar  rcx, 63
    xor  rax, rcx
    sub  rax, rcx                       ; |cos(π·{Λ(P)}·φ)|
    mov  rcx, rax
    mov  eax, r13d
    shl  rax, 30
    call fx_log2
    mov  rdi, [rel fx_ln2]
    call fx_mul                         ; ln P
    mov  rdi, rcx
    call fx_mul                         ; |cos|·ln P
    mov  rdi, rbx
    call fx_div                         ; / φ^(n+|β|)
    add  rax, FX_ONE
    pop  r13
    pop  r12
    pop  rsi
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── fx_L: 𝓛ₙ = φ^(−1/φ) · √(F·P·2^(n+1)) · Ω^(n+1) · 1_eff(n,P) ───────────────
;   edi = n, esi = F, edx = P, rcx = Ω (Q30)
fx_L:
    push rbx
    push rdi
    push rsi
    push rdx
    push rcx
    push r12
    push r13
    push r14
    mov  r12d, edi
    mov  r13d, edx
    mov  r14, rcx
    ; √(F·P·2^(n+1)) in Q30: isqrt(v·2^40)·2^10
    mov  eax, esi
    imul rax, rdx
    mov  ecx, r12d
    inc  ecx
    shl  rax, cl                        ; v = F·P·2^(n+1)
    shl  rax, 40
    call fx_isqrt                       ; √v · 2^20
    shl  rax, 10                        ; → Q30
    mov  rdi, [rel fx_phi_coeff]
    call fx_mul
    mov  rbx, rax
    ; Ω^(n+1)
    mov  ecx, r12d
    inc  ecx
    mov  rax, FX_ONE
.pw:
    mov  rdi, r14
    call fx_mul
    dec  ecx
    jnz  .pw
    mov  rdi, rbx
    call fx_mul
    mov  rbx, rax
    mov  edi, r12d
    mov  esi, r13d
    call fx_one_eff
    mov  rdi, rbx
    call fx_mul
    pop  r14
    pop  r13
    pop  r12
    pop  rcx
    pop  rdx
    pop  rsi
    pop  rdi
    pop  rbx
    ret

; ════════════════════════════════════════════════════════════════════════════
; fx_init — derive everything
; ════════════════════════════════════════════════════════════════════════════
fx_init:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    ; φ = F(47)/F(46) from the FIRE ladder (a,b) → (a+b, a)
    mov  rax, 1
    xor  rbx, rbx
    mov  ecx, 46
.fire:
    lea  rdx, [rax + rbx]
    mov  rbx, rax
    mov  rax, rdx
    dec  ecx
    jnz  .fire                          ; rax = F(47), rbx = F(46)
    mov  rdx, rax
    shr  rdx, 34
    shl  rax, 30
    div  rbx
    mov  [rel fx_phi], rax
    mov  rbx, rax
    sub  rbx, FX_ONE
    mov  [rel fx_phi_inv], rbx          ; 1/φ = φ − 1
    mov  rbx, 2*FX_ONE
    sub  rbx, rax
    mov  [rel fx_one_mphi], rbx         ; 1 − 1/φ = 2 − φ
    shl  rax, 30
    call fx_isqrt
    mov  [rel fx_sqrt_phi], rax         ; √φ
    ; π = 16·atan(1/5) − 4·atan(1/239)   (Q60), 2π
    mov  edi, 5
    call fx_atan_inv_q60
    shl  rax, 4
    mov  rbx, rax
    mov  edi, 239
    call fx_atan_inv_q60
    shl  rax, 2
    sub  rbx, rax                       ; π · 2^60 (fits: π < 4 → < 2^62)
    mov  [rel fx_pi_q60], rbx
    shl  rbx, 1
    mov  [rel fx_twopi_q60], rbx
    ; ln 2 = Σ 1/(k·2^k)   (Q60)
    xor  rbx, rbx
    mov  ecx, 1
.ln2:
    mov  rax, 1
    push rcx
    mov  edx, 60
    sub  edx, ecx
    mov  ecx, edx
    shl  rax, cl
    pop  rcx
    xor  edx, edx
    div  rcx
    add  rbx, rax
    inc  ecx
    cmp  ecx, 60
    jb   .ln2
    shr  rbx, 30
    mov  [rel fx_ln2], rbx
    ; 2^(2^-i) by square roots from 2: t0 = 2, t(i) = √t(i−1)
    lea  r12, [rel fx_pow2_tab]
    mov  rax, 2*FX_ONE
    mov  [r12], rax
    mov  ecx, 1
.p2:
    shl  rax, 30
    call fx_isqrt
    mov  [r12 + rcx*8], rax
    inc  ecx
    cmp  ecx, 31
    jb   .p2
    ; log2 φ, log2(log2 φ), φ^(−1/φ) = 2^(−log2φ/φ)
    mov  rax, [rel fx_phi]
    call fx_log2
    mov  [rel fx_log2phi], rax
    call fx_log2
    mov  [rel fx_log2_log2phi], rax
    mov  rax, [rel fx_log2phi]
    mov  rdi, [rel fx_phi_inv]
    call fx_mul
    neg  rax
    call fx_exp2
    mov  [rel fx_phi_coeff], rax
    ; log2 e = 1 / ln 2
    mov  rax, FX_ONE
    mov  rdi, [rel fx_ln2]
    call fx_div
    mov  [rel fx_log2e], rax
    ; CORDIC table: atan(2^-i) in turns; atan(1) = π/4 = 1/8 turn
    lea  r12, [rel fx_atan_tab]
    mov  dword [r12], 0x20000000
    mov  r13d, 1
.at:
    mov  edi, r13d
    call fx_atan_pow2_q60
    call fx_q60rad_to_turns
    mov  [r12 + r13*4], eax
    inc  r13d
    cmp  r13d, 32
    jb   .at
    ; rad (Q16) → turns: 2^16 / (2π) · 2^30 …  stored as Q30 factor
    ;   fx_rad2turn = 2^(32+30) / (2π·2^16)… computed as 2^76 / (2π·2^30)
    mov  rdx, 1 << 12
    xor  eax, eax
    mov  rcx, [rel fx_twopi_q60]
    shr  rcx, 30                        ; 2π in Q30
    div  rcx
    mov  [rel fx_rad2turn], rax         ; turns per radian(Q16), Q30
    ; sin table: half-angle chain from the quarter turn, then angle addition
    ;   c(1/4)=0, s(1/4)=1 ;  c(θ/2) = √((1+c)/2), s(θ/2) = s / (2·c(θ/2))
    lea  r12, [rel fx_hc]               ; cos of 1/2^k turn, k = 2..12
    lea  r13, [rel fx_hs]
    mov  qword [r12 + 2*8], 0
    mov  qword [r13 + 2*8], FX_ONE
    mov  qword [r12 + 1*8], -FX_ONE     ; half turn
    mov  qword [r13 + 1*8], 0
    mov  ecx, 3
.half:
    mov  rax, [r12 + rcx*8 - 8]
    add  rax, FX_ONE
    shl  rax, 29                        ; ((1+c)/2) · 2^30  (Q60)
    call fx_isqrt                       ; → Q30
    mov  [r12 + rcx*8], rax
    mov  rdi, rax
    shl  rdi, 1                         ; 2c
    mov  rax, [r13 + rcx*8 - 8]
    call fx_div                         ; s / 2c
    mov  [r13 + rcx*8], rax
    inc  ecx
    cmp  ecx, 13
    jb   .half
    ; entry i (i/4096 turn): rotate (1,0) by each set bit of i
    lea  r14, [rel fx_sin_tab]
    xor  r15d, r15d
.ent:
    mov  rbx, FX_ONE                    ; c
    xor  rbp, rbp                       ; s
    mov  ecx, 1                         ; bit for 1/2 turn = bit 11 of i
.bits:
    mov  edx, 12
    sub  edx, ecx                       ; bit index 11..0
    bt   r15d, edx
    jnc  .nob
    ; (c,s) ← (c·C − s·S, s·C + c·S)
    mov  rax, rbx
    mov  rdi, [r12 + rcx*8]
    call fx_mul
    mov  r8, rax                        ; c·C
    mov  rax, rbp
    mov  rdi, [r13 + rcx*8]
    call fx_mul
    sub  r8, rax                        ; c·C − s·S
    mov  rax, rbp
    mov  rdi, [r12 + rcx*8]
    call fx_mul
    mov  r9, rax                        ; s·C
    mov  rax, rbx
    mov  rdi, [r13 + rcx*8]
    call fx_mul
    add  r9, rax                        ; s·C + c·S
    mov  rbx, r8
    mov  rbp, r9
.nob:
    inc  ecx
    cmp  ecx, 13
    jb   .bits
    mov  [r14 + r15*4], ebp
    inc  r15d
    cmp  r15d, FX_TAB
    jb   .ent
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

section .bss
alignb 8
fx_phi:           resq 1
fx_phi_inv:       resq 1
fx_one_mphi:      resq 1
fx_sqrt_phi:      resq 1
fx_pi_q60:        resq 1
fx_twopi_q60:     resq 1
fx_ln2:           resq 1
fx_log2e:         resq 1
fx_log2phi:       resq 1
fx_log2_log2phi:  resq 1
fx_phi_coeff:     resq 1
fx_rad2turn:      resq 1
fx_pow2_tab:      resq 32
fx_hc:            resq 14
fx_hs:            resq 14
fx_atan_tab:      resd 32
%ifdef HDGL_METAL
fx_sin_tab        equ 0x0B00000          ; 16 KB, out of low memory (the payload grew toward the EBDA); below 128 MB
%else
fx_sin_tab:       resd FX_TAB
%endif
section .text
