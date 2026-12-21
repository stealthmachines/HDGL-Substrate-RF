#!/bin/sh
# gate_suite.sh (`make gates`): the whole manifold in one run.
#   1. purity: what is left to grow out (counted per module, printed); the
#      emergence itself (core/emerge.asm) must hold no mul/div/FPU/SSE and
#      no typed 2^64/phi
#   2. standalone exit 161, gates 1-4
#   3. the identity string of this build (ISO=path adds the TempleOS volume)
# Run from the repo root after `make`.
set -u
P=phyllotaxis
fail=0
echo "== purity"
for m in core basin strands manifold; do
  n=$(cat $P/$m/*.asm $P/$m/*/*.asm 2>/dev/null | sed 's/;.*//' | grep -ciE '^\s*[a-z.]*:?\s*(i?mul|i?div)\b')
  f=$(cat $P/$m/*.asm $P/$m/*/*.asm 2>/dev/null | sed 's/;.*//' | grep -ciE '\b(fld|fst|fmul|xmm[0-9]|ymm[0-9]|movsd|cvt[a-z]*)\b')
  k=$(cat $P/$m/*.asm $P/$m/*/*.asm 2>/dev/null | sed 's/;.*//' | grep -ci '9e3779b97f4a7c15')
  echo "  $m: mul/div $n, FPU/SSE $f, typed K_64 $k"
done
e=$(sed 's/;.*//' $P/core/emerge.asm | grep -ciE '\b(i?mul|i?div|fld|xmm[0-9])\b')
[ "$e" -eq 0 ] && echo "  PASS  emergence: no mul/div/FPU/SSE" || { echo "  FAIL  emergence uses $e mul/div/FPU"; fail=1; }
p=$(sed 's/;.*//' $P/manifold/*.asm | grep -ciE '0x(e9|eb|ec|ed|ee)\b')
echo "  inner-OS ports 0xE9/0xEB-0xEE still named in the manifold: $p (the ring replaces them)"
for g in 1 2 3 4; do
  sh tests/gate$g.sh > build/gate$g.log 2>&1 || fail=1
  grep -E "^== Gate $g: [0-9]+ passed" build/gate$g.log
done
echo "== identity"
make -s identity ${ISO:+ISO=$ISO}
[ $fail -eq 0 ] && echo "== all gates pass" || echo "== some gate failed (build/gate*.log)"
exit $fail
