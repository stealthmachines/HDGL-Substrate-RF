# Document reconciliation — known drift and safe reading

## Confirmed drift

1. **Root README status header is stale.** It says `Status (2026-12-24, gate9m)` although the current documentation scope is gate9s-c. It also contains a RAM-crumb warning saying the issue is still active.
2. **Release blocker status conflicts with that warning.** The prior audit found `RELEASE-BLOCKERS.md` records the RAM-crumb issue as addressed in `gate9r-r`: crumbs are bench-build-only under `-DBENCH_CRUMBS`, and the main hatch refuses the crumb region. The root README warning must not be repeated as current without rechecking the exact code/build flags.
3. **Build README is internally stale.** Its title/intro references gate9s-c while download/archive/package names and SHA-256 material still refer to gate9r-z. Do not use it as a gate9s-c release manifest.
4. **Version history stops short.** `docs/VERSIONS.md` provides detailed chronology through earlier gates and its overview mentions rfnet/gate9q, but it does not provide a complete detailed account of gate9r-t, gate9r-z and gate9s-c.
5. **No root `docs/COMMANDS.md` exists in the pinned tree.** The actual compiled help strings are in `phyllotaxis/omega.asm`; the command reference here is a transcription, not an existing canonical source document.
6. **Root FIELD-MANUAL contains a proposed agent protocol.** Its RFOS-AGENT/1, named-pipe/Unix-socket, JSONL, authentication/allowlist and operation examples are design requirements, not established gate9s-c capabilities.
7. **Firmware notes distinguish QEMU from hardware.** fw0/fw0.1 QEMU results do not prove real-board boot because DRAM training remains unresolved.
8. **Analog-self notes are historical.** The recorded reference is gate9r-t, commit 5606c13/tag analog-self-gate9r-t, observed on Clevo P17SM-A; it is not automatically a gate9s-c benchmark.

## Resolution policy

- Do not silently edit root files from this documentation project.
- Retain historical statements but mark their date, gate, machine and evidence class.
- When two documents conflict, prefer current executable source for implementation, then tests/build rules for their respective claims; preserve the conflict in this ledger until the prose owner resolves it.
- A release archive name/checksum is not copied forward unless the exact artifact and checksum are fetched from the target ref.
- A command is not upgraded from advertised to working without a handler path and test/run evidence.
