; ============================================================================
; rf_static.asm — Layer 8: the static carrier (forum /t/1248, static_mod v6)
;
; A second carrier for the same frames, beside the octave-ladder tones.
; What goes on the wire is white noise (no tone, no line in the spectrum):
;
;     x[n] = w[n] · m[n]
;
;   w = a fresh white noise carrier (four slices of the FOLD mixer summed:
;       near Gaussian, never repeats, carries no bits by itself)
;   m = a library atom: a slow continuous loudness contour, gate × AM
;       gates: none, Cantor (depth 2, over the symbol and over half of it),
;              Thue-Morse parity (cells of 1/8 and 1/4 symbol)
;       AM:    none, or Weierstrass 1 + 0.8·Σ a^n cos(2π f0 b^n u) / peak,
;              n = 0..2, a ∈ {0.5, 0.7}, b ∈ {φ, 2}, f0 ∈ {1, 2, 3}
;   5 gates × 13 AMs = 65 atoms; the first 8 whose loudness contours are
;   told apart (|correlation| < 0.8 with every one kept) are the alphabet.
;
; One symbol = 1024 samples (16 frames of 64) and names one of 8 atoms =
; 3 bits: 140 bit/s at 48 kHz. (16 frames of loudness tell only about 10 of
; the 65 atoms apart at |correlation| < 0.8; the first 8 are used.) The contour is continuous: 17 nodes per symbol at
; the frame edges, straight lines between them, normalised so every atom
; carries the same mean power (the loudness of the hiss never says which).
;
; Receiver: energy only, never the carrier's phase or its samples.
;   16-sample block energies → log2 energy of every 64-sample window
;   → at a block offset, 16 frame log energies, mean removed
;   → correlation with each atom's own contour (unit length, Q12)
;   → the best atom is the symbol.
; Timing: a preamble of 6 known atoms. Found where all six correlate ≥ 0.55,
; then the offset within a quarter symbol where their sum is largest.
; Then: the frame's bytes as a bit stream, 3 bits a symbol, the same frame as the
; tones carry ('Z' 'R' atom len symbol | packet | check), checked the same way.
; ============================================================================

ST_SYM      equ 1024
ST_SH       equ 10
ST_FRM      equ 64                       ; 16 frames a symbol
ST_NF       equ 16
ST_BLK      equ 16                       ; block of the energy record
ST_BPS      equ ST_SYM / ST_BLK          ; 64 blocks a symbol
ST_BPF      equ ST_FRM / ST_BLK          ; 4 blocks a frame
ST_PRE      equ 6
ST_NA       equ 8                        ; atoms in the alphabet (3 bits)
ST_NC       equ 65                       ; candidates
ST_DET      equ 2253                     ; 0.55 in Q12
ST_RMS      equ 27                       ; carrier gain: (Σ4 · env) >> 16 · 27/256
ST_BLKMAX   equ RF_CAPMAX / ST_BLK

%ifdef HDGL_METAL
ST_E_ADDR   equ 0x0E80000                ; block energies (dword each)
ST_L_ADDR   equ 0x0EB0000                ; window log energies (dword each)
%endif

section .text

; ── the library ─────────────────────────────────────────────────────────────
; st_init: build the 65 candidates, keep 16, unit contours in st_tn
st_init:
    cmp  byte [rel st_ready], 0
    jne  .x
    mov  byte [rel st_ready], 1
    push rbx
    push r12
    push r13
    push r14
    push r15
%ifdef HDGL_METAL
    mov  qword [rel st_e], ST_E_ADDR
    mov  qword [rel st_l], ST_L_ADDR
%else
    lea  rax, [rel st_e_space]
    mov  [rel st_e], rax
    lea  rax, [rel st_l_space]
    mov  [rel st_l], rax
%endif
    mov  rax, [rel ph_k64]
    mov  [rel st_rng], rax
    mov  rax, 0x3C6EF372FE94F82B
    mov  [rel st_rng + 8], rax
    xor  r12d, r12d                      ; candidate
    mov  dword [rel st_nk], 0
.cand:
    cmp  r12d, ST_NC
    jae  .done
    cmp  dword [rel st_nk], ST_NA
    jae  .done
    mov  eax, r12d
    call st_atom                         ; → st_nd (17 nodes, Q16, normalised)
    call st_contour                      ; → st_tc (16 log energies, mean 0), rax = Σ²
    cmp  rax, 4096
    jb   .next                           ; flat: no contour to tell apart
    mov  r13, rax                        ; |c|²
    ; against every atom kept: dot² · 100 < 64 · |c|² · |k|² (|corr| < 0.8)
    xor  r14d, r14d
.k: cmp  r14d, [rel st_nk]
    jae  .keep
    mov  eax, r14d
    shl  eax, 6                          ; 16 dwords
    lea  rsi, [rel st_tk]
    add  rsi, rax
    lea  rdi, [rel st_tc]
    xor  eax, eax
    xor  ecx, ecx
.d: movsxd rdx, dword [rsi + rcx*4]
    movsxd r8, dword [rdi + rcx*4]
    imul rdx, r8
    add  rax, rdx
    inc  ecx
    cmp  ecx, ST_NF
    jb   .d
    imul rax, rax
    imul rax, rax, 100
    lea  rdx, [rel st_tkn]
    mov  rcx, [rdx + r14*8]
    imul rcx, r13
    imul rcx, rcx, 64
    cmp  rax, rcx
    jae  .next
    inc  r14d
    jmp  .k
.keep:
    mov  ebx, [rel st_nk]
    lea  rdx, [rel st_tkn]
    mov  [rdx + rbx*8], r13
    lea  rdx, [rel st_kid]
    mov  [rdx + rbx], r12b
    mov  eax, ebx
    shl  eax, 6
    lea  rsi, [rel st_tc]
    lea  rdi, [rel st_tk]
    add  rdi, rax
    mov  ecx, ST_NF
    rep  movsd
    ; nodes kept for the transmitter
    imul eax, ebx, 17 * 4
    lea  rsi, [rel st_nd]
    lea  rdi, [rel st_nodes]
    add  rdi, rax
    mov  ecx, 17
    rep  movsd
    ; unit contour, Q12: tn = tc · 4096 / |c|
    mov  rax, r13
    call rf_isqrt
    mov  r15, rax
    mov  eax, ebx
    shl  eax, 6
    lea  rdi, [rel st_tn]
    add  rdi, rax
    lea  rsi, [rel st_tc]
    xor  ecx, ecx
.u: movsxd rax, dword [rsi + rcx*4]
    shl  rax, 12
    cqo
    idiv r15
    mov  [rdi + rcx*4], eax
    inc  ecx
    cmp  ecx, ST_NF
    jb   .u
    inc  dword [rel st_nk]
.next:
    inc  r12d
    jmp  .cand
.done:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
.x: ret

; st_atom: eax = candidate (gate = c / 13, am = c % 13) → st_nd[0..16] Q16,
; floor 0.08, normalised to mean power 1 over the symbol
st_atom:
    push rbx
    push r12
    push r13
    push r14
    xor  edx, edx
    mov  ecx, 13
    div  ecx
    mov  r12d, eax                       ; gate
    mov  r13d, edx                       ; am
    ; AM nodes → st_y (Q16 signed), peak
    xor  ebx, ebx
.am:
    cmp  ebx, 17
    jae  .amd
    xor  r14d, r14d                      ; y, Q16
    test r13d, r13d
    jz   .ams
    lea  eax, [r13 - 1]                  ; 0..11: a = i/6, b = (i/3)&1, f0 = i%3 + 1
    xor  edx, edx
    mov  ecx, 3
    div  ecx
    lea  r8d, [rdx + 1]                  ; f0
    mov  r9d, eax
    and  r9d, 1                          ; b: 0 = φ, 1 = 2
    shr  eax, 1                          ; a: 0 = 0.5, 1 = 0.7
    lea  r10, [rel st_apow]
    shl  eax, 4
    add  r10, rax                        ; a^1, a^2 (Q16 dwords)
    xor  ecx, ecx                        ; n
.n: cmp  ecx, 3
    jae  .ams
    ; turns (Q32) = f0 · b^n · u, u = node/16 → f0 · node · b^n(Q30) >> 2
    lea  rax, [rel st_bpow]
    imul r11d, r9d, 3
    add  r11d, ecx
    mov  rax, [rax + r11*8]              ; b^n Q30
    imul rax, r8
    imul rax, rbx
    shr  rax, 2
    push rcx
    call fx_cos                          ; rax = cos, Q30
    pop  rcx
    ; × a^n (Q16): a^0 = 1
    test ecx, ecx
    jz   .a0
    movsxd rdx, dword [r10 + rcx*4 - 4]
    imul rax, rdx
    sar  rax, 16
.a0:
    sar  rax, 14                         ; Q30 → Q16
    add  r14d, eax
    inc  ecx
    jmp  .n
.ams:
    lea  rdx, [rel st_y]
    mov  [rdx + rbx*4], r14d
    inc  ebx
    jmp  .am
.amd:
    ; peak |y|
    xor  r14d, r14d
    xor  ebx, ebx
.pk:lea  rax, [rel st_y]
    mov  eax, [rax + rbx*4]
    cdq
    xor  eax, edx
    sub  eax, edx
    cmp  eax, r14d
    jbe  .pn
    mov  r14d, eax
.pn:inc  ebx
    cmp  ebx, 17
    jb   .pk
    ; node = gate(node) · (1 + 0.8 y / peak), floor 0.08
    xor  ebx, ebx
.nd:
    mov  eax, 65536
    test r14d, r14d
    jz   .g
    lea  rax, [rel st_y]
    movsxd rax, dword [rax + rbx*4]
    imul rax, rax, 52429
    cqo
    movsxd rcx, r14d
    idiv rcx
    add  eax, 65536
.g:
    mov  ecx, ebx
    push rax
    call st_gate                         ; edx = 0/1 for gate r12d at node ecx
    pop  rax
    test edx, edx
    jnz  .gk
    xor  eax, eax
.gk:
    cmp  eax, 5243
    jge  .fl
    mov  eax, 5243
.fl:
    lea  rdx, [rel st_nd]
    mov  [rdx + rbx*4], eax
    inc  ebx
    cmp  ebx, 17
    jb   .nd
    ; normalise: mean of env² over the symbol → 1
    xor  r14d, r14d                      ; Σ env² (Q32), 64 bit
    xor  r14, r14
    xor  ebx, ebx
.mp:
    mov  eax, ebx
    lea  rsi, [rel st_nd]
    call st_env
    imul rax, rax
    add  r14, rax
    inc  ebx
    cmp  ebx, ST_SYM
    jb   .mp
    shr  r14, ST_SH                      ; mean, Q32
    mov  rax, r14
    call rf_isqrt                        ; Q16
    mov  rcx, rax
    test rcx, rcx
    jz   .x
    xor  ebx, ebx
.nm:
    lea  rdx, [rel st_nd]
    movsxd rax, dword [rdx + rbx*4]
    shl  rax, 16
    cqo
    idiv rcx
    lea  rdx, [rel st_nd]
    mov  [rdx + rbx*4], eax
    inc  ebx
    cmp  ebx, 17
    jb   .nm
.x:
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; st_gate: r12d = gate, ecx = node 0..16 → edx = 1 open / 0 shut
st_gate:
    mov  edx, 1
    cmp  r12d, 0
    je   .x
    cmp  r12d, 3
    jae  .tm
    ; Cantor depth 2: x = node·(1/period)/16 mod 1 as n/16
    mov  eax, ecx
    cmp  r12d, 2
    jne  .c1
    add  eax, eax                        ; period ½
.c1:and  eax, 15
    imul eax, eax, 3
    mov  r8d, eax
    shr  r8d, 4                          ; first ternary digit
    cmp  r8d, 1
    je   .shut
    and  eax, 15
    imul eax, eax, 3
    shr  eax, 4                          ; second
    cmp  eax, 1
    je   .shut
    ret
.tm:
    mov  eax, ecx
    shr  eax, 1                          ; cells of 1/8
    cmp  r12d, 4
    jne  .t
    shr  eax, 1                          ; cells of 1/4
.t: xor  edx, edx                        ; parity of the cell number
.pb:test eax, eax
    jz   .pd
    xor  edx, eax
    shr  eax, 1
    jmp  .pb
.pd:and  edx, 1
    ret
.shut:
    xor  edx, edx
.x: ret

; st_env: rsi = 17 nodes, eax = sample 0..1023 → rax = envelope, Q16
st_env:
    push rcx
    push rdx
    mov  ecx, eax
    shr  ecx, 6                          ; frame
    and  eax, 63
    movsxd rdx, dword [rsi + rcx*4]
    movsxd rcx, dword [rsi + rcx*4 + 4]
    sub  rcx, rdx
    imul rcx, rax
    sar  rcx, 6
    lea  rax, [rdx + rcx]
    pop  rdx
    pop  rcx
    ret

; st_contour: st_nd → st_tc[16] = log2 frame power (Q8), mean removed;
; rax = Σ tc²
st_contour:
    push rbx
    push r12
    xor  ebx, ebx                        ; frame
.f: xor  r12d, r12d
    xor  r12, r12
    xor  ecx, ecx
.s: mov  eax, ebx
    shl  eax, 6
    add  eax, ecx
    lea  rsi, [rel st_nd]
    call st_env
    imul rax, rax
    add  r12, rax
    inc  ecx
    cmp  ecx, ST_FRM
    jb   .s
    lea  rax, [r12 + 1]
    call rf_log2_u64
    sar  rax, 22                         ; Q30 → Q8
    lea  rdx, [rel st_tc]
    mov  [rdx + rbx*4], eax
    inc  ebx
    cmp  ebx, ST_NF
    jb   .f
    lea  rsi, [rel st_tc]
    call st_zmean
    pop  r12
    pop  rbx
    ret

; st_zmean: rsi = 16 dwords → mean removed in place, rax = Σ²
st_zmean:
    xor  eax, eax
    xor  ecx, ecx
.a: movsxd rdx, dword [rsi + rcx*4]
    add  rax, rdx
    inc  ecx
    cmp  ecx, ST_NF
    jb   .a
    sar  rax, 4
    mov  r8, rax
    xor  eax, eax
    xor  ecx, ecx
.b: movsxd rdx, dword [rsi + rcx*4]
    sub  rdx, r8
    mov  [rsi + rcx*4], edx
    imul rdx, rdx
    add  rax, rdx
    inc  ecx
    cmp  ecx, ST_NF
    jb   .b
    ret

; ── TX ──────────────────────────────────────────────────────────────────────
; st_symbols: rf_txb (rf_txn bytes) → rf_txsym: preamble, 2 nibbles a byte
st_symbols:
    call st_init
    lea  rdi, [rel rf_txsym]
    lea  rsi, [rel st_pre]
    mov  ecx, ST_PRE
    rep  movsb
    xor  ecx, ecx                        ; byte
    xor  r8d, r8d                        ; bits held
    xor  r9d, r9d                        ; bits (LSB first, 3 a symbol)
    lea  rsi, [rel rf_txb]
.b: cmp  r8d, 3
    jae  .e
    cmp  ecx, [rel rf_txn]
    jae  .t
    movzx eax, byte [rsi + rcx]
    push rcx
    mov  ecx, r8d
    shl  eax, cl
    pop  rcx
    or   r9d, eax
    add  r8d, 8
    inc  ecx
    jmp  .b
.e: mov  eax, r9d
    and  eax, 7
    stosb
    shr  r9d, 3
    sub  r8d, 3
    jmp  .b
.t: test r8d, r8d                        ; the last bits, zero padded
    jz   .d
    mov  eax, r9d
    and  eax, 7
    stosb
.d: lea  rax, [rel rf_txsym]
    sub  rdi, rax
    mov  [rel rf_nsym], edi
    ret

; st_noise: → eax = one carrier sample before the contour (Σ of 4 s16 slices)
st_noise:
    mov  rax, [rel st_rng]
    mov  rdx, [rel st_rng + 8]
    mov  rcx, rax                        ; FOLD: b ^= ROTL(a,21); a += ROTL(b,13) + k;
    rol  rcx, 21                         ;       b ^= ROTL(a,34); a += b
    xor  rdx, rcx
    mov  rcx, rdx
    rol  rcx, 13
    add  rax, rcx
    mov  rcx, [rel ph_k64]
    add  rax, rcx
    mov  rcx, rax
    rol  rcx, 34
    xor  rdx, rcx
    add  rax, rdx
    mov  [rel st_rng], rax
    mov  [rel st_rng + 8], rdx
    movsx ecx, ax
    shr  rax, 16
    movsx edx, ax
    add  ecx, edx
    shr  rax, 16
    movsx edx, ax
    add  ecx, edx
    shr  rax, 16
    movsx edx, ax
    add  ecx, edx
    mov  eax, ecx
    ret

; st_gen: rdi = dst (stereo s16), ecx = frames. The au_gen generator.
st_gen:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  r12d, ecx
.f: test r12d, r12d
    jz   .x
    xor  r13d, r13d
    mov  rax, [rel rf_tx_i]
    sub  rax, [rel rf_lead]
    jb   .put
    mov  rcx, rax
    shr  rcx, ST_SH
    cmp  ecx, [rel rf_nsym]
    jae  .put
    lea  rdx, [rel rf_txsym]
    movzx ecx, byte [rdx + rcx]          ; atom
    imul ecx, ecx, 17 * 4
    lea  rsi, [rel st_nodes]
    add  rsi, rcx
    and  eax, ST_SYM - 1
    call st_env                          ; rax = contour, Q16
    push rax
    call st_noise
    pop  rcx
    movsxd rax, eax
    imul rax, rcx
    sar  rax, 16
    imul rax, rax, ST_RMS
    sar  rax, 8
    cmp  rax, 32767
    jle  .lo
    mov  eax, 32767
.lo:cmp  rax, -32767
    jge  .ok
    mov  rax, -32767
.ok:mov  r13d, eax
.put:
    mov  [rbx], r13w
    mov  [rbx + 2], r13w
    add  rbx, 4
    inc  qword [rel rf_tx_i]
    dec  r12d
    jmp  .f
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; ── RX ──────────────────────────────────────────────────────────────────────
; st_rx_reset: with rf_rx_reset
st_rx_reset:
    call st_init
    mov  qword [rel st_nb], 0
    mov  qword [rel st_nl], 0
    ret

; st_poll: rsi = stereo s16 frames, ecx = count (left channel kept)
st_poll:
    push rbx
    ; still searching and the record is half full: keep the last 16384
    ; samples and start the energy record again from them
    cmp  dword [rel rf_st], 0
    jne  .k
    mov  rax, [rel rf_ncap]
    cmp  rax, RF_CAPMAX / 2
    jb   .k
    push rsi
    push rcx
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2 - 32768]
    mov  rdi, [rel rf_cap]
    mov  ecx, 16384
    rep  movsw
    pop  rcx
    pop  rsi
    mov  qword [rel rf_ncap], 16384
    mov  qword [rel rf_scan], 0
    mov  qword [rel st_nb], 0
    mov  qword [rel st_nl], 0
.k: mov  rdi, [rel rf_cap]
    mov  rax, [rel rf_ncap]
.c: test ecx, ecx
    jz   .run
    cmp  rax, RF_CAPMAX
    jae  .run
    mov  dx, [rsi]
    mov  [rdi + rax*2], dx
    inc  rax
    add  rsi, 4
    dec  ecx
    jmp  .c
.run:
    mov  [rel rf_ncap], rax
    call st_record
    call st_run
    pop  rbx
    ret

; st_record: extend block energies (mean x² of 16 samples) and window logs
st_record:
.b: mov  rsi, [rel rf_cap]
    mov  rdi, [rel st_e]
    mov  rax, [rel st_nb]
    lea  rdx, [rax + 1]
    shl  rdx, 4
    cmp  rdx, [rel rf_ncap]
    ja   .l
    mov  rdx, rax
    shl  rdx, 5                          ; 16 samples × 2 bytes
    xor  r8d, r8d
    xor  ecx, ecx
.s: movsx r9d, word [rsi + rdx]
    imul r9d, r9d
    add  r8, r9
    add  rdx, 2
    inc  ecx
    cmp  ecx, ST_BLK
    jb   .s
    shr  r8, 4
    mov  [rdi + rax*4], r8d
    inc  qword [rel st_nb]
    jmp  .b
.l:
.w: mov  rdi, [rel st_l]
    mov  rsi, [rel st_e]
    mov  rax, [rel st_nl]
    lea  rdx, [rax + ST_BPF]
    cmp  rdx, [rel st_nb]
    ja   .x
    mov  r8d, [rsi + rax*4]
    mov  ecx, [rsi + rax*4 + 4]
    add  r8, rcx
    mov  ecx, [rsi + rax*4 + 8]
    add  r8, rcx
    mov  ecx, [rsi + rax*4 + 12]
    add  r8, rcx
    lea  rax, [r8 + 1]
    call rf_log2_u64
    sar  rax, 22
    mov  rdx, [rel st_nl]
    mov  [rdi + rdx*4], eax
    inc  qword [rel st_nl]
    jmp  .w
.x: ret

; st_feat: rax = block offset of a symbol → st_f[16] (mean removed),
; st_fn = |f| (≥ 1)
st_feat:
    mov  rsi, [rel st_l]
    lea  rdi, [rel st_f]
    xor  ecx, ecx
.c: mov  edx, [rsi + rax*4]
    mov  [rdi + rcx*4], edx
    add  rax, ST_BPF
    inc  ecx
    cmp  ecx, ST_NF
    jb   .c
    lea  rsi, [rel st_f]
    call st_zmean
    call rf_isqrt
    test rax, rax
    jnz  .n
    inc  eax
.n: mov  [rel st_fn], rax
    ret

; st_corr: eax = atom → eax = correlation of st_f with it, Q12 (signed)
st_corr:
    shl  eax, 6
    lea  rsi, [rel st_tn]
    add  rsi, rax
    lea  rdi, [rel st_f]
    xor  eax, eax
    xor  ecx, ecx
.d: movsxd rdx, dword [rsi + rcx*4]
    movsxd r8, dword [rdi + rcx*4]
    imul rdx, r8
    add  rax, rdx
    inc  ecx
    cmp  ecx, ST_NF
    jb   .d
    cqo
    idiv qword [rel st_fn]
    ret

; st_best: rax = block offset → eax = best atom, edx = its correlation
st_best:
    push rbx
    push r12
    push r13
    call st_feat
    xor  ebx, ebx
    xor  r12d, r12d                      ; best atom
    mov  r13d, -0x7FFFFFFF               ; best corr
.a: mov  eax, ebx
    call st_corr
    cmp  eax, r13d
    jle  .n
    mov  r13d, eax
    mov  r12d, ebx
.n: inc  ebx
    cmp  ebx, ST_NA
    jb   .a
    mov  eax, r12d
    mov  edx, r13d
    pop  r13
    pop  r12
    pop  rbx
    ret

; st_prescore: rax = block offset → eax = Σ preamble correlations (Q12),
; edx = the smallest one
st_prescore:
    push rbx
    push r12
    push r13
    push r14
    mov  r14, rax
    xor  ebx, ebx
    xor  r12d, r12d
    mov  r13d, 0x7FFFFFFF
.p: mov  rax, rbx
    shl  rax, 6                          ; × ST_BPS
    add  rax, r14
    call st_feat
    lea  rdx, [rel st_pre]
    movzx eax, byte [rdx + rbx]
    call st_corr
    add  r12d, eax
    cmp  eax, r13d
    jge  .m
    mov  r13d, eax
.m: cmp  r13d, ST_DET                    ; give up at the first weak one
    jl   .x
    inc  ebx
    cmp  ebx, ST_PRE
    jb   .p
.x: mov  eax, r12d
    mov  edx, r13d
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; st_run: the receiver over the energy record.
;   rf_st 0 = search the preamble from rf_scan (a block index), 4 = frame
;   found at st_o, waiting for its symbols, 5 = done
st_run:
    push rbx
    push r12
    push r13
    push r14
.again:
    mov  eax, [rel rf_st]
    cmp  eax, 5
    je   .x
    cmp  eax, 4
    je   .data
    ; search: needs the preamble's windows plus a quarter symbol to refine
.s: mov  rax, [rel rf_scan]
    lea  rdx, [rax + ST_PRE * ST_BPS + ST_BPS / 4]
    cmp  rdx, [rel st_nl]
    ja   .x
    call st_prescore
    cmp  edx, ST_DET
    jge  .found
    inc  qword [rel rf_scan]
    jmp  .s
.found:
    ; refine within a quarter symbol: the largest sum
    mov  r12, [rel rf_scan]              ; best offset
    mov  r13d, eax                       ; best sum
    mov  r14, r12
    xor  ebx, ebx
.r: inc  ebx
    cmp  ebx, ST_BPS / 4
    ja   .rd
    lea  rax, [r14 + rbx]
    call st_prescore
    cmp  edx, ST_DET
    jl   .r
    cmp  eax, r13d
    jle  .r
    mov  r13d, eax
    lea  r12, [r14 + rbx]
    jmp  .r
.rd:
    mov  [rel st_o], r12
    mov  rax, r12
    shl  rax, 4
    mov  [rel rf_regs + RF_OFFSET], eax  ; first symbol's sample index
    ; quality: mean preamble correlation, as SNR field (Q12 → percent)
    mov  eax, r13d
    imul eax, eax, 100
    cdq
    mov  ecx, ST_PRE * 4096
    idiv ecx
    mov  [rel st_q], eax
    mov  dword [rel rf_need], 0
    mov  dword [rel rf_st], 4
.data:
    ; header first: 13 bytes = 26 symbols, then the length says the rest
    mov  ecx, [rel rf_need]
    test ecx, ecx
    jnz  .whole
    mov  ecx, (13 * 8 + 2) / 3
    call st_avail
    jz   .x
    mov  ecx, 13
    call st_bytes
    cmp  word [rel rf_rxb], 'ZR'
    jne  .false
    movzx ecx, word [rel rf_rxb + 3]
    add  ecx, 21
    cmp  ecx, RF_MAXB
    ja   .false
    mov  [rel rf_need], ecx
.whole:
    call st_nsyms
    mov  ecx, eax
    call st_avail
    jz   .x
    mov  ecx, [rel rf_need]
    call st_bytes
    mov  eax, [rel rf_need]
    mov  [rel rf_rxn], eax
    call st_nsyms
    add  eax, ST_PRE
    mov  [rel rf_regs + RF_RXSYM], eax
    mov  [rel rf_symn], eax
    mov  eax, [rel st_q]
    shl  eax, 16
    mov  [rel rf_regs + RF_SNR], eax
    call rf_rx_frame
    cmp  dword [rel rf_rx_good], 0
    jne  .fin
    mov  byte [rel rf_hadbad], 1         ; a damaged copy: listen for the next
.false:
    ; search again past this preamble
    mov  rax, [rel st_o]
    add  rax, ST_BPS
    mov  [rel rf_scan], rax
    mov  dword [rel rf_st], 0
    inc  dword [rel rf_resyncs]
    jmp  .again
.fin:
    mov  dword [rel rf_st], 5
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; st_avail: ecx = data symbols → ZF set if their windows are not all recorded
st_avail:
    mov  rax, [rel st_o]
    add  ecx, ST_PRE
    shl  rcx, 6                          ; × ST_BPS
    add  rax, rcx
    cmp  rax, [rel st_nl]
    seta al                              ; al = 1 when past the record
    xor  al, 1
    test al, al
    ret

; st_nsyms: eax = data symbols for rf_need bytes (3 bits each)
st_nsyms:
    mov  eax, [rel rf_need]
    shl  eax, 3
    add  eax, 2
    xor  edx, edx
    mov  ecx, 3
    div  ecx
    ret

; st_bytes: ecx = bytes → rf_rxb from the data symbols (3 bits each)
st_bytes:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  r13d, ecx
    xor  ebx, ebx                        ; byte out
    xor  r14d, r14d                      ; symbol
    xor  r15d, r15d                      ; bits held
    xor  r12d, r12d                      ; bits
.b: cmp  ebx, r13d
    jae  .x
    cmp  r15d, 8
    jb   .s
    lea  rdx, [rel rf_rxb]
    mov  [rdx + rbx], r12b
    shr  r12d, 8
    sub  r15d, 8
    inc  ebx
    jmp  .b
.s: lea  rax, [r14 + ST_PRE]
    shl  rax, 6
    add  rax, [rel st_o]
    call st_best
    mov  ecx, r15d
    shl  eax, cl
    or   r12d, eax
    add  r15d, 3
    inc  r14d
    jmp  .b
.x: pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; st_show: "static carrier: N atoms told apart ..."
st_show:
    push rbx
    call st_init
    lea  rsi, [rel st_m_show]
    call sub_puts
    mov  eax, [rel st_nk]
    call sub_putdec
    lea  rsi, [rel st_m_show2]
    call sub_puts
    xor  ebx, ebx
.k: cmp  ebx, [rel st_nk]
    jae  .d
    mov  al, ' '
    call sub_putc
    lea  rdx, [rel st_kid]
    movzx eax, byte [rdx + rbx]
    call sub_putdec
    inc  ebx
    jmp  .k
.d: mov  al, 10
    call sub_putc
    pop  rbx
    ret

section .rodata
alignb 8
st_bpow:  dq 1 << 30, 1737350766, 2811081335      ; φ^0, φ^1, φ^2 (Q30)
          dq 1 << 30, 2 << 30, 4 << 30            ; 2^0, 2^1, 2^2
st_apow:  dd 32768, 16384                         ; 0.5^1, 0.5^2 (Q16)
          dd 0, 0
          dd 45875, 32113                         ; 0.7^1, 0.7^2
          dd 0, 0
st_pre:   db 1, 6, 3, 7, 0, 5
st_m_show:  db "[static] carrier = white noise x a library atom (Cantor / Thue-Morse gate x Weierstrass AM); ",0
st_m_show2: db " atoms told apart, 3 bits a 1024-sample symbol; candidates kept:",0

section .bss
alignb 8
st_e:      resq 1
st_l:      resq 1
st_nb:     resq 1
st_nl:     resq 1
st_o:      resq 1
st_fn:     resq 1
st_rng:    resq 2
st_tkn:    resq ST_NA
st_nk:     resd 1
st_q:      resd 1
st_y:      resd 17
st_nd:     resd 17
st_tc:     resd ST_NF
st_f:      resd ST_NF
HIRES st_tk, ST_NA * ST_NF * 4          ; (high bss: low memory is full)
HIRES st_tn, ST_NA * ST_NF * 4
st_nodes:  resd ST_NA * 17
st_kid:    resb ST_NA
st_ready:  resb 1
rf_carrier: resb 1                       ; 0 tones, 1 static
%ifndef HDGL_METAL
alignb 8
st_e_space: resd ST_BLKMAX
st_l_space: resd ST_BLKMAX
%endif
section .text
