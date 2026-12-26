; ════════════════════════════════════════════════════════════════════════════
; drop.asm: the local file drop (one half of the wormhole; the ark is the
; other). Any file, any format, set on the stick whole as a rider, from any
; computer: `rfos-self drop <file>` (Windows, Linux, macOS), or drag it onto
; rfos-self.exe, or tools\drop-iso.cmd; each reads it back and compares. Each rider is one line of the stick's rider list (plain text at
; LBA 4190208: "name first-LBA bytes"), the same list rfOS, rfos-self and
; Windows all read, so a file dropped from one side is there on every side.
;
;   drop             the riders on this stick
;   drop <name>      the start of one: as text if it is text, else its bytes
; ════════════════════════════════════════════════════════════════════════════

DR_IX       equ 4190208                  ; the rider list (8 sectors)
DR_BUF      equ 0x0E470000               ; the list (4 KB, out of low memory)
DR_PG       equ 0x0E471000               ; a rider's first 4 KB
dr_hi       equ 0x0E472000               ; its first LBA's upper 64 bits

section .text

dr_cmd:                                  ; rsi = "drop ..."
    push rbx
    push r12
    push r13
    push r14
    add  rsi, 4
.sk:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sk
.w: mov  r12, rsi
    mov  eax, DR_IX
    mov  ecx, 8
    mov  edi, DR_BUF
    call disk_read
    test eax, eax
    jnz  .fail
    mov  byte [DR_BUF + 4095], 0
    mov  qword [rel dr_hi], 0
    cmp  dword [DR_BUF], 'ISOS'
    jne  .none
    cmp  byte [r12], ' '
    ja   .one
    lea  rsi, [rel dr_m_head]            ; the list, past its own first line
    call sub_puts
    mov  esi, DR_BUF
.h: lodsb
    test al, al
    jz   .x
    cmp  al, 10
    jne  .h
    call sub_puts
    jmp  .x
.one:
    mov  esi, DR_BUF                     ; the line "<name> "
.nl:lodsb
    test al, al
    jz   .nf
    cmp  al, 10
    jne  .nl
    mov  rdi, r12
    mov  rbx, rsi
.c: mov  al, [rdi]
    cmp  al, ' '
    jbe  .e
    cmp  al, [rbx]
    jne  .nl
    inc  rdi
    inc  rbx
    jmp  .c
.e: cmp  byte [rbx], ' '
    jne  .nl
    lea  rsi, [rbx + 1]
    call num128                          ; first LBA, 128 bits
    mov  r13, rax
    mov  [rel dr_hi], rdx
    call num128
    mov  r14, rax                        ; bytes
    mov  rax, r13
    mov  rdx, [rel dr_hi]
    mov  ecx, 8
    mov  edi, DR_PG
    call disk_read128
    test eax, eax
    jnz  .fail
    lea  rsi, [rel dr_m_sz]
    call sub_puts
    mov  rax, r14
    call sub_putdec
    lea  rsi, [rel dr_m_at]
    call sub_puts
    mov  rax, r13
    call sub_putdec
    mov  al, 10
    call sub_putc
    mov  ecx, 4096                       ; what of it was read
    cmp  r14, rcx
    jae  .n
    mov  ecx, r14d
.n: xor  edx, edx                        ; text? (tab, LF, CR, 32..126)
.t: cmp  edx, ecx
    jae  .txt
    mov  al, [DR_PG + rdx]
    inc  edx
    cmp  al, 9
    je   .t
    cmp  al, 10
    je   .t
    cmp  al, 13
    je   .t
    cmp  al, ' '
    jb   .bin
    cmp  al, 126
    jbe  .t
    jmp  .bin
.txt:
    cmp  ecx, 1536                       ; its first 16 lines
    jbe  .t1
    mov  ecx, 1536
.t1:xor  edx, edx
    xor  ebx, ebx                        ; lines
.t2:cmp  edx, ecx
    jae  .t4
    mov  al, [DR_PG + rdx]
    cmp  al, 10
    jne  .t3
    inc  ebx
    cmp  ebx, 16
    jae  .t4
.t3:cmp  al, 13
    je   .sp
    cmp  al, 9
    jne  .t5
.sp:mov  byte [DR_PG + rdx], ' '
.t5:inc  edx
    jmp  .t2
.t4:mov  byte [DR_PG + rdx], 0
    mov  esi, DR_PG
    call sub_puts
    mov  al, 10
    call sub_putc
    jmp  .x
.bin:
    cmp  ecx, 128                        ; its first 128 bytes
    jbe  .b0
    mov  ecx, 128
.b0:xor  edx, edx
.b1:cmp  edx, ecx
    jae  .b3
    mov  al, [DR_PG + rdx]
    call dr_hex
    inc  edx
    test edx, 15
    mov  al, ' '
    jnz  .b2
    mov  al, 10
.b2:call sub_putc
    jmp  .b1
.b3:mov  al, 10
    call sub_putc
    jmp  .x
.nf:lea  rsi, [rel dr_m_nf]
    call sub_puts
    jmp  .x
.none:
    lea  rsi, [rel dr_m_none]
    call sub_puts
    jmp  .x
.fail:
    lea  rsi, [rel dr_m_fail]
    cmp  qword [rel dr_hi], 0
    je   .fp
    lea  rsi, [rel dr_m_far]
.fp:call sub_puts
.x: pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; dr_hex: al → two hex digits
dr_hex:
    push rax
    shr  al, 4
    call .d
    pop  rax
    and  al, 15
.d: add  al, '0'
    cmp  al, '9'
    jbe  .p
    add  al, 'a' - '0' - 10
.p: jmp  sub_putc

dr_m_head: db "[drop] riders on this stick: name, first LBA, bytes (any file, from any",10
           db "  computer: rfos-self drop <file>, or drag it onto rfos-self.exe)",10,0
dr_m_sz:   db "[drop] ",0
dr_m_at:   db " bytes, from LBA ",0
dr_m_nf:   db "[drop] no rider by that name (drop lists them)",10,0
dr_m_none: db "[drop] nothing dropped on this stick yet",10,0
dr_m_fail: db "[drop] the stick did not answer",10,0
dr_m_far:  db "[drop] that place is past 64 bits: rfOS counts 128, but no drive can be asked past 64",10,0
