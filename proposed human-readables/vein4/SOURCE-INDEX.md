# Source index — implementation entry points

| Topic | Source | Inspect |
|---|---|---|
| Runtime entry/mode transition | [boot/runtime64.asm](../../boot/runtime64.asm) | Real/protected/long-mode path, memory map, shell |
| Runtime command parser | [boot/runtime64.asm](../../boot/runtime64.asm) | Direct handlers, token parser, dispatcher fallback |
| Payload dispatcher | [phyllotaxis/omega.asm](../../phyllotaxis/omega.asm) | Header, `sub_boot`, `sub_dispatch`, help |
| Hardware gate | [runtime64.asm](../../boot/runtime64.asm), [omega.asm](../../phyllotaxis/omega.asm) | `GIN/GOUT`, payload gate pointer |
| Overlord | [phyllotaxis/strands/overlord.asm](../../phyllotaxis/strands/overlord.asm) | RTL8168, EtherType, frame parser, remote shell, disk |
| ROM firmware | [boot/rfos_rom.asm](../../boot/rfos_rom.asm) | Reset vector and firmware initialization |
| UEFI firmware | [boot/rfos_uefi.asm](../../boot/rfos_uefi.asm) | EFI entry and handoff |
| UEFI framebuffer | [boot/fb_screen.asm](../../boot/fb_screen.asm) | Framebuffer console |
| Build graph | [Makefile](../../Makefile) | Targets, defines, artifact composition |
| Firmware evidence | [docs/FIRMWARE.md](../../docs/FIRMWARE.md) | QEMU results and physical limitations |
| Wireless workflow | [docs/WIRELESS.md](../../docs/WIRELESS.md) | Driver lending, adapter identification, tests |
| Version narrative | [docs/VERSIONS.md](../../docs/VERSIONS.md) | Historical chronology |
| Layer map | [docs/LAYER_MAP.md](../../docs/LAYER_MAP.md) | Layer/module relationships |
| HolyC scripts | [docs/HOLYC_SCRIPTS.md](../../docs/HOLYC_SCRIPTS.md) | HolyC face/script path |
| Analog self | [docs/ANALOG-SELF.md](../../docs/ANALOG-SELF.md) | Historical analog self-test evidence |

## Reproducibility

The core blob identities are in [README.md](README.md). If a linked source changes, re-audit the corresponding claim instead of assuming it remains true.
