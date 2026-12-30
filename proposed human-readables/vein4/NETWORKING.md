# Networking and Overlord

## Distinct network paths

A payload `wifi` command, raw-Ethernet Overlord hatch and host-side remote-control tool are different interfaces. The payload dispatcher in [omega.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/omega.asm) routes through conditional paths, including metal and Overlord-conditional sections. The Makefile controls inclusion, including `NO_OVERLORD`.

## Wi-Fi and wired lending

The checked-in [wireless guide](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/WIRELESS.md) describes `wifi hw`, `wifi`, `wifi wired`, `wifi off`, and the `wormhole` follow-on. It describes a Linux guest/adapter-lending design and driver packs carried on the stick. Adapter support is hardware and driver-pack dependent; consult the guide's tested-device and compatibility sections before assuming a NIC works.

## Overlord raw Ethernet

The source header in [overlord.asm](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/phyllotaxis/strands/overlord.asm) identifies RTL8168-specific hardware, EtherType `0x88B5`, remote-shell mailbox, staging buffer, BIOS disk read/write operations and local keyboard closure behavior. The mailbox has a command sequence door, completion sequence, output length, input line and captured output.

These details do not make it a general-purpose authenticated remote-shell service.

## Security boundary

The source header contains a historical statement that the hatch is “not sealed yet,” while the file also contains seal-related state and code. This tension must be resolved by tracing initial boot state, NIC detection/auto-open, frame parser, opcode dispatch, read/write transitions, seal setup/validation/failure paths, local close behavior and `NO_OVERLORD` compilation. Until then, do not describe Overlord as secure, authenticated or encrypted in absolute terms.

## Write authority

Overlord exposes memory and disk operations. Treat remote write capability as high impact. Verify the actual payload and compile-time flags when excluding the hatch; do not rely on remembered build commands.
