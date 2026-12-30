# Version-to-code and build matrix

## Revision identity

| Item | Value |
|---|---|
| Target branch | `gate9s-c` |
| Published vein4 documentation commit | `b3c7a79737a75b37d53ac618a7b98ac61be2fff4` |
| Code audit base | `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf` |
| Runtime source blob | `af6f40af6a3fb96d33a35c47a7012b8951edea5b` |
| Payload source blob | `27b864cde188390eaf378e509c590aef358fcae2` |
| Makefile blob | `c113c0ece64bdc4d258198cdfc8dfd4d5328fb21` |

The vein4 publication changes documentation only; its code audit remains pinned to the parent implementation revision. The current branch head is not mislabeled as the source revision.

## Build families visible in Makefile

| Build family | Source/defines visible in build rules | Boundary |
|---|---|---|
| Default metal payload | `HDGL_METAL`; optional `NO_OVERLORD` and strand mask | Main bare-metal payload family |
| BIOS boot image | BIOS runtime and payload assembled/packed for the boot chain | Not the reset-vector ROM |
| rfOS ROM | Runtime with `RFOS_FIRMWARE`; ROM top and payload packed by `tools/fw/pack_rom.py` | 1-MiB ROM artifact; QEMU firmware path |
| rfOS UEFI | Runtime with `RFOS_FIRMWARE` and `RFOS_UEFI`; payload with `HDGL_METAL -DRFOS_UEFI`; EFI wrapper and framebuffer | Separate EFI application, not equivalent to BIOS or ROM |
| Analog QEMU rider | ROM packaged with run scripts and README | Distribution/test wrapper around ROM |
| Gate firmware test | `gatefw: all rom`, then `tests/gatefw.sh` | Test entry point, not a hardware certification |

## Compile-time command availability

The payload dispatcher is conditional. At the audit pin, the principal gates are:

- `HDGL_METAL`: enables Overlord-adjacent networking/device paths, audio, VMX, Wi-Fi, wormhole, world, view, games and related metal-only commands.
- `NO_OVERLORD`: removes Overlord and several associated storage/network/device branches from the dispatcher; the Makefile also changes the strand mask.
- `HDGL_INNER`: adds the inner SQL route.
- `RFOS_FIRMWARE` / `RFOS_UEFI`: change runtime and payload build paths; do not assume the normal shell and hardware command set is identical.

The precise per-command gates are tabulated in [COMMAND-REFERENCE.md](COMMAND-REFERENCE.md).

## Version chronology — source-backed limits

The repository's [docs/VERSIONS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/VERSIONS.md) provides a detailed historical narrative through gate9r-p and an overview of rfnet on gate9q. It records, among other milestones:

| Historical stage | Recorded addition | Source families to inspect at gate9s-c |
|---|---|---|
| Gates 1–2 | Unified payload, field, phi_pool basin and faces | `phyllotaxis/core.asm`, `phyllotaxis/basin/*`, `phyllotaxis/omega.asm` |
| Gates 3–5e | HDA/AC'97 transport, RF ladder, SQL, real-PC boot and cable tests | `strands/rf_*.asm`, audio modules, storage modules |
| Gates 6a–6z | TempleOS face, Overlord, say/tunnel, inner OS | `manifold/face_*.asm`, `strands/overlord.asm`, `say.asm`, `tunnel.asm` |
| Gates 7a–7t | Keyboard/mouse, SQL on boot disk, hardware census, USB, world | `basin/hw_gate.asm`, USB modules, `strands/storage.asm` |
| Gates 8a–8n | Phyllotaxis constants, rebootable TempleOS C:, hatch sealing, help tree, installer and Ninja Nik | Core, storage, Overlord and game modules |
| Gates 8o–9d | rfOS as a face, device join, face screens, senses, F12 repair | `manifold/face_*.asm`, hardware and sense modules |
| Gates 9e–9i | HolyC lowering, telnet opcodes, TempleOS Print and visitor separation | `manifold/face_holyc.asm` and related guest/relay sources |
| gate9j onward | F12 physical-hardware repair and later face/moire work | Face modules and firmware/boot memory layout |
| gate9r-m / n | Core work and incremental Spiral8 picture output | Core/field and picture modules |
| gate9r-p | EHCI/UHCI and Wi-Fi adapter lending | USB and `strands/lend.asm` |

The version narrative does not provide a complete first-introduction commit ledger for every command or module. Do not manufacture a first gate from the current file or help string.

## gate9r-x, gate9r-z and gate9s-c

The audited branch contains these later integration artifacts and source paths, but a feature-to-first-commit attribution must be derived from commit diffs, not inferred from filenames or the latest help tree. In particular, distinguish:
- feature first introduced;
- later repair or replacement;
- build inclusion in a given gate;
- release archive contents and hashes;
- QEMU versus physical-hardware test.

The source tree alone establishes current source presence, not when the feature arrived.

## Firmware-only identity

Every firmware-only result must carry its own tuple:

`(source commit, entry path, defines, artifact SHA-256, target, test environment, observed result)`

Keep BIOS boot image, rfOS reset-vector ROM, UEFI application, and TempleOS guest firmware separate. A QEMU ROM result cannot be carried over to UEFI or a physical motherboard.

## Version assignment ledger

| Feature/command | First introducing commit | Current source | Build target/defines | Repair/replacement commits | Artifact hash | Test evidence |
|---|---|---|---|---|---|---|
| Direct runtime shell | To derive from commit diff | `boot/runtime64.asm` | BIOS/runtime variants; verify per target | To derive | Artifact-specific | Separate |
| Payload dispatcher | To derive from commit diff | `phyllotaxis/omega.asm` | Metal/inner/firmware variants | To derive | Artifact-specific | Separate |
| Overlord | Historical gate6b | `strands/overlord.asm` | Metal; omitted with `NO_OVERLORD` | Later repairs must be enumerated | Artifact-specific | Device-specific |
| Wi-Fi lending | Historical rfnet/gate9q narrative and gate9r-p later USB path | `strands/lend.asm` | Metal; adapter/driver-pack dependent | To derive | Stick-pack-specific | Adapter-specific |
| ROM firmware | fw0/fw0.1 lineage in firmware docs | `boot/rfos_rom.asm` + runtime | `make rom` | To derive | ROM-specific | QEMU records |
| UEFI | UEFI door in later history | `boot/rfos_uefi.asm`, `fb_screen.asm` | `make uefi` | To derive | EFI-specific | Separate |

“Historical” labels above are grounded in the checked-in chronology. Unfilled cells are deliberately unresolved.
