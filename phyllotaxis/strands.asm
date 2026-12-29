; phyllotaxis/strands.asm — module 3 of the manifold: the strands.
; Every link the lattice talks over: ΔΩ frames and the sealed say/hear,
; the audio carriers (tones, waterfall, static) on the soundcard DMA ring,
; the zchg:// hdgl:// tunnel, the Overlord hatch (Ethernet 0x88B5), and the
; block store (HDGL-SQL at LBA 2048, every disk one storage transform).
section .text
%include "hdgl_delta.asm"
%include "rf_ladder_modem.asm"
%include "rf_static.asm"
%include "rf_wf.asm"
%include "rf_shell.asm"
%include "say.asm"
%include "tunnel.asm"
%ifdef HDGL_METAL
section .text
%include "hdgl_audio_dma.asm"
%include "audio_shell.asm"
%ifndef NO_OVERLORD
%include "overlord.asm"
%include "bios_store.asm"
%include "storage.asm"
%include "blocks.asm"
%include "senses.asm"
%include "drop.asm"
%include "picture.asm"
%endif
%endif
%include "carry_door.asm"
