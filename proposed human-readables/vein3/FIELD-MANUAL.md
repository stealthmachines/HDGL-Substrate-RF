# rfOS field manual — gate9s-c source scope

**Use this as an offline operator's map, not as a promise that every listed subsystem works on every machine.** The command names are taken from the compiled help table in `phyllotaxis/omega.asm`; hardware availability and build composition remain conditional.

## 1. Identify the artifact before booting

The repository produces more than one artifact. The normal image is `build/hdgl_substrate_rf.img`; the ROM path is `build/rfos.rom`; the UEFI door is a separate `BOOTX64.EFI` path; the inner payload is for execution inside a TempleOS face. Do not substitute one for another.

The Makefile's normal metal payload is assembled from `phyllotaxis/omega.asm` with `-DHDGL_METAL`, and a default strand mask of 0x3F. `NO_OVERLORD` changes the mask to 0x37 and removes the Overlord strand. The payload is placed at 0x60000 and has a fixed sector allocation; the build checks its size and low-memory ceiling. The boot image layout is described in the Makefile comments and root README.

## 2. Build from source

Required assembler/linker: NASM and `ld`; the Makefile says GCC is only for the hosted `conscious_os_port` self-test. On a host with the required tools:

```sh
make
```
Builds the default image and hosted targets listed by `all`. A successful `make` is not evidence that every optional target or physical-device path works.

Firmware ROM:
```sh
make rom
```
The firmware document describes a 1 MiB `build/rfos.rom`. Use the QEMU invocation in [Firmware](FIRMWARE-DRAFT.md), not the ordinary disk-image boot command.

Inspect the build rules before changing flags. In particular, `NO_OVERLORD=1` changes the payload composition; do not assume the default image includes the hatch after changing that flag.

## 3. Boot and first checks

The BIOS path uses MBR, stage2 and runtime64. Stage2 records the boot drive; runtime64 loads the payload from SUB_LBA (default 256) in 32-sector reads to 0x60000, then enters long mode. The firmware ROM path supplies the payload itself and defines `RFOS_FIRMWARE`, which removes the BIOS INT 13h load path. These are distinct routes.

At the shell, begin with read-only observations:
- `help` — display the command tree.
- `help disks`, `help hardware`, `help hatch`, `help lattice`, `help radio`, `help faces`, `help moire` — inspect the actual compiled help branch.
- `info` — CPU, memory, PCI and mode information (advertised under hardware).
- `hw` — hardware census and claims.
- `nic`, `uart`, `audio`, `vmx` — inspect the relevant subsystem.
- `disk` — disk/storage census; use `disk check N` only when you understand which device/index is being checked.
- `substrate` — run the layer checks exposed by the payload.

The help output is not a substitute for checking the current build mask and device presence.

## 4. Shell, screen and faces

The shell is dispatched by runtime64 and the substrate payload. The payload header exposes `sub_boot` and `sub_dispatch`; runtime64 calls the payload dispatcher for lines it does not handle itself. The compiled help advertises command history, arrow recall, PgUp/PgDn scrolling, F12 screen cycling, Shift+F12 inward navigation, Ctrl+F12 face selection, and mouse selection/copy/paste. Keyboard paths differ between BIOS, firmware and USB-controller ownership.

Useful face operations, as advertised:
- `moire templeos [N]` — run the kept TempleOS face for N rounds (default behavior is runtime-defined).
- `moire templeos new` — start a fresh TempleOS face.
- `moire templeos boot` — start from the mutable C: rather than the immutable CD image.
- `moire templeos gateless` — run via rfOS's own stepper rather than VT-x.
- `moire templeos both` / `self` — gate beside the stepped face; `self` targets live memory.
- `moire templeos let` — pass the ISO bytes through the gate; no TempleOS OS is run.
- `moire templeos type TEXT` — inject text then run 600 rounds (literal help text).
- `moire templeos screen`, `live`, `off` — inspect, hand over input, or return the display.
- `moire templeos save` / `restore` — session persistence path described by help.
- `moire templeos disk [check|trace [clear]|last|box|reset]` — C: diagnostics/storage.
- `moire rfos [N]`, `new`, `image` — mutable rfOS face; `image` copies the current boot image to its C: before rebooting it.
- `moire rfos field ...` — memory-field face operations, documented in `face_field.asm`.
- `world` — human-addressed world interface; the help lists n/s/e/w/look/map/get/inv/talk.
- `c64`, `alpine` — enter their respective face paths where included.

Do not assume the same face backend is used by every subcommand. The code distinguishes VT-x execution, gateless stepping, the live-memory gate, and ISO-as-gate behavior.

## 5. Storage

The help tree advertises:
- `sql open SECRET`, `put`, `get`, `del`, `begin`, `end`, `stat`, `close`, and raw SQL.
- `identity` — immutable volume identity string.
- `drop [name]` — dropped rider/file listing and access.
- `ls`, `sectors` — disk layout.
- `cat S` — hex dump sector S.
- `exec S` — load and run sector S.

**Do not confuse `cat S` and `exec S`.** One is advertised as a read/display operation; the other executes bytes from a disk sector. Treat `exec` as arbitrary code execution and do not use it on unknown sectors.

TempleOS C: is represented through the face disk layer and HDGL-SQL/block-store machinery. The ISO remains the immutable source volume; C: is the mutable disk. `disk reset` is a state-changing operation; inspect the actual face disk implementation and current store before using it.

## 6. Network and hatch

- `wifi [wired|off|hw]` lends a real adapter to a Linux face; `wifi help [N]` / `wifi more` display the built-in guide.
- `wormhole` enters the online/Ark terminal path where its module is present.
- `overlord` opens the hatch; a local key closes it.
- `overlord last` reports the prior boot's hatch log.
- `overlord disk` checks the BIOS disk path used by the hatch.
- `overlord write` widens the hatch to permit writes; white corners indicate this state.
- `overlord seal SECRET` enables the frame-authentication path; source comments say the seal lasts until reboot.
- `eye open|close|show` controls the separate eye hatch.

Do not treat the hatch as a secure remote-management service by default. The Overlord source explicitly describes an unsealed mode and a local-key-controlled opening/widening model. Review [Hardware networking](HARDWARE-NETWORK.md) before connecting it to an untrusted network.

## 7. Radio, audio and hardware

Help advertises `rf`, `say`, `hear`, `tunnel`, `zchg://`, `hdgl://`, `audio`, `picture`, `senses`, `usb`, `cores`, `nic`, and `uart`. Their presence in help does not prove a compatible controller, audio codec, NIC or USB host exists. The relevant code is under `phyllotaxis/strands/` and `phyllotaxis/basin/`.

## 8. Shutdown and preservation

Use `history` to inspect recent commands. Use `halt` or `reboot` only after writes have completed. Do not power-cycle during SQL flush, TempleOS C: write-out, block-store updates, or disk writes. Preserve the exact image, source ref, build flags, and test output when reporting a fault.

## 9. Emergency offline rule

If the shell does not start, stop trying random commands. Identify whether the failure is before MBR, in stage2, in runtime64, in the payload, or after a face/module handoff. Use the boot-path map in [Architecture](ARCHITECTURE.md), then the conservative procedures in [Repair](REPAIR.md). If a procedure is not implemented by this source tree, it is explicitly described as host-side or proposed.
