; ovseal.asm: test vectors for the sealed hatch (hosted, ld only), so a host
; signer (remote_control.py on Windows) can be checked byte for byte:
;   key = phimix(K_64 as 8 bytes LE, secret, Sigma_Omega) → 32 bytes
;   tag = phimix(key, frame[14 .. L-20], seq as 4 bytes LE) → 16 bytes
; Vector: secret "zchg", Sigma_Omega = 00 01 02 .. 0F, a 60-byte READ32
; request (op 0x01, address 0x0C68004) sealed with seq 1 → 80 bytes on the wire.
;   nasm -f elf64 -I phyllotaxis/strands/ -I phyllotaxis/core/ tests/ovseal.asm -o build/ovseal.o
;   ld build/ovseal.o -o build/ovseal && build/ovseal
BITS 64
%define PH_HOSTED
section .text
global _start
%include "hdgl_delta.asm"
%include "emerge.asm"
section .text
_start:
    call ph_emerge
    xor  ecx, ecx
.s: mov  [sig + rcx], cl
    inc  ecx
    cmp  ecx, 16
    jb   .s
    lea  rdi, [rel ph_k64]
    mov  esi, 8
    lea  rdx, [rel sec]
    mov  ecx, 4
    lea  r8,  [rel sig]
    mov  r9d, 16
    lea  rax, [rel key]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 32
    call zh_phimix2
    ; the frame: broadcast dst, src 02..07, 0x88B5, op 1, address, zero pad to 60
    mov  dword [fr], 0xFFFFFFFF
    mov  word [fr + 4], 0xFFFF
    mov  dword [fr + 6], 0x05040302
    mov  word [fr + 10], 0x0706
    mov  word [fr + 12], 0xB588
    mov  byte [fr + 14], 1
    mov  dword [fr + 15], 0x0C68004
    mov  dword [fr + 60], 1              ; seq
    lea  rdi, [rel key]
    mov  esi, 32
    lea  rdx, [fr + 14]
    mov  ecx, 46
    lea  r8,  [fr + 60]
    mov  r9d, 4
    lea  rax, [fr + 64]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    call zh_phimix2
    lea  rsi, [rel m_k]
    call out
    lea  rsi, [rel key]
    mov  ecx, 32
    call hex
    lea  rsi, [rel m_f]
    call out
    lea  rsi, [rel fr]
    mov  ecx, 80
    call hex
    mov  eax, 60
    xor  edi, edi
    syscall
out:                                     ; rsi = zero-ended text
    push rsi
    xor  edx, edx
.l: cmp  byte [rsi + rdx], 0
    je   .w
    inc  edx
    jmp  .l
.w: mov  eax, 1
    mov  edi, 1
    syscall
    pop  rsi
    ret
hex:                                     ; rsi, ecx bytes → lowercase hex line
    lea  rdi, [rel line]
.h: movzx eax, byte [rsi]
    shr  eax, 4
    mov  al, [ph_hexl + rax]
    stosb
    movzx eax, byte [rsi]
    and  eax, 15
    mov  al, [ph_hexl + rax]
    stosb
    inc  rsi
    loop .h
    mov  word [rdi], 10
    lea  rsi, [rel line]
    jmp  out
section .rodata
sec:    db "zchg"
m_k:    db "key   ",0
m_f:    db "frame ",0
section .bss
sig:    resb 16
key:    resb 32
fr:     resb 96
line:   resb 256
