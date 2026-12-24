; where strands/wormhole.asm sits: on the stick, and in memory once read
WM_LBA      equ 1216                     ; after the world's Ark (1152 + 64)
WM_SECTORS  equ 32
WM_BASE     equ 0x0E700000
WM_KEYLBA   equ 81900                    ; its owner's key: past the store's strands,
                                         ;   outside the identity's sectors (0..2047)
