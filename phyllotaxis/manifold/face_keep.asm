; face_keep.asm: the face saves (face_snap.asm) and checkpoints (face_ckpt.asm)
; live in a module (strands/keep.asm, LBA KP_LBA, read to kp_mem on first use),
; as wormhole and lend do: the payload holds only their variables and these
; doors. ck_tick, run in every face loop, reads nothing unless a stepped face runs.
%include "keep_where.inc"
HIRES ck_gen, 8                          ; the last whole checkpoint's generation
HIRES ck_next, 8                         ; TSC of the next one
HIRES ck_hok, 2                          ; the area's folds are known (A, B)
HIRES ck_off, 1                          ; keep off
HIRES ck_bad, 1
HIRES ck_bs, 4                           ; a run of pages to write: first, count
HIRES ck_bn, 4
HIRES ck_base, 4                         ; the area's first LBA
HIRES ck_ht, 8                           ; its folds
HIRES ck_bh, 512                         ; the run's folds
HIRES ck_wrote, 4                        ; pages written last time (read by the hatch)
HIRES ck_kq, 4                           ; the typed line at boot: where in it
HIRES ck_kold, 8                         ;   and the key source before it
HIRES ck_lim, 8                          ; keep steps N: the face stops at step N (a work piece's end)
HIRES ck_done, 8                         ; a piece done (keep steps N): its last generation
HIRES kp_mem, KP_SECTORS * 512           ; the module, here once read
HIRES kp_in, 1                           ; 1 read, 2 not on this stick

section .text
kp_ld:                                   ; CF = 0: the module is in (every register kept)
    cmp  byte [rel kp_in], 1
    je   .ok
    ja   .no
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    mov  edi, kp_mem
    mov  ecx, KP_SECTORS * 512 / 8
    xor  eax, eax
    rep  stosq
    mov  eax, KP_LBA
    mov  ecx, KP_SECTORS
    mov  edi, kp_mem
    call disk_read
    mov  byte [rel kp_in], 2
    test eax, eax
    jnz  .r
    mov  rax, 'HDGLKEEP'
    cmp  [kp_mem], rax
    jne  .r
    mov  byte [rel kp_in], 1
.r: pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    cmp  byte [rel kp_in], 1
    je   .ok
.no:stc
    ret
.ok:clc
    ret
sn_save:
    call kp_ld
    jc   kp_no
    jmp  [kp_mem + 8]
sn_restore:
    call kp_ld
    jc   kp_no
    jmp  [kp_mem + 16]
ck_boot:
    call kp_ld
    jc   .x
    jmp  [kp_mem + 24]
.x: ret
ck_tick:
    cmp  dword [rel fs_body + FB_BACK], FB_GX
    jne  .x
    call kp_ld
    jc   .x
    jmp  [kp_mem + 32]
.x: ret
ck_cmd:
    call kp_ld
    jc   kp_no
    jmp  [kp_mem + 40]
kp_no:
    lea  rsi, [rel kp_m_no]
    jmp  sub_puts
kp_m_no: db "the face saves are not on this stick (keep module)",10,0
