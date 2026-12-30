# Documentation drift and exclusion register

This file prevents stale or proposed text from being silently promoted into canonical `gate9s-c` documentation.

## Confirmed drift

### Root `README.md`

- Its installer commands point at `gate9s-c`, but its status heading still says `2026-12-24, gate9m`.
- Its status narrative is therefore not a current `gate9s-c` feature inventory.
- It repeats a RAM-crumb security warning as an active weakness.
- `RELEASE-BLOCKERS.md` says the crumb issue was addressed in the `gate9r-r` line: crumbs are bench-build-only under `-DBENCH_CRUMBS`, and the main hatch refuses the crumb address range.

**Disposition:** retain historical text only after replacing the status section with a dated, source-audited `gate9s-c` status and reconciling the security note.

### `build/README.md`

- The heading says `build: gate9s-c`.
- Its opening paragraph describes gate9s-c integration.
- Its install commands, archive names, package file list, and SHA-256 still refer to `gate9r-z`.

**Disposition:** do not use its current manual download instructions to identify or install the gate9s-c release. Rebuild that section from the actual gate9s-c archive, installer scripts, `release/LIBRARY.txt`, and computed checksums.

### `docs/VERSIONS.md`

- The detailed chronology ends at `gate9r-p`.
- The overview records `rfnet` on `gate9q`, but the later `gate9r-t`, `gate9r-z`, and `gate9s-c` integration is not represented in the detailed table.

**Disposition:** append a source-verified later chronology. Do not fabricate missing commit IDs or compress separate integration stages into one claim.

### `FIELD-MANUAL.md`

The branch file is explicitly labelled a **canonical operational documentation candidate**. Its presence in the branch does not make every section source-verified.

The following material is explicitly proposed in the document and must remain outside the implemented-feature inventory:

- `RFOS-AGENT/1`.
- Windows named-pipe and Linux Unix-socket paths.
- JSON Lines request/response schema.
- Agent authentication and allowlist.
- Agent permission levels.
- `source.stage`, `templeos.compile`, `templeos.execute`, and other bridge operations.
- The local-agent-to-HolyC execution workflow.

The manual itself says these are protocol design requirements, not existing `gate9s-c` capabilities. They must not be described elsewhere as implemented.

Other generic operational instructions require source validation before being called canonical. In particular, a generic `dd` command must not be mistaken for the branch's supported installation path.

**Disposition:** preserve the candidate as a working draft, but split it into (a) source-verified operator instructions, (b) historical evidence, and (c) clearly labelled proposals. Remove unverified command descriptions and generic procedures that are not tied to this build.

### `docs/COMMANDS.md`

Retrieval at the pinned branch path returned 404.

**Disposition:** a command-reference draft in saved material is not a committed source document. Recreate the reference from the current runtime and payload parsers; do not cite the draft as branch authority.

## Exclusion rule

Do not include a statement as current canonical fact if it is only:
- an analogy,
- a user or contributor interpretation,
- a future design,
- a proposed protocol,
- a command shown only in an uncommitted draft,
- a source feature excluded by the current build,
- a test that lacks an outcome,
- a result from a different branch or machine,
- or a claim that cannot be traced to a source path or explicit evidence record.

## Approval condition

A broader field manual should not be labelled canonical until every command, build instruction, release checksum, hardware claim, and repair procedure has been checked against the pinned branch and named test environment.
