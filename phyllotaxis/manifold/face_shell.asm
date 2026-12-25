; ============================================================================
; face_shell.asm — Gate 2 glue for substrate.asm: layer 2 / 5 / 6 checks and
; the shell commands  c64 | alpine | face [settle] | genome [hex] | field
;
; Face mode: `c64` or `alpine` binds the face (first time: face_realize) and
; sets sub_capture, so every following shell line goes to the face: its
; characters are delivered through face_key (the dialect's own input path),
; the guest is stepped, then observed (face_tick_observe → genome → settle,
; checkpoint on the UNLOCK→LOCK edge) and the observed surface is printed.
; `exit` leaves the face; the face keeps its state for next time.
; ============================================================================

section .text

; fs_mem_init: point the big regions at memory (METAL: fixed addresses)
fs_mem_init:
%ifdef HDGL_METAL
    mov  qword [rel pp_mem], 0x4000000   ; 64 MB: phi_pool basin (~19 MB)
    mov  qword [rel c64_mem], 0x0C00000  ; 12 MB: C64 guest 64 KB
%else
    lea  rax, [rel fs_pp_space]
    mov  [rel pp_mem], rax
    lea  rax, [rel fs_c64_space]
    mov  [rel c64_mem], rax
%endif
    ret

; fs_bind: set both faces' names and callbacks (once)
fs_bind:
    cmp  dword [rel fs_bound], 0
    jne  .x
    mov  dword [rel fs_bound], 1
    lea  rdi, [rel face_c64]
    lea  rax, [rel fs_n_c64]
    mov  [rdi + FN_NAME], rax
    mov  qword [rdi + FN_SELF], 0
    lea  rax, [rel c64_init]
    mov  [rdi + FN_INIT], rax
    lea  rax, [rel c64_step]
    mov  [rdi + FN_STEP], rax
    lea  rax, [rel c64_observe]
    mov  [rdi + FN_OBSERVE], rax
    lea  rax, [rel c64_input]
    mov  [rdi + FN_INPUT], rax
    lea  rdi, [rel face_alp]
    lea  rax, [rel fs_n_alp]
    mov  [rdi + FN_NAME], rax
    mov  [rdi + FN_SELF], rdi            ; the alpine face reads its own lattice
    lea  rax, [rel alp_init]
    mov  [rdi + FN_INIT], rax
    lea  rax, [rel alp_step]
    mov  [rdi + FN_STEP], rax
    lea  rax, [rel alp_observe]
    mov  [rdi + FN_OBSERVE], rax
    lea  rax, [rel alp_input]
    mov  [rdi + FN_INPUT], rax
.x:
    ret

; fs_feed: rdi = face, rsi = line. Keys in, RETURN, step until consumed,
; then observe/settle.
fs_feed:
    push rbx
    push r12
    mov  rbx, rdi
    mov  r12, rsi
.c:
    movzx esi, byte [r12]
    test esi, esi
    jz   .ret
    mov  rdi, rbx
    call face_key                        ; the dialect's own input path
    mov  rdi, rbx
    mov  esi, 1
    call face_tick_steps                 ; the guest takes the key
    inc  r12
    jmp  .c
.ret:
    mov  rdi, rbx
    mov  esi, 13
    call face_key
    mov  rdi, rbx
    mov  esi, 1
    call face_tick_steps
    mov  rdi, rbx
    call face_tick_observe
    pop  r12
    pop  rbx
    ret

; fs_render: rdi = face. Prints the observed surface + one status line.
fs_render:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    ; last non-blank row
    mov  r12d, FC_ROWS - 1
.lr:
    mov  eax, r12d
    imul eax, FC_COLS
    lea  rsi, [rbx + FN_SURFACE + rax]
    xor  ecx, ecx
.lc:
    cmp  byte [rsi + rcx], ' '
    jne  .got
    inc  ecx
    cmp  ecx, FC_COLS
    jb   .lc
    dec  r12d
    jns  .lr
    xor  r12d, r12d
.got:
    lea  rsi, [rel fs_rule]
    call sub_puts
    xor  r13d, r13d
.row:
    mov  al, '|'
    call sub_putc
    mov  eax, r13d
    imul eax, FC_COLS
    lea  rsi, [rbx + FN_SURFACE + rax]
    xor  ecx, ecx
.ch:
    mov  al, [rsi + rcx]
    call sub_putc
    inc  ecx
    cmp  ecx, FC_COLS
    jb   .ch
    mov  al, '|'
    call sub_putc
    mov  al, 10
    call sub_putc
    inc  r13d
    cmp  r13d, r12d
    jbe  .row
    lea  rsi, [rel fs_rule]
    call sub_puts
    mov  rdi, rbx
    call fs_status1
    pop  r13
    pop  r12
    pop  rbx
    ret

; fs_status1: rdi = face → "[name face] genome XXXXXXXX  LOCK|UNLOCK  checkpoints n"
fs_status1:
    push rbx
    mov  rbx, rdi
    mov  al, '['
    call sub_putc
    mov  rsi, [rbx + FN_NAME]
    call sub_puts
    lea  rsi, [rel fs_s1]
    call sub_puts
    lea  rsi, [rbx + FN_GENOME]
    call sub_puts
    lea  rsi, [rel fs_unlock]
    cmp  dword [rbx + FN_LOCK], 0
    je   .u
    lea  rsi, [rel fs_lock]
.u:
    call sub_puts
    lea  rsi, [rel fs_s2]
    call sub_puts
    mov  eax, [rbx + FN_CPCOUNT]
    call sub_putdec
    mov  al, 10
    call sub_putc
    pop  rbx
    ret

; fs_cp: rdi = face → prints its newest checkpoint (core / dna / combined)
fs_cp:
    push rbx
    mov  rbx, rdi
    mov  eax, [rbx + FN_CPCOUNT]
    test eax, eax
    jz   .x
    dec  eax
    and  eax, FACE_RING - 1
    shl  eax, 5
    lea  rbx, [rbx + FN_CP + rax]
    lea  rsi, [rel fs_cp1]
    call sub_puts
    mov  rax, [rbx]
    call sub_putdec
    lea  rsi, [rel fs_cp2]
    call sub_puts
    mov  rax, [rbx + 8]
    call fs_hex64
    lea  rsi, [rel fs_cp3]
    call sub_puts
    mov  rax, [rbx + 16]
    call fs_hex64
    lea  rsi, [rel fs_cp4]
    call sub_puts
    mov  rax, [rbx + 24]
    call fs_hex64
    mov  al, 10
    call sub_putc
.x:
    pop  rbx
    ret

fs_hex64:                                ; rax
    push rax
    shr  rax, 32
    call sub_puthex32
    pop  rax
    push rcx
    mov  ecx, 8                          ; low half without another 0x
    mov  edx, eax
.h:
    rol  edx, 4
    mov  al, dl
    and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .o
    add  al, 7
.o:
    call sub_putc
    dec  ecx
    jnz  .h
    pop  rcx
    ret

; fs_enter: rdi = face
fs_enter:
    push rbx
    mov  rbx, rdi
    call fs_bind
    cmp  dword [rbx + FN_ACTIVE], 0
    jne  .r
    mov  rdi, rbx
    call face_realize
.r:
    mov  [rel fs_cur], rbx
    mov  qword [rel sub_capture], 1
    lea  rax, [rel fs_p_c64]
    lea  rcx, [rel face_alp]
    cmp  rbx, rcx
    jne  .p
    lea  rax, [rel fs_p_alp]
.p:
    mov  [rel sub_prompt], rax
    mov  rdi, rbx
    call face_tick_observe
    mov  rdi, rbx
    call fs_render
    lea  rsi, [rel fs_hint]
    call sub_puts
    pop  rbx
    ret

; fs_line: rsi = line while a face holds the shell
fs_line:
    push rbx
    mov  rbx, rsi
.sk:
    cmp  byte [rbx], ' '
    jne  .g
    inc  rbx
    jmp  .sk
.g:
    mov  rsi, rbx
    lea  rdi, [rel fs_c_exit]
    call sub_word
    test eax, eax
    jz   .feed
    mov  qword [rel sub_capture], 0
    call fp_home
    lea  rsi, [rel fs_left]
    call sub_puts
    jmp  .x
.feed:
    mov  rdi, [rel fs_cur]
    mov  rsi, rbx
    call fs_feed
    mov  rdi, [rel fs_cur]
    call fs_render
.x:
    pop  rbx
    ret

; fs_face_cmd: rsi = line starting "face"
fs_face_cmd:
    push rbx
    push r12
    call fs_bind
    add  rsi, 4
.sk:
    cmp  byte [rsi], ' '
    jne  .g
    inc  rsi
    jmp  .sk
.g:
    lea  rdi, [rel fs_c_settle]
    call sub_word
    mov  r12d, eax                       ; 1 = settle
    lea  rbx, [rel face_c64]
    call .one
    lea  rbx, [rel face_alp]
    call .one
    pop  r12
    pop  rbx
    ret
.one:
    cmp  dword [rbx + FN_ACTIVE], 0
    jne  .act
    mov  al, '['
    call sub_putc
    mov  rsi, [rbx + FN_NAME]
    call sub_puts
    lea  rsi, [rel fs_notyet]
    call sub_puts
    ret
.act:
    test r12d, r12d
    jz   .st
    ; settle: observe/settle with the guest left as it is, until the
    ; lattice makes its next UNLOCK→LOCK edge (≤ 1,000,000 ticks)
    push r13
    push r14
    mov  r13d, [rbx + FN_CPCOUNT]
    xor  r14d, r14d
.lp:
    mov  rdi, rbx
    call face_tick_observe
    inc  r14d
    cmp  [rbx + FN_CPCOUNT], r13d
    jne  .edge
    cmp  r14d, 1000000
    jb   .lp
.edge:
    mov  al, '['
    call sub_putc
    mov  rsi, [rbx + FN_NAME]
    call sub_puts
    lea  rsi, [rel fs_settled]
    call sub_puts
    mov  eax, r14d
    call sub_putdec
    lea  rsi, [rel fs_ticks]
    call sub_puts
    pop  r14
    pop  r13
.st:
    mov  rdi, rbx
    call fs_status1
    mov  rdi, rbx
    call fs_cp
    ret

; ── genome [hex]: Layer 5 basin, settle 200 + update 200 ────────────────────
fs_genome_cmd:
    push rbx
    add  rsi, 6
    mov  ebx, 0x5625BA88
.sk:
    cmp  byte [rsi], ' '
    jne  .h
    inc  rsi
    jmp  .sk
.h:
%ifdef HDGL_METAL
    cmp  word [rsi], 'hw'                ; `genome hw`: the basin seeded by
    jne  .hn                             ;   the hardware census (genome_fp)
    mov  ebx, [rel hw_gfp]
    jmp  .run
.hn:
%endif
    cmp  byte [rsi], 0
    je   .run
    xor  ebx, ebx
.hx:
    movzx eax, byte [rsi]
    test eax, eax
    jz   .run
    or   eax, 0x20
    sub  eax, '0'
    cmp  eax, 9
    jbe  .d
    sub  eax, 'a' - '0' - 10
    cmp  eax, 15
    ja   .run
    cmp  eax, 10
    jb   .run
.d:
    shl  ebx, 4
    or   ebx, eax
    inc  rsi
    jmp  .hx
.run:
    lea  rsi, [rel fs_g0]
    call sub_puts
    mov  eax, ebx
    call sub_puthex32
    lea  rsi, [rel fs_g0b]
    call sub_puts
    mov  edi, ebx
    xor  esi, esi
    mov  edx, 200
    mov  ecx, 200
    call pp_run
    call fs_genome_print
    pop  rbx
    ret

fs_genome_print:
    lea  rsi, [rel fs_g1]
    call sub_puts
    mov  eax, [rel pp_ninner]
    call sub_putdec
    lea  rsi, [rel fs_g1b]
    call sub_puts
    mov  eax, [rel pp_ndrive]
    call sub_putdec
    lea  rsi, [rel fs_g1c]
    call sub_puts
    mov  eax, [rel pp_ndslot]
    call sub_putdec
    lea  rsi, [rel fs_g2]
    call sub_puts
    mov  eax, [rel pp_res_lock1]
    mov  rcx, [rel pp_res_R1]
    mov  edx, [rel pp_res_bases1]
    call fs_lockline
    lea  rsi, [rel fs_g3]
    call sub_puts
    mov  eax, [rel pp_res_lock2]
    mov  rcx, [rel pp_res_R2]
    mov  edx, [rel pp_res_bases2]
    call fs_lockline
    lea  rsi, [rel fs_g4]
    call sub_puts
    mov  eax, [rel pp_res_dbits]
    call sub_puthex32
    lea  rsi, [rel fs_g5]
    call sub_puts
    mov  rax, [rel pp_res_genome64]
    call fs_hex64
    mov  al, 10
    call sub_putc
    ret

; eax = lock state, rcx = R (Q30), edx = packed bases
fs_lockline:
    push rbx
    push rdx
    push rcx
    lea  rsi, [rel fs_lk_names]
    imul eax, eax, 9
    add  rsi, rax
    call sub_puts
    lea  rsi, [rel fs_R]
    call sub_puts
    pop  rax
    imul rax, rax, 10000
    shr  rax, 30
    mov  rbx, rax                        ; R·10^4
    mov  al, '0'
    call sub_putc
    mov  al, '.'
    call sub_putc
    mov  rax, rbx
    mov  ecx, 1000
.dg:
    xor  edx, edx
    div  rcx
    add  al, '0'
    call sub_putc
    mov  rax, rdx
    push rax
    mov  rax, rcx
    xor  edx, edx
    mov  ecx, 10
    div  rcx
    mov  rcx, rax
    pop  rax
    test rcx, rcx
    jnz  .dg
    lea  rsi, [rel fs_bases]
    call sub_puts
    pop  rdx
    xor  ecx, ecx
.b:
    mov  eax, edx
    shr  eax, cl
    and  eax, 3
    lea  rsi, [rel face_bases]
    mov  al, [rsi + rax]
    call sub_putc
    add  ecx, 2
    cmp  ecx, 8
    jb   .b
    pop  rbx
    ret

; ── L2 check: field constants derived at init ───────────────────────────────
;   φ² = φ + 1 within 2^-28, sin² + cos² = 1 within 2^-20 at 64 angles,
;   π·10^9 = 3141592653 (truncated), sin(quarter turn) = 1 exactly.
chk_field:
    push rbx
    push r12
    lea  rsi, [rel fs_l2]
    call sub_puts_loud
    call fx_init
    xor  r12d, r12d                      ; failures
    mov  rax, [rel fx_phi]
    mov  rdi, rax
    call fx_mul                          ; φ²
    mov  rbx, [rel fx_phi]
    add  rbx, 1 << 30
    sub  rax, rbx
    cqo
    xor  rax, rdx
    sub  rax, rdx
    cmp  rax, 4
    jbe  .p1
    inc  r12d
.p1:
    mov  rax, [rel fx_pi_q60]
    mov  rcx, 1000000000
    mul  rcx
    shrd rax, rdx, 60
    shr  rdx, 60
    mov  rbx, rax
    mov  rcx, 3141592653
    cmp  rbx, rcx
    je   .p2
    inc  r12d
.p2:
    mov  eax, 0x40000000
    call fx_sin
    cmp  rax, 1 << 30
    je   .p3
    inc  r12d
.p3:
    xor  ebx, ebx
.ang:
    mov  eax, ebx
    imul eax, 0x04000000 + 12345
    push rax
    call fx_sin
    mov  rdi, rax
    call fx_mul
    mov  rcx, rax
    pop  rax
    call fx_cos
    mov  rdi, rax
    call fx_mul
    add  rax, rcx
    sub  rax, 1 << 30
    cqo
    xor  rax, rdx
    sub  rax, rdx
    cmp  rax, 1024                       ; 2^-20 (table + linear interpolation)
    jbe  .ok
    inc  r12d
.ok:
    inc  ebx
    cmp  ebx, 64
    jb   .ang
    lea  rsi, [rel fs_l2b]
    call sub_puts_loud
    mov  rax, [rel fx_pi_q60]
    mov  rcx, 1000000000
    mul  rcx
    shrd rax, rdx, 60
    call sub_putdec_loud
    test r12d, r12d
    pop  r12
    pop  rbx
    jmp  chk_tail

; ── L6 check: both faces realize; C64 PRINT 3+4 shows 7 on its screen;
;    Alpine boot shows the lattice hostname. ─────────────────────────────────
chk_face:
    push rbx
    push r12
    lea  rsi, [rel fs_l6]
    call sub_puts_loud
    call fs_bind
    lea  rdi, [rel face_c64]
    call face_realize
    lea  rdi, [rel face_alp]
    call face_realize
    lea  rdi, [rel face_alp]
    call face_tick_observe
    lea  rdi, [rel face_c64]
    lea  rsi, [rel fs_t_line]
    call fs_feed
    xor  r12d, r12d                      ; 0 = not found
    lea  rbx, [rel face_c64 + FN_SURFACE]
    xor  ecx, ecx
.row:                                    ; row "PRINT 3+4" followed by " 7 "
    lea  rsi, [rbx + rcx]
    lea  rdi, [rel fs_t_line_up]
    mov  edx, 9
    call fs_memeq
    jne  .nx
    lea  rsi, [rbx + rcx + FC_COLS]
    lea  rdi, [rel fs_t_seven]
    mov  edx, 3
    call fs_memeq
    jne  .nx
    mov  r12d, 1
.nx:
    add  ecx, FC_COLS
    cmp  ecx, FC_COLS*(FC_ROWS-1)
    jb   .row
    lea  rsi, [rel face_alp + FN_SURFACE + FC_COLS]
    lea  rdi, [rel fs_t_host]
    mov  edx, 28
    call fs_memeq
    jne  .bad
    inc  r12d
.bad:
    lea  rsi, [rel fs_l6b]
    call sub_puts_loud
    lea  rsi, [rel face_c64 + FN_GENOME]
    call sub_puts_loud
    lea  rsi, [rel fs_l6c]
    call sub_puts_loud
    lea  rsi, [rel face_alp + FN_SURFACE + FC_COLS + 20]
    mov  ecx, 16
.hs:
    mov  al, [rsi]
    push rcx
    mov  cl, [rel io_quiet]
    mov  byte [rel io_quiet], 0
    call sub_putc
    mov  [rel io_quiet], cl
    pop  rcx
    inc  rsi
    dec  ecx
    jnz  .hs
    cmp  r12d, 2
    pop  r12
    pop  rbx
    jmp  chk_tail

fs_memeq:                                ; rsi, rdi, edx → ZF=1 if equal
    push rcx
    push rsi
    push rdi
.l:
    test edx, edx
    jz   .e
    mov  al, [rsi]
    cmp  al, [rdi]
    jne  .n
    inc  rsi
    inc  rdi
    dec  edx
    jmp  .l
.e:
    xor  eax, eax                        ; ZF=1
.n:
    pop  rdi
    pop  rsi
    pop  rcx
    ret

section .rodata
fs_n_c64:    db "c64",0
fs_n_alp:    db "alpine",0
fs_p_c64:    db "c64> ",0
fs_p_alp:    db "alpine> ",0
fs_rule:     db "+----------------------------------------+",10,0
fs_s1:       db " face] genome ",0
fs_lock:     db "  LOCK  ",0
fs_unlock:   db "  UNLOCK",0
fs_s2:       db "  checkpoints ",0
fs_cp1:      db "  checkpoint #",0
fs_cp2:      db "  core ",0
fs_cp3:      db "  dna ",0
fs_cp4:      db "  combined ",0
fs_hint:     db "(lines now go to the face; `exit` returns to Router64-RF)",10,0
fs_left:     db "[face] back to Router64-RF (face state kept)",10,0
fs_notyet:   db " face] not realized yet (type its name)",10,0
fs_settled:  db " face] UNLOCK->LOCK edge after ",0
fs_ticks:    db " settle ticks",10,0
fs_c_exit:   db "exit",0
fs_c_settle: db "settle",0
fs_g0:       db "[genome] phi_pool basin 64^3, genome_fp ",0
fs_g0b:      db ", tick 0, settle 200 + update 200 (integer only)",10,0
fs_g1:       db "  inner cells ",0
fs_g1b:      db ", drive shell ",0
fs_g1c:      db ", dslot shell ",0
fs_g2:       db 10,"  after settle: ",0
fs_g3:       db 10,"  after update: ",0
fs_g4:       db 10,"  d_bits ",0
fs_g5:       db "   GENOME64 = (d_bits<<32)|genome_fp = ",0
fs_lk_names: db "PLUCK   ",0,"SUSTAIN ",0,"FINETUNE",0,"LOCK    ",0
fs_R:        db "  kuramoto R ",0
fs_bases:    db "  bases ",0
fs_l2:       db "  L2 field    phi^2=phi+1, sin^2+cos^2=1, pi*10^9 = ",0
fs_l2b:      db "",0
fs_l6:       db "  L6 faces    c64 PRINT 3+4 -> 7, genome ",0
fs_l6b:      db "",0
fs_l6c:      db ", alpine ",0
fs_t_line:   db "print 3+4",0
fs_t_line_up: db "PRINT 3+4"
fs_t_seven:  db " 7 "
fs_t_host:   db "[lattice] Hostname: phi4096-"

HIRES face_c64, FN_SIZE                  ; (high bss: low memory is full)
HIRES face_alp, FN_SIZE                  ; (high bss: low memory is full)
section .bss
alignb 8
fs_cur:      resq 1
fs_bound:    resd 1
%ifndef HDGL_METAL
alignb 4096
fs_c64_space: resb 65536
fs_pp_space:  resb PP_SIZE
%endif
section .text
