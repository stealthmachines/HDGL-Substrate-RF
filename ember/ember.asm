; ember.asm: the smallest rfOS. It boots, listens to the microphone or the
; line-in, hears the whole rfOS as sound, writes it over itself on the stick,
; and starts it.
;
; What it hears is rfOS's waterfall carrier (strands/rf_wf.asm) from
; tools/speaker/mother.html, in frames checked by the lattice's own mix. A frame
; carries where its 256 bytes go on the stick. Frames come round and round, so a
; lost one is caught the next time. Nothing is written until every one is here.
;
; Its sound driver, receiver and check are rfOS's own lines (parts.inc, cut by
; shake.py). One sector starts it; no filesystem, no interrupts, no menus.
; The machine must start it the old (BIOS) way.
%define HDGL_METAL 1
%define NO_OVERLORD 1
%macro OVTICK 0
%endmacro
%include "hw_macros.inc"

LOAD    equ 0x7C00
STORE   equ 0x20000                      ; what came in: up to 0x90000, where the
STOREMX equ (0x90000 - STORE) / 256      ;   firmware can write it from
SEEN    equ 0x1000000                    ; which frames are here: a byte each
WHERE   equ 0x1100000                    ; where each goes: half-sector number
CAP     equ 0x0D00000
PML4    equ 0x1000
sub_lattice equ 0
sub_lattice_tick equ 0

    org  LOAD
section .text
[bits 16]
    jmp  short start
    nop
    times 62-($-$$) db 0                 ; firmware may write its own idea of the
start:                                   ;   stick's shape here
    cli
    xor  ax, ax
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  sp, 0x7BF0
    sti
    jmp  0:.c
.c: mov  [drive], dl
    mov  si, dap                         ; the rest of it, after this sector
    mov  ah, 0x42
    int  0x13
    jc   .bad
    mov  ax, 3                           ; plain text, 80 x 25
    int  0x10
    mov  ax, 0x2401                      ; the memory above 1 MB
    int  0x15
    in   al, 0x92
    or   al, 2
    and  al, 0xFE
    out  0x92, al
    call down
    jmp  long1
.bad:
    mov  si, t_bad
.p: lodsb
    test al, al
    jz   $
    mov  ah, 0x0E
    int  0x10
    jmp  .p
t_bad:  db "can't read this stick",0
drive:  db 0
dap:    db 0x10, 0
        dw (ember_end - $$ - 512 + 511) / 512
        dw LOAD + 512, 0
        dq 1
gdt:    dq 0, 0x00209A0000000000, 0x0000920000000000
        dw 0xFFFF, 0, 0x9A00, 0          ; 16-bit code, and data: the way back
        dw 0xFFFF, 0, 0x9200, 0
gdtp:   dw $ - gdt - 1
        dd gdt
    times 446-($-$$) db 0
    db 0x80, 0, 2, 0, 0x7F, 0xFE, 0xFF, 0xFF   ; one partition, so that firmware
    dd 1, 81919                          ;   takes the stick for a hard disk
    times 510-($-$$) db 0
    dw 0xAA55

down:                                    ; page tables: the first 4 GB as they are
    cld
    mov  di, PML4
    mov  cx, 0x3000
    xor  ax, ax
    rep  stosw
    mov  dword [PML4], PML4 + 0x1000 + 3
    mov  di, PML4 + 0x1000
    mov  eax, PML4 + 0x2000 + 3
    mov  cx, 4
.a: mov  [di], eax
    add  eax, 0x1000
    add  di, 8
    loop .a
    mov  di, PML4 + 0x2000
    mov  eax, 0x83
    mov  cx, 2048
.b: cmp  eax, 0xC0000000                 ; devices live from here on: not cached
    jb   .c
    or   al, 0x18
.c: mov  [di], eax
    add  eax, 0x200000
    add  di, 8
    loop .b
    ret
long1:
    cli
    mov  eax, PML4
    mov  cr3, eax
    mov  eax, cr4
    or   eax, 0x620                      ; PAE; and SSE allowed
    mov  cr4, eax
    mov  ecx, 0xC0000080
    rdmsr
    or   ah, 1
    wrmsr
    lgdt [gdtp]
    mov  eax, cr0
    or   eax, 0x80000001
    mov  cr0, eax
    jmp  8:long2

[bits 64]
long2:
    mov  ax, 16
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  esp, 0x7BF0
    cld
    mov  edi, bss_start                  ; its own memory, and the lists, clean
    mov  ecx, bss_end
    sub  ecx, edi
    xor  eax, eax
    rep  stosb
    mov  edi, SEEN
    mov  ecx, 0x200000 / 8
    rep  stosq
    lea  rsi, [rel t_hello]
    call sub_puts
    call sines
    call au_probe
    mov  dword [rel au_rate], 48000
    call card
    test eax, eax
    jnz  .ok
.none:
    lea  rsi, [rel t_none]
    call sub_puts
    jmp  $
.ok:mov  qword [rel rf_cap], CAP
    lea  rdi, [rel t_secret]             ; the link's public key, as rfOS makes it
    mov  esi, t_secretn
    mov  edx, 0x3053
    call zh_session
.ear:                                    ; ten seconds an ear, till one hears
    lea  rsi, [rel t_line]
    cmp  byte [rel au_in_mic], 0
    je   .e1
    lea  rsi, [rel t_mic]
.e1:call sub_puts
    mov  qword [rel rf_ncap], 0
    mov  qword [rel rf_scan], 0
    mov  dword [rel rf_st], 0
    call wf_rx_reset
    lea  rax, [rel wf_poll]
    mov  [rel au_rx], rax
    lea  rax, [rel frame]
    mov  [rel au_rx_done], rax
    mov  qword [rel au_rec_limit], 480000
    call card                            ; a card that stopped starts afresh
    call au_record
    cmp  byte [rel whole], 0
    jne  burn
    cmp  dword [rel have], 0
    jne  .ear                            ; it stopped: the same ear again
    xor  byte [rel au_in_mic], 1
    jmp  .ear

card:                                    ; wake the sound card → eax = 0 if none
    mov  dword [rel au_card], 1
    xor  eax, eax
    cmp  dword [rel au_hda_bdf], -1
    je   .n
    call hda_init
    test eax, eax
    jnz  .x
.n: mov  dword [rel au_card], 2
    cmp  dword [rel au_ac97_bdf], -1
    je   .x
    call ac97_init
.x: ret

; after each look at the sound: is a frame in? → eax = 1 once all are here
frame:
    cmp  dword [rel rf_st], 5
    je   .in
    xor  eax, eax
    ret
.in:
    mov  ecx, [rel wf_got]               ; keep only what came after it
    add  ecx, 2
    imul ecx, ecx, WF_SYM
    add  rcx, [rel wf_o]
    sub  rcx, WF_CP + WF_EARLY
    mov  rdi, [rel rf_cap]
    lea  rsi, [rdi + rcx*2]
    sub  rcx, [rel rf_ncap]
    neg  rcx
    mov  [rel rf_ncap], rcx
    rep  movsw
    mov  [rel rf_scan], rcx
    mov  dword [rel rf_st], 0
    mov  eax, [rel au_rec_frames]        ; and ten seconds more
    add  rax, 480000
    mov  [rel au_rec_limit], rax
    mov  eax, [rel rf_rxb + 5]           ; its number
    mov  ecx, [rel rf_rxb + 13]          ; of how many
    cmp  ecx, STOREMX
    ja   .no
    cmp  eax, ecx
    jae  .no
    cmp  byte [rax + SEEN], 0
    jne  .no
    mov  byte [rax + SEEN], 1
    mov  edx, [rel rf_rxb + 17]
    mov  [rax*4 + WHERE], edx
    mov  edi, eax
    shl  edi, 8
    add  edi, STORE
    lea  rsi, [rel rf_rxb + 21]
    mov  [rel all], ecx
    push rcx
    mov  ecx, 256
    rep  movsb
    pop  rcx
    inc  dword [rel have]
    push rcx
    mov  al, 13
    call sub_putc
    mov  eax, [rel have]
    call num
    lea  rsi, [rel t_of]
    call sub_puts
    mov  eax, [rsp]
    call num
    lea  rsi, [rel t_wipe]
    call sub_puts
    pop  rcx
    cmp  [rel have], ecx
    jne  .no
    mov  byte [rel whole], 1
    mov  eax, 1
    ret
.no:call wf_run_rx                       ; perhaps the next is in too
    jmp  frame

; every frame passed its check: called by the receiver (rf_wf.asm)
rf_rx_frame:
    push rbx
    mov  ebx, [rel rf_rxn]
    lea  rdi, [rel zh_key]
    mov  esi, 32
    lea  rdx, [rel rf_rxb]
    lea  ecx, [rbx - 8]
    lea  rax, [rel zh_dig]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 8
    call zh_phimix
    lea  rdx, [rel rf_rxb]
    mov  rax, [rdx + rbx - 8]
    xor  ecx, ecx
    cmp  rax, [rel zh_dig]
    sete cl
    mov  [rel rf_rx_good], ecx
    pop  rbx
    ret

; all here: back down to where the firmware's own disk call works, for good
burn:
    lea  rsi, [rel t_burn]
    call sub_puts
    mov  ecx, [rel all]                  ; the list down where it can be read
    mov  esi, WHERE
    mov  edi, 0x90000
    rep  movsd
    mov  edi, 0x10000                    ; and 32 KB of nothing
    mov  ecx, 0x2000
    xor  eax, eax
    rep  stosd
    push 24
    push low
    o64 retf
[bits 16]
low:mov  ax, 32
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  eax, cr0
    and  eax, 0x7FFFFFFE
    mov  cr0, eax
    jmp  0:.r
.r: xor  ax, ax
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  sp, 0x7BF0
    lidt [ivt]
    mov  ecx, 0xC0000080                 ; long mode off
    rdmsr
    and  ah, 0xFE
    wrmsr
    sti
    mov  dword [dap + 4], 0x10000000     ; first the whole 40 MB clean, as if
    mov  byte [dap + 2], 64              ;   Rufus had written it
    mov  dword [dap + 8], 64
.z: call disk
    add  dword [dap + 8], 64
    cmp  dword [dap + 8], 81920
    jb   .z
    xor  ebp, ebp                        ; frame: two to a sector, side by side
.w: mov  ax, 0x9000
    mov  es, ax
    mov  bx, bp
    shl  bx, 2
    mov  eax, [es:bx]
    shr  eax, 1
    mov  [dap + 8], eax
    mov  eax, ebp
    shl  eax, 4                          ; 256 bytes, in paragraphs
    add  eax, STORE / 16
    mov  [dap + 6], ax
    mov  word [dap + 4], 0
    mov  word [dap + 2], 1
    call disk
    add  bp, 2
    cmp  bp, [all]
    jb   .w
    mov  word [0x472], 0x1234            ; and start what is there now
    jmp  0xFFFF:0
disk:
    mov  cx, 5
.t: push cx
    mov  ax, 0x4300
    mov  dl, [drive]
    mov  si, dap
    int  0x13
    pop  cx
    jnc  .x
    loop .t
    mov  si, t_werr
    jmp  start.p
.x: ret
ivt:dw   0x3FF
    dd   0
t_werr: db 13,10,"the stick refused the writing",0

[bits 64]
; ── small: the screen, numbers, a sine table, the gate ──────────────────────
sub_puts:
    push rax
.l: lodsb
    test al, al
    jz   .x
    call sub_putc
    jmp  .l
.x: pop  rax
    ret
sub_putc:
    push rbx
    push rdi
    mov  ebx, [rel spot]
    cmp  al, 13
    jne  .n
    mov  eax, ebx
    push rdx
    push rcx
    xor  edx, edx
    mov  ecx, 80
    div  ecx
    sub  ebx, edx
    pop  rcx
    pop  rdx
    jmp  .d
.n: cmp  al, 10
    jne  .c
    add  ebx, 80
    jmp  .d
.c: mov  ah, 0x0A                        ; green on black
    mov  [0xB8000 + rbx*2], ax
    inc  ebx
.d: cmp  ebx, 25 * 80
    jb   .e
    xor  ebx, ebx
.e: mov  [rel spot], ebx
    pop  rdi
    pop  rbx
    ret
num:                                     ; eax
    push rdx
    push rcx
    xor  edx, edx
    mov  ecx, 10
    div  ecx
    push rdx
    test eax, eax
    jz   .z
    call num
.z: pop  rax
    add  al, '0'
    call sub_putc
    pop  rcx
    pop  rdx
    ret
sines:                                   ; 256 of them, by turning a little each time
    fninit
    fldpi
    push 128
    fidiv dword [rsp]
    pop  rax
    fsincos                              ; c, s of 1/256 turn
    fldz                                 ; y
    fld1                                 ; x y c s
    xor  ecx, ecx
.l: lea  rdi, [rel cosines]
    fld  st0
    push 1 << 30
    fimul dword [rsp]
    pop  rax
    fistp dword [rdi + rcx*4]
    fld  st0                             ; x x y c s
    fmul st3                             ; xc
    fld  st2                             ; y xc x y c s
    fmul st5                             ; ys
    fsubp                                ; x' x y c s
    fxch st1                             ; x x' y c s
    fmul st4                             ; xs x' y c s
    fxch st2                             ; y x' xs c s
    fmul st3                             ; yc x' xs
    faddp st2, st0                       ; x' y'
    inc  ecx
    cmp  ecx, 256
    jb   .l
    ret
fx_cos:                                  ; eax = turns, only ever a whole 256th
    push rdx
    shr  eax, 24
    lea  rdx, [rel cosines]
    movsxd rax, dword [rdx + rax*4]
    pop  rdx
    ret
rf_isqrt:                                ; (only the quality figure uses it)
phi_lattice_tick:
    ret
hw_rdtsc:
    rdtsc
    ret
hw_find:                                 ; eax = class, ecx = shift, edx = from → bdf
    push rbx
    push rsi
    push rdi
    mov  esi, eax
    mov  edi, ecx
    mov  ebx, edx
.l: mov  eax, ebx
    mov  ecx, 8
    call pci_rd32
    mov  ecx, edi
    shr  eax, cl
    cmp  eax, esi
    je   .y
    add  ebx, 0x100
    cmp  ebx, 256 << 16
    jb   .l
    or   ebx, -1
.y: mov  eax, ebx
    pop  rdi
    pop  rsi
    pop  rbx
    ret
hw_in_al:   in   al, dx
    ret
hw_in_ax:   in   ax, dx
    ret
hw_in_eax:  in   eax, dx
    ret
hw_out_al:  out  dx, al
    ret
hw_out_ax:  out  dx, ax
    ret
hw_out_eax: out  dx, eax
    ret
hw_ld8:  movzx r11d, byte [r11]
    ret
hw_ld16: movzx r11d, word [r11]
    ret
hw_ld32: mov  r11d, [r11]
    ret
hw_st8:  mov  [r11], r10b
    ret
hw_st16: mov  [r11], r10w
    ret
hw_st32: mov  [r11], r10d
    ret
t_secret:  db "zchg-rf-link"
t_secretn  equ $ - t_secret
t_hello:   db "rfOS, the ember. It listens for the rest of itself.",13,10
           db "Join this computer's microphone or line-in to the other one's headphones.",13,10,0
t_none:    db "no sound here that it knows",0
t_line:    db 13,"listening: line in    ",0
t_mic:     db 13,"listening: microphone ",0
t_of:      db " of ",0
t_wipe:    db "                 ",0
t_burn:    db 13,10,"all here, and checked. Writing the stick",0
section .bss
bss_start:
spot:      resd 1
have:      resd 1
all:       resd 1
whole:     resb 8
cosines:   resd 256
section .text
%include "parts.inc"
section .bss
bss_end:
section .text
ember_end:
