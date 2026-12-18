# HDGL-Substrate-RF

One bare-metal x86-64 image built from the HDGL repos: the Router64 boot
chain (BIOS → long mode, no IDT, no rings), and on top of it the substrate
layers as one flat payload. Built with `nasm` and `ld` only.

## Build and run

    make                 # build/hdgl_substrate_rf.img (1 MB raw disk)
    make gate1           # hosted proofs + 18 QEMU hardware profiles
    make gate2           # genome basin + faces, hosted and in QEMU
    make gate3           # soundcard ladder into rf_out.wav (HDA + AC'97, QEMU)
    make qemu            # boot it; serial console on stdio

Write to a USB stick / CF / mSATA (whole device, not a partition):

    dd if=build/hdgl_substrate_rf.img of=/dev/sdX bs=512 oflag=sync

Serial console: first UART found, 9600 8N1, prompt `Router64-RF>`.

## Shell commands added by the substrate

| Command | What it does |
|---|---|
| `ring` | runs Layer 0 (symbolic-machine3 `hdgl.asm`) in full on the console; exit code 161 |
| `f4096` | Layer 1: 19000 FIRE steps in 213-word cells, checks Σ F(k) + 1 = F(n+1), then 19000 WATER steps back to (1,0) |
| `lattice` | Layer 3: seeds 128 slots (φ-hash, GUZ floor), ticks `phi_lattice_tick` until `phi_lattice_consensus` = LOCK |
| `flash` | Layer 4: `ladder_min` FIRE 47 from a boot-entropy seed; walks back 47 WATER steps and checks the charge N is conserved |
| `field` | Layer 2: fixed-point constants check (φ² = φ + 1, sin² + cos² = 1, π digits) |
| `genome [hex]` | Layer 5: the 64³ water-glyph basin (phi_pool_kuramoto, integer only), settle 200 + update 200 from genome_fp (default 5625BA88); prints shells, lock states, Kuramoto bases, d_bits and GENOME64 |
| `c64` | Layer 6: enter the C64 face. Lines go to the face until `exit` |
| `alpine` | Layer 6: enter the Alpine face. Lines go to the face until `exit` |
| `face [settle]` | status of both faces; `settle` runs observe/settle until each face's lattice makes its next UNLOCK→LOCK edge and prints the checkpoint (core / dna / combined φ-hashes) |
| `audio` | Layer 7: find the soundcard (PCI 04:03 Intel HDA, else 04:01 AC'97), reset it, walk the HDA codec (AFG, DAC, ADC, pins); prints what it found |
| `rf cal [44] [ac97]` | Layer 7: plays the S0..S6 calibration ladder (f0 = 187.5 Hz × 2^k, 0.25 s each, after 0.25 s lead-in) at 48 kHz (or 44.1 kHz), 16-bit stereo, through a cyclic DMA ring that is refilled by polling the position register inside the lattice tick loop; PTT = RTS+DTR on the console UART while playing; reports underruns |
| `substrate` | all boot checks (L0, L1, L2, L3, L4, L6) |

### What the faces are

* **C64 face**: a 64 KB guest address space with the C64's hardware contract
  in place: screen RAM `$0400` (screen codes), cursor `$D3/$D6`, keyboard
  buffer `$0277` with count `$C6`, CHROUT vector `$0326`, jiffy clock
  `$A0-$A2`. There is **no 6502 emulator and no Commodore ROM**. The vector's
  work, the keyboard's work and the IRQ's work (jiffy clock) are done by asm
  routines, and a small direct-mode evaluator answers at `READY.`:
  `PRINT`/`?`, `LET`/`A=…`, `POKE`, `PEEK()`, `TI`, `NEW`, `+ - * / ( )`.
  Output follows the vector: `POKE 806,0` silences CHROUT.
* **Alpine face**: a 40x25 console whose boot lines and answers come from the
  face's own phi-lattice (hostname = φ-fold of slots 0..3, as in conscious's
  `lattice_init.sh`). **No Linux kernel, no busybox, no POSIX**: `echo`,
  `hostname`, `uname`, `ls`, `cat /lattice/slots/N`, `cat /run/lattice/state`,
  `clear`, `help`.
* Both are driven unchanged by `face_operator.asm`: keys go in through the
  dialect's input path, the guest is stepped, then observed into the surface,
  `face_genome` → `face_settle` (one `phi_lattice_tick` + consensus) →
  checkpoint on the UNLOCK→LOCK edge.

All Router64 v0.4 commands are unchanged (`help` lists them).

## Gates

| Gate | Status |
|---|---|
| 1 Ring & substrate boot | passes: `tests/gate1.sh` |
| 2 Genome + faces | passes: `tests/gate2.sh` (and Gate 1 still passes with layers 2, 5, 6 in) |
| 3 Audio DMA + carrier | passes: `tests/gate3.sh` (HDA ICH6/ICH9, three codecs, AC'97, 48 k and 44.1 k, 128 MB and 3 GB) |
| 4 RF loopback + SQL | not started |

### Hearing it in QEMU

    qemu-system-x86_64 -drive file=build/hdgl_substrate_rf.img,format=raw -m 128 \
      -serial stdio -display none \
      -audiodev wav,id=snd0,path=rf_out.wav,out.frequency=48000 \
      -device intel-hda -device hda-duplex,audiodev=snd0
    Router64-RF> rf cal

(`-device AC97,audiodev=snd0` instead of the two HDA devices for AC'97.)

See `docs/LAYER_MAP.md` for the file/symbol map and memory map.
