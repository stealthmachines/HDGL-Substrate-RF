# Firmware lineage and firmware-only operation

## Separate environments

- **Host firmware** starts the medium (legacy BIOS/CSM or UEFI).
- **rfOS ROM firmware** is built by `make rom`; it is intended to occupy the reset-vector ROM in QEMU.
- **rfOS UEFI application** is built by `make uefi`; it is not the legacy BIOS boot image.
- **TempleOS guest firmware** is a separate subsystem in `phyllotaxis/manifold/face_firmware.asm`.

## ROM build

The Makefile assembles `build/runtime64_fw.bin` from `boot/runtime64.asm` with `-DRFOS_FIRMWARE`, assembles the ROM top from `boot/rfos_rom.asm`, then packs runtime, substrate and ROM top into `build/rfos.rom`.

```sh
make rom
qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio -display none
```

This is the QEMU arrangement documented by the Makefile. It explicitly says not to write the ROM to a board flash chip without authorization.

## UEFI build

The Makefile separately assembles runtime with `-DRFOS_FIRMWARE -DRFOS_UEFI`, payload with `-DHDGL_METAL -DRFOS_UEFI`, packs an intermediate image, and produces `build/RFOSX64.EFI`. It includes `boot/fb_screen.asm` and `boot/rfos_uefi.asm`. BIOS and UEFI payloads are assembled separately and symbol maps compared by `tools/fw/same_syms.py`; that is a build consistency check, not physical compatibility proof.

## Firmware functions and evidence

[docs/FIRMWARE.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/FIRMWARE.md) describes A20/PIC setup, RAM probing, PCI bus-0 enumeration/BAR assignment, VGA text initialization, COM1/stage2 hand-off, runtime/payload placement, 8042 setup and CPU capability rejection. These are repository-documented implementation claims; inspect `boot/rfos_rom.asm` before relying on hardware assumptions.

The repository records `make gatefw` and QEMU 8.2 results. It reports 8/8 fw0 checks and 9/9 fw0.1 checks, including i440fx and q35 configurations. These are recorded QEMU results, not physical motherboard tests. The firmware documentation explicitly says physical motherboard DRAM training is not demonstrated and that no motherboard flash chip or graphics-card ROM is written.

## Firmware-only checklist

Record artifact filename/hash, source commit, Makefile defines, QEMU version/machine/RAM or physical board/CPU, startup mode, console route, test script and full output. Do not cross-apply results between ROM/UEFI, QEMU machine types or physical boards.
