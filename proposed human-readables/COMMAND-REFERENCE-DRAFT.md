# Command reference — proposed source audit method

**Status: PROPOSED / NONCANONICAL. Not a command list and not an operator cheat sheet.**

## Source locations identified during the audit

The command surface is distributed across layers. Relevant checked paths include:

- `boot/runtime64.asm` — direct runtime command handling.
- `phyllotaxis/omega.asm` — payload dispatcher and payload help text.
- `phyllotaxis/manifold/face_firmware.asm` — TempleOS face firmware path.
- `phyllotaxis/manifold/face_step.asm` — TempleOS face execution-mode selection and dispatch.
- `phyllotaxis/manifold/face_holyc.asm` — HolyC path.
- `phyllotaxis/manifold/face_rfos.asm` — rfOS face path.
- `phyllotaxis/manifold/face_field.asm` — face field path.
- `phyllotaxis/manifold/face_ckpt.asm` — face checkpoint path.
- `phyllotaxis/manifold/face_disk.asm` — face disk path.
- `phyllotaxis/strands/rf_shell.asm` — RF modem shell.
- `phyllotaxis/strands/say.asm` — say/hear path.
- `phyllotaxis/strands/tunnel.asm` — tunnel path.
- `phyllotaxis/strands/lend.asm` — wireless lending path.
- `phyllotaxis/strands/overlord.asm` — Overlord hatch path.
- `phyllotaxis/strands/drop.asm`, `senses.asm`, and `picture.asm` — corresponding strand paths.

The exact parser and handler for each token must be confirmed before writing a command entry.

## Required fields for every command

| Field | Required content |
|---|---|
| Token | Exact accepted command spelling. |
| Arguments | Exact parser grammar and bounds. |
| Layer | Runtime, payload, face, strand, or host tooling. |
| Handler | Exact source handler. |
| Build guards | Conditions that include/exclude it. |
| Side effects | Disk, memory, device, network, or execution effects. |
| Help | Whether help advertises it. |
| Tests | Exact test and environment, if any. |
| Caveats | Stub, fallback, unavailable mode, or untested behavior. |

Keep host-side build/install commands separate from commands typed at the rfOS prompt.

## Safety-critical distinction

Do not collapse read/display operations and execute/load operations into one description. For example, the saved audit notes distinguish `cat S` from `exec S`; re-check their exact implementation and side effects in the pinned runtime before publishing that distinction as canonical.

## Missing committed document

At the pinned revision, retrieval of `docs/COMMANDS.md` returned not found. This draft does not claim that such a file is committed. Rebuild the command reference from source before creating or promoting one.
