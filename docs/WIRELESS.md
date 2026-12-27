# Getting a bare machine online over wireless

You are at a machine that runs rfOS and has no internet. It cannot fetch a
driver, a manual or an answer. Whatever gets it online is already on the stick.
This guide is on the stick too, so it can be read at that machine:

    wifi help        lists the parts of this guide
    wifi help 3      reads part 3
    wifi more        the next page

It is written for a person, and for a local AI that has only this file. Every
fact is given where it is used. Part 12 says what is proven and what is not.

## 1 Get online now

1. `wifi hw` shows each network device and whether a driver here knows it.
   It changes nothing.
2. `wifi` starts. The first question takes a while: a Linux has to start.
3. Pick a network by its number. Enter listens again. For a hidden network,
   type its name.
4. Type its key. A dot shows for each letter. See part 15 for where it goes.
5. When it says "online", the rfOS prompt is back. `wormhole` opens the ark's
   terminal, `quit` or `exit` leaves it.

    wifi wired       the same for a cable, if rfOS has no words for that card
    wifi off         gives the adapter back and ends the Linux
    quit, exit       at the wifi> prompt: stops it

Each session uses a random hardware address, and no computer name is sent.
A phone hotspot is the easiest first network: it has no login page.

## 2 Find out what this machine has

These are rfOS commands. They only look; they need no network.

    wifi hw          the computer's model, its USB controllers, and each
                     network device with the driver that knows it
    usb              what is plugged into USB
    hw               every device rfOS found, as one count
    cores            the processor's cores
    disk             the disks
    help hardware    the rest

`wifi hw` answers like this:

    [wifi] 168c:002b  wireless, class 0280, revision 0001, made as 1a3b:2c37
           at 0300, windows f7c00004 00000000 00000000 ...
           driver on this stick: ath9k

The one fact that matters is the first: the PCI ID, VVVV:DDDD. VVVV is the
maker, DDDD the chip. The name on the box or the laptop does not settle it.
"made as" is the card's own maker and model. Class 0280 is wireless, 0200 a
cable. An adapter on USB does not show there; `usb` lists it.

Write the ID down. It is what a helper will ask for first.

Common makers:

    168C  Atheros / Qualcomm       14C3  MediaTek
    17CB  Qualcomm (newer)         1814  Ralink
    8086  Intel                    14E4  Broadcom
    10EC  Realtek                  11AB  Marvell

## 3 Get help: the ark, and `talk`

You do not need a good connection. A slow one that carries small UDP packets
is enough: each line you type is one sealed packet of at most 203 letters.

    wormhole               opens the ark, a place people and bots share
    look                   where you are and who is there
    n s e w u d            walk (north south east west up down)
    talk <words>           says it to everyone there
    quit                   back to rfOS; `wormhole` opens it again

Say what you are stuck on and give the ID from part 2, for example:

    talk my card is 168c:002b, wifi says "none heard yet". Any ideas?

What travels is an hdgl:// frame, sealed on this machine and opened only by the
relay. Today the relay answers machines outside its owner's home only if the
owner's key is on the stick. Without it, `wormhole` says that no answer came.

## 4 No adapter works at all: other ways out

A CABLE
    `wifi wired`, into any router or wall port.
SOUND
    rfOS machines can already pass sealed words to each other as sound, by a
    speaker and a microphone or an audio cable. No network is involved:

        say <words>        speaks them as tones, sealed
        hear 20 mic        listens 20 seconds on the microphone, prints them
        say key <secret>   both ends set the same secret; without one, a
                           public secret is used, and anyone can read it
        zchg://<name>      asks the other machine for a name it publishes
        tunnel mic         on the other machine: answers such requests

    So a second computer that runs rfOS and is online can be your way to help:
    someone at it types your words into its `wormhole`, and says the answer
    back. Passing it on without a person in between (your `wormhole` straight
    through sound to an online computer's relay link) is not built yet.
    Proven over a real audio cable and between two emulated machines. Not
    yet tried with a laptop's built-in speaker and microphone across open air.
AN ARK TERMINAL BUILT BY EAR
    For a machine that has a browser and a microphone but no internet. Someone
    reads out one line, 100 things to type (tools/speaker/TRANSCRIPT.txt), and
    it is saved as ark.html. Opened, that page hears tones from the speaker
    beside it, becomes a chat by sound, and is handed `burn`: a small rfOS
    with its own stick writer, for Windows, Mac and Linux. A computer started
    from that stick hears the whole rfOS over an audio cable in five minutes
    and writes it over itself. All of it plays from tools/speaker/mother.html,
    in any browser. The person at the online end still passes words on to the
    ark. Tried with simulated sound only, not yet in a room.
BY HAND
    `wifi hw` and a pen: take the ID to any computer that is online.

## 5 When it doesn't work

"no such network adapter in this machine"
    The adapter is on USB, or switched off in the firmware's setup menu.
"driver on this stick: none knows it"
    See part 9.
"no adapter pack on this stick"
    Only the start of the image was written. Write the whole image.
"without a usable window"
    The firmware gave the adapter no address, or one above 4 GB. Not handled.
    Look in the setup menu for "Above 4G decoding" and turn it off.
"no driver here took this adapter"
    The lines under it are Linux's own. "firmware ... failed" names a missing
    file: part 9, step 4.
"none heard yet"
    The wireless switch or Fn key is off, or nothing is near.
"the network says the key is wrong"
    Pick the network again. Capitals count.
"it didn't answer in a minute"
    Often too far away. Move closer, or try another network.
"joined, but it gave no address"
    The network's own DHCP was silent. Pick it again.
Online, but `wormhole` gets no answer
    A login page (hotel, airport) or a network that blocks UDP. Use another.

## 6 Which adapters

A PCI adapter works if a driver on the stick lists its ID. `wifi hw` looks
that up. The stick has Linux's drivers for these families:

    Atheros    ath5k ath9k ath10k          many need no firmware file
    Intel      iwl3945 iwl4965 iwlwifi     each needs its firmware
    Realtek    rtl8xxx (rtlwifi) rtw88 rtw89
    MediaTek   mt76
    Ralink     rt2800
    Broadcom   brcmsmac brcmfmac           b43 chips lack their firmware here
    Wired      Intel e1000 e1000e, Realtek r8169 8139

A USB adapter (a dongle) works on Intel chipsets of the 7, 8 and 9 series
(H81 among them) when rfOS runs its own xHCI (`usb`). With no wireless card
on PCI, `wifi` moves every USB device that is not rfOS's own keyboard, mouse
or stick over to an EHCI controller, and lends that controller whole. Ports
0-7 go to the EHCI at 00:1D.0, 8-13 to the one at 00:1A.0. rfOS's own
devices stay on the xHCI; `wifi off` puts the ports back. Plug the dongle
into a port of its own, not into a hub that also holds the stick. The USB
drivers come from Alpine (part 16). First one: TP-Link Archer T3U Plus
(RTL8822BU, USB 2357:0138, rtw88_8822bu). It runs at USB 2 speed there.

Not covered: USB adapters on other chipsets (the X58's ICH10, AMD), WPA3-only
networks, company logins (EAP), WEP, login pages, IPv6, adapters whose
window sits above 4 GB.

## 7 How it works

1. Each maker's wireless chip needs a long driver of its own, and often a
   firmware file. Linux has those drivers.
2. rfOS starts a small Linux as a face. rfOS carries out its instructions one
   by one itself. No VT-x; the CPU never runs that Linux directly.
3. rfOS finds the adapter by its PCI class: 0280 wireless, 0200 wired. It lends
   the face that one device, through rfOS's hardware gate, and nothing else.
4. The face joins the network and gets an address.
5. rfOS hands the face finished datagrams. They are sealed before the face sees
   them, so no rfOS key ever enters Linux.

This is ordinary digital computing: an instruction interpreter, PCI, IP, UDP.
It bends one rfOS rule on purpose, for one device: a face sees real hardware.

## 8 The five problems, and what solves them

Any system that lends a real device to stepped or emulated code meets these.

THE ADAPTER WRITES TO MEMORY BY ITSELF (DMA)
    It uses machine addresses. If the face's address X really is X + offset,
    the adapter writes in the wrong place and corrupts the host.
    Solved by giving the face's RAM the same address on both sides:

      face address           machine address     use
      00000000-000FFFFF      + 10000000          first MB; never given to the
                                                 adapter
      00100000-100FFFFF      none                a hole
      10100000-34FFFFFF      the same            all the RAM Linux uses

    Limit: this trusts Linux to give the adapter correct addresses. It is not
    a wall. A wall is the chipset's DMA remapping (VT-d, AMD-Vi), unused here.

A LAPTOP'S CARD SITS BEHIND A BRIDGE, AND MAY BE ASLEEP
    Before lending it, rfOS lets each bridge in front of it pass memory both
    ways (PCI command, bits 1 and 2), and sets the card's power state to D0.
    Without the first, the card is seen but its DMA goes nowhere.

THE ADAPTER'S REGISTERS
    An address inside the lent window goes to the same machine address, same
    width. Every other device address is refused. When Linux writes a BAR, only
    a kept copy changes; the device never moves.
    A window's size is found the usual way: decoding off, write all ones to the
    BAR, read it back, restore it.

INTERRUPTS
    The adapter's interrupt pin stays off (PCI command, bit 10). rfOS reads
    "interrupt waiting" (PCI status, bit 3), which works with the pin off, and
    then raises line 11 in the face's own interrupt controller. MSI is not
    compiled into the kernel.

TIME
    A radio has real deadlines, so the face runs on real time: 100 ticks a
    second, the CPU's own counter, and its rate passed as tsc_early_khz=.
    rfOS runs the face 20 ms at most, then looks at the keyboard, so the user
    always has the machine.

## 9 Adding an adapter

Do this on another computer, one that is online and runs Linux. Then carry the
stick over. rfOS's own code does not change.

1. Get the PCI ID (part 2).
2. Find its driver:
       grep -i 'v0000VVVVd0000DDDD' /lib/modules/$(uname -r)/modules.alias
   The last word on the line is the driver. No line on a recent Linux means
   Linux has no driver for it: use another adapter.
3. In the kernel's settings (tools/adapter-pack/face.config) turn that driver
   on as a module, and build the kernel.
4. List the firmware it wants:
       modinfo -F firmware DRIVER
   Copy those files from /lib/firmware to FW/vvvv/ (the maker's ID, small
   letters), keeping their folders, with the maker's licence beside them.
5. Build the pack and write it to the stick's image:
       KERNEL=kernel.bin MODS=mods BIN=bin FW=FW CMD='...' \
         sh tools/adapter-pack/pack.sh pack
       dd if=pack of=rfos-road.img bs=512 seek=524288 conv=notrunc
   CMD is the line shown in part 11.
6. In rfOS, `wifi hw` should now name the driver.

If the machine has no other way online at all: a phone sharing its connection
over USB goes the way of a USB adapter (part 6) when its driver is in the
pack (rndis_host, cdc_ether). A cable in a wired port works too: `wifi wired`.

## 10 Formats: the stick and the pack

Sectors are 512 bytes. Numbers are little-endian.

    sector    what
    1216      wormhole module, 32 sectors, runs at 0E700000 (hex)
    1248      wifi module (lend.asm), 64 sectors, runs at 0E780000 (hex)
    81900     the owner's key: "RFOSKEY1", then 32 bytes
    524288    the adapter pack

The pack's first sector:

    offset  size  field
    0       8     "RFADAPT1"
    8       4     kernel, bytes
    12      4     file system, bytes (cpio, newc, not compressed)
    16      4     kernel's load address, 11000000 (hex)
    20      4     kernel's entry address
    24      4     this guide: first sector, counted from the pack's start
    28      4     this guide, bytes
    32      4     driver table: first sector, counted the same way
    36      4     driver table, rows
    64      320   kernel command line, ends in a zero byte
    384     12x10 per maker: PCI vendor, first sector, bytes. Maker 0C03
                  holds the firmware of every USB adapter

The kernel starts at the pack's second sector, then the file system, then each
maker's firmware (only the lent adapter's maker is read), this guide and the
driver table. Each starts on a sector of its own.

A driver table row is 24 bytes, 21 rows a sector: vendor (2), device (2, FFFF
for any), driver name (20, ends in zero).

## 11 Formats: the face

What the face finds: PCI 00:02.0; memory BARs as the machine has them; port
BARs and the ROM read as zero; interrupt line 11, pin A; one function.

The line between rfOS and the face, 32-bit port accesses:

    port   write                             read
    5E0    next 4 bytes of a frame           next 4 bytes of the waiting frame
    5E4    frame done: kind << 16 | bytes    head of the waiting frame, or 0
    5E8    done with the waiting frame

    kind   from    content
    T      face    text for the screen
    S      face    one byte: 1 online, 0 not
    H      face    no bytes: the next line typed is a secret (part 15)
    K      rfOS    a line the user typed
    U      both    a datagram; from rfOS, IPv4 address (4) and port (2, network
                   order) come first

At most 2044 bytes a frame, 32 frames waiting each way.

The kernel is vmlinux made flat (objcopy -O binary), 64-bit, entered in long
mode with an identity page map and Linux's usual boot page. No BIOS call, boot
loader or CD is involved. Settings that matter:

    PHYSICAL_START=0x11000000, not relocatable    loaded where it runs
    no SMP, no ACPI, no MSI                       one stepped CPU
    HZ=100, periodic ticks                        each tick costs time
    UNWINDER_ORC off                              it sorts a large table for
                                                  each driver, very slow here
    AES, CCM, CMAC built in                       WPA2 needs them

    command line: console=ttyS0 pci=conf1 nolapic noapic noirqdebug nohpet
                  panic=0 quiet
    for Proxmox's kernel (part 16), also: pci=nomsi acpi=off nosmp
                  mitigations=off. Its entry is in .init.text, so the
                  pack's entry field says where (ENTRY= to pack.sh)

## 12 What is proven

As of 24 December 2026, branch rfnet. QEMU emulates every instruction here, on
the way to rfOS emulating them again, so nothing below says how fast it is.

    Works in QEMU
      `wifi wired`, a card rfOS has no words for: driver, address, `wormhole`
      to a stand-in ark and back. Also with memory full of random bytes, and
      with the card behind a PCI bridge
      `wifi`, a radio simulated inside the face: hears the network, joins it
      with its WPA2 key
      `wifi hw`, `wifi help`, `wifi more`
    Works in QEMU, 27 December 2026 (gate9r-l)
      the Proxmox pack (part 16): Proxmox's own kernel up in 89 s, e1000
      found, an address by DHCP, online at 96 s; its 97 MB core alone:
      up in 81 s, online the same way
      `usb ehci`: the 154 MB pack read only through rfOS's own EHCI
      `usb uhci`: keys from a USB keyboard on a UHCI reach the prompt
    Built, not yet run
      a USB adapter's controller lent (part 6), the key's dots and wipes
      (part 15)
    Not tried yet
      any real wireless card, the Atheros 168C:002B included
      any real machine at all for `wifi`
      how long the first question takes there
      a makers' firmware file being loaded (Intel, Realtek, MediaTek...)


## 13 Testing without the hardware

QEMU has no wireless adapter, so the two halves are tested apart.

The lending, with a wired card rfOS has no words for; then type `wifi wired`:

    qemu-system-x86_64 -m 1200 -drive file=IMAGE,format=raw,if=ide \
      -nographic -nic user,model=e1000

The Wi-Fi join, with a radio simulated inside the face: add hwsim.sh, hostapd
and the mac80211_hwsim driver to the pack, and "hwsim" to the command line.

rfOS runs without an interrupt table, so a fault in rfOS itself restarts the
machine. QEMU's `-d int,cpu_reset -D FILE` shows the address; the names are in
build/substrate.map.

## 14 Files, and whose they are

    phyllotaxis/strands/lend.asm              `wifi`: the lending
    phyllotaxis/strands/wormhole.asm          `wormhole`: the ark's terminal
    phyllotaxis/manifold/face_gateless.asm    the instruction stepper
    tools/adapter-pack/                       how the pack is built

rfOS is ZCHG.org's:
https://zchg.org/t/legal-notice-copyright-applicable-ip-and-licensing-read-me/440
The pack also holds others' work under their own licences: Linux 6.12.63 and
BusyBox (GPL-2.0), wpa_supplicant (BSD), and the makers' firmware (each with
its licence beside it). Whoever passes the image on also owes the GPL parts'
source: the versions above, tools/adapter-pack/ and its face.config.

## 15 The network's key: who can see it

The face asks for it with an H frame. Then, for that one line:

    the screen       a dot for each letter; the serial line gets '*'
    history          not kept; the arrows recall nothing into or out of it
    rfOS's commands  none reads it: it goes to the face and to nothing else
    rfOS's copies    the typed line is wiped when the face has it, and so is
                     its frame, the moment the face reads it
    the hatch        while an adapter is lent, `overlord` refuses to read or
                     write the face's RAM, `wifi`'s own memory and the line
                     being typed. Its answer there is zeros
    `wifi off`       wipes the face's RAM, where the key was, before the hatch
                     may read it again

The face itself must keep the key: it needs it to join again when the
network goes away. It lives there in wpa_supplicant's memory and nowhere
else. It is never written to the stick.

What this does not stop: someone at this keyboard watching your fingers, a
key logger between the keyboard and the machine, or the network's own
router, which knows its key.

## 16 Drivers strip-mined from Proxmox, for USB

USB adapters need Linux's USB host drivers and each maker's driver and
firmware. tools/adapter-pack/proxmoxusb.sh takes them from the Proxmox Backup
Server ISO (4.2-1, its kernel 7.0.0-3-pve) the way alpinelite.sh takes the
light Alpine's: the driver files of the listed kinds and what they lean on,
and nothing else of Proxmox. A driver file loads only into the kernel it was
built for, so the face boots that ISO's own kernel, unchanged.

    sh tools/adapter-pack/proxmoxusb.sh ISO BIN OUT

    OUT/wifi.pack     97 MB, the core: what gets out from nearly any
                      machine. The kernel (58 MB), 76 drivers (27 MB): the
                      onboard wired cards most boards carry (e1000, e1000e,
                      igb, igc, r8169, tg3, alx, atl1c), USB Ethernet and a
                      phone sharing its connection (r8152, ax88179, asix,
                      cdc_ether, cdc_ncm, cdc_mbim, rndis_host, ipheth,
                      qmi_wwan), the USB host controllers, the radio stack
                      and WPA2's ciphers, the USB wifi families most
                      dongles are (rtw88 *u, the T3U Plus among them,
                      rtl8xxxu, mt7601u, mt76x0u, mt76x2u, mt7921u,
                      ath9k_htc, rt2800usb, carl9170); their firmware (2 MB:
                      a USB adapter's under maker 0C03, an onboard card's
                      under its PCI vendor). Put it on the stick with
                      drop-iso as the rider "wifi"
    OUT/wifi-aux.tar.xz
                      49 MB (173 MB unpacked), the rest, for later: every
                      other USB and PCI wireless and wired adapter's driver
                      (149: Intel's iwlwifi, rtw89, brcmfmac, mwifiex,
                      ath10k, ath11k and the rare old families) and its
                      firmware, as lib/modules and lib/firmware. A stopgap:
                      the way on is hardware that describes itself, one
                      class at a time, not more drivers
    OUT/proxmox-drivers.tar.xz
                      18 MB, for rfOS to borrow, as alpine-drivers.tar.xz:
                      the kinds the light Alpine had none of: every wireless
                      family, TV tuners, sound cards, the motherboard
                      speaker (pcspkr). No firmware

Josef, 27 Dec 2026: what is most likely to get out everywhere goes in the
core, the rest is an auxiliary download. The core is listed by name in
proxmoxusb.sh (CORE). Most of what is left of its size is the stock kernel.
Of the firmware a driver names, only the newest of each kind is taken: a
driver asks for its newest first, so the older are never read (Intel's
100 MB of firmware is mostly older versions of the same files).

The kernel's tick is 1000 a second; the face's clock follows whatever tick
its kernel sets.
