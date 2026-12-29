; LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
; their original licensing. All other files at time of publication of this
; repo remain property of ZCHG.org persuant but not limited to -
; https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
; This repo does not have the authority to usurp its parent licensing, that
; of
; https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
; fb_screen.asm — rfOS's 80x25 screen on any framebuffer (fw1, the UEFI door).
;
; Built into runtime64 only with -DRFOS_UEFI (the UEFI door's own runtime and
; payload, inside BOOTX64.EFI); the BIOS build and rfos.rom are unchanged. It acts only when boot/rfos_uefi.asm handed over
; ('RFFW' at 0x7BFC, 'UE' at 0x7BFA, 'RFUEGOP1' at 0x36604000): a machine
; started by UEFI may have no VGA text memory at all, so
;   scr_first (once, at the console's first character): the text pages
;     0xB8000 .. 0xBFFFF are put on RAM (one 4 KB page table for the first
;     2 MB, the rest of the identity map kept), the framebuffer is mapped
;     (2 MB pages, uncached, as au_map_mmio does), the 16 colours are made
;     in the framebuffer's own pixel layout, the screen cleared;
;   scr_poll (from the console's keyboard poll, and from usb_poll, which
;     every long loop of the payload calls, the faces' rounds among them,
;     through the address left at 0x36604038): every cell that changed since it was
;     last drawn is drawn again, TempleOS's 8x8 font with each row shown
;     twice (8x16 cells), scaled by a whole number to fill the screen and
;     centred.
; Every writer of 0xB8000 (the console, faces' screens shown in place, the
; scrollback) goes on as before: what it writes is what is drawn.

SCR_BASE    equ 0x36600000
SCR_PT      equ SCR_BASE                 ; page table, the first 2 MB
SCR_LAST    equ SCR_BASE + 0x2000        ; the cells last drawn
SCR_FONT    equ SCR_BASE + 0x3000
SCR_FBI     equ SCR_BASE + 0x4000
SCR_PDS     equ SCR_BASE + 0x5000        ; 3 pages for framebuffer tables
SCR_TEXT    equ SCR_BASE + 0x8000        ; 0xB8000 .. 0xBFFFF in RAM

scr_on      db 0
scr_k       dd 1
scr_ox      dd 0
scr_oy      dd 0
scr_pdn     dd 0
align 4
scr_pal     times 16 dd 0
scr_ega:                                 ; the 16 text colours, 6-bit R, G, B
    db 0,0,0,    0,0,42,   0,42,0,   0,42,42
    db 42,0,0,   42,0,42,  42,21,0,  42,42,42
    db 21,21,21, 21,21,63, 21,63,21, 21,63,63
    db 63,21,21, 63,21,63, 63,63,21, 63,63,63

scr_first:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    cmp  word [0x7BFA], 'UE'
    jne  .x
    mov  rax, 'RFUEGOP1'
    cmp  [SCR_FBI], rax
    jne  .x
    cmp  byte [rel scr_on], 0
    jne  .x
    ; the first 2 MB on 4 KB pages, the text pages on RAM
    mov  rdi, SCR_PT
    mov  eax, 3
    mov  ecx, 512
.pt:
    mov  [rdi], rax
    add  rax, 0x1000
    add  rdi, 8
    dec  ecx
    jnz  .pt
    mov  rdi, SCR_PT + 0xB8 * 8
    mov  eax, SCR_TEXT | 3
    mov  ecx, 8
.tx:
    mov  [rdi], rax
    add  rax, 0x1000
    add  rdi, 8
    dec  ecx
    jnz  .tx
    mov  rbx, cr3
    and  rbx, ~0xFFF
    mov  rax, [rbx]                      ; PML4[0] -> PDPT
    and  rax, [rel scr_amask]
    mov  rax, [rax]                      ; PDPT[0] -> PD of the first GB
    and  rax, [rel scr_amask]
    mov  qword [rax], SCR_PT | 3         ; PD[0] -> the page table
    ; the framebuffer's 1 GB regions
    mov  rax, [SCR_FBI + 8]
    call scr_map
    mov  rax, [SCR_FBI + 8]
    add  rax, [SCR_FBI + 48]
    dec  rax
    call scr_map
    mov  rax, cr3
    mov  cr3, rax
    ; colours in the framebuffer's layout
    mov  r8d, [SCR_FBI + 32]             ; masks: format 2 gives its own
    mov  ecx, [SCR_FBI + 36]
    mov  edx, [SCR_FBI + 40]
    cmp  dword [SCR_FBI + 28], 0         ; 0: R, G, B bytes
    jne  .f1
    mov  r8d, 0x000000FF
    mov  ecx, 0x0000FF00
    mov  edx, 0x00FF0000
.f1:
    cmp  dword [SCR_FBI + 28], 1         ; 1: B, G, R bytes
    jne  .pal
    mov  r8d, 0x00FF0000
    mov  ecx, 0x0000FF00
    mov  edx, 0x000000FF
.pal:
    mov  [rel scr_mr], r8d
    mov  [rel scr_mg], ecx
    mov  [rel scr_mb], edx
    xor  esi, esi
.pl:
    lea  rdi, [rel scr_ega]
    lea  rdi, [rdi + rsi*2]
    add  rdi, rsi                        ; 3 bytes a colour
    xor  ebx, ebx
    movzx eax, byte [rdi]
    mov  edx, [rel scr_mr]
    call scr_chan
    or   ebx, eax
    movzx eax, byte [rdi + 1]
    mov  edx, [rel scr_mg]
    call scr_chan
    or   ebx, eax
    movzx eax, byte [rdi + 2]
    mov  edx, [rel scr_mb]
    call scr_chan
    or   ebx, eax
    lea  rdi, [rel scr_pal]
    mov  [rdi + rsi*4], ebx
    inc  esi
    cmp  esi, 16
    jb   .pl
    ; a whole-number scale, centred
    mov  eax, [SCR_FBI + 16]
    xor  edx, edx
    mov  ecx, 640
    div  ecx
    mov  ebx, eax
    mov  eax, [SCR_FBI + 20]
    xor  edx, edx
    mov  ecx, 400
    div  ecx
    cmp  eax, ebx
    jae  .k
    mov  ebx, eax
.k: test ebx, ebx
    jnz  .k1
    inc  ebx
.k1:
    mov  [rel scr_k], ebx
    imul eax, ebx, 640
    mov  ecx, [SCR_FBI + 16]
    sub  ecx, eax
    shr  ecx, 1
    mov  [rel scr_ox], ecx
    imul eax, ebx, 400
    mov  ecx, [SCR_FBI + 20]
    sub  ecx, eax
    shr  ecx, 1
    mov  [rel scr_oy], ecx
    ; the whole screen black, every cell to be drawn
    mov  rdx, [SCR_FBI + 8]
    mov  r8d, [SCR_FBI + 20]
.cl:
    mov  rdi, rdx
    mov  ecx, [SCR_FBI + 16]
    xor  eax, eax
    rep  stosd
    mov  eax, [SCR_FBI + 24]
    lea  rdx, [rdx + rax*4]
    dec  r8d
    jnz  .cl
    mov  rdi, SCR_LAST
    mov  eax, 0xFFFFFFFF
    mov  ecx, 4000 / 4
    rep  stosd
    mov  byte [rel scr_on], 1
    lea  rax, [rel scr_poll]             ; for the long loops of the payload
    mov  [SCR_FBI + 56], rax             ;   (usb_poll: the faces' rounds too)
    not  rax
    mov  [SCR_FBI + 64], rax
.x:
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

scr_amask   dq 0x000FFFFFFFFFF000
scr_mr      dd 0
scr_mg      dd 0
scr_mb      dd 0

; scr_chan: eax = 6-bit level, edx = channel mask -> eax = the level in it
scr_chan:
    push rcx
    test edx, edx
    jz   .z
    shl  eax, 2                          ; 6 -> 8 bits
    mov  ecx, eax
    shr  ecx, 6
    or   eax, ecx
    bsf  ecx, edx                        ; where the channel starts
    push rdx
    shr  edx, cl
    xor  ecx, ecx                        ; its width
.w: test edx, 1
    jz   .wd
    inc  ecx
    shr  edx, 1
    jmp  .w
.wd:
    pop  rdx
    cmp  ecx, 8
    jae  .sh
    neg  ecx
    add  ecx, 8
    shr  eax, cl                         ; keep the top bits
.sh:
    bsf  ecx, edx
    shl  eax, cl
    and  eax, edx
    pop  rcx
    ret
.z: xor  eax, eax
    pop  rcx
    ret

; scr_map: rax = an address in the framebuffer: its 1 GB region mapped
; (2 MB pages, uncached) if nothing maps it yet
scr_map:
    push rbx
    push rcx
    push rdx
    push rdi
    mov  rdx, rax
    mov  rbx, cr3
    and  rbx, ~0xFFF
    mov  rcx, rdx
    shr  rcx, 39
    and  ecx, 511
    mov  rax, [rbx + rcx*8]
    test al, 1
    jnz  .pdpt
    call scr_page
    or   rax, 3
    mov  [rbx + rcx*8], rax
.pdpt:
    and  rax, [rel scr_amask]
    mov  rbx, rax
    mov  rcx, rdx
    shr  rcx, 30
    and  ecx, 511
    test byte [rbx + rcx*8], 1
    jnz  .x
    call scr_page
    mov  rdi, rax
    shr  rdx, 30
    shl  rdx, 30
    or   rdx, 0x9B                       ; P | RW | PWT | PCD | PS
    push rcx
    mov  ecx, 512
.pd:
    mov  [rdi], rdx
    add  rdx, 0x200000
    add  rdi, 8
    dec  ecx
    jnz  .pd
    pop  rcx
    sub  rdi, 4096
    or   rdi, 3
    mov  [rbx + rcx*8], rdi
.x:
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
scr_page:                                ; -> rax = a zeroed page of the block
    push rcx
    push rdi
    mov  eax, [rel scr_pdn]
    cmp  eax, 3
    jb   .ok
    mov  eax, 2                          ; (never more than 3 are needed)
.ok:
    inc  dword [rel scr_pdn]
    shl  eax, 12
    add  eax, SCR_PDS
    mov  rdi, rax
    push rax
    xor  eax, eax
    mov  ecx, 512
    rep  stosq
    pop  rax
    pop  rdi
    pop  rcx
    ret

; scr_poll: the cells that changed, drawn
scr_poll:
    cmp  byte [rel scr_on], 1
    jne  .r
    push rcx
    push rsi
    push rdi
    mov  esi, 0xB8000
    mov  edi, SCR_LAST
    mov  ecx, 4000 / 8
    repe cmpsq
    pop  rdi
    pop  rsi
    pop  rcx
    je   .r
    push rax
    push rbx
    xor  ebx, ebx
.c: movzx eax, word [0xB8000 + rbx*2]
    cmp  ax, [SCR_LAST + rbx*2]
    je   .n
    mov  [SCR_LAST + rbx*2], ax
    call scr_cell
.n: inc  ebx
    cmp  ebx, 2000
    jb   .c
    pop  rbx
    pop  rax
.r: ret

; scr_cell: ebx = cell (0 .. 1999), ax = character and colours
scr_cell:
    push rax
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
    movzx esi, al
    shl  esi, 3
    add  esi, SCR_FONT                   ; the glyph's 8 rows
    movzx ecx, ah
    and  ecx, 15
    lea  rdx, [rel scr_pal]
    mov  r8d, [rdx + rcx*4]              ; foreground
    movzx ecx, ah
    shr  ecx, 4
    mov  r9d, [rdx + rcx*4]              ; background
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, 80
    div  ecx                             ; eax = row, edx = column
    mov  r12d, [rel scr_k]
    imul edx, r12d
    shl  edx, 3
    add  edx, [rel scr_ox]               ; x of the cell
    imul eax, r12d
    shl  eax, 4
    add  eax, [rel scr_oy]               ; y of the cell
    mov  r10d, [SCR_FBI + 24]            ; pixels per row
    imul eax, r10d
    add  eax, edx
    mov  rdi, [SCR_FBI + 8]
    lea  rdi, [rdi + rax*4]              ; the cell's first pixel
    xor  r11d, r11d                      ; glyph row 0 .. 15
.gy:
    mov  eax, r11d
    shr  eax, 1
    movzx r13d, byte [rsi + rax]         ; bit 0 = leftmost dot
    mov  ebx, r12d                       ; this row k times
.sy:
    push rdi
    push r13
    mov  edx, 8
.gx:
    mov  eax, r9d
    test r13d, 1
    jz   .bg
    mov  eax, r8d
.bg:
    mov  ecx, r12d
    rep  stosd
    shr  r13d, 1
    dec  edx
    jnz  .gx
    pop  r13
    pop  rdi
    lea  rdi, [rdi + r10*4]
    dec  ebx
    jnz  .sy
    inc  r11d
    cmp  r11d, 16
    jb   .gy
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
    pop  rax
    ret
