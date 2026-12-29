; ============================================================================
; audio_shell.asm — Gate 3 shell commands (bare metal only):
;   audio                    find the cards, bring the codec up, print what is there
;   rf cal [44] [ac97]       f0 calibration ladder (S0..S6) out of the soundcard,
;                            PTT keyed on the console UART while it plays
; ============================================================================
section .text

; as_card: pick and initialise a card. eax = 1 ok. ebx bit0 = prefer AC'97
as_card:
    and  dword [rel au_hda_n], 0
    call au_probe
    test ebx, 1
    jnz  .try97
.hda:
    cmp  dword [rel au_hda_bdf], -1
    je   .try97
    mov  dword [rel au_card], 1
    mov  dword [rel au_hda_step], 0
    call hda_init
    test eax, eax
    jnz  .ok
    mov  eax, [rel au_hda_bdf]           ; the next HDA, from the function after this
    add  eax, 0x100                      ;   one (a laptop's speakers sit on the
    mov  [rel au_hda_n], eax             ;   chipset's, after the display's)
    call au_probe
    cmp  dword [rel au_hda_bdf], -1
    jne  .hda
    call as_hda_why
.try97:
    cmp  dword [rel au_ac97_bdf], -1
    je   .none
    mov  dword [rel au_card], 2
    call ac97_init
    test eax, eax
    jnz  .ok
.none:
    cmp  dword [rel au_hda_step], 0
    jne  .nopci                          ; an HDA is there and said why above
    lea  rsi, [rel as_m_none]
    call sub_puts
    call as_pci_list                     ; show what the machine does have
.nopci:
    xor  eax, eax
    ret

.ok:
    mov  eax, 1
    ret

; as_hda_why: the HDA controller is there but did not start; say where
as_hda_why:
    push rbx
    lea  rsi, [rel as_m_hda]
    call sub_puts
    mov  eax, [rel au_hda_id]
    and  eax, 0xFFFF
    call as_hex4
    mov  al, ':'
    call sub_putc
    mov  eax, [rel au_hda_id]
    shr  eax, 16
    call as_hex4
    lea  rsi, [rel as_m_at]
    call sub_puts
    mov  eax, [rel au_hda_bdf]
    call as_bdf
    lea  rsi, [rel as_m_bar]
    call sub_puts
    mov  rax, [rel au_bar]
    call sub_puthex32
    lea  rsi, [rel as_m_why0]
    call sub_puts
    mov  eax, [rel au_hda_step]
    lea  rsi, [rel as_m_why1]
    cmp  eax, 1
    je   .p
    lea  rsi, [rel as_m_why2]
    cmp  eax, 2
    je   .p
    lea  rsi, [rel as_m_why3]
    cmp  eax, 3
    je   .p
    lea  rsi, [rel as_m_why4]
.p: call sub_puts
    lea  rsi, [rel as_m_why5]
    call sub_puts
    mov  rbx, [rel au_bar]
    mov  eax, [rbx + HDA_GCTL]
    call sub_puthex32
    lea  rsi, [rel as_m_why6]
    call sub_puts
    mov  eax, [rel au_statests]
    call as_hex4
    lea  rsi, [rel as_m_why7]
    call sub_puts
    mov  eax, [rel au_codec_vid]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    pop  rbx
    ret

as_bdf:                                  ; eax = bdf → "bb:dd.f"
    push rbx
    mov  ebx, eax
    shr  eax, 16
    and  eax, 0xFF
    call sub_putdec
    mov  al, ':'
    call sub_putc
    mov  eax, ebx
    shr  eax, 11
    and  eax, 31
    call sub_putdec
    mov  al, '.'
    call sub_putc
    mov  eax, ebx
    shr  eax, 8
    and  eax, 7
    call sub_putdec
    pop  rbx
    ret

as_show:
    cmp  dword [rel au_card], 2
    je   .s97
    lea  rsi, [rel as_m_hda]
    call sub_puts
    mov  eax, [rel au_hda_id]
    call sub_puthex32
    lea  rsi, [rel as_m_at]
    call sub_puts
    mov  eax, [rel au_hda_bdf]
    call as_bdf
    lea  rsi, [rel as_m_bar]
    call sub_puts
    mov  rax, [rel au_bar]
    call fs_hex64
    lea  rsi, [rel as_m_b32]
    cmp  byte [rel au_bar64], 0
    je   .b
    lea  rsi, [rel as_m_b64]
.b:
    call sub_puts
    lea  rsi, [rel as_m_gcap]
    call sub_puts
    mov  eax, [rel au_gcap]
    call sub_puthex32
    lea  rsi, [rel as_m_sd]
    call sub_puts
    mov  eax, [rel au_sd]
    call sub_puthex32
    lea  rsi, [rel as_m_codec]
    call sub_puts
    mov  eax, [rel au_cad]
    call sub_putdec
    lea  rsi, [rel as_m_vid]
    call sub_puts
    mov  eax, [rel au_codec_vid]
    call sub_puthex32
    lea  rsi, [rel as_m_afg]
    call sub_puts
    mov  eax, [rel au_afg]
    call sub_putdec
    lea  rsi, [rel as_m_dac]
    call sub_puts
    mov  eax, [rel au_dac]
    call sub_putdec
    lea  rsi, [rel as_m_opin]
    call sub_puts
    mov  eax, [rel au_opin]
    call sub_putdec
    lea  rsi, [rel as_m_adc]
    call sub_puts
    mov  eax, [rel au_adc]
    call sub_putdec
    lea  rsi, [rel as_m_ipin]
    call sub_puts
    mov  eax, [rel au_ipin]
    call sub_putdec
    mov  al, 10
    call sub_putc
    ret
.s97:
    lea  rsi, [rel as_m_97]
    call sub_puts
    mov  eax, [rel au_ac97_id]
    call sub_puthex32
    lea  rsi, [rel as_m_at]
    call sub_puts
    mov  eax, [rel au_ac97_bdf]
    call as_bdf
    lea  rsi, [rel as_m_nam]
    call sub_puts
    mov  eax, [rel au_nam]
    call sub_puthex32
    lea  rsi, [rel as_m_nabm]
    call sub_puts
    mov  eax, [rel au_nabm]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    ret

as_audio_cmd:
    push rbx
    cmp  dword [rsi + 6], 'pci'          ; "audio pci": list only
    jne  .c
    call as_pci_list
    jmp  .x
.c:
    xor  ebx, ebx
    call as_card
    test eax, eax
    jz   .x
    call as_show
.x:
    pop  rbx
    ret

; as_pci_list: every PCI function on buses 0..255 (bus:dev.fn vendor:device
; class), then whether the Intel chipset has its HD Audio function switched
; off (Function Disable register, RCBA + 0x3418 bit 4: set by the BIOS when
; "Onboard HD Audio" is disabled).
as_pci_list:
    push rbx
    push r12
    lea  rsi, [rel as_m_pci]
    call sub_puts
    xor  ebx, ebx
.l:
    mov  eax, ebx
    xor  ecx, ecx
    call pci_rd32
    cmp  ax, 0xFFFF
    je   .n
    mov  r12d, eax
    mov  al, ' '
    call sub_putc
    call sub_putc
    mov  eax, ebx
    call as_bdf
    mov  al, ' '
    call sub_putc
    mov  eax, r12d                       ; vendor
    and  eax, 0xFFFF
    call as_hex4
    mov  al, ':'
    call sub_putc
    mov  eax, r12d
    shr  eax, 16
    call as_hex4
    lea  rsi, [rel as_m_cls]
    call sub_puts
    mov  eax, ebx
    mov  ecx, 8
    call pci_rd32
    shr  eax, 8                          ; class.subclass.progif
    call as_hex6
    mov  al, 10
    call sub_putc
.n:
    add  ebx, 0x100
    cmp  ebx, 256 << 16
    jb   .l
    ; Intel chipset: LPC bridge 00:1F.0, RCBA at config 0xF0
    mov  eax, 0xF800
    xor  ecx, ecx
    call pci_rd32
    cmp  ax, 0x8086
    jne  .x
    mov  eax, 0xF800
    mov  ecx, 0xF0
    call pci_rd32
    test eax, 1
    jz   .x
    and  eax, 0xFFFFC000
    mov  r12d, eax
    mov  rax, r12
    call au_map_mmio
    mov  eax, [r12 + 0x3418]
    mov  ebx, eax
    lea  rsi, [rel as_m_fd]
    call sub_puts
    mov  eax, ebx
    call sub_puthex32
    lea  rsi, [rel as_m_fd_on]
    test ebx, 0x10
    jz   .p
    lea  rsi, [rel as_m_fd_off]
.p:
    call sub_puts
.x:
    pop  r12
    pop  rbx
    ret

as_hex4:                                 ; eax low 16 bits
    push rcx
    mov  ecx, 4
    shl  eax, 16
    jmp  as_hexn
as_hex6:                                 ; eax low 24 bits
    push rcx
    mov  ecx, 6
    shl  eax, 8
as_hexn:
    push rdx
    mov  edx, eax
.d:
    rol  edx, 4
    mov  al, dl
    and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .o
    add  al, 7
.o:
    call sub_putc
    dec  ecx
    jnz  .d
    pop  rdx
    pop  rcx
    ret

; rf cal [44] [ac97]
as_rf_cmd:
    push rbx
    push r12
    add  rsi, 2
    mov  r12, rsi
    xor  ebx, ebx                        ; bit0 ac97, bit1 44.1 kHz
.opt:
    cmp  byte [r12], 0
    je   .go
    cmp  dword [r12], 'ac97'
    jne  .o4
    or   ebx, 1
.o4:
    cmp  word [r12], '44'
    jne  .on
    or   ebx, 2
.on:
    inc  r12
    jmp  .opt
.go:
    mov  dword [rel au_rate], 48000
    test ebx, 2
    jz   .r
    mov  dword [rel au_rate], 44100
.r:
    call as_card
    test eax, eax
    jz   .x
    call as_show
    ; ladder parameters: f0 = 187.5 Hz, inc0 = 375·2^31 / rate, rung = rate/4
    mov  rax, 375
    shl  rax, 31
    xor  edx, edx
    mov  ecx, [rel au_rate]
    div  rcx
    mov  [rel au_inc0], rax
    mov  eax, [rel au_rate]
    shr  eax, 2
    mov  [rel au_rung_frames], eax
    mov  [rel au_tail], rax
    mov  [rel au_lead], rax
    imul rax, rax, 8                     ; lead-in + 7 rungs
    mov  [rel au_total], rax
    mov  qword [rel au_lad_i], 0
    mov  dword [rel au_lad_phase], 0
    lea  rax, [rel au_gen_ladder]
    mov  [rel au_gen], rax
    movzx eax, word [0x7FEC]             ; console UART (stage2's probe)
    mov  [rel au_ptt_port], eax
    lea  rsi, [rel as_m_cal]
    call sub_puts
    mov  eax, [rel au_rung_frames]
    call sub_putdec
    lea  rsi, [rel as_m_cal2]
    call sub_puts
    mov  eax, [rel au_rate]
    call sub_putdec
    lea  rsi, [rel as_m_cal3]
    call sub_puts
    mov  rax, [rel au_inc0]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    call au_play
    mov  ebx, eax
    lea  rsi, [rel as_m_done]
    call sub_puts
    mov  rax, [rel au_total]
    call sub_putdec
    lea  rsi, [rel as_m_polls]
    call sub_puts
    mov  rax, [rel au_polls]
    call sub_putdec
    lea  rsi, [rel as_m_under]
    call sub_puts
    mov  eax, ebx
    call sub_putdec
    lea  rsi, [rel as_m_ptt]
    call sub_puts
    mov  eax, [rel au_ptt_port]
    call sub_puthex32
    lea  rsi, [rel as_m_mcr]
    call sub_puts
    mov  eax, [rel au_mcr_on]
    call sub_puthex32
    lea  rsi, [rel as_m_mcr2]
    call sub_puts
    mov  eax, [rel au_mcr]
    call sub_puthex32
    mov  al, ')'
    call sub_putc
    mov  al, 10
    call sub_putc
.x:
    pop  r12
    pop  rbx
    ret

section .rodata
as_m_none:  db "[audio] no Intel HDA (04:03) or AC'97 (04:01) controller found",10,0
as_m_hda:   db "[audio] Intel HDA ",0
as_m_why0:  db 10,"        did not start: ",0
as_m_why1:  db "controller stays in reset (GCTL.CRST)",0
as_m_why2:  db "no codec announced itself (STATESTS 0)",0
as_m_why3:  db "codec does not answer commands (CORB/RIRB)",0
as_m_why4:  db "codec has no audio function group",0
as_m_why5:  db 10,"        GCTL ",0
as_m_why6:  db "  STATESTS ",0
as_m_why7:  db "  codec vendor ",0
as_m_pci:   db "[pci] functions present (bus:dev.fn vendor:device class):",10,0
as_m_cls:   db "  class ",0
as_m_fd:    db "[pci] Intel chipset Function Disable (RCBA+0x3418) = ",0
as_m_fd_on: db ": HD Audio not disabled by the chipset",10,0
as_m_fd_off: db ": HD Audio DISABLED by the BIOS (bit 4). Enable 'Onboard HD Audio' in the BIOS setup.",10,0
as_m_97:    db "[audio] AC'97 ",0
as_m_at:    db " at ",0
as_m_bar:   db "  BAR0 ",0
as_m_b32:   db " (32-bit)",0
as_m_b64:   db " (64-bit)",0
as_m_gcap:  db 10,"        GCAP ",0
as_m_sd:    db "  out stream 0 at +",0
as_m_codec: db "  codec ",0
as_m_vid:   db " vendor ",0
as_m_afg:   db 10,"        AFG nid ",0
as_m_dac:   db "  DAC nid ",0
as_m_opin:  db "  out pin nid ",0
as_m_adc:   db "  ADC nid ",0
as_m_ipin:  db "  in pin nid ",0
as_m_nam:   db "  NAM ",0
as_m_nabm:  db "  NABM ",0
as_m_cal:   db "[rf] calibration ladder S0..S6: f0 = 187.5 Hz x 2^k, ",0
as_m_cal2:  db " frames per rung at ",0
as_m_cal3:  db " Hz, 16-bit stereo, DDS step0 ",0
as_m_done:  db "[rf] done: ",0
as_m_polls: db " frames, ",0
as_m_under: db " polls, underruns ",0
as_m_ptt:   db 10,"[rf] PTT on UART ",0
as_m_mcr:   db ": keyed while playing (MCR ",0
as_m_mcr2:  db ", RTS+DTR up), released (MCR ",0
section .text
