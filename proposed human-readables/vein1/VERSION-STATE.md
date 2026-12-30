# Version state — gate9s-c

## What the checked-in chronology establishes

`docs/VERSIONS.md` gives a detailed chronology from Gate 1 through `gate9r-p`, followed by a repair record for the December 23 face-picture initialization fault. Its overview also names the wireless `rfnet` work on `gate9q`.

The checked-in detailed chronology does **not** extend through the later `gate9r-t`, `gate9r-z`, or `gate9s-c` integration. Those later states must not be silently inserted into the older table as if the existing document already records them.

## Verified high-level chronology from `docs/VERSIONS.md`

| Period | Recorded development |
|---|---|
| 2026-12-17 | Gate 1: Router64 boot chain and initial flat payload; Gate 2: field, basin, and face layers. QEMU profiles recorded. |
| 2026-12-18 | Gate 3 audio DMA paths; Gate 4 octave-ladder modem and HDGL-SQL; Gate 5 capture/receive path and QEMU audio-cable work; H81 ALC662 real-cable record appears in the chronology. |
| 2026-12-20 to 21 | TempleOS face, Overlord Ethernet hatch, sealed `say` frames, carrier waterfall, named tunnel, and guest OS inside the TempleOS face. |
| 2026-12-21 | Keyboard/mouse, disk path, hardware census, USB, TempleOS C: persistence, and world-address work. |
| 2026-12-21 to 22 | Phyllotaxis tree, persistent faces, save/restore, black-box records, help tree, screen navigation, and Ninja Nik. |
| 2026-12-22 | rfOS mutable face, nested face screens, face navigation, and gateless stepping. |
| 2026-12-23 | HolyC lowering, TempleOS `Print` support, visitor separation, and real-hardware F12 repair. |
| 2026-12-24 | Wireless `rfnet` work is recorded as being on `gate9q`. |

The table above is a compressed index, not a substitute for the source chronology.

## Later integration evidence

The saved branch-history record for the December 29 release describes these integration elements:

- Merge of the `gate9r-x-uefi` line, including the fw0.1 ROM and UEFI door.
- Integration of the Ark hatch work, with the wormhole region at LBA 1392 for 64 sectors.
- A rebuilt `release/fw/esp.img` from the newer `RFOSX64.EFI`.
- An `analog-qemu` rider and corresponding library entry rebuilt for the release.
- A `gate9s-c` release archive and installer/library updates.
- Burn-Stick shelf-fetch behavior with recipe/file size and SHA-256 checking, plus mirror handling.
- UEFI symbol-placement compatibility checks through `tools/fw/same_syms.py`.

These details should be expanded in `docs/VERSIONS.md` only after the exact merge commits, release artifacts, and current tree are cross-checked. This assembly does not invent missing gate commit IDs.

## Required chronology repair

Add a new dated section after `gate9r-p`, not a rewrite of earlier history. It should include separate entries for:

1. `gate9r-t` — only changes supported by that branch's source and release evidence.
2. `gate9r-z` — only changes supported by that branch's source and release evidence.
3. `gate9s-c` — merged firmware/UEFI, hatch/fabric, release packaging, and installer/library integration.
4. The December 30 documentation-only branch tip, commit `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`.

Do not infer that every feature inherited from an ancestor remains enabled in every `gate9s-c` build. Confirm the build flags and package contents.
