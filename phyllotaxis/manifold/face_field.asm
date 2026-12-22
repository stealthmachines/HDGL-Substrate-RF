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

; ff_open: the immutable image in RAM, mutable rfOS driven from it. eax = 1 ok
ff_open:
    cmp  byte [rel ff_on], 0
    jne  .y
    push rbx
    xor  ebx, ebx
.r: mov  eax, ebx                        ; immutable rfOS: the boot disk's first 1 MB
    mov  ecx, 512
    mov  edi, ebx
    shl  edi, 9
    add  edi, FF_IMM
    call disk_read
    test eax, eax
    jnz  .f
    add  ebx, 512
    cmp  ebx, FF_BYTES / 512
    jb   .r
    pop  rbx
    call ff_load
    test eax, eax
    jnz  .k
    call ff_new
.k: mov  byte [rel ff_on], 1
.y: mov  eax, 1
    ret
.f: pop  rbx
    lea  rsi, [rel ff_m_nodisk]
    call sub_puts
    xor  eax, eax
    ret

; ff_new: every cell driven from the immutable image: a 1 bit rests at √φ·φ,
; a 0 bit at √φ/φ
ff_new:
    push rbx
    mov  esi, FF_IMM
    mov  edi, FF_CELLS
    mov  ebx, FF_BYTES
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
    and  eax, FF_BYTES - 1
    shl  eax, 4
    lea  rsi, [rax + FF_CELLS + 14]      ; bit 7 first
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
    and  eax, (FF_BYTES - 1) & ~3
    shl  eax, 4
    lea  rsi, [rax + FF_CELLS]           ; 32 cells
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
    and  eax, FF_BYTES - 1
    shl  eax, 4
    lea  rsi, [rax + FF_CELLS]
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
.n: cmp  ebx, FF_BYTES
    jb   .l
    inc  dword [rel ff_steps]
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
.t: lea  rsi, [rel ff_l_create]
    lea  rax, [rel td_null]
    call td_sql
    call bk_open
    test eax, eax
    jz   .n
    mov  eax, 1
    ret
.n: xor  eax, eax
    ret

; ff_save: every 4 KB of cells into the block store once, their names as
; pages of names, those pages' names as the root, the root as the table's row
ff_save:
    push rbx
    call ff_store
    test eax, eax
    jz   .no
    xor  ebx, ebx
.b: mov  esi, ebx                        ; the cells, block by block
    shl  esi, 12
    add  esi, FF_CELLS
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  edi, 4
    add  edi, FF_NAMES
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    inc  ebx
    test ebx, 63
    jnz  .bn
    OVTICK
.bn:cmp  ebx, FF_NBLK
    jb   .b
    mov  edi, FF_ROOTPG                  ; the pages of names
    mov  ecx, 512
    xor  eax, eax
    rep  stosq
    xor  ebx, ebx
.p: mov  esi, ebx
    shl  esi, 12
    add  esi, FF_NAMES
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  edi, 4
    add  edi, FF_ROOTPG
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    inc  ebx
    cmp  ebx, FF_NPG
    jb   .p
    mov  esi, FF_ROOTPG                  ; the root
    call bk_put
    test eax, eax
    jz   .no
    lea  rdi, [rel ff_root]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    call bk_sync                         ; blocks, names, header on the stick
    test eax, eax                        ;   before the row that points at them
    jz   .no
    lea  rdi, [rel ff_lbuf]
    lea  rsi, [rel ff_l_ins]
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
    call sub_puts
    lea  rsi, [rel ff_root]
    call ff_hx16
    mov  al, 10
    call sub_putc
    pop  rbx
    ret
.no:lea  rsi, [rel ff_m_nosave]
    call sub_puts
    pop  rbx
    ret

; ff_load: the table's root → pages of names → every block of cells, each
; folded again on the way in. eax = 1 the field came back
ff_load:
    push rbx
    call ff_store
    test eax, eax
    jz   .no
    mov  byte [rel ff_hasroot], 0
    mov  dword [rel ff_pst], 0
    mov  dword [rel ff_pnum], 0
    mov  dword [rel ff_pn], 0
    lea  rsi, [rel ff_l_select]
    lea  rax, [rel ff_parse]
    call td_sql
    cmp  byte [rel ff_hasroot], 0
    je   .no
    lea  rsi, [rel ff_root]
    mov  edi, FF_ROOTPG
    call bk_get
    test eax, eax
    jz   .bad
    xor  ebx, ebx
.p: mov  esi, ebx
    shl  esi, 4
    add  esi, FF_ROOTPG
    mov  edi, ebx
    shl  edi, 12
    add  edi, FF_NAMES
    call bk_get
    test eax, eax
    jz   .bad
    inc  ebx
    cmp  ebx, FF_NPG
    jb   .p
    xor  ebx, ebx
.b: mov  esi, ebx
    shl  esi, 4
    add  esi, FF_NAMES
    mov  edi, ebx
    shl  edi, 12
    add  edi, FF_CELLS
    call bk_get
    test eax, eax
    jz   .bad
    inc  ebx
    test ebx, 63
    jnz  .bn
    OVTICK
.bn:cmp  ebx, FF_NBLK
    jb   .b
    lea  rsi, [rel ff_m_loaded]
    call sub_puts
    lea  rsi, [rel ff_root]
    call ff_hx16
    mov  al, 10
    call sub_putc
    mov  eax, 1
    pop  rbx
    ret
.bad:
    lea  rsi, [rel ff_m_bad]
    call sub_puts
.no:xor  eax, eax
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

; ff_cmd: rsi after "field"
ff_cmd:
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
    lea  rsi, [rel ff_m_open]
    call sub_puts
    jmp  .mo
.w1:cmp  eax, 'new'
    je   .new
    cmp  eax, 'new '
    jne  .w2
.new:
    call ff_new
    lea  rsi, [rel ff_m_new]
    call sub_puts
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
    and  eax, FF_BYTES - 1
    shl  eax, 4
    lea  rbx, [rax + FF_CELLS + 14]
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
    call sub_puts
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
    call sub_puts
    mov  eax, [rel ff_steps]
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
    xor  al, [FF_IMM + rbx]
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
.mc:cmp  ebx, FF_BYTES
    jb   .mb
    lea  rsi, [rel ff_m_mo1]
    call sub_puts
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
    lea  rsi, [rel ff_m_use]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

ff_m_nodisk: db "[rfos field] the boot disk would not read: no immutable rfOS",10,0
ff_m_open:   db "[rfos field] mutable rfOS: 8,388,608 cells, one per bit of immutable rfOS's 1 MB",10,0
ff_m_new:    db "[rfos field] rebooted: every cell driven again from immutable rfOS",10,0
ff_m_cells:  db " cells (bit 7..0):",0
ff_m_reads:  db "  reads ",0
ff_m_drove:  db "[rfos field] drove ",0
ff_m_bytes:  db " bytes",10,0
ff_m_step:   db "[rfos field] feedback steps so far: ",0
ff_m_mo1:    db "[rfos field] moire: mutable rfOS differs from immutable in ",0
ff_m_mo2:    db " bytes, ",0
ff_m_mo3:    db " bits",0
ff_m_mo4:    db "; first at ",0
ff_m_saved:  db "[rfos field] kept: 4,096 blocks of cells in the block store, root ",0
ff_m_nosave: db "[rfos field] not kept: the store or the stick refused",10,0
ff_m_loaded: db "[rfos field] mutable rfOS came back from the block store, root ",0
ff_m_bad:    db "[rfos field] a kept block did not fold to its name: driven from immutable rfOS instead",10,0
ff_l_create: db "sql CREATE TABLE IF NOT EXISTS temple_rfos_field (lba INTEGER PRIMARY KEY, d TEXT)",0
ff_l_select: db "sql SELECT * FROM temple_rfos_field",0
ff_l_ins:    db "sql INSERT OR REPLACE INTO temple_rfos_field VALUES (0,'",0
ff_m_use:    db "moire rfos field [new | peek <hex> [n] | cells <hex> | poke <hex> <hex bytes> | step [n] | moire | save]",10,0

section .bss
ff_steps:   resd 1
ff_first:   resd 1
ff_on:      resb 1
ff_hasroot: resb 1
alignb 8
ff_root:    resb 16
ff_pbuf:    resb 16
ff_lbuf:    resb 96
ff_pst:     resd 1
ff_pnum:    resd 1
ff_pn:      resd 1
section .text
