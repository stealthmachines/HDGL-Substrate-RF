# Test and evidence matrix

## Evidence rules

- **Source:** parser/handler or implementation exists.
- **Documented test:** project documentation names a test and result.
- **QEMU:** tested in an emulator; not equivalent to physical hardware.
- **Physical:** explicitly recorded on a named board/device.
- **Roadmap:** planned, not implemented evidence.

## Recorded test matrix

| Area | Version / baseline | Environment | Recorded result | What it proves | What it does not prove |
|---|---|---|---|---|---|
| Initial substrate boot | Gate 1 | QEMU profiles | 18/18 profiles | Initial boot chain/payload worked in recorded profiles | Later hardware or firmware variants |
| Audio transport | Gate 3 | HDA / AC'97 paths | Soundcard transport and calibration recorded | Audio subsystem introduced | Every codec or board |
| RF cable | Gate 5 | Two QEMU instances joined by audio cable | Frame received through ADC path | Capture/receive path exercised | Arbitrary physical cable conditions |
| H81 audio | gate5b/c | H81 Pro BTC, ALC662 | README records sound working and real-cable test both ways | Named physical audio path | Other motherboards/codecs |
| TempleOS face | gate6a onward | VM/face path | Face introduced and later evolved | TempleOS guest integration | Every ISO or execution mode |
| Face persistence | gate8f onward | Stick/block store | Save/restore recorded | Session persistence path | Complete disk imaging |
| Face-picture repair | gate9j repairs | QEMU random RAM; H81 | Repaired gates tested; H81 sequence gate9c–gate9i recorded | Specific F12/face-picture faults repaired | Unrepaired images or unrelated display failures |
| HolyC | gate9e onward | TempleOS disk / lattice | Lowering and execution described | HolyC path exists and was developed | Full compatibility with all HolyC programs |
| Wireless | gate9q / rfnet | Linux face and adapter pack | Adapter-lending path documented | Specific wireless architecture | All adapters or networks |
| Firmware fw0 | fw0 | QEMU 8.2, i440fx/q35, 1 GiB random RAM | `gatefw` 8/8 | ROM reset path and listed QEMU checks | Real motherboard cold boot |
| Firmware fw0.1 | fw0.1 | QEMU, several RAM sizes | `gatefw` 9/9 | RAM-by-touch and no-BIOS-shape path in tested QEMU models | RAM above 4 GiB; real DRAM training |
| fw0.1 + TempleOS self | fw0.1 | QEMU ROM and BIOS comparison | Reaches “Loading Compiler”; 176,262 vs 179,986 steps at 150 s | Recorded progress under both paths | Full interactive desktop or universal ISO compatibility |
| RF waterfall loop | fw0.1 | Metal | 4/4 bit-exact | Named RF loop check | General RF reliability |
| Early Analog QEMU rider | gate9r-z | QEMU | PIT omission at TempleOS “Enable IRQ's” recorded and fixed | Specific regression and repair | Other TempleOS boot failures |

## Known historical regression: F12 pictures

The version history records that gate8w stored per-face pictures in RAM but read several picture regions before they had been initialized. QEMU's zeroed RAM hid the fault; real hardware could contain arbitrary bytes.

Observed failures included:
1. Returning from TempleOS could restore an unsaved console picture and then crash at the next prompt.
2. A new face could follow a parent link before it was initialized and hang.
3. An unset console row count could clear an uncontrolled amount of memory.

gate9j repaired the picture table, saved the console before TempleOS covered it, wrote parent state before use, and bounded the row count. The repair was carried across gate8w through gate9i. The record says repaired versions were tested in QEMU after randomizing picture RAM, and gate9c–gate9i were tested on the H81 Pro BTC with the recorded F12 sequence.

## Known historical regression: PIT in Analog QEMU rider

The initial gate9r-z Analog QEMU 2.0 rider omitted PIT channel-0 initialization. The recorded symptom was TempleOS stopping at “Enable IRQ's”. The fix added PIT channel-0 initialization, rebuilt the rider, and rebuilt the release package. The current gate9r-z branch tip includes the repair; the first published artifact did not.

## Test discipline for future entries

Every new test record should include:
- exact version and commit/artifact hash,
- build flags,
- host and guest environment,
- hardware identity or QEMU machine/CPU/memory options,
- exact command,
- expected and observed output,
- pass/fail count,
- known limitations.

Do not promote “source compiles” to “hardware tested.”
