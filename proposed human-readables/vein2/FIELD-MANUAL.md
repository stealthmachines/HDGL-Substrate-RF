

# HDGL Substrate RF
## General Field Manual

**Document:** `FIELD-MANUAL.md`  
**Classification:** Canonical operational documentation candidate  
**Target revision:** `gate9s-c`  
**Scope:** Installation, firmware, operation, maintenance, repair, hardware, development and offline recovery  
**Update policy:** Append-only historical preservation

---

## Document purpose

This manual is intended to be sufficient for an operator who has the equipment and local source assets but no internet connection.

It proceeds from the simplest independent component to the most complex integrated subsystem. Each asset is treated as an independently inspectable and replaceable component.

The operating sequence is:

**Identify → Inspect → Initialize → Connect → Test → Operate → Repair → Preserve → Extend.**

A feature's appearance in source code does not prove that it is included in a particular build. A successful build does not prove that it works on physical hardware.

Throughout this manual, distinguish:

| Evidence | Meaning |
|---|---|
| Source-defined | Implementation exists in source. |
| Help-advertised | The command appears in the help system. |
| Build-included | The relevant code is included in a build. |
| Build-verified | The build completed successfully. |
| QEMU-tested | The behavior was tested in an emulated machine. |
| Hardware-tested | The behavior was tested on physical equipment. |
| Release-verified | The behavior was checked in a named release artifact. |
| Historical | The behavior or implementation belongs to an earlier revision. |
| Proposed | A design or procedure awaiting implementation. |
| Unverified | Available evidence is insufficient to establish behavior. |

A command marked source-defined or help-advertised must not automatically be treated as hardware-tested.

---

# PART I — INDEPENDENT EQUIPMENT

## 1. Host computer

The host is the physical machine or virtualization platform on which rfOS operates.

Before installation, identify:

- CPU architecture and available instruction sets.
- RAM capacity and memory layout.
- Virtualization support.
- Storage devices and their identities.
- BIOS or UEFI startup mode.
- USB controller types.
- Network controller and adapter type.
- Audio hardware.
- Display and keyboard paths.

The host is not rfOS. It provides the hardware and initial execution environment.

A virtual machine is useful for repeatable testing, but a successful virtual-machine boot does not establish physical-hardware compatibility.

## 2. Boot media

The boot medium is a replaceable delivery asset. It may be a USB flash device, virtual disk, ISO, or another supported boot payload.

Maintain two copies whenever possible:

- A known-good boot medium that is not modified.
- A working medium used for installation and experimentation.

Before writing an image, identify the destination device by its actual device identity.

**Linux raw-image writing:**

```bash
sudo dd if=build/hdgl_substrate_rf.img of=/dev/sdX bs=512 oflag=sync
```

This writes the image to the entire destination device. Replace `/dev/sdX` with the verified whole-device destination. Existing contents on that device will be destroyed.

Windows installation and burning should use the supplied installation or burner tools. Do not substitute an unverified disk-writing command.

## 3. Host firmware

Host firmware initializes the physical computer and starts the boot medium.

Determine whether the machine is starting through legacy BIOS or UEFI. These are separate startup paths and should be tested independently.

A boot failure before the rfOS runtime prompt may originate in:

- Firmware configuration.
- Boot-device recognition.
- Boot-sector or EFI startup.
- Memory initialization.
- Hardware handoff.
- The bootloader itself.

Do not diagnose a pre-runtime failure as a shell problem.

## 4. Firmware environments

The system contains three distinct firmware environments.

| Environment | Responsibility |
|---|---|
| Host firmware | Initializes the physical machine and starts the boot medium. |
| rfOS firmware | Establishes the controlled startup environment used by the substrate. |
| Guest virtual firmware | Provides BIOS-style services to the TempleOS face. |

The guest implementation is in `phyllotaxis/manifold/face_firmware.asm`. Its virtual BIOS service path includes INT 10h, 13h, 15h, 16h and 1Ah.

A guest firmware service is not a physical BIOS service. A successful guest interrupt does not prove that the corresponding physical hardware is initialized.

## 5. Firmware lineage

| Milestone | Significance |
|---|---|
| fw0 | Historical firmware baseline. |
| fw0.1 | Increased rfOS control over startup and reduced reliance on BIOS-left state. |
| PIT correction | Corrected channel-0 timing associated with TempleOS startup. |
| Analog QEMU 2.0 rider | Integrated startup and firmware test. |
| UEFI door | Added the UEFI startup path, framebuffer handling and Omega start pair. |
| gate9s-c | Later integrated system state. |

The fw0.1 work addressed reliance on inherited interrupt-vector and BIOS data state, real-mode return assumptions, RAM probing and hardware interaction.

The initial Analog QEMU 2.0 rider encountered a TempleOS stall at `Enable IRQ's`. The subsequent PIT channel-0 correction was incorporated into the rebuilt rider and release package.

Historical revision identifiers:

| Milestone | Revision |
|---|---|
| Initial Analog QEMU 2.0 rider | `45dc8d3d8d4f` |
| Initial gate9r-z release | `fa2f78d7a4a3` |
| PIT correction | `0abd56a95bc2` |
| PIT-fixed rider | `f735d7f1060d` |
| Rebuilt release package | `c9537bbb3a52` |
| Later package metadata | `4588e3b30bd9` |

These identifiers describe historical milestones. They are not interchangeable firmware images.

## 6. Firmware-only operation

A firmware-only build is an independently testable startup asset. It is not automatically a complete operating system.

When testing one, record:

- Physical or virtual target.
- BIOS or UEFI startup mode.
- Firmware image identity.
- CPU mode reached.
- RAM detection result.
- Display initialization.
- Interrupt and timer behavior.
- Device enumeration.
- Whether control transferred to a subsequent payload.

Use firmware-only testing to isolate startup behavior from the larger rfOS payload.

Do not assume that a command available in a complete rfOS image is available in a firmware-only image.

---

# PART II — INSTALLATION AND FIRST BOOT

## 7. Installation preparation

Before installing:

1. Identify the target machine.
2. Identify its startup mode.
3. Verify the boot image and its revision.
4. Preserve the original boot medium.
5. Identify the destination storage device.
6. Record the image and build configuration.
7. Confirm that the installation procedure matches the target.

The supplied host tools are separate from the rfOS command environment. Examples include:

- `make` targets.
- `tools/road/install-stick.sh`.
- Burn-Stick.
- `rfos-self.exe`.
- Linux `rfos-self`.
- `tools/fw/*.py`.
- Adapter-pack scripts.

Do not type these host commands at the rfOS prompt.

## 8. First boot

The expected runtime prompt is:

```text
Router64-RF>
```

Begin with basic inspection:

| Command | Description |
|---|---|
| `help` | Requests the payload's command and help tree. The result is not necessarily a complete list of direct runtime handlers. |
| `info` | Displays the system and hardware summary. |
| `dna` | Displays the hardware genome. |
| `omega` | Displays the Omega graph; `omega N` selects a node. |
| `uptime` | Displays the phi-tick count. |
| `ps` | Displays process or consensus state. |

If these commands do not work, record the exact prompt and output before attempting a reset.

## 9. Runtime and payload command layers

There are two important command layers:

- `boot/runtime64.asm` contains direct runtime handlers.
- `phyllotaxis/omega.asm` contains the substrate payload dispatcher and help tree.

A command may be handled directly by the runtime or delegated to the payload.

Some commands are conditional on build configuration, including `HDGL_METAL`, `NO_OVERLORD` and `HDGL_INNER`.

The runtime command names `ls`, `sectors` and `strand` have placeholder handlers in the audited runtime path. Do not treat their presence as proof of a complete implementation.

---

# PART III — BASIC RUNTIME OPERATION

## 10. Omega and lattice commands

| Command | Description |
|---|---|
| `omega [N]` | Displays the Omega graph or selects node N. |
| `tick` | Advances the lattice. |
| `dn` | Displays the Dₙ(r) summary. |
| `aphase` | Displays phase state. |
| `ps` | Displays process or consensus state. |
| `uptime` | Displays the phi-tick count. |
| `wave` | Displays the strand-wave aggregate. |
| `phi` | Displays phi-depth by node. |
| `tree` | Displays the graph tree. |
| `glyph N S` | Sets node N to state S, subject to runtime bounds. |
| `xform N` | Reads the transform of node N. |
| `b4096 N` | Encodes node N using the B4096 path. |
| `strand N` | Requests strand inspection through the relevant command path; runtime handling is incomplete in the audited version. |
| `reset` | Rebuilds the graph and reruns the boot sequence. It is not a physical reboot. |

The direct runtime `glyph` handler has bounds on node index and state. The audited handler accepts node indices up to 63 and states up to 4.

## 11. General runtime commands

| Command | Description |
|---|---|
| `help` | Requests the payload help tree. |
| `info` | Displays system information. |
| `dna` | Displays the hardware genome. |
| `cat S` | Reads and displays sector S. |
| `exec S` | Loads and executes a sector payload. This is arbitrary code execution, not read-only inspection. |
| `reboot` | Requests a system reboot. |
| `halt` | Requests system halt. |
| `cls` | Clears the console. |
| `history` | Displays command history. |
| `ls` | Recognized by the runtime, but incomplete in the audited handler. |
| `sectors` | Recognized by the runtime, but incomplete in the audited handler. |

Never use `exec` merely to inspect a sector. Use `cat` for sector reading.

## 12. Screen and keyboard

| Input or command | Description |
|---|---|
| `view` | Cycles the displayed picture. |
| `view console` | Displays the rfOS console. |
| `view templeos` | Displays the TempleOS face. |
| `view rfos` | Displays the rfOS face. |
| `view split` | Displays split view. |
| F12 | Advances to the next picture. |
| Shift+F12 | Moves one face inward. |
| Ctrl+F12 | Enters the face beneath the pointer. |
| Scroll Lock | Returns keyboard/mouse control from live TempleOS mode. |
| Up / Down | Recalls command history. |
| PgUp / PgDn | Scrolls console output. |
| Mouse left-click | Enters or selects a face. |
| Mouse drag | Selects text. |
| Double-left-click | Selects a word. |
| Right-click | Copies selected text. |
| Second right-click | Pastes copied text. |

If the screen appears frozen, first determine whether the display is on the console or a guest face. A face may be running even when the operator is viewing another picture.

---

# PART IV — STORAGE AND PERSISTENCE

## 13. Disk inspection

| Command | Description |
|---|---|
| `disk` | Displays disks and partition/layout information. |
| `identity` | Displays the immutable volume identity used by `hdgl://omega`. |
| `drop` | Lists files dropped onto the stick. |
| `drop NAME` | Displays a named dropped file. |
| `cat S` | Reads and displays sector S. |
| `exec S` | Loads and executes a sector payload. Dangerous; do not use for inspection. |
| `disk check N` | Tests the last unclaimed sector of disk N by writing a pattern, reading it back and restoring the previous bytes. Confirm the device before use. |

The runtime's `ls` and `sectors` names should not be relied upon as complete disk browsers in the audited version.

## 14. HDGL-SQL

The SQL subsystem is a separate storage service.

| Command | Description |
|---|---|
| `sql open SECRET` | Opens the store using the supplied secret. |
| `sql put` | Invokes the store's put operation. |
| `sql get` | Invokes the store's get operation. |
| `sql del` | Invokes the store's delete operation. |
| `sql begin` | Begins a transaction. |
| `sql end` | Ends the transaction. |
| `sql stat` | Requests store status. |
| `sql close` | Closes the store. |
| `sql [SQL statement]` | Delegates a raw SQL statement to the storage module. |

The runtime loader can load the store module from sectors 2048 onward and checks for a legacy IDE/ATA channel on that loading path. The payload storage backend is a separate implementation.

Consult the matching storage module for exact statement grammar. Do not assume every SQL operation is available in every build.

## 15. TempleOS face disk

| Command | Description |
|---|---|
| `moire templeos disk` | Displays TempleOS face disk state. |
| `moire templeos disk check` | Runs the face disk check. |
| `moire templeos disk trace` | Displays disk trace information. |
| `moire templeos disk last` | Displays the last trace record. |
| `moire templeos disk box` | Displays the trace box. |
| `moire templeos disk reset` | Resets the mutable face disk. Destructive to face contents. |

Inspect and preserve the existing face state before resetting it.

## 16. Session preservation and checkpoints

| Command | Description |
|---|---|
| `moire templeos save` | Saves a supported running session. |
| `moire templeos restore` | Restores a supported saved session. |
| `moire templeos keep on` | Enables automatic face checkpoints. |
| `moire templeos keep off` | Disables automatic face checkpoints. |
| `moire templeos keep resume` | Resumes the newest whole checkpoint. |
| `moire templeos keep step N` | Sets the checkpoint step limit. |
| `moire templeos keep steps N` | Sets the checkpoint step limit using the plural form. |

A checkpoint is not automatically a source backup or full disk image.

Preserve source files separately from checkpoints whenever possible.

---

# PART V — FACES AND TEMPLEOS

## 17. The face model

A face is an environment hosted by the manifold.

Known environments include:

- TempleOS.
- rfOS.
- C64.
- Alpine.
- World.

Faces allow environments to be inspected and operated without treating them as separate physical computers.

The `face` command reports face state. `face settle` observes and settles active faces to their next UNLOCK-to-LOCK edge.

## 18. TempleOS startup and ISO selection

| Command | Description |
|---|---|
| `moire templeos` | Runs or resumes the kept TempleOS face. |
| `moire templeos new` | Starts a fresh face from the selected immutable ISO. |
| `moire templeos boot` | Starts from its mutable C: disk. |
| `moire templeos isos` | Lists indexed ISO names. |
| `moire templeos iso NAME` | Selects an indexed ISO by name. |
| `moire templeos iso1` | Selects the first ISO slot. |
| `moire templeos iso2` | Selects the second ISO slot. |

A fresh face, a kept face and a boot from mutable C: are different starting conditions. Record which one was used when reporting a result.

## 19. TempleOS execution modes

| Command | Description |
|---|---|
| `moire templeos gateless` | Starts a fresh face stepped by rfOS without VT-x. |
| `moire templeos both` | Combines the gateless face with the lattice gate operating on selected ISO bytes. |
| `moire templeos self` | Uses the lattice gate against TempleOS live memory. |
| `moire templeos let` | Treats TempleOS ISO bytes as gate input without running a TempleOS guest. |
| `moire templeos holyc PROGRAM` | Lowers HolyC text or a TempleOS disk file and runs it through the lattice gate. |

These modes are not synonyms. Record the execution mode in every test.

## 20. Live TempleOS interaction

| Command | Description |
|---|---|
| `moire templeos type TEXT` | Sends text as guest keystrokes. |
| `moire templeos screen` | Displays guest screen and status. |
| `moire templeos live` | Routes keyboard and mouse to the guest until Scroll Lock. |
| `moire templeos off` | Returns the display to rfOS. |
| `moire templeos inner COMMAND` | Runs a substrate command in the OS hosted inside the TempleOS face. |

The `live` mode changes input ownership. Use Scroll Lock to return control.

## 21. TempleOS on-the-fly editing

TempleOS is an interactive development environment. HolyC supports interactive compilation and execution.

The field development cycle is:

**Inspect → Edit → Compile → Execute → Observe → Revise → Save.**

Example source:

```c
U0 RepairTest()
{
    "Repair test is running.\n";
}

RepairTest;
```

Create or open a source file using the TempleOS editor. Save it with `Ctrl+S`. F5 is the usual compile-and-run action for the current file.

A source include can load another file:

```c
#include "Repair.HC";
```

### Four different kinds of change

| State | Meaning |
|---|---|
| Live definition | Function is available in the current task. |
| Saved source | Source file exists in the guest filesystem. |
| Persistent guest state | File survives the relevant guest restart. |
| Boot-image integration | Change is included in a rebuilt bootable image. |

A live definition does not prove that the source was saved. A saved source file does not prove that it is loaded automatically after reboot. A working guest modification does not prove that the boot image has changed.

### Field repair procedure

1. Inspect the original source.
2. Preserve an original copy.
3. Make the smallest useful change.
4. Compile and execute it in the guest.
5. Test normal and failure cases.
6. Save the source.
7. Restart the face and verify that the source remains.
8. Integrate the change into the system build only when required.

The guest filesystem, host filesystem and rfOS storage are separate boundaries unless an explicit transfer mechanism connects them.

---

# PART VI — HARDWARE AND CONNECTIVITY

## 22. Hardware inspection

| Command | Description |
|---|---|
| `hw` | Inspects hardware. |
| `cores` | Reports available cores. |
| `nic` | Inspects network interfaces. |
| `uart` | Inspects serial interfaces. |
| `audio` | Inspects audio hardware. |
| `vmx` | Inspects virtualization support. |
| `hw claim kbd` | Claims keyboard ownership. |
| `hw release kbd` | Releases keyboard ownership. |

Hardware recognition does not prove that the associated driver or service is operational.

## 23. USB

| Command | Description |
|---|---|
| `usb` | Starts or inspects the USB path. |
| `usb watch` | Monitors USB reports. |
| `usb ehci` | Selects the EHCI path. |
| `usb uhci` | Selects the UHCI path. |

When a USB device fails, investigate in this order:

1. Physical connection.
2. Controller detection.
3. Controller initialization.
4. Device enumeration.
5. Driver support.
6. Actual input/output.

A keyboard that enumerates but delivers no reports is a different problem from a controller that never initializes.

## 24. Wired and wireless networking

The first objective is a working local connection, not internet access.

| Command | Description |
|---|---|
| `nic` | Inspects the network interface. |
| `wifi` | Enters or inspects the wireless path. |
| `wifi hw` | Inspects wireless hardware. |
| `wifi help` | Displays wireless adapter help. |
| `wifi help N` | Displays a selected help section. |
| `wifi more` | Displays additional adapter information. |
| `wifi wired` | Requests the wired path. |
| `wifi off` | Disables the wireless path. |

### Connection troubleshooting sequence

1. Verify the physical adapter, cable or radio.
2. Verify controller initialization.
3. Verify device and driver recognition.
4. Verify interface operation.
5. Verify address assignment.
6. Verify local gateway reachability.
7. Verify DNS resolution.
8. Verify external reachability.

Use host operating-system networking tools when the rfOS build does not expose the necessary diagnostic.

A recognized adapter is not proof of an address. An address is not proof of a route. A route is not proof of working DNS or internet access.

### Offline network servicing

If internet access is unavailable:

- Preserve existing working network configuration.
- Identify the adapter model and controller.
- Check whether the relevant driver or adapter pack is already present.
- Use local documentation and supplied host tools.
- Avoid replacing a working driver with an unverified package.
- Record the adapter identity, driver version, initialization result and failure point.

If the hardware works on the host but not inside rfOS, investigate the rfOS controller and driver path rather than assuming the physical adapter is defective.

## 25. Audio and sensing

| Command | Description |
|---|---|
| `audio` | Inspects audio hardware. |
| `senses` | Enters the sensing path. |
| `senses loop` | Runs the sensing loop path. |
| `senses say` | Uses the sensing/say path. |
| `senses read` | Reads sensing data. |
| `picture [secs]` | Captures or displays a picture for the requested interval. |
| `picture omega [secs]` | Displays the Omega picture path for the requested interval. |

A working codec does not establish that the complete RF modem path is calibrated.

## 26. RF communication

| Command | Description |
|---|---|
| `rf cal [44] [ac97]` | Calibrates the RF/audio path. |
| `rf send [N] [ac97] [44] [line] [mic]` | Transmits using the selected frame count and audio path. |
| `rf get [N]` | Retrieves the requested data. |
| `rf loop [N]` | Runs a local loop test. |
| `rf recv [SECS] [ac97] [44] [mic]` | Receives for the requested duration. |
| `rf carrier` | Enters carrier visualization. |
| `rf carrier tones` | Selects tones visualization. |
| `rf carrier waterfall` | Selects waterfall visualization. |
| `rf carrier static` | Selects static visualization. |
| `rf noise [rms]` | Inspects noise or RMS level. |
| `rf regs` | Inspects RF registers. |

Options select sample rate, codec path, frame count and input path. Confirm exact accepted combinations against the installed module's help output.

A software loop test does not prove that a physical radio link is working.

## 27. Voice and tunnel

| Command | Description |
|---|---|
| `say TEXT` | Speaks text. |
| `say key SECRET` | Uses a key with the say path. |
| `say loop TEXT` | Runs the say loop. |
| `hear [SECS] [mic]` | Captures audio for the requested interval. |
| `tunnel serve [N]` | Starts the tunnel service. |
| `tunnel name NAME VALUE` | Assigns a name/value mapping. |
| `tunnel mic` | Selects the microphone path. |
| `tunnel loop URL` | Starts the tunnel loop for a URL. |

## 28. Named addressing

The named address families include:

```text
zchg://NAME
hdgl://genome
hdgl://lattice
hdgl://field
hdgl://ring
hdgl://flash
hdgl://omega
```

`zchg://NAME` addresses a named destination. The `hdgl://` names identify substrate resources.

Do not assume that every address resolves through every transport.

---

# PART VII — ADVANCED SUBSYSTEMS

## 29. Wormhole and fabric

`wormhole` enters the interactive Ark terminal.

| Terminal command | Description |
|---|---|
| `send NAME` | Sends a named rider. |
| `fetch NAME` | Fetches a named rider. |
| `fab WORDS` | Addresses fabric members. |
| `admin COMMAND` | Sends an administrator command. |
| `fabric` | Displays instances and keys. |
| `quit` | Leaves the terminal. |
| `exit` | Leaves the terminal. |

Fabric membership, execution participation and checkpoint coordination are separate functions. A machine appearing in the fabric does not prove that it is participating in a particular job.

## 30. Overlord

| Command | Description |
|---|---|
| `overlord` | Enters the Overlord hatch. |
| `overlord last` | Inspects the last record. |
| `overlord disk` | Inspects disk state. |
| `overlord write` | Enters the write path. |
| `overlord seal SECRET` | Seals using the supplied secret. |
| `overlord close` | Closes the hatch. |
| `overlord off` | Disables the hatch. |

Remote write access is privileged. Confirm the target and permission boundary before performing a write.

## 31. Eye

| Command | Description |
|---|---|
| `eye open` | Opens the eye path. |
| `eye close` | Closes the eye path. |
| `eye show` | Displays eye state. |

The eye uses EtherType `0x88B6`; Overlord uses `0x88B5`.

## 32. Security and capabilities

| Command | Description |
|---|---|
| `advance` | Advances the entropy ratchet. |
| `attest` | Performs attestation. |
| `cap NAME` | Derives a named capability. |
| `seal TEXT` | Seals text. |
| `unseal HEX` | Unseals hexadecimal input. |

Do not treat a capability token as a general-purpose password. Do not place secrets in source files, screenshots or diagnostic logs.

---

# PART VIII — OFFLINE REPAIR AND MAINTENANCE

## 33. Repair hierarchy

Use the least invasive repair first:

**Inspect → Identify the layer → Reproduce → Isolate → Reversible test → Verify → Preserve → Rebuild only if necessary.**

Do not reset the entire system to diagnose one peripheral.

## 34. Offline repair kit

A complete offline kit should contain:

- Known-good boot media.
- Matching source revision.
- Firmware-only images.
- Build configuration and flags.
- Assembler and compiler tools.
- Runtime and payload source.
- Manifold and strand source.
- Required host-side tools.
- Device and adapter information.
- Command reference.
- Architecture notes.
- Firmware history.
- Regression ledger.
- Known-good test records.

The operator should not need internet access to identify the source of a failure or understand the next diagnostic step.

## 35. Repairing the operating system

When repairing rfOS:

1. Determine whether the failure occurs before or after the runtime prompt.
2. Record the exact output and active face.
3. Identify the relevant subsystem.
4. Inspect the matching source and build flags.
5. Preserve the current working state.
6. Make a minimal change.
7. Rebuild only the affected component when possible.
8. Test in the least destructive environment.
9. Preserve the repair and its test record.

Do not silently replace historical behavior with a new implementation. Record the version and reason for the change.

## 36. Repairing TempleOS

If TempleOS fails:

- Determine whether the face is running or merely selected for display.
- Inspect guest screen and status.
- Inspect the guest disk before resetting it.
- Check whether the failure is related to guest firmware, PIT timing, virtual hardware or HolyC execution.
- Preserve source files and checkpoints before attempting a reset.

If a HolyC program fails, isolate the program from the guest startup path. Test a small independent program before changing the system environment.

## 37. Repairing boot and firmware

Separate failures into these layers:

1. Host firmware.
2. Boot-medium recognition.
3. Router64 startup.
4. rfOS firmware initialization.
5. Runtime entry.
6. Payload dispatch.
7. Face initialization.
8. Guest virtual firmware.

A failure before the runtime prompt is not automatically an rfOS shell failure.

A guest stall after runtime initialization is not automatically a host BIOS failure.

Use firmware-only builds to isolate startup behavior where the corresponding build is available.

## 38. Repairing hardware connectivity

For USB, verify the controller before replacing the peripheral.

For networking, verify physical connection, controller, driver, interface, address, route, DNS and external reachability independently.

For audio, verify codec selection and input/output before testing RF modulation.

For wireless, inspect the adapter pack and initialization path before declaring the radio defective.

Preserve known-good configurations and record each successful layer.

---

# PART IX — LOCAL LLM AND DEVELOPMENT FROM INSIDE rfOS

## 39. Local model as an offline development asset

A local LLM can act as an offline development agent.

Recommended arrangement:

- Model runtime on the host.
- Agent controller on the host.
- Controlled rfOS bridge.
- rfOS as the target environment.
- TempleOS as the interactive HolyC development face.

The model does not need to run inside rfOS to develop programs inside rfOS.

A local Ollama service may use:

```text
http://127.0.0.1:11434
```

This is the model endpoint, not the rfOS bridge.

## 40. Agent bridge architecture

The proposed arrangement is:

```text
LOCAL MODEL
    |
AGENT CONTROLLER
    |
AUTHENTICATED BRIDGE
    |
RFOS TRANSPORT ADAPTER
    |
RFOS RUNTIME
    |
TEMPLEOS FACE
    |
HOLYC COMPILER
    |
EXECUTION RESULT
    |
BRIDGE RETURNS RESULT
    |
LOCAL MODEL
```

The bridge is an additional component. It is not an existing rfOS command or an already verified feature of `gate9s-c`.

## 41. Bridge protocol specification

**Proposed protocol identifier:** `RFOS-AGENT/1`

### Transport

Preferred local transports:

- Windows named pipe: `\\.\pipe\rfos-agent-v1`
- Linux Unix socket: `/run/user/UID/rfos-agent-v1.sock`

A TCP development fallback should bind only to `127.0.0.1`.

Use UTF-8 JSON Lines: one complete request per line and one complete response per line.

### Request format

```json
{
  "protocol": "RFOS-AGENT/1",
  "id": "000001",
  "operation": "system.status",
  "arguments": {},
  "session": "SESSION_ID"
}
```

### Response format

```json
{
  "protocol": "RFOS-AGENT/1",
  "id": "000001",
  "status": "ok",
  "result": {}
}
```

The request identifier correlates the response with its request. The protocol name identifies the message format. The session field identifies an authenticated session.

### Authentication

The initial implementation should use local operating-system access controls and a provisioned random secret for session authentication.

Requirements:

- Restrict the pipe or socket to the intended local account.
- Authenticate each session.
- Keep secrets out of model prompts and operation logs.
- Reject malformed or unauthenticated messages.
- Record operation, request ID, result and approval state.
- Close sessions on authentication failure or protocol violation.

The agent must not be able to retrieve or change its own authentication secret.

### Initial allowlist

Read-only operations:

| Operation | Purpose |
|---|---|
| `system.status` | Read runtime status. |
| `system.help` | Read available help. |
| `system.tree` | Read graph/tree information. |
| `system.processes` | Read process state. |
| `hardware.inspect` | Inspect hardware. |
| `storage.inspect` | Inspect permitted storage metadata. |
| `console.capture` | Capture console output. |
| `face.status` | Inspect face state. |
| `source.read` | Read permitted source files. |

Development operations:

| Operation | Purpose |
|---|---|
| `source.stage` | Stage source in a designated workspace. |
| `templeos.type` | Send approved text to TempleOS. |
| `templeos.compile` | Request HolyC compilation. |
| `templeos.execute` | Execute an approved test. |
| `test.capture` | Capture test output. |
| `checkpoint.create` | Request a checkpoint. |

The bridge must not expose unrestricted host shell execution, arbitrary host filesystem access, raw disk writes, firmware replacement or unattended boot-image replacement.

These are protocol design requirements, not existing `gate9s-c` capabilities.

## 42. First HolyC round-trip test

The first test should establish that the local agent can stage a HolyC source file, request execution inside TempleOS and receive the actual output.

Create `AGENT0.HC`:

```c
U0 AgentProbe()
{
    "RFOS_AGENT_OK\n";
    "TEMPLEOS_HOLYC_EXECUTED\n";
}

AgentProbe;
```

### Manual baseline

Before using the bridge:

1. Open TempleOS.
2. Create `AGENT0.HC`.
3. Enter the source.
4. Save it.
5. Compile and run it.
6. Confirm both expected output lines appear.

Expected output:

```text
RFOS_AGENT_OK
TEMPLEOS_HOLYC_EXECUTED
```

This proves the basic guest-side test works independently of the agent.

### Bridge test

After the manual baseline succeeds, the bridge should:

1. Authenticate the local agent.
2. Inspect rfOS.
3. Confirm the TempleOS face is ready.
4. Transfer `AGENT0.HC` into a designated guest workspace.
5. Verify the source SHA-256 hash.
6. Request approval to compile and execute.
7. Open and compile the file through the verified guest interface.
8. Capture actual output.
9. Return the output and execution status to the local model.

The test passes only if:

- The source hash matches.
- Compilation succeeds.
- Execution completes.
- Both expected output strings are captured.

A successful execution does not prove that the source is persistent or integrated into a boot image.

## 43. Agent permission levels

| Level | Permission |
|---|---|
| 0 | Read-only inspection. |
| 1 | Generate source. |
| 2 | Stage source in a workspace. |
| 3 | Compile and execute approved tests. |
| 4 | Modify persistent guest files. |
| 5 | Modify runtime or firmware. |
| 6 | Rebuild or replace bootable images. |

Start at inspection and source staging. Require approval for compilation, execution, persistence and system modification.

The model must not increase its own authority.

## 44. In-system development cycle

```text
INSPECT
   |
UNDERSTAND
   |
GENERATE
   |
TRANSFER
   |
COMPILE
   |
EXECUTE
   |
OBSERVE
   |
COMPARE
   |
REVISE
   |
PRESERVE
```

The first successful HolyC round trip is the initial milestone. Broader autonomous development should follow only after transport, authentication, permissions, persistence and recovery have been tested.

---

# PART X — BUILD AND SOURCE REFERENCE

## 45. Build configuration

Relevant build conditions include:

- `HDGL_METAL`
- `NO_OVERLORD`
- `HDGL_INNER`
- `RFOS_FIRMWARE`
- `RFOS_UEFI`
- `STRAND_MASK`

A feature present in source may not be present in a particular image. Record all build flags with the resulting image.

## 46. Source map

| Source path | Subsystem |
|---|---|
| `boot/runtime64.asm` | Runtime shell and direct handlers. |
| `phyllotaxis/omega.asm` | Omega payload and command/help tree. |
| `phyllotaxis/manifold/face_firmware.asm` | Guest virtual firmware. |
| `phyllotaxis/manifold/face_step.asm` | TempleOS face modes. |
| `phyllotaxis/manifold/face_holyc.asm` | HolyC path. |
| `phyllotaxis/manifold/face_rfos.asm` | rfOS face. |
| `phyllotaxis/manifold/face_field.asm` | Field subsystem. |
| `phyllotaxis/manifold/face_ckpt.asm` | Checkpoints. |
| `phyllotaxis/manifold/face_disk.asm` | Face disk. |
| `phyllotaxis/strands/rf_shell.asm` | RF command path. |
| `phyllotaxis/strands/say.asm` | Say/hear. |
| `phyllotaxis/strands/tunnel.asm` | Tunnel. |
| `phyllotaxis/strands/lend.asm` | Wireless path. |
| `phyllotaxis/strands/drop.asm` | Drops. |
| `phyllotaxis/strands/senses.asm` | Sensing. |
| `phyllotaxis/strands/picture.asm` | Picture path. |

---

# PART XI — HISTORY, REGRESSIONS AND FIELD RECORDS

## 47. Development chronology

| Period | Development |
|---|---|
| Dec 17 | Gate 1 Router64 boot chain and initial substrate payload; Gate 2 field, basin and faces. |
| Dec 18–20 | VGA, keyboard, Intel HDA, AC'97, capture and calibration; Gate 3 soundcard transport; Gate 4 octave-ladder modem and HDGL-SQL; Gate 5 audio capture and two-QEMU cable tests; Overlord Ethernet hatch. |
| Dec 20 | TempleOS transition from standalone BIOS handoff to internal rfOS face with guest CPU state, memory, ports, interrupts and virtual firmware. |
| Dec 21 | Hardware census, boot disk Omega node, persistent TempleOS C: disk, mutable faces and world environment. |
| Dec 22 | Block store, named blocks, signed roots, face payloads, save/restore, World/Ark and branch-oriented help tree. |
| Dec 23–24 | Software x86-64 stepper without VT-x; gateless, both, self and let modes; HolyC lowering and Alpine. |
| Dec 25–27 | Drops, ISO index, wormhole send/fetch, wireless packs, USB EHCI/UHCI, keyboard/mouse, Ethernet/CDC and USB controller fixes. |
| Dec 28 | fw0.1 host firmware independence, relay fabric, sealed messages, wireless face and timing. |
| Dec 29 | Transferable checkpoints, memory-map correction, wormhole expansion, PIT-fixed rider and UEFI door. |
| gate9s-c | Later integrated system state. |

## 48. Regression ledger

Known regression categories and fixes include:

| Area | Observed issue or correction |
|---|---|
| TempleOS startup | PIT channel-0 timing caused a guest stall; corrected in the later rider. |
| USB | xHCI polled input delay and lost keyboard reports required controller/input-path corrections. |
| Audio | HDA codec selection could choose the wrong HDMI codec. |
| Wireless | Wireless face startup could fail under high RAM occupancy. |
| Checkpoints | Checkpoint page map overlapped wormhole BSS at `0x0E700000`; moved to `0x0E708000` with bounds checks. |
| Wireless packs | Pack-name mismatch affected selection. |
| Installer | Partial sector writes, burner self-overwrite, Windows volume handles and shell quoting required corrections. |
| Overlord | Ping handling and partition safety required corrections. |
| Wormhole | Workspace and memory boundaries required expansion and checks. |

Relevant historical commit identifiers include:

- Firmware: `8e70b3fa4a45`, `82303702270b`, `85f12b89c707`, `432dce997093`, `0abd56a95bc2`.
- UEFI: `48cc39d65167`, `4be5911c8969`, `6a03992a405b`.
- USB: `dfb727b82852`, `cedbcb1bac47`, `1469f426b28e`, `7d715dbf28ea`.
- Audio: `1ee370ab569c`, `2a09b9bb1c65`, `5795b2fd4ec5`.
- Wait loop: `e83f0ca40371`, `e2a44b0e9a7d`, `f5d9c2fea8ba`, `391b2eead473`.
- Storage/checkpoint: `624c234dcf65`, `cb3a5c8d156b`, `ebaf3eb2315d`, `579f46d05ff3`, `724cc9fb2b1b`, `88eb5fc8e9e6`, `4ccd73a05fe2`, `db842946e6cb`.
- Distribution: `275d443acacc`, `5a9347c6ee35`, `d4f435514366`, `694dd3377545`, `4588e3b30bd9`, `86b298bbd2b3`, `2ffa42070df5`, `60b4c99900d7`, `e0a8f3018c42`.
- Wormhole: `e97808827781`, `204539fbfd57`, `a48c6debebf9`, `437e6fc3897b`, `15a86452378a`, `992a861af587`.

These are historical identifiers. Their presence here is not a claim that every associated feature is present or tested in the current image.

## 49. Field test record

Use this record whenever testing a device, firmware image, command or repair.

```text
DATE:
MACHINE:
CPU:
RAM:
BOOT MEDIUM:
FIRMWARE:
BUILD REVISION:
BUILD FLAGS:
ACTIVE FACE:
DEVICE:
COMMAND OR PROCEDURE:
EXPECTED RESULT:
OBSERVED RESULT:
TEST ENVIRONMENT:
PERSISTENCE RESULT:
EVIDENCE CATEGORY:
PASS / FAIL:
NOTES:
```

A useful repair record identifies the original behavior, the change, the affected version, the test environment, the observed result and whether the change survived restart.

---

# PART XII — OPERATIONAL COMPLETION

## 50. Offline readiness

A complete offline operating kit should allow an operator to:

1. Identify the host equipment.
2. Prepare and verify boot media.
3. Understand the firmware startup path.
4. Boot the system.
5. Inspect the runtime and hardware.
6. Navigate faces.
7. Use storage and checkpoints.
8. Connect supported hardware.
9. Diagnose wired and wireless connectivity.
10. Use audio, sensing and RF paths.
11. Edit and execute HolyC inside TempleOS.
12. Preserve guest source and working state.
13. Repair the OS without internet access.
14. Rebuild from matching local source and tools.
15. Connect a local LLM through a controlled bridge.
16. Develop, test and preserve new software from inside the running environment.

## 51. Canonical maintenance rule

This manual is intended to be the primary operational reference for the named target revision.

Future changes should preserve historical information and identify:

- The affected version.
- The source implementation.
- The command or procedure changed.
- The reason for the change.
- The evidence supporting the change.
- Whether the change is tested or proposed.

Do not silently convert a proposed feature into a documented implementation.

Do not silently remove a command or behavior because a later version replaces it.

The manual should grow as a traceable operational record, not become a collection of competing descriptions.

**End of field manual.**

