; ============================================================================
; bios_store.asm — the HDGL-SQL store on any boot disk (USB stick included).
;
; The store module (store/hdgl_store.asm, LBA 2048, run at 0xF00000) reaches
; the disk only through its vector at 0xEFF000: send, disk_read, disk_write,
; disk_flush. The runtime fills it with legacy IDE/ATA PIO routines, so on a
; machine with no IDE channel (the H81 booting from USB) `sql` used to stop
; at "no IDE/ATA disk channel". Here the payload fills the same vector with
; routines that go through the firmware's own disk service (INT 13h AH=42h /
; 43h on the boot drive, through the Overlord hatch's long→real→long thunk),
; which reaches whatever the machine booted from.
;
; Contract (as the runtime's): disk_read  eax = LBA, cl = count, rdi = buffer
;                              disk_write eax = LBA, cl = count, rsi = buffer
;                              disk_flush (nothing to do: INT 13h writes through)
; All registers kept.
; ============================================================================

BS_MOD      equ 0xF00000                 ; where the store module runs
BS_VEC      equ 0xEFF000

section .text

; bs_init: at boot (after the runtime set +64): `sql` goes through bs_sql
bs_init:
    mov  rax, [rel sub_sqlcall]
    mov  [rel bs_rt], rax
    lea  rax, [rel bs_sql]
    mov  [rel sub_sqlcall], rax
    ret

; bs_sql: rsi = "sql …" line. With an IDE channel, the runtime's own path;
; without one, the module is read and driven through the firmware's disk.
bs_sql:
    cmp  byte [rel bs_on], 0
    jne  .go
    mov  dx, 0x1F7                       ; a legacy IDE channel there?
    in   al, dx
    cmp  al, 0xFF
    je   .bios
    mov  rax, [rel bs_rt]
    test rax, rax
    jz   .bios
    jmp  rax
.bios:
    cmp  qword [BS_VEC], 0               ; the console: the payload's sink
    jne  .vs
    lea  rax, [rel rf_sink]
    mov  [BS_VEC], rax
.vs:lea  rax, [rel bs_read]
    mov  [BS_VEC + 8], rax
    lea  rax, [rel bs_write]
    mov  [BS_VEC + 16], rax
    lea  rax, [rel bs_flush]
    mov  [BS_VEC + 24], rax
    push rsi
    mov  eax, 2048                       ; the module: first sector holds its length
    mov  rdi, BS_MOD
    mov  cl, 1
    call bs_read
    cmp  dword [BS_MOD], 'HSQL'
    jne  .miss
    mov  ecx, [BS_MOD + 4]
    dec  ecx
    jz   .ld
    mov  eax, 2049
    add  rdi, 512
.rl:push rcx                             ; the rest, up to 64 sectors a call
    cmp  ecx, 64
    jbe  .rc
    mov  ecx, 64
.rc:push rcx
    call bs_read
    pop  rcx
    add  eax, ecx
    shl  ecx, 9
    add  rdi, rcx
    shr  ecx, 9
    mov  edx, ecx
    pop  rcx
    sub  ecx, edx
    jnz  .rl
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

; bs_read: eax = LBA, cl = count (≤ 64), rdi = buffer
bs_read:
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov  r9, rdi
    movzx r10d, cl
    call bs_setup
    mov  byte [rel ov_ah], 0x42
    call ov_disk_local
    mov  esi, OV_STAGE
    mov  rdi, r9
    mov  ecx, r10d
    shl  ecx, 7
    rep  movsd
    jmp  bs_pop

; bs_write: eax = LBA, cl = count (≤ 64), rsi = buffer
bs_write:
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    movzx r10d, cl
    push rax
    mov  edi, OV_STAGE
    mov  ecx, r10d
    shl  ecx, 7
    rep  movsd
    pop  rax
    call bs_setup
    mov  byte [rel ov_ah], 0x43
    call ov_disk_local
bs_pop:
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
bs_flush:
    ret

bs_setup:                                ; eax = LBA, r10d = count → the request
    mov  [OV_RXB + 16], rax
    mov  dword [OV_RXB + 20], 0
    mov  [OV_RXB + 24], r10w
    mov  dl, [0x7FD7]                    ; the boot drive
    mov  [rel ov_drive], dl
    mov  [OV_RXB + 15], dl
    ret

section .rodata
bs_m_on:   db "[store] no IDE channel here: HDGL-SQL reads and writes the boot disk through the firmware (INT 13h)",10,0
bs_m_miss: db "sql: no store module on this disk (sectors 2048+)",10,0

section .bss
alignb 8
bs_rt:     resq 1
bs_on:     resb 1

section .text
