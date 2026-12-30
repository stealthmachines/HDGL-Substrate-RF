# Canonical rules and evidence

## Authority order

For implementation claims, use this order:

1. Exact source at the pinned commit: executable instructions, parser branches, call targets, data structures and compile-time conditions.
2. Build graph at the same commit: whether source is included in a named artifact and under which defines.
3. Tests and recorded outputs: what was exercised, on which emulator or physical machine.
4. Release manifest and artifact hashes: what was packaged.
5. Project documentation: useful explanation, subordinate to source for behavior.
6. Historical notes, research and proposals: context, not proof of current implementation.

A comment can be stale or broad. Follow the actual branch, call, memory access and return path.

## Evidence vocabulary

| Label | Establishes | Does not establish |
|---|---|---|
| Source-defined | Implementation exists in inspected source | Inclusion or successful execution |
| Advertised | Help/documentation names a feature | Functioning handler |
| Recognized | Parser matches a token | Correct or complete behavior |
| Build-included | Build graph includes source under stated defines | Build success |
| Build-verified | Named build completed | Runtime correctness |
| QEMU-tested | Named test ran under named QEMU setup | Physical behavior |
| Hardware-tested | Named physical system was exercised | General compatibility |
| Release-identified | Artifact and hash are identified | Every feature works |
| Historical | Evidence belongs to earlier revision | Presence at current head |
| Proposed | Design exists as a plan | Implementation |
| Unresolved | Evidence cannot settle the claim | Permission to infer |

## Canonical claim checklist

Every material claim should identify source file and routine, compile-time guards, build target, relevant test or artifact, side effects and limits. For commands, record parser, argument parsing, handler, downstream dispatcher and side effects.

## Bounded negative claims

Prefer “this handler prints fixed text and returns handled” or “no implementation was found in the inspected path” over repository-wide “not implemented.” A search of one file does not establish absence from the repository.

## Important runtime correction

A broad comment in `boot/runtime64.asm` groups `ls/cat/exec/sectors` under “stub handlers.” The following code disproves that blanket label:

- `ls`: matches token, prints fixed text.
- `sectors`: matches token, prints fixed text.
- `cat`: parses a decimal argument, reads one sector to `0x20000`, prints 512 bytes as hexadecimal.
- `exec`: parses a decimal argument, reads 16 sectors to `0x30000`, calls that address.

Thus `cat` and `exec` are source-defined operations, not stubs. Their input safety and disk bounds must be examined separately. See [commands](COMMAND-REFERENCE.md) and [storage](STORAGE.md).
