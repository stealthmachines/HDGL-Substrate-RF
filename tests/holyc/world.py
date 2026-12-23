#!/usr/bin/env python3
# world.py: the world line's HolyC commands (seed, exec+, exec, run) in
# rfOS's face_holyc.asm, built as a host program (check.sh passes its path),
# fed lines as a telnet visitor's would come: Josef's fib_768_bench through
# send_holyc_to_ark.py's lines, a seed kept for the exec after it, and every
# way a visitor's words could leave their bounds.
import os, re, sys, struct, subprocess
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, R + "/tools")
from holyc_to_lz import lower_holyc, emit_bytecode, crc8, OPCODES
from send_holyc_to_ark import exec_lines, encode_atoms85, unpack_zphi4096_response
HZ = sys.argv[1]
def world(lines):
    return subprocess.run([HZ, "world"], input=("\n".join(lines) + "\n").encode(), capture_output=True).stdout.decode()
def w(op, p=0, slot=0, b1=0, fl=0):
    h = struct.pack("<BBhBBB", OPCODES[op], b1, p, slot, 0, fl)
    return h + bytes([crc8(h)])
def zp(out):
    return [unpack_zphi4096_response(l.split("ZPHI4096:")[1]) for l in out.splitlines() if "ZPHI4096:" in l]
ok = 0; bad = 0
def check(name, cond, out=""):
    global ok, bad
    if cond: ok += 1; print("ok   ", name)
    else: bad += 1; print("FAIL ", name); print(out[:1500])
# 1. seed: cell 0 = 5 phi + 3
o = world(["seed 5 3"]); c = zp(o)
check("seed 5 3 -> ZPHI4096 (5, 3)", len(c) == 1 and c[0]["a"] == 5 and c[0]["b"] == 3, o)
o = world(["seed ffffffffffffffff 0"]); c = zp(o)
check("seed 2^64-1 zero-extended", c and c[0]["a"] == 2**64 - 1, o)
check("seed without numbers", "seed <hex a>" in world(["seed"]) and "seed <hex a>" in world(["seed 12 zz"]))
# 2. fib bench through exec lines, Fibonacci exact
blob = emit_bytecode(lower_holyc(open(R + "/tests/holyc/fib_768_bench.HC").read()))
ls = exec_lines(blob); o = world(ls); c = zp(o)
F = [0, 1]
while len(F) < 800: F.append(F[-1] + F[-2])
want = [(F[n], F[n - 1]) for n in (2, 182, 362, 542, 727)]
check("fib_768_bench: 5 exports = (F_n, F_n-1) for n = 2,182,362,542,727 (%d line)" % len(ls),
      [(x["a"], x["b"]) for x in c] == want and "HALT" in o, o)
nl = c and sum(1 for d in c[-1]["a_limbs"] if d)
check("F_727 > 2^500: %s bits, %s non-zero limbs of 64" % (c and c[-1]["a"].bit_length(), nl), c and c[-1]["a"] > 2**500 and nl == (c[-1]["a"].bit_length() + 11) // 12, o)
# 3. a longer program in parts (exec+ ... exec)
src = "I64 x = 1;\n" + "".join("x += %d;\nExport(x);\n" % i for i in range(1, 30))
blob = emit_bytecode(lower_holyc(src)); ls = exec_lines(blob); o = world(ls); c = zp(o)
check("%d words in %d lines, joined and run" % (len(blob) // 8, len(ls)),
      len(ls) > 1 and [x["b"] for x in c] == [1 + sum(range(1, i + 1)) for i in range(1, 30)], o)
# 4. seed persists for exec (visitor's lattice kept)
blob = emit_bytecode(lower_holyc("Fire(s, 1);\nExport(s);\n"))   # s is slot 0
o = world(["seed 5 3"] + exec_lines(blob)); c = zp(o)
check("seed then exec: FIRE on the seeded cell (8, 5)", len(c) == 2 and (c[1]["a"], c[1]["b"]) == (8, 5), o)
# 5. bounds
def ex(words): return world(exec_lines(b"".join(words)))
o = ex([w("JMP", 100), w("HALT")]); check("jump past the end stops", "outside the program" in o, o)
o = ex([w("JMP", -5), w("HALT")]); check("jump before the start stops", "outside the program" in o, o)
o = ex([w("NOP"), w("NOP")]); check("no HALT at the end stops", "outside the program" in o, o)
o = ex([w("TEXT", 200), w("HALT")]); check("text past the end stops", "outside the program" in o, o)
o = ex([w("NOP"), w("JMP", -2)]); check("endless loop stops at the step limit", "step limit" in o, o)
o = ex([w("LDI", 1), w("FIRE", 1000), w("WATER", 1000), w("JMP", -3)])
m = re.search(r"after (\d+) steps", o)
check("FIRE/WATER turns count as steps (%s words)" % (m and m.group(1)), "step limit" in o and m and int(m.group(1)) < 10000, o)
o = ex([w("SCALE", 0x7FFF, 7), w("SHR", -1, 9), w("COPY", 0, 255, 254), w("ADD_CELL", 0, 254, 255), w("HALT")])
check("shifts and slots stay in range", "HALT after 5" in o, o)
bw = bytearray(w("HALT")); bw[3] ^= 1
o = ex([bytes(bw)]); check("a CRC8 fault stops", "CRC8" in o, o)
o = ex([bytes([0x30, 0, 0, 0, 0, 0, 0, crc8(bytes([0x30, 0, 0, 0, 0, 0, 0]))])]); check("an unknown op stops", "unknown gate word" in o, o)
o = world(["exec !!!!"]); check("atoms not in groups of 5", "Ascii85 gate words" in o, o)
o = world(["exec !!!!!"]); check("4 bytes: not whole words", "Ascii85 gate words" in o, o)
o = world(["exec s8W-\"s8W-\""]); check("a group past 32 bits", "Ascii85 gate words" in o, o)
big = encode_atoms85(w("NOP") * 129)
o = world(["exec+ " + big[i:i + 190] for i in range(0, len(big), 190)] + ["exec "]); check("past 1024 bytes refused", "Ascii85 gate words" in o, o)
o = world(["run"]); check("run with no resident program", "no resident program" in o, o)
o = world(["look"]); check("other lines left to the world", o == "", o)
# 6. several visitors at once (each line "@<visitor> <line>", as ark telnet
#    tags them): their exec+ lines never mix, nor do their cells
src = "I64 x = 1;\n" + "".join("x += %d;\nExport(x);\n" % i for i in range(1, 30))
la = exec_lines(emit_bytecode(lower_holyc(src)))
lb = exec_lines(emit_bytecode(lower_holyc(src.replace("I64 x = 1;", "I64 x = 1000;"))))
mix = []
for i in range(max(len(la), len(lb))):
    if i < len(la): mix.append("@a " + la[i])
    if i < len(lb): mix.append("@b " + lb[i])
o = world(mix); c = zp(o)
want_a = [1 + sum(range(1, i + 1)) for i in range(1, 30)]
want_b = [1000 + sum(range(1, i + 1)) for i in range(1, 30)]
got = [x["b"] for x in c]
check("two visitors' exec+ lines interleaved: each program whole (%d + %d lines)" % (len(la), len(lb)),
      len(la) > 1 and sorted(got) == sorted(want_a + want_b) and got[:29] in (want_a, want_b), o)
blob = emit_bytecode(lower_holyc("Export(s);\n"))
o = world(["@a seed 5 3", "@b " + exec_lines(blob)[0], "@a " + exec_lines(blob)[0]]); c = zp(o)
check("a visitor never sees another's cells; the first is told theirs were cleared",
      [(x["a"], x["b"]) for x in c] == [(5, 3), (0, 0), (0, 0)] and "your cells were cleared" in o, o)
o = world(["@a seed 5 3", "@a " + exec_lines(blob)[0]]); c = zp(o)
check("alone, a visitor's seed stays for their exec", [(x["a"], x["b"]) for x in c] == [(5, 3), (5, 3)] and "cleared" not in o, o)
# 7. broken exec+ streams
o = world(["@a " + la[0], "@a exec-"] + ["@a " + l for l in la]); c = zp(o)
check("exec- drops a partial program; the whole one sent after it runs whole",
      "partial program is dropped" in o and [x["b"] for x in c] == want_a, o)
lines = ["@%x %s" % (v, la[0]) for v in range(1, 10)] + ["@1 " + l for l in la[1:]] + ["@1 " + l for l in la]
o = world(lines); c = zp(o)
check("9 visitors at once: the one pushed out is refused to its exec, then runs whole",
      "part of your program was dropped" in o and [x["b"] for x in c] == want_a, o)
print("== world line: %d passed, %d failed" % (ok, bad))
sys.exit(1 if bad else 0)
