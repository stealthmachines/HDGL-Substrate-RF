; blocks.asm — strand 4's block store: every 4 KB block named by its Ω string
; and kept once.
;
;   id(block) = phimix128(K_64 as 8 bytes LE, the 4096 bytes)   (16 bytes)
;
; The same fold as Sigma_Omega, so a block's name is what it is: two equal
; blocks anywhere (two Temple sessions, the same session saved twice, any
; face) have one name and are stored once. Whatever holds a list of names
; (a Temple save is one) gets every block back by name, and each block read
; is folded again and compared with its name, so a wrong block never comes in.
;
; On the boot stick, in the bequeathed space past the TempleOS volume:
;   BK_HDR  121808         'ZRBLKS01', blocks stored
;   BK_IDX  121809..138192 the names: 262,144 slots × 32 B (name, block no.+1)
;   BK_DATA 138240 on      the blocks, 8 sectors each, in the order first seen
; In RAM the names sit at BK_RAM (8 MB) while the store is open.
BK_HDR      equ 121808
BK_IDXLBA   equ 121809
BK_DATA     equ 138240
BK_N        equ 262144                   ; slots (power of two)
BK_IDXB     equ BK_N * 32                ; 8 MB
BK_RAM      equ 0x0F000000
BK_STAGE    equ 0x0D40000                ; up to 64 new blocks, written together
BK_STN      equ 64
BK_MAXBLK   equ (121145344 - BK_DATA) / 8

section .text

; bk_open: the names in RAM (read once per boot). eax = 1 ok
bk_open:
    cmp  byte [rel bk_on], 0
    jne  .y
    push rbx
    push rcx
    push rdi
    push rsi
    mov  eax, BK_HDR
    mov  ecx, 1
    lea  rdi, [rel bk_hbuf]
    call disk_read
    test eax, eax
    jnz  .no
    mov  rax, 'ZRBLKS01'
    cmp  [rel bk_hbuf], rax
    jne  .fresh
    mov  eax, [rel bk_hbuf + 8]
    mov  [rel bk_nblk], eax
    xor  ebx, ebx                        ; the names, 512 sectors at a time
.r: mov  eax, ebx
    add  eax, BK_IDXLBA
    mov  ecx, 512
    mov  edi, ebx
    shl  edi, 9
    add  edi, BK_RAM
    call disk_read
    test eax, eax
    jnz  .no
    add  ebx, 512
    cmp  ebx, BK_IDXB / 512
    jb   .r
    jmp  .ok
.fresh:                                  ; no store yet: an empty one
    mov  edi, BK_RAM
    mov  ecx, BK_IDXB / 8
    xor  eax, eax
    rep  stosq
    mov  dword [rel bk_nblk], 0
    lea  rdi, [rel bk_dirty]             ; every page of names to be written once
    mov  ecx, (BK_IDXB / 4096) / 8
    mov  al, 0xFF
    rep  stosb
.ok:mov  byte [rel bk_on], 1
    mov  dword [rel bk_stn], 0
    mov  dword [rel bk_new], 0
    pop  rsi
    pop  rdi
    pop  rcx
    pop  rbx
.y: mov  eax, 1
    ret
.no:pop  rsi
    pop  rdi
    pop  rcx
    pop  rbx
    xor  eax, eax
    ret

; bk_name: rsi = 4096 bytes → bk_id (16 bytes)
bk_name:
    push rdi
    push rsi
    push rcx
    push rdx
    push r8
    push r9
    mov  rdx, rsi
    mov  ecx, 4096
    lea  rdi, [rel ph_k64]
    mov  esi, 8
    lea  rax, [rel bk_id]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    call zh_phimix
    pop  r9
    pop  r8
    pop  rdx
    pop  rcx
    pop  rsi
    pop  rdi
    ret

; bk_find: bk_id → eax = block number + 1 (0: not stored), rdx = its slot
; (or the empty slot where it would go)
bk_find:
    push rcx
    push rsi
    push rdi
    mov  edx, [rel bk_id]
    and  edx, BK_N - 1
.p: mov  esi, edx
    shl  esi, 5
    add  esi, BK_RAM
    mov  eax, [rsi + 16]
    test eax, eax
    jz   .x
    mov  rcx, [rsi]
    cmp  rcx, [rel bk_id]
    jne  .n
    mov  rcx, [rsi + 8]
    cmp  rcx, [rel bk_id + 8]
    je   .x
.n: inc  edx
    and  edx, BK_N - 1
    jmp  .p
.x: pop  rdi
    pop  rsi
    pop  rcx
    ret

; bk_put: rsi = 4096 bytes → kept (once); bk_id = its name. eax = 1 ok,
; 0 the store is full or the stick refused
bk_put:
    push rbx
    push rcx
    push rdx
    push rdi
    push rsi
    call bk_name
    call bk_find
    test eax, eax
    jnz  .ok
    mov  ebx, [rel bk_nblk]
    cmp  ebx, BK_MAXBLK
    jae  .no
    cmp  ebx, BK_N - BK_N / 8            ; keep the table below 7/8 full
    jae  .no
    inc  dword [rel bk_nblk]
    inc  dword [rel bk_new]
    mov  edi, edx                        ; the name into its slot
    shl  edi, 5
    add  edi, BK_RAM
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    lea  eax, [rbx + 1]
    mov  [rdi + 16], eax
    shr  edx, 7                          ; 128 slots per 4 KB page of names
    bts  [rel bk_dirty], edx
    mov  eax, [rel bk_stn]               ; the block to the stage
    test eax, eax
    jnz  .add
    mov  [rel bk_stfirst], ebx
.add:
    mov  edi, eax
    shl  edi, 12
    add  edi, BK_STAGE
    mov  ecx, 512
    rep  movsq
    inc  dword [rel bk_stn]
    cmp  dword [rel bk_stn], BK_STN
    jb   .ok
    call bk_wstage
    test eax, eax
    jz   .no
.ok:mov  eax, 1
    jmp  .x
.no:xor  eax, eax
.x: pop  rsi
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; bk_wstage: the staged new blocks (consecutive on the stick) in one write
bk_wstage:
    push rsi
    push rcx
    mov  ecx, [rel bk_stn]
    test ecx, ecx
    jz   .y
    shl  ecx, 3
    mov  eax, [rel bk_stfirst]
    shl  eax, 3
    add  eax, BK_DATA
    mov  esi, BK_STAGE
    call disk_write
    mov  dword [rel bk_stn], 0
    test eax, eax
    jnz  .n
.y: mov  eax, 1
    jmp  .x
.n: xor  eax, eax
.x: pop  rcx
    pop  rsi
    ret

; bk_sync: staged blocks, changed pages of names, then the header. eax = 1 ok
bk_sync:
    push rbx
    push rcx
    push rsi
    call bk_wstage
    test eax, eax
    jz   .n
    xor  ebx, ebx
.d: cmp  ebx, BK_IDXB / 4096
    jae  .h
    btr  [rel bk_dirty], ebx
    jnc  .dn
    lea  eax, [rbx*8 + BK_IDXLBA]
    mov  ecx, 8
    mov  esi, ebx
    shl  esi, 12
    add  esi, BK_RAM
    call disk_write
    test eax, eax
    jnz  .n
.dn:inc  ebx
    jmp  .d
.h: lea  rsi, [rel bk_hbuf]
    mov  rax, 'ZRBLKS01'
    mov  [rsi], rax
    mov  eax, [rel bk_nblk]
    mov  [rsi + 8], eax
    mov  eax, BK_HDR
    mov  ecx, 1
    call disk_write
    test eax, eax
    jnz  .n
    mov  eax, 1
    jmp  .x
.n: xor  eax, eax
.x: pop  rsi
    pop  rcx
    pop  rbx
    ret

; bk_get: rsi = a name (16 bytes), rdi = where its 4096 bytes go. eax = 1 if
; the block was there and is what its name says
bk_get:
    push rcx
    push rdx
    push rsi
    push rdi
    mov  rax, [rsi]
    mov  [rel bk_id], rax
    mov  rax, [rsi + 8]
    mov  [rel bk_id + 8], rax
    call bk_find
    test eax, eax
    jz   .x
    dec  eax
    cmp  eax, [rel bk_stfirst]           ; still in the stage (not yet written)?
    jb   .disk
    mov  edx, eax
    sub  edx, [rel bk_stfirst]
    cmp  edx, [rel bk_stn]
    jae  .disk
    shl  edx, 12
    lea  rsi, [rdx + BK_STAGE]
    mov  ecx, 512
    rep  movsq
    jmp  .chk
.disk:
    shl  eax, 3
    add  eax, BK_DATA
    mov  ecx, 8
    call disk_read
    test eax, eax
    jnz  .bad
.chk:
    mov  rdi, [rsp]                      ; fold it again: is it the named block?
    lea  rsi, [rel bk_id]
    mov  rax, [rsi]
    mov  [rel bk_want], rax
    mov  rax, [rsi + 8]
    mov  [rel bk_want + 8], rax
    mov  rsi, rdi
    call bk_name
    mov  rax, [rel bk_id]
    cmp  rax, [rel bk_want]
    jne  .bad
    mov  rax, [rel bk_id + 8]
    cmp  rax, [rel bk_want + 8]
    jne  .bad
    mov  eax, 1
    jmp  .x
.bad:
    xor  eax, eax
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    ret

HIRES bk_hbuf, 512                       ; (high bss: low memory is full)
section .bss
alignb 8
bk_id:      resb 16
bk_want:    resb 16
bk_dirty:   resb (BK_IDXB / 4096) / 8
bk_nblk:    resd 1
bk_new:     resd 1
bk_stn:     resd 1
bk_stfirst: resd 1
bk_on:      resb 1
section .text
