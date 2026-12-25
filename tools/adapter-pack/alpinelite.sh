#!/bin/bash
# alpinelite.sh: the Alpine strip-mine, light: from the virt ISO, only the
# drivers of the kinds Josef listed (network, keyboard, mouse, touchpad, USB,
# sound, SCSI, serial) and the modules they lean on. Nothing else: no kernel,
# no programs, no firmware.
#   sh alpinelite.sh alpine-virt-X-x86_64.iso out/alpine-drivers.tar.xz
# Virt carries no wireless, motherboard speaker or TV tuner drivers.
set -e
iso=$(readlink -f "$1"); out=$(readlink -f "$2")
w=$(mktemp -d); cd "$w"
7z x -y "$iso" boot/modloop-virt >/dev/null
unsquashfs -q -d ml boot/modloop-virt >/dev/null
K=$(ls ml/modules | grep -v firmware | head -1); cd ml/modules/$K
find kernel/drivers/net/ethernet kernel/drivers/net/phy kernel/drivers/net/mdio kernel/drivers/net/mii.ko \
     kernel/drivers/hid kernel/drivers/input kernel/drivers/usb kernel/sound \
     kernel/drivers/scsi kernel/drivers/message kernel/drivers/ata kernel/drivers/tty/serial \
     -name "*.ko*" 2>/dev/null | sort > "$w/want"
awk -F: 'NR == FNR { w[$1] = 1; next } { dep[$1] = $2 } END {
    n = 0; for (m in w) st[++n] = m
    while (n) { m = st[n--]; if (m in got) continue; got[m] = 1
        k = split(dep[m], d, " "); for (i = 1; i <= k; i++) st[++n] = d[i] }
    for (m in got) print m }' "$w/want" modules.dep | sort > "$w/all"
echo "  drivers: $(wc -l < "$w/want") listed, $(wc -l < "$w/all") with what they lean on ($K)"
tar -cJf "$out" --owner=0 --group=0 --sort=name -T "$w/all"
cd / && rm -rf "$w"
ls -la "$out"
