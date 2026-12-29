; ════════════════════════════════════════════════════════════════════════════
; face_gateless.asm: FB_GX, the gateless gate. rfOS steps a face's own x86
; code itself, one instruction at a time, with no VT-x and no hand-off of the
; CPU.
;
; Josef 2026-12-23: "the center of an iris is the blind spot. Suchness. Neti
; Neti. Chop wood, and carry water. Build the gateless gate." (forum 1063,
; the HDGL unified force: Ωₙ₊₁ = T(Ωₙ)).
;
; What it is, plainly: an instruction stepper written in rfOS (face_step's
; contract, FB_STEP grown up). Each instruction of the face is fetched from
; the face's memory, decoded and carried out by rfOS's own code; the face
; never runs on the CPU. Its port touches go to the face's own devices
; (face_firmware.asm, face_nodes.asm: BIOS calls, CD, keyboard, timers,
; interrupt controllers, screen), each also a touch on Ω (hw_T, the face's
; own port view), exactly as they did under VT-x. What VT-x kept in its VMCS
; (registers, segments, control registers, events) rfOS keeps itself: the
; device code reads and writes it through GVR/GVW (vmx_face.asm), which come
; here when the stepper runs the face.
;
; The face's memory: TF_GRAM, guest physical 0 .. GX_RAM, plain bytes (its
; 512 MB as cells, one per bit, would need 8 GB). Its disk (the ISO, T:) is
; what TempleOS's field reads out (`moire templeos field`), when that field
; is open.
;
; Stage 1: real mode, 16- and 32-bit code, protected mode, the jump to long
; mode with paging (4-level and PAE). An instruction not given yet stops the
; face and says which, at which address: the next thing to give.
; ════════════════════════════════════════════════════════════════════════════

FB_GX       equ 3
; its larger working areas, out of low memory (the payload's bss reaches the EBDA)
GX_AREA     equ 0x0B10000                ; 8 KB, above field.asm's sine table
gx_fpu      equ GX_AREA                  ; 512: its x87/SSE state (FXSAVE layout)
gx_bnc      equ GX_AREA + 0x200          ; 512: a copy of a memory operand
gx_sxm      equ GX_AREA + 0x1E00         ; 16: an SSE instruction's memory operand
gx_sxm0     equ GX_AREA + 0x1E10         ; 16: the same, as read
gx_sxr      equ GX_AREA + 0x1E20         ; 16: the instruction's own bytes
gx_ft       equ GX_AREA + 0x400          ; 2 KB: VMCS fields not kept by name
gx_trc      equ GX_AREA + 0xC00          ; 512: its last 64 steps
gx_tro      equ GX_AREA + 0xE00          ; 64
gx_wk       equ GX_AREA + 0xE40          ; 64: the last page walk (debug)
GX_RAM      equ 0x25000000               ; guest physical RAM (TF_GSIZE)
GX_HIG      equ 0x100000000              ; and more above 4 GB, for a stepped face whose
GX_HIH      equ 0x58000000               ;   ISO needs it (PBS's installer unpacks 360 MB):
GX_HISZ     equ 0x28000000               ;   640 MB of the second GB, past the field
GX_TLB      equ 0x0E7F0000               ; 16 KB: pages it walked to lately (2 × 512:
                                         ;   key, host page), reads and writes apart
;!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
; SECURITY WEAKNESS (bench only): GX_CRUMB keeps where the face was, in RAM a
; reset does not clear. (Josef, 24 Dec, list item 11: remove or apportion
; before release.) Now only in a bench build (-DBENCH_CRUMBS); every other
; build writes none, and the main hatch refuses that range in any build.
;!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
GX_MS       equ 20                       ; a slice's most machine time, ms (castle law)
GX_CRUMB    equ 0x36F80000               ; 256 × (RIP, steps), kept through a reset
GX_SLICE    equ 200000                   ; instructions per share
GX_NF       equ 128                      ; other VMCS fields kept

%include "lend_where.inc"
section .text

; ── the record: VMCS fields by their encodings ──────────────────────────────
; gx_fmap: rdx = field → rsi = where rfOS keeps it, 0 if it is a general one
gx_fmap:
    push rax
    lea  rsi, [rel gx_map]
.l: mov  rax, [rsi]
    cmp  rax, -1
    je   .no
    cmp  rax, rdx
    je   .y
    add  rsi, 16
    jmp  .l
.y: mov  rsi, [rsi + 8]
    pop  rax
    ret
.no:xor  esi, esi
    pop  rax
    ret

; gx_vmr: rdx = field → rax
gx_vmr:
    push rcx
    push rsi
    call gx_fmap
    test rsi, rsi
    jz   .gen
    mov  rax, [rsi]
    jmp  .x
.gen:
    lea  rsi, [rel gx_ft]
    mov  ecx, [rel gx_nf]
.l: test ecx, ecx
    jz   .z
    cmp  [rsi], rdx
    je   .f
    add  rsi, 16
    dec  ecx
    jmp  .l
.f: mov  rax, [rsi + 8]
    jmp  .x
.z: xor  eax, eax
.x: pop  rsi
    pop  rcx
    ret

; gx_vmw: rdx = field, rax = value
gx_vmw:
    push rcx
    push rsi
    call gx_fmap
    test rsi, rsi
    jz   .gen
    mov  [rsi], rax
    jmp  .x
.gen:
    lea  rsi, [rel gx_ft]
    mov  ecx, [rel gx_nf]
.l: test ecx, ecx
    jz   .new
    cmp  [rsi], rdx
    je   .f
    add  rsi, 16
    dec  ecx
    jmp  .l
.new:
    cmp  dword [rel gx_nf], GX_NF
    jae  .x
    inc  dword [rel gx_nf]
    mov  [rsi], rdx
.f: mov  [rsi + 8], rax
.x: pop  rsi
    pop  rcx
    ret

; ── a fresh face: real mode at 0000:7C00 ────────────────────────────────────
gx_open:
    push rdi
    push rcx
    lea  rdi, [rel gx_st0]
    lea  rcx, [rel gx_st1]
    sub  rcx, rdi
    xor  eax, eax
    rep  stosb
    lea  rdi, [rel vx_g]
    mov  ecx, 16
    rep  stosq
    mov  byte [rel gx_on], 1
    mov  qword [rel gx_rip], 0x7C00
    mov  qword [rel vx_g + 32], 0x7C00
    mov  qword [rel gx_fl], 2
    mov  qword [rel gx_cr0], 0x10
    mov  qword [rel gx_idtl], 0x3FF
    mov  qword [rel gx_gdtl], 0xFFFF
    xor  ecx, ecx
.s: mov  qword [gx_lim + rcx*8], 0xFFFF
    mov  qword [gx_ar + rcx*8], 0x93
    inc  ecx
    cmp  ecx, 6
    jb   .s
    mov  qword [rel gx_ar + 8], 0x9B     ; CS
    call gx_fpinit
    pop  rcx
    pop  rdi
    mov  eax, 1
    ret

gx_close:
    mov  byte [rel gx_on], 0
    ret

; ── face_step backend: rdi = body → eax = instructions run ──────────────────
gx_step:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov  r12, rdi
    mov  edi, GX_TLB                     ; its walked pages: none kept from the
    xor  eax, eax                        ;   last share (rfOS may have changed
    mov  ecx, 2048                       ;   its memory since)
    rep  stosq
    call gx_tflush
    mov  r15d, [rel gx_share]            ; its share: 𝓛ᵢ(z)'s in self (hz_dance)
    cmp  byte [rel tf_self], 0
    je   .g0
    test r15d, r15d
    jnz  .g1
.g0:mov  r15d, GX_SLICE
.g1:cmp  r15d, GX_SLICE * 2              ; the user's castle: a share is never
    jbe  .g2                             ;   more than two slices, whatever
    mov  r15d, GX_SLICE * 2              ;   𝓛ᵢ(z)'s phase came to
.g2:mov  [rel gx_shst], r15d
    rdtsc                                ; and never longer than GX_MS of the
    shl  rdx, 32                         ;   machine's time: the keyboard
    or   rax, rdx                        ;   (Scroll Lock) is read again
    mov  rcx, [rel hz_tscms]             ;   between slices, so no face can
    test rcx, rcx                        ;   keep it from the user
    jnz  .g3
    mov  ecx, 4000000                    ; (not measured yet: 4 GHz)
.g3:imul rcx, rcx, GX_MS
    add  rax, rcx
    mov  [rel gx_dl], rax
    cmp  dword [r12 + FB_STATE], 2
    je   .out
    call gx_events
.l: test r15d, r15d
    jz   .out
    dec  r15d
    test r15d, 63                        ; its interrupts, now and then (and after
    jnz  .one                            ;   anything that lets them in)
    call gx_events
    rdtsc                                ; the slice's time is up: back to rfOS
    shl  rdx, 32
    or   rax, rdx
    cmp  rax, [rel gx_dl]
    jae  .out
.one:
    cmp  byte [rel gx_evnow], 0
    je   .o2
    mov  byte [rel gx_evnow], 0
    call gx_events
%ifdef BENCH_CRUMBS
    test r15d, 63                        ; SECURITY WEAKNESS, see GX_CRUMB: where it
    jnz  .o2c                            ;   was every 64 steps (read after a hang)
    push rax
    push rcx
    mov  ecx, [GX_CRUMB]
    and  ecx, 255
    shl  ecx, 4
    mov  rax, [rel gx_rip]
    mov  [GX_CRUMB + 16 + rcx], rax
    mov  rax, [rel gx_count]
    mov  [GX_CRUMB + 24 + rcx], rax
    inc  dword [GX_CRUMB]
    pop  rcx
    pop  rax
%endif
.o2:
.o2c:mov [rel gx_r12s], r12
    mov  [rel gx_r15s], r15d
    call gx_one
    inc  qword [rel gx_count]
    cmp  byte [rel gx_stop], 0
    je   .o3
    mov  eax, 2
.o3:cmp  byte [rel gx_pfault], 0
    je   .o4
    test eax, eax
    jnz  .o4
    call gx_mfail
.o4:test eax, eax
    jz   .l
    cmp  eax, 2
    jne  .out                            ; 1: its share ends (HLT, or a device said so)
    mov  dword [r12 + FB_STATE], 2
.out:
    mov  eax, [rel gx_shst]
    sub  eax, r15d
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; gx_events: the face's interrupt controllers' lines, then any event waiting
gx_events:
    cmp  byte [rel ld_on], 0             ; a face lent a real adapter: its line,
    je   .n                              ;   and its clock (strands/lend.asm)
    call [LD_BASE + LD_EV]
.n: cmp  byte [rel tf_mode], 0
    je   .d
    call tf_inject
.d: mov  edx, 0x4016
    call gx_vmr
    bt   eax, 31
    jnc  .x
    mov  ecx, eax
    shr  ecx, 8
    and  ecx, 7
    test ecx, ecx                        ; an outside line waits for its IF
    jnz  .go
    bt   qword [rel gx_fl], 9
    jnc  .x
    cmp  byte [rel gx_shadow], 0
    jne  .x
.go:push rax
    xor  eax, eax
    mov  edx, 0x4016
    call gx_vmw
    pop  rax
    xor  r8d, r8d
    bt   eax, 11
    jnc  .ne
    push rax
    mov  edx, 0x4018
    call gx_vmr
    mov  r8, rax
    pop  rax
.ne:movzx eax, al
    mov  r9d, 0                          ; external: not a software INT
    call gx_intr
    mov  byte [rel gx_halt], 0
.x: ret

; ── one instruction ─────────────────────────────────────────────────────────
; → eax = 0 go on, 1 the share ends, 2 the face stops
gx_one:
    mov  [rel gx_rsp0], rsp              ; (gx_fb's way back when the code itself
    mov  byte [rel gx_shadow], 0         ;   isn't there)
    cmp  byte [rel gx_halt], 0
    je   .run
    bt   qword [rel gx_fl], 9            ; halted: only an interrupt wakes it
    jnc  .hl
    mov  eax, 1
    ret
.hl:mov  eax, 1
    ret
.run:
    mov  rax, [rel gx_rip]
    mov  [rel gx_ip0], rax
    mov  byte [rel gx_seg], 0xFF
    mov  byte [rel gx_rep], 0
    mov  byte [rel gx_rex], 0
    mov  byte [rel gx_lock], 0
    mov  byte [rel gx_ripr], 0
    ; the code's width: real mode 16, else the code segment's D, or long mode
    mov  byte [rel gx_m64], 0
    mov  eax, 2
    test byte [rel gx_cr0], 1
    jz   .w
    mov  rcx, [rel gx_ar + 8]
    bt   qword [rel gx_efer], 10         ; LMA and CS.L: 64-bit code
    jnc  .w32
    bt   ecx, 13
    jnc  .w32
    mov  byte [rel gx_m64], 1
    mov  byte [rel gx_osz], 4
    mov  byte [rel gx_asz], 8
    call gx_spin
    jmp  .pfx
.w32:
    bt   ecx, 14
    jnc  .w
    mov  eax, 4
.w: mov  [rel gx_osz], al
    mov  [rel gx_asz], al
    mov  [rel gx_dsz], al
.pfx:
    call gx_fb
    cmp  al, 0x66
    je   .p66
    cmp  al, 0x67
    je   .p67
    cmp  al, 0xF3
    je   .prep
    cmp  al, 0xF2
    je   .prep
    cmp  al, 0xF0
    je   .plk
    cmp  al, 0x26
    je   .pes
    cmp  al, 0x2E
    je   .pcs
    cmp  al, 0x36
    je   .pss
    cmp  al, 0x3E
    je   .pds
    cmp  al, 0x64
    je   .pfs
    cmp  al, 0x65
    je   .pgs
    cmp  byte [rel gx_m64], 0
    je   .op
    mov  ah, al
    and  ah, 0xF0
    cmp  ah, 0x40
    jne  .op
    mov  [rel gx_rex], al                ; REX (the last prefix)
    test al, 8
    jz   .rx
    mov  byte [rel gx_osz], 8
.rx:call gx_fb
    jmp  .op
.p66:
    cmp  byte [rel gx_m64], 0
    jne  .p66l
    xor  byte [rel gx_osz], 6            ; 2 ↔ 4
    jmp  .pfx
.p66l:
    mov  byte [rel gx_osz], 2
    jmp  .pfx
.p67:
    cmp  byte [rel gx_m64], 0
    jne  .p67l
    xor  byte [rel gx_asz], 6
    jmp  .pfx
.p67l:
    mov  byte [rel gx_asz], 4
    jmp  .pfx
.prep:
    mov  [rel gx_rep], al
    jmp  .pfx
.plk:
    mov  byte [rel gx_lock], 1
    jmp  .pfx
.pes:
    mov  byte [rel gx_seg], 0
    jmp  .pfx
.pcs:
    mov  byte [rel gx_seg], 1
    jmp  .pfx
.pss:
    mov  byte [rel gx_seg], 2
    jmp  .pfx
.pds:
    mov  byte [rel gx_seg], 3
    jmp  .pfx
.pfs:
    mov  byte [rel gx_seg], 4
    jmp  .pfx
.pgs:
    mov  byte [rel gx_seg], 5
    jmp  .pfx
.op:
    movzx eax, al
    mov  [rel gx_op], eax
    mov  ecx, [rel gx_trn]               ; the trace: its last 64 steps
    and  ecx, 63
    mov  rdx, [rel gx_sel + 8]
    shl  rdx, 48
    or   rdx, [rel gx_ip0]
    mov  [gx_trc + rcx*8], rdx
    mov  [gx_tro + rcx], al
    inc  dword [rel gx_trn]
    test al, al                          ; 00 00: it ran into empty memory
    jnz  .dsp
    push rax
    call gx_fb
    dec  qword [rel gx_rip]
    test al, al
    pop  rax
    jnz  .dsp
    mov  byte [rel gx_stop], 6
    mov  eax, 2
    ret
.dsp:
    lea  rcx, [rel gx_t1]
    movsxd rdx, dword [rcx + rax*4]
    add  rdx, rcx
    jmp  rdx

; ── fetching and memory ─────────────────────────────────────────────────────
; gx_fb: al = the next code byte (rip moves). Faults stop the face.
gx_fb:
    push rcx
    push rdx
    mov  rax, [rel gx_rip]
    cmp  byte [rel gx_m64], 0
    jne  .l
    cmp  byte [rel gx_dsz], 2
    jne  .l
    movzx eax, ax
.l: add  rax, [rel gx_base + 8]
    mov  rdx, rax                        ; still on the code page it was on?
    and  rdx, -4096
    cmp  rdx, [rel gx_cpl]
    jne  .w
    and  eax, 0xFFF
    or   rax, [rel gx_cph]
    movzx eax, byte [rax]
    inc  qword [rel gx_rip]
    pop  rdx
    pop  rcx
    ret
.w: mov  rcx, rdx
    mov  edx, 2                          ; an instruction fetch
    call gx_xlat
    jc   .f
    mov  [rel gx_cpl], rcx
    mov  rcx, rax
    and  rcx, -4096
    mov  [rel gx_cph], rcx
    movzx eax, byte [rax]
    inc  qword [rel gx_rip]
    pop  rdx
    pop  rcx
    ret
.f: mov  rsp, [rel gx_rsp0]          ; the next byte isn't there yet: nothing of
    mov  r12, [rel gx_r12s]              ;   the instruction is done, its #PF first
    mov  r15d, [rel gx_r15s]             ;   (gx_step's own registers back)
    jmp  gx_mfail
; gx_spin: a kernel's wait loop, `dec rax; jnz` back to itself (Linux's
; delay_loop: udelay while it probes), cut to its last turn: rax = 1, so the
; dec and the jnz that follow end it exactly as all its turns would (rax 0,
; the same flags). Only its wall time is gone. Only on the code page the
; stepper already holds, so nothing new is read.
gx_spin:
    push rax
    push rdx
    mov  rax, [rel gx_rip]
    add  rax, [rel gx_base + 8]
    mov  rdx, rax
    and  rdx, -4096
    cmp  rdx, [rel gx_cpl]
    jne  .x
    and  eax, 0xFFF
    cmp  eax, 0xFFB
    ja   .x
    or   rax, [rel gx_cph]
    cmp  dword [rax], 0x75C8FF48         ; 48 FF C8 75 FB
    jne  .x
    cmp  byte [rax + 4], 0xFB
    jne  .x
    cmp  qword [rel vx_g], 1
    jbe  .x
    mov  qword [rel vx_g], 1
.x: pop  rdx
    pop  rax
    ret

gx_fw:                                   ; ax = next code word
    push rcx
    call gx_fb
    mov  cl, al
    call gx_fb
    mov  ah, al
    mov  al, cl
    movzx eax, ax
    pop  rcx
    ret
gx_fd:                                   ; eax = next code dword
    push rcx
    call gx_fw
    mov  ecx, eax
    call gx_fw
    shl  eax, 16
    or   eax, ecx
    pop  rcx
    ret
gx_fq:
    push rcx
    call gx_fd
    mov  ecx, eax
    call gx_fd
    shl  rax, 32
    or   rax, rcx
    pop  rcx
    ret
; gx_fimm: rax = immediate of gx_sz bytes (8 → 4, sign-extended), sign-extended to 64
gx_fimm:
    movzx eax, byte [rel gx_sz]
    cmp  al, 1
    je   .b
    cmp  al, 2
    je   .w
    call gx_fd
    movsxd rax, eax
    ret
.b: call gx_fb
    movsx rax, al
    ret
.w: call gx_fw
    movsx rax, ax
    ret

; Pages walked to are kept, as a CPU's TLB keeps them, until the face does what
; empties a CPU's: CR0, CR3, CR4 or an MSR written, INVLPG (any of them empties
; it whole: the key carries a count, gx_tgen, that moves on).
gx_tflush:
    push rax
    mov  rax, 1 << 39
    add  [rel gx_tgen], rax
    or   byte [rel gx_tgen], 4           ; (never the key of a cleared slot)
    mov  qword [rel gx_cpl], -1
    pop  rax
    ret
gx_flgo:
    call gx_tflush
    jmp  gx_go
; gx_tkey: rax = linear, dl = 1 for a write → rbx = its key, rcx = its slot
gx_tkey:
    mov  rbx, rax
    shl  rbx, 16                         ; (48 bits count)
    shr  rbx, 25
    and  rbx, -8                         ; the page, × 8
    mov  ecx, ebx
    and  ecx, 0xFF8
    add  ecx, ecx
    cmp  dl, 1
    jne  .r
    or   bl, 2
    or   ecx, 0x2000
.r: test byte [rel gx_sel + 8], 3
    jz   .s
    or   bl, 1
.s: add  rbx, [rel gx_tgen]
    ret
; gx_pm: rax = guest physical → its host address; CF (rax kept) if not its RAM.
; A face lent a real adapter has its RAM where the machine has it (the adapter
; writes there itself, by machine address), and its first MB as any face's.
gx_pm:
    cmp  byte [rel ld_on], 0
    jne  .l
    cmp  rax, GX_RAM
    jae  .hi
.a: add  rax, TF_GRAM
    ret                                  ; (no carry: CF = 0)
.hi:cmp  byte [rel gx_hi], 0             ; its RAM above 4 GB (tf_himap)
    je   .n
    push rcx
    mov  rcx, GX_HIG
    sub  rax, rcx
    cmp  rax, GX_HISZ
    jae  .h1
    add  rax, GX_HIH
    pop  rcx
    clc
    ret
.h1:add  rax, rcx
    pop  rcx
    stc
    ret
.l: cmp  rax, 0x100000
    jb   .a
    cmp  rax, TF_GRAM + 0x100000
    jb   .n
    cmp  rax, TF_GRAM + GX_RAM
    cmc
    ret
.n: stc
    ret

; gx_xlat: rax = linear, dl = 1 for a write → rax = host address; CF = fault
; (the fault is delivered to the face: #PF, or the face stops outside its RAM)
gx_xlat:
    test byte [rel gx_cr0 + 3], 0x80
    jz   .walk
    push rbx
    push rcx
    call gx_tkey
    cmp  [GX_TLB + rcx], rbx
    jne  .miss
    and  eax, 0xFFF
    add  rax, [GX_TLB + rcx + 8]
    pop  rcx
    pop  rbx
    ret                                  ; (no carry: CF = 0)
.miss:
    pop  rcx
    pop  rbx
.walk:
    push rbx
    push rcx
    push rdx
    push rsi
    mov  rsi, rax                        ; linear, for a #PF
    test byte [rel gx_cr0 + 3], 0x80     ; paging
    jz   .phys
    mov  byte [rel gx_prw], 0xFF         ; writable at every level, so far
    bt   qword [rel gx_efer], 10
    jc   .l4
    test byte [rel gx_cr4], 0x20
    jnz  .pae
    ; 32-bit paging
    mov  rbx, [rel gx_cr3]
    and  ebx, 0xFFFFF000
    mov  ecx, eax
    shr  ecx, 22
    lea  rax, [rbx + rcx*4]
    call .ent4
    jc   .pf
    test bl, 0x80
    jz   .p32
    test byte [rel gx_cr4], 0x10
    jz   .p32
    and  ebx, 0xFFC00000
    mov  eax, esi
    and  eax, 0x3FFFFF
    add  eax, ebx
    jmp  .phys
.p32:
    and  ebx, 0xFFFFF000
    mov  ecx, esi
    shr  ecx, 12
    and  ecx, 0x3FF
    lea  rax, [rbx + rcx*4]
    call .ent4
    jc   .pf
    and  ebx, 0xFFFFF000
    mov  eax, esi
    and  eax, 0xFFF
    add  eax, ebx
    jmp  .phys
.pae:
    mov  rbx, [rel gx_cr3]
    and  ebx, 0xFFFFFFE0
    mov  ecx, esi
    shr  ecx, 30
    lea  rax, [rbx + rcx*8]
    call .ent8
    jc   .pf
    mov  cl, 21
    jmp  .pd
.l4:
    mov  rbx, [rel gx_cr3]
    mov  rax, 0x000FFFFFFFFFF000
    and  rbx, rax
    mov  rcx, rsi
    shr  rcx, 39
    and  ecx, 511
    lea  rax, [rbx + rcx*8]
    call .ent8
    jc   .pf
    mov  rcx, rsi                        ; PDPT
    shr  rcx, 30
    and  ecx, 511
    call .next
    jc   .pf
    test bl, 0x80                        ; 1 GB page
    jz   .pd0
    mov  rax, 0x000FFFFFC0000000
    and  rbx, rax
    mov  rax, rsi
    and  eax, 0x3FFFFFFF
    add  rax, rbx
    jmp  .phys
.pd0:
    mov  cl, 21
.pd:                                     ; PD then PT (cl = 21)
    mov  rcx, rsi
    shr  rcx, 21
    and  ecx, 511
    call .next
    jc   .pf
    test bl, 0x80                        ; 2 MB page
    jz   .pt
    mov  rax, 0x000FFFFFFFE00000
    and  rbx, rax
    mov  rax, rsi
    and  eax, 0x1FFFFF
    add  rax, rbx
    jmp  .phys
.pt:mov  rcx, rsi
    shr  rcx, 12
    and  ecx, 511
    call .next
    jc   .pf
    mov  rax, 0x000FFFFFFFFFF000
    and  rbx, rax
    mov  rax, rsi
    and  eax, 0xFFF
    add  rax, rbx
.phys:
    test byte [rel gx_cr0 + 3], 0x80     ; paged: as the CPU does it, a write to
    jz   .ph2                            ;   a page not writable at some level
    cmp  dl, 1                           ;   faults (from user mode, or with
    jne  .ph2                            ;   CR0.WP: copy-on-write needs it), and
    test byte [rel gx_prw], 2            ;   a written page is marked dirty
    jnz  .phd
    test byte [rel gx_cr0 + 2], 1        ; WP
    jnz  .pfp
    test byte [rel gx_sel + 8], 3
    jnz  .pfp
.phd:mov  rbx, [rel gx_pte]
    or   byte [rbx], 0x40                ; D
.ph2:
    call gx_pm
    jc   .dev
    test byte [rel gx_cr0 + 3], 0x80     ; walked to: kept
    jz   .ram
    push rax
    mov  rax, rsi
    call gx_tkey
    pop  rax
    mov  [GX_TLB + rcx], rbx
    mov  rbx, rax
    and  rbx, -4096
    mov  [GX_TLB + rcx + 8], rbx
.ram:
    clc
    jmp  .x
.dev:                                    ; its own APIC, IO-APIC and HPET: pages of
    mov  rbx, rax                        ;   substrate RAM where it looks for them
    and  rbx, ~0xFFF                     ;   (face_firmware tf_ept; never the chips)
    mov  rcx, rbx
    shr  rcx, 32
    jnz  .d4
    and  eax, 0xFFF
    cmp  ebx, 0xFEE00000
    jne  .d1
    add  rax, TF_LAPIC
    clc
    jmp  .x
.d1:cmp  ebx, 0xFEC00000
    jne  .d2
    add  rax, TF_IOAPIC
    clc
    jmp  .x
.d2:cmp  ebx, 0xFED00000
    jne  .d3
    add  rax, TF_HPET
    clc
    jmp  .x
.d3:add  rax, rbx
    cmp  byte [rel ld_on], 0             ; the adapter lent to it: its own window
    je   .d4
    call [LD_BASE + LD_WIN]
    jnc  .x
.d4:
.out:                                    ; outside its RAM: a device's window
    mov  [rel gx_badpa], rax
    mov  byte [rel gx_stop], 3
    stc
    jmp  .x
.pfp:mov  ebx, 1                          ; present, but not allowed: P
    jmp  .pfe
.pf:xor  ebx, ebx                        ; not present
.pfe:mov [rel gx_cr2], rsi
    mov  byte [rel gx_pfault], 1
    xor  eax, eax                        ; error code: P, W a write, U from user
    cmp  dl, 1                           ;   mode, I an instruction fetch
    jne  .e1
    or   eax, 2
.e1:test byte [rel gx_sel + 8], 3
    jz   .e2
    or   eax, 4
.e2:cmp  dl, 2
    jne  .e3
    bt   qword [rel gx_efer], 11
    jnc  .e3
    or   eax, 16
.e3:or   eax, ebx
    mov  [rel gx_pferr], rax
    stc
.x: pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
.next:                                   ; rbx = entry above, ecx = index → rbx = entry
    mov  rax, 0x000FFFFFFFFFF000
    and  rbx, rax
    lea  rax, [rbx + rcx*8]
.ent8:                                   ; rax = guest physical of an entry → rbx
    call gx_pm
    jc   .ef
    mov  rbx, [rax]
    test bl, 1
    jz   .e8n
    or   byte [rax], 0x20                ; A: the CPU marks what it walks
    mov  [rel gx_pte], rax
    push rbx
    or   bl, 0xFD
    and  [rel gx_prw], bl                ; R/W at every level
    pop  rbx
.e8n:
%ifdef GX_DBG
    push rcx
    mov  ecx, [rel gx_wkn]
    and  ecx, 3
    shl  ecx, 4
    mov  [gx_wk + rcx], rax
    mov  [gx_wk + rcx + 8], rbx
    inc  dword [rel gx_wkn]
    pop  rcx
%endif
    test bl, 1
    jz   .ef
    clc
    ret
.ent4:
    call gx_pm
    jc   .ef
    mov  ebx, [rax]
    test bl, 1
    jz   .ef
    or   byte [rax], 0x20
    mov  [rel gx_pte], rax
    push rbx
    or   bl, 0xFD
    and  [rel gx_prw], bl
    pop  rbx
    clc
    ret
.ef:stc
    ret

; gx_rd: rax = linear, cl = bytes → rax. CF = fault
gx_rd:
    push rdx
    push rsi
    mov  rsi, rax
    and  eax, 0xFFF
    movzx edx, cl
    add  eax, edx
    cmp  eax, 0x1000
    ja   .slow
    mov  rax, rsi
    xor  edx, edx
    call gx_xlat
    jc   .x
    cmp  cl, 1
    je   .b
    cmp  cl, 2
    je   .w
    cmp  cl, 4
    je   .d
    mov  rax, [rax]
    jmp  .ok
.b: movzx eax, byte [rax]
    jmp  .ok
.w: movzx eax, word [rax]
    jmp  .ok
.d: mov  eax, [rax]
.ok:clc
.x: pop  rsi
    pop  rdx
    ret
.slow:                                   ; across a page: byte by byte
    push rbx
    push rcx
    movzx ecx, cl
    xor  ebx, ebx
    lea  rsi, [rsi + rcx - 1]
.sl:mov  rax, rsi
    xor  edx, edx
    push rcx
    call gx_xlat
    pop  rcx
    jc   .sf
    shl  rbx, 8
    mov  bl, [rax]
    dec  rsi
    dec  ecx
    jnz  .sl
    mov  rax, rbx
    pop  rcx
    pop  rbx
    clc
    jmp  .x
.sf:pop  rcx
    pop  rbx
    stc
    jmp  .x

; gx_wr: rax = linear, rdx = value, cl = bytes. CF = fault
gx_wr:
    push rbx
    push rsi
    mov  rbx, rdx
    mov  rsi, rax
    and  eax, 0xFFF
    movzx edx, cl
    add  eax, edx
    cmp  eax, 0x1000
    ja   .slow
    mov  rax, rsi
    mov  dl, 1
    call gx_xlat
    jc   .x
    cmp  cl, 1
    je   .b
    cmp  cl, 2
    je   .w
    cmp  cl, 4
    je   .d
    mov  [rax], rbx
    jmp  .ok
.b: mov  [rax], bl
    jmp  .ok
.w: mov  [rax], bx
    jmp  .ok
.d: mov  [rax], ebx
.ok:clc
.x: mov  rdx, rbx
    pop  rsi
    pop  rbx
    ret
.slow:
    push rcx
    movzx ecx, cl
.sl:mov  rax, rsi
    mov  dl, 1
    push rcx
    call gx_xlat
    pop  rcx
    jc   .sf
    mov  [rax], bl
    shr  rbx, 8
    inc  rsi
    dec  ecx
    jnz  .sl
    pop  rcx
    clc
    jmp  .x
.sf:pop  rcx
    stc
    jmp  .x

; ── registers ───────────────────────────────────────────────────────────────
; gx_rget: ecx = register number, gx_sz → rax
gx_rget:
    cmp  byte [rel gx_sz], 1
    je   .b
    mov  rax, [vx_g + rcx*8]
    cmp  byte [rel gx_sz], 8
    je   .x
    cmp  byte [rel gx_sz], 4
    je   .d
    movzx eax, ax
    ret
.d: mov  eax, eax
.x: ret
.b: cmp  byte [rel gx_rex], 0            ; AH CH DH BH without a REX
    jne  .bl
    cmp  ecx, 4
    jb   .bl
    movzx eax, byte [vx_g + rcx*8 - 31]
    ret
.bl:movzx eax, byte [vx_g + rcx*8]
    ret

; gx_rset: ecx = register number, rax = value, gx_sz
gx_rset:
    cmp  byte [rel gx_sz], 1
    je   .b
    cmp  byte [rel gx_sz], 2
    je   .w
    cmp  byte [rel gx_sz], 4
    je   .d
    mov  [vx_g + rcx*8], rax
    ret
.d: mov  eax, eax                        ; a 32-bit write clears the top half
    mov  [vx_g + rcx*8], rax
    ret
.w: mov  [vx_g + rcx*8], ax
    ret
.b: cmp  byte [rel gx_rex], 0
    jne  .bl
    cmp  ecx, 4
    jb   .bl
    mov  [vx_g + rcx*8 - 31], al
    ret
.bl:mov  [vx_g + rcx*8], al
    ret

; ── ModRM ───────────────────────────────────────────────────────────────────
; gx_modrm: reads ModRM (and SIB, displacement) → gx_mod, gx_reg, gx_rm,
; gx_eoff (offset), gx_eseg (segment)
gx_modrm:
    push rbx
    push rcx
    push rdx
    call gx_fb
    mov  [rel gx_mrb], al
    mov  bl, al
    shr  al, 6
    mov  [rel gx_mod], al
    mov  al, bl
    shr  al, 3
    and  al, 7
    test byte [rel gx_rex], 4
    jz   .r
    or   al, 8
.r: mov  [rel gx_reg], al
    mov  al, bl
    and  al, 7
    mov  [rel gx_rmlo], al
    test byte [rel gx_rex], 1
    jz   .m
    or   al, 8
.m: mov  [rel gx_rm], al
    cmp  byte [rel gx_mod], 3
    je   .x
    mov  byte [rel gx_eseg], 3           ; DS unless the base is BP/SP
    cmp  byte [rel gx_asz], 2
    je   .a16
    ; 32/64-bit addressing
    xor  edx, edx                        ; offset
    movzx ecx, byte [rel gx_rmlo]
    cmp  cl, 4
    je   .sib
    cmp  cl, 5
    jne  .base
    cmp  byte [rel gx_mod], 0
    jne  .base
    call gx_fd                           ; disp32 (64-bit: from the next instruction)
    movsxd rdx, eax
    cmp  byte [rel gx_m64], 0
    je   .disp
    mov  byte [rel gx_ripr], 1
    jmp  .disp
.base:
    movzx ecx, byte [rel gx_rm]
    mov  rdx, [vx_g + rcx*8]
    and  cl, 7
    cmp  cl, 4
    je   .ss
    cmp  cl, 5
    jne  .dsp
.ss:mov  byte [rel gx_eseg], 2
    jmp  .dsp
.sib:
    call gx_fb
    mov  bh, al                          ; scale index base
    mov  cl, al
    shr  cl, 3
    and  ecx, 7
    test byte [rel gx_rex], 2
    jz   .ix
    or   ecx, 8
.ix:cmp  ecx, 4                          ; no index
    je   .nb
    mov  rdx, [vx_g + rcx*8]
    mov  cl, bh
    shr  cl, 6
    shl  rdx, cl
.nb:movzx ecx, bh
    and  ecx, 7
    cmp  ecx, 5
    jne  .sb
    cmp  byte [rel gx_mod], 0
    jne  .sb
    call gx_fd
    movsxd rax, eax
    add  rdx, rax
    jmp  .disp
.sb:test byte [rel gx_rex], 1
    jz   .sb2
    or   ecx, 8
.sb2:
    add  rdx, [vx_g + rcx*8]
    and  ecx, 7
    cmp  ecx, 4
    je   .sss
    cmp  ecx, 5
    jne  .dsp
.sss:
    mov  byte [rel gx_eseg], 2
.dsp:
    cmp  byte [rel gx_mod], 1
    jb   .disp
    ja   .d32
    call gx_fb
    movsx rax, al
    add  rdx, rax
    jmp  .disp
.d32:
    call gx_fd
    movsxd rax, eax
    add  rdx, rax
.disp:
    mov  [rel gx_eoff], rdx
    jmp  .x
.a16:
    movzx ecx, byte [rel gx_rmlo]
    xor  edx, edx
    cmp  cl, 6
    jne  .a1
    cmp  byte [rel gx_mod], 0
    jne  .a1
    call gx_fw
    mov  edx, eax
    jmp  .a9
.a1:lea  rax, [rel gx_a16]
    movzx ebx, byte [rax + rcx*2]        ; first register (8 = none)
    cmp  bl, 8
    je   .a2
    add  dx, [vx_g + rbx*8]
.a2:movzx ebx, byte [rax + rcx*2 + 1]
    cmp  bl, 8
    je   .a3
    add  dx, [vx_g + rbx*8]
.a3:cmp  cl, 2                           ; BP-based: SS
    je   .a4
    cmp  cl, 3
    je   .a4
    cmp  cl, 6
    jne  .a5
.a4:mov  byte [rel gx_eseg], 2
.a5:cmp  byte [rel gx_mod], 1
    jb   .a9
    ja   .a6
    call gx_fb
    movsx ax, al
    add  dx, ax
    jmp  .a9
.a6:call gx_fw
    add  dx, ax
.a9:movzx edx, dx
    mov  [rel gx_eoff], rdx
.x: pop  rdx
    pop  rcx
    pop  rbx
    ret

; gx_ea: → rax = the operand's linear address (segment, width, RIP-relative)
gx_ea:
    push rcx
    mov  rax, [rel gx_eoff]
    cmp  byte [rel gx_ripr], 0
    je   .n
    add  rax, [rel gx_rip]
    add  rax, [rel gx_ripadj]
.n: cmp  byte [rel gx_asz], 4
    jne  .w
    mov  eax, eax
.w: cmp  byte [rel gx_asz], 2
    jne  .s
    movzx eax, ax
.s: movzx ecx, byte [rel gx_seg]
    cmp  cl, 0xFF
    jne  .o
    movzx ecx, byte [rel gx_eseg]
.o: call gx_segadd
    pop  rcx
    ret

; gx_segadd: rax = offset, ecx = segment → rax = linear
gx_segadd:
    cmp  byte [rel gx_m64], 0
    je   .a
    cmp  ecx, 4                          ; long mode: only FS and GS have bases
    jb   .x
.a: add  rax, [gx_base + rcx*8]
    cmp  byte [rel gx_m64], 0
    jne  .x
    mov  eax, eax
.x: ret

; gx_rmget: → rax = the r/m operand (gx_sz). CF = fault
gx_rmget:
    cmp  byte [rel gx_mod], 3
    jne  .m
    push rcx
    movzx ecx, byte [rel gx_rm]
    call gx_rget
    pop  rcx
    clc
    ret
.m: push rcx
    call gx_ea
    mov  cl, [rel gx_sz]
    call gx_rd
    pop  rcx
    ret
; gx_rmset: rax → the r/m operand. CF = fault
gx_rmset:
    cmp  byte [rel gx_mod], 3
    jne  .m
    push rcx
    movzx ecx, byte [rel gx_rm]
    call gx_rset
    pop  rcx
    clc
    ret
.m: push rcx
    push rdx
    mov  rdx, rax
    call gx_ea
    mov  cl, [rel gx_sz]
    call gx_wr
    pop  rdx
    pop  rcx
    ret
gx_regget:                               ; → rax = the ModRM reg operand
    push rcx
    movzx ecx, byte [rel gx_reg]
    call gx_rget
    pop  rcx
    ret
gx_regset:
    push rcx
    movzx ecx, byte [rel gx_reg]
    call gx_rset
    pop  rcx
    ret

; ── flags: the ALU's own, taken from the CPU doing the same operation ───────
GX_FMASK    equ 0x8D5                    ; CF PF AF ZF SF OF
gx_mrg:                                  ; rdx = host flags → guest's
    and  edx, GX_FMASK
    and  qword [rel gx_fl], ~GX_FMASK
    or   [rel gx_fl], rdx
    ret

; gx_alu: eax = op (0 add 1 or 2 adc 3 sbb 4 and 5 sub 6 xor 7 cmp),
; rdx = a, rcx = b, gx_sz → rax = a op b, flags
gx_alu:
    push rdx
    push rbx
    movzx ebx, byte [rel gx_sz]
    bsf  ebx, ebx                        ; 0 1 2 3
    lea  ebx, [rbx + rax*4]
    mov  rax, rdx
    lea  rdx, [rel gx_alut]
    movsxd rbx, dword [rdx + rbx*4]
    add  rbx, rdx
    bt   qword [rel gx_fl], 0            ; the guest's CF, after the add above
    call rbx
    pushfq
    pop  rdx
    call gx_mrg
    pop  rbx
    pop  rdx
    ret
%macro ALUSZ 1
    %1   al, cl
    ret
    align 4, nop
    %1   ax, cx
    ret
    align 4, nop
    %1   eax, ecx
    ret
    align 4, nop
    %1   rax, rcx
    ret
%endmacro
align 4, nop
gx_a_add: ALUSZ add
align 4, nop
gx_a_or: ALUSZ or
align 4, nop
gx_a_adc: ALUSZ adc
align 4, nop
gx_a_sbb: ALUSZ sbb
align 4, nop
gx_a_and: ALUSZ and
align 4, nop
gx_a_sub: ALUSZ sub
align 4, nop
gx_a_xor: ALUSZ xor
align 4, nop
gx_a_cmp: ALUSZ sub                     ; (the result is not kept)

; gx_shf: eax = op (0 rol 1 ror 2 rcl 3 rcr 4 shl 5 shr 6 shl 7 sar), rdx =
; value, cl = count, gx_sz → rax
gx_shf:
    push rdx
    push rbx
    and  cl, 0x3F
    cmp  byte [rel gx_sz], 8
    je   .c
    and  cl, 0x1F
.c: test cl, cl
    jnz  .go
    mov  rax, rdx                        ; no count: nothing moves, flags kept
    pop  rbx
    pop  rdx
    ret
.go:movzx ebx, byte [rel gx_sz]
    bsf  ebx, ebx
    lea  ebx, [rbx + rax*4]
    mov  rax, rdx
    lea  rdx, [rel gx_shft]
    movsxd rbx, dword [rdx + rbx*4]
    add  rbx, rdx
    bt   qword [rel gx_fl], 0            ; the guest's CF, after the add above
    call rbx
    pushfq
    pop  rdx
    call gx_mrg
    pop  rbx
    pop  rdx
    ret
%macro SHSZ 1
    %1   al, cl
    ret
    align 4, nop
    %1   ax, cl
    ret
    align 4, nop
    %1   eax, cl
    ret
    align 4, nop
    %1   rax, cl
    ret
%endmacro
align 4, nop
gx_s_rol: SHSZ rol
align 4, nop
gx_s_ror: SHSZ ror
align 4, nop
gx_s_rcl: SHSZ rcl
align 4, nop
gx_s_rcr: SHSZ rcr
align 4, nop
gx_s_shl: SHSZ shl
align 4, nop
gx_s_shr: SHSZ shr
align 4, nop
gx_s_sar: SHSZ sar

; gx_un: eax = op (0 inc 1 dec 2 neg 3 not), rdx = value → rax
gx_un:
    push rdx
    push rbx
    movzx ebx, byte [rel gx_sz]
    bsf  ebx, ebx
    lea  ebx, [rbx + rax*4]
    mov  rax, rdx
    lea  rdx, [rel gx_unt]
    movsxd rbx, dword [rdx + rbx*4]
    add  rbx, rdx
    bt   qword [rel gx_fl], 0            ; the guest's CF, after the add above
    call rbx
    pushfq
    pop  rdx
    cmp  byte [rel gx_nflag], 0          ; NOT keeps the flags
    jne  .k
    call gx_mrg
.k: mov  byte [rel gx_nflag], 0
    pop  rbx
    pop  rdx
    ret
%macro UNSZ 1
    %1   al
    ret
    align 4, nop
    %1   ax
    ret
    align 4, nop
    %1   eax
    ret
    align 4, nop
    %1   rax
    ret
%endmacro
align 4, nop
gx_u_inc: UNSZ inc
align 4, nop
gx_u_dec: UNSZ dec
align 4, nop
gx_u_neg: UNSZ neg
align 4, nop
gx_u_not: UNSZ not

; condition cc (0..15) → CF = 1 if true
gx_cc:
    push rax
    push rdx
    movzx eax, byte [rel gx_ccn]         ; where the test is, worked out first
    lea  rdx, [rel gx_cct]               ;   (the add would change the flags)
    movsxd rax, dword [rdx + rax*4]
    add  rax, rdx
    mov  [rel gx_cctgt], rax
    mov  rdx, [rel gx_fl]
    and  edx, GX_FMASK
    pushfq
    pop  rax
    and  eax, ~GX_FMASK
    or   eax, edx
    push rax
    popfq                                ; the guest's flags in the CPU
    jmp  [rel gx_cctgt]
%macro CCT 1
    %1   .t
    clc
    jmp  .x
%endmacro
.c0: CCT jo
.c1: CCT jno
.c2: CCT jb
.c3: CCT jae
.c4: CCT je
.c5: CCT jne
.c6: CCT jbe
.c7: CCT ja
.c8: CCT js
.c9: CCT jns
.ca: CCT jp
.cb: CCT jnp
.cc: CCT jl
.cd: CCT jge
.ce: CCT jle
.cf: CCT jg
.t: stc
.x: pop  rdx
    pop  rax
    ret

; ── the stack ───────────────────────────────────────────────────────────────
; the stack width: 64 in long mode, else SS's B bit
gx_ssz:
    mov  eax, 8
    cmp  byte [rel gx_m64], 0
    jne  .x
    mov  eax, 2
    test byte [rel gx_cr0], 1
    jz   .x
    bt   qword [rel gx_ar + 16], 14
    jnc  .x
    mov  eax, 4
.x: ret
; gx_push: rax = value, cl = bytes. CF = fault. Keeps rcx
gx_push:
    push rbx
    push rcx
    push rdx
    push rsi
    mov  rdx, rax
    movzx esi, cl
    call gx_ssz
    mov  rbx, [rel vx_g + 32]
    sub  rbx, rsi
    cmp  eax, 2
    jne  .a
    movzx ebx, bx
    jmp  .b
.a: cmp  eax, 4
    jne  .b
    mov  ebx, ebx
.b: mov  rax, rbx
    mov  ecx, 2
    call gx_segadd
    mov  ecx, esi
    call gx_wr
    jc   .x
    cmp  byte [rel gx_m64], 0
    jne  .q
    call gx_ssz
    cmp  eax, 2
    jne  .q
    mov  [rel vx_g + 32], bx
    clc
    jmp  .x
.q: mov  [rel vx_g + 32], rbx
    clc
.x: pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
; gx_pop: cl = bytes → rax. CF = fault
gx_pop:
    push rbx
    push rdx
    push rsi
    mov  rsi, rcx
    call gx_ssz
    mov  edx, eax
    mov  rax, [rel vx_g + 32]
    cmp  edx, 2
    jne  .a
    movzx eax, ax
.a: cmp  edx, 4
    jne  .b
    mov  eax, eax
.b: mov  rbx, rax                        ; offset
    push rcx
    mov  ecx, 2
    call gx_segadd
    pop  rcx
    call gx_rd
    jc   .x
    movzx ecx, cl
    add  rbx, rcx
    cmp  edx, 2
    jne  .c
    mov  [rel vx_g + 32], bx
    jmp  .ok
.c: cmp  edx, 4
    jne  .d
    mov  ebx, ebx
.d: mov  [rel vx_g + 32], rbx
.ok:clc
.x: mov  rcx, rsi
    pop  rsi
    pop  rdx
    pop  rbx
    ret

; ── segments ────────────────────────────────────────────────────────────────
; gx_ldseg: ecx = segment number, ax = selector. CF = no such descriptor
gx_ldseg:
    push rbx
    push rdx
    movzx eax, ax
    mov  [gx_sel + rcx*8], rax
    test byte [rel gx_cr0], 1
    jnz  .pm
    shl  eax, 4                          ; real mode: selector × 16
    mov  [gx_base + rcx*8], rax
    clc
    jmp  .x
.pm:test eax, ~3                         ; a null selector
    jnz  .d
    mov  qword [gx_base + rcx*8], 0
    mov  qword [gx_ar + rcx*8], 0x10000
    clc
    jmp  .x
.d: mov  edx, eax
    and  edx, ~7
    add  rdx, [rel gx_gdtb]
    mov  rax, rdx
    push rcx
    mov  cl, 8
    call gx_rd                           ; the descriptor
    pop  rcx
    jc   .x
    mov  rbx, rax
    mov  rdx, rax                        ; base 0..23 at 16, 24..31 at 56
    shr  rdx, 16
    and  edx, 0xFFFFFF
    mov  rax, rbx
    shr  rax, 56
    shl  eax, 24
    or   edx, eax
    mov  [gx_base + rcx*8], rdx
    mov  rax, rbx                        ; limit 0..15, 16..19 at 48
    and  eax, 0xFFFF
    mov  rdx, rbx
    shr  rdx, 48
    and  edx, 0xF
    shl  edx, 16
    or   eax, edx
    bt   rbx, 55                         ; G: in 4 KB units
    jnc  .l
    shl  eax, 12
    or   eax, 0xFFF
.l: mov  [gx_lim + rcx*8], rax
    mov  rax, rbx                        ; access rights as VMX keeps them
    shr  rax, 40
    and  eax, 0xF0FF
    mov  [gx_ar + rcx*8], rax
    clc
.x: pop  rdx
    pop  rbx
    ret

; ── interrupts and faults delivered to the face ─────────────────────────────
; gx_intr: eax = vector, r8 = error code (r9b bit 0: software INT, bit 1: an
; error code goes with it). rip is where the face resumes.
gx_intr:
    push rbx
    push rcx
    push rdx
    mov  ebx, eax
    test byte [rel gx_cr0], 1
    jnz  .pm
    ; real mode: FLAGS, CS, IP; IF and TF off; CS:IP from the IVT
    mov  rax, [rel gx_fl]
    mov  cl, 2
    call gx_push
    jc   .x
    mov  rax, [rel gx_sel + 8]
    call gx_push
    jc   .x
    mov  rax, [rel gx_rip]
    call gx_push
    jc   .x
    and  qword [rel gx_fl], ~0x300
    lea  eax, [rbx*4]
    add  rax, [rel gx_idtb]
    mov  cl, 4
    call gx_rd
    jc   .x
    movzx edx, ax
    mov  [rel gx_rip], rdx
    shr  eax, 16
    mov  ecx, 1
    call gx_ldseg
    jmp  .x
.pm:bt   qword [rel gx_efer], 10
    jc   .lm
    ; protected mode (ring 0 only): EFLAGS, CS, EIP, error code
    lea  eax, [rbx*8]
    add  rax, [rel gx_idtb]
    mov  cl, 8
    call gx_rd
    jc   .x
    mov  rdx, rax
    mov  rax, [rel gx_fl]
    mov  cl, 4
    call gx_push
    mov  rax, [rel gx_sel + 8]
    call gx_push
    mov  rax, [rel gx_rip]
    call gx_push
    test r9b, 2
    jz   .p1
    mov  rax, r8
    call gx_push
.p1:mov  rax, rdx                        ; gate: offset 0..15, 48..63; selector 16..31
    shr  rax, 40
    test al, 1                           ; an interrupt gate (not a trap gate): IF off
    jnz  .p2
    and  qword [rel gx_fl], ~0x200
.p2:and  qword [rel gx_fl], ~0x100
    mov  eax, edx
    and  eax, 0xFFFF
    mov  rcx, rdx
    shr  rcx, 48
    shl  ecx, 16
    or   eax, ecx
    mov  [rel gx_rip], rax
    mov  rax, rdx
    shr  rax, 16
    mov  ecx, 1
    call gx_ldseg
    jmp  .x
.lm:                                     ; long mode: SS RSP RFLAGS CS RIP (error)
    mov  eax, ebx
    shl  eax, 4
    add  rax, [rel gx_idtb]
    mov  cl, 8
    call gx_rd
    jc   .x
    mov  rdx, rax
    mov  eax, ebx
    shl  eax, 4
    add  rax, [rel gx_idtb]
    add  rax, 8
    mov  cl, 4
    call gx_rd
    jc   .x
    mov  [rel gx_tmp], rax               ; offset 32..63
    mov  rax, [rel vx_g + 32]
    mov  [rel gx_tmp2], rax
    push r10
    push r11
    mov  r10, rdx                        ; the CPL it enters: its selector's
    shr  r10, 16
    and  r10d, 3
    mov  r11, rdx                        ; its IST (1..7: that stack, always)
    shr  r11, 32
    and  r11d, 7
    movzx eax, byte [rel gx_sel + 8]     ; from user to kernel: the kernel's
    and  eax, 3                          ;   own stack, from its TSS (RSPn)
    cmp  eax, r10d
    jne  .sw
    test r11d, r11d
    jz   .ns
.sw:mov  rax, [rel gx_trsel]             ; the TSS: its base from the GDT's
    and  eax, 0xFFF8                     ;   16-byte system descriptor
    add  rax, [rel gx_gdtb]
    mov  [rel gx_tmp3], rax
    mov  cl, 8
    call gx_rd
    jc   .sf
    mov  rcx, rax
    shr  rcx, 16
    and  ecx, 0xFFFFFF
    shr  rax, 56
    shl  rax, 24
    or   rcx, rax
    push rcx
    mov  rax, [rel gx_tmp3]
    add  rax, 8
    mov  cl, 4
    call gx_rd
    pop  rcx
    jc   .sf
    shl  rax, 32
    or   rcx, rax
    lea  rax, [rcx + 4 + r10*8]          ; RSP0..2 at 4, 12, 20
    test r11d, r11d
    jz   .rs
    lea  rax, [rcx + 0x1C + r11*8]       ; IST1..7 at 0x24..
.rs:mov  cl, 8
    call gx_rd
    jc   .sf
    mov  [rel vx_g + 32], rax
.ns:and  qword [rel vx_g + 32], ~15
    mov  byte [rel gx_m64], 1
    mov  cl, 8
    mov  rax, [rel gx_sel + 16]
    call gx_push
    mov  rax, [rel gx_tmp2]
    call gx_push
    mov  rax, [rel gx_fl]
    call gx_push
    mov  rax, [rel gx_sel + 8]
    call gx_push
    mov  rax, [rel gx_rip]
    call gx_push
    test r9b, 2
    jz   .l0
    mov  rax, r8
    call gx_push
.l0:movzx eax, byte [rel gx_sel + 8]
    and  eax, 3
    cmp  eax, r10d
    je   .l9
    mov  [rel gx_sel + 16], r10          ; a CPL change: SS null (its RPL)
.l9:pop  r11
    pop  r10
    jmp  .l1
.sf:pop  r11
    pop  r10
    jmp  .x
.l1:mov  rax, rdx
    shr  rax, 40
    test al, 1
    jnz  .l2
    and  qword [rel gx_fl], ~0x200
.l2:and  qword [rel gx_fl], ~0x100
    mov  eax, edx
    and  eax, 0xFFFF
    mov  rcx, rdx
    shr  rcx, 48
    shl  ecx, 16
    or   eax, ecx
    mov  rcx, [rel gx_tmp]
    shl  rcx, 32
    or   rax, rcx
    mov  [rel gx_rip], rax
    mov  rax, rdx
    shr  rax, 16
    mov  ecx, 1
    call gx_ldseg
.x: pop  rdx
    pop  rcx
    pop  rbx
    ret

; gx_fault: eax = vector (a fault: rip back at the instruction), r8/r9 as gx_intr
gx_fault:
    mov  rcx, [rel gx_ip0]
    mov  [rel gx_rip], rcx
    cmp  eax, 14
    jne  .d
    mov  rcx, [rel gx_cr2]
.d: push rdx                             ; the same fault (where, what address,
    mov  rdx, [rel gx_ip0]               ;   which vector) again and again is a
    xor  rdx, rcx                        ;   loop; any other fault is a fault (a
    xor  rdx, rax                        ;   program's pages coming in): the count
    cmp  rdx, [rel gx_fsig]              ;   was never reset, so the 64th fault
    je   .same                           ;   of a whole boot stopped Alpine's
    mov  [rel gx_fsig], rdx              ;   first program
    mov  dword [rel gx_nfault], 0
.same:
    pop  rdx
    inc  dword [rel gx_nfault]
    cmp  dword [rel gx_nfault], 64       ; faulting in a loop: stop and say so
    jb   .g
    mov  byte [rel gx_stop], 4
    mov  [rel gx_fvec], eax
    mov  eax, 2
    ret
.g: call gx_intr
    xor  eax, eax
    ret

; a memory access failed: the face's #PF, or it stops (outside its RAM)
gx_mfail:
    cmp  byte [rel gx_stop], 3
    je   gx_halt3
    mov  byte [rel gx_pfault], 0
    mov  eax, 14
    mov  r8, [rel gx_pferr]
    mov  r9d, 2
    jmp  gx_fault
gx_halt3:
    mov  eax, 2
    ret

; ── the face asks its devices: the exit VT-x made, made here ────────────────
; gx_exit: eax = reason, ecx = instruction length, rip at the instruction
gx_exit:
    push rax
    mov  eax, ecx
    mov  edx, 0x440C
    call gx_vmw
    mov  rax, [rel gx_ip0]
    mov  [rel gx_rip], rax
    pop  rax
    call tf_exit
    mov  byte [rel gx_evnow], 1
    cmp  eax, 1
    je   .go
    test eax, eax
    jz   .st
    mov  eax, 1                          ; the device ended the share
    ret
.go:xor  eax, eax
    ret
.st:mov  byte [rel gx_stop], 5
    mov  eax, 2
    ret

; gx_len: ecx = this instruction's length
gx_len:
    mov  rcx, [rel gx_rip]
    sub  rcx, [rel gx_ip0]
    ret

; gx_io: dx = port, cl = size (1 2 4), ch bit 0 = in, bit 1 = port in DX
gx_io:
    movzx eax, dx
    shl  eax, 16
    movzx edx, cl
    dec  edx
    or   eax, edx
    test ch, 1
    jz   .o
    or   eax, 8
.o: test ch, 2
    jnz  .dx
    or   eax, 0x40
.dx:test ch, 4                           ; string (INS / OUTS)
    jz   .ns
    or   eax, 0x10
.ns:test ch, 8                           ; with REP: the count in rCX
    jz   .nr
    or   eax, 0x20
.nr:mov  edx, 0x6400
    call gx_vmw
    call gx_len
    mov  eax, 30
    jmp  gx_exit

; ── the instructions ────────────────────────────────────────────────────────
gx_ud:                                   ; not given yet: stop and say which
    mov  byte [rel gx_stop], 1
    mov  eax, 2
    ret

gx_go:
    xor  eax, eax
    ret

; 00-3F: the eight ALU operations, six forms each
gx_i_alu:
    mov  eax, [rel gx_op]
    mov  ebx, eax
    shr  ebx, 3                          ; the operation
    and  eax, 7                          ; the form
    cmp  eax, 4
    jae  .acc
    mov  dl, [rel gx_osz]
    test al, 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    push rax
    call gx_modrm
    pop  rax
    test al, 2
    jnz  .rm2r
    call gx_rmget                        ; r/m op= reg
    jc   gx_mfail
    mov  rdx, rax
    call gx_regget
    mov  rcx, rax
    mov  eax, ebx
    call gx_alu
    cmp  ebx, 7
    je   gx_go
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.rm2r:                                   ; reg op= r/m
    call gx_rmget
    jc   gx_mfail
    mov  rcx, rax
    call gx_regget
    mov  rdx, rax
    mov  eax, ebx
    call gx_alu
    cmp  ebx, 7
    je   gx_go
    call gx_regset
    jmp  gx_go
.acc:                                    ; AL/eAX op= imm
    mov  dl, [rel gx_osz]
    cmp  al, 4
    jne  .a1
    mov  dl, 1
.a1:mov  [rel gx_sz], dl
    call gx_fimm
    mov  rcx, rax
    push rcx
    xor  ecx, ecx
    call gx_rget
    pop  rcx
    mov  rdx, rax
    mov  eax, ebx
    call gx_alu
    cmp  ebx, 7
    je   gx_go
    xor  ecx, ecx
    call gx_rset
    jmp  gx_go

; 80 81 83: ALU r/m, imm
gx_i_grp1:
    mov  dl, [rel gx_osz]
    cmp  byte [rel gx_op], 0x80
    jne  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    mov  al, [rel gx_sz]
    push rax
    cmp  byte [rel gx_op], 0x83
    jne  .i
    mov  byte [rel gx_sz], 1
.i: call gx_fimm
    pop  rcx
    mov  [rel gx_sz], cl
    mov  [rel gx_tmp], rax
    call gx_rmget
    jc   gx_mfail
    mov  rdx, rax
    mov  rcx, [rel gx_tmp]
    movzx eax, byte [rel gx_reg]
    and  eax, 7
    mov  ebx, eax
    call gx_alu
    cmp  ebx, 7
    je   gx_go
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go

; 84 85 TEST r/m, reg
gx_i_test:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    mov  rdx, rax
    call gx_regget
    mov  rcx, rax
    mov  eax, 4
    call gx_alu
    jmp  gx_go
; A8 A9 TEST acc, imm
gx_i_testa:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_fimm
    mov  rcx, rax
    push rcx
    xor  ecx, ecx
    call gx_rget
    pop  rcx
    mov  rdx, rax
    mov  eax, 4
    call gx_alu
    jmp  gx_go

; 86 87 XCHG r/m, reg
gx_i_xchg:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    mov  rbx, rax
    call gx_regget
    call gx_rmset
    jc   gx_mfail
    mov  rax, rbx
    call gx_regset
    jmp  gx_go
; 90-97 XCHG eAX, reg (90 = NOP, F3 90 = PAUSE)
gx_i_xchga:
    mov  ecx, [rel gx_op]
    and  ecx, 7
    test byte [rel gx_rex], 1
    jz   .r
    or   ecx, 8
.r: test ecx, ecx
    jz   gx_go
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_rget
    mov  rbx, rax
    push rcx
    xor  ecx, ecx
    call gx_rget
    pop  rcx
    call gx_rset
    mov  rax, rbx
    xor  ecx, ecx
    call gx_rset
    jmp  gx_go

; 88-8B MOV
gx_i_mov:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    test byte [rel gx_op], 2
    jnz  .r
    call gx_regget
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.r: call gx_rmget
    jc   gx_mfail
    call gx_regset
    jmp  gx_go
; 8C MOV r/m, Sreg
gx_i_movfs:
    mov  byte [rel gx_sz], 2
    call gx_modrm
    movzx ecx, byte [rel gx_reg]
    and  ecx, 7
    mov  rax, [gx_sel + rcx*8]
    cmp  byte [rel gx_mod], 3
    jne  .m
    mov  cl, [rel gx_osz]
    mov  [rel gx_sz], cl
.m: call gx_rmset
    jc   gx_mfail
    jmp  gx_go
; 8E MOV Sreg, r/m
gx_i_movts:
    mov  byte [rel gx_sz], 2
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    movzx ecx, byte [rel gx_reg]
    and  ecx, 7
    call gx_ldseg
    cmp  ecx, 2
    jne  gx_go
    mov  byte [rel gx_shadow], 1         ; MOV SS: the next instruction too
    jmp  gx_go
; 8D LEA
gx_i_lea:
    call gx_modrm
    mov  rax, [rel gx_eoff]
    cmp  byte [rel gx_ripr], 0
    je   .n
    add  rax, [rel gx_rip]
.n: mov  cl, [rel gx_osz]
    mov  [rel gx_sz], cl
    call gx_regset
    jmp  gx_go
; 8F POP r/m
gx_i_popm:
    mov  al, [rel gx_osz]
    cmp  byte [rel gx_m64], 0
    je   .s
    cmp  al, 2
    je   .s
    mov  al, 8
.s: mov  [rel gx_sz], al
    mov  cl, al
    call gx_pop
    jc   gx_mfail
    mov  rbx, rax
    call gx_modrm
    mov  rax, rbx
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go

; push/pop width: 16 with 66, else 64 in long mode, else the code's width
gx_psz:
    mov  al, [rel gx_osz]
    cmp  byte [rel gx_m64], 0
    je   .x
    cmp  al, 2
    je   .x
    mov  al, 8
.x: mov  [rel gx_sz], al
    mov  cl, al
    ret
; 50-57 PUSH reg
gx_i_push:
    mov  ecx, [rel gx_op]
    and  ecx, 7
    test byte [rel gx_rex], 1
    jz   .r
    or   ecx, 8
.r: push rcx
    call gx_psz
    pop  rcx
    call gx_rget
    mov  cl, [rel gx_sz]
    call gx_push
    jc   gx_mfail
    jmp  gx_go
; 58-5F POP reg
gx_i_pop:
    call gx_psz
    call gx_pop
    jc   gx_mfail
    mov  ecx, [rel gx_op]
    and  ecx, 7
    test byte [rel gx_rex], 1
    jz   .r
    or   ecx, 8
.r: call gx_rset
    jmp  gx_go
; 68 6A PUSH imm
gx_i_pushi:
    call gx_psz
    push rcx
    cmp  byte [rel gx_op], 0x6A
    jne  .w
    mov  byte [rel gx_sz], 1
.w: cmp  byte [rel gx_sz], 8
    jne  .i
    mov  byte [rel gx_sz], 4
.i: call gx_fimm
    pop  rcx
    call gx_push
    jc   gx_mfail
    jmp  gx_go
; 06 0E 16 1E PUSH ES/CS/SS/DS, 07 17 1F POP
gx_i_pushs:
    call gx_psz                          ; (it sets al: the value after it)
    mov  edx, [rel gx_op]
    shr  edx, 3
    mov  rax, [gx_sel + rdx*8]
    call gx_push
    jc   gx_mfail
    jmp  gx_go
gx_i_pops:
    call gx_psz
    call gx_pop
    jc   gx_mfail
    mov  ecx, [rel gx_op]
    shr  ecx, 3
    call gx_ldseg
    cmp  ecx, 2
    jne  gx_go
    mov  byte [rel gx_shadow], 1
    jmp  gx_go
; 60 PUSHA / 61 POPA
gx_i_pusha:
    mov  rbx, [rel vx_g + 32]
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    xor  esi, esi
.l: mov  rax, [vx_g + rsi*8]
    cmp  esi, 4
    jne  .p
    mov  rax, rbx
.p: mov  cl, [rel gx_sz]
    call gx_push
    jc   gx_mfail
    inc  esi
    cmp  esi, 8
    jb   .l
    jmp  gx_go
gx_i_popa:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    mov  esi, 7
.l: mov  cl, [rel gx_sz]
    call gx_pop
    jc   gx_mfail
    cmp  esi, 4
    je   .n
    mov  ecx, esi
    call gx_rset
.n: dec  esi
    jns  .l
    jmp  gx_go

; 70-7F Jcc rel8
gx_i_jcc8:
    call gx_fb
    movsx rbx, al
    mov  eax, [rel gx_op]
    and  eax, 15
    mov  [rel gx_ccn], al
    call gx_cc
    jnc  gx_go
gx_jrel:                                 ; rbx = displacement
    mov  rax, [rel gx_rip]
    add  rax, rbx
    cmp  byte [rel gx_osz], 2
    jne  .s
    movzx eax, ax
.s: cmp  byte [rel gx_osz], 4
    jne  .x
    cmp  byte [rel gx_m64], 0
    jne  .x
    mov  eax, eax
.x: mov  [rel gx_rip], rax
    jmp  gx_go
; 0F 80-8F Jcc rel16/32
gx_i_jcc:
    call gx_frel
    mov  eax, [rel gx_op2]
    and  eax, 15
    mov  [rel gx_ccn], al
    call gx_cc
    jnc  gx_go
    jmp  gx_jrel
gx_frel:                                 ; rbx = rel16/rel32
    cmp  byte [rel gx_osz], 2
    jne  .d
    call gx_fw
    movsx rbx, ax
    ret
.d: call gx_fd
    movsxd rbx, eax
    ret
; EB JMP rel8, E9 JMP rel
gx_i_jmp8:
    call gx_fb
    movsx rbx, al
    jmp  gx_jrel
gx_i_jmp:
    call gx_frel
    jmp  gx_jrel
; E8 CALL rel
gx_i_call:
    call gx_frel
    call gx_psz
    mov  rax, [rel gx_rip]
    call gx_push
    jc   gx_mfail
    jmp  gx_jrel
; C3 RET, C2 RET imm16
gx_i_ret:
    xor  ebx, ebx
    cmp  byte [rel gx_op], 0xC2
    jne  .r
    call gx_fw
    mov  ebx, eax
.r: call gx_psz
    call gx_pop
    jc   gx_mfail
    cmp  byte [rel gx_sz], 2
    jne  .s
    movzx eax, ax
.s: mov  [rel gx_rip], rax
    add  [rel vx_g + 32], rbx
    jmp  gx_go
; E0-E3 LOOPNE LOOPE LOOP JCXZ
gx_i_loop:
    call gx_fb
    movsx rbx, al
    mov  rax, [rel vx_g + 8]
    cmp  byte [rel gx_asz], 2
    jne  .a
    movzx eax, ax
.a: cmp  byte [rel gx_asz], 4
    jne  .b
    mov  eax, eax
.b: cmp  byte [rel gx_op], 0xE3
    je   .jz
    dec  rax
    cmp  byte [rel gx_asz], 2
    jne  .c
    mov  [rel vx_g + 8], ax
    movzx eax, ax
    jmp  .d
.c: cmp  byte [rel gx_asz], 4
    jne  .c8
    mov  eax, eax
.c8:mov  [rel vx_g + 8], rax
.d: test rax, rax
    jz   gx_go
    cmp  byte [rel gx_op], 0xE2
    je   gx_jrel
    bt   qword [rel gx_fl], 6
    setc al
    cmp  byte [rel gx_op], 0xE1
    sete ah
    cmp  al, ah
    jne  gx_go
    jmp  gx_jrel
.jz:test rax, rax
    jz   gx_jrel
    jmp  gx_go

; B0-B7 MOV reg8, imm8; B8-BF MOV reg, imm
gx_i_movi8:
    mov  byte [rel gx_sz], 1
    call gx_fb
    movzx eax, al
    jmp  gx_movir
gx_i_movi:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    cmp  al, 8
    je   .q
    cmp  al, 2
    je   .w
    call gx_fd
    jmp  gx_movir
.w: call gx_fw
    jmp  gx_movir
.q: call gx_fq
gx_movir:
    mov  ecx, [rel gx_op]
    and  ecx, 7
    test byte [rel gx_rex], 1
    jz   .r
    or   ecx, 8
.r: call gx_rset
    jmp  gx_go
; C6 C7 MOV r/m, imm
gx_i_movmi:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    mov  bl, [rel gx_sz]
    cmp  bl, 8
    jne  .i
    mov  byte [rel gx_sz], 4
.i: call gx_fimm
    mov  [rel gx_sz], bl
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
; A0-A3 MOV acc, moffs
gx_i_moffs:
    movzx eax, byte [rel gx_asz]
    cmp  al, 2
    je   .w
    cmp  al, 4
    je   .d
    call gx_fq
    jmp  .o
.w: call gx_fw
    jmp  .o
.d: call gx_fd
.o: movzx ecx, byte [rel gx_seg]
    cmp  cl, 0xFF
    jne  .sg
    mov  ecx, 3
.sg:call gx_segadd
    mov  rbx, rax
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    test byte [rel gx_op], 2
    jnz  .st
    mov  rax, rbx
    mov  cl, dl
    call gx_rd
    jc   gx_mfail
    xor  ecx, ecx
    call gx_rset
    jmp  gx_go
.st:xor  ecx, ecx
    call gx_rget
    mov  rdx, rax
    mov  rax, rbx
    mov  cl, [rel gx_sz]
    call gx_wr
    jc   gx_mfail
    jmp  gx_go

; 40-47 INC / 48-4F DEC (not in long mode: those are REX)
gx_i_incr:
    mov  ecx, [rel gx_op]
    and  ecx, 7
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_rget
    mov  rdx, rax
    mov  eax, [rel gx_op]
    shr  eax, 3
    and  eax, 1
    call gx_un
    call gx_rset
    jmp  gx_go

; FE / FF group
gx_i_grp4:
    mov  byte [rel gx_sz], 1
    jmp  gx_grp45
gx_i_grp5:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
gx_grp45:
    call gx_modrm
    movzx eax, byte [rel gx_reg]
    and  eax, 7
    cmp  eax, 2
    jae  .o
    mov  ebx, eax                        ; INC DEC r/m
    call gx_rmget
    jc   gx_mfail
    mov  rdx, rax
    mov  eax, ebx
    call gx_un
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.o: cmp  byte [rel gx_op], 0xFE
    je   gx_ud
    cmp  eax, 2
    je   .call
    cmp  eax, 4
    je   .jmp
    cmp  eax, 6
    je   .push
    cmp  eax, 3
    je   .callf
    cmp  eax, 5
    je   .jmpf
    jmp  gx_ud
.call:
    cmp  byte [rel gx_m64], 0
    je   .c1
    cmp  byte [rel gx_sz], 2
    je   .c1
    mov  byte [rel gx_sz], 8
.c1:call gx_rmget
    jc   gx_mfail
    mov  rbx, rax
    mov  rax, [rel gx_rip]
    mov  cl, [rel gx_sz]
    call gx_push
    jc   gx_mfail
    mov  [rel gx_rip], rbx
    jmp  gx_go
.jmp:
    cmp  byte [rel gx_m64], 0
    je   .j1
    mov  byte [rel gx_sz], 8
.j1:call gx_rmget
    jc   gx_mfail
    mov  [rel gx_rip], rax
    jmp  gx_go
.push:
    cmp  byte [rel gx_m64], 0
    je   .p1
    cmp  byte [rel gx_sz], 2
    je   .p1
    mov  byte [rel gx_sz], 8
.p1:call gx_rmget
    jc   gx_mfail
    mov  cl, [rel gx_sz]
    call gx_push
    jc   gx_mfail
    jmp  gx_go
.callf:                                  ; CALL FAR [m]: offset, then selector
    call .far
    jc   gx_mfail
    mov  rax, [rel gx_sel + 8]
    mov  cl, [rel gx_sz]
    call gx_push
    jc   gx_mfail
    mov  rax, [rel gx_rip]
    call gx_push
    jc   gx_mfail
    jmp  .fj
.jmpf:
    call .far
    jc   gx_mfail
.fj:mov  [rel gx_rip], rbx
    mov  ax, [rel gx_tmp]
    mov  ecx, 1
    call gx_ldseg
    jmp  gx_go
.far:
    call gx_ea
    mov  rsi, rax
    mov  cl, [rel gx_sz]
    call gx_rd
    jc   .fx
    mov  rbx, rax
    movzx eax, byte [rel gx_sz]
    add  rax, rsi
    mov  cl, 2
    call gx_rd
    jc   .fx
    mov  [rel gx_tmp], rax
.fx:ret

; F6 / F7 group: TEST NOT NEG MUL IMUL DIV IDIV
gx_i_grp3:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    movzx ebx, byte [rel gx_reg]
    and  ebx, 7
    cmp  ebx, 1
    ja   .nt
    mov  bl, [rel gx_sz]                 ; TEST r/m, imm
    cmp  bl, 8
    jne  .t1
    mov  byte [rel gx_sz], 4
.t1:call gx_fimm
    mov  [rel gx_sz], bl
    mov  rcx, rax
    call gx_rmget
    jc   gx_mfail
    mov  rdx, rax
    mov  eax, 4
    call gx_alu
    jmp  gx_go
.nt:call gx_rmget
    jc   gx_mfail
    mov  rdx, rax
    cmp  ebx, 3
    ja   .md
    mov  eax, ebx                        ; 2 NOT, 3 NEG
    cmp  eax, 2
    jne  .ng
    mov  byte [rel gx_nflag], 1
    mov  eax, 3
    call gx_un
    jmp  .wb
.ng:mov  eax, 2
    call gx_un
.wb:call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.md:mov  rcx, rdx                        ; the operand
    call gx_muldiv
    test eax, eax
    jz   gx_go
    mov  eax, 0                          ; #DE
    xor  r9d, r9d
    jmp  gx_fault

; gx_muldiv: ebx = 4 MUL 5 IMUL 6 DIV 7 IDIV, rcx = operand, gx_sz → eax = 1 #DE
gx_muldiv:
    push rbx
    push rsi
    push rdi
    mov  rsi, [rel vx_g]                 ; rax
    mov  rdi, [rel vx_g + 16]            ; rdx
    movzx eax, byte [rel gx_sz]
    cmp  eax, 1
    je   .b
    cmp  eax, 2
    je   .w
    cmp  eax, 4
    je   .d
    ; 64-bit
    cmp  ebx, 6
    jae  .q6
    mov  rax, rsi
    cmp  ebx, 4
    jne  .q5
    mul  rcx
    jmp  .qf
.q5:imul rcx
.qf:call .fl
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    jmp  .ok
.q6:test rcx, rcx
    jz   .de
    cmp  ebx, 7
    je   .q7
    cmp  rdi, rcx                        ; quotient fits
    jae  .de
    mov  rax, rsi
    mov  rdx, rdi
    div  rcx
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    jmp  .ok
.q7:call .idiv64
    test eax, eax
    jnz  .de
    jmp  .ok
.d: mov  eax, esi
    mov  edx, edi
    cmp  ebx, 6
    jae  .d6
    cmp  ebx, 4
    jne  .d5
    mul  ecx
    jmp  .df
.d5:imul ecx
.df:call .fl
    mov  eax, eax
    mov  edx, edx
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    jmp  .ok
.d6:test ecx, ecx
    jz   .de
    shl  rdx, 32                         ; the 64-bit dividend, done in 64 bits
    mov  eax, eax
    or   rax, rdx
    cmp  ebx, 7
    je   .d7
    mov  ecx, ecx
    xor  edx, edx
    div  rcx
    mov  r8, rax
    shr  r8, 32
    jnz  .de
    jmp  .dw
.d7:movsxd rcx, ecx
    cmp  rcx, -1
    jne  .d7a
    mov  r8, 0x8000000000000000
    cmp  rax, r8
    je   .de
.d7a:
    cqo
    idiv rcx
    movsxd r8, eax
    cmp  r8, rax
    jne  .de
.dw:mov  eax, eax
    mov  edx, edx
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    jmp  .ok
.w: mov  eax, esi
    mov  edx, edi
    cmp  ebx, 6
    jae  .w6
    cmp  ebx, 4
    jne  .w5
    mul  cx
    jmp  .wf
.w5:imul cx
.wf:call .fl
    mov  [rel vx_g], ax
    mov  [rel vx_g + 16], dx
    jmp  .ok
.w6:test cx, cx
    jz   .de
    movzx eax, si
    movzx edx, di
    shl  edx, 16
    or   eax, edx
    cmp  ebx, 7
    je   .w7
    movzx ecx, cx
    xor  edx, edx
    div  ecx
    cmp  eax, 0xFFFF
    ja   .de
    jmp  .ww
.w7:movsx ecx, cx
    cmp  ecx, -1
    jne  .w7a
    cmp  eax, 0x80000000
    je   .de
.w7a:
    cdq
    idiv ecx
    movsx r8d, ax
    cmp  r8d, eax
    jne  .de
.ww:mov  [rel vx_g], ax
    mov  [rel vx_g + 16], dx
    jmp  .ok
.b: mov  eax, esi
    cmp  ebx, 6
    jae  .b6
    cmp  ebx, 4
    jne  .b5
    mul  cl
    jmp  .bf
.b5:imul cl
.bf:call .fl
    mov  [rel vx_g], ax
    jmp  .ok
.b6:test cl, cl
    jz   .de
    movzx eax, si
    cmp  ebx, 7
    je   .b7
    movzx ecx, cl
    xor  edx, edx
    div  ecx
    cmp  eax, 0xFF
    ja   .de
    mov  ah, dl
    mov  [rel vx_g], ax
    jmp  .ok
.b7:movsx eax, ax
    movsx ecx, cl
    cdq
    idiv ecx
    movsx r8d, al
    cmp  r8d, eax
    jne  .de
    mov  ah, dl
    mov  [rel vx_g], ax
.ok:xor  eax, eax
    jmp  .x
.de:mov  eax, 1
.x: pop  rdi
    pop  rsi
    pop  rbx
    ret
.fl:pushfq                               ; CF OF from the multiply
    push rdx
    mov  rdx, [rsp + 8]
    and  edx, 0x801
    and  qword [rel gx_fl], ~0x801
    or   [rel gx_fl], rdx
    pop  rdx
    popfq
    ret
.idiv64:                                 ; rdi:rsi / rcx signed, checked first
    push rbx
    mov  rax, rsi
    mov  rdx, rdi
    mov  rbx, rdx                        ; |dividend|
    test rdx, rdx
    jns  .i1
    not  rax
    not  rdx
    add  rax, 1
    adc  rdx, 0
.i1:mov  r8, rcx                         ; |divisor|
    test r8, r8
    jns  .i2
    neg  r8
.i2:cmp  rdx, r8
    jae  .ibad
    div  r8                              ; |q| |r|
    mov  r9, rbx
    xor  r9, rcx                         ; quotient's sign
    test r9, r9
    jns  .i3
    neg  rax
    jg   .ibad                           ; (it was > 2^63)
    jmp  .i4
.i3:test rax, rax
    js   .ibad
.i4:test rbx, rbx
    jns  .i5
    neg  rdx
.i5:mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    xor  eax, eax
    pop  rbx
    ret
.ibad:
    mov  eax, 1
    pop  rbx
    ret

; C0 C1 D0-D3 shifts and rotates
gx_i_shift:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    mov  eax, [rel gx_op]
    mov  bl, 1
    cmp  al, 0xD2
    jb   .c
    mov  bl, [rel vx_g + 8]              ; CL
.c: cmp  al, 0xC2
    jae  .r
    call gx_fb
    mov  bl, al
.r: call gx_rmget
    jc   gx_mfail
    mov  rdx, rax
    mov  cl, bl
    movzx eax, byte [rel gx_reg]
    and  eax, 7
    call gx_shf
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go

; 98 CBW/CWDE/CDQE, 99 CWD/CDQ/CQO
gx_i_cbw:
    mov  rax, [rel vx_g]
    cmp  byte [rel gx_osz], 2
    jne  .d
    movsx ax, al
    mov  [rel vx_g], ax
    jmp  gx_go
.d: cmp  byte [rel gx_osz], 4
    jne  .q
    cwde
    mov  [rel vx_g], rax
    jmp  gx_go
.q: cdqe
    mov  [rel vx_g], rax
    jmp  gx_go
gx_i_cwd:
    mov  rax, [rel vx_g]
    cmp  byte [rel gx_osz], 2
    jne  .d
    cwd
    mov  [rel vx_g + 16], dx
    jmp  gx_go
.d: cmp  byte [rel gx_osz], 4
    jne  .q
    cdq
    mov  edx, edx
    mov  [rel vx_g + 16], rdx
    jmp  gx_go
.q: cqo
    mov  [rel vx_g + 16], rdx
    jmp  gx_go

; 9C PUSHF, 9D POPF, 9E SAHF, 9F LAHF
gx_i_pushf:
    call gx_psz
    mov  rax, [rel gx_fl]
    and  eax, 0x00FCFFFF
    call gx_push
    jc   gx_mfail
    jmp  gx_go
gx_i_popf:
    call gx_psz
    call gx_pop
    jc   gx_mfail
    mov  rcx, [rel gx_fl]
    cmp  byte [rel gx_sz], 2
    jne  .d
    mov  cx, ax
    mov  rax, rcx
.d: and  eax, 0x3F7FD5
    or   eax, 2
    mov  [rel gx_fl], rax
    mov  byte [rel gx_evnow], 1
    jmp  gx_go
gx_i_sahf:
    mov  al, [rel vx_g + 1]
    and  al, 0xD5
    and  byte [rel gx_fl], ~0xD5
    or   [rel gx_fl], al
    jmp  gx_go
gx_i_lahf:
    mov  al, [rel gx_fl]
    or   al, 2
    mov  [rel vx_g + 1], al
    jmp  gx_go

; flag instructions
gx_i_clc:
    and  qword [rel gx_fl], ~1
    jmp  gx_go
gx_i_stc:
    or   qword [rel gx_fl], 1
    jmp  gx_go
gx_i_cmc:
    xor  qword [rel gx_fl], 1
    jmp  gx_go
gx_i_cli:
    and  qword [rel gx_fl], ~0x200
    jmp  gx_go
gx_i_sti:
    bt   qword [rel gx_fl], 9
    jc   gx_go
    or   qword [rel gx_fl], 0x200
    mov  byte [rel gx_shadow], 1         ; one instruction before an interrupt
    jmp  gx_go
gx_i_cld:
    and  qword [rel gx_fl], ~0x400
    jmp  gx_go
gx_i_std:
    or   qword [rel gx_fl], 0x400
    jmp  gx_go

; F4 HLT: its share ends; an interrupt wakes it
gx_i_hlt:
    mov  byte [rel gx_halt], 1
    mov  eax, 1
    ret

; CD INT n, CC INT3
gx_i_int:
    call gx_fb
    movzx eax, al
    jmp  gx_int1
gx_i_int3:
    mov  eax, 3
gx_int1:
    mov  r9d, 1
    xor  r8d, r8d
    call gx_intr
    jmp  gx_go
; CF IRET
gx_i_iret:
    test byte [rel gx_cr0], 1
    jnz  .pm
    mov  cl, 2
    cmp  byte [rel gx_osz], 4
    jne  .r
    mov  cl, 4
.r: call gx_pop
    jc   gx_mfail
    mov  rbx, rax
    call gx_pop
    jc   gx_mfail
    mov  rsi, rax
    call gx_pop
    jc   gx_mfail
    mov  rdx, [rel gx_fl]
    cmp  cl, 2
    jne  .r4
    mov  dx, ax
    mov  rax, rdx
.r4:and  eax, 0x3F7FD5
    or   eax, 2
    mov  [rel gx_fl], rax
    mov  [rel gx_rip], rbx
    mov  eax, esi
    mov  ecx, 1
    call gx_ldseg
    mov  byte [rel gx_evnow], 1
    jmp  gx_go
.pm:mov  cl, [rel gx_osz]
    call gx_pop
    jc   gx_mfail
    mov  rbx, rax                        ; rip
    call gx_pop
    jc   gx_mfail
    mov  rsi, rax                        ; cs
    call gx_pop
    jc   gx_mfail
    mov  rdi, rax                        ; flags
    cmp  byte [rel gx_m64], 0
    je   .p32
    call gx_pop                          ; rsp, ss
    jc   gx_mfail
    mov  [rel gx_tmp], rax
    call gx_pop
    jc   gx_mfail
    mov  [rel gx_tmp2], rax
.p32:
    mov  rax, rdi
    and  eax, 0x3F7FD5
    or   eax, 2
    mov  [rel gx_fl], rax
    mov  [rel gx_rip], rbx
    mov  eax, esi
    mov  ecx, 1
    call gx_ldseg
    cmp  byte [rel gx_m64], 0
    je   .px
    mov  rax, [rel gx_tmp]
    mov  [rel vx_g + 32], rax
    mov  rax, [rel gx_tmp2]
    mov  ecx, 2
    call gx_ldseg
.px:mov  byte [rel gx_evnow], 1
    jmp  gx_go

; EA JMP FAR ptr16:16/32
gx_i_jmpf:
    cmp  byte [rel gx_osz], 2
    jne  .d
    call gx_fw
    jmp  .s
.d: call gx_fd
.s: mov  rbx, rax
    call gx_fw
    mov  [rel gx_rip], rbx
    mov  ecx, 1
    call gx_ldseg
    jmp  gx_go
; 9A CALL FAR ptr
gx_i_callf:
    cmp  byte [rel gx_osz], 2
    jne  .d
    call gx_fw
    jmp  .s
.d: call gx_fd
.s: mov  rbx, rax
    call gx_fw
    mov  [rel gx_tmp], rax
    mov  rax, [rel gx_sel + 8]
    mov  cl, [rel gx_osz]
    call gx_push
    jc   gx_mfail
    mov  rax, [rel gx_rip]
    call gx_push
    jc   gx_mfail
    mov  [rel gx_rip], rbx
    mov  ax, [rel gx_tmp]
    mov  ecx, 1
    call gx_ldseg
    jmp  gx_go
; CB RETF, CA RETF imm16
gx_i_retf:
    xor  ebx, ebx
    cmp  byte [rel gx_op], 0xCA
    jne  .r
    call gx_fw
    mov  ebx, eax
.r: mov  cl, [rel gx_osz]
    call gx_pop
    jc   gx_mfail
    mov  rsi, rax
    call gx_pop
    jc   gx_mfail
    mov  [rel gx_rip], rsi
    mov  ecx, 1
    call gx_ldseg
    add  [rel vx_g + 32], rbx
    jmp  gx_go

; C9 LEAVE, C8 ENTER (level 0)
gx_i_leave:
    call gx_ssz
    mov  rcx, [rel vx_g + 40]
    cmp  eax, 2
    jne  .a
    mov  [rel vx_g + 32], cx
    jmp  .b
.a: mov  [rel vx_g + 32], rcx
.b: call gx_psz
    call gx_pop
    jc   gx_mfail
    mov  ecx, 5
    call gx_rset
    jmp  gx_go
gx_i_enter:
    call gx_fw
    mov  ebx, eax                        ; frame size
    call gx_fb
    test al, al
    jnz  gx_ud
    call gx_psz
    mov  rax, [rel vx_g + 40]
    call gx_push
    jc   gx_mfail
    mov  rax, [rel vx_g + 32]
    mov  ecx, 5
    call gx_rset
    sub  [rel vx_g + 32], rbx
    jmp  gx_go

; D7 XLAT
gx_i_xlat:
    movzx eax, byte [rel vx_g]
    add  rax, [rel vx_g + 24]
    cmp  byte [rel gx_asz], 2
    jne  .a
    movzx eax, ax
.a: movzx ecx, byte [rel gx_seg]
    cmp  cl, 0xFF
    jne  .s
    mov  ecx, 3
.s: call gx_segadd
    mov  cl, 1
    call gx_rd
    jc   gx_mfail
    mov  [rel vx_g], al
    jmp  gx_go

; E4 E5 IN acc, imm8; E6 E7 OUT; EC ED IN acc, DX; EE EF OUT
gx_i_io:
    mov  eax, [rel gx_op]
    mov  cl, 1
    test al, 1
    jz   .s
    mov  cl, [rel gx_osz]
    cmp  cl, 8
    jne  .s
    mov  cl, 4
.s: xor  ch, ch
    test al, 2
    jnz  .d
    or   ch, 1                           ; IN
.d: test al, 8
    jz   .im
    or   ch, 2
    movzx edx, word [rel vx_g + 16]
    jmp  gx_io
.im:push rcx
    call gx_fb
    pop  rcx
    movzx edx, al
    jmp  gx_io

; 6C 6D INS, 6E 6F OUTS: its devices move the whole string (as under VT-x)
gx_i_ios:
    mov  eax, [rel gx_op]
    mov  cl, 1
    test al, 1
    jz   .s
    mov  cl, [rel gx_osz]
    cmp  cl, 8
    jne  .s
    mov  cl, 4
.s: mov  ch, 2 | 4                       ; port in DX, string
    test al, 2
    jnz  .o
    or   ch, 1                           ; INS
.o: cmp  byte [rel gx_rep], 0
    je   .r
    or   ch, 8
.r: movzx edx, word [rel vx_g + 16]
    jmp  gx_io

; string instructions: A4 A5 MOVS, AA AB STOS, AC AD LODS, A6 A7 CMPS, AE AF SCAS
gx_i_str:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
.again:
    cmp  byte [rel gx_rep], 0
    je   .one
    call gx_rcx                          ; rep: count in (e/r)CX
    test rax, rax
    jz   gx_go
    bt   qword [rel gx_fl], 10           ; forward REP STOS / REP MOVS: a page at a time
    jc   .one
    movzx eax, byte [rel gx_op]
    and  al, 0xFE
    cmp  al, 0xAA
    je   .bulk
    cmp  al, 0xA4
    jne  .one
.bulk:
    call gx_rbulk
    test eax, eax
    jz   .one                            ; (a step the page way can't take: one by one)
    cmp  eax, 2
    je   .later                          ; the share is spent: come back to it
    jmp  gx_go
.one:
    movzx eax, byte [rel gx_op]
    and  al, 0xFE
    cmp  al, 0xA4
    je   .movs
    cmp  al, 0xAA
    je   .stos
    cmp  al, 0xAC
    je   .lods
    cmp  al, 0xA6
    je   .cmps
    jmp  .scas
.movs:
    call gx_si
    mov  cl, [rel gx_sz]
    call gx_rd
    jc   gx_mfail
    mov  rdx, rax
    call gx_di
    mov  cl, [rel gx_sz]
    call gx_wr
    jc   gx_mfail
    mov  ecx, 6
    call gx_step_idx
    mov  ecx, 7
    call gx_step_idx
    jmp  .next
.stos:
    xor  ecx, ecx
    call gx_rget
    mov  rdx, rax
    call gx_di
    mov  cl, [rel gx_sz]
    call gx_wr
    jc   gx_mfail
    mov  ecx, 7
    call gx_step_idx
    jmp  .next
.lods:
    call gx_si
    mov  cl, [rel gx_sz]
    call gx_rd
    jc   gx_mfail
    xor  ecx, ecx
    call gx_rset
    mov  ecx, 6
    call gx_step_idx
    jmp  .next
.cmps:
    call gx_si
    mov  cl, [rel gx_sz]
    call gx_rd
    jc   gx_mfail
    mov  rbx, rax
    call gx_di
    mov  cl, [rel gx_sz]
    call gx_rd
    jc   gx_mfail
    mov  rcx, rax
    mov  rdx, rbx
    mov  eax, 7
    call gx_alu
    mov  ecx, 6
    call gx_step_idx
    mov  ecx, 7
    call gx_step_idx
    jmp  .cnext
.scas:
    call gx_di
    mov  cl, [rel gx_sz]
    call gx_rd
    jc   gx_mfail
    mov  rcx, rax
    push rcx
    xor  ecx, ecx
    call gx_rget
    pop  rcx
    mov  rdx, rax
    mov  eax, 7
    call gx_alu
    mov  ecx, 7
    call gx_step_idx
.cnext:
    cmp  byte [rel gx_rep], 0
    je   gx_go
    call gx_decrcx
    test rax, rax
    jz   gx_go
    bt   qword [rel gx_fl], 6            ; REPE stops on ZF = 0, REPNE on ZF = 1
    setc al
    cmp  byte [rel gx_rep], 0xF3
    sete ah
    cmp  al, ah
    jne  gx_go
    jmp  .rq
.next:
    cmp  byte [rel gx_rep], 0
    je   gx_go
    call gx_decrcx
    test rax, rax
    jz   gx_go
.rq:dec  r15d                            ; each repeat is a step of the share
    jle  .later
    jmp  .one
.later:                                  ; the share is spent: come back to it
    mov  rax, [rel gx_ip0]
    mov  [rel gx_rip], rax
    jmp  gx_go
; gx_rbulk: REP STOS / REP MOVS, forward, a page at a time on the host.
; → eax = 1 done, 2 the share is spent, 0 take the next one by one
gx_rbulk:
    push rbx
    push rsi
    push rdi
    push r8
    push r9
    push r10
.l: call gx_rcx
    test rax, rax
    jz   .done
    mov  r8, rax                         ; n: what's left
    movzx r9d, byte [rel gx_sz]          ; size
    mov  rax, [rel vx_g + 56]            ; DI: room to its page's end and its wrap
    call .room
    cmp  r8, rax
    jbe  .d1
    mov  r8, rax
.d1:cmp  byte [rel gx_op], 0xA6
    jae  .ns
    mov  rax, [rel vx_g + 48]            ; MOVS: SI's room too
    call .rooms
    cmp  r8, rax
    jbe  .ns
    mov  r8, rax
.ns:mov  eax, r15d
    cmp  r8, rax
    jbe  .bg
    mov  r8, rax
.bg:test r8, r8
    jz   .one
    call gx_di
    mov  dl, 1
    call gx_xlat
    jc   .one
    mov  rdi, rax                        ; host destination
    cmp  byte [rel gx_op], 0xA6
    jae  .st
    call gx_si
    xor  edx, edx
    call gx_xlat
    jc   .one
    mov  rsi, rax
    mov  rcx, r8
    imul rcx, r9
    rep  movsb
    mov  ecx, 6
    call .adv
    jmp  .nx
.st:mov  rax, [rel vx_g]                 ; STOS: AL / AX / EAX / RAX
    mov  rcx, r8
    cmp  r9d, 1
    je   .sb
    cmp  r9d, 2
    je   .sw
    cmp  r9d, 4
    je   .sd
    rep  stosq
    jmp  .sa
.sb:rep  stosb
    jmp  .sa
.sw:rep  stosw
    jmp  .sa
.sd:rep  stosd
.sa:
.nx:mov  ecx, 7
    call .adv
    mov  rax, [rel vx_g + 8]             ; (e/r)CX -= n
    sub  rax, r8
    cmp  byte [rel gx_asz], 2
    jne  .c4
    mov  [rel vx_g + 8], ax
    jmp  .c9
.c4:cmp  byte [rel gx_asz], 4
    jne  .c8
    mov  eax, eax
.c8:mov  [rel vx_g + 8], rax
.c9:sub  r15d, r8d
    jg   .l
    call gx_rcx
    test rax, rax
    jz   .done
    mov  eax, 2
    jmp  .x
.done:
    mov  eax, 1
    jmp  .x
.one:
    xor  eax, eax
.x: pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rbx
    ret
.adv:                                    ; register ecx += n × size, at its width
    mov  rax, r8
    imul rax, r9
    add  rax, [rel vx_g + rcx*8]
    cmp  byte [rel gx_asz], 2
    jne  .a4
    mov  [vx_g + rcx*8], ax
    ret
.a4:cmp  byte [rel gx_asz], 4
    jne  .a8
    mov  eax, eax
.a8:mov  [vx_g + rcx*8], rax
    ret
.rooms:                                  ; SI's room, in its segment
    push rcx
    movzx ecx, byte [rel gx_seg]
    cmp  cl, 0xFF
    jne  .r0
    mov  ecx, 3
    jmp  .r0
.room:                                   ; rax = offset (DI, in ES) → elements to the
    push rcx                             ;   page's end or the offset's wrap
    xor  ecx, ecx
.r0:call gx_amask
    mov  r10, rax                        ; offset
    call gx_segadd
    and  eax, 0xFFF
    mov  rcx, 0x1000
    sub  rcx, rax                        ; bytes to the page's end
    cmp  byte [rel gx_asz], 2
    jne  .r1
    mov  eax, 0x10000
    movzx r10d, r10w
    sub  rax, r10
    cmp  rcx, rax
    jbe  .r1
    mov  rcx, rax
.r1:mov  rax, rcx
    xor  edx, edx
    div  r9                              ; (r9 is 1, 2, 4 or 8)
    pop  rcx
    ret

gx_rcx:
    mov  rax, [rel vx_g + 8]
    cmp  byte [rel gx_asz], 2
    jne  .a
    movzx eax, ax
.a: cmp  byte [rel gx_asz], 4
    jne  .x
    mov  eax, eax
.x: ret
gx_decrcx:
    mov  rax, [rel vx_g + 8]
    dec  rax
    cmp  byte [rel gx_asz], 2
    jne  .a
    mov  [rel vx_g + 8], ax
    movzx eax, ax
    ret
.a: cmp  byte [rel gx_asz], 4
    jne  .q
    mov  eax, eax
.q: mov  [rel vx_g + 8], rax
    ret
gx_si:                                   ; rax = linear of [seg:(e/r)SI]
    mov  rax, [rel vx_g + 48]
    call gx_amask
    movzx ecx, byte [rel gx_seg]
    cmp  cl, 0xFF
    jne  .s
    mov  ecx, 3
.s: jmp  gx_segadd
gx_di:                                   ; rax = linear of [ES:(e/r)DI]
    mov  rax, [rel vx_g + 56]
    call gx_amask
    xor  ecx, ecx
    jmp  gx_segadd
gx_amask:
    cmp  byte [rel gx_asz], 2
    jne  .a
    movzx eax, ax
.a: cmp  byte [rel gx_asz], 4
    jne  .x
    mov  eax, eax
.x: ret
gx_step_idx:                             ; ecx = 6 (SI) or 7 (DI): ± size
    movzx eax, byte [rel gx_sz]
    bt   qword [rel gx_fl], 10
    jnc  .u
    neg  rax
.u: add  rax, [vx_g + rcx*8]
    cmp  byte [rel gx_asz], 2
    jne  .a
    mov  [vx_g + rcx*8], ax
    ret
.a: cmp  byte [rel gx_asz], 4
    jne  .q
    mov  eax, eax
.q: mov  [vx_g + rcx*8], rax
    ret

; 69 IMUL r, r/m, imm; 6B IMUL r, r/m, imm8; 0F AF IMUL r, r/m
gx_i_imul3:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    mov  bl, [rel gx_sz]
    cmp  byte [rel gx_op], 0x6B
    jne  .w
    mov  byte [rel gx_sz], 1
    jmp  .i
.w: cmp  bl, 8
    jne  .i
    mov  byte [rel gx_sz], 4
.i: call gx_fimm
    mov  [rel gx_sz], bl
    mov  rcx, rax
    jmp  gx_imul2
gx_i_imul2:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    call gx_regget
    mov  rcx, rax
gx_imul2:                                ; reg = r/m × rcx
    call gx_rmget
    jc   gx_mfail
    cmp  byte [rel gx_sz], 2
    je   .w
    cmp  byte [rel gx_sz], 4
    je   .d
    imul rax, rcx
    jmp  .f
.w: imul ax, cx
    jmp  .f
.d: imul eax, ecx
.f: pushfq
    pop  rdx
    and  edx, 0x801
    and  qword [rel gx_fl], ~0x801
    or   [rel gx_fl], rdx
    call gx_regset
    jmp  gx_go

; ── two-byte opcodes ────────────────────────────────────────────────────────
gx_i_0f:
    call gx_fb
    movzx eax, al
    mov  [rel gx_op2], eax
    lea  rcx, [rel gx_t2]
    movsxd rdx, dword [rcx + rax*4]
    add  rdx, rcx
    jmp  rdx

; 0F 01: LGDT LIDT SGDT SIDT, INVLPG, SMSW, LMSW
gx_i_0f01:
    call gx_modrm
    movzx eax, byte [rel gx_reg]
    and  eax, 7
    cmp  byte [rel gx_mod], 3
    je   gx_0f01r
    cmp  eax, 7                          ; INVLPG
    je   gx_flgo
    cmp  eax, 4
    je   .smsw
    cmp  eax, 6
    je   .lmsw
    mov  ebx, eax
    call gx_ea
    mov  rsi, rax
    cmp  ebx, 2
    jae  .ld
    ; SGDT SIDT
    lea  rdi, [rel gx_gdtb]
    lea  rdx, [rel gx_gdtl]
    test ebx, 1
    jz   .s1
    lea  rdi, [rel gx_idtb]
    lea  rdx, [rel gx_idtl]
.s1:mov  rdx, [rdx]
    mov  rax, rsi
    mov  cl, 2
    call gx_wr
    jc   gx_mfail
    mov  rdx, [rdi]
    lea  rax, [rsi + 2]
    mov  cl, 4
    cmp  byte [rel gx_m64], 0
    je   .s2
    mov  cl, 8
.s2:call gx_wr
    jc   gx_mfail
    jmp  gx_go
.ld:mov  rax, rsi                        ; LGDT LIDT
    mov  cl, 2
    call gx_rd
    jc   gx_mfail
    movzx ebx, ax
    lea  rax, [rsi + 2]
    mov  cl, 4
    cmp  byte [rel gx_m64], 0
    je   .l2
    mov  cl, 8
.l2:call gx_rd
    jc   gx_mfail
    cmp  byte [rel gx_osz], 2
    jne  .l3
    and  eax, 0xFFFFFF
.l3:movzx ecx, byte [rel gx_reg]
    and  ecx, 7
    cmp  ecx, 3
    je   .li
    mov  [rel gx_gdtb], rax
    mov  [rel gx_gdtl], rbx
    jmp  gx_go
.li:mov  [rel gx_idtb], rax
    mov  [rel gx_idtl], rbx
    jmp  gx_go
.smsw:
    mov  byte [rel gx_sz], 2
    mov  rax, [rel gx_cr0]
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.lmsw:
    mov  byte [rel gx_sz], 2
    call gx_rmget
    jc   gx_mfail
    and  eax, 0xF
    mov  rcx, [rel gx_cr0]
    and  rcx, ~0xE
    or   rcx, rax
    mov  [rel gx_cr0], rcx
    jmp  gx_flgo

; 0F 01 register forms: SWAPGS RDTSCP XGETBV MONITOR MWAIT
gx_0f01r:
    movzx eax, byte [rel gx_mrb]
    cmp  al, 0xF8
    je   .swapgs
    cmp  al, 0xF9
    je   .rdtscp
    cmp  al, 0xD0
    je   .xgetbv
    cmp  al, 0xC8
    je   gx_go
    cmp  al, 0xC9
    je   gx_go
    jmp  gx_ud
.swapgs:                                 ; GS base ↔ its kernel GS base (MSR C0000102)
    mov  ecx, 0xC0000102
    call tf_msr_slot
    test rsi, rsi
    jz   gx_ud
    mov  rax, [rsi + 8]
    mov  rdx, [rel gx_base + 40]
    mov  [rsi + 8], rdx
    mov  [rel gx_base + 40], rax
    jmp  gx_go
.rdtscp:
    call hw_rdtsc
    mov  eax, eax
    mov  edx, edx
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    mov  qword [rel vx_g + 8], 0
    jmp  gx_go
.xgetbv:                                 ; x87 and SSE state
    mov  qword [rel vx_g], 3
    mov  qword [rel vx_g + 16], 0
    jmp  gx_go

; 0F 00: SLDT STR LLDT LTR VERR VERW
gx_i_0f00:
    call gx_modrm
    movzx ebx, byte [rel gx_reg]
    and  ebx, 7
    mov  byte [rel gx_sz], 2
    cmp  ebx, 1
    ja   .ld
    mov  rax, [rel gx_ldtr]
    test ebx, ebx
    jz   .st
    mov  rax, [rel gx_trsel]
.st:cmp  byte [rel gx_mod], 3
    jne  .sm
    mov  cl, [rel gx_osz]
    mov  [rel gx_sz], cl
.sm:call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.ld:cmp  ebx, 3
    ja   .ver
    call gx_rmget
    jc   gx_mfail
    movzx eax, ax
    cmp  ebx, 2
    jne  .tr
    mov  [rel gx_ldtr], rax
    jmp  gx_go
.tr:mov  [rel gx_trsel], rax
    jmp  gx_go
.ver:
    cmp  ebx, 5
    ja   gx_ud
    or   qword [rel gx_fl], 0x40         ; readable / writable
    jmp  gx_go

; 0F 20 MOV r, CRn; 0F 22 MOV CRn, r
; 0F 21 / 0F 23 MOV from / to DR0-DR7: the face's own debug registers, kept
; and read back (none of them stops it: nothing here breaks on an address)
gx_i_movdr:
    call gx_modrm
    movzx ecx, byte [rel gx_reg]
    and  ecx, 7
    movzx ebx, byte [rel gx_rm]
    mov  byte [rel gx_sz], 8
    cmp  byte [rel gx_m64], 0
    jne  .w
    mov  byte [rel gx_sz], 4
.w: lea  rdx, [rel gx_dr]
    cmp  byte [rel gx_op2], 0x23
    je   .to
    mov  rax, [rdx + rcx*8]
    cmp  ecx, 6
    jne  .r7
    or   rax, 0xFFFF0FF0                 ; DR6's bits that always read 1
.r7:cmp  ecx, 7
    jne  .rd
    or   rax, 0x400                      ; DR7's
.rd:mov  ecx, ebx
    call gx_rset
    jmp  gx_go
.to:mov  rax, [vx_g + rbx*8]
    cmp  byte [rel gx_sz], 4
    jne  .s
    mov  eax, eax
.s: mov  [rdx + rcx*8], rax
    jmp  gx_go
gx_i_movcr:
    call gx_modrm
    movzx ecx, byte [rel gx_reg]
    movzx ebx, byte [rel gx_rm]
    mov  byte [rel gx_sz], 8
    cmp  byte [rel gx_m64], 0
    jne  .w
    mov  byte [rel gx_sz], 4
.w: cmp  byte [rel gx_op2], 0x22
    je   .to
    lea  rax, [rel gx_cr0]
    cmp  ecx, 0
    je   .rd
    lea  rax, [rel gx_cr2]
    cmp  ecx, 2
    je   .rd
    lea  rax, [rel gx_cr3]
    cmp  ecx, 3
    je   .rd
    lea  rax, [rel gx_cr4]
    cmp  ecx, 4
    je   .rd
    lea  rax, [rel gx_cr8]
    cmp  ecx, 8
    jne  gx_ud
.rd:mov  rax, [rax]
    mov  ecx, ebx
    call gx_rset
    jmp  gx_go
.to:mov  rax, [vx_g + rbx*8]
    cmp  byte [rel gx_sz], 4
    jne  .t1
    mov  eax, eax
.t1:cmp  ecx, 0
    je   .c0
    cmp  ecx, 2
    je   .c2
    cmp  ecx, 3
    je   .c3
    cmp  ecx, 4
    je   .c4
    cmp  ecx, 8
    je   .c8
    jmp  gx_ud
.c0:call gx_tflush
    or   eax, 0x10                       ; ET stays
    mov  [rel gx_cr0], rax
    bt   eax, 31                         ; paging with LME: long mode is active
    jnc  .l0
    bt   qword [rel gx_efer], 8
    jnc  gx_go
    bts  qword [rel gx_efer], 10
    jmp  gx_go
.l0:btr  qword [rel gx_efer], 10
    jmp  gx_go
.c2:mov  [rel gx_cr2], rax
    jmp  gx_go
.c3:mov  [rel gx_cr3], rax
    jmp  gx_flgo
.c4:mov  [rel gx_cr4], rax
    jmp  gx_flgo
.c8:mov  [rel gx_cr8], rax
    jmp  gx_go

; 0F 30 WRMSR, 0F 32 RDMSR, 0F A2 CPUID: the face's devices answer
gx_i_wrmsr:
    call gx_tflush
    call gx_len
    mov  eax, 32
    jmp  gx_exit
gx_i_rdmsr:
    call gx_len
    mov  eax, 31
    jmp  gx_exit
gx_i_cpuid:
    call gx_len
    mov  eax, 10
    jmp  gx_exit
; SSE and MMX (0F 10-17 28-2F 50-7F C2-C6 D0-FF, with 66 F2 F3 and REX): the
; same instruction runs on this CPU's unit with the face's own registers in it
; (gx_fpin: its XMM, MMX, MXCSR; its general registers but RSP), its memory
; operand a copy addressed RIP-relative, of just the bytes the instruction
; names (gx_sxwid): one more could lie past the end of its memory; what it changed
; there goes back to the face's memory. Flags from COMIS/UCOMIS go to its own.
gx_i_sse:
    call gx_modrm
    mov  rax, [rel gx_rip]               ; its bytes so far, from the start
    mov  [rel gx_tmp3], rax
    mov  rax, [rel gx_ip0]
    mov  [rel gx_rip], rax
    xor  ebx, ebx
.rb:call gx_fb
    mov  [gx_sxr + rbx], al
    inc  ebx
    mov  rax, [rel gx_rip]
    cmp  rax, [rel gx_tmp3]
    jb   .rb
    mov  ecx, [rel gx_op2]               ; an imm8 after it
    cmp  cl, 0x70
    jb   .ni
    cmp  cl, 0x73
    jbe  .im
    cmp  cl, 0xC2
    je   .im
    cmp  cl, 0xC4
    jb   .ni
    cmp  cl, 0xC6
    ja   .ni
.im:call gx_fb
    mov  [rel gx_sxi], al
    mov  byte [rel gx_sxh], 1
    jmp  .pt
.ni:mov  byte [rel gx_sxh], 0
.pt:lea  rdi, [rel gx_ssep]              ; the copy that runs: prefixes (not
    xor  esi, esi                        ;   segment, not 67), 0F, the opcode
.cp:movzx eax, byte [gx_sxr + rsi]
    inc  esi
    cmp  al, 0x0F
    je   .op
    cmp  al, 0x26
    je   .cp
    cmp  al, 0x2E
    je   .cp
    cmp  al, 0x36
    je   .cp
    cmp  al, 0x3E
    je   .cp
    cmp  al, 0x64
    je   .cp
    cmp  al, 0x65
    je   .cp
    cmp  al, 0x67
    je   .cp
    stosb
    jmp  .cp
.op:stosb
    mov  al, [rel gx_op2]
    stosb
    movzx eax, byte [rel gx_mrb]
    cmp  byte [rel gx_mod], 3
    je   .rg
    and  al, 0x38                        ; [rip + disp32] → gx_sxm
    or   al, 5
    stosb
    lea  rdx, [rdi + 4]
    movzx ecx, byte [rel gx_sxh]
    add  rdx, rcx
    mov  eax, gx_sxm
    sub  rax, rdx
    stosd
    jmp  .i2
.rg:stosb
.i2:cmp  byte [rel gx_sxh], 0
    je   .pd
    mov  al, [rel gx_sxi]
    stosb
.pd:lea  rcx, [rel gx_ssep + 24]         ; the rest: NOPs
.pn:cmp  rdi, rcx
    jae  .mm
    mov  byte [rdi], 0x90
    inc  rdi
    jmp  .pn
.mm:cmp  byte [rel gx_mod], 3            ; the memory operand
    je   .run
    call gx_sxwid
    mov  [rel gx_sxw], al
    call gx_ea
    mov  [rel gx_tmp], rax
    mov  cl, [rel gx_sxw]
    cmp  cl, 16
    jne  .m1
    mov  cl, 8
.m1:call gx_rd
    jc   gx_mfail
    mov  [gx_sxm], rax
    mov  [gx_sxm0], rax
    xor  eax, eax
    cmp  byte [rel gx_sxw], 16
    jne  .m2
    mov  rax, [rel gx_tmp]
    add  rax, 8
    mov  cl, 8
    call gx_rd
    jc   gx_mfail
.m2:mov  [gx_sxm + 8], rax
    mov  [gx_sxm0 + 8], rax
.run:
    call gx_sxrun
    cmp  byte [rel gx_mod], 3
    je   .fl
    mov  rdx, [gx_sxm]                   ; what it changed goes back
    cmp  rdx, [gx_sxm0]
    je   .w2
    mov  rax, [rel gx_tmp]
    mov  cl, [rel gx_sxw]
    cmp  cl, 16
    jne  .w1
    mov  cl, 8
.w1:call gx_wr
    jc   gx_mfail
.w2:cmp  byte [rel gx_sxw], 16
    jne  .fl
    mov  rdx, [gx_sxm + 8]
    cmp  rdx, [gx_sxm0 + 8]
    je   .fl
    mov  rax, [rel gx_tmp]
    add  rax, 8
    mov  cl, 8
    call gx_wr
    jc   gx_mfail
.fl:mov  eax, [rel gx_op2]
    cmp  al, 0x2E
    je   .ff
    cmp  al, 0x2F
    jne  gx_go
.ff:mov  rdx, [rel gx_sxfl]
    call gx_mrg
    jmp  gx_go

; gx_sxwid: → al = how many bytes of memory this instruction names, by its
; opcode (gx_op2), its prefixes and REX.W (gx_sxr)
gx_sxwid:
    push rsi
    xor  ecx, ecx                        ; cl: 0 none, 1 66, 2 F3, 3 F2
    xor  edx, edx                        ; dl: REX.W
    lea  rsi, [rel gx_sxr]
.p: mov  al, [rsi]
    inc  rsi
    cmp  al, 0x0F
    je   .o
    cmp  al, 0xF2
    jne  .p1
    mov  cl, 3
    jmp  .p
.p1:cmp  al, 0xF3
    jne  .p2
    mov  cl, 2
    jmp  .p
.p2:cmp  al, 0x66
    jne  .p3
    test cl, cl
    jnz  .p
    mov  cl, 1
    jmp  .p
.p3:mov  ah, al
    and  ah, 0xF8
    cmp  ah, 0x48
    jne  .p
    mov  dl, 1
    jmp  .p
.o: pop  rsi
    movzx eax, byte [rel gx_op2]
    cmp  al, 0x12
    jb   .sc                             ; 10 11 MOVUPS MOVSS MOVUPD MOVSD
    cmp  al, 0x14
    jb   .lo                             ; 12 13
    cmp  al, 0x16
    jb   .w16                            ; 14 15 UNPCK
    cmp  al, 0x18
    jb   .lo                             ; 16 17
    cmp  al, 0x2A
    jb   .w16                            ; 28 29 MOVAPS
    je   .ci
    cmp  al, 0x2C
    jb   .w16                            ; 2B MOVNTPS
    cmp  al, 0x2E
    jb   .cf                             ; 2C 2D
    cmp  al, 0x30
    jb   .co                             ; 2E 2F COMIS
    cmp  al, 0x5A
    je   .cf
    cmp  al, 0x5B
    je   .w16
    cmp  al, 0x60
    jb   .sc                             ; 51-5F
    cmp  al, 0x6E
    je   .gp
    cmp  al, 0x7E
    je   .q7e
    cmp  al, 0xC2
    je   .sc
    cmp  al, 0xC3
    je   .gp                             ; MOVNTI
    cmp  al, 0xC4
    je   .w2                             ; PINSRW
    cmp  al, 0xC6
    je   .w16
    cmp  al, 0xD6
    je   .w8
    cmp  al, 0xE6
    je   .e6
    test cl, cl                          ; the rest: 8 on MMX, 16 on XMM
    jnz  .w16
    cmp  al, 0x63
    jae  .w8
    jmp  .w4                             ; 60-62 PUNPCKL on MMX
.sc:cmp  cl, 2                           ; packed 16, single 4, double 8
    jb   .w16
    je   .w4
    jmp  .w8
.lo:cmp  cl, 2                           ; half a register; MOVSLDUP/MOVSHDUP all
    je   .w16
    jmp  .w8
.ci:cmp  cl, 2                           ; from integers: a pair, or one
    jb   .w8
.gp:test dl, dl
    jnz  .w8
    jmp  .w4
.cf:cmp  cl, 1
    jb   .w8
    je   .w16
    cmp  cl, 2
    je   .w4
    jmp  .w8
.co:test cl, cl
    jz   .w4
    jmp  .w8
.q7e:cmp cl, 2
    je   .w8
    jmp  .gp
.e6:cmp  cl, 2
    je   .w8
.w16:mov al, 16
    ret
.w8:mov  al, 8
    ret
.w4:mov  al, 4
    ret
.w2:mov  al, 2
    ret

; 0F 77 EMMS: no ModRM, no operand: its x87 registers all marked empty
gx_i_emms:
    mov  byte [rel gx_fpu + 4], 0
    and  byte [rel gx_fpu + 3], 0xC7     ; (its top back at 0)
    jmp  gx_go

gx_sxrun:                                ; the copy, with the face's registers in
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    call gx_fpin
    mov  rax, [rel vx_g]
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
    jmp  gx_ssep
gx_ssep:
    times 24 db 0x90
    pushfq
    pop  qword [rel gx_sxfl]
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
    call gx_fpout
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; 0F 05 SYSCALL, 0F 07 SYSRET (long mode): STAR's selectors, LSTAR's entry,
; FMASK's flags; RCX and R11 carry RIP and RFLAGS across
gx_i_sysc:
    cmp  byte [rel gx_op2], 0x07
    je   .ret
    mov  dword [rel gx_nfault], 0        ; a program that calls its kernel moved on:
                                         ;   the same fault after it (PBS's malloc:
                                         ;   mmap, touch, munmap, again) is no loop
    mov  ecx, 0xC0000081                 ; STAR
    call tf_msr_slot
    test rsi, rsi
    jz   gx_ud
    mov  rbx, [rsi + 8]
    mov  ecx, 0xC0000082                 ; LSTAR
    call tf_msr_slot
    test rsi, rsi
    jz   gx_ud
    mov  rdi, [rsi + 8]
    mov  ecx, 0xC0000084                 ; FMASK
    call tf_msr_slot
    test rsi, rsi
    jz   gx_ud
    mov  rdx, [rsi + 8]
    mov  rax, [rel gx_rip]
    mov  [rel vx_g + 8], rax             ; RCX = where it goes on
    mov  rax, [rel gx_fl]
    and  rax, ~0x10000
    mov  [rel vx_g + 88], rax            ; R11 = its flags
    not  rdx
    and  rax, rdx
    or   rax, 2
    mov  [rel gx_fl], rax
    mov  [rel gx_rip], rdi
    mov  rax, rbx
    shr  rax, 32
    and  eax, 0xFFFC
    push rax
    mov  ecx, 1
    call gx_ldseg                        ; CS: kernel, 64-bit
    pop  rax
    add  eax, 8
    mov  [rel gx_sel + 16], rax          ; SS
    jmp  gx_go
.ret:
    mov  ecx, 0xC0000081
    call tf_msr_slot
    test rsi, rsi
    jz   gx_ud
    mov  rbx, [rsi + 8]
    shr  rbx, 48                         ; STAR 63..48
    mov  rax, [rel vx_g + 88]            ; R11 → RFLAGS
    and  eax, 0x3C7FD7
    or   eax, 2
    mov  [rel gx_fl], rax
    mov  rax, [rel vx_g + 8]             ; RCX → RIP
    lea  edx, [rbx + 16]                 ; 64-bit: CS = STAR + 16
    cmp  byte [rel gx_osz], 8
    je   .r64
    mov  eax, eax
    mov  edx, ebx                        ; 32-bit: CS = STAR
.r64:mov [rel gx_rip], rax
    lea  eax, [rbx + 8]
    or   eax, 3
    mov  [rel gx_sel + 16], rax          ; SS = STAR + 8, RPL 3
    mov  eax, edx
    or   eax, 3
    mov  ecx, 1
    call gx_ldseg
    jmp  gx_go
; 0F 31 RDTSC: the machine's time, a touch on Ω
gx_i_rdtsc:
    call hw_rdtsc
    mov  eax, eax
    mov  edx, edx
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    jmp  gx_go
; 0F 06 CLTS, 0F 08 INVD, 0F 09 WBINVD, 0F 0D/18-1F hints and NOPs
gx_i_clts:
    and  qword [rel gx_cr0], ~8
    jmp  gx_go
gx_i_nopm:
    call gx_modrm
    jmp  gx_go
; 0F 90-9F SETcc
gx_i_setcc:
    call gx_modrm
    mov  eax, [rel gx_op2]
    and  eax, 15
    mov  [rel gx_ccn], al
    call gx_cc
    setc al
    movzx eax, al
    mov  byte [rel gx_sz], 1
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
; 0F 40-4F CMOVcc
gx_i_cmov:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    mov  rbx, rax
    mov  eax, [rel gx_op2]
    and  eax, 15
    mov  [rel gx_ccn], al
    call gx_cc
    jnc  .n
    mov  rax, rbx
    call gx_regset
    jmp  gx_go
.n: cmp  byte [rel gx_sz], 4             ; a 32-bit CMOV clears the top even when false
    jne  gx_go
    call gx_regget
    call gx_regset
    jmp  gx_go
; 0F B6 B7 MOVZX, 0F BE BF MOVSX, 63 MOVSXD
gx_i_movx:
    call gx_modrm
    mov  bl, [rel gx_osz]
    mov  al, 1
    test byte [rel gx_op2], 1
    jz   .s
    mov  al, 2
.s: mov  [rel gx_sz], al
    call gx_rmget
    jc   gx_mfail
    cmp  byte [rel gx_op2], 0xBE
    jb   .z
    cmp  byte [rel gx_sz], 1
    jne  .sw
    movsx rax, al
    jmp  .z
.sw:movsx rax, ax
.z: mov  [rel gx_sz], bl
    call gx_regset
    jmp  gx_go
; C4 LES, C5 LDS (outside 64-bit mode), 0F B2 LSS, B4 LFS, B5 LGS:
; a far pointer from memory, its offset into the register, its selector
; into the segment register
gx_i_lxs:
    mov  ecx, 3                          ; the segment it loads
    cmp  byte [rel gx_op], 0x0F
    je   .t
    cmp  byte [rel gx_m64], 0
    jne  gx_ud                           ; (C4 C5 are VEX in 64-bit mode)
    xor  ecx, ecx
    cmp  byte [rel gx_op], 0xC4
    je   .g
    mov  ecx, 3
    jmp  .g
.t: movzx ecx, byte [rel gx_op2]
    sub  ecx, 0xB0                       ; B2:2 SS, B4:4 FS, B5:5 GS
.g: push rcx
    call gx_modrm
    cmp  byte [rel gx_mod], 3
    je   .ud
    call gx_ea
    mov  [rel gx_tmp], rax
    mov  cl, [rel gx_osz]
    call gx_rd                           ; the offset
    jc   .mf
    push rax
    mov  rax, [rel gx_tmp]
    movzx edx, byte [rel gx_osz]
    add  rax, rdx
    mov  cl, 2
    call gx_rd                           ; the selector after it
    jc   .mf2
    mov  rdx, rax
    pop  rbx                             ; the offset
    pop  rcx                             ; the segment
    push rbx
    mov  eax, edx
    call gx_ldseg
    pop  rax
    jc   .gp
    mov  bl, [rel gx_osz]
    mov  [rel gx_sz], bl
    call gx_regset
    jmp  gx_go
.gp:mov  eax, 13
    xor  r9d, r9d
    jmp  gx_fault
.mf2:pop rax
.mf:pop  rcx
    jmp  gx_mfail
.ud:pop  rcx
    jmp  gx_ud
gx_i_movsxd:
    cmp  byte [rel gx_m64], 0
    je   gx_ud
    call gx_modrm
    mov  byte [rel gx_sz], 4
    call gx_rmget
    jc   gx_mfail
    movsxd rax, eax
    mov  bl, [rel gx_osz]
    mov  [rel gx_sz], bl
    call gx_regset
    jmp  gx_go
; 0F A3 BT, AB BTS, B3 BTR, BB BTC (r/m, reg); 0F BA group (imm8)
gx_i_bt:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    call gx_regget
    mov  rbx, rax                        ; bit offset
    mov  eax, [rel gx_op2]
    shr  eax, 3
    and  eax, 3                          ; A3:0 AB:1 B3:2 BB:3
    mov  [rel gx_btop], al
    cmp  byte [rel gx_mod], 3
    je   gx_btdo
    ; memory: the offset may reach past the operand
    movzx ecx, byte [rel gx_sz]
    shl  ecx, 3
    mov  rax, rbx
    cqo
    idiv rcx                             ; (rcx > 0)
    test rdx, rdx
    jns  .p
    add  rdx, rcx
    dec  rax
.p: mov  rbx, rdx
    movzx ecx, byte [rel gx_sz]
    imul rax, rcx
    add  [rel gx_eoff], rax
    jmp  gx_btdo
gx_i_btgrp:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    call gx_fb
    movzx ebx, al
    movzx eax, byte [rel gx_reg]
    and  eax, 7
    sub  eax, 4
    js   gx_ud
    mov  [rel gx_btop], al
gx_btdo:
    movzx ecx, byte [rel gx_sz]
    shl  ecx, 3
    dec  ecx
    and  ebx, ecx
    call gx_rmget
    jc   gx_mfail
    bt   rax, rbx
    setc cl
    and  qword [rel gx_fl], ~1
    movzx edx, cl
    or   [rel gx_fl], rdx
    movzx edx, byte [rel gx_btop]
    test edx, edx
    jz   gx_go
    cmp  edx, 1
    jne  .r
    bts  rax, rbx
    jmp  .w
.r: cmp  edx, 2
    jne  .c
    btr  rax, rbx
    jmp  .w
.c: btc  rax, rbx
.w: call gx_rmset
    jc   gx_mfail
    jmp  gx_go
; 0F BC BSF, 0F BD BSR
gx_i_bsf:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    test rax, rax
    jnz  .nz
    or   qword [rel gx_fl], 0x40
    jmp  gx_go
.nz:and  qword [rel gx_fl], ~0x40
    cmp  byte [rel gx_op2], 0xBC
    jne  .r
    bsf  rax, rax
    jmp  .w
.r: bsr  rax, rax
.w: call gx_regset
    jmp  gx_go
; 0F C8-CF BSWAP
gx_i_bswap:
    mov  ecx, [rel gx_op2]
    and  ecx, 7
    test byte [rel gx_rex], 1
    jz   .r
    or   ecx, 8
.r: mov  rax, [vx_g + rcx*8]
    cmp  byte [rel gx_osz], 8
    je   .q
    bswap eax
    mov  eax, eax
    jmp  .w
.q: bswap rax
.w: mov  [vx_g + rcx*8], rax
    jmp  gx_go
; 0F A4 A5 SHLD, AC AD SHRD
gx_i_shd:
    mov  al, [rel gx_osz]
    mov  [rel gx_sz], al
    call gx_modrm
    mov  bl, [rel vx_g + 8]
    test byte [rel gx_op2], 1
    jnz  .c
    call gx_fb
    mov  bl, al
.c: call gx_regget
    mov  rsi, rax
    call gx_rmget
    jc   gx_mfail
    mov  cl, bl
    and  cl, 0x3F
    cmp  byte [rel gx_sz], 8
    je   .z
    and  cl, 0x1F
.z: test cl, cl
    jz   gx_go
    cmp  byte [rel gx_op2], 0xAC
    jae  .r
    cmp  byte [rel gx_sz], 2
    je   .lw
    cmp  byte [rel gx_sz], 4
    je   .ld
    shld rax, rsi, cl
    jmp  .f
.lw:shld ax, si, cl
    jmp  .f
.ld:shld eax, esi, cl
    jmp  .f
.r: cmp  byte [rel gx_sz], 2
    je   .rw
    cmp  byte [rel gx_sz], 4
    je   .rd
    shrd rax, rsi, cl
    jmp  .f
.rw:shrd ax, si, cl
    jmp  .f
.rd:shrd eax, esi, cl
.f: pushfq
    pop  rdx
    call gx_mrg
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
; 0F B0 B1 CMPXCHG
gx_i_cmpxchg:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op2], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    mov  rbx, rax                        ; dest
    xor  ecx, ecx
    call gx_rget                         ; acc
    mov  rdx, rax
    mov  rcx, rbx
    mov  eax, 7
    call gx_alu
    bt   qword [rel gx_fl], 6
    jnc  .ne
    call gx_regget
    call gx_rmset
    jc   gx_mfail
    jmp  gx_go
.ne:mov  rax, rbx
    xor  ecx, ecx
    call gx_rset
    jmp  gx_go
; 0F C7 /1 CMPXCHG8B m64, with REX.W CMPXCHG16B m128: EDX:EAX (RDX:RAX)
; against memory; equal → ECX:EBX (RCX:RBX) written there, ZF 1; else memory
; → EDX:EAX (RDX:RAX), ZF 0. One guest, one step: nothing else runs between.
gx_i_cx8:
    call gx_modrm
    cmp  byte [rel gx_reg], 1
    jne  gx_ud
    cmp  byte [rel gx_mod], 3
    je   gx_ud
    call gx_ea
    push r12
    push r13
    push r14
    mov  r12, rax                        ; its address
    mov  cl, 8
    call gx_rd
    jc   .f
    mov  r13, rax                        ; low half
    cmp  byte [rel gx_osz], 8
    jne  .b8
    lea  rax, [r12 + 8]
    mov  cl, 8
    call gx_rd
    jc   .f
    mov  r14, rax                        ; high half
    cmp  r13, [rel vx_g]
    jne  .n16
    cmp  r14, [rel vx_g + 16]
    jne  .n16
    mov  rax, r12
    mov  rdx, [rel vx_g + 24]            ; RBX
    mov  cl, 8
    call gx_wr
    jc   .f
    lea  rax, [r12 + 8]
    mov  rdx, [rel vx_g + 8]             ; RCX
    mov  cl, 8
    call gx_wr
    jc   .f
    jmp  .eq
.n16:mov [rel vx_g], r13
    mov  [rel vx_g + 16], r14
    jmp  .ne
.b8:mov  eax, [rel vx_g]                 ; EDX:EAX
    mov  edx, [rel vx_g + 16]
    shl  rdx, 32
    or   rax, rdx
    cmp  r13, rax
    jne  .n8
    mov  edx, [rel vx_g + 8]             ; ECX:EBX
    shl  rdx, 32
    mov  eax, [rel vx_g + 24]
    or   rdx, rax
    mov  rax, r12
    mov  cl, 8
    call gx_wr
    jc   .f
    jmp  .eq
.n8:mov  eax, r13d
    mov  [rel vx_g], rax
    mov  rax, r13
    shr  rax, 32
    mov  [rel vx_g + 16], rax
.ne:and  qword [rel gx_fl], ~0x40
    jmp  .x
.eq:or   qword [rel gx_fl], 0x40
.x: pop  r14
    pop  r13
    pop  r12
    jmp  gx_go
.f: pop  r14
    pop  r13
    pop  r12
    jmp  gx_mfail
; 0F C0 C1 XADD
gx_i_xadd:
    mov  dl, [rel gx_osz]
    test byte [rel gx_op2], 1
    jnz  .s
    mov  dl, 1
.s: mov  [rel gx_sz], dl
    call gx_modrm
    call gx_rmget
    jc   gx_mfail
    mov  rbx, rax
    call gx_regget
    mov  rcx, rax
    mov  rdx, rbx
    xor  eax, eax
    call gx_alu
    call gx_rmset
    jc   gx_mfail
    mov  rax, rbx
    call gx_regset
    jmp  gx_go
; 0F A0 A8 PUSH FS/GS, 0F A1 A9 POP FS/GS
gx_i_pushfg:
    call gx_psz
    mov  edx, 4
    cmp  byte [rel gx_op2], 0xA8
    jne  .p
    mov  edx, 5
.p: mov  rax, [gx_sel + rdx*8]
    call gx_push
    jc   gx_mfail
    jmp  gx_go
gx_i_popfg:
    call gx_psz
    call gx_pop
    jc   gx_mfail
    mov  ecx, 4
    cmp  byte [rel gx_op2], 0xA9
    jne  .p
    mov  ecx, 5
.p: call gx_ldseg
    jmp  gx_go
; 0F 0B UD2: the face's own #UD
gx_i_ud2:
    mov  eax, 6
    xor  r9d, r9d
    jmp  gx_fault


; ── the x87 and SSE state: the face's own, carried on this CPU's unit ───────
; Its registers live in gx_fpu (the FXSAVE layout). Each x87 instruction loads
; them into the CPU, the same instruction runs here on its operand (a copy of
; its memory), and they go back. rfOS's own use of the unit is untouched.
gx_fpinit:
    mov  rax, cr0                        ; the unit on: no emulation, no task switch
    and  rax, ~0xC                       ;   trap, errors reported in place
    or   rax, 0x22
    mov  cr0, rax
    mov  rax, cr4
    or   rax, 0x600                      ; FXSAVE and SSE exceptions
    mov  cr4, rax
    lea  rdi, [rel gx_fpu]
    xor  eax, eax
    mov  ecx, 64
    rep  stosq
    mov  word [rel gx_fpu], 0x037F       ; as FNINIT leaves it
    mov  dword [rel gx_fpu + 24], 0x1F80 ; MXCSR
    mov  dword [rel gx_fpu + 28], 0xFFFF ; (the mask FXRSTOR keeps)
    ret

gx_fpin:                                 ; the face's state into the unit
    or   word [rel gx_fpu], 0x3F         ; its exceptions answered by the unit
    and  dword [rel gx_fpu + 24], 0xFFFF ;   itself, never by a fault here
    or   dword [rel gx_fpu + 24], 0x1F80
    fxrstor64 [rel gx_fpu]
    ret
gx_fpout:
    fxsave64 [rel gx_fpu]
    fninit
    ret

; 9B FWAIT: nothing waits here
; D8-DF: x87
gx_i_x87:
    call gx_modrm
    movzx ebx, byte [rel gx_op]
    sub  ebx, 0xD8                       ; 0..7
    cmp  byte [rel gx_mod], 3
    jne  .mem
    movzx eax, byte [rel gx_mrb]
    cmp  ebx, 7                          ; DF E0: FNSTSW AX
    jne  .r
    cmp  al, 0xE0
    jne  .r
    call gx_fpin
    fnstsw ax
    mov  [rel vx_g], ax
    call gx_fpout
    jmp  gx_go
.r: and  eax, 0x3F
    shl  ebx, 6
    add  ebx, eax
    lea  rdx, [rel gx_x87r]
    movsxd rax, dword [rdx + rbx*4]
    test rax, rax
    jz   gx_ud                           ; (an encoding not given)
    add  rax, rdx
    mov  [rel gx_cctgt], rax
    call gx_fpin
    call [rel gx_cctgt]
    pushfq                               ; (FCOMI and FUCOMI answer in flags)
    call gx_fpout
    pop  rdx
    cmp  byte [rel gx_op], 0xDB          ; DB/DF E8-F7: FUCOMI(P), FCOMI(P):
    je   .ci                             ;   ZF PF CF are its own, OF SF AF 0
    cmp  byte [rel gx_op], 0xDF
    jne  gx_go
.ci:movzx eax, byte [rel gx_mrb]
    sub  eax, 0xE8
    cmp  eax, 0x0F
    ja   gx_go
    and  edx, 0x45
    and  qword [rel gx_fl], ~GX_FMASK
    or   [rel gx_fl], rdx
    jmp  gx_go
.mem:
    movzx eax, byte [rel gx_reg]
    and  eax, 7
    lea  ebx, [rbx*8 + rax]              ; 0..63
    lea  rdx, [rel gx_x87sz]
    movzx esi, byte [rdx + rbx]          ; bytes | 0x80 for a store
    test esi, esi
    jz   gx_ud
    mov  edi, esi
    and  esi, 0x7F
    call gx_ea
    mov  [rel gx_tmp], rax               ; the operand's address
    xor  ecx, ecx                        ; its bytes into the copy
.rd:mov  rax, [rel gx_tmp]
    add  rax, rcx
    push rcx
    mov  cl, 1
    call gx_rd
    pop  rcx
    jc   gx_mfail
    mov  [gx_bnc + rcx], al
    inc  ecx
    cmp  ecx, esi
    jb   .rd
    lea  rdx, [rel gx_x87m]
    movsxd rax, dword [rdx + rbx*4]
    add  rax, rdx
    mov  [rel gx_cctgt], rax
    call gx_fpin
    lea  rdi, [rel gx_bnc]
    push rdi
    call [rel gx_cctgt]
    pop  rdi
    call gx_fpout
    movzx edi, byte [rel gx_x87sz + rbx]
    test edi, 0x80
    jz   gx_go
    xor  ecx, ecx                        ; a store: the copy back into its memory
.wr:mov  rax, [rel gx_tmp]
    add  rax, rcx
    movzx edx, byte [gx_bnc + rcx]
    push rcx
    mov  cl, 1
    call gx_wr
    pop  rcx
    jc   gx_mfail
    inc  ecx
    cmp  ecx, esi
    jb   .wr
    jmp  gx_go

; 0F AE: FXSAVE FXRSTOR LDMXCSR STMXCSR, fences
gx_i_0fae:
    call gx_modrm
    movzx ebx, byte [rel gx_reg]
    and  ebx, 7
    cmp  byte [rel gx_mod], 3
    je   gx_go                           ; LFENCE MFENCE SFENCE
    call gx_ea
    mov  [rel gx_tmp], rax
    cmp  ebx, 0
    je   .fxs
    cmp  ebx, 1
    je   .fxr
    cmp  ebx, 2
    je   .ldm
    cmp  ebx, 3
    je   .stm
    cmp  ebx, 7                          ; CLFLUSH
    je   gx_go
    jmp  gx_ud
.fxs:xor ecx, ecx
.s1:mov  rax, [rel gx_tmp]
    add  rax, rcx
    mov  rdx, [gx_fpu + rcx]
    push rcx
    mov  cl, 8
    call gx_wr
    pop  rcx
    jc   gx_mfail
    add  ecx, 8
    cmp  ecx, 512
    jb   .s1
    jmp  gx_go
.fxr:xor ecx, ecx
.r1:mov  rax, [rel gx_tmp]
    add  rax, rcx
    push rcx
    mov  cl, 8
    call gx_rd
    pop  rcx
    jc   gx_mfail
    mov  [gx_bnc + rcx], rax
    add  ecx, 8
    cmp  ecx, 512
    jb   .r1
    lea  rsi, [rel gx_bnc]
    lea  rdi, [rel gx_fpu]
    mov  ecx, 64
    rep  movsq
    jmp  gx_go
.ldm:mov rax, [rel gx_tmp]
    mov  cl, 4
    call gx_rd
    jc   gx_mfail
    mov  [rel gx_fpu + 24], eax
    jmp  gx_go
.stm:mov rax, [rel gx_tmp]
    mov  edx, [rel gx_fpu + 24]
    mov  cl, 4
    call gx_wr
    jc   gx_mfail
    jmp  gx_go

; register forms: the same two bytes, run here
align 4
gx_x87rs:
%assign o 0
%rep 8
  %assign m 0
  %rep 64
    %assign ok 0
    %if o == 0 || o == 4
      %assign ok 1
    %elif o == 1
      %if m < 0x11 || m == 0x20 || m == 0x21 || m == 0x24 || m == 0x25 || (m >= 0x28 && m <= 0x2E) || m >= 0x30
        %assign ok 1
      %endif
    %elif o == 2
      %if m < 0x20 || m == 0x29
        %assign ok 1
      %endif
    %elif o == 3
      %if m < 0x20 || m == 0x22 || m == 0x23 || (m >= 0x28 && m <= 0x37)
        %assign ok 1
      %endif
    %elif o == 5
      %if m < 8 || (m >= 0x10 && m < 0x30)
        %assign ok 1
      %endif
    %elif o == 6
      %if m < 0x10 || m == 0x19 || m >= 0x20
        %assign ok 1
      %endif
    %else
      %if m >= 0x28 && m <= 0x37
        %assign ok 1
      %endif
    %endif
    %if ok
gx_x87r_ %+ o %+ _ %+ m:
      db 0xD8 + o, 0xC0 + m
      ret
      align 4, int3
    %endif
    %assign m m + 1
  %endrep
  %assign o o + 1
%endrep
; memory forms on the copy at [rdi]
%macro X87M 1
    %1
    ret
    align 8, int3
%endmacro
align 8
gx_x87ms:
X87M {fadd dword [rdi]}
X87M {fmul dword [rdi]}
X87M {fcom dword [rdi]}
X87M {fcomp dword [rdi]}
X87M {fsub dword [rdi]}
X87M {fsubr dword [rdi]}
X87M {fdiv dword [rdi]}
X87M {fdivr dword [rdi]}
X87M {fld dword [rdi]}
X87M {nop}
X87M {fst dword [rdi]}
X87M {fstp dword [rdi]}
X87M {fldenv [rdi]}
X87M {fldcw [rdi]}
X87M {fnstenv [rdi]}
X87M {fnstcw [rdi]}
X87M {fiadd dword [rdi]}
X87M {fimul dword [rdi]}
X87M {ficom dword [rdi]}
X87M {ficomp dword [rdi]}
X87M {fisub dword [rdi]}
X87M {fisubr dword [rdi]}
X87M {fidiv dword [rdi]}
X87M {fidivr dword [rdi]}
X87M {fild dword [rdi]}
X87M {fisttp dword [rdi]}
X87M {fist dword [rdi]}
X87M {fistp dword [rdi]}
X87M {nop}
X87M {fld tword [rdi]}
X87M {nop}
X87M {fstp tword [rdi]}
X87M {fadd qword [rdi]}
X87M {fmul qword [rdi]}
X87M {fcom qword [rdi]}
X87M {fcomp qword [rdi]}
X87M {fsub qword [rdi]}
X87M {fsubr qword [rdi]}
X87M {fdiv qword [rdi]}
X87M {fdivr qword [rdi]}
X87M {fld qword [rdi]}
X87M {fisttp qword [rdi]}
X87M {fst qword [rdi]}
X87M {fstp qword [rdi]}
X87M {frstor [rdi]}
X87M {nop}
X87M {fnsave [rdi]}
X87M {fnstsw [rdi]}
X87M {fiadd word [rdi]}
X87M {fimul word [rdi]}
X87M {ficom word [rdi]}
X87M {ficomp word [rdi]}
X87M {fisub word [rdi]}
X87M {fisubr word [rdi]}
X87M {fidiv word [rdi]}
X87M {fidivr word [rdi]}
X87M {fild word [rdi]}
X87M {fisttp word [rdi]}
X87M {fist word [rdi]}
X87M {fistp word [rdi]}
X87M {fbld [rdi]}
X87M {fild qword [rdi]}
X87M {fbstp [rdi]}
X87M {fistp qword [rdi]}

; ── jump tables ─────────────────────────────────────────────────────────────
section .rodata
align 4
gx_t1:
%assign o 0
%rep 256
  %if o < 0x40 && (o & 7) < 6
    dd gx_i_alu - gx_t1
  %elif o == 0x06 || o == 0x0E || o == 0x16 || o == 0x1E
    dd gx_i_pushs - gx_t1
  %elif o == 0x07 || o == 0x17 || o == 0x1F
    dd gx_i_pops - gx_t1
  %elif o == 0x0F
    dd gx_i_0f - gx_t1
  %elif o >= 0x40 && o <= 0x4F
    dd gx_i_incr - gx_t1
  %elif o >= 0x50 && o <= 0x57
    dd gx_i_push - gx_t1
  %elif o >= 0x58 && o <= 0x5F
    dd gx_i_pop - gx_t1
  %elif o == 0x60
    dd gx_i_pusha - gx_t1
  %elif o == 0x61
    dd gx_i_popa - gx_t1
  %elif o == 0x63
    dd gx_i_movsxd - gx_t1
  %elif o >= 0x6C && o <= 0x6F
    dd gx_i_ios - gx_t1
  %elif o == 0x68 || o == 0x6A
    dd gx_i_pushi - gx_t1
  %elif o == 0x69 || o == 0x6B
    dd gx_i_imul3 - gx_t1
  %elif o >= 0x70 && o <= 0x7F
    dd gx_i_jcc8 - gx_t1
  %elif o >= 0x80 && o <= 0x83 && o != 0x82
    dd gx_i_grp1 - gx_t1
  %elif o == 0x84 || o == 0x85
    dd gx_i_test - gx_t1
  %elif o == 0x86 || o == 0x87
    dd gx_i_xchg - gx_t1
  %elif o >= 0x88 && o <= 0x8B
    dd gx_i_mov - gx_t1
  %elif o == 0x8C
    dd gx_i_movfs - gx_t1
  %elif o == 0x8D
    dd gx_i_lea - gx_t1
  %elif o == 0x8E
    dd gx_i_movts - gx_t1
  %elif o == 0x8F
    dd gx_i_popm - gx_t1
  %elif o >= 0x90 && o <= 0x97
    dd gx_i_xchga - gx_t1
  %elif o == 0x98
    dd gx_i_cbw - gx_t1
  %elif o == 0x99
    dd gx_i_cwd - gx_t1
  %elif o == 0x9A
    dd gx_i_callf - gx_t1
  %elif o == 0x9C
    dd gx_i_pushf - gx_t1
  %elif o == 0x9D
    dd gx_i_popf - gx_t1
  %elif o == 0x9E
    dd gx_i_sahf - gx_t1
  %elif o == 0x9F
    dd gx_i_lahf - gx_t1
  %elif o >= 0xA0 && o <= 0xA3
    dd gx_i_moffs - gx_t1
  %elif o >= 0xA4 && o <= 0xA7
    dd gx_i_str - gx_t1
  %elif o == 0xA8 || o == 0xA9
    dd gx_i_testa - gx_t1
  %elif o >= 0xAA && o <= 0xAF
    dd gx_i_str - gx_t1
  %elif o >= 0xB0 && o <= 0xB7
    dd gx_i_movi8 - gx_t1
  %elif o >= 0xB8 && o <= 0xBF
    dd gx_i_movi - gx_t1
  %elif o == 0xC0 || o == 0xC1 || (o >= 0xD0 && o <= 0xD3)
    dd gx_i_shift - gx_t1
  %elif o == 0xC2 || o == 0xC3
    dd gx_i_ret - gx_t1
  %elif o == 0xC4 || o == 0xC5
    dd gx_i_lxs - gx_t1
  %elif o == 0xC6 || o == 0xC7
    dd gx_i_movmi - gx_t1
  %elif o == 0xC8
    dd gx_i_enter - gx_t1
  %elif o == 0xC9
    dd gx_i_leave - gx_t1
  %elif o == 0xCA || o == 0xCB
    dd gx_i_retf - gx_t1
  %elif o == 0xCC
    dd gx_i_int3 - gx_t1
  %elif o == 0xCD
    dd gx_i_int - gx_t1
  %elif o == 0xCF
    dd gx_i_iret - gx_t1
  %elif o == 0xD7
    dd gx_i_xlat - gx_t1
  %elif o >= 0xD8 && o <= 0xDF
    dd gx_i_x87 - gx_t1
  %elif o == 0x9B
    dd gx_go - gx_t1
  %elif o >= 0xE0 && o <= 0xE3
    dd gx_i_loop - gx_t1
  %elif (o >= 0xE4 && o <= 0xE7) || (o >= 0xEC && o <= 0xEF)
    dd gx_i_io - gx_t1
  %elif o == 0xE8
    dd gx_i_call - gx_t1
  %elif o == 0xE9
    dd gx_i_jmp - gx_t1
  %elif o == 0xEA
    dd gx_i_jmpf - gx_t1
  %elif o == 0xEB
    dd gx_i_jmp8 - gx_t1
  %elif o == 0xF4
    dd gx_i_hlt - gx_t1
  %elif o == 0xF5
    dd gx_i_cmc - gx_t1
  %elif o == 0xF6 || o == 0xF7
    dd gx_i_grp3 - gx_t1
  %elif o == 0xF8
    dd gx_i_clc - gx_t1
  %elif o == 0xF9
    dd gx_i_stc - gx_t1
  %elif o == 0xFA
    dd gx_i_cli - gx_t1
  %elif o == 0xFB
    dd gx_i_sti - gx_t1
  %elif o == 0xFC
    dd gx_i_cld - gx_t1
  %elif o == 0xFD
    dd gx_i_std - gx_t1
  %elif o == 0xFE
    dd gx_i_grp4 - gx_t1
  %elif o == 0xFF
    dd gx_i_grp5 - gx_t1
  %else
    dd gx_ud - gx_t1
  %endif
  %assign o o + 1
%endrep

gx_t2:
%assign o 0
%rep 256
  %if o == 0x00
    dd gx_i_0f00 - gx_t2
  %elif o == 0x01
    dd gx_i_0f01 - gx_t2
  %elif o == 0x05 || o == 0x07
    dd gx_i_sysc - gx_t2
  %elif o == 0x77
    dd gx_i_emms - gx_t2
  %elif (o >= 0x78 && o <= 0x7B) || o == 0xFF ; none the CPU has: its #UD, not ours
    dd gx_i_ud2 - gx_t2
  %elif (o >= 0x10 && o <= 0x17) || (o >= 0x28 && o <= 0x2F) || (o >= 0x50 && o <= 0x7F) || (o >= 0xC2 && o <= 0xC6) || o >= 0xD0
    dd gx_i_sse - gx_t2
  %elif o == 0x06
    dd gx_i_clts - gx_t2
  %elif o == 0x08 || o == 0x09
    dd gx_go - gx_t2
  %elif o == 0x0B
    dd gx_i_ud2 - gx_t2
  %elif o == 0x0D || (o >= 0x18 && o <= 0x1F)
    dd gx_i_nopm - gx_t2
  %elif o == 0x20 || o == 0x22
    dd gx_i_movcr - gx_t2
  %elif o == 0x21 || o == 0x23
    dd gx_i_movdr - gx_t2
  %elif o == 0x30
    dd gx_i_wrmsr - gx_t2
  %elif o == 0x31
    dd gx_i_rdtsc - gx_t2
  %elif o == 0x32
    dd gx_i_rdmsr - gx_t2
  %elif o >= 0x40 && o <= 0x4F
    dd gx_i_cmov - gx_t2
  %elif o >= 0x80 && o <= 0x8F
    dd gx_i_jcc - gx_t2
  %elif o >= 0x90 && o <= 0x9F
    dd gx_i_setcc - gx_t2
  %elif o == 0xA0 || o == 0xA8
    dd gx_i_pushfg - gx_t2
  %elif o == 0xA1 || o == 0xA9
    dd gx_i_popfg - gx_t2
  %elif o == 0xA2
    dd gx_i_cpuid - gx_t2
  %elif o == 0xA3 || o == 0xAB || o == 0xB3 || o == 0xBB
    dd gx_i_bt - gx_t2
  %elif o == 0xA4 || o == 0xA5 || o == 0xAC || o == 0xAD
    dd gx_i_shd - gx_t2
  %elif o == 0xAF
    dd gx_i_imul2 - gx_t2
  %elif o == 0xAE
    dd gx_i_0fae - gx_t2
  %elif o == 0xB0 || o == 0xB1
    dd gx_i_cmpxchg - gx_t2
  %elif o == 0xC7
    dd gx_i_cx8 - gx_t2
  %elif o == 0xB2 || o == 0xB4 || o == 0xB5
    dd gx_i_lxs - gx_t2
  %elif o == 0xB6 || o == 0xB7 || o == 0xBE || o == 0xBF
    dd gx_i_movx - gx_t2
  %elif o == 0xBA
    dd gx_i_btgrp - gx_t2
  %elif o == 0xBC || o == 0xBD
    dd gx_i_bsf - gx_t2
  %elif o == 0xC0 || o == 0xC1
    dd gx_i_xadd - gx_t2
  %elif o >= 0xC8 && o <= 0xCF
    dd gx_i_bswap - gx_t2
  %else
    dd gx_ud - gx_t2
  %endif
  %assign o o + 1
%endrep

gx_alut:
%assign k 0
%rep 8
  %assign s 0
  %rep 4
    %if k == 0
      dd gx_a_add + s*4 - gx_alut
    %elif k == 1
      dd gx_a_or + s*4 - gx_alut
    %elif k == 2
      dd gx_a_adc + s*4 - gx_alut
    %elif k == 3
      dd gx_a_sbb + s*4 - gx_alut
    %elif k == 4
      dd gx_a_and + s*4 - gx_alut
    %elif k == 5
      dd gx_a_sub + s*4 - gx_alut
    %elif k == 6
      dd gx_a_xor + s*4 - gx_alut
    %else
      dd gx_a_cmp + s*4 - gx_alut
    %endif
    %assign s s + 1
  %endrep
  %assign k k + 1
%endrep
gx_shft:
%assign k 0
%rep 8
  %assign s 0
  %rep 4
    %if k == 0
      dd gx_s_rol + s*4 - gx_shft
    %elif k == 1
      dd gx_s_ror + s*4 - gx_shft
    %elif k == 2
      dd gx_s_rcl + s*4 - gx_shft
    %elif k == 3
      dd gx_s_rcr + s*4 - gx_shft
    %elif k == 4 || k == 6
      dd gx_s_shl + s*4 - gx_shft
    %elif k == 5
      dd gx_s_shr + s*4 - gx_shft
    %else
      dd gx_s_sar + s*4 - gx_shft
    %endif
    %assign s s + 1
  %endrep
  %assign k k + 1
%endrep
gx_unt:
%assign k 0
%rep 4
  %assign s 0
  %rep 4
    %if k == 0
      dd gx_u_inc + s*4 - gx_unt
    %elif k == 1
      dd gx_u_dec + s*4 - gx_unt
    %elif k == 2
      dd gx_u_neg + s*4 - gx_unt
    %else
      dd gx_u_not + s*4 - gx_unt
    %endif
    %assign s s + 1
  %endrep
  %assign k k + 1
%endrep
gx_cct:
    dd gx_cc.c0 - gx_cct, gx_cc.c1 - gx_cct, gx_cc.c2 - gx_cct, gx_cc.c3 - gx_cct
    dd gx_cc.c4 - gx_cct, gx_cc.c5 - gx_cct, gx_cc.c6 - gx_cct, gx_cc.c7 - gx_cct
    dd gx_cc.c8 - gx_cct, gx_cc.c9 - gx_cct, gx_cc.ca - gx_cct, gx_cc.cb - gx_cct
    dd gx_cc.cc - gx_cct, gx_cc.cd - gx_cct, gx_cc.ce - gx_cct, gx_cc.cf - gx_cct
align 4
gx_x87r:
    dd gx_x87r_0_0 - gx_x87r
    dd gx_x87r_0_1 - gx_x87r
    dd gx_x87r_0_2 - gx_x87r
    dd gx_x87r_0_3 - gx_x87r
    dd gx_x87r_0_4 - gx_x87r
    dd gx_x87r_0_5 - gx_x87r
    dd gx_x87r_0_6 - gx_x87r
    dd gx_x87r_0_7 - gx_x87r
    dd gx_x87r_0_8 - gx_x87r
    dd gx_x87r_0_9 - gx_x87r
    dd gx_x87r_0_10 - gx_x87r
    dd gx_x87r_0_11 - gx_x87r
    dd gx_x87r_0_12 - gx_x87r
    dd gx_x87r_0_13 - gx_x87r
    dd gx_x87r_0_14 - gx_x87r
    dd gx_x87r_0_15 - gx_x87r
    dd gx_x87r_0_16 - gx_x87r
    dd gx_x87r_0_17 - gx_x87r
    dd gx_x87r_0_18 - gx_x87r
    dd gx_x87r_0_19 - gx_x87r
    dd gx_x87r_0_20 - gx_x87r
    dd gx_x87r_0_21 - gx_x87r
    dd gx_x87r_0_22 - gx_x87r
    dd gx_x87r_0_23 - gx_x87r
    dd gx_x87r_0_24 - gx_x87r
    dd gx_x87r_0_25 - gx_x87r
    dd gx_x87r_0_26 - gx_x87r
    dd gx_x87r_0_27 - gx_x87r
    dd gx_x87r_0_28 - gx_x87r
    dd gx_x87r_0_29 - gx_x87r
    dd gx_x87r_0_30 - gx_x87r
    dd gx_x87r_0_31 - gx_x87r
    dd gx_x87r_0_32 - gx_x87r
    dd gx_x87r_0_33 - gx_x87r
    dd gx_x87r_0_34 - gx_x87r
    dd gx_x87r_0_35 - gx_x87r
    dd gx_x87r_0_36 - gx_x87r
    dd gx_x87r_0_37 - gx_x87r
    dd gx_x87r_0_38 - gx_x87r
    dd gx_x87r_0_39 - gx_x87r
    dd gx_x87r_0_40 - gx_x87r
    dd gx_x87r_0_41 - gx_x87r
    dd gx_x87r_0_42 - gx_x87r
    dd gx_x87r_0_43 - gx_x87r
    dd gx_x87r_0_44 - gx_x87r
    dd gx_x87r_0_45 - gx_x87r
    dd gx_x87r_0_46 - gx_x87r
    dd gx_x87r_0_47 - gx_x87r
    dd gx_x87r_0_48 - gx_x87r
    dd gx_x87r_0_49 - gx_x87r
    dd gx_x87r_0_50 - gx_x87r
    dd gx_x87r_0_51 - gx_x87r
    dd gx_x87r_0_52 - gx_x87r
    dd gx_x87r_0_53 - gx_x87r
    dd gx_x87r_0_54 - gx_x87r
    dd gx_x87r_0_55 - gx_x87r
    dd gx_x87r_0_56 - gx_x87r
    dd gx_x87r_0_57 - gx_x87r
    dd gx_x87r_0_58 - gx_x87r
    dd gx_x87r_0_59 - gx_x87r
    dd gx_x87r_0_60 - gx_x87r
    dd gx_x87r_0_61 - gx_x87r
    dd gx_x87r_0_62 - gx_x87r
    dd gx_x87r_0_63 - gx_x87r
    dd gx_x87r_1_0 - gx_x87r
    dd gx_x87r_1_1 - gx_x87r
    dd gx_x87r_1_2 - gx_x87r
    dd gx_x87r_1_3 - gx_x87r
    dd gx_x87r_1_4 - gx_x87r
    dd gx_x87r_1_5 - gx_x87r
    dd gx_x87r_1_6 - gx_x87r
    dd gx_x87r_1_7 - gx_x87r
    dd gx_x87r_1_8 - gx_x87r
    dd gx_x87r_1_9 - gx_x87r
    dd gx_x87r_1_10 - gx_x87r
    dd gx_x87r_1_11 - gx_x87r
    dd gx_x87r_1_12 - gx_x87r
    dd gx_x87r_1_13 - gx_x87r
    dd gx_x87r_1_14 - gx_x87r
    dd gx_x87r_1_15 - gx_x87r
    dd gx_x87r_1_16 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_1_32 - gx_x87r
    dd gx_x87r_1_33 - gx_x87r
    dd 0
    dd 0
    dd gx_x87r_1_36 - gx_x87r
    dd gx_x87r_1_37 - gx_x87r
    dd 0
    dd 0
    dd gx_x87r_1_40 - gx_x87r
    dd gx_x87r_1_41 - gx_x87r
    dd gx_x87r_1_42 - gx_x87r
    dd gx_x87r_1_43 - gx_x87r
    dd gx_x87r_1_44 - gx_x87r
    dd gx_x87r_1_45 - gx_x87r
    dd gx_x87r_1_46 - gx_x87r
    dd 0
    dd gx_x87r_1_48 - gx_x87r
    dd gx_x87r_1_49 - gx_x87r
    dd gx_x87r_1_50 - gx_x87r
    dd gx_x87r_1_51 - gx_x87r
    dd gx_x87r_1_52 - gx_x87r
    dd gx_x87r_1_53 - gx_x87r
    dd gx_x87r_1_54 - gx_x87r
    dd gx_x87r_1_55 - gx_x87r
    dd gx_x87r_1_56 - gx_x87r
    dd gx_x87r_1_57 - gx_x87r
    dd gx_x87r_1_58 - gx_x87r
    dd gx_x87r_1_59 - gx_x87r
    dd gx_x87r_1_60 - gx_x87r
    dd gx_x87r_1_61 - gx_x87r
    dd gx_x87r_1_62 - gx_x87r
    dd gx_x87r_1_63 - gx_x87r
    dd gx_x87r_2_0 - gx_x87r
    dd gx_x87r_2_1 - gx_x87r
    dd gx_x87r_2_2 - gx_x87r
    dd gx_x87r_2_3 - gx_x87r
    dd gx_x87r_2_4 - gx_x87r
    dd gx_x87r_2_5 - gx_x87r
    dd gx_x87r_2_6 - gx_x87r
    dd gx_x87r_2_7 - gx_x87r
    dd gx_x87r_2_8 - gx_x87r
    dd gx_x87r_2_9 - gx_x87r
    dd gx_x87r_2_10 - gx_x87r
    dd gx_x87r_2_11 - gx_x87r
    dd gx_x87r_2_12 - gx_x87r
    dd gx_x87r_2_13 - gx_x87r
    dd gx_x87r_2_14 - gx_x87r
    dd gx_x87r_2_15 - gx_x87r
    dd gx_x87r_2_16 - gx_x87r
    dd gx_x87r_2_17 - gx_x87r
    dd gx_x87r_2_18 - gx_x87r
    dd gx_x87r_2_19 - gx_x87r
    dd gx_x87r_2_20 - gx_x87r
    dd gx_x87r_2_21 - gx_x87r
    dd gx_x87r_2_22 - gx_x87r
    dd gx_x87r_2_23 - gx_x87r
    dd gx_x87r_2_24 - gx_x87r
    dd gx_x87r_2_25 - gx_x87r
    dd gx_x87r_2_26 - gx_x87r
    dd gx_x87r_2_27 - gx_x87r
    dd gx_x87r_2_28 - gx_x87r
    dd gx_x87r_2_29 - gx_x87r
    dd gx_x87r_2_30 - gx_x87r
    dd gx_x87r_2_31 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_2_41 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_3_0 - gx_x87r
    dd gx_x87r_3_1 - gx_x87r
    dd gx_x87r_3_2 - gx_x87r
    dd gx_x87r_3_3 - gx_x87r
    dd gx_x87r_3_4 - gx_x87r
    dd gx_x87r_3_5 - gx_x87r
    dd gx_x87r_3_6 - gx_x87r
    dd gx_x87r_3_7 - gx_x87r
    dd gx_x87r_3_8 - gx_x87r
    dd gx_x87r_3_9 - gx_x87r
    dd gx_x87r_3_10 - gx_x87r
    dd gx_x87r_3_11 - gx_x87r
    dd gx_x87r_3_12 - gx_x87r
    dd gx_x87r_3_13 - gx_x87r
    dd gx_x87r_3_14 - gx_x87r
    dd gx_x87r_3_15 - gx_x87r
    dd gx_x87r_3_16 - gx_x87r
    dd gx_x87r_3_17 - gx_x87r
    dd gx_x87r_3_18 - gx_x87r
    dd gx_x87r_3_19 - gx_x87r
    dd gx_x87r_3_20 - gx_x87r
    dd gx_x87r_3_21 - gx_x87r
    dd gx_x87r_3_22 - gx_x87r
    dd gx_x87r_3_23 - gx_x87r
    dd gx_x87r_3_24 - gx_x87r
    dd gx_x87r_3_25 - gx_x87r
    dd gx_x87r_3_26 - gx_x87r
    dd gx_x87r_3_27 - gx_x87r
    dd gx_x87r_3_28 - gx_x87r
    dd gx_x87r_3_29 - gx_x87r
    dd gx_x87r_3_30 - gx_x87r
    dd gx_x87r_3_31 - gx_x87r
    dd 0
    dd 0
    dd gx_x87r_3_34 - gx_x87r
    dd gx_x87r_3_35 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_3_40 - gx_x87r
    dd gx_x87r_3_41 - gx_x87r
    dd gx_x87r_3_42 - gx_x87r
    dd gx_x87r_3_43 - gx_x87r
    dd gx_x87r_3_44 - gx_x87r
    dd gx_x87r_3_45 - gx_x87r
    dd gx_x87r_3_46 - gx_x87r
    dd gx_x87r_3_47 - gx_x87r
    dd gx_x87r_3_48 - gx_x87r
    dd gx_x87r_3_49 - gx_x87r
    dd gx_x87r_3_50 - gx_x87r
    dd gx_x87r_3_51 - gx_x87r
    dd gx_x87r_3_52 - gx_x87r
    dd gx_x87r_3_53 - gx_x87r
    dd gx_x87r_3_54 - gx_x87r
    dd gx_x87r_3_55 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_4_0 - gx_x87r
    dd gx_x87r_4_1 - gx_x87r
    dd gx_x87r_4_2 - gx_x87r
    dd gx_x87r_4_3 - gx_x87r
    dd gx_x87r_4_4 - gx_x87r
    dd gx_x87r_4_5 - gx_x87r
    dd gx_x87r_4_6 - gx_x87r
    dd gx_x87r_4_7 - gx_x87r
    dd gx_x87r_4_8 - gx_x87r
    dd gx_x87r_4_9 - gx_x87r
    dd gx_x87r_4_10 - gx_x87r
    dd gx_x87r_4_11 - gx_x87r
    dd gx_x87r_4_12 - gx_x87r
    dd gx_x87r_4_13 - gx_x87r
    dd gx_x87r_4_14 - gx_x87r
    dd gx_x87r_4_15 - gx_x87r
    dd gx_x87r_4_16 - gx_x87r
    dd gx_x87r_4_17 - gx_x87r
    dd gx_x87r_4_18 - gx_x87r
    dd gx_x87r_4_19 - gx_x87r
    dd gx_x87r_4_20 - gx_x87r
    dd gx_x87r_4_21 - gx_x87r
    dd gx_x87r_4_22 - gx_x87r
    dd gx_x87r_4_23 - gx_x87r
    dd gx_x87r_4_24 - gx_x87r
    dd gx_x87r_4_25 - gx_x87r
    dd gx_x87r_4_26 - gx_x87r
    dd gx_x87r_4_27 - gx_x87r
    dd gx_x87r_4_28 - gx_x87r
    dd gx_x87r_4_29 - gx_x87r
    dd gx_x87r_4_30 - gx_x87r
    dd gx_x87r_4_31 - gx_x87r
    dd gx_x87r_4_32 - gx_x87r
    dd gx_x87r_4_33 - gx_x87r
    dd gx_x87r_4_34 - gx_x87r
    dd gx_x87r_4_35 - gx_x87r
    dd gx_x87r_4_36 - gx_x87r
    dd gx_x87r_4_37 - gx_x87r
    dd gx_x87r_4_38 - gx_x87r
    dd gx_x87r_4_39 - gx_x87r
    dd gx_x87r_4_40 - gx_x87r
    dd gx_x87r_4_41 - gx_x87r
    dd gx_x87r_4_42 - gx_x87r
    dd gx_x87r_4_43 - gx_x87r
    dd gx_x87r_4_44 - gx_x87r
    dd gx_x87r_4_45 - gx_x87r
    dd gx_x87r_4_46 - gx_x87r
    dd gx_x87r_4_47 - gx_x87r
    dd gx_x87r_4_48 - gx_x87r
    dd gx_x87r_4_49 - gx_x87r
    dd gx_x87r_4_50 - gx_x87r
    dd gx_x87r_4_51 - gx_x87r
    dd gx_x87r_4_52 - gx_x87r
    dd gx_x87r_4_53 - gx_x87r
    dd gx_x87r_4_54 - gx_x87r
    dd gx_x87r_4_55 - gx_x87r
    dd gx_x87r_4_56 - gx_x87r
    dd gx_x87r_4_57 - gx_x87r
    dd gx_x87r_4_58 - gx_x87r
    dd gx_x87r_4_59 - gx_x87r
    dd gx_x87r_4_60 - gx_x87r
    dd gx_x87r_4_61 - gx_x87r
    dd gx_x87r_4_62 - gx_x87r
    dd gx_x87r_4_63 - gx_x87r
    dd gx_x87r_5_0 - gx_x87r
    dd gx_x87r_5_1 - gx_x87r
    dd gx_x87r_5_2 - gx_x87r
    dd gx_x87r_5_3 - gx_x87r
    dd gx_x87r_5_4 - gx_x87r
    dd gx_x87r_5_5 - gx_x87r
    dd gx_x87r_5_6 - gx_x87r
    dd gx_x87r_5_7 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_5_16 - gx_x87r
    dd gx_x87r_5_17 - gx_x87r
    dd gx_x87r_5_18 - gx_x87r
    dd gx_x87r_5_19 - gx_x87r
    dd gx_x87r_5_20 - gx_x87r
    dd gx_x87r_5_21 - gx_x87r
    dd gx_x87r_5_22 - gx_x87r
    dd gx_x87r_5_23 - gx_x87r
    dd gx_x87r_5_24 - gx_x87r
    dd gx_x87r_5_25 - gx_x87r
    dd gx_x87r_5_26 - gx_x87r
    dd gx_x87r_5_27 - gx_x87r
    dd gx_x87r_5_28 - gx_x87r
    dd gx_x87r_5_29 - gx_x87r
    dd gx_x87r_5_30 - gx_x87r
    dd gx_x87r_5_31 - gx_x87r
    dd gx_x87r_5_32 - gx_x87r
    dd gx_x87r_5_33 - gx_x87r
    dd gx_x87r_5_34 - gx_x87r
    dd gx_x87r_5_35 - gx_x87r
    dd gx_x87r_5_36 - gx_x87r
    dd gx_x87r_5_37 - gx_x87r
    dd gx_x87r_5_38 - gx_x87r
    dd gx_x87r_5_39 - gx_x87r
    dd gx_x87r_5_40 - gx_x87r
    dd gx_x87r_5_41 - gx_x87r
    dd gx_x87r_5_42 - gx_x87r
    dd gx_x87r_5_43 - gx_x87r
    dd gx_x87r_5_44 - gx_x87r
    dd gx_x87r_5_45 - gx_x87r
    dd gx_x87r_5_46 - gx_x87r
    dd gx_x87r_5_47 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_6_0 - gx_x87r
    dd gx_x87r_6_1 - gx_x87r
    dd gx_x87r_6_2 - gx_x87r
    dd gx_x87r_6_3 - gx_x87r
    dd gx_x87r_6_4 - gx_x87r
    dd gx_x87r_6_5 - gx_x87r
    dd gx_x87r_6_6 - gx_x87r
    dd gx_x87r_6_7 - gx_x87r
    dd gx_x87r_6_8 - gx_x87r
    dd gx_x87r_6_9 - gx_x87r
    dd gx_x87r_6_10 - gx_x87r
    dd gx_x87r_6_11 - gx_x87r
    dd gx_x87r_6_12 - gx_x87r
    dd gx_x87r_6_13 - gx_x87r
    dd gx_x87r_6_14 - gx_x87r
    dd gx_x87r_6_15 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_6_25 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_6_32 - gx_x87r
    dd gx_x87r_6_33 - gx_x87r
    dd gx_x87r_6_34 - gx_x87r
    dd gx_x87r_6_35 - gx_x87r
    dd gx_x87r_6_36 - gx_x87r
    dd gx_x87r_6_37 - gx_x87r
    dd gx_x87r_6_38 - gx_x87r
    dd gx_x87r_6_39 - gx_x87r
    dd gx_x87r_6_40 - gx_x87r
    dd gx_x87r_6_41 - gx_x87r
    dd gx_x87r_6_42 - gx_x87r
    dd gx_x87r_6_43 - gx_x87r
    dd gx_x87r_6_44 - gx_x87r
    dd gx_x87r_6_45 - gx_x87r
    dd gx_x87r_6_46 - gx_x87r
    dd gx_x87r_6_47 - gx_x87r
    dd gx_x87r_6_48 - gx_x87r
    dd gx_x87r_6_49 - gx_x87r
    dd gx_x87r_6_50 - gx_x87r
    dd gx_x87r_6_51 - gx_x87r
    dd gx_x87r_6_52 - gx_x87r
    dd gx_x87r_6_53 - gx_x87r
    dd gx_x87r_6_54 - gx_x87r
    dd gx_x87r_6_55 - gx_x87r
    dd gx_x87r_6_56 - gx_x87r
    dd gx_x87r_6_57 - gx_x87r
    dd gx_x87r_6_58 - gx_x87r
    dd gx_x87r_6_59 - gx_x87r
    dd gx_x87r_6_60 - gx_x87r
    dd gx_x87r_6_61 - gx_x87r
    dd gx_x87r_6_62 - gx_x87r
    dd gx_x87r_6_63 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd gx_x87r_7_40 - gx_x87r
    dd gx_x87r_7_41 - gx_x87r
    dd gx_x87r_7_42 - gx_x87r
    dd gx_x87r_7_43 - gx_x87r
    dd gx_x87r_7_44 - gx_x87r
    dd gx_x87r_7_45 - gx_x87r
    dd gx_x87r_7_46 - gx_x87r
    dd gx_x87r_7_47 - gx_x87r
    dd gx_x87r_7_48 - gx_x87r
    dd gx_x87r_7_49 - gx_x87r
    dd gx_x87r_7_50 - gx_x87r
    dd gx_x87r_7_51 - gx_x87r
    dd gx_x87r_7_52 - gx_x87r
    dd gx_x87r_7_53 - gx_x87r
    dd gx_x87r_7_54 - gx_x87r
    dd gx_x87r_7_55 - gx_x87r
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
gx_x87sz:
    db 4, 4, 4, 4, 4, 4, 4, 4, 4, 0, 132, 132, 28, 2, 156, 130, 4, 4, 4, 4, 4, 4, 4, 4, 4, 132, 132, 132, 0, 10, 0, 138, 8, 8, 8, 8, 8, 8, 8, 8, 8, 136, 136, 136, 108, 0, 236, 130, 2, 2, 2, 2, 2, 2, 2, 2, 2, 130, 130, 130, 10, 8, 138, 136
align 4
gx_x87m:
    dd gx_x87ms + 0 - gx_x87m
    dd gx_x87ms + 8 - gx_x87m
    dd gx_x87ms + 16 - gx_x87m
    dd gx_x87ms + 24 - gx_x87m
    dd gx_x87ms + 32 - gx_x87m
    dd gx_x87ms + 40 - gx_x87m
    dd gx_x87ms + 48 - gx_x87m
    dd gx_x87ms + 56 - gx_x87m
    dd gx_x87ms + 64 - gx_x87m
    dd gx_x87ms + 72 - gx_x87m
    dd gx_x87ms + 80 - gx_x87m
    dd gx_x87ms + 88 - gx_x87m
    dd gx_x87ms + 96 - gx_x87m
    dd gx_x87ms + 104 - gx_x87m
    dd gx_x87ms + 112 - gx_x87m
    dd gx_x87ms + 120 - gx_x87m
    dd gx_x87ms + 128 - gx_x87m
    dd gx_x87ms + 136 - gx_x87m
    dd gx_x87ms + 144 - gx_x87m
    dd gx_x87ms + 152 - gx_x87m
    dd gx_x87ms + 160 - gx_x87m
    dd gx_x87ms + 168 - gx_x87m
    dd gx_x87ms + 176 - gx_x87m
    dd gx_x87ms + 184 - gx_x87m
    dd gx_x87ms + 192 - gx_x87m
    dd gx_x87ms + 200 - gx_x87m
    dd gx_x87ms + 208 - gx_x87m
    dd gx_x87ms + 216 - gx_x87m
    dd gx_x87ms + 224 - gx_x87m
    dd gx_x87ms + 232 - gx_x87m
    dd gx_x87ms + 240 - gx_x87m
    dd gx_x87ms + 248 - gx_x87m
    dd gx_x87ms + 256 - gx_x87m
    dd gx_x87ms + 264 - gx_x87m
    dd gx_x87ms + 272 - gx_x87m
    dd gx_x87ms + 280 - gx_x87m
    dd gx_x87ms + 288 - gx_x87m
    dd gx_x87ms + 296 - gx_x87m
    dd gx_x87ms + 304 - gx_x87m
    dd gx_x87ms + 312 - gx_x87m
    dd gx_x87ms + 320 - gx_x87m
    dd gx_x87ms + 328 - gx_x87m
    dd gx_x87ms + 336 - gx_x87m
    dd gx_x87ms + 344 - gx_x87m
    dd gx_x87ms + 352 - gx_x87m
    dd gx_x87ms + 360 - gx_x87m
    dd gx_x87ms + 368 - gx_x87m
    dd gx_x87ms + 376 - gx_x87m
    dd gx_x87ms + 384 - gx_x87m
    dd gx_x87ms + 392 - gx_x87m
    dd gx_x87ms + 400 - gx_x87m
    dd gx_x87ms + 408 - gx_x87m
    dd gx_x87ms + 416 - gx_x87m
    dd gx_x87ms + 424 - gx_x87m
    dd gx_x87ms + 432 - gx_x87m
    dd gx_x87ms + 440 - gx_x87m
    dd gx_x87ms + 448 - gx_x87m
    dd gx_x87ms + 456 - gx_x87m
    dd gx_x87ms + 464 - gx_x87m
    dd gx_x87ms + 472 - gx_x87m
    dd gx_x87ms + 480 - gx_x87m
    dd gx_x87ms + 488 - gx_x87m
    dd gx_x87ms + 496 - gx_x87m
    dd gx_x87ms + 504 - gx_x87m
; 16-bit addressing: the two registers of each r/m (8 = none)
gx_a16:     db 3,6, 3,7, 5,6, 5,7, 6,8, 7,8, 5,8, 3,8
; VMCS fields rfOS keeps in its own record
align 8
gx_map:
    dq 0x681E, gx_rip
    dq 0x6820, gx_fl
    dq 0x681C, vx_g + 32
    dq 0x6800, gx_cr0
    dq 0x6802, gx_cr3
    dq 0x6804, gx_cr4
    dq 0x2806, gx_efer
    dq 0x0800, gx_sel
    dq 0x0802, gx_sel + 8
    dq 0x0804, gx_sel + 16
    dq 0x0806, gx_sel + 24
    dq 0x0808, gx_sel + 32
    dq 0x080A, gx_sel + 40
    dq 0x6806, gx_base
    dq 0x6808, gx_base + 8
    dq 0x680A, gx_base + 16
    dq 0x680C, gx_base + 24
    dq 0x680E, gx_base + 32
    dq 0x6810, gx_base + 40
    dq 0x4800, gx_lim
    dq 0x4802, gx_lim + 8
    dq 0x4804, gx_lim + 16
    dq 0x4806, gx_lim + 24
    dq 0x4808, gx_lim + 32
    dq 0x480A, gx_lim + 40
    dq 0x4814, gx_ar
    dq 0x4816, gx_ar + 8
    dq 0x4818, gx_ar + 16
    dq 0x481A, gx_ar + 24
    dq 0x481C, gx_ar + 32
    dq 0x481E, gx_ar + 40
    dq 0x6816, gx_gdtb
    dq 0x4810, gx_gdtl
    dq 0x6818, gx_idtb
    dq 0x4812, gx_idtl
    dq 0x6004, gx_cr0                    ; what the face reads back of CR0
    dq 0x6006, gx_cr4
    dq 0x4824, gx_intr_st                ; interruptibility
    dq -1, 0

; gx_iso: TempleOS's disk as its field reads it out (moire templeos field)
section .text
gx_iso:
    push rbx
    mov  eax, 1
    call ff_sel
    xor  ebx, ebx
.l: mov  eax, ebx
    call ff_rd
    mov  [TF_ISO + rbx], al
    inc  ebx
    test ebx, 0xFFFF
    jnz  .n
    OVTICK
.n: cmp  rbx, [rel ff_len]
    jb   .l
    lea  rsi, [rel gx_m_iso]
    call sub_puts
    pop  rbx
    ret
gx_m_iso:   db "[templeos] its disk (T:) is what its field reads out",10,0

; ── where it stopped ────────────────────────────────────────────────────────
section .text
; gx_say: why the face stopped, where, and the bytes there
gx_say:
    lea  rsi, [rel gx_m_stop]
    call sub_puts
    mov  rax, [rel gx_count]
    call sub_putdec
    lea  rsi, [rel gx_m_at]
    call sub_puts
    mov  rax, [rel gx_sel + 8]
    call sub_puthex32
    mov  al, ':'
    call sub_putc
    mov  rax, [rel gx_ip0]
    call sub_puthex32
    movzx eax, byte [rel gx_stop]
    lea  rsi, [rel gx_m_ud]
    cmp  al, 1
    je   .p
    lea  rsi, [rel gx_m_pa]
    cmp  al, 3
    je   .p
    lea  rsi, [rel gx_m_flt]
    cmp  al, 4
    je   .p
    lea  rsi, [rel gx_m_dev]
    cmp  al, 5
    je   .p
    lea  rsi, [rel gx_m_empty]
    cmp  al, 6
    je   .p
    lea  rsi, [rel gx_m_run]
.p: call sub_puts
    cmp  byte [rel gx_stop], 3
    jne  .b
    mov  rax, [rel gx_badpa]
    shr  rax, 32
    call sub_puthex32
    mov  rax, [rel gx_badpa]
    call sub_puthex32
.b: lea  rsi, [rel gx_m_bytes]
    call sub_puts
    mov  rbx, [rel gx_ip0]
    mov  r8d, 8
.l: mov  rax, rbx
    add  rax, [rel gx_base + 8]
    mov  cl, 1
    call gx_rd
    jc   .e
    call ff_hx2
    mov  al, ' '
    call sub_putc
    inc  rbx
    dec  r8d
    jnz  .l
.e: lea  rsi, [rel gx_m_mode]
    call sub_puts
    mov  rax, [rel gx_cr0]
    call sub_puthex32
    lea  rsi, [rel gx_m_efer]
    call sub_puts
    mov  rax, [rel gx_efer]
    call sub_puthex32
    lea  rsi, [rel gx_m_regs]
    call sub_puts
    xor  ebx, ebx
.r: mov  rax, [vx_g + rbx*8]
    call sub_puthex32
    mov  al, ' '
    call sub_putc
    inc  ebx
    cmp  ebx, 8
    jb   .r
    mov  rax, [rel gx_fl]
    call sub_puthex32
%ifdef GX_DBG
    lea  rsi, [rel gx_m_dbg]
    call sub_puts
    lea  rbx, [rel gx_dbga]
.dg:mov  rdx, [rbx]
    test rdx, rdx
    jz   .dge
    mov  rax, rdx
    call sub_puthex32
    mov  al, '='
    call sub_putc
    mov  r8d, 12
.dgb:mov  al, [TF_GRAM + rdx]
    call ff_hx2
    inc  rdx
    dec  r8d
    jnz  .dgb
    mov  al, ' '
    call sub_putc
    add  rbx, 8
    jmp  .dg
.dge:
    lea  rsi, [rel gx_m_wk]
    call sub_puts
    mov  rax, [rel gx_cr3]
    call sub_puthex32
    xor  ebx, ebx
.wk:mov  al, ' '
    call sub_putc
    mov  rax, [gx_wk + rbx*8]
    shr  rax, 32
    call sub_puthex32
    mov  rax, [gx_wk + rbx*8]
    call sub_puthex32
    inc  ebx
    cmp  ebx, 8
    jb   .wk
%endif
    lea  rsi, [rel gx_m_tr]
    call sub_puts
    mov  ebx, [rel gx_trn]               ; the last 24 steps, oldest first
    sub  ebx, 24
    mov  r8d, 24
.t: mov  ecx, ebx
    and  ecx, 63
    mov  rax, [gx_trc + rcx*8]
    shr  rax, 48
    call ff_hx2w
    mov  al, ':'
    call sub_putc
    mov  rax, [gx_trc + rcx*8]
    call sub_puthex32
    mov  al, '='
    call sub_putc
    mov  al, [gx_tro + rcx]
    call ff_hx2
    mov  al, ' '
    call sub_putc
    inc  ebx
    dec  r8d
    jnz  .t
    mov  al, 10
    call sub_putc
    ret
ff_hx2w:                                 ; ax → four hex digits
    push rax
    mov  al, ah
    call ff_hx2
    pop  rax
    jmp  ff_hx2

tf_m_gx:    db "[templeos] gateless: rfOS steps TempleOS's own instructions itself (no VT-x)",10,0
gx_m_stop:  db "[templeos] gateless: rfOS stepped ",0
gx_m_at:    db " of its instructions; it stopped at ",0
gx_m_ud:    db ": an instruction not given yet",0
gx_m_pa:    db ": a touch outside its RAM, physical ",0
gx_m_flt:   db ": faulting over and over",0
gx_m_dev:   db ": its devices could not answer",0
gx_m_empty: db ": it ran into empty memory (00 00)",0
gx_m_run:   db " (its turn ended; it goes on with the next one)",0
%ifdef GX_DBG
gx_m_dbg:   db 10,"  memory: ",0
gx_m_wk:    db 10,"  walk (cr3, then address/entry pairs): ",0
gx_dbga:    dq 0x7C00, 0x8000, 0x8400, 0x96637, 0x96688, 0x10000, 0x20000, 0
%endif
gx_m_tr:    db 10,"  its last steps: ",0
gx_m_regs:  db 10,"  eax ecx edx ebx esp ebp esi edi, flags: ",0
gx_m_bytes: db 10,"  bytes there: ",0
gx_m_mode:  db " CR0 ",0
gx_m_efer:  db " EFER ",0

; the face's record: in GX_AREA, out of low memory; gx_open clears it
absolute GX_AREA + 0x1000
gx_st0:
gx_rip:     resq 1
gx_ip0:     resq 1
gx_fl:      resq 1
gx_cr0:     resq 1
gx_cr2:     resq 1
gx_cr3:     resq 1
gx_cr4:     resq 1
gx_cr8:     resq 1
gx_efer:    resq 1
gx_sel:     resq 6
gx_base:    resq 6
gx_lim:     resq 6
gx_ar:      resq 6
gx_gdtb:    resq 1
gx_gdtl:    resq 1
gx_idtb:    resq 1
gx_idtl:    resq 1
gx_intr_st: resq 1
gx_ldtr:    resq 1
gx_trsel:   resq 1
gx_eoff:    resq 1
gx_tmp:     resq 1
gx_tmp2:    resq 1
gx_tmp3:    resq 1
gx_tgen:    resq 1
gx_cpl:     resq 1
gx_cph:     resq 1
gx_rsp0:    resq 1
gx_r12s:    resq 1
gx_r15s:    resd 1
gx_share:   resd 1
gx_shst:    resd 1
alignb 8
gx_dl:      resq 1                       ; this slice ends by this TSC count
gx_sxfl:    resq 1
gx_sxi:     resb 1
gx_sxh:     resb 1
gx_ripadj:  resq 1
gx_badpa:   resq 1
gx_pferr:   resq 1
gx_pte:     resq 1
gx_prw:     resb 1
gx_cctgt:   resq 1
gx_trn:     resd 1
gx_wkn:     resd 1
gx_count:   resq 1
gx_nf:      resd 1
gx_op:      resd 1
gx_op2:     resd 1
gx_nfault:  resd 1
gx_fvec:    resd 1
gx_fsig:    resq 1
gx_osz:     resb 1
gx_asz:     resb 1
gx_dsz:     resb 1
gx_sz:      resb 1
gx_m64:     resb 1
gx_seg:     resb 1
gx_rep:     resb 1
gx_rex:     resb 1
gx_lock:    resb 1
gx_mod:     resb 1
gx_reg:     resb 1
gx_rm:      resb 1
gx_rmlo:    resb 1
gx_eseg:    resb 1
gx_ripr:    resb 1
gx_ccn:     resb 1
gx_btop:    resb 1
gx_nflag:   resb 1
gx_shadow:  resb 1
gx_halt:    resb 1
gx_evnow:   resb 1
gx_stop:    resb 1
gx_pfault:  resb 1
gx_sxw:     resb 1                       ; bytes its memory operand has
gx_mrb:     resb 1
gx_st1:
section .bss
ld_on:      resb 1                       ; a face holds a real adapter (strands/lend.asm)
gx_on:      resb 1                       ; (in the payload's own cleared memory)
tf_gxreq:   resb 1
section .text
HIRES gx_dr, 8 * 8                       ; its DR0-DR7 (high bss)
