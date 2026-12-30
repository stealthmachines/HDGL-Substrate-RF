# Vein 4 — canonical-first field library

**Target:** `gate9s-c` · **Audited commit:** `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf`

Vein4 is a reconciled, code-first human-readable set for GitHub browsing and offline use. Each subject page links to implementation, build rules, and evidence. GitHub's native `<details>` elements provide expandable navigation.

> **Canonical does not mean tested.** Source proves code exists. It does not prove inclusion in every image, successful build, QEMU behavior, physical hardware operation, or release packaging.

## Read in this order

1. [Canonical rules and evidence vocabulary](CANON.md)
2. [System architecture](ARCHITECTURE.md)
3. [Command reference](COMMAND-REFERENCE.md)
4. [Version and build matrix](VERSION-TO-CODE.md)
5. [Firmware lineage](FIRMWARE.md)
6. [Storage and disk operations](STORAGE.md)
7. [Networking and Overlord](NETWORKING.md)
8. [Offline operator and recovery guide](FIELD-GUIDE.md)
9. [Test and evidence register](TEST-EVIDENCE.md)
10. [Source index](SOURCE-INDEX.md)
11. [Research and unimplemented proposals](PROPOSALS.md)

<details>
<summary><strong>Operator path</strong> — identify image, boot mode, prompt, safe inspection</summary>

- [Field guide](FIELD-GUIDE.md)
- [Command reference](COMMAND-REFERENCE.md)
- [Storage safety](STORAGE.md)
- [Networking](NETWORKING.md)
</details>

<details>
<summary><strong>Developer path</strong> — source, build graph, conditional compilation, tests</summary>

- [Architecture](ARCHITECTURE.md)
- [Version-to-code](VERSION-TO-CODE.md)
- [Test evidence](TEST-EVIDENCE.md)
- [Source index](SOURCE-INDEX.md)
</details>

<details>
<summary><strong>Firmware path</strong> — BIOS, ROM, UEFI, firmware-only limits</summary>

- [Firmware lineage](FIRMWARE.md)
- [Version-to-code](VERSION-TO-CODE.md)
- [Test evidence](TEST-EVIDENCE.md)
</details>

<details>
<summary><strong>Research path</strong> — preserve ideas without presenting them as shipped features</summary>

- [Proposals](PROPOSALS.md)
- Root [FIELD-MANUAL.md](../../FIELD-MANUAL.md) is historical context, not a substitute for this pinned audit.
</details>

## Source pin

The branch head inspected was `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf`. Core source blob identities:

| File | Blob SHA |
|---|---|
| `boot/runtime64.asm` | `af6f40af6a3fb96d33a35c47a7012b8951edea5b` |
| `phyllotaxis/omega.asm` | `27b864cde188390eaf378e509c590aef358fcae2` |
| `phyllotaxis/strands/overlord.asm` | `1e72a9cae0bbb3c52dae9c176fa9a98e92d21a47` |
| `Makefile` | `c113c0ece64bdc4d258198cdfc8dfd4d5328fb21` |
| `docs/FIRMWARE.md` | `3ae2a85687a48304dcf4845825dd060ce44e6a34` |
| `docs/WIRELESS.md` | `a838c33992b499ba5ffd3fdca5b0e425821ad609` |

When the branch moves, re-fetch the relevant files and update this pin. Do not silently relabel an old audit as current.
