; vmx_face.asm — FB_VMX: the Intel VT-x accelerator of face_step (METAL only).
;
; Same contract, same body, same Omega nodes as the portable stepper: the face's
; own code runs natively in VMX non-root mode (unrestricted guest + EPT), the
; substrate stays root on the one core. Every port the face touches exits to
; the substrate (fs_node_out / fs_node_in answer it); HLT ends its share of the
; tick; the VMX preemption timer ends it too, so a face that never yields still
; gives the core back. VMX is switched on for a face session and off after it
; (the BIOS thunk needs real mode, which VMX root forbids).
;
; Only an accelerator: the doctrine and the face never depend on it (FACES.md).

FB_VMX      equ 2

VX_EPT      equ 0x0CC0000                ; EPT PML4, PDPT, PD, PT (4 × 4 KB)
VX_ON       equ 0x0CC4000                ; VMXON region
VX_VMCS     equ 0x0CC5000                ; the face's VMCS
VX_TSS      equ 0x0CC6000                ; host TSS (VMX needs a host TR)
VX_GDT      equ 0x0CC7000                ; host GDT: the runtime's 0x08/0x10 + TSS 0x18
VX_FPH      equ 0x0CC8000                ; the substrate's x87/SSE state while a face runs
VX_FPG      equ 0x0CC8200                ; the face's own x87/SSE state
VX_SLICE    equ 0x4000                   ; preemption timer per share (TSC >> rate)
VX_EXIT_CAP equ 0x4000                   ; exits in one share before it ends anyway

%macro VMW 2                             ; field, value (register or immediate)
    mov  rax, %2
    mov  edx, %1
    GVW  rax
%endmacro
; GVR reg / GVW reg (field in rdx): the VMCS under VT-x; rfOS's own record of
; the face when the gateless stepper runs it (face_gateless.asm)
%macro GVR 1
%ifndef NO_OVERLORD
    cmp  byte [rel gx_on], 0
    jne  %%g
%endif
    vmread %1, rdx
%ifndef NO_OVERLORD
    jmp  %%d
%%g:
  %ifidni %1, rax
    call gx_vmr
  %else
    push rax
    call gx_vmr
    mov  %1, rax
    pop  rax
  %endif
%%d:
%endif
%endmacro
%macro GVW 1
%ifndef NO_OVERLORD
    cmp  byte [rel gx_on], 0
    jne  %%g
%endif
    vmwrite rdx, %1
%ifndef NO_OVERLORD
    jmp  %%d
%%g:
  %ifidni %1, rax
    call gx_vmw
  %else
    push rax
    mov  rax, %1
    call gx_vmw
    pop  rax
  %endif
%%d:
%endif
%endmacro

; vx_ctl: eax = wanted bits, ecx = capability MSR → eax adjusted (must-be-1 in,
; may-be-1 only)
vx_ctl:
    push rbx
    mov  ebx, eax
    rdmsr
    or   ebx, eax
    and  ebx, edx
    mov  eax, ebx
    pop  rbx
    ret

; vx_open: eax = 1 if VMX is on with a fresh VMCS for the body at rdi
vx_open:
    push rbx
    push r12
    mov  r12, rdi
    mov  eax, 1
    cpuid
    bt   ecx, 5
    jnc  .no
    mov  ecx, 0x3A
    rdmsr
    and  eax, 5
    cmp  eax, 5
    jne  .no
    ; host GDT with a TSS (copy the runtime's code/data descriptors)
    sgdt [rel vx_gdt_save]
    mov  rax, cr0                        ; the substrate's own CR0/CR4, put back by vx_close
    mov  [rel vx_cr0_save], rax
    mov  rax, cr4
    mov  [rel vx_cr4_save], rax
    HWIN al, 0x21                        ; PIC masks: the machine's interrupts stay out of the session
    mov  [rel vx_pic], al
    HWIN al, 0xA1
    mov  [rel vx_pic + 1], al
    mov  al, 0xFF
    HWOUT 0x21, al
    HWOUT 0xA1, al
    mov  byte [rel vx_saved], 1
    cmp  byte [rel vx_keep], 0           ; resuming a kept face: its x87/SSE is still at VX_FPG
    jne  .fpk
    mov  eax, VX_FPH                     ; the face gets a fresh x87/SSE of its own
    fxsave [rax]
    fninit
    mov  eax, VX_FPG
    fxsave [rax]
    mov  dword [rax + 24], 0x1F80        ; MXCSR at reset
    mov  eax, VX_FPH
    fxrstor [rax]
.fpk:
    mov  rsi, [rel vx_gdt_save + 2]
    mov  edi, VX_GDT
    mov  ecx, 3
    rep  movsq
    mov  edi, VX_TSS
    xor  eax, eax
    mov  ecx, 0x68 / 4
    rep  stosd
    mov  rax, VX_TSS
    mov  word [VX_GDT + 0x18], 0x67      ; limit
    mov  [VX_GDT + 0x1A], ax             ; base 15:0
    shr  rax, 16
    mov  [VX_GDT + 0x1C], al             ; base 23:16
    mov  byte [VX_GDT + 0x1D], 0x89      ; present, 64-bit TSS (available)
    mov  byte [VX_GDT + 0x1E], 0
    mov  [VX_GDT + 0x1F], ah             ; base 31:24
    mov  qword [VX_GDT + 0x20], 0        ; base 63:32, reserved
    mov  word [rel vx_gdtr], 0x27
    mov  qword [rel vx_gdtr + 2], VX_GDT
    lgdt [rel vx_gdtr]
    mov  ax, 0x18
    ltr  ax
    ; CR0.NE and CR4.VMXE, as VMX operation requires
    mov  rax, cr0
    or   eax, 0x20
    mov  cr0, rax
    mov  rax, cr4
    bts  rax, 13
    mov  cr4, rax
    ; VMXON and VMCS regions: revision id first
    mov  ecx, 0x480
    rdmsr
    and  eax, 0x7FFFFFFF
    mov  [rel vx_rev], eax
    mov  edi, VX_ON
    push rax
    xor  eax, eax
    mov  ecx, 2048
    cmp  byte [rel vx_keep], 0
    je   .z
    mov  ecx, 1024                       ; kept face: its VMCS stays as VMCLEAR left it
.z:
    rep  stosd                           ; VX_ON and VX_VMCS zeroed
    pop  rax
    mov  [VX_ON], eax
    cmp  byte [rel vx_keep], 0
    jne  .rk
    mov  [VX_VMCS], eax
.rk:
    mov  qword [rel vx_tmp], VX_ON
    vmxon [rel vx_tmp]
    jc   .fail
    jz   .fail
    mov  byte [rel vx_on], 1
    mov  qword [rel vx_tmp], VX_VMCS
    vmclear [rel vx_tmp]
    vmptrld [rel vx_tmp]
    jc   .fail
    jz   .fail
    cmp  byte [rel vx_keep], 0
    jne  .kept
    mov  byte [rel vx_alive], 0          ; a fresh VMCS: no kept face any more
    call vx_ept
    call vx_fill
.kept:
    mov  byte [rel vx_launched], 0
    mov  eax, 1
    jmp  .x
.fail:
    call vx_close
.no:
    xor  eax, eax
.x: pop  r12
    pop  rbx
    ret

vx_close:
    cmp  byte [rel vx_on], 0
    je   .c
    mov  qword [rel vx_tmp], VX_VMCS     ; the face's state written back to its VMCS region
    vmclear [rel vx_tmp]
    vmxoff
    mov  byte [rel vx_on], 0
.c: mov  rax, cr4
    btr  rax, 13
    mov  cr4, rax
    ; leave no trace of the session: the substrate's own GDT (a VM exit also
    ; sets its limit to 0xFFFF), CR0 and CR4 exactly as they were before vx_open,
    ; so the BIOS thunk (Overlord disk writes) drops to real mode from a clean state
    cmp  byte [rel vx_saved], 0
    je   .d
    lgdt [rel vx_gdt_save]
    mov  rax, [rel vx_cr4_save]
    btr  rax, 13
    mov  cr4, rax
    mov  rax, [rel vx_cr0_save]
    mov  cr0, rax
    mov  al, [rel vx_pic]
    HWOUT 0x21, al
    mov  al, [rel vx_pic + 1]
    HWOUT 0xA1, al
    mov  byte [rel vx_saved], 0
.d: ret

; EPT: guest-physical 0..64 KB → the body's window (16 pages, write-back)
vx_ept:
    mov  edi, VX_EPT
    xor  eax, eax
    mov  ecx, 4096
    rep  stosd
    mov  qword [VX_EPT], VX_EPT + 0x1000 + 7
    mov  qword [VX_EPT + 0x1000], VX_EPT + 0x2000 + 7
    mov  qword [VX_EPT + 0x2000], VX_EPT + 0x3000 + 7
    mov  rax, [r12 + FB_MEM]
    or   rax, 7 | (6 << 3)               ; R W X, memory type WB
    xor  ecx, ecx
.p: mov  [VX_EPT + 0x3000 + rcx*8], rax
    add  rax, 0x1000
    inc  ecx
    cmp  ecx, 16
    jb   .p
    ret

; vx_fill: controls, guest state (real mode at the body's CS:IP), host state
vx_fill:
    push rbx
    ; which capability MSRs: the TRUE ones when IA32_VMX_BASIC bit 55 says so
    mov  ecx, 0x480
    rdmsr
    xor  ebx, ebx
    bt   edx, 23
    jnc  .t
    mov  ebx, 0x0C                       ; 0x481.. → 0x48D..
.t:
    mov  eax, (1 << 6) | 1               ; pin: preemption timer + real interrupts exit (never reach the face)
    lea  ecx, [rbx + 0x481]
    call vx_ctl
    VMW  0x4000, rax
    mov  eax, (1 << 7) | (1 << 24) | (1 << 31) ; HLT exit, all I/O exits, secondary
    lea  ecx, [rbx + 0x482]
    call vx_ctl
    VMW  0x4002, rax
    mov  eax, (1 << 1) | (1 << 7)        ; secondary: EPT, unrestricted guest
    mov  ecx, 0x48B
    call vx_ctl
    VMW  0x401E, rax
    mov  eax, (1 << 9) | (1 << 15) | (1 << 20) | (1 << 21) | (1 << 22) ; exit: host 64-bit, ack interrupt, save/load EFER, save timer
    lea  ecx, [rbx + 0x483]
    call vx_ctl
    VMW  0x400C, rax
    mov  eax, 1 << 15                    ; entry: load the face's EFER (not 64-bit yet)
    lea  ecx, [rbx + 0x484]
    call vx_ctl
    VMW  0x4012, rax
    VMW  0x4004, 0                       ; exception bitmap
    VMW  0x400A, 0
    VMW  0x400E, 0
    VMW  0x4010, 0
    VMW  0x4014, 0
    VMW  0x4016, 0
    mov  rax, VX_EPT | (3 << 3) | 6      ; 4-level walk, WB
    VMW  0x201A, rax
    VMW  0x2800, -1                      ; VMCS link pointer
    VMW  0x2802, 0                       ; guest DEBUGCTL
    VMW  0x2806, 0                       ; guest EFER
    mov  ecx, 0xC0000080
    rdmsr
    shl  rdx, 32
    or   rax, rdx
    VMW  0x2C02, rax                     ; host EFER
    ; guest: real mode, all segments base 0 limit 64 KB
    xor  ecx, ecx
.seg:
    lea  edx, [0x0800 + rcx*2]
    xor  eax, eax
    vmwrite rdx, rax                     ; selector 0
    lea  edx, [0x4800 + rcx*2]
    mov  eax, 0xFFFF
    vmwrite rdx, rax                     ; limit
    lea  edx, [0x6806 + rcx*2]
    xor  eax, eax
    vmwrite rdx, rax                     ; base
    lea  edx, [0x4814 + rcx*2]
    mov  eax, 0x93                       ; data, accessed
    cmp  ecx, 1
    jne  .ar
    mov  eax, 0x9B                       ; CS: code, accessed
.ar:vmwrite rdx, rax
    inc  ecx
    cmp  ecx, 6
    jb   .seg
    VMW  0x080C, 0                       ; LDTR: unusable
    VMW  0x480C, 0
    VMW  0x6812, 0
    VMW  0x4820, 0x10000
    VMW  0x080E, 0                       ; TR: busy 32-bit TSS
    VMW  0x480E, 0xFFFF
    VMW  0x6814, 0
    VMW  0x4822, 0x8B
    VMW  0x4810, 0xFFFF                  ; GDTR, IDTR
    VMW  0x6816, 0
    VMW  0x4812, 0x3FF
    VMW  0x6818, 0
    mov  ecx, 0x486                      ; CR0: the fixed bits, minus PE/PG
    rdmsr
    and  eax, ~0x80000001
    or   eax, 0x30                       ; ET, NE
    VMW  0x6800, rax
    VMW  0x6004, 0x10                    ; what the face reads back
    VMW  0x6000, 0x20                    ; we own NE
    VMW  0x6802, 0
    mov  ecx, 0x488
    rdmsr
    VMW  0x6804, rax                     ; CR4: VMXE as required
    VMW  0x6006, 0
    VMW  0x6002, 0x2000
    VMW  0x681A, 0x400                   ; DR7
    movzx eax, word [r12 + FB_SP]
    VMW  0x681C, rax
    movzx eax, word [r12 + FB_IP]
    VMW  0x681E, rax
    VMW  0x6820, 2                       ; RFLAGS
    VMW  0x6822, 0
    VMW  0x4824, 0                       ; interruptibility
    VMW  0x4826, 0                       ; active
    VMW  0x482A, 0
    VMW  0x6824, 0
    VMW  0x6826, 0
    ; host
    mov  rax, cr0
    VMW  0x6C00, rax
    mov  rax, cr3
    VMW  0x6C02, rax
    mov  rax, cr4
    VMW  0x6C04, rax
    VMW  0x0C00, 0x10
    VMW  0x0C02, 0x08
    VMW  0x0C04, 0x10
    VMW  0x0C06, 0x10
    VMW  0x0C08, 0
    VMW  0x0C0A, 0
    VMW  0x0C0C, 0x18
    VMW  0x6C06, 0
    VMW  0x6C08, 0
    VMW  0x6C0A, VX_TSS
    VMW  0x6C0C, VX_GDT
    sidt [rel vx_tmp]
    mov  rax, [rel vx_tmp + 2]
    VMW  0x6C0E, rax
    VMW  0x4C00, 0
    VMW  0x6C10, 0
    VMW  0x6C12, 0
    lea  rax, [rel vx_exit]
    VMW  0x6C16, rax
    ; guest general registers start from the body
    lea  rdi, [rel vx_g]
    xor  eax, eax
    mov  ecx, 16
    rep  stosq
    movzx eax, word [r12 + FB_AX]
    mov  [rel vx_g], rax
    pop  rbx
    ret

; vx_step: rdi = body, ecx = budget (unused: the timer is the budget)
; → runs the face until it yields, the timer fires, or it stops.
vx_step:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  r12, rdi
    mov  [rel vx_body], rdi
    mov  dword [rel vx_sx], 0
    ; the share's time is set once: the timer keeps counting down across the
    ; exits inside the share (saved at each exit), and a cap on exits ends a share
    ; whose face keeps exiting (a port poll) even where the timer can't be saved
    mov  eax, VX_SLICE
%ifndef NO_OVERLORD
    cmp  byte [rel tf_mode], 0
    je   .sl
    mov  eax, TF_SLICE
.sl:
%endif
    mov  edx, 0x482E
    vmwrite rdx, rax
    mov  eax, VX_FPH                     ; swap x87/SSE: the face's in, ours kept
    fxsave [rax]
    mov  eax, VX_FPG
    fxrstor [rax]
.enter:
    inc  dword [rel vx_sx]
    cmp  dword [rel vx_sx], VX_EXIT_CAP
    ja   .out
%ifndef NO_OVERLORD
    cmp  byte [rel tf_mode], 0
    je   .ni
    call tf_inject                       ; the face's own interrupts, in face time
.ni:
%endif
    mov  [rel vx_host_rsp], rsp
    mov  rax, rsp
    mov  edx, 0x6C14
    vmwrite rdx, rax                     ; host RSP: this very stack
    ; guest registers in
    mov  rcx, [rel vx_g + 8]
    mov  rdx, [rel vx_g + 16]
    mov  rbx, [rel vx_g + 24]
    mov  rbp, [rel vx_g + 40]
    mov  rsi, [rel vx_g + 48]
    mov  rdi, [rel vx_g + 56]
    mov  r8,  [rel vx_g + 64]
    mov  r9,  [rel vx_g + 72]
    mov  r10, [rel vx_g + 80]
    mov  r11, [rel vx_g + 88]
    mov  r12, [rel vx_g + 96]
    mov  r13, [rel vx_g + 104]
    mov  r14, [rel vx_g + 112]
    mov  r15, [rel vx_g + 120]
    mov  rax, [rel vx_g]
    cmp  byte [rel vx_launched], 0
    jne  .res
    vmlaunch
    jmp  .bad
.res:
    vmresume
.bad:                                    ; entry refused
    mov  rsp, [rel vx_host_rsp]
    mov  r12, [rel vx_body]
    mov  edx, 0x4400
    vmread rax, rdx
    mov  [rel vx_err], eax
    mov  dword [r12 + FB_STATE], 2
    lea  rsi, [rel vx_m_err]
    call sub_puts
    mov  eax, [rel vx_err]
    call sub_putdec
    mov  al, 10
    call sub_putc
    jmp  .out

vx_exit:                                 ; rsp = host RSP, guest GPRs live
    mov  [rel vx_g], rax
    mov  [rel vx_g + 8], rcx
    mov  [rel vx_g + 16], rdx
    mov  [rel vx_g + 24], rbx
    mov  [rel vx_g + 40], rbp
    mov  [rel vx_g + 48], rsi
    mov  [rel vx_g + 56], rdi
    mov  [rel vx_g + 64], r8
    mov  [rel vx_g + 72], r9
    mov  [rel vx_g + 80], r10
    mov  [rel vx_g + 88], r11
    mov  [rel vx_g + 96], r12
    mov  [rel vx_g + 104], r13
    mov  [rel vx_g + 112], r14
    mov  [rel vx_g + 120], r15
    mov  byte [rel vx_launched], 1
    mov  r12, [rel vx_body]
    inc  qword [r12 + FB_STEPS]
    mov  edx, 0x4402
    vmread rax, rdx
    movzx eax, ax
%ifndef NO_OVERLORD
    push rax
    call tf_exit                         ; the TempleOS face's own exits first
    test eax, eax
    pop  rax
    jnz  vx_step.enter
%endif
    cmp  eax, 1                          ; a real interrupt: the machine's, not the face's
    je   .irq
    cmp  eax, 30
    je   .io
    cmp  eax, 12
    je   .hlt
    cmp  eax, 52
    je   .timer
    ; anything else stops the face, with the reason
    mov  [rel vx_err], eax
    mov  dword [r12 + FB_STATE], 2
    lea  rsi, [rel vx_m_exit]
    call sub_puts
    mov  eax, [rel vx_err]
    call sub_putdec
    cmp  dword [rel vx_err], 48          ; EPT: outside the face's memory
    jne  .nl
    lea  rsi, [rel vx_m_gpa]
    call sub_puts
    mov  edx, 0x2400
    vmread rax, rdx
    call sub_puthex32
.nl:
    mov  al, 10
    call sub_putc
    jmp  vx_step.out
.skip:                                   ; past the instruction that exited
    mov  edx, 0x440C
    vmread rcx, rdx
    mov  edx, 0x681E
    vmread rax, rdx
    add  rax, rcx
    vmwrite rdx, rax
    ret
.hlt:
    call .skip
    mov  edx, 0x4824                     ; HLT ends the STI shadow (sti; hlt idles):
    vmread rax, rdx                      ; the face can take its next interrupt at once
    and  eax, ~1
    vmwrite rdx, rax
    mov  dword [r12 + FB_STATE], 1
    jmp  vx_step.out
.timer:
    jmp  vx_step.out
.irq:                                    ; acknowledged on exit; end it at the PICs and go on
    inc  qword [rel vx_irqs]
    mov  al, 0x20
    HWOUT 0xA0, al
    HWOUT 0x20, al
    jmp  vx_step.enter
.io:
    mov  edx, 0x6400
    vmread rbx, rdx                      ; qualification
    call .skip
    mov  edx, ebx
    shr  edx, 16                         ; port
    test ebx, 8
    jnz  .in
    mov  al, [rel vx_g]
    call fs_node_out
    jmp  vx_step.enter
.in:
    call fs_node_in
    mov  [rel vx_g], al
    jmp  vx_step.enter

vx_step.out:
    mov  eax, VX_FPG                     ; swap back: the face's x87/SSE kept, ours in
    fxsave [rax]
    mov  eax, VX_FPH
    fxrstor [rax]
    mov  r12, [rel vx_body]
    mov  ax, [rel vx_g]                  ; the body shows the face's registers
    mov  [r12 + FB_AX], ax
    mov  ax, [rel vx_g + 48]
    mov  [r12 + FB_SI], ax
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

vx_m_err:  db "[face] VT-x refused the entry, instruction error ",0
vx_m_exit: db "[face] VT-x: the face stopped, exit reason ",0
vx_m_gpa:  db ", at face-physical ",0

section .bss
alignb 8
vx_g:          resq 16                   ; guest rax rcx rdx rbx (rsp) rbp rsi rdi r8..r15
vx_tmp:        resq 2
vx_gdt_save:   resb 16
vx_gdtr:       resb 16
vx_cr0_save:   resq 1
vx_cr4_save:   resq 1
vx_host_rsp:   resq 1
vx_body:       resq 1
vx_rev:        resd 1
vx_err:        resd 1
vx_on:         resb 1
vx_launched:   resb 1
vx_saved:      resb 1
vx_keep:       resb 1                     ; 1: vx_open resumes the face kept in VX_VMCS
vx_alive:      resb 1                     ; 1: VX_VMCS + EPT hold a face that can be resumed
alignb 4
vx_sx:         resd 1
vx_pic:        resb 2
alignb 8
vx_irqs:       resq 1
section .text
