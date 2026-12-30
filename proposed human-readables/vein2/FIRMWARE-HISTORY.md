# Firmware History

## 1. Purpose

This document records the evolution of the firmware and boot environment independently of the full rfOS payload.

Firmware revisions are important because a firmware-only image may be the only available means of understanding or starting a system in an offline environment.

This record distinguishes:

- Host firmware.
- rfOS-controlled firmware and reset environment.
- Guest-facing virtual firmware.
- Bootloader and payload handoff.
- Firmware-only artifacts.
- Firmware functionality supplied by the larger substrate.

These are related, but they are not interchangeable.

## 2. Firmware terminology

### Host firmware

Firmware supplied by the physical machine or virtual machine platform.

Examples include:

- Legacy BIOS.
- UEFI.
- Platform reset behavior.
- Hardware initialization performed before the substrate starts.

### rfOS firmware

The firmware and boot environment implemented or supplied by rfOS.

Its responsibilities may include:

- Establishing the execution environment.
- Discovering usable memory.
- Providing boot-device access.
- Establishing device and interrupt behavior.
- Preparing the payload handoff.

### Guest virtual firmware

Firmware services presented to a guest operating system by the rfOS face implementation.

These services can exist even when the host boot path no longer depends on legacy BIOS initialization.

### Firmware-only build

A build whose purpose is to provide the firmware or boot environment without assuming the complete later rfOS command surface is present.

The precise contents of each firmware-only build must be established from its artifact and build configuration.

---

## 3. fw0 — Initial firmware baseline

**Status:** Historical baseline; exact source revision and artifact identity remain to be established.

fw0 is treated as the initial firmware lineage.

The available development record does not yet establish a complete fw0 manifest. Consequently, this document does not attribute fw0.1 capabilities to fw0.

The following details remain open:

| Area | Required evidence |
|---|---|
| Entry | Exact entry address and execution mode |
| Reset | Initial CPU and platform assumptions |
| Memory | Memory discovery and usable-region rules |
| Interrupts | IVT, IDT, and interrupt assumptions |
| Storage | Boot-device access implementation |
| Display | Text and framebuffer initialization |
| Input | Keyboard initialization and access |
| Handoff | Exact payload entry contract |
| Dependencies | Host BIOS or UEFI requirements |
| Artifact | Exact image, size, and checksum |

A firmware-only image should not be described as independently bootable until its entry and handoff path have been verified.

---

## 4. fw0.1 — Controlled reset environment

**Development period:** December 28, 2026

**Canonical change:** Reduce dependence on environment state left behind by host BIOS initialization.

The fw0.1 work moves responsibility for establishing the required execution environment into rfOS.

Recorded changes include:

- No reliance on BIOS-left IVT state.
- No reliance on BIOS-left BDA state.
- No reliance on a real-mode return path.
- rfOS-controlled reset-environment responsibilities.
- RAM discovery through probes.
- Hardware interactions incorporated into firmware Omega.

### 4.1 What BIOS independence means

The important change is that rfOS no longer assumes that the host BIOS has prepared the environment in the particular way expected by the earlier boot path.

This is a host-side independence claim.

It does not mean that all BIOS interfaces disappear from the guest environment.

### 4.2 What BIOS independence does not establish

The fw0.1 description does not, by itself, establish:

- Complete UEFI support.
- Universal hardware compatibility.
- Full guest operating-system compatibility.
- Complete USB support.
- A complete replacement for every BIOS service.
- That every later payload module is included in a firmware-only image.

Those claims require their own source and test evidence.

### 4.3 Firmware Omega

The fw0.1 development record describes hardware interactions contributing to firmware Omega.

The firmware history should preserve this as a firmware-level architectural development.

It should not be confused with the complete runtime command `omega`, nor should the presence of an Omega-related concept be treated as proof that the full payload command tree is available.

---

## 5. Guest-facing virtual firmware

The TempleOS face implementation provides a guest firmware environment.

Relevant source:

- `phyllotaxis/manifold/face_firmware.asm`

The guest environment includes virtual BIOS service handling for:

| Interrupt | Service area |
|---|---|
| INT 10h | Video |
| INT 13h | Disk |
| INT 15h | System services |
| INT 16h | Keyboard |
| INT 1Ah | Time and related services |

These services belong to the guest-facing virtual firmware layer.

They must not be described as proof that the host machine is booting through legacy BIOS.

### 5.1 Why this distinction matters

A TempleOS guest may expect BIOS-compatible services even when the outer rfOS boot process uses a different initialization and handoff path.

The outer environment and the guest environment therefore have separate contracts:

1. The host or virtual machine starts the rfOS boot environment.
2. rfOS establishes its controlled execution environment.
3. The payload and face machinery become available.
4. The TempleOS face provides the guest with the virtual firmware services it expects.

The exact service behavior should be documented from the implementation, not inferred solely from the interrupt number.

---

## 6. PIT channel-0 correction

**Date:** December 29, 2026

The Analog QEMU 2.0 rider initially omitted PIT channel-0 initialization.

A TempleOS guest under that environment stalled at:

`Enable IRQ's`

The firmware correction initialized PIT channel 0 in the ROM.

The development record reports that the corrected environment passed that point.

### 6.1 Relevant revisions

| Change | Revision |
|---|---|
| Initial Analog QEMU 2.0 rider | `45dc8d3d8d4f` |
| Initial gate9r-z release | `fa2f78d7a4a3` |
| PIT channel-0 correction | `0abd56a95bc2` |
| PIT-fixed Analog QEMU rider | `f735d7f1060d` |
| Rebuilt release package | `c9537bbb3a52` |
| Later package metadata | `4588e3b30bd9` |

### 6.2 Artifact distinction

The initial gate9r-z artifact was published before the PIT correction.

The later rider and release package were rebuilt with the correction.

The early artifact must therefore not be treated as byte-identical to the corrected package.

The branch history includes the fix. This is a historical artifact regression, not a claim that the final corrected branch remains broken.

### 6.3 Verification boundary

Passing the `Enable IRQ's` point is evidence of progress through that boot stage.

It is not, by itself, proof of a complete interactive TempleOS session.

A full verification record should identify:

- The exact ROM.
- The exact rider or VM configuration.
- The guest ISO.
- The observed boot stage.
- Whether keyboard input works.
- Whether disk access works.
- Whether the guest reaches its intended interactive state.

---

## 7. UEFI door

**Development period:** December 29, 2026

The UEFI work introduces a UEFI entry and handoff path into the release lineage.

Recorded scope:

- UEFI door.
- UEFI framebuffer path.
- Omega start pair.
- Payload symbol-address preservation.
- Integration into updated release artifacts.

### 7.1 Payload symbol-address preservation

The UEFI door preserves established payload symbol addresses so existing modules can continue to use their expected locations.

The development record identifies modules including:

- `keep`
- `carry`
- `wormhole`
- `lend`
- `card`

This compatibility requirement is important because changing the boot entry path must not silently invalidate the module interfaces expected by the existing payload.

### 7.2 UEFI versus guest firmware

UEFI support at the outer boot boundary does not eliminate the need for guest-facing virtual firmware.

The two responsibilities remain separate:

- UEFI provides the outer platform boot and handoff path.
- The face firmware provides guest-facing services where required.

### 7.3 Verification boundary

The existence of a UEFI door and framebuffer path does not establish that every device driver or guest service is implemented natively through UEFI.

The exact UEFI boot procedure and supported configurations belong in the field manual and test matrix.

---

## 8. Firmware-only version manifest

This table is intentionally conservative.

| Firmware identity | Known role | Established status | Open items |
|---|---|---|---|
| fw0 | Initial firmware baseline | Historical lineage | Exact source and artifact |
| fw0.1 | Controlled reset environment | Development record, Dec 28 | Exact standalone artifact and complete test record |
| PIT-fixed ROM | Corrected timer initialization | Source correction, Dec 29 | Full standalone manifest |
| UEFI door | UEFI entry and handoff | Integrated into Dec 29 release work | Exact independent firmware artifact identity |
| gate9s-c firmware path | Current integrated boot path | Current development stage | Full configuration and artifact matrix |

Do not assume these entries represent five independently published firmware releases.

Some are firmware revisions; others are corrections or boot-path milestones.

A later source and artifact audit should determine which deserve formal version identifiers.

---

## 9. Source register

Relevant implementation locations:

| Path | Subject |
|---|---|
| `boot/rfos_rom.asm` | ROM and boot environment |
| `phyllotaxis/manifold/face_firmware.asm` | Guest-facing face firmware |
| `phyllotaxis/manifold/face_step.asm` | Face execution |
| `phyllotaxis/manifold/face_holyc.asm` | HolyC-related face execution |
| `phyllotaxis/manifold.asm` | Manifold inclusion and build structure |
| `docs/FIRMWARE.md` | Firmware development record |

Relevant historical revisions:

- `0abd56a95bc2` — PIT correction.
- `f735d7f1060d` — corrected Analog QEMU rider.
- `c9537bbb3a52` — rebuilt release package.
- `4588e3b30bd9` — later package metadata.

---

## 10. Required offline firmware procedures

The field manual should eventually provide complete procedures for:

1. Identifying the firmware revision of an image.
2. Determining whether the image is firmware-only or includes the payload.
3. Booting through the supported legacy or UEFI entry path.
4. Identifying the expected memory and execution environment.
5. Verifying display and keyboard initialization.
6. Confirming the payload handoff.
7. Starting a guest face.
8. Distinguishing host boot failure from guest virtual firmware failure.
9. Diagnosing the TempleOS IRQ initialization stage.
10. Identifying whether a known PIT correction is included.
11. Recovering from a failed or incompatible boot artifact.

These procedures must be derived from the actual image and source configuration.

---

## 11. Unresolved evidence

Before this document is considered a complete firmware history, the following must be resolved:

- Exact fw0 source revision.
- Exact fw0 binary or image.
- Exact fw0.1 source revision and artifact.
- Whether other standalone firmware-only versions exist.
- Exact ROM entry and handoff contracts for each revision.
- Exact memory-map differences between revisions.
- Whether each firmware artifact includes guest-facing firmware.
- Which firmware builds contain the PIT correction.
- Exact UEFI artifact identity.
- Firmware-only test results separated from full payload tests.

Until these items are resolved, fw0 and fw0.1 should remain separate historical identities, and undocumented intermediate revisions should not be invented.
