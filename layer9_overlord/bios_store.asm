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
;   transform = 0x000A0000 (T_BLOCK)
;   +80 read  (eax = LBA, ecx = sectors ≤ 512, rdi = buffer) → eax = 0 ok
;   +88 write (eax = LBA, ecx = sectors ≤ 512, rsi = buffer) → eax = 0 ok
;   +96 flush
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
    mov  qword [rdi + 56], 0x000A0000    ; T_BLOCK
    movzx eax, byte [0x7FD7]
    mov  [rdi + 72], rax                 ; data0: drive
    lea  rax, [rel bs_read]
    mov  [rdi + 80], rax
    lea  rax, [rel bs_write]
    mov  [rdi + 88], rax
    lea  rax, [rel bs_flush]
    mov  [rdi + 96], rax
    mov  rax, [rel sub_sqlcall]
    mov  [rel bs_rt], rax
    lea  rax, [rel bs_sql]
    mov  [rel sub_sqlcall], rax
    ret

; om_read / om_write: the node's own ops, for every user in this OS
om_read:
    jmp  [OM_STORE + 80]
om_write:
    jmp  [OM_STORE + 88]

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
