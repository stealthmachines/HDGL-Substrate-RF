; ════════════════════════════════════════════════════════════════════════════
; face_holyc.asm: HolyC on the lattice. `moire templeos holyc <program>`
;
; Josef 2026-12-23 06:43Z: "It's not either/or, it is and ... write a thin
; HolyC-to-L_i(z) lowering pass (mapping HolyC expressions directly to
; lattice steps) instead of an x86 CPU emulator."
;
; Two pieces, both from Josef's scripts (holyc_to_lz.py, lz_gate_step.asm):
;   hz_lower  HolyC text -> 8-byte gate words (the host twin is
;             tools/holyc_to_lz.py; the two make the same words)
;   hz_run    the gate dispatcher: each word one step on the lattice cells
;
; A variable is a cell (a, b) of Z[phi], value a*phi + b, a and b 768 bits
; each (Josef's hdgl_zphi_4096 edition: 12 qwords). A plain integer v is
; (0, v). FIRE (a, b) -> (a + b, a) multiplies by phi; WATER (a, b) ->
; (b, a - b) divides by it; HolyC reaches them as Fire(x, n), Water(x, n).
; After FIRE and WATER the ORACLE check holds the norm N = b*b + a*b - a*a
; (taken mod 2^64, a ring map, so exact there) to its sign flip per step.
; Every word carries its CRC8 and is checked before it runs.
;
; Gate word: 0 op  1 step i (a cell-to-cell word: its source slot)
;            2..3 param (int16)  4 slot  5 z  6 flags  7 CRC8
; Export(x) (Josef's EXPORT 0x09) shows the cell as a Float4096 pair:
; "ZPHI4096:<320 Ascii85 atoms>", 64 base-4096 limbs of a, then of b.
;
; A telnet visitor reaches it over the world line (ark telnet → say frame
; → "Q hdgl://world <visitor> <line>"): seed <hex a> <hex b>, exec+ / exec
; <Ascii85 gate words>, run. A visitor's words are kept inside their 1024
; bytes and 4,000,000 steps (see hz_wcmd). tools/send_holyc_to_ark.py sends
; a HolyC file that way. Every script of Josef's this came from, where it
; lives now and why it changed: docs/HOLYC_SCRIPTS.md.
;
;   moire templeos holyc <HolyC text>        lowered and run, on this line
;   moire templeos holyc T:/Demo/Print.HC.Z  a file of TempleOS's disk (T:,
;                                            RedSea in its ISO; .Z expanded
;                                            with TempleOS's own LZW)
;   moire templeos holyc T:/Demo/            its names
;   moire templeos let [steps]               TempleOS's ISO let be: its bytes
;                                            into the gate as they are
;
; The HolyC the pass takes (more as TempleOS's own programs need it):
;     I64 x;  I64 a = <e>, b;  U64 likewise
;     x = <e>;  x += <e>;  x -= <e>;  x *= <e>;  x++;  x--;  x <<= n;  x >>= n;
;     if (<a> <rel> <b>) <body> [else <body>]
;     while (<a> <rel> <b>) <body>
;     for (<x = e>; <a> <rel> <b>; <x++ / x += e / ...>) <body>
;     <body> is { ... } or one statement; rel is < <= > >= == !=
;     Print("text %d ...", <e>, ...);   "text %d ...", <e>, ...;   (%% is %)
;     TempleOS's formats (Kernel/StrPrint.HC): %[-][0][w|*][.p|.*][, t l]
;     [h?|h*|h[-]n] then d u x X b B c C n f; 'x' 'zzzz\n' are I64 constants
;     and 'zzzz\n'; alone prints them (PutChars). 12345.0 and .00123 are
;     F64 literals (Print's arguments): the cell's b holds their bits.
;     Fire(x, n);  Water(x, n);       (multiply / divide by phi^n, n a number)
;     Export(x);  WindExport(x);  DocPrint("%Z", x);   (the cell, Float4096)
;     U0 Main() { ... }  Main;        (no arguments yet: the body runs where it
;                                      stands, the call is taken as said)
;     <e>: numbers (decimal, 0x), variables, + - * << >> (by a number), unary -,
;     ( ); // and /* */ comments.
; Anything else stops it with "not given yet: line N: <the text there>".
; Values are exact integers in Z[phi] (768-bit a and b); a product or a
; comparison whose parts pass 64 bits stops with its reason.
; ════════════════════════════════════════════════════════════════════════════

HZ_NOP      equ 0x00
HZ_FIRE     equ 0x01
HZ_WATER    equ 0x02
HZ_NULL     equ 0x03
HZ_SCALE    equ 0x04
HZ_BRANCH   equ 0x05
HZ_LOOP     equ 0x06
HZ_IOREAD   equ 0x07
HZ_JMP      equ 0x08
; 0x09..0x0C are Josef's (his 06:50 scripts): EXPORT, COPY, ADD_CELL,
; SUB_CELL; a cell-to-cell word carries its source slot in byte 1
HZ_EXPORT   equ 0x09                     ; the cell as Float4096 (ZPHI4096 line)
HZ_MOV      equ 0x0A                     ; COPY      dst = src
HZ_ADD      equ 0x0B                     ; ADD_CELL  dst += src
HZ_SUB      equ 0x0C                     ; SUB_CELL  dst -= src
HZ_LDI      equ 0x0D
HZ_LDH      equ 0x0E
HZ_ADDI     equ 0x0F
HZ_MUL      equ 0x10                     ; cell-to-cell (byte 1)
HZ_NEG      equ 0x11
HZ_CMP      equ 0x12                     ; cell-to-cell (byte 1)
HZ_CMPI     equ 0x13
HZ_PRINT    equ 0x14
HZ_SHR      equ 0x15
HZ_TEXT     equ 0x16
HZ_PRINTF   equ 0x17                     ; Josef's PRINT at 0x17 (08:12): a TempleOS format
HZ_HALT     equ 0xFF

HZ_Z0       equ 0x00
HZ_Z1       equ 0x01
HZ_ZI       equ 0x02
HZ_ZPHI     equ 0x03                     ; 1/phi
HZ_ZM2      equ 0xFE
HZ_ZM1      equ 0xFF
HZ_ORACLE   equ 0x01
HZ_GATE     equ 253                      ; ORACLE_GATE: the slot of control words

HZ_CELL     equ 192                      ; 96 bytes a, 96 bytes b
HZ_B        equ 96
HZ_NTOK     equ 16384
HZ_NWORD    equ 8192
HZ_SRCMAX   equ 0x40000                  ; a file of T: up to 256 KB
HZ_MAXSTEP  equ 200000000                ; a program that never halts stops here
HZ_LSTEP    equ 3000000                  ; moire templeos let: steps, unless given
HZ_VSTEP    equ 4000000                  ; the same for a visitor's (exec, run)
HZ_XMAX     equ 1024                     ; a visitor's program: 128 words at most
HZ_NVIS     equ 8                        ; visitors sending exec+ lines at once
HZ_XSLOT    equ 16 + HZ_XMAX + 8         ; id, bytes so far, age, cells flag, words
HZ_NLOST    equ 16                       ; visitors whose exec+ lines were dropped
HZ_RING     equ 16                       ; Josef's SAY1 export ring: 16 x 256 B

; tokens: 16 bytes: kind, len, punct (dword at +4), value or pointer (+8)
HT_END      equ 0
HT_NUM      equ 1
HT_ID       equ 2
HT_STR      equ 3
HT_P        equ 4
HT_CH       equ 5                        ; 'x' 'zzzz\n': up to 8 bytes, an I64
HT_F        equ 6                        ; 12345.0 .00123: an F64 (its bits)

; Josef's PRINT at 0x17 (08:12; 0x0D..0x16 kept as gate9f had them), read as TempleOS's StrPrintJoin reads a
; format (Kernel/StrPrint.HC on T:): byte 1 the aux number (h<n>, signed;
; -128 is h?), param width | precision << 8, z the format, flags these.
; z 0 with nothing else set shows the whole cell (a*phi+b).
PF_D        equ 0
PF_X        equ 1
PF_B        equ 2
PF_C        equ 3
PF_N        equ 5
PF_U        equ 8
PF_F        equ 9
PRTF_ZERO   equ 0x01
PRTF_LEFT   equ 0x02
PRTF_UPPER  equ 0x04
PRTF_NL     equ 0x08
PRTF_DEC    equ 0x10                     ; his EXPLICIT_PREC
PRTF_COMMA  equ 0x20
PRTF_TRUNC  equ 0x40
PRTF_AUX    equ 0x80

section .text

; ── the command ─────────────────────────────────────────────────────────────
; hz_cmd: rsi = the program's text (the rest of the line), or a file on
; TempleOS's disk: "T:/Demo/Print.HC.Z" or "/Demo/Print.HC.Z" (a directory
; is listed). .Z files are expanded as TempleOS expands them (its LZW).
hz_cmd:
    push rbx
    push r12
    mov  r12, rsi
    lea  rsi, [rel hz_m_head]
    call sub_puts
    mov  rsi, r12
%ifdef HDGL_METAL
    cmp  word [rsi], 'T:'
    jne  .np
    add  rsi, 2
.np:cmp  byte [rsi], '/'
    jne  .text
    call hz_file                         ; rsi = the file's text, or 0
    test rsi, rsi
    jz   .x
.text:
%endif
    mov  byte [rel hz_res], 0
    call hz_lower
    test eax, eax
    jz   .x
    mov  byte [rel hz_res], 1            ; the resident program (world: run)
    lea  rsi, [rel hz_m_words]
    call sub_puts
    mov  eax, [rel hz_nw]
    call sub_putdec
    lea  rsi, [rel hz_m_words2]
    call sub_puts
    mov  byte [rel hz_keep], 0           ; a fresh lattice
    mov  dword [rel hz_maxw], HZ_MAXSTEP
    mov  rsi, hz_code
    mov  ecx, [rel hz_nw]
    call hz_run
.x: pop  r12
    pop  rbx
    ret

%ifdef HDGL_METAL
; ── moire templeos let [show <page> | cells] [steps]: TempleOS's ISO let be
; Its bytes, all of them, from the first, go into the gate as its words just
; as they are: no CRC check, nothing refused, ORACLE not held; a byte the gate
; has no op for does nothing, HALT is only a byte. 256 cells, 768-bit.
; What it prints is laid on the screen in place, 80 x 23, wrapping to the top
; instead of scrolling, so it can be looked at; the run is the same every
; time, so `show <page>` runs it again and keeps only that page's glyphs, and
; `cells` lists the cells it moved. Live, each full page is held on screen
; (1 s, or `hold <ms>`) before the next one is laid, so every glyph is seen.
HZ_LPAGE    equ 80 * 22                  ; rows 0..21; row 22 the status
HZ_LHOLD    equ 1000                     ; ms each full page is held (live)
hz_let:
    push rbx
    push r12
    mov  r12, rsi
    mov  qword [rel hz_lpg], -1          ; live: every glyph, wrapping
    mov  dword [rel hz_lpsz], HZ_LPAGE   ; the whole screen but its last rows
    mov  qword [rel hz_lscr], 0xB8000
    mov  qword [rel hz_lsteps], 0
    mov  qword [rel hz_lzn_n], 0         ; 𝓛ᵢ(z) from n = 0
    mov  qword [rel hz_lzp], 1
    fninit
    mov  byte [rel hz_lcells], 0
    mov  dword [rel hz_lhold], HZ_LHOLD
    cmp  dword [rsi], 'hold'
    jne  .h1
    add  rsi, 4
    call hz_dec
    jc   .h0
    mov  [rel hz_lhold], eax
.h0:mov  r12, rsi
    jmp  .go
.h1:
    cmp  dword [rsi], 'show'
    jne  .c1
    add  rsi, 4
    call hz_dec
    jc   .c0
    dec  rax                             ; pages count from 1
    js   .c0
    mov  [rel hz_lpg], rax
.c0:mov  r12, rsi
    jmp  .go
.c1:cmp  dword [rsi], 'cell'
    jne  .go
    mov  byte [rel hz_lcells], 1
    call ff_skip
    mov  r12, rsi
.go:cmp  byte [rel tf_iso_ok], 0         ; the ISO, read once per boot
    jne  .in
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jnz  .in
    lea  rsi, [rel hz_m_noiso]
    call sub_puts
    jmp  .x
.in:cmp  byte [rel ft_on], 0             ; with its field open: as the field
    je   .rs                             ;   reads out
    call gx_iso
.rs:mov  dword [rel hz_maxw], HZ_LSTEP
    mov  rsi, r12
    call hz_dec                          ; a step count given: that many
    jc   .sz
    test rax, rax
    jz   .sz
    mov  [rel hz_maxw], eax
.sz:mov  eax, [TF_ISO + 16*2048 + 80]    ; its size, from its own PVD
    shl  rax, 11
    mov  rbx, rax
    cmp  byte [rel hz_lcells], 0
    jne  .run
    mov  edi, 0xB8000                    ; its rows cleared, the colours kept
    mov  ecx, HZ_LPAGE
.cl:mov  byte [rdi], ' '
    add  rdi, 2
    dec  ecx
    jnz  .cl
.run:
    mov  qword [rel hz_lpos], 0
    lea  rax, [rel hz_lglyph]
    mov  [rel io_lcapf], rax
    mov  byte [rel io_lcap], 1
    mov  byte [rel hz_keep], 0           ; a fresh lattice
    mov  byte [rel hz_letb], 1
    mov  rsi, TF_ISO
    mov  rcx, rbx
    shr  rcx, 3
    call hz_run
    mov  byte [rel hz_letb], 0
    mov  byte [rel io_lcap], 0
    cmp  byte [rel hz_lcells], 0
    jne  .cells
    mov  word [0x450], 22 << 8           ; the status on the row below them
    lea  rsi, [rel hz_m_ls1]
    call sub_puts
    mov  rax, [rel hz_lpg]
    test rax, rax
    js   .s1
    inc  rax
    call sub_putdec
    lea  rsi, [rel hz_m_lof]
    call sub_puts
.s1:mov  rax, [rel hz_lpos]
    add  rax, HZ_LPAGE - 1
    xor  edx, edx
    mov  ecx, HZ_LPAGE
    div  rcx
    call sub_putdec
    lea  rsi, [rel hz_m_ls2]
    call sub_puts
    mov  rax, [rel hz_lsteps]
    call sub_putdec
    lea  rsi, [rel hz_m_ls3]
    call sub_puts
    jmp  .x
.cells:
    lea  rsi, [rel hz_m_lb]
    call sub_puts
    mov  rax, rbx
    call sub_putdec
    lea  rsi, [rel hz_m_lb2]
    call sub_puts
    mov  rax, [rel hz_lsteps]
    call sub_putdec
    lea  rsi, [rel hz_m_ls3c]
    call sub_puts
    xor  ebx, ebx                        ; the cells it moved
    xor  ecx, ecx
.c: mov  rdi, rcx
    imul rdi, rdi, HZ_CELL
    add  rdi, hz_cells
    xor  eax, eax
    xor  edx, edx
.q: or   rax, [rdi + rdx*8]
    inc  edx
    cmp  edx, HZ_CELL / 8
    jb   .q
    test rax, rax
    jz   .n
    inc  ebx
    cmp  ebx, 16                         ; the first sixteen shown
    ja   .n
    lea  rsi, [rel hz_m_lcell]
    call sub_puts
    mov  eax, ecx
    call sub_putdec
    lea  rsi, [rel hz_m_la]
    call sub_puts
    mov  rax, [rdi]
    call sub_puthex64
    lea  rsi, [rel hz_m_lbv]
    call sub_puts
    mov  rax, [rdi + HZ_B]
    call sub_puthex64
    lea  rsi, [rel hz_m_nl]
    call sub_puts
.n: inc  ecx
    cmp  ecx, 256
    jb   .c
    lea  rsi, [rel hz_m_lmoved]
    call sub_puts
    mov  eax, ebx
    call sub_putdec
    lea  rsi, [rel hz_m_lmoved2]
    call sub_puts
.x: pop  r12
    pop  rbx
    ret

; hz_lglyph: al = one byte it printed (from sub_putc) → laid in place
hz_lglyph:
    push rax
    push rcx
    push rdx
    push rdi
    mov  rcx, [rel hz_lpos]
    cmp  al, 10                          ; a new line: to the next row's start
    je   .nl
    cmp  al, 13
    je   .nl
    cmp  al, 0x0B
    je   .nl
    test al, al
    jz   .x
    mov  rdx, [rel hz_lpg]
    test rdx, rdx
    js   .put                            ; live: wrapping over the page
    push rax
    mov  rax, rcx
    xor  edx, edx
    mov  edi, [rel hz_lpsz]
    div  rdi
    cmp  rax, [rel hz_lpg]               ; only that page's glyphs
    pop  rax
    jne  .adv
    mov  rcx, rdx
    jmp  .pw
.put:push rax
    mov  rax, rcx
    xor  edx, edx
    mov  edi, [rel hz_lpsz]
    div  rdi
    mov  rcx, rdx
    pop  rax
    test rcx, rcx                        ; a new page: the last one held, then
    jnz  .pw                             ;   cleared for this one
    cmp  qword [rel hz_lpos], 0
    je   .pw
    call hz_lturn
.pw:mov  rdi, [rel hz_lscr]
    mov  [rdi + rcx*2], al
.adv:inc qword [rel hz_lpos]
    jmp  .x
.nl:mov  rax, rcx
    xor  edx, edx
    mov  edi, 80
    div  rdi
    inc  rax
    imul rax, rax, 80
    mov  [rel hz_lpos], rax              ; (a page it fills turns at the next glyph)
.x: pop  rdi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; hz_lturn: a full page laid (live): its number on the status row, held
; hz_lhold ms, then the page rows cleared for the next
hz_lturn:
    push rax
    push rcx
    push rdx
    push rdi
    push rsi
    mov  rax, [rel hz_lpos]
    dec  rax
    xor  edx, edx
    mov  ecx, [rel hz_lpsz]
    div  rcx
    inc  rax                             ; this page's number, from 1
    push rax
    call hz_lsrow                        ; "[let] page N", on the status row
    mov  ecx, 80
.c: mov  byte [rdi], ' '
    add  rdi, 2
    loop .c
    call hz_lsrow
    lea  rsi, [rel hz_m_lpage]
.m: lodsb
    test al, al
    jz   .d
    mov  [rdi], al
    add  rdi, 2
    jmp  .m
.d: pop  rax
    lea  rsi, [rel dec_buf + 31]         ; the number, digit by digit
    mov  byte [rsi], 0
    mov  ecx, 10
.dd:xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .dd
.dp:lodsb
    test al, al
    jz   .lz
    mov  [rdi], al
    add  rdi, 2
    jmp  .dp
.lz:call hz_lzshow                       ; 𝓛ᵢ(z) at this n, on the same row
.h: mov  ecx, [rel hz_lhold]
    test ecx, ecx
    jz   .cl
%ifdef HDGL_METAL
    cmp  byte [rel tf_both], 0           ; both: TempleOS keeps running through
    je   .hd                             ;   the hold, the keyboard and mouse
    call tf_bhold                        ;   with it
    jmp  .cl
.hd:
%endif
    call xh_delay_ms
%ifdef HDGL_METAL
    HWIN al, 0x64                        ; the castle: a key on this keyboard
    test al, 1                           ;   (PS/2 or USB) ends the run at its
    jz   .u                              ;   next step; nothing holds the
    HWIN al, 0x60                        ;   console from its user
    jmp  .k
.u: call usb_key
.k: test al, al
    jz   .cl
    js   .cl
    mov  dword [rel hz_maxw], 0
%endif
.cl:mov  rdi, [rel hz_lscr]
    mov  ecx, [rel hz_lpsz]
.cc:mov  byte [rdi], ' '
    add  rdi, 2
    loop .cc
    pop  rsi
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rax
    ret

; ── 𝓛ᵢ(z) beside the run ───────────────────────────────────────────────────
; 𝓛ᵢ(z) = Ω^(−1/Ω)·√(Fₙ·Pₙ·2ⁿ)·(1+z)ⁿ + 1_eff·e^(iπΛ_φ(r)), from Josef's
; "The 5th Element: Aether" (forum 1063): Ω ≡ φ, Λ_φ(r) = log_Ω(r·log_Ω 2)
; − 1/(2Ω), 1_eff = 1 + δ. Not defined there, chosen here (change freely):
; n = the PRINTs so far (each zero is one), Fₙ the nth Fibonacci, Pₙ the nth
; prime, r = the printed cell's value aφ + b, z = 0, δ = 0.005. The first term
; is shown as m·10^E (its log taken, Fₙ by Binet); r ≤ 0 leaves Λ_φ at the
; zero state (log of 0), shown as such, not as a fault.
hz_lzn:                                  ; one more n: Pₙ, r
    push rax
    push rcx
    push rdx
    push r8
    inc  qword [rel hz_lzn_n]
    mov  rcx, [rel hz_lzp]               ; the next prime after Pₙ₋₁
.np:inc  rcx
    cmp  rcx, 2
    jbe  .pf
    mov  r8, 2
.tr:mov  rax, r8
    imul rax, rax
    cmp  rax, rcx
    ja   .pf
    mov  rax, rcx
    xor  edx, edx
    div  r8
    test rdx, rdx
    jz   .np
    inc  r8
    jmp  .tr
.pf:mov  [rel hz_lzp], rcx
    fild qword [r12 + HZ_B]              ; r = aφ + b (low 64 bits each)
    fild qword [r12]
    fmul qword [rel hz_c_phi]
    faddp
    fstp qword [rel hz_lzr]
    pop  r8
    pop  rdx
    pop  rcx
    pop  rax
    ret

; hz_lzshow: rdi = where on the status row → "  L n=… T1=m.mmme+E T2=…"
hz_lzshow:
    push rax
    push rcx
    push rdx
    push rsi
    cmp  qword [rel hz_lzn_n], 0
    je   .x
    lea  rsi, [rel hz_m_lz1]
    call hz_lsput
    mov  rax, [rel hz_lzn_n]
    call hz_lsdec
    lea  rsi, [rel hz_m_lz2]
    call hz_lsput
    ; log10 T1 = −(1/Ω)·log10 Ω + ½·(n·log10 Ω − log10 √5 + log10 Pₙ + n·log10 2)
    fild qword [rel hz_lzn_n]
    fld  st0
    fmul qword [rel hz_c_l10phi]         ; n·log10 Ω
    fxch
    fmul qword [rel hz_c_l102]           ; n·log10 2
    faddp
    fsub qword [rel hz_c_l10s5]
    fldlg2
    fild qword [rel hz_lzp]
    fyl2x                                ; log10 Pₙ
    faddp
    fmul qword [rel hz_c_half]
    fsub qword [rel hz_c_l10k]           ; (1/Ω)·log10 Ω
    fld  st0                             ; L, L
    fstcw [rel hz_lzcw]
    mov  ax, [rel hz_lzcw]
    and  ax, ~0x0C00
    or   ax, 0x0400                      ; round down: E = floor(L)
    mov  [rel hz_lzcw2], ax
    fldcw [rel hz_lzcw2]
    frndint
    fldcw [rel hz_lzcw]
    fld  st0
    fistp qword [rel hz_lzE]             ; E
    fsubp                                ; L − E in [0, 1)
    fldl2t
    fmulp                                ; (L − E)·log2 10, below 3.33
    fld  st0
    frndint                              ; whole and fraction for f2xm1
    fsub st1, st0
    fxch
    f2xm1
    fld1
    faddp
    fscale                               ; m = 10^(L−E)
    fstp st1
    fmul qword [rel hz_c_k1000]
    fistp qword [rel hz_lzm]             ; m·1000
    mov  rax, [rel hz_lzm]
    xor  edx, edx
    mov  ecx, 1000
    div  rcx
    push rdx
    call hz_lsdec                        ; m's whole digit
    mov  al, '.'
    call hz_lsc
    pop  rax
    call hz_ls3                          ; three decimals
    mov  al, 'e'
    call hz_lsc
    mov  rax, [rel hz_lzE]
    call hz_lsdec
    lea  rsi, [rel hz_m_lz3]
    call hz_lsput
    fld  qword [rel hz_lzr]              ; T2 = 1_eff · e^(iπΛ_φ(r))
    ftst
    fnstsw ax
    fstp st0
    sahf
    ja   .pos
    lea  rsi, [rel hz_m_lz0]             ; r ≤ 0: Λ_φ at the zero state
    call hz_lsput
    jmp  .x
.pos:
    fldln2
    fld  qword [rel hz_lzr]
    fmul qword [rel hz_c_lphi2]          ; r · log_Ω 2
    fyl2x                                ; ln(r·log_Ω 2)
    fdiv qword [rel hz_c_lnphi]          ; log_Ω(…)
    fsub qword [rel hz_c_h2phi]          ; − 1/(2Ω): Λ_φ(r)
    fldpi
    fmulp                                ; πΛ
    fsincos                              ; st0 cos, st1 sin
    fmul qword [rel hz_c_1eff]
    fmul qword [rel hz_c_k1000]
    fistp qword [rel hz_lzm]             ; cos part · 1000
    fmul qword [rel hz_c_1eff]
    fmul qword [rel hz_c_k1000]
    fistp qword [rel hz_lzE]             ; sin part · 1000
    mov  rax, [rel hz_lzm]
    call hz_lsfix
    mov  rax, [rel hz_lzE]
    test rax, rax
    js   .sn
    push rax
    mov  al, '+'
    call hz_lsc
    pop  rax
.sn:call hz_lsfix
    mov  al, 'i'
    call hz_lsc
.x: pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret

hz_lsput:                                ; rsi → the row at rdi (stops at its end)
    lodsb
    test al, al
    jz   .x
    call hz_lsc
    jmp  hz_lsput
.x: ret
hz_lsc:                                  ; al at rdi, if still on the row
    push rdx
    mov  rdx, rdi
    sub  rdx, [rel hz_lscr]
    shr  rdx, 1
    sub  edx, [rel hz_lpsz]
    cmp  edx, 80
    pop  rdx
    jae  .x
    mov  [rdi], al
    add  rdi, 2
.x: ret
hz_lsdec:                                ; rax signed → the row
    push rcx
    push rdx
    push rsi
    test rax, rax
    jns  .p
    push rax
    mov  al, '-'
    call hz_lsc
    pop  rax
    neg  rax
.p: lea  rsi, [rel dec_buf + 31]
    mov  byte [rsi], 0
    mov  ecx, 10
.d: xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .d
    call hz_lsput
    pop  rsi
    pop  rdx
    pop  rcx
    ret
hz_ls3:                                  ; rax 0..999 as three digits
    push rcx
    push rdx
    mov  ecx, 10
    xor  edx, edx
    div  rcx                             ; rdx = last digit
    push rdx
    xor  edx, edx
    div  rcx                             ; rax = first, rdx = middle
    push rdx
    add  al, '0'
    call hz_lsc
    pop  rax
    add  al, '0'
    call hz_lsc
    pop  rax
    add  al, '0'
    call hz_lsc
    pop  rdx
    pop  rcx
    ret
hz_lsfix:                                ; rax = x·1000 signed → "x.xxx"
    push rcx
    push rdx
    test rax, rax
    jns  .p
    push rax
    mov  al, '-'
    call hz_lsc
    pop  rax
    neg  rax
.p: xor  edx, edx
    mov  ecx, 1000
    div  rcx
    push rdx
    call hz_lsdec
    mov  al, '.'
    call hz_lsc
    pop  rax
    call hz_ls3
    pop  rdx
    pop  rcx
    ret

; hz_lsrow: rdi = the status row, below the glyphs
hz_lsrow:
    mov  edi, [rel hz_lpsz]
    add  rdi, rdi
    add  rdi, [rel hz_lscr]
    ret

; ── moire templeos both: the stepper and the gate at the same time ────────
; TempleOS's face is stepped by rfOS (gateless) and, in the same turns, the
; gate takes the same ISO's bytes as they are (as `let`): each turn of the
; face, HZ_BTURN more gate words. TempleOS's screen is the same size as in
; gateless and live (rows 0..22); the gate's glyphs run along row 23 as they
; are laid, row 24 their status and 𝓛ᵢ(z). No holds: TempleOS never waits.
; (`moire templeos let` shows the gate's pages whole, each held.) `moire templeos` resumes both, as it resumes the face.
HZ_BTURN    equ 200                      ; gate words a turn of the face
HZ_BROW     equ 12
HZ_BROWS    equ 10
hz_bopen:
    mov  qword [rel hz_lpg], -1
    mov  dword [rel hz_lpsz], 80         ; one row of glyphs under TempleOS's
    mov  qword [rel hz_lscr], 0xB8000 + 23 * 160 ; whole screen, its status below
    mov  dword [rel hz_lhold], 0         ; no holds: the face never waits
    mov  qword [rel hz_lpos], 0
    mov  qword [rel hz_lsteps], 0
    mov  qword [rel hz_lzn_n], 0         ; 𝓛ᵢ(z) from n = 0
    mov  qword [rel hz_lzp], 1
    fninit
    mov  byte [rel hz_ldone], 0
    mov  byte [rel hz_lfirst], 1
    rdtsc                                ; the CPU's clock, against 50 ms of the
    shl  rdx, 32                         ;   machine's timer: counts per ms, for
    or   rax, rdx                        ;   the holds that run the face
    mov  rcx, rax
    push rcx
    mov  ecx, 50
    call xh_delay_ms
    pop  rcx
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    sub  rax, rcx
    xor  edx, edx
    mov  ecx, 50
    div  rcx
    or   rax, 1                          ; (never a zero count)
    mov  [rel hz_tscms], rax
    mov  edi, 0xB8000 + 23 * 160
    mov  ecx, 80 * 2
.c: mov  byte [rdi], ' '
    add  rdi, 2
    loop .c
    ret

; hz_bturn: one turn of the gate beside the face (caller's registers kept)
hz_bturn:
    cmp  byte [rel tf_both], 0
    je   .r
    cmp  byte [rel hz_ldone], 0
    jne  .r
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    lea  rax, [rel hz_lglyph]
    mov  [rel io_lcapf], rax
    mov  byte [rel io_lcap], 1
    mov  byte [rel hz_letb], 1
    xor  eax, eax
    cmp  byte [rel hz_lfirst], 0
    sete al                              ; the first turn: a fresh lattice
    mov  [rel hz_keep], al
    mov  [rel hz_lres], al
    mov  eax, HZ_BTURN
    cmp  byte [rel hz_lfirst], 0
    jne  .m
    add  eax, [rel hz_work]
.m: mov  [rel hz_maxw], eax
    mov  eax, [TF_ISO + 16*2048 + 80]
    shl  rax, 11
    mov  rcx, rax
    shr  rcx, 3
    mov  rsi, TF_ISO
    cmp  byte [rel tf_self], 0           ; self: TempleOS's own memory, its
    je   .rn                             ;   528 MB from 0, as it is this turn
    mov  rcx, 0x21000000 >> 3            ;   (what it compiles lands in it)
    mov  rsi, TF_GRAM
    call hz_where                        ; and from where it is working now
.rn:call hz_run
    mov  byte [rel hz_letb], 0
    mov  byte [rel io_lcap], 0
    mov  byte [rel hz_lres], 0
    mov  byte [rel hz_keep], 0
    mov  byte [rel hz_lfirst], 0
    cmp  byte [rel tf_self], 0           ; self: the gate goes on as long as
    je   .ns                             ;   TempleOS does; a word that leaves
    lea  rax, [rel hz_m_out]             ;   its memory comes round to the
    cmp  [rel hz_lwhy], rax              ;   start again (a ring, not a reading)
    jne  .sw
    mov  rax, TF_GRAM
    mov  [rel hz_pc], rax
.sw:call hz_dance                        ; the turn's 𝓛ᵢ(z) sets the stepper's next share
    mov  qword [rel hz_work], 0          ; each turn its own share
    call hz_lsrow                        ; its row: steps so far, and where in
    mov  ecx, 80                         ;   TempleOS's memory it is now
    push rdi
.sc:mov  byte [rdi], ' '
    add  rdi, 2
    loop .sc
    pop  rdi
    lea  rsi, [rel hz_m_self]
    call .put
    mov  rax, [rel hz_lsteps]
    call .dec
    lea  rsi, [rel hz_m_sat]
    call .put
    mov  rax, [rel hz_pc]
    sub  rax, TF_GRAM
    mov  ecx, 8                          ; its address in TempleOS, 8 hex digits
    rol  eax, 4
.hx:push rax
    and  eax, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .h1
    add  al, 7
.h1:mov  [rdi], al
    add  rdi, 2
    pop  rax
    rol  eax, 4
    loop .hx
    jmp  .x
.put:lodsb
    test al, al
    jz   .pr
    mov  [rdi], al
    add  rdi, 2
    jmp  .put
.pr:ret
.dec:lea rsi, [rel dec_buf + 31]
    mov  byte [rsi], 0
    mov  ecx, 10
.d1:xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .d1
    jmp  .put
.ns:
    lea  rax, [rel hz_m_long]            ; only its turn's share ended: on
    cmp  [rel hz_lwhy], rax              ;   next turn
    jne  .d
    cmp  qword [rel hz_work], HZ_LSTEP
    jb   .x
.d: mov  byte [rel hz_ldone], 1          ; the gate's run ended: said on its row
    call hz_lsrow
    mov  ecx, 80
    push rdi
.cl:mov  byte [rdi], ' '
    add  rdi, 2
    loop .cl
    pop  rdi
    lea  rsi, [rel hz_m_bdone]
.p: lodsb
    test al, al
    jz   .n
    mov  [rdi], al
    add  rdi, 2
    jmp  .p
.n: mov  rax, [rel hz_lsteps]
    lea  rsi, [rel dec_buf + 31]
    mov  byte [rsi], 0
    mov  ecx, 10
.dd:xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .dd
.dp:lodsb
    test al, al
    jz   .x
    mov  [rdi], al
    add  rdi, 2
    jmp  .dp
.x: pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
.r: ret

; ── the dance (self): neither runs alone ───────────────────────────────────
; hz_where: the gate's next word is where the guest is working: the page of its
; RIP, through its own page tables (no fault given to it if not mapped then)
hz_where:
    push rax
    push rcx
    push rdx
    mov  rcx, [rel gx_cr2]
    mov  dl, [rel gx_pfault]
    push rcx
    push rdx
    mov  rax, [rel gx_rip]
    cmp  byte [rel gx_m64], 0
    jne  .l
    add  rax, [rel gx_base + 8]
.l: xor  edx, edx
    call gx_xlat
    jc   .n
    mov  rcx, TF_GRAM
    cmp  rax, rcx                        ; inside its RAM: the gate is there
    jb   .n
    add  rcx, 0x21000000
    cmp  rax, rcx
    jae  .n
    and  rax, ~0xFFF
    mov  [rel hz_pc], rax
.n: pop  rdx
    pop  rcx
    mov  [rel gx_pfault], dl
    mov  [rel gx_cr2], rcx
    pop  rdx
    pop  rcx
    pop  rax
    ret

; hz_dance: 𝓛ᵢ(z)'s phase this turn, cos πΛ_φ(r) (r the last printed cell;
; the zero state when r ≤ 0), sets how many of the guest's instructions the
; stepper carries out next: GX_SLICE·(2 + cos)/2, 100,000..300,000. And the
; guest as the stepper left it (its registers and RIP, folded) is touched on Ω,
; the face's own key, as everything it touches is.
hz_dance:
    push rax
    push rcx
    push rdx
    mov  eax, GX_SLICE                   ; the zero state: cos = 0
    fld  qword [rel hz_lzr]
    ftst
    fnstsw ax
    fstp st0
    sahf
    mov  eax, GX_SLICE
    jbe  .s
    fldln2
    fld  qword [rel hz_lzr]
    fmul qword [rel hz_c_lphi2]
    fyl2x
    fdiv qword [rel hz_c_lnphi]
    fsub qword [rel hz_c_h2phi]          ; Λ_φ(r)
    fldpi
    fmulp
    fcos
    fld1
    fadd st0, st0
    faddp                                ; 2 + cos
    mov  dword [rel hz_dtmp], GX_SLICE / 2
    fimul dword [rel hz_dtmp]
    fistp dword [rel hz_dtmp]
    mov  eax, [rel hz_dtmp]
.s: mov  [rel gx_share], eax
    xor  eax, eax                        ; the fold of the guest's state
    xor  ecx, ecx
    mov  rdx, [rel gx_rip]
.f: rol  rdx, 13
    xor  rdx, [vx_g + rcx*8]
    inc  ecx
    cmp  ecx, 16
    jb   .f
    push r9
    push r10
    push r11
    mov  r10, rdx
    mov  r11, (1 << 47) | 0x5E1F         ; the face's own view, "self"
    xor  r9d, r9d
    mov  al, [rel hw_who]
    mov  byte [rel hw_who], HW_FACE
    call hw_T
    mov  [rel hw_who], al
    pop  r11
    pop  r10
    pop  r9
    pop  rdx
    pop  rcx
    pop  rax
    ret

; hz_dec: rsi → rax = a decimal number, CF if none
hz_dec:
    xor  eax, eax
.s: cmp  byte [rsi], ' '
    jne  .d
    inc  rsi
    jmp  .s
.d: movzx edx, byte [rsi]
    sub  edx, '0'
    cmp  edx, 9
    ja   .no
.l: movzx edx, byte [rsi]
    sub  edx, '0'
    cmp  edx, 9
    ja   .ok
    imul rax, rax, 10
    add  rax, rdx
    inc  rsi
    jmp  .l
.ok:clc
    ret
.no:stc
    ret

; ── T: (TempleOS's disk: RedSea inside its ISO) ────────────────────────────
; hz_file: rsi = "/dir/…/name" → rsi = the file's text (0-terminated, at
; hz_srcbuf), or 0 with the reason shown (a directory: its names shown)
hz_file:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov  r12, rsi
    cmp  byte [rel tf_iso_ok], 0         ; the ISO, read once per boot
    jne  .in
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jnz  .in
    lea  rsi, [rel hz_m_noiso]
    jmp  .fail
.in:cmp  byte [rel ft_on], 0             ; with its field open: T: is what
    je   .rs                             ;   the field reads out
    call gx_iso
.rs:mov  ebx, TF_ISO                     ; the RedSea boot block (88 on the
    xor  ecx, ecx                        ;   released ISO): signature 0x88, AA55
.fb:cmp  byte [rbx + 3], 0x88
    jne  .fn
    cmp  word [rbx + 510], 0xAA55
    je   .fo
.fn:add  ebx, 512
    inc  ecx
    cmp  ecx, 512
    jb   .fb
    lea  rsi, [rel hz_m_nors]
    jmp  .fail
.fo:mov  r13, [rbx + 24]                 ; root block
    mov  rax, r13
    shl  rax, 9
    mov  r14, [TF_ISO + rax + 40 + 8]    ; its "." entry: the directory's size
.comp:
    cmp  byte [r12], '/'
    jne  .c0
    inc  r12
    jmp  .comp
.c0:cmp  byte [r12], ' '
    jbe  .dir                            ; the path ended on a directory
    mov  r15, r13                        ; walk this directory's 64-byte entries
    shl  r15, 9
    add  r15, TF_ISO
    lea  r9, [r15 + r14]
.e: cmp  r15, r9
    jae  .nf
    lea  rsi, [r15 + 2]                  ; its name
    mov  rdi, r12
.cm:mov  al, [rsi]
    mov  dl, [rdi]
    cmp  dl, '/'
    je   .ce
    cmp  dl, ' '
    jbe  .ce
    test al, al
    jz   .nx
    or   al, 0x20                        ; (case as TempleOS ignores it)
    or   dl, 0x20
    cmp  al, dl
    jne  .nx
    inc  rsi
    inc  rdi
    jmp  .cm
.ce:cmp  byte [rsi], 0
    jne  .nx
    mov  r12, rdi                        ; found
    mov  r13, [r15 + 40]
    mov  r14, [r15 + 48]
    test word [r15], 0x10                ; a directory: go on into it
    jnz  .comp
    cmp  byte [r12], ' '
    ja   .nf
    jmp  .filef
.nx:add  r15, 64
    jmp  .e
.nf:lea  rsi, [rel hz_m_nf]
    jmp  .fail
.dir:                                    ; list it
    mov  r15, r13
    shl  r15, 9
    add  r15, TF_ISO
    lea  r9, [r15 + r14]
.dl:cmp  r15, r9
    jae  .dle
    cmp  byte [r15 + 2], 0
    je   .dln
    cmp  byte [r15 + 2], '.'
    je   .dln
    lea  rsi, [r15 + 2]
    call sub_puts
    test word [r15], 0x10
    jz   .dls
    mov  al, '/'
    call sub_putc
.dls:
    mov  al, ' '
    call sub_putc
.dln:
    add  r15, 64
    jmp  .dl
.dle:
    mov  al, 10
    call sub_putc
    xor  esi, esi
    jmp  .x
.filef:
    mov  rsi, r13                        ; the file's bytes
    shl  rsi, 9
    add  rsi, TF_ISO
    mov  rdi, hz_srcbuf
    lea  rax, [r12 - 2]                  ; name ends ".Z": TempleOS's LZW
    cmp  word [rax], '.Z'
    jne  .raw
    call hz_expand
    jmp  .term
.raw:
    mov  rcx, r14
    cmp  rcx, HZ_SRCMAX
    jbe  .rc
    mov  ecx, HZ_SRCMAX
.rc:mov  rax, rcx
    rep  movsb
.term:
    mov  rdi, hz_srcbuf
    mov  byte [rdi + rax], 0
    push rax
    lea  rsi, [rel hz_m_file]
    call sub_puts
    pop  rax
    call sub_putdec
    lea  rsi, [rel hz_m_file2]
    call sub_puts
    mov  rsi, hz_srcbuf
    jmp  .x
.fail:
    call sub_puts
    xor  esi, esi
.x: pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; hz_expand: rsi = TempleOS CArcCompress (I64 compressed_size,
; expanded_size; U8 type; body), rdi = out → rax = bytes out.
; TempleOS's own LZW (Kernel/Compress.HC, ArcExpandBuf): codes from 9 bits
; (8-bit text; 8 for 7-bit) to 12, the table's entries recycled at 12 bits.
HX_NONE equ 0xFFFF
hz_expand:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  r12, rsi                        ; arc
    mov  r13, rdi                        ; out
    mov  r14, [rsi + 8]                  ; expanded size
    cmp  r14, HZ_SRCMAX
    jbe  .sz
    mov  r14d, HZ_SRCMAX
.sz:movzx eax, byte [rsi + 16]
    cmp  al, 1                           ; CT_NONE: as it is
    jne  .lzw
    lea  rsi, [r12 + 17]
    mov  rcx, r14
    rep  movsb
    mov  rax, r14
    jmp  .x
.lzw:
    mov  ecx, 8
    cmp  al, 2
    jne  .b8
    mov  ecx, 7
.b8:mov  eax, 1
    shl  eax, cl
    mov  [rel hx_min], eax
    mov  [rel hx_free], eax
    inc  ecx
    mov  [rel hx_nbits], ecx
    mov  eax, 1
    shl  eax, cl
    mov  [rel hx_limit], eax
    mov  rdi, hx_hash                    ; every list empty
    mov  ecx, 4096
    mov  ax, HX_NONE
    rep  stosw
    mov  rdi, hx_nxt
    mov  ecx, 4096
    rep  stosw
    mov  dword [rel hx_cur], HX_NONE
    mov  dword [rel hx_nxte], HX_NONE
    mov  byte [rel hx_used], 1
    call hx_get
    mov  byte [rel hx_used], 1
    mov  r15, [r12]                      ; compressed size, in bits
    shl  r15, 3
    mov  ebp, 17 * 8                     ; bit position
    xor  ebx, ebx                        ; bytes out
    call hx_bits                         ; the first code: a byte
    mov  [r13], al
    inc  ebx
    mov  [rel hx_last], eax
    call hx_get
    mov  eax, [rel hx_last]
    mov  [rel hx_lch], eax
.l: cmp  rbx, r14
    jae  .done
    mov  eax, [rel hx_nbits]
    add  rax, rbp
    cmp  rax, r15
    ja   .done
    call hx_bits                         ; b
    mov  r8d, eax
    mov  r9, hx_stk                      ; the stack, bytes pushed
    xor  r10d, r10d
    mov  edx, eax                        ; code
    cmp  eax, [rel hx_cur]
    jne  .w
    mov  eax, [rel hx_lch]
    mov  [r9 + r10], al
    inc  r10d
    mov  edx, [rel hx_last]
.w: cmp  edx, [rel hx_min]
    jb   .we
    mov  rax, hx_ch
    mov  al, [rax + rdx]
    mov  [r9 + r10], al
    inc  r10d
    mov  rax, hx_base
    movzx edx, word [rax + rdx*2]
    cmp  r10d, 4095
    jb   .w
.we:mov  [r9 + r10], dl
    inc  r10d
    mov  [rel hx_lch], edx
    mov  byte [rel hx_used], 1           ; the entry: (last, last_ch)
    mov  ecx, [rel hx_cur]
    cmp  ecx, 4096
    jae  .ng
    mov  eax, [rel hx_last]
    mov  rdi, hx_base
    mov  [rdi + rcx*2], ax
    mov  rdi, hx_ch
    mov  [rdi + rcx], dl
    mov  rdi, hx_hash
    mov  si, [rdi + rax*2]
    mov  [rdi + rax*2], cx
    mov  rdi, hx_nxt
    mov  [rdi + rcx*2], si
.ng:call hx_get
.o: test r10d, r10d                      ; the stack out, last in first
    jz   .on
    cmp  rbx, r14
    jae  .on
    dec  r10d
    mov  al, [r9 + r10]
    mov  [r13 + rbx], al
    inc  ebx
    jmp  .o
.on:mov  [rel hx_last], r8d
    jmp  .l
.done:
    mov  rax, rbx
.x: pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret
; hx_bits: the next code (hx_nbits wide) at bit rbp of r12; rbp past it
hx_bits:
    mov  rax, rbp
    shr  rax, 3
    mov  eax, [r12 + rax]
    mov  ecx, ebp
    and  ecx, 7
    shr  eax, cl
    mov  ecx, [rel hx_nbits]
    mov  edx, 1
    shl  edx, cl
    dec  edx
    and  eax, edx
    add  rbp, rcx
    ret
; hx_get: ArcEntryGet: the next free entry (recycled at 12 bits)
hx_get:
    cmp  byte [rel hx_used], 0
    je   .x
    mov  byte [rel hx_used], 0
    mov  ecx, [rel hx_free]
    mov  eax, [rel hx_nxte]
    mov  [rel hx_cur], eax
    cmp  dword [rel hx_nbits], 12
    jae  .full
    mov  [rel hx_nxte], ecx
    inc  ecx
    cmp  ecx, [rel hx_limit]
    jne  .s
    inc  dword [rel hx_nbits]
    shl  dword [rel hx_limit], 1
    jmp  .s
.full:
    inc  ecx
    cmp  ecx, [rel hx_limit]
    jne  .f1
    mov  ecx, [rel hx_min]
.f1:mov  rax, hx_hash
    cmp  word [rax + rcx*2], HX_NONE
    jne  .full
    mov  [rel hx_nxte], ecx
    mov  rax, hx_base                    ; out of its parent's list
    movzx edx, word [rax + rcx*2]
    mov  rax, hx_hash
    movzx r11d, word [rax + rdx*2]
    mov  rsi, hx_nxt
    cmp  r11d, ecx
    jne  .u
    mov  r11w, [rsi + rcx*2]
    mov  [rax + rdx*2], r11w
    jmp  .s
.u: cmp  r11d, HX_NONE
    je   .s
    cmp  [rsi + r11*2], cx
    je   .uu
    movzx r11d, word [rsi + r11*2]
    jmp  .u
.uu:mov  ax, [rsi + rcx*2]
    mov  [rsi + r11*2], ax
.s: mov  [rel hx_free], ecx
.x: ret
%endif

; ── the lowering pass ───────────────────────────────────────────────────────
; hz_lower: rsi = HolyC text (0-terminated) → eax = 1 and words at hz_code,
; or 0 with the reason shown (its line)
;
; Blocks: 1 if, 2 else, 3 while, 4 plain / a function's body, 5 for.
; HZ_B1 marks a body of one statement (no braces), HZ_B2 that it has begun:
; at the next statement's start such a block closes by itself.
HZ_B1       equ 0x100
HZ_B2       equ 0x200
hz_lower:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  [rel hz_esp], rsp
    mov  [rel hz_txt0], rsi
    call hz_tokenize
    mov  dword [rel hz_tp], 0
    mov  dword [rel hz_nw], 0
    mov  dword [rel hz_ns], 0
    mov  dword [rel hz_nb], 0
    mov  dword [rel hz_nexp], 0
.st:mov  ecx, [rel hz_nb]                ; a one-statement body that is done
    test ecx, ecx
    jz   .st0
    dec  ecx
    shl  ecx, 4
    mov  rdi, hz_blk
    add  rdi, rcx
    test dword [rdi], HZ_B1
    jz   .st0
    test dword [rdi], HZ_B2
    jnz  .auto
    or   dword [rdi], HZ_B2
.st0:
    call hz_tok                          ; rbx = the token now
    movzx eax, byte [rbx]
    cmp  al, HT_END
    je   .end
    cmp  al, HT_STR
    je   .str
    cmp  al, HT_CH
    je   .chr
    cmp  al, HT_ID
    je   .id
    cmp  al, HT_P
    jne  hz_bad
    mov  eax, [rbx + 4]
    cmp  eax, '{'
    je   .open
    cmp  eax, '}'
    je   .close
    cmp  eax, ';'
    jne  hz_bad
    call hz_next
    jmp  .st
.open:
    call hz_next
    mov  eax, 4                          ; a plain block
    xor  edx, edx
    xor  ecx, ecx
    xor  r8d, r8d
    call hz_push
    jmp  .st
.auto:
    call hz_pop
    jmp  .closek
.close:
    call hz_next
    call hz_pop                          ; eax kind, edx first, ecx second, r8d
    test eax, HZ_B1
    jnz  hz_bad                          ; (a } where a statement was owed)
.closek:
    and  eax, 0xFF
    cmp  eax, 1
    je   .cif
    cmp  eax, 2
    je   .celse
    cmp  eax, 3
    je   .cwhile
    cmp  eax, 5
    je   .cfor
    jmp  .st
.cif:
    mov  r12d, edx                       ; the BRANCH word
    call hz_tok
    lea  rsi, [rel hz_k_else]
    call hz_isid
    jnz  .cif1
    mov  al, HZ_JMP                      ; else: the if body jumps past it
    xor  edx, edx
    mov  ecx, HZ_GATE
    mov  bx, HZ_ZPHI
    call hz_emit
    mov  r13d, eax
    mov  edx, r12d
    call hz_patch_here
    call hz_next
    mov  eax, 2
    mov  edx, r13d
    xor  ecx, ecx
    xor  r8d, r8d
    jmp  .body
.cif1:
    mov  edx, r12d
    call hz_patch_here
    jmp  .st
.celse:
    call hz_patch_here                   ; edx = the JMP word
    jmp  .st
.cfor:                                   ; the step, then back to the condition
    mov  r12d, edx
    mov  r13d, ecx
    mov  r14d, [rel hz_tp]
    mov  [rel hz_tp], r8d
    call hz_simple
    mov  eax, ')'
    call hz_want
    mov  [rel hz_tp], r14d
    mov  edx, r12d
    mov  ecx, r13d
.cwhile:
    mov  r12d, edx                       ; top
    mov  r13d, ecx                       ; the LOOP word
    mov  al, HZ_JMP
    xor  edx, edx
    mov  ecx, HZ_GATE
    mov  bx, HZ_ZPHI
    call hz_emit                         ; eax = its word
    mov  edx, r12d
    sub  edx, eax
    dec  edx                             ; back to the condition
    call hz_setp
    mov  edx, r13d
    call hz_patch_here
    jmp  .st
; .body: a block's body: { … } or one statement. eax kind, edx, ecx, r8d
.body:
    push rax
    call hz_tok
    cmp  byte [rbx], HT_P
    jne  .b1
    cmp  dword [rbx + 4], '{'
    jne  .b1
    call hz_next
    pop  rax
    call hz_push
    jmp  .st
.b1:pop  rax
    or   eax, HZ_B1 | HZ_B2
    call hz_push
    jmp  .st0                            ; (begun: its statement now)
.str:                                    ; "text %d…", values;
    call hz_fmt
    mov  eax, ';'
    call hz_want
    jmp  .st
.chr:                                    ; 'zzzz\n'; PutChars: up to its 0
    mov  rax, [rbx + 8]
    call hz_next
    push r14
    xor  r14d, r14d
    mov  rdi, hz_fbuf
.cb:test al, al
    jz   .cbx
    mov  [rdi + r14], al
    inc  r14d
    shr  rax, 8
    jmp  .cb
.cbx:
    call hz_fmt.flush
    pop  r14
    mov  eax, ';'
    call hz_want
    jmp  .st
.id:
    lea  rsi, [rel hz_k_if]
    call hz_isid
    jz   .if
    lea  rsi, [rel hz_k_while]
    call hz_isid
    jz   .while
    lea  rsi, [rel hz_k_for]
    call hz_isid
    jz   .for
    lea  rsi, [rel hz_k_print]
    call hz_isid
    jz   .print
    lea  rsi, [rel hz_k_fire]
    call hz_isid
    jz   .fire
    lea  rsi, [rel hz_k_water]
    call hz_isid
    jz   .water
    lea  rsi, [rel hz_k_export]
    call hz_isid
    jz   .export
    lea  rsi, [rel hz_k_wexport]
    call hz_isid
    jz   .export
    lea  rsi, [rel hz_k_docprint]
    call hz_isid
    jz   .docprint
    lea  rsi, [rel hz_k_u0]
    call hz_isid
    jz   .type
    lea  rsi, [rel hz_k_i64]
    call hz_isid
    jz   .type
    lea  rsi, [rel hz_k_u64]
    call hz_isid
    jz   .type
    jmp  .stmt
.if:
    call hz_next
    call hz_cond
    mov  al, HZ_BRANCH
    xor  edx, edx
    mov  ecx, HZ_GATE
    mov  bx, HZ_ZI
    call hz_emit
    mov  edx, eax
    mov  eax, 1
    xor  ecx, ecx
    xor  r8d, r8d
    jmp  .body
.while:
    call hz_next
    mov  r12d, [rel hz_nw]               ; the condition is the loop's top
    call hz_cond
    mov  al, HZ_LOOP
    xor  edx, edx
    mov  ecx, HZ_GATE
    mov  bx, HZ_ZPHI
    call hz_emit
    mov  ecx, eax
    mov  eax, 3
    mov  edx, r12d
    xor  r8d, r8d
    jmp  .body
.for:                                    ; for (init; cond; step) body
    call hz_next
    mov  eax, '('
    call hz_want
    call hz_simple
    mov  eax, ';'
    call hz_want
    mov  r12d, [rel hz_nw]               ; top: the condition
    call hz_rel
    mov  eax, ';'
    call hz_want
    mov  al, HZ_LOOP
    xor  edx, edx
    mov  ecx, HZ_GATE
    mov  bx, HZ_ZPHI
    call hz_emit
    mov  r13d, eax
    mov  r14d, [rel hz_tp]               ; the step: lowered after the body
    xor  ecx, ecx                        ; past it to its ")"
.fs:call hz_tok
    cmp  byte [rbx], HT_END
    je   hz_bad
    cmp  byte [rbx], HT_P
    jne  .fn1
    cmp  dword [rbx + 4], '('
    jne  .fs1
    inc  ecx
    jmp  .fn1
.fs1:
    cmp  dword [rbx + 4], ')'
    jne  .fn1
    test ecx, ecx
    jz   .fe
    dec  ecx
.fn1:
    call hz_next
    jmp  .fs
.fe:call hz_next
    mov  eax, 5
    mov  edx, r12d
    mov  ecx, r13d
    mov  r8d, r14d
    jmp  .body
.type:                                   ; U0 F() { / I64 a = 1, b;
    call hz_next
    call hz_tok
    cmp  byte [rbx], HT_ID
    jne  hz_bad
    mov  r12, rbx
    call hz_next
    call hz_tok
    cmp  byte [rbx], HT_P
    jne  .decl
    cmp  dword [rbx + 4], '('
    jne  .decl
    call hz_next                         ; a function: no arguments yet; its
    mov  eax, ')'                        ;   body runs where it stands
    call hz_want
    mov  eax, '{'
    call hz_want
    mov  eax, 4
    xor  edx, edx
    xor  ecx, ecx
    xor  r8d, r8d
    call hz_push
    jmp  .st
.decl:
    mov  rbx, r12                        ; the name
    call hz_sym
    mov  r13d, eax
    call hz_tok
    cmp  byte [rbx], HT_P
    jne  hz_bad
    cmp  dword [rbx + 4], '='
    jne  .d0
    call hz_next
    mov  edx, r13d
    call hz_assign
    jmp  .d1
.d0:xor  edx, edx                        ; no value: 0
    mov  ecx, r13d
    call hz_const
.d1:call hz_tok
    cmp  byte [rbx], HT_P
    jne  hz_bad
    cmp  dword [rbx + 4], ','
    jne  .d2
    call hz_next
    call hz_tok
    cmp  byte [rbx], HT_ID
    jne  hz_bad
    mov  r12, rbx
    call hz_next
    jmp  .decl
.d2:mov  eax, ';'
    call hz_want
    jmp  .st
.print:                                  ; Print("text %d…", values);
    call hz_next
    mov  eax, '('
    call hz_want
    call hz_tok
    cmp  byte [rbx], HT_STR
    jne  hz_bad
    call hz_fmt
    mov  eax, ')'
    call hz_want
    mov  eax, ';'
    call hz_want
    jmp  .st
.fire:
    mov  r14d, HZ_FIRE | (HZ_Z0 << 8)
    jmp  .fw
.water:
    mov  r14d, HZ_WATER | (HZ_ZM2 << 8)
.fw:call hz_next
    mov  eax, '('
    call hz_want
    call hz_tok
    cmp  byte [rbx], HT_ID
    jne  hz_bad
    call hz_sym
    mov  r12d, eax
    call hz_next
    mov  eax, ','
    call hz_want
    call hz_tok
    cmp  byte [rbx], HT_NUM
    jne  hz_bad
    mov  edx, [rbx + 8]
    call hz_next
    mov  eax, r14d                       ; al = op
    mov  ebx, r14d
    shr  ebx, 8                          ; bl = z
    mov  bh, HZ_ORACLE
    mov  ecx, r12d
    call hz_emit
    mov  eax, ')'
    call hz_want
    mov  eax, ';'
    call hz_want
    jmp  .st
.docprint:                               ; DocPrint("%Z", x); : Export(x)
    call hz_next
    mov  eax, '('
    call hz_want
    call hz_tok
    cmp  byte [rbx], HT_STR
    jne  hz_bad
    mov  rsi, [rbx + 8]
    cmp  byte [rbx + 1], 2
    jne  hz_bad
    cmp  word [rsi], '%Z'
    jne  hz_bad
    call hz_next
    mov  eax, ','
    call hz_want
    jmp  .exv
.export:                                 ; Export(x); WindExport(x);
    call hz_next                         ;   (Josef's EXPORT, 0x09)
    mov  eax, '('
    call hz_want
.exv:
    call hz_tok
    cmp  byte [rbx], HT_ID
    jne  hz_bad
    call hz_sym
    mov  ecx, eax
    call hz_next
    mov  edx, [rel hz_nexp]              ; the stream tag: exports so far
    and  edx, 0x7FFF
    inc  dword [rel hz_nexp]
    mov  al, HZ_EXPORT
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    mov  eax, ')'
    call hz_want
    mov  eax, ';'
    call hz_want
    jmp  .st
.stmt:                                   ; Name; / Name(); : the function above
    mov  rdi, [rel hz_tokp]              ;   (its body ran where it stands)
    mov  ecx, [rel hz_tp]
    shl  ecx, 4
    cmp  byte [rdi + rcx + 16], HT_P
    jne  .s1
    cmp  dword [rdi + rcx + 16 + 4], ';'
    je   .call
    cmp  dword [rdi + rcx + 16 + 4], '('
    jne  .s1
    cmp  byte [rdi + rcx + 32], HT_P
    jne  .s1
    cmp  dword [rdi + rcx + 32 + 4], ')'
    jne  .s1
    call hz_next
    call hz_next
.call:
    call hz_next
    jmp  .semi
.s1:call hz_simple                       ; x = e; x += e; x++; x <<= n; …
.semi:
    mov  eax, ';'
    call hz_want
    jmp  .st
.end:
    cmp  byte [rel hz_cut], 0
    jne  .cut
    mov  ecx, [rel hz_nb]                ; one-statement bodies left: closed
    test ecx, ecx
    jz   .e1
    dec  ecx
    shl  ecx, 4
    mov  rdi, hz_blk
    add  rdi, rcx
    test dword [rdi], HZ_B2
    jnz  .auto
.e1:cmp  dword [rel hz_nb], 0
    jne  hz_bad
    mov  al, HZ_HALT
    xor  edx, edx
    mov  ecx, HZ_GATE
    xor  ebx, ebx
    call hz_emit
    call hz_seal                         ; every word's CRC8
    mov  eax, 1
    jmp  hz_out
.cut:
    lea  rsi, [rel hz_m_cut]
    call sub_puts
    xor  eax, eax
    jmp  hz_out

; hz_simple: an assignment statement, its terminator left: x = e, x += e,
; x -= e, x *= e, x++, x--, x <<= n, x >>= n
hz_simple:
    push r12
    push r13
    push r14
    call hz_tok
    cmp  byte [rbx], HT_ID
    jne  hz_bad
    call hz_sym
    mov  r12d, eax
    call hz_next
    call hz_tok
    cmp  byte [rbx], HT_P
    jne  hz_bad
    mov  r13d, [rbx + 4]
    call hz_next
    cmp  r13d, '='
    je   .as
    cmp  r13d, '++'
    je   .inc
    cmp  r13d, '--'
    je   .dec
    cmp  r13d, '<<='
    je   .shl
    cmp  r13d, '>>='
    je   .shr
    cmp  r13d, '+='
    je   .opa
    cmp  r13d, '-='
    je   .opa
    cmp  r13d, '*='
    je   .opa
    jmp  hz_bad
.as:mov  edx, r12d
    call hz_assign
    jmp  .x
.inc:
    mov  edx, 1
    jmp  .addi
.dec:
    mov  edx, -1
.addi:
    mov  al, HZ_ADDI
    mov  ecx, r12d
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    jmp  .x
.shl:
    mov  r14d, HZ_SCALE
    jmp  .sh
.shr:
    mov  r14d, HZ_SHR
.sh:call hz_tok
    cmp  byte [rbx], HT_NUM
    jne  hz_bad
    mov  edx, [rbx + 8]
    call hz_next
    mov  eax, r14d
    mov  ecx, r12d
    mov  bx, (HZ_ORACLE << 8) | HZ_Z1
    call hz_emit
    jmp  .x
.opa:
    call hz_eshift                       ; a small number: ADDI (+= and -=)
    test eax, eax
    jnz  .slot
    cmp  r13d, '*='
    je   .wide
    cmp  r13d, '-='
    jne  .p
    neg  rdx
.p: cmp  rdx, -32768
    jl   .wide0
    cmp  rdx, 32767
    jg   .wide0
    jmp  .addi
.wide0:
    cmp  r13d, '-='                      ; (back to the number as written)
    jne  .wide
    neg  rdx
.wide:
    xor  eax, eax
    call hz_fresh
    mov  edx, eax
.slot:
    mov  ecx, r12d
    mov  al, HZ_ADD
    cmp  r13d, '+='
    je   .op2
    mov  al, HZ_SUB
    cmp  r13d, '-='
    je   .op2
    mov  al, HZ_MUL
.op2:
    mov  bx, HZ_ORACLE << 8
    call hz_emit
.x: pop  r14
    pop  r13
    pop  r12
    ret

; a token the pass doesn't take: say which, and on which line
hz_bad:
    mov  rsp, [rel hz_esp]
    lea  rsi, [rel hz_m_bad]
    call sub_puts
    call hz_tok
    cmp  byte [rbx], HT_END
    je   .e
    mov  rdx, [rbx + 8]                  ; where it is in the text
    cmp  byte [rbx], HT_P
    je   .w
    mov  edx, [rbx + 4]
    add  rdx, [rel hz_txt0]
.w: mov  rsi, [rel hz_txt0]              ; its line
    mov  eax, 1
.ln:cmp  rsi, rdx
    jae  .lnx
    cmp  byte [rsi], 10
    jne  .ln1
    inc  eax
.ln1:
    inc  rsi
    jmp  .ln
.lnx:
    push rdx
    push rax
    lea  rsi, [rel hz_m_line]
    call sub_puts
    pop  rax
    call sub_putdec
    lea  rsi, [rel hz_m_line2]
    call sub_puts
    pop  rsi
    mov  ecx, 40
.l: lodsb
    test al, al
    jz   .q
    cmp  al, 10
    je   .q
    cmp  al, 13
    je   .q
    call sub_putc
    dec  ecx
    jnz  .l
    jmp  .q
.e: lea  rsi, [rel hz_m_eof]
    call sub_puts
.q: mov  al, 10
    call sub_putc
    xor  eax, eax
hz_out:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; ── tokens ──────────────────────────────────────────────────────────────────
hz_tok:                                  ; rbx = the token now
    mov  rbx, [rel hz_tokp]
    push rax
    mov  eax, [rel hz_tp]
    shl  eax, 4
    add  rbx, rax
    pop  rax
    ret
hz_next:
    inc  dword [rel hz_tp]
    ret
hz_want:                                 ; eax = the punctuation that must come
    push rbx
    call hz_tok
    cmp  byte [rbx], HT_P
    jne  hz_bad
    cmp  [rbx + 4], eax
    jne  hz_bad
    call hz_next
    pop  rbx
    ret
; hz_isid: rbx = token, rsi = a word (0-terminated) → ZF = 1 if the token is it
hz_isid:
    push rcx
    push rdi
    push rsi
    cmp  byte [rbx], HT_ID
    jne  .no
    mov  rdi, [rbx + 8]
    movzx ecx, byte [rbx + 1]
.l: lodsb
    test ecx, ecx
    jz   .e
    cmp  al, [rdi]
    jne  .no
    inc  rdi
    dec  ecx
    jmp  .l
.e: test al, al                          ; both ended
    jmp  .x
.no:or   ecx, 1                          ; ZF = 0
    test esp, esp
.x: pop  rsi
    pop  rdi
    pop  rcx
    ret

; hz_tokenize: rsi = text → tokens at hz_tok_buf. A token: kind, length,
; [+4] its punctuation (P) or where it starts in the text (others), [+8] the
; value (NUM) or where it starts (ID, STR, P)
hz_tokenize:
    mov  rdi, hz_tok_buf
    mov  [rel hz_tokp], rdi
    mov  byte [rel hz_cut], 0
    xor  r8d, r8d                        ; count
.l: lodsb
    test al, al
    jz   .end
    cmp  al, ' '
    jbe  .l
    cmp  al, '/'
    jne  .nc
    cmp  byte [rsi], '/'                 ; // to the line's end
    jne  .c2
.c1:lodsb
    test al, al
    jz   .end
    cmp  al, 10
    jne  .c1
    jmp  .l
.c2:cmp  byte [rsi], '*'                 ; /* */
    jne  .nc
    inc  rsi
.c3:lodsb
    test al, al
    jz   .end
    cmp  al, '*'
    jne  .c3
    cmp  byte [rsi], '/'
    jne  .c3
    inc  rsi
    jmp  .l
.nc:cmp  r8d, HZ_NTOK - 1
    jb   .room
    mov  byte [rel hz_cut], 1            ; longer than the pass holds
    jmp  .end
.room:
    mov  qword [rdi], 0
    mov  qword [rdi + 8], 0
    lea  rdx, [rsi - 1]                  ; where it starts
    sub  rdx, [rel hz_txt0]
    mov  [rdi + 4], edx
    cmp  al, '"'
    je   .str
    cmp  al, 39
    je   .chr
    cmp  al, '.'
    je   .dot
    cmp  al, '0'
    jb   .np
    cmp  al, '9'
    jbe  .num
.np:cmp  al, '_'
    je   .id
    mov  ah, al
    or   ah, 0x20
    cmp  ah, 'a'
    jb   .p
    cmp  ah, 'z'
    jbe  .id
.p:                                      ; punctuation: 3, 2 or 1 characters
    mov  byte [rdi], HT_P
    lea  rdx, [rsi - 1]
    mov  [rdi + 8], rdx                  ; where it is
    movzx edx, al
    movzx ecx, byte [rsi]
    shl  ecx, 8
    or   ecx, edx                        ; two
    movzx eax, byte [rsi + 1]
    shl  eax, 16
    or   eax, ecx                        ; three
    cmp  eax, '<<='
    je   .p3
    cmp  eax, '>>='
    je   .p3
    lea  rbx, [rel hz_p2]
.p2l:
    cmp  word [rbx], 0
    je   .p1
    cmp  [rbx], cx
    je   .p2
    add  rbx, 2
    jmp  .p2l
.p2:mov  [rdi + 4], ecx
    inc  rsi
    jmp  .nx
.p3:mov  [rdi + 4], eax
    add  rsi, 2
    jmp  .nx
.p1:mov  [rdi + 4], edx                  ; one (any other character: the
    jmp  .nx                             ;   parser says it isn't given yet)
.id:mov  byte [rdi], HT_ID
    lea  rax, [rsi - 1]
    mov  [rdi + 8], rax
    mov  ecx, 1
.il:mov  al, [rsi]
    cmp  al, '_'
    je   .ic
    cmp  al, '0'
    jb   .ie
    cmp  al, '9'
    jbe  .ic
    or   al, 0x20
    cmp  al, 'a'
    jb   .ie
    cmp  al, 'z'
    ja   .ie
.ic:inc  rsi
    inc  ecx
    cmp  ecx, 255
    jb   .il
.ie:mov  [rdi + 1], cl
    jmp  .nx
.num:
    mov  byte [rdi], HT_NUM
    xor  edx, edx
    cmp  al, '0'
    jne  .dn
    mov  cl, [rsi]
    or   cl, 0x20
    cmp  cl, 'x'
    jne  .dn
    inc  rsi
.hl:movzx eax, byte [rsi]                ; 0x...
    sub  al, '0'
    cmp  al, 9
    jbe  .hd
    movzx eax, byte [rsi]
    or   al, 0x20
    sub  al, 'a'
    cmp  al, 5
    ja   .nd
    add  al, 10
.hd:shl  rdx, 4
    add  rdx, rax
    inc  rsi
    jmp  .hl
.dot:movzx ecx, byte [rsi]               ; '.' then a digit: an F64
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .p
    jmp  .fnum
.dn:lea  r10, [rsi - 1]                  ; digits then '.': an F64
.dn1:
    movzx ecx, byte [r10]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .dn2
    inc  r10
    jmp  .dn1
.dn2:
    cmp  byte [r10], '.'
    jne  .dl
.fnum:                                   ; its digits → rdx (19 significant at
    lea  r10, [rsi - 1]                  ;   most), r11d the places (19 at most)
    xor  edx, edx
    xor  ecx, ecx
    xor  r11d, r11d
.fi:movzx eax, byte [r10]
    sub  eax, '0'
    cmp  eax, 9
    ja   .fp
    call .fdig
    inc  r10
    jmp  .fi
.fp:inc  r10                             ; past the '.'
.ff:movzx eax, byte [r10]
    sub  eax, '0'
    cmp  eax, 9
    ja   .fe
    inc  r11d
    call .fdig
    inc  r10
    jmp  .ff
.fe:cmp  ecx, 19
    ja   .fbad
    cmp  r11d, 19
    ja   .fbad
    mov  rsi, r10
    mov  byte [rdi], HT_F
    push r8                              ; (the count)
    call hz_f64
    pop  r8
    mov  [rdi + 8], rax
    jmp  .nx
.fdig:
    test rdx, rdx                        ; leading zeros don't count
    jnz  .fg
    test eax, eax
    jz   .fr
.fg:inc  ecx
    imul rdx, rdx, 10
    add  rdx, rax
.fr:ret
.fbad:                                   ; past 19 digits: not given
    mov  edx, [rdi + 4]
    add  rdx, [rel hz_txt0]
    mov  [rdi + 8], rdx
    mov  byte [rdi], HT_P
    mov  dword [rdi + 4], '.'
    add  rdi, 16
    jmp  .end
.dl:sub  al, '0'                         ; decimal
    movzx eax, al
    imul rdx, rdx, 10
    add  rdx, rax
    movzx eax, byte [rsi]
    cmp  al, '0'
    jb   .nd
    cmp  al, '9'
    ja   .nd
    inc  rsi
    jmp  .dl
.nd:mov  [rdi + 8], rdx
    jmp  .nx
.str:
    mov  byte [rdi], HT_STR
    mov  [rdi + 8], rsi                  ; the raw text, escapes kept
    xor  ecx, ecx
.sl:lodsb
    test al, al
    jz   .sbad
    cmp  al, '"'
    je   .se
    inc  ecx
    cmp  al, '\'
    jne  .sl
    lodsb
    inc  ecx
    test al, al
    jz   .sbad
    jmp  .sl
.se:cmp  ecx, 255
    ja   .sbad
    mov  [rdi + 1], cl
.nx:add  rdi, 16
    inc  r8d
    jmp  .l
.chr:                                    ; 'x': its bytes, the first lowest
    mov  byte [rdi], HT_CH
    xor  ecx, ecx
.cl:lodsb
    test al, al
    jz   .cbad
    cmp  al, 39
    je   .ce
    cmp  al, '\'
    jne  .cp
    lodsb
    test al, al
    jz   .cbad
    cmp  al, 'n'
    jne  .ct
    mov  al, 10
.ct:cmp  al, 't'
    jne  .cp
    mov  al, 9
.cp:cmp  ecx, 8                          ; more than 8: not given
    jae  .cbad
    mov  [rdi + 8 + rcx], al
    inc  ecx
    jmp  .cl
.ce:test ecx, ecx
    jnz  .nx
.cbad:
    mov  edx, [rdi + 4]
    add  rdx, [rel hz_txt0]
    mov  [rdi + 8], rdx
    mov  byte [rdi], HT_P
    mov  dword [rdi + 4], 39
    add  rdi, 16
    jmp  .end
.sbad:                                   ; a string without its end (or over
    mov  edx, [rdi + 4]                  ;   255 bytes): shown as not given
    add  rdx, [rel hz_txt0]
    mov  [rdi + 8], rdx
    mov  byte [rdi], HT_P
    mov  dword [rdi + 4], '"'
    add  rdi, 16
.end:
    mov  byte [rdi], HT_END
    mov  [rdi + 8], rsi
    ret

; ── symbols ─────────────────────────────────────────────────────────────────
; hz_sym: rbx = an ID token → eax = its slot (a new one at first use)
hz_sym:
    push rcx
    push rdx
    push rsi
    push rdi
    xor  edx, edx
.l: cmp  edx, [rel hz_ns]
    jae  .new
    mov  rsi, hz_syms
    mov  eax, edx
    shl  eax, 4
    add  rsi, rax
    movzx ecx, byte [rsi + 8]
    cmp  cl, [rbx + 1]
    jne  .n
    test ecx, ecx
    jz   .n                              ; (a temporary)
    mov  rdi, [rsi]
    mov  rsi, [rbx + 8]
    repe cmpsb
    je   .y
.n: inc  edx
    jmp  .l
.new:
    call hz_slot
    mov  rsi, hz_syms
    shl  eax, 4
    add  rsi, rax
    shr  eax, 4
    mov  rcx, [rbx + 8]
    mov  [rsi], rcx
    mov  cl, [rbx + 1]
    mov  [rsi + 8], cl
    jmp  .x
.y: mov  eax, edx
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    ret
hz_slot:                                 ; eax = a new slot (no name: a temporary)
    mov  eax, [rel hz_ns]
    cmp  eax, HZ_GATE
    jae  hz_bad
    push rsi
    mov  rsi, hz_syms
    shl  eax, 4
    mov  qword [rsi + rax], 0
    mov  qword [rsi + rax + 8], 0
    pop  rsi
    mov  eax, [rel hz_ns]
    inc  dword [rel hz_ns]
    ret

; ── blocks ──────────────────────────────────────────────────────────────────
hz_push:                                 ; eax kind, edx, ecx, r8d
    push rsi
    mov  esi, [rel hz_nb]
    cmp  esi, 64
    jae  hz_bad
    shl  esi, 4
    add  rsi, hz_blk
    mov  [rsi], eax
    mov  [rsi + 4], edx
    mov  [rsi + 8], ecx
    mov  [rsi + 12], r8d
    inc  dword [rel hz_nb]
    pop  rsi
    ret
hz_pop:
    mov  esi, [rel hz_nb]
    test esi, esi
    jz   hz_bad
    dec  esi
    mov  [rel hz_nb], esi
    shl  esi, 4
    add  rsi, hz_blk
    mov  eax, [rsi]
    mov  edx, [rsi + 4]
    mov  ecx, [rsi + 8]
    mov  r8d, [rsi + 12]
    ret

; ── words ───────────────────────────────────────────────────────────────────
; hz_emit: al = op, edx = param, ecx = slot, bl = z, bh = flags → eax = its word
hz_emit:
    push rdi
    mov  edi, [rel hz_nw]
    cmp  edi, HZ_NWORD - 2
    jae  hz_bad
    shl  edi, 3
    add  rdi, hz_code
    mov  [rdi], al
    mov  [rdi + 2], dx
    cmp  al, HZ_MOV                      ; cell-to-cell: the source in byte 1
    jb   .i
    cmp  al, HZ_SUB
    jbe  .c
    cmp  al, HZ_MUL
    je   .c
    cmp  al, HZ_CMP
    jne  .i
.c: mov  [rdi + 1], dl
    mov  word [rdi + 2], 0
    mov  eax, [rel hz_nw]
    jmp  .r
.i: cmp  al, HZ_PRINTF                   ; PRINT 0x17: the aux number in byte 1
    jne  .s
    shr  edx, 16
    mov  [rdi + 1], dl
    mov  eax, [rel hz_nw]
    jmp  .r
.s: mov  eax, [rel hz_nw]
    mov  [rdi + 1], al                   ; step i
.r:
    mov  [rdi + 4], cl
    mov  [rdi + 5], bl
    mov  [rdi + 6], bh
    mov  byte [rdi + 7], 0
    inc  dword [rel hz_nw]
    pop  rdi
    ret
hz_setp:                                 ; eax = word, edx = param
    push rdi
    mov  edi, eax
    shl  edi, 3
    add  rdi, hz_code
    mov  [rdi + 2], dx
    pop  rdi
    ret
hz_patch_here:                           ; edx = a jump word: to the next word now
    mov  eax, edx
    neg  edx
    add  edx, [rel hz_nw]
    dec  edx
    jmp  hz_setp
; hz_seal: every word's CRC8 (text words skipped)
hz_seal:
    mov  rsi, hz_code
    mov  ecx, [rel hz_nw]
.l: test ecx, ecx
    jz   .x
    xor  eax, eax
    mov  edx, 7
    mov  rdi, rsi
.c: xor  al, [rdi]
    inc  rdi
    dec  edx
    jnz  .c
    rol  al, 1
    mov  [rsi + 7], al
    dec  ecx
    cmp  byte [rsi], HZ_TEXT
    jne  .n
    movzx eax, word [rsi + 2]
    add  eax, 7
    shr  eax, 3
    sub  ecx, eax
    lea  rsi, [rsi + rax*8]
.n: add  rsi, 8
    jmp  .l
.x: ret
; hz_fmt: rbx = a string token: its text, and at each %d the next value
; (", e" after the string) shown. The string token and its values are used.
hz_fmt:
    push r12
    push r13
    push r14
    push r15
    mov  r12, [rbx + 8]                  ; the raw text
    movzx r13d, byte [rbx + 1]
    mov  eax, [rel hz_tp]
    mov  [rel hz_fstp], eax              ; (a fault in it is shown at it)
    call hz_next
    xor  r14d, r14d                      ; bytes waiting in hz_fbuf
.l: test r13d, r13d
    jz   .end
    movzx eax, byte [r12]
    inc  r12
    dec  r13d
    cmp  al, '%'
    je   .pct
    cmp  al, '\'
    jne  .put
    test r13d, r13d
    jz   .put
    movzx eax, byte [r12]
    inc  r12
    dec  r13d
    cmp  al, 'n'
    jne  .t
    mov  al, 10
    jmp  .put
.t: cmp  al, 't'
    jne  .put
    mov  al, 9
.put:
    mov  rdi, hz_fbuf
    mov  [rdi + r14], al
    inc  r14d
    jmp  .l
.pct:
    test r13d, r13d
    jz   .put
    cmp  byte [r12], '%'                 ; %% is a %
    jne  .pd
    inc  r12
    dec  r13d
    jmp  .put
.pd:                                     ; %[-][0][w|*][.p|.*][, t l][h?|h*|h[-]n]<code>
    xor  eax, eax
    mov  [rel hz_pfl], eax
    mov  [rel hz_paux], eax
    mov  [rel hz_pplc], eax
    call .pk
    cmp  al, '-'
    jne  .p0
    or   byte [rel hz_pfl], PRTF_LEFT
    call .adv
.p0:call .pk
    cmp  al, '0'
    jne  .pw
    or   byte [rel hz_pfl], PRTF_ZERO
    call .adv
.pw:mov  edx, 255
    call .num
    mov  [rel hz_pwid], eax
    call .pk
    cmp  al, '*'
    jne  .pdt
    call .adv
    xor  r8d, r8d
    mov  r9d, 255
    call .star
    mov  [rel hz_pwid], eax
.pdt:
    call .pk
    cmp  al, '.'
    jne  .pfg
    call .adv
    or   byte [rel hz_pfl], PRTF_DEC
    mov  edx, 255
    call .num
    mov  [rel hz_pplc], eax
    call .pk
    cmp  al, '*'
    jne  .pfg
    call .adv
    xor  r8d, r8d
    mov  r9d, 255
    call .star
    mov  [rel hz_pplc], eax
.pfg:
    call .pk
    mov  ah, PRTF_COMMA
    cmp  al, ','
    je   .pfa
    mov  ah, PRTF_TRUNC
    cmp  al, 't'
    je   .pfa
    xor  ah, ah
    cmp  al, 'l'
    je   .pfa
    cmp  al, 'h'
    jne  .pcd
    call .adv
    or   byte [rel hz_pfl], PRTF_AUX
    call .pk
    cmp  al, '?'
    jne  .ph1
    call .adv
    mov  dword [rel hz_paux], -128
    jmp  .pfg
.ph1:
    cmp  al, '*'
    jne  .ph2
    call .adv
    mov  r8d, -127
    mov  r9d, 127
    call .star
    mov  [rel hz_paux], eax
    jmp  .pfg
.ph2:
    xor  r15d, r15d
    cmp  al, '-'
    jne  .ph3
    inc  r15d
    call .adv
.ph3:
    mov  edx, 127
    call .num
    test r15d, r15d
    jz   .ph4
    neg  eax
.ph4:
    mov  [rel hz_paux], eax
    jmp  .pfg
.pfa:
    or   [rel hz_pfl], ah
    call .adv
    jmp  .pfg
.pcd:                                    ; the code: d u x X b B c C
    lea  rsi, [rel hz_pcodes]
.pc1:
    cmp  byte [rsi], 0
    je   .no
    cmp  [rsi], al
    je   .pc2
    add  rsi, 3
    jmp  .pc1
.pc2:
    call .adv
    movzx ebx, byte [rsi + 1]            ; bl = the format
    mov  al, [rsi + 2]
    or   [rel hz_pfl], al
    mov  bh, [rel hz_pfl]                ; bh = the flags
    cmp  bl, PF_C                        ; units past Y or y: not given
    je   .pc3
    test bh, PRTF_AUX
    jz   .pc3
    mov  eax, [rel hz_paux]
    cmp  eax, -128
    je   .pc3
    add  eax, 24
    cmp  eax, 48
    ja   .no
.pc3:
    push rbx
    call .flush
    mov  eax, ','
    call hz_want
    call hz_tok                          ; an F64 literal alone: its bits
    cmp  byte [rbx], HT_F
    jne  .pco
    cmp  byte [rbx + 16], HT_P
    jne  .pco
    mov  eax, [rbx + 20]
    cmp  eax, ','
    je   .pcf
    cmp  eax, ';'
    je   .pcf
    cmp  eax, ')'
    jne  .pco
.pcf:
    mov  rdx, [rbx + 8]
    call hz_next
    xor  eax, eax
    call hz_fresh
    jmp  .pcz
.pco:
    call hz_operand
.pcz:
    mov  ecx, eax
    movzx edx, byte [rel hz_paux]
    shl  edx, 8
    or   dl, [rel hz_pplc]
    shl  edx, 8
    or   dl, [rel hz_pwid]
    pop  rbx
    mov  al, HZ_PRINTF
    test edx, edx                        ; plain %d: gate9f's PRINT (0x14)
    jnz  .pc4
    test bx, bx
    jnz  .pc4
    mov  al, HZ_PRINT
.pc4:
    call hz_emit
    jmp  .l
.pk:                                     ; al = the next character (0 at the end)
    xor  eax, eax
    test r13d, r13d
    jz   .pkx
    mov  al, [r12]
.pkx:
    ret
.adv:
    inc  r12
    dec  r13d
    ret
.num:                                    ; digits → eax; past edx: not given
    xor  ecx, ecx
.nm:call .pk
    sub  al, '0'
    cmp  al, 9
    ja   .nmx
    imul ecx, ecx, 10
    add  ecx, eax
    call .adv
    cmp  ecx, edx
    ja   .no0
    jmp  .nm
.nmx:
    mov  eax, ecx
    ret
.no0:
    pop  rax
.no:                                     ; not given: shown at the string
    mov  eax, [rel hz_fstp]
    mov  [rel hz_tp], eax
    jmp  hz_bad
.star:                                   ; '*': the next argument, a constant
    push r8                              ;   in r8d..r9d → eax
    push r9
    mov  eax, ','
    call hz_want
    call hz_tok
    pop  r9
    pop  r8
    cmp  byte [rbx], HT_NUM
    je   .st1
    cmp  byte [rbx], HT_CH
    jne  .no0
.st1:
    mov  rax, [rbx + 8]
    movsxd r8, r8d
    movsxd r9, r9d
    cmp  rax, r8
    jl   .no0
    cmp  rax, r9
    jg   .no0
    call hz_next
    ret
.end:
    call .flush
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    ret
.flush:                                  ; the text so far: a TEXT word
    test r14d, r14d
    jz   .fx
    mov  al, HZ_TEXT
    mov  edx, r14d
    mov  ecx, HZ_GATE
    xor  ebx, ebx
    call hz_emit
    mov  edi, [rel hz_nw]                ; its bytes follow it, whole words
    shl  edi, 3
    add  rdi, hz_code
    mov  rsi, hz_fbuf
    mov  ecx, r14d
    rep  movsb
    mov  eax, r14d
.z: test eax, 7
    jz   .zz
    mov  byte [rdi], 0
    inc  rdi
    inc  eax
    jmp  .z
.zz:shr  eax, 3
    add  [rel hz_nw], eax
    mov  eax, [rel hz_nw]
    cmp  eax, HZ_NWORD - 2
    jae  hz_bad
    xor  r14d, r14d
.fx:ret

; ── constants, moves, expressions ───────────────────────────────────────────
; hz_const: ecx = slot, rdx = value
hz_const:
    push rbx
    push r8
    push r9
    test rdx, rdx
    jnz  .nz
    mov  al, HZ_NULL
    mov  bx, (HZ_ORACLE << 8) | HZ_ZM1
    call hz_emit
    jmp  .x
.nz:cmp  rdx, -32768
    jl   .big
    cmp  rdx, 32767
    jg   .big
    mov  al, HZ_LDI
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    jmp  .x
.big:                                    ; NULL, then 16 bits at a time from the top
    mov  r8, rdx
    mov  r9, rdx
    test r8, r8
    jns  .p
    neg  r8
.p: push rdx
    xor  edx, edx
    mov  al, HZ_NULL
    mov  bx, (HZ_ORACLE << 8) | HZ_ZM1
    call hz_emit
    pop  rdx
    mov  ebx, 48                         ; the first part that isn't 0
.f: mov  rax, r8
    push rcx
    mov  ecx, ebx
    shr  rax, cl
    pop  rcx
    test ax, ax
    jnz  .g
    sub  ebx, 16
    jmp  .f
.g: mov  rax, r8
    push rcx
    mov  ecx, ebx
    shr  rax, cl
    pop  rcx
    movzx edx, ax
    push rbx
    mov  al, HZ_LDH
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    pop  rbx
    sub  ebx, 16
    jns  .g
    test r9, r9
    jns  .x
    xor  edx, edx
    mov  al, HZ_NEG
    mov  bx, (HZ_ORACLE << 8) | HZ_ZM2
    call hz_emit
.x: pop  r9
    pop  r8
    pop  rbx
    ret
; hz_mov: ecx = dst, edx = src
hz_mov:
    push rbx
    mov  al, HZ_MOV
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    pop  rbx
    ret
; hz_fresh: eax = kind (0 const, 1 slot), rdx = value/slot → eax = a new slot
hz_fresh:
    push rcx
    push rdx
    push rax
    call hz_slot
    mov  ecx, eax
    pop  rax
    pop  rdx
    push rcx
    test eax, eax
    jnz  .s
    call hz_const
    jmp  .x
.s: call hz_mov
.x: pop  rax
    pop  rcx
    ret
; hz_assign: edx = dst; the expression from the tokens
hz_assign:
    push r12
    mov  r12d, edx
    call hz_eshift
    test eax, eax
    jnz  .s
    mov  ecx, r12d
    call hz_const
    jmp  .x
.s: cmp  edx, r12d
    je   .x
    mov  ecx, r12d
    call hz_mov
.x: pop  r12
    ret
; hz_f64: rdx * 10^-r11d (rdx below 10^19, r11d up to 19) → rax the F64
; nearest it, ties to even (as HolyC's compiler rounds a literal): scaled
; into [2^52, 2^53) by doubling, then one division. The twin's f64_bits.
hz_f64:
    test rdx, rdx
    jnz  .a
    xor  eax, eax
    ret
.a: push rbx
    push rdx
    mov  eax, 1
    mov  ecx, r11d
    call hz_p10m
    mov  rbx, rax                        ; b = 10^places
    pop  r8
    xor  r9d, r9d                        ; a = r9:r8
    xor  r10d, r10d                      ; the doublings
.lo:mov  rcx, rbx                        ; a < b * 2^52: a doubled
    shr  rcx, 12
    mov  rdx, rbx
    shl  rdx, 52
    cmp  r9, rcx
    jb   .sh
    ja   .hi
    cmp  r8, rdx
    jae  .hi
.sh:shl  r8, 1
    rcl  r9, 1
    inc  r10d
    jmp  .lo
.hi:mov  rcx, rbx                        ; a >= b * 2^53: b doubled
    shr  rcx, 11
    mov  rdx, rbx
    shl  rdx, 53
    cmp  r9, rcx
    jb   .dv
    ja   .bb
    cmp  r8, rdx
    jb   .dv
.bb:shl  rbx, 1
    dec  r10d
    jmp  .hi
.dv:mov  rdx, r9
    mov  rax, r8
    div  rbx
    mov  rcx, rbx                        ; ties to even
    sub  rcx, rdx
    cmp  rdx, rcx
    ja   .up
    jb   .pk
    test al, 1
    jz   .pk
.up:inc  rax
    bt   rax, 53
    jnc  .pk
    shr  rax, 1
    dec  r10d
.pk:btr  rax, 52
    mov  ecx, 1075
    sub  ecx, r10d
    shl  rcx, 52
    or   rax, rcx
    pop  rbx
    ret

; hz_operand: the expression from the tokens → eax = a slot holding it
hz_operand:
    call hz_eshift
    test eax, eax
    jnz  .s
    jmp  hz_fresh
.s: mov  eax, edx
    ret

; expressions: eax = 0 const (rdx value) / 1 slot (edx)
hz_eatom:
    call hz_tok
    cmp  byte [rbx], HT_NUM
    je   .num
    cmp  byte [rbx], HT_CH
    je   .num
    cmp  byte [rbx], HT_ID
    je   .id
    cmp  byte [rbx], HT_P
    jne  hz_bad
    cmp  dword [rbx + 4], '('
    je   .par
    cmp  dword [rbx + 4], '-'
    jne  hz_bad
    call hz_next
    call hz_eatom
    test eax, eax
    jnz  .ns
    neg  rdx
    ret
.ns:call hz_fresh
    mov  ecx, eax
    push rax
    xor  edx, edx
    push rbx
    mov  al, HZ_NEG
    mov  bx, (HZ_ORACLE << 8) | HZ_ZM2
    call hz_emit
    pop  rbx
    pop  rdx
    mov  eax, 1
    ret
.par:
    call hz_next
    call hz_eshift
    push rax
    push rdx
    mov  eax, ')'
    call hz_want
    pop  rdx
    pop  rax
    ret
.num:
    mov  rdx, [rbx + 8]
    call hz_next
    xor  eax, eax
    ret
.id:call hz_sym
    mov  edx, eax
    call hz_next
    mov  eax, 1
    ret

hz_emul:
    call hz_eatom
.l: call hz_tok
    cmp  byte [rbx], HT_P
    jne  .x
    cmp  dword [rbx + 4], '*'
    jne  .x
    call hz_next
    push rax
    push rdx
    call hz_eatom                        ; w
    mov  r8d, eax
    mov  r9, rdx
    pop  rdx
    pop  rax
    test eax, eax
    jnz  .v
    test r8d, r8d
    jnz  .v
    imul rdx, r9                         ; both numbers: folded
    jmp  .l
.v: call hz_fresh                        ; r = v
    push rax
    mov  eax, r8d
    mov  rdx, r9
    test eax, eax
    jnz  .ws
    call hz_fresh
    mov  edx, eax
.ws:pop  rcx                             ; r
    push rcx
    mov  al, HZ_MUL
    push rbx
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    pop  rbx
    pop  rdx
    mov  eax, 1
    jmp  .l
.x: ret

hz_eadd:
    call hz_emul
.l: call hz_tok
    cmp  byte [rbx], HT_P
    jne  .x
    mov  r10d, [rbx + 4]
    cmp  r10d, '+'
    je   .go
    cmp  r10d, '-'
    jne  .x
.go:call hz_next
    push r10
    push rax
    push rdx
    call hz_emul                         ; w
    mov  r8d, eax
    mov  r9, rdx
    pop  rdx
    pop  rax
    pop  r10
    test eax, eax
    jnz  .v
    test r8d, r8d
    jnz  .v
    cmp  r10d, '+'                       ; both numbers: folded
    jne  .fs
    add  rdx, r9
    jmp  .l
.fs:sub  rdx, r9
    jmp  .l
.v: push r10
    call hz_fresh                        ; r = v
    pop  r10
    mov  ecx, eax
    test r8d, r8d                        ; a small number: ADDI
    jnz  .slot
    cmp  r9, -32768
    jl   .wide
    cmp  r9, 32767
    jg   .wide
    mov  rdx, r9
    cmp  r10d, '+'
    je   .ai
    neg  rdx
.ai:push rcx
    mov  al, HZ_ADDI
    push rbx
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    pop  rbx
    pop  rdx
    mov  eax, 1
    jmp  .l
.wide:
    push rcx
    push r10
    xor  eax, eax
    mov  rdx, r9
    call hz_fresh
    pop  r10
    pop  rcx
    mov  r9d, eax
.slot:
    mov  edx, r9d
    push rcx
    mov  al, HZ_ADD
    cmp  r10d, '+'
    je   .e
    mov  al, HZ_SUB
.e: push rbx
    mov  bx, HZ_ORACLE << 8
    call hz_emit
    pop  rbx
    pop  rdx
    mov  eax, 1
    jmp  .l
.x: ret

hz_eshift:
    call hz_eadd
.l: call hz_tok
    cmp  byte [rbx], HT_P
    jne  .x
    mov  r10d, [rbx + 4]
    cmp  r10d, '<<'
    je   .go
    cmp  r10d, '>>'
    jne  .x
.go:call hz_next
    push r10
    push rax
    push rdx
    call hz_eadd
    mov  r8d, eax
    mov  r9, rdx
    pop  rdx
    pop  rax
    pop  r10
    test r8d, r8d
    jnz  hz_bad                          ; (a shift by a variable: not given yet)
    test eax, eax
    jnz  .v
    mov  ecx, r9d
    cmp  r10d, '<<'
    jne  .fr
    shl  rdx, cl
    jmp  .l
.fr:sar  rdx, cl
    jmp  .l
.v: push r10
    call hz_fresh
    pop  r10
    mov  ecx, eax
    push rcx
    mov  edx, r9d
    mov  al, HZ_SCALE
    cmp  r10d, '<<'
    je   .e
    mov  al, HZ_SHR
.e: push rbx
    mov  bx, (HZ_ORACLE << 8) | HZ_Z1
    call hz_emit
    pop  rbx
    pop  rdx
    mov  eax, 1
    jmp  .l
.x: ret

; hz_cond: ( a rel b ) → CMP or CMPI; hz_rel: the same without ( )
hz_cond:
    mov  eax, '('
    call hz_want
    call hz_rel
    mov  eax, ')'
    jmp  hz_want
hz_rel:
    push r12
    push r13
    call hz_operand
    mov  r12d, eax
    call hz_tok
    cmp  byte [rbx], HT_P
    jne  hz_bad
    mov  eax, [rbx + 4]
    lea  rsi, [rel hz_rels]
    xor  ecx, ecx
.r: cmp  [rsi + rcx*4], eax
    je   .rf
    inc  ecx
    cmp  ecx, 6
    jb   .r
    jmp  hz_bad
.rf:shl  ecx, 4
    mov  r13d, ecx                       ; the relation, in the flags' bits 4..6
    call hz_next
    call hz_eshift
    test eax, eax
    jnz  .slot
    cmp  rdx, -32768
    jl   .wide
    cmp  rdx, 32767
    jg   .wide
    mov  al, HZ_CMPI
    jmp  .e
.wide:
    call hz_fresh
    mov  edx, eax
.slot:
    mov  al, HZ_CMP
.e: mov  ecx, r12d
    mov  bl, HZ_ZI
    push rax
    mov  eax, r13d
    mov  bh, al
    pop  rax
    call hz_emit
    pop  r13
    pop  r12
    ret

; ── the gate dispatcher (Josef's lz_gate_step, 768-bit edition) ─────────────
; hz_run: rsi = gate words, ecx = how many → shows how it ended. Every word
; is fetched from inside them: a jump that leaves them, a text word that runs
; past their end, or a last word that is not HALT stops the run. The steps
; (words, and each FIRE / WATER turn) stop at hz_maxw. hz_keep: the cells
; as they are (a visitor's lattice), else every cell (0, 0).
hz_run:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    shl  ecx, 3
    lea  rax, [rsi + rcx]
    mov  [rel hz_end], rax
    cmp  byte [rel hz_keep], 0
    jne  .kp
    push rsi
    mov  rdi, hz_cells                   ; every cell (0, 0)
    mov  ecx, 256 * HZ_CELL / 8
    xor  eax, eax
    rep  stosq
    mov  dword [rel hz_cown], -1         ; no visitor's cells now
    pop  rsi
.kp:cmp  byte [rel hz_lres], 0           ; both: the gate goes on where it was
    jne  .kr
    mov  [rel hz_base], rsi
    mov  [rel hz_pc], rsi
    mov  byte [rel hz_flag], 0
    mov  qword [rel hz_work], 0
.kr:xor  r15d, r15d                      ; steps
.f: mov  rsi, [rel hz_pc]
    cmp  rsi, [rel hz_base]
    jb   .out
    lea  rax, [rsi + 8]
    cmp  rax, [rel hz_end]
    ja   .out
    inc  r15
    inc  qword [rel hz_work]
    mov  eax, [rel hz_maxw]
    cmp  [rel hz_work], rax
    jae  .long
    test r15d, 0xFFF                     ; a turn of the lattice now and then
    jnz  .nt
    OVTICK
.nt:mov  rsi, [rel hz_pc]
    mov  rax, [rsi]
    add  rsi, 8
    mov  [rel hz_pc], rsi
    cmp  byte [rel hz_letb], 0            ; the ISO let be: its words as they are
    jne  .lt
    mov  rdx, rax                        ; CRC8: bytes 0..6 folded, rotated
    xor  ecx, ecx
    mov  r10d, 7
.cr:xor  cl, dl
    shr  rdx, 8
    dec  r10d
    jnz  .cr
    rol  cl, 1
    cmp  cl, dl
    jne  .ecrc
.lt:movzx ebx, al                        ; op
    mov  rdx, rax
    shr  rdx, 16
    movsx rcx, dx                        ; param (signed)
    mov  rdx, rax
    shr  rdx, 32
    movzx r11d, dl                       ; slot
    imul r11, r11, HZ_CELL
    mov  r12, hz_cells
    add  r12, r11                        ; the cell
    mov  rdx, rax
    shr  rdx, 48
    movzx r13d, dl                       ; flags
    mov  [rel hz_w], rax
    cmp  byte [rel hz_letb], 0            ; let be: HALT too is only a byte
    je   .k
    and  r13d, ~HZ_ORACLE
    cmp  ebx, HZ_IOREAD
    je   .f
    cmp  ebx, HZ_EXPORT
    je   .f
    cmp  ebx, HZ_PRINTF                  ; PRINTF, and any byte past the ops
    jae  .f
.k: cmp  ebx, HZ_HALT
    je   .halt
    cmp  ebx, HZ_PRINTF + 1
    jae  .ebad
    cmp  ebx, HZ_WATER                   ; FIRE / WATER: each turn a step
    ja   .w
    test ecx, ecx
    jle  .w
    add  [rel hz_work], rcx
.w:
    test r13d, HZ_ORACLE                 ; the norm before (FIRE / WATER)
    jz   .d
    call hz_norm
    mov  [rel hz_n0], rax
.d: lea  rdx, [rel hz_ops]
    movsxd rax, dword [rdx + rbx*4]
    add  rax, rdx
    call rax                             ; eax = 0 go on, else the reason
    test eax, eax
    jz   .ok
    cmp  byte [rel hz_letb], 0
    je   .stop
    jmp  .f
.ok:
    cmp  ebx, HZ_FIRE
    je   .or
    cmp  ebx, HZ_WATER
    jne  .f
.or:test r13d, HZ_ORACLE                 ; ORACLE: N flips per step
    jz   .f
    call hz_norm
    mov  rdx, [rel hz_n0]
    test byte [rel hz_w + 2], 1
    jz   .oe
    neg  rdx
.oe:cmp  rax, rdx
    jne  .eor
    jmp  .f
.halt:
    lea  rsi, [rel hz_m_halt]
    jmp  .say
.ecrc:
    lea  rsi, [rel hz_m_crc]
    jmp  .say
.eor:
    lea  rsi, [rel hz_m_oracle]
    jmp  .say
.ebad:
    lea  rsi, [rel hz_m_badop]
    jmp  .say
.long:
    lea  rsi, [rel hz_m_long]
    jmp  .say
.out:
    lea  rsi, [rel hz_m_out]
    jmp  .say
.stop:
    mov  rsi, rax
.say:
%ifdef HDGL_METAL
    cmp  byte [rel hz_letb], 0           ; let be: its end kept for the status
    je   .sy
    mov  [rel hz_lwhy], rsi
    add  [rel hz_lsteps], r15
    jmp  .sx
%endif
.sy:push rsi
    lea  rsi, [rel hz_m_end]
    call sub_puts
    pop  rsi
    call sub_puts
    lea  rsi, [rel hz_m_after]
    call sub_puts
    mov  rax, r15
    call sub_putdec
    lea  rsi, [rel hz_m_steps]
    call sub_puts
.sx:pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; hz_norm: r12 = cell → rax = b*b + a*b - a*a (mod 2^64, from limb 0)
hz_norm:
    mov  r8, [r12]                       ; a
    mov  r9, [r12 + HZ_B]                ; b
    mov  rax, r9
    imul rax, r9
    mov  rdx, r8
    imul rdx, r9
    add  rax, rdx
    mov  rdx, r8
    imul rdx, r8
    sub  rax, rdx
    ret

; the operations: r12 = cell, rcx = param; → eax = 0, or a reason
hz_o_nop:
    xor  eax, eax
    ret
hz_o_fire:
    test ecx, ecx
    jle  hz_o_nop
.s: mov  rax, [r12]
    mov  rdx, [r12 + HZ_B]
    mov  [r12 + HZ_B], rax               ; b = a
    add  rax, rdx                        ; a = a + b
    mov  [r12], rax
%assign i 1
%rep 11
    mov  rax, [r12 + i*8]
    mov  rdx, [r12 + HZ_B + i*8]
    mov  [r12 + HZ_B + i*8], rax
    adc  rax, rdx
    mov  [r12 + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    dec  ecx
    jnz  .s
    xor  eax, eax
    ret
hz_o_water:
    test ecx, ecx
    jle  hz_o_nop
.s: mov  rax, [r12]
    mov  rdx, [r12 + HZ_B]
    mov  [r12], rdx                      ; a = b
    sub  rax, rdx                        ; b = a - b
    mov  [r12 + HZ_B], rax
%assign i 1
%rep 11
    mov  rax, [r12 + i*8]
    mov  rdx, [r12 + HZ_B + i*8]
    mov  [r12 + i*8], rdx
    sbb  rax, rdx
    mov  [r12 + HZ_B + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    dec  ecx
    jnz  .s
    xor  eax, eax
    ret
hz_o_over:
    lea  rax, [rel hz_m_over]
    ret
hz_o_null:
    mov  rdi, r12
    push rcx
    mov  ecx, HZ_CELL / 8
    xor  eax, eax
    rep  stosq
    pop  rcx
    ret
; a 768-bit number at rdi: shifted left by cl (< 64)
hz_shl1:
%assign i 11
%rep 11
    mov  rax, [rdi + i*8]
    mov  rdx, [rdi + (i-1)*8]
    shld rax, rdx, cl
    mov  [rdi + i*8], rax
%assign i i-1
%endrep
    shl  qword [rdi], cl
    ret
hz_shr1:                                 ; arithmetic, right by cl (< 64)
%assign i 0
%rep 11
    mov  rax, [rdi + i*8]
    mov  rdx, [rdi + (i+1)*8]
    shrd rax, rdx, cl
    mov  [rdi + i*8], rax
%assign i i+1
%endrep
    sar  qword [rdi + 88], cl
    ret
hz_o_scale:
    mov  r8, hz_shl1
    jmp  hz_shift
hz_o_shr:
    mov  r8, hz_shr1
hz_shift:
    mov  r9, rcx
    and  r9d, 0x3FF
.l: test r9d, r9d
    jz   .x
    mov  ecx, r9d
    cmp  ecx, 63
    jbe  .k
    mov  ecx, 63
.k: sub  r9d, ecx
    mov  rdi, r12
    call r8
    lea  rdi, [r12 + HZ_B]
    call r8
    jmp  .l
.x: xor  eax, eax
    ret
; b = sign-extended rcx, a = 0
hz_o_ldi:
    push rcx
    call hz_o_null
    pop  rax
    lea  rdi, [r12 + HZ_B]
    jmp  hz_setw
hz_setw:                                 ; the 768-bit number at rdi = rax
    mov  [rdi], rax
    sar  rax, 63
%assign i 1
%rep 11
    mov  [rdi + i*8], rax
%assign i i+1
%endrep
    xor  eax, eax
    ret
hz_o_ldh:                                ; b = b * 65536 + uint16
    movzx r9d, cx
    lea  rdi, [r12 + HZ_B]
    mov  ecx, 16
    call hz_shl1
    add  [rdi], r9
%assign i 1
%rep 11
    adc  qword [rdi + i*8], 0
%assign i i+1
%endrep
    xor  eax, eax
    ret
hz_o_addi:                               ; b += sign-extended param
    mov  rax, rcx
    sar  rax, 63
    add  [r12 + HZ_B], rcx
%assign i 1
%rep 11
    adc  [r12 + HZ_B + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    xor  eax, eax
    ret
hz_src:                                  ; byte 1 → rsi = that slot's cell
    movzx esi, byte [rel hz_w + 1]
    imul rsi, rsi, HZ_CELL
    add  rsi, hz_cells
    ret
hz_o_add:
    call hz_src
    mov  rax, [rsi]
    add  [r12], rax
%assign i 1
%rep 11
    mov  rax, [rsi + i*8]
    adc  [r12 + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    mov  rax, [rsi + HZ_B]
    add  [r12 + HZ_B], rax
%assign i 1
%rep 11
    mov  rax, [rsi + HZ_B + i*8]
    adc  [r12 + HZ_B + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    xor  eax, eax
    ret
hz_o_sub:
    call hz_src
    mov  rax, [rsi]
    sub  [r12], rax
%assign i 1
%rep 11
    mov  rax, [rsi + i*8]
    sbb  [r12 + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    mov  rax, [rsi + HZ_B]
    sub  [r12 + HZ_B], rax
%assign i 1
%rep 11
    mov  rax, [rsi + HZ_B + i*8]
    sbb  [r12 + HZ_B + i*8], rax
%assign i i+1
%endrep
    jo   hz_o_over
    xor  eax, eax
    ret
hz_neg768:                               ; rdi: the 768-bit number negated
%assign i 0
%rep 12
    not  qword [rdi + i*8]
%assign i i+1
%endrep
    add  qword [rdi], 1
%assign i 1
%rep 11
    adc  qword [rdi + i*8], 0
%assign i i+1
%endrep
    ret
hz_o_neg:
    mov  rdi, r12
    call hz_neg768
    lea  rdi, [r12 + HZ_B]
    call hz_neg768
    xor  eax, eax
    ret
hz_o_mov:
    call hz_src
    mov  rdi, r12
    push rcx
    mov  ecx, HZ_CELL / 8
    rep  movsq
    pop  rcx
    xor  eax, eax
    ret
; hz_fit: rdi = a 768-bit number → CF = 0 if it fits in a signed qword (rax = it)
hz_fit:
    mov  rax, [rdi]
    mov  rdx, rax
    sar  rdx, 63
%assign i 1
%rep 11
    cmp  [rdi + i*8], rdx
    jne  .no
%assign i i+1
%endrep
    clc
    ret
.no:stc
    ret
; hz_acc: rdi = 768-bit sum += rdx:rax (signed 128-bit)
hz_acc:
    push r10
    mov  r10, rdx
    sar  r10, 63
    add  [rdi], rax
    adc  [rdi + 8], rdx
%assign i 2
%rep 10
    adc  [rdi + i*8], r10
%assign i i+1
%endrep
    pop  r10
    ret
hz_o_mul:                                ; (a phi + b)(c phi + d) =
    call hz_src                          ;   (ac + ad + bc) phi + (ac + bd)
    mov  rdi, rsi
    call hz_fit
    jc   .wide
    mov  r8, rax                         ; c
    lea  rdi, [rsi + HZ_B]
    call hz_fit
    jc   .wide
    mov  r9, rax                         ; d
    mov  rdi, r12
    call hz_fit
    jc   .wide
    mov  r14, rax                        ; a
    lea  rdi, [r12 + HZ_B]
    call hz_fit
    jc   .wide
    mov  rbp, rax                        ; b
    mov  rdi, r12                        ; the cell cleared, then summed into
    push rcx
    mov  ecx, HZ_CELL / 8
    xor  eax, eax
    rep  stosq
    pop  rcx
    mov  rdi, r12
    mov  rax, r14
    imul r8                              ; ac
    call hz_acc
    mov  rax, r14
    imul r9                              ; ad
    call hz_acc
    mov  rax, rbp
    imul r8                              ; bc
    call hz_acc
    lea  rdi, [r12 + HZ_B]
    mov  rax, r14
    imul r8                              ; ac
    call hz_acc
    mov  rax, rbp
    imul r9                              ; bd
    call hz_acc
    xor  eax, eax
    ret
.wide:
    lea  rax, [rel hz_m_wide]
    ret
; hz_sign: rdi = 768-bit → eax = -1, 0, 1
hz_sign:
    cmp  qword [rdi + 88], 0
    jl   .n
    xor  eax, eax
%assign i 0
%rep 12
    or   rax, [rdi + i*8]
%assign i i+1
%endrep
    test rax, rax
    setnz al
    movzx eax, al
    ret
.n: mov  eax, -1
    ret
; compare: the cell against hz_ta/hz_tb (the other value), relation in flags
hz_o_cmpi:
    mov  rdi, hz_ta                      ; the other: (0, param)
    xor  eax, eax
    call hz_setw
    mov  rdi, hz_tb
    mov  rax, rcx
    call hz_setw
    jmp  hz_cmp
hz_o_cmp:
    call hz_src
    mov  rdi, hz_ta
    push rcx
    mov  ecx, 12
    rep  movsq
    mov  ecx, 12
    rep  movsq                           ; (hz_tb follows hz_ta)
    pop  rcx
hz_cmp:                                  ; A = a - a', B = b - b' (in hz_ta, hz_tb)
    mov  rsi, r12
    mov  rdi, hz_ta
    call .sub
    lea  rsi, [r12 + HZ_B]
    mov  rdi, hz_tb
    call .sub
    mov  rdi, hz_ta
    call hz_sign
    mov  r8d, eax                        ; sign A
    mov  rdi, hz_tb
    call hz_sign
    mov  r9d, eax                        ; sign B
    mov  eax, r9d
    test r8d, r8d
    jz   .s                              ; A = 0: B decides
    mov  eax, r8d
    test r9d, r9d
    jz   .s                              ; B = 0: A decides
    cmp  r8d, r9d
    je   .s                              ; same signs
    ; A phi + B with opposite signs: the norm N = B*B + A*B - A*A decides
    ; (A > 0 > B: sign is -sign N; A < 0 < B: sign N)
    mov  rdi, hz_ta
    call hz_fit
    jc   .wide
    mov  r10, rax                        ; A
    mov  rdi, hz_tb
    call hz_fit
    jc   .wide
    mov  r11, rax                        ; B
    mov  rdi, hz_tn
    xor  eax, eax
    mov  ecx, 12
    rep  stosq
    mov  rdi, hz_tn
    mov  rax, r11
    imul r11
    call hz_acc
    mov  rax, r10
    imul r11
    call hz_acc
    mov  rax, r10
    imul r10
    not  rax                             ; - A*A
    not  rdx
    add  rax, 1
    adc  rdx, 0
    call hz_acc
    mov  rdi, hz_tn
    call hz_sign
    cmp  r8d, 0
    jl   .s
    neg  eax
.s: mov  ecx, r13d                       ; the relation
    shr  ecx, 4
    and  ecx, 7
    xor  edx, edx
    cmp  ecx, 0
    jne  .r1
    cmp  eax, 0                          ; <
    setl dl
    jmp  .w
.r1:cmp  ecx, 1
    jne  .r2
    cmp  eax, 0
    setle dl
    jmp  .w
.r2:cmp  ecx, 2
    jne  .r3
    cmp  eax, 0
    setg dl
    jmp  .w
.r3:cmp  ecx, 3
    jne  .r4
    cmp  eax, 0
    setge dl
    jmp  .w
.r4:cmp  ecx, 4
    jne  .r5
    cmp  eax, 0
    sete dl
    jmp  .w
.r5:cmp  eax, 0
    setne dl
.w: mov  [rel hz_flag], dl
    xor  eax, eax
    ret
.wide:
    lea  rax, [rel hz_m_wide]
    ret
.sub:                                    ; [rdi] = [rsi] - [rdi], 768 bits
    push rcx
    xor  ecx, ecx
    clc
    pushfq
.sl:popfq
    mov  rax, [rsi + rcx*8]
    sbb  rax, [rdi + rcx*8]
    mov  [rdi + rcx*8], rax
    pushfq
    inc  ecx
    cmp  ecx, 12
    jb   .sl
    popfq
    pop  rcx
    ret
hz_o_branch:                             ; if the condition is false: jump
    cmp  byte [rel hz_flag], 0
    jne  hz_o_nop
hz_o_jmp:
    shl  rcx, 3
    add  [rel hz_pc], rcx
    xor  eax, eax
    ret
hz_o_ioread:
    lea  rax, [rel hz_m_io]
    ret
hz_o_printf:                             ; Josef's PRINT (0x17): a TempleOS format
    call hz_pfmt
    test rax, rax
    jnz  .r
    test r13b, PRTF_NL
    jz   .r
    mov  al, 10
    call sub_putc
    xor  eax, eax
.r: ret
hz_o_print:                              ; b, or a*phi+b
%ifdef HDGL_METAL
    cmp  byte [rel hz_letb], 0           ; let be: this print is 𝓛ᵢ(z)'s next n
    je   .go
    call hz_lzn
%endif
.go:push rcx
    mov  rdi, r12
    call hz_sign
    test eax, eax
    jnz  .phi
    lea  rdi, [r12 + HZ_B]
    call hz_pdec
    jmp  .nl
.phi:
    mov  rdi, r12
    call hz_pdec
    push rsi
    lea  rsi, [rel hz_m_phi]
    call sub_puts
    pop  rsi
    lea  rdi, [r12 + HZ_B]
    call hz_sign
    test eax, eax
    js   .neg
    mov  al, '+'
    call sub_putc
.neg:
    lea  rdi, [r12 + HZ_B]
    call hz_pdec
.nl:pop  rcx
    test ecx, ecx
    jz   .x
    mov  al, 10
    call sub_putc
.x: xor  eax, eax
    ret
; hz_pfmt: a PRINT word (hz_w) on the cell r12: its b, the low 64 bits taken
; as TempleOS's I64, shown by the steps of TempleOS's StrPrintJoin
; (Kernel/StrPrint.HC). %n %f and %h<n>d / %h?d (units) go through F64 in
; TempleOS; here they work on the exact value (an F64 is m * 2^x, a
; fraction with a power of two below), rounded once at the end as the x87
; rounds (to nearest, ties to even). TempleOS also rounds each step in
; between, so where a step lands on a half (%.1f of 9.95: 99.5 after its
; multiply) TempleOS can show one more in the last place (10.0, here 9.9).
; → rax 0, or the reason it stopped (past 64 bits or 20 places).
; The host twin's tos_print does the same steps (tools/holyc_to_lz.py).
hz_pfmt:
    push rbx
    push r12
    push r13
    push r14
    push r15
    movzx eax, byte [rel hz_w + 2]
    mov  [rel hz_pwid], eax
    movzx eax, byte [rel hz_w + 3]
    mov  [rel hz_pplc], eax
    movsx eax, byte [rel hz_w + 1]
    mov  [rel hz_paux], eax
    movzx eax, byte [rel hz_w + 6]
    mov  [rel hz_pfl], eax
    mov  dword [rel hz_pneg], 0
    mov  rax, [r12 + HZ_B]
    movzx ecx, byte [rel hz_w + 5]
    mov  rdi, hz_pt
    cmp  ecx, PF_C
    je   .c
    cmp  ecx, PF_D
    je   .d
    cmp  ecx, PF_U
    je   .u
    cmp  ecx, PF_X
    je   .x
    cmp  ecx, PF_B
    je   .b
    cmp  ecx, PF_N
    je   .nf
    cmp  ecx, PF_F
    je   .nf
    lea  rax, [rel hz_m_pbad]
    jmp  .r
.d: test rax, rax
    jns  .u
    neg  rax
    mov  dword [rel hz_pneg], 1
.u: test byte [rel hz_pfl], PRTF_AUX
    jnz  .eng0
    mov  ecx, 10
    mov  r9d, 3
    jmp  .dg
.x: mov  ecx, 16
    jmp  .xb
.b: mov  ecx, 2
.xb:mov  r9d, 4
.dg:mov  r8d, 87
    test byte [rel hz_pfl], PRTF_UPPER
    jz   .dg1
    mov  r8d, 55
.dg1:
    test byte [rel hz_pfl], PRTF_COMMA
    jnz  .dg2
    xor  r9d, r9d
.dg2:
    call hz_pdig
    call hz_pnum
    jmp  .ok

.c: xor  r14d, r14d                      ; %c %C: its bytes up to a 0
.c1:test al, al
    jz   .c2
    test byte [rel hz_pfl], PRTF_UPPER
    jz   .c3
    cmp  al, 'a'
    jb   .c3
    cmp  al, 'z'
    ja   .c3
    sub  al, 32
.c3:mov  [rdi + r14], al
    inc  r14d
    shr  rax, 8
    jmp  .c1
.c2:mov  ecx, [rel hz_pwid]
    test byte [rel hz_pfl], PRTF_TRUNC
    jz   .c4
    cmp  r14d, ecx
    jbe  .c4
    mov  r14d, ecx
.c4:mov  r15d, 1                         ; h<n>: n times
    test byte [rel hz_pfl], PRTF_AUX
    jz   .c5
    mov  r15d, [rel hz_paux]
.c5:test r15d, r15d
    jle  .ok
    mov  ebx, [rel hz_pwid]
    sub  ebx, r14d                       ; the pad
    test byte [rel hz_pfl], PRTF_LEFT
    jnz  .c6
    call .sp
    call .str
    jmp  .c7
.c6:call .str
    call .sp
.c7:dec  r15d
    jmp  .c5
.sp:mov  ecx, ebx
.sp1:
    test ecx, ecx
    jle  .spx
    mov  al, ' '
    call hz_pput
    dec  ecx
    jmp  .sp1
.spx:
    ret
.str:
    xor  ecx, ecx
.st1:
    cmp  ecx, r14d
    jae  .spx
    mov  al, [rdi + rcx]
    call hz_pput
    inc  ecx
    jmp  .st1

.nf:mov  r15d, ecx                       ; %n %f: b's F64 → d = A / 2^k
    mov  rdx, rax
    shr  rdx, 52
    and  edx, 0x7FF
    mov  rcx, rax
    shl  rcx, 12
    shr  rcx, 12
    mov  qword [rel hz_pmh], 0
    mov  dword [rel hz_pk], 0
    test edx, edx
    jnz  .nf1
    test rcx, rcx
    jnz  .wide                           ; below 2^-1022: not shown
    mov  [rel hz_pm], rcx                ; 0 (and -0, without its minus)
    jmp  .nf4
.nf1:
    shr  rax, 63
    mov  [rel hz_pneg], eax
    bts  rcx, 52
    sub  edx, 1075                       ; d = m * 2^x, x in -128..64 (else
    cmp  edx, 64                         ;   refused, infinity and NaN too)
    jg   .wide
    cmp  edx, -128
    jl   .wide
    test edx, edx
    js   .nf3
    cmp  edx, 64
    jne  .nf2
    mov  [rel hz_pmh], rcx
    mov  qword [rel hz_pm], 0
    jmp  .nf4
.nf2:
    mov  r8, rcx
    xor  r9d, r9d
    mov  ecx, edx
    shld r9, r8, cl
    shl  r8, cl
    mov  [rel hz_pm], r8
    mov  [rel hz_pmh], r9
    jmp  .nf4
.nf3:
    mov  [rel hz_pm], rcx
    neg  edx
    mov  [rel hz_pk], edx
.nf4:
    cmp  r15d, PF_N
    jne  .nf5
    or   byte [rel hz_pfl], PRTF_TRUNC   ; %n: TempleOS truncates to the width
    jmp  .eng
.nf5:
    mov  dword [rel hz_pe], 0            ; %f: d itself
    jmp  .f

.eng0:                                   ; %h<n>d %h?d: d = m, exactly
    mov  [rel hz_pm], rax
    mov  qword [rel hz_pmh], 0
    mov  dword [rel hz_pk], 0
.eng:                                    ; sp_out_eng, on d = A / 2^k
    cmp  dword [rel hz_pwid], 0
    jne  .e0
    mov  dword [rel hz_pwid], 12
.e0:xor  r14d, r14d                      ; n: floor(log10 d), down to a
    mov  rax, [rel hz_pm]                ;   multiple of 3
    or   rax, [rel hz_pmh]
    jz   .e2
    mov  r14d, 36
.e1:mov  ecx, r14d
    neg  ecx
    call hz_bq
    or   rax, rdx
    jnz  .e1x
    dec  r14d
    jmp  .e1
.e1x:
    lea  eax, [r14d + 300]               ; FloorI64(n, 3)
    xor  edx, edx
    mov  ecx, 3
    div  ecx
    lea  r14d, [eax + eax*2 - 300]
.e2:test byte [rel hz_pfl], PRTF_AUX     ; units (h<n>, h?) for -24..24
    jz   .ee
    cmp  r14d, -24
    jl   .ee
    cmp  r14d, 24
    jg   .ee
    mov  eax, [rel hz_paux]
    cmp  eax, -128
    jne  .e3
    mov  ebx, r14d                       ; h?: t = -n, j = 0, i = n / 3
    neg  ebx
    xor  r15d, r15d
    mov  eax, r14d
    cdq
    mov  ecx, 3
    idiv ecx
    jmp  .e4
.e3:mov  ebx, eax                        ; h<n>: t = -n', j = n - n', i = n' / 3
    neg  ebx
    mov  r15d, r14d
    sub  r15d, eax
    cdq
    mov  ecx, 3
    idiv ecx
.e4:mov  [rel hz_pe], ebx
    lea  rsi, [rel hz_units]
    movsxd rax, eax
    mov  al, [rsi + rax + 8]
    mov  [rdi], al
    inc  rdi
    test byte [rel hz_pfl], PRTF_DEC
    jnz  .e9
    mov  eax, [rel hz_pwid]              ; the places: what the width leaves
    sub  eax, 3
    sub  eax, [rel hz_pneg]
    test r15d, r15d
    jle  .d1
    mov  ecx, r15d
    test byte [rel hz_pfl], PRTF_COMMA
    jz   .e5b
    push rax
    lea  eax, [r15d*4]
    xor  edx, edx
    mov  ecx, 3
    div  ecx
    mov  ecx, eax
    pop  rax
.e5b:
    sub  eax, ecx
    jmp  .d1
.ee:mov  ebx, r14d                       ; e<n>: t = -n
    neg  ebx
    mov  [rel hz_pe], ebx
    mov  eax, r14d
    test eax, eax
    jns  .ee1
    neg  eax
.ee1:
    xor  edx, edx
    mov  ecx, 10
    div  ecx
    add  dl, '0'
    mov  [rdi], dl
    inc  rdi
    test eax, eax
    jnz  .ee1
    test r14d, r14d
    jns  .ee2
    mov  byte [rdi], '-'
    inc  rdi
.ee2:
    mov  byte [rdi], 'e'
    inc  rdi
    cmp  dword [rel hz_pplc], 0
    jne  .e9
    mov  eax, [rel hz_pwid]              ; the places: the width less what
    mov  rcx, rdi                        ;   is written, 2, and the minus
    mov  rdx, hz_pt
    sub  rcx, rdx
    sub  eax, ecx
    sub  eax, 2
    sub  eax, [rel hz_pneg]
.d1:cmp  eax, 20                         ; d1 = d + 10^(1-places)/2 against
    jg   .wide                           ;   10 and 100
    mov  [rel hz_pplc], eax
    mov  ecx, [rel hz_pe]
    add  ecx, eax
    dec  ecx
    call hz_bq                           ; d * 10^(places-1) + 1/2, floored
    test r8d, r8d
    js   .d2
    add  rax, 1
    adc  rdx, 0
.d2:mov  r12, rax
    mov  r13, rdx
    mov  ebx, [rel hz_pplc]
    test ebx, ebx                        ; d1 >= 10 (always, places < 0)
    js   .e7a
    mov  ecx, ebx
    call .ge
    jb   .e9
.e7a:
    cmp  ebx, -1                         ; d1 >= 100
    jl   .e7b
    lea  ecx, [ebx + 1]
    call .ge
    jb   .e7c
.e7b:
    dec  dword [rel hz_pplc]
.e7c:
    dec  dword [rel hz_pplc]
.e9:cmp  dword [rel hz_pplc], 20         ; past 20 places, or d * 10^t past
    jg   .wide                           ;   10^18: refused
    mov  ecx, [rel hz_pe]
    call hz_bq
    call .big
    jae  .wide
    test byte [rel hz_pfl], PRTF_COMMA
    jz   .f
    mov  eax, [rel hz_pplc]
    test eax, eax
    jle  .e9a
    test al, 3
    jnz  .e9a
    mov  byte [rdi], ','
    inc  rdi
.e9a:
    mov  eax, [rel hz_pplc]
    cdq
    mov  ecx, 4
    idiv ecx
    sub  [rel hz_pplc], eax

.f: mov  eax, [rel hz_pplc]              ; sp_out_f: d * 10^t, places
    test eax, eax
    jns  .f0
    xor  eax, eax
    mov  [rel hz_pplc], eax
.f0:mov  ebx, eax
    test ebx, ebx
    jz   .f1
    test byte [rel hz_pfl], PRTF_COMMA
    jz   .f1
    mov  ecx, ebx
    shr  ecx, 2
    sub  ebx, ecx
.f1:cmp  ebx, 18
    jae  .wide
    mov  ecx, [rel hz_pe]
    add  ecx, ebx
    call hz_bq
    call .big
    jae  .wide
    test r8d, r8d                        ; Round: to nearest, ties to even
    jg   .fu
    jl   .f3
    test al, 1
    jz   .f3
.fu:inc  rax
.f3:mov  r12, rax
    mov  ebx, [rel hz_pplc]
    test byte [rel hz_pfl], PRTF_COMMA
    jz   .f5
    mov  r13d, ebx
    and  r13d, 3
.f4:test ebx, ebx
    jz   .f6
    dec  ebx
    cmp  ebx, 2
    jle  .f4d
    dec  r13d
    jns  .f4d
    mov  byte [rdi], ','
    inc  rdi
    mov  r13d, 2
    dec  ebx
    jz   .f6
.f4d:
    call .dig1
    test ebx, ebx
    jnz  .f4
    jmp  .f6
.f5:test ebx, ebx
    jz   .f6
    call .dig1
    dec  ebx
    jmp  .f5
.f6:cmp  dword [rel hz_pplc], 0
    je   .f7
    mov  byte [rdi], '.'
    inc  rdi
.f7:mov  rax, r12
    mov  ecx, 10
    mov  r8d, 87
    xor  r9d, r9d
    test byte [rel hz_pfl], PRTF_COMMA
    jz   .f8
    mov  r9d, 3
.f8:call hz_pdig
    xor  r9d, r9d
    call hz_pnum
.ok:xor  eax, eax
.r: pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret
.wide:
    lea  rax, [rel hz_m_pwide]
    jmp  .r
.big:                                    ; rdx:rax against 10^18 (CF: below)
    test rdx, rdx
    jnz  .bg1
    push rcx
    mov  rcx, 1000000000000000000
    cmp  rax, rcx
    pop  rcx
    ret
.bg1:
    clc
    ret
.ge:                                     ; r13:r12 against 10^ecx (CF: below)
    mov  eax, 1
    call hz_p10m
    cmp  r13, rdx
    jne  .gx
    cmp  r12, rax
.gx:ret
.dig1:
    mov  rax, r12
    xor  edx, edx
    mov  ecx, 10
    div  rcx
    mov  r12, rax
    add  dl, '0'
    mov  [rdi], dl
    inc  rdi
    ret

; hz_bq: d * 10^ecx for d = A / 2^k (A = hz_pmh:hz_pm, k = hz_pk), exactly:
; → rdx:rax its whole part, r8d how twice what is left compares with the
; divisor (-1, 0, 1). Numbers of 9 x 64 bits, so ecx is held to -110..110;
; past that, or a whole part past 2^128, it gives 2^128 - 1 (and -1), and
; 0 (and -1) below. The twin's pf_q.
HZ_BN       equ 0                        ; the number
HZ_BD       equ 72                       ; the divisor
HZ_BR       equ 144                      ; what is left
HZ_BQ       equ 216                      ; the whole part
hz_bq:
    push rbx
    push rsi
    push rdi
    mov  rax, [rel hz_pm]
    or   rax, [rel hz_pmh]
    jz   .zero
    cmp  ecx, 110
    jg   .cap
    cmp  ecx, -110
    jl   .zero
    mov  ebx, ecx
    xor  eax, eax
    mov  rdi, hz_bn
    mov  ecx, 36
    rep  stosq
    mov  rsi, hz_bn
    mov  rax, [rel hz_pm]
    mov  [rsi + HZ_BN], rax
    mov  rax, [rel hz_pmh]
    mov  [rsi + HZ_BN + 8], rax
    mov  qword [rsi + HZ_BD], 1
    lea  rdi, [rsi + HZ_BN]              ; 10^x on the number, or 10^-x on
    mov  ecx, ebx                        ;   the divisor
    test ecx, ecx
    jns  .t1
    lea  rdi, [rsi + HZ_BD]
    neg  ecx
.t1:test ecx, ecx
    jz   .t3
    xor  r8d, r8d
    xor  r9d, r9d
.t2:mov  rax, [rdi + r9*8]
    mov  r10d, 10
    mul  r10
    add  rax, r8
    adc  rdx, 0
    mov  [rdi + r9*8], rax
    mov  r8, rdx
    inc  r9d
    cmp  r9d, 9
    jb   .t2
    dec  ecx
    jmp  .t1
.t3:mov  ecx, [rel hz_pk]                ; the divisor times 2^k
.t4:test ecx, ecx
    jz   .t5
    lea  rdi, [rsi + HZ_BD]
    call .shl
    dec  ecx
    jmp  .t4
.t5:mov  ebx, 9 * 64                     ; long division, a bit at a time
.d1:lea  rdi, [rsi + HZ_BN]
    call .shl
    lea  rdi, [rsi + HZ_BR]
    call .shc
    mov  ecx, 8
.d2:mov  rax, [rsi + HZ_BR + rcx*8]
    cmp  rax, [rsi + HZ_BD + rcx*8]
    jne  .d3
    dec  ecx
    jns  .d2
    jmp  .d4
.d3:jb   .d5
.d4:
%assign hz_i 0
%rep 9
    mov  rax, [rsi + HZ_BD + hz_i]
%if hz_i == 0
    sub  [rsi + HZ_BR + hz_i], rax
%else
    sbb  [rsi + HZ_BR + hz_i], rax
%endif
%assign hz_i hz_i + 8
%endrep
    stc
    jmp  .d6
.d5:clc
.d6:lea  rdi, [rsi + HZ_BQ]
    call .shc
    dec  ebx
    jnz  .d1
    lea  rdi, [rsi + HZ_BR]              ; twice what is left, against the
    call .shl                            ;   divisor
    xor  r8d, r8d
    mov  ecx, 8
.h1:mov  rax, [rsi + HZ_BR + rcx*8]
    cmp  rax, [rsi + HZ_BD + rcx*8]
    jne  .h2
    dec  ecx
    jns  .h1
    jmp  .h3
.h2:mov  r8d, 1
    ja   .h3
    mov  r8d, -1
.h3:mov  rax, [rsi + HZ_BQ + 16]         ; past 2^128: "large"
%assign hz_i 24
%rep 6
    or   rax, [rsi + HZ_BQ + hz_i]
%assign hz_i hz_i + 8
%endrep
    jnz  .cap
    mov  rax, [rsi + HZ_BQ]
    mov  rdx, [rsi + HZ_BQ + 8]
    jmp  .x
.cap:
    mov  rax, -1
    mov  rdx, -1
    mov  r8d, -1
    jmp  .x
.zero:
    xor  eax, eax
    xor  edx, edx
    mov  r8d, -1
.x: pop  rdi
    pop  rsi
    pop  rbx
    ret
.shl:clc                                 ; rdi's 9 x 64 bits doubled, CF in
.shc:
%assign hz_i 0
%rep 9
    rcl  qword [rdi + hz_i], 1
%assign hz_i hz_i + 8
%endrep
    ret

; hz_p10m: rdx:rax = rax * 10^ecx (128 bits; the callers keep it inside)
hz_p10m:
    xor  edx, edx
.l: test ecx, ecx
    jz   .x
    mov  r8, rdx
    mov  r9d, 10
    mul  r9
    imul r8, r8, 10
    add  rdx, r8
    dec  ecx
    jmp  .l
.x: ret

; hz_pdig: rax in base ecx, least digit first at rdi (letters: r8d + digit),
; a ',' every r9d (0: none) → r10d the count left (sp_out_comma_num's)
hz_pdig:
    mov  r10d, r9d
.l: xor  edx, edx
    div  rcx
    add  dl, '0'
    cmp  dl, '9'
    jbe  .d
    add  dl, r8b
    sub  dl, '0'
.d: mov  [rdi], dl
    inc  rdi
    test rax, rax
    jz   .x
    test r9d, r9d
    jz   .l
    dec  r10d
    jnz  .l
    mov  byte [rdi], ','
    inc  rdi
    mov  r10d, r9d
    jmp  .l
.x: ret

; hz_pnum: sp_out_num (r9d 0) or sp_out_comma_num (r9d 3 or 4, r10d its
; count): the characters hz_pt..rdi, the last first, padded to the width
hz_pnum:
    mov  r11, rdi
    mov  rax, hz_pt
    sub  r11, rax                        ; k
    mov  r14d, [rel hz_pneg]             ; i
    mov  r13d, r14d
    mov  r15d, [rel hz_pwid]
    test byte [rel hz_pfl], PRTF_TRUNC
    jz   .t
    lea  eax, [r11d + r14d]
    cmp  eax, r15d
    jle  .t
    mov  r11d, r15d
    sub  r11d, r14d
    jns  .t
    xor  r11d, r11d
.t: mov  ebx, r15d
    sub  ebx, r11d                       ; ln - k
    test byte [rel hz_pfl], PRTF_ZERO
    jz   .s1
    test r13d, r13d
    jz   .z0
    mov  al, '-'
    call hz_pput
.z0:test r9d, r9d
    jz   .zl
    mov  eax, ebx
    sub  eax, r14d
    jle  .zl
    add  eax, r9d
    sub  eax, r10d
    inc  eax
    xor  edx, edx
    lea  ecx, [r9d + 1]
    div  ecx
    lea  r10d, [edx + 1]
.zl:cmp  r14d, ebx
    jge  .dig
    test r9d, r9d
    jz   .z1
    dec  r10d
    jnz  .z1
    mov  al, ','
    call hz_pput
    mov  r10d, r9d
    inc  r14d
    cmp  r14d, ebx
    jge  .dig
.z1:mov  al, '0'
    call hz_pput
    inc  r14d
    jmp  .zl
.s1:cmp  r14d, ebx
    jge  .s2
    mov  al, ' '
    call hz_pput
    inc  r14d
    jmp  .s1
.s2:test r13d, r13d
    jz   .dig
    mov  al, '-'
    call hz_pput
.dig:
    lea  rsi, [rel hz_pt]
.dg:test r11d, r11d
    jz   .x
    dec  r11d
    mov  al, [rsi + r11]
    call hz_pput
    jmp  .dg
.x: ret
hz_pput:
    push r8
    push r9
    push r10
    call sub_putc
    pop  r10
    pop  r9
    pop  r8
    ret
hz_o_text:
    mov  rsi, [rel hz_pc]
    movzx r8d, cx
    lea  eax, [r8d + 7]                  ; its bytes must be inside the words
    shr  eax, 3
    lea  rax, [rsi + rax*8]
    cmp  rax, [rel hz_end]
    jbe  .l
    lea  rax, [rel hz_m_out]
    ret
.l: test r8d, r8d
    jz   .e
    lodsb
    call sub_putc
    dec  r8d
    jmp  .l
.e: movzx ecx, cx
    add  ecx, 7
    shr  ecx, 3
    shl  ecx, 3
    add  [rel hz_pc], rcx
    xor  eax, eax
    ret

; ── EXPORT: Josef's WIND serializer and SAY1 export ring (06:50) ───────────
; hz_o_export: the cell as a Float4096 pair (a then b, 64 base-4096 limbs
; each, uint16 little-endian, least limb first: 256 bytes) into the ring's
; next slot, and shown as one line "ZPHI4096:<320 Ascii85 atoms>". What is
; shown goes where the command's text goes: this screen, or back to a
; visitor over the world line (rfOS's say frames, ark telnet).
hz_o_export:
    mov  eax, [rel hz_ringw]
    and  eax, HZ_RING - 1
    shl  eax, 8
    mov  rdi, hz_ring
    add  rdi, rax
    push rdi
    mov  rsi, r12
    call hz_wind                         ; a
    lea  rsi, [r12 + HZ_B]
    call hz_wind                         ; b
    pop  rsi
    inc  dword [rel hz_ringw]
    call hz_zphi
    xor  eax, eax
    ret
; hz_wind (wind_export_4096): rsi = 96 bytes (768 bits) → rdi: 64 x uint16
; base-4096 limbs, rdi advanced by 128
hz_wind:
    mov  r11d, 4
.c: mov  r8, [rsi]
    mov  r9, [rsi + 8]
    mov  r10, [rsi + 16]
    add  rsi, 24
    mov  ecx, 16
.d: mov  eax, r8d
    and  eax, 0x0FFF
    stosw
    shrd r8, r9, 12
    shrd r9, r10, 12
    shr  r10, 12
    dec  ecx
    jnz  .d
    dec  r11d
    jnz  .c
    ret
; hz_zphi: rsi = 256 bytes → shown as "ZPHI4096:" + Ascii85 (each 4 bytes,
; big-endian, as 5 atoms '!'..'u'; no 'z' shorthand: always 320 atoms)
hz_zphi:
    push rbx
    mov  rdi, hz_zbuf
    mov  rax, 'ZPHI4096'
    stosq
    mov  al, ':'
    stosb
    mov  ebx, 64
.g: lodsd
    bswap eax
    mov  ecx, 5
    mov  r8d, 85
.e: xor  edx, edx
    div  r8d
    add  dl, '!'
    mov  [rdi + rcx - 1], dl
    dec  ecx
    jnz  .e
    add  rdi, 5
    dec  ebx
    jnz  .g
    mov  word [rdi], 10
    mov  rsi, hz_zbuf
    call sub_puts
    pop  rbx
    ret
; hz_a85: rsi = Ascii85 atoms (to a space or the end; 'z' is 4 zero bytes),
; rdi = where, ecx = room → eax = bytes, or -1 (not whole groups of 5, an
; atom outside '!'..'u', a group past 32 bits, or past the room)
hz_a85:
    push rbx
    xor  ebx, ebx                        ; bytes
.g: mov  al, [rsi]
    cmp  al, ' '
    jbe  .x
    cmp  al, 'z'
    jne  .grp
    inc  rsi
    xor  eax, eax
    jmp  .put
.grp:
    xor  eax, eax
    mov  r8d, 5
.d: movzx edx, byte [rsi]
    sub  edx, '!'
    cmp  edx, 84
    ja   .bad                            ; (also the line's end inside a group)
    inc  rsi
    imul rax, rax, 85
    add  rax, rdx
    dec  r8d
    jnz  .d
    mov  rdx, rax
    shr  rdx, 32
    jnz  .bad
    bswap eax
.put:
    lea  edx, [ebx + 4]
    cmp  edx, ecx
    ja   .bad
    mov  [rdi + rbx], eax
    mov  ebx, edx
    jmp  .g
.x: mov  eax, ebx
    pop  rbx
    ret
.bad:
    mov  eax, -1
    pop  rbx
    ret

; ── the world line: seed, exec, run (Josef's 07:36 say1_overlord_rx) ───────
; A visitor's line comes in as "Q hdgl://world <visitor> <line>" in a say
; frame (cable 0x88B5 kind 0x5A, or sound), say opens it and the world runs
; the line as that visitor; what these print is the answer, in "A i/m"
; parts. A visitor's cells stay as they are between lines (hz_keep), so a
; seed is there for the exec after it.
;   seed <hex a> <hex b>    cell 0 = a*phi + b, shown as ZPHI4096
;   exec+ <atoms>           Ascii85 gate words, more to come (a say frame
;                           holds 227 bytes: ark telnet cuts a line at 203)
;   exec <atoms>            the last of them (or all, if they fit): run
;   run                     the resident program (the last one lowered here)
; A visitor's program is at most 1024 bytes (128 words) and 4,000,000 steps.
; hz_wcmd: rsi = a world line, eax = the visitor (0: this machine's player)
; → eax = 1 if it was seed / exec / exec+ / run (done), else 0
hz_wcmd:
    push rsi
    mov  r9d, eax
    mov  [rel hz_wvis], eax
    mov  eax, [rsi]
    cmp  eax, 'seed'
    je   .seed
    cmp  eax, 'exec'
    je   .exec
    and  eax, 0xFFFFFF
    cmp  eax, 'run'
    jne  .no
    cmp  byte [rsi + 3], ' '
    ja   .no
    call hz_resrun
    jmp  .yes
.seed:
    add  rsi, 4
    cmp  byte [rsi], ' '
    ja   .no
    call hz_seed
    jmp  .yes
.exec:
    add  rsi, 4
    xor  edx, edx
    cmp  byte [rsi], '-'
    jne  .e0
    cmp  byte [rsi + 1], ' '
    ja   .no
    mov  eax, r9d
    call hz_xdrop
    jmp  .yes
.e0:cmp  byte [rsi], '+'
    jne  .e1
    inc  rsi
    inc  edx
.e1:cmp  byte [rsi], ' '
    ja   .no
    mov  eax, r9d
    call hz_exec
.yes:
    pop  rsi
    mov  eax, 1
    ret
.no:pop  rsi
    xor  eax, eax
    ret
hz_seed:                                 ; rsi = "<hex a> <hex b>"
    push rbx
    call hz_cfor
    call hz_hex
    jc   .bad
    mov  rbx, rax
    call hz_hex
    jc   .bad
    push rax
    mov  rdi, hz_cells
    mov  ecx, HZ_CELL / 8
    xor  eax, eax
    rep  stosq
    pop  rax
    mov  rdi, hz_cells
    mov  [rdi + HZ_B], rax
    mov  [rdi], rbx
    push r12
    mov  r12, hz_cells
    call hz_o_export
    pop  r12
    pop  rbx
    ret
.bad:
    lea  rsi, [rel hz_m_seed]
    call sub_puts
    pop  rbx
    ret
hz_hex:                                  ; rsi → rax, CF if no hex digit
    xor  eax, eax
.s: cmp  byte [rsi], ' '
    jne  .h
    inc  rsi
    jmp  .s
.h: xor  r8d, r8d                        ; digits
.l: movzx edx, byte [rsi]
    sub  edx, '0'
    cmp  edx, 9
    jbe  .ok
    movzx edx, byte [rsi]
    or   edx, 0x20
    sub  edx, 'a'
    cmp  edx, 5
    ja   .e
    add  edx, 10
.ok:shl  rax, 4
    or   rax, rdx
    inc  rsi
    inc  r8d
    jmp  .l
.e: cmp  r8d, 1
    jb   .no
    cmp  r8d, 16
    ja   .no
    clc
    ret
.no:stc
    ret
; hz_exec: rsi = atoms, eax = the visitor, edx = 1 if more lines follow.
; Each visitor's exec+ lines gather in a slot of their own (HZ_NVIS of them),
; so visitors sending at once never mix. When more than HZ_NVIS send at once
; the one longest quiet loses its slot; its id is kept (hz_lost) so that the
; rest of that program is refused, up to and including its exec, instead of
; running a program with a part missing.
hz_exec:
    push rbx
    push r12
    mov  ebx, edx
    mov  r12d, eax
    call hz_lostq                        ; dropped earlier: refused to its end
    jnc  .s0
    test ebx, ebx
    jnz  .lx
    mov  eax, r12d
    call hz_lostdel
.lx:lea  rsi, [rel hz_m_xlost]
    call sub_puts
    jmp  .r
.s0:push rsi
    mov  eax, r12d
    call hz_vslot                        ; → rdi the slot
    pop  rsi
    mov  r8, rdi
.s: cmp  byte [rsi], ' '
    jne  .d
    inc  rsi
    jmp  .s
.d: mov  edi, [r8 + 4]
    mov  ecx, HZ_XMAX
    sub  ecx, edi
    lea  rdi, [r8 + rdi + 16]
    push r8
    call hz_a85
    pop  r8
    test eax, eax
    js   .bad
    add  [r8 + 4], eax
    test ebx, ebx
    jz   .go
    mov  eax, [r8 + 4]
    push rax
    lea  rsi, [rel hz_m_xmore]
    call sub_puts
    pop  rax
    call sub_putdec
    lea  rsi, [rel hz_m_xmore2]
    call sub_puts
    jmp  .r
.go:mov  ecx, [r8 + 4]
    mov  dword [r8 + 4], 0
    test ecx, ecx
    jz   .bad
    test ecx, 7
    jnz  .bad
    push rcx
    lea  rsi, [r8 + 16]                  ; the words to hz_xcode (the slot is
    mov  rdi, hz_xcode                   ;   free again for the next program)
    rep  movsb
    pop  rcx
    shr  ecx, 3
    lea  rsi, [rel hz_m_xhead]
    call sub_puts
    mov  rsi, hz_xcode
    pop  r12
    pop  rbx
    jmp  hz_xrun
.bad:
    mov  dword [r8 + 4], 0
    lea  rsi, [rel hz_m_xbad]
    call sub_puts
.r: pop  r12
    pop  rbx
    ret

; hz_xdrop: exec- (eax = the visitor): a partial program dropped, and the
; visitor no longer counted as cut off (ark telnet sends it when one leaves)
hz_xdrop:
    push rax
    call hz_lostdel
    pop  rax
    call hz_vfind
    jc   .n
    mov  dword [rdi + 4], 0
    mov  dword [rdi + 8], 0              ; the slot free
    mov  byte [rdi + 12], 0
.n: lea  rsi, [rel hz_m_xdrop]
    jmp  sub_puts

; hz_vfind: eax = a visitor → rdi its slot, or CF if it has none
hz_vfind:
    mov  rdi, hz_xslot
    mov  ecx, HZ_NVIS
.l: cmp  dword [rdi + 8], 0              ; age 0: free
    je   .n
    cmp  [rdi], eax
    je   .y
.n: add  rdi, HZ_XSLOT
    dec  ecx
    jnz  .l
    stc
    ret
.y: clc
    ret

; hz_vslot: eax = a visitor → rdi its slot (a free one, or the one longest
; quiet: a program half sent there is dropped and its visitor kept in
; hz_lost), made the newest
hz_vslot:
    push rbx
    mov  ebx, eax
    call hz_vfind
    jnc  .t
    mov  rdi, hz_xslot                   ; the oldest (a free one is age 0)
    mov  rdx, rdi
    mov  ecx, HZ_NVIS
.o: mov  eax, [rdi + 8]
    cmp  eax, [rdx + 8]
    jae  .o1
    mov  rdx, rdi
.o1:add  rdi, HZ_XSLOT
    dec  ecx
    jnz  .o
    mov  rdi, rdx
    cmp  dword [rdi + 8], 0
    je   .new
    cmp  dword [rdi + 4], 0
    je   .new
    mov  eax, [rdi]                      ; a program half sent: dropped
    call hz_lostadd
.new:
    mov  [rdi], ebx
    mov  dword [rdi + 4], 0
    mov  byte [rdi + 12], 0
.t: inc  dword [rel hz_xage]
    mov  eax, [rel hz_xage]
    mov  [rdi + 8], eax
    pop  rbx
    ret

; hz_lostadd / hz_lostdel / hz_lostq: eax = a visitor; hz_lostq: CF if kept
hz_lostadd:
    mov  ecx, [rel hz_lostw]
    and  ecx, HZ_NLOST - 1
    lea  rdx, [rel hz_lost]
    mov  [rdx + rcx*4], eax
    lea  rdx, [rel hz_lostu]
    mov  byte [rdx + rcx], 1
    inc  dword [rel hz_lostw]
    ret
hz_lostdel:
    xor  ecx, ecx
    lea  rdx, [rel hz_lost]
    lea  r10, [rel hz_lostu]
.l: cmp  byte [r10 + rcx], 0
    je   .n
    cmp  [rdx + rcx*4], eax
    jne  .n
    mov  byte [r10 + rcx], 0
.n: inc  ecx
    cmp  ecx, HZ_NLOST
    jb   .l
    ret
hz_lostq:
    xor  ecx, ecx
    lea  rdx, [rel hz_lost]
    lea  r10, [rel hz_lostu]
.l: cmp  byte [r10 + rcx], 0
    je   .n
    cmp  [rdx + rcx*4], eax
    je   .y
.n: inc  ecx
    cmp  ecx, HZ_NLOST
    jb   .l
    clc
    ret
.y: stc
    ret

; hz_cfor: the cells for the visitor hz_wvis. If someone else (another
; visitor, or a program run on this machine) used them since, they are
; cleared, so no visitor sees another's numbers; a visitor who had cells
; there is told.
hz_cfor:
    push rdi
    push rsi
    push rdx
    push rcx
    push rax
    mov  eax, [rel hz_wvis]
    cmp  eax, [rel hz_cown]
    je   .k
    mov  [rel hz_cown], eax
    mov  rdi, hz_cells
    mov  ecx, 256 * HZ_CELL / 8
    xor  eax, eax
    rep  stosq
    mov  eax, [rel hz_wvis]
    call hz_vfind
    jc   .k0
    cmp  byte [rdi + 12], 0
    je   .k1
    lea  rsi, [rel hz_m_cclr]
    call sub_puts
    jmp  .k1
.k0:mov  eax, [rel hz_wvis]
    call hz_vslot
.k1:mov  byte [rdi + 12], 1
    jmp  .x
.k: mov  eax, [rel hz_wvis]
    call hz_vslot
    mov  byte [rdi + 12], 1
.x: pop  rax
    pop  rcx
    pop  rdx
    pop  rsi
    pop  rdi
    ret

hz_resrun:                               ; run: the resident program
    cmp  byte [rel hz_res], 0
    jne  .r
    lea  rsi, [rel hz_m_nores]
    jmp  sub_puts
.r: lea  rsi, [rel hz_m_rhead]
    call sub_puts
    mov  rsi, hz_code
    mov  ecx, [rel hz_nw]
hz_xrun:                                 ; a visitor's run: rsi, ecx words
    call hz_cfor
    mov  byte [rel hz_keep], 1
    mov  dword [rel hz_maxw], HZ_VSTEP
    call hz_run
    mov  byte [rel hz_keep], 0
    ret

; hz_pdec: rdi = a 768-bit signed number, shown in decimal
hz_pdec:
    push rsi
    push rbx
    push rcx
    mov  rsi, rdi
    mov  rdi, hz_tn
    mov  ecx, 12
    rep  movsq
    mov  rdi, hz_tn
    cmp  qword [rdi + 88], 0
    jge  .p
    mov  al, '-'
    call sub_putc
    mov  rdi, hz_tn
    call hz_neg768
.p: xor  ebx, ebx                        ; chunks of 18 digits, low first
.d: mov  rdi, hz_tn
    xor  edx, edx
    mov  rcx, 1000000000000000000
    mov  r8d, 11
.dv:mov  rax, [rdi + r8*8]
    div  rcx
    mov  [rdi + r8*8], rax
    dec  r8d
    jns  .dv
    mov  r10, hz_chunks
    mov  [r10 + rbx*8], rdx
    inc  ebx
    xor  eax, eax
%assign i 0
%rep 12
    or   rax, [rdi + i*8]
%assign i i+1
%endrep
    test rax, rax
    jnz  .d
    dec  ebx
    mov  r10, hz_chunks
    mov  rax, [r10 + rbx*8]              ; the top chunk as it is
    call sub_putdec
.r: dec  ebx
    js   .x
    mov  r10, hz_chunks
    mov  rax, [r10 + rbx*8]              ; the rest: 18 digits each
    mov  ecx, 18
    mov  r8, rax
.z: xor  edx, edx
    mov  rax, r8
    mov  r9, 10
    div  r9
    mov  r8, rax
    add  dl, '0'
    push rdx
    dec  ecx
    jnz  .z
    mov  ecx, 18
.zp:pop  rax
    call sub_putc
    dec  ecx
    jnz  .zp
    jmp  .r
.x: pop  rcx
    pop  rbx
    pop  rsi
    ret

section .rodata
align 4
hz_ops:
    dd hz_o_nop - hz_ops, hz_o_fire - hz_ops, hz_o_water - hz_ops, hz_o_null - hz_ops
    dd hz_o_scale - hz_ops, hz_o_branch - hz_ops, hz_o_branch - hz_ops, hz_o_ioread - hz_ops
    dd hz_o_jmp - hz_ops, hz_o_export - hz_ops, hz_o_mov - hz_ops, hz_o_add - hz_ops
    dd hz_o_sub - hz_ops, hz_o_ldi - hz_ops, hz_o_ldh - hz_ops, hz_o_addi - hz_ops
    dd hz_o_mul - hz_ops, hz_o_neg - hz_ops, hz_o_cmp - hz_ops, hz_o_cmpi - hz_ops
    dd hz_o_print - hz_ops, hz_o_shr - hz_ops, hz_o_text - hz_ops, hz_o_printf - hz_ops
hz_rels:    dd '<', '<=', '>', '>=', '==', '!='
hz_pcodes:  db 'd', PF_D, 0, 'u', PF_U, 0, 'x', PF_X, 0, 'X', PF_X, PRTF_UPPER
            db 'b', PF_B, 0, 'B', PF_B, 0, 'c', PF_C, 0, 'C', PF_C, PRTF_UPPER
            db 'n', PF_N, 0, 'f', PF_F, 0, 0
hz_units:   db "y", "z", "a", "f", "p", "n", 0xE6, "m", " KMGTPEZY"  ; [8 + i]
hz_p2:      dw '<<', '>>', '<=', '>=', '==', '!=', '++', '--', '+=', '-=', '*=', 0
hz_k_if:    db "if", 0
hz_k_else:  db "else", 0
hz_k_while: db "while", 0
hz_k_for:   db "for", 0
hz_k_print: db "Print", 0
hz_k_fire:  db "Fire", 0
hz_k_water: db "Water", 0
hz_k_export: db "Export", 0
hz_k_wexport: db "WindExport", 0
hz_k_docprint: db "DocPrint", 0
hz_k_u0:    db "U0", 0
hz_k_i64:   db "I64", 0
hz_k_u64:   db "U64", 0
hz_m_noiso: db "[holyc] no TempleOS disk (T:) on the boot drive", 10, 0
hz_m_nors:  db "[holyc] T: has no RedSea boot block", 10, 0
hz_m_nf:    db "[holyc] not on T:", 10, 0
hz_m_file:  db "[holyc] read from T: ", 0
hz_m_file2: db " bytes of HolyC", 10, 0
hz_m_head:  db "[holyc] HolyC lowered to L_i(z) gate words, run on the lattice (Z[phi] cells, 768-bit)", 10, 0
hz_m_words: db "[holyc] ", 0
hz_m_words2: db " gate words, each with its CRC8", 10, 0
hz_m_bad:   db "[holyc] not given yet: ", 0
hz_m_line:  db "line ", 0
hz_m_line2: db ": ", 0
hz_m_cut:   db "[holyc] longer than the pass holds (16384 tokens)", 10, 0
hz_m_eof:   db "the program's end (a block left open?)", 0
hz_m_end:   db 10, "[holyc] ", 0
hz_m_halt:  db "HALT", 0
hz_m_crc:   db "a gate word failed its CRC8", 0
hz_m_oracle: db "ORACLE: a cell's norm broke", 0
hz_m_badop: db "an unknown gate word", 0
hz_m_self:  db "[self] the gate in TempleOS's memory, steps ", 0
hz_m_sat:   db "  at 0x", 0
hz_m_long:  db "stopped: the step limit without HALT", 0
hz_m_out:   db "stopped: a word outside the program (a jump left it, or no HALT at its end)", 0
hz_m_seed:  db "[holyc] seed <hex a> <hex b>: cell 0 = a*phi + b", 10, 0
hz_m_xbad:  db "[holyc] exec <atoms>: Ascii85 gate words (groups of 5 atoms), whole 8-byte words, 1024 bytes at most; exec+ <atoms> when more lines follow", 10, 0
hz_m_xmore: db "[holyc] exec: ", 0
hz_m_xmore2: db " bytes so far", 10, 0
hz_m_xhead: db "[holyc] exec: a visitor's gate words, run on the lattice", 10, 0
hz_m_xlost: db "[holyc] exec: part of your program was dropped (more than 8 visitors were sending at once), so it is not run; after its exec line, send it again", 10, 0
hz_m_xdrop: db "[holyc] exec-: your partial program is dropped", 10, 0
hz_m_cclr:  db "[holyc] your cells were cleared: another visitor, or this machine, used them since your last line", 10, 0
hz_m_rhead: db "[holyc] run: the resident program", 10, 0
hz_m_lhead: db "[templeos let] TempleOS's ISO let be: its bytes into the L_i(z) gate as they are", 10, 0
hz_m_lb:    db "[templeos let] ", 0
hz_m_lb2:   db " bytes as 8-byte gate words, as they are; ", 0
hz_m_lcell: db "[templeos let] cell ", 0
hz_m_la:    db "  a ", 0
hz_m_lbv:   db "  b ", 0
hz_m_nl:    db 10, 0
hz_m_lmoved: db "[templeos let] cells off (0,0): ", 0
hz_m_lmoved2: db " of 256 (the low 64 bits shown)", 10, 0
hz_m_ls1:   db "[let] ", 0
hz_m_lpage: db "[let] page ", 0
hz_m_lz1:   db "  L n=", 0
hz_m_lz2:   db " T1=", 0
hz_m_lz3:   db " T2=", 0
hz_m_lz0:   db "0-state", 0
align 8
hz_c_phi:    dq 1.6180339887498948
hz_c_l10phi: dq 0.20898764024997876      ; log10 Ω
hz_c_l102:   dq 0.30102999566398120      ; log10 2
hz_c_l10s5:  dq 0.34948500216800943      ; log10 √5
hz_c_l10k:   dq 0.12916146490312244      ; (1/Ω)·log10 Ω
hz_c_half:   dq 0.5
hz_c_k1000:  dq 1000.0
hz_c_lnphi:  dq 0.48121182505960347      ; ln Ω
hz_c_lphi2:  dq 1.4404200904125564       ; log_Ω 2
hz_c_h2phi:  dq 0.30901699437494740      ; 1/(2Ω)
hz_c_1eff:   dq 1.005                    ; 1_eff = 1 + δ, δ = 0.005 (chosen)
hz_m_bdone: db "[let] the gate's run ended, steps: ", 0
hz_m_lof:   db " of ", 0
hz_m_ls2:   db " pages, ", 0
hz_m_ls3:   db " steps; let show <n> | cells | hold <ms>", 0
hz_m_ls3c:  db " steps", 10, 0
hz_m_nores: db "[holyc] no resident program (moire templeos holyc <program> lowers one)", 10, 0
hz_m_over:  db "a cell passed 768 bits", 0
hz_m_wide:  db "a product or comparison past 64 bits (not given yet)", 0
hz_m_io:    db "IO_READ is not given yet", 0
hz_m_after: db " after ", 0
hz_m_steps: db " steps", 10, 0
hz_m_phi:   db "*phi", 0
hz_m_pwide: db "stopped: a Print format past 64 bits", 0
hz_m_pbad:  db "a Print format not given", 0

section .bss
alignb 8
hz_esp:     resq 1
hz_tokp:    resq 1
hz_txt0:    resq 1
hz_base:    resq 1
hz_w:       resq 1
hz_pc:      resq 1
hz_n0:      resq 1
hz_tp:      resd 1
hz_nw:      resd 1
hz_ns:      resd 1
hz_nb:      resd 1
hz_fstp:    resd 1
hz_flag:    resb 1
hz_res:     resb 1                       ; a resident program is in hz_code
hz_keep:    resb 1
hz_letb:    resb 1
hz_lcells:  resb 1
alignb 8
hz_lres:    resb 1                       ; both: hz_run goes on where it was
hz_ldone:   resb 1
hz_lfirst:  resb 1
tf_both:    resb 1                       ; moire templeos both
tf_self:    resb 1                       ; moire templeos self
alignb 4
hz_dtmp:    resd 1
alignb 4
alignb 8
hz_end:     resq 1                       ; the end of the words running
hz_work:    resq 1                       ; steps: words and FIRE / WATER turns
hz_maxw:    resd 1
hz_nexp:    resd 1                       ; Export()s lowered so far
hz_ringw:   resd 1                       ; the export ring's producer index
hz_wvis:    resd 1                       ; the visitor whose world line this is
hz_cown:    resd 1                       ; whose cells hz_cells holds (-1: a local run)
hz_xage:    resd 1                       ; slot ages: the newest is the largest
hz_lostw:   resd 1
hz_lost:    resd HZ_NLOST
hz_lostu:   resb HZ_NLOST
hz_cut:     resb 1
alignb 8
hz_pm:      resq 1                       ; PRINT: the value (unsigned), its
hz_pmh:     resq 1                       ;   high half (an F64's), 2^-k,
hz_pk:      resd 1
hz_pe:      resd 1                       ;   power of ten, width, places,
hz_pwid:    resd 1                       ;   aux number, flags, minus sign
hz_pplc:    resd 1
hz_paux:    resd 1
hz_pfl:     resd 1
hz_pneg:    resd 1
hz_pt:      resb 96                      ; its characters, the last first
alignb 4
hx_min:     resd 1
hx_free:    resd 1
hx_nbits:   resd 1
hx_limit:   resd 1
hx_cur:     resd 1
hx_nxte:    resd 1
hx_last:    resd 1
hx_lch:     resd 1
hx_used:    resb 1
alignb 16
HIRES hz_fbuf, 264
HIRES hz_tok_buf, 16 * HZ_NTOK
HIRES hz_syms, 16 * 256
HIRES hz_blk, 16 * 64
HIRES hz_code, 8 * HZ_NWORD
HIRES hz_cells, HZ_CELL * 256
HIRES hz_ring, 256 * HZ_RING
HIRES hz_xcode, HZ_XMAX + 8
HIRES hz_xslot, HZ_NVIS * HZ_XSLOT
HIRES hz_zbuf, 336
HIRES hz_ta, 96
HIRES hz_tb, 96
HIRES hz_tn, 96
HIRES hz_chunks, 8 * 48
HIRES hz_bn, 8 * 36                      ; hz_bq's four 9 x 64-bit numbers
%ifdef HDGL_METAL
HIRES hz_srcbuf, HZ_SRCMAX + 16
HIRES hz_lzcw, 16
HIRES hz_lzcw2, 16
HIRES hz_lzn_n, 16
HIRES hz_lzp, 16
HIRES hz_lzr, 16
HIRES hz_lzE, 16
HIRES hz_lzm, 16
HIRES hz_lpsz, 16
HIRES hz_lscr, 16
HIRES hz_lpg, 16
HIRES hz_lpos, 16
HIRES hz_lsteps, 16
HIRES hz_lwhy, 16
HIRES hz_lhold, 16
HIRES hz_tscms, 16
HIRES hx_base, 2 * 4096
HIRES hx_ch, 4096
HIRES hx_nxt, 2 * 4096
HIRES hx_hash, 2 * 4096
HIRES hx_stk, 4096
%endif
section .text
