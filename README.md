# HDGL-Substrate-RF

One bare-metal x86-64 image built from the HDGL repos: the Router64 boot
chain (BIOS → long mode, no IDT, no rings), and on top of it the substrate
layers as one flat payload. Built with `nasm` and `ld` only.

### A note before you start

This is a hands-on machine, and the best way into it is still the simple one below: make the stick, boot it, and explore. The notes in this README are the project’s running story; they are worth keeping close to the machine, not replacing with a wall of formal documentation.

When you need the deeper field reference, there is now a **canonical-first manual** alongside the project history. It follows the actual source, separates what is implemented from what is only advertised or proposed, and gives you operator, developer and firmware paths:

- [Open the vein4 field library](proposed%20human-readables/vein4/README.md)
- [Offline field and recovery guide](proposed%20human-readables/vein4/FIELD-GUIDE.md)
- [Command reference](proposed%20human-readables/vein4/COMMAND-REFERENCE.md)
- [Firmware-only builds and lineage](proposed%20human-readables/vein4/FIRMWARE.md)
- [Version-to-code map](proposed%20human-readables/vein4/VERSION-TO-CODE.md)

The manual is a companion to this README, not a replacement for it. The README remains the front door; the manual is there when you need to go deeper.

# Start here: your own rfOS stick

You need a computer (Windows, Linux or macOS) and a USB stick of 16 GB or more.
**Everything on the stick is erased.**

1. Plug in the stick.
2. Paste the one line for your computer and press Enter.

   **Windows** (PowerShell):

   ```powershell
   irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/Install-Stick.ps1 | iex
   ```

   **Linux or macOS** (Terminal):

   ```sh
   sh -c "$(curl -fsSL https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/install-stick.sh)"
   ```

3. Windows: a list shows what goes onto the stick, everything ticked (rfos-self for
   Windows and Linux, its source, the drivers, TempleOS, the wifi pack and its aux, every
   ISO in the library). Type numbers to untick, Enter when it is right. Whatever is
   ticked and not downloaded yet is fetched and checked first; run the line again any
   time to bring the folder to a new choice. The same names work as flags:

   ```powershell
   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/stealthmachines/HDGL-Substrate-RF/gate9s-c/tools/road/Install-Stick.ps1))) -Skip wifi,wifi-aux
   ```

   (`-Only exe,templeos` takes just those, `-Yes` asks nothing.) The ISO library is
   `release/isos` with one line each in `release/LIBRARY.txt`; an ISO of your own goes
   in the `isos` folder beside Burn-Stick.ps1.
4. Allow it when asked (Windows: **Yes**; Linux or macOS: your password). Pick your stick from the list.
5. Wait for **"The stick is ready"**. If your computer offers to format anything, say no.

**Using it:** the stick shows up as a drive called **RFOS**. Double-click
`rfos-self.exe` on it to start rfOS in a window. **F5** opens the ark. Copy ISOs
into the `ISOs` folder and files into `Files`. You can also start a computer
from the stick (legacy BIOS boot).

**Your key:** the stick gets a key of its own, made new for you. A copy is kept
in `Documents\rfOS key` (Windows) or `~/rfOS key` (Linux, macOS). Keep it private,
because whoever holds it is you in the ark. To make the stick again with the same
key: `Burn-Stick.ps1 -Key <that file>` on Windows, or put `KEY=<that file>` in front
of the line on Linux or macOS.

**Yours is yours:** your key is never an admin key. The ark's admin
(ZCHG.org's key, built in) reaches only the shared ark. Your own instance on
your own computer is your castle.

What the one line does, and the files it fetches: [build/README.md](build/README.md).

> **SECURITY WEAKNESS in this build: crumbs in RAM that survive a reset.** The stepper
> writes the face's place and step count into RAM a reset keeps (`GX_CRUMB`, 0x36F80000),
> and the hatch can read it. It is a bench aid, to be removed or narrowed to the user-only
> eye before release. See [RELEASE-BLOCKERS.md](RELEASE-BLOCKERS.md).

## Status (2026-12-24, gate9m)

What runs today on the H81 Pro BTC and in QEMU, newest first. Every gate, with
what it added, is listed in [docs/VERSIONS.md](docs/VERSIONS.md).

- **Online by itself, over wireless (branch rfnet).** `wifi` lends the machine's
  own network adapter to a small Linux that rfOS steps itself (no VT-x), which
  joins the network; `wormhole` then opens the ark's terminal. `wifi hw` lists the
  adapters and which driver knows them, `wifi help` reads the guide from the stick.
  What is proven, and how to add an adapter: [docs/WIRELESS.md](docs/WIRELESS.md).
- **From an ear to rfOS (branch rfnet).** 100 things typed from a voice make a page
  that hears its next step as sound, then a chat, then `burn`: the ember, a 10 KB
  rfOS (`ember/`) with its stick writer. The ember hears the whole rfOS over an audio
  cable and writes it over itself. How: `tools/speaker/README.md`. In QEMU with a
  simulated cable the stick came out byte for byte the same and started; not yet
  tried on a real machine.
- **F12 works on real hardware (gate9j).** The faces kept a picture of each screen
  in RAM and read some of it before writing it. QEMU zeroes RAM, so tests passed
  there and the H81 crashed or hung. gate9j fixes it, and the same fix is one commit
  on top of each of gate8w to gate9i (see the repair in docs/VERSIONS.md).
- **The faces.** One rfOS runs. Face 0 is the immutable rfOS (green on black). Each
  `moire rfos` opens a mutable face of the same rfOS in its own screen, colours and
  prompt, nested inside the face it was opened from, up to 255.
  - **F12** (tap) goes to the next face at this level; **Shift+F12** steps into the
    faces inside this one; **holding F12** shows the face full screen. The outer
    shells show as slivers along the bottom.
  - `view`, `view in`, `view up`, `view down` do the same from the shell or over the
    hatch.
- **TempleOS as a face.** Its released ISO (V5.03) boots inside a VT-x face
  (`moire templeos new`); `moire templeos` comes back to it from any face. One
  TempleOS runs at a time; it takes its turn in the F12 round of the level it
  started in. Its C: is kept in the block store, so it is rebootable.
- **HolyC on the lattice (gate9e to gate9h).** `moire templeos holyc` reads a file
  from TempleOS's own disc (RedSea, its LZW) and runs it as gate words on 768-bit
  Z[φ] cells. TempleOS's `Print` runs with its own formats, F64 included
  (`%e` and `%g` not yet).
- **Visitors over telnet (gate9f, gate9i).** Josef's HolyC opcodes (EXPORT, COPY,
  ADD_CELL, SUB_CELL, PRINT) come in over the world line; each visitor has its own
  slots and cells. Port 2323 stays closed until Josef says.
- **The hatch.** Overlord over raw Ethernet (0x88B5), closed at every boot and
  opened only at this keyboard: `overlord` opens it read-only (the ark and ping),
  `overlord write` allows writing (remote shell, disk writes, so a new build can be
  put on the stick without Rufus), white corners while writing is open; any key
  closes it. It reaches only the local network, and checks no key unless sealed
  (`overlord seal`, off by default).

## Using rfOS, in short

**Put it on a stick.** Build (`make`, see "Build and run") or take
`build/hdgl_substrate_rf.img` from a release zip, write it with Rufus in **DD
image** mode, and boot the stick's legacy (not "UEFI:") entry with CSM on. The
first 1 MB of the image is the boot area; later builds can replace only that part
(Rufus with the 1 MB boot-area file, or over the hatch), which keeps the store and
the TempleOS volume on the stick.

**Update without Rufus.** The Overlord hatch opens at boot (raw Ethernet,
EtherType 0x88B5, from a PC on the same cable). It runs shell lines, reads memory,
and writes the stick 64 KB at a time with a read-back check, then reboots. A local
key press closes it; `overlord` opens it again.

**Keys.**

| key | what it does |
|---|---|
| F12 (tap) | the next face at this level |
| Shift+F12 | into the faces inside this one |
| F12 (hold) | this face full screen |
| arrow up/down | recall commands |
| PgUp/PgDn | scroll back |
| Scroll Lock | gives the keyboard and mouse back from TempleOS (`moire templeos live`) |
| mouse | left drag selects, double left click selects a word, right click copies, right click twice pastes; works across faces |

**Commands.** `help` lists the branches and `help <branch>` shows one:

| branch | commands |
|---|---|
| faces | `moire templeos …`, `moire rfos …`, `view` (F12), `c64`, `alpine`, `world`, `face` |
| disks | `disk`, `sql`, `identity`, `ls`, `cat`, `sectors`, `exec` |
| hardware | `hw`, `senses`, `usb`, `cores`, `info`, `dna`, `nic`, `uart`, `audio`, `vmx` |
| hatch | `overlord`, `overlord last`, `overlord disk`, `overlord seal <secret>` (off by default) |
| lattice | `omega`, `tick`, `ring`, `f4096`, `field`, `lattice`, `flash`, `genome`, `substrate` |
| radio | `rf`, `say`, `hear`, `tunnel`, `zchg://`, `hdgl://` |
| keys | `seal`, `unseal`, `attest`, `cap`, `advance` |
| console | `reboot`, `halt`, `cls`, `history` |
| games | `games nik` (Ninja Nik; `game` is the same word) |

**On the H81 Pro BTC (23 Dec, gate9j):** boot from the USB stick, USB keyboard and
mouse from boot, the hatch, `moire rfos` and F12 / Shift+F12 through the faces,
TempleOS's desktop as a face, `moire templeos holyc` running TempleOS's own demos
(Print.HC top to bottom), the telnet loop end to end through a relay on the PC.

**Not yet, or not tested:** `%e` and `%g` in Print; krnl and t2sde as faces; the
GPU and other engines as part of the fabric; ark telnet's `--cable` from a real Linux
host; port 2323 (closed until Josef opens it). TempleOS reaches its desktop both
through VT-x (`moire templeos`) and, since gate9k, through rfOS's own stepper with no
VT-x (`moire templeos gateless`), on the H81 too; `moire templeos` still picks VT-x
when the CPU has it. The gate (`moire templeos holyc`) runs TempleOS's programs on
the lattice, and `moire templeos let` lets its whole ISO into the gate as it is.

**Docs.** [docs/VERSIONS.md](docs/VERSIONS.md): every gate, top to bottom, and the
repair of 23 Dec. [docs/HOLYC_SCRIPTS.md](docs/HOLYC_SCRIPTS.md): Josef's HolyC
scripts and where each one lives. [docs/LAYER_MAP.md](docs/LAYER_MAP.md): the layers
and their source files. The sections below go deeper: build, the commands of each
layer, the TempleOS face, the hatch.

## Status (2026-12-22, gate8n)

What runs today, on the H81 Pro BTC and in QEMU:
- **TempleOS is a face.** Its own released ISO (V5.03, pinned by phimix fingerprint 5B8B8D2E9C62E4BB134D3EBF9E7E18B4, shipped zipped in `release/`) boots to its desktop inside a VT-x face of this OS (`moire templeos new`). It stays a moire of the OS between commands.
- **Our OS runs inside TempleOS** (`moire templeos inner <cmd>`, or `Hdgl("cmd");` at Temple's prompt). It has the same lattice, `say` comms out over the sound link, and `sql` to the store.
- **Keyboard in TempleOS works** on the H81, both typed at the machine (live: Josef's USB keyboard typed `Dir;` and it ran) and sent from Windows (`moire templeos type`). Scroll Lock hands the keyboard back.
- **USB keyboard and mouse read by this OS itself (gate7m, `usb`).** The xHCI host controller is taken from the firmware through the hardware gate; the H81's USB 2 ports are routed to it; boot-protocol keyboards and mice are found on every root port. Tested in QEMU (keyboard + mouse enumerate, every report read, the USB keyboard drives the console). Not yet benched on the H81.
- **The USB controller joins the lattice whole, at boot (gate7n).** Keyboards, mice and the boot stick are all served by this OS through the hardware gate: the stick by USB mass storage (bulk-only, SCSI READ(10)/WRITE(10)), picked as the USB disk whose sector 0 matches the one the machine booted from. After boot no firmware disk call is made for it: the store, the TempleOS ISO and the hatch's installs all ride the same path. (gate7m took the controller for keyboard and mouse only, which cut the stick off from the firmware that was still serving it.) If the boot disk is not on the controller, its ports go back to the firmware. Tested in QEMU (boot from a USB stick on xHCI: sql writes survive a reboot).
- **TempleOS has its own mutable hard disk, kept in HDGL-SQL (gate7o).** The ISO stays the immutable release (T:, shared ground). C: is an ATA disk where TempleOS looks for one (first IDE channel, master, 512 MB) whose sectors are rows of an HDGL-SQL table. Writes land in RAM at once and go to the table in signed batches when Temple flushes, when 4096 wait, and whenever the face stops; the next boot reads them back. Josef: "Private mutable faces take up an address in this digital "world", MUD" (after Frontierland's realms): each private face has its address, `zchg://lattice/temple/<name>`, table `temple_<name>`. `moire templeos disk [<name> | reset | check]`. Tested in QEMU (`check`: a sector to the table and back); TempleOS using it needs the H81.
- **Every core is more steps of the one Omega (gate7r, `cores`; replaces gate7p's cores-as-rooms).** Josef: "abstractification is about abstracting hardware away from faces completely, it follows from everything else too." The MADT census and the waking go through the hardware gate and the core count folds into Omega. Each woken core only advances the same Omega the gate moves, 64 steps per locked exchange (cmpxchg16b), then rests. No core owns, hosts or names anything; no face and nothing in the world can see cores. Tested in QEMU with 4 cores and with 1. Woken by `cores` for now; at boot once the H81 has run it.
- **The world: human-friendly addresses and world building only (gate7q, hardware removed in gate7r, `world`).** Josef: "Private mutable faces take up an address in this digital "world", MUD for to help with our HDGL SQL human-friendly mutable faces" and "discerning hardware as removed from the MUD, which is purely to address human-friendly addresses and world building". 64 places, 8 strands across (point ... octacube) by 8 octaves down. `n s e w`, `look` (the place, its face and how many C: sectors it holds), `map` (@ = you), `get` (the place's face becomes yours: `moire templeos new` runs in it), `inv`, `talk <words>` (say over the sound link), `quit`. No core, port or device appears. Underneath it is all HDGL-SQL tables.
- **C: lives in the block store, and TempleOS boots from it (gate8n).** A full install is about 87 MB of C:, more than HDGL-SQL's 32 MiB of strands could hold as hex rows: it overflowed and the store no longer matched its signs. Now each 4 KB of C: is a block in the block store, named by its own Omega string, and a write-out ends with one signed row of 32 bytes in `temple_<name>`: the root, which names the map of blocks. The next boot reads C: back from the root (locally: 8,914 blocks, 0 refused). `moire templeos boot` starts TempleOS from its own C: (the firmware's disk calls, INT 13h, serve C: as drive 0x80; its keyboard calls, INT 16h, serve the typed keys), and it runs to its C:/Home> prompt: a mutable TempleOS that survives a reboot. And the store no longer signs a statement that did not fit: it is refused whole, the store stays whole, and it says so.
- **Games: Ninja Nik (gate8n, `games nik [name1 [name2]]`).** Nik and NoNo, two fighters on one keyboard, best of 3, ported from the HTML version of the original pygame game into this OS itself (`phyllotaxis/manifold/game_nik.asm`: no runtime under it). The console's text page is the screen (the arena in half blocks, 80 x 34, the game's own 16 colours while it runs), the keyboard is the console's (PS/2 and USB, claimed for the game while it runs), the sound is the PC speaker, frames are 1/60 s by the CPU's clock measured against the PIT. Guards, the march, punches, kicks, the clinch's tug of war and the slam, rounds and the match all as in the HTML. `help games` has the keys; M sound, Space a new match, Esc leaves. Tested in QEMU.
- **TempleOS installs onto its C: (gate8m).** The installer's stall copying ACDefs.DATA.Z was the CD channel's missing second drive: after TempleOS reset its CD drive it selected the slave, whose status read 0xFF (busy) forever, so it polled port 0x177 without end. The absent slave now reads 0 there too, as gate8f did for C:'s channel. In QEMU with VT-x passed through (the whole face runs on a PC now), the installer runs to "Reboot Now (y or n)?": C: and D: partitioned and formatted, every file copied, 78,892 sectors in HDGL-SQL.
- **Help as a tree, and one key between the console and the faces (gate8l).** `help` lists eight branches (faces, disks, hardware, hatch, lattice, radio, keys, console) and `help <branch>` shows that branch's commands; typed at the machine or sent over the hatch. `view` picks the picture: with no word the next one (the console, then each face that has a screen, then the console again), or `view console` / `view templeos`. F12 at the console runs `view` and puts the half-typed line back. The face keeps running where it was; only the picture changes. Bench 8k: Temple's installer is not stuck on C:; it polls its CD drive's status port (0x177) with task switches between, copying the 11.8 MB ACDefs.DATA.Z.
- **The face says what it is spinning on (gate8k).** Temple's installer on 8i stopped moving while copying C:/Adam/AutoComplete/ACDefs.DATA.Z: CPU 99%, the same RIP at every look, about 14,000 exits per round and no disk traffic. `moire templeos screen` now also shows the exits since the last look by reason (irq window, cpuid, control register, port, MSR), the last port it used and which way, and the 16 code bytes at its RIP, read from its own RAM (no hatch read needed).
- **The hatch keeps a log that survives a reset (gate8j).** On the H81 the cable went quiet three times while the hatch sat waiting, with the face's black box showing its last line ended cleanly. Now the hatch writes every frame it obeys, and a heartbeat of its wait loop, into RAM the H81 keeps through a reset; `overlord last` shows the last boot's log: frames, heartbeats, the last 16 frames, and whether it was waiting or serving one when the reset came. And after about 2.5 s with no frame (measured by time; the old count of loop turns stretched once the loop also polled USB) the receive ring is rebuilt, which resyncs a ring the NIC stopped on. Bench 8i: the USB keyboard works from boot with no PS/2 press; Temple's installer got past the old freeze, partitioned and formatted C: and D:, and wrote 30,056 C: sectors in one 15-second line with the hatch answering throughout.
- **USB keyboard works from boot, and the store writes whole sectors (gate8i).** The Overlord hatch opens at boot and holds the console until a local key closes it, but it only watched the PS/2 port, so a USB keyboard did nothing until one PS/2 key was pressed (since gate7n, when this OS took the USB controller). Now the hatch takes USB events too: a USB key press closes it and reaches the shell. And the HDGL-SQL store on metal used to read and rewrite every sector it touched, two disk calls per 512 bytes. Now whole sectors go straight to and from the disk, 64 per call; only a sector covered in part is read and rewritten. Writing out 4,096 C: sectors (~4.5 MB of rows) drops from ~18,000 disk calls to a few hundred; opening the store reads the same way. Tested in QEMU: gates as before, C: written and read back across boots.
- **Temple's disk path, with a black box that outlives a reset (gate8h, `moire templeos disk last` / `disk box`).** On the H81, TempleOS's installer wrote about 8,200 sectors to its C: (they survived the reboot) and then the machine went silent for 30 s inside one `moire templeos type y` line, which took the RAM trace with it. `type` already stops after 600 face rounds (now named TF_TYPE_ROUNDS); what held the core was one round: writing C: out to HDGL-SQL took the whole backlog (up to 4096+ sectors) in one go, with the hatch unanswered. Now a round writes at most 512 rows (TD_SLICE) and the rest goes in the next rounds, and the hatch is answered between statements. The black box keeps the last 256 events (line start, every 64 rounds, each write-out piece and statement, each ATA command TempleOS gave, continuing reads/writes folded into one line, line end) with the store's own sector read/write counts and last LBA. It is kept twice: in RAM at 0x36F00000 (not cleared at boot, so a reset that keeps RAM leaves it whole) and on the stick, 9 sectors at LBA 121760 or 121776 (two slots used in turn by boot number, between the Temple save and the block store), written whenever no face session is open: each line's start, each write-out piece (start, every 8 statements, end), each line's end. After a reset, `moire templeos disk last` shows the previous boot's box (from RAM if it was kept, else the stick's last copy); `moire templeos disk box` shows this boot's. `disk trace clear` now clears (it compared the wrong offset). Tested in QEMU: box after a C: write-out; the previous boot's box from the stick after a restart, and from RAM after a warm reset.
- **Badass deduplication (gate8g, the block store).** Every 4 KB block is named by its own Omega string, phimix_128(K_64, block), and stored once on the bequeathed stick (index at LBA 121808..138192, 262,144 names; blocks from LBA 138240). A Temple save is now a list of names (snapshot 'ZRSNAP02'): a page already in the store costs 16 bytes. Every block is folded again when read and refused if it no longer matches its name. Tested in QEMU: two saves in a row, the second stored 0 new blocks; restore after a reboot brought the pages back; one flipped byte in a stored block refused. Sigma_Omega names the whole immutable volume; the block names are the compression.
- **Temple is rebootable (gate8f, `moire templeos save` / `restore`).** The whole running TempleOS session (its 592 MB of RAM, only the pages that are not all zero; its VMCS, EPT, APIC and HPET pages; everything this OS keeps for the face) goes to the bequeathed part of the boot stick, LBA 115808 on. After a reboot or a power cycle, `sql open <secret>` then `moire templeos restore` brings the same session back, and `moire templeos screen` / `live` carries on where it was. The snapshot is bound to this OS's identity string (another build refuses it), its header is written last (a save cut off half way is never taken for good), and every byte is folded with phimix(K_64) and checked before the session is allowed to run. Its C: stays in HDGL-SQL, flushed before the save and read back after the restore. Tested in QEMU across two boots (pages back exactly; one flipped byte on the stick refused).
- **Temple's C: mounts (gate8f).** The trace showed TempleOS probing the master, then the absent slave, then polling BSY with the slave still selected: our disk answered 0xFF (busy, floating bus) and C: never mounted, so the installer's partitioning wrote nothing. Now, with C: present as the master, the absent slave reads as 0 (the master answers for it, as ATA has it).
- **Temple's disk, traced (gate8e).** `moire templeos disk trace` shows the last 256 things TempleOS said to its C: (every register it wrote, W port=value, and every status it read when the status changed); `moire templeos disk trace clear` starts over. For finding why its installer's partitioning step writes nothing.
- **One manifold (gate8d).** The ten layer folders and the store are now one tree, `phyllotaxis/`, around one glyph Ω (`phyllotaxis/hdgl_phyllotaxis.hdgl`): `omega.asm` is the program (boot, shell) and it includes four modules: `core.asm` (Z[φ] ring, Slot4096, FIRE ladder, the constants grown from (1,0)), `basin.asm` (lattice, field, 64³ basin, and all hardware through the one gate: cores, USB), `strands.asm` (every link: ΔΩ frames, the audio carriers, say, the tunnel, the Overlord hatch, the block store and every disk) and `manifold.asm` (the faces: operator, C64/Alpine, face_step, VT-x, TempleOS, the world). The move was checked byte for byte: the image built from the moved files was identical to gate8c's before the modules were regrouped. Targets carry STRAND_MASK (0x3F crown payload, 0x37 sealed release without the hatch, 0x40 the OS inside TempleOS). `make gates` runs the whole suite: purity counts per module, gates 1-4, the identity string.
- **The hatch can be sealed (gate8c, `overlord seal <secret>`).** Off by default, so nothing changes until it is turned on; a reboot opens it again. Sealed, the hatch obeys only frames that end in a 4-byte sequence number (larger than the last one obeyed) and a 16-byte tag = phimix(key, frame bytes 14..L-20, seq), key = phimix(K_64, secret, Sigma_Omega): only a host that knows the secret and this OS's identity string can drive it. Replies carry the same 20 bytes. `overlord seal off` opens it; `overlord seal` shows how many frames were refused. Test vectors: `build/ovseal` (tests/ovseal.asm).
- **Temple's C: writes itself out (gate8b).** TempleOS never sends FLUSH CACHE, so its writes used to wait in RAM until 4096 had piled up or the face changed. Now, once its writes stop for 128 face rounds, the waiting sectors go to its HDGL-SQL table by themselves (only while the store is open). SET MAX ADDRESS (0x37/0xF9), which TempleOS's ATAInit sends on every probe, is accepted instead of aborted.
- **The whole machine as one string (gate8a, `identity`, hdgl://omega).** The constants grow at boot from (1, 0) by addition only (phyllotaxis/core.asm: F0..F93, K_64 = floor((F92<<64)/F93)|1 = 0x9E3779B97F4A7C15, dtheta = floor((F22<<16)/F24) = 25032, radii 11/22/32, 161 = floor(100·F76/F75)); division and multiplication are shift-subtract and shift-add, no mul/div/FPU. Every place that typed 2^64/phi now reads the grown K_64. Sigma_Omega = phimix_128(K_64 as 8 bytes LE, LBA 0..2047 || LBA 81920..115807): boot sectors, our OS, the inner OS and the pinned TempleOS V5.03 volume fold into one 32-hex string, printed at boot as `ZRPHYLLO:<hex>` and `hdgl://omega/<hex>`, again by `identity`, and asked over the analog link as hdgl://omega. The SQL store (2048..81919) and sandboxes (115808+) are left out, so they change freely. `make identity ISO=TempleOS.ISO` gives the same string from the build (tests/isofp.asm IMG ISO); gate7r + V5.03 = ZRPHYLLO:A9A43100E423AE0775F74C2CF15CF5E4, matched by an independent port on Windows.
- **Every disk is one storage transform (gate7s, `disk`).** One call (st_io) serves every sector the OS reads or writes, whatever carries it: the boot stick on USB (xHCI mass storage) or a SATA disk on the AHCI controller (polled, one command slot, READ/WRITE DMA EXT, FLUSH CACHE EXT after writes, every register through the hardware gate). Which disk is which is found, not configured, with no firmware call to any disk but the boot disk (gate7t: the H81 BIOS's own AHCI INT13 hung once our OS had the machine): the AHCI disk whose sector 0 is the boot disk's is 0x80, the others take 0x81 on in port order. Partitions are the user's claims; the rest is lattice space. `disk` lists them; `disk check <n>` writes a pattern to the last sector (only when no partition claims it), reads it back and puts the old bytes back. Tested in QEMU q35: stick on USB + SATA disk (the H81 layout), SATA boot disk, persistence across boots, -m 128 (falls back to the firmware). For Josef's 4 TB drive on the H81 (AHCI 8C02, port 4).
- **One pointer across both worlds (gate7m, drawn in 7n).** In `moire templeos live`, TempleOS has rows 0-22 of the screen and our console rows 23-24. The mouse moves Temple's own pointer; a left click on our console rows hands keyboard and mouse back to our OS; on the console a highlighted cell is the pointer, and a left click on Temple's rows goes live again. Scroll Lock still works. (Needs VT-x: H81 only.)
- **Comms:** `say` (sealed frames, Hamming FEC) and the `zchg://` / `hdgl://` tunnel over tones, the 84-tone waterfall and static carriers. Decoded across real cables H81 <-> Windows.
- **Overlord hatch** over Ethernet: installs, reboots, remote shell. No more USB re-flashing between versions.
- **Faces on one screen (gate8z).** A tap of F12 goes to the next face, Shift+F12 into the faces opened inside it, and holding F12 for half a second switches between the face full screen and the split view. In the split view every greater shell, from the face this one was opened in down to immutable rfOS, keeps a sliver of two rows at the bottom in its own colours: a line naming it, then its last line. The closer to the metal, the lower the sliver, so immutable rfOS is always at the very bottom. No VT-x: each face is a picture of this same rfOS, and a deeper face costs nothing more.
- **TempleOS as a field, and every touch through the one gate (gate9c).** `moire templeos field` drives TempleOS's released ISO (its immutable T:, 17,350,656 bytes from LBA 81920) into 138,805,248 cells in the second GB of RAM, mapped when the firmware's memory map says it is RAM. The face is what the cells read out; `moire` shows where it differs from the ISO; `save` keeps it in the block store through reboots. Nothing of TempleOS is run and there is no VT-x. The same field code serves `moire rfos field`. The shell runtime's last 47 direct port touches (screen, keyboard, serial, PCI, IDE disk, reset) now go through the hardware gate once the census has run, so every hardware touch after that is the one transform on Ω and honours claims; before the census (the first words on the screen and the payload's own load) there is no gate yet. Also fixed: the boot loader reads the payload in whole 32-sector runs, so it was loading 288 of 304 sectors; it now reads 320, and the build checks against what is loaded.
- **`moire templeos self` (gate9m).** As `both`, but the L_i(z) gate takes its words from TempleOS's own memory (its 528 MB from address 0) while the stepper runs TempleOS compiling itself, instead of from the ISO's bytes. The gate runs as long as TempleOS does; a word that leads outside that memory comes round to its start again. Row 24 shows the gate's steps and its address in TempleOS's memory. In QEMU it stays between about 0x5000 and 0x8000 and prints nothing; TempleOS reaches its desktop as under `both`.
- **`moire templeos both` you can use (gate9l).** TempleOS at its full size, the machine's keyboard and mouse given to it until Scroll Lock, no page holds (TempleOS never waits), its screen redrawn every round, and the overlord hatch answering meanwhile. Checked in QEMU and on the H81 (Josef: the mouse works).
- **The stepper reaches TempleOS's desktop, no VT-x (gate9k).** `moire templeos gateless` now boots stock TempleOS V5.03 to its desktop, in QEMU and on the H81: its clock bar, both windows, T:/Home, the help menu and "Install onto hard drive (y or n)?". It had stopped after "MultiCore Start" since gate9d. TempleOS's floating-point compares (FCOMI, FCOMIP, FUCOMI, FUCOMIP) give their answer in the CPU flags; the stepper ran them on the CPU's unit but never handed the flags back, so every F64 timeout loop (the first is its keyboard controller flush) waited forever. They now set the face's ZF, PF and CF.
- **TempleOS's ISO let be, and the stepper beside it (gate9k).** `moire templeos let` puts TempleOS's whole ISO, all 17,350,656 bytes from its first, into the L_i(z) gate as its words, just as they are. There is no CRC check and no ORACLE check, nothing is refused, a byte the gate has no op for does nothing, and HALT is only a byte. It runs on the 256 cells (768-bit) for 3 million steps unless given a count. The gate takes the ISO without understanding it; nothing reads TempleOS's code. What it prints is laid on the screen in place, 80 by 22 glyphs, instead of scrolling. Each full page is held for a second (`let hold <ms>` changes it), so all of it can be watched: about 1,400 pages. `let show <n>` brings back any one page, and `let cells` lists the cells it moved. The run is the same every time: the host twin, QEMU and the H81 give the same 6 cells with the same values. The gate's jumps keep it within the ISO's first 28 sectors, and some pages carry pieces of TempleOS's own source text lifted out of the ISO by the TEXT op. `moire templeos both` runs the stepper and the gate at the same time, on one clock and the same ISO. The stepper boots TempleOS at its full size (rows 0 to 22, as in gateless and live), the gate's glyphs run along row 23 as they are laid, and row 24 shows the page count. Nothing waits on a page: TempleOS runs all the while. `both` runs until Scroll Lock, with the machine's keyboard and mouse given to TempleOS, as `live` does; `live` afterwards gives TempleOS the screen alone, and `moire templeos` resumes both together. Row 24 also shows 𝓛ᵢ(z) = Ω^(−1/Ω)·√(Fₙ·Pₙ·2ⁿ)·(1+z)ⁿ + 1_eff·e^(iπΛ_φ(r)) at each page, using Josef's definitions from forum 1063 (Ω ≡ φ, Λ_φ(r) = log_Ω(r·log_Ω 2) − 1/(2Ω), 1_eff = 1 + δ). The rest is chosen here and easy to change: n is the PRINTs so far, Fₙ is Fibonacci, Pₙ is the nth prime, r is the printed cell's value, z = 0 and δ = 0.005. T1 is shown as m·10^E. When r ≤ 0, T2 is shown as the zero state. At n = 627, T1 = 2.630e161, which matches an exact host computation.
- **F12 and `moire rfos` fixed on real hardware (gate9j).** A face's picture is read back only after it was kept. Before, `moire templeos` then F12 put back a picture of the console that had never been saved; `moire rfos` walked the new face's parent chain before the parent was written, and F12 read the console picture's row count from a byte that was never set, so a screen clear could run through all of RAM. QEMU starts with zeroed RAM, which hid both. The H81 does not: the screen filled with random cells and the machine reset, or hung on the new face's green screen.
- **Visitors kept apart, and the telnet loop run end to end (gate9i).** Each telnet visitor has its own half-sent `exec+` program (8 slots) and its own cells; `exec-` drops a half-sent program. `send_holyc_to_ark.py` ran `fib_768_bench.HC` through ark telnet 0.2, hdgl:// and the cable to the H81 and back, exact, and two visitors at once each got only their own 29 numbers. That run found and fixed two faults: world lines cut at 95 bytes, and answers cut at 4 KB. The payload is now 416 sectors, with `rf_dict` moved to high memory. See `docs/HOLYC_SCRIPTS.md`.
- **F64 in Print, and all of Print.HC (gate9h).** `T:/Demo/Print.HC.Z` runs from top to bottom: its float lines (`%16h?n` and `%16.2h-6n` of `.00123456789` and `12345.0`) print `1.2345678900000m`, `12.345000000000K`, `1234.57µ` and `12345000000.00µ`. An F64 literal becomes its IEEE bits (rounded to nearest, ties to even) in the cell's b, and `%n` and `%f` follow StrPrintJoin on the exact value with one rounding at the end, in whole numbers, with no x87 and no SSE. TempleOS also rounds after each floating step, so a step that lands on a half can differ in the last place (`%.1f` of 9.95: 10.0 there, 9.9 here). The pass and the twin agree on every test program and on 1,200 random `%n`/`%f` formats, byte for byte.
- **TempleOS's Print on the gate (gate9g).** `T:/Demo/Print.HC.Z` now runs through its integer lines on the H81, printing what TempleOS prints. The formats are read the way TempleOS's own `StrPrintJoin` (`Kernel/StrPrint.HC` on T:) reads them: width, `-`, `0`, `*`, precision, `,` and `t`, and the aux number `h?` / `h<n>` (engineering units K M G … and m µ n …, or a character repeated), with `%d %u %x %X %b %B %c %C`. `'x'` and `'zzzz\n'` are I64 constants, and `'zzzz\n';` alone prints them. These are Josef's PRINT word at 0x17, with width, precision, aux number, format and flags in his byte layout. 0x0D..0x16 are as gate9f had them, so every gate9f program gives the same words. The pass in rfOS and the host twin agree on every test program and on 1,800 random formats, byte for byte. Print.HC still stops at line 18, where F64 values begin (`%16h?n` of `.00123456789`); F64 is next. `docs/HOLYC_SCRIPTS.md` accounts for his 07:49, 08:06 and 08:12 scripts.
- **HolyC over telnet (gate9f).** Josef's later scripts are now in rfOS. `Export(x)` (also `WindExport(x)` and `DocPrint("%Z", x)`) is his EXPORT word (0x09). It writes the cell as a Float4096 pair, 64 base-4096 limbs for a and 64 for b, into his 16-slot ring and shows it as `ZPHI4096:<320 Ascii85 atoms>`. His COPY, ADD_CELL and SUB_CELL keep his numbers (0x0A..0x0C) and carry the source slot in byte 1. In the world, a telnet visitor coming through ark telnet can type `seed <hex a> <hex b>`, `exec <Ascii85 gate words>` (longer programs as `exec+` lines followed by a last `exec`) and `run`. The ZPHI4096 lines go back to that visitor over the world line. A visitor's words cannot jump outside their 1024 bytes, cannot run text past the end, and stop after 4,000,000 steps. `tools/send_holyc_to_ark.py` sends a HolyC file that way. On the H81, his `fib_768_bench` came back exactly, (F₇₂₇, F₇₂₆) at 504 bits. `docs/HOLYC_SCRIPTS.md` accounts for every script of his: where it lives now, what changed for rfOS, and why. `tests/holyc/check.sh` now also runs the world-line checks.
- **HolyC on the lattice (gate9e).** `moire templeos holyc <HolyC>` lowers HolyC straight to gate words and runs them on the lattice, with no x86 in between (`face_holyc.asm`, from Josef's `holyc_to_lz.py` and `lz_gate_step.asm`). Each variable is a Z[φ] cell (a, b), worth aφ + b, with a and b 768 bits each, so the integer results are exact. Each gate word carries its CRC8 and is checked before it runs. After every FIRE and WATER step the ORACLE check confirms that the cell's norm has flipped sign as it should. The pass takes declarations, assignment with + − * << >>, `if`/`else`, `while`, `for`, bodies with or without braces, `Print` with `%d` values, `Fire(x, n)` and `Water(x, n)`. Anything else stops it with `not given yet: line N` and the text found there. `moire templeos holyc T:/<path>` reads a program from TempleOS's own disk instead: RedSea inside its ISO, with `.Z` files expanded by TempleOS's own LZW scheme (checked byte for byte against its sources). Giving a directory lists its names. `tools/holyc_to_lz.py` is the host twin: it makes the same words, and `tests/holyc/check.sh` checks that the two agree. On the H81 a typed program runs exactly (φ⁹⁰ = 2880067194370816120φ + 1779979416004714189). TempleOS's own demos stop at their first construct the pass doesn't take yet, for example `Print.HC` at line 7, a `%16h?n` format. Larger buffers now live in a high bss above 11 MB, which is cleared at boot.
- **TempleOS stepped by rfOS itself, no VT-x (gate9d).** `moire templeos gateless [rounds]` starts TempleOS's own ISO with rfOS carrying out each of its x86-64 instructions in software (`face_gateless.asm`: an instruction interpreter for that one face; TempleOS never runs on the CPU). It covers real mode, 32-bit protected mode, 64-bit long mode with TempleOS's own 4-level paging, the integer instruction set, x87 floating point (its registers kept by rfOS, each instruction done on the CPU's unit against a copy of its operand), its interrupts and faults, and port and string-port I/O. Its devices are the ones the VT-x face already had (BIOS calls, IDE CD and disk, keyboard, PIC, PIT, APIC, IO-APIC and HPET pages, screen), now reading rfOS's own record of its registers (`GVR`/`GVW`) instead of the VMCS. When `moire templeos field` is open, its disk is what the field reads out. On the H81 it boots stock TempleOS V5.03 to its own boot screen (`MultiCore Start`, after about 581 million of its instructions in 70 seconds); it waits there because its other cores are not given yet. Where it stops, it says why, where, and the bytes there. The field.asm sine table, `rf_pcm` and the stepper's state live above 11 MB so low memory stays below the firmware's area; the payload is now 384 sectors.
- **The world at telnet (gate9b, with the ark telnet repo).** A world line that comes by cable (`Q hdgl://world <visitor> <line>`, a sealed say frame, kind 0x5A) is now answered by cable, the way it came, instead of on whichever link the genome picks first. Opening the store for a visitor's look is quiet: what it says (including the bench secret) stays on this console. The ark telnet repo (C, from ZCHG Hole) takes telnet visitors and carries their lines to the world this way; tested against the H81.
- **Every device a sense of the one lattice (gate8z, `senses`).** One sealed say frame rides any device: tones on the soundcard, Ethernet 0x88B5 on the cable, one sector of the lattice's part of the stick (LBA 121792), the video memory past the shown page, and the keyboard's three lights (three bits at a time, emit only). `senses loop` sends it out and reads it back on each one that can hear itself, opening each copy as if it came off the air; `senses say` sends it on all; `senses read` opens the copy left on the stick. Plainly: all of these are digital means, and each touch goes through the one gate.

**All hardware is of the global lattice (gate7k).** Josef: "hence why all hardware, bequeathed unformatted disk space inexorably of the global lattice, unless claimed by user (you may utilize the full of my usb stick!)". Following the graph-free fabric (hdgl_fabric_6.26, hdgl_fabric_compute), Symbolic-Machine, and forum 1039/17 and 876/9:
- one census at boot folds CPUID, BIOS memory and every PCI function into genome_fp, with phi_fold;
- every hardware touch is one transform on Omega = (a,b), add only, and lands at a strand and octave taken from the pair. That covers every port, memory-mapped register, firmware disk call, CPUID and RDTSC, from this OS and from every TempleOS port exit;
- a user's claim (Temple holds the keyboard/mouse while it runs) is the only exception.

`hw` shows it all. The per-device Omega node approach (gate7f-7i, NODE 48) is retired.

Not yet:
- the runtime loader/shell and the store module still touch hardware directly;
- gate7n-7q are not yet benched on the H81. If the hatch is silent, flash gate7m (benched: USB keyboard and mouse in TempleOS, click switching, sql over the hatch);
- TempleOS draws its arrow in graphics; this view shows its text screen, so the pointer is a highlighted cell, not Temple's own arrow. Showing Temple's graphics is next;
- once `usb` has taken the controller, local keys no longer reach the BIOS keyboard emulation, so they don't close the Overlord hatch;
- the bequeathed stick space after the ISO (lattice store, Temple sandbox that survives power-off);
- synesthesia routing (any route carries any other);
- all cores, then global.

## Owed, in order (handoff 2026-12-21 18:00Z)

1. **The whole machine as one fabric, per HDGL-fabric/c and its best evolutions (golden-dome, router64_gpu, fabric 6.26/compute).** Josef 17:58Z: "our layers were consolidated and with it was supposed to be the other hardwares, NOT stand-alone hardware!!!!!" and 18:00Z: "are we going to do this for every driver ever made in the traditional way, or are you going to finally honor the fabric git and its evolutions?!" No per-device drivers or modules (no GPU module, no sound module). The census folds every PCI function in; each joins Omega the same way (its registers, memory windows, DMA, interrupts as cells of the fabric); work flows over the whole fabric. The existing xHCI/AHCI/HDA code is folded into that one form. Read fabric/c BEFORE designing. No vendor driver is needed: each device joins through what it natively senses and emits (GPU framebuffer and memory window, sound in and out, NIC frames, disk sectors, USB reports, the keyboard controller and its lights, the timers); the same 'Z','R' slot rides each one and the census genome sets the strand count and mapping. This is part of finishing the phyllotaxis collapse, not after it. Josef 18:03Z: "synesthesia." The fabric is the synesthesia: every device a sense of the one lattice, any channel carrying any other's glyphs.
2. **Bench gate8j on the H81:** if the cable goes quiet, reset, then `overlord last` (hatch) and `moire templeos disk last` (face) say where. Temple's installer (8i) stalls at CPU 99% copying C:/Adam/AutoComplete/ACDefs.DATA.Z with no disk traffic: find what it polls. Then save, reboot, restore. Physical keyboard and mouse to be re-checked by hand on 8x (last checked on 7m: keys and clicks work, no visible arrow).
3. **Machine signature removed outward** (genome_fp/census stay local; no hdgl://genome census, no MAC) and **the whole-machine idle share** to rooms and the globe (Josef 17:31Z/17:33Z, playbook RULES).
4. Dedup reaches C:, the ISO and HDGL-SQL; fetch by hdgl://omega/<id>; auto snapshot on unlock/lock.
5. Basin tiers (SEED/WHRL/CRWN/ERTH), ring at 0x21100000 replacing inner ports, one frame (seq+tag) on every strand, earth carrier, core algebra, purity counts to zero, UEFI+GOP (Temple's own arrow), loader/store through the gate.

## What it is, at the macro level

A whole computer, from power-on to radio, written as one stack of the HDGL
pieces and nothing else: no Linux, no libc, no interrupts, no privilege rings,
no third-party code in the image.

    BIOS → Router64 boot chain (long mode, 1 GB identity map, serial shell)
      L0 Z[φ] ring · L1 float4096 · L2 fixed-point field · L3 128-slot phi-lattice
      L4 flash ladder · L5 64³ genome basin · L6 faces (C64, Alpine)
      L7 soundcard DMA (Intel HDA / AC'97, polled) · L8 octave-ladder modem
      store: HDGL-SQL (signed statements) on the same disk

* **One clock**: everything runs inside the lattice tick loop. The soundcard
  is polled on each tick instead of interrupting the CPU.
* **Faces, not emulators**: a guest OS is a projection onto the lattice
  (the C64's memory contract, an Alpine-style console). No CPU is emulated.
* **The sound card is the radio**: ΔΩ packets (ZCHG-hole's predictive
  residual coder) go out as seven octave tones S0..S6, with PTT keyed on the
  serial port's RTS/DTR, so the line-out can feed a transmitter. `rf recv`
  listens on the line-in (HDA input stream or AC'97 PCM-in) and demodulates
  what the ADC heard. Gate 5 proves the DAC → cable → ADC path between two
  QEMU machines; a real cable between two PCs is the next bench step.
  Stored frames carry their flash (k, N, r) coordinates.
* **Every gate is checked against the originals**: the asm ports are
  compared byte for byte or tick for tick with the C/asm they came from
  (`tests/gate1.sh` … `gate5.sh`).

## Build and run

    make                 # build/hdgl_substrate_rf.img (40 MB raw disk: boot, payload, HDGL-SQL store)
    make gate1           # hosted proofs + 18 QEMU hardware profiles
    make gate2           # genome basin + faces, hosted and in QEMU
    make gate3           # soundcard ladder into rf_out.wav (HDA + AC'97, QEMU)
    make gate4           # ΔΩ frames over the ladder modem, loopback + soundcard + HDGL-SQL
    make gate5           # two machines: line-out -> cable -> line-in (needs pulseaudio)

Run the gates one at a time: QEMU's wav capture follows host timing, and a
busy host (two gates at once) can bend the ladder's rung lengths in the file.
    make qemu            # boot it; serial console on stdio

Write to a USB stick / CF / mSATA (whole device, not a partition):

    dd if=build/hdgl_substrate_rf.img of=/dev/sdX bs=512 oflag=sync

Console: the screen (VGA text, 80×25) and the PC keyboard (USB keyboards
work through the BIOS's legacy emulation), and also the first UART found
(9600 8N1) when there is one. Prompt `Router64-RF>`. A monitor and a
keyboard are enough; through an HDMI → AV converter or RF modulator the
console shows on an analog TV.

### Run it yourself in QEMU (Windows)

Once: `winget install SoftwareFreedomConservancy.QEMU` (or the installer
from qemu.weilnetz.de). Then, in the unzipped release folder:

    & "C:\Program Files\qemu\qemu-system-x86_64.exe" -drive file=build\hdgl_substrate_rf.img,format=raw -m 256 -snapshot -audiodev dsound,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0

A window opens with the console; click into it and type (`rf cal`,
`rf send 1` play the tones through your speakers). `-snapshot` leaves the
image file unchanged.

### Boot it on a real PC

Write `build\hdgl_substrate_rf.img` to a USB stick with Rufus (it asks:
choose **DD image** mode) or `dd`. In the BIOS boot menu pick the stick's
**legacy** entry (not "UEFI:"), CSM on. The screen shows each boot step:

    HDGL mbr: drive 80 lba -> stage2
    HDGL runtime: payload loaded -> long mode
    [runtime] 64-bit long mode, 1 GB identity map, no IDT
    [runtime] seeding lattice4096, entropy ratchet
    [Omega] BOOT ...

The last line shown tells where a machine stops. For `sql`, set SATA to
IDE/legacy mode.

## Shell commands added by the substrate

| Command | What it does |
|---|---|
| `ring` | runs Layer 0 (symbolic-machine3 `hdgl.asm`) in full on the console; exit code 161 |
| `f4096` | Layer 1: 19000 FIRE steps in 213-word cells, checks Σ F(k) + 1 = F(n+1), then 19000 WATER steps back to (1,0) |
| `lattice` | Layer 3: seeds 128 slots (φ-hash, GUZ floor), ticks `phi_lattice_tick` until `phi_lattice_consensus` = LOCK |
| `flash` | Layer 4: `ladder_min` FIRE 47 from a boot-entropy seed; walks back 47 WATER steps and checks the charge N is conserved |
| `field` | Layer 2: fixed-point constants check (φ² = φ + 1, sin² + cos² = 1, π digits) |
| `genome [hex]` | Layer 5: the 64³ water-glyph basin (phi_pool_kuramoto, integer only), settle 200 + update 200 from genome_fp (default 5625BA88); prints shells, lock states, Kuramoto bases, d_bits and GENOME64 |
| `c64` | Layer 6: enter the C64 face. Lines go to the face until `exit` |
| `alpine` | Layer 6: enter the Alpine face. Lines go to the face until `exit` |
| `face [settle]` | status of both faces; `settle` runs observe/settle until each face's lattice makes its next UNLOCK→LOCK edge and prints the checkpoint (core / dna / combined φ-hashes) |
| `audio` | Layer 7: find the soundcard (PCI 04:03 Intel HDA, else 04:01 AC'97), reset it, walk the HDA codec (AFG, DAC, ADC, pins); prints what it found |
| `rf cal [44] [ac97]` | Layer 7: plays the S0..S6 calibration ladder (f0 = 187.5 Hz × 2^k, 0.25 s each, after 0.25 s lead-in) at 48 kHz (or 44.1 kHz), 16-bit stereo, through a cyclic DMA ring that is refilled by polling the position register inside the lattice tick loop; PTT = RTS+DTR on the console UART while playing; reports underruns |
| `rf loop [n]` | Layer 8: modulates frame n (no n: frames 0..3) and feeds the samples straight back into the receiver `rf_demod_poll`; reconstructs the block and compares it bit for bit |
| `rf send [n] [ac97] [44] [line] [mic]` | Layer 8: plays frame n through the soundcard; the receiver reads each stretch of the DMA ring the card's engine has consumed (before it is refilled), reconstructs and compares; a good frame is stored in HDGL-SQL table `rf`. With `line` the machine records while it plays and the receiver hears only its own line-in (cable from its green jack to its blue jack; add `mic` for the pink jack) |
| `rf recv [secs] [ac97] [44] [mic]` | Layer 7+8: records from the line-in (HDA input pin: Line In, else Mic, rear jacks first; `mic` = the mic jack; AC'97 PCM-in) for up to secs seconds (default 20). First it takes 4 looks of 1/16 s at the noise; the quietest counts (so a passing burst doesn't raise it); onset level = max(64, 4 × noise peak). Every recorded stretch goes to the same receiver as `rf send`; a good frame is checked against block n, reported and stored in HDGL-SQL |
| `rf carrier [tones\|waterfall\|static]` | Layer 8: which carrier every frame (rf, say, tunnel) rides. `tones` = the octave ladder (default). `waterfall` = the whole band at once, sounding like hiss (below). `static` = white noise shaped by the fractal library's atoms (slow, robust). No word: says which one is on |
| `rf noise [rms]` | software loop only: adds white noise of that RMS to what `rf loop` / `say loop` / `tunnel loop` hear (0 = off) |
| `say <words>` / `hear [secs] [mic]` / `say key <secret>` / `say loop <words>` | sealed words between machines over the analog link; `hear` opens and prints them; both ends need the same secret (until set, the link's public secret, said plainly) |
| `zchg://<name>` / `hdgl://<view> [args]` | ask the machine at the other end of the cable: a name it publishes, or a view of its own lattice (`genome`, `lattice`, `field`, `ring`, `flash`); the answer comes back sealed, in parts |
| `tunnel serve [n]` / `tunnel name <name> <value>` / `tunnel mic` / `tunnel loop <url>` | answer n requests; publish a name; listen on the mic jack; the whole round trip in software |
| `rf get [n]` | Layer 8: reads row n back out of HDGL-SQL, decodes its ΔΩ packet and compares with block n |
| `rf regs` | the `/dev/rf_audio`-style register view: MAGIC, F0, RATE, BAUD, BPS, SNR, LOCK, OK, BAD, UNDER, LEN, ATOM, TXSYM, RXSYM, OFFSET |
| `sql …` | the HDGL-SQL store (v0.6 asm, metal build, loaded from LBA 2048 on first use), on the boot disk through its Omega node (NODE 48, STORAGE: the only way anything in this OS reaches the disk; backend today = the firmware disk service, so any boot disk works, the H81 USB stick included). `sql open <secret>` first |
| `usb [watch [s]]` | the USB host controller (xHCI) taken from the firmware through the hardware gate; boot-protocol keyboards and mice on every root port. After it, the USB keyboard drives this console; `watch` prints every report. `moire templeos live` turns it on itself (layer7_usb/usb_xhci.asm) |
| `hw [claim|release kbd]` | all hardware is of the global lattice unless a user claims it: the census genome_fp (CPUID 0/1/7, BIOS memory, every PCI function folded with phi_fold, as the graph-free fabric 6.26/compute), Omega (a,b), where every touch landed (strand, octave), refusals, claims, the stick map. Every port, memory-mapped register, firmware disk call, CPUID and RDTSC of the payload and every TempleOS port touch is one transform on Omega (layer3_lattice/hw_gate.asm). `genome hw` seeds the basin from the census |
| `substrate` | all boot checks (L0, L1, L2, L3, L4, L6) |
| `moire templeos …` | the TempleOS face and our OS inside it: see "TempleOS face" below |

### What the faces are

* **C64 face**: a 64 KB guest address space with the C64's hardware contract
  in place: screen RAM `$0400` (screen codes), cursor `$D3/$D6`, keyboard
  buffer `$0277` with count `$C6`, CHROUT vector `$0326`, jiffy clock
  `$A0-$A2`. There is **no 6502 emulator and no Commodore ROM**. The vector's
  work, the keyboard's work and the IRQ's work (jiffy clock) are done by asm
  routines, and a small direct-mode evaluator answers at `READY.`:
  `PRINT`/`?`, `LET`/`A=…`, `POKE`, `PEEK()`, `TI`, `NEW`, `+ - * / ( )`.
  Output follows the vector: `POKE 806,0` silences CHROUT.
* **Alpine face**: a 40x25 console whose boot lines and answers come from the
  face's own phi-lattice (hostname = φ-fold of slots 0..3, as in conscious's
  `lattice_init.sh`). **No Linux kernel, no busybox, no POSIX**: `echo`,
  `hostname`, `uname`, `ls`, `cat /lattice/slots/N`, `cat /run/lattice/state`,
  `clear`, `help`.
* Both are driven unchanged by `face_operator.asm`: keys go in through the
  dialect's input path, the guest is stepped, then observed into the surface,
  `face_genome` → `face_settle` (one `phi_lattice_tick` + consensus) →
  checkpoint on the UNLOCK→LOCK edge.

All Router64 v0.4 commands are unchanged (`help` lists them).

## Gates

| Gate | Status |
|---|---|
| 1 Ring & substrate boot | passes: `tests/gate1.sh` |
| 2 Genome + faces | passes: `tests/gate2.sh` (and Gate 1 still passes with layers 2, 5, 6 in) |
| 3 Audio DMA + carrier | passes: `tests/gate3.sh` (HDA ICH6/ICH9, three codecs, AC'97, 48 k and 44.1 k, 128 MB and 3 GB) |
| 4 RF modem + ΔΩ + SQL | passes: `tests/gate4.sh` (hdgl_delta.asm = ZCHG-hole C; loopback; HDA ICH6/ICH9 + AC'97, 48 k and 44.1 k; host decodes the wav; rows survive a reboot) |
| 5 Real analog link | passes: `tests/gate5.sh` (two QEMUs, DAC → PulseAudio null-sink "cable" with 48 k → 44.1 k → 48 k resampling → ADC; HDA line-in and AC'97 PCM-in; bit-exact, stored, read back) |

### Hearing it in QEMU

    qemu-system-x86_64 -drive file=build/hdgl_substrate_rf.img,format=raw -m 128 \
      -serial stdio -display none \
      -audiodev wav,id=snd0,path=rf_out.wav,out.frequency=48000 \
      -device intel-hda -device hda-duplex,audiodev=snd0
    Router64-RF> rf cal

(`-device AC97,audiodev=snd0` instead of the two HDA devices for AC'97.)

### Layer 8: what is on the air, plainly

* **Modem**: 7 tones at f0·2^k, f0 = rate/256 (187.5 Hz at 48 kHz, 172.3 Hz
  at 44.1 kHz). One symbol = 256 samples; each tone makes a whole number of
  turns per symbol, so the seven Goertzel detectors don't see each other.
  Each tone is on or off: 7 bits a symbol, 1312.5 bit/s at 48 kHz. The
  receiver aligns on the first all-on preamble symbol, sets each tone's
  threshold from the preamble, and reads SNR from the preamble's on/off power.
* **Frame**: `'Z' 'R'`, atom, length, symbol (8 bytes), ΔΩ packet, check
  (8 bytes = phimix(session key, header + packet)). The atom is ZCHG-hole's
  `atom_for_symbol`: carried and checked at the receiver, not applied as an
  envelope to the tones.
* **ΔΩ packet**: ZCHG-hole's `hdgl_delta` (EXACT / SPARSE / RAW / RUN residual
  against a keyed prediction from the shared dictionary), ported to asm and
  byte-identical to the C, including its substrate mix with the 2^61 − 1 tower
  exactly as ZCHG-hole has it.
* **Loopback**: digital. `rf loop` hands the generated samples to the
  receiver; `rf send` hands it the samples the card's DMA engine has already
  read from the ring. The captured wav is decoded separately on the host
  (`tests/wavdemod.py`) as a check that the frame really is in the audio.
* **Line-in (`rf recv`)**: the receiver reads only what the ADC recorded.
  Nothing digital crosses between sender and receiver: the frame exists
  between them only as sound on a cable. In Gate 5 that cable is a host
  audio server that resamples it twice; on the bench it is the 3.5 mm cord.

* **Waterfall carrier** (`rf carrier waterfall`): 84 tones at bins 4..87 of
  a 256-sample symbol (750 Hz .. 16.3 kHz at 48 kHz), all the same height,
  plus a 64-sample cyclic lead. Each tone carries 2 bits a symbol as a
  quarter-turn step of its phase from the symbol before (differential, so the
  cable's delay and colouring cancel). On top, every tone of every symbol
  gets a fresh key phase, phimix(link key, "WF" | symbol number): without the
  key each tone's phase is a new random number every symbol, so the sound is
  84 equal tones of random phase = band-limited white noise, an even
  waterfall with nothing repeating. 168 bits a symbol = 24 Hamming(7,4) words
  whose bits sit 12 tones apart = 12 bytes a 320-sample symbol, 14.4 kbit/s at
  48 kHz. Sync: symbol 0 is keyed noise both ends can make, found by
  normalised correlation. Symbol 1 is the phase reference.
* **Static carrier** (`rf carrier static`, forum /t/1248, static_mod v6):
  x = w · m, w = fresh white noise, m = a library atom (Cantor / Thue-Morse
  gate × Weierstrass AM, 65 candidates). Only about 10 of the 65 loudness
  contours are told apart in 16 frames, so 8 atoms are used: 3 bits a
  1024-sample symbol, 140 bit/s. The receiver uses frame energies only.
* **flash_capture** per frame n: (a, b) = FIRE^n of L4's boot-entropy seed,
  k = ⌊Λφ(a)⌋, N = b² + ab − a² (alternates sign, |N| conserved),
  r = {Λφ(a)}·10^6. Λφ is computed exactly up to n = 40; past that it is
  Λφ(a_40) + (n − 40), so r stays at a_40's value.
* **Store**: frame n's row is `(n, k, N, r, symbol, atom, ΔΩ packet as hex)`
  in table `rf`. The store module uses SSE inside itself (`sql open` turns it
  on); the payload stays integer only.

See `docs/LAYER_MAP.md` for the file/symbol map and memory map.

## Bench status (2026-12-18) and the next test

**Where it stands**
* Boots on the H81 Pro BTC from USB (gate4c and later) and in QEMU on Windows.
* H81 sound works since gate5b: Intel HDA 8086:8C20 at 0:27.0, Realtek
  ALC662 codec (vendor 0x10EC0662), DAC nid 2 → out pin nid 20 (green);
  `rf cal` plays S0..S6 with 0 underruns. (Fix: the Intel chipset only sees
  the CPU's cache when snooping is switched on, DEVC bit 11; QEMU hides this.)
* gate5d: the H81's own `rf send 1` check comes back bit-exact (SNR 120 dB).
* Line-in receiver `rf recv` (Gate 5) passes between two QEMUs joined by an
  audio cable, and `rf send n line` passes on one machine looped to itself.
* First real cable (2026-12-18, H81 green → Windows pink): Windows recorded
  the H81's `rf cal` / `rf send` loud enough to clip (mic level 84 %), but
  QEMU-on-Windows (dsound) passed it to the guest ~40 dB down (peak ≤ 300),
  under the old fixed onset floor of 300, and one noise reading was taken
  during a burst. gate5e: onset floor 64, noise from the quietest of 4 looks.

**Simplest real test: the H81 alone, one cable.** Plug a 3.5 mm cable from
the H81's green jack into its own blue (line-in) jack and type
`rf send 1 line`. Pink (mic) jack instead: `rf send 1 line mic`. Expect
`[rx] heard ... samples through the line-in` and `reconstructed bit-exact`.
No Windows, no QEMU: DAC → copper → ADC, both ends this OS.

**The real-cable test.** Both ends run this OS, no Windows program in the
signal path. QEMU on Windows (`dsound`) plays to and records from Windows'
*default* playback and recording devices, set in Windows Sound settings.

1. H81 → Windows (cable: H81 green → Roxio USB "Line" input). Set
   "Line (Roxio Video Capture USB)" as the default recording device, then:

       & "C:\Program Files\qemu\qemu-system-x86_64.exe" -drive file=build\hdgl_substrate_rf.img,format=raw `
         -m 256 -snapshot -audiodev dsound,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0
       Router64-RF> rf recv 60        # in the QEMU window, first
       Router64-RF> rf send 1         # then on the H81 keyboard

   QEMU should print `[rx] heard ...` and `rf frame 1: ... reconstructed bit-exact`.
2. Windows → H81 (cable: Windows green → H81 **blue** line-in; `rf recv`
   picks the Line In jack first, then the mic). Default playback device =
   the Windows green jack. Type `rf recv 60` on the H81, then `rf send 2`
   in Windows QEMU.
3. Keep levels below clipping: Windows mic level ~50 %.
4. If nothing is heard: `[rx] heard N frames, peak level P`. P near 0 = no
   signal (wrong jack/default device, volume); "a signal, but no good frame"
   = too loud (clipping) or too quiet: change the Windows volume and retry.

**After that**: Overlord's raw-Ethernet protocol inside the OS (RTL8168 at
H81 3:0.0 ↔ Windows "Ethernet 8"), as a sealed hatch removable for the final
immutable build; faces private per key, handed off ZCHG-hole style. Windows
bench: QEMU 11.1 (not on PATH, use the full path), Npcap running, scapy only
in Python 3.13, Roxio video driver failed to install (audio works).

## TempleOS face, and our OS inside TempleOS (gate6q..gate6y)

TempleOS V5.03 runs as a face of the lattice: a moiré of this OS, stepped
in lattice ticks on the one core, never handed the machine. It sees only
Omega nodes that this OS answers:

* face firmware (BIOS calls)
* CMOS, PIT, PIC, keyboard controller
* APIC / IO-APIC / HPET pages
* the ATAPI CD node, which is the ISO

There's no hand-off and no shared mailbox. On the H81 it boots to its own
desktop inside the VT-x face, and you can type to it.

**Immutable release.** The face reads TempleOS's own ISO from the stick
(LBA 81920) once per boot. It checks the ISO's fingerprint with the lattice's
own keyed mix, phimix("TempleOS face release", the volume). It says so if
the ISO is not the pinned release:

    [templeos] ISO fingerprint 5B8B8D2E9C62E4BB134D3EBF9E7E18B4: the pinned TempleOS V5.03 release, immutable

The ISO ships in this repo: `release/TempleOS-V5.03.ISO.zip` (unzips to
TempleOS.ISO, 17,350,656 bytes; TempleOS is public domain, Terry A. Davis). To check a copy
without booting: `nasm -f elf64 -I layer8_rf_modem/ tests/isofp.asm -o
build/isofp.o && ld build/isofp.o -o build/isofp && build/isofp TempleOS.ISO`.
Put it on the stick after the image: `install_image_to_disk(0x80, iso,
start_lba=81920)` over the hatch, or any raw writer at byte offset
81920 × 512. Rufus and image installs stop before it.

**Our OS inside TempleOS (mutable sandbox, rebootable).** The image carries a
second build of this OS (`build/inner.bin`, `make` builds it, `-DHDGL_INNER`,
flat 64-bit at 0x21100000) at LBA 1024. The face puts it into the top 64 MB
of TempleOS's memory, which the face firmware reports to TempleOS as
reserved (E820 type 2, E801 and AH=88 stop below it), so TempleOS never
uses it. TempleOS runs it in its own ring 0 with `Call(0x21100000)`.

* Every byte it prints goes to TempleOS's screen (the text at 0x21001000)
  and to the face's console port 0xE9, so this OS shows it too.
* Its first call boots it: its own layer checks, its own lattice, genome and
  say state.
* Its state stays there between calls while the face is kept. That region is
  the sandbox.
* `moire templeos new` restarts TempleOS from the immutable ISO, with a fresh
  copy of the inner OS: the sandbox is rebooted.

| Command | What it does |
|---|---|
| `moire templeos [ticks]` | start the TempleOS face (or resume the kept one) for that many lattice ticks |
| `moire templeos new` | a fresh TempleOS from the release ISO and a fresh sandbox |
| `moire templeos type <text>` | type a line to TempleOS |
| `moire templeos live` | this machine's own keyboard and PS/2 mouse (or the firmware's USB legacy emulation of them) go to TempleOS until Scroll Lock. During every face run, keys and mouse moves go to the face too |
| `moire templeos screen` / `off` | show its screen / give the screen back to the console |
| `moire templeos inner <command>` | our OS inside TempleOS runs the command. The first time, TempleOS is taught `Hdgl("<command>");`, so it can be typed at TempleOS's own prompt afterwards (`Hdgl;` = the boot checks again) |

**The store from inside TempleOS.** `Hdgl("sql open <secret>");`, then
`Hdgl("sql CREATE TABLE …");`, `Hdgl("sql SELECT …");`: the OS inside
hands the line to the face's lattice port 0xED (0xEE = done). This OS
pauses the face, runs it on the HDGL-SQL store on the boot disk (signed,
append-only, survives power cycles), puts the answer back into the face and
types `Hdgl("sql");`, which prints it on TempleOS's screen.

**Comms from inside TempleOS.** `say <words>` inside TempleOS (`moire
templeos inner say hello` or `Hdgl("say hello");`) seals the words with the
inner OS's own secret (`say key <secret>` inside sets it). It hands the
sealed frame, byte by byte, to the face's lattice port 0xEB (0xEC = done).
When the share ends, this OS plays that frame on the cable twice, on
whichever carrier is set (`rf carrier`). This OS never sees the words. The
far end opens them with `hear` and the same secret. `say loop <words>`
inside TempleOS does the whole round trip in software.

Tested: in QEMU (no VT-x there), TempleOS calls the inner OS from its own
prompt. The 6/6 layer checks, `genome`, `say loop` and `Hdgl(...)` print on
TempleOS's screen, and TempleOS carries on. The metal image finds the pinned
ISO and the inner OS on the stick. The VT-x face with the inner OS needs the
H81.

Still to come:

* `hear` into the inner OS (frames passed inward)
* the tunnel from inside
* the sandbox saved to the stick so it survives a power cycle
* all nodes giving their resources to one shared lattice (fabric Omega node
  table, the shared 512 MB gear)

## Overlord hatch (Layer 9, 2026-12-20)

Josef's Overlord (github.com/stealthmachines/Overlord, round 19) inside the
OS: the same RTL8168 bring-up and the same raw-Ethernet protocol (EtherType
0x88B5), so his `tools/remote_control.py` drives this OS. It opens at boot
when an RTL8168 is found ("[overlord] hatch open"); a key on the local
keyboard closes it and the shell carries on; `overlord` opens it again.

* Opcodes as round 19: PING, READ32, WRITE32, READ_BLOCK, PCI_READ,
  DISK_GET_PARAMS, STAGE_WRITE_BLOCK, DISK_WRITE / DISK_READ (BIOS INT 13h,
  reached from long mode through a real-mode thunk, 64 sectors per call),
  GET_BOOT_DRIVE, REBOOT (0xDEADC0DE).
* Staging buffer at **0x10000** (the payload lives at 0x60000): in
  remote_control.py set `STAGE_BUF_ADDR = 0x10000`.
* Remote shell over the same opcodes: WRITE32 the line (≤ 255 bytes) into
  0x0C68100.., then WRITE32 a new sequence number to 0x0C68000; the OS runs
  the line, puts its output at 0x0C69000 (length at 0x0C68008, done =
  sequence at 0x0C68004). Payload commands only (rf, audio, c64, …).
* `overlord disk`: runs the BIOS-disk path locally on the boot drive (read
  LBA 0-7, write them back unchanged, re-read, compare). Passes in QEMU on
  IDE and on a USB stick (xHCI).
* A remote line is acknowledged at once and then runs; while it runs (a listen, a face share), the hatch keeps answering ping and READ32, so the caller can read the output growing at 0x0C69000 and wait for done (0x0C68004). A new line waits until the running one is done.
* Not yet sealed: anyone on the cable can drive it. Next: frames sealed with
  Josef's key; `make NO_OVERLORD=1` leaves it out entirely for
  the immutable close-up.
* QEMU has no RTL8168 model: the network side is tested only on the H81.
* gate6c (after the first H81 try, where ping got no answer): the hatch
  drains the keyboard when it opens and closes only on a key press (Enter's
  release code used to close it at once, so `overlord` seemed not to
  re-open); after a few idle seconds it turns RX off and on and re-arms the
  descriptor, as round 19 does; the NIC's PCIe no-snoop is turned off and
  the descriptors and frames are clflushed (the H81's HDA lesson). It shows
  the first 6 frames it receives (`[overlord] frame N: type 88B5 op 00 from
  …`) and, while nothing arrives, up to 3 lines of link state
  (`[overlord] nothing received yet: link UP/DOWN (PHYstatus …), CR …, RCR …,
  RX descriptor …`). A send the NIC never takes prints `reply not sent`.
* gate6d (second H81 try: gate6c took one frame, Windows' own IPv4 chatter,
  then heard nothing): receive is now a ring of 8 descriptors with 16 KB
  buffers at 0x0C80000, handed back to the NIC one by one and never rebuilt
  while running; interrupts masked (IMR 0) and the status register (0x3E)
  acknowledged. The idle line (`[overlord] idle: link …, CR, RCR, RX next,
  ISR, frames so far`) prints up to 3 times after every burst of traffic.

**No more Rufus.** After booting this version once from the stick, update it
from Windows (elevated PowerShell, Python 3.13 with scapy, Overlord's tools
folder):

    py -3.13 -i remote_control.py
    >>> STAGE_BUF_ADDR = 0x10000
    >>> ping("hello")
    >>> img = open(r"<new version>\build\hdgl_substrate_rf.img", "rb").read()
    >>> install_image_to_disk(get_boot_drive(), img[:2048*512])   # boot + payload (1 MB); the store at LBA 2048 is kept
    >>> reboot()

## Licensing

LICENSING - ALL LICENSING, AS APPLICABLE, for original authors retain their original licensing.

All other files at time of publication of this repo remain property of ZCHG.org persuant but not limited to - https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440

This repo does not have the authority to usurp its parent licensing, that of https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440

(Also in `LICENSE`.)
