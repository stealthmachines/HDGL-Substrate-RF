; phyllotaxis/manifold.asm — module 4: the face surface.
; Faces are moirés of the lattice: the face operator, C64 and Alpine
; dialects, the one face_step contract, and (bare metal) the VT-x backend
; with TempleOS V5.03 (its firmware, its PC nodes, its C: on HDGL-SQL) and
; the world of places and private faces.
; mf_snap0..mf_snap1: everything the faces keep in this OS's memory, as one
; block (the rebootable Temple saves and restores exactly this)
section .bss
alignb 16
mf_snap0:
%ifdef HDGL_METAL
%assign MF_HI0 HI_NEXT                   ; the faces' part of high bss starts here
%endif
section .text
%include "face_operator.asm"
%include "faces.asm"
%include "face_shell.asm"
%include "face_step.asm"
%ifdef HDGL_METAL
section .text
%include "vmx_probe.asm"
%include "vmx_face.asm"
%ifndef NO_OVERLORD
%include "face_firmware.asm"
%include "face_gateless.asm"
%include "face_holyc.asm"
%endif
%endif
section .bss
alignb 16
mf_snap1:
%ifdef HDGL_METAL
MF_HIB      equ MF_HI0                   ; the faces' high bss (their state that low
MF_HIL      equ HI_NEXT - MF_HI0         ;   memory had no room for): saved with them
%endif
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
section .text
%include "face_snap.asm"
%include "face_ckpt.asm"
%include "face_pages.asm"
%define FP_PAGES
%include "game_nik.asm"                ; games: Ninja Nik
%endif
%endif
%ifndef FP_PAGES
section .text
fp_home:                                 ; (no face pictures in this build)
    mov  qword [rel sub_prompt], 0
    ret
%endif
