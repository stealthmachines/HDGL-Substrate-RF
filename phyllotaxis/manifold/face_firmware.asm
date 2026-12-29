; face_firmware.asm — TempleOS's own code as a face, on the VT-x accelerator of
; face_step (METAL; needs the hatch's BIOS-disk path to read the ISO node).
;
; The face is TempleOS's original, unmodified ISO. It boots from its own
; El Torito boot image inside the face body; it never sees real hardware:
;   * its memory is 512 MB of substrate RAM (EPT), nothing else is mapped:
;     a touch outside it stops the face and says where (an MMIO node to add);
;   * its "BIOS" is face firmware: each real-mode interrupt vector is a stub
;     that reports to the substrate (port 0xE8) and returns; the substrate
;     answers from its Omega nodes: screen (INT 10h teletype → console),
;     CD (INT 13h reads from the ISO node, 2048-byte sectors), memory map
;     (INT 15h E820), keys (INT 16h: the typed queue), time (INT 1Ah: lattice ticks);
;   * every port it touches exits: 0xE9 console, 0xEA lattice, anything else
;     is listed (the devices still to be given as nodes) and reads all-ones;
;   * CPUID shows no VMX; MSRs are answered from the face's own state (EFER
;     in the VMCS), never written to the machine.
; Each lattice tick the substrate ticks first, then the face runs until the
; VMX preemption timer or a HLT hands the core back.
;
;   moire templeos [ticks]     the ISO node is on the boot drive at LBA 81920
;                              (put there over Ethernet: install_image_to_disk
;                              (0x80, iso, start_lba=81920))

TF_ISO_LBA  equ 81920                    ; 512-byte sectors on the boot drive
TF_ISO2_LBA equ 4194304
TF_IX_LBA   equ 4190208                  ; the stick's ISO list: plain text, 8 sectors,
                                         ;   one line each: name, first LBA, bytes                  ; a second ISO (up to 96 MB) at 2 GB on the
                                         ;   stick, clear of the snapshot, black box,
                                         ;   senses and block store (which end by
                                         ;   LBA 2,235,392): 'moire templeos iso2'
TF_ISO      equ 0x08000000               ; ISO node in substrate RAM (≤ 96 MB, to TF_INNK)
TF_ISOMAX   equ 0x06000000
TF_ISOB     equ TF_ISO + TF_ISOMAX - 0x100000   ; its last MB: a window for the rest
TF_ISOLD    equ (TF_ISOMAX - 0x100000) / 512    ;   of a bigger ISO, read from the stick
                                         ;   as the face asks (Windows, PBS: no cap)
TF_GRAM     equ 0x10000000               ; the face's 512 MB (host physical)
TF_GSIZE    equ 0x25000000               ; 592 MB: 528 for TempleOS, 64 for our OS
TF_INNER    equ 0x21000000               ; guest: our own OS inside TempleOS (top 64 MB, kept from it)
TF_INNSZ    equ 0x04000000
TF_INNLBA   equ 1024                     ; the inner OS on the stick (64 KB at most)
TF_INNSEC   equ 128
TF_INNK     equ 0x0E000000               ; substrate RAM: the inner OS kept from this boot's read
TF_TYPE_ROUNDS equ 600                   ; `moire templeos type`: face rounds, then it returns
TF_SLICE    equ 0x40000                 ; preemption timer per share
TF_FW       equ 0xF0000                  ; firmware stubs (guest physical)
TF_PD3      equ 0x0CC9000                ; EPT: guest 3..4 GB
TF_PTFEC    equ 0x0CCA000
TF_PTFEE    equ 0x0CCB000
TF_IOAPIC   equ 0x0CCC000                ; the face's IO-APIC page (guest 0xFEC00000)
TF_LAPIC    equ 0x0CCD000                ; the face's APIC page (guest 0xFEE00000)
TF_HPET     equ 0x0CCE000                ; the face's HPET page (guest 0xFED00000)
TF_HPET_STEP equ 14318                   ; HPET counts per lattice tick: face time, 1 ms a tick

; tf_ixread: the stick's ISO list into tf_ixbuf (0-terminated) → CF if unreadable
tf_ixread:
    push rax
    push rcx
    push rdi
    mov  eax, TF_IX_LBA
    mov  ecx, 8
    lea  rdi, [rel tf_ixbuf]
    call disk_read
    mov  byte [rel tf_ixbuf + 4095], 0
    test eax, eax
    jz   .ok
    lea  rsi, [rel tf_m_ixno]
    call sub_puts
    pop  rdi
    pop  rcx
    pop  rax
    stc
    ret
.ok:cmp  dword [rel tf_ixbuf], 'ISOS'    ; written by drop-iso: its first word
    je   .y
    lea  rsi, [rel tf_m_ixno]
    call sub_puts
    pop  rdi
    pop  rcx
    pop  rax
    stc
    ret
.y: pop  rdi
    pop  rcx
    pop  rax
    clc
    ret

; tf_ixfind: rsi = a name (to a space or the end) → eax = its first LBA, rsi past
; the name; CF (said) if it isn't in the list. A line: "name lba bytes"
tf_ixfind:
    push rbx
    push rcx
    push rdx
    push rdi
    mov  rbx, rsi
    call tf_ixread
    jc   .no
    lea  rdi, [rel tf_ixbuf]
.ln:mov  al, [rdi]                       ; the next line
    test al, al
    jz   .nf
    mov  rsi, rbx
    mov  rdx, rdi
.cm:mov  al, [rsi]
    cmp  al, ' '
    je   .end
    test al, al
    jz   .end
    cmp  al, [rdx]
    jne  .sk
    inc  rsi
    inc  rdx
    jmp  .cm
.end:cmp byte [rdx], ' '                 ; the whole name, not a part of one
    jne  .sk
    mov  rcx, rsi
    lea  rsi, [rdx + 1]
    call hz_dec
    jc   .sk
    mov  rsi, rcx
    pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    clc
    ret
.sk:mov  al, [rdi]                       ; not this line
    inc  rdi
    test al, al
    jz   .nf
    cmp  al, 10
    jne  .sk
    jmp  .ln
.nf:lea  rsi, [rel tf_m_ixnf]
    call sub_puts
.no:pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    stc
    ret

; tf_load_iso: read the ISO node from the boot drive into TF_ISO.
; eax = sectors (2048 B) found, 0 if no ISO there.
tf_load_iso:
    push rbx
    push r12
    push r13
    xor  r12d, r12d                      ; 512-byte sectors loaded
    mov  r13d, 128                       ; first: 64 KB: PVD, boot record, catalog, boot image
.l:                                      ; through the hardware gate
    mov  eax, [rel tf_isolba]            ; 0: the first ISO (TempleOS's)
    test eax, eax
    jnz  .lb
    mov  eax, TF_ISO_LBA
.lb:add  eax, r12d
    mov  ecx, r13d
    mov  edi, r12d
    shl  edi, 9
    add  edi, TF_ISO
    call disk_read
    test eax, eax
    jnz  .end
    add  r12d, r13d
    cmp  r12d, 128
    jne  .sz
    ; first piece in: is it an ISO? size from the PVD (sector 16)
    cmp  dword [TF_ISO + 16*2048 + 1], 'CD00'
    jne  .none
    mov  eax, [TF_ISO + 16*2048 + 80]    ; volume space size (2048-B blocks)
    shl  eax, 2                          ; → 512-B sectors (the whole disc)
    mov  [rel tf_iso_sec], eax
    cmp  eax, TF_ISOMAX / 512            ; in memory: all of it, or the first
    jbe  .ok                             ;   95 MB and the rest read as asked
    mov  eax, TF_ISOLD
.ok:mov  [rel tf_iso_ld], eax
    mov  r13d, 512
.sz:
    mov  eax, [rel tf_iso_ld]
    sub  eax, r12d
    jbe  .end
    cmp  eax, r13d
    jae  .l
    mov  r13d, eax
    jmp  .l
.none:
    xor  r12d, r12d
.end:
    mov  eax, r12d
    shr  eax, 2
    pop  r13
    pop  r12
    pop  rbx
    ret

; tf_isoptr: eax = first 2048-B block, ecx = blocks → rsi = them in memory
; (the part read at the start, or read now from the stick into the window,
; up to 512 blocks), ecx kept. CF if past the disc or the stick refuses.
tf_isoptr:
    push rax
    push rbx
    push rcx
    push rdx
    push rdi
    mov  edx, [rel tf_iso_sec]
    shr  edx, 2                          ; blocks on the disc
    mov  ebx, eax
    add  rbx, rcx
    cmp  rbx, rdx
    ja   .no
    mov  edx, [rel tf_iso_ld]
    shr  edx, 2                          ; blocks in memory
    cmp  ebx, edx
    ja   .rd
    mov  esi, eax
    shl  rsi, 11
    add  rsi, TF_ISO
    jmp  .ok
.rd:cmp  ecx, 512                        ; the window: from the stick
    ja   .no
    mov  ebx, eax                        ; 512-B sectors from here
    shl  rbx, 2
    mov  eax, [rel tf_isolba]
    test eax, eax
    jnz  .lb
    mov  eax, TF_ISO_LBA
.lb:add  rbx, rax
    shl  ecx, 2                          ; sectors to read, 512 at a time
    mov  edi, TF_ISOB
.p: mov  edx, ecx
    cmp  edx, 512
    jbe  .q
    mov  edx, 512
.q: push rcx
    push rdx
    mov  rax, rbx
    mov  ecx, edx
    call disk_read
    pop  rdx
    pop  rcx
    test eax, eax
    jnz  .no
    add  rbx, rdx
    mov  eax, edx
    shl  eax, 9
    add  edi, eax
    sub  ecx, edx
    jnz  .p
    mov  esi, TF_ISOB
.ok:pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    clc
    ret
.no:pop  rdi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    stc
    ret

; tf_isofp: the ISO node's fingerprint, the same mix as tests/isofp.asm:
; phimix("TempleOS face release", the volume) → 16 bytes, checked against the
; release pinned here (TempleOS V5.03, 17,350,656 bytes). Prints the verdict.
TF_FP_LO    equ 0xBBE4629C2E8D8B5B       ; 5B8B8D2E9C62E4BB 134D3EBF9E7E18B4
TF_FP_HI    equ 0xB4187E9EBF3E4D13
tf_isofp:
    push rbx
    mov  ecx, [TF_ISO + 16*2048 + 80]
    shl  rcx, 11
    cmp  rcx, TF_ISOMAX
    jbe  .n
    mov  ecx, TF_ISOMAX
.n: mov  edx, TF_ISO
    lea  rdi, [rel tf_fpkey]
    mov  esi, tf_fpkeyn
    lea  rax, [rel tf_fp]
    mov  [rel zh_out], rax
    mov  qword [rel zh_olen], 16
    call zh_phimix
    lea  rsi, [rel tf_m_fp]
    call sub_puts
    xor  ecx, ecx
.h: push rcx
    lea  rdx, [rel tf_fp]
    movzx ebx, byte [rdx + rcx]
    mov  eax, ebx
    shr  eax, 4
    call .dig
    mov  eax, ebx
    and  eax, 15
    call .dig
    pop  rcx
    inc  ecx
    cmp  ecx, 16
    jb   .h
    mov  rax, TF_FP_LO
    cmp  [rel tf_fp], rax
    jne  .no
    mov  rax, TF_FP_HI
    cmp  [rel tf_fp + 8], rax
    jne  .no
    lea  rsi, [rel tf_m_fpok]
    jmp  .m
.no:lea  rsi, [rel tf_m_fpno]
.m: call sub_puts
    pop  rbx
    ret
.dig:
    add  al, '0'
    cmp  al, '9'
    jbe  .d
    add  al, 7
.d: jmp  sub_putc

; tf_inner: rsi = command for our OS inside TempleOS. It goes into the face's
; reserved region; TempleOS is typed the one line that calls it and prints
; what it said. eax = 0 if there is no kept face or no inner OS.
tf_inner:
    cmp  byte [rel vx_alive], 0
    je   .nf
    cmp  byte [rel tf_inn_ok], 0
    je   .ni
.sp:cmp  byte [rsi], ' '
    jne  .c
    inc  rsi
    jmp  .sp
.c: mov  edi, TF_GRAM + TF_INNER
    mov  ecx, 4095
.l: lodsb
    stosb
    test al, al
    jz   .t
    loop .l
    mov  byte [rdi], 0
.t: cmp  byte [TF_GRAM + TF_INNER], 0  ; no command: (re)teach Hdgl() too
    je   .t1
    cmp  byte [rel tf_inn_def], 0      ; first time in this face: teach TempleOS
    jne  .t2                             ; Hdgl("<command>"); for its own prompt
.t1:mov  byte [rel tf_inn_def], 1
    lea  rsi, [rel tf_m_def]
    call tf_type
.t2:lea  rsi, [rel tf_m_call]
    call tf_type
    mov  eax, 1
    ret
.nf:lea  rsi, [rel tf_m_innf]
    jmp  .m
.ni:lea  rsi, [rel tf_m_inni]
.m: call sub_puts
    xor  eax, eax
    ret

; tf_sql_out: an sql line the OS inside TempleOS handed out goes to the
; HDGL-SQL store on the boot disk (the same store as this OS's `sql`); the
; answer goes back into the face at 0x21010000 for its `sql` to print.
tf_sql_out:
    mov  ecx, [rel tf_sqlgo]
    jrcxz .x
    mov  dword [rel tf_sqlgo], 0
    push rbx
    push r12
    lea  rsi, [rel tf_m_sqlq]
    call sub_puts
    lea  rsi, [rel tf_sqlq]
    call sub_puts
    mov  al, 10
    call sub_putc
    lea  rsi, [rel tf_sqlq]
    call rf_sql                          ; answer captured in rf_sqlout
    test eax, eax
    jnz  .a
    lea  rsi, [rel tf_m_sqlno]
    lea  rdi, [rel rf_sqlout]
.cp:lodsb
    stosb
    test al, al
    jnz  .cp
.a: lea  rsi, [rel rf_sqlout]
    mov  edi, TF_GRAM + TF_INNER + 0x10000
.c2:lodsb
    stosb
    test al, al
    jnz  .c2
    lea  rsi, [rel rf_sqlout]
    call sub_puts
    pop  r12
    pop  rbx
.x: ret

; tf_say_out: after a share, a say frame the OS inside sealed goes on the
; cable, twice, as it is (the words stay sealed with the inner OS's secret)
tf_say_out:
    mov  ecx, [rel tf_saylen]
    jrcxz .x
    mov  dword [rel tf_saylen], 0
    mov  [rel say_pktlen], ecx
    lea  rsi, [rel tf_sayq]
    lea  rdi, [rel rf_plain]
    rep  movsb
    lea  rsi, [rel tf_m_said]
    call sub_puts
    call say_tx
.x: ret

; tf_load_inner: read our own OS (the build that runs inside TempleOS) from
; the boot drive into TF_INNK, once per boot. eax = 1 if its mark is there.
tf_load_inner:                           ; through the hardware gate
    mov  eax, TF_INNLBA
    mov  ecx, TF_INNSEC
    mov  edi, TF_INNK
    call disk_read
    test eax, eax
    mov  eax, 0
    jnz  .x
    mov  rax, 'HDGLINN1'
    cmp  [TF_INNK + 8], rax
    sete al
    movzx eax, al
.x: mov  [rel tf_inn_ok], al
    ret

; tf_prepare: the face body for TempleOS: memory, firmware, boot image.
; eax = 1 if ready.
tf_prepare:
    push rbx
    ; the face's memory starts clean
    mov  rdi, TF_GRAM
    mov  rcx, TF_GSIZE / 8
    xor  eax, eax
    rep  stosq
    ; IVT: vector v → F000:(v*8); stub = push ax / mov al,v / out 0xE8,al / pop ax / iret
    xor  ecx, ecx
.iv:
    lea  eax, [rcx*8]
    mov  [TF_GRAM + rcx*4], ax           ; offset
    mov  word [TF_GRAM + rcx*4 + 2], 0xF000
    lea  rdi, [TF_GRAM + TF_FW + rcx*8]
    mov  byte [rdi], 0x50
    mov  byte [rdi + 1], 0xB0
    mov  [rdi + 2], cl
    mov  word [rdi + 3], 0xE8E6
    mov  byte [rdi + 5], 0x58
    mov  byte [rdi + 6], 0xCF
    mov  byte [rdi + 7], 0x90
    inc  ecx
    cmp  ecx, 256
    jb   .iv
    mov  word [TF_GRAM + 0x413], 639     ; BDA: base memory in KB
    mov  word [TF_GRAM + 0x400], 0x3F8   ; BDA: its first serial port (face_nodes)
    mov  word [rel tf_vbm], 0            ; text, until it asks for the picture
    call fc_face                         ; this face's own colours
    mov  byte [rel gx_hi], 0             ; RAM above 4 GB: stepped faces only
    cmp  byte [rel tf_gxreq], 0          ;   (VT-x's EPT does not carry it)
    je   .nh
    call tf_himap
.nh:
    mov  byte [TF_GRAM + 0x4F1], 0xC5
    mov  [TF_GRAM + 0x4F2], al
    mov  [TF_GRAM + 0x4F3], ah
    mov  byte [rel tf_inn_def], 0
    ; our OS inside it: a fresh copy in its reserved top 64 MB (a fresh face =
    ; a fresh sandbox; a kept face keeps the sandbox's state)
    cmp  byte [rel tf_inn_ok], 0
    je   .ni
    mov  esi, TF_INNK
    mov  edi, TF_GRAM + TF_INNER + 0x100000
    mov  ecx, TF_INNSEC * 128
    rep  movsd
.ni:
    ; El Torito boot catalog → boot image at 0000:7C00
    mov  eax, [TF_ISO + 17*2048 + 0x47]  ; catalog LBA
    shl  eax, 11
    lea  rsi, [rax + TF_ISO + 32]        ; initial/default entry
    cmp  byte [rsi], 0x88
    jne  .no
    movzx ecx, word [rsi + 6]            ; 512-byte virtual sectors
    mov  eax, [rsi + 8]                  ; image LBA (2048-B)
    shl  eax, 11
    lea  rsi, [rax + TF_ISO]
    mov  edi, TF_GRAM + 0x7C00
    shl  ecx, 9
    rep  movsb
    mov  eax, 1
    jmp  .x
.no:
    xor  eax, eax
.x: pop  rbx
    ret

; EPT for the face's 512 MB: 2 MB pages, write-back
tf_ept:
    mov  edi, VX_EPT
    xor  eax, eax
    mov  ecx, 3 * 1024
    rep  stosd
    mov  qword [VX_EPT], VX_EPT + 0x1000 + 7
    mov  qword [VX_EPT + 0x1000], VX_EPT + 0x2000 + 7
    mov  rax, TF_GRAM | 7 | (6 << 3) | (1 << 7)
    xor  ecx, ecx
.p: mov  [VX_EPT + 0x2000 + rcx*8], rax
    add  rax, 0x200000
    inc  ecx
    cmp  ecx, TF_GSIZE >> 21
    jb   .p
    ; the face's own APIC and IO-APIC: two pages of substrate RAM at the
    ; addresses the face looks for them (never the machine's chips)
    mov  edi, TF_PD3
    xor  eax, eax
    mov  ecx, 6 * 1024
    rep  stosd
    mov  qword [VX_EPT + 0x1000 + 3*8], TF_PD3 + 7
    mov  qword [TF_PD3 + 0x1F6*8], TF_PTFEC + 7
    mov  qword [TF_PD3 + 0x1F7*8], TF_PTFEE + 7
    mov  qword [TF_PTFEC], TF_IOAPIC | 7 | (6 << 3)
    mov  qword [TF_PTFEE], TF_LAPIC | 7 | (6 << 3)
    mov  qword [TF_PTFEC + 0x100*8], TF_HPET | 7 | (6 << 3)
    mov  dword [TF_HPET], 0x8086A201          ; HPET: 3 timers, 64-bit counter, legacy route
    mov  dword [TF_HPET + 4], 69841279        ; period in fs (14.318 MHz)
    mov  dword [TF_LAPIC + 0x30], 0x00050014   ; version, 6 LVTs
    mov  dword [TF_LAPIC + 0xF0], 0xFF         ; spurious, APIC off until the face turns it on
    mov  eax, 0x10000                          ; LVTs masked
    mov  [TF_LAPIC + 0x320], eax
    mov  [TF_LAPIC + 0x330], eax
    mov  [TF_LAPIC + 0x340], eax
    mov  [TF_LAPIC + 0x350], eax
    mov  [TF_LAPIC + 0x360], eax
    mov  [TF_LAPIC + 0x370], eax
    mov  dword [TF_IOAPIC + 0x10], 0x00170011  ; version 0x11, 24 entries
    ret

; ── each face its own colours (Josef 2026-12-22) ────────────────────────────
; Text, background and cursor, each one of the 16, taken in sequential order
; as each face is created: face n gets the n-th combination (counting the
; background fastest, then the text, then the cursor) whose text stands well
; off its background (luma apart >= 125 of 255) and whose cursor stands off
; the background too (>= 100) and is neither of the other two. Immutable rfOS
; is face 0. 388 combinations pass; past them the order starts again. No cap
; on the faces: each name created gets the next one, for this boot.
FC_TAB  equ 0x36B50000                   ; 16 bytes a face: its name (8)
FC_MAX  equ 4096

; fc_face: td_name → al = (background << 4) | text, ah = cursor
fc_face:
    push rdx
    mov  rdx, [rel td_name]
    call fc_facek
    pop  rdx
    ret
; fc_facek: rdx = the face's name (8 bytes) → al, ah as fc_face
fc_facek:
    push rbx
    push rcx
    push rdx
    xor  ebx, ebx
.f: cmp  ebx, [rel fc_n]
    jae  .new
    mov  rcx, rbx
    shl  rcx, 4
    cmp  [FC_TAB + rcx], rdx
    je   .got
    inc  ebx
    jmp  .f
.new:
    cmp  ebx, FC_MAX
    jae  .got
    mov  rcx, rbx
    shl  rcx, 4
    mov  [FC_TAB + rcx], rdx
    inc  dword [rel fc_n]
.got:
    lea  ecx, [rbx + 1]                  ; face 0 is immutable rfOS
    call fc_pal
    pop  rdx
    pop  rcx
    pop  rbx
    ret

; fc_pal: ecx = face number → al = (background << 4) | text, ah = cursor
fc_pal:
    push rbx
    push rdx
    push rsi
    push rdi
    lea  rsi, [rel fc_luma]
    xor  edi, edi                        ; k: background, text, cursor
.k: mov  ebx, edi
    and  ebx, 15
    mov  edx, edi
    shr  edx, 4
    and  edx, 15
    test edx, edx                        ; green over black is immutable rfOS's
    jnz  .gk                             ;   alone: never a face's (Josef
    cmp  ebx, 2                          ;   2026-12-24)
    je   .no
    cmp  ebx, 10
    je   .no
.gk:
    mov  al, [rsi + rdx]
    sub  al, [rsi + rbx]
    jnc  .a1
    neg  al
.a1:cmp  al, 125
    jb   .no
    mov  eax, edi
    shr  eax, 8
    and  eax, 15
    cmp  eax, edx
    je   .no
    cmp  eax, ebx
    je   .no
    mov  al, [rsi + rax]
    sub  al, [rsi + rbx]
    jnc  .a2
    neg  al
.a2:cmp  al, 100
    jb   .no
    test ecx, ecx                        ; the n-th that passes
    jz   .yes
    dec  ecx
.no:inc  edi
    and  edi, 0xFFF                      ; all 4096 seen: round again
    jmp  .k
.yes:
    mov  eax, ebx
    shl  eax, 4
    or   eax, edx
    mov  edx, edi
    shr  edx, 8
    mov  ah, dl
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rbx
    ret

fc_luma: db 0, 19, 100, 119, 51, 70, 101, 170, 85, 104, 185, 204, 136, 155, 236, 255; tf_bhold: ecx ms of a both page held, TempleOS stepped all the while with
; the machine's keyboard and mouse (the run loop's own round, without the
; store's turns, which wait for the loop). Ends early on Scroll Lock or when
; the face ends. Every register kept; the gate's capture is off meanwhile.
tf_bhold:
    push rax
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    push rbp
    push r8
    push r9
    push r10
    push r11
    push r12
    push r13
    push r14
    push r15
    movzx eax, byte [rel io_lcap]
    push rax
    mov  byte [rel io_lcap], 0
    mov  eax, ecx
    mul  qword [rel hz_tscms]
    mov  rbx, rax                        ; the hold, in CPU counts
    rdtsc
    shl  rdx, 32
    or   rax, rdx
    add  rbx, rax                        ; until this count
    xor  r12d, r12d
.l: cmp  byte [rel tf_stop], 0
    jne  .x
    cmp  dword [rel fs_body + FB_STATE], 2
    je   .x
    OVTICK                               ; the overlord hatch answers meanwhile
    call tf_tick
    call tf_phys
    call usb_poll
    cmp  byte [rel tf_stop], 0
    jne  .x
    lea  rdi, [rel fs_body]
    mov  ecx, 1
    call face_step
    inc  r12d
    call tf_view
    cmp  byte [rel xh_ndev], 0
    je   .t
    call xh_draw
.t: rdtsc
    shl  rdx, 32
    or   rax, rdx
    cmp  rax, rbx
    jb   .l
.x: call tf_view
    pop  rax
    mov  [rel io_lcap], al
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  r11
    pop  r10
    pop  r9
    pop  r8
    pop  rbp
    pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    pop  rax
    ret

; ── moire templeos ──────────────────────────────────────────────────────────
tf_cmd:
    cmp  byte [rel ld_on], 0             ; the stepper is one: a face that holds
    je   .l0                             ;   the adapter gives it back first
    call [LD_BASE + LD_OFF]
.l0:push rbx
    push r12
    push r13
    mov  byte [rel tf_full], 0
    call bb_init                         ; the black box (once per boot)
    mov  rax, rsi                        ;   this line's first word, on the stick
.bw:cmp  byte [rax], ' '                 ;   before anything runs
    jne  .bv
    inc  rax
    jmp  .bw
.bv:mov  eax, [rax]
    xor  edx, edx
    mov  cx, BB_LINE
    call bb_ev
    call bb_out
    xor  r13d, r13d                      ; 1: start a fresh face
    mov  ebx, -1
    mov  byte [rel tf_hd], 0
    mov  al, [rel tf_rfgo]               ; moire rfos (face_rfos.asm): 1 boot it
    mov  byte [rel tf_rfgo], 0           ;   from its C:, 2 run the kept one
    mov  [rel tf_rfnow], al
    test al, al
    jnz  .rf
    call rf_temple                       ; TempleOS: its own C: (not rfOS's)
    jmp  .sp
.rf:cmp  al, 1
    jne  .sp
    mov  r13d, 1
    mov  byte [rel tf_hd], 1
.sp:cmp  byte [rsi], ' '
    jne  .w
    inc  rsi
    jmp  .sp
.w: cmp  dword [rsi], 'boot'             ; "boot": a fresh face started from its
    jne  .w1                             ;   own C: (its boot sector, DL = 0x80)
    mov  r13d, 1                         ;   instead of the CD
    mov  byte [rel tf_hd], 1
    add  rsi, 4
    jmp  .sp
.w1:cmp  dword [rsi], 'isos'             ; "isos": the stick's ISO list, as written
    jne  .w1l
    call tf_ixread
    jc   .x
    lea  rsi, [rel tf_ixbuf]
    call sub_puts
    jmp  .x
.w1l:cmp dword [rsi], 'iso '             ; "iso <name>": that ISO from the list
    jne  .w1i
    add  rsi, 4
    lea  rdi, [rel sn_rnm]               ; its save's rider: <name>.save
    mov  ecx, 10
.nm:mov  dl, [rsi]
    cmp  dl, ' '
    jbe  .nm1
    mov  [rdi], dl
    inc  rsi
    inc  rdi
    loop .nm
.nm1:sub rsi, 10
    add  rsi, rcx
    mov  dword [rdi], '.sav'
    mov  word [rdi + 4], 'e'
    call tf_ixfind
    jc   .x
    sub  rsi, 4                          ;   rsi is past the name already
    jmp  .i3
.w1i:cmp dword [rsi], 'iso2'             ; "iso2" / "iso1": which ISO the next
    je   .i2                             ;   fresh face boots (read anew)
    cmp  dword [rsi], 'iso1'
    jne  .w1x
    xor  eax, eax
    jmp  .i1
.i2:mov  dword [rel sn_rnm], 'iso2'
    mov  dword [rel sn_rnm + 4], '.sav'
    mov  word [rel sn_rnm + 8], 'e'
    mov  eax, TF_ISO2_LBA
    jmp  .i3
.i1:mov  byte [rel sn_rnm], 0            ; TempleOS's own: templeos.save
.i3:mov  [rel tf_isolba], eax
    mov  byte [rel tf_iso_ok], 0
    mov  r13d, 1
    add  rsi, 4
    jmp  .sp
.w1x:cmp dword [rsi], 'self'             ; "self": as both, but the gate's words
    jne  .w1o                            ;   are TempleOS's own memory while it
    mov  byte [rel tf_both], 1           ;   compiles itself, not the ISO's bytes
    mov  byte [rel tf_self], 1
    jmp  .w1b
.w1o:
    cmp  dword [rsi], 'both'             ; "both": gateless, and the gate beside
    jne  .w1g                            ;   it on the same ISO (face_holyc.asm)
    mov  byte [rel tf_both], 1
    mov  byte [rel tf_self], 0
    jmp  .w1b
.w1g:
    cmp  dword [rsi], 'gate'             ; "gateless": a fresh face, stepped by
    jne  .w1n                            ;   rfOS itself (face_gateless.asm), no VT-x
    mov  byte [rel tf_both], 0
    mov  byte [rel tf_self], 0
.w1b:
    mov  r13d, 1
    mov  byte [rel tf_gxreq], 1
.w1s:inc  rsi
    cmp  byte [rsi], ' '
    je   .sp
    cmp  byte [rsi], 0
    jne  .w1s
    jmp  .sp
.w1n:
    cmp  word [rsi], 'ne'                ; "new": a fresh face even if one is kept
    jne  .w2
    mov  byte [rel tf_both], 0
    mov  byte [rel tf_self], 0
    cmp  byte [rsi + 2], 'w'
    jne  .w2
    mov  r13d, 1
    add  rsi, 3
    jmp  .sp
.w2:cmp  dword [rsi], 'type'             ; "type <text>": keys for the face, then run
    jne  .w4
    add  rsi, 4
    cmp  byte [rsi], ' '
    jne  .t0
    inc  rsi
.t0:call tf_type
    mov  ebx, TF_TYPE_ROUNDS             ; it returns after these rounds
    jmp  .go
.w4:cmp  dword [rsi], 'inne'             ; "inner [cmd]": our OS inside TempleOS runs cmd
    jne  .w4b
    cmp  byte [rsi + 4], 'r'
    jne  .w4b
    add  rsi, 5
    call tf_inner
    test eax, eax
    jz   .x
    mov  ebx, 3000
    jmp  .go
.w4b:
    cmp  dword [rsi], 'disk'             ; "disk [reset]": TempleOS's C: in HDGL-SQL
    jne  .w4l
    add  rsi, 4
    call td_cmd
    jmp  .x
.w4l:
    cmp  dword [rsi], 'keep'             ; "keep on|off": a checkpoint a minute
    jne  .w4k
    add  rsi, 4
    call ck_cmd
    jmp  .x
.w4k:
    cmp  dword [rsi], 'save'             ; "save": the whole session to the stick
    jne  .w4s
    call sn_save
    jmp  .x
.w4s:
    cmp  dword [rsi], 'rest'             ; "restore": it comes back after a reboot
    jne  .w4v
    call sn_restore
    jmp  .x
.w4v:
    cmp  dword [rsi], 'live'             ; "live": keyboard and mouse go to the
    jne  .w4c                            ; face until Scroll Lock
    mov  byte [rel tf_both], 0           ; (TempleOS's whole screen: the gate
    lea  rsi, [rel tf_m_live]            ;   beside it rests; "both" again resumes it)
    call sub_puts
    call usb_on                          ; USB keyboards and mice: read by this OS
    mov  ebx, 0x7FFFFFFF                 ;   (the firmware carries no USB mouse)
    mov  byte [rel tf_full], 1
    jmp  .go
.w4c:
    cmp  dword [rsi], 'off' | (0 << 24)  ; "off": the whole screen back to the console
    jne  .w3x
    call tf_view_off
    jmp  .x
.w3x:
.w3:cmp  dword [rsi], 'scre'             ; "screen": show it, no ticks
    jne  .num
    xor  ebx, ebx
    mov  byte [rel tf_full], 1
    jmp  .go
.num:
    call rf_parse_num
    mov  ebx, eax
.go:
    cmp  ebx, -1
    jne  .n
    mov  ebx, 2000
    cmp  byte [rel tf_both], 0           ; both: runs until Scroll Lock, like
    je   .n                              ;   live, the keyboard and mouse given
    call usb_on                          ;   to TempleOS (USB read by this OS)
    mov  ebx, 0x7FFFFFFF
.n:
    test r13d, r13d
    jnz  .fresh
    cmp  byte [rel vx_alive], 0
    je   .fresh
    xor  eax, eax                        ; the kept face is the other OS: a fresh one
    cmp  byte [rel tf_rfnow], 0
    setne al
    cmp  al, [rel tf_kind]
    jne  .fresh
    ; resume the kept face: same VMCS, memory, nodes, keys
    mov  byte [rel tf_quiet], 1
    mov  byte [rel tf_mode], 1
    cmp  dword [rel fs_body + FB_BACK], FB_GX
    jne  .rvx                            ; a kept stepped face: it goes on in
    mov  byte [rel gx_on], 1             ;   rfOS's own record, as it was left
    mov  byte [rel tf_gxreq], 1
    jmp  .run
.rvx:
    mov  byte [rel vx_keep], 1
    lea  rdi, [rel fs_body]
    call vx_open
    mov  byte [rel vx_keep], 0
    test eax, eax
    jnz  .run
    mov  byte [rel tf_mode], 0
    lea  rsi, [rel tf_m_novmx]
    call sub_puts
    jmp  .x
.fresh:
    mov  eax, [rel fp_cur]               ; the face it is started in (F12 levels)
    mov  [rel fp_tpar], eax
    xor  eax, eax
    cmp  byte [rel tf_rfnow], 0
    setne al
    mov  [rel tf_kind], al
    mov  byte [rel tf_quiet], 0
    test ebx, ebx
    jnz  .f1
    mov  ebx, 2000                       ; "screen" with no face yet: start one
.f1:
    lea  rsi, [rel tf_m0]
    call sub_puts
    cmp  byte [rel tf_iso_ok], 0          ; the ISO node is read once per boot: it stays in
    je   .ld                              ; substrate RAM (no firmware disk call after a face run)
    lea  rsi, [rel tf_m_isok]
    call sub_puts
    mov  eax, [rel tf_iso_sec]
    shr  eax, 2                          ; in 2048-byte sectors, as the first read says
    jmp  .iso
.ld:
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jz   .ld0
    push rax
    call tf_isofp
    call tf_load_inner
    pop  rax
    jmp  .iso
.ld0:
    lea  rsi, [rel tf_m_noiso]
    call sub_puts
    jmp  .x
.iso:
    push rax
    lea  rsi, [rel tf_m1]
    call sub_puts
    pop  rax
    call sub_putdec
    lea  rsi, [rel tf_m2]
    call sub_puts
    mov  eax, [rel tf_isolba]            ; where it was read: the list's place,
    test eax, eax                        ;   or TempleOS's own at LBA 81920
    jnz  .lb2
    mov  eax, TF_ISO_LBA
.lb2:call sub_putdec
    lea  rsi, [rel tf_m2b]
    call sub_puts
    call td_load                         ; its C: out of HDGL-SQL (once per boot)
    cmp  byte [rel tf_gxreq], 0          ; gateless, with TempleOS's field open:
    je   .nfi                            ;   its disk is what the field reads out
    cmp  byte [rel ft_on], 0
    je   .nfi
    call gx_iso
.nfi:
    call tf_prepare
    test eax, eax
    jz   .pp0
    cmp  byte [rel tf_inn_ok], 0
    je   .prep
    lea  rsi, [rel tf_m_inn]
    call sub_puts
    jmp  .prep
.pp0:
    lea  rsi, [rel tf_m_noboot]
    call sub_puts
    jmp  .x
.prep:
    cmp  byte [rel tf_hd], 0             ; booting from C:: its sector 0 at 0:7C00
    je   .prep2
    xor  eax, eax
    mov  edi, TF_GRAM + 0x7C00
    call td_read
    cmp  word [TF_GRAM + 0x7DFE], 0xAA55
    je   .prep2
    lea  rsi, [rel tf_m_nohd]
    call sub_puts
    jmp  .x
.prep2:
    ; the body: real mode at 0000:7C00, DL = the CD (or C: for "boot")
    lea  rdi, [rel fs_body]
    mov  ecx, FB_SZ / 4
    xor  eax, eax
    rep  stosd
    mov  qword [rel fs_body + FB_MEM], TF_GRAM
    mov  word [rel fs_body + FB_IP], 0x7C00
    mov  word [rel fs_body + FB_SP], 0x7C00
    mov  dword [rel tf_nports], 0        ; each fresh face starts with fresh nodes
    mov  dword [rel tf_nmsr], 0
    call tfn_reset
    lea  rdi, [rel fs_body]
    mov  byte [rel tf_mode], 1
    cmp  byte [rel tf_gxreq], 0
    je   .vxo
    call gx_open                         ; the gateless gate: rfOS's own record
    call tf_ept                          ; (its APIC, IO-APIC and HPET pages)
    lea  rsi, [rel tf_m_gx]
    call sub_puts
    mov  qword [rel vx_g + 16], 0xE0     ; DL: the CD drive
    cmp  byte [rel tf_hd], 0
    je   .gdl
    mov  qword [rel vx_g + 16], 0x80
.gdl:
    mov  dword [rel fs_body + FB_BACK], FB_GX
    cmp  byte [rel tf_both], 0
    je   .run
    lea  rsi, [rel tf_m_both]
    cmp  byte [rel tf_self], 0
    je   .gdm
    lea  rsi, [rel tf_m_self]
.gdm:
    call sub_puts
    call hz_bopen
    jmp  .run
.vxo:
    call vx_open
    test eax, eax
    jnz  .vx
    mov  byte [rel tf_mode], 0
    lea  rsi, [rel tf_m_novmx]
    call sub_puts
    jmp  .x
.vx:
    call tf_ept
    VMW  0x4004, 0xFFFFFFFF              ; every fault of the face exits: first ones are reported
    mov  qword [rel vx_g + 16], 0xE0     ; DL: the CD drive
    cmp  byte [rel tf_hd], 0
    je   .dlcd
    mov  qword [rel vx_g + 16], 0x80     ;   or its hard disk
.dlcd:
    mov  dword [rel fs_body + FB_BACK], FB_VMX
.run:
    mov  dword [rel fs_body + FB_STATE], 0
    cmp  byte [0x4F0], TF_VIEW_ROWS      ; the console's picture kept before
    je   .kept                           ;   TempleOS covers it, so F12 can
    call fp_save                         ;   put it back
.kept:
    call tf_view_on
    mov  byte [rel tf_stop], 0
    mov  cl, HW_FACE                     ; the machine's keyboard/mouse: claimed
    call hw_claim_kbd                    ;   for the face's user while it runs
    call xh_undraw                       ; the console's pointer off
    mov  byte [rel xh_face], 1
    call tf_phys_on
    xor  r12d, r12d
.t:
    cmp  r12d, ebx
    jae  .done
    lea  rdi, [rel sub_lattice]
    lea  rsi, [rel sub_lattice_tick]
    call phi_lattice_tick
    OVTICK
    call tf_tick                         ; face time: its timer, HPET, next key
    call tf_phys                         ; the machine's keyboard and mouse
    call usb_poll                        ;   (8042, and USB read by this OS)
    cmp  byte [rel tf_stop], 0           ; Scroll Lock: back to this OS
    jne  .done
    lea  rdi, [rel fs_body]
    mov  ecx, 1
    call face_step
    call hz_bturn                        ; both: the gate's turn (else nothing)
    cmp  dword [rel tf_sqlgo], 0         ; the OS inside asked the store
    je   .nq
    cmp  byte [rel vx_alive], 0          ; (a kept face: pause it, answer, resume)
    je   .nq
    call vx_close
    call tf_sql_out
    mov  byte [rel tf_mode], 1
    mov  byte [rel vx_keep], 1
    lea  rdi, [rel fs_body]
    call vx_open
    mov  byte [rel vx_keep], 0
    test eax, eax
    jz   .done
    lea  rsi, [rel tf_m_sqlans]          ; TempleOS shows the answer
    call tf_type
.nq:
    cmp  dword [rel td_nwait], 0         ; TempleOS never sends FLUSH CACHE: once
    je   .nw                             ;   its writes stop for TD_IDLE rounds,
    cmp  byte [rel td_loaded], 0
    je   .nw
    inc  dword [rel td_age]              ;   C: goes to the table by itself
    cmp  dword [rel td_age], TD_IDLE
    jb   .nw
    mov  byte [rel td_flushgo], 1
.nw:
    cmp  byte [rel td_flushgo], 0        ; C: asked to be written out (its flush,
    je   .nf                             ;   or enough waiting): pause, write, go on
    cmp  byte [rel vx_alive], 0
    je   .nf
    call vx_close
    mov  ecx, TD_SLICE                   ; one piece per round (the rest next round)
    call td_flush_n
    mov  byte [rel tf_mode], 1
    mov  byte [rel vx_keep], 1
    lea  rdi, [rel fs_body]
    call vx_open
    mov  byte [rel vx_keep], 0
    test eax, eax
    jz   .done
.nf:
    call ck_tick                         ; a checkpoint a minute (face_ckpt.asm)
    inc  r12d
    mov  [BB_RAM + BB_ROUND], r12d       ; black box: where the line is
    test r12d, 63
    jnz  .nb
    mov  eax, r12d
    mov  edx, [rel td_nwait]
    mov  cx, BB_RND
    call bb_ev
.nb:
    ; its screen, in place, as it changes: every round (the 8042 and USB are
    ; read once a round too, so what is typed shows at the same pace)
    call tf_view
    cmp  byte [rel xh_ndev], 0           ; the pointer on top (TempleOS draws
    je   .nv                             ;   its arrow in graphics, which this
    call xh_draw                         ;   view of its text doesn't carry)
.nv:
    cmp  dword [rel fs_body + FB_STATE], 2
    jne  .t
.done:
    call hw_release_kbd                  ; Scroll Lock / stop: of the lattice again
    mov  byte [rel xh_face], 0
    call tf_view
    cmp  byte [rel tf_f12], 0            ; F12 in TempleOS: the next picture
    je   .nf12
    mov  byte [rel tf_f12], 0
    push rsi
    call tf_view_on
    call fp_next
    pop  rsi
.nf12:
    cmp  byte [rel tf_quiet], 0          ; a fresh face: end its loader's dot line first
    jne  .dq
    mov  al, 10
    call sub_putc
.dq:
    cmp  byte [rel tf_full], 0
    je   .st
    call tf_report
    jmp  .rp
.st:call tf_status
.rp:
    cmp  dword [rel fs_body + FB_BACK], FB_GX
    jne  .rpv
    call gx_say                          ; where it is, and why it stopped if it did
    call gx_close
    mov  byte [rel tf_gxreq], 0
.rpv:
    call vx_close
    mov  byte [rel tf_mode], 0
    call td_flush                        ; C: into the table whenever the face stops
    mov  eax, r12d                       ; black box: the line ran to its end
    mov  edx, [rel fs_body + FB_STEPS]
    mov  cx, BB_END
    call bb_ev
    call bb_out
    call tf_say_out
    call tf_sql_out
    xor  eax, eax
    cmp  dword [rel fs_body + FB_STATE], 2
    setne al
    mov  [rel vx_alive], al              ; kept for the next command unless it stopped
    test al, al
    jz   .x
    cmp  byte [rel tf_quiet], 0          ; the how-to line only when a face starts
    jne  .x
    lea  rsi, [rel tf_m_kept]
    call sub_puts
.x: pop  r13
    pop  r12
    pop  rbx
    ret

tf_hex2:                                 ; al → two hex digits
    push rax
    shr  al, 4
    call .n
    pop  rax
.n: and  al, 15
    add  al, '0'
    cmp  al, '9'
    jbe  .p
    add  al, 7
.p: jmp  sub_putc

; tf_report: where the face is, what it asked for, its own text screen
tf_report:
    push rbx
    lea  rsi, [rel tf_m_at]
    call sub_puts
    mov  edx, 0x0802
    GVR  rax
    call sub_puthex32
    mov  al, ':'
    call sub_putc
    mov  edx, 0x681E
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_cr0]
    call sub_puts
    mov  edx, 0x6800
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_efer]
    call sub_puts
    mov  edx, 0x2806
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_exits]
    call sub_puts
    mov  rax, [rel fs_body + FB_STEPS]
    call sub_putdec
    lea  rsi, [rel tf_m_irq2]
    call sub_puts
    mov  rax, [rel vx_irqs]
    call sub_putdec
    mov  al, 10
    call sub_putc
    lea  rsi, [rel tf_m_given]
    call sub_puts
    mov  rax, [rel tf_irq_given]
    call sub_putdec
    lea  rsi, [rel tf_m_refl]
    call sub_puts
    mov  rax, [rel tf_reflect]
    call sub_putdec
    lea  rsi, [rel tf_m_pic]
    call sub_puts
    movzx eax, word [rel pic_base]
    call sub_puthex32
    mov  al, '/'
    call sub_putc
    movzx eax, word [rel pic_mask]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    ; ports it touched that are not nodes yet
    cmp  dword [rel tf_nports], 0
    je   .np
    lea  rsi, [rel tf_m_ports]
    call sub_puts
    xor  ebx, ebx
.pl:cmp  ebx, [rel tf_nports]
    jae  .pd
    lea  rax, [rel tf_ports]
    movzx eax, word [rax + rbx*2]
    call sub_puthex32
    mov  al, ' '
    call sub_putc
    inc  ebx
    jmp  .pl
.pd:mov  al, 10
    call sub_putc
.np:
    ; what it exited for since the last report, the last port, the code at RIP
    lea  rsi, [rel tf_m_why]
    call sub_puts
    xor  ebx, ebx
.wl:lea  rax, [rel tf_why]
    mov  ecx, [rax + rbx*4]
    test ecx, ecx
    jz   .wn
    mov  dword [rax + rbx*4], 0
    mov  al, ' '
    call sub_putc
    mov  eax, ebx
    call sub_putdec
    mov  al, ':'
    call sub_putc
    mov  eax, ecx
    call sub_putdec
.wn:inc  ebx
    cmp  ebx, 64
    jb   .wl
    lea  rsi, [rel tf_m_lio]
    call sub_puts
    mov  eax, [rel tf_lastio]
    shr  eax, 16
    call sub_puthex32
    lea  rsi, [rel tf_m_lin]
    test byte [rel tf_lastio], 8
    jnz  .lw
    lea  rsi, [rel tf_m_lout]
.lw:call sub_puts
    lea  rsi, [rel tf_m_code]
    call sub_puts
    mov  edx, 0x681E
    GVR  rax
    cmp  rax, 0x20000000 - 16            ; inside its RAM (identity paged)
    jae  .cd
    lea  rsi, [rax + TF_GRAM]
    xor  ebx, ebx
.cb:mov  al, ' '
    call sub_putc
    mov  al, [rsi + rbx]
    call tf_hex2
    inc  ebx
    cmp  ebx, 16
    jb   .cb
.cd:mov  al, 10
    call sub_putc
    ; its text screen (guest 0xB8000), non-blank rows
    lea  rsi, [rel tf_m_scr]
    call sub_puts
    xor  ebx, ebx
.row:
    mov  eax, ebx
    imul eax, 160
    lea  rsi, [rax + TF_GRAM + 0xB8000]
    xor  ecx, ecx
    xor  edx, edx
.ck:mov  al, [rsi + rcx*2]
    cmp  al, ' '
    jbe  .ck2
    inc  edx
.ck2:inc ecx
    cmp  ecx, 80
    jb   .ck
    test edx, edx
    jz   .nr
    xor  ecx, ecx
.pr:mov  al, [rsi + rcx*2]
    cmp  al, ' '
    jae  .pc
    mov  al, ' '
.pc:push rcx
    push rsi
    call sub_putc
    pop  rsi
    pop  rcx
    inc  ecx
    cmp  ecx, 80
    jb   .pr
    mov  al, 10
    call sub_putc
.nr:inc  ebx
    cmp  ebx, 25
    jb   .row
    pop  rbx
    ret

; ── exits the TempleOS face needs beyond the demo (called from vx_exit) ─────
; tf_exit: eax = exit reason, r12 = body. eax = 1 handled (resume), 0 = not
; mine, 2 = handled and the share ends.
tf_exit:
    cmp  byte [rel tf_mode], 0
    je   .not
    cmp  eax, 63                         ; what it exits for, counted (screen shows)
    ja   .cnt
    push rdx
    lea  rdx, [rel tf_why]
    inc  dword [rdx + rax*4]
    pop  rdx
.cnt:
    push rax
    call tf_idtv                         ; an event cut short is handed in again
    pop  rax
    cmp  eax, 7                          ; interrupt window: tf_inject gives the line now
    je   tf_win
    cmp  eax, 0
    je   tf_exc
    cmp  eax, 10
    je   tf_cpuid
    cmp  eax, 31
    je   tf_rdmsr
    cmp  eax, 32
    je   tf_wrmsr
    cmp  eax, 28
    je   tf_cr
    cmp  eax, 30
    je   tf_io
.not:
    xor  eax, eax
    ret

; the face faulted (exception bitmap): say what, where, and stop it, so the
; first fault is seen instead of the triple fault it would become
tf_win:
    mov  eax, 1
    ret

tf_exc:
    mov  edx, 0x2806                     ; once the face runs 64-bit with its own IDT,
    GVR  rax                      ; its faults go to its own handlers
    bt   eax, 10
    jnc  .stop
    mov  edx, 0x4812
    GVR  rax
    cmp  eax, 0x3FF
    jbe  .stop
    mov  edx, 0x4404
    GVR  rax
    mov  r8, rax
    movzx ecx, al
    cmp  ecx, 14
    jne  .np
    mov  edx, 0x6400
    GVR  rax
    mov  cr2, rax                        ; the faulting address, as its handler reads it
.np:bt   r8d, 11
    jnc  .ne
    mov  edx, 0x4406
    GVR  rax
    mov  edx, 0x4018
    GVW  rax
.ne:mov  edx, 0x440C
    GVR  rax
    mov  edx, 0x401A
    GVW  rax
    and  r8d, 0x80000FFF
    mov  edx, 0x4016
    GVW  r8
    inc  qword [rel tf_reflect]
    mov  eax, 1
    ret
.stop:
    lea  rsi, [rel tf_m_exc]
    call sub_puts
    mov  edx, 0x4404
    GVR  rax
    movzx eax, al
    call sub_puthex32
    lea  rsi, [rel tf_m_err]
    call sub_puts
    mov  edx, 0x4406
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_q]
    call sub_puts
    mov  edx, 0x6400
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_cr3]
    call sub_puts
    mov  edx, 0x6802
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_idt]
    call sub_puts
    mov  edx, 0x6818
    GVR  rax
    call sub_puthex32
    mov  al, '/'
    call sub_putc
    mov  edx, 0x4812
    GVR  rax
    call sub_puthex32
    lea  rsi, [rel tf_m_irq]
    call sub_puts
    mov  eax, [rel vx_irqs]
    call sub_putdec
    mov  al, 10
    call sub_putc
    xor  eax, eax                        ; not handled: the face stops (reason 0)
    ret

; tf_wallclock: ecx = clock register → al, read from the substrate's wall clock
; (the machine's RTC, waited past its own update so the face never sees one)
tf_wallclock:
    push rcx
    mov  ecx, 100000
.w: mov  al, 0x0A
    HWOUT 0x70, al
    HWIN al, 0x71
    test al, 0x80
    jz   .r
    dec  ecx
    jnz  .w
.r: pop  rcx
    mov  al, cl
    HWOUT 0x70, al
    HWIN al, 0x71
    ret

tf_skip:
    mov  edx, 0x440C
    GVR  rcx
    mov  edx, 0x681E
    GVR  rax
    add  rax, rcx
    GVW  rax
    ret

tf_cpuid:
    call tf_skip
    mov  eax, [rel vx_g]
    mov  ecx, [rel vx_g + 8]
    call hw_cpuid
    cmp  dword [rel vx_g], 1
    jne  .s
    btr  ecx, 5                          ; no VMX inside the face
.s: cmp  dword [rel fs_body + FB_BACK], FB_GX
    jne  .w                              ; stepped by rfOS: only what it carries
    mov  r8d, [rel vx_g]                 ;   out is shown, so the face's own code
    cmp  r8d, 1                          ;   never picks an instruction it can't
    jne  .s7                             ;   do (SSE3 and later, AVX, XSAVE,
    and  ecx, ~((1 << 0) | (1 << 1) | (1 << 9) | (1 << 12) | (1 << 19) | (1 << 20) | (1 << 22) | (1 << 23) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28) | (1 << 29) | (1 << 30) | (1 << 31))
    jmp  .w                              ;   RDRAND, POPCNT, MOVBE, AES ..., and
.s7:cmp  r8d, 0xD                        ;   no hypervisor: rfOS is its machine)
    je   .z                              ; leaf D: no XSAVE state
    cmp  r8d, 0x40000000                 ; 4000_0000..4FFF_FFFF: no hypervisor's
    jb   .s70                            ;   leaves (this host's own, KVM's, said
    cmp  r8d, 0x4FFFFFFF
    ja   .s70
.z: xor  eax, eax                        ;   nothing about the face)
    xor  ebx, ebx
    xor  ecx, ecx
    xor  edx, edx
    jmp  .w
.s70:cmp r8d, 7
    jne  .s8
    xor  ebx, ebx                        ; leaf 7: none of its extras
    xor  ecx, ecx
    xor  edx, edx
    jmp  .w
.s8:cmp  r8d, 0x80000001
    jne  .w
    and  edx, ~((1 << 26) | (1 << 27))   ; no 1 GB pages, no RDTSCP
    and  ecx, ~(1 << 5)                  ; no LZCNT
.w: mov  [rel vx_g], rax
    mov  [rel vx_g + 8], rcx
    mov  [rel vx_g + 16], rdx
    mov  [rel vx_g + 24], rbx
    mov  eax, 1
    ret

; MSRs are the face's own state. Those the VMCS holds for the CPU (EFER, FS/GS
; base, SYSENTER) go there, so the face's code really uses them; the rest live in
; a small table of the face's own values, read back as written.
tf_msr_field:                            ; ecx = MSR → edx = VMCS field, 0 = none
    xor  edx, edx
    cmp  ecx, 0xC0000080
    jne  .1
    mov  edx, 0x2806
.1: cmp  ecx, 0xC0000100
    jne  .2
    mov  edx, 0x680E
.2: cmp  ecx, 0xC0000101
    jne  .3
    mov  edx, 0x6810
.3: cmp  ecx, 0x174
    jne  .4
    mov  edx, 0x482A
.4: cmp  ecx, 0x175
    jne  .5
    mov  edx, 0x6824
.5: cmp  ecx, 0x176
    jne  .6
    mov  edx, 0x6826
.6: ret

tf_msr_slot:                             ; ecx = MSR → rsi = its slot (made on demand), 0 if full
    lea  rsi, [rel tf_msrs]
    mov  eax, [rel tf_nmsr]
.f: test eax, eax
    jz   .new
    cmp  [rsi], ecx
    je   .x
    add  rsi, 16
    dec  eax
    jmp  .f
.new:
    cmp  dword [rel tf_nmsr], 32
    jae  .full
    inc  dword [rel tf_nmsr]
    mov  [rsi], ecx
    mov  qword [rsi + 8], 0
    cmp  ecx, 0x1B
    jne  .x
    mov  eax, 0xFEE00900                 ; APIC base the face believes in
    mov  [rsi + 8], rax
.x: ret
.full:
    xor  esi, esi
    ret

tf_rdmsr:
    call tf_skip
    mov  ecx, [rel vx_g + 8]
    cmp  ecx, 0x10
    jne  .v
    call hw_rdtsc
    shl  rdx, 32
    or   rax, rdx
    jmp  .r
.v: call tf_msr_field
    test edx, edx
    jz   .s
    GVR  rax
    jmp  .r
.s: call tf_msr_slot
    xor  eax, eax
    test rsi, rsi
    jz   .r
    mov  rax, [rsi + 8]
.r: mov  rdx, rax
    shr  rdx, 32
    mov  eax, eax
    mov  [rel vx_g], rax
    mov  [rel vx_g + 16], rdx
    mov  eax, 1
    ret

tf_wrmsr:
    call tf_skip
    mov  ecx, [rel vx_g + 8]
    mov  eax, [rel vx_g]
    mov  edx, [rel vx_g + 16]
    shl  rdx, 32
    or   rax, rdx
    push rax
    call tf_msr_field
    test edx, edx
    jz   .s
    pop  rax
    GVW  rax
    jmp  .x
.s: call tf_msr_slot
    pop  rax
    test rsi, rsi
    jz   .x
    mov  [rsi + 8], rax
.x: mov  eax, 1
    ret

; mov to/from CR (exit 28): CR0, CR3, CR4 kept in the VMCS for the face
tf_cr:
    mov  edx, 0x6400
    GVR  rbx
    call tf_skip
    mov  ecx, ebx
    shr  ecx, 8
    and  ecx, 15                         ; GPR number
    lea  rsi, [rel vx_g]
    mov  eax, ebx
    and  eax, 15                         ; CR number
    mov  edx, ebx
    shr  edx, 4
    and  edx, 3                          ; 0 = to CR, 1 = from CR
    cmp  ecx, 4
    je   .rsp
    lea  rdi, [rsi + rcx*8]
    jmp  .g
.rsp:
    lea  rdi, [rel tf_rsp_tmp]           ; RSP lives in the VMCS
    push rax
    push rdx
    mov  edx, 0x681C
    GVR  rax
    mov  [rdi], rax
    pop  rdx
    pop  rax
.g: test edx, edx
    jnz  .from
    mov  rcx, [rdi]                      ; value written
    cmp  eax, 0
    je   .c0
    cmp  eax, 3
    je   .c3
    cmp  eax, 4
    je   .c4
    jmp  .ok                             ; CR8 and the rest: the face's own
.c0:mov  edx, 0x6004
    GVW  rcx                     ; what it reads back
    or   rcx, 0x20                       ; NE stays (VMX needs it)
    mov  edx, 0x6800
    GVW  rcx
    jmp  .ok
.c3:mov  edx, 0x6802
    GVW  rcx
    jmp  .ok
.c4:mov  edx, 0x6006
    GVW  rcx
    bts  rcx, 13                         ; VMXE stays
    mov  edx, 0x6804
    GVW  rcx
    jmp  .ok
.from:
    xor  ecx, ecx
    cmp  eax, 3
    jne  .fz
    mov  edx, 0x6802
    GVR  rcx
.fz:mov  [rdi], rcx
    cmp  rdi, rsi                        ; RSP target: back into the VMCS
    jae  .ok
    mov  edx, 0x681C
    GVW  rcx
.ok:mov  eax, 1
    ret

; port I/O: firmware calls, console, lattice; the rest listed, reads all-ones
tf_io:
    mov  edx, 0x6400
    GVR  rbx
    mov  [rel tf_lastio], ebx            ; the last port it used (screen shows)
    push r9                              ; the face's touch: the same transform
    push r10                             ;   on Omega (its own port view, key
    push r11                             ;   bit 47), strand by direction
    mov  r11d, ebx
    shr  r11d, 16
    mov  r10, HWK_PORT | (1 << 47)
    or   r11, r10
    mov  r10, [rel vx_g]
    xor  r9d, r9d
    test ebx, 8
    jnz  .fin
    inc  r9d
.fin:
    mov  al, [rel hw_who]
    mov  byte [rel hw_who], HW_FACE
    call hw_T
    mov  [rel hw_who], al
    pop  r11
    pop  r10
    pop  r9
    call tf_skip
    mov  edx, ebx
    shr  edx, 16
    call tf_nodes                        ; CD drive, keyboard controller, interrupt controllers
    test eax, eax
    jnz  .ok
    mov  edx, 0x6400
    GVR  rbx
    mov  edx, ebx
    shr  edx, 16
    test ebx, 0x10                       ; string I/O: list it, skip it
    jnz  .lst
    cmp  edx, 0xE8
    je   tf_fw
    cmp  edx, 0xE9
    je   .con
    cmp  edx, 0xEA
    je   .lat
    cmp  edx, 0xEB
    je   .sb
    cmp  edx, 0xEC
    je   .sc
    cmp  edx, 0xED
    je   .qb
    cmp  edx, 0xEE
    je   .qc
    cmp  edx, 0x70
    je   .c70
    cmp  edx, 0x40
    jb   .np
    cmp  edx, 0x43
    jbe  .pit
.np:
    cmp  edx, 0x71
    je   .c71
.lst:
    ; remember the port (first 32 distinct)
    mov  ecx, [rel tf_nports]
    lea  rsi, [rel tf_ports]
    xor  eax, eax
.f: cmp  eax, ecx
    jae  .add
    cmp  [rsi + rax*2], dx
    je   .rd
    inc  eax
    jmp  .f
.add:
    cmp  ecx, 32
    jae  .rd
    mov  [rsi + rcx*2], dx
    inc  dword [rel tf_nports]
.rd:test ebx, 0x10
    jnz  .ok
    test ebx, 8
    jz   .wr
    cmp  edx, 0x92                       ; system control A: A20 on, no reset
    jne  .r61
    mov  byte [rel vx_g], 0x02
    jmp  .ok
.r61:cmp  edx, 0x61                       ; system control B: refresh bit toggles per read
    jne  .ones
    xor  byte [rel tf_p61], 0x30
    mov  al, [rel tf_p61]
    mov  [rel vx_g], al
    jmp  .ok
.wr:cmp  edx, 0x61
    jne  .ok
    mov  al, [rel vx_g]
    and  al, 0x0F
    and  byte [rel tf_p61], 0xF0
    or   [rel tf_p61], al
    jmp  .ok
.ones:
    test ebx, 0x10
    jnz  .ok
    mov  rax, -1                         ; nothing there yet: all ones
    mov  ecx, ebx
    and  ecx, 7                          ; size - 1
    cmp  ecx, 0
    jne  .w
    mov  byte [rel vx_g], 0xFF
    jmp  .ok
.w: cmp  ecx, 1
    jne  .d
    mov  word [rel vx_g], 0xFFFF
    jmp  .ok
.d: mov  dword [rel vx_g + 4], 0
    mov  dword [rel vx_g], 0xFFFFFFFF
    jmp  .ok
.pit:                                    ; the face's timer: its own counter, counting
    test ebx, 8                          ; in face time (each read moves it on), not the machine's
    jnz  .pitr
    cmp  edx, 0x43
    jne  .pitw
    mov  byte [rel tf_pit_ff], 0         ; mode/latch: start at the low byte
    jmp  .ok
.pitw:
    mov  al, [rel vx_g]
    cmp  byte [rel tf_pit_ff], 0
    jne  .pwh
    mov  [rel tf_pit_rl], al
    mov  byte [rel tf_pit_ff], 1
    jmp  .ok
.pwh:
    mov  [rel tf_pit_rl + 1], al
    mov  byte [rel tf_pit_ff], 0
    mov  ax, [rel tf_pit_rl]
    mov  [rel tf_pit_cnt], ax
    jmp  .ok
.pitr:
    cmp  edx, 0x43
    jne  .prd
    mov  byte [rel vx_g], 0xFF
    jmp  .ok
.prd:
    cmp  byte [rel tf_pit_ff], 0
    jne  .prh
    mov  ax, [rel tf_pit_cnt]
    sub  ax, 64
    jnc  .pst
    add  ax, [rel tf_pit_rl]             ; wrapped: reload (0 = 65536)
.pst:
    mov  [rel tf_pit_cnt], ax
    mov  [rel vx_g], al
    mov  byte [rel tf_pit_ff], 1
    jmp  .ok
.prh:
    mov  al, [rel tf_pit_cnt + 1]
    mov  [rel vx_g], al
    mov  byte [rel tf_pit_ff], 0
    jmp  .ok
.c70:                                    ; clock/CMOS index (bit 7 = NMI mask, kept by the face)
    test ebx, 8
    jnz  .c70r
    mov  al, [rel vx_g]
    mov  [rel tf_cmos_ix], al
    jmp  .ok
.c70r:
    mov  al, [rel tf_cmos_ix]
    mov  [rel vx_g], al
    jmp  .ok
.c71:                                    ; clock/CMOS data: the face's own CMOS RAM;
    movzx ecx, byte [rel tf_cmos_ix]     ; the time registers come live from the
    and  ecx, 0x7F                       ; substrate's wall clock
    lea  rsi, [rel tf_cmos]
    test ebx, 8
    jnz  .c71r
    mov  al, [rel vx_g]
    mov  [rsi + rcx], al
    jmp  .ok
.c71r:
    cmp  ecx, 0x0A
    je   .ca
    cmp  ecx, 0x0D
    je   .cd
    cmp  ecx, 0x0C
    je   .cc
    cmp  ecx, 0x09
    jbe  .clk
    cmp  ecx, 0x32
    je   .clk
    cmp  ecx, 0x0B
    je   .clk
    mov  al, [rsi + rcx]
    jmp  .cv
.ca:mov  al, 0x26                        ; status A: never "update in progress"
    jmp  .cv
.cc:xor  eax, eax
    jmp  .cv
.cd:mov  al, 0x80                        ; status D: clock valid
    jmp  .cv
.clk:
    call tf_wallclock                    ; ecx = register → al
.cv:mov  [rel vx_g], al
    jmp  .ok
.con:
    mov  al, [rel vx_g]
    call sub_putc
    jmp  .ok
.lat:
    mov  eax, [rel sub_lattice]
    mov  [rel vx_g], al
    jmp  .ok
.sb:                                     ; a sealed say frame from the OS inside, byte by byte
    mov  ecx, [rel tf_sayn]
    cmp  ecx, 256
    jae  .ok
    mov  al, [rel vx_g]
    lea  rdx, [rel tf_sayq]
    mov  [rdx + rcx], al
    inc  dword [rel tf_sayn]
    jmp  .ok
.qb:                                     ; an sql line from the OS inside, byte by byte
    mov  ecx, [rel tf_sqln]
    cmp  ecx, 255
    jae  .ok
    mov  al, [rel vx_g]
    lea  rdx, [rel tf_sqlq]
    mov  [rdx + rcx], al
    inc  dword [rel tf_sqln]
    jmp  .ok
.qc:                                     ; line complete: the store outside answers it
    mov  eax, [rel tf_sqln]
    lea  rdx, [rel tf_sqlq]
    mov  byte [rdx + rax], 0
    mov  [rel tf_sqlgo], eax
    mov  dword [rel tf_sqln], 0
    jmp  .ok
.sc:                                     ; frame complete: played on the cable after this share
    mov  eax, [rel tf_sayn]
    mov  [rel tf_saylen], eax
    mov  dword [rel tf_sayn], 0
.ok:mov  eax, 1
    ret

; tf_kbin: the machine's keys given to the face (kb_q, set 1) join the typed
; queue, so a boot loader asking INT 16h sees what is pressed
tf_kbin:
    push rcx
    push rdx
    push rsi
    push rbx
    push rax
    rdtsc                                ; the machine's keys while it asks, at
    shl  rdx, 32                         ;   most once per ~1 ms of this CPU's
    or   rax, rdx                        ;   clock (a loader at "boot:" asks
    mov  rdx, rax                        ;   thousands of times a share; the
    sub  rax, [rel tf_kbt]               ;   real 8042 and USB are slow to read)
    cmp  rax, 3000000
    jb   .q
    mov  [rel tf_kbt], rdx
    call tf_phys
    call usb_poll
.q: pop  rax
    pop  rbx
.l: cmp  byte [rel kb_n], 0
    je   .x
    mov  ecx, [rel tf_keyi]
    cmp  ecx, [rel tf_keyn]
    jb   .a
    mov  dword [rel tf_keyi], 0          ; all taken: the queue starts over
    mov  dword [rel tf_keyn], 0
.a: call kb_pop
    mov  ecx, [rel tf_keyn]
    cmp  ecx, 1024
    jae  .l
    lea  rdx, [rel tf_keys]
    mov  [rdx + rcx], al
    inc  dword [rel tf_keyn]
    jmp  .l
.x: pop  rsi
    pop  rdx
    pop  rcx
    ret

; tf_himap: the face's RAM above 4 GB (GX_HIG, 640 MB at GX_HIH in the second
; GB) when the machine's E820 map says that is RAM: gx_hi = 1, cleared.
tf_himap:
    push rcx
    push rsi
    push rdi
    mov  esi, 0x500
    mov  ecx, 32
.e: cmp  dword [rsi + 16], 1
    jne  .n
    mov  rax, [rsi]
    cmp  rax, GX_HIH
    ja   .n
    add  rax, [rsi + 8]
    mov  edi, GX_HIH + GX_HISZ           ; (2 GB: past a signed dword)
    cmp  rax, rdi
    jae  .y
.n: add  esi, 24
    loop .e
    jmp  .x
.y: call ft_map
    test eax, eax
    jz   .x
    mov  byte [rel gx_hi], 1
    mov  edi, GX_HIH
    mov  ecx, GX_HISZ / 8
    xor  eax, eax
    rep  stosq
.x: pop  rdi
    pop  rsi
    pop  rcx
    ret

; tf_vbe: INT 10h AH=4F, VESA, so a loader draws straight into memory (with
; none, GRUB falls back to planar VGA and recopies the whole screen for every
; glyph). One mode, 0x112: 640x480, 32 bits a pixel, linear, at TF_LFB in the
; face's reserved top memory. AL: 00 controller (mode list and name in its
; reserved bytes), 01 the mode, 02 set it (or a VGA mode: text again), 03 which
; is set. Anything else: AX = 014F, not given. r13 = its stacked AX.
TF_LFB      equ TF_INNER + TF_INNSZ - 0x200000
TF_VBEM     equ 0x112
tf_vbe:
    mov  word [r13], 0x014F
    mov  edx, 0x6806                     ; ES:DI
    GVR  rax
    movzx edx, word [rel vx_g + 56]
    add  eax, edx
    mov  edi, eax                        ; guest linear
    add  rdi, TF_GRAM
    mov  edx, r14d
    cmp  dl, 3
    ja   .no
    mov  word [r13], 0x004F
    cmp  dl, 1
    jb   .ci
    je   .mi
    cmp  dl, 2
    je   .sm
    mov  ax, [rel tf_vbm]                ; 03
    test ax, ax
    jnz  .g1
    mov  al, 3
.g1:mov  [rel vx_g + 24], ax
.no:ret
.ci:mov  ecx, 256                        ; 00
    cmp  dword [rdi], 'VBE2'
    jne  .c1
    add  ecx, ecx
.c1:push rax
    push rdi
    xor  eax, eax
    rep  stosb
    pop  rdi
    pop  rax
    mov  dword [rdi], 'VESA'
    mov  word [rdi + 4], 0x0300
    mov  word [rdi + 18], 32             ; 2 MB
    mov  dword [rdi + 0xE0], 0xFFFF0000 + TF_VBEM
    mov  dword [rdi + 0xE4], 'rfOS'
    mov  dword [rdi + 0xE8], ' fac'
    mov  byte [rdi + 0xEC], 'e'
    lea  edx, [eax + 0xE0]
    call .far
    mov  [rdi + 14], edx                 ; its modes
    lea  edx, [eax + 0xE4]
    call .far
    mov  [rdi + 6], edx                  ; its name, vendor, product, revision
    mov  [rdi + 22], edx
    mov  [rdi + 26], edx
    mov  [rdi + 30], edx
    ret
.far:mov ecx, edx                        ; linear → segment:offset
    shr  ecx, 4
    and  edx, 15
    shl  ecx, 16
    or   edx, ecx
    ret
.mi:movzx eax, word [rel vx_g + 8]       ; 01: CX
    and  eax, 0x3FFF
    cmp  eax, TF_VBEM
    jne  .bad
    mov  ecx, 256
    xor  eax, eax
    push rdi
    rep  stosb
    pop  rdi
    lea  rsi, [rel tf_vbemi]
    mov  ecx, tf_vbemin
    rep  movsb
    ret
.sm:movzx eax, word [rel vx_g + 24]      ; 02: BX
    mov  ecx, eax
    and  eax, 0x3FFF
    cmp  eax, 0x100
    jb   .vg
    cmp  eax, TF_VBEM
    jne  .bad
    mov  [rel tf_vbm], cx
    test ecx, 0x8000                     ; kept as it is, or cleared
    jnz  .no
    mov  edi, TF_GRAM + TF_LFB
    mov  ecx, 640 * 480
    xor  eax, eax
    rep  stosd
    ret
.vg:mov  word [rel tf_vbm], 0
    ret
.bad:mov word [r13], 0x014F
    ret

; tf_v10: INT 10h on the face's text screen. AH: 02 cursor to DH,DL; 03 the
; cursor → DX (CX = 0607); 06/07 scroll (AL = 0: clear the window); 08 the
; character and colour at the cursor; 09/0A character (and colour) CX times
; at the cursor; 0E teletype (CR LF BS BEL, wraps, scrolls); 0F mode 3, 80
; columns, page 0. r13 = its stacked AX, r14 = AX.
TF_SCR      equ TF_GRAM + 0xB8000
tf_v10:
    push rbx
    push rcx
    push rdx
    push rsi
    push rdi
    mov  byte [TF_GRAM + 0x449], 3       ; its data area says so too: mode 3,
    mov  word [TF_GRAM + 0x44A], 80      ;   80 columns, 25 rows (loaders read
    mov  byte [TF_GRAM + 0x484], 24      ;   these to know where a line ends)
    mov  eax, r14d
    shr  eax, 8
    movzx ebx, byte [TF_GRAM + 0x450]    ; column
    movzx edx, byte [TF_GRAM + 0x451]    ; row
    cmp  al, 0x0E
    je   .tt
    cmp  al, 0x02
    je   .sc
    cmp  al, 0x03
    je   .gc
    cmp  al, 0x09
    je   .wc
    cmp  al, 0x0A
    je   .wc
    cmp  al, 0x06
    je   .up
    cmp  al, 0x07
    je   .up
    cmp  al, 0x08
    je   .rc
    cmp  al, 0x0F
    je   .md
    cmp  al, 0x4F                        ; VESA: one linear picture
    je   .vb
    test al, al                          ; 00: a VGA mode: the text screen again
    jnz  .x
    mov  word [rel tf_vbm], 0
    jmp  .x
.vb:call tf_vbe
    jmp  .x
.sc:mov  ax, [rel vx_g + 16]             ; DH row, DL column
    mov  [TF_GRAM + 0x450], al
    mov  [TF_GRAM + 0x451], ah
    jmp  .x
.gc:mov  al, bl
    mov  ah, dl
    mov  [rel vx_g + 16], ax
    mov  word [rel vx_g + 8], 0x0607
    jmp  .x
.md:mov  word [r13], 0x5003              ; 80 columns, mode 3
    mov  byte [rel vx_g + 25], 0         ; BH: page 0
    jmp  .x
.rc:call .at
    mov  ax, [rdi]
    mov  [r13], ax
    jmp  .x
.wc:call .at
    movzx ecx, word [rel vx_g + 8]       ; CX times
    mov  al, r14b
    mov  ah, [rel vx_g + 24]             ; BL: its colour (09)
    cmp  byte [rel vx_g + 1], 0x0A
    jne  .w1
    mov  ah, [rdi + 1]                   ; 0A: the colour that is there
.w1:test ecx, ecx
    jz   .x
.w2:cmp  rdi, TF_SCR + 80 * 25 * 2
    jae  .x
    mov  [rdi], ax
    add  rdi, 2
    dec  ecx
    jnz  .w2
    jmp  .x
.up:movzx eax, byte [r13]                ; AL lines (0: the whole window)
    test eax, eax
    jnz  .u1
    mov  edi, TF_SCR                     ; clear (the window taken as the screen)
    mov  ecx, 80 * 25
    mov  ah, [rel vx_g + 25]             ; BH: the colour of the cleared cells
    mov  al, ' '
    rep  stosw
    jmp  .x
.u1:mov  ecx, eax
.u2:call .scroll
    dec  ecx
    jnz  .u2
    jmp  .x
.tt:mov  al, r14b                        ; teletype
    call sub_putc                        ;   (rfOS's own log keeps it too)
    mov  al, r14b
    cmp  al, 13
    je   .cr
    cmp  al, 10
    je   .lf
    cmp  al, 8
    je   .bs
    cmp  al, 7
    je   .x
    call .at
    mov  [rdi], al
    cmp  byte [rdi + 1], 0
    jne  .t1
    mov  byte [rdi + 1], 0x07
.t1:inc  ebx
    cmp  ebx, 80
    jb   .put
    xor  ebx, ebx
.lf:inc  edx
    cmp  edx, 25
    jb   .put
    mov  edx, 24
    call .scroll
    jmp  .put
.cr:xor  ebx, ebx
    jmp  .put
.bs:test ebx, ebx
    jz   .put
    dec  ebx
.put:mov [TF_GRAM + 0x450], bl
    mov  [TF_GRAM + 0x451], dl
.x: pop  rdi
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rbx
    ret
.at:                                     ; rdi = the cell at column ebx, row edx
    imul edi, edx, 80
    add  edi, ebx
    add  edi, edi
    add  rdi, TF_SCR
    ret
.scroll:                                 ; every row up one, the last cleared
    push rcx
    mov  esi, TF_SCR + 160
    mov  edi, TF_SCR
    mov  ecx, 80 * 24
    rep  movsw
    mov  ecx, 80
    mov  ax, 0x0720
    rep  stosw
    pop  rcx
    ret

; ── face firmware: the BIOS ABI answered by the substrate ───────────────────
; At the exit: AL = vector (the stub's), the caller's AX at [SS:SP],
; IP/CS/FLAGS at [SS:SP+2/4/6]. Results go to vx_g (and the stacked AX/FLAGS).
tf_fw:
    push r13
    push r14
    mov  edx, 0x680A                     ; SS base
    GVR  rax
    mov  r13, rax
    mov  edx, 0x681C
    GVR  rax
    movzx eax, ax
    add  r13, rax
    add  r13, TF_GRAM                    ; host address of the stub's stack
    movzx r14d, word [r13]               ; the caller's AX
    mov  rax, [rel sub_lattice_tick]     ; the BIOS tick count in its data area
    mov  [TF_GRAM + 0x46C], eax          ;   (0040:006C), as INT 1Ah gives it:
                                         ;   boot loaders time their menus by it
    movzx eax, byte [rel vx_g]           ; vector
    mov  [rel tf_vec], eax
    and  word [r13 + 6], ~1              ; CF = 0 unless a service says so
    cmp  eax, 0x10
    je   .v10
    cmp  eax, 0x13
    je   .v13
    cmp  eax, 0x15
    je   .v15
    cmp  eax, 0x16
    je   .v16
    cmp  eax, 0x12
    je   .v12
    cmp  eax, 0x11
    je   .v11
    cmp  eax, 0x1A
    je   .v1a
    ; not given yet: say which, set CF
    lea  rsi, [rel tf_m_int]
    call sub_puts
    mov  eax, [rel tf_vec]
    call sub_puthex32
    lea  rsi, [rel tf_m_ah]
    call sub_puts
    mov  eax, r14d
    call sub_puthex32
    mov  al, 10
    call sub_putc
.cf:or   word [r13 + 6], 1
    jmp  .x
.v10:                                    ; screen node: the face's own text screen
    call tf_v10                          ;   (80x25 at its B800:0, cursor in its
    jmp  .x                              ;   data area at 0040:0050)
.v11:
    mov  word [r13], 0x0021              ; equipment: FPU-less flags, 80x25
    jmp  .x
.v12:
    mov  word [r13], 639
    jmp  .x
.v16:                                    ; keys: what `moire templeos type` queued
    call tf_kbin                         ;   and the machine's own keys, as they come
    mov  eax, r14d                       ;   (scan codes, set 1) before its own OS
    shr  eax, 8                          ;   reads the keyboard itself
    cmp  al, 0x02
    je   .k2
    mov  r8d, eax
    and  r8d, 0xEF                       ; 00/10 wait for a key, 01/11 look
    cmp  r8d, 1
    ja   .x
    mov  ecx, [rel tf_keyi]
    mov  al, [rel tf_kshift]             ; shift as it stood at the last key taken
    mov  [rel tf_kshs], al
.kf:cmp  ecx, [rel tf_keyn]
    jae  .kn
    lea  rdx, [rel tf_keys]
    movzx eax, byte [rdx + rcx]
    inc  ecx
    cmp  al, 0x2A                        ; shift down (left, right)
    je   .ks1
    cmp  al, 0x36
    je   .ks1
    cmp  al, 0xAA                        ; and up
    je   .ks0
    cmp  al, 0xB6
    je   .ks0
    test al, 0x80                        ; releases: not keys
    jnz  .kf
    jmp  .kk
.ks1:mov byte [rel tf_kshs], 1
    jmp  .kf
.ks0:mov byte [rel tf_kshs], 0
    jmp  .kf
.kk:
    mov  edx, eax                        ; AH = scan code, AL = its character
    shl  edx, 8
    mov  dl, 0x0D
    cmp  al, 0x1C
    je   .kc
    mov  dl, 0x08
    cmp  al, 0x0E
    je   .kc
    mov  dl, 0x1B
    cmp  al, 0x01
    je   .kc
    push rcx
    push rax
    cmp  byte [rel tf_kshs], 0           ; with shift: its shifted character
    je   .kb
    or   al, 0x80                        ;   (tf_sc1 marks those with bit 7)
.kb:lea  rsi, [rel tf_sc1]
    mov  ecx, 0x20
.ka:cmp  [rsi + rcx], al
    je   .kh
    inc  ecx
    cmp  ecx, 0x7F
    jb   .ka
    xor  ecx, ecx
    test al, 0x80                        ; no shifted one: the plain one
    jz   .kh
    and  al, 0x7F
    jmp  .kb
.kh:mov  dl, cl
    pop  rax
    pop  rcx
.kc:mov  [r13], dx
%ifdef HD_DBG
    push rax
    push rcx
    push rdx
    push rsi
    lea  rsi, [rel hd_dbgk]
    call sub_puts
    movzx eax, dx
    shl  eax, 8
    or   eax, r8d
    call sub_puthex32
    mov  eax, [rel tf_keyi]
    call sub_puthex32
    mov  eax, [rel tf_keyn]
    call sub_puthex32
    mov  al, 10
    call sub_putc
    pop  rsi
    pop  rdx
    pop  rcx
    pop  rax
%endif
    test r8d, r8d
    jnz  .kl
    mov  [rel tf_keyi], ecx              ; taken: its own OS never sees it
    mov  al, [rel tf_kshs]
    mov  [rel tf_kshift], al
    jmp  .x
.kl:and  word [r13 + 6], ~0x40           ; ZF = 0: a key is there
    jmp  .x
.kn:test r8d, r8d                        ; none
    jnz  .kz
    sub  word [r13 + 2], 2               ; wait: the caller runs its INT 16h again
    jmp  .x
.kz:or   word [r13 + 6], 0x40
    mov  word [r13], 0
    jmp  .x
.k2:mov  al, [rel tf_kshift]             ; shift flags: left shift, as last seen
    shl  al, 1
    mov  byte [r13], al
    jmp  .x
.v1a:                                    ; time: the lattice tick count
    mov  rax, [rel sub_lattice_tick]
    mov  [rel vx_g + 16], ax             ; DX
    shr  rax, 16
    mov  [rel vx_g + 8], ax              ; CX
    mov  word [r13], 0
    jmp  .x
.v15:
    mov  eax, [rel vx_g]                 ; full EAX (stub only touched AL)
    mov  ax, r14w
    cmp  eax, 0xE820
    je   .e820
    mov  eax, r14d
    cmp  ah, 0x88
    jne  .e801
    mov  word [r13], 0xFC00              ; KB above 1 MB (capped)
    jmp  .x
.e801:
    cmp  r14w, 0xE801
    jne  .cf
    mov  word [r13], 15 * 1024           ; 1..16 MB in KB
    mov  word [rel vx_g + 8], 15 * 1024
    mov  eax, (TF_INNER - 0x1000000) >> 16
    mov  [rel vx_g + 24], ax             ; BX: 64 KB blocks above 16 MB
    mov  [rel vx_g + 16], ax
    jmp  .x
.e820:                                   ; EBX = index, ES:DI = 20-byte entry
    mov  edx, 0x6806
    GVR  rax
    mov  rdi, rax
    movzx eax, word [rel vx_g + 56]
    add  rdi, rax
    add  rdi, TF_GRAM
    mov  ebx, [rel vx_g + 24]
    movzx r8d, byte [rel gx_hi]          ; 3 entries, 4 with RAM above 4 GB
    add  r8d, 3
    cmp  ebx, r8d
    jae  .cf
    lea  rsi, [rel tf_e820]
    imul eax, ebx, 20
    add  rsi, rax
    mov  ecx, 20
    rep  movsb
    inc  ebx
    cmp  ebx, r8d
    jb   .e2
    xor  ebx, ebx
.e2:mov  [rel vx_g + 24], rbx
    mov  dword [rel vx_g + 8], 20
    mov  dword [rel vx_g + 4], 0
    mov  word [r13], 0x4150              ; EAX = 'SMAP' (low word via stack)
    mov  dword [rel vx_g], 0x534D4150
    jmp  .x
.v13:                                    ; CD node: the ISO, 2048-byte sectors
    cmp  byte [rel vx_g + 16], 0x80      ; DL = 0x80: its hard disk (C:, HDGL-SQL)
    je   .hd
    mov  eax, r14d
    shr  eax, 8
    cmp  al, 0x41
    je   .ext
    cmp  al, 0x42
    je   .read
    cmp  al, 0x48
    je   .parm
    cmp  al, 0x4B
    je   .emu
    cmp  al, 0x00
    je   .x
    jmp  .unk
.emu:                                    ; 4B: El Torito status, only for the CD
    cmp  byte [rel vx_g + 16], 0xE0      ;   drive itself (a boot loader asks each
    jne  .cf                             ;   drive in turn to find its own)
    mov  edx, 0x680C                     ; DS:SI → the specification packet
    GVR  rax
    mov  rdi, rax
    movzx eax, word [rel vx_g + 48]
    add  rdi, rax
    add  rdi, TF_GRAM
    mov  byte [rdi], 0x13                ; its size
    mov  byte [rdi + 1], 0               ; no emulation
    mov  byte [rdi + 2], 0xE0            ; the drive
    mov  byte [rdi + 3], 0
    mov  eax, [TF_ISO + 17*2048 + 0x47]  ; the boot image's LBA and sectors,
    shl  eax, 11                         ;   from the ISO's own catalog
    lea  rsi, [rax + TF_ISO + 32]
    mov  eax, [rsi + 8]
    mov  [rdi + 4], eax
    mov  word [rdi + 8], 0
    mov  word [rdi + 10], 0
    mov  word [rdi + 12], 0x07C0
    mov  ax, [rsi + 6]
    mov  [rdi + 14], ax
    mov  byte [rdi + 16], 0
    mov  word [r13], 0
    jmp  .x
.ext:
    mov  word [rel vx_g + 24], 0xAA55
    mov  word [rel vx_g + 8], 1
    mov  word [r13], 0x3000
    jmp  .x
.parm:
    mov  edx, 0x680C                     ; DS:SI → result buffer
    GVR  rax
    mov  rdi, rax
    movzx eax, word [rel vx_g + 48]
    add  rdi, rax
    add  rdi, TF_GRAM
    mov  word [rdi + 2], 0
    mov  eax, [rel tf_iso_sec]
    shr  eax, 2
    mov  [rdi + 16], rax                 ; sectors
    mov  word [rdi + 24], 2048
    mov  word [r13], 0
    jmp  .x
.read:
    mov  edx, 0x680C
    GVR  rax
    mov  rsi, rax
    movzx eax, word [rel vx_g + 48]
    add  rsi, rax
    add  rsi, TF_GRAM                    ; the disk address packet
    movzx ecx, word [rsi + 2]            ; blocks
    movzx edi, word [rsi + 6]            ; segment
    shl  edi, 4
    movzx eax, word [rsi + 4]
    add  edi, eax
    add  rdi, TF_GRAM                    ; destination in the face
    mov  rax, [rsi + 8]                  ; LBA (2048-B)
    mov  edx, [rel tf_iso_sec]
    shr  edx, 2
    cmp  rax, rdx
    jae  .unk
    call tf_isoptr                       ; in memory, or from the stick now
    jc   .unk
    shl  ecx, 11
    rep  movsb
    mov  word [r13], 0
    jmp  .x
.hd:                                     ; C: by the firmware (its boot loader reads
%ifdef HD_DBG
    cmp  dword [rel hd_dbgn], 60
    jae  .hd0
    inc  dword [rel hd_dbgn]
    push rsi
    lea  rsi, [rel hd_dbgm]
    call sub_puts
    pop  rsi
    mov  eax, r14d
    call sub_puthex32
    mov  edx, 0x680C
    GVR  rax
    movzx edx, word [rel vx_g + 48]
    add  rax, rdx
    add  rax, TF_GRAM
    mov  rax, [rax + 8]
    call sub_puthex32
    mov  al, 10
    call sub_putc
.hd0:
%endif
    mov  eax, r14d                       ;   through here until its own ATA driver
    shr  eax, 8                          ;   takes over): sectors from td_read/write
    cmp  al, 0x00
    je   .x
    cmp  al, 0x41
    je   .ext
    cmp  al, 0x42
    je   .hrd
    cmp  al, 0x43
    je   .hwr
    cmp  al, 0x48
    je   .hpar
    cmp  al, 0x08
    je   .hgeo
    cmp  al, 0x02
    je   .hchs
    cmp  al, 0x15
    je   .htyp
    jmp  .unk
.htyp:
    mov  word [r13], 0x0300              ; AH = 3: a fixed disk
    mov  dword [rel vx_g + 8], TD_SECTORS >> 16
    mov  dword [rel vx_g + 16], TD_SECTORS & 0xFFFF
    jmp  .x
.hgeo:                                   ; 1023 cylinders, 16 heads, 63 sectors
    mov  word [r13], 0
    mov  word [rel vx_g + 8], (0xFF << 8) | 0xC0 | 63
    mov  word [rel vx_g + 16], (15 << 8) | 1
    jmp  .x
.hpar:
    mov  edx, 0x680C
    GVR  rax
    mov  rdi, rax
    movzx eax, word [rel vx_g + 48]
    add  rdi, rax
    add  rdi, TF_GRAM
    mov  word [rdi + 2], 0
    mov  dword [rdi + 4], 1023
    mov  dword [rdi + 8], 16
    mov  dword [rdi + 12], 63
    mov  qword [rdi + 16], TD_SECTORS
    mov  word [rdi + 24], 512
    mov  word [r13], 0
    jmp  .x
.hchs:                                   ; AL sectors from CH/CL/DH to ES:BX
    movzx ecx, byte [rel vx_g + 9]       ; CH: cylinder low
    movzx eax, byte [rel vx_g + 8]       ; CL: sector | cylinder high << 6
    mov  edx, eax
    and  edx, 0xC0
    shl  edx, 2
    or   ecx, edx                        ; cylinder
    and  eax, 63                         ; sector (1-based)
    shl  ecx, 4
    movzx edx, byte [rel vx_g + 17]      ; DH: head
    add  ecx, edx                        ; cylinder * 16 + head
    imul ecx, ecx, 63
    lea  eax, [rcx + rax - 1]            ; LBA
    mov  r8d, eax
    mov  edx, 0x6806                     ; ES base + BX
    GVR  rax
    mov  rdi, rax
    movzx eax, word [rel vx_g + 24]
    add  rdi, rax
    add  rdi, TF_GRAM
    movzx ecx, r14b                      ; AL: count
    mov  word [r13], cx                  ; AH = 0, AL = sectors read
.hcl:test ecx, ecx
    jz   .x
    mov  eax, r8d
    call td_read
    add  rdi, 512
    inc  r8d
    dec  ecx
    jmp  .hcl
.hrd:
    call .dap                            ; rdi = buffer, r8 = LBA, ecx = count
.hrl:test ecx, ecx
    jz   .hok
    mov  eax, r8d
    call td_read
    add  rdi, 512
    inc  r8d
    dec  ecx
    jmp  .hrl
.hwr:
    call .dap
    mov  rsi, rdi
.hwl:test ecx, ecx
    jz   .hok
    mov  eax, r8d
    mov  dl, 1
    call td_write
    add  rsi, 512
    inc  r8d
    dec  ecx
    jmp  .hwl
.hok:
    mov  word [r13], 0
    jmp  .x
.dap:                                    ; the disk address packet at DS:SI
    mov  edx, 0x680C
    GVR  rax
    mov  rsi, rax
    movzx eax, word [rel vx_g + 48]
    add  rsi, rax
    add  rsi, TF_GRAM
    movzx ecx, word [rsi + 2]
    movzx edi, word [rsi + 6]
    shl  edi, 4
    movzx eax, word [rsi + 4]
    add  edi, eax
    add  rdi, TF_GRAM
    mov  r8, [rsi + 8]
    ret
.unk:
    lea  rsi, [rel tf_m_int]
    call sub_puts
    mov  eax, 0x13
    call sub_puthex32
    lea  rsi, [rel tf_m_ah]
    call sub_puts
    mov  eax, r14d
    call sub_puthex32
    mov  al, 10
    call sub_putc
    or   word [r13 + 6], 1
.x: pop  r14
    pop  r13
    mov  eax, 1
    ret

tf_vbemi:                                ; VESA mode 0x112's information
    dw 0x00FB                            ; supported, colour, graphics, linear
    dw 0, 0, 0, 0, 0
    dd 0
    dw 640 * 4, 640, 480
    db 8, 16, 1, 32, 1, 6, 0, 0, 1       ; one plane, 32 bits, direct colour
    db 8, 16, 8, 8, 8, 0, 8, 24, 0       ; red 16, green 8, blue 0
    dd TF_LFB, 0
    dw 0, 640 * 4
    db 0, 0, 8, 16, 8, 8, 8, 0, 8, 24
tf_vbemin   equ $ - tf_vbemi
tf_e820:
    dq 0, 0x9FC00
    dd 1
    dq 0x100000, TF_INNER - 0x100000
    dd 1
    dq TF_INNER, TF_INNSZ                ; reserved: our OS lives here inside it
    dd 2
    dq GX_HIG, GX_HISZ                   ; stepped, with the second GB: above 4 GB
    dd 1

tf_fpkey:   db "TempleOS face release"
tf_fpkeyn   equ $ - tf_fpkey
tf_m_fp:    db "[templeos] ISO fingerprint ",0
tf_m_fpok:  db ": the pinned TempleOS V5.03 release, immutable",10,0
tf_m_fpno:  db ": NOT the pinned V5.03 release (the face still runs it; release ISO: see README)",10,0
tf_m_def:   db 'U0 Hdgl(U8 *c=""){if (*c) StrCpy(0x21000000,c);Call(0x21100000);"%s",0x21001000;}',0
tf_m_live:  db "[templeos] live: this machine's keyboard and mouse are TempleOS's now. Scroll Lock gives them back",10,0
tf_m_sqlans: db 'Hdgl("sql");',0
tf_m_sqlq:  db "[templeos] the OS inside TempleOS asks the store: ",0
tf_m_sqlno: db "sql: no HDGL-SQL store in this runtime",10,0
tf_m_call:  db 'Call(0x21100000);"%s",0x21001000;',0
tf_m_innf:  db "[templeos] start the face first ('moire templeos'), then 'moire templeos inner <command>'",10,0
tf_m_inni:  db "[templeos] no inner OS on this stick (LBA 1024): install a gate6y image or later",10,0
tf_m_inn:   db "[templeos] our OS is in the face's reserved top 64 MB: 'moire templeos inner <command>' (after that TempleOS knows Hdgl(",34,"<command>",34,"); at its own prompt)",10,0
tf_m_said:  db "[templeos] the OS inside TempleOS sealed a say frame: playing it on the cable twice",10,0
tf_m0:      db "[templeos] TempleOS's own ISO as a face: substrate RAM, face firmware, every port an Omega node",10,0
tf_m1:      db "[templeos] ISO node: ",0
tf_m_ixno:  db "[templeos] no ISO list on this stick (LBA 4190208): drop one with drop-iso", 10, 0
tf_m_ixnf:  db "[templeos] that name isn't in the stick's ISO list (moire templeos isos)", 10, 0
tf_m2:      db " sectors of 2048 bytes read from the boot drive (LBA ",0
tf_m2b:     db ")",10,0
tf_m_noiso: db "[templeos] no ISO at LBA 81920 of the boot drive yet (install_image_to_disk(0x80, iso, start_lba=81920))",10,0
hd_dbgm:    db "[fw13 AX,LBA] ",0
hd_dbgk:    db "[fw16 key,ah / i / n] ",0
tf_m_nohd:  db "[templeos] its C: has no boot sector yet (install TempleOS onto C: first, then 'moire templeos boot')",10,0
tf_m_noboot:db "[templeos] the ISO has no El Torito no-emulation boot image",10,0
tf_m_self:  db "[templeos] self: TempleOS compiles itself (stepper), the L_i(z) gate takes its words from TempleOS's own memory as it does",10,0
tf_m_both:  db "[templeos] both: the stepper and the L_i(z) gate at the same time, on the same ISO",10,0
tf_m_novmx: db "[templeos] no usable VT-x here: this face needs the accelerator for now (stepper covers only the demo subset)",10,0
tf_m_at:    db 10,"[templeos] face at CS:RIP ",0
tf_m_cr0:   db "  CR0 ",0
tf_m_efer:  db "  EFER ",0
tf_m_exits: db "  exits ",0
tf_m_keep:  db "[templeos] resuming the face kept from the last command",10,0
tf_m_kept:  db "[templeos] face kept: 'moire templeos [ticks]' resumes it, 'moire templeos type <text>' types to it, 'moire templeos screen' shows it, 'moire templeos new' starts over",10,0
tf_m_given: db "[templeos] face interrupts given ",0
tf_m_refl:  db "  faults handed to its own handlers ",0
tf_m_pic:   db "  its PIC bases/masks ",0
tf_m_irq2:  db "  machine interrupts kept out ",0
tf_m_isok:  db "[templeos] ISO node already in substrate RAM from this boot",10,0
tf_m_why:   db "[templeos] exits since the last look, by reason (7 irq window, 10 cpuid, 28 cr, 30 port, 31/32 msr):",0
tf_m_lio:   db 10,"[templeos] last port ",0
tf_m_lin:   db " (in)",0
tf_m_lout:  db " (out)",0
tf_m_code:  db "  code at RIP:",0
tf_m_ports: db "[templeos] ports it touched (devices still to give it as nodes): ",0
tf_m_scr:   db "[templeos] its text screen:",10,0
tf_m_int:   db "[templeos] firmware call not given yet: INT ",0
tf_m_ah:    db " AX ",0
tf_m_exc:   db 10,"[templeos] the face faulted: vector ",0
tf_m_err:   db "  error ",0
tf_m_q:     db "  CR2/qual ",0
tf_m_cr3:   db "  CR3 ",0
tf_m_idt:   db "  IDT ",0
tf_m_irq:   db 10,"[templeos] machine interrupts kept out of the face so far: ",0

section .bss
alignb 8
tf_rsp_tmp: resq 1
fc_n:       resd 1
tf_iso_sec: resd 1                       ; the disc's 512-B sectors
tf_iso_ld:  resd 1                       ;   of them in memory (the rest as asked)
tf_fp:      resq 2
tf_sayn:    resd 1
tf_saylen:  resd 1
tf_sqln:    resd 1
tf_sqlgo:   resd 1
tf_inn_ok:  resb 1
tf_inn_def: resb 1
tf_vec:     resd 1
tf_nports:  resd 1
tf_hd:      resb 1
hd_dbgn:    resd 1
tf_lastio:  resd 1
tf_ports:   resw 32
tf_mode:    resb 1
tf_p61:     resb 1
tf_iso_ok:  resb 1

alignb 4

tf_isolba:  resd 1                       ; 0 or TF_ISO2_LBA
alignb 8
tf_kbt:     resq 1
tf_quiet:   resb 1
tf_cmos_ix: resb 1
tf_pit_ff:  resb 1
alignb 2
tf_pit_rl:  resw 1
tf_pit_cnt: resw 1
alignb 8
tf_nmsr:    resd 1
section .text
HIRES tf_sayq, 256                       ; (high bss: low memory is full)
HIRES tf_sqlq, 256
HIRES tf_msrs, 64 * 8                    ; 32 x (MSR, value)
%include "face_nodes.asm"
%include "face_disk.asm"
%include "face_rfos.asm"
%include "face_field.asm"
%include "world.asm"
section .text
HIRES gx_hi, 16                           ; 1: the face has RAM above 4 GB
HIRES sn_rnm, 16                          ; the save's rider name (0: templeos.save)
HIRES tf_vbm, 16                          ; the VESA mode set (0: text)
HIRES tf_why, 64 * 4                      ; (high bss: low memory is full)
HIRES tf_cmos, 128                         ; (high bss: low memory is full)
