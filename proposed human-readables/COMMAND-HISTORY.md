# Command history and dispatch model

## Two dispatch layers

The BIOS/runtime shell in `boot/runtime64.asm` has its own command-handler chain. The substrate payload is identified by the `HDGLSUB1` header in `phyllotaxis/omega.asm`; runtime64 writes callback pointers into that header and invokes `sub_dispatch` for delegated lines. The payload dispatcher has further routes to face, disk, hardware, radio and optional strand handlers.

Consequences:
- A command may be runtime-owned or payload-owned.
- A command may be help-advertised but unavailable when a build flag removes its module.
- A handler may recognize a prefix and then reject the requested operation due to missing device/module/state.
- A module can be present in source but loaded from disk only on first use.

## Current help tree

The compiled top-level help strings enumerate:
- faces;
- moire;
- screen;
- disks;
- hardware;
- hatch;
- lattice;
- radio;
- keys;
- console;
- games.

The full command spellings and their descriptions are in [Command reference](COMMAND-REFERENCE-DRAFT.md). The exact help strings are in `phyllotaxis/omega.asm` near `hp_top`, `hp_faces`, `hp_moire`, `hp_disks`, `hp_hw`, `hp_hatch`, `hp_lat`, `hp_radio`, `hp_keys`, `hp_games`, `hp_con`, and `hp_scr`.

## Recognition is not successful execution

The only safe progression for documenting a command is:
1. locate the help string;
2. locate the top-level dispatcher comparison;
3. follow the handler call;
4. check whether the target is compiled into the relevant build;
5. identify required device/module/state;
6. locate a test or recorded run;
7. classify the evidence.

This prevents the common error of presenting a help menu as an exhaustive, working interface.

## Safety classifications

- **Read-oriented:** `help`, `info`, `hw`, `nic`, `uart`, `audio`, `vmx`, `cat S` (still verify implementation).
- **Potentially stateful:** face save/restore, SQL commands, drop operations, field step/save/poke, TempleOS disk operations.
- **Code execution:** `exec S`, TempleOS program execution, HolyC visitor `exec`.
- **Authority widening:** `overlord write`, `overlord seal off`, hatch/eye open.
- **Destructive/irreversible outside the OS:** any flash write or firmware replacement.

Do not infer that a command is safe because it is short or because it appears under a diagnostics heading.
