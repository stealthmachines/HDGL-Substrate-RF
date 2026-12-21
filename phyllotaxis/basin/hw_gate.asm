; ════════════════════════════════════════════════════════════════════════════
; hw_gate.asm — all hardware is of the global lattice (bare metal only)
;
; Josef 2026-12-21: "hence why all hardware, unformatted disk space
; inexorably of the global lattice, unless claimed by user".
; Built from the graph-free fabric (hdgl_fabric_6.26, hdgl_fabric_compute:
; "The hardware is the seed. The field is the computation. The OS is the
; result."), Symbolic-Machine (Ω = (a,b) ≡ aφ + b, add only), forum 1039/17
; (one register, one axiom) and 876/9 (8 octaves × double strand).
;
; 1. One census at boot (hw_census): CPUID leaves 0/1/7, the BIOS memory
;    size, every PCI function's vendor:device on every bus, folded with the
;    single primitive phi_fold(x, gfp, seq) = x·PHI32 + gfp·FIB32 + seq·
;    SQRT_PHI32 (compute's .phi_fold, same constants) into genome_fp.
;    Ω starts as (genome_fp, 1).
; 2. Every hardware touch — port in/out, memory-mapped register load/store,
;    firmware disk call, CPUID, RDTSC — by this OS and by every face, is the
;    same single transform on Ω (hw_T):
;        (a, b) → (a + b + value + key, a)          add only (Ω·φ plus input)
;    Where it lands comes out of the pair: strand = direction (S+ out/store,
;    S− in/load), octave k = top 3 bits of (a + b), rung = the key. No device
;    table, no per-device node.
; 3. Claims: hardware is of the lattice unless a user claims it. A claimed
;    range answers only its claimant: the lattice's own touches of it are
;    refused (a read gives all ones, a write is dropped) until released.
;    `moire templeos live` claims the keyboard/mouse for TempleOS; Scroll
;    Lock releases them. `hw claim kbd` / `hw release kbd` by hand.
;
; Keys: port p → HWK_PORT|p; memory address → the address; firmware disk
; sector → HWK_DISK|LBA; CPUID leaf → HWK_CPUID|leaf; RDTSC → HWK_TSC.
;
; `hw` prints the census, Ω, where touches landed, refusals, claims and the
; stick's map (formatted parts claimed; the rest is unformatted = lattice).
; ════════════════════════════════════════════════════════════════════════════

HW_PHI32     equ 0x9E3779B9
HW_FIB32     equ 0x9E3779B1
HW_SQRTPHI32 equ 0x6D60F27A
HWK_PORT     equ 1 << 40
HWK_DISK     equ 2 << 40
HWK_CPUID    equ 3 << 40
HWK_TSC      equ 4 << 40
HW_NCLAIM    equ 8
HW_LATTICE   equ 0
HW_USER      equ 1                       ; a user's claim (by hand, `hw claim`)
HW_FACE      equ 2                       ; a face working for its user (live)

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

; ── the one transform ───────────────────────────────────────────────────────
; hw_T: r11 = key, r10 = value, r9b = strand (0 S− in, 1 S+ out).
; Refused (claimed by someone else): CF = 1. Keeps every register.
hw_T:
    push rax
    push rcx
    push rdx
    mov  ecx, [rel hw_nclaim]
    lea  rdx, [rel hw_claims]
.c: test ecx, ecx
    jz   .ok
    cmp  r11, [rdx]
    jb   .n
    cmp  r11, [rdx + 8]
    ja   .n
    mov  al, [rdx + 16]
    cmp  al, [rel hw_who]
    je   .ok
    inc  qword [rel hw_refused]
    pop  rdx
    pop  rcx
    pop  rax
    stc
    ret
.n: add  rdx, 32
    dec  ecx
    jmp  .c
.ok:
    cmp  byte [rel cr_woken], 0          ; other cores step Ω too: exchange
    jne  .mc
    mov  rax, [rel hw_a]                 ; (a, b) → (a + b + value + key, a)
    mov  rcx, [rel hw_b]
    mov  [rel hw_b], rax
    add  rax, rcx
    add  rax, r10
    add  rax, r11
    mov  [rel hw_a], rax
.land:
    add  rax, rcx                        ; octave k from the pair
    shr  rax, 61
    movzx edx, r9b
    shl  edx, 3
    add  eax, edx
    lea  rdx, [rel hw_land]
    inc  qword [rdx + rax*8]
    inc  qword [rel hw_touches]
    pop  rdx
    pop  rcx
    pop  rax
    clc
    ret
.mc:push rbx
    push rdi
    lea  rdi, [rel hw_a]
    mov  rax, [rdi]
    mov  rdx, [rdi + 8]
.mt:lea  rbx, [rax + rdx]                ; new a = a + b + value + key
    add  rbx, r10
    add  rbx, r11
    mov  rcx, rax                        ; new b = a
    lock cmpxchg16b [rdi]
    jnz  .mt
    mov  rax, rbx
    pop  rdi
    pop  rbx
    jmp  .land

; ── ports ───────────────────────────────────────────────────────────────────
%macro HW_INFN 2                         ; name suffix, register
hw_in_%1:
    pushfq
    push r9
    push r10
    push r11
    movzx r11d, dx
    bts  r11, 40
    xor  r9d, r9d
    xor  r10d, r10d
    call hw_T
    jc   .refused
    in   %1, dx
  %ifidni %1, al
    movzx r10d, al
  %elifidni %1, ax
    movzx r10d, ax
  %else
    mov  r10d, eax
  %endif
    lock add [rel hw_a], r10             ; what came in moves Ω too
    jmp  .x
.refused:
    mov  %1, -1
.x: pop  r11
    pop  r10
    pop  r9
    popfq
    ret
%endmacro
HW_INFN al, al
HW_INFN ax, ax
HW_INFN eax, eax

%macro HW_OUTFN 1
hw_out_%1:
    pushfq
    push r9
    push r10
    push r11
    movzx r11d, dx
    bts  r11, 40
    mov  r9d, 1
  %ifidni %1, al
    movzx r10d, al
  %elifidni %1, ax
    movzx r10d, ax
  %else
    mov  r10d, eax
  %endif
    call hw_T
    jc   .x
    out  dx, %1
.x: pop  r11
    pop  r10
    pop  r9
    popfq
    ret
%endmacro
HW_OUTFN al
HW_OUTFN ax
HW_OUTFN eax

; ── memory-mapped registers: r11 = address (→ value for loads), r10 = value ─
%macro HW_LDFN 1
hw_ld%1:
    pushfq
    push r9
    push r10
    xor  r9d, r9d
    xor  r10d, r10d
    call hw_T
    jc   .refused
  %if %1 == 64
    mov  r11, [r11]
  %elif %1 == 32
    mov  r11d, [r11]
  %elif %1 == 16
    movzx r11d, word [r11]
  %else
    movzx r11d, byte [r11]
  %endif
    lock add [rel hw_a], r11             ; what came in moves Ω too
    jmp  .x
.refused:
    mov  r11, -1
.x: pop  r10
    pop  r9
    popfq
    ret
%endmacro
HW_LDFN 8
HW_LDFN 16
HW_LDFN 32
HW_LDFN 64

%macro HW_STFN 1
hw_st%1:
    pushfq
    push r9
    mov  r9d, 1
    call hw_T
    jc   .x
  %if %1 == 64
    mov  [r11], r10
  %elif %1 == 32
    mov  [r11], r10d
  %elif %1 == 16
    mov  [r11], r10w
  %else
    mov  [r11], r10b
  %endif
.x: pop  r9
    popfq
    ret
%endmacro
HW_STFN 8
HW_STFN 16
HW_STFN 32
HW_STFN 64

; hw_disk: a firmware disk call is a touch too. eax = LBA, ecx = sectors,
; r9b = strand (0 read, 1 write). CF = 1 refused.
hw_disk:
    push r10
    push r11
    mov  r11d, eax
    mov  r10, HWK_DISK
    or   r11, r10
    mov  r10d, ecx
    call hw_T
    pop  r11
    pop  r10
    ret

; hw_cpuid: as cpuid (eax, ecx in → eax, ebx, ecx, edx), folded.
hw_cpuid:
    push r9
    push r10
    push r11
    mov  r11d, eax
    mov  r10, HWK_CPUID
    or   r11, r10
    cpuid
    mov  r10d, eax
    xor  r9d, r9d
    call hw_T
    pop  r11
    pop  r10
    pop  r9
    ret
; hw_rdtsc: as rdtsc (→ edx:eax), folded.
hw_rdtsc:
    push r9
    push r10
    push r11
    rdtsc
    mov  r10d, eax
    mov  r11, HWK_TSC
    xor  r9d, r9d
    call hw_T
    pop  r11
    pop  r10
    pop  r9
    ret

; ── the census: all hardware folded into genome_fp ──────────────────────────
; hw_fold: eax = x, ecx = seq → eax = x·PHI32 + gfp·FIB32 + seq·SQRT_PHI32
hw_fold:
    push rdx
    imul eax, eax, HW_PHI32
    mov  edx, [rel hw_gfp]
    imul edx, edx, HW_FIB32
    add  eax, edx
    imul ecx, ecx, HW_SQRTPHI32
    add  eax, ecx
    pop  rdx
    ret

hw_census:
    push rbx
    push rcx
    push rdx
    push rdi
    push r12
    mov  dword [rel hw_gfp], 0
    xor  eax, eax
    cpuid                                ; leaf 0: vendor
    xor  ebx, ecx
    xor  ebx, edx
    mov  eax, ebx
    mov  ecx, 0
    call hw_fold
    mov  [rel hw_gfp], eax
    mov  eax, 1                          ; leaf 1: family/model/features
    cpuid
    xor  eax, ebx
    xor  eax, edx
    mov  r12d, eax
    xor  eax, eax
    mov  ecx, r12d
    call hw_fold
    mov  [rel hw_gfp], eax
    mov  eax, 7                          ; leaf 7: extended features
    xor  ecx, ecx
    cpuid
    mov  r12d, ebx
    xor  eax, eax
    mov  ecx, r12d
    call hw_fold
    mov  [rel hw_gfp], eax
    movzx ecx, word [0x413]              ; BIOS base memory (KB)
    xor  eax, eax
    call hw_fold
    mov  [rel hw_gfp], eax
    xor  ebx, ebx                        ; every PCI function, every bus
    mov  dword [rel hw_npci], 0
.p: mov  eax, ebx
    xor  ecx, ecx
    call pci_rd32
    cmp  eax, 0xFFFFFFFF
    je   .pn
    test eax, eax
    jz   .pn
    mov  ecx, eax
    xor  eax, eax
    call hw_fold
    mov  [rel hw_gfp], eax
    inc  dword [rel hw_npci]
.pn:
    add  ebx, 0x100
    cmp  ebx, 256 << 16
    jb   .p
    mov  eax, [rel hw_gfp]
    mov  [rel hw_a], rax
    mov  qword [rel hw_b], 1
    pop  r12
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── claims ──────────────────────────────────────────────────────────────────
; hw_claim: rax = lo key, rdx = hi key, cl = owner, rsi = name (≤ 7 chars)
hw_claim:
    push rdi
    push rbx
    call hw_release                      ; one claim per name
    mov  ebx, [rel hw_nclaim]
    cmp  ebx, HW_NCLAIM
    jae  .x
    shl  ebx, 5
    lea  rdi, [rel hw_claims]
    add  rdi, rbx
    mov  [rdi], rax
    mov  [rdi + 8], rdx
    mov  [rdi + 16], cl
    mov  rbx, [rsi]
    mov  [rdi + 24], rbx
    inc  dword [rel hw_nclaim]
.x: pop  rbx
    pop  rdi
    ret
; hw_release: rsi = name. The range goes straight back to the lattice.
hw_release:
    push rax
    push rcx
    push rdi
    mov  rax, [rsi]
    xor  ecx, ecx
.l: cmp  ecx, [rel hw_nclaim]
    jae  .x
    mov  edi, ecx
    shl  edi, 5
    push rdx
    lea  rdx, [rel hw_claims]
    add  rdi, rdx
    pop  rdx
    cmp  rax, [rdi + 24]
    jne  .n
    dec  dword [rel hw_nclaim]           ; last entry into this slot
    push rsi
    mov  esi, [rel hw_nclaim]
    shl  esi, 5
    push rdx
    lea  rdx, [rel hw_claims]
    add  rsi, rdx
    pop  rdx
    push rcx
    mov  ecx, 4
.m: mov  rax, [rsi]
    mov  [rdi], rax
    add  rsi, 8
    add  rdi, 8
    loop .m
    pop  rcx
    pop  rsi
    jmp  .x
.n: inc  ecx
    jmp  .l
.x: pop  rdi
    pop  rcx
    pop  rax
    ret

; the keyboard controller's ports (data 0x60, status/command 0x64)
hw_claim_kbd:                            ; cl = owner
    push rax
    push rdx
    push rsi
    mov  rax, HWK_PORT | 0x60
    mov  rdx, HWK_PORT | 0x64
    lea  rsi, [rel hw_n_kbd]
    call hw_claim
    pop  rsi
    pop  rdx
    pop  rax
    ret
hw_release_kbd:
    push rsi
    lea  rsi, [rel hw_n_kbd]
    call hw_release
    pop  rsi
    ret

; ── `hw [claim kbd | release kbd]` ──────────────────────────────────────────
hw_cmd:
    push rbx
    push r12
    add  rsi, 2
.sk:
    cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sk
.w: cmp  dword [rsi], 'clai'
    jne  .r
    mov  cl, HW_USER
    call hw_claim_kbd
    lea  rsi, [rel hw_m_cl]
    call sub_puts
    jmp  .show
.r: cmp  dword [rsi], 'rele'
    jne  .show
    call hw_release_kbd
    lea  rsi, [rel hw_m_rl]
    call sub_puts
.show:
    lea  rsi, [rel hw_m0]
    call sub_puts
    mov  eax, [rel hw_gfp]
    call sub_puthex32
    lea  rsi, [rel hw_m0b]
    call sub_puts
    mov  eax, [rel hw_npci]
    call sub_putdec
    lea  rsi, [rel hw_m1]
    call sub_puts
    mov  rax, [rel hw_a]
    call sub_puthex64
    lea  rsi, [rel hw_m1b]
    call sub_puts
    mov  rax, [rel hw_b]
    call sub_puthex64
    lea  rsi, [rel hw_m2]
    call sub_puts
    mov  rax, [rel hw_touches]
    call sub_putdec
    lea  rsi, [rel hw_m2b]
    call sub_puts
    mov  rax, [rel hw_refused]
    call sub_putdec
    xor  r12d, r12d                      ; strands S− then S+, octaves 0..7
.st:
    lea  rsi, [rel hw_m3m]
    test r12d, r12d
    jz   .sp
    lea  rsi, [rel hw_m3p]
.sp:
    call sub_puts
    xor  ebx, ebx
.oc:
    mov  eax, r12d
    shl  eax, 3
    add  eax, ebx
    lea  rdx, [rel hw_land]
    mov  rax, [rdx + rax*8]
    call sub_putdec
    mov  al, ' '
    call sub_putc
    inc  ebx
    cmp  ebx, 8
    jb   .oc
    inc  r12d
    cmp  r12d, 2
    jb   .st
    lea  rsi, [rel hw_m4]
    call sub_puts
    xor  ebx, ebx
.cl:
    cmp  ebx, [rel hw_nclaim]
    jae  .cd
    mov  eax, ebx
    shl  eax, 5
    lea  rdx, [rel hw_claims]
    add  rdx, rax
    mov  al, ' '
    call sub_putc
    lea  rsi, [rdx + 24]
    call sub_puts
    mov  al, '('
    call sub_putc
    lea  rsi, [rel hw_m_user]
    cmp  byte [rdx + 16], HW_FACE
    jne  .cu
    lea  rsi, [rel hw_m_face]
.cu:
    call sub_puts
    mov  al, ')'
    call sub_putc
    inc  ebx
    jmp  .cl
.cd:
    test ebx, ebx
    jnz  .cn
    lea  rsi, [rel hw_m4n]
    call sub_puts
.cn:
    lea  rsi, [rel hw_m5]
    call sub_puts
    pop  r12
    pop  rbx
    ret

hw_n_kbd:   db "kbd",0,0,0,0,0
hw_m_cl:    db "[hw] keyboard controller claimed by you (the lattice no longer touches it)",10,0
hw_m_rl:    db "[hw] keyboard controller released: of the lattice again",10,0
hw_m0:      db "[hw] all hardware, unformatted disk space of the global lattice unless claimed",10
            db "  census genome_fp ",0
hw_m0b:     db " (CPUID 0/1/7, BIOS memory, PCI functions: ",0
hw_m1:      db ")",10,"  Omega a ",0
hw_m1b:     db "  b ",0
hw_m2:      db 10,"  touches ",0
hw_m2b:     db ", refused (claimed) ",0
hw_m3m:     db 10,"  landed S- (in)  octaves 0-7: ",0
hw_m3p:     db 10,"  landed S+ (out) octaves 0-7: ",0
hw_m4:      db 10,"  claims:",0
hw_m4n:     db " none",0
hw_m_user:  db "user",0
hw_m_face:  db "face, for its user",0
hw_m5:      db 10,"  stick: image 0-2047, store module 2048-4095, sandbox store 4096-77831,"
            db " TempleOS ISO from 81920; the rest is unformatted, of the lattice",10,0

section .bss
alignb 16                                ; Ω is one 16-byte pair (cores step it)
hw_a:       resq 1
hw_b:       resq 1
hw_touches: resq 1
hw_refused: resq 1
hw_land:    resq 16
hw_claims:  resb 32 * HW_NCLAIM
hw_nclaim:  resd 1
hw_gfp:     resd 1
hw_npci:    resd 1
hw_who:     resb 1
section .text
