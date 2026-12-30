# Vein 4 — canonical-first field library

**Target branch:** `gate9s-c`  
**Published vein4 commit:** `b3c7a79737a75b37d53ac618a7b98ac61be2fff4`  
**Code audit base:** `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf` (the parent revision containing the audited implementation; vein4 commits after it change documentation only).

Vein4 is the consolidated operator/developer reference. It links claims to the implementation and separates source presence from build inclusion and test evidence. GitHub's native expandable sections keep detailed procedures available without turning the landing page into a wall of text.

> **Reading rule:** source is authoritative for what the code does; help text is authoritative only for what the program advertises. Neither alone proves a feature is present in a particular artifact or works on hardware.

## Start here

1. [Canonical rules and evidence vocabulary](CANON.md)
2. [Architecture and execution path](ARCHITECTURE.md)
3. [Complete command surface at the audited revision](COMMAND-REFERENCE.md)
4. [Version-to-code and build families](VERSION-TO-CODE.md)
5. [Firmware lineage and firmware-only boundaries](FIRMWARE.md)
6. [Storage and sector operations](STORAGE.md)
7. [Networking, Wi-Fi lending and Overlord](NETWORKING.md)
8. [Offline field and recovery guide](FIELD-GUIDE.md)
9. [Test and evidence register](TEST-EVIDENCE.md)
10. [Source index](SOURCE-INDEX.md)
11. [Proposals and unimplemented work](PROPOSALS.md)
12. [Reconciliation of veins 0–3 and the root field manual](RECONCILIATION.md)

<details>
<summary><strong>Operator route</strong> — identify the boot path, inspect safely, recover offline</summary>

[Field guide](FIELD-GUIDE.md) · [Command reference](COMMAND-REFERENCE.md) · [Storage safety](STORAGE.md) · [Networking](NETWORKING.md)
</details>

<details>
<summary><strong>Developer route</strong> — trace a command from prompt to machine code</summary>

[Architecture](ARCHITECTURE.md) · [Command reference](COMMAND-REFERENCE.md) · [Version-to-code](VERSION-TO-CODE.md) · [Source index](SOURCE-INDEX.md) · [Test evidence](TEST-EVIDENCE.md)
</details>

<details>
<summary><strong>Firmware route</strong> — distinguish host BIOS/UEFI, rfOS ROM, rfOS UEFI and guest firmware</summary>

[Firmware lineage](FIRMWARE.md) · [Version-to-code](VERSION-TO-CODE.md) · [Test evidence](TEST-EVIDENCE.md)
</details>

## Code identity

The audited source files are unchanged between the audit base and the documentation-only vein4 commit. These blob IDs identify the implementation inspected:

| File | Blob SHA |
|---|---|
| [boot/runtime64.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm) | `af6f40af6a3fb96d33a35c47a7012b8951edea5b` |
| [phyllotaxis/omega.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm) | `27b864cde188390eaf378e509c590aef358fcae2` |
| [phyllotaxis/strands/overlord.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/overlord.asm) | `1e72a9cae0bbb3c52dae9c176fa9a98e92d21a47` |
| [Makefile](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/Makefile) | `c113c0ece64bdc4d258198cdfc8dfd4d5328fb21` |
| [docs/FIRMWARE.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/FIRMWARE.md) | `3ae2a85687a48304dcf4845825dd060ce44e6a34` |
| [docs/WIRELESS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/WIRELESS.md) | `a838c33992b499ba5ffd3fdca5b0e425821ad609` |
| [docs/VERSIONS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/VERSIONS.md) | `6b69e66d405b716bacda3ea58e97ddc52385bacb` |

The initial publication commit is `b3c7a79737a75b37d53ac618a7b98ac61be2fff4`; subsequent commits have refined vein4 documentation without changing the audited implementation files. The audit remains pinned to `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf`. If an implementation blob differs from the identities above, re-audit affected claims and advance the code-audit base. Do not silently treat documentation updates as a new implementation revision.
