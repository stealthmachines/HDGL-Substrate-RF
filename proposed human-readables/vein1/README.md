# gate9s-c — source-locked documentation assembly

**Assembly type:** canonical-source audit package
**Target branch:** `gate9s-c`
**Pinned branch commit:** `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`
**Commit date:** 2026-12-30 14:46:42 UTC
**Tree:** `abffd03c1f48230bb996c642360577d3d5d56500`

This package is deliberately narrower than a general project narrative. It records what can be tied to the named branch, its source files, its checked-in documentation, and explicit test records. It does not turn design intent, user interpretation, historical observation, or proposed work into implementation claims.

## Included documents

| File | Purpose |
|---|---|
| `CANONICAL-REGISTER.md` | Revision pin, source hierarchy, and evidence vocabulary. |
| `VERSION-STATE.md` | Verified chronology and the gaps in the current version document. |
| `FIRMWARE-STATE.md` | Firmware implementation and verification boundaries. |
| `COMMAND-SURFACE.md` | Authoritative locations for command recognition, dispatch, and help. |
| `EVIDENCE-LEDGER.md` | What the checked-in records actually establish. |
| `DOCUMENT-DRIFT.md` | Required corrections before any broader field manual is called canonical. |

## Deliberate exclusions

The current `FIELD-MANUAL.md` is not copied into this package as canonical operational authority. It is labelled a candidate in the branch and includes proposed local-agent architecture, protocol names, socket paths, permission levels, and operations. Those sections are not established `gate9s-c` features.

This package also excludes speculative architectural explanations, unmeasured performance claims, unverified hardware compatibility, and roadmap items presented as if they already exist.

## Governing rule

A statement is canonical only to the extent that it is supported by the pinned source revision or by an explicit, attributable test/release record. When the evidence is absent, the correct entry is **not established by the checked-in evidence**.
