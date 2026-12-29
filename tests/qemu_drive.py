#!/usr/bin/env python3
# qemu_drive.py — boot the image in QEMU and type shell lines over COM1.
# usage: qemu_drive.py IMG LOG "line1" "line2" ...  [-- extra qemu args]
# Waits for a prompt (Router64-RF> / c64> / alpine> ) before each line, types
# it one character at a time (the router echoes), and writes the whole serial
# (QD_PERSIST=1 drops -snapshot so the disk keeps what the guest wrote)
# transcript to LOG. Exit 0 when every line got its next prompt.
import os, sys, time, subprocess, select

def main():
    args = sys.argv[1:]
    extra = []
    if "--" in args:
        k = args.index("--"); extra = args[k+1:]; args = args[:k]
    img, log, lines = args[0], args[1], args[2:]
    cmd = ["qemu-system-x86_64", "-display", "none", "-no-reboot", "-monitor", "none",
           "-drive", f"file={img},format=raw,if=" + os.environ.get("QD_IF","ide"), "-serial", "stdio"]
    if not os.environ.get("QD_PERSIST"):      # QD_PERSIST=1: writes reach the image
        cmd.insert(cmd.index("-drive"), "-snapshot")
    cmd += extra if extra else ["-m", "128"]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(os.environ["QD_STDERR"], "wb") if os.environ.get("QD_STDERR") else subprocess.DEVNULL)
    buf = bytearray()
    prompts = (b"Router64-RF> ", b"c64> ", b"alpine> ", b"world> ")

    def wait_prompt(start, limit):
        t0 = time.time()
        while time.time() - t0 < limit:
            r, _, _ = select.select([p.stdout], [], [], 0.5)
            if r:
                d = os.read(p.stdout.fileno(), 65536)
                if not d: return False
                buf.extend(d)
                tail = bytes(buf[start:])
                if any(tail.rstrip(b" ").endswith(q.rstrip(b" ")) for q in prompts) and tail.endswith(b" "):
                    return True
        return False

    ok = wait_prompt(0, 120)
    for ln in lines:
        if not ok: break
        start = len(buf)
        for ch in ln.encode() + b"\r":
            p.stdin.write(bytes([ch])); p.stdin.flush(); time.sleep(0.01)
        limit = 1800 if ln.startswith("genome") else 120
        ok = wait_prompt(start + len(ln), limit)
    time.sleep(1.0)                      # let the audio backend drain
    p.terminate()
    try: p.wait(timeout=10)
    except subprocess.TimeoutExpired: p.kill(); p.wait()
    open(log, "wb").write(bytes(buf))
    sys.exit(0 if ok else 1)

main()
