# Proposed human-readables — source-locked field library

**Scope:** repository tree at branch `gate9s-c`, observed at commit `7944382cc69a3b854ff9c2326fb3b465e893364f` (documentation-only child of `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`).  
**Authority:** executable source, build rules, and tests at that ref. Existing prose is useful evidence of intent and test history, but is not allowed to override code.  
**Status:** proposed human-readable transcriptions; these files do not change the implementation or make unsupported features real.

This directory is intentionally self-contained enough to be useful offline. It separates what the source defines from what help advertises, what the build includes, what tests exercise, and what has been reported on physical hardware. It does not silently turn a help line into a working feature or a QEMU result into a hardware result.

## Reading order

1. [Canonical boundaries](CANONICAL-BOUNDARIES.md) — how to read every claim in this folder.
2. [Field manual](FIELD-MANUAL.md) — boot, use, inspect, recover, and preserve the machine.
3. [Architecture](ARCHITECTURE.md) — boot chain, payload, faces, storage, hardware gate, modules.
4. [Command reference](COMMAND-REFERENCE-DRAFT.md) — command spellings, behavior, prerequisites, hazards and evidence.
5. [Version canon](VERSION-HISTORY-DRAFT.md) — version chronology and limits.
6. [Firmware](FIRMWARE-DRAFT.md) — fw0/fw0.1, QEMU evidence, board boundary, unbuilt stages.
7. [Repair](REPAIR.md) — offline diagnosis and recovery, separating rfOS features from host-side work.
8. [Hardware networking](HARDWARE-NETWORK.md) — NIC, USB networking, wifi face and Overlord hatch.
9. [Local LLM integration](LOCAL-LLM.md) — what exists, what does not, and a safe development boundary.
10. [Evidence register](EVIDENCE-REGISTER-DRAFT.md) — source, build, test, QEMU and hardware evidence.
11. [Test matrix](TEST-MATRIX.md) — what each available test can and cannot establish.
12. [Document reconciliation](DOCUMENT-RECONCILIATION.md) — known drift in repository prose.

## Classification vocabulary

- **Source-defined:** a handler, routine, data structure, or build path is present at this ref.
- **Help-advertised:** runtime help prints the command; this alone does not prove successful execution.
- **Build-included:** the Makefile includes the source or produces the artifact in the relevant target.
- **Build-checked:** a build rule or size/symbol assertion is present. A rule is not proof it was run in this session.
- **Test-defined:** a test script contains a check. A test result requires a recorded run.
- **QEMU-reported:** repository documentation records a QEMU result; this is not a fresh run by this document.
- **Hardware-reported:** repository documentation records a physical-machine result; identify the board and gate.
- **Historical:** true of an earlier gate, not automatically true of this branch.
- **Proposed / not established:** design notes or a future stage with no implementation evidence at this ref.

## Non-negotiable boundary

The repository root is not rewritten by this library. Existing source and existing root documentation are outside this folder's write scope. This folder may be reorganized or replaced as a documentation workspace. Every implementation claim must cite a path and, where practical, a symbol, target, test, or help string. When the evidence is insufficient, the correct entry is **not established**.
