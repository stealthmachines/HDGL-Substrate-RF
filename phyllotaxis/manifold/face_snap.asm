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
;
; The save is a rider (Josef: "the reboot-survive moire compile is also a
; rider"): it sits among the stick's riders past 2 GB, one line in the stick's
; rider list (plain text at LBA 4190208, the list drop-iso keeps), by the name
; templeos.save, and it carries everything in itself, its pages included, so
; it can be copied to another stick or opened by rfos-self as it is:
;   its first sector     header: 'ZRSNAP05', Sigma_Omega, sizes, tag, page count
;   then                 state, pages 0x0CB0000, the stepped face's record and
;                        the faces' high bss, page map, then each kept page,
;                        folded by Josef's fold26 (Analog-Prime's hdgl_fold26:
;                        delta, then RLE with escape 0xFF; lossless): a dword
;                        (bytes, way: 0 as it is, 1 RLE, 2 delta + RLE), then
;                        those bytes, padded to a dword
; A compile made on bare metal is restored in Windows (rfos-self) and back.
; The list's line is written last; until then the old line, and the old save,
; stand. A stick saved before riders (ZRSNAP03 at LBA 115808, its pages in the
; block store) still restores.
SN_IXLBA    equ TF_IX_LBA                ; the rider list (8 sectors)
SN_R0       equ TF_ISO2_LBA              ; where riders start (2 GB)
SN_RIDEND   equ 11657216                 ; riders end here: the face checkpoints (face_ckpt.asm) after
SN_REND     equ 16777216                 ; rfOS's own space ends at 8 GB: past it is the
                                         ;   stick's normal drive, never written here
sn_ix       equ 0x0E468000               ; the list as read (4 KB)
sn_ix2      equ 0x0E469000               ; the list as written (4 KB)
sn_rv       equ 0x0E46A000               ; the rider's own words (out of low memory)
sn_dl       equ 0x0E46B000               ; fold26: a page's deltas (4 KB)
sn_pk       equ 0x0E46C000               ; fold26: a page folded (up to 12 KB)
sn_lba0     equ sn_rv                    ; the save's first sector (its header)
sn_bytes    equ sn_rv + 4
sn_rlba     equ sn_rv + 8                ; sn_rfind: the save's rider, if any
sn_rend     equ sn_rv + 12
sn_rnext    equ sn_rv + 16
sn_rline    equ sn_rv + 24
sn_rlast    equ sn_rv + 32
sn_inl      equ sn_rv + 33               ; restore: pages in the save (rider) or by name
sn_st       equ sn_rv + 64               ; the snapshot's own sponge (bk_name uses zh_st)
sn_tag      equ sn_rv + 96
sn_tag2     equ sn_rv + 112
sn_name     equ sn_rv + 128
sn_fhd      equ sn_rv + 144              ; fold26: a page's dword (bytes, way)
SN_LBA      equ 115808
SN_PAGES    equ TF_GSIZE >> 12            ; 151,552 pages of 4 KB
SN_HIPG     equ GX_HISZ >> 12             ; and 163,840 above 4 GB (gx_hi)
SN_MAPB     equ (SN_PAGES + SN_HIPG) >> 3 ; 39,424 bytes
sn_mapfit   equ 1 / ((sn_map + SN_MAPB) <= 0x0E780000)   ; (the map ends below lend)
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
    lea  edx, [rax + rcx]
    cmp  edx, SN_RIDEND                  ; never past the riders' space
    ja   .full
    call disk_write
    or   [rel sn_bad], eax
    jmp  .z
.full:
    mov  dword [rel sn_bad], 1
.z:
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

; ── the rider list ──────────────────────────────────────────────────────────
; sn_rfind: the list into sn_ix → sn_rlba = the save's first LBA (0: none),
; sn_rline = its line in sn_ix, sn_rnext = the first free LBA after every rider
; (1 MB aligned), sn_rlast = 1 if the save is the farthest rider (it can grow)
sn_rfind:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  dword [rel sn_rlba], 0
    mov  qword [rel sn_rline], 0
    mov  dword [rel sn_rnext], SN_R0
    mov  byte [rel sn_rlast], 0
    mov  eax, SN_IXLBA
    mov  ecx, 8
    mov  edi, sn_ix
    call disk_read
    mov  byte [sn_ix + 4095], 0
    test eax, eax
    jnz  .none
    cmp  dword [sn_ix], 'ISOS'
    je   .go
.none:
    mov  byte [sn_ix], 0                 ; no list yet: one is made
    jmp  .x
.go:mov  esi, sn_ix
.ln:mov  al, [rsi]                       ; to the next line
    inc  rsi
    test al, al
    jz   .x
    cmp  al, 10
    jne  .ln
    cmp  byte [rsi], 0
    je   .x
    mov  rdi, rsi                        ; a line: name lba bytes
    push rsi
    call sn_nm
    mov  rbx, rsi
    pop  rsi
.nm:mov  al, [rbx]
    test al, al
    jz   .ne
    cmp  al, [rsi]
    jne  .other
    inc  rbx
    inc  rsi
    jmp  .nm
.ne:cmp  byte [rsi], ' '
    sete dl                              ; dl = 1: it is the save's line
    jmp  .num
.other:
    xor  edx, edx
.num:
.sk:cmp  byte [rsi], ' '                 ; past the name
    je   .n2
    cmp  byte [rsi], 10
    je   .ln0
    cmp  byte [rsi], 0
    je   .x
    inc  rsi
    jmp  .sk
.n2:push rdx
    call hz_dec
    pop  rdx
    jc   .ln0
    mov  ebx, eax                        ; its first LBA
    push rdx
    call hz_dec
    pop  rdx
    jc   .ln0
    add  rax, 511                        ; its end, 1 MB aligned
    shr  rax, 9
    add  rax, rbx
    add  rax, 2047
    and  rax, -2048
    test dl, dl
    jz   .nx
    mov  [rel sn_rlba], ebx
    mov  [rel sn_rline], rdi
    mov  [rel sn_rend], eax
.nx:cmp  ebx, SN_REND                    ; a file on the normal drive: not ours
    jae  .ln0
    cmp  eax, [rel sn_rnext]
    jbe  .ln0
    mov  [rel sn_rnext], eax
.ln0:
    dec  rsi
    jmp  .ln
.x: mov  eax, [rel sn_rend]              ; the save is the farthest: it can grow
    cmp  dword [rel sn_rlba], 0          ;   where it is
    je   .y
    cmp  eax, [rel sn_rnext]
    jne  .y
    mov  byte [rel sn_rlast], 1
.y: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; sn_rput: the list again, the save's old line out and its new one in
; (name, sn_lba0, sn_bytes), written to the stick → eax = 0 ok
sn_rput:
    push rbx
    push rcx
    push rsi
    push rdi
    mov  edi, sn_ix2
    mov  ecx, 1024
    xor  eax, eax
    rep  stosd
    mov  edi, sn_ix2
    mov  esi, sn_ix
    cmp  byte [rsi], 0
    jne  .cp
    lea  rsi, [rel sn_rhead]             ; a new list: its first line
.h: lodsb
    test al, al
    jz   .add
    stosb
    jmp  .h
.cp:mov  rbx, [rel sn_rline]
.l: cmp  rsi, rbx                        ; every line but the save's old one
    jne  .c
    test rbx, rbx
    jz   .c
.d: lodsb
    test al, al
    jz   .add0
    cmp  al, 10
    jne  .d
    jmp  .l
.c: lodsb
    test al, al
    jz   .add0
    stosb
    jmp  .l
.add0:
    cmp  edi, sn_ix2
    je   .add
    cmp  byte [rdi - 1], 10
    je   .add
    mov  al, 10
    stosb
.add:
    call sn_nm
.n: lodsb
    test al, al
    jz   .n1
    stosb
    jmp  .n
.n1:mov  al, ' '
    stosb
    mov  eax, [rel sn_lba0]
    call sn_dec
    mov  al, ' '
    stosb
    mov  eax, [rel sn_bytes]
    call sn_dec
    mov  al, 10
    stosb
    cmp  edi, sn_ix2 + 4000
    ja   .full
    mov  eax, SN_IXLBA
    mov  ecx, 8
    mov  esi, sn_ix2
    call disk_write
    jmp  .x
.full:
    mov  eax, 1
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
    ret

; sn_dec: eax → its decimal digits at rdi
sn_dec:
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

; ── fold26, a page at a time ────────────────────────────────────────────────
; sn_rle: rsi = 4096 bytes → sn_pk, eax = bytes (more than 4096: not worth it)
sn_rle:
    push rbx
    push rcx
    push rdx
    push rdi
    push rsi
    mov  edi, sn_pk
    xor  ecx, ecx                        ; at
.l: cmp  ecx, 4096
    jae  .x
    mov  al, [rsi + rcx]
    mov  edx, 1                          ; its run
.r: lea  ebx, [rcx + rdx]
    cmp  ebx, 4096
    jae  .rd
    cmp  edx, 255
    jae  .rd
    cmp  [rsi + rbx], al
    jne  .rd
    inc  edx
    jmp  .r
.rd:cmp  edx, 3
    jb   .lit
    mov  byte [rdi], 0xFF                ; ESC, the byte, how many
    mov  [rdi + 1], al
    mov  [rdi + 2], dl
    add  rdi, 3
    add  ecx, edx
    jmp  .c
.lit:
    cmp  al, 0xFF                        ; a lone 0xFF: ESC FF 01
    jne  .one
    mov  word [rdi], 0xFFFF
    mov  byte [rdi + 2], 1
    add  rdi, 3
    jmp  .n
.one:
    mov  [rdi], al
    inc  rdi
.n: inc  ecx
.c: lea  eax, [rdi - sn_pk]
    cmp  eax, 4096
    jbe  .l
.x: lea  eax, [rdi - sn_pk]
    pop  rsi
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; sn_fold: rsi = a page → the stream: the better of as it is, RLE, delta + RLE
sn_fold:
    push rbx
    push rcx
    push rdi
    push r12
    mov  r12, rsi
    call sn_rle                          ; RLE alone
    mov  ebx, eax
    mov  edi, sn_dl                      ; the deltas
    mov  al, [r12]
    mov  [rdi], al
    mov  ecx, 1
.d: mov  al, [r12 + rcx]
    sub  al, [r12 + rcx - 1]
    mov  [rdi + rcx], al
    inc  ecx
    cmp  ecx, 4096
    jb   .d
    cmp  ebx, 4096                       ; RLE alone is kept in sn_pk if it won;
    jbe  .k1                             ;   else try the deltas
    mov  esi, sn_dl
    call sn_rle
    cmp  eax, 4096
    ja   .raw
    mov  ebx, eax
    mov  ecx, 2
    jmp  .out
.k1:mov  esi, sn_dl                      ; both fit: keep the smaller
    push rbx
    mov  edi, sn_pk + 0x1800             ;   (RLE alone moved aside first)
    mov  esi, sn_pk
    mov  ecx, ebx
    rep  movsb
    mov  esi, sn_dl
    call sn_rle
    pop  rbx
    cmp  eax, ebx
    jae  .rl
    mov  ebx, eax
    mov  ecx, 2
    jmp  .out
.rl:mov  esi, sn_pk + 0x1800
    mov  edi, sn_pk
    mov  ecx, ebx
    rep  movsb
    mov  ecx, 1
    jmp  .out
.raw:
    mov  rsi, r12
    mov  edi, sn_pk
    mov  ecx, 1024
    rep  movsd
    mov  ebx, 4096
    xor  ecx, ecx
.out:
    shl  ecx, 16                         ; the dword: bytes, way
    or   ecx, ebx
    mov  [rel sn_fhd], ecx
    lea  rsi, [rel sn_fhd]
    mov  ecx, 4
    call sn_w
    lea  ecx, [rbx + 3]                  ; the bytes, padded to a dword
    and  ecx, -4
    mov  edi, sn_pk
    add  edi, ebx
    mov  dword [rdi], 0
    mov  esi, sn_pk
    call sn_w
    pop  r12
    pop  rdi
    pop  rcx
    pop  rbx
    ret

; sn_unfold: rdi = the page ← the stream; CF if it doesn't make 4096 bytes
sn_unfold:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rdi
    lea  rdi, [rel sn_fhd]
    mov  ecx, 4
    call sn_r
    pop  rdi
    mov  ebx, [rel sn_fhd]
    movzx edx, bx                        ; bytes
    shr  ebx, 16                         ; way
    cmp  edx, 4096
    ja   .bad
    test ebx, ebx
    jnz  .f
    mov  ecx, 4096                       ; as it is
    call sn_r
    jmp  .ok
.f: push rdi
    mov  edi, sn_pk
    lea  ecx, [rdx + 3]
    and  ecx, -4
    call sn_r
    pop  rdi
    mov  esi, sn_pk                      ; RLE back
    lea  r8, [rsi + rdx]
    xor  ecx, ecx                        ; bytes out
.u: cmp  rsi, r8
    jae  .ue
    lodsb
    cmp  al, 0xFF
    jne  .put
    lodsb                                ; ESC: the byte, how many
    mov  ah, al
    lodsb
    movzx edx, al
    mov  al, ah
.rp:test edx, edx
    jz   .u
    cmp  ecx, 4096
    jae  .bad
    mov  [rdi + rcx], al
    inc  ecx
    dec  edx
    jmp  .rp
.put:
    cmp  ecx, 4096
    jae  .bad
    mov  [rdi + rcx], al
    inc  ecx
    jmp  .u
.ue:cmp  ecx, 4096
    jne  .bad
    cmp  ebx, 2                          ; delta back: a running sum
    jne  .ok
    mov  ecx, 1
.ds:mov  al, [rdi + rcx - 1]
    add  [rdi + rcx], al
    inc  ecx
    cmp  ecx, 4096
    jb   .ds
.ok:clc
    jmp  .x
.bad:
    stc
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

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
    call sn_rfind                        ; where the rider goes: over the old
    mov  eax, [rel sn_rnext]             ;   save if it is the farthest (its old
    cmp  byte [rel sn_rlast], 0          ;   header out first: a save cut off
    je   .at                             ;   half way is never "good"), else
    mov  eax, [rel sn_rlba]              ;   past every rider, the old one
    mov  edi, SN_BUF                     ;   standing until the list says so
    push rax
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    pop  rax
    push rax
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    mov  edx, eax
    pop  rax
    test edx, edx
    jnz  .bad
.at:cmp  eax, SN_RIDEND - 2048           ; the riders' space full: no save
    jb   .in
    lea  rsi, [rel sn_m_space]
    call sub_puts
    jmp  .x
.in:mov  [rel sn_lba0], eax
    lea  rsi, [rel sn_m_go]
    call sub_puts
    call sn_nm
    call sub_puts
    lea  rsi, [rel sn_m_go1]
    call sub_puts
    mov  eax, [rel sn_lba0]
    call sub_putdec
    lea  rsi, [rel sn_m_go2]
    call sub_puts
    mov  dword [rel sn_bad], 0
    mov  dword [rel sn_fill], 0
    mov  eax, [rel sn_lba0]
    inc  eax
    mov  [rel sn_lba], eax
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
.m: call sn_np
    jae  .md
    call sn_pa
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
.p: call sn_np
    jae  .pd
    bt   [rel sn_map], ebx
    jnc  .pn
    call sn_pa                           ; the page itself, folded, in the rider
    call sn_fold
    OVTICK
.pn:inc  ebx
    jmp  .p
.pd:call sn_flush
    cmp  dword [rel sn_bad], 0
    jne  .bad
    ; the header, last
    lea  rdi, [rel sn_st]
    mov  eax, [rel sn_lba]
    sub  eax, [rel sn_lba0]
    dec  eax
    mov  [rel sn_secs], eax
    lea  rsi, [rel sn_tag]
    mov  edx, 16
    call zs_squeeze
    mov  edi, SN_BUF
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    mov  rax, 'ZRSNAP05'
    mov  [SN_BUF], rax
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
    mov  eax, [rel sn_lba0]
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    test eax, eax
    jnz  .bad
    mov  eax, [rel sn_secs]              ; then its line in the rider list
    inc  eax
    shl  eax, 9
    mov  [rel sn_bytes], eax
    call sn_rput
    test eax, eax
    jnz  .nolist
    lea  rsi, [rel sn_m_ok]
    call sub_puts
    mov  eax, [rel sn_npg]
    call sub_putdec
    lea  rsi, [rel sn_m_ok2]
    call sub_puts
    mov  eax, [rel sn_secs]
    shr  eax, 11
    call sub_putdec
    lea  rsi, [rel sn_m_ok3]
    call sub_puts
    jmp  .x
.nolist:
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
    call sn_rfind                        ; the rider; else a save from before
    mov  eax, [rel sn_rlba]              ;   riders, at LBA 115808
    test eax, eax
    jnz  .rd0
    mov  eax, SN_LBA
.rd0:mov [rel sn_lba0], eax
    mov  ecx, 1
    mov  edi, SN_BUF
    call disk_read
    test eax, eax
    jnz  .bad
    mov  byte [rel sn_inl], 1
    mov  rax, 'ZRSNAP05'
    cmp  [SN_BUF], rax
    je   .fmt
    mov  byte [rel sn_inl], 0
    mov  rax, 'ZRSNAP03'
    cmp  [SN_BUF], rax
    jne  .none
    call bk_open
    test eax, eax
    jz   .bad
.fmt:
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
    mov  eax, [rel sn_lba0]
    inc  eax
    mov  [rel sn_lba], eax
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
    cmp  byte [rel gx_hi], 0             ; RAM above 4 GB: the second GB mapped
    je   .nh
    call ft_map
.nh:xor  ebx, ebx
.p: call sn_np
    jae  .pd
    call sn_pa
    mov  rdi, rsi
    bt   [rel sn_map], ebx
    jc   .rd
    mov  ecx, 512                        ; a zero page
    xor  eax, eax
    rep  stosq
    jmp  .pn
.rd:cmp  byte [rel sn_inl], 0           ; in the rider: the page, folded
    je   .rdn
    call sn_unfold
    jnc  .pn
    or   dword [rel sn_bad], 1
    jmp  .pn
.rdn:push rdi                            ; its name from the save, the block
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

; sn_np: CF (jb) while page ebx is the face's: its 528 MB, and the 640 MB
; above 4 GB when it has them. sn_pa: rsi = page ebx's host address
sn_np:
    cmp  ebx, SN_PAGES
    jb   .x
    cmp  byte [rel gx_hi], 0
    je   .n
    cmp  ebx, SN_PAGES + SN_HIPG
    ret
.n: cmp  ebx, ebx                        ; (CF = 0)
.x: ret
sn_pa:
    mov  esi, ebx
    shl  rsi, 12
    add  rsi, TF_GRAM
    cmp  ebx, SN_PAGES
    jb   .x
    add  rsi, GX_HIH - TF_GRAM - (SN_PAGES << 12)
.x: ret

; sn_nm: rsi = the save's rider name: the face's ISO's own (iso <name>:
; <name>.save, iso2: iso2.save), so each ISO keeps its own, else templeos.save
sn_nm:
    lea  rsi, [rel sn_rnm]
    cmp  byte [rsi], 0
    jne  .x
    lea  rsi, [rel sn_rname]
.x: ret

SN_HOLD     equ 0x0E800000               ; 256 KB + 64 KB holding place (above the inner OS's copy)

section .rodata
sn_m_none:   db "[temple] no session to save: start one (moire templeos) first",10,0
sn_m_go:     db "[temple] saving the whole session as the rider ",0
sn_m_go1:    db " (LBA ",0
sn_m_go2:    db " on) ...",10,0
sn_m_ok:     db "[temple] saved: ",0
sn_m_ok2:    db " pages of its RAM, ",0
sn_m_full:   db "[temple] the rider list is full or the stick refused it: the old save stands",10,0
sn_m_ok3:    db " MB; after a reboot, here or in rfos-self: sql open <secret>, moire templeos restore",10,0
sn_rname:    db "templeos.save",0
sn_m_space:  db "[temple] rfOS's own space on this stick (up to 8 GB) is full: nothing saved",10,0
sn_rhead:    db "ISOS on this stick: name, first LBA, bytes",10,0
sn_m_bad:    db "[temple] the stick did not take it (disk error); nothing changed in the session",10,0
sn_m_rgo:    db "[temple] restoring the saved session ...",10,0
sn_m_rok:    db "[temple] restored: moire templeos screen (or live) carries on where it was saved",10,0
sn_m_torn:   db "[temple] the saved session did not check out (tag); not run. Start fresh: moire templeos new",10,0
sn_m_nosql:  db "[temple] its C: is in HDGL-SQL: sql open <secret> first, then restore",10,0
sn_m_other:  db "[temple] that session was saved by another build (identity differs): not restored",10,0
sn_m_test:   db "[temple] test: both pattern pages came back",10,0
sn_m_nosnap: db "[temple] no saved session on this stick",10,0
sn_m_noiso:  db "[temple] restored, but the TempleOS volume could not be read: not run",10,0

sn_map      equ 0x0E710000               ; the page map (39 KB), out of low memory, past the wormhole
                                         ;   (0x0E700000, its bss to about 0x0E708645), below lend (0x0E780000)
                                         ;   (cleared or read before each use)
section .bss
alignb 8
sn_fill:    resd 1
sn_left:    resd 1
sn_lba:     resd 1
sn_bad:     resd 1
sn_npg:     resd 1
sn_secs:    resd 1
section .text
