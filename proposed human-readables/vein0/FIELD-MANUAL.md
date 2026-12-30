# Offline field manual

## 1. Before booting

Identify which artifact you have:

- Core stick image.
- Analog QEMU rider.
- Firmware ROM (`rfos.rom`).
- A historical gate image or rider.

Do not mix instructions from different artifacts. A core image, firmware ROM, and rider are separate deliverables.

Keep an untouched copy of the image and its checksum. For a firmware ROM change, rebuild the rider/library checksum as described in the firmware documentation.

## 2. First boot and console

The normal image reaches the `Router64-RF>` shell after the boot chain and runtime initialize. The firmware ROM path is different: QEMU loads `rfos.rom` as BIOS replacement and the ROM itself places runtime and payload in memory.

At the prompt:

```text
help
help faces
help moire
help screen
help disks
help hardware
help hatch
help lattice
help radio
help keys
help games
```

Use branch help rather than relying on a copied command list when operating the current image. For an older image, use the version-matched manual and its help output.

## 3. Booting TempleOS

1. Check the available ISO names:

   ```text
   moire templeos isos
   ```

2. Select a named ISO or a slot for the next fresh face:

   ```text
   moire templeos iso <name>
   moire templeos iso1
   moire templeos iso2
   ```

3. Start a fresh face:

   ```text
   moire templeos new
   ```

4. Run/resume the kept face:

   ```text
   moire templeos
   ```

5. Show the guest screen/status:

   ```text
   moire templeos screen
   ```

The exact ISO names and slots depend on the rider index present on the stick.

## 4. Choosing an execution mode

Use the normal `moire templeos` path when you want the hardware-virtualized path and the CPU/build support it.

Use:

```text
moire templeos gateless
```

when you want the software stepper rather than VT-x.

Use:

```text
moire templeos both
```

for gateless execution with the gate operating beside it on the ISO bytes.

Use:

```text
moire templeos self
```

for gateless execution with the gate reading TempleOS's live memory.

Use:

```text
moire templeos let
```

when the ISO bytes themselves are the gate input and no guest OS is run.

Do not treat these as equivalent speed settings. They change what is executed and what data is supplied to the gate.

## 5. Sending input to TempleOS

For bounded text input:

```text
moire templeos type <text>
```

The current source sets the type path to 600 face rounds.

For direct keyboard and mouse control:

```text
moire templeos live
```

Scroll Lock returns input control to the outer console. `moire templeos off` returns the display to the rfOS console; it is not a substitute for Scroll Lock when live input ownership is active.

## 6. Screen navigation

```text
view
view console
view templeos
view rfos
view split
```

- F12 cycles pictures.
- Shift+F12 moves one face inward.
- Ctrl+F12 enters the face currently shown.
- Left click enters a face.
- Drag selects text.
- Double-left selects a word.
- Right click copies; right-click twice pastes.

## 7. TempleOS C: disk

```text
moire templeos disk
moire templeos disk check
moire templeos disk trace
moire templeos disk trace clear
moire templeos disk last
moire templeos disk box
```

Use `disk reset` only when intentionally resetting the mutable face C: disk:

```text
moire templeos disk reset
```

This is destructive. It is not a reset of the outer boot disk.

## 8. Save and restore

Save the current face session:

```text
moire templeos save
```

Restore after reboot:

```text
moire templeos restore
```

Automatic checkpoints:

```text
moire templeos keep on
moire templeos keep off
moire templeos keep resume
moire templeos keep step <N>
```

The checkpoint source describes periodic checkpoints and a step limit. Do not assume a checkpoint is a complete physical-disk backup. Preserve the original stick and face C: data if they matter.

## 9. rfOS as a face

```text
moire rfos
moire rfos new
moire rfos image
moire rfos screen
moire rfos live
moire rfos off
```

`new` reboots the mutable rfOS face while retaining its C: disk. `image` copies the current boot image to that face's C: and reboots it. Use the `field` subcommands only with the matching field command reference.

## 10. Disk and store inspection

```text
disk
disk check N
identity
drop
drop <name>
cat S
```

`cat S` prints a sector. `exec S` loads and executes sector code; do not run it on an unknown or untrusted disk.

The SQL interface is:

```text
sql open <secret>
sql put
sql get
sql del
sql begin
sql end
sql stat
sql close
sql <SQL>
```

The SQL module/backend availability depends on the image and disk path. The runtime loader path described in source expects the store module in sectors 2048+ and checks for a legacy IDE/ATA channel. Do not assume every storage device uses that same loader path.

## 11. Hardware inspection

Start with:

```text
hw
info
dna
nic
uart
audio
vmx
```

Other advertised paths:

```text
senses
picture
picture omega
usb
usb watch
usb ehci
usb uhci
usb net
cores
```

A command returning a hardware summary does not prove every driver path is operational. Record the exact board, controller, build variant, and result.

## 12. Radio and communication

RF modem:

```text
rf help
rf cal
rf send
rf get
rf loop
rf recv
rf carrier waterfall
rf noise
rf regs
```

Word frames:

```text
say <words>
say key <secret>
say loop <words>
hear
```

Tunnel/name paths:

```text
tunnel serve
tunnel name <name> <value>
tunnel mic
tunnel loop <url>
zchg://<name>
hdgl://omega
```

The `hdgl://` name family also includes genome, lattice, field, ring, and flash.

## 13. Overlord safety

The hatch is a raw Ethernet control path. It is not a general-purpose authenticated network service unless sealing is configured.

```text
overlord
overlord last
overlord disk
overlord seal <secret>
```

`overlord write` permits cable-side memory/disk writes. Enable it only when intentionally transferring that authority over a trusted physical/network path. A local key closes the interactive hatch.

The eye is separate:

```text
eye open
eye close
eye show
```

## 14. Wormhole and Wi-Fi

`wormhole` enters the online Ark terminal. Its documented help includes:

```text
send <name>
fetch <name>
quit
```

Wi-Fi help:

```text
wifi
wifi wired
wifi hw
wifi help
wifi help <N>
wifi more
wifi off
```

The wireless adapter is lent to a Linux face. The help guide is carried locally, so it can still be read without internet.

## 15. Firmware ROM in QEMU

From the project root:

```sh
make rom
qemu-system-x86_64 -bios build/rfos.rom -m 1024 -serial stdio
```

For q35/AHCI, use the exact command in `FIRMWARE-HISTORY.md`.

The ROM path is not the same as the ordinary BIOS boot path. fw0.1 removes host IVT/IDT/BDA and real-mode return dependencies, while the TempleOS face still receives virtual firmware services.

## 16. Troubleshooting guide

### Keyboard characters are wrong

The firmware record specifically notes that keyboard-controller setup is required for correct set-1 translation; without it, `help` was observed as `,,jj`. Check whether the image is using the firmware ROM path and whether the keyboard controller path initialized.

### TempleOS stalls during boot

First identify:
- exact image/rider version,
- normal VT-x versus gateless/both/self,
- BIOS boot versus Analog QEMU firmware ROM,
- exact last visible line.

A PIT channel-0 initialization omission was fixed in the Dec 29 Analog QEMU 2.0 rider lineage. That historical issue is relevant only when the symptom matches the recorded TempleOS “Enable IRQ's” stall in the pre-fix rider.

### F12 causes corrupted display or crash on old images

The project history records an uninitialized face-picture/console-picture bug affecting real hardware and QEMU with nonzero RAM. gate9j carried the repair across gate8w–gate9i. Use a repaired image; do not assume an old unrepaired image is safe because it passed zeroed-RAM QEMU tests.

### Disk or SQL unavailable

Identify the exact disk path and image:
- legacy IDE/ATA loader,
- AHCI path,
- USB path,
- HDGL-SQL module and block store.

Do not assume the runtime's old module-loader prerequisite describes every later payload storage path.

### Firmware ROM does not boot on a physical board

fw0/fw0.1 were documented as QEMU-tested. Real motherboard memory-controller training is explicitly a later research problem. Do not flash a board as a troubleshooting experiment. Preserve the vendor firmware and use QEMU first.

## 17. What to record when reporting a failure

Record:
- image/rider/ROM filename and SHA-256,
- version/gate and build flags if known,
- board, CPU, RAM, GPU, storage controller, NIC, audio codec,
- BIOS/UEFI/ROM path,
- command typed exactly,
- output and last visible line,
- whether the failure repeats after cold boot,
- whether RAM was randomized in QEMU,
- whether the same image works under another boot path.

This prevents a firmware-path issue from being confused with a payload, face, or device-driver issue.
