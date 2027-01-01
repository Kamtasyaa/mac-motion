#!/usr/bin/env python3
"""Pictures of everything drawn as glass, in the rehearsal session, to look at: tests/glass.py NAME [surface …]
→ build/glass/NAME/*.png. Once over the wallpaper, once over a bright window (can it still be read?)."""
import json, os, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RUN = ROOT + "/tests/nested/run.sh"
os.environ["SHELL_DIR"] = ROOT + "/build/home/.local/opt/mac-motion/shell"
def sh(*a): return subprocess.run([RUN, "sh", *a], capture_output=True, text=True, timeout=15)
def ipc(*a): return subprocess.run([ROOT + "/tests/nested/ipc.sh", *a], capture_output=True, text=True, timeout=5)
S = {"menu": (("shell", "popup", "apple", "10"), ("shell", "close")), "cc": (("shell", "controlCenter"), ("shell", "close")),
     "nc": (("shell", "notifications"), ("shell", "close")), "spotlight": (("shell", "spotlight"), ("shell", "spotlight")),
     "dialog": (("shell", "confirm", "restart"), ("shell", "close")), "osd": (("osd", "volume"), None), "switcher": (("switcher", "next"), ("switcher", "cancel"))}
out = f"{ROOT}/build/glass/{sys.argv[1]}"; os.makedirs(out, exist_ok=True)
def round_(tag):
    for n in sys.argv[2:] or S:
        on, off = S[n]; r = ipc(*on)
        if r.returncode: print(n, r.stderr.strip() or r.stdout.strip())
        time.sleep(0.7); e = sh("grim", "-o", "TEST", f"{out}/{n}-{tag}.png")
        if e.returncode: print(n, e.stderr.strip())
        if off: ipc(*off)
        time.sleep(0.3 if off else 2.0)
round_("wall")
p = subprocess.Popen([RUN, "sh", "kitty", "--class", "glasstest", "-o", "background=#ffffff", "-o", "foreground=#111111", "-o", "background_opacity=1", "-o", "font_size=13",
    "sh", "-c", "for i in $(seq 60); do echo \"$i The quick brown fox jumps over the lazy dog, $(seq -s ' ' 1 30)\"; done; sleep 600"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
time.sleep(1.5)
a = [c for c in json.loads(sh("hyprctl", "-j", "clients").stdout) if c["class"] == "glasstest"]
if a:
    w = f"window = 'address:{a[0]['address']}'"
    sh("hyprctl", "dispatch", f"hl.dsp.window.move({{ x = 0, y = 26, {w} }})"); sh("hyprctl", "dispatch", f"hl.dsp.window.resize({{ x = 1536, y = 760, {w} }})"); time.sleep(1)
    round_("white"); sh("hyprctl", "dispatch", f"hl.dsp.window.kill({{ {w} }})")
else: print("no test window")
