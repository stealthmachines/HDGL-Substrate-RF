# Evidence register — proposed template and known limits

**Status: PROPOSED / NONCANONICAL. Claims below are audit leads, not a release certification.**

## Evidence vocabulary

Use the labels in `CANONICAL-BOUNDARIES.md`. Every result needs a branch/commit, artifact, environment, and actual output.

## Evidence areas identified in checked-in documentation

| Area | Existing record to inspect | Boundary to preserve |
|---|---|---|
| Early boot and substrate | `docs/VERSIONS.md`, `docs/LAYER_MAP.md` | Historical QEMU profiles do not prove universal compatibility. |
| Audio/RF | Version chronology | Named cable/codec tests do not prove general RF performance. |
| TempleOS face | Version chronology and face source | Selected guest paths do not prove full native TempleOS compatibility. |
| HolyC | Version chronology and HolyC source | A bounded lowering path does not establish full TempleOS runtime equivalence. |
| Firmware | `docs/FIRMWARE.md` and test harness | QEMU results do not establish physical memory training. |
| Analog self | `docs/ANALOG-SELF.md` | `gate9r-t` observation is not a `gate9s-c` measurement. |
| Release package | `build/README.md` and actual release files | Stale instructions/checksums must not identify the current archive. |
| Security blocker | `RELEASE-BLOCKERS.md` | A documented fix still needs verification against each distributed build. |

## Analog reference

The analog-self document identifies a historical reference on `gate9r-t`, commit `5606c13`, tagged `analog-self-gate9r-t`, and records an observation on a Clevo P17SM-A.

Keep that identity attached to the observation. Do not re-label it as a measurement of the current `gate9s-c` branch. Quantitative characterization and repeatability require their own protocol and results.

## Evidence still needed before release claims are strengthened

- exact gate commit identities and diffs for later integrations;
- current release archive contents and computed checksums;
- build flags for every distributed binary/image;
- complete current-release test output;
- physical hardware matrix with board, CPU, firmware mode, and result;
- physical firmware boot/memory-training evidence, if available;
- complete source-derived command table with build guards and side effects.
