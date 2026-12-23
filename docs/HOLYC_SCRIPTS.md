# Josef's HolyC → 𝓛ᵢ(z) scripts: where each one lives in rfOS

Josef handed over these scripts in messages on 2026-12-23: 06:43, 06:50 and 07:36, then 07:49 (edited 08:06) and 08:12 for Print (all times UTC). He asked for them to be "refactored specific to rfOS with good and proper accounting of these scripts kept in the process". This file is that accounting. For each script it gives where it lives now, what changed for rfOS, and why. Nothing of his was copied in unchanged, and nothing was dropped without a reason given here.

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

## Message 4: 07:49, edited 08:06 (Print)

Line 7 of `T:/Demo/Print.HC.Z` is `"%10h?d\n",123456789;`. TempleOS's own source on T: (`Kernel/StrPrint.HC`, `StrPrintJoin`, and `Doc/Print.DD`) shows that in `%10h?d` the `h` is not hex. It starts the "aux number": `h?` picks engineering units (K, M, G, … and m, µ, n, …), `h3` fixes thousands, `h25c` repeats a character 25 times. Hex is `%x` / `%X`, binary `%b`. Everything below follows `StrPrintJoin` step by step, because that is what TempleOS prints.

| His script | Where it lives now | What changed for rfOS, and why |
|---|---|---|
| Notes on `%16h` as hex, and `%b`, `%c`, `%s`, `%n`, `%t` | `hz_fmt` (the pass) and `hz_pfmt` (the gate) in `face_holyc.asm`; `fmt` and `tos_print` in the twin | **Settled by T:**, as he asked in 08:12: `h` is the aux number, so `%16h?n` is a 16-wide `%n` in engineering units. `%t` is not a code in TempleOS; `t` is a flag (truncate to the width). `%T` is time from a CDate. `%s` takes a string pointer, which a cell does not hold. |
| PRINT word layout (byte 1 step/aux, 2 width, 3 precision, 4 target, 5 FMT_SPEC, 6 flags, 7 CRC8) | the PRINT word, opcode 0x17 (see Message 5) | **Kept:** his byte layout. Byte 1 holds the aux number (signed; −128 means `h?`). FMT_SPEC uses his numbers where TempleOS has the code: 0 `%d`, 1 hex (`%x`, and `%X` with his UPPERCASE flag), 2 `%b`, 3 `%c` (`%C` with UPPERCASE), 8 `%u`.<br>**Flags:** his 0x01 zero pad, 0x02 left, 0x04 uppercase, 0x08 newline and 0x10 explicit precision are kept. TempleOS also needs 0x20 comma, 0x40 truncate and 0x80 aux. |
| `lower_print_call` (regex `%(-)?(0)?(\d+)?(?:\.(\d+))?([duhbcsnt])`, string pool) | `Lowering.fmt` in the twin, `hz_fmt` in rfOS | **Changed:** his regex would read `%10h?d` as `%10h` and then the text `?d`. Both parsers now read the format the way `StrPrintJoin` does: `%[-][0][width\|*][.prec\|.*][, t l][h?\|h*\|h[-]n]code`. A `*` takes the next argument, which must be a constant. The literal text between formats is a TEXT word with its bytes after it, as gate9e already did, so no string pool is needed and both parsers emit text in the same order by construction. A plain `%d` stays gate9f's PRINT (0x14), so every gate9f program gives the same words. |
| `pack_print_word` | `pack` in the twin, `hz_emit` in rfOS | **Changed:** the CRC8 is the one every word uses (XOR of bytes 0..6, rotated left 1); his version was the same. |
| `.op_print` NASM (`.fmt_hex`, `.fmt_bin`, `.fmt_dec`, `.fmt_char`, `.fmt_str`, `.fmt_eng`, `.fmt_time`, `.emit_padded`) | `hz_pfmt`, `hz_pdig`, `hz_pnum`, `hz_p10m` in `face_holyc.asm` | **Changed:** the value is the cell's b (the integer part), low 64 bits, read as TempleOS's I64. Padding, `-`, `0`, `,`, `t` and widths follow `sp_out_num` and `sp_out_comma_num`. `%c` prints the I64's bytes lowest first up to a 0, and `h<n>` repeats them. `%h<n>d` and `%h?d` follow `sp_out_eng` and `sp_out_f`; TempleOS does those steps in F64, rfOS does them in exact integers with the x87's rounding (to nearest, ties to even). A value that would need more than 64 bits or 20 places stops the program with that reason. His `.fmt_dec` divided unsigned, so `-42` would have printed as a 20-digit number; `%d` now prints the sign. |
| Parity checklist and `print_formats.hc` | `tests/holyc/print_formats.HC`, `tests/holyc/print_wide.HC`, run by `check.sh` | Both pass: the same words and the same bytes out from rfOS and the twin. 1,800 random formats also agreed byte for byte. |

## Message 5: 08:12 (PRINT at 0x17)

| His fix | Where it lives now | What changed for rfOS, and why |
|---|---|---|
| Move PRINT to 0x17, keep 0x0D..0x16 as gate9f had them | `HZ_PRINTF` (0x17) in `face_holyc.asm`, `"PRINTF": 0x17` in the twin | **Kept as he said.** 0x0D..0x16 are exactly gate9f's. The 0x17 word is named PRINTF in the code because PRINT is already the name of 0x14 (gate9e). A gate9f program lowers to the same words as before; this was checked for every program in `tests/holyc`. |
| Signed `%d`, unsigned `%u` | `hz_pfmt` `.d` / `.u` | **Kept:** `%d` with bit 63 set prints `-` and the magnitude; `%u` prints 64 unsigned bits. `%5d` of −42 gives `  -42`, the same as TempleOS. |
| `%f` with SSE (`cvttsd2si`, `subsd`) | `hz_f64` (literals), `.nf`, `hz_bq` and `hz_pfmt`'s `sp_out_eng` / `sp_out_f` steps in `face_holyc.asm`; `f64_bits`, `f64_parts`, `pf_q`, `pf_eng`, `pf_f` in the twin (gate9h) | **Changed:** no SSE and no x87. An F64 literal such as `12345.0` or `.00123456789` becomes its IEEE bits, rounded to nearest with ties to even, as HolyC's compiler rounds it. The bits sit in the cell's b, the way TempleOS passes an F64 to Print in an I64 slot. `%f` and `%n` take m × 2^x apart and do StrPrintJoin's steps on that exact fraction, with one rounding at the end. TempleOS rounds after each floating multiply as well, so where a step lands exactly on a half, it can show one more in the last place: `%.1f` of 9.95 is 10.0 there and 9.9 here. Values below 2^-76 or above 2^117, infinity, NaN and subnormals stop the program with "past 64 bits". `%e` and `%g` are still not given. |
| `%t` over 99 hours | not taken | TempleOS has no `%t` code (see Message 4). |
| Check against `StrPrint.HC.Z` and `Print.HC.Z` on T: | done | Read from the TempleOS ISO with the same RedSea and LZW code rfOS uses. |
| Road ahead (demos, public telnet, a mesh of cells, the desktop) and what must be tested before outsiders are let in | gate9i: four of the five done | The telnet visitor → ark telnet → cable → H81 → visitor loop ran end to end (see "Visitors on the real loop" below). Port 2323 stays closed until Josef says. |

## exec safety (gate9f)

A visitor's words come from anyone on telnet. Before `exec` was opened to them, `hz_run` gained these checks. Each one is tested in `tests/holyc/world.py`, with 27 checks in all (gate9i added visitors kept apart).

| Risk | Check | Test |
|---|---|---|
| A jump leaves the program | before every fetch, the pc must lie inside the program's words | JMP +100 and JMP −5 both stop with "a word outside the program" |
| The program has no HALT | the same check: running past the last word stops | two NOPs stop the same way |
| A text word runs past the end | TEXT's bytes must fit inside the program | TEXT 200 in a 2-word program stops |
| A loop never ends | 4,000,000 steps for a visitor, 200,000,000 for this machine; each FIRE or WATER turn counts as a step | JMP −1 stops at the limit; a FIRE 1000 / WATER 1000 loop stops after 5,994 words |
| A slot outside the cells | none needed: the slot and the source are bytes, and there are 256 cells | slots 254 and 255 used as source and target |
| A shift out of range | the shift is masked to 0..1023 and done in pieces of at most 63 bits | SCALE 0x7FFF and SHR −1 |
| Bad atoms or too much code | groups of 5 atoms, each inside '!'..'u', each group ≤ 2^32 − 1, at most 1024 bytes, whole 8-byte words | each case refused, and the half-built program discarded |
| A corrupt or unknown word | CRC8 on every word; ops above 0x17 refused | both stop |
| A Print format that needs more than 64 bits or 20 places | PRINT 0x17 stops the program with that reason instead of printing a wrong number | `tests/holyc/print_wide.HC` |

The CRC8 is a check against damage, not against a visitor, since anyone can compute it. The bounds above are what keep a visitor's program in its place.

## Visitors kept apart (gate9i)

Before gate9i every visitor shared one half-sent program and one set of cells, so two visitors sending `exec+` at once mixed their words, and one visitor's `seed` changed another's numbers.

| Risk | Check | Test (`tests/holyc/world.py`) |
|---|---|---|
| Two visitors send `exec+` lines at once | each visitor has a slot of its own for its half-sent program (8 slots, in high memory); `exec` runs only that visitor's words | two programs sent line by line, interleaved, each run whole |
| A visitor's cells changed by another | the cells have an owner; when another visitor (or this machine) runs or seeds, the cells are cleared first, and the visitor who had them is told "your cells were cleared" | a seed, another visitor's run, then the first visitor's run sees cleared cells and the note |
| A ninth visitor pushes out a half-sent program | the visitor who waited longest loses its slot and is remembered (16 at most); its lines are refused up to and including its own `exec`, so a program missing its start never runs | 9 visitors; the one pushed out is refused to its `exec`, then sends a whole program that runs whole |
| A visitor leaves halfway through | `exec-` drops that visitor's half-sent program; ark telnet sends it when a visitor quits, goes or is let go | `exec-` then a whole program runs whole |

## Visitors on the real loop (gate9i)

Run on the H81 with a private secret set on both ends (`say key <secret>` on the H81, `--secret` on ark telnet): ark telnet 0.2 in WSL on this PC, `--hdgl` to a relay on the Windows side of the same PC that puts each frame on the cable to the H81 and back (WSL has no wire of its own; the relay stands in for ark telnet's `--cable`, and passes frames unopened).

- `send_holyc_to_ark.py tests/holyc/fib_768_bench.HC`: all 5 exports came back and decode to Fibonacci numbers F(2), F(182), F(362), F(542) and F(727) exactly.
- Two visitors at once, each sending a 4-line `exec+` program with 29 exports: each got its own 29 numbers, exact, and none of the other's.
- The loop found two faults, both fixed in gate9i: the world line was cut at 95 bytes (tunnel.asm copied the request into the 96-byte header of the answer), so any `exec` line longer than about 73 atoms arrived broken; and an answer was cut at 4 KB, about 12 exports (it is 24 KB now).

Not tested on the real loop: `--cable` from a Linux host wired to the H81 (WSL has no raw access), and the relay between two separate hosts.
