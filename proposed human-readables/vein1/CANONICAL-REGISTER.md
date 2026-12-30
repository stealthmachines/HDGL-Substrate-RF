# Canonical register — gate9s-c

## Revision identity

| Field | Value |
|---|---|
| Branch | `gate9s-c` |
| Commit | `c19cd1af5f0cd52ca11c09507078c0a1ff88846b` |
| Commit message | `Create FIELD-MANUAL.md` |
| Commit time | `2026-12-30T14:46:42Z` |
| Tree | `abffd03c1f48230bb996c642360577d3d5d56500` |
| Parent | `e0a8f3018c42528f54ab2b12d5aba8747a480260` |

All branch-relative statements in this assembly are scoped to this revision. A later branch tip requires a new audit.

## Source hierarchy

Use this order when two documents disagree:

1. **Executable source at the pinned revision** — establishes implemented parsing, dispatch, state transitions, and build-conditional code.
2. **Build files and release artifacts at the pinned revision** — establish what is assembled or packaged.
3. **Tests and recorded test output** — establish only the combinations and behaviors actually exercised.
4. **Branch documentation** — useful for navigation and operator explanation, but must be reconciled against source and build configuration.
5. **Historical notes, observations, design notes, and proposals** — retain as history or research records; do not promote to current implementation claims without verification.

A README sentence does not override a contradictory implementation or build flag. A test name does not establish a pass unless its result is recorded.

## Evidence vocabulary

| Label | Permitted meaning |
|---|---|
| Source-defined | Relevant implementation is present in the pinned source. |
| Help-advertised | The payload help text advertises the command or feature. |
| Runtime-recognized | The runtime dispatcher recognizes the command token. |
| Build-included | The relevant source is included in the named build configuration. |
| Build-verified | A recorded build completed. |
| QEMU-tested | A named test exercised the behavior in QEMU. |
| Hardware-tested | A named physical machine exercised the behavior. |
| Release-identified | A release artifact and its identity are recorded. |
| Historical | The statement belongs to an earlier revision or event. |
| Proposed | A design has been described but is not established as implemented. |
| Not established | The available pinned evidence does not establish the claim. |

These labels are not interchangeable. In particular, source-defined is not equivalent to build-included, and build-included is not equivalent to hardware-tested.

## Source files directly checked

| Path | SHA-1 blob identifier returned by repository file retrieval | Role |
|---|---|---|
| `README.md` | `71d62901b019c4851c0809a8fd3d25519bd5b42a` | User-facing overview; contains stale status material. |
| `docs/VERSIONS.md` | `6b69e66d405b716bacda3ea58e97ddc52385bacb` | Version chronology; detailed table is incomplete for later gates. |
| `docs/FIRMWARE.md` | `3ae2a85687a48304dcf4845825dd060ce44e6a34` | Firmware implementation, QEMU evidence, limits, and proposals. |
| `docs/ANALOG-SELF.md` | `69447181e97f0aed9dfe55db3d74c972622ca7e2` | Historical `gate9r-t` reference and study notes. |
| `docs/LAYER_MAP.md` | `b4e22d2fcda1edf198e397e7f014bcec1e8083ae` | Layer/source map and memory/disk layouts. |
| `RELEASE-BLOCKERS.md` | `834d6f7deda5a6dcf731d71c879240eeca019d2f` | Release blocker state. |
| `build/README.md` | `df873b3906db3940fc5ecd3a4a3e65cecdea888b` | Build package description; includes stale `gate9r-z` instructions. |
| `FIELD-MANUAL.md` | `0f67ecca6342c62b0066cd6a5bb5e6d6467bc018` | Candidate manual; contains proposed material that must remain explicitly noncanonical. |

The identifiers above are repository blob identifiers, not SHA-256 checksums of release images.

## Missing document paths

At the pinned branch, retrieval of `docs/COMMANDS.md` and `docs/FIELD-MANUAL.md` returned 404. The command surface is present in source paths, but the former saved command-reference draft is not evidence that `docs/COMMANDS.md` exists in the branch. The current field manual is at repository root as `FIELD-MANUAL.md`.
