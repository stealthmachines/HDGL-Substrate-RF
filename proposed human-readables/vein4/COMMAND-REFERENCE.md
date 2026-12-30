# Command reference — complete dispatch surface at the audit pin

**Implementation revision:** `a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf`  
**Primary source:** [boot/runtime64.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm) · [phyllotaxis/omega.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm)  
**Build authority:** [Makefile](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/Makefile)

This page distinguishes three things that are often conflated: a token recognized by the runtime, a token routed by the payload dispatcher, and a token printed in help. A command may be advertised but shadowed by an earlier runtime handler.

## 1. How a line is dispatched

The shell first checks the direct runtime handlers in `boot/runtime64.asm`. A handler returns `eax=1` when it claims the line. If none claims it, the runtime can pass the line to the payload hook at `SUB_BASE+16` (`sub_dispatch` in `phyllotaxis/omega.asm`). The payload's own dispatcher then checks compile-time gates and command words.

**Consequence:** payload help is not proof that a payload handler receives a command. The runtime's direct handlers take precedence. This is especially important for `strand`, `glyph`, `dna`, `tree`, `b4096`, `xform`, `cat`, `exec`, `ls` and `sectors`.

## 2. Direct runtime command handlers

Implementation locations: [runtime command call chain, lines 1490–1618](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm#L1490-L1618); [handler bodies, lines 1824–2996](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm#L1824-L2996); [console commands, lines 4916–5009](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm#L4916-L5009).

These are matched before payload dispatch in the audited runtime.

| Command | Actual handler behavior | Important boundary |
|---|---|---|
| `omega [N]` | No argument prints the Omega graph; decimal N prints node N at `0x200000 + N×128`. | The handler parses a decimal index; inspect bounds before supplying arbitrary values. |
| `tick` | Calls `.omega_tick`, advances the epoch through `.phi_advance`, prints completion and graph. | Mutates runtime lattice/epoch state. |
| `dn` | Calls `.analog_summary`. | Summary operation. |
| `aphase` | Prints phase header and reports Pluck or LOCK/Wu state based on `[0x101000]`. | Reports the runtime state field; not a general phase explorer. |
| `ps` | Prints tick/consensus fields and fixed GOI/GUZ values. | Not a process-list implementation. |
| `uptime` | Prints the qword at `0x101010` as phi ticks. | Runtime counter, not wall-clock uptime. |
| `wave` | Iterates eight slots from `[0x10100C]`, but overwrites the extracted nibble with the literal character `0` before printing; then prints the aggregate qword in hex. | The per-slot glyphs are currently literal zeroes, not a faithful nibble display. |
| `info` | Prints CPUID data, memory value, PCI-child count and NIC count. | Uses census structures at fixed addresses. |
| `phi` | Walks 16 root slots and prints populated entries. | Fixed root range. |
| `ls` | Prints a fixed string and returns handled. | Not a directory listing. Payload cannot receive this token. |
| `sectors` | Prints a fixed string and returns handled. | Not a sector enumeration. Payload cannot receive this token. |
| `cat N` | Parses decimal N, reads one sector to `0x20000`, prints 512 bytes as 32 rows of 16-byte hex. | Raw sector dump; no filename or filesystem lookup. |
| `exec N` | Parses decimal N, reads 16 sectors to `0x30000`, calls `0x30000`. | Executes raw disk bytes in the runtime's privilege context; no sandbox. |
| `reset` | Zeroes 1024 qwords from `0x200000`, resets PCI node pointer and reruns `.hdgl_boot_sequence`. | Reinitializes graph/boot sequence; not a hardware reboot. |
| `help [topic]` | If payload is present, calls `sub_dispatch` for the help tree; otherwise prints flat runtime help. | Help text advertises names; see payload/runtime shadowing below. |
| `strand` | Prints fixed `strand` response and returns handled. | No argument parsing or strand lookup in this handler; shadows payload's advertised `strand N`. |
| `glyph N S` | Parses N and S; rejects N>63 or S>4; writes state at node offset +16 and sets transform marker at +56. | Mutates node state. |
| `dna` | Runs CPUID leaf 0 and prints vendor string plus fixed 64-bit label. | This handler is CPUID-oriented, not a full hardware genome dump. |
| `tree` | Walks the root node's child chain and prints each node. | Traverses the linked root children. |
| `b4096 N` | Parses N (0–63), reads the node qword and emits four characters derived from successive 12-bit chunks; each emitted character is computed from the low byte of that chunk. | Do not treat this output as a complete 12-bit-per-digit representation or a generic file codec. |
| `advance` | Calls `.lk_advance`; reports epoch ratchet and invalidation. | Mutates key/epoch state. |
| `attest` | Calls `.lk_commit` into a 32-byte stack buffer and prints 32 bytes as hex. | Advances/commits the PCR-like chain according to the linked implementation. |
| `cap NAME` | Calls `.lk_cap` with the remaining input and prints 32 bytes as hex. | Produces a capability token; no access-control effect should be inferred without the consumer path. |
| `seal TEXT` | Calls `.phi_stream_seal` on the remaining line and prints the sealed bytes as hex. | Requires nonempty text; key state is runtime-defined. |
| `unseal HEX` | Parses pairs of hex characters, calls `.phi_stream_open`, prints plaintext only on success. | Supply valid hex produced by the matching seal/key context. |
| `boot [N]` | Builds a phi-bridge mailbox and transfers through the trampoline; default drive value is `0x81` when argument parses as zero. | Chainloads; not a harmless inspection command. |
| `nic` | Lists detected NIC vendor/device IDs, bus/device/function field and type lookup. | Reflects the runtime NIC census. |
| `uart` | Lists detected serial-port base values. | Reflects the runtime UART census. |
| `xform N` | Parses N (0–63) and reports transform type from node offset +56. | Read/report operation; unknown markers are reported as ID. |
| `sql ...` | If payload exists, routes to payload SQL. Without payload, checks/loads `HSQL` module at `0xF00000` from LBA 2048 onward and installs console/disk vectors. | Standalone module path checks for legacy IDE/ATA; storage operations are persistent. |
| `reboot` | Writes back caches, pulses keyboard-controller reset, tries chipset reset, then last-resort fault reset. | Physical machine reset. |
| `halt` | Disables interrupts and loops on `hlt`. | Stops CPU execution; power cycle to leave. |
| `cls` / `clear` | Clears console via `.sb_top`. | Display only. |
| `history` | Runtime command history is available through the shell's history path; up/down recall is implemented in the input loop. | Secret input is deliberately excluded from history. |

<details>
<summary><strong>High-risk runtime commands</strong> — do not use as exploratory probes</summary>

- `exec N`: reads 16 sectors and directly calls the loaded address.
- `boot [N]`: constructs a handoff mailbox and transfers control.
- `glyph N S`, `tick`, `reset`, `advance`, `attest`: mutate runtime or cryptographic state.
- `sql ...`: may write persistent storage.
- `reboot` and `halt`: terminate the current operating session.
</details>

## 3. Payload dispatcher command inventory

Implementation location: [sub_dispatch, lines 957–1310](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm#L957-L1310); [command tokens and help tree, lines 1528–1685](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm#L1528-L1685).

The following names are checked by `sub_dispatch` in `phyllotaxis/omega.asm`. The table records the actual dispatch target and compile-time guard. It is not a claim that every target was exercised in this audit.

| Command / token | Dispatch target | Compile-time condition |
|---|---|---|
| `help [branch]` | `sub_help` | General payload |
| `hw [claim|release kbd]` | `hw_cmd` | General payload |
| `usb [watch|ehci|uhci|net ...]` | `usb_cmd` | General payload |
| `disk [check N]` | `st_cmd` | `!NO_OVERLORD` |
| `identity` | `ph_cmd` | `!NO_OVERLORD` |
| `cores` | `cr_cmd` | General payload |
| `card ...` | `cs_load` | `HDGL_METAL && !NO_OVERLORD` |
| `share ...` | `cs_load` | `HDGL_METAL && !NO_OVERLORD` |
| `overlord ...` | `ov_cmd` | `!NO_OVERLORD` |
| `eye ...` | `eye_cmd` | `!NO_OVERLORD` |
| `sql ...` | `bs_sql` | `!NO_OVERLORD`; `inner_sql` under `HDGL_INNER` |
| `vmx ...` | `vmx_cmd` | `HDGL_METAL` |
| `moire ...` | `moire_cmd` | General payload |
| `c64` | `fs_enter(face_c64)` | General payload |
| `alpine` | `fs_enter(face_alp)` | General payload |
| `face [settle]` | `fs_face_cmd` | General payload |
| `genome [h|hw]` | `fs_genome_cmd` | General payload |
| `field` | `chk_field` | General payload |
| `audio` | `as_audio_cmd` | `HDGL_METAL` |
| `rf ...` | `rf_cmd` | General payload |
| `zchg://...`, `hdgl://...` | `tn_get` | General payload |
| `tunnel ...` | `tn_cmd` | General payload |
| `senses ...` | `se_cmd` | `HDGL_METAL && !NO_OVERLORD` |
| `picture ...` | `pi_cmd` | `HDGL_METAL && !NO_OVERLORD` |
| `drop ...` | `dr_cmd` | `HDGL_METAL && !NO_OVERLORD` |
| `say ...` | `say_cmd` | General payload |
| `hear ...` | `hear_cmd` | `HDGL_METAL` |
| `ring` | `chk_ring` | General payload |
| `f4096` | `chk_f4096` | General payload |
| `lattice` | `chk_lattice` | General payload |
| `flash` | `chk_flash` | General payload |
| `substrate` | `sub_boot` | General payload |
| `world` | `wd_enter` | `HDGL_METAL && !NO_OVERLORD` |
| `wormhole` | `wm_load` | `HDGL_METAL && !NO_OVERLORD` |
| `wifi ...` | `ld_load` | `HDGL_METAL && !NO_OVERLORD` |
| `view ...` | `view_cmd` | `HDGL_METAL && !NO_OVERLORD` |
| `games` / `game` | `games_cmd` | `HDGL_METAL && !NO_OVERLORD` |

## 4. Advertised names that are not separate top-level dispatcher branches

The help tree includes useful subcommands and aliases. They are parsed inside the parent command, not as independent top-level commands:

- `moire templeos ...`, `moire rfos ...`, `moire templeos holyc ...`: `moire_cmd` then face-specific parser.
- `wifi hw|help|more|wired|off`: `wifi` handler `ld_load`.
- `overlord seal|disk|last|write|close`: `ov_cmd` / Overlord state machine.
- `eye open|close|show`: `eye_cmd`.
- `sql open|put|get|del|begin|end|stat|close|...`: SQL parser/module.
- `rf cal|send|get|loop|regs`: `rf_cmd`.
- `say key|loop`: `say_cmd`.
- `tunnel serve|name|mic|loop`: `tn_cmd`.
- `wormhole quit|exit|send|fetch|give|admin...`: active wormhole line handler.
- `view console|templeos|rfos|split|up|down|live`: `view_cmd`.

## 5. Important help/runtime discrepancies

1. `help disks` advertises `ls | sectors` as disk layout, but direct runtime handlers claim both tokens and print fixed output. They never reach a payload disk handler.
2. `help lattice` advertises `strand N`, but direct runtime `strand` prints a fixed response and claims the line. The payload's strand implementation is therefore not reached through this top-level command at this revision.
3. `dna` is described in payload help as a hardware genome view, but the direct runtime handler prints CPUID vendor information and a fixed label. Use `genome` for the payload genome path.
4. `cat` and `exec` are direct runtime sector operations. The old nearby source comment calls a group of handlers “stubs,” but that comment is stale for these two: the actual handlers read sectors, and `exec` calls the loaded code.
5. Help lists `audio`, `vmx`, `hear`, `world`, `wifi`, `wormhole`, Overlord and several device commands without expressing all build guards. The compile-time conditions above are part of command availability.

## 6. Module entry points

| Feature family | Implementation entry |
|---|---|
| Core dispatch/help/moire | [omega.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm) |
| Hardware census and I/O gate | [basin/hw_gate.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/hw_gate.asm) |
| USB controllers | [basin/usb_xhci.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/usb_xhci.asm), [usb_ehci.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/usb_ehci.asm), [usb_uhci.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/usb_uhci.asm) |
| Storage and disk | [strands/storage.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/storage.asm), [strands/bios_store.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/bios_store.asm), [strands/blocks.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/blocks.asm) |
| Overlord hatch | [strands/overlord.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/overlord.asm) |
| Wi-Fi adapter lending | [strands/lend.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/lend.asm) |
| Wormhole / relay | [strands/wormhole.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/wormhole.asm) |
| RF modem | [strands/rf_shell.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/rf_shell.asm), [strands/rf_ladder_modem.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/rf_ladder_modem.asm), [strands/rf_wf.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/rf_wf.asm) |
| Sealed say/hear | [strands/say.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/say.asm) |
| zchg/hdgl tunnel | [strands/tunnel.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/tunnel.asm) |
| TempleOS/HolyC face | [manifold/face_holyc.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/manifold/face_holyc.asm), [manifold/face_step.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/manifold/face_step.asm) |
| TempleOS firmware face | [manifold/face_firmware.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/manifold/face_firmware.asm) |

## 7. Safe discovery procedure

1. Identify the exact image and build family.
2. Use `help` only to discover advertised names.
3. Check whether a direct runtime handler shadows the name.
4. Check `sub_dispatch` and its compile-time guards.
5. Follow the selected handler into its module.
6. Identify read/write/execute/network side effects before running it.
7. Preserve full output and exact artifact identity when testing.

Do not use `exec`, raw disk writes, Overlord write mode, SQL mutation, or physical firmware flashing as exploratory tests.
