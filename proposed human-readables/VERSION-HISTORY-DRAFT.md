# Version history — proposed reconciliation notes

**Status: PROPOSED / NONCANONICAL. Not a replacement for the checked-in version history.**

## Audit finding

At the pinned `gate9s-c` revision, `docs/VERSIONS.md` contains a detailed chronology through `gate9r-p`, with earlier entries and a repair record. Its detailed chronology does not carry the later `gate9r-t`, `gate9r-z`, and `gate9s-c` integration through to the current branch tip.

## Existing chronology, compressed for navigation

The checked-in history records development across:
- initial Router64 boot chain and substrate layers;
- audio DMA, codec, capture, modem, and transport work;
- TempleOS face and guest integration;
- input, disk, persistence, and hardware census paths;
- nested faces, stepping, save/restore, and shell navigation;
- HolyC lowering and selected guest output support;
- a recorded real-hardware F12/face initialization repair;
- wireless `rfnet` work on the `gate9q` line.

This list is an index only. Each entry must be tied back to its original version-history text before being used as a release statement.

## Later history that needs source-backed entries

The current branch's release/build notes refer to later integration involving:
- the `gate9r-t` analog-self reference work;
- the `gate9r-z` line;
- the `gate9s-c` firmware/UEFI and release integration;
- Ark hatch/fabric-related integration;
- release image, installer, library, and Burn-Stick shelf-fetch work.

These are leads for reconciliation, not a complete verified chronology. Do not assign missing commit IDs, dates, or feature ownership by inference.

## Required procedure

For each later gate:
1. Identify its exact commit and parent.
2. Compare it with the previous gate.
3. Record only changes introduced or integrated there.
4. Identify source files and build guards.
5. Identify release artifacts and checksums.
6. Link each test to its actual output and environment.
7. Separate inherited features from newly introduced changes.
8. Mark undocumented or unverified claims as such.

The December 30 branch tip used for this audit is `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`. Recheck the branch head before relying on this draft later.
