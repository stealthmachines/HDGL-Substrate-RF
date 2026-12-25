; face_snap.asm — the rebootable Temple (strand 4 of the manifold).
;
; `moire templeos save`: the whole running TempleOS session, paused, goes to
; the bequeathed part of the boot stick (LBA 115808 on, past the TempleOS
; volume): the face's state in this OS (everything manifold.asm keeps, between
; mf_snap0 and mf_snap1), its window, VMCS, EPT, APIC, HPET pages (0x0CB0000, 128 KB),
; and its 592 MB of RAM, only the pages that are not all zero.
; `moire templeos restore` (after a reboot, a power cycle): the same session
; comes back and `moire templeos screen` / `live` carries on where it was.
;
; Guard rails: the snapshot is bound to this OS's identity string (Sigma_Omega):
; another build refuses it (its code is elsewhere, the session would crash).
; Its header is written last, so a save cut off half way is never taken for a
; good one; every byte is folded with phimix(K_64) and checked on restore. Its
; C: is not in the snapshot: C: is the HDGL-SQL table temple_<name>, flushed
; before the save and read back after the restore (so `sql open` first).
;   LBA 115808          header: 'ZRSNAP03', Sigma_Omega, sizes, tag, page count
;   LBA 115809 ...      state, pages 0x0CB0000, page map, then one 16-byte
;                       NAME per kept page: the pages themselves live once
;                       in the block store (strands/blocks.asm), so saving
;                       the same session twice costs only the list
SN_LBA      equ 115808
SN_PAGES    equ TF_GSIZE >> 12            ; 151,552 pages of 4 KB
SN_MAPB     equ SN_PAGES >> 3             ; 18,944 bytes
SN_BUF      equ 0x0D00000                 ; staging, 256 KB (the rf capture area)
SN_BUFSEC   equ 512
SN_VXB      equ 0x0CB0000                 ; face window, EPT, VMXON, VMCS, TSS, GDT, x87, APIC, HPET pages
SN_VXLEN    equ 0x20000
SN_GXLEN    equ 0x2000                   ; GX_AREA: the stepped face's record

section .text

; sn_w: rsi = data, ecx = bytes (multiple of 4) → folded, appended to the stream
sn_w:
    push rbx
    push rdx
    push rdi
    push rsi
    push rcx
    push rsi
    push rcx
    lea  rdi, [rel sn_st]
    mov  edx, ecx
    call zs_absorb
    pop  rcx
    pop  rsi
.l: test ecx, ecx
    jz   .x
    mov  eax, SN_BUFSEC * 512
    sub  eax, [rel sn_fill]
    cmp  eax, ecx
    jbe  .c
    mov  eax, ecx
.c: mov  edi, [rel sn_fill]
    add  edi, SN_BUF
    add  [rel sn_fill], eax
    sub  ecx, eax
    push rcx
    mov  ecx, eax
    rep  movsb
    pop  rcx
    cmp  dword [rel sn_fill], SN_BUFSEC * 512
    jb   .l
    call sn_flush
    jmp  .l
.x: pop  rcx
    pop  rsi
    pop  rdi
    pop  rdx
    pop  rbx
    ret

; sn_flush: the staging buffer (padded to a sector) → the stick
sn_flush:
    push rsi
    push rcx
    mov  ecx, [rel sn_fill]
    test ecx, ecx
    jz   .x
    add  ecx, 511
    shr  ecx, 9
    mov  eax, [rel sn_fill]              ; zero the tail of the last sector
    lea  edi, [rax + SN_BUF]
    push rcx
    mov  edx, ecx
    shl  edx, 9
    sub  edx, eax
    mov  ecx, edx
    xor  eax, eax
    rep  stosb
    pop  rcx
    mov  eax, [rel sn_lba]
    add  [rel sn_lba], ecx
    mov  esi, SN_BUF
    call disk_write
    or   [rel sn_bad], eax
    mov  dword [rel sn_fill], 0
.x: pop  rcx
    pop  rsi
    ret

; sn_r: rdi = destination, ecx = bytes (multiple of 4) ← the stream, folded
sn_r:
    push rbx
    push rdx
    push rsi
    push rdi
    push rcx
.l: test ecx, ecx
    jz   .f
    mov  eax, [rel sn_left]
    test eax, eax
    jnz  .h
    push rcx
    push rdi
    mov  eax, [rel sn_lba]
    mov  ecx, SN_BUFSEC
    add  dword [rel sn_lba], SN_BUFSEC
    mov  edi, SN_BUF
    call disk_read
    or   [rel sn_bad], eax
    pop  rdi
    pop  rcx
    mov  dword [rel sn_left], SN_BUFSEC * 512
    mov  dword [rel sn_fill], 0
    mov  eax, SN_BUFSEC * 512
.h: cmp  eax, ecx
    jbe  .c
    mov  eax, ecx
.c: mov  esi, [rel sn_fill]
    add  esi, SN_BUF
    sub  ecx, eax
    sub  [rel sn_left], eax
    add  [rel sn_fill], eax
    push rcx
    mov  ecx, eax
    rep  movsb
    pop  rcx
    jmp  .l
.f: mov  rcx, [rsp]                      ; fold what arrived
    mov  rsi, [rsp + 8]
    lea  rdi, [rel sn_st]
    mov  edx, ecx
    call zs_absorb
    pop  rcx
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rbx
    ret

; sn_begin: the fold starts (key K_64, as Sigma_Omega's)
sn_begin:
    lea  rdi, [rel sn_st]
    call zs_reset
    mov  eax, 8
    call zs_len_in
    lea  rsi, [rel ph_k64]
    mov  edx, 8
    jmp  zs_absorb

; ── moire templeos save ─────────────────────────────────────────────────────
sn_save:
    push rbx
    push r12
%ifndef SN_TEST
    cmp  byte [rel vx_alive], 0
    jne  .ok
%else
    jmp  .ok                             ; (test build: no VT-x in QEMU)
%endif
    lea  rsi, [rel sn_m_none]
    call sub_puts
    jmp  .x
.ok:cmp  byte [rel ph_have], 0
    jne  .id
    call ph_identity
.id:call td_flush                        ; C: up to date in its table
    lea  rsi, [rel sn_m_go]
    call sub_puts
    mov  edi, SN_BUF                     ; the old header out first: a save cut
    xor  eax, eax                        ;   off half way is never "good"
    mov  ecx, 128
    rep  stosd
    mov  eax, SN_LBA
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    test eax, eax
    jnz  .bad
    call bk_open                         ; the block store (names in RAM)
    test eax, eax
    jz   .bad
    mov  dword [rel bk_new], 0
    mov  dword [rel sn_bad], 0
    mov  dword [rel sn_fill], 0
    mov  dword [rel sn_lba], SN_LBA + 1
    call sn_begin
    ; the face's state in this OS, then its pages at 0x0CC0000
    lea  rsi, [rel mf_snap0]
    mov  ecx, mf_snap1 - mf_snap0
    call sn_w
    mov  esi, SN_VXB
    mov  ecx, SN_VXLEN
    call sn_w
    mov  esi, GX_AREA                    ; a stepped face (gateless, both, self):
    mov  ecx, SN_GXLEN                   ;   its record and x87/SSE state, and the
    call sn_w                            ;   faces' high bss, so it carries on
    mov  esi, MF_HIB                     ;   where it was, compiled already
    mov  ecx, MF_HIL
    call sn_w
%ifdef SN_TEST
    mov  rax, [rel ph_k64]               ; test build: two pages with a pattern
    mov  [TF_GRAM], rax
    mov  [TF_GRAM + 5000*4096 + 8], rax
%endif
    ; the page map: one bit per 4 KB of its RAM that is not all zero
    lea  rdi, [rel sn_map]
    mov  ecx, SN_MAPB / 4
    xor  eax, eax
    rep  stosd
    xor  ebx, ebx                        ; page
    xor  r12d, r12d                      ; pages kept
.m: cmp  ebx, SN_PAGES
    jae  .md
    mov  esi, ebx
    shl  rsi, 12
    add  rsi, TF_GRAM
    mov  ecx, 512
.z: cmp  qword [rsi], 0
    jne  .nz
    add  rsi, 8
    loop .z
    jmp  .nx
.nz:bts  [rel sn_map], ebx
    inc  r12d
.nx:inc  ebx
    jmp  .m
.md:mov  [rel sn_npg], r12d
    lea  rsi, [rel sn_map]
    mov  ecx, SN_MAPB
    call sn_w
    xor  ebx, ebx
.p: cmp  ebx, SN_PAGES
    jae  .pd
    bt   [rel sn_map], ebx
    jnc  .pn
    mov  esi, ebx                        ; the page into the block store (kept
    shl  rsi, 12                         ;   once, whoever else has it), its
    add  rsi, TF_GRAM                    ;   name into the save
    call bk_put
    test eax, eax
    jz   .full
    lea  rsi, [rel bk_id]
    mov  ecx, 16
    call sn_w
    OVTICK
.pn:inc  ebx
    jmp  .p
.pd:call sn_flush
    call bk_sync
    test eax, eax
    jz   .bad
    cmp  dword [rel sn_bad], 0
    jne  .bad
    ; the header, last
    lea  rdi, [rel sn_st]
    mov  eax, [rel sn_lba]
    sub  eax, SN_LBA + 1
    mov  [rel sn_secs], eax
    lea  rsi, [rel sn_tag]
    mov  edx, 16
    call zs_squeeze
    mov  edi, SN_BUF
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    mov  rax, 'ZRSNAP03'
    mov  [SN_BUF], rax
    mov  eax, [rel bk_new]
    mov  [SN_BUF + 52], eax
    lea  rsi, [rel ph_sigma]
    mov  edi, SN_BUF + 8
    mov  ecx, 16
    rep  movsb
    mov  dword [SN_BUF + 24], mf_snap1 - mf_snap0
    mov  eax, [rel sn_npg]
    mov  [SN_BUF + 28], eax
    mov  eax, [rel sn_secs]
    mov  [SN_BUF + 32], eax
    lea  rsi, [rel sn_tag]
    mov  edi, SN_BUF + 36
    mov  ecx, 16
    rep  movsb
    lea  rsi, [rel td_name]
    mov  edi, SN_BUF + 64
    mov  ecx, 32
    rep  movsb
    mov  eax, SN_LBA
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    test eax, eax
    jnz  .bad
    lea  rsi, [rel sn_m_ok]
    call sub_puts
    mov  eax, [rel sn_npg]
    call sub_putdec
    lea  rsi, [rel sn_m_ok2]
    call sub_puts
    mov  eax, [rel bk_new]
    call sub_putdec
    lea  rsi, [rel sn_m_ok4]
    call sub_puts
    mov  eax, [rel bk_nblk]
    call sub_putdec
    lea  rsi, [rel sn_m_ok5]
    call sub_puts
    mov  eax, [rel sn_secs]
    shr  eax, 1
    call sub_putdec
    lea  rsi, [rel sn_m_ok3]
    call sub_puts
    jmp  .x
.full:
    lea  rsi, [rel sn_m_full]
    call sub_puts
    jmp  .x
.bad:
    lea  rsi, [rel sn_m_bad]
    call sub_puts
.x: pop  r12
    pop  rbx
    ret

; ── moire templeos restore ──────────────────────────────────────────────────
sn_restore:
    push rbx
    push r12
    mov  eax, SN_LBA
    mov  ecx, 1
    mov  edi, SN_BUF
    call disk_read
    test eax, eax
    jnz  .bad
    mov  rax, 'ZRSNAP03'
    cmp  [SN_BUF], rax
    jne  .none
    call bk_open
    test eax, eax
    jz   .bad
    cmp  byte [rel ph_have], 0
    jne  .id
    call ph_identity
.id:mov  esi, SN_BUF + 8                 ; this OS, and no other
    lea  rdi, [rel ph_sigma]
    mov  ecx, 16
    repe cmpsb
    jne  .other
    cmp  dword [SN_BUF + 24], mf_snap1 - mf_snap0
    jne  .other
    mov  esi, SN_BUF + 36
    lea  rdi, [rel sn_tag]
    mov  ecx, 16
    rep  movsb
    mov  eax, [SN_BUF + 28]
    mov  [rel sn_npg], eax
    ; its C: must be readable: the store open, its table there
    mov  esi, SN_BUF + 64
    lea  rdi, [rel td_name]
    mov  ecx, 32
    rep  movsb
    mov  byte [rel td_loaded], 0
    call td_load
    cmp  byte [rel td_loaded], 0
    je   .nosql
    lea  rsi, [rel sn_m_rgo]
    call sub_puts
    mov  dword [rel sn_bad], 0
    mov  dword [rel sn_left], 0
    mov  dword [rel sn_lba], SN_LBA + 1
    call sn_begin
    ; state: into a holding place first, copied in only when all checks out
    mov  edi, SN_HOLD
    mov  ecx, mf_snap1 - mf_snap0
    call sn_r
    mov  edi, SN_HOLD + 0x40000
    mov  ecx, SN_VXLEN
    call sn_r
    mov  edi, GX_AREA                    ; face-only state, read in place: a torn
    mov  ecx, SN_GXLEN                   ;   restore leaves no face running anyway
    call sn_r
    mov  edi, MF_HIB
    mov  ecx, MF_HIL
    call sn_r
    lea  rdi, [rel sn_map]
    mov  ecx, SN_MAPB
    call sn_r
    xor  ebx, ebx
.p: cmp  ebx, SN_PAGES
    jae  .pd
    mov  edi, ebx
    shl  rdi, 12
    add  rdi, TF_GRAM
    bt   [rel sn_map], ebx
    jc   .rd
    mov  ecx, 512                        ; a zero page
    xor  eax, eax
    rep  stosq
    jmp  .pn
.rd:push rdi                             ; its name from the save, the block
    lea  rdi, [rel sn_name]              ;   from the store, checked by name
    mov  ecx, 16
    call sn_r
    pop  rdi
    lea  rsi, [rel sn_name]
    call bk_get
    test eax, eax
    jnz  .pn
    or   dword [rel sn_bad], 1
.pn:inc  ebx
    jmp  .p
.pd:lea  rdi, [rel sn_st]
    lea  rsi, [rel sn_tag2]
    mov  edx, 16
    call zs_squeeze
    lea  rsi, [rel sn_tag]
    lea  rdi, [rel sn_tag2]
    mov  ecx, 16
    repe cmpsb
    jne  .torn
    cmp  dword [rel sn_bad], 0
    jne  .torn
    ; all good: the face's state and pages in place
    mov  esi, SN_HOLD
    lea  rdi, [rel mf_snap0]
    mov  ecx, mf_snap1 - mf_snap0
    rep  movsb
    mov  esi, SN_HOLD + 0x40000
    mov  edi, SN_VXB
    mov  ecx, SN_VXLEN
    rep  movsb
    mov  byte [rel vx_on], 0             ; this boot's VMX is off until the face opens
    mov  byte [rel vx_launched], 0
    mov  byte [rel td_loaded], 0         ; C: read from its table for this boot
    call td_load                         ;   (the copied counters were the old boot's)
    call tf_load_inner                   ; the inner OS's copy, for a later `new`
    mov  byte [rel tf_iso_ok], 0         ; the ISO node is read again at the next run
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jz   .noiso
    lea  rsi, [rel sn_m_rok]
    call sub_puts
%ifdef SN_TEST
    mov  rax, [TF_GRAM]
    xor  rax, [TF_GRAM + 5000*4096 + 8]
    cmp  rax, 0
    jne  .x
    mov  rax, [rel ph_k64]
    cmp  [TF_GRAM], rax
    jne  .x
    lea  rsi, [rel sn_m_test]
    call sub_puts
%endif
    jmp  .x
.noiso:
    mov  byte [rel vx_alive], 0
    lea  rsi, [rel sn_m_noiso]
    call sub_puts
    jmp  .x
.torn:
    mov  byte [rel vx_alive], 0          ; its RAM is half old, half new: not run
    lea  rsi, [rel sn_m_torn]
    call sub_puts
    jmp  .x
.nosql:
    lea  rsi, [rel sn_m_nosql]
    call sub_puts
    jmp  .x
.other:
    lea  rsi, [rel sn_m_other]
    call sub_puts
    jmp  .x
.none:
    lea  rsi, [rel sn_m_nosnap]
    call sub_puts
    jmp  .x
.bad:
    lea  rsi, [rel sn_m_bad]
    call sub_puts
.x: pop  r12
    pop  rbx
    ret

SN_HOLD     equ 0x0E800000               ; 256 KB + 64 KB holding place (above the inner OS's copy)

section .rodata
sn_m_none:   db "[temple] no session to save: start one (moire templeos) first",10,0
sn_m_go:     db "[temple] saving the whole session to the stick (LBA 115808 on) ...",10,0
sn_m_ok:     db "[temple] saved: ",0
sn_m_ok2:    db " pages of its RAM, ",0
sn_m_ok4:    db " of them new to the block store (the rest were stored already); the store holds ",0
sn_m_ok5:    db " blocks; the save itself ",0
sn_m_full:   db "[temple] the block store is full or the stick refused a block: not saved",10,0
sn_m_ok3:    db " KB on the stick; after a reboot: sql open <secret>, moire templeos restore",10,0
sn_m_bad:    db "[temple] the stick did not take it (disk error); nothing changed in the session",10,0
sn_m_rgo:    db "[temple] restoring the saved session ...",10,0
sn_m_rok:    db "[temple] restored: moire templeos screen (or live) carries on where it was saved",10,0
sn_m_torn:   db "[temple] the saved session did not check out (tag); not run. Start fresh: moire templeos new",10,0
sn_m_nosql:  db "[temple] its C: is in HDGL-SQL: sql open <secret> first, then restore",10,0
sn_m_other:  db "[temple] that session was saved by another build (identity differs): not restored",10,0
sn_m_test:   db "[temple] test: both pattern pages came back",10,0
sn_m_nosnap: db "[temple] no saved session on this stick",10,0
sn_m_noiso:  db "[temple] restored, but the TempleOS volume could not be read: not run",10,0

sn_map      equ 0x0E460000               ; the page map, out of low memory
                                         ;   (cleared or read before each use)
section .bss
alignb 8
sn_st:      resq 4                  ; the snapshot keeps its own sponge (bk_name uses zh_st)
sn_tag:     resb 16
sn_tag2:    resb 16
sn_name:    resb 16
sn_fill:    resd 1
sn_left:    resd 1
sn_lba:     resd 1
sn_bad:     resd 1
sn_npg:     resd 1
sn_secs:    resd 1
section .text
