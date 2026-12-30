# Proposals and unimplemented research

This document preserves forward-looking work without presenting it as current rfOS capability.

## Local LLM operating alongside rfOS

A host/companion local LLM can read the repository, offline manuals, build logs and test results. That is an operator-assistance arrangement, not a model executing inside rfOS.

The source reviewed for vein4 does not establish a generic authenticated agent protocol with named-pipe/Unix-socket transport, JSONL RPC, permission tiers, or operations such as `source.stage`, `templeos.compile` and `templeos.execute`. Those names remain proposal material unless a future source revision implements and tests them.

## Staged development path

1. Read-only source/log retrieval.
2. Explicit patch staging into a host-controlled workspace.
3. Deterministic build invocation with captured command and output.
4. Test execution in a disposable VM.
5. Human review of diff and artifact hashes.
6. Explicit authorization before writing boot media or persistent storage.
7. Separate authorization for physical flash operations.

Do not give an LLM implicit authority to write raw sectors, execute arbitrary sector code, enable Overlord writes, or flash motherboard/GPU firmware.

## Firmware research

Further board support, SPI/card-ROM capture, Xeon Phi census/transfer, GPU ROM playback, cache-as-RAM and memory-training work remain proposals until source, build target, artifact and tests exist.

## Research hygiene

For each proposal retain hypothesis, source revision, required hardware, implementation plan, failure modes, test plan and explicit “not implemented” status. Historical analog/HDGL research remains research until a code path and evidence support an implementation claim.
