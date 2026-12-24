; hw_macros.inc: the hardware gate's macros (hw_gate.asm), for the payload and
; for modules read off the stick later (strands/wormhole.asm)
; ── port macros: same registers and flags as in/out ─────────────────────────
%macro HWIN 2                            ; HWIN al|ax|eax, dx|imm
  %ifidni %2, dx
    call hw_in_%1
  %else
    push rdx
    mov  edx, %2
    call hw_in_%1
    pop  rdx
  %endif
%endmacro
%macro HWOUT 2                           ; HWOUT dx|imm, al|ax|eax
  %ifidni %1, dx
    call hw_out_%2
  %else
    push rdx
    mov  edx, %1
    call hw_out_%2
    pop  rdx
  %endif
%endmacro

; ── memory-mapped register macros (r10/r11 carry address/value) ────────────
%macro HWLD 3                            ; HWLD width(8|16|32|64), reg, [mem]
    push r11
    lea  r11, %3
    call hw_ld%1
  %if %1 == 64
    mov  %2, r11
  %elif %1 == 32
    mov  %2, r11d
  %elif %1 == 16
    mov  %2, r11w
  %else
    mov  %2, r11b
  %endif
    pop  r11
%endmacro
%macro HWLDZX 3                          ; HWLDZX width(8|16), reg32, [mem]
    push r11
    lea  r11, %3
    call hw_ld%1
    mov  %2, r11d
    pop  r11
%endmacro
%macro HWST 3                            ; HWST width, [mem], reg|imm
    push r11
    push r10
    lea  r11, %2
  %if %1 == 64
    mov  r10, %3
  %elif %1 == 32
    mov  r10d, %3
  %elif %1 == 16
    mov  r10w, %3
  %else
    mov  r10b, %3
  %endif
    call hw_st%1
    pop  r10
    pop  r11
%endmacro
%macro HWRMW 4                           ; HWRMW op(and|or), width, [mem], imm
    push r11
    push r10
    lea  r11, %3
    push r11
    call hw_ld%2
    mov  r10, r11
  %if %2 == 32
    %1   r10d, %4
  %elif %2 == 16
    %1   r10w, %4
  %else
    %1   r10b, %4
  %endif
    pop  r11
    call hw_st%2
    pop  r10
    pop  r11
%endmacro
%macro HWTEST 3                          ; HWTEST width, [mem], imm → flags
    push r11
    lea  r11, %2
    call hw_ld%1
  %if %1 == 32
    test r11d, %3
  %elif %1 == 16
    test r11w, %3
  %else
    test r11b, %3
  %endif
    pop  r11                             ; pop leaves the flags alone
%endmacro

