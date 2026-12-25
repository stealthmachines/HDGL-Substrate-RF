; ============================================================================
; faces.asm — two native dialects for face_operator.asm: C64 and Alpine.
;
; What these are, plainly:
;   * The C64 face keeps a 64 KB guest address space laid out the way the
;     C64's own hardware contract is: screen RAM at $0400 (screen codes),
;     cursor at $D3/$D6, keyboard buffer KEYD $0277 with count NDX $C6, the
;     CHROUT vector at $0326, the jiffy clock at $A0-$A2. There is no 6502
;     emulator and no Commodore ROM: the vector's work (put a character on
;     the screen), the keyboard scan's work and the IRQ's work (jiffy clock)
;     are done by the routines below, and a small direct-mode line evaluator
;     (PRINT/?, LET, POKE, PEEK, TI, NEW) answers at READY.
;     The CHROUT translation honours the vector: output goes to the screen only
;     while $0326/$0327 hold the stock value, so POKE 806,0 silences it.
;   * The Alpine face is a 40x25 console whose boot lines and commands project
;     the face's own phi-lattice (hostname = phi-fold of slots 0..3, as in
;     conscious's lattice_init.sh). No Linux kernel, no busybox, no POSIX:
;     echo, hostname, uname, ls, cat /lattice/slots/N, cat /run/lattice/state,
;     clear, help.
;
; Both fill the FaceBasis callbacks with the C signatures (System V):
;   init(self) step(self,quanta) observe(self,surface,cols,rows) input(self,key)
; face_operator.asm drives them unchanged.
; ============================================================================

FC_COLS  equ 40
FC_ROWS  equ 25

; console descriptor
CON_SCR  equ 0          ; q screen base
CON_COL  equ 8          ; q → byte column
CON_ROW  equ 16         ; q → byte row
CON_SC   equ 24         ; d 1 = C64 screen codes, 0 = ASCII

; C64 guest addresses
C64_SCREEN equ 0x0400
C64_PNTR   equ 0x00D3
C64_TBLX   equ 0x00D6
C64_KEYD   equ 0x0277
C64_NDX    equ 0x00C6
C64_CHROUT equ 0x0326
C64_TIME   equ 0x00A0
C64_CHROUT_STOCK equ 0xF1CA     ; the vector's stock value (a number only here)

section .text

; ── con_putc: rdi = con, esi = character ────────────────────────────────────
con_putc:
    push rbx
    push rcx
    push rdx
    push r8
    push r9
    mov  rbx, rdi
    mov  r8, [rbx + CON_COL]
    mov  r9, [rbx + CON_ROW]
    mov  eax, esi
    and  eax, 0xFF
    cmp  eax, 13
    je   .nl
    cmp  eax, 10
    je   .nl
    cmp  eax, 0x93                       ; PETSCII clear-screen
    je   .clr
    cmp  eax, 0x14                       ; PETSCII DEL
    je   .bs
    cmp  eax, 8
    je   .bs
    cmp  eax, 0x20
    jb   .x
    cmp  eax, 0x7F
    jae  .x
    cmp  dword [rbx + CON_SC], 0
    je   .put
    ; ASCII/PETSCII → C64 screen code
    cmp  eax, 'a'
    jb   .up
    cmp  eax, 'z'
    ja   .up
    sub  eax, 0x20
.up:
    cmp  eax, 0x40
    jb   .put                            ; 0x20-0x3F map to themselves
    cmp  eax, 0x5F
    ja   .sp
    sub  eax, 0x40                       ; @ A-Z [ £ ] ↑ ← → 0x00-0x1F
    jmp  .put
.sp:
    mov  eax, 0x20
.put:
    movzx ecx, byte [r9]
    imul ecx, FC_COLS
    movzx edx, byte [r8]
    add  ecx, edx
    mov  rdx, [rbx + CON_SCR]
    mov  [rdx + rcx], al
    inc  byte [r8]
    cmp  byte [r8], FC_COLS
    jb   .x
.nl:
    mov  byte [r8], 0
    inc  byte [r9]
    cmp  byte [r9], FC_ROWS
    jb   .x
    ; scroll one row
    mov  rdx, [rbx + CON_SCR]
    xor  ecx, ecx
.sc:
    mov  al, [rdx + rcx + FC_COLS]
    mov  [rdx + rcx], al
    inc  ecx
    cmp  ecx, FC_COLS*(FC_ROWS-1)
    jb   .sc
.sc2:
    mov  byte [rdx + rcx], 0x20
    inc  ecx
    cmp  ecx, FC_COLS*FC_ROWS
    jb   .sc2
    mov  byte [r9], FC_ROWS-1
    jmp  .x
.bs:
    cmp  byte [r8], 0
    je   .x
    dec  byte [r8]
    movzx ecx, byte [r9]
    imul ecx, FC_COLS
    movzx edx, byte [r8]
    add  ecx, edx
    mov  rdx, [rbx + CON_SCR]
    mov  byte [rdx + rcx], 0x20
    jmp  .x
.clr:
    mov  rdx, [rbx + CON_SCR]
    xor  ecx, ecx
.cl:
    mov  byte [rdx + rcx], 0x20
    inc  ecx
    cmp  ecx, FC_COLS*FC_ROWS
    jb   .cl
    mov  byte [r8], 0
    mov  byte [r9], 0
.x:
    pop  r9
    pop  r8
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; con_puts: rdi = con, rsi = zero-terminated string
con_puts:
    push rsi
.l:
    movzx eax, byte [rsi]
    test eax, eax
    jz   .d
    push rsi
    mov  esi, eax
    call [rel con_out]
    pop  rsi
    inc  rsi
    jmp  .l
.d:
    pop  rsi
    ret

; con_putdec: rdi = con, rax = signed value (digits only, sign if negative)
con_putdec:
    push rbx
    push rcx
    push rdx
    push rsi
    sub  rsp, 32
    mov  rbx, rax
    test rbx, rbx
    jns  .p
    mov  esi, '-'
    call [rel con_out]
    neg  rbx
.p:
    mov  rax, rbx
    xor  ecx, ecx
    mov  rsi, 10
.d:
    xor  edx, edx
    div  rsi
    add  dl, '0'
    mov  [rsp + rcx], dl
    inc  ecx
    test rax, rax
    jnz  .d
.o:
    dec  ecx
    movzx esi, byte [rsp + rcx]
    push rcx
    call [rel con_out]
    pop  rcx
    test ecx, ecx
    jnz  .o
    add  rsp, 32
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; con_puthex32: rdi = con, eax = value (8 hex digits)
con_puthex32:
    push rbx
    push rcx
    push rsi
    mov  ebx, eax
    mov  ecx, 8
.h:
    rol  ebx, 4
    mov  esi, ebx
    and  esi, 15
    cmp  esi, 10
    jb   .dg
    add  esi, 'a' - 10
    jmp  .o
.dg:
    add  esi, '0'
.o:
    push rcx
    call [rel con_out]
    pop  rcx
    dec  ecx
    jnz  .h
    pop  rsi
    pop  rcx
    pop  rbx
    ret

; ════════════════════════════════════════════════════════════════════════════
; C64 face
; ════════════════════════════════════════════════════════════════════════════

; c64_chrout: esi = character. The CHROUT vector's translation.
c64_chrout:
    push rdi
    mov  rdi, [rel c64_mem]
    cmp  word [rdi + C64_CHROUT], C64_CHROUT_STOCK
    jne  .x                              ; vector moved: no stock output
    lea  rdi, [rel c64_con]
    call con_putc
.x:
    pop  rdi
    ret

c64_puts:                                ; rsi = string through CHROUT
    push rsi
.l:
    movzx eax, byte [rsi]
    test eax, eax
    jz   .d
    push rsi
    mov  esi, eax
    call c64_chrout
    pop  rsi
    inc  rsi
    jmp  .l
.d:
    pop  rsi
    ret

c64_init:                                ; rdi = self (unused)
    push rbx
    mov  rbx, [rel c64_mem]
    mov  rdi, rbx
    mov  ecx, 65536
    xor  eax, eax
    rep  stosb
    mov  word [rbx + C64_CHROUT], C64_CHROUT_STOCK
    lea  rax, [rbx + C64_SCREEN]
    mov  [rel c64_con + CON_SCR], rax
    lea  rax, [rbx + C64_PNTR]
    mov  [rel c64_con + CON_COL], rax
    lea  rax, [rbx + C64_TBLX]
    mov  [rel c64_con + CON_ROW], rax
    mov  dword [rel c64_con + CON_SC], 1
    lea  rdi, [rel c64_vars]
    mov  ecx, 26
    xor  eax, eax
    rep  stosq
    mov  dword [rel c64_len], 0
    lea  rax, [rel c64_chrout]
    mov  [rel con_out], rax
    mov  esi, 0x93
    call c64_chrout
    lea  rsi, [rel c64_banner]
    call c64_puts
    pop  rbx
    ret

; c64_input: rdi = self, esi = key → KEYD/NDX (10 entries)
c64_input:
    mov  rdi, [rel c64_mem]
    movzx eax, byte [rdi + C64_NDX]
    cmp  eax, 10
    jae  .x
    cmp  esi, 10
    jne  .k
    mov  esi, 13
.k:
    mov  [rdi + C64_KEYD + rax], sil
    inc  byte [rdi + C64_NDX]
.x:
    ret

; c64_step: rdi = self, esi = quanta. IRQ work (jiffy clock), then the
; keyboard: take keys from KEYD, echo, edit, RETURN evaluates the line.
c64_step:
    push rbx
    push r12
    mov  rbx, [rel c64_mem]
    lea  rax, [rel c64_chrout]
    mov  [rel con_out], rax
    ; jiffy clock $A0-$A2 (big-endian, 24 bits)
    add  byte [rbx + C64_TIME + 2], 1
    adc  byte [rbx + C64_TIME + 1], 0
    adc  byte [rbx + C64_TIME], 0
.key:
    movzx ecx, byte [rbx + C64_NDX]
    test ecx, ecx
    jz   .x
    movzx r12d, byte [rbx + C64_KEYD]     ; GETIN: first key
    xor  edx, edx
.sh:
    mov  al, [rbx + C64_KEYD + rdx + 1]
    mov  [rbx + C64_KEYD + rdx], al
    inc  edx
    cmp  edx, 9
    jb   .sh
    dec  byte [rbx + C64_NDX]
    cmp  r12d, 13
    je   .ret
    cmp  r12d, 0x14
    je   .del
    cmp  r12d, 8
    je   .del
    cmp  r12d, 0x7F
    je   .del
    cmp  r12d, 0x20
    jb   .key
    cmp  r12d, 0x7F
    jae  .key
    mov  eax, [rel c64_len]
    cmp  eax, 80
    jae  .key
    mov  ecx, r12d
    cmp  ecx, 'a'
    jb   .st
    cmp  ecx, 'z'
    ja   .st
    sub  ecx, 0x20
.st:
    lea  rdx, [rel c64_line]
    mov  [rdx + rax], cl
    inc  dword [rel c64_len]
    mov  esi, r12d
    call c64_chrout
    jmp  .key
.del:
    cmp  dword [rel c64_len], 0
    je   .key
    dec  dword [rel c64_len]
    mov  esi, 0x14
    call c64_chrout
    jmp  .key
.ret:
    mov  esi, 13
    call c64_chrout
    mov  eax, [rel c64_len]
    lea  rdx, [rel c64_line]
    mov  byte [rdx + rax], 0
    mov  dword [rel c64_len], 0
    call c64_exec
    jmp  .key
.x:
    xor  eax, eax
    pop  r12
    pop  rbx
    ret

; c64_observe: rdi = self, rsi = surface, edx = cols, ecx = rows
; screen RAM ($0400) → ASCII surface, read-only (the C dialect's mapping)
c64_observe:
    push rbx
    mov  rbx, [rel c64_mem]
    imul edx, ecx
    cmp  edx, FC_COLS*FC_ROWS
    jbe  .n
    mov  edx, FC_COLS*FC_ROWS
.n:
    xor  ecx, ecx
.l:
    cmp  ecx, edx
    jae  .x
    movzx eax, byte [rbx + C64_SCREEN + rcx]
    test eax, eax
    jnz  .a
    mov  eax, '@'
    jmp  .s
.a:
    cmp  eax, 0x1A
    ja   .b
    add  eax, 'A' - 1
    jmp  .s
.b:
    cmp  eax, 0x3F
    jbe  .s
    mov  eax, ' '
.s:
    mov  [rsi + rcx], al
    inc  ecx
    jmp  .l
.x:
    pop  rbx
    ret

; ── direct-mode evaluator ───────────────────────────────────────────────────
; c64_exec: evaluates c64_line, prints READY. (or ?xx ERROR then READY.)
c64_exec:
    push rbx
    push r12
    push r13
    mov  dword [rel c64_err], 0
    lea  rsi, [rel c64_line]
    call c64_skip
    cmp  byte [rsi], 0
    je   .done                           ; empty line: no READY.
    lea  rdi, [rel k_print]
    call c64_kw
    jnc  .print
    cmp  byte [rsi], '?'
    jne  .np
    inc  rsi
    jmp  .print
.np:
    lea  rdi, [rel k_poke]
    call c64_kw
    jnc  .poke
    lea  rdi, [rel k_new]
    call c64_kw
    jnc  .new
    lea  rdi, [rel k_clr]
    call c64_kw
    jnc  .new
    lea  rdi, [rel k_let]
    call c64_kw
    call c64_skip
    movzx eax, byte [rsi]
    cmp  eax, 'A'
    jb   .syn
    cmp  eax, 'Z'
    ja   .syn
    lea  r12d, [rax - 'A']
    inc  rsi
.vn:                                     ; ignore further name characters
    movzx eax, byte [rsi]
    cmp  eax, 'A'
    jb   .vd
    cmp  eax, 'Z'
    jbe  .vs
.vd:
    cmp  eax, '0'
    jb   .ve
    cmp  eax, '9'
    ja   .ve
.vs:
    inc  rsi
    jmp  .vn
.ve:
    call c64_skip
    cmp  byte [rsi], '='
    jne  .syn
    inc  rsi
    call c64_expr
    cmp  dword [rel c64_err], 0
    jne  .err
    call c64_skip
    cmp  byte [rsi], 0
    jne  .syn
    lea  rdx, [rel c64_vars]
    mov  [rdx + r12*8], rax
    jmp  .ready
.new:
    lea  rdi, [rel c64_vars]
    mov  ecx, 26
    xor  eax, eax
    rep  stosq
    jmp  .ready
.poke:
    call c64_expr
    mov  r12, rax
    call c64_skip
    cmp  byte [rsi], ','
    jne  .syn
    inc  rsi
    call c64_expr
    cmp  dword [rel c64_err], 0
    jne  .err
    mov  r13, rax
    call c64_skip
    cmp  byte [rsi], 0
    jne  .syn
    cmp  r12, 65535
    ja   .ill
    cmp  r13, 255
    ja   .ill
    mov  rdx, [rel c64_mem]
    mov  [rdx + r12], r13b
    jmp  .ready
.print:
    xor  r12d, r12d                      ; 1 = suppress final newline
.pl:
    call c64_skip
    movzx eax, byte [rsi]
    test eax, eax
    jz   .pe
    cmp  eax, '"'
    je   .str
    cmp  eax, ';'
    je   .semi
    cmp  eax, ','
    je   .comma
    call c64_expr
    cmp  dword [rel c64_err], 0
    jne  .err
    mov  rbx, rax
    test rbx, rbx
    js   .neg
    push rsi
    mov  esi, ' '
    call c64_chrout
    pop  rsi
.neg:
    mov  rax, rbx
    push rsi
    lea  rdi, [rel c64_con]
    lea  rcx, [rel c64_chrout]
    mov  [rel con_out], rcx
    call con_putdec_c64
    mov  esi, ' '
    call c64_chrout
    pop  rsi
    xor  r12d, r12d
    jmp  .pl
.str:
    inc  rsi
.sl:
    movzx eax, byte [rsi]
    test eax, eax
    jz   .se
    inc  rsi
    cmp  eax, '"'
    je   .se
    push rsi
    mov  esi, eax
    call c64_chrout
    pop  rsi
    jmp  .sl
.se:
    xor  r12d, r12d
    jmp  .pl
.semi:
    inc  rsi
    mov  r12d, 1
    jmp  .pl
.comma:
    inc  rsi
    mov  r12d, 1
.tab:                                    ; to the next 10-column zone
    push rsi
    mov  esi, ' '
    call c64_chrout
    pop  rsi
    mov  rdx, [rel c64_mem]
    movzx eax, byte [rdx + C64_PNTR]
    xor  edx, edx
    mov  ecx, 10
    div  ecx
    test edx, edx
    jnz  .tab
    jmp  .pl
.pe:
    test r12d, r12d
    jnz  .ready
    mov  esi, 13
    call c64_chrout
    jmp  .ready
.ill:
    lea  rsi, [rel e_ill]
    jmp  .emsg
.syn:
    mov  dword [rel c64_err], 1
.err:
    lea  rsi, [rel e_syn]
    cmp  dword [rel c64_err], 2
    jne  .emsg
    lea  rsi, [rel e_div]
.emsg:
    call c64_puts
.ready:
    mov  rdx, [rel c64_mem]
    cmp  byte [rdx + C64_PNTR], 0
    je   .rd
    mov  esi, 13
    call c64_chrout
.rd:
    lea  rsi, [rel c64_ready]
    call c64_puts
.done:
    pop  r13
    pop  r12
    pop  rbx
    ret

con_putdec_c64:                          ; rax ≥ 0 or < 0 → digits via CHROUT
    jmp  con_putdec

c64_skip:
    cmp  byte [rsi], ' '
    jne  .x
    inc  rsi
    jmp  c64_skip
.x:
    ret

; c64_kw: rsi = text, rdi = keyword. CF=0 and rsi advanced if it matches.
c64_kw:
    push rsi
    push rdi
    call c64_skip
.l:
    mov  al, [rdi]
    test al, al
    jz   .yes
    cmp  al, [rsi]
    jne  .no
    inc  rsi
    inc  rdi
    jmp  .l
.yes:
    pop  rdi
    add  rsp, 8                          ; keep the advanced rsi
    clc
    ret
.no:
    pop  rdi
    pop  rsi
    stc
    ret

; expression: rsi = text → rax ; c64_err = 1 syntax, 2 division by zero
c64_expr:
    push rbx
    call c64_term
.l:
    call c64_skip
    movzx ecx, byte [rsi]
    cmp  ecx, '+'
    je   .op
    cmp  ecx, '-'
    jne  .x
.op:
    inc  rsi
    mov  rbx, rax
    push rcx
    call c64_term
    pop  rcx
    cmp  ecx, '+'
    jne  .sub
    add  rax, rbx
    jmp  .l
.sub:
    sub  rbx, rax
    mov  rax, rbx
    jmp  .l
.x:
    pop  rbx
    ret

c64_term:
    push rbx
    call c64_factor
.l:
    call c64_skip
    movzx ecx, byte [rsi]
    cmp  ecx, '*'
    je   .op
    cmp  ecx, '/'
    jne  .x
.op:
    inc  rsi
    mov  rbx, rax
    push rcx
    call c64_factor
    pop  rcx
    cmp  ecx, '*'
    jne  .div
    imul rax, rbx
    jmp  .l
.div:
    test rax, rax
    jnz  .dv
    mov  dword [rel c64_err], 2
    xor  eax, eax
    jmp  .l
.dv:
    xchg rax, rbx
    cqo
    idiv rbx
    jmp  .l
.x:
    pop  rbx
    ret

c64_factor:
    call c64_skip
    movzx eax, byte [rsi]
    cmp  eax, '-'
    jne  .np
    inc  rsi
    call c64_factor
    neg  rax
    ret
.np:
    cmp  eax, '('
    jne  .nb
    inc  rsi
    call c64_expr
    call c64_skip
    cmp  byte [rsi], ')'
    jne  .syn
    inc  rsi
    ret
.nb:
    cmp  eax, '0'
    jb   .nn
    cmp  eax, '9'
    ja   .nn
    xor  eax, eax
.dg:
    movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .dd
    imul rax, rax, 10
    add  rax, rcx
    inc  rsi
    jmp  .dg
.dd:
    ret
.nn:
    push rdi
    lea  rdi, [rel k_peek]
    call c64_kw
    pop  rdi
    jc   .nk
    call c64_skip
    cmp  byte [rsi], '('
    jne  .syn
    inc  rsi
    call c64_expr
    call c64_skip
    cmp  byte [rsi], ')'
    jne  .syn
    inc  rsi
    and  eax, 0xFFFF
    mov  rdx, [rel c64_mem]
    movzx eax, byte [rdx + rax]
    ret
.nk:
    push rdi
    lea  rdi, [rel k_ti]
    call c64_kw
    pop  rdi
    jc   .nv
    mov  rdx, [rel c64_mem]
    movzx eax, byte [rdx + C64_TIME]
    shl  eax, 8
    mov  al, [rdx + C64_TIME + 1]
    shl  eax, 8
    mov  al, [rdx + C64_TIME + 2]
    ret
.nv:
    movzx eax, byte [rsi]
    cmp  eax, 'A'
    jb   .syn
    cmp  eax, 'Z'
    ja   .syn
    sub  eax, 'A'
    inc  rsi
.vn:
    movzx ecx, byte [rsi]
    cmp  ecx, 'A'
    jb   .vd
    cmp  ecx, 'Z'
    jbe  .vs
.vd:
    cmp  ecx, '0'
    jb   .ve
    cmp  ecx, '9'
    ja   .ve
.vs:
    inc  rsi
    jmp  .vn
.ve:
    lea  rdx, [rel c64_vars]
    mov  rax, [rdx + rax*8]
    ret
.syn:
    mov  dword [rel c64_err], 1
    xor  eax, eax
    ret

; ════════════════════════════════════════════════════════════════════════════
; Alpine face (self = its FaceNode, for the lattice)
; ════════════════════════════════════════════════════════════════════════════

alp_putc:                                ; esi = char
    push rdi
    lea  rdi, [rel alp_con]
    call con_putc
    pop  rdi
    ret

alp_puts:                                ; rsi = string
    push rdi
    lea  rax, [rel alp_putc]
    mov  [rel con_out], rax
    lea  rdi, [rel alp_con]
    call con_puts
    pop  rdi
    ret

alp_init:                                ; rdi = self (the FaceNode)
    push rbx
    mov  [rel alp_face], rdi
    lea  rax, [rel alp_scr]
    mov  [rel alp_con + CON_SCR], rax
    lea  rax, [rel alp_col]
    mov  [rel alp_con + CON_COL], rax
    lea  rax, [rel alp_row]
    mov  [rel alp_con + CON_ROW], rax
    mov  dword [rel alp_con + CON_SC], 0
    mov  dword [rel alp_len], 0
    mov  dword [rel alp_nk], 0
    ; hostname = phi-fold of slots[0..3]
    mov  rbx, [rel alp_face]
    xor  eax, eax
    lea  rsi, [rbx + FN_LATTICE]
    mov  ecx, 16
    call face_fold
    mov  [rel alp_host], eax
    mov  esi, 0x93
    call alp_putc
    lea  rsi, [rel a_boot1]
    call alp_puts
    lea  rsi, [rel a_boot2]
    call alp_puts
    call alp_hostname
    mov  esi, 13
    call alp_putc
    lea  rsi, [rel a_boot3]
    call alp_puts
    call alp_prompt
    pop  rbx
    ret

alp_hostname:
    push rdi
    lea  rsi, [rel a_phi]
    call alp_puts
    lea  rdi, [rel alp_con]
    mov  eax, [rel alp_host]
    call con_puthex32
    pop  rdi
    ret

alp_prompt:
    call alp_hostname
    lea  rsi, [rel a_prompt]
    jmp  alp_puts

alp_input:                               ; rdi = self, esi = key
    mov  eax, [rel alp_nk]
    cmp  eax, 16
    jae  .x
    lea  rdx, [rel alp_kbuf]
    mov  [rdx + rax], sil
    inc  dword [rel alp_nk]
.x:
    ret

alp_step:                                ; rdi = self, esi = quanta
    push rbx
    push r12
    lea  rax, [rel alp_putc]
    mov  [rel con_out], rax
    xor  ebx, ebx
.k:
    cmp  ebx, [rel alp_nk]
    jae  .d
    lea  rdx, [rel alp_kbuf]
    movzx r12d, byte [rdx + rbx]
    inc  ebx
    cmp  r12d, 13
    je   .ret
    cmp  r12d, 10
    je   .ret
    cmp  r12d, 8
    je   .del
    cmp  r12d, 0x7F
    je   .del
    cmp  r12d, 0x20
    jb   .k
    cmp  r12d, 0x7F
    jae  .k
    mov  eax, [rel alp_len]
    cmp  eax, 80
    jae  .k
    lea  rdx, [rel alp_line]
    mov  [rdx + rax], r12b
    inc  dword [rel alp_len]
    mov  esi, r12d
    call alp_putc
    jmp  .k
.del:
    cmp  dword [rel alp_len], 0
    je   .k
    dec  dword [rel alp_len]
    mov  esi, 8
    call alp_putc
    jmp  .k
.ret:
    mov  esi, 13
    call alp_putc
    mov  eax, [rel alp_len]
    lea  rdx, [rel alp_line]
    mov  byte [rdx + rax], 0
    mov  dword [rel alp_len], 0
    call alp_exec
    call alp_prompt
    jmp  .k
.d:
    mov  dword [rel alp_nk], 0
    xor  eax, eax
    pop  r12
    pop  rbx
    ret

alp_observe:                             ; rdi=self rsi=surface edx=cols ecx=rows
    imul edx, ecx
    cmp  edx, FC_COLS*FC_ROWS
    jbe  .n
    mov  edx, FC_COLS*FC_ROWS
.n:
    xor  ecx, ecx
    lea  rdi, [rel alp_scr]
.l:
    cmp  ecx, edx
    jae  .x
    mov  al, [rdi + rcx]
    mov  [rsi + rcx], al
    inc  ecx
    jmp  .l
.x:
    ret

; alp_word: rsi = line, rdi = word → CF=0 and rsi past the word (+space) if match
alp_word:
    push rsi
    push rdi
.l:
    mov  al, [rdi]
    test al, al
    jz   .end
    cmp  al, [rsi]
    jne  .no
    inc  rsi
    inc  rdi
    jmp  .l
.end:
    mov  al, [rsi]
    test al, al
    jz   .yes
    cmp  al, ' '
    jne  .no
.sp:
    cmp  byte [rsi], ' '
    jne  .yes
    inc  rsi
    jmp  .sp
.yes:
    pop  rdi
    add  rsp, 8
    clc
    ret
.no:
    pop  rdi
    pop  rsi
    stc
    ret

alp_exec:
    push rbx
    lea  rsi, [rel alp_line]
.sk:
    cmp  byte [rsi], ' '
    jne  .go
    inc  rsi
    jmp  .sk
.go:
    cmp  byte [rsi], 0
    je   .x
    lea  rdi, [rel a_echo]
    call alp_word
    jc   .n1
    call alp_puts
    jmp  .nl
.n1:
    lea  rdi, [rel a_hostname]
    call alp_word
    jc   .n2
    call alp_hostname
    jmp  .nl
.n2:
    lea  rdi, [rel a_uname]
    call alp_word
    jc   .n3
    lea  rsi, [rel a_uname_out]
    call alp_puts
    jmp  .x
.n3:
    lea  rdi, [rel a_help]
    call alp_word
    jc   .n4
    lea  rsi, [rel a_help_out]
    call alp_puts
    jmp  .x
.n4:
    lea  rdi, [rel a_clear]
    call alp_word
    jc   .n5
    mov  esi, 0x93
    call alp_putc
    jmp  .x
.n5:
    lea  rdi, [rel a_ls]
    call alp_word
    jc   .n6
    lea  rsi, [rel a_ls_out]
    call alp_puts
    jmp  .x
.n6:
    lea  rdi, [rel a_cat]
    call alp_word
    jc   .nf
    mov  rbx, rsi
    lea  rdi, [rel a_state]
    call alp_word
    jnc  .state
    mov  rsi, rbx
    lea  rdi, [rel a_slots]
    mov  rdx, rsi
.pf:                                     ; prefix /lattice/slots/
    mov  al, [rdi]
    test al, al
    jz   .num
    cmp  al, [rsi]
    jne  .nofile
    inc  rsi
    inc  rdi
    jmp  .pf
.num:
    xor  eax, eax
    xor  ecx, ecx
.nd:
    movzx edx, byte [rsi]
    sub  edx, '0'
    cmp  edx, 9
    ja   .ne
    imul eax, eax, 10
    add  eax, edx
    inc  rsi
    inc  ecx
    jmp  .nd
.ne:
    test ecx, ecx
    jz   .nofile
    cmp  byte [rsi], 0
    jne  .nofile
    cmp  eax, 128
    jae  .nofile
    mov  rdx, [rel alp_face]
    mov  eax, [rdx + FN_LATTICE + rax*4]
    push rax
    lea  rsi, [rel a_0x]
    call alp_puts
    pop  rax
    lea  rdi, [rel alp_con]
    call con_puthex32
    jmp  .nl
.state:
    mov  rbx, [rel alp_face]
    lea  rsi, [rel a_st_host]
    call alp_puts
    call alp_hostname
    lea  rsi, [rel a_st_n]
    call alp_puts
    lea  rsi, [rel a_st_tick]
    call alp_puts
    mov  eax, [rbx + FN_TICK]
    lea  rdi, [rel alp_con]
    call con_puthex32
    lea  rsi, [rel a_st_lock]
    call alp_puts
    mov  eax, [rbx + FN_LOCK]
    lea  rdi, [rel alp_con]
    call con_putdec
    lea  rsi, [rel a_st_gen]
    call alp_puts
    lea  rsi, [rbx + FN_GENOME]
    call alp_puts
    jmp  .nl
.nofile:
    lea  rsi, [rel a_cat_err]
    call alp_puts
    mov  rsi, rbx
    call alp_puts
    lea  rsi, [rel a_cat_err2]
    call alp_puts
    jmp  .x
.nf:
    lea  rsi, [rel a_sh]
    call alp_puts
    lea  rsi, [rel alp_line]
.sk2:
    cmp  byte [rsi], ' '
    jne  .sk3
    inc  rsi
    jmp  .sk2
.sk3:
    mov  rbx, rsi
.w:                                      ; first word only
    cmp  byte [rbx], ' '
    je   .we
    cmp  byte [rbx], 0
    je   .we
    movzx esi, byte [rbx]
    call alp_putc
    inc  rbx
    jmp  .w
.we:
    lea  rsi, [rel a_nf]
    call alp_puts
    jmp  .x
.nl:
    mov  esi, 13
    call alp_putc
.x:
    pop  rbx
    ret

section .rodata
c64_banner: db 13,"  **** HDGL-SUBSTRATE-RF C64 FACE ****",13,13
            db " NATIVE ASM: NO ROMS, NO 6502 EMULATOR",13,13
c64_ready:  db "READY.",13,0
e_syn:      db "?SYNTAX  ERROR",13,0
e_div:      db "?DIVISION BY ZERO  ERROR",13,0
e_ill:      db "?ILLEGAL QUANTITY  ERROR",13,0
k_print:    db "PRINT",0
k_poke:     db "POKE",0
k_new:      db "NEW",0
k_clr:      db "CLR",0
k_let:      db "LET",0
k_peek:     db "PEEK",0
k_ti:       db "TI",0
a_boot1:    db "alpine face: native asm, no Linux kernel",0
a_boot2:    db "[lattice] Hostname: ",0
a_boot3:    db "[lattice] /run/lattice: 128 live slots",13,0
a_phi:      db "phi4096-",0
a_prompt:   db ":~# ",0
a_echo:     db "echo",0
a_hostname: db "hostname",0
a_uname:    db "uname",0
a_uname_out: db "HDGL-Substrate-RF alpine-face x86_64",13,0
a_help:     db "help",0
a_help_out: db "echo hostname uname ls cat clear help",13
            db "exit (back to Router64-RF)",13,0
a_clear:    db "clear",0
a_ls:       db "ls",0
a_ls_out:   db "lattice  run",13,0
a_cat:      db "cat",0
a_state:    db "/run/lattice/state",0
a_slots:    db "/lattice/slots/",0
a_0x:       db "0x",0
a_st_host:  db "LATTICE_HOST=",0
a_st_n:     db 13,"LATTICE_N=128",13,0
a_st_tick:  db "LATTICE_TICK=0x",0
a_st_lock:  db 13,"LATTICE_LOCK=",0
a_st_gen:   db 13,"LATTICE_GENOME=",0
a_cat_err:  db "cat: can't open '",0
a_cat_err2: db "'",13,0
a_sh:       db "sh: ",0
a_nf:       db ": not found",13,0

section .bss
alignb 8
con_out:    resq 1
c64_mem:    resq 1
c64_con:    resb 32
c64_vars:   resq 26
c64_len:    resd 1
c64_err:    resd 1
HIRES c64_line, 96                      ; (high bss: low memory is full)
alp_face:   resq 1
alp_con:    resb 32
alp_host:   resd 1
alp_len:    resd 1
alp_nk:     resd 1
alp_col:    resb 1
alp_row:    resb 1
alp_kbuf:   resb 16
HIRES alp_line, 96                      ; (high bss: low memory is full)
HIRES alp_scr, FC_COLS*FC_ROWS                 ; (high bss: low memory is full)
section .text
