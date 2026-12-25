; ════════════════════════════════════════════════════════════════════════════
; picture.asm: the graphics card drawing a picture with no driver of any maker:
; only the VGA registers every PC display answers (they are the card's own
; standard self, the same on Intel, NVIDIA and AMD), through the gate.
;
;   picture [secs]   320x200, 256 colours: the phyllotaxis spiral (each seed
;                    137.5 degrees on from the last, as a sunflower's), shown
;                    for secs seconds (5 if none), then the text screen back
;                    as it was: its font, its colours and every character.
;                    The keyboard is never taken.
;
; Plainly: digital. The card is set to its standard 256-colour picture by
; writing its own registers (sequencer, CRT, graphics, attribute, colour
; table); the seeds are bytes written into its memory window at 0xA0000. The
; text mode's font (in the card's memory, plane 2), its colour table and its
; characters are kept first and put back after.
; ════════════════════════════════════════════════════════════════════════════

PI_FONT     equ 0x0E473000               ; the text font kept (8 KB)
PI_TEXT     equ 0x0E475000               ; the characters kept (4000 B)
PI_DAC      equ 0x0E476000               ; the colour table kept (768 B)
PI_SCR      equ 0x0E477000               ; scratch for the seeds (fpu)

section .text

; pi_regs: rsi = a table: misc, 5 seq, 25 crtc, 9 gc, 21 ac
pi_regs:
    push rax
    push rcx
    push rdx
    lodsb
    HWOUT 0x3C2, al
    xor  ecx, ecx                        ; sequencer
.s: mov  al, cl
    HWOUT 0x3C4, al
    lodsb
    HWOUT 0x3C5, al
    inc  ecx
    cmp  ecx, 5
    jb   .s
    mov  al, 0x11                        ; the CRT's first eight unlocked
    HWOUT 0x3D4, al
    HWIN al, 0x3D5
    and  al, 0x7F
    HWOUT 0x3D5, al
    xor  ecx, ecx                        ; CRT
.c: mov  al, cl
    HWOUT 0x3D4, al
    lodsb
    HWOUT 0x3D5, al
    inc  ecx
    cmp  ecx, 25
    jb   .c
    xor  ecx, ecx                        ; graphics
.g: mov  al, cl
    HWOUT 0x3CE, al
    lodsb
    HWOUT 0x3CF, al
    inc  ecx
    cmp  ecx, 9
    jb   .g
    xor  ecx, ecx                        ; attribute (index and value on one port)
.a: HWIN al, 0x3DA
    mov  al, cl
    HWOUT 0x3C0, al
    lodsb
    HWOUT 0x3C0, al
    inc  ecx
    cmp  ecx, 21
    jb   .a
    HWIN al, 0x3DA
    mov  al, 0x20                        ; the picture on again
    HWOUT 0x3C0, al
    pop  rdx
    pop  rcx
    pop  rax
    ret

; pi_plane2: the card's memory as plane 2 alone at 0xA0000 (the font's place)
pi_plane2:
    mov  ax, 0x0402                      ; seq 2: write plane 2
    call .sq
    mov  ax, 0x0704                      ; seq 4: sequential, no odd/even
    call .sq
    mov  ax, 0x0204                      ; gc 4: read plane 2
    call .gc
    mov  ax, 0x0005                      ; gc 5: no odd/even
    call .gc
    mov  ax, 0x0406                      ; gc 6: 0xA0000, 64 KB
.gc:HWOUT 0x3CE, al
    mov  al, ah
    HWOUT 0x3CF, al
    ret
.sq:HWOUT 0x3C4, al
    mov  al, ah
    HWOUT 0x3C5, al
    ret

pi_cmd:                                  ; rsi = "picture [secs]"
    push rbx
    push r12
    push r13
    add  rsi, 7
.sk:cmp  byte [rsi], ' '
    jne  .n
    inc  rsi
    jmp  .sk
.n: xor  r12d, r12d                      ; seconds
.d: movzx eax, byte [rsi]
    sub  eax, '0'
    cmp  eax, 9
    ja   .dd
    imul r12d, r12d, 10
    add  r12d, eax
    inc  rsi
    jmp  .d
.dd:test r12d, r12d
    jnz  .sv
    mov  r12d, 5
.sv:cmp  r12d, 60
    jbe  .k
    mov  r12d, 60
.k: mov  esi, 0xB8000                    ; kept: the characters,
    mov  edi, PI_TEXT
    mov  ecx, 1000
    rep  movsd
    xor  eax, eax                        ;   the colour table,
    HWOUT 0x3C7, al
    mov  edi, PI_DAC
    mov  ecx, 768
.dr:HWIN al, 0x3C9
    stosb
    loop .dr
    call pi_plane2                       ;   the font
    mov  ebx, 0xA0000
    mov  edi, PI_FONT
    mov  ecx, 8192
.fr:HWLD 8, al, [rbx]
    stosb
    inc  ebx
    loop .fr
    lea  rsi, [rel pi_m13]               ; the 256-colour picture
    call pi_regs
    xor  eax, eax                        ; its colours: gold through amber to
    HWOUT 0x3C8, al                      ;   deep blue, a ramp of 256
    xor  ecx, ecx
.pl:mov  eax, ecx
    shr  eax, 2
    HWOUT 0x3C9, al                      ; red
    mov  eax, ecx
    shr  eax, 3
    add  eax, 8
    HWOUT 0x3C9, al                      ; green
    mov  eax, 255
    sub  eax, ecx
    shr  eax, 3
    HWOUT 0x3C9, al                      ; blue
    inc  ecx
    cmp  ecx, 256
    jb   .pl
    mov  ebx, 0xA0000                    ; black first
    mov  ecx, 64000
.cl:HWST 8, [rbx], 0
    inc  ebx
    loop .cl
    mov  r13d, 1                         ; the seeds
.sd:mov  [PI_SCR], r13d
    fild dword [PI_SCR]
    fld  st0
    fsqrt
    fmul qword [rel pi_r]                ; r = 2.6·√n
    fxch
    fmul qword [rel pi_ga]               ; θ = n·137.5°
    fsincos                              ; st0 cos, st1 sin, st2 r
    fmul st0, st2
    fistp dword [PI_SCR]                 ; x
    fmul st0, st1
    fmul qword [rel pi_asp]
    fistp dword [PI_SCR + 4]             ; y
    fstp st0
    mov  eax, [PI_SCR]
    add  eax, 160
    mov  edx, [PI_SCR + 4]
    add  edx, 100
    cmp  eax, 318
    ja   .nx
    cmp  edx, 198
    ja   .nx
    imul edx, edx, 320
    lea  ebx, [rdx + rax + 0xA0000]
    mov  eax, r13d                       ; its colour: by how far out it is
    shr  eax, 2
    add  eax, 32
    cmp  eax, 255
    jbe  .co
    mov  eax, 255
.co:HWST 8, [rbx], al
    HWST 8, [rbx + 1], al
    HWST 8, [rbx + 320], al
    HWST 8, [rbx + 321], al
.nx:inc  r13d
    cmp  r13d, 1000
    jbe  .sd
    imul ecx, r12d, 1000                 ; shown, then the text back
    call xh_delay_ms
    lea  rsi, [rel pi_m03]
    call pi_regs
    call pi_plane2                       ; its font
    mov  ebx, 0xA0000
    mov  esi, PI_FONT
    mov  ecx, 8192
.fw:lodsb
    HWST 8, [rbx], al
    inc  ebx
    loop .fw
    lea  rsi, [rel pi_m03]               ; text mode's own plane setting again
    call pi_regs
    xor  eax, eax                        ; its colours
    HWOUT 0x3C8, al
    mov  esi, PI_DAC
    mov  ecx, 768
.dw:lodsb
    HWOUT 0x3C9, al
    loop .dw
    mov  esi, PI_TEXT                    ; and every character
    mov  edi, 0xB8000
    mov  ecx, 1000
    rep  movsd
    lea  rsi, [rel pi_m_done]
    call sub_puts
    pop  r13
    pop  r12
    pop  rbx
    ret

pi_r:      dq 2.6
pi_ga:     dq 2.399963229728653          ; 137.5077°, the golden angle
pi_asp:    dq 0.83                       ; the screen's pixels are taller
pi_m13:    db 0x63, 0x03,0x01,0x0F,0x00,0x0E
           db 0x5F,0x4F,0x50,0x82,0x54,0x80,0xBF,0x1F,0x00,0x41,0x00,0x00,0x00,0x00,0x00,0x00
           db 0x9C,0x0E,0x8F,0x28,0x40,0x96,0xB9,0xA3,0xFF
           db 0x00,0x00,0x00,0x00,0x00,0x40,0x05,0x0F,0xFF
           db 0x00,0x01,0x02,0x03,0x04,0x05,0x06,0x07,0x08,0x09,0x0A,0x0B,0x0C,0x0D,0x0E,0x0F
           db 0x41,0x00,0x0F,0x00,0x00
pi_m03:    db 0x67, 0x03,0x00,0x03,0x00,0x02
           db 0x5F,0x4F,0x50,0x82,0x55,0x81,0xBF,0x1F,0x00,0x4F,0x0D,0x0E,0x00,0x00,0x00,0x50
           db 0x9C,0x0E,0x8F,0x28,0x1F,0x96,0xB9,0xA3,0xFF
           db 0x00,0x00,0x00,0x00,0x00,0x10,0x0E,0x00,0xFF
           db 0x00,0x01,0x02,0x03,0x04,0x05,0x14,0x07,0x38,0x39,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F
           db 0x0C,0x00,0x0F,0x08,0x00
pi_m_done: db "[picture] drawn by the card's own VGA registers, no driver; the text is back",10,0
