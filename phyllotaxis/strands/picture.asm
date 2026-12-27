; ════════════════════════════════════════════════════════════════════════════
; picture.asm: the graphics card drawing a picture with no driver of any maker:
; only the VGA registers every PC display answers (they are the card's own
; standard self, the same on Intel, NVIDIA and AMD), through the gate.
;
;   picture [secs]   640x480, 16 colours: the phyllotaxis spiral (each seed
;                    137.5 degrees on from the last, as a sunflower's), shown
;                    for secs seconds (5 if none), then the text screen back
;                    as it was: its font, its colours and every character.
;                    The keyboard is never taken.
;   picture omega [secs]  the same picture, live: the field is the one Omega.
;                    Each seed n steps a copy of Omega's ring, (A,B) -> (B,A+B)
;                    (Spiral8, aether/z8.h): its angle is n golden angles on
;                    from Omega's own phase, its octave K = the ring's top 3
;                    bits, and it lands twice, on S+ at +a_K and S- at -a_K
;                    (a_K = K * 2pi/phi^2), coloured by octave and strand: 16.
;                    Redrawn ten times a second from Omega as the cores and
;                    every hardware touch move it.
;
; Plainly: digital. The card is set to its standard 640x480 16-colour picture by
; writing its own registers (sequencer, CRT, graphics, attribute, colour
; table): its four planes, one bit of colour each; a seed is a pixel's bit set
; in all four at once (the card's set/reset), through its window at 0xA0000. The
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

pi_cmd:                                  ; rsi = "picture [omega] [secs]"
    push rbx
    push r12
    push r13
    push r14
    push r15
    add  rsi, 7
    xor  r14d, r14d                      ; 1: omega, live
.sk:cmp  byte [rsi], ' '
    jne  .o
    inc  rsi
    jmp  .sk
.o: cmp  dword [rsi], 'omeg'
    jne  .n
    cmp  byte [rsi + 4], 'a'
    jne  .n
    mov  r14d, 1
    add  rsi, 5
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
    lea  rsi, [rel pi_m12]               ; the 640x480 16-colour picture
    call pi_regs
    xor  eax, eax                        ; its colours: black, then deep blue
    HWOUT 0x3C8, al                      ;   through amber to gold, 16
    xor  ecx, ecx
.pl:mov  eax, ecx
    shl  eax, 2
    HWOUT 0x3C9, al                      ; red
    mov  eax, ecx
    imul eax, eax, 3
    test ecx, ecx
    jz   .g0
    add  eax, 10
.g0:HWOUT 0x3C9, al                      ; green
    mov  eax, 15
    sub  eax, ecx
    shl  eax, 2
    test ecx, ecx
    jnz  .b0
    xor  eax, eax
.b0:HWOUT 0x3C9, al                      ; blue
    inc  ecx
    cmp  ecx, 16
    jb   .pl
    mov  ax, 0x0F01                      ; set/reset on all four planes
    call pi_plane2.gc
    xor  eax, eax                        ; black first: colour 0, every bit
    call pi_plane2.gc
    mov  ax, 0xFF08
    call pi_plane2.gc
    mov  ebx, 0xA0000
    mov  ecx, 38400
.cl:HWST 8, [rbx], 0xFF
    inc  ebx
    loop .cl
    test r14d, r14d
    jz   .seeds
    call pi_omega
    jmp  .back
.seeds:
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
    mov  eax, r13d                       ; its colour: by how far out it is
    imul eax, eax, 15
    xor  edx, edx
    mov  ecx, 2001
    div  ecx
    inc  eax
    shl  eax, 8
    call pi_plane2.gc                    ; (index 0: set/reset = the colour)
    mov  eax, [PI_SCR]
    add  eax, 320
    mov  edx, [PI_SCR + 4]
    add  edx, 240
    cmp  eax, 638
    ja   .nx
    cmp  edx, 478
    ja   .nx
    call pi_dot
    inc  eax
    call pi_dot
    inc  edx
    call pi_dot
    dec  eax
    call pi_dot
.nx:inc  r13d
    cmp  r13d, 2000
    jbe  .sd
    xor  eax, eax                        ; set/reset off again
    mov  ax, 0x0001
    call pi_plane2.gc
    imul ecx, r12d, 1000                 ; shown, then the text back
    call xh_delay_ms
.back:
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
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; pi_omega: r12d seconds of the live field (the card already in its 640x480
; 16-colour picture, set/reset on). Ten frames a second. Only what changed is
; written: the whole frame is cleared once, then each frame takes back the
; last frame's dots (drawn again from the Omega they came from, in colour 0)
; and lays down the new ones; when Omega has not moved, nothing is written.
pi_omega:
    push rbx
    push r13
    push r15
    imul r15d, r12d, 10                  ; frames
    mov  ax, 0x0000                      ; the frame cleared once: colour 0
    call pi_plane2.gc
    mov  ax, 0xFF08
    call pi_plane2.gc
    mov  ebx, 0xA0000
    mov  ecx, 38400
.cl:HWST 8, [rbx], 0xFF
    inc  ebx
    loop .cl
    mov  byte [PI_SCR + 49], 0           ; no dots on it yet
.fr:mov  r8, [rel hw_a]                  ; Omega, as it is now
    mov  r9, [rel hw_b]
    cmp  byte [PI_SCR + 49], 0
    je   .nw
    cmp  r8, [PI_SCR + 32]
    jne  .er
    cmp  r9, [PI_SCR + 40]
    je   .wt                             ; not moved: nothing to write
.er:push r8
    push r9
    mov  r8, [PI_SCR + 32]               ; the last frame's dots taken back
    mov  r9, [PI_SCR + 40]
    mov  byte [PI_SCR + 48], 1
    call pi_fld
    pop  r9
    pop  r8
.nw:mov  [PI_SCR + 32], r8
    mov  [PI_SCR + 40], r9
    mov  byte [PI_SCR + 48], 0
    mov  byte [PI_SCR + 49], 1
    call pi_fld
.wt:mov  ecx, 100
    call xh_delay_ms
    dec  r15d
    jnz  .fr
    mov  ax, 0x0001                      ; set/reset off again
    call pi_plane2.gc
    pop  r15
    pop  r13
    pop  rbx
    ret

; pi_fld: the field of Omega (r8, r9), 1000 seeds on S+ and S-; in colour 0
; when [PI_SCR + 48] is set (taking a frame back)
pi_fld:
    push rbx
    push r13
    mov  rax, r8                         ; its phase: A / 2^64 of a turn
    shr  rax, 11
    mov  [PI_SCR + 8], rax
    fild qword [PI_SCR + 8]
    fmul qword [rel pi_ph]
    fstp qword [PI_SCR + 16]
    mov  r13d, 1
.sd:mov  rax, r9                         ; the ring: (A, B) -> (B, A + B)
    add  rax, r8
    mov  r8, r9
    mov  r9, rax
    mov  rax, r8
    shr  rax, 61                         ; K, the octave
    mov  [PI_SCR + 24], eax
    xor  ebx, ebx                        ; the two strands, S+ then S-
.st:mov  [PI_SCR], r13d
    fild dword [PI_SCR]
    fld  st0
    fsqrt
    fmul qword [rel pi_r]                ; r = 5.1 sqrt n
    fxch
    fmul qword [rel pi_ga]               ; theta = n golden angles + phase
    fadd qword [PI_SCR + 16]
    fild dword [PI_SCR + 24]
    fmul qword [rel pi_g]                ; a_K = K * 2pi/phi^2
    test ebx, ebx
    jz   .sp
    fchs
.sp:faddp st1, st0
    fsincos
    fmul st0, st2
    fistp dword [PI_SCR]                 ; x
    fmul st0, st1
    fistp dword [PI_SCR + 4]             ; y
    fstp st0
    xor  eax, eax                        ; erasing: colour 0
    cmp  byte [PI_SCR + 48], 0
    jne  .c
    mov  eax, [PI_SCR + 24]              ; colour: 1 + 2K + strand (1..16, 16 -> 15)
    lea  eax, [rax*2 + rbx + 1]
    cmp  eax, 15
    jbe  .c
    mov  eax, 15
.c: shl  eax, 8
    call pi_plane2.gc
    mov  eax, [PI_SCR]
    add  eax, 320
    mov  edx, [PI_SCR + 4]
    add  edx, 240
    cmp  eax, 638
    ja   .nx
    cmp  edx, 478
    ja   .nx
    call pi_dot
    inc  eax
    call pi_dot
    inc  edx
    call pi_dot
    dec  eax
    call pi_dot
.nx:inc  ebx
    cmp  ebx, 2
    jb   .st
    inc  r13d
    cmp  r13d, 1000
    jbe  .sd
    pop  r13
    pop  rbx
    ret

; pi_dot: eax = x, edx = y: that pixel in the set/reset colour (its bit in
; each plane: the bit mask picks it, a read fills the card's latches)
pi_dot:
    push rax
    push rbx
    push rcx
    push rdx
    mov  ecx, eax
    and  ecx, 7
    imul edx, edx, 80
    shr  eax, 3
    lea  ebx, [rdx + rax + 0xA0000]
    mov  eax, 0x8008
    shr  ah, cl
    call pi_plane2.gc
    HWLD 8, al, [rbx]
    HWST 8, [rbx], 0xFF
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

pi_r:      dq 5.1
pi_ga:     dq 2.399963229728653          ; 137.5077°, the golden angle
pi_asp:    dq 1.0                        ; 640x480: square pixels
pi_ph:     dq 6.981317007977318e-16      ; 2pi / 2^53
pi_g:      dq 2.399963229728653          ; G = 2pi / phi^2 (= the golden angle)
pi_m12:    db 0xE3, 0x03,0x01,0x0F,0x00,0x06
           db 0x5F,0x4F,0x50,0x82,0x54,0x80,0x0B,0x3E,0x00,0x40,0x00,0x00,0x00,0x00,0x00,0x00
           db 0xEA,0x0C,0xDF,0x28,0x00,0xE7,0x04,0xE3,0xFF
           db 0x00,0x00,0x00,0x00,0x00,0x00,0x05,0x0F,0xFF
           db 0x00,0x01,0x02,0x03,0x04,0x05,0x06,0x07,0x08,0x09,0x0A,0x0B,0x0C,0x0D,0x0E,0x0F
           db 0x01,0x00,0x0F,0x00,0x00
pi_m03:    db 0x67, 0x03,0x00,0x03,0x00,0x02
           db 0x5F,0x4F,0x50,0x82,0x55,0x81,0xBF,0x1F,0x00,0x4F,0x0D,0x0E,0x00,0x00,0x00,0x50
           db 0x9C,0x0E,0x8F,0x28,0x1F,0x96,0xB9,0xA3,0xFF
           db 0x00,0x00,0x00,0x00,0x00,0x10,0x0E,0x00,0xFF
           db 0x00,0x01,0x02,0x03,0x04,0x05,0x14,0x07,0x38,0x39,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F
           db 0x0C,0x00,0x0F,0x08,0x00
pi_m_done: db "[picture] drawn by the card's own VGA registers, no driver; the text is back",10,0
