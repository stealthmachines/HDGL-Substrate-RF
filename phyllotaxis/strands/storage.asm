; ════════════════════════════════════════════════════════════════════════════
; storage.asm — every disk is one storage transform of the lattice
;
; Josef: "ALL hardware is an abstraction ... even also the usb stick";
; "all hardware, bequeathed unformatted disk space inexorably of the global
; lattice, unless claimed by user"; "the most elegant solution tackles these
; things fundamentally". 2026-12-21 he put a 4 TB drive in the H81 (SATA).
;
; One call serves every sector this OS reads or writes, whatever carries it:
;     st_io: dl = disk, rbx = LBA, ecx = sectors (≤ 64), rdi = buffer,
;            al = 0x42 read / 0x43 write  →  eax = 0 ok, 1 failed,
;            -1 not served here (the caller falls back to the firmware)
; A disk is a number (the firmware's own numbering, 0x80 up, so the hatch
; and the store keep speaking it); what is behind it — the USB stick on the
; xHCI (usb_xhci.asm), a SATA disk on the AHCI controller (below) — is
; found once at boot and never shown to a face. Every sector is one touch
; on Ω through the gate (ov_disk → hw_disk), every controller register a
; gate load or store.
;
; Which disk is which is not configured: the AHCI disk whose sector 0 is
; the boot disk's is the boot disk (0x80); the others take 0x81 on in port
; order, as the firmware numbers them. No firmware call to any other disk.
;
; Formatted parts (MBR / GPT partitions) are the user's claims; the rest of
; every disk is unformatted lattice space. `disk` lists them; `disk check
; <n>` writes a pattern to the last sector of disk n (lattice space), reads
; it back, compares, and puts the old bytes back.
; ════════════════════════════════════════════════════════════════════════════

AH_BASE     equ 0x0CE0000                ; low RAM (any machine): 4 KB per port
AH_ID       equ AH_BASE + 0x8000         ;   command list, FIS, table;
AH_CMP      equ AH_BASE + 0x8400         ;   IDENTIFY / sector-0 buffers
AH_SAVE     equ AH_BASE + 0x9000         ;   ends below 0x0D00000 (RF_CAP)
AH_BOOT     equ AH_BASE + 0xA000         ; the boot disk's sector 0
AH_PORTS    equ 8
ST_DISKS    equ 8                        ; firmware numbers 0x80..0x87

section .text

; ── the AHCI controller ─────────────────────────────────────────────────────
; ah_init: eax = 1 when an AHCI controller (class 01 06 01) answers
ah_init:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    cmp  byte [rel ah_up], 0
    jne  .yes
    mov  eax, 0x010601
    mov  ecx, 8
    xor  edx, edx
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    jne  .found
    xor  eax, eax
    jmp  .x
.found:
    mov  [rel ah_bdf], ebx
    mov  eax, ebx
    call au_enable
    mov  eax, ebx                        ; ABAR = BAR5, read live (the BIOS
    mov  ecx, 0x24                       ;   moves BARs when devices change)
    call pci_rd32
    and  eax, ~0xF
    mov  [rel ah_abar], rax
    call au_map_mmio
    mov  rdx, [rel ah_abar]
    HWRMW or, 32, [rdx + 0x04], 0x80000000   ; GHC.AE: AHCI mode
    HWLD 32, eax, [rdx + 0x0C]           ; PI: ports implemented
    mov  [rel ah_pi], eax
    lea  rdi, [AH_BASE]                  ; our structures from zero
    mov  ecx, 0x8000 / 8
    xor  eax, eax
    rep  stosq
    mov  byte [rel ah_up], 1
.yes:
    mov  eax, 1
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ah_preg: ecx = port → rdx = its registers
ah_preg:
    mov  rdx, [rel ah_abar]
    push rcx
    shl  ecx, 7
    add  rdx, rcx
    add  rdx, 0x100
    pop  rcx
    ret

; ah_wait: rdx = register, eax = bits that must clear, ~500 ms → CF = 1 timeout
ah_wait:
    push rcx
    push rbx
    mov  ebx, eax
    mov  ecx, 500
.l: HWLD 32, eax, [rdx]
    test eax, ebx
    jz   .ok
    push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    dec  ecx
    jnz  .l
    pop  rbx
    pop  rcx
    stc
    ret
.ok:pop  rbx
    pop  rcx
    clc
    ret

; ah_stop: ecx = port: command engine and FIS receive off
ah_stop:
    push rdx
    call ah_preg
    HWRMW and, 32, [rdx + 0x18], ~1      ; PxCMD.ST
    add  rdx, 0x18
    mov  eax, 1 << 15                    ; CR
    call ah_wait
    HWRMW and, 32, [rdx], ~(1 << 4)      ; FRE
    mov  eax, 1 << 14                    ; FR
    call ah_wait
    pop  rdx
    ret

; ah_take: ecx = port → eax = 1 when a disk answered IDENTIFY. The port's
; firmware state (CLB, FB, CMD) is kept so ah_giveback can restore it.
ah_take:
    push rbx
    push rdx
    push rdi
    call ah_preg
    HWLD 32, eax, [rdx + 0x28]           ; SSTS.DET = 3: device + PHY
    and  eax, 0xF
    cmp  eax, 3
    jne  .no
    HWLD 32, eax, [rdx + 0x24]           ; SIG: an ATA disk
    cmp  eax, 0x101
    je   .ata
    cmp  eax, -1                         ; no signature yet: no firmware ran
    jne  .no                             ;   this port's FIS receive before us
.ata:                                    ;   (rfOS firmware); IDENTIFY decides
    lea  rdi, [AH_SAVE]
    mov  ebx, ecx
    shl  ebx, 4
    add  rdi, rbx
    HWLD 32, eax, [rdx + 0x00]
    mov  [rdi], eax
    HWLD 32, eax, [rdx + 0x04]
    mov  [rdi + 4], eax
    HWLD 32, eax, [rdx + 0x08]
    mov  [rdi + 8], eax
    HWLD 32, eax, [rdx + 0x18]
    mov  [rdi + 12], eax
    call ah_stop
    mov  eax, ecx                        ; our command list, FIS, table
    shl  eax, 12
    add  eax, AH_BASE
    HWST 32, [rdx + 0x00], eax
    HWST 32, [rdx + 0x04], 0
    add  eax, 0x400
    HWST 32, [rdx + 0x08], eax
    HWST 32, [rdx + 0x0C], 0
    HWST 32, [rdx + 0x30], -1            ; SERR, IS clear
    HWST 32, [rdx + 0x10], -1
    HWRMW or, 32, [rdx + 0x18], (1 << 4) | 6  ; FRE, power on, spin up
    HWRMW or, 32, [rdx + 0x18], 1        ; ST
    xor  ebx, ebx                        ; IDENTIFY → the size
    mov  al, 0xEC
    mov  edi, AH_ID
    push rcx
    mov  r8d, 1
    call ah_cmd
    pop  rcx
    test eax, eax
    jnz  .no
    mov  rax, [AH_ID + 200]              ; words 100-103: LBA48 sectors
    test rax, rax
    jnz  .sz
    mov  eax, [AH_ID + 120]              ; words 60-61: LBA28
.sz:lea  rdi, [rel ah_size]
    mov  [rdi + rcx*8], rax
    mov  eax, 1
    jmp  .x
.no:xor  eax, eax
.x: pop  rdi
    pop  rdx
    pop  rbx
    ret

; ah_giveback: ecx = port: back to the firmware exactly as found
ah_giveback:
    push rdx
    push rdi
    push rbx
    call ah_stop
    call ah_preg
    lea  rdi, [AH_SAVE]
    mov  ebx, ecx
    shl  ebx, 4
    add  rdi, rbx
    mov  eax, [rdi]
    HWST 32, [rdx + 0x00], eax
    mov  eax, [rdi + 4]
    HWST 32, [rdx + 0x04], eax
    mov  eax, [rdi + 8]
    HWST 32, [rdx + 0x08], eax
    mov  eax, [rdi + 12]
    and  eax, (1 << 4) | 1 | 6
    test eax, 1 << 4
    jz   .x
    HWRMW or, 32, [rdx + 0x18], (1 << 4) | 6
    test eax, 1
    jz   .x
    HWRMW or, 32, [rdx + 0x18], 1
.x: pop  rbx
    pop  rdi
    pop  rdx
    ret

; ah_cmd: ecx = port, al = ATA command, rbx = LBA, r8d = sectors,
; rdi = buffer → eax = 0 ok. One command slot, one PRD, polled.
ah_cmd:
    push rbx
    push rcx
    push rdx
    push rsi
    push r9
    mov  r9b, al
    mov  esi, ecx                        ; this port's area
    shl  esi, 12
    add  esi, AH_BASE
    ; header 0: CFL 5 dwords, W for writes, 1 PRD (none without data)
    mov  eax, 5 | (1 << 16)
    test r8d, r8d
    jnz  .hd
    mov  eax, 5
.hd:cmp  r9b, 0x35
    jne  .h
    or   eax, 1 << 6
.h: mov  [rsi], eax
    mov  dword [rsi + 4], 0
    lea  eax, [rsi + 0x800]
    mov  [rsi + 8], eax
    mov  dword [rsi + 12], 0
    ; the command FIS
    lea  rdx, [rsi + 0x800]
    mov  dword [rdx], 0x00008027         ; H2D register FIS, C = 1
    mov  [rdx + 2], r9b
    mov  eax, ebx
    and  eax, 0xFFFFFF
    or   eax, 0x40000000                 ; device: LBA
    mov  [rdx + 4], eax
    mov  rax, rbx
    shr  rax, 24
    and  eax, 0xFFFFFF
    mov  [rdx + 8], eax
    mov  [rdx + 12], r8w
    mov  word [rdx + 14], 0
    mov  dword [rdx + 16], 0
    ; the PRD: the buffer itself (identity-mapped)
    mov  [rdx + 0x80], rdi
    mov  dword [rdx + 0x88], 0
    mov  eax, r8d
    shl  eax, 9
    dec  eax
    mov  [rdx + 0x8C], eax
    test r8d, r8d
    jz   .nf
    cmp  r9b, 0x35                       ; written bytes must be in memory
    jne  .nf
    mov  rax, rdi
    mov  ebx, r8d
    shl  ebx, 3
.cf:clflush [rax]
    add  rax, 64
    dec  ebx
    jnz  .cf
.nf:mfence
    call ah_preg
    add  rdx, 0x20                       ; TFD: not busy, no data request
    mov  eax, 0x88
    call ah_wait
    jc   .bad
    sub  rdx, 0x20
    HWST 32, [rdx + 0x10], -1            ; IS clear
    HWST 32, [rdx + 0x38], 1             ; CI slot 0: go
    mov  ecx, 5000
.w: HWLD 32, eax, [rdx + 0x10]
    test eax, 1 << 30                    ; task file error
    jnz  .bad
    HWLD 32, eax, [rdx + 0x38]
    test eax, 1
    jz   .done
    push rcx
    mov  ecx, 1
    call xh_delay_ms
    pop  rcx
    dec  ecx
    jnz  .w
    jmp  .bad
.done:
    HWLD 32, eax, [rdx + 0x20]
    test eax, 1                          ; ERR
    jnz  .bad
    cmp  r9b, 0x25                       ; read: drop stale cache lines
    je   .inv
    cmp  r9b, 0xEC
    jne  .ok
.inv:mov rax, rdi
    mov  ebx, r8d
    shl  ebx, 3
.ci:clflush [rax]
    add  rax, 64
    dec  ebx
    jnz  .ci
.ok:xor  eax, eax
    jmp  .x
.bad:
    inc  dword [rel ah_errs]
    mov  ecx, esi                        ; the port, restarted clean
    sub  ecx, AH_BASE
    shr  ecx, 12
    call ah_stop
    call ah_preg
    HWST 32, [rdx + 0x30], -1
    HWST 32, [rdx + 0x10], -1
    HWRMW or, 32, [rdx + 0x18], (1 << 4) | 6
    HWRMW or, 32, [rdx + 0x18], 1
    mov  eax, 1
.x: pop  r9
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; ── the one storage call ────────────────────────────────────────────────────
st_io:
    push rcx
    push rdx
    push r8
    movzx edx, dl
    sub  edx, 0x80
    cmp  edx, ST_DISKS
    jae  .not
    lea  r8, [rel st_kind]
    movzx r8d, byte [r8 + rdx]
    cmp  r8d, 1
    je   .usb
    cmp  r8d, 2
    je   .sata
    cmp  r8d, 3                          ; the stick on EHCI (usb_ehci.asm)
    je   .ehci
.not:
    mov  eax, -1
    jmp  .x
.usb:
    call xh_disk
    jmp  .x
.ehci:
    call eh_disk
    jmp  .x
.sata:
    lea  r8, [rel st_port]
    movzx r8d, byte [r8 + rdx]
    xchg r8d, ecx                        ; ecx = port, r8d = sectors
    cmp  al, 0x43
    mov  al, 0x25                        ; READ DMA EXT
    jne  .s
    mov  al, 0x35                        ; WRITE DMA EXT
.s: push rax
    call ah_cmd
    pop  rdx                             ; dl = the command
    test eax, eax
    jnz  .x
    cmp  dl, 0x35                        ; a write is kept: cache flushed
    jne  .x
    xor  r8d, r8d
    mov  al, 0xEA                        ; FLUSH CACHE EXT
    call ah_cmd
.x: pop  r8
    pop  rdx
    pop  rcx
    ret

; st_boot: which disk is which, once at boot (after usb_boot, before the
; hatch). The boot stick on USB is already known (xh_sdisk).
st_boot:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push r12
    push r13
    cmp  byte [rel xh_sdisk], 0
    je   .nu
    movzx eax, byte [0x7FD7]
    sub  eax, 0x80
    cmp  eax, ST_DISKS
    jae  .nu
    lea  rdx, [rel st_kind]
    mov  byte [rdx + rax], 1
.nu:
    xor  eax, eax                        ; any AHCI at all? (quietly)
    mov  eax, 0x010601
    mov  ecx, 8
    xor  edx, edx
    call hw_find
    mov  ebx, eax
    cmp  eax, -1
    jne  .ah
    jmp  .x
.ah:
    ; No firmware call to any disk but the boot disk (on the H81 the BIOS's
    ; own AHCI INT13 hung once our OS had the machine). The boot disk's
    ; sector 0 is read through the boot path that is known to work; an AHCI
    ; disk with that sector 0 is the boot disk (0x80). Every other AHCI disk
    ; takes the next number, in port order, as the firmware numbers them.
    mov  byte [rel st_bok], 0
    mov  r12d, 1                         ; the next number for a non-boot disk
    cmp  dword [0x7BFC], 'RFFW'          ; started from rfOS firmware (boot/rfos_rom.asm):
    jne  .bios                           ;   no firmware owns any disk, so every
    xor  r12d, r12d                      ;   AHCI disk is served here, the first 0x80
    jmp  .ctl
.bios:
    cmp  byte [rel xh_sdisk], 0
    jne  .ctl                            ; the boot disk is the USB stick
    xor  eax, eax
    mov  ecx, 1
    mov  edi, AH_BOOT
    call disk_read
    test eax, eax
    jnz  .x                              ; boot sector unknown: leave AHCI
    mov  byte [rel st_bok], 1            ;   to the firmware entirely
.ctl:
    call ah_init
    test eax, eax
    jz   .x
    xor  r13d, r13d                      ; each implemented port
.p: cmp  r13d, AH_PORTS
    jae  .x
    mov  eax, [rel ah_pi]
    bt   eax, r13d
    jnc  .pn
    mov  ecx, r13d
    call ah_take
    test eax, eax
    jz   .pn
    cmp  byte [rel st_bok], 0
    je   .other
    xor  ebx, ebx                        ; its sector 0 through AHCI
    mov  al, 0x25
    mov  r8d, 1
    mov  edi, AH_CMP
    mov  ecx, r13d
    call ah_cmd
    test eax, eax
    jnz  .give
    mov  esi, AH_BOOT
    mov  edi, AH_CMP
    mov  ecx, 128
    repe cmpsd
    jne  .other
    xor  eax, eax                        ; the boot disk
    mov  byte [rel st_bok], 0
    jmp  .set
.other:
    cmp  r12d, ST_DISKS
    jae  .give
    mov  eax, r12d
    inc  r12d
.set:
    lea  rdx, [rel st_kind]
    mov  byte [rdx + rax], 2
    lea  rdx, [rel st_port]
    mov  [rdx + rax], r13b
    inc  dword [rel st_nsata]
    jmp  .pn
.give:
    mov  ecx, r13d
    call ah_giveback
.pn:inc  r13d
    jmp  .p
.x: pop  r13
    pop  r12
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; st_size: dl = disk → rax = sectors (0 when unknown)
st_size:
    push rdx
    push rcx
    movzx edx, dl
    sub  edx, 0x80
    xor  eax, eax
    cmp  edx, ST_DISKS
    jae  .x
    lea  rcx, [rel st_kind]
    movzx ecx, byte [rcx + rdx]
    cmp  ecx, 2
    jne  .u
    lea  rcx, [rel st_port]
    movzx ecx, byte [rcx + rdx]
    lea  rax, [rel ah_size]
    mov  rax, [rax + rcx*8]
    jmp  .x
.u: cmp  ecx, 1
    jne  .x
    mov  rax, [rel xh_scap]
.x: pop  rcx
    pop  rdx
    ret

; ── `disk [check <n>]` ──────────────────────────────────────────────────────
st_cmd:
    push rbx
    push r12
    push r13
    lea  rbx, [rsi + 4]
.sk:cmp  byte [rbx], ' '
    jne  .w
    inc  rbx
    jmp  .sk
.w: cmp  dword [rbx], 'chec'
    je   st_check
    lea  rsi, [rel st_m0]
    call sub_puts
    xor  r12d, r12d
.l: cmp  r12d, ST_DISKS
    jae  .e
    lea  rdx, [rel st_kind]
    movzx r13d, byte [rdx + r12]
    test r13d, r13d
    jz   .n
    lea  rsi, [rel st_m1]
    call sub_puts
    mov  eax, r12d
    add  eax, 0x80
    call st_puthex8
    lea  rsi, [rel st_m_usb]
    cmp  r13d, 1
    je   .k
    lea  rsi, [rel st_m_sata]
.k: call sub_puts
    mov  edx, r12d
    add  edx, 0x80
    call st_size
    call sub_putdec
    lea  rsi, [rel st_m2]
    call sub_puts
    mov  edx, r12d
    add  edx, 0x80
    call st_parts
.n: inc  r12d
    jmp  .l
.e: lea  rsi, [rel st_m3]
    call sub_puts
    mov  eax, [rel ah_errs]
    call sub_putdec
    mov  al, 10
    call sub_putc
    pop  r13
    pop  r12
    pop  rbx
    ret

st_puthex8:                              ; al → "0xNN"
    push rax
    push rsi
    lea  rsi, [rel st_m_0x]
    call sub_puts
    pop  rsi
    pop  rax
    push rax
    shr  al, 4
    call .d
    pop  rax
    and  al, 15
.d: cmp  al, 10
    jb   .dd
    add  al, 'A' - 10 - '0'
.dd:add  al, '0'
    jmp  sub_putc

; st_parts: dl = disk: its sector 0's partitions = the user's claims
st_parts:
    push rbx
    push rcx
    push rdx
    push rdi
    push r12
    mov  r12d, edx
    xor  ebx, ebx
    mov  ecx, 1
    mov  edi, AH_CMP
    mov  al, 0x42
    call st_io
    test eax, eax
    jnz  .x
    cmp  word [AH_CMP + 510], 0xAA55
    jne  .none
    xor  ebx, ebx                        ; 4 MBR entries
    xor  ecx, ecx
.e: mov  edi, ecx
    shl  edi, 4
    add  edi, AH_CMP + 446
    cmp  byte [rdi + 4], 0
    je   .en
    inc  ebx
    lea  rsi, [rel st_m_p]
    call sub_puts
    movzx eax, byte [rdi + 4]
    call st_puthex8
    lea  rsi, [rel st_m_p2]
    call sub_puts
    mov  eax, [rdi + 8]
    call sub_putdec
    lea  rsi, [rel st_m_p3]
    call sub_puts
    mov  eax, [rdi + 12]
    call sub_putdec
    lea  rsi, [rel st_m_p4]
    call sub_puts
.en:inc  ecx
    cmp  ecx, 4
    jb   .e
    test ebx, ebx
    jnz  .x
.none:
    lea  rsi, [rel st_m_np]
    call sub_puts
.x: pop  r12
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; st_check: "check 0xNN|NN": last sector of disk n, pattern, read back, restore
st_check:
    add  rbx, 5
.s: cmp  byte [rbx], ' '
    jne  .h
    inc  rbx
    jmp  .s
.h: cmp  word [rbx], '0x'
    jne  .hx
    add  rbx, 2
.hx:xor  edx, edx
.d: movzx eax, byte [rbx]
    or   al, 0x20
    sub  al, '0'
    cmp  al, 9
    jbe  .v
    sub  al, 'a' - '0' - 10
    cmp  al, 10
    jb   .z
    cmp  al, 15
    ja   .z
.v: shl  edx, 4
    add  edx, eax
    inc  rbx
    jmp  .d
.z: mov  r12d, edx                       ; the disk
    call st_size
    test rax, rax
    jz   .bad
    lea  rbx, [rax - 1]                  ; its last sector: lattice space
    mov  r13, rbx
    xor  ebx, ebx                        ;   unless a partition claims it
    mov  dl, r12b
    mov  ecx, 1
    mov  edi, AH_CMP
    mov  al, 0x42
    call st_io
    test eax, eax
    jnz  .bad
    cmp  word [AH_CMP + 510], 0xAA55
    jne  .free
    xor  ecx, ecx
.pe:mov  edi, ecx
    shl  edi, 4
    add  edi, AH_CMP + 446
    cmp  byte [rdi + 4], 0
    je   .pn
    cmp  byte [rdi + 4], 0xEE            ; GPT: the whole disk is claimed
    je   .claimed
    mov  eax, [rdi + 8]
    mov  edx, [rdi + 12]
    add  rax, rdx
    cmp  r13, rax
    jb   .claimed
.pn:inc  ecx
    cmp  ecx, 4
    jb   .pe
.free:
    mov  rbx, r13
    mov  dl, r12b                        ; keep what is there
    mov  ecx, 1
    mov  edi, AH_SAVE + 0x1000
    mov  al, 0x42
    call st_io
    test eax, eax
    jnz  .bad
    mov  edi, AH_CMP                     ; the pattern: Ω's own numbers
    mov  rax, [rel hw_a]
    mov  edx, HW_PHI32
    mov  ecx, 64
.p: mov  [rdi], rax
    add  rdi, 8
    imul rax, rdx
    inc  rax
    loop .p
    mov  rbx, r13
    mov  dl, r12b
    mov  ecx, 1
    mov  edi, AH_CMP
    mov  al, 0x43
    call st_io
    test eax, eax
    jnz  .bad
    mov  edi, AH_CMP + 0x200             ; read it back
    mov  rbx, r13
    mov  dl, r12b
    mov  ecx, 1
    mov  al, 0x42
    call st_io
    test eax, eax
    jnz  .bad
    mov  esi, AH_CMP
    mov  edi, AH_CMP + 0x200
    mov  ecx, 128
    repe cmpsd
    lea  rsi, [rel st_m_same]
    je   .r
    lea  rsi, [rel st_m_diff]
.r: call sub_puts
    mov  rbx, r13                        ; the old bytes back
    mov  dl, r12b
    mov  ecx, 1
    mov  edi, AH_SAVE + 0x1000
    mov  al, 0x43
    call st_io
    mov  rax, r13
    call sub_putdec
    lea  rsi, [rel st_m_ck2]
    call sub_puts
    jmp  .x
.claimed:
    lea  rsi, [rel st_m_clm]
    call sub_puts
    jmp  .x
.bad:
    lea  rsi, [rel st_m_bad]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

section .rodata
st_m0:    db "[disk] every disk one storage transform of the lattice; partitions = your claims, the rest is lattice space",10,0
st_m1:    db "  ",0
st_m_0x:  db "0x",0
st_m_usb: db " USB, served by this OS: ",0
st_m_sata:db " SATA (AHCI), served by this OS: ",0
st_m2:    db " sectors",10,0
st_m3:    db "  (other firmware disks stay with the firmware) AHCI errors: ",0
st_m_p:   db "    claimed: partition type ",0
st_m_p2:  db " from sector ",0
st_m_p3:  db ", ",0
st_m_p4:  db " sectors",10,0
st_m_np:  db "    no partitions: all of it is lattice space",10,0
st_m_same:db "[disk] check: same bytes back from sector ",0
st_m_diff:db "[disk] check: DIFFERENT bytes back from sector ",0
st_m_ck2: db " (old bytes put back)",10,0
st_m_clm: db "[disk] check: its last sector is claimed by a partition (yours): not touched",10,0
st_m_bad: db "[disk] check: no such disk served by this OS, or it did not answer",10,0

section .bss
alignb 8
ah_abar:     resq 1
ah_size:     resq AH_PORTS
ah_bdf:      resd 1
ah_pi:       resd 1
ah_errs:     resd 1
st_nsata:    resd 1
ah_up:       resb 1
st_kind:     resb ST_DISKS               ; 0 firmware, 1 USB stick, 2 SATA
st_port:     resb ST_DISKS
st_bok:      resb 1

section .text
