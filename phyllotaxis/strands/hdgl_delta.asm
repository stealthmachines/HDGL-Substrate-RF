; ============================================================================
; hdgl_delta.asm — ZCHG-hole's ΔΩ packet in asm: the substrate keyed mix
; (hdgl_substrate.c + hdgl_phimix.c), the per-session atom keying
; (hdgl_atoms.c: session key, atom_for_symbol) and the predictive residual
; encoder/decoder (hdgl_delta.c). Byte-for-byte the same output as the C
; (tests/delta_ref.c checks it).
;
; Substrate, as ZCHG-hole has it: Ω = (a, b) = a·φ + b wrapping in 2^64,
; SCALE_PHI (a, b) → (a + b, a); the tower s → s² − 2 mod 2^61 − 1 (folded,
; no division); absorb 4-byte words, squeeze 7 bytes a step. Plainly: a keyed
; digital checksum built from the lattice's own operators.
;
; ΔΩ packet (hdgl_delta): flag, k, then
;   EXACT  (0) nothing            RUN (3) lo, len−1, residual[lo..]
;   SPARSE (1) count, (i, r)…     RAW (2) 256 residual bytes
; residual = plain XOR prediction_k, prediction_k = the dictionary block at
; phimix(key, "pred" | symbol | k) mod blocks; best of 16 k.
; ============================================================================

ZS_P61      equ 0x1FFFFFFFFFFFFFFF
ZD_BLOCK    equ 256
ZD_CAND     equ 16
ZA_COUNT    equ 85                       ; hdgl_atom_lib_init: 5 gates × 17 AM atoms

section .text

; ── substrate state at rdi: +0 a, +8 b, +16 s, +24 steps ────────────────────
zs_scale:
    mov  rax, [rdi]
    add  rax, [rdi + 8]
    mov  rdx, [rdi]
    mov  [rdi + 8], rdx
    mov  [rdi], rax
    inc  qword [rdi + 24]
    ret

zs_air:                                  ; s = (s² + P − 2) mod P
    push rcx
    mov  rax, [rdi + 16]
    mul  rax                             ; rdx:rax = s²
    mov  rcx, ZS_P61 - 2
    add  rax, rcx
    adc  rdx, 0
    ; red61: (lo & P) + (x >> 61), twice, then one conditional subtract
    mov  rcx, rax
    shrd rax, rdx, 61                    ; x >> 61 (fits: x < 2^122)
    mov  rdx, ZS_P61
    and  rcx, rdx
    add  rax, rcx
    mov  rcx, rax
    shr  rcx, 61
    and  rax, rdx
    add  rax, rcx
    cmp  rax, rdx
    jb   .ok
    sub  rax, rdx
.ok:
    mov  [rdi + 16], rax
    pop  rcx
    ret

zs_modp:                                 ; rax < 4P → rax mod P
    push rdx
    mov  rdx, ZS_P61
.l:
    cmp  rax, rdx
    jb   .d
    sub  rax, rdx
    jmp  .l
.d:
    pop  rdx
    ret

zs_reset:
    mov  qword [rdi], 1
    mov  qword [rdi + 8], 0
    mov  qword [rdi + 24], 0
    call zs_scale
    call zs_scale
    call zs_scale
    mov  rax, [rdi]
    mov  [rdi + 16], rax                 ; L2 = 3, read off the ring
    mov  qword [rdi], 1
    mov  qword [rdi + 8], 0
    mov  qword [rdi + 24], 0
    ret

; zs_absorb: rdi = state, rsi = bytes, rdx = length
zs_absorb:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13, rdx
    xor  ebx, ebx                        ; o
.w:
    cmp  rbx, r13
    jae  .x
    xor  eax, eax                        ; w
    xor  ecx, ecx
.b:
    cmp  ecx, 4
    jae  .wd
    lea  rdx, [rbx + rcx]
    cmp  rdx, r13
    jae  .wd
    movzx edx, byte [r12 + rdx]
    shl  ecx, 3
    shl  rdx, cl
    shr  ecx, 3
    add  rax, rdx
    inc  ecx
    jmp  .b
.wd:
    inc  rax
    add  [rdi], rax                      ; a += w + 1
    call zs_scale
    mov  rdx, ZS_P61
    mov  rax, [rdi]
    and  rax, rdx
    mov  rcx, [rdi + 8]
    and  rcx, rdx
    add  rax, rcx
    add  rax, [rdi + 16]
    call zs_modp
    mov  [rdi + 16], rax
    call zs_air
    call zs_scale
    add  rbx, 4
    jmp  .w
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret

; zs_squeeze: rdi = state, rsi = out, rdx = length
zs_squeeze:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13, rdx
    xor  ebx, ebx
.o:
    cmp  rbx, r13
    jae  .x
    call zs_scale
    mov  rax, [rdi]
    mov  rdx, ZS_P61
    and  rax, rdx
    add  rax, [rdi + 16]
    call zs_modp
    mov  [rdi + 16], rax
    call zs_air
    mov  rax, [rdi + 16]
    xor  ecx, ecx
.k:
    cmp  ecx, 7
    jae  .n
    lea  rdx, [rbx + rcx]
    cmp  rdx, r13
    jae  .n
    mov  [r12 + rdx], al
    shr  rax, 8
    inc  ecx
    jmp  .k
.n:
    add  rbx, 7
    jmp  .o
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret

zs_len_in:                               ; rdi = state, rax = n → absorb 8 bytes LE
    sub  rsp, 8
    mov  [rsp], rax
    mov  rsi, rsp
    mov  edx, 8
    call zs_absorb
    add  rsp, 8
    ret

; zh_phimix2: key rdi/rsi(len), d1 rdx/rcx, d2 r8/r9, out [zh_out], olen [zh_olen]
zh_phimix2:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov  r12, rdi
    mov  r13, rsi
    mov  r14, rdx
    mov  r15, rcx
    mov  rbx, r8
    mov  rbp, r9
    lea  rdi, [rel zh_st]
    call zs_reset
    mov  rax, r13
    call zs_len_in
    mov  rsi, r12
    mov  rdx, r13
    call zs_absorb
    mov  rsi, r14
    mov  rdx, r15
    call zs_absorb
    mov  rsi, rbx
    mov  rdx, rbp
    call zs_absorb
    lea  rax, [r15 + rbp]
    call zs_len_in
    mov  rsi, [rel zh_out]
    mov  rdx, [rel zh_olen]
    call zs_squeeze
    pop  rbp
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; zh_phimix: key rdi/rsi, data rdx/rcx → [zh_out] (olen [zh_olen])
zh_phimix:
    xor  r8d, r8d
    xor  r9d, r9d
    jmp  zh_phimix2

; zh_session: rdi = secret, rsi = length, rdx = nonce → zh_key (32 bytes)
;   prk = phimix(salt = nonce | rotation 0, secret); key = phimix(prk, info | 1)
zh_session:
    push rbx
    mov  [rel zh_salt], rdx
    mov  qword [rel zh_salt + 8], 0
    mov  rcx, rsi
    mov  rdx, rdi
    lea  rdi, [rel zh_salt]
    mov  esi, 16
    lea  rax, [rel zh_prk]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 32
    call zh_phimix
    ; T(1) = phimix(prk, info | 0x01)
    lea  rdi, [rel zh_buf]
    lea  rsi, [rel zh_info]
    mov  ecx, 19
    rep  movsb
    mov  byte [rdi], 1
    lea  rdi, [rel zh_prk]
    mov  esi, 32
    lea  rdx, [rel zh_buf]
    mov  ecx, 20
    lea  rax, [rel zh_key]
    mov  [rel zh_out], rax
    call zh_phimix
    pop  rbx
    ret

; zh_atom: rax = symbol index → rax = atom index (phimix(key, sym) mod 85)
zh_atom:
    mov  [rel zh_sym], rax
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel zh_sym]
    mov  ecx, 8
    lea  rax, [rel zh_dig]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 32
    call zh_phimix
    mov  rax, [rel zh_dig]
    xor  edx, edx
    mov  ecx, ZA_COUNT
    div  rcx
    mov  rax, rdx
    ret

; zd_pred: rax = symbol, ecx = k → zd_predb (256 bytes from the dictionary)
zd_pred:
    push rbx
    mov  dword [rel zh_msg], 'pred'
    mov  [rel zh_msg + 4], rax
    mov  [rel zh_msg + 12], cl
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel zh_msg]
    mov  ecx, 13
    lea  rax, [rel zh_dig]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 32
    call zh_phimix
    mov  rax, [rel zh_dig]
    mov  rcx, [rel zd_dict_len]
    shr  rcx, 8                          ; blocks
    xor  ebx, ebx
    test rcx, rcx
    jz   .c
    xor  edx, edx
    div  rcx
    mov  rbx, rdx
    shl  rbx, 8
.c:
    mov  rsi, [rel zd_dict]
    add  rsi, rbx
    lea  rdi, [rel zd_predb]
    mov  ecx, ZD_BLOCK
    rep  movsb
    pop  rbx
    ret

; zd_encode: rax = symbol, rsi = plain (256) → zd_pkt, eax = length
zd_encode:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  [rel zd_sym], rax
    mov  [rel zd_plain], rsi
    mov  qword [rel zd_bcost], -1
    xor  r12d, r12d                      ; k
.k:
    mov  rax, [rel zd_sym]
    mov  ecx, r12d
    call zd_pred
    ; residual, cost
    mov  rsi, [rel zd_plain]
    xor  ecx, ecx
    xor  r13d, r13d                      ; non_zero
    mov  r14d, ZD_BLOCK                  ; lo
    xor  r15d, r15d                      ; hi
    lea  rdi, [rel zd_res]
    lea  rdx, [rel zd_predb]
.r:
    mov  al, [rsi + rcx]
    xor  al, [rdx + rcx]
    mov  [rdi + rcx], al
    test al, al
    jz   .rz
    inc  r13d
    cmp  ecx, r14d
    jae  .rl
    mov  r14d, ecx
.rl:
    mov  r15d, ecx
.rz:
    inc  ecx
    cmp  ecx, ZD_BLOCK
    jb   .r
    ; cost and flag (EXACT 2; RAW 258; RUN 4+len; SPARSE 3+2n if n ≤ 255)
    test r13d, r13d
    jnz  .ne
    mov  ebx, 2
    xor  r8d, r8d                        ; EXACT
    jmp  .cmp
.ne:
    mov  ebx, 2 + ZD_BLOCK
    mov  r8d, 2                          ; RAW
    mov  eax, r15d
    sub  eax, r14d
    inc  eax                             ; run_len
    lea  ecx, [rax + 4]
    cmp  ecx, ebx
    jae  .ns
    mov  ebx, ecx
    mov  r8d, 3                          ; RUN
.ns:
    cmp  r13d, 255
    ja   .cmp
    lea  ecx, [r13*2 + 3]
    cmp  ecx, ebx
    jae  .cmp
    mov  ebx, ecx
    mov  r8d, 1                          ; SPARSE
.cmp:
    cmp  rbx, [rel zd_bcost]
    jae  .nk
    mov  [rel zd_bcost], rbx
    mov  [rel zd_bflag], r8d
    mov  [rel zd_bk], r12d
    mov  [rel zd_bnz], r13d
    mov  [rel zd_blo], r14d
    mov  eax, r15d
    sub  eax, r14d
    inc  eax
    mov  [rel zd_blen], eax
    lea  rsi, [rel zd_res]
    lea  rdi, [rel zd_bres]
    mov  ecx, ZD_BLOCK
    rep  movsb
    cmp  ebx, 2
    jbe  .out
.nk:
    inc  r12d
    cmp  r12d, ZD_CAND
    jb   .k
.out:
    lea  rdi, [rel zd_pkt]
    mov  eax, [rel zd_bflag]
    mov  [rdi], al
    mov  eax, [rel zd_bk]
    mov  [rdi + 1], al
    lea  rsi, [rel zd_bres]
    mov  eax, [rel zd_bflag]
    cmp  eax, 0
    je   .oe
    cmp  eax, 3
    je   .orun
    cmp  eax, 1
    je   .osp
    ; RAW
    add  rdi, 2
    mov  ecx, ZD_BLOCK
    rep  movsb
    mov  eax, 2 + ZD_BLOCK
    jmp  .x
.oe:
    mov  eax, 2
    jmp  .x
.orun:
    mov  eax, [rel zd_blo]
    mov  [rdi + 2], al
    mov  ecx, [rel zd_blen]
    lea  eax, [rcx - 1]
    mov  [rdi + 3], al
    mov  eax, [rel zd_blo]
    add  rsi, rax
    add  rdi, 4
    push rcx
    rep  movsb
    pop  rax
    add  eax, 4
    jmp  .x
.osp:
    mov  eax, [rel zd_bnz]
    mov  [rdi + 2], al
    mov  edx, 3
    xor  ecx, ecx
.sp:
    mov  al, [rsi + rcx]
    test al, al
    jz   .spn
    mov  [rdi + rdx], cl
    mov  [rdi + rdx + 1], al
    add  edx, 2
.spn:
    inc  ecx
    cmp  ecx, ZD_BLOCK
    jb   .sp
    mov  eax, edx
.x:
    mov  [rel zd_pktlen], eax
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; zd_decode: rax = symbol, rsi = packet, edx = length → zd_out (256), eax = 0 ok / −1
zd_decode:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13d, edx
    cmp  r13d, 2
    jb   .bad
    movzx ecx, byte [r12 + 1]
    call zd_pred
    lea  rsi, [rel zd_predb]
    lea  rdi, [rel zd_out]
    mov  ecx, ZD_BLOCK
    rep  movsb
    lea  rdi, [rel zd_out]
    movzx eax, byte [r12]
    cmp  eax, 0
    je   .ok
    cmp  eax, 3
    je   .run
    cmp  eax, 1
    je   .sp
    cmp  eax, 2
    jne  .bad
    cmp  r13d, 2 + ZD_BLOCK
    jne  .bad
    xor  ecx, ecx
.raw:
    mov  al, [r12 + rcx + 2]
    xor  [rdi + rcx], al
    inc  ecx
    cmp  ecx, ZD_BLOCK
    jb   .raw
    jmp  .ok
.run:
    cmp  r13d, 4
    jb   .bad
    movzx ebx, byte [r12 + 2]            ; start
    movzx ecx, byte [r12 + 3]
    inc  ecx                             ; len
    lea  eax, [rbx + rcx]
    cmp  eax, ZD_BLOCK
    ja   .bad
    lea  eax, [rcx + 4]
    cmp  eax, r13d
    jne  .bad
    xor  edx, edx
.rl:
    mov  al, [r12 + rdx + 4]
    lea  r8d, [rbx + rdx]
    xor  [rdi + r8], al
    inc  edx
    cmp  edx, ecx
    jb   .rl
    jmp  .ok
.sp:
    cmp  r13d, 3
    jb   .bad
    movzx ecx, byte [r12 + 2]
    lea  eax, [rcx*2 + 3]
    cmp  eax, r13d
    jne  .bad
    xor  edx, edx
.sl:
    cmp  edx, ecx
    jae  .ok
    movzx r8d, byte [r12 + rdx*2 + 3]
    mov  al, [r12 + rdx*2 + 4]
    xor  [rdi + r8], al
    inc  edx
    jmp  .sl
.ok:
    xor  eax, eax
    jmp  .x
.bad:
    mov  eax, -1
.x:
    pop  r13
    pop  r12
    pop  rbx
    ret

section .rodata
zh_info:    db "hdgl-atom-select v1"

section .bss
alignb 8
zh_st:      resq 4
zh_out:     resq 1
zh_olen:    resq 1
zh_salt:    resq 2
zh_sym:     resq 1
zd_sym:     resq 1
zd_plain:   resq 1
zd_bcost:   resq 1
zd_dict:    resq 1
zd_dict_len: resq 1
zh_prk:     resb 32
zh_key:     resb 32
zh_dig:     resb 32
zh_buf:     resb 64
zh_msg:     resb 16
zd_bflag:   resd 1
zd_bk:      resd 1
zd_bnz:     resd 1
zd_blo:     resd 1
zd_blen:    resd 1
zd_pktlen:  resd 1
HIRES zd_predb, ZD_BLOCK                 ; (high bss: low memory is full)
HIRES zd_res, ZD_BLOCK
HIRES zd_bres, ZD_BLOCK
HIRES zd_out, ZD_BLOCK
HIRES zd_pkt, ZD_BLOCK + 8
section .text
