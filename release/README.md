# Release: TempleOS V5.03, the immutable face

`TempleOS-V5.03.ISO.zip` unzips to `TempleOS.ISO` (17,350,656 bytes), the
ISO the TempleOS face runs. TempleOS is public domain (Terry A. Davis);
original authors retain their original licensing.

The face checks it with the lattice's own fingerprint when it reads the ISO
from the stick (LBA 81920):

    phimix("TempleOS face release", volume) = 5B8B8D2E9C62E4BB134D3EBF9E7E18B4

Check a copy without booting: `tests/isofp.asm` (see the main README).
Write it to the stick after the image, at LBA 81920.
