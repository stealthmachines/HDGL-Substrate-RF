# Version canon and release identity

## Current scope

The documentation in this folder is scoped to branch `gate9s-c`, observed at commit `7944382cc69a3b854ff9c2326fb3b465e893364f`. That commit's parent is `c19cd1af5f0cd52ca11c09507078c0a1ff88846b`; the added commit changes only `proposed human-readables/`. The code snapshot being described is therefore the parent tree.

## Version identity fields

Every release record must contain:
- human version/gate label;
- branch/tag name exactly as published;
- commit SHA and parent;
- tree SHA;
- build target and compile-time flags;
- archive/image filename, size and SHA-256;
- included rider/module list;
- tests executed and complete result;
- QEMU machine/CPU/RAM or physical board/firmware details;
- known blockers and features explicitly not tested.

A branch name is not a checksum. A release tag is not the current branch head. A ZIP filename is not proof of its contents.

## 9r-z

This folder does not yet claim a complete canonical `gate9r-z` manual. The existing `build/README.md` has been identified as stale/mixed: it introduces gate9s-c while retaining gate9r-z download/archive/checksum details. A proper 9r-z document requires the exact 9r-z tag/commit tree and its own Makefile, source, release artifacts and tests. Until that snapshot is inspected, any 9r-z-specific command/build claims remain **not established here**.

## gate9s-c

The current branch tree includes BIOS boot, ROM and UEFI paths; firmware and wireless documentation; HolyC/TempleOS faces; Overlord; USB; storage; audio/radio; and tests. Presence in the tree is not proof all paths are in the default image. Build composition is controlled by the Makefile and compile flags. See [Architecture](ARCHITECTURE.md), [Firmware](FIRMWARE-DRAFT.md), and [Evidence register](EVIDENCE-REGISTER-DRAFT.md).

## Historical release discipline

The version chronology in `docs/VERSIONS.md` records that repaired branches did not move the original release tags. Therefore, report the exact release commit and any later repair commit separately. Do not call a repaired working branch the original release.
