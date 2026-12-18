#!/usr/bin/env python3
"""Gate 4: decode the octave-ladder frame out of a captured wav on the host,
independently of the guest's receiver. Symbol = 256 samples, rung k makes
2^k whole turns per symbol (Goertzel bins 1,2,4..64), 7 bits/symbol LSB
first after the preamble (0x7F/0x00 x4) and sync 0x2A 0x55.
usage: wavdemod.py file.wav  -> one line per frame found:
  FRAME len=<n> atom=<a> symbol=<s> check=0x<first 4 check bytes LE>"""
import sys, wave, struct, math

def goertzel(x, k):
    c = 2 * math.cos(2 * math.pi * k / 256)
    s1 = s2 = 0.0
    for v in x:
        s1, s2 = v + c * s1 - s2, s1
    return s1 * s1 + s2 * s2 - c * s1 * s2

def powers(x, at):
    seg = x[at:at + 256]
    return [goertzel(seg, 1 << k) for k in range(7)]

def main():
    w = wave.open(sys.argv[1])
    n, ch = w.getnframes(), w.getnchannels()
    raw = w.readframes(n)
    x = list(struct.unpack('<%dh' % (n * ch), raw))[::ch]
    pos, found = 0, 0
    while True:
        t0 = next((i for i in range(pos, len(x)) if abs(x[i]) >= 2000), None)
        if t0 is None or t0 + 256 * 12 > len(x):
            break
        cand = range(max(0, t0 - 8), t0 + 1)
        at = max(cand, key=lambda a: sum(powers(x, a)))
        on = [0.0] * 7
        for i in range(0, 8, 2):
            on = [a + b for a, b in zip(on, powers(x, at + 256 * i))]
        thr = [v / 16 for v in on]
        sym = lambda j: sum(1 << k for k, p in enumerate(powers(x, at + 256 * j)) if p > thr[k])
        if sym(8) != 0x2A or sym(9) != 0x55:
            print("NOSYNC at", at); pos = t0 + 256; continue
        out, acc, nb, j, need = bytearray(), 0, 0, 10, 13
        while len(out) < need and at + 256 * (j + 1) <= len(x):
            acc |= sym(j) << nb; nb += 7; j += 1
            while nb >= 8 and len(out) < need:
                out.append(acc & 0xFF); acc >>= 8; nb -= 8
                if len(out) == 13:
                    need = 21 + struct.unpack_from('<H', out, 3)[0]
        ok = out[:2] == b'ZR' and len(out) == need
        print("FRAME" if ok else "BADFRAME", "len=%d atom=%d symbol=%d check=0x%08X" % (
            len(out), out[2], struct.unpack_from('<Q', out, 5)[0],
            struct.unpack_from('<I', out, len(out) - 8)[0]))
        found += 1
        pos = at + 256 * j
    if not found:
        print("NOFRAME")

main()
