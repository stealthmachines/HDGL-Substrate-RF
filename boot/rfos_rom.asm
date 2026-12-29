; LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
; their original licensing. All other files at time of publication of this
; repo remain property of ZCHG.org persuant but not limited to -
; https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
; This repo does not have the authority to usurp its parent licensing, that
; of
; https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
; rfos_rom.asm — rfOS as the machine's own firmware (gate fw0, QEMU first).
;
; This is the first instruction the CPU runs after power-on: the reset vector
; at 0xFFFFFFF0. No BIOS runs before it, none runs beside it. It does the
; jobs the board firmware used to do for rfOS, and only those:
;   * A20 on, the 8259s masked (rfOS is polled; nothing rings)
;   * the RAM map (E820 at 0x500, count at 0x4F8), read from the CMOS bytes
;     the board leaves for the firmware (0x30/0x31, 0x34/0x35)
;   * every PCI function on bus 0 gets its BARs placed and decoding on
;     (what SeaBIOS / a vendor BIOS did): the census rfOS folds into Ω
;     then finds the same devices it finds under a BIOS
;   * the keyboard controller (8042) set as a BIOS leaves it: scan codes
;     translated to set 1 (what runtime64 reads), both ports clocked, no
;     interrupts, the keyboard scanning
;   * COM1 programmed, and the stage2 hand-off bytes rfOS reads
; Plainly: these touches happen before Ω exists (rfOS starts it), so they
; are plain port and memory writes; rfOS's census then folds every device
; the ROM placed into Ω the same way it does under a BIOS.
;   * the display brought up with no VGA BIOS (what a card's option ROM
;     did): the VGA registers every PC display answers, set to 80x25 text,
;     and TempleOS's own font (Kernel/FontStd.HC from the release ISO, by
;     tools/fw/font_from_iso.py) put in the card's plane 2
;   * runtime64 and the payload copied from this ROM into RAM
;   * every interrupt vector answers "no firmware here" (carry set, AH=1),
;     so a stray BIOS call fails plainly instead of jumping to nowhere
; then it drops to real mode and enters runtime64 at 0x8000 exactly as
; stage2 does. runtime64 built with -DRFOS_FIRMWARE skips its INT 13 load.
;
; Plainly, what is NOT here yet: DRAM training. QEMU's RAM works at reset;
; a real board's memory controller has to be trained first (on the H81 that
; is Haswell DDR3). That is the next ground to break and it is the one step
; that would need writing the board's flash chip, so it waits for Josef.
;
; ROM file layout (1 MiB, mapped at 0xFFF00000..0xFFFFFFFF):
;   0x00000  runtime64 (32 KiB)       -> 0x8000
;   0x10000  payload (FW_PAYLOAD B)   -> 0x60000
;   0xFE000  this block (8 KiB), reset vector at 0xFFFF0
; This file assembles only the last 8 KiB; tools/fw/pack_rom.py places the rest.

%ifndef FW_PAYLOAD
%define FW_PAYLOAD 0x38000
%endif
%define ROM_BASE    0xFFF00000
%define RT_SRC      (ROM_BASE + 0x00000)
%define SUB_SRC     (ROM_BASE + 0x10000)
%define SEG_LIN     0xFFFF0000          ; linear base of CS=F000 at reset
%define TRAMP       0x7000              ; low trampoline back to real mode
%define NOFW        0x7E00              ; the "no firmware" interrupt answer
%define MMIO_START  0xC0000000          ; PCI memory window (above QEMU RAM, below MMCONFIG/APICs)
%define IO_START    0xC000              ; PCI I/O window

[bits 16]
[org 0xE000]

start16:
    cli
    cld
    mov  al, 0xFF                       ; both 8259s masked
    out  0x21, al
    out  0xA1, al
    in   al, 0x92                       ; fast A20 on, no reset
    or   al, 2
    and  al, 0xFE
    out  0x92, al
    o32 lgdt [cs:gdtr]
    mov  eax, cr0
    or   al, 1
    mov  cr0, eax
    jmp  dword 0x08:(SEG_LIN + pm32)

[bits 32]
pm32:
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  fs, ax
    mov  gs, ax
    mov  ss, ax
    mov  esp, 0x7BF0

    ; ── low memory clean, then the two images out of the ROM ──
    xor  eax, eax
    mov  edi, 0x400
    mov  ecx, (0x8000 - 0x400) / 4
    rep  stosd
    mov  esi, RT_SRC
    mov  edi, 0x8000
    mov  ecx, 0x8000 / 4
    rep  movsd
    mov  esi, SUB_SRC
    mov  edi, 0x60000
    mov  ecx, FW_PAYLOAD / 4
    rep  movsd

    ; ── interrupt vectors: all 256 -> 0000:NOFW (stc; mov ah,1; retf 2) ──
    mov  dword [NOFW], 0x01B4F9 | (0xCA << 24)   ; F9 stc, B4 01 mov ah,1, CA retf
    mov  word  [NOFW + 4], 2                     ;   imm16 = 2 (drop the flags)
    xor  edi, edi
    mov  ecx, 256
    mov  eax, NOFW                               ; offset NOFW, segment 0
    rep  stosd
    mov  word [0x413], 639                       ; BDA: base memory in KiB

    ; ── RAM map from CMOS ──
    mov  al, 0x35
    out  0x70, al
    in   al, 0x71
    mov  ah, al
    mov  al, 0x34
    out  0x70, al
    in   al, 0x71                                ; ax = 64 KiB units above 16 MiB
    movzx ebx, ax
    test ebx, ebx
    jz   .small
    shl  ebx, 16
    add  ebx, 0x1000000                          ; ebx = top of RAM below 4 GiB
    jmp  .map
.small:
    mov  al, 0x31
    out  0x70, al
    in   al, 0x71
    mov  ah, al
    mov  al, 0x30
    out  0x70, al
    in   al, 0x71
    movzx ebx, ax
    shl  ebx, 10
    add  ebx, 0x100000
.map:
    mov  [ram_top_lin], ebx
    mov  edi, 0x500
    mov  esi, SEG_LIN + e820_fixed
    mov  ecx, 5 * 24 / 4
    rep  movsd
    mov  eax, ebx
    sub  eax, 0x100000
    mov  [0x500 + 3*24 + 8], eax                 ; entry 3: 1 MiB .. top
    mov  word [0x4F8], 5

    ; ── PCI bus 0: place every BAR, decoding + bus master on ──
    mov  ebp, MMIO_START                         ; next memory address
    mov  edi, IO_START                           ; next I/O port
    xor  ebx, ebx                                ; ebx = dev<<11 | fn<<8
.fn:
    mov  eax, ebx
    call cfg_rd
    cmp  ax, 0xFFFF
    je   .next
    mov  eax, ebx
    or   eax, 0x0C
    call cfg_rd
    shr  eax, 16
    test al, 0x7F                                ; header type 0 only
    jnz  .cmd
    mov  esi, 0x10                               ; BAR offset
.bar:
    mov  eax, ebx
    or   eax, esi
    mov  edx, 0xFFFFFFFF
    call cfg_wr
    mov  eax, ebx
    or   eax, esi
    call cfg_rd
    test eax, eax
    jz   .barnext
    test al, 1
    jnz  .io
    mov  ecx, eax                                ; memory BAR
    and  ecx, ~0xF
    neg  ecx                                     ; size
    dec  ecx
    add  ebp, ecx                                ; align up
    not  ecx
    and  ebp, ecx
    not  ecx
    push eax
    mov  eax, ebx
    or   eax, esi
    mov  edx, ebp
    call cfg_wr
    pop  eax
    lea  ebp, [ebp + ecx + 1]
    and  al, 6
    cmp  al, 4                                   ; 64-bit: upper half = 0
    jne  .barnext
    add  esi, 4
    mov  eax, ebx
    or   eax, esi
    xor  edx, edx
    call cfg_wr
    jmp  .barnext
.io:
    mov  ecx, eax
    and  ecx, ~3
    or   ecx, 0xFFFF0000
    neg  ecx
    dec  ecx
    add  edi, ecx
    not  ecx
    and  edi, ecx
    not  ecx
    mov  eax, ebx
    or   eax, esi
    mov  edx, edi
    call cfg_wr
    lea  edi, [edi + ecx + 1]
.barnext:
    add  esi, 4
    cmp  esi, 0x28
    jb   .bar
.cmd:
    mov  eax, ebx
    or   eax, 4
    call cfg_rd
    or   eax, 7                                  ; I/O + memory + bus master
    and  eax, 0xFFFF
    mov  edx, eax
    mov  eax, ebx
    or   eax, 4
    call cfg_wr
.next:
    add  ebx, 0x100
    cmp  ebx, 0x10000
    jb   .fn
    mov  [0x4F0], ebp                            ; where the windows ended
    mov  [0x4F4], edi

    call vga_text                                ; the display, no VGA BIOS
    call kbc_init                                ; the keyboard as rfOS reads it
    mov  al, 0x34                                ; the timer as a BIOS leaves it: PIT
    out  0x43, al                                ;   channel 0, rate generator, count
    xor  eax, eax                                ;   65536 (18.2 Hz). rfOS's own delays
    out  0x40, al                                ;   and the faces' clock read this
    out  0x40, al                                ;   channel counting down

    ; ── COM1 38400 8N1, FIFO on (stage2's own settings) ──
    mov  dx, 0x3FB
    mov  al, 0x80
    out  dx, al
    mov  dx, 0x3F8
    mov  al, 12
    out  dx, al
    mov  dx, 0x3F9
    xor  al, al
    out  dx, al
    mov  dx, 0x3FB
    mov  al, 3
    out  dx, al
    mov  dx, 0x3FA
    mov  al, 0xC7
    out  dx, al
    mov  esi, SEG_LIN + banner
.ban:
    lodsb
    test al, al
    jz   .band
    mov  ah, al
    mov  dx, 0x3FD
.thr:
    in   al, dx
    test al, 0x20
    jz   .thr
    mov  dx, 0x3F8
    mov  al, ah
    out  dx, al
    jmp  .ban
.band:

    ; ── a 64-bit CPU? rfOS runs in long mode. On any older x86 (no CPUID,
    ;    or CPUID without long mode) say so plainly, on the screen and COM1,
    ;    and wait: nothing is written anywhere, the machine just stops here.
    pushfd
    pop  eax
    mov  ecx, eax
    xor  eax, 1 << 21                            ; the ID flag: CPUID exists?
    push eax
    popfd
    pushfd
    pop  eax
    push ecx
    popfd
    xor  eax, ecx
    test eax, 1 << 21
    jz   .no64
    mov  eax, 0x80000000
    cpuid
    cmp  eax, 0x80000001
    jb   .no64
    mov  eax, 0x80000001
    cpuid
    test edx, 1 << 29                            ; LM
    jnz  .lm
.no64:
    mov  esi, SEG_LIN + no64_msg
    mov  edi, 0xB8000 + 160 * 2
.nm:lodsb
    test al, al
    jz   .nmd
    mov  ah, 0x0A                                ; green on black
    mov  [edi], ax
    add  edi, 2
    mov  bl, al
    mov  dx, 0x3FD
.nt:in   al, dx
    test al, 0x20
    jz   .nt
    mov  dx, 0x3F8
    mov  al, bl
    out  dx, al
    jmp  .nm
.nmd:
    cli
    hlt
    jmp  .nmd
.lm:
    ; ── stage2's hand-off bytes ──
    mov  word [0x7FEC], 0x3F8                    ; COM base
    mov  byte [0x7FD7], 0x80                     ; boot drive (no BIOS disks: st_io finds them)
    mov  word [0x7FF0], 0xA000
    mov  word [0x7FF2], 0
    mov  word [0x7FEE], 0x8000
    mov  byte [0x7BF9], 1                        ; payload is in place
    mov  dword [0x7BFC], 'RFFW'                  ; marker: started from rfOS firmware (no BIOS)

    ; ── back to real mode through a low trampoline, then runtime64 ──
    mov  esi, SEG_LIN + tramp16
    mov  edi, TRAMP
    mov  ecx, tramp16_end - tramp16
    rep  movsb
    jmp  0x18:TRAMP

; cfg_rd: eax = bus0 address (dev<<11|fn<<8|reg) -> eax = dword
cfg_rd:
    push edx
    or   eax, 0x80000000
    mov  dx, 0xCF8
    out  dx, eax
    mov  dx, 0xCFC
    in   eax, dx
    pop  edx
    ret
; cfg_wr: eax = address, edx = value
cfg_wr:
    push eax
    push edx
    or   eax, 0x80000000
    push edx
    mov  dx, 0xCF8
    out  dx, eax
    pop  eax
    mov  dx, 0xCFC
    out  dx, eax
    pop  edx
    pop  eax
    ret

; ── the keyboard controller with no BIOS ───────────────────────────────────
; kbc_init: the 8042's configuration byte read, translation (set 2 -> set 1)
; on, both ports' clocks on, both interrupts off; the keyboard told to scan.
; Every wait is bounded, so a board without an 8042 doesn't stop here.
kbc_init:
    mov  al, 0xAD                                ; keyboard port off while set
    call kbc_cmd
    mov  al, 0xA7                                ; aux port off
    call kbc_cmd
    call kbc_flush
    mov  al, 0x20                                ; read the configuration byte
    call kbc_cmd
    call kbc_rd
    jc   .x
    and  al, ~0x33                               ; IRQs off, both clocks on
    or   al, 0x44                                ; translation on, system flag
    mov  ah, al
    mov  al, 0x60                                ; write it back
    call kbc_cmd
    mov  al, ah
    call kbc_wr
    mov  al, 0xAE                                ; keyboard port on
    call kbc_cmd
    mov  al, 0xA8                                ; aux port on
    call kbc_cmd
    mov  al, 0xF4                                ; the keyboard: scan
    call kbc_wr
    call kbc_rd                                  ; its 0xFA
    call kbc_flush
.x: ret
kbc_wait_in:                                     ; input buffer empty, or give up
    push ecx
    mov  ecx, 0x100000
.l: in   al, 0x64
    test al, 2
    jz   .o
    dec  ecx
    jnz  .l
.o: pop  ecx
    ret
kbc_cmd:                                         ; al = controller command
    push eax
    call kbc_wait_in
    pop  eax
    out  0x64, al
    ret
kbc_wr:                                          ; al = data byte
    push eax
    call kbc_wait_in
    pop  eax
    out  0x60, al
    ret
kbc_rd:                                          ; -> al, CF = 1 when nothing came
    push ecx
    mov  ecx, 0x100000
.l: in   al, 0x64
    test al, 1
    jnz  .r
    dec  ecx
    jnz  .l
    pop  ecx
    stc
    ret
.r: in   al, 0x60
    pop  ecx
    clc
    ret
kbc_flush:
    push ecx
    mov  ecx, 64
.l: in   al, 0x64
    test al, 1
    jz   .x
    in   al, 0x60
    dec  ecx
    jnz  .l
.x: pop  ecx
    ret

; ── the display with no VGA BIOS ────────────────────────────────────────────
; vga_text: 80x25 text, 16 colours, TempleOS's 8x8 font with each row shown
; twice (8x16 cells), the screen cleared. Register values are the standard
; text mode's (the same table picture.asm puts back, pi_m03).
vga_text:
    mov  esi, SEG_LIN + vga_m03
    mov  dx, 0x3C2
    lodsb
    out  dx, al
    xor  ecx, ecx                                ; sequencer
.s: mov  dx, 0x3C4
    mov  al, cl
    out  dx, al
    inc  dx
    lodsb
    out  dx, al
    inc  ecx
    cmp  ecx, 5
    jb   .s
    mov  dx, 0x3D4                               ; CRT registers unlocked
    mov  al, 0x11
    out  dx, al
    inc  dx
    in   al, dx
    and  al, 0x7F
    out  dx, al
    xor  ecx, ecx
.c: mov  dx, 0x3D4
    mov  al, cl
    out  dx, al
    inc  dx
    lodsb
    out  dx, al
    inc  ecx
    cmp  ecx, 25
    jb   .c
    xor  ecx, ecx                                ; graphics controller
.g: mov  dx, 0x3CE
    mov  al, cl
    out  dx, al
    inc  dx
    lodsb
    out  dx, al
    inc  ecx
    cmp  ecx, 9
    jb   .g
    xor  ecx, ecx                                ; attribute controller
.a: mov  dx, 0x3DA
    in   al, dx
    mov  dx, 0x3C0
    mov  al, cl
    out  dx, al
    lodsb
    out  dx, al
    inc  ecx
    cmp  ecx, 21
    jb   .a
    ; the font into plane 2: plane 2 alone, linear, at 0xA0000
    mov  esi, SEG_LIN + vga_p2on
    call vga_pairs
    mov  esi, SEG_LIN + fw_font
    mov  edi, 0xA0000
    mov  ecx, 256
.fc:push ecx
    mov  ecx, 8
.fr:lodsb
    mov  ah, al                                  ; TempleOS: bit 0 = left dot;
    xor  al, al                                  ;   the card: bit 7 = left dot
    mov  ebx, 8
.rv:shr  ah, 1
    rcl  al, 1
    dec  ebx
    jnz  .rv
    mov  [edi], al
    mov  [edi + 1], al
    add  edi, 2
    dec  ecx
    jnz  .fr
    add  edi, 16                                 ; 32-byte cells
    pop  ecx
    dec  ecx
    jnz  .fc
    mov  esi, SEG_LIN + vga_p2off
    call vga_pairs
    ; the colour table: the 16 the attribute palette points at
    xor  ecx, ecx
.d: movzx eax, byte [SEG_LIN + vga_m03 + 1 + 5 + 25 + 9 + ecx]
    mov  dx, 0x3C8
    out  dx, al
    inc  dx
    mov  al, [SEG_LIN + vga_ega + ecx*4]
    out  dx, al
    mov  al, [SEG_LIN + vga_ega + ecx*4 + 1]
    out  dx, al
    mov  al, [SEG_LIN + vga_ega + ecx*4 + 2]
    out  dx, al
    inc  ecx
    cmp  ecx, 16
    jb   .d
    mov  edi, 0xB8000                            ; the screen clear
    mov  eax, 0x07200720
    mov  ecx, 80 * 25 / 2
    rep  stosd
    mov  dx, 0x3DA                               ; the picture on
    in   al, dx
    mov  dx, 0x3C0
    mov  al, 0x20
    out  dx, al
    ret
; vga_pairs: esi = (port low byte 0xC4/0xCE, index, value) triples, 0 ends
vga_pairs:
    lodsb
    test al, al
    jz   .x
    movzx edx, al
    or   dx, 0x300
    lodsb
    out  dx, al
    inc  dx
    lodsb
    out  dx, al
    jmp  vga_pairs
.x: ret

vga_m03: db 0x67, 0x03,0x00,0x03,0x00,0x02
         db 0x5F,0x4F,0x50,0x82,0x55,0x81,0xBF,0x1F,0x00,0x4F,0x0D,0x0E,0x00,0x00,0x00,0x50
         db 0x9C,0x0E,0x8F,0x28,0x1F,0x96,0xB9,0xA3,0xFF
         db 0x00,0x00,0x00,0x00,0x00,0x10,0x0E,0x00,0xFF
         db 0x00,0x01,0x02,0x03,0x04,0x05,0x14,0x07,0x38,0x39,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F
         db 0x0C,0x00,0x0F,0x08,0x00
vga_p2on:  db 0xC4,2,0x04, 0xC4,4,0x07, 0xCE,4,0x02, 0xCE,5,0x00, 0xCE,6,0x04, 0
vga_p2off: db 0xC4,2,0x03, 0xC4,4,0x02, 0xCE,4,0x00, 0xCE,5,0x10, 0xCE,6,0x0E, 0
vga_ega:                                         ; the 16 text colours, 6-bit
    db 0,0,0,0,     0,0,42,0,   0,42,0,0,   0,42,42,0
    db 42,0,0,0,    42,0,42,0,  42,21,0,0,  42,42,42,0
    db 21,21,21,0,  21,21,63,0, 21,63,21,0, 21,63,63,0
    db 63,21,21,0,  63,21,63,0, 63,63,21,0, 63,63,63,0
%include "fw_font.inc"

[bits 16]
tramp16:                                         ; runs at TRAMP, 16-bit PM, base 0
    mov  ax, 0x20
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  fs, ax
    mov  gs, ax
    mov  eax, cr0
    and  al, 0xFE
    mov  cr0, eax
    jmp  0x0000:(TRAMP + (.rm - tramp16))
.rm:
    xor  ax, ax
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  fs, ax
    mov  gs, ax
    mov  sp, 0x7BF0
    mov  dl, 0x80
    jmp  0x0000:0x8000
tramp16_end:

align 8
gdt:
    dq 0
    dq 0x00CF9A000000FFFF                        ; 0x08 code32 flat
    dq 0x00CF92000000FFFF                        ; 0x10 data32 flat
    dq 0x00009A000000FFFF                        ; 0x18 code16 base 0
    dq 0x000092000000FFFF                        ; 0x20 data16 base 0
gdt_end:
gdtr:
    dw gdt_end - gdt - 1
    dd SEG_LIN + gdt

align 8
e820_fixed:                                      ; base, length, type, ext
    dq 0x00000000, 0x0009FC00
    dd 1, 1
    dq 0x0009FC00, 0x00000400
    dd 2, 1
    dq 0x000E0000, 0x00020000
    dd 2, 1
    dq 0x00100000, 0                             ; length filled in
    dd 1, 1
    dq ROM_BASE,   0x00100000
    dd 2, 1
ram_top_lin equ 0x4EC                            ; scratch in the BDA's free tail

no64_msg db 'rfOS needs a 64-bit x86 CPU (long mode). This one has none: stopped, nothing written.',0
banner db 13,10,'rfOS firmware: reset vector -> RAM map, PCI placed, no BIOS',13,10,0

    times 0x1FF0 - ($ - $$) db 0xF4
reset_vector:                                    ; 0xFFFFFFF0
    jmp  start16
    times 0x2000 - ($ - $$) db 0xF4
