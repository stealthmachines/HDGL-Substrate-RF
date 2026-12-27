# Versions, top to bottom

Each gate is a branch; the published ones are on GitHub with a `release-gateNN`
tag where one was made. A released gate gets no new commits, with one exception:
the repair of 23 December 2026 (at the end). The summary is each gate's own commit
line, shortened where it ran long.

## The main stages at a glance

| stage | gates | dates (2026) | what changed |
|---|---|---|---|
| 1. One image | Gate 1, 2 | 17 Dec | The HDGL layers as one flat payload behind the Router64 boot chain; field, phi_pool basin and faces in integer asm. QEMU only. |
| 2. Sound as the link | Gate 3, 4, 4c, 4d, 5..5e | 18 Dec | Sound card transport (HDA, AC'97), the octave-ladder modem carrying ZCHG-hole frames, HDGL-SQL store; boots from a USB stick on a real PC; a frame heard through a real cable between two machines (the H81's ALC662). |
| 3. TempleOS, the hatch, carriers | gate6a..6z | 20-21 Dec | TempleOS as a face; Josef's Overlord hatch over Ethernet (0x88B5) so builds go on the stick without Rufus; sealed `say` frames, the carrier waterfall and the zchg:// hdgl:// tunnel; our OS inside TempleOS; the V5.03 ISO pinned in the repo. |
| 4. Keyboard, disks, all hardware | gate7a..7t | 21 Dec | TempleOS gets the keyboard and mouse; HDGL-SQL on any boot disk; the disk and then all hardware through one gate (hw_gate, one census); USB read by this OS; TempleOS's C: kept in HDGL-SQL; the world (MUD). |
| 5. The phyllotaxis tree, rebootable faces | gate8a..8n | 21-22 Dec | Constants grown from (1,0) by addition; the sealable hatch; TempleOS's C: and save/restore so it survives reboots; the black box; the USB keyboard fixed at boot; the installer runs to the end; help as a tree; F12 for the next picture; Ninja Nik. |
| 6. rfOS as a face; one way to join | gate8o..8v | 22 Dec | `moire rfos` as a mutable, rebootable face; face payloads by the fabric loader's rule; devices join by their own self-description and are found by what they say they are; face colours; one clipboard; the world with the Ark. |
| 7. Faces in their own screens | gate8w..9d | 22 Dec | Mutable rfOS with no VT-x, F12 / Shift+F12 / hold, outer shells as slivers; the household's pace; senses; low memory kept below the firmware's EBDA; TempleOS stepped by rfOS itself. |
| 8. HolyC and visitors | gate9e..9i | 23 Dec | HolyC lowered onto the lattice and run from TempleOS's own disc; Josef's opcodes over telnet; TempleOS's Print with its formats and F64; visitors kept apart. |
| 9. F12 on real hardware | gate9j + repair | 23 Dec | Face pictures never read before written; the same fix carried onto gate8w..9i. |
| 10. Online by itself | rfnet (on gate9q) | 24 Dec | `wifi`: any PCI network adapter Linux knows, lent to a stepped Linux face through the gate; `wormhole`: the ark's terminal over it; `wifi hw` and `wifi help`: the survey and the guide, for a machine with no internet ([WIRELESS.md](WIRELESS.md)). |

**Not on GitHub:** gate7m..7t and gate8h..8n exist only in later gates' history and
in the bundles Josef received; GitHub's gate7l and gate8g are followed directly by
gate8a and gate8o. **No commit found** under the names gate4a/4b, gate6c..6v as
branches (gate6c..6f appear as commits inside gate6x's history, gate6k as a branch).

## From Gate 1: one image, then sound as the link

| gate | date | commit | what it added |
|---|---|---|---|
| Gate 1 | 2026-12-17 | `107823c` | layers 0, 1, 3, 4 in one payload, booted by the Router64 chain (Router64-RF>), 18/18 QEMU profiles |
| Gate 2 | 2026-12-17 | `c60f51a` | layer 2 field + layer 5 phi_pool basin + layer 6 faces in integer asm |
| Gate 3 | 2026-12-18 | `fe19819` | soundcard transport, polled DMA (Intel HDA + AC'97), calibration ladder |
| Gate 4 | 2026-12-18 | `f9696a2` | octave-ladder modem carrying ZCHG-hole dOmega packets, HDGL-SQL store |
| gate4c | 2026-12-18 | `4cc4895` | real-PC boot: MBR with BPB gap and active partition (USB sticks boot as hard disks), boot steps on screen |
| gate4d | 2026-12-18 | `bf914fe` | no sound card found: list every PCI function and the chipset's HD Audio disable bit (`audio pci`) |
| gate5 | 2026-12-18 | `e6a38b6` | the real link: line-in capture feeds the same receiver; `rf recv` hears a frame only through the ADC; two QEMUs joined by an audio cable |
| gate5b | 2026-12-18 | `4d0900d` | the H81's own HD Audio (8086:8C20): DMA snooping, CORB/RIRB flushes, every codec tried, the failing step named |
| gate5c | 2026-12-18 | `69361bd` | README: H81 sound works (ALC662), the real-cable test both ways |
| gate5d | 2026-12-18 | `9cf0d89` | build/rf_out.wav removed from the repo |
| gate5e | 2026-12-20 | `3ddaaba` | `rf send n line mic`: one machine plays and records at once; input pin picker prefers rear jacks |

## From gate6a: TempleOS, the hatch, carriers

| gate | date | commit | what it added |
|---|---|---|---|
| gate6a | 2026-12-20 | `94bdacb` | TempleOS as a face: `temple [drive]` hands the machine to TempleOS through the phi-bridge mailbox |
| gate6b | 2026-12-20 | `6bd7640` | Layer 9: Josef's Overlord hatch inside the OS (RTL8168, raw Ethernet 0x88B5, his opcodes, BIOS disk read/write from long mode, remote shell) |
| gate6c | 2026-12-20 | `e8511cc` | hatch fixes from the first H81 try (commit only, no branch) |
| gate6d | 2026-12-20 | `11816c5` | hatch receive ring (8 descriptors); idle line reports the card's state |
| gate6e | 2026-12-20 | `e19df60` | receiver for real cables: per-tone threshold from the preamble (commit only) |
| gate6f | 2026-12-20 | `3813ae1` | capture watchdog: a stalled capture stream restarted once (commit only) |
| gate6k | 2026-12-20 | `aa8bf81` | (branch and tag named gate6k; the commit line says only "gate6k") |
| gate6w | 2026-12-20 | `0016fe6` | `say` reliability: compact sealed frame, Hamming(7,4) per nibble, keeps listening after a damaged copy |
| gate6x | 2026-12-20 | `5c1a79b` | carrier waterfall (84 tones, DQPSK per tone, 14.4 kbit/s) and the zchg:// hdgl:// tunnel |
| gate6y | 2026-12-21 | `2bf3241` | our OS inside the TempleOS face: a second build that TempleOS runs in its own ring 0 |
| gate6z | 2026-12-21 | `28ce034` | TempleOS V5.03 in the repo (release/, pinned fingerprint 5B8B8D2E…) |

## From gate7a: keyboard, disks, all hardware

| gate | date | commit | what it added |
|---|---|---|---|
| gate7a | 2026-12-21 | `19261c6` | TempleOS gets this machine's keyboard and mouse (`moire templeos live`, Scroll Lock returns) |
| gate7b | 2026-12-21 | `883d421` | keyboard and mouse bytes in two queues, keys first |
| gate7c | 2026-12-21 | `d081423` | Scroll Lock no longer closes the hatch |
| gate7d | 2026-12-21 | `2d35a92` | HDGL-SQL on any boot disk (USB stick, AHCI) through the firmware's disk service |
| gate7e | 2026-12-21 | `9f16025` | face keyboard/mouse lines raised again while bytes wait |
| gate7f | 2026-12-21 | `bcdb794` | the boot disk as one storage element of the Omega graph; store, ISO and inner image reach the disk only through it |
| gate7g | 2026-12-21 | `6449735` | key/mouse lines re-raised every 32 ticks, only once TempleOS runs its own interrupt controllers |
| gate7h | 2026-12-21 | `f2add62` | a disk request is a transform applied in the HDGL-fabric way |
| gate7i | 2026-12-21 | `5e70d17` | the Omega graph read as the genome (`genome omega`) |
| gate7j | 2026-12-21 | `5914e61` | hatch starts clean after a warm reset; a remote line runs once |
| gate7k | 2026-12-21 | `11a6b50` | all hardware of the global lattice: hw_gate.asm, one census and one transform for every port, MMIO and firmware call |
| gate7l | 2026-12-21 | `a1543f8` | README status (published tip; `6267504` is the gate7l commit beneath it) |
| gate7m | 2026-12-21 | `7fb5a49` | USB keyboards and mice read by this OS through the gate (not on GitHub) |
| gate7n | 2026-12-21 | `2f777f8` | the USB controller joins at boot; the boot stick served by this OS (not on GitHub) |
| gate7o | 2026-12-21 | `86f1283` | TempleOS's own C: kept in HDGL-SQL; private mutable faces get an address (not on GitHub) |
| gate7p | 2026-12-21 | `e7b8c0a` | every core a host of the lattice's 64 rooms (not on GitHub) |
| gate7q | 2026-12-21 | `a391300` | the world, a MUD front for the private faces (not on GitHub) |
| gate7r | 2026-12-21 | `0101ed0` | hardware abstracted away from faces and the world (not on GitHub) |
| gate7s | 2026-12-21 | `a9be912` | every disk one storage transform (USB stick, SATA on AHCI) (not on GitHub) |
| gate7t | 2026-12-21 | `32dbdb1` | disks matched with no firmware call to non-boot disks (not on GitHub) |
| gate8a | 2026-12-21 | `2371d91` | constants grown from (1,0) with no mul/div (phyllotaxis/core.asm), Sigma_Omega identity |

gate8a to gate8g each have one later `-usbkeys` commit on GitHub (the USB keyboard
fix of gate8i carried back, 22 Dec): gate8a `b24b10d`, gate8b `cda7c84`, gate8c
`e909af1`, gate8d `59eee5a`, gate8e `aee3322`, gate8f `75fec1a`, gate8g `fbe34e8`.
gate8d's own commit is not in this repository's local history; only its `-usbkeys`
tip is known here.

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
| gate9k | 2026-12-23 | | | `moire templeos let`: TempleOS's ISO let be, its bytes into the L_i(z) gate as they are, every glyph shown page by page; `moire templeos both`: the stepper and the gate at the same time, 𝓛ᵢ(z) on the status row; the stepper reaches TempleOS's desktop (FCOMI flags) |
| gate9l | 2026-12-24 | | | `moire templeos both` full size, keyboard and mouse until Scroll Lock, no page holds; the hatch answers during it |
| gate9m | 2026-12-24 | | | `moire templeos self`: TempleOS compiles itself under the stepper while the L_i(z) gate takes its words from TempleOS's own memory |
| gate9r-m | 2026-12-27 | | | `cores` cool in wu wei form (FIRE, WATER, EARTH, WIND in their own 768-bit cells, checked every step, folded into Omega every 65536 steps); `picture omega [secs]`: the live Omega on the graphics card as a Spiral8 field, 640x480, 16 colours; build/gate9r-m.zip |
| gate9r-n | 2026-12-27 | | | `picture omega` writes only what changed (the last frame's dots taken back, the new laid down; nothing while Omega is still); build/gate9r-n.zip |
| gate9r-p | 2026-12-27 | | | gate9r-l joined to gate9r-n: `usb ehci` and `usb uhci` (rfOS's own USB layer for older chipsets: the boot stick over EHCI, keyboards and mice over UHCI, schedules only while there is work); `wifi`: the key typed as dots and never kept, `exit`, a USB adapter lent on Intel xHCI, the Proxmox-strip-mined pack as core and auxiliary; build/gate9r-p.zip |
| gate9r-r | 2026-12-27 | | | the waiting loops in the cool form (basin/zen_rest.asm): the prompt and the hatch rest with `hlt` until the timer, a key or the network card rings; idle host CPU in QEMU 100% to under 1%; build/gate9r-r.zip |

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
