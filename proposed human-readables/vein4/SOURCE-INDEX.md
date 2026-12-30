# Source index — implementation entry points

This index is arranged by the path an operator or developer should follow: shell/runtime → payload dispatcher → module → build/test artifact.

| Topic | Implementation source | What to inspect |
|---|---|---|
| Runtime entry and mode switch | [boot/runtime64.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm) | Real/protected/long-mode path, shell loop, direct handlers |
| Runtime command dispatch | [boot/runtime64.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm) | Handler order, token comparison, handled return, payload fallback |
| Runtime disk primitives | [boot/runtime64.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/runtime64.asm) | `.disk_read`, `.disk_write`, flush, ATA/BIOS bridge |
| Payload ABI and dispatch | [phyllotaxis/omega.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm) | `HDGLSUB1` header, `sub_boot`, `sub_dispatch`, capture and help |
| Command build gates | [Makefile](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/Makefile) | `HDGL_METAL`, `NO_OVERLORD`, `HDGL_INNER`, `RFOS_FIRMWARE`, `RFOS_UEFI` |
| Hardware census | [basin/hw_gate.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/hw_gate.asm) | PCI/device census, BAR and hardware access gate |
| USB xHCI | [basin/usb_xhci.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/usb_xhci.asm) | Native USB controller path |
| USB EHCI/UHCI | [basin/usb_ehci.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/usb_ehci.asm), [usb_uhci.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/basin/usb_uhci.asm) | Older chipset USB paths |
| Storage transform | [strands/storage.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/storage.asm) | Disk transform and command `disk` |
| BIOS disk service | [strands/bios_store.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/bios_store.asm) | BIOS-backed disk access |
| Block store / SQL | [strands/blocks.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/blocks.asm) | Block store, SQL, persistence |
| Overlord | [strands/overlord.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/overlord.asm) | RTL8168, EtherType, frame parser, seal, remote shell and disk path |
| Wi-Fi lending | [strands/lend.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/lend.asm) | Adapter identification, Linux face, USB controller handoff |
| Wormhole | [strands/wormhole.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/wormhole.asm) | DHCP/ARP/UDP relay, send/fetch, online shell |
| RF ladder | [strands/rf_shell.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/rf_shell.asm) | `rf` shell commands and loop/send/receive path |
| RF modem/carriers | [strands/rf_ladder_modem.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/rf_ladder_modem.asm), [rf_wf.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/rf_wf.asm) | Modulation and waterfall carrier |
| Say/hear | [strands/say.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/say.asm) | Frame format, key, seal/open, sound/cable routes |
| Tunnel | [strands/tunnel.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/tunnel.asm) | `zchg://`, `hdgl://`, serve/name/loop |
| Face stepping | [manifold/face_step.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/manifold/face_step.asm) | Portable real-mode subset, instruction budget, face I/O |
| TempleOS/HolyC | [manifold/face_holyc.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/manifold/face_holyc.asm) | HolyC lowering/execution path |
| TempleOS virtual firmware | [manifold/face_firmware.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/manifold/face_firmware.asm) | Guest BIOS interrupt services |
| ROM firmware | [boot/rfos_rom.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/rfos_rom.asm) | Reset vector and ROM initialization |
| UEFI firmware | [boot/rfos_uefi.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/rfos_uefi.asm) | EFI entry/handoff |
| UEFI framebuffer | [boot/fb_screen.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/boot/fb_screen.asm) | Framebuffer console |
| Firmware tests | [tests/gatefw.sh](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/tests/gatefw.sh), [docs/FIRMWARE.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/FIRMWARE.md) | Test script and recorded outcomes |
| Wireless operator guide | [docs/WIRELESS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/WIRELESS.md) | Driver pack, adapter limits, tested setup |
| Version chronology | [docs/VERSIONS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/VERSIONS.md) | Historical gate narrative |
| Layer map | [docs/LAYER_MAP.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/LAYER_MAP.md) | Module/layer relationships |
| HolyC scripts | [docs/HOLYC_SCRIPTS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/HOLYC_SCRIPTS.md) | Script format and workflow |
| Analog self | [docs/ANALOG-SELF.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/ANALOG-SELF.md) | Historical analog self-test evidence |

## Trace rule

For a command claim, cite all four levels where applicable: runtime parser, payload token dispatch, implementation routine, and build inclusion. A source file being present is not proof that it is linked into every target.
