; ============================================================================
; say.asm — words between machines over the lattice's own analog link
;
;   say <words>        seal the words and send them as an rf frame through the
;                      soundcard (line-out -> cable -> the other machine's input),
;                      twice, so one damaged copy does not lose them
;   hear [secs] [mic]  listen; a sealed frame that opens is printed as
;                      "[say] <from> #<n>: <words>"; a frame whose seal does
;                      not open is reported and dropped
;   say key <secret>   both ends set the same secret; until then the key comes
;                      from the link's public secret (anyone running this OS can
;                      read it: say so plainly)
;   say loop <words>   the whole path in software (seal, modulate, demodulate,
;                      open), no soundcard: a self-test anywhere
;
; Frame (one 256-byte rf block, symbol = message number):
;   0  'SAY1'   4 number   8 sender   12 length + words (sealed, 12..239)
;   240..255 tag = phimix(key, bytes 0..239)
; Sealing is additive (byte + keystream mod 256), keystream = phimix(key,
; "say:" | number | sender); the tag is checked before anything is opened.
; ============================================================================

SAY_MAX     equ 200
SAY_SEALED  equ 228                      ; bytes 12..239

section .text

say_init:
    cmp  byte [rel say_ready], 0
    jne  .x
    mov  byte [rel say_ready], 1
    call rf_sh_init
    rdtsc                                ; this boot's sender id
    mov  ecx, eax
    shr  rdx, 3
    add  ecx, edx
    imul ecx, ecx, 0x9E3779B1
    mov  [rel say_from], ecx
    lea  rsi, [rel rf_secret]            ; default key: the link's public secret
    mov  ecx, rf_secret_len
    call say_setkey
    mov  byte [rel say_default], 1
.x: ret

; say_setkey: rsi = secret, ecx = length → say_key (the rf link's own key kept)
say_setkey:
    push rbx
    lea  rdi, [rel say_save]             ; zh_session writes zh_key: keep the link's
    lea  rbx, [rel zh_key]
    mov  rax, [rbx]
    mov  [rdi], rax
    mov  rax, [rbx + 8]
    mov  [rdi + 8], rax
    mov  rax, [rbx + 16]
    mov  [rdi + 16], rax
    mov  rax, [rbx + 24]
    mov  [rdi + 24], rax
    mov  rdi, rsi
    mov  esi, ecx
    mov  rdx, 0x31594153                 ; "SAY1"
    call zh_session
    lea  rsi, [rel zh_key]
    lea  rdi, [rel say_key]
    mov  ecx, 32
    rep  movsb
    lea  rsi, [rel say_save]
    lea  rdi, [rel zh_key]
    mov  ecx, 32
    rep  movsb
    mov  byte [rel say_default], 0
    pop  rbx
    ret

; say_stream: keystream for block rdi's header → say_ks (228 bytes)
say_stream:
    mov  dword [rel say_msg], ':yas'     ; "say:"
    mov  eax, [rdi + 4]
    mov  [rel say_msg + 4], eax
    mov  eax, [rdi + 8]
    mov  [rel say_msg + 8], eax
    lea  rdi, [rel say_key]
    mov  esi, 32
    lea  rdx, [rel say_msg]
    mov  ecx, 12
    lea  rax, [rel say_ks]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], SAY_SEALED
    jmp  zh_phimix

; say_tag: block rsi → say_t (16 bytes) = phimix(key, block[0..239])
say_tag:
    lea  rdi, [rel say_key]
    mov  rdx, rsi
    mov  esi, 32
    mov  ecx, 240
    lea  rax, [rel say_t]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    jmp  zh_phimix

; say_build: rsi = words → rf_plain holds the sealed frame, rf_custom set
say_build:
    push rbx
    mov  rbx, rsi
    lea  rdi, [rel rf_plain]
    xor  eax, eax
    mov  ecx, 256 / 4
    rep  stosd
    lea  rdi, [rel rf_plain]
    mov  dword [rdi], 0x31594153         ; "SAY1"
    inc  dword [rel say_seq]
    mov  eax, [rel say_seq]
    mov  [rdi + 4], eax
    mov  eax, [rel say_from]
    mov  [rdi + 8], eax
    xor  ecx, ecx                        ; words in at 13
.c: mov  al, [rbx + rcx]
    test al, al
    jz   .e
    cmp  ecx, SAY_MAX
    jae  .e
    mov  [rdi + 13 + rcx], al
    inc  ecx
    jmp  .c
.e: mov  [rdi + 12], cl
    call say_stream                      ; rdi = rf_plain
    lea  rsi, [rel say_ks]
    lea  rdi, [rel rf_plain + 12]
    mov  ecx, SAY_SEALED
.s: mov  al, [rsi]
    add  [rdi], al                       ; additive seal
    inc  rsi
    inc  rdi
    loop .s
    lea  rsi, [rel rf_plain]
    call say_tag
    lea  rsi, [rel say_t]
    lea  rdi, [rel rf_plain + 240]
    mov  ecx, 16
    rep  movsb
    mov  byte [rel rf_custom], 1
    pop  rbx
    ret

; say_rx: after a frame came off the air into zd_out. eax = 1 if it was a
; say frame (printed or reported), 0 if it is something else.
say_rx:
    cmp  dword [rel zd_out], 0x31594153
    je   .say
    xor  eax, eax
    ret
.say:
    push rbx
    call say_init
    lea  rsi, [rel zd_out]
    call say_tag
    lea  rsi, [rel say_t]                ; constant time: every byte compared
    lea  rdi, [rel zd_out + 240]
    xor  eax, eax
    xor  ecx, ecx
.t: mov  dl, [rsi + rcx]
    sub  dl, [rdi + rcx]
    or   al, dl
    inc  ecx
    cmp  ecx, 16
    jb   .t
    test al, al
    jz   .open
    lea  rsi, [rel say_m_bad]
    call sub_puts
    jmp  .done
.open:
    mov  eax, [rel zd_out + 8]           ; the same words twice: print once
    cmp  eax, [rel say_last_from]
    jne  .new
    mov  eax, [rel zd_out + 4]
    cmp  eax, [rel say_last_seq]
    jne  .new
    lea  rsi, [rel say_m_dup]
    call sub_puts
    jmp  .done
.new:
    mov  eax, [rel zd_out + 8]
    mov  [rel say_last_from], eax
    mov  eax, [rel zd_out + 4]
    mov  [rel say_last_seq], eax
    lea  rdi, [rel zd_out]
    call say_stream
    lea  rsi, [rel say_ks]
    lea  rdi, [rel say_plain]
    lea  rbx, [rel zd_out + 12]
    xor  ecx, ecx
.o: mov  al, [rbx + rcx]
    sub  al, [rsi + rcx]                 ; additive open
    mov  [rdi + rcx], al
    inc  ecx
    cmp  ecx, SAY_SEALED
    jb   .o
    movzx ecx, byte [rel say_plain]
    cmp  ecx, SAY_MAX
    jbe  .l
    mov  ecx, SAY_MAX
.l: mov  byte [rdi + 1 + rcx], 0
    lea  rsi, [rel say_m_from]
    call sub_puts
    mov  eax, [rel zd_out + 8]
    call sub_puthex32
    lea  rsi, [rel say_m_num]
    call sub_puts
    mov  eax, [rel zd_out + 4]
    call sub_putdec
    lea  rsi, [rel say_m_col]
    call sub_puts
    lea  rsi, [rel say_plain + 1]
    call sub_puts
    mov  al, 10
    call sub_putc
.done:
    mov  eax, 1
    pop  rbx
    ret

; say_cmd: rsi = line ("say …")
say_cmd:
    push rbx
    push r12
    add  rsi, 3
.sk:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sk
.w: mov  r12, rsi
    call say_init
    cmp  byte [r12], 0
    je   .help
    cmp  dword [r12], 'key '
    je   .key
    cmp  dword [r12], 'loop'
    je   .loop
%ifdef HDGL_METAL
    mov  rsi, r12
    call say_build
    lea  rsi, [rel say_m_sending]
    call sub_puts
    mov  eax, [rel say_seq]
    call sub_putdec
    mov  al, 10
    call sub_putc
    mov  ebx, 2                          ; twice: one damaged copy loses nothing
.tx:
    mov  byte [rel rf_custom], 1
    mov  eax, [rel say_seq]
    lea  rdi, [rel say_arg]
    call rf_utoa
    mov  byte [rdi], 0
    lea  rsi, [rel say_arg]
    call rf_send_cmd
    dec  ebx
    jnz  .tx
    mov  byte [rel rf_custom], 0
    jmp  .x
%else
    jmp  .help
%endif
.key:
    lea  rsi, [r12 + 4]
    xor  ecx, ecx
.kl:cmp  byte [rsi + rcx], 0
    je   .kd
    inc  ecx
    jmp  .kl
.kd:test ecx, ecx
    jz   .help
    call say_setkey
    lea  rsi, [rel say_m_key]
    call sub_puts
    jmp  .x
.loop:
    lea  rsi, [r12 + 4]
.ls:cmp  byte [rsi], ' '
    jne  .lg
    inc  rsi
    jmp  .ls
.lg:call say_build
    mov  eax, [rel say_seq]
    call rf_loop1                        ; seal → tones → back off the "air"
    call say_rx
    mov  byte [rel rf_custom], 0
    jmp  .x
.help:
    lea  rsi, [rel say_m_help]
    call sub_puts
    cmp  byte [rel say_default], 0
    je   .x
    lea  rsi, [rel say_m_pub]
    call sub_puts
.x: pop  r12
    pop  rbx
    ret

%ifdef HDGL_METAL
hear_cmd:                                ; rsi = line ("hear …")
    add  rsi, 4
    call say_init
    jmp  rf_recv_cmd
%endif

say_m_help:  db "say <words> | say key <secret> | say loop <words> | hear [secs] [mic]",10,0
say_m_pub:   db "[say] no secret set yet: the key comes from the link's public secret, so anyone running this OS can read it. 'say key <secret>' on both ends",10,0
say_m_key:   db "[say] secret set (the other end needs the same one)",10,0
say_m_sending: db "[say] sealed and sending twice as message #",0
say_m_from:  db "[say] ",0
say_m_num:   db " #",0
say_m_col:   db ": ",0
say_m_bad:   db "[say] a frame arrived whose seal does not open (another secret, or damaged on the way): dropped",10,0
say_m_dup:   db "[say] (the second copy of that message)",10,0

section .bss
alignb 8
say_key:       resb 32
say_save:      resb 32
say_msg:       resb 16
say_t:         resb 16
say_ks:        resb SAY_SEALED
say_plain:     resb SAY_SEALED + 4
say_arg:       resb 16
say_from:      resd 1
say_seq:       resd 1
say_last_from: resd 1
say_last_seq:  resd 1
say_ready:     resb 1
say_default:   resb 1
rf_custom:     resb 1
section .text
