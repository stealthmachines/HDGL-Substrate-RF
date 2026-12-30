# Version history — source-locked reading of gate9s-c

This chronology is transcribed from `docs/VERSIONS.md` in the pinned tree. It is a historical record, not proof that every feature remains in the current build or is available on every machine.

| Stage | Gates | Recorded change |
|---|---|---|
| One image | Gate 1–2, 17 Dec 2026 | HDGL layers assembled as one flat payload behind Router64; integer-assembly field, phi_pool basin and faces. |
| Sound as link | Gate 3–5e, 18–20 Dec | HDA/AC'97 polled DMA, octave-ladder modem, ZCHG-hole dOmega packets, HDGL-SQL, real PC boot, real-cable audio frame work. |
| TempleOS and hatch | gate6a–6z, 20–21 Dec | TempleOS face, Overlord RTL8168/raw Ethernet hatch, sealed say frames, carrier waterfall, tunnel, inner OS, TempleOS V5.03 ISO. |
| Hardware and storage | gate7a–7t, 21 Dec | Keyboard/mouse, SQL on boot disk, hardware gate/census, USB ownership, TempleOS C: in SQL, world/MUD. |
| Rebootable faces | gate8a–8n, 21–22 Dec | Phyllotaxis tree, save/restore, hatch seal, trace/black box, USB keyboard fixes, installer progress, help tree, F12, Ninja Nik. |
| rfOS face | gate8o–8v, 22 Dec | Mutable rfOS face, face loader, device self-description, face colours and world/Ark work. |
| Nested screens | gate8w–9d, 22 Dec | rfOS face without VT-x, F12/Shift+F12/hold, shells/slivers, senses, low-memory placement, TempleOS stepper. |
| HolyC and visitors | gate9e–9i, 23 Dec | HolyC-to-lattice lowering, TempleOS disc reads, telnet visitors, Print formats/F64, visitor isolation. |
| Physical screen repair | gate9j plus repair commits | Face pictures saved before use; same fix applied over earlier gate range as recorded in docs. |
| Networked rfOS | rfnet work on gate9q, 24 Dec | `wifi` adapter lending to Linux face; `wormhole` Ark terminal; hardware survey and offline wireless guide. |

## Important chronology limitations

- `docs/VERSIONS.md` says some intermediate gates exist only in later history/bundles, not as GitHub branches. Branch names and commit IDs must not be fabricated to fill gaps.
- The version document's detailed table is historical and its own coverage ends before the current gate9s-c integration. The root README and later history mention subsequent changes, but a full per-commit audit is still required before a complete gate9r-z or gate9s-c release manifest is claimed.
- `gate9s-c` must be identified by its actual commit/tree, not by copying a version label from stale root README prose.
- The source tree includes firmware ROM and UEFI work documented separately; firmware-only variants must be recorded by artifact/build target, not assumed to be ordinary OS releases.

## Repairs are not retroactive feature promotion

The documented gate9j picture-memory repair was applied as separate repair commits to earlier gate branches. That does not mean each earlier release tag moved. The version document says release tags remain on original commits. Always distinguish original release commit from a repaired branch tip.
