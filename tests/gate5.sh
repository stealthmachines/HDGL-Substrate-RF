#!/bin/sh
# Gate 5: the real analog link. One QEMU plays `rf send` out of its DAC; the
# sound goes through an audio cable (here: a PulseAudio null sink, which also
# resamples 48 kHz -> 44.1 kHz -> 48 kHz like a real sound path would); a
# second QEMU records it with its ADC (HDA input stream / AC'97 PCM-in) and
# `rf recv` demodulates what the input pin heard, rebuilds the ΔΩ frame
# bit-exact and stores it in HDGL-SQL.
#  needs: pulseaudio + pactl. Starts its own daemon and "cable" null sink
#  when none is running (PULSE_SERVER=unix:/path/native to use another).
cd "$(dirname "$0")/.." || exit 1
B=build; IMG=$B/hdgl_substrate_rf.img
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok    $1"; }
bad() { fail=$((fail+1)); echo "  FAIL  $1"; }

echo "== Gate 5: line-out -> cable -> line-in, two machines"
command -v pactl >/dev/null || { echo "  skip  no pulseaudio/pactl installed"; exit 0; }
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp}
if [ -z "$PULSE_SERVER" ]; then
  pactl info >/dev/null 2>&1 || pulseaudio --daemonize=yes --exit-idle-time=-1 --disallow-exit 2>/dev/null
  for i in 1 2 3 4 5 6 7 8 9 10; do pactl info >/dev/null 2>&1 && break; sleep 1; done
  s=$(pactl info 2>/dev/null | sed -n 's/^Server String: //p')
  [ -n "$s" ] || { bad "no PulseAudio server"; exit 1; }
  case $s in /*) s=unix:$s;; esac
  export PULSE_SERVER=$s
fi
pactl list short sinks | grep -q '	cable	' ||
  pactl load-module module-null-sink sink_name=cable rate=44100 >/dev/null
SV=${PULSE_SERVER#unix:}

link() { # name send-cmd recv-cmd device-args...
  n=$1; sc=$2; rc=$3; shift 3
  cp $IMG $B/gate5rx.img
  QD_PERSIST=1 python3 tests/qemu_drive.py $B/gate5rx.img $B/gate5rx.raw "$rc" "rf get ${sc#rf send }" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,in.name=cable.monitor,out.name=cable "$@" &
  rp=$!
  sleep 7                                  # receiver boots and starts listening
  python3 tests/qemu_drive.py $IMG $B/gate5tx.raw "$sc" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,out.name=cable "$@"
  wait $rp
  t=$(tr -d '\r' < $B/gate5rx.raw)
  echo "$t" | grep '^\[rx\]\|^rf frame' | sed 's/^/        /'
  if echo "$t" | grep -q '^rf frame.*reconstructed bit-exact' &&
     echo "$t" | grep -q 'stored in HDGL-SQL table rf: ok' &&
     echo "$t" | grep -q 'decoded bit-exact'; then
    ok "$n: heard through the ADC, rebuilt bit-exact, stored, read back"
  else
    bad "$n"; echo "$t" | grep '^\[audio\]\|^rf\|^sql' | sed 's/^/        /'
  fi
}
link "Intel HDA (hda-duplex) line-in" "rf send 1" "rf recv 25"      -device intel-hda -device hda-duplex,audiodev=snd0
link "AC'97 PCM-in"                   "rf send 2" "rf recv 25 ac97" -device AC97,audiodev=snd0

# one machine, one cable: `rf send n line` plays and records at once; the
# receiver hears only its own ADC (bench: H81 green -> H81 blue or pink)
self() { # name cmd device-args...
  n=$1; c=$2; shift 2
  python3 tests/qemu_drive.py $IMG $B/gate5self.raw "$c" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,in.name=cable.monitor,out.name=cable "$@"
  t=$(tr -d '\r' < $B/gate5self.raw)
  echo "$t" | grep '^\[rx\]\|^rf frame' | sed 's/^/        /'
  if echo "$t" | grep -q 'samples through the line-in' &&
     echo "$t" | grep -q '^rf frame.*reconstructed bit-exact' &&
     echo "$t" | grep -q 'stored in HDGL-SQL table rf: ok'; then
    ok "$n: one machine, line-out -> cable -> its own line-in, bit-exact, stored"
  else
    bad "$n"; echo "$t" | grep '^\[audio\]\|^rf\|^sql' | sed 's/^/        /'
  fi
}
self "HDA hda-micro, rf send 3 line mic" "rf send 3 line mic" -device intel-hda -device hda-micro,audiodev=snd0
self "AC'97, rf send 0 ac97 line"        "rf send 0 ac97 line" -device AC97,audiodev=snd0

# words between machines: `say` seals and sends, `hear` opens and prints
saytest() { # name rx-key tx-key expect [carrier]
  n=$1; rk=$2; tk=$3; want=$4; car=${5:-tones}
  cp $IMG $B/gate5rx.img
  QD_PERSIST=1 python3 tests/qemu_drive.py $B/gate5rx.img $B/gate5say.raw "rf carrier $car" "say key $rk" "hear 25" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,in.name=cable.monitor,out.name=cable -device intel-hda -device hda-duplex,audiodev=snd0 &
  rp=$!
  sleep 7
  python3 tests/qemu_drive.py $IMG $B/gate5sayt.raw "rf carrier $car" "say key $tk" "say hello Josef, words over the lattice" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,out.name=cable -device intel-hda -device hda-duplex,audiodev=snd0
  wait $rp
  t=$(tr -d '\r' < $B/gate5say.raw)
  echo "$t" | grep '^\[say\]' | sed 's/^/        /'
  if echo "$t" | grep -q "$want"; then ok "$n"; else bad "$n"; echo "$t" | tail -5 | sed 's/^/        /'; fi
}
saytest "say: same secret, words arrive sealed and open" zchg zchg ': hello Josef, words over the lattice'
saytest "say: another secret, the seal refuses"          zchg other 'seal does not open'
saytest "say on the waterfall carrier (keyed hiss, whole band)" zchg zchg ': hello Josef, words over the lattice' waterfall
saytest "say on the static carrier (fractal-library atoms)"  zchg zchg ': hello Josef, words over the lattice' static

# zchg:// and hdgl:// across the cable: one machine serves, the other asks
tuntest() { # name url expect
  n=$1; url=$2; want=$3
  cp $IMG $B/gate5rx.img
  QD_PERSIST=1 python3 tests/qemu_drive.py $B/gate5rx.img $B/gate5srv.raw "rf carrier waterfall" "tunnel name josef hello from the lattice name table" "tunnel serve 1" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,in.name=cable.monitor,out.name=cable -device intel-hda -device hda-duplex,audiodev=snd0 &
  rp=$!
  sleep 8
  python3 tests/qemu_drive.py $IMG $B/gate5ask.raw "rf carrier waterfall" "$url" -- -m 128 \
    -audiodev pa,id=snd0,server=$SV,in.name=cable.monitor,out.name=cable -device intel-hda -device hda-duplex,audiodev=snd0
  wait $rp
  t=$(tr -d '\r' < $B/gate5ask.raw)
  echo "$t" | grep '^\[tunnel\]' | sed 's/^/        /'
  if echo "$t" | grep -q "$want"; then ok "$n"; else bad "$n"; echo "$t" | tail -8 | sed 's/^/        /'; tr -d '\r' < $B/gate5srv.raw | tail -6 | sed 's/^/   srv  /'; fi
}
# QEMU's HDA records silence once a machine has played and then listens on
# its own (the H81 does not: it says, then hears). The asking side must do
# exactly that, so the round trip is proven on the bench, and here only when
# GATE5_TUNNEL=1 (to see whether a QEMU release fixed it).
if [ "${GATE5_TUNNEL:-0}" = 1 ]; then
tuntest "tunnel: zchg://josef resolved by the other machine" "zchg://josef" 'hello from the lattice name table'
tuntest "tunnel: hdgl://genome, the other machine's lattice" "hdgl://genome" 'GENOME64'
else
  echo "  skip  tunnel across two QEMUs (QEMU HDA records silence after playing; GATE5_TUNNEL=1 to try): software round trip is in gate4"
fi

echo "== Gate 5: $pass passed, $fail failed"
[ $fail -eq 0 ]
