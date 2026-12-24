; ════════════════════════════════════════════════════════════════════════════
; face_field.asm: a face's memory as a field. First face on it: mutable rfOS,
; a face of immutable rfOS.
;
; Josef: "Build the face's memory starting with mutable rfOS as a face of
; unmutable rfOS". Analog-first, after the ancestors (zchg t/857, t/752):
; the state is a lattice of continuous values that advances by feedback, and
; a bit is only read off it (D > √φ → 1). Nothing stores the bits.
;
;   cell        one per bit of the face's memory: a value D (Q11 in 16 bits,
;               0 … 2·√φ·φ). The bit is D > √φ.
;   lattice     the 32 cells of one 4-byte word (8 strands × 4 slots, as the
;               ancestors' 32-bit lattice)
;   feedback    each step, every cell of a touched lattice:
;                 D ← D − κ·(D − √φ/φ)(D − √φ)(D − √φ·φ) + c·(m − D)
;               κ = 1/2, c = 1/16, m = the lattice's mean. √φ/φ and √φ·φ are
;               where a cell rests (stable); √φ is the unstable middle, so a
;               cell holds what it reads out while the coupling to its
;               lattice moves it a little.
;   drive       a write pulls each of the byte's 8 cells toward √φ·φ (1) or
;               √φ/φ (0): four passes of D ← (1−α)·D + α·target, α = 0.8 (the
;               complex LERP of ll_analog.c's harmonic sync, on one axis);
;               then one feedback step of its lattice.
;   immutable   rfOS's own boot image, the boot disk's first 1 MB, read once
;               into RAM and never written. Mutable rfOS is first driven
;               from it, cell by cell, and from then on is only what its
;               field reads out.
;   moiré       where the mutable face reads out other than the immutable
;               one: the bits and bytes that differ.
;
; Plainly: the cells are 16-bit numbers in RAM and the feedback is integer
; arithmetic, the digital means. What the face is given is only the readout.
;
;   moire rfos field                 open it (driven from the immutable image)
;   moire rfos field new             reboot the face: driven again from it
;   moire rfos field peek <hex> [n]  n bytes the face reads (default 16)
;   moire rfos field cells <hex>     the 8 cells of that byte, their values
;   moire rfos field poke <hex> <hex bytes…>   drive the face's memory
;   moire rfos field step [n]        n feedback steps of every lattice
;   moire rfos field moire           where mutable rfOS differs from immutable
;   moire rfos field save            the cells kept: through a reboot or power-off
;
;   moire templeos field [...]       the same for TempleOS: its released ISO (the
;                                    immutable T:, 33,888 sectors from LBA 81920)
;                                    driven into 138,805,248 cells; the face is what
;                                    they read out, the moire where it differs from
;                                    the ISO; kept in table temple_templeos_field.
;                                    No VT-x: nothing of TempleOS is run.
;
; Surviving a reboot uses gate8n's machinery as C: does: the 16 MB of cells
; are 4,096 blocks of 4 KB, each kept once in the block store under its Ω
; name (strands/blocks.asm); their names fold to one 16-byte root, the one
; row of HDGL-SQL table temple_rfos_field (lba 0, d = 32 hex). What is kept is
; the cells' values, not the bits read off them, so the field comes back as it
; was, drift and all. Opening the field reads that root first; with no root,
; or a block that does not fold to its name, it is driven from immutable rfOS.
; ════════════════════════════════════════════════════════════════════════════

FF_CELLS    equ 0x35000000               ; 8,388,608 cells × 2 B = 16 MB
FF_IMM      equ 0x36A00000               ; immutable rfOS, 1 MB
FF_BYTES    equ 0x100000                 ; the face's memory: 1 MB
FF_SQ       equ 2605                     ; √φ      (Q11)
FF_HI       equ 4215                     ; √φ·φ    (Q11)
FF_LO       equ 1610                     ; √φ/φ    (Q11)
FF_MAX      equ 8430                     ; 2·√φ·φ
FF_A        equ 1638                     ; α 0.8   (Q11)
FF_A1       equ 410                      ; 1 − α
FF_NAMES    equ 0x36B00000               ; block → its 16-byte name (64 KB)
FF_ROOTPG   equ 0x36B10000               ; page of names → its name (one block)
FF_NBLK     equ 4096                     ; the cells: 16 MB in 4 KB blocks
FF_NPG      equ FF_NBLK / 256            ; 16 pages of names
FF_LVLB     equ 0x36B20000               ; names of names (the other level)
; TempleOS's field (moire templeos field)
FT_CELLS    equ 0x40000000               ; 138,805,248 cells × 2 B = 277.6 MB
FT_IMM      equ 0x51000000               ; the ISO, 17,350,656 bytes
FT_NAMES    equ 0x52100000               ; 67,776 block names (1.06 MB)
FT_LVLA     equ 0x52300000               ; names of names, two levels
FT_LVLB     equ 0x52310000
FT_LBA      equ 81920
FT_SEC      equ 33888
FT_END      equ 0x52400000
FT_PD       equ 0x36B30000               ; page directory for the second GB

section .text

; ff_word: rsi → eax = first word after spaces (4 bytes, 0 if none), rsi at it
ff_word:
.s: cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .s
.w: mov  eax, [rsi]
    cmp  byte [rsi], 0
    jne  .x
    xor  eax, eax
.x: ret

; ff_skip: rsi past the current word and the spaces after it
ff_skip:
.a: mov  al, [rsi]
    test al, al
    jz   .x
    cmp  al, ' '
    je   .b
    inc  rsi
    jmp  .a
.b: inc  rsi
    cmp  byte [rsi], ' '
    je   .b
.x: ret

; ff_hex: rsi → rax = hex number, ecx = digits read; rsi past it and spaces
ff_hex:
    xor  eax, eax
    xor  ecx, ecx
.s: cmp  byte [rsi], ' '
    jne  .d
    inc  rsi
    jmp  .s
.d: movzx edx, byte [rsi]
    sub  edx, '0'
    cmp  edx, 9
    jbe  .a
    or   edx, 0x20
    sub  edx, 'a' - '0' - 10
    cmp  edx, 10
    jb   .e
    cmp  edx, 15
    ja   .e
.a: shl  rax, 4
    or   rax, rdx
    inc  ecx
    inc  rsi
    jmp  .d
.e: cmp  byte [rsi], ' '
    jne  .x
    inc  rsi
    jmp  .e
.x: ret

; ff_sel: eax = 0 rfOS's field, 1 TempleOS's → the face every routine works on
ff_sel:
    push rsi
    push rdi
    push rcx
    lea  rsi, [rel ff_faces]
    imul eax, eax, FF_REC
    add  rsi, rax
    lea  rdi, [rel ff_f]
    mov  ecx, FF_REC / 8
    rep  movsq
    pop  rcx
    pop  rdi
    pop  rsi
    ret

; ff_wrap: eax = address → eax inside the face's bytes (once round)
ff_wrap:
    cmp  eax, [rel ff_len]
    jb   .x
    sub  eax, [rel ff_len]
    jmp  ff_wrap
.x: ret

; ff_p: rsi = message → the face's tag, then it
ff_p:
    push rsi
    mov  rsi, [rel ff_tag]
    call sub_puts
    pop  rsi
    jmp  sub_puts

; ft_map: the second GB (TempleOS's field) mapped, if the firmware says it is
; RAM (its E820 map at 0x500). eax = 1 ok
ft_map:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  rbx, cr3
    and  rbx, ~0xFFF
    mov  rbx, [rbx]                      ; PML4[0] → PDPT
    and  rbx, ~0xFFF
    mov  rax, 0x000FFFFFFFFFF000
    and  rbx, rax
    test byte [rbx + 8], 1               ; PDPT[1]: the second GB
    jnz  .ok
    mov  esi, 0x500                      ; RAM there? (type 1 covers it)
    mov  ecx, 32
.e: cmp  dword [rsi + 16], 1
    jne  .n
    mov  rax, [rsi]
    cmp  rax, FT_CELLS
    ja   .n
    add  rax, [rsi + 8]
    cmp  rax, FT_END
    jae  .ram
.n: add  esi, 24
    loop .e
    xor  eax, eax
    jmp  .x
.ram:
    mov  edi, FT_PD
    mov  eax, 0x40000000 | 0x83          ; 2 MB pages, written back as RAM is
    xor  ecx, ecx
.p: mov  [rdi + rcx*8], rax
    add  rax, 0x200000
    inc  ecx
    cmp  ecx, 512
    jb   .p
    mov  qword [rbx + 8], FT_PD | 3
    mov  rax, cr3
    mov  cr3, rax
.ok:mov  eax, 1
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ff_open: the immutable image in RAM, the face driven from it. eax = 1 ok
ff_open:
    mov  rax, [rel ff_onp]
    cmp  byte [rax], 0
    jne  .y
    cmp  qword [rel ff_cells], FT_CELLS
    jne  .m
    call ft_map
    test eax, eax
    jnz  .m
    lea  rsi, [rel ft_m_noram]
    call ff_p
    xor  eax, eax
    ret
.m: push rbx
    xor  ebx, ebx
.r: mov  eax, [rel ff_lba]               ; the immutable image, from the boot disk
    add  eax, ebx
    mov  ecx, [rel ff_sec]
    sub  ecx, ebx
    cmp  ecx, 512
    jbe  .c
    mov  ecx, 512
.c: mov  rdi, rbx
    shl  rdi, 9
    add  rdi, [rel ff_imm]
    call disk_read
    test eax, eax
    jnz  .f
    add  ebx, 512
    OVTICK
    cmp  ebx, [rel ff_sec]
    jb   .r
    pop  rbx
    call ff_load
    test eax, eax
    jnz  .k
    call ff_new
.k: mov  rax, [rel ff_onp]
    mov  byte [rax], 1
.y: mov  eax, 1
    ret
.f: pop  rbx
    lea  rsi, [rel ff_m_nodisk]
    call ff_p
    xor  eax, eax
    ret

; ff_new: every cell driven from the immutable image: a 1 bit rests at √φ·φ,
; a 0 bit at √φ/φ
ff_new:
    push rbx
    mov  rsi, [rel ff_imm]
    mov  rdi, [rel ff_cells]
    mov  ebx, [rel ff_len]
.b: lodsb
    mov  ecx, 8
.c: mov  dx, FF_LO
    shr  al, 1
    jnc  .p
    mov  dx, FF_HI
.p: mov  [rdi], dx
    add  rdi, 2
    loop .c
    dec  ebx
    test ebx, 0xFFFF
    jnz  .n
    OVTICK
.n: test ebx, ebx
    jnz  .b
    mov  dword [rel ff_steps], 0
    pop  rbx
    ret

; ff_rd: eax = address → al = the byte the face reads (its 8 cells, D > √φ)
ff_rd:
    push rcx
    push rsi
    call ff_wrap
    shl  rax, 4
    add  rax, [rel ff_cells]
    lea  rsi, [rax + 14]                 ; bit 7 first
    xor  eax, eax
    mov  ecx, 8
.c: shl  eax, 1
    cmp  word [rsi], FF_SQ
    jle  .z
    or   eax, 1
.z: sub  rsi, 2
    loop .c
    pop  rsi
    pop  rcx
    ret

; ff_lat: eax = address → one feedback step of the lattice (4-byte word) it
; is in
ff_lat:
    push rbx
    push rcx
    push rdx
    push rsi
    push r8
    call ff_wrap
    and  eax, ~3
    shl  rax, 4
    add  rax, [rel ff_cells]
    mov  rsi, rax                        ; 32 cells
    xor  ebx, ebx
    xor  ecx, ecx
.m: movsx eax, word [rsi + rcx*2]
    add  ebx, eax
    inc  ecx
    cmp  ecx, 32
    jb   .m
    sar  ebx, 5                          ; m
    xor  ecx, ecx
.u: movsx r8, word [rsi + rcx*2]         ; D
    mov  rax, r8
    sub  rax, FF_LO
    mov  rdx, r8
    sub  rdx, FF_SQ
    imul rax, rdx
    mov  rdx, r8
    sub  rdx, FF_HI
    imul rax, rdx                        ; Q33
    sar  rax, 23                         ; κ·(…) in Q11, κ = 1/2
    sub  r8, rax
    movsx rax, word [rsi + rcx*2]
    mov  rdx, rbx
    sub  rdx, rax
    sar  rdx, 4                          ; c·(m − D)
    add  r8, rdx
    test r8, r8
    jns  .h
    xor  r8d, r8d
.h: cmp  r8, FF_MAX
    jle  .w
    mov  r8d, FF_MAX
.w: mov  [rsi + rcx*2], r8w
    inc  ecx
    cmp  ecx, 32
    jb   .u
    pop  r8
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ff_wr: eax = address, dl = byte → its 8 cells driven, then its lattice steps
ff_wr:
    push r8
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  edi, eax
    call ff_wrap
    shl  rax, 4
    add  rax, [rel ff_cells]
    mov  rsi, rax
    mov  ecx, 8
.c: mov  ebx, FF_LO
    shr  dl, 1
    jnc  .t
    mov  ebx, FF_HI
.t: push rcx
    mov  ecx, 4
.p: movsx eax, word [rsi]                ; D ← (1−α)·D + α·target
    imul eax, eax, FF_A1
    imul r8d, ebx, FF_A
    add  eax, r8d
    sar  eax, 11
    mov  [rsi], ax
    loop .p
    pop  rcx
    add  rsi, 2
    loop .c
    mov  eax, edi
    call ff_lat
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    pop  r8
    ret

; ff_stepall: ecx = steps of every lattice
ff_stepall:
    push rbx
    push r12
    mov  r12d, ecx
.s: test r12d, r12d
    jz   .x
    xor  ebx, ebx
.l: mov  eax, ebx
    call ff_lat
    add  ebx, 4
    test ebx, 0x3FFF
    jnz  .n
    OVTICK
.n: cmp  ebx, [rel ff_len]
    jb   .l
    mov  rax, [rel ff_stepp]
    inc  dword [rax]
    dec  r12d
    jmp  .s
.x: pop  r12
    pop  rbx
    ret


; ff_store: the HDGL-SQL store open (the bench secret if nobody opened it this
; boot) and the table there. eax = 1 ok
ff_store:
    cmp  byte [rel bs_on], 0
    jne  .o
    lea  rsi, [rel td_l_probe]           ; loads the store module, quietly
    lea  rax, [rel td_null]
    call td_sql
    cmp  byte [rel bs_on], 0
    je   .n
.o: cmp  byte [rel bs_secret], 0
    jne  .t
    lea  rsi, [rel td_l_open]
    lea  rax, [rel td_null]
    call td_sql
.t: mov  rsi, [rel ff_lcreate]
    lea  rax, [rel td_null]
    call td_sql
    call bk_open
    test eax, eax
    jz   .n
    mov  eax, 1
    ret
.n: xor  eax, eax
    ret

; ff_lvl: ecx = level → rdi = where that level's names are (0 the names of
; the blocks of cells, then the two buffers in turn)
ff_lvl:
    mov  rdi, [rel ff_names]
    test ecx, ecx
    jz   .x
    mov  rdi, [rel ff_lvla]
    test ecx, 1
    jnz  .x
    mov  rdi, [rel ff_lvlb]
.x: ret

; ff_save: every 4 KB of cells into the block store once, their names as
; pages of names, those pages' names as pages again, until one name is left:
; the root, the table's row
ff_save:
    push rbx
    push r12
    push r13
    push r14
    call ff_store
    test eax, eax
    jz   .no
    mov  r12, [rel ff_cells]             ; level −1: the cells themselves
    mov  r13d, [rel ff_nblk]             ; blocks at this level
    xor  r14d, r14d                      ; the level their names go to
.lv:mov  ecx, r14d
    call ff_lvl
    push rdi                             ; this level's names
    xor  ebx, ebx
.b: mov  rsi, rbx
    shl  rsi, 12
    add  rsi, r12
    call bk_put
    test eax, eax
    jz   .no1
    mov  rdi, [rsp]
    mov  rax, rbx
    shl  rax, 4
    add  rdi, rax
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    inc  ebx
    test ebx, 63
    jnz  .bn
    OVTICK
.bn:cmp  ebx, r13d
    jb   .b
    pop  r12                             ; the names just made: the next level's blocks
    cmp  r13d, 1
    je   .root                           ; one block, one name: the root
    mov  eax, r13d                       ; pages of these names, the last one's
    shl  eax, 4                          ;   tail zero
    lea  rdi, [r12 + rax]
    mov  ecx, 4096
    and  eax, 4095
    jz   .z0
    sub  ecx, eax
    xor  eax, eax
    rep  stosb
.z0:add  r13d, 255
    shr  r13d, 8
    inc  r14d
    jmp  .lv
.no1:
    pop  rdi
    jmp  .no
.root:
    lea  rdi, [rel ff_root]
    mov  rsi, r12
    movsq
    movsq
    call bk_sync                         ; blocks, names, header on the stick
    test eax, eax                        ;   before the row that points at them
    jz   .no
    lea  rdi, [rel ff_lbuf]
    mov  rsi, [rel ff_lins]
    call td_cpy
    lea  rsi, [rel ff_root]
    mov  ecx, 16
.hx:lodsb
    mov  ah, al
    shr  al, 4
    call td_nib
    mov  al, ah
    call td_nib
    loop .hx
    mov  word [rdi], "')"
    mov  byte [rdi + 2], 0
    lea  rsi, [rel ff_lbuf]
    lea  rax, [rel td_null]
    call td_sql
    lea  rsi, [rel ff_m_saved]
    call ff_p
    mov  eax, [rel ff_nblk]
    call sub_putdec
    lea  rsi, [rel ff_m_saved2]
    call sub_puts
    lea  rsi, [rel ff_root]
    call ff_hx16
    mov  al, 10
    call sub_putc
    jmp  .x
.no:lea  rsi, [rel ff_m_nosave]
    call ff_p
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ff_load: the table's root → each level of names in turn → every block of
; cells, each folded again on the way in. eax = 1 the field came back
ff_load:
    push rbx
    push r12
    push r13
    push r14
    call ff_store
    test eax, eax
    jz   .no
    mov  byte [rel ff_hasroot], 0
    mov  dword [rel ff_pst], 0
    mov  dword [rel ff_pnum], 0
    mov  dword [rel ff_pn], 0
    mov  rsi, [rel ff_lselect]
    lea  rax, [rel ff_parse]
    call td_sql
    cmp  byte [rel ff_hasroot], 0
    je   .no
    lea  rdi, [rel ff_cnt]               ; blocks at each level, to the root
    mov  eax, [rel ff_nblk]
    xor  r14d, r14d
.c: mov  [rdi + r14*4], eax
    cmp  eax, 1
    je   .cd
    add  eax, 255
    shr  eax, 8
    inc  r14d
    jmp  .c
.cd:mov  ecx, r14d                       ; the top level: the root alone
    call ff_lvl
    lea  rsi, [rel ff_root]
    movsq
    movsq
.lv:test r14d, r14d                      ; level k−1's pages from level k's names
    jz   .cells
    mov  ecx, r14d
    call ff_lvl
    mov  r12, rdi                        ; names
    lea  ecx, [r14 - 1]
    call ff_lvl
    mov  r13, rdi                        ; where the pages go
    lea  rax, [rel ff_cnt]
    mov  r8d, [rax + r14*4]              ; pages = names at level k
    xor  ebx, ebx
.p: mov  rsi, rbx
    shl  rsi, 4
    add  rsi, r12
    mov  rdi, rbx
    shl  rdi, 12
    add  rdi, r13
    push r8
    call bk_get
    pop  r8
    test eax, eax
    jz   .bad
    inc  ebx
    cmp  ebx, r8d
    jb   .p
    dec  r14d
    jmp  .lv
.cells:
    mov  r12, [rel ff_names]
    xor  ebx, ebx
.b: mov  rsi, rbx
    shl  rsi, 4
    add  rsi, r12
    mov  rdi, rbx
    shl  rdi, 12
    add  rdi, [rel ff_cells]
    call bk_get
    test eax, eax
    jz   .bad
    inc  ebx
    test ebx, 63
    jnz  .bn
    OVTICK
.bn:cmp  ebx, [rel ff_nblk]
    jb   .b
    lea  rsi, [rel ff_m_loaded]
    call ff_p
    lea  rsi, [rel ff_root]
    call ff_hx16
    mov  al, 10
    call sub_putc
    mov  eax, 1
    jmp  .x
.bad:
    lea  rsi, [rel ff_m_bad]
    call ff_p
.no:xor  eax, eax
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ff_parse: the console of the SELECT: the row "0|<32 hex>" → ff_root
ff_parse:
    push rax
    push rcx
    push rdx
    push rsi
    cmp  al, 13
    je   .x
    cmp  al, 10
    je   .eol
    cmp  dword [rel ff_pst], -1
    je   .x
    cmp  dword [rel ff_pst], 0
    jne  .hex
    cmp  al, '|'
    je   .bar
    sub  al, '0'
    cmp  al, 9
    ja   .bad
    movzx eax, al
    mov  edx, [rel ff_pnum]
    imul edx, edx, 10
    add  edx, eax
    mov  [rel ff_pnum], edx
    jmp  .x
.bar:
    mov  dword [rel ff_pst], 1
    jmp  .x
.hex:
    mov  edx, [rel ff_pn]
    cmp  edx, 32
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
    lea  rsi, [rel ff_pbuf]
    mov  ecx, edx
    shr  ecx, 1
    test edx, 1
    jnz  .lo
    shl  al, 4
    mov  [rsi + rcx], al
    jmp  .nx
.lo:or   [rsi + rcx], al
.nx:inc  dword [rel ff_pn]
    jmp  .x
.eol:
    cmp  dword [rel ff_pst], 1
    jne  .rst
    cmp  dword [rel ff_pn], 32
    jne  .rst
    cmp  dword [rel ff_pnum], 0
    jne  .rst
    mov  rax, [rel ff_pbuf]
    mov  [rel ff_root], rax
    mov  rax, [rel ff_pbuf + 8]
    mov  [rel ff_root + 8], rax
    mov  byte [rel ff_hasroot], 1
.rst:
    mov  dword [rel ff_pst], 0
    mov  dword [rel ff_pnum], 0
    mov  dword [rel ff_pn], 0
    jmp  .x
.bad:
    mov  dword [rel ff_pst], -1
.x: pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; ff_hx16: rsi = 16 bytes → 32 hex digits
ff_hx16:
    push rcx
    mov  ecx, 16
.h: lodsb
    call ff_hx2
    loop .h
    pop  rcx
    ret

; ff_hx2: al → two hex digits
ff_hx2:
    push rax
    shr  al, 4
    call .n
    pop  rax
.n: push rax
    and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .o
    add  al, 'A' - '9' - 1
.o: call sub_putc
    pop  rax
    ret

; ff_q11: eax = a cell value (Q11) → "d.ddd"
ff_q11:
    push rbx
    push rcx
    push rdx
    mov  ebx, eax
    shr  eax, 11
    add  al, '0'
    call sub_putc
    mov  al, '.'
    call sub_putc
    mov  eax, ebx
    and  eax, 2047
    imul eax, eax, 1000
    shr  eax, 11
    mov  ebx, eax
    mov  ecx, 100
.d: mov  eax, ebx
    xor  edx, edx
    div  ecx
    mov  ebx, edx
    add  al, '0'
    call sub_putc
    mov  eax, ecx
    xor  edx, edx
    mov  ecx, 10
    div  ecx
    mov  ecx, eax
    test ecx, ecx
    jnz  .d
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ft_cmd / ff_cmd: rsi after "field" (TempleOS's / rfOS's)
ft_cmd:
    push rax
    mov  eax, 1
    jmp  ff_cmd.go
ff_cmd:
    push rax
    xor  eax, eax
.go:call ff_sel
    pop  rax
    push rbx
    push r12
    push r13
    push rsi
    call ff_open
    pop  rsi
    test eax, eax
    jz   .x
    call ff_word
    test eax, eax
    jnz  .w1
    mov  rsi, [rel ff_mopen]
    call ff_p
    jmp  .mo
.w1:cmp  eax, 'new'
    je   .new
    cmp  eax, 'new '
    jne  .w2
.new:
    call ff_new
    lea  rsi, [rel ff_m_new]
    call ff_p
    jmp  .x
.w2:cmp  eax, 'peek'
    jne  .w3
    call ff_skip
    call ff_hex
    mov  r12d, eax                       ; address
    call ff_hex
    mov  r13d, eax
    test ecx, ecx
    jnz  .pk
    mov  r13d, 16
.pk:mov  eax, r12d
    call sub_puthex32
    mov  al, ':'
    call sub_putc
.pb:test r13d, r13d
    jz   .pe
    mov  al, ' '
    call sub_putc
    mov  eax, r12d
    call ff_rd
    call ff_hx2
    inc  r12d
    dec  r13d
    jmp  .pb
.pe:mov  al, 10
    call sub_putc
    jmp  .x
.w3:cmp  eax, 'cell'
    jne  .w4
    call ff_skip
    call ff_hex
    mov  r12d, eax
    call sub_puthex32
    lea  rsi, [rel ff_m_cells]
    call sub_puts
    mov  eax, r12d
    call ff_wrap
    shl  rax, 4
    add  rax, [rel ff_cells]
    lea  rbx, [rax + 14]
    mov  r13d, 8
.cl:mov  al, ' '
    call sub_putc
    movzx eax, word [rbx]
    call ff_q11
    sub  rbx, 2
    dec  r13d
    jnz  .cl
    lea  rsi, [rel ff_m_reads]
    call sub_puts
    mov  eax, r12d
    call ff_rd
    call ff_hx2
    mov  al, 10
    call sub_putc
    jmp  .x
.w4:cmp  eax, 'poke'
    jne  .w5
    call ff_skip
    call ff_hex
    mov  r12d, eax
    xor  r13d, r13d
.pp:call ff_hex
    test ecx, ecx
    jz   .pd
    mov  edx, eax
    mov  eax, r12d
    call ff_wr
    inc  r12d
    inc  r13d
    jmp  .pp
.pd:lea  rsi, [rel ff_m_drove]
    call ff_p
    mov  eax, r13d
    call sub_putdec
    lea  rsi, [rel ff_m_bytes]
    call sub_puts
    jmp  .x
.w5:cmp  eax, 'step'
    jne  .w6
    call ff_skip
    call ff_hex
    test ecx, ecx
    jnz  .sn
    mov  eax, 1
.sn:mov  ecx, eax
    call ff_stepall
    lea  rsi, [rel ff_m_step]
    call ff_p
    mov  rax, [rel ff_stepp]
    mov  eax, [rax]
    call sub_putdec
    mov  al, 10
    call sub_putc
    jmp  .mo
.w6:cmp  eax, 'save'
    jne  .w7
    call ff_save
    jmp  .x
.w7:cmp  eax, 'moir'
    jne  .use
.mo:xor  ebx, ebx                        ; the moiré: readout vs immutable
    xor  r12d, r12d                      ; bytes that differ
    xor  r13d, r13d                      ; bits that differ
    mov  dword [rel ff_first], -1
.mb:mov  eax, ebx
    call ff_rd
    mov  rdx, [rel ff_imm]
    xor  al, [rdx + rbx]
    jz   .mn
    inc  r12d
.pc:test al, al                          ; its differing bits
    jz   .pz
    inc  r13d
    lea  ecx, [rax - 1]
    and  al, cl
    jmp  .pc
.pz:
    cmp  dword [rel ff_first], -1
    jne  .mn
    mov  [rel ff_first], ebx
.mn:inc  ebx
    test ebx, 0xFFFF
    jnz  .mc
    OVTICK
.mc:cmp  ebx, [rel ff_len]
    jb   .mb
    lea  rsi, [rel ff_m_mo1]
    call ff_p
    mov  eax, r12d
    call sub_putdec
    lea  rsi, [rel ff_m_mo2]
    call sub_puts
    mov  eax, r13d
    call sub_putdec
    lea  rsi, [rel ff_m_mo3]
    call sub_puts
    cmp  dword [rel ff_first], -1
    je   .m0
    lea  rsi, [rel ff_m_mo4]
    call sub_puts
    mov  eax, [rel ff_first]
    call sub_puthex32
.m0:mov  al, 10
    call sub_putc
    jmp  .x
.use:
    mov  rsi, [rel ff_muse]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

ff_m_nodisk: db "the boot disk would not read its immutable image",10,0
ft_m_noram:  db "this machine has no RAM from 1 GB to 1.3 GB for its field",10,0
ff_mo_r:     db "mutable rfOS: 8,388,608 cells, one per bit of immutable rfOS's 1 MB",10,0
ff_mo_t:     db "TempleOS: 138,805,248 cells, one per bit of its released ISO (T:, 17,350,656 bytes); nothing of it is run, no VT-x",10,0
ff_m_new:    db "rebooted: every cell driven again from the immutable image",10,0
ff_m_cells:  db " cells (bit 7..0):",0
ff_m_reads:  db "  reads ",0
ff_m_drove:  db "drove ",0
ff_m_bytes:  db " bytes",10,0
ff_m_step:   db "feedback steps so far: ",0
ff_m_mo1:    db "moire: the face differs from its immutable image in ",0
ff_m_mo2:    db " bytes, ",0
ff_m_mo3:    db " bits",0
ff_m_mo4:    db "; first at ",0
ff_m_saved:  db "kept: ",0
ff_m_saved2: db " blocks of cells in the block store, root ",0
ff_m_nosave: db "not kept: the store or the stick refused",10,0
ff_m_loaded: db "came back from the block store, root ",0
ff_m_bad:    db "a kept block did not fold to its name: driven from the immutable image instead",10,0
ff_tag_r:    db "[rfos field] ",0
ff_tag_t:    db "[templeos field] ",0
ff_l_create: db "sql CREATE TABLE IF NOT EXISTS temple_rfos_field (lba INTEGER PRIMARY KEY, d TEXT)",0
ff_l_select: db "sql SELECT * FROM temple_rfos_field",0
ff_l_ins:    db "sql INSERT OR REPLACE INTO temple_rfos_field VALUES (0,'",0
ft_l_create: db "sql CREATE TABLE IF NOT EXISTS temple_templeos_field (lba INTEGER PRIMARY KEY, d TEXT)",0
ft_l_select: db "sql SELECT * FROM temple_templeos_field",0
ft_l_ins:    db "sql INSERT OR REPLACE INTO temple_templeos_field VALUES (0,'",0
ff_m_use:    db "moire rfos field [new | peek <hex> [n] | cells <hex> | poke <hex> <hex bytes> | step [n] | moire | save]",10,0
ft_m_use:    db "moire templeos field [new | peek <hex> [n] | cells <hex> | poke <hex> <hex bytes> | step [n] | moire | save]",10,0

; the two faces: cells, image, bytes, sectors, LBA, blocks, names, levels,
; tag, open message, use, the table's three lines, opened flag, steps
FF_REC      equ 17 * 8
ff_faces:
    dq FF_CELLS, FF_IMM, FF_BYTES, FF_BYTES / 512, 0, FF_NBLK, FF_NAMES, FF_ROOTPG, FF_LVLB
    dq ff_tag_r, ff_mo_r, ff_m_use, ff_l_create, ff_l_select, ff_l_ins, ff_on, ff_steps
    dq FT_CELLS, FT_IMM, FT_SEC * 512, FT_SEC, FT_LBA, (FT_SEC * 512 + 255) >> 8, FT_NAMES, FT_LVLA, FT_LVLB
    dq ff_tag_t, ff_mo_t, ft_m_use, ft_l_create, ft_l_select, ft_l_ins, ft_on, ft_steps

section .bss
alignb 8
ff_f:                                    ; the face selected (a copy of its record)
ff_cells:   resq 1
ff_imm:     resq 1
ff_len:     resq 1
ff_sec:     resq 1
ff_lba:     resq 1
ff_nblk:    resq 1
ff_names:   resq 1
ff_lvla:    resq 1
ff_lvlb:    resq 1
ff_tag:     resq 1
ff_mopen:   resq 1
ff_muse:    resq 1
ff_lcreate: resq 1
ff_lselect: resq 1
ff_lins:    resq 1
ff_onp:     resq 1
ff_stepp:   resq 1
ff_cnt:     resd 8                       ; blocks at each level of names
ff_steps:   resd 1
ft_steps:   resd 1
ff_first:   resd 1
ff_on:      resb 1
ft_on:      resb 1
ff_hasroot: resb 1
alignb 8
ff_root:    resb 16
ff_pbuf:    resb 16
HIRES ff_lbuf, 96                       ; (high bss: low memory is full)
ff_pst:     resd 1
ff_pnum:    resd 1
ff_pn:      resd 1
section .text
