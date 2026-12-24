; ════════════════════════════════════════════════════════════════════════════
; face_disk.asm — TempleOS's own hard disk (C:), mutable, kept in HDGL-SQL
;
; Josef: "Temple exists immutable as a face, it can run our OS inside of it
; for comms, whereby the mutable sandbox/playground is made possible,
; rebootable"; "our sandbox (mutable) Temple being able to utilize our HDGL
; SQL fs". The ISO stays the immutable release (the CD node, T:). This is the
; mutable part: an ATA disk where TempleOS looks for one (first IDE channel,
; 0x1F0-0x1F7 / 0x3F6, master), whose sectors are rows of an HDGL-SQL table:
;
;   temple_c (lba INTEGER PRIMARY KEY, d TEXT)    d = the 512 bytes in hex
;
; Every write lands in substrate RAM at once (the face never waits on the
; stick). Written out (when TempleOS flushes its cache, when 4096 sectors are
; waiting, whenever the face stops), each changed 4 KB of C: goes to the
; block store (strands/blocks.asm) under its Ω name, kept once; C:'s map of
; 131,072 names is itself 512 named blocks, their 512 names two more: the
; whole C: folds to one 32-byte root, and that root is the one row the table
; gets (lba 1048576, d = 64 hex), one signed statement per write-out (gate8n:
; 87 MB of sector rows overflowed the store's 32 MiB and broke its signs).
; Rows of single sectors from before gate8n are still read back first. On
; the next boot the first `moire templeos` reads the root, the map, the
; blocks: Temple's C: survives reboots and power-off. Never written sectors
; read as zeros.
;   moire templeos disk          what is held, what still waits
;   moire templeos disk reset    an empty C: (DELETE FROM temple_c; the store
;                                is append-only, so the old rows stay in its
;                                history)
; The store must be open (`sql open <secret>`); if it is not, the face opens
; it with "josef-sandbox", the secret the bench uses.
; ════════════════════════════════════════════════════════════════════════════

TD_IDX      equ 0x37000000               ; lba → slot, 1M entries × 8 B
TD_IDXN     equ 1 << 20
TD_SLBA     equ 0x37800000               ; slot → lba (u32)
TD_DFLAG    equ 0x37900000               ; slot waiting for the table (byte)
TD_DLIST    equ 0x37A00000               ; slots waiting (u32)
TD_SQL      equ 0x37C00000               ; statement text (≤ 1 MB)
TD_POOL     equ 0x38000000               ; sectors, 128 MB
TD_SLOTS    equ 0x40000                  ; 262,144 sectors
TD_SECTORS  equ 0x100000                 ; C: = 512 MB as TempleOS sees it
TD_BATCH    equ 32                       ; rows per INSERT
TD_WAITMAX  equ 4096
TD_IDLE     equ 128                      ; face rounds with no new write → write C: out
TD_SLICE    equ 512                      ; rows per write-out piece (one face round at most)
TD_MAP      equ 0x37D00000               ; block → its 16-byte name, 2 MB
TD_BLKS     equ TD_SECTORS / 8           ; 131,072 blocks of 4 KB
TD_MPAGES   equ TD_BLKS / 256            ; 512 pages of names
TD_ROOT     equ 0x37F00000               ; page → name, 8 KB (two blocks)
TD_BLKD     equ 0x37F10000               ; blocks done in this piece (bits)
TD_BUF      equ 0x37F20000               ; one block, 4 KB
TD_PGD      equ 0x37F21000               ; pages of names changed (bits)
TD_ROOTLBA  equ TD_SECTORS               ; the root's row in the table

section .text

; ── the pool ────────────────────────────────────────────────────────────────
; td_find: eax = lba → rax = its sector in RAM, 0 when never written
td_find:
    push rcx
    push rdx
    lea  edx, [rax + 1]                  ; key = lba + 1 (0 = empty)
    imul ecx, eax, 0x9E3779B1
    shr  ecx, 12                         ; 20 bits
.p: mov  rax, [TD_IDX + rcx*8]
    test rax, rax
    jz   .no
    cmp  eax, edx
    je   .y
    inc  ecx
    and  ecx, TD_IDXN - 1
    jmp  .p
.y: shr  rax, 32
    shl  rax, 9
    add  rax, TD_POOL
    jmp  .x
.no:xor  eax, eax
.x: pop  rdx
    pop  rcx
    ret

; td_slot: eax = lba → rax = its sector (a new zeroed one if needed), 0 = full
td_slot:
    push rcx
    push rdx
    push rdi
    mov  edi, eax
    lea  edx, [rax + 1]
    imul ecx, eax, 0x9E3779B1
    shr  ecx, 12
.p: mov  rax, [TD_IDX + rcx*8]
    test rax, rax
    jz   .new
    cmp  eax, edx
    je   .y
    inc  ecx
    and  ecx, TD_IDXN - 1
    jmp  .p
.new:
    mov  eax, [rel td_used]
    cmp  eax, TD_SLOTS
    jae  .full
    inc  dword [rel td_used]
    mov  [TD_SLBA + rax*4], edi
    shl  rax, 32
    or   rax, rdx
    mov  [TD_IDX + rcx*8], rax
    shr  rax, 32
    shl  rax, 9
    add  rax, TD_POOL
    push rcx
    push rax
    mov  rdi, rax                        ; fresh: zeros
    mov  ecx, 64
    xor  eax, eax
    rep  stosq
    pop  rax
    pop  rcx
    jmp  .x
.y: shr  rax, 32
    shl  rax, 9
    add  rax, TD_POOL
    jmp  .x
.full:
    xor  eax, eax
.x: pop  rdi
    pop  rdx
    pop  rcx
    ret

; td_read: eax = lba, rdi = 512 bytes out
td_read:
    push rax
    push rcx
    push rsi
    push rdi
    call td_find
    test rax, rax
    jz   .z
    mov  rsi, rax
    mov  ecx, 64
    rep  movsq
    jmp  .x
.z: mov  ecx, 64
    rep  stosq
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rax
    ret

; td_write: eax = lba, rsi = 512 bytes; dl = 1 to queue it for the table
td_write:
    push rax
    push rcx
    push rsi
    push rdi
    call td_slot
    test rax, rax
    jz   .x
    mov  rdi, rax
    mov  ecx, 64
    rep  movsq
    test dl, dl
    jz   .x
    sub  rax, TD_POOL                    ; slot
    shr  rax, 9
    cmp  byte [TD_DFLAG + rax], 0
    jne  .x
    mov  byte [TD_DFLAG + rax], 1
    mov  dword [rel td_age], 0
    mov  ecx, [rel td_nwait]
    mov  [TD_DLIST + rcx*4], eax
    inc  dword [rel td_nwait]
    cmp  dword [rel td_nwait], TD_WAITMAX
    jb   .x
    mov  byte [rel td_flushgo], 1
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rax
    ret

; ── the table ───────────────────────────────────────────────────────────────
; td_sql: rsi = "sql …" line, run by the store with the console sink in rax
td_sql:
    push rax
    push rbx
    push rcx
    push rdx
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
    mov  [rel bs_sink], rax
    call bs_sql
    mov  qword [rel bs_sink], 0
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
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

td_null:                                 ; a console that keeps nothing
    ret

; td_line: rsi = prefix, rdx = suffix → rsi = td_line "prefix<name>suffix"
td_line:
    push rdi
    lea  rdi, [rel td_lbuf]
    call td_cpy
    push rsi
    lea  rsi, [rel td_name]
    call td_cpy
    mov  rsi, rdx
    call td_cpy
    pop  rsi
    mov  byte [rdi], 0
    lea  rsi, [rel td_lbuf]
    pop  rdi
    ret

; td_addr: print this face's address (its room in the world)
td_addr:
    lea  rsi, [rel td_m_addr]
    call sub_puts
    lea  rsi, [rel td_name]
    call sub_puts
    lea  rsi, [rel td_m_addr2]
    call sub_puts
    lea  rsi, [rel td_name]
    call sub_puts
    lea  rsi, [rel td_m_addr3]
    jmp  sub_puts

; td_open: the store open and the table there → eax = 1
td_open:
    cmp  byte [rel bs_secret], 0
    jne  .t
    lea  rsi, [rel td_l_open]            ; nobody opened it this boot
    lea  rax, [rel td_null]
    call td_sql
    lea  rsi, [rel td_m_opened]
    call sub_puts
.t: lea  rsi, [rel td_l_create]
    lea  rdx, [rel td_l_create2]
    call td_line
    lea  rax, [rel td_null]
    call td_sql
    cmp  byte [rel bs_on], 0
    setne al
    movzx eax, al
    ret

td_nm0:                                  ; no name yet: "c"
    cmp  byte [rel td_name], 0
    jne  .x
    mov  word [rel td_name], 'c'
.x: ret

; td_load: once per boot, before the first face: the table into RAM
td_load:
    call td_nm0
    cmp  byte [rel td_loaded], 0
    jne  .x
    cmp  byte [rel bs_on], 0             ; (needs the store module on the disk)
    jne  .go
    push rsi
    lea  rsi, [rel td_l_probe]           ; loads it, quietly
    lea  rax, [rel td_null]
    call td_sql
    pop  rsi
    cmp  byte [rel bs_on], 0
    je   .x
.go:call td_open
    test eax, eax
    jz   .x
    mov  rdi, TD_IDX                     ; RAM from an earlier boot is not ours
    mov  ecx, TD_IDXN
    xor  eax, eax
    rep  stosq
    mov  rdi, TD_DFLAG
    mov  ecx, TD_SLOTS / 8
    rep  stosq
    mov  dword [rel td_used], 0
    mov  dword [rel td_nwait], 0
    call td_minit                        ; an empty map (every block: zeros)
    mov  byte [rel td_loaded], 1
    mov  dword [rel td_pst], 0
    mov  dword [rel td_rows], 0
    mov  byte [rel td_hasroot], 0
    lea  rsi, [rel td_l_select]
    lea  rdx, [rel td_l_none]
    call td_line
    lea  rax, [rel td_parse]
    call td_sql
    call td_rload                        ; the root: map, then blocks
    call td_addr
    lea  rsi, [rel td_m_load]
    call sub_puts
    mov  eax, [rel td_rows]
    call sub_putdec
    lea  rsi, [rel td_m_load2]
    call sub_puts
.x: ret

; td_parse: the console of "SELECT * FROM temple_c": rows "lba|hex"
td_parse:
    push rax
    push rcx
    push rdx
    push rsi
    cmp  al, 13
    je   .x
    cmp  al, 10
    je   .eol
    mov  ecx, [rel td_pst]
    cmp  ecx, -1
    je   .x                              ; a line that is no row: skip it
    test ecx, ecx
    jnz  .hex
    cmp  al, '|'
    je   .bar
    sub  al, '0'
    cmp  al, 9
    ja   .bad
    movzx eax, al
    mov  edx, [rel td_plba]
    imul edx, edx, 10
    add  edx, eax
    mov  [rel td_plba], edx
    mov  byte [rel td_pdig], 1
    jmp  .x
.bar:
    cmp  byte [rel td_pdig], 0
    je   .bad
    mov  dword [rel td_pst], 1
    mov  dword [rel td_pn], 0
    jmp  .x
.hex:
    mov  edx, [rel td_pn]                ; nibbles so far
    cmp  edx, 1024
    jae  .bad
    cmp  al, '0'
    jb   .bad
    cmp  al, '9'
    jbe  .d
    or   al, 0x20
    cmp  al, 'a'
    jb   .bad
    cmp  al, 'f'
    ja   .bad
    sub  al, 'a' - 10 - '0'
.d: sub  al, '0'
    lea  rsi, [rel td_pbuf]
    mov  ecx, edx
    shr  ecx, 1
    test edx, 1
    jnz  .lo
    shl  al, 4
    mov  [rsi + rcx], al
    jmp  .nx
.lo:or   [rsi + rcx], al
.nx:inc  dword [rel td_pn]
    jmp  .x
.eol:
    cmp  dword [rel td_pst], 1
    jne  .rst
    cmp  dword [rel td_pn], 64           ; the root row
    jne  .sec
    cmp  dword [rel td_plba], TD_ROOTLBA
    jne  .rst
    lea  rsi, [rel td_pbuf]
    lea  rdi, [rel td_root]
    mov  ecx, 32
    rep  movsb
    mov  byte [rel td_hasroot], 1
    jmp  .rst
.sec:
    cmp  dword [rel td_pn], 1024
    jne  .rst
    mov  eax, [rel td_plba]
    lea  rsi, [rel td_pbuf]
    xor  edx, edx                        ; from the table: nothing to queue
    call td_write
    inc  dword [rel td_rows]
.rst:
    mov  dword [rel td_pst], 0
    mov  dword [rel td_plba], 0
    mov  byte [rel td_pdig], 0
    jmp  .x
.bad:
    mov  dword [rel td_pst], -1
.x: pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; td_flush: every waiting sector to the table, piece by piece (call with no
; face session open). The hatch is answered between statements.
td_flush:
    push rcx
.l: cmp  dword [rel td_nwait], 0
    je   .x
    cmp  byte [rel td_loaded], 0
    je   .x
    mov  ecx, TD_SLICE
    call td_flush_n
    jmp  .l
.x: mov  byte [rel td_flushgo], 0
    pop  rcx
    ret

; td_flush_n: ecx = rows at most, taken from the end of the waiting list:
; the 4 KB block of each goes to the block store (once per piece), its name
; into the map. What is left stays waiting with td_flushgo set, so the face
; loop writes the next piece one round later: a round never holds the core
; for the whole backlog (gate8h: the H81 went silent for 30 s inside one
; `type` line). The piece that empties the list writes the root.
td_flush_n:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  byte [rel td_flushgo], 0
    mov  dword [rel td_age], 0
    mov  r14d, [rel td_nwait]            ; end of this piece
    test r14d, r14d
    jz   .x
    cmp  byte [rel td_loaded], 0
    je   .x
    mov  r12d, r14d
    sub  r12d, ecx
    jae  .s0
    xor  r12d, r12d
.s0:mov  r15d, r12d                      ; start: what stays waiting
    mov  eax, r14d
    sub  eax, r12d
    mov  edx, r14d
    mov  cx, BB_FLUSH0
    call bb_ev
    call bb_out
.row:
    cmp  r12d, r14d
    jae  .clr
    mov  ebx, [TD_DLIST + r12*4]         ; slot
    mov  byte [TD_DFLAG + rbx], 0
    mov  eax, [TD_SLBA + rbx*4]
    shr  eax, 3                          ; its block
    bts  [TD_BLKD], eax
    jc   .rn                             ; already put in this piece
    call td_bput
    test eax, eax
    jz   .full
.rn:inc  r12d
    test r12d, 63
    jnz  .row
    OVTICK                               ; the hatch stays answered
    jmp  .row
.clr:mov  r12d, r15d                     ; the piece's block bits back to 0
.cl:cmp  r12d, r14d
    jae  .end
    mov  ebx, [TD_DLIST + r12*4]
    mov  eax, [TD_SLBA + rbx*4]
    shr  eax, 3
    btr  [TD_BLKD], eax
    inc  r12d
    jmp  .cl
.end:
    mov  eax, r14d
    sub  eax, r15d
    add  [rel td_saved], eax
    mov  [rel td_nwait], r15d
    test r15d, r15d
    jz   .root
    mov  byte [rel td_flushgo], 1        ; more: the next round
    jmp  .ok
.root:
    call td_rput
    test eax, eax
    jnz  .ok
.full:
    lea  rsi, [rel td_m_full]
    call sub_puts
    mov  [rel td_nwait], r15d
.ok:mov  eax, r15d
    mov  edx, [BB_RAM + BB_WR]
    mov  cx, BB_FLUSH1
    call bb_ev
    call bb_out
.x: pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; td_bput: eax = block → its 8 sectors from RAM to the block store, its name
; into the map (its page of names marked changed). eax = 1 ok, 0 full
td_bput:
    push rbx
    push rcx
    push rsi
    push rdi
    mov  ebx, eax
    mov  edi, TD_BUF
    shl  eax, 3
    mov  ecx, 8
.s: call td_read
    add  rdi, 512
    inc  eax
    loop .s
    mov  esi, TD_BUF
    call bk_put
    test eax, eax
    jz   .x
    mov  edi, ebx
    shl  rdi, 4
    add  rdi, TD_MAP
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    mov  eax, ebx
    shr  eax, 8
    bts  [TD_PGD], eax
    mov  eax, 1
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
    ret

; td_rput: the changed pages of names to the block store, the root (their
; 512 names, two blocks), the store's names and header to the stick, then
; the one row: lba 1048576, d = the two root names in hex. eax = 1 ok
td_rput:
    push rbx
    push rcx
    push rsi
    push rdi
    xor  ebx, ebx
.p: cmp  ebx, TD_MPAGES
    jae  .r
    btr  [TD_PGD], ebx
    jnc  .pn
    mov  esi, ebx
    shl  esi, 12
    add  esi, TD_MAP
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  edi, 4
    add  edi, TD_ROOT
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
.pn:inc  ebx
    jmp  .p
.r: mov  esi, TD_ROOT
    call bk_put
    test eax, eax
    jz   .no
    lea  rdi, [rel td_root]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    mov  esi, TD_ROOT + 4096
    call bk_put
    test eax, eax
    jz   .no
    lea  rdi, [rel td_root + 16]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    call bk_sync                         ; blocks, names, header: on the stick
    test eax, eax                        ;   before the row that points at them
    jz   .no
    mov  rdi, TD_SQL
    lea  rsi, [rel td_l_ins]
    call td_cpy
    lea  rsi, [rel td_name]
    call td_cpy
    lea  rsi, [rel td_l_ins2]
    call td_cpy
    mov  byte [rdi], '('
    inc  rdi
    mov  eax, TD_ROOTLBA
    call td_dec
    mov  word [rdi], ",'"
    add  rdi, 2
    lea  rsi, [rel td_root]
    mov  ecx, 32
.hx:lodsb
    mov  ah, al
    shr  al, 4
    call td_nib
    mov  al, ah
    call td_nib
    loop .hx
    mov  word [rdi], "')"
    add  rdi, 2
    mov  byte [rdi], 0
    mov  rsi, TD_SQL
    lea  rax, [rel td_null]
    call td_sql
    inc  dword [rel td_nst]
    mov  eax, 1
    jmp  .x
.no:xor  eax, eax
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
    ret

; td_minit: the block store open; an empty C:'s map (every name: the zero
; block's), its pages' names in the root. td_zname / td_zpage: the zero block's
; and an all-zero page of names' names
td_minit:
    push rcx
    push rsi
    push rdi
    call bk_open
    mov  edi, TD_BUF
    xor  eax, eax
    mov  ecx, 512
    rep  stosq
    mov  esi, TD_BUF
    call bk_name
    lea  rdi, [rel td_zname]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    mov  edi, TD_MAP
    mov  ecx, TD_BLKS
.m: mov  rax, [rel td_zname]
    mov  [rdi], rax
    mov  rax, [rel td_zname + 8]
    mov  [rdi + 8], rax
    add  rdi, 16
    loop .m
    mov  esi, TD_MAP
    call bk_name
    lea  rdi, [rel td_zpage]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    mov  edi, TD_ROOT
    mov  ecx, TD_MPAGES
.r: mov  rax, [rel td_zpage]
    mov  [rdi], rax
    mov  rax, [rel td_zpage + 8]
    mov  [rdi + 8], rax
    add  rdi, 16
    loop .r
    mov  edi, TD_PGD
    xor  eax, eax
    mov  ecx, TD_MPAGES / 64
    rep  stosq
    mov  edi, TD_BLKD
    mov  ecx, TD_BLKS / 64
    rep  stosq
    pop  rdi
    pop  rsi
    pop  rcx
    ret

; td_rload: the root row found: its two blocks (the pages' names), the pages
; of names that are not all zeros, then every block that is not zeros, into
; RAM. Each block is folded again on the way in (bk_get): a wrong one is
; counted, never taken.
td_rload:
    cmp  byte [rel td_hasroot], 0
    je   .x
    push rbx
    push rcx
    push rsi
    push rdi
    mov  dword [rel td_rbad], 0
    mov  dword [rel td_rblk], 0
    lea  rsi, [rel td_root]
    mov  edi, TD_ROOT
    call bk_get
    test eax, eax
    jz   .bad
    lea  rsi, [rel td_root + 16]
    mov  edi, TD_ROOT + 4096
    call bk_get
    test eax, eax
    jz   .bad
    xor  ebx, ebx
.p: cmp  ebx, TD_MPAGES
    jae  .b
    mov  esi, ebx
    shl  esi, 4
    add  esi, TD_ROOT
    mov  rax, [rsi]
    cmp  rax, [rel td_zpage]
    jne  .pg
    mov  rax, [rsi + 8]
    cmp  rax, [rel td_zpage + 8]
    je   .pn
.pg:mov  edi, ebx
    shl  edi, 12
    add  edi, TD_MAP
    call bk_get
    test eax, eax
    jnz  .pn
    inc  dword [rel td_rbad]
.pn:inc  ebx
    jmp  .p
.b: xor  ebx, ebx
.bl:cmp  ebx, TD_BLKS
    jae  .done
    mov  esi, ebx
    shl  rsi, 4
    add  rsi, TD_MAP
    mov  rax, [rsi]
    cmp  rax, [rel td_zname]
    jne  .bg
    mov  rax, [rsi + 8]
    cmp  rax, [rel td_zname + 8]
    je   .bn
.bg:mov  edi, TD_BUF
    call bk_get
    test eax, eax
    jz   .bb
    inc  dword [rel td_rblk]
    mov  eax, ebx
    shl  eax, 3
    mov  esi, TD_BUF
    mov  ecx, 8
.w: xor  edx, edx                        ; from the store: nothing to queue
    call td_write
    add  rsi, 512
    inc  eax
    loop .w
    jmp  .bt
.bb:inc  dword [rel td_rbad]
.bt:test ebx, 255
    jnz  .bn
    OVTICK
.bn:inc  ebx
    jmp  .bl
.done:
    lea  rsi, [rel td_m_rl]
    call sub_puts
    mov  eax, [rel td_rblk]
    call sub_putdec
    lea  rsi, [rel td_m_rl2]
    call sub_puts
    mov  eax, [rel td_rbad]
    call sub_putdec
    lea  rsi, [rel td_m_rl3]
    call sub_puts
    jmp  .y
.bad:
    lea  rsi, [rel td_m_rlx]
    call sub_puts
.y: pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
.x: ret

td_nib:                                  ; al low nibble → hex at rdi
    and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .s
    add  al, 'a' - '9' - 1
.s: stosb
    ret
td_cpy:                                  ; rsi string → rdi (no zero)
.l: lodsb
    test al, al
    jz   .x
    stosb
    jmp  .l
.x: ret
td_dec:                                  ; eax → decimal at rdi
    push rbx
    push rcx
    push rdx
    mov  ebx, 10
    xor  ecx, ecx
.d: xor  edx, edx
    div  ebx
    add  dl, '0'
    push rdx
    inc  ecx
    test eax, eax
    jnz  .d
.p: pop  rax
    stosb
    loop .p
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; td_cmd: rsi after "disk" → status / reset
td_cmd:
    call td_nm0
    cmp  byte [rsi], ' '
    jne  .st
    inc  rsi
    cmp  dword [rsi], 'rese'
    je   .rs
    cmp  dword [rsi], 'chec'
    je   td_check
    cmp  dword [rsi], 'trac'
    je   ad_trshow
    cmp  dword [rsi], 'last'             ; the black box: previous boot
    je   bb_cmd
    cmp  word [rsi], 'bo'                ; this boot
    je   bb_cmd
    ; a name: this private face's address (a-z, 0-9, up to 24)
    lea  rdi, [rel td_name]
    xor  ecx, ecx
.nm:mov  al, [rsi + rcx]
    cmp  al, '0'
    jb   .ne
    cmp  al, '9'
    jbe  .nk
    or   al, 0x20
    cmp  al, 'a'
    jb   .ne
    cmp  al, 'z'
    ja   .ne
.nk:mov  [rdi + rcx], al
    inc  ecx
    cmp  ecx, 24
    jb   .nm
.ne:test ecx, ecx
    jz   .st
    mov  byte [rdi + rcx], 0
    cmp  byte [rel td_loaded], 0
    je   .nl
    call td_flush                        ; the old face's C: written out first
    mov  byte [rel td_loaded], 0         ; the next fresh face reads the new one
    lea  rsi, [rel td_m_room]
    call sub_puts
.nl:call td_addr
    ret
.rs:call td_load
    lea  rsi, [rel td_l_reset]
    lea  rdx, [rel td_l_none]
    call td_line
    lea  rax, [rel td_null]
    call td_sql
    mov  rdi, TD_IDX                     ; RAM: empty too
    mov  ecx, TD_IDXN
    xor  eax, eax
    rep  stosq
    mov  rdi, TD_DFLAG
    mov  ecx, TD_SLOTS / 8
    rep  stosq
    mov  dword [rel td_used], 0
    mov  dword [rel td_nwait], 0
    call td_minit
    lea  rsi, [rel td_m_reset]
    call sub_puts
    ret
.st:call td_load
    call td_addr
    lea  rsi, [rel td_m_st]
    call sub_puts
    mov  eax, [rel td_used]
    call sub_putdec
    lea  rsi, [rel td_m_st2]
    call sub_puts
    mov  eax, [rel td_nwait]
    call sub_putdec
    lea  rsi, [rel td_m_st3]
    call sub_puts
    mov  eax, [rel td_saved]
    call sub_putdec
    lea  rsi, [rel td_m_st4]
    call sub_puts
    ret

; td_check: a sector out and back through the table (C: sector 1048575,
; the last one: TempleOS's partitions don't reach it)
td_check:
    call td_load
    cmp  byte [rel td_loaded], 0
    je   .bad
    lea  rdi, [rel ad_buf]               ; a pattern from the lattice tick
    mov  rax, [rel sub_lattice_tick]
    mov  rdx, [rel ph_k64]
    mov  ecx, 64
.p: stosq
    add  rax, rdx
    loop .p
    mov  eax, TD_SECTORS - 1
    lea  rsi, [rel ad_buf]
    mov  dl, 1
    call td_write
    call td_flush
    mov  byte [rel td_loaded], 0         ; forget RAM, read the table again
    call td_load
    lea  rdi, [rel td_pbuf]
    mov  eax, TD_SECTORS - 1
    call td_read
    lea  rsi, [rel ad_buf]
    lea  rdi, [rel td_pbuf]
    mov  ecx, 512
    repe cmpsb
    jne  .bad
    lea  rsi, [rel td_m_chk]
    jmp  sub_puts
.bad:
    lea  rsi, [rel td_m_chkx]
    jmp  sub_puts

; ── the ATA disk where TempleOS looks: first channel, master ─────────────────
ad_present:                              ; ZF = 1 when the master is selected
    test byte [rel ad_dev], 0x10         ; and C: is there (registers kept)
    jnz  .n
    cmp  byte [rel td_loaded], 0
    je   .n
    cmp  eax, eax
    ret
.n: push rax
    xor  eax, eax
    inc  eax                             ; ZF = 0
    pop  rax
    ret

ad_sig:                                  ; the ATA signature
    mov  byte [rel ad_cnt], 1
    mov  byte [rel ad_lba0], 1
    mov  byte [rel ad_lba1], 0
    mov  byte [rel ad_lba2], 0
    mov  byte [rel ad_stat], 0x50
    mov  byte [rel ad_mode], 0
    mov  byte [rel ad_err], 1            ; diagnostics passed
    ret

ad_reset:                                ; each fresh face
    lea  rdi, [rel ad_state]
    mov  ecx, ad_state_end - ad_state
    xor  eax, eax
    rep  stosb
    jmp  ad_sig

ad_irq:                                  ; C:'s line, IRQ 14 (unless nIEN)
    test byte [rel ad_ctl], 2
    jnz  .x
    or   word [rel tf_irq_pend], 0x4000
.x: ret

ad_abort:
    call ad_irq
    mov  byte [rel ad_err], 0x04
    mov  byte [rel ad_stat], 0x51
    mov  byte [rel ad_mode], 0
    ret

; ad_range: from the registers → ad_lba, ad_left; CF = 1 when out of C:
ad_range:
    movzx eax, byte [rel ad_lba2]
    shl  eax, 8
    mov  al, [rel ad_lba1]
    shl  eax, 8
    mov  al, [rel ad_lba0]
    cmp  byte [rel ad_ext], 0
    jne  .e
    movzx ecx, byte [rel ad_dev]
    and  ecx, 15
    shl  ecx, 24
    or   eax, ecx
    movzx ecx, byte [rel ad_cnt]
    test ecx, ecx
    jnz  .c
    mov  ecx, 256
    jmp  .c
.e: movzx ecx, byte [rel ad_hlba0]       ; bits 24..31 (higher bits: out anyway)
    shl  ecx, 24
    or   eax, ecx
    cmp  byte [rel ad_hlba1], 0
    jne  .out
    cmp  byte [rel ad_hlba2], 0
    jne  .out
    movzx ecx, byte [rel ad_hcnt]
    shl  ecx, 8
    mov  cl, [rel ad_cnt]
    test ecx, ecx
    jnz  .c
    mov  ecx, 65536
.c: mov  [rel ad_lba], eax
    mov  [rel ad_left], ecx
    add  eax, ecx
    jc   .out
    cmp  eax, TD_SECTORS
    ja   .out
    clc
    ret
.out:
    stc
    ret

ad_command:                              ; al = command
    mov  [rel ad_cmdb], al
    mov  byte [rel ad_err], 0
    mov  byte [rel ad_ext], 0
    cmp  al, 0xEC
    je   .ident
    cmp  al, 0x20
    je   .rd
    cmp  al, 0x21
    je   .rd
    cmp  al, 0xC4
    je   .rd
    cmp  al, 0x24
    je   .rde
    cmp  al, 0x29
    je   .rde
    cmp  al, 0x30
    je   .wr
    cmp  al, 0x31
    je   .wr
    cmp  al, 0xC5
    je   .wr
    cmp  al, 0x34
    je   .wre
    cmp  al, 0x39
    je   .wre
    cmp  al, 0xE7                        ; flush cache: to the table
    je   .fl
    cmp  al, 0xEA
    je   .fl
    cmp  al, 0xF8                        ; read native max address
    je   .max
    cmp  al, 0x27
    je   .maxe
    cmp  al, 0xE5                        ; check power mode: active
    je   .pwr
    cmp  al, 0xC6                        ; set multiple, set features, init
    je   .ok                             ; parameters, recalibrate, idle,
    cmp  al, 0xEF                        ; standby, verify: nothing to do
    je   .ok
    cmp  al, 0x37                        ; set max address (ext): C: stays 512 MB,
    je   .ok                             ;   TempleOS's ATAInit sends it each probe
    cmp  al, 0xF9
    je   .ok
    cmp  al, 0x91
    je   .ok
    cmp  al, 0x40
    je   .ok
    cmp  al, 0x42
    je   .ok
    cmp  al, 0x10
    jb   .ab
    cmp  al, 0x1F
    jbe  .ok
    cmp  al, 0xE0
    jb   .ab
    cmp  al, 0xE3
    jbe  .ok
.ab:jmp  ad_abort
.ok:call ad_irq
    mov  byte [rel ad_stat], 0x50
    mov  byte [rel ad_mode], 0
    ret
.pwr:
    mov  byte [rel ad_cnt], 0xFF
    jmp  .ok
.fl:mov  byte [rel td_flushgo], 1
    push rcx
    push rdx
    mov  cl, BB_ATA
    mov  ch, [rel ad_cmdb]
    mov  eax, [rel td_nwait]
    xor  edx, edx
    call bb_ev
    pop  rdx
    pop  rcx
    jmp  .ok
.max:
    mov  eax, TD_SECTORS - 1
    mov  [rel ad_lba0], al
    mov  [rel ad_lba1], ah
    shr  eax, 16
    mov  [rel ad_lba2], al
    and  byte [rel ad_dev], 0xF0
    jmp  .ok
.maxe:
    mov  eax, TD_SECTORS - 1
    mov  [rel ad_lba0], al
    mov  [rel ad_lba1], ah
    shr  eax, 16
    mov  [rel ad_lba2], al
    mov  byte [rel ad_hlba0], 0
    mov  byte [rel ad_hlba1], 0
    mov  byte [rel ad_hlba2], 0
    jmp  .ok
.ident:
    call ad_identify
    mov  byte [rel ad_mode], 3
    jmp  .drq
.rde:
    mov  byte [rel ad_ext], 1
.rd:call ad_range
    jc   .idnf
    mov  al, [rel ad_cmdb]
    call bb_ata
    mov  eax, [rel ad_lba]
    lea  rdi, [rel ad_buf]
    call td_read
    mov  byte [rel ad_mode], 1
    jmp  .drq
.wre:
    mov  byte [rel ad_ext], 1
.wr:call ad_range
    jc   .idnf
    mov  al, [rel ad_cmdb]
    call bb_ata
    mov  byte [rel ad_mode], 2
.drq:
    call ad_irq
    mov  dword [rel ad_pos], 0
    mov  byte [rel ad_stat], 0x58
    ret
.idnf:
    call ad_irq
    mov  byte [rel ad_err], 0x10
    mov  byte [rel ad_stat], 0x51
    mov  byte [rel ad_mode], 0
    ret

ad_identify:                             ; IDENTIFY DEVICE → ad_buf
    lea  rdi, [rel ad_buf]
    mov  ecx, 64
    xor  eax, eax
    rep  stosq
    lea  rdi, [rel ad_buf]
    mov  word [rdi + 0*2], 0x0040        ; fixed disk
    mov  word [rdi + 1*2], 1024          ; cylinders (for CHS asks)
    mov  word [rdi + 3*2], 16
    mov  word [rdi + 6*2], 63
    mov  word [rdi + 47*2], 0x8010       ; up to 16 sectors per block
    mov  word [rdi + 49*2], 0x0200       ; LBA
    mov  word [rdi + 53*2], 0x0006
    mov  word [rdi + 54*2], 1024
    mov  word [rdi + 55*2], 16
    mov  word [rdi + 56*2], 63
    mov  word [rdi + 59*2], 0x0110
    mov  dword [rdi + 60*2], TD_SECTORS  ; LBA28 sectors
    mov  word [rdi + 80*2], 0x007E       ; ATA-1..6
    mov  word [rdi + 82*2], 0x4000
    mov  word [rdi + 83*2], 0x4400       ; LBA48
    mov  word [rdi + 84*2], 0x4000
    mov  word [rdi + 85*2], 0x0000
    mov  word [rdi + 86*2], 0x0400
    mov  word [rdi + 87*2], 0x4000
    mov  dword [rdi + 100*2], TD_SECTORS ; LBA48 sectors
    lea  rsi, [rel ad_serial]            ; strings: two bytes swapped per word
    lea  rdi, [rel ad_buf + 10*2]
    mov  ecx, 10
    call .sw
    lea  rsi, [rel ad_fw]
    lea  rdi, [rel ad_buf + 23*2]
    mov  ecx, 4
    call .sw
    lea  rsi, [rel ad_modelstr]
    lea  rdi, [rel ad_buf + 27*2]
    mov  ecx, 20
.sw:lodsw
    xchg al, ah
    stosw
    loop .sw
    ret

ad_take:                                 ; → al = next byte of the data phase
    xor  eax, eax
    mov  cl, [rel ad_mode]
    cmp  cl, 1
    je   .t
    cmp  cl, 3
    jne  .x
.t: mov  ecx, [rel ad_pos]
    lea  rsi, [rel ad_buf]
    mov  al, [rsi + rcx]
    inc  ecx
    mov  [rel ad_pos], ecx
    cmp  ecx, 512
    jb   .x
    push rax
    cmp  byte [rel ad_mode], 3
    je   .end
    inc  dword [rel ad_lba]
    dec  dword [rel ad_left]
    jz   .end
    mov  eax, [rel ad_lba]
    lea  rdi, [rel ad_buf]
    call td_read
    call ad_irq                          ; (the next sector is ready)
    mov  dword [rel ad_pos], 0
    pop  rax
    ret
.end:
    mov  byte [rel ad_mode], 0
    mov  byte [rel ad_stat], 0x50
    pop  rax
.x: ret

ad_put:                                  ; al = next byte written
    cmp  byte [rel ad_mode], 2
    jne  .x
    mov  ecx, [rel ad_pos]
    lea  rsi, [rel ad_buf]
    mov  [rsi + rcx], al
    inc  ecx
    mov  [rel ad_pos], ecx
    cmp  ecx, 512
    jb   .x
    push rdx
    mov  eax, [rel ad_lba]
    mov  dl, 1
    call td_write
    pop  rdx
    inc  dword [rel ad_lba]
    mov  dword [rel ad_pos], 0
    call ad_irq                          ; each sector taken
    dec  dword [rel ad_left]
    jnz  .x
    mov  byte [rel ad_mode], 0
    mov  byte [rel ad_stat], 0x50
.x: ret

; ── ATA trace: what TempleOS says to its C: (the last 256 register writes and
; status changes), `moire templeos disk trace` [clear]
AD_TRN equ 256
; ad_tr: ch = 'W'/'R', dx = port, al = value
ad_tr:
    push rbx
    push rdi
    mov  ebx, [rel ad_trn]
    and  ebx, AD_TRN - 1
    lea  rdi, [rel ad_trbuf]
    lea  rdi, [rdi + rbx*4]
    mov  [rdi], ch
    mov  [rdi + 1], al
    mov  [rdi + 2], dx
    inc  dword [rel ad_trn]
    pop  rdi
    pop  rbx
    ret

ad_trshow:
    push rbx
    push r12
    cmp  dword [rsi + 6], 'clea'           ; "trace clear" (was +5: never matched)
    jne  .s
    mov  dword [rel ad_trn], 0
    mov  byte [rel ad_trlast], 0
    lea  rsi, [rel ad_m_trc]
    call sub_puts
    jmp  .x
.s: lea  rsi, [rel ad_m_tr]
    call sub_puts
    mov  eax, [rel ad_trn]
    call sub_putdec
    lea  rsi, [rel ad_m_tr2]
    call sub_puts
    mov  ebx, [rel ad_trn]               ; oldest kept
    xor  r12d, r12d
    cmp  ebx, AD_TRN
    jbe  .z
    lea  r12d, [rbx - AD_TRN]
.z: cmp  r12d, ebx
    jae  .x
    mov  eax, r12d
    and  eax, AD_TRN - 1
    lea  rdx, [rel ad_trbuf]
    lea  rdx, [rdx + rax*4]
    lea  rdi, [rel ad_trline]
    mov  al, [rdx]
    stosb
    mov  al, ' '
    stosb
    movzx eax, word [rdx + 2]
    mov  ecx, 3
    call .hx
    mov  al, '='
    stosb
    movzx eax, byte [rdx + 1]
    mov  ecx, 2
    call .hx
    mov  al, ' '
    stosb
    mov  byte [rdi], 0
    lea  rsi, [rel ad_trline]
    call sub_puts
    inc  r12d
    mov  eax, r12d
    and  eax, 3
    jnz  .z
    lea  rsi, [rel ad_m_nl]
    call sub_puts
    jmp  .z
.x: lea  rsi, [rel ad_m_nl]
    call sub_puts
    pop  r12
    pop  rbx
    ret
.hx:                                     ; eax, ecx digits → rdi
    push rbx
    lea  ebx, [rcx*4 - 4]
.hl:push rax
    mov  cl, bl
    shr  eax, cl
    and  eax, 15
    lea  rsi, [rel ad_hexd]
    mov  al, [rsi + rax]
    stosb
    pop  rax
    sub  ebx, 4
    jns  .hl
    pop  rbx
    ret

; ── black box: what the face and its C: did last, kept through a reset ──────
; The ATA trace above lives in this OS's RAM and goes when the machine is
; reset, and a freeze inside one `moire templeos` line takes it with it. The
; black box keeps the last BB_N events twice:
;   RAM   BB_RAM (free RAM, not cleared at boot): every event as it happens;
;         if the reset leaves RAM as it was, the next boot finds it whole
;   stick 9 sectors at BB_LBA (bequeathed space between the Temple save and
;         the block store), two slots used in turn by boot number, written
;         whenever no face session is open: each line's start, each piece of
;         C: write-out (start, every 8 statements, end), each line's end
;   moire templeos disk last   the previous boot's box (RAM if it was kept,
;                              else the stick's last copy)
;   moire templeos disk box    this boot's box so far
; Event (16 bytes): what, x, n (commands folded into the line), a, b, t
; (TSC >> 20, ~0.3 ms on the H81). ATA reads/writes that continue the last
; one fold into it, so a long copy is one line.
BB_RAM      equ 0x36F00000               ; header 64 B + ring BB_N × 16 B
BB_PREV     equ 0x36F02000               ; the previous boot's RAM box, copied at init
BB_N        equ 256
BB_SEC      equ 9                        ; 64 + 4096 bytes in sectors
BB_LBA      equ 121760                   ; slots 121760 and 121776 (16 sectors each)
BB_SEQ      equ 8                        ; header: u32 boot number
BB_CNT      equ 12                       ;   u32 events ever
BB_RD       equ 16                       ;   u32 store sectors read
BB_WR       equ 20                       ;   u32 store sectors written
BB_LLBA     equ 24                       ;   u32 last store LBA
BB_LAST     equ 32                       ;   u32 last event
BB_ROUND    equ 36                       ;   u32 face round of the line
BB_T0       equ 40                       ;   u32 t at this boot's first line
BB_BOOT     equ 1                        ; what: a = boot number
BB_LINE     equ 2                        ;   a = first 4 characters of the line
BB_RND      equ 3                        ;   a = round, b = C: sectors waiting
BB_FLUSH0   equ 4                        ;   a = rows in this piece, b = waiting
BB_STMT     equ 5                        ;   a = rows done, b = store sectors written
BB_FLUSH1   equ 6                        ;   a = rows still waiting, b = sectors written
BB_ATA      equ 7                        ;   x = command, a = LBA, b = sectors
BB_END      equ 8                        ;   a = rounds run, b = exits (low 32)

; bb_init: once per boot, before the first face line (no face session open)
bb_init:
    cmp  byte [rel bb_on], 0
    jne  .r
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  byte [rel bb_ramok], 0
    mov  rax, [rel bb_magic]
    cmp  [BB_RAM], rax                   ; the last boot's box, if RAM kept it
    jne  .sk
    mov  esi, BB_RAM
    mov  edi, BB_PREV
    mov  ecx, BB_SEC * 64
    rep  movsq
    mov  byte [rel bb_ramok], 1
.sk:xor  ebx, ebx                        ; the stick's newest boot number
    xor  edx, edx
.sl:lea  eax, [rdx*8]
    lea  eax, [BB_LBA + rax*2]
    mov  ecx, 1
    lea  rdi, [rel bb_hbuf]
    push rdx
    call disk_read
    pop  rdx
    test eax, eax
    jnz  .sn
    mov  rax, [rel bb_magic]
    cmp  [rel bb_hbuf], rax
    jne  .sn
    mov  eax, [rel bb_hbuf + BB_SEQ]
    cmp  eax, ebx
    jbe  .sn
    mov  ebx, eax
.sn:inc  edx
    cmp  edx, 2
    jb   .sl
    mov  [rel bb_lastseq], ebx
    cmp  byte [rel bb_ramok], 0          ; RAM's copy counts only if it is
    je   .fr                             ;   at least as new as the stick's
    cmp  [BB_PREV + BB_SEQ], ebx
    jae  .fr
    mov  byte [rel bb_ramok], 0
.fr:mov  edi, BB_RAM                     ; this boot's box
    mov  ecx, BB_SEC * 64
    xor  eax, eax
    rep  stosq
    mov  rax, [rel bb_magic]
    mov  [BB_RAM], rax
    lea  eax, [rbx + 1]
    cmp  byte [rel bb_ramok], 0
    je   .sq
    mov  eax, [BB_PREV + BB_SEQ]
    inc  eax
.sq:mov  [BB_RAM + BB_SEQ], eax
    call hw_rdtsc
    shrd eax, edx, 20
    mov  [BB_RAM + BB_T0], eax
    mov  byte [rel bb_on], 1
    mov  eax, [BB_RAM + BB_SEQ]
    xor  edx, edx
    mov  cx, BB_BOOT
    call bb_ev
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
.r: ret

; bb_ev: cl = what, ch = x, eax = a, edx = b (all registers kept)
bb_ev:
    cmp  byte [rel bb_on], 0
    je   .r
    push rax
    push rbx
    push rdx
    push rdi
    mov  ebx, [BB_RAM + BB_CNT]
    and  ebx, BB_N - 1
    shl  ebx, 4
    lea  rdi, [BB_RAM + 64 + rbx]
    mov  [rdi], cx
    mov  word [rdi + 2], 1
    mov  [rdi + 4], eax
    mov  [rdi + 8], edx
    movzx eax, cl
    mov  [BB_RAM + BB_LAST], eax
    call hw_rdtsc
    shrd eax, edx, 20
    mov  [rdi + 12], eax
    inc  dword [BB_RAM + BB_CNT]
    pop  rdi
    pop  rdx
    pop  rbx
    pop  rax
.r: ret

; bb_ata: al = ATA command, ad_lba / ad_left = its range
bb_ata:
    cmp  byte [rel bb_on], 0
    je   .r
    push rax
    push rcx
    push rdx
    push rdi
    mov  ch, al
    mov  edi, [BB_RAM + BB_CNT]
    test edi, edi
    jz   .nw
    dec  edi
    and  edi, BB_N - 1
    shl  edi, 4
    add  edi, BB_RAM + 64
    cmp  byte [rdi], BB_ATA
    jne  .nw
    cmp  [rdi + 1], ch
    jne  .nw
    mov  eax, [rdi + 4]
    add  eax, [rdi + 8]
    cmp  eax, [rel ad_lba]
    jne  .nw
    mov  eax, [rel ad_left]              ; it continues the last one: fold
    add  [rdi + 8], eax
    inc  word [rdi + 2]
    jmp  .x
.nw:mov  eax, [rel ad_lba]
    mov  edx, [rel ad_left]
    mov  cl, BB_ATA
    call bb_ev
.x: pop  rdi
    pop  rdx
    pop  rcx
    pop  rax
.r: ret

; bb_out: the box to the stick (only with no face session open)
bb_out:
    cmp  byte [rel bb_on], 0
    je   .r
    cmp  byte [rel vx_on], 0
    jne  .r
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov  eax, [BB_RAM + BB_SEQ]
    and  eax, 1
    shl  eax, 4
    add  eax, BB_LBA
    mov  ecx, BB_SEC
    mov  esi, BB_RAM
    call disk_write
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
.r: ret

; bb_cmd: rsi → "last" or "box"
bb_cmd:
    push rbx
    push r12
    push r13
    call bb_init
    cmp  dword [rsi], 'box' | (0 << 24)
    je   .now
    cmp  word [rsi], 'bo'
    je   .now
    cmp  byte [rel bb_ramok], 0
    je   .stk
    lea  rsi, [rel bb_m_ram]
    call sub_puts
    mov  ebx, BB_PREV
    jmp  .show
.stk:
    mov  eax, [rel bb_lastseq]
    test eax, eax
    jz   .none
    and  eax, 1
    shl  eax, 4
    add  eax, BB_LBA
    mov  ecx, BB_SEC
    mov  edi, BB_PREV + 0x2000           ; the stick's copy beside it
    call disk_read
    test eax, eax
    jnz  .none
    mov  rax, [rel bb_magic]
    cmp  [BB_PREV + 0x2000], rax
    jne  .none
    lea  rsi, [rel bb_m_stk]
    call sub_puts
    mov  ebx, BB_PREV + 0x2000
    jmp  .show
.now:
    lea  rsi, [rel bb_m_now]
    call sub_puts
    mov  ebx, BB_RAM
.show:
    lea  rsi, [rel bb_m_h1]              ; header
    call sub_puts
    mov  eax, [rbx + BB_SEQ]
    call sub_putdec
    lea  rsi, [rel bb_m_h2]
    call sub_puts
    mov  eax, [rbx + BB_CNT]
    call sub_putdec
    lea  rsi, [rel bb_m_h3]
    call sub_puts
    mov  eax, [rbx + BB_RD]
    call sub_putdec
    lea  rsi, [rel bb_m_h4]
    call sub_puts
    mov  eax, [rbx + BB_WR]
    call sub_putdec
    lea  rsi, [rel bb_m_h5]
    call sub_puts
    mov  eax, [rbx + BB_LLBA]
    call sub_putdec
    lea  rsi, [rel bb_m_h6]
    call sub_puts
    mov  eax, [rbx + BB_ROUND]
    call sub_putdec
    lea  rsi, [rel bb_m_h7]
    call sub_puts
    mov  eax, [rbx + BB_LAST]
    call bb_name
    lea  rsi, [rel ad_m_nl]
    call sub_puts
    mov  r12d, [rbx + BB_CNT]            ; oldest kept .. newest
    xor  r13d, r13d
    cmp  r12d, BB_N
    jbe  .z
    lea  r13d, [r12 - BB_N]
.z: cmp  r13d, r12d
    jae  .x
    mov  eax, r13d
    and  eax, BB_N - 1
    shl  eax, 4
    lea  rdi, [rbx + 64 + rax]
    mov  al, ' '
    call sub_putc
    mov  al, ' '
    call sub_putc
    mov  eax, [rdi + 12]                 ; t since this boot's first line
    sub  eax, [rbx + BB_T0]
    call sub_putdec
    mov  al, ' '
    call sub_putc
    movzx eax, byte [rdi]
    call bb_name
    cmp  byte [rdi], BB_LINE
    jne  .ev
    mov  al, ' '
    call sub_putc
    lea  rsi, [rel bb_tmp]               ; the line's first word
    mov  eax, [rdi + 4]
    mov  [rsi], eax
    mov  byte [rsi + 4], 0
    call sub_puts
    jmp  .nl
.ev:cmp  byte [rdi], BB_ATA
    jne  .ab
    lea  rsi, [rel bb_m_cmd]
    call sub_puts
    movzx eax, byte [rdi + 1]
    call sub_puthex32
    lea  rsi, [rel bb_m_n]
    call sub_puts
    movzx eax, word [rdi + 2]
    call sub_putdec
.ab:lea  rsi, [rel bb_m_a]
    call sub_puts
    mov  eax, [rdi + 4]
    call sub_putdec
    lea  rsi, [rel bb_m_b]
    call sub_puts
    mov  eax, [rdi + 8]
    call sub_putdec
.nl:lea  rsi, [rel ad_m_nl]
    call sub_puts
    inc  r13d
    jmp  .z
.none:
    lea  rsi, [rel bb_m_none]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

bb_name:                                 ; eax = what → its name printed
    push rsi
    cmp  eax, BB_END
    jbe  .k
    xor  eax, eax
.k: lea  rsi, [rel bb_names]
    shl  eax, 3
    add  rsi, rax
    call sub_puts
    pop  rsi
    ret

; ad_io: port access to 0x1F0-0x1F7 / 0x3F6 (ebx = qualification, edx = port)
ad_io:
    test ebx, 8
    jz   .wr
    cmp  edx, 0x3F6                      ; alternate status
    je   .stat
    mov  ecx, edx
    sub  ecx, 0x1F0
    cmp  ecx, 6
    je   .dev
    call ad_present
    jnz  .none
    cmp  ecx, 0
    je   .data
    cmp  ecx, 7
    je   .stat
    lea  rsi, [rel ad_regs]              ; err / cnt / lba0..2 (HOB: the earlier)
    test byte [rel ad_ctl], 0x80
    jz   .r
    cmp  ecx, 2
    jb   .r
    add  rsi, 8
.r: movzx eax, byte [rsi + rcx]
    jmp  .ret
.dev:
    movzx eax, byte [rel ad_dev]
    or   al, 0xA0
    jmp  .ret
.stat:
    mov  ecx, 0
    call ad_present
    jnz  .none
    movzx eax, byte [rel ad_stat]
    cmp  al, [rel ad_trlast]             ; status as Temple sees it, when it changes
    je   .ret
    mov  [rel ad_trlast], al
    push rcx
    push rdx
    mov  edx, 0x1F7
    mov  ecx, 'R' << 8
    call ad_tr
    pop  rdx
    pop  rcx
    jmp  .ret
.none:
    mov  eax, 0xFFFFFFFF                 ; no C: at all: a floating bus
    cmp  byte [rel td_loaded], 0
    je   .ret
    xor  eax, eax                        ; C: is the master and the slave is not there:
    cmp  edx, 0x1F7                      ;   the master answers for it with 0 (ATA),
    je   .nst                            ;   so a BSY poll with the slave selected ends
    cmp  edx, 0x3F6                      ;   (TempleOS polls BSY right after probing
    jne  .ret                            ;   the slave: 0xFF here kept C: from mounting)
.nst:
    cmp  al, [rel ad_trlast]
    je   .ret
    mov  [rel ad_trlast], al
    push rcx
    mov  ecx, 'R' << 8
    call ad_tr
    pop  rcx
    xor  eax, eax
    jmp  .ret
.data:
    mov  ecx, ebx
    and  ecx, 7
    inc  ecx
    xor  edx, edx
    push rbx
    mov  ebx, ecx
    xor  r8d, r8d
.db:call ad_take
    movzx eax, al
    mov  ecx, r8d
    shl  eax, cl
    or   edx, eax
    add  r8d, 8
    dec  ebx
    jnz  .db
    pop  rbx
    mov  eax, edx
.ret:
    call tfn_in
    mov  eax, 1
    ret
.wr:
    TFN_OUTVAL
    cmp  edx, 0x1F0                      ; data bytes: counted per sector, not traced
    je   .wt
    push rcx
    mov  ecx, edx
    mov  ch, 'W'
    call ad_tr
    pop  rcx
.wt:
    cmp  edx, 0x3F6
    jne  .w1
    mov  [rel ad_ctl], al
    test al, 4                           ; software reset
    jz   .ok
    call ad_sig
    jmp  .ok
.w1:mov  ecx, edx
    sub  ecx, 0x1F0
    cmp  ecx, 0
    je   .wdata
    cmp  ecx, 7
    je   .cmd
    cmp  ecx, 6
    je   .wdev
    lea  rsi, [rel ad_regs]              ; feat / cnt / lba0..2: the earlier
    mov  dl, [rsi + rcx]                 ;   value goes to the HOB copy
    mov  [rsi + rcx + 8], dl
    mov  [rsi + rcx], al
    and  byte [rel ad_ctl], 0x7F
    jmp  .ok
.wdev:
    mov  [rel ad_dev], al
    jmp  .ok
.cmd:
    call ad_present
    jnz  .ok
    call ad_command
    jmp  .ok
.wdata:
    call ad_present
    jnz  .ok
    mov  ecx, ebx
    and  ecx, 7
    inc  ecx
    mov  edx, eax
.wb:push rcx
    push rdx
    mov  al, dl
    call ad_put
    pop  rdx
    pop  rcx
    shr  edx, 8
    dec  ecx
    jnz  .wb
.ok:mov  eax, 1
    ret

; ad_str: rep insw / outsw on 0x1F0: the face's buffer through at_gst / at_gld,
; so a linear address when the stepper runs it with paging on (Linux), the
; face's own address otherwise (TempleOS maps 1:1)
ad_str:
    call ad_present
    jnz  .skip
    mov  ecx, ebx
    and  ecx, 7
    inc  ecx
    mov  r9d, ecx
    mov  r10d, 1
    test ebx, 0x20
    jz   .one
    mov  r10, [rel vx_g + 8]
.one:
    test ebx, 8
    jz   .outs
    mov  r11, [rel vx_g + 56]            ; RDI
.il:test r10, r10
    jz   .ifin
    mov  ecx, r9d
.ib:push rcx
    call ad_take
    call at_gst
    pop  rcx
    jc   .ifin
    inc  r11
    loop .ib
    dec  r10
    jmp  .il
.ifin:
    mov  [rel vx_g + 56], r11
    jmp  .cnt
.outs:
    mov  r11, [rel vx_g + 48]            ; RSI
.ol:test r10, r10
    jz   .ofin
    mov  ecx, r9d
.ob:push rcx
    call at_gld
    jc   .of2
    call ad_put
    pop  rcx
    inc  r11
    loop .ob
    dec  r10
    jmp  .ol
.of2:pop rcx
.ofin:
    mov  [rel vx_g + 48], r11
.cnt:
    test ebx, 0x20
    jz   .skip
    mov  [rel vx_g + 8], r10
.skip:
    mov  eax, 1
    ret

section .rodata
ad_m_tr:   db "[temple C:] what TempleOS said to its disk (W port=value written, R 1F7=status it read when it changed); events: ",0
ad_m_tr2:  db 10,0
ad_m_trc:  db "[temple C:] trace cleared",0
ad_m_nl:   db 10,0
ad_hexd:   db "0123456789ABCDEF"
section .bss
alignb 4
ad_trn:    resd 1
ad_trline: resb 32
ad_trlast: resb 1
ad_cmdb:   resb 1
section .rodata
align 8
bb_magic:  db "ZRBLKBOX"
bb_names:  db "?",0,0,0,0,0,0,0, "boot",0,0,0,0, "line",0,0,0,0, "round",0,0,0
           db "flush",0,0,0, "stmt",0,0,0,0, "flushed",0, "ata",0,0,0,0,0, "end",0,0,0,0,0
bb_m_ram:  db "[black box] the previous boot, from RAM (the reset kept it)",10,0
bb_m_stk:  db "[black box] the previous boot, from the stick (its last copy there)",10,0
bb_m_now:  db "[black box] this boot so far",10,0
bb_m_none: db "[black box] nothing kept from the previous boot",10,0
bb_m_h1:   db "  boot #",0
bb_m_h2:   db ", events ",0
bb_m_h3:   db ", store sectors read ",0
bb_m_h4:   db " written ",0
bb_m_h5:   db ", last store LBA ",0
bb_m_h6:   db ", face round ",0
bb_m_h7:   db ", last event ",0
bb_m_cmd:  db " cmd ",0
bb_m_n:    db " folded ",0
bb_m_a:    db " a=",0
bb_m_b:    db " b=",0
section .bss
alignb 4
bb_lastseq: resd 1
bb_tmp:     resb 8
bb_on:      resb 1
bb_ramok:   resb 1
alignb 8
HIRES bb_hbuf, 512                     ; (high bss)
section .text
section .rodata
td_l_probe:  db "sql stat",0
td_l_open:   db "sql open josef-sandbox",0
td_l_create: db "sql CREATE TABLE IF NOT EXISTS temple_",0
td_l_create2:db " (lba INTEGER PRIMARY KEY, d TEXT)",0
td_l_select: db "sql SELECT * FROM temple_",0
td_l_begin:  db "sql BEGIN",0
td_l_commit: db "sql COMMIT",0
td_l_ins:    db "sql INSERT OR REPLACE INTO temple_",0
td_l_ins2:   db " VALUES ",0
td_l_reset:  db "sql DELETE FROM temple_",0
td_l_none:   db 0
td_m_addr:   db "[C:] this private face's address in the world: zchg://lattice/temple/",0
td_m_addr2:  db "  (HDGL-SQL table temple_",0
td_m_addr3:  db ")",10,0
td_m_room:   db "[C:] face address changed; it takes effect for the next fresh face (moire templeos new)",10,0
td_m_opened: db "[C:] the store was not open: opened it with the bench secret (josef-sandbox)",10,0
td_m_load:   db "[C:] TempleOS's own hard disk (first IDE channel), sectors from HDGL-SQL: ",0
td_m_load2:  db " sectors read back",10,0
td_m_reset:  db "[C:] emptied (DELETE; the old rows stay in the store's history)",10,0
td_m_chk:    db "[C:] check: a sector written to the table, RAM forgotten, read back from HDGL-SQL: same bytes",10,0
td_m_chkx:   db "[C:] check FAILED: the sector did not come back from the table",10,0
td_m_full:   db "[C:] the block store is full: what is left of C: stays in RAM, not written out",10,0
td_m_rl:     db "[C:] from the block store by its root: ",0
td_m_rl2:    db " blocks of 4 KB (each folded again on the way in), ",0
td_m_rl3:    db " refused",10,0
td_m_rlx:    db "[C:] its root row is there but the block store does not have the root's blocks: C: read from the rows only",10,0
td_m_st:     db "[C:] 512 MB: ",0
td_m_st2:    db " sectors held, ",0
td_m_st3:    db " waiting for the table, ",0
td_m_st4:    db " written to it this boot",10,0
ad_serial:   db "HDGL-C-0001         "
ad_fw:       db "1.0     "
ad_modelstr: db "HDGL Substrate C: (HDGL-SQL)            "

section .bss
alignb 8
td_used:     resd 1
td_nwait:    resd 1
td_saved:    resd 1
td_rows:     resd 1
td_pst:      resd 1
td_plba:     resd 1
td_pn:       resd 1
td_loaded:   resb 1
td_flushgo:  resb 1
alignb 4
td_nst:      resd 1
alignb 4
td_age:      resd 1
td_pdig:     resb 1
alignb 8
HIRES td_pbuf, 512                     ; (high bss)
td_root:     resb 32
td_zname:    resb 16
td_zpage:    resb 16
td_rbad:     resd 1
td_rblk:     resd 1
td_hasroot:  resb 1
td_name:     resb 32
HIRES td_lbuf, 160                     ; (high bss: low memory is full)
ad_state:
ad_regs:                                 ; port - 0x1F0: 1 err/feat, 2 cnt, 3..5 lba
ad_x0:       resb 1
ad_err:      resb 1
ad_cnt:      resb 1
ad_lba0:     resb 1
ad_lba1:     resb 1
ad_lba2:     resb 1
ad_dev:      resb 1
ad_stat:     resb 1
ad_hregs:                                ; the HOB copies, same order (+8)
ad_hx0:      resb 1
ad_hfeat:    resb 1
ad_hcnt:     resb 1
ad_hlba0:    resb 1
ad_hlba1:    resb 1
ad_hlba2:    resb 1
ad_hdev:     resb 1
ad_hstat:    resb 1
ad_ctl:      resb 1
ad_mode:     resb 1                      ; 0 idle, 1 reading, 2 writing, 3 identify
ad_ext:      resb 1
alignb 4
ad_lba:      resd 1
ad_left:     resd 1
ad_pos:      resd 1
HIRES ad_buf, 512                     ; (high bss)
HIRES ad_trbuf, AD_TRN * 4             ; (high bss: low memory is full)
ad_state_end:

section .text
