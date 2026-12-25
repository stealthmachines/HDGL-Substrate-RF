; ════════════════════════════════════════════════════════════════════════════
; senses.asm: every device a sense of the one lattice, and the same sealed say
; frame rides each one (README owed item 1: "each joins through what it
; natively senses and emits ... the same 'Z','R' slot rides each one").
;
;   sense      what it emits         what it senses       the frame rides it
;   sound      tones on the line     tones off the line   yes (say, hear)
;   cable      Ethernet 0x88B5       Ethernet 0x88B5      yes (kind 0x5A)
;   disk       a sector              that sector          yes (LBA SE_LBA)
;   screen     its memory window     the same window      yes (page 1, unseen)
;   lights     Num, Caps, Scroll     (nothing)            emit only
;   timers     (nothing)             time                 no: they keep the beat
;
; Plainly: every one is digital means. The sound sense plays the frame as
; tones and hears it back off the soundcard's own loop; the disk sense writes
; the frame to one sector of the lattice's part of the stick, where the next
; boot or another machine reading the stick finds it; the screen sense writes
; it into the video memory past the visible page and reads it back; the lights
; sense sets the keyboard's three lights three bits at a time (slow, and only
; a PS/2 keyboard has them). Each touch goes through the one gate.
;
;   senses                 which senses this machine has, what each does
;   senses loop <words>    the frame out and back on every sense that can
;                          hear itself, opened each time as one off the air
;   senses say <words>     the frame out on every sense that emits
;   senses read            the frame left on the disk, opened
; ════════════════════════════════════════════════════════════════════════════

SE_LBA      equ 121792                   ; between the black box and the block index
SE_SCR      equ 0xB9000                  ; video memory, text page 1 (not shown)
SE_SEC      equ 0x0E590000               ; the sector, out of low memory

section .text

se_cmd:                                  ; rsi = "senses ..."
    push rbx
    push r12
    add  rsi, 6
.sk:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sk
.w: mov  r12, rsi
    cmp  dword [rsi], 'loop'
    je   .loop
    cmp  dword [rsi], 'say '
    je   .say
    cmp  dword [rsi], 'read'
    je   .read
    call se_list
    jmp  .x
.loop:
    lea  rsi, [r12 + 4]
    call se_words
    call se_loop
    jmp  .x
.say:
    lea  rsi, [r12 + 4]
    call se_words
    call se_say
    jmp  .x
.read:
    call se_disk_in
    jmp  .x
.x: pop  r12
    pop  rbx
    ret

; se_words: rsi past spaces → the frame built in rf_plain (say_pktlen)
se_words:
.s: cmp  byte [rsi], ' '
    jne  .b
    inc  rsi
    jmp  .s
.b: cmp  byte [rsi], 0
    jne  .g
    lea  rsi, [rel se_m_dflt]
.g: push rsi                             ; (say_init does not keep rsi)
    call say_init
    pop  rsi
    jmp  say_build

; se_have: → ecx bit 0 sound, 1 cable, 2 disk, 3 screen, 4 lights, 5 timers
se_have:
    call au_probe
    xor  ecx, ecx
    cmp  dword [rel au_hda_bdf], -1
    jne  .snd
    cmp  dword [rel au_ac97_bdf], -1
    je   .c
.snd:or  ecx, 1
.c: cmp  byte [rel ov_up], 0
    je   .d
    or   ecx, 2
.d: or   ecx, 4 | 8 | 32                 ; the boot disk, video memory, the timers
    HWIN al, 0x64                        ; a keyboard controller that answers
    cmp  al, 0xFF
    je   .x
    or   ecx, 16
.x: ret

; se_scr_said: where the screen sense puts the frame
se_scr_said:
    cmp  qword [rel hw_vsz], 0x100000
    jb   .t
    lea  rsi, [rel se_m_vram]
    call sub_puts
    mov  rax, [rel hw_vsz]
    shr  rax, 20
    call sub_putdec
    lea  rsi, [rel se_m_vram2]
    jmp  sub_puts
.t: lea  rsi, [rel se_m_scr]
    jmp  sub_puts

se_list:
    call se_have
    mov  ebx, ecx
    lea  rsi, [rel se_m_head]
    call sub_puts
    xor  edx, edx
.l: lea  rax, [rel se_names]
    mov  rsi, [rax + rdx*8]
    call sub_puts
    bt   ebx, edx
    lea  rsi, [rel se_m_yes]
    jc   .p
    lea  rsi, [rel se_m_no]
.p: call sub_puts
    inc  edx
    cmp  edx, 6
    jb   .l
    lea  rsi, [rel se_m_wh]
    call sub_puts
    call se_scr_said
    lea  rsi, [rel se_m_foot]
    jmp  sub_puts

; se_back: the frame now in zd_out → opened as one off the air, the result
; said after "<name>: "
se_back:
    mov  dword [rel say_last_seq], -1    ; each sense opens its own copy
    call say_rx
    test eax, eax
    jnz  .x
    lea  rsi, [rel se_m_lost]
    call sub_puts
.x: ret

; se_loop: out and back on each sense that hears itself
se_loop:
    call se_have
    mov  ebx, ecx
    test ebx, 1
    jz   .dk
    lea  rsi, [rel se_n_snd]
    call sub_puts
    mov  eax, [rel say_seq]
    call rf_loop1                        ; tones out, back off the soundcard's loop
    call se_back
.dk:lea  rsi, [rel se_n_dsk]
    call sub_puts
    call se_disk_out
    test eax, eax
    jnz  .sc
    call se_disk_in
.sc:lea  rsi, [rel se_n_scr]
    call sub_puts
    call se_scr_out
    call se_scr_in
    call se_back
    mov  byte [rel rf_custom], 0
    ret

; se_say: out on every sense that emits
se_say:
    call se_have
    mov  ebx, ecx
    test ebx, 1
    jz   .c
    lea  rsi, [rel se_n_snd]
    call sub_puts
    call say_tx
.c: test ebx, 2
    jz   .d
    lea  rsi, [rel se_n_cab]
    call sub_puts
    call say_cable
.d: lea  rsi, [rel se_n_dsk]
    call sub_puts
    call se_disk_out
    test eax, eax
    jnz  .s
    lea  rsi, [rel se_m_left]
    call sub_puts
.s: lea  rsi, [rel se_n_scr]
    call sub_puts
    call se_scr_out
    call se_scr_said
    test ebx, 16
    jz   .x
    lea  rsi, [rel se_n_lit]
    call sub_puts
    call se_lights
.x: mov  byte [rel rf_custom], 0
    ret

; ── disk: one sector of the lattice's part of the stick ─────────────────────
se_disk_out:                             ; → eax = 0 written
    mov  edi, SE_SEC
    xor  eax, eax
    mov  ecx, 512 / 4
    rep  stosd
    mov  dword [SE_SEC], 'ZRSE'
    mov  eax, [rel say_pktlen]
    mov  [SE_SEC + 4], ax
    mov  ecx, eax
    lea  rsi, [rel rf_plain]
    mov  edi, SE_SEC + 8
    rep  movsb
    mov  eax, SE_LBA
    mov  ecx, 1
    mov  esi, SE_SEC
    call disk_write
    test eax, eax
    jz   .x
    push rax
    lea  rsi, [rel se_m_dfail]
    call sub_puts
    pop  rax
.x: ret

se_disk_in:                              ; the sector back into zd_out, opened
    mov  eax, SE_LBA
    mov  ecx, 1
    mov  edi, SE_SEC
    call disk_read
    test eax, eax
    jnz  .f
    cmp  dword [SE_SEC], 'ZRSE'
    jne  .none
    lea  rdi, [rel zd_out]
    xor  eax, eax
    mov  ecx, ZD_BLOCK / 4
    rep  stosd
    movzx ecx, word [SE_SEC + 4]
    cmp  ecx, ZD_BLOCK
    jbe  .c
    mov  ecx, ZD_BLOCK
.c: lea  rsi, [SE_SEC + 8]
    lea  rdi, [rel zd_out]
    rep  movsb
    jmp  se_back
.none:
    lea  rsi, [rel se_m_dnone]
    jmp  sub_puts
.f: lea  rsi, [rel se_m_dfail]
    jmp  sub_puts

; ── screen: the card's own memory, at the far end of its biggest window ─────
; (the census found it: a display's biggest memory window). Without one, the
; video memory past the text page that is shown.
; se_scr_at: → rbx = where the frame goes
se_scr_at:
    mov  ebx, SE_SCR
    mov  rax, [rel hw_vsz]
    cmp  rax, 0x100000                   ; a window of 1 MB or more
    jb   .x
    mov  rax, [rel hw_vwin]
    add  rax, [rel hw_vsz]
    sub  rax, 4096                       ; its last page
    push rax
    call au_map_mmio
    pop  rbx
.x: ret

se_scr_out:
    push rbx
    call se_scr_at
    mov  ecx, [rel say_pktlen]
    HWST 16, [rbx], cx                   ; length first
    lea  rsi, [rel rf_plain]
    add  rbx, 2
.l: test ecx, ecx
    jz   .x
    mov  al, [rsi]
    HWST 8, [rbx], al
    inc  rsi
    inc  rbx
    dec  ecx
    jmp  .l
.x: pop  rbx
    ret

se_scr_in:                               ; back into zd_out
    push rbx
    lea  rdi, [rel zd_out]
    xor  eax, eax
    mov  ecx, ZD_BLOCK / 4
    rep  stosd
    call se_scr_at
    HWLDZX 16, ecx, [rbx]
    cmp  ecx, ZD_BLOCK
    jbe  .c
    mov  ecx, ZD_BLOCK
.c: add  rbx, 2
    lea  rdi, [rel zd_out]
.l: test ecx, ecx
    jz   .x
    HWLDZX 8, eax, [rbx]
    mov  [rdi], al
    inc  rdi
    inc  rbx
    dec  ecx
    jmp  .l
.x: pop  rbx
    ret

; ── lights: the keyboard's three lights, three bits of the frame at a time ──
se_lights:
    push rbx
    push r12
    mov  r12d, [rel say_pktlen]
    shl  r12d, 3                         ; bits
    xor  ebx, ebx                        ; bit position
.l: cmp  ebx, r12d
    jae  .e
    xor  edx, edx                        ; three bits → Scroll, Num, Caps
    mov  ecx, 3
.b: shl  edx, 1
    cmp  ebx, r12d
    jae  .bn
    mov  eax, ebx
    shr  eax, 3
    lea  rsi, [rel rf_plain]
    movzx eax, byte [rsi + rax]
    mov  r8d, ebx
    and  r8d, 7
    bt   eax, r8d
    adc  edx, 0
.bn:inc  ebx
    loop .b
    mov  eax, edx
    call se_led
    jmp  .l
.e: xor  eax, eax                        ; lights back off
    call se_led
    pop  r12
    pop  rbx
    lea  rsi, [rel se_m_lit]
    jmp  sub_puts

se_led:                                  ; al = the three lights
    push rax
    call se_kbw
    mov  al, 0xED
    HWOUT 0x60, al
    call se_kba
    call se_kbw
    pop  rax
    HWOUT 0x60, al
    jmp  se_kba
se_kbw:                                  ; the controller ready for a byte
    mov  ecx, 100000
.w: HWIN al, 0x64
    test al, 2
    jz   .x
    loop .w
.x: ret
se_kba:                                  ; its answer (taken, so the shell never sees it)
    mov  ecx, 100000
.w: HWIN al, 0x64
    test al, 1
    jnz  .r
    loop .w
    ret
.r: HWIN al, 0x60
    ret

se_names:  dq se_n_snd, se_n_cab, se_n_dsk, se_n_scr, se_n_lit, se_n_tim
se_n_snd:  db "  sound   ",0
se_n_cab:  db "  cable   ",0
se_n_dsk:  db "  disk    ",0
se_n_scr:  db "  screen  ",0
se_n_lit:  db "  lights  ",0
se_n_tim:  db "  timers  ",0
se_m_head: db "[senses] every device a sense of the one lattice; the same sealed frame rides each",10,0
se_m_yes:  db "here",10,0
se_m_no:   db "not here",10,0
se_m_foot: db "  (sound, cable, disk, screen carry the frame both ways; lights emit only; timers keep the beat)",10
           db "  senses loop <words> | senses say <words> | senses read",10,0
se_m_dflt: db "in the beginning was the word",0
se_m_lost: db "the frame did not come back whole",10,0
se_m_left: db "left on the stick for the next reader (senses read)",10,0
se_m_scr:  db "in the video memory past the shown page",10,0
se_m_vram: db "in the card's own memory: the far end of its ",0
se_m_vram2:db " MB window",10,0
se_m_wh:   db "  the screen carries it ",0
se_m_lit:  db "sent on the keyboard's lights",10,0
se_m_dnone:db "no frame on the stick",10,0
se_m_dfail:db "the disk did not answer",10,0
