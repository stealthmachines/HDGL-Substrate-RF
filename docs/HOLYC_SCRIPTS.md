# Josef's HolyC → 𝓛ᵢ(z) scripts: where each one lives in rfOS

Josef handed over these scripts in three messages on 2026-12-23: 06:43, 06:50 and 07:36 (all times UTC). He asked for them to be "refactored specific to rfOS with good and proper accounting of these scripts kept in the process". This file is that accounting. For each script it gives where it lives now, what changed for rfOS, and why. Nothing of his was copied in unchanged, and nothing was dropped without a reason given here.

Two rules shaped every change:

- **rfOS takes no Python and no third-party code.** His Python is now host tools (`tools/`), and the OS side is assembly in the faces.
- **Every HolyC operation has to give its exact result.** Wherever his script stood in for an operation with something else, the stand-in was replaced. The one example is `x = 4` lowered to FIRE ×4.

Files:

- `phyllotaxis/manifold/face_holyc.asm` is the pass and the gate inside rfOS.
- `tools/holyc_to_lz.py` is its host twin: it produces the same words and its reference run is exact.
- `tools/send_holyc_to_ark.py` is the telnet client.
- `tests/holyc/` holds the checks: `check.sh` and `world.py`.

## Message 1: 06:43

| His script | Where it lives now | What changed for rfOS, and why |
|---|---|---|
| `holyc_to_lz.py` v1 (line by line, regex) | `tools/holyc_to_lz.py` (host twin), and `hz_lower` in `face_holyc.asm` (the same pass in assembly, inside rfOS) | **Kept:** his word layout (op, step, int16 param, slot, z, flags, CRC8 of bytes 0..6 rotated left 1), his opcodes 0x00..0x08 and 0xFF, his z modes, slot 253 as ORACLE_GATE, and his `if`/`while` lowering into BRANCH/LOOP with a JMP back.<br>**Changed:** his regex per line was replaced by a tokenizer and an expression parser, so `a = b * (c + 3)` and statements across lines lower correctly. `x = n` and `x += n` no longer stand for n FIRE steps, because FIRE multiplies by φ and the result would not be the HolyC result. LDI, LDH and ADDI now load and add exact integers. FIRE and WATER are reached as `Fire(x, n)` and `Water(x, n)`. `FileRead("T:…")` became `moire templeos holyc T:/<path>`, which reads TempleOS's real disk (RedSea inside its ISO, `.Z` expanded with TempleOS's own LZW). That replaces a hash of the name standing in for a sector. |
| `holyc_to_lz.py` v2 | the same two files | v2's additions were folded in the same way. The twin and the assembly pass are checked against each other word for word (`tests/holyc/check.sh`). |
| `lz_gate_step.asm` (64-bit) | `hz_run` in `face_holyc.asm` | Its fetch, CRC8 check, field decode and dispatch are kept as written. The cells were widened to 768 bits (next row). |
| `lz_gate_step.asm` (768-bit, unrolled ADC/SBB) | `hz_run` and its `hz_o_*` handlers | **Kept:** his 12-qword cells (a at +0, b at +96, 192 bytes each) and his unrolled FIRE (ADD + 11 ADC) and WATER (SUB + 11 SBB).<br>**Changed:** the overflow test checks the signed limit (`jo` on the top limb) instead of the carry, because HolyC values can be negative and rfOS holds them in two's complement. His ORACLE check became a norm check: each FIRE or WATER step must flip the sign of N = b² + ab − a². That is a real property of the step (N(φ) = −1). |
| BRANCH / LOOP / JMP handlers | `hz_o_branch`, `hz_o_jmp` | His signed int16 jump counted in words from the next word is kept. LOOP's fixed exit test (a ≥ 21) became a real HolyC condition: CMP and CMPI set the condition, and BRANCH and LOOP read it. Since gate9f, every jump target is checked to lie inside the program (see "exec safety" below). |

## Message 2: 06:50

| His script | Where it lives now | What changed for rfOS, and why |
|---|---|---|
| `wind_export_4096` and `wind_export_cell` (NASM) | `hz_wind` and `hz_o_export` in `face_holyc.asm` | **Kept as written:** 4 chunks of 3 qwords, 16 twelve-bit limbs per chunk via SHRD, uint16 little-endian with the least limb first, and a then b in one 256-byte pair.<br>**Changed:** only the register use, to fit the dispatcher. |
| Python `Float4096` snapshot loader | `unpack_zphi4096_response` in `tools/send_holyc_to_ark.py`, and `wind_cell` in the twin (the reverse direction) | His Horner decode in base 4096 is kept. The decoded value is now read as signed (a result of 2^768 − v is −v), because rfOS holds negative values in two's complement. |
| `lz_gate_step.asm` with EXPORT 0x09 and the 768-bit MULX EARTH norm | EXPORT is `hz_o_export` (opcode 0x09) | **Kept:** his opcode number 0x09 and his opcode table from 0x00 to 0x0C.<br>**Not taken:** the EARTH check N_E − N_φ = 2a² (three 1536-bit MULX products per step). That equation is an identity: it holds for every a and b, so it can only catch a fault in the multiplier, never in the gate step. The norm sign check above tests the step itself. The 1.5 KB of products would also not fit: rfOS's payload is 191,752 of 196,608 bytes. |
| `holyc_to_lz.py` with `Export(var)` and `DocPrint` | `tools/holyc_to_lz.py` and `hz_lower` | `Export(x);`, `WindExport(x);` and `DocPrint("%Z", x);` each give one EXPORT word, with the stream tag (exports so far) in param, as his script did. `disasm_bytecode` and `emit_bytecode` exist under his names. |
| SAY1 export ring (16 × 256 bytes) | `hz_ring` (a 4 KB page in rfOS's high bss), `hz_ringw` | **Kept:** 16 slots of 256 bytes, and the producer index advanced on each EXPORT.<br>**Changed:** each export is also shown at once as `ZPHI4096:<atoms>`. What a command shows already travels back to a visitor (next section), so no separate drain loop is needed. |
| `holyc_to_lz.py` with multi-variable expressions | folded into the twin's and the pass's expression parser | His COPY, ADD_CELL and SUB_CELL are opcodes 0x0A, 0x0B and 0x0C, with the source slot in byte 1 exactly as his `pack_gate_word` does. rfOS's own extra operations moved up to 0x0D..0x16 so that his numbers stay his: LDI, LDH, ADDI, MUL, NEG, CMP, CMPI, PRINT, SHR, TEXT. MUL and CMP also take their source in byte 1, by the same rule. Aliasing (`a = b - a`) is handled by temporary slots. |
| COPY / ADD_CELL / SUB_CELL handlers (NASM) | `hz_o_mov`, `hz_o_add`, `hz_o_sub` | **Kept:** his unrolled 12-limb ADD/ADC and SUB/SBB.<br>**Changed:** the source comes from byte 1 (his `movzx r15d, ah`), and overflow is signed (`jo`), for the same reason as FIRE. |
| `say1_overlord_tx.asm` (ring → 0x88B5 frame) | not a new file: rfOS's say and tunnel code already does this | rfOS already had it: say seals frames with phimix, and on the cable it sends EtherType 0x88B5, kind 0x5A. The world's answer to `Q hdgl://world <visitor> <line>` is whatever the command prints, cut into `A i/m` parts. A ZPHI4096 line therefore reaches the visitor through that path. A second sealer and framer would duplicate it. |

## Message 3: 07:36

| His script | Where it lives now | What changed for rfOS, and why |
|---|---|---|
| Atom alphabet notes, `encode_atoms85` and the `maketrans` shim | `encode_atoms85` and `decode_atoms85` in `tools/send_holyc_to_ark.py`, and `hz_zphi` / `hz_a85` in `face_holyc.asm` | **Kept:** standard Ascii85 ('!'..'u', 4 bytes big-endian per group of 5) with 'z' expanded to '!!!!!', so 256 bytes are always 320 atoms. His shim is in place with the table set to the standard one.<br>**Why the standard table:** ark telnet's `hdgl_atoms.c` holds his 85 sound atoms (5 gates × 17), not a text table. rfOS's decoder also accepts 'z'. |
| Why telnet fits | ark telnet as it is | No code. It already maps one telnet line to one `Q hdgl://world` say frame, which is how gate9f reaches the gate. |
| `say1_overlord_rx.asm` (frame parser, `seed` / `exec` / `run`) | `hz_wcmd`, `hz_seed`, `hz_exec`, `hz_resrun` in `face_holyc.asm`, called from the world (`world.asm`) | **Kept as his commands:** `seed <hex a> <hex b>` (cell 0 = aφ + b, zero-extended, shown back as ZPHI4096); `exec <atoms>` (at most 1024 bytes = 128 words, whole 8-byte words, then run on the lattice, with exports sent back); `run` (the resident program, which is the last one lowered by `moire templeos holyc`).<br>**Not rewritten:** his frame parsing, unsealing and peer-MAC capture. rfOS already opens say frames on the cable and the sound links, and already runs a visitor's line in the world as that visitor (`wd_visit`).<br>**Added for rfOS:** a say frame holds 227 bytes, and ark telnet cuts a visitor's line at 203 characters. A program longer than 19 words therefore comes as `exec+ <atoms>` lines and a last `exec <atoms>`, which rfOS joins before running. A visitor's cells are kept between lines, so a `seed` is still there for the `exec` that follows (his design). Visitor ids stay hex, as ark telnet writes them. |
| `send_holyc_to_ark.py` | `tools/send_holyc_to_ark.py` | **Kept:** his client, with the same arguments and output.<br>**Changed:** it imports `lower_holyc`, `emit_bytecode` and `disasm_bytecode` from the twin, splits long programs into `exec+` / `exec` lines, and refuses programs over 128 words. It shows values as signed aφ + b. His parity line is kept under the name "decode parity" because, being an identity, it checks the decoding. |
| `fib_768_bench.hc` | `tests/holyc/fib_768_bench.HC` | His five checkpoints and step counts are kept (steps 2, 182, 362, 542, 727). `ladder += 180` became `Fire(ladder, 180)`, because in rfOS `+=` adds. His seed (1, 1) is 1 followed by two FIRE steps. Checked exactly: the five exports are (F_n, F_n−1). F_727 is 504 bits, so 42 of the 64 limbs are non-zero (his note estimated 43). |

## exec safety (gate9f)

A visitor's words come from anyone on telnet. Before `exec` was opened to them, `hz_run` gained these checks. Each one is tested in `tests/holyc/world.py`, with 22 checks in all.

| Risk | Check | Test |
|---|---|---|
| A jump leaves the program | before every fetch, the pc must lie inside the program's words | JMP +100 and JMP −5 both stop with "a word outside the program" |
| The program has no HALT | the same check: running past the last word stops | two NOPs stop the same way |
| A text word runs past the end | TEXT's bytes must fit inside the program | TEXT 200 in a 2-word program stops |
| A loop never ends | 4,000,000 steps for a visitor, 200,000,000 for this machine; each FIRE or WATER turn counts as a step | JMP −1 stops at the limit; a FIRE 1000 / WATER 1000 loop stops after 5,994 words |
| A slot outside the cells | none needed: the slot and the source are bytes, and there are 256 cells | slots 254 and 255 used as source and target |
| A shift out of range | the shift is masked to 0..1023 and done in pieces of at most 63 bits | SCALE 0x7FFF and SHR −1 |
| Bad atoms or too much code | groups of 5 atoms, each inside '!'..'u', each group ≤ 2^32 − 1, at most 1024 bytes, whole 8-byte words | each case refused, and the half-built program discarded |
| A corrupt or unknown word | CRC8 on every word; ops above 0x16 refused | both stop |

The CRC8 is a check against damage, not against a visitor, since anyone can compute it. The bounds above are what keep a visitor's program in its place.
