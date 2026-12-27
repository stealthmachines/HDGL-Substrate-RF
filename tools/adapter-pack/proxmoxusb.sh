#!/bin/bash
# proxmoxusb.sh: the larger strip-mine, done the way alpinelite.sh does the
# light one, from the Proxmox Backup Server ISO: only the drivers of the kinds
# listed, the modules they lean on, and (for the wifi pack) the firmware those
# drivers name. Nothing else of Proxmox: no programs, no other drivers.
#   sh proxmoxusb.sh proxmox-backup-server_X.iso BIN OUT
# BIN: busybox arkline wpa_supplicant wpa_cli, all static (as pack.sh).
# Makes three things in OUT:
#   wifi.pack                the `wifi` face, its core: what gets out from
#                            nearly any machine. That ISO's own kernel,
#                            unchanged (a driver file loads only into the
#                            kernel it was built for); the onboard wired
#                            cards most boards carry; USB Ethernet and phone
#                            tethering; the USB host controllers; the radio
#                            stack and the ciphers WPA2 needs; the USB wifi
#                            families most dongles are; their firmware
#   wifi-aux.tar.xz          the rest of every USB wireless and wired adapter
#                            driver and their firmware, for later (lib/...)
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
# 1. the wifi pack: the core, by name (Josef, 27 Dec 2026: what is most
# likely to get out everywhere in the core, the rest an auxiliary download)
CORE='e1000 e1000e igb igc r8169 tg3 alx atl1c
    r8152 ax88179_178a asix cdc_ether cdc_ncm cdc_mbim rndis_host ipheth qmi_wwan
    xhci-pci xhci-hcd ehci-pci ehci-hcd ohci-pci ohci-hcd uhci-hcd
    cfg80211 mac80211 ccm cmac gcm
    rtw88_8822bu rtw88_8821cu rtw88_8822cu rtw88_8723du rtw88_8812au rtw88_8821au
    rtl8xxxu mt7601u mt76x0u mt76x2u mt7921u ath9k_htc rt2800usb carl9170'
for n in $CORE; do echo "$n"; done | awk 'NR == FNR { w[$1] = 1; next }
    { split($1, p, ":"); b = p[1]; sub(/.*\//, "", b); sub(/\.ko.*/, "", b)
      if (b in w) print p[1] }' - $M/modules.dep | sort -u > want
lean want > all
echo "  wifi pack (core): $(wc -l < want) drivers listed, $(wc -l < all) with what they lean on ($K)"
# the rest, for later: every other USB adapter driver, and what it leans on
(cd $M && { for f in $(find kernel/drivers/net/wireless kernel/drivers/net/usb -name '*.ko*'); do
        modinfo -F alias "$f" | grep -qE '^(usb|pci):' && echo "$f"; done; } | sort -u) > wantx
lean wantx | comm -23 - all > aux
mkdir -p mods/lib/modules/$K
while read m; do mkdir -p mods/lib/modules/$K/$(dirname $m); cp $M/$m mods/lib/modules/$K/$m; done < all
cp $M/modules.builtin $M/modules.builtin.modinfo $M/modules.order mods/lib/modules/$K/
# firmware: a USB adapter's under maker 0C03; an onboard card's under its
# PCI vendor (the face is handed the one for the card it is lent)
# Of the files a driver names, only the newest of each kind: a driver asks
# for its newest first (iwlwifi-cc-a0-77 before -72 ... -46), so the older
# ones are never read when the newest is there (Intel's alone: 100 MB of them)
fwcp() {                                 # module, folder
    modinfo -F firmware $M/$1 | while read -r x; do
        for g in f/lib/firmware/$x f/lib/firmware/$x.zst f/lib/firmware/$x.xz; do
            [ -f "$g" ] && echo "${g#f/lib/firmware/}"   # (a name may be a pattern)
        done
    done | python3 -I -c '
import re, sys
best = {}
for r in sys.stdin.read().splitlines():
    m = re.match(r"^(.*[^0-9])([0-9]+)(\.[A-Za-z0-9]+(?:\.zst|\.xz)?)$", r)
    k, v = (m.group(1) + "#" + m.group(3), int(m.group(2))) if m else (r, 0)
    if k not in best or v > best[k][0]: best[k] = (v, r)
for v, r in best.values(): print(r)' | while read -r r; do
        mkdir -p "$2/$(dirname "$r")"; cp "f/lib/firmware/$r" "$2/$r"
    done
}
mkdir -p FW/0c03
while read m; do
    v=$(modinfo -F alias $M/$m | sed -n 's/^pci:v0000\([0-9A-F]\{4\}\).*/\1/p' | sort | uniq -c | sort -rn | awk 'NR == 1 { print $2 }' | tr A-F a-f)
    modinfo -F alias $M/$m | grep -q '^usb:' && v=0c03
    [ -n "$v" ] && fwcp $m FW/$v
done < all
for d in FW/*; do
    for l in f/lib/firmware/LICENCE.* f/lib/firmware/LICENSE.* f/lib/firmware/WHENCE; do
        [ -e "$l" ] && cp "$l" $d/
    done
done
echo "  wifi pack: firmware $(find FW -type f | wc -l) files, $(du -sh FW | cut -f1) ($(ls FW | tr '\n' ' '))"
mkdir -p ax/lib/modules/$K ax/lib/firmware
while read m; do mkdir -p ax/lib/modules/$K/$(dirname $m); cp $M/$m ax/lib/modules/$K/$m; fwcp $m ax/lib/firmware; done < aux
(cd ax && tar -cJf "$out/wifi-aux.tar.xz" --owner=0 --group=0 --sort=name lib)
echo "  wifi-aux: $(wc -l < aux) drivers, $(du -sh ax | cut -f1) before xz"
CMD='console=ttyS0 pci=conf1,nomsi nolapic noapic noirqdebug nohpet acpi=off nosmp mitigations=off panic=0 quiet'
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
