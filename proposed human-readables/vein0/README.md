# HDGL-Substrate-RF — offline field manual

**Manual baseline:** `gate9s-c`
**Historical coverage:** Gate 1 through `gate9s-c`, with firmware roadmap `fw0` through `fw5`
**Purpose:** preserve how the system is built, how its parts relate, what each version introduced, and how to operate the image without network access.

## Read this first

This manual separates four kinds of statements:

- **Implemented:** present in the source at the stated baseline.
- **Documented/tested:** an existing project record describes a test or observed result.
- **Historical:** a behavior or design from an earlier version; it may have changed.
- **Planned:** a roadmap item, not a capability to assume is available.

A command being present in a parser does not mean it is available in every build, works on every machine, or has passed a test. Build defines, hardware, boot path, and required modules matter.

## Manual contents

1. `FIELD-MANUAL.md` — operating procedures and recovery.
2. `ARCHITECTURE.md` — boot, runtime, payload, manifold, faces, strands, and storage.
3. `VERSION-CANON.md` — canonical concepts assigned to their version families.
4. `COMMANDS.md` — current command index and command semantics.
5. `COMMAND-HISTORY.md` — introduction and evolution of command families.
6. `FIRMWARE-HISTORY.md` — firmware-only lineage, boot contracts, tests, and roadmap.
7. `TEST-MATRIX.md` — evidence and limits of the recorded tests.
8. `SOURCE-REGISTER.md` — source files used to construct this manual and audit cautions.

## Baseline and scope

The current source baseline is the `gate9s-c` branch. The current help tree is in `phyllotaxis/omega.asm`; the runtime's direct dispatcher is in `boot/runtime64.asm`. The TempleOS face parser is in `phyllotaxis/manifold/face_firmware.asm`.

The manual is not a substitute for a release-specific source snapshot. If operating an older image, use the version tables to identify which commands and mechanisms existed at that point. Never assume a later command is present in an earlier rider or image.

## Safety

- `exec S` transfers execution to code loaded from disk sector `S`. Treat it as arbitrary machine-code execution.
- `moire templeos disk reset` is destructive to that face's mutable C: disk.
- `moire templeos save` and checkpointing write persistent data to the stick/store. Preserve the correct disk and release image.
- `overlord write` enables the cable path to write memory and disk. Do not leave it enabled on an untrusted network.
- Firmware roadmap stages marked as requiring explicit approval are not authorization to flash hardware.
- `fw0` is QEMU-proven in the project record; it is not proof of successful cold boot on arbitrary physical motherboards.

## Evidence labels

The version and test records preserve the distinction between:
- source present,
- help advertised,
- build included,
- test exercised,
- observed on physical hardware,
- planned only.

When the source or historical record does not settle a detail, this manual says so rather than filling the gap by assumption.
