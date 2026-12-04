#!/usr/bin/env python3
"""Assemble everything and build the boot disk: python build.py"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
ASM = os.path.join(ROOT, "tools", "z80asm", "target", "release", "z80asm")
B = os.path.join(ROOT, "build")


def run(*a):
    print(" ".join(a))
    subprocess.run(a, check=True)


def main():
    os.makedirs(B, exist_ok=True)
    if not os.path.exists(ASM + (".exe" if os.name == "nt" else "")):
        run("cargo", "build", "--release", "--manifest-path",
            os.path.join(ROOT, "tools", "z80asm", "Cargo.toml"))
    for n in ("ipl", "main_n", "main_80", "sub", "format", "diskcopy", "delete", "copy", "ren"):
        run(ASM, os.path.join(ROOT, "src", n + ".asm"), os.path.join(B, n + ".bin"), os.path.join(B, n + ".sym"))
    out = os.path.join(ROOT, "DISKBASIC.d88")
    args = [sys.executable, os.path.join(ROOT, "tools", "d88disk.py"), "build", out,
            "--ipl", os.path.join(B, "ipl.bin"), "--res", os.path.join(B, "main_n.bin"), "--res80", os.path.join(B, "main_80.bin"),
            "--sub", os.path.join(B, "sub.bin")]
    for n, name in (("format", "FORMAT"), ("diskcopy", "DCOPY"), ("delete", "DELETE"), ("copy", "COPY"), ("ren", "REN")):
        args += ["--add", os.path.join(B, n + ".bin") + ":" + name + ":bin:C000"]
    s = os.path.join(ROOT, "samples")
    for host, spec in (("hello.bas", "HELLO.BAS:asc"), ("beep.bin", "BEEP.BIN:bin:C800")):
        if os.path.exists(os.path.join(s, host)):
            args += ["--add", os.path.join(s, host) + ":" + spec]
    run(*args)
    print("->", out)


if __name__ == "__main__":
    main()
