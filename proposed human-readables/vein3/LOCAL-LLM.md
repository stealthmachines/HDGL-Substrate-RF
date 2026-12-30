# Local LLM integration — capability boundary and development plan

## Current status

A local LLM agent that can autonomously build rfOS from inside rfOS is **not established as an implemented gate9s-c feature**.

The repository's root `FIELD-MANUAL.md` describes a proposed RFOS-AGENT/1 protocol, Windows named-pipe and Linux Unix-socket transports, JSON Lines messages, authentication/allowlists, permission levels, and operations such as `source.stage`, `templeos.compile`, and `templeos.execute`. Those are design requirements, not proof that the corresponding server, transport, authentication, or command handlers exist in the current source.

The current repository does contain:
- a shell dispatcher and inner build path (`HDGL_INNER`);
- TempleOS face execution and a command path that can run substrate commands inside the face;
- host-side Python tools for HolyC lowering and sending programs to the Ark;
- the Overlord raw-Ethernet hatch and remote shell;
- build scripts and Makefile targets on the host.

None of these alone constitutes a local LLM agent API.

## Safe architecture boundary for a future agent

A future agent should be a separate, opt-in host-side service until a reviewed in-OS protocol exists. It should not receive raw arbitrary shell or disk execution authority.

Minimum design:
1. **Read-only discovery first:** source revision, build identity, available commands, memory/disk/PCI census, test results.
2. **Explicit job objects:** every requested build or inspection has a bounded job ID, input manifest, output manifest and exit status.
3. **Capability allowlist:** read source; stage files in a designated workspace; invoke a fixed build target; run a fixed test suite; read logs. No arbitrary sector execution, flash writes, or unrestricted shell.
4. **Human approval for mutations:** disk writes, boot image replacement, key changes, network opening, firmware operations and remote writes require a local approval step.
5. **Transport authentication:** authenticated peer identity, replay protection, bounded frame sizes, sequence numbers and a clear failure mode.
6. **Audit log:** append-only record of request, authorization, exact command/target, source ref, artifact checksum and result.
7. **Offline operation:** model weights, tokenizer/runtime, compiler, source tree and required build tools must already be present. No internet dependency may be implied.
8. **Resource limits:** memory, CPU time, output size and concurrent jobs are bounded; cancellation must not leave persistent writes half-complete.

## Practical staged implementation plan

| Stage | Work | Status |
|---|---|---|
| A | Run local model on a separate host; read source/docs and generate proposed patches only | Feasible host workflow, not an rfOS feature |
| B | Host-side fixed build/test wrapper with immutable input manifest and checksum outputs | Proposed |
| C | Read-only rfOS status transport over a dedicated local channel | Proposed; no current RFOS-AGENT endpoint established |
| D | Approved staging of files into an isolated rider/workspace | Proposed |
| E | Approved build/execute operation with rollback and audit | Proposed; requires reviewed security model |

## Non-negotiable prohibitions for an initial agent

Do not expose `exec S`, arbitrary SQL, arbitrary memory writes, `overlord write`, firmware flashing, unrestricted file replacement or key/seal changes to an autonomous model. Do not treat a CRC as authentication. Do not let a model approve its own privilege escalation. A model may propose a patch; the operator reviews and authorizes the exact diff and target.

## How to report progress honestly

Use separate labels: host prototype, protocol draft, transport implemented, authenticated transport tested, read-only commands tested, write operations approved, build/test loop verified, hardware tested. Never summarize these as "LLM integrated" without stating the completed stage.
