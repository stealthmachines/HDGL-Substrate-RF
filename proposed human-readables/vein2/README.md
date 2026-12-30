

# HDGL Substrate RF — gate9s-c

**A bare-metal x86-64 operating environment, with its own firmware path, UEFI entry, host-windowed runtime, and integrated HDGL substrate.**

`gate9s-c` brings together the Router64 boot chain, the HDGL substrate, TempleOS faces, hardware and audio paths, wireless networking, persistent checkpoints, fabric transfer, and the first rfOS firmware implementations.

The normal bare-metal image remains a BIOS-started image. The firmware builds are separate entry paths: `make rom` builds rfOS as a machine firmware ROM, while `make uefi` builds the UEFI application. These paths must not be confused with the ordinary USB boot image.

This README is scoped to `gate9s-c`. It distinguishes implemented code, tested behavior, and proposed development.

## 1. Install rfOS

You need a Windows, Linux, or macOS computer and a USB stick. Use 16 GB or more to accommodate the system image and the ordinary exFAT drive. **Everything on the selected stick is replaced.**

- **Windows / PowerShell:** run `irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/Install-Stick.ps1 | iex` to fetch this branch's library and build, verify the archive, unpack it, and launch the stick writer.
- **Linux / macOS:** run `sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/install-stick.sh)"` to perform the corresponding installation.

The Windows installer offers a numbered selection of available files. Use `-Skip wifi,wifi-aux` to omit selected items, `-Only exe,templeos` to select only named items, or `-Yes` to accept the selection without prompting. For example, the reusable PowerShell invocation is `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/Install-Stick.ps1))) -Skip wifi,wifi-aux`.

The library is defined by `release/LIBRARY.txt`. Each fetched item is checked against its listed SHA-256 before use. The list includes the build archive, TempleOS V5.03, wireless packs, auxiliary drivers, and the Analog QEMU rider. Proxmox Backup Server is a bring-your-own ISO; place it beside `Burn-Stick.ps1` when using the manual Windows workflow.

The installer asks you to select the USB device. Confirm its identity before proceeding. Wait for **"The stick is ready"** on Windows; if the operating system offers to format rfOS's own partition afterward, decline.

## 2. USB layout and identity

The stick has two principal regions:

- **rfOS's own space:** the first 8 GB, containing the boot image, TempleOS volume, EFI entry where supplied, rider list, and reserved rider storage.
- **The ordinary RFOS drive:** the remaining space, formatted exFAT, containing `rfos-self`, `ISOs`, `Files`, and supporting files.

Important locations include:

| Location | Purpose |
|---|---|
| LBA 0 | MBR and partition table. |
| LBA 81900 | Private key sector. |
| LBA 81920 | TempleOS V5.03 volume. |
| LBA 131072 | UEFI partition location. |
| LBA 4190208 | Rider list. |
| LBA 2048 | HDGL-SQL module in the normal image layout. |

The ordinary drive is not a duplicate of everything in rfOS's own space. Files placed in `ISOs` and `Files` are available through the stick's rider and file paths.

The installer creates a new private key for the stick. A copy is kept in `Documents\rfOS key` on Windows or `~/rfOS key` on Linux and macOS. Reuse it with `Burn-Stick.ps1 -Key [key-file]` on Windows or `KEY=[key-file]` before the Linux/macOS installer command. The key is not the built-in ark administrator key.

## 3. Start rfOS

There are three distinct ways to start or test the system:

- **Host-windowed runtime:** double-click `rfos-self.exe` on Windows or run `rfos-self-linux-x86_64` on Linux. **F5** opens the Ark terminal. **F6** opens an ISO from the stick.
- **Normal bare-metal image:** boot the stick through its legacy BIOS/CSM entry. Do not select a UEFI entry for this path.
- **UEFI door:** boot `EFI\BOOT\BOOTX64.EFI` from the EFI partition when the stick contains the UEFI entry. This path obtains the firmware memory map and framebuffer, exits UEFI boot services, and transfers control to rfOS.

The expected runtime prompt is:

`Router64-RF>`

Start with `help`, `info`, `dna`, `hw`, and `omega` to inspect the command tree, system, hardware, and lattice.

The normal BIOS image and the UEFI image are built separately. A successful BIOS boot does not prove UEFI startup, and a successful QEMU firmware test does not prove that a physical motherboard can initialize its own DRAM without vendor firmware.

## 4. Keyboard, screen, and faces

rfOS uses a nested face model. Face 0 is the immutable rfOS base. `moire rfos` opens a mutable rfOS face with its own screen, prompt, and colours. TempleOS, C64, Alpine, and World are additional environments in the manifold.

Navigation and interaction:

- **F12 (tap):** move to the next face at the current level.
- **Shift+F12:** move into the faces nested inside the current one.
- **F12 (hold):** show the current face full-screen.
- **Ctrl+F12:** enter the face beneath the pointer.
- **Scroll Lock:** return keyboard and mouse ownership from live TempleOS mode.
- **Up/Down:** recall commands; **PgUp/PgDn:** scroll output.
- **Mouse:** left-click selects, drag selects text, double-left-click selects a word, right-click copies, and a second right-click pastes.

The shell equivalents include `view` to cycle pictures, `view console` for the console, `view templeos` for TempleOS, `view rfos` for the rfOS face, and `view split` for split view.

A face can continue running while another face is displayed. A blank or apparently frozen picture is not by itself proof that the underlying face has stopped.

## 5. Command environment

The command interface is divided into runtime and payload layers. `boot/runtime64.asm` contains direct runtime handlers; `phyllotaxis/omega.asm` contains the substrate dispatcher and help tree. Use `help` to list the available branches and `help [branch]` to inspect a branch.

| Area | Commands and purpose |
|---|---|
| System | `info` displays system information; `dna` displays the hardware genome; `uptime` displays phi-tick count; `ps` displays process or consensus state. |
| Lattice | `omega [N]` displays or selects an Omega node; `tick` advances the lattice; `dn` displays Dₙ(r); `aphase` displays phase; `wave` displays the strand-wave aggregate; `phi` displays phi-depth; `tree` displays the graph tree. |
| Transform | `glyph N S` sets a bounded node state; `xform N` reads a transform; `b4096 N` encodes a node using B4096. |
| Faces | `moire rfos` opens a mutable rfOS face; `moire templeos ...` controls TempleOS; `face` reports face state; `face settle` settles faces to their next UNLOCK-to-LOCK edge. |
| Storage | `disk` inspects disks; `identity` displays volume identity; `sql` enters the store; `drop` lists dropped files; `cat S` reads a sector; `exec S` executes a sector payload. |
| Hardware | `hw`, `cores`, `nic`, `uart`, `audio`, `vmx`, `usb`, `senses` inspect hardware and device paths. |
| Radio and sound | `rf`, `say`, `hear`, `tunnel`, `zchg://`, and `hdgl://` expose the communication paths. |
| Network | `wifi`, `wormhole`, `fab`, and `overlord` expose wireless, Ark, fabric, and hatch functions. |
| Picture | `picture [secs]` and `picture omega [secs]` expose the display and Omega picture paths. |
| Console | `reboot`, `halt`, `cls`, and `history` control or inspect the console. |
| Games | `games nik` starts Ninja Nik; `game` is an alternate command word. |

The command tree is not proof that every command is fully implemented in every build. In particular, the audited runtime handlers for `ls`, `sectors`, and `strand` include incomplete paths. Use `cat` to inspect sectors; do not use `exec` as a read-only inspection command.

## 6. TempleOS as a face

TempleOS V5.03 is an internal face, not a separate BIOS hand-off. The immutable ISO is T:; the mutable C: volume is maintained separately through the storage system.

Use `moire templeos new` to create a fresh TempleOS face, `moire templeos` to return to the kept face, and `moire templeos boot` to boot from its mutable C: volume. `moire templeos isos` lists indexed ISO names; `moire templeos iso [NAME]` selects one by name, while `moire templeos iso1` and `moire templeos iso2` select the indexed slots.

The execution modes have different meanings:

- `moire templeos gateless` starts a fresh TempleOS face stepped by rfOS without VT-x.
- `moire templeos both` runs the stepper and lattice gate together.
- `moire templeos self` uses the lattice gate against TempleOS live memory.
- `moire templeos let` treats the ISO bytes as gate input without running a TempleOS guest.
- `moire templeos holyc [PROGRAM]` lowers HolyC source or reads a TempleOS disc file and executes it through the lattice gate.

For live interaction, `moire templeos type [TEXT]` sends guest keystrokes, `moire templeos screen` inspects the guest screen and status, and `moire templeos live` gives the guest keyboard and mouse ownership until Scroll Lock. `moire templeos off` returns the display to rfOS.

The guest's own OS can also host the inner substrate: `moire templeos inner [COMMAND]` runs a supported command through that inner environment.

## 7. HolyC and development inside TempleOS

The HolyC gate reads TempleOS files from its own RedSea disc, including `.Z` files expanded using TempleOS's LZW method. `moire templeos holyc T:/Demo/Print.HC.Z` is an example of reading and executing a program from the ISO.

The implementation includes a host-side reference twin in `tools/holyc_to_lz.py`, the rfOS-side lowering and execution path in `phyllotaxis/manifold/face_holyc.asm`, and tests under `tests/holyc/`. The gate uses 768-bit Z[φ] cells and the visitor interface supports the defined HolyC opcode set, with bounds on program length, jumps, execution steps, and print formatting.

TempleOS itself remains an interactive development environment. Create or edit HolyC files in the guest, compile and run them, then save them to the guest filesystem. A live definition, a saved source file, a persistent guest file, and a change integrated into the boot image are four different states. Verify each separately.

## 8. Storage, identity, and persistence

The storage interface includes `disk` for disk inspection, `identity` for the immutable volume identity, `sql` for HDGL-SQL, `drop` for files dropped onto the stick, and `cat S` for sector inspection. `exec S` loads and executes a sector payload and must be treated as an execution operation, not a viewing operation.

The SQL module is loaded from the image's storage region. Its command family includes `sql open [SECRET]`, `sql put`, `sql get`, `sql del`, `sql begin`, `sql end`, `sql stat`, and `sql close`; raw SQL statements can also be passed through the `sql` entry point. Exact statement grammar depends on the storage module included in the build.

TempleOS's mutable disk has its own inspection and maintenance commands: `moire templeos disk` displays face-disk state, `moire templeos disk check` runs its check, `moire templeos disk trace` inspects disk trace information, `moire templeos disk last` shows the last trace record, and `moire templeos disk box` displays the trace box. `moire templeos disk reset` is destructive to the mutable face disk; preserve the state before using it.

### Automatic checkpoints

`gate9s-c` includes the face checkpoint module. A stepped face can checkpoint approximately once per minute, keeping its state and only the pages that changed since the previous checkpoint. Two alternating checkpoint areas are used so an interrupted write can leave the other complete checkpoint intact.

The checkpoint module is loaded separately from the main payload. Its commands include `moire templeos keep on` to enable checkpointing, `moire templeos keep off` to disable it, `moire templeos keep resume` to resume the newest whole checkpoint, and `moire templeos keep step [N]` or `moire templeos keep steps [N]` to set the step limit for a work piece.

The checkpoint code checks available RAM and verifies that other partitions and listed riders do not overlap the reserved checkpoint areas before writing. A checkpoint is not a replacement for a source backup or a full image backup.

## 9. Fabric checkpoint transfer

The carry module adds checkpoint transfer through the fabric. It is a separate module, loaded through the wormhole path.

Use `fab give` to offer the newest complete checkpoint area and `fab take` to request and receive an offered checkpoint. A checkpoint is accepted only when its `Sigma_Omega` matches the receiving build. The receiver requests data in bounded pieces; the header is written last so an interrupted transfer does not replace a previously complete checkpoint.

The transfer uses the fabric transport and its key. It is not a generic file-transfer facility, and it does not imply that arbitrary builds can exchange checkpoints. Both members must run a compatible build and the checkpoint must belong to that build.

## 10. Hardware and USB

Use `hw` for the hardware census, `cores` for core information, `nic` for network interfaces, `uart` for serial hardware, `audio` for sound hardware, and `vmx` for virtualization support.

The USB entry points include `usb`, `usb watch`, `usb ehci`, and `usb uhci`. They expose the USB controller and input paths. Controller ownership, port routing, and the boot device's connection affect which devices rfOS can operate after taking control.

The H81 Pro BTC and X58/ICH10 systems are important physical test targets. The X58 path includes EHCI and UHCI support for older chipsets. A controller that enumerates is not necessarily delivering working input reports; diagnose physical connection, controller initialization, enumeration, driver support, and actual I/O separately.

## 11. Wired and wireless networking

The wireless path starts with `wifi hw`, which inspects available adapters and driver recognition. `wifi` starts the wireless face; select a network, enter its key, and wait for the online message. The key is displayed as dots and is not retained as a reusable password. `wifi help` displays the adapter guide, `wifi help [N]` selects a section, `wifi wired` selects the wired path, and `wifi off` returns the adapter and stops the wireless face.

The `wifi` path lends a network adapter to a stepped Linux face through the hardware gate. It does not mean that rfOS has a native driver for every adapter. The stick library provides the core wireless pack and auxiliary driver material. The Proxmox pack is available as a fallback. Consult `docs/WIRELESS.md` for PCI IDs, driver families, USB adapter constraints, firmware requirements, and failure diagnosis.

For the Ark, `wormhole` opens the interactive terminal. The `look`, `n`, `s`, `e`, `w`, `u`, `d`, and `talk [WORDS]` commands navigate and communicate in the world; `quit` or `exit` leaves the terminal. `wifi` and `wormhole` are separate operations: joining a network does not itself prove that the Ark relay is reachable.

## 12. Radio, audio, and communication

The RF path uses the audio hardware and the octave-ladder modem. Its command family includes `rf cal` for calibration, `rf loop` for local loop testing, `rf send` for transmission, `rf recv` for reception, `rf get` for retrieval, `rf carrier` for carrier visualization, and `rf regs` for register inspection.

Carrier visualization modes include `rf carrier tones`, `rf carrier waterfall`, and `rf carrier static`. `rf noise` inspects or controls the software noise path. The `audio` command inspects the audio hardware, while `senses` exposes the sensing subsystem.

For sound communication, `say [TEXT]` sends words as tones and `hear [SECS] mic` listens through the microphone. `say key [SECRET]` sets a shared secret for the sound path. The `tunnel` command family includes `tunnel serve [N]`, `tunnel name [NAME] [VALUE]`, `tunnel mic`, and `tunnel loop [URL]`.

The named address families include `zchg://[NAME]` and substrate resource addresses such as `hdgl://genome`, `hdgl://lattice`, `hdgl://field`, `hdgl://ring`, `hdgl://flash`, and `hdgl://omega`. Not every address is available over every transport.

A successful software loop does not prove that a physical audio or radio path is calibrated. Record the codec, sample rate, input/output route, and test environment.

## 13. Overlord and the eye

The Overlord hatch uses raw Ethernet EtherType `0x88B5`. It is a local maintenance path, not an internet-facing service. `overlord` opens the hatch in its default mode, `overlord last` inspects its retained log, `overlord disk` inspects disk-related state, `overlord write` enables the write path, and `overlord seal [SECRET]` configures sealing. The boot controls are `overlord boot write`, `overlord boot read`, and `overlord boot off`.

A local key press closes the hatch. Keep it on a trusted local network and open write access only when needed. The hatch can expose shell operations, memory inspection, and stick-writing operations; treat it as privileged access.

The eye is a separate interface using EtherType `0x88B6`. Its command family includes `eye open`, `eye close`, and `eye show`. Do not confuse the eye transport with the Overlord hatch transport.

## 14. Firmware: rfOS as the machine's own firmware

`gate9s-c` includes the first rfOS firmware path, designated **fw0**. This is a separate build from the ordinary BIOS image.

- Run `make rom` to build `build/rfos.rom`, a 1 MiB firmware ROM.
- Run `make gatefw` to build and execute the firmware test suite.
- Test in QEMU with `qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio`.

In this mode the CPU starts at rfOS's reset vector. No SeaBIOS or vendor BIOS is run before rfOS. The ROM establishes the startup environment, initializes the supported PCI bus-0 BARs, brings up text display and keyboard controller paths, probes RAM by touch, and copies the runtime and payload into memory.

The fw0.1 line removes inherited BIOS structures from the execution path: no IVT, no IDT, no BIOS data area, and no return to real mode after reset. The firmware's own Ω pair records the hardware touches from reset and is folded into the lattice census.

**Verification boundary:** fw0 and fw0.1 were tested in QEMU. They are not proof of a physical motherboard replacement firmware. In particular, real DRAM training is not implemented by this path. A real board's memory controller must be initialized before ordinary DRAM can be used. No motherboard flash chip or card ROM is written by these builds.

## 15. UEFI startup

The UEFI door is a PE32+ EFI application assembled from `boot/rfos_uefi.asm`. It contains the UEFI version of the rfOS firmware image and starts from the standard `EFI\BOOT\BOOTX64.EFI` location.

- Run `make uefi` to build `build/RFOSX64.EFI`.
- The UEFI entry obtains the firmware memory map and graphics framebuffer, validates the memory it intends to use, and calls `ExitBootServices`.
- After leaving UEFI, rfOS owns the machine and uses its framebuffer-backed 80×25 screen.

The UEFI runtime and payload are built with `-DRFOS_UEFI`; the normal BIOS image and the `rfos.rom` firmware build do not carry those framebuffer-specific bytes. The build checks that the BIOS and UEFI payloads retain matching symbols.

The UEFI door does not write to disk or flash. Its framebuffer and memory-map handling are part of the startup handoff, not a claim of universal GPU support.

`tests/gateuefi.sh` exercises the UEFI path in QEMU across its configured machine and display profiles. Treat those results as QEMU verification, not as physical motherboard certification.

## 16. Analog QEMU 2.0 rider

The Analog QEMU 2.0 rider packages the firmware ROM with launch scripts and instructions. Build it with `make rider`, which creates `build/analog-qemu.zip`. The package includes the ROM and platform launch files.

To refresh the library copy after changing the ROM, run `make rider-library`. This updates `release/fw/analog-qemu.rider` and its SHA-256 entry in `release/LIBRARY.txt`, allowing the stick wizard to offer it as a rider.

The rider runs rfOS firmware in QEMU. It does not flash a motherboard or GPU. It is intended as a portable firmware test environment across supported QEMU host platforms.

## 17. Build from source

The main image is built with NASM and the linker. Run `make` to build the normal image and the hosted proof targets. The principal output is `build/hdgl_substrate_rf.img`.

Useful build targets:

| Command | Result |
|---|---|
| `make` | Builds the normal rfOS image and hosted proof targets. |
| `make qemu` | Starts the normal image in QEMU. |
| `make gates` | Runs the manifold gate suite and identity check. |
| `make identity` | Computes the build identity; `ISO=[path]` includes the TempleOS volume. |
| `make rom` | Builds `build/rfos.rom`, the fw0 firmware image. |
| `make uefi` | Builds `build/RFOSX64.EFI`, the UEFI door. |
| `make rider` | Builds the Analog QEMU 2.0 rider archive. |
| `make rider-library` | Refreshes the library rider and checksum after a ROM change. |
| `make gatefw` | Runs the firmware build and QEMU firmware tests. |

The build uses NASM and `ld` for the core assembly. Python tools under `tools/fw/` prepare the font, pack firmware images, generate the rider, and compare build symbols. They are host-side build tools, not rfOS runtime dependencies.

Build configuration includes `HDGL_METAL`, `NO_OVERLORD`, `HDGL_INNER`, `RFOS_FIRMWARE`, `RFOS_UEFI`, and `STRAND_MASK`. A source file existing in the repository does not prove it is included in every image; record the build flags with the artifact.

## 18. Release contents and verification

The stick installer uses the `build/gate9s-c.zip` archive and the release library. The archive SHA-256 is:

`9395f0e36f6554ac9f635197a6b419904ac39c1c61ca96d41053071194d08de8`

The TempleOS V5.03 ISO archive SHA-256 is:

`3bd8e0ba743c10a7d299f6a24f8cd687b887f5ef6be04aecbd246e3c89b5373a`

The library includes:

- `build/gate9s-c.zip` — rfOS build, burner, host runtime files, Overlord client source, and Alpine driver material.
- `release/TempleOS-V5.03.ISO.zip` — immutable TempleOS V5.03 face image.
- `wifi` — wireless core pack.
- `wifi-pmx` — Proxmox wireless fallback pack.
- `wifi-aux` — auxiliary wireless drivers and firmware.
- `analog-qemu` — Analog QEMU 2.0 firmware rider.
- `pbs` — Proxmox Backup Server ISO, supplied by the user rather than fetched.

Each library item has its own SHA-256. The installer verifies fetched files before writing them to the stick.

## 19. Source and documentation map

| Path | Purpose |
|---|---|
| `boot/runtime64.asm` | Runtime shell and direct command handlers. |
| `boot/rfos_rom.asm` | fw0 reset-vector firmware ROM. |
| `boot/rfos_uefi.asm` | UEFI entry application. |
| `boot/fb_screen.asm` | Framebuffer-backed UEFI screen. |
| `phyllotaxis/omega.asm` | Main payload dispatcher and help tree. |
| `phyllotaxis/basin/hw_gate.asm` | Hardware gate and device interaction. |
| `phyllotaxis/manifold/face_firmware.asm` | Guest virtual firmware. |
| `phyllotaxis/manifold/face_holyc.asm` | HolyC lowering and execution. |
| `phyllotaxis/manifold/face_ckpt.asm` | Face checkpoint implementation. |
| `phyllotaxis/manifold/face_keep.asm` | Checkpoint module entry and state. |
| `phyllotaxis/strands/keep.asm` | Save/restore and checkpoint module. |
| `phyllotaxis/strands/carry.asm` | Fabric checkpoint transfer. |
| `phyllotaxis/strands/wormhole.asm` | Ark terminal and fabric transport path. |
| `phyllotaxis/strands/lend.asm` | Wireless adapter lending path. |
| `phyllotaxis/strands/overlord.asm` | Overlord hatch. |
| `tools/fw/` | Firmware font extraction, ROM packing, rider creation, and symbol checks. |
| `tools/road/` | Stick installation and burning tools. |
| `tests/gatefw.sh` | Firmware test suite. |
| `tests/gateuefi.sh` | UEFI test suite. |
| `tests/gate_suite.sh` | Main manifold gate suite. |

Additional documentation:

- `build/README.md` — gate9s-c build archive and stick layout.
- `docs/VERSIONS.md` — historical gate chronology.
- `docs/LAYER_MAP.md` — source layers and symbol mapping.
- `docs/WIRELESS.md` — offline wireless guide.
- `docs/FIRMWARE.md` — firmware design, evidence, and future stages.
- `FIELD-MANUAL.md` — extended offline operating, repair, and development manual.

## 20. Verification and development boundaries

Use the following evidence categories when describing a feature:

| Evidence | Meaning |
|---|---|
| Source-defined | Implementation exists in source. |
| Build-included | The relevant code is included in the build. |
| Build-verified | The build completed successfully. |
| QEMU-tested | The behavior was tested in an emulator. |
| Hardware-tested | The behavior was tested on physical equipment. |
| Release-verified | The behavior was checked in a named release artifact. |
| Proposed | A design awaiting implementation or verification. |
| Unverified | Available evidence is insufficient to establish behavior. |

Important boundaries for `gate9s-c`:

- Firmware ROM startup is QEMU-tested; physical DRAM training remains unimplemented.
- UEFI startup and framebuffer operation are tested in QEMU; this is not universal physical GPU verification.
- Checkpointing and fabric carry are implemented as separate modules; successful transfer requires compatible build identity.
- Wireless support depends on the actual adapter, driver pack, firmware, and controller path.
- A local network connection does not prove that the Ark relay is reachable.
- The Analog QEMU rider does not flash physical hardware.
- The local LLM bridge described in the field manual is a **proposed integration**, not an existing rfOS command or verified `gate9s-c` feature.

## 21. Firmware development roadmap

The current firmware work is deliberately separated from physical flash modification.

`make rom` builds fw0; `make uefi` builds the UEFI door. `docs/FIRMWARE.md` records the next stages, including reading device ROMs, running vendor firmware as stepped faces, preserving device initialization traces, and replaying them where appropriate.

The documented future stages include `fw self`, read-only PCI ROM and SPI flash inspection, and later device-specific experiments. Those stages are not claims that rfOS currently replaces every motherboard, GPU, NIC, router, modem, or mobile-device firmware.

No motherboard flash chip or card ROM is to be written as part of these current build commands. Physical firmware replacement requires explicit authorization and a recoverable hardware plan.

## 22. Updating this README

This file describes the `gate9s-c` branch. Verify any new command or capability against the branch source, its build inclusion, and its test evidence before documenting it as implemented.

For a README-only change, stage and inspect only this file:

```bash
git add README.md
git diff --cached --name-status
git diff --cached --check
git diff --cached
```

The expected staged status is `M README.md`. Do not stage unrelated files or delete historical material. After reviewing the staged diff, commit and push the branch:

```bash
git commit -m "Update gate9s-c README"
git push origin HEAD:gate9s-c
```

**Version rule:** preserve history, identify the target revision, and distinguish implementation from proposal. The README should describe what this branch actually contains, not silently inherit later work.

