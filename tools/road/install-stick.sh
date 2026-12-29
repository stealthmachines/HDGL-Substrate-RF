#!/bin/sh
# install-stick.sh: one command makes your own rfOS stick on Linux or macOS,
# the same stick Install-Stick.ps1 makes on Windows.
#
#   sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/install-stick.sh)"
#
# It fetches this version's build (build/gate9r-z.zip) and the TempleOS V5.03 ISO
# (release/TempleOS-V5.03.ISO.zip) from this same branch, checks both against the
# SHA-256 written below, unpacks them into ~/Downloads/rfos-stick-gate9r-z, lists
# the USB sticks and asks which one: everything on that stick is replaced.
#
#   LBA 0 .. 8 GB    rfOS's own space: the image (its key sector 81900 holds your
#                    key), TempleOS at LBA 81920, the rider list at LBA 4190208
#   8 GB .. the end  the normal drive RFOS (exFAT), with rfos-self and the folders
#
# Your stick gets a key of its own, new and private (from /dev/urandom; a copy in
# ~/rfOS key). It is never an admin key: the ark's admin is only the key built
# into rfOS, and it reaches only the shared ark, never your own instance.
# Already have a key? KEY=<file> in front of the command uses it again.
# TARGET=<file> lays out rfOS's part in a file instead (for trying it; no stick).
# No third-party code: the system's own sh, curl, unzip, dd.
# (c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
set -e
BASE=https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z
BUILD_SHA=90a51705d6ce706d273f9a0ed46f4871cf25e66ad8c7801179986f26d30d17f3
ISO_SHA=3bd8e0ba743c10a7d299f6a24f8cd687b887f5ef6be04aecbd246e3c89b5373a
REND=16777216                                     # rfOS's own space ends at 8 GB (sectors)

say() { printf '%s\n' "$*"; }
die() { say "$*"; exit 1; }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
unz() { if command -v unzip >/dev/null; then unzip -oq "$1" -d "$2"; else python3 -m zipfile -e "$1" "$2"; fi; }
le32() { printf "\\$(printf %03o $(($1 & 255)))\\$(printf %03o $(($1 >> 8 & 255)))\\$(printf %03o $(($1 >> 16 & 255)))\\$(printf %03o $(($1 >> 24 & 255)))"; }

if [ -n "$TARGET" ]; then ROOT=; elif [ "$(id -u)" = 0 ]; then ROOT=; else ROOT=sudo; fi
D="$HOME/Downloads"; [ -d "$D" ] || D="$HOME"; D="$D/rfos-stick-gate9r-z"
mkdir -p "$D"
for f in build/gate9r-z.zip:$BUILD_SHA release/TempleOS-V5.03.ISO.zip:$ISO_SHA; do
    p=${f%%:*}; want=${f##*:}; out="$D/${p##*/}"
    say "Fetching $p"
    curl -fsSL "$BASE/$p" -o "$out"
    [ "$(sha "$out")" = "$want" ] || die "$p is not this version's file. Nothing was written to any stick."
    unz "$out" "$D"; rm -f "$out"
done
say "Checked and unpacked in $D"
IMG="$D/gate9r-z_full.img"; ISO=$(ls "$D"/TempleOS*.ISO | head -n1)
[ "$(wc -c < "$IMG" | tr -d ' ')" = $((81920 * 512)) ] || die "The image is not this version's. Nothing was written."

# the stick: the user picks it
if [ -n "$TARGET" ]; then
    DEV=$TARGET
    [ -f "$DEV" ] || dd if=/dev/zero of="$DEV" bs=1 count=0 seek=$(( (REND + 2097152) * 512 )) 2>/dev/null
    TOTAL=$(( $(wc -c < "$DEV" | tr -d ' ') / 512 ))
else
    if [ -d /sys/block ]; then
        L=$(for i in /sys/block/sd*; do case $(readlink -f "$i") in */usb*) echo "/dev/${i##*/}  $(cat "$i/device/model" 2>/dev/null)  $(( $(cat "$i/size") / 1953125 )) GB";; esac; done)
    else
        L=$(diskutil list external physical | grep '^/dev/' | sed 's/ (external, physical):/  external/')
    fi
    [ -n "$L" ] || die "Put the USB stick in first."
    say "$L"
    printf 'Everything on it will be gone. Type its /dev name (e.g. /dev/sdb or /dev/disk4): '
    read DEV < /dev/tty
    printf '%s\n' "$L" | grep -q "^$DEV " || die "Nothing written."
    if [ -d /sys/block ]; then
        TOTAL=$(cat "/sys/block/${DEV##*/}/size")
        for m in $(lsblk -nlo MOUNTPOINT "$DEV" 2>/dev/null); do $ROOT umount "$m" || true; done
    else
        TOTAL=$(( $(diskutil info "$DEV" | sed -n 's/.*Disk Size:.*(\([0-9]*\) Bytes).*/\1/p') / 512 ))
        diskutil unmountDisk "$DEV" >/dev/null
        DEV=$(printf '%s' "$DEV" | sed 's#/dev/disk#/dev/rdisk#')
    fi
    [ "$TOTAL" -ge $(( REND + 2097152 )) ] || die "That stick is smaller than 9 GB: too small for rfOS and a drive. Nothing written."
fi

# the key: yours, made here, kept before anything is written
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
if [ -n "$KEY" ]; then
    [ "$(wc -c < "$KEY" | tr -d ' ')" = 32 ] || die "$KEY is not a 32-byte key. Nothing was written."
    MADE=
else
    KD="$HOME/rfOS key"; mkdir -p "$KD"; chmod 700 "$KD"
    KEY="$KD/rfos-$(date +%Y%m%d-%H%M%S).key"; MADE=$KEY
    (umask 077; dd if=/dev/urandom of="$KEY" bs=32 count=1 2>/dev/null)
fi
cp "$IMG" "$W/img"
{ printf RFOSKEY1; cat "$KEY"; dd if=/dev/zero bs=472 count=1 2>/dev/null; } > "$W/ks"
dd if="$W/ks" of="$W/img" bs=512 seek=81900 conv=notrunc 2>/dev/null
# the table: one entry, the normal drive (exFAT, 0x07) from 8 GB to the end,
# active (the BIOS boots the stick as a hard disk; boot/mbr.asm loads rfOS by
# fixed LBA). rfOS's own space is in no entry: Windows gave the 0xDA entry a
# letter and offered to format it (Josef 2026-12-28), as Burn-Stick.ps1
DN=$(( (TOTAL - REND) / 2048 * 2048 ))
# the UEFI door: entry 2, type 0xEF, a FAT16 volume of 65536 sectors at LBA
# 131072 (rfOS's own space, nothing else there), esp.img from tools/road/mkesp.c
ESP="$D/esp.img"; [ -f "$ESP" ] || ESP=
{ printf '\200\376\377\377\007\376\377\377'; le32 $REND; le32 $DN
  if [ -n "$ESP" ]; then printf '\000\376\377\377\357\376\377\377'; le32 131072; le32 65536; dd if=/dev/zero bs=32 count=1 2>/dev/null
  else dd if=/dev/zero bs=48 count=1 2>/dev/null; fi; } > "$W/table""
dd if="$W/table" of="$W/img" bs=1 seek=446 conv=notrunc 2>/dev/null
dd if=/dev/zero of="$W/list" bs=4096 count=1 2>/dev/null
printf 'ISOS on this stick: name, first LBA, bytes\n' | dd of="$W/list" conv=notrunc 2>/dev/null
dd if=/dev/zero of="$W/clean" bs=1048576 count=1 2>/dev/null

put() {  # put <file> <MiB> <name>: written in whole MiB, then read back and compared
    n=$(( ($(wc -c < "$1" | tr -d ' ') + 1048575) / 1048576 ))
    $ROOT dd if="$1" of="$DEV" bs=1048576 seek="$2" conv=notrunc,sync 2>/dev/null; sync
    $ROOT sh -c "dd if='$DEV' bs=1048576 skip=$2 count=$n 2>/dev/null" > "$W/back"
    [ "$(cksum < "$W/back")" = "$(dd if="$1" bs=1048576 count=$n conv=sync 2>/dev/null | cksum)" ] || die "$3 does not read back the same. The stick is not ready."
    say "$3 written and read back identical"
}
put "$W/img" 0 "rfOS (the image, with the table)"          # LBA 0
put "$ISO" 40 "TempleOS V5.03 (LBA 81920)"                # 81920 sectors = 40 MiB
[ -n "$ESP" ] && put "$ESP" 64 "the UEFI door, EFI/BOOT/BOOTX64.EFI (LBA 131072)"   # 131072 sectors = 64 MiB
put "$W/list" 2046 "the empty rider list (LBA 4190208)"   # 4190208 sectors = 2046 MiB
put "$W/clean" 8192 "a clean start for the drive"         # REND = 8 GiB
if [ -n "$TARGET" ]; then
    say ""; say "rfOS's part and the table are in $TARGET. (No drive was formatted: that is done on a stick.)"
    [ -n "$MADE" ] && say "Its key (your own, not an admin key): $MADE"; exit 0
fi

# the normal drive, formatted by the system's own tool, then the program and folders on it
MNT=
if [ -d /sys/block ]; then
    $ROOT blockdev --rereadpt "$DEV" 2>/dev/null || $ROOT partprobe "$DEV" 2>/dev/null || true; sleep 2
    P=$(lsblk -nlpo NAME "$DEV" | sed -n 2p)
    if [ -n "$P" ] && command -v mkfs.exfat >/dev/null; then
        $ROOT mkfs.exfat -n RFOS "$P" >/dev/null && MNT=$(mktemp -d) && $ROOT mount "$P" "$MNT"
    fi
else
    DEV=$(printf '%s' "$DEV" | sed 's#/dev/rdisk#/dev/disk#'); sleep 2
    diskutil eraseVolume ExFAT RFOS "${DEV}s1" >/dev/null && MNT=/Volumes/RFOS
fi
if [ -n "$MNT" ]; then
    $ROOT mkdir -p "$MNT/ISOs" "$MNT/Files" "$MNT/more"
    $ROOT cp "$D/rfos-self.exe" "$D/READ-ME.txt" "$MNT/"
    for f in ovcli.exe rfos-self-linux-x86_64 alpine-drivers.tar.xz rfos-self-src; do [ -e "$D/$f" ] && $ROOT cp -R "$D/$f" "$MNT/more/"; done
    sync
    case "$MNT" in /Volumes/*) diskutil eject "$DEV" >/dev/null;; *) $ROOT umount "$MNT"; rmdir "$MNT";; esac
    say ""; say "The stick is ready. It opens as a drive called RFOS."
else
    say ""; say "rfOS is on the stick and starts a computer the BIOS (legacy) way."
    say "The RFOS drive part is not formatted: this system has no exFAT tool (Linux: install exfatprogs, or format it on Windows/macOS)."
fi
say "On it: rfos-self.exe (Windows), more/rfos-self-linux-x86_64 (Linux), more/rfos-self-src (build it on macOS)."
if [ -n "$MADE" ]; then say "Your own key is on the stick, in rfOS's part, and a copy is in $MADE. Keep it private: whoever holds it is you in the ark. It is not an admin key."
else say "The key $KEY is on the stick, in rfOS's part."; fi
