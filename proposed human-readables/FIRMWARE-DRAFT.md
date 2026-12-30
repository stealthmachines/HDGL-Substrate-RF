# Firmware field notes — fw0 and fw0.1

**Scope:** `docs/FIRMWARE.md`, `boot/rfos_rom.asm`, `boot/runtime64.asm`, `phyllotaxis/manifold/face_firmware.asm`, `phyllotaxis/basin/hw_gate.asm`, Makefile targets and `tests/gatefw.sh` in the gate9s-c tree.

## Built path

`make rom` is documented as producing a 1 MiB `build/rfos.rom`. QEMU invokes it as firmware with `-bios build/rfos.rom`. The reset vector is at 0xFFFFFFF0. In this build, the ROM performs the documented early setup and transfers to runtime64/payload without relying on a vendor BIOS.

The firmware document lists these fw0 jobs: A20 and masked 8259s; RAM discovery; bus-0 PCI enumeration and BAR placement; VGA text-mode setup, TempleOS font and palette; COM1 and stage2-compatible handoff; runtime/payload copy; 8042 keyboard setup; CPU long-mode check. fw0.1 removes the remaining BIOS-shaped IVT/IDT/BDA/real-mode-return assumptions and records its own transform count.

## QEMU evidence recorded by the repository

The firmware document records:
- fw0 gatefw 8/8 under QEMU 8.2, i440fx and q35, 1 GiB configured RAM, random RAM initialization.
- fw0.1 gatefw 9/9, adding the RAM-touch line.
- Recorded memory probes include i440fx 1/3/4 GiB and q35 512 MiB/3 GiB cases; RAM above 4 GiB is explicitly not probed by the described method.
- Recorded HDA codec response, q35 AHCI/SQL path, keyboard input, PCI census and clean stop on a Pentium III CPU model.
- The document also records the analog carrier loop and TempleOS self path under ROM. These are repository-reported results, not newly executed here.

## Critical physical-hardware boundary

The firmware document explicitly says fw0/fw0.1 are **not demonstrated as real-board firmware**. QEMU RAM is usable at reset; a real motherboard's DRAM controller must be trained before ordinary DRAM can be trusted. H81 Haswell DDR3 and X58 Nehalem DDR3 are named as physical training cases. Do not call fw0 a proven replacement BIOS for either board.

The document says no flash chip or card ROM is written by the described work. The firmware's existence does not establish safe board flashing.

## Future stages — not current capabilities

| Stage | Described goal | Status in source documentation |
|---|---|---|
| fw1 | Run QEMU VGA option ROM as a stepped face and replay recorded touches | Next stage / proposed |
| fw2 | Read-only board SPI and card ROM capture | Planned |
| fw2b | Read-only Xeon Phi census and PCIe transfer | Planned |
| fw3 | Run Polaris card ROM in stepper | Planned |
| fw4 | Replacement ROM on spare socketed chip | Explicit approval required; future |
| fw5 | Cache-as-RAM stepper for DRAM training | Future research |

The same document describes non-x86 routers/modems/phones as future ports, not supported targets of the current x86-64 image. The Xeon Phi discussion is a proposed safe research path with cooling and host-window constraints, not evidence that current rfOS boots on those cards.

## Reproduction commands

From the repository root:
```sh
make rom
qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio
```

The q35 AHCI example in the source document:
```sh
qemu-system-x86_64 -M q35 -bios build/rfos.rom -m 1024 -serial stdio \
  -drive file=build/hdgl_substrate_rf.img,format=raw,if=none,id=d0 \
  -device ide-hd,drive=d0,bus=ide.0
```

A successful QEMU boot only establishes the emulated machine profile used. It does not train physical DRAM or establish board compatibility.
