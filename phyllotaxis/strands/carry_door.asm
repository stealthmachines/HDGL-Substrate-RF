; carry_door.asm: the door to carry.asm (the fabric carries a face's
; checkpoint), a module read to CY_BASE on first use, as keep and the
; wormhole are. eax = the door (+8 a fab command, +16 a frame, +24 the poll);
; CF set if carry is not on this stick (or the line is not its command).
%ifdef HDGL_METAL
%include "carry_where.inc"
HIRES cy_inn, 1                          ; 1 read, 2 not on this stick
section .text
cy_door:
    cmp  byte [rel cy_inn], 1
    je   .go
    ja   .no
    push rax
    push rcx
    push rsi
    push rdi
    mov  eax, CY_LBA
    mov  ecx, CY_SECTORS
    mov  edi, CY_BASE
    call disk_read
    mov  byte [rel cy_inn], 2
    mov  rax, 'HDGLCARY'
    cmp  [CY_BASE], rax
    jne  .r
    mov  byte [rel cy_inn], 1
.r: pop  rdi
    pop  rsi
    pop  rcx
    pop  rax
    cmp  byte [rel cy_inn], 1
    jne  .no
.go:jmp  [CY_BASE + rax]
.no:stc
    ret
%endif
