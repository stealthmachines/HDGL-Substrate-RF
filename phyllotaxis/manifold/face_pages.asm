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
;   view in              Shift+F12: one face inward (the newest opened inside
;                        this one); with nothing inside, the outermost again
; Faces nest like dolls: F12 goes round one level (the face it was opened in,
; then each face opened in it, then TempleOS if it was started there);
; Shift+F12 steps one level in.
;
; Plainly: a picture is 4,000 bytes of screen kept in RAM with its cursor,
; colours and prompt; F12 keeps the one leaving and puts back the next.
; ════════════════════════════════════════════════════════════════════════════

FP_PG       equ 0x0E480000               ; picture k at FP_PG + k·4 KB
FP_MAX      equ 255
fp_seen     equ 0x0E580000               ; 1: picture k was kept (just past the
                                         ;   pictures; cleared by fp_sz once)
FP_CUR      equ 4000                     ; +4000 col, row  +4002 colours, cursor
FP_PAR      equ 4004                     ; +4004 the face it was opened in
FP_PROMPT   equ 4008                     ; +4008 prompt (qword)  +4016 its text

section .text

; fp_base: ecx = picture → rdi = its place
fp_base:
    mov  edi, ecx
    shl  edi, 12
    add  edi, FP_PG
    ret

; fp_sz: the table of kept pictures cleared, the first time it is used
fp_sz:
    cmp  byte [rel fp_sok], 0
    jne  .x
    push rdi
    push rcx
    push rax
    mov  edi, fp_seen
    mov  ecx, FP_MAX + 1
    xor  eax, eax
    rep  stosb
    mov  byte [rel fp_sok], 1
    pop  rax
    pop  rcx
    pop  rdi
.x: ret

; fp_save: the picture on screen, kept
fp_save:
    call fp_sz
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
    mov  byte [fp_seen + rcx], 1         ;   picture is ever read back (RAM that
    pop  rax                             ;   was never written holds anything)
    pop  rdi
    pop  rsi
    pop  rcx
    ret

; fp_load: ecx = picture → on screen, its colours, cursor and prompt back
fp_load:
    call fp_sz
    push rcx
    push rsi
    push rdi
    push rax
    mov  [rel fp_cur], ecx
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; TempleOS above: the whole screen back
    jne  .l
    call tf_view_off
.l: call fp_base
    cmp  byte [fp_seen + rcx], 0
    jne  .k
    mov  edi, 0xB8000                    ; never kept: a clear screen in
    mov  eax, 0x71207120                 ;   immutable rfOS's colours, the cursor
    mov  ecx, 1000                       ;   at the top, its own prompt
    rep  stosd
    mov  word [0x450], 0
    mov  word [0x4F2], 0x0071
    mov  qword [rel sub_prompt], 0
    jmp  .a5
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
.a5:
    mov  byte [0x4F4], 0xA5              ; the runtime takes cursor and colours again
    pop  rax
    pop  rdi
    pop  rsi
    pop  rcx
    ret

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
    call fp_sz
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
    mov  byte [0x4F4], 0xA5
    mov  byte [fp_seen + rbx], 1         ; this picture is kept from now on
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
fp_sok:    resb 1                        ; 1: fp_seen cleared this boot
section .text
