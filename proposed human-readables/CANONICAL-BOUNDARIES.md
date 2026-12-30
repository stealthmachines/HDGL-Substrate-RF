# Canonical boundaries and evidence rules

## What is canonical here?

For implementation, the canonical authority is the exact source tree and build configuration at the named revision. For runtime command spelling, the compiled help strings and dispatch code are separate evidence. For test claims, the test script and recorded output are separate evidence. For physical behavior, only a board-specific record can support a hardware claim.

A source comment can explain intended behavior, but a comment is not executable behavior. A help line can advertise a command, but a help line is not a successful run. A Makefile target can describe a build, but the target's existence is not proof the build passed. A test file can define an assertion, but it is not proof the assertion was executed on a given machine.

## Evidence ladder

| Label | Minimum evidence | What it does not prove |
|---|---|---|
| Source-defined | handler/routine and its call path in the pinned tree | that the handler is reachable in every build |
| Runtime-recognized | dispatch path reaches the handler in the relevant build | that the operation succeeds on a particular device |
| Help-advertised | literal help entry in `phyllotaxis/omega.asm` | handler correctness or availability in a build with excluded strands |
| Build-included | Makefile source list/target and preprocessor flags | successful build or execution |
| Build-verified | actual successful build output and artifact identity | runtime correctness |
| Test-defined | assertion in `tests/` | test execution or hardware behavior |
| QEMU-tested | recorded or freshly captured QEMU test result | physical hardware behavior |
| Hardware-tested | named board, relevant setup, observed result | general compatibility with all boards |
| Proposed | design prose without implementation path | current capability |

## Build modes matter

The Makefile defines multiple products. Do not conflate them:

- Default metal payload: `HDGL_METAL`, `STRAND_MASK=0x3F` unless `NO_OVERLORD`, payload origin 0x60000.
- Sealed metal payload: `NO_OVERLORD` and `STRAND_MASK=0x37`; hatch strand is excluded.
- Inner build: `HDGL_INNER`, `STRAND_MASK=0x40`, loaded at 0x21100000 and invoked by TempleOS.
- Hosted standalone and linked ELF targets are separate from the bootable image.
- Firmware ROM and UEFI artifacts have their own targets and compile definitions; do not assume the normal BIOS image and ROM build have identical boot paths.

The Makefile's `SRC` wildcard plus explicit exclusions is authoritative for the default payload. A file existing under `phyllotaxis/` does not mean it is included in every product.

## Known caution: command surface

`phyllotaxis/omega.asm` contains a top-level help tree and branch help text. `sub_dispatch` then checks command words and routes them to handlers. Runtime-level handlers may delegate to module code, and build flags may remove those modules. The command reference therefore records each item as advertised, source-routed, module-backed, or unresolved.

## Security and destructive operations

Treat disk writes, `exec S`, SQL mutation, `drop`, `overlord write`, key/seal operations, and any firmware/ROM operation as state-changing. Never recommend them as a diagnostic first step. The Overlord source itself says an unsealed hatch accepts frames from the cable; the local keyboard is the authority that opens or widens it. Sealing is per-boot in the source comments. The root README's stale RAM-crumb warning conflicts with the later release-blocker record; see [document reconciliation](DOCUMENT-RECONCILIATION.md).

## Source pin

The current branch head was checked as `7944382cc69a3b854ff9c2326fb3b465e893364f`. Its parent is `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`. The added commit changes the documentation folder only; this folder's implementation descriptions refer to the same code snapshot as its parent. If the branch moves, re-audit before reusing these claims.
