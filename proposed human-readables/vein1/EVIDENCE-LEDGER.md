# Evidence ledger — gate9s-c

## Recorded evidence and its limits

| Area | Evidence in checked-in documentation | What it establishes | What it does not establish |
|---|---|---|---|
| Early boot and substrate | `docs/VERSIONS.md` Gate 1/2 entries; `docs/LAYER_MAP.md` | Historical implementation and recorded QEMU profiles. | Universal machine compatibility. |
| Audio/RF | Version chronology records HDA/AC'97, capture, QEMU cable, and H81 ALC662 cable work. | Those named test paths were recorded. | General RF performance or every codec/board combination. |
| TempleOS face | Version chronology records VT-x face, gateless stepping, `both`, `self`, and `let` milestones. | Those modes were developed and recorded historically. | Full native TempleOS hardware/API compatibility for every program. |
| HolyC | `docs/VERSIONS.md` gate9e–gate9h entries; root README's HolyC summary. | A bounded HolyC-to-lattice path and selected Print behavior are recorded. | Full TempleOS kernel/runtime equivalence. |
| F12/face repair | `docs/VERSIONS.md` repair section. | Random-RAM QEMU tests and H81 Pro BTC sequence are recorded for repaired revisions. | All later boards and all face combinations. |
| Firmware | `docs/FIRMWARE.md`, `tests/gatefw.sh` reference. | fw0/fw0.1 QEMU test counts and described test cases. | Physical motherboard memory training from reset. |
| Analog `self` | `docs/ANALOG-SELF.md` identifies `gate9r-t`, commit `5606c13`, and Clevo P17SM-A observation. | A named historical reference build and observed behavior are recorded. | A quantified analog performance result or a universal property of later builds. |
| Release package | `build/README.md` names gate9s-c integration and package elements. | The document describes the intended release composition. | That all included instructions/checksums in that file are current; its gate9r-z instructions are stale. |
| Security blocker | `RELEASE-BLOCKERS.md` says RAM crumbs are restricted to bench builds via `-DBENCH_CRUMBS`, and the main hatch refuses the crumb region. | The blocker document records the fix in the gate9r-r line. | That every downstream binary was independently audited for the flag. |

## Analog reference boundary

`docs/ANALOG-SELF.md` identifies the reference as `gate9r-t`, commit `5606c13`, tag `analog-self-gate9r-t`, observed on a Clevo P17SM-A.

It describes a specific interaction among the TempleOS guest's live memory, the gate, the phase-derived share, and the next guest execution interval. It also explicitly labels further measurement as open work.

Therefore:

- Preserve the exact reference branch/commit and image hashes when documenting this experiment.
- Do not relabel the observation as a `gate9s-c` measurement.
- Do not convert the document's interpretation of the effect into an independently measured physical quantity.
- Compare candidate builds against the same reference hardware and conditions before asserting equivalence or improvement.

## Evidence still required for a complete release dossier

- Exact `gate9r-t` and `gate9r-z` source/release identities and diffs.
- Exact `gate9s-c` release archive checksum and contents manifest.
- Exact build flags for each distributed binary/image.
- Complete test output for the current release build.
- Current hardware matrix with board, CPU, controller, firmware mode, and result.
- Physical fw0/fw0.1 boot and memory-training evidence, if it exists.
- A source-derived command table cross-checked against every parser and build guard.
