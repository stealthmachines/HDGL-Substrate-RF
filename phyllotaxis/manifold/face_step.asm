; face_step.asm — one contract for stepping a face's own CPU code inside the
; substrate, hardware agnostic (playbook FACES.md, HDGL-fabric Omega graph).
;
;   face_step(face, budget): run the face's code for at most `budget`
;   instructions (one lattice tick's share), then come back. Whatever the
;   face asks of the outside world arrives as a request to an Omega node the
;   substrate presents; the face never touches real hardware.
;
; Backends are accelerators of this one contract, chosen per machine:
;   FB_STEP  portable stepper (this file): runs on any CPU the substrate runs
;            on; the reference behaviour every other backend must match.
;   FB_VMX   Intel VT-x (later)     FB_SVM  AMD SVM (later)
;
; The face's view of the machine (its "body"), all of it substrate memory:
;   real-mode registers, flags, a 64 KB memory window (CS = DS = ES = SS),
;   and its Omega nodes, reached by port number:
;     0xE9  console node: a byte out = a character on the substrate console
;     0xEA  lattice node: IN reads the low byte of the lattice's slot 0
;           (the face sees the substrate breathing), OUT is ignored
;   HLT ends the face's share of this tick (it yields; the substrate ticks).
;
; Portable stepper: a real-mode x86 subset, enough for a face's first light.
; Unknown opcodes stop the face (fs_fault), they never touch the machine.

section .text
FB_STEP     equ 1
%ifdef HDGL_METAL
fs_mem      equ 0x0CB0000                ; metal: the face's 64 KB window (free RAM)
%endif

; face body layout (offsets)
FB_AX       equ 0                        ; ax cx dx bx sp bp si di (word each)
FB_CX       equ 2
FB_DX       equ 4
FB_BX       equ 6
FB_SP       equ 8
FB_BP       equ 10
FB_SI       equ 12
FB_DI       equ 14
FB_IP       equ 16
FB_FL       equ 18                       ; bit 0 CF, bit 6 ZF, bit 7 SF
FB_STATE    equ 20                       ; 0 run, 1 halted this tick, 2 stopped
FB_BACK     equ 24                       ; backend
FB_MEM      equ 32                       ; qword: base of the 64 KB window
FB_STEPS    equ 40                       ; qword: instructions so far
FB_OUTN     equ 48                       ; console bytes so far
FB_SZ       equ 64

; face_step: rdi = body, ecx = budget → eax = instructions run this call
face_step:
    cmp  dword [rdi + FB_BACK], FB_STEP
    je   fs_step
%ifdef HDGL_METAL
    cmp  dword [rdi + FB_BACK], FB_VMX
    je   vx_step
%ifndef NO_OVERLORD
    cmp  dword [rdi + FB_BACK], FB_GX     ; the gateless gate: rfOS steps it
    je   gx_step
%endif
%endif
    xor  eax, eax
    ret

; ── the portable stepper ────────────────────────────────────────────────────
fs_step:
    push rbx
    push r12
    push r13
    push r14
    mov  r12, rdi                        ; body
    mov  r13d, ecx                       ; budget
    xor  r14d, r14d                      ; run
    cmp  dword [r12 + FB_STATE], 2
    je   .out
    mov  dword [r12 + FB_STATE], 0
.next:
    cmp  r14d, r13d
    jae  .out
    inc  r14d
    inc  qword [r12 + FB_STEPS]
    mov  rbx, [r12 + FB_MEM]
    movzx eax, word [r12 + FB_IP]
    movzx ecx, byte [rbx + rax]          ; opcode
    inc  ax
    mov  [r12 + FB_IP], ax
    ; B8+r: mov r16, imm16
    mov  edx, ecx
    and  edx, 0xF8
    cmp  edx, 0xB8
    je   .movw
    cmp  edx, 0xB0
    je   .movb
    cmp  edx, 0x40
    je   .inc
    cmp  edx, 0x48
    je   .dec
    cmp  ecx, 0xAC
    je   .lodsb
    cmp  ecx, 0xE6
    je   .outi
    cmp  ecx, 0xEE
    je   .outd
    cmp  ecx, 0xE4
    je   .ini
    cmp  ecx, 0xEC
    je   .ind
    cmp  ecx, 0x3C
    je   .cmpi
    cmp  ecx, 0x74
    je   .jz
    cmp  ecx, 0x75
    je   .jnz
    cmp  ecx, 0xEB
    je   .jmp
    cmp  ecx, 0xE2
    je   .loop
    cmp  ecx, 0xF4
    je   .hlt
    cmp  ecx, 0x90
    je   .next
    ; anything else: the face stops (it never reaches the machine)
    mov  dword [r12 + FB_STATE], 2
    jmp  .out
.movw:
    and  ecx, 7
    movzx eax, word [r12 + FB_IP]
    mov  dx, [rbx + rax]
    mov  [r12 + rcx*2], dx
    add  word [r12 + FB_IP], 2
    jmp  .next
.movb:                                   ; B0..B3 al cl dl bl (low bytes only)
    and  ecx, 3
    movzx eax, word [r12 + FB_IP]
    mov  dl, [rbx + rax]
    mov  [r12 + rcx*2], dl
    inc  word [r12 + FB_IP]
    jmp  .next
.inc:
    and  ecx, 7
    inc  word [r12 + rcx*2]
    call .zf
    jmp  .next
.dec:
    and  ecx, 7
    dec  word [r12 + rcx*2]
    call .zf
    jmp  .next
.zf:                                     ; ZF from the word at [r12+rcx*2]
    and  word [r12 + FB_FL], ~0x40
    cmp  word [r12 + rcx*2], 0
    jne  .zr
    or   word [r12 + FB_FL], 0x40
.zr:ret
.lodsb:
    movzx eax, word [r12 + FB_SI]
    mov  dl, [rbx + rax]
    mov  [r12 + FB_AX], dl
    inc  word [r12 + FB_SI]
    jmp  .next
.outi:
    movzx eax, word [r12 + FB_IP]
    movzx edx, byte [rbx + rax]
    inc  word [r12 + FB_IP]
    jmp  .out_dx
.outd:
    movzx edx, word [r12 + FB_DX]
.out_dx:
    mov  al, [r12 + FB_AX]
    call fs_node_out
    jmp  .next
.ini:
    movzx eax, word [r12 + FB_IP]
    movzx edx, byte [rbx + rax]
    inc  word [r12 + FB_IP]
    jmp  .in_dx
.ind:
    movzx edx, word [r12 + FB_DX]
.in_dx:
    call fs_node_in
    mov  [r12 + FB_AX], al
    jmp  .next
.cmpi:
    movzx eax, word [r12 + FB_IP]
    mov  dl, [rbx + rax]
    inc  word [r12 + FB_IP]
    and  word [r12 + FB_FL], ~0x41
    cmp  [r12 + FB_AX], dl
    jne  .c1
    or   word [r12 + FB_FL], 0x40
.c1:jae  .next
    or   word [r12 + FB_FL], 1
    jmp  .next
.jz:
    test word [r12 + FB_FL], 0x40
    jnz  .jmp
    inc  word [r12 + FB_IP]
    jmp  .next
.jnz:
    test word [r12 + FB_FL], 0x40
    jz   .jmp
    inc  word [r12 + FB_IP]
    jmp  .next
.jmp:
    movzx eax, word [r12 + FB_IP]
    movsx edx, byte [rbx + rax]
    inc  ax
    add  ax, dx
    mov  [r12 + FB_IP], ax
    jmp  .next
.loop:
    dec  word [r12 + FB_CX]
    jnz  .jmp
    inc  word [r12 + FB_IP]
    jmp  .next
.hlt:
    mov  dword [r12 + FB_STATE], 1       ; this tick's share is done
.out:
    mov  eax, r14d
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── the face's Omega nodes ──────────────────────────────────────────────────
; fs_node_out: edx = node (port), al = byte, r12 = body
fs_node_out:
    cmp  edx, 0xE9
    jne  .x
    inc  dword [r12 + FB_OUTN]
    jmp  sub_putc
.x: ret
; fs_node_in: edx = node (port) → al
fs_node_in:
    xor  eax, eax
    cmp  edx, 0xEA
    jne  .x
    mov  eax, [rel sub_lattice]          ; slot 0 of the live lattice
.x: ret

; ── `moire [ticks]`: a face's first light, stepped inside the lattice ticks ──
; The demo face (below) is real-mode machine code. Each lattice tick the
; substrate ticks first, then the face gets FS_SHARE instructions; the face
; prints a line on its console node, reads the lattice node and yields with
; HLT. Shows: ticks, instructions, the backend, and that the substrate
; never stopped.
FS_SHARE    equ 4096                     ; a share: until the face yields (HLT), at most this many steps

moire_cmd:
    push rbx
    push r12
    add  rsi, 5                          ; past "moire"
%ifdef HDGL_METAL
%ifndef NO_OVERLORD
.sp:cmp  byte [rsi], ' '
    jne  .tw
    inc  rsi
    jmp  .sp
.tw:cmp  dword [rsi], 'rfos'             ; rfOS as a face (face_rfos.asm)
    jne  .tt
    add  rsi, 4
    pop  r12
    pop  rbx
    jmp  rf_face
.tt:cmp  dword [rsi], 'temp'
    jne  .nt
    cmp  dword [rsi + 4], 'leos'
    jne  .nt
    add  rsi, 8
    pop  r12
    pop  rbx
    push rsi                             ; "field": TempleOS's ISO as a field
    call ff_word                         ;   (face_field.asm), nothing run
    cmp  eax, 'holy'                     ; "holyc <program>": HolyC lowered to
    je   .th                             ;   L_i(z) gate words (face_holyc.asm)
    mov  edx, eax                        ; "let": its ISO let be, into the gate
    and  edx, 0xFFFFFF
    cmp  edx, 'let'
    je   .tl
    cmp  eax, 'fiel'
    pop  rax
    jne  .tc
    call ff_skip
    jmp  ft_cmd
.th:pop  rax
    call ff_skip
    jmp  hz_cmd
.tl:pop  rax
    call ff_skip
    jmp  hz_let
.tc:mov  rsi, rax
    jmp  tf_cmd
.nt:
%endif
%endif
    mov  byte [rel fs_want_vmx], 0
    push rsi
.o: cmp  byte [rsi], 0
    je   .od
    cmp  word [rsi], 'vm'
    jne  .on
    cmp  byte [rsi + 2], 'x'
    jne  .on
    mov  byte [rel fs_want_vmx], 1
.on:inc  rsi
    jmp  .o
.od:pop  rsi
    call rf_parse_num
    mov  ebx, eax                        ; ticks
    cmp  ebx, -1
    jne  .n
    mov  ebx, 32
.n:
    ; body
    lea  rdi, [rel fs_body]
    mov  ecx, FB_SZ / 4
    xor  eax, eax
    rep  stosd
    mov  dword [rel fs_body + FB_BACK], FB_STEP
%ifdef HDGL_METAL
    mov  eax, fs_mem
%else
    lea  rax, [rel fs_mem]
%endif
    mov  [rel fs_body + FB_MEM], rax
    mov  word [rel fs_body + FB_SP], 0xFFFE
    ; load the face's code at 0x0100 of its window
    lea  rsi, [rel fs_demo]
    lea  rdi, [rax + 0x100]
    mov  ecx, fs_demo_end - fs_demo
    rep  movsb
    mov  word [rel fs_body + FB_IP], 0x100
    lea  rsi, [rel fs_m0]
%ifdef HDGL_METAL
    cmp  byte [rel fs_want_vmx], 0
    je   .bk
    lea  rdi, [rel fs_body]
    call vx_open
    lea  rsi, [rel fs_m0n]
    test eax, eax
    jz   .bk
    mov  dword [rel fs_body + FB_BACK], FB_VMX
    lea  rsi, [rel fs_m0v]
.bk:
%endif
    call sub_puts
    xor  r12d, r12d                      ; ticks done
.t:
    cmp  r12d, ebx
    jae  .done
    lea  rdi, [rel sub_lattice]          ; the body breathes first
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    lea  rdi, [rel fs_body]
    mov  ecx, FS_SHARE
    call face_step
    inc  r12d
    cmp  dword [rel fs_body + FB_STATE], 2
    jne  .t
.done:
%ifdef HDGL_METAL
    cmp  dword [rel fs_body + FB_BACK], FB_VMX
    jne  .nv
    call vx_close
.nv:
%endif
    lea  rsi, [rel fs_m1]
    call sub_puts
    mov  eax, r12d
    call sub_putdec
    lea  rsi, [rel fs_m2]
    call sub_puts
    mov  rax, [rel fs_body + FB_STEPS]
    call sub_putdec
    lea  rsi, [rel fs_m3]
    call sub_puts
    mov  eax, [rel fs_body + FB_OUTN]
    call sub_putdec
    lea  rsi, [rel fs_m4]
    cmp  dword [rel fs_body + FB_STATE], 2
    jne  .p
    lea  rsi, [rel fs_m5]
.p: call sub_puts
    pop  r12
    pop  rbx
    ret

; the demo face: real-mode bytes, run by whichever backend the machine has
;   (org 0x100)  mov si,msg / l: lodsb / cmp al,0 / jz d / out 0xE9,al / jmp l
;   d: in al,0xEA / hlt / mov si,msg / jmp l        msg: "face> moire\n",0
fs_demo:
    db 0xBE, 0x14, 0x01                  ; mov si, 0x0114
    db 0xAC                              ; lodsb
    db 0x3C, 0x00                        ; cmp al, 0
    db 0x74, 0x04                        ; jz +4
    db 0xE6, 0xE9                        ; out 0xE9, al
    db 0xEB, 0xF7                        ; jmp lodsb
    db 0xE4, 0xEA                        ; in al, 0xEA  (the lattice node)
    db 0xF4                              ; hlt: yield this tick
    db 0xBE, 0x14, 0x01                  ; mov si, 0x0114
    db 0xEB, 0xEF                        ; jmp lodsb
    db "face> moire of the substrate, stepped inside its tick", 10, 0
fs_demo_end:

fs_m0: db "[face] demo face, real-mode code, portable stepper backend; the lattice ticks before every share",10,0
fs_m0v: db "[face] demo face, real-mode code, VT-x backend (same contract, same Omega nodes); the lattice ticks before every share",10,0
fs_m0n: db "[face] no usable VT-x on this machine: portable stepper backend instead; the lattice ticks before every share",10,0
fs_m1: db 10,"[face] ",0
fs_m2: db " lattice ticks, ",0
fs_m3: db " face steps (stepper: instructions; VT-x: exits), ",0
fs_m4: db " console bytes; the face yielded every tick and never left the substrate",10,0
fs_m5: db " console bytes; the face stopped on an instruction it may not run",10,0

section .bss
alignb 8
fs_body: resb FB_SZ
fs_want_vmx: resb 1
%ifndef HDGL_METAL
alignb 16
fs_mem:  resb 65536                      ; the demo face's own 64 KB
%endif
section .text
