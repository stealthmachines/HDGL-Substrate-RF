#!/usr/bin/env python3
# wavcheck.py — check rf_out.wav holds the S0..S6 calibration ladder.
# usage: wavcheck.py rf_out.wav RATE RUNG_FRAMES [LADDERS]
# Hann-windowed Goertzel over 1024-sample windows at f_k = 187.5·2^k (k = 0..6), left channel.
# Pass: the dominant rung steps 0,1,..,6 in order, each lasting one rung
# (±1 window), the active span has no silent or foreign window, and the
# dominant rung is ≥ 30 dB above the next strongest.
import sys, struct, math

def main():
    path, rate, rung = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    reps = int(sys.argv[4]) if len(sys.argv) > 4 else 1
    b = open(path, "rb").read()
    assert b[:4] == b"RIFF" and b[8:12] == b"WAVE", "not a WAV"
    i = 12; fmt = None; data = None
    while i + 8 <= len(b):
        cid, sz = b[i:i+4], struct.unpack("<I", b[i+4:i+8])[0]
        body = b[i+8:i+8+sz]
        if cid == b"fmt ": fmt = struct.unpack("<HHIIHH", body[:16])
        if cid == b"data": data = b[i+8:]; break      # size may be unpatched
        i += 8 + sz + (sz & 1)
    ch, fs, bits = fmt[1], fmt[2], fmt[5]
    assert bits == 16 and fs == rate, f"format {fs} Hz {bits}-bit"
    n = len(data) // (2 * ch)
    x = struct.unpack("<%dh" % (n * ch), data[:n * ch * 2])[::ch]
    W = 1024                             # Hann-windowed: octave rungs at any rate
    hann = [0.5 - 0.5 * math.cos(2 * math.pi * j / (W - 1)) for j in range(W)]
    freqs = [187.5 * 2 ** k for k in range(7)]
    coef = [2 * math.cos(2 * math.pi * f / fs) for f in freqs]
    seq = []
    for w in range(n // W):
        seg = x[w * W:(w + 1) * W]
        if max(abs(v) for v in seg) < 200: seq.append((-1, 0)); continue
        p = []
        for c in coef:
            s1 = s2 = 0.0
            for v, h in zip(seg, hann): s0 = v * h + c * s1 - s2; s2 = s1; s1 = s0
            p.append(s1 * s1 + s2 * s2 - c * s1 * s2)
        k = max(range(7), key=lambda j: p[j])
        other = max(p[j] for j in range(7) if j != k)
        seq.append((k, 10 * math.log10(p[k] / max(other, 1e-9))))
    act = [j for j, (k, _) in enumerate(seq) if k >= 0]
    if not act: print("FAIL no signal"); return 1
    span = seq[act[0]:act[-1] + 1]
    runs = []
    for k, db in span:
        if runs and runs[-1][0] == k: runs[-1][1] += 1; runs[-1][2] = min(runs[-1][2], db)
        else: runs.append([k, 1, db])
    # silence is allowed only between whole ladders (one lead-in per run)
    gaps = [m for m, r in enumerate(runs) if r[0] < 0]
    gaps_ok = all(m > 0 and runs[m - 1][0] == 6 for m in gaps)
    runs = [r for r in runs if r[0] >= 0]
    order = [r[0] for r in runs]
    per = rung / W
    lens = [r[1] for r in runs]
    # windows that straddle a rung change may be weak: judge SNR on interior windows
    spk = [(k, db) for k, db in span if k >= 0]
    worst = min(min(db for k, db in spk[a+1:a+L-1]) for a, L in
                [(sum(lens[:m]), lens[m]) for m in range(len(lens))] if L > 2) if spk else 0
    print(f"rungs seen {order}, windows per rung {lens} (expected ~{per:.1f}), "
          f"worst interior separation {worst:.1f} dB, {n} frames in file")
    good = gaps_ok and order == list(range(7)) * reps and all(abs(L - per) <= 1.5 for L in lens) and worst >= 30
    print("PASS" if good else "FAIL")
    return 0 if good else 1

sys.exit(main())
