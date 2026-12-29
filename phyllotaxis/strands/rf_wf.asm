; ============================================================================
; rf_wf.asm — Layer 8: the waterfall carrier (rf carrier waterfall)
;
; The whole band at once, looking like hiss. One symbol = 256 samples plus a
; 64-sample cyclic lead (320 samples, 150 symbols/s at 48 kHz). In it, 84
; tones at bins 4..87 (750 Hz .. 16.3 kHz), every one the same height, each
; with its own phase:
;
;     phase(bin, symbol) = running data phase + K(bin, symbol)
;
;   data:  every bin carries 2 bits a symbol as a quarter-turn step of its
;          phase from the symbol before (differential: the cable's own delay
;          and colouring cancel), steps of 1/8, 3/8, 5/8, 7/8 turn
;   K:     a key phase in 1/256 turns, fresh for every bin of every symbol:
;          phimix(link key, "WF" | symbol number). Without the key every bin's
;          phase is a new random number each symbol, so what is on the wire is
;          84 equal tones of random phase = band-limited white noise: a flat,
;          even waterfall with nothing repeating in it.
;
; 84 bins × 2 bits = 168 bits a symbol = 24 Hamming(7,4) words = 12 bytes.
; A word's 7 bits sit 24 positions apart, so they land on bins 12 apart: one
; weak part of the band costs each word at most one bit, which it corrects.
; 12 bytes × 150 = 1800 bytes/s (14.4 kbit/s) at 48 kHz, after correction.
;
; Sync: symbol 0 is keyed noise both ends can make. The receiver slides it
; over what it heard (normalised correlation, found at ≥ 0.4, best in the
; next 320 samples). Symbol 1 is the phase reference, data from symbol 2.
; The frame inside is the same one the tones carry ('Z' 'R' atom len symbol
; | packet | check).
; ============================================================================

WF_N        equ 256
WF_CP       equ 64
WF_SYM      equ WF_N + WF_CP
WF_B0       equ 4                        ; first bin
WF_NB       equ 84                       ; bins
WF_W        equ 24                       ; Hamming words a symbol
WF_BYTES    equ 12                       ; bytes a symbol
WF_AMP      equ 700                      ; per bin: RMS ≈ 700·√42 ≈ 4500
WF_MAXS     equ 2 + (RF_MAXB + WF_BYTES - 1) / WF_BYTES
WF_EARLY    equ 16                       ; window starts this far into the lead

section .text

; wf_init: the cosine table (Q15, 256 entries)
wf_init:
    cmp  byte [rel wf_ready], 0
    jne  .x
    mov  byte [rel wf_ready], 1
    push rbx
    xor  ebx, ebx
.c: mov  eax, ebx
    shl  eax, 24                         ; ebx/256 turn
    call fx_cos                          ; Q30
    sar  rax, 15
    cmp  rax, 32767
    jle  .k
    mov  eax, 32767
.k: lea  rdx, [rel wf_cos]
    mov  [rdx + rbx*2], ax
    inc  ebx
    cmp  ebx, WF_N
    jb   .c
    pop  rbx
.x: ret

; wf_key: eax = symbol number → wf_k[0..83] key phases (1/256 turn)
wf_key:
    mov  word [rel wf_msg], 'WF'
    mov  [rel wf_msg + 2], eax
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel wf_msg]
    mov  ecx, 6
    lea  rax, [rel wf_k]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], WF_NB
    jmp  zh_phimix

; wf_synth: wf_ph[84] phases (1/256 turn) → rdi = 320 s16 samples (lead + body)
wf_synth:
    push rbx
    push r12
    push r13
    mov  r12, rdi
    xor  ebx, ebx                        ; n
.n: xor  r13d, r13d                      ; sum
    xor  ecx, ecx                        ; bin
.b: lea  eax, [rcx + WF_B0]
    imul eax, ebx
    lea  rdx, [rel wf_ph]
    movzx r8d, byte [rdx + rcx]
    add  eax, r8d
    and  eax, WF_N - 1
    lea  rdx, [rel wf_cos]
    movsx eax, word [rdx + rax*2]
    add  r13d, eax
    inc  ecx
    cmp  ecx, WF_NB
    jb   .b
    imul r13d, r13d, WF_AMP
    sar  r13d, 15
    cmp  r13d, 32767
    jle  .l
    mov  r13d, 32767
.l: cmp  r13d, -32767
    jge  .p
    mov  r13d, -32767
.p: mov  [r12 + WF_CP*2 + rbx*2], r13w   ; body
    cmp  ebx, WF_N - WF_CP
    jb   .q
    mov  [r12 + rbx*2 - (WF_N - WF_CP)*2], r13w   ; the lead repeats the tail
.q: inc  ebx
    cmp  ebx, WF_N
    jb   .n
    pop  r13
    pop  r12
    pop  rbx
    ret

; wf_bits: rsi = 12 bytes → wf_dib[84] dibits (Hamming + interleave)
wf_bits:
    lea  rdi, [rel wf_dib]
    xor  eax, eax
    mov  ecx, WF_NB
    rep  stosb
    xor  ecx, ecx                        ; word j
.w: mov  eax, ecx
    shr  eax, 1
    movzx eax, byte [rsi + rax]
    test ecx, 1
    jz   .lo
    shr  eax, 4
.lo:and  eax, 15
    lea  rdx, [rel rf_ham_enc]
    movzx eax, byte [rdx + rax]          ; 7-bit word
    xor  r8d, r8d                        ; bit i
.i: bt   eax, r8d
    jnc  .z
    imul r9d, r8d, WF_W
    add  r9d, ecx                        ; position
    mov  r10d, r9d
    shr  r10d, 1                         ; bin
    and  r9d, 1
    lea  rdx, [rel wf_dib]
    push rcx
    mov  ecx, r9d
    mov  r11d, 1
    shl  r11d, cl
    pop  rcx
    or   [rdx + r10], r11b
.z: inc  r8d
    cmp  r8d, 7
    jb   .i
    inc  ecx
    cmp  ecx, WF_W
    jb   .w
    ret

; dibit (b0, b1) → step in 1/8 turns: Gray, 00→1 01→3 11→5 10→7
wf_step:  db 1, 3, 7, 5                  ; index = b0 + 2·b1 (b0 = bit of the
                                         ; even position, b1 = the odd one)

; wf_frame: rf_txb (rf_txn bytes) → wf_tx (whole frame, s16), rf_nsym, wf_len
wf_frame:
    push rbx
    push r12
    push r13
    call wf_init
    ; symbols 0 (sync) and 1 (reference): data phase 0
    lea  rdi, [rel wf_run]
    xor  eax, eax
    mov  ecx, WF_NB
    rep  stosb
    xor  ebx, ebx                        ; symbol
    mov  eax, [rel rf_txn]
    add  eax, WF_BYTES - 1
    xor  edx, edx
    mov  ecx, WF_BYTES
    div  ecx
    lea  r13d, [rax + 2]                 ; symbols in all
.s: cmp  ebx, r13d
    jae  .d
    cmp  ebx, 2
    jb   .ph
    ; data: 12 bytes (zero past the frame's end)
    lea  rdi, [rel wf_tmp]
    xor  eax, eax
    mov  ecx, WF_BYTES
    rep  stosb
    lea  eax, [rbx - 2]
    imul eax, eax, WF_BYTES              ; first byte
    xor  ecx, ecx
.cb:lea  edx, [rax + rcx]
    cmp  edx, [rel rf_txn]
    jae  .cd
    lea  r8, [rel rf_txb]
    mov  r9b, [r8 + rdx]
    lea  r8, [rel wf_tmp]
    mov  [r8 + rcx], r9b
    inc  ecx
    cmp  ecx, WF_BYTES
    jb   .cb
.cd:lea  rsi, [rel wf_tmp]
    call wf_bits
    xor  ecx, ecx
.st:lea  rdx, [rel wf_dib]
    movzx eax, byte [rdx + rcx]
    lea  rdx, [rel wf_step]
    movzx eax, byte [rdx + rax]
    shl  eax, 5                          ; 1/8 turn = 32/256
    lea  rdx, [rel wf_run]
    add  [rdx + rcx], al
    inc  ecx
    cmp  ecx, WF_NB
    jb   .st
.ph:
    mov  eax, ebx
    call wf_key
    xor  ecx, ecx
.k: lea  rdx, [rel wf_run]
    mov  al, [rdx + rcx]
    lea  rdx, [rel wf_k]
    add  al, [rdx + rcx]
    lea  rdx, [rel wf_ph]
    mov  [rdx + rcx], al
    inc  ecx
    cmp  ecx, WF_NB
    jb   .k
    imul eax, ebx, WF_SYM * 2
    lea  rdi, [rel wf_tx]
    add  rdi, rax
    call wf_synth
    inc  ebx
    jmp  .s
.d: mov  [rel rf_nsym], r13d
    pop  r13
    pop  r12
    pop  rbx
    ret

; wf_gen: rdi = dst (stereo s16), ecx = frames
wf_gen:
.f: test ecx, ecx
    jz   .x
    xor  edx, edx
    mov  rax, [rel rf_tx_i]
    sub  rax, [rel rf_lead]
    jb   .put
    imul r8d, [rel rf_nsym], WF_SYM
    cmp  rax, r8
    jae  .put
    lea  r8, [rel wf_tx]
    mov  dx, [r8 + rax*2]
.put:
    mov  [rdi], dx
    mov  [rdi + 2], dx
    add  rdi, 4
    inc  qword [rel rf_tx_i]
    dec  ecx
    jmp  .f
.x: ret

; ── RX ──────────────────────────────────────────────────────────────────────
wf_rx_reset:
    call wf_init
    xor  eax, eax
    call wf_key                          ; the sync symbol, as both ends make it
    lea  rdi, [rel wf_ph]
    lea  rsi, [rel wf_k]
    mov  ecx, WF_NB
    rep  movsb
    lea  rdi, [rel wf_scr]               ; build it, keep its body
    call wf_synth
    lea  rsi, [rel wf_scr + WF_CP*2]
    lea  rdi, [rel wf_tpl]
    mov  ecx, WF_N
    rep  movsw
    xor  eax, eax                        ; its energy
    xor  ecx, ecx
.e: lea  rdx, [rel wf_tpl]
    movsx r8, word [rdx + rcx*2]
    imul r8, r8
    add  rax, r8
    inc  ecx
    cmp  ecx, WF_N
    jb   .e
    shr  rax, 8
    mov  [rel wf_et], rax
    ret

; wf_poll: rsi = stereo s16 frames, ecx = count
wf_poll:
    push rbx
    cmp  dword [rel rf_st], 0            ; searching and half full: keep the
    jne  .k                              ; last 4096 samples
    mov  rax, [rel rf_ncap]
    cmp  rax, RF_CAPMAX / 2
    jb   .k
    push rsi
    push rcx
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2 - 8192]
    mov  rdi, [rel rf_cap]
    mov  ecx, 4096
    rep  movsw
    pop  rcx
    pop  rsi
    mov  qword [rel rf_ncap], 4096
    mov  qword [rel rf_scan], 0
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
    call wf_run_rx
    pop  rbx
    ret

; wf_corr: rax = sample offset → rax = (c/256)², rdx = (Ex/256) (≥ 1)
wf_corr:
    mov  rsi, [rel rf_cap]
    lea  rsi, [rsi + rax*2]
    lea  rdi, [rel wf_tpl]
    xor  eax, eax                        ; c
    xor  r8d, r8d                        ; Ex
    xor  ecx, ecx
.m: movsx r9, word [rsi + rcx*2]
    movsx r10, word [rdi + rcx*2]
    imul r10, r9
    add  rax, r10
    imul r9, r9
    add  r8, r9
    inc  ecx
    cmp  ecx, WF_N
    jb   .m
    sar  rax, 8
    imul rax, rax
    shr  r8, 8
    jnz  .o
    inc  r8
.o: mov  rdx, r8
    ret

; wf_run_rx: 0 search, 4 data, 5 done
wf_run_rx:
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
.s: mov  rax, [rel rf_scan]
    add  rax, WF_N + WF_SYM
    cmp  rax, [rel rf_ncap]
    ja   .x
    mov  rax, [rel rf_scan]
    call wf_corr
    ; ρ² ≥ 0.16: c² ≥ 0.16 · Et · Ex
    mov  r8, rax
    mov  rax, [rel wf_et]
    imul rax, rdx
    xor  edx, edx
    mov  ecx, 25
    div  rcx                             ; · 4/25 = 0.16
    shl  rax, 2
    cmp  r8, rax
    jae  .found
    inc  qword [rel rf_scan]
    jmp  .s
.found:
    ; best ρ² in the next symbol's worth of samples: compare c²/Ex
    mov  r12, [rel rf_scan]
    mov  r13, r12
    xor  r14d, r14d                      ; best c²/Ex
    xor  ebx, ebx
.r: lea  rax, [r12 + rbx]
    call wf_corr
    mov  rcx, rdx
    xor  edx, edx
    div  rcx
    cmp  rax, r14
    jbe  .rn
    mov  r14, rax
    lea  r13, [r12 + rbx]
.rn:inc  ebx
    cmp  ebx, WF_SYM
    jb   .r
    mov  [rel wf_o], r13
    mov  [rel rf_regs + RF_OFFSET], r13d
    ; quality: ρ in percent = √(c²/Ex / Et) · 100
    mov  rax, r14
    imul rax, rax, 10000
    xor  edx, edx
    mov  rcx, [rel wf_et]
    div  rcx
    call rf_isqrt
    mov  [rel wf_q], eax
    mov  dword [rel rf_need], 0
    mov  dword [rel wf_got], 0
    mov  dword [rel rf_st], 4
.data:
    ; symbol 1 = reference, then data symbols one by one
    mov  eax, [rel wf_got]
    lea  ecx, [rax + 2]                  ; data symbol index got → symbol got+2
    imul rcx, rcx, WF_SYM
    add  rcx, [rel wf_o]
    sub  rcx, WF_EARLY
    add  rcx, WF_N
    cmp  rcx, [rel rf_ncap]
    ja   .x
    cmp  dword [rel wf_got], 0
    jne  .dd
    mov  eax, 1                          ; the reference
    call wf_dft_sym
    call wf_keep_ref
.dd:
    mov  eax, [rel wf_got]
    add  eax, 2
    call wf_dft_sym
    call wf_decide                       ; → 12 bytes at rf_rxb + 12·got
    call wf_keep_ref
    inc  dword [rel wf_got]
    ; header in after 2 data symbols
    cmp  dword [rel rf_need], 0
    jne  .chk
    cmp  dword [rel wf_got], 2
    jb   .again
    cmp  word [rel rf_rxb], 'ZR'
    jne  .false
    movzx ecx, word [rel rf_rxb + 3]
    add  ecx, 21
    cmp  ecx, RF_MAXB
    ja   .false
    mov  [rel rf_need], ecx
.chk:
    mov  eax, [rel wf_got]
    imul eax, eax, WF_BYTES
    cmp  eax, [rel rf_need]
    jb   .again
    mov  eax, [rel rf_need]
    mov  [rel rf_rxn], eax
    mov  eax, [rel wf_got]
    add  eax, 2
    mov  [rel rf_regs + RF_RXSYM], eax
    mov  [rel rf_symn], eax
    mov  eax, [rel wf_q]
    shl  eax, 16
    mov  [rel rf_regs + RF_SNR], eax
    call rf_rx_frame
    cmp  dword [rel rf_rx_good], 0
    jne  .fin
    mov  byte [rel rf_hadbad], 1
.false:
    mov  rax, [rel wf_o]
    add  rax, WF_SYM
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

; wf_dft_sym: eax = symbol number → wf_xr/wf_xi[84] (key phase removed, /2^16)
wf_dft_sym:
    push rbx
    push r12
    push r13
    push r14
    mov  r14d, eax
    call wf_key
    mov  eax, r14d
    imul rax, rax, WF_SYM
    add  rax, [rel wf_o]
    sub  rax, WF_EARLY
    mov  r12, [rel rf_cap]
    lea  r12, [r12 + rax*2]
    xor  ebx, ebx                        ; bin
.b: xor  r13d, r13d
    xor  r13, r13                        ; re
    xor  r11, r11                        ; im
    xor  ecx, ecx                        ; n
.n: lea  eax, [rbx + WF_B0]
    imul eax, ecx
    and  eax, WF_N - 1
    lea  rdx, [rel wf_cos]
    movsx r8, word [rdx + rax*2]         ; cos
    sub  eax, 64
    and  eax, WF_N - 1
    movsx r9, word [rdx + rax*2]         ; sin = cos(θ − ¼)
    movsx r10, word [r12 + rcx*2]
    imul r8, r10
    imul r9, r10
    add  r13, r8
    sub  r11, r9                         ; e^{−jθ}
    inc  ecx
    cmp  ecx, WF_N
    jb   .n
    sar  r13, 16
    sar  r11, 16
    ; remove the key phase: × e^{−jK}
    lea  rdx, [rel wf_k]
    movzx eax, byte [rdx + rbx]
    lea  rdx, [rel wf_cos]
    movsx r8, word [rdx + rax*2]         ; cos K
    sub  eax, 64
    and  eax, WF_N - 1
    movsx r9, word [rdx + rax*2]         ; sin K
    ; (r + j i)(c − j s) = (r c + i s) + j (i c − r s)
    mov  rax, r13
    imul rax, r8
    mov  rdx, r11
    imul rdx, r9
    add  rax, rdx
    sar  rax, 15
    mov  rdx, r11
    imul rdx, r8
    mov  r10, r13
    imul r10, r9
    sub  rdx, r10
    sar  rdx, 15
    lea  r8, [rel wf_xr]
    mov  [r8 + rbx*8], rax
    lea  r8, [rel wf_xi]
    mov  [r8 + rbx*8], rdx
    inc  ebx
    cmp  ebx, WF_NB
    jb   .b
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; wf_keep_ref: this symbol becomes the next one's reference
wf_keep_ref:
    lea  rsi, [rel wf_xr]
    lea  rdi, [rel wf_pr]
    mov  ecx, WF_NB
    rep  movsq
    lea  rsi, [rel wf_xi]
    lea  rdi, [rel wf_pi]
    mov  ecx, WF_NB
    rep  movsq
    ret

; wf_decide: Z = X · conj(P) per bin → dibits → words → 12 bytes at
; rf_rxb + 12·wf_got
wf_decide:
    push rbx
    xor  ebx, ebx
.b: lea  rdx, [rel wf_xr]
    mov  rax, [rdx + rbx*8]              ; xr
    lea  rdx, [rel wf_xi]
    mov  r8, [rdx + rbx*8]               ; xi
    lea  rdx, [rel wf_pr]
    mov  r9, [rdx + rbx*8]               ; pr
    lea  rdx, [rel wf_pi]
    mov  r10, [rdx + rbx*8]              ; pi
    ; Re Z = xr pr + xi pi, Im Z = xi pr − xr pi
    mov  rcx, rax
    imul rcx, r9
    mov  rdx, r8
    imul rdx, r10
    add  rcx, rdx                        ; re
    mov  r11, r8
    imul r11, r9
    imul rax, r10
    sub  r11, rax                        ; im
    ; quadrant → dibit (wf_step's inverse): (+,+) 0, (−,+) 1, (+,−) 2, (−,−) 3
    xor  eax, eax
    test rcx, rcx
    jns  .re
    or   eax, 1
.re:test r11, r11
    jns  .s
    or   eax, 2
.s: lea  rdx, [rel wf_dib]
    mov  [rdx + rbx], al
    inc  ebx
    cmp  ebx, WF_NB
    jb   .b
    ; words: bit i of word j at position i·24 + j
    mov  eax, [rel wf_got]
    imul eax, eax, WF_BYTES
    lea  rdi, [rel rf_rxb]
    add  rdi, rax
    xor  eax, eax
    mov  ecx, WF_BYTES
    push rdi
    rep  stosb
    pop  rdi
    xor  ecx, ecx                        ; word j
.wj:xor  r8d, r8d                        ; the 7 bits
    xor  r9d, r9d                        ; i
.wi:imul r10d, r9d, WF_W
    add  r10d, ecx
    mov  r11d, r10d
    shr  r11d, 1
    lea  rdx, [rel wf_dib]
    movzx eax, byte [rdx + r11]
    and  r10d, 1
    push rcx
    mov  ecx, r10d
    shr  eax, cl
    pop  rcx
    and  eax, 1
    push rcx
    mov  ecx, r9d
    shl  eax, cl
    pop  rcx
    or   r8d, eax
    inc  r9d
    cmp  r9d, 7
    jb   .wi
    lea  rdx, [rel rf_ham_dec]
    movzx eax, byte [rdx + r8]
    mov  edx, ecx
    shr  edx, 1
    test ecx, 1
    jz   .lo
    shl  eax, 4
.lo:or   [rdi + rdx], al
    inc  ecx
    cmp  ecx, WF_W
    jb   .wj
    pop  rbx
    ret

; wf_show
wf_show:
    lea  rsi, [rel wf_m_show]
    jmp  sub_puts

wf_m_show: db "[rf] carrier = waterfall: 84 equal tones 750 Hz..16.3 kHz, each phase keyed fresh every symbol (looks like white noise), 2 bits a tone a symbol, Hamming 7,4 across the band: 12 bytes a 320-sample symbol, 14.4 kbit/s at 48 kHz",10,0

section .bss
alignb 8
wf_o:      resq 1
wf_et:     resq 1
HIRES wf_xr, WF_NB * 8                   ; (high bss: low memory is full)
HIRES wf_xi, WF_NB * 8
HIRES wf_pr, WF_NB * 8
HIRES wf_pi, WF_NB * 8
wf_q:      resd 1
wf_got:    resd 1
wf_msg:    resb 8
HIRES wf_cos, WF_N * 2                    ; (high bss: room for the face checkpoints)
HIRES wf_tpl, WF_N * 2                    ; (high bss: room for the face checkpoints)
HIRES wf_scr, WF_SYM * 2                  ; (high bss: room for the face checkpoints)
%ifdef HDGL_METAL
wf_tx      equ 0x0E5A0000               ; out of low memory (it reached the firmware's EBDA)
%else
wf_tx:     resw WF_SYM * WF_MAXS
%endif
wf_k:      resb WF_NB
wf_ph:     resb WF_NB
wf_run:    resb WF_NB
wf_dib:    resb WF_NB
wf_tmp:    resb WF_BYTES
wf_ready:  resb 1
section .text
