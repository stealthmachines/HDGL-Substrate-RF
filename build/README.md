# build: gate9s-c, ready to use

**New in gate9s-c:** the team's work in one version. gate9s-b (gate9s-a,
Donatello's minute checkpoints, Leonardo's carry and HDA), Rafael's ark hatch
(`overlord` in the ark; the wormhole at LBA 1392, 64 sectors), and the fw0.1
line: rfOS as the machine's own firmware (rfos.rom, Analog QEMU 2.0) and the
UEFI door (BOOTX64.EFI on the stick's 0xEF partition at LBA 131072), whose
payload keeps every symbol where the BIOS payload has it, so the modules on
the stick serve both. The burner fetches the wifi pack from the net-packs
shelf on josefkulovany.com by its recipe, with archive.org as the mirror.

From gate9r-z:

**New in gate9r-z:** every wait runs Josef's vantage of zero (zchg.org 1074,
1099): while the prompt waits for a key or the hatch for a frame, the core
runs zen_orbit in its own registers, FIRE (a,b) -> (a+b, a) with the exact
WATER inverse every step, and folds the run into the one Omega every 65536
steps. Nothing halts and nothing is switched off. The fabric on this network,
distributed relay step 1 (`fab`), with no VPS carrying it. Analog QEMU 2.0 as
wizard item 11. `overlord boot write|read|off`, kept on the stick and changed
only at its own keyboard. A hatch never answers another hatch's reply. The
stick's table is one exFAT entry from 8 GB, and the burner never lets the
fetched build lay an older burner over itself. The wifi core is gate9r-j's
pack; the Proxmox pack stays as the fallback (`wifi-pmx`).

From gate9r-t: on the X58 (ICH10, with a NEC USB 3 card) the USB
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
irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/Install-Stick.ps1 | iex
```

Linux or macOS (Terminal):

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-z/tools/road/install-stick.sh)"
```

Either one downloads `gate9r-z.zip` from here and the TempleOS ISO from
`release/`, checks both against the SHA-256 written in the script, unpacks them
into `Downloads/rfos-stick-gate9r-z` and makes the stick (on Windows with
`Burn-Stick.ps1`, on Linux and macOS by the script itself, with the same layout).

## By hand

1. Download `gate9r-z.zip` and `release/TempleOS-V5.03.ISO.zip`.
2. Unzip both into one folder.
3. On Windows, in PowerShell, in that folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1
   ```

   On Linux or macOS, use the one line above: it does the same and checks the files.

## What's in gate9r-z.zip

| file | what it is |
|---|---|
| `Burn-Stick.ps1` | makes the stick: rfOS in its own space, a normal drive called RFOS on the rest, and a new private key just for you |
| `READ-ME.txt` | goes on the stick: how to use it |
| `rfos-self.exe` | rfOS in a window on Windows, straight from the stick (double-click it) |
| `rfos-self-linux-x86_64` | the same for Linux |
| `rfos-self-src/` | its source, to build it on macOS or anywhere (`build_posix.sh`) |
| `gate9r-z_full.img` | the rfOS image (40 MB). Its key sectors are empty: Burn-Stick puts your key in |
| `gate9r-z_boot_area_only.img` | its first 1 MB, to update a stick that already has rfOS without erasing it |
| (ovcli) | its source is `rfos-self-src/ovcli.c`; build it with `build.sh` if you want it. The ready-made ovcli.exe is left out: Windows Defender wrongly flags small unsigned tools like it |
| `alpine-drivers.tar.xz` | network, keyboard, mouse, USB and sound drivers for rfOS to borrow |

SHA-256 of `gate9r-z.zip`: `90a51705d6ce706d273f9a0ed46f4871cf25e66ad8c7801179986f26d30d17f3`

## Your key

Each stick gets its own key, made on your computer from Windows' own random
source (Linux, macOS: /dev/urandom). A copy goes to `Documents\rfOS key`
(Linux, macOS: `~/rfOS key`), so you can make the stick again with the same key:
`Burn-Stick.ps1 -Key <that file>`, or `KEY=<that file>` in front of the Linux/macOS line. Keep it private. It is never an
admin key: the ark's admin is only the key built into rfOS, and it reaches only
the shared ark, never your own instance.

(c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
