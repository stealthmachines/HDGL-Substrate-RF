# Version Canonical Registry

## Purpose

This document identifies the architectural, firmware, execution, hardware, storage, and networking capabilities associated with each known development stage of the HDGL Substrate RF system.

It is intended to be usable offline alongside the corresponding source tree and release artifacts.

The registry distinguishes:

- **Introduced:** the feature first appears in the available development record.
- **Implemented:** the feature has corresponding implementation in source.
- **Released:** the feature is included in an identifiable release artifact.
- **Tested:** a test or observed execution result supports the stated behavior.
- **Historical:** the feature describes an earlier implementation or transition.
- **Planned:** the feature is described as an intention but is not established as implemented.

A feature must not be promoted from one category to another merely because its documentation or command name exists.

## Version identity rules

A development stage, a branch, a firmware revision, and a release artifact are different kinds of identity.

They must not be treated as interchangeable.

Every version record should eventually contain:

| Field | Meaning |
|---|---|
| Version identifier | Exact published or internal identifier |
| Stage | Development milestone, if no formal version exists |
| First observed | Earliest supporting source or history record |
| Source revision | Exact commit or source snapshot |
| Artifact | Exact image, archive, or binary, when available |
| Firmware | Firmware revision and entry path |
| Payload | Payload revision and included modules |
| Build conditions | Relevant compile-time flags |
| Verification | Tests and observed results |
| Limitations | Known omissions and unresolved behavior |

Where an exact version boundary cannot be established, use `first confirmed in` rather than inventing an introduction date.

---

## A. Initial substrate assembly

### Gate 1 — Router64 boot chain

**Development period:** December 17, 2026

**Canonical subject:** Initial bare-metal substrate assembly.

Recorded scope:

- Router64 boot chain.
- Initial substrate payload.
- Initial QEMU boot-profile validation.
- Foundational architecture and memory-map documentation.

Recorded test claim:

- 18/18 QEMU profiles were reported passing during the initial assembly.

This is a historical test report. It must not be interpreted as proof that every later hardware configuration or guest operating system was validated.

### Gate 2 — Field, basin, and faces

**Development period:** December 17, 2026 onward

**Canonical subject:** The field and face model enters the implementation.

Recorded scope:

- Field and basin structures.
- Face-related architecture.
- Initial lattice and substrate organization.
- Early architectural documentation.

The exact first source revision for each individual component remains to be assigned from the source history.

### Gate 3 — Soundcard transport

**Development period:** December 18–20, 2026

**Canonical subject:** Audio hardware becomes a transport path.

Recorded scope:

- VGA and keyboard development continued.
- Intel HDA and AC'97 paths.
- Audio capture and calibration.
- Soundcard transport.

The hardware-specific implementation and the general transport concept should be recorded separately.

### Gate 4 — Octave-ladder modem and HDGL-SQL

**Development period:** December 19–20, 2026

**Canonical subject:** Audio transport expands into modem and storage functionality.

Recorded scope:

- Octave-ladder modem.
- HDGL-SQL integration.
- Radio and storage subsystem development.

Do not assume that all later RF commands or SQL operations existed in this stage.

### Gate 5 — Real capture and QEMU cable

**Development period:** December 20, 2026

**Canonical subject:** Capture and transport validation.

Recorded scope:

- Real audio capture.
- Two-QEMU cable tests.
- Overlord Ethernet hatch development.

The exact test procedures and successful cases belong in `TEST-MATRIX.md`.

---

## B. Face and execution architecture

### TempleOS internal-face transition

**Development period:** December 20, 2026

**Canonical subject:** TempleOS becomes an internal rfOS face.

This is a significant architectural transition.

The earlier standalone TempleOS BIOS handoff was removed from the active architecture. TempleOS became a guest face managed within rfOS.

The VT-x face implementation provided a guest execution environment with its own:

- CPU state.
- Memory.
- Port environment.
- Interrupt environment.
- Firmware-facing environment.

This transition must be distinguished from later gateless execution. VT-x-backed execution and software-stepped execution are separate implementation paths.

### Hardware substrate integration

**Development period:** December 21, 2026

**Canonical subject:** Hardware and storage interactions become part of the substrate model.

Recorded scope:

- Hardware census and device interactions.
- Boot disk represented as an Omega node.
- Storage requests treated as transforms.
- HDGL-SQL integration.
- Persistent TempleOS C: disk.
- Mutable rfOS faces.
- World environment.

### Persistence and manifold organization

**Development period:** December 22, 2026

**Canonical subject:** Persistent state and face organization.

Recorded scope:

- Block store.
- Named blocks.
- Signed roots.
- Face payloads.
- Save and restore.
- World and Ark.
- Branch-oriented help tree.
- Source organization into core, basin, strands, and manifold.

The source move and byte-identity checks should be recorded as source-organization evidence, not as proof of runtime behavior.

### Gateless execution

**Development period:** December 23–24, 2026

**Canonical subject:** Software x86-64 execution without requiring VT-x.

Recorded scope:

- Software x86-64 stepper.
- Gateless execution.
- Combined execution mode.
- Self mode.
- Let mode.
- HolyC lowering to lattice gate words.
- Host tooling and associated tests.
- Additional ISO guests, including Alpine.

The following execution modes are distinct and must retain their own definitions:

- `gateless`
- `both`
- `self`
- `let`

Do not collapse them into a generic TempleOS execution mode.

### Analog self

**Development period:** December 28, 2026

**Canonical subject:** Guest execution participates in an analog feedback loop.

Recorded model:

1. The guest has live memory.
2. The hardware gate reads guest state.
3. A phase is derived.
4. The derived phase affects the next execution share.
5. The cycle repeats.

The detailed implementation and its observed behavior belong in `ANALOG-SELF.md`.

---

## C. Distribution, network, and hardware development

### December 25–27 development stage

Recorded scope:

- File drops.
- ISO indexing.
- Wormhole send and fetch.
- Wireless packs.
- Stick wizard.
- USB EHCI and UHCI.
- USB keyboard and mouse.
- USB Ethernet and CDC.

Hardware-driven corrections during this stage included:

- Descriptor alignment.
- Controller handoff.
- Lost USB keyboard reports.
- DMA placement.
- Low-memory constraints.

These are development-history entries. Their presence does not establish that every device or controller is supported in every release.

---

## D. Firmware lineage

Firmware revisions are tracked independently of the general substrate milestones.

A firmware revision can exist without the full command surface or later payload modules.

### fw0 — Initial firmware lineage

**Status:** Historical firmware baseline; exact artifact and source boundary require confirmation.

The firmware lineage must be recorded independently from the later complete rfOS payload.

The final registry must identify:

- Entry mechanism.
- Reset assumptions.
- Host firmware dependencies.
- Memory discovery.
- Device initialization.
- Boot-device access.
- Handoff contract.
- Included or excluded payload functionality.

Do not infer fw0 capabilities from fw0.1.

### fw0.1 — Host-firmware independence work

**Development period:** December 28, 2026

**Canonical subject:** Establishing an rfOS-controlled reset environment rather than depending on a host BIOS leaving behind initialized state.

Recorded changes:

- Removes reliance on BIOS-left IVT state.
- Removes reliance on BIOS-left BDA state.
- Removes reliance on a real-mode return path.
- Introduces rfOS-controlled reset-environment responsibilities.
- Uses memory probes for RAM discovery.
- Incorporates hardware interactions into firmware Omega.

Important distinction:

Host firmware independence does not mean guest firmware is removed.

The TempleOS face still receives a virtual firmware environment. Its guest-facing services include virtual BIOS handling for:

- INT 10h
- INT 13h
- INT 15h
- INT 16h
- INT 1Ah

The host firmware and guest virtual firmware are separate layers.

See `FIRMWARE-HISTORY.md` for the detailed firmware-only chronology.

### UEFI door — December 29, 2026

**Canonical subject:** UEFI entry and payload handoff.

Recorded scope:

- UEFI door.
- Preservation of payload symbol addresses for existing modules.
- UEFI framebuffer path.
- Omega start pair.
- Integration into the updated release artifacts.

The symbol-address preservation is important because existing modules such as `keep`, `carry`, `wormhole`, `lend`, and `card` rely on established payload locations.

The UEFI door should be documented as an entry and handoff path, not as evidence that every device driver or guest firmware service is UEFI-native.

---

## E. Checkpoint and release development

### December 29 — Checkpoint and transferable work

Recorded scope:

- Face checkpoints become transferable work pieces.
- Execution goals persist.
- Completion state persists.
- Generation state persists.
- Memory-map corrections address a checkpoint page-map collision with wormhole code.
- Wormhole space is enlarged for fabric functionality.

### December 29 — Analog QEMU 2.0 and PIT correction

The initial Analog QEMU 2.0 rider had a PIT channel-0 initialization omission.

A TempleOS boot under that environment stalled at `Enable IRQ's`.

The subsequent correction initialized PIT channel 0 in the ROM. The rider and release package were rebuilt.

Relevant historical revisions:

- PIT correction: `0abd56a95bc2`
- PIT-fixed Analog QEMU rider: `f735d7f1060d`
- Rebuilt release package: `c9537bbb3a52`
- Later package metadata: `4588e3b30bd9`

The early published artifact and the later corrected artifact must not be treated as identical.

The branch history includes the correction; the initial artifact was published before it.

### gate9s-c — Integrated release stage

**Development period:** December 29, 2026

Recorded scope:

- UEFI integration.
- Updated boot artifacts.
- Updated release packaging.
- Current integrated source state for this documentation pass.

The exact release artifact hashes, included files, build flags, and test results must be recorded in the release-specific manifest.

---

## F. Canonical assignment matrix

This table is the initial batch assignment. It is not a substitute for exact commit and artifact mapping.

| Canonical | First observed stage | Relevant later stage |
|---|---|---|
| Router64 boot chain | Gate 1 | gate9s-c |
| Field and basin | Gate 2 | Manifold |
| Face architecture | Gate 2 | TempleOS / rfOS |
| Soundcard transport | Gate 3 | RF subsystem |
| Octave-ladder modem | Gate 4 | RF subsystem |
| HDGL-SQL | Gate 4 | Persistent storage |
| Real audio capture | Gate 5 | RF subsystem |
| TempleOS internal face | Dec 20 transition | gate9s-c |
| Persistent guest disk | Dec 21 | gate9s-c |
| Block store and signed roots | Dec 22 | gate9s-c |
| Gateless execution | Dec 23–24 | gate9s-c |
| HolyC lowering | Dec 23–24 | gate9s-c |
| File drop and ISO index | Dec 25–27 | gate9s-c |
| Wormhole transport | Dec 25–27 | Fabric |
| USB device paths | Dec 25–27 | gate9s-c |
| Analog self | Dec 28 | gate9s-c |
| fw0.1 firmware independence | Dec 28 | UEFI integration |
| Checkpoint transfer | Dec 29 | gate9s-c |
| UEFI door | Dec 29 | gate9s-c |

## G. Evidence requirements

Every canonical assignment should eventually include at least one of:

1. Source revision containing the implementation.
2. Release artifact containing the implementation.
3. Test record demonstrating the behavior.
4. Historical document describing the change, clearly marked as historical documentation.

A commit message alone is not implementation evidence.

A help string alone is not command implementation evidence.

A source handler alone is not proof that the command succeeds in a booted environment.

A successful test of one configuration is not proof of universal hardware support.

## H. Companion documents

This registry is intended to be used with:

- `FIELD-MANUAL.md`
- `ARCHITECTURE.md`
- `COMMANDS.md`
- `COMMAND-HISTORY.md`
- `FIRMWARE-HISTORY.md`
- `TEST-MATRIX.md`
- `SOURCE-REGISTER.md`
- `HISTORY.md`

Each companion document should reference the same version identities and preserve the distinctions established here.

## I. Open verification items

The following must be resolved before this registry is considered exhaustive:

- Exact formal version identifiers for the Gate 1–5 milestones.
- Exact fw0 source and artifact identity.
- Whether additional firmware-only revisions exist between fw0.1 and the UEFI door.
- Exact first source revision for each canonical subsystem.
- Exact release membership for each firmware and payload combination.
- Build-flag differences between release, bench, and diagnostic artifacts.
- Historical command availability for each version.
- Test evidence for each claimed capability.

Until those items are resolved, this document is an initial canonical registry, not a complete release manifest.
