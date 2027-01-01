#!/usr/bin/env python3
"""Shakes the pointer in the rehearsal session and films it: size per frame, late frames, whether the tip
stays where the pointer is, whether anything is left behind. build/venv/bin/python tests/cursor.py"""
import glob, json, math, os, socket, subprocess, sys, time
import numpy as np
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RUN = ROOT + "/tests/nested/run.sh"
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def mm(cmd, pre="/macmotion "):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall((pre + cmd).encode()); r = b""
    while (d := s.recv(1 << 20)): r += d
    s.close(); return r.decode()
SC = next(m["scale"] for m in json.loads(mm("monitors", "j/")) if m["name"] == "TEST")
def path(way, secs, hz=125):
    t0 = time.monotonic()
    for i in range(int(secs * hz) + 1):
        x, y = way(i / hz); mm(f"hand {x:.0f} {y:.0f}"); time.sleep(max(0, t0 + (i + 1) / hz - time.monotonic()))
def sizes():
    return [(float(a), float(c)) for a, b, c, d in (l.split() for l in mm("trace").splitlines() if l.count(" ") == 3) if b == "cursor"]
def report(name, r, peak=3.3):
    if not r: print(f"{'ok  ' if not peak else 'FAIL'} {name}: stayed small"); return
    dt = [b[0] - a[0] for a, b in zip(r, r[1:])]; ds = [abs(b[1] - a[1]) for a, b in zip(r, r[1:])]; top = max(s for _, s in r)
    ok = top >= peak > 0 and r[-1][1] < 1.01 and max(ds) < 0.35
    print(f"{'ok  ' if ok else 'FAIL'} {name}: {len(r)} frames in {r[-1][0]-r[0][0]:.0f} ms, avg {sum(dt)/len(dt):.2f} worst {max(dt):.1f} ms, >25 ms: {sum(d > 25 for d in dt)}, peak {top:.2f}, largest step {max(ds):.3f}, ends at {r[-1][1]:.3f}")
CX, CY = 760, 430
shake = lambda amp, f: lambda t: (CX + amp * math.sin(2 * math.pi * f * t), CY)
def film(way, secs, after):
    X, Y, W, H = [int(v * SC) for v in (CX - 200, CY - 60, 420, 200)]
    mm(f"film {X} {Y} {W} {H}"); time.sleep(.15); path(way, secs); time.sleep(after)
    f = f"{ROOT}/build/c.raw"; n = int(mm(f"film stop {f}")); a = np.fromfile(f, np.uint8).reshape(n, H, W, 4)[..., :3].astype(np.int16); os.remove(f); os.remove(f + ".times"); return a
def say(ok, what): print("ok  " if ok else "FAIL", what, flush=True)
def image():   # the pointer as it is now
    return film(lambda t: (CX, CY), .1, .25)[-1]
mm(f"hand {CX} {CY}"); time.sleep(.5); mm("trace"); rest = image()
a = film(shake(150, 3), 2.0, 1.3); report("shake sideways, 2 s", sizes()); np.save(f"{ROOT}/build/cursor.npy", a.astype(np.uint8))
say(np.abs(a[-1] - rest).max() <= 2, f"as before afterwards, nothing left behind (largest difference {np.abs(a[-1] - rest).max()})")
# once the hand is still, the hotspot must be one fixed point: the arrow's left and top edge move towards it
# in step with its size (edge = hotspot + offset * size), never around it
empty = np.median(a[:int(len(a) * .55)], axis=0); box = []
for i in range(int(len(a) * .5), len(a)):
    ys, xs = np.where(np.abs(a[i] - empty).max(axis=2) > 60)
    if len(xs): box.append((xs.min(), ys.min(), ys.max() - ys.min() + 1))
t = np.array(box, float); far = np.where(np.abs(np.diff(t[:, 0])) > 4)[0]; t = t[far[-1] + 1 if len(far) else 0:]
off = [np.abs(np.polyval(np.polyfit(t[:, 2], t[:, k], 1), t[:, 2]) - t[:, k]).max() for k in (0, 1)]; slope = [np.polyfit(t[:, 2], t[:, k], 1)[0] for k in (0, 1)]
say(len(t) > 20 and max(off) <= 1.5 and max(map(abs, slope)) < .15, f"fixed point while it shrinks: edges off the line by {off[0]:.1f} x {off[1]:.1f} px over {len(t)} frames, {t[:, 2].max():.0f} -> {t[:, 2].min():.0f} px tall")
path(lambda t: (CX + 2000 * min(t, .25) - 250, CY), .6); time.sleep(.5); report("one fast move", sizes(), 0)
mm(f"hand {CX} {CY}"); time.sleep(.5); mm("trace"); mm(f"hand {CX} {CY} down"); path(shake(150, 3), 1.2); mm(f"hand {CX} {CY} up"); time.sleep(.3); report("with the button down", sizes(), 0)
path(shake(150, 3), 1.2); time.sleep(.42); path(shake(150, 3), 1.2); time.sleep(1.2); report("again while it goes back", sizes())
# over a window: the pointer becomes a text cursor and an arrow again while it is big
k = subprocess.Popen([RUN, "sh", "kitty", "--class", "cur", "sh", "-c", "sleep 60"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True); time.sleep(1.5)
w = next(c for c in json.loads(mm("clients", "j/")) if c["class"] == "cur"); x0, y0 = w["at"]; mm("trace")
edge = lambda t: (x0 + 120 * math.sin(2 * math.pi * 3 * t), y0 + 120)
path(edge, 1.5); subprocess.run([RUN, "sh", "grim", "-o", "TEST", "-c", f"{ROOT}/build/c_text.png"]); time.sleep(1.2); report("in and out of a text window", sizes())
mm(f"hand {x0 + 100} {y0 + 120}"); time.sleep(.2); path(lambda t: (x0 + 200 + 90 * math.sin(2 * math.pi * 3.3 * t), y0 + 120), 1.2); subprocess.run([RUN, "sh", "grim", "-c", "-g", f"{x0+100:.0f},{y0+40:.0f} 240x200", f"{ROOT}/build/c_ibeam.png"]); time.sleep(1.2); mm("trace")
# the window flies into the Dock meanwhile
subprocess.run([ROOT + "/tests/nested/ipc.sh", "window", "minimize", w["address"]], capture_output=True); path(shake(150, 3), 1.2); time.sleep(1.2); report("while a window flies into the Dock", sizes()); say(mm("state") == "idle", "  and it landed")
path(shake(150, 3), 1.0); mm("reload", "/"); time.sleep(1.4); report("config reloaded while it is big", sizes())
mm(f"hand {CX} {CY}"); time.sleep(.3); before = image(); path(shake(150, 3), 1.0); so = f"{ROOT}/build/home/.local/opt/mac-motion/plugins/mac-motion/mac-motion.so"
mm(f"plugin unload {so}", "/"); time.sleep(.6); alive = "TEST" in mm("monitors", "j/"); subprocess.run([RUN, "sh", "grim", "-c", "-g", f"{CX-60},{CY-60} 160x160", f"{ROOT}/build/c_unload.png"])
say(alive, "plugin taken out while it is big: compositor alive")
