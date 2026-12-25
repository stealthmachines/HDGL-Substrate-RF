; ════════════════════════════════════════════════════════════════════════════
; wormhole.asm: rfOS online by itself, and the ark's terminal on it
;
;   wormhole     the network cable brought up (an address, the way out), then
;                every line typed goes to the ark relay and its answers come
;                back; `quit` returns to the shell
;   send <name>  (in the wormhole) a rider on this stick into the ark's file
;                drop, 64 bytes a frame, each answered before the next
;                (the admin's wormhole only); dls there lists the ark's drop
;   fetch <name> (in the wormhole) a file in the ark's drop onto this stick as
;                a rider past all the others, and its line in the rider list
;
; What travels is what ark-telnet's wormhole.c sends: "WH1", this machine's
; X25519 public key, then a sealed say frame, as one hdgl:// datagram to the
; relay; answers are sealed with the same pair's key. With the admin key on
; the stick (LBA WM_KEYLBA, put there by its owner) the relay knows the admin.
;
; Plainly: digital all the way. The internet only carries IP, so the sealed
; frame rides in the smallest envelope it takes: Ethernet, IPv4, UDP, with
; DHCP and ARP to learn the address and the way out. All of it is written
; here; nothing is borrowed. No TCP, no DNS.
;
; Nothing outward names the computer: the card's own address is replaced by a
; random one for this session, and DHCP is given no host name.
;
; A module of its own (LBA WM_LBA, read to WM_BASE on first use): low memory
; is full. It calls the payload's functions at the addresses of the same
; build (build/payload_syms.inc, from the payload's map).
; ════════════════════════════════════════════════════════════════════════════
[bits 64]
%include "wormhole_where.inc"
%include "lend_where.inc"
    org WM_BASE
%include "payload_syms.inc"
%include "hw_macros.inc"

WM_RELAY_IP   equ 0x71C47E87             ; 135.126.196.113, as it sits in memory
WM_RELAY_PORT equ 4790
%ifndef WM_NTEST
%define WM_NTEST 0
%endif

    db 'HDGLWORM'                        ; +0
    dq wm_open                           ; +8
    dq wm_line                           ; +16

; ── open ────────────────────────────────────────────────────────────────────
wm_open:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    lea  rdi, [rel wm_bss]               ; a fresh start each time
    mov  ecx, wm_bss_end - wm_bss
    xor  eax, eax
    rep  stosb
    cmp  byte [ld_on], 0                 ; an adapter lent to a Linux face, and
    je   .wire                           ;   online: over that (strands/lend.asm)
    call [LD_BASE + LD_UP]
    test al, al
    jz   .wait
    mov  byte [rel w_via], 1
    call wm_clock
    call wm_keys
    jmp  .go
.wait:
    lea  rsi, [rel m_notyet]
    call sub_puts
    jmp  .x
.wire:
    cmp  byte [ov_up], 0
    jne  .up
    call ov_init
    test eax, eax
    jnz  .up
    lea  rsi, [rel m_nocard]
    call sub_puts
    jmp  .x
.up:call wm_clock
    call wm_keys
    call wm_card
    jc   .x
    call wm_dhcp
    jc   .x
    call wm_gw
    jc   .x
.go:
    ; the shell is the ark's from here: every line, and the wait for keys
    lea  rax, [rel m_prompt]
    mov  [sub_prompt], rax
    mov  rax, [sub_keysrc]
    mov  [rel w_oldkeys], rax
    lea  rax, [rel wm_wait]
    mov  [sub_keysrc], rax
    mov  byte [wm_on], 1
    lea  rsi, [rel m_open]
    call sub_puts
    mov  eax, [rel w_me]
    call sub_puthex32
    lea  rsi, [rel m_open2]
    call sub_puts
    lea  rsi, [rel m_look]
    call wm_say
.x: pop  rbp
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── a line typed: rsi ───────────────────────────────────────────────────────
wm_line:
    push rbx
.s: cmp  byte [rsi], ' '
    jne  .g
    inc  rsi
    jmp  .s
.g: cmp  byte [rsi], 0
    je   .x
    cmp  dword [rsi], 'quit'
    je   .q
    cmp  dword [rsi], 'exit'
    jne  .send
.q: cmp  byte [rsi + 4], 0
    je   .bye
    cmp  dword [rsi], 'send'             ; send <rider>: into the ark's drop
    jne  .f
    cmp  byte [rsi + 4], ' '
    jne  .send
    add  rsi, 5
    call wm_send
    jmp  .x
.f: cmp  dword [rsi], 'fetc'             ; fetch <name>: from the ark's drop
    jne  .send
    cmp  word [rsi + 4], 'h '
    jne  .send
    add  rsi, 6
    call wm_fetch
    jmp  .x
.send:
    xor  ecx, ecx
.l: cmp  byte [rsi + rcx], 0
    je   .ld
    inc  ecx
    jmp  .l
.ld:cmp  ecx, SAY_MAX - 24
    jbe  .ok
    cmp  dword [rsi], 'clau'             ; a long line to claude: in pieces, each
    jne  .lg                             ;   "claude " and up to 190 of its words,
    cmp  dword [rsi + 3], 'ude '         ;   one frame each, in order
    jne  .lg
    add  rsi, 7
.pc:lea  rdi, [rel w_piece]
    mov  dword [rdi], 'clau'
    mov  dword [rdi + 3], 'ude '
    add  rdi, 7
    mov  ecx, 190
.pm:lodsb
    test al, al
    jz   .pz
    stosb
    loop .pm
    jmp  .pe
.pz:dec  rsi
.pe:mov  byte [rdi], 0
    push rsi
    lea  rsi, [rel w_piece]
    call wm_say
    pop  rsi
    cmp  byte [rsi], 0
    jne  .pc
    jmp  .x
.lg:lea  rsi, [rel m_long]
    call sub_puts
    jmp  .x
.ok:call wm_say
.x: pop  rbx
    ret
.bye:
    lea  rsi, [rel m_drop]
    call wm_say
    mov  byte [wm_on], 0
    mov  qword [sub_prompt], 0
    mov  rax, [rel w_oldkeys]
    mov  [sub_keysrc], rax
    xor  eax, eax                        ; the session's key goes with it
    lea  rdi, [say_key]
    mov  ecx, 8
    rep  stosd
    mov  byte [say_ready], 0             ; `say` finds its own key again
    lea  rsi, [rel m_bye]
    call sub_puts
    jmp  .x

; ── send <name>: a rider into the ark's file drop ───────────────────────────
WD_IX       equ 4190208                  ; the stick's rider list
wm_send:
    push rbx
    push r12
    push r13
    push r14
    push r15
.sk:cmp  byte [rsi], ' '
    jne  .nm
    inc  rsi
    jmp  .sk
.nm:mov  r12, rsi                        ; the name, r15d long
    xor  r15d, r15d
.nl0:
    cmp  byte [rsi + r15], ' '
    jbe  .nld
    inc  r15d
    jmp  .nl0
.nld:
    test r15d, r15d
    jz   .use
    cmp  r15d, 40
    ja   .long
    mov  eax, WD_IX
    mov  ecx, 8
    lea  rdi, [rel w_list]
    call disk_read
    test eax, eax
    jnz  .fail
    mov  byte [rel w_list + 4095], 0
    lea  rsi, [rel w_list]
.nl:lodsb                                ; its line "<name> <lba> <bytes>"
    test al, al
    jz   .nf
    cmp  al, 10
    jne  .nl
    xor  ecx, ecx
.c: cmp  ecx, r15d
    jae  .e
    mov  al, [r12 + rcx]
    cmp  al, [rsi + rcx]
    jne  .nl
    inc  ecx
    jmp  .c
.e: cmp  byte [rsi + rcx], ' '
    jne  .nl
    lea  rsi, [rsi + rcx + 1]
    call num128                          ; first LBA, 128 bits
    mov  r13, rax
    mov  [rel w_lhi], rdx
    call wm_num
    mov  r14, rax                        ; bytes
    xor  ebx, ebx                        ; how far
    mov  qword [rel w_dack], -1
.ch:cmp  rbx, r14
    jae  .done
    test ebx, 4095
    jnz  .hv
    mov  rax, rbx                        ; the next 4 KB of it
    shr  rax, 9
    mov  rdx, [rel w_lhi]
    add  rax, r13
    adc  rdx, 0
    mov  ecx, 8
    lea  rdi, [rel w_blk]
    call disk_read128
    test eax, eax
    jnz  .fail
    test rbx, rbx
    jz   .hv
    mov  al, '.'                         ; a dot each 4 KB
    call sub_putc
.hv:lea  rdi, [rel w_piece]              ; "dput <name> <at> <hex>"
    mov  dword [rdi], 'dput'
    mov  byte [rdi + 4], ' '
    add  rdi, 5
    mov  rsi, r12
    mov  ecx, r15d
    rep  movsb
    mov  byte [rdi], ' '
    inc  rdi
    mov  rax, rbx
    call wm_dec
    mov  byte [rdi], ' '
    inc  rdi
    mov  rcx, r14                        ; 64 bytes, or what is left
    sub  rcx, rbx
    cmp  rcx, 64
    jbe  .n
    mov  ecx, 64
.n: mov  [rel w_sn], ecx
    mov  esi, ebx
    and  esi, 4095
    lea  rsi, [rel w_blk + rsi]
.hx:lodsb
    mov  ah, al
    shr  al, 4
    call .dg
    mov  al, ah
    and  al, 15
    call .dg
    loop .hx
    mov  byte [rdi], 0
    mov  eax, [rel w_sn]                 ; the answer it waits for: the end
    add  rax, rbx
    mov  [rel w_want], rax
    mov  dword [rel w_try], 8
.try:
    push rbx                             ; (the ark's answers come in through
    push r12                             ;   wm_poll, which keeps no register)
    push r13
    push r14
    push r15
    lea  rsi, [rel w_piece]
    call wm_say
    call wm_now
    add  rax, 800
    mov  [rel w_until], rax
.w: call wm_poll
    mov  rax, [rel w_dack]
    cmp  rax, [rel w_want]
    je   .ok
    call wm_now
    cmp  rax, [rel w_until]
    jb   .w
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    dec  dword [rel w_try]
    jnz  .try
    lea  rsi, [rel m_snoans]
    call sub_puts
    jmp  .x
.ok:pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    mov  rbx, [rel w_want]
    jmp  .ch
.dg:add  al, '0'
    cmp  al, '9'
    jbe  .dp
    add  al, 'a' - '0' - 10
.dp:stosb
    ret
.done:
    lea  rsi, [rel m_sent]
    call sub_puts
    mov  rax, r14
    call sub_putdec
    lea  rsi, [rel m_sent2]
    call sub_puts
    jmp  .x
.use:
    lea  rsi, [rel m_suse]
    call sub_puts
    jmp  .x
.long:
    lea  rsi, [rel m_slong]
    call sub_puts
    jmp  .x
.nf:lea  rsi, [rel m_snf]
    call sub_puts
    jmp  .x
.fail:
    lea  rsi, [rel m_sfail]
    call sub_puts
.x: lea  rsi, [rel m_prompt]
    call sub_puts
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── fetch <name>: a file of the ark's drop onto the stick as a rider ────────
wm_fetch:
    push rbx
    push r12
    push r13
    push r14
    push r15
.sk:cmp  byte [rsi], ' '
    jne  .nm
    inc  rsi
    jmp  .sk
.nm:mov  r12, rsi
    xor  r15d, r15d
.n0:cmp  byte [rsi + r15], ' '
    jbe  .n1
    inc  r15d
    jmp  .n0
.n1:test r15d, r15d
    jz   .use
    cmp  r15d, 40
    ja   .long
    mov  eax, WD_IX                      ; the list: where riders end, and the
    mov  ecx, 8                          ;   name not already there
    lea  rdi, [rel w_list]
    call disk_read
    test eax, eax
    jnz  .fail
    mov  byte [rel w_list + 4095], 0
    mov  r13d, 4194304                   ; the first rider's place (2 GB)
    cmp  dword [rel w_list], 'ISOS'
    jne  .fresh
    lea  rsi, [rel w_list]
.nl:lodsb
    test al, al
    jz   .ld
    cmp  al, 10
    jne  .nl
    cmp  byte [rsi], ' '
    jbe  .nl
    xor  ecx, ecx                        ; this name?
.c: cmp  ecx, r15d
    jae  .ce
    mov  al, [r12 + rcx]
    cmp  al, [rsi + rcx]
    jne  .sk2
    inc  ecx
    jmp  .c
.ce:cmp  byte [rsi + rcx], ' '
    je   .have
.sk2:lodsb                               ; past its name
    cmp  al, ' '
    ja   .sk2
    jb   .nl0
    call wm_num                          ; its end, 1 MB aligned: the next place
    mov  rdx, rax
    call wm_num
    add  rax, 511
    shr  rax, 9
    add  rax, rdx
    add  rax, 2047
    and  rax, -2048
    cmp  rax, r13
    jbe  .nl0
    mov  r13, rax
.nl0:dec rsi
    jmp  .nl
.ld:jmp  .go
.fresh:
    lea  rdi, [rel w_list]               ; no list yet: its first line
    lea  rsi, [rel m_ixhead]
.fh:lodsb
    stosb
    test al, al
    jnz  .fh
.go:xor  ebx, ebx                        ; how far
    mov  qword [rel w_gtot], -1
    lea  rdi, [rel w_blk]
    xor  eax, eax
    mov  ecx, 512
    rep  stosq
.ch:cmp  rbx, [rel w_gtot]
    jae  .done
    lea  rdi, [rel w_piece]              ; "dget <name> <at> 64"
    mov  dword [rdi], 'dget'
    mov  byte [rdi + 4], ' '
    add  rdi, 5
    mov  rsi, r12
    mov  ecx, r15d
    rep  movsb
    mov  byte [rdi], ' '
    inc  rdi
    mov  rax, rbx
    call wm_dec
    mov  dword [rdi], ' 64'
    mov  qword [rel w_goff], -1
    mov  byte [rel w_gerr], 0
    mov  dword [rel w_try], 8
.try:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  [rel w_want], rbx
    lea  rsi, [rel w_piece]
    call wm_say
    call wm_now
    add  rax, 800
    mov  [rel w_until], rax
.w: call wm_poll
    cmp  byte [rel w_gerr], 0
    jne  .gone
    mov  rax, [rel w_goff]
    cmp  rax, [rel w_want]
    je   .ok
    call wm_now
    cmp  rax, [rel w_until]
    jb   .w
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    dec  dword [rel w_try]
    jnz  .try
    lea  rsi, [rel m_snoans]
    call sub_puts
    jmp  .x
.gone:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    jmp  .x
.ok:pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    cmp  qword [rel w_gtot], 0
    je   .done
    mov  eax, [rel w_gn]
    test eax, eax
    jz   .done
    add  rbx, rax
    test ebx, 4095                       ; 4 KB full, or the end: to the stick
    jz   .wr
    cmp  rbx, [rel w_gtot]
    jb   .ch
.wr:lea  rax, [rbx - 1]
    shr  rax, 12
    shl  rax, 3
    add  rax, r13
    mov  ecx, 8
    lea  rsi, [rel w_blk]
    call disk_write
    test eax, eax
    jnz  .fail
    lea  rdi, [rel w_blk]
    xor  eax, eax
    mov  ecx, 512
    rep  stosq
    mov  al, '.'
    call sub_putc
    jmp  .ch
.done:
    cmp  qword [rel w_gtot], 0           ; an empty file: nothing to keep
    jle  .x
    lea  rdi, [rel w_list]               ; its line at the list's end
    xor  eax, eax
    mov  ecx, 4000
    repne scasb
    jne  .full
    dec  rdi
    cmp  byte [rdi - 1], 10
    je   .ap
    mov  byte [rdi], 10
    inc  rdi
.ap:lea  rax, [rdi + 120]
    lea  rdx, [rel w_list + 4000]
    cmp  rax, rdx
    ja   .full
    mov  rsi, r12
    mov  ecx, r15d
    rep  movsb
    mov  byte [rdi], ' '
    inc  rdi
    mov  rax, r13
    call wm_dec
    mov  byte [rdi], ' '
    inc  rdi
    mov  rax, [rel w_gtot]
    call wm_dec
    mov  word [rdi], 10
    mov  eax, WD_IX
    mov  ecx, 8
    lea  rsi, [rel w_list]
    call disk_write
    test eax, eax
    jnz  .fail
    lea  rsi, [rel m_got]
    call sub_puts
    mov  rax, [rel w_gtot]
    call sub_putdec
    lea  rsi, [rel m_got2]
    call sub_puts
    mov  rax, r13
    call sub_putdec
    mov  al, 10
    call sub_putc
    jmp  .x
.have:
    lea  rsi, [rel m_fhave]
    call sub_puts
    jmp  .x
.full:
    lea  rsi, [rel m_ffull]
    call sub_puts
    jmp  .x
.use:
    lea  rsi, [rel m_fuse]
    call sub_puts
    jmp  .x
.long:
    lea  rsi, [rel m_slong]
    call sub_puts
    jmp  .x
.fail:
    lea  rsi, [rel m_sfail]
    call sub_puts
.x: lea  rsi, [rel m_prompt]
    call sub_puts
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; wm_num: rsi = digits → rax, rsi past them and one space
wm_num:
    xor  eax, eax
.l: movzx edx, byte [rsi]
    sub  edx, '0'
    cmp  edx, 9
    ja   .x
    imul rax, rax, 10
    add  rax, rdx
    inc  rsi
    jmp  .l
.x: cmp  byte [rsi], ' '
    jne  .r
    inc  rsi
.r: ret

; wm_dec: rax → its digits at rdi (rdi past them)
wm_dec:
    push rbx
    push rcx
    push rdx
    mov  ebx, 10
    xor  ecx, ecx
.d: xor  edx, edx
    div  rbx
    push rdx
    inc  ecx
    test rax, rax
    jnz  .d
.p: pop  rax
    add  al, '0'
    stosb
    loop .p
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── while the shell waits for a key: what came in, and the way kept open ────
; (the runtime calls this for each look at the keyboard) → al = a key or 0
wm_wait:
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
    push rbp
    call wm_poll
    inc  dword [rel w_turn]
    test byte [rel w_turn], 63
    jnz  .k
    call wm_now
    mov  rbx, rax
    sub  rax, [rel w_last]
    cmp  rax, 20000                      ; 20 s quiet: the way back kept open
    jb   .r
    mov  [rel w_last], rbx
    call wm_ka
.r: cmp  qword [rel w_renew], 0          ; the address asked for again at half
    je   .k                              ;   of its time, then every minute
    cmp  rbx, [rel w_renew]
    jb   .k
    lea  rax, [rbx + 60000]
    mov  [rel w_renew], rax
    mov  byte [rel w_dst], 3
    mov  al, 3
    call wm_dsend
.k: pop  rbp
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
    mov  rax, [rel w_oldkeys]
    test rax, rax
    jz   .n
    jmp  rax
.n: xor  eax, eax
    ret

; ── time: milliseconds ──────────────────────────────────────────────────────
wm_clock:                                ; TSC ticks in a ms, by the timer chip
    call wm_tsc
    mov  rbx, rax
    mov  ecx, 50
    call xh_delay_ms
    call wm_tsc
    sub  rax, rbx
    xor  edx, edx
    mov  ecx, 50
    div  rcx
    or   rax, 1
    mov  [rel w_tms], rax
    ret
wm_tsc:
    push rdx
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    pop  rdx
    ret
wm_now:
    push rdx
    call wm_tsc
    xor  edx, edx
    div  qword [rel w_tms]
    pop  rdx
    ret

; ── the card: a session address, promiscuous (we look at the address
;    ourselves), the link awake ─────────────────────────────────────────────
wm_card:
    push rbx
    lea  rdi, [rel w_rnd]                ; random bytes: timing, mixed
    mov  ecx, 64
.r: call hw_rdtsc
    stosd
    push rcx
    mov  ecx, 200
.j: HWIN al, 0x61
    loop .j
    pop  rcx
    loop .r
    lea  rdi, [rel w_rnd]
    mov  esi, 128
    lea  rdx, [rel w_rnd + 128]
    mov  ecx, 128
    lea  rax, [rel w_rnd2]
    mov  [zh_out], rax
    mov  qword [zh_olen], 32
    call zh_phimix
    mov  eax, [rel w_rnd2]
    and  eax, 0xFFFFFFFE                 ; one machine's, given locally
    or   eax, 2
    mov  [rel w_mac], eax
    mov  ax, [rel w_rnd2 + 4]
    mov  [rel w_mac + 4], ax
    mov  eax, [rel w_rnd2 + 8]
    mov  [rel w_xid], eax
    mov  eax, [rel w_rnd2 + 12]          ; our port, 49152 and up
    or   ax, 0xC000
    mov  [rel w_port], ax
    mov  rbx, [ov_mmio]
    HWST 8, [rbx + 0x50], 0xC0           ; its address, unlocked, set, locked
    movzx ecx, word [rel w_mac + 4]
    HWST 32, [rbx + 4], ecx
    mov  ecx, [rel w_mac]
    HWST 32, [rbx], ecx
    HWST 8, [rbx + 0x50], 0
    HWRMW or, 32, [rbx + 0x44], 0x0F
    call ov_arm_rx
%if WM_NTEST == 0
    mov  ecx, 0                          ; the line woken if it was left asleep
    call ov_mdio_r
    test eax, 0x0800
    jz   .aw
    mov  ecx, 0
    mov  edx, 0x1200
    call ov_mdio_w
.aw:lea  rsi, [rel m_link]
    call sub_puts
    call wm_now
    lea  rbp, [rax + 8000]
.l: HWLDZX 8, eax, [rbx + 0x6C]          ; PHY status: link
    test al, 2
    jnz  .ok
    call wm_now
    cmp  rax, rbp
    jb   .l
    lea  rsi, [rel m_nolink]
    call sub_puts
    stc
    pop  rbx
    ret
%endif
.ok:clc
    pop  rbx
    ret

; ── an address ──────────────────────────────────────────────────────────────
wm_dhcp:
    lea  rsi, [rel m_ask]
    call sub_puts
    mov  r12d, 5                         ; five asks, 3 s each
.a: mov  byte [rel w_dst], 1             ; waiting for an offer
    mov  al, 1
    call wm_dsend
    call wm_now
    lea  rbp, [rax + 3000]
.w: call wm_poll
    cmp  byte [rel w_dst], 2
    jne  .n
    mov  byte [rel w_dst], 3             ; offered: ask for it
    mov  al, 3
    call wm_dsend
.n: cmp  byte [rel w_dst], 4
    je   .got
    call wm_now
    cmp  rax, rbp
    jb   .w
    dec  r12d
    jnz  .a
    lea  rsi, [rel m_noaddr]
    call sub_puts
    stc
    ret
.got:
    lea  rsi, [rel m_addr]
    call sub_puts
    mov  eax, [rel w_ip]
    call wm_putip
    lea  rsi, [rel m_gate]
    call sub_puts
    mov  eax, [rel w_gwip]
    call wm_putip
    mov  al, 10
    call sub_putc
    clc
    ret

wm_putip:                                ; eax = address as it sits in memory
    push rbx
    push r12
    mov  ebx, eax
    mov  r12d, 4
.l: movzx eax, bl
    call sub_putdec
    shr  ebx, 8
    dec  r12d
    jz   .x
    mov  al, '.'
    call sub_putc
    jmp  .l
.x: pop  r12
    pop  rbx
    ret

; wm_dsend: al = 1 discover, 3 request (first, or again while we hold one)
wm_dsend:
    push rbx
    push r12
    mov  bl, al
    lea  rdi, [rel w_pkt]
    xor  eax, eax
    mov  ecx, 300 / 4
    rep  stosd
    lea  rdi, [rel w_pkt]
    mov  dword [rdi], 0x00060101         ; a request, Ethernet, 6-byte address
    mov  eax, [rel w_xid]
    mov  [rdi + 4], eax
    mov  word [rdi + 10], 0x0080         ; answer by broadcast
    mov  eax, [rel w_mac]
    mov  [rdi + 28], eax
    mov  ax, [rel w_mac + 4]
    mov  [rdi + 32], ax
    mov  dword [rdi + 236], 0x63538263   ; the options' mark
    lea  r12, [rdi + 240]
    mov  word [r12], 0x0135              ; 53: what this is
    mov  [r12 + 2], bl
    add  r12, 3
    cmp  bl, 3
    jne  .opt
    cmp  dword [rel w_ip], 0             ; asked again: the address we hold
    je   .first
    mov  eax, [rel w_ip]
    mov  [rdi + 12], eax
    jmp  .opt
.first:
    mov  word [r12], 0x0432              ; 50: the address offered
    mov  eax, [rel w_offer]
    mov  [r12 + 2], eax
    mov  word [r12 + 6], 0x0436          ; 54: by whom
    mov  eax, [rel w_server]
    mov  [r12 + 8], eax
    add  r12, 12
.opt:
    mov  dword [r12], 0x03010237         ; 55: the mask and the gateway, please
    mov  byte [r12 + 4], 0xFF
    lea  rsi, [rel w_pkt]
    mov  ecx, 300
    mov  eax, -1                         ; to everyone
    mov  edx, (68 << 16) | 67
    lea  rdi, [rel w_all]
    call wm_udp
    pop  r12
    pop  rbx
    ret

; ── the way out: the gateway's (or the relay's own) Ethernet address ────────
wm_gw:
    mov  eax, [rel w_rip]
    mov  edx, [rel w_ip]
    xor  edx, eax
    test edx, [rel w_mask]
    jz   .on                             ; on this same wire
    mov  eax, [rel w_gwip]
.on:mov  [rel w_hop], eax
    test eax, eax
    jz   .no
    mov  r12d, 6
.a: call wm_arpq
    call wm_now
    lea  rbp, [rax + 1000]
.w: call wm_poll
    cmp  byte [rel w_hopok], 0
    jne  .y
    call wm_now
    cmp  rax, rbp
    jb   .w
    dec  r12d
    jnz  .a
.no:lea  rsi, [rel m_nogw]
    call sub_puts
    stc
    ret
.y: clc
    ret

wm_arpq:                                 ; who has w_hop?
    mov  dx, 0x0100
    mov  eax, [rel w_hop]
    lea  rsi, [rel w_none]
    lea  rdi, [rel w_all]
; wm_arp: dx = 1 ask / 2 answer (swapped), eax = their address, rsi = their
; Ethernet address in the body, rdi = where the frame goes
wm_arp:
    push rbx
    mov  ebx, OV_TXB
    mov  ecx, [rdi]
    mov  [rbx], ecx
    mov  cx, [rdi + 4]
    mov  [rbx + 4], cx
    mov  ecx, [rel w_mac]
    mov  [rbx + 6], ecx
    mov  [rbx + 22], ecx
    mov  cx, [rel w_mac + 4]
    mov  [rbx + 10], cx
    mov  [rbx + 26], cx
    mov  word [rbx + 12], 0x0608
    mov  dword [rbx + 14], 0x00080100    ; Ethernet, IPv4
    mov  word [rbx + 18], 0x0406
    mov  [rbx + 20], dx
    mov  ecx, [rel w_ip]
    mov  [rbx + 28], ecx
    mov  ecx, [rsi]
    mov  [rbx + 32], ecx
    mov  cx, [rsi + 4]
    mov  [rbx + 36], cx
    mov  [rbx + 38], eax
    push rdi
    lea  rdi, [rbx + 42]
    xor  eax, eax
    mov  ecx, 18
    rep  stosb
    pop  rdi
    mov  ecx, 60
    call ov_send
    pop  rbx
    ret

; ── one datagram: rsi = what, ecx = bytes, eax = to, edx = from port << 16 |
;    to port, rdi = the Ethernet address it goes to ───────────────────────────
wm_udp:
    push rbx
    push r12
    mov  ebx, OV_TXB
    mov  r12d, ecx
    mov  r8d, [rdi]
    mov  [rbx], r8d
    mov  r8w, [rdi + 4]
    mov  [rbx + 4], r8w
    mov  r8d, [rel w_mac]
    mov  [rbx + 6], r8d
    mov  r8w, [rel w_mac + 4]
    mov  [rbx + 10], r8w
    mov  word [rbx + 12], 0x0008
    mov  word [rbx + 14], 0x0045
    lea  r8d, [rcx + 28]
    rol  r8w, 8
    mov  [rbx + 16], r8w
    inc  word [rel w_ipid]
    mov  r8w, [rel w_ipid]
    mov  [rbx + 18], r8w
    mov  word [rbx + 20], 0x0040         ; not to be cut up
    mov  word [rbx + 22], 0x1140         ; 64 hops, UDP
    mov  word [rbx + 24], 0
    mov  r8d, [rel w_ip]
    mov  [rbx + 26], r8d
    mov  [rbx + 30], eax
    mov  eax, edx
    shr  eax, 16
    rol  ax, 8
    mov  [rbx + 34], ax
    rol  dx, 8
    mov  [rbx + 36], dx
    lea  r8d, [rcx + 8]
    rol  r8w, 8
    mov  [rbx + 38], r8w
    mov  word [rbx + 40], 0
    lea  rdi, [rbx + 42]
    rep  movsb
    mov  byte [rdi], 0                   ; (an odd last byte is summed with 0)
    push rbx
    lea  rsi, [rbx + 14]
    mov  ecx, 20
    xor  eax, eax
    call wm_sum
    mov  [rbx + 24], ax
    lea  rsi, [rbx + 26]                 ; UDP's: both addresses, 17, its length
    lea  ecx, [r12 + 16]
    movzx eax, word [rbx + 38]
    add  eax, 0x1100
    call wm_sum
    test ax, ax
    jnz  .c
    dec  ax
.c: mov  [rbx + 40], ax
    pop  rbx
    lea  ecx, [r12 + 42]
    cmp  ecx, 60
    jae  .s
    lea  rdi, [rbx + rcx]
    push rcx
    neg  ecx
    add  ecx, 60
    xor  eax, eax
    rep  stosb
    pop  rcx
.s: call ov_send
    pop  r12
    pop  rbx
    ret

wm_sum:                                  ; rsi, ecx bytes, eax = so far → ax = ~sum
    inc  ecx
    shr  ecx, 1
.l: movzx r8d, word [rsi]
    add  eax, r8d
    add  rsi, 2
    dec  ecx
    jnz  .l
.f: mov  ecx, eax
    shr  ecx, 16
    jz   .d
    and  eax, 0xFFFF
    add  eax, ecx
    jmp  .f
.d: not  eax
    ret

; ── what comes in: one frame, if there is one ───────────────────────────────
wm_poll:
    cmp  byte [rel w_via], 0
    je   .w
.v: lea  rdi, [rel w_vbuf]
    call [LD_BASE + LD_RECV]
    test ecx, ecx
    jz   .x
    lea  rsi, [rel w_vbuf]
    call wm_answer
    jmp  .v
.w: call ov_rx_take
    test eax, eax
    jz   .x
    mov  ebx, OV_RXB
    mov  ecx, [ov_rxlen]
    cmp  ecx, 46
    jb   .x
    cmp  ecx, 1518
    ja   .x
    mov  eax, [rbx]                      ; to us, or to everyone
    mov  dx, [rbx + 4]
    cmp  eax, [rel w_mac]
    jne  .all
    cmp  dx, [rel w_mac + 4]
    je   .us
.all:
    and  eax, [rbx + 2]
    cmp  eax, -1
    jne  .x
.us:cmp  word [rbx + 12], 0x0608
    je   .arp
    cmp  word [rbx + 12], 0x0008
    je   .ip
.x: ret
.arp:
    cmp  dword [rbx + 14], 0x00080100
    jne  .x
    cmp  word [rbx + 18], 0x0406
    jne  .x
    cmp  word [rbx + 20], 0x0200
    je   .arpr
    cmp  word [rbx + 20], 0x0100         ; asked for us: answered
    jne  .x
    mov  eax, [rel w_ip]
    test eax, eax
    jz   .x
    cmp  [rbx + 38], eax
    jne  .x
    mov  eax, [rbx + 28]
    lea  rsi, [rbx + 22]
    mov  rdi, rsi
    mov  dx, 0x0200
    jmp  wm_arp
.arpr:
    mov  eax, [rel w_hop]
    cmp  [rbx + 28], eax
    jne  .x
    mov  eax, [rbx + 22]
    mov  [rel w_hopm], eax
    mov  ax, [rbx + 26]
    mov  [rel w_hopm + 4], ax
    mov  byte [rel w_hopok], 1
    ret
.ip:
    movzx eax, byte [rbx + 14]
    mov  edx, eax
    shr  edx, 4
    cmp  edx, 4
    jne  .x
    and  eax, 15
    shl  eax, 2
    cmp  eax, 20
    jb   .x
    cmp  byte [rbx + 23], 17
    jne  .x
    test word [rbx + 20], 0xFF3F         ; a piece of one: not taken
    jnz  .x
    movzx edx, word [rbx + 16]           ; its length, inside the frame's
    rol  dx, 8
    lea  r8d, [rdx + 14]
    cmp  r8d, ecx
    ja   .x
    lea  r9d, [rax + 8]
    cmp  edx, r9d
    jb   .x
    sub  edx, eax                        ; the datagram
    lea  rsi, [rbx + rax + 14]
    movzx ecx, word [rsi + 4]
    rol  cx, 8
    cmp  ecx, edx
    ja   .x
    sub  ecx, 8
    jb   .x
    mov  ax, [rsi + 2]
    cmp  ax, 0x4400                      ; 68: an address's
    je   .dh
    rol  ax, 8
    cmp  ax, [rel w_port]
    jne  .x
    mov  eax, [rel w_rip]                ; only from the relay
    cmp  [rbx + 26], eax
    jne  .x
    mov  ax, [rsi]
    rol  ax, 8
    cmp  ax, [rel w_rport]
    jne  .x
    add  rsi, 8
    jmp  wm_answer
.dh:cmp  word [rsi], 0x4300
    jne  .x
    add  rsi, 8
; ── an answer about our address: rsi, ecx bytes ─────────────────────────────
    cmp  ecx, 244
    jb   .x
    cmp  byte [rsi], 2
    jne  .x
    mov  eax, [rel w_xid]
    cmp  [rsi + 4], eax
    jne  .x
    mov  eax, [rel w_mac]
    cmp  [rsi + 28], eax
    jne  .x
    cmp  dword [rsi + 236], 0x63538263
    jne  .x
    mov  r10d, [rsi + 16]                ; the address
    lea  rdi, [rsi + rcx]                ; the end
    add  rsi, 240
    xor  r8d, r8d                        ; kind
    xor  r9d, r9d                        ; server
    xor  r11d, r11d                      ; gateway
    mov  r14d, 0x00FFFFFF                ; mask
    xor  r15d, r15d                      ; seconds
.o: cmp  rsi, rdi
    jae  .od
    movzx eax, byte [rsi]
    inc  rsi
    test eax, eax
    jz   .o
    cmp  eax, 255
    je   .od
    cmp  rsi, rdi
    jae  .od
    movzx edx, byte [rsi]
    inc  rsi
    lea  r13, [rsi + rdx]
    cmp  r13, rdi
    ja   .od
    cmp  eax, 53
    jne  .o1
    test edx, edx
    jz   .on
    movzx r8d, byte [rsi]
.o1:cmp  edx, 4
    jb   .on
    cmp  eax, 54
    jne  .o2
    mov  r9d, [rsi]
.o2:cmp  eax, 3
    jne  .o3
    mov  r11d, [rsi]
.o3:cmp  eax, 1
    jne  .o4
    mov  r14d, [rsi]
.o4:cmp  eax, 51
    jne  .on
    mov  r15d, [rsi]
    bswap r15d
.on:mov  rsi, r13
    jmp  .o
.od:cmp  r8d, 2
    jne  .ack
    cmp  byte [rel w_dst], 1
    jne  .x
    test r10d, r10d
    jz   .x
    mov  [rel w_offer], r10d
    mov  [rel w_server], r9d
    mov  byte [rel w_dst], 2
    ret
.ack:
    cmp  byte [rel w_dst], 3
    jne  .x
    cmp  r8d, 6                          ; refused: from the beginning
    jne  .ac
    cmp  dword [rel w_ip], 0
    jne  .x
    mov  byte [rel w_dst], 0
    ret
.ac:cmp  r8d, 5
    jne  .x
    mov  [rel w_ip], r10d
    mov  [rel w_mask], r14d
    test r11d, r11d
    jnz  .ag
    mov  r11d, r9d                       ; none named: the one who answered
.ag:mov  [rel w_gwip], r11d
    mov  byte [rel w_dst], 4
    cmp  r15d, 7 * 86400
    jbe  .at
    mov  r15d, 7 * 86400
.at:call wm_now
    imul rcx, r15, 500                   ; half its time, in ms
    test rcx, rcx
    jz   .an
    add  rax, rcx
    mov  [rel w_renew], rax
.an:ret

; ── the relay's answers: rsi, ecx bytes ─────────────────────────────────────
wm_answer:
    push rbx
    push r12
    cmp  ecx, 3 + 13 + 16
    jb   .x
    cmp  ecx, 3 + 256
    ja   .x
    cmp  word [rsi], 'WH'
    jne  .x
    cmp  byte [rsi + 2], '1'
    jne  .x
    add  rsi, 3
    sub  ecx, 3
    cmp  dword [rsi], 'SAY1'
    jne  .x
    movzx ebx, byte [rsi + 12]
    cmp  ebx, SAY_MAX
    ja   .x
    lea  eax, [rbx + 13 + 16]
    cmp  eax, ecx
    ja   .x
    lea  rdi, [rel w_in]
    mov  ecx, eax
    rep  movsb
    lea  rsi, [rel w_in]
    lea  ecx, [rbx + 13]
    call say_tag
    lea  rdi, [rel w_in + 13]
    xor  eax, eax
    xor  ecx, ecx
.t: mov  dl, [say_t + rcx]
    lea  r8, [rdi + rbx]
    xor  dl, [r8 + rcx]
    or   al, dl
    inc  ecx
    cmp  ecx, 16
    jb   .t
    test al, al
    jnz  .x
    mov  eax, [rel w_in + 4]             ; heard before: refused
    mov  ecx, eax
    sub  ecx, [rel w_aseq]
    cmp  eax, [rel w_aseq]
    jbe  .old
    mov  rdx, [rel w_awin]
    cmp  ecx, 64
    jb   .sh
    xor  edx, edx
    jmp  .sd
.sh:shl  rdx, cl
.sd:or   rdx, 1
    mov  [rel w_awin], rdx
    mov  [rel w_aseq], eax
    jmp  .new
.old:
    neg  ecx
    cmp  ecx, 64
    jae  .x
    mov  rdx, [rel w_awin]
    bt   rdx, rcx
    jc   .x
    bts  rdx, rcx
    mov  [rel w_awin], rdx
.new:
    lea  rdi, [rel w_in]
    call say_stream
    lea  rsi, [rel w_in + 13]
    xor  ecx, ecx
.o: cmp  ecx, ebx
    jae  .oe
    mov  al, [say_ks + rcx]
    sub  [rsi + rcx], al
    inc  ecx
    jmp  .o
.oe:mov  byte [rsi + rbx], 0
    cmp  word [rsi], 'A '
    jne  .x
.nl:mov  al, [rsi]                       ; its words follow the first line
    test al, al
    jz   .x
    inc  rsi
    cmp  al, 10
    jne  .nl
    cmp  dword [rsi], '[dro'             ; "[drop] put <name> <end>": the drop's
    jne  .f0                             ;   answer to send, not shown
    cmp  dword [rsi + 4], 'p] p'
    jne  .f0
    cmp  word [rsi + 8], 'ut'
    jne  .f0
    add  rsi, 11
.f1:lodsb
    cmp  al, ' '
    ja   .f1
    jb   .x
    call wm_num
    mov  [rel w_dack], rax
    jmp  .x
.f0:cmp  dword [rsi], '[dro'             ; "[drop] got <name> <at> <size> <hex>"
    jne  .g0
    cmp  dword [rsi + 4], 'p] g'
    jne  .g9
    cmp  word [rsi + 8], 'ot'
    jne  .g0
    add  rsi, 11
.g1:lodsb
    cmp  al, ' '
    ja   .g1
    jb   .x
    call wm_num
    mov  rdx, rax                        ; at
    call wm_num
    mov  [rel w_gtot], rax
    mov  rdi, rdx
    and  edi, 4095
    lea  rax, [rel w_blk]
    add  rdi, rax
    xor  ecx, ecx
.g2:mov  al, [rsi]
    call .hv
    jc   .g3
    mov  ah, al
    mov  al, [rsi + 1]
    call .hv
    jc   .g3
    shl  ah, 4
    or   al, ah
    stosb
    add  rsi, 2
    inc  ecx
    cmp  ecx, 64
    jb   .g2
.g3:mov  [rel w_gn], ecx
    mov  [rel w_goff], rdx
    jmp  .x
.g9:cmp  dword [rsi + 4], 'p] n'          ; "[drop] no such file in the ark"
    jne  .g0
    mov  byte [rel w_gerr], 1
.g0:cmp  dword [rsi], '[cla'             ; the claude handle's lines: also into
    jne  .g8                             ;   its own face (F12), my tasks there
    cmp  dword [rsi + 4], 'ude]'
    jne  .g8
    push rsi
    call fp_tline
    pop  rsi
    mov  eax, [rel fp_cl]
    cmp  eax, [rel fp_cur]               ; on screen there: printed once already
    je   .x
.g8:cmp  byte [rel w_first], 0
    jne  .p
    mov  byte [rel w_first], 1
    push rsi
    lea  rsi, [rel m_through]
    call sub_puts
    pop  rsi
.p: cmp  byte [rsi], 0
    je   .x
    push rsi
    mov  al, 13                          ; over the prompt
    call sub_putc
    pop  rsi
    mov  r12, rsi
    call sub_puts
.e: cmp  byte [r12], 0
    je   .ed
    inc  r12
    jmp  .e
.ed:cmp  byte [r12 - 1], 10
    je   .pr
    mov  al, 10
    call sub_putc
.pr:lea  rsi, [rel m_prompt]
    call sub_puts
.x: pop  r12
    pop  rbx
    ret

.hv:sub  al, '0'                         ; al: a hex digit → its value, CF if not
    cmp  al, 9
    jbe  .hk
    sub  al, 'a' - '0' - 10
    cmp  al, 10
    jb   .hn
    cmp  al, 15
    ja   .hn
.hk:clc
    ret
.hn:stc
    ret

; ── a line to the ark: rsi ──────────────────────────────────────────────────
wm_say:
    push rbx
    mov  rbx, rsi
    lea  rdi, [rel w_words]
    lea  rsi, [rel m_q]
    mov  ecx, m_ql
    rep  movsb
    mov  eax, [rel w_me]                 ; our number, 8 small hex digits
    mov  ecx, 8
.h: rol  eax, 4
    mov  edx, eax
    and  edx, 15
    add  dl, '0'
    cmp  dl, '9'
    jbe  .d
    add  dl, 'a' - '0' - 10
.d: mov  [rdi], dl
    inc  rdi
    loop .h
    mov  byte [rdi], ' '
    inc  rdi
    mov  ecx, SAY_MAX - 24
.c: mov  al, [rbx]
    test al, al
    jz   .ce
    stosb
    inc  rbx
    loop .c
.ce:mov  byte [rdi], 0
    lea  rsi, [rel w_words]
    call say_build
    mov  byte [rf_custom], 0
    lea  rdi, [rel w_pkt]
    mov  word [rdi], 'WH'
    mov  byte [rdi + 2], '1'
    add  rdi, 3
    lea  rsi, [rel w_E]
    mov  ecx, 32
    rep  movsb
    lea  rsi, [rf_plain]
    mov  ecx, [say_pktlen]
    rep  movsb
    mov  ecx, [say_pktlen]
    add  ecx, 35
    lea  rsi, [rel w_pkt]
    call wm_relay
    call wm_now
    mov  [rel w_last], rax
    pop  rbx
    ret
wm_ka:                                   ; "ARK0": the way back kept open
    lea  rsi, [rel m_ka]
    mov  ecx, 4
wm_relay:                                ; rsi, ecx bytes → the relay
    cmp  byte [rel w_via], 0
    je   .w
    push rbx                             ; through the face: address and port in
    mov  ebx, ecx                        ;   front, then the datagram as it is
    lea  rdi, [rel w_vbuf]
    mov  eax, [rel w_rip]
    stosd
    mov  ax, [rel w_rport]
    xchg al, ah
    stosw
    rep  movsb
    lea  rsi, [rel w_vbuf]
    lea  ecx, [rbx + 6]
    pop  rbx
    jmp  [LD_BASE + LD_SEND]
.w:
    mov  eax, [rel w_rip]
    movzx edx, word [rel w_port]
    shl  edx, 16
    mov  dx, [rel w_rport]
    lea  rdi, [rel w_hopm]
    jmp  wm_udp

; ── keys: ours, the relay's, and the one the two make ───────────────────────
wm_keys:
    push rbx
    call say_init
    mov  dword [rel w_rip], WM_RELAY_IP
    mov  word [rel w_rport], WM_RELAY_PORT
    lea  rsi, [rel relay_pub]
    lea  rdi, [rel w_R]
    mov  ecx, 32
    rep  movsb
    mov  eax, WM_KEYLBA
    mov  ecx, 1
    mov  edi, w_sec
    call disk_read
    test eax, eax
    jnz  .none
    mov  rax, 'RFOSKEY1'
    cmp  [rel w_sec], rax
    jne  .none
    lea  rsi, [rel w_sec + 8]
    lea  rdi, [rel w_e]
    mov  ecx, 32
    rep  movsb
    cmp  qword [rel w_sec + 40], 0       ; another relay (its key, address, port)
    je   .own
    lea  rsi, [rel w_sec + 40]
    lea  rdi, [rel w_R]
    mov  ecx, 32
    rep  movsb
    mov  eax, [rel w_sec + 72]
    mov  [rel w_rip], eax
    mov  ax, [rel w_sec + 76]
    mov  [rel w_rport], ax
.own:
    lea  rsi, [rel m_key]
    call sub_puts
    jmp  .k
.none:                                   ; none: one for this session
    lea  rsi, [rel m_nokey]
    call sub_puts
    lea  rdi, [rel w_rnd]
    mov  ecx, 64
.r: call hw_rdtsc
    stosd
    push rcx
    mov  ecx, 200
.j: HWIN al, 0x61
    loop .j
    pop  rcx
    loop .r
    lea  rdi, [rel w_rnd]
    mov  esi, 128
    lea  rdx, [rel w_rnd + 128]
    mov  ecx, 128
    lea  rax, [rel w_e]
    mov  [zh_out], rax
    mov  qword [zh_olen], 32
    call zh_phimix
.k: lea  rdi, [rel w_sec]                ; the sector's copy goes at once
    xor  eax, eax
    mov  ecx, 128
    rep  stosd
    lea  rdi, [rel w_E]
    lea  rsi, [rel w_e]
    lea  rdx, [rel nine]
    call wm_x25519
    lea  rdi, [rel w_S]
    lea  rsi, [rel w_e]
    lea  rdx, [rel w_R]
    call wm_x25519
    lea  rdi, [rel w_S]                  ; "WHK1", as wormhole.c
    mov  esi, 32
    mov  edx, 0x314B4857
    call zh_session
    lea  rsi, [zh_key]
    lea  rdi, [say_key]
    mov  ecx, 32
    rep  movsb
    mov  byte [say_default], 0
    lea  rdi, [rel w_e]                  ; the secrets, no longer needed
    xor  eax, eax
    mov  ecx, 16
    rep  stosd
    mov  eax, [rel w_E]
    mov  [rel w_me], eax
    call wm_unix                         ; rising from run to run
    mov  [say_seq], eax
    pop  rbx
    ret

; wm_unix: the clock chip's time as seconds since 1970 → eax
wm_unix:
    push rbx
    push r12
    push r13
    mov  ecx, 1000000
.u: mov  al, 0x0A                        ; not while it changes
    call .rd
    test al, 0x80
    jz   .go
    loop .u
.go:mov  al, 0x0B
    call .rd
    mov  r12d, eax                       ; bit 2: plain numbers, else BCD
    mov  al, 9
    call .n
    lea  ebx, [rax + 2000]               ; year
    mov  al, 8
    call .n
    mov  r8d, eax                        ; month
    mov  al, 7
    call .n
    mov  r9d, eax                        ; day
    ; days since 1970-01-01
    cmp  r8d, 2
    ja   .m
    dec  ebx
    add  r8d, 12
.m: imul eax, r8d, 153                   ; (153 m - 457) / 5 + d + 365 y + y/4
    sub  eax, 457                        ;   (2000..2099: every 4th is a leap)
    xor  edx, edx
    mov  ecx, 5
    div  ecx
    add  r9d, eax
    imul eax, ebx, 365
    add  r9d, eax
    shr  ebx, 2
    add  r9d, ebx
    sub  r9d, 719484                     ; 0000-03-01 style count to 1970
    imul r13d, r9d, 86400
    mov  al, 4
    call .n
    and  eax, 0x7F
    imul eax, eax, 3600
    add  r13d, eax
    mov  al, 2
    call .n
    imul eax, eax, 60
    add  r13d, eax
    mov  al, 0
    call .n
    lea  eax, [r13 + rax]
    pop  r13
    pop  r12
    pop  rbx
    ret
.rd:HWOUT 0x70, al
    HWIN al, 0x71
    movzx eax, al
    ret
.n: call .rd
    test r12d, 4
    jnz  .p
    mov  edx, eax
    shr  edx, 4
    and  eax, 15
    imul edx, edx, 10
    add  eax, edx
.p: ret

; ── X25519 (RFC 7748): numbers mod 2^255 - 19 in four 64-bit limbs ──────────
; wm_x25519: rdi = out, rsi = scalar, rdx = point (32 bytes each)
wm_x25519:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    push rdi
    mov  rcx, rdx
    lea  rdi, [rel x_k]
    mov  rax, [rsi]
    and  rax, ~7
    mov  [rdi], rax
    mov  rax, [rsi + 8]
    mov  [rdi + 8], rax
    mov  rax, [rsi + 16]
    mov  [rdi + 16], rax
    mov  rax, [rsi + 24]
    btr  rax, 63
    bts  rax, 62
    mov  [rdi + 24], rax
    lea  rdi, [rel x_x]
    mov  rax, [rcx]
    mov  [rdi], rax
    mov  [rel x_b], rax
    mov  rax, [rcx + 8]
    mov  [rdi + 8], rax
    mov  [rel x_b + 8], rax
    mov  rax, [rcx + 16]
    mov  [rdi + 16], rax
    mov  [rel x_b + 16], rax
    mov  rax, [rcx + 24]
    btr  rax, 63
    mov  [rdi + 24], rax
    mov  [rel x_b + 24], rax
    lea  rdi, [rel x_a]                  ; a = 1, c = 0, d = 1
    xor  eax, eax
    mov  ecx, 12
    rep  stosq
    mov  qword [rel x_a], 1
    mov  qword [rel x_d], 1
    mov  ebp, 254
%macro FE 4                              ; op, out, a, b
    lea  rdi, [rel %2]
    lea  rsi, [rel %3]
    lea  rdx, [rel %4]
    call %1
%endmacro
.l: mov  eax, ebp
    shr  eax, 3
    lea  rcx, [rel x_k]
    movzx eax, byte [rcx + rax]
    mov  ecx, ebp
    and  ecx, 7
    shr  eax, cl
    and  eax, 1
    neg  rax
    mov  [rel x_sw], rax
    call .swap
    FE   fe_add, x_e, x_a, x_c
    FE   fe_sub, x_a, x_a, x_c
    FE   fe_add, x_c, x_b, x_d
    FE   fe_sub, x_b, x_b, x_d
    FE   fe_mul, x_d, x_e, x_e
    FE   fe_mul, x_f, x_a, x_a
    FE   fe_mul, x_a, x_c, x_a
    FE   fe_mul, x_c, x_b, x_e
    FE   fe_add, x_e, x_a, x_c
    FE   fe_sub, x_a, x_a, x_c
    FE   fe_mul, x_b, x_a, x_a
    FE   fe_sub, x_c, x_d, x_f
    FE   fe_mul, x_a, x_c, x_121665
    FE   fe_add, x_a, x_a, x_d
    FE   fe_mul, x_c, x_c, x_a
    FE   fe_mul, x_a, x_d, x_f
    FE   fe_mul, x_d, x_b, x_x
    FE   fe_mul, x_b, x_e, x_e
    call .swap
    dec  ebp
    jns  .l
    lea  rsi, [rel x_c]                  ; 1/c = c^(p-2)
    lea  rdi, [rel x_e]
    mov  ecx, 4
    rep  movsq
    mov  ebp, 253
.i: FE   fe_mul, x_e, x_e, x_e
    cmp  ebp, 2
    je   .in
    cmp  ebp, 4
    je   .in
    FE   fe_mul, x_e, x_e, x_c
.in:dec  ebp
    jns  .i
    FE   fe_mul, x_a, x_a, x_e
    mov  r8,  [rel x_a]                  ; fully reduced
    mov  r9,  [rel x_a + 8]
    mov  r10, [rel x_a + 16]
    mov  r11, [rel x_a + 24]
    mov  ecx, 2
.r: mov  rax, r11
    btr  r11, 63
    shr  rax, 63
    imul rax, rax, 19
    add  r8, rax
    adc  r9, 0
    adc  r10, 0
    adc  r11, 0
    loop .r
    mov  rax, r8                         ; ≥ p? then x + 19 reaches 2^255
    mov  rbx, r9
    mov  rdx, r10
    mov  rcx, r11
    add  rax, 19
    adc  rbx, 0
    adc  rdx, 0
    adc  rcx, 0
    bt   rcx, 63
    cmovc r8, rax
    cmovc r9, rbx
    cmovc r10, rdx
    cmovc r11, rcx
    btr  r11, 63
    pop  rdi
    mov  [rdi], r8
    mov  [rdi + 8], r9
    mov  [rdi + 16], r10
    mov  [rdi + 24], r11
    lea  rdi, [rel x_k]                  ; nothing of it kept
    xor  eax, eax
    mov  ecx, (x_end - x_k) / 8
    rep  stosq
    pop  rbp
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret
.swap:                                   ; (a,c) and (b,d) changed over, or not
    mov  r8, [rel x_sw]
    lea  rsi, [rel x_a]
    lea  rdi, [rel x_b]
    call .sw4
    lea  rsi, [rel x_c]
    lea  rdi, [rel x_d]
.sw4:
    mov  ecx, 4
.s: mov  rax, [rsi]
    xor  rax, [rdi]
    and  rax, r8
    xor  [rsi], rax
    xor  [rdi], rax
    add  rsi, 8
    add  rdi, 8
    loop .s
    ret

fe_add:                                  ; rdi = rsi + rdx
    mov  r8, [rsi]
    mov  r9, [rsi + 8]
    mov  r10, [rsi + 16]
    mov  r11, [rsi + 24]
    add  r8, [rdx]
    adc  r9, [rdx + 8]
    adc  r10, [rdx + 16]
    adc  r11, [rdx + 24]
    mov  ecx, 2                          ; 2^256 = 38
.c: sbb  rax, rax
    and  eax, 38
    add  r8, rax
    adc  r9, 0
    adc  r10, 0
    adc  r11, 0
    dec  ecx
    jnz  .c
    jmp  fe_put
fe_sub:                                  ; rdi = rsi - rdx
    mov  r8, [rsi]
    mov  r9, [rsi + 8]
    mov  r10, [rsi + 16]
    mov  r11, [rsi + 24]
    sub  r8, [rdx]
    sbb  r9, [rdx + 8]
    sbb  r10, [rdx + 16]
    sbb  r11, [rdx + 24]
    mov  ecx, 2
.c: sbb  rax, rax
    and  eax, 38
    sub  r8, rax
    sbb  r9, 0
    sbb  r10, 0
    sbb  r11, 0
    dec  ecx
    jnz  .c
fe_put:
    mov  [rdi], r8
    mov  [rdi + 8], r9
    mov  [rdi + 16], r10
    mov  [rdi + 24], r11
    ret

fe_mul:                                  ; rdi = rsi * rdx (rbp kept)
    push rbp
    push rdi
    mov  rcx, rdx
    xor  r8d, r8d                        ; r8..r15: the eight limbs
    xor  r9d, r9d
    xor  r10d, r10d
    xor  r11d, r11d
    xor  r12d, r12d
    xor  r13d, r13d
    xor  r14d, r14d
    xor  r15d, r15d
%macro ROW 6                             ; j, r(j..j+4)
    mov  rbx, [rcx + %1 * 8]
    mov  rax, [rsi]
    mul  rbx
    add  %2, rax
    adc  rdx, 0
    mov  rbp, rdx
    mov  rax, [rsi + 8]
    mul  rbx
    add  rax, rbp
    adc  rdx, 0
    add  %3, rax
    adc  rdx, 0
    mov  rbp, rdx
    mov  rax, [rsi + 16]
    mul  rbx
    add  rax, rbp
    adc  rdx, 0
    add  %4, rax
    adc  rdx, 0
    mov  rbp, rdx
    mov  rax, [rsi + 24]
    mul  rbx
    add  rax, rbp
    adc  rdx, 0
    add  %5, rax
    adc  rdx, 0
    mov  %6, rdx
%endmacro
    ROW 0, r8, r9, r10, r11, r12
    ROW 1, r9, r10, r11, r12, r13
    ROW 2, r10, r11, r12, r13, r14
    ROW 3, r11, r12, r13, r14, r15
    mov  ebx, 38                         ; the upper half comes back times 38
    mov  rax, r12
    mul  rbx
    add  r8, rax
    adc  rdx, 0
    mov  rbp, rdx
    mov  rax, r13
    mul  rbx
    add  rax, rbp
    adc  rdx, 0
    add  r9, rax
    adc  rdx, 0
    mov  rbp, rdx
    mov  rax, r14
    mul  rbx
    add  rax, rbp
    adc  rdx, 0
    add  r10, rax
    adc  rdx, 0
    mov  rbp, rdx
    mov  rax, r15
    mul  rbx
    add  rax, rbp
    adc  rdx, 0
    add  r11, rax
    adc  rdx, 0
    imul rax, rdx, 38
    add  r8, rax
    adc  r9, 0
    adc  r10, 0
    adc  r11, 0
    sbb  rax, rax
    and  eax, 38
    add  r8, rax
    pop  rdi
    pop  rbp
    jmp  fe_put

; ── words ───────────────────────────────────────────────────────────────────
    align 8, db 0
x_121665:  dq 121665, 0, 0, 0
nine:      dq 9, 0, 0, 0
relay_pub: db 0x49,0xEA,0x6E,0x4E,0x2C,0xF4,0x52,0xD7,0x5C,0x17,0x0B,0x5A,0xDB,0xAE,0xC1,0x0B
           db 0x2B,0xC2,0x40,0x61,0x30,0x51,0xC8,0x49,0xA8,0x99,0x39,0x92,0xAF,0xB0,0x31,0x18
w_all:     times 6 db 0xFF
w_none:    times 6 db 0
m_q:       db "Q hdgl://world "
m_ql       equ $ - m_q
m_ka:      db "ARK0"
m_look:    db "look",0
m_drop:    db "exec-",0
m_prompt:  db "ark> ",0
m_nocard:  db "[wormhole] no network card here that this version can speak to (a Realtek 8168 on a cable)",10,0
m_link:    db "[wormhole] waiting for the network cable (8 seconds at most)",10,0
m_nolink:  db "[wormhole] the cable is not in, or the other end is off. Plug it into the router, then type wormhole again",10,0
m_ask:     db "[wormhole] asking the network for an address",10,0
m_noaddr:  db "[wormhole] no address came (15 seconds). Is the cable in the router? Type wormhole to try again",10,0
m_addr:    db "[wormhole] this machine is ",0
m_gate:    db ", the way out is ",0
m_notyet:  db "[wormhole] the lent adapter is not online yet: `wifi` first",10,0
m_nogw:    db "[wormhole] the network gave an address but its way out doesn't answer",10,0
m_key:     db "[wormhole] a key on the stick: yours",10,0
m_nokey:   db "[wormhole] no admin key on this stick: from outside home the relay will not answer",10,0
m_open:    db "[wormhole] asking the ark. You are visitor ",0
m_open2:   db ". Type a line: look, n, s, e, w, claude <words> ... quit to leave.",10,0
m_through: db 13,"[wormhole] the relay answers: rfOS is online",10,0
m_long:    db "[wormhole] that line is too long for one frame (203 characters at most)",10,0
m_bye:     db "[wormhole] closed. wormhole opens it again",10,0
m_sent:    db 10,"[drop] in the ark: ",0
m_sent2:   db " bytes (dls lists the ark's drop)",10,0
m_suse:    db "[drop] send <name>: one of this stick's riders (drop lists them, outside the wormhole)",10,0
m_slong:   db "[drop] that name is too long to send (40 characters at most)",10,0
m_snf:     db "[drop] no rider by that name on this stick",10,0
m_sfail:   db "[drop] the stick did not answer",10,0
m_got:     db 10,"[drop] on this stick: ",0
m_got2:    db " bytes, a rider from LBA ",0
m_fhave:   db "[drop] a rider by that name is already on this stick",10,0
m_ffull:   db "[drop] the rider list is full",10,0
m_fuse:    db "[drop] fetch <name>: a file in the ark's drop (dls lists them)",10,0
m_ixhead:  db "ISOS on this stick: name, first LBA, bytes",10,0
m_snoans:  db 10,"[drop] the ark stopped answering (only the admin's wormhole may drop there): stopped",10,0
wm_file_end:

    absolute WM_BASE + WM_SECTORS * 512
    alignb 64
w_rnd:     resb 256
w_sec:     resb 512
wm_bss:
w_tms:     resq 1
w_last:    resq 1
w_renew:   resq 1
w_awin:    resq 1
w_oldkeys: resq 1
w_rnd2:    resb 32
w_e:       resb 32
w_S:       resb 32
w_E:       resb 32
w_R:       resb 32
w_turn:    resd 1
w_xid:     resd 1
w_ip:      resd 1
w_mask:    resd 1
w_gwip:    resd 1
w_hop:     resd 1
w_offer:   resd 1
w_server:  resd 1
w_rip:     resd 1
w_me:      resd 1
w_aseq:    resd 1
w_rport:   resw 1
w_port:    resw 1
w_ipid:    resw 1
w_mac:     resb 6
w_hopm:    resb 6
w_hopok:   resb 1
w_dst:     resb 1
w_first:   resb 1
w_via:     resb 1
    alignb 8
w_words:   resb 256
w_piece:   resb 208                     ; one piece of a long line to claude
w_dack:    resq 1                        ; send: the ark's last "put" end
w_lhi:     resq 1                        ;   the rider's LBA, upper 64 bits
w_want:    resq 1
w_until:   resq 1
w_sn:      resd 1
w_try:     resd 1
w_goff:    resq 1                        ; fetch: the ark's last "got": where,
w_gtot:    resq 1                        ;   the file's size,
w_gn:      resd 1                        ;   how many bytes came
w_gerr:    resb 1                        ;   or "no such file"
    alignb 8
w_list:    resb 4096                     ; send: the rider list
w_blk:     resb 4096                     ;   and 4 KB of the rider
w_in:      resb 280
w_pkt:     resb 640
w_vbuf:    resb 2048
x_k:       resq 4
x_x:       resq 4
x_a:       resq 4                        ; a, c, d follow each other (set together)
x_c:       resq 4
x_d:       resq 4
x_b:       resq 4
x_e:       resq 4
x_f:       resq 4
x_sw:      resq 1
x_end:
wm_bss_end:
