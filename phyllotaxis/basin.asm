; phyllotaxis/basin.asm — module 2 of the manifold: the basin.
; The 128-slot phi lattice, the fixed-point field, the 64³ phi_pool basin,
; and (bare metal) all hardware as lattice motion: the one gate (every port,
; MMIO, CPUID, RDTSC folds into Ω), the cores as more steps of Ω, and the
; USB controller. Faces and the world never see any of it.
section .text
%include "phi_lattice.asm"
section .text
%include "field.asm"
section .text
%include "phi_pool_kuramoto.asm"
%ifdef HDGL_METAL
section .text
%include "hw_gate.asm"
%include "cores.asm"
%include "usb_xhci.asm"
%include "usb_ehci.asm"                ; the older controllers, the same layer
%include "usb_uhci.asm"                ; their companions: keyboards and mice
%include "usb_cdc.asm"                 ; a network device by its class (CDC Ethernet)
%include "zen_rest.asm"                ; every wait runs the vantage of zero, folded into Omega
%endif
