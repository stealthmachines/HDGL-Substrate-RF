"""core.py: the least of rfOS's image that is rfOS, as runs of sectors:
[first sector (4 bytes), sectors (4), their bytes]..., for hurry.js. Everything
left out is empty; the ember clears it."""
def core(path):
    d = open(path, 'rb').read(81920 * 512)
    full = [i < 64 or any(d[i * 512:i * 512 + 512]) for i in range(len(d) // 512)]
    out, i = b'', 0
    while i < len(full):
        if not full[i]: i += 1; continue
        j = i
        while j < len(full) and full[j]: j += 1
        out += i.to_bytes(4, 'little') + (j - i).to_bytes(4, 'little') + d[i * 512:j * 512]
        i = j
    return out
