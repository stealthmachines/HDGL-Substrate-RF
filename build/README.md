# build: gate9r-l, ready to use

**Fixed after release (27 Dec 2026, one commit on top, nothing rewritten):**
gate9r-l was published with gate9r-k's build and names (its README and both
one-line installers fetched gate9r-k); it now has its own `build/gate9r-l.zip`
built from this branch, and they name gate9r-l (`build/gate9r-k.zip` is kept as
it was). Below, the notes up to gate9r-k's are as they were.
`dna` no longer crashes the shell (it pushed three registers and popped
six); the Ark to the east is no longer lost for a whole boot when its first
read off the stick fails (tried again at the next `world`, and the reason
said); Burn-Stick asks what goes onto the stick as one ticked list and
fetches whatever is ticked and missing from the library (release/LIBRARY.txt:
the build, TempleOS, the wifi pack and its aux in release/wifi, precompiled
ISOs in release/isos), so a rfos-self.exe that Windows Defender quarantined
(Wacatac.B!ml, a false positive) comes back; the one-line installers name
this version. Before and after: `boot/runtime64.asm` (dna), `phyllotaxis/manifold/world.asm`
(wd_ark_load, wd_enter, wd_m_noark), `tools/road/Burn-Stick.ps1`,
`tools/road/Install-Stick.ps1`, `tools/road/install-stick.sh`, `README.md`,
new `release/LIBRARY.txt`, `release/isos/README.md`, `release/wifi/`;
`build/gate9r-l.zip` rebuilt from them (images, rfos-self for Windows and Linux).
SHA-256 of `gate9r-l.zip` before: `47704102acdd61090603ab8acd58f03c1bcd530b790809e6a81c4e9278bf9139`, after: `7f484633ca55773f46b265dbc5afa673d2376b5bc9fe14396f1f4366b47293bc`.

**Quickest way:** you don't need this folder by hand. Plug in a USB stick
(16 GB or more, it is erased) and paste the one line for your computer.

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-k/tools/road/Install-Stick.ps1 | iex
```

Linux or macOS (Terminal):

```sh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9r-k/tools/road/install-stick.sh)"
```

Either one downloads `gate9r-k.zip` from here and the TempleOS ISO from
`release/`, checks both against the SHA-256 written in the script, unpacks them
into `Downloads/rfos-stick-gate9r-k` and makes the stick (on Windows with
`Burn-Stick.ps1`, on Linux and macOS by the script itself, with the same layout).

## By hand

1. Download `gate9r-k.zip` and `release/TempleOS-V5.03.ISO.zip`.
2. Unzip both into one folder.
3. On Windows, in PowerShell, in that folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Burn-Stick.ps1
   ```

   On Linux or macOS, use the one line above: it does the same and checks the files.

## What's in gate9r-k.zip

| file | what it is |
|---|---|
| `Burn-Stick.ps1` | makes the stick: rfOS in its own space, a normal drive called RFOS on the rest, and a new private key just for you |
| `READ-ME.txt` | goes on the stick: how to use it |
| `rfos-self.exe` | rfOS in a window on Windows, straight from the stick (double-click it) |
| `rfos-self-linux-x86_64` | the same for Linux |
| `rfos-self-src/` | its source, to build it on macOS or anywhere (`build_posix.sh`) |
| `gate9r-k_full.img` | the rfOS image (40 MB). Its key sectors are empty: Burn-Stick puts your key in |
| `gate9r-k_boot_area_only.img` | its first 1 MB, to update a stick that already has rfOS without erasing it |
| `ovcli.exe` | talks to an rfOS machine over the Overlord hatch on your own cable |
| `alpine-drivers.tar.xz` | network, keyboard, mouse, USB and sound drivers for rfOS to borrow |

SHA-256 of `gate9r-k.zip`: `7f484633ca55773f46b265dbc5afa673d2376b5bc9fe14396f1f4366b47293bc`

## Your key

Each stick gets its own key, made on your computer from Windows' own random
source (Linux, macOS: /dev/urandom). A copy goes to `Documents\rfOS key`
(Linux, macOS: `~/rfOS key`), so you can make the stick again with the same key:
`Burn-Stick.ps1 -Key <that file>`, or `KEY=<that file>` in front of the Linux/macOS line. Keep it private. It is never an
admin key: the ark's admin is only the key built into rfOS, and it reaches only
the shared ark, never your own instance.

(c) ZCHG.org: https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
