; ════════════════════════════════════════════════════════════════════════════
; card.asm — a strand of Ω kept in the display card's own memory
;
; Every display card the firmware brought up answers the one window all of
; them share: the VGA window at 0xA0000, four planes of the card's own memory.
; In text mode planes 0/1 hold the screen, plane 2 the font; plane 3 is the
; card's and nobody's, so it holds cells. No card module: the window is the
; card's own description of itself (class 03), the same on every card, and
; every touch goes through the one gate (HWIN/HWOUT/HWLD/HWST).
; A module (LBA CS_LBA, read to CS_BASE on first use), as lend.asm is.
;
; A strand = CS_N records of [cell index (8) | 768-bit Z[φ] cell a,b (2×48) |
; fold count (8)] = 112 B each. Cell 0 = the gate's Ω pair; cell i+1 =
; (a + b, a) mod 2^384. Checked by the inverse (a, b) → (b, a − b), which must
; give the cell before. Nothing that names this machine is in a record.
;
;   card     write a strand into the card, read it back, check it; the
;            fabric join is refused until the admin's ticket for this
;            session's nonce exists (the nonce is never written or sent)
; ════════════════════════════════════════════════════════════════════════════

[bits 64]
%include "card_where.inc"
    org CS_BASE
%include "payload_syms.inc"
%include "hw_macros.inc"

    db 'HDGLCARD'
    dq cs_go

; cs_go: rsi = the line: `share ...` or `card`
cs_go:
    cmp  dword [rsi], 'over'             ; at boot (omega, after ov_init)
    je   ob_boot
    cmp  dword [rsi], 'boot'             ; `overlord boot ...` (ov_cmd)
    je   ob_cmd
    cmp  dword [rsi], 'shar'
    je   sh_cmd
    jmp  cs_cmd

; ── `share`: the idle share, the user's own setting, off until they say ─────
;   share        show it, and where it goes right now
;   share on     permit this machine's idle hardware to be shared
;   share off    take it back (at once)
; While a room uses it, it is that room's (rooms are lived in `world`); when no
; room does, it goes to the globe's generation. At this prompt no room is in
; use, so a permitted share is the globe's. A card strand joins the fabric only
; when the share is permitted, idle, and the admin's ticket says yes.
sh_cmd:
    add  rsi, 5
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  word [rsi], 'on'
    jne  .of
    mov  byte [rel sh_ok], 1
    jmp  .show
.of:cmp  word [rsi], 'of'
    jne  .show
    mov  byte [rel sh_ok], 0
.show:
    lea  rsi, [rel sh_m0]
    call sub_puts
    lea  rsi, [rel sh_moff]
    cmp  byte [rel sh_ok], 0
    je   .p
    lea  rsi, [rel sh_mon]
.p: call sub_puts
    ret
sh_m0:   db "[share] this machine's idle hardware (cores, memory, disk, every device's own engine): ",0
sh_moff: db "not shared (yours alone; `share on` permits it)",10,0
sh_mon:  db "shared by you",10
         db "  now: no room is using it (rooms are lived in `world`), so it goes to the globe's generation",10
         db "  (`share off` takes it back at once; a room you enter has it first)",10,0
sh_ok:   db 0

; ── the hatch at boot (Josef 2026-12-28: "survive reboot with only local
; keyboard able to change it") ──────────────────────────────────────────────
;   overlord boot write   every boot opens the hatch as `overlord write`
;   overlord boot read    every boot opens it as `overlord`
;   overlord boot off     every boot leaves it closed (a fresh burn: off)
;   overlord boot         shows which
; Kept on this stick at LBA OB_LBA ('HDGLOVBT', mode). Only this keyboard
; sets it: ov_cmd refuses `overlord` over the hatch, and so does this. A
; boot that opens it opens it exactly as typed: the halo, the log, and any
; key here closes it and gives the shell back.
OB_LBA      equ 81902                    ; between the instance key (81901)
                                         ;   and the wormhole's claims (81904)
ob_boot:
    lea  rax, [rel tv_step]              ; the hatch's wait does the vantages
    mov  [rel ov_tvp], rax
    mov  eax, 5                          ; from 5 each boot; the counts at 0
    mov  dr0, rax
    xor  eax, eax
    mov  dr1, rax
    mov  dr2, rax
    call ob_rd
    jne  .x
    movzx eax, byte [rel ob_buf + 8]
    test eax, eax
    jz   .x
    cmp  eax, 2
    ja   .x
    dec  eax
    mov  [rel ov_wr], al
    call ov_init
    test eax, eax
    jz   .x
    lea  rsi, [rel ob_m_at]
    call sub_puts
    jmp  ov_serve
.x: ret

ob_rd:                                   ; → ZF set: ob_buf holds a setting
    mov  eax, OB_LBA
    mov  ecx, 1
    lea  rdi, [rel ob_buf]
    call disk_read
    test eax, eax
    jnz  .n
    mov  rax, 'HDGLOVBT'
    cmp  [rel ob_buf], rax
    ret
.n: or   eax, 1                          ; ZF clear
    ret

ob_cmd:
    cmp  byte [rel ov_busy], 0           ; over the hatch: refused
    je   .loc
    lea  rsi, [rel ov_m_remote]
    jmp  sub_puts
.loc:
    add  rsi, 4
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  byte [rsi], 0
    je   .show
    mov  edx, 2
    cmp  dword [rsi], 'writ'
    je   .set
    dec  edx
    cmp  dword [rsi], 'read'
    je   .set
    dec  edx
    cmp  word [rsi], 'of'
    jne  .show
.set:
    lea  rdi, [rel ob_buf]
    xor  eax, eax
    mov  ecx, 512 / 8
    rep  stosq
    mov  rax, 'HDGLOVBT'
    mov  [rel ob_buf], rax
    mov  [rel ob_buf + 8], dl
    mov  eax, OB_LBA
    mov  ecx, 1
    lea  rsi, [rel ob_buf]
    call disk_write
    test eax, eax
    jz   .show
    lea  rsi, [rel ob_m_fail]
    jmp  sub_puts
.show:
    lea  rsi, [rel ob_m0]
    call sub_puts
    xor  edx, edx
    call ob_rd
    jne  .p
    movzx edx, byte [rel ob_buf + 8]
    cmp  edx, 2
    jbe  .p
    xor  edx, edx
.p: lea  rsi, [rel ob_m_off]
    test edx, edx
    jz   .q
    lea  rsi, [rel ob_m_rd]
    cmp  edx, 1
    je   .q
    lea  rsi, [rel ob_m_wr]
.q: call sub_puts
    lea  rsi, [rel ob_m1]
    call sub_puts
    jmp  tv_show

; ── cold compute-overunity: the wait does real work (Josef 2026-12-28) ──────
; Josef's tri-vantage oracle (zchg.org 1072), one odd candidate n per turn of
; the hatch's wait, in registers only:
;   V1 (aether)  n mod 6 is 1 or 5
;   V2 (lambda)  2^(n-1) mod n = 1
;   V0 (phi)     L(n) mod n = 1          (the Lucas number, by its ladder)
; Collapse is all three agreeing. A collapse is checked by strong tests (bases
; the primes to 37: exact below 2^64); a composite that collapsed is the
; prize (as 1099's), and only then is memory touched: it is recorded.
; State lives in registers: DR0 = the next n, DR1 = candidates done, DR2 =
; collapses that were prime, DR3 the strong tests' bases (the debug address
; registers: DR7 keeps every breakpoint off, so they are plain registers to
; this OS; SSE is not enabled outside the faces). GPRs used: rax rcx rdx rsi
; rdi r8-r11 (none the wait keeps), no stack but the calls.
tv_step:
    mov  r8, dr0
    cmp  r8, 5
    jae  .h
    mov  r8d, 5
.h: lea  rax, [r8 + 2]
    mov  dr0, rax
    mov  rax, dr1
    inc  rax
    mov  dr1, rax
    mov  rax, r8                         ; V1
    xor  edx, edx
    mov  ecx, 6
    div  rcx
    cmp  edx, 1
    je   .v2
    cmp  edx, 5
    jne  .r
.v2:mov  r10d, 2                         ; V2
    lea  r11, [r8 - 1]
    call tv_pow
    cmp  r9, 1
    jne  .r
    call tv_lucas                        ; V0
    cmp  rax, 1
    jne  .r
    call tv_mr                           ; collapse: prime, or the prize
    test eax, eax
    jnz  .z
    mov  rax, dr2
    inc  rax
    mov  dr2, rax
.r: ret
.z: mov  eax, [rel tv_np]                ; the one touch of memory
    mov  ecx, eax
    and  ecx, 15
    mov  [rel tv_last + rcx*8], r8
    inc  eax
    mov  [rel tv_np], eax
    ret

; tv_pow: r10^r11 mod r8 → r9 (rax rdx r10 r11)
tv_pow:
    mov  r9d, 1
    mov  rax, r10
    xor  edx, edx
    div  r8
    mov  r10, rdx
.l: test r11, r11
    jz   .x
    test r11b, 1
    jz   .s
    mov  rax, r9
    mul  r10
    div  r8
    mov  r9, rdx
.s: mov  rax, r10
    mul  r10
    div  r8
    mov  r10, rdx
    shr  r11, 1
    jmp  .l
.x: ret

; tv_add: rax = (rax + rcx) mod r8, both below r8
tv_add:
    add  rax, rcx
    jc   .s
    cmp  rax, r8
    jb   .x
.s: sub  rax, r8
.x: ret

; tv_lucas: → rax = L(n) mod n, the Lucas sequence V(1, -1) by its ladder:
; V(2k) = V(k)^2 - 2(-1)^k, V(2k+1) = V(k)V(k+1) - (-1)^k
tv_lucas:
    mov  esi, 2                          ; V(0)
    mov  edi, 1                          ; V(1)
    xor  r11d, r11d                      ; k's parity
    bsr  r10, r8
.b: mov  rax, rsi
    mul  rdi
    div  r8
    mov  rax, rdx
    lea  rcx, [r8 - 1]
    test r11d, r11d
    jz   .t
    mov  ecx, 1
.t: call tv_add
    mov  r9, rax                         ; V(2k+1)
    bt   r8, r10
    jc   .one
    mov  rax, rsi
    mul  rsi
    div  r8
    mov  rax, rdx
    lea  rcx, [r8 - 2]
    test r11d, r11d
    jz   .u
    mov  ecx, 2
.u: call tv_add
    mov  rsi, rax
    mov  rdi, r9
    xor  r11d, r11d
    jmp  .n
.one:
    mov  rax, rdi
    mul  rdi
    div  r8
    mov  rax, rdx
    mov  ecx, 2
    test r11d, r11d
    jz   .w
    lea  rcx, [r8 - 2]
.w: call tv_add
    mov  rdi, rax
    mov  rsi, r9
    mov  r11d, 1
.n: sub  r10, 1
    jnc  .b
    mov  rax, rsi
    ret

; tv_mr: eax = 1 if r8 is composite (strong tests to the bases 2..37 that are
; prime: exact for every n below 2^64); the base mask rides in DR3
tv_mr:
    lea  rdi, [r8 - 1]
    bsf  rcx, rdi
    shr  rdi, cl                         ; d
    mov  rax, (1<<2)|(1<<3)|(1<<5)|(1<<7)|(1<<11)|(1<<13)|(1<<17)|(1<<19)|(1<<23)|(1<<29)|(1<<31)|(1<<37)
    mov  dr3, rax
.a: mov  rsi, dr3
    test rsi, rsi
    jz   .p
    bsf  r10, rsi
    btr  rsi, r10
    mov  dr3, rsi
    cmp  r10, r8
    jae  .a
    mov  r11, rdi
    call tv_pow
    cmp  r9, 1
    je   .a
    lea  rsi, [r8 - 1]
    mov  rcx, rsi
    bsf  rcx, rcx                        ; s
.q: cmp  r9, rsi
    je   .a
    dec  rcx
    jz   .c
    mov  rax, r9
    mul  r9
    div  r8
    mov  r9, rdx
    jmp  .q
.c: mov  eax, 1
    ret
.p: xor  eax, eax
    ret

tv_show:
    lea  rsi, [rel tv_m0]
    call sub_puts
    mov  rax, dr1
    call sub_putdec
    lea  rsi, [rel tv_m1]
    call sub_puts
    mov  rax, dr2
    call sub_putdec
    lea  rsi, [rel tv_m2]
    call sub_puts
    mov  eax, [rel tv_np]
    call sub_putdec
    lea  rsi, [rel tv_m3]
    call sub_puts
    mov  rax, dr0
    call sub_putdec
    lea  rsi, [rel tv_m4]
    call sub_puts
    mov  ecx, [rel tv_np]
    cmp  ecx, 16
    jbe  .k
    mov  ecx, 16
.k: xor  edx, edx
.l: cmp  edx, ecx
    jae  .e
    push rcx
    push rdx
    mov  rax, [rel tv_last + rdx*8]
    call sub_putdec
    mov  al, ' '
    call sub_putc
    pop  rdx
    pop  rcx
    inc  edx
    jmp  .l
.e: mov  al, 10
    jmp  sub_putc

tv_m0:   db "[cold] the hatch's wait, the three vantages (1072): ",0
tv_m1:   db " candidates, ",0
tv_m2:   db " collapses that were prime, ",0
tv_m3:   db " that were composite (the prize); next n ",0
tv_m4:   db 10,"  prizes (the last 16): ",0
align 8
tv_np:   dd 0, 0
tv_last: times 16 dq 0

ob_m0:   db "[overlord] at boot: ",0
ob_m_off: db "closed (only `overlord` here opens it)",0
ob_m_rd: db "opened as `overlord`",0
ob_m_wr: db "opened as `overlord write`",0
ob_m1:   db 10,"  kept on this stick; only this keyboard changes it: overlord boot write | read | off",10,0
ob_m_at: db "[overlord] opened at boot, as this keyboard set it (`overlord boot off` to stop; any key here closes it now)",10,0
ob_m_fail: db "[overlord] the stick did not take the setting; nothing changed",10,0
align 8
ob_buf:  times 512 db 0

CS_N        equ 16
CS_REC      equ 112
CS_WIN      equ 0xA8000                  ; plane 3, upper half of its 64 KB

; cs_add: [rdi] = [rsi] + [rdx], 6 qwords. cs_sub: [rdi] = [rsi] − [rdx].
cs_add:
    push rcx
    push rax
    push rbx
    xor  ebx, ebx
    mov  ecx, 6
    clc
.l: mov  rax, [rsi + rbx*8]
    adc  rax, [rdx + rbx*8]
    mov  [rdi + rbx*8], rax
    inc  ebx
    dec  ecx
    jnz  .l
    pop  rbx
    pop  rax
    pop  rcx
    ret
cs_sub:
    push rcx
    push rax
    push rbx
    xor  ebx, ebx
    mov  ecx, 6
    clc
.l: mov  rax, [rsi + rbx*8]
    sbb  rax, [rdx + rbx*8]
    mov  [rdi + rbx*8], rax
    inc  ebx
    dec  ecx
    jnz  .l
    pop  rbx
    pop  rax
    pop  rcx
    ret

; cs_vga: dx = index port, al = index, ah = value; old value → cs_old[cl]
cs_vga:
    push rax
    HWOUT dx, al
    inc  edx
    push rax
    HWIN al, dx
    movzx ecx, cl
    lea  rbx, [rel cs_old]
    mov  [rbx + rcx], al
    pop  rax
    mov  al, ah
    HWOUT dx, al
    dec  edx
    pop  rax
    ret
; cs_put: dx = index port, al = index, ah = value (no save)
cs_put:
    push rax
    HWOUT dx, al
    inc  edx
    mov  al, ah
    HWOUT dx, al
    dec  edx
    pop  rax
    ret

cs_cmd:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    ; this session's nonce: local only (never written, never sent)
    call hw_rdtsc
    xor  rax, [rel hw_b]
    mov  [rel cs_nonce], rax
    ; build the strand from the gate's Ω pair
    lea  rdi, [rel cs_buf]
    mov  ecx, CS_N * CS_REC / 8
    xor  eax, eax
    rep  stosq
    lea  rdi, [rel cs_buf]
    mov  rax, [rel hw_a]
    mov  [rdi + 8], rax
    mov  rax, [rel hw_b]
    mov  [rdi + 56], rax
    xor  r8d, r8d
.mk: inc  r8d
    cmp  r8d, CS_N
    jae  .wr
    imul eax, r8d, CS_REC
    lea  rdi, [rel cs_buf]
    add  rdi, rax
    mov  [rdi], r8                       ; cell index
    mov  [rdi + 104], r8                 ; fold count
    lea  rsi, [rdi - CS_REC + 8]         ; previous a
    lea  rdx, [rdi - CS_REC + 56]        ; previous b
    push rdi
    add  rdi, 8
    call cs_add                          ; a' = a + b
    pop  rdi
    push rdi
    add  rdi, 56
    mov  rdx, rsi
    mov  rcx, 6
.cp: mov  rax, [rdx]
    mov  [rdi], rax
    add  rdx, 8
    add  rdi, 8
    loop .cp                             ; b' = a
    pop  rdi
    jmp  .mk
.wr: ; plane 3 of the card, only for the length of the copy
    pushfq
    cli
    mov  dx, 0x3C4
    mov  ax, 0x0802                      ; sequencer map mask: plane 3
    mov  cl, 0
    call cs_vga
    mov  ax, 0x0604                      ; memory mode: sequential, no chain-4
    mov  cl, 1
    call cs_vga
    mov  dx, 0x3CE
    mov  ax, 0x0304                      ; read map: plane 3
    mov  cl, 2
    call cs_vga
    mov  ax, 0x0005                      ; mode 0, no odd/even
    mov  cl, 3
    call cs_vga
    mov  ax, 0x0406                      ; window 0xA0000, 64 KB
    mov  cl, 4
    call cs_vga
    xor  ebx, ebx
.w: cmp  ebx, CS_N * CS_REC
    jae  .r0
    lea  rsi, [rel cs_buf]
    mov  r9d, [rsi + rbx]
    HWST 32, [CS_WIN + rbx], r9d
    add  ebx, 4
    jmp  .w
.r0: xor  ebx, ebx
.r: cmp  ebx, CS_N * CS_REC
    jae  .rs
    HWLD 32, r9d, [CS_WIN + rbx]
    lea  rdi, [rel cs_back]
    mov  [rdi + rbx], r9d
    add  ebx, 4
    jmp  .r
.rs: mov  dx, 0x3CE                      ; everything back as it was
    lea  rbx, [rel cs_old]
    mov  al, 6
    mov  ah, [rbx + 4]
    call cs_put
    mov  al, 5
    mov  ah, [rbx + 3]
    call cs_put
    mov  al, 4
    mov  ah, [rbx + 2]
    call cs_put
    mov  dx, 0x3C4
    mov  al, 4
    mov  ah, [rbx + 1]
    call cs_put
    mov  al, 2
    mov  ah, [rbx + 0]
    call cs_put
    popfq
    ; read back identical?
    lea  rsi, [rel cs_buf]
    lea  rdi, [rel cs_back]
    mov  ecx, CS_N * CS_REC
    repe cmpsb
    sete r10b
    ; inverse check on what came back
    xor  r11d, r11d
    mov  r8d, 1
.ck: cmp  r8d, CS_N
    jae  .pr
    imul eax, r8d, CS_REC
    lea  rdi, [rel cs_back]
    add  rdi, rax
    cmp  [rdi + 104], r8
    jne  .nx
    lea  rsi, [rdi + 8]                  ; a − b must be the previous b
    lea  rdx, [rdi + 56]
    push rdi
    lea  rdi, [rel cs_tmp]
    call cs_sub
    pop  rdi
    lea  rsi, [rel cs_tmp]
    push rdi
    lea  rdi, [rdi - CS_REC + 56]
    mov  ecx, 48
    repe cmpsb
    pop  rdi
    jne  .nx
    lea  rsi, [rdi + 56]                 ; b must be the previous a
    push rdi
    lea  rdi, [rdi - CS_REC + 8]
    mov  ecx, 48
    repe cmpsb
    pop  rdi
    jne  .nx
    inc  r11d
.nx: inc  r8d
    jmp  .ck
.pr: lea  rsi, [rel cs_m0]
    call sub_puts
    lea  rsi, [rel cs_mok]
    test r10b, r10b
    jnz  .p1
    lea  rsi, [rel cs_mbad]
.p1: call sub_puts
    lea  rsi, [rel cs_m1]
    call sub_puts
    mov  eax, r11d
    call sub_putdec
    lea  rsi, [rel cs_m2]
    call sub_puts
    ; joining the fabric: the user's share, idle (no room: this prompt), and
    ; the admin's ticket for this session, all three
    lea  rsi, [rel cs_mns]
    cmp  byte [rel sh_ok], 0
    je   .np
    cmp  byte [rel cs_ticket], 0
    jne  .j
    lea  rsi, [rel cs_mno]
.np:
    call sub_puts
    jmp  .out
.j: lea  rsi, [rel cs_myes]
    call sub_puts
.out:
    mov  qword [rel cs_nonce], 0
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

cs_m0:   db "[strand] 16 cells of Omega (768-bit Z[phi]) kept in the display card's own memory (VGA window, plane 3): read back ",0
cs_mok:  db "identical",0
cs_mbad: db "DIFFERENT",0
cs_m1:   db 10,"  inverse check: ",0
cs_m2:   db " of 15 cells give the one before",10,0
cs_mno:  db "  fabric: not joined (shared and idle; the admin's ticket for this session is needed first)",10,0
cs_mns:  db "  fabric: not joined (the idle share is not permitted: `share on`)",10,0
cs_myes: db "  fabric: joined by the admin's ticket",10,0

align 8
cs_nonce:  dq 0
cs_ticket: db 0
cs_old:    times 8 db 0
align 8
cs_tmp:    times 48 db 0
cs_buf:    times CS_N * CS_REC db 0
cs_back:   times CS_N * CS_REC db 0
