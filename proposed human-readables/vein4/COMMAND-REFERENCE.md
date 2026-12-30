# Command reference — parser and handler first

**Source pin:** `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf` · **Primary sources:** [runtime64.asm](../../boot/runtime64.asm), [omega.asm](../../phyllotaxis/omega.asm).

## Command planes

The runtime checks direct handlers. If a handler does not claim a line, the runtime can offer it to the substrate payload dispatcher. Payload `help` is an advertisement layer; it does not prove every command exists in every build.

## Direct runtime handlers confirmed at the pin

| Command | Handler behavior | Side effects / caution |
|---|---|---|
| `ls` | Token match; prints fixed string; returns handled | Not a directory enumeration |
| `sectors` | Token match; prints fixed string; returns handled | Not a sector scanner |
| `cat N` | Parses decimal; `.disk_read` count 1 to `0x20000`; prints 32 × 16-byte hex rows | Raw sector read, not a filesystem viewer |
| `exec N` | Parses decimal; reads 16 sectors to `0x30000`; calls `0x30000` | Executes disk bytes in runtime privilege context |
| `reset` | Clears 1024 qwords at `0x200000`, resets PCI node pointer and reruns boot sequence | Not a machine reboot; clears runtime graph state |
| `sql ...` | Checks payload presence and delegates to substrate SQL entry or standalone module path | Persistent storage effects depend on statement/backend |

## Expandable command details

<details>
<summary><strong>cat N</strong> — one-sector hexadecimal reader</summary>

The handler skips the command token, parses a decimal number, calls `.disk_read` with `rcx=1` and `rdi=0x20000`, then prints 512 bytes as 32 rows of 16 bytes. It reads a raw sector; it does not resolve filenames or filesystems.
</details>

<details>
<summary><strong>exec N</strong> — raw sector-code loader and call</summary>

The handler reads 16 sectors into `0x30000` and performs `call 0x30000`. This is not a sandbox, executable-format loader or authenticated package manager. Treat it as arbitrary code execution. Never use it on unknown or untrusted sectors.
</details>

<details>
<summary><strong>ls / sectors</strong> — recognized fixed-output handlers</summary>

Both direct runtime handlers match the word, print a fixed string, set `eax=1` and return. They do not enumerate a filesystem or disk geometry in those handlers.
</details>

## Payload commands

The payload dispatcher is `sub_dispatch` in [omega.asm](../../phyllotaxis/omega.asm). It can route through face capture, Overlord/Wormhole/adapter paths or the normal payload command tree. The payload help tree includes categories such as faces, storage, hardware, lattice/substrate, networking, radio/audio and guest faces. Each command must be traced to its token table and implementation under the relevant compile-time guards.

## Overlord disk operation

The Overlord source comment for `overlord disk` describes reading LBA 0, writing it back unchanged, reading again and comparing. It is therefore a write-back test, not read-only inspection. See [networking](NETWORKING.md).

## Operational rule

Use `help` to discover names, then inspect the exact handler and build conditions. Do not run `exec`, `overlord disk`, remote write operations or storage mutation commands as exploratory probes.
