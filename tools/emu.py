#!/usr/bin/env python3
"""Tiny MCP (JSON-RPC over stdio) client for ../emu's emu-mcp, used to test the disk.

  python tools/emu.py script.json      run a list of [tool, args] steps
Each step's text output is printed; images are saved as PNG when "path" is given.
"""
import json, os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EMU = os.path.normpath(os.path.join(ROOT, "..", "emu"))
EXE = os.path.join(EMU, "target", "release", "emu-mcp.exe" if os.name == "nt" else "emu-mcp")


class Emu:
    def __init__(self):
        self.p = subprocess.Popen([EXE], cwd=EMU, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  stderr=subprocess.DEVNULL)
        self.id = 0
        self.rpc("initialize", {"protocolVersion": "2024-11-05", "capabilities": {},
                                "clientInfo": {"name": "diskbasic-test", "version": "0"}})
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    def send(self, m):
        self.p.stdin.write((json.dumps(m) + "\n").encode())
        self.p.stdin.flush()

    def rpc(self, method, params):
        self.id += 1
        self.send({"jsonrpc": "2.0", "id": self.id, "method": method, "params": params})
        while True:
            line = self.p.stdout.readline()
            if not line:
                raise RuntimeError("emu-mcp exited")
            m = json.loads(line)
            if m.get("id") == self.id:
                if "error" in m:
                    raise RuntimeError(m["error"])
                return m["result"]

    def call(self, tool, **args):
        r = self.rpc("tools/call", {"name": tool, "arguments": args})
        out = []
        for c in r.get("content", []):
            if c.get("type") == "text":
                out.append(c["text"])
        return "\n".join(out)


def main():
    steps = json.load(open(sys.argv[1]))
    e = Emu()
    for tool, args in steps:
        print(f"== {tool} {json.dumps(args, ensure_ascii=False)[:120]}")
        print(e.call(tool, **args))


if __name__ == "__main__":
    main()
