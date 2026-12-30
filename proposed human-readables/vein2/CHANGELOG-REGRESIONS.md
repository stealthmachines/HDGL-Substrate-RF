# HDGL Substrate RF — Improvements and Regressions

## 1. Purpose

This document records changes that materially affected system behavior.

It distinguishes:

- **Improvement** — a new capability or a measurable increase in capability.
- **Fix** — a defect or failure condition corrected.
- **Regression** — previously working behavior lost or degraded.
- **Compatibility change** — behavior changed to support another boot path, device, or environment.
- **Release change** — packaging, installation, or distribution behavior changed.
- **Open concern** — a condition that still requires verification.

A commit message is evidence of the change's stated purpose. A recorded QEMU or hardware result is evidence only for the environment and test described. Neither should be generalized beyond its evidence.

## 2. Development progression

| Period | Main improvement | Important boundary |
|---|---|---|
| Dec 17 | Router64 boot chain, initial substrate payload, QEMU profile work | Initial runtime foundation |
| Dec 18–20 | VGA, keyboard, audio, capture, calibration, modem and SQL work | Hardware paths developed incrementally |
| Dec 20 | TempleOS integrated as an internal face | Guest execution separated from host boot |
| Dec 21–22 | Persistent C: environment, block storage, named objects, roots, face persistence | Storage and session state became separate concerns |
| Dec 23–24 | Software x86-64 stepper, gateless/both/self/let, HolyC path | Guest execution no longer depended exclusively on VT-x |
| Dec 25–27 | Drops, ISO index, wormhole, wireless packs, USB and network work | Device ownership and transport behavior became important |
| Dec 28 | fw0.1, host-firmware independence, relay fabric and timing work | Startup assumptions moved into rfOS |
| Dec 29 | Checkpoints, UEFI door, firmware fixes, release and burner repairs | Multiple boot and distribution paths consolidated |

## 3. Confirmed improvements and fixes

### 3.1 Boot and firmware

| Commit | Change | Effect |
|---|---|---|
| `8e70b3fa4a45` | fw0: rfOS as machine firmware | Introduced the firmware-level startup path, including reset-vector work, RAM mapping, PCI placement, display, and AHCI service. |
| `82303702270b` | Non-long-mode detection | An x86 processor without long-mode support now receives a clear stop instead of faulting. |
| `85f12b89c707` | 8042 keyboard initialization | Restored the expected keyboard translation and scanning state; the reported `help` typing test became readable. |
| `432dce997093` | fw0.1 firmware independence | Removed reliance on BIOS-provided interrupt vectors, BIOS data area, and real-mode return. The ROM enters runtime64 through protected mode and reports no firmware through its own BIOS-path response. |
| `0abd56a95bc2` | PIT channel-0 initialization | Restored the timer behavior expected by rfOS and guest faces. TempleOS no longer stalled at `Enable IRQ's` in the described Analog QEMU path. |
| `48cc39d65167` | UEFI door Omega stepping | Made UEFI port activity step the same Omega sequence used by the ROM path. |
| `4be5911c8969` | UEFI Omega start pair | UEFI startup now begins with the same `(0, 1)` pair as the ROM reset path. |
| `6a03992a405b` | UEFI payload symbol preservation | Preserved module symbol locations between BIOS and UEFI payloads and added a build-time comparison through `tools/fw/same_syms.py`. |

**Firmware regression repaired:** the initial fw0.1 ROM did not initialize PIT channel 0 in the way the guest and runtime timing paths expected. TempleOS stalled at `Enable IRQ's` under the Analog QEMU rider. The PIT correction was followed by a rebuilt rider and release.

Relevant sequence:

- Initial Analog QEMU 2.0 rider: `45dc8d3d8d4f`
- PIT correction: `0abd56a95bc2`
- Refreshed rider: `9361e064b178`
- PIT-fixed rider: `f735d7f1060d`

The correction is documented as restoring the BIOS-like timer setup required by the affected path. It does not establish that every timer-dependent environment has been tested.

### 3.2 Keyboard, USB, and device ownership

| Commit | Change | Effect |
|---|---|---|
| `dfb727b82852` | EHCI-first USB startup | Takes the EHCI path before handing keyboard and mouse devices to the appropriate controller path. |
| `cedbcb1bac47` | EHCI companion routing | Routes later ports with unsupported devices to the companion controller. |
| `1469f426b28e` | Additional EHCI controller handling | Halts other firmware-owned EHCI controllers and leaves their ports to companions, avoiding continued firmware schedules. |
| `7d715dbf28ea` | Conditional wait behavior for xHCI input | Avoids timer-tick latency for polled USB keyboard and mouse input while preserving the relevant rest behavior for PS/2 and BIOS keyboard paths. |
| `85f12b89c707` | 8042 setup | Corrected keyboard translation behavior for the firmware path. |

**Regression repaired:** a USB keyboard or mouse on xHCI could appear sluggish because input was polled while the main loop rested until a timer tick. The change removed that rest in the relevant xHCI input case. PS/2 and BIOS keyboard behavior retained their separate interrupt-based path.

**Hardware caution:** EHCI, UHCI, and xHCI behavior depends on controller topology, firmware ownership, companion routing, and the device actually being tested. A result on one motherboard is not proof of universal USB compatibility.

### 3.3 Audio and capture

| Commit | Change | Effect |
|---|---|---|
| `1ee370ab569c` | Codec output setup | Opens the codec-described output paths and enables the relevant pin and amplifier configuration. |
| `2a09b9bb1c65` | HDA selection | Tries HDA devices in turn and avoids treating a display-only HDMI/DisplayPort codec as the speaker output. |
| `5795b2fd4ec5` | HDA calibration enumeration | Corrected the next-device search so it starts from the next PCI function rather than treating a count as a BDF. |

**Regression repaired:** on the Clevo, the first HDA device was the display's HDMI codec, not the laptop speaker codec. Calibration could therefore send audio to a display output with no speakers. The search was changed to continue through the available HDA functions.

**Remaining boundary:** codec enumeration and configuration do not prove that every output pin, amplifier, microphone, or capture route works on every device. Test playback and capture separately.

### 3.4 Timing and analog self

| Commit | Change | Effect |
|---|---|---|
| `e83f0ca40371` | Removed rest from the Overlord serve wait | Prevented a timer-tick delay from throttling hatch frame handling. |
| `e2a44b0e9a7d` | Vantage-of-zero work during waits | Replaced idle waiting with a checked orbit computation in the prompt and hatch wait paths. |
| `f5d9c2fea8ba` | Wait-loop integration | Carried the no-rest wait behavior into the merged branch. |
| `391b2eead473` | rfos-self register persistence | Preserved the relevant debug-register state across calls in the self-hosted runner. |

The wait-loop change is not simply a speed optimization. It changes what the machine does while waiting. The orbit computation runs in its own registers, and the described folding into Omega occurs at defined intervals after the norm check.

The face stepper is documented as unchanged by this wait-loop change. Do not assume that all guest timing or all hardware timing is therefore identical.

### 3.5 Storage, checkpoints, and memory layout

| Commit | Change | Effect |
|---|---|---|
| `624c234dcf65` | GX_CRUMB bench-only restriction | Limits crumb writes to bench builds and makes the main hatch refuse the reserved range in every build. |
| `cb3a5c8d156b` | Checkpoint module placement | Moves face-save/checkpoint functionality into a stick-resident module loaded on first use. |
| `ebaf3eb2315d` | Periodic face checkpoints | Adds alternating checkpoint areas and a last checkpoint at the configured step goal. |
| `579f46d05ff3` | Checkpoint goal and resume state | Carries a work piece's goal in its checkpoint header and restores the finished generation. |
| `724cc9fb2b1b` | High-memory clearing before Wi-Fi face startup | Clears the kept face's high RAM region when the Wi-Fi face starts, allowing the Wi-Fi face to initialize after a face has run. |
| `88eb5fc8e9e6` | Page-map relocation | Moves the face-save page map away from the wormhole module's memory. |
| `4ccd73a05fe2` | Page-map placement check | Adds an assembly-time check that the page map remains clear of the wormhole BSS and below the lend region. |
| `db842946e6cb` | Wormhole BSS boundary check | Requires the wormhole BSS to end below the face-save page-map region. |

**Serious regression repaired:** the face-save page map was placed at `0x0E700000`, overlapping the wormhole module. A face save or checkpoint could overwrite wormhole code, causing a later wormhole invocation to run into the page map.

The map was moved to `0x0E708000`, and an assembly-time placement check was added. This is a concrete example of why memory ownership must be recorded alongside module addresses.

**Checkpoint behavior:** the checkpoint path uses alternating areas and writes the header last. The later work adds goal and generation handling so a completed piece can be returned and resumed without restarting from the beginning.

### 3.6 Distribution and removable media

| Commit | Change | Effect |
|---|---|---|
| `275d443acacc` | Simplified removable-drive partition table | Keeps the normal exFAT entry visible while rfOS continues to load from its fixed LBA. |
| `5a9347c6ee35` | Preserve the current burner during build unpack | Prevents an older burner from overwriting the newer script during a burn. |
| `d4f435514366` | Whole-sector rider padding | Pads rider data to whole sectors before writing while preserving its true size in the rider list. |
| `694dd3377545` | Release burner packaging | Carries the corrected burner in the release package. |
| `4588e3b30bd9` | Windows volume-cache and handle release | Allows the removable drive to be ejected after the burn completes. |
| `86b298bbd2b3` | Linux/macOS installer syntax repair | Fixes a stray quote that stopped the installer after download and before writing the drive. |
| `2ffa42070df5` | UEFI partition and ESP image | Adds a FAT16 EFI system partition and `EFI\BOOT\BOOTX64.EFI` while preserving the existing BIOS boot area and normal exFAT entry. |
| `60b4c99900d7` | Shelf-based pack retrieval | Builds a recipe from the shelf and checks file sizes and SHA-256 values before accepting the pack. |
| `e0a8f3018c42` | gate9s-c release package | Publishes the consolidated image, rider, self-hosted runners, and updated installation references. |

**Burner regressions repaired:**

- The older burner could overwrite the newer burner during unpacking.
- A partial-sector rider write failed on physical media.
- The Windows volume cache and file handles prevented clean ejection.
- The Linux/macOS installer had a shell syntax error before the write stage.

These were not cosmetic packaging issues. Each could prevent a user from producing a bootable stick.

The partition-table change also addressed a dangerous user-facing condition: Windows could expose the old `0xDA` entry and offer to format it. The revised table keeps the normal exFAT volume visible and leaves rfOS's fixed-LBA boot area outside the partition entry.

### 3.7 Wormhole and distributed fabric

| Commit | Change | Effect |
|---|---|---|
| `e97808827781` | Distributed relay fabric | Adds an instance-to-instance relay path with admission and sealed messages. |
| `204539fbfd57` | Fresh session key | Prevents a relay from following a stick from one session to the next; drops are session-scoped. |
| `a48c6debebf9` | Machine-signature boundary | Prevents a remote genome request from triggering a local hardware census. |
| `437e6fc3897b` | Wi-Fi rider naming | Places the Wi-Fi pack under the name rfOS actually searches for. |
| `15a86452378a` | Wormhole relocation and expansion | Moves the module to LBA 1392 and expands its allocated range. |
| `992a861af587` | Overlord inside the ark | Allows the Overlord hatch to operate through the wormhole's receive path. |

**Regression repaired:** the Wi-Fi pack was stored as `wifi.pack`, but rfOS searched for `ISOs\wifi`. The pack could be present on the stick and still be reported as missing. The storage name was corrected to match the rider lookup.

**Memory regression repaired:** the wormhole module occupied memory that the face-save page map later used. The page-map relocation and assembly-time bounds checks protect the two regions from overlapping.

## 4. Known regressions and failure modes

This section records problems that were observed and subsequently addressed. It is retained because the same failure can recur if an older module, build, or packaging step is reintroduced.

| Symptom | Cause recorded in history | Corrective direction |
|---|---|---|
| TempleOS stalls at `Enable IRQ's` | PIT channel 0 not initialized to the expected BIOS-like state | Apply the PIT initialization from the fw0 correction. |
| USB keyboard or mouse feels delayed | Polled xHCI input waits for the next timer tick | Use the corrected no-rest xHCI input path. |
| Laptop audio plays through a display with no speakers | First HDA device is an HDMI/DisplayPort codec | Continue enumeration to the speaker-capable codec. |
| Wi-Fi face never finishes starting after another face ran | Kept face's high RAM region interferes with Wi-Fi face startup | Clear the relevant high-memory region before Wi-Fi startup and resume the kept face afterward. |
| Wormhole fails after face save/checkpoint activity | Face-save page map overlaps wormhole memory | Keep the page map and wormhole BSS in separate checked ranges. |
| Physical stick burn stops on a rider | Rider length is not a whole number of sectors | Pad the write while retaining the actual rider size. |
| Windows offers to format the rfOS area | Old partition-table entry exposes the boot area | Keep rfOS in its fixed-LBA space, outside the normal visible partition entry. |
| Burner script is replaced by an older copy | Build archive unpack overwrites the active burner | Preserve the current burner during unpack. |
| Linux/macOS install stops before writing | Shell syntax error in the installer | Use the corrected installer. |
| Burn completes but drive cannot be ejected | Open handles or unflushed volume cache | Flush and release the volume and file handles. |
| Two Overlord hatches flood each other with traffic | Replies or unknown opcodes treated as pings | Only the defined ping opcode should be handled as ping. |
| A face checkpoint overwrites another partition | Checkpoint writer does not respect partition boundary | Check the destination and refuse writes that would cross into another partition. |

## 5. Release and compatibility changes

### gate9r-z

The gate9r-z release consolidated the merged images, burner, self-hosted runner, and read-me material. It also carried the Analog QEMU rider and the corrected PIT firmware path.

The release history includes several fixes that affect whether the stick can be written and whether the rider can boot. The release package should therefore be treated as a specific artifact, not just a label for a source revision.

### gate9s-c

The gate9s-c line incorporates the UEFI door, the rebuilt Analog QEMU rider, the expanded wormhole module, the Overlord-in-ark path, and the updated shelf-based retrieval and release packaging.

The UEFI door adds a second host startup path. The BIOS and UEFI payloads preserve the module symbol locations checked by the build. The UEFI path also has its own framebuffer handling.

The gate9r-z release remains in the repository as a historical artifact. Do not replace its identity with gate9s-c when documenting older tests.

## 6. Open verification items

The following items should remain open until a specific test or source audit closes them.

| Item | What must be verified |
|---|---|
| Physical UEFI boot | Boot the current release on more than one physical UEFI machine; record firmware and display behavior. |
| BIOS/UEFI module parity | Preserve the symbol comparison and verify every payload module that relies on the shared map. |
| USB controller coverage | Test EHCI/UHCI/xHCI combinations on physical hardware, including keyboard and mouse after controller handoff. |
| Audio coverage | Test actual speakers, headphones, HDMI/DisplayPort, microphone capture, and AC'97/HDA variants independently. |
| Checkpoint recovery | Test power loss during each checkpoint stage, including header-last behavior and generation selection. |
| Partition safety | Test MBR, GPT, and removable drives with other partitions present. Verify that checkpoint and burn paths do not overwrite them. |
| Wi-Fi face recovery | Test start, stop, resume, and repeated transitions after a kept face has occupied high memory. |
| Wormhole and page-map boundaries | Preserve the assembly-time bounds checks and verify module placement in every release configuration. |
| Firmware-only builds | Record exactly which commands, devices, and recovery paths exist without the normal interactive payload. |
| Hardware census | Distinguish QEMU output from physical device discovery and retain machine-specific test records. |
| GX_CRUMB | Keep the bench-only write restriction and verify the main hatch rejects the reserved range in release builds. |
| Retained RAM regions | Audit all reserved and bench-oriented memory ranges before treating an image as a clean release. |

## 7. Evidence rules

Use these labels in future entries:

- **Source-confirmed:** the implementation or correction is visible in the relevant source.
- **Build-confirmed:** the intended artifact was successfully built.
- **QEMU-confirmed:** a stated test passed in QEMU.
- **Hardware-confirmed:** the stated physical machine and device passed.
- **Release-confirmed:** the final packaged artifact was produced and its identity recorded.
- **Unverified:** the change is present or claimed, but the required test is not recorded.

Do not convert a source-confirmed change into a hardware-confirmed claim.

When adding an entry, include:

1. Date and version or branch.
2. Commit identifier.
3. Component and source path.
4. Previous behavior.
5. New behavior.
6. Regression or compatibility risk.
7. Test environment and result.
8. Artifact identity, if a release was produced.

## 8. Related documentation

- `VERSION-CANON.md` — version and artifact lineage.
- `FIRMWARE-HISTORY.md` — firmware-specific chronology.
- `COMMAND-HISTORY.md` — command development chronology.
- `COMMANDS.md` — command reference.
- `ARCHITECTURE.md` — subsystem relationships.
- `FIELD-MANUAL.md` — operational procedures and recovery instructions.
