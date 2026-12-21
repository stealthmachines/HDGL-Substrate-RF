; phyllotaxis/core.asm — module 1 of the manifold: the Z[φ] core.
; Ω = (a, b); the ring (step T / S), Slot4096 precision, the FIRE ladder,
; and the constants grown from (1, 0) at boot (emerge.asm: K_64, Δθ, radii,
; 161). Included once by omega.asm; nothing here touches hardware.

; the ring (its own _start and exit become sub_ring_init / sub_sys)
%define _start sub_ring_init
%define syscall call sub_sys
%include "hdgl.asm"
%undef _start
%undef syscall

; the FIRE ladder (a, b, N)
%define _start sub_flash_ladder
%define syscall call sub_sys
%define puts  flash_puts
%define putn  flash_putn
%define buf   flash_buf
%include "ladder_min.asm"
%undef _start
%undef syscall
%undef puts
%undef putn
%undef buf

; Slot4096: local labels under the host label f4096
section .text
%define F4096_INTEGER_ONLY
f4096:
%include "hdgl_float4096_arith.asm"

; the constants, grown; Sigma_Omega
section .text
%include "emerge.asm"
