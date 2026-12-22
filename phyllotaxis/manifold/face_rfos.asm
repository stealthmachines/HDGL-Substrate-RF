; face_rfos.asm — rfOS as a face: this OS, mutable and rebootable, inside
; itself.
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
.w0:cmp  dword [rsi], 'payl'
    jne  .w0i
    call rf_payload
    jmp  .x
.w0i:mov  bl, 1                           ; 1: boot it fresh, 2: run the kept one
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
tf_kind:    resb 1                       ; the kept face: 0 TempleOS, 1 rfOS
section .text

; ════════════════════════════════════════════════════════════════════════════
; The fabric loader's rule for a face's own bytes (HDGL-fabric hdgl_fabric.hdgl,
; LAYER 4): a payload is a glyph. Its bytes are cut into 4 KB chunks, each kept
; once in the block store under its Ω name (phimix of K_64 and the chunk); the
; list of names is itself kept as named blocks, and the name of that list is
; the payload's root. Its state is read in the stages of router64's analog
; engine (hdgl_analog.hdgl): Pluck = INIT (chunks being named), Sustain =
; DISCOVERED (all held), FineTune = CONFIGURED (on the stick), Lock = EXECUTED
; (every chunk read back from the store folds to its name and matches).
; Nothing of the payload is executed.
;   moire templeos payload     the TempleOS volume (the ISO node)
;   moire rfos payload         this OS's boot image (the disk's first 1 MB)
; ════════════════════════════════════════════════════════════════════════════
FL_SRC      equ 0x35000000               ; rfOS's image read here (1 MB)
FL_NAMES    equ 0x35100000               ; chunk → its 16-byte name (≤ 256 KB)
FL_LIST     equ 0x35140000               ; page of names → its name (one block)
FL_BUF      equ 0x35141000               ; one chunk read back
FL_MAXCH    equ 16384                    ; 64 MB

; fl_payload: rsi = the bytes, ecx = 4 KB chunks, rdx = its label. eax = 1 locked
fl_payload:
    push rbx
    push r12
    push r13
    push r14
    mov  r12, rsi
    mov  r13d, ecx
    mov  r14, rdx
    cmp  r13d, FL_MAXCH
    jbe  .n
    mov  r13d, FL_MAXCH
.n: mov  byte [rel fl_stage], 0          ; Pluck
    mov  dword [rel fl_bad], 0
    call bk_open
    test eax, eax
    jz   .no
    xor  ebx, ebx
.p: cmp  ebx, r13d                       ; each chunk named and kept once
    jae  .s
    mov  esi, ebx
    shl  rsi, 12
    add  rsi, r12
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  rdi, 4
    add  rdi, FL_NAMES
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    inc  ebx
    test ebx, 63
    jnz  .p
    OVTICK
    jmp  .p
.s: mov  byte [rel fl_stage], 1          ; Sustain: the names, as named pages
    mov  edi, r13d                       ; zeros after the last name, to the page end
    shl  rdi, 4
    add  rdi, FL_NAMES
    mov  ecx, r13d
    neg  ecx
    and  ecx, 255
    shl  ecx, 1
    xor  eax, eax
    rep  stosq
    mov  edi, FL_LIST
    mov  ecx, 512
    rep  stosq
    lea  ebx, [r13d + 255]
    shr  ebx, 8                          ; pages of names
    mov  [rel fl_pages], ebx
    xor  ebx, ebx
.g: cmp  ebx, [rel fl_pages]
    jae  .r
    mov  esi, ebx
    shl  esi, 12
    add  esi, FL_NAMES
    call bk_put
    test eax, eax
    jz   .no
    mov  edi, ebx
    shl  edi, 4
    add  edi, FL_LIST
    mov  rax, [rel bk_id]
    mov  [rdi], rax
    mov  rax, [rel bk_id + 8]
    mov  [rdi + 8], rax
    inc  ebx
    jmp  .g
.r: mov  esi, FL_LIST                    ; the root
    call bk_put
    test eax, eax
    jz   .no
    lea  rdi, [rel fl_root]
    lea  rsi, [rel bk_id]
    movsq
    movsq
    mov  byte [rel fl_stage], 2          ; FineTune: blocks, names, header on the stick
    call bk_sync
    test eax, eax
    jz   .no
    xor  ebx, ebx                        ; Lock: every chunk back by its name
.l: cmp  ebx, r13d
    jae  .lk
    mov  esi, ebx
    shl  rsi, 4
    add  rsi, FL_NAMES
    mov  edi, FL_BUF
    call bk_get
    test eax, eax
    jz   .lb
    mov  esi, ebx
    shl  rsi, 12
    add  rsi, r12
    mov  edi, FL_BUF
    mov  ecx, 512
    repe cmpsq
    je   .ln
.lb:inc  dword [rel fl_bad]
.ln:inc  ebx
    test ebx, 63
    jnz  .l
    OVTICK
    jmp  .l
.lk:cmp  dword [rel fl_bad], 0
    jne  .say
    mov  byte [rel fl_stage], 3          ; Lock
    jmp  .say
.no:
.say:
    mov  rsi, r14
    call sub_puts
    lea  rsi, [rel fl_m1]
    call sub_puts
    mov  eax, r13d
    call sub_putdec
    lea  rsi, [rel fl_m2]
    call sub_puts
    mov  rax, [rel fl_root]
    bswap rax
    call sub_puthex64
    mov  rax, [rel fl_root + 8]
    bswap rax
    call sub_puthex64
    lea  rsi, [rel fl_m3]
    call sub_puts
    movzx eax, byte [rel fl_stage]
    lea  rsi, [rel fl_st]
    lea  eax, [rax + rax*4]
    add  eax, eax
    add  rsi, rax
    call sub_puts
    lea  rsi, [rel fl_m4]
    call sub_puts
    mov  eax, [rel fl_bad]
    call sub_putdec
    lea  rsi, [rel fl_m5]
    call sub_puts
    xor  eax, eax
    cmp  byte [rel fl_stage], 3
    sete al
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; tf_payload: the TempleOS volume as a payload
tf_payload:
    cmp  byte [rel tf_iso_ok], 0
    jne  .h
    call tf_load_iso
    test eax, eax
    setnz byte [rel tf_iso_ok]
    jnz  .h
    lea  rsi, [rel tf_m_noiso]
    call sub_puts
    ret
.h: mov  ecx, [rel tf_iso_sec]
    add  ecx, 7
    shr  ecx, 3
    mov  esi, TF_ISO
    lea  rdx, [rel fl_l_t]
    jmp  fl_payload

; rf_payload: this OS's boot image as a payload
rf_payload:
    push rbx
    xor  ebx, ebx
.r: lea  eax, [rbx]
    mov  ecx, 512
    mov  edi, ebx
    shl  edi, 9
    add  edi, FL_SRC
    call disk_read
    test eax, eax
    jnz  .f
    add  ebx, 512
    cmp  ebx, RF_IMGSEC
    jb   .r
    pop  rbx
    mov  esi, FL_SRC
    mov  ecx, RF_IMGSEC / 8
    lea  rdx, [rel fl_l_r]
    jmp  fl_payload
.f: pop  rbx
    lea  rsi, [rel rf_m_imgf]
    jmp  sub_puts

fl_l_t:     db "[templeos payload]",0
fl_l_r:     db "[rfos payload]",0
fl_m1:      db " ",0
fl_m2:      db " chunks of 4 KB, root ",0
fl_m3:      db ", stage ",0
fl_m4:      db " (",0
fl_m5:      db " chunks not back as named)",10,0
fl_st:      db "Pluck",0,0,0,0,0
            db "Sustain",0,0,0
            db "FineTune",0,0
            db "Lock",0,0,0,0,0,0

section .bss
fl_root:    resb 16
fl_bad:     resd 1
fl_pages:   resd 1
fl_stage:   resb 1
section .text
