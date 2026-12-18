# HDGL-Substrate-RF — layer-to-symbol map

Audit of the sources this build stitches together, and where each one lands.
Sources: GitHub `stealthmachines/hdgl_router64` (v0.4), `Symbolic-Machine`,
`HDGL-fabric`, `HDGL-golden-dome`, `HDGL-SQL`, `ZCHG-hole`, `hdgl-zero`, and
the archive `josefkulovany.com/demo/8.7.26 - The Commodore (64)/Main repo/
combined-substrate.zip` (water_glyphs2, flash, Universal-Translator, ...).

| Layer | File in this repo | From | Symbols used | Status |
|---|---|---|---|---|
| Boot | `boot/mbr.asm` | hdgl_router64 v0.4 `hdgl_mbr.asm` | MBR → LBA1 at 0x7E00 | unchanged |
| Boot | `boot/stage2.asm` | `hdgl_stage2_router.asm` | A20, E820 → 0x500, COM probe → 0x7FEC, runtime LBA2-65 → 0x8000, `.drive` at 0x7FD7 | unchanged |
| Boot | `boot/runtime64.asm` | `hdgl_router64.asm` | 16→32→64-bit, identity map 1 GB (2 MB pages), no IDT/PIC/rings, Omega graph, `.phi_tick`/`.phi_consensus` at 0x101020, shell | + payload loader (INT 13h ext, LBA 256 → 0x60000), `.sub_boot_hook`, `.sub_shell_hook`, prompt `Router64-RF>` |
| Boot | `boot/hdgl_uefi_stub.asm` | `hdgl_uefi_stub.asm` | BOOTX64.EFI (prefers legacy) | unchanged, built, not part of Gate 1 |
| 0 Ring | `layer0_ring/hdgl.asm` | Symbolic-Machine `symbolic-machine3/hdgl.asm` | `_start`→`sub_ring_init`, `puts`, `putint`, `imul_soft`, `divmod_soft`, `phi_step`, `phi_unstep`, `norm_ab`, `zmul`, `zpow_mod` | unchanged; exit 161 |
| 1 Precision | `layer1_precision/hdgl_float4096_arith.asm` | water_glyphs2 | `.f4096_add`, `.f4096_sub`, `.f4096_cmp`, `.f4096_cmp_sqphi` (213 × u64) | carry fix + equal-compare fix; float64 bridge behind `F4096_INTEGER_ONLY` |
| 2 Field | `layer2_field/field.asm` (new) | spec: `phi_pool_kuramoto.c` UFE functions, `hdgl_analog.hdgl` | `fx_init` (φ = F47/F46, π by Machin series, ln2 series, 2^(2^-i) √ chain, sin table by half-angle chain), `fx_mul`, `fx_isqrt`, `fx_sin`/`fx_cos`, `fx_atan2` (CORDIC), `fx_log2`, `fx_exp2`, `fx_lambda` Λφ, `fx_omega` Ω, `fx_one_eff`, `fx_L` 𝓛ₙ | Gate 2: Q30 integers, no FPU/SSE |
| 3 Lattice | `layer3_lattice/phi_lattice.asm` | Universal-Translator `substrate/` | `phi_lattice_tick(rdi=lattice, rsi=&tick)`, `phi_lattice_consensus(rdi)` → eax LOCK | Gate 2 fix: consensus sums the 128 slots in 64 bits (the 32-bit sum wrapped, so a φ-hash-seeded face could never LOCK). The router's own `.phi_consensus` copy is unchanged |
| 3 Lattice | `layer3_lattice/substrate.asm` | Universal-Translator `substrate/` | STANDALONE / LINKED / METAL; `sub_boot`, `sub_dispatch`, `sub_sys`, `sub_run_layer` | boot section implemented (seed, tick → LOCK) |
| 4 Flash | `layer4_flash/ladder_min.asm` | flash | `_start`→`sub_flash_ladder`; leaves a=r10, b=r11, N=r15 | unchanged |
| 4 Flash | `layer4_flash/seeded_final.asm`, `flash_inf.asm` | flash, flashbottle-formal | `flash_capture` (k, N, r), `resid_finite`, `resid_infinite` | Gate 4: `rf_flash` in `rf_shell.asm` (k, N, r per frame from the L4 seed) |
| 5 Genome | `layer5_genome/phi_pool_kuramoto.asm` (C original kept as spec) | water_glyphs2 | `pp_precompute`, `pp_build_drive`, `pp_step`, `pp_extract`, `pp_kuramoto`, `pp_run` (θ in u32 turns, A and projections in Q16, spin 64-bit) | Gate 2 done. Single-threaded z,y,x order. A_EPS = 1e-9 kept; t_pace ε = 1/65536 |
| 6 Face | `layer6_face/face_operator.asm` (C kept as spec) | Universal-Translator `core/` | `face_realize`, `face_tick`, `face_tick_steps`, `face_tick_observe`, `face_settle`, `face_checkpoint`, `face_genome`, `face_key`, `face_phi_hash`; FaceNode layout `FN_*` | Gate 2 done; tick-for-tick identical to the C (tests/face_ref.c) |
| 6 Face | `layer6_face/dialects/faces.asm` (C dialects kept as reference) | Universal-Translator | C64: `$0326` CHROUT, `$0277` KEYD, `$C6` NDX, `$0400` screen, `$D3/$D6` cursor, `$A0-$A2` jiffy; Alpine: lattice-derived console | Gate 2 done: native asm, no 6502 emulation, no ROMs, no Linux kernel |
| 6 Face | `layer6_face/face_shell.asm` | new | `c64`, `alpine`, `face [settle]`, `genome`, `field`; checks `chk_field`, `chk_face` | Gate 2 |
| 7 Audio DMA | `layer7_audio_dma/hdgl_audio_dma.asm`, `audio_shell.asm` (new) | — | `au_probe` (PCI 0xCF8), `au_map_mmio` (2 MB UC pages above the first GB), `hda_init` (CRST, CORB/RIRB, `hda_verb`, `hda_walk`), `hda_start` (cyclic 4-entry BDL, stream tag 1, 48 k / 44.1 k), `ac97_init`/`ac97_start` (NAM/NABM, VRA, 32-entry BDL), `au_play` (poll LPIB or CIV/PICB inside the `phi_lattice_tick` loop, refill, count underruns), `au_ptt` (MCR RTS+DTR), `au_gen_ladder` (DDS, step 2^24·2^k at 48 kHz) | Gate 3 done |
| 7 Audio in | `layer7_audio_dma/hdgl_audio_dma.asm` | — | `hda_pick_in` (pin config: Line In, else Mic), `hda_route_in` (direct or via one selector/mixer, unmuted), `hda_rec_start` (input stream 0, tag 2), `ac97_rec_start` (record select/gain, mic + line unmute, PCM-in box, LVI kept ahead), `au_record` (polled in the tick loop, hands each recorded stretch to the receiver), `audio pci` (every PCI function; Intel chipset HD Audio disable bit) | Gate 5 done |
| 7 NIC ref | `layer7_audio_dma/hdgl_nic.asm` | HDGL-fabric-0.2 | `.nic_init`, `.nic_tx`, `.nic_rx`, `.nic_tx_zchg` (RCTL 0x8802) | reference |
| 8 RF modem | `layer8_rf_modem/hdgl_delta.asm` (new) | ZCHG-hole `hdgl_delta.c`, `hdgl_atoms.c`, `hdgl_phimix.c`, `hdgl_substrate.c` | `zh_phimix`, `zh_session`, `zh_atom`, `zd_pred`, `zd_encode`, `zd_decode` | Gate 4 done; byte-identical to the C (tests/delta_ref.c) |
| 8 RF modem | `layer8_rf_modem/rf_ladder_modem.asm` (new) | forum /t/437 S0–S6 ladder | `rf_frame`, `rf_gen` (DDS, step 2^(24+k)), `rf_demod_poll`, `rf_goertzel`, `rf_rx_run`, `rf_rx_frame`, `rf_regs` | Gate 4 done |
| 8 RF modem | `layer8_rf_modem/rf_shell.asm` (new) | — | `rf loop`, `rf send`, `rf recv`, `rf get`, `rf regs`, `rf_flash`, `rf_store` (HDGL-SQL via header +64) | Gate 4 done; `rf recv` Gate 5 |
| 8 RF modem | `layer8_rf_modem/hdgl_analog_fabric_radio.hdgl` | golden-dome 02 | Schumann / subharmonic ladder spec | reference |
| 8 RF modem | ladder (S0..S6, f_k = f0·2^k, w_k = Ω(f_k), detector bank) | forum /t/437 posts 27-32 | — | Gate 4. `ladder_mod.py` / `ladder_detect.py` were not found in any repo, archive or forum post; the modem follows the S0–S6 octave ladder described in /t/437 |
| Store | `store/hdgl_store.asm`, `store/hdgl_sql.asm` | HDGL-SQL v0.6 (4e67539) `asm/` | metal module at LBA 2048 → 0xF00000, vector 0xEFF000; runtime64 gets the `sql` command, `.disk_write`, `.disk_flush` (HDGL-SQL's router patch) | Gate 4 done; unchanged |

## Memory map (bare metal)

| Range | Use |
|---|---|
| 0x0500 | E820 map (stage2) |
| 0x1000-0x3FFF | PML4 / PDPT / PD (1 GB identity) |
| 0x4000 | phi-bridge trampoline (`boot` command) |
| 0x7E00 | stage2 (`.drive` 0x7FD7, COM base 0x7FEC) |
| 0x8000-0xFFFF | runtime64 (32 KB) |
| 0x20000, 0x30000 | runtime `cat` / `exec` buffers |
| 0x50000 | phi-bridge mailbox |
| 0x60000-0x6FFFF | substrate payload (layers 0,1,3,4 …), header `HDGLSUB1` |
| 0x101010 / 0x101020 | router64 phi-tick / 128-slot lattice |
| 0x0C00000 | C64 face guest address space (64 KB) |
| 0x0C10000 | soundcard DMA: CORB, RIRB, BDLs; 16 KB ring at 0x0C20000 |
| 0x0C40000 | page tables for MMIO above 1 GB |
| 0x0D00000 | rf receiver capture (≤ 1.5 MB) |
| 0x0EFF000 | HDGL-SQL vector (console, disk read/write/flush) |
| 0x0F00000 | HDGL-SQL module code |
| 0x1000000-0x3DFFFFF | HDGL-SQL store state + arena |
| 0x4000000 | phi_pool basin arrays (~19 MB; `genome` needs ≥ 96 MB RAM) |
| 0x105000 | router64 LAT4096 |
| 0x1FF000 | 64-bit stack |
| 0x200000 | Omega graph |

## Payload header (0x60000)

| Offset | Field |
|---|---|
| +0 | `HDGLSUB1` |
| +8 | `sub_boot` — run every layer check, returns a pass bitmask |
| +16 | `sub_dispatch` — `rsi` = shell line, `eax` = 1 if handled |
| +24 | putc vector, written by runtime64 (`.com1_send`) |
| +32 | payload size |
| +40 | payload's own 128-slot lattice |
| +48 | capture: nonzero → runtime64 hands every shell line to +16 (face mode) |
| +56 | prompt string pointer, or 0 for `Router64-RF> ` |
| +64 | runtime64 writes its `sql` entry here (rsi = `sql …` line); the payload stores rf frames through it |

## Disk layout

| LBA | What |
|---|---|
| 0 / 1 / 2-65 | MBR / stage2 / runtime64 |
| 66 | firmware glyphs |
| 256-383 | substrate payload |
| 2048 | HDGL-SQL module (`build/hdgl_store.bin`) |
| 4096-77831 | HDGL-SQL: sign log length, 8 strands × 4 MiB, `signs.hdgl` |
