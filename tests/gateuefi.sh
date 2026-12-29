#!/bin/bash
# LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
# their original licensing. All other files at time of publication of this
# repo remain property of ZCHG.org persuant but not limited to -
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# This repo does not have the authority to usurp its parent licensing, that
# of
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# gateuefi.sh: gate fw1, rfOS through the UEFI door (build/RFOSX64.EFI).
# QEMU with OVMF is the test bench only (as QEMU is for gate fw0); the door
# itself is hand-written and carries nothing of OVMF's.
# Profiles, run side by side, every one with the RAM full of random bytes first:
#   std     q35, 1 GB, the standard display (legacy VGA present)
#   novga   q35, 1 GB, bochs-display: a framebuffer and NO VGA text memory
#   pc      i440fx, 1 GB
#   big     q35, 3 GB (RAM above 4 GB in the map), 4 CPUs
#   wide    q35, 1 GB, bochs-display 1920x1080 (the cells scaled)
# Each must: pass the door (its banner), reach the prompt, 6/6 layer checks,
# the census, the AHCI disk served as 0x80, the store open, `help` typed and
# answered, and the screen drawn in the firmware's framebuffer.
L=${L:-build/gateuefi}
EFI=${EFI:-build/RFOSX64.EFI}
CODE=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}
VARS=${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}
mkdir -p $L
pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass+1)); }
bad() { echo "  FAIL  $1"; fail=$((fail+1)); }
[ -s $L/rand1g.bin ] || head -c 1073741824 /dev/urandom > $L/rand1g.bin
[ -s $L/rand3g.bin ] || head -c 3221225472 /dev/urandom > $L/rand3g.bin

run() { # name machine mem randfile display extra...
  local n=$1 m=$2 mem=$3 rf=$4 disp=$5; shift 5
  local d=$L/$n; rm -rf $d; mkdir -p $d/esp/EFI/BOOT
  cp $EFI $d/esp/EFI/BOOT/BOOTX64.EFI
  cp --sparse=always build/hdgl_substrate_rf.img $d/disk.img
  cp $VARS $d/vars.fd
  local port=$((4600 + $(echo $n | cksum | cut -c1-3) % 300))
  local disk="-drive file=$d/disk.img,format=raw,if=none,id=d0 -device ide-hd,drive=d0,bus=ide.0"
  local esp="-drive file=fat:rw:$d/esp,format=raw,if=none,id=e0 -device ide-hd,drive=e0,bus=ide.1,bootindex=1"
  if [ "$m" = pc ]; then
    disk="-drive file=$d/disk.img,format=raw,if=none,id=d0 -device ahci,id=ah -device ide-hd,drive=d0,bus=ah.0"
    esp="-drive file=fat:rw:$d/esp,format=raw,if=none,id=e0 -device ide-hd,drive=e0,bus=ah.1,bootindex=1"
  fi
  timeout 150 qemu-system-x86_64 -M $m -m $mem -display none -no-reboot $disp \
    -object memory-backend-file,id=m0,size=$mem,mem-path=$rf,share=off -machine memory-backend=m0 \
    -drive if=pflash,format=raw,readonly=on,file=$CODE -drive if=pflash,format=raw,file=$d/vars.fd \
    $disk $esp -serial file:$d/serial.log -monitor tcp:127.0.0.1:$port,server,nowait "$@" >$d/qemu.out 2>&1 &
  local qp=$!
  python3 -I - $d $port <<'PY'
import socket, sys, time
d, port = sys.argv[1], int(sys.argv[2]); t0 = time.time()
def log():
    try: return open(d + "/serial.log", "rb").read()
    except OSError: return b""
while time.time() - t0 < 100 and b"Router64-RF>" not in log(): time.sleep(1)
open(d + "/prompt.txt", "w").write("%.0f" % (time.time() - t0) if b"Router64-RF>" in log() else "none")
time.sleep(2)
try:
    s = socket.create_connection(("127.0.0.1", port)); time.sleep(0.5)
    names = {" ": "spc"}
    for line in ("hw", "disk", "sql open fw", "help"):     # typed as keys, as gatefw does
        for ch in line: s.send(("sendkey %s\n" % names.get(ch, ch)).encode()); time.sleep(0.3)
        s.send(b"sendkey ret\n"); time.sleep(4)
    time.sleep(2)
    s.send(("screendump %s/screen.ppm\n" % d).encode()); time.sleep(2)
    s.send(b"quit\n"); time.sleep(1)
except OSError: pass
PY
  wait $qp 2>/dev/null
}

# the screen: the framebuffer's size, and rfOS's green text drawn in it
screen() { # dir -> "WxH greenpixels"
  python3 -I - $1/screen.ppm <<'PY'
import sys
try: b = open(sys.argv[1], "rb").read()
except OSError: print("none 0"); sys.exit()
p = b.split(b"\n", 3); w, h = map(int, p[1].split()); px = p[3]
g = sum(1 for i in range(0, len(px) - 2, 3) if px[i+1] > 0x80 and px[i] < 0x80 and px[i+2] < 0x80)
print("%dx%d %d" % (w, h, g))
PY
}

echo "gate fw1: rfOS through the UEFI door ($EFI)"
run std   q35 1G $L/rand1g.bin "-vga std" &
run novga q35 1G $L/rand1g.bin "-vga none -device bochs-display" &
run pc    pc  1G $L/rand1g.bin "-vga std" &
run big   q35 3G $L/rand3g.bin "-vga std" -smp 4 &
run wide  q35 1G $L/rand1g.bin "-vga none -device bochs-display,xres=1920,yres=1080" &
wait

for n in std novga pc big wide; do
  d=$L/$n; s=$d/serial.log
  echo "== $n (prompt after $(cat $d/prompt.txt 2>/dev/null || echo ?) s, screen $(screen $d))"
  grep -aq "rfOS UEFI door: memory map and framebuffer" $s && ok "$n: the door ran, UEFI left" || bad "$n: no door banner"
  grep -aq "6/6 layer checks pass" $s && ok "$n: 6/6 layer checks" || bad "$n: layer checks"
  grep -aq "census genome_fp" $s && ok "$n: census" || bad "$n: census"
  grep -aq "0x80 SATA (AHCI), served by this OS" $s && ok "$n: AHCI disk served as 0x80" || bad "$n: disk"
  grep -aq "every statement signed and matching" $s && ok "$n: store opens" || bad "$n: store"
  grep -aq "Router64-RF> help" $s && grep -aq "help <branch> shows one branch" $s && ok "$n: help typed and answered" || bad "$n: keyboard"
  set -- $(screen $d)
  [ "${2:-0}" -gt 5000 ] && [ "$1" != "720x400" ] && ok "$n: screen drawn in the framebuffer ($1)" || bad "$n: screen ($1, $2 green pixels)"
done
echo "gate fw1: $pass passed, $fail failed"
[ $fail -eq 0 ]
