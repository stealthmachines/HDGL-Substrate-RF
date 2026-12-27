; phyllotaxis/core.asm — the constants grow from (1, 0); none is typed in.
;
; Josef's consolidation (playbook PHYLLOTAXIS.md), bottom-up step 1:
;   F0..F93 by addition only (one step per term, from F0 = 0, F1 = 1)
;   K_64   = floor((F92 << 64) / F93) | 1        the 2^64/phi multiplier
;   dtheta = floor((F22 << 16) / F24)            25032, the basin's turn
;   r_base = F7 - 2 = 11; radii 11, 22, F9 - 2 = 32; squares 121/484/1024
;   F19    = 4181; floor(100·F76 / F75) = 161 (the ring's exit code)
; No mul, no div, no FPU/SSE: ph_mul is shift-add, ph_div is restoring
; shift-subtract. Every place that used the literal 2^64/phi now reads
; [ph_k64], so the code runs on what emerged.
;
; Sigma_Omega (ph_identity): the whole immutable volume as one string.
;   phimix_128(K_64 as 8 bytes LE, LBA 0..2047 || LBA 81920..115807)
; Boot area (MBR, stage2, payload, inner OS) and the pinned TempleOS volume;
; the SQL store (2048..81919) and sandboxes (115808+) are left out, so they
; change without changing the identity. Printed at boot and by `identity`
; as ZRPHYLLO:<hex> and hdgl://omega/<hex>; tests/isofp.asm IMG ISO gives
; the same string from the build.

PH_ISO_LBA  equ 81920
PH_ISO_SEC  equ 33888                    ; LBA 81920..115807
PH_IMG_SEC  equ 2048                     ; LBA 0..2047
PH_CHUNK    equ 512                      ; sectors per read (256 KB, as the face reads the ISO)
%ifndef PH_BUF
PH_BUF      equ 0x0D00000                ; the rf capture area: idle at boot and at the prompt
%endif

section .text

; ph_mul: rax · rcx → rax (low 64 bits), shift-add
ph_mul:
    push rcx
    push rdx
    xor  edx, edx
.l: test rcx, rcx
    jz   .x
    test cl, 1
    jz   .s
    add  rdx, rax
.s: shl  rax, 1
    shr  rcx, 1
    jmp  .l
.x: mov  rax, rdx
    pop  rdx
    pop  rcx
    ret

; ph_div: rdx:rax / rcx → rax quotient, rdx remainder (needs rdx < rcx),
; restoring shift-subtract, one quotient bit per step
ph_div:
    push r8
    mov  r8d, 64
.l: shl  rax, 1
    rcl  rdx, 1
    jc   .sub                            ; bit 64 out: certainly ≥ rcx
    cmp  rdx, rcx
    jb   .n
.sub:
    sub  rdx, rcx
    or   rax, 1
.n: dec  r8d
    jnz  .l
    pop  r8
    ret

; ph_emerge: grow the table and the constants. eax = 1 if they came out as
; the playbook states them (the self-check), else 0. Safe to call again.
ph_emerge:
    push rbx
    push rcx
    push rdx
    push rdi
    lea  rdi, [rel ph_fib]
    mov  qword [rdi], 0
    mov  qword [rdi + 8], 1
    mov  ecx, 2
.f: mov  rax, [rdi + rcx*8 - 8]
    add  rax, [rdi + rcx*8 - 16]
    mov  [rdi + rcx*8], rax
    inc  ecx
    cmp  ecx, 94
    jb   .f
    ; K_64
    mov  rdx, [rdi + 92*8]
    xor  eax, eax
    mov  rcx, [rdi + 93*8]
    call ph_div
    or   rax, 1
    mov  [rel ph_k64], rax
    ; dtheta
    xor  edx, edx
    mov  rax, [rdi + 22*8]
    shl  rax, 16
    mov  rcx, [rdi + 24*8]
    call ph_div
    mov  [rel ph_dtheta], rax
    ; 161
    mov  rax, [rdi + 76*8]
    mov  ecx, 100
    call ph_mul
    xor  edx, edx
    mov  rcx, [rdi + 75*8]
    call ph_div
    mov  [rel ph_161], rax
    ; radii
    mov  rax, [rdi + 7*8]
    sub  rax, 2
    mov  [rel ph_rbase], rax
    mov  rcx, rax
    call ph_mul
    mov  [rel ph_r2], rax
    mov  rax, [rel ph_rbase]
    add  rax, rax
    mov  rcx, rax
    call ph_mul
    mov  [rel ph_r2 + 8], rax
    mov  rax, [rdi + 9*8]
    sub  rax, 2
    mov  rcx, rax
    call ph_mul
    mov  [rel ph_r2 + 16], rax
    ; self-check against the playbook's values
    xor  ebx, ebx
    mov  rax, 0x9E3779B97F4A7C15
    cmp  [rel ph_k64], rax
    jne  .no
    cmp  qword [rel ph_dtheta], 25032
    jne  .no
    cmp  qword [rel ph_161], 161
    jne  .no
    cmp  qword [rdi + 19*8], 4181
    jne  .no
    cmp  qword [rel ph_r2], 121
    jne  .no
    cmp  qword [rel ph_r2 + 8], 484
    jne  .no
    cmp  qword [rel ph_r2 + 16], 1024
    jne  .no
    mov  ebx, 1
.no:
    mov  [rel ph_ok], bl
    mov  eax, ebx
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ph_hex16: rsi = 16 bytes → rdi (32 chars, upper if dl=0 else lower)
ph_hex16:
    push rcx
    push rbx
    lea  rbx, [rel ph_hexu]
    test dl, dl
    jz   .u
    lea  rbx, [rel ph_hexl]
.u: mov  ecx, 16
.h: movzx eax, byte [rsi]
    shr  eax, 4
    mov  al, [rbx + rax]
    stosb
    movzx eax, byte [rsi]
    and  eax, 15
    mov  al, [rbx + rax]
    stosb
    inc  rsi
    loop .h
    mov  byte [rdi], 0
    pop  rbx
    pop  rcx
    ret

%ifndef PH_HOSTED
; ph_say: print the identity lines from ph_sigma (ph_have: 2 = with the ISO,
; 1 = boot area only, 0 = not computed)
ph_say:
    push rsi
    push rdi
    push rdx
    cmp  byte [rel ph_have], 0
    je   .x
    lea  rsi, [rel ph_m_z]
    call sub_puts
    lea  rsi, [rel ph_sigma]
    lea  rdi, [rel ph_line]
    xor  edx, edx
    call ph_hex16
    lea  rsi, [rel ph_line]
    call sub_puts
    lea  rsi, [rel ph_m_u]
    call sub_puts
    lea  rsi, [rel ph_sigma]
    lea  rdi, [rel ph_line]
    mov  dl, 1
    call ph_hex16
    lea  rsi, [rel ph_line]
    call sub_puts
    lea  rsi, [rel ph_m_iso]
    cmp  byte [rel ph_have], 2
    je   .p
    lea  rsi, [rel ph_m_noiso]
.p: call sub_puts
.x: pop  rdx
    pop  rdi
    pop  rsi
    ret

%endif

%ifdef HDGL_METAL
%ifndef NO_OVERLORD
; ph_identity: read the two spans from the boot disk and fold them.
; eax = 1 done (ph_have set), 0 if the boot area could not be read.
ph_identity:
    push rbx
    push r12
    push r13
    push rdi
    push rsi
    push rcx
    push rdx
    mov  byte [rel ph_have], 0
    lea  rdi, [rel zh_st]
    call zs_reset
    mov  eax, 8
    call zs_len_in
    lea  rsi, [rel ph_k64]
    mov  edx, 8
    call zs_absorb
    ; span 1: LBA 0..2047
    xor  ebx, ebx
    mov  r12d, PH_IMG_SEC
    call .span
    test eax, eax
    jnz  .fail
    mov  r13d, PH_IMG_SEC
    ; span 2: the TempleOS volume, if the disk has it (PVD at its sector 64)
    mov  eax, PH_ISO_LBA + 64
    mov  ecx, 1
    mov  edi, PH_BUF
    call disk_read
    test eax, eax
    jnz  .end
    cmp  dword [PH_BUF + 1], 'CD00'
    jne  .end
    mov  ebx, PH_ISO_LBA
    mov  r12d, PH_ISO_SEC
    call .span
    test eax, eax
    jnz  .fail
    add  r13d, PH_ISO_SEC
    mov  byte [rel ph_have], 1           ; +1 below = 2
.end:
    inc  byte [rel ph_have]
    lea  rdi, [rel zh_st]
    mov  eax, r13d
    shl  rax, 9
    call zs_len_in
    lea  rsi, [rel ph_sigma]
    mov  edx, 16
    call zs_squeeze
    mov  eax, 1
    jmp  .x
.fail:
    mov  byte [rel ph_have], 0
    xor  eax, eax
.x: pop  rdx
    pop  rcx
    pop  rsi
    pop  rdi
    pop  r13
    pop  r12
    pop  rbx
    ret
; .span: ebx = first LBA, r12d = sectors → absorbed; eax = 0 ok
.span:
    push r12
.sl:test r12d, r12d
    jz   .sok
    mov  ecx, PH_CHUNK
    cmp  r12d, ecx
    jae  .sc
    mov  ecx, r12d
.sc:push rcx
    mov  eax, ebx
    mov  edi, PH_BUF
    call disk_read
    pop  rcx
    test eax, eax
    jnz  .sbad
    test ebx, ebx                        ; sector 0: its partition table read as
    jnz  .ab                             ;   the image's own, so a stick with a
    push rcx                             ;   normal drive is the same rfOS
    lea  rsi, [rel ph_tbl]
    mov  edi, PH_BUF + 446
    mov  ecx, 64
    rep  movsb
    pop  rcx
.ab:push rcx
    lea  rdi, [rel zh_st]
    mov  esi, PH_BUF
    mov  edx, ecx
    shl  edx, 9
    call zs_absorb
    pop  rcx
    add  ebx, ecx
    sub  r12d, ecx
    jmp  .sl
.sok:
    xor  eax, eax
    pop  r12
    ret
.sbad:
    mov  eax, 1
    pop  r12
    ret

; `identity`: recompute (the disk may have been written) and print
ph_cmd:
    call ph_identity
    test eax, eax
    jnz  .p
    lea  rsi, [rel ph_m_fail]
    call sub_puts
    ret
.p: call ph_say
    ret
%endif
%endif

section .rodata
ph_hexu:    db "0123456789ABCDEF"
ph_tbl:     db 0x80, 0x00, 0x02, 0x00, 0xDA, 0xFE, 0xFF, 0xFF   ; boot/mbr.asm's table
            dd 1, 81919
            times 48 db 0
ph_hexl:    db "0123456789abcdef"
ph_m_z:     db "  identity  ZRPHYLLO:",0
ph_m_u:     db 10,"            hdgl://omega/",0
ph_m_iso:   db 10,"            (boot area LBA 0..2047 + TempleOS volume LBA 81920..115807, key K_64)",10,0
ph_m_noiso: db 10,"            (boot area LBA 0..2047 only: no TempleOS volume on this disk)",10,0
ph_m_fail:  db "  identity: the boot disk could not be read",10,0

section .bss
alignb 8
ph_fib:     resq 94
ph_k64:     resq 1
ph_dtheta:  resq 1
ph_161:     resq 1
ph_rbase:   resq 1
ph_r2:      resq 3
ph_sigma:   resb 16
ph_line:    resb 40
ph_ok:      resb 1
ph_have:    resb 1
section .text
