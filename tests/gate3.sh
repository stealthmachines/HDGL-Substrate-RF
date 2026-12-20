#!/bin/sh
# Gate 3: the soundcard as transport, polled (no IRQ). For each profile QEMU
# boots the image with a wav audiodev, `rf cal` is typed over COM1, and the
# captured rf_out.wav (typed twice: two ladders) is checked: S0..S6 at 187.5·2^k Hz in order, one rung
# each, ≥ 30 dB clear of the other rungs; the guest reports 0 underruns and
# PTT (RTS+DTR) up while playing, down after.
cd "$(dirname "$0")/.." || exit 1
B=build; IMG=$B/hdgl_substrate_rf.img
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok    $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1"; }
prof() { # name rate shell-cmd qemu-args...
  n=$1; r=$2; c=$3; shift 3
  w=$B/rf_out_$(printf '%s' "$n" | tr -c 'A-Za-z0-9' _).wav; rm -f "$w"
  python3 tests/qemu_drive.py $IMG $B/gate3.raw "$c" "$c" -- -audiodev wav,id=snd0,path=$w,out.frequency=$r,out.channels=2 "$@"
  t=$(tr -d '\r' < $B/gate3.raw)
  u=$(echo "$t" | grep -c "underruns 0$")
  p=$(echo "$t" | grep -c "MCR 0x0000000B, RTS+DTR up), released (MCR 0x00000008)")
  v=$(python3 -I tests/wavcheck.py "$w" $r $((r / 4)) 2)
  echo "$v" | sed -n 1p | sed 's/^/        /'
  if [ "$u" -eq 2 ] && [ "$p" -eq 2 ] && echo "$v" | grep -q PASS; then
    ok "$n: ladder in rf_out.wav, 0 underruns (run twice), PTT keyed/released"
  else
    bad "$n (underrun-free runs $u/2, PTT $p/2)"; echo "$t" | grep "\[rf\]\|\[audio\]" | sed 's/^/        /'
  fi
}
echo "== Gate 3: soundcard ladder, polled DMA"
prof "ICH6 HDA + hda-duplex 48k"       48000 "rf cal"         -m 128 -device intel-hda -device hda-duplex,audiodev=snd0
prof "ICH9 HDA (Q35) + hda-output 44.1k" 44100 "rf cal 44"    -M q35 -m 128 -device ich9-intel-hda -device hda-output,audiodev=snd0
prof "ICH6 HDA + hda-micro, 3 GB RAM"  48000 "rf cal"         -m 3072 -cpu Haswell -device intel-hda -device hda-micro,audiodev=snd0
prof "AC'97 48k"                       48000 "rf cal ac97"    -m 128 -device AC97,audiodev=snd0
prof "AC'97 44.1k (VRA)"               44100 "rf cal ac97 44" -m 128 -device AC97,audiodev=snd0
python3 tests/qemu_drive.py $IMG $B/gate3.raw "rf cal" -- -m 128 >/dev/null
tr -d '\r' < $B/gate3.raw | grep -q "no Intel HDA (04:03) or AC'97 (04:01) controller found" &&
  ok "no soundcard: says so, shell keeps running" || bad "no soundcard message"
cp $B/rf_out_ICH6_HDA___hda_duplex_48k.wav $B/rf_out.wav 2>/dev/null
echo "== Gate 3: $pass passed, $fail failed"
[ $fail -eq 0 ]
