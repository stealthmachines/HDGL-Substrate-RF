# Command reference — `gate9s-c`

## Dispatch model

There are two dispatch layers:

1. `boot/runtime64.asm` tries built-in runtime handlers first.
2. If no runtime handler accepts the line, the runtime calls `sub_dispatch` in `phyllotaxis/omega.asm`.

The payload's `help` tree is the canonical user-facing branch index. A command may be present in source but conditional on build flags or unavailable because its hardware/module prerequisite is absent.

## Top-level help branches

Type `help` for the branch list, or `help <branch>` for one branch.

| Branch | Contents |
|---|---|
| `faces` | TempleOS, rfOS, C64, Alpine, world, face status |
| `moire` | Face execution modes and save/restore |
| `screen` | View selection, F12 navigation, mouse selection/copy/paste |
| `disks` | Disk, SQL, identity, drop, sector read/execute |
| `hardware` | Census, senses, picture, USB, cores, CPU/memory/PCI, NIC, UART, audio, VT-x |
| `hatch` | Overlord and eye |
| `lattice` | Omega, tick, diagnostics, graph transforms, layer checks |
| `radio` | Wormhole, Wi-Fi, RF, say/hear, tunnel, URI names, boot bridge |
| `keys` | Seal/unseal, attest, capability, ratchet |
| `console` | Reboot, halt, clear, history and navigation keys |
| `games` | Ninja Nik |

## Faces

### TempleOS

| Command | Meaning |
|---|---|
| `moire templeos [N]` | Run the kept TempleOS face; optional N bounds rounds/ticks. |
| `moire templeos new` | Start a fresh face. |
| `moire templeos boot` | Start a fresh face from its own C: disk rather than the CD/ISO path. |
| `moire templeos isos` | Print the stick's ISO index. |
| `moire templeos iso <name>` | Select a named ISO from the index for a fresh face. |
| `moire templeos iso1` / `iso2` | Select the first or second ISO slot for a fresh face. |
| `moire templeos gateless` | Start a fresh face stepped by rfOS, without VT-x. |
| `moire templeos both` | Gateless face with the lattice gate beside it on the ISO bytes. |
| `moire templeos self` | Gateless face with gate input from TempleOS live memory. |
| `moire templeos iso <name> self` | Named ISO in self mode. |
| `moire templeos let` | Treat ISO bytes as gate input; no guest OS runs. |
| `moire templeos type <text>` | Queue guest keystrokes and run 600 rounds. |
| `moire templeos inner <command>` | Run a command in the inner rfOS hosted inside TempleOS. |
| `moire templeos disk ...` | Enter the face C: disk command family. |
| `moire templeos keep ...` | Automatic checkpoint controls. |
| `moire templeos save` / `restore` | Save or restore the face session. |
| `moire templeos screen` | Show the guest screen/status without advancing it. |
| `moire templeos live` | Route keyboard/mouse to the guest; Scroll Lock returns. |
| `moire templeos off` | Return the display to the rfOS console. |

Execution modes are distinct. `both`, `self`, `gateless`, `holyc`, and `let` must not be treated as aliases.

### TempleOS C: disk and checkpoints

The parser dispatches `disk` to the face disk module and `keep` to the checkpoint module.

Advertised disk forms include:
- `moire templeos disk`
- `moire templeos disk check`
- `moire templeos disk trace`
- `moire templeos disk trace clear`
- `moire templeos disk last`
- `moire templeos disk box`
- `moire templeos disk reset`

`disk reset` is destructive to the mutable face C:.

Checkpoint help/source describes:
- `moire templeos keep on`
- `moire templeos keep off`
- `moire templeos keep resume`
- `moire templeos keep step <N>` / `steps <N>`

The checkpoint module's source describes a one-minute cadence and a step limit. The exact subcommand implementation should be consulted in the matching source snapshot before relying on details not printed by the top-level help.

### rfOS face

| Command | Meaning |
|---|---|
| `moire rfos [N]` | Run the kept rfOS face for N rounds; create/open according to face state. |
| `moire rfos new` | Reboot the mutable rfOS face while keeping its C: disk. |
| `moire rfos image` | Copy the current boot image to the rfOS face's C: and reboot it. |
| `moire rfos screen` | Show its screen. |
| `moire rfos type <text>` | Type into it. |
| `moire rfos live` | Route live keyboard/mouse input. |
| `moire rfos off` | Return to the outer console. |
| `moire rfos field ...` | Enter the rfOS face field command family. |

### Other faces

- `c64` — enter the C64 dialect face; `exit` leaves it.
- `alpine` — enter the Alpine dialect face; `exit` leaves it.
- `face` — report face state.
- `face settle` — settle active faces to the next UNLOCK→LOCK edge.
- `world` — enter the world environment.

### World / Ark

The top-level help confirms movement/look/map/get/inventory/talk. The world command source should be used for exact room-specific behavior. Advertised forms include:
`n`, `s`, `e`, `w`, `u`, `d`, `look`, `map`, `get`, `inv`, `talk <words>`, `help`, `quit`.

The Ark has its own contextual command set in the world implementation. Do not assume every Ark action is available from every room.

## Screen and input

- `view` — advance to the next picture.
- `view console`
- `view templeos`
- `view rfos`
- `view split`
- F12 — next picture.
- Shift+F12 — one face inward.
- Ctrl+F12 — enter the face shown (like a click).
- Mouse left — enter a face; drag to select; double-left selects a word.
- Mouse right — copy; right-click twice pastes.
- Up/Down — command history.
- PgUp/PgDn — scrollback.
- Backspace at the start of a row — join a folded line with the previous row.
- Scroll Lock — return from TempleOS live input.

The help text also lists `claude tasks` as a picture source in this branch. Treat this as a literal command advertised by the current help string; its exact integration is build/context dependent and should be verified before assuming a separate service is running.

## Disks and storage

- `disk` — list disks and storage-transform information.
- `disk check N` — disk check path.
- `sql open <secret>`
- `sql put`
- `sql get`
- `sql del`
- `sql begin`
- `sql end`
- `sql stat`
- `sql close`
- `sql <SQL>` — pass a SQL statement to the store module.
- `identity` — immutable volume identity string used by `hdgl://omega`.
- `drop` — list dropped files.
- `drop <name>` — show a named dropped file.
- `ls` / `sectors` — advertised as disk layout.
- `cat S` — hex dump sector S.
- `exec S` — load and execute sector S. This is arbitrary code execution.

Runtime caveat: `boot/runtime64.asm` contains direct handlers for `ls`, `sectors`, and `strand` that are explicitly described in source comments as stubs/placeholders. Do not rely on those runtime handlers to provide the complete views suggested by their names. The payload may supply other paths depending on dispatch/build.

SQL caveat: the runtime loader path looks for the store module in sectors 2048+ and checks for a legacy IDE/ATA channel in that path. This is distinct from the payload's storage backend and later AHCI/storage-transform work. The exact available SQL backend depends on image and disk.

## Hardware

- `hw` — hardware census, Omega, claims.
- `hw claim kbd`
- `hw release kbd`
- `senses`
- `senses loop`
- `senses say`
- `senses read`
- `picture [secs]`
- `picture omega [secs]`
- `usb`
- `usb watch [s]`
- `usb ehci`
- `usb uhci`
- `usb net [ip [ours]]`
- `cores`
- `info`
- `dna`
- `nic`
- `uart`
- `audio`
- `vmx`

The help text is the syntax index; detailed semantics depend on the relevant module and hardware. `usb ehci` and `usb uhci` are explicitly older-controller paths. The current firmware ROM's PCI placement does not imply that every USB controller generation is supported on every board.

## Hatch and remote access

### Overlord

The top-level help advertises:
- `overlord`
- `overlord last`
- `overlord disk`
- `overlord write`
- `overlord seal <secret>`

The Overlord source describes a raw Ethernet hatch using EtherType `0x88B5`, with an RTL8168-specific controller path. The interactive hatch closes on a local key. `overlord write` grants the cable write authority over memory/disk. `overlord seal <secret>` requires accepted frames to match the configured secret.

The source history also describes boot/close/off parser paths, but these are not in the current top-level help list. Do not treat undocumented forms as stable user-facing commands without checking the exact source version.

### Eye

- `eye open`
- `eye close`
- `eye show`

The eye uses EtherType `0x88B6`, separate from Overlord.

### Wormhole

`wormhole` enters the online Ark terminal. Inside:
- `quit`
- `send <name>`
- `fetch <name>`

The current help text advertises these rider-transfer operations. The source also has fabric messaging/admin paths; their exact accepted forms should be taken from the matching tunnel source and not inferred from the high-level help.

### Wi-Fi

- `wifi`
- `wifi wired`
- `wifi off`
- `wifi hw`
- `wifi help`
- `wifi help <N>`
- `wifi more`

The wireless module lends an adapter to a Linux face. `wifi hw` is a hardware/driver knowledge path; it does not mean the adapter was successfully brought up.

## Radio and names

### RF modem

Top-level help: `rf cal`, `rf send`, `rf get`, `rf loop`, `rf regs`; use `rf help` for the module's compact usage.

The module parser documents forms including:
- `rf cal [44] [ac97]`
- `rf send [N] [ac97] [44] [line] [mic]`
- `rf get [N]`
- `rf loop [N]`
- `rf recv [secs] [ac97] [44] [mic]`
- `rf carrier [tones|waterfall|static]`
- `rf noise [rms]`
- `rf regs`

### Say / hear

- `say <words>`
- `say key <secret>`
- `say loop <words>`
- `hear [secs] [mic]`

### Tunnel and names

- `tunnel serve [N]`
- `tunnel name <name> <value>`
- `tunnel mic`
- `tunnel loop <url>`
- `zchg://<name>`
- `hdgl://genome`
- `hdgl://lattice`
- `hdgl://field`
- `hdgl://ring`
- `hdgl://flash`
- `hdgl://omega`

### Boot bridge

- `boot [N]` — phi-bridge then chainload drive N. Runtime help gives default drive `0x81`.

## Lattice and substrate

- `omega [N]`
- `tick`
- `dn`
- `aphase`
- `ps`
- `uptime`
- `wave`
- `phi`
- `strand N`
- `glyph N S`
- `tree`
- `b4096 N`
- `xform N`
- `ring`
- `f4096`
- `field`
- `lattice`
- `flash`
- `genome [h|hw]`
- `substrate`
- `reset`

`reset` reruns the boot sequence / rebuilds the graph state; it is not the same as a physical power cycle. `glyph N S` changes a node state; use only values accepted by the exact runtime/payload build. Runtime source bounds the direct handler's node/state fields.

## Keys

- `seal <msg>`
- `unseal <hex>`
- `attest`
- `cap <name>`
- `advance`

These are cryptographic/ratchet operations. Do not assume a sealed payload is interchangeable with a plain text command.

## Games

- `games` or `game` — list games.
- `games nik [name1 [name2]]` — Ninja Nik.

Controls in the help text:
- Left: guard A/F, march S, punch Q/R, kick Z/V, clinch D.
- Right: guard J/;, march L, punch U/P, kick N//, clinch K.
- M toggles sound; Space starts another match; Esc exits.

## Runtime direct handler list

The runtime's direct dispatch includes:
`omega`, `tick`, `dn`, `aphase`, `ps`, `uptime`, `wave`, `info`, `phi`, `ls`, `cat`, `exec`, `reset`, `help`, `strand`, `glyph`, `sectors`, `dna`, `tree`, `b4096`, `xform`, `nic`, `uart`, `boot`, `advance`, `attest`, `cap`, `seal`, `unseal`, `sql`, `reboot`, `halt`, `cls`, `history`.

This is not identical to the payload's help tree. Runtime direct handlers may take precedence over payload dispatch.

## Host-side tools are not rfOS commands

Build/install/host tools such as `make`, `make rom`, `make rider`, `tools/fw/*.py`, `tools/road/install-stick.sh`, Burn-Stick, `rfos-self`, and Windows launchers are host-side programs. They are documented separately from commands typed at `Router64-RF>`.
