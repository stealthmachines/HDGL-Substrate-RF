# Evidence register — gate9s-c

This register intentionally records evidence classes rather than collapsing them into a single "works" statement.

| Claim | Source location | Evidence class in repository | Limit |
|---|---|---|---|
| Normal boot image assembled from NASM payload and boot chain | `Makefile`, `boot/mbr.asm`, `boot/stage2.asm`, `boot/runtime64.asm` | Source/build rules | No fresh build executed by this document. |
| Payload at 0x60000, SUB_LBA default 256, 448 sectors | Makefile, runtime64 constants | Source-defined/build layout | Build flags and image revision matter. |
| Runtime delegates unhandled shell lines to payload dispatcher | runtime64 shell and `HDGLSUB1` header in `omega.asm` | Source-defined | Individual command success remains separate. |
| Help branches and command forms | `omega.asm` help strings | Help-advertised | Not proof of reachability or device availability. |
| TempleOS gateless/self/let and mutable rfOS face | `face_step.asm`, `face_holyc.asm`, `face_rfos.asm`, `face_field.asm` | Source-defined | Each mode has different execution semantics; performance and board results vary. |
| TempleOS C: in HDGL-SQL/block store | `face_disk.asm`, storage modules | Source-defined | Persistent media health and successful flush must be verified. |
| Overlord raw Ethernet RTL8168, EtherType 0x88B5 | `strands/overlord.asm` | Source-defined | NIC-specific; security posture depends on seal and local authority state. |
| Overlord hatch unsealed by default in source comments; write requires local command | `overlord.asm` | Source/comment/help | Do not expose to untrusted network. |
| fw0/fw0.1 ROM boot | `docs/FIRMWARE.md`, `boot/rfos_rom.asm` | Repository-reported QEMU | Not demonstrated as real motherboard firmware. |
| Firmware gate checks | `tests/gatefw.sh` | Test-defined; results reported in docs | A script existing is not a current execution. |
| UEFI door checks | `tests/gateuefi.sh`, `boot/rfos_uefi.asm` | Test-defined | Need exact run log and firmware/VM profile. |
| HolyC lowering and visitor isolation | `face_holyc.asm`, `tools/holyc_to_lz.py`, `tests/holyc/` | Source/test-defined; docs report parity | Telnet port and external loop constraints remain. |
| Analog self measurement | `docs/ANALOG-SELF.md`, historical reference gate9r-t | Historical/reported | Not a gate9s-c measurement unless repeated at this ref. |
| Wireless adapter lending | `docs/WIRELESS.md`, `strands/lend.asm`, adapter pack | Repository-reported / source-defined | Driver support and adapter model matter. |
| Local LLM control of rfOS | No implemented authenticated agent protocol established in current source | Not established | Root field manual describes a proposed protocol, not current feature. |
| Firmware writing to motherboard/card ROM | Firmware doc says no flash write in documented work | Not established / explicitly not done | Never infer from ROM boot support. |

## Required record for every new claim

Record: exact ref/commit; path and symbol; build flags and target; artifact SHA-256; test command; full output; emulator profile or board model; whether the result is repeatable; known exclusions. If one field is missing, lower the claim's evidence class rather than filling it with inference.
