# Command History

## 1. Purpose

This document records the evolution of the rfOS command interface.

It answers:

- Which command families existed at each development stage?
- When did a command or family first become visible?
- Which commands were later expanded?
- Which commands belong to firmware, runtime, payload, or guest environments?
- Which commands were removed, replaced, or changed?
- Which commands were only documented, rather than implemented?

This document is historical. For current syntax and argument details, see `COMMANDS.md`.

## 2. Command classification

Commands are classified by the environment that interprets them.

| Classification | Meaning |
|---|---|
| ROM/runtime | Directly handled by the boot/runtime shell |
| Payload | Dispatched into the HDGL substrate payload |
| Face | Interpreted by an individual execution face |
| Strand | Interpreted by a subsystem or service parser |
| Guest | Entered inside a guest operating system |
| Host tool | Executed outside rfOS, on the host |
| Firmware-only | Available in a firmware build without assuming the complete payload |

A command appearing in the payload help tree does not prove that the ROM/runtime shell implements it directly.

Likewise, a host-side executable or installation script is not an rfOS prompt command.

## 3. Initial runtime command surface

### Gate 1 — Initial substrate

**Development period:** December 17, 2026

The initial runtime shell established the boot and substrate interaction surface.

The current runtime source contains direct handlers for foundational operations such as:

- `omega`
- `tick`
- `dn`
- `aphase`
- `ps`
- `uptime`
- `wave`
- `info`
- `phi`
- `reset`
- `help`
- `reboot`
- `halt`
- `cls`
- `history`

The current source also contains additional handlers, but their exact historical introduction must be established through source comparison.

The presence of a handler in the current runtime is not evidence that it was present in the original Gate 1 build.

## 4. Field and lattice command expansion

### Gate 2 — Field and face development

**Development period:** December 17, 2026 onward

The command surface expanded alongside the field, basin, and face architecture.

Current lattice-related command names include:

- `omega`
- `tick`
- `dn`
- `aphase`
- `ps`
- `uptime`
- `wave`
- `phi`
- `strand`
- `glyph`
- `tree`
- `b4096`
- `xform`
- `ring`
- `f4096`
- `field`
- `lattice`
- `flash`
- `genome`
- `substrate`
- `reset`

The precise introduction date of each command remains subject to source-history verification.

The command names should be retained as individual entries in the command reference. They must not be treated as interchangeable merely because they belong to the same lattice family.

## 5. Audio, radio, and storage expansion

### Gate 3 — Soundcard transport

**Development period:** December 18–20, 2026

The hardware work introduced the basis for audio transport and capture operations.

The later command surface includes:

- `audio`
- `rf`
- `say`
- `hear`

The existence of these current commands does not establish that their complete syntax was available at Gate 3.

### Gate 4 — Modem and HDGL-SQL

**Development period:** December 19–20, 2026

The octave-ladder modem and HDGL-SQL integration expanded the system's storage and transport capabilities.

Related command families in the current interface include:

- `sql`
- `disk`
- `identity`
- `drop`
- `ls`
- `cat`
- `sectors`
- `exec`

The exact command-level introduction boundaries remain unverified.

### Gate 5 — Capture and QEMU cable

**Development period:** December 20, 2026

Real audio capture and two-QEMU cable testing expanded the RF transport work.

The current RF family includes calibration, transmission, receiving, loopback, carrier, noise, and register inspection operations.

These are documented individually in `COMMANDS.md`.

## 6. TempleOS becomes an internal face

**Development period:** December 20, 2026

This architectural transition introduced a different command context.

TempleOS became an internal rfOS face rather than relying on the earlier standalone BIOS handoff arrangement.

The current TempleOS command family includes:

- `moire templeos`
- `moire templeos new`
- `moire templeos boot`
- `moire templeos isos`
- `moire templeos iso`
- `moire templeos iso1`
- `moire templeos iso2`
- `moire templeos gateless`
- `moire templeos both`
- `moire templeos self`
- `moire templeos holyc`
- `moire templeos let`
- `moire templeos type`
- `moire templeos inner`
- `moire templeos disk`
- `moire templeos keep`
- `moire templeos save`
- `moire templeos restore`
- `moire templeos screen`
- `moire templeos live`
- `moire templeos off`

This list describes the later command surface, not the complete command set at the original transition.

### Important historical distinction

The earlier standalone TempleOS BIOS handoff and the later internal face are different architectures.

Do not attribute later face commands to the original standalone boot arrangement without evidence.

## 7. Persistence and manifold commands

### December 21–22, 2026

The storage and persistence development added or expanded operations associated with:

- Persistent guest disk.
- Block storage.
- Named blocks.
- Signed roots.
- Face payloads.
- Save and restore.
- World and Ark.

The current command families include:

- `disk`
- `sql`
- `identity`
- `drop`
- `moire templeos disk`
- `moire templeos save`
- `moire templeos restore`
- `world`

The exact introduction of each nested command requires comparison against the corresponding historical parser.

## 8. Gateless execution and HolyC

### December 23–24, 2026

The software x86-64 stepper expanded execution beyond the VT-x path.

The command interface distinguishes:

- `gateless`
- `both`
- `self`
- `let`
- `holyc`

These modes must remain distinct in the documentation.

The HolyC command and lowering machinery also needs to be separated into:

1. Guest-facing command syntax.
2. rfOS face parser.
3. Host-side compiler or conversion tooling.
4. Generated execution representation.
5. Actual execution behavior.

A host utility that prepares a program is not automatically a command available inside the guest.

Relevant source locations include:

- `phyllotaxis/manifold/face_step.asm`
- `phyllotaxis/manifold/face_holyc.asm`
- `docs/HOLYC_SCRIPTS.md`

## 9. Distribution, networking, and USB

### December 25–27, 2026

The command surface expanded alongside file distribution, networking, and hardware support.

Recorded development areas include:

- File drops.
- ISO indexing.
- Wormhole send and fetch.
- Wireless packs.
- USB EHCI and UHCI.
- USB keyboard and mouse.
- USB Ethernet and CDC.

Current command families include:

- `drop`
- `wormhole`
- `wifi`
- `rf`
- `tunnel`
- `usb`
- `nic`
- `uart`
- `boot`

The exact subcommand syntax and version boundaries must be established from the individual parsers.

### Wormhole

Current documented operations include:

- `wormhole`
- `send`
- `fetch`
- `fab`
- `admin`
- `fabric`

### Wi-Fi

Current documented operations include:

- `wifi`
- `wired`
- `off`
- `hw`
- `help`
- `more`

### USB

Current documented operations include:

- `usb`
- `watch`
- `ehci`
- `uhci`
- `net`

These are current-surface names. They should not be assumed to have existed in every earlier release.

## 10. Firmware and analog self

### December 28, 2026

The firmware and analog-self work added important execution and hardware concepts.

The command surface includes:

- `moire templeos self`
- `moire rfos`
- `field`
- `omega`
- `hardware` and related hardware inspection operations.

The analog-self architecture is not reducible to a command.

A command may start or inspect a subsystem, but the analog feedback loop is an implementation and execution behavior.

See `FIRMWARE-HISTORY.md` and `ANALOG-SELF.md`.

## 11. Checkpoint and UEFI development

### December 29, 2026

The latest development stage includes:

- Transferable face checkpoints.
- Persistent execution goals.
- Completion and generation state.
- Memory-map corrections.
- Wormhole/fabric expansion.
- UEFI entry and framebuffer work.

Current command families associated with the broader system include:

- `moire templeos save`
- `moire templeos restore`
- `keep`
- `carry`
- `wormhole`
- `lend`
- `card`

The exact command syntax for each module must be verified independently.

A module name is not necessarily a top-level prompt command.

## 12. Current command family index

This is a navigation index, not an exhaustive syntax reference.

| Family | Current names or entry points | Primary environment |
|---|---|---|
| Boot | `boot`, `reboot`, `halt`, `reset` | Runtime |
| Lattice | `omega`, `tick`, `dn`, `aphase`, `phi`, `wave` | Runtime / payload |
| Inspection | `info`, `ps`, `uptime`, `tree` | Runtime / payload |
| Graph | `glyph`, `xform`, `ring`, `b4096`, `f4096` | Runtime / payload |
| Storage | `disk`, `sql`, `identity`, `drop` | Payload / strand |
| Guest faces | `moire templeos`, `moire rfos` | Face |
| Execution | `gateless`, `both`, `self`, `let`, `holyc` | Face |
| Display | `screen`, `view` | Payload / face |
| Hardware | `hw`, `senses`, `usb`, `cores`, `nic`, `uart`, `audio`, `vmx` | Payload / strand |
| Radio | `rf`, `say`, `hear`, `wifi` | Strand |
| Network | `wormhole`, `tunnel`, `zchg://`, `hdgl://` | Strand |
| Hatch | `overlord`, `eye` | Strand |
| Security | `seal`, `unseal`, `attest`, `cap`, `advance` | Runtime / payload |
| World | `world` and its internal operations | Face |
| Games | `games`, `game`, `games nik` | Payload / game |

## 13. Runtime handler versus payload help

The runtime shell and payload help tree are separate sources of command information.

The current runtime source contains direct handlers for:

- `omega`
- `tick`
- `dn`
- `aphase`
- `ps`
- `uptime`
- `wave`
- `info`
- `phi`
- `ls`
- `cat`
- `exec`
- `reset`
- `help`
- `strand`
- `glyph`
- `sectors`
- `dna`
- `tree`
- `b4096`
- `xform`
- `nic`
- `uart`
- `boot`
- `advance`
- `attest`
- `cap`
- `seal`
- `unseal`
- `sql`
- `reboot`
- `halt`
- `cls`
- `history`

Some handlers are placeholders or have limited behavior.

For example:

- `ls` is not proof of a complete filesystem listing.
- `sectors` is not proof of a complete disk browser.
- `strand` is not proof of a complete strand inspector.
- `cat` reads and prints a sector.
- `exec` loads and executes a sector payload.
- `reset` rebuilds the graph and reruns the boot sequence; it is not equivalent to a physical machine reset.

These distinctions must remain visible in the final command reference.

## 14. Version assignment rules for individual commands

Every command in `COMMANDS.md` should have a matching history record.

Required fields:

| Field | Description |
|---|---|
| Command ID | Stable identifier |
| Command | Exact syntax |
| Environment | Runtime, payload, face, strand, guest, or host |
| First confirmed version | Earliest supported appearance |
| Later versions | Versions in which it remains available |
| Syntax changes | Exact differences |
| Aliases | Verified alternate forms |
| Parser | Source path and dispatch location |
| Dependencies | Firmware, payload, modules, hardware |
| Persistence | State changes and stored effects |
| Verification | Test or observed behavior |
| Status | Implemented, partial, placeholder, planned, or historical |

## 15. Historical verification still required

The following work is required before this document can be considered exhaustive:

1. Compare every historical source snapshot against the current branch.
2. Enumerate every `sub_dispatch` and nested parser.
3. Identify command prefixes and abbreviations.
4. Identify aliases that are genuinely accepted by the parser.
5. Identify compile-time conditional command availability.
6. Establish first appearance of every individual command.
7. Identify removed and superseded syntax.
8. Establish whether commands work in firmware-only builds.
9. Separate host utilities from guest and runtime commands.
10. Attach test evidence to claims of successful behavior.

Do not use the current help tree as the sole historical authority.

Do not infer command availability from a module filename.

Do not infer successful operation from a dispatch label.

## 16. Companion references

- `VERSION-CANON.md`
- `FIRMWARE-HISTORY.md`
- `COMMANDS.md`
- `FIELD-MANUAL.md`
- `ARCHITECTURE.md`
- `TEST-MATRIX.md`
- `SOURCE-REGISTER.md`
- `HISTORY.md`

This history is intended to let an offline reader identify which command surface belongs to which system generation.
