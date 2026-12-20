; ============================================================
; HDGL MBR — sector 0 (512 bytes)
; Loads stage2 stub from sector 1 to 0x7E00, jumps there.
; Stage2 has the full space it needs for E820+A20+COM+LBA.
; phi-neutral: mov not xor throughout.
;
; Real-hardware boot (USB sticks): the first 62 bytes are a BPB-shaped gap,
; because BIOSes that treat a stick as a floppy/ZIP write drive geometry
; there; and the partition table at 0x1BE has one active entry over the
; whole image, so the BIOS boots the stick as a hard disk (DL = 0x80,
; INT 13h extensions). The MBR prints what it does on the screen.
; ============================================================
[bits 16]
[org 0x7C00]

    jmp short start
    nop
    times 62-($-$$) db 0        ; BPB area: the BIOS may write here

start:
    cli
    mov ax, 0
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7BF0
    sti
    jmp 0x0000:.cs0             ; some BIOSes enter at 07C0:0000
.cs0:
    mov [.drive], dl        ; save BIOS drive number
    mov si, .m_hello
    call .puts
    mov al, [.drive]
    call .puthex

    ; A20 fast-gate (quick path — stage2 will verify + KBC fallback)
    in  al, 0x92
    test al, 0x02
    jnz .a20_done
    or  al, 0x02
    and al, 0xFE
    out 0x92, al
.a20_done:

    ; Load stage2 (sector 1, 1 sector → 0x7E00)
    ; Try LBA first
    mov ah, 0x41
    mov bx, 0x55AA
    mov dl, [.drive]
    int 0x13
    jc  .chs
    cmp bx, 0xAA55
    jne .chs
    mov si, .m_lba
    call .puts
    ; LBA
    mov dword [.dap+8],  1
    mov dword [.dap+12], 0
    mov word  [.dap+2],  1
    mov word  [.dap+4],  0x7E00
    mov word  [.dap+6],  0
    mov ah, 0x42
    mov dl, [.drive]
    mov si, .dap
    int 0x13
    jc  .err
    jmp .go
.chs:
    mov si, .m_chs
    call .puts
    mov ah, 0x02
    mov al, 1
    mov ch, 0
    mov cl, 2
    mov dh, 0
    mov dl, [.drive]
    mov bx, 0x7E00
    int 0x13
    jc  .err
.go:
    mov si, .m_go
    call .puts
    mov dl, [.drive]
    jmp 0x0000:0x7E00

.err:
    mov si, .m_err
    call .puts
    mov al, ah
    call .puthex
.halt:
    cli
    hlt
    jmp .halt

.puts:                          ; si = text, BIOS teletype
    lodsb
    cmp al, 0
    je  .pd
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    jmp .puts
.pd:
    ret
.puthex:                        ; al
    push ax
    shr al, 4
    call .nib
    pop ax
    and al, 0x0F
.nib:
    add al, '0'
    cmp al, '9'
    jbe .np
    add al, 7
.np:
    mov ah, 0x0E
    mov bx, 0x0007
    int 0x10
    ret

.m_hello db 'HDGL mbr: drive ',0
.m_lba   db ' lba',0
.m_chs   db ' chs',0
.m_go    db ' -> stage2',13,10,0
.m_err   db ' DISK ERROR ',0
.drive db 0x80
.dap   db 0x10, 0x00, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

times 0x1B8-($-$$) db 0
    dd 0x48444721               ; disk signature
    dw 0
; partition 1: active, starts at LBA 1, covers the 40 MB image
    db 0x80, 0x00, 0x02, 0x00   ; active, CHS start 0/0/2
    db 0xDA, 0xFE, 0xFF, 0xFF   ; type 0xDA (non-filesystem data), CHS end = beyond CHS
    dd 1                        ; first LBA
    dd 81919                    ; sectors
    times 48 db 0               ; partitions 2-4 empty
dw 0xAA55
