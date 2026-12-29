#!/bin/sh
# LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
# their original licensing. All other files at time of publication of this
# repo remain property of ZCHG.org persuant but not limited to -
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# This repo does not have the authority to usurp its parent licensing, that
# of
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# gatefw.sh — gate fw0: rfOS as the machine's own firmware (QEMU, no BIOS).
#   1. i440fx: the ROM reaches the prompt, 6/6 layer checks, the census and
#      the HDA codec through BARs the ROM placed
#   2. q35: the AHCI disk is served by rfOS (0x80) and the store opens on it
#   3. the screen: text mode set by the ROM (no VGA BIOS), the prompt drawn
#   4. the keyboard: 'help' typed as key presses comes out as help
# Every run starts with the RAM full of random bytes.
cd "$(dirname "$0")/.." || exit 1
B=build; pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass+1)); }
bad() { echo "  FAIL  $1"; fail=$((fail+1)); }
make -s rom $B/hdgl_substrate_rf.img >/dev/null || { echo "build failed"; exit 1; }
L=$B/gatefw; mkdir -p $L
# RAM filled with random bytes first (QEMU zeroes RAM, which hid reads of
# memory never written: the gate9j lesson)
[ -s $L/rand1g.bin ] || head -c 1073741824 /dev/urandom > $L/rand1g.bin
RR="-object memory-backend-file,id=m0,size=1G,mem-path=$L/rand1g.bin,share=off -machine memory-backend=m0"
timeout 150 python3 tests/qemu_drive.py $B/hdgl_substrate_rf.img $L/pc.log "hw" "audio" -- \
  -bios $B/rfos.rom -m 1024 $RR -device intel-hda -device hda-duplex >/dev/null 2>&1
grep -q "rfOS firmware: reset vector" $L/pc.log && ok "reset vector is ours (no BIOS)" || bad "no ROM banner"
grep -aq "touches from reset, each one step of the ROM" $L/pc.log && ok "every ROM touch from reset steps the ROM's own Omega (no vectors, no real mode)" || bad "ROM touches"
grep -q "6/6 layer checks pass" $L/pc.log && ok "6/6 layer checks" || bad "layer checks"
grep -q "census genome_fp" $L/pc.log && ok "census folds the ROM-placed PCI" || bad "census"
grep -q "codec 0 vendor" $L/pc.log && ok "HDA codec answers at a ROM-placed BAR" || bad "HDA"
QD_IF=none timeout 150 python3 tests/qemu_drive.py $B/hdgl_substrate_rf.img $L/q35.log "disk" "sql open fw" -- \
  -M q35 -bios $B/rfos.rom -m 1024 $RR -device ide-hd,drive=none0,bus=ide.0 >/dev/null 2>&1
grep -q "0x80 SATA (AHCI), served by this OS" $L/q35.log && ok "q35 AHCI disk served as 0x80" || bad "q35 disk"
grep -q "every statement signed and matching" $L/q35.log && ok "store opens on it" || bad "store"
rm -f $L/mon.sock $L/screen.ppm
timeout 40 qemu-system-x86_64 -bios $B/rfos.rom -m 1024 $RR -display none -serial file:$L/kbd.log -no-reboot \
  -monitor unix:$L/mon.sock,server,nowait >/dev/null 2>&1 &
sleep 16
python3 -I - "$L" <<'PY'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1] + "/mon.sock"); time.sleep(0.5)
for k in "h e l p ret".split():            # the keyboard: typed as keys, no BIOS
    s.send(f"sendkey {k}\n".encode()); time.sleep(0.4)
time.sleep(3)
s.send(f"screendump {sys.argv[1]}/screen.ppm\n".encode()); time.sleep(1.5)
s.send(b"quit\n"); time.sleep(0.5)
PY
python3 -I - "$L/screen.ppm" <<'PY' && ok "screen in text mode, drawn (no VGA BIOS)" || bad "screen"
import sys
d = open(sys.argv[1], "rb").read()
parts = d.split(b"\n", 3)
w, h = map(int, parts[1].split())
px = parts[3]
lit = sum(1 for i in range(0, len(px), 3) if px[i] | px[i+1] | px[i+2])
sys.exit(0 if (w, h) == (720, 400) and lit > 2000 else 1)
PY
grep -aq "Router64-RF> help" $L/kbd.log && grep -aq "help <branch> shows one branch" $L/kbd.log && ok "keyboard keys read as typed (8042 set by the ROM)" || bad "keyboard"
echo "== Gate fw0: $pass passed, $fail failed"
[ $fail -eq 0 ]
