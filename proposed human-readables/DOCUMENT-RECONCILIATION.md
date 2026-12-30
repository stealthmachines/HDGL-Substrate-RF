# Documentation reconciliation — proposed findings

**Status: PROPOSED / NONCANONICAL. Recheck every finding against the branch head before editing canonical files.**

Audit target: `gate9s-c`, commit `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`.

## Root README

The root README's status heading still identifies an earlier `gate9m` status while the installer material refers to later `gate9s-c` paths. It also repeats a RAM-crumb warning as an active issue. `RELEASE-BLOCKERS.md` records that the crumb issue was addressed in the `gate9r-r` line using a bench-only build condition and a main-hatch refusal of the crumb region.

**Next action:** reconcile the status section and security statement against current source and distributed build flags.

## Build README

`build/README.md` identifies the build as `gate9s-c` but retains install/archive/checksum material referring to `gate9r-z`.

**Next action:** regenerate instructions from actual current release artifacts and calculate checksums from those files.

## Version history

`docs/VERSIONS.md` detailed chronology ends at `gate9r-p`, despite later branch/release documentation.

**Next action:** append verified later entries, preserving exact gate boundaries and commit identities.

## Field manual

The root `FIELD-MANUAL.md` labels itself a canonical operational documentation candidate. It also describes a local-agent protocol and operations as proposed design, not existing capabilities. These include the `RFOS-AGENT/1` concept, named-pipe/Unix-socket paths, JSON Lines schema, authentication/allowlist, permission levels, and agent bridge operations.

**Next action:** keep proposal sections explicitly proposed. Do not include them in an implemented-feature inventory. Validate every operational command and repair procedure against the actual source and build.

## Command reference

At the audit target, `docs/COMMANDS.md` was not found.

**Next action:** build a fresh reference from runtime and payload parsers. Do not treat an uncommitted draft as repository authority.

## Promotion gate

Nothing in this folder becomes canonical by being committed. Each claim must be reviewed against the exact branch revision, source, build configuration, artifact, and test output. Missing evidence remains missing; it must not be supplied by interpretation.
