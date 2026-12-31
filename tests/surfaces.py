#!/usr/bin/env python3
"""Films menus, panels, Spotlight, OSD, dialogs … opening and closing: flicker frames, late frames, and
a contact sheet to look at. build/venv/bin/python tests/surfaces.py [name …]"""
import os, subprocess, sys, time
import numpy as np
from PIL import Image, ImageDraw
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RUN = ROOT + "/tests/nested/run.sh"
def hc(*a): return subprocess.run([RUN, "sh", "hyprctl", *a], capture_output=True, text=True, timeout=15).stdout.strip()
def ipc(*a): subprocess.run([ROOT + "/tests/nested/ipc.sh", *a], capture_output=True, timeout=5)
S = {   # region in pixels, open, close
    "menu":       ((0, 0, 700, 700),     ("shell", "popup", "apple", "10"), ("shell", "close")),
    "cc":         ((1300, 0, 620, 900),  ("shell", "controlCenter"),        ("shell", "close")),
    "nc":         ((1300, 0, 620, 900),  ("shell", "notifications"),        ("shell", "close")),
    "spotlight":  ((460, 180, 1000, 500),("shell", "spotlight"),            ("shell", "spotlight")),
    "dialog":     ((560, 200, 800, 600), ("shell", "confirm", "restart"),   ("shell", "close")),
    "osd":        ((1300, 0, 620, 400),  ("osd", "volume"),                 None),
    "switcher":   ((300, 300, 1320, 480),("switcher", "next"),              ("switcher", "cancel")),
    "shotbar":    ((400, 700, 1120, 380),("shell", "screenshotBar"),        ("shell", "close")),
    "dockhide":   ((500, 900, 920, 180), ("shell", "dock"),                 ("shell", "dock")),
}
out = ROOT + "/build/film"; os.makedirs(out, exist_ok=True)
for name in sys.argv[1:] or S:
    (x, y, w, h), on, off = S[name]
    for part, call in (("open", on), ("close", off)):
        raw = f"{out}/s.raw"
        hc("macmotion", "film", *map(str, (x, y, w, h))); time.sleep(0.12)
        if call: ipc(*call)
        time.sleep(0.75 if call else 2.2)
        n = int(hc("macmotion", "film", "stop", raw))
        f = np.fromfile(raw, np.uint8).reshape(n, h, w, 4)[..., :3].astype(np.int16)
        t = np.loadtxt(raw + ".times", ndmin=1); os.remove(raw); os.remove(raw + ".times")
        step = np.array([np.abs(f[i] - f[i-1]).mean() for i in range(1, n)])
        odd = [i for i in range(1, n - 1) if min(step[i-1], step[i]) > 0.35 and np.abs(f[i+1] - f[i-1]).mean() < 0.5 * min(step[i-1], step[i])]
        mv = [i for i in range(len(step)) if step[i] > 0.03]
        gaps = np.diff(t)[mv[1:]] if len(mv) > 1 else np.array([0.])
        if gaps.size and gaps.max() < 1: gaps = gaps * 1000
        gaps = gaps[gaps < 200]   # longer: it stood still, then a clock or a terminal changed
        print(f"{name:10} {part:5} {len(mv):3d} moving frames, flicker {odd or "none"}, largest gap {gaps.max(initial=0):.1f} ms, >25 ms: {(gaps > 25).sum()} (at {[int(i) for i in np.where(gaps > 25)[0]]})", flush=True)
        if mv:
            ids = list(range(max(mv[0], 0), min(mv[-1] + 2, n)))[:36]; ids = ids[::max(1, len(ids) // 12)]
            k = 260 / w; W, H = 260, int(h * k)
            im = Image.new("RGB", (6 * (W + 4), ((len(ids) - 1) // 6 + 1) * (H + 4)))
            for j, i in enumerate(ids):
                p = Image.fromarray(f[i].astype(np.uint8)).resize((W, H)); ImageDraw.Draw(p).text((3, 2), str(i), fill=(255, 0, 0)); im.paste(p, (j % 6 * (W + 4), j // 6 * (H + 4)))
            im.save(f"{out}/s_{name}_{part}.png")
