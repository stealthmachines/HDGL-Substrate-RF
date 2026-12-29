#!/usr/bin/env python3
# LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain
# their original licensing. All other files at time of publication of this
# repo remain property of ZCHG.org persuant but not limited to -
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
# This repo does not have the authority to usurp its parent licensing, that
# of
# https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
"""make_rider.py: Analog QEMU 2.0 as one rider, build/analog-qemu.zip.

The rider holds rfOS's firmware ROM (gate fw0) and what it takes to start it
in QEMU on Windows, Linux or macOS. It goes on the stick like any rider:

    copy analog-qemu.zip into  Deploy World Computer\\isos\\  and run drop-iso.cmd
    in rfOS:  drop analog-qemu.zip
    back off the stick:  drop-iso.cmd -Take analog-qemu.zip

The core image doesn't change and nothing is written to any board's flash.
The zip is built the same byte for byte from the same ROM (fixed times,
fixed order), so its SHA-256 can be checked against the one in the repo.

    python3 -I tools/fw/make_rider.py build/analog-qemu.zip build/rfos.rom [release/LIBRARY.txt]

With the library list as a third argument, the rider is also copied to
release/fw/analog-qemu.rider (the same bytes; named .rider so the stick
wizard keeps it whole instead of unpacking it) and its line in the list,
`analog-qemu`, gets the new SHA-256. That line is what puts Analog QEMU 2.0
in Burn-Stick's numbered list (one item more, e.g. 1-11 instead of 1-10),
and every version from gate9r-x on keeps it.
"""
import hashlib
import sys
import zipfile

LICENSE = (
    "LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain their "
    "original licensing. All other files at time of publication of this repo remain "
    "property of ZCHG.org persuant but not limited to - "
    "https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440 "
    "This repo does not have the authority to usurp its parent licensing, that of "
    "https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440"
)

RUN_CMD = r"""@echo off
rem Analog QEMU 2.0: rfOS as the machine's own firmware, started in QEMU.
rem Windows. Nothing is written to any disk or flash chip. Close the window to stop.
set "Q="
for %%p in (qemu-system-x86_64.exe) do if not "%%~$PATH:p"=="" set "Q=%%~$PATH:p"
if not defined Q if exist "%ProgramFiles%\qemu\qemu-system-x86_64.exe" set "Q=%ProgramFiles%\qemu\qemu-system-x86_64.exe"
if not defined Q if exist "%ProgramFiles(x86)%\qemu\qemu-system-x86_64.exe" set "Q=%ProgramFiles(x86)%\qemu\qemu-system-x86_64.exe"
if not defined Q if exist "%USERPROFILE%\scoop\shims\qemu-system-x86_64.exe" set "Q=%USERPROFILE%\scoop\shims\qemu-system-x86_64.exe"
if not defined Q (
  echo QEMU was not found. Install it from https://www.qemu.org/download/
  echo ^(or: winget install SoftwareFreedomConservancy.QEMU^), then run this again.
  pause
  exit /b 1
)
"%Q%" -bios "%~dp0rfos.rom" -m 1024 -name "Analog QEMU 2.0 (rfOS fw0)" %*
""".replace("\n", "\r\n")

RUN_SH = """#!/bin/sh
# Analog QEMU 2.0: rfOS as the machine's own firmware, started in QEMU.
# Linux, macOS (Intel or Apple silicon), BSDs, WSL: any POSIX sh.
# Nothing is written to any disk or flash chip. Close the window to stop.
here=$(cd "$(dirname "$0")" && pwd)
q=
for c in qemu-system-x86_64 /opt/homebrew/bin/qemu-system-x86_64 \
         /usr/local/bin/qemu-system-x86_64 /opt/local/bin/qemu-system-x86_64 \
         /usr/bin/qemu-system-x86_64 /usr/libexec/qemu-kvm \
         qemu-system-x86_64.exe "/mnt/c/Program Files/qemu/qemu-system-x86_64.exe"; do
  if command -v "$c" >/dev/null 2>&1; then q=$(command -v "$c"); break; fi
  if [ -x "$c" ]; then q=$c; break; fi
done
if [ -z "$q" ]; then
  echo "QEMU was not found. Install it, then run this again:"
  echo "  Debian/Ubuntu: sudo apt install qemu-system-x86"
  echo "  Fedora:        sudo dnf install qemu-system-x86"
  echo "  Arch:          sudo pacman -S qemu-system-x86"
  echo "  macOS:         brew install qemu   (or MacPorts: sudo port install qemu)"
  echo "  FreeBSD:       pkg install qemu"
  exit 1
fi
rom=$here/rfos.rom
case "$q" in *.exe) command -v wslpath >/dev/null 2>&1 && rom=$(wslpath -w "$rom");; esac
exec "$q" -bios "$rom" -m 1024 -name "Analog QEMU 2.0 (rfOS fw0)" "$@"
"""

RUN_COMMAND = """#!/bin/sh
# Analog QEMU 2.0 on macOS: double-click this in Finder (it runs run.sh).
cd "$(dirname "$0")" && exec sh ./run.sh "$@"
"""

README = """Analog QEMU 2.0 (rfOS gate fw0), a rider
=========================================

What it is: rfOS as the machine's own firmware. rfos.rom is a 1 MiB ROM.
QEMU runs it in place of a BIOS, so the first instruction after power-on is
rfOS's own. rfOS then sets up the RAM map, the PCI devices, the text screen
(with TempleOS's font) and the keyboard itself, and comes up at its
prompt. There's no SeaBIOS and no VGA BIOS under it.

Start it, on any OS that runs QEMU (the same rfos.rom everywhere; QEMU
runs it with no VT-x/KVM/HVF needed, so x86 and ARM hosts alike):
  Windows:            double-click run.cmd   (QEMU on PATH, in Program Files, or scoop)
  macOS:              double-click run.command, or: sh run.sh   (Homebrew or MacPorts QEMU)
  Linux, BSD, WSL:    sh run.sh              (WSL also finds Windows' own QEMU)
  Anything else:      qemu-system-x86_64 -bios rfos.rom -m 1024
  Anything after run.cmd / run.sh goes to QEMU, e.g. with a disk (q35, AHCI):
    run.cmd -M q35 -drive file=hdgl_substrate_rf.img,format=raw,if=none,id=d0 -device ide-hd,drive=d0,bus=ide.0

On a CPU without 64-bit long mode it prints a stop message and writes nothing.

As a rider: copy analog-qemu.zip into Deploy World Computer\\isos\\ and run
drop-iso.cmd. rfOS lists it with `drop`, and drop-iso.cmd -Take analog-qemu.zip
copies it back off the stick. The core stick image is unchanged.

This is QEMU only. Nothing here writes any board's or card's flash chip.

Source: HDGL-Substrate-RF, branch gate9r-x: boot/rfos_rom.asm, `make rom`,
`make rider`, tests/gatefw.sh, docs/FIRMWARE.md.

SHA-256 of each file: SHA256SUMS.

""" + LICENSE + "\n"


def main():
    out, rom_path = sys.argv[1], sys.argv[2]
    rom = open(rom_path, "rb").read()
    if len(rom) != 1 << 20:
        sys.exit("make_rider: rfos.rom must be exactly 1 MiB")
    files = [
        ("README.txt", README.replace("\n", "\r\n").encode()),
        ("rfos.rom", rom),
        ("run.cmd", RUN_CMD.encode()),
        ("run.command", RUN_COMMAND.encode()),
        ("run.sh", RUN_SH.encode()),
    ]
    sums = "".join("%s  %s\n" % (hashlib.sha256(b).hexdigest(), n) for n, b in files)
    files.append(("SHA256SUMS", sums.encode()))
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in files:
            zi = zipfile.ZipInfo("analog-qemu/" + name, date_time=(2026, 12, 28, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = (0o755 if name.endswith((".sh", ".command")) else 0o644) << 16
            z.writestr(zi, data)
    blob = open(out, "rb").read()
    sha = hashlib.sha256(blob).hexdigest()
    print("%s  %s" % (sha, out))
    if len(sys.argv) > 3:
        import os
        lib = sys.argv[3]
        dst = os.path.join(os.path.dirname(lib), "fw", "analog-qemu.rider")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        open(dst, "wb").write(blob)
        lines = open(lib).read().split("\n")
        hit = [i for i, l in enumerate(lines) if l.split()[:1] == ["analog-qemu"]]
        if not hit:
            sys.exit("make_rider: release/LIBRARY.txt has no analog-qemu line")
        f = lines[hit[0]].split(None, 5)
        f[2] = sha
        lines[hit[0]] = "%-9s %-31s %s  %-16s %-5s %s" % tuple(f)
        open(lib, "w").write("\n".join(lines))
        print("%s  %s (and its line in %s)" % (sha, dst, lib))


if __name__ == "__main__":
    main()
