#!/usr/bin/env python3
"""
holyc_to_lz.py: HolyC -> L_i(z) gate words, the host-side twin of the
lowering pass inside rfOS (phyllotaxis/manifold/face_holyc.asm).

From Josef's holyc_to_lz.py (2026-12-23), refactored to the exact purpose:
every HolyC operation gives its exact result. A variable is a lattice cell
(a, b) holding a*phi + b in Z[phi] (768-bit a and b in rfOS); a plain
integer v is (0, v). FIRE (a, b) -> (a + b, a) multiplies by phi and WATER
(a, b) -> (b, a - b) divides by it, as in Josef's lz_gate_step.asm; HolyC
reaches them as Fire(x, n) and Water(x, n). The ORACLE check after FIRE and
WATER is the norm N = b*b + a*b - a*a, which each step must flip in sign.

This tool runs on a host (it is not part of the OS). Use it to see what the
pass inside rfOS will make of a program, and to check that the two agree:

    python3 tools/holyc_to_lz.py prog.HC          (listing)
    python3 tools/holyc_to_lz.py prog.HC -o p.lz  (gate words, 8 bytes each)
    python3 tools/holyc_to_lz.py prog.HC --run    (run them here, exactly)
    sh tests/holyc/check.sh                       (rfOS's pass against this one)

Gate word, 8 bytes little-endian (Josef's layout):
    0 op   1 step i (mod 256); a cell-to-cell word (COPY, ADD_CELL,
           SUB_CELL, MUL, CMP): its source slot, as in Josef's 06:50 script
    2..3 param (int16)   4 target slot
    5 z mode   6 flags   7 CRC8 (XOR of bytes 0..6, rotated left 1)
flags: bit 0 ORACLE (check the cell's norm after the step);
       bits 4..6 the relation of a compare (0 < 1 <= 2 > 3 >= 4 == 5 !=)
param: a count, a 16-bit constant, an export's stream tag, or a signed
       jump in words counted from the next word.
Opcodes 0x00..0x0C and 0xFF are Josef's (0x09 EXPORT, 0x0A COPY, 0x0B
ADD_CELL, 0x0C SUB_CELL from his 06:50 scripts); 0x0D..0x16 are what exact
HolyC needed besides; 0x17 is his PRINT with a TempleOS format (08:12).
Every script of his this came from: docs/HOLYC_SCRIPTS.md.

The HolyC the pass takes (more as TempleOS's own programs need it):
    I64 x;  I64 a = <e>, b;  U64 likewise
    x = <e>;  x += <e>;  x -= <e>;  x *= <e>;  x++;  x--;  x <<= n;  x >>= n;
    if (<a> <rel> <b>) <body> [else <body>]
    while (<a> <rel> <b>) <body>
    for (<x = e>; <a> <rel> <b>; <x++ / x += e / ...>) <body>
    <body> is { ... } or one statement; rel is < <= > >= == !=
    Print("text %d ...", <e>, ...);   "text %d ...", <e>, ...;   (%% is %)
    TempleOS's formats (Kernel/StrPrint.HC): %[-][0][w|*][.p|.*][, t l]
    [h?|h*|h[-]n] then d u x X b B c C n f; 'x' 'zzzz\n' are I64 constants
    and 'zzzz\n'; alone prints them (PutChars). 12345.0 and .00123 are
    F64 literals (Print's arguments): the cell's b holds their bits.
    Fire(x, n);  Water(x, n);       (multiply / divide by phi^n, n a number)
    Export(x);  WindExport(x);  DocPrint("%Z", x);   (the cell as a Float4096
                                     pair: "ZPHI4096:<320 Ascii85 atoms>")
    U0 Main() { ... }  Main;        (no arguments yet: the body runs where it
                                     stands, the call is taken as said)
    <e>: numbers (decimal, 0x), variables, + - * << >> (by a number), unary -,
    ( ); // and /* */ comments.
Anything else stops it with "not given yet: line N: <the text there>".
Values are exact integers in Z[phi] (768-bit a and b); a product or a
comparison whose parts pass 64 bits stops with its reason.
"""
import re
import struct
import sys

OPCODES = {
    "NOP": 0x00, "FIRE": 0x01, "WATER": 0x02, "NULL": 0x03, "SCALE": 0x04,
    "BRANCH": 0x05, "LOOP": 0x06, "IO_READ": 0x07, "JMP": 0x08,
    # 0x09..0x0C are Josef's (his 06:50 scripts); a cell-to-cell word carries
    # its source slot in byte 1, as his pack_gate_word does
    "EXPORT": 0x09,    # the cell as a Float4096 pair: "ZPHI4096:<320 atoms>"
    "COPY": 0x0A,      # cell = cell[src]
    "ADD_CELL": 0x0B,  # cell += cell[src]
    "SUB_CELL": 0x0C,  # cell -= cell[src]
    "LDI": 0x0D,   # cell = int16 param (sign-extended)
    "LDH": 0x0E,   # cell = cell * 65536 + uint16 param (wide constants)
    "ADDI": 0x0F,  # cell += int16 param
    "MUL": 0x10,   # cell *= cell[src]     (Z[phi] product)
    "NEG": 0x11,   # cell = -cell          (z = -2, the pi-flip)
    "CMP": 0x12,   # gate condition = cell <rel> cell[src]
    "CMPI": 0x13,  # gate condition = cell <rel> int16 param
    "PRINT": 0x14, # show cell
    "SHR": 0x15,   # cell >>= param (arithmetic, each of a and b)
    "TEXT": 0x16,  # show param bytes of text that follow (8 per word)
    # Josef's PRINT at 0x17 (08:12): the cell by a TempleOS Print format;
    # byte 1 aux, param width | precision << 8, z the format (PF_*), flags
    # PRTF_* (below). (Named PRINTF here: PRINT is 0x14's name since gate9e.)
    "PRINTF": 0x17,
    "HALT": 0xFF,
}
CELL_TO_CELL = ("COPY", "ADD_CELL", "SUB_CELL", "MUL", "CMP")
MAXSTEP = 200000000            # rfOS's own limit (a visitor's run: 4,000,000)

Z_MODES = {"0": 0x00, "1": 0x01, "i": 0x02, "1/phi": 0x03, "omega_f": 0x04,
           "-2": 0xFE, "-1": 0xFF}
RELS = {"<": 0, "<=": 1, ">": 2, ">=": 3, "==": 4, "!=": 5}
FLAG_ORACLE = 0x01

# PRINT 0x17 (PRINTF here), Josef's 08:06/08:12 layout, read by TempleOS's own StrPrintJoin
# (Kernel/StrPrint.HC on T:): z the format code, flags below, param low byte
# the width, high byte the precision, byte 1 the aux number (h<n>, signed;
# -128 is h?). A plain %d stays gate9f's PRINT (0x14): the whole cell.
PF_D, PF_X, PF_B, PF_C, PF_N, PF_U, PF_F = 0, 1, 2, 3, 5, 8, 9
PRTF_PAD_ZERO, PRTF_LEFT, PRTF_UPPER, PRTF_NEWLINE = 0x01, 0x02, 0x04, 0x08
PRTF_DECIMAL, PRTF_COMMA, PRTF_TRUNCATE, PRTF_AUX = 0x10, 0x20, 0x40, 0x80
AUX_QUESTION = -128
PF_CODES = {"d": (PF_D, 0), "u": (PF_U, 0), "x": (PF_X, 0), "X": (PF_X, PRTF_UPPER),
            "b": (PF_B, 0), "B": (PF_B, 0), "c": (PF_C, 0), "C": (PF_C, PRTF_UPPER),
            "n": (PF_N, 0), "f": (PF_F, 0)}
SLOTS = 253                # 253 ORACLE, 254 LOCK, 255 T_DRIVE (Josef's names)


class NotGiven(Exception):
    pass


HT_END, HT_NUM, HT_ID, HT_STR, HT_P, HT_CH, HT_F = 0, 1, 2, 3, 4, 5, 6


def f64_bits(n, p):
    """the F64 nearest n * 10^p (ties to even), as rfOS's hz_f64 finds it:
    scaled into [2^52, 2^53) by doubling, then one division"""
    if not n:
        return 0
    a, b, s = n * 10 ** max(p, 0), 10 ** max(-p, 0), 0
    while a < b << 52:
        a, s = a << 1, s + 1
    while a >= b << 53:
        b, s = b << 1, s - 1
    q, r = divmod(a, b)
    if 2 * r > b or (2 * r == b and q & 1):
        q += 1
        if q >> 53:
            q, s = q >> 1, s - 1
    return (1075 - s) << 52 | (q - (1 << 52))
ESC = {"n": 10, "t": 9}


def chars(raw):
    """a char constant's bytes: \\n and \\t, any other \\c is c"""
    out, i = bytearray(), 0
    while i < len(raw):
        c = raw[i]
        i += 1
        if c == "\\" and i < len(raw):
            c = raw[i]
            i += 1
            out.append(ESC.get(c, ord(c) & 0xFF))
        else:
            out.append(ord(c) & 0xFF)
    return bytes(out)
P2 = ("<<", ">>", "<=", ">=", "==", "!=", "++", "--", "+=", "-=", "*=")
NTOK = 16384
B1, B2 = 0x100, 0x200


def tokenize(src):
    """The same tokens rfOS makes: (kind, value, where)."""
    toks, i, n = [], 0, len(src)
    while True:
        while i < n and src[i] <= " ":
            i += 1
        if i >= n:
            break
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j + 1
            continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2)
            i = n if j < 0 else j + 2
            continue
        if len(toks) >= NTOK - 1:
            toks.append((HT_END, "cut", i))
            return toks
        c = src[i]
        if c == '"':
            j = i + 1
            while j < n and src[j] != '"':
                j += 2 if src[j] == "\\" else 1
            if j >= n or j - i - 1 > 255:
                toks.append((HT_P, '"', i))
                break
            toks.append((HT_STR, src[i + 1:j], i))
            i = j + 1
        elif c == "'":                  # 'x' 'zzzz\n': up to 8 bytes, an I64
            j = i + 1
            while j < n and src[j] != "'":
                j += 2 if src[j] == "\\" else 1
            b = chars(src[i + 1:j]) if j < n else b""
            if j >= n or not b or len(b) > 8:
                toks.append((HT_P, "'", i))
                break
            toks.append((HT_CH, int.from_bytes(b, "little"), i))
            i = j + 1
        elif c.isdigit() or (c == "." and i + 1 < n and src[i + 1].isdigit()):
            j = i                       # an F64: digits . digits (19 of each at most)
            while j < n and src[j].isdigit():
                j += 1
            if j < n and src[j] == "." and not src.startswith("0x", i) and not src.startswith("0X", i):
                k = j + 1
                while k < n and src[k].isdigit():
                    k += 1
                d = (src[i:j] + src[j + 1:k]).lstrip("0")
                if len(d) > 19 or k - j - 1 > 19:
                    toks.append((HT_P, ".", i))
                    break
                toks.append((HT_F, f64_bits(int(d or "0"), -(k - j - 1)), i))
                i = k
                continue
            if c == "0" and i + 1 < n and src[i + 1] in "xX":
                j = i + 2
                while j < n and src[j] in "0123456789abcdefABCDEF":
                    j += 1
                toks.append((HT_NUM, int(src[i + 2:j] or "0", 16), i))
            else:
                j = i
                while j < n and src[j].isdigit():
                    j += 1
                toks.append((HT_NUM, int(src[i:j]), i))
            i = j
        elif c == "_" or ("a" <= c.lower() <= "z"):
            j = i
            while j < n and (src[j] == "_" or src[j].isdigit() or "a" <= src[j].lower() <= "z") and j - i < 255:
                j += 1
            toks.append((HT_ID, src[i:j], i))
            i = j
        else:
            if src[i:i + 3] in ("<<=", ">>="):
                toks.append((HT_P, src[i:i + 3], i))
                i += 3
            elif src[i:i + 2] in P2:
                toks.append((HT_P, src[i:i + 2], i))
                i += 2
            else:
                toks.append((HT_P, c, i))
                i += 1
    toks.append((HT_END, None, n))
    return toks


class Lowering:
    """Mirrors face_holyc.asm's hz_lower call for call, so both make the
    same gate words."""

    def __init__(self, src):
        self.src = src
        self.t = tokenize(src)
        self.tp = 0
        self.words = []          # [op, param, slot, z, flags, text-bytes]
        self.names = []          # slot -> name ("" a temporary)
        self.blk = []
        self.skip = False
        self.nexp = 0            # Export()s so far: each one's stream tag

    # tokens
    def tok(self):
        return self.t[self.tp]

    def next(self):
        self.tp += 1

    def bad(self):
        k, v, at = self.tok()
        if k == HT_END:
            raise NotGiven("the program's end (a block left open?)")
        line = self.src.count("\n", 0, at) + 1
        rest = self.src[at:].split("\n")[0].rstrip("\r")[:40]
        raise NotGiven("line %d: %s" % (line, rest))

    def want(self, p):
        k, v, _ = self.tok()
        if k != HT_P or v != p:
            self.bad()
        self.next()

    def isid(self, w):
        k, v, _ = self.tok()
        return k == HT_ID and v == w

    # symbols
    def slot(self):
        if len(self.names) >= 253:
            self.bad()
        self.names.append("")
        return len(self.names) - 1

    def sym(self, name):
        if name in self.names:
            return self.names.index(name)
        s = self.slot()
        self.names[s] = name
        return s

    # words (each counts as one; TEXT also counts its bytes' words)
    def nw(self):
        return sum(1 + ((len(w[5]) + 7) // 8 if w[0] == "TEXT" else 0) for w in self.words)

    def emit(self, op, param, slot, z=0, flags=0):
        self.words.append([op, param, slot, z, flags, b""])
        return self.nw() - 1

    def word_at(self, n):
        k = 0
        for w in self.words:
            if k == n:
                return w
            k += 1 + ((len(w[5]) + 7) // 8 if w[0] == "TEXT" else 0)
        raise IndexError(n)

    def setp(self, n, p):
        self.word_at(n)[1] = p

    def patch_here(self, n):
        self.setp(n, self.nw() - n - 1)

    # constants, moves, expressions
    def const(self, slot, v):
        if v == 0:
            self.emit("NULL", 0, slot, 0xFF, 1)
        elif -32768 <= v <= 32767:
            self.emit("LDI", v, slot, 0, 1)
        else:
            u = -v if v < 0 else v
            u &= (1 << 64) - 1
            self.emit("NULL", 0, slot, 0xFF, 1)
            sh = 48
            while (u >> sh) & 0xFFFF == 0:
                sh -= 16
            while sh >= 0:
                self.emit("LDH", (u >> sh) & 0xFFFF, slot, 0, 1)
                sh -= 16
            if v < 0:
                self.emit("NEG", 0, slot, 0xFE, 1)

    def mov(self, dst, src):
        self.emit("COPY", src, dst, 0, 1)

    def fresh(self, v):
        s = self.slot()
        if v[0] == 0:
            self.const(s, v[1])
        else:
            self.mov(s, v[1])
        return s

    def assign(self, dst):
        v = self.eshift()
        if v[0] == 0:
            self.const(dst, v[1])
        elif v[1] != dst:
            self.mov(dst, v[1])

    def operand(self):
        v = self.eshift()
        return self.fresh(v) if v[0] == 0 else v[1]

    def eatom(self):
        k, v, _ = self.tok()
        if k in (HT_NUM, HT_CH):
            self.next()
            return (0, v)
        if k == HT_ID:
            s = self.sym(v)
            self.next()
            return (1, s)
        if k != HT_P:
            self.bad()
        if v == "(":
            self.next()
            r = self.eshift()
            self.want(")")
            return r
        if v != "-":
            self.bad()
        self.next()
        r = self.eatom()
        if r[0] == 0:
            return (0, -r[1])
        s = self.fresh(r)
        self.emit("NEG", 0, s, 0xFE, 1)
        return (1, s)

    def isp(self, *ps):
        k, v, _ = self.tok()
        return k == HT_P and v in ps

    def emul(self):
        v = self.eatom()
        while self.isp("*"):
            self.next()
            w = self.eatom()
            if v[0] == 0 and w[0] == 0:
                v = (0, v[1] * w[1])
                continue
            r = self.fresh(v)
            ws = w[1] if w[0] else self.fresh(w)
            self.emit("MUL", ws, r, 0, 1)
            v = (1, r)
        return v

    def eadd(self):
        v = self.emul()
        while self.isp("+", "-"):
            op = self.tok()[1]
            self.next()
            w = self.emul()
            if v[0] == 0 and w[0] == 0:
                v = (0, v[1] + w[1] if op == "+" else v[1] - w[1])
                continue
            r = self.fresh(v)
            if w[0] == 0 and -32768 <= w[1] <= 32767:
                self.emit("ADDI", w[1] if op == "+" else -w[1], r, 0, 1)
            else:
                ws = w[1] if w[0] else self.fresh(w)
                self.emit("ADD_CELL" if op == "+" else "SUB_CELL", ws, r, 0, 1)
            v = (1, r)
        return v

    def eshift(self):
        v = self.eadd()
        while self.isp("<<", ">>"):
            op = self.tok()[1]
            self.next()
            w = self.eadd()
            if w[0]:
                self.bad()
            if v[0] == 0:
                v = (0, v[1] << w[1] if op == "<<" else v[1] >> w[1])
                continue
            r = self.fresh(v)
            self.emit("SCALE" if op == "<<" else "SHR", w[1], r, 1, 1)
            v = (1, r)
        return v

    def rel(self):
        a = self.operand()
        k, v, _ = self.tok()
        if k != HT_P or v not in RELS:
            self.bad()
        r = RELS[v] << 4
        self.next()
        w = self.eshift()
        if w[0] == 0 and -32768 <= w[1] <= 32767:
            self.emit("CMPI", w[1], a, 2, r)
        else:
            ws = w[1] if w[0] else self.fresh(w)
            self.emit("CMP", ws, a, 2, r)

    def cond(self):
        self.want("(")
        self.rel()
        self.want(")")

    def simple(self):
        k, v, _ = self.tok()
        if k != HT_ID:
            self.bad()
        x = self.sym(v)
        self.next()
        k, op, _ = self.tok()
        if k != HT_P:
            self.bad()
        self.next()
        if op == "=":
            self.assign(x)
        elif op in ("++", "--"):
            self.emit("ADDI", 1 if op == "++" else -1, x, 0, 1)
        elif op in ("<<=", ">>="):
            k, n, _ = self.tok()
            if k != HT_NUM:
                self.bad()
            self.next()
            self.emit("SCALE" if op == "<<=" else "SHR", n, x, 1, 1)
        elif op in ("+=", "-=", "*="):
            w = self.eshift()
            if w[0] == 0 and op != "*=":
                d = w[1] if op == "+=" else -w[1]
                if -32768 <= d <= 32767:
                    self.emit("ADDI", d, x, 0, 1)
                    return
            ws = w[1] if w[0] else self.fresh(w)
            self.emit({"+=": "ADD_CELL", "-=": "SUB_CELL", "*=": "MUL"}[op], ws, x, 0, 1)
        else:
            self.bad()

    def text(self, buf):
        """a TEXT word, its bytes after it"""
        self.emit("TEXT", len(buf), 253)
        self.words[-1][5] = bytes(buf)

    def star(self, at, lo, hi):
        """a '*' in a format: its value, the next argument (a constant)"""
        self.want(",")
        k, v, _ = self.tok()
        if k not in (HT_NUM, HT_CH) or not lo <= v <= hi:
            self.tp = at
            self.bad()
        self.next()
        return v

    def fmt(self):
        """TempleOS's Print format, read as Kernel/StrPrint.HC reads it:
        %[-][0][width|*][.prec|.*][, t l][h?|h*|h[-]n]<code>; code d u x X b B
        c C, or %% for a %"""
        raw = self.tok()[1]
        at = self.tp
        self.next()
        buf = bytearray()

        def flush():
            if buf:
                self.text(buf)
                buf.clear()

        def no():
            self.tp = at
            self.bad()

        def num(i, top):
            v = 0
            while i < len(raw) and raw[i].isdigit():
                v = v * 10 + ord(raw[i]) - 48
                i += 1
                if v > top:
                    no()
            return v, i
        i = 0
        while i < len(raw):
            c = raw[i]
            i += 1
            if c == "%" and i < len(raw):
                if raw[i] == "%":
                    i += 1
                    buf.append(ord("%"))
                    continue
                fl, aux = 0, 0
                if raw[i] == "-":
                    fl |= PRTF_LEFT
                    i += 1
                if raw[i:i + 1] == "0":
                    fl |= PRTF_PAD_ZERO
                    i += 1
                width, i = num(i, 255)
                if raw[i:i + 1] == "*":
                    i += 1
                    width = self.star(at, 0, 255)
                dec = 0
                if raw[i:i + 1] == ".":
                    i += 1
                    fl |= PRTF_DECIMAL
                    dec, i = num(i, 255)
                    if raw[i:i + 1] == "*":
                        i += 1
                        dec = self.star(at, 0, 255)
                while True:
                    c = raw[i:i + 1]
                    if c == ",":
                        fl |= PRTF_COMMA
                    elif c == "t":
                        fl |= PRTF_TRUNCATE
                    elif c == "l":
                        pass
                    elif c == "h":
                        fl |= PRTF_AUX
                        i += 1
                        if raw[i:i + 1] == "?":
                            i += 1
                            aux = AUX_QUESTION
                        elif raw[i:i + 1] == "*":
                            i += 1
                            aux = self.star(at, -127, 127)
                        else:
                            ng = raw[i:i + 1] == "-"
                            i += ng
                            aux, i = num(i, 127)
                            aux = -aux if ng else aux
                        continue
                    else:
                        break
                    i += 1
                code = raw[i:i + 1]
                i += 1
                if code not in PF_CODES:
                    no()
                z, up = PF_CODES[code]
                if z != PF_C and fl & PRTF_AUX and aux != AUX_QUESTION and not -24 <= aux <= 24:
                    no()            # (units past Y or y)
                flush()
                self.want(",")
                k, v, _ = self.tok()
                if k == HT_F and self.t[self.tp + 1][0] == HT_P and self.t[self.tp + 1][1] in ",;)":
                    self.next()             # an F64 literal: its bits, as given
                    s = self.fresh((0, v - (1 << 64) if v >> 63 else v))
                else:
                    s = self.operand()
                p = (aux & 0xFF) << 16 | dec << 8 | width
                if p or z or fl | up:
                    self.emit("PRINTF", p, s, z, fl | up)
                else:
                    self.emit("PRINT", 0, s)
                continue
            if c == "\\" and i < len(raw):
                c = raw[i]
                i += 1
                c = {"n": "\n", "t": "\t"}.get(c, c)
            buf.append(ord(c) & 0xFF)
        flush()

    # blocks
    def body(self, kind, a, b, c):
        if self.isp("{"):
            self.next()
            self.blk.append([kind, a, b, c])
        else:
            self.blk.append([kind | B1 | B2, a, b, c])
            self.skip = True

    def close(self, kind, a, b, c):
        kind &= 0xFF
        if kind == 1:
            if self.isid("else"):
                j = self.emit("JMP", 0, 253, 3)
                self.patch_here(a)
                self.next()
                self.body(2, j, 0, 0)
                return True
            self.patch_here(a)
        elif kind == 2:
            self.patch_here(a)
        elif kind in (3, 5):
            if kind == 5:
                keep = self.tp
                self.tp = c
                self.simple()
                self.want(")")
                self.tp = keep
            j = self.emit("JMP", 0, 253, 3)
            self.setp(j, a - j - 1)
            self.patch_here(b)
        return kind == 1 and False

    def lower(self):
        while True:
            # a one-statement body that is done closes by itself
            if self.skip:
                self.skip = False
            else:
                while self.blk and self.blk[-1][0] & B1:
                    self.close(*self.blk.pop())
                    if self.skip:
                        self.skip = False
                        break
            k, v, _ = self.tok()
            if k == HT_END:
                if v == "cut":
                    raise NotGiven("longer than the pass holds (16384 tokens)")
                if self.blk:
                    self.bad()
                self.emit("HALT", 0, 253)
                return
            if k == HT_STR:
                self.fmt()
                self.want(";")
                continue
            if k == HT_CH:              # 'zzzz\n'; is PutChars: up to its 0
                b = v.to_bytes(8, "little").split(b"\0")[0]
                self.next()
                self.text(b)
                self.want(";")
                continue
            if k == HT_P:
                if v == "{":
                    self.next()
                    self.blk.append([4, 0, 0, 0])
                    continue
                if v == "}":
                    self.next()
                    if not self.blk or self.blk[-1][0] & B1:
                        self.bad()
                    self.close(*self.blk.pop())
                    continue
                if v == ";":
                    self.next()
                    continue
                self.bad()
            if k != HT_ID:
                self.bad()
            if v == "if":
                self.next()
                self.cond()
                j = self.emit("BRANCH", 0, 253, 2)
                self.body(1, j, 0, 0)
            elif v == "while":
                self.next()
                top = self.nw()
                self.cond()
                j = self.emit("LOOP", 0, 253, 3)
                self.body(3, top, j, 0)
            elif v == "for":
                self.next()
                self.want("(")
                self.simple()
                self.want(";")
                top = self.nw()
                self.rel()
                self.want(";")
                j = self.emit("LOOP", 0, 253, 3)
                step, depth = self.tp, 0
                while True:
                    kk, vv, _ = self.tok()
                    if kk == HT_END:
                        self.bad()
                    if kk == HT_P and vv == "(":
                        depth += 1
                    elif kk == HT_P and vv == ")":
                        if depth == 0:
                            break
                        depth -= 1
                    self.next()
                self.next()
                self.body(5, top, j, step)
            elif v == "Print":
                self.next()
                self.want("(")
                if self.tok()[0] != HT_STR:
                    self.bad()
                self.fmt()
                self.want(")")
                self.want(";")
            elif v in ("Fire", "Water"):
                self.next()
                self.want("(")
                kk, vv, _ = self.tok()
                if kk != HT_ID:
                    self.bad()
                s = self.sym(vv)
                self.next()
                self.want(",")
                kk, n, _ = self.tok()
                if kk != HT_NUM:
                    self.bad()
                self.next()
                self.emit(v.upper(), n, s, 0 if v == "Fire" else 0xFE, 1)
                self.want(")")
                self.want(";")
            elif v in ("Export", "WindExport", "DocPrint"):
                # Josef's EXPORT (0x09); DocPrint("%Z", x) is Export(x)
                self.next()
                self.want("(")
                if v == "DocPrint":
                    kk, vv, _ = self.tok()
                    if kk != HT_STR or vv != "%Z":
                        self.bad()
                    self.next()
                    self.want(",")
                kk, vv, _ = self.tok()
                if kk != HT_ID:
                    self.bad()
                s = self.sym(vv)
                self.next()
                self.emit("EXPORT", self.nexp & 0x7FFF, s, 0, 1)
                self.nexp += 1
                self.want(")")
                self.want(";")
            elif v in ("U0", "I64", "U64"):
                self.next()
                kk, name, _ = self.tok()
                if kk != HT_ID:
                    self.bad()
                self.next()
                if self.isp("("):
                    self.next()
                    self.want(")")
                    self.want("{")
                    self.blk.append([4, 0, 0, 0])
                    continue
                while True:
                    s = self.sym(name)
                    kk, vv, _ = self.tok()
                    if kk != HT_P:
                        self.bad()
                    if vv == "=":
                        self.next()
                        self.assign(s)
                    else:
                        self.const(s, 0)
                    if not self.isp(","):
                        break
                    self.next()
                    kk, name, _ = self.tok()
                    if kk != HT_ID:
                        self.bad()
                    self.next()
                self.want(";")
            else:
                n1 = self.t[self.tp + 1]
                n2 = self.t[self.tp + 2] if self.tp + 2 < len(self.t) else (HT_END, None, 0)
                if n1[0] == HT_P and n1[1] == ";":
                    self.next()
                elif n1[0] == HT_P and n1[1] == "(" and n2[0] == HT_P and n2[1] == ")":
                    self.next()
                    self.next()
                    self.next()
                else:
                    self.simple()
                self.want(";")


def lower_holyc(source):
    L = Lowering(source)
    L.lower()
    return L


def crc8(b7):
    c = 0
    for b in b7:
        c ^= b
    return ((c << 1) | (c >> 7)) & 0xFF


def pack(L):
    out = bytearray()
    n = 0
    for op, param, slot, z, fl, text in L.words:
        if op in CELL_TO_CELL:          # the source slot in byte 1
            b1, param = param & 0xFF, 0
        elif op == "PRINTF":            # the aux number in byte 1
            b1, param = (param >> 16) & 0xFF, param & 0xFFFF
        else:                           # the step i
            b1 = n & 0xFF
        h = struct.pack("<BBhBBB", OPCODES[op], b1,
                        param if param < 32768 else param - 65536, slot, z, fl)
        out += h + bytes([crc8(h)])
        n += 1
        if op == "TEXT":
            out += text + b"\0" * (-len(text) % 8)
            n += (len(text) + 7) // 8
    return bytes(out)


# ── TempleOS's Print (Kernel/StrPrint.HC, StrPrintJoin) ───────────────────
# Ported step by step; rfOS's hz_pfmt does the same steps. Where TempleOS
# goes through F64 (%n %f, %h<n>d engineering units) this works on the exact
# value and rounds once at the end, as the x87 does (to nearest, ties to
# even); TempleOS rounds each step too, so a step landing on a half (%.1f of
# 9.95) can show one more in the last place there. A value that would need
# more than 64 bits, or more than 20 places, stops the program with its
# reason.
M64 = (1 << 64) - 1
UNITS_POS = b" KMGTPEZY"
UNITS_NEG = b" m\xe6npfazy"        # \xe6 is TempleOS's mu


def tdiv(a, b):                      # HolyC / on I64: toward zero
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b > 0) else -q


def pf_digits(m, base, upper, every, tmp):
    """least digit first; a ',' every `every` (0: none); → the count left"""
    cc = every
    while True:
        d = m % base
        tmp.append(d + (48 if d < 10 else (55 if upper else 87)))
        m //= base
        if not m:
            return cc
        if every:
            cc -= 1
            if not cc:
                tmp.append(44)
                cc = every


def pf_num(out, tmp, fl, ln, neg, comma=0, cc=0):
    """sp_out_num, or sp_out_comma_num when comma (3 or 4) is given"""
    k = len(tmp)
    i = 1 if neg else 0
    if fl & PRTF_TRUNCATE and k + i > ln:
        k = max(ln - i, 0)
    if fl & PRTF_PAD_ZERO:
        if neg:
            out.append(45)
        if comma:
            cc = (ln - k - i + comma - cc + 1) % (comma + 1) + 1
        while i < ln - k:
            if comma:
                cc -= 1
                if not cc:
                    out.append(44)
                    cc = comma
                    i += 1
                    if i >= ln - k:
                        break
            out.append(48)
            i += 1
    else:
        out += b" " * max(ln - k - i, 0)
        if neg:
            out.append(45)
    out += bytes(reversed(tmp[:k]))


def pf_q(A, B, x):
    """A * 10^x / B (x either sign): the quotient, and how twice the
    remainder compares with the divisor (-1, 0, 1). rfOS's hz_bq does the
    same in 576-bit numbers (|x| up to 110); 2^128 - 1 (and -1) stands
    for "large"."""
    if not A or x < -110:
        return 0, -1
    num, den = A * 10 ** max(x, 0), B * 10 ** max(-x, 0)
    q, r = divmod(num, den)
    if x > 110 or q >> 128:
        return (1 << 128) - 1, -1
    return q, (2 * r > den) - (2 * r < den)


def pf_even(A, B, x):                # Round(d * 10^x): to nearest, ties even
    q, h = pf_q(A, B, x)
    return q + (h > 0 or (h == 0 and q & 1))


def pf_f(out, tmp, fl, ln, dec, A, B, t, neg):
    """sp_out_f for d = A/B * 10^t, dec places → None past 64 bits"""
    dec = max(dec, 0)
    i = dec
    if i and fl & PRTF_COMMA:
        i -= tdiv(i, 4)
    if i >= 18 or pf_q(A, B, t + i)[0] >= 10 ** 18:
        return None
    v = pf_even(A, B, t + i)
    i = dec
    if fl & PRTF_COMMA:
        cc = i & 3
        while i:
            i -= 1
            if i > 2:
                cc -= 1
                if cc < 0:
                    tmp.append(44)
                    cc = 2
                    i -= 1
                    if not i:
                        break
            tmp.append(v % 10 + 48)
            v //= 10
            if not i:
                break
    else:
        for _ in range(i):
            tmp.append(v % 10 + 48)
            v //= 10
    if dec:
        tmp.append(46)
    pf_digits(v, 10, False, 3 if fl & PRTF_COMMA else 0, tmp)
    pf_num(out, tmp, fl, ln, neg)
    return out


def pf_eng(out, fl, ln, dec, aux, A, B, neg):
    """sp_out_eng for d = A/B (%n, and %d / %u with h<n> or h?)"""
    tmp = bytearray()
    ln = ln or 12
    n = 0
    if A:
        n = 36                       # floor(log10 d), then down to a multiple of 3
        while pf_q(A, B, -n)[0] < 1:
            n -= 1
        n = n // 3 * 3
    t, j = -n, 0
    if fl & PRTF_AUX and -24 <= n <= 24:
        if aux == AUX_QUESTION:
            i = n // 3
        else:
            t, j, i = -aux, n - aux, tdiv(aux, 3)
        tmp.append(UNITS_NEG[-i] if i < 0 else UNITS_POS[i])
        if not fl & PRTF_DECIMAL:
            dec = ln - 3 - neg
            if j > 0:
                dec -= tdiv(4 * j, 3) if fl & PRTF_COMMA else j
            dec = pf_d1(A, B, t, dec)
    else:                            # e<n>: three digits at most, as TempleOS
        e, k = abs(n), 3
        while True:
            tmp.append(e % 10 + 48)
            e //= 10
            if not e or not k:
                break
            k -= 1
        if n < 0:
            tmp.append(45)
        tmp.append(101)
        if not dec:
            dec = pf_d1(A, B, t, ln - len(tmp) - 2 - neg)
    if dec is None or dec > 20 or pf_q(A, B, t)[0] >= 10 ** 18:
        return None                  # the value itself past 10^18
    if fl & PRTF_COMMA:
        if dec > 0 and not dec & 3:
            tmp.append(44)
        dec -= tdiv(dec, 4)
    return pf_f(out, tmp, fl, ln, dec, A, B, t, neg)


def pf_d1(A, B, t, dec):
    """the places left, one or two fewer when d1 = d + 10^(1-places)/2
    reaches 10 or 100 (d = A/B * 10^t); None past 20 places"""
    if dec > 20:
        return None
    q, h = pf_q(A, B, t + dec - 1)
    r = q + (h >= 0)                 # d * 10^(places-1) + 1/2, floored
    if dec < 0 or r >= 10 ** dec:    # (d1 is at least 1/2)
        if dec < -1 or r >= 10 ** (dec + 1):
            dec -= 1
        dec -= 1
    return dec


def f64_parts(v):
    """an F64's bits → (A, B, negative) with d = A/B; None past what Print
    shows here (2^-128 .. 2^117, no subnormals, no infinity or NaN)"""
    e, m = (v >> 52) & 0x7FF, v & ((1 << 52) - 1)
    if not e:
        return (0, 1, False) if not m else None
    x = e - 1075
    if not -128 <= x <= 64:
        return None
    m |= 1 << 52
    return (m << x, 1, bool(v >> 63)) if x >= 0 else (m, 1 << -x, bool(v >> 63))


def tos_print(z, fl, ln, dec, aux, v):
    """one PRINT word's text: v the cell's b as an I64 → bytes, None (past
    64 bits) or False (a format code not given)"""
    out, tmp = bytearray(), bytearray()
    m = v & M64
    if z == PF_C:
        t = m.to_bytes(8, "little").split(b"\0")[0]
        if fl & PRTF_UPPER:
            t = t.upper()
        if fl & PRTF_TRUNCATE and len(t) > ln:
            t = t[:ln]
        pad = b" " * max(ln - len(t), 0)
        one = t + pad if fl & PRTF_LEFT else pad + t
        return one * (aux if fl & PRTF_AUX and aux > 0 else 0 if fl & PRTF_AUX else 1)
    if z in (PF_D, PF_U):
        neg = z == PF_D and v < 0
        if neg:
            m = -v
        if fl & PRTF_AUX:
            return pf_eng(out, fl, ln, dec, aux, m, 1, neg)
        if fl & PRTF_COMMA:
            cc = pf_digits(m, 10, False, 3, tmp)
            pf_num(out, tmp, fl, ln, neg, 3, cc)
        else:
            pf_digits(m, 10, False, 0, tmp)
            pf_num(out, tmp, fl, ln, neg)
        return bytes(out)
    if z in (PF_N, PF_F):
        r = f64_parts(m)
        if not r:
            return r
        A, B, neg = r
        if z == PF_N:
            return pf_eng(out, fl | PRTF_TRUNCATE, ln, dec, aux, A, B, neg)
        return pf_f(out, tmp, fl, ln, dec, A, B, 0, neg)
    if z in (PF_X, PF_B):
        base = 16 if z == PF_X else 2
        if fl & PRTF_COMMA:
            cc = pf_digits(m, base, fl & PRTF_UPPER, 4, tmp)
            pf_num(out, tmp, fl, ln, False, 4, cc)
        else:
            pf_digits(m, base, fl & PRTF_UPPER, 0, tmp)
            pf_num(out, tmp, fl, ln, False)
        return bytes(out)
    return False


# ── an exact reference run, to check rfOS against ──────────────────────────
def wind_cell(a, b):
    """Josef's wind_export_cell: a then b, each 768 bits as 64 uint16
    base-4096 limbs, least first (256 bytes); negatives as rfOS holds them
    (two's complement in 768 bits)."""
    out = bytearray()
    for v in (a, b):
        v &= (1 << 768) - 1
        for _ in range(64):
            out += struct.pack("<H", v & 0xFFF)
            v >>= 12
    return bytes(out)


def atoms85(data):
    """Ascii85, standard alphabet '!'..'u', 4 bytes big-endian per group of 5
    atoms, no 'z' shorthand (as rfOS writes it)."""
    import base64
    return base64.a85encode(data).replace(b"z", b"!!!!!").decode("ascii")


def run(blob, out=sys.stdout, cells=None, maxstep=MAXSTEP):
    a, b = cells if cells else ([0] * 256, [0] * 256)
    pc, cond, steps, work = 0, False, 0, 0
    inv = {v: k for k, v in OPCODES.items()}

    def norm(s):
        return b[s] * b[s] + a[s] * b[s] - a[s] * a[s]

    def val(s):
        return b[s] + a[s] * 1.6180339887498948 if a[s] else b[s]

    while True:
        if pc < 0 or pc + 8 > len(blob):
            return "stopped: a word outside the program (a jump left it, or no HALT at its end) after %d steps" % steps
        steps += 1
        work += 1
        if work >= maxstep:
            return "stopped: the step limit without HALT after %d steps" % steps
        w = blob[pc:pc + 8]
        if crc8(w[:7]) != w[7]:
            return "CRC8 failed at word %d" % (pc // 8)
        op, src, p, s, z, fl, _ = struct.unpack("<BBhBBBB", w)
        name = inv.get(op, "??")
        pc += 8
        n0 = norm(s)
        if name in ("FIRE", "WATER") and p > 0:
            work += p
        if name == "HALT":
            return "HALT after %d steps" % steps
        elif name == "NOP":
            pass
        elif name == "FIRE":
            for _ in range(p):
                a[s], b[s] = a[s] + b[s], a[s]
        elif name == "WATER":
            for _ in range(p):
                a[s], b[s] = b[s], a[s] - b[s]
        elif name == "NULL":
            a[s] = b[s] = 0
        elif name == "SCALE":
            a[s] <<= p & 0x3FF
            b[s] <<= p & 0x3FF
        elif name == "SHR":
            a[s] >>= p & 0x3FF
            b[s] >>= p & 0x3FF
        elif name == "LDI":
            a[s], b[s] = 0, p
        elif name == "LDH":
            b[s] = b[s] * 65536 + (p & 0xFFFF)
        elif name == "ADDI":
            b[s] += p
        elif name == "ADD_CELL":
            a[s] += a[src]
            b[s] += b[src]
        elif name == "SUB_CELL":
            a[s] -= a[src]
            b[s] -= b[src]
        elif name == "MUL":
            c, d = a[src], b[src]
            a[s], b[s] = a[s] * c + a[s] * d + b[s] * c, a[s] * c + b[s] * d
        elif name == "NEG":
            a[s], b[s] = -a[s], -b[s]
        elif name == "COPY":
            a[s], b[s] = a[src], b[src]
        elif name == "EXPORT":
            out.write("ZPHI4096:" + atoms85(wind_cell(a[s], b[s])) + "\n")
        elif name in ("CMP", "CMPI"):
            x = val(s)
            y = p if name == "CMPI" else val(src)
            cond = [x < y, x <= y, x > y, x >= y, x == y, x != y][(fl >> 4) & 7]
        elif name in ("BRANCH", "LOOP"):
            if not cond:
                pc += p * 8
        elif name == "JMP":
            pc += p * 8
        elif name == "PRINT":
            out.write(str(b[s]) if not a[s] else "%d*phi%+d" % (a[s], b[s]))
            if p:
                out.write("\n")
        elif name == "PRINTF":
            v = b[s] & M64
            r = tos_print(z, fl, p & 0xFF, (p >> 8) & 0xFF, src - 256 if src > 127 else src,
                          v - (1 << 64) if v >> 63 else v)
            if r is None:
                return "stopped: a Print format past 64 bits after %d steps" % steps
            if r is False:
                return "a Print format not given after %d steps" % steps
            out.write(r.decode("latin-1"))
            if fl & PRTF_NEWLINE:
                out.write("\n")
        elif name == "TEXT":
            n = p & 0xFFFF
            if pc + (n + 7) // 8 * 8 > len(blob):
                return "stopped: a word outside the program (a jump left it, or no HALT at its end) after %d steps" % steps
            out.write(blob[pc:pc + n].decode("latin-1"))
            pc += (n + 7) // 8 * 8
        else:
            return "unknown op %02X at word %d" % (op, pc // 8 - 1)
        if fl & FLAG_ORACLE and name in ("FIRE", "WATER"):
            if norm(s) != n0 * (-1) ** p:
                return "ORACLE: norm broke at word %d" % (pc // 8 - 1)


def listing(L, blob):
    inv = {v: k for k, v in OPCODES.items()}
    names = dict(enumerate(n or "$t%d" % i for i, n in enumerate(L.names)))
    names[253] = "ORACLE_GATE"
    pc, w = 0, 0
    while pc < len(blob):
        op, st, p, s, z, fl, c = struct.unpack("<BBhBBBB", blob[pc:pc + 8])
        name = inv[op]
        extra = ""
        if name in ("BRANCH", "LOOP", "JMP"):
            extra = "-> word %d" % (w + 1 + p)
        elif name in CELL_TO_CELL:
            extra = names.get(st, "?")
        elif name == "EXPORT":
            extra = "Float4096 #%d" % p
        elif name == "PRINTF":
            extra = "fmt %d flags %02X width %d prec %d aux %d" % (z, fl, p & 0xFF, (p >> 8) & 0xFF,
                                                                 st - 256 if st > 127 else st)
        elif name == "TEXT":
            extra = repr(blob[pc + 8:pc + 8 + p].decode("latin-1"))
        print("%4d  %016X  %-6s %-11s %6d  %s" % (w, struct.unpack("<Q", blob[pc:pc + 8])[0], name,
                                                   names.get(s, "?"), p, extra))
        pc += 8
        w += 1
        if name == "TEXT":
            pc += (p + 7) // 8 * 8
            w += (p + 7) // 8


# Josef's names (send_holyc_to_ark.py imports them)
def emit_bytecode(L, out_path=None):
    blob = pack(L)
    if out_path:
        open(out_path, "wb").write(blob)
    return blob


def disasm_bytecode(blob, L=None):
    if L is None:
        L = Lowering("")
    listing(L, blob)


if __name__ == "__main__":
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        sys.exit(0)
    src = open(args[0], encoding="latin-1").read()
    sys.stdout.reconfigure(encoding="latin-1")  # byte for byte, as rfOS shows it
    try:
        L = lower_holyc(src)
    except NotGiven as e:
        print("not given yet: %s" % e)
        sys.exit(1)
    blob = pack(L)
    if "-o" in args:
        open(args[args.index("-o") + 1], "wb").write(blob)
    if "--run" in args:
        print("\n[" + run(blob) + "]")
    else:
        listing(L, blob)
