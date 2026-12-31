#!/usr/bin/env python3
"""
Build a finite Ember full-image WAV using the repository's tools/speaker/hurry.js
84-tone waterfall protocol.

Input: the exact 40 MiB rfOS disk image (gate9r-z_full.img).
Output: a 48 kHz, mono, signed-16-bit PCM WAV containing every checked 256-byte
half-sector frame exactly once, in Ember's required last-sectors-first order.

No third-party packages are required. NumPy is used when installed for faster
synthesis; the standard-library fallback is correct but slower.

This creates the FULL IMAGE transfer for an Ember that is already booted and
listening. It does not create the earlier browser/bootstrap Audio QR sequence.
"""
from __future__ import annotations
import argparse, hashlib, json, math, struct, sys, wave
from pathlib import Path

RATE = 48000
SECTOR = 512
MAX_SECTORS = 81920
SAMPLES = 256
CP = 64
SYMBOL_SAMPLES = SAMPLES + CP
BINS = 84
FIRST_BIN = 4
BYTES_PER_SYMBOL = 12
AMP = 700.0 / 32768.0
MASK64 = (1 << 64) - 1
P61 = (1 << 61) - 1
HAM = (0, 7, 0x19, 0x1E, 0x2A, 0x2D, 0x33, 0x34,
       0x4B, 0x4C, 0x52, 0x55, 0x61, 0x66, 0x78, 0x7F)
TURN = (32, 96, 224, 160)

def le(n: int, size: int) -> bytes:
    return (int(n) & ((1 << (8*size)) - 1)).to_bytes(size, "little", signed=False)

def phimix(key: bytes, data: bytes, out_len: int) -> bytes:
    # Direct port of tools/speaker/hurry.js / zh_phimix.
    a, b, c = 1, 0, 3
    def step():
        nonlocal a, b
        a, b = (a + b) & MASK64, a
    def air():
        nonlocal c
        c = (c * c + P61 - 2) % P61
    def absorb(d: bytes):
        nonlocal a, b, c
        for off in range(0, len(d), 4):
            w = 1
            for j, v in enumerate(d[off:off+4]):
                w += v << (8*j)
            a = (a + w) & MASK64
            step()
            c = ((a & P61) + (b & P61) + c) % P61
            air()
            step()
    absorb(le(len(key), 8))
    absorb(key)
    absorb(data)
    absorb(le(len(data), 8))
    out = bytearray()
    while len(out) < out_len:
        step()
        c = ((a & P61) + c) % P61
        air()
        out.extend(le(c, 7))
    return bytes(out[:out_len])

LINK_KEY = phimix(
    phimix(le(0x3053, 16), b"zchg-rf-link", 32),
    b"hdgl-atom-select v1\x01", 32
)

def make_core(image: bytes) -> bytes:
    # Exact sector-run representation used by tools/speaker/core.py.
    image = image[:MAX_SECTORS * SECTOR]
    sectors = len(image) // SECTOR
    out = bytearray()
    i = 0
    while i < sectors:
        occupied = i < 64 or any(image[i*SECTOR:(i+1)*SECTOR])
        if not occupied:
            i += 1
            continue
        start = i
        i += 1
        while i < sectors:
            used = i < 64 or any(image[i*SECTOR:(i+1)*SECTOR])
            if not used:
                break
            i += 1
        out += le(start, 4) + le(i-start, 4)
        out += image[start*SECTOR:i*SECTOR]
    return bytes(out)

def split_pieces(core: bytes):
    pieces = []
    pos = 0
    while pos < len(core):
        if pos + 8 > len(core):
            raise ValueError("truncated core run header")
        first, count = struct.unpack_from("<II", core, pos)
        pos += 8
        size = count * SECTOR
        if pos + size > len(core):
            raise ValueError("truncated core run body")
        run = core[pos:pos+size]
        pos += size
        for off in range(0, size, 256):
            pieces.append((first*2 + off//256, run[off:off+256]))
    pieces.sort(key=lambda item: (-(item[0] >> 1), item[0]))
    return pieces

def packet(index: int, total: int, where: int, payload: bytes) -> bytes:
    if len(payload) != 256:
        raise ValueError("each Ember piece must be exactly 256 bytes")
    body = (bytes((0x5A, 0x52, 0)) + le(264, 2) + le(index, 8) +
            le(total, 4) + le(where, 4) + payload)
    return body + phimix(LINK_KEY, body, 8)

def synth_frame(data: bytes, np=None) -> bytes:
    """Return one exact Hurry.js frame as little-endian signed-16 PCM."""
    nsym = (len(data) + 11)//12 + 2
    if np is not None:
        cos = np.cos(np.arange(256, dtype=np.float64) * (math.pi/128.0))
        run = np.zeros(84, dtype=np.uint16)
        out = np.zeros(nsym * 320, dtype=np.float64)
        for s in range(nsym):
            if s > 1:
                two = np.zeros(84, dtype=np.uint8)
                for w in range(24):
                    idx = (s-2)*12 + (w >> 1)
                    byte = data[idx] if idx < len(data) else 0
                    nib = (byte >> (4*(w & 1))) & 15
                    h = HAM[nib]
                    for bit in range(7):
                        if (h >> bit) & 1:
                            q = bit*24 + w
                            two[q >> 1] |= 1 << (q & 1)
                run = (run + np.take(np.array(TURN, dtype=np.uint16), two)) & 255
            k = np.frombuffer(phimix(LINK_KEY, b"WF"+le(s,4), 84), dtype=np.uint8)
            phase = (np.arange(84, dtype=np.int64)[:,None] * np.arange(256, dtype=np.int64)[None,:]
                     + run.astype(np.int64)[:,None] + k.astype(np.int64)[:,None]) & 255
            vals = cos[phase].sum(axis=0) * AMP
            base = s*320
            out[base+64:base+320] = vals
            out[base:base+64] = vals[192:256]
        pcm = np.clip(np.rint(out*32768.0), -32767, 32767).astype("<i2")
        return pcm.tobytes()

    # Standard-library fallback. It follows the same 256-point cosine table
    # and phase accumulation as the browser sender.
    cos = [math.cos(i*math.pi/128.0) for i in range(256)]
    run = [0]*84
    pcm = bytearray()
    for s in range(nsym):
        if s > 1:
            two = [0]*84
            for w in range(24):
                idx = (s-2)*12 + (w >> 1)
                byte = data[idx] if idx < len(data) else 0
                h = HAM[(byte >> (4*(w & 1))) & 15]
                for bit in range(7):
                    if (h >> bit) & 1:
                        q = bit*24 + w
                        two[q >> 1] |= 1 << (q & 1)
            run = [(run[b] + TURN[two[b]]) & 255 for b in range(84)]
        k = phimix(LINK_KEY, b"WF"+le(s,4), 84)
        vals = []
        for i in range(256):
            v = sum(cos[((b+4)*i + run[b] + k[b]) & 255] for b in range(84))*AMP
            vals.append(max(-32767, min(32767, round(v*32768))))
        pcm.extend(struct.pack("<64h", *vals[192:]))
        pcm.extend(struct.pack("<256h", *vals))
    return bytes(pcm)

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("image", help="gate9r-z_full.img")
    ap.add_argument("-o", "--output", default="ember_full_transfer.wav")
    ap.add_argument("--report", default=None, help="JSON report path (default: WAV name + .json)")
    args = ap.parse_args()
    image_path = Path(args.image)
    raw = image_path.read_bytes()
    if len(raw) < 64*SECTOR:
        ap.error("image is too small to be an Ember target")
    if len(raw) > MAX_SECTORS*SECTOR:
        print(f"NOTE: image is {len(raw)} bytes; truncating to Ember's {MAX_SECTORS*SECTOR}-byte limit")
    target = raw[:MAX_SECTORS*SECTOR]
    target = target[:len(target)//SECTOR*SECTOR]
    if len(target) < 64*SECTOR:
        ap.error("image must contain at least the first 64 sectors")
    core = make_core(target)
    pieces = split_pieces(core)
    if not pieces:
        ap.error("no sectors selected for transfer")
    # Verify the sector-run map and packet framing before writing any audio.
    rebuilt = bytearray(len(target))
    for where, payload in pieces:
        start = where*256
        if start+256 > len(rebuilt):
            raise ValueError(f"piece destination outside image: half-sector {where}")
        rebuilt[start:start+256] = payload
    if bytes(rebuilt) != target:
        raise RuntimeError("pre-audio round-trip failed: reconstructed image differs")
    total = len(pieces)
    print(f"Image: {len(target):,} bytes; SHA-256 {hashlib.sha256(target).hexdigest()}")
    print(f"Core: {len(core):,} bytes; checked 256-byte pieces: {total:,}")
    print("Synthesizing exact 84-tone / 48 kHz waterfall frames…")
    try:
        import numpy as np
    except ImportError:
        np = None
        print("NumPy not found; using slower standard-library synthesis.")
    out_path = Path(args.output)
    report_path = Path(args.report) if args.report else Path(str(out_path)+".json")
    wav_hash = hashlib.sha256()
    frames_written = 0
    with wave.open(str(out_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(RATE)
        for index, (where, payload) in enumerate(pieces):
            body = packet(index, total, where, payload)
            if len(body) != 285:
                raise RuntimeError("unexpected Ember packet length")
            # Recompute the keyed check independently before modulation.
            if body[-8:] != phimix(LINK_KEY, body[:-8], 8):
                raise RuntimeError(f"packet check failed at index {index}")
            pcm = synth_frame(body, np)
            wf.writeframesraw(pcm)
            wav_hash.update(pcm)
            frames_written += 1
            if index == 0 or (index+1) % 250 == 0 or index+1 == total:
                print(f"\rFrames: {index+1:,}/{total:,}", end="", flush=True)
    print()
    duration = frames_written * 26 * 320 / RATE
    report = {
        "format": "RIFF/WAVE PCM, mono, 16-bit, 48000 Hz",
        "protocol": "HDGL rfOS waterfall; 84 bins; 320 samples/symbol; 12 bytes/symbol; Hamming(7,4)",
        "image_bytes": len(target),
        "image_sha256": hashlib.sha256(target).hexdigest(),
        "core_bytes": len(core),
        "piece_count": total,
        "packet_bytes": 285,
        "frame_symbols": 26,
        "audio_seconds": duration,
        "audio_sha256_pcm_data": wav_hash.hexdigest(),
        "checks": {
            "core_sector_map_reconstructed_byte_exact": True,
            "every_packet_keyed_check_recomputed": True,
            "all_payloads_exactly_256_bytes": True,
            "physical_Ember_boot_test": False
        },
        "scope": "Full-image transfer for an already booted Ember receiver; not the initial browser/bootstrap Audio QR."
    }
    report_path.write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8")
    print(f"WAV: {out_path} ({out_path.stat().st_size:,} bytes)")
    print(f"Report: {report_path}")
    print(f"Duration: {duration/60:.2f} minutes")
    print("BYTE-LEVEL PRE-ENCODING CHECKS: PASS")
    print("Physical receiver/boot verification: NOT performed")

if __name__ == "__main__":
    main()
