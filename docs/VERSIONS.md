# Versions, top to bottom

Each gate is a branch. A released gate gets no new commits, with one exception:
the repair of 23 December 2026 (below). Gates before gate8b are in the history of
gate8b and are described in the README sections on layers 1 to 9.

The summary is each gate's own commit line, shortened where it ran long.


## From gate8b: Rebootable TempleOS, its C: and the hatch

| gate | date | commit | repair | what it added |
|---|---|---|---|---|
| gate8b | 2026-12-21 | `c2d0fbf` |  | Temple C: written to its table once writes go idle (TempleOS sends no FLUSH CACHE); SET MAX ADDRESS accepted |
| gate8c | 2026-12-21 | `e999bd3` |  | sealable Overlord hatch (overlord seal &lt;secret&gt;, off by default), tag = phimix(K_64,secret,Sigma_Omega) over frame+seq; ovseal test vectors |
| gate8e | 2026-12-21 | `ffe64f9` |  | ATA trace of what TempleOS says to its C: (moire templeos disk trace [clear]) |
| gate8f | 2026-12-21 | `edda857` |  | rebootable Temple (moire templeos save/restore to LBA 115808+, bound to Sigma_Omega, phimix-checked); absent slave reads 0 so C: mounts |
| gate8g | 2026-12-21 | `627a607` |  | README: devices join through what they natively sense and emit |
| gate8h | 2026-12-21 | `9232cd9` |  | a type round never holds the core (C: written out 512 rows per round, hatch answered between statements); black box of the face and its C: in RAM and on the stick (LBA 121760/121776), moire templeos … |

## From gate8i: Keyboard, store speed, installer to the end

| gate | date | commit | repair | what it added |
|---|---|---|---|---|
| gate8i | 2026-12-22 | `d1c8b5f` |  | USB keys close the boot hatch (keyboard works without a PS/2 press); store moves whole sectors straight, 64 per disk call, read-modify-write only for partial sectors |
| gate8j | 2026-12-22 | `5aca44b` |  | hatch log in RAM kept through a reset (overlord last: frames obeyed, heartbeats, last 16 frames, waiting or serving at the reset); receive ring rebuilt after ~2.5 s with no frame, timed by TSC … |
| gate8k | 2026-12-22 | `c7f2721` |  | moire templeos screen shows exits by reason since the last look, the last port and its direction, and the code bytes at the face's RIP |
| gate8l | 2026-12-22 | `51e62d8` |  | help as a tree (help &lt;branch&gt;), view [console/templeos] and F12 for the next picture (console, then each face with a screen) |
| gate8m | 2026-12-22 | `7e4813a` |  | the CD channel's absent slave reads status 0 (TempleOS polled 0x177 forever after a CD reset); the installer runs to Reboot Now |
| gate8n | 2026-12-22 | `a9c508e` |  | C: in the block store by one signed root, TempleOS boots from its C:, the store refuses what does not fit; games: Ninja Nik |

## From gate8o: rfOS as a face; devices join one way

| gate | date | commit | repair | what it added |
|---|---|---|---|---|
| gate8o | 2026-12-22 | `1f64dec` |  | game is the same word as games; moire rfos: rfOS as a mutable, rebootable face with its C: in the block store |
| gate8p | 2026-12-22 | `9fabb36` |  | face payloads by the fabric loader's rule (moire templeos payload, moire rfos payload: chunks named and kept once, one root, Pluck to Lock); store clock and time reads through the one gate; one-gate … |
| gate8q | 2026-12-22 | `036501b` |  | the rfOS face's field survives a reboot (moire rfos field save: its cells kept once in the block store under one root, one HDGL-SQL row; read back on open) |
| gate8r | 2026-12-22 | `f804af3` |  | every device joins the same way: the census reads each one's own self-description (class, windows sized, capability list) and folds it in; hw shows the join, no record per device; payload room 288 … |
| gate8s | 2026-12-22 | `f8f68f2` |  | one way to find a device, by what it says it is (hw_find, class code): disk, USB, sound and the hatch's network card no longer each scan the buses |
| gate8t | 2026-12-22 | `e734879` |  | each face its own colours (immutable rfOS green on black, yellow cursor; mutable rfOS white on blue, cyan cursor); one clipboard across faces: left drag or double left click selects, right click … |
| gate8u | 2026-12-22 | `f58a98b` |  | face colours in sequential order at each face's creation: the n-th of the 16 text x 16 background x 16 cursor combinations that read well (luma apart), no cap on faces; blink off so all 16 … |
| gate8v | 2026-12-22 | `d20cf26` |  | the world upgraded with the Ark, native to the world |

## From gate8w: Faces in their own screens: F12, Shift+F12, slivers

| gate | date | commit | repair | what it added |
|---|---|---|---|---|
| gate8w | 2026-12-22 | `1714c70` | `b7e0d85` | mutable rfOS a face of this rfOS with no VT-x, each face its own F12 stop; the household's pace; words kept whole |
| gate8x | 2026-12-22 | `f3097be` | `68d2125` | Shift+F12 steps into nested faces; F12 goes round one level |
| gate8y | 2026-12-22 | `2b8f808` | `0bc9781` | the household keeps with whoever talks to them, for the hour |
| gate8z | 2026-12-22 | `643bffd` | `f8d28e3` | F12 tap, Shift+F12, hold for full screen; greater shells as slivers at the bottom; every device a sense of the one lattice (senses) |
| gate9a | 2026-12-22 | `b724e91` | `53be557` | low memory kept below the firmware's EBDA (gate8z reached it and the H81 lost its stick); the build refuses to grow past it; senses keeps the first frame's words |
| gate9b | 2026-12-22 | `f3c2cbe` | `f3d0c54` | a world line that came by cable is answered by cable; a visitor's look no longer hears the store open (nor its secret) |
| gate9c | 2026-12-22 | `77c4e9e` | `db8e18d` | the shell runtime's last 47 port touches go through the hardware gate after the census; README |
| gate9d | 2026-12-22 | `9429a36` | `6554eb9` | README: gate9d, TempleOS stepped by rfOS itself |

## From gate9e: HolyC and TempleOS's Print on the lattice; visitors over telnet

| gate | date | commit | repair | what it added |
|---|---|---|---|---|
| gate9e | 2026-12-23 | `e1dfe2b` | `d88e6da` | HolyC on the lattice: moire templeos holyc lowers HolyC to L_i(z) gate words and runs them on 768-bit Z[phi] cells; T: read from TempleOS's RedSea with its LZW; host twin tools/holyc_to_lz.py and … |
| gate9f | 2026-12-23 | `dbc4560` | `0f424f5` | HolyC over telnet: Josef's EXPORT (0x09), COPY/ADD_CELL/SUB_CELL (0x0A-0x0C, source in byte 1), wind_export_4096 and the SAY1 ring; world-line seed / exec+ / exec / run with bounds; … |
| gate9g | 2026-12-23 | `71444a8` | `7c766f4` | TempleOS's Print on the gate: Josef's PRINT at 0x17 with TempleOS's formats (width, -, 0, *, precision, ',', t, h?/h&lt;n&gt;; d u x X b B c C) read as Kernel/StrPrint.HC reads them; 'x' char constants and … |
| gate9h | 2026-12-23 | `222b882` | `2805b47` | F64 in Print, Print.HC from top to bottom |
| gate9i | 2026-12-23 | `829177b` | `42d23a0` | visitors kept apart, and the telnet loop run end to end |

## From gate9j: F12 on real hardware

| gate | date | commit | repair | what it added |
|---|---|---|---|---|
| gate9j | 2026-12-23 | `c1655f0` |  | F12 and moire rfos on real hardware |

## The repair of 23 December 2026

gate8w gave each mutable face its own screen, kept as a picture in RAM at
0x0E480000. Three places read a picture's bytes before anything had written them.
QEMU starts with zeroed RAM, so every QEMU test passed. On a real PC, RAM holds
whatever was there at power-on:

1. F12 out of TempleOS put back a console picture that was never saved: random
   tiles, then a crash at the next prompt (the prompt address came from the same
   bytes).
2. A new face drew the outer shells' slivers by following its parent links before
   its own parent had been written: `moire rfos` hung on a green screen.
3. The console picture's row count was never set, so F12 cleared 25 minus a random
   number of rows, a huge count, straight through RAM: a restart.

gate9j fixes all three: a table of the pictures really saved, the console saved
before TempleOS covers it, a face's parent written before it is used, and the row
count held to 25. The same change is one commit on top of each of gate8w to gate9i
(the repair column). gate8w to gate8y have only the first fault and get only its
part. gate8z to gate9d keep the table just past the pictures, since they lack the
cleared high-memory area that gate9e added. The release tags stay on the original
commits.

Tested: each repaired gate in QEMU with random bytes written over the pictures
first (unrepaired gate9i crashes that way), and gate9c to gate9i on the H81 Pro BTC
(moire rfos, F12, F12, moire templeos, F12, F12, no restart).
