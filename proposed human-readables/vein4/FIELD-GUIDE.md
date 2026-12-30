# Offline field guide — identify, boot, inspect, recover

This is an operator checklist. Host recovery steps are not represented as rfOS-native commands.

## Before boot

Keep a known-good medium, a working medium, source/build assets, hashes, and a hardware inventory. Record motherboard, CPU, RAM, GPU/display, storage controller, NIC, USB controller, boot mode and exact image identity.

## Identify the failing layer

| Symptom | First area to inspect |
|---|---|
| No boot-device entry | Host firmware settings, USB media, partition/EFI layout |
| Reset before rfOS output | Host firmware handoff, boot sector/EFI loader, ROM entry |
| Runtime text but no payload | Payload load marker, disk layout, payload address/size |
| Prompt but no response | Runtime parser versus payload dispatcher |
| QEMU works, board fails | Hardware initialization, memory map, controller differences |
| Wi-Fi starts but cannot join | Adapter ID, driver pack, firmware file, association/authentication |
| Overlord unreachable | RTL8168 presence, build inclusion, cable/L2 topology, hatch state |

## First prompt inspection

Use only commands whose handler and build availability have been checked. Candidate inspection names include `help`, `info`, `hw`, `usb`, `cores` and `disk`; availability depends on payload and build variant. Do not use `exec`, disk writes or Overlord write mode as diagnostic probes.

## Offline host-side repair

1. Boot a known-good external recovery environment.
2. Identify disks by model, serial, capacity and partition layout; never assume device numbering.
3. Back up irreplaceable media before editing.
4. Verify image checksum and exact target revision.
5. Inspect boot sector, partition table, EFI System Partition and payload placement separately.
6. Restore only the damaged component from a matching known-good artifact.
7. Read back and hash the restored region.
8. Preserve the failing image and logs for comparison.

This is host-side recovery; it does not claim rfOS contains a complete offline disk editor or partition repair utility.

## Restore boot assets

Use build/install instructions for the exact revision. Root README and `build/README.md` must be checked against the actual branch before using any installer. Offline recovery requires scripts, images, libraries and drivers already stored locally. Never mix boot sector, runtime, payload, ROM or EFI files from different gates without checking layout coupling.

## Get hardware online manually

For Wi-Fi, follow [docs/WIRELESS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/WIRELESS.md): identify PCI vendor/device ID (or USB identity), then establish whether matching driver and firmware files are already on the stick. If not, transfer exact compatible files from another machine using trusted removable media.

For wired Ethernet, identify controller and driver inclusion. The RTL8168 Overlord raw-Ethernet path is not a general IP networking stack. A working Overlord cable does not establish internet connectivity.

Offline transfer:
- obtain driver/firmware from an authoritative distribution on a connected helper machine;
- verify checksum and device compatibility;
- transfer via USB;
- record provenance;
- load only through a documented driver path.

## Local LLM

A host-side local model can read source, manuals and logs. That is not an rfOS-resident agent. The reviewed source does not establish a generic authenticated LLM-to-rfOS control API. See [proposals](PROPOSALS.md).

## Incident record

Record source/artifact revision, hardware identity, boot mode, exact action, complete output, changes made, backup/restoration hashes and whether result was QEMU or physical hardware.
