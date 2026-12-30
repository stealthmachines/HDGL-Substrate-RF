# Test and evidence register

## Evidence classes

Use [CANON.md](CANON.md). Source existence, build success, QEMU behavior, physical hardware and release packaging are separate claims.

## Firmware test entry point

The Makefile defines `gatefw` as a dependency on `all rom` followed by `sh tests/gatefw.sh`. Checked-in [docs/FIRMWARE.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/FIRMWARE.md) records fw0 8/8 checks and fw0.1 9/9 checks under QEMU 8.2, i440fx and q35, with 1-GiB configured RAM. Reported observations include runtime prompt/layer checks, PCI census, HDA codec response, q35 AHCI/SQL, keyboard input and clean stop under a Pentium III CPU model.

These are repository-recorded results; this vein4 audit did not rerun them.

## Other evidence locations

[docs/WIRELESS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/WIRELESS.md), [docs/ANALOG-SELF.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/ANALOG-SELF.md) and [docs/HOLYC_SCRIPTS.md](https://github.com/stealthmachines/HDGL-Substrate-RF/blob/a69d241ef15f2a7c5eb05ee5651a4eefb3324bdf/docs/HOLYC_SCRIPTS.md) contain their own test and limitation narratives. Preserve target machine, exact revision and setup with every result.

## Minimum test ledger

| Feature | Source | Build | QEMU | Physical hardware | Release |
|---|---|---|---|---|---|
| BIOS boot | Present | Exact build required | Exact test required | Name board | Name image/hash |
| ROM reset-vector boot | Present | `make rom` | `make gatefw` records tests | Not established by firmware doc | Artifact-specific |
| UEFI entry | Present | `make uefi` | Separate test required | Separate board test | Artifact-specific |
| Runtime `cat` | Handler present | Variant-specific | Not claimed here | Not claimed here | Not claimed here |
| Runtime `exec` | Handler present | Variant-specific | Not claimed here | Not claimed here | Not claimed here |
| Overlord | Strand present | Build-flag dependent | Exact test required | Device-specific | Artifact-specific |
| Wi-Fi lending | Payload and guide present | Driver-pack dependent | Exact guest test | Adapter-specific | Stick package-specific |

## Test report format

Record commit and source blob hashes, build command and defines, artifact SHA-256/size, emulator version/machine/RAM/CPU or physical board/device IDs, test script/exit status, complete output, failures and exclusions.

“Not established in this audit” is a valid result. Never fill an evidence cell from a neighboring version or recollection.
