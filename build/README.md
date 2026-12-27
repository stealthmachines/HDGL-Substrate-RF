# build: gate9r-t, ready to use

**New in gate9r-t:** on the X58 (ICH10, with a NEC USB 3 card) the USB
keyboard and mouse are rfOS's own from boot, with no PS/2 keyboard: the EHCI
taken first and the boot stick served by rfOS (its transfer descriptors laid
out the 64-bit way the chip reads them), then the UHCI. The stick wizard: a
ticked list of what goes onto the stick, fetched from release/LIBRARY.txt
(TempleOS, the wifi pack written as the `wifi` rider at burn time, the
auxiliary drivers; Proxmox Backup Server brought by you), with -Skip / -Only.
`dna` no longer kills the shell; the Ark east loads again if the first read
missed. The wormhole makes a fresh key each session (only the admin's is
kept), and quit gives the network card back its own address. `card`: a
strand of Omega in the display card's own memory; `share on|off`: the idle
share is yours to permit. No machine signature goes out over the tunnel.

From gate9r-p: rfOS's own USB layer for older machines (the X58's
ICH10 among them). `usb ehci` takes the EHCI controllers from the firmware
and serves the boot stick itself; `usb uhci` takes the UHCI controllers and
reads USB keyboards and mice itself, with no PS/2 keyboard needed. Both run
cool: a schedule only while there is work. `wifi`: the network's key is
typed as dots and never kept; `exit` as well as `quit`; a USB wifi adapter
lent on Intel xHCI machines (the T3U Plus); the wifi pack's core and its
auxiliary drivers (docs/WIRELESS.md), as riders outside this zip.
From gate9r-n: `picture omega [secs]` writes only what changed.
From gate9r-m: `cores` runs cool, in wu wei form (FIRE, WATER, EARTH and WIND,
each in its own 768-bit Z[phi] cell, checked every step, folded into the one
Omega every 65536 steps), and `picture omega` shows the live Omega on the
graphics card as a Spiral8 field, 640x480 in 16 colours, with no driver.

**Quickest way:** you don't need this folder by hand. Plug in a USB stick
(16 GB or more, it is erased) and paste the one line for your computer.

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-t/tools/road/Install-Stick.ps1 | iex
```

Linux or macOS (Terminal):

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-t/tools/road/install-stick.sh)"
```

Either one downloads `gate9r-t.zip` from here and the TempleOS ISO from
`release/`, checks both against the SHA-256 written in the script, unpacks them
into `Downloads/rfos-stick-gate9r-t` and makes the stick (on Windows with
`Burn-Stick.ps1`, on Linux and macOS by the script itself, with the same layout).

## By hand

1. Download `gate9r-t.zip` and `release/TempleOS-V5.03.ISO.zip`.
2. Unzip both into one folder.
3. On Windows, in PowerShell, in that folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1
   ```

   On Linux or macOS, use the one line above: it does the same and checks the files.

## What's in gate9r-t.zip

| file | what it is |
|---|---|
| `Burn-Stick.ps1` | makes the stick: rfOS in its own space, a normal drive called RFOS on the rest, and a new private key just for you |
| `READ-ME.txt` | goes on the stick: how to use it |
| `rfos-self.exe` | rfOS in a window on Windows, straight from the stick (double-click it) |
| `rfos-self-linux-x86_64` | the same for Linux |
| `rfos-self-src/` | its source, to build it on macOS or anywhere (`build_posix.sh`) |
| `gate9r-t_full.img` | the rfOS image (40 MB). Its key sectors are empty: Burn-Stick puts your key in |
| `gate9r-t_boot_area_only.img` | its first 1 MB, to update a stick that already has rfOS without erasing it |
| (ovcli) | its source is `rfos-self-src/ovcli.c`; build it with `build.sh` if you want it. The ready-made ovcli.exe is left out: Windows Defender wrongly flags small unsigned tools like it |
| `alpine-drivers.tar.xz` | network, keyboard, mouse, USB and sound drivers for rfOS to borrow |

SHA-256 of `gate9r-t.zip`: `0bd0b18451285a0703b2c33146f5747ce42c5accda4a6fe2e4f246f3f5385da5`

## Your key

Each stick gets its own key, made on your computer from Windows' own random
source (Linux, macOS: /dev/urandom). A copy goes to `Documents\rfOS key`
(Linux, macOS: `~/rfOS key`), so you can make the stick again with the same key:
`Burn-Stick.ps1 -Key <that file>`, or `KEY=<that file>` in front of the Linux/macOS line. Keep it private. It is never an
admin key: the ark's admin is only the key built into rfOS, and it reaches only
the shared ark, never your own instance.

(c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
