; ============================================================================
; bios_store.asm — the boot disk, of the global lattice
;
; Josef: "all hardware, unformatted disk space inexorably of the global
; lattice, unless claimed by user". The disk is no node and no driver: every
; sector call is one touch through the hardware gate (hw_gate.asm: hw_disk =
; the single transform on Omega, strand S− read / S+ write, rung = LBA), then
; the firmware's disk service carries it out (INT 13h AH=42h/43h through the
; hatch's long→real→long thunk), so whatever the machine booted from works:
; USB stick, SATA, IDE. A user's claim on a sector range refuses the
; lattice's own calls there.
;
; Users: the HDGL-SQL store (its vector 0xEFF000: send, read, write, flush;
; cl = count), the TempleOS ISO and the inner OS image (face_firmware).
; ============================================================================

BS_MOD      equ 0xF00000                 ; where the store module runs
BS_VEC      equ 0xEFF000

section .text

; bs_init: at boot. `sql` comes here.
bs_init:
    xor  eax, eax                        ; a warm reset keeps RAM: the last
    mov  [BS_VEC], rax                   ;   build's store vectors and module
    mov  [BS_VEC + 8], rax               ;   would point into old code
    mov  [BS_VEC + 16], rax
    mov  [BS_VEC + 24], rax
    mov  [BS_VEC + 32], rax
    mov  dword [BS_MOD], eax
    mov  rax, [rel sub_sqlcall]
    mov  [rel bs_rt], rax
    lea  rax, [rel bs_sql]
    mov  [rel sub_sqlcall], rax
    ret

; disk_read / disk_write: rax = LBA (all 64 bits: no size limit on the disk),
; ecx = sectors (≤ 512), rdi (read) /
; rsi (write) = buffer → eax = 0 ok. Each firmware call inside is one touch
; through the gate (ov_disk), the same as the hatch's own disk opcodes.
disk_read:
    jmp  bs_read
disk_write:
    jmp  bs_write

; disk_read128 / disk_write128: rdx:rax = LBA, 128 bits (the golden dome's
; width: rfOS's own sector numbers have no ceiling a drive could reach). What
; crosses the wire to a drive is 64 bits (the BIOS's extended read, a USB
; stick's READ(16), SATA, NVMe all carry 64), so a number past 64 bits is
; refused here (eax = 1) and every other goes on as it is.
disk_read128:
    test rdx, rdx
    jz   bs_read
    mov  eax, 1
    ret
disk_write128:
    test rdx, rdx
    jz   bs_write
    mov  eax, 1
    ret

; num128: rsi = decimal digits → rdx:rax (128 bits), rsi past them and one
; space. Past 128 bits the count wraps (39 digits).
num128:
    push rbx
    push rcx
    push r8
    xor  eax, eax
    xor  edx, edx
.l: movzx ecx, byte [rsi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   .x
    mov  r8, rdx                         ; rdx:rax · 10 + digit
    mov  ebx, 10
    mul  rbx
    imul r8, rbx
    add  rdx, r8
    add  rax, rcx
    adc  rdx, 0
    inc  rsi
    jmp  .l
.x: cmp  byte [rsi], ' '
    jne  .r
    inc  rsi
.r: pop  r8
    pop  rcx
    pop  rbx
    ret

; bs_sql: rsi = "sql …" line. The module is read once, its vector pointed
; at disk_read/disk_write, then it runs the line.
bs_sql:
    cmp  dword [rsi], 'sql '             ; "sql open <secret>": remembered, so
    jne  .ns                             ;   Temple's C: knows the store is open
    cmp  dword [rsi + 4], 'open'
    jne  .ns
    cmp  byte [rsi + 8], ' '
    jne  .ns
    push rsi
    push rdi
    push rcx
    lea  rsi, [rsi + 9]
    lea  rdi, [rel bs_secret]
    mov  ecx, 63
.sc:lodsb
    cmp  al, ' '
    jbe  .se
    stosb
    loop .sc
.se:mov  byte [rdi], 0
    pop  rcx
    pop  rdi
    pop  rsi
.ns:
    cmp  byte [rel bs_on], 0
    jne  .go
    lea  rax, [rel sv_read]
    mov  [BS_VEC + 8], rax
    lea  rax, [rel sv_write]
    mov  [BS_VEC + 16], rax
    lea  rax, [rel bs_flush]
    mov  [BS_VEC + 24], rax
    lea  rax, [rel sv_cmos]
    mov  [BS_VEC + 32], rax
    push rsi
    mov  eax, 2048                       ; the module: first sector holds its length
    mov  ecx, 1
    mov  rdi, BS_MOD
    call disk_read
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
    call disk_read
.ld:pop  rsi
    mov  byte [rel bs_on], 1
    push rsi
    lea  rsi, [rel bs_m_on]
    call sub_puts
    pop  rsi
.go:mov  rax, [rel bs_sink]              ; the console: the payload's sink
    test rax, rax                        ;   (prints through io_putc, so the
    jnz  .sk                             ;   hatch captures what sql says),
    lea  rax, [rel rf_sink]              ;   or a caller's own (Temple's C:)
.sk:mov  [BS_VEC], rax
    mov  rax, BS_MOD + 8
    jmp  rax                             ; returns eax to the caller
.miss:
    pop  rsi
    lea  rsi, [rel bs_m_miss]
    call sub_puts
    mov  eax, 1
    ret

; sv_cmos: the store module's clock, al = register -> al, through the gate
sv_cmos:
    HWOUT 0x70, al
    HWIN al, 0x71
    ret

; sv_read / sv_write: the store module's contract (cl = count, all kept)
sv_read:
    push rax
    push rcx
    movzx ecx, cl
    call bb_sr
    call disk_read
    pop  rcx
    pop  rax
    ret
sv_write:
    push rax
    push rcx
    movzx ecx, cl
    call bb_sw
    call disk_write
    pop  rcx
    pop  rax
    ret

; the black box counts the store's own sector reads and writes (eax = LBA,
; ecx = sectors), so a freeze inside a write-out shows how far it got
bb_sr:
    cmp  byte [rel bb_on], 0
    je   .r
    add  [BB_RAM + BB_RD], ecx
    mov  [BB_RAM + BB_LLBA], eax
.r: ret
bb_sw:
    cmp  byte [rel bb_on], 0
    je   .r
    add  [BB_RAM + BB_WR], ecx
    mov  [BB_RAM + BB_LLBA], eax
.r: ret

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

bs_setup:                                ; rax = LBA, r10d = count → the request
    mov  [OV_RXB + 16], rax
    mov  [OV_RXB + 24], r10w
    movzx edx, byte [0x7FD7]             ; the drive the machine booted from
    mov  [rel ov_drive], dl
    mov  [OV_RXB + 15], dl
    ret

section .rodata
bs_m_on:   db "[store] HDGL-SQL on the boot disk (every sector one touch on the lattice)",10,0
bs_m_miss: db "sql: no store module on this disk (sectors 2048+)",10,0

section .bss
alignb 8
bs_rt:     resq 1
bs_sink:   resq 1
bs_on:     resb 1
bs_secret: resb 64

section .text
