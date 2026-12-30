# Firmware state — source and evidence boundaries

## Implemented firmware path recorded in `docs/FIRMWARE.md`

The firmware note states that `make rom` builds a 1 MiB `build/rfos.rom`, and that QEMU can run it with `-bios build/rfos.rom`. The described reset-vector entry is `0xFFFFFFF0`, in `boot/rfos_rom.asm`.

The note describes the ROM path as performing the following work:

- A20 and 8259 setup through port operations.
- RAM probing by writing and reading a test word at MiB intervals.
- PCI bus-0 function enumeration, BAR sizing/placement, and decode/bus-master setup.
- VGA text-mode setup, font loading, palette programming, and screen clear.
- COM1 and stage2 handoff state, including the `RFFW` marker.
- Copying runtime and payload images to their stated addresses.
- 8042 keyboard-controller setup.
- A CPU capability check that stops cleanly on a CPU without the required long-mode/CPUID support.
- In fw0.1, removal of IVT, IDT, BIOS data-area, and real-mode-return assumptions described in the note.

These are statements from the firmware documentation. The relevant source and exact build flags must be checked before applying them to a particular binary.

## QEMU evidence recorded

`docs/FIRMWARE.md` records `make gatefw` results:

- fw0: 8/8 checks, QEMU 8.2, i440fx and q35, 1 GiB configured RAM, random RAM initialization.
- fw0.1: 9/9 checks, including the RAM-touch line.
- The note records the `Router64-RF>` prompt, layer checks, PCI census, HDA codec response, q35 AHCI/SQL operation, keyboard input, and a clean stop on a Pentium III CPU model.
- The note also records `rf carrier waterfall` plus `rf loop` on metal as 4/4 bit-exact.
- It records `moire templeos self` reaching the TempleOS Loading Compiler state under the ROM, with a reported step-count comparison.

These records are QEMU/build/test evidence as described in the source document. They do **not** establish that the ROM initializes a physical H81 or X58 memory controller from reset.

## Explicit limitation

`docs/FIRMWARE.md` states that fw0/fw0.1 is not yet demonstrated as real-board firmware. A physical board's memory controller must be trained before ordinary DRAM can be used. The document identifies H81 Haswell DDR3 and X58 Nehalem DDR3 as the relevant physical cases.

The same document says RAM above 4 GiB is not yet probed by the described method because paging would be required.

## Proposed work — not current implementation claims

The firmware document describes future stages including:

- `fw self` / fw1: running a device ROM as a stepped face and recording ordered hardware touches.
- fw2: read-only capture of board SPI flash and card ROMs.
- fw2b: read-only Xeon Phi census and PCIe transfer.
- fw3: running a Polaris card ROM in the stepper.
- fw4/fw5: carefully controlled replacement-ROM and cache-as-RAM memory-training work, subject to explicit authorization.

These are roadmap stages in the document, not claims that they are complete in `gate9s-c`.

## No-flash boundary

The firmware note explicitly says the documented work does not write a flash chip or card ROM. The field documentation must preserve that boundary. Do not turn a read-only capture, QEMU ROM test, or proposed ROM playback into a claim that a physical board has been flashed or can be safely reflashed.
