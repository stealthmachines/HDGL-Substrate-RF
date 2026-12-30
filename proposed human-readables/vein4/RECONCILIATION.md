# Reconciliation — veins 0–3 and the root field manual

## Purpose
Vein4 is the single canonical-first entry point for operators and developers. It consolidates the strongest material from the prior four veins while preserving them as historical working records. It does not delete or rewrite prior veins or files outside this folder.

## Contributions retained
| Source | Strongest contribution | Vein4 destination |
|---|---|---|
| vein0 | Offline manual structure; architecture, commands, histories, source/test registers. | Architecture, command reference, firmware, evidence, field guide. |
| vein1 | Evidence discipline: canonical register, version/firmware state, command surface, drift tracking. | CANON, VERSION-TO-CODE, TEST-EVIDENCE. |
| vein2 | Detailed operator prose, history, firmware research, regressions, repair and TempleOS context. | Field guide, firmware, version matrix and proposals, with implementation separated from history. |
| vein3 | Canonical boundaries, reconciliation, source register, repair/network split and LLM boundary. | CANON, SOURCE-INDEX, FIELD-GUIDE, NETWORKING, PROPOSALS. |

## Root FIELD-MANUAL duplication
The earlier audit found root `FIELD-MANUAL.md` and `vein2/FIELD-MANUAL.md` byte-identical (Git blob SHA `0f67ecca6342c62b0066cd6a5bb5e6d6467bc018`). They are duplicate placements of one text, not independent corroboration. Vein4 is the forward-looking manual set; both original files remain untouched.

## De-duplication map
| Repeated subject | Vein4 authority |
|---|---|
| Entry/navigation | [README](README.md) |
| Source-first rules/evidence | [CANON](CANON.md) |
| Boot chain, ABI, memory map | [Architecture](ARCHITECTURE.md) |
| Runtime/payload commands | [Command reference](COMMAND-REFERENCE.md) |
| Version/build assignment | [Version-to-code](VERSION-TO-CODE.md) |
| ROM, UEFI, guest firmware | [Firmware](FIRMWARE.md) |
| Sector and persistent storage | [Storage](STORAGE.md) |
| Wi-Fi, Overlord, network boundary | [Networking](NETWORKING.md) |
| Offline operator/recovery | [Field guide](FIELD-GUIDE.md) |
| Recorded tests/evidence | [Test evidence](TEST-EVIDENCE.md) |
| Implementation links | [Source index](SOURCE-INDEX.md) |
| Future work/LLM proposal | [Proposals](PROPOSALS.md) |

## Source-truth corrections
- The broad runtime “stub handlers” comment does not describe every handler in the group: `cat` and `exec` perform disk I/O, and `exec` calls the loaded buffer. `ls` and `sectors` print fixed strings; `strand` is a minimal response. See [command reference](COMMAND-REFERENCE.md).
- `overlord disk` writes the first eight sectors back unchanged before rereading/comparing. It is not read-only. See [storage](STORAGE.md).
- Runtime handlers can claim words before payload dispatch. Help text alone is not proof of payload reachability.
- Firmware build/QEMU evidence is not physical motherboard firmware evidence.
- The local LLM bridge remains a proposal until a future source revision implements and tests it.

## Known drift outside vein4
The root README's status narrative is older than the branch and its RAM-crumb warning conflicts with the later correction in `RELEASE-BLOCKERS.md`. `build/README.md` says gate9s-c in its heading but its manual install section still references gate9r-z. These files are outside vein4 and are not modified here.

## Remaining work
1. Inspect ZIP archives in veins 0, 1 and 3 and compare their contents with source documents.
2. Derive first-introducing and repair commits for every feature.
3. Audit every payload handler's argument grammar and side effects.
4. Re-run build and QEMU tests at a named revision; preserve complete output.
5. Build a physical-hardware matrix with board, BIOS, CPU, NIC, storage and results.
6. Verify release artifact hashes and installer contents.
7. Audit Wi-Fi device IDs, firmware requirements and driver-pack compatibility.

These gaps are not silently filled by history or recollection.

## Revision identity
Code audit base: `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf`. Source links in vein4 should point to this immutable revision. Documentation-only refinements do not change the code audit base.
