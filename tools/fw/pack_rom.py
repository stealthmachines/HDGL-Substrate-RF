#!/usr/bin/env python3
# LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
# their original licensing. All other files at time of publication of this
# repo remain property of ZCHG.org persuant but not limited to -
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# This repo does not have the authority to usurp its parent licensing, that
# of
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
"""pack_rom.py: lay out rfOS's 1 MiB firmware ROM (boot/rfos_rom.asm).

  0x00000  runtime64 built with -DRFOS_FIRMWARE   (copied to 0x8000)
  0x10000  the payload                              (copied to 0x60000)
  0xFE000  the reset block, reset vector at 0xFFFF0

usage: pack_rom.py out.rom runtime64_fw.bin substrate.bin rfos_rom_top.bin payload_room
"""
import sys

out, rt, sub, top, room = sys.argv[1:6]
room = int(room, 0)
rom = bytearray(b"\xFF" * 0x100000)
r = open(rt, "rb").read()
s = open(sub, "rb").read()
t = open(top, "rb").read()
if len(r) > 0x10000:
    sys.exit("runtime64_fw.bin is over 64 KiB")
if len(s) > room or 0x10000 + room > 0xFE000:
    sys.exit("payload does not fit the ROM")
if len(t) != 0x2000:
    sys.exit("reset block must be exactly 8 KiB")
rom[0:len(r)] = r
rom[0x10000:0x10000 + len(s)] = s
rom[0xFE000:0x100000] = t
open(out, "wb").write(rom)
print(f"  rom: {out} (runtime {len(r)} B, payload {len(s)} B of {room}, reset vector at 0xFFFFFFF0)")
