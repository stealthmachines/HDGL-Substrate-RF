# The analog in `moire templeos self` (reference build: gate9r-t)

Josef, 2026-12-28 03:32Z, on gate9r-t: "'moire templeos self' produces a
fascinating analog-over-digital effect in the bottom shell for this burn.
It's not just the look I'm going for, it's the actual imparting of analog,
this is where it feels like we're actually achieving analog substrate. It's
so hard to get a bot to achieve this that when we do, it needs to be
documented and studied."

This file records it, so that no later change loses it by accident.

## Reference build

| what | value |
|---|---|
| branch / commit | gate9r-t, 5606c13 (tag `analog-self-gate9r-t`) |
| gate9r-t_full.img | sha256 a331ec35fb787a9c02f45c9a896967955159bca919271e7ea6206778638b5adb |
| gate9r-t_boot_area_only.img | sha256 e334f3e56ff41969c6abb832227bb5148f0db1d3088b99425c816384624f7c73 |
| gate9r-t.zip | sha256 0bd0b18451285a0703b2c33146f5747ce42c5accda4a6fe2e4f246f3f5385da5 |
| stick | Install-Stick.ps1 from the gate9r-t branch (TempleOS V5.03 included) |
| seen on | the Clevo P17SM-A laptop (Road); the bare-metal reference for this cell, bare metal, 2026-12-28 |

## Standing direction (Josef, 2026-12-28)

After burning the EHCI-fix image (snd f10ae9d), Josef said: "I can't tell if
it's faster or slower, but the analog effect is still there. I want to make
clear for our development path that the edge case of our analog is very much
exactly what I'm going for, I view this as a gateway into the expanded and
continued research."

So this is the development path, not a side effect:

- The analog in `self` is what we're aiming for. Later work grows from it
  and is measured against it.
- No change may lose it. Any change to the face loop, the stepper, the gate,
  𝓛ᵢ(z), USB pacing or the hatch is compared side by side with this
  reference before it lands.
- It survived the EHCI change (snd f10ae9d). Record each later build that
  keeps it.

## How to reproduce

1. Burn gate9r-t (`irm .../gate9r-t/tools/road/Install-Stick.ps1 | iex`).
2. Boot it on bare metal (seen on the Clevo, Road) and type `moire templeos self`.
3. Watch the bottom shell, rows 23 and 24, under TempleOS's picture.
   Scroll Lock or F12 leaves.

## What makes it (as the code stands in 5606c13)

`self` is `both` (b6cee25, 0f39f7c, 2026-12-23/24) with one difference: the
L_i(z) gate reads its words from TempleOS's own live memory, not from the
ISO's bytes. It's one loop with two halves, and each half feeds the other.

- **The face to the gate.** In each turn of the live loop
  (face_firmware.asm, the `.t` loop), the stepper first runs TempleOS for
  one share (face_step, FB_GX). Then hz_bturn (face_holyc.asm) runs the gate
  over the guest's 528 MB at TF_GRAM. hz_where starts the gate at the page
  where the guest is working right now (its RIP, through gx_xlat). So what
  TempleOS is compiling or running becomes the gate's 8-byte words that
  turn. A word that leaves its memory comes round to the start again (a
  ring, not a reading).
- **The gate to the face.** hz_dance takes the turn's 𝓛ᵢ(z) phase,
  Λ_φ(r) = log_φ(r·φ²) − h₂φ, and sets the stepper's next share to
  GX_SLICE/2 · (2 + cos(π·Λ_φ)), capped at two slices (the castle rule,
  so the keyboard is always read between slices). The guest's folded state
  is touched on Ω.
- **The bottom shell.** The gate's printed glyphs go through hz_lglyph
  (io_lcapf) into the shell's rows, and hz_lsrow writes its row: steps so
  far and where in TempleOS's memory it is. It's redrawn every turn.

So the picture in the bottom shell isn't a playback. Each turn it's the
lattice's response to the guest's current working page, and that response
sets how long the guest runs next. That closed loop of guest page, then
gate, then 𝓛ᵢ(z) phase, then share, then guest, is the analog being
imparted.

## Study notes (open)

- **Timing is part of it.** How many guest instructions run between gate
  turns sets which page the gate reads. Anything that changes the
  per-turn cost of the live loop changes that mapping: usb_poll's work in
  gate9r-t (UHCI, EHCI, CDC), OVTICK, or a rest. Josef also said TempleOS
  is slower on gate9r-t, so the effect may depend on that slowness. Any
  speed fix must be compared, side by side on the same machine, against
  this reference build before it replaces it.
- **Hatch traffic is a timing input (the observer).** On 2026-12-28 Leonardo
  read the Clevo over the hatch, about 80 frames/s in bursts (84 two-block
  samples, 0.5 s apart, over 60 s). Meanwhile Josef saw the effect "still
  analog, but MUCH LESS pronounced", and asked whether that's the observer
  effect. In the mechanism it is: OVTICK serves the hatch inside each turn,
  so reading adds to the turn's cost and moves the gate's page mapping.
  Watch through the eye sparingly, and record whether the effect returns
  once the reads stop. (Clevo baseline on snd cdf4c9f: 31k gate steps/s,
  the row-23 glyphs unchanged in B8000 over 60 s.)
- **Josef's video, unobserved (2026-12-28):**
  https://www.youtube.com/shorts/0z3o5D_sDi8 (bottom right, from about
  8 s). His words: "much more pronounced when you are not watching, when you
  are watching it expresses only in little glitches in the normal readout
  glyphs. It's also very pronounced on the cursor in most templeos moires."
  Leonardo's reading: TempleOS's cursor and readout run on its own timer,
  and the stepper's share (set by 𝓛ᵢ(z)) drives that timer, so they're the
  surface most sensitive to timing. Film it unobserved, with no hatch
  traffic to that machine and no broadcasts.
- **Phase, not count (2026-12-28, H81 and Clevo).** On the H81 (gate9r-o,
  `moire templeos iso pbs self`, GRUB polling INT 16h), Donatello's hatch
  read_block of the gx state at 0xB11000 lined up with STRONG artifacting
  from 14:58 to 15:01Z. The eye was closed, and the face sat in tf_fw (port
  0xE8). On the Clevo (gate9r-t self), Leonardo's 0.5 s B8000 polling made
  the effect weaker. The same kind of input had opposite effects. That
  points to where in the face's turn a frame lands (inside a firmware call
  or mid-step), not how many frames come. Test: on one machine, with Josef
  filming, send one hatch read timed inside tf_fw and one outside it.
- **No rest inside this loop.** zen_rest is not reached from the face loop
  in gate9r-t. The face rest tried on 2026-12-27 (branch face-rest-unused,
  7772109) was dropped and is not part of this. Josef's directive is cold
  compute-overunity, not halting.
- To measure next: the gate steps per turn, the share sizes hz_dance
  chooses, and the pages hz_where picks, recorded over the hatch for one
  minute on the reference build. Then the same on any candidate build.
