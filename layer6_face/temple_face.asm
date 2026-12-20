; temple_face.asm — TempleOS as a face (HOST projection), METAL only.
;
; Josef's hdgl-faces design (josefkulovany.com/demo/8.7.26 - The Commodore
; (64)/Faces, stage2_faces.asm `z`): the substrate settles, leaves its
; coordinates in the phi-bridge mailbox at 0x50000, then hands the machine
; to the full TempleOS (HolyC, graphics, everything) through the BIOS.
;
;   temple          mailbox, then INT 18h: the BIOS boots the next boot device
;                   (TempleOS CD/DVD, or a disk with TempleOS installed)
;   temple 81       mailbox, then chain-load the boot sector of BIOS drive 0x81
;                   (TempleOS installed on the second hard disk)
;
; Mailbox at 0x50000 (all little-endian):
;   +0  dd settle   = lattice slot 0          +4  dd ">MAP" (0x50414D3E) ready tag
;   +8  dd u = 1 (RUNNING -> HOST edge)        +12 dd 0
;   +16 dq genome64 (Layer 5 basin; 0 if `genome` was never run)
;   +24 dq face key = FOLD(settle, genome64, TSC): TempleOS's own private
;          coordinate for this session (different every boot)
;   +32 dq TSC at hand-off
; From HolyC:  U32 *m = 0x50000; "%08X %08X\n", m[0], m[1];
;
; The hand-off: long mode -> 32-bit compatibility -> paging and LME off ->
; 16-bit protected -> real mode, BIOS interrupt table, interrupts on.
; Nothing of the substrate stays running: TempleOS owns the machine until
; the next reboot.

TF_STUB  equ 0x7000                     ; real-mode trampoline (below 0x7C00)
TF_MBOX  equ 0x50000

tf_cmd:                                  ; rsi = rest of the line
    push rbx
    push r12
    xor  r12d, r12d                      ; 0 = INT 18h, else BIOS drive
.sp:
    cmp  byte [rsi], ' '
    jne  .hx
    inc  rsi
    jmp  .sp
.hx:                                     ; optional hex drive number
    movzx eax, byte [rsi]
    sub  eax, '0'
    cmp  eax, 9
    jbe  .d
    movzx eax, byte [rsi]
    or   eax, 0x20
    sub  eax, 'a' - 10
    cmp  eax, 10
    jb   .go
    cmp  eax, 15
    ja   .go
.d:
    shl  r12d, 4
    or   r12d, eax
    inc  rsi
    jmp  .hx
.go:
    and  r12d, 0xFF
    ; mailbox
    mov  edi, TF_MBOX
    mov  eax, [rel sub_lattice]
    mov  [rdi], eax
    mov  dword [rdi + 4], 0x50414D3E
    mov  dword [rdi + 8], 1
    mov  dword [rdi + 12], 0
    mov  rbx, [rel pp_res_genome64]
    mov  [rdi + 16], rbx
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    mov  [rdi + 32], rax
    ; FOLD (HDGL-SQL's multiply-free sign round), 4 rounds:
    ;   b ^= ROTL(a,21); a += ROTL(b,13) + k; b ^= ROTL(a,34); a += b
    mov  r8, rax                         ; k = TSC
    mov  r9d, [rdi]                      ; a = settle
    mov  r10, rbx                        ; b = genome64
    mov  ecx, 4
.f:
    mov  r11, r9
    rol  r11, 21
    xor  r10, r11
    mov  r11, r10
    rol  r11, 13
    add  r11, r8
    add  r9, r11
    mov  r11, r9
    rol  r11, 34
    xor  r10, r11
    add  r9, r10
    dec  ecx
    jnz  .f
    mov  [rdi + 24], r9
    ; tell the console
    lea  rsi, [rel tf_m1]
    call sub_puts
    mov  eax, [TF_MBOX]
    call sub_puthex32
    lea  rsi, [rel tf_m2]
    call sub_puts
    mov  rax, [TF_MBOX + 16]
    call tf_hex64
    lea  rsi, [rel tf_m3]
    call sub_puts
    mov  rax, [TF_MBOX + 24]
    call tf_hex64
    lea  rsi, [rel tf_m4]
    test r12d, r12d
    jz   .say
    lea  rsi, [rel tf_m5]
.say:
    call sub_puts
    test r12d, r12d
    jz   .cp
    mov  eax, r12d
    call sub_puthex32
    mov  al, 10
    call sub_putc
.cp:
    ; trampoline to 0x7000
    cli
    lea  rsi, [rel tf_stub]
    mov  edi, TF_STUB
    mov  ecx, tf_stub_end - tf_stub
    rep  movsb
    mov  eax, TF_STUB + (tf_drive - tf_stub)
    mov  [rax], r12b
    mov  eax, TF_STUB + (tf_gdtr - tf_stub)
    lgdt [rax]
    push qword 0x08                      ; 32-bit code
    mov  eax, TF_STUB + (tf_pm32 - tf_stub)
    push rax
    retfq

tf_hex64:                                ; rax → "0x" + 16 hex digits
    push rbx
    push rcx
    mov  rbx, rax
    mov  al, '0'
    call sub_putc
    mov  al, 'x'
    call sub_putc
    mov  ecx, 16
.l: rol  rbx, 4
    mov  eax, ebx
    and  eax, 15
    add  eax, '0'
    cmp  eax, '9'
    jbe  .p
    add  eax, 7
.p: push rcx
    call sub_putc
    pop  rcx
    dec  ecx
    jnz  .l
    pop  rcx
    pop  rbx
    ret

; ── copied to TF_STUB and run there ────────────────────────────────────────
tf_stub:
    align 8, db 0
tf_gdt:
    dq 0
    dq 0x00CF9A000000FFFF                ; 0x08 32-bit code, flat
    dq 0x00009A000000FFFF                ; 0x10 16-bit code, base 0, 64 KB
    dq 0x000092000000FFFF                ; 0x18 16-bit data, base 0, 64 KB
tf_gdtr:                                 ; loaded from long mode: 8-byte base
    dw 4 * 8 - 1
    dq TF_STUB + (tf_gdt - tf_stub)
tf_ivtr:
    dw 0x3FF
    dd 0
tf_drive:
    db 0
    align 4, db 0
tf_dap:                                  ; INT 13h AH=42h packet: LBA 0 -> 0:7C00
    db 16, 0
    dw 1
    dw 0x7C00, 0
    dq 0
[bits 32]
tf_pm32:
    mov  eax, cr0
    and  eax, 0x7FFFFFFF                 ; paging off: leaves long mode
    mov  cr0, eax
    mov  ecx, 0xC0000080
    rdmsr
    and  eax, ~0x100                     ; EFER.LME off
    wrmsr
    mov  eax, cr4
    and  eax, ~0x20                      ; PAE off
    mov  cr4, eax
    xor  eax, eax
    mov  cr3, eax
    jmp  0x10:(TF_STUB + (tf_pm16 - tf_stub))
[bits 16]
tf_pm16:
    mov  ax, 0x18
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  fs, ax
    mov  gs, ax
    mov  eax, cr0
    and  eax, ~1                         ; protection off: real mode
    mov  cr0, eax
    jmp  0x0000:(TF_STUB + (tf_rm - tf_stub))
tf_rm:
    xor  ax, ax
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  fs, ax
    mov  gs, ax
    mov  sp, TF_STUB - 16
    lidt [TF_STUB + (tf_ivtr - tf_stub)]
    sti
    mov  dl, [TF_STUB + (tf_drive - tf_stub)]
    test dl, dl
    jz   .next
    mov  si, TF_STUB + (tf_dap - tf_stub)
    mov  ah, 0x42
    int  0x13
    jc   .next
    cmp  word [0x7DFE], 0xAA55
    jne  .next
    jmp  0x0000:0x7C00                   ; dl = the drive, as a BIOS would
.next:
    int  0x18                            ; BIOS: next boot device
    int  0x19
.h: hlt
    jmp  .h
[bits 64]
tf_stub_end:

tf_m1: db "[temple] phi-bridge mailbox at 0x50000: settle ",0
tf_m2: db "  genome64 ",0
tf_m3: db "  face key ",0
tf_m4: db 10,"[temple] handing the machine to TempleOS: BIOS next boot device (INT 18h)",10,0
tf_m5: db 10,"[temple] handing the machine to TempleOS on BIOS drive ",0
