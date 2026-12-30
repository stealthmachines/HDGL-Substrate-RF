

# HDGL Substrate RF — gate9r-z

**A bare-metal x86-64 operating environment built around the Router64 boot chain and the HDGL substrate.**

`gate9r-z` boots through legacy BIOS into long mode, then runs the substrate as a flat payload. The build uses NASM and the linker; the Windows and Linux host-windowed runtimes are separate from the bare-metal boot path.

This README describes the `gate9r-z` release only. Later branch work and proposed features are not treated as part of this release.

## 1. Install rfOS

You need a Windows, Linux, or macOS computer and a USB stick of at least 16 GB. **The installer erases the selected stick.**

- **Windows / PowerShell:** run `irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/Install-Stick.ps1 | iex` to fetch and launch the stick installer.
- **Linux / macOS:** run `sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/install-stick.sh)"` from a terminal.

On Windows, the installer presents a selectable list of release contents. The default selection includes the Windows and Linux host runtimes, source, drivers, TempleOS, wireless files, and the ISO library. Enter item numbers to deselect files, then press Enter to continue. Use `-Skip wifi,wifi-aux` to omit selected items, `-Only exe,templeos` to fetch only named items, or `-Yes` to accept the selections without prompting. For example, the reusable PowerShell invocation is `& ([scriptblock]::Create((irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/Install-Stick.ps1))) -Skip wifi,wifi-aux`.

The ISO library is indexed by `release/LIBRARY.txt`; the ISO files themselves are in `release/isos`. To add your own ISO, place it in the `isos` folder beside `Burn-Stick.ps1`.

Approve the installer when prompted, select the correct USB device, and wait for **"The stick is ready"**. If the operating system subsequently offers to format the stick, decline. The finished stick appears as a drive named `RFOS`.

## 2. Start rfOS

There are two ways to run the release:

- **Host-windowed:** double-click `rfos-self.exe` on Windows, or run `rfos-self-linux-x86_64` on Linux. Press **F5** to open the ark.
- **Bare metal:** boot from the USB stick using its legacy BIOS/CSM entry. Do not select a UEFI boot entry. The release uses the legacy BIOS boot path.

For a manually written image, use Rufus in **DD image mode**. The full image is `gate9r-z_full.img`; the smaller `gate9r-z_boot_area_only.img` contains the first 1 MB boot area and is intended for boot-area replacement when retaining the existing store and TempleOS volume.

Copy ISO files into `ISOs` and ordinary files into `Files` on the stick. The host-windowed runtime can also open the ark without rebooting the computer.

## 3. Keys and identity

The stick installer creates a new private key for the owner. It stores a copy in `Documents\rfOS key` on Windows or `~/rfOS key` on Linux and macOS.

To reuse that identity when creating another stick, supply the key file with `Burn-Stick.ps1 -Key <that file>` on Windows, or set `KEY=<that file>` before running the Linux/macOS installer.

The owner's key is not the ark administrator key. The built-in ZCHG.org administrator identity applies to the shared ark; it does not make the owner's private instance an administrator-controlled machine. Keep the private key private.

## 4. Release contents and verification

The release archive contains the stick writer, host runtimes, source, boot images, and supporting driver material:

- `Burn-Stick.ps1` — Windows stick writer.
- `READ-ME.txt` — release instructions.
- `rfos-self.exe` — Windows host-windowed runtime.
- `rfos-self-linux-x86_64` — Linux host-windowed runtime.
- `rfos-self-src/` — host runtime source.
- `gate9r-z_full.img` — complete boot image.
- `gate9r-z_boot_area_only.img` — boot-area-only image.
- `alpine-drivers.tar.xz` — driver bundle.
- `rfos-self-src/ovcli.c` — Overlord client source.

`ovcli.exe` is not included as a prebuilt release file; build it from the supplied source when needed.

The release archive SHA-256 is:

`90a51705d6ce706d273f9a0ed46f4871cf25e66ad8c7801179986f26d30d17f3`

The TempleOS V5.03 archive fingerprint is:

`5B8B8D2E9C62E4BB134D3EBF9E7E18B4`

## 5. The rfOS command environment

The command interface is organized by branches. Enter `help` to list the available branches, or `help <branch>` to inspect one branch. The main entry points are `info` for system information, `dna` for identity and substrate information, `hw` for hardware inspection, `omega` for the lattice, and `substrate` for substrate-level operations.

| Area | Commands and purpose |
|---|---|
| Faces | `moire rfos` opens another rfOS face; `moire templeos ...` manages the TempleOS face; `view` changes the displayed face. |
| Disks and files | `disk`, `identity`, `sql`, `ls`, `cat`, `sectors`, and `exec` expose storage, identity, file listing, file reading, sector inspection, and execution facilities. |
| Hardware | `hw`, `senses`, `usb`, `cores`, `info`, `dna`, `nic`, `uart`, `audio`, and `vmx` inspect or operate hardware-related facilities. |
| Hatch | `overlord`, `overlord last`, `overlord disk`, and `overlord seal <secret>` control and inspect the local network hatch. |
| Lattice | `omega`, `tick`, `ring`, `f4096`, `field`, `lattice`, `flash`, `genome`, and `substrate` expose lattice and substrate operations. |
| Radio | `rf`, `say`, `hear`, `tunnel`, `zchg://`, and `hdgl://` provide the radio, sound-link, and world communication entry points. |
| Keys | `seal`, `unseal`, `attest`, `cap`, and `advance` expose key and capability operations. |
| Console | `reboot`, `halt`, `cls`, and `history` control or inspect the console session. |
| Games | `games nik` starts Ninja Nik; `game` is an alternate command word. |

The command tree is the practical interface reference. A command listed here is an entry point, not a promise that every possible device, transport, or deployment configuration has been tested.

## 6. Faces and navigation

rfOS uses a nested face model. Face 0 is the immutable rfOS base. Running `moire rfos` opens a mutable face of the same operating system, with its own screen, colours, and prompt. Faces can be nested up to the release's limit.

Keyboard navigation:

- Tap **F12** to move to the next face at the current level.
- Press **Shift+F12** to enter the faces nested inside the current face.
- Hold **F12** to display the current face full-screen.
- Use the up/down arrows to recall commands and **PgUp/PgDn** to scroll console history.

The `view`, `view in`, `view up`, and `view down` commands provide shell-level navigation corresponding to the face controls.

The outer faces remain visible as slivers along the bottom when a nested face is displayed. The face being viewed is not necessarily the only face continuing to run.

## 7. TempleOS as an internal face

TempleOS V5.03 is integrated as a face inside rfOS. It is not a separate BIOS hand-off.

Use `moire templeos new` to create a TempleOS face. Use `moire templeos` to return to the existing TempleOS face. The release supports one TempleOS instance at a time. Its C: volume is maintained in the block store so the installed system can survive a reboot.

The TempleOS entry points include:

- `moire templeos new` creates the TempleOS face.
- `moire templeos` returns to the existing TempleOS face.
- `moire templeos boot` boots the mutable TempleOS C: volume.
- `moire templeos screen` inspects the TempleOS face's execution and screen state.
- `moire templeos live` returns keyboard and mouse interaction to TempleOS.
- `moire templeos off` stops the TempleOS face.
- `moire templeos gateless` starts TempleOS through rfOS's own stepper rather than VT-x.
- `moire templeos holyc T:/Demo/Print.HC.Z` reads and executes the named HolyC program from TempleOS's own disc through the rfOS lattice gate.

TempleOS's C: is mutable; its released ISO remains the immutable T: source. The TempleOS desktop runs inside the face rather than taking over the machine's boot process.

The `let`, `both`, and `self` modes select how TempleOS programs and the rfOS gate interact. These are execution modes, not separate operating systems.

## 8. Storage, identity, and SQL

The storage commands expose the release's disk and identity facilities:

- `disk` enters disk operations and inspection.
- `identity` inspects identity-related state.
- `sql` enters the HDGL-SQL store.
- `ls` lists available files.
- `cat` reads file content.
- `sectors` inspects disk sectors.
- `exec` executes supported command content.

TempleOS's mutable C: is stored through the block store. Its ISO remains the source volume, while changes to C: are retained independently. The release uses the block store for the TempleOS volume rather than treating the ISO as a writable disk.

The storage path is also used by the Overlord hatch when writing to the stick. Avoid treating the hatch as a replacement for a verified backup or a general-purpose remote disk service.

## 9. Hardware and USB

Use `hw` for the hardware overview. The related command entry points include `cores` for processor/core information, `nic` for network interfaces, `uart` for serial hardware, `audio` for audio devices, and `vmx` for virtualization support.

USB inspection and controller entry points include `usb`, `usb ehci`, and `usb uhci`. The USB path is hardware-dependent: controller ownership, firmware routing, and the boot device's connection all affect what rfOS can operate after taking control.

The H81 Pro BTC / ICH10 platform is an important physical test target for this release. QEMU results should not be treated as proof of identical behavior on physical hardware. In particular, USB controller routing and individual USB 3 controller arrangements can differ.

## 10. Wireless networking

The wireless command family is available in this release:

- `wifi` enters the wireless interface.
- `wifi hw` inspects wireless hardware and driver recognition.
- `wifi help` displays the available wireless guidance.
- `wifi wired` selects the wired-network path.
- `wifi off` disables the wireless path.

Wireless support depends on the supplied driver material and the actual adapter. The release includes the wireless core pack and auxiliary material through the installer selection. The documented Proxmox fallback is `wifi-pmx`.

Do not assume every wireless adapter is supported simply because the wireless command family is present. Consult `docs/WIRELESS.md` for the adapter and driver details established for this branch.

## 11. Radio, audio, and communication

The radio command family provides calibration, loopback, transmission, reception, and carrier inspection:

- `rf cal` performs radio calibration.
- `rf loop` exercises the local loop path.
- `rf send` and `rf recv` expose transmit and receive operations.
- `rf get` retrieves available radio data.
- `rf carrier` inspects or selects carrier behavior.
- `rf regs` inspects radio registers.
- `say` and `hear` provide the sound communication entry points.
- `tunnel` exposes the tunnel communication path.
- `rf noise` controls the software noise-loop path.

The carrier modes include `tones`, `waterfall`, and `static`. The `static` mode is a software signal path, not a claim that every physical radio configuration has been calibrated.

The audio and RF facilities are distinct from the network hatch. A working sound link does not imply a working Ethernet path, and a working Ethernet hatch does not imply a working radio device.

## 12. The Overlord hatch

The Overlord hatch is a local raw-Ethernet interface using EtherType `0x88B5`. It is closed at boot and must be opened locally at the rfOS keyboard.

Use `overlord` to open the hatch in its default read-only mode. Use `overlord last` to inspect its retained log, and `overlord disk` to inspect the disk-related hatch state. Writing is explicitly enabled with `overlord write`; `overlord seal <secret>` configures sealing. The boot controls are `overlord boot write`, `overlord boot read`, and `overlord boot off`.

The hatch can expose shell operations, memory inspection, and stick-writing operations to a peer on the same local network. The stick writer transfers data in 64 KB pieces and checks the written data by reading it back. A local key press closes the hatch.

**Security boundary:** the hatch is not an internet-facing service. Keep it on a trusted local network, open it only when needed, and use sealing deliberately. The default state is closed; do not treat a reachable Ethernet cable as permission to expose the machine.

## 13. Fabric and shared Omega

The `fab` entry point exposes the distributed fabric relay path. In this release, it is an early relay step, not a claim that a VPS hosts or carries the fabric.

The substrate's FIRE and WATER operations are paired transformations: FIRE maps `(a,b)` to `(a+b,a)`, while WATER is the exact inverse. Their progression is folded into shared Omega at the documented interval of 65,536 steps.

These operations belong to the lattice/substrate model. They should not be confused with ordinary shell arithmetic or treated as a general-purpose distributed compute service.

## 14. Other included facilities

- `picture omega` displays the Omega picture facility.
- `cores` inspects the core system.
- `card` accesses the card facility.
- `share on` and `share off` control the share state.
- `games nik` starts the included Ninja Nik game.

The game is an rfOS-native implementation, not a browser runtime. Its controls and behavior are provided by the OS-side game code.

## 15. Build from source

The bare-metal image is built with NASM and the linker. From the repository root, run `make`; the resulting image is `build/hdgl_substrate_rf.img`.

The host-windowed runtime has its own source and build path under `rfos-self-src/`. The POSIX build entry point is `build_posix.sh`. Do not confuse the host runtime build with the bare-metal image build: they are separate execution paths.

The release includes `rfos-self-src/ovcli.c` for building the Overlord client. The release archive does not include a prebuilt `ovcli.exe`.

## 16. Hardware history and verification boundaries

The `gate9r-z` release carries forward the work recorded in `docs/VERSIONS.md`. That history includes the internal TempleOS face, HolyC execution through the lattice, USB controller integration, hardware keyboard and mouse handling, the F12 face-navigation repairs, and wireless support.

The physical H81 Pro BTC test path and QEMU test path are not interchangeable. A behavior verified in QEMU may still depend on physical controller routing, firmware state, or device-specific behavior when run on hardware.

The RAM crumb issue documented in earlier release history was addressed in `gate9r-r`: ordinary builds do not write the bench crumbs; those writes require `-DBENCH_CRUMBS`. The Overlord hatch refuses the reserved crumb memory range in all builds. Do not carry forward the earlier warning as though the issue remained unresolved in `gate9r-z`.

Known boundaries and unverified items should remain explicit. In particular, a command's presence does not establish that every adapter, physical host, or external transport has been tested.

## 17. Documentation map

- `build/README.md` — installer behavior, fetched files, and release build details.
- `docs/VERSIONS.md` — chronological gate-by-gate development and repair history.
- `docs/LAYER_MAP.md` — system layers and their source files.
- `docs/HOLYC_SCRIPTS.md` — HolyC script accounting and the rfOS implementations.
- `docs/WIRELESS.md` — wireless hardware, driver support, and limitations.
- `RELEASE-BLOCKERS.md` — release blocker history and recorded resolutions.

## 18. Version discipline

This README is scoped to `gate9r-z`. Do not silently import features, commands, test results, or architecture changes from later branches. When updating this document, verify the behavior against the source and the version history for the target release.

A feature should be described as implemented only when the corresponding code exists in this branch. A test should be described as passed only for the environment in which it was actually run. Proposed work and later development belong in the roadmap or the appropriate later-version documentation, not in this release's canonical description.

