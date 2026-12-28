# sfold.py: the host twin of the hatch's STAGE_FOLD (0x0B) fold: four 64-bit lanes,
# lane[k % 4] = (lane ^ qword_k) * 0x9E3779B97F4A7C15 (mod 2^64), from zero
import struct
PHI64 = 0x9E3779B97F4A7C15
def fold(data: bytes) -> bytes:
    data = data[:len(data) & ~7]
    L = [0, 0, 0, 0]
    for k, (q,) in enumerate(struct.iter_unpack("<Q", data)):
        L[k & 3] = ((L[k & 3] ^ q) * PHI64) & 0xFFFFFFFFFFFFFFFF
    return struct.pack("<4Q", *L)
