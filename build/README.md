# build: gate9r-r, ready to use

**Fixed after release (27 Dec 2026, one commit on top, nothing rewritten):**
`dna` no longer crashes the shell (it pushed three registers and popped
six); the Ark to the east is no longer lost for a whole boot when its first
read off the stick fails (tried again at the next `world`, and the reason
said); Burn-Stick asks what goes onto the stick as one ticked list and
fetches whatever is ticked and missing from the library (release/LIBRARY.txt:
the build, TempleOS, the wifi pack and its aux in release/wifi, precompiled
ISOs in release/isos), so a rfos-self.exe that Windows Defender quarantined
(Wacatac.B!ml, a false positive) comes back; the one-line installers name
this version; the core rests without faulting on a machine with little memory
(zen_rest's table at 0x0C66000, Rafael's 982c209). Before and after: `boot/runtime64.asm` (dna), `phyllotaxis/basin/zen_rest.asm`, `phyllotaxis/manifold/world.asm`
(wd_ark_load, wd_enter, wd_m_noark), `tools/road/Burn-Stick.ps1`,
`tools/road/Install-Stick.ps1`, `tools/road/install-stick.sh`, `README.md`,
new `release/LIBRARY.txt`, `release/isos/README.md`, `release/wifi/`;
`build/gate9r-r.zip` rebuilt from them (images, rfos-self for Windows and Linux).
SHA-256 of `gate9r-r.zip` before: `cc4d96cc8e42c7df227354b3bcc6069388477e58f3d433bc53b51340b9e405e3`, after: `fd0d6b43fa225073094e369ecda3535f3cde6ebcf73b3496996de8f7285cb926`.

**New in gate9r-r:** the waiting loops run cool. Instead of asking the
keyboard and the network card over and over, the core rests (`hlt`) until
the timer, a key or the network card rings: at the idle prompt, QEMU's host
CPU went from 100% to under 1%. The prompt rests between keys; the hatch
rests after ~80 ms with no frame, and still asks USB every rested turn.
Proven in QEMU (serial and PS/2 keys still answered) and on the X58 (the hatch: ping, read_block, 64 KB reads, about 18.6 rests a second); the H81
not yet. Before and after: gate9r-p plus one commit (b4975cb):
`phyllotaxis/basin/zen_rest.asm` new, hooks in `strands/overlord.asm`,
`omega.asm` (payload header +120 'ZENREST1', +128 zen_rest) and
`boot/runtime64.asm`; nothing merged, no collisions.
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
irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-r/tools/road/Install-Stick.ps1 | iex
```

Linux or macOS (Terminal):

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-r/tools/road/install-stick.sh)"
```

Either one downloads `gate9r-r.zip` from here and the TempleOS ISO from
`release/`, checks both against the SHA-256 written in the script, unpacks them
into `Downloads/rfos-stick-gate9r-r` and makes the stick (on Windows with
`Burn-Stick.ps1`, on Linux and macOS by the script itself, with the same layout).

## By hand

1. Download `gate9r-r.zip` and `release/TempleOS-V5.03.ISO.zip`.
2. Unzip both into one folder.
3. On Windows, in PowerShell, in that folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1
   ```

   On Linux or macOS, use the one line above: it does the same and checks the files.

## What's in gate9r-r.zip

| file | what it is |
|---|---|
| `Burn-Stick.ps1` | makes the stick: rfOS in its own space, a normal drive called RFOS on the rest, and a new private key just for you |
| `READ-ME.txt` | goes on the stick: how to use it |
| `rfos-self.exe` | rfOS in a window on Windows, straight from the stick (double-click it) |
| `rfos-self-linux-x86_64` | the same for Linux |
| `rfos-self-src/` | its source, to build it on macOS or anywhere (`build_posix.sh`) |
| `gate9r-r_full.img` | the rfOS image (40 MB). Its key sectors are empty: Burn-Stick puts your key in |
| `gate9r-r_boot_area_only.img` | its first 1 MB, to update a stick that already has rfOS without erasing it |
| (ovcli) | its source is `rfos-self-src/ovcli.c`; build it with `build.sh` if you want it. The ready-made ovcli.exe is left out: Windows Defender wrongly flags small unsigned tools like it |
| `alpine-drivers.tar.xz` | network, keyboard, mouse, USB and sound drivers for rfOS to borrow |

SHA-256 of `gate9r-r.zip`: `fd0d6b43fa225073094e369ecda3535f3cde6ebcf73b3496996de8f7285cb926`

## Your key

Each stick gets its own key, made on your computer from Windows' own random
source (Linux, macOS: /dev/urandom). A copy goes to `Documents\rfOS key`
(Linux, macOS: `~/rfOS key`), so you can make the stick again with the same key:
`Burn-Stick.ps1 -Key <that file>`, or `KEY=<that file>` in front of the Linux/macOS line. Keep it private. It is never an
admin key: the ark's admin is only the key built into rfOS, and it reaches only
the shared ark, never your own instance.

(c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
