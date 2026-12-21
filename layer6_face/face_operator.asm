; ============================================================================
; face_operator.asm — Layer 6: the universal face operator, in x86-64 asm.
;
; A port of face_operator.c (kept beside this file as the spec), same order of
; work, same φ-hash, same checkpoint rule:
;
;   face_phi_hash  h = (h ^ c)·0x9E3779B97F4A7C15 + 1          (per byte)
;   face_realize   id = hash(name); lattice[i] = hi32((id^i)·K + 1), floor 0x100
;   face_genome    8 bases {A,C,G,T} from the surface hash, 2 bits each
;   face_settle    fold surface[0..63] into lattice_tick, one phi_lattice_tick,
;                  consensus → settle_lock; checkpoint on the UNLOCK→LOCK edge
;   face_checkpoint core / dna / combined hashes into a 4-entry ring
;   face_tick      step → observe → genome → settle
;
; Dialect callbacks use the C FaceBasis signatures (System V ABI), so a dialect
; written in C or in asm plugs in the same way:
;   init(self)  step(self, quanta)  observe(self, surface, cols, rows)
;   input(self, key)  coord(self)
; This file has no dialect content: no screen codes, no vectors, no guest.
; ============================================================================

; FACE_K: now [ph_k64], grown at boot (phyllotaxis/core.asm)
FACE_COLS_DEF   equ 40
FACE_ROWS_DEF   equ 25
FACE_SURF       equ FACE_COLS_DEF*FACE_ROWS_DEF   ; 1000
FACE_WINDOW     equ 64
FACE_RING       equ 4

; FaceNode layout (bytes)
FN_NAME         equ 0       ; q  → zero-terminated name
FN_ID           equ 8       ; q
FN_STATE        equ 16      ; d  0 INIT … 3 READY, 4 EXECUTED, 5 COMPLETED
FN_ACTIVE       equ 20      ; d
FN_COLS         equ 24      ; d
FN_ROWS         equ 28      ; d
FN_SELF         equ 32      ; q  dialect's private state
FN_INIT         equ 40      ; q  basis callbacks
FN_STEP         equ 48
FN_OBSERVE      equ 56
FN_INPUT        equ 64
FN_COORD        equ 72
FN_LOCK         equ 80      ; d  settle_lock
FN_CPCOUNT      equ 84      ; d  checkpoints made
FN_TICK         equ 88      ; q  lattice_tick
FN_GENOME       equ 96      ; 9 bytes (+pad)
FN_LATTICE      equ 112     ; 128 × u32
FN_CP           equ 624     ; 4 × {op_id, core, dna, combined} q
FN_SURFACE      equ 752     ; 1000 bytes
FN_SIZE         equ 1760

section .text

; ── face_phi_hash: rdi = name → rax ─────────────────────────────────────────
face_phi_hash:
    push rdx
    push rcx
    mov  rcx, [rel ph_k64]
    xor  eax, eax
    test rdi, rdi
    jz   .d
.l:
    movzx edx, byte [rdi]
    test edx, edx
    jz   .d
    xor  rax, rdx
    imul rax, rcx
    inc  rax
    inc  rdi
    jmp  .l
.d:
    pop  rcx
    pop  rdx
    ret

; face_fold: rax = start, rsi = bytes, ecx = count → rax folded (K in r8)
face_fold:
    push rdx
    push r8
    mov  r8, [rel ph_k64]
.l:
    test ecx, ecx
    jz   .d
    movzx edx, byte [rsi]
    xor  rax, rdx
    imul rax, r8
    inc  rax
    inc  rsi
    dec  ecx
    jmp  .l
.d:
    pop  r8
    pop  rdx
    ret

; ── face_realize: rdi = face ────────────────────────────────────────────────
face_realize:
    push rbx
    test rdi, rdi
    jz   .x
    mov  rbx, rdi
    mov  rdi, [rbx + FN_NAME]
    call face_phi_hash
    mov  [rbx + FN_ID], rax
    cmp  dword [rbx + FN_COLS], 0
    jne  .c
    mov  dword [rbx + FN_COLS], FACE_COLS_DEF
.c:
    cmp  dword [rbx + FN_ROWS], 0
    jne  .r
    mov  dword [rbx + FN_ROWS], FACE_ROWS_DEF
.r:
    lea  rdi, [rbx + FN_SURFACE]
    mov  ecx, FACE_SURF
    mov  al, ' '
    rep  stosb
    mov  dword [rbx + FN_LOCK], 0
    mov  dword [rbx + FN_CPCOUNT], 0
    mov  qword [rbx + FN_TICK], 0
    mov  qword [rbx + FN_GENOME], 0
    mov  byte  [rbx + FN_GENOME + 8], 0
    xor  ecx, ecx
    mov  r8, [rel ph_k64]
.seed:
    mov  rax, [rbx + FN_ID]
    xor  rax, rcx
    imul rax, r8
    inc  rax
    shr  rax, 32
    cmp  eax, 0x100
    jae  .ok
    mov  eax, 0x100                      ; GUZ floor on the seed too
.ok:
    mov  [rbx + FN_LATTICE + rcx*4], eax
    inc  ecx
    cmp  ecx, 128
    jb   .seed
    mov  rax, [rbx + FN_INIT]
    test rax, rax
    jz   .ni
    mov  rdi, [rbx + FN_SELF]
    call rax
.ni:
    mov  dword [rbx + FN_STATE], 3       ; READY
    mov  dword [rbx + FN_ACTIVE], 1
.x:
    pop  rbx
    ret

; ── face_genome: rdi = face ─────────────────────────────────────────────────
face_genome:
    push rbx
    mov  rbx, rdi
    mov  rax, [rbx + FN_ID]
    lea  rsi, [rbx + FN_SURFACE]
    mov  ecx, FACE_SURF
    call face_fold
    xor  ecx, ecx
    lea  rdx, [rel face_bases]
.g:
    mov  r8, rax
    shr  r8, cl
    shr  r8, cl                          ; >> 2i
    and  r8d, 3
    mov  r8b, [rdx + r8]
    mov  [rbx + FN_GENOME + rcx], r8b
    inc  ecx
    cmp  ecx, 8
    jb   .g
    mov  byte [rbx + FN_GENOME + 8], 0
    pop  rbx
    ret

; ── face_checkpoint: rdi = face ─────────────────────────────────────────────
face_checkpoint:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  rax, [rbx + FN_ID]
    lea  rsi, [rbx + FN_SURFACE]
    mov  ecx, FACE_SURF
    call face_fold
    mov  r12, rax                        ; core
    lea  rsi, [rbx + FN_GENOME]
    xor  ecx, ecx
.len:
    cmp  ecx, 8
    jae  .ld
    cmp  byte [rsi + rcx], 0
    je   .ld
    inc  ecx
    jmp  .len
.ld:
    mov  rax, [rbx + FN_ID]
    call face_fold
    mov  r13, rax                        ; dna
    mov  eax, [rbx + FN_CPCOUNT]
    mov  ecx, eax
    and  ecx, FACE_RING-1
    shl  ecx, 5
    lea  rdx, [rbx + FN_CP + rcx]
    mov  [rdx], rax                      ; op_id
    mov  [rdx + 8], r12
    mov  [rdx + 16], r13
    mov  rax, r12
    xor  rax, r13
    mov  rcx, [rel ph_k64]
    imul rax, rcx
    inc  rax
    mov  [rdx + 24], rax                 ; combined
    inc  dword [rbx + FN_CPCOUNT]
    pop  r13
    pop  r12
    pop  rbx
    ret

; ── face_settle: rdi = face ─────────────────────────────────────────────────
face_settle:
    push rbx
    push r12
    mov  rbx, rdi
    xor  eax, eax
    lea  rsi, [rbx + FN_SURFACE]
    mov  ecx, FACE_WINDOW
    call face_fold
    xor  [rbx + FN_TICK], rax            ; the guest's own Δ drives the tick
    lea  rdi, [rbx + FN_LATTICE]
    lea  rsi, [rbx + FN_TICK]
    call phi_lattice_tick                ; Ω(n+1) = T(Ω(n))
    mov  r12d, [rbx + FN_LOCK]
    lea  rdi, [rbx + FN_LATTICE]
    call phi_lattice_consensus
    mov  [rbx + FN_LOCK], eax
    test eax, eax
    jz   .x
    test r12d, r12d
    jnz  .x
    mov  rdi, rbx
    call face_checkpoint                 ; UNLOCK → LOCK edge
.x:
    pop  r12
    pop  rbx
    ret

; ── face_observe: rdi = face (observe → genome → settle) ────────────────────
face_tick_observe:
    push rbx
    mov  rbx, rdi
    cmp  dword [rbx + FN_ACTIVE], 0
    je   .x
    mov  rax, [rbx + FN_OBSERVE]
    test rax, rax
    jz   .no
    mov  rdi, [rbx + FN_SELF]
    lea  rsi, [rbx + FN_SURFACE]
    mov  edx, [rbx + FN_COLS]
    mov  ecx, [rbx + FN_ROWS]
    call rax
.no:
    mov  rdi, rbx
    call face_genome
    mov  rdi, rbx
    call face_settle
.x:
    pop  rbx
    ret

; ── face_tick_steps: rdi = face, esi = quanta ───────────────────────────────
face_tick_steps:
    push rbx
    mov  rbx, rdi
    cmp  dword [rbx + FN_ACTIVE], 0
    je   .x
    mov  rax, [rbx + FN_STEP]
    test rax, rax
    jz   .st
    mov  rdi, [rbx + FN_SELF]
    call rax
.st:
    cmp  dword [rbx + FN_STATE], 4
    jae  .x
    mov  dword [rbx + FN_STATE], 4       ; EXECUTED
.x:
    pop  rbx
    ret

; ── face_tick: rdi = face (step 200000 → observe → genome → settle) ─────────
face_tick:
    push rbx
    mov  rbx, rdi
    cmp  dword [rbx + FN_ACTIVE], 0
    je   .x
    mov  rax, [rbx + FN_STEP]
    test rax, rax
    jz   .ns
    mov  rdi, [rbx + FN_SELF]
    mov  esi, 200000
    call rax
.ns:
    mov  rax, [rbx + FN_OBSERVE]
    test rax, rax
    jz   .no
    mov  rdi, [rbx + FN_SELF]
    lea  rsi, [rbx + FN_SURFACE]
    mov  edx, [rbx + FN_COLS]
    mov  ecx, [rbx + FN_ROWS]
    call rax
.no:
    mov  rdi, rbx
    call face_genome
    mov  rdi, rbx
    call face_settle
    cmp  dword [rbx + FN_STATE], 4
    jae  .x
    mov  dword [rbx + FN_STATE], 4
.x:
    pop  rbx
    ret

; ── face_key: rdi = face, esi = key ─────────────────────────────────────────
face_key:
    cmp  dword [rdi + FN_ACTIVE], 0
    je   .x
    mov  rax, [rdi + FN_INPUT]
    test rax, rax
    jz   .x
    mov  rdi, [rdi + FN_SELF]
    jmp  rax
.x:
    ret

section .rodata
face_bases: db 'ACGT'
section .text
