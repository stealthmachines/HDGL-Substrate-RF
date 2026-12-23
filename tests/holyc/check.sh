#!/bin/sh
# check.sh: rfOS's HolyC lowering pass (face_holyc.asm, built here as a host
# program) against its host twin tools/holyc_to_lz.py: for every program in
# this folder the same gate words, the same output, or the same fault; then
# the world line's seed / exec / run (world.py).
cd "$(dirname "$0")"
B=${TMPDIR:-/tmp}/hz_check.$$
mkdir -p $B
nasm -f elf64 -I ../../phyllotaxis/manifold/ -o $B/hz.o hz_host.asm && ld -o $B/hz $B/hz.o || exit 1
pass=0; fail=0
for f in *.HC; do
  rm -f $B/a.lz $B/p.lz; touch $B/p.lz
  $B/hz words < $f > $B/a.lz
  python3 ../../tools/holyc_to_lz.py $f -o $B/p.lz > $B/p.txt
  $B/hz < $f | sed -n '3,$p' | sed '/^\[holyc\]/d' > $B/a.out
  $B/hz < $f | sed -n 's/^\[holyc\] not given yet: /not given yet: /p' >> $B/a.out
  python3 ../../tools/holyc_to_lz.py $f --run 2>/dev/null | sed '/^\[/d' > $B/p.out
  if cmp -s $B/a.lz $B/p.lz && cmp -s $B/a.out $B/p.out; then
    echo "ok    $f ($(($(wc -c < $B/a.lz) / 8)) words)"; pass=$((pass + 1))
  else
    echo "FAIL  $f"; fail=$((fail + 1))
  fi
done
python3 world.py $B/hz || fail=$((fail + 1))
rm -rf $B
echo "== HolyC: $pass passed, $fail failed"
[ $fail -eq 0 ]
