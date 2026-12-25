; ════════════════════════════════════════════════════════════════════════════
; face_pages.asm: mutable rfOS as a face of this rfOS, with no VT-x. Each one
; is this same rfOS's console in its own picture: its own screen, its own
; colours (the next of fc_pal's set at its creation) and its own prompt.
; Nothing is booted or handed off; the commands typed there run on this
; lattice. Every face is its own F12 stop, in order:
;
;   moire rfos           the newest mutable rfOS (a new one if there is none)
;   moire rfos new       one more mutable rfOS, opened inside the face on screen
;   view [console|rfos [n]|templeos]   that picture; no word: the next (F12)
;   view split           F12 held: the face full screen, or with each greater
;                        shell (down to immutable rfOS) a sliver at the bottom
;   view in              Shift+F12: one face inward (the newest opened inside
;                        this one); with nothing inside, the outermost again
; Faces nest like dolls: F12 goes round one level (the face it was opened in,
; then each face opened in it, then TempleOS if it was started there);
; Shift+F12 steps one level in.
;
;   (the claude handle's lines, my tasks among them, come over the admin's
;   wormhole into a face of their own, "claude tasks": one more F12 stop,
;   opened in immutable rfOS the first time a line comes. It never takes the
;   screen: its lines are written into its picture where it is kept.)
;
; Plainly: a picture is 4,000 bytes of screen kept in RAM with its cursor,
; colours and prompt; F12 keeps the one leaving and puts back the next.
; ════════════════════════════════════════════════════════════════════════════

FP_PG       equ 0x0E480000               ; picture k at FP_PG + k·4 KB
FP_MAX      equ 255
FP_CUR      equ 4000                     ; +4000 col, row  +4002 colours, cursor
FP_PAR      equ 4004                     ; +4004 the face it was opened in
FP_LAY      equ 4064                     ; +4064 the face's own rows when split (0: all 25)
FP_SLV      equ 8                        ; at most this many slivers below a face
FP_PROMPT   equ 4008                     ; +4008 prompt (qword)  +4016 its text

section .text

; fp_base: ecx = picture → rdi = its place
fp_base:
    mov  edi, ecx
    shl  edi, 12
    add  edi, FP_PG
    ret

; fp_save: the picture on screen, kept
fp_save:
    push rcx
    push rsi
    push rdi
    push rax
    mov  ecx, [rel fp_cur]
    call fp_base
    mov  esi, 0xB8000
    mov  ecx, 500
    rep  movsq
    mov  ax, [0x450]
    mov  [rdi], ax
    mov  ax, [0x4F2]
    mov  [rdi + 2], ax
    mov  rax, [rel sub_prompt]
    mov  [rdi + 8], rax
    mov  ecx, [rel fp_cur]               ; this picture is kept now: only a kept
    lea  rax, [rel fp_seen]              ;   picture is ever read back (RAM that
    cmp  byte [rax + rcx], 0             ;   was never written holds anything)
    jne  .seen
    mov  byte [rdi + FP_LAY - 4000], 0   ; kept the first time: all 25 rows its
    mov  dword [rdi + FP_PAR - 4000], 0  ;   own, opened in nothing yet
.seen:
    mov  byte [rax + rcx], 1
    pop  rax
    pop  rdi
    pop  rsi
    pop  rcx
    ret

; fp_load: ecx = picture → on screen, its colours, cursor and prompt back
fp_load:
    push rcx
    push rsi
    push rdi
    push rax
    mov  [rel fp_cur], ecx
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; TempleOS above: the whole screen back
    jne  .l
    call tf_view_off
.l: call fp_base
    lea  rax, [rel fp_seen]
    cmp  byte [rax + rcx], 0
    jne  .k
    mov  edi, 0xB8000                    ; never kept: a clear screen in
    mov  eax, 0x0A200A20                 ;   immutable rfOS's colours, the cursor
    mov  ecx, 1000                       ;   at the top, its own prompt
    rep  stosd
    mov  word [0x450], 0
    mov  word [0x4F2], 0x0E0A
    mov  qword [rel sub_prompt], 0
    jmp  .lay
.k: mov  rsi, rdi
    mov  edi, 0xB8000
    mov  ecx, 500
    rep  movsq
    mov  ax, [rsi]
    mov  [0x450], ax
    mov  ax, [rsi + 2]
    mov  [0x4F2], ax
    mov  rax, [rsi + 8]
    mov  [rel sub_prompt], rax
.lay:
    call fp_lay                          ; full screen, or immutable rfOS below
    mov  byte [0x4F4], 0xA5              ; the runtime takes cursor and colours again
    pop  rax
    pop  rdi
    pop  rsi
    pop  rcx
    ret

; fp_lay: the picture on screen (fp_cur) into the layout wanted. Split (the
; first way, fp_full 0): each greater shell, the faces this one was opened in
; down to immutable rfOS, keeps a sliver of two rows at the bottom, the closer
; to the metal the lower, each in its own colours: a line naming it, then its
; prompt line as it left it. Full screen: only the face's own shell.
fp_lay:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    mov  ecx, [rel fp_cur]
    call fp_base
    mov  r9, rdi                         ; this picture
    xor  ebx, ebx                        ; greater shells in fp_chain
    mov  r8d, FP_MAX + 1                 ; (a chain longer than every face: stop)
    test ecx, ecx
    jz   .cnt
    cmp  byte [rel fp_full], 0
    jne  .cnt
.walk:
    call fp_par                          ; eax = the face ecx was opened in
    test eax, eax
    jz   .zero
    dec  r8d
    jz   .zero
    cmp  ebx, FP_SLV - 1                 ; (deeper ones: only the nearest kept)
    jae  .skip
    lea  rdx, [rel fp_chain]
    mov  [rdx + rbx*4], eax
    inc  ebx
.skip:
    mov  ecx, eax
    jmp  .walk
.zero:
    lea  rdx, [rel fp_chain]
    mov  dword [rdx + rbx*4], 0          ; immutable rfOS, at the very bottom
    inc  ebx
.cnt:
    movzx edx, byte [r9 + FP_LAY]        ; rows the face had (0: all 25)
    cmp  edx, 25                         ; (never more than the screen: the
    jb   .rows                           ;   clear below counts 25 − rows)
    xor  edx, edx
.rows:
    test ebx, ebx
    jnz  .split
    mov  byte [0x4F5], 0                 ; full screen
    mov  byte [r9 + FP_LAY], 0
    test edx, edx
    jz   .x
    imul edi, edx, 160                   ; the slivers' rows cleared
    add  edi, 0xB8000
    mov  ecx, 25
    sub  ecx, edx
    imul ecx, ecx, 80
    movzx eax, byte [0x4F2]
    shl  eax, 8
    mov  al, ' '
    rep  stosw
    jmp  .x
.split:
    mov  r8d, 25                         ; the face's rows
    sub  r8d, ebx
    sub  r8d, ebx
    mov  [r9 + FP_LAY], r8b
    lea  eax, [r8 - 1]
    mov  [0x4F5], al                     ; its console's last row
    movzx ecx, byte [0x451]              ; the cursor below it: the text up
    sub  ecx, eax
    jbe  .draw
    sub  [0x451], cl
    imul esi, ecx, 160
    add  esi, 0xB8000
    mov  edi, 0xB8000
    imul ecx, r8d, 160 / 8
    rep  movsq
.draw:                                   ; sliver j from the bottom: fp_chain[n-1-j]
    xor  r8d, r8d                        ; j
.d: cmp  r8d, ebx
    jae  .x
    mov  eax, ebx
    sub  eax, r8d
    dec  eax
    lea  rdx, [rel fp_chain]
    mov  ecx, [rdx + rax*4]
    mov  eax, 23                         ; its top row: 23 − 2j
    sub  eax, r8d
    sub  eax, r8d
    call fp_sliver
    inc  r8d
    jmp  .d
.x: pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

; fp_sliver: ecx = picture, eax = top row → its two rows drawn there
fp_sliver:
    push rbx
    imul ebx, eax, 160
    add  ebx, 0xB8000                    ; the naming line
    call fp_base
    mov  dh, [rdi + 4002]                ; its colours
    lea  rsi, [rel fp_s_imm]
    test ecx, ecx
    jz   .n0
    lea  rsi, [rdi + FP_PROMPT + 8]      ; its prompt's text, to the '>'
.n0:push rdi
    mov  rdi, rbx
    mov  ah, dh
    mov  al, 0xC4
    stosw
    stosw
    mov  al, ' '
    stosw
    mov  ecx, 70
.c: lodsb
    test al, al
    jz   .f
    cmp  al, '>'
    je   .f
    stosw
    loop .c
.f: mov  al, ' '
    stosw
    mov  al, 0xC4
    lea  rdx, [rbx + 160]
.r: cmp  rdi, rdx
    jae  .ln
    stosw
    jmp  .r
.ln:pop  rsi                             ; its last line with words on it, at
    movzx eax, byte [rsi + 4001]         ;   or above its cursor, as it left it
    cmp  eax, 24
    jbe  .lr
    mov  eax, 24
.lr:imul edx, eax, 160
    xor  ecx, ecx
.lc:lea  rax, [rsi + rdx]
    cmp  byte [rax + rcx*2], ' '
    ja   .lf
    inc  ecx
    cmp  ecx, 80
    jb   .lc
    sub  edx, 160                        ; a blank row: the one above
    jae  .lr2
    xor  edx, edx
    jmp  .lf
.lr2:xor ecx, ecx
    jmp  .lc
.lf:add  rsi, rdx
    lea  rdi, [rbx + 160]
    mov  ecx, 160 / 8
    rep  movsq
    pop  rbx
    ret

; fp_down / fp_up: F12 pressed, then let go. Held half a second or more: the
; face full screen or with the greater shells below (fp_split); a tap: the next
; face (F12) or the one inside (Shift+F12, "upin")
fp_down:
    call wd_hourcal
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rel fp_t12], rax
    ret
fp_up:
    push rsi
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    sub  rax, [rel fp_t12]
    mov  rcx, [rel wd_hour]              ; an hour's ticks / 8192 ≈ 0.44 s
    shr  rcx, 13
    pop  rsi
    cmp  qword [rel fp_t12], 0
    je   .tap
    mov  qword [rel fp_t12], 0
    cmp  rax, rcx
    jae  fp_split
.tap:
    cmp  word [rsi + 2], 'in'
    je   fp_in
    jmp  fp_next

; fp_split: F12 held, the face full screen or with the greater shells below
fp_split:
    xor  byte [rel fp_full], 1
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; (TempleOS above: as it is)
    je   .s
    call fp_lay
    mov  byte [0x4F4], 0xA5
.s: lea  rsi, [rel fp_m_fs]
    cmp  byte [rel fp_full], 0
    jne  .p
    lea  rsi, [rel fp_m_split]
.p: jmp  sub_puts

; fp_home: the prompt of the picture on screen (after world or a face shell)
fp_home:
    push rcx
    push rdi
    push rax
    xor  eax, eax
    mov  ecx, [rel fp_cur]
    test ecx, ecx
    jz   .s
    call fp_base
    lea  rax, [rdi + FP_PROMPT + 8]
.s: mov  [rel sub_prompt], rax
    pop  rax
    pop  rdi
    pop  rcx
    ret

; fp_new: one more mutable rfOS, on screen
fp_new:
    push rbx
    push rcx
    push rdx
    push rdi
    mov  ebx, [rel fp_n]
    cmp  ebx, FP_MAX
    jb   .ok
    lea  rsi, [rel fp_m_full]
    call sub_puts
    jmp  .x
.ok:call fp_save
    mov  eax, [rel fp_cur]               ; opened inside the face on screen
    cmp  byte [0x4F0], TF_VIEW_ROWS      ;   (from TempleOS's picture: the
    jne  .pa                             ;   face TempleOS was started in)
    mov  eax, [rel fp_tpar]
.pa:mov  [rel fp_lvlnew], eax
    inc  ebx
    mov  [rel fp_n], ebx
    mov  [rel fp_cur], ebx
    cmp  byte [0x4F0], TF_VIEW_ROWS
    jne  .c
    call tf_view_off
.c: mov  edx, ebx                        ; its colours: the next of the set
    shl  rdx, 32
    or   rdx, 'rfmu'
    call fc_facek
    mov  [0x4F2], ax
    movzx eax, al                        ; a clear screen in them
    shl  eax, 8
    mov  al, ' '
    mov  edi, 0xB8000
    mov  ecx, 2000
    rep  stosw
    mov  word [0x450], 0
    mov  ecx, ebx
    call fp_base
    mov  byte [rdi + FP_LAY], 0          ; (a clear screen: either way)
    mov  eax, [rel fp_lvlnew]            ; the face it was opened in, before the
    mov  [rdi + FP_PAR], eax             ;   layout walks the chain of them
    lea  rax, [rel fp_seen]
    mov  byte [rax + rbx], 1
    call fp_lay
    mov  byte [0x4F4], 0xA5
    mov  ecx, ebx                        ; its prompt: "rfOS mutable <n>> "
    call fp_base
    mov  eax, [rel fp_lvlnew]
    mov  [rdi + FP_PAR], eax
    mov  [rel fp_lvl], eax
    lea  rax, [rdi + FP_PROMPT + 8]
    mov  [rel sub_prompt], rax
    mov  rdi, rax
    lea  rsi, [rel fp_s_pr]
.p: lodsb
    test al, al
    jz   .pd
    stosb
    jmp  .p
.pd:mov  eax, ebx
    call fp_dec
    mov  word [rdi], '> '
    mov  byte [rdi + 2], 0
    lea  rsi, [rel fp_m_new]
    call sub_puts
    mov  eax, ebx
    call sub_putdec
    lea  rsi, [rel fp_m_new2]
    call sub_puts
.x: pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; fp_tline: rsi = a line of the claude handle → its own face's picture (made
; the first time, opened in immutable rfOS, not shown), scrolled up a row
; when full. On screen already: printed there as any line.
fp_tline:
    push r8
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  ebx, [rel fp_cl]
    test ebx, ebx
    jnz  .have
    mov  ebx, [rel fp_n]                 ; a picture of its own
    cmp  ebx, FP_MAX
    jae  .x
    inc  ebx
    mov  [rel fp_n], ebx
    mov  [rel fp_cl], ebx
    mov  edx, ebx                        ; its colours: the next of the set
    shl  rdx, 32
    or   rdx, 'rfmu'
    call fc_facek
    mov  ecx, ebx
    call fp_base
    mov  [rdi + FP_CUR + 2], ax
    movzx eax, al                        ; a clear screen in them
    shl  eax, 8
    mov  al, ' '
    push rdi
    mov  ecx, 2000
    rep  stosw
    pop  rdi
    mov  word [rdi + FP_CUR], 0
    mov  dword [rdi + FP_PAR], 0
    mov  byte [rdi + FP_LAY], 0
    lea  rax, [rdi + FP_PROMPT + 8]      ; its prompt: "claude tasks> "
    mov  [rdi + FP_PROMPT], rax
    push rsi
    lea  rsi, [rel fp_s_cl]
    lea  rdi, [rax]
.cp:lodsb
    stosb
    test al, al
    jnz  .cp
    pop  rsi
    lea  rax, [rel fp_seen]
    mov  byte [rax + rbx], 1
    push rsi
    lea  rsi, [rel fp_m_cl]
    call sub_puts
    pop  rsi
.have:
    cmp  ebx, [rel fp_cur]               ; on screen: as any line
    jne  .off
    call sub_puts
    mov  al, 10
    call sub_putc
    jmp  .x
.off:
    mov  ecx, ebx
    call fp_base                         ; rdi = its picture
    mov  r8, rdi
    movzx edx, byte [r8 + FP_CUR + 1]    ; its row
    movzx eax, byte [r8 + FP_CUR + 2]    ; its colours (in ah)
    shl  eax, 8
    cmp  edx, 24                         ; full: up a row
    jb   .r
    push rsi
    lea  rsi, [r8 + 160]
    mov  rdi, r8
    mov  ecx, 24 * 80
    rep  movsw
    mov  al, ' '
    mov  ecx, 80
    rep  stosw
    pop  rsi
    mov  edx, 23
.r: imul edi, edx, 160                   ; the line, up to 80 characters
    add  rdi, r8
    mov  ecx, 80
.c: lodsb
    test al, al
    jz   .e
    cmp  al, 10
    je   .e
    stosw
    loop .c
.e: inc  edx
    mov  byte [r8 + FP_CUR], 0
    mov  [r8 + FP_CUR + 1], dl
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    pop  r8
    ret

; fp_dec: eax (0 … 999) as digits at rdi, rdi past them (subtraction only)
fp_dec:
    push rcx
    push rdx
    xor  edx, edx                        ; 1: a digit written already
    mov  ecx, 100
    call .d
    mov  ecx, 10
    call .d
    add  al, '0'
    stosb
    pop  rdx
    pop  rcx
    ret
.d: mov  ah, '0'
.dl:cmp  al, cl
    jb   .dw
    sub  al, cl
    inc  ah
    jmp  .dl
.dw:cmp  ah, '0'
    jne  .dp
    test edx, edx
    jz   .dx
.dp:push rax
    mov  al, ah
    stosb
    pop  rax
    mov  edx, 1
.dx:ret

; fp_par: ecx = picture → eax = the face it was opened in (0: immutable rfOS)
fp_par:
    push rdi
    xor  eax, eax
    test ecx, ecx
    jz   .x
    cmp  ecx, FP_MAX
    ja   .x
    lea  rdi, [rel fp_seen]              ; a picture never kept was opened in
    cmp  byte [rdi + rcx], 0             ;   nothing yet
    je   .x
    call fp_base
    mov  eax, [rdi + FP_PAR]
.x: pop  rdi
    ret

; fp_go: ecx = picture → it on screen, its level the one it was opened in
fp_go:
    call fp_par
    mov  [rel fp_lvl], eax
    test ecx, ecx
    jnz  .l
    mov  dword [rel fp_lvl], 0
.l: call fp_load
    jmp  fp_say

; fp_rfos: rsi after "moire rfos"
fp_rfos:
    call ff_word
    cmp  eax, 'new'
    je   fp_new
    cmp  eax, 'new '
    je   fp_new
    mov  ecx, [rel fp_n]                 ; the newest, or a first one
    test ecx, ecx
    jz   fp_new
    call fp_save
    jmp  fp_go

; fp_next: F12, the next face at this level: the face this level was opened
; in, then each face opened in it, then TempleOS if it was started there
fp_next:
    push rbx
    push r12
    mov  r12d, [rel fp_lvl]
    mov  ebx, [rel fp_n]
    inc  ebx                             ; TempleOS's place: after the pictures
    cmp  byte [0x4F0], TF_VIEW_ROWS
    je   .f
    call fp_save
    xor  ebx, ebx
    mov  eax, [rel fp_cur]
    cmp  eax, r12d
    je   .f
    mov  ebx, eax
.f: lea  ecx, [rbx + 1]
.k: cmp  ecx, [rel fp_n]
    ja   .t
    cmp  ecx, r12d
    je   .kn
    call fp_par
    cmp  eax, r12d
    jne  .kn
    call fp_load                         ; the next one opened in this level
    pop  r12
    pop  rbx
    jmp  fp_say
.kn:inc  ecx
    jmp  .k
.t: mov  eax, [rel fp_n]                 ; TempleOS, if started at this level
    cmp  ebx, eax
    ja   .back
    cmp  byte [rel vx_alive], 0
    je   .back
    cmp  [rel fp_tpar], r12d
    jne  .back
    pop  r12
    pop  rbx
    jmp  fp_tem
.back:
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; round again: the level's own face
    je   .b1
    cmp  [rel fp_cur], r12d
    je   .none
.b1:mov  ecx, r12d
    call fp_load
    pop  r12
    pop  rbx
    jmp  fp_say
.none:
    pop  r12
    pop  rbx
    lea  rsi, [rel vw_m_none]
    jmp  sub_puts

; fp_in: Shift+F12, one face inward: the newest face opened in this one
; (or TempleOS started in it); with none inside, back to the outermost
fp_in:
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; TempleOS holds nothing inside it
    je   .out
    call fp_save
    mov  edx, [rel fp_cur]
    mov  ecx, [rel fp_n]
.k: test ecx, ecx
    jz   .t
    call fp_par
    cmp  eax, edx
    jne  .kn
    cmp  ecx, edx
    je   .kn
    mov  [rel fp_lvl], edx
    call fp_load
    jmp  fp_say
.kn:dec  ecx
    jmp  .k
.t: cmp  byte [rel vx_alive], 0
    je   .o
    cmp  [rel fp_tpar], edx
    jne  .o
    mov  [rel fp_lvl], edx
    jmp  fp_tem
.o: test edx, edx
    jnz  .out
    lea  rsi, [rel fp_m_noin]
    jmp  sub_puts
.out:
    mov  dword [rel fp_lvl], 0
    xor  ecx, ecx
    call fp_load
    jmp  fp_say

; fp_tem: TempleOS's picture above, the console below
fp_tem:
    cmp  byte [rel vx_alive], 0
    je   .none
    call tf_view_on
    call tf_view
    lea  rsi, [rel vw_m_tem]
    jmp  sub_puts
.none:
    lea  rsi, [rel vw_m_none]
    jmp  sub_puts

; fp_say: which picture this is, and the face it was opened in
fp_say:
    mov  ecx, [rel fp_cur]
    test ecx, ecx
    jnz  .m
    lea  rsi, [rel vw_m_con]
    jmp  sub_puts
.m: lea  rsi, [rel fp_m_on]
    call sub_puts
    mov  eax, ecx
    call sub_putdec
    call fp_par
    test eax, eax
    jz   .e
    lea  rsi, [rel fp_m_ins]
    call sub_puts
    call sub_putdec
.e: lea  rsi, [rel fp_m_on2]
    jmp  sub_puts

fp_s_pr:   db "rfOS mutable ",0
fp_s_imm:  db "immutable rfOS",0
fp_s_cl:   db "claude tasks> ",0
fp_m_cl:   db 13,"[view] claude's lines and tasks have a face of their own now (F12 reaches it)",10,0
fp_m_fs:   db "[view] full screen: only this face's shell (hold F12: the greater shells below again)",10,0
fp_m_split:db "[view] the greater shells kept as slivers at the bottom, immutable rfOS lowest (hold F12: full screen)",10,0
fp_m_new:  db "[rfos] mutable rfOS ",0
fp_m_new2: db ": a face of this rfOS in its own screen and colours, no VT-x (F12: the next face)",10,0
fp_m_on:   db "[view] mutable rfOS ",0
fp_m_on2:  db " (F12: the next face here, Shift+F12: the face inside)",10,0
fp_m_ins:  db ", opened in mutable rfOS ",0
fp_m_noin: db "[view] immutable rfOS; nothing is open inside it ('moire rfos new' opens a face)",10,0
fp_m_full: db "[rfos] 255 mutable rfOS faces are open; F12 goes through them",10,0

section .bss
fp_n:      resd 1
fp_cur:    resd 1
fp_lvl:    resd 1                        ; the face whose level F12 goes round
fp_tpar:   resd 1                        ; the face TempleOS was started in
fp_lvlnew: resd 1
fp_cl:     resd 1                        ; the claude handle's face (0: none yet)
fp_full:   resb 1                        ; 1: faces full screen (F12 held)
alignb 8
fp_t12:    resq 1                        ; when F12 went down
fp_chain:  resd FP_SLV                   ; the greater shells, nearest first
section .text
HIRES fp_seen, FP_MAX + 1                ; 1: picture k was kept (fp_save, fp_new)
