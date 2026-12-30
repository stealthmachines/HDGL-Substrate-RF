# Version canonicals

## How to interpret assignments

A canonical is a stable concept or mechanism, not necessarily a release name. The table distinguishes:

- **First recorded:** earliest version/commit identified in the available version history.
- **First confirmed:** earliest point for which the surviving source or record directly confirms the mechanism.
- **Present later:** versions known to carry or build on it.
- **Confidence:** whether the exact introduction is explicit or only bounded by surviving history.

The version chronology is not perfectly continuous. `docs/VERSIONS.md` records some intermediate gates that were not published as branches in the repository. Those entries are retained as historical claims and marked accordingly.

## Canonical-to-version registry

| Canonical ID | Canonical | First recorded | Later lineage / known presence | Class | Confidence |
|---|---|---|---|---|---|
| CAN-BOOT-ROUTER64 | Router64 boot chain and flat substrate payload | Gate 1, 2026-12-17 | Gate 2 onward; `gate9s-c` | Boot / architecture | High |
| CAN-LAYERS-INT | Integer-assembly layer composition | Gate 1–2, 2026-12-17 | Later substrate releases | Core | High |
| CAN-FIELD-BASIN-FACES | Field, phi_pool basin, and faces | Gate 2, 2026-12-17 | Gate 8+ manifold/face work | Architecture | High |
| CAN-AUDIO-TRANSPORT | Soundcard transport, HDA and AC'97 | Gate 3, 2026-12-18 | Gate 5+ RF paths | Hardware / audio | High |
| CAN-OCTAVE-MODEM | Octave-ladder RF modem | Gate 4, 2026-12-18 | Later RF shell and carrier work | Radio | High |
| CAN-HDGL-SQL | HDGL-SQL store | Gate 4, 2026-12-18 | Gate 7+ face C: and block-store integration | Storage | High |
| CAN-REAL-CABLE | Real audio capture and two-QEMU cable test | Gate 5, 2026-12-18 | Later RF tests | Test / radio | High |
| CAN-TEMPLE-FACE | TempleOS hosted as a face | gate6a, 2026-12-20 | Gate 7 onward | Face / compatibility | High |
| CAN-OVERLORD | Overlord Ethernet hatch | gate6b, 2026-12-20 | Sealing from gate8c; later hatch logging and wormhole coexistence | Remote access | High |
| CAN-SAY-SEALED | Sealed say/hear frames | gate6w, 2026-12-20 | Later radio stack | Communications | High |
| CAN-CARRIER-WATERFALL | Carrier waterfall and zchg/hdgl tunnel | gate6x, 2026-12-20 | Later RF work | Radio / names | High |
| CAN-INNER-OS | rfOS running inside TempleOS | gate6y, 2026-12-21 | Later TempleOS face | Face / nested OS | High |
| CAN-TEMPLE-C-DISK | Persistent TempleOS C: | gate7o (not published as branch), 2026-12-21; public lineage developed in gate8b onward | gate8b–gate8n and later | Storage / face | Medium |
| CAN-HW-GATE | One hardware census and one transform for port/MMIO/firmware touches | gate7k, 2026-12-21 | Later hardware and firmware work | Hardware / core | High |
| CAN-PHYLLOTAXIS | Constants grown from (1,0) without mul/div | gate8a, 2026-12-21 | Later core | Core / mathematics | High |
| CAN-FACE-CHECKPOINT | Rebootable face persistence and checkpoints | gate8f, 2026-12-21; later checkpoint automation | gate9r* and `gate9s-c` | Persistence | High |
| CAN-HELP-TREE | Branch-oriented help tree | gate8l, 2026-12-22 | Current `phyllotaxis/omega.asm` | User interface | High |
| CAN-RFOS-FACE | rfOS as mutable rebootable face | gate8o, 2026-12-22 | Current face manifold | Face / architecture | High |
| CAN-FACE-OWN-SCREEN | Per-face screen, nested F12 navigation | gate8w–gate8z, 2026-12-22 | Later face UI | User interface | High |
| CAN-HOLYC-LATTICE | HolyC lowering and execution through lattice gate | gate9e, 2026-12-23 | Later HolyC/TempleOS work | Language / execution | High |
| CAN-WIFI-FACE | Adapter lent to a stepped Linux face | rfnet on gate9q, 2026-12-24 | Later wireless/fabric work | Networking | High |
| CAN-FW0-ROM | rfOS as first instruction from reset vector | fw0, documented 2026-12-28/29 | fw0.1 and later firmware roadmap | Firmware | High |
| CAN-FW01-NO-BIOS-SHAPE | Remove IVT, IDT, BDA, and real-mode return dependency | fw0.1, documented 2026-12-28/29 | Firmware baseline | Firmware | High |
| CAN-FW1-DEVICE-ROM-FACE | Run device option ROM as a face, preserve its actions as a stream | Planned fw1 | Not claimed implemented | Firmware research | High (planned status) |
| CAN-UEFI-DOOR | UEFI entry/handoff while preserving payload symbol addresses | Dec 29, 2026 | `gate9s-c` | Boot / firmware | High |
| CAN-CKPT-TRANSFER | Face checkpoints as transferable work pieces | Dec 29, 2026 | `gate9s-c` | Persistence / distributed work | High |

## Version-family assignment

| Version family | Canonicals introduced or materially advanced |
|---|---|
| Gate 1–2 | Router64 boot; layer composition; field, basin, faces |
| Gate 3–5e | Audio transport; octave-ladder modem; HDGL-SQL; real audio/cable validation |
| gate6a–6z | TempleOS face; Overlord hatch; sealed say; waterfall carrier; tunnel; inner OS; pinned TempleOS V5.03 ISO |
| gate7a–7t | Keyboard/mouse input; storage unification; hardware gate; USB input; persistent face C:; world/Ark |
| gate8a–8n | Phyllotaxis constants; face persistence; black-box trace; checkpoint groundwork; branch help; Ninja Nik |
| gate8o–9d | rfOS face; device census and class-based discovery; nested screens; sense paths; real-hardware F12 repair |
| gate9e–9i | HolyC lowering; remote opcodes; TempleOS Print compatibility; visitor isolation |
| gate9j–9q | Real-hardware face work; let/both/self; wireless and wormhole |
| gate9r family | Multi-core lattice work; Omega picture; older USB paths; checkpoint/fabric evolution |
| fw0/fw0.1 | rfOS reset-vector firmware; RAM-by-touch; PCI setup; display setup; BIOS-shape removal |
| Dec 29 UEFI / `gate9s-c` | UEFI door; checkpoint transfer state; updated release integration |

## Version identity rules

1. A commit label is not automatically a release artifact.
2. A release artifact can predate a repair later committed to the same branch.
3. An intermediate gate may be documented without being a public branch.
4. A command can exist in source but be omitted by build flags.
5. A canonical's first known mention is not necessarily its first implementation.
6. Firmware-only version names (`fw0`, `fw0.1`, `fw1`…) are a separate lineage and should not be forced into the gate numbering.

## Known discontinuities

`docs/VERSIONS.md` explicitly records that some gate7 and gate8 intermediates were not present as public branches, and that some gate9 entries are described without a full commit SHA in the table. Preserve those gaps in offline copies. Do not fabricate commit identifiers to make the chronology look continuous.
