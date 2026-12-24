; ============================================================================
; rf_shell.asm — Gate 4 shell surface for layer 8:
;
;   rf loop [n]        modulate frame n, feed the PCM straight back into
;                      rf_demod_poll (software loopback), reconstruct, compare
;                      (no n: frames 0..3, one of each ΔΩ kind)
;   rf send [n] [ac97] [44]   (METAL) play frame n through the soundcard; the
;                      receiver reads the samples back out of the DMA ring
;                      as the engine consumes them, reconstructs, compares
;   rf regs            the /dev/rf_audio register view
;   rf cal [44] [ac97] (METAL) Gate 3 calibration ladder
;
; Frame n carries block n of a 256-byte text stream, ΔΩ-coded against the
; shared dictionary with ZCHG-hole's predictive residual coder. n mod 4 picks
; how far the block is from its prediction: 0 equal (EXACT), 1 one span
; changed (RUN), 2 a few bytes changed (SPARSE), 3 unrelated bytes (RAW).
; ============================================================================

RF_DICT_BLOCKS equ 16
RF_CAP_ADDR    equ 0x0D00000            ; METAL: receiver capture, 1.5 MB

section .text

; rf_sh_init: session key, dictionary, receiver buffer (once)
rf_sh_init:
    cmp  dword [rel rf_ready], 0
    jne  .x
    mov  dword [rel rf_ready], 1
    push rbx
    push r12
%ifdef HDGL_METAL
    mov  qword [rel rf_cap], RF_CAP_ADDR
%else
    lea  rax, [rel rf_cap_space]
    mov  [rel rf_cap], rax
%endif
    ; session: secret "zchg-rf-link", nonce = 'S0' rung tag
    lea  rdi, [rel rf_secret]
    mov  esi, rf_secret_len
    mov  rdx, 0x3053                     ; "S0"
    call zh_session
    ; dictionary: 16 text blocks, each "zchg:// rung Sk f=… Hz slot=j ;" padded
    lea  rax, [rel rf_dict]
    mov  [rel zd_dict], rax
    mov  qword [rel zd_dict_len], RF_DICT_BLOCKS * 256
    xor  ebx, ebx
.b:
    mov  eax, ebx
    shl  eax, 8
    lea  rdi, [rel rf_dict]
    add  rdi, rax
    mov  r12, rdi
    mov  ecx, 256
    mov  al, '.'
    rep  stosb
    mov  rdi, r12
    lea  rsi, [rel rf_d1]                ; "zchg:// rung S"
    call rf_cpy
    mov  eax, ebx
    and  eax, 7
    cmp  eax, 7
    jne  .r
    xor  eax, eax
.r:
    mov  ecx, eax                        ; rung 0..6
    add  al, '0'
    stosb
    lea  rsi, [rel rf_d2]                ; " f="
    call rf_cpy
    mov  eax, 375                        ; f0·2^k in Hz at 48 kHz = 375·2^k / 2
    shl  eax, cl
    shr  eax, 1
    call rf_utoa
    lea  rsi, [rel rf_d3]                ; " Hz slot="
    call rf_cpy
    mov  eax, ebx
    call rf_utoa
    lea  rsi, [rel rf_d4]                ; " phi-lattice frame text ;"
    call rf_cpy
    inc  ebx
    cmp  ebx, RF_DICT_BLOCKS
    jb   .b
    pop  r12
    pop  rbx
.x:
    ret

; rf_cpy: rsi = zero-terminated string → [rdi], rdi advances
rf_cpy:
    lodsb
    test al, al
    jz   .x
    stosb
    jmp  rf_cpy
.x:
    ret

; rf_utoa: eax → decimal at [rdi], rdi advances
rf_utoa:
    push rbx
    push rcx
    push rdx
    lea  rbx, [rel rf_num + 15]
    mov  ecx, 10
.d:
    xor  edx, edx
    div  ecx
    add  dl, '0'
    dec  rbx
    mov  [rbx], dl
    test eax, eax
    jnz  .d
    lea  rcx, [rel rf_num + 15]
.c:
    mov  al, [rbx]
    stosb
    inc  rbx
    cmp  rbx, rcx
    jb   .c
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; rf_block: eax = n → rf_plain (256 bytes), rf_kind = n mod 4
rf_block:
    cmp  byte [rel rf_custom], 0         ; a say frame: rf_plain is already the block
    je   .std
    mov  dword [rel rf_kind], 3
    ret
.std:
    push rbx
    mov  ebx, eax
    and  eax, 3
    mov  [rel rf_kind], eax
    cmp  eax, 3
    je   .raw
    ; start from the block the coder will predict first for this symbol
    mov  eax, ebx
    xor  ecx, ecx
    call zd_pred
    lea  rsi, [rel zd_predb]
    lea  rdi, [rel rf_plain]
    mov  ecx, 256
    rep  movsb
    mov  eax, [rel rf_kind]
    test eax, eax
    jz   .x
    cmp  eax, 1
    je   .run
    ; SPARSE: 6 bytes changed, 37 apart
    xor  ecx, ecx
    lea  rdi, [rel rf_plain]
.sp:
    imul edx, ecx, 37
    add  edx, 11
    mov  al, bl
    add  al, cl
    xor  al, 0x5A
    xor  [rdi + rdx], al
    or   byte [rdi + rdx], 1             ; never leave the byte as it was
    inc  ecx
    cmp  ecx, 6
    jb   .sp
    jmp  .x
.run:
    ; RUN: one span rewritten with a status line
    lea  rdi, [rel rf_plain + 96]
    lea  rsi, [rel rf_runtxt]
    call rf_cpy
    mov  eax, ebx
    call rf_utoa
    mov  al, ';'
    stosb
    jmp  .x
.raw:
    ; RAW: 256 bytes the dictionary has never seen: phimix(key, "raw" | n)
    mov  dword [rel rf_msg], 'raw.'
    mov  [rel rf_msg + 4], ebx
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel rf_msg]
    mov  ecx, 8
    lea  rax, [rel rf_plain]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 256
    call zh_phimix
.x:
    pop  rbx
    ret

; rf_prepare: eax = n, ecx = rate. Block, ΔΩ packet, frame, receiver reset.
rf_prepare:
    push rbx
    push r12
    mov  ebx, eax
    mov  r12d, ecx
    call rf_sh_init
    mov  eax, r12d
    call rf_init
    mov  eax, ebx
    call rf_block
    mov  byte [rel rf_fec], 0
    cmp  byte [rel rf_custom], 0
    je   .zd
    mov  byte [rel rf_fec], 1            ; say: its own short packet, Hamming-coded
    lea  rsi, [rel rf_plain]
    lea  rdi, [rel zd_pkt]
    mov  ecx, [rel say_pktlen]
    mov  eax, ecx
    rep  movsb
    jmp  .pk
.zd:
    mov  eax, ebx
    lea  rsi, [rel rf_plain]
    call zd_encode
.pk:
    mov  [rel rf_pktlen], eax
    mov  eax, ebx
    lea  rsi, [rel zd_pkt]
    mov  edx, [rel rf_pktlen]
    call rf_frame
    mov  qword [rel rf_tx_i], 0
    mov  eax, r12d
    shr  eax, 2                          ; quarter second of silence each side
    mov  [rel rf_lead], rax
    mov  eax, [rel rf_nsym]
    mov  ecx, RF_SYM
    cmp  byte [rel rf_carrier], 1
    jne  .sw
    mov  ecx, ST_SYM
.sw:cmp  byte [rel rf_carrier], 2
    jne  .sh
    mov  ecx, WF_SYM
.sh:imul rax, rcx
    add  rax, [rel rf_lead]
    mov  [rel rf_total], rax             ; lead + symbols (tail added by player)
    mov  dword [rel rf_rx_good], 0
    call rf_rx_reset
    mov  [rel rf_cur], ebx
    pop  r12
    pop  rbx
    ret

; rf_put_q: the link quality: SNR in dB (tones) or preamble match in % (static)
rf_put_q:
    mov  eax, [rel rf_regs + RF_SNR]
    shr  eax, 16
    call sub_putdec
    lea  rsi, [rel rf_m_db]
    cmp  byte [rel rf_carrier], 0
    je   .p
    lea  rsi, [rel rf_m_pct]
.p: jmp  sub_puts

; rf_verify: after the receiver ran. eax = 1 if frame n came back bit-exact.
rf_verify:
    xor  eax, eax
    cmp  dword [rel rf_rx_good], 0
    je   .x
    mov  eax, [rel rf_cur]
    cmp  rax, [rel rf_rx_symbol]
    jne  .no
    lea  rsi, [rel zd_out]
    lea  rdi, [rel rf_plain]
    mov  ecx, 256
    repe cmpsb
    jne  .no
    mov  eax, 1
    ret
.no:
    xor  eax, eax
.x:
    ret

; rf_report: one line for frame rf_cur; eax = verify result
rf_report:
    push rbx
    mov  ebx, eax
    lea  rsi, [rel rf_m_fr]
    call sub_puts
    mov  eax, [rel rf_cur]
    call sub_putdec
    cmp  dword [rel zd_pkt], 'SAY1'      ; sealed words: no dOmega kind
    jne  .kind
    lea  rsi, [rel rf_m_saykind]
    call sub_puts
    jmp  .pkt
.kind:
    lea  rsi, [rel rf_m_kind]
    call sub_puts
    lea  rsi, [rel zd_pkt]
    movzx eax, byte [rsi]                ; flag the coder chose
    and  eax, 3
    lea  rsi, [rel rf_kname]
    lea  rsi, [rsi + rax*8]
    call sub_puts
    lea  rsi, [rel rf_m_k]
    call sub_puts
    movzx eax, byte [rel zd_pkt + 1]
    call sub_putdec
.pkt:
    lea  rsi, [rel rf_m_pkt]
    call sub_puts
    mov  eax, [rel rf_pktlen]
    call sub_putdec
    lea  rsi, [rel rf_m_frm]
    call sub_puts
    mov  eax, [rel rf_txn]
    call sub_putdec
    lea  rsi, [rel rf_m_sym]
    call sub_puts
    mov  eax, [rel rf_nsym]
    call sub_putdec
    lea  rsi, [rel rf_m_atom]
    call sub_puts
    mov  eax, [rel rf_regs + RF_ATOM]
    call sub_putdec
    lea  rsi, [rel rf_m_chk]
    call sub_puts
    mov  eax, [rel rf_txn]
    lea  rdx, [rel rf_txb]
    mov  eax, [rdx + rax - 8]            ; first 4 check bytes, LE
    call sub_puthex32
    lea  rsi, [rel rf_m_off]
    call sub_puts
    mov  eax, [rel rf_regs + RF_OFFSET]
    call sub_putdec
    lea  rsi, [rel rf_m_snr]
    cmp  byte [rel rf_carrier], 0
    je   .snr
    lea  rsi, [rel rf_m_match]
.snr:
    call sub_puts
    call rf_put_q
    mov  eax, [rel rf_cur]
    call rf_flash_line
    lea  rsi, [rel rf_m_ok]
    test ebx, ebx
    jnz  .p
    lea  rsi, [rel rf_m_fail]
.p:
    call sub_puts
    pop  rbx
    ret

; rf_flash: eax = n → flash_capture of frame n: (a, b) = FIRE^n (a0, b0)
; from L4's seed; k = ⌊Λφ(a)⌋, N = b² + ab − a² (= N0·(−1)^n), r = {Λφ(a)}·10^6.
; Λφ is exact for n ≤ 40 (a < 2^33, fx_lambda's range); past it each FIRE
; adds exactly one to Λφ in the limit a(n+1)/a(n) → φ, so Λφ(a_n) is taken
; as Λφ(a_40) + (n − 40).
rf_flash:
    push rbx
    push r12
    mov  r12d, eax
    mov  rax, [rel fl_a0]
    mov  rbx, [rel fl_b0]
    test rax, rax
    jnz  .s
    mov  eax, 1                          ; no L4 run yet: the ladder's (1, 1)
    mov  ebx, 1
.s:
    push rax
    push rbx
    call norm_ab_flash                   ; N0
    mov  [rel rf_fN], rax
    pop  rbx
    pop  rax
    mov  ecx, r12d
    cmp  ecx, 40
    jbe  .f
    mov  ecx, 40
.f:
    test ecx, ecx
    jz   .l
    lea  rdx, [rax + rbx]                ; FIRE (a, b) → (a + b, a)
    mov  rbx, rax
    mov  rax, rdx
    neg  qword [rel rf_fN]               ; N alternates sign with each FIRE
    dec  ecx
    jmp  .f
.l:
    call fx_lambda                       ; Q30
    mov  ecx, r12d
    sub  ecx, 40
    jbe  .k
    mov  edx, ecx                        ; the FIREs past 40
    shl  rdx, 30
    add  rax, rdx
    test ecx, 1
    jz   .k
    neg  qword [rel rf_fN]
.k:
    mov  rdx, rax
    sar  rdx, 30
    mov  [rel rf_fk], rdx
    and  eax, (1 << 30) - 1
    imul rax, rax, 1000000
    shr  rax, 30
    mov  [rel rf_fr], rax
    pop  r12
    pop  rbx
    ret

; rf_putsdec: rax signed
rf_putsdec:
    test rax, rax
    jns  .p
    push rax
    mov  al, '-'
    call sub_putc
    pop  rax
    neg  rax
.p:
    jmp  sub_putdec

; rf_flash_line: " flash k=.. N=.. r=.." for frame eax
rf_flash_line:
    call rf_flash
    lea  rsi, [rel rf_m_fk]
    call sub_puts
    mov  rax, [rel rf_fk]
    call rf_putsdec
    lea  rsi, [rel rf_m_fn]
    call sub_puts
    mov  rax, [rel rf_fN]
    call rf_putsdec
    lea  rsi, [rel rf_m_frr]
    call sub_puts
    mov  rax, [rel rf_fr]
    jmp  sub_putdec

; rf_parse_num: rsi = text → eax = number (or −1 if none), rsi past it
rf_parse_num:
.sk:
    cmp  byte [rsi], ' '
    jne  .s
    inc  rsi
    jmp  .sk
.s:
    movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .none
    xor  eax, eax
.d:
    movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .x
    imul eax, eax, 10
    add  eax, ecx
    inc  rsi
    jmp  .d
.none:
    mov  eax, -1
.x:
    ret

; rf_loop1: eax = n. Software loopback of one frame. eax = 1 if bit-exact.
rf_loop1:
    push rbx
    push r12
    mov  ecx, 48000
    call rf_prepare
    mov  r12, [rel rf_total]
    add  r12, [rel rf_lead]              ; + tail
.c:
    test r12, r12
    jz   .d
    mov  ebx, 1024
    cmp  r12, rbx
    jae  .g
    mov  ebx, r12d
.g:
    lea  rdi, [rel rf_pcm]
    mov  ecx, ebx
    call rf_gen
    call rf_addnoise
    lea  rsi, [rel rf_pcm]
    mov  ecx, ebx
    call rf_demod_poll
    sub  r12, rbx
    jmp  .c
.d:
    call rf_verify
    mov  ebx, eax
    call rf_report
    mov  eax, ebx
    pop  r12
    pop  rbx
    ret

; rf_addnoise: ebx frames in rf_pcm get white noise of RMS rf_lnoise (the
; software loop's stand-in for a weak cable)
rf_addnoise:
    cmp  dword [rel rf_lnoise], 0
    je   .x
    push rbx
    lea  rdi, [rel rf_pcm]
.n: test ebx, ebx
    jz   .d
    push rdi
    call st_noise
    pop  rdi
    movsxd rax, eax
    imul rax, [rel rf_noise_q]
    sar  rax, 20
    movsx edx, word [rdi]
    add  eax, edx
    cmp  eax, 32767
    jle  .l
    mov  eax, 32767
.l: cmp  eax, -32767
    jge  .k
    mov  eax, -32767
.k: mov  [rdi], ax
    mov  [rdi + 2], ax
    add  rdi, 4
    dec  ebx
    jmp  .n
.d: pop  rbx
.x: ret

; rf_carrier_cmd: rsi → "carrier [static|tones]"
rf_carrier_cmd:
    add  rsi, 7
.s: cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .s
.w: cmp  dword [rsi], 'stat'
    jne  .t
    mov  byte [rel rf_carrier], 1
.t: cmp  dword [rsi], 'tone'
    jne  .wf
    mov  byte [rel rf_carrier], 0
.wf:cmp  dword [rsi], 'wate'
    jne  .show
    mov  byte [rel rf_carrier], 2
.show:
    cmp  byte [rel rf_carrier], 1
    je   st_show
    cmp  byte [rel rf_carrier], 2
    je   wf_show
    lea  rsi, [rel rf_m_tones]
    jmp  sub_puts

; rf_cmd: rsi = line ("rf …")
rf_cmd:
    push rbx
    push r12
    lea  r12, [rsi + 2]
.sk:
    cmp  byte [r12], ' '
    jne  .w
    inc  r12
    jmp  .sk
.w:
    cmp  dword [r12], 'loop'
    je   .loop
    cmp  dword [r12], 'regs'
    je   .regs
    cmp  dword [r12], 'carr'
    je   .carrier
    cmp  dword [r12], 'nois'
    je   .noise
%ifdef HDGL_METAL
    cmp  dword [r12], 'send'
    je   .send
    cmp  word [r12], 'ge'
    je   .get
    cmp  dword [r12], 'recv'
    je   .recv
    cmp  word [r12], 'ca'
    jne  .h
    mov  rsi, r12
    sub  rsi, 2                          ; as_rf_cmd skips "rf" itself
    call as_rf_cmd
    jmp  .x
.h:
%endif
    lea  rsi, [rel rf_m_help]
    call sub_puts
    jmp  .x
.loop:
    lea  rsi, [r12 + 4]
    call rf_parse_num
    cmp  eax, -1
    jne  .one
    xor  ebx, ebx                        ; 0..3: one frame of each kind
    xor  r12d, r12d                      ; passes
.all:
    mov  eax, ebx
    call rf_loop1
    add  r12d, eax
    inc  ebx
    cmp  ebx, 4
    jb   .all
    lea  rsi, [rel rf_m_sum]
    call sub_puts
    mov  eax, r12d
    call sub_putdec
    lea  rsi, [rel rf_m_sum2]
    call sub_puts
    jmp  .x
.one:
    call rf_loop1
    jmp  .x
.carrier:
    mov  rsi, r12
    call rf_carrier_cmd
    jmp  .x
.noise:
    lea  rsi, [r12 + 5]
    call rf_parse_num
    cmp  eax, -1
    jne  .nz
    xor  eax, eax
.nz:mov  [rel rf_lnoise], eax
    imul rax, rax, 28
    mov  [rel rf_noise_q], rax
    lea  rsi, [rel rf_m_noise]
    call sub_puts
    mov  eax, [rel rf_lnoise]
    call sub_putdec
    mov  al, 10
    call sub_putc
    jmp  .x
.regs:
    call rf_sh_init
    call rf_show_regs
    jmp  .x
%ifdef HDGL_METAL
.send:
    lea  rsi, [r12 + 4]
    call rf_send_cmd
    jmp  .x
.get:
    lea  rsi, [r12 + 3]
    call rf_get_cmd
    jmp  .x
.recv:
    lea  rsi, [r12 + 4]
    call rf_recv_cmd
%endif
.x:
    pop  r12
    pop  rbx
    ret

; rf_show_regs: the /dev/rf_audio register view
rf_show_regs:
    push rbx
    cmp  dword [rel rf_regs + RF_MAGIC], 'RFAU'
    je   .s
    mov  eax, 48000
    call rf_init_regs
.s:
    xor  ebx, ebx
.r:
    lea  rsi, [rel rf_rnames]
    imul eax, ebx, 8
    add  rsi, rax
    call sub_puts
    lea  rdx, [rel rf_regs]
    mov  eax, [rdx + rbx*4]
    cmp  ebx, 1                          ; F0, BAUD, SNR are Q16
    je   .q
    cmp  ebx, 3
    je   .q
    cmp  ebx, 5
    je   .q
    test ebx, ebx
    jz   .hx
    call sub_putdec
    jmp  .n
.hx:
    call sub_puthex32
    jmp  .n
.q:
    mov  ecx, eax
    shr  eax, 16
    call sub_putdec
    mov  al, '.'
    call sub_putc
    mov  eax, ecx                        ; 3 decimals of the fraction
    and  eax, 0xFFFF
    imul eax, eax, 1000
    shr  eax, 16
    cmp  eax, 100
    jae  .q2
    push rax
    mov  al, '0'
    call sub_putc
    pop  rax
    cmp  eax, 10
    jae  .q2
    push rax
    mov  al, '0'
    call sub_putc
    pop  rax
.q2:
    call sub_putdec
.n:
    mov  al, 10
    call sub_putc
    inc  ebx
    cmp  ebx, RF_REGS_SZ / 4 - 1
    jb   .r
    pop  rbx
    ret

%ifdef HDGL_METAL
; rf_send_cmd: rsi = "[n] [ac97] [44]". Plays frame n through the card;
; au_play hands every engine-consumed stretch of the ring to rf_rx_feed.
rf_send_cmd:
    push rbx
    push r12
    call rf_parse_num
    mov  ebx, eax
    cmp  ebx, -1
    jne  .o
    xor  ebx, ebx
.o:
    mov  r12, rsi
    xor  ecx, ecx                        ; bit0 ac97, bit1 44.1 kHz, bit2 line
    mov  byte [rel au_in_mic], 0
.op:
    cmp  byte [r12], 0
    je   .go
    cmp  dword [r12], 'ac97'
    jne  .o4
    or   ecx, 1
.o4:
    cmp  word [r12], '44'
    jne  .ol
    or   ecx, 2
.ol:
    cmp  dword [r12], 'line'
    jne  .om
    or   ecx, 4
.om:
    cmp  word [r12], 'mi'
    jne  .on
    cmp  byte [r12+2], 'c'
    jne  .on
    mov  byte [rel au_in_mic], 1
.on:
    inc  r12
    jmp  .op
.go:
    mov  r12d, ecx
    mov  dword [rel au_rate], 48000
    test r12d, 2
    jz   .r
    mov  dword [rel au_rate], 44100
.r:
    push rbx
    mov  ebx, r12d                       ; as_card: ebx bit0 = AC'97
    call as_card
    pop  rbx
    test eax, eax
    jz   .x
    call as_show
    mov  eax, ebx
    mov  ecx, [rel au_rate]
    call rf_prepare
    mov  rax, [rel rf_lead]
    mov  [rel au_lead], rax
    mov  [rel au_tail], rax
    mov  rax, [rel rf_total]
    mov  [rel au_total], rax
    lea  rax, [rel rf_gen]
    mov  [rel au_gen], rax
    lea  rax, [rel rf_rx_feed]
    mov  [rel au_rx], rax
    movzx eax, word [0x7FEC]
    mov  [rel au_ptt_port], eax
    test r12d, 4
    jnz  .line
    call au_play
    mov  [rel rf_regs + RF_UNDER], eax
    jmp  .played
.line:
    ; line-out -> cable -> line-in on this same machine: play and record at
    ; once; the receiver hears only what the ADC recorded
    call rf_listen_prep                  ; noise, onset, "[rx] listening ..."
    lea  rax, [rel rf_rx_feed]
    mov  [rel au_rx], rax
    lea  rax, [rel rf_rx_isdone]
    mov  [rel au_rx_done], rax
    call hda_or_97_rec_start
    mov  dword [rel au_rec_last], 0
    mov  byte [rel au_duplex], 1
    call au_play
    mov  byte [rel au_duplex], 0
    mov  [rel rf_regs + RF_UNDER], eax
    mov  eax, [rel au_rate]              ; keep listening up to 1 s more
    mov  [rel au_rec_limit], rax
    mov  qword [rel au_rec_frames], 0
.tail:
    call rf_rx_isdone
    test eax, eax
    jnz  .tdone
    lea  rdi, [rel sub_lattice]
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    OVTICK
    call au_rec_poll
    mov  rax, [rel au_rec_limit]
    cmp  [rel au_rec_frames], rax
    jb   .tail
.tdone:
    call hda_or_97_rec_stop
    lea  rsi, [rel rf_m_heard]
    call sub_puts
    mov  rax, [rel rf_ncap]
    call sub_putdec
    lea  rsi, [rel rf_m_heard2]
    call sub_puts
    mov  eax, [rel au_peak]
    call sub_putdec
    mov  al, 10
    call sub_putc
.played:
    mov  qword [rel au_rx], 0
    mov  qword [rel au_rx_done], 0
    lea  rsi, [rel rf_m_play]
    call sub_puts
    mov  eax, [rel rf_regs + RF_UNDER]
    call sub_putdec
    test r12d, 4
    jz   .ring
    mov  al, 10                          ; line: the [rx] line said what it heard
    call sub_putc
    jmp  .ver
.ring:
    lea  rsi, [rel rf_m_play2]
    call sub_puts
    mov  rax, [rel rf_ncap]
    call sub_putdec
    lea  rsi, [rel rf_m_play3]
    call sub_puts
.ver:
    call rf_verify
    mov  ebx, eax
    call rf_report
    test ebx, ebx
    jz   .x
    call rf_store
.x:
    pop  r12
    pop  rbx
    ret

; ── persistence: the HDGL-SQL store (runtime's `sql`, via header +64) ───────
; Table rf (n PK, k, nq, r, sym, atom, dlt): frame n's flash_capture triple and
; the ΔΩ packet the receiver took off the air, as hex text.
RF_VSEND equ 0xEFF000                    ; the store module's console vector

; rf_sink: the store's console routine while the payload talks to it.
; Captures into rf_sqlout when rf_sqlcap is set, otherwise the console.
rf_sink:
    cmp  byte [rel rf_sqlcap], 0
    jne  .c
    jmp  [rel io_putc]
.c:
    push rcx
    push rdx
    mov  ecx, [rel rf_sqln]
    cmp  ecx, RF_SQLOUT - 1
    jae  .x
    lea  rdx, [rel rf_sqlout]
    mov  [rdx + rcx], al
    inc  ecx
    mov  byte [rdx + rcx], 0
    mov  [rel rf_sqln], ecx
.x:
    pop  rdx
    pop  rcx
    ret

; rf_sql: rsi = "sql …" line → the store, its reply captured in rf_sqlout.
; eax = 1 if the runtime has the store (header +64 set).
rf_sql:
    mov  rax, [rel sub_sqlcall]
    test rax, rax
    jz   .x
    push rbx
    lea  rax, [rel rf_sink]
    mov  [RF_VSEND], rax
    mov  dword [rel rf_sqln], 0
    mov  byte [rel rf_sqlout], 0
    mov  byte [rel rf_sqlcap], 1
    call [rel sub_sqlcall]
    mov  byte [rel rf_sqlcap], 0
    pop  rbx
    mov  eax, 1
.x:
    ret

; rf_sql_ready: open the store and the table once. eax = 1 ok.
rf_sql_ready:
    cmp  dword [rel rf_sqlok], 0
    jne  .ok
    lea  rsi, [rel rf_q_open]
    call rf_sql
    test eax, eax
    jz   .no
    cmp  dword [rel rf_sqlout], 'stor'   ; "store: ..." = the store is open
    jne  .refused
    lea  rsi, [rel rf_q_create]
    call rf_sql
    mov  dword [rel rf_sqlok], 1
.ok:
    mov  eax, 1
    ret
.refused:
    lea  rsi, [rel rf_m_notst]
    call sub_puts
    lea  rsi, [rel rf_sqlout]            ; the store's own reason (the runtime
    cmp  byte [rsi], 0                   ;   prints its own, uncaptured)
    jne  .r
    lea  rsi, [rel rf_m_above]
.r:
    call rf_puts_line
    xor  eax, eax
    ret
.no:
    lea  rsi, [rel rf_m_nosql]
    call sub_puts
    xor  eax, eax
    ret

; rf_hex: rsi = bytes, ecx = count → hex at [rdi], rdi advances
rf_hex:
    test ecx, ecx
    jz   .x
    movzx eax, byte [rsi]
    mov  edx, eax
    shr  eax, 4
    mov  al, [abs rf_hexd + rax]
    stosb
    and  edx, 15
    mov  al, [abs rf_hexd + rdx]
    stosb
    inc  rsi
    dec  ecx
    jmp  rf_hex
.x:
    ret

; rf_store: the frame the receiver just took (rf_rx_symbol, rf_rxb) as row n
rf_store:
    push rbx
    call rf_sql_ready
    test eax, eax
    jz   .x
    mov  eax, [rel rf_cur]
    call rf_flash
    lea  rdi, [rel rf_sqlbuf]
    lea  rsi, [rel rf_q_ins]             ; "sql INSERT OR REPLACE INTO rf VALUES ("
    call rf_cpy
    mov  eax, [rel rf_cur]
    call rf_utoa
    mov  al, ','
    stosb
    mov  rax, [rel rf_fk]
    call rf_stoa
    mov  al, ','
    stosb
    mov  rax, [rel rf_fN]
    call rf_stoa
    mov  al, ','
    stosb
    mov  eax, [rel rf_fr]
    call rf_utoa
    mov  al, ','
    stosb
    mov  eax, [rel rf_rx_symbol]
    call rf_utoa
    mov  al, ','
    stosb
    movzx eax, byte [rel rf_rxb + 2]
    call rf_utoa
    mov  ax, ",'"
    stosw
    lea  rsi, [rel rf_rxb + 13]
    movzx ecx, word [rel rf_rxb + 3]
    call rf_hex
    mov  ax, "')"
    stosw
    xor  eax, eax
    stosb
    lea  rsi, [rel rf_sqlbuf]
    call rf_sql
    lea  rsi, [rel rf_m_stored]
    call sub_puts
    mov  eax, [rel rf_cur]
    call sub_putdec
    lea  rsi, [rel rf_m_stored2]
    call sub_puts
    lea  rsi, [rel rf_sqlout]            ; the store's own answer
    call rf_puts_line
.x:
    pop  rbx
    ret

; rf_puts_line: first line of rsi, then newline
rf_puts_line:
.l:
    mov  al, [rsi]
    test al, al
    jz   .n
    cmp  al, 13
    je   .n
    cmp  al, 10
    je   .n
    call sub_putc
    inc  rsi
    jmp  .l
.n:
    mov  al, 10
    jmp  sub_putc

; rf_stoa: rax signed → decimal at [rdi]
rf_stoa:
    test rax, rax
    jns  .p
    mov  byte [rdi], '-'
    inc  rdi
    neg  rax
.p:
    jmp  rf_utoa

; rf_get_cmd: rsi = "n". Reads row n back out of the store, decodes the ΔΩ
; packet, and compares with block n.
rf_get_cmd:
    push rbx
    push r12
    call rf_parse_num
    mov  ebx, eax
    cmp  ebx, -1
    jne  .o
    xor  ebx, ebx
.o:
    call rf_sh_init
    call rf_sql_ready
    test eax, eax
    jz   .x
    lea  rdi, [rel rf_sqlbuf]
    lea  rsi, [rel rf_q_sel]             ; "sql SELECT k, nq, r, sym, atom, dlt FROM rf WHERE n = "
    call rf_cpy
    mov  eax, ebx
    call rf_utoa
    xor  eax, eax
    stosb
    lea  rsi, [rel rf_sqlbuf]
    call rf_sql
    lea  rsi, [rel rf_m_row]
    call sub_puts
    mov  eax, ebx
    call sub_putdec
    lea  rsi, [rel rf_m_row2]
    call sub_puts
    lea  rsi, [rel rf_sqlout]
    call rf_puts_line
    ; fields: k|nq|r|sym|atom|hex
    lea  rsi, [rel rf_sqlout]
    mov  ecx, 3
.sk:                                     ; skip k, nq, r
    lodsb
    test al, al
    jz   .bad
    cmp  al, '|'
    jne  .sk
    dec  ecx
    jnz  .sk
    call rf_parse_num
    cmp  eax, -1
    je   .bad
    mov  r12d, eax                       ; symbol
    cmp  byte [rsi], '|'
    jne  .bad
    inc  rsi
.sa:
    lodsb
    test al, al
    jz   .bad
    cmp  al, '|'
    jne  .sa
    ; hex → rf_pkt_in
    lea  rdi, [rel rf_pkt_in]
    xor  ecx, ecx
.h:
    call rf_nib
    jc   .hd
    mov  edx, eax
    shl  edx, 4
    inc  rsi
    call rf_nib
    jc   .bad
    or   eax, edx
    inc  rsi
    mov  [rdi + rcx], al
    inc  ecx
    cmp  ecx, RF_MAXB
    jb   .h
.hd:
    mov  [rel rf_pktlen], ecx
    mov  eax, r12d
    lea  rsi, [rel rf_pkt_in]
    mov  edx, ecx
    call zd_decode
    test eax, eax
    jnz  .bad
    ; the block n stands for, regenerated here
    mov  eax, ebx
    call rf_block
    lea  rsi, [rel zd_out]
    lea  rdi, [rel rf_plain]
    mov  ecx, 256
    repe cmpsb
    jne  .bad
    cmp  r12d, ebx
    jne  .bad
    lea  rsi, [rel rf_m_got]
    call sub_puts
    mov  eax, [rel rf_pktlen]
    call sub_putdec
    lea  rsi, [rel rf_m_got2]
    call sub_puts
    lea  rsi, [rel rf_m_got3]
    call sub_puts
    jmp  .x
.bad:
    lea  rsi, [rel rf_m_getbad]
    call sub_puts
.x:
    pop  r12
    pop  rbx
    ret

; rf_nib: [rsi] hex digit → eax, CF=1 if not one
rf_nib:
    movzx eax, byte [rsi]
    sub  eax, '0'
    cmp  eax, 9
    jbe  .ok
    movzx eax, byte [rsi]
    or   eax, 0x20
    sub  eax, 'a'
    cmp  eax, 5
    ja   .no
    add  eax, 10
.ok:
    clc
    ret
.no:
    stc
    ret

; rf_recv_cmd: rsi = "[secs] [ac97] [44]". Listens on the sound card's input
; (line in, else mic): the samples the ADC wrote go to the same receiver.
; First a quarter second of the line's own noise sets the onset level.
rf_recv_cmd:
    push rbx
    push r12
    call rf_parse_num
    mov  ebx, eax
    cmp  ebx, -1
    jne  .o
    mov  ebx, 20                         ; default: listen 20 s
.o:
    mov  r12, rsi
    xor  ecx, ecx
    mov  byte [rel au_in_mic], 0
.op:
    cmp  byte [r12], 0
    je   .go
    cmp  dword [r12], 'ac97'
    jne  .o4
    or   ecx, 1
.o4:
    cmp  word [r12], '44'
    jne  .om
    or   ecx, 2
.om:
    cmp  word [r12], 'mi'
    jne  .on
    cmp  byte [r12+2], 'c'
    jne  .on
    mov  byte [rel au_in_mic], 1
.on:
    inc  r12
    jmp  .op
.go:
    mov  r12d, ecx
    mov  dword [rel au_rate], 48000
    test r12d, 2
    jz   .r
    mov  dword [rel au_rate], 44100
.r:
    push rbx
    mov  ebx, r12d
    call as_card
    pop  rbx
    test eax, eax
    jz   .x
    call as_show
    call rf_sh_init
    mov  eax, [rel au_rate]
    call rf_init
    call rf_listen_prep
    test eax, eax
    jz   .nocap
    lea  rsi, [rel rf_m_for]
    call sub_puts
    mov  eax, ebx
    call sub_putdec
    lea  rsi, [rel rf_m_secs]
    call sub_puts
    ; listen
    call rf_rx_reset
    mov  dword [rel rf_rx_good], 0
    mov  dword [rel au_peak], 0
    lea  rax, [rel rf_rx_feed]
    mov  [rel au_rx], rax
    lea  rax, [rel rf_rx_isdone]
    mov  [rel au_rx_done], rax
    mov  eax, [rel au_rate]
    imul rax, rbx
    mov  [rel au_rec_limit], rax
    call au_record
    mov  qword [rel au_rx], 0
    mov  qword [rel au_rx_done], 0
    lea  rsi, [rel rf_m_heard]
    call sub_puts
    mov  rax, [rel au_rec_frames]
    call sub_putdec
    lea  rsi, [rel rf_m_peak]
    call sub_puts
    mov  eax, [rel au_peak]
    call sub_putdec
    mov  al, 10
    call sub_putc
    call rf_rx_diag
    cmp  dword [rel rf_st], 0
    jne  .some
    cmp  byte [rel rf_hadbad], 0         ; damaged copies, none good
    jne  .some
    lea  rsi, [rel rf_m_nothing]
    call sub_puts
    jmp  .x
.some:
    cmp  dword [rel rf_rx_good], 0
    jne  .good
    lea  rsi, [rel rf_m_rxbad]
    call sub_puts
    mov  eax, [rel rf_st]
    call sub_putdec
    lea  rsi, [rel rf_m_rxbad2]
    call sub_puts
    mov  eax, [rel rf_rxn]
    call sub_putdec
    lea  rsi, [rel rf_m_rxbad3]
    call sub_puts
    call rf_put_q
    mov  al, 10
    call sub_putc
    jmp  .x
.good:
    call say_rx                          ; words from the other machine?
    test eax, eax
    jnz  .x
    ; what came off the air, described the way rf send describes a frame
    mov  rax, [rel rf_rx_symbol]
    mov  [rel rf_cur], eax
    movzx ecx, word [rel rf_rxb + 3]
    mov  [rel rf_pktlen], ecx
    lea  rsi, [rel rf_rxb + 13]
    lea  rdi, [rel zd_pkt]
    rep  movsb
    mov  ecx, [rel rf_rxn]
    mov  [rel rf_txn], ecx
    lea  rsi, [rel rf_rxb]
    lea  rdi, [rel rf_txb]
    rep  movsb
    mov  eax, [rel rf_rxn]
    shl  eax, 3
    add  eax, 6
    xor  edx, edx
    mov  ecx, 7
    div  ecx
    add  eax, RF_PRE + 2
    mov  [rel rf_nsym], eax
    movzx eax, byte [rel rf_rxb + 2]
    mov  [rel rf_regs + RF_ATOM], eax
    mov  eax, [rel rf_cur]
    call rf_block                        ; the block that symbol stands for
    call rf_verify
    mov  ebx, eax
    call rf_report
    test ebx, ebx
    jz   .x
    call rf_store
    jmp  .x
.nocap:
    lea  rsi, [rel rf_m_nocap]
    call sub_puts
.x:
    pop  r12
    pop  rbx
    ret

; rf_rx_diag: after a listen that got past the preamble, show each tone's
; own on/off ratio (S0..S6, dB), how many false starts were skipped, and the
; bytes that came off the air, so a real cable's weak spot can be seen.
rf_rx_diag:
    cmp  dword [rel rf_st], 3
    jb   .x
    push rbx
    lea  rsi, [rel rf_m_dg1]
    call sub_puts
    xor  ebx, ebx
.r: lea  rdx, [rel rf_off]
    mov  rdx, [rdx + rbx*8]
    lea  rax, [rel rf_on]
    mov  rax, [rax + rbx*8]
    call rf_db
    call sub_putdec
    mov  al, ' '
    call sub_putc
    inc  ebx
    cmp  ebx, 7
    jb   .r
    lea  rsi, [rel rf_m_dg2]
    call sub_puts
    mov  eax, [rel rf_resyncs]
    call sub_putdec
    lea  rsi, [rel rf_m_dg3]
    call sub_puts
    xor  ebx, ebx
.h: cmp  ebx, [rel rf_rxn]
    jae  .hd
    lea  rax, [rel rf_rxb]
    movzx eax, byte [rax + rbx]
    call rf_hex2
    inc  ebx
    jmp  .h
.hd:
    mov  al, 10
    call sub_putc
    pop  rbx
.x: ret
rf_hex2:                                 ; al → two hex digits
    push rax
    shr  al, 4
    call .n
    pop  rax
.n: and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .p
    add  al, 7
.p: jmp  sub_putc

; rf_listen_prep: measure the line's own noise (4 looks of 1/16 s, nobody
; listening; the quietest counts, so a burst passing by doesn't raise it),
; set the onset level = max(64, 4 × noise), print "[rx] listening on ...".
; eax = 0 if the card can't record.
rf_listen_prep:
    push rbx
    push r12
    mov  qword [rel au_rx], 0
    mov  qword [rel au_rx_done], 0
    mov  ebx, 0x7FFFFFFF
    mov  r12d, 4
.n:
    mov  eax, [rel au_rate]
    shr  eax, 4
    mov  [rel au_rec_limit], rax
    call au_record
    test eax, eax
    jz   .x
    mov  eax, [rel au_peak]
    cmp  eax, ebx
    jae  .n2
    mov  ebx, eax
.n2:
    dec  r12d
    jnz  .n
    mov  [rel rf_noise], ebx
    lea  eax, [rbx*4]
    cmp  eax, 64
    jae  .t
    mov  eax, 64
.t:
    mov  [rel rf_onset], eax
    lea  rsi, [rel rf_m_listen]
    call sub_puts
    mov  eax, [rel au_ipin_pick]
    call sub_putdec
    lea  rsi, [rel rf_m_kline]
    cmp  dword [rel au_ipin_kind], 8
    je   .k
    lea  rsi, [rel rf_m_kmic]
    cmp  dword [rel au_ipin_kind], 0xA
    je   .k
    lea  rsi, [rel rf_m_kother]
.k:
    call sub_puts
    mov  eax, [rel rf_noise]
    call sub_putdec
    lea  rsi, [rel rf_m_onset]
    call sub_puts
    mov  eax, [rel rf_onset]
    call sub_putdec
    mov  al, 10
    call sub_putc
    mov  eax, 1
.x:
    pop  r12
    pop  rbx
    ret

hda_or_97_rec_start:
    cmp  dword [rel au_card], 2
    je   ac97_rec_start
    jmp  hda_rec_start
hda_or_97_rec_stop:
    cmp  dword [rel au_card], 2
    je   ac97_rec_stop
    jmp  hda_rec_stop

rf_rx_isdone:
    xor  eax, eax
    cmp  dword [rel rf_st], 5
    sete al
    ret

; rf_rx_feed: rsi = ring bytes the engine has consumed, ecx = frames
rf_rx_feed:
    jmp  rf_demod_poll
%endif

section .rodata
rf_secret:   db "zchg-rf-link"
rf_secret_len equ $ - rf_secret
rf_d1:       db "zchg:// rung S",0
rf_d2:       db " f=",0
rf_d3:       db " Hz slot=",0
rf_d4:       db " phi-lattice frame text ;",0
rf_runtxt:   db "status: rung lock held, frame ",0
rf_kname:    db "EXACT",0,0,0, "SPARSE",0,0, "RAW",0,0,0,0,0, "RUN",0,0,0,0,0
rf_m_saykind: db ": SAY sealed words, Hamming 7,4",0
rf_m_fr:     db "rf frame ",0
rf_m_kind:   db ": dOmega ",0
rf_m_k:      db " k=",0
rf_m_pkt:    db ", packet ",0
rf_m_frm:    db " B, frame ",0
rf_m_sym:    db " B, ",0
rf_m_atom:   db " symbols, atom ",0
rf_m_chk:    db ", check ",0
rf_m_off:    db ", offset ",0
rf_m_snr:    db ", SNR ",0
rf_m_db:     db " dB",0
rf_m_pct:    db "%",0
rf_m_noise:  db "[rf] software loop adds white noise, RMS ",0
rf_m_tones:  db "[rf] carrier = the octave ladder: 7 tones f0*2^k, on/off, 7 bits a 256-sample symbol. rf carrier static = white noise shaped by the fractal library",10,0
rf_m_match:  db ", sync match ",0
rf_m_dg1:    db "[rx] tones S0..S6 on/off dB: ",0
rf_m_dg2:    db 10,"[rx] false starts skipped ",0
rf_m_dg3:    db ", bytes off the air: ",0
rf_m_ok:     db " -> reconstructed bit-exact",10,0
rf_m_fail:   db " -> RECONSTRUCTION FAILED",10,0
rf_m_sum:    db "rf loop: ",0
rf_m_sum2:   db "/4 frames bit-exact",10,0
rf_m_play:   db "rf send: played, underruns ",0
rf_m_play2:  db ", receiver read ",0
rf_m_play3:  db " samples from the ring",10,0
rf_m_help:   db "rf loop [n] | rf regs | rf carrier [tones|waterfall|static] | rf noise [rms]"
%ifdef HDGL_METAL
             db " | rf send [n] [ac97] [44] [line] [mic] | rf recv [secs] [ac97] [44] [mic] | rf get [n] | rf cal [44] [ac97]"
%endif
             db 10,0
rf_m_fk:     db ", flash k=",0
rf_m_fn:     db " N=",0
rf_m_frr:     db " r=",0
%ifdef HDGL_METAL
rf_hexd:     db "0123456789abcdef"
rf_q_open:   db "sql open zchg-rf-link",0
rf_q_create: db "sql CREATE TABLE IF NOT EXISTS rf (n INTEGER PRIMARY KEY, k INTEGER, nq INTEGER, r INTEGER, sym INTEGER, atom INTEGER, dlt TEXT)",0
rf_q_ins:    db "sql INSERT OR REPLACE INTO rf VALUES (",0
rf_q_sel:    db "sql SELECT k, nq, r, sym, atom, dlt FROM rf WHERE n = ",0
rf_m_listen: db "[rx] listening on input pin ",0
rf_m_kline:  db " (line in), noise peak ",0
rf_m_kmic:   db " (mic), noise peak ",0
rf_m_kother: db " (input), noise peak ",0
rf_m_onset:  db ", onset level ",0
rf_m_for:    db ", for up to ",0
rf_m_secs:   db " s",10,0
rf_m_heard:  db "[rx] heard ",0
rf_m_heard2: db " samples through the line-in, peak level ",0
rf_m_peak:   db " frames, peak level ",0
rf_m_nothing: db "[rx] no frame: nothing rose above the onset level",10,0
rf_m_rxbad:  db "[rx] a signal, but no good frame (receiver state ",0
rf_m_rxbad2: db ", bytes ",0
rf_m_rxbad3: db ", preamble quality ",0
rf_m_nocap:  db "[rx] this card has no capture stream / ADC",10,0
rf_m_nosql:  db "rf: no HDGL-SQL store in this runtime",10,0
rf_m_notst:  db "rf: no store: ",0
rf_m_above:  db "the runtime said why, above",0
rf_m_stored: db "rf: frame ",0
rf_m_stored2: db " stored in HDGL-SQL table rf: ",0
rf_m_row:    db "rf get ",0
rf_m_row2:   db ": row ",0
rf_m_got:    db "rf get: dOmega packet ",0
rf_m_got2:   db " B from the store (k|N|r|symbol|atom as stored at send)",0
rf_m_got3:   db " -> decoded bit-exact",10,0
rf_m_getbad: db "rf get: NO ROW OR MISMATCH",10,0
%endif
rf_rnames:   db "MAGIC  ",0, "F0 Hz  ",0, "RATE   ",0, "BAUD   ",0
             db "BPS    ",0, "SNR dB ",0, "LOCK   ",0, "OK     ",0
             db "BAD    ",0, "UNDER  ",0, "LEN    ",0, "ATOM   ",0
             db "TXSYM  ",0, "RXSYM  ",0, "OFFSET ",0

section .bss
alignb 8
rf_ready:    resd 1
rf_lnoise:    resd 1
alignb 8
rf_noise_q:  resq 1
rf_kind:     resd 1
rf_cur:      resd 1
rf_pktlen:   resd 1
rf_total:    resq 1
rf_msg:      resq 1
rf_num:      resb 16
HIRES rf_dict, RF_DICT_BLOCKS * 256      ; (high bss: low memory is near the EBDA)
HIRES rf_sqlbuf, 1024
%ifdef HDGL_METAL
rf_pcm       equ 0x0B20000               ; 4 KB of samples, out of low memory (near the EBDA)
%else
rf_pcm:      resd 1024
%endif
rf_fk:       resq 1
rf_fN:       resq 1
rf_fr:       resq 1
%ifdef HDGL_METAL
rf_noise:    resd 1
RF_SQLOUT    equ 2048
rf_sqlok:    resd 1
rf_sqln:     resd 1
rf_sqlcap:   resb 1
alignb 8
rf_sqlout:   resb RF_SQLOUT
rf_pkt_in:   resb RF_MAXB
%endif
%ifndef HDGL_METAL
rf_cap_space: resw RF_CAPMAX
%endif
section .text
HIRES rf_plain, 256                         ; (high bss: low memory is full)
