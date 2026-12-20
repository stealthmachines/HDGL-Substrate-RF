#!/bin/sh
# TempleOS face (needs TempleOS's own ISO: TEMPLEOS_ISO=/path/TempleOS.ISO,
# public domain, from josefkulovany.com/demo/.../Faces). Boots this OS from
# the disk with TempleOS in the CD drive, types `temple`, and checks:
#  1. the substrate wrote the phi-bridge mailbox and left long mode cleanly
#     (no triple fault: QEMU still running 45 s later with -no-reboot)
#  2. TempleOS booted over it and the mailbox at 0x50000 is still intact
#     (tag ">MAP", u = 1, settle = what the console printed)
#  3. screen saved to build/temple.ppm (TempleOS desktop)
cd "$(dirname "$0")/.." || exit 1
B=build; pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok    $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1"; }
echo "== TempleOS face"
[ -f "$TEMPLEOS_ISO" ] || { echo "  skip  set TEMPLEOS_ISO to TempleOS's ISO"; exit 0; }
command -v socat >/dev/null || { echo "  skip  needs socat (QEMU monitor)"; exit 0; }
S=$B/temple_mon.sock; rm -f $S $B/temple_serial.txt
qemu-system-x86_64 -m 1024 -drive file=$B/hdgl_substrate_rf.img,format=raw,if=ide -snapshot \
  -cdrom "$TEMPLEOS_ISO" -boot order=cd -display none -no-reboot \
  -serial file:$B/temple_serial.txt -monitor unix:$S,server,nowait &
q=$!
sleep 12
for k in t e m p l e ret; do echo "sendkey $k" | socat - unix-connect:$S >/dev/null; sleep 0.2; done
sleep 45
if kill -0 $q 2>/dev/null; then ok "left long mode, BIOS took over, machine still running (no triple fault)"
else bad "QEMU stopped: the hand-off faulted"; fi
m=$(echo "xp /3wx 0x50000" | socat - unix-connect:$S | grep '^0000000000050000')
echo "screendump $B/temple.ppm" | socat - unix-connect:$S >/dev/null
sleep 1; kill $q 2>/dev/null
st=$(tr -d '\r' < $B/temple_serial.txt | sed -n 's/.*settle 0x\([0-9A-F]*\).*/\1/p' | tr A-F a-f)
echo "        console: $(tr -d '\r' < $B/temple_serial.txt | grep '^\[temple\]' | head -1)"
echo "        after TempleOS booted: $m"
echo "$m" | grep -q "0x$st 0x50414d3e 0x00000001" && ok "TempleOS running, mailbox at 0x50000 intact (settle $st, >MAP, u=1)" ||
  bad "mailbox after TempleOS boot"
echo "== TempleOS face: $pass passed, $fail failed"
[ $fail -eq 0 ]
