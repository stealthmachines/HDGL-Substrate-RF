; where strands/wormhole.asm sits: on the stick, and in memory once read
WM_LBA      equ 1392                     ; past carry (1360..1391): room to grow (64 sectors, 1392..1455)
WM_SECTORS  equ 64
WM_BASE     equ 0x0E700000
WM_KEYLBA   equ 81900                    ; its owner's key: past the store's strands,
                                         ;   outside the identity's sectors (0..2047)
