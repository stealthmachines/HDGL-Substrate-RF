; hz_host.asm: face_holyc.asm alone, as a Linux program (nasm + ld, no libc),
; to check rfOS's lowering pass against tools/holyc_to_lz.py (check.sh).
; The program comes on stdin; with an argument only its gate words come out.
bits 64
default rel
%macro OVTICK 0
%endmacro
%macro HIRES 2
%1: resb %2
%endmacro
section .text
global _start
_start:
    mov  eax, 0
    xor  edi, edi
    lea  rsi, [inbuf]
    mov  edx, 65000
    syscall
    lea  rsi, [inbuf]
    mov  byte [rsi + rax], 0
    cmp  qword [rsp], 1
    je   .cmd
    mov  rax, [rsp + 16]                 ; "world": each line a world command
    cmp  byte [rax], 'w'
    jne  .dump
    cmp  byte [rax + 3], 'l'
    jne  .dump
    lea  rsi, [inbuf]
    mov  dword [visid], 1
.wl:cmp  byte [rsi], 0
    je   .exit
    mov  rdi, rsi                        ; the line's end → 0
.we:cmp  byte [rdi], 10
    je   .wz
    cmp  byte [rdi], 0
    je   .wz2
    inc  rdi
    jmp  .we
.wz:mov  byte [rdi], 0
    inc  rdi
.wz2:
    push rdi
    cmp  byte [rsi], '@'                 ; "@<hex> line": as visitor <hex>
    jne  .w1
    inc  rsi
    xor  eax, eax
.wh:movzx ecx, byte [rsi]
    cmp  ecx, ' '
    jbe  .wv
    sub  ecx, '0'
    cmp  ecx, 9
    jbe  .wd
    sub  ecx, 'a' - '0' - 10
.wd:shl  eax, 4
    or   eax, ecx
    inc  rsi
    jmp  .wh
.wv:inc  rsi
    mov  [visid], eax
.w1:mov  eax, [visid]                   ; visitor 1 unless an @ said another
    call hz_wcmd
    pop  rsi
    jmp  .wl
.cmd:
    call hz_cmd
    jmp  .exit
.dump:
    mov  byte [outfd], 2                 ; (its messages aside: words only)
    call hz_lower
    test eax, eax                        ; a fault: no words
    jz   .exit
    mov  edx, [hz_nw]
    shl  edx, 3
    mov  eax, 1
    mov  edi, 1
    mov  rsi, hz_code
    syscall
.exit:
    mov  eax, 60
    xor  edi, edi
    syscall
sub_putc:
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r11
    mov  [cb], al
    mov  eax, 1
    movzx edi, byte [outfd]
    lea  rsi, [cb]
    mov  edx, 1
    syscall
    pop  r11
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret
sub_puts:
    push rax
    push rsi
.l: lodsb
    test al, al
    jz   .x
    call sub_putc
    jmp  .l
.x: pop  rsi
    pop  rax
    ret
sub_putdec:
    push rax
    push rcx
    push rdx
    push rsi
    lea  rsi, [db_ + 31]
    mov  byte [rsi], 0
    mov  ecx, 10
.l: xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .l
    call sub_puts
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
    ret
%include "../../phyllotaxis/manifold/face_holyc.asm"
section .data
outfd: db 1
section .bss
cb: resb 1
visid: resd 1
db_: resb 32
inbuf: resb 65536
