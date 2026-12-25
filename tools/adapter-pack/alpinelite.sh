#!/bin/bash
# alpinelite.sh: the light Alpine pack (`wifi wired lite` in rfOS reads it as
# the rider "alpinelite"; drop-iso puts alpinelite.pack on the stick).
#   sh alpinelite.sh alpine-virt-X-x86_64.iso wifi.pack out/alpinelite.pack
# Alpine virt's own kernel, whole, as a flat binary (rfOS starts it at its
# 64-bit entry; x86-64 Linux moves itself to where it was put), and of Alpine's
# drivers only the kinds Josef listed: network (wired), keyboard, mouse,
# touchpad (psmouse's protocols), USB, sound, SCSI, serial, with every module
# they need. Virt carries no wireless, motherboard speaker or TV tuner
# drivers; a bigger Alpine later. The face's own programs (busybox, arkline,
# wpa_*) and its command line come from the wifi pack given.
set -e
iso=$(readlink -f "$1"); old=$(readlink -f "$2"); out=$(readlink -f "$3")
here=$(cd "$(dirname "$0")" && pwd)
w=$(mktemp -d); cd "$w"
7z x -y "$iso" boot/modloop-virt boot/vmlinuz-virt >/dev/null
unsquashfs -q -d ml boot/modloop-virt >/dev/null
K=$(ls ml/modules | grep -v firmware | head -1); M=$w/ml/modules/$K
python3 - boot/vmlinuz-virt vmlinux <<'P'
import struct, sys, zlib
d = open(sys.argv[1], 'rb').read()
s = (d[0x1f1] + 1) * 512; po, pl = struct.unpack_from('<II', d, 0x248)
open(sys.argv[2], 'wb').write(zlib.decompressobj(31).decompress(d[s + po:s + po + pl]))
P
objcopy -O binary vmlinux kernel.bin
mkdir -p mods/lib/modules/$K bin
(cd $M && find kernel/drivers/net/ethernet kernel/drivers/net/phy kernel/drivers/net/mdio kernel/drivers/net/mii.ko \
     kernel/drivers/hid kernel/drivers/input kernel/drivers/usb kernel/sound \
     kernel/drivers/scsi kernel/drivers/message kernel/drivers/ata kernel/drivers/tty/serial \
     -name "*.ko*" 2>/dev/null | sort) > want
(cd $M && python3 - "$w/want" <<'P'
import sys
dep = {}
for l in open('modules.dep'):
    a, b = l.split(':', 1); dep[a] = b.split()
w = [l.strip() for l in open(sys.argv[1]) if l.strip()]
s = set(); st = list(w)
while st:
    m = st.pop()
    if m in s: continue
    s.add(m); st += dep.get(m, [])
open(sys.argv[1], 'w').write('\n'.join(sorted(s)) + '\n')
print('  drivers: %d listed, %d with what they need' % (len(w), len(s)))
P
)
while read f; do mkdir -p mods/lib/modules/$K/$(dirname $f); cp $M/$f mods/lib/modules/$K/$f; done < want
cp $M/modules.builtin $M/modules.builtin.modinfo $M/modules.order mods/lib/modules/$K/
python3 - "$old" root.cpio <<'P'
import struct, sys
d = open(sys.argv[1], 'rb').read(); kl, fl = struct.unpack_from('<2I', d, 8)
o = 512 + (kl + 511) // 512 * 512
open(sys.argv[2], 'wb').write(d[o:o + fl])
P
mkdir old && (cd old && cpio -id --quiet < ../root.cpio 'bin/*')
cp old/bin/busybox old/bin/arkline old/bin/wpa_supplicant old/bin/wpa_cli bin/
CMD=$(python3 -c "import sys; print(open(sys.argv[1],'rb').read()[64:384].split(b'\0')[0].decode())" "$old")
KERNEL=$w/kernel.bin MODS=$w/mods BIN=$w/bin CMD="$CMD" sh "$here/pack.sh" "$out"
cd / && rm -rf "$w"
