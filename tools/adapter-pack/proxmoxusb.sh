#!/bin/bash
# proxmoxusb.sh: the larger strip-mine, done the way alpinelite.sh does the
# light one, from the Proxmox Backup Server ISO: only the drivers of the kinds
# listed, the modules they lean on, and (for the wifi pack) the firmware those
# drivers name. Nothing else of Proxmox: no programs, no other drivers.
#   sh proxmoxusb.sh proxmox-backup-server_X.iso BIN OUT
# BIN: busybox arkline wpa_supplicant wpa_cli, all static (as pack.sh).
# Makes two things in OUT:
#   wifi.pack                the `wifi` face: that ISO's own kernel, unchanged
#                            (a driver file loads only into the kernel it was
#                            built for), USB host controllers, every USB
#                            wireless and wired network adapter's driver, the
#                            radio stack, the ciphers WPA2 needs, e1000/e1000e
#                            (to test in QEMU), and the USB adapters' firmware
#   proxmox-drivers.tar.xz   for rfOS to borrow, as alpine-drivers.tar.xz: the
#                            kinds the light Alpine had not: wireless (every
#                            family), TV tuners, sound cards, the motherboard
#                            speaker. Drivers only, no firmware
set -e
iso=$(readlink -f "$1"); bin=$(readlink -f "$2"); out=$(readlink -f "$3")
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
w=$(mktemp -d); cd "$w"
kd=$(7z l -slt "$iso" | sed -n 's|^Path = \(proxmox/packages/proxmox-kernel-[0-9].*-pve-signed_.*\.deb\)$|\1|p' | head -1)
fd=$(7z l -slt "$iso" | sed -n 's|^Path = \(proxmox/packages/pve-firmware_.*\.deb\)$|\1|p' | head -1)
7z x -y "$iso" "$kd" "$fd" >/dev/null
mkdir k f
(cd k && ar x "$w/$kd" && tar -xf data.tar.* && rm -f data.tar.* control.tar.* debian-binary)
(cd f && ar x "$w/$fd" && tar -xf data.tar.* && rm -f data.tar.* control.tar.* debian-binary)
K=$(ls k/lib/modules | head -1); M=$w/k/lib/modules/$K
# the kernel: the compressed one's payload (zstd, its size in the last four
# bytes), unpacked, made flat from its first byte
python3 -I - k/boot/vmlinuz-$K vmlinux.zst <<'P'
import struct, sys
d = open(sys.argv[1], 'rb').read()
s = (d[0x1f1] + 1) * 512; po, pl = struct.unpack_from('<II', d, 0x248)
open(sys.argv[2], 'wb').write(d[s + po:s + po + pl - 4])
P
zstd -q -d --long=31 vmlinux.zst -o vmlinux
objcopy -O binary vmlinux kernel.bin
lo=$(readelf -lW vmlinux | awk '$1 == "LOAD" { print $4; exit }')
en=$(readelf -hW vmlinux | awk '/Entry point/ { print $4 }')
ENTRY=$(printf '0x%x' $(( 0x11000000 + en - lo )))
# what a list of drivers leans on: modules.dep, followed to the end
lean() {
    awk -F: 'NR == FNR { w[$1] = 1; next } { dep[$1] = $2 } END {
        n = 0; for (m in w) st[++n] = m
        while (n) { m = st[n--]; if (m in got) continue; got[m] = 1
            k = split(dep[m], d, " "); for (i = 1; i <= k; i++) st[++n] = d[i] }
        for (m in got) print m }' "$1" $M/modules.dep | sort
}
# 1. the wifi pack
(cd $M && { for f in $(find kernel/drivers/net/wireless kernel/drivers/net/usb -name '*.ko*'); do
        modinfo -F alias "$f" | grep -q '^usb:' && echo "$f"; done
    find kernel/drivers/usb/host kernel/net/wireless kernel/net/mac80211 \
         kernel/crypto/ccm.ko* kernel/crypto/cmac.ko* kernel/crypto/gcm.ko* \
         kernel/drivers/net/ethernet/intel/e1000 kernel/drivers/net/ethernet/intel/e1000e \
         -name '*.ko*' 2>/dev/null; } | sort -u) > want
lean want > all
echo "  wifi pack: $(wc -l < want) drivers listed, $(wc -l < all) with what they lean on ($K)"
mkdir -p mods/lib/modules/$K
while read m; do mkdir -p mods/lib/modules/$K/$(dirname $m); cp $M/$m mods/lib/modules/$K/$m; done < all
cp $M/modules.builtin $M/modules.builtin.modinfo $M/modules.order mods/lib/modules/$K/
mkdir -p FW/0c03                         # maker 0C03: every USB adapter
while read m; do modinfo -F firmware $M/$m; done < all | sort -u | while read -r x; do
    for g in f/lib/firmware/$x f/lib/firmware/$x.zst f/lib/firmware/$x.xz; do
        [ -f "$g" ] || continue          # (a name may be a pattern: each file)
        r=${g#f/lib/firmware/}
        mkdir -p "FW/0c03/$(dirname "$r")"; cp "$g" "FW/0c03/$r"
    done
done
for l in f/lib/firmware/LICENCE.* f/lib/firmware/LICENSE.* f/lib/firmware/WHENCE; do
    [ -e "$l" ] && cp "$l" FW/0c03/
done
echo "  wifi pack: firmware $(find FW/0c03 -type f | wc -l) files, $(du -sh FW/0c03 | cut -f1)"
CMD='console=ttyS0 pci=conf1,nomsi nolapic noapic noirqdebug nohpet acpi=off nosmp nokaslr mitigations=off panic=0 quiet'
KERNEL=$w/kernel.bin MODS=$w/mods BIN=$bin FW=$w/FW CMD="$CMD" ENTRY=$ENTRY sh "$here/pack.sh" "$out/wifi.pack"
# 2. the kinds the light Alpine set aside
(cd $M && find kernel/drivers/net/wireless kernel/drivers/media/tuners kernel/drivers/media/dvb-core \
     kernel/drivers/media/dvb-frontends kernel/drivers/media/usb kernel/drivers/media/pci \
     kernel/sound/core kernel/sound/pci kernel/sound/usb kernel/sound/hda kernel/sound/drivers/pcsp \
     kernel/drivers/input/misc/pcspkr.ko* -name '*.ko*' 2>/dev/null | sort) > want2
lean want2 > all2
echo "  drivers to borrow: $(wc -l < want2) listed, $(wc -l < all2) with what they lean on"
(cd $M && tar -cJf "$out/proxmox-drivers.tar.xz" --owner=0 --group=0 --sort=name -T "$w/all2")
cd / && rm -rf "$w"
ls -la "$out"
