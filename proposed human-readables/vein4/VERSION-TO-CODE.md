# Version-to-code and build matrix

## Current audit identity

| Item | Value |
|---|---|
| Branch | `gate9s-c` |
| Audited commit | `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf` |
| Runtime blob | `af6f40af6a3fb96d33a35c47a7012b8951edea5b` |
| Payload blob | `27b864cde188390eaf378e509c590aef358fcae2` |
| Makefile blob | `c113c0ece64bdc4d258198cdfc8dfd4d5328fb21` |

## Build families visible in Makefile

| Family / target | Source and defines established | Interpretation |
|---|---|---|
| Default metal image | `HDGL_METAL`; optional `NO_OVERLORD` changes payload flags | Main bare-metal substrate image |
| BIOS boot image | BIOS runtime and substrate path | Starts under host BIOS/CSM; not reset-vector ROM |
| `make rom` | Runtime with `RFOS_FIRMWARE`; packs runtime, substrate and ROM top | 1-MiB ROM artifact |
| `make uefi` | Runtime with `RFOS_FIRMWARE` and `RFOS_UEFI`; UEFI payload; EFI wrapper | EFI application, separate build |
| `make rider` | Packages ROM into Analog QEMU rider | Distribution/test wrapper |
| `make gatefw` | Depends on `all rom`, then runs `tests/gatefw.sh` | Firmware test entry point |

See [Makefile](../../Makefile) and [firmware](FIRMWARE.md).

## Historical gate chronology

[docs/VERSIONS.md](../../docs/VERSIONS.md) is the repository's historical narrative, not a complete feature-to-first-commit ledger. Do not invent first-introduction commit IDs. Assign a feature only after tracing the commit that introduces it, later changes/removal, build guards, release artifact and test evidence.

## Batch assignment template

| Feature | First source commit | Source symbol/path | Build target/defines | Later versions | Artifact hash | Test evidence | Status |
|---|---|---|---|---|---|---|---|
| Runtime `cat` | To trace | `boot/runtime64.asm:.sh_cmd_cat` | BIOS runtime path; variants to verify | To trace | To identify | Not inferred | Source-defined at pin |
| ROM reset-vector boot | To trace | `boot/rfos_rom.asm` | `make rom` | fw0 lineage | To identify | `make gatefw` records QEMU tests | QEMU evidence in docs |

## Firmware-only identity rule

Give each firmware-only build its own tuple: entry path, source commit, defines, artifact hash, target platform and test evidence. Do not merge ROM and UEFI results into one undifferentiated “firmware works” claim.
