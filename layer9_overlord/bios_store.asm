; ============================================================================
; bios_store.asm — the boot disk as an Omega node (HDGL-fabric class STORAGE)
;
; Nothing in this OS reads or writes the disk by itself any more: the
; HDGL-SQL store, the TempleOS ISO node and the inner OS's image all go
; through one node of the runtime's Omega graph (0x200000, router64 /
; HDGL-fabric layout, 128 bytes a node):
;
;   NODE(48) = 0x201800   identity 48   type 10 STORAGE   subtype = backend
;   state 3 READY   parent = IO node (3)   data0 = the machine's drive number
;
; As HDGL-fabric does it (SUITE.hdgl, hdgl_complete.hdgl's store glyph):
; a request is a TRANSFORM applied to the node, Omega_n+1 = T(Omega_n).
; The user writes the request into the node (+80 LBA, +88 sectors ≤ 512,
; +96 buffer), sets +56 transform = T_STORE_READ_FRAME or
; T_STORE_WRITE_FRAME and state 1 (REQUEST), and steps the node (om_step).
; The node's backend (subtype) carries it out: state 4 EXECUTED, +104 the
; result (0 ok), then the node rests at 3 READY. Nobody calls a driver.
;
; Backend today: subtype 2 = the firmware's disk service (INT 13h AH=42h /
; 43h, through the hatch's long→real→long thunk), which reaches whatever the
; machine booted from: USB stick, SATA, IDE. A later backend (our own xHCI
; mass-storage, AHCI) only fills the same three slots; no user changes.
;
; The store module's vector (0xEFF000: send, read, write, flush; cl = count)
; is pointed at small adapters onto the node.
; ============================================================================

BS_MOD      equ 0xF00000                 ; where the store module runs
BS_VEC      equ 0xEFF000
OM_STORE    equ 0x200000 + 48 * 128      ; NODE(48): the boot disk
OM_T_STORAGE equ 10
T_STORE_READ_FRAME  equ 0x000A0001
T_STORE_WRITE_FRAME equ 0x000A0002

section .text

; bs_init: at boot. The node goes into the graph; `sql` goes through it.
bs_init:
    mov  rdi, OM_STORE
    xor  eax, eax
    mov  ecx, 16
    rep  stosq
    mov  rdi, OM_STORE
    mov  qword [rdi + 0], 48
    mov  word  [rdi + 8], OM_T_STORAGE
    mov  word  [rdi + 10], 2             ; backend: firmware disk service
    mov  qword [rdi + 16], 3             ; READY
    mov  qword [rdi + 32], 0x200180      ; parent: IO
    movzx eax, byte [0x7FD7]
    mov  [rdi + 72], rax                 ; data0: drive
    mov  rdx, 0x200180                   ; into IO's child chain, as router64
    mov  rax, [rdx + 40]                 ;   links its PCI nodes
    test rax, rax
    jnz  .sib
    mov  [rdx + 40], rdi
    jmp  .linked
.sib:
    cmp  rax, rdi                        ; already there (bs_init twice)
    je   .linked
    cmp  qword [rax + 48], 0
    je   .end
    mov  rax, [rax + 48]
    jmp  .sib
.end:
    mov  [rax + 48], rdi
.linked:
    mov  rax, [rel sub_sqlcall]
    mov  [rel bs_rt], rax
    lea  rax, [rel bs_sql]
    mov  [rel sub_sqlcall], rax
    ret

; om_read / om_write: a request put into NODE 48 and the node stepped.
; eax = LBA, ecx = sectors, rdi (read) / rsi (write) = buffer → eax = 0 ok
om_read:
    mov  [OM_STORE + 96], rdi
    mov  qword [OM_STORE + 56], T_STORE_READ_FRAME
    jmp  om_req
om_write:
    mov  [OM_STORE + 96], rsi
    mov  qword [OM_STORE + 56], T_STORE_WRITE_FRAME
om_req:
    mov  [OM_STORE + 80], eax
    mov  dword [OM_STORE + 84], 0
    mov  [OM_STORE + 88], ecx
    mov  dword [OM_STORE + 92], 0
    mov  qword [OM_STORE + 16], 1        ; REQUEST
    push rdi
    mov  rdi, OM_STORE
    call om_step
    pop  rdi
    mov  rax, [OM_STORE + 104]
    ret

; om_step: rdi = a STORAGE node in state REQUEST → its transform, by its
; backend (subtype 2 = firmware disk service); EXECUTED, then READY.
om_step:
    cmp  qword [rdi + 16], 1
    jne  .x
    push rcx
    push rsi
    push rdi
    mov  eax, [rdi + 80]
    mov  ecx, [rdi + 88]
    mov  rsi, [rdi + 96]
    cmp  qword [rdi + 56], T_STORE_WRITE_FRAME
    je   .w
    mov  rdi, rsi
    call bs_read
    jmp  .d
.w: call bs_write
.d: pop  rdi
    pop  rsi
    pop  rcx
    mov  [rdi + 104], rax
    mov  qword [rdi + 16], 4             ; EXECUTED
    mov  qword [rdi + 16], 3             ; at rest: READY
.x: ret

; bs_sql: rsi = "sql …" line. The module is read through the node once,
; its vector pointed at the node, then it runs the line.
bs_sql:
    cmp  byte [rel bs_on], 0
    jne  .go
    cmp  qword [BS_VEC], 0               ; the console: the payload's sink
    jne  .vs
    lea  rax, [rel rf_sink]
    mov  [BS_VEC], rax
.vs:lea  rax, [rel sv_read]
    mov  [BS_VEC + 8], rax
    lea  rax, [rel sv_write]
    mov  [BS_VEC + 16], rax
    lea  rax, [rel bs_flush]
    mov  [BS_VEC + 24], rax
    push rsi
    mov  eax, 2048                       ; the module: first sector holds its length
    mov  ecx, 1
    mov  rdi, BS_MOD
    call om_read
    cmp  dword [BS_MOD], 'HSQL'
    jne  .miss
    mov  ecx, [BS_MOD + 4]
    dec  ecx
    jz   .ld
    cmp  ecx, 512
    jbe  .n
    mov  ecx, 512
.n: mov  eax, 2049
    mov  rdi, BS_MOD + 512
    call om_read
.ld:pop  rsi
    mov  byte [rel bs_on], 1
    push rsi
    lea  rsi, [rel bs_m_on]
    call sub_puts
    pop  rsi
.go:mov  rax, BS_MOD + 8
    jmp  rax                             ; returns eax to the caller
.miss:
    pop  rsi
    lea  rsi, [rel bs_m_miss]
    call sub_puts
    mov  eax, 1
    ret

; sv_read / sv_write: the store module's contract (cl = count, all kept)
sv_read:
    push rax
    push rcx
    movzx ecx, cl
    call om_read
    pop  rcx
    pop  rax
    ret
sv_write:
    push rax
    push rcx
    movzx ecx, cl
    call om_write
    pop  rcx
    pop  rax
    ret

; bs_read: eax = LBA, ecx = sectors (≤ 512), rdi = buffer → eax = 0 ok
bs_read:
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov  r9, rdi
    mov  r10d, ecx
    call bs_setup
    mov  byte [rel ov_ah], 0x42
    call ov_disk_local
    mov  esi, OV_STAGE
    mov  rdi, r9
    mov  ecx, r10d
    shl  ecx, 7
    rep  movsd
    jmp  bs_pop

; bs_write: eax = LBA, ecx = sectors (≤ 512), rsi = buffer → eax = 0 ok
bs_write:
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov  r10d, ecx
    push rax
    mov  edi, OV_STAGE
    shl  ecx, 7
    rep  movsd
    pop  rax
    call bs_setup
    mov  byte [rel ov_ah], 0x43
    call ov_disk_local
bs_pop:
    movzx eax, byte [rel ov_cf]
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    ret
bs_flush:
    xor  eax, eax
    ret

bs_setup:                                ; eax = LBA, r10d = count → the request
    mov  [OV_RXB + 16], rax
    mov  dword [OV_RXB + 20], 0
    mov  [OV_RXB + 24], r10w
    mov  rdx, [OM_STORE + 72]            ; the node's drive
    mov  [rel ov_drive], dl
    mov  [OV_RXB + 15], dl
    ret

section .rodata
bs_m_on:   db "[store] HDGL-SQL on the boot disk through its Omega node (NODE 48, STORAGE)",10,0
bs_m_miss: db "sql: no store module on this disk (sectors 2048+)",10,0

section .bss
alignb 8
bs_rt:     resq 1
bs_on:     resb 1

section .text
