# Test matrix and interpretation

## Test entry points present in the tree

| Test/script | Area | What its existence establishes | What must be recorded for a result |
|---|---|---|---|
| `tests/gate1.sh` … `gate5.sh` | early gates, layers, sound/store | test definitions exist | command, output, host/emulator, source ref |
| `tests/gate_suite.sh` | broader gate suite | suite entry point exists | per-test pass/fail and skipped cases |
| `tests/gatefw.sh` | firmware ROM | fw test script exists | QEMU version, machine, RAM, CPU, serial log |
| `tests/gateuefi.sh` | UEFI path | UEFI test script exists | firmware/OVMF version, disk layout, output |
| `tests/holyc/check.sh` | HolyC lowering and parity | test script exists | compiler/runtime version, full output |
| `tests/holyc/world.py` | visitor/exec behavior | test definitions exist | exact invocation and test counts |
| `tests/qemu_drive.py` | QEMU drive support | helper exists | QEMU args, disk image checksum |
| `tests/wavcheck.py`, `wavdemod.py` | audio/waveform | helpers exist | source WAV checksum, expected/actual decode |
| `tests/phi_pool_ref.c`, `face_ref.c`, `delta_ref.c` | reference implementations | comparison programs exist | compiler flags and exact comparison output |

## Repository-reported results (not freshly run here)

- Firmware fw0: 8/8; fw0.1: 9/9 in QEMU 8.2, documented in `docs/FIRMWARE.md`.
- Gate 1 historical hosted ELF target has a documented `substrate_linked` segfault failure; the firmware notes say this was also present on an earlier untouched gate.
- HolyC check suite and visitor world checks are described in `docs/HOLYC_SCRIPTS.md`; the document reports parity checks, random format comparisons and visitor-isolation cases.
- Wireless and physical hardware results are described in `docs/WIRELESS.md` and `docs/VERSIONS.md`; identify their specific board/gate rather than generalizing.

## Test report template

```text
Source ref:
Commit:
Tree:
Build target:
Build flags:
Artifact SHA-256:
Host OS/toolchain:
QEMU version/machine/CPU/RAM OR physical board/BIOS:
Test command:
Exit code:
Passed:
Failed:
Skipped:
Full log location:
Known limitation:
```

A test script checked into the repository is not a test result. A QEMU pass is not a hardware pass. A hardware pass on H81 is not proof on X58 or a different NIC.
