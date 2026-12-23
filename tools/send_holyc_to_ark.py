#!/usr/bin/env python3
"""
send_holyc_to_ark.py: HolyC -> L_i(z) gate words -> ark telnet -> rfOS.

From Josef's send_holyc_to_ark.py (2026-12-23 07:36), refactored to rfOS:

1. Lowers a HolyC file with tools/holyc_to_lz.py (the twin of rfOS's own
   pass), so the words are the ones rfOS would make of it.
2. Encodes them as Ascii85 atoms ('!'..'u', no 'z' shorthand).
3. Connects to ark telnet (default 127.0.0.1:2323), optionally sends
   `seed <hex a> <hex b>`, then the program.
4. Decodes the `ZPHI4096:<320 atoms>` lines that come back into the cell's
   exact a and b (64 base-4096 limbs each).

What changed for rfOS, and why:
  * A visitor's line reaches rfOS as one say frame, "Q hdgl://world <visitor>
    <line>", and a say frame holds 227 bytes, so ark telnet cuts a line at
    203 characters. A program longer than 19 words goes as `exec+ <atoms>`
    lines and a last `exec <atoms>` line that runs it (rfOS joins them, at
    most 1024 bytes = 128 words, Josef's limit).
  * rfOS holds a and b as 768-bit two's complement, so a negative value
    comes back as 2^768 - |v|; it is shown signed here.
  * Josef's parity N_E - N_phi == 2a^2 holds for every a and b (it is an
    identity), so it checks this decoding, not the gate. The gate's own
    check runs in rfOS: after each FIRE / WATER the cell's norm must flip.

This runs on a host (it is not part of the OS).

    python3 tools/send_holyc_to_ark.py prog.HC --dry-run
    python3 tools/send_holyc_to_ark.py prog.HC --host <ark telnet> --seed 5 3
"""
import argparse
import base64
import socket
import struct
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from holyc_to_lz import lower_holyc, emit_bytecode, disasm_bytecode, NotGiven  # noqa: E402

# Standard Ascii85 alphabet (ASCII 0x21 '!' .. 0x75 'u'), the one rfOS reads.
# (ark telnet's hdgl_atoms.c holds Josef's 85 sound atoms, 5 gates x 17,
# not a text table; if a text table is ever wanted, put it here.)
STD_A85 = bytes(range(0x21, 0x76))
HDGL_ATOM_TABLE = STD_A85
TO_HDGL = bytes.maketrans(STD_A85, HDGL_ATOM_TABLE)
FROM_HDGL = bytes.maketrans(HDGL_ATOM_TABLE, STD_A85)

LINE_MAX = 203          # ark telnet: SAY_MAX 227 - len("Q hdgl://world %08x ")
WORD_ATOMS = 10         # one 8-byte gate word = 10 atoms


def encode_atoms85(data: bytes) -> str:
    raw = base64.a85encode(data, foldspaces=False, wrapcol=0, pad=False, adobe=False)
    expanded = raw.replace(b"z", b"!!!!!")      # fixed 5 atoms per 4 bytes
    return expanded.translate(TO_HDGL).decode("ascii")


def decode_atoms85(atom_str: str) -> bytes:
    std = atom_str.encode("ascii").translate(FROM_HDGL)
    return base64.a85decode(std, foldspaces=False, adobe=False)


def exec_lines(bytecode: bytes) -> list[str]:
    """The program as world lines: exec+ ... and a last exec ..."""
    atoms = encode_atoms85(bytecode)
    per = (LINE_MAX - len("exec+ ")) // WORD_ATOMS * WORD_ATOMS
    parts = [atoms[i:i + per] for i in range(0, len(atoms), per)] or [""]
    return ["exec+ " + p for p in parts[:-1]] + ["exec " + parts[-1]]


def signed768(v: int) -> int:
    return v - (1 << 768) if v >> 767 else v


def unpack_zphi4096_response(atom_str: str) -> dict:
    raw = decode_atoms85(atom_str.strip())
    if len(raw) != 256:
        raise ValueError(f"Expected 256 decoded bytes for ZPHI4096 cell, got {len(raw)}")
    a_limbs = list(struct.unpack("<64H", raw[:128]))
    b_limbs = list(struct.unpack("<64H", raw[128:]))
    if not all(0 <= d < 4096 for d in a_limbs + b_limbs):
        raise ValueError("Corrupt base-4096 digit (> 4095) in exported cell")
    a_val = b_val = 0
    for d in reversed(a_limbs):
        a_val = (a_val << 12) | d
    for d in reversed(b_limbs):
        b_val = (b_val << 12) | d
    a_val, b_val = signed768(a_val), signed768(b_val)
    n_phi = -(a_val * a_val) + (a_val * b_val) + (b_val * b_val)
    n_e = (a_val * a_val) + (a_val * b_val) + (b_val * b_val)
    return {"a_limbs": a_limbs, "b_limbs": b_limbs, "a": a_val, "b": b_val,
            "n_phi": n_phi, "n_e": n_e,
            "parity_ok": (n_e - n_phi) == 2 * (a_val * a_val)}


def send_and_receive(host: str, port: int, commands: list[str], timeout: float = 3.0) -> list[str]:
    collected: list[str] = []
    with socket.create_connection((host, port), timeout=timeout) as sock:
        sock.settimeout(0.5)
        try:
            while chunk := sock.recv(4096):
                for line in chunk.decode("utf-8", errors="replace").splitlines():
                    if line.strip():
                        print(f"[ark-telnet] {line}")
        except socket.timeout:
            pass
        for cmd in commands:
            print(f"\n>>> TX: {cmd[:76]}{'...' if len(cmd) > 76 else ''}")
            sock.sendall((cmd + "\r\n").encode("ascii"))
            deadline = time.monotonic() + timeout
            sock.settimeout(0.25)
            buf = ""
            while time.monotonic() < deadline:
                try:
                    data = sock.recv(4096)
                    if not data:
                        break
                    buf += data.decode("utf-8", errors="replace")
                    while "\n" in buf:
                        line, buf = buf.split("\n", 1)
                        clean = line.strip().lstrip("> ").strip()
                        if clean:
                            collected.append(clean)
                            if "ZPHI4096:" in clean:
                                deadline = time.monotonic() + 0.6
                except socket.timeout:
                    continue
        try:
            sock.sendall(b"quit\r\n")
        except OSError:
            pass
    return collected


def main():
    ap = argparse.ArgumentParser(description="Lower HolyC to L_i(z) and run it on rfOS through ark telnet")
    ap.add_argument("hc_file", help="a HolyC (.HC) file")
    ap.add_argument("--host", default="127.0.0.1", help="ark telnet host (default 127.0.0.1)")
    ap.add_argument("--port", type=int, default=2323, help="ark telnet port (default 2323)")
    ap.add_argument("--seed", nargs=2, metavar=("HEX_A", "HEX_B"),
                    help="seed cell 0 = a*phi + b before the program (e.g. --seed 5 3)")
    ap.add_argument("--dry-run", action="store_true", help="show the words and the lines, send nothing")
    args = ap.parse_args()

    src = Path(args.hc_file).read_text(encoding="latin-1")
    try:
        L = lower_holyc(src)
    except NotGiven as e:
        sys.exit(f"not given yet: {e}")
    bytecode = emit_bytecode(L)
    if len(bytecode) > 1024:
        sys.exit(f"{len(bytecode) // 8} words: a visitor's program is 128 words at most")

    print("=== L_i(z) GATE WORDS ===")
    disasm_bytecode(bytecode, L)
    lines = exec_lines(bytecode)
    print(f"\n{len(bytecode)} bytes ({len(bytecode) // 8} words) -> "
          f"{len(encode_atoms85(bytecode))} atoms, {len(lines)} line(s)")

    tx = []
    if args.seed:
        tx.append(f"seed {args.seed[0]} {args.seed[1]}")
    tx += lines
    if args.dry_run:
        print("\n".join(tx))
        return

    responses = send_and_receive(args.host, args.port, tx)
    print("\n=== FLOAT4096 EXPORTS ===")
    n = 0
    for line in responses:
        if "ZPHI4096:" in line:
            cell = unpack_zphi4096_response(line.split("ZPHI4096:", 1)[1])
            n += 1
            print(f"\n[Export #{n}] decode parity: {'PASS' if cell['parity_ok'] else 'FAIL'}")
            print(f"  a*phi + b : {cell['a']}*phi{cell['b']:+d}")
            print(f"  a limbs   : {sum(1 for d in cell['a_limbs'] if d)}/64 non-zero")
        else:
            print(f"[RX] {line}")
    if n == 0:
        print("No ZPHI4096 lines came back (does the program call Export(x)? is rfOS on the cable?)")


if __name__ == "__main__":
    main()
