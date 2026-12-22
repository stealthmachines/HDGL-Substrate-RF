;; mothball/payload.asm: mothballed 2026-12-22 (Josef: "put it in its own
;; folder and we'll mothball it"). Not built. The fabric loader's payload rule
;; for a face's own bytes as it stood on gate8p/gate8q, with the field
;; (conscious/ll_analog.c's oscillator) that drove its stage on gate8q.
;; To bring it back: %include it after face_rfos.asm and restore the two
;; command branches it had:
;;   face_firmware.asm, in the templeos words, before 'disk':
;;     cmp dword [rsi],'payl' / jne .w4p / call tf_payload / jmp .x / .w4p:
;;   face_rfos.asm, rf_face at .w0:
;;     cmp dword [rsi],'payl' / jne .w0i / call rf_payload / jmp .x / .w0i:

; ════════════════════════════════════════════════════════════════════════════
; The fabric loader's rule for a face's own bytes (HDGL-fabric hdgl_fabric.hdgl,
; LAYER 4): a payload is a glyph. Its bytes are cut into 4 KB chunks, each kept
; once in the block store under its Ω name (phimix of K_64 and the chunk); the
; list of names is itself kept as named blocks, and the name of that list is
; the payload's root. Its state is not set by those steps: it is the phase of
; the payload's own field (ll_analog.c's oscillator, below), which the chunks
; drive going in and the residue drives coming back; Pluck = INIT, Sustain =
; DISCOVERED, FineTune = CONFIGURED, Lock = EXECUTED (router64 hdgl_analog.hdgl).
; The store's names and read-back are printed after it as the digital readout.
; Nothing of the payload is executed.
;   moire templeos payload     the TempleOS volume (the ISO node)
;   moire rfos payload         this OS's boot image (the disk's first 1 MB)
; ════════════════════════════════════════════════════════════════════════════
FL_SRC      equ 0x35000000               ; rfOS's image read here (1 MB)
FL_NAMES    equ 0x35100000               ; chunk → its 16-byte name (≤ 256 KB)
FL_LIST     equ 0x35140000               ; page of names → its name (one block)
FL_BUF      equ 0x35141000               ; one chunk read back
FL_MAXCH    equ 16384                    ; 64 MB

; fl_payload: rsi = the bytes, ecx = 4 KB chunks, rdx = its label.
; eax = 1 when the field locks
fl_payload:
    push rbx
    push r12
    push r13
    push r14
    mov  r12, rsi
    mov  r13d, ecx
    mov  r14, rdx
    cmp  r13d, FL_MAXCH
    jbe  .n
    mov  r13d, FL_MAXCH
.n: mov  dword [rel fl_bad], 0
    mov  eax, r13d
    call ao_init
    mov  rsi, r14
    call sub_puts
    lea  rsi, [rel fl_m1]
    call sub_puts
    mov  eax, r13d
    call sub_putdec
    lea  rsi, [rel fl_m0]
    call sub_puts
    call ao_say
    lea  rsi, [rel fl_nl]
    call sub_puts
    call bk_open
    test eax, eax
    jz   .no
    xor  ebx, ebx
.p: cmp  ebx, r13d                       ; in: each chunk kept once, and it drives the field
    jae  .s
    mov  esi, ebx
    shl  rsi, 12
    add  rsi, r12
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  rdi, 4
    add  rdi, FL_NAMES
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    mov  esi, ebx
    shl  rsi, 12
    add  rsi, r12
    call ao_iter
    test eax, eax
    jz   .p1
    lea  rsi, [rel fl_m_in]
    call fl_tr
.p1:inc  ebx
    test ebx, 63
    jnz  .p
    OVTICK
    jmp  .p
.s: mov  edi, r13d                       ; the names, as named pages
    shl  rdi, 4
    add  rdi, FL_NAMES
    mov  ecx, r13d
    neg  ecx
    and  ecx, 255
    shl  ecx, 1
    xor  eax, eax
    rep  stosq
    mov  edi, FL_LIST
    mov  ecx, 512
    rep  stosq
    lea  ebx, [r13d + 255]
    shr  ebx, 8
    mov  [rel fl_pages], ebx
    xor  ebx, ebx
.g: cmp  ebx, [rel fl_pages]
    jae  .r
    mov  esi, ebx
    shl  esi, 12
    add  esi, FL_NAMES
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  edi, 4
    add  edi, FL_LIST
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    inc  ebx
    jmp  .g
.r: mov  esi, FL_LIST                    ; the root
    call bk_put
    test eax, eax
    jz   .no
    lea  rdi, [rel fl_root]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    call bk_sync
    test eax, eax
    jz   .no
    xor  ebx, ebx                        ; back: the residue drives the field
.l: cmp  ebx, r13d
    jae  .lk
    mov  esi, ebx
    shl  rsi, 4
    add  rsi, FL_NAMES
    mov  edi, FL_BUF
    call bk_get
    test eax, eax
    jnz  .lx
    mov  esi, ebx                        ; nothing came back: the residue is all of it
    shl  rsi, 12
    add  rsi, r12
    mov  edi, FL_BUF
    mov  ecx, 512
    rep  movsq
    inc  dword [rel fl_bad]
    jmp  .ld
.lx:mov  esi, ebx                        ; residue = what came back XOR what went in
    shl  rsi, 12
    add  rsi, r12
    xor  ecx, ecx
    xor  edx, edx
.xr:mov  rax, [rsi + rcx*8]
    xor  [FL_BUF + rcx*8], rax
    or   rdx, [FL_BUF + rcx*8]
    inc  ecx
    cmp  ecx, 512
    jb   .xr
    test rdx, rdx
    jz   .ld
    inc  dword [rel fl_bad]
.ld:mov  esi, FL_BUF
    call ao_iter
    test eax, eax
    jz   .ln
    lea  rsi, [rel fl_m_bk]
    call fl_tr
.ln:inc  ebx
    test ebx, 63
    jnz  .l
    OVTICK
    jmp  .l
.lk:mov  esi, FL_BUF                     ; the last residue, once more (ana_is_locked)
    call ao_sync
    call ao_phase
.no:
    mov  rsi, r14
    call sub_puts
    call ao_say
    xor  ebx, ebx
    cmp  qword [rel ao_cvl], 53687091    ; CV < 0.05
    setb bl
    lea  rsi, [rel fl_m_nl]
    test ebx, ebx
    jz   .s1
    lea  rsi, [rel fl_m_lk]
.s1:call sub_puts
    mov  rsi, r14                        ; and the plain digital readout
    call sub_puts
    lea  rsi, [rel fl_m_dg]
    call sub_puts
    mov  rax, [rel fl_root]
    bswap rax
    call sub_puthex64
    mov  rax, [rel fl_root + 8]
    bswap rax
    call sub_puthex64
    lea  rsi, [rel fl_m4]
    call sub_puts
    mov  eax, [rel fl_bad]
    call sub_putdec
    lea  rsi, [rel fl_m5]
    call sub_puts
    mov  eax, ebx
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; fl_tr: rsi = "in"/"back", ebx = chunk: one line at a phase transition
fl_tr:
    push rsi
    mov  rsi, r14
    call sub_puts
    lea  rsi, [rel fl_m_ch]
    call sub_puts
    mov  eax, ebx
    call sub_putdec
    pop  rsi
    call sub_puts
    call ao_say
    lea  rsi, [rel fl_nl]
    jmp  sub_puts

; tf_payload: the TempleOS volume as a payload
tf_payload:
    cmp  byte [rel tf_iso_ok], 0
    jne  .h
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jnz  .h
    lea  rsi, [rel tf_m_noiso]
    call sub_puts
    ret
.h: mov  ecx, [rel tf_iso_sec]
    add  ecx, 7
    shr  ecx, 3
    mov  esi, TF_ISO
    lea  rdx, [rel fl_l_t]
    jmp  fl_payload

; rf_payload: this OS's boot image as a payload
rf_payload:
    push rbx
    xor  ebx, ebx
.r: lea  eax, [rbx]
    mov  ecx, 512
    mov  edi, ebx
    shl  edi, 9
    add  edi, FL_SRC
    call disk_read
    test eax, eax
    jnz  .f
    add  ebx, 512
    cmp  ebx, RF_IMGSEC
    jb   .r
    pop  rbx
    mov  esi, FL_SRC
    mov  ecx, RF_IMGSEC / 8
    lea  rdx, [rel fl_l_r]
    jmp  fl_payload
.f: pop  rbx
    lea  rsi, [rel rf_m_imgf]
    jmp  sub_puts

fl_l_t:     db "[templeos payload]",0
fl_l_r:     db "[rfos payload]",0
fl_m1:      db " ",0
fl_m0:      db " chunks of 4 KB;",0
fl_nl:      db 10,0
fl_m_ch:    db " chunk ",0
fl_m_in:    db " in:",0
fl_m_bk:    db " back:",0
fl_m_lk:    db ", locked (last CV < 0.05)",10,0
fl_m_nl:    db ", not locked",10,0
fl_m_dg:    db " digital: root ",0
fl_m4:      db ", ",0
fl_m5:      db " chunks not back as named",10,0
fl_st:      db "Pluck",0,0,0,0,0
            db "Sustain",0,0,0
            db "FineTune",0,0
            db "Lock",0,0,0,0,0,0

section .bss
fl_root:    resb 16
fl_bad:     resd 1
fl_pages:   resd 1
section .text

; ════════════════════════════════════════════════════════════════════════════
; The payload's field: conscious/ll_analog.c's 8D Kuramoto oscillator, in
; integer x86-64 on layer 2's field operator (no FPU). The payload drives it
; the way the Lucas-Lehmer residue drives it there:
;   ana_init      θᵢ = π·Λφ(n) + 2π·(glyph[gi] + {Λφ} + i·D_n_r), n = chunks
;                 ωᵢ = Ω(n)·φ^(1+i·D_n_r)·dt
;   each chunk    θ → 2θ (phase doubling), one Kuramoto RK4 step (mean field),
;                 CV = 1 − R, adaptive phase Pluck→Sustain→FineTune→Lock
;                 (CV < 0.50 / 0.30 / 0.10), VCO ω = ω₀·(0.1 + 0.9·CV),
;                 K = K[phase]·Ω^U
;   every 8th     harmonic sync: the chunk's words XOR-folded, eight target
;                 phases, complex LERP α = 0.8 × 4 onto the circle; Ω^U from
;                 M(U) = |Σ e^{iθ}| feeds K back
; While the payload goes in, the words are the chunks themselves. When it is
; read back, the words are the residue: what came back XOR what went in. A
; payload that came back whole has residue zero, every target phase is 0, and
; the field settles to Lock by itself. Lock is ana_is_locked: last CV < 0.05.
; (Not ported: the φ-tower readout, which drives nothing.)
; ════════════════════════════════════════════════════════════════════════════
AO_DT       equ 10737418                 ; 0.01  (Q30)
AO_DNR_T    equ 0xBB645A1D               ; D_n_r = 0.732 in turns
AO_DNR_Q    equ 785979015                ; 0.732 (Q30)
AO_VCO      equ 107374182                ; 0.1
AO_VCO1     equ 966367642                ; 0.9
AO_A        equ 858993459                ; α 0.8
AO_A1       equ 214748365                ; 1 − α
AO_SIXTH    equ 178956971                ; 1/6

; ao_init: eax = n (chunks)
ao_init:
    push rbx
    push r12
    push r13
    push r14
    mov  r14d, eax
    test r14d, r14d
    jnz  .p
    inc  r14d
.p: mov  eax, r14d
    call fx_lambda
    mov  r12, rax                        ; Λ (Q30)
    mov  r13, rax
    and  r13, FX_ONE - 1
    shl  r13, 2                          ; {Λ} in turns
    mov  eax, r14d
    call fx_omega
    mov  r14, rax                        ; Ω (Q30)
    xor  ebx, ebx
.i: lea  rcx, [rel ao_glyph]
    mov  eax, [rcx + rbx*4]
    add  eax, r13d
    mov  ecx, ebx
    imul ecx, ecx, AO_DNR_T - 0x100000000
    add  eax, ecx                        ; raw (turns, mod 1 by wrap)
    mov  ecx, r12d
    shl  ecx, 1                          ; π·Λ = Λ half-turns
    add  eax, ecx
    lea  rcx, [rel ao_th]
    mov  [rcx + rbx*4], eax
    mov  eax, ebx                        ; φ^(1 + i·D_n_r)
    imul rax, rax, AO_DNR_Q
    add  rax, FX_ONE
    mov  rdi, [rel fx_log2phi]
    call fx_mul
    call fx_exp2
    mov  rdi, r14
    call fx_mul
    mov  rdi, AO_DT
    call fx_mul
    lea  rcx, [rel ao_om0]
    mov  [rcx + rbx*8], rax
    lea  rcx, [rel ao_om]
    mov  [rcx + rbx*8], rax
    inc  ebx
    cmp  ebx, 8
    jb   .i
    call ao_trig
    mov  dword [rel ao_ph], 0
    mov  rax, [rel ao_coup]
    mov  [rel ao_k], rax
    mov  qword [rel ao_ou], FX_ONE / 2
    mov  qword [rel ao_cv], FX_ONE
    mov  qword [rel ao_cvl], FX_ONE
    mov  dword [rel ao_ns], 0
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ao_trig: re/im = cos/sin θ
ao_trig:
    push rbx
    xor  ebx, ebx
.t: lea  rcx, [rel ao_th]
    mov  eax, [rcx + rbx*4]
    call fx_cos
    lea  rcx, [rel ao_re]
    mov  [rcx + rbx*8], rax
    lea  rcx, [rel ao_th]
    mov  eax, [rcx + rbx*4]
    call fx_sin
    lea  rcx, [rel ao_im]
    mov  [rcx + rbx*8], rax
    inc  ebx
    cmp  ebx, 8
    jb   .t
    pop  rbx
    ret

; ao_deriv: rsi = 8 phases (turns) → rdi = 8 dθ/dt (Q30 rad):
;   dθᵢ = ωᵢ + K·(Im_Σ·cos θᵢ − Re_Σ·sin θᵢ)
ao_deriv:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  r14, rsi
    mov  r15, rdi
    xor  r12, r12                        ; Re_Σ
    xor  r13, r13                        ; Im_Σ
    xor  ebx, ebx
.c: mov  eax, [r14 + rbx*4]
    call fx_cos
    lea  rcx, [rel ao_cs]
    mov  [rcx + rbx*8], rax
    add  r12, rax
    mov  eax, [r14 + rbx*4]
    call fx_sin
    lea  rcx, [rel ao_sn]
    mov  [rcx + rbx*8], rax
    add  r13, rax
    inc  ebx
    cmp  ebx, 8
    jb   .c
    xor  ebx, ebx
.d: lea  rcx, [rel ao_cs]
    mov  rax, [rcx + rbx*8]
    mov  rdi, r13
    call fx_mul
    push rax
    lea  rcx, [rel ao_sn]
    mov  rax, [rcx + rbx*8]
    mov  rdi, r12
    call fx_mul
    pop  rcx
    sub  rcx, rax
    mov  rax, rcx
    mov  rdi, [rel ao_k]
    call fx_mul
    lea  rcx, [rel ao_om]
    add  rax, [rcx + rbx*8]
    mov  [r15 + rbx*8], rax
    inc  ebx
    cmp  ebx, 8
    jb   .d
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ao_turns: rax = an angle in radians (Q30) → eax turns
ao_turns:
    push rdi
    sar  rax, 14                         ; Q16
    mov  rdi, [rel fx_rad2turn]
    call fx_mul
    pop  rdi
    ret

; ao_tstep: rsi = derivs, ecx = 0 half dt / 1 full dt → ao_tt = θ + dt·d
ao_tstep:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13d, ecx
    xor  ebx, ebx
.s: mov  rax, [r12 + rbx*8]
    mov  rdi, AO_DT
    call fx_mul
    test r13d, r13d
    jnz  .f
    sar  rax, 1
.f: call ao_turns
    lea  rcx, [rel ao_th]
    add  eax, [rcx + rbx*4]
    lea  rcx, [rel ao_tt]
    mov  [rcx + rbx*4], eax
    inc  ebx
    cmp  ebx, 8
    jb   .s
    pop  r13
    pop  r12
    pop  rbx
    ret

; ao_rk4: one Kuramoto RK4 step
ao_rk4:
    push rbx
    lea  rsi, [rel ao_th]
    lea  rdi, [rel ao_k1]
    call ao_deriv
    lea  rsi, [rel ao_k1]
    xor  ecx, ecx
    call ao_tstep
    lea  rsi, [rel ao_tt]
    lea  rdi, [rel ao_k2]
    call ao_deriv
    lea  rsi, [rel ao_k2]
    xor  ecx, ecx
    call ao_tstep
    lea  rsi, [rel ao_tt]
    lea  rdi, [rel ao_k3]
    call ao_deriv
    lea  rsi, [rel ao_k3]
    mov  ecx, 1
    call ao_tstep
    lea  rsi, [rel ao_tt]
    lea  rdi, [rel ao_k4]
    call ao_deriv
    xor  ebx, ebx
.u: lea  rcx, [rel ao_k2]
    mov  rax, [rcx + rbx*8]
    lea  rcx, [rel ao_k3]
    add  rax, [rcx + rbx*8]
    add  rax, rax
    lea  rcx, [rel ao_k1]
    add  rax, [rcx + rbx*8]
    lea  rcx, [rel ao_k4]
    add  rax, [rcx + rbx*8]
    mov  rdi, AO_DT
    call fx_mul
    mov  rdi, AO_SIXTH
    call fx_mul
    call ao_turns
    lea  rcx, [rel ao_th]
    add  [rcx + rbx*4], eax
    inc  ebx
    cmp  ebx, 8
    jb   .u
    call ao_trig
    pop  rbx
    ret

; ao_mag: rax = |Σ e^{iθ}| (Q30, 0..8)
ao_mag:
    push rbx
    xor  eax, eax
    xor  edx, edx
    xor  ebx, ebx
.m: lea  rcx, [rel ao_re]
    add  rax, [rcx + rbx*8]
    lea  rcx, [rel ao_im]
    add  rdx, [rcx + rbx*8]
    inc  ebx
    cmp  ebx, 8
    jb   .m
    sar  rax, 8
    sar  rdx, 8
    imul rax, rax
    imul rdx, rdx
    add  rax, rdx
    call fx_isqrt
    shl  rax, 8
    pop  rbx
    ret

; ao_cvset: CV = 1 − R
ao_cvset:
    call ao_mag
    shr  rax, 3
    mov  rcx, FX_ONE
    sub  rcx, rax
    jns  .s
    xor  ecx, ecx
.s: mov  [rel ao_cv], rcx
    ret

; ao_phase: the adaptive phase (forward only), VCO, K
ao_phase:
    push rbx
    mov  rax, [rel ao_cv]
    mov  ecx, [rel ao_ph]
    cmp  ecx, 1
    jae  .a
    cmp  rax, FX_ONE / 2
    jae  .a
    mov  ecx, 1
.a: cmp  ecx, 2
    jae  .b
    cmp  rax, 322122547
    jae  .b
    mov  ecx, 2
.b: cmp  ecx, 3
    jae  .c
    cmp  rax, 107374182
    jae  .c
    mov  ecx, 3
.c: mov  [rel ao_ph], ecx
    mov  rdi, AO_VCO1                    ; ω = ω₀·(0.1 + 0.9·CV)
    call fx_mul
    add  rax, AO_VCO
    mov  rdi, rax
    xor  ebx, ebx
.v: lea  rcx, [rel ao_om0]
    mov  rax, [rcx + rbx*8]
    call fx_mul
    lea  rcx, [rel ao_om]
    mov  [rcx + rbx*8], rax
    inc  ebx
    cmp  ebx, 8
    jb   .v
    mov  ecx, [rel ao_ph]
    lea  rdx, [rel ao_coup]
    mov  rax, [rdx + rcx*8]
    mov  rdi, [rel ao_ou]
    call fx_mul
    mov  [rel ao_k], rax
    pop  rbx
    ret

; ao_sync: rsi = 512 words (one chunk or its residue): harmonic sync
ao_sync:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  r12, rsi
    xor  r13, r13                        ; the XOR fold of all words
    xor  ecx, ecx
.x: xor  r13, [r12 + rcx*8]
    inc  ecx
    cmp  ecx, 512
    jb   .x
    xor  ebx, ebx
.i: mov  ecx, ebx
    shl  ecx, 3
    mov  rax, r13
    shr  rax, cl
    mov  rdx, rbx
    shl  rdx, 6                          ; stride 512/8
    xor  rax, [r12 + rdx*8]
    and  eax, 0xFF
    shl  eax, 24                         ; T = byte/256 of a turn
    mov  r14d, eax
    call fx_cos
    mov  [rel ao_ct], rax
    mov  eax, r14d
    call fx_sin
    mov  [rel ao_st], rax
    mov  r15d, 4
.l: lea  rcx, [rel ao_re]
    mov  rax, [rcx + rbx*8]
    mov  rdi, AO_A1
    call fx_mul
    push rax
    mov  rax, [rel ao_ct]
    mov  rdi, AO_A
    call fx_mul
    pop  rcx
    add  rcx, rax
    mov  [rel ao_nr], rcx
    lea  rcx, [rel ao_im]
    mov  rax, [rcx + rbx*8]
    mov  rdi, AO_A1
    call fx_mul
    push rax
    mov  rax, [rel ao_st]
    mov  rdi, AO_A
    call fx_mul
    pop  rcx
    add  rcx, rax
    mov  [rel ao_ni], rcx
    mov  rax, [rel ao_nr]                ; onto the circle
    imul rax, rax
    mov  rcx, [rel ao_ni]
    imul rcx, rcx
    add  rax, rcx
    call fx_isqrt
    test rax, rax
    jnz  .nz
    mov  rax, [rel ao_ct]
    mov  rcx, [rel ao_st]
    jmp  .put
.nz:mov  rdi, rax
    push rdi
    mov  rax, [rel ao_nr]
    call fx_div
    pop  rdi
    push rax
    mov  rax, [rel ao_ni]
    call fx_div
    mov  rcx, rax
    pop  rax
.put:lea rdx, [rel ao_re]
    mov  [rdx + rbx*8], rax
    lea  rdx, [rel ao_im]
    mov  [rdx + rbx*8], rcx
    dec  r15d
    jnz  .l
    lea  rcx, [rel ao_im]
    mov  rdi, [rcx + rbx*8]
    lea  rcx, [rel ao_re]
    mov  rsi, [rcx + rbx*8]
    call fx_atan2
    lea  rcx, [rel ao_th]
    mov  [rcx + rbx*4], eax
    inc  ebx
    cmp  ebx, 8
    jb   .i
    call ao_mag                          ; Ω^U from M(U)
    cmp  rax, 1 << 10
    jb   .cv
    call fx_log2
    mov  rdi, [rel fx_log2phi]
    call fx_div
    mov  rcx, [rel fx_phi_inv]
    sar  rcx, 1
    sub  rax, rcx                        ; Λ^U
    call fx_frac_angle
    call fx_sin
    add  rax, FX_ONE
    sar  rax, 1
    mov  [rel ao_ou], rax
    mov  ecx, [rel ao_ph]
    lea  rdx, [rel ao_coup]
    mov  rdi, [rdx + rcx*8]
    call fx_mul
    mov  [rel ao_k], rax
.cv:call ao_cvset
    mov  rax, [rel ao_cv]
    mov  [rel ao_cvl], rax
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ao_iter: rsi = this chunk's 512 words. eax = 1 when the phase changed
ao_iter:
    push rbx
    push r12
    mov  r12, rsi
    mov  ebx, [rel ao_ph]
    lea  rcx, [rel ao_th]                ; θ → 2θ
    xor  edx, edx
.d: shl  dword [rcx + rdx*4], 1
    inc  edx
    cmp  edx, 8
    jb   .d
    call ao_trig
    call ao_rk4
    call ao_cvset
    call ao_phase
    mov  eax, [rel ao_ns]
    inc  dword [rel ao_ns]
    test eax, 7
    jnz  .n
    mov  rsi, r12
    call ao_sync
.n: xor  eax, eax
    cmp  ebx, [rel ao_ph]
    setne al
    pop  r12
    pop  rbx
    ret

; ao_say: "field <phase>, R 0.dddd" (R = 1 − CV)
ao_say:
    push rbx
    lea  rsi, [rel ao_m1]
    call sub_puts
    mov  eax, [rel ao_ph]
    lea  rsi, [rel fl_st]
    lea  eax, [rax + rax*4]
    add  eax, eax
    add  rsi, rax
    call sub_puts
    lea  rsi, [rel ao_m2]
    call sub_puts
    mov  rax, FX_ONE
    sub  rax, [rel ao_cv]
    imul rax, rax, 10000
    shr  rax, 30
    cmp  eax, 10000
    jb   .f
    mov  eax, 9999
.f: mov  ebx, eax
    mov  al, '0'
    call sub_putc
    mov  al, '.'
    call sub_putc
    mov  ecx, 1000
.g: mov  eax, ebx
    xor  edx, edx
    div  ecx
    mov  ebx, edx
    add  al, '0'
    push rcx
    call sub_putc
    pop  rax
    xor  edx, edx
    mov  ecx, 10
    div  ecx
    mov  ecx, eax
    test ecx, ecx
    jnz  .g
    pop  rbx
    ret

ao_m1:      db " field ",0
ao_m2:      db ", R ",0
ao_glyph:   dd 0x9E353F7D, 0x3C6A7EFA, 0x9E353F7D, 0x71EB851F
            dd 0x74BC6A7F, 0x0D916873, 0, 0
ao_coup:    dq 5 << 30, 3 << 30, 2 << 30, 1932735283

section .bss
alignb 8
ao_re:      resq 8
ao_im:      resq 8
ao_om0:     resq 8
ao_om:      resq 8
ao_cs:      resq 8
ao_sn:      resq 8
ao_k1:      resq 8
ao_k2:      resq 8
ao_k3:      resq 8
ao_k4:      resq 8
ao_k:       resq 1
ao_ou:      resq 1
ao_cv:      resq 1
ao_cvl:     resq 1
ao_ct:      resq 1
ao_st:      resq 1
ao_nr:      resq 1
ao_ni:      resq 1
ao_th:      resd 8
ao_tt:      resd 8
ao_ph:      resd 1
ao_ns:      resd 1
section .text
