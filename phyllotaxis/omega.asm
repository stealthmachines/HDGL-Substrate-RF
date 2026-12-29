; ============================================================================
; substrate.asm — the analog substrate entry point.
;
; This file stitches the existing, already-verified asm layers together.
; Nothing is invented here. All implementation lives in the included files.
;
;   Layer 0: layer0_ring/hdgl.asm                       Z[φ] ring (exit 161)
;   Layer 1: layer1_precision/hdgl_float4096_arith.asm  Slot4096 (213 words)
;   Layer 3: layer3_lattice/phi_lattice.asm             phi-tick/consensus
;   Layer 4: layer4_flash/ladder_min.asm                FIRE ladder (a, b, N)
;
; Three build modes, one file:
;
;   (default) STANDALONE — exactly as given: include the ring, let it run.
;       nasm -f elf64 -I layer0_ring/ layer3_lattice/substrate.asm -o s.o
;       ld s.o -o s ; ./s   →  exit 161 = floor(φ·100) from integers alone
;
;   -DHDGL_LINKED — Layers 0,1,3,4 linked into ONE hosted ELF, no libc.
;       Runs every layer check; exits 161 only if all four pass.
;
;   -DHDGL_METAL — the same code as ONE flat 64-bit payload at 0x60000.
;       boot/runtime64.asm loads it from disk in real mode, hands it the
;       COM port, and calls sub_boot before printing Router64-RF>.
;
; How the layer files stay unchanged: Layers 0 and 4 are hosted programs
; that print with Linux write and finish with Linux exit. Here their _start
; is renamed (sub_ring_init, sub_flash_ladder) and the `syscall`
; instruction is renamed to `call sub_sys`. sub_sys gives a layer the two
; calls it uses: write(1,buf,len) goes to stdout (LINKED) or COM (METAL);
; exit(code) unwinds back to whoever ran the layer and hands it `code`.
; No IDT, no rings, no interrupts.
; ============================================================================

BITS 64

%ifndef HDGL_LINKED
%ifndef HDGL_METAL
%ifndef HDGL_INNER
%define HDGL_STANDALONE
%endif
%endif
%endif

; STRAND_MASK: which strands this target carries (bit n = strand n; 0x40 =
; only the ring, for the OS inside TempleOS). 0x3F crown payload, 0x37 the
; sealed release without the hatch (strand 3), 0x40 the inner OS.
%ifndef STRAND_MASK
%define STRAND_MASK 0
%endif
%ifdef HDGL_METAL
%ifdef NO_OVERLORD
%if STRAND_MASK & 0x08
%error "STRAND_MASK carries strand 3 (the hatch) but NO_OVERLORD leaves it out"
%endif
%endif
%endif

%ifdef HDGL_STANDALONE
; ── layer 0: the ring ────────────────────────────────────────────────────────
; Include the complete, verified Z[φ] substrate as-is.
; It contains _start and will exit 161 = floor(φ·100).
%include "hdgl.asm"
%else

; ════════════════════════════════════════════════════════════════════════════
; LINKED / METAL: one binary, Layers 0,1,3,4
; ════════════════════════════════════════════════════════════════════════════
%ifdef HDGL_METAL
    org 0x60000
%endif
%ifdef HDGL_INNER
; -DHDGL_INNER — the same code as one flat binary that runs INSIDE the
; TempleOS face (its ring 0, its stack switched for ours), at guest RAM the
; face firmware keeps out of TempleOS's memory map. TempleOS calls it with
; Call(0x21100000); the command line is at 0x21000000, what it printed at
; 0x21001000 (zero-terminated), and every byte also goes out port 0xE9.
INNER_CMD   equ 0x21000000
INNER_OUT   equ 0x21001000
INNER_OUTMX equ 0xE000
INNER_STACK equ 0x210FF000
INNER_ANS   equ 0x21010000               ; the store's answer, put here from outside
    org 0x21100000
section .text
inner_hdr:
    jmp  inner_entry
    align 8
    db 'HDGLINN1'
%endif

section .text
%ifdef HDGL_METAL
; ── payload header (read by boot/runtime64.asm) ──────────────────────────────
sub_header:
    db 'HDGLSUB1'                       ; +0  magic
    dq sub_boot                         ; +8  run all layer checks at boot
    dq sub_dispatch                     ; +16 shell hook: rsi=line → eax=1 handled
io_putc: dq 0                           ; +24 runtime writes its COM putc here
    dq sub_payload_end - sub_header     ; +32 payload size in bytes
    dq sub_lattice                      ; +40 payload's own 128-slot lattice
sub_capture: dq 0                       ; +48 nonzero: every shell line goes to sub_dispatch
sub_prompt:  dq 0                       ; +56 nonzero: prompt string to print instead
sub_sqlcall: dq 0                       ; +64 runtime writes its `sql` entry here
sub_keysrc:  dq 0                       ; +72 nonzero: keys (set-1 bytes) the payload
                                        ;     read itself (USB) → runtime console
sub_gate:    dq 0                       ; +80 nonzero: the runtime's port touches go
                                        ;     here (the hardware gate), set after the census
sub_auxsink: dq 0                       ; +88 nonzero: a byte from the keyboard controller's
                                        ;     second port (any PS/2 mouse or pad) → here
    db 'SECRETS1'                       ; +96 this payload hides secrets:
sub_hide:    dq 0                       ; +104 nonzero: the next line typed is a secret
                                        ;     (a wifi key): dots on the screen, never
                                        ;     remembered, wiped once its face has it
sub_shbuf:   dq 0                       ; +112 runtime writes where its typed line sits:
                                        ;     the hatch never reads it while a face is lent
    db 'ZENREST1'                       ; +120 this payload can rest the waiting core:
    dq zen_rest                         ; +128 the runtime's prompt calls it when no key came:
                                        ;     a run of the vantage of zero (zen_rest.asm)
    db 'FOLDHK01'                       ; +136 the fold over the fabric (zen_rest.asm):
    dq zr_peer                          ; +144 fab calls it with a peer's 'F' frame (p, q, n)
    dq zr_out                           ; +152 what fab may send: this machine's folds
%else
section .data
sub_capture: dq 0
sub_prompt:  dq 0
section .text
%endif

%ifdef HDGL_METAL
; sub_gatefn: the runtime's port touch. dx = port, al/ax/eax = value, cl = op
; (0 in al, 1 out al, 2 in ax, 3 out ax, 4 in eax, 5 out eax), ch = who
; (0 the lattice, 1 the user). Keeps every register but what comes in.
sub_gatefn:
    push rbx
    mov  bl, [rel hw_who]
    mov  [rel hw_who], ch
    cmp  cl, 1
    jb   .i8
    je   .o8
    cmp  cl, 3
    jb   .i16
    je   .o16
    cmp  cl, 5
    jb   .i32
    call hw_out_eax
    jmp  .x
.i8:call hw_in_al
    jmp  .x
.o8:call hw_out_al
    jmp  .x
.i16:
    call hw_in_ax
    jmp  .x
.o16:
    call hw_out_ax
    jmp  .x
.i32:
    call hw_in_eax
.x: mov  [rel hw_who], bl
    pop  rbx
    ret
%endif

; OVTICK: long loops (record, play, face shares) keep the Overlord hatch
; answering while a remote line runs (ping, READ32 of the console output)
%macro OVTICK 0
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    call ov_tick
%endif
%endif
%endmacro

; ── the manifold: four modules around the one glyph Ω ──────────────────────
; HIRES name, bytes: a buffer in the high bss (METAL: 0x0B00000..0x0BFFFFF,
; cleared at boot with the low bss), so the low bss stays below the EBDA.
; Elsewhere it is an ordinary resb at the point of use (in a .bss section).
HI_BSS      equ 0x0B00000
HI_BSS_END  equ 0x0C00000
%assign HI_NEXT 0x0B30000               ; (0x0B00000 sine table, 0x0B10000 stepper, 0x0B20000 rf_pcm)
%macro HIRES 2
%ifdef HDGL_METAL
%1 equ HI_NEXT
%assign HI_NEXT HI_NEXT + (((%2) + 15) & ~15)
%if HI_NEXT > HI_BSS_END
%error "high bss full"
%endif
%else
%1: resb %2
%endif
%endmacro
%include "core.asm"                     ; Z[φ] ring, precision, ladder, emergence
%include "basin.asm"                    ; lattice, field, basin, all hardware
%include "strands.asm"                  ; every link: audio, tunnel, hatch, store
%include "manifold.asm"                 ; faces: operator, dialects, VT-x, TempleOS

; ════════════════════════════════════════════════════════════════════════════
; the seam: sub_run_layer / sub_sys / output
; ════════════════════════════════════════════════════════════════════════════
section .text

; sub_run_layer: rax = layer entry (a renamed _start). Saves the registers a
; caller expects kept, runs the layer, returns rax = the layer's exit code.
; r10/r11 are left as the layer last had them (ladder_min keeps a, b there).
sub_run_layer:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  [rel layer_rsp], rsp
    call rax
.back:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; sub_sys: what `syscall` means inside a layer. rax=1 write, rax=60/231 exit.
sub_sys:
    cmp  rax, 1
    je   .write
    cmp  rax, 60
    je   .exit
    cmp  rax, 231
    je   .exit
    mov  rax, -38                       ; ENOSYS: nothing else is provided
    ret
.exit:
    mov  rax, rdi
    mov  rsp, [rel layer_rsp]
    jmp  sub_run_layer.back
.write:
    push rsi
    push rdx
    mov  rcx, rdx
.wl:
    test rcx, rcx
    jz   .wd
    mov  al, [rsi]
    call sub_putc
    inc  rsi
    dec  rcx
    jmp  .wl
.wd:
    pop  rdx
    pop  rsi
    mov  rax, rdx
    ret

; sub_putc: al = byte. Honors the quiet flag. METAL turns \n into \r\n.
sub_putc:
    cmp  byte [rel io_lcap], 0           ; moire templeos let: its glyphs laid
    je   .lc                             ;   on the screen in place, not scrolled
    jmp  [rel io_lcapf]
.lc:cmp  byte [rel io_catch], 0          ; a tunnel answer being caught
    jne  tn_capc
    mov  [rel io_last], al               ; the column, for whole words (sub_puts)
    cmp  al, 10
    je   .c0
    cmp  al, 13
    je   .c0
    cmp  al, 0x0B                        ; the screen's fold
    je   .c0
    cmp  al, 8
    jne  .c1
    cmp  byte [rel io_col], 0
    je   .cx
    dec  byte [rel io_col]
    jmp  .cx
.c1:cmp  al, ' '
    jb   .cx
    inc  byte [rel io_col]
    cmp  byte [rel io_col], 80
    jb   .cx
.c0:mov  byte [rel io_col], 0
.cx:
    cmp  byte [rel io_quiet], 0
    jne  .q
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r11
%ifdef HDGL_METAL
    cmp  al, 10
    jne  .one
    mov  al, 13
    call [rel io_putc]
    mov  al, 10
.one:
    call [rel io_putc]
%elifdef HDGL_INNER
    out  0xE9, al                        ; the face's console node   ; gate-ok: inner = the face's own code; the face's machine answers it
    mov  ecx, [rel inner_outn]
    cmp  ecx, INNER_OUTMX - 1
    jae  .q2
    mov  [INNER_OUT + rcx], al
    inc  dword [rel inner_outn]
.q2:
%else
    mov  [rel io_byte], al
    mov  eax, 1
    mov  edi, 1
    lea  rsi, [rel io_byte]
    mov  edx, 1
    db   0x0F, 0x05                     ; the real syscall (hosted build)
%endif
    pop  r11
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
.q:
    ret

; sub_puts: rsi = zero-terminated string
sub_puts:
    push rax
    push rsi
    push rcx
    push rdx
.l:
    mov  al, [rsi]
    test al, al
    jz   .d
    cmp  al, ' '                         ; a word starting: whole on this line,
    jbe  .p                              ;   or whole on the next (never cut at
    cmp  byte [rel io_last], ' '         ;   the screen's edge)
    ja   .p
    cmp  byte [rel io_catch], 0
    jne  .p
%ifndef HDGL_METAL
    jmp  .p                              ; (hosted: lines as written)
%endif
    xor  ecx, ecx
.wl:cmp  byte [rsi + rcx], ' '
    jbe  .we
    inc  ecx
    jmp  .wl
.we:cmp  ecx, 80                         ; longer than a line: it has to break
    jae  .p
    movzx edx, byte [rel io_col]
    test edx, edx
    jz   .p
    add  edx, ecx
    cmp  edx, 80
    jbe  .p
    mov  al, 0x0B                        ; folded on the screen only: the serial
    call sub_putc                        ;   line and the hatch keep their lines
    mov  al, [rsi]
.p: call sub_putc
    inc  rsi
    jmp  .l
.d:
    pop  rdx
    pop  rcx
    pop  rsi
    pop  rax
    ret

; sub_putdec: rax = unsigned value
sub_putdec:
    push rax
    push rcx
    push rdx
    push rsi
    lea  rsi, [rel dec_buf + 31]
    mov  byte [rsi], 0
    mov  rcx, 10
.dl:
    xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .dl
    call sub_puts
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; sub_puthex32: eax
sub_puthex32:
    push rax
    push rcx
    push rdx
    mov  edx, eax
    mov  al, '0'
    call sub_putc
    mov  al, 'x'
    call sub_putc
    mov  ecx, 8
.hl:
    rol  edx, 4
    mov  al, dl
    and  al, 0x0F
    add  al, '0'
    cmp  al, '9'
    jbe  .ho
    add  al, 7
.ho:
    call sub_putc
    dec  ecx
    jnz  .hl
    pop  rdx
    pop  rcx
    pop  rax
    ret
; sub_puthex64: rax as one 0x + 16 hex digits
sub_puthex64:
    push rax
    push rcx
    push rdx
    mov  rdx, rax
    mov  al, '0'
    call sub_putc
    mov  al, 'x'
    call sub_putc
    mov  ecx, 16
.hl:
    rol  rdx, 4
    mov  al, dl
    and  al, 0x0F
    add  al, '0'
    cmp  al, '9'
    jbe  .ho
    add  al, 7
.ho:
    call sub_putc
    dec  ecx
    jnz  .hl
    pop  rdx
    pop  rcx
    pop  rax
    ret

; loud variants print even while a layer runs silent
sub_puts_loud:
    push rax
    mov  al, [rel io_quiet]
    mov  byte [rel io_quiet], 0
    call sub_puts
    mov  [rel io_quiet], al
    pop  rax
    ret
sub_putdec_loud:
    push rcx
    mov  cl, [rel io_quiet]
    mov  byte [rel io_quiet], 0
    call sub_putdec
    mov  [rel io_quiet], cl
    pop  rcx
    ret
sub_puthex32_loud:
    push rcx
    mov  cl, [rel io_quiet]
    mov  byte [rel io_quiet], 0
    call sub_puthex32
    mov  [rel io_quiet], cl
    pop  rcx
    ret

; sub_word: rsi = line, rdi = word. eax=1 if the line's first word is `word`.
sub_word:
    push rsi
    push rdi
.c:
    mov  al, [rdi]
    test al, al
    jz   .end
    cmp  al, [rsi]
    jne  .no
    inc  rsi
    inc  rdi
    jmp  .c
.end:
    mov  al, [rsi]
    test al, al
    jz   .yes
    cmp  al, ' '
    je   .yes
.no:
    xor  eax, eax
    pop  rdi
    pop  rsi
    ret
.yes:
    mov  eax, 1
    pop  rdi
    pop  rsi
    ret

; chk_tail: ZF=1 → print ok, eax=1 ; else print FAIL, eax=0
chk_tail:
    jne  .f
    lea  rsi, [rel m_ok]
    call sub_puts_loud
    mov  eax, 1
    ret
.f:
    lea  rsi, [rel m_bad]
    call sub_puts_loud
    xor  eax, eax
    ret

; ════════════════════════════════════════════════════════════════════════════
; layer checks — each prints one verdict and returns eax=1 pass / 0 fail
; ════════════════════════════════════════════════════════════════════════════

; ── L0: the ring runs to its own exit and hands back 161 ─────────────────────
chk_ring:
    lea  rax, [rel sub_ring_init]
    call sub_run_layer
    mov  [rel ring_code], rax
    lea  rsi, [rel m_l0]
    call sub_puts_loud
    mov  rax, [rel ring_code]
    call sub_putdec_loud
    cmp  qword [rel ring_code], 161
    jmp  chk_tail

; ── L1: Slot4096 — FIRE n steps in 213-word cells ────────────────────────────
;   S = Σ F(k), k=0..n-1 must equal F(n+1) − 1  (a carry ripples through
;   every word in use), then WATER n steps must return exactly to (1,0).
F4_N equ 19000
chk_f4096:
    push rbx
    push r12
    lea  rdi, [rel cell_a]
    mov  ecx, CELL_WORDS*5
    xor  eax, eax
    rep  stosq
    mov  qword [rel cell_a], 1           ; (a,b) = (F1,F0) = (1,0)
    mov  qword [rel cell_one], 1
    mov  r12d, F4_N
.fire:
    lea  rsi, [rel cell_b]               ; S += b
    lea  rdi, [rel cell_s]
    call f4096.f4096_add
    lea  rsi, [rel cell_a]               ; T = a
    lea  rdi, [rel cell_t]
    call cell_copy
    lea  rsi, [rel cell_b]               ; a += b
    lea  rdi, [rel cell_a]
    call f4096.f4096_add
    lea  rsi, [rel cell_t]               ; b = T
    lea  rdi, [rel cell_b]
    call cell_copy
    dec  r12d
    jnz  .fire
    lea  rsi, [rel cell_one]             ; S + 1 == F(n+1) ?
    lea  rdi, [rel cell_s]
    call f4096.f4096_add
    lea  rsi, [rel cell_s]
    lea  rdx, [rel cell_a]
    call f4096.f4096_cmp
    setne bl
    mov  ecx, CELL_WORDS-1               ; highest word in use
    lea  rdx, [rel cell_a]
.top:
    cmp  qword [rdx + rcx*8], 0
    jne  .topd
    dec  ecx
    jnz  .top
.topd:
    mov  [rel f4_topword], ecx
    mov  r12d, F4_N
.water:                                  ; (a,b) -> (b, a-b)
    lea  rsi, [rel cell_b]
    lea  rdi, [rel cell_a]
    call f4096.f4096_sub
    lea  rsi, [rel cell_a]
    lea  rdi, [rel cell_t]
    call cell_copy
    lea  rsi, [rel cell_b]
    lea  rdi, [rel cell_a]
    call cell_copy
    lea  rsi, [rel cell_t]
    lea  rdi, [rel cell_b]
    call cell_copy
    dec  r12d
    jnz  .water
    lea  rsi, [rel cell_a]               ; a == 1 ?
    lea  rdx, [rel cell_one]
    call f4096.f4096_cmp
    setne al
    or   bl, al
    lea  rdi, [rel cell_s]               ; b == 0 ?
    mov  ecx, CELL_WORDS
    xor  eax, eax
    rep  stosq
    lea  rsi, [rel cell_b]
    lea  rdx, [rel cell_s]
    call f4096.f4096_cmp
    setne al
    or   bl, al
    lea  rsi, [rel m_l1]
    call sub_puts_loud
    mov  eax, [rel f4_topword]
    call sub_putdec_loud
    lea  rsi, [rel m_l1b]
    call sub_puts_loud
    test bl, bl
    pop  r12
    pop  rbx
    jmp  chk_tail

cell_copy:                               ; [rdi] <- [rsi], CELL_WORDS words
    push rcx
    push rsi
    push rdi
    mov  ecx, CELL_WORDS
    rep  movsq
    pop  rdi
    pop  rsi
    pop  rcx
    ret

; ── L3: seed the lattice (substrate.asm's boot section), tick until LOCK ─────
chk_lattice:
    push rbx
    lea  rdi, [rel sub_lattice]
    xor  rcx, rcx
.seed:
    mov  rax, [rel ph_k64]               ; 2^64/φ, emerged (phyllotaxis/core.asm)
    xor  rax, rcx
    rol  rax, 17
    shr  rax, 32
    cmp  eax, 0x100
    jae  .ok
    mov  eax, 0x100                      ; GUZ floor
.ok:
    mov  [rdi + rcx*4], eax
    inc  rcx
    cmp  rcx, 128
    jne  .seed
    mov  qword [rel sub_lattice_tick], 0
    xor  ebx, ebx
.loop:
    lea  rdi, [rel sub_lattice]
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick                ; Ω(n+1) = T(Ω(n))
    inc  ebx
    lea  rdi, [rel sub_lattice]
    call phi_lattice_consensus           ; 1 = LOCK
    test eax, eax
    jnz  .lock
    cmp  ebx, 1000000
    jb   .loop
.lock:
    mov  [rel lat_lock], eax
    mov  [rel lat_ticks], ebx
    lea  rsi, [rel m_l3]
    call sub_puts_loud
    mov  eax, ebx
    call sub_putdec_loud
    lea  rsi, [rel m_l3b]
    call sub_puts_loud
    mov  eax, [rel sub_lattice]
    call sub_puthex32_loud
    cmp  dword [rel lat_lock], 1
    pop  rbx
    jmp  chk_tail

; ── L4: flash ladder — boot-entropy seed, FIRE 47, conserved charge N ────────
;   ladder_min leaves a in r10 and b in r11. WATER 47 (the exact reverse)
;   walks back to its seed (a0,b0). Pass: N(a,b) = −N(a0,b0) (47 rungs flip
;   the sign 47 times) and the seed is in ladder_min's own range 1..4.
chk_flash:
    push rbx
    lea  rsi, [rel m_l4]
    call sub_puts_loud
    lea  rax, [rel sub_flash_ladder]
    call sub_run_layer
    mov  [rel fl_a], r10
    mov  [rel fl_b], r11
    mov  rax, r10
    mov  rbx, r11
    call norm_ab_flash
    mov  r8, rax                         ; N at rung 47
    mov  rax, [rel fl_a]
    mov  rbx, [rel fl_b]
    mov  ecx, 47
.w:
    mov  rdx, rax
    sub  rdx, rbx
    mov  rax, rbx
    mov  rbx, rdx
    dec  ecx
    jnz  .w
    mov  [rel fl_a0], rax
    mov  [rel fl_b0], rbx
    call norm_ab_flash
    mov  r9, rax                         ; N0
    lea  rsi, [rel m_l4b]
    call sub_puts_loud
    mov  rax, [rel fl_a0]
    call sub_putdec_loud
    lea  rsi, [rel m_cm]
    call sub_puts_loud
    mov  rax, [rel fl_b0]
    call sub_putdec_loud
    lea  rsi, [rel m_l4c]
    call sub_puts_loud
    mov  rax, r9
    test rax, rax
    jns  .p
    neg  rax
.p:
    call sub_putdec_loud
    pop  rbx
    mov  rax, r8
    add  rax, r9
    jnz  .bad
    mov  rax, [rel fl_a0]
    dec  rax
    cmp  rax, 3
    ja   .bad
    mov  rax, [rel fl_b0]
    dec  rax
    cmp  rax, 3
    ja   .bad
    cmp  eax, eax                        ; ZF=1 pass
    jmp  chk_tail
.bad:
    or   eax, 1                          ; ZF=0 fail
    jmp  chk_tail

norm_ab_flash:                           ; rax=a rbx=b → rax = b²+ab−a²
    push rcx
    push rdx
    mov  rcx, rax
    imul rcx, rax
    mov  rdx, rbx
    imul rdx, rbx
    imul rax, rbx
    add  rax, rdx
    sub  rax, rcx
    pop  rdx
    pop  rcx
    ret

; ════════════════════════════════════════════════════════════════════════════
; boot + shell hook
; ════════════════════════════════════════════════════════════════════════════

; sub_boot: run L0, L1, L3, L4 with the layers' own prints silenced.
; returns eax = bitmask of passes (0xF = all four).
sub_boot:
    push rbx
%ifdef HDGL_METAL
    ; A warm reset keeps RAM: the last boot's state (a store already "open",
    ; its vectors into the old build, a hatch line marked busy) would carry
    ; into this build. Everything this payload keeps starts at zero.
    push rdi
    push rcx
    mov  rdi, section..bss.start
    mov  rcx, metal_end
    sub  rcx, rdi
    xor  eax, eax
    rep  stosb
    mov  edi, HI_BSS                     ; and the high bss (HIRES)
    mov  ecx, HI_BSS_END - HI_BSS
    rep  stosb
    pop  rcx
    pop  rdi
%endif
    call ph_emerge                       ; K_64, dtheta, radii from (1,0) first:
    call fs_mem_init                     ;   the layers below use them
    lea  rsi, [rel m_head]
    call sub_puts_loud
    xor  ebx, ebx
    mov  byte [rel io_quiet], 1
    call chk_ring
    or   ebx, eax
    call chk_f4096
    shl  eax, 1
    or   ebx, eax
    call chk_lattice
    shl  eax, 2
    or   ebx, eax
    call chk_flash
    shl  eax, 3
    or   ebx, eax
    call chk_field
    shl  eax, 4
    or   ebx, eax
    call chk_face
    shl  eax, 5
    or   ebx, eax
    mov  byte [rel io_quiet], 0
    mov  [rel boot_mask], ebx
    lea  rsi, [rel m_sum]
    call sub_puts
    mov  eax, ebx
    xor  ecx, ecx
.cnt:
    test eax, eax
    jz   .cd
    mov  edx, eax
    and  edx, 1
    add  ecx, edx
    shr  eax, 1
    jmp  .cnt
.cd:
    mov  eax, ecx
    call sub_putdec
    lea  rsi, [rel m_sum2]
    call sub_puts
%ifdef HDGL_METAL
    call hw_census                       ; all hardware folded into genome_fp
    lea  rax, [rel sub_gatefn]           ; the runtime's touches through the gate too
    mov  [rel sub_gate], rax
%ifndef NO_OVERLORD
    call bs_init                         ; sql on any boot disk (firmware path)
    call usb_boot                        ; the USB controller joins the lattice
                                         ;   whole: keys, mice, the boot stick
    call ps2_on                          ; and every PS/2 mouse or pad: one pointer
    call st_boot                         ; every disk one storage transform
    call ph_identity                     ; the immutable volume as one string
    call ph_say
    call ov_init                         ; Overlord hatch: the card readied at
                                         ;   boot, the hatch left CLOSED: only
                                         ;   'overlord' at this keyboard opens it
                                         ;   (Josef 2026-12-24, item 12),
    lea  rsi, [rel c_overlord]           ;   unless this keyboard kept it open
    call cs_load                         ;   (`overlord boot`, 2026-12-28)
    call ck_boot                         ; a stepped face that kept itself comes
                                         ;   back and runs on (face_ckpt.asm)
%endif
%endif
    mov  eax, ebx
    pop  rbx
    ret

%ifdef HDGL_METAL
%ifndef NO_OVERLORD
; strands/wormhole.asm and strands/lend.asm, each read off the stick on its
; first use, then opened with the words that follow (rsi)
%include "wormhole_where.inc"
wm_load:
    mov  rdx, 'HDGLWORM'
    lea  r8, [rel wm_in]
    mov  eax, WM_LBA
    mov  ecx, WM_SECTORS
    mov  edi, WM_BASE
    jmp  md_load
%include "card_where.inc"
cs_load:
    mov  rdx, 'HDGLCARD'
    lea  r8, [rel cs_in]
    mov  eax, CS_LBA
    mov  ecx, CS_SECTORS
    mov  edi, CS_BASE
    jmp  md_load
cs_in: db 0
ld_load:
    mov  rdx, 'HDGLLEND'
    lea  r8, [rel ld_in]
    mov  eax, LD_LBA
    mov  ecx, LD_SECTORS
    mov  edi, LD_BASE
md_load:
    cmp  byte [r8], 0
    jne  .go
    push r8
    push rsi
    push rdi
    push rdx
    call disk_read
    pop  rdx
    pop  rdi
    pop  rsi
    pop  r8
    test eax, eax
    jnz  .no
    cmp  [rdi], rdx
    jne  .no
    mov  byte [r8], 1
.go:jmp  [rdi + 8]
.no:lea  rsi, [rel wm_m_no]
    jmp  sub_puts
wm_m_no: db "that part is not on this stick",10,0
; wm_wcall: rsi = a world line → eax (wormhole.asm's wm_world: 0 plain, 1
; answered, 2 the admin's, rsi = its command); the module read once, not opened
wm_wcall:
    cmp  byte [rel wm_in], 0
    jne  .go
    push rsi
    mov  eax, WM_LBA
    mov  ecx, WM_SECTORS
    mov  edi, WM_BASE
    call disk_read
    pop  rsi
    test eax, eax
    jnz  .no
    mov  rax, 'HDGLWORM'
    cmp  [WM_BASE], rax
    jne  .no
    mov  byte [rel wm_in], 1
.go:jmp  [WM_BASE + 24]
.no:xor  eax, eax
    ret
c_worm:  db "wormhole",0
c_wifi:  db "wifi",0
section .bss
wm_on:   resb 1
wm_in:   resb 1
ld_in:   resb 1
ld_mode: resb 1
section .text
%endif
%endif

; help [topic]: the commands as a tree, one branch at a time
sub_help:
    push rbx
    add  rsi, 4
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  byte [rsi], 0
    je   .top
    lea  rbx, [rel hp_tab]
.l: mov  rdi, [rbx]
    test rdi, rdi
    jz   .unk
    call sub_word
    test eax, eax
    jnz  .hit
    add  rbx, 16
    jmp  .l
.hit:
    mov  rsi, [rbx + 8]
    call sub_puts
    pop  rbx
    ret
.unk:
    lea  rsi, [rel hp_unk]
    call sub_puts
.top:
    lea  rsi, [rel hp_top]
    call sub_puts
    pop  rbx
    ret

; sub_dispatch: rsi = shell line. eax = 1 if it was a substrate command.
;   ring | f4096 | lattice | flash | substrate
sub_dispatch:
    push rdi
    mov  byte [rel io_quiet], 0
    cmp  qword [rel sub_capture], 0
    je   .free
    call fs_line                         ; a face holds the shell
    jmp  .done
.free:
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    cmp  qword [rel sub_hide], 0         ; a secret the wifi face asked for: to
    jne  .ldl                            ;   it, and to nothing else
    cmp  byte [rel wm_on], 0             ; the ark's terminal: every line to it
    je   .nwm                            ;   (but F12's `view`)
    lea  rdi, [rel c_view]
    call sub_word
    test eax, eax
    jnz  .nwm
    lea  rdi, [rel c_overlord]           ;   and `overlord`: the hatch in the ark
    call sub_word
    test eax, eax
    jnz  .nwm
    call [WM_BASE + 16]
    mov  eax, 1
    jmp  .done
.nwm:
    cmp  byte [rel ld_mode], 0           ; the face with the adapter asked: its
    je   .nld                            ;   answer
    lea  rdi, [rel c_view]
    call sub_word
    test eax, eax
    jnz  .nld
.ldl:
    call [LD_BASE + LD_LINE]
    mov  eax, 1
    jmp  .done
.nld:
    cmp  byte [rel wd_on], 0             ; in the world: its own words
    je   .nw
    call wd_line
    mov  eax, 1
    jmp  .done
.nw:
    lea  rdi, [rel c_world]
    call sub_word
    test eax, eax
    jz   .fw
    call wd_enter
    mov  eax, 1
    jmp  .done
.fw:
    lea  rdi, [rel c_worm]               ; online by itself, to the ark
    call sub_word
    test eax, eax
    jz   .fwm
    call wm_load
    mov  eax, 1
    jmp  .done
.fwm:
    lea  rdi, [rel c_wifi]               ; a real adapter lent to a Linux face
    call sub_word
    test eax, eax
    jz   .fld
    add  rsi, 4
    call ld_load
    mov  eax, 1
    jmp  .done
.fld:
    lea  rdi, [rel c_view]
    call sub_word
    test eax, eax
    jz   .fvw
    call view_cmd
    jmp  .done
.fvw:
    lea  rdi, [rel c_games]
    call sub_word
    test eax, eax
    jnz  .fg1
    lea  rdi, [rel c_game]               ; `game` is `games`
    call sub_word
    test eax, eax
    jz   .fgm
.fg1:
    call games_cmd
    mov  eax, 1
    jmp  .done
.fgm:
%endif
    lea  rdi, [rel c_help]
    call sub_word
    test eax, eax
    jz   .fhp
    call sub_help
    jmp  .done
.fhp:
    lea  rdi, [rel c_hw]
    call sub_word
    test eax, eax
    jz   .fhw
    call hw_cmd
    jmp  .done
.fhw:
    lea  rdi, [rel c_usb]
    call sub_word
    test eax, eax
    jz   .fusb
    call usb_cmd
    jmp  .done
.fusb:
%ifndef NO_OVERLORD
    lea  rdi, [rel c_disk]
    call sub_word
    test eax, eax
    jz   .fdk
    call st_cmd
    jmp  .done
.fdk:
    lea  rdi, [rel c_ident]
    call sub_word
    test eax, eax
    jz   .fid
    call ph_cmd
    jmp  .done
.fid:
%endif
    lea  rdi, [rel c_cores]
    call sub_word
    test eax, eax
    jz   .fcr
    call cr_cmd
    jmp  .done
.fcr:
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    lea  rdi, [rel c_card]
    call sub_word
    test eax, eax
    jz   .fcs
    call cs_load
    jmp  .done
.fcs:
    lea  rdi, [rel c_share]
    call sub_word
    test eax, eax
    jz   .fsh
    call cs_load
    jmp  .done
.fsh:
%endif
%endif
%ifndef NO_OVERLORD
    lea  rdi, [rel c_overlord]
    call sub_word
    test eax, eax
    jz   .fo
    call ov_cmd
    jmp  .done
.fo:
    lea  rdi, [rel c_eye]
    call sub_word
    test eax, eax
    jz   .fe
    call eye_cmd
    jmp  .done
.fe:
    lea  rdi, [rel c_sql]
    call sub_word
    test eax, eax
    jz   .fq
    call bs_sql
    jmp  .done
.fq:
%endif
%endif
%ifdef HDGL_INNER
    lea  rdi, [rel c_sql]
    call sub_word
    test eax, eax
    jz   .fq2
    call inner_sql
    jmp  .done
.fq2:
%endif
%ifdef HDGL_METAL
    lea  rdi, [rel c_vmx]
    call sub_word
    test eax, eax
    jz   .fv
    call vmx_cmd
    jmp  .done
.fv:
%endif
    lea  rdi, [rel c_moire]
    call sub_word
    test eax, eax
    jz   .fm
    call moire_cmd
    jmp  .done
.fm:
    lea  rdi, [rel c_c64]
    call sub_word
    test eax, eax
    jz   .f1
    lea  rdi, [rel face_c64]
    call fs_enter
    jmp  .done
.f1:
    lea  rdi, [rel c_alpine]
    call sub_word
    test eax, eax
    jz   .f2
    lea  rdi, [rel face_alp]
    call fs_enter
    jmp  .done
.f2:
    lea  rdi, [rel c_face]
    call sub_word
    test eax, eax
    jz   .f3
    call fs_face_cmd
    jmp  .done
.f3:
    lea  rdi, [rel c_genome]
    call sub_word
    test eax, eax
    jz   .f4
    call fs_genome_cmd
    jmp  .done
.f4:
    lea  rdi, [rel c_field]
    call sub_word
    test eax, eax
    jz   .f5
    call chk_field
    jmp  .done
.f5:
%ifdef HDGL_METAL
    lea  rdi, [rel c_audio]
    call sub_word
    test eax, eax
    jz   .f6
    call as_audio_cmd
    jmp  .done
.f6:
%endif
    lea  rdi, [rel c_rf]
    call sub_word
    test eax, eax
    jz   .f7
    call rf_cmd
    jmp  .done
.f7:
    cmp  dword [rsi], 'zchg'             ; zchg://… and hdgl://… asked of the peer
    je   .url
    cmp  dword [rsi], 'hdgl'
    jne  .nurl
.url:
    cmp  word [rsi + 4], ':/'
    jne  .nurl
    cmp  byte [rsi + 6], '/'
    jne  .nurl
    call tn_get
    jmp  .done
.nurl:
    lea  rdi, [rel c_tunnel]
    call sub_word
    test eax, eax
    jz   .ftn
    call tn_cmd
    jmp  .done
.ftn:
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
    lea  rdi, [rel c_senses]
    call sub_word
    test eax, eax
    jz   .fse
    call se_cmd
    jmp  .done
.fse:
    lea  rdi, [rel c_pict]
    call sub_word
    test eax, eax
    jz   .fpi
    call pi_cmd
    jmp  .done
.fpi:
    lea  rdi, [rel c_drop]
    call sub_word
    test eax, eax
    jz   .fdr
    call dr_cmd
    jmp  .done
.fdr:
%endif
%endif
    lea  rdi, [rel c_say]
    call sub_word
    test eax, eax
    jz   .fs
    call say_cmd
    jmp  .done
.fs:
%ifdef HDGL_METAL
    lea  rdi, [rel c_hear]
    call sub_word
    test eax, eax
    jz   .fh
    call hear_cmd
    jmp  .done
.fh:
%endif
    lea  rdi, [rel c_ring]
    call sub_word
    test eax, eax
    jz   .n1
    call chk_ring
    jmp  .done
.n1:
    lea  rdi, [rel c_f4096]
    call sub_word
    test eax, eax
    jz   .n2
    call chk_f4096
    jmp  .done
.n2:
    lea  rdi, [rel c_lattice]
    call sub_word
    test eax, eax
    jz   .n3
    call chk_lattice
    jmp  .done
.n3:
    lea  rdi, [rel c_flash]
    call sub_word
    test eax, eax
    jz   .n4
    call chk_flash
    jmp  .done
.n4:
    lea  rdi, [rel c_substrate]
    call sub_word
    test eax, eax
    jz   .no
    call sub_boot
.done:
    mov  byte [rel io_quiet], 0
    mov  eax, 1
    pop  rdi
    ret
.no:
    xor  eax, eax
    pop  rdi
    ret

%ifdef HDGL_INNER
; ── entry inside TempleOS: Call(0x21100000) ─────────────────────────────────
; Keeps every register and the flags of its caller, runs on its own stack,
; returns 0. No command: the boot checks of every layer. Otherwise the
; command line goes to the same dispatcher as the shell's.
; inner_sql: inside TempleOS. "sql <statement>" is handed to the lattice
; outside (ports 0xED, 0xEE = done); the store on the boot disk answers it
; and TempleOS is typed Hdgl("sql"); which prints the answer ("sql" alone).
inner_sql:
    cmp  byte [rsi + 3], 0
    je   .show
    mov  rdx, rsi
.o: mov  al, [rdx]
    test al, al
    jz   .e
    out  0xED, al   ; gate-ok: inner = the face's own code; the face's machine answers it
    inc  rdx
    jmp  .o
.e: mov  byte [INNER_ANS], 0
    mov  al, 1
    out  0xEE, al   ; gate-ok: inner = the face's own code; the face's machine answers it
    lea  rsi, [rel m_inner_sq]
    call sub_puts
    mov  eax, 1
    ret
.show:
    mov  rsi, INNER_ANS
    cmp  byte [rsi], 0
    jne  .p
    lea  rsi, [rel m_inner_sn]
.p: call sub_puts
    mov  eax, 1
    ret

inner_entry:
    pushfq
    cli                                  ; its scheduler and interrupts wait while
                                         ; we run on our own stack (popfq gives them back)
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    mov  [rel inner_rsp], rsp
    mov  rsp, INNER_STACK
    cld
    cmp  byte [rel inner_init], 0        ; first call since the image was put
    jne  .ready                          ; in: its zero-filled memory is ours
    mov  rdi, section..bss.start         ; to clear (later calls keep it: the
    mov  rcx, inner_end                  ; mutable sandbox lives here)
    sub  rcx, rdi
    xor  eax, eax
    rep  stosb
    mov  byte [rel inner_init], 1
    mov  dword [rel inner_outn], 0
    lea  rsi, [rel m_inner]              ; first call: the OS boots (its layers
    call sub_puts                        ; checked, its state set up), then the
    call sub_boot                        ; command, if one came with it
    mov  ebx, 1
    jmp  .cmd0
.ready:
    mov  dword [rel inner_outn], 0
    xor  ebx, ebx
.cmd0:
    mov  rsi, INNER_CMD
.sk:cmp  byte [rsi], ' '
    jne  .go
    inc  rsi
    jmp  .sk
.go:cmp  byte [rsi], 0
    jne  .cmd
    test ebx, ebx                        ; just booted: nothing more to do
    jnz  .done
    lea  rsi, [rel m_inner]
    call sub_puts
    call sub_boot
    jmp  .done
.cmd:
    call sub_dispatch
    test eax, eax
    jnz  .done
    lea  rsi, [rel m_inner_q]
    call sub_puts
.done:
    mov  ecx, [rel inner_outn]
    mov  byte [INNER_OUT + rcx], 0
    mov  byte [INNER_CMD], 0             ; asked once
    mov  rsp, [rel inner_rsp]
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rbp
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    popfq
    xor  eax, eax
    ret
%endif

; ── hosted entry (LINKED) ─────────────────────────────────────────────────────
%ifdef HDGL_LINKED
global _start
_start:
    call sub_boot
    mov  [rel ln_code], eax
    ; hosted shell: lines from stdin go to sub_dispatch, as the router does
.prompt:
    lea  rsi, [rel m_prompt]
    mov  rax, [rel sub_prompt]
    test rax, rax
    jz   .pp
    mov  rsi, rax
.pp:
    call sub_puts
    lea  rdi, [rel ln_buf]
    xor  ecx, ecx
.rd:
    push rcx
    push rdi
    xor  eax, eax                        ; read(0, &b, 1)
    xor  edi, edi
    lea  rsi, [rel io_byte]
    mov  edx, 1
    db   0x0F, 0x05
    pop  rdi
    pop  rcx
    cmp  rax, 1
    jne  .eof
    mov  al, [rel io_byte]
    cmp  al, 10
    je   .line
    cmp  al, 13
    je   .rd
    cmp  ecx, 63
    jae  .rd
    mov  [rdi + rcx], al
    inc  ecx
    jmp  .rd
.line:
    mov  byte [rdi + rcx], 0
    lea  rsi, [rel ln_buf]               ; echo, as the router's line editor does
    call sub_puts
    mov  al, 10
    call sub_putc
    lea  rsi, [rel ln_buf]
.sk:
    cmp  byte [rsi], ' '
    jne  .go
    inc  rsi
    jmp  .sk
.go:
    cmp  qword [rel sub_capture], 0
    jne  .disp
    cmp  byte [rsi], 0
    je   .prompt
.disp:
    call sub_dispatch
    test eax, eax
    jnz  .prompt
    lea  rsi, [rel m_unknown]
    call sub_puts
    jmp  .prompt
.eof:
    mov  al, 10
    call sub_putc
    mov  edi, 161
    cmp  dword [rel ln_code], 0x3F
    je   .x
    mov  edi, 1
.x:
    mov  eax, 60
    db   0x0F, 0x05
%endif

; ════════════════════════════════════════════════════════════════════════════
section .rodata
m_head:  db 10,"[Substrate] layers 0,1,2,3,4,6 checked at boot (no libc, no FPU)",10,0
m_l0:    db "  L0 ring     Z[phi] exit code = ",0
m_l1:    db "  L1 slot4096 FIRE 19000 in 213-word cells, top word ",0
m_l1b:   db ", sum F(k)+1 = F(n+1), WATER back to (1,0)",0
m_l3:    db "  L3 lattice  128 slots LOCK after ",0
m_l3b:   db " ticks, slot0 = ",0
m_l4:    db "  L4 flash    FIRE 47 from boot entropy",0
m_l4b:   db 10,"              seed (a0,b0) = (",0
m_cm:    db ",",0
m_l4c:   db "), |N| conserved = ",0
m_ok:    db "  ok",10,0
m_bad:   db "  FAIL",10,0
m_sum:   db "[Substrate] ",0
m_sum2:  db "/6 layer checks pass",10,0
c_ring:      db "ring",0
c_f4096:     db "f4096",0
c_lattice:   db "lattice",0
c_flash:     db "flash",0
c_substrate: db "substrate",0
c_c64:       db "c64",0
c_moire:     db "moire",0
c_sql:       db "sql",0
c_hw:        db "hw",0
c_usb:       db "usb",0
c_cores:     db "cores",0
c_card:      db "card",0
c_share:     db "share",0
c_disk:      db "disk",0
c_ident:     db "identity",0
c_world:     db "world",0
c_alpine:    db "alpine",0
c_overlord:  db "overlord",0
c_eye:       db "eye",0
c_vmx:       db "vmx",0
c_face:      db "face",0
c_genome:    db "genome",0
c_field:     db "field",0
c_audio:     db "audio",0
c_rf:        db "rf",0
c_say:       db "say",0
c_senses:    db "senses",0
c_drop:      db "drop",0
c_pict:      db "picture",0
c_tunnel:    db "tunnel",0
c_hear:      db "hear",0
c_help:      db "help",0
c_view:      db "view",0
c_games:     db "games",0
c_game:      db "game",0
    align 8, db 0
hp_tab:      dq hp_n_faces, hp_faces, hp_n_disks, hp_disks, hp_n_hw, hp_hw
             dq hp_n_hatch, hp_hatch, hp_n_lat, hp_lat, hp_n_radio, hp_radio
             dq hp_n_keys, hp_keys, hp_n_con, hp_con, hp_n_games, hp_games
             dq hp_n_scr, hp_scr, hp_n_moire, hp_moire, 0, 0
hp_n_faces:  db "faces",0
hp_n_disks:  db "disks",0
hp_n_hw:     db "hardware",0
hp_n_hatch:  db "hatch",0
hp_n_lat:    db "lattice",0
hp_n_radio:  db "radio",0
hp_n_keys:   db "keys",0
hp_n_con:    db "console",0
hp_n_games:  db "games",0
hp_n_scr:    db "screen",0
hp_n_moire:  db "moire",0
hp_unk:      db "no such branch",10,0
hp_top:      db "help <branch> shows one branch:",10
             db "  faces     moire templeos ..., moire rfos ..., c64, alpine, world, face",10
             db "  moire     self, both, let...: how each runs; save, restore",10
             db "  screen    view, F12, Shift+F12, Ctrl+F12, mouse: select, copy, paste",10
             db "  disks     disk, sql, identity, drop, ls, cat, sectors, exec",10
             db "  hardware  hw, senses, picture, usb, cores, info, dna, nic, uart, audio, vmx",10
             db "  hatch     overlord, eye: the cable to this machine",10
             db "  lattice   omega, tick, ring, f4096, field, lattice, flash, genome, substrate",10
             db "  radio     wormhole, wifi, rf, say, hear, tunnel, zchg://, hdgl://, boot",10
             db "  keys      seal, unseal, attest, cap, advance",10
             db "  console   reboot, halt, cls, history, arrows, PgUp/PgDn, Backspace",10
             db "  games     nik (Ninja Nik); game is the same word",10,0
hp_faces:    db "faces: other operating systems, each a moire of the lattice",10
             db "  moire templeos [N]          run TempleOS N rounds (kept between lines)",10
             db "  moire templeos new          start it over",10
             db "  moire templeos boot         a fresh one from its own C: (not the CD)",10
             db "  moire templeos isos|iso <name>|iso1|iso2   the ISO a fresh one boots",10
             db "  moire templeos gateless     a fresh one stepped by this OS (no VT-x)",10
             db "  moire templeos both|self    gateless, the gate beside it (self: its memory)",10
             db "  moire templeos type <text>  type to it, then run 600 rounds",10
             db "  moire templeos screen       its screen and what it is doing",10
             db "  moire templeos live         keys and mouse are its; Scroll Lock: back",10
             db "  moire templeos off          the whole screen back to the console",10
             db "  moire templeos save|restore the session to the stick; back after a reboot",10
             db "  moire templeos disk [check|trace [clear]|last|box|reset]  C: in HDGL-SQL",10
             db "  moire templeos inner <cmd>  this OS inside TempleOS runs cmd",10
             db "  moire rfos [N]|new|image    this OS as a face, from its own C:",10
             db "  moire rfos screen|type|live|off   as for TempleOS",10
             db "  c64 | alpine                enter that face (exit leaves)",10
             db "  world                       places and faces (n s e w look map get inv talk)",10
             db "  face [settle]               face status / settle to the LOCK edge",10,0
hp_moire:    db "moire: the ways a face runs, and keeping one across reboots",10
             db "  moire templeos         VT-x if the CPU has it: fastest (not in rfos-self)",10
             db "  moire templeos gateless  stepped by rfOS itself: anywhere, far slower",10
             db "  moire templeos both    gateless + the L_i(z) gate on the ISO's bytes",10
             db "  moire templeos self    gateless + the gate on TempleOS's live memory",10
             db "  moire templeos let     the ISO as the gate's words, no OS runs",10
             db "  moire templeos iso <name> self   an ISO from the rider list, as self",10
             db "  moire templeos save    keep it as the rider templeos.save",10
             db "  moire templeos restore back after a reboot, here or in rfos-self:",10
             db "                         compile once on bare metal, then restore",10,0
hp_scr:      db "screen: one picture at a time, the console or a face",10
             db "  view [console|templeos|rfos|split]   which picture; no word: the next",10
             db "  F12               the next picture (view)",10
             db "  Shift+F12         one face inward",10
             db "  Ctrl+F12          into the face on screen (as a click on it)",10
             db "  claude tasks      a picture of its own: claude's lines and tasks (F12)",10
             db "  mouse, left       a face's rows: into it; drag: select; twice: a word",10
             db "  mouse, right      once: copy the selection; twice: paste",10,0
hp_disks:    db "disks:",10
             db "  disk [check N]       every disk one storage transform: USB stick, SATA",10
             db "  sql open <secret>|put|get|del|begin|end|stat|close|<SQL>   the store",10
             db "  identity             the immutable volume as one string (hdgl://omega)",10
             db "  drop [name]          files dropped on the stick (any format): list, show",10
             db "  ls | sectors         disk layout",10
             db "  cat S                hex dump of sector S",10
             db "  exec S               load and run sector S",10,0
hp_hw:       db "hardware: all of it one lattice",10
             db "  senses [loop|say|read]   every device a sense; one sealed frame rides each",10
             db "  picture [secs]           the card draws the phyllotaxis spiral, no driver",10
             db "  picture omega [secs]     the same, live: the one Omega as a Spiral8 field",10
             db "  hw [claim|release kbd]   census, Omega, claims",10
             db "  usb [watch]              keyboards, mice, the stick",10
             db "  usb ehci                 the stick on an older EHCI, served here",10
             db "  usb uhci                 keyboards and mice on an older UHCI, read here",10
             db "  usb net [ip [ours]]       a phone or USB Ethernet by its class (CDC): MAC, ARP, frames in",10
             db "  cores                    every core more steps of the one Omega",10
             db "  info | dna               cpu/mem/pci and mode | the hardware genome",10
             db "  nic | uart               router NICs | serial ports",10
             db "  audio                    the soundcard, its HDA codec walked",10
             db "  vmx                      VT-x on this CPU",10,0
hp_hatch:    db "hatch: Overlord, the cable to this machine (EtherType 0x88B5)",10
             db "  overlord                 open it (any local key closes it)",10
             db "  overlord last            what it was doing at the last reset",10
             db "  overlord disk            the disk path it uses, tested here",10
             db "  overlord write           the cable may write memory and disk too",10
             db "  overlord seal <secret>   only frames with the secret obeyed (seal off)",10
             db "  eye open|close|show      the eye's hatch (0x88B6), this keyboard only",10,0
hp_lat:      db "lattice:",10
             db "  omega [N] | tick | dn | aphase | ps | uptime | wave | phi",10
             db "  strand N | glyph N S | tree | b4096 N | xform N",10
             db "  ring | f4096 | field | lattice | flash   one layer's check",10
             db "  genome [h|hw]            the L5 basin settled, GENOME64",10
             db "  substrate                all layer checks",10
             db "  reset                    run the boot sequence again",10,0
hp_radio:    db "radio and names:",10
             db "  wormhole                         online: every line to the ark (quit)",10
             db "    send <name> | fetch <name>     inside it: a rider to the ark, or back",10
             db "  wifi [wired|off|hw]              a real adapter lent to a Linux face",10
             db "  wifi help [N] | wifi more        the wireless guide, a part at a time",10
             db "  rf cal|send|get|loop|regs        the ladder modem (rf help)",10
             db "  say <words> | say key <secret> | say loop <words> | hear [secs] [mic]",10
             db "  tunnel serve [n]|name <name> <value>|mic|loop <url>",10
             db "  zchg://<name> | hdgl://genome|lattice|field|ring|flash|omega",10
             db "  boot [N]                         phi-bridge, then chainload drive N",10,0
hp_keys:     db "keys:",10
             db "  seal <msg> | unseal <hex>       seal (AEAD) / open (constant time)",10
             db "  attest | cap <name> | advance   PCR chain step | capability | ratchet",10,0
hp_games:    db "games: played on this console's screen and keyboard",10
             db "  games  (or game)                 the list",10
             db "  games nik [name1 [name2]]   Ninja Nik: two fighters, one keyboard, best of 3",10
             db "      Nik (left):   guard A F, march S, punch Q R, kick Z V, clinch D",10
             db "      NoNo (right): guard J ;, march L, punch U P, kick N /, clinch K",10
             db "      pump the guard to block punches, march to check kicks; in a clinch",10
             db "      pump both arms to push the other down. M sound, Space: again, Esc",10,0
hp_con:      db "console:",10
             db "  reboot | halt | cls | history",10
             db "  arrow up/down     recall commands",10
             db "  PgUp/PgDn         scroll back",10
             db "  Backspace         at a row's start, back onto the row above (a folded line)",10
             db "  F12 and the mouse: help screen",10,0
%ifdef HDGL_INNER
section .data
inner_init:  db 0
    align 8
inner_rsp:   dq 0                    ; in .data: the first-call bss clear must not wipe it
section .rodata
m_inner:     db "[inner] HDGL-Substrate-RF running inside TempleOS, in its ring 0, a moire of the lattice outside",10,0
m_inner_sq:  db "[sql] handed to the HDGL-SQL store outside the face; its answer follows",10,0
m_inner_sn:  db "[sql] no answer yet",10,0
m_inner_q:   db "? (inner: ring lattice flash substrate genome field face c64 alpine rf say tunnel)",10,0
%endif
%ifdef HDGL_LINKED
m_prompt:    db "Router64-RF> ",0
m_unknown:   db "?",10,0
%endif
%ifdef HDGL_METAL
sub_payload_end:
%endif

section .bss
layer_rsp:        resq 1
io_quiet:         resb 1
io_catch:         resb 1
io_col:           resb 1
io_last:          resb 1
io_byte:          resb 1
io_lcap:          resb 1
                  alignb 8
io_lcapf:         resq 1
dec_buf:          resb 32
ring_code:        resq 1
boot_mask:        resd 1
lat_lock:         resd 1
lat_ticks:        resd 1
f4_topword:       resd 1
fl_a:             resq 1
fl_b:             resq 1
fl_a0:            resq 1
fl_b0:            resq 1
sub_lattice_tick: resq 1
sub_lattice:      resd 128
%ifdef HDGL_INNER
inner_outn:       resd 1
%endif
%ifdef HDGL_LINKED
ln_code:          resd 1
ln_buf:           resb 72
%endif
%ifdef HDGL_METAL
%assign HI_NEXT (HI_NEXT + 63) & ~63    ; (high bss, 64-aligned: low memory is full)
%else
                  alignb 64
%endif
HIRES cell_a, CELL_WORDS * 8
%ifdef HDGL_METAL
%assign HI_NEXT (HI_NEXT + 63) & ~63
%endif
HIRES cell_b, CELL_WORDS * 8
%ifdef HDGL_METAL
%assign HI_NEXT (HI_NEXT + 63) & ~63
%endif
HIRES cell_s, CELL_WORDS * 8
%ifdef HDGL_METAL
%assign HI_NEXT (HI_NEXT + 63) & ~63    ; (high bss, 64-aligned: low memory is full)
%endif
HIRES cell_t, CELL_WORDS * 8
%ifdef HDGL_METAL
%assign HI_NEXT (HI_NEXT + 63) & ~63
%endif
HIRES cell_one, CELL_WORDS * 8
%ifdef HDGL_INNER
inner_end:
%endif
%ifdef HDGL_METAL
metal_end:
%endif
%endif
