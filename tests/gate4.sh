#!/bin/sh
# Gate 4: the octave-ladder modem carries ZCHG-hole ΔΩ packets.
#  1. hdgl_delta.asm = ZCHG-hole's C (keys, atoms, packets) — needs a ZCHG-hole
#     checkout: ZCHG_HOLE=/path (default ../ZCHG-hole or /tmp/src/ZCHG-hole)
#  2. hosted `rf loop`: frames 0..3 (EXACT, RUN, SPARSE, RAW) modulated, fed
#     back into rf_demod_poll, reconstructed bit-exact
#  3. QEMU `rf send` over each soundcard profile: the receiver reads the
#     samples out of the DMA ring as the engine consumes them, frame
#     reconstructed bit-exact, 0 underruns, stored in HDGL-SQL; the host
#     decodes the same frame out of the captured wav (tests/wavdemod.py).
#     Q35 has no legacy IDE channel: the frame still goes through, and the
#     store says it has no ATA disk instead of hanging
#  4. `rf get`: rows read back from HDGL-SQL, ΔΩ decoded bit-exact — also
#     after a reboot (persistent disk), and `rf regs` shows LOCK
cd "$(dirname "$0")/.." || exit 1
B=build; IMG=$B/hdgl_substrate_rf.img
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok    $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1"; }

echo "== Gate 4: ΔΩ packets over the octave-ladder modem"
Z=${ZCHG_HOLE:-}
[ -z "$Z" ] && for d in ../ZCHG-hole /tmp/src/ZCHG-hole; do [ -f "$d/include/hdgl_delta.h" ] && Z=$d && break; done
if [ -n "$Z" ]; then
  nasm -f elf64 -I phyllotaxis/strands/ tests/delta_wrap.asm -o $B/delta_wrap.o &&
  gcc -O2 -I "$Z/include" tests/delta_ref.c "$Z/src/hdgl_delta.c" "$Z/src/hdgl_atoms.c" \
      "$Z/src/hdgl_phimix.c" "$Z/src/hdgl_substrate.c" $B/delta_wrap.o -lm -o $B/delta_ref 2>$B/delta_ref.err &&
  r=$($B/delta_ref) && { echo "        $r"; ok "hdgl_delta.asm byte-identical to ZCHG-hole's C"; } ||
    { cat $B/delta_ref.err; bad "hdgl_delta.asm vs ZCHG-hole C"; }
else
  echo "  skip  hdgl_delta.asm vs ZCHG-hole C (no ZCHG-hole checkout; set ZCHG_HOLE)"
fi

t=$(printf 'rf loop\nrf loop 41\nrf loop 77\nrf regs\n' | $B/substrate_linked)
echo "$t" | grep '^rf frame' | sed 's/^/        /'
echo "$t" | grep -q "rf loop: 4/4 frames bit-exact" &&
  [ "$(echo "$t" | grep -c 'reconstructed bit-exact')" -eq 6 ] &&
  echo "$t" | grep -q "^LOCK   1" &&
  ok "hosted rf loop: EXACT, RUN, SPARSE, RAW + frames 41, 77 bit-exact, LOCK" || bad "hosted rf loop"

cp $IMG $B/gate4.img
send() { # name rate cmd qemu-args...   (persistent disk: $B/gate4.img)
  n=$1; r=$2; c=$3; shift 3
  w=$B/rf_frame_$(printf '%s' "$n" | tr -c 'A-Za-z0-9' _).wav; rm -f "$w"
  QD_PERSIST=1 python3 tests/qemu_drive.py $B/gate4.img $B/gate4.raw "$c" -- \
    -audiodev wav,id=snd0,path=$w,out.frequency=$r,out.channels=2 "$@"
  t=$(tr -d '\r' < $B/gate4.raw)
  f=$(echo "$t" | grep '^rf frame'); echo "        $f"
  g=$(echo "$f" | sed -n 's/.*frame \([0-9]*\) B, .* atom \([0-9]*\), check 0x\([0-9A-F]*\),.*/len=\1 atom=\2 .*check=0x\3/p')
  v=$(python3 -I tests/wavdemod.py "$w"); echo "        wav: $v"
  st="stored in HDGL-SQL table rf: ok"; sw="stored"
  [ -n "$NOSTORE" ] && st="sql: no IDE/ATA disk channel" && sw="no ATA disk so not stored (says why)"
  if echo "$f" | grep -q "reconstructed bit-exact" && echo "$t" | grep -q "underruns 0," &&
     echo "$t" | grep -q "$st" && [ -n "$g" ] && echo "$v" | grep -q "^FRAME $g"; then
    ok "$n: $c bit-exact through the ring, 0 underruns, $sw; host decodes the same frame from the wav"
  else
    bad "$n: $c"; echo "$t" | grep '^\[audio\]\|^rf' | sed 's/^/        /'
  fi
}
send "ICH6 HDA + hda-duplex 48k"         48000 "rf send 0"         -m 128 -device intel-hda -device hda-duplex,audiodev=snd0
send "ICH6 HDA + hda-micro 44.1k, 3 GB"  44100 "rf send 1 44"      -m 3072 -cpu Haswell -device intel-hda -device hda-micro,audiodev=snd0
send "AC'97 48k"                         48000 "rf send 2 ac97"    -m 128 -device AC97,audiodev=snd0
send "AC'97 44.1k (VRA)"                 44100 "rf send 3 ac97 44" -m 128 -device AC97,audiodev=snd0
send "ICH9 HDA (Q35, AHCI disk: store through the firmware) + hda-output 44.1k" 44100 "rf send 5 44" -M q35 -m 128 -device ich9-intel-hda -device hda-output,audiodev=snd0

# after those reboots: every row is still there and decodes
QD_PERSIST=1 python3 tests/qemu_drive.py $B/gate4.img $B/gate4.raw "rf get 0" "rf get 1" "rf get 2" "rf get 3" \
  "sql SELECT n, k, nq, r, sym, atom FROM rf" -- -m 128
t=$(tr -d '\r' < $B/gate4.raw)
echo "$t" | sed -n '/SELECT n, k/,$p' | sed -n '2,5p' | sed 's/^/        /'
[ "$(echo "$t" | grep -c 'decoded bit-exact')" -eq 4 ] &&
  ok "rf get 0..3 after reboot: rows from HDGL-SQL, ΔΩ decoded bit-exact" || { bad "rf get after reboot"; echo "$t" | grep '^rf' | sed 's/^/        /'; }
echo "$t" | sed -n '/SELECT n, k/,$p' | grep -q '^3|' && [ "$(echo "$t" | sed -n '/SELECT n, k/,$p' | grep -c '^[0-3]|')" -eq 4 ] &&
  ok "sql SELECT: 4 rows (n, k, N, r, symbol, atom)" || bad "sql SELECT rows"

# the other carriers and the tunnel, in software (hosted build, no soundcard)
for car in waterfall static; do
  t=$(printf 'rf carrier %s\nrf loop\nsay loop hello over the %s\n' $car $car | ./$B/substrate_linked 2>&1)
  if echo "$t" | grep -q 'rf loop: 4/4 frames bit-exact' && echo "$t" | grep -q ": hello over the $car"; then
    ok "rf carrier $car: 4 frame kinds + a sealed say, bit-exact through the software modem"
  else bad "rf carrier $car"; echo "$t" | grep '^rf\|^\[' | tail -6 | sed 's/^/        /'; fi
done
t=$(printf 'rf carrier waterfall\nrf noise 1000\nrf loop\n' | ./$B/substrate_linked 2>&1)
echo "$t" | grep -q 'rf loop: 4/4 frames bit-exact' && ok "waterfall under white noise (RMS 1000 against ~4500)" || bad "waterfall under noise"
t=$(printf 'rf carrier static\nrf noise 3000\nrf loop 1\n' | ./$B/substrate_linked 2>&1)
echo "$t" | grep -q 'reconstructed bit-exact' && ok "static atoms under white noise (RMS 3000 against ~4000)" || bad "static under noise"
t=$(printf 'rf carrier waterfall\ntunnel name josef hello from the lattice name table\ntunnel loop zchg://josef\ntunnel loop zchg://nobody\ntunnel loop hdgl://genome\n' | ./$B/substrate_linked 2>&1)
if echo "$t" | grep -q '^hello from the lattice name table' && echo "$t" | grep -q '^no such name here' &&
   echo "$t" | grep -q 'GENOME64'; then
  ok "tunnel loop: zchg://josef resolved, zchg://nobody refused, hdgl://genome answered in parts"
else bad "tunnel loop"; echo "$t" | grep '^\[tunnel\]' | sed 's/^/        /'; fi

cp $B/rf_frame_ICH6_HDA___hda_duplex_48k.wav $B/rf_frame.wav 2>/dev/null
echo "== Gate 4: $pass passed, $fail failed"
[ $fail -eq 0 ]
