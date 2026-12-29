; face_ckpt.asm — a stepped face keeps itself (Josef 12-29: "1 minute
; stand-alone deduplicated checkpointing which do not depend on you. If it
; crashes, it MUST SUPPORT RESUME").
;
; Every minute of a stepped face's run (gateless, both, self; with its RAM
; above 4 GB), between two of its shares, rfOS writes it to the stick:
;   its state (as moire save keeps it), then of its RAM only the pages that
;   changed since that area was last written (a 64-bit fold of each page
;   kept in memory: the same fold, the page is not written again; an all-zero
;   page is never written, its bit in the page map says so).
; Two areas, A and B, in turn, at the far end of rfOS's own space (past every
; rider): an area's header is cleared first and written last, so a cut (power,
; crash) half way leaves the other area, one minute older, whole.
; At boot rfOS looks at both: the newest whole one, made by this same build
; (Sigma_Omega), comes back by itself and the face runs on (`moire templeos`
; typed for it). Scroll Lock stops it as always; `moire templeos keep off`
; stops the checkpoints and forgets them, `keep on` starts them again.
;
;   area      sector 0     'ZRCKPT01', Sigma_Omega, generation, sizes, names
;             1..          state: manifold's face state, the face pages
;                          (0x0CB0000), the stepper's record, the faces' high
;                          bss, the page map; each at a fixed place
;             CK_PG..      page i at CK_PG + 8·i, as it is (4 KB)
CK_SECS     equ 2560000                  ; one area: 1.22 GB
CK_A        equ SN_RIDEND                ; LBA 11,657,216: the far end of rfOS's space, past the riders
CK_S_SNAP   equ 1                        ; 512 sectors (256 KB)
CK_S_VX     equ 513                      ; 256 (SN_VXLEN, 128 KB)
CK_S_GX     equ 769                      ; 16 (SN_GXLEN, 8 KB)
CK_S_HIB    equ 785                      ; 1536 (768 KB)
CK_S_MAP    equ 2321                     ; 80 (40 KB)
CK_PG       equ 2560
CK_HA       equ 0x52400000               ; page folds, area A (315,392 × 8 = 2.4 MB),
CK_HB       equ 0x52680000               ;   area B: in the second GB, past the field
CK_HEND     equ 0x52900000
CK_NONE     equ 0x6E6F6E65206B6E6F       ; a fold no page has: "not written yet"
CK_K        equ 0x9E3779B97F4A7C15
CK_MS       equ 60000                    ; a checkpoint a minute
ck_fit1     equ 1 / ((mf_snap1 - mf_snap0) <= 512 * 512)   ; (each piece fits its place)
ck_fit2     equ 1 / (MF_HIL <= 1536 * 512)
ck_fit3     equ 1 / (SN_MAPB <= 80 * 512)
ck_fit4     equ 1 / (CK_PG + 8 * (SN_PAGES + SN_HIPG) <= CK_SECS)
ck_fit5     equ 1 / (CK_HB + 8 * (SN_PAGES + SN_HIPG) <= CK_HEND)


section .text

; ck_ram: CF = 0 when the firmware says RAM covers CK_HA .. GX_HIH + GX_HISZ
ck_ram:
    push rcx
    push rsi
    push rdi
    mov  esi, 0x500
    mov  ecx, 32
.e: cmp  dword [rsi + 16], 1
    jne  .n
    mov  rax, [rsi]
    cmp  rax, CK_HA
    ja   .n
    add  rax, [rsi + 8]
    mov  edi, GX_HIH + GX_HISZ
    cmp  rax, rdi
    jae  .y
.n: add  esi, 24
    loop .e
    stc
    jmp  .x
.y: clc
.x: pop  rdi
    pop  rsi
    pop  rcx
    ret

; ck_safe: CF = 0 when no other partition on the stick reaches the checkpoint
; areas (do no harm: a stick that also carries a FAT/exFAT/NTFS partition, or a
; GPT one, is never written past rfOS's own). One sector read.
ck_safe:
    push rax
    push rcx
    push rdi
    push rsi
    xor  eax, eax
    mov  ecx, 1
    mov  edi, SN_BUF + 0x30400
    call disk_read
    test eax, eax
    jnz  .no
    cmp  word [SN_BUF + 0x30400 + 510], 0xAA55
    jne  .ok                             ; no table: the stick is rfOS's alone
    mov  esi, SN_BUF + 0x30400 + 446
    mov  ecx, 4
.e: mov  al, [rsi + 4]
    test al, al
    jz   .n
    cmp  al, 0xDA                        ; rfOS's own
    je   .n
    cmp  al, 0xEE                        ; GPT: its partitions are not read here
    je   .no
    mov  eax, [rsi + 8]                  ; [start, start + length) against
    cmp  eax, SN_REND                    ;   [CK_A, SN_REND): ends are exclusive
    jae  .n
    add  eax, [rsi + 12]
    jc   .no
    cmp  eax, CK_A
    ja   .no
.n: add  esi, 16
    loop .e
.ok:call ck_riders                       ; and no rider reaches them
    jc   .no
    clc
    jmp  .x
.no:stc
.x: pop  rsi
    pop  rdi
    pop  rcx
    pop  rax
    ret

; ck_riders: CF = 0 when every rider in the list (LBA 4190208: "name first-LBA
; bytes" lines) ends below CK_A (Rafael 12-29: read it before using the range)
ck_riders:
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    mov  eax, TF_IX_LBA
    mov  ecx, 8
    mov  edi, SN_BUF + 0x31000
    call disk_read
    test eax, eax
    jnz  .no
    mov  byte [SN_BUF + 0x31000 + 4095], 0
    mov  esi, SN_BUF + 0x31000
.ln:mov  al, [rsi]                       ; past the name
    test al, al
    jz   .ok
    inc  rsi
    cmp  al, 10
    je   .ln
    cmp  al, ' '
    jne  .ln
    movzx eax, byte [rsi]
    sub  eax, '0'
    cmp  eax, 9
    ja   .sk
    call num128                          ; first LBA
    mov  rdi, rax
    call num128                          ; bytes
    add  rax, 511
    shr  rax, 9
    add  rax, rdi
    cmp  rax, CK_A
    ja   .no
.sk:mov  al, [rsi]                       ; to the next line
    test al, al
    jz   .ok
    inc  rsi
    cmp  al, 10
    jne  .sk
    jmp  .ln
.ok:clc
    jmp  .x
.no:stc
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; ck_fold: rsi = a page → rax = its fold, rdx = 0 when it is all zero
ck_fold:
    push rcx
    push r8
    push r9
    mov  rax, 0x243F6A8885A308D3
    mov  r8, CK_K
    xor  edx, edx
    xor  ecx, ecx
.l: mov  r9, [rsi + rcx*8]
    or   rdx, r9
    xor  rax, r9
    imul rax, r8
    rol  rax, 23
    inc  ecx
    cmp  ecx, 512
    jb   .l
    pop  r9
    pop  r8
    pop  rcx
    ret

; ck_area: eax = 0 or 1 → ck_base, ck_ht
ck_area:
    mov  ecx, eax
    imul eax, eax, CK_SECS
    add  eax, CK_A
    mov  [rel ck_base], eax
    mov  eax, CK_HA
    test ecx, ecx
    jz   .a
    mov  eax, CK_HB
.a: mov  [rel ck_ht], rax
    ret

; ck_wr: rsi = data, ecx = bytes, eax = sector in the area → the stick
ck_wr:
    push rbx
    push rdi
    push r12
    mov  ebx, eax
    add  ebx, [rel ck_base]
    mov  r12d, ecx
.l: test r12d, r12d
    jz   .x
    mov  ecx, SN_BUFSEC * 512
    cmp  r12d, ecx
    jae  .c
    mov  ecx, r12d
    push rcx                             ; the last piece: its sector's tail zero
    mov  edi, SN_BUF
    push rcx
    mov  ecx, SN_BUFSEC * 512 / 8
    xor  eax, eax
    rep  stosq
    pop  rcx
    pop  rcx
.c: sub  r12d, ecx
    mov  edi, SN_BUF
    push rcx
    rep  movsb
    pop  rcx
    push rsi
    add  ecx, 511
    shr  ecx, 9
    mov  eax, ebx
    add  ebx, ecx
    mov  esi, SN_BUF
    call disk_write
    pop  rsi
    test eax, eax
    jz   .l
    mov  byte [rel ck_bad], 1
.x: pop  r12
    pop  rdi
    pop  rbx
    ret

; ck_rd: rdi = destination, ecx = bytes, eax = sector in the area ← the stick
ck_rd:
    push rbx
    push rsi
    push r12
    mov  ebx, eax
    add  ebx, [rel ck_base]
    mov  r12d, ecx
.l: test r12d, r12d
    jz   .x
    mov  ecx, SN_BUFSEC * 512
    cmp  r12d, ecx
    jae  .c
    mov  ecx, r12d
.c: sub  r12d, ecx
    push rcx
    push rdi
    add  ecx, 511
    shr  ecx, 9
    mov  eax, ebx
    add  ebx, ecx
    mov  edi, SN_BUF
    call disk_read
    pop  rdi
    pop  rcx
    test eax, eax
    jz   .ok
    mov  byte [rel ck_bad], 1
.ok:mov  esi, SN_BUF
    rep  movsb
    jmp  .l
.x: pop  r12
    pop  rsi
    pop  rbx
    ret

; ck_flush: the run of changed pages (in SN_BUF) → their places; their folds kept
ck_flush:
    mov  ecx, [rel ck_bn]
    test ecx, ecx
    jz   .x
    push rsi
    push rdi
    mov  eax, [rel ck_bs]
    shl  eax, 3
    add  eax, CK_PG
    add  eax, [rel ck_base]
    shl  ecx, 3
    mov  esi, SN_BUF
    call disk_write
    test eax, eax
    jz   .k
    mov  byte [rel ck_bad], 1
    jmp  .z
.k: mov  ecx, [rel ck_bn]                ; written: the area holds these folds now
    add  [rel ck_wrote], ecx
    mov  eax, [rel ck_bs]
    mov  rdi, [rel ck_ht]
    lea  rdi, [rdi + rax*8]
    lea  rsi, [rel ck_bh]
    rep  movsq
.z: mov  dword [rel ck_bn], 0
    pop  rdi
    pop  rsi
.x: ret

; ck_tick: in the face's loop, between shares. Due: a checkpoint.
ck_tick:
    cmp  dword [rel fs_body + FB_BACK], FB_GX
    jne  .x
    cmp  byte [rel gx_hi], 0
    je   .x
    cmp  byte [rel ck_off], 0
    jne  .x
    mov  rax, [rel ck_lim]               ; a piece's end: the last checkpoint, then stop
    test rax, rax
    jz   .t0
    cmp  [rel gx_count], rax
    jb   .t0
    mov  qword [rel ck_lim], 0
    mov  qword [rel ck_next], -1         ; no minute checkpoint after the last one
    call ck_save
    mov  rax, [rel ck_gen]               ; the piece is done: its generation, for the
    mov  [rel ck_done], rax              ;   carrier to give back
    mov  byte [rel gx_stop], 5
    lea  rsi, [rel ck_m_lim]
    call sub_puts
    mov  rax, [rel ck_gen]
    call sub_putdec
    mov  al, 10
    jmp  sub_putc
.t0:    rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  rcx, [rel ck_next]
    test rcx, rcx
    jz   .arm
    cmp  rax, rcx
    jb   .x
    call ck_save
.arm:
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  rcx, [rel hz_tscms]
    test rcx, rcx
    jnz  .t
    mov  ecx, 3000000                    ; (not measured: 3 GHz)
.t: imul rcx, rcx, CK_MS
    add  rax, rcx
    mov  [rel ck_next], rax
.x: ret

; ck_save: the face to the area after the last whole one
ck_save:
    push rbx
    push rsi
    push rdi
    push r12
    call ck_ram
    jc   .x
    call ck_safe
    jnc  .sf
    mov  byte [rel ck_off], 1            ; another partition there: never written
    lea  rsi, [rel ck_m_part]
    call sub_puts
    jmp  .x
.sf:mov  byte [rel ck_bad], 0
    mov  dword [rel ck_wrote], 0
    mov  dword [rel ck_bn], 0
    mov  r12, [rel ck_gen]
    inc  r12                             ; this generation
    mov  eax, r12d
    and  eax, 1
    push rax
    call ck_area
    pop  rax
    cmp  byte [rel ck_hok + rax], 0      ; its folds not known: every page anew
    jne  .h
    mov  byte [rel ck_hok + rax], 1
    mov  rdi, [rel ck_ht]
    mov  ecx, SN_PAGES + SN_HIPG
    mov  rax, CK_NONE
    rep  stosq
.h: cmp  byte [rel td_loaded], 0         ; its C: up to date in its table
    je   .c0
    call td_flush
.c0:mov  edi, SN_BUF                     ; the header out first
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    mov  eax, [rel ck_base]
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    test eax, eax
    jnz  .bad
    lea  rsi, [rel mf_snap0]             ; its state
    mov  ecx, mf_snap1 - mf_snap0
    mov  eax, CK_S_SNAP
    call ck_wr
    mov  esi, SN_VXB
    mov  ecx, SN_VXLEN
    mov  eax, CK_S_VX
    call ck_wr
    mov  esi, GX_AREA
    mov  ecx, SN_GXLEN
    mov  eax, CK_S_GX
    call ck_wr
    mov  esi, MF_HIB
    mov  ecx, MF_HIL
    mov  eax, CK_S_HIB
    call ck_wr
    OVTICK
    lea  rdi, [rel sn_map]               ; its pages: what changed
    mov  ecx, SN_MAPB / 4
    xor  eax, eax
    rep  stosd
    xor  ebx, ebx
.p: call sn_np
    jae  .pd
    call sn_pa
    call ck_fold
    test rdx, rdx
    jz   .pz                             ; all zero: only its bit (clear)
    bts  [rel sn_map], ebx
    mov  rdi, [rel ck_ht]
    cmp  [rdi + rbx*8], rax
    je   .pz                             ; the area has it already
    mov  ecx, [rel ck_bn]                ; into the run (a new run if not next)
    test ecx, ecx
    jz   .r0
    mov  edx, [rel ck_bs]
    add  edx, ecx
    cmp  edx, ebx
    jne  .rf
    cmp  ecx, SN_BUFSEC / 8
    jb   .ra
.rf:push rax
    push rsi
    call ck_flush
    pop  rsi
    pop  rax
    OVTICK
.r0:mov  [rel ck_bs], ebx
    xor  ecx, ecx
.ra:lea  rdi, [rel ck_bh]
    mov  [rdi + rcx*8], rax
    mov  edi, ecx
    shl  edi, 12
    add  edi, SN_BUF
    push rcx
    mov  ecx, 512
    rep  movsq
    pop  rcx
    inc  ecx
    mov  [rel ck_bn], ecx
    jmp  .pn
.pz:mov  ecx, [rel ck_bn]                ; a page not written ends the run
    test ecx, ecx
    jz   .pn
    call ck_flush
.pn:inc  ebx
    jmp  .p
.pd:call ck_flush
    lea  rsi, [rel sn_map]
    mov  ecx, SN_MAPB
    mov  eax, CK_S_MAP
    call ck_wr
    cmp  byte [rel ck_bad], 0
    jne  .bad
    mov  edi, SN_BUF                     ; the header, last
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    mov  rax, 'ZRCKPT01'
    mov  [SN_BUF], rax
    lea  rsi, [rel ph_sigma]
    mov  edi, SN_BUF + 8
    mov  ecx, 16
    rep  movsb
    mov  [SN_BUF + 24], r12
    mov  dword [SN_BUF + 32], mf_snap1 - mf_snap0
    mov  dword [SN_BUF + 36], MF_HIL
    mov  dword [SN_BUF + 40], SN_PAGES + SN_HIPG
    mov  eax, [rel ck_wrote]
    mov  [SN_BUF + 44], eax
    mov  rax, [rel ck_lim]               ; a piece's goal (keep steps N): it travels
    mov  [SN_BUF + 48], rax              ;   with the checkpoint (fab give / take)
    call sn_nm
    mov  edi, SN_BUF + 64
    mov  ecx, 31
.nm:lodsb
    stosb
    test al, al
    jz   .nm1
    loop .nm
.nm1:
    lea  rsi, [rel td_name]
    mov  edi, SN_BUF + 96
    mov  ecx, 32
    rep  movsb
    mov  eax, [rel ck_base]
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    test eax, eax
    jnz  .bad
    mov  [rel ck_gen], r12               ; whole
    jmp  .x
.bad:                                    ; this area is not whole: its folds
    mov  eax, r12d                       ;   no longer say what it holds
    and  eax, 1
    mov  byte [rel ck_hok + rax], 0
.x: pop  r12
    pop  rdi
    pop  rsi
    pop  rbx
    ret

; ck_hdr: rsi = an area's header → CF = 0 when whole and this build's, rax = generation
ck_hdr:
    push rcx
    push rdi
    push rsi
    mov  rax, 'ZRCKPT01'
    cmp  [rsi], rax
    jne  .n
    add  rsi, 8
    lea  rdi, [rel ph_sigma]
    mov  ecx, 16
    repe cmpsb
    jne  .n
    mov  rsi, [rsp]
    cmp  dword [rsi + 32], mf_snap1 - mf_snap0
    jne  .n
    cmp  dword [rsi + 36], MF_HIL
    jne  .n
    cmp  dword [rsi + 40], SN_PAGES + SN_HIPG
    jne  .n
    mov  rax, [rsi + 24]
    clc
    jmp  .x
.n: stc
.x: pop  rsi
    pop  rdi
    pop  rcx
    ret

; ck_boot: at boot (after the hatch is readied): the newest whole checkpoint
; of this build comes back and runs on.
ck_boot:
    push rbx
    push rsi
    push rdi
    push r8
    push r12
    push qword [rel ck_lim]              ; a goal typed before (keep steps N, then
                                         ;   keep resume): kept if the piece has none
    call ck_ram
    jc   .x
    cmp  byte [rel ph_have], 0
    jne  .id
    call ph_identity
.id:mov  eax, CK_A                       ; both headers
    mov  ecx, 1
    mov  edi, SN_BUF + 0x30000
    call disk_read
    test eax, eax
    jnz  .x
    mov  eax, CK_A + CK_SECS
    mov  ecx, 1
    mov  edi, SN_BUF + 0x30200
    call disk_read
    test eax, eax
    jnz  .x
    xor  r12, r12                        ; the newer whole one
    mov  ebx, -1
    mov  esi, SN_BUF + 0x30000
    call ck_hdr
    jc   .b
    mov  r12, rax
    xor  ebx, ebx
.b: mov  esi, SN_BUF + 0x30200
    call ck_hdr
    jc   .c
    cmp  ebx, -1
    je   .bb
    cmp  rax, r12
    jbe  .c
.bb:mov  r12, rax
    mov  ebx, 1
.c: cmp  ebx, -1
    je   .x
    lea  rsi, [rel ck_m_go]
    call sub_puts
    mov  esi, ebx
    shl  esi, 9
    add  esi, SN_BUF + 0x30000 + 64
    call sub_puts
    lea  rsi, [rel ck_m_go2]
    call sub_puts
    mov  rax, r12
    call sub_putdec
    lea  rsi, [rel ck_m_go3]
    call sub_puts
    mov  esi, ebx                        ; its C:'s name
    shl  esi, 9
    add  esi, SN_BUF + 0x30000 + 96
    lea  rdi, [rel td_name]
    mov  ecx, 32
    rep  movsb
    mov  eax, ebx
    call ck_area
    call ft_map                          ; the second GB: the folds and its RAM
    test eax, eax
    jz   .x
    mov  byte [rel ck_bad], 0
    lea  rdi, [rel mf_snap0]             ; its state, in place
    mov  ecx, mf_snap1 - mf_snap0
    mov  eax, CK_S_SNAP
    call ck_rd
    mov  edi, SN_VXB
    mov  ecx, SN_VXLEN
    mov  eax, CK_S_VX
    call ck_rd
    mov  edi, GX_AREA
    mov  ecx, SN_GXLEN
    mov  eax, CK_S_GX
    call ck_rd
    mov  edi, MF_HIB
    mov  ecx, MF_HIL
    mov  eax, CK_S_HIB
    call ck_rd
    lea  rdi, [rel sn_map]
    mov  ecx, SN_MAPB
    mov  eax, CK_S_MAP
    call ck_rd
    mov  [rel ck_gen], r12
    mov  dword [rel ck_off], 0
    mov  qword [rel ck_next], 0
    cmp  byte [rel ck_bad], 0
    jne  .torn
    mov  byte [rel gx_hi], 1
    ; its pages: runs of kept ones read at once, the zero ones cleared
    xor  ebx, ebx
.p: call sn_np
    jae  .pd
    bt   [rel sn_map], ebx
    jc   .r
    call sn_pa
    mov  rdi, rsi
    mov  ecx, 512
    xor  eax, eax
    rep  stosq
    mov  rdi, [rel ck_ht]                ; (its fold: what the area's slot holds
    mov  rax, CK_NONE                    ;   is not known)
    mov  [rdi + rbx*8], rax
    inc  ebx
    jmp  .p
.r: mov  ecx, 1                          ; the run: as long as the bits go on
.rl:cmp  ecx, SN_BUFSEC / 8
    jae  .rr
    lea  eax, [rbx + rcx]
    push rbx
    mov  ebx, eax
    call sn_np
    pop  rbx
    jae  .rr
    bt   [rel sn_map], eax
    jnc  .rr
    inc  ecx
    jmp  .rl
.rr:push rcx
    mov  eax, ebx
    shl  eax, 3
    add  eax, CK_PG
    add  eax, [rel ck_base]
    shl  ecx, 3
    mov  edi, SN_BUF
    call disk_read
    pop  rcx
    test eax, eax
    jz   .rc
    mov  byte [rel ck_bad], 1
.rc:mov  r8d, SN_BUF
.rp:push rcx
    call sn_pa
    mov  rdi, rsi
    mov  rsi, r8
    mov  ecx, 512
    rep  movsq
    mov  r8, rsi
    sub  rsi, 4096
    call ck_fold                         ; the area holds exactly this page
    mov  rdi, [rel ck_ht]
    mov  [rdi + rbx*8], rax
    pop  rcx
    inc  ebx
    loop .rp
    OVTICK
    jmp  .p
.pd:cmp  byte [rel ck_bad], 0
    jne  .torn
    mov  eax, [rel ck_base]              ; its goal, if it is a piece (keep steps N):
    mov  ecx, 1                          ;   from its header again (the state just
    mov  edi, SN_BUF                     ;   read put back the variables it had)
    call disk_read
    test eax, eax
    jnz  .torn
    mov  rax, [SN_BUF + 48]
    test rax, rax
    jnz  .gl
    mov  rax, [rsp]
.gl:mov  [rel ck_lim], rax
    mov  qword [rel ck_done], 0
    mov  eax, [rel ck_base]              ; this area's folds known, the other's not
    cmp  eax, CK_A
    sete al
    xor  al, 1
    movzx eax, al
    mov  byte [rel ck_hok + rax], 1
    xor  eax, 1
    mov  byte [rel ck_hok + rax], 0
    mov  byte [rel vx_on], 0             ; as moire templeos restore leaves it
    mov  byte [rel vx_launched], 0
    mov  byte [rel td_loaded], 0
    call td_load
    call tf_load_inner
    mov  byte [rel tf_iso_ok], 0
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jz   .noiso
    mov  byte [rel vx_alive], 1          ; a kept face: `moire templeos` runs it on
    mov  dword [rel fs_body + FB_STATE], 0
    lea  rsi, [rel ck_m_ok]
    call sub_puts
    mov  rax, [rel sub_keysrc]           ; and the line is typed for it
    mov  [rel ck_kold], rax
    mov  dword [rel ck_kq], 0
    lea  rax, [rel ck_keys]
    mov  [rel sub_keysrc], rax
    jmp  .x
.noiso:
    mov  byte [rel vx_alive], 0
    lea  rsi, [rel sn_m_noiso]
    call sub_puts
    jmp  .x
.torn:
    mov  byte [rel vx_alive], 0
    lea  rsi, [rel ck_m_torn]
    call sub_puts
.x: pop  rax
    pop  r12
    pop  r8
    pop  rdi
    pop  rsi
    pop  rbx
    ret

; ck_keys: the console's key source while `moire templeos` is typed at boot
ck_keys:
    mov  eax, [rel ck_kq]
    cmp  eax, ck_kl - ck_kk
    jae  .done
    inc  dword [rel ck_kq]
    push rsi
    lea  rsi, [rel ck_kk]
    movzx eax, byte [rsi + rax]
    pop  rsi
    ret
.done:
    mov  rax, [rel ck_kold]              ; typed: the key source it had
    mov  [rel sub_keysrc], rax
    test rax, rax
    jz   .z
    jmp  rax
.z: xor  eax, eax
    ret

; ck_cmd: `moire templeos keep on|off` (rsi past "keep")
ck_cmd:
    cmp  byte [rsi], ' '
    jne  .s
    inc  rsi
.s: cmp  dword [rsi], 'resu'             ; keep resume: the newest whole checkpoint
    je   ck_boot                         ;   back now, no restart (one fab take)
    cmp  dword [rsi], 'step'             ; keep steps N: stop at step N, kept
    jne  .s1
    add  rsi, 4                          ; "steps N" or "step N"
    cmp  byte [rsi], 's'
    jne  .s2
    inc  rsi
.s2:cmp  byte [rsi], ' '
    jne  .s3
    inc  rsi
.s3:call num128
    mov  [rel ck_lim], rax
    lea  rsi, [rel ck_m_lim2]
    call sub_puts
    mov  rax, [rel ck_lim]
    call sub_putdec
    mov  al, 10
    jmp  sub_putc
.s1:cmp  word [rsi], 'of'
    jne  .on
    mov  byte [rel ck_off], 1
    mov  byte [rel ck_hok], 0
    mov  byte [rel ck_hok + 1], 0
    call ck_ram
    jc   .o1
    call ck_safe
    jc   .o1
    mov  edi, SN_BUF                     ; both headers cleared: nothing resumes
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    mov  eax, CK_A
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
    mov  eax, CK_A + CK_SECS
    mov  ecx, 1
    mov  esi, SN_BUF
    call disk_write
.o1:lea  rsi, [rel ck_m_off]
    jmp  sub_puts
.on:mov  byte [rel ck_off], 0
    mov  qword [rel ck_next], 0
    lea  rsi, [rel ck_m_on]
    call sub_puts
    mov  rax, [rel ck_gen]
    call sub_putdec
    mov  al, 10
    jmp  sub_putc

; `moire templeos` and Enter, as set-1 keys (each pressed and let go)
ck_kk:      db 0x32,0xB2, 0x18,0x98, 0x17,0x97, 0x13,0x93, 0x12,0x92, 0x39,0xB9
            db 0x14,0x94, 0x12,0x92, 0x32,0xB2, 0x19,0x99, 0x26,0xA6, 0x12,0x92
            db 0x18,0x98, 0x1F,0x9F, 0x1C,0x9C
ck_kl:
ck_m_go:    db "[keep] the face kept itself: ",0
ck_m_go2:   db ", checkpoint ",0
ck_m_go3:   db ", comes back",10,0
ck_m_ok:    db "[keep] back as it was; it runs on (Scroll Lock stops it; moire templeos keep off forgets it)",10,0
ck_m_part:  db "[keep] another partition reaches the checkpoint areas on this stick: no checkpoints",10,0
ck_m_lim:   db "[keep] the piece's last step: kept and stopped, checkpoint ",0
ck_m_lim2:  db "[keep] the face stops, kept, at step ",0
ck_m_torn:  db "[keep] the checkpoint could not be read whole: not run",10,0
ck_m_off:   db "[keep] off: no checkpoints, and the kept ones forgotten (keep on starts them again)",10,0
ck_m_on:    db "[keep] on: a checkpoint a minute while a stepped face runs; the last whole one: ",0
