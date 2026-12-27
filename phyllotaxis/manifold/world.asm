; ════════════════════════════════════════════════════════════════════════════
; world.asm — the human-friendly way into the private mutable faces
;
; Josef: "Private mutable faces take up an address in this digital "world",
; MUD for to help with our HDGL SQL human-friendly mutable faces". After
; Frontierland's mud_terminal (n s e w, look, map, get, inv, talk, help,
; quit): the world is the lattice's 64 rooms, 8 strands across (point, line,
; triangle, tetrahedron, pentachoron, hexacross, heptacube, octacube: the
; HDGL-SQL strands) by 8 octaves down. The world is only human-friendly
; addresses and world building (Josef: hardware "removed from the MUD"): no
; core, port or device appears in it. Each room can hold one private mutable
; face at
; zchg://lattice/temple/<strand><octave>, its C: in HDGL-SQL table
; temple_<strand><octave>. `get` makes the room's face yours (the next
; `moire templeos new` runs in it); `talk` says words over the sound link.
;
;   world        enter; then n s e w u d, look, map [on|off], get, inv,
;                talk <words>, help, quit; in the Ark: gather, feed, pray,
;                who, stores, status, next day, next phase, open window,
;                send raven, send dove
;
; No death in the world (Josef): nothing in it dies or can be killed. The
; raven and the dove go forth from the window; nothing else leaves.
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
.p: call wd_ark_load                     ; the Ark off the stick (once)
    lea  rsi, [rel wd_m_in]
    call sub_puts
    lea  rsi, [rel wd_m_noark]           ; no Ark east: its reason said
    cmp  byte [rel wd_ark], 0
    je   .s
    lea  rsi, [rel wd_m_in_ark]
.s: call sub_puts
.l: call wd_beacon
    jmp  wd_look

; wd_line: rsi = a line while in the world
wd_line:
    call wd_tick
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
    cmp  al, 'u'
    je   .u
    cmp  al, 'd'
    je   .d
    cmp  al, 'l'
    je   wd_look
    cmp  al, 'm'
    je   wd_drawmap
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
    lea  rdi, [rel wd_w_up]
    call sub_word
    test eax, eax
    jnz  .u
    lea  rdi, [rel wd_w_down]
    call sub_word
    test eax, eax
    jnz  .d
    lea  rdi, [rel wd_w_map]
    call sub_word
    test eax, eax
    jnz  wd_mapcmd
    cmp  byte [rel wd_ark], 0            ; his Ark's commands
    je   .noark
    lea  rdi, [rel wd_w_gather]
    call sub_word
    test eax, eax
    jnz  wd_gather
    lea  rdi, [rel wd_w_feed]
    call sub_word
    test eax, eax
    jnz  wd_feed
    lea  rdi, [rel wd_w_pray]
    call sub_word
    test eax, eax
    jnz  wd_prayc
    lea  rdi, [rel wd_w_who]
    call sub_word
    test eax, eax
    jnz  wd_who
    lea  rdi, [rel wd_w_hh]
    call sub_word
    test eax, eax
    jnz  wd_who
    lea  rdi, [rel wd_w_stores]
    call sub_word
    test eax, eax
    jnz  wd_stores
    lea  rdi, [rel wd_w_status]
    call sub_word
    test eax, eax
    jnz  wd_status
    lea  rdi, [rel wd_w_nday]
    call sub_word
    test eax, eax
    jnz  wd_nextday
    lea  rdi, [rel wd_w_nph]
    call sub_word
    test eax, eax
    jnz  .nph
    lea  rdi, [rel wd_w_next]
    call sub_word
    test eax, eax
    jnz  .nph
    lea  rdi, [rel wd_w_owin]
    call sub_word
    test eax, eax
    jnz  .owin
    lea  rdi, [rel wd_w_raven]
    call sub_word
    test eax, eax
    jnz  wd_raven
    lea  rdi, [rel wd_w_dove]
    call sub_word
    test eax, eax
    jnz  wd_dove
.noark:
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
    lea  rdi, [rel wd_w_say]             ; say and chat: the same as talk
    call sub_word
    test eax, eax
    jnz  wd_talk
    lea  rdi, [rel wd_w_chat]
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
    xor  eax, eax                        ; HolyC on the lattice: seed, exec,
    cmp  byte [rel wd_vis], 0            ;   run (Josef's 07:36 wire commands)
    je   .hv
    mov  r8, [rel wd_vrow]
    mov  eax, [r8]                       ; (whose)
.hv:call hz_wcmd
    test eax, eax
    jnz  .x
    lea  rsi, [rel wd_m_help]
    call sub_puts
    cmp  byte [rel wd_ark], 0
    je   .x
    lea  rsi, [rel wd_m_help_ark]
    jmp  sub_puts
.n: xor  ebx, ebx                        ; N S E W Up Down
    jmp  wd_go
.s: mov  ebx, 1
    jmp  wd_go
.e: mov  ebx, 2
    jmp  wd_go
.w: mov  ebx, 3
    jmp  wd_go
.u: mov  ebx, 4
    jmp  wd_go
.d: mov  ebx, 5
    jmp  wd_go
.nph:mov al, 0xFF
    jmp  wd_phase_to
.owin:
    mov  al, 5                           ; Genesis 8:6
    jmp  wd_phase_to
.quit:
    mov  byte [rel wd_on], 0
    call fp_home                         ; the prompt of the face it was entered from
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
    push word [rel io_quiet]             ; quietly (io_quiet, io_catch kept): what opening the store says
    mov  byte [rel io_catch], 0          ;   is this console's, never a visitor's
    mov  byte [rel io_quiet], 1
    call td_load                         ; the store open (as C: does)
    pop  word [rel io_quiet]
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
    cmp  byte [rel wd_z], 0
    jne  wd_look_ark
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
.e4:                                     ; east of octacube-3: the ark's door
    cmp  byte [rel wd_x], 7
    jne  .e5
    cmp  byte [rel wd_y], 3
    jne  .e5
    cmp  byte [rel wd_ark], 0
    je   .e5
    lea  rsi, [rel wd_m_xark]
    call sub_puts
.e5:mov  al, 10
    call sub_putc
    jmp  wd_autumap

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
.k: mov  al, '.'                         ; a place (no machine behind it)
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
    lea  rsi, [rel wd_m_noface_ark]      ; faces live on the lattice
    cmp  byte [rel wd_z], 0
    jne  sub_puts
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
    jmp  sub_puts

wd_talk:                                 ; rsi = "talk|say|chat <words>" → say <words>
    call wd_listen
.w0:cmp  byte [rsi], ' '                 ; past the word, then the spaces
    jbe  .w1
    inc  rsi
    jmp  .w0
.w1:cmp  byte [rsi], ' '
    jne  .w2
    inc  rsi
    jmp  .w1
.w2:
    lea  rdi, [rel wd_say]
    mov  dword [rdi], 'say '
    add  rdi, 4
    cmp  byte [rel wd_vis], 0            ; a visitor's words carry who said them
    je   .nv
    push rsi
    lea  rsi, [rel wd_m_vsays]
.vp:lodsb
    test al, al
    jz   .vh
    stosb
    jmp  .vp
.vh:mov  rax, [rel wd_vrow]
    mov  eax, [rax]
    and  eax, 0x7FFFFFFF
    mov  ecx, 8
.vx:rol  eax, 4
    mov  edx, eax
    and  edx, 15
    add  dl, '0'
    cmp  dl, '9'
    jbe  .vd
    add  dl, 39
.vd:mov  [rdi], dl
    inc  rdi
    loop .vx
    mov  dword [rdi], '] sa'             ; "[visitor <id>] says: <words>", as the
    mov  dword [rdi + 4], 'ys: '         ;   relay writes it
    add  rdi, 8
    pop  rsi
    mov  ecx, 172
    jmp  .c
.nv:mov  ecx, 200
.c: lodsb
    stosb
    test al, al
    jz   .go
    loop .c
    mov  byte [rdi], 0
.go:cmp  byte [rel wd_vis], 0            ; a visitor: said on every link, the
    je   .sh                             ;   link's own notes on this console
    mov  al, [rel io_catch]
    push rax
    mov  byte [rel io_catch], 0
    call say_init
    lea  rsi, [rel wd_say + 4]
    call say_send
    pop  rax
    mov  [rel io_catch], al
    lea  rsi, [rel wd_m_yousay]
    call sub_puts
    lea  rsi, [rel wd_say + 4]
    call sub_puts
    mov  al, 10
    jmp  sub_putc
.sh:mov  byte [rel wd_on], 0             ; the shell runs it as typed
    lea  rsi, [rel wd_say]
    call sub_dispatch
    mov  byte [rel wd_on], 1
    ret


; ════════════════════════════════════════════════════════════════════════════
; The Ark, native to the world (Josef 2026-12-22: "upgrade our world. Although
; I provide python, refactor to native to world please"). His Monolith VI: the
; ark's three stories over the lattice, 113 pair-stalls, the 8 of the household of Noah's
; household tending them on a heartbeat, the flood's phases, the raven and the
; dove. The words and the layout are data (world_ark.asm, generated from his
; text by tools/world/gen_world_ark.py), read off the stick at WORLD_LBA into
; WD_WA when the world is first entered. Each story is a grid 15 wide and 7
; deep: the passage is row 3, the ladder (Up, Down) at column 7, the door at
; the lower passage's west end, east of the lattice's octacube-3.
; A cell = level*105 + y*15 + x (level 0 is the lattice, 1-3 the stories,
; 4 the window above).
; ════════════════════════════════════════════════════════════════════════════
WORLD_LBA   equ 1152
WORLD_SEC   equ 64
WD_WA       equ 0x0E400000               ; the Ark's data (world_ark.asm)
WD_PREV     equ 0x0E440000               ; search: the cell each came from
WD_Q        equ 0x0E441000               ; search: the queue
WD_DEC      equ 0x0E443000               ; cell → level, x, y (4 bytes)
WD_TXT      equ 0x0E448000               ; a description being put together
WD_ST       equ 0x0E44E000               ; the Ark's state (cleared at load)
WS_FED      equ WD_ST + 0                ; per room: fed today
WS_CREA     equ WD_ST + 128              ; per room: creatures in it
WS_FEDBY    equ WD_ST + 256              ; per room: 1-8 a person, 9 the household, 10 you
WS_NC       equ WD_ST + 384              ; per person: its cell (word)
WS_NF       equ WD_ST + 400              ; per person: the food it carries
WS_NN       equ WD_ST + 408              ; per person: portions carried
WS_NT       equ WD_ST + 416              ; per person: the stall it goes to (FF none)
WS_NM       equ WD_ST + 424              ; per person: 0 tending, 1 prayer
WS_NFED     equ WD_ST + 432              ; per person: stalls fed today
WS_NNEXT    equ WD_ST + 448              ; per person: its next room change (tsc)
WS_NFOL     equ WD_ST + 1536             ; per person: keeps with whoever spoke until (tsc)
WS_NLEAD    equ WD_ST + 1600             ; per person: 0 this console's player, 1 a visitor
WS_NFR      equ WD_ST + 1608             ; per person: the room a visitor spoke in
WS_OTH      equ WD_ST + 512              ; other rfOS users: 16 × (id dd, z x y, age)
WD_CELLS    equ 525
WD_DOOR     equ 150                      ; cell of the door chamber
WD_SHALL    equ 2                        ; room: second story passage
WD_WINRM    equ 4                        ; room: the window
WD_WINCELL  equ 472
WA_NROOM    equ 8                        ; header offsets in world_ark.asm
WA_ROOMS    equ 16
WA_GRID     equ 24
WA_SPEC     equ 32
WA_PROV     equ 40
WA_LIT      equ 48
WA_ATMO     equ 56
WA_TXT      equ 64
WA_NPC      equ 72
WA_STORY    equ 80
WA_PHMSG    equ 88
WA_PHNAME   equ 96
WA_ORD      equ 104
WA_RAVEN    equ 112
WA_DOVE     equ 120

; wd_ark_load: the Ark off the stick, once a boot it is read; a read that
; failed (the boot disk not answering yet, e.g. USB before its controller is
; up) is tried again at the next look, so the Ark to the east is never lost
; for the whole boot
wd_ark_load:
    cmp  byte [rel wd_ark], 0
    jne  .x
    cmp  byte [rel wd_ark_tried], 8
    jae  .x
    inc  byte [rel wd_ark_tried]
    push rdi
    mov  edi, WS_OTH                     ; nobody seen yet, no visitors, nobody
    xor  eax, eax                        ;   keeping with anyone
    mov  ecx, 1152 / 4
    rep  stosd
    mov  edi, WV_TAB                     ; the seats
    mov  ecx, WV_N * WV_SZ / 4
    rep  stosd
    mov  eax, WORLD_LBA
    mov  ecx, WORLD_SEC
    mov  edi, WD_WA
    call disk_read
    pop  rdi
    test eax, eax
    jnz  .no
    mov  rax, 'HDGLWRLD'
    cmp  [WD_WA], rax
    jne  .no
    call wd_hourcal
    call wd_ark_init
    mov  byte [rel wd_ark], 1
.x: ret
.no:ret

wd_ark_init:
    push rbx
    push rdi
    mov  edi, WD_ST                      ; state cleared (not who is seen)
    xor  eax, eax
    mov  ecx, 512 / 4
    rep  stosd
    xor  ebx, ebx                        ; cell decode table
.d: mov  eax, ebx
    xor  ecx, ecx                        ; level = cell / 105, by subtraction
.dl:cmp  eax, 105
    jb   .dy
    sub  eax, 105
    inc  ecx
    jmp  .dl
.dy:mov  [WD_DEC + rbx*4], cl
    xor  ecx, ecx
.dyl:cmp eax, 15
    jb   .dx
    sub  eax, 15
    inc  ecx
    jmp  .dyl
.dx:mov  [WD_DEC + rbx*4 + 1], al        ; x
    mov  [WD_DEC + rbx*4 + 2], cl        ; y
    inc  ebx
    cmp  ebx, WD_CELLS
    jb   .d
    xor  ebx, ebx                        ; two creatures in every stall
.r: mov  eax, ebx
    call wd_rec
    cmp  byte [rdx + 3], 5
    jne  .rn
    mov  byte [WS_CREA + rbx], 2
.rn:inc  ebx
    cmp  ebx, [WD_WA + WA_NROOM]
    jb   .r
    xor  ebx, ebx                        ; the household at the door
.n: mov  word [WS_NC + rbx*2], WD_DOOR
    mov  byte [WS_NT + rbx], 0xFF
    mov  byte [WS_NF + rbx], 0xFF
    inc  ebx
    cmp  ebx, 8
    jb   .n
    mov  byte [rel wd_phase], 0
    mov  dword [rel wd_day], 1
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rel wd_hb], rax
    mov  [rel wd_now], rax
    mov  [rel wd_feedt], rax             ; the morning feeding: now
    or   rax, 1
    mov  [rel wd_seed], rax
    mov  byte [rel wd_feeding], 1
    mov  byte [rel wd_feedno], 0
    pop  rdi
    pop  rbx
    ret

wd_rec:                                  ; eax = room → rdx = its record
    push rax
    movzx eax, al
    lea  eax, [rax + rax*2]
    shl  eax, 3
    mov  rdx, [WD_WA + WA_ROOMS]
    add  rdx, rax
    pop  rax
    ret
wd_croom:                                ; ecx = cell → eax = room (0xFF none)
    mov  rax, [WD_WA + WA_GRID]
    movzx eax, byte [rax + rcx]
    ret
wd_cell:                                 ; the player's cell → ecx (z > 0)
    movzx ecx, byte [rel wd_z]
    imul ecx, ecx, 105
    movzx eax, byte [rel wd_y]
    imul eax, eax, 15
    add  ecx, eax
    movzx eax, byte [rel wd_x]
    add  ecx, eax
    ret
wd_myroom:                               ; → eax = the player's room, 0xFF if not in the Ark
    mov  eax, 0xFF
    cmp  byte [rel wd_z], 0
    je   .x
    push rcx
    call wd_cell
    call wd_croom
    pop  rcx
.x: ret

; ── text: put together in WD_TXT, printed folded at word ends ───────────────
wd_t0:
    mov  qword [rel wd_tp], WD_TXT
    mov  byte [WD_TXT], 0
    ret
wd_tc:                                   ; rsi = text → appended
    push rsi
    push rdi
    mov  rdi, [rel wd_tp]
.c: lodsb
    test al, al
    jz   .d
    cmp  rdi, WD_TXT + 0x1F00
    jae  .c
    stosb
    jmp  .c
.d: mov  byte [rdi], 0
    mov  [rel wd_tp], rdi
    pop  rdi
    pop  rsi
    ret
wd_tch:                                  ; al → appended
    push rdi
    mov  rdi, [rel wd_tp]
    stosb
    mov  byte [rdi], 0
    mov  [rel wd_tp], rdi
    pop  rdi
    ret
wd_tp_str:                               ; [rax] = pointer to a text → appended
    mov  rsi, [rax]
    jmp  wd_tc
; wd_wrap: WD_TXT printed, folded before 79 columns at a blank
wd_wrap:
    push rbx
    push rsi
    push r12
    mov  rsi, WD_TXT
    xor  r12d, r12d                      ; column
.w: mov  al, [rsi]
    test al, al
    jz   .e
    cmp  al, 10
    jne  .n
    call sub_putc
    xor  r12d, r12d
    inc  rsi
    jmp  .w
.n: cmp  al, ' '
    jne  .wd
    test r12d, r12d                      ; no blank at a line's start
    jz   .sk
    call sub_putc
    inc  r12d
.sk:inc  rsi
    jmp  .w
.wd:xor  ebx, ebx                        ; the word's length
.wl:mov  al, [rsi + rbx]
    cmp  al, ' '
    jbe  .wg
    inc  ebx
    jmp  .wl
.wg:lea  eax, [r12 + rbx]
    cmp  eax, 79
    jb   .pw
    test r12d, r12d
    jz   .pw
    mov  al, 10
    call sub_putc
    xor  r12d, r12d
.pw:test ebx, ebx
    jz   .w
    lodsb
    call sub_putc
    inc  r12d
    dec  ebx
    jmp  .pw
.e: test r12d, r12d
    jz   .x
    mov  al, 10
    call sub_putc
.x: pop  r12
    pop  rsi
    pop  rbx
    ret

; ── moving ──────────────────────────────────────────────────────────────────
; wd_dest: ebx = direction (0 N, 1 S, 2 E, 3 W, 4 Up, 5 Down) → eax = 1 it
; goes, 0 nothing there, 2 the door is shut; r8d z, r9d x, r10d y the place
wd_dest:
    movzx r8d, byte [rel wd_z]
    movzx r9d, byte [rel wd_x]
    movzx r10d, byte [rel wd_y]
    test r8d, r8d
    jnz  .ark
    cmp  ebx, 4                          ; the lattice is the ground
    jae  .no
    cmp  ebx, 0
    jne  .l1
    test r10d, r10d
    jz   .no
    dec  r10d
    jmp  .ok
.l1:cmp  ebx, 1
    jne  .l2
    cmp  r10d, 7
    jae  .no
    inc  r10d
    jmp  .ok
.l2:cmp  ebx, 2
    jne  .l3
    cmp  r9d, 7
    jb   .le
    cmp  r10d, 3                         ; east of octacube-3: the ark's door
    jne  .no
    cmp  byte [rel wd_ark], 0
    je   .no
    mov  r8d, 1
    xor  r9d, r9d
    mov  r10d, 3
    cmp  byte [rel wd_door], 0
    jne  .shut
    jmp  .ok
.le:inc  r9d
    jmp  .ok
.l3:test r9d, r9d
    jz   .no
    dec  r9d
    jmp  .ok
.ark:
    cmp  ebx, 4
    jae  .ud
    cmp  r8d, 1                          ; the door, west: out onto the lattice
    jne  .a0
    test r9d, r9d
    jnz  .a0
    cmp  r10d, 3
    jne  .a0
    cmp  ebx, 3
    jne  .a0
    xor  r8d, r8d
    mov  r9d, 7
    mov  r10d, 3
    cmp  byte [rel wd_door], 0
    jne  .shut
    jmp  .ok
.a0:cmp  ebx, 0
    jne  .a1
    test r10d, r10d
    jz   .no
    dec  r10d
    jmp  .chk
.a1:cmp  ebx, 1
    jne  .a2
    cmp  r10d, 6
    jae  .no
    inc  r10d
    jmp  .chk
.a2:cmp  ebx, 2
    jne  .a3
    cmp  r9d, 14
    jae  .no
    inc  r9d
    jmp  .chk
.a3:test r9d, r9d
    jz   .no
    dec  r9d
    jmp  .chk
.ud:cmp  r9d, 7                          ; the ladder: column 7 of a passage
    jne  .no
    cmp  r10d, 3
    jne  .no
    cmp  ebx, 4
    jne  .dn
    cmp  r8d, 4
    jae  .no
    inc  r8d
    jmp  .chk
.dn:cmp  r8d, 2
    jb   .no
    dec  r8d
.chk:
    push rcx
    imul ecx, r8d, 105
    imul eax, r10d, 15
    add  ecx, eax
    add  ecx, r9d
    call wd_croom
    pop  rcx
    cmp  eax, 0xFF
    je   .no
.ok:mov  eax, 1
    ret
.shut:
    mov  eax, 2
    ret
.no:xor  eax, eax
    ret

; wd_go: ebx = direction → moved and looked at, or why not
wd_go:
    call wd_dest
    cmp  eax, 1
    je   .m
    lea  rsi, [rel wd_m_wall]
    cmp  byte [rel wd_z], 0
    je   .w
    lea  rsi, [rel wd_m_noway]
.w: cmp  eax, 2
    jne  .p
    lea  rsi, [rel wd_m_shut]
.p: jmp  sub_puts
.m: mov  [rel wd_z], r8b
    mov  [rel wd_x], r9b
    mov  [rel wd_y], r10b
    call wd_beacon                       ; where we are, to the others
    jmp  wd_look

; ── the map and the compass rose ────────────────────────────────────────────
wd_mapcmd:                               ; "map", "map on", "map off"
    add  rsi, 3
.s: cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .s
.w: cmp  word [rsi], 'of'
    jne  .on
    mov  byte [rel wd_mapoff], 1
    lea  rsi, [rel wd_m_mapoff]
    jmp  sub_puts
.on:cmp  word [rsi], 'on'
    jne  wd_drawmap
    mov  byte [rel wd_mapoff], 0
    jmp  wd_drawmap

wd_autumap:                              ; after every look, unless turned off
    cmp  byte [rel wd_mapoff], 0
    jne  .x
    jmp  wd_drawmap
.x: ret

; wd_drawmap: this level's map, the rose beside its first three rows
wd_drawmap:
    push rbx
    push r12
    push r13
    push r14
    movzx eax, byte [rel wd_z]
    mov  rdx, [WD_WA + WA_STORY]
    lea  rsi, [rel wd_m_lvl]
    call sub_puts
    cmp  byte [rel wd_ark], 0
    je   .gn
    mov  rsi, [rdx + rax*8]
    call sub_puts
    jmp  .gd
.gn:lea  rsi, [rel wd_m_ground]
    call sub_puts
.gd:mov  al, 10
    call sub_putc
    mov  r13d, 8                         ; width, depth
    mov  r14d, 8
    cmp  byte [rel wd_z], 0
    je   .r0
    mov  r13d, 15
    mov  r14d, 7
.r0:xor  r12d, r12d                      ; row
.r: lea  rsi, [rel wd_m_ind]
    call sub_puts
    xor  ebx, ebx                        ; column
.c: mov  ecx, r12d
    mov  edx, ebx
    call wd_mapch
    call sub_putc
    mov  al, ' '
    call sub_putc
    inc  ebx
    cmp  ebx, r13d
    jb   .c
    mov  eax, r12d
    call wd_rose
    mov  al, 10
    call sub_putc
    inc  r12d
    cmp  r12d, r14d
    jb   .r
    lea  rsi, [rel wd_m_key]
    cmp  byte [rel wd_z], 0
    jne  .k
    lea  rsi, [rel wd_m_keyg]
.k: call sub_puts
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; wd_mapch: ecx = row, edx = column on this level → al = what is drawn there
wd_mapch:
    push rbx
    push rcx
    push rdx
    push r8
    cmp  cl, [rel wd_y]                  ; you
    jne  .o
    cmp  dl, [rel wd_x]
    jne  .o
    mov  al, '@'
    jmp  .x
.o: movzx r8d, byte [rel wd_z]           ; another rfOS user here?
    xor  ebx, ebx
.ol:cmp  dword [WS_OTH + rbx*8], 0
    je   .on
    cmp  [WS_OTH + rbx*8 + 4], r8b
    jne  .on
    cmp  [WS_OTH + rbx*8 + 5], dl
    jne  .on
    cmp  [WS_OTH + rbx*8 + 6], cl
    jne  .on
    lea  eax, [rbx + '1']
    cmp  ebx, 9
    jb   .x
    lea  eax, [rbx + 'a' - 9]
    jmp  .x
.on:inc  ebx
    cmp  ebx, 16
    jb   .ol
    test r8d, r8d
    jnz  .ark
    mov  al, '.'                         ; the lattice: places
    cmp  edx, 7
    jne  .x
    cmp  ecx, 3
    jne  .x
    cmp  byte [rel wd_ark], 0
    je   .x
    mov  al, '>'                         ; the way to the ark's door
    jmp  .x
.ark:
    imul eax, r8d, 105                   ; cell
    imul ecx, ecx, 15
    add  ecx, eax
    add  ecx, edx
    xor  ebx, ebx                        ; a person of the household here?
.hl:cmp  [WS_NC + rbx*2], cx
    jne  .hn
    lea  rax, [rel wd_initials]          ; each person its own letter
    mov  al, [rax + rbx]
    jmp  .x
.hn:inc  ebx
    cmp  ebx, 8
    jb   .hl
    call wd_croom
    cmp  eax, 0xFF
    jne  .rm
    mov  al, ' '
    jmp  .x
.rm:mov  ebx, eax
    call wd_rec
    movzx eax, byte [rdx + 3]            ; its kind
    cmp  eax, 5
    je   .st
    mov  al, 'D'                         ; the door
    cmp  byte [rdx + 3], 0
    je   .x
    mov  al, 'W'                         ; the window
    cmp  byte [rdx + 3], 4
    je   .x
    mov  al, '^'                         ; the ladder (column 7 of a passage)
    cmp  byte [WD_DEC + rcx*4 + 1], 7
    je   .x
    mov  al, '='                         ; the passage
    jmp  .x
.st:mov  al, '_'                         ; a stall: empty, fed, or waiting
    cmp  byte [WS_CREA + rbx], 0
    je   .x
    mov  al, '.'
    cmp  byte [WS_FED + rbx], 0
    jne  .x
    mov  al, 'o'
.x: pop  r8
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; wd_rose: eax = map row → that row of the compass rose (rows 0-4). The
; ways open from here are drawn lit (letter and arrow), the closed ones dim.
; On this console the rose is drawn in the console's own line and arrow
; glyphs; to a visitor (any terminal) in plain characters.
wd_rose:
    push rbx
    push r12
    push r13
    cmp  eax, 5
    jae  .x
    lea  rsi, [rel wd_rose_c]
    cmp  byte [rel wd_vis], 0
    je   .t
    lea  rsi, [rel wd_rose_a]
.t: mov  r13, rsi                        ; the glyph set (rows follow its tables)
    mov  r12, [r13 + rax*8 + 48]         ; this row's template
.c: movzx eax, byte [r12]
    test eax, eax
    jz   .x
    inc  r12
    cmp  eax, 0x20
    jae  .p
    mov  ebx, eax                        ; a slot: 1-6 a letter, 0x11-0x16 an arrow
    and  ebx, 15
    dec  ebx                             ; direction 0 N 1 S 2 E 3 W 4 Up 5 Down
    push rax
    push r8
    push r9
    push r10
    call wd_dest
    mov  ecx, eax
    pop  r10
    pop  r9
    pop  r8
    pop  rax
    shr  eax, 4                          ; 0 letter, 1 arrow
    shl  eax, 4
    lea  rdx, [r13 + rax]                ; letters open +0, arrows open +16
    cmp  ecx, 1
    je   .o
    add  rdx, 8                          ; closed: +8
.o: mov  al, [rdx + rbx]
.p: call sub_putc
    jmp  .c
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; ── looking ─────────────────────────────────────────────────────────────────
wd_look_ark:                             ; in the Ark: his look(), then the map
    push rbx
    push r12
    call wd_myroom
    mov  r12d, eax
    call wd_rec
    mov  rbx, rdx
    lea  rsi, [rel wd_m_eq]
    call sub_puts
    mov  rsi, [rbx + 8]
    call sub_puts
    lea  rsi, [rel wd_m_eq2]
    call sub_puts
    lea  rsi, [rel wd_m_story]           ; Story | Day | Phase | Fed/Needs
    call sub_puts
    movzx eax, byte [rbx]
    mov  rdx, [WD_WA + WA_STORY]
    mov  rsi, [rdx + rax*8]
    call sub_puts
    lea  rsi, [rel wd_m_day]
    call sub_puts
    mov  eax, [rel wd_day]
    call sub_putdec
    lea  rsi, [rel wd_m_phase]
    call sub_puts
    movzx eax, byte [rel wd_phase]
    mov  rdx, [WD_WA + WA_PHNAME]
    mov  rsi, [rdx + rax*8]
    call sub_puts
    cmp  byte [rbx + 3], 5
    jne  .nb
    cmp  byte [WS_CREA + r12], 0
    je   .nb
    cmp  byte [WS_FED + r12], 0
    je   .need
    lea  rsi, [rel wd_m_fedy]
    call sub_puts
    mov  eax, r12d
    call wd_fedby_name
    call sub_puts
    mov  al, ')'
    call sub_putc
    jmp  .nb
.need:
    lea  rsi, [rel wd_m_needs]
    call sub_puts
    movzx eax, byte [rbx + 7]
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax]
    call sub_puts
.nb:mov  al, 10
    call sub_putc
    lea  rsi, [rel wd_m_kjv]
    call sub_puts
    mov  rsi, [rbx + 16]
    call sub_puts
    mov  al, 10
    call sub_putc
    mov  eax, r12d                       ; the description
    call wd_describe
    call wd_wrap
    call wd_present                      ; who and what is here
    call wd_autumap
    pop  r12
    pop  rbx
    ret

; wd_fedby_name: eax = room → rsi = who fed it today
wd_fedby_name:
    movzx eax, byte [WS_FEDBY + rax]
    lea  rsi, [rel wd_m_hh]
    cmp  eax, 9
    je   .x
    lea  rsi, [rel wd_m_youhelp]
    cmp  eax, 10
    je   .x
    lea  rsi, [rel wd_m_hh]
    test eax, eax
    jz   .x
    dec  eax
    shl  eax, 4
    mov  rsi, [WD_WA + WA_NPC]
    mov  rsi, [rsi + rax]
.x: ret

; wd_atmo: eax = story level → rsi = the atmosphere clause for the phase
wd_atmo:
    push rbx
    mov  ebx, eax
    movzx eax, byte [rel wd_phase]
    mov  rdx, [WD_WA + WA_ATMO]
    cmp  eax, 2                          ; the rain, as heard under the covering
    jne  .a5
    cmp  ebx, 3
    jb   .p
    mov  eax, 7
    jmp  .p
.a5:cmp  eax, 5                          ; the window open
    jne  .a6
    cmp  ebx, 3
    jb   .p
    mov  eax, 8
    jmp  .p
.a6:cmp  eax, 6                          ; dry: the covering removed
    jne  .p
    mov  eax, 9
.p: mov  rsi, [rdx + rax*8]
    pop  rbx
    ret

; wd_describe: eax = room → its description in WD_TXT (his render())
wd_describe:
    push rbx
    push r12
    push r13
    mov  r12d, eax
    call wd_rec
    mov  rbx, rdx
    call wd_t0
    mov  r13, [WD_WA + WA_TXT]
    movzx eax, byte [rbx + 3]
    cmp  eax, 5
    je   .stall
    cmp  eax, 0
    jne  .k1
    mov  rsi, [r13 + 0*8]                ; the door chamber
    call wd_tc
    mov  rsi, [r13 + 1*8]
    cmp  byte [rel wd_door], 0
    jne  .k0
    mov  rsi, [r13 + 2*8]
.k0:call wd_tc
    jmp  .atmo
.k1:cmp  eax, 4
    jne  .k2
    mov  rsi, [r13 + 6*8]                ; the window
    call wd_tc
    mov  rsi, [r13 + 8*8]
    cmp  byte [rel wd_window], 0
    je   .k15
    mov  rsi, [r13 + 7*8]
.k15:call wd_tc
    jmp  .atmo
.k2:add  eax, 2                          ; passages: kinds 1,2,3 → texts 3,4,5
    mov  rsi, [r13 + rax*8]
    call wd_tc
    jmp  .atmo
.stall:
    mov  rsi, [r13 + 9*8]
    call wd_tc
    movzx eax, byte [rbx]
    mov  rdx, [WD_WA + WA_STORY]
    mov  rsi, [rdx + rax*8]
    call wd_tc
    mov  rsi, [r13 + 10*8]
    call wd_tc
    movzx eax, byte [rbx + 4]            ; species
    shl  eax, 5
    mov  rdx, [WD_WA + WA_SPEC]
    lea  rdx, [rdx + rax]
    movzx ecx, byte [WS_CREA + r12]
    cmp  ecx, 2
    jne  .c1
    mov  rsi, [r13 + 11*8]               ; Inside abideth <pair> of the <sp> -- ...
    call wd_tc
    push rdx
    mov  rsi, [r13 + 22*8]
    cmp  byte [rbx + 6], 7
    jne  .c2
    movzx eax, byte [rbx + 5]
    dec  eax
    mov  rsi, [WD_WA + WA_ORD]
    mov  rsi, [rsi + rax*8]
    call wd_tc
    mov  rsi, [r13 + 23*8]
.c2:call wd_tc
    pop  rdx
    mov  rsi, [r13 + 12*8]
    call wd_tc
    mov  rsi, [rdx]
    call wd_tc
    mov  rsi, [r13 + 13*8]
    call wd_tc
    mov  rsi, [rdx + 8]                  ; trait (verse) -- behavior.
    call wd_tc
    lea  rsi, [rel wd_m_sp_op]
    call wd_tc
    mov  rsi, [rdx + 24]
    call wd_tc
    lea  rsi, [rel wd_m_sp_cl]
    call wd_tc
    mov  rsi, [rdx + 16]
    call wd_tc
    lea  rsi, [rel wd_m_dot]
    call wd_tc
    jmp  .food
.c1:cmp  ecx, 1
    jne  .c0
    mov  rsi, [r13 + 14*8]               ; only the one remaineth (the dove
    call wd_tc                           ;   sent was the female, the raven
    lea  rsi, [rel wd_m_female]          ;   the male)
    cmp  r12, [WD_WA + WA_DOVE]
    jne  .c1f
    lea  rsi, [rel wd_m_male]
.c1f:call wd_tc
    lea  rsi, [rel wd_m_sp1]
    call wd_tc
    mov  rsi, [rdx]
    call wd_tc
    mov  rsi, [r13 + 15*8]
    call wd_tc
    jmp  .food
.c0:mov  rsi, [r13 + 16*8]               ; empty
    call wd_tc
    jmp  .atmo
.food:
    movzx eax, byte [rbx + 7]
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    lea  rdx, [rdx + rax]
    cmp  byte [WS_FED + r12], 0
    je   .unfed
    mov  rsi, [r13 + 17*8]
    call wd_tc
    mov  rsi, [rdx + 16]                 ; label, lower case
    call wd_tc
    lea  rsi, [rel wd_m_sp_op]
    call wd_tc
    mov  rsi, [rdx + 24]
    call wd_tc
    mov  al, ')'
    call wd_tch
    mov  rsi, [r13 + 18*8]
    call wd_tc
    mov  eax, r12d
    call wd_fedby_name
    call wd_tc
    mov  rsi, [r13 + 19*8]
    call wd_tc
    jmp  .atmo
.unfed:
    mov  rsi, [r13 + 20*8]
    call wd_tc
    mov  rsi, [rdx + 16]
    call wd_tc
    lea  rsi, [rel wd_m_sp_op]
    call wd_tc
    mov  rsi, [rdx]
    call wd_tc
    mov  al, ')'
    call wd_tch
    mov  rsi, [r13 + 21*8]
    call wd_tc
    mov  rsi, [rdx + 24]
    call wd_tc
    lea  rsi, [rel wd_m_cldot]
    call wd_tc
.atmo:
    movzx eax, byte [rbx]
    call wd_atmo
    call wd_tc
    pop  r13
    pop  r12
    pop  rbx
    ret

; wd_present: the household, other users and the creatures in this room
wd_present:
    push rbx
    push r12
    push r13
    call wd_myroom
    mov  r12d, eax
    xor  r13d, r13d                      ; printed the heading yet
    xor  ebx, ebx
.n: movzx ecx, word [WS_NC + rbx*2]
    call wd_croom
    cmp  eax, r12d
    jne  .nn
    lea  rsi, [rel wd_m_hhp]
    test r13d, r13d
    jz   .h
    lea  rsi, [rel wd_m_comma]
.h: call sub_puts
    mov  r13d, 1
    mov  eax, ebx
    shl  eax, 4
    mov  rsi, [WD_WA + WA_NPC]
    mov  rsi, [rsi + rax]
    call sub_puts
    lea  rsi, [rel wd_m_tend]
    cmp  byte [WS_NM + rbx], 0
    je   .t
    lea  rsi, [rel wd_m_pray]
.t: call sub_puts
.nn:inc  ebx
    cmp  ebx, 8
    jb   .n
    test r13d, r13d
    jz   .o
    mov  al, 10
    call sub_putc
.o: xor  ebx, ebx                        ; other rfOS users in this room
    xor  r13d, r13d
.ol:mov  eax, [WS_OTH + rbx*8]
    test eax, eax
    jz   .on
    movzx ecx, byte [WS_OTH + rbx*8 + 4]
    cmp  cl, [rel wd_z]
    jne  .on
    movzx eax, byte [WS_OTH + rbx*8 + 4]
    imul ecx, eax, 105
    movzx eax, byte [WS_OTH + rbx*8 + 6]
    imul eax, eax, 15
    add  ecx, eax
    movzx eax, byte [WS_OTH + rbx*8 + 5]
    add  ecx, eax
    call wd_croom
    cmp  eax, r12d
    jne  .on
    lea  rsi, [rel wd_m_fellow]
    test r13d, r13d
    jz   .f
    lea  rsi, [rel wd_m_comma]
.f: call sub_puts
    mov  r13d, 1
    mov  al, '#'
    call sub_putc
    mov  eax, [WS_OTH + rbx*8]
    call sub_puthex32
.on:inc  ebx
    cmp  ebx, 16
    jb   .ol
    test r13d, r13d
    jz   .c
    mov  al, 10
    call sub_putc
.c: mov  eax, r12d                       ; creatures
    call wd_rec
    cmp  byte [rdx + 3], 5
    jne  .s
    movzx ecx, byte [WS_CREA + r12]
    test ecx, ecx
    jz   .x
    lea  rsi, [rel wd_m_crea]
    call sub_puts
    lea  rsi, [rel wd_m_mf]
    cmp  ecx, 2
    je   .cp
    lea  rsi, [rel wd_m_f1]
.cp:call sub_puts
    movzx eax, byte [rdx + 4]
    shl  eax, 5
    mov  rdx, [WD_WA + WA_SPEC]
    mov  rsi, [rdx + rax]
    call sub_puts
    mov  al, 10
    call sub_putc
    jmp  .x
.s: cmp  r12d, WD_SHALL
    jne  .x
    lea  rsi, [rel wd_m_stores]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; ── the household's heartbeat (his step_npc_heartbeat, every 3 s or so) ─────
; wd_tick: from the console's key source and each world line
wd_tick:
    cmp  byte [rel wd_ark], 0
    je   .x
    push rax
    push rdx
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  rdx, rax
    sub  rax, [rel wd_hb]
    cmp  rax, [rel wd_beatlen]           ; a beat: 12 s by the machine's timer
    jb   .n
    mov  [rel wd_hb], rdx
    push rbx
    push rcx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    call wd_beat
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
.n: pop  rdx
    pop  rax
.x: ret

wd_beat:
    inc  dword [rel wd_ticks]
    call hw_rdtsc                        ; Josef: fed twice in 24 hours, busy
    shl  rdx, 32                         ;   then; otherwise at most one room
    or   rax, rdx                        ;   change an hour each, at random
    mov  [rel wd_now], rax
    sub  rax, [rel wd_feedt]             ; 12 hours since the last feeding
    cmp  rax, [rel wd_half]
    jb   .f
    xor  byte [rel wd_feedno], 1         ; evening, then a new day's morning
    mov  al, [rel wd_feedno]
    xor  al, 1
    call wd_round
.f: cmp  byte [rel wd_feeding], 0
    je   .i
    call wd_active                       ; all fed: the feeding is over
    cmp  eax, ecx
    jne  .s
    mov  byte [rel wd_feeding], 0
    xor  r15d, r15d
.e: mov  byte [WS_NT + r15], 0xFF
    mov  byte [WS_NM + r15], 2
    call wd_gap
    inc  r15d
    cmp  r15d, 8
    jb   .e
    cmp  byte [rel wd_on], 0
    je   .s
    lea  rsi, [rel wd_m_rest]
    call sub_puts
    jmp  .s
.i: inc  word [rel wd_pt]                ; between feedings, a prayer an hour
    cmp  word [rel wd_pt], 300
    jb   .s
    mov  word [rel wd_pt], 0
    call wd_ritual
.s: xor  r15d, r15d                      ; each of the household
.l: cmp  byte [rel wd_feeding], 0
    je   .id
    call wd_person
    jmp  .nx
.id:call wd_idle
.nx:inc  r15d
    cmp  r15d, 8
    jb   .l
    ret

; wd_round: al = 1 a new day's morning feeding, 0 the evening's
wd_round:
    push rax
    call wd_tendall
    pop  rax
    test al, al
    jz   .ev
    call wd_newday
    jmp  .go
.ev:call wd_evening
.go:mov  byte [rel wd_feeding], 1
    mov  rax, [rel wd_now]
    mov  [rel wd_feedt], rax
    ret

; wd_gap: r15d = one of the household → its next room change, an hour and a
; random part of another from now
wd_gap:
    call wd_rand
    mov  rcx, [rel wd_hour]
    bsr  rdx, rcx
    mov  r8, 1
    mov  cl, dl
    shl  r8, cl
    dec  r8
    and  rax, r8
    add  rax, [rel wd_hour]
    add  rax, [rel wd_now]
    mov  [WS_NNEXT + r15*8], rax
    ret

wd_rand:                                 ; → rax (xorshift on wd_seed)
    mov  rax, [rel wd_seed]
    mov  rdx, rax
    shl  rdx, 13
    xor  rax, rdx
    mov  rdx, rax
    shr  rdx, 7
    xor  rax, rdx
    mov  rdx, rax
    shl  rdx, 17
    xor  rax, rdx
    mov  [rel wd_seed], rax
    ret

; wd_idle: r15d = one of the household, between feedings: once its hour is up,
; toward a room it chose at random, one step a beat, until it is in another
; room; then the next hour
wd_idle:
    mov  rax, [rel wd_now]               ; spoken to: keeps with the speaker for
    cmp  rax, [WS_NFOL + r15*8]          ;   the hour, a step each beat
    jae  .slow
    movzx eax, byte [WS_NFR + r15]
    cmp  byte [WS_NLEAD + r15], 0
    jne  .fl
    call wd_myroom
.fl:cmp  eax, 0xFF
    je   .slow
    push rax
    movzx ecx, word [WS_NC + r15*2]
    call wd_croom
    pop  rdx
    cmp  eax, edx
    je   .x
    mov  eax, edx
    jmp  wd_step
.slow:
    mov  rax, [rel wd_now]
    cmp  rax, [WS_NNEXT + r15*8]
    jb   .x
    movzx eax, byte [WS_NT + r15]
    cmp  eax, 0xFF
    jne  .t
.r: call wd_rand                         ; a room of the ark at random
    and  eax, 127
    cmp  eax, [WD_WA + WA_NROOM]
    jae  .r
    mov  [WS_NT + r15], al
.t: movzx eax, byte [WS_NT + r15]
    push rax
    movzx ecx, word [WS_NC + r15*2]
    call wd_croom
    pop  rdx
    cmp  eax, edx
    jne  .go
    mov  byte [WS_NT + r15], 0xFF        ; there already: another next time
    jmp  .x
.go:mov  byte [rel wd_rchg], 0
    mov  eax, edx
    call wd_step
    cmp  byte [rel wd_rchg], 0
    je   .x
    mov  byte [WS_NT + r15], 0xFF
    call wd_gap
.x: ret

wd_tendall:                              ; every stall still waiting: the household
    xor  ecx, ecx
.l: cmp  ecx, [WD_WA + WA_NROOM]
    jae  .x
    cmp  byte [WS_CREA + rcx], 0
    je   .n
    cmp  byte [WS_FED + rcx], 0
    jne  .n
    mov  byte [WS_FED + rcx], 1
    mov  byte [WS_FEDBY + rcx], 9
.n: inc  ecx
    jmp  .l
.x: ret

wd_newday:
    inc  dword [rel wd_day]
    mov  dword [rel wd_dayt], 0
    xor  ecx, ecx
.l: mov  byte [WS_FED + rcx], 0
    mov  byte [WS_FEDBY + rcx], 0
    inc  ecx
    cmp  ecx, 128
    jb   .l
    xor  ecx, ecx
.s: mov  byte [WS_NFED + rcx], 0
    mov  byte [WS_NT + rcx], 0xFF
    mov  byte [WS_NM + rcx], 0
    inc  ecx
    cmp  ecx, 8
    jb   .s
    mov  dword [rel wd_helped], 0
    cmp  byte [rel wd_on], 0
    je   .x
    lea  rsi, [rel wd_m_dawn]
    call sub_puts
    mov  eax, [rel wd_day]
    call sub_putdec
    lea  rsi, [rel wd_m_dawn2]
    call sub_puts
    call wd_active
    call sub_putdec
    lea  rsi, [rel wd_m_dawn3]
    call sub_puts
.x: ret

wd_evening:                              ; the second feeding of the day
    xor  ecx, ecx
.l: mov  byte [WS_FED + rcx], 0
    mov  byte [WS_FEDBY + rcx], 0
    inc  ecx
    cmp  ecx, 128
    jb   .l
    xor  ecx, ecx
.s: mov  byte [WS_NT + rcx], 0xFF
    mov  byte [WS_NM + rcx], 0
    inc  ecx
    cmp  ecx, 8
    jb   .s
    cmp  byte [rel wd_on], 0
    je   .x
    lea  rsi, [rel wd_m_eve]
    call sub_puts
.x: ret

wd_active:                               ; → eax = stalls with creatures, ecx = fed
    push rdx
    xor  eax, eax
    xor  ecx, ecx
    xor  edx, edx
.l: cmp  edx, [WD_WA + WA_NROOM]
    jae  .x
    cmp  byte [WS_CREA + rdx], 0
    je   .n
    inc  eax
    cmp  byte [WS_FED + rdx], 0
    je   .n
    inc  ecx
.n: inc  edx
    jmp  .l
.x: pop  rdx
    ret

wd_prayroom:                             ; → eax = the room where the household prays
    mov  eax, 0                          ; the door chamber
    cmp  byte [rel wd_window], 0
    je   .x
    mov  eax, WD_WINRM
.x: ret

; wd_lit: the next line of the phase's liturgy → rsi = speaker, rdi = words
wd_lit:
    movzx eax, byte [rel wd_phase]
    shl  eax, 4
    mov  rdx, [WD_WA + WA_LIT]
    mov  rcx, [rdx + rax]                ; how many
    mov  rdx, [rdx + rax + 8]
    mov  eax, [rel wd_pidx]
    inc  dword [rel wd_pidx]
.m: cmp  eax, ecx                        ; the index, wrapped by subtraction
    jb   .g
    sub  eax, ecx
    jmp  .m
.g: shl  eax, 4
    mov  rsi, [rdx + rax]
    mov  rdi, [rdx + rax + 8]
    ret

wd_ritual:                               ; one of the household prays aloud
    call wd_lit
    mov  r12, rsi                        ; speaker
    mov  r13, rdi                        ; words
    xor  ebx, ebx                        ; that person is at prayer now
.f: mov  r15d, ebx
    call wd_pname
    mov  rdi, r12
.c: mov  al, [rsi]
    cmp  al, [rdi]
    jne  .nf
    inc  rsi
    inc  rdi
    test al, al
    jnz  .c
    mov  byte [WS_NM + rbx], 1
.nf:inc  ebx
    cmp  ebx, 8
    jb   .f
    call wd_prayroom
    call wd_heard
    jz   .x
    call wd_t0
    lea  rsi, [rel wd_m_room]
    call wd_tc
    mov  rsi, r12
    call wd_tc
    lea  rsi, [rel wd_m_lifts]
    call wd_tc
    mov  rsi, r13
    call wd_tc
    lea  rsi, [rel wd_m_q10]
    call wd_tc
    call wd_wrap
.x: ret

; wd_person: r15d = which person → one step of its day
wd_person:
    movzx eax, byte [WS_NT + r15]        ; a target fed already, or emptied
    cmp  eax, 0xFF
    je   .pick
    cmp  byte [WS_FED + rax], 0
    jne  .rel
    cmp  byte [WS_CREA + rax], 0
    jne  .have
.rel:mov byte [WS_NT + r15], 0xFF
.pick:
    call wd_pickstall
    cmp  eax, 0xFF
    jne  .claim
    mov  byte [WS_NM + r15], 1           ; all fed: to prayer
    call wd_prayroom
    mov  ebx, eax
    movzx ecx, word [WS_NC + r15*2]
    call wd_croom
    cmp  eax, ebx
    je   .x
    mov  eax, ebx
    jmp  wd_step
.claim:
    mov  byte [WS_NM + r15], 0
    mov  [WS_NT + r15], al
.have:
    movzx r12d, byte [WS_NT + r15]
    mov  eax, r12d
    call wd_rec
    movzx r13d, byte [rdx + 7]           ; the food it needs
    cmp  byte [WS_NN + r15], 0
    je   .food
    cmp  [WS_NF + r15], r13b
    je   .walk
.food:
    movzx ecx, word [WS_NC + r15*2]
    call wd_croom
    cmp  eax, WD_SHALL
    je   .gather
    mov  eax, WD_SHALL
    jmp  wd_step
.gather:
    mov  [WS_NF + r15], r13b
    mov  byte [WS_NN + r15], 8
    mov  eax, WD_SHALL                   ; seen by whoever stands there
    call wd_heard
    jz   .x
    lea  rsi, [rel wd_m_room]
    call sub_puts
    call wd_pname
    call sub_puts
    lea  rsi, [rel wd_m_gath]
    call sub_puts
    mov  eax, r13d
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax + 8]
    call sub_puts
    lea  rsi, [rel wd_m_dot10]
    jmp  sub_puts
.walk:
    movzx ecx, word [WS_NC + r15*2]
    call wd_croom
    cmp  eax, r12d
    je   .feed
    mov  eax, r12d
    jmp  wd_step
.feed:
    dec  byte [WS_NN + r15]
    mov  byte [WS_FED + r12], 1
    lea  eax, [r15 + 1]
    mov  [WS_FEDBY + r12], al
    inc  byte [WS_NFED + r15]
    mov  byte [WS_NT + r15], 0xFF
    mov  eax, r12d
    call wd_heard
    jz   .x
    lea  rsi, [rel wd_m_room]
    call sub_puts
    call wd_pname
    call sub_puts
    lea  rsi, [rel wd_m_lays]
    call sub_puts
    mov  eax, r13d
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax + 16]
    call sub_puts
    lea  rsi, [rel wd_m_before]
    call sub_puts
    mov  eax, r12d
    call wd_rec
    movzx eax, byte [rdx + 4]
    shl  eax, 5
    mov  rdx, [WD_WA + WA_SPEC]
    mov  rsi, [rdx + rax]
    call sub_puts
    lea  rsi, [rel wd_m_g621]
    jmp  sub_puts
.x: ret

; wd_listen: talking in a room of the Ark: everyone of the household there
; turns to the speaker and keeps with them for the hour (Josef: "otherwise
; they move quite slow unless interacted with")
wd_listen:
    push rsi
    push rbx
    push r15
    call wd_myroom
    cmp  eax, 0xFF
    je   .x
    mov  ebx, eax
    xor  r15d, r15d
.l: movzx ecx, word [WS_NC + r15*2]
    call wd_croom
    cmp  eax, ebx
    jne  .n
    mov  rax, [rel wd_now]
    add  rax, [rel wd_hour]
    mov  [WS_NFOL + r15*8], rax
    mov  al, [rel wd_vis]
    mov  [WS_NLEAD + r15], al
    mov  [WS_NFR + r15], bl
    call wd_pname
    call sub_puts
    lea  rsi, [rel wd_m_listen]
    call sub_puts
.n: inc  r15d
    cmp  r15d, 8
    jb   .l
.x: pop  r15
    pop  rbx
    pop  rsi
    ret
wd_m_listen: db " turns to listen, and keeps with you for the hour.",10,0

wd_pname:                             ; r15d → rsi = its name
    mov  eax, r15d
    shl  eax, 4
    mov  rsi, [WD_WA + WA_NPC]
    mov  rsi, [rsi + rax]
    ret

wd_heard:                                ; eax = room → ZF = 0 if you are in it, in the world
    cmp  byte [rel wd_on], 0
    je   .no
    push rbx
    mov  ebx, eax
    call wd_myroom
    cmp  eax, ebx
    pop  rbx
    jne  .no
    or   eax, 1                          ; ZF = 0
    ret
.no:xor  eax, eax                        ; ZF = 1
    ret

; wd_pickstall: r15d = person → eax = an unfed stall nobody else goes to: its
; own story first, then any (0xFF: none)
wd_pickstall:
    push rbx
    push r12
    mov  eax, r15d
    shl  eax, 4
    mov  rdx, [WD_WA + WA_NPC]
    mov  r12, [rdx + rax + 8]            ; its story
    xor  r8d, r8d                        ; pass 0: its story; pass 1: any
.p: xor  ebx, ebx
.l: cmp  ebx, [WD_WA + WA_NROOM]
    jae  .np
    cmp  byte [WS_CREA + rbx], 0
    je   .n
    cmp  byte [WS_FED + rbx], 0
    jne  .n
    test r8d, r8d
    jnz  .any
    mov  eax, ebx
    call wd_rec
    movzx eax, byte [rdx]
    cmp  rax, r12
    jne  .n
.any:xor ecx, ecx                        ; nobody else bound there
.c: cmp  ecx, 8
    jae  .ok
    cmp  ecx, r15d
    je   .cn
    cmp  [WS_NT + rcx], bl
    je   .n
.cn:inc  ecx
    jmp  .c
.ok:mov  eax, ebx
    jmp  .x
.n: inc  ebx
    jmp  .l
.np:inc  r8d
    cmp  r8d, 2
    jb   .p
    mov  eax, 0xFF
.x: pop  r12
    pop  rbx
    ret

; wd_step: r15d = person, eax = the room it is going to → one cell nearer
; (a search over the cells of the stories, Up and Down by the ladders)
wd_step:
    push rbx
    push r12
    push r13
    push r14
    mov  r14d, eax                       ; goal room
    movzx r12d, word [WS_NC + r15*2]     ; start
    mov  edi, WD_PREV                    ; none seen
    mov  eax, 0xFFFF
    mov  ecx, WD_CELLS
    rep  stosw
    mov  word [WD_PREV + r12*2], r12w
    mov  word [WD_Q], r12w
    xor  ebx, ebx                        ; queue head, tail
    mov  r13d, 1
.q: cmp  ebx, r13d
    jae  .none
    movzx r8d, word [WD_Q + rbx*2]
    inc  ebx
    xor  r9d, r9d                        ; the six ways out of cell r8
.d: call wd_next                         ; → ecx = the neighbour or -1
    cmp  ecx, -1
    je   .dn
    cmp  word [WD_PREV + rcx*2], 0xFFFF
    jne  .dn
    mov  [WD_PREV + rcx*2], r8w
    mov  [WD_Q + r13*2], cx
    inc  r13d
    push rcx
    call wd_croom
    pop  rcx
    cmp  eax, r14d
    je   .found
.dn:inc  r9d
    cmp  r9d, 6
    jb   .d
    jmp  .q
.found:                                  ; back to the first step
    movzx eax, word [WD_PREV + rcx*2]
    cmp  eax, r12d
    je   .go
    mov  ecx, eax
    jmp  .found
.go:movzx eax, word [WS_NC + r15*2]      ; seen leaving or arriving?
    mov  [WS_NC + r15*2], cx
    push rcx
    mov  ecx, eax
    call wd_croom
    mov  r12d, eax                       ; old room
    pop  rcx
    call wd_croom
    mov  r13d, eax                       ; new room
    cmp  r12d, r13d
    je   .none
    mov  byte [rel wd_rchg], 1           ; another room
    mov  eax, r13d
    call wd_heard
    jz   .lv
    lea  rsi, [rel wd_m_room]
    call sub_puts
    call wd_pname
    call sub_puts
    lea  rsi, [rel wd_m_arr]
    call sub_puts
    jmp  .none
.lv:mov  eax, r12d
    call wd_heard
    jz   .none
    lea  rsi, [rel wd_m_room]
    call sub_puts
    call wd_pname
    call sub_puts
    lea  rsi, [rel wd_m_left]
    call sub_puts
.none:
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; wd_next: r8d = cell, r9d = way (0 N 1 S 2 E 3 W 4 Up 5 Down) → ecx = the
; cell that way (a room there), or -1
wd_next:
    movzx eax, byte [WD_DEC + r8*4]      ; level
    movzx r10d, byte [WD_DEC + r8*4 + 1] ; x
    movzx r11d, byte [WD_DEC + r8*4 + 2] ; y
    mov  ecx, r8d
    cmp  r9d, 0
    jne  .s
    test r11d, r11d
    jz   .no
    sub  ecx, 15
    jmp  .c
.s: cmp  r9d, 1
    jne  .e
    cmp  r11d, 6
    jae  .no
    add  ecx, 15
    jmp  .c
.e: cmp  r9d, 2
    jne  .w
    cmp  r10d, 14
    jae  .no
    inc  ecx
    jmp  .c
.w: cmp  r9d, 3
    jne  .u
    test r10d, r10d
    jz   .no
    dec  ecx
    jmp  .c
.u: cmp  r10d, 7                         ; the ladder
    jne  .no
    cmp  r11d, 3
    jne  .no
    cmp  r9d, 4
    jne  .dn
    cmp  eax, 4
    jae  .no
    add  ecx, 105
    jmp  .c
.dn:cmp  eax, 2
    jb   .no
    sub  ecx, 105
.c: push rcx
    call wd_croom
    pop  rcx
    cmp  eax, 0xFF
    jne  .x
.no:mov  ecx, -1
.x: ret

; ── his commands ────────────────────────────────────────────────────────────
wd_inark:                                ; ZF = 0 when standing in the Ark
    cmp  byte [rel wd_z], 0
    ret

wd_stores:
    push rbx
    lea  rsi, [rel wd_m_storeh]
    call sub_puts
    xor  ebx, ebx
.l: lea  rsi, [rel wd_m_dash]
    call sub_puts
    mov  eax, ebx
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    push rdx
    push rax
    mov  rsi, [rdx + rax]
    call sub_puts
    lea  rsi, [rel wd_m_colon]
    call sub_puts
    pop  rax
    pop  rdx
    push rdx
    push rax
    mov  rsi, [rdx + rax + 8]
    call sub_puts
    lea  rsi, [rel wd_m_sp_op]
    call sub_puts
    pop  rax
    pop  rdx
    mov  rsi, [rdx + rax + 24]
    call sub_puts
    lea  rsi, [rel wd_m_cl10]
    call sub_puts
    inc  ebx
    cmp  ebx, 6
    jb   .l
    pop  rbx
    ret

; gather [auto | <provision>]: in the second story only; 12 portions at most
wd_gather:
    push rbx
    push r12
    call wd_myroom
    cmp  eax, WD_SHALL
    je   .in
    lea  rsi, [rel wd_m_gnot]
    call sub_puts
    jmp  .x
.in:xor  r12d, r12d                      ; carried now
    xor  ebx, ebx
.cc:movzx eax, byte [rel wd_carry + rbx]
    add  r12d, eax
    inc  ebx
    cmp  ebx, 6
    jb   .cc
    mov  eax, 12
    sub  eax, r12d
    mov  r12d, eax                       ; room in your arms
    jg   .sp
    lea  rsi, [rel wd_m_full]
    call sub_puts
    jmp  .x
.sp:add  rsi, 6                          ; past "gather"
.s1:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .s1
.w: cmp  byte [rsi], 0
    je   .auto
    cmp  dword [rsi], 'auto'
    je   .auto
    xor  ebx, ebx                        ; a store by its name
.k: mov  eax, ebx
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rdi, [rdx + rax]
    call sub_word
    test eax, eax
    jnz  .one
    inc  ebx
    cmp  ebx, 6
    jb   .k
    lea  rsi, [rel wd_m_gunk]
    call sub_puts
    call wd_stores
    jmp  .x
.one:add [rel wd_carry + rbx], r12b
    lea  rsi, [rel wd_m_g621g]
    call sub_puts
    mov  eax, r12d
    call sub_putdec
    lea  rsi, [rel wd_m_portof]
    call sub_puts
    mov  eax, ebx
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax + 8]
    call sub_puts
    lea  rsi, [rel wd_m_dot10]
    call sub_puts
    jmp  .x
.auto:                                   ; what the waiting stalls need
    lea  rsi, [rel wd_m_g621g]
    call sub_puts
    xor  ebx, ebx                        ; food kind
.a: test r12d, r12d
    jz   .ad
    xor  ecx, ecx                        ; count stalls waiting for it
    xor  edx, edx
.ac:cmp  edx, [WD_WA + WA_NROOM]
    jae  .at
    cmp  byte [WS_CREA + rdx], 0
    je   .an
    cmp  byte [WS_FED + rdx], 0
    jne  .an
    push rdx
    mov  eax, edx
    call wd_rec
    cmp  [rdx + 7], bl
    pop  rdx
    jne  .an
    inc  ecx
.an:inc  edx
    jmp  .ac
.at:test ecx, ecx
    jz   .anx
    cmp  ecx, r12d
    jbe  .tk
    mov  ecx, r12d
.tk:add  [rel wd_carry + rbx], cl
    sub  r12d, ecx
    mov  eax, ecx
    call sub_putdec
    mov  al, ' '
    call sub_putc
    mov  eax, ebx
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax]
    call sub_puts
    mov  al, ' '
    call sub_putc
.anx:inc ebx
    cmp  ebx, 6
    jb   .a
.ad:lea  rsi, [rel wd_m_gfrom]
    call sub_puts
.x: pop  r12
    pop  rbx
    ret

wd_feed:
    push rbx
    call wd_myroom
    mov  ebx, eax
    cmp  eax, 0xFF
    je   .np
    call wd_rec
    cmp  byte [rdx + 3], 5
    je   .st
.np:lea  rsi, [rel wd_m_fnot]
    jmp  .p
.st:lea  rsi, [rel wd_m_fempty]
    cmp  byte [WS_CREA + rbx], 0
    je   .p
    cmp  byte [WS_FED + rbx], 0
    je   .w
    lea  rsi, [rel wd_m_fdone]
    jmp  .p
.w: movzx eax, byte [rdx + 7]
    cmp  byte [rel wd_carry + rax], 0
    jne  .ok
    lea  rsi, [rel wd_m_fneed]
    call sub_puts
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax]
    call sub_puts
    lea  rsi, [rel wd_m_fneed2]
    jmp  .p
.ok:dec  byte [rel wd_carry + rax]
    mov  byte [WS_FED + rbx], 1
    mov  byte [WS_FEDBY + rbx], 10
    inc  dword [rel wd_helped]
    lea  rsi, [rel wd_m_fyou]
    call sub_puts
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax + 16]
    call sub_puts
    lea  rsi, [rel wd_m_before]
    call sub_puts
    mov  eax, ebx
    call wd_rec
    movzx eax, byte [rdx + 4]
    shl  eax, 5
    mov  rdx, [WD_WA + WA_SPEC]
    mov  rsi, [rdx + rax]
    call sub_puts
    lea  rsi, [rel wd_m_prog]
    call sub_puts
    call wd_active
    push rax
    mov  eax, ecx
    call sub_putdec
    mov  al, '/'
    call sub_putc
    pop  rax
    call sub_putdec
    lea  rsi, [rel wd_m_prog2]
.p: call sub_puts
    pop  rbx
    ret

wd_prayc:                                ; you bow in prayer
    call wd_lit
    push rdi
    push rsi
    lea  rsi, [rel wd_m_bow]
    call sub_puts
    pop  rsi
    call sub_puts
    lea  rsi, [rel wd_m_bow2]
    call sub_puts
    pop  rsi
    call sub_puts
    lea  rsi, [rel wd_m_bow3]
    jmp  sub_puts

wd_who:                                  ; the household report
    push r15
    push rbx
    lea  rsi, [rel wd_m_whoh]
    call sub_puts
    mov  eax, [rel wd_day]
    call sub_putdec
    lea  rsi, [rel wd_m_whoh2]
    call sub_puts
    xor  ebx, ebx
.l: lea  rsi, [rel wd_m_star]
    call sub_puts
    mov  r15d, ebx
    call wd_pname
    call sub_puts
    lea  rsi, [rel wd_m_tend]
    cmp  byte [WS_NM + rbx], 0
    je   .t
    lea  rsi, [rel wd_m_pray]
.t: call sub_puts
    lea  rsi, [rel wd_m_fedt]
    call sub_puts
    movzx eax, byte [WS_NFED + rbx]
    call sub_putdec
    lea  rsi, [rel wd_m_loc]
    call sub_puts
    movzx ecx, word [WS_NC + rbx*2]
    call wd_croom
    call wd_rec
    mov  rsi, [rdx + 8]
    call sub_puts
    mov  al, 10
    call sub_putc
    inc  ebx
    cmp  ebx, 8
    jb   .l
    pop  rbx
    pop  r15
    ret

wd_status:
    push rbx
    lea  rsi, [rel wd_m_sth]
    call sub_puts
    xor  ebx, ebx
.l: movzx eax, byte [rel wd_carry + rbx]
    test eax, eax
    jz   .n
    call sub_putdec
    mov  al, ' '
    call sub_putc
    mov  eax, ebx
    shl  eax, 5
    mov  rdx, [WD_WA + WA_PROV]
    mov  rsi, [rdx + rax]
    call sub_puts
    mov  al, ' '
    call sub_putc
.n: inc  ebx
    cmp  ebx, 6
    jb   .l
    lea  rsi, [rel wd_m_st2]
    call sub_puts
    call wd_active
    push rax
    mov  eax, ecx
    call sub_putdec
    mov  al, '/'
    call sub_putc
    pop  rax
    call sub_putdec
    lea  rsi, [rel wd_m_st3]
    call sub_puts
    mov  eax, [rel wd_helped]
    call sub_putdec
    mov  al, 10
    call sub_putc
    pop  rbx
    ret

wd_nextday:
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rel wd_now], rax
    mov  byte [rel wd_feedno], 0
    mov  al, 1
    jmp  wd_round

; next phase (his advance_phase); al = a phase to go to, or 0xFF for the next
wd_phase_to:
    cmp  al, 0xFF
    jne  .set
    mov  al, [rel wd_phase]
    inc  al
    cmp  al, 7
    jb   .set
    lea  rsi, [rel wd_m_allph]
    jmp  sub_puts
.set:mov [rel wd_phase], al
    cmp  al, 1                           ; the LORD shut him in
    jne  .p5
    mov  byte [rel wd_door], 1
.p5:cmp  al, 5
    jne  .p6
    mov  byte [rel wd_window], 1
.p6:cmp  al, 6
    jne  .m
    mov  byte [rel wd_cover], 1
    mov  byte [rel wd_door], 0
.m: movzx eax, al
    mov  rdx, [WD_WA + WA_PHMSG]
    mov  rsi, [rdx + rax*8]
    call wd_t0
    call wd_tc
    jmp  wd_wrap

wd_raven:
    lea  rsi, [rel wd_m_atwin]
    call wd_myroom
    cmp  eax, WD_WINRM
    jne  .p
    lea  rsi, [rel wd_m_winshut]
    cmp  byte [rel wd_window], 0
    je   .p
    lea  rsi, [rel wd_m_ravgone]
    cmp  byte [rel wd_ravenf], 0
    jne  .p
    mov  byte [rel wd_ravenf], 1
    mov  rax, [WD_WA + WA_RAVEN]
    cmp  byte [WS_CREA + rax], 0
    je   .m
    dec  byte [WS_CREA + rax]
.m: lea  rsi, [rel wd_m_raven]
.p: call wd_t0
    call wd_tc
    jmp  wd_wrap

wd_dove:
    lea  rsi, [rel wd_m_atwin]
    call wd_myroom
    cmp  eax, WD_WINRM
    jne  .p
    lea  rsi, [rel wd_m_winshut]
    cmp  byte [rel wd_window], 0
    je   .p
    lea  rsi, [rel wd_m_dove0]
    cmp  byte [rel wd_dovef], 3
    jae  .p
    inc  byte [rel wd_dovef]
    lea  rsi, [rel wd_m_dove1]
    cmp  byte [rel wd_dovef], 1
    je   .p
    lea  rsi, [rel wd_m_dove2]
    cmp  byte [rel wd_dovef], 2
    je   .p
    mov  rax, [WD_WA + WA_DOVE]
    cmp  byte [WS_CREA + rax], 0
    je   .d3
    dec  byte [WS_CREA + rax]
.d3:lea  rsi, [rel wd_m_dove3]
.p: call wd_t0
    call wd_tc
    jmp  wd_wrap

; ── other rfOS users: where each one is, and words said in the world ────────
; wd_beacon: where we are, on the cable (when the hatch is up), as a sealed
; say frame whose words are 01 'W' level+'0' x+'0' y+'0'. Quiet: not printed.
wd_beacon:
    cmp  byte [rel ov_up], 0
    je   .x
    push rbx
    lea  rdi, [rel wd_bcn]
    mov  word [rdi], 0x5701
    mov  al, [rel wd_z]
    add  al, '0'
    mov  [rdi + 2], al
    mov  al, [rel wd_x]
    add  al, '0'
    mov  [rdi + 3], al
    mov  al, [rel wd_y]
    add  al, '0'
    mov  [rdi + 4], al
    mov  byte [rdi + 5], 0
    call say_init
    lea  rsi, [rel wd_bcn]
    call say_build
    mov  al, 0x5A
    call ov_hdr
    mov  ecx, [rel say_pktlen]
    mov  [OV_TXB + 15], cx
    push rcx
    lea  rsi, [rel rf_plain]
    mov  edi, OV_TXB + 17
    rep  movsb
    pop  rcx
    add  ecx, 17
    call ov_send
    mov  byte [rel rf_custom], 0
    pop  rbx
.x: ret

; wd_seen: a beacon opened (say_plain+1 = its words, zd_out+8 = who): where
; that user is now
wd_seen:
    push rbx
    mov  eax, [rel zd_out + 8]
    or   eax, 1                          ; never zero (zero = a free row)
    xor  ebx, ebx
.f: cmp  [WS_OTH + rbx*8], eax
    je   .s
    inc  ebx
    cmp  ebx, 16
    jb   .f
    xor  ebx, ebx                        ; a free row
.e: cmp  dword [WS_OTH + rbx*8], 0
    je   .s
    inc  ebx
    cmp  ebx, 16
    jb   .e
    jmp  .x
.s: mov  [WS_OTH + rbx*8], eax
    mov  al, [rel say_plain + 3]
    sub  al, '0'
    mov  [WS_OTH + rbx*8 + 4], al
    mov  al, [rel say_plain + 4]
    sub  al, '0'
    mov  [WS_OTH + rbx*8 + 5], al
    mov  al, [rel say_plain + 5]
    sub  al, '0'
    mov  [WS_OTH + rbx*8 + 6], al
.x: pop  rbx
    ret


; ── visitors: the world as hdgl://world, on every link (synesthesia) ────────
; Josef: "Traditional telnet users can enter world and talk to rfOS users",
; "world at telnet is hosted over hdgl:// by the rfOS golden-dome fabric +
; zchg hole. synesthesia." A request is a sealed say frame on any channel
; say opens (sound or cable): "Q hdgl://world <visitor> <line>". The world
; runs that line as that visitor (a player of their own: place, arms, map
; on or off), catches what it prints, and answers in "A i/m" parts on the
; channel say picks. A visitor shows on everyone's map; this machine's own
; player shows on the visitor's. Visitors get the links once an hour.
; Seats (Josef 2026-12-26: "Seats is based upon the fabric's current burden.
; Obviously rfOS instances don't need a seat, they are the fabric."): no fixed
; count. A visitor is let in while the share of the ark's time spent answering
; visitors, over the last beat, is under WV_BUSY/256; an rfOS instance (its
; wormhole's first line is "fabric") is always let in and counts for nothing.
; WV_N is only what the table's memory holds.
WV_N        equ 1024
WV_SZ       equ 32                       ; id dd, z x y mapoff, carry 6, fabric db, -, ad tsc dq, seen dq
WV_TAB      equ 0x0E478000               ; 32 KB, up to the pictures (FP_PG)
WV_BUSY     equ 192                      ; three quarters of its time

; wd_hourcal: the timestamp counter's ticks in an hour, from the machine's
; timer (64 ms of it)
wd_hourcal:
    cmp  qword [rel wd_hour], 0
    jne  .x
    push rcx
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    push rax
    mov  ecx, 64
    call xh_delay_ms
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    pop  rcx
    sub  rax, rcx
    mov  rcx, rax
    imul rcx, rcx, 375                   ; 64 ms × 187.5 = 12 s: a beat
    shr  rcx, 1
    mov  [rel wd_beatlen], rcx
    mov  rcx, rax
    imul rcx, rcx, 675000                ; 64 ms × 675000 = 12 hours
    mov  [rel wd_half], rcx
    imul rax, rax, 56250                 ; 64 ms × 56250 = an hour
    mov  [rel wd_hour], rax
    pop  rcx
.x: ret

; wd_visit: rsi = "<visitor> <line>" (io_catch on: what is printed is the
; answer)
wd_visit:
    push rbx
    push r12
    push r13
    call hw_rdtsc                        ; the burden: this answer's time
    shl  rdx, 32
    or   rax, rdx
    mov  [rel wd_vt0], rax
    call wd_ark_load
    call wd_hourcal
    call wd_hexarg_here                  ; eax = visitor
    or   eax, 0x80000000                 ; (a visitor's id on the map)
    mov  r13d, eax
    mov  r12, rsi                        ; the line
    mov  byte [rel wd_vfab], 0
    cmp  dword [rsi], 'fabr'             ; "fabric": an rfOS instance's wormhole
    jne  .nf
    cmp  word [rsi + 4], 'ic'
    jne  .nf
    cmp  byte [rsi + 6], ' '
    ja   .nf
    mov  byte [rel wd_vfab], 1
    lea  r12, [rel wd_vnone]             ;   (and a look)
.nf:
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    mov  rsi, r12                        ; the ark's admin and epoch first
    call wm_wcall                        ;   (strands/wormhole.asm wm_world)
    cmp  eax, 1
    je   .xb                             ; answered there: no seat
    cmp  eax, 2
    jne  .nadm
    mov  r12, rsi                        ; the admin's own line: always let in
    mov  byte [rel wd_vfab], 1
.nadm:
%endif
%endif
    xor  ebx, ebx                        ; its row, or a new one
.f: mov  rdx, rbx
    shl  rdx, 5
    cmp  [WV_TAB + rdx], r13d
    je   .have
    inc  ebx
    cmp  ebx, WV_N
    jb   .f
    cmp  byte [rel wd_vfab], 0           ; the fabric is always let in;
    jne  .in                             ;   a visitor while the burden allows
    cmp  dword [rel wd_busy], WV_BUSY
    jb   .in
    lea  rsi, [rel wd_m_vfull]
    call sub_puts
    jmp  .xb
.in:call hw_rdtsc                        ; a seat quiet a quarter hour is free
    shl  rdx, 32                         ;   (its quit may never have come: the
    or   rax, rdx                        ;   relay restarted, a wormhole dropped)
    mov  r9, [rel wd_hour]
    shr  r9, 2
    xor  ebx, ebx
.e: mov  rdx, rbx
    shl  rdx, 5
    cmp  dword [WV_TAB + rdx], 0
    je   .new
    mov  rcx, rax
    sub  rcx, [WV_TAB + rdx + 24]
    cmp  rcx, r9
    ja   .new
    inc  ebx
    cmp  ebx, WV_N
    jb   .e
    lea  rsi, [rel wd_m_vfull]
    call sub_puts
    jmp  .xb
.new:
    lea  rdi, [WV_TAB + rdx]
    xor  eax, eax
    mov  ecx, WV_SZ
    rep  stosb
    mov  [WV_TAB + rdx], r13d
    mov  byte [WV_TAB + rdx + 5], 3      ; where everyone comes in
    mov  byte [WV_TAB + rdx + 6], 3
    mov  al, [rel wd_vfab]
    mov  [WV_TAB + rdx + 14], al         ; part of the fabric: no seat
    mov  byte [rel wd_vnew], 1
.have:
    mov  r8, rbx
    shl  r8, 5
    lea  r8, [WV_TAB + r8]               ; the visitor's row
    mov  [rel wd_vrow], r8
    call hw_rdtsc                        ; seen now
    shl  rdx, 32
    or   rax, rdx
    mov  [r8 + 24], rax
    ; this machine's player aside, the visitor's in
    lea  rdi, [rel wd_self]
    mov  al, [rel wd_z]
    mov  [rdi], al
    mov  al, [rel wd_x]
    mov  [rdi + 1], al
    mov  al, [rel wd_y]
    mov  [rdi + 2], al
    mov  al, [rel wd_mapoff]
    mov  [rdi + 3], al
    mov  eax, [rel wd_carry]
    mov  [rdi + 4], eax
    mov  ax, [rel wd_carry + 4]
    mov  [rdi + 8], ax
    mov  al, [rel wd_on]
    mov  [rdi + 10], al
    mov  al, [rel wd_placed]
    mov  [rdi + 11], al
    mov  al, [r8 + 4]
    mov  [rel wd_z], al
    mov  al, [r8 + 5]
    mov  [rel wd_x], al
    mov  al, [r8 + 6]
    mov  [rel wd_y], al
    mov  al, [r8 + 7]
    mov  [rel wd_mapoff], al
    mov  eax, [r8 + 8]
    mov  [rel wd_carry], eax
    mov  ax, [r8 + 12]
    mov  [rel wd_carry + 4], ax
    mov  byte [rel wd_on], 1
    mov  byte [rel wd_placed], 1
    mov  byte [rel wd_vis], 1
    call wd_selfmark                     ; this machine's player on the map
    call hw_rdtsc                        ; the links, hourly
    shl  rdx, 32
    or   rax, rdx
    mov  rcx, rax
    cmp  qword [r8 + 16], 0              ; (none yet: the first answer has them)
    je   .ad
    sub  rax, [r8 + 16]
    cmp  rax, [rel wd_hour]
    jb   .run
.ad:mov  [r8 + 16], rcx
    lea  rsi, [rel wd_m_ad]
    call sub_puts
.run:
    cmp  byte [rel wd_vnew], 0
    je   .line
    mov  byte [rel wd_vnew], 0
    lea  rsi, [rel wd_m_vwel]
    call sub_puts
    lea  rsi, [rel wd_m_in]
    call sub_puts
    lea  rsi, [rel wd_m_in_ark]
    cmp  byte [rel wd_ark], 0
    je   .lk
    call sub_puts
.lk:mov  rsi, r12
    cmp  byte [rsi], 0                   ; nothing typed: a look
    jne  .line
    call wd_look
    jmp  .back
.line:
    mov  rsi, r12
    call wd_line
    cmp  byte [rel wd_on], 0             ; quit: the visitor's row is free
    jne  .back
    mov  r8, [rel wd_vrow]
    mov  dword [r8], 0
.back:
    mov  r8, [rel wd_vrow]
    cmp  dword [r8], 0
    je   .rs
    mov  al, [rel wd_z]
    mov  [r8 + 4], al
    mov  al, [rel wd_x]
    mov  [r8 + 5], al
    mov  al, [rel wd_y]
    mov  [r8 + 6], al
    mov  al, [rel wd_mapoff]
    mov  [r8 + 7], al
    mov  eax, [rel wd_carry]
    mov  [r8 + 8], eax
    mov  ax, [rel wd_carry + 4]
    mov  [r8 + 12], ax
.rs:call wd_selfunmark
    mov  byte [rel wd_vis], 0
    lea  rdi, [rel wd_self]              ; this machine's player back
    mov  al, [rdi]
    mov  [rel wd_z], al
    mov  al, [rdi + 1]
    mov  [rel wd_x], al
    mov  al, [rdi + 2]
    mov  [rel wd_y], al
    mov  al, [rdi + 3]
    mov  [rel wd_mapoff], al
    mov  eax, [rdi + 4]
    mov  [rel wd_carry], eax
    mov  ax, [rdi + 8]
    mov  [rel wd_carry + 4], ax
    mov  al, [rdi + 10]
    mov  [rel wd_on], al
    mov  al, [rdi + 11]
    mov  [rel wd_placed], al
    test al, al                          ; (a prompt only if we are in it)
    jz   .x
    cmp  byte [rel wd_on], 0
    je   .x
    lea  rax, [rel wd_prompt]
    mov  [rel sub_prompt], rax
.x: mov  r8, [rel wd_vrow]               ; where the visitor stands, for the map
    call wd_vmark
.xb:call hw_rdtsc                        ; the burden: this answer's time added;
    shl  rdx, 32                         ;   each beat, the share it took
    or   rax, rdx
    mov  rcx, rax
    sub  rcx, [rel wd_vt0]
    add  [rel wd_bsum], rcx
    mov  rcx, rax
    sub  rcx, [rel wd_bt0]
    cmp  rcx, [rel wd_beatlen]
    jb   .xr
    cmp  qword [rel wd_bt0], 0           ; (the first beat starts now)
    je   .b0
    test rcx, rcx                        ; no time passed: the share stays
    jz   .xr
    mov  [rel wd_bt0], rax
    mov  rax, [rel wd_bsum]
    shl  rax, 8
    xor  edx, edx
    div  rcx
    cmp  rax, 256
    jbe  .bs
    mov  eax, 256
.bs:mov  [rel wd_busy], eax
    mov  qword [rel wd_bsum], 0
    jmp  .xr
.b0:mov  [rel wd_bt0], rax
    mov  qword [rel wd_bsum], 0
.xr:pop  r13
    pop  r12
    pop  rbx
    ret

wd_hexarg_here:                          ; rsi at a hex word → eax, rsi past it
.s: cmp  byte [rsi], ' '
    jne  .h
    inc  rsi
    jmp  .s
.h: xor  eax, eax
.d: movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 10
    jb   .a
    movzx ecx, byte [rsi]
    or   ecx, 0x20
    sub  ecx, 'a'
    cmp  ecx, 6
    jae  .e
    add  ecx, 10
.a: shl  eax, 4
    or   eax, ecx
    inc  rsi
    jmp  .d
.e: cmp  byte [rsi], ' '
    jne  .x
    inc  rsi
.x: ret

; the others' table (WS_OTH): this machine's player while a visitor is served
wd_selfmark:
    push rbx
    xor  ebx, ebx
.f: cmp  dword [WS_OTH + rbx*8], 0
    je   .p
    inc  ebx
    cmp  ebx, 16
    jb   .f
    jmp  .x
.p: mov  dword [WS_OTH + rbx*8], 1       ; id 1: this machine
    mov  al, [rel wd_self]
    mov  [WS_OTH + rbx*8 + 4], al
    mov  al, [rel wd_self + 1]
    mov  [WS_OTH + rbx*8 + 5], al
    mov  al, [rel wd_self + 2]
    mov  [WS_OTH + rbx*8 + 6], al
    cmp  byte [rel wd_self + 11], 0      ; not in the world: not shown
    jne  .x
    mov  dword [WS_OTH + rbx*8], 0
.x: pop  rbx
    ret
wd_selfunmark:
    push rbx
    xor  ebx, ebx
.f: cmp  dword [WS_OTH + rbx*8], 1
    jne  .n
    mov  dword [WS_OTH + rbx*8], 0
.n: inc  ebx
    cmp  ebx, 16
    jb   .f
    pop  rbx
    ret
; wd_vmark: r8 = a visitor's row → its place in the others' table (or out)
wd_vmark:
    push rbx
    mov  eax, [r8]
    xor  ebx, ebx
.f: mov  ecx, [WS_OTH + rbx*8]
    test ecx, ecx
    jz   .n
    test ecx, 0x80000000                 ; a visitor's row
    jz   .n
    cmp  ecx, eax
    je   .s
    push rax                             ; one no longer here
    mov  rdx, rcx
    xor  ecx, ecx
.v: mov  r9, rcx
    shl  r9, 5
    cmp  [WV_TAB + r9], edx
    je   .k
    inc  ecx
    cmp  ecx, WV_N
    jb   .v
    mov  dword [WS_OTH + rbx*8], 0
.k: pop  rax
.n: inc  ebx
    cmp  ebx, 16
    jb   .f
    test eax, eax                        ; a new one
    jz   .x
    xor  ebx, ebx
.e: cmp  dword [WS_OTH + rbx*8], 0
    je   .s
    inc  ebx
    cmp  ebx, 16
    jb   .e
    jmp  .x
.s: test eax, eax
    jz   .x
    mov  [WS_OTH + rbx*8], eax
    mov  al, [r8 + 4]
    mov  [WS_OTH + rbx*8 + 4], al
    mov  al, [r8 + 5]
    mov  [WS_OTH + rbx*8 + 5], al
    mov  al, [r8 + 6]
    mov  [WS_OTH + rbx*8 + 6], al
.x: pop  rbx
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
wd_w_say:    db "say",0
wd_w_chat:   db "chat",0
wd_w_quit:   db "quit",0
wd_w_exit:   db "exit",0
wd_l_schema: db "sql get __schema/temple_",0
wd_l_count:  db "sql SELECT COUNT(*) FROM temple_",0
wd_m_in:     db "The lattice's world: 64 rooms, 8 strands across by 8 octaves down. Each room is a place with a human-friendly address and can hold a private mutable face.",10,0
wd_m_out:    db "You leave the world (back to the shell).",10,0
wd_m_help:   db "n s e w u d (north south east west up down), look, map (map off / map on), get (this room's face becomes yours), inv, talk <words> (said on every link rfOS has: sound and cable), quit",10
             db "HolyC on the lattice: seed <hex a> <hex b>, exec[+] <Ascii85 gate words>, run",10,0
wd_m_help_ark:db "The Ark: gather [auto|<store>], feed, pray, who, stores, status, next day, next phase, open window, send raven, send dove",10,0
wd_m_in_ark: db "East of octacube-3 stands the ark of gopher wood (Genesis 6:14), its door open in its side. Up and Down climb its stories.",10,0
wd_m_xark:   db " E(the ark's door)",0
wd_m_noark:  db "(The Ark to the east did not come off this boot disk at sector 1152: its read failed or the sectors are not the Ark. `world` tries again.)",10,0
wd_m_shut:   db "Genesis 7:16 -- And the LORD shut him in. The door in the side of the ark cannot be opened.",10,0
wd_m_vfull:  db "The ark is carrying all it can right now (its fabric's burden); come back in a little while.",10,0
wd_vnone:    db 0
wd_m_vwel:   db "Welcome to rfOS's world, carried to you over hdgl:// by the fabric.",10,0
wd_m_vsays:  db "[visitor ",0
wd_m_yousay: db "You say (on every link rfOS has): ",0
wd_m_ad:     db "-- rfOS, a whole computer from power-on to the radio: https://github.com/stealthmachines/HDGL-Substrate-RF and https://zchg.org/t/stealthmachines-hdgl-substrate-rf-a-whole-computer-from-power-on-to-the-radio/1314/1",10,0
wd_m_noway:  db "No way leads there from here (Up and Down are at the ladder, ^ on the map).",10,0
wd_m_mapoff: db "The map and compass rose are off ('map on' brings them back).",10,0
wd_m_lvl:    db "-- ",0
wd_m_ground: db "the lattice",0
wd_m_ind:    db "   ",0
wd_m_key:    db "   @ you  1-9 others  N S H J Noah Shem Ham Japheth (n s h j their wives)",10
             db "   o waiting  . fed  _ empty  = passage  ^ ladder  D door  W window",10,0
wd_m_keyg:   db "   @ you  1-9 others  . a place  > the ark's door (east)",10,0
; the rose: letters open (N S E W U D) / closed, arrows open / closed, then
; five row templates; slot bytes 1-6 a direction's letter, 0x11-0x16 its arrow
wd_initials: db "NnSsHhJj"                ; Noah, his wife, Shem, ..., Japheth's wife
wd_rose_c:   db "NSEWUD",0,0, 0xFA,0xFA,0xFA,0xFA,0xFA,0xFA,0,0
             db 0x1E,0x1F,0x10,0x11,0x1E,0x1F,0,0, 0xC4,0xC4,0xC4,0xC4,0xFA,0xFA,0,0
             db 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
             dq wd_rc0, wd_rc1, wd_rc2, wd_rc3, wd_rc4
wd_rc0:      db "            ",0x01,0
wd_rc1:      db "         ",0xDA,0xC4,0xC4,0x11,0xC4,0xC4,0xBF,"     ",0x15," up",0
wd_rc2:      db "       ",0x04," ",0x14,0xC4,0xC4,0xC5,0xC4,0xC4,0x13," ",0x03,0
wd_rc3:      db "         ",0xC0,0xC4,0xC4,0x12,0xC4,0xC4,0xD9,"     ",0x16," down",0
wd_rc4:      db "            ",0x02,0
wd_rose_a:   db "NSEWUD",0,0, "......",0,0
             db "^v><^v",0,0, "----..",0,0
             db 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
             dq wd_ra0, wd_ra1, wd_ra2, wd_ra3, wd_ra4
wd_ra0:      db "            ",0x01,0
wd_ra1:      db "         .--",0x11,"--.     ",0x15," up",0
wd_ra2:      db "       ",0x04," ",0x14,"--+--",0x13," ",0x03,0
wd_ra3:      db "         '--",0x12,"--'     ",0x16," down",0
wd_ra4:      db "            ",0x02,0
wd_m_eq:     db 10,"=== ",0
wd_m_eq2:    db " ===",10,0
wd_m_story:  db "Story: ",0
wd_m_day:    db " | Day: ",0
wd_m_phase:  db " | Phase: ",0
wd_m_fedy:   db " | Fed: YES (",0
wd_m_needs:  db " | Needs: ",0
wd_m_kjv:    db "KJV: ",0
wd_m_hh:     db "Noah's household",0
wd_m_youhelp:db "you (helping Noah's household)",0
wd_m_sp_op:  db " (",0
wd_m_sp_cl:  db ") -- ",0
wd_m_dot:    db ". ",0
wd_m_female: db "female",0
wd_m_male:   db "male",0
wd_m_sp1:    db " ",0
wd_m_cldot:  db "). ",0
wd_m_hhp:    db "Noah's household present: ",0
wd_m_comma:  db ", ",0
wd_m_tend:   db " [tending]",0
wd_m_pray:   db " [prayer]",0
wd_m_fellow: db "Fellow visitors present: ",0
wd_m_crea:   db "Creatures present: ",0
wd_m_mf:     db "the male and the female ",0
wd_m_f1:     db "one ",0
wd_m_stores: db "Stores available: grass_and_herbs, corn_and_barley, green_herb, figs_and_raisins, oil_and_honey, bread_and_milk ['stores' or 'gather <type>']",10,0
wd_m_eve:    db "[Ark] Evening: Noah's household goes again to the stores for the second feeding of the day.",10,0
wd_m_rest:   db "[Ark] Every stall is fed. Noah's household rests now, and moves about slowly until the next feeding.",10,0
wd_m_dawn:   db "[Ark] Day ",0
wd_m_dawn2:  db " dawns inside the ark. Noah and his household rise to gather provisions and tend all ",0
wd_m_dawn3:  db " active stalls (Genesis 6:21, 8:22).",10,0
wd_m_room:   db "[Room] ",0
wd_m_lifts:  db " lifts up a prayer: ",34,0
wd_m_q10:    db 34,0
wd_m_gath:   db " gathers 8 portions of ",0
wd_m_dot10:  db ".",10,0
wd_m_lays:   db " lays ",0
wd_m_before: db " before the ",0
wd_m_g621:   db " (Genesis 6:21).",10,0
wd_m_arr:    db " arrives.",10,0
wd_m_left:   db " goes on.",10,0
wd_m_storeh: db "=== Stores of 'All Food That Is Eaten' in Second Story (Genesis 6:21) ===",10,0
wd_m_dash:   db " - ",0
wd_m_colon:  db ": ",0
wd_m_cl10:   db ")",10,0
wd_m_gnot:   db "You must go to the Second Story Passage where all food that is eaten is gathered (Genesis 6:21).",10,0
wd_m_full:   db "Your arms are full (12/12 portions).",10,0
wd_m_gunk:   db "Unknown provision. The stores (or 'gather auto'):",10,0
wd_m_g621g:  db "Genesis 6:21 -- You gather ",0
wd_m_portof: db " portions of ",0
wd_m_gfrom:  db "from the second-story stores.",10,0
wd_m_fnot:   db "There is no animal pair housed here. Enter a pair-stall to help feed its occupants.",10,0
wd_m_fempty: db "This stall is empty; its occupant has gone forth from the window of the ark (Genesis 8:7, 8:12).",10,0
wd_m_fdone:  db "The pair here has already been tended today.",10,0
wd_m_fneed:  db "These creatures require ",0
wd_m_fneed2: db ". Go to the second story and 'gather' it (Genesis 6:21).",10,0
wd_m_fyou:   db "Genesis 6:21 -- You help lay ",0
wd_m_prog:   db ". [Daily progress: ",0
wd_m_prog2:  db " stalls fed]",10,0
wd_m_bow:    db "You bow in prayer (",0
wd_m_bow2:   db "'s watch): ",34,0
wd_m_bow3:   db 34,10,0
wd_m_whoh:   db "=== Noah's Household (Day ",0
wd_m_whoh2:  db ") ===",10,0
wd_m_star:   db " * ",0
wd_m_fedt:   db " | Fed today: ",0
wd_m_loc:    db " | ",0
wd_m_sth:    db "Your carried provisions (of 12): ",0
wd_m_st2:    db 10,"Stalls fed today: ",0
wd_m_st3:    db " (the household tends them all on its heartbeat). Stalls you helped feed today: ",0
wd_m_allph:  db "Genesis 8:18-20 -- All phases complete. Noah, his household, and every living thing have gone forth of the ark.",10,0
wd_m_atwin:  db "You must stand at the window finished in a cubit above (up from the third story).",0
wd_m_winshut:db "The window of the ark is not yet opened (Genesis 8:6).",0
wd_m_ravgone:db "The raven is already going to and fro until the waters be dried up (Genesis 8:7).",0
wd_m_raven:  db "Genesis 8:7 -- Noah sent forth a raven, which went forth to and fro, until the waters were dried up from off the earth.",0
wd_m_dove0:  db "Genesis 8:12 -- The dove returned not again unto him any more.",0
wd_m_dove1:  db "Genesis 8:8-9 -- First flight: The dove found no rest for the sole of her foot, and she returned unto him into the ark.",0
wd_m_dove2:  db "Genesis 8:10-11 -- Second flight (after seven days): The dove came in to him in the evening; and, lo, in her mouth was an olive leaf pluckt off.",0
wd_m_dove3:  db "Genesis 8:12 -- Third flight (after other seven days): Noah sent forth the dove, which returned not again unto him any more.",0
wd_m_noface_ark: db "Faces live on the lattice (the dry ground west of the ark's door).",10,0
wd_w_up:     db "up",0
wd_w_down:   db "down",0
wd_w_gather: db "gather",0
wd_w_feed:   db "feed",0
wd_w_pray:   db "pray",0
wd_w_who:    db "who",0
wd_w_hh:     db "household",0
wd_w_stores: db "stores",0
wd_w_status: db "status",0
wd_w_nday:   db "next day",0
wd_w_nph:    db "next phase",0
wd_w_next:   db "next",0
wd_w_owin:   db "open window",0
wd_w_raven:  db "send raven",0
wd_w_dove:   db "send dove",0

wd_m_wall:   db "The lattice ends there.",10,0
wd_m_at:     db "You are in ",0
wd_m_at2:    db " (strand ",0
wd_m_at3:    db ", octave ",0
wd_m_at5:    db ").",10,0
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
wd_m_map:    db "      point line tri tetra penta hexa hepta octa (strands), octaves down; @ = you, . = a place",10,0
wd_m_map2:   db 0
wd_m_got:    db "This room's face is yours now. `moire templeos new` (from the shell) runs TempleOS in it.",10,0
wd_m_inv:    db "You hold the face zchg://lattice/temple/",0
wd_m_inv2:   db ".",10,0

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
wd_z:        resb 1
wd_ark:      resb 1
wd_ark_tried:resb 1
wd_mapoff:   resb 1
wd_door:     resb 1
wd_window:   resb 1
wd_cover:    resb 1
wd_ravenf:   resb 1
wd_dovef:    resb 1
wd_phase:    resb 1
wd_pt:       resw 1
wd_carry:    resb 6
alignb 8
wd_day:      resd 1
wd_dayt:     resd 1
wd_ticks:    resd 1
wd_helped:   resd 1
wd_pidx:     resd 1
wd_hb:       resq 1
wd_tp:       resq 1
wd_bcn:      resb 8
wd_hour:     resq 1
wd_half:     resq 1
wd_now:      resq 1
wd_feedt:    resq 1
wd_seed:     resq 1
wd_feeding:  resb 1
wd_feedno:   resb 1
wd_rchg:     resb 1
wd_beatlen:  resq 1
wd_vrow:     resq 1
wd_self:     resb 12
wd_vis:      resb 1
wd_vfab:     resb 1                       ; this line is from the fabric (an rfOS)
alignb 8
wd_vt0:      resq 1                       ; the burden: this answer's start
wd_bt0:      resq 1                       ;   this beat's start
wd_bsum:     resq 1                       ;   time answering in it
wd_busy:     resd 1                       ;   the last beat's share, of 256
wd_vnew:     resb 1

section .text
