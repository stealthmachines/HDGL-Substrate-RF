; ════════════════════════════════════════════════════════════════════════════
; cores.asm — every core a host of the lattice's rooms (Frontierland realms)
;
; Josef: "How close are we to passing all cores to the global substrate,
; abstracted of course?"; "Private mutable faces take up an address in this
; digital "world", MUD". Frontierland's realms (frontierland5,
; browser_gateway.py): a room's keeper is derived, never configured —
; owner = active_hosts_sorted[(x + y·W) mod n] — hosts are alive by their
; heartbeat, any join or leave recomputes the owners and each hand-over is
; logged as a migration {room, from, to, tick}. Players host while they play.
;
; Here: the rooms are the lattice's 64 cells, 8 octaves × 8 strands (876/9),
; each one an Ω pair (a,b) stepped add-only, (a,b) → (a+b, a). The hosts are
; the machine's cores. Core 0 keeps the console and the hardware gate (the
; player at the keyboard); every other core, woken by INIT-SIPI-SIPI, comes
; up in long mode on the same page tables, beats its heart and steps the
; rooms it owns, forever. Nothing is scheduled: ownership falls out of who
; is alive. With no other core alive, core 0 holds every room.
;
;   cores        wake the cores (first time), recompute owners, list hosts,
;                rooms, steps, the last hand-overs
; The census reads the ACPI MADT for how many cores the firmware lists.
; Other cores touch no hardware: the one gate stays one transform.
; ════════════════════════════════════════════════════════════════════════════

CR_TRAMP    equ 0x5000                   ; real-mode start page (SIPI vector 5)
CR_STACKS   equ 0x36800000               ; 16 KB per core
CR_MAX      equ 64
CR_ROOMS    equ 64
CR_LAPIC    equ 0xFEE00000

section .text

; ── census: the cores the firmware lists (ACPI MADT) ────────────────────────
cr_madt:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  dword [rel cr_listed], 0
    movzx esi, word [0x40E]              ; EBDA first KB, then E0000-FFFFF
    shl  esi, 4
    mov  ecx, 1024 / 16
    call .scan
    jnc  .rsdp
    mov  esi, 0xE0000
    mov  ecx, 0x20000 / 16
    call .scan
    jc   .x
.rsdp:
    mov  esi, [rsi + 16]                 ; RSDT
    mov  eax, esi
    call au_map_mmio
    cmp  dword [rsi], 'RSDT'
    jne  .x
    mov  ecx, [rsi + 4]
    sub  ecx, 36
    shr  ecx, 2
    lea  rbx, [rsi + 36]
.t: test ecx, ecx
    jz   .x
    mov  edi, [rbx]
    mov  eax, edi
    call au_map_mmio
    cmp  dword [rdi], 'APIC'
    je   .madt
    add  rbx, 4
    dec  ecx
    jmp  .t
.madt:
    mov  ecx, [rdi + 4]
    lea  rdx, [rdi + rcx]                ; end
    add  rdi, 44
.e: cmp  rdi, rdx
    jae  .x
    movzx eax, byte [rdi + 1]
    test eax, eax
    jz   .x
    cmp  byte [rdi], 0                   ; processor local APIC
    jne  .n
    test byte [rdi + 4], 1               ; enabled
    jz   .n
    inc  dword [rel cr_listed]
.n: add  rdi, rax
    jmp  .e
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
.scan:                                   ; esi, ecx paragraphs → CF = 0, rsi found
    mov  rax, 'RSD PTR '
.s: cmp  [rsi], rax
    je   .f
    add  esi, 16
    loop .s
    stc
    ret
.f: clc
    ret

; ── waking the cores ────────────────────────────────────────────────────────
; cr_lapic_w: ecx = register offset, eax = value (through the gate)
cr_lapic_w:
    push rdx
    mov  edx, CR_LAPIC
    add  edx, ecx
    HWST 32, [rdx], eax
    pop  rdx
    ret

cr_wake:
    push rbx
    push rcx
    push rsi
    push rdi
    cmp  byte [rel cr_woken], 0
    jne  .x
    mov  byte [rel cr_woken], 1
    mov  eax, CR_LAPIC
    call au_map_mmio
    mov  edx, CR_LAPIC + 0x20            ; this core's APIC id
    HWLD 32, eax, [rdx]
    shr  eax, 24
    mov  [rel cr_apic], al               ; host 0
    ; the start page: real mode → long mode on our page tables → cr_ap
    lea  rsi, [rel cr_tramp]
    mov  edi, CR_TRAMP
    mov  ecx, cr_tramp_end - cr_tramp
    rep  movsb
    lea  rax, [rel cr_ap]
    mov  [CR_TRAMP + (ct_entry - cr_tramp)], rax
    mov  dword [CR_TRAMP + (ct_count - cr_tramp)], 0
    mov  dword [rel cr_n], 1
    ; INIT to all but this core, then the start-up twice
    mov  ecx, 0x310
    xor  eax, eax
    call cr_lapic_w
    mov  ecx, 0x300
    mov  eax, 0x000C4500
    call cr_lapic_w
    mov  ecx, 10
    call xh_delay_ms
    mov  ebx, 2
.sipi:
    mov  ecx, 0x300
    mov  eax, 0x000C4600 | (CR_TRAMP >> 12)
    call cr_lapic_w
    mov  ecx, 1
    call xh_delay_ms
    dec  ebx
    jnz  .sipi
    mov  ecx, 100                        ; let them arrive
    call xh_delay_ms
    mov  eax, [CR_TRAMP + (ct_count - cr_tramp)]
    inc  eax
    cmp  eax, CR_MAX
    jbe  .c
    mov  eax, CR_MAX
.c: mov  [rel cr_n], eax
.x: pop  rdi
    pop  rsi
    pop  rcx
    pop  rbx
    ret

; cr_ap: every other core lands here (64-bit, rbx = its host number ≥ 1)
cr_ap:
    mov  eax, 1
    cpuid
    shr  ebx, 24                         ; its APIC id
    mov  ecx, [CR_TRAMP + (ct_me - cr_tramp)]
    lea  rdx, [rel cr_apics]
    mov  [rdx + rcx], bl
    lea  rbx, [rel cr_hb]
    lea  rbx, [rbx + rcx*8]              ; my heartbeat
    lea  r12, [rel cr_owner]
    lea  r13, [rel cr_a]
    lea  r14, [rel cr_b]
    lea  r15, [rel cr_steps]
    mov  rbp, rcx                        ; me
    mov  byte [CR_TRAMP + (ct_lock - cr_tramp)], 0   ; the next core may start
.l: inc  qword [rbx]                     ; alive
    xor  ecx, ecx
.r: cmp  [r12 + rcx], bpl                ; my rooms: (a,b) → (a+b, a)
    jne  .nr
    mov  rax, [r13 + rcx*8]
    mov  rdx, [r14 + rcx*8]
    mov  [r14 + rcx*8], rax
    add  rax, rdx
    mov  [r13 + rcx*8], rax
    inc  qword [r15 + rbp*8]
.nr:inc  ecx
    cmp  ecx, CR_ROOMS
    jb   .r
    pause
    jmp  .l

; ── the realm: owners from the live hosts, hand-overs logged ────────────────
cr_realm:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    ; live hosts: core 0 always; others when their heart moved since last look
    lea  rsi, [rel cr_hb]
    lea  rdi, [rel cr_seen]
    lea  rdx, [rel cr_live]
    mov  byte [rdx], 0
    mov  dword [rel cr_nlive], 1
    mov  ecx, 1
.h: cmp  ecx, [rel cr_n]
    jae  .own
    mov  rax, [rsi + rcx*8]
    cmp  rax, [rdi + rcx*8]
    mov  [rdi + rcx*8], rax
    je   .dead
    mov  eax, [rel cr_nlive]
    mov  [rdx + rax], cl
    inc  dword [rel cr_nlive]
.dead:
    inc  ecx
    jmp  .h
.own:
    ; hosts sorted = core 0 first, then the others in waking order. With
    ; others alive, core 0 (the console) keeps no rooms of its own.
    mov  ebx, [rel cr_nlive]
    xor  edi, edi                        ; first host that keeps rooms
    cmp  ebx, 1
    je   .o0
    mov  edi, 1
    dec  ebx
.o0:xor  ecx, ecx
.o: cmp  ecx, CR_ROOMS
    jae  .x
    mov  eax, ecx                        ; (x + y·8) mod n
    xor  edx, edx
    div  ebx
    add  edx, edi
    lea  rsi, [rel cr_live]
    movzx eax, byte [rsi + rdx]          ; the host
    lea  rsi, [rel cr_owner]
    movzx edx, byte [rsi + rcx]
    cmp  edx, eax
    je   .same
    cmp  byte [rel cr_init], 0
    je   .set
    push rax                             ; a hand-over: logged
    mov  edx, [rel cr_mig_i]
    and  edx, 15
    lea  rsi, [rel cr_mig]
    lea  rsi, [rsi + rdx*4]
    mov  [rsi], cl                       ; room
    movzx eax, byte [cr_owner + rcx]
    mov  [rsi + 1], al                   ; from
    pop  rax
    mov  [rsi + 2], al                   ; to
    inc  dword [rel cr_mig_i]
.set:
    lea  rsi, [rel cr_owner]
    mov  [rsi + rcx], al
.same:
    inc  ecx
    jmp  .o
.x: mov  byte [rel cr_init], 1
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; cr_step0: core 0 steps the rooms it holds (when no other core is alive)
cr_step0:
    xor  ecx, ecx
.r: cmp  byte [cr_owner + rcx], 0
    jne  .n
    mov  rax, [cr_a + rcx*8]
    mov  rdx, [cr_b + rcx*8]
    mov  [cr_b + rcx*8], rax
    add  rax, rdx
    mov  [cr_a + rcx*8], rax
    inc  qword [rel cr_steps]
.n: inc  ecx
    cmp  ecx, CR_ROOMS
    jb   .r
    ret

; ── `cores` ─────────────────────────────────────────────────────────────────
cr_cmd:
    push rbx
    push r12
    cmp  byte [rel cr_init], 0           ; rooms seeded from the census once
    jne  .w
    mov  eax, [rel hw_gfp]
    xor  ecx, ecx
.sd:mov  [cr_a + rcx*8], rax
    mov  qword [cr_b + rcx*8], 1
    mov  edx, 0x9E3779B9
    add  rax, rdx
    inc  ecx
    cmp  ecx, CR_ROOMS
    jb   .sd
.w: call cr_madt
    call cr_wake
    call cr_realm
    mov  ecx, 4                          ; a moment for hearts to beat, look again
    call xh_delay_ms
    call cr_realm
    call cr_step0
    lea  rsi, [rel cr_m0]
    call sub_puts
    mov  eax, [rel cr_n]
    call sub_putdec
    lea  rsi, [rel cr_m0b]
    call sub_puts
    mov  eax, [rel cr_listed]
    call sub_putdec
    lea  rsi, [rel cr_m0c]
    call sub_puts
    mov  eax, [rel cr_nlive]
    call sub_putdec
    lea  rsi, [rel cr_m0d]
    call sub_puts
    xor  r12d, r12d                      ; each host
.hl:cmp  r12d, [rel cr_n]
    jae  .mg
    lea  rsi, [rel cr_m1]
    call sub_puts
    mov  eax, r12d
    call sub_putdec
    lea  rsi, [rel cr_m1b]
    call sub_puts
    movzx eax, byte [rel cr_apic]
    test r12d, r12d
    jz   .ap
    lea  rdx, [rel cr_apics]
    movzx eax, byte [rdx + r12]
.ap:call sub_putdec
    lea  rsi, [rel cr_m1c]
    call sub_puts
    xor  ebx, ebx                        ; rooms held
    xor  ecx, ecx
.rc:cmp  [cr_owner + rcx], r12b
    jne  .rn
    inc  ebx
.rn:inc  ecx
    cmp  ecx, CR_ROOMS
    jb   .rc
    mov  eax, ebx
    call sub_putdec
    lea  rsi, [rel cr_m1d]
    call sub_puts
    lea  rdx, [rel cr_steps]
    mov  rax, [rdx + r12*8]
    call sub_putdec
    lea  rsi, [rel cr_m1e]
    test r12d, r12d
    jnz  .p
    lea  rsi, [rel cr_m1f]
.p: call sub_puts
    inc  r12d
    jmp  .hl
.mg:lea  rsi, [rel cr_m2]
    call sub_puts
    mov  eax, [rel cr_mig_i]
    call sub_putdec
    lea  rsi, [rel cr_m2b]
    call sub_puts
    mov  rax, [rel cr_a]                 ; room 0 as a sample of the realm
    call sub_puthex64
    mov  al, 10
    call sub_putc
    pop  r12
    pop  rbx
    ret

; ── the start page (copied to CR_TRAMP; runs at 0000:5000) ──────────────────
cr_tramp:
bits 16
    cli
    xor  ax, ax
    mov  ds, ax
.lk:mov  al, 1                           ; one core at a time on the start page
    xchg al, [CR_TRAMP + (ct_lock - cr_tramp)]
    test al, al
    jnz  .lk
    lgdt [CR_TRAMP + (ct_gdtr - cr_tramp)]
    mov  eax, cr0
    or   eax, 1
    mov  cr0, eax
    jmp  dword 0x18:(CR_TRAMP + (ct_pm - cr_tramp))
bits 32
ct_pm:
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  eax, cr4
    or   eax, 0x620                      ; PAE, SSE state
    mov  cr4, eax
    mov  eax, 0x1000                     ; the same page tables
    mov  cr3, eax
    mov  ecx, 0xC0000080
    rdmsr
    or   eax, 0x100
    wrmsr
    mov  eax, cr0
    or   eax, 0x80000001
    and  eax, ~0x60000000                ; caches on
    mov  cr0, eax
    jmp  0x08:(CR_TRAMP + (ct_lm - cr_tramp))
bits 64
ct_lm:
    mov  ax, 0x10
    mov  ds, ax
    mov  es, ax
    mov  ss, ax
    mov  eax, [CR_TRAMP + (ct_count - cr_tramp)]
    inc  eax                             ; host number (1, 2, …)
    mov  [CR_TRAMP + (ct_count - cr_tramp)], eax
    mov  [CR_TRAMP + (ct_me - cr_tramp)], eax
    cmp  eax, CR_MAX - 1
    ja   .park
    mov  esp, eax
    inc  esp
    shl  esp, 14
    add  esp, CR_STACKS
    mov  rax, [CR_TRAMP + (ct_entry - cr_tramp)]
    jmp  rax                             ; cr_ap releases the lock
.park:
    mov  byte [CR_TRAMP + (ct_lock - cr_tramp)], 0
.h: cli
    hlt
    jmp  .h
align 8
ct_gdt:
    dq 0
    dq 0x00AF9A000000FFFF                ; 0x08 64-bit code
    dq 0x00CF92000000FFFF                ; 0x10 data
    dq 0x00CF9A000000FFFF                ; 0x18 32-bit code
ct_gdtr:
    dw 4*8 - 1
    dd CR_TRAMP + (ct_gdt - cr_tramp)
align 8
ct_entry: dq 0
ct_count: dd 0
ct_me:    dd 0
ct_lock:  db 0
cr_tramp_end:

section .rodata
cr_m0:   db "[cores] ",0
cr_m0b:  db " awake (the firmware lists ",0
cr_m0c:  db "), ",0
cr_m0d:  db " hosting the lattice's 64 rooms (8 octaves x 8 strands); owner = live hosts[room mod n], hand-overs logged",10,0
cr_m1:   db "  host ",0
cr_m1b:  db " (APIC ",0
cr_m1c:  db "): ",0
cr_m1d:  db " rooms, ",0
cr_m1e:  db " steps",10,0
cr_m1f:  db " steps (also keeps the console and the hardware gate)",10,0
cr_m2:   db "  hand-overs so far ",0
cr_m2b:  db ", room 0 Omega a = ",0

section .bss
alignb 8
cr_hb:     resq CR_MAX                   ; heartbeats
cr_seen:   resq CR_MAX
cr_steps:  resq CR_MAX
cr_a:      resq CR_ROOMS
cr_b:      resq CR_ROOMS
cr_n:      resd 1
cr_nlive:  resd 1
cr_listed: resd 1
cr_mig_i:  resd 1
cr_mig:    resd 16
cr_owner:  resb CR_ROOMS
cr_live:   resb CR_MAX
cr_apics:  resb CR_MAX
cr_apic:   resb 1
cr_woken:  resb 1
cr_init:   resb 1

section .text
