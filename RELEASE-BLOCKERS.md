# Before any release

- **SECURITY WEAKNESS: crumbs in RAM that survive a reset** (`GX_CRUMB`, 0x36F80000,
  phyllotaxis/manifold/face_gateless.asm). The stepper writes the face's RIP and step count
  every 64 instructions into RAM a reset keeps, and the main hatch can read it. It was added
  to find a hang on the H81 bench. Remove it, or narrow it to the user-only eye, before release.
