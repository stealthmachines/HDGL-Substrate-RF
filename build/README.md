# build: gate9r-m, ready to use

**New in gate9r-m:** `cores` runs cool, in wu wei form (FIRE, WATER, EARTH
and WIND, each in its own 768-bit Z[phi] cell, checked every step, folded into
the one Omega every 65536 steps), and `picture omega [secs]` shows the live
Omega on the graphics card as a Spiral8 field, 640x480 in 16 colours, with no
driver; each frame writes only what changed, and nothing when Omega is still.

**Quickest way:** you don't need this folder by hand. Plug in a USB stick
(16 GB or more, it is erased) and paste the one line for your computer.

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-m/tools/road/Install-Stick.ps1 | iex
```

Linux or macOS (Terminal):

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-m/tools/road/install-stick.sh)"
```

Either one downloads `gate9r-m.zip` from here and the TempleOS ISO from
`release/`, checks both against the SHA-256 written in the script, unpacks them
into `Downloads/rfos-stick-gate9r-m` and makes the stick (on Windows with
`Burn-Stick.ps1`, on Linux and macOS by the script itself, with the same layout).

## By hand

1. Download `gate9r-m.zip` and `release/TempleOS-V5.03.ISO.zip`.
2. Unzip both into one folder.
3. On Windows, in PowerShell, in that folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1
   ```

   On Linux or macOS, use the one line above: it does the same and checks the files.

## What's in gate9r-m.zip

| file | what it is |
|---|---|
| `Burn-Stick.ps1` | makes the stick: rfOS in its own space, a normal drive called RFOS on the rest, and a new private key just for you |
| `READ-ME.txt` | goes on the stick: how to use it |
| `rfos-self.exe` | rfOS in a window on Windows, straight from the stick (double-click it) |
| `rfos-self-linux-x86_64` | the same for Linux |
| `rfos-self-src/` | its source, to build it on macOS or anywhere (`build_posix.sh`) |
| `gate9r-m_full.img` | the rfOS image (40 MB). Its key sectors are empty: Burn-Stick puts your key in |
| `gate9r-m_boot_area_only.img` | its first 1 MB, to update a stick that already has rfOS without erasing it |
| (ovcli) | its source is `rfos-self-src/ovcli.c`; build it with `build.sh` if you want it. The ready-made ovcli.exe is left out: Windows Defender wrongly flags small unsigned tools like it |
| `alpine-drivers.tar.xz` | network, keyboard, mouse, USB and sound drivers for rfOS to borrow |

SHA-256 of `gate9r-m.zip`: `f50b61fef7a23469544f4baabeee67b42e624f9c218f8a0491d2676f5a5bd5e9`

## Your key

Each stick gets its own key, made on your computer from Windows' own random
source (Linux, macOS: /dev/urandom). A copy goes to `Documents\rfOS key`
(Linux, macOS: `~/rfOS key`), so you can make the stick again with the same key:
`Burn-Stick.ps1 -Key <that file>`, or `KEY=<that file>` in front of the Linux/macOS line. Keep it private. It is never an
admin key: the ark's admin is only the key built into rfOS, and it reaches only
the shared ark, never your own instance.

(c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
