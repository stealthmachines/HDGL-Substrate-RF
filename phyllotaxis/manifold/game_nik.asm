; game_nik.asm — games: Ninja Nik, two fighters on one keyboard, native to
; this OS (no runtime under it: this file is the whole game).
;
; Ported from Ninja Nik (pygame original, then its HTML version, the richer
; one, which this follows): Nik on the left, NoNo on the right, best of 3.
; Hands pumped up guard the face, the Muay Thai march checks kicks, punches
; and kicks score, the clinch is a tug of war that slams the loser down.
;
; The screen is the console's 80x25 text page: rows 0-6 the two HUDs, rows
; 7-23 the arena drawn with half blocks (80 x 34 pixels, two per cell),
; row 24 the round. The 16 text colours are set to the game's own palette
; while it runs (DAC), and the blink bit is off so all 16 can be a
; background; both come back when it ends. Its keys are the console's own
; keyboard, claimed for the game while it runs (PS/2 by the 8042, USB by this
; OS's USB reader: set-1 codes either way, presses and releases). Its sounds
; are the PC speaker (PIT channel 2). Time: 60 frames a second by the CPU's
; time stamp counter, measured once against the PIT (channel 2, one shot,
; 10 ms); all of the game's arithmetic is integers (pressure 0..10000).
;
;   games                 the list (`game` is the same word)
;   games nik [name1 [name2]]   Ninja Nik (Esc or Scroll Lock leaves, M sound)
; ════════════════════════════════════════════════════════════════════════════

NK_W        equ 80
NK_H        equ 34                       ; arena pixels (rows 7..23 of the text page)
NK_PMAX     equ 10000
NK_PUMP     equ 2200                     ; guard pressure per tap
NK_DECAY    equ 58                       ; per frame (0.35 / s)
NK_GUARD    equ 7500
NK_MPUMP    equ 2600
NK_MDECAY   equ 67                       ; per frame (0.40 / s)
NK_CHECK    equ 7000
NK_HP       equ 100
NK_PDMG     equ 14
NK_BDMG     equ 2
NK_GCHIP    equ 1500
NK_PDUR     equ 10                       ; frames
NK_PCD      equ 17
NK_KDMG     equ 11
NK_KCHIP    equ 1800
NK_KDUR     equ 12
NK_KCD      equ 25
NK_TUG      equ 850
NK_SLAM     equ 18
NK_GROUND   equ 69
NK_CCD      equ 60
NK_WINS     equ 2
NK_INTRO    equ 99
NK_OVER     equ 138
; the palette (text colours 0-15)
C_BLACK  equ 0
C_NINJA  equ 1
C_PEACH  equ 2
C_RED    equ 3
C_GOOD   equ 4
C_LOW    equ 5
C_HIT    equ 6
C_LGRAY  equ 7
C_DGRAY  equ 8
C_BLOCK  equ 9
C_KICK   equ 10
C_STAR   equ 11
C_CLINCH equ 12
C_BLUE   equ 13
C_HAIR   equ 14
C_WHITE  equ 15
; a fighter
F_X     equ 0          ; x in game units (0..1000) x 16
F_BASE  equ 4
F_FACE  equ 8          ; +1 faces right, -1 left
F_HP    equ 12
F_LP    equ 16         ; left hand pressure
F_RP    equ 20
F_MP    equ 24         ; march (kick check) pressure
F_MSTEP equ 28
F_MPH   equ 32         ; march phase, 64 x 256 per turn
F_LPT   equ 36         ; timers, frames
F_RPT   equ 40
F_LPC   equ 44
F_RPC   equ 48
F_LKT   equ 52
F_RKT   equ 56
F_LKC   equ 60
F_RKC   equ 64
F_GND   equ 68
F_FLASH equ 72
F_STT   equ 76         ; callout timer
F_STC   equ 80         ; callout colour
F_WINS  equ 84
F_KEYS  equ 88         ; -> 8 set-1 codes: pump L, pump R, march, punch L, punch R, kick L, kick R, clinch
F_MSG   equ 96         ; -> callout text
F_LAB   equ 104        ; -> 8 key labels
F_NAME  equ 112        ; 16 bytes
F_SZ    equ 128
; states
S_INTRO equ 0
S_FIGHT equ 1
S_ROUND equ 2
S_MATCH equ 3

section .text

; games [nik [name1 [name2]]]
games_cmd:
.wd:cmp  byte [rsi], ' '                 ; past `games` or `game`
    jbe  .sp
    inc  rsi
    jmp  .wd
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  word [rsi], 'ni'
    jne  .list
    cmp  byte [rsi + 2], 'k'
    jne  .list
    add  rsi, 3
    jmp  nk_main
.list:
    lea  rsi, [rel nk_m_list]
    jmp  sub_puts

; ── setup and the frame loop ────────────────────────────────────────────────
nk_main:
    push rbx
    push r12
    push r13
    push r14
    push r15
    lea  rbx, [rel nk_f1]                ; the fighters, their names
    mov  rdi, rbx
    mov  ecx, F_SZ * 2
    xor  eax, eax
    rep  stosb
    mov  dword [rbx + F_BASE], 415 * 16
    mov  dword [rbx + F_FACE], 1
    lea  rax, [rel nk_k1]
    mov  [rbx + F_KEYS], rax
    lea  rax, [rel nk_l1]
    mov  [rbx + F_LAB], rax
    lea  rdi, [rbx + F_NAME]
    lea  rdx, [rel nk_n1]
    call nk_name
    lea  rbx, [rel nk_f2]
    mov  dword [rbx + F_BASE], 585 * 16
    mov  dword [rbx + F_FACE], -1
    lea  rax, [rel nk_k2]
    mov  [rbx + F_KEYS], rax
    lea  rax, [rel nk_l2]
    mov  [rbx + F_LAB], rax
    lea  rdi, [rbx + F_NAME]
    lea  rdx, [rel nk_n2]
    call nk_name
    lea  rdi, [rel nk_down]              ; keys: none down, none pressed
    mov  ecx, 256
    xor  eax, eax
    rep  stosb
    mov  byte [rel nk_e0], 0
    mov  byte [rel nk_quit], 0
    mov  byte [rel nk_sndon], 1
    mov  qword [rel nk_sseg], 0
    mov  dword [rel nk_frame], 0
    mov  dword [rel nk_cheer], 0
    mov  qword [rel nk_mwin], 0
    mov  dword [rel nk_rand], 0x2545F491
    mov  ecx, 1
    call nk_round_start
    ; the console's keyboard is the game's while it runs
    mov  ax, [rel tf_irq_pend]
    mov  [rel nk_irqs], ax
    mov  byte [rel kb_n], 0
    mov  cl, HW_FACE
    call hw_claim_kbd
    call xh_undraw
    mov  byte [rel xh_face], 1           ; USB keys arrive as set-1 codes
    call nk_cal
    call nk_vga_on
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rel nk_tnext], rax
.loop:
    mov  rax, [rel nk_tpf]               ; this frame ends 1/60 s after the last
    add  [rel nk_tnext], rax
    lea  rdi, [rel sub_lattice]
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    OVTICK
    call nk_input
    cmp  byte [rel nk_quit], 0
    jne  .end
    call nk_step
    call nk_snd_tick
    call nk_draw
.wt:call hw_rdtsc                        ; the rest of the 1/60 s
    shl  rdx, 32
    or   rax, rdx
    mov  rdx, rax
    sub  rdx, [rel nk_tnext]
    js   .wt
    cmp  rdx, [rel nk_tpf]               ; far behind (a slow frame): start afresh
    jb   .loop
    mov  [rel nk_tnext], rax
    jmp  .loop
.end:
    call nk_spk_off
    call nk_vga_off
    call hw_release_kbd
    mov  byte [rel xh_face], 0
    mov  byte [rel kb_n], 0
    mov  ax, [rel nk_irqs]
    mov  [rel tf_irq_pend], ax
    lea  rsi, [rel nk_m_bye]
    call sub_puts
    mov  rbx, [rel nk_mwin]
    test rbx, rbx
    jz   .nw
    lea  rsi, [rel nk_m_won]
    call sub_puts
    lea  rsi, [rbx + F_NAME]
    call sub_puts
    lea  rsi, [rel nk_m_won2]
    call sub_puts
.nw:mov  al, 10
    call sub_putc
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; nk_name: rsi = the command line (a name word is taken from it), rdi = the
; fighter's name, rdx = the default. rsi after the word.
nk_name:
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: xor  ecx, ecx
.c: mov  al, [rsi]
    cmp  al, ' '
    jbe  .e
    cmp  ecx, 14
    jae  .s
    mov  [rdi + rcx], al
    inc  ecx
.s: inc  rsi
    jmp  .c
.e: test ecx, ecx
    jnz  .z
.d: mov  al, [rdx + rcx]                ; no word: the default
    mov  [rdi + rcx], al
    inc  ecx
    test al, al
    jnz  .d
    ret
.z: mov  byte [rdi + rcx], 0
    ret

; nk_cal: time stamp counter ticks in 1/60 s → nk_tpf. PIT channel 2 counts
; 11,932 of its 1,193,182 Hz (10 ms) once, its gate opened by port 0x61 and
; its output read there (bit 5); the counter is read before and after.
nk_cal:
    push rbx
    mov  bl, [rel hw_who]                ; port 0x61 is in the keyboard's claim: as the face
    push rbx
    mov  byte [rel hw_who], HW_FACE
    HWIN al, 0x61
    and  al, 0xFC                        ; speaker off, gate low
    HWOUT 0x61, al
    mov  al, 0xB0                        ; channel 2, both bytes, mode 0
    HWOUT 0x43, al
    mov  al, 11932 & 0xFF
    HWOUT 0x42, al
    mov  al, 11932 >> 8
    HWOUT 0x42, al
    HWIN al, 0x61
    or   al, 1                           ; gate high: it counts
    HWOUT 0x61, al
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  rbx, rax
    mov  ecx, 50000000                   ; (no PIT answering: give up, 60 fps guessed)
.w: HWIN al, 0x61
    test al, 0x20
    jnz  .d
    dec  ecx
    jnz  .w
.g: mov  rax, 50000000                   ; 3 GHz / 60
    jmp  .s
.d: call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    sub  rax, rbx                        ; ticks in 10 ms
    imul rax, rax, 5                     ; x 5 / 3 = 1/60 s
    mov  rcx, rax
    shr  rcx, 2                          ; / 3 by shifts: x (1/4 + 1/16 + 1/64 + ...)
    mov  rdx, rcx
.t: shr  rdx, 2
    add  rcx, rdx
    test rdx, rdx
    jnz  .t
    mov  rax, rcx
.s: mov  [rel nk_tpf], rax
    HWIN al, 0x61
    and  al, 0xFC
    HWOUT 0x61, al
    pop  rbx
    mov  [rel hw_who], bl
    pop  rbx
    ret

; ── keys: presses and releases, from the 8042 and from USB ─────────────────
nk_input:
    mov  ecx, 32
.p: push rcx
    mov  byte [rel hw_who], HW_FACE
    HWIN al, 0x64
    test al, 1
    jz   .pn
    mov  ah, al
    HWIN al, 0x60
    mov  byte [rel hw_who], HW_LATTICE
    test ah, 0x20                        ; the mouse's: not the game's
    jnz  .pd
    call nk_key
.pd:pop  rcx
    loop .p
    jmp  .u
.pn:mov  byte [rel hw_who], HW_LATTICE
    pop  rcx
.u: call usb_poll                        ; USB keys → set-1 codes in kb_q
.q: cmp  byte [rel kb_n], 0
    je   .x
    call kb_pop
    test ah, ah
    jnz  .q
    call nk_key
    jmp  .q
.x: ret

nk_key:                                  ; al = one set-1 byte
    cmp  al, 0xE0
    jne  .n
    mov  byte [rel nk_e0], 1
    ret
.n: cmp  byte [rel nk_e0], 0             ; extended keys: not the game's
    je   .k
    mov  byte [rel nk_e0], 0
    ret
.k: movzx ecx, al
    and  ecx, 0x7F
    lea  rdx, [rel nk_down]
    test al, 0x80
    jz   .dn
    mov  byte [rdx + rcx], 0
    ret
.dn:cmp  byte [rdx + rcx], 0             ; a press, not the key repeating
    jne  .x
    mov  byte [rdx + rcx], 1
    lea  rdx, [rel nk_hit]
    mov  byte [rdx + rcx], 1
    cmp  ecx, 0x01                       ; Esc, Scroll Lock: leave
    je   .q
    cmp  ecx, 0x46
    je   .q
    cmp  ecx, 0x32                       ; M: sound on / off
    jne  .x
    xor  byte [rel nk_sndon], 1
    call nk_spk_off
    mov  qword [rel nk_sseg], 0
.x: ret
.q: mov  byte [rel nk_quit], 1
    ret

; nk_jp: rbx = fighter, ecx = action → eax = 1 if pressed since last asked
nk_jp:
    mov  rdx, [rbx + F_KEYS]
    movzx edx, byte [rdx + rcx]
    lea  rax, [rel nk_hit]
    movzx eax, byte [rax + rdx]
    lea  rcx, [rel nk_hit]
    mov  byte [rcx + rdx], 0
    ret

nk_consume:                              ; rbx = fighter: its presses dropped
    push rcx
    xor  ecx, ecx
.l: push rcx
    call nk_jp
    pop  rcx
    inc  ecx
    cmp  ecx, 8
    jb   .l
    pop  rcx
    ret

; ── the rules (the HTML version's frame, at 60 frames a second) ────────────
nk_round_start:                          ; ecx = round number
    mov  [rel nk_round], ecx
    lea  rbx, [rel nk_f1]
    call nk_freset
    lea  rbx, [rel nk_f2]
    call nk_freset
    mov  byte [rel nk_clinch], 0
    mov  dword [rel nk_tug], 0
    mov  dword [rel nk_ccd], 0
    mov  qword [rel nk_rwin], 0
    mov  dword [rel nk_state], S_INTRO
    mov  dword [rel nk_stt], NK_INTRO
    mov  byte [rel nk_bell], 0
    ret

nk_freset:                               ; rbx = fighter: fresh for a round
    mov  eax, [rbx + F_BASE]
    mov  [rbx + F_X], eax
    mov  dword [rbx + F_HP], NK_HP
    lea  rdi, [rbx + F_LP]
    mov  ecx, (F_STC - F_LP) / 4
    xor  eax, eax
    rep  stosd
    ret

nk_ftick:                                ; rbx = fighter: one frame of its timers
    lea  rsi, [rbx + F_LPT]
    mov  ecx, (F_STC - F_LPT) / 4
.t: cmp  dword [rsi], 0
    je   .tn
    dec  dword [rsi]
.tn:add  rsi, 4
    loop .t
    mov  eax, [rbx + F_LP]
    sub  eax, NK_DECAY
    jns  .l
    xor  eax, eax
.l: mov  [rbx + F_LP], eax
    mov  eax, [rbx + F_RP]
    sub  eax, NK_DECAY
    jns  .r
    xor  eax, eax
.r: mov  [rbx + F_RP], eax
    mov  eax, [rbx + F_MP]
    sub  eax, NK_MDECAY
    jns  .m
    xor  eax, eax
.m: mov  [rbx + F_MP], eax
    cmp  eax, 500
    jbe  .x
    imul eax, eax, 1710                  ; the march's rhythm quickens with it
    shr  eax, 16
    add  eax, 304
    add  eax, [rbx + F_MPH]
    and  eax, 0x3FFF
    mov  [rbx + F_MPH], eax
.x: ret

nk_ease:                                 ; rbx = fighter, ecx = factor / 65536: x toward its base
    mov  eax, [rbx + F_BASE]
    sub  eax, [rbx + F_X]
    imul eax, ecx
    sar  eax, 16
    add  [rbx + F_X], eax
    ret

nk_add:                                  ; rsi = &pressure, eax = more (to 10000 at most)
    add  eax, [rsi]
    cmp  eax, NK_PMAX
    jbe  .s
    mov  eax, NK_PMAX
.s: mov  [rsi], eax
    ret

nk_hurt:                                 ; rbx = fighter, eax = damage
    sub  [rbx + F_HP], eax
    jns  .x
    mov  dword [rbx + F_HP], 0
.x: ret

nk_say:                                  ; rbx = fighter, rsi = text, al = colour, ecx = frames
    mov  [rbx + F_MSG], rsi
    movzx eax, al
    mov  [rbx + F_STC], eax
    mov  [rbx + F_STT], ecx
    ret

nk_step:
    push rbx
    push r12
    push r13
    inc  dword [rel nk_frame]
    cmp  dword [rel nk_cheer], 0
    je   .c0
    dec  dword [rel nk_cheer]
.c0:cmp  dword [rel nk_ccd], 0
    je   .c1
    dec  dword [rel nk_ccd]
.c1:mov  eax, [rel nk_state]
    cmp  eax, S_MATCH
    jne  .s
    cmp  byte [rel nk_down + 0x39], 0    ; Space: a new best of 3
    je   .s
    lea  rbx, [rel nk_f1]
    mov  dword [rbx + F_WINS], 0
    lea  rbx, [rel nk_f2]
    mov  dword [rbx + F_WINS], 0
    mov  qword [rel nk_mwin], 0
    mov  dword [rel nk_cheer], 0
    mov  ecx, 1
    call nk_round_start
.s: mov  eax, [rel nk_state]
    cmp  eax, S_INTRO
    je   .intro
    cmp  eax, S_FIGHT
    je   .fight
    ; round over, match over: they walk back, keys are dropped
    lea  rbx, [rel nk_f1]
    call .idle
    lea  rbx, [rel nk_f2]
    call .idle
    cmp  dword [rel nk_state], S_ROUND
    jne  .x
    dec  dword [rel nk_stt]
    jg   .x
    mov  ecx, [rel nk_round]
    inc  ecx
    call nk_round_start
    jmp  .x
.idle:
    call nk_ftick
    call nk_consume
    mov  ecx, 10923                      ; 1/6 a frame
    jmp  nk_ease
.intro:
    dec  dword [rel nk_stt]
    lea  rbx, [rel nk_f1]
    call nk_ftick
    call nk_consume
    lea  rbx, [rel nk_f2]
    call nk_ftick
    call nk_consume
    cmp  byte [rel nk_bell], 0
    jne  .i1
    cmp  dword [rel nk_stt], 33
    jg   .i1
    mov  byte [rel nk_bell], 1
    lea  rsi, [rel sd_bell1]
    mov  dl, 1
    call nk_snd
.i1:cmp  dword [rel nk_stt], 0
    jg   .x
    mov  dword [rel nk_state], S_FIGHT
    jmp  .x
.fight:
    cmp  byte [rel nk_clinch], 0
    je   .stand
    ; the clinch: a tug of war on the arms
    lea  rbx, [rel nk_f1]
    call nk_ftick
    call .cl_drop
    lea  rbx, [rel nk_f2]
    call nk_ftick
    call .cl_drop
    xor  r12d, r12d                      ; pumped
    lea  rbx, [rel nk_f1]
    mov  r13d, -NK_TUG
    call .cl_pump
    lea  rbx, [rel nk_f2]
    mov  r13d, NK_TUG
    call .cl_pump
    test r12d, r12d
    jz   .cp
    lea  rsi, [rel sd_rumble]
    mov  dl, 1
    call nk_snd
.cp:mov  eax, [rel nk_tug]               ; where the two stand
    imul eax, eax, 295
    sar  eax, 16
    add  eax, 500
    lea  ecx, [rax - 36]
    shl  ecx, 4
    mov  [rel nk_f1 + F_X], ecx
    lea  ecx, [rax + 36]
    shl  ecx, 4
    mov  [rel nk_f2 + F_X], ecx
    lea  rbx, [rel nk_f2]                ; NoNo pushed down?
    lea  r13, [rel nk_f1]
    cmp  dword [rel nk_tug], -NK_PMAX
    jle  .slam
    lea  rbx, [rel nk_f1]
    lea  r13, [rel nk_f2]
    cmp  dword [rel nk_tug], NK_PMAX
    jl   .ko
.slam:                                   ; rbx down, r13 slammed
    mov  byte [rel nk_clinch], 0
    mov  dword [rel nk_ccd], NK_CCD
    mov  eax, NK_SLAM
    call nk_hurt
    mov  dword [rbx + F_GND], NK_GROUND
    mov  dword [rbx + F_FLASH], 15
    lea  rsi, [rel nk_t_down]
    mov  al, C_CLINCH
    mov  ecx, 66
    call nk_say
    xchg rbx, r13
    lea  rsi, [rel nk_t_slam]
    mov  al, C_GOOD
    mov  ecx, 54
    call nk_say
    mov  dword [rel nk_cheer], 45
    lea  rsi, [rel sd_slam]
    mov  dl, 1
    call nk_snd
    jmp  .ko
.cl_drop:                                ; in the clinch only the pumps count
    mov  ecx, 2
.cd:push rcx
    call nk_jp
    pop  rcx
    inc  ecx
    cmp  ecx, 8
    jb   .cd
    ret
.cl_pump:                                ; rbx = fighter, r13d = its pull
    xor  ecx, ecx
    call nk_jp
    test eax, eax
    jz   .p2
    lea  rsi, [rbx + F_LP]
    mov  eax, NK_PUMP
    call nk_add
    add  [rel nk_tug], r13d
    inc  r12d
.p2:mov  ecx, 1
    call nk_jp
    test eax, eax
    jz   .p3
    lea  rsi, [rbx + F_RP]
    mov  eax, NK_PUMP
    call nk_add
    add  [rel nk_tug], r13d
    inc  r12d
.p3:ret
.stand:
    lea  rbx, [rel nk_f1]                ; a clinch asked for
    mov  ecx, 7
    call nk_jp
    mov  r12d, eax
    lea  rbx, [rel nk_f2]
    mov  ecx, 7
    call nk_jp
    mov  r13d, eax
    mov  eax, r12d
    or   eax, r13d
    jz   .st
    cmp  dword [rel nk_ccd], 0
    jne  .st
    cmp  dword [rel nk_f1 + F_GND], 0
    jne  .st
    cmp  dword [rel nk_f2 + F_GND], 0
    jne  .st
    mov  byte [rel nk_clinch], 1
    xor  eax, eax
    cmp  r12d, r13d
    je   .tg
    mov  eax, -1400                      ; whoever asked starts ahead
    test r12d, r12d
    jnz  .tg
    neg  eax
.tg:mov  [rel nk_tug], eax
    lea  rbx, [rel nk_f1]
    lea  rsi, [rel nk_t_clinch]
    mov  al, C_CLINCH
    mov  ecx, 36
    call nk_say
    lea  rbx, [rel nk_f2]
    lea  rsi, [rel nk_t_clinch]
    mov  al, C_CLINCH
    mov  ecx, 36
    call nk_say
    lea  rsi, [rel sd_clinch]
    mov  dl, 1
    call nk_snd
.st:lea  rbx, [rel nk_f1]
    lea  r13, [rel nk_f2]
    call nk_stand
    mov  r12d, eax
    lea  rbx, [rel nk_f2]
    lea  r13, [rel nk_f1]
    call nk_stand
    or   eax, r12d
    jz   .ko
    mov  dword [rel nk_cheer], 33
    lea  rsi, [rel sd_cheer]
    xor  edx, edx
    call nk_snd
.ko:                                     ; a knockout?
    lea  rbx, [rel nk_f2]                ; the winner
    cmp  dword [rel nk_f1 + F_HP], 0
    jle  .won
    lea  rbx, [rel nk_f1]
    cmp  dword [rel nk_f2 + F_HP], 0
    jg   .x
.won:
    mov  byte [rel nk_clinch], 0
    inc  dword [rbx + F_WINS]
    mov  [rel nk_rwin], rbx
    cmp  dword [rbx + F_WINS], NK_WINS
    jl   .rw
    mov  [rel nk_mwin], rbx
    mov  dword [rel nk_state], S_MATCH
    mov  dword [rel nk_cheer], 120
    lea  rsi, [rel sd_fanfare]
    mov  dl, 1
    call nk_snd
    jmp  .x
.rw:mov  dword [rel nk_state], S_ROUND
    mov  dword [rel nk_stt], NK_OVER
    mov  dword [rel nk_cheer], 84
    lea  rsi, [rel sd_bell2]
    mov  dl, 1
    call nk_snd
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; nk_stand: rbx = fighter, r13 = opponent → eax = 1 if it landed a clean hit
nk_stand:
    push r12
    push r14
    call nk_ftick
    mov  ecx, 13107                      ; 0.2 a frame
    call nk_ease
    xor  r14d, r14d                      ; the presses, bit per action
    xor  r12d, r12d
.k: mov  ecx, r12d
    call nk_jp
    mov  ecx, r12d
    shl  eax, cl
    or   r14d, eax
    inc  r12d
    cmp  r12d, 7
    jb   .k
    xor  r12d, r12d                      ; landed
    cmp  dword [rbx + F_GND], 0
    jne  .x
    test r14d, 1
    jz   .a1
    lea  rsi, [rbx + F_LP]
    mov  eax, NK_PUMP
    call nk_add
    lea  rsi, [rel sd_pump]
    xor  edx, edx
    call nk_snd
.a1:test r14d, 2
    jz   .a2
    lea  rsi, [rbx + F_RP]
    mov  eax, NK_PUMP
    call nk_add
    lea  rsi, [rel sd_pump]
    xor  edx, edx
    call nk_snd
.a2:test r14d, 4
    jz   .a3
    lea  rsi, [rbx + F_MP]
    mov  eax, NK_MPUMP
    call nk_add
    xor  dword [rbx + F_MSTEP], 1
    lea  rsi, [rel sd_march]
    xor  edx, edx
    call nk_snd
.a3:cmp  dword [r13 + F_GND], 0          ; no hitting a fighter who is down
    jne  .x
    test r14d, 8
    jz   .a4
    cmp  dword [rbx + F_LPC], 0
    jne  .a4
    mov  dword [rbx + F_LPT], NK_PDUR
    mov  dword [rbx + F_LPC], NK_PCD
    lea  rsi, [r13 + F_RP]               ; a left punch meets the right guard
    call nk_punch
    or   r12d, eax
.a4:test r14d, 16
    jz   .a5
    cmp  dword [rbx + F_RPC], 0
    jne  .a5
    mov  dword [rbx + F_RPT], NK_PDUR
    mov  dword [rbx + F_RPC], NK_PCD
    lea  rsi, [r13 + F_LP]
    call nk_punch
    or   r12d, eax
.a5:test r14d, 32
    jz   .a6
    cmp  dword [rbx + F_LKC], 0
    jne  .a6
    cmp  dword [rbx + F_RKT], 0
    jne  .a6
    mov  dword [rbx + F_LKT], NK_KDUR
    mov  dword [rbx + F_LKC], NK_KCD
    lea  rdi, [rel nk_t_lkick]
    call nk_kick
    or   r12d, eax
.a6:test r14d, 64
    jz   .x
    cmp  dword [rbx + F_RKC], 0
    jne  .x
    cmp  dword [rbx + F_LKT], 0
    jne  .x
    mov  dword [rbx + F_RKT], NK_KDUR
    mov  dword [rbx + F_RKC], NK_KCD
    lea  rdi, [rel nk_t_rkick]
    call nk_kick
    or   r12d, eax
.x: mov  eax, r12d
    pop  r14
    pop  r12
    ret

nk_punch:                                ; r13 = opponent, rsi = its guard on that side → eax clean
    push rbx
    mov  rbx, r13
    cmp  dword [rsi], NK_GUARD
    jb   .clean
    sub  dword [rsi], NK_GCHIP
    jns  .b
    mov  dword [rsi], 0
.b: mov  eax, NK_BDMG
    call nk_hurt
    lea  rsi, [rel nk_t_block]
    mov  al, C_BLOCK
    mov  ecx, 45
    call nk_say
    lea  rsi, [rel sd_pblock]
    mov  dl, 1
    call nk_snd
    xor  eax, eax
    pop  rbx
    ret
.clean:
    mov  eax, NK_PDMG
    call nk_hurt
    mov  dword [rbx + F_FLASH], 8
    lea  rsi, [rel nk_t_punch]
    mov  al, C_HIT
    mov  ecx, 45
    call nk_say
    lea  rsi, [rel sd_phit]
    mov  dl, 1
    call nk_snd
    mov  eax, 1
    pop  rbx
    ret

nk_kick:                                 ; r13 = opponent, rdi = the clean callout → eax clean
    push rbx
    mov  rbx, r13
    cmp  dword [rbx + F_MP], NK_CHECK    ; the march checks either leg
    jb   .clean
    sub  dword [rbx + F_MP], NK_KCHIP
    jns  .b
    mov  dword [rbx + F_MP], 0
.b: mov  eax, NK_BDMG
    call nk_hurt
    lea  rsi, [rel nk_t_check]
    mov  al, C_BLOCK
    mov  ecx, 45
    call nk_say
    lea  rsi, [rel sd_kblock]
    mov  dl, 1
    call nk_snd
    xor  eax, eax
    pop  rbx
    ret
.clean:
    mov  eax, NK_KDMG
    call nk_hurt
    mov  dword [rbx + F_FLASH], 8
    mov  rsi, rdi
    mov  al, C_KICK
    mov  ecx, 45
    call nk_say
    lea  rsi, [rel sd_khit]
    mov  dl, 1
    call nk_snd
    mov  eax, 1
    pop  rbx
    ret

; ── sound: the PC speaker, one voice, a sound is a list of pieces ──────────
; a piece: dw f0, dw df, db frames, db mode (0 sweep f0+df*i, 1 f0/df in
; turn, 2 noise f0..f0+df, 3 quiet); frames 0 ends the sound
nk_snd:                                  ; rsi = sound, dl = 1 over the crowd
    cmp  byte [rel nk_sndon], 0
    je   .x
    cmp  qword [rel nk_sseg], 0
    je   .go
    cmp  dl, [rel nk_sprio]
    jb   .x
.go:mov  [rel nk_sseg], rsi
    mov  dword [rel nk_si], 0
    mov  [rel nk_sprio], dl
.x: ret

nk_snd_tick:
    mov  rsi, [rel nk_sseg]
    test rsi, rsi
    jz   nk_spk_off
    movzx ecx, byte [rsi + 4]
    test ecx, ecx
    jz   .end
    mov  edx, [rel nk_si]
    movzx eax, word [rsi]
    movsx r8d, word [rsi + 2]
    movzx r9d, byte [rsi + 5]
    cmp  r9d, 3
    je   .q
    cmp  r9d, 1
    je   .alt
    cmp  r9d, 2
    je   .noise
    imul r8d, edx
    add  eax, r8d
    jmp  .play
.alt:test edx, 1
    jz   .play
    mov  eax, r8d
    jmp  .play
.noise:
    push rax
    call nk_rnd
    and  eax, r8d
    pop  rcx
    add  eax, ecx
    jmp  .play
.q: xor  eax, eax
.play:
    call nk_spk
    inc  dword [rel nk_si]
    mov  rsi, [rel nk_sseg]
    movzx ecx, byte [rsi + 4]
    cmp  [rel nk_si], ecx
    jb   .x
    add  qword [rel nk_sseg], 6
    mov  dword [rel nk_si], 0
.x: ret
.end:
    mov  qword [rel nk_sseg], 0
    jmp  nk_spk_off

nk_spk:                                  ; eax = Hz (0: quiet)
    test eax, eax
    jz   nk_spk_off
    mov  ecx, eax
    mov  eax, 1193182
    call nk_udiv
    push rax
    mov  al, 0xB6                        ; channel 2, square wave
    HWOUT 0x43, al
    pop  rax
    push rax
    HWOUT 0x42, al
    pop  rax
    mov  al, ah
    HWOUT 0x42, al
    push rbx
    mov  bl, [rel hw_who]                ; port 0x61 is in the keyboard's claim: as the face
    mov  byte [rel hw_who], HW_FACE
    HWIN al, 0x61
    or   al, 3
    HWOUT 0x61, al
    mov  [rel hw_who], bl
    pop  rbx
    ret
nk_spk_off:
    push rbx
    mov  bl, [rel hw_who]
    mov  byte [rel hw_who], HW_FACE
    HWIN al, 0x61
    and  al, 0xFC
    HWOUT 0x61, al
    mov  [rel hw_who], bl
    pop  rbx
    ret

; nk_udiv: eax / ecx → eax, by shifts and subtraction. ecx = 0 is the zero
; state: the answer is 0 (here: no tone).
nk_udiv:
    test ecx, ecx
    jz   .z
    push rdx
    push r8
    xor  edx, edx                        ; remainder
    mov  r8d, 32
.l: shl  eax, 1
    rcl  edx, 1
    cmp  edx, ecx
    jb   .n
    sub  edx, ecx
    or   eax, 1
.n: dec  r8d
    jnz  .l
    pop  r8
    pop  rdx
    ret
.z: xor  eax, eax
    ret

nk_rnd:                                  ; → eax (xorshift)
    mov  eax, [rel nk_rand]
    mov  ecx, eax
    shl  ecx, 13
    xor  eax, ecx
    mov  ecx, eax
    shr  ecx, 17
    xor  eax, ecx
    mov  ecx, eax
    shl  ecx, 5
    xor  eax, ecx
    mov  [rel nk_rand], eax
    ret

; ── the screen: its colours, blink off, no cursor, then back ───────────────
nk_vga_on:
    push rbx
    lea  rsi, [rel nk_dacs]              ; the console's 16 colours kept
    lea  rdi, [rel nk_dsave]
    xor  ebx, ebx
.s: movzx eax, byte [rsi + rbx]
    HWOUT 0x3C7, al
    HWIN al, 0x3C9
    stosb
    HWIN al, 0x3C9
    stosb
    HWIN al, 0x3C9
    stosb
    inc  ebx
    cmp  ebx, 16
    jb   .s
    lea  rsi, [rel nk_pal]
    call nk_dac
    HWIN al, 0x3DA                       ; attribute mode: blink off
    mov  al, 0x30
    HWOUT 0x3C0, al
    HWIN al, 0x3C1
    mov  [rel nk_amode], al
    and  al, 0xF7
    HWOUT 0x3C0, al
    mov  al, 0x0A                        ; the cursor hidden
    HWOUT 0x3D4, al
    HWIN al, 0x3D5
    mov  [rel nk_curs], al
    or   al, 0x20
    HWOUT 0x3D5, al
    pop  rbx
    ret

nk_vga_off:
    push rbx
    lea  rsi, [rel nk_dsave]
    call nk_dac
    HWIN al, 0x3DA
    mov  al, 0x30
    HWOUT 0x3C0, al
    mov  al, [rel nk_amode]
    HWOUT 0x3C0, al
    mov  al, 0x0A
    HWOUT 0x3D4, al
    mov  al, [rel nk_curs]
    HWOUT 0x3D5, al
    mov  edi, 0xB8000                    ; the console gets a clear screen
    mov  ecx, 80 * 25
    mov  ax, 0x0720
    rep  stosw
    pop  rbx
    ret

nk_dac:                                  ; rsi = 16 x (r, g, b), 6 bits each
    push rbx
    xor  ebx, ebx
.l: lea  rax, [rel nk_dacs]
    movzx eax, byte [rax + rbx]
    HWOUT 0x3C8, al
    lodsb
    HWOUT 0x3C9, al
    lodsb
    HWOUT 0x3C9, al
    lodsb
    HWOUT 0x3C9, al
    inc  ebx
    cmp  ebx, 16
    jb   .l
    pop  rbx
    ret

; ── drawing: pixels of the arena ───────────────────────────────────────────
nk_pset:                                 ; ecx = x, edx = y, al = colour
    cmp  ecx, NK_W
    jae  .x
    cmp  edx, NK_H
    jae  .x
    push rdi
    imul edi, edx, NK_W
    add  edi, ecx
    lea  r11, [rel nk_pix]
    mov  [r11 + rdi], al
    pop  rdi
.x: ret

; nk_line: r8d,r9d → r10d,r11d... kept in nk_ln (x0, y0, x1, y1), al = colour
nk_line:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  bl, al
    mov  r12d, [rel nk_ln]               ; x
    mov  r13d, [rel nk_ln + 4]           ; y
    mov  eax, [rel nk_ln + 8]
    sub  eax, r12d
    mov  r14d, 1                         ; sx
    jns  .a
    neg  eax
    neg  r14d
.a: mov  [rel nk_ldx], eax
    mov  eax, [rel nk_ln + 12]
    sub  eax, r13d
    mov  r15d, 1                         ; sy
    jns  .b
    neg  eax
    neg  r15d
.b: neg  eax
    mov  [rel nk_ldy], eax               ; -|dy|
    add  eax, [rel nk_ldx]
    mov  [rel nk_lerr], eax
.l: mov  ecx, r12d
    mov  edx, r13d
    mov  al, bl
    call nk_pset
    cmp  r12d, [rel nk_ln + 8]
    jne  .s
    cmp  r13d, [rel nk_ln + 12]
    je   .x
.s: mov  eax, [rel nk_lerr]
    add  eax, eax
    cmp  eax, [rel nk_ldy]
    jl   .y
    mov  ecx, [rel nk_ldy]
    add  [rel nk_lerr], ecx
    add  r12d, r14d
.y: cmp  eax, [rel nk_ldx]
    jg   .l
    mov  ecx, [rel nk_ldx]
    add  [rel nk_lerr], ecx
    add  r13d, r15d
    jmp  .l
.x: pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

%macro NKLINE 5                          ; x0, y0, x1, y1, colour (registers or numbers)
    mov  dword [rel nk_ln], %1
    mov  dword [rel nk_ln + 4], %2
    mov  dword [rel nk_ln + 8], %3
    mov  dword [rel nk_ln + 12], %4
    mov  al, %5
    call nk_line
%endmacro

nk_rect:                                 ; ecx = x, edx = y, r8d = w, r9d = h, al = colour
    push rbx
    push r12
    mov  ebx, r9d
.r: test ebx, ebx
    jz   .x
    push rcx
    mov  r12d, r8d
.c: test r12d, r12d
    jz   .cn
    call nk_pset
    inc  ecx
    dec  r12d
    jmp  .c
.cn:pop  rcx
    inc  edx
    dec  ebx
    jmp  .r
.x: pop  r12
    pop  rbx
    ret

nk_disc:                                 ; ecx = x, edx = y (centre), al = colour: radius 2
    push rcx
    push rdx
    sub  edx, 2
    dec  ecx
    mov  r8d, 3
    mov  r9d, 1
    call nk_rect
    pop  rdx
    pop  rcx
    push rcx
    push rdx
    dec  edx
    sub  ecx, 2
    mov  r8d, 5
    mov  r9d, 3
    call nk_rect
    pop  rdx
    pop  rcx
    push rcx
    push rdx
    add  edx, 2
    dec  ecx
    mov  r8d, 3
    mov  r9d, 1
    call nk_rect
    pop  rdx
    pop  rcx
    ret

nk_sin:                                  ; eax = phase (64 x 256 a turn) → eax = sin x 256
    shr  eax, 8
    and  eax, 63
    lea  rcx, [rel nk_sintab]
    movsx eax, word [rcx + rax*2]
    ret

; ── the frame on the screen ─────────────────────────────────────────────────
nk_draw:
    push rbx
    push r12
    push r13
    push r14
    push r15
    lea  rdi, [rel nk_pix]               ; white arena
    mov  ecx, NK_W * NK_H
    mov  al, C_WHITE
    rep  stosb
    call nk_crowd
    mov  ecx, 11                         ; the red rope, floor and posts
    mov  edx, 22
    mov  r8d, 59
    mov  r9d, 1
    mov  al, C_RED
    call nk_rect
    mov  ecx, 11
    mov  edx, 29
    mov  r8d, 59
    mov  r9d, 1
    mov  al, C_RED
    call nk_rect
    mov  ecx, 11
    mov  edx, 20
    mov  r8d, 1
    mov  r9d, 12
    mov  al, C_RED
    call nk_rect
    mov  ecx, 69
    mov  edx, 20
    mov  r8d, 1
    mov  r9d, 12
    mov  al, C_RED
    call nk_rect
    mov  ecx, 10
    mov  edx, 19
    mov  r8d, 3
    mov  r9d, 1
    mov  al, C_RED
    call nk_rect
    mov  ecx, 68
    mov  edx, 19
    mov  r8d, 3
    mov  r9d, 1
    mov  al, C_RED
    call nk_rect
    lea  rbx, [rel nk_f1]
    call nk_fflags
    call nk_fighter
    lea  rbx, [rel nk_f2]
    call nk_fflags
    call nk_fighter
    ; the arena into the text page, two pixels a cell
    lea  rsi, [rel nk_pix]
    lea  rdi, [rel nk_scr + 7 * 160]
    xor  r12d, r12d
.pr:xor  ecx, ecx
.pc:movzx eax, byte [rsi + rcx]          ; top
    movzx edx, byte [rsi + rcx + NK_W]   ; bottom
    shl  edx, 4
    or   eax, edx
    shl  eax, 8
    mov  al, 0xDF
    mov  [rdi + rcx*2], ax
    inc  ecx
    cmp  ecx, NK_W
    jb   .pc
    add  rsi, NK_W * 2
    add  rdi, 160
    inc  r12d
    cmp  r12d, NK_H / 2
    jb   .pr
    ; the HUDs, the round, the callouts, the banners
    lea  rdi, [rel nk_scr]
    mov  ecx, 80 * 7
    mov  ax, 0xF020
    rep  stosw
    lea  rdi, [rel nk_scr + 24 * 160]
    mov  ecx, 80
    rep  stosw
    lea  rbx, [rel nk_f1]
    mov  r12d, 1
    call nk_hud
    lea  rbx, [rel nk_f2]
    mov  r12d, 41
    call nk_hud
    call nk_foot
    lea  rbx, [rel nk_f1]
    call nk_callout
    lea  rbx, [rel nk_f2]
    call nk_callout
    call nk_overlay
    lea  rsi, [rel nk_scr]               ; the whole page at once
    mov  edi, 0xB8000
    mov  ecx, 80 * 25 / 4
    rep  movsq
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

nk_fflags:                               ; rbx = fighter → r15d: 1 clinch, 2 celebrating
    xor  r15d, r15d
    cmp  dword [rel nk_state], S_FIGHT
    jne  .c
    cmp  byte [rel nk_clinch], 0
    je   .x
    or   r15d, 1
    ret
.c: cmp  dword [rel nk_state], S_ROUND
    jne  .m
    cmp  rbx, [rel nk_rwin]
    jne  .x
    or   r15d, 2
    ret
.m: cmp  dword [rel nk_state], S_MATCH
    jne  .x
    cmp  rbx, [rel nk_mwin]
    jne  .x
    or   r15d, 2
.x: ret

; the crowd: three rows of kids, arms up and jumping when it cheers
nk_crowd:
    push rbx
    push r12
    push r13
    push r14
    xor  r14d, r14d                      ; excited?
    cmp  dword [rel nk_cheer], 0
    jne  .e
    cmp  dword [rel nk_state], S_ROUND
    jb   .ne
.e: mov  r14d, 1
.ne:xor  r12d, r12d                      ; row
.r: xor  r13d, r13d                      ; kid
.k: lea  ecx, [r13 + r13*4]              ; x = 13 + 5i (+ 2 on the middle row)
    add  ecx, 13
    test r12d, 1
    jz   .k0
    add  ecx, 2
.k0:imul edx, r12d, 3                    ; head row 9, 12, 15
    add  edx, 9
    test r14d, r14d
    jz   .k1
    mov  eax, [rel nk_frame]
    shr  eax, 2
    add  eax, r13d
    add  eax, r12d
    test eax, 1
    jz   .k1
    dec  edx                             ; a jump
.k1:mov  [rel nk_kx], ecx
    mov  [rel nk_ky], edx
    lea  eax, [r13 + r12*2]              ; hair and shirt colours
    and  eax, 7
    lea  rbx, [rel nk_hairs]
    mov  bl, [rbx + rax]
    lea  rsi, [rel nk_shirts]
    lea  eax, [r12 + r12*2]
    add  eax, r13d
    and  eax, 7
    mov  bh, [rsi + rax]
    mov  ecx, [rel nk_kx]
    mov  edx, [rel nk_ky]
    dec  edx
    mov  r8d, 2
    mov  r9d, 1
    mov  al, bl
    call nk_rect                         ; hair
    mov  ecx, [rel nk_kx]
    mov  edx, [rel nk_ky]
    mov  r8d, 2
    mov  r9d, 2
    mov  al, C_PEACH
    call nk_rect                         ; face
    mov  ecx, [rel nk_kx]
    mov  edx, [rel nk_ky]
    add  edx, 2
    mov  r8d, 2
    mov  r9d, 3
    mov  al, bh
    call nk_rect                         ; shirt
    mov  ecx, [rel nk_kx]                ; arms: up (hands) when it cheers
    dec  ecx
    mov  edx, [rel nk_ky]
    test r14d, r14d
    jz   .dn
    mov  al, C_PEACH
    call nk_pset
    add  ecx, 3
    call nk_pset
    inc  edx
    mov  al, bh
    call nk_pset
    sub  ecx, 3
    call nk_pset
    jmp  .kn
.dn:add  edx, 3
    mov  al, bh
    call nk_pset
    add  ecx, 3
    call nk_pset
.kn:inc  r13d
    cmp  r13d, 11
    jb   .k
    inc  r12d
    cmp  r12d, 3
    jb   .r
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; nk_fighter: rbx = fighter, r15d = flags (1 clinch, 2 celebrating)
nk_fighter:
    push r12
    push r13
    push r14
    mov  eax, [rbx + F_X]                ; cx: units x 16 → pixels (x 0.08)
    imul eax, eax, 328
    sar  eax, 16
    mov  [rel nk_cx], eax
    mov  r12d, eax
    mov  r13d, [rbx + F_FACE]            ; f
    cmp  dword [rbx + F_GND], 0
    jne  .grounded
    xor  r14d, r14d                      ; bounce of the march
    test r15d, 1
    jnz  .b0
    cmp  dword [rbx + F_MP], 800
    jbe  .b0
    mov  eax, [rbx + F_MPH]
    call nk_sin
    test eax, eax
    jns  .ba
    neg  eax
.ba:imul eax, [rbx + F_MP]
    cmp  eax, 2133333
    jb   .b0
    mov  r14d, 1
.b0:mov  eax, 6                          ; torso top / bottom
    sub  eax, r14d
    mov  [rel nk_tt], eax
    add  eax, 12
    mov  [rel nk_tb], eax
    mov  eax, r12d                       ; head
    mov  ecx, [rel nk_tt]
    sub  ecx, 3
    test r15d, 1
    jz   .h0
    lea  eax, [r12 + r13*2]
    mov  ecx, [rel nk_tt]
    add  ecx, 2
.h0:mov  [rel nk_hx], eax
    mov  [rel nk_hy], ecx
    ; legs: rear, then lead
    mov  ecx, r12d
    sub  ecx, r13d
    mov  [rel nk_rhx], ecx
    lea  ecx, [r12 + r13]
    mov  [rel nk_lhx], ecx
    xor  eax, eax
    xor  ecx, ecx
    test r15d, 1
    jnz  .k0
    mov  eax, [rbx + F_LKT]              ; left / right kicking
    mov  ecx, [rbx + F_RKT]
.k0:cmp  r13d, 1
    je   .k1
    xchg eax, ecx
.k1:mov  [rel nk_rk], eax                ; rear kicking, lead kicking
    mov  [rel nk_lk], ecx
    mov  dword [rel nk_rl], 0            ; lifts of the march
    mov  dword [rel nk_ll], 0
    test r15d, 1
    jnz  .m0
    or   eax, ecx
    jnz  .m0
    cmp  dword [rbx + F_MP], 800
    jbe  .m0
    mov  eax, [rbx + F_MPH]
    cmp  dword [rbx + F_MSTEP], 0
    je   .m1
    add  eax, 32 * 256
.m1:call nk_sin
    imul eax, [rbx + F_MP]
    sar  eax, 8
    test eax, eax
    js   .m2
    mov  [rel nk_ll], eax
    jmp  .m0
.m2:neg  eax
    mov  [rel nk_rl], eax
.m0:mov  ecx, [rel nk_rhx]
    mov  eax, [rel nk_rk]
    mov  edx, [rel nk_rl]
    call nk_leg
    mov  ecx, [rel nk_lhx]
    mov  eax, [rel nk_lk]
    mov  edx, [rel nk_ll]
    call nk_leg
    ; torso, belt and its knot
    lea  ecx, [r12 - 1]
    mov  edx, [rel nk_tt]
    mov  r8d, 3
    mov  r9d, 12
    mov  al, C_NINJA
    call nk_rect
    lea  ecx, [r12 - 1]
    mov  edx, [rel nk_tt]
    add  edx, 8
    mov  r8d, 3
    mov  r9d, 1
    mov  al, C_BLACK
    call nk_rect
    mov  ecx, r12d
    mov  edx, [rel nk_tt]
    add  edx, 7
    mov  al, C_BLACK
    call nk_pset
    call nk_head
    call nk_arms
    pop  r14
    pop  r13
    pop  r12
    ret
.grounded:                               ; on the mat, away from the other
    mov  eax, r13d
    neg  eax                             ; away
    mov  [rel nk_away], eax
    lea  ecx, [rax*2 + rax]
    add  ecx, r12d                       ; hip
    mov  [rel nk_hip], ecx
    lea  r8d, [rcx + r13*8]              ; legs toward the other, row 27
    NKLINE ecx, 27, r8d, 27, C_NINJA
    mov  ecx, [rel nk_hip]
    lea  ecx, [rcx + r13*8]
    add  ecx, r13d
    mov  edx, 26
    mov  al, C_PEACH
    call nk_pset
    inc  edx
    call nk_pset
    mov  ecx, [rel nk_hip]               ; torso, rows 25..27
    mov  eax, [rel nk_away]
    lea  edx, [rax*8 + rax]
    add  edx, ecx
    NKLINE ecx, 25, edx, 25, C_NINJA
    mov  ecx, [rel nk_hip]
    mov  eax, [rel nk_away]
    lea  edx, [rax*8 + rax]
    add  edx, ecx
    NKLINE ecx, 26, edx, 26, C_NINJA
    mov  ecx, [rel nk_hip]
    mov  eax, [rel nk_away]
    lea  edx, [rax*8 + rax]
    add  edx, ecx
    NKLINE ecx, 27, edx, 27, C_NINJA
    mov  ecx, [rel nk_hip]               ; belt
    mov  eax, [rel nk_away]
    lea  ecx, [rcx + rax*4]
    NKLINE ecx, 25, ecx, 27, C_BLACK
    mov  ecx, [rel nk_hip]               ; head and its band
    mov  eax, [rel nk_away]
    lea  edx, [rax*8 + rax]
    lea  ecx, [rcx + rdx + 2]
    cmp  eax, 0
    jg   .g1
    sub  ecx, 4
.g1:mov  [rel nk_hx], ecx
    mov  edx, 26
    mov  al, C_PEACH
    cmp  dword [rbx + F_FLASH], 0
    je   .g2
    mov  al, C_HIT
.g2:call nk_disc
    mov  ecx, [rel nk_hx]
    NKLINE ecx, 24, ecx, 28, C_BLACK
    pop  r14
    pop  r13
    pop  r12
    ret

; nk_leg: ecx = hip x, eax = kicking, edx = lift (0..10000); r13d = f
nk_leg:
    push r12
    mov  r12d, ecx
    test eax, eax
    jnz  .kick
    cmp  edx, 2200
    ja   .march
    imul edx, edx, 26                    ; standing, the foot lifted up to 4
    shr  edx, 16
    mov  eax, 28
    sub  eax, edx
    mov  [rel nk_ky], eax
    mov  ecx, [rel nk_tb]
    NKLINE r12d, ecx, r12d, eax, C_NINJA
    mov  ecx, r12d
    mov  edx, [rel nk_ky]
    inc  edx
    mov  al, C_PEACH
    call nk_pset
    add  ecx, r13d
    call nk_pset
    pop  r12
    ret
.kick:                                   ; hip, knee forward, the foot out
    mov  ecx, [rel nk_tb]
    lea  r8d, [r12 + r13*4]
    lea  r9d, [rcx + 4]
    NKLINE r12d, ecx, r8d, r9d, C_NINJA
    mov  ecx, [rel nk_tb]
    lea  r8d, [r12 + r13*4]
    lea  r9d, [rcx + 4]
    lea  r10d, [r13*2 + r13]
    lea  r10d, [r12 + r10*2]
    lea  r11d, [rcx + 5]
    NKLINE r8d, r9d, r10d, r11d, C_NINJA
    lea  ecx, [r13*2 + r13]
    lea  ecx, [r12 + rcx*2]
    add  ecx, r13d
    mov  edx, [rel nk_tb]
    add  edx, 5
    mov  al, C_PEACH
    call nk_pset
    pop  r12
    ret
.march:                                  ; the checking knee up
    imul edx, edx, 13
    shr  edx, 16                         ; 0..2
    mov  ecx, [rel nk_tb]
    lea  r9d, [rcx + 4]
    sub  r9d, edx
    lea  r8d, [r12 + r13*2]
    mov  [rel nk_kx], r8d
    mov  [rel nk_ky], r9d
    NKLINE r12d, ecx, r8d, r9d, C_NINJA
    mov  r8d, [rel nk_kx]
    mov  r9d, [rel nk_ky]
    lea  r11d, [r9 + 4]
    NKLINE r8d, r9d, r8d, r11d, C_NINJA
    mov  ecx, [rel nk_kx]
    add  ecx, r13d
    mov  edx, [rel nk_ky]
    add  edx, 4
    mov  al, C_PEACH
    call nk_pset
    pop  r12
    ret

nk_head:                                 ; rbx, r13d = f; nk_hx / nk_hy
    mov  ecx, [rel nk_hx]
    mov  edx, [rel nk_hy]
    mov  al, C_PEACH
    cmp  dword [rbx + F_FLASH], 0
    je   .h
    mov  al, C_HIT
.h: call nk_disc
    mov  ecx, [rel nk_hx]                ; its eye
    add  ecx, r13d
    mov  edx, [rel nk_hy]
    mov  al, C_RED
    call nk_pset
    mov  ecx, [rel nk_hx]                ; the headband, the knot behind
    sub  ecx, 2
    mov  edx, [rel nk_hy]
    dec  edx
    mov  r8d, 5
    mov  r9d, 1
    mov  al, C_BLACK
    call nk_rect
    mov  ecx, [rel nk_hx]
    lea  eax, [r13*2 + r13]
    sub  ecx, eax
    mov  edx, [rel nk_hy]
    dec  edx
    mov  al, C_BLACK
    call nk_pset
    sub  ecx, r13d
    dec  edx
    call nk_pset
    add  edx, 2
    call nk_pset
    ret

nk_arms:                                 ; rbx, r12d = cx, r13d = f, r15d flags
    push r14
    mov  r14d, [rel nk_tt]
    test r15d, 2
    jnz  .cel
    test r15d, 1
    jnz  .cl
    ; guard: the hands between the waist and the face, by pressure
    mov  eax, [rbx + F_LPT]
    mov  edx, [rbx + F_LP]
    lea  ecx, [r14 + 2]                  ; shoulder y
    mov  r8d, 4                          ; reach
    mov  r9d, [rel nk_hy]
    call nk_arm
    mov  eax, [rbx + F_RPT]
    mov  edx, [rbx + F_RP]
    lea  ecx, [r14 + 3]
    mov  r8d, 5
    mov  r9d, [rel nk_hy]
    inc  r9d
    call nk_arm
    pop  r14
    ret
.cel:                                    ; both arms up
    lea  ecx, [r12 - 1]
    lea  edx, [r14 + 1]
    lea  r8d, [r12 - 2]
    lea  r9d, [r14 - 5]
    NKLINE ecx, edx, r8d, r9d, C_NINJA
    lea  ecx, [r12 + 1]
    lea  edx, [r14 + 1]
    lea  r8d, [r12 + 2]
    lea  r9d, [r14 - 5]
    NKLINE ecx, edx, r8d, r9d, C_NINJA
    lea  ecx, [r12 - 2]
    lea  edx, [r14 - 6]
    mov  al, C_PEACH
    call nk_pset
    add  ecx, 4
    call nk_pset
    pop  r14
    ret
.cl:                                     ; the clinch: both arms reach the other
    xor  eax, eax
    cmp  dword [rbx + F_LP], 5000
    jb   .c1
    inc  eax
.c1:lea  edx, [r14 + 2]
    sub  edx, eax
    mov  [rel nk_ky], edx
    lea  r8d, [r12 + r13*4]
    add  r8d, r13d
    lea  ecx, [r14 + 1]
    NKLINE r12d, ecx, r8d, edx, C_NINJA
    lea  ecx, [r12 + r13*4]
    add  ecx, r13d
    add  ecx, r13d
    mov  edx, [rel nk_ky]
    mov  al, C_PEACH
    call nk_pset
    xor  eax, eax
    cmp  dword [rbx + F_RP], 5000
    jb   .c2
    inc  eax
.c2:lea  edx, [r14 + 4]
    sub  edx, eax
    mov  [rel nk_ky], edx
    lea  r8d, [r12 + r13*4]
    add  r8d, r13d
    lea  ecx, [r14 + 3]
    NKLINE r12d, ecx, r8d, edx, C_NINJA
    lea  ecx, [r12 + r13*4]
    add  ecx, r13d
    add  ecx, r13d
    mov  edx, [rel nk_ky]
    mov  al, C_PEACH
    call nk_pset
    pop  r14
    ret

; nk_arm: eax = punching, edx = pressure, ecx = shoulder y, r8d = reach,
; r9d = face y; r12d = cx, r13d = f, r14d = torso top
nk_arm:
    push rbx
    push r15
    mov  [rel nk_ay], ecx
    test eax, eax
    jz   .guard
    imul eax, r13d, 11                   ; the punch, straight at the face
    add  eax, r12d
    mov  [rel nk_kx], eax
    mov  [rel nk_ky], r9d
    NKLINE r12d, ecx, eax, r9d, C_NINJA
    mov  ecx, [rel nk_kx]
    mov  edx, [rel nk_ky]
    mov  al, C_HIT
    call nk_pset
    add  ecx, r13d
    call nk_pset
    pop  r15
    pop  rbx
    ret
.guard:
    imul edx, edx, 72                    ; up to 11 rows from the waist
    shr  edx, 16
    lea  ebx, [r14 + 8]
    sub  ebx, edx                        ; hand y
    mov  eax, ebx                        ; elbow y: below the shoulder, by the hand
    sub  eax, r9d
    sar  eax, 1
    add  eax, ecx
    add  eax, 2
    imul r15d, r13d, 2
    add  r15d, r12d                      ; elbow x
    mov  [rel nk_kx], r15d
    mov  [rel nk_ky], eax
    NKLINE r12d, ecx, r15d, eax, C_NINJA
    mov  eax, r8d
    imul eax, r13d
    add  eax, r12d
    mov  [rel nk_ax], eax
    mov  r8d, [rel nk_kx]
    mov  r9d, [rel nk_ky]
    NKLINE r8d, r9d, eax, ebx, C_NINJA
    mov  ecx, [rel nk_ax]
    mov  edx, ebx
    mov  al, C_PEACH
    call nk_pset
    pop  r15
    pop  rbx
    ret

; ── text ────────────────────────────────────────────────────────────────────
; nk_txt: rsi = text, edx = row, ecx = col, ah = colours → into nk_scr
nk_txt:
    push rdi
    imul edi, edx, 80
    add  edi, ecx
    lea  r11, [rel nk_scr]
    lea  rdi, [r11 + rdi*2]
.l: lodsb
    test al, al
    jz   .x
    cmp  ecx, 80
    jae  .s
    stosw
.s: inc  ecx
    jmp  .l
.x: pop  rdi
    ret

nk_len:                                  ; rsi → ecx
    xor  ecx, ecx
.l: cmp  byte [rsi + rcx], 0
    je   .x
    inc  ecx
    jmp  .l
.x: ret

nk_ctr:                                  ; rsi = text, edx = row, ah: centred on the page
    push rax
    call nk_len
    shr  ecx, 1
    neg  ecx
    add  ecx, 40
    pop  rax
    jmp  nk_txt

; nk_dec: eax (0..9999) → decimal at rdi, by subtraction
nk_dec:
    push rbx
    push rcx
    xor  ebx, ebx                        ; a digit printed yet
    lea  rcx, [rel nk_pow]
.p: mov  edx, [rcx]
    test edx, edx
    jz   .x
    mov  r8b, '0'
.s: cmp  eax, edx
    jb   .d
    sub  eax, edx
    inc  r8b
    jmp  .s
.d: cmp  edx, 1
    je   .w
    test ebx, ebx
    jnz  .w
    cmp  r8b, '0'
    je   .n
.w: mov  [rdi], r8b
    inc  rdi
    mov  ebx, 1
.n: add  rcx, 4
    jmp  .p
.x: mov  byte [rdi], 0
    pop  rcx
    pop  rbx
    ret

nk_cat:                                  ; rsi → rdi (rdi left on the zero)
.l: lodsb
    mov  [rdi], al
    test al, al
    jz   .x
    inc  rdi
    jmp  .l
.x: ret

; nk_bar: edx = row, ecx = col, r8d = cells, r9d = cells filled, r10d = the
; threshold cell (-1 none), r11b = fill colour
nk_bar:
    push rbx
    imul edi, edx, 80
    add  edi, ecx
    lea  rsi, [rel nk_scr]
    lea  rdi, [rsi + rdi*2]
    xor  ebx, ebx
.l: cmp  ebx, r8d
    jae  .x
    mov  eax, (C_LGRAY | (C_WHITE << 4)) << 8 | 0xDB
    cmp  ebx, r9d
    jae  .t
    movzx eax, r11b
    or   al, C_WHITE << 4
    shl  eax, 8
    mov  al, 0xDB
.t: cmp  ebx, r10d
    jne  .w
    and  ah, 0x0F                        ; the threshold: a black line on it
    shl  ah, 4
    mov  al, 0xB3
.w: stosw
    inc  ebx
    jmp  .l
.x: pop  rbx
    ret

nk_pct:                                  ; eax = pressure → nk_tbuf "NN%"
    imul eax, eax, 655
    add  eax, 32768
    shr  eax, 16
    lea  rdi, [rel nk_tbuf]
    call nk_dec
    mov  word [rdi], '%'
    ret

; nk_hud: rbx = fighter, r12d = column
nk_hud:
    push r13
    lea  rdi, [rel nk_tbuf2]             ; "Name (hp/100)"
    lea  rsi, [rbx + F_NAME]
    call nk_cat
    mov  word [rdi], ' ('
    add  rdi, 2
    mov  eax, [rbx + F_HP]
    call nk_dec
    lea  rsi, [rel nk_t_hp]
    call nk_cat
    lea  rsi, [rel nk_tbuf2]
    xor  edx, edx
    mov  ecx, r12d
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_txt
    xor  r13d, r13d                      ; the stars: rounds won
.st:lea  ecx, [r12 + 34]
    add  ecx, r13d
    add  ecx, r13d
    xor  edx, edx
    lea  rsi, [rel nk_t_star]
    mov  ah, C_LGRAY | (C_WHITE << 4)
    cmp  r13d, [rbx + F_WINS]
    jae  .s1
    mov  ah, C_STAR | (C_WHITE << 4)
.s1:call nk_txt
    inc  r13d
    cmp  r13d, NK_WINS
    jb   .st
    mov  eax, [rbx + F_HP]               ; health
    imul r9d, eax, 24904
    add  r9d, 32768
    shr  r9d, 16
    mov  r11b, C_GOOD
    cmp  eax, 35
    jg   .h1
    mov  r11b, C_LOW
.h1:mov  edx, 1
    mov  ecx, r12d
    mov  r8d, 38
    mov  r10d, -1
    call nk_bar
    ; the two arms
    mov  rsi, [rbx + F_LAB]
    mov  eax, [rbx + F_LP]
    lea  rdi, [rel nk_t_larm]
    mov  ecx, r12d
    call .arm
    mov  rsi, [rbx + F_LAB]
    inc  rsi
    mov  eax, [rbx + F_RP]
    lea  rdi, [rel nk_t_rarm]
    lea  ecx, [r12 + 20]
    call .arm
    ; the march
    lea  rdi, [rel nk_tbuf2]
    lea  rsi, [rel nk_t_march]
    call nk_cat
    mov  rsi, [rbx + F_LAB]
    mov  al, [rsi + 2]
    mov  [rdi], al
    mov  dword [rdi + 1], ']: '
    add  rdi, 4
    push rdi
    mov  eax, [rbx + F_MP]
    call nk_pct
    pop  rdi
    lea  rsi, [rel nk_tbuf]
    call nk_cat
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 4
    mov  ecx, r12d
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_txt
    mov  eax, [rbx + F_MP]
    imul r9d, eax, 249
    add  r9d, 32768
    shr  r9d, 16
    mov  r11b, C_LOW
    cmp  eax, NK_CHECK
    jb   .m1
    mov  r11b, C_GOOD
.m1:mov  edx, 5
    mov  ecx, r12d
    mov  r8d, 38
    mov  r10d, 26
    call nk_bar
    ; the attacks' keys
    lea  rdi, [rel nk_tbuf2]
    mov  rsi, [rbx + F_LAB]
    lea  rdx, [rel nk_t_keys]
.kl:mov  al, [rdx]                       ; "Punch L[#] R[#] | Kick L[#] R[#] | Clinch [#]"
    inc  rdx
    cmp  al, '#'
    jne  .kc
    mov  al, [rsi + 3]
    inc  rsi
.kc:mov  [rdi], al
    inc  rdi
    test al, al
    jnz  .kl
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 6
    mov  ecx, r12d
    mov  ah, C_DGRAY | (C_WHITE << 4)
    call nk_txt
    pop  r13
    ret
.arm:                                    ; rdi = "L-Arm [", rsi = its key, eax, ecx = col
    push rcx
    push rax
    push rsi
    mov  rsi, rdi
    lea  rdi, [rel nk_tbuf2]
    call nk_cat
    pop  rsi
    mov  al, [rsi]
    mov  [rdi], al
    mov  dword [rdi + 1], ']: '
    add  rdi, 4
    pop  rax
    push rax
    push rdi
    call nk_pct
    pop  rdi
    lea  rsi, [rel nk_tbuf]
    call nk_cat
    pop  rax
    pop  rcx
    push rcx
    push rax
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 2
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_txt
    pop  rax
    pop  rcx
    imul r9d, eax, 118
    add  r9d, 32768
    shr  r9d, 16
    mov  r11b, C_LOW
    cmp  eax, NK_GUARD
    jb   .a1
    mov  r11b, C_GOOD
.a1:mov  edx, 3
    mov  r8d, 18
    mov  r10d, 13
    jmp  nk_bar

nk_foot:                                 ; row 24: sound, the round, leaving
    lea  rdi, [rel nk_tbuf2]
    lea  rsi, [rel nk_t_round]
    call nk_cat
    mov  eax, [rel nk_round]
    call nk_dec
    lea  rsi, [rel nk_t_bo3]
    call nk_cat
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 24
    mov  ah, C_RED | (C_WHITE << 4)
    call nk_ctr
    lea  rsi, [rel nk_t_snd1]
    cmp  byte [rel nk_sndon], 0
    jne  .s
    lea  rsi, [rel nk_t_snd0]
.s: mov  edx, 24
    mov  ecx, 1
    mov  ah, C_DGRAY | (C_WHITE << 4)
    call nk_txt
    lea  rsi, [rel nk_t_esc]
    mov  edx, 24
    mov  ecx, 66
    mov  ah, C_DGRAY | (C_WHITE << 4)
    jmp  nk_txt

nk_callout:                              ; rbx = fighter: its words over its head
    cmp  dword [rbx + F_STT], 0
    je   .x
    mov  rsi, [rbx + F_MSG]
    test rsi, rsi
    jz   .x
    call nk_len
    mov  eax, [rbx + F_X]                ; Nik's ends over his head, NoNo's starts there:
    imul eax, eax, 328                   ; close together, the two never overlap
    sar  eax, 16
    cmp  dword [rbx + F_FACE], 0
    jl   .c2
    add  eax, 3
    sub  eax, ecx
    jns  .c0
    xor  eax, eax
    jmp  .c0
.c2:sub  eax, 3
.c0:mov  ecx, eax
    mov  edx, 7
    cmp  dword [rbx + F_GND], 0
    je   .c1
    mov  edx, 17
.c1:mov  eax, [rbx + F_STC]
    mov  ah, al
    or   ah, C_WHITE << 4
    mov  rsi, [rbx + F_MSG]
    jmp  nk_txt
.x: ret

; a box in the middle of the arena: rows 10..14
nk_box:                                  ; al = border colour
    push rbx
    mov  bl, al
    mov  edx, 10
.r: imul edi, edx, 80
    add  edi, 14
    lea  rsi, [rel nk_scr]
    lea  rdi, [rsi + rdi*2]
    mov  ecx, 52
.c: mov  ax, 0x0020
    mov  ah, bl
    shl  ah, 4                           ; the border
    cmp  edx, 10
    je   .w
    cmp  edx, 14
    je   .w
    cmp  ecx, 52
    je   .w
    cmp  ecx, 1
    je   .w
    mov  ah, C_WHITE << 4
.w: stosw
    loop .c
    inc  edx
    cmp  edx, 15
    jb   .r
    pop  rbx
    ret

nk_overlay:
    push rbx
    mov  eax, [rel nk_state]
    cmp  eax, S_INTRO
    jne  .f
    mov  al, C_BLACK                     ; "ROUND n" / "FINAL ROUND", then "FIGHT!"
    cmp  dword [rel nk_stt], 33
    jg   .i1
    mov  al, C_GOOD
.i1:call nk_box
    cmp  dword [rel nk_stt], 33
    jg   .i2
    lea  rsi, [rel nk_t_fight]
    mov  edx, 11
    mov  ah, C_GOOD | (C_WHITE << 4)
    call nk_ctr
    lea  rsi, [rel nk_t_ding]
    mov  edx, 13
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_ctr
    jmp  .x
.i2:lea  rdi, [rel nk_tbuf2]
    lea  rsi, [rel nk_t_final]
    cmp  dword [rel nk_f1 + F_WINS], 1
    jne  .i3
    cmp  dword [rel nk_f2 + F_WINS], 1
    je   .i4
.i3:lea  rsi, [rel nk_t_round]
    call nk_cat
    mov  eax, [rel nk_round]
    call nk_dec
    lea  rsi, [rel nk_tbuf2]
.i4:mov  edx, 11
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_ctr
    lea  rsi, [rel nk_t_ready]
    mov  edx, 13
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_ctr
    jmp  .x
.f: cmp  eax, S_FIGHT
    jne  .r
    cmp  byte [rel nk_clinch], 0
    je   .x
    mov  al, C_CLINCH                    ; the clinch's tug of war
    call nk_box
    lea  rsi, [rel nk_t_pump]
    mov  edx, 11
    mov  ah, C_CLINCH | (C_WHITE << 4)
    test dword [rel nk_frame], 8
    jz   .c1
    mov  ah, C_HIT | (C_WHITE << 4)
.c1:call nk_ctr
    lea  rdi, [rel nk_tbuf2]
    lea  rsi, [rel nk_f1 + F_NAME]
    call nk_cat
    lea  rsi, [rel nk_t_tug1]
    call nk_cat
    lea  rsi, [rel nk_f2 + F_NAME]
    call nk_cat
    lea  rsi, [rel nk_t_tug2]
    call nk_cat
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 12
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_ctr
    mov  eax, [rel nk_tug]               ; the bar, 40 cells, the marker
    imul eax, eax, 131
    sar  eax, 16
    add  eax, 20
    mov  r9d, eax
    mov  edx, 13
    mov  ecx, 20
    mov  r8d, 40
    mov  r10d, eax
    mov  r11b, C_NINJA
    call nk_bar
    imul edi, edx, 80                    ; right of the marker: gold
    add  edi, 20
    lea  rsi, [rel nk_scr]
    lea  rdi, [rsi + rdi*2]
    lea  ecx, [r9 + 1]
.g: cmp  ecx, 40
    jae  .x
    mov  word [rdi + rcx*2], 0xDB | ((C_KICK | (C_WHITE << 4)) << 8)
    inc  ecx
    jmp  .g
.r: cmp  eax, S_ROUND
    jne  .m
    mov  al, C_KICK
    call nk_box
    lea  rdi, [rel nk_tbuf2]
    lea  rsi, [rel nk_t_ko]
    call nk_cat
    mov  rbx, [rel nk_rwin]
    lea  rsi, [rbx + F_NAME]
    call nk_cat
    lea  rsi, [rel nk_t_wr]
    call nk_cat
    mov  eax, [rel nk_round]
    call nk_dec
    mov  word [rdi], '!'
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 12
    mov  ah, C_KICK | (C_WHITE << 4)
    call nk_ctr
    jmp  .x
.m: mov  al, C_RED                       ; the match
    call nk_box
    lea  rdi, [rel nk_tbuf2]
    mov  rbx, [rel nk_mwin]
    lea  rsi, [rbx + F_NAME]
    call nk_cat
    lea  rsi, [rel nk_t_wm]
    call nk_cat
    lea  rsi, [rel nk_tbuf2]
    mov  edx, 11
    mov  ah, C_RED | (C_WHITE << 4)
    call nk_ctr
    lea  rsi, [rel nk_t_space]
    mov  edx, 13
    mov  ah, C_BLACK | (C_WHITE << 4)
    call nk_ctr
.x: pop  rbx
    ret

; ── its data ────────────────────────────────────────────────────────────────
nk_k1:      db 0x1E, 0x21, 0x1F, 0x10, 0x13, 0x2C, 0x2F, 0x20   ; A F S Q R Z V D
nk_k2:      db 0x24, 0x27, 0x26, 0x16, 0x19, 0x31, 0x35, 0x25   ; J ; L U P N / K
nk_l1:      db "AFSQRZVD"
nk_l2:      db "J;LUPN/K"
nk_n1:      db "Nik",0
nk_n2:      db "NoNo",0
nk_dacs:    db 0, 1, 2, 3, 4, 5, 20, 7, 56, 57, 58, 59, 60, 61, 62, 63
nk_pal:     db 0x14>>2,0x14>>2,0x14>>2, 0x4a>>2,0x6b>>2,0x53>>2, 0xee>>2,0xb4>>2,0x94>>2
            db 0xcd>>2,0x4b>>2,0x41>>2, 0x32>>2,0xb4>>2,0x5a>>2, 0xd2>>2,0x46>>2,0x3c>>2
            db 0xff>>2,0x5f>>2,0x4b>>2, 0xe6>>2,0xe6>>2,0xe6>>2, 0x3c>>2,0x3c>>2,0x3c>>2
            db 0x50>>2,0xaa>>2,0xff>>2, 0xd7>>2,0x8c>>2,0x1e>>2, 0xf5>>2,0xc3>>2,0x23>>2
            db 0x82>>2,0x46>>2,0xbe>>2, 0x3a>>2,0x6f>>2,0xc4>>2, 0x7a>>2,0x4a>>2,0x28>>2
            db 0xff>>2,0xff>>2,0xff>>2
nk_shirts:  db C_RED, C_BLUE, C_STAR, C_GOOD, C_CLINCH, C_KICK, C_BLOCK, C_LOW
nk_hairs:   db C_HAIR, C_BLACK, C_STAR, C_HAIR, C_BLACK, C_KICK, C_HAIR, C_HAIR
nk_pow:     dd 1000, 100, 10, 1, 0
nk_sintab:  dw 0, 25, 50, 74, 98, 121, 142, 162, 181, 198, 213, 226, 237, 245, 251, 255
            dw 256, 255, 251, 245, 237, 226, 213, 198, 181, 162, 142, 121, 98, 74, 50, 25
            dw 0, -25, -50, -74, -98, -121, -142, -162, -181, -198, -213, -226, -237, -245, -251, -255
            dw -256, -255, -251, -245, -237, -226, -213, -198, -181, -162, -142, -121, -98, -74, -50, -25
; sounds (f0, df, frames, mode)
sd_pump:    dw 260, 60
            db 3, 0
            dw 0, 0
            db 0, 0
sd_march:   dw 170, 40
            db 3, 0
            dw 0, 0
            db 0, 0
sd_phit:    dw 190, -15
            db 9, 0
            dw 0, 0
            db 0, 0
sd_pblock:  dw 430, 645
            db 8, 1
            dw 0, 0
            db 0, 0
sd_khit:    dw 340, -27
            db 10, 0
            dw 0, 0
            db 0, 0
sd_kblock:  dw 290, 435
            db 8, 1
            dw 0, 0
            db 0, 0
sd_clinch:  dw 110, 5
            db 10, 0
            dw 0, 0
            db 0, 0
sd_rumble:  dw 88, -5
            db 5, 0
            dw 0, 0
            db 0, 0
sd_slam:    dw 115, -4
            db 20, 0
            dw 0, 0
            db 0, 0
sd_cheer:   dw 400, 511
            db 40, 2
            dw 0, 0
            db 0, 0
sd_fanfare: dw 392, 0
            db 7, 0
            dw 494, 0
            db 7, 0
            dw 587, 0
            db 7, 0
            dw 784, 0
            db 21, 0
            dw 0, 0
            db 0, 0
sd_bell1:   dw 1180, 0
            db 8, 0
            dw 0, 0
            db 6, 3
            dw 1180, 0
            db 8, 0
            dw 0, 0
            db 0, 0
sd_bell2:   dw 1180, 0
            db 7, 0
            dw 0, 0
            db 4, 3
            dw 1180, 0
            db 7, 0
            dw 0, 0
            db 4, 3
            dw 1180, 0
            db 7, 0
            dw 0, 0
            db 0, 0
nk_t_down:  db "PUSHED DOWN! (-18)",0
nk_t_slam:  db "SLAM!",0
nk_t_clinch:db "CLINCH!",0
nk_t_block: db "BLOCKED! (-2)",0
nk_t_punch: db "PUNCH HIT! (-14)",0
nk_t_check: db "SHIN CHECK! (-2)",0
nk_t_lkick: db "LEFT KICK! (-11)",0
nk_t_rkick: db "RIGHT KICK! (-11)",0
nk_t_hp:    db "/100)",0
nk_t_star:  db "*",0
nk_t_larm:  db "L-Arm [",0
nk_t_rarm:  db "R-Arm [",0
nk_t_march: db "Muay Thai March / Kick Check [",0
nk_t_keys:  db "Punch # #  Kick # #  Clinch #",0
nk_t_round: db "ROUND ",0
nk_t_bo3:   db "  -  BEST OF 3",0
nk_t_final: db "FINAL ROUND",0
nk_t_ready: db "GET READY...",0
nk_t_fight: db "FIGHT!",0
nk_t_ding:  db "DING! DING!",0
nk_t_pump:  db "CLINCH! PUMP BOTH ARMS!",0
nk_t_tug1:  db ": Pump [A] & [F]   <--->   ",0
nk_t_tug2:  db ": Pump [J] & [;]",0
nk_t_ko:    db "K.O.! ",0
nk_t_wr:    db ", WINS ROUND ",0
nk_t_wm:    db " WINS MATCH!",0
nk_t_space: db "Press [SPACE] for New Best-of-3",0
nk_t_snd1:  db "[M] sound on",0
nk_t_snd0:  db "[M] sound off",0
nk_t_esc:   db "[Esc] leave",0
nk_m_list:  db "games:",10
            db "  games nik [name1 [name2]]   Ninja Nik: two fighters, one keyboard, best of 3",10,0
nk_m_bye:   db "[games] Ninja Nik: the keyboard is the console's again",0
nk_m_won:   db " (",0
nk_m_won2:  db " won the match)",0

section .bss
alignb 16
HIRES nk_scr, 2 * 80 * 25
HIRES nk_pix, NK_W * NK_H
nk_f1:      resb F_SZ
nk_f2:      resb F_SZ
nk_down:    resb 128
nk_dsave:   resb 48
nk_tbuf:    resb 32
nk_tbuf2:   resb 96
alignb 8
nk_sseg:    resq 1
nk_rwin:    resq 1
nk_mwin:    resq 1
nk_ln:      resd 4
nk_ldx:     resd 1
nk_ldy:     resd 1
nk_lerr:    resd 1
nk_si:      resd 1
nk_rand:    resd 1
nk_frame:   resd 1
nk_cheer:   resd 1
nk_state:   resd 1
nk_stt:     resd 1
nk_round:   resd 1
nk_tug:     resd 1
nk_ccd:     resd 1
alignb 8
nk_tpf:     resq 1
nk_tnext:   resq 1
nk_cx:      resd 1
nk_tt:      resd 1
nk_tb:      resd 1
nk_hx:      resd 1
nk_hy:      resd 1
nk_rhx:     resd 1
nk_lhx:     resd 1
nk_rk:      resd 1
nk_lk:      resd 1
nk_rl:      resd 1
nk_ll:      resd 1
nk_kx:      resd 1
nk_ky:      resd 1
nk_ax:      resd 1
nk_ay:      resd 1
nk_away:    resd 1
nk_hip:     resd 1
nk_irqs:    resw 1
nk_sprio:   resb 1
nk_sndon:   resb 1
nk_e0:      resb 1
nk_quit:    resb 1
nk_clinch:  resb 1
nk_bell:    resb 1
nk_amode:   resb 1
nk_curs:    resb 1
section .text
section .text
HIRES nk_hit, 128                         ; (high bss: low memory is full)
