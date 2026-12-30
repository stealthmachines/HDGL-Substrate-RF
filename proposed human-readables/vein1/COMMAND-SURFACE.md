# Command surface — source authority and limits

## Authoritative source locations

The current command surface is distributed across multiple dispatch layers:

| Source path | Authority |
|---|---|
| `boot/runtime64.asm` | Direct 64-bit runtime command recognition and handlers. |
| `phyllotaxis/omega.asm` | Substrate payload dispatcher and payload help text. |
| `phyllotaxis/manifold/face_firmware.asm` | TempleOS face command parsing and guest firmware path. |
| `phyllotaxis/manifold/face_step.asm` | TempleOS face execution-mode selection and dispatch. |
| `phyllotaxis/manifold/face_holyc.asm` | HolyC lowering/execution path. |
| `phyllotaxis/manifold/face_rfos.asm` | rfOS face path. |
| `phyllotaxis/manifold/face_field.asm` | Face field command path. |
| `phyllotaxis/manifold/face_ckpt.asm` | Face checkpoint path. |
| `phyllotaxis/manifold/face_disk.asm` | Face disk path. |
| `phyllotaxis/strands/rf_shell.asm` | RF modem command parser. |
| `phyllotaxis/strands/say.asm` | Say/hear path. |
| `phyllotaxis/strands/tunnel.asm` | Tunnel command path. |
| `phyllotaxis/strands/lend.asm` | Wireless lending path. |
| `phyllotaxis/strands/overlord.asm` | Overlord hatch command path. |
| `phyllotaxis/strands/drop.asm` | Drop commands. |
| `phyllotaxis/strands/senses.asm` | Senses commands. |
| `phyllotaxis/strands/picture.asm` | Picture commands. |

## Dispatch rule

The runtime shell reads a line and tries its own handlers. If a runtime handler does not accept the line, the runtime can delegate to the payload dispatcher in `phyllotaxis/omega.asm`.

The payload help text and the runtime dispatcher are distinct authorities. A help entry is not proof of a complete runtime handler. A runtime-recognized word is not proof that the advertised operation is implemented fully.

Build conditions matter. The source documentation identifies conditions including `HDGL_METAL`, `NO_OVERLORD`, and `HDGL_INNER`; firmware paths also distinguish `RFOS_FIRMWARE` and `RFOS_UEFI`.

## Known runtime caveats recorded in the saved source-audit draft

The saved command-reference draft identifies `ls`, `sectors`, and `strand` as recognized by the runtime but served by placeholder handlers in that runtime path. This must be rechecked directly against `boot/runtime64.asm` at the pinned commit before publishing it as a final command-by-command reference.

The same draft distinguishes `cat S` (sector read/display) from `exec S` (load and execute sector code). That distinction is safety-critical and must be preserved when the command reference is rebuilt from source.

## Why this is not a full command list

A complete command inventory requires parsing every relevant source handler and build condition at the pinned revision. This document intentionally does not reproduce a large command tree from an uncommitted draft. It records the authoritative source locations and the dispatch rules without pretending that an uncommitted draft is canonical.

## Required command-reference method

For every command entry, record:

1. Exact token and accepted arguments from parser source.
2. Which layer recognizes it.
3. Which handler executes it.
4. Any build guards.
5. Side effects, including disk, memory, device, network, and execution effects.
6. Whether it is help-advertised.
7. Test evidence and exact environment.
8. Known stub, fallback, or conditional behavior.

Keep host-side build/install commands separate from commands typed at the rfOS prompt.
