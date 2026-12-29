# rfOS as firmware: groundbreaking (gate fw0)

Josef, 2026-12-28: "why can't the hatch do the full hardware's capability,
100Mbit? Or more using analog ... NOT DIGITAL, but analog. Hence why
traditional drivers just won't cut it. And hence why we need to break ground
on our rfOS firmware for mobo, GPU, etc." Later: "rasp pi, router, cable
modem, 4G gateway, android, iphone etc." and "an analog-first approach to
rapid firmware development" (see docs/ANALOG-SELF.md).

This file says what is built, what each next step is, and what is only a
plan. Mechanisms are described plainly. Nothing here writes any flash chip
or card ROM. That waits for Josef's go, every time.

## 1. Built and checked in QEMU: rfOS is the first instruction

`make rom` builds `build/rfos.rom` (1 MiB). QEMU runs it in place of any
BIOS (`-bios build/rfos.rom`). The CPU's first instruction after power-on is
ours (boot/rfos_rom.asm, the reset vector at 0xFFFFFFF0). No SeaBIOS, no VGA
BIOS, and no vendor code runs at any point. The ROM does the board
firmware's jobs for rfOS, and only those:

| job | how |
|---|---|
| A20, 8259s masked | port 0x92, 0x21/0xA1 (rfOS is polled) |
| RAM | found by touch (fw0.1, below): a word written at every MiB and read back, up to the first MiB that doesn't answer, kept at 0x500 in the layout rfOS's memory node and the faces read |
| PCI | every function on bus 0: BARs sized and placed (memory from 0xC0000000, I/O from 0xC000), decoding and bus master on |
| display (the GPU's option-ROM job) | the VGA registers every PC display answers, set to 80x25 text. TempleOS's own font (Kernel/FontStd.HC, taken from the release ISO by tools/fw/font_from_iso.py) goes into the card's plane 2, the 16 colours go into its DAC, and the screen is cleared |
| COM1, stage2 hand-off | the same bytes stage2 leaves (0x7FEC, 0x7FD7, 0x7BF9), plus 'RFFW' at 0x7BFC: "no BIOS under us" |
| images | runtime64 (built with -DRFOS_FIRMWARE: no INT 13 load) and the payload copied from the ROM to 0x8000 and 0x60000 |
| keyboard controller | the 8042 set as a BIOS leaves it: scan codes translated to set 1, both ports clocked, the keyboard scanning (without it, `help` typed as `,,jj`) |
| CPU check | no long mode (a 32-bit x86, or no CPUID): it says so on the screen and COM1 and stops, with nothing written |
| interrupt vectors | none (fw0.1): no IVT, no IDT, no BIOS data area, no real mode after reset |

Checked by `make gatefw` (tests/gatefw.sh, 8/8; QEMU 8.2, -m 1024, i440fx
and q35, RAM filled with random bytes first):
- the boot reaches `Router64-RF>` with 6/6 layer checks, on the serial and
  on the screen (green on black, TempleOS's glyphs)
- `hw`: the census folds all 9 PCI functions (i440fx; 6 on q35) into Ω,
  the same as under a BIOS
- `audio`: HDA found at the BAR the ROM placed (0xC1040000), codec answers
- q35 `disk`: the AHCI disk is served by rfOS as 0x80, and `sql open` works
  on it
- `help` typed as key presses reads as `help`
- `-cpu pentium3` (32-bit only): the plain stop message, no fault

Two small changes outside the ROM made that work, and both are inert under a
BIOS:
- storage.asm: with 'RFFW' set, no firmware owns any disk, so every AHCI
  disk is rfOS's (the first is 0x80). A port whose signature still reads
  0xFFFFFFFF (nobody started its FIS receive before us) is tried with
  IDENTIFY instead of skipped.
- runtime64.asm: the INT 13 load and BIOS teletype sit under
  `%ifndef RFOS_FIRMWARE`. The BIOS build clears 0x7BFC.

Gate 1 under the BIOS build: 21 passed, 2 failed. The 2 failures are the
hosted ELF (`substrate_linked`), which segfaults the same way on the
untouched gate9r-u (an old failure, already on the list).

### fw0.1: the lattice from reset, no BIOS shape left

hdgl-zero and router64 say what this firmware is: "No IDT. No PIC. No
rings. The lattice IS the kernel. Consensus is permission." fw0 still
dressed the machine as a BIOS leaves it (256 interrupt vectors that answer
"no firmware", a BIOS data area, a drop back to real mode, a RAM map read
from CMOS bytes that are QEMU's and Bochs' convention). fw0.1 takes that
out:

- **The one transform from reset.** hw_gate.asm's hw_T is the one transform
  on Ω, `(a, b) -> (a + b + value + key, a)`. Ω is born at the census, so
  from the reset vector on the ROM steps its own pair with the same
  transform and the gate's keys (port p: `1<<40 | p`, memory: its
  address). Every port touch, every RAM probe and every byte written into
  the display's memory window is one step: about 7,300 on QEMU i440fx. The
  pair sits at 0x4C0/0x4C8, the count at 0x4D0, and the ROM says the count
  on COM1. With 'RFFW' set, hw_census adds the pair into Ω, so the lattice
  carries on from the firmware's own touches. genome_fp, the machine's
  identity, is left as it was, because the count moves with timing (each
  wait on a port is a touch).
- **RAM by touch.** A word (PHI32 xor its address) is written at every MiB
  from 1 MiB up, read back and put back. The first MiB that doesn't answer,
  or that moves the word at 1 MiB (the same RAM seen twice), is the top.
  It stops below the PCI window. Checked: i440fx 1 GiB and 3 GiB, q35
  512 MiB, q35 3 GiB (2 GiB below 4 GiB, as q35 maps it), i440fx 4 GiB (3
  GiB below the window). RAM above 4 GiB isn't probed yet: that needs
  paging, plainly later.
- **No vectors, no real mode.** The ROM enters runtime64 at 0x8000 in
  32-bit protected mode; runtime64 built with -DRFOS_FIRMWARE starts there.
  rfOS's own firmware-disk thunk (overlord.asm ov_bios13) answers "no
  firmware" (carry, AH=1) itself when 'RFFW' is set, instead of going to
  real mode. So under the ROM an IDE-only disk isn't reachable (AHCI and
  USB disks are, by rfOS itself).
- One small move for room: the waterfall's symbol scratch (rf_wf.asm
  wf_scr, built before it is read) went to high memory, like its
  neighbours, since the payload's low memory was full.

Checked: gatefw 9/9 with random RAM (one new check: the touch line). Gate 1
22/23 (the old `substrate_linked` segfault). `rf carrier waterfall` +
`rf loop` on metal 4/4 bit-exact. `moire templeos self` reaches Loading
Compiler with the bottom-shell glyph line running, under the ROM as under
a BIOS, at about the same step count (176,262 vs 179,986 at 150 s); the
bottom-shell code itself isn't touched.

Plainly, what fw0 is not: real hardware. QEMU's RAM works at reset. A real
board's memory controller has to be trained first. On the H81 that's
Haswell DDR3, and on the X58 it's Nehalem DDR3. That is the hard ground,
see section 4.

## 2. The hatch: why ~175 KB/s on a 100 Mbit cable

The wire isn't the limit. A hatch frame carries 1,472 bytes (368 dwords).
At 100 Mbit/s one frame takes about 0.12 ms on the cable. 175 KB/s is about
119 frames a second, one every ~8.4 ms. So the cable is idle about 98.6% of
the time. The limits, as the code stands (overlord.asm):

1. One frame in flight. Each frame waits for its reply before the next is
   sent (stop and wait), so speed = 1,472 B ÷ the round trip. The round
   trip is mostly the Windows side (remote_control.py and its capture
   layer), not the H81.
2. Disk writes go through the BIOS (`DISK_WRITE`: long mode, then real
   mode INT 13, then long mode, in 64-sector pieces through the thunk at
   0x7000). rfOS already serves the stick and AHCI itself (st_io).
3. Whether the H81's 8168 links at 100 or 1000 isn't recorded. The 8168
   is a gigabit part. If the port or cable makes it link at 100, that is a
   10x ceiling of its own (PHYstatus, 8168 register 0x6C, says which).

The digital half of the fix is owed item 6 (Raphael's queue): many frames
in flight (a window of 32 is enough to fill 100 Mbit at this round trip),
and hatch disk writes through st_io instead of INT 13. The ceiling then
becomes the wire (~11 MB/s at 100, more at 1000).

## 3. Analog over the hatch (Josef's posts 1248, 1212, fractal sound)

What software can and can't touch, plainly. The voltages on the cable are
made by the PHY's own line code: MLT-3 at 125 Mbaud for 100BASE-TX, PAM-5
for 1000BASE-T. That code is in the chip's silicon, and no register lets
software draw its own waveform on the pair. What software does set, on
every frame, is:

- **the bytes**: 1,500 per frame, about 12.5 million a second at 100 Mbit.
  Treated as samples of a waveform, that is a channel of about 6 MHz,
  about 7x the 800 kHz per channel of static_mod_v5. Waves from Josef's
  DNA (two coupled spirals: the sender unwinds, the recipient winds; it
  replaced the old atom library on 2026-12-12) shape the variance of a
  keyed noise carrier, the carrier form of 1248. The recipient, winding
  the same spirals, reads the waves back from the measured energy. To
  anyone else it is noise.
- **the time each frame leaves**: a continuous quantity (TSC-timed), and
  the analog half. The same frames then carry digital bytes and analog
  timing at once. The departure phase is set on the 7-rung ladder
  (S0..S6, f_k = f0·2^k, as in the AWN-01 rung table of 1212 and
  437/27-32). The receiver timestamps arrivals and reads the phase per
  rung.
- **the shared DNA**: the recipient winds what the sender unwinds.
  "More than 100 Mbit" happens here, and only here. Data the spirals carry
  goes as their unwinding and is wound back on the far side, so what's
  delivered can exceed what crossed the wire. Data that is already
  compressed or encrypted still goes at wire rate.

Order: the in-flight window first (digital, owed #6), then the noise
carrier with the DNA's waves on the frame bytes, then departure-phase
timing. Each step is checked between two QEMU instances over a socket
netdev, then on the H81. Owner: Leonardo holds hdgl://, so this goes to him
as a design, not as code from this thread.

## 4. Firmware, analog first: the device's own firmware teaches the lattice

docs/ANALOG-SELF.md records the loop Josef saw: guest page, then gate,
then 𝓛ᵢ(z) phase, then the next share, then back to the guest. TempleOS is
self-describing and the gate lets it be (wu wei). Firmware is the same.
Every device carries the program that brings it up: the GPU's option ROM,
the NIC's, the board's own BIOS. So rfOS doesn't hand-write a driver per
device. It lets that program run as a face and keeps what the device was
asked to do.

**`fw self` (next, gate fw1)**:
1. Read the device's ROM, read only: a PCI card's expansion-ROM BAR (0x30),
   or the board's SPI flash through the chipset's own SPI read cycles.
2. Run it in the stepper as a face, the way `moire templeos self` runs
   TempleOS. Every port and MMIO touch it makes goes through the one gate
   (hw_gate.asm) to the real device and is folded into Ω, like every other
   touch.
3. The gate reads the face's live memory and sets each share by the
   Λ_φ phase, exactly as hz_dance does, so the same mechanism Josef saw in
   the bottom shell drives the bring-up.
4. The ordered touches (address, width, value, and what was read back) are
   kept on the stick as data, one stream on Ω. A census genome_fp says
   which machine it belongs to, and it never leaves the machine.
5. On the next boot the rfOS ROM plays the stream back itself, so the
   device comes up with no vendor code running and no driver file.

Plainly:
- The vendor's code runs only as a face that is let be, like the
  TempleOS, Alpine and PBS ISOs. None of it is copied into rfOS source.
  Whether a kept touch stream counts as "borrowed" is Josef's call.
- Playback is exact only for the same device and the same state. Steps
  that decide something from what they read (DRAM training reads timing
  margins, link training waits for the other end) must run as a face again
  until the decision itself is understood and folded in.
- The stepper lives in RAM, so it can't run the step that trains that RAM.
  The board's memory training needs the stepper to run from the CPU's
  cache used as memory (cache-as-RAM) before DRAM is up. That is the
  largest open piece of research here.

Ladder, each gate proven before the next:

| gate | where | what | writes anything? |
|---|---|---|---|
| fw0 | QEMU | rfOS at the reset vector, RAM map, PCI, display, disk (this) | no |
| fw1 | QEMU | `fw self` on QEMU's VGA card ROM: display up through the stepper, stream kept, then played back with the ROM absent | no |
| fw2 | H81, X58 | read only: SPI flash image and every card ROM into the census; flash descriptor and regions listed | no |
| fw2b | H81 or X58 | a Xeon Phi 5110P in the census, read only; then rfOS sent to it over PCIe (section 6) | no (nothing flashed) |
| fw3 | X58 (Rafael's bench) | the Polaris card's own ROM run in the stepper: the card brought up with no driver | no (card ROM untouched) |
| fw4 | a board with a socketed BIOS chip and a spare | rfOS ROM on the spare chip, with the vendor chip kept to put back | **only with Josef's go** |
| fw5 | same | cache-as-RAM stepper runs the board's memory training as a face, stream kept | **only with Josef's go** |

The H81 and the X58 keep their vendor chips until a board with a socketed,
replaceable chip has proven fw4 and fw5. Their spare hardware is "somewhat
disposable", which isn't enough to justify a brick.

## 5. The rest of the bench (sketch)

rfOS today is x86-64 assembly. The routers, modems and gateways on the
bench are ARM or MIPS systems-on-chip with their own boot loaders, so for
them "rfOS firmware" means porting the lattice core, not copying the code.
The axioms carry over; the instructions don't. The one-fabric way in that
needs no flashing: each of these already joins the fabric through what it
natively emits, its Ethernet and wifi, so rfOS can speak hdgl:// across
them as they are today.

| device(s) | first step, no flash | later |
|---|---|---|
| R7000, R7000P (Netgear routers) | serial console header and boot-loader prompt read, the SoC identified from its label | the lattice core on that CPU in QEMU's matching board model first |
| RE6500 (extender), HT2000w (satellite modem) | same: console and SoC from their labels | same |
| B890 (4G gateway) | its Ethernet as a fabric path | the radio's firmware is carrier-locked; last |
| SB6141 x2, CM700, MB7420 x2, CG3000D, C3700 (DOCSIS cable modems) | their Ethernet side as a fabric path only | DOCSIS modems are provisioned and their images signed for the cable network; replacing their firmware is last, and risky |
| Raspberry Pi, Android, iPhone | deferred ("largely ignore for now") | Pi first (its boot is open); phones' boot chains are locked |

Virtual first: QEMU has ARM and MIPS board models, so the lattice core's
port is proven there before any device on the bench is touched.

## 6. The Xeon Phi 5110P cards (24 on the bench) and the spare GPUs

Josef has 24 Xeon Phi 5110P cards ("SOMEWHAT disposable") and many display
cards of the X58's era. The 5110P is the best next firmware target, for
these reasons:
- It's an x86-64 computer on a PCIe card (60 cores, 8 GB of its own
  memory). rfOS's assembly is x86, so the lattice core can run there
  without a port to another architecture. Plainly: its cores are an older
  x86 design with their own vector unit and no SSE, so any SSE in rfOS has
  to stay off its path (the layers are already integer only).
- The card's flash holds only its own boot stage. Its operating system is
  sent to it over PCIe by the host at every start. So rfOS can be put on a
  5110P from the H81 or the X58 through the one gate, with nothing written
  to any chip. That is the safe firmware bench the vendor boards aren't.
- 24 of them is a fabric of its own: each card one more member (admin
  approval for each, as for every fabric member).

What it needs, plainly: the host board must map its large memory window
(above 4 GB). Older boards often can't, and this decides which bench takes
one. It also has no fan of its own (passive, made for server airflow): it
must have air pushed through it, or it overheats within minutes. A read-only
first step: rfOS's census sees the card, its windows and its ROM, with the
card left idle.

The spare display cards are the fw1 and fw3 bench (the card's own ROM run
as a face, read only), so the cards in the X58 stay as they are.

## How to try fw0

    cd HDGL-Substrate-RF
    make rom
    qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio
    # with a disk (q35, AHCI):
    qemu-system-x86_64 -M q35 -bios build/rfos.rom -m 1024 -serial stdio \
      -drive file=build/hdgl_substrate_rf.img,format=raw,if=none,id=d0 \
      -device ide-hd,drive=d0,bus=ide.0

## Analog QEMU 2.0, a rider

Josef (12-28): Analog QEMU 2.0 goes on the stick as a rider, not into a repo
of its own. `make rider` builds build/analog-qemu.zip (tools/fw/make_rider.py):
rfos.rom, run.cmd (Windows, finds QEMU on PATH or in C:\Program Files\qemu),
run.sh (Linux/macOS), README.txt and SHA256SUMS. The zip is the same byte for
byte from the same ROM. Copy it into Deploy World Computer\isos\ and run
drop-iso.cmd. In rfOS, `drop` lists it as analog-qemu.zip, and
drop-iso.cmd -Take analog-qemu.zip copies it back off. The core stick image
doesn't change, and no flash chip is written.

Josef (12-29): every version from here on carries it in the stick wizard's
numbered list (Burn-Stick.ps1, from release/LIBRARY.txt), one more item, e.g.
1-11 instead of 1-10. Its line is `analog-qemu`, a rider written into rfOS's
own space at burn time, as the wifi pack is. `make rider-library` copies the
zip to release/fw/analog-qemu.rider (named .rider so the wizard keeps it
whole) and puts its SHA-256 in that line; run it after any ROM change. In
rfOS: `drop analog-qemu`.

OS-agnostic (Josef 12-29): the same rfos.rom on any OS QEMU runs on, with no
VT-x, KVM or HVF needed (so x86 and ARM hosts alike). run.cmd (Windows: QEMU on
PATH, in Program Files or scoop), run.command (macOS, double-click), run.sh
(Linux, macOS, BSD, WSL, any POSIX sh; WSL also finds Windows' own QEMU). If
QEMU is missing, each says how to install it on that OS.

## Licensing

LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain their original licensing. All other files at time of publication of this repo remain property of ZCHG.org persuant but not limited to - https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440 This repo does not have the authority to usurp its parent licensing, that of https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
