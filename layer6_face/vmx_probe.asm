; vmx_probe.asm — `vmx`: can this CPU hold a face inside the substrate?
;
; The plan for TempleOS (and later Windows/Ubuntu) as a true face: the
; substrate stays in charge of the one core (VMX root) and steps the face's
; own original code in VMX non-root mode between its lattice ticks; the VMX
; preemption timer hands the core back every tick. The face never owns the
; machine and nothing is handed off. This command only reads what the CPU
; offers; it changes nothing.
;
; Reads CPUID.1:ECX.VMX first; the VMX MSRs are read only when the CPU says
; they exist (a missing MSR would fault, and the substrate has no IDT).

vmx_cmd:
    push rbx
    push r12
    lea  rsi, [rel vx_m0]
    call sub_puts
    mov  eax, 1
    cpuid
    bt   ecx, 5
    jc   .has
    lea  rsi, [rel vx_m_no]
    call sub_puts
    jmp  .x
.has:
    ; IA32_FEATURE_CONTROL (0x3A): bit 0 lock, bit 2 VMX outside SMX
    mov  ecx, 0x3A
    rdmsr
    mov  r12d, eax
    lea  rsi, [rel vx_m_fc]
    call sub_puts
    mov  eax, r12d
    call sub_puthex32
    lea  rsi, [rel vx_m_fc_ok]
    mov  eax, r12d
    and  eax, 5
    cmp  eax, 5
    je   .fcp
    lea  rsi, [rel vx_m_fc_off]
    test r12d, 1
    jz   .fcp
    lea  rsi, [rel vx_m_fc_lck]
.fcp:
    call sub_puts
    ; IA32_VMX_BASIC (0x480): revision, region size, memory type
    mov  ecx, 0x480
    rdmsr
    mov  r12d, edx
    push rax
    lea  rsi, [rel vx_m_rev]
    call sub_puts
    pop  rax
    and  eax, 0x7FFFFFFF
    call sub_puthex32
    lea  rsi, [rel vx_m_sz]
    call sub_puts
    mov  eax, r12d
    and  eax, 0x1FFF
    call sub_putdec
    lea  rsi, [rel vx_m_mt]
    call sub_puts
    mov  eax, r12d
    shr  eax, 18
    and  eax, 15
    call sub_putdec
    mov  al, 10
    call sub_putc
    ; pin-based allowed-1 (0x481 high): bit 6 = preemption timer
    mov  ecx, 0x481
    rdmsr
    lea  rsi, [rel vx_m_pt]
    call sub_puts
    lea  rsi, [rel vx_m_yes]
    bt   edx, 6
    jc   .pt
    lea  rsi, [rel vx_m_nope]
.pt:call sub_puts
    ; IA32_VMX_MISC (0x485) bits 4:0: timer counts TSC >> n
    mov  ecx, 0x485
    rdmsr
    and  eax, 31
    push rax
    lea  rsi, [rel vx_m_rate]
    call sub_puts
    pop  rax
    call sub_putdec
    mov  al, 10
    call sub_putc
    ; processor-based allowed-1 (0x482 high): bit 31 = secondary controls
    mov  ecx, 0x482
    rdmsr
    bt   edx, 31
    jc   .sec
    lea  rsi, [rel vx_m_nosec]
    call sub_puts
    jmp  .x
.sec:
    mov  ecx, 0x48B                      ; secondary allowed-1 (high)
    rdmsr
    mov  r12d, edx
    lea  rsi, [rel vx_m_ept]
    call sub_puts
    lea  rsi, [rel vx_m_yes]
    bt   r12d, 1
    jc   .e
    lea  rsi, [rel vx_m_nope]
.e: call sub_puts
    lea  rsi, [rel vx_m_ug]
    call sub_puts
    lea  rsi, [rel vx_m_yes]
    bt   r12d, 7
    jc   .u
    lea  rsi, [rel vx_m_nope]
.u: call sub_puts
    ; CR0/CR4 fixed bits the face must keep (informational)
    lea  rsi, [rel vx_m_cr4]
    call sub_puts
    mov  ecx, 0x488
    rdmsr
    call sub_puthex32
    mov  al, 10
    call sub_putc
.x:
    pop  r12
    pop  rbx
    ret

vx_m0:      db "[vmx] can a face run inside the substrate on this core?",10,0
vx_m_no:    db "[vmx] no: CPUID says this CPU has no VMX (QEMU without KVM never does)",10,0
vx_m_fc:    db "[vmx] IA32_FEATURE_CONTROL ",0
vx_m_fc_ok: db " : locked with VMX on",10,0
vx_m_fc_off:db " : not locked yet (the substrate can switch VMX on itself)",10,0
vx_m_fc_lck:db " : locked with VMX OFF (needs 'Intel Virtualization Technology' in the BIOS setup)",10,0
vx_m_rev:   db "[vmx] VMCS revision ",0
vx_m_sz:    db ", region ",0
vx_m_mt:    db " bytes, memory type ",0
vx_m_pt:    db "[vmx] preemption timer (hands the core back every tick): ",0
vx_m_rate:  db "[vmx] timer counts the TSC divided by 2^",0
vx_m_nosec: db "[vmx] no secondary controls: no EPT, no unrestricted guest",10,0
vx_m_ept:   db "[vmx] EPT (the face's own memory map): ",0
vx_m_ug:    db "[vmx] unrestricted guest (face code from real mode on, unchanged): ",0
vx_m_cr4:   db "[vmx] CR4 bits the face must keep: ",0
vx_m_yes:   db "yes",10,0
vx_m_nope:  db "no",10,0
