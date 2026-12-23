; face_rfos.asm — rfOS as a face: this OS, mutable and rebootable, inside
; itself. (`moire rfos field`: mutable rfOS's memory as a field, face_field.asm.)
;
; The face is the same VT-x face TempleOS runs in. Its C: is a private face
; disk like Temple's (`temple_rfos` in HDGL-SQL, its 4 KB blocks in the block
; store under one signed root), and it boots from that C: the way
; `moire templeos boot` does: the face's firmware reads C:'s sector 0 to
; 0:7C00 and serves INT 13h for drive 0x80 from C:. The first time, C:'s
; first 1 MB is this OS's own boot image, read from the disk this machine
; booted from. Everything the rfOS inside writes (its HDGL-SQL store, its
; files) lands on its C:, so it keeps it through a stop, a reboot of the
; face (`moire rfos new`) and a reboot of the machine.
;
;   moire rfos [N]          run it N rounds (booted from its C: the first time)
;   moire rfos new          reboot it (its C: is kept)
;   moire rfos image        this OS's current boot image onto its C:, then
;                           reboot it (its store, past the image, is kept)
;   moire rfos screen | type <text> | live | off | disk ...   as for TempleOS
; ════════════════════════════════════════════════════════════════════════════

RF_IMGSEC   equ 2048                     ; this OS's boot image: the disk's first 1 MB

rf_face:                                 ; rsi past "rfos"
    push rbx
    push r12
    mov  r12, rsi
    call ff_word                         ; "field": mutable rfOS's memory as a field
    cmp  eax, 'fiel'                     ;   (face_field.asm)
    jne  .nf
    call ff_skip
    call ff_cmd
    jmp  .x
.nf:mov  rsi, r12                         ; mutable rfOS: a face of this rfOS
    call fp_rfos                         ;   (face_pages.asm), no VT-x
    jmp  .x
    ; its C: is the private face disk "rfos"; Temple's name is remembered
    call td_nm0
    cmp  dword [rel td_name], 'rfos'
    jne  .sw
    cmp  byte [rel td_name + 4], 0
    je   .ld
.sw:lea  rsi, [rel td_name]
    lea  rdi, [rel rf_tname]
    mov  ecx, 32
    rep  movsb
    lea  rsi, [rel rf_l_name]
    call td_cmd
.ld:call td_load
    cmp  byte [rel td_loaded], 0
    jne  .w
    lea  rsi, [rel rf_m_nost]
    call sub_puts
    jmp  .x
.w: mov  rsi, r12
.sp:cmp  byte [rsi], ' '
    jne  .w0
    inc  rsi
    jmp  .sp
.w0:mov  bl, 1                           ; 1: boot it fresh, 2: run the kept one
    cmp  dword [rsi], 'imag'
    jne  .w1
    add  rsi, 5
    call rf_image
    jmp  .go
.w1:cmp  word [rsi], 'ne'
    jne  .w2
    cmp  byte [rsi + 2], 'w'
    jne  .w2
    add  rsi, 3
    jmp  .cp
.w2:cmp  byte [rel vx_alive], 0          ; the kept face is rfOS: it goes on
    je   .cp
    cmp  byte [rel tf_kind], 1
    jne  .cp
    mov  bl, 2
    jmp  .go
.cp:push rsi                             ; its C: empty: this OS's image first
    xor  eax, eax
    call td_find
    pop  rsi
    test rax, rax
    jnz  .go
    call rf_image
.go:mov  [rel tf_rfgo], bl
    pop  r12
    pop  rbx
    jmp  tf_cmd
.x: pop  r12
    pop  rbx
    ret

; rf_image: the boot disk's first RF_IMGSEC sectors onto C:, queued for its
; table like any write the face makes
rf_image:
    push rsi
    push rbx
    lea  rsi, [rel rf_m_img]
    call sub_puts
    xor  ebx, ebx
.r: mov  eax, ebx
    mov  ecx, 8
    mov  rdi, TD_BUF
    call disk_read
    test eax, eax
    jnz  .f
    mov  rsi, TD_BUF
    mov  ecx, 8
.s: mov  eax, ebx
    mov  dl, 1
    call td_write
    add  rsi, 512
    inc  ebx
    loop .s
    cmp  ebx, RF_IMGSEC
    jb   .r
    call td_flush                        ; into the block store now, one root
    lea  rsi, [rel rf_m_img2]
    call sub_puts
    pop  rbx
    pop  rsi
    ret
.f: lea  rsi, [rel rf_m_imgf]
    call sub_puts
    pop  rbx
    pop  rsi
    ret

; rf_temple: TempleOS asked for while C: is rfOS's: Temple's own C: back
rf_temple:
    cmp  dword [rel td_name], 'rfos'
    jne  .x
    cmp  byte [rel td_name + 4], 0
    jne  .x
    push rsi
    lea  rdi, [rel rf_l_buf]
    mov  byte [rdi], ' '
    inc  rdi
    lea  rsi, [rel rf_tname]
    cmp  byte [rsi], 0
    jne  .c
    lea  rsi, [rel rf_l_c]
.c: lodsb
    stosb
    test al, al
    jnz  .c
    lea  rsi, [rel rf_l_buf]
    call td_cmd
    pop  rsi
.x: ret

rf_l_name:  db " rfos",0
rf_l_c:     db "c",0
rf_m_nost:  db "[rfos] its C: needs the HDGL-SQL store: sql open <secret>",10,0
rf_m_img:   db "[rfos] this OS's boot image (1 MB) onto its C: ...",10,0
rf_m_img2:  db "[rfos] on its C:, written to the block store",10,0
rf_m_imgf:  db "[rfos] the boot disk would not read: its C: is unchanged",10,0

section .bss
rf_tname:   resb 32
rf_l_buf:   resb 40
tf_rfgo:    resb 1                       ; from moire rfos: 1 fresh, 2 the kept one
tf_rfnow:   resb 1
tf_f12:     resb 1                       ; F12 pressed in a face: back to the console
tf_kind:    resb 1                       ; the kept face: 0 TempleOS, 1 rfOS
section .text

