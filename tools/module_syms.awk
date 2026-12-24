# module_syms.awk: MODULE.asm substrate.map -> the payload's addresses the
# module names but doesn't define, as equs
FNR == NR {
    sub(/;.*/, "")
    if (match($0, /^[A-Za-z_][A-Za-z0-9_]*:/)) own[substr($0, 1, RLENGTH - 1)] = 1
    while (match($0, /[A-Za-z_][A-Za-z0-9_]*/)) {
        w[substr($0, RSTART, RLENGTH)] = 1
        $0 = substr($0, RSTART + RLENGTH)
    }
    next
}
# a map line is "address address name", or "address name" for an equ
(NF == 3 || NF == 2) && $1 ~ /^[0-9A-F]+$/ && !($NF in own) && ($NF in w || $NF ~ /^hw_/) { print $NF " equ 0x" $1 }
END { print "OV_TXB equ 0x0C61000\nOV_RXB equ 0x0C63000\nSAY_MAX equ 227" }
