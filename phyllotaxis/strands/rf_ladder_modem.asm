; ============================================================================
; rf_ladder_modem.asm — Layer 8: the octave-ladder modem (forum /t/437, S0..S6)
;
; One symbol = 256 samples. Rung k sits at f0·2^k with f0 = rate/256 (187.5 Hz
; at 48 kHz), so every rung makes a whole number of turns per symbol: the DDS
; phase step of rung k is exactly 2^(24+k) (u32 turns) and the seven Goertzel
; detectors see each other as zero. Each rung carries one bit per symbol
; (on/off): 7 bits a symbol, 187.5 symbols/s, 1312.5 bit/s at 48 kHz.
;
; Frame on the air:
;   lead-in silence | preamble 8 symbols (all rungs on / all off, ×4)
;   | sync 0x2A 0x55 | bytes, 7 bits a symbol, LSB first | tail silence
; Frame bytes: 'Z' 'R' atom len(2) symbol(8) | ΔΩ packet (len) | check(8)
;   atom  = zh_atom(symbol) (ZCHG-hole atom keying, carried and checked)
;   check = phimix(session key, header + packet), first 8 bytes
;
; Receiver (rf_demod_poll, fed with the PCM the card has played):
;   onset |x| > 2000 → align (best of 9 offsets on the first all-on symbol)
;   → preamble: per-rung on/off powers → thresholds, SNR → sync → bytes
;   → check → LOCK, frame delivered (ΔΩ decoded by zd_decode).
;
; Register surface rf_regs (the /dev/rf_audio view), see RF_* below.
; ============================================================================

RF_SYM      equ 256
RF_AMP      equ 4096                     ; per rung: 7 rungs ≤ 28672
RF_ONSET    equ 2000                     ; default onset level (digital loopback)
RF_ALIGN    equ 65                       ; offsets tried before the onset: a weak
                                         ;   analog onset crosses the level late
RF_PRE      equ 8
RF_MAXB     equ 320                      ; frame bytes
RF_CAPMAX   equ 786432                   ; samples kept for the receiver

; rf_regs offsets (dwords)
RF_MAGIC    equ 0
RF_F0       equ 4                        ; Hz, Q16
RF_RATE     equ 8
RF_BAUD     equ 12                       ; symbols/s, Q16
RF_BPS      equ 16                       ; bits per symbol
RF_SNR      equ 20                       ; dB, Q16
RF_LOCK     equ 24
RF_OK       equ 28
RF_BAD      equ 32
RF_UNDER    equ 36
RF_LEN      equ 40                       ; last frame's ΔΩ length
RF_ATOM     equ 44
RF_TXSYM    equ 48
RF_RXSYM    equ 52
RF_OFFSET   equ 56                       ; alignment: first symbol's sample index
RF_REGS_SZ  equ 64

section .text

; rf_init_regs: eax = rate
rf_init_regs:
    mov  dword [rel rf_regs + RF_MAGIC], 'RFAU'
    mov  [rel rf_regs + RF_RATE], eax
    shl  eax, 8                          ; rate/256 in Q16 = rate << 8
    mov  [rel rf_regs + RF_F0], eax
    mov  [rel rf_regs + RF_BAUD], eax
    mov  dword [rel rf_regs + RF_BPS], 7
    ret

; ── TX ──────────────────────────────────────────────────────────────────────
; rf_frame: rax = symbol, rsi = ΔΩ packet, edx = length → rf_txb / rf_txn,
; symbols in rf_txsym / rf_nsym
rf_frame:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13d, edx
    mov  rbx, rax
    call zh_atom
    lea  rdi, [rel rf_txb]
    mov  word [rdi], 'ZR'
    mov  [rdi + 2], al
    mov  [rel rf_regs + RF_ATOM], eax
    mov  [rdi + 3], r13w
    mov  [rdi + 5], rbx
    lea  rdi, [rel rf_txb + 13]
    mov  rsi, r12
    mov  ecx, r13d
    rep  movsb
    ; check = phimix(key, header + packet)[0..7]
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel rf_txb]
    lea  ecx, [r13 + 13]
    lea  rax, [rel zh_dig]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 8
    call zh_phimix
    mov  rax, [rel zh_dig]
    lea  ecx, [r13 + 13]
    lea  rdx, [rel rf_txb]
    mov  [rdx + rcx], rax
    lea  eax, [r13 + 21]
    mov  [rel rf_txn], eax
    ; symbols: preamble, sync, data
    cmp  byte [rel rf_carrier], 0
    je   .tones
    cmp  byte [rel rf_carrier], 2
    jne  .atoms
    call wf_frame                        ; the waterfall: the whole band at once
    mov  r8d, [rel rf_nsym]
    jmp  .dn
.atoms:
    call st_symbols                      ; the static carrier: atoms, not tones
    mov  r8d, [rel rf_nsym]
    jmp  .dn
.tones:
    lea  rdi, [rel rf_txsym]
    xor  ecx, ecx
.pre:
    mov  al, 0x7F
    test ecx, 1
    jz   .p1
    xor  eax, eax
.p1:
    mov  [rdi + rcx], al
    inc  ecx
    cmp  ecx, RF_PRE
    jb   .pre
    mov  byte [rdi + RF_PRE], 0x2A
    mov  byte [rdi + RF_PRE + 1], 0x55
    mov  r8d, RF_PRE + 2                 ; symbol out
    cmp  byte [rel rf_fec], 0
    je   .plain
    ; Hamming(7,4): each 4 bits as one 7-tone symbol, one wrong tone corrected;
    ; the second sync symbol says so (0x33)
    mov  byte [rdi + RF_PRE + 1], 0x33
    xor  ecx, ecx
    lea  rdx, [rel rf_ham_enc]
.fb:cmp  ecx, [rel rf_txn]
    jae  .dn
    lea  rsi, [rel rf_txb]
    movzx eax, byte [rsi + rcx]
    mov  r9d, eax
    and  eax, 15
    mov  al, [rdx + rax]
    mov  [rdi + r8], al
    inc  r8d
    shr  r9d, 4
    mov  al, [rdx + r9]
    mov  [rdi + r8], al
    inc  r8d
    inc  ecx
    jmp  .fb
.plain:
    xor  r9d, r9d                        ; bit accumulator
    xor  r10d, r10d                      ; bits in it
    xor  ecx, ecx                        ; byte in
.by:
    cmp  ecx, [rel rf_txn]
    jae  .fl
    lea  rdx, [rel rf_txb]
    movzx eax, byte [rdx + rcx]
    push rcx
    mov  ecx, r10d
    shl  eax, cl
    pop  rcx
    or   r9d, eax
    add  r10d, 8
.emit:
    cmp  r10d, 7
    jb   .nb
    mov  eax, r9d
    and  eax, 0x7F
    mov  [rdi + r8], al
    inc  r8d
    shr  r9d, 7
    sub  r10d, 7
    jmp  .emit
.nb:
    inc  ecx
    jmp  .by
.fl:
    test r10d, r10d
    jz   .dn
    mov  eax, r9d
    and  eax, 0x7F
    mov  [rdi + r8], al
    inc  r8d
.dn:
    mov  [rel rf_nsym], r8d
    mov  [rel rf_regs + RF_TXSYM], r8d
    mov  [rel rf_regs + RF_LEN], r13d
    pop  r13
    pop  r12
    pop  rbx
    ret

; rf_gen: rdi = dst, ecx = frames. The au_gen generator for the modem.
rf_gen:
    cmp  byte [rel rf_carrier], 1
    je   st_gen
    cmp  byte [rel rf_carrier], 2
    je   wf_gen
    push rbx
    push r12
    push r13
    push r14
    mov  rbx, rdi
    mov  r12d, ecx
.f:
    test r12d, r12d
    jz   .x
    xor  r14d, r14d                      ; sample
    mov  rax, [rel rf_tx_i]
    sub  rax, [rel rf_lead]
    jb   .put
    mov  rcx, rax
    shr  rcx, 8                          ; symbol
    cmp  ecx, [rel rf_nsym]
    jae  .put
    lea  rdx, [rel rf_txsym]
    movzx r13d, byte [rdx + rcx]         ; bits
    and  eax, RF_SYM - 1                 ; j
    xor  ecx, ecx
.k:
    bt   r13d, ecx
    jnc  .nk
    push rax
    add  ecx, 24
    shl  eax, cl                         ; j · 2^(24+k) turns
    sub  ecx, 24
    call fx_sin
    imul rax, RF_AMP
    sar  rax, 30
    add  r14d, eax
    pop  rax
.nk:
    inc  ecx
    cmp  ecx, 7
    jb   .k
.put:
    mov  [rbx], r14w
    mov  [rbx + 2], r14w
    add  rbx, 4
    inc  qword [rel rf_tx_i]
    dec  r12d
    jmp  .f
.x:
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── RX ──────────────────────────────────────────────────────────────────────
rf_rx_reset:
    cmp  dword [rel rf_onset], 0
    jne  .o
    mov  dword [rel rf_onset], RF_ONSET
.o:
    mov  dword [rel rf_st], 0
    mov  dword [rel rf_resyncs], 0
    mov  byte [rel rf_hadbad], 0
    mov  qword [rel rf_ncap], 0
    mov  qword [rel rf_scan], 0
    mov  dword [rel rf_regs + RF_LOCK], 0
    cmp  byte [rel rf_carrier], 1
    je   st_rx_reset
    cmp  byte [rel rf_carrier], 2
    je   wf_rx_reset
    ret

; rf_demod_poll: rsi = stereo s16 frames, ecx = count. Keeps the left
; channel, then runs the receiver over every whole symbol now available.
rf_demod_poll:
    cmp  byte [rel rf_carrier], 1
    je   st_poll
    cmp  byte [rel rf_carrier], 2
    je   wf_poll
    push rbx
    ; still searching for an onset: keep only the last 128 samples, so a
    ; receiver can listen for as long as it likes
    cmp  dword [rel rf_st], 0
    jne  .k
    mov  rax, [rel rf_ncap]
    cmp  rax, 65536
    jb   .k
    push rsi
    push rcx
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2 - 256]
    mov  rdi, [rel rf_cap]
    mov  ecx, 128
    rep  movsw
    pop  rcx
    pop  rsi
    mov  qword [rel rf_ncap], 128
    mov  qword [rel rf_scan], 128
.k:
    mov  rdi, [rel rf_cap]
    mov  rax, [rel rf_ncap]
.c:
    test ecx, ecx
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
    call rf_rx_run
    pop  rbx
    ret

; rf_goertzel: rsi = 256 mono samples → rf_pw[0..6] (qword powers)
rf_goertzel:
    push rbx
    push r12
    push r13
    push r14
    xor  r12d, r12d                      ; k
.k:
    lea  rdx, [rel rf_coef]
    mov  r13, [rdx + r12*8]              ; 2cos(2π·2^k/256), Q30
    xor  r8, r8                          ; s1
    xor  r9, r9                          ; s2
    xor  ecx, ecx
.n:
    movsx rax, word [rsi + rcx*2]
    mov  r10, r13
    imul r10, r8
    sar  r10, 30
    add  rax, r10
    sub  rax, r9
    mov  r9, r8
    mov  r8, rax
    inc  ecx
    cmp  ecx, RF_SYM
    jb   .n
    ; power = s1² + s2² − c·s1·s2
    mov  rax, r8
    imul rax, r8
    mov  rbx, r9
    imul rbx, r9
    add  rax, rbx
    mov  rbx, r13
    imul rbx, r8
    sar  rbx, 30
    imul rbx, r9
    sub  rax, rbx
    jns  .p
    xor  eax, eax
.p:
    lea  rdx, [rel rf_pw]
    mov  [rdx + r12*8], rax
    inc  r12d
    cmp  r12d, 7
    jb   .k
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; rf_sym_at: rax = sample index of a symbol → eax = 7 bits (thresholds)
rf_sym_at:
    push rbx
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2]
    call rf_goertzel
    xor  eax, eax
    xor  ecx, ecx
    lea  rdx, [rel rf_pw]
    lea  rbx, [rel rf_thr]
.b:
    mov  r8, [rdx + rcx*8]
    cmp  r8, [rbx + rcx*8]
    jbe  .z
    bts  eax, ecx
.z:
    inc  ecx
    cmp  ecx, 7
    jb   .b
    inc  dword [rel rf_regs + RF_RXSYM]
    pop  rbx
    ret

; rf_rx_run: the receiver state machine over rf_cap
;   0 SEARCH  1 ALIGN  2 PRE  3 SYNC  4 DATA  5 DONE
rf_rx_run:
    push rbx
    push r12
    push r13
    push r14
    push r15
.again:
    mov  eax, [rel rf_st]
    cmp  eax, 0
    je   .search
    cmp  eax, 1
    je   .align
    cmp  eax, 5
    je   .x
    ; states 2..4 need one whole symbol at rf_pos
    mov  rax, [rel rf_pos]
    add  rax, RF_SYM
    cmp  rax, [rel rf_ncap]
    ja   .x
    mov  eax, [rel rf_st]
    cmp  eax, 2
    je   .pre
    cmp  eax, 3
    je   .sync
    jmp  .data
.search:
    mov  rcx, [rel rf_scan]
    mov  rsi, [rel rf_cap]
.s:
    cmp  rcx, [rel rf_ncap]
    jae  .sd
    movsx eax, word [rsi + rcx*2]
    cdq
    xor  eax, edx
    sub  eax, edx
    cmp  eax, [rel rf_onset]
    jae  .on
    inc  rcx
    jmp  .s
.sd:
    mov  [rel rf_scan], rcx
    jmp  .x
.on:
    mov  [rel rf_scan], rcx
    mov  dword [rel rf_st], 1
    jmp  .again
.align:
    ; candidates t0−8 … t0: the one with the most power on all rungs
    mov  rax, [rel rf_scan]
    add  rax, RF_SYM + RF_ALIGN
    cmp  rax, [rel rf_ncap]
    ja   .x
    mov  r12, [rel rf_scan]
    sub  r12, RF_ALIGN - 1
    jns  .a0
    xor  r12d, r12d
.a0:
    mov  r13, r12                        ; best offset
    xor  r14, r14                        ; best power
    mov  r15d, RF_ALIGN
.ac:
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + r12*2]
    call rf_goertzel
    xor  eax, eax
    xor  ecx, ecx
    lea  rdx, [rel rf_pw]
.as:
    add  rax, [rdx + rcx*8]
    inc  ecx
    cmp  ecx, 7
    jb   .as
    cmp  rax, r14
    jbe  .an
    mov  r14, rax
    mov  r13, r12
.an:
    inc  r12
    dec  r15d
    jnz  .ac
    mov  [rel rf_pos], r13
    mov  [rel rf_regs + RF_OFFSET], r13d
    lea  rdi, [rel rf_on]
    mov  ecx, 14
    xor  eax, eax
    rep  stosq                           ; rf_on, rf_off
    mov  dword [rel rf_symn], 0
    mov  dword [rel rf_st], 2
    jmp  .again
.pre:
    mov  rsi, [rel rf_cap]
    mov  rax, [rel rf_pos]
    lea  rsi, [rsi + rax*2]
    call rf_goertzel
    lea  rdi, [rel rf_on]
    test dword [rel rf_symn], 1
    jz   .po
    lea  rdi, [rel rf_off]
.po:
    xor  ecx, ecx
    lea  rdx, [rel rf_pw]
.pa:
    mov  rax, [rdx + rcx*8]
    add  [rdi + rcx*8], rax
    inc  ecx
    cmp  ecx, 7
    jb   .pa
    add  qword [rel rf_pos], RF_SYM
    inc  dword [rel rf_symn]
    cmp  dword [rel rf_symn], RF_PRE
    jb   .again
    call rf_thresholds
    mov  dword [rel rf_st], 3
    mov  dword [rel rf_symn], 0
    jmp  .again
.sync:
    mov  rax, [rel rf_pos]
    call rf_sym_at
    add  qword [rel rf_pos], RF_SYM
    mov  ecx, 0x2A
    cmp  dword [rel rf_symn], 0
    je   .sy
    mov  byte [rel rf_rxfec], 1          ; 0x33: Hamming-coded frame
    cmp  eax, 0x33
    je   .sok
    mov  byte [rel rf_rxfec], 0
    mov  ecx, 0x55
.sy:
    cmp  eax, ecx
    jne  .resync
.sok:
    inc  dword [rel rf_symn]
    cmp  dword [rel rf_symn], 2
    jb   .again
    mov  dword [rel rf_st], 4
    mov  dword [rel rf_rxn], 0
    mov  dword [rel rf_need], 13
    mov  dword [rel rf_acc], 0
    mov  dword [rel rf_accn], 0
    jmp  .again
.data:
    mov  rax, [rel rf_pos]
    call rf_sym_at
    add  qword [rel rf_pos], RF_SYM
    cmp  byte [rel rf_rxfec], 0
    je   .d7
    lea  rdx, [rel rf_ham_dec]           ; one wrong tone corrected
    movzx eax, byte [rdx + rax]
    mov  ecx, [rel rf_accn]
    shl  eax, cl
    or   [rel rf_acc], eax
    add  dword [rel rf_accn], 4
    jmp  .db
.d7:
    mov  ecx, [rel rf_accn]
    shl  eax, cl
    or   [rel rf_acc], eax
    add  dword [rel rf_accn], 7
.db:
    cmp  dword [rel rf_accn], 8
    jb   .again
    mov  eax, [rel rf_acc]
    mov  ecx, [rel rf_rxn]
    lea  rdx, [rel rf_rxb]
    mov  [rdx + rcx], al
    inc  dword [rel rf_rxn]
    shr  dword [rel rf_acc], 8
    sub  dword [rel rf_accn], 8
    inc  ecx
    cmp  ecx, 13
    jne  .dn
    ; header complete: magic, length
    cmp  word [rdx], 'ZR'
    jne  .resync
    movzx eax, word [rdx + 3]
    cmp  eax, RF_MAXB - 21
    ja   .resync
    add  eax, 21
    mov  [rel rf_need], eax
.dn:
    cmp  ecx, [rel rf_need]
    jb   .db
    call rf_rx_frame
    cmp  dword [rel rf_rx_good], 0
    jne  .fin
    mov  byte [rel rf_hadbad], 1         ; a damaged copy: keep listening for the next
    mov  rax, [rel rf_pos]
    mov  [rel rf_scan], rax
    jmp  .resync
.fin:
    mov  dword [rel rf_st], 5
    jmp  .x
.resync:
    ; a false start (a click, a pop, the tail of something else): no sync or
    ; no 'ZR' where a frame begins. Search again just past that onset.
    inc  dword [rel rf_resyncs]
    cmp  dword [rel rf_resyncs], 4000
    ja   .bad
    add  qword [rel rf_scan], 64
    mov  dword [rel rf_st], 0
    jmp  .again
.bad:
    inc  dword [rel rf_regs + RF_BAD]
    mov  dword [rel rf_regs + RF_LOCK], 0
    mov  dword [rel rf_st], 5
.x:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; thresholds: per rung, halfway in amplitude between what the preamble's
; on-symbols and off-symbols gave that rung: thr = ((√on + √off)/2)² per
; symbol (4 of each were summed). On a clean loop off ≈ 0 and this is on/4
; as before; on a real cable each tone's own floor (hum, leakage, the
; adapter's response) is taken into account. SNR = Σ on / Σ off.
rf_thresholds:
    push rbx
    xor  ecx, ecx
    xor  r8, r8                          ; Σ on
    xor  r9, r9                          ; Σ off
    lea  rsi, [rel rf_on]
    lea  rdi, [rel rf_off]
.t:
    mov  rax, [rsi + rcx*8]
    add  r8, rax
    shr  rax, 2                          ; one on-symbol
    call rf_isqrt
    mov  rbx, rax
    mov  rax, [rdi + rcx*8]
    add  r9, rax
    shr  rax, 2                          ; one off-symbol
    call rf_isqrt
    add  rax, rbx
    shr  rax, 1
    mul  rax                             ; rdx:rax, fits (√ ≤ 2^32)
    lea  rdx, [rel rf_thr]
    mov  [rdx + rcx*8], rax
    inc  ecx
    cmp  ecx, 7
    jb   .t
    pop  rbx
    ; SNR dB = 10·log10(on/off) = 3.0103·log2(on/off), capped at 120 dB
    inc  r9
    mov  rax, r8
    xor  edx, edx
    div  r9                              ; ratio (integer part)
    test rax, rax
    jnz  .r
    inc  rax
.r:
    call rf_log2_u64                     ; Q30
    imul rax, rax, 30103                 ; × 10·log10(2)
    mov  rcx, 10000
    cqo
    idiv rcx
    sar  rax, 14                         ; Q30 → Q16
    cmp  rax, 120 << 16
    jle  .s
    mov  eax, 120 << 16
.s:
    mov  [rel rf_regs + RF_SNR], eax
    ret

; rf_isqrt: rax = u64 → rax = ⌊√rax⌋ (bit by bit, no FPU)
rf_isqrt:
    push rbx
    push rcx
    push rdx
    mov  rcx, rax                        ; remainder
    xor  eax, eax                        ; root
    mov  rbx, 1 << 62
.b: cmp  rbx, rcx
    jbe  .l
    shr  rbx, 2
    jnz  .b
    jmp  .d
.l: test rbx, rbx
    jz   .d
    lea  rdx, [rax + rbx]
    shr  rax, 1
    cmp  rcx, rdx
    jb   .n
    sub  rcx, rdx
    add  rax, rbx
.n: shr  rbx, 2
    jmp  .l
.d: pop  rdx
    pop  rcx
    pop  rbx
    ret

; rf_db: rax = on, rdx = off → eax = 10·log10(on/off) in whole dB (≥ 0)
rf_db:
    push rcx
    push rdx
    lea  rcx, [rdx + 1]
    xor  edx, edx
    div  rcx
    test rax, rax
    jnz  .r
    inc  rax
.r: call rf_log2_u64
    imul rax, rax, 30103
    mov  rcx, 10000
    cqo
    idiv rcx
    sar  rax, 30
    pop  rdx
    pop  rcx
    ret

; rf_log2_u64: rax = integer ≥ 1 → rax = log2 (Q30). msb + log2 of the
; mantissa normalised to [1, 2) in Q30.
rf_log2_u64:
    push rcx
    push rdx
    bsr  rcx, rax
    mov  rdx, rcx                        ; msb
    cmp  ecx, 30
    jae  .dn
    neg  ecx
    add  ecx, 30
    shl  rax, cl
    jmp  .m
.dn:
    sub  ecx, 30
    shr  rax, cl
.m:
    call fx_log2
    shl  rdx, 30
    add  rax, rdx
    pop  rdx
    pop  rcx
    ret

; a whole frame is in rf_rxb: check, then ΔΩ decode into zd_out
rf_rx_frame:
    push rbx
    mov  ebx, [rel rf_rxn]
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel rf_rxb]
    lea  ecx, [rbx - 8]
    lea  rax, [rel zh_dig]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 8
    call zh_phimix
    lea  rdx, [rel rf_rxb]
    mov  rax, [rdx + rbx - 8]
    cmp  rax, [rel zh_dig]
    jne  .bad
    mov  rax, [rdx + 5]                  ; symbol
    mov  [rel rf_rx_symbol], rax
    call zh_atom                         ; the atom both ends derive
    lea  rdx, [rel rf_rxb]
    movzx ecx, byte [rdx + 2]
    cmp  eax, ecx
    jne  .bad
    cmp  dword [rel rf_rxb + 13], 0x31594153   ; "SAY1": words, not a ΔΩ block
    jne  .zd
    lea  rdi, [rel zd_out]
    xor  eax, eax
    mov  ecx, 256 / 8
    rep  stosq
    lea  rsi, [rel rf_rxb + 13]
    lea  rdi, [rel zd_out]
    movzx ecx, word [rel rf_rxb + 3]
    cmp  ecx, 256
    jbe  .sc
    mov  ecx, 256
.sc:rep  movsb
    xor  eax, eax
    jmp  .zdd
.zd:
    mov  rax, [rel rf_rx_symbol]
    lea  rsi, [rel rf_rxb + 13]
    movzx edx, word [rel rf_rxb + 3]
    call zd_decode
.zdd:
    test eax, eax
    jnz  .bad
    inc  dword [rel rf_regs + RF_OK]
    mov  dword [rel rf_regs + RF_LOCK], 1
    mov  dword [rel rf_rx_good], 1
    pop  rbx
    ret
.bad:
    inc  dword [rel rf_regs + RF_BAD]
    mov  dword [rel rf_regs + RF_LOCK], 0
    mov  dword [rel rf_rx_good], 0
    pop  rbx
    ret

rf_ham_enc:  db 0x00, 0x07, 0x19, 0x1E, 0x2A, 0x2D, 0x33, 0x34, 0x4B, 0x4C, 0x52, 0x55, 0x61, 0x66, 0x78, 0x7F
rf_ham_dec:
    db 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x01, 0x01, 0x00, 0x02, 0x04, 0x08, 0x09, 0x05, 0x03, 0x01
    db 0x00, 0x02, 0x0A, 0x06, 0x07, 0x0B, 0x03, 0x01, 0x02, 0x02, 0x03, 0x02, 0x03, 0x02, 0x03, 0x03
    db 0x00, 0x0C, 0x04, 0x06, 0x07, 0x05, 0x0D, 0x01, 0x04, 0x05, 0x04, 0x04, 0x05, 0x05, 0x04, 0x05
    db 0x07, 0x06, 0x06, 0x06, 0x07, 0x07, 0x07, 0x06, 0x0E, 0x02, 0x04, 0x06, 0x07, 0x05, 0x03, 0x0F
    db 0x00, 0x0C, 0x0A, 0x08, 0x09, 0x0B, 0x0D, 0x01, 0x09, 0x08, 0x08, 0x08, 0x09, 0x09, 0x09, 0x08
    db 0x0A, 0x0B, 0x0A, 0x0A, 0x0B, 0x0B, 0x0A, 0x0B, 0x0E, 0x02, 0x0A, 0x08, 0x09, 0x0B, 0x03, 0x0F
    db 0x0C, 0x0C, 0x0D, 0x0C, 0x0D, 0x0C, 0x0D, 0x0D, 0x0E, 0x0C, 0x04, 0x08, 0x09, 0x05, 0x0D, 0x0F
    db 0x0E, 0x0C, 0x0A, 0x06, 0x07, 0x0B, 0x0D, 0x0F, 0x0E, 0x0E, 0x0E, 0x0F, 0x0E, 0x0F, 0x0F, 0x0F

; rf_init: Goertzel coefficients (needs fx_init), regs for eax = rate
rf_init:
    push rbx
    call rf_init_regs
    xor  ebx, ebx
.c:
    mov  eax, 1
    mov  ecx, ebx
    add  ecx, 24
    shl  eax, cl                         ; 2^k/256 turn
    call fx_cos
    add  rax, rax                        ; 2cos, Q30
    lea  rdx, [rel rf_coef]
    mov  [rdx + rbx*8], rax
    inc  ebx
    cmp  ebx, 7
    jb   .c
    pop  rbx
    ret

section .bss
alignb 8
rf_regs:     resb RF_REGS_SZ
rf_onset:    resd 1                      ; |x| that starts a frame search
rf_cap:      resq 1                      ; capture buffer (mono s16)
rf_ncap:     resq 1
rf_scan:     resq 1
rf_pos:      resq 1
rf_tx_i:     resq 1
rf_lead:     resq 1
rf_rx_symbol: resq 1
rf_coef:     resq 7
rf_pw:       resq 7
rf_thr:      resq 7
rf_on:       resq 7
rf_off:      resq 7
rf_st:       resd 1
rf_resyncs:  resd 1
rf_symn:     resd 1
rf_rxn:      resd 1
rf_need:     resd 1
rf_acc:      resd 1
rf_accn:     resd 1
rf_txn:      resd 1
rf_nsym:     resd 1
rf_rx_good:  resd 1
rf_fec:      resb 1
rf_rxfec:    resb 1
rf_hadbad:   resb 1
rf_txb:      resb RF_MAXB
rf_rxb:      resb RF_MAXB
HIRES rf_txsym, RF_MAXB*3                 ; (high bss: low memory is full)
section .text
