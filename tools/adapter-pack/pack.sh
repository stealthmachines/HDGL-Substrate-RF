#!/bin/sh
# pack.sh: the adapter pack (strands/lend.asm reads it from LBA 524288)
#   KERNEL=kernel.bin MODS=dir BIN=dir [FW=dir] [EXTRA=dir] CMD='...' sh pack.sh out
# KERNEL: vmlinux as a flat binary (objcopy -O binary), linked at 0x11000000.
# MODS: its modules (modules_install). BIN: busybox arkline wpa_supplicant
# wpa_cli, all static. FW: the makers' firmware files.
set -e
here=$(cd "$(dirname "$0")" && pwd)
r=$(mktemp -d)
mkdir -p "$r/bin" "$r/proc" "$r/sys" "$r/dev" "$r/tmp" "$r/etc" "$r/lib" "$r/sbin" "$r/usr/bin" "$r/usr/sbin"
cp "$BIN"/* "$r/bin/"
cp "$here/init" "$here/join.sh" "$here/udhcpc.sh" "$r/"
chmod +x "$r/init" "$r/udhcpc.sh" "$r"/bin/*
cp -r "$MODS/lib/modules" "$r/lib/"
find "$r/lib/modules" -name build -o -name source | xargs -r rm -f
depmod -b "$r" "$(ls "$r/lib/modules")"
[ -n "$FW" ] && cp -r "$FW" "$r/lib/firmware"
[ -n "$EXTRA" ] && cp -r "$EXTRA"/. "$r/"
ln -s busybox "$r/bin/sh"
(cd "$r" && find . | LC_ALL=C sort | cpio -o -H newc -R 0:0 --quiet) > "$1.cpio"
[ -n "$ROOTFS_ONLY" ] || python3 -I - "$KERNEL" "$1.cpio" "$1" "$CMD" <<'P'
import struct, sys
k = open(sys.argv[1], 'rb').read(); f = open(sys.argv[2], 'rb').read()
h = b'RFADAPT1' + struct.pack('<4I', len(k), len(f), 0x11000000, 0x11000000)
h = h.ljust(64, b'\0') + sys.argv[4].encode()
assert len(h) < 512
pad = lambda b: b + b'\0' * (-len(b) % 512)
open(sys.argv[3], 'wb').write(h.ljust(512, b'\0') + pad(k) + pad(f))
print('  adapter pack: kernel %d, files %d bytes' % (len(k), len(f)))
P
rm -rf "$r"
