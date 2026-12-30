# Architecture field guide

## 1. Boot chain and execution layers

At the `gate9s-c` baseline, the system is organized around a boot chain, a 64-bit runtime shell, a substrate payload, and the payload's manifold/strand modules.

### Runtime shell

`boot/runtime64.asm` is the first substantial runtime layer after the boot handoff. It owns the serial/console shell, input, display composition, direct runtime handlers, and the call into the payload.

The runtime's command dispatcher tries its own handlers first. A handler reports whether it accepted the line. If no runtime handler accepts it, the runtime calls the payload's `sub_dispatch`.

### Substrate payload

`phyllotaxis/omega.asm` exports the payload header and shell hook. The payload supplies `sub_dispatch`, `sub_boot`, and a help tree. The current `help` tree is authored in this file and is the user-facing branch index.

The payload also initializes the layer checks, storage, hardware census, and module interfaces. Some module code is included conditionally at assembly time.

### Manifold and strands

The manifold contains face implementations and stateful execution environments. Strand modules provide subsystem interfaces such as RF, tunnel, wireless, Overlord, drop, senses, and picture.

A command's existence in one module does not prove that the module is linked into every build. Check assembly includes and defines for the actual image.

## 2. Faces

A face is an operating environment stepped/hosted by the substrate.

### TempleOS face

The TempleOS face boots the original TempleOS ISO and provides the guest environment needed for it to run. The face implementation supplies virtual BIOS services to the guest, including screen, disk, memory-map, keyboard, clock, and related paths.

The face can run through distinct modes:

- **VT-x path:** the faster hardware-virtualized route when available and built.
- **gateless:** rfOS steps the face without VT-x.
- **both:** gateless execution with the lattice gate operating beside it on the ISO bytes.
- **self:** gateless execution with gate input drawn from TempleOS's live memory.
- **let:** ISO bytes are the gate input; no guest OS is run.

These modes are not synonyms.

### rfOS face

The rfOS face is a mutable, rebootable face with its own C: disk. It can be started, rebooted, or refreshed from the current boot image. Its field has persistence support in the version history.

### Inner OS

The project history records rfOS running inside TempleOS in the guest's ring 0. The TempleOS face reserves memory for this inner image and routes `moire templeos inner <command>` to it.

### C64 and Alpine faces

The help tree lists `c64` and `alpine` as dialect faces with `exit` to leave. Treat them as face environments, not as host operating systems installed on the physical disk.

## 3. Hardware as a substrate

The hardware gate is described as one census and one transform for hardware touches. The hardware census enumerates PCI functions and their resources; the hardware layer uses class-based discovery rather than each subsystem inventing its own bus scan.

The ROM firmware lineage extends this idea to touches made from reset. fw0.1 steps its own Omega pair during port, RAM, and display-memory operations, then folds that pair into the system census.

## 4. Storage

Storage has several layers:

- Physical disk access and device discovery.
- HDGL-SQL store module and its backing disk path.
- Block store and signed roots for face payloads and persistent state.
- Face-specific mutable C: disks, including TempleOS and rfOS.
- Checkpoint/save data and black-box traces.

Do not collapse these into “the disk.” The face C: is logically private to a face; the store/block layer is the mechanism that persists it.

The runtime shell has direct sector operations (`cat`, `exec`) and an SQL module-loading path. The payload also exposes storage commands. Their prerequisites and limitations differ.

## 5. Networking and communications

### Overlord hatch

The Overlord hatch uses raw Ethernet EtherType `0x88B5` and an RTL8168-specific path in the current source. It can accept remote shell commands and return output. The `overlord write` option expands the cable's authority to memory/disk writes. `overlord seal <secret>` restricts accepted frames by the configured secret.

### Eye

The eye uses EtherType `0x88B6` and is a separate hatch path.

### Wormhole and fabric

The wormhole is the online Ark terminal. Its interactive commands include sending/fetching named riders and fabric administration. It is not the same thing as the Overlord hatch.

### Wi-Fi

The wireless module can lend an adapter to a Linux face. Its source describes PCI adapter discovery and a USB-adapter path. The guide commands are local help carried with the image; they do not imply that the machine itself has internet access.

### RF modem and say/hear

The RF shell exposes calibration, send/get/loop/receive, carrier and noise operations. The say/hear path handles sealed word frames. These are distinct command families.

## 6. Build variants and conditional code

The source documents conditional build paths, including `HDGL_METAL`, `NO_OVERLORD`, `HDGL_INNER`, and firmware-specific defines such as `RFOS_FIRMWARE` and `RFOS_UEFI`.

Consequences:
- Some hardware or hatch commands are metal-only.
- `NO_OVERLORD` removes the hatch path from the image.
- Inner-OS support depends on its build define.
- Firmware builds bypass ordinary BIOS image loading because the ROM has already placed runtime and payload.
- UEFI and BIOS/ROM paths can have different display and handoff code.

Always identify the image variant before diagnosing a missing command.

## 7. Persistence and recovery

Three persistence mechanisms must be distinguished:

1. **Session save/restore:** saves/restores a face session to/from the stick.
2. **Automatic checkpoints:** periodically preserve face state; the source describes a default minute interval and bounded checkpoint steps.
3. **Mutable C: disk:** preserves the face's own disk contents independently of its current RAM execution state.

A face checkpoint is not the same as a C: disk backup. A saved session is not necessarily a complete image of every physical disk. Consult the release-specific implementation before relying on any one mechanism as a full backup.
