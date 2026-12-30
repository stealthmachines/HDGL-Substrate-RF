# Source register and audit map

## Current source baseline

The command and architecture audit uses the `gate9s-c` source baseline.

## Core source files

| Path | Role |
|---|---|
| `boot/runtime64.asm` | 64-bit runtime shell, input/display, direct command dispatcher, sector operations, SQL loader path |
| `boot/rfos_rom.asm` | Firmware ROM reset-vector path and hardware setup |
| `phyllotaxis/omega.asm` | Payload header, `sub_dispatch`, help tree, substrate initialization |
| `phyllotaxis/manifold/face_firmware.asm` | TempleOS face parser and guest firmware environment |
| `phyllotaxis/manifold/face_step.asm` | Face mode selection and stepping |
| `phyllotaxis/manifold/face_rfos.asm` | rfOS face parser |
| `phyllotaxis/manifold/face_ckpt.asm` | Automatic face checkpoint implementation |
| `phyllotaxis/manifold/face_disk.asm` | Face C: disk and trace commands |
| `phyllotaxis/manifold/face_field.asm` | Face field operations |
| `phyllotaxis/manifold/world.asm` | World command environment |
| `phyllotaxis/manifold/world_ark.asm` | Ark/world interactions |
| `phyllotaxis/strands/rf_shell.asm` | RF command parser |
| `phyllotaxis/strands/say.asm` | Say/hear command parser |
| `phyllotaxis/strands/tunnel.asm` | Tunnel/name/wormhole parser |
| `phyllotaxis/strands/lend.asm` | Wireless adapter lending |
| `phyllotaxis/strands/overlord.asm` | Overlord hatch implementation |
| `phyllotaxis/strands/drop.asm` | Drop/file intake |
| `phyllotaxis/strands/senses.asm` | Device sense operations |
| `phyllotaxis/strands/picture.asm` | Picture/visualization operations |
| `phyllotaxis/strands/storage.asm` | Storage transforms and device access |

## Existing canonical documentation

| Path | Purpose | Audit note |
|---|---|---|
| `docs/VERSIONS.md` | Historical gate chronology | Retain gaps and unpublished intermediate gates; extend through current firmware/UEFI history |
| `docs/FIRMWARE.md` | fw0/fw0.1 and firmware roadmap | Main source for firmware-only lineage; distinguish implemented from planned |
| `docs/ANALOG-SELF.md` | Analog-self research observation | Research/implementation boundary must remain explicit |
| `docs/LAYER_MAP.md` | Earlier layer architecture | Predates later manifold structure; historical, not a complete current map |
| `docs/HOLYC_SCRIPTS.md` | HolyC lowering and scripts | Compare with current HolyC source before claiming full compatibility |
| `docs/WIRELESS.md` | Wireless adapter path and guide | Compare against current `lend.asm` and later fabric code |
| `RELEASE-BLOCKERS.md` | Build/release constraints | Check current defines and release scripts before treating every entry as current |

## Audit cautions

1. The current help tree is not a complete list of every runtime direct handler.
2. The runtime's direct handlers may take precedence over payload dispatch.
3. Some runtime handlers are explicitly placeholders.
4. Parser syntax and exact side effects must be checked in the owning module.
5. Build flags can remove command families.
6. Historical help strings may describe commands that later changed.
7. Tests must be tied to exact artifacts and environments.
8. Firmware-only roadmap entries are not current features unless a later source/test record proves implementation.

## Documentation maintenance

When a parser or help string changes:
- update `COMMANDS.md`,
- update `COMMAND-HISTORY.md` with the version boundary,
- update `VERSION-CANON.md` if a canonical changed,
- update `TEST-MATRIX.md` only when there is test evidence,
- update `FIRMWARE-HISTORY.md` for ROM/UEFI/firmware changes.

Keep the original historical record. Add a new dated/versioned entry rather than silently rewriting what an earlier version did.
