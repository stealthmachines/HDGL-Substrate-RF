BITS 64
default rel
global zh_key, zd_pkt, zd_out, zd_dict, zd_dict_len, t_session, t_atom, t_encode, t_decode
%include "hdgl_delta.asm"
section .text
%macro SAVE 0
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
%endmacro
%macro REST 0
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
%endmacro
t_session: SAVE
    call zh_session
    REST
    ret
t_atom: SAVE
    mov rax, rdi
    call zh_atom
    REST
    ret
t_encode: SAVE
    mov rax, rdi
    call zd_encode
    REST
    ret
t_decode: SAVE
    mov rax, rdi
    call zd_decode
    REST
    ret
