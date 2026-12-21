; ════════════════════════════════════════════════════════════════════════════
; omega_genome.asm — the Omega graph read as the genome (HDGL-fabric way)
;
; HDGL-fabric hdgl_genome_fabric.c: "The Omega graph IS the genome. Every
; parameter derives from it."  Each node of the graph is one base:
;     CPU, RUNTIME          → A   (energetic / executing)
;     MEM                   → C   (structural)
;     IO                    → G   (bridging)
;     COMPILER, STORAGE     → T   (templating / stable)
;     PCI, type 9           → (identity ^ identity>>16) & 3
;     anything else (ROOT)  → C
; The sequence is the graph's nodes in slot order (0..63 at 0x200000, 128 B
; each; a slot is a node when it is slot 0 or has an identity or a type).
; genome hash = djb2 over the bases, exactly as fabric's compute_genome_stats;
; genome_fp = its low 32 bits, which seeds the layer-5 basin (pp_run) so the
; machine's own hardware graph drives the lattice.  NODE 48 (the boot disk,
; STORAGE) is a T in this sequence like any other node.
;
; `genome omega` prints the sequence, base counts, the hash and settles the basin
;          from it.  Bare metal only (the hosted build has no graph).
; ════════════════════════════════════════════════════════════════════════════

OG_BASE     equ 0x200000
OG_SLOTS    equ 64

; og_build: fills og_seq/og_n/og_cnt/og_hash/og_live. Keeps every register
; but rax.
og_build:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    xor  eax, eax
    mov  [rel og_n], eax
    mov  [rel og_live], eax
    mov  [rel og_cnt], rax
    mov  qword [rel og_hash], 5381
    xor  ecx, ecx                        ; slot
.slot:
    mov  rsi, rcx
    shl  rsi, 7
    add  rsi, OG_BASE
    test ecx, ecx
    jz   .node
    cmp  qword [rsi + 0], 0
    jne  .node
    cmp  word [rsi + 8], 0
    je   .next
.node:
    movzx eax, word [rsi + 8]
    mov  rdx, [rsi + 0]
    cmp  eax, 1
    je   .a
    cmp  eax, 5
    je   .a
    cmp  eax, 2
    je   .c
    cmp  eax, 3
    je   .g
    cmp  eax, 4
    je   .t
    cmp  eax, 10
    je   .t
    cmp  eax, 8
    je   .id
    cmp  eax, 9
    je   .id
.c: mov  ebx, 1
    jmp  .put
.a: xor  ebx, ebx
    jmp  .put
.g: mov  ebx, 2
    jmp  .put
.t: mov  ebx, 3
    jmp  .put
.id:
    mov  rbx, rdx
    shr  rbx, 16
    xor  rbx, rdx
    and  ebx, 3
.put:
    mov  edi, [rel og_n]
    lea  rax, [rel og_seq]
    mov  [rax + rdi], bl
    inc  dword [rel og_n]
    lea  rax, [rel og_cnt]
    inc  word [rax + rbx*2]
    mov  rax, [rel og_hash]              ; djb2: h = h*33 + base
    mov  rdx, rax
    shl  rax, 5
    add  rax, rdx
    add  rax, rbx
    mov  [rel og_hash], rax
    cmp  qword [rsi + 16], 2             ; CONFIGURED or later: a live cell
    jb   .next
    inc  dword [rel og_live]
.next:
    inc  ecx
    cmp  ecx, OG_SLOTS
    jb   .slot
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

og_cmd:
    push rbx
    push r12
    call og_build
    lea  rsi, [rel og_m0]
    call sub_puts
    mov  eax, [rel og_n]
    call sub_putdec
    lea  rsi, [rel og_m1]
    call sub_puts
    xor  ebx, ebx
.pr:
    cmp  ebx, [rel og_n]
    jae  .pd
    lea  rax, [rel og_seq]
    movzx eax, byte [rax + rbx]
    lea  rdx, [rel og_acgt]
    mov  al, [rdx + rax]
    call sub_putc
    inc  ebx
    jmp  .pr
.pd:
    lea  rsi, [rel og_m2]
    call sub_puts
    xor  ebx, ebx
.cn:
    lea  rdx, [rel og_acgt]
    mov  al, [rdx + rbx]
    call sub_putc
    mov  al, ' '
    call sub_putc
    lea  rax, [rel og_cnt]
    movzx eax, word [rax + rbx*2]
    call sub_putdec
    mov  al, ' '
    call sub_putc
    inc  ebx
    cmp  ebx, 4
    jb   .cn
    lea  rsi, [rel og_m3]
    call sub_puts
    mov  eax, [rel og_live]
    call sub_putdec
    lea  rsi, [rel og_m4]
    call sub_puts
    mov  rax, [rel og_hash]
    shr  rax, 32
    call sub_puthex32
    lea  rsi, [rel og_m5]
    call sub_puts
    mov  eax, [rel og_hash]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    mov  r12d, [rel og_hash]             ; genome_fp = low 32 of the hash
    lea  rsi, [rel fs_g0]
    call sub_puts
    mov  eax, r12d
    call sub_puthex32
    lea  rsi, [rel fs_g0b]
    call sub_puts
    mov  edi, r12d
    xor  esi, esi
    mov  edx, 200
    mov  ecx, 200
    call pp_run
    call fs_genome_print
    pop  r12
    pop  rbx
    ret

og_acgt:    db "ACGT"
og_m0:      db "[omega] the graph read as the genome (HDGL-fabric): ",0
og_m1:      db " nodes",10,"  ",0
og_m2:      db 10,"  ",0
og_m3:      db " | live cells ",0
og_m4:      db 10,"  genome hash (djb2) ",0
og_m5:      db " ",0

section .bss
og_seq:     resb OG_SLOTS
og_n:       resd 1
og_live:    resd 1
og_cnt:     resq 1
og_hash:    resq 1
section .text
