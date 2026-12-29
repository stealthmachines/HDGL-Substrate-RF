; ════════════════════════════════════════════════════════════════════════════
; carry.asm — the fabric carries a face's checkpoint (fabric step 2b, gate9s-b)
;
; A piece is one whole checkpoint area (manifold/face_ckpt.asm): its header,
; the face's state, the page map and the pages the map marks. One member
; gives it (`fab give`: its newest whole area), another takes it (`fab take`:
; into its own older area, the header written last, so a cut leaves the other
; area whole). Then the taker runs on from it, and gives the next checkpoint
; back the same way. Every member runs the same build: a piece whose
; Sigma_Omega is not this build's is not taken.
;
; On the wire, over fab's own transport (UDP 4790, cable or face), sealed
; with the fabric's key F as every fab line is:
;     'FBK' + nonce (16) + sealed (kind, id, sector, count, data) + tag (8)
;   kind 'A'  a piece is offered: id, Sigma_Omega
;        'R'  please send: id, first sector, count (at most 32)
;        'D'  here: id, sector, two sectors (1024 bytes)
; Nothing in it names a machine; carry frames are not passed on (each member
; relays fab lines once; a piece goes only between the two that carry it).
; The taker asks for 32 sectors at a time and asks again for what did not
; come; the giver only answers (it keeps nothing about the taker).
;
; A module of its own (LBA CY_LBA, read to CY_BASE on first use by the
; wormhole), as wormhole, lend and keep are: the payload and the wormhole
; hold only the doors.
; ════════════════════════════════════════════════════════════════════════════
[bits 64]
%include "carry_where.inc"
    org CY_BASE
%include "payload_syms.inc"

CK_A0       equ 11657216                 ; face_ckpt.asm's CK_A (SN_RIDEND) and CK_SECS:
CK_N        equ 2560000                  ;   area A, then area B
CK_PG0      equ 2560                     ; page i at CK_PG0 + 8·i
CK_MAP0     equ 2321                     ; the page map's 80 sectors
CK_MAPN     equ 80
CY_RUN      equ 32                       ; sectors asked for at a time (16 frames: the face's queue holds 32)
CY_HD       equ 11                       ; kind 1, id 4, sector 4, count 2

    db 'HDGLCARY'                        ; +0
    dq cy_cmd                            ; +8   rsi = after "fab " → CF = 1 if not ours
    dq cy_rx                             ; +16  rsi, ecx = an 'FBK' frame
    dq cy_tick                           ; +24  from the wormhole's poll

; ── commands ────────────────────────────────────────────────────────────────
cy_cmd:
    mov  eax, [rsi]
    cmp  eax, 'give'
    je   cy_give
    cmp  eax, 'take'
    je   cy_take
    stc
    ret

; cy_heads: both own areas' headers → cy_g[0..1] = generation (0: none whole);
; eax = the newest's index (0 A, 1 B), or -1 if neither is whole
cy_heads:
    push rbx
    xor  ebx, ebx
.l: mov  eax, ebx
    imul eax, eax, CK_N
    add  eax, CK_A0
    mov  ecx, 1
    lea  rdi, [rel cy_hs]
    call disk_read
    and  qword [rel cy_g + rbx * 8], 0
    test eax, eax
    jnz  .n
    lea  rsi, [rel cy_hs]
    call cy_whole
    jc   .n
    mov  rax, [rel cy_hs + 24]
    inc  rax                             ; (a generation 0 counts as there)
    mov  [rel cy_g + rbx * 8], rax
.n: inc  ebx
    cmp  ebx, 2
    jb   .l
    mov  rax, [rel cy_g]
    or   rax, [rel cy_g + 8]
    jz   .none
    xor  eax, eax
    mov  rdx, [rel cy_g + 8]
    cmp  rdx, [rel cy_g]
    jbe  .x
    inc  eax
    jmp  .x
.none:
    or   eax, -1
.x: pop  rbx
    ret

; cy_whole: rsi = a header → CF = 0 when it is a checkpoint of this build
cy_whole:
    mov  rax, 'ZRCKPT01'
    cmp  [rsi], rax
    jne  .n
    mov  rax, [rsi + 8]
    cmp  rax, [ph_sigma]
    jne  .n
    mov  rax, [rsi + 16]
    cmp  rax, [ph_sigma + 8]
    jne  .n
    clc
    ret
.n: stc
    ret

cy_give:
    call cy_heads
    cmp  eax, -1
    je   .none
    imul eax, eax, CK_N
    add  eax, CK_A0
    mov  [rel cy_sb], eax                ; the area given
    call cy_nonce
    mov  eax, [rel cy_n + 4]             ; its id: a random number
    mov  [rel cy_sid], eax
    lea  rsi, [rel cy_m_give]
    call sub_puts
    mov  eax, [rel cy_sid]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    call cy_ann
    clc
    ret
cy_ann:                                  ; the offer: id, Sigma_Omega (again when asked)
    mov  byte [rel cy_pt], 'A'
    mov  eax, [rel cy_sid]
    mov  [rel cy_pt + 1], eax
    mov  rax, [ph_sigma]
    mov  [rel cy_pt + CY_HD], rax
    mov  rax, [ph_sigma + 8]
    mov  [rel cy_pt + CY_HD + 8], rax
    mov  ecx, CY_HD + 16
    jmp  cy_send
cy_give.none:
    lea  rsi, [rel cy_m_none]
    call sub_puts
    clc
    ret

cy_take:
    mov  byte [rel cy_want], 1
    lea  rsi, [rel cy_m_wait]
    call sub_puts
    mov  byte [rel cy_pt], 'Q'           ; a piece already offered is offered again
    mov  ecx, CY_HD
    call cy_send
    clc
    ret

; ── the wire ────────────────────────────────────────────────────────────────
; cy_nonce: a fresh nonce in cy_n (16): random once, then counted
cy_nonce:
    cmp  byte [rel cy_nr], 0
    jne  .c
    call wa_rand
    mov  rax, [wa_r]
    mov  [rel cy_n], rax
    mov  rax, [wa_r + 8]
    mov  [rel cy_n + 8], rax
    mov  byte [rel cy_nr], 1
.c: inc  qword [rel cy_n + 8]
    ret

; cy_ks: rdx = nonce, ecx = bytes → that much of the key's stream in cy_k
cy_ks:
    lea  rax, [rel cy_k]
    mov  [zh_out], rax
    mov  [zh_olen], rcx
    mov  ecx, 16
    lea  rdi, [wa_sec + 64]
    mov  esi, 32
    jmp  zh_phimix

; cy_tagof: rdx = nonce (the sealed bytes follow it), ecx = sealed bytes → rax
cy_tagof:
    lea  rax, [rel cy_t]
    mov  [zh_out], rax
    mov  qword [zh_olen], 8
    add  ecx, 16
    lea  rdi, [wa_sec + 64]
    mov  esi, 32
    call zh_phimix
    mov  rax, [rel cy_t]
    ret

; cy_send: cy_pt, ecx bytes → sealed, to everyone (fab's own transport)
cy_send:
    push rbx
    mov  ebx, ecx
    call cy_nonce
    mov  dword [rel cy_fr], 'FBK'
    mov  rax, [rel cy_n]
    mov  [rel cy_fr + 3], rax
    mov  rax, [rel cy_n + 8]
    mov  [rel cy_fr + 11], rax
    lea  rdx, [rel cy_fr + 3]
    mov  ecx, ebx
    call cy_ks
    xor  ecx, ecx
.x: mov  al, [rel cy_pt + rcx]
    xor  al, [rel cy_k + rcx]
    mov  [rel cy_fr + 19 + rcx], al
    inc  ecx
    cmp  ecx, ebx
    jb   .x
    lea  rdx, [rel cy_fr + 3]
    mov  ecx, ebx
    call cy_tagof
    mov  [rel cy_fr + 19 + rbx], rax
    lea  rsi, [rel cy_fr]
    lea  ecx, [rbx + 27]
    call wf_out
    pop  rbx
    ret

; cy_rx: rsi, ecx = an 'FBK' frame from someone on this network
cy_rx:
    push rbx
    lea  ebx, [rcx - 27]                 ; the sealed bytes
    cmp  ebx, CY_HD
    jb   .x
    cmp  ebx, CY_HD + 1024
    ja   .x
    call wf_on                           ; only a member opens it
    jne  .x
    lea  rdi, [rel cy_fi]                ; kept whole: the key's stream overwrites
    lea  ecx, [rbx + 27]                 ;   nothing of it
    rep  movsb
    lea  rdx, [rel cy_fi + 3]
    mov  ecx, ebx
    call cy_tagof
    cmp  rax, [rel cy_fi + 19 + rbx]
    jne  .x                              ; not the fabric's
    lea  rdx, [rel cy_fi + 3]
    mov  ecx, ebx
    call cy_ks
    xor  ecx, ecx
.d: mov  al, [rel cy_fi + 19 + rcx]
    xor  al, [rel cy_k + rcx]
    mov  [rel cy_in + rcx], al
    inc  ecx
    cmp  ecx, ebx
    jb   .d
    mov  al, [rel cy_in]
    cmp  al, 'R'
    je   .r
    cmp  al, 'D'
    je   .dd
    cmp  al, 'Q'                         ; someone takes: offered again if giving
    jne  .a
    cmp  dword [rel cy_sid], 0
    je   .x
    pop  rbx
    jmp  cy_ann
.a: cmp  al, 'A'
    jne  .x
    cmp  byte [rel cy_want], 1           ; a piece offered: taken if asked for
    jne  .x
    cmp  ebx, CY_HD + 16
    jb   .x
    mov  rax, [rel cy_in + CY_HD]
    cmp  rax, [ph_sigma]
    jne  .other
    mov  rax, [rel cy_in + CY_HD + 8]
    cmp  rax, [ph_sigma + 8]
    jne  .other
    mov  eax, [rel cy_in + 1]
    pop  rbx
    jmp  cy_begin
.other:
    lea  rsi, [rel cy_m_other]
    call sub_puts
    jmp  .x
.r: mov  eax, [rel cy_in + 1]            ; asked for: answered from the given area
    cmp  eax, [rel cy_sid]
    jne  .x
    test eax, eax
    jz   .x
    pop  rbx
    jmp  cy_serve
.dd:cmp  ebx, CY_HD + 1024
    jne  .x
    mov  eax, [rel cy_in + 1]
    cmp  eax, [rel cy_wid]
    jne  .x
    cmp  byte [rel cy_ph], 0
    je   .x
    pop  rbx
    jmp  cy_got
.x: pop  rbx
    ret

; cy_serve: cy_in = 'R' id sector count → those sectors, two to a frame
cy_serve:
    push rbx
    push r12
    push r13
    mov  r12d, [rel cy_in + 5]           ; first sector
    movzx r13d, word [rel cy_in + 9]     ; count
    cmp  r13d, CY_RUN
    ja   .x
    test r13d, r13d
    jz   .x
    cmp  r12d, CK_N - CY_RUN
    ja   .x
    mov  eax, r12d
    add  eax, [rel cy_sb]
    mov  ecx, r13d
    lea  rdi, [rel cy_sbuf]
    call disk_read
    test eax, eax
    jnz  .x
    xor  ebx, ebx                        ; two sectors at a time
.f: mov  byte [rel cy_pt], 'D'
    mov  eax, [rel cy_sid]
    mov  [rel cy_pt + 1], eax
    lea  eax, [r12 + rbx]
    mov  [rel cy_pt + 5], eax
    mov  word [rel cy_pt + 9], 2
    mov  eax, ebx
    shl  eax, 9
    lea  rsi, [rel cy_sbuf]
    add  rsi, rax
    lea  rdi, [rel cy_pt + CY_HD]
    mov  ecx, 1024
    rep  movsb
    mov  ecx, CY_HD + 1024
    call cy_send
    add  ebx, 2
    cmp  ebx, r13d
    jb   .f
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; ── the taker ───────────────────────────────────────────────────────────────
; cy_begin: eax = the piece's id → into this member's older area
cy_begin:
    mov  [rel cy_wid], eax
    mov  byte [rel cy_want], 0
    call cy_heads
    xor  ecx, ecx                        ; the older one (none whole: A)
    cmp  eax, 0
    jne  .t
    inc  ecx
.t: mov  [rel cy_wa], ecx
    imul ecx, ecx, CK_N
    add  ecx, CK_A0
    mov  [rel cy_wb], ecx
    mov  rax, [rel cy_g]                 ; the piece is newer than both
    cmp  rax, [rel cy_g + 8]
    jae  .g
    mov  rax, [rel cy_g + 8]
.g: mov  [rel cy_gmax], rax
    and  dword [rel cy_ws], 0            ; the first run: sectors 0..31
    mov  byte [rel cy_ph], 1
    and  dword [rel cy_pi], 0
    and  dword [rel cy_got_n], 0
    lea  rsi, [rel cy_m_take]
    call sub_puts
    mov  eax, [rel cy_wid]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    mov  dword [rel cy_wn], CY_RUN
    jmp  cy_ask

; cy_ask: ask for the run cy_ws, cy_wn (its frames not here yet)
cy_ask:
    and  dword [rel cy_mask], 0
    call hw_rdtsc
    mov  [rel cy_at], rax
    mov  byte [rel cy_pt], 'R'
    mov  eax, [rel cy_wid]
    mov  [rel cy_pt + 1], eax
    mov  eax, [rel cy_ws]
    mov  [rel cy_pt + 5], eax
    mov  eax, [rel cy_wn]
    mov  [rel cy_pt + 9], ax
    mov  ecx, CY_HD
    jmp  cy_send

; cy_got: cy_in = 'D' id sector data → into the run; the run whole: written
cy_got:
    mov  eax, [rel cy_in + 5]
    sub  eax, [rel cy_ws]
    jb   .x
    cmp  eax, [rel cy_wn]
    jae  .x
    mov  ecx, eax                        ; its frame: bit sector/2
    shr  ecx, 1
    bts  dword [rel cy_mask], ecx
    jc   .x                              ; had it
    shl  eax, 9
    lea  rdi, [rel cy_wbuf]
    add  rdi, rax
    lea  rsi, [rel cy_in + CY_HD]
    mov  ecx, 1024
    rep  movsb
    mov  ecx, [rel cy_wn]
    shr  ecx, 1
    mov  eax, 1
    shl  eax, cl
    dec  eax
    cmp  [rel cy_mask], eax
    jne  .x
    jmp  cy_run_in
.x: ret

; cy_run_in: the run is here → the stick, then the next run
cy_run_in:
    mov  ecx, [rel cy_ws]                ; the map's sectors are kept too
    xor  edx, edx
.m: lea  eax, [rcx + rdx]
    sub  eax, CK_MAP0
    jb   .mn
    cmp  eax, CK_MAPN
    jae  .mn
    shl  eax, 9
    lea  rdi, [rel cy_map]
    add  rdi, rax
    mov  eax, edx
    shl  eax, 9
    lea  rsi, [rel cy_wbuf]
    add  rsi, rax
    push rcx
    mov  ecx, 512
    rep  movsb
    pop  rcx
.mn:inc  edx
    cmp  edx, [rel cy_wn]
    jb   .m
    lea  rsi, [rel cy_wbuf]              ; the header waits for the end
    mov  eax, [rel cy_ws]
    mov  ecx, [rel cy_wn]
    test eax, eax
    jnz  .w
    push rsi
    lea  rdi, [rel cy_hdr]
    mov  ecx, 64
    rep  movsq
    pop  rsi
    mov  rax, 'ZRCKPT01'
    cmp  [rel cy_hdr], rax
    jne  .bad                            ; not a checkpoint: stop
    add  rsi, 512
    mov  eax, 1
    mov  ecx, [rel cy_wn]
    dec  ecx
.w: add  eax, [rel cy_wb]
    call disk_write
    test eax, eax
    jnz  .bad
    mov  eax, [rel cy_wn]
    add  [rel cy_got_n], eax
    ; the next run: the state and the map first, then the marked pages
    mov  eax, [rel cy_ws]
    add  eax, [rel cy_wn]
    cmp  eax, CK_PG0
    jae  .pg
    mov  [rel cy_ws], eax
    mov  dword [rel cy_wn], CY_RUN
    jmp  cy_ask
.pg:mov  ecx, [rel cy_pi]                ; the next marked page, and the ones after
    mov  edx, [rel cy_hdr + 40]          ;   it (at most 4: one run)
.p: cmp  ecx, edx
    jae  cy_done
    bt   [rel cy_map], ecx
    jc   .p1
    inc  ecx
    jmp  .p
.p1:lea  eax, [rcx * 8 + CK_PG0]
    mov  [rel cy_ws], eax
    xor  eax, eax
.p2:inc  ecx
    add  eax, 8
    cmp  eax, CY_RUN
    jae  .p3
    cmp  ecx, edx
    jae  .p3
    bt   [rel cy_map], ecx
    jc   .p2
.p3:mov  [rel cy_wn], eax
    mov  [rel cy_pi], ecx
    jmp  cy_ask
.bad:
    mov  byte [rel cy_ph], 0
    lea  rsi, [rel cy_m_bad]
    jmp  sub_puts

; cy_done: every part is in → the header last (a generation past both of
; this member's own), and keep's page folds for that area forgotten
cy_done:
    mov  rax, [rel cy_gmax]              ; its newest + 1: keep saves generation g to
    test rax, rax                        ;   area g & 1, and this is the other area
    jnz  .g                              ;   (none here: area A, generation 2, so the
    mov  eax, 2                          ;   piece is never generation 0)
.g: mov  [rel cy_hdr + 24], rax
    lea  rsi, [rel cy_hdr]
    mov  eax, [rel cy_wb]
    mov  ecx, 1
    call disk_write
    mov  byte [rel cy_ph], 0
    test eax, eax
    jnz  cy_run_in.bad
    mov  eax, [rel cy_wa]
    mov  byte [ck_hok + rax], 0
    lea  rsi, [rel cy_m_in]
    call sub_puts
    mov  eax, [rel cy_got_n]
    call sub_putdec
    lea  rsi, [rel cy_m_in2]
    jmp  sub_puts

; cy_tick: a run that has not come whole in a while is asked for again; a
; piece run to its last step (keep's ck_done: that checkpoint's generation)
; is given back by itself, once
cy_tick:
    mov  rax, [ck_done]
    test rax, rax
    jz   .t
    cmp  rax, [rel cy_gave]
    je   .t
    mov  [rel cy_gave], rax
    lea  rsi, [rel cy_m_back]
    call sub_puts
    jmp  cy_give
.t: cmp  byte [rel cy_ph], 0
    je   .x
    call hw_rdtsc
    sub  rax, [rel cy_at]
    cmp  rax, 1 << 28                    ; about a tenth of a second
    jb   .x
    jmp  cy_ask
.x: ret

cy_m_give:  db "[fab] giving this machine's newest checkpoint, piece ",0
cy_m_none:  db "[fab] no whole checkpoint of this build here to give",10,0
cy_m_wait:  db "[fab] taking the next piece offered (the giver types fab give)",10,0
cy_m_take:  db "[fab] taking piece ",0
cy_m_other: db "[fab] a piece of another build: not taken",10,0
cy_m_bad:   db "[fab] the piece did not come whole: stopped (the other area is as it was)",10,0
cy_m_in:    db "[fab] the piece is in: ",0
cy_m_in2:   db " sectors, header last. To run it: quit, then moire templeos keep resume",10,0
cy_m_back:  db "[fab] the piece reached its last step: given back (the giver types fab take)",10,0

    align 64
cy_end:
    absolute CY_BASE + CY_SECTORS * 512
cy_hs:     resb 512
cy_hdr:    resb 512
cy_g:      resq 2
cy_gmax:   resq 1
cy_gave:   resq 1
cy_n:      resq 2
cy_t:      resq 1
cy_at:     resq 1
cy_sid:    resd 1
cy_sb:     resd 1
cy_wid:    resd 1
cy_wa:     resd 1
cy_wb:     resd 1
cy_ws:     resd 1
cy_wn:     resd 1
cy_pi:     resd 1
cy_mask:   resd 1
cy_got_n:  resd 1
cy_nr:     resb 1
cy_want:   resb 1
cy_ph:     resb 1
    alignb 64
cy_pt:     resb CY_HD + 1040
cy_in:     resb CY_HD + 1040
cy_fr:     resb CY_HD + 1080
cy_fi:     resb CY_HD + 1080
cy_k:      resb CY_HD + 1040
cy_map:    resb CK_MAPN * 512
cy_wbuf:   resb CY_RUN * 512
cy_sbuf:   resb CY_RUN * 512
