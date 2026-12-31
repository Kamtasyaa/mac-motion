#!/usr/bin/env python3
"""Films a region of the screen through a minimise or a restore, every composited frame, and looks for
frames that don't belong: a jump that is undone right after (blank, double, flicker).
tests/film.py minimize|restore|spaces|open|close|fullscreen X Y W H [seconds]   → build/film/NAME.png (contact sheet)"""
import json, os, subprocess, sys, time
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUN = ROOT + "/tests/nested/run.sh"
def hc(*a): return subprocess.run([RUN, "sh", "hyprctl", *a], capture_output=True, text=True, timeout=20).stdout.strip()
what, x, y, w, h = sys.argv[1], *map(int, sys.argv[2:6]); secs = float(sys.argv[6]) if len(sys.argv) > 6 else 1.1
kitties = [c["address"] for c in json.loads(hc("-j", "clients")) if c["class"] == "kitty"]
d = lambda s: hc("dispatch", s)
OTHER = {  # besides minimize and restore
    "spaces": lambda: (d("hl.dsp.focus({ workspace = 2 })"), time.sleep(0.12), d("hl.dsp.focus({ workspace = 1 })")),
    "open": lambda: d("hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0')"),
    "close": lambda: d("hl.dsp.window.close()"),
    "fullscreen": lambda: (d("hl.dsp.window.fullscreen()"), time.sleep(0.12), d("hl.dsp.window.fullscreen()")),
}
out = f"{ROOT}/build/film"; os.makedirs(out, exist_ok=True); raw = f"{out}/{what}.raw"
hc("macmotion", "film", str(x), str(y), str(w), str(h)); time.sleep(0.1)
if what in OTHER: OTHER[what]()
else: subprocess.run([ROOT + "/tests/nested/ipc.sh", "window", what, os.environ.get("ADDR", kitties[0])], timeout=5)
time.sleep(secs)
n = int(hc("macmotion", "film", "stop", raw))
f = np.fromfile(raw, np.uint8).reshape(n, h, w, 4)[..., :3].astype(np.int16); os.remove(raw)
t = np.loadtxt(raw + ".times", ndmin=1); os.remove(raw + ".times")
# a frame that differs from both neighbours much more than they differ from each other
odd = []
for i in range(1, n - 1):
    a, b, c = np.abs(f[i] - f[i-1]).mean(), np.abs(f[i] - f[i+1]).mean(), np.abs(f[i+1] - f[i-1]).mean()
    if min(a, b) > 0.35 and c < 0.5 * min(a, b): odd.append((i, round(a, 2), round(b, 2), round(c, 2)))
step = [np.abs(f[i] - f[i-1]).mean() for i in range(1, n)]
print(f"{what}: {n} frames, flicker frames: {odd or 'none'}; biggest change {max(step):.2f} at frame {int(np.argmax(step))+1}; mean change per frame:")
print(" ".join(f"{s:.1f}" for s in step))
np.save(f"{out}/{what}.npy", f.astype(np.uint8))
