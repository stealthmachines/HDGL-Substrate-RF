; isofp.asm: the TempleOS release ISO's fingerprint, hosted (Linux, ld only).
; The same mix the face uses when it reads the ISO node: phimix(key, the
; volume as its own primary volume descriptor sizes it), 16 bytes in hex.
;   nasm -f elf64 -I layer8_rf_modem/ tests/isofp.asm -o build/isofp.o
;   ld build/isofp.o -o build/isofp && build/isofp TempleOS.ISO
BITS 64
ISOMAX equ 0x04000000
section .text
global _start
%include "hdgl_delta.asm"
section .text
_start:
    mov  rdi, [rsp + 16]                 ; argv[1]
    test rdi, rdi
    jz   .bad
    mov  eax, 2                          ; open
    xor  esi, esi
    syscall
    test eax, eax
    js   .bad
    mov  r12d, eax
    xor  ebx, ebx
.rd:mov  eax, 0                          ; read all of it
    mov  edi, r12d
    lea  rsi, [iso + rbx]
    mov  edx, ISOMAX
    sub  edx, ebx
    jz   .in
    syscall
    test eax, eax
    jle  .in
    add  ebx, eax
    jmp  .rd
.in:cmp  dword [iso + 16*2048 + 1], 'CD00'
    jne  .bad
    mov  ecx, [iso + 16*2048 + 80]   ; volume space size, 2048-byte blocks
    shl  rcx, 11
    cmp  rcx, ISOMAX
    jbe  .ok
    mov  ecx, ISOMAX
.ok:lea  rdx, [rel iso]
    lea  rdi, [rel fp_key]
    mov  esi, fp_keyn
    lea  rax, [rel fp]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    call zh_phimix
    lea  rsi, [rel fp]
    lea  rdi, [rel line]
    mov  ecx, 16
.h: movzx eax, byte [rsi]
    shr  eax, 4
    mov  al, [hex + rax]
    stosb
    movzx eax, byte [rsi]
    and  eax, 15
    mov  al, [hex + rax]
    stosb
    inc  rsi
    loop .h
    mov  byte [rdi], 10
    mov  eax, 1
    mov  edi, 1
    lea  rsi, [rel line]
    mov  edx, 33
    syscall
    xor  edi, edi
    jmp  .ex
.bad:
    mov  edi, 1
.ex:mov  eax, 60
    syscall
section .rodata
fp_key: db "TempleOS face release"
fp_keyn equ $ - fp_key
hex:    db "0123456789ABCDEF"
section .bss
fp:     resb 16
line:   resb 40
alignb 16
iso:    resb ISOMAX
