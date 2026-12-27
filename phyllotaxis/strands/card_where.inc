; card_where.inc: where strands/card.asm sits (`card`)
CS_LBA      equ 1312                     ; on the stick, after lend (1248 + 64)
CS_SECTORS  equ 16
CS_BASE     equ 0x0C64000                ; in memory: the hatch's free pages, up to ZR_IDT
