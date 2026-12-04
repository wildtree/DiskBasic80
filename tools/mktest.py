"""build/test.d88 (lowercase file names, for the emulator's typing) and an MCP script"""
import json, os, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = os.path.join(ROOT, "build").replace("\\", "/")
subprocess.run([sys.executable, os.path.join(ROOT, "tools", "d88disk.py"), "build", B + "/test.d88",
                "--ipl", B + "/ipl.bin", "--res", B + "/main_n.bin", "--res80", B + "/main_80.bin", "--sub", B + "/sub.bin",
                "--add", ROOT + "/samples/hello.bas:hello.bas:asc", "--add", ROOT + "/samples/beep.bin:beep.bin:bin:C800",
                "--add", B + "/format.bin:format:bin:C000", "--add", B + "/diskcopy.bin:dcopy:bin:C000", "--add", B + "/delete.bin:delete:bin:C000",
                "--add", B + "/copy.bin:copy:bin:C000", "--add", B + "/ren.bin:ren:bin:C000"]
                + (["--add", ROOT + "/samples/auto.bas:AUTO.BAS:asc"] if os.environ.get("AUTO") else []), check=True)
machine, name = sys.argv[1], sys.argv[2]
switches = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
T = lambda s: ["type_text", {"text": s, "hold_ms": 70, "gap_ms": 70}]
R = lambda ms: ["run", {"ms": ms}]
steps = [["start", {"machine": machine, "media": {"fdd0": B + "/test.d88"}}]]
for k, v in switches.items():
    steps.append(["set_switch", {"name": k, "value": v, "reset": True}])
steps += [R(4000), ["screenshot", {"path": f"{B}/{name}_0.png"}],
    T('load "hello.bas"\n'), R(2000), T('40 print fre(0)\n'), R(300), T('run\n'), R(800),
    T('save "p.bas":save "p.asc",a:save "m.bin",&hc800,6\n'), R(5000),
    T('load "p.asc",r\n'), R(3000), T('load "beep.bin",&hd000,r:print peek(&hc900)\n'), R(1500),
    T('files\n'), R(1500), ["screenshot", {"path": f"{B}/{name}_1.png"}]]
json.dump(steps, open(f"{B}/{name}.json", "w"))
