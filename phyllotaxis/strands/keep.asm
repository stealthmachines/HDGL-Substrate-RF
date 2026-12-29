; ════════════════════════════════════════════════════════════════════════════
; keep.asm — the face saves (moire templeos save / restore, fold26) and the
; face checkpoints (a checkpoint a minute, back by itself at boot, keep steps N)
; as a module, read to kp_mem on first use (manifold/face_keep.asm), as
; wormhole and lend are. The code is manifold/face_snap.asm and face_ckpt.asm
; as they are; their variables stay in the payload's high bss.
; ════════════════════════════════════════════════════════════════════════════
[bits 64]
%define HDGL_METAL
%include "keep_where.inc"
%include "payload_syms.inc"
    org kp_mem
%macro OVTICK 0
    call ov_tick
%endmacro
    db 'HDGLKEEP'
    dq sn_save, sn_restore, ck_boot, ck_tick, ck_cmd
%include "face_snap.asm"
%include "face_ckpt.asm"
