#!/bin/sh
# Gate 2: layer 5 (phi_pool basin) and layer 6 (face operator + C64/Alpine
# faces), hosted and on bare metal (QEMU).
#   1. face_operator.asm == face_operator.c, tick for tick (20,000 ticks)
#   2. phi_pool_kuramoto.asm vs the C original (5625BA88, settle 200, update 200):
#      same shells, same lock states, same Kuramoto bases, d_bits within 4 bits
#   3. hosted shell transcript: C64 face, Alpine face, settle to a LOCK edge
#   4. QEMU: the same lines typed over COM1; genome line identical to hosted
cd "$(dirname "$0")/.." || exit 1
B=build; IMG=$B/hdgl_substrate_rf.img
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok    $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1"; }

echo "== Gate 2: face operator, asm vs C spec"
sed 's#../substrate/phi_lattice.h#phi_lattice.h#' phyllotaxis/manifold/face_operator.c > $B/face_operator_ref.c
printf 'BITS 64\ndefault rel\nglobal face_phi_hash, face_realize, face_tick, face_key, ph_emerge\nextern phi_lattice_tick, phi_lattice_consensus, sub_puts\n%%include "emerge.asm"\n%%include "face_operator.asm"\n' > $B/fo.asm
nasm -f elf64 -I phyllotaxis/manifold/ -I phyllotaxis/core/ $B/fo.asm -o $B/fo.o && nasm -f elf64 phyllotaxis/basin/phi_lattice.asm -o $B/pl.o &&
gcc -O2 -DNT=20000 -I $B -I phyllotaxis/manifold -I phyllotaxis/basin tests/face_ref.c $B/fo.o $B/pl.o -o $B/face_ref 2>/dev/null
r=$($B/face_ref); rc=$?
[ $rc -eq 0 ] && ok "$r" || bad "face_ref: $r"

echo "== Gate 2: phi_pool basin, asm vs C original"
gcc -O2 -o $B/phi_pool_ref tests/phi_pool_ref.c -lm 2>/dev/null
c=$($B/phi_pool_ref 5625BA88 0 200 200 2>/dev/null)
a=$(printf 'genome\n' | $B/substrate_linked | grep -A4 '^\[genome\]')
echo "$c" | sed -n '1,2p;4p' | sed 's/^/        C   /'
echo "$a" | sed -n '2,5p' | sed 's/^/        asm /'
cs=$(echo "$c" | sed -n 's/.*drive_shell=\([0-9]*\) dslot_shell=\([0-9]*\).*/\1 \2/p')
as=$(echo "$a" | sed -n 's/.*drive shell \([0-9]*\), dslot shell \([0-9]*\).*/\1 \2/p')
[ "$cs" = "$as" ] && ok "same drive/dslot shells: $as" || bad "shells C=$cs asm=$as"
map() { echo "$1" | tr 0123 ACGT; }
for k in 1 2; do
  st=$( [ $k = 1 ] && echo settle || echo update )
  cl=$(echo "$c" | sed -n "s/^$st: state=\([A-Z]*\).*bases=\([0-9]*\).*/\1 \2/p")
  al=$(echo "$a" | sed -n "s/.*after $st: \([A-Z]*\) .*bases \([ACGT]*\).*/\1 \2/p")
  cl2="$(echo $cl | cut -d' ' -f1) $(map $(echo $cl | cut -d' ' -f2))"
  [ "$cl2" = "$al" ] && ok "after $st: lock state + Kuramoto bases match ($al)" || bad "after $st: C=$cl2 asm=$al"
done
cb=$(echo "$c" | sed -n 's/.*d_bits=0x\([0-9A-F]*\).*/\1/p')
ab=$(echo "$a" | sed -n 's/.*d_bits 0x\([0-9A-F]*\).*/\1/p')
hd=$(python3 -c "print(bin(0x$cb ^ 0x$ab).count('1'))")
[ "$hd" -le 4 ] && ok "d_bits C 0x$cb vs asm 0x$ab: $hd of 32 bits differ (fixed point vs double)" || bad "d_bits differ in $hd bits"

LINES='c64
print 3+4
a=6*7
? "A IS";A,-A/4
poke 1024,1
print peek(1024)
foo
exit
alpine
hostname
cat /run/lattice/state
exit
face settle'
check() { # transcript file, label
  t=$1; L=$2
  grep -q "6/6 layer checks pass" $t && ok "$L: 6/6 layer checks at boot" || bad "$L: boot checks"
  grep -q "^| 7 " $t && ok "$L: C64 face PRINT 3+4 -> 7" || bad "$L: PRINT 3+4"
  grep -q "^|A IS 42   -10 " $t && ok "$L: C64 variables, ; and , zones" || bad "$L: A IS 42"
  grep -q "^| 1 " $t && grep -q "^|A " $t && ok "$L: POKE 1024 shows on screen RAM, PEEK reads it" || bad "$L: POKE/PEEK"
  grep -q "?SYNTAX  ERROR" $t && ok "$L: syntax error path" || bad "$L: syntax error"
  grep -q "^|LATTICE_HOST=phi4096-" $t && ok "$L: Alpine face /run/lattice/state from its lattice" || bad "$L: alpine state"
  n=$(grep -c "UNLOCK->LOCK edge after" $t)
  [ "$n" -eq 2 ] && ok "$L: both faces settle to an UNLOCK->LOCK edge, checkpoint made" || bad "$L: settle edges $n"
}
echo "== Gate 2: hosted shell"
printf '%s\n' "$LINES" | $B/substrate_linked > $B/gate2_hosted.log; rc=$?
[ $rc -eq 161 ] && ok "hosted exit 161" || bad "hosted exit $rc"
check $B/gate2_hosted.log hosted

echo "== Gate 2: QEMU (lines typed over COM1)"
old_ifs=$IFS; IFS='
'
set -- $LINES
IFS=$old_ifs
python3 tests/qemu_drive.py $IMG $B/gate2_qemu.raw "$@" genome && ok "QEMU: every line answered" || bad "QEMU: prompt lost"
tr -d '\r' < $B/gate2_qemu.raw > $B/gate2_qemu.log
check $B/gate2_qemu.log QEMU
q=$(grep -A4 '^\[genome\]' $B/gate2_qemu.log)
[ -n "$q" ] && [ "$q" = "$a" ] && ok "QEMU genome output identical to hosted" || bad "QEMU genome differs"
h1=$(grep -m1 "^|\[lattice\] Hostname" $B/gate2_hosted.log); h2=$(grep -m1 "^|\[lattice\] Hostname" $B/gate2_qemu.log)
[ "$h1" = "$h2" ] && ok "QEMU Alpine hostname identical to hosted" || bad "hostname differs"

echo "== Gate 2: $pass passed, $fail failed"
[ $fail -eq 0 ]
