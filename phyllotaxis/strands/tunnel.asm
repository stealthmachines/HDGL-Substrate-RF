; ============================================================================
; tunnel.asm — zchg:// and hdgl:// between machines over the analog link
;
; The ZCHG Hole idea (names and lattice content asked of a peer and answered
; by it) carried by the soundcard, not by IP: line-out -> cable -> the other
; machine's input, on whichever carrier is chosen (rf carrier waterfall is
; the one meant for it: the whole band, keyed, sounding like hiss).
;
;   zchg://<name>              ask the peer to resolve a name it publishes
;   hdgl://<view> [args]       ask the peer for a view of its own lattice:
;                              genome, lattice, field, ring, flash
;   tunnel serve [n]           answer n requests (default 1), then return
;   tunnel name <name> <value> publish a name here (16 names)
;   tunnel mic                 listen on the mic jack instead of line in
;   tunnel loop <url>          the whole round trip in software: a self-test
;
; Every request and every answer is a sealed say frame (say key: the seal,
; tag and Hamming code are say's). Words:
;   request  "Q <url>"
;   answer   "A <i>/<m> <url>" newline <part i of m of the answer>
; A view's text is what the command prints on the serving machine, caught
; as it is printed and cut into parts that fit one frame.
; ============================================================================

TN_NAMES    equ 16
TN_NAMEW    equ 32                       ; name bytes
TN_VALW     equ 96                       ; value bytes
TN_CAP      equ 24576                    ; caught text (a visitor's run: ~70 exports)
TN_URL      equ 96
TN_PART     equ SAY_MAX - TN_URL - 12    ; answer text a frame

section .text

; tn_cmd: rsi = line ("tunnel …")
tn_cmd:
    push rbx
    push r12
    add  rsi, 6
    call tn_skip
    mov  r12, rsi
    cmp  dword [r12], 'name'
    je   .name
    cmp  dword [r12], 'loop'
    je   .loop
%ifdef HDGL_METAL
    cmp  dword [r12], 'serv'
    je   .serve
    cmp  dword [r12], 'mic'
    je   .mic
%endif
    lea  rsi, [rel tn_m_help]
    call sub_puts
    jmp  .x
.name:
    lea  rsi, [r12 + 4]
    call tn_skip
    call tn_publish
    jmp  .x
.loop:
    lea  rsi, [r12 + 4]
    call tn_skip
    mov  byte [rel tn_loop], 1
    call tn_get
    mov  byte [rel tn_loop], 0
    jmp  .x
%ifdef HDGL_METAL
.mic:
    xor  byte [rel tn_mic], 1
    lea  rsi, [rel tn_m_line]
    cmp  byte [rel tn_mic], 0
    je   .mp
    lea  rsi, [rel tn_m_mic]
.mp:call sub_puts
    jmp  .x
.serve:
    lea  rsi, [r12 + 5]
    call rf_parse_num
    cmp  eax, -1
    jne  .sn
    mov  eax, 1
.sn:mov  ebx, eax
    call tn_serve
%endif
.x: pop  r12
    pop  rbx
    ret

tn_skip:
.s: cmp  byte [rsi], ' '
    jne  .x
    inc  rsi
    jmp  .s
.x: ret

; tn_publish: rsi = "<name> <value>"
tn_publish:
    push rbx
    mov  rbx, rsi
    ; replace an existing name, else take a free slot
    lea  rdi, [rel tn_key]
    call tn_word                         ; name → tn_key
    call tn_find
    cmp  eax, -1
    jne  .put
    xor  eax, eax
.f: lea  rdx, [rel tn_tab]
    imul ecx, eax, TN_NAMEW + TN_VALW
    cmp  byte [rdx + rcx], 0
    je   .put
    inc  eax
    cmp  eax, TN_NAMES
    jb   .f
    lea  rsi, [rel tn_m_full]
    call sub_puts
    jmp  .x
.put:
    imul ecx, eax, TN_NAMEW + TN_VALW
    lea  rdi, [rel tn_tab]
    add  rdi, rcx
    push rdi
    lea  rsi, [rel tn_key]
    mov  ecx, TN_NAMEW
    rep  movsb
    pop  rdi
    add  rdi, TN_NAMEW
    mov  rsi, [rel tn_rest]
    call tn_skip
    mov  ecx, TN_VALW - 1
.v: mov  al, [rsi]
    test al, al
    jz   .vd
    stosb
    inc  rsi
    loop .v
.vd:mov  byte [rdi], 0
    lea  rsi, [rel tn_m_pub]
    call sub_puts
    lea  rsi, [rel tn_key]
    call sub_puts
    mov  al, 10
    call sub_putc
.x: pop  rbx
    ret

; tn_word: rsi → first word into rdi (TN_NAMEW, zero padded); tn_rest = after
tn_word:
    push rdi
    xor  eax, eax
    mov  ecx, TN_NAMEW
    rep  stosb
    pop  rdi
    xor  ecx, ecx
.c: mov  al, [rsi]
    test al, al
    jz   .d
    cmp  al, ' '
    je   .d
    cmp  ecx, TN_NAMEW - 1
    jae  .s
    mov  [rdi + rcx], al
    inc  ecx
.s: inc  rsi
    jmp  .c
.d: mov  [rel tn_rest], rsi
    ret

; tn_find: tn_key → eax = slot or -1
tn_find:
    xor  eax, eax
.n: imul ecx, eax, TN_NAMEW + TN_VALW
    lea  rsi, [rel tn_tab]
    add  rsi, rcx
    lea  rdi, [rel tn_key]
    cmp  byte [rsi], 0
    je   .nx
    mov  ecx, TN_NAMEW
    repe cmpsb
    je   .x
.nx:inc  eax
    cmp  eax, TN_NAMES
    jb   .n
    mov  eax, -1
.x: ret

; tn_get: rsi = url. Ask, then wait for the parts of the answer.
tn_get:
    push rbx
    push r12
    ; the url, up to the end of the line
    lea  rdi, [rel tn_url]
    xor  ecx, ecx
.u: mov  al, [rsi + rcx]
    test al, al
    jz   .ud
    cmp  ecx, TN_URL - 1
    jae  .ud
    mov  [rdi + rcx], al
    inc  ecx
    jmp  .u
.ud:mov  byte [rdi + rcx], 0
    test ecx, ecx
    jz   .help
    ; "Q <url>"
    lea  rdi, [rel tn_words]
    mov  word [rdi], 'Q '
    add  rdi, 2
    lea  rsi, [rel tn_url]
    call tn_cpz
    mov  dword [rel tn_parts], 0
    mov  dword [rel tn_seen], 0
    lea  rsi, [rel tn_m_ask]
    call sub_puts
    lea  rsi, [rel tn_url]
    call sub_puts
    mov  al, 10
    call sub_putc
    lea  rsi, [rel tn_words]
    call tn_emit                         ; loop mode: the peer answers inside
%ifdef HDGL_METAL
    cmp  byte [rel tn_loop], 0
    jne  .done
    ; listen for the answer's parts
    mov  ebx, 8                          ; up to 8 listens of 10 s
.l: mov  eax, [rel tn_parts]
    test eax, eax
    jz   .ln
    cmp  [rel tn_seen], eax
    jae  .done
.ln:dec  ebx
    js   .none
    call tn_listen
    cmp  byte [rel say_got], 0
    je   .l
    lea  rsi, [rel say_plain + 1]
    call tn_take
    jmp  .l
.none:
    lea  rsi, [rel tn_m_none]
    call sub_puts
%endif
.done:
    pop  r12
    pop  rbx
    ret
.help:
    lea  rsi, [rel tn_m_help]
    call sub_puts
    jmp  .done

; tn_cpz: rsi → rdi, zero included; rdi left on the zero
tn_cpz:
.c: mov  al, [rsi]
    mov  [rdi], al
    test al, al
    jz   .x
    inc  rsi
    inc  rdi
    jmp  .c
.x: ret

; tn_take: rsi = opened words. An answer to our url: print its part.
tn_take:
    cmp  word [rsi], 'A '
    jne  .x
    add  rsi, 2
    call tn_num                          ; i
    mov  r8d, eax
    cmp  byte [rsi], '/'
    jne  .x
    inc  rsi
    call tn_num                          ; m
    mov  [rel tn_parts], eax
    cmp  byte [rsi], ' '
    jne  .x
    inc  rsi
    ; the url must be ours
    lea  rdi, [rel tn_url]
.c: mov  al, [rdi]
    test al, al
    jz   .e
    cmp  al, [rsi]
    jne  .x
    inc  rsi
    inc  rdi
    jmp  .c
.e: cmp  byte [rsi], 10
    jne  .x
    inc  rsi
    inc  dword [rel tn_seen]
    push rsi
    lea  rsi, [rel tn_m_ans]
    call sub_puts
    mov  eax, r8d
    call sub_putdec
    mov  al, '/'
    call sub_putc
    mov  eax, [rel tn_parts]
    call sub_putdec
    lea  rsi, [rel tn_m_ans2]
    call sub_puts
    pop  rsi
    call sub_puts
    mov  al, 10
    call sub_putc
.x: ret

tn_num:
    xor  eax, eax
.d: movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .x
    imul eax, eax, 10
    add  eax, ecx
    inc  rsi
    jmp  .d
.x: ret

; tn_emit: rsi = words. Metal: seal and send (twice). Loop mode: seal, through
; the software modem and back, open, and hand to whichever side it is for.
tn_emit:
    push rbx
    mov  rbx, rsi
    call say_init
    cmp  byte [rel tn_loop], 0
    je   .air
    mov  rsi, rbx
    call say_build
    mov  byte [rel say_quiet], 1
    mov  eax, [rel say_seq]
    call rf_loop1
    call say_rx
    mov  byte [rel say_quiet], 0
    mov  byte [rel rf_custom], 0
    cmp  byte [rel say_got], 0
    je   .lost
    lea  rsi, [rel say_plain + 1]
    cmp  word [rsi], 'Q '
    jne  .ans
    call tn_answer                       ; the "peer" (this same machine)
    jmp  .x
.ans:
    call tn_take
    jmp  .x
.lost:
    lea  rsi, [rel tn_m_lost]
    call sub_puts
    jmp  .x
.air:
%ifdef HDGL_METAL
    mov  rsi, rbx
    call say_send
%endif
.x: pop  rbx
    ret

%ifdef HDGL_METAL
; tn_listen: one listen of 10 s, quietly; say_got set if words opened
tn_listen:
    mov  byte [rel say_got], 0
    mov  byte [rel say_quiet], 1
    lea  rsi, [rel tn_a_line]
    cmp  byte [rel tn_mic], 0
    je   .r
    lea  rsi, [rel tn_a_mic]
.r: call rf_recv_cmd
    mov  byte [rel say_quiet], 0
    ret

; tn_serve: ebx = requests to answer (each wait up to 20 listens of 10 s)
tn_serve:
    push r12
    lea  rsi, [rel tn_m_serve]
    call sub_puts
.q: test ebx, ebx
    jz   .x
    mov  r12d, 20
.l: dec  r12d
    js   .idle
    call tn_listen
    cmp  byte [rel say_got], 0
    je   .l
    lea  rsi, [rel say_plain + 1]
    cmp  word [rsi], 'Q '
    jne  .l
    lea  rdi, [rel tn_req]               ; keep the request: the drain below
    mov  ecx, SAY_MAX + 2                ; overwrites say_plain
    rep  movsb
    ; the asker plays every frame twice: let its second copy end before
    ; answering, or the two would cross on a half-duplex link
    mov  byte [rel say_got], 0
    mov  byte [rel say_quiet], 1
    lea  rsi, [rel tn_a_drain]
    cmp  byte [rel tn_mic], 0
    je   .dr
    lea  rsi, [rel tn_a_drainm]
.dr:call rf_recv_cmd
    mov  byte [rel say_quiet], 0
    lea  rsi, [rel tn_req]
    call tn_answer
    dec  ebx
    jmp  .q
.idle:
    lea  rsi, [rel tn_m_idle]
    call sub_puts
.x: pop  r12
    ret
%endif

; tn_answer: rsi = "Q <url>" → the answer, in parts, through tn_emit.
; The whole request (a world line can fill a say frame) is kept in tn_areq
; and answered from there; tn_aurl, its first TN_URL - 1 bytes, heads each
; part.
tn_answer:
    push rbx
    push r12
    push r13
    add  rsi, 2
    push rsi
    lea  rdi, [rel tn_areq]
    xor  ecx, ecx
.q: mov  al, [rsi + rcx]
    mov  [rdi + rcx], al
    test al, al
    jz   .qd
    inc  ecx
    cmp  ecx, SAY_MAX
    jb   .q
    mov  byte [rdi + rcx], 0
.qd:pop  rsi
    lea  rdi, [rel tn_aurl]
    xor  ecx, ecx
.u: mov  al, [rsi + rcx]
    mov  [rdi + rcx], al
    test al, al
    jz   .ud
    inc  ecx
    cmp  ecx, TN_URL - 1
    jb   .u
    mov  byte [rdi + rcx], 0
.ud:
    lea  rsi, [rel tn_m_asked]
    call sub_puts
    lea  rsi, [rel tn_aurl]
    call sub_puts
    mov  al, 10
    call sub_putc
    ; the answer's text → tn_cap / tn_capn
    mov  dword [rel tn_capn], 0
    lea  rsi, [rel tn_areq]
    cmp  dword [rsi], 'zchg'
    jne  .h
    cmp  word [rsi + 4], ':/'
    jne  .h
    cmp  byte [rsi + 6], '/'
    jne  .h
    add  rsi, 7
    lea  rdi, [rel tn_key]
    call tn_word
    call tn_find
    cmp  eax, -1
    je   .noname
    imul ecx, eax, TN_NAMEW + TN_VALW
    lea  rsi, [rel tn_tab + TN_NAMEW]
    add  rsi, rcx
    call tn_capstr
    jmp  .send
.noname:
    lea  rsi, [rel tn_m_noname]
    call tn_capstr
    jmp  .send
.h: cmp  dword [rsi], 'hdgl'
    jne  .bad
    cmp  word [rsi + 4], ':/'
    jne  .bad
    cmp  byte [rsi + 6], '/'
    jne  .bad
    add  rsi, 7
    call tn_view
    jmp  .send
.bad:
    lea  rsi, [rel tn_m_scheme]
    call tn_capstr
.send:
    ; parts of TN_PART bytes
    mov  eax, [rel tn_capn]
    test eax, eax
    jnz  .ne
    lea  rsi, [rel tn_m_empty]
    call tn_capstr
    mov  eax, [rel tn_capn]
.ne:add  eax, TN_PART - 1
    xor  edx, edx
    mov  ecx, TN_PART
    div  ecx
    mov  r12d, eax                       ; m
    xor  ebx, ebx                        ; i - 1
.p: cmp  ebx, r12d
    jae  .x
    lea  rdi, [rel tn_words]
    mov  word [rdi], 'A '
    add  rdi, 2
    lea  eax, [rbx + 1]
    call rf_utoa
    mov  byte [rdi], '/'
    inc  rdi
    mov  eax, r12d
    call rf_utoa
    mov  byte [rdi], ' '
    inc  rdi
    lea  rsi, [rel tn_aurl]
    call tn_cpz
    mov  byte [rdi], 10
    inc  rdi
    imul eax, ebx, TN_PART
    lea  rsi, [rel tn_cap]
    add  rsi, rax
    mov  ecx, [rel tn_capn]
    sub  ecx, eax
    cmp  ecx, TN_PART
    jbe  .c
    mov  ecx, TN_PART
.c: rep  movsb
    mov  byte [rdi], 0
    lea  rsi, [rel tn_words]
    call tn_emit
    inc  ebx
    jmp  .p
.x: pop  r13
    pop  r12
    pop  rbx
    ret

; tn_capstr: rsi = zero-terminated text → appended to tn_cap
tn_capstr:
.c: mov  al, [rsi]
    test al, al
    jz   .x
    call tn_capc
    inc  rsi
    jmp  .c
.x: ret

; tn_capc: al → tn_cap (bounded); the hook sub_putc calls while catching
tn_capc:
    push rcx
    push rdx
    cmp  al, 13
    je   .x
    mov  ecx, [rel tn_capn]
    cmp  ecx, TN_CAP - 1
    jae  .x
    lea  rdx, [rel tn_cap]
    mov  [rdx + rcx], al
    inc  dword [rel tn_capn]
.x: pop  rdx
    pop  rcx
    ret

; tn_view: rsi = "<view> [args]" → the view's printed text into tn_cap
tn_view:
    push rbx
    mov  rbx, rsi
    lea  rdi, [rel tn_line]              ; a command line of our own
    call tn_cpz
    lea  rsi, [rel tn_line]
    mov  byte [rel io_catch], 1          ; sub_putc → tn_capc
    cmp  dword [rsi], 'geno'
    jne  .l
    mov  byte [rsi + 6], 0               ; asked from outside: never `genome hw`
    call fs_genome_cmd                   ;   (the census stays on its machine)
    jmp  .d
.l: cmp  dword [rsi], 'latt'
    jne  .f
    call chk_lattice
    jmp  .d
.f: cmp  dword [rsi], 'fiel'
    jne  .r
    call chk_field
    jmp  .d
.r: cmp  dword [rsi], 'ring'
    jne  .fl
    call chk_ring
    jmp  .d
.fl:cmp  dword [rsi], 'flas'
    jne  .om
    call chk_flash
    jmp  .d
.om:
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    cmp  dword [rsi], 'worl'             ; hdgl://world <visitor> <line>
    jne  .om2
    add  rsi, 5
    call wd_visit
    jmp  .d
.om2:
%endif
%endif
    cmp  dword [rsi], 'omeg'             ; hdgl://omega: the volume's one string
    jne  .no
    call ph_say
    jmp  .d
.no:mov  byte [rel io_catch], 0
    lea  rsi, [rel tn_m_noview]
    call tn_capstr
.d: mov  byte [rel io_catch], 0
    pop  rbx
    ret

tn_m_help:  db "zchg://<name> | hdgl://genome|lattice|field|ring|flash|omega | tunnel serve [n] | tunnel name <name> <value> | tunnel mic | tunnel loop <url>",10
            db "  asks the other machine over the analog link (rf carrier waterfall is the one for it); words sealed with say's key",10,0
tn_m_ask:   db "[tunnel] asking ",0
tn_m_asked: db "[tunnel] asked for ",0
tn_m_ans:   db "[tunnel] answer ",0
tn_m_ans2:  db ":",10,0
tn_m_none:  db "[tunnel] no answer came back",10,0
tn_m_lost:  db "[tunnel] a frame did not survive the trip",10,0
tn_m_serve: db "[tunnel] serving zchg:// and hdgl:// on the analog link",10,0
tn_m_idle:  db "[tunnel] nobody asked: stopped serving",10,0
tn_m_pub:   db "[tunnel] published zchg://",0
tn_m_full:  db "[tunnel] all 16 names taken",10,0
tn_m_noname: db "no such name here (tunnel name <name> <value> publishes one)",0
tn_m_scheme: db "only zchg:// and hdgl:// are carried",0
tn_m_noview: db "views: genome, lattice, field, ring, flash, omega, world",0
tn_m_empty: db "(nothing)",0
%ifdef HDGL_METAL
tn_m_line:  db "[tunnel] listening on line in",10,0
tn_m_mic:   db "[tunnel] listening on the mic jack",10,0
tn_a_line:  db "10",0
tn_a_mic:   db "10 mic",0
tn_a_drain: db "3",0
tn_a_drainm: db "3 mic",0
%endif

section .bss
alignb 8
tn_rest:   resq 1
tn_capn:   resd 1
tn_parts:  resd 1
tn_seen:   resd 1
tn_loop:   resb 1
tn_mic:    resb 1
tn_key:    resb TN_NAMEW
tn_url:    resb TN_URL
tn_aurl:   resb TN_URL
tn_areq:   resb SAY_MAX + 4              ; the whole request
tn_words:  resb SAY_MAX + 8
tn_req:    resb SAY_MAX + 8
HIRES tn_tab, TN_NAMES * (TN_NAMEW + TN_VALW)
HIRES tn_cap, TN_CAP
section .text
section .text
HIRES tn_line, 256                         ; (high bss: low memory is full)
