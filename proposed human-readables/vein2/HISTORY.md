# Development History

## Purpose

This document records the development of HDGL-Substrate-RF: the architectural transitions, implementation decisions, observed failures, corrections, and verified milestones that shaped the system.

It is not a replacement for the source code, tests, release records, or design documents.

Three kinds of statements must remain distinct:

- **Design direction:** what the architecture intends to establish.
- **Implementation:** what the source currently does.
- **Evidence:** what a test, QEMU run, or physical machine has demonstrated.

A commit message is historical evidence of a development event. It is not automatically proof that the current implementation retains the same behavior.

## 1. Initial assembly — December 17

The repository began by bringing together the Router64 boot chain and several existing HDGL components.

Gate 1 assembled the initial substrate payload and booted it through the Router64 chain. The initial record reports 18/18 QEMU profiles.

Gate 2 brought the field, basin, and face components into the implementation.

The initial architecture and memory documentation was introduced at this stage. These documents describe the system's early organization and should be read as historical architectural records, not assumed to describe every later restructuring.

## 2. Hardware and analog transport — December 18–20

Development moved from the initial boot environment toward real hardware interaction.

The work included VGA text output, keyboard input, Intel HD Audio, AC'97, capture, calibration, and the analog transport path.

Gate 3 established soundcard transport. Gate 4 developed the octave-ladder modem and HDGL-SQL storage path. Gate 5 connected the receiver to actual audio capture and recorded two-QEMU cable tests.

The Overlord hatch introduced an Ethernet path for remote interaction and disk operations.

### The TempleOS architectural transition

An early TempleOS design used a BIOS handoff and a mailbox. That approach was removed on December 20.

The replacement principle was explicit: faces must remain inside rfOS. TempleOS became a guest face whose execution, memory, devices, and state are mediated by the substrate.

The first VT-x implementation provided a hardware-accelerated execution path. The face retained its own CPU state and virtual hardware environment while the substrate remained in control.

## 3. Hardware as substrate — December 21

The development direction shifted toward a common hardware model.

Hardware census and device interactions were folded into the lattice. The boot disk became an Omega node, and storage requests were represented through node transforms rather than independent call slots.

HDGL-SQL was integrated with the storage path. TempleOS received a persistent C: disk, and mutable faces acquired private identities and state.

The world environment and its rooms were developed alongside these changes.

The architectural significance is that faces and services increasingly interacted with hardware through the substrate rather than owning independent machine-level paths.

## 4. Persistence and the manifold — December 22

The block store and persistent face model expanded.

Named blocks, signed roots, face payloads, and save/restore mechanisms were introduced. TempleOS could retain its C: disk, while mutable rfOS could itself run as a face.

The world gained the Ark. The shell's help system developed into a branch-oriented tree.

The manifold source organization followed: core, basin, strands, and manifold components were brought under a common structure. The image was checked for byte identity during the structural move.

## 5. Gateless execution and analog self — December 23–24

A software stepper was developed to execute guest x86-64 instructions without relying on VT-x.

This created distinct TempleOS execution paths:

- VT-x accelerated execution.
- Gateless software stepping.
- Combined face and lattice-gate execution.
- Live-memory self interaction.
- ISO-byte input to the gate without running the guest.

These modes are not interchangeable.

HolyC lowering was added so TempleOS source could be transformed into lattice gate words. Host-side tooling and tests accompanied the lowering work.

The analog-self research became a distinct line of investigation: the gate reads the guest's active memory, derives a phase, and influences the next execution share. This is documented separately in `docs/ANALOG-SELF.md`.

Support for other ISO guests, including Alpine, exercised the stepper and virtual firmware beyond TempleOS.

## 6. Distribution, networking, and hardware expansion — December 25–27

The stick and rider system expanded to support local file drops, ISO selection, wireless packs, and remote send/fetch.

The release process developed into a library-backed installer and stick wizard. Artifacts were checked against recorded sizes and hashes.

USB EHCI and UHCI support was developed inside rfOS, including keyboard and mouse input, boot-stick access, and USB networking.

The commits preserve concrete hardware-driven corrections: descriptor layout, controller handoff, lost keyboard reports, DMA placement, and low-memory constraints.

The release documentation should record which fixes are present in each released image, rather than assuming that a later source tree describes every earlier package.

## 7. Firmware and distributed fabric — December 28

The firmware work moved toward an rfOS-supplied boot environment.

The fw0.1 direction removed dependence on BIOS-left interrupt vectors, BIOS data area, and real-mode return behavior. Hardware discovery and interactions became part of the firmware's own lattice activity.

The guest still receives a virtual firmware interface where required. Host firmware independence must not be confused with removing guest firmware services.

The network fabric developed distributed relay behavior, with members communicating through sealed messages and forwarding new messages without requiring a central VPS to carry the conversation.

The analog-self observations were also refined to distinguish execution phase from simple instruction count and to record the effect of hardware observation and timing.

## 8. Checkpoint exchange, UEFI, and gate9s-c — December 29

Checkpoint work advanced from local persistence to transferable work pieces.

A face could carry a defined execution goal in its checkpoint. Completion state and generation were preserved, and the newest whole checkpoint could be resumed without restarting the work.

The fabric gained checkpoint transfer. Memory-map corrections were made after identifying collisions between checkpoint page maps and wormhole module memory.

The wormhole was enlarged to leave room for further admission and fabric development.

### The gate9r-z PIT regression

The initial gate9r-z Analog QEMU 2.0 rider lacked the PIT channel-0 initialization expected by the firmware environment.

The recorded symptom was TempleOS stalling at “Enable IRQ's”. The December 29 correction initialized PIT channel 0 in the ROM. The commit reports that `moire templeos self` then passed that point under Analog QEMU.

The Analog QEMU rider was rebuilt with the corrected ROM, followed by release-package rebuilds.

This history must distinguish the initial gate9r-z artifact from the later corrected rider and rebuilt package. The branch's later state is not identical to the first artifact published under that release name.

### UEFI door

The fw1 UEFI door introduced a UEFI boot path while preserving the payload symbol locations expected by existing modules.

The symbol-preservation check is important: modules built against the shared substrate map must continue calling the same locations under either door.

The UEFI implementation also established its own Omega starting pair and framebuffer presentation path.

### gate9s-c release

The gate9s-c release integrated the UEFI work and refreshed the boot-area package, Analog QEMU rider, and distribution artifacts.

The release commit records the build archive and its SHA-256 in the library and installer documentation.

## 9. Reading the development record

The Git history contains implementation details and failure reports that are not all repeated here.

For each major feature, the source and tests should be consulted alongside the relevant commits.

In particular:

- `docs/VERSIONS.md` — release sequence and version-level changes.
- `docs/FIRMWARE.md` — firmware architecture and implementation.
- `docs/ANALOG-SELF.md` — analog-self observations and reproduction.
- `docs/LAYER_MAP.md` — architectural layer relationships.
- `docs/HOLYC_SCRIPTS.md` — HolyC lowering and script history.
- `docs/WIRELESS.md` — wireless implementation and deployment.

This document should be extended when a change alters the architecture, resolves a significant failure, or establishes a new tested capability. Routine implementation commits need not each receive a separate historical chapter.
