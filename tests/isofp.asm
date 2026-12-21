; isofp.asm, hosted (Linux, ld only). Two uses:
;   build/isofp ISO        the TempleOS release fingerprint, the same mix the
;                          face uses: phimix("TempleOS face release", volume)
;   build/isofp IMG ISO    Sigma_Omega, the whole immutable volume as one
;                          string, the same fold the OS prints at boot:
;                          phimix_128(K_64 as 8 bytes LE, IMG LBA 0..2047 ||
;                          ISO zero-padded to 33888 sectors = LBA 81920..115807)
;                          K_64 grown here by phyllotaxis/core.asm, not typed.
;   nasm -f elf64 -I phyllotaxis/strands/ -I phyllotaxis/core/ tests/isofp.asm -o build/isofp.o
;   ld build/isofp.o -o build/isofp
BITS 64
ISOMAX  equ 0x04000000
IMGB    equ 2048*512
ISOB    equ 33888*512
%define PH_HOSTED
section .text
global _start
%include "hdgl_delta.asm"
%include "emerge.asm"
section .text
; rd: rdi = path, rsi = buffer, rdx = max → eax = bytes read, -1 on error
rd: push r12
    push rbx
    push r13
    push r14
    mov  r13, rsi
    mov  r14, rdx
    mov  eax, 2
    xor  esi, esi
    syscall
    test eax, eax
    js   .e
    mov  r12d, eax
    xor  ebx, ebx
.l: mov  eax, 0
    mov  edi, r12d
    lea  rsi, [r13 + rbx]
    mov  rdx, r14
    sub  rdx, rbx
    jz   .d
    syscall
    test eax, eax
    jle  .d
    add  ebx, eax
    jmp  .l
.d: mov  eax, ebx
    jmp  .x
.e: mov  eax, -1
.x: pop  r14
    pop  r13
    pop  rbx
    pop  r12
    ret

_start:
    mov  rax, [rsp]                      ; argc
    cmp  rax, 3
    je   .sigma
    mov  rdi, [rsp + 16]                 ; argv[1]
    test rdi, rdi
    jz   .bad
    lea  rsi, [rel iso]
    mov  edx, ISOMAX
    call rd
    test eax, eax
    js   .bad
    cmp  dword [iso + 16*2048 + 1], 'CD00'
    jne  .bad
    mov  ecx, [iso + 16*2048 + 80]       ; volume space size, 2048-byte blocks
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
    xor  edx, edx
    call ph_hex16
    mov  byte [rdi], 10
    mov  edx, 33
    jmp  .out

.sigma:
    call ph_emerge
    test eax, eax
    jz   .bad
    mov  rdi, [rsp + 16]                 ; IMG
    lea  rsi, [rel img]
    mov  edx, IMGB
    call rd
    test eax, eax
    js   .bad
    mov  rdi, [rsp + 24]                 ; ISO
    lea  rsi, [rel iso]
    mov  edx, ISOB
    call rd
    test eax, eax
    js   .bad
    mov  r9d, ISOB
    jnz  .hv
    xor  r9d, r9d                        ; no volume (/dev/null): boot area only, as the OS does
.hv:lea  rdi, [rel ph_k64]
    mov  esi, 8
    lea  rdx, [rel img]
    mov  ecx, IMGB
    lea  r8,  [rel iso]
    lea  rax, [rel fp]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    call zh_phimix2
    lea  rdi, [rel line]
    lea  rsi, [rel m_z]
    mov  ecx, m_zn
    rep  movsb
    lea  rsi, [rel fp]
    xor  edx, edx
    call ph_hex16
    lea  rsi, [rel m_u]
    mov  ecx, m_un
    rep  movsb
    lea  rsi, [rel fp]
    mov  dl, 1
    call ph_hex16
    mov  byte [rdi], 10
    inc  rdi
    lea  rsi, [rel line]
    sub  rdi, rsi
    mov  edx, edi
.out:
    mov  eax, 1
    mov  edi, 1
    lea  rsi, [rel line]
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
m_z:    db "ZRPHYLLO:"
m_zn    equ $ - m_z
m_u:    db 10,"hdgl://omega/"
m_un    equ $ - m_u
section .bss
fp:     resb 16
line:   resb 96
alignb 16
img:    resb IMGB
iso:    resb ISOMAX
