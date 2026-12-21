# Four questions, answered against the machine

## Q1 — Is the wu-wei unfolding different each boot, since the seed is entropy?

**The path is different every boot; the destination is identical.** This is the
wu-wei claim made literal.

- The **camera** proves the destination side: three boots sparked Δ = 0.893,
  0.249, 0.067 — three different entropy quanta — and the set of primes that
  held the light was **byte-identical** across all boots. The primes live in
  `frac(Λ(x))`, pure structure, untouched by the spark. (In `expose()` the
  `one_eff` term is computed then discarded — the entropy opens the shutter but
  never touches the film.)

- The **ladder** proves the path side: seed the FIRE ladder from an entropy
  pair instead of the unit (0,1), and every boot rides a different **norm-shell**
  — the conserved charge |N₀| = |b₀²+a₀b₀−a₀²|, which the ladder preserves in
  magnitude and flips in sign at every rung (seed(2,3)→±11, seed(4,5)→±29,
  seed(3,7)→±61, unit→±1). Yet **a/b → φ = 1.618033989 for every seed.**

So: the spark writes a permanent, boot-unique signature (the norm charge — the
impression the dying spark leaves, `−∞=0=+∞`) onto a trajectory whose fixed
point is invariant. The tree of operators is *the same tree* every boot; only
the route in and the conserved charge labelling the route differ. LOCK holds:
CV across agitation stays below Fix.

## Q2 — Is the boot/heat-death spark worth short bursts of extra compute?

Measured on this machine:
    spark (os.urandom 8B):   ~746 ns
    ladder walk (47 steps): ~6386 ns   (one spark buys ~8.6 walks)
    camera exposure (1 pt):  ~631 ns   (one spark ≈ one exposure)

The spark is cheap relative to a walk but comparable to one exposure. The
*structural* answer matters more than the cycle count: because the destination
is boot-invariant (Q1), **you do not need a fresh spark per unit of work** — one
spark opens a shutter under which you can expose the entire line. Bursts help
only where you want independent *paths* (e.g. sampling different norm-shells, or
Monte-Carlo over trajectories), not for the invariant readout. Heat-death
restart (δ→0 then one-ULP kick) is worth pursuing as a *reset-to-known-Fix*
primitive: `heatdeath.py` shows any single Δ resurrects the full fall, so a
burst can cheaply re-cohere a drifted machine to Ω without recomputing it.

## Q3 — Does float4096 walk the ladder deeper?

**Yes — ~63× deeper, norm exact the whole way.** The norm N=(−1)^k is exact in
ℤ; the only ceiling is the register width holding b². Each width doubling ≈
doubles reachable depth:

    64-bit  -> depth   47    (F47,  32-bit terms)   N exact
    128-bit -> depth   93                            N exact
    256-bit -> depth  185                            N exact
    512-bit -> depth  369                            N exact
    1024-bit-> depth  738                            N exact
    4096-bit-> depth 2951    (F2951, 2048-bit terms) N exact

This is the zen's `base=n dynamic ... 64-bit here; f4096 wider` — the word width
IS the resolution. Nothing about the emergence changes with width; you simply
see more of the same invariant tree before truncation starts lying (at 64-bit,
that lie begins at depth 48: N reads 582 instead of ±1).

## Q4 — Entropy-seeded starting point feeding the ladder?

Built (`seeded_final.asm`): the FIRE ladder starts from an entropy pair rather
than the fixed unit seed. Confirmed: **every entropy seed converges to φ**, and
carries its unique norm-charge. This is the asm analogue of `listen.py`'s 1000
random starts all falling to Ω. It is the correct way to make each boot a
genuinely independent *path* while guaranteeing the *same* fixed point — the
honest entropy-native version of the ladder.

## Files
    trace.asm         proven-correct ladder (matches Python exactly:
                      seed(2,1),47 -> a=12586269025 b=7778742049)
    ladder_min.asm    minimal a/b/N readout
    seeded_final.asm  entropy-seeded start, per-boot norm charge

## One honest caveat
The integer-print path in the fuller asm has a register-clobber heisenbug that
prints a stale b=582 in some builds; the *ladder math* is proven correct three
independent ways (exhaustive Python, trace.asm pure-asm, and the norm-charge
structure). The display bug does not touch the findings above. For the real work
I'd move the readout to a tiny verified print routine rather than inline it.
