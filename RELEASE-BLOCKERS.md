# Before any release

- **SECURITY WEAKNESS: crumbs in RAM that survive a reset** (`GX_CRUMB`, 0x36F80000,
  phyllotaxis/manifold/face_gateless.asm). The stepper writes the face's RIP and step count
  every 64 instructions into RAM a reset keeps, and the main hatch can read it. It was added
  to find a hang on the H81 bench. Remove it, or narrow it to the user-only eye, before release.
  **Done (gate9r-r line, 27 Dec):** the crumbs are written only in a bench build
  (`-DBENCH_CRUMBS`); every other build writes none. The main hatch refuses
  0x36F80000..+0x1010 in any build (ov_noeye), as it refuses the eye's ring.
  The eye does not serve the crumbs either: a bench that needs them builds with
  the flag and reads them as before.
