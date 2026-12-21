#!/bin/sh
# Gate 1 — Ring & Substrate Boot
#   1. standalone ring-test mode exits 161                  (hosted, as given)
#   2. layers 0,1,3,4 linked into one ELF with ld only:
#      no undefined symbols, no x87/SSE instructions, 6/6 checks, exit 161
#   3. the same layers as a flat payload, booted by the Router64 chain, on
#      the 18 hardware profiles from hdgl_router64's README: each must reach
#      Consensus=LOCK, 6/6 layer checks, and the Router64-RF> prompt
#      (75 s each: since gate8a every boot reads LBA 0..2047 for the identity
#      string, slow on the firmware disk path with 18 guests sharing 4 cores)
# Needs: nasm, ld, qemu-system-x86_64. Run from the repo root: sh tests/gate1.sh
set -u
B=build
IMG=$B/hdgl_substrate_rf.img
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  PASS  $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1"; }

echo "== Gate 1: hosted"
$B/substrate_standalone >/dev/null; rc=$?
[ $rc -eq 161 ] && ok "standalone ring exit $rc" || bad "standalone ring exit $rc"

out=$($B/substrate_linked </dev/null); rc=$?
echo "$out" | sed 's/^/        /'
[ $rc -eq 161 ] && ok "linked layers 0-6 exit $rc" || bad "linked exit $rc"
u=$(nm -u $B/linked.o | wc -l)
[ "$u" -eq 0 ] && ok "no undefined symbols (no libc)" || bad "$u undefined symbols"
f=$(objdump -d $B/substrate_linked | grep -cE 'xmm|ymm|%st|fld|fst|movsd|cvt')
[ "$f" -eq 0 ] && ok "no x87/SSE instructions in the linked layers" || bad "$f float instructions"

if command -v gcc >/dev/null; then
  # conscious_os_port.c is hdgl_router64's hosted self-test (it uses libc/libm
  # on the host only; nothing from it is linked into the image)
  gcc -O2 -std=c99 -D_POSIX_C_SOURCE=200809L tests/conscious_os_port.c -o $B/cos_test -lm 2>/dev/null
  r=$($B/cos_test | grep 'Tests:')
  echo "$r" | grep -q ' 0 fail' && ok "conscious_os_port self-tests:$r" || bad "conscious_os_port:$r"
fi

echo "== Gate 1: QEMU, 18 hardware profiles"
D="-drive file=$IMG,format=raw"
P=$(mktemp -d)
i=0
run() { # name, seconds, qemu args (-snapshot: 18 guests share one image)
  i=$((i+1)); n=$1; t=$2; shift 2
  ( timeout $t qemu-system-x86_64 -display none -no-reboot -serial file:$P/$i.log -monitor none -snapshot "$@" >/dev/null 2>&1; echo "$n" > $P/$i.name ) &
}
run "i440FX 64MB Haswell + e1000" 75 $D,if=ide -M pc -m 64 -cpu Haswell -device e1000
run "i440FX 64MB no NIC"          75 $D,if=ide -M pc -m 64 -nic none
run "AMD Phenom (APU1-class)"     75 $D,if=ide -m 64 -cpu phenom
run "Intel Nehalem 2008"          75 $D,if=ide -m 64 -cpu Nehalem
run "Intel Haswell 2013"          75 $D,if=ide -m 64 -cpu Haswell
run "Intel Skylake 2015"          75 $D,if=ide -m 64 -cpu Skylake-Client
run "128MB RAM"                   75 $D,if=ide -m 128
run "512MB RAM"                   75 $D,if=ide -m 512
run "2GB RAM"                     75 $D,if=ide -m 2048
run "TCG software emulation"      75 $D,if=ide -m 64 -accel tcg
run "Q35 + IDE"                   75 $D,if=ide -M q35 -m 64
run "Q35 + AHCI (mSATA path)"     75 -drive file=$IMG,format=raw,if=none,id=d0 -M q35 -m 64 -device ahci,id=ahci -device ide-hd,drive=d0,bus=ahci.0
run "3x e1000 (APU1 3-port)"      75 $D,if=ide -m 64 -device e1000 -device e1000 -device e1000
run "No NIC"                      75 $D,if=ide -m 64 -nic none
run "CF card (index=1)"           75 $D,if=ide,index=1 -m 64
run "USB stick"                   75 -drive file=$IMG,format=raw,if=none,id=u0 -m 64 -device usb-ehci,id=ehci -device usb-storage,bus=ehci.0,drive=u0,bootindex=0
run "ACPI disabled"               75 $D,if=ide -m 64 -machine acpi=off
run "3GB RAM"                     75 $D,if=ide -m 3072
wait
j=1
while [ $j -le $i ]; do
  n=$(cat $P/$j.name); l=$P/$j.log
  if grep -q "Consensus=LOCK" $l && grep -q "6/6 layer checks pass" $l && grep -q "Router64-RF>" $l; then
    ok "$n"
  else
    bad "$n"; tail -5 $l | sed 's/^/        /'
  fi
  j=$((j+1))
done
cp $P/1.log $B/gate1_boot.log 2>/dev/null

echo "== Gate 1: $pass passed, $fail failed"
[ $fail -eq 0 ]
