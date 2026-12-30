# Firmware-only history and boot contracts

## Scope

This document records the firmware lineage separately from the general substrate gates. The key distinction is between **host firmware** (the machine's BIOS/UEFI environment) and **guest firmware services** (the virtual BIOS-like interface rfOS presents to a face such as TempleOS).

`fw0` and `fw0.1` concern rfOS taking over the host boot role. They do not mean that guest firmware services disappear.

## fw0 — rfOS at the reset vector

**Status:** documented as built and checked in QEMU.

`make rom` builds a 1 MiB `build/rfos.rom`. QEMU is launched with `-bios build/rfos.rom`; the CPU begins at the ROM reset vector `0xFFFFFFF0`. The project record says SeaBIOS, VGA BIOS, and vendor code do not execute in this configuration.

The ROM's documented responsibilities include:

- A20 and masked 8259 setup; rfOS is polled.
- RAM discovery.
- PCI function enumeration, BAR sizing/placement, and enabling decode/bus mastering.
- VGA-compatible text display setup without relying on a VGA option ROM.
- Loading runtime64 and the payload from the ROM into RAM.
- COM1 and stage2 handoff data.
- Keyboard-controller setup so set-1 scan codes arrive as expected.
- A clear stop message on a CPU without long mode/CPUID support.

The firmware image builds runtime64 with `-DRFOS_FIRMWARE`; that path avoids the ordinary BIOS INT 13 image load because the ROM already placed the payload.

### fw0 test record

`make gatefw` is documented as 8/8 under QEMU 8.2, with i440fx and q35, 1 GiB RAM initially filled with random bytes. Recorded observations include:

- Boot to `Router64-RF>` with six layer checks.
- PCI census folds detected functions into Omega.
- HDA found at the BAR placed by the ROM and codec responds.
- On q35, AHCI disk is served as `0x80` and `sql open` works.
- Keyboard input `help` is decoded correctly.
- A `pentium3` CPU gets a plain unsupported-CPU stop rather than a fault.

The firmware document also records a separate Gate 1 test result under the BIOS build: 21 passed, 2 failed. Both failures were the hosted ELF `substrate_linked` segfault, described there as an older failure also present in untouched gate9r-u. Do not attribute those two failures to fw0.

## fw0.1 — no BIOS-shaped environment left

**Status:** documented as built and tested in QEMU.

fw0.1 removes several inherited BIOS conventions:

- No IVT.
- No IDT.
- No BIOS Data Area.
- No real-mode return after reset.
- RAM is found by touch rather than trusting CMOS memory-map conventions.
- The ROM's own hardware touches step its Omega pair from reset; the census later folds the ROM's pair into Omega.

The ROM enters runtime64 at `0x8000` in 32-bit protected mode. With the `RFFW` marker set, the firmware disk thunk reports “no firmware” itself rather than returning to real mode for BIOS INT 13.

### RAM discovery by touch

The documented method writes a test word at each MiB boundary, reads it back, and restores the prior bytes. The first MiB that does not respond, or that aliases the earlier 1 MiB location, determines the detected top. The documented tests include multiple i440fx and q35 memory sizes up to 4 GiB. RAM above 4 GiB is explicitly not yet probed in this version because it requires paging.

### Storage consequences

Under fw0.1, IDE-only disks are not reachable through the old BIOS thunk. AHCI and USB disks are reachable through rfOS's own paths. This is an intentional consequence of removing the real-mode BIOS dependency, not a generic statement that all disk devices work.

### fw0.1 validation

The document records:
- `gatefw` 9/9 with random RAM, adding a RAM-touch check.
- Gate 1 22/23, with the same old hosted ELF segfault.
- `rf carrier waterfall` plus `rf loop` on metal: 4/4 bit-exact.
- `moire templeos self` reaches “Loading Compiler” with the bottom-shell glyph line running, at approximately the same step count under ROM and BIOS paths (176,262 versus 179,986 at 150 seconds).

This is not proof of a complete interactive TempleOS session under every firmware configuration.

## Guest-facing firmware remains

The TempleOS face has its own virtual guest environment. The face implementation supplies guest memory and virtual BIOS services, including INT 10h, 13h, 15h, 16h, and 1Ah paths. Those are services presented *inside the guest face*.

Therefore:

- **Host independence:** rfOS no longer depends on the motherboard BIOS to leave behind the environment it needs.
- **Guest compatibility:** TempleOS still sees firmware-like services supplied by the face implementation.
- **Not equivalent:** “no host IVT/BDA/real-mode return” does not mean “TempleOS has no virtual BIOS.”

## Firmware-only roadmap

| Firmware stage | Target | Work described | Write policy | Status |
|---|---|---|---|---|
| fw0 | QEMU | rfOS at reset vector; RAM map, PCI, display, disk | No flash write | Built/tested in QEMU |
| fw0.1 | QEMU | Remove BIOS-shaped host state; RAM-by-touch; ROM Omega continuity | No flash write | Built/tested in QEMU |
| fw1 | QEMU | `fw self`: run QEMU VGA card ROM as a face, keep its output stream, replay with ROM absent | Read-only | Planned |
| fw2 | H81 / X58 | Read SPI flash and card ROMs; enumerate flash descriptor/regions | Read-only | Planned |
| fw2b | H81 / X58 | Xeon Phi 5110P census and send rfOS over PCIe | No flash write | Planned |
| fw3 | X58 bench | Run Polaris card's own ROM in stepper; bring up card without driver | Card ROM untouched | Planned |
| fw4 | Socketed board with spare BIOS chip | Put rfOS ROM on spare chip, retain vendor chip for rollback | Only with explicit owner approval | Planned |
| fw5 | Same | Cache-as-RAM stepper runs board memory training as a face; preserve stream | Only with explicit owner approval | Planned |

The H81 and X58 vendor chips are to remain installed until fw4/fw5 are proven on a board with a replaceable spare. The firmware roadmap explicitly rejects treating “somewhat disposable” hardware as sufficient reason to risk bricking a board.

## Device firmware research model

The proposed `fw self` path is to read a device ROM, run it as a face, preserve the actions/stream, and replay the result. This is a design direction, not a claim that arbitrary option ROMs can already be executed safely.

The project record identifies board memory training as a harder future problem: it must run before DRAM is available, using cache-as-RAM. This is why the roadmap separates ordinary device option-ROM experiments from motherboard firmware replacement.

## Running fw0 in QEMU

```sh
cd HDGL-Substrate-RF
make rom
qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio
```

With a q35 AHCI disk, the existing firmware document gives:

```sh
qemu-system-x86_64 -M q35 -bios build/rfos.rom -m 1024 -serial stdio \
  -drive file=build/hdgl_substrate_rf.img,format=raw,if=none,id=d0 \
  -device ide-hd,drive=d0,bus=ide.0
```

## Analog QEMU rider

The firmware document describes `make rider` producing `build/analog-qemu.zip`, containing the ROM, Windows/Linux/macOS launchers, README, and SHA256SUMS. It is distributed as a rider rather than changing the core stick image. The same ROM bytes are intended to be used across host operating systems supported by QEMU.

The stick wizard's numbered rider list is described as carrying this rider after the Dec 29 update. Rebuild the rider library after changing the ROM so the recorded hash matches the ROM bytes.

## Firmware limits that must remain visible

- fw0/fw0.1 evidence is QEMU evidence, not broad physical-board validation.
- RAM above 4 GiB is not probed by fw0.1.
- IDE-only disk access is unavailable under the no-real-mode firmware path.
- Real motherboard DRAM training is not implemented by fw0.1.
- fw1–fw5 are roadmap stages in the firmware document, not capabilities to assume in the current image.
- No firmware stage authorizes writing a motherboard or card flash without explicit approval.
