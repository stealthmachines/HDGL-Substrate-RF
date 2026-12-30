# Firmware — proposed human-readable notes

**Status: PROPOSED / NONCANONICAL. This is not a flashing or recovery procedure.**

## What the firmware note describes

The checked-in `docs/FIRMWARE.md` describes a 1 MiB ROM build via `make rom`, a QEMU invocation using `-bios build/rfos.rom`, and a reset-vector entry associated with `boot/rfos_rom.asm`.

The document describes setup and initialization work involving A20, interrupt controllers, RAM probing, PCI enumeration and BAR handling, VGA text setup, COM1, runtime/payload handoff, and keyboard-controller setup. fw0.1 is described as removing several real-mode/BIOS assumptions.

These are descriptions in the firmware document. Before turning them into an operator instruction, verify the exact source, build flags, and output artifact at the target revision.

## Recorded test claims

`docs/FIRMWARE.md` records QEMU test results for fw0 and fw0.1, including 8/8 and 9/9 checks respectively, and describes selected QEMU hardware profiles and runtime checks. It also records specific carrier/waterfall and TempleOS-self observations.

A test count is not a universal compatibility guarantee. Preserve the exact test harness, machine model, QEMU version, configured RAM, CPU model, and result.

## Physical-hardware boundary

The firmware note explicitly distinguishes QEMU ROM execution from physical motherboard initialization. It identifies DRAM training as a prerequisite for using ordinary system RAM on physical boards and states that the documented ROM work is not yet demonstrated as real-board firmware.

Do not claim physical H81 or X58 initialization from reset unless there is a specific physical test record.

## Read-only boundary

The firmware note states that the documented work does not write a flash chip or card ROM. Keep read-only ROM capture, QEMU execution, and proposed replacement-ROM work separate from physical flashing.

## Future stages

Stages described as future work in the firmware note must remain labelled proposed. Do not present device-ROM stepping, SPI capture, replacement ROMs, or cache-as-RAM training as completed merely because they appear in a roadmap.

This draft intentionally contains no board-flashing commands.
