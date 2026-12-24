#!/bin/sh
# pack.sh: the adapter pack (strands/lend.asm reads it from LBA 524288)
#   KERNEL=kernel.bin MODS=dir BIN=dir [FW=dir] [EXTRA=dir] CMD='...' sh pack.sh out
# KERNEL: vmlinux as a flat binary (objcopy -O binary), linked at 0x11000000.
# MODS: its modules (modules_install). BIN: busybox arkline wpa_supplicant
# wpa_cli, all static. FW: one directory per PCI vendor (168c, 8086, ...), each
# with that maker's firmware as it lies under /lib/firmware.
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
(cd "$r" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet) > "$1.cpio"
for v in ${FW:+"$FW"/*}; do
    m=$(mktemp -d); mkdir -p "$m/lib/firmware"; cp -r "$v"/. "$m/lib/firmware/"
    (cd "$m" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet) > "$1.v${v##*/}"
    rm -rf "$m"
done
[ -n "$ROOTFS_ONLY" ] || python3 -I - "$KERNEL" "$1.cpio" "$1" "$CMD" <<'P'
import glob, struct, sys
k = open(sys.argv[1], 'rb').read(); f = open(sys.argv[2], 'rb').read()
pad = lambda b: b + b'\0' * (-len(b) % 512)
h = b'RFADAPT1' + struct.pack('<4I', len(k), len(f), 0x11000000, 0x11000000)
h = h.ljust(64, b'\0') + sys.argv[4].encode()
assert len(h) < 384
h = h.ljust(384, b'\0')
body = pad(k) + pad(f)
print('  adapter pack: kernel %d, files %d bytes' % (len(k), len(f)))
for v in sorted(glob.glob(sys.argv[3] + '.v*')):
    d = open(v, 'rb').read(); n = int(v.rsplit('.v', 1)[1], 16)
    h += struct.pack('<3I', n, 1 + len(body) // 512, len(d))
    body += pad(d)
    print('    maker %04x: firmware %d bytes' % (n, len(d)))
assert len(h) <= 384 + 120
open(sys.argv[3], 'wb').write(h.ljust(512, b'\0') + body)
P
rm -rf "$r" "$1".v*
