; LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
; their original licensing. All other files at time of publication of this
; repo remain property of ZCHG.org persuant but not limited to -
; https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
; This repo does not have the authority to usurp its parent licensing, that
; of
; https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
; rfos_uefi.asm — the UEFI door: rfOS from any UEFI firmware (fw1).
;
; A PE32+ EFI application, written here by hand (no library, no linker).
; The firmware starts it like any boot program (EFI\BOOT\BOOTX64.EFI). It
; carries rfos_uefi.rom: rfos.rom built with -DRFOS_UEFI (the screen drawn in
; the framebuffer; every other byte as the reset-vector door's), and
; hands that ROM's runtime and payload to rfOS the way the ROM does: the
; same 'RFFW' word at 0x7BFC (no BIOS under us: AHCI serves every disk),
; the same hand-off bytes, the same entry at 0x8000 in 32-bit protected mode
; (fw0.1: no vectors, no real mode). The ROM's Ω pair at 0x4C0 starts at
; (0, 1), as the ROM's does from reset, when UEFI has gone; from there every port touch of
; the door is one step of it, as every touch of the ROM is.
;
; What it takes from the firmware, and only this, as the machine reports it:
;   * the memory map (GetMemoryMap), turned into the E820 map at 0x500 that
;     rfOS reads (T_E820, ft_map, tf_himap); no fixed table
;   * the framebuffer (Graphics Output): its base, size, width, height,
;     pixels per row and pixel layout, left at 0x36604000 for rfOS's screen
;     (boot/fb_screen.asm), which draws its 80x25 cells there in TempleOS's
;     font. The firmware's mode is kept as it is.
; Then ExitBootServices: from there on nothing of UEFI runs, and rfOS owns
; the machine. Nothing is written to any disk or flash chip by this door.
;
; Do no harm: before it leaves UEFI it checks that every address rfOS will
; write (0 .. 0xA0000 and 0x36600000 .. 0x36610000) is RAM the firmware
; calls free (conventional, boot services, loader), and that this image
; itself sits outside them. If not, it says so and goes back to the
; firmware's boot menu, nothing written.
;
; Memory it leaves (0x36600000, 64 KB, free in rfOS's layout):
;   0x36600000  page table for the first 2 MB (fb_screen splits it)
;   0x36602000  the last cells drawn (fb_screen)
;   0x36603000  TempleOS's 8x8 font, 256 x 8 bytes
;   0x36604000  'RFUEGOP1', framebuffer base, width, height, pixels per row,
;               pixel format, the four masks, size
;   0x36605000  page directories for the framebuffer (fb_screen)
;   0x36608000  the text pages 0xB8000 .. 0xBFFFF, in RAM (fb_screen)
; and 'UE' at 0x7BFA: this boot came through the UEFI door.

%ifndef FW_PAYLOAD
%define FW_PAYLOAD 0x38000
%endif
%define SCR_BASE   0x36600000
%define SCR_FONT   (SCR_BASE + 0x3000)
%define SCR_FBI    (SCR_BASE + 0x4000)
%define SCR_END    (SCR_BASE + 0x10000)
%define TRAMP      0x7000
%define GDT_LOW    0x7E40
%define MAPMAX     0x8000              ; bytes for the firmware's memory map

BITS 64
ORG 0

; DOUT port, reg / DIN reg, port: the touch, then one step of the ROM's own Ω
; (boot/rfos_rom.asm's ROUT/RIN, the same pair at 0x4C0/0x4C8, the same count
; at 0x4D0, the same key). The pair starts at (0, 1) when UEFI has gone: every
; touch from there on is a step. Keeps every register and the flags.
%macro D_STEP 2
    pushfq
    push rax
    push rcx
  %ifidni %1, dx
    movzx ecx, dx
  %else
    mov  ecx, %1
  %endif
  %ifidni %2, al
    movzx eax, al
  %elifidni %2, ax
    movzx eax, ax
  %endif
    call d_Tport
    pop  rcx
    pop  rax
    popfq
%endmacro
%macro DOUT 2
    out  %1, %2
    D_STEP %1, %2
%endmacro
%macro DIN 2
    in   %1, %2
    D_STEP %2, %1
%endmacro

; ── headers (file offset = RVA: both alignments 0x1000) ─────────────────────
mz:
    dw 0x5A4D
    times 0x3C - ($ - mz) db 0
    dd pe - mz
pe:
    dd 0x00004550
    dw 0x8664                          ; AMD64
    dw 1                               ; one section
    dd 0, 0, 0
    dw opt_end - opt                   ; size of optional header
    dw 0x0022                          ; executable, large addresses
opt:
    dw 0x020B                          ; PE32+
    db 0, 0
    dd img_end - text                  ; SizeOfCode
    dd 0, 0
    dd efi_main                        ; AddressOfEntryPoint
    dd text                            ; BaseOfCode
    dq 0x400000                        ; ImageBase (position independent code)
    dd 0x1000, 0x1000                  ; SectionAlignment, FileAlignment
    dw 0, 0, 0, 0, 0, 0
    dd 0
    dd img_end                         ; SizeOfImage
    dd text                            ; SizeOfHeaders
    dd 0                               ; CheckSum
    dw 10                              ; Subsystem: EFI application
    dw 0                               ; DllCharacteristics
    dq 0x10000, 0x10000, 0, 0          ; stack and heap
    dd 0
    dd 16                              ; NumberOfRvaAndSizes
    times 16 dq 0                      ; no imports, no relocations needed
opt_end:
    db '.text', 0, 0, 0
    dd img_end - text                  ; VirtualSize
    dd text                            ; VirtualAddress
    dd img_end - text                  ; SizeOfRawData
    dd text                            ; PointerToRawData
    dd 0, 0
    dw 0, 0
    dd 0xE0000060                      ; code, data, execute, read, write
    times 0x1000 - ($ - mz) db 0

text:
; ── UEFI calls (MS x64: rcx, rdx, r8, r9, then [rsp+32]) ───────────────────
efi_main:
    push rbx
    push rbp
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 0x48                     ; shadow space + a fifth argument, aligned
    mov  [rel img_h], rcx
    mov  [rel sys_t], rdx
    mov  rax, [rdx + 0x60]
    mov  [rel boot_s], rax

    lea  rdx, [rel m_hello]
    call say

    ; ── the framebuffer, as the machine reports it ──
    mov  rax, [rel boot_s]
    lea  rcx, [rel gop_guid]
    xor  edx, edx
    lea  r8, [rel gop]
    call [rax + 0x140]                 ; LocateProtocol
    test rax, rax
    jnz  .no_gop
    mov  rbx, [rel gop]
    mov  rbx, [rbx + 0x18]             ; Mode
    mov  rax, [rbx + 0x18]
    mov  [rel fb_base], rax
    mov  rax, [rbx + 0x20]
    mov  [rel fb_size], rax
    mov  rsi, [rbx + 8]                ; Info
    mov  eax, [rsi + 4]
    mov  [rel fb_w], eax
    mov  eax, [rsi + 8]
    mov  [rel fb_h], eax
    mov  eax, [rsi + 0x0C]
    mov  [rel fb_fmt], eax
    mov  eax, [rsi + 0x10]
    mov  [rel fb_mr], eax
    mov  eax, [rsi + 0x14]
    mov  [rel fb_mg], eax
    mov  eax, [rsi + 0x18]
    mov  [rel fb_mb], eax
    mov  eax, [rsi + 0x1C]
    mov  [rel fb_mx], eax
    mov  eax, [rsi + 0x20]
    mov  [rel fb_pps], eax
    cmp  dword [rel fb_fmt], 3         ; Blt only: no framebuffer to draw in
    jae  .no_gop
    cmp  dword [rel fb_w], 640
    jb   .small
    cmp  dword [rel fb_h], 400
    jb   .small

    ; ── the memory map: every address rfOS writes must be free RAM ──
    call get_map
    test rax, rax
    jnz  .no_map
    call to_e820                       ; into e820_tmp, sorted, joined
    mov  rax, 0
    mov  rdx, 0xA0000
    call is_ram
    jc   .busy
    mov  rax, SCR_BASE
    mov  rdx, SCR_END
    call is_ram
    jc   .busy
    lea  rax, [rel mz]                 ; and this image outside them
    lea  rdx, [rel img_end]
    cmp  rax, 0xA0000
    jb   .busy
    mov  rcx, 0x100000000              ; below 4 GB: its own page tables map 0..4 GB
    cmp  rdx, rcx
    ja   .busy
    cmp  rdx, SCR_BASE
    jbe  .placed
    cmp  rax, SCR_END
    jb   .busy
.placed:
    lea  rdx, [rel m_go]
    call say

    ; ── out of UEFI: a fresh map, then ExitBootServices (twice if the map moved) ──
    mov  r15d, 2
.exit:
    call get_map
    test rax, rax
    jnz  .no_map
    mov  rax, [rel boot_s]
    mov  rcx, [rel img_h]
    mov  rdx, [rel map_key]
    call [rax + 0xE8]                  ; ExitBootServices
    test rax, rax
    jz   .out
    dec  r15d
    jnz  .exit
    lea  rdx, [rel m_exit]
    call say
    jmp  .back

.no_gop:
    lea  rdx, [rel m_nogop]
    call say
    jmp  .back
.small:
    lea  rdx, [rel m_small]
    call say
    jmp  .back
.no_map:
    lea  rdx, [rel m_nomap]
    call say
    jmp  .back
.busy:
    lea  rdx, [rel m_busy]
    call say
.back:
    mov  rax, [rel boot_s]             ; a few seconds to read it, then back
    mov  ecx, 5000000
    call [rax + 0xF8]                  ; Stall
    mov  rax, 0x800000000000000E       ; EFI_NOT_FOUND: the firmware boots on
    add  rsp, 0x48
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rdi
    pop  rsi
    pop  rbp
    pop  rbx
    ret

; ── from here the machine is ours: no UEFI call again ──────────────────────
.out:
    cli
    lea  rsp, [rel stack_top]
    call to_e820                       ; the final map
    ; this door's own identity map of 0..4 GB (2 MB pages): the firmware's
    ; tables may leave page 0 out (its null-pointer guard)
    lea  rdi, [rel pt_pd]
    mov  eax, 0x83                     ; P | RW | PS
    mov  ecx, 4 * 512
.pdf:
    mov  [rdi], rax
    add  rax, 0x200000
    add  rdi, 8
    dec  ecx
    jnz  .pdf
    lea  rdi, [rel pt_pdpt]
    lea  rax, [rel pt_pd]
    or   rax, 3
    mov  ecx, 4
.pdpf:
    mov  [rdi], rax
    add  rax, 0x1000
    add  rdi, 8
    dec  ecx
    jnz  .pdpf
    lea  rax, [rel pt_pdpt]
    or   rax, 3
    mov  [rel pt_pml4], rax
    lea  rax, [rel pt_pml4]
    mov  cr3, rax

    ; low memory clean (the IVT, the BDA's tail, the hand-off area), as the ROM does
    xor  eax, eax
    xor  edi, edi
    mov  ecx, 0x8000 / 4
    rep  stosd
    mov  qword [0x4C8], 1              ; the ROM's Ω pair from (0, 1), as from reset
    ; runtime and payload, out of the carried ROM
    lea  rsi, [rel rom + 0x00000]
    mov  edi, 0x8000
    mov  ecx, 0x8000 / 8
    rep  movsq
    lea  rsi, [rel rom + 0x10000]
    mov  edi, 0x60000
    mov  ecx, FW_PAYLOAD / 8
    rep  movsq
    ; the E820 map rfOS reads: 0x500, the count in the word at 0x4F8
    lea  rsi, [rel e820_tmp]
    mov  edi, 0x500
    mov  ecx, [rel e820_n]
    mov  [0x4F8], cx
    imul ecx, ecx, 24 / 8
    rep  movsq

    ; the screen's block: cleared, the font, the framebuffer as reported
    mov  edi, SCR_BASE
    xor  eax, eax
    mov  ecx, 0x10000 / 8
    rep  stosq
    lea  rsi, [rel fw_font]
    mov  edi, SCR_FONT
    mov  ecx, 2048 / 8
    rep  movsq
    mov  edi, SCR_FBI
    mov  rax, 'RFUEGOP1'
    mov  [rdi], rax
    mov  rax, [rel fb_base]
    mov  [rdi + 8], rax
    mov  eax, [rel fb_w]
    mov  [rdi + 16], eax
    mov  eax, [rel fb_h]
    mov  [rdi + 20], eax
    mov  eax, [rel fb_pps]
    mov  [rdi + 24], eax
    mov  eax, [rel fb_fmt]
    mov  [rdi + 28], eax
    mov  eax, [rel fb_mr]
    mov  [rdi + 32], eax
    mov  eax, [rel fb_mg]
    mov  [rdi + 36], eax
    mov  eax, [rel fb_mb]
    mov  [rdi + 40], eax
    mov  eax, [rel fb_mx]
    mov  [rdi + 44], eax
    mov  rax, [rel fb_size]
    mov  [rdi + 48], rax

    ; COM1 38400 8N1 with its FIFO (the ROM's and stage2's own settings)
    mov  dx, 0x3FB
    mov  al, 0x80
    DOUT dx, al
    mov  dx, 0x3F8
    mov  al, 12
    DOUT dx, al
    mov  dx, 0x3F9
    xor  al, al
    DOUT dx, al
    mov  dx, 0x3FB
    mov  al, 3
    DOUT dx, al
    mov  dx, 0x3FA
    mov  al, 0xC7
    DOUT dx, al
    lea  rsi, [rel banner]
    call com_puts
    ; both 8259s masked; PIT channel 0 counting (rfOS's delays and the faces' clock read it)
    mov  al, 0xFF
    DOUT 0x21, al
    DOUT 0xA1, al
    mov  al, 0x34
    DOUT 0x43, al
    xor  al, al
    DOUT 0x40, al
    DOUT 0x40, al
    call kbc_init

    lea  rsi, [rel touch_msg]          ; how many touches since UEFI left, as the ROM says it
    call com_puts
    mov  eax, [0x4D0]
    call com_dec
    lea  rsi, [rel touch_msg2]
    call com_puts
    ; the hand-off bytes rfOS reads (the ROM's, plus this door's 'UE')
    mov  word [0x7FEC], 0x3F8
    mov  byte [0x7FD7], 0x80
    mov  word [0x7FF0], 0xA000
    mov  word [0x7FF2], 0
    mov  word [0x7FEE], 0x8000
    mov  byte [0x7BF9], 1
    mov  word [0x7BFA], 'UE'
    mov  dword [0x7BFC], 'RFFW'

    ; ── into runtime64 at 0x8000 in 32-bit protected mode, as the fw0.1 ROM enters it ──
    lea  rsi, [rel gdt]
    mov  edi, GDT_LOW
    mov  ecx, (gdt_end - gdt) / 8
    rep  movsq
    mov  word [GDT_LOW - 16], gdt_end - gdt - 1
    mov  qword [GDT_LOW - 14], GDT_LOW
    lea  rsi, [rel tramp]
    mov  edi, TRAMP
    mov  ecx, tramp_end - tramp
    rep  movsb
    mov  rax, cr4
    btr  rax, 17                       ; PCIDE off (paging is about to go)
    mov  cr4, rax
    lgdt [GDT_LOW - 16]
    push 0x08
    mov  eax, TRAMP
    push rax
    retfq                              ; 32-bit code, still paged, identity

; ── helpers before ExitBootServices ────────────────────────────────────────
say:                                   ; rdx = UTF-16 text
    sub  rsp, 0x28
    mov  rcx, [rel sys_t]
    mov  rcx, [rcx + 0x40]             ; ConOut
    call [rcx + 8]                     ; OutputString
    add  rsp, 0x28
    ret

get_map:                               ; -> rax = status
    sub  rsp, 0x38
    mov  qword [rel map_size], MAPMAX
    lea  rcx, [rel map_size]
    lea  rdx, [rel map_buf]
    lea  r8, [rel map_key]
    lea  r9, [rel desc_size]
    lea  rax, [rel desc_ver]
    mov  [rsp + 32], rax
    mov  rax, [rel boot_s]
    call [rax + 0x38]                  ; GetMemoryMap
    add  rsp, 0x38
    ret

; to_e820: the firmware's map -> e820_tmp (base, length, type, 1), sorted by
; base, neighbours of one type joined; free memory (conventional, boot
; services, loader) is type 1, ACPI tables 3, ACPI NVS 4, the rest 2.
to_e820:
    push rbx
    xor  r10d, r10d                    ; entries out
    lea  rsi, [rel map_buf]
    mov  rcx, [rel map_size]
    mov  r11, [rel desc_size]
    test r11, r11
    jz   .done
.d: cmp  rcx, r11
    jb   .sort
    mov  eax, [rsi]                    ; Type
    mov  ebx, 2
    cmp  eax, 7
    ja   .ty
    cmp  eax, 5                        ; runtime services code/data stay reserved
    je   .ty
    cmp  eax, 6
    je   .ty
    test eax, eax                      ; reserved
    jz   .ty
    mov  ebx, 1                        ; 1..4, 7: free once UEFI has gone
.ty:
    cmp  eax, 9
    jne  .t10
    mov  ebx, 3
.t10:
    cmp  eax, 10
    jne  .tput
    mov  ebx, 4
.tput:
    cmp  r10d, E820_MAX
    jae  .next
    imul edi, r10d, 24
    lea  rdx, [rel e820_tmp]
    add  rdi, rdx
    mov  rax, [rsi + 8]                ; PhysicalStart
    mov  [rdi], rax
    mov  rax, [rsi + 24]               ; NumberOfPages
    shl  rax, 12
    mov  [rdi + 8], rax
    mov  [rdi + 16], ebx
    mov  dword [rdi + 20], 1
    inc  r10d
.next:
    add  rsi, r11
    sub  rcx, r11
    jmp  .d
.sort:                                 ; insertion sort by base
    mov  r8d, 1
.so:
    cmp  r8d, r10d
    jae  .join
    mov  r9d, r8d
.si:
    test r9d, r9d
    jz   .sn
    imul edi, r9d, 24
    lea  rdx, [rel e820_tmp]
    add  rdi, rdx
    mov  rax, [rdi - 24]
    cmp  rax, [rdi]
    jbe  .sn
    mov  ecx, 3                        ; swap the two 24-byte entries
.sw:
    mov  rax, [rdi - 24]
    xchg rax, [rdi]
    mov  [rdi - 24], rax
    add  rdi, 8
    dec  ecx
    jnz  .sw
    dec  r9d
    jmp  .si
.sn:
    inc  r8d
    jmp  .so
.join:                                 ; neighbours of one type, touching: one entry
    lea  rsi, [rel e820_tmp]
    xor  r8d, r8d                      ; read
    xor  r9d, r9d                      ; written
.j: cmp  r8d, r10d
    jae  .jd
    imul eax, r8d, 24
    lea  rbx, [rsi + rax]
    test r9d, r9d
    jz   .jnew
    imul eax, r9d, 24
    lea  rdi, [rsi + rax - 24]
    mov  eax, [rbx + 16]
    cmp  eax, [rdi + 16]
    jne  .jnew
    mov  rax, [rdi]
    add  rax, [rdi + 8]
    cmp  rax, [rbx]
    jne  .jnew
    mov  rax, [rbx + 8]
    add  [rdi + 8], rax
    jmp  .jn
.jnew:
    cmp  r9d, 32                       ; rfOS reads at most 32 entries
    jae  .jn
    imul eax, r9d, 24
    lea  rdi, [rsi + rax]
    mov  rax, [rbx]
    mov  [rdi], rax
    mov  rax, [rbx + 8]
    mov  [rdi + 8], rax
    mov  rax, [rbx + 16]
    mov  [rdi + 16], rax
    inc  r9d
.jn:
    inc  r8d
    jmp  .j
.jd:
    mov  r10d, r9d
.done:
    mov  [rel e820_n], r10d
    pop  rbx
    ret

; is_ram: [rax, rdx) inside one type-1 entry of e820_tmp? CF = 1 if not
is_ram:
    push rcx
    push rsi
    lea  rsi, [rel e820_tmp]
    mov  ecx, [rel e820_n]
.l: test ecx, ecx
    jz   .no
    cmp  dword [rsi + 16], 1
    jne  .n
    cmp  rax, [rsi]
    jb   .n
    mov  r8, [rsi]
    add  r8, [rsi + 8]
    cmp  rdx, r8
    ja   .n
    clc
    jmp  .x
.n: add  rsi, 24
    dec  ecx
    jmp  .l
.no:
    stc
.x: pop  rsi
    pop  rcx
    ret

; ── after ExitBootServices ─────────────────────────────────────────────────
; d_T: one step of the ROM's Ω (rom_T): rax = value, rcx = key.
;   a <- a + b + value + key, b <- a. Keeps every register.
d_T:
    push rbx
    push rdx
    mov  rdx, [0x4C0]
    mov  rbx, rdx
    add  rbx, [0x4C8]
    add  rbx, rax
    add  rbx, rcx
    mov  [0x4C8], rdx
    mov  [0x4C0], rbx
    inc  dword [0x4D0]
    pop  rdx
    pop  rbx
    ret
d_Tport:                               ; rcx = port, rax = value (key: HWK_PORT)
    push rcx
    bts  rcx, 40
    call d_T
    pop  rcx
    ret
; com_dec: eax as decimal on COM1 (each byte a touch)
com_dec:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    lea  rsi, [rel decbuf + 11]
    mov  byte [rsi], 0
    mov  ebx, 10
.d: xor  edx, edx
    div  ebx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test eax, eax
    jnz  .d
    call com_puts
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret
com_puts:                              ; rsi = text
    lodsb
    test al, al
    jz   .x
    mov  ah, al
    mov  dx, 0x3FD
    mov  ecx, 0x100000
.w: DIN al, dx
    test al, 0x20
    jnz  .s
    dec  ecx
    jnz  .w
.s: mov  dx, 0x3F8
    mov  al, ah
    DOUT dx, al
    jmp  com_puts
.x: ret

; the 8042 as the ROM sets it (translation on, both clocks, no IRQs, scanning);
; every wait bounded, so a machine without one goes straight on.
kbc_init:
    mov  al, 0xAD
    call kbc_cmd
    mov  al, 0xA7
    call kbc_cmd
    call kbc_flush
    mov  al, 0x20
    call kbc_cmd
    call kbc_rd
    jc   .x
    and  al, ~0x33
    or   al, 0x44
    mov  bl, al
    mov  al, 0x60
    call kbc_cmd
    mov  al, bl
    call kbc_wr
    mov  al, 0xAE
    call kbc_cmd
    mov  al, 0xA8
    call kbc_cmd
    mov  al, 0xF4
    call kbc_wr
    call kbc_rd
    call kbc_flush
.x: ret
kbc_wait_in:
    mov  ecx, 0x100000
.l: DIN al, 0x64
    test al, 2
    jz   .o
    dec  ecx
    jnz  .l
.o: ret
kbc_cmd:
    mov  ah, al
    call kbc_wait_in
    mov  al, ah
    DOUT 0x64, al
    ret
kbc_wr:
    mov  ah, al
    call kbc_wait_in
    mov  al, ah
    DOUT 0x60, al
    ret
kbc_rd:
    mov  ecx, 0x100000
.l: DIN al, 0x64
    test al, 1
    jnz  .r
    dec  ecx
    jnz  .l
    stc
    ret
.r: DIN al, 0x60
    clc
    ret
kbc_flush:
    mov  ecx, 64
.l: DIN al, 0x64
    test al, 1
    jz   .x
    DIN al, 0x60
    dec  ecx
    jnz  .l
.x: ret

; ── the trampoline, copied to TRAMP: 32-bit, paging off, long mode off,
;    then runtime64 at 0x8000 in protected mode (fw0.1: no real mode) ──
BITS 32
tramp:
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  fs, ax
    mov  gs, ax
    mov  ss, ax
    mov  esp, 0x7BF0
    mov  eax, cr0
    btr  eax, 31                       ; paging off: identity, so we run on
    mov  cr0, eax
    mov  ecx, 0xC0000080
    rdmsr
    btr  eax, 8                        ; EFER.LME off
    wrmsr
    xor  eax, eax
    mov  cr4, eax                      ; as at reset
    mov  cr3, eax
    jmp  0x08:0x8000
tramp_end:
BITS 64

align 8
gdt:
    dq 0
    dq 0x00CF9A000000FFFF              ; 0x08 code32 flat
    dq 0x00CF92000000FFFF              ; 0x10 data32 flat
gdt_end:

gop_guid:
    dd 0x9042A9DE
    dw 0x23DC, 0x4A38
    db 0x96, 0xFB, 0x7A, 0xDE, 0xD0, 0x80, 0x51, 0x6A

m_hello: dw __utf16__(`rfOS UEFI door: the memory map and the framebuffer, as this machine reports them\r\n`), 0
m_go:    dw __utf16__(`rfOS UEFI door: leaving UEFI, rfOS takes the machine (nothing written to any disk)\r\n`), 0
m_nogop: dw __utf16__(`rfOS UEFI door: no framebuffer (Graphics Output) here: stopped, nothing written\r\n`), 0
m_small: dw __utf16__(`rfOS UEFI door: the screen is smaller than 640x400: stopped, nothing written\r\n`), 0
m_nomap: dw __utf16__(`rfOS UEFI door: no memory map from the firmware: stopped, nothing written\r\n`), 0
m_busy:  dw __utf16__(`rfOS UEFI door: rfOS's fixed addresses are not free RAM on this machine: stopped, nothing written\r\n`), 0
m_exit:  dw __utf16__(`rfOS UEFI door: the firmware would not let go (ExitBootServices): stopped, nothing written\r\n`), 0
touch_msg  db 'rfOS UEFI door: ', 0
touch_msg2 db " touches since UEFI left, each one step of the ROM's own ", 0xCE, 0xA9, ' (added into ', 0xCE, 0xA9, ' at the census)', 13, 10, 0
decbuf     times 12 db 0
banner db 13,10,'rfOS UEFI door: memory map and framebuffer from the firmware, UEFI gone',13,10,0

%include "fw_font.inc"

align 8
img_h     dq 0
sys_t     dq 0
boot_s    dq 0
gop       dq 0
fb_base   dq 0
fb_size   dq 0
fb_w      dd 0
fb_h      dd 0
fb_fmt    dd 0
fb_pps    dd 0
fb_mr     dd 0
fb_mg     dd 0
fb_mb     dd 0
fb_mx     dd 0
map_size  dq 0
map_key   dq 0
desc_size dq 0
desc_ver  dq 0
e820_n    dd 0
E820_MAX  equ 512
align 16
map_buf:  times MAPMAX db 0
e820_tmp: times E820_MAX * 24 db 0
          times 0x2000 db 0
stack_top:
align 4096
pt_pml4:  times 4096 db 0
pt_pdpt:  times 4096 db 0
pt_pd:    times 4 * 4096 db 0
align 4096
rom:      incbin "rfos_uefi.rom"
align 4096
img_end:
