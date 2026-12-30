

# HDGL Substrate RF
## General Field Manual — gate9r-z

**Document:** `FIELD-MANUAL.md`  
**Target:** `gate9r-z`  
**Classification:** Version-specific canonical operational reference candidate  
**Update policy:** Append-only  
**Primary purpose:** Offline installation, operation, inspection, repair and development

---

# 1. PURPOSE AND OPERATING PRINCIPLE

This manual describes the `gate9r-z` release as an independently operable computer system.

It is intended for an operator who may have the machine, boot media, release archive, local source and tools, but no internet connection.

The operational sequence is:

**Identify → Inspect → Initialize → Connect → Test → Operate → Repair → Preserve → Extend.**

Every component should be treated as an independently inspectable asset. A successful test of one component does not establish that the entire system works.

Evidence must be distinguished:

| Classification | Meaning |
|---|---|
| Source-defined | Code exists in the version's source. |
| Help-advertised | A command is described by the help system. |
| Build-included | The feature is included in the image. |
| Build-verified | The image builds successfully. |
| QEMU-tested | Tested in an emulated machine. |
| Hardware-tested | Tested on physical hardware. |
| Release-verified | Tested against a named release artifact. |
| Historical | Describes an earlier implementation or failure. |
| Proposed | Describes a design that is not yet implemented. |
| Unverified | Evidence is insufficient to establish operation. |

A help entry is not proof of implementation. A successful build is not proof of hardware compatibility.

---

# 2. RELEASE IDENTITY

## 2.1 Release contents

The `gate9r-z` release archive contains:

| Asset | Purpose |
|---|---|
| `Burn-Stick.ps1` | Windows boot-stick preparation. |
| `READ-ME.txt` | Operational instructions distributed with the stick. |
| `rfos-self.exe` | Windows host-windowed rfOS runtime. |
| `rfos-self-linux-x86_64` | Linux host-windowed rfOS runtime. |
| `rfos-self-src/` | Source for the host-windowed runtime. |
| `gate9r-z_full.img` | Full 40 MB rfOS image. |
| `gate9r-z_boot_area_only.img` | First 1 MB, for updating an existing stick without replacing its persistent store. |
| `alpine-drivers.tar.xz` | Network, keyboard, mouse, USB and sound drivers for rfOS to borrow. |
| `ovcli` source | Host-side Overlord client source at `rfos-self-src/ovcli.c`. |

The ready-made `ovcli.exe` is not included in the archive. The release notes explain that unsigned small Windows utilities may be incorrectly flagged by Defender.

The TempleOS V5.03 ISO is distributed separately under `release/`.

## 2.2 Release integrity

The build documentation identifies the release archive by this SHA-256:

```text
90a51705d6ce706d273f9a0ed46f4871cf25e66ad8c7801179986f26d30d17f3
```

Verify the archive before extracting or burning it.

Windows:

```powershell
Get-FileHash .\gate9r-z.zip -Algorithm SHA256
```

Linux:

```bash
sha256sum gate9r-z.zip
```

Do not confuse the full archive checksum with a short historical checksum prefix or the checksum of the Analog QEMU rider.

## 2.3 Release identity versus later revisions

This manual describes `gate9r-z`, not `gate9s-c`.

Later work must not be silently attributed to this version. In particular, the later UEFI door, later firmware refinements, and later release-specific changes require their own version records.

---

# 3. PHYSICAL EQUIPMENT

## 3.1 Host computer

Identify the host before installing:

- CPU and instruction-set support.
- RAM capacity.
- BIOS/CSM startup capability.
- Storage devices.
- USB controllers.
- Network adapters.
- Audio hardware.
- Display and keyboard paths.
- Virtualization support.

The H81 Pro BTC was an important physical test platform in the development history.

The X58 with ICH10 and a NEC USB 3 card is another important hardware target in the later gate9r lineage.

A QEMU result is not automatically a physical-hardware result.

## 3.2 Boot media

The documented stick preparation requires a USB stick of at least 16 GB.

**Warning:** The burner erases the selected stick.

Maintain a known-good boot medium separately from the working medium.

The release uses a small rfOS boot area and a normal accessible `RFOS` data partition. The stick also carries release assets and user data.

The later gate9r-z stick layout uses an exFAT entry beginning at the 8 GB boundary. Do not repartition an existing stick based on assumptions from an earlier layout.

## 3.3 Host firmware and startup mode

The documented physical startup path is:

- Legacy BIOS boot.
- CSM enabled.
- Select the USB stick's legacy boot entry.
- Do not select the `UEFI:` entry for this release's documented boot procedure.

The firmware work reduced reliance on inherited BIOS state, but that does not mean the published `gate9r-z` image uses the later UEFI startup path.

The host firmware starts the boot medium. The rfOS runtime then establishes its own execution environment.

## 3.4 Firmware-only inspection

When diagnosing startup, separate:

1. Host firmware.
2. Boot-sector recognition.
3. Router64 startup.
4. Runtime entry.
5. Payload loading.
6. Substrate initialization.
7. Face initialization.

A failure before the runtime prompt is not a shell failure.

A failure after the prompt may still be a firmware, hardware, storage or payload problem.

---

# 4. INSTALLATION

## 4.1 Windows installation

The release provides a Windows PowerShell installer:

```powershell
powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1
```

Run it from the extracted release folder.

The burner prepares the boot area, creates the accessible data volume and provisions a new private key unless an existing key is supplied.

The interactive wizard lets the operator choose which assets are placed on the stick.

The selection can include:

- rfOS runtime.
- rfOS source.
- Drivers.
- TempleOS.
- Wireless pack.
- Auxiliary drivers.
- ISO library assets.

The wizard's selection is not the same as a runtime command.

## 4.2 Preserve an existing private key

Each stick receives a new private key generated on the host.

The documented key locations are:

```text
Windows: Documents\rfOS key
Linux:   ~/rfOS key
macOS:   ~/rfOS key
```

To reuse an existing key on Windows:

```powershell
.\Burn-Stick.ps1 -Key "C:\path\to\rfOS key"
```

Keep the key private. It is not the shared Ark administrator key.

The user's own instance and the shared Ark have separate authority boundaries.

## 4.3 Linux and macOS installation

The release bootstrap provides:

```bash
sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/install-stick.sh)"
```

This is an online installation route. It is not an offline recovery procedure.

For offline servicing, retain the release archive, driver assets, ISO files and host-side tools locally.

## 4.4 Offline installation

When internet access is unavailable:

1. Locate the complete release archive.
2. Verify its checksum.
3. Extract the archive.
4. Locate the TempleOS ISO archive.
5. Verify the ISO against its supplied integrity information.
6. Identify the destination USB device.
7. Run the local burner.
8. Preserve the private key.
9. Verify that the accessible `RFOS` volume appears.
10. Verify that the boot area remains readable.

Do not attempt to retrieve missing assets from the internet when operating in an offline recovery situation. Identify which assets are absent and preserve the known-good installation.

---

# 5. BOOTING AND FIRST INSPECTION

## 5.1 Physical boot

Write the full image using Rufus in **DD image mode**, or an equivalent raw-image writer.

Linux example:

```bash
sudo dd if=build/hdgl_substrate_rf.img of=/dev/sdX bs=512 oflag=sync
```

Replace `/dev/sdX` with the verified whole-device target. This operation destroys existing data on that device.

Enter the firmware boot menu and select the legacy USB entry with CSM enabled.

## 5.2 Boot sequence

The documented startup sequence includes messages similar to:

```text
HDGL mbr: drive 80 lba -> stage2
HDGL runtime: payload loaded -> long mode
[runtime] 64-bit long mode, 1 GB identity map, no IDT
[runtime] seeding lattice4096, entropy ratchet
[Omega] BOOT ...
```

The last visible line is useful diagnostic evidence.

Record it before attempting a reset or changing firmware settings.

## 5.3 Runtime prompt

The expected prompt is:

```text
Router64-RF>
```

Begin with:

| Command | Description |
|---|---|
| `help` | Lists command branches. |
| `help faces` | Displays the face command branch. |
| `help disks` | Displays disk commands. |
| `help hardware` | Displays hardware commands. |
| `help hatch` | Displays Overlord commands. |
| `help lattice` | Displays lattice commands. |
| `help radio` | Displays radio commands. |
| `help keys` | Displays security commands. |
| `help console` | Displays console commands. |
| `info` | Displays system information. |
| `dna` | Displays hardware genome information. |
| `hw` | Displays the hardware census and claims. |
| `cores` | Starts or inspects the core work path. |
| `omega` | Displays the Omega state. |

The help system is branch-oriented. Use it to inspect the command families available in the running payload.

---

# 6. RUNTIME AND LATTICE

## 6.1 Basic lattice commands

| Command | Description |
|---|---|
| `omega` | Displays the Omega graph. |
| `tick` | Advances the lattice. |
| `ring` | Runs Layer 0, the symbolic-machine ring. Expected exit code: 161. |
| `f4096` | Runs the 4096 precision test: 19,000 FIRE steps followed by 19,000 WATER steps, checking return to the initial state. |
| `lattice` | Seeds and advances the 128-slot phi-lattice until consensus reaches LOCK. |
| `field` | Runs the fixed-point field checks, including phi, trigonometric identity and pi checks. |
| `flash` | Runs the Layer 4 FIRE ladder and inverse WATER path, checking charge conservation. |
| `genome [hex]` | Runs the 64³ water-glyph basin from the supplied seed or default hardware genome seed. |
| `substrate` | Runs the substrate boot checks. |
| `face` | Displays face status. |
| `face settle` | Observes and settles faces to their next UNLOCK-to-LOCK transition. |

`genome` may require at least 96 MB of RAM according to the layer documentation. Do not assume a low-memory machine can run the full basin.

## 6.2 The zero-wait path

A defining `gate9r-z` addition is the continuous zero-wait execution path.

When the prompt waits for a key, or the Overlord hatch waits for a frame, the core continues running `zen_orbit` in its own registers.

The documented transformation is:

```text
FIRE:  (a,b) -> (a+b,a)
WATER: exact inverse of FIRE
```

The run is folded into the shared Omega every 65,536 steps.

This is not a background operating-system process in the conventional sense. It is part of the substrate's waiting behavior.

The operational principle is that waiting does not mean halting the substrate.

## 6.3 Distributed relay

The `fab` command belongs to the fabric network path.

In `gate9r-z`, the documented distributed relay is step 1. It is intended to operate without a VPS carrying the relay.

Do not interpret this as proof that every machine in a network has joined the fabric or that every relay operation is available.

---

# 7. SCREEN, KEYBOARD AND FACES

## 7.1 Screen controls

| Input | Description |
|---|---|
| F12 tap | Advances to the next face at the current level. |
| Shift+F12 | Steps into the faces nested inside the current face. |
| Hold F12 | Switches between full-screen and split view. |
| Up / Down | Recalls commands. |
| PgUp / PgDn | Scrolls console output. |
| Scroll Lock | Returns keyboard and mouse ownership from TempleOS live mode. |

The split view shows outer faces as two-row slivers along the bottom. The outermost immutable rfOS face remains visible at the bottom.

The screen is a view into the face structure. Changing the view does not necessarily stop the face.

## 7.2 View commands

| Command | Description |
|---|---|
| `view` | Advances to the next picture. |
| `view in` | Moves into nested faces. |
| `view up` | Moves outward through the face hierarchy. |
| `view down` | Moves inward through the face hierarchy. |
| `view console` | Displays the console. |

F12 and the view commands provide related navigation paths.

## 7.3 Face commands

| Command | Description |
|---|---|
| `moire rfos` | Opens a mutable rfOS face. |
| `moire rfos new` | Starts a fresh mutable rfOS face while retaining its persistent C: storage. |
| `moire rfos image` | Writes the current boot image to the mutable face's C: and reboots that face. |
| `moire templeos` | Resumes the kept TempleOS face. |
| `moire templeos new` | Starts a fresh TempleOS face. |
| `moire templeos boot` | Boots TempleOS from its mutable C: disk. |
| `moire templeos screen` | Displays guest screen and execution information. |
| `moire templeos type TEXT` | Sends text as guest keystrokes. |
| `moire templeos live` | Gives the guest keyboard and mouse ownership until Scroll Lock. |
| `moire templeos off` | Returns the view to rfOS. |
| `moire templeos inner COMMAND` | Runs a substrate command inside the TempleOS face. |

A mutable face is not a new physical machine. It is an independently maintained environment hosted by the substrate.

---

# 8. TEMPLEOS: INTERNAL FACE AND DEVELOPMENT ENVIRONMENT

## 8.1 What changed in gate9r-z

TempleOS was not removed from rfOS.

The older standalone `temple` BIOS hand-off was removed. TempleOS remained an internal face, with its own guest execution environment and virtual firmware.

The distinction is important:

- TempleOS as an internal face: retained.
- The old standalone BIOS hand-off: removed.
- Guest virtual firmware: retained.
- TempleOS's mutable C: disk: retained.
- HolyC execution on the lattice: added in later gates before `gate9r-z`.

The TempleOS ISO is immutable shared ground. Its mutable C: disk is kept separately in the block store.

## 8.2 TempleOS ISO

The released TempleOS V5.03 ISO is pinned by the release fingerprint:

```text
5B8B8D2E9C62E4BB134D3EBF9E7E18B4
```

The ISO is indexed on the stick and remains distinct from the mutable guest disk.

The ISO begins at LBA 81920 in the documented layout.

## 8.3 TempleOS execution modes

| Command | Description |
|---|---|
| `moire templeos new` | Starts a new TempleOS face. |
| `moire templeos` | Resumes the kept face. |
| `moire templeos boot` | Boots the mutable C: disk. |
| `moire templeos gateless` | Runs TempleOS using rfOS's software stepper without VT-x. |
| `moire templeos self` | Runs TempleOS under the stepper while the lattice gate takes input from TempleOS memory. |
| `moire templeos both` | Runs the stepper and lattice gate together. |
| `moire templeos let` | Feeds the ISO bytes directly into the lattice gate. |
| `moire templeos holyc PROGRAM` | Lowers HolyC into lattice gate words and executes them. |

These are different execution models.

Do not use the word “emulator” as a substitute for explaining which mode is active.

## 8.4 TempleOS virtual firmware

The guest has its own virtual firmware interface.

The documented services include:

- INT 10h: display services.
- INT 13h: disk services.
- INT 15h: system services.
- INT 16h: keyboard services.
- INT 1Ah: clock services.

The virtual firmware makes guest-facing services available without handing the physical machine over to a separate BIOS boot.

## 8.5 Mutable C: disk

TempleOS's C: disk is stored through HDGL-SQL and the block store.

The ISO is T:, the immutable source. C: is mutable guest storage.

| Command | Description |
|---|---|
| `moire templeos disk` | Inspects TempleOS disk state. |
| `moire templeos disk NAME` | Selects or addresses a named face disk. |
| `moire templeos disk check` | Checks the guest disk path. |
| `moire templeos disk reset` | Resets mutable guest disk state. Destructive. |
| `moire templeos save` | Saves supported face state. |
| `moire templeos restore` | Restores supported face state. |

The private face address follows the documented `zchg://lattice/temple/NAME` naming scheme.

Preserve the mutable disk before performing a reset.

## 8.6 Live HolyC editing

TempleOS remains an interactive development environment.

The normal development cycle is:

**Open → Edit → Compile → Execute → Inspect → Save.**

Example:

```c
U0 FieldTest()
{
    "FIELD_TEST_OK\n";
}

FieldTest;
```

Inside TempleOS, use its editor and compiler. Save the source in the guest filesystem. F5 is the usual compile-and-run action for the current file.

A live function definition is not the same as a persistent source file. A saved source file is not automatically integrated into a boot image.

## 8.7 HolyC on the lattice

The `moire templeos holyc` path is distinct from normal TempleOS compilation.

It lowers supported HolyC into gate words and runs those words on 768-bit Z[φ] cells.

Supported constructs documented by the pass include:

- Integer declarations and assignments.
- Arithmetic and shifts.
- `if`, `else`, `while` and `for`.
- `Print` and supported format operations.
- `Fire(x,n)` and `Water(x,n)`.
- `Export(x)`, `WindExport(x)` and `DocPrint`.
- Reading HolyC files from TempleOS's T: disk.

Example:

```text
moire templeos holyc T:/Demo/Print.HC.Z
```

The `.Z` file is expanded using TempleOS's LZW format.

The pass reports unsupported syntax rather than silently claiming to execute it.

F64 formatting support was added during the gate9g/gate9h lineage. `%e` and `%g` remained identified as unsupported in the documented status.

---

# 9. DISKS AND STORAGE

## 9.1 Storage commands

| Command | Description |
|---|---|
| `disk` | Inspects storage. |
| `identity` | Displays the volume identity. |
| `ls` | Lists available files through the relevant storage path. |
| `cat S` | Reads sector S. |
| `sectors` | Displays sector information. |
| `exec S` | Loads and executes a sector payload. Dangerous; not a read-only inspection command. |
| `sql` | Enters the HDGL-SQL storage path. |

The runtime, payload and storage module are separate layers. A command's appearance in help does not guarantee that every backend is available in every build.

## 9.2 HDGL-SQL

The store is loaded from the disk module at LBA 2048 on first use.

Open it with:

```text
sql open SECRET
```

The SQL interface includes operations for:

- `put`
- `get`
- `del`
- `begin`
- `end`
- `stat`
- `close`

The precise statement grammar must be taken from the installed storage module and help output.

The store is used by persistent faces, the TempleOS disk and other substrate data.

## 9.3 Persistent data

The accessible `RFOS` volume is not the same thing as the raw boot area.

The boot-area-only image exists so the first 1 MB can be updated while preserving the rest of the stick.

Do not write the full image when the objective is only to update the boot area.

---

# 10. HARDWARE AND DEVICE ACCESS

## 10.1 Hardware census

| Command | Description |
|---|---|
| `hw` | Displays hardware census, device information, claims and access state. |
| `hw claim kbd` | Claims keyboard ownership. |
| `hw release kbd` | Releases keyboard ownership. |
| `cores` | Starts the core work path. |
| `info` | Displays system information. |
| `dna` | Displays hardware genome information. |
| `nic` | Inspects the network interface. |
| `uart` | Inspects serial hardware. |
| `audio` | Inspects audio hardware. |
| `vmx` | Inspects virtualization support. |

The system's design places hardware access through a common gate and Omega transformation, subject to the implementation's actual coverage and known exceptions.

Do not assume that every host-level operation is mediated by that gate.

## 10.2 USB

| Command | Description |
|---|---|
| `usb` | Enters or inspects the USB subsystem. |
| `usb watch` | Displays USB reports. |
| `usb ehci` | Takes the EHCI controller path. |
| `usb uhci` | Takes the UHCI controller path. |

The USB work in the gate9r lineage provides rfOS-side USB handling for older chipsets.

The X58/ICH10 work uses EHCI for the boot stick and UHCI for keyboard and mouse input. The transfer descriptors must be laid out correctly for the controller's 64-bit DMA behavior.

The USB path is not identical across every chipset.

If USB input fails:

1. Verify controller detection.
2. Verify controller initialization.
3. Verify device enumeration.
4. Verify report delivery.
5. Verify that the correct face or console owns input.

## 10.3 Wireless

The `wifi` command enters the wireless path.

The gate9r-p lineage added:

- A wireless adapter path using a local Linux face stepped by rfOS.
- A network key typed as dots.
- Key handling that does not retain the typed key.
- A USB wireless adapter lending path for supported Intel xHCI machines.
- A core wireless pack and auxiliary driver pack.

The gate9r-z release uses the gate9r-j wireless core pack and retains the Proxmox pack as a fallback, identified as `wifi-pmx`.

The documented commands include:

| Command | Description |
|---|---|
| `wifi` | Starts the wireless connection path. |
| `wifi hw` | Lists detected wireless adapters and driver knowledge. |
| `wifi help` | Reads the wireless guide from the stick. |
| `wifi exit` | Leaves the wireless path. |
| `wifi quit` | Leaves the wireless path. |
| `wifi-pmx` | Identifies the Proxmox fallback pack, not a general shell command. |

The exact driver and adapter support depends on the installed pack.

The wireless key is entered as dots and is not retained by the documented path.

## 10.4 Wired connectivity

Start with the physical link:

1. Verify the cable.
2. Identify the NIC.
3. Inspect the hardware census.
4. Verify the interface.
5. Verify address assignment.
6. Verify local reachability.
7. Verify name resolution.
8. Verify external reachability.

Do not diagnose DNS before confirming that the network interface has a working route.

---

# 11. AUDIO, RADIO AND SENSING

## 11.1 Audio

The audio path supports Intel HDA and AC'97.

Use:

```text
audio
```

to inspect the audio hardware.

The implementation uses polled DMA rather than depending on an interrupt-driven sound subsystem.

The HDA path walks the codec, DAC, ADC and pins. AC'97 uses its own controller registers and DMA descriptors.

## 11.2 RF commands

| Command | Description |
|---|---|
| `rf cal [44] [ac97]` | Plays the calibration ladder. |
| `rf loop [N]` | Software loopback test for frame N; without N, tests frames 0–3. |
| `rf send [N] [ac97] [44] [line] [mic]` | Transmits a frame through the selected audio path. |
| `rf recv [SECS] [ac97] [44] [mic]` | Records and decodes a frame for the requested duration. |
| `rf get [N]` | Reads stored frame N from HDGL-SQL. |
| `rf regs` | Displays RF modem register state. |
| `rf carrier` | Displays or selects the carrier. |
| `rf noise [rms]` | Adds software-loop noise at the specified RMS level. |

Carrier choices:

| Mode | Description |
|---|---|
| `tones` | Octave-ladder carrier. |
| `waterfall` | Whole-band carrier. |
| `static` | Fractal-shaped noise carrier. |

Use:

```text
rf carrier tones
rf carrier waterfall
rf carrier static
```

The default carrier is tones.

The software loop noise setting is a test parameter. It is not proof of physical channel noise.

## 11.3 Voice and sealed messages

| Command | Description |
|---|---|
| `say WORDS` | Sends words over the analog link. |
| `say key SECRET` | Sets the message secret. |
| `say loop WORDS` | Runs a software loopback. |
| `hear [SECS] [mic]` | Listens for messages. |

Both ends need the same secret for sealed communication. The documented initial public secret is not private until changed.

## 11.4 Tunnel

| Command | Description |
|---|---|
| `tunnel serve [N]` | Answers the requested number of requests. |
| `tunnel name NAME VALUE` | Publishes a named value. |
| `tunnel mic` | Selects the microphone input. |
| `tunnel loop URL` | Runs a software round trip for a URL. |

The tunnel supports named `zchg://` and `hdgl://` addressing.

The response is carried over the communication path and returned in sealed parts.

## 11.5 Senses

| Command | Description |
|---|---|
| `senses` | Inspects the sensing path. |
| `senses loop` | Sends and reads back on available self-hearing channels. |
| `senses say` | Sends through the available sensing channels. |
| `senses read` | Reads the copy left on the stick. |

The documented channels include audio, Ethernet, storage, video memory and keyboard indicator lights.

The existence of a channel does not establish that every device can receive every other device's data.

---

# 12. OVERLORD HATCH

## 12.1 Purpose

The Overlord hatch provides a raw-Ethernet administrative path.

The documented EtherType is:

```text
0x88B5
```

It can provide:

- Local-network communication.
- Shell commands.
- Memory reads.
- Disk writes.
- Boot-area updates.
- Reboot operations.

The hatch is closed at boot and is opened locally at the machine.

## 12.2 Hatch commands

| Command | Description |
|---|---|
| `overlord` | Opens the hatch read-only. |
| `overlord last` | Displays recent hatch history. |
| `overlord disk` | Inspects disk state. |
| `overlord write` | Opens write access. |
| `overlord seal SECRET` | Enables the sealed-key path. |
| `overlord boot write` | Enables the boot-write mode. |
| `overlord boot read` | Selects the boot-read mode. |
| `overlord boot off` | Disables the boot-write path. |

The boot modes are controlled locally and retained on the stick.

A local key press closes the hatch.

## 12.3 Safe use

Use read-only access for inspection.

Enable write access only when necessary.

A write-enabled hatch can alter the boot medium. Verify the target and preserve the current image before writing.

The hatch's network reach is local-network oriented. Do not assume that it is an internet-facing service.

The documented release states that the hatch is not sealed by default and that the key-checking path is opt-in.

## 12.4 Updating without Rufus

The hatch can write the boot area to the stick in 64 KB blocks with read-back checking, then reboot.

This allows a boot-area update without rewriting the persistent store.

A successful write should still be followed by a boot test.

---

# 13. FABRIC, WORLD AND VISITORS

## 13.1 Fabric relay

`fab` is the distributed relay command.

The `gate9r-z` release identifies this as distributed relay step 1, without a VPS carrying the fabric.

Do not assume the relay is fully decentralized or that every fabric operation has been completed.

## 13.2 Wormhole and Ark

The wormhole path connects to the Ark terminal through the wireless or other available network path.

The documented behavior includes:

- Fresh session keys.
- Only the administrator key is retained as the shared administrative identity.
- The network card returns to its own address when the session exits.
- No machine signature is sent outward over the tunnel.

The Ark and a user's own instance are separate authority domains.

## 13.3 Visitors over telnet

The earlier gate9f–gate9i work added HolyC visitors over the world line.

The documented visitor operations include:

- `seed`
- `exec`
- `exec+`
- `exec-`
- `run`

Each visitor has its own slots and cells. Bounds limit program size and execution.

Port 2323 is documented as closed until explicitly opened by its owner.

Do not treat the existence of the visitor protocol as authorization to open the port.

---

# 14. GRAPHICS, CARD AND SHARING

## 14.1 Omega picture

| Command | Description |
|---|---|
| `picture [SECS]` | Runs the picture path for the requested duration. |
| `picture omega [SECS]` | Displays the live Omega field on the graphics card. |

The documented graphics output is a Spiral8 field, 640×480, using 16 colours.

The later gate9r-n change made `picture omega` write only changed pixels.

The graphics path is not a conventional GPU driver.

## 14.2 Card

`card` exposes a strand of Omega in the display card's own memory.

The display card's memory is treated as another possible substrate channel.

Do not assume that every GPU is supported or that a graphics-card path proves general GPU computation.

## 14.3 Idle sharing

| Command | Description |
|---|---|
| `share on` | Permits idle sharing. |
| `share off` | Disables idle sharing. |

The idle share is the user's to permit.

Sharing should not be confused with granting administrator authority or exposing private keys.

---

# 15. GAMES

The release includes Ninja Nik.

| Command | Description |
|---|---|
| `games` | Lists games. |
| `game` | Alias for `games`. |
| `games nik` | Starts Ninja Nik. |
| `games nik NAME1 NAME2` | Starts with fighter names. |

The game runs in the console environment.

Controls documented by the game help include:

- M: sound.
- Space: new match.
- Esc: leave the game.

The game uses the console screen and keyboard, with the PC speaker for sound.

---

# 16. OFFLINE REPAIR

## 16.1 Repair hierarchy

Use the least invasive method first:

**Inspect → Identify → Reproduce → Isolate → Repair → Verify → Preserve.**

Do not rewrite the entire boot image to repair a single driver or face.

## 16.2 Offline repair kit

Keep these items locally:

- Known-good boot stick.
- `gate9r-z.zip`.
- Verified TempleOS ISO.
- Driver archives.
- `Burn-Stick.ps1`.
- Host runtime source.
- Local assembler and linker.
- Matching source revision.
- Build instructions.
- Firmware notes.
- Layer map.
- Version history.
- Test records.
- Private key stored separately.

The release should remain usable without retrieving these assets again.

## 16.3 Repairing boot failures

If the machine does not reach `Router64-RF>`:

1. Verify the boot device.
2. Verify legacy boot and CSM.
3. Verify the boot image.
4. Verify the first boot sectors.
5. Record the last visible boot message.
6. Compare the boot area with a known-good copy.
7. Use the boot-area-only image if the persistent data must be preserved.

Do not replace the full disk image unless the full disk is intentionally being rebuilt.

## 16.4 Repairing a failed runtime

If the prompt appears but commands fail:

1. Record the exact command.
2. Record the output.
3. Run `help`.
4. Inspect the affected command branch.
5. Determine whether the command belongs to the runtime or payload.
6. Inspect the relevant build flags and source.
7. Test the smallest independent subsystem.

Do not assume that every advertised command is implemented in the same layer.

## 16.5 Repairing TempleOS

If TempleOS fails to boot:

1. Determine whether it is a fresh face or a kept face.
2. Determine whether VT-x or the software stepper is active.
3. Record the guest screen.
4. Check the guest firmware and PIT timing.
5. Inspect the mutable C: disk.
6. Preserve the disk before resetting.
7. Test a small HolyC program independently of the full guest startup.

The historical Analog QEMU rider initially stalled at `Enable IRQ's`. The PIT channel-0 initialization correction and rebuilt rider restored progress. Do not diagnose that historical failure as proof that the TempleOS face was removed.

## 16.6 Repairing wireless

If wireless fails:

1. Verify the adapter is physically present.
2. Run `wifi hw`.
3. Read `wifi help`.
4. Verify the correct core pack.
5. Verify the auxiliary driver pack.
6. Try the Proxmox fallback pack where appropriate.
7. Verify that the network key is entered correctly.
8. Verify the network connection independently of Ark access.

Do not assume the core pack and auxiliary pack are interchangeable.

## 16.7 Repairing USB

Check:

- Controller type.
- EHCI or UHCI initialization.
- DMA descriptor layout.
- Device enumeration.
- Keyboard and mouse reports.
- Boot-stick access.

The X58/ICH10 path has specific controller requirements. A result on the H81 does not prove the X58 path works, and vice versa.

## 16.8 Repairing the Overlord hatch

If the hatch is silent:

1. Check the physical Ethernet link.
2. Verify the NIC.
3. Verify EtherType `0x88B5` handling.
4. Inspect the local hatch state.
5. Use `overlord last` after reopening it.
6. Verify the network card's address.
7. Confirm that a local key press has not closed the hatch.

Do not enable write mode merely to diagnose a read-only connection failure.

---

# 17. BUILD AND SOURCE MAP

## 17.1 Build tools

The bare-metal image is assembled using NASM and linked using `ld`.

The documented build command is:

```bash
make
```

The image is produced as:

```text
build/hdgl_substrate_rf.img
```

The release also provides a host-windowed runtime for Windows and Linux. The source package provides the host-side build path.

## 17.2 Source map

| Source | Responsibility |
|---|---|
| `boot/mbr.asm` | Master boot record. |
| `boot/stage2.asm` | Early startup and runtime loading. |
| `boot/runtime64.asm` | 64-bit runtime and shell. |
| `phyllotaxis/omega.asm` | Substrate payload and dispatcher. |
| `phyllotaxis/manifold/face_firmware.asm` | Guest virtual firmware. |
| `phyllotaxis/manifold/face_step.asm` | Portable face stepper. |
| `phyllotaxis/manifold/face_gateless.asm` | TempleOS software-stepper path. |
| `phyllotaxis/manifold/face_holyc.asm` | HolyC lowering and lattice execution. |
| `phyllotaxis/manifold/face_rfos.asm` | Mutable rfOS face. |
| `phyllotaxis/strands/rf_shell.asm` | RF modem shell. |
| `phyllotaxis/strands/say.asm` | Sealed voice/message path. |
| `phyllotaxis/strands/tunnel.asm` | Named tunnel path. |
| `phyllotaxis/strands/lend.asm` | Wireless lending path. |
| `phyllotaxis/strands/drop.asm` | File-drop path. |
| `phyllotaxis/strands/senses.asm` | Sensing paths. |
| `phyllotaxis/strands/picture.asm` | Picture and Omega display. |

## 17.3 Build conditions

Relevant build conditions include:

- `HDGL_METAL`
- `NO_OVERLORD`
- `HDGL_INNER`
- `STRAND_MASK`

A feature may exist in source without being included in a specific image.

Record the build configuration with every test image.

---

# 18. VERSION HISTORY AND REGRESSIONS

## 18.1 Major development stages

| Period | Development |
|---|---|
| Dec 17 | Router64 boot chain, initial substrate and faces. |
| Dec 18 | Soundcard transport, RF modem and HDGL-SQL. |
| Dec 20–21 | TempleOS as a face, Overlord hatch, sealed messages, tunnel and persistent guest disk. |
| Dec 21–22 | USB, hardware census, persistent faces, world and Ark. |
| Dec 23 | HolyC on the lattice, visitor execution and TempleOS Print support. |
| Dec 23 | F12 real-hardware repair. |
| Dec 24 | Wireless face and Ark connection. |
| Dec 27 onward | gate9r lineage: cores, Omega picture, USB EHCI/UHCI, wireless packs and zero-wait operation. |
| gate9r-z | Distributed relay step 1, Analog QEMU 2.0 rider, Overlord boot modes and zero-wait folding. |

## 18.2 Important historical regressions

| Area | Failure or correction |
|---|---|
| TempleOS startup | Early Analog QEMU rider stalled at `Enable IRQ's`; PIT channel-0 initialization was corrected. |
| F12 | Uninitialized face pictures caused random display contents and real-hardware crashes. gate9j repaired the picture save/restore path. |
| USB | Controller handoff, descriptor alignment and keyboard-report handling required corrections. |
| Storage | Large TempleOS C: data exceeded the earlier signed-row store capacity; block storage and a signed root addressed this. |
| Wireless | Core and auxiliary driver packs must match the intended adapter path. |
| Overlord | Hatch state, ping handling and partition safety required corrections. |
| Installer | Burner self-overwrite and Windows volume handling required corrections. |

## 18.3 Analog QEMU rider

The Analog QEMU 2.0 rider is a distinct release asset.

The historical rider hash prefix is:

```text
fbfd67f4
```

The early rider could stall TempleOS at `Enable IRQ's`. The PIT correction and rebuilt rider restored progress.

The rider should be tested as its own artifact. Do not assume that a successful main-image boot proves the rider is correct.

---

# 19. LOCAL LLM DEVELOPMENT FROM INSIDE rfOS

## 19.1 Host-resident model

A local LLM can assist development without being part of the rfOS boot image.

The recommended architecture is:

```text
LOCAL MODEL
    |
HOST AGENT
    |
CONTROLLED BRIDGE
    |
rfOS
    |
TEMPLEOS FACE
    |
HOLYC
    |
EXECUTION RESULT
    |
HOST AGENT
```

The model can remain on the host. The code it generates can be transferred into TempleOS and executed there.

This preserves the distinction between the model runtime and the target operating environment.

## 19.2 Proposed bridge

The bridge described here is a proposed extension, not an existing `gate9r-z` command.

A local transport could use:

- Windows named pipe.
- Linux Unix socket.
- Localhost-only TCP as a development fallback.

Messages should use JSON Lines and carry a protocol version, request identifier, operation and arguments.

Example:

```json
{
  "protocol": "RFOS-AGENT/1",
  "id": "000001",
  "operation": "system.status",
  "arguments": {}
}
```

A corresponding response:

```json
{
  "protocol": "RFOS-AGENT/1",
  "id": "000001",
  "status": "ok",
  "result": {}
}
```

## 19.3 Permission model

Begin with read-only inspection.

Then permit source generation and staging.

Require explicit approval before:

- Compiling.
- Executing.
- Changing persistent guest files.
- Modifying runtime source.
- Replacing firmware.
- Rebuilding bootable images.

The model must not be able to grant itself additional permissions.

## 19.4 First HolyC test

Create a small guest program:

```c
U0 AgentProbe()
{
    "RFOS_AGENT_OK\n";
    "TEMPLEOS_HOLYC_EXECUTED\n";
}

AgentProbe;
```

First run it manually in TempleOS.

Only after the manual test succeeds should an agent bridge attempt to stage the file, compile it and capture the output.

The bridge test passes only if the output is actually returned from the guest.

A successful run does not establish persistence. Reboot the face and verify the saved source separately.

---

# 20. FIELD TEST RECORD

Use this record for every repair, hardware test or release verification.

```text
DATE:
MACHINE:
CPU:
RAM:
BOOT MODE:
BOOT MEDIUM:
RELEASE:
IMAGE HASH:
RIDER:
ACTIVE FACE:
DEVICE:
COMMAND:
EXPECTED RESULT:
OBSERVED RESULT:
TEST ENVIRONMENT:
PERSISTENCE CHECK:
EVIDENCE CLASS:
PASS / FAIL:
NOTES:
```

Keep the original output and the repair result. Do not replace a failure record with a success record.

---

# 21. OFFLINE READINESS CHECKLIST

An operator with the release archive and local tools should be able to:

- Identify the hardware.
- Prepare boot media.
- Preserve the private key.
- Boot using the documented legacy path.
- Inspect the runtime.
- Navigate faces.
- Start TempleOS.
- Edit and execute HolyC.
- Inspect storage.
- Preserve the mutable guest disk.
- Test USB.
- Test wired and wireless networking.
- Test audio and RF.
- Operate the Overlord hatch safely.
- Inspect the fabric and Omega state.
- Repair the system without internet access.
- Rebuild from local source.
- Preserve all changes and test evidence.

---

# 22. CANONICAL VERSION RULE

This manual is specific to `gate9r-z`.

Future additions must identify:

1. The version in which the behavior first appeared.
2. Whether the behavior was retained, changed or removed.
3. The source implementation.
4. The build conditions.
5. The test environment.
6. The evidence supporting the result.
7. Whether the behavior is implemented, proposed or unverified.

Do not silently import later behavior into this release's history.

Do not erase earlier failures when documenting their repairs.

**The purpose of this manual is to preserve the operating knowledge of the actual release, including its boundaries and its history.**

**End of field manual.**

