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
; stick); written sectors go to the table in batches (BEGIN, INSERT OR
; REPLACE …, COMMIT: one signed statement each), when TempleOS flushes its
; cache, when 4096 are waiting, and whenever the face stops. On the next
; boot the first `moire templeos` reads the table back: Temple's C: survives
; reboots and power-off. Never written sectors read as zeros.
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
    mov  byte [rel td_loaded], 1
    mov  dword [rel td_pst], 0
    mov  dword [rel td_rows], 0
    lea  rsi, [rel td_l_select]
    lea  rdx, [rel td_l_none]
    call td_line
    lea  rax, [rel td_parse]
    call td_sql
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

; td_flush: every waiting sector to the table (call with no face session open)
td_flush:
    push rbx
    push r12
    push r13
    mov  byte [rel td_flushgo], 0
    mov  dword [rel td_age], 0
    cmp  dword [rel td_nwait], 0
    je   .x
    cmp  byte [rel td_loaded], 0
    je   .x
    lea  rsi, [rel td_l_begin]
    lea  rax, [rel td_null]
    call td_sql
    xor  r12d, r12d                      ; index in the waiting list
.st:cmp  r12d, [rel td_nwait]
    jae  .end
    mov  rdi, TD_SQL                     ; one INSERT of up to TD_BATCH rows
    lea  rsi, [rel td_l_ins]
    call td_cpy
    lea  rsi, [rel td_name]
    call td_cpy
    lea  rsi, [rel td_l_ins2]
    call td_cpy
    xor  r13d, r13d
.row:
    cmp  r12d, [rel td_nwait]
    jae  .run
    cmp  r13d, TD_BATCH
    jae  .run
    test r13d, r13d
    jz   .r1
    mov  byte [rdi], ','
    inc  rdi
.r1:mov  byte [rdi], '('
    inc  rdi
    mov  ebx, [TD_DLIST + r12*4]         ; slot
    mov  byte [TD_DFLAG + rbx], 0
    mov  eax, [TD_SLBA + rbx*4]
    call td_dec
    mov  word [rdi], ",'"
    add  rdi, 2
    mov  rsi, rbx
    shl  rsi, 9
    add  rsi, TD_POOL
    mov  ecx, 512
.hx:lodsb
    mov  ah, al
    shr  al, 4
    call td_nib
    mov  al, ah
    call td_nib
    loop .hx
    mov  word [rdi], "')"
    add  rdi, 2
    inc  r12d
    inc  r13d
    jmp  .row
.run:
    mov  byte [rdi], 0
    mov  rsi, TD_SQL
    lea  rax, [rel td_null]
    call td_sql
    jmp  .st
.end:
    lea  rsi, [rel td_l_commit]
    lea  rax, [rel td_null]
    call td_sql
    mov  eax, [rel td_nwait]
    add  [rel td_saved], eax
    mov  dword [rel td_nwait], 0
.x: pop  r13
    pop  r12
    pop  rbx
    ret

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
    ret

ad_reset:                                ; each fresh face
    lea  rdi, [rel ad_state]
    mov  ecx, ad_state_end - ad_state
    xor  eax, eax
    rep  stosb
    jmp  ad_sig

ad_abort:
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
.ok:mov  byte [rel ad_stat], 0x50
    mov  byte [rel ad_mode], 0
    ret
.pwr:
    mov  byte [rel ad_cnt], 0xFF
    jmp  .ok
.fl:mov  byte [rel td_flushgo], 1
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
    mov  eax, [rel ad_lba]
    lea  rdi, [rel ad_buf]
    call td_read
    mov  byte [rel ad_mode], 1
    jmp  .drq
.wre:
    mov  byte [rel ad_ext], 1
.wr:call ad_range
    jc   .idnf
    mov  byte [rel ad_mode], 2
.drq:
    mov  dword [rel ad_pos], 0
    mov  byte [rel ad_stat], 0x58
    ret
.idnf:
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
    cmp  dword [rsi + 5], 'clea'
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

; ad_str: rep insw / outsw on 0x1F0 (the face's buffer at its own address)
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
    mov  rax, r11
    add  rax, r9
    cmp  rax, TF_GSIZE
    ja   .ifin
    mov  ecx, r9d
.ib:push rcx
    call ad_take
    pop  rcx
    mov  [r11 + TF_GRAM], al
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
    mov  rax, r11
    add  rax, r9
    cmp  rax, TF_GSIZE
    ja   .ofin
    mov  ecx, r9d
.ob:push rcx
    mov  al, [r11 + TF_GRAM]
    call ad_put
    pop  rcx
    inc  r11
    loop .ob
    dec  r10
    jmp  .ol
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
ad_trbuf:  resd AD_TRN
ad_trline: resb 32
ad_trlast: resb 1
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
td_age:      resd 1
td_pdig:     resb 1
alignb 8
td_pbuf:     resb 512
td_name:     resb 32
td_lbuf:     resb 160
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
ad_buf:      resb 512
ad_state_end:

section .text
