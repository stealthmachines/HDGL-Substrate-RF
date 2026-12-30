# Command history by version

## Method

This table assigns command families to the earliest version explicitly described in `docs/VERSIONS.md` or in the current source/help. “First recorded” is not necessarily the first time the code existed. Some intermediate gates were not public branches; their entries survive only in later history or bundles.

## Command family timeline

| Version | Command family / change | Evidence and notes |
|---|---|---|
| Gate 1 | Runtime shell and lattice diagnostics | Initial Router64-RF prompt and substrate command surface. Current runtime dispatcher shows direct lattice/runtime handlers; do not project every current command back to Gate 1. |
| Gate 3 | Audio transport commands | Soundcard transport and calibration ladder. |
| Gate 4 | RF modem and SQL store | Octave-ladder modem and HDGL-SQL introduced. |
| Gate 5 | Real capture / cable receive | `rf recv` path validated using actual ADC capture; two-QEMU audio cable test recorded. |
| gate6a | TempleOS face command | Initial `temple [drive]` handoff evolved into the later `moire templeos` face command family. |
| gate6b | Overlord hatch | Ethernet hatch and remote shell. |
| gate6w | Sealed say frame | `say` reliability work, compact sealed frame and Hamming correction. |
| gate6x | Carrier waterfall and tunnel | `zchg://` and `hdgl://` name paths. |
| gate7a | TempleOS live keyboard/mouse | `moire templeos live`; Scroll Lock returns control. |
| gate7d | SQL on any boot disk | Store access on USB stick/AHCI through firmware disk service. |
| gate7k | Hardware census | `hw` and shared hardware-gate model. |
| gate7o (not a public branch) | TempleOS C: persistence | Private mutable face disk; later public sequence records gate8b onward. |
| gate8e | Disk trace | `moire templeos disk trace [clear]`. |
| gate8f | Session save/restore | `moire templeos save` / `restore`; persistent face session. |
| gate8j | Overlord log | `overlord last` exposes retained hatch log. |
| gate8l | Help tree and screen navigation | `help <branch>`, `view`, F12 face pictures. |
| gate8n | C: block-store root; Ninja Nik | Face C: rooted in block store; game command family. |
| gate8o | rfOS face | `moire rfos` and mutable rfOS face. |
| gate8q | rfOS face field persistence | rfOS face field saved under block-store root. |
| gate8w–8z | Nested face screen navigation and senses | F12/Shift+F12 and `senses` introduced in this period. |
| gate9e | HolyC | `moire templeos holyc` lowers and runs HolyC through the lattice gate. |
| gate9f | Remote HolyC opcodes / telnet | Remote opcode and execution path; not all wire opcodes are shell commands. |
| gate9g–9h | TempleOS Print compatibility | Format parsing and F64 support. |
| gate9i | Visitor separation | End-to-end telnet loop and visitor isolation. |
| gate9k–9m | let/both/self | Distinct TempleOS face execution modes. |
| gate9q / rfnet | Wi-Fi and wormhole | Wireless adapter lent to Linux face; wormhole terminal over network. |
| gate9r-m | Multi-core and Omega picture | `cores`; `picture omega [secs]`. |
| gate9r-p | Older USB controller paths | `usb ehci`, `usb uhci`; Wi-Fi adapter pack work. |
| Dec 28 fw0 | Firmware ROM | Firmware launch path; not a prompt command family itself. |
| Dec 29 | Checkpoint/fabric and UEFI | Transferable checkpoints and UEFI door; release integration. |

## Commands with known semantic distinctions

### TempleOS face modes

- `moire templeos` uses VT-x when available in the normal image path.
- `moire templeos gateless` uses rfOS's software stepper.
- `moire templeos both` runs gateless with the gate on the ISO bytes.
- `moire templeos self` runs gateless with the gate on live TempleOS memory.
- `moire templeos let` uses ISO bytes as gate input without running the OS.

The `both` and `self` forms are not cosmetic variants. Their input source and execution behavior differ.

### Persistence commands

- `save`/`restore` are session persistence.
- `keep on/off/resume/step` control automatic checkpointing.
- `disk reset/check/trace` operate on the mutable face C: and its trace.
- The face's C: disk is not the same object as the outer host boot disk.

### Hardware and network commands

- `hw` is a census/claims view; `info` and `dna` are separate information paths.
- `wifi` lends an adapter to a Linux face; it is not simply a generic host Wi-Fi connection manager.
- `wormhole` is an online Ark terminal; Overlord is a raw Ethernet hatch.
- `rf` operates the modem path; `say`/`hear` is a separate sealed word-frame path.

## Version-sensitive cautions

- `keep` commands are later than the first `gate9r-z` release.
- The first `gate9r-z` Analog QEMU rider was published before a PIT channel-0 initialization fix. The branch tip later includes the fix; the early artifact did not.
- A help string can advertise a command before its underlying path is fully tested on physical hardware.
- Current `gate9s-c` help is not a valid command reference for every earlier gate.
