; ════════════════════════════════════════════════════════════════════════════
; world.asm — the human-friendly way into the private mutable faces
;
; Josef: "Private mutable faces take up an address in this digital "world",
; MUD for to help with our HDGL SQL human-friendly mutable faces". After
; Frontierland's mud_terminal (n s e w, look, map, get, inv, talk, help,
; quit): the world is the lattice's 64 rooms, 8 strands across (point, line,
; triangle, tetrahedron, pentachoron, hexacross, heptacube, octacube: the
; HDGL-SQL strands) by 8 octaves down. Each room is kept by a live core
; (cores.asm) and can hold one private mutable face at
; zchg://lattice/temple/<strand><octave>, its C: in HDGL-SQL table
; temple_<strand><octave>. `get` makes the room's face yours (the next
; `moire templeos new` runs in it); `talk` says words over the sound link.
;
;   world        enter; then n s e w, look, map, get, inv, talk <words>,
;                help, quit
; ════════════════════════════════════════════════════════════════════════════

section .text

wd_enter:
    mov  byte [rel wd_on], 1
    lea  rax, [rel wd_prompt]
    mov  [rel sub_prompt], rax
    cmp  byte [rel wd_placed], 0
    jne  .p
    mov  byte [rel wd_placed], 1
    mov  byte [rel wd_x], 3
    mov  byte [rel wd_y], 3
.p: lea  rsi, [rel wd_m_in]
    call sub_puts
    jmp  wd_look

; wd_line: rsi = a line while in the world
wd_line:
.sk:cmp  byte [rsi], ' '
    jne  .g
    inc  rsi
    jmp  .sk
.g: mov  al, [rsi]
    mov  ah, [rsi + 1]
    cmp  ah, ' '                         ; one-letter moves (and their words)
    ja   .word
    cmp  al, 'n'
    je   .n
    cmp  al, 's'
    je   .s
    cmp  al, 'e'
    je   .e
    cmp  al, 'w'
    je   .w
    cmp  al, 'l'
    je   wd_look
    cmp  al, 'm'
    je   wd_map
    cmp  al, 'i'
    je   wd_inv
    cmp  al, 'q'
    je   .quit
    cmp  al, 0
    je   .x
    jmp  .help
.word:
    lea  rdi, [rel wd_w_north]
    call sub_word
    test eax, eax
    jnz  .n
    lea  rdi, [rel wd_w_south]
    call sub_word
    test eax, eax
    jnz  .s
    lea  rdi, [rel wd_w_east]
    call sub_word
    test eax, eax
    jnz  .e
    lea  rdi, [rel wd_w_west]
    call sub_word
    test eax, eax
    jnz  .w
    lea  rdi, [rel wd_w_look]
    call sub_word
    test eax, eax
    jnz  wd_look
    lea  rdi, [rel wd_w_map]
    call sub_word
    test eax, eax
    jnz  wd_map
    lea  rdi, [rel wd_w_get]
    call sub_word
    test eax, eax
    jnz  wd_get
    lea  rdi, [rel wd_w_take]
    call sub_word
    test eax, eax
    jnz  wd_get
    lea  rdi, [rel wd_w_inv]
    call sub_word
    test eax, eax
    jnz  wd_inv
    lea  rdi, [rel wd_w_inv2]
    call sub_word
    test eax, eax
    jnz  wd_inv
    lea  rdi, [rel wd_w_talk]
    call sub_word
    test eax, eax
    jnz  wd_talk
    lea  rdi, [rel wd_w_quit]
    call sub_word
    test eax, eax
    jnz  .quit
    lea  rdi, [rel wd_w_exit]
    call sub_word
    test eax, eax
    jnz  .quit
.help:
    lea  rsi, [rel wd_m_help]
    jmp  sub_puts
.n: cmp  byte [rel wd_y], 0
    je   .wall
    dec  byte [rel wd_y]
    jmp  wd_look
.s: cmp  byte [rel wd_y], 7
    je   .wall
    inc  byte [rel wd_y]
    jmp  wd_look
.e: cmp  byte [rel wd_x], 7
    je   .wall
    inc  byte [rel wd_x]
    jmp  wd_look
.w: cmp  byte [rel wd_x], 0
    je   .wall
    dec  byte [rel wd_x]
    jmp  wd_look
.wall:
    lea  rsi, [rel wd_m_wall]
    jmp  sub_puts
.quit:
    mov  byte [rel wd_on], 0
    mov  qword [rel sub_prompt], 0
    lea  rsi, [rel wd_m_out]
    jmp  sub_puts
.x: ret

; wd_name: the room here → wd_nbuf "<strand><octave>", wd_pbuf "<strand>-<octave>"
wd_name:
    movzx eax, byte [rel wd_x]
    lea  rsi, [rel wd_strands]
    mov  rsi, [rsi + rax*8]
    lea  rdi, [rel wd_nbuf]
    lea  rdx, [rel wd_pbuf]
.c: lodsb
    test al, al
    jz   .d
    stosb
    mov  [rdx], al
    inc  rdx
    jmp  .c
.d: mov  al, [rel wd_y]
    add  al, '0'
    stosb
    mov  byte [rdi], 0
    mov  byte [rdx], '-'
    mov  [rdx + 1], al
    mov  byte [rdx + 2], 0
    ret

wd_room:                                 ; → eax = room index x + 8y
    movzx eax, byte [rel wd_y]
    shl  eax, 3
    movzx ecx, byte [rel wd_x]
    add  eax, ecx
    ret

; wd_rows: rows in this room's face table → eax (-1 = no face here yet)
wd_rows:
    mov  dword [rel wd_cnt], -1
    mov  byte [rel wd_cst], 0
    call td_load                         ; the store open (as C: does)
    cmp  byte [rel td_loaded], 0
    je   .x
    mov  byte [rel wd_has], 0            ; its schema record there at all?
    lea  rdi, [rel td_lbuf]
    lea  rsi, [rel wd_l_schema]
    call td_cpy
    lea  rsi, [rel wd_nbuf]
    call td_cpy
    mov  byte [rdi], 0
    lea  rsi, [rel td_lbuf]
    lea  rax, [rel wd_hsink]
    call td_sql
    cmp  byte [rel wd_has], 0
    je   .x
    lea  rdi, [rel td_lbuf]
    lea  rsi, [rel wd_l_count]
    call td_cpy
    lea  rsi, [rel wd_nbuf]
    call td_cpy
    mov  byte [rdi], 0
    lea  rsi, [rel td_lbuf]
    lea  rax, [rel wd_csink]
    call td_sql
.x: mov  eax, [rel wd_cnt]
    ret
wd_hsink:                                ; a record printed: it has a "{"
    cmp  al, '{'
    jne  .x
    mov  byte [rel wd_has], 1
.x: ret
wd_csink:                                ; the count's digits (a line of them)
    cmp  al, '0'
    jb   .nd
    cmp  al, '9'
    ja   .nd
    cmp  byte [rel wd_cst], 2
    je   .r
    cmp  byte [rel wd_cst], 0
    jne  .a
    mov  dword [rel wd_cnt], 0
    mov  byte [rel wd_cst], 1
.a: push rax
    push rdx
    movzx eax, al
    sub  eax, '0'
    mov  edx, [rel wd_cnt]
    imul edx, edx, 10
    add  edx, eax
    mov  [rel wd_cnt], edx
    pop  rdx
    pop  rax
    ret
.nd:cmp  byte [rel wd_cst], 1            ; anything after the number ends it;
    jne  .ne                             ; a letter first means an error line
    mov  byte [rel wd_cst], 2
    ret
.ne:cmp  al, 'A'
    jb   .r
    mov  byte [rel wd_cst], 2
.r: ret

wd_look:
    call wd_name
    lea  rsi, [rel wd_m_at]
    call sub_puts
    lea  rsi, [rel wd_pbuf]
    call sub_puts
    lea  rsi, [rel wd_m_at2]
    call sub_puts
    movzx eax, byte [rel wd_x]
    call sub_putdec
    lea  rsi, [rel wd_m_at3]
    call sub_puts
    movzx eax, byte [rel wd_y]
    call sub_putdec
    lea  rsi, [rel wd_m_at4]
    call sub_puts
    call wd_room
    movzx eax, byte [cr_owner + rax]
    call sub_putdec
    lea  rsi, [rel wd_m_at5]
    call sub_puts
    call wd_rows
    cmp  eax, -1
    je   .none
    push rax
    lea  rsi, [rel wd_m_face]
    call sub_puts
    lea  rsi, [rel wd_nbuf]
    call sub_puts
    lea  rsi, [rel wd_m_face2]
    call sub_puts
    pop  rax
    call sub_putdec
    lea  rsi, [rel wd_m_face3]
    call sub_puts
    jmp  .mine
.none:
    lea  rsi, [rel wd_m_noface]
    call sub_puts
    lea  rsi, [rel wd_nbuf]
    call sub_puts
    lea  rsi, [rel wd_m_noface2]
    call sub_puts
.mine:
    lea  rsi, [rel wd_nbuf]              ; yours?
    lea  rdi, [rel td_name]
.c: mov  al, [rsi]
    cmp  al, [rdi]
    jne  .ex
    inc  rsi
    inc  rdi
    test al, al
    jnz  .c
    lea  rsi, [rel wd_m_yours]
    call sub_puts
.ex:lea  rsi, [rel wd_m_exits]
    call sub_puts
    cmp  byte [rel wd_y], 0
    je   .e1
    lea  rsi, [rel wd_m_xn]
    call sub_puts
.e1:cmp  byte [rel wd_y], 7
    je   .e2
    lea  rsi, [rel wd_m_xs]
    call sub_puts
.e2:cmp  byte [rel wd_x], 7
    je   .e3
    lea  rsi, [rel wd_m_xe]
    call sub_puts
.e3:cmp  byte [rel wd_x], 0
    je   .e4
    lea  rsi, [rel wd_m_xw]
    call sub_puts
.e4:mov  al, 10
    jmp  sub_putc

wd_map:
    push rbx
    push r12
    lea  rsi, [rel wd_m_map]
    call sub_puts
    xor  r12d, r12d                      ; octave (row)
.r: mov  al, ' '
    call sub_putc
    mov  al, ' '
    call sub_putc
    mov  al, '0'
    add  al, r12b
    call sub_putc
    mov  al, ' '
    call sub_putc
    xor  ebx, ebx
.c: mov  al, ' '
    call sub_putc
    cmp  bl, [rel wd_x]
    jne  .k
    cmp  r12b, [rel wd_y]
    jne  .k
    mov  al, '@'
    call sub_putc
    jmp  .nx
.k: mov  eax, r12d                       ; the keeper core of the room
    shl  eax, 3
    add  eax, ebx
    movzx eax, byte [cr_owner + rax]
    cmp  eax, 9
    jbe  .d
    mov  eax, 'X' - '0'
.d: add  al, '0'
    call sub_putc
.nx:inc  ebx
    cmp  ebx, 8
    jb   .c
    mov  al, 10
    call sub_putc
    inc  r12d
    cmp  r12d, 8
    jb   .r
    lea  rsi, [rel wd_m_map2]
    call sub_puts
    pop  r12
    pop  rbx
    ret

wd_get:
    call wd_name
    lea  rdi, [rel td_lbuf + 80]         ; " <name>" for td_cmd
    mov  byte [rdi], ' '
    inc  rdi
    lea  rsi, [rel wd_nbuf]
    call td_cpy
    mov  byte [rdi], 0
    lea  rsi, [rel td_lbuf + 80]
    call td_cmd
    call td_load                         ; its table made now: the room holds it
    lea  rsi, [rel wd_m_got]
    jmp  sub_puts

wd_inv:
    lea  rsi, [rel wd_m_inv]
    call sub_puts
    call td_nm0
    lea  rsi, [rel td_name]
    call sub_puts
    lea  rsi, [rel wd_m_inv2]
    call sub_puts
    mov  eax, [rel hw_nclaim]
    call sub_putdec
    lea  rsi, [rel wd_m_inv3]
    jmp  sub_puts

wd_talk:                                 ; rsi = "talk <words>" → say <words>
    add  rsi, 4
    lea  rdi, [rel wd_say]
    mov  dword [rdi], 'say '
    add  rdi, 4
    mov  ecx, 200
.c: lodsb
    stosb
    test al, al
    jz   .go
    loop .c
    mov  byte [rdi], 0
.go:mov  byte [rel wd_on], 0             ; the shell runs it as typed
    lea  rsi, [rel wd_say]
    call sub_dispatch
    mov  byte [rel wd_on], 1
    ret

section .rodata
wd_prompt:   db "world> ",0
wd_strands:  dq wd_s0, wd_s1, wd_s2, wd_s3, wd_s4, wd_s5, wd_s6, wd_s7
wd_s0:       db "point",0
wd_s1:       db "line",0
wd_s2:       db "triangle",0
wd_s3:       db "tetrahedron",0
wd_s4:       db "pentachoron",0
wd_s5:       db "hexacross",0
wd_s6:       db "heptacube",0
wd_s7:       db "octacube",0
wd_w_north:  db "north",0
wd_w_south:  db "south",0
wd_w_east:   db "east",0
wd_w_west:   db "west",0
wd_w_look:   db "look",0
wd_w_map:    db "map",0
wd_w_get:    db "get",0
wd_w_take:   db "take",0
wd_w_inv:    db "inv",0
wd_w_inv2:   db "inventory",0
wd_w_talk:   db "talk",0
wd_w_quit:   db "quit",0
wd_w_exit:   db "exit",0
wd_l_schema: db "sql get __schema/temple_",0
wd_l_count:  db "sql SELECT COUNT(*) FROM temple_",0
wd_m_in:     db "The lattice's world: 64 rooms, 8 strands across by 8 octaves down. Each room is kept by a live core and can hold a private mutable face.",10,0
wd_m_out:    db "You leave the world (back to the shell).",10,0
wd_m_help:   db "n s e w (north south east west), look, map, get (this room's face becomes yours), inv, talk <words>, quit",10,0
wd_m_wall:   db "The lattice ends there.",10,0
wd_m_at:     db "You are in ",0
wd_m_at2:    db " (strand ",0
wd_m_at3:    db ", octave ",0
wd_m_at4:    db "), kept by core ",0
wd_m_at5:    db ".",10,0
wd_m_face:   db "A private face lives here: zchg://lattice/temple/",0
wd_m_face2:  db " (its C: holds ",0
wd_m_face3:  db " sectors in HDGL-SQL).",10,0
wd_m_noface: db "No face here yet: `get` makes zchg://lattice/temple/",0
wd_m_noface2:db " yours.",10,0
wd_m_yours:  db "It is yours: `moire templeos new` runs in it.",10,0
wd_m_exits:  db "Exits:",0
wd_m_xn:     db " N",0
wd_m_xs:     db " S",0
wd_m_xe:     db " E",0
wd_m_xw:     db " W",0
wd_m_map:    db "      point line tri tetra penta hexa hepta octa (strands), octaves down; @ = you, digits = the core that keeps the room",10,0
wd_m_map2:   db 0
wd_m_got:    db "This room's face is yours now. `moire templeos new` (from the shell) runs TempleOS in it.",10,0
wd_m_inv:    db "You hold the face zchg://lattice/temple/",0
wd_m_inv2:   db " and ",0
wd_m_inv3:   db " hardware claim(s) (`hw` lists them).",10,0

section .bss
wd_on:       resb 1
wd_placed:   resb 1
wd_x:        resb 1
wd_y:        resb 1
wd_cst:      resb 1
wd_has:      resb 1
alignb 4
wd_cnt:      resd 1
wd_nbuf:     resb 24
wd_pbuf:     resb 24
wd_say:      resb 216

section .text
