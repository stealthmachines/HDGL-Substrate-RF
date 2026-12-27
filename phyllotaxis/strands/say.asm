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
; Frame (its own rf packet, only as long as the words; symbol = message number):
;   0 'SAY1'  4 number  8 sender  12 length  13 words (sealed)  13+len tag
;   tag = phimix(key, bytes 0..12+len), 16 bytes, checked before opening.
; Sealing is additive (byte + keystream mod 256), keystream = phimix(key,
; "say:" | number | sender). On the air each 4 bits ride one symbol as a
; Hamming(7,4) word over the 7 tones: any one tone wrong in a symbol is
; corrected (the real cable's errors are single weak tones).
; ============================================================================

SAY_MAX     equ 227                      ; 13 + 227 + 16 = 256
SAY_SEALED  equ SAY_MAX

section .text

say_init:
    cmp  byte [rel say_ready], 0
    jne  .x
    mov  byte [rel say_ready], 1
    call rf_sh_init
%ifdef HDGL_METAL
    call hw_rdtsc                        ; this boot's sender id
%else
    rdtsc                                ; this boot's sender id   ; gate-ok: hosted build only
%endif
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

; say_tag: block rsi, ecx = bytes covered → say_t (16 bytes) = phimix(key, block)
say_tag:
    lea  rdi, [rel say_key]
    mov  rdx, rsi
    mov  esi, 32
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
    movzx ecx, byte [rel rf_plain + 12]
    lea  rsi, [rel say_ks]
    lea  rdi, [rel rf_plain + 13]
    jrcxz .sd
.s: mov  al, [rsi]
    add  [rdi], al                       ; additive seal
    inc  rsi
    inc  rdi
    loop .s
.sd:
    movzx ecx, byte [rel rf_plain + 12]
    add  ecx, 13
    mov  ebx, ecx
    lea  rsi, [rel rf_plain]
    call say_tag
    lea  rsi, [rel say_t]
    lea  rdi, [rel rf_plain]
    add  rdi, rbx
    mov  ecx, 16
    rep  movsb
    add  ebx, 16
    mov  [rel say_pktlen], ebx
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
    mov  byte [rel say_got], 0
    call say_init
    movzx ebx, byte [rel zd_out + 12]
    cmp  ebx, SAY_MAX
    jbe  .lok
    mov  ebx, SAY_MAX
.lok:
    lea  ecx, [rbx + 13]
    lea  rsi, [rel zd_out]
    call say_tag
    lea  rsi, [rel say_t]                ; constant time: every byte compared
    lea  rdi, [rel zd_out + 13]
    add  rdi, rbx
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
    cmp  byte [rel say_quiet], 0
    jne  .done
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
    movzx edx, byte [rel zd_out + 12]
    cmp  edx, SAY_MAX
    jbe  .l
    mov  edx, SAY_MAX
.l: lea  rsi, [rel say_ks]
    lea  rdi, [rel say_plain + 1]
    lea  rbx, [rel zd_out + 13]
    xor  ecx, ecx
.o: cmp  ecx, edx
    jae  .oe
    mov  al, [rbx + rcx]
    sub  al, [rsi + rcx]                 ; additive open
    mov  [rdi + rcx], al
    inc  ecx
    jmp  .o
.oe:mov  byte [rdi + rcx], 0
    mov  byte [rel say_got], 1
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    cmp  word [rel say_plain + 1], 0x5701 ; a world beacon: where someone is
    jne  .ow
    call wd_seen
    jmp  .done
.ow:cmp  byte [rel tn_loop], 0           ; a visitor's line for the world, on
    jne  .ow2                            ;   whichever link it came: answered
    lea  rsi, [rel say_plain + 1]        ;   on the link say picks
    lea  rdi, [rel say_m_qw]
    mov  ecx, say_m_qwl
    repe cmpsb
    jne  .ow2
    lea  rsi, [rel say_plain + 1]
    lea  rdi, [rel tn_req]
    mov  ecx, SAY_MAX + 2
    rep  movsb
    lea  rsi, [rel tn_req]
    call tn_answer
    jmp  .done
.ow2:
%endif
%endif
    cmp  byte [rel say_quiet], 0
    jne  .done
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
    call say_send
    jmp  .x
%elifdef HDGL_INNER
    mov  rsi, r12
    call say_hand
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
; say_send: rsi = words → sealed, then it flows (README owed item 1: any
; channel carries any other's glyphs). The census genome picks the channel
; it starts on: bit 0 of the time stamp, 0 the soundcard, 1 the cable. Like water,
; a channel that is not there is passed by and the frame takes the other.
; The same sealed frame rides either; the far end opens it the same way.
say_send:
    push rbx
    call say_init
    call say_build
    lea  rsi, [rel say_m_sending]
    call sub_puts
    mov  eax, [rel say_seq]
    call sub_putdec
    mov  al, 10
    call sub_putc
    pop  rbx
%ifndef NO_OVERLORD
    call au_probe                        ; which channels are there
    xor  ecx, ecx                        ; bit 0 sound, bit 1 cable
    cmp  dword [rel au_hda_bdf], -1
    jne  .snd
    cmp  dword [rel au_ac97_bdf], -1
    je   .nos
.snd:or  ecx, 1
.nos:cmp byte [rel ov_up], 0
    je   .pick
    or   ecx, 2
.pick:
    cmp  byte [rel say_via], 2           ; an answer goes back the way its
    jne  .gen                            ;   question came (the cable)
    test ecx, 2
    jnz  say_cable
.gen:
    push rdx
    call hw_rdtsc                        ; this moment's first channel, not the
    pop  rdx                             ;   genome's (that would name the machine)
    and  eax, 1
    test ecx, ecx
    jz   say_tx                          ; neither: the soundcard says why
    bt   eax, 0
    jnc  .s0
    test ecx, 2                          ; this moment says cable
    jnz  say_cable
    lea  rsi, [rel say_m_flow_s]
    call sub_puts
    jmp  say_tx
.s0:test ecx, 1                          ; genome says sound
    jnz  say_tx
    lea  rsi, [rel say_m_flow_c]
    call sub_puts
    jmp  say_cable

; say_cable: the sealed frame in rf_plain on the cable, Ethernet 0x88B5,
; kind 0x5A: length (2 bytes) at 15, the frame from 17. Once: the cable
; checks its own frames.
say_cable:
    lea  rsi, [rel say_m_cable]
    call sub_puts
    mov  al, 0x5A
    call ov_hdr
    mov  ecx, [rel say_pktlen]
    mov  [OV_TXB + 15], cx
    push rcx
    lea  rsi, [rel rf_plain]
    mov  edi, OV_TXB + 17
    rep  movsb
    pop  rcx
    add  ecx, 17
    jmp  ov_send
%endif
; say_tx: the sealed frame in rf_plain (say_pktlen) played twice
say_tx:
    push rbx
    mov  eax, [rel rf_plain + 4]         ; the frame's own number (ours, or the inner OS's)
    mov  [rel say_txseq], eax
    mov  ebx, 2
.tx:
    mov  byte [rel rf_custom], 1
    mov  eax, [rel say_txseq]
    lea  rdi, [rel say_arg]
    call rf_utoa
    mov  byte [rdi], 0
    lea  rsi, [rel say_arg]
    call rf_send_cmd
    dec  ebx
    jnz  .tx
    mov  byte [rel rf_custom], 0
    pop  rbx
    ret

hear_cmd:                                ; rsi = line ("hear …")
    add  rsi, 4
    call say_init
    jmp  rf_recv_cmd
%endif

%ifdef HDGL_INNER
; say_hand: inside the TempleOS face. The frame is sealed here, with this
; OS's own secret, then handed byte by byte to the face's lattice port 0xEB
; (0xEC = done); the OS outside the face plays it on the cable twice. The
; outside never sees the words, only the sealed frame.
say_hand:
    push rbx
    call say_init
    call say_build
    mov  ecx, [rel say_pktlen]
    lea  rsi, [rel rf_plain]
.o: lodsb
    out  0xEB, al   ; gate-ok: inner = the face's own code; the face's machine answers it
    loop .o
    mov  al, 1
    out  0xEC, al   ; gate-ok: inner = the face's own code; the face's machine answers it
    mov  byte [rel rf_custom], 0
    lea  rsi, [rel say_m_hand]
    call sub_puts
    mov  eax, [rel say_seq]
    call sub_putdec
    lea  rsi, [rel say_m_hand2]
    call sub_puts
    pop  rbx
    ret
%endif

say_m_hand:  db "[say] sealed inside TempleOS as message #",0
say_m_hand2: db ", handed to the lattice outside to play on the cable",10,0
say_m_cable: db "[say] flowing over the cable",10,0
say_m_flow_s:db "[say] the genome picked the cable; it is not up, so the frame flows to the soundcard",10,0
say_m_flow_c:db "[say] the genome picked the soundcard; there is none, so the frame flows to the cable",10,0
say_m_help:  db "say <words> | say key <secret> | say loop <words> | hear [secs] [mic]",10,0
say_m_pub:   db "[say] no secret set yet: the key comes from the link's public secret, so anyone running this OS can read it. 'say key <secret>' on both ends",10,0
say_m_key:   db "[say] secret set (the other end needs the same one)",10,0
say_m_sending: db "[say] sealed as message #",0
say_m_from:  db "[say] ",0
say_m_qw:    db "Q hdgl://world "          ; a visitor's line for the world
say_m_qwl   equ $ - say_m_qw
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
say_pktlen:    resd 1
say_txseq:     resd 1
say_from:      resd 1
say_seq:       resd 1
say_last_from: resd 1
say_last_seq:  resd 1
say_ready:     resb 1
say_default:   resb 1
rf_custom:     resb 1
say_quiet:     resb 1
say_got:       resb 1
say_via:       resb 1                ; 2: the frame being opened came by cable
section .text
