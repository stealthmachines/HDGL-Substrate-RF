# Proposed human-readables — gate9s-c

**Status: PROPOSED / NONCANONICAL / NOT AN OPERATOR AUTHORITY**

This folder is a staging area for human-readable documentation drafts. It is intentionally separate from the repository's source, build, and canonical documentation paths.

## Governing boundary

The actual `gate9s-c` source, build configuration, release artifacts, and explicit test records remain authoritative. Nothing in this folder changes their meaning or status.

These drafts must not be used to:
- infer an implementation from a concept or design description;
- treat help text as proof of a working handler;
- treat source presence as proof that code is built or exercised;
- treat QEMU results as physical-hardware results;
- treat observations from another branch or machine as `gate9s-c` results;
- treat proposals, future work, or candidate procedures as existing capabilities.

## Draft inventory

- `CANONICAL-BOUNDARIES.md` — how to keep source facts separate from interpretation.
- `VERSION-HISTORY-DRAFT.md` — chronology gaps and a safe method for extending the history.
- `FIRMWARE-DRAFT.md` — firmware claims and verification boundaries.
- `COMMAND-REFERENCE-DRAFT.md` — source locations and method for rebuilding the command reference.
- `EVIDENCE-REGISTER-DRAFT.md` — evidence vocabulary and known evidence limits.
- `DOCUMENT-RECONCILIATION.md` — known drift in existing documentation.

## Promotion rule

No file in this folder becomes canonical merely because it is committed. Promotion requires line-by-line review against the exact source revision, build flags, artifacts, and test records. When evidence is missing, retain **not established** rather than filling the gap with interpretation.

Pinned audit target used to prepare these drafts: branch `gate9s-c`, commit `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`, tree `abffd03c1f48230bb996c642360577d3d5d56500`.
