#!/usr/bin/env python3
# LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
# their original licensing. All other files at time of publication of this
# repo remain property of ZCHG.org persuant but not limited to -
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# This repo does not have the authority to usurp its parent licensing, that
# of
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
"""font_from_iso.py: TempleOS's own text font out of the release ISO, for the
rfOS firmware's display bring-up (no VGA BIOS, so no font in the card).

Reads release/TempleOS-V5.03.ISO.zip, finds Kernel/FontStd.HC.Z in its RedSea,
expands it the way TempleOS does (Kernel/Compress.HC ArcExpandBuf, the same
steps as hz_expand in phyllotaxis/manifold/face_holyc.asm), takes the 256
U64 constants of its font (8x8, one byte per row, bit 0 = leftmost dot) and
writes them as a NASM include: fw_font: 256 x 8 bytes.

usage: font_from_iso.py ISO.zip out.inc
"""
import re
import sys
import zipfile

NONE = 0xFFFF


def iso_find(img, name):
    """the bytes of one file in the TempleOS ISO. Its files live in RedSea
    (TempleOS's own file system, 512-byte blocks) behind the ISO 9660 boot
    header. A RedSea directory entry is 64 bytes: U16 attr, U8 name[38],
    I64 cluster, I64 size, date. The entry is found by its exact name."""
    want = name.encode() + b"\0"
    i = img.find(want)
    while i >= 0:
        e = img[i - 2:i + 62]
        clus = int.from_bytes(e[40:48], "little")
        size = int.from_bytes(e[48:56], "little")
        if 0 < clus * 512 < len(img) and 0 < size < 1 << 24:
            return img[clus * 512:clus * 512 + size]
        i = img.find(want, i + 1)
    sys.exit(f"{name}: not found in the ISO")


def arc_expand(arc):
    """TempleOS ArcExpandBuf, step for step as hz_expand"""
    comp = int.from_bytes(arc[0:8], "little")
    exp = int.from_bytes(arc[8:16], "little")
    ctype = arc[16]
    if ctype == 1:
        return bytes(arc[17:17 + exp])
    bits0 = 7 if ctype == 2 else 8
    st = dict(min=1 << bits0, free=1 << bits0, nbits=bits0 + 1,
              limit=1 << (bits0 + 1), cur=NONE, nxte=NONE, used=True)
    hsh = [NONE] * 4096
    nxt = [NONE] * 4096
    base = [0] * 4096
    ch = [0] * 4096
    src = bytes(arc) + b"\0" * 8

    def get():
        if not st["used"]:
            return
        st["used"] = False
        c = st["free"]
        st["cur"] = st["nxte"]
        if st["nbits"] < 12:
            st["nxte"] = c
            c += 1
            if c == st["limit"]:
                st["nbits"] += 1
                st["limit"] <<= 1
        else:
            while True:
                c += 1
                if c == st["limit"]:
                    c = st["min"]
                if hsh[c] == NONE:
                    break
            st["nxte"] = c
            p = base[c]
            r = hsh[p]
            if r == c:
                hsh[p] = nxt[c]
            else:
                while r != NONE:
                    if nxt[r] == c:
                        nxt[r] = nxt[c]
                        break
                    r = nxt[r]
        st["free"] = c

    pos = [17 * 8]

    def bits():
        b = pos[0]
        v = int.from_bytes(src[b >> 3:(b >> 3) + 4], "little") >> (b & 7)
        v &= (1 << st["nbits"]) - 1
        pos[0] += st["nbits"]
        return v

    out = bytearray()
    get()
    st["used"] = True
    total = comp * 8
    last = bits()
    out.append(last & 0xFF)
    get()
    lch = last
    while len(out) < exp and pos[0] + st["nbits"] <= total:
        b = bits()
        stack = bytearray()
        code = b
        if b == st["cur"]:
            stack.append(lch & 0xFF)
            code = last
        while code >= st["min"] and len(stack) < 4095:
            stack.append(ch[code])
            code = base[code]
        stack.append(code & 0xFF)
        lch = code
        st["used"] = True
        c = st["cur"]
        if c < 4096:
            base[c] = last
            ch[c] = code & 0xFF
            hsh[last], nxt[c] = c, hsh[last]
        get()
        while stack and len(out) < exp:
            out.append(stack.pop())
        last = b
    return bytes(out)


def main():
    zpath, outp = sys.argv[1:3]
    with zipfile.ZipFile(zpath) as z:
        name = [n for n in z.namelist() if n.upper().endswith(".ISO")][0]
        img = z.read(name)
    text = arc_expand(iso_find(img, "FontStd.HC.Z")).decode("latin-1")
    text = re.sub(r"//[^\n]*", "", text)          # its comments show the glyphs, braces too
    m = re.search(r"sys_font_std\s*\[\s*256\s*\]\s*=\s*\{(.*?)\}", text, re.S)
    if not m:
        sys.exit("FontStd.HC: sys_font_std[256] not found")
    vals = [int(v, 16) for v in re.findall(r"0x([0-9A-Fa-f]+)", m.group(1))]
    if len(vals) != 256:
        sys.exit(f"FontStd.HC: {len(vals)} glyphs, not 256")
    with open(outp, "w") as f:
        f.write("; TempleOS's own text font (Kernel/FontStd.HC in the release ISO),\n")
        f.write("; 8x8, one byte per row, bit 0 = leftmost dot. Made by tools/fw/font_from_iso.py.\n")
        f.write("fw_font:\n")
        for v in vals:
            f.write("    db " + ",".join(f"0x{(v >> (8 * r)) & 0xFF:02X}" for r in range(8)) + "\n")
    print(f"  font: {outp} (256 glyphs from FontStd.HC)")


if __name__ == "__main__":
    main()
