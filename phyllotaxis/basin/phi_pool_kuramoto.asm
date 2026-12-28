; ============================================================================
; phi_pool_kuramoto.asm — Layer 5: the water-glyph basin, in integer x86-64.
;
; A line-for-line port of water_glyphs2/phi_pool_kuramoto.c (kept beside this
; file as the spec) with the same field equations, the same order of work and
; the same two spirals — but no FPU and no SSE: every value is an integer.
;
;   cell state   θ  : u32 turns (2^32 = 2π, wraps by itself)
;                A  : Q16 amplitude, clamped to [0, A_MAX]
;   projections  t_fwd, t_bwd, t_pace, t_spin : Q16 φ-EMAs
;   constants    from layer2_field/field.asm (φ, π, ln2 … derived at init)
;
;   ΔA = −γ·Aᵢ + CF2·Σⱼ Aⱼ·cos(θⱼ−θᵢ) + amp·drive[i]
;   Δθ = ω₀   + (CF2/Aᵢ)·Σⱼ Aⱼ·sin(θⱼ−θᵢ)
;
; Spiral 1 (exogenous): genome_fp → 16 bases {A,C,G,T} → 𝓛₀..𝓛₃ drive.
; Spiral 2 (endogenous): Kuramoto phase quadrants → 4 bases → 𝓛₄..𝓛₇ drive.
; GENOME64 = (d_bits << 32) | genome_fp, where d_bits is the 32-slot readout
; of the settled field (slot fires when its normalised value > √φ).
;
; Integer-specific choices (the C uses doubles):
;   A_EPS = 1e-9 kept: a cell with A = 0 divides by 1e-9 (multiply by 10^9);
;   ε in t_pace is one Q16 step (1/65536) instead of 1e-7.
;   in-place, single-threaded update in z,y,x order (the C's order with one
;   OpenMP thread).
;
; Entry:  pp_run  edi = genome_fp, esi = tick, edx = settle, ecx = update
;         results in pp_res_* (see bss). Needs PP_MEM (16 MB) for GRID=64.
; ============================================================================

%ifndef PP_GRID
%define PP_GRID 64
%endif
PP_N      equ PP_GRID*PP_GRID*PP_GRID
PP_C      equ PP_GRID/2
PP_RQ16   equ PP_GRID*30720              ; R = GRID·0.46875  (Q16)
PP_AMAX   equ 10 << 16                   ; A_MAX = 10
; region offsets (bytes) — each array PP_N × 4
PP_THETA  equ 0
PP_AMP    equ PP_N*4*1
PP_DRIVE  equ PP_N*4*2
PP_FWD    equ PP_N*4*3
PP_BWD    equ PP_N*4*4
PP_PACE   equ PP_N*4*5
PP_SPIN   equ PP_N*4*12 + PP_N*2*12      ; 8 B per cell: spin reaches 10^8 (A_EPS)
PP_INNER  equ PP_N*4*7
PP_DRV    equ PP_N*4*8                   ; 16 B: idx, geo, weight(Q30), pad
PP_DSL    equ PP_N*4*12                  ; 12 B: idx, geo, bin
PP_SIZE   equ PP_SPIN + PP_N*8           ; (dslot list ≤ 2·N entries ·12 B before it)

section .text

; ── pp_theta: eax = Θ(idx=edi, geo=esi) in turns ─────────────────────────────
;   Θ = θ_xy + θ_z + θᵢ/4 + ¼·(fwd/maxF + bwd/maxB + pace/maxP + spin/maxS)
pp_theta:
    push rbx
    push rcx
    push rdx
    mov  rbx, [rel pp_mem]
    mov  ecx, esi
    mov  eax, [rbx + PP_THETA + rdi*4]
    shr  eax, 2
    add  ecx, eax
%macro PP_QUART 2                        ; ecx += (t[idx]/max)·2^30
    movsxd rax, dword [rbx + %1 + rdi*4]
    test rax, rax
    jle  %%z
    shl  rax, 30
    cqo
    idiv qword [rel %2]
    add  ecx, eax
%%z:
%endmacro
    PP_QUART PP_FWD,  pp_maxF
    PP_QUART PP_BWD,  pp_maxB
    PP_QUART PP_PACE, pp_maxP
    mov  rax, [rbx + PP_SPIN + rdi*8]    ; spin is 64-bit
    test rax, rax
    jle  .sz
    shl  rax, 30
    cqo
    idiv qword [rel pp_maxS]
    add  ecx, eax
.sz:
    mov  eax, ecx
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── geometry: inner cells, drive shell, dslot shells ─────────────────────────
pp_precompute:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    ; Bessel radii bz_r[n][m] = BZ[n][m]/BZ[n][3] · R · 0.92   (Q16)
    xor  ecx, ecx
.bz:
    mov  eax, ecx
    or   eax, 3
    lea  rdx, [rel pp_BZ]
    mov  r8d, [rdx + rax*4]              ; BZ[n][3]
    mov  eax, [rdx + rcx*4]
    imul rax, PP_RQ16
    imul rax, 92
    xor  edx, edx
    mov  r9d, 100
    div  r9
    xor  edx, edx
    div  r8
    lea  rdx, [rel pp_bzr]
    mov  [rdx + rcx*8], rax
    inc  ecx
    cmp  ecx, 32
    jb   .bz
    mov  rbx, [rel pp_mem]
    xor  r12d, r12d                      ; inner count
    xor  r13d, r13d                      ; drive count
    xor  r14d, r14d                      ; dslot count
    xor  r15d, r15d                      ; idx = (z·G + y)·G + x
.cell:
    mov  eax, r15d
    xor  edx, edx
    mov  ecx, PP_GRID
    div  ecx
    mov  [rel pp_x], edx
    xor  edx, edx
    div  ecx
    mov  [rel pp_y], edx
    mov  [rel pp_z], eax
    ; d = (x−C, y−C, z−C), d2
    mov  eax, [rel pp_x]
    sub  eax, PP_C
    mov  [rel pp_dx], eax
    mov  eax, [rel pp_y]
    sub  eax, PP_C
    mov  [rel pp_dy], eax
    mov  eax, [rel pp_z]
    sub  eax, PP_C
    mov  [rel pp_dz], eax
    movsxd rax, dword [rel pp_dx]
    imul rax, rax
    movsxd rdx, dword [rel pp_dy]
    imul rdx, rdx
    add  rax, rdx
    movsxd rdx, dword [rel pp_dz]
    imul rdx, rdx
    add  rax, rdx                        ; d2 (integer)
    mov  rbp, rax
    shl  rax, 32                         ; d2 in Q32
    mov  rdx, PP_RQ16
    imul rdx, rdx
    cmp  rax, rdx
    jae  .next                           ; outside the basin
    ; interior (not on the grid boundary) → inner list
    mov  eax, [rel pp_x]
    test eax, eax
    jz   .shells
    cmp  eax, PP_GRID-1
    je   .shells
    mov  eax, [rel pp_y]
    test eax, eax
    jz   .shells
    cmp  eax, PP_GRID-1
    je   .shells
    mov  eax, [rel pp_z]
    test eax, eax
    jz   .shells
    cmp  eax, PP_GRID-1
    je   .shells
    mov  [rbx + PP_INNER + r12*4], r15d
    inc  r12d
.shells:
    ; r (Q16) = √(d2·2^32)
    mov  rax, rbp
    shl  rax, 32
    call fx_isqrt
    mov  [rel pp_r], rax
    ; geo = atan2(dy,dx) + (r>0 ? atan2(√(dx²+dy²), dz) : 0)   (turns)
    xor  esi, esi
    movsxd rdi, dword [rel pp_dy]
    movsxd rax, dword [rel pp_dx]
    mov  rdx, rdi
    or   rdx, rax
    jz   .gz
    mov  rsi, rax
    call fx_atan2
    mov  esi, eax
.gz:
    mov  [rel pp_geo], esi
    test rbp, rbp
    jz   .gdone
    movsxd rax, dword [rel pp_dx]
    imul rax, rax
    movsxd rdx, dword [rel pp_dy]
    imul rdx, rdx
    add  rax, rdx
    shl  rax, 32
    call fx_isqrt                        ; √(dx²+dy²) Q16
    mov  rdi, rax
    movsxd rsi, dword [rel pp_dz]
    shl  rsi, 16
    call fx_atan2
    add  [rel pp_geo], eax
.gdone:
    ; drive shell: 0 ≤ R − r ≤ 6 → weight = e^(−(R−r)²/4)
    mov  rax, PP_RQ16
    sub  rax, [rel pp_r]
    js   .noshell
    cmp  rax, 6 << 16
    jg   .noshell
    imul rax, rax                        ; Q32
    shr  rax, 4                          ; /4, → Q30
    mov  rdi, [rel fx_log2e]
    call fx_mul
    neg  rax
    call fx_exp2
    mov  rcx, r13
    shl  rcx, 4
    mov  [rbx + PP_DRV + rcx], r15d
    mov  edx, [rel pp_geo]
    mov  [rbx + PP_DRV + rcx + 4], edx
    mov  [rbx + PP_DRV + rcx + 8], eax
    inc  r13d
.noshell:
    ; dslot shells: |r − bz_r[n][m]| < 1.5
    xor  ecx, ecx
.ds:
    lea  rdx, [rel pp_bzr]
    mov  rax, [rel pp_r]
    sub  rax, [rdx + rcx*8]
    cqo
    xor  rax, rdx
    sub  rax, rdx
    cmp  rax, 98304                      ; 1.5 in Q16
    jae  .dsn
    lea  rax, [r14 + r14*2]
    mov  [rbx + PP_DSL + rax*4], r15d
    mov  edx, [rel pp_geo]
    mov  [rbx + PP_DSL + rax*4 + 4], edx
    mov  [rbx + PP_DSL + rax*4 + 8], ecx
    inc  r14d
.dsn:
    inc  ecx
    cmp  ecx, 32
    jb   .ds
.next:
    inc  r15d
    cmp  r15d, PP_N
    jb   .cell
    mov  [rel pp_ninner], r12d
    mov  [rel pp_ndrive], r13d
    mov  [rel pp_ndslot], r14d
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ── build_drive_map(genome = edi, tick = esi) ────────────────────────────────
pp_build_drive:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  r12d, edi                       ; genome
    mov  eax, esi
    test eax, eax
    jnz  .t1
    mov  eax, 1
.t1:
    call fx_omega
    mov  r13, rax                        ; Ω(tick)
    shl  eax, 2                          ; tick phase: Ω turns
    mov  r14d, eax
    ; spiral 1: bases, 𝓛 amplitudes (×0.15), θ_k
    xor  ebp, ebp
.s1:
    mov  ecx, ebp
    add  ecx, ecx
    mov  eax, r12d
    shr  eax, cl
    and  eax, 3
    lea  rdx, [rel pp_bases]
    mov  [rdx + rbp*4], eax
    mov  edi, eax
    lea  rdx, [rel pp_fib]
    mov  esi, [rdx + rax*4]
    lea  rdx, [rel pp_prime]
    mov  edx, [rdx + rax*4]
    mov  rcx, r13
    call fx_L
    imul rax, 15
    cqo
    mov  rcx, 100
    idiv rcx
    lea  rdx, [rel pp_Lamp]
    mov  [rdx + rbp*8], rax
    mov  eax, ebp
    shl  eax, 28                         ; k/16 turn
    add  eax, r14d
    lea  rdx, [rel pp_thk]
    mov  [rdx + rbp*4], eax
    inc  ebp
    cmp  ebp, 16
    jb   .s1
    ; spiral 2: K·R·𝓛ₙ·φ^(−j)·0.15, θ = base_j/4 + Ψ
    xor  ebp, ebp
.s2:
    lea  edi, [rbp + 4]
    lea  rdx, [rel pp_fib]
    mov  esi, [rdx + rdi*4]
    lea  rdx, [rel pp_prime]
    mov  edx, [rdx + rdi*4]
    mov  rcx, r13
    call fx_L
    mov  rbx, rax
    mov  eax, [rel pp_lock]
    lea  rdx, [rel pp_lockK]
    mov  rax, [rdx + rax*8]
    mov  rdi, [rel pp_kurR]
    call fx_mul                          ; K·R
    mov  rdi, rbx
    call fx_mul
    mov  rbx, rax
    mov  rax, rbp
    shl  rax, 30
    mov  rdi, [rel fx_log2phi]
    call fx_mul
    neg  rax
    call fx_exp2                         ; φ^(−j)
    mov  rdi, rbx
    call fx_mul
    imul rax, 15
    cqo
    mov  rcx, 100
    idiv rcx
    lea  rdx, [rel pp_k2amp]
    mov  [rdx + rbp*8], rax
    lea  rdx, [rel pp_kbases]
    mov  eax, [rdx + rbp*4]
    shl  eax, 30
    add  eax, [rel pp_kurPsi]
    lea  rdx, [rel pp_k2th]
    mov  [rdx + rbp*4], eax
    inc  ebp
    cmp  ebp, 4
    jb   .s2
    ; every drive-shell cell
    mov  rbx, [rel pp_mem]
    xor  r15d, r15d
.cell:
    cmp  r15d, [rel pp_ndrive]
    jae  .done
    mov  rcx, r15
    shl  rcx, 4
    mov  edi, [rbx + PP_DRV + rcx]
    mov  esi, [rbx + PP_DRV + rcx + 4]
    call pp_theta
    mov  r12d, eax                       ; Θ
    xor  r13, r13                        ; d (Q30)
    xor  ebp, ebp
.k:
    lea  rdx, [rel pp_thk]
    mov  eax, r12d
    sub  eax, [rdx + rbp*4]
    lea  rdx, [rel pp_bases]
    imul eax, [rdx + rbp*4]              ; base·(Θ−θk) — wraps in turns
    call fx_cos
    lea  rdx, [rel pp_Lamp]
    mov  rdi, [rdx + rbp*8]
    call fx_mul
    add  r13, rax
    inc  ebp
    cmp  ebp, 16
    jb   .k
    xor  ebp, ebp
.j:
    lea  eax, [rbp + 4]
    imul eax, r12d                       ; (j+4)·Θ
    lea  rdx, [rel pp_k2th]
    sub  eax, [rdx + rbp*4]
    call fx_cos
    lea  rdx, [rel pp_k2amp]
    mov  rdi, [rdx + rbp*8]
    call fx_mul
    add  r13, rax
    inc  ebp
    cmp  ebp, 4
    jb   .j
    mov  rcx, r15
    shl  rcx, 4
    movsxd rdi, dword [rbx + PP_DRV + rcx + 8]   ; weight
    mov  rax, r13
    call fx_mul
    sar  rax, 14                         ; Q30 → Q16
    mov  edi, [rbx + PP_DRV + rcx]
    mov  [rbx + PP_DRIVE + rdi*4], eax
    inc  r15d
    jmp  .cell
.done:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ── step_wave(damp = rdi, Q30) ───────────────────────────────────────────────
pp_step:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  [rel pp_damp], rdi
    mov  eax, [rel pp_lock]
    lea  rdx, [rel pp_lockG]
    mov  rax, [rdx + rax*8]
    mov  [rel pp_gamma], rax
    mov  qword [rel pp_nF], 1
    mov  qword [rel pp_nB], 1
    mov  qword [rel pp_nP], 1
    mov  qword [rel pp_nS], 1
    mov  rbx, [rel pp_mem]
    xor  r15d, r15d
.cell:
    cmp  r15d, [rel pp_ninner]
    jae  .done
    mov  r14d, [rbx + PP_INNER + r15*4]  ; idx
    mov  r13d, [rbx + PP_THETA + r14*4]  ; θᵢ
    xor  r11, r11                        ; Σ A·cos  (Q46)
    xor  r10, r10                        ; Σ A·sin
%macro PP_NB 1
    lea  rax, [r14 + %1]
    mov  r9d, [rbx + PP_AMP + rax*4]     ; Aⱼ (Q16, ≥ 0)
    mov  r8d, [rbx + PP_THETA + rax*4]
    sub  r8d, r13d                       ; θⱼ − θᵢ
    mov  eax, r8d
    call fx_cos
    imul rax, r9
    add  r11, rax
    mov  eax, r8d
    call fx_sin
    imul rax, r9
    add  r10, rax
%endmacro
    PP_NB 1
    PP_NB -1
    PP_NB PP_GRID
    PP_NB -PP_GRID
    PP_NB PP_GRID*PP_GRID
    PP_NB -PP_GRID*PP_GRID
    sar  r11, 30                         ; sc (Q16)
    sar  r10, 30                         ; ss (Q16)
    movsxd r12, dword [rbx + PP_AMP + r14*4]   ; Aᵢ
    ; dA = (−γ·Aᵢ + CF2·sc + damp·drive) >> 30
    mov  rax, [rel pp_gamma]
    imul rax, r12
    neg  rax
    mov  rbp, rax
    mov  rax, [rel pp_cf2]
    imul rax, r11
    add  rbp, rax
    movsxd rax, dword [rbx + PP_DRIVE + r14*4]
    imul rax, [rel pp_damp]
    add  rbp, rax
    sar  rbp, 30                         ; dA (Q16)
    ; dθ (rad, Q16) = (CF2·ss >> 30) << 16 / max(Aᵢ, 1)
    mov  rax, [rel pp_cf2]
    imul rax, r10
    sar  rax, 30
    mov  rcx, r12
    test rcx, rcx
    jg   .apos
    imul rax, 1000000000                 ; Aᵢ = 0: divide by A_EPS = 1e-9 as in the C
    jmp  .dth                            ; (the angle wraps in turns like fmod 2π)
.apos:
    shl  rax, 16
    cqo
    idiv rcx
.dth:
    mov  r10, rax                        ; dθ
    ; Aᵢ ← clamp(Aᵢ + DT·dA)
    mov  rax, rbp
    imul rax, [rel pp_dt]
    sar  rax, 30
    add  rax, r12
    jns  .a0
    xor  eax, eax
.a0:
    cmp  rax, PP_AMAX
    jle  .a1
    mov  rax, PP_AMAX
.a1:
    mov  [rbx + PP_AMP + r14*4], eax
    mov  r12, rax                        ; A new
    ; θᵢ ← θᵢ + DT·dθ   (radians → turns)
    mov  rax, r10
    imul rax, [rel pp_dt]
    sar  rax, 30
    imul qword [rel fx_rad2turn]
    shrd rax, rdx, 30
    add  eax, r13d
    mov  [rbx + PP_THETA + r14*4], eax
    ; projections (φ-EMA)
%macro PP_EMA 3                          ; %1 array, %2 = new sample reg, %3 max var
    movsxd rax, dword [rbx + %1 + r14*4]
    imul rax, [rel fx_phi_inv]
    mov  rcx, %2
    imul rcx, [rel fx_one_mphi]
    add  rax, rcx
    sar  rax, 30
    cmp  rax, 0x7FFFFFFF
    jle  %%c
    mov  rax, 0x7FFFFFFF
%%c:
    mov  [rbx + %1 + r14*4], eax
    cmp  rax, [rel %3]
    jle  %%m
    mov  [rel %3], rax
%%m:
%endmacro
    PP_EMA PP_FWD, r12, pp_nF
    mov  r9, rax                         ; fwd
    mov  rcx, rbp
    sar  rcx, 63
    xor  rbp, rcx
    sub  rbp, rcx                        ; |dA|
    PP_EMA PP_BWD, rbp, pp_nB
    mov  r8, rax                         ; bwd
    mov  rcx, r10
    sar  rcx, 63
    xor  r10, rcx
    sub  r10, rcx                        ; |dθ|
    mov  rax, [rbx + PP_SPIN + r14*8]    ; 64-bit φ-EMA (no clamp)
    imul rax, [rel fx_phi_inv]
    mov  rcx, r10
    imul rcx, [rel fx_one_mphi]
    add  rax, rcx
    sar  rax, 30
    mov  [rbx + PP_SPIN + r14*8], rax
    cmp  rax, [rel pp_nS]
    jle  .sm
    mov  [rel pp_nS], rax
.sm:
    ; pace = fwd / (bwd + ε)
    mov  rax, r9
    shl  rax, 16
    lea  rcx, [r8 + 1]
    cqo
    idiv rcx
    cmp  rax, 0x7FFFFFFF
    jle  .pc
    mov  rax, 0x7FFFFFFF
.pc:
    mov  [rbx + PP_PACE + r14*4], eax
    cmp  rax, [rel pp_nP]
    jle  .pm
    mov  [rel pp_nP], rax
.pm:
    inc  r15d
    jmp  .cell
.done:
    mov  rax, [rel pp_nF]
    mov  [rel pp_maxF], rax
    mov  rax, [rel pp_nB]
    mov  [rel pp_maxB], rax
    mov  rax, [rel pp_nP]
    mov  [rel pp_maxP], rax
    mov  rax, [rel pp_nS]
    mov  [rel pp_maxS], rax
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ── extract_dslots → pp_ds[32] (Q16) ─────────────────────────────────────────
pp_extract:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    lea  rdi, [rel pp_sum]
    mov  ecx, 64
    xor  eax, eax
    rep  stosq                           ; sums + counts
    mov  rbx, [rel pp_mem]
    xor  r15d, r15d
.e:
    cmp  r15d, [rel pp_ndslot]
    jae  .avg
    lea  rax, [r15 + r15*2]
    mov  edi, [rbx + PP_DSL + rax*4]
    mov  esi, [rbx + PP_DSL + rax*4 + 4]
    mov  r12d, [rbx + PP_DSL + rax*4 + 8] ; bin
    mov  r13d, edi
    call pp_theta
    mov  ecx, r12d
    shr  ecx, 2                          ; n
    imul eax, ecx
    call fx_cos
    cqo
    xor  rax, rdx
    sub  rax, rdx
    add  rax, 107374182                  ; |cos(nΘ)| + 0.1
    movsxd rcx, dword [rbx + PP_AMP + r13*4]
    imul rax, rcx
    sar  rax, 30
    lea  rdx, [rel pp_sum]
    add  [rdx + r12*8], rax
    lea  rdx, [rel pp_cnt]
    inc  qword [rdx + r12*8]
    inc  r15d
    jmp  .e
.avg:
    xor  ecx, ecx
.a:
    lea  rdx, [rel pp_cnt]
    mov  r8, [rdx + rcx*8]
    xor  eax, eax
    test r8, r8
    jz   .s
    lea  rdx, [rel pp_sum]
    mov  rax, [rdx + rcx*8]
    cqo
    idiv r8
.s:
    lea  rdx, [rel pp_ds]
    mov  [rdx + rcx*8], rax
    inc  ecx
    cmp  ecx, 32
    jb   .a
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ── update_kuramoto(tick = edi) from pp_ds ───────────────────────────────────
pp_kuramoto:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  eax, edi
    and  eax, 0xFF
    shl  rax, 32
    xor  edx, edx
    mov  ecx, 255
    div  rcx
    mov  r14d, eax                       ; tp (turns)
    xor  r12, r12                        ; re (Q16·Q30)
    xor  r13, r13                        ; im
    xor  ebp, ebp
.j:
    lea  rdx, [rel pp_ds]
    mov  rax, rbp
    shl  rax, 5
    mov  rbx, [rdx + rax]
    add  rbx, [rdx + rax + 8]
    add  rbx, [rdx + rax + 16]
    add  rbx, [rdx + rax + 24]
    sar  rbx, 2                          ; A_j (Q16)
    mov  eax, ebp
    shl  eax, 30
    add  eax, r14d                       ; p_j
    lea  rdx, [rel pp_pj]
    mov  [rdx + rbp*4], eax
    mov  r15d, eax
    call fx_cos
    imul rax, rbx
    add  r12, rax
    mov  eax, r15d
    call fx_sin
    imul rax, rbx
    add  r13, rax
    inc  ebp
    cmp  ebp, 4
    jb   .j
    sar  r12, 32                         ; /4 and Q46 → Q16
    sar  r13, 32
    ; R = √(re² + im²)   (Q16) → stored Q30
    mov  rax, r12
    imul rax, rax
    mov  rcx, r13
    imul rcx, rcx
    add  rax, rcx
    call fx_isqrt
    shl  rax, 14
    mov  [rel pp_kurR], rax
    mov  rdi, r13
    mov  rsi, r12
    mov  rax, r12
    or   rax, r13
    jz   .z
    call fx_atan2
    jmp  .ps
.z:
    xor  eax, eax
.ps:
    mov  [rel pp_kurPsi], eax
    xor  ebp, ebp
.b:
    lea  rdx, [rel pp_pj]
    mov  eax, [rdx + rbp*4]
    sub  eax, [rel pp_kurPsi]
    shr  eax, 30
    lea  rdx, [rel pp_kbases]
    mov  [rdx + rbp*4], eax
    inc  ebp
    cmp  ebp, 4
    jb   .b
    ; lock state from max spin: >1 PLUCK, >0.1 SUSTAIN, >0.01 FINETUNE, else LOCK
    mov  rax, [rel pp_maxS]
    xor  ecx, ecx
    cmp  rax, 65536
    jg   .ls
    inc  ecx
    cmp  rax, 6553
    jg   .ls
    inc  ecx
    cmp  rax, 655
    jg   .ls
    inc  ecx
.ls:
    mov  [rel pp_lock], ecx
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ── pp_run(genome=edi, tick=esi, settle=edx, update=ecx) ─────────────────────
pp_run:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  [rel pp_res_genome], edi
    mov  [rel pp_tick], esi
    mov  [rel pp_S], edx
    mov  [rel pp_U], ecx
    ; constants from the field layer
    mov  rax, 196
    shl  rax, 30
    xor  edx, edx
    mov  ecx, 10000
    div  rcx
    mov  [rel pp_cf2], rax               ; (0.35·0.4)² = 0.0196
    mov  rax, 2
    shl  rax, 30
    xor  edx, edx
    mov  ecx, 5
    div  rcx
    mov  [rel pp_dt], rax                ; DT = 0.4
    lea  rdi, [rel pp_lockK]
    lea  rsi, [rel pp_lockKn]
    xor  ecx, ecx
.lk:
    mov  rax, [rsi + rcx*8]              ; K·10, γ·1000 as integers
    shl  rax, 30
    xor  edx, edx
    mov  r8, 10
    div  r8
    mov  [rdi + rcx*8], rax
    lea  r9, [rel pp_lockGn]
    mov  rax, [r9 + rcx*8]
    shl  rax, 30
    xor  edx, edx
    mov  r8, 1000
    div  r8
    lea  r9, [rel pp_lockG]
    mov  [r9 + rcx*8], rax
    inc  ecx
    cmp  ecx, 4
    jb   .lk
    ; clear the region, reset state
    mov  rdi, [rel pp_mem]
    mov  rcx, PP_N*7
    xor  eax, eax
    rep  stosd
    mov  rdi, [rel pp_mem]
    add  rdi, PP_SPIN
    mov  rcx, PP_N
    rep  stosq
    mov  dword [rel pp_lock], 0
    mov  qword [rel pp_kurR], 0
    mov  dword [rel pp_kurPsi], 0
    lea  rdi, [rel pp_kbases]
    mov  ecx, 4
    rep  stosd
    mov  qword [rel pp_maxF], 1
    mov  qword [rel pp_maxB], 1
    mov  qword [rel pp_maxP], 1
    mov  qword [rel pp_maxS], 1
    call pp_precompute
    ; seed: centre impulse A = 0.1, θ = Ω(genome & 0xFFFF)·2π
    mov  rbx, [rel pp_mem]
    mov  r12d, ((PP_C*PP_GRID)+PP_C)*PP_GRID + PP_C
    mov  dword [rbx + PP_AMP + r12*4], 6554
    mov  eax, [rel pp_res_genome]
    and  eax, 0xFFFF
    jnz  .gs
    mov  eax, 1
.gs:
    call fx_omega
    shl  eax, 2
    mov  [rbx + PP_THETA + r12*4], eax
    mov  edi, [rel pp_res_genome]
    mov  esi, [rel pp_tick]
    call pp_build_drive
    ; settle: amp = sin(2π·s/(S/4))·0.08 + 0.04
    xor  r13d, r13d
    mov  qword [rel pp_step_n], 0
.settle:
    cmp  r13d, [rel pp_S]
    jae  .sd
    mov  rax, r13
    shl  rax, 34
    xor  edx, edx
    mov  ecx, [rel pp_S]
    div  rcx
    call fx_sin
    imul rax, 8
    cqo
    mov  rcx, 100
    idiv rcx
    add  rax, 42949673                   ; 0.04
    mov  rdi, rax
    call pp_step
    inc  qword [rel pp_step_n]
    inc  r13d
    jmp  .settle
.sd:
    call pp_extract
    mov  edi, [rel pp_tick]
    call pp_kuramoto
    mov  eax, [rel pp_lock]
    mov  [rel pp_res_lock1], eax
    call pp_pack_bases
    mov  [rel pp_res_bases1], eax
    mov  rax, [rel pp_kurR]
    mov  [rel pp_res_R1], rax
    mov  rax, [rel pp_maxS]
    mov  [rel pp_res_spin1], rax
    mov  edi, [rel pp_res_genome]
    mov  esi, [rel pp_tick]
    call pp_build_drive
    ; update: amp = 0.06 + 0.02·sin(2π·step/512)
    xor  r13d, r13d
.upd:
    cmp  r13d, [rel pp_U]
    jae  .ud
    mov  rax, [rel pp_step_n]
    shl  eax, 23
    call fx_sin
    imul rax, 2
    cqo
    mov  rcx, 100
    idiv rcx
    add  rax, 64424509                   ; 0.06
    mov  rdi, rax
    call pp_step
    inc  qword [rel pp_step_n]
    inc  r13d
    jmp  .upd
.ud:
    call pp_extract
    ; normalise to max 2.0; bit i fires when value > √φ
    mov  rbx, 1
    xor  ecx, ecx
    lea  rsi, [rel pp_ds]
.mx:
    cmp  [rsi + rcx*8], rbx
    jle  .mn
    mov  rbx, [rsi + rcx*8]
.mn:
    inc  ecx
    cmp  ecx, 32
    jb   .mx
    xor  r12d, r12d                      ; d_bits
    xor  ecx, ecx
.nb:
    mov  rax, [rsi + rcx*8]
    shl  rax, 31                         ; ds·2 (Q46)
    mov  rdx, [rel fx_sqrt_phi]
    imul rdx, rbx                        ; √φ·max (Q46)
    cmp  rax, rdx
    jle  .nf
    bts  r12d, ecx
.nf:
    mov  rax, [rsi + rcx*8]
    shl  rax, 17
    cqo
    idiv rbx
    mov  [rsi + rcx*8], rax              ; scaled (Q16, max 2.0)
    inc  ecx
    cmp  ecx, 32
    jb   .nb
    mov  [rel pp_res_dbits], r12d
    mov  edi, [rel pp_tick]
    call pp_kuramoto
    mov  eax, [rel pp_lock]
    mov  [rel pp_res_lock2], eax
    call pp_pack_bases
    mov  [rel pp_res_bases2], eax
    mov  rax, [rel pp_kurR]
    mov  [rel pp_res_R2], rax
    mov  rax, [rel pp_maxS]
    mov  [rel pp_res_spin2], rax
    mov  eax, [rel pp_res_dbits]
    shl  rax, 32
    mov  ecx, [rel pp_res_genome]
    or   rax, rcx
    mov  [rel pp_res_genome64], rax
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

pp_pack_bases:                           ; eax = b0 | b1<<2 | b2<<4 | b3<<6
    push rcx
    push rdx
    lea  rdx, [rel pp_kbases]
    mov  eax, [rdx + 12]
    shl  eax, 2
    or   eax, [rdx + 8]
    shl  eax, 2
    or   eax, [rdx + 4]
    shl  eax, 2
    or   eax, [rdx]
    pop  rdx
    pop  rcx
    ret

section .rodata
alignb 4
pp_BZ:    dd 24048, 55201,  86537, 117915     ; Bessel zeros ×10⁴ (the C's table)
          dd 38317, 70156, 101735, 133237
          dd 51356, 84172, 116198, 147960
          dd 63802, 97610, 130152, 162235
          dd 75883,110647, 143725, 176160
          dd 87715,123386, 157002, 189801
          dd 99361,135893, 170038, 203208
          dd 110864,147960,182876, 216415
pp_fib:   dd 1,1,2,3,5,8,13,21
pp_prime: dd 2,3,5,7,11,13,17,19
alignb 8
pp_lockKn: dq 50, 30, 20, 18                  ; K ×10   PLUCK SUSTAIN FINETUNE LOCK
pp_lockGn: dq 5, 8, 10, 12                    ; γ ×1000

section .bss
alignb 8
pp_mem:        resq 1
pp_bzr:        resq 32
pp_Lamp:       resq 16
pp_k2amp:      resq 4
pp_lockK:      resq 4
pp_lockG:      resq 4
HIRES pp_sum, 32 * 8                     ; (high bss: low memory is full)
HIRES pp_cnt, 32 * 8
HIRES pp_ds, 32 * 8
pp_cf2:        resq 1
pp_dt:         resq 1
pp_gamma:      resq 1
pp_damp:       resq 1
pp_maxF:       resq 1
pp_maxB:       resq 1
pp_maxP:       resq 1
pp_maxS:       resq 1
pp_nF:         resq 1
pp_nB:         resq 1
pp_nP:         resq 1
pp_nS:         resq 1
pp_kurR:       resq 1
pp_r:          resq 1
pp_step_n:     resq 1
pp_res_R1:     resq 1
pp_res_R2:     resq 1
pp_res_spin1:  resq 1
pp_res_spin2:  resq 1
pp_res_genome64: resq 1
pp_bases:      resd 16
pp_thk:        resd 16
pp_k2th:       resd 4
pp_kbases:     resd 4
pp_pj:         resd 4
pp_kurPsi:     resd 1
pp_lock:       resd 1
pp_tick:       resd 1
pp_S:          resd 1
pp_U:          resd 1
pp_x:          resd 1
pp_y:          resd 1
pp_z:          resd 1
pp_dx:         resd 1
pp_dy:         resd 1
pp_dz:         resd 1
pp_geo:        resd 1
pp_ninner:     resd 1
pp_ndrive:     resd 1
pp_ndslot:     resd 1
pp_res_genome: resd 1
pp_res_dbits:  resd 1
pp_res_lock1:  resd 1
pp_res_lock2:  resd 1
pp_res_bases1: resd 1
pp_res_bases2: resd 1
section .text
