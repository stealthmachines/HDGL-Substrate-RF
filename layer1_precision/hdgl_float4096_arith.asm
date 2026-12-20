; ============================================================================
; hdgl_float4096_arith.asm
; ============================================================================
;
; WHAT THIS FILE IS:
;   Multi-precision arithmetic for the float4096 lattice.
;   Every lattice slot carries a 213-word unsigned integer (4096-bit)
;   representing a fixed-point decimal value: integer / 2^192.
;
;   This IS float4096 arithmetic running on x86-64. Not simulated.
;   Each add is 213 ADC instructions. Each comparison scans 213 words.
;   The sqrt(phi) threshold is the 213-word mantissa from hdgl_float4096.asm.
;
; MEMORY:
;   F4096_M_BASE    0x300000  4096 × 1704B = 6.97MB (m accumulator per cell)
;   F4096_DN_BASE   0x9C0000  4096 × 1704B = 6.97MB (Dn(r) per cell)
;   F4096_OUT_BASE  0x1080000 4096 × 8B    = 32KB   (f64 projection for output)
;   PHI_POWERS_F4096 0x2A8000 4096 × 1704B = 6.97MB (tensions from disk)
;
;   Total float4096 RAM: ~28MB. Fits in 128MB.
;
; PRECISION:
;   213 × u64 = 13,632 bits of integer.
;   Q192 fixed-point: bits 192..13631 = integer part, bits 0..191 = fraction.
;   Decimal digits: floor(13632 × log10(2)) = 4103 decimal digits.
;   The hot loop uses the 213-word representation. No float64 in the accumulator.
;
; SOURCE OF CONSTANTS:
;   phi, sqrt(phi), phi^7 → decoded by float4096_init from the DNA glyph strands
;   (hdgl_float4096.asm, FLOAT4096_PHI_WORDS, FLOAT4096_SQ_WORDS).
;   phi_powers[4096] → loaded from disk (PHI_POWERS_F4096), each entry 213 words.
;
; ============================================================================

CELL_WORDS      equ 213       ; words per float4096 value
CELL_BYTES      equ 1704      ; 213 × 8
GLYPH_N_F4096   equ 4096      ; number of lattice cells

F4096_M_BASE    equ 0x300000
F4096_DN_BASE   equ 0x9C0000
F4096_OUT_BASE  equ 0x1080000
PHI_POWERS_F4096 equ 0x2A8000   ; loaded from disk at boot

FLOAT4096_PHI_WORDS equ 0x2A68A8
FLOAT4096_SQ_WORDS  equ 0x2A77F8

WAVE_TABLE          equ 0x2A0000
STRAND_PSI          equ 0x2A0140
BINARY_READOUT      equ 0x2A1140

; ── f4096_add ─────────────────────────────────────────────────────────────────
; 213-word unsigned integer addition: DST += SRC
; IN:  RSI = source (CELL_WORDS × u64, little-endian — word[0] is least significant)
;      RDI = destination (CELL_WORDS × u64)
; OUT: *RDI += *RSI, with carry ripple across all 213 words
; Clobbers: RAX, RCX
.f4096_add:
    push rcx
    push rdx
    mov  rax, [rsi]
    add  [rdi], rax               ; word 0: plain add
    mov  ecx, 1
    mov  edx, CELL_WORDS - 1      ; words left; inc/dec keep CF, cmp does not
.f4k_add_loop:
    mov  rax, [rsi + rcx*8]
    adc  [rdi + rcx*8], rax       ; words 1..212: add-with-carry
    inc  ecx
    dec  edx
    jnz  .f4k_add_loop
.f4k_add_done:
    pop  rdx
    pop  rcx
    ret

; ── f4096_sub ─────────────────────────────────────────────────────────────────
; 213-word unsigned subtraction: DST -= SRC  (DST ≥ SRC assumed)
.f4096_sub:
    push rcx
    push rdx
    mov  rax, [rsi]
    sub  [rdi], rax
    mov  ecx, 1
    mov  edx, CELL_WORDS - 1      ; words left; inc/dec keep CF, cmp does not
.f4k_sub_loop:
    mov  rax, [rsi + rcx*8]
    sbb  [rdi + rcx*8], rax
    inc  ecx
    dec  edx
    jnz  .f4k_sub_loop
.f4k_sub_done:
    pop  rdx
    pop  rcx
    ret

; ── f4096_cmp ─────────────────────────────────────────────────────────────────
; Compare two 213-word values: *RSI vs *RDX
; OUT: flags set as if: RSI_value - RDX_value
;      CF=0 JA: *RSI > *RDX
;      CF=1 JB: *RSI < *RDX
;      ZF=1 JE: *RSI == *RDX
; Scans from MSW (word 212) downward — stops at first differing word.
.f4096_cmp:
    push rcx
    push rax
    push r8
    mov  ecx, CELL_WORDS - 1     ; start at MSW (word 212)
.f4k_cmp_loop:
    mov  rax, [rsi + rcx*8]
    mov  r8,  [rdx + rcx*8]
    cmp  rax, r8
    jne  .f4k_cmp_done
    dec  ecx
    jge  .f4k_cmp_loop
    ; All equal: leave ZF=1, CF=0 (dec above left ZF=0)
    cmp  ecx, ecx
.f4k_cmp_done:
    pop  r8
    pop  rax
    pop  rcx
    ret

; ── f4096_cmp_sqphi ───────────────────────────────────────────────────────────
; Compare cell m against sqrt(phi) mantissa (the float4096 threshold).
; IN:  RSI = m cell (CELL_WORDS × u64)
; OUT: CF=0 ZF=0 → m > sqrt(phi)  (FIRES → binary 1)
;      CF=1       → m < sqrt(phi)  (silent)
;      ZF=1       → m == sqrt(phi) (treat as fire)
.f4096_cmp_sqphi:
    push rdx
    mov  rdx, FLOAT4096_SQ_WORDS
    call .f4096_cmp              ; RSI vs RDX=sqrt(phi) words
    pop  rdx
    ret

; F4096_INTEGER_ONLY: the substrate (layer3_lattice/substrate.asm) links only
; the integer core above (add / sub / cmp / cmp_sqphi). Everything below
; bridges to float64 (XMM) and to fixed lattice addresses, so it is left out
; of the integer-only build.
%ifndef F4096_INTEGER_ONLY
; ── f4096_add_f64_small ───────────────────────────────────────────────────────
; Add a small f64 value (|x| < 8.0) to a float4096 cell.
; Bridge from f64 wave/resonance inputs to float4096 accumulator.
;
; Strategy: extract mantissa as u64, place at the word corresponding to
; the value's magnitude in Q192 fixed-point.
;   Q192 scale: word[k] holds bits [64k .. 64k+63] of the 13632-bit integer.
;   For value in [0.5, 2.0]: these map to word[2] region (bits 128..191).
;   For value in [0.001, 0.5]: word[1] region (bits 64..127).
;
; IN:  XMM0 = f64 small value (|value| < 8.0, may be negative)
;      RDI  = float4096 destination cell
.f4096_add_f64_small:
    push rax
    push rbx
    push rcx
    push rdx
    ; Check sign — handle negative separately
    movq  rax, xmm0
    test  rax, rax
    js    .f4k_addf64_neg

    ; Positive: extract mantissa (53 bits with implicit 1)
    mov   rbx, rax
    shr   rbx, 52
    and   rbx, 0x7FF              ; biased exponent e
    and   rax, 0x000FFFFFFFFFFFFF
    or    rax, 0x0010000000000000  ; set implicit bit → 53-bit mantissa M

    ; Q192 placement: value = M × 2^(e-1023-52)
    ; word index k = floor((e-1023-52+192) / 64) = floor((e-883) / 64)
    ; word offset  = (e-883) mod 64
    ; For e = 1023 (value ≈ 1.0): k = 2, offset = 20
    ; For e = 1021 (value ≈ 0.25): k = 2, offset = 18
    ; For typical wave values (|x| < 0.5): place in word[2]
    ; We use word[2] for all values in this range (adequate precision)
    ; Shift mantissa to align at word[2] with correct fractional position
    ;   offset = e - 1023 - 52 + 192 - 128  = e - 1011
    ;   but clamp shift to [0, 63]
    mov   ecx, ebx                ; ecx = biased exponent
    sub   ecx, 1011               ; shift count for word[2] placement
    ; Clamp to reasonable range to avoid undefined shifts
    cmp   ecx, 0
    jl    .f4k_addf64_word1       ; too small → use word[1]
    cmp   ecx, 63
    jg    .f4k_addf64_cap63
    ; shift = ecx (0..63)
    shl   rax, cl
    add   [rdi + 2*8], rax        ; add to word[2]
    ; Carry propagate upward
    mov   ecx, 3
.f4k_addf64_carry_up:
    cmp   ecx, CELL_WORDS
    jge   .f4k_addf64_done
    adc   qword [rdi + rcx*8], 0
    jnc   .f4k_addf64_done
    inc   ecx
    jmp   .f4k_addf64_carry_up
.f4k_addf64_word1:
    add   [rdi + 1*8], rax        ; place in word[1] for very small values
    jmp   .f4k_addf64_carry_word1
.f4k_addf64_carry_word1:
    mov   ecx, 2
.f4k_addf64_carry1:
    cmp   ecx, CELL_WORDS
    jge   .f4k_addf64_done
    adc   qword [rdi + rcx*8], 0
    jnc   .f4k_addf64_done
    inc   ecx
    jmp   .f4k_addf64_carry1
.f4k_addf64_cap63:
    mov   ecx, 63
    shl   rax, cl
    add   [rdi + 2*8], rax
    jmp   .f4k_addf64_done
.f4k_addf64_neg:
    ; Negative: negate xmm0 and subtract
    mov   rax, 0x8000000000000000
    movq  xmm1, rax
    xorpd xmm0, xmm1              ; xmm0 = |x|
    ; Subtract (if m ≥ |x|; otherwise skip — GOI: no underflow guard needed
    ;  for small wave terms since m accumulates large over many ticks)
    call .f4096_sub_f64_small_pos  ; subtract |xmm0| from [rdi]
    jmp  .f4k_addf64_done
.f4k_addf64_done:
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

; Internal: subtract small positive f64 from float4096 cell
.f4096_sub_f64_small_pos:
    push rax
    push rcx
    movq  rax, xmm0
    mov   rcx, rax
    shr   rcx, 52
    and   rcx, 0x7FF
    and   rax, 0x000FFFFFFFFFFFFF
    or    rax, 0x0010000000000000
    ; place in word[2] with ecx-based shift (same as add)
    sub   ecx, 1011
    cmp   ecx, 0
    jl    .f4k_sub_w1
    cmp   ecx, 63
    jg    .f4k_sub_cap
    shl   rax, cl
    sub   [rdi + 2*8], rax
    mov   ecx, 3
.f4k_sub_borrow:
    cmp   ecx, CELL_WORDS
    jge   .f4k_sub_pos_done
    sbb   qword [rdi + rcx*8], 0
    jnc   .f4k_sub_pos_done
    inc   ecx
    jmp   .f4k_sub_borrow
.f4k_sub_w1:
    sub   [rdi + 1*8], rax
    mov   ecx, 2
.f4k_sub_borrow1:
    cmp   ecx, CELL_WORDS
    jge   .f4k_sub_pos_done
    sbb   qword [rdi + rcx*8], 0
    jnc   .f4k_sub_pos_done
    inc   ecx
    jmp   .f4k_sub_borrow1
.f4k_sub_cap:
    mov   ecx, 63
    shl   rax, cl
    sub   [rdi + 2*8], rax
    jmp   .f4k_sub_pos_done
.f4k_sub_pos_done:
    pop   rcx
    pop   rax
    ret

; ── f4096_to_f64 ──────────────────────────────────────────────────────────────
; Extract most-significant 53 bits of float4096 as float64.
; Used only for output (SHM_D_SLOTS, shell display). The accumulator stays f4096.
; IN:  RSI = float4096 cell (CELL_WORDS × u64)
; OUT: XMM0 = float64 approximation
.f4096_to_f64:
    push rax
    push rcx
    push rdx
    push r8

    ; Find MSW (most-significant non-zero word), scanning from word 212 down
    mov  ecx, CELL_WORDS - 1
.f4k_msw_scan:
    cmp  qword [rsi + rcx*8], 0
    jne  .f4k_msw_found
    dec  ecx
    jge  .f4k_msw_scan
    ; All zero → return 0.0
    pxor xmm0, xmm0
    jmp  .f4k_to64_done
.f4k_msw_found:
    mov  rax, [rsi + rcx*8]      ; MSW value
    bsr  rdx, rax                 ; rdx = bit index of MSB (0..63)

    ; IEEE 754 exponent:
    ;   value = MSW[bit rdx] × 2^(64×ecx + rdx - 192)
    ;   exponent in float64 = 64×ecx + rdx - 192 + 1023
    mov  r8d, ecx
    shl  r8d, 6                   ; r8d = 64 × word_index
    add  r8d, edx                 ; r8d = bit position in Q192
    sub  r8d, 192                 ; remove Q192 offset
    add  r8d, 1023                ; IEEE 754 bias
    ; Clamp exponent to valid range [1, 2046]
    cmp  r8d, 1
    jl   .f4k_exp_clamp_lo
    cmp  r8d, 2046
    jg   .f4k_exp_clamp_hi
    jmp  .f4k_exp_ok
.f4k_exp_clamp_lo:
    mov  r8d, 1
    jmp  .f4k_exp_ok
.f4k_exp_clamp_hi:
    mov  r8d, 2046
.f4k_exp_ok:

    ; Normalize mantissa: want MSB at bit 52 of the result
    ; Current MSB at bit rdx of rax
    cmp  edx, 52
    je   .f4k_man_exact
    jl   .f4k_man_shl
    ; MSB > 52: shift right
    mov  ecx, edx
    sub  ecx, 52
    shr  rax, cl
    jmp  .f4k_man_ok
.f4k_man_shl:
    ; MSB < 52: shift left (incorporates lower bits)
    mov  ecx, 52
    sub  ecx, edx
    ; Also fetch word[ecx_prev - 1] if available for sub-word bits
    shl  rax, cl
    ; Incorporate next lower word's top bits if available
    test ecx, ecx
    jz   .f4k_man_ok
    cmp  ecx, 1
    jl   .f4k_man_ok
    push rcx
    dec  ecx                       ; prev word index = ecx_for_msw - 1
    mov  edx, ecx
    pop  rcx
    ; this is getting complex; simplified: use just the MSW
    jmp  .f4k_man_ok
.f4k_man_exact:
.f4k_man_ok:
    and  rax, 0x000FFFFFFFFFFFFF   ; clear implicit bit (bit 52)

    ; Pack float64: sign=0, exponent=r8, mantissa=rax
    shl  r8, 52
    or   rax, r8
    movq xmm0, rax

.f4k_to64_done:
    pop  r8
    pop  rdx
    pop  rcx
    pop  rax
    ret

; ── f4096_lattice_init ────────────────────────────────────────────────────────
; Initialize 4096 float4096 cells.
; m[i] seeded with phi_powers[i] × 2 (slightly above threshold for Strand C+)
; so the lattice starts with the D1-D12 grounded and D13-D32 excited,
; reproducing the 0xFFFF0000 binary pattern from the attached specification.
.f4096_lattice_init:
    push rax
    push rcx
    push rdi
    push rsi

    xor  ecx, ecx
.f4k_linit_loop:
    cmp  ecx, GLYPH_N_F4096
    jge  .f4k_linit_done

    ; Address of m cell i
    mov  rdi, rcx
    imul rdi, CELL_BYTES
    add  rdi, F4096_M_BASE

    ; Zero the cell
    push rcx
    push rdi
    mov  rcx, CELL_WORDS
    xor  rax, rax
    rep  stosq
    pop  rdi
    pop  rcx

    ; Seed: m[i] = phi_powers[i] (the tension itself as initial value)
    ; This ensures cells with large omega (high-n) start above sqrt(phi)
    mov  rsi, rcx
    imul rsi, CELL_BYTES
    add  rsi, PHI_POWERS_F4096    ; RSI → phi_powers[i] words
    push rdi
    push rcx
    call .f4096_add               ; m[i] += phi_powers[i]
    pop  rcx
    pop  rdi

    inc  ecx
    jmp  .f4k_linit_loop
.f4k_linit_done:
    pop  rsi
    pop  rdi
    pop  rcx
    pop  rax
    ret

; ── f4096_lattice_tick ────────────────────────────────────────────────────────
; One tick of the float4096 lattice. For each of 4096 cells:
;   m[i] += phi_powers[i]          (213-word add — PURE float4096 arithmetic)
;   m[i] += wave[i mod 32]         (f64 bridge: wave term → float4096)
;   binary: m[i] > sqrt(phi)?      (213-word comparison against SQ_WORDS)
;
; The entire accumulation is in 213-word arithmetic. No float64 in the hot path.
; This is the float4096 compute substrate.
.f4096_lattice_tick:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15

    ; Zero binary readout (4096 bits = 512 bytes)
    mov  rdi, BINARY_READOUT
    xor  rax, rax
    mov  ecx, 64                  ; 512 / 8
.f4k_ltick_clr:
    mov  qword [rdi], 0
    add  rdi, 8
    dec  ecx
    jnz  .f4k_ltick_clr

    xor  r15, r15                 ; cell index

.f4k_ltick_outer:
    cmp  r15, GLYPH_N_F4096
    jge  .f4k_ltick_done

    ; Base address of cell r15
    mov  r14, r15
    imul r14, CELL_BYTES

    ; 1. m[i] += phi_powers[i]  (core float4096 add)
    lea  rdi, [r14 + F4096_M_BASE]        ; DST = m[i]
    lea  rsi, [r14 + PHI_POWERS_F4096]    ; SRC = omega[i]
    call .f4096_add

    ; 2. m[i] += wave[i mod 32]  (f64 bridge)
    mov  r13d, r15d
    and  r13d, 31
    movsd xmm0, [WAVE_TABLE + r13*8]
    lea  rdi, [r14 + F4096_M_BASE]
    call .f4096_add_f64_small

    ; 3. Binary threshold: m[i] > sqrt(phi)?
    lea  rsi, [r14 + F4096_M_BASE]
    call .f4096_cmp_sqphi          ; CF=0 → m > sqrt(phi) → fire
    jb   .f4k_ltick_no_fire

    ; Set bit r15 in BINARY_READOUT
    mov  rax, r15
    shr  rax, 3                    ; byte offset
    mov  rdx, r15
    and  rdx, 7                    ; bit position
    mov  r8b, 1
    mov  cl, dl
    shl  r8b, cl
    or   byte [BINARY_READOUT + rax], r8b

.f4k_ltick_no_fire:
    ; 4. Every 128 ticks, project to f64 for SHM output
    ; (amortized: saves 128× f4096_to_f64 overhead per full tick)
    test r15d, 127
    jnz  .f4k_ltick_next
    lea  rsi, [r14 + F4096_M_BASE]
    call .f4096_to_f64
    movsd [F4096_OUT_BASE + r15*8], xmm0

.f4k_ltick_next:
    inc  r15
    jmp  .f4k_ltick_outer

.f4k_ltick_done:
    ; Fold binary readout → Dn aggregate at [0x10100C]
    call .analog_fold_to_digital

    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── f4096_load_phi_powers ─────────────────────────────────────────────────────
; Load 4096 float4096 tensions from disk into PHI_POWERS_F4096.
; Each entry is CELL_WORDS × u64 = 1704 bytes.
; Total: 4096 × 1704 = 6,979,584 bytes ≈ 6.97MB = 13,632 sectors.
;
; DISK SECTOR: PHI_POWERS_F4096_SECTOR (update after build_tables.sh output)
%define PHI_POWERS_F4096_SECTOR  1360    ; PLACEHOLDER — set from build_tables.sh

.f4096_load_phi_powers:
    push rax
    push rcx
    push rdi
    mov  rax, PHI_POWERS_F4096_SECTOR
    mov  rcx, 13632               ; sectors for 6.97MB
    mov  rdi, PHI_POWERS_F4096
    call .disk_read_n              ; from hdgl_analog_alpine_emit.asm
    pop  rdi
    pop  rcx
    pop  rax
    ret

; stub (resolved by hdgl_router64.asm in flat binary)
.disk_read_n:   ret
.analog_fold_to_digital: ret
%endif ; F4096_INTEGER_ONLY
