

# Repair and Field Service

## 1. Repair philosophy

The system must remain serviceable when external downloads, package repositories, network access, and remote support are unavailable.

A repair should proceed from the least invasive operation to the most invasive:

1. Inspect the running system.
2. Identify the affected face, strand, device, or storage region.
3. Test a small change in the live session.
4. Edit and save the source file.
5. Reload or recompile the changed code.
6. Test the repair under the same conditions that exposed the fault.
7. Preserve the working source and, where supported, a checkpoint.
8. Rebuild the bootable image only when the repair requires it.

Do not confuse a successful live test with a permanent repair. A change held only in memory may disappear at reset.

## 2. TempleOS: edit and execute while running

TempleOS is particularly useful as a field-repair environment because HolyC is compiled as it is entered. There is no mandatory separate compile-and-link cycle for ordinary source files. Top-level statements execute as they are compiled, and functions can be called from the live command environment.

This gives the operator a short repair loop:

**Inspect → edit → execute → observe → revise → save.**

### Editing a source file

At a native TempleOS prompt:

- `Ed("Repair.HC");` — opens the editor on `Repair.HC`, creating the file if necessary.
- `Ctrl+S` — saves the current edit.
- `Esc` — exits the editor; verify the file was saved before leaving.
- `F5` — compiles and runs the current file from the editor.
- `#include "Repair.HC";` — loads and compiles the file from the command prompt.
- `Type("Repair.HC");` — prints a file's contents for inspection.
- `Dir;` — lists the current directory.

A simple live test file:

```c
U0 RepairTest()
{
    "Repair test is running.\n";
}

RepairTest;
```

Save it as `Repair.HC`, then use F5 in the editor or include it from the command prompt. The function becomes callable in the current task after compilation.

### Change one thing at a time

When repairing a malfunctioning function:

1. Inspect the original source.
2. Record the original behavior.
3. Make a small edit.
4. Compile and run the changed file.
5. Call the changed function directly.
6. Test both the expected case and a failure case.
7. Keep the previous working version until the replacement is verified.

Avoid replacing an entire subsystem just to correct one function. A small live edit is easier to test and easier to reverse.

### Live namespace and function replacement

TempleOS keeps compiler symbols available in the running task. Loading revised source can introduce updated function definitions into that live environment. This makes it possible to test a correction without rebuilding the whole operating system.

Important distinction:

- **Live definition:** the newly compiled function available to the current task.
- **Saved source:** the file containing the repair.
- **Boot-time source:** the version loaded again when the system starts.
- **Bootable image:** the packaged system that must be rebuilt or updated if the repair is to travel with the image.

A successful live replacement does not prove that the boot sequence will load the same source after a reboot.

### Inspecting and debugging

Useful native TempleOS operations include:

- `Uf("FunctionName");` — inspect the generated machine code for a function.
- `Trace;` — enter tracing facilities where supported.
- `Dbg();` — enter the debugger from a suitable debugging point.
- `Find("text", "Repair.HC");` — search a source file.
- `Find("old", "Repair.HC", "", "new");` — use the editor's search-and-replace facility.

These are native TempleOS examples, not rfOS shell commands. Their availability depends on the actual TempleOS guest environment and version.

## 3. TempleOS through the rfOS face

When TempleOS is running as an internal face, use the rfOS controls to interact with it.

| Command | Purpose |
|---|---|
| `moire templeos` | Enter or select the TempleOS face. |
| `screen` | Inspect the current face display. |
| `type TEXT` | Send text to the guest input. |
| `live` | Enable live interaction. |
| `off` | Disable live interaction. |
| `inner CMD` | Send a command through the inner environment. |
| `holyc PROGRAM` | Invoke the HolyC execution path exposed by the face. |
| `save` | Save the supported face state. |
| `restore` | Restore the supported saved state. |
| `keep on` | Enable the keep mechanism. |
| `keep resume` | Resume its operation. |
| `keep step N` | Advance by the requested number of steps. |
| `keep steps N` | Set the step count. |

The rfOS wrapper is not automatically equivalent to a full native TempleOS desktop. In particular, do not assume every native editor shortcut, filesystem operation, or debugging feature is exposed through the wrapper. Use the guest's actual prompt and display to confirm which environment is active.

## 4. Repairing rfOS itself

Begin with inspection rather than reset.

At the rfOS prompt:

```text
help
info
dna
omega
uptime
ps
tree
```

These commands provide the available help, system identity, current state, runtime information, process information, and structure view.

For storage inspection:

```text
disk
disk check
identity
ls
sectors
```

Use the exact syntax shown by the running build's help output where a command accepts additional arguments.

For a suspected sector problem:

```text
cat S
```

reads sector `S` for inspection.

```text
exec S
```

loads and executes a sector payload. Treat this as potentially destructive or unsafe: do not use it as a casual inspection command.

`reset` rebuilds the runtime graph and repeats its boot sequence. It is not the same as a physical reboot and should not be the first response to an unexplained failure.

## 5. Repairing a hardware connection

First identify which layer is failing:

1. Is the device visible to the machine?
2. Is the controller initialized?
3. Is the device claimed by the correct driver or subsystem?
4. Is the interface operational?
5. Does it have a usable network configuration?
6. Can it reach another machine?
7. Can it reach an external destination?

Do not treat a visible device as proof of a working network connection.

### Hardware discovery

Use:

```text
hw
cores
nic
uart
usb
audio
```

These inspect the hardware and subsystem information exposed by the running build.

For USB:

```text
usb
usb watch
usb ehci
usb uhci
```

Use the controller-specific inspection to narrow down whether the device or its controller is the problem. A device that does not appear at all is a different fault from one that appears but does not function.

For keyboard ownership:

```text
hw claim kbd
hw release kbd
```

Use these when keyboard input is being claimed by the wrong environment. Do not assume that releasing the keyboard repairs a USB controller fault.

### Wired networking

Start with:

```text
nic
wifi wired
```

Inspect the NIC and select the wired path. Then check the physical connection, link state, interface configuration, and reachability using the network tools available in that build.

A successful link indication proves only that the physical or virtual link is present. It does not prove that address assignment, routing, name resolution, or external connectivity works.

### Wireless networking

Start with:

```text
wifi
wifi hw
wifi help
```

Use `wifi help` and `wifi help N` to inspect the available operations in the installed wireless pack.

The wireless path depends on the hardware, driver support, firmware or pack contents, and the build configuration. If the wireless face fails to start, inspect RAM availability and the loaded pack before assuming the radio itself is defective.

### Network and tunnel services

The available network-related commands include:

```text
usb net
usb net ip
tunnel
name NAME VALUE
loop URL
serve N
```

Use the installed build's help to confirm the exact argument grammar. These are rfOS facilities; they should not be confused with native TempleOS networking.

**Important:** stock TempleOS does not provide ordinary native internet networking. In this system, network access is provided through the rfOS hardware and network facilities. TempleOS can be the environment in which you edit and develop the repair, while rfOS provides the external connectivity.

## 6. Repair without internet access

Prepare a local repair kit before it is needed. It should include:

- The bootable image and its matching source revision.
- Firmware-only images and their matching source.
- Source files for the runtime, manifold, and strands.
- Known-good copies of firmware and hardware-related files.
- A record of the build flags used to create the working image.
- A local copy of the command reference and recovery procedures.
- A record of known-good hardware configurations.
- A writable backup medium.

For an offline source repair:

1. Locate the affected source file.
2. Inspect the file and its dependencies.
3. Copy the original to a separate backup name or medium.
4. Edit the source in the available environment.
5. Compile or load the changed source using the appropriate toolchain.
6. Test it in the running environment.
7. Save the verified source.
8. Rebuild the image only if the change must be included in the bootable release.

Do not assume the TempleOS guest can directly edit the host's source tree. The guest filesystem, rfOS storage, and host filesystem are separate boundaries unless an explicit transfer or shared-storage mechanism is available.

## 7. Recovery and preservation

Before attempting a repair that could damage state:

- Record the current system identity.
- Record the current build and firmware version.
- Inspect the disk and relevant sectors.
- Preserve any important saved face state.
- Keep a known-good bootable image.
- Avoid writing to the original recovery medium.

Use `save` and `restore` for the state they actually support. They are not substitutes for a verified source backup or a full disk image.

If a repair makes the system worse, return to the known-good source or image rather than stacking unverified edits.

## 8. Repair record

Record every field repair:

```text
DATE:
SYSTEM / BUILD:
FIRMWARE:
ACTIVE FACE:
AFFECTED DEVICE OR SUBSYSTEM:
OBSERVED FAILURE:
SOURCE FILE:
ORIGINAL BEHAVIOR:
CHANGE MADE:
LIVE TEST:
REBOOT TEST:
PERSISTENCE TEST:
RESULT:
KNOWN LIMITATIONS:
```

A repair is not complete until its persistence behavior is known. State explicitly whether it works only in the current session, survives a face restart, survives a system reboot, or is included in a rebuilt image.

