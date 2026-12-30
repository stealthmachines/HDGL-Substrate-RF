# Hardware and network field manual

## Network surfaces in the source

### Overlord hatch

Source: `phyllotaxis/strands/overlord.asm`. The implementation identifies a Realtek RTL8168 (PCI 10EC:8168) and uses raw Ethernet EtherType 0x88B5. The source comment identifies the protocol as Josef's Overlord round 19 plus remote shell.

Commands:
- `overlord` — local keyboard opens the hatch; any local key closes it.
- `overlord last` — shows the last boot's hatch log, if retained in RAM.
- `overlord disk` — performs a BIOS disk path read/write/read comparison. It rewrites LBA 0–7 unchanged; this is not a read-only test.
- `overlord write` — widens the hatch to permit writes; the source reports white corners while writing is enabled.
- `overlord seal <secret>` — enables frame tag/sequence checking; source comments say this lasts for the current boot.
- `overlord seal off` — disables the seal.
- `eye open|close|show` — separate eye path, EtherType 0x88B6.

**Security boundary:** the source describes the hatch as unsealed until explicitly sealed. Do not connect it to an untrusted LAN. Local keyboard authority is part of the design; remote frames do not independently open or widen the hatch. A sealed frame check is not equivalent to a general authenticated remote administration design. The root README's claims about LAN reach and sealing must be read with this implementation detail.

### Wireless lending

Source paths: `phyllotaxis/strands/lend.asm`, `wormhole.asm`, `tools/adapter-pack/`, `docs/WIRELESS.md`. The documented rfnet design lends a real adapter to a small Linux face which runs under rfOS stepping; Linux supplies the adapter's driver. The source/help advertises:
```text
wifi
wifi wired
wifi off
wifi hw
wifi help
wifi help N
wifi more
```
The existence of `wifi` does not imply every adapter is supported. Check the hardware IDs against the driver inventory and the exact adapter-pack contents. The Linux face is an optional payload/module, not the native rfOS driver for every Wi-Fi chipset.

### Wormhole

The Makefile defines a `wormhole.bin` module, loaded from disk on first use, with payload symbols generated from the same build. The command `wormhole` is therefore dependent on the module being present in the image/rider layout and a usable NIC path. It is not an unconditional built-in capability of every reduced build.

### USB Ethernet

The top-level help advertises `usb net [ip [ours]]` and the USB code includes EHCI/UHCI/xHCI paths. This is a class-based CDC networking path; do not generalize it to proprietary USB NICs without source support and device testing.

## Offline network diagnosis

1. Identify the physical interface and PCI ID using `hw` and `nic`.
2. Confirm link at the switch/router and host side before changing rfOS.
3. For RTL8168/Overlord, confirm the device ID 10EC:8168 and link status; the source itself prints when the expected NIC is absent.
4. For USB Ethernet, record USB class/subclass/protocol and check whether the device presents CDC networking.
5. For Wi-Fi lending, identify the adapter model and Linux driver support. Keep a second host/adapter available to retrieve the driver pack offline.
6. Keep the hatch closed except during a deliberate maintenance window. Do not enable `overlord write` merely to test link connectivity.

## Host-to-rfOS cable workflow

The hatch is a raw-Ethernet maintenance path, not ordinary IP networking. Its EtherType is 0x88B5. A host tool must implement the matching framing and host-side capture/transmit path; ordinary ping or a browser cannot substitute for the protocol. Do not assume a switch/router will preserve arbitrary raw EtherTypes.

## What is not established

- A generic rfOS Wi-Fi driver stack for all adapters.
- Safe remote firmware flashing.
- A general-purpose firewall or secure remote-admin service.
- Support for all USB Ethernet vendors.
- The analog PHY waveform being programmable by rfOS. The firmware document itself says the line coding is performed by PHY silicon; software can control bytes and timing, not arbitrarily draw the electrical waveform on the cable.
