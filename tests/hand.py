#!/usr/bin/env python3
"""A made-up hand in the test compositor: turns pages of the app grid with two fingers, drags a desktop
icon and lets go in flight, throws the screenshot thumbnail out. tests/hand.py [pages|icon|thumb]"""
import glob, os, socket, subprocess, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def mm(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(("/macmotion " + cmd).encode()); r = s.recv(65536); s.close(); return r
def every(ms, cmds):
    t = time.monotonic()
    for c in cmds: mm(c); t += ms / 1000; time.sleep(max(0, t - time.monotonic()))
def show(name, r, i, w=1):
    t = [int(x[0]) for x in r]; v = [float(x[i]) / w for x in r]
    k = [j for j in range(1, len(v)) if abs(v[j] - v[j-1]) > 1e-4]
    if not k: print(name, "did not move"); return
    g = [t[j] - t[j-1] for j in range(k[0] + 1, k[-1] + 1)]
    print(f"{name}: {len(k)} frames, avg {sum(g)/max(1,len(g)):.1f} ms, worst {max(g or [0])} ms, >25 ms: {sum(x > 25 for x in g)}, ends at {v[-1]:.2f}")
    print("   ", " ".join(f"{x:.2f}" for x in v[k[0]-1:k[-1]+1:2]))
def pages():
    ipc("probe", "launchpad", "true"); time.sleep(1.3); mm("hand 768 450")
    for name, seq in (("page: slow drag far, let go", [14] * 45), ("page: slow drag short, falls back", [14] * 12), ("page: flick", [40] * 6), ("page: flick back", [-40] * 6), ("page: drag on, then flick back", [30] * 12 + [-30] * 4), ("page: to the first", [-40] * 8), ("page: to the first", [-40] * 8), ("page: past the first", [-30] * 25)):
        def go(): every(16, [f"scroll {d}" for d in seq] + ["scroll 0"]); time.sleep(.9)
        show(name, raw(go, "launchpad"), 2, 1536)
    ipc("probe", "launchpad", "false")
def film(region, fn, out):
    x, y, w, h = region; import numpy as np; from PIL import Image
    mm(f"film {x} {y} {w} {h}"); fn(); f = f"{ROOT}/build/h.raw"
    n = int(run("hyprctl", "macmotion", "film", "stop", f).stdout)
    a = np.fromfile(f, np.uint8).reshape(n, h, w, 4)[..., :3]; t = np.loadtxt(f + ".times", ndmin=1); os.remove(f); os.remove(f + ".times")
    s = np.array([np.abs(a[i].astype(np.int16) - a[i-1]).mean() for i in range(1, n)]); k = [i for i in range(len(s)) if s[i] > 0.02]
    g = np.diff(t)[k[1:]] if len(k) > 1 else np.array([0.]); print(f"{out}: {len(k)} moving frames, worst gap {g[g < 200].max(initial=0):.1f} ms, >25: {((g > 25) & (g < 200)).sum()}")
    ids = k[-24:]; W, H = 240, int(240 * h / w); im = Image.new("RGB", (8 * W, ((len(ids) - 1) // 8 + 1) * H))
    for j, i in enumerate(ids): im.paste(Image.fromarray(a[i + 1]).resize((W, H)), (j % 8 * W, j // 8 * H))
    im.save(f"{ROOT}/build/h_{out}.png")
def icon():
    # the second icon: to a free place, then back from an impossible one (onto the PDF below its old place)
    def drag(x, y, dx, dy, n):
        def go():
            mm(f"hand {x} {y}"); time.sleep(.1); mm(f"hand {x} {y} down")
            every(16, [f"hand {x + dx*i} {y + dy*i}" for i in range(1, n)]); mm(f"hand {x + dx*n} {y + dy*n} up"); time.sleep(.9)
        return go
    film((1000, 0, 920, 700), drag(1475, 185, -14, 6, 30), "icon")
    film((1000, 0, 920, 700), drag(1475 - 4 * 96 - 20, 440, 16, -5, 23), "icon_back")
def thumb():

    ipc("shot", "thumb", f"{ROOT}/build/d1.png"); time.sleep(1.1); x, y = 1400, 780
    def go():
        mm(f"hand {x} {y}"); time.sleep(.1); mm(f"hand {x} {y} down"); every(16, [f"hand {x + 9*i} {y}" for i in range(1, 8)]); mm(f"hand {x + 63} {y} up"); time.sleep(.8)
    film((1300, 700, 620, 380), go, "thumb")
for w in sys.argv[1:] or ["pages", "icon", "thumb"]: globals()[w]()
