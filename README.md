# HDGL-Substrate-RF

One bare-metal x86-64 image built from the HDGL repos: the Router64 boot
chain (BIOS → long mode, no IDT, no rings), and on top of it the substrate
layers as one flat payload. Built with `nasm` and `ld` only.

## Build and run

    make                 # build/hdgl_substrate_rf.img (1 MB raw disk)
    make gate1           # hosted proofs + 18 QEMU hardware profiles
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
| `substrate` | all four checks |

All Router64 v0.4 commands are unchanged (`help` lists them).

## Gates

| Gate | Status |
|---|---|
| 1 Ring & substrate boot | passes: `tests/gate1.sh` |
| 2 Genome + faces | in progress |
| 3 Audio DMA + carrier | not started |
| 4 RF loopback + SQL | not started |

See `docs/LAYER_MAP.md` for the file/symbol map and memory map.
