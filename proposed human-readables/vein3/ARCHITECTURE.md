# Architecture map — gate9s-c

## Build and image layout

The Makefile defines a flat x86-64 payload assembled from `phyllotaxis/omega.asm`. Default metal mode uses `HDGL_METAL`, `STRAND_MASK=0x3F`, and origin 0x60000. The no-Overlord configuration uses `NO_OVERLORD` and mask 0x37. The inner build uses `HDGL_INNER`, mask 0x40, origin 0x21100000.

Important Makefile layout constants:
- substrate payload: LBA 256, allocation 448 sectors;
- inner OS: LBA 1024, 128 sectors;
- world data: LBA 1152, 64 sectors;
- wormhole module: LBA 1392, 64 sectors;
- lend module: LBA 1248, 64 sectors;
- card module: LBA 1312, 16 sectors;
- HDGL-SQL module: LBA 2048;
- image target: 81,920 sectors.

These are build-layout values for this tree, not a universal partition standard. The Makefile's complete image recipe is the authority for the final placement of all generated files.

## Boot chain

1. MBR at LBA 0.
2. Stage2 at LBA 1; Makefile checks the expected `.drive` offset (0x7FD7).
3. Runtime64 loaded at 0x8000; the BIOS path uses INT 13h extended reads to load payload sectors at 0x60000.
4. Runtime transitions through 32-bit protected mode, builds identity-mapped page tables covering the described 4 GiB range, then enters long mode.
5. Runtime checks for payload magic `HDGLSUB1`, invokes boot checks and exposes the shell dispatcher.
6. The payload's `sub_dispatch` handles substrate commands; runtime64 handles its own shell commands first and delegates unhandled lines.

Firmware mode differs: `RFOS_FIRMWARE` suppresses the BIOS INT 13h payload load; the ROM has already placed the runtime and payload. UEFI is another door/boot path, not the same as BIOS MBR boot.

## Payload organization

`phyllotaxis/omega.asm` is the integration entry point. Its comments describe the ring, precision arithmetic, lattice, flash ladder and the manifold/strands. The build uses preprocessor flags and a strand mask; the source tree contains more code than any one artifact necessarily includes.

Key source families:
- `phyllotaxis/core/`: core ring/arithmetic and verification sources.
- `phyllotaxis/basin/`: hardware gate, phi lattice, USB controller code and analog substrate.
- `phyllotaxis/manifold/`: face implementations, stepper, firmware, HolyC gate, disk, rfOS, world, operator and dialect faces.
- `phyllotaxis/strands/`: runtime features including storage, radio, audio, Overlord, wormhole, wifi lending, drop, picture, senses and modules.
- `boot/`: MBR, stage2, runtime64, ROM and UEFI paths.

## Hardware gate and Omega

The payload header includes a gate callback. The hardware gate routes port touches through the lattice mechanism and tracks the caller identity. Do not infer that all hardware access is virtualized merely because a hardware gate exists; inspect each path for whether it calls the gate or directly accesses a device.

## Faces and execution modes

The code distinguishes:
- VT-x face execution where supported;
- gateless instruction stepping by rfOS;
- gate execution over an ISO's bytes;
- gate execution over live face memory;
- inner substrate execution from TempleOS ring 0.

These are distinct modes. `moire templeos let` does not boot TempleOS; it treats ISO bytes as gate input. `self` and `both` have distinct gate/face relationships. The rfOS face is a mutable instance with its own C: path; `moire rfos image` copies the current boot image into that face's C: before reboot.

## Storage model

The TempleOS face disk implementation describes a mutable 512 MiB C: disk represented in memory and flushed through HDGL-SQL/block-store structures. It records a root and named 4 KiB blocks rather than storing every 512-byte sector as a separate unbounded row. The immutable TempleOS ISO remains the read-only base. A write-back queue and bounded write-out slices exist in the source.

This model has multiple layers: guest disk requests, in-memory sectors, changed-block tracking, block store, SQL root row, and reload. A successful guest write is not by itself proof that it has been flushed and survives power loss.

## Optional modules

The Makefile separately builds wormhole, lend, card, carry and other modules with generated symbol maps. Some are loaded on first use. The module's presence on disk and its build inclusion are separate facts from the command string appearing in help.
