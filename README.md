# HDGL-Substrate-RF

**A whole computer, from power-on to the radio output, built from HDGL pieces.**

Router64 brings the x86-64 machine up; rfOS takes over the hardware and runs the substrate as one system. The project is built around a single lattice and a small set of paths through it: boot, memory, devices, storage, faces, sound and radio. This is experimental bare-metal work, not a conventional Linux distribution and not a claim that every documented path works on every PC.

The easiest way to meet it is still to make the stick and boot it. The deeper manuals are there when you want to understand exactly what is running, how it was built, or how to recover it without internet access.

## Start here: your own rfOS stick

You need a computer (Windows, Linux or macOS) and a USB stick of 16 GB or more.
**Everything on the stick is erased.**

1. Plug in the stick.
2. Paste the one line for your computer and press Enter.

   **Windows** (PowerShell):

   ```powershell
   irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/Install-Stick.ps1 | iex
   ```

   **Linux or macOS** (Terminal):

   ```sh
   sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/install-stick.sh)"
   ```

3. Windows: a list shows what goes onto the stick, everything ticked (rfos-self for
   Windows and Linux, its source, the drivers, TempleOS, the wifi pack and its aux, every
   ISO in the library). Type numbers to untick, Enter when it is right. Whatever is
   ticked and not downloaded yet is fetched and checked first; run the line again any
   time to bring the folder to a new choice. The same names work as flags:

   ```powershell
   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/Install-Stick.ps1))) -Skip wifi,wifi-aux
   ```

   (`-Only exe,templeos` takes just those, `-Yes` asks nothing.) The ISO library is
   `release/isos` with one line each in `release/LIBRARY.txt`; an ISO of your own goes
   in the `isos` folder beside Burn-Stick.ps1.
4. Allow it when asked (Windows: **Yes**; Linux or macOS: your password). Pick your stick from the list.
5. Wait for **"The stick is ready"**. If your computer offers to format anything, say no.

**Using it:** the stick shows up as a drive called **RFOS**. Double-click
`rfos-self.exe` on it to start rfOS in a window. **F5** opens the ark. Copy ISOs
into the `ISOs` folder and files into `Files`. You can also start a computer
from the stick (legacy BIOS boot).

**Your key:** the stick gets a key of its own, made new for you. A copy is kept
in `Documents\rfOS key` (Windows) or `~/rfOS key` (Linux, macOS). Keep it private,
because whoever holds it is you in the ark. To make the stick again with the same
key: `Burn-Stick.ps1 -Key <that file>` on Windows, or put `KEY=<that file>` in front
of the line on Linux or macOS.

**Yours is yours:** your key is never an admin key. The ark's admin
(ZCHG.org's key, built in) reaches only the shared ark. Your own instance on
your own computer is your castle.

What the one line does, and the files it fetches: [build/README.md](build/README.md).

> **SECURITY WEAKNESS in this build: crumbs in RAM that survive a reset.** The stepper
> writes the face's place and step count into RAM a reset keeps (`GX_CRUMB`, 0x36F80000),
> and the hatch can read it. It is a bench aid, to be removed or narrowed to the user-only
> eye before release. See [RELEASE-BLOCKERS.md](RELEASE-BLOCKERS.md).

> **Security note:** the current build documents a RAM-resident face trace (`GX_CRUMB`, `0x36F80000`) that can survive a reset and be read by the hatch. Treat this as a development/bench limitation, not a release-hardened privacy boundary. See [RELEASE-BLOCKERS.md](RELEASE-BLOCKERS.md).


## What rfOS is

- **Router64 boot chain:** starts the machine and enters the 64-bit runtime.
- **One substrate payload:** the HDGL layers run together rather than as separate hosted programs.
- **A hardware gate:** devices are discovered and accessed through the machine's own hardware path.
- **Faces:** rfOS can run nested, mutable views of itself; TempleOS can also run as a face.
- **Storage:** HDGL-SQL and the block store provide persistent state, including TempleOS's mutable C: volume.
- **Sound and radio:** audio hardware carries framed data; the octave-ladder modem and waterfall/static carriers provide different signal paths.
- **Networking:** the Overlord hatch provides a raw-Ethernet control path; the wireless path lends a supported adapter to a stepped Linux environment, then reaches the ark through `wormhole`.

These are project capabilities with different evidence levels. A feature described here may be QEMU-tested, hardware-tested on a named machine, historical, or still limited. Read the evidence before relying on it.

## What has been demonstrated

The project history records these major milestones:

- A single Router64 + HDGL image, first exercised in QEMU.
- Audio transport and an octave-ladder modem, followed by a real audio-cable test on the H81 Pro BTC.
- HDGL-SQL storage and persistent TempleOS C: state.
- TempleOS and mutable rfOS faces, including stepping TempleOS without VT-x.
- USB keyboard/mouse and storage paths, hardware discovery, and the Overlord raw-Ethernet hatch.
- HolyC programs from TempleOS's own disc lowered onto the lattice.
- Wireless adapter lending and an ark terminal path, with adapter support dependent on the driver/firmware pack and hardware.

The recorded gate chronology and test boundaries are in [docs/VERSIONS.md](docs/VERSIONS.md). Do not read a milestone as proof that every later build, adapter or motherboard has the same result.

## First things to try

At the `Router64-RF>` prompt, begin with inspection:

| Command | Purpose |
|---|---|
| `help` | Show the command branches advertised by this build |
| `info` | Show runtime information |
| `hw` | Inspect the hardware census |
| `usb` | Inspect USB devices |
| `cores` | Inspect or advance the core path, depending on build |
| `disk` | Inspect storage |
| `wifi hw` | Identify network adapters and known driver matches |
| `wifi help` | Read the on-stick wireless guide |

Command availability depends on the selected payload and build flags. The prompt's help is an interface, not proof that a handler is implemented. For exact parser paths, compile guards and side effects, use the [canonical command reference](proposed%20human-readables/vein4/COMMAND-REFERENCE.md).

**Avoid using `exec`, disk-write operations, or Overlord write mode as exploratory commands.** They can execute or modify data. Read the storage and field guides first.

## Build and boot

The stick installer above is the simplest supported entry. For source builds, start with the repository [build guide](build/README.md) and the Makefile. Do not mix boot sectors, runtime, payload, ROM or UEFI artifacts from different revisions unless their layout and build definitions have been checked together.

The project has distinct build paths: the ordinary BIOS-bootable image, rfOS ROM/firmware builds, UEFI-related targets and test/analog riders. They are not interchangeable. The firmware manual records entry paths, compile definitions, test environments and known limits: [firmware lineage](proposed%20human-readables/vein4/FIRMWARE.md).

## Documentation map

**Start with the field library:** [vein4 — canonical-first field reference](proposed%20human-readables/vein4/README.md).

| Need | Read |
|---|---|
| What counts as canonical evidence | [CANON.md](proposed%20human-readables/vein4/CANON.md) |
| Boot and runtime architecture | [ARCHITECTURE.md](proposed%20human-readables/vein4/ARCHITECTURE.md) |
| Commands, handlers and side effects | [COMMAND-REFERENCE.md](proposed%20human-readables/vein4/COMMAND-REFERENCE.md) |
| Gates, code paths and build families | [VERSION-TO-CODE.md](proposed%20human-readables/vein4/VERSION-TO-CODE.md) |
| Firmware-only builds | [FIRMWARE.md](proposed%20human-readables/vein4/FIRMWARE.md) |
| Disk layout and storage operations | [STORAGE.md](proposed%20human-readables/vein4/STORAGE.md) |
| Overlord, Wi-Fi and networking | [NETWORKING.md](proposed%20human-readables/vein4/NETWORKING.md) |
| Offline diagnosis and recovery | [FIELD-GUIDE.md](proposed%20human-readables/vein4/FIELD-GUIDE.md) |
| Tests and what they establish | [TEST-EVIDENCE.md](proposed%20human-readables/vein4/TEST-EVIDENCE.md) |
| Source files and implementation anchors | [SOURCE-INDEX.md](proposed%20human-readables/vein4/SOURCE-INDEX.md) |
| Planned or unimplemented work | [PROPOSALS.md](proposed%20human-readables/vein4/PROPOSALS.md) |

Other project references remain useful: [wireless field guide](docs/WIRELESS.md), [version history](docs/VERSIONS.md), [layer map](docs/LAYER_MAP.md), and [HolyC scripts](docs/HOLYC_SCRIPTS.md).

## Evidence and scope

The canonical-first manual uses explicit evidence labels: source-defined, advertised, build-included, build-verified, QEMU-tested, hardware-tested, release-identified, historical, proposed and unresolved. Those labels matter. Source presence is not build inclusion; a successful build is not a runtime test; a QEMU pass is not a physical-board pass.

The manual's source audit is pinned to the revision named inside its [README](proposed%20human-readables/vein4/README.md). If implementation changes after that audit, affected claims need to be checked again. The gate history is useful context, but it does not silently update the audit.

## Licensing

Original authors retain their applicable original licensing. Other files remain subject to the parent project's notice: [ZCHG.org licensing notice](https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440). See also [LICENSE](LICENSE).
