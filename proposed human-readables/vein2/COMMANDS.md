# Command Reference

## 1. Using the console

The console accepts commands through the runtime shell. Commands are handled by the runtime first, then passed to the substrate payload dispatcher.

A command may therefore belong to:

- The runtime shell.
- The substrate payload.
- A face such as TempleOS or rfOS.
- A strand such as RF, Wi-Fi, or wormhole.
- A guest operating system.
- The host environment outside rfOS.

The command descriptions below identify these contexts.

**Availability labels**

- **Implemented:** corresponding command handling exists in the current source.
- **Partial:** a handler exists, but behavior is limited.
- **Conditional:** depends on build flags, hardware, or loaded modules.
- **Verify:** exact behavior or argument handling still requires a dedicated test.

---

## 2. Runtime and substrate

| Command | Arguments | Description |
|---|---|---|
| `help` | `[branch]` | Displays the command index. With a branch name, displays that branch's detailed help. |
| `omega` | `[N]` | Without an argument, prints the Omega graph. With a node number, prints that node's state. |
| `tick` | — | Advances the Omega graph and phi/security epoch, then displays the graph. |
| `dn` | — | Displays the analog summary. |
| `aphase` | — | Displays analog phase and its lock/pluck status. |
| `ps` | — | Displays tick, consensus, lock, GOI, and GUZ information. |
| `uptime` | — | Displays the current tick count as uptime. |
| `wave` | — | Displays the eight nibbles of the current wave aggregate. |
| `phi` | — | Displays populated nodes from the initial graph region. |
| `info` | — | Displays CPU identity, memory, PCI child count, NIC count, UART count, and execution mode. |
| `dna` | — | Displays the CPU vendor string and architecture information. |
| `tree` | — | Walks the root node's child chain and prints its nodes. |
| `glyph N S` | Node, state | Writes a state value to node N. Runtime bounds are node 0–63 and state 0–4. |
| `b4096 N` | Node | Displays the selected node's 64-bit value as four hexadecimal groups. |
| `reset` | — | Clears and rebuilds the runtime Omega graph and reruns the boot sequence. It is not a physical reboot. |
| `reboot` | — | Requests a system reboot. |
| `halt` | — | Stops the system. |
| `cls` | — | Clears the console display. |
| `history` | — | Displays or navigates the command history. |

### Runtime commands with limited behavior

These names are accepted by the current runtime dispatcher, but their implementations are not full versions of the operations implied by their names:

- `ls` — prints a placeholder response; it is not a complete filesystem listing.
- `sectors` — prints a placeholder response; it is not a complete disk-layout browser.
- `strand` — prints a placeholder response; it is not a complete strand inspector.

Do not use these as substitutes for the payload disk or subsystem commands.

### Sector operations

| Command | Description |
|---|---|
| `cat S` | Reads one sector and prints its contents as hexadecimal bytes. |
| `exec S` | Loads 16 sectors beginning at sector S into memory at `0x30000`, then calls that address. |

**Warning:** `exec S` executes disk contents as code. Only use it with a sector range you intentionally trust.

### Security commands

| Command | Arguments | Description |
|---|---|---|
| `advance` | — | Advances the security epoch/entropy ratchet. Invalidates the S-box and PRK cache. |
| `attest` | — | Commits an attestation/PCR-chain step and prints the resulting 32-byte value. |
| `cap NAME` | Capability name | Requests the named capability. Exact capability names and authorization conditions depend on the implementation. |
| `seal TEXT` | Text | Seals a message using the runtime security layer. |
| `unseal HEX` | Hexadecimal sealed data | Attempts to open sealed data. |

The security commands are not interchangeable: `advance` changes the epoch, `attest` commits a chain step, and `seal`/`unseal` operate on message data.

---

## 3. Face execution — TempleOS

### Starting and selecting TempleOS

| Command | Description |
|---|---|
| `moire templeos` | Runs the kept TempleOS face for its default number of rounds. VT-x is used when available and supported by the build. |
| `moire templeos N` | Runs TempleOS for N rounds. The face can be kept between console commands. |
| `moire templeos new` | Starts a fresh TempleOS face rather than resuming the kept face. |
| `moire templeos boot` | Starts a fresh face from its own C: disk instead of booting the CD image. |
| `moire templeos isos` | Lists ISO entries from the stick's ISO index. |
| `moire templeos iso NAME` | Selects the named ISO for a fresh face. Its associated save name is based on the ISO name. |
| `moire templeos iso1` | Selects the first built-in ISO slot. |
| `moire templeos iso2` | Selects the second built-in ISO slot. |

### Execution modes

| Command | Description |
|---|---|
| `moire templeos gateless` | Starts a fresh TempleOS face stepped by rfOS software execution. Does not require VT-x. |
| `moire templeos both` | Runs gateless execution with the lattice gate beside it, operating on the selected ISO's bytes. |
| `moire templeos self` | Runs gateless execution with the gate operating on TempleOS's live memory. |
| `moire templeos let [steps]` | Uses the ISO as the gate's words without running the operating system. The optional step count limits the run. |
| `moire templeos iso NAME self` | Selects the named ISO and starts it in self mode. |
| `moire templeos holyc PROGRAM` | Invokes the HolyC program path. Program handling depends on the face implementation. |

These modes have different execution semantics. `both` and `self` are not aliases.

### Input and display

| Command | Description |
|---|---|
| `moire templeos type TEXT` | Sends text to the TempleOS face and runs 600 rounds. |
| `moire templeos screen` | Displays the TempleOS screen without advancing execution rounds. |
| `moire templeos live` | Gives the face keyboard and mouse input. Scroll Lock returns control to the console. |
| `moire templeos off` | Returns the full display to the console. |
| `moire templeos inner CMD` | Runs CMD inside the TempleOS face using the internal HDGL OS path. |

`live` changes input ownership. It is not the same as `screen`, which displays the face without handing it live input.

### Session persistence

| Command | Description |
|---|---|
| `moire templeos save` | Saves the TempleOS session to the stick. |
| `moire templeos restore` | Restores the saved session after reboot, where the required rider and storage environment are available. |

### TempleOS disk

| Command | Description |
|---|---|
| `moire templeos disk` | Displays the current C: disk status. |
| `moire templeos disk reset` | Resets the face disk state. |
| `moire templeos disk check` | Checks the face disk. |
| `moire templeos disk trace` | Displays the disk access trace. |
| `moire templeos disk trace clear` | Clears the disk access trace. |
| `moire templeos disk last` | Displays the previous-boot black-box record. |
| `moire templeos disk box` | Displays the current-boot black-box record. |
| `moire templeos disk NAME` | Selects or addresses a named private face disk. |

Disk reset and disk trace are different operations. The trace commands inspect access history; reset affects the face disk state.

### Automatic checkpoints

| Command | Description |
|---|---|
| `moire templeos keep on` | Enables periodic checkpoint keeping. |
| `moire templeos keep off` | Disables keeping and clears the relevant resume state. |
| `moire templeos keep resume` | Resumes from the newest complete checkpoint. |
| `moire templeos keep step N` | Sets the checkpoint execution limit to N steps. |
| `moire templeos keep steps N` | Alternate accepted spelling of the step-limit command. |

Checkpoint keeping and whole-session `save`/`restore` are separate persistence mechanisms.

---

## 4. Face execution — rfOS

| Command | Description |
|---|---|
| `moire rfos` | Starts or resumes the rfOS face. |
| `moire rfos N` | Runs the face for N rounds. |
| `moire rfos new` | Starts a fresh rfOS face. |
| `moire rfos image` | Loads the rfOS face image from the boot disk into its C: environment. |
| `moire rfos screen` | Displays the rfOS face. |
| `moire rfos type TEXT` | Sends text to the rfOS face. |
| `moire rfos live` | Hands keyboard and mouse input to the face. |
| `moire rfos off` | Returns the display to the console. |

The face parser and the TempleOS parser are separate. Do not assume every TempleOS subcommand is accepted by rfOS.

### rfOS face field commands

The field parser exposes the following operations:

| Command | Description |
|---|---|
| `field` | Opens or displays the field command interface. |
| `field new` | Creates a new field state. |
| `field peek ADDRESS [COUNT]` | Reads bytes from a field address and prints them in hexadecimal. Default count is 16. |
| `field cell N` | Displays the selected cell's stored values and readout. |
| `field poke ADDRESS BYTE...` | Writes one or more hexadecimal bytes beginning at ADDRESS. |
| `field step [N]` | Advances the field by N steps; defaults to one when no valid count is supplied. |
| `field save` | Saves field state. |
| `field moire` | Displays differences between the field readout and its immutable reference. |

**Warning:** `field poke` writes memory. Confirm the address and intended bytes before using it.

The field parser also has selection/opening behavior. Exact selection syntax depends on the surrounding face command and should be checked against the active build.

---

## 5. Display and navigation

| Command / key | Description |
|---|---|
| `view` | Switches to the next available picture. |
| `view console` | Displays the console. |
| `view templeos` | Displays the TempleOS face. |
| `view rfos` | Displays the rfOS face. |
| `view split` | Displays the split view. |
| `F12` | Cycles to the next picture. |
| `Shift+F12` | Moves one face inward. |
| `Ctrl+F12` | Enters the face currently shown, equivalent to clicking it. |
| Left mouse | Selects a face row; dragging selects text; double-click selects a word. |
| Right mouse | Copies a selection; double-click pastes. |
| Up / Down | Recalls previous and next commands. |
| PgUp / PgDn | Scrolls console history. |
| Backspace | At a row's start, moves back onto the preceding folded row. |

The display-selection commands do not necessarily advance guest execution. `screen` and `view` are display operations; face execution is controlled separately.

---

## 6. Disks and storage

### General disk operations

| Command | Description |
|---|---|
| `disk` | Lists detected storage devices and their firmware disk numbers. |
| `disk check N` | Writes a test pattern to the last sector of disk N, reads it back, compares it, and restores the original bytes. |
| `identity` | Displays the immutable volume identity as a single string. |
| `drop` | Lists files dropped onto the stick. |
| `drop NAME` | Displays or accesses the named dropped file. |
| `cat S` | Dumps sector S as hexadecimal bytes. |
| `exec S` | Loads and executes code beginning at sector S. |

The disk subsystem can serve storage through USB, EHCI, or SATA/AHCI paths depending on detected hardware and initialization.

Disk numbering is firmware-style numbering, beginning at `0x80`.

`disk check N` is a write operation even though it restores the previous contents. Do not interrupt it during the test.

### HDGL-SQL

The documented SQL interface is:

```text
sql open <secret>
sql put ...
sql get ...
sql del ...
sql begin
sql end
sql stat
sql close
sql <SQL statement>
```

Descriptions:

- `sql open <secret>` — opens the store using the supplied secret.
- `sql put` — writes a value or record.
- `sql get` — retrieves a value or record.
- `sql del` — deletes a value or record.
- `sql begin` — begins a transaction.
- `sql end` — ends the transaction.
- `sql stat` — reports store status.
- `sql close` — closes the store.
- `sql <SQL statement>` — passes a SQL statement to the store.

The exact argument grammar for `put`, `get`, and `del` belongs to the SQL module's own help and implementation. Do not assume conventional SQL syntax for these shorthand operations.

The runtime's fallback SQL loader has specific dependencies: the store module is loaded from sectors 2048 onward, and that loader path requires a legacy IDE/ATA channel. The payload storage path is separate.

---

## 7. Hardware

| Command | Description |
|---|---|
| `hw` | Displays the hardware census and Omega-related hardware state. |
| `hw claim kbd` | Claims keyboard access for the relevant hardware owner. |
| `hw release kbd` | Releases the keyboard claim. |
| `senses` | Lists available device senses. |
| `senses loop TEXT` | Runs the sense loop using the supplied words. |
| `senses say TEXT` | Sends the supplied words through the sense/say path. |
| `senses read` | Reads the stored sense frame from disk. |
| `picture [SECS]` | Draws the phyllotaxis spiral using the graphics hardware path. |
| `picture omega [SECS]` | Draws the live Omega field as a Spiral8-style picture. |
| `usb` | Displays USB device information. |
| `usb watch [SECONDS]` | Watches USB activity for the requested interval. |
| `usb ehci` | Uses the older EHCI path for the USB stick. |
| `usb uhci` | Uses the older UHCI path for keyboards and mice. |
| `usb net [IP [OURS]]` | Uses USB Ethernet/CDC networking, including MAC and ARP/frame handling. |
| `cores` | Displays core information and the multi-core Omega execution path. |
| `nic` | Displays router NIC information. |
| `uart` | Displays serial-port information. |
| `audio` | Inspects the soundcard and walks its HDA codec. |
| `vmx` | Displays VT-x availability on the CPU. |

Hardware commands are conditional on the detected device and build configuration. A command being accepted does not prove a compatible device is present.

---

## 8. Hatch and Overlord

### Overlord

| Command | Description |
|---|---|
| `overlord` | Opens the Overlord hatch. A local key closes it. |
| `overlord last` | Displays what the hatch was doing at the previous reset. |
| `overlord disk` | Displays or tests the disk path used by the hatch. |
| `overlord write` | Enables the hatch's memory and disk write path. |
| `overlord seal SECRET` | Restricts accepted frames to those sealed with the supplied secret. |

### Eye

| Command | Description |
|---|---|
| `eye open` | Opens the eye hatch. |
| `eye close` | Closes the eye hatch. |
| `eye show` | Displays eye hatch state. |

The Overlord and eye use separate EtherTypes and access paths. Do not treat them as aliases.

---

## 9. Radio and transport

### Wormhole

Enter the wormhole interface:

```text
wormhole
```

Inside the interface:

| Command | Description |
|---|---|
| `send NAME` | Sends the named rider or item to the Ark. |
| `fetch NAME` | Retrieves the named item from the Ark. |
| `fab WORDS` | Sends words through the fabric path. |
| `admin COMMAND` | Passes an administrative command to the fabric. |
| `fabric` | Displays or operates the fabric interface. |
| `quit` | Leaves the wormhole interface. |
| `exit` | Leaves the wormhole interface where accepted. |

The wormhole interface is interactive: after entering it, the next command is interpreted by the wormhole parser rather than the ordinary top-level shell.

### Wi-Fi

| Command | Description |
|---|---|
| `wifi` | Starts or configures the wireless adapter lending path. |
| `wifi wired` | Selects the wired networking path. |
| `wifi off` | Turns off the lending path. |
| `wifi hw` | Displays wireless hardware information. |
| `wifi help` | Displays the wireless guide. |
| `wifi help N` | Displays a particular guide section. |
| `wifi more` | Continues the guide. |

The Wi-Fi path lends a real adapter to a Linux face. It is not a general-purpose native Wi-Fi shell.

### RF modem

Top-level syntax:

```text
rf cal
rf send
rf get
rf loop
rf recv
rf carrier
rf noise
rf regs
```

| Command | Description |
|---|---|
| `rf cal` | Calibrates the ladder modem. |
| `rf send` | Transmits a modem frame. |
| `rf get` | Retrieves a frame. |
| `rf loop` | Runs a software loopback and checks the returned frame. |
| `rf recv` | Receives frames from the selected audio input. |
| `rf carrier` | Displays or selects the carrier mode. |
| `rf carrier tones` | Selects the tone carrier. |
| `rf carrier static` | Selects the static carrier. |
| `rf carrier waterfall` | Selects the waterfall display. |
| `rf noise` | Displays or configures the noise measurement path. |
| `rf regs` | Displays RF register/state information. |

The RF parser recognizes options including:

- `ac97`
- `44`
- `line`
- `mic`

The detailed option combinations depend on the operation:

- `rf cal [44] [ac97]`
- `rf send [N] [ac97] [44] [line] [mic]`
- `rf get [N]`
- `rf loop [N]`
- `rf recv [SECS] [ac97] [44] [mic]`

`N` is an operation-specific frame/count argument. `44` selects the 44.1 kHz rate path. `ac97` selects the AC'97 path. `line` and `mic` select input sources where supported.

Use `rf` without a recognized subcommand to display the RF help text.

### Say and hear

| Command | Description |
|---|---|
| `say TEXT` | Encodes and sends the supplied words through the available say transport. |
| `say key SECRET` | Sets the key used for sealed say frames. |
| `say loop TEXT` | Builds a say frame and tests it through the RF loopback/receive path. |
| `hear` | Listens for a frame. |
| `hear SECS` | Listens for the specified number of seconds. |
| `hear SECS mic` | Selects microphone input for the listening path. |

The `say` implementation is build-dependent. In the metal payload it sends; in the inner OS path it hands the data to the inner transport.

### Tunnel

| Command | Description |
|---|---|
| `tunnel` | Displays tunnel help. |
| `tunnel name NAME VALUE` | Publishes a name/value pair. |
| `tunnel loop URL` | Runs the tunnel loop against the supplied URL. |
| `tunnel serve [N]` | Serves the tunnel path for the requested interval/count. |
| `tunnel mic` | Uses the microphone transport path. |

`serve` and `mic` are metal-build paths. Availability depends on the build.

### Named addresses

| Address | Description |
|---|---|
| `zchg://NAME` | Resolves or requests a named peer through the tunnel/name path. |
| `hdgl://genome` | Requests the genome representation. |
| `hdgl://lattice` | Requests the lattice representation. |
| `hdgl://field` | Requests the field representation. |
| `hdgl://ring` | Requests the ring representation. |
| `hdgl://flash` | Requests the flash representation. |
| `hdgl://omega` | Requests the Omega representation. |

These are protocol/address inputs, not ordinary shell commands.

### Boot bridge

```text
boot [N]
```

Uses the phi-bridge and chainloads drive N. The runtime path defaults to drive `0x81` when the argument is absent or zero.

---

## 10. Games

| Command | Description |
|---|---|
| `games` | Displays the game list. |
| `game` | Alias for `games`. |
| `games nik` | Starts Ninja Nik. |
| `games nik NAME1 NAME2` | Starts Ninja Nik with fighter names. |

### Ninja Nik controls

| Action | Left fighter | Right fighter |
|---|---|---|
| Guard | `A`, `F` | `J`, `;` |
| March | `S` | `L` |
| Punch | `Q`, `R` | `U`, `P` |
| Kick | `Z`, `V` | `N`, `/` |
| Clinch | `D` | `K` |

Additional controls:

- `M` — sound.
- `Space` — restart.
- `Esc` — exit.

Pumping the guard blocks punches. Marching checks kicks. In a clinch, pumping both arms pushes the opponent down.

---

## 11. Host-side tools — not rfOS commands

The following are host tools or build/deployment operations. They are not commands entered at the rfOS console:

- `make`
- `tools/road/install-stick.sh`
- Burn-Stick utilities
- `rfos-self`
- `rfos-self.exe`
- Firmware helper scripts under `tools/fw/`
- Adapter-pack scripts

Run these in their documented host environment, not inside the rfOS prompt.

Their command-line arguments and dependencies belong in the host tools section of `FIELD-MANUAL.md`.

---

## 12. Build conditions and limitations

The command surface changes with build configuration.

Relevant compile-time conditions include:

- `HDGL_METAL`
- `NO_OVERLORD`
- `HDGL_INNER`
- `RFOS_FIRMWARE`
- `RFOS_UEFI`
- `STRAND_MASK`

Examples:

- `NO_OVERLORD` excludes the hatch strand.
- `STRAND_MASK` controls which strands are carried by a target.
- `HDGL_INNER` builds the inner OS path used from within TempleOS.
- RF send/receive and tunnel service paths have metal-build conditions.
- The firmware entry path changes under `RFOS_FIRMWARE`.
- UEFI screen behavior is conditional on `RFOS_UEFI`.

A command reference for a release must identify the actual flags used to build that release.

## 13. Verification notes

This reference is based on the current `gate9s-c` source and payload help tree.

It does not claim that every command has been exercised on physical hardware.

Before treating a command as fully verified, record:

1. The exact release artifact.
2. The build flags.
3. The execution environment.
4. The command and arguments.
5. The expected result.
6. The observed result.
7. Any hardware or storage prerequisites.

Commands that can write memory, disk, or execute code must be tested with particular care.

## 14. Source locations

| Source | Responsibility |
|---|---|
| `boot/runtime64.asm` | Runtime shell, direct handlers, boot and security commands |
| `phyllotaxis/omega.asm` | Payload dispatcher and help tree |
| `phyllotaxis/manifold/face_firmware.asm` | TempleOS face parser and virtual firmware |
| `phyllotaxis/manifold/face_rfos.asm` | rfOS face parser |
| `phyllotaxis/manifold/face_field.asm` | Field command parser |
| `phyllotaxis/manifold/face_disk.asm` | Face disk and trace commands |
| `phyllotaxis/manifold/face_ckpt.asm` | Checkpoint keeping and resume |
| `phyllotaxis/strands/rf_shell.asm` | RF modem parser |
| `phyllotaxis/strands/say.asm` | Say transport |
| `phyllotaxis/strands/tunnel.asm` | Tunnel and named address parser |
| `phyllotaxis/strands/lend.asm` | Wi-Fi adapter lending |
| `phyllotaxis/strands/senses.asm` | Senses parser |
| `phyllotaxis/strands/picture.asm` | Picture and live Omega display |
| `phyllotaxis/strands/storage.asm` | Disk storage transport |

## 15. Remaining audit work

This reference should be expanded only where source inspection establishes additional command syntax.

Remaining areas requiring a full parser-by-parser audit include:

- Overlord nested commands and close behavior.
- Eye command implementation.
- Full SQL argument grammar.
- Exact `field` selection and persistence syntax.
- Complete `rf cal`, `rf send`, and `rf recv` option behavior.
- Complete wormhole administrative grammar.
- Complete world/Ark command behavior.
- All conditional build variants.
- Historical availability in earlier releases.

Do not infer command behavior from help text alone.
