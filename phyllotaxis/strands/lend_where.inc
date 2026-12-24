; lend_where.inc: where strands/lend.asm lives, and its doors
LD_LBA      equ 1248                     ; on the stick
LD_SECTORS  equ 64
LD_BASE     equ 0x0E780000               ; in memory (up to GX_TLB, 0x0E7F0000)
LD_OPEN     equ 8                        ; `wifi`: rsi = its words
LD_LINE     equ 16                       ; a line typed for it: rsi
LD_OFF      equ 24                       ; the adapter back to rfOS
LD_EV       equ 32                       ; its interrupt line and its clock
LD_WIN      equ 40                       ; rax = machine address → CF=0 if lent
LD_IO       equ 48                       ; a port: edx, ebx as tf_nodes → eax
LD_SEND     equ 56                       ; a datagram to the relay: rsi, ecx
LD_RECV     equ 64                       ; one from it: rdi (1500) → ecx (0 none)
LD_UP       equ 72                       ; → al = 1 once it is online
