#!/usr/bin/env python3
"""Mission Control opening and closing over one white window, in the rehearsal session: its middle has to stay white
on every composited frame. Anything else there is the placeholder icon or the wallpaper showing through.
tests/mission_flash.py   (about 20 s)"""
import glob, json, os, socket, subprocess, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = s.recv(1 << 20).decode(); s.close(); return r
mm = lambda c: ctl("/macmotion " + c)
W, H = 900, 560
def swipe(dys, lift=True, begin=True):
    if begin: mm("swipe begin 3")
    t = time.monotonic()
    for d in dys: mm(f"swipe update 0 {d}"); t += .008; time.sleep(max(0, t - time.monotonic()))
    if lift: mm("swipe end")
clients = lambda: json.loads(ctl("j/clients"))
for c in [c for c in clients() if "quickshell" not in c["class"]]: ctl(f"/dispatch hl.dsp.window.kill({{ window = 'address:{c['address']}' }})")
subprocess.Popen([f"{ROOT}/tests/nested/run.sh", "sh", "kitty", "--class", "white", "-o", "background=#ffffff", "-o", "background_opacity=1", "-o", "cursor=#ffffff",
    "sh", "-c", "sleep 600"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
for _ in range(50):
    time.sleep(.1); c = [c for c in clients() if c["class"] == "white"]
    if c: break
w = f"window = 'address:{c[0]['address']}'"
ctl(f"/dispatch hl.dsp.window.resize({{ x = {W}, y = {H}, {w} }})"); time.sleep(.3)
m = json.loads(ctl("j/monitors"))[0]; sw, sh = m["width"] / m["scale"], m["height"] / m["scale"]
ctl(f"/dispatch hl.dsp.window.move({{ x = {int((sw - W) / 2)}, y = {int((sh - H) / 2) + 20}, {w} }})"); time.sleep(.3)
run("hyprctl", "dispatch", "hl.dsp.cursor.move({ x = 20, y = 700 })"); time.sleep(.8)
B = 60; X, Y = int(m["width"] / 2 - B / 2), int(m["height"] / 2 + 20 * m["scale"] - B / 2)
bad = 0
def film(name, fn, wait=.8):
    global bad
    mm(f"film {X} {Y} {B} {B}"); time.sleep(.05); fn(); time.sleep(wait)
    f = f"{ROOT}/build/flash.raw"; n = int(mm("film stop " + f)); a = open(f, 'rb').read(); k = B * B * 4
    os.remove(f); os.remove(f + ".times")
    v = [(sum(a[i*k:i*k+k]) - sum(a[i*k+3:i*k+k:4])) / (k * 3 / 4) for i in range(n)]; dark = sum(x < 200 for x in v); ok = n > 3 and not dark; bad += not ok       # (the room dims a little around it)
    print("ok  " if ok else "FAIL", f"{name}: {n} frames, {dark} not white, darkest {min(v or [0]):.0f}", flush=True)
for i in range(3):
    film("opens under the fingers", lambda: (swipe([-3] * 60, lift=False), time.sleep(.2), mm("swipe end")))
    film("pulled all the way back, lifted fast", lambda: swipe([14] * 30))
    film("keyboard opens", lambda: ipc("probe", "mission", "true")); film("keyboard closes", lambda: ipc("probe", "mission", "false"))
    film("flick open", lambda: swipe([-12] * 8)); film("flick closed", lambda: swipe([12] * 12))
    film("a touch and back", lambda: (swipe([-3] * 8, lift=False), swipe([6] * 12, begin=False)))
ctl(f"/dispatch hl.dsp.window.kill({{ {w} }})")
sys.exit(bad > 0)
