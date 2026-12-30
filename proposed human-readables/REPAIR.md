# Offline repair and recovery manual

**Purpose:** preserve the machine and isolate the failed layer when the network and normal documentation are unavailable. This document distinguishes operations that are in this repository from generic host-side recovery. It does not invent an rfOS rescue shell or claim that rfOS can repair arbitrary hardware.

## 1. Freeze the state

Before changing anything:
1. Record the exact image filename, file size and SHA-256.
2. Record the board/model, CPU, RAM, boot mode (legacy BIOS, UEFI, or ROM), storage device and NIC.
3. Photograph or transcribe the last visible line and the last successful action.
4. If the machine is still running and storage may be dirty, do not reset it merely to obtain a cleaner log.
5. Disconnect untrusted network cables before opening Overlord.

Keep a known-good copy of the boot image and a separate copy of user data. Never use the only copy as the test target.

## 2. Locate the failing layer

| Symptom | Likely boundary to inspect | Evidence/source |
|---|---|---|
| No boot-sector activity | USB media, BIOS boot selection, MBR at LBA 0 | `boot/mbr.asm`; host imaging process |
| MBR starts but stage2 does not hand off | stage2 sectors/drive selection | `boot/stage2.asm`; Makefile checks stage2 drive offset |
| Runtime text appears but payload says missing | INT 13h extended-read support, drive byte, SUB_LBA and allocation | `boot/runtime64.asm` |
| Long mode transition fails | CPU long-mode support, CPUID, page-table setup | `runtime64.asm`; ROM CPU check |
| Shell runs but substrate checks fail | payload identity, build flags, layer checks | `omega.asm`, `make` targets |
| Face opens then hangs | distinguish VT-x from gateless, capture face screen/status, check step count and storage waits | `face_step.asm`, `face_holyc.asm`, face disk trace |
| Reboot loses TempleOS C: changes | store open state, flush/commit completion, block root/table consistency | `face_disk.asm`, storage modules |
| Network command unavailable | strand mask, module on disk, NIC identity/driver support | Makefile, `wormhole.asm`, `lend.asm`, `overlord.asm` |
| Firmware ROM fails before runtime | DRAM training/board reset environment | `docs/FIRMWARE.md`; fw0 not proven on physical boards |

## 3. Safe command sequence

Only use read-oriented inspection first:
```text
help
help hardware
help disks
help hatch
info
hw
nic
uart
audio
vmx
disk
substrate
```
Some names may be unavailable in a build with excluded strands or unsupported hardware. If the shell is not stable, do not keep issuing commands.

Avoid these during diagnosis unless the target and consequences are understood:
- `exec S`: executes code from a disk sector.
- `sql put/del` or arbitrary SQL mutation: changes persistent store.
- `moire templeos disk reset`: resets mutable C: state.
- `moire rfos field poke`: changes field memory.
- `overlord write`: enables remote writes.
- `overlord disk`: documented as a write-back/read-back test of the boot disk's first sectors, not a read-only probe.
- Any firmware flash/program operation: not established as a supported current feature.

## 4. Host-side manual recovery (not an rfOS command)

When rfOS cannot boot, use a separate working computer:
1. Identify the USB device by model and capacity, not drive letter alone.
2. Read the entire device to an image before attempting repair if the data matters.
3. Verify the source image checksum against a trusted manifest for that exact release.
4. Inspect partition table and sectors read-only first.
5. Restore only the known boot image to a spare device. Do not overwrite the original.
6. If only the boot area is being replaced, verify the exact boot-area length and layout for that build; root README describes a 1 MiB boot-area update mechanism, but the exact release package must be verified before use.
7. Re-test the spare in the same boot mode and hardware profile.

Do not copy a gate9r-z archive name/checksum from the stale build README and assume it describes gate9s-c.

## 5. Repairing a missing hardware connection

For a machine with no network:
- First identify whether the NIC appears in `hw`/PCI census and `nic`; record vendor/device IDs.
- Check the physical link LED, cable, switch port and negotiated link on the host side.
- For USB Ethernet, inspect `usb` and `usb net`; CDC-class support is advertised, but only compatible devices are expected.
- For a wireless adapter, `wifi hw` / `wifi help` are the in-system inventory/guide path where the optional module is present. Adapter support depends on the Linux face's driver set.
- If rfOS itself has no usable network, use a separate host OS and a known driver. Do not assume rfOS can download drivers while offline.

## 6. Serial recovery

The firmware and runtime docs identify COM1 as a diagnostic/output path. Use a known USB-to-serial adapter and the board's documented UART header, correct voltage level, ground and baud rate. The repository's firmware documentation names COM1 but this manual does not establish a universal board pinout or baud rate. Never connect RS-232 voltage directly to TTL UART pins.

## 7. Preserve diagnostic evidence

Save:
- exact source ref and build flags;
- full build output;
- image checksum;
- QEMU command line or board model;
- serial transcript and screen photographs;
- command sequence and whether a command was merely advertised or actually returned;
- storage state before and after;
- network adapter IDs and link state.

A repair is complete only when the original failure is reproduced on the preserved copy, the fix is applied to a separate copy, and the same test passes afterward.
