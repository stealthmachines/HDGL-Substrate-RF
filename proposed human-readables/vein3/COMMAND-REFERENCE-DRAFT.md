# Command reference — gate9s-c source and help surface

**Primary source:** `phyllotaxis/omega.asm` (command strings, `sub_help`, `sub_dispatch`); runtime shell: `boot/runtime64.asm`; module handlers are noted per group. This is a source-derived reference, not a claim that every command succeeds on all hardware/builds.

| Command / form | What the source/help says it does | Source path / qualification |
|---|---|---|
| `help [branch]` | Prints top-level help or one branch: faces, disks, hardware, hatch, lattice, radio, keys, console, games, screen, moire. | `omega.asm: sub_help`, literal help table. |
| `history`, arrows, PgUp/PgDn | Command history, recall and scrollback. | Runtime shell and help text. |
| `view [console\|templeos\|rfos\|split]` | Selects displayed picture; no argument cycles. | Runtime screen path; face help. |
| `moire templeos [N]` | Runs a kept TempleOS face for rounds. | `face_step.asm` and face handlers; VT-x may be selected when available. |
| `moire templeos new` | Starts a fresh TempleOS face. | Face handler. |
| `moire templeos boot` | Starts TempleOS from its own C:, not the CD/ISO. | Face disk and TempleOS face path. |
| `moire templeos gateless` | Uses rfOS's own stepper, no VT-x required. | Face stepper path; slower than VT-x. |
| `moire templeos both` / `self` | Gateless face plus gate over ISO bytes (`both`) or live memory (`self`). | `face_holyc.asm` / stepper integration. |
| `moire templeos let` | Treats the ISO as gate words; no TempleOS OS runs. | Help text; distinct from booting TempleOS. |
| `moire templeos iso <name> self` | Selects an ISO from rider list for self mode. | Help text; verify rider availability. |
| `moire templeos type <text>` | Types text into TempleOS then runs 600 rounds. | Literal help text. |
| `moire templeos screen` / `live` / `off` | Screen/status; hand keyboard/mouse to face; return full screen to console. | Face handler and input path. Scroll Lock returns from live mode per root docs. |
| `moire templeos save` / `restore` | Saves/restores session to/from stick. | Help text; storage prerequisites apply. |
| `moire templeos disk [check\|trace [clear]\|last\|box\|reset]` | C: state, checks, trace/box, reset. | `face_disk.asm`; reset changes state. |
| `moire templeos inner <cmd>` | Runs substrate command inside TempleOS ring 0; SQL can be handed to outside store. | `omega.asm` inner dispatcher; `HDGL_INNER` build only. |
| `moire rfos [N]` / `new` / `image` | Runs mutable rfOS face; new starts fresh; image copies first 1 MiB boot image to its C: then boots. | `face_rfos.asm`; requires store. |
| `moire rfos screen\|type\|live\|off` | TempleOS-like screen/input controls for rfOS face. | Help text and rfOS face handler. |
| `moire rfos field ...` | Opens/peeks/reads/writes/steps/saves the analog-field representation of rfOS memory. | `face_field.asm`; operations include `peek`, `cells`, `poke`, `step`, `moire`, `save`. |
| `world` | Place/face interface; help lists `n s e w look map get inv talk`. | `world.asm`, `world_ark.asm`; world data build target. |
| `c64`, `alpine` | Enter those faces. | Face dialect files; build/runtime availability differs. |
| `disk [check N]` | Storage transform/census across disks. | Storage layer; device-dependent. |
| `sql open <secret>` | Opens HDGL-SQL store; SQL mutations/query operations follow. | `strands/store/hdgl_store.asm`, `hdgl_sql.asm`. |
| `sql put|get|del|begin|end|stat|close|<SQL>` | Store operations and SQL statements. | Help text; mutation commands alter persistent state. |
| `identity` | Immutable volume identity as an `hdgl://omega` string. | Help text / identity handler. |
| `drop [name]` | Lists, shows, and accesses files/riders dropped onto stick. | `strands/drop.asm`; build/release rider layout. |
| `ls`, `sectors` | Disk layout. | Advertised; exact handler behavior must be checked before relying on it. |
| `cat S` | Hex-dumps sector S. | Advertised as display/read. |
| `exec S` | Loads and executes sector S. | Advertised; treat as arbitrary code execution. |
| `hw [claim\|release kbd]` | Hardware census, Omega, claims; keyboard claim/release. | `basin/hw_gate.asm` and dispatch. |
| `info`, `dna` | CPU/memory/PCI/mode; hardware genome. | Hardware handlers. |
| `usb [watch]`, `usb ehci`, `usb uhci`, `usb net [ip [ours]]` | USB devices/controllers; CDC-class USB Ethernet path. | `basin/usb_*.asm`; hardware dependent. |
| `cores` | Wakes/advances additional cores through shared Omega. | Core module; QEMU evidence is separate from hardware. |
| `nic`, `uart`, `audio`, `vmx` | NIC, serial, HDA codec, VT-x inspection. | Hardware handlers; device/cpu dependent. |
| `picture [secs]`, `picture omega [secs]` | Draws phyllotaxis spiral / live Omega field on display card. | `strands/picture.asm`; no general GPU driver claim. |
| `senses [loop\|say\|read]` | Device sensing and frame path. | `strands/senses.asm`. |
| `overlord` | Opens hatch; local key closes. | `strands/overlord.asm`; RTL8168-specific. |
| `overlord write` | Enables remote writes. | Destructive authority widening; local keyboard action. |
| `overlord last` | Prior boot hatch log. | Overlord RAM log. |
| `overlord disk` | Tests hatch BIOS disk path with read/write/read comparison. | Writes same data back to LBA 0–7; do not treat as read-only. |
| `overlord seal <secret>` / `seal off` | Seal/unseal frame acceptance. | Per-boot state per source comments. |
| `eye open\|close\|show` | Controls eye hatch. | Separate EtherType path, local keyboard authority. |
| `omega [N]`, `tick`, `dn`, `aphase`, `ps`, `uptime`, `wave`, `phi` | Lattice/transform diagnostics. | Help text; individual routines in `omega.asm`. |
| `strand N`, `glyph N S`, `tree`, `b4096 N`, `xform N` | Strand/glyph/tree/base-4096/transform diagnostics. | Help text. |
| `ring`, `f4096`, `field`, `lattice`, `flash`, `substrate` | Layer checks; `substrate` runs all layer checks. | Layer handlers. |
| `genome [h\|hw]` | L5 basin settled / GENOME64. | Help text; verify exact variant. |
| `wormhole` | Opens online Ark terminal; `quit` exits. | Optional module loaded from disk on first use; requires built module and network. |
| `wifi [wired\|off\|hw]` | Lends adapter to Linux face; help guide via `wifi help [N]`, `wifi more`. | Optional `lend` module; adapter/driver-dependent. |
| `rf cal\|send\|get\|loop\|regs` | Ladder modem operations. | `strands/rf_shell.asm`; audio hardware required for send/receive. |
| `say <words>`, `say key <secret>`, `say loop <words>`, `hear [secs] [mic]` | Sealed sound/cable message operations. | Audio/say paths; codec/mic dependent. |
| `tunnel serve [n]\|name <name> <value>\|mic\|loop <url>` | Tunnel operations. | `strands/tunnel.asm`; external peer/path prerequisites. |
| `zchg://...`, `hdgl://...` | Peer/world query syntax. | `sub_dispatch` routes these to peer request handler. |
| `boot [N]` | Phi-bridge then chainload drive N. | Advertised; boot-device-specific. |
| `seal <msg>`, `unseal <hex>`, `attest`, `cap <name>`, `advance` | Seal/open, PCR chain, capability and ratchet. | Runtime security handlers; don't infer a full external trust model from command names. |
| `reboot`, `halt`, `cls` | Reboot, halt, clear screen. | Runtime shell. |
| `games nik [name1 [name2]]` / `game` | Ninja Nik two-player game; controls are in help. | `manifold/game_nik.asm`; build included in payload. |

## Dispatcher cautions

1. Top-level help is a literal table, not a runtime inventory of successful features.
2. The payload dispatcher routes selected commands to module handlers; optional strands can be omitted by `STRAND_MASK`.
3. Runtime64 has its own handlers before delegating to the payload. A command may therefore be handled by the runtime or payload depending on spelling.
4. Some help lines are broader than the directly visible handler. Record unresolved details rather than guessing.
5. `exec S`, `overlord write`, `overlord disk`, SQL mutation, field `poke`, and disk reset are not harmless inspection commands.
