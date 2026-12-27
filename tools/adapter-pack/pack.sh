#!/bin/sh
# pack.sh: the adapter pack (strands/lend.asm reads it from LBA 524288)
#   KERNEL=kernel.bin MODS=dir BIN=dir [FW=dir] [EXTRA=dir] CMD='...' sh pack.sh out
# KERNEL: vmlinux as a flat binary (objcopy -O binary), put at 0x11000000.
# ENTRY: where it starts (default 0x11000000; a newer kernel's startup_64
# sits in .init.text, further in).
# MODS: its modules (modules_install). BIN: busybox arkline wpa_supplicant
# wpa_cli, all static. FW: one directory per PCI vendor (168c, 8086, ...), each
# with that maker's firmware as it lies under /lib/firmware.
# The guide (docs/WIRELESS.md) and a table of the adapters these drivers know
# go in too: `wifi help` and `wifi hw` read them with no network.
set -e
rm -f "$1".v*
here=$(cd "$(dirname "$0")" && pwd)
r=$(mktemp -d)
mkdir -p "$r/bin" "$r/proc" "$r/sys" "$r/dev" "$r/tmp" "$r/etc" "$r/lib" "$r/sbin" "$r/usr/bin" "$r/usr/sbin"
cp "$BIN"/* "$r/bin/"
cp "$here/init" "$here/join.sh" "$here/udhcpc.sh" "$r/"
chmod +x "$r/init" "$r/udhcpc.sh" "$r"/bin/*
cp -r "$MODS/lib/modules" "$r/lib/"
find "$r/lib/modules" -name build -o -name source | xargs -r rm -f
depmod -b "$r" "$(ls "$r/lib/modules")"
[ -n "$EXTRA" ] && cp -r "$EXTRA"/. "$r/"
ln -s busybox "$r/bin/sh"
cat "$r"/lib/modules/*/modules.alias > "$1.alias"
(cd "$r" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet) > "$1.cpio"
for v in ${FW:+"$FW"/*}; do
    m=$(mktemp -d); mkdir -p "$m/lib/firmware"; cp -r "$v"/. "$m/lib/firmware/"
    (cd "$m" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet) > "$1.v${v##*/}"
    rm -rf "$m"
done
[ -n "$ROOTFS_ONLY" ] || python3 -I - "$KERNEL" "$1.cpio" "$1" "$CMD" "$here/../../docs/WIRELESS.md" "${ENTRY:-0x11000000}" <<'P'
import glob, re, struct, sys
k = open(sys.argv[1], 'rb').read(); f = open(sys.argv[2], 'rb').read()
pad = lambda b: b + b'\0' * (-len(b) % 512)
h = b'RFADAPT1' + struct.pack('<4I', len(k), len(f), 0x11000000, int(sys.argv[6], 16))
H = h
h = b''
body = pad(k) + pad(f)
print('  adapter pack: kernel %d, files %d bytes' % (len(k), len(f)))
for v in sorted(glob.glob(sys.argv[3] + '.v*')):
    d = open(v, 'rb').read(); n = int(v.rsplit('.v', 1)[1], 16)
    h += struct.pack('<3I', n, 1 + len(body) // 512, len(d))
    body += pad(d)
    print('    maker %04x: firmware %d bytes' % (n, len(d)))
assert len(h) <= 120
g = open(sys.argv[5], 'rb').read().replace(b'\r', b'')
assert g.isascii() and max(len(l) for l in g.split(b'\n') if b'://' not in l) < 80, 'the guide: plain ASCII, lines under 80'
rows = {}
for l in open(sys.argv[3] + '.alias'):
    m = re.match(r'alias pci:v0000(\w{4})d(?:0000(\w{4})|\*)sv\S+ (\S+)$', l)
    if m: rows.setdefault((int(m[1], 16), int(m[2] or 'FFFF', 16)), m[3].encode())
t = b''
rows = sorted(rows.items())
for i in range(0, len(rows), 21):
    t += b''.join(struct.pack('<2H20s', v, d, n[:19]) for (v, d), n in rows[i:i + 21]).ljust(512, b'\0')
at = 1 + len(body) // 512
H += struct.pack('<4I', at, len(g), at + len(pad(g)) // 512, len(rows))
body += pad(g) + t
c = sys.argv[4].encode()
assert len(c) < 320
print('    guide %d bytes, %d adapters known by PCI ID' % (len(g), len(rows)))
open(sys.argv[3], 'wb').write((H.ljust(64, b'\0') + c.ljust(320, b'\0') + h).ljust(512, b'\0') + body)
P
rm -rf "$r" "$1".v* "$1.alias"
