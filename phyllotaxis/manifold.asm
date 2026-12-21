; phyllotaxis/manifold.asm — module 4: the face surface.
; Faces are moirés of the lattice: the face operator, C64 and Alpine
; dialects, the one face_step contract, and (bare metal) the VT-x backend
; with TempleOS V5.03 (its firmware, its PC nodes, its C: on HDGL-SQL) and
; the world of places and private faces.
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
%endif
%endif
