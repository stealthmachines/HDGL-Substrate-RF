# Architecture — source-derived map

## Runtime and payload are separate command layers

- `boot/runtime64.asm` establishes the runtime and owns direct shell handlers, keyboard/serial input, console output, disk primitives and the payload hook.
- `phyllotaxis/omega.asm` is the substrate payload. Its header exports `sub_boot` and `sub_dispatch`; runtime calls the boot hook and offers shell lines to the dispatcher.

The payload header begins with `HDGLSUB1`. Fields include boot hook +8, dispatch hook +16, output callback +24, payload size +32, payload lattice +40, capture flag +48, prompt pointer +56, SQL entry +64, key source +72, hardware gate +80 and auxiliary keyboard sink +88.

Sources: [runtime64.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm) · [omega.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm).

## BIOS-loaded runtime path

The runtime source implements this broad sequence:

1. 16-bit entry at physical `0x8000`.
2. BIOS extended disk read for the substrate payload unless `RFOS_FIRMWARE` is defined.
3. 32-bit protected-mode transition and page-table construction.
4. Enable PAE, EFER.LME and paging; far jump to 64-bit code.
5. Establish 64-bit segments and stack.
6. Initialize runtime lattice/security state and boot sequence.
7. Call `kernel_init`, `sub_boot_hook`, then `hdgl_shell`.
8. Idle with `hlt` if shell returns.

The initial page-table code builds one PD with 512 2-MiB entries: a 1-GiB identity map. This is not the ROM firmware's physical RAM probe.

## Payload hand-off

The payload base is `SUB_BASE = 0x60000`. The payload header contains magic and function pointers. The dispatcher contract is `rsi` = shell line; `eax=1` = handled. Capture/face routing and metal, inner and hosted compile paths also affect dispatch.

## Hardware I/O gate

Runtime macros `GIN`, `GOUT` and word/string variants route port operations through the payload callback at `SUB_BASE+80` when nonzero; otherwise the raw port path is used. Source comments say the payload sets this hook after its census. This does not prove every device operation is virtualized or safe.

## Build variants

The Makefile uses `HDGL_METAL`, `NO_OVERLORD`, `RFOS_FIRMWARE` and `RFOS_UEFI`. A feature in the default metal image must not automatically be assigned to ROM, UEFI, hosted, inner or `NO_OVERLORD` builds. See [version/build matrix](VERSION-TO-CODE.md).

## Source-defined address map

| Address | Role |
|---|---|
| `0x1000–0x3FFF` | Runtime page-table setup |
| `0x4000` | Phi-bridge trampoline (runtime comments) |
| `0x7E00` | Stage2; drive byte at `0x7FD7` |
| `0x7FEC` | COM base hand-off |
| `0x8000` | Runtime entry |
| `0x20000` | `cat` one-sector buffer |
| `0x30000` | `exec` 16-sector load buffer |
| `0x60000` | Substrate payload |
| `0x1FF000` | Runtime stack |
| `0x200000` | Omega graph region |

This is not a complete map of every device allocation or build variant.
