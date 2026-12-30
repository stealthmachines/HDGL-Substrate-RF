# Storage, sectors and execution

## Three separate interfaces

1. Raw disk sector access in runtime, including `cat N` and `exec N`.
2. Substrate disk and SQL modules reached through payload dispatch/runtime vectors.
3. Persistent face or guest storage, whose semantics belong to that face/store implementation.

A raw sector number is not a filename. SQL is not raw sector access.

## Runtime `cat N`

At the pinned source, `.sh_cmd_cat` parses a decimal argument, calls `.disk_read` with count 1 and destination `0x20000`, then prints 512 bytes as 32 rows of 16 hexadecimal bytes. This is a raw one-sector dump, not filesystem file viewing.

## Runtime `exec N`

At the pinned source, `.sh_cmd_exec` parses a decimal argument, reads 16 sectors into `0x30000`, then calls address `0x30000`. This executes disk-provided machine code in the runtime's privilege context. It is not sandboxed or authenticated. Do not use on unknown sectors.

## `ls` and `sectors`

The direct runtime handlers match the command word and print fixed strings. They do not enumerate files or disk sectors in those handlers.

## Disk safety

The handlers pass parsed values to `.disk_read`. Before using arbitrary sector values on real media, inspect the complete parser and disk primitive for bounds, error handling and overflow behavior at the exact build revision. Do not assume invalid or out-of-range values are rejected unless source demonstrates it.

For writes, identify physical device mapping, LBA range, sector count, source buffer, read-back verification and partial-write failure behavior.

## SQL module

The runtime SQL handler checks payload presence. In the standalone runtime path it checks the `HSQL` marker at `0xF00000`, checks for a legacy ATA channel, and uses the disk-module vector path. The source comment places the module at LBA 2048 in the described layout. Verify module artifact and layout for the actual build.

## Overlord disk test

The Overlord source comment for `overlord disk` describes reading LBA 0, writing it back unchanged, reading again and comparing. It is a write-back test, not read-only inspection. Do not run against media whose boot sector must remain untouched.
