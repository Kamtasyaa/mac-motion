#!/usr/bin/env python3
"""Mission Control on the fingers, in the rehearsal session: made-up three-finger swipes, and how far open it is
on every frame. tests/mission_hand.py [-v]   (about 25 s)"""
import glob, os, socket, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = s.recv(65536).decode(); s.close(); return r
mm = lambda c: ctl("/macmotion " + c)
mm("swipe end")       # a run that broke off may have left its fingers down
DIST = 300
def swipe(dys, fingers=3, lift=True, begin=True):
    if begin: mm(f"swipe begin {fingers}")
    t = time.monotonic()
    for d in dys: mm(f"swipe update 0 {d}"); t += .008; time.sleep(max(0, t - time.monotonic()))
    if lift: mm("swipe end")
bad = 0
def say(ok, name, more=""):
    global bad; bad += not ok; print("ok  " if ok else "FAIL", name, more, flush=True)
def rec(fn):
    r = raw(fn, "mission"); t = [int(x[0]) for x in r]; v = [float(x[1]) for x in r]
    if "-v" in sys.argv: print("    ", " ".join(f"{x:.2f}" for x in v))
    return t, v
def smooth(name, t, v, most):
    """most: what the hand or the spring can change in one frame"""
    k = [i for i in range(1, len(v)) if abs(v[i] - v[i-1]) > 1e-3]
    if not k: return say(False, name, "did not move")
    g = [t[i] - t[i-1] for i in range(k[0] + 1, k[-1] + 1) if t[i] - t[i-1] < 150]
    j = max(abs(v[i] - v[i-1]) for i in k)
    say(j <= most, name, f"biggest step {j:.3f} (limit {most}), frames avg {sum(g)/max(1,len(g)):.1f} worst {max(g or [0])} ms, >25 ms: {sum(x > 25 for x in g)}")
for i in range(3 if "kitty" not in ctl("j/clients") else 0):      # something to spread out, and an app in front for App Exposé
    subprocess.Popen([f"{ROOT}/tests/nested/run.sh", "sh", "kitty", "sh", "-c", "sleep 999"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True); time.sleep(.6)
import json; ctl(f"/dispatch hl.dsp.focus({{ window = 'address:{json.loads(ctl('j/clients'))[0]['address']}' }})"); time.sleep(.3)
shut = lambda: (ipc("shell", "close"), time.sleep(.9))
shut()
# slowly to half-way, hold still for a second, a little back, on, lift
marks = {}
def half():
    swipe([-3] * 50, lift=False); time.sleep(.35); marks["a"] = time.time() * 1000; time.sleep(1); marks["b"] = time.time() * 1000
    swipe([3] * 20, lift=False, begin=False); time.sleep(.3); marks["c"] = time.time() * 1000
    swipe([-3] * 50, begin=False); time.sleep(.9)
t, v = rec(half); smooth("slowly up, stop, back, on", t, v, .12)
still = [y for x, y in zip(t, v) if marks["a"] <= x <= marks["b"]] or [next(y for x, y in reversed(list(zip(t, v))) if x <= marks["b"])]
say(max(still) - min(still) < .002 and abs(still[-1] - .5) < .03, "fingers still at half: it stands still at half", f"{min(still):.3f}..{max(still):.3f}")
back = next(y for x, y in reversed(list(zip(t, v))) if x <= marks["c"]); say(abs(back - .3) < .03, "pulled back with the fingers", f"{back:.3f}")
say(abs(v[-1] - 1) < .01, "lifted past a third: opens", f"{v[-1]:.3f}")
t, v = rec(lambda: (swipe([3] * 50, lift=False), time.sleep(.4))); say(abs(v[-1] - .5) < .03, "down again: closes with the fingers", f"{v[-1]:.3f}")
t, v = rec(lambda: (mm("swipe end"), time.sleep(.9))); say(v[-1] < .01, "lifted there: closed", f"{v[-1]:.3f}"); shut()
t, v = rec(lambda: (swipe([-2] * 30, lift=False), time.sleep(.3), mm("swipe end"), time.sleep(.9))); say(max(v) < .25 and v[-1] < .01, "a little and lifted: falls back", f"top {max(v):.3f}, end {v[-1]:.3f}"); shut()
t, v = rec(lambda: (swipe([-9] * 9), time.sleep(.9))); smooth("a short flick", t, v, .22); say(abs(v[-1] - 1) < .01, "  opens"); shut()
t, v = rec(lambda: (swipe([-30] * 3), time.sleep(.9))); say(abs(v[-1] - 1) < .01, "a flick quicker than the first pictures", f"{v[-1]:.3f}"); shut()
def caught():
    swipe([-9] * 12); time.sleep(.6); swipe([9] * 9); time.sleep(.08); swipe([-3] * 8, lift=False); marks["d"] = time.time() * 1000; time.sleep(.4); mm("swipe end"); time.sleep(.9)
t, v = rec(caught); smooth("caught on its way out", t, v, .22)
held = [y for x, y in zip(t, v) if marks["d"] + 60 < x < marks["d"] + 380]; say(not held or max(held) - min(held) < .002, "  and held there", f"{held[-1] if held else '-'}"); shut()
t, v = rec(lambda: (swipe([-5] * 90, lift=False), time.sleep(.2), mm("swipe end"), time.sleep(.6))); say(1 < max(v) <= 1.051 and abs(v[-1] - 1) < .01, "pulled too far gives a little", f"top {max(v):.3f}, end {v[-1]:.3f}"); shut()
t, v = rec(lambda: (swipe([-4] * 30, lift=False), ctl("/reload"), time.sleep(1.3), mm("swipe end"), time.sleep(.3))); say(v[-1] < .01, "config reloaded under the fingers: not stuck", f"{v[-1]:.3f}"); shut()
t, v = rec(lambda: (swipe([-4] * 50, fingers=4), time.sleep(.9))); say(abs(v[-1] - 1) < .01, "four fingers too"); shut()
t, v = rec(lambda: (ipc("probe", "mission", "true"), time.sleep(.9), ipc("probe", "mission", "false"), time.sleep(.9))); say(abs(max(v) - 1) < .01 and v[-1] < .01, "keyboard as before"); 
ctl("/dispatch hl.dsp.focus({ workspace = 1 })"); t, v = rec(lambda: (swipe([4] * 50, lift=False), time.sleep(.4))); say(abs(v[-1] - .67) < .04, "down: App Exposé follows too", f"{v[-1]:.3f}"); mm("swipe end"); time.sleep(.8); shut()
# a window that was only dragged: Hyprland sends no event for it, and it must still set off from where it is
import json
c = [c for c in json.loads(ctl("j/clients")) if c["workspace"]["id"] == 1]
for k, at in enumerate(((40, 60), (700, 300), (90, 420))):
    ctl(f"/dispatch hl.dsp.window.move({{ x = {at[0]}, y = {at[1]}, window = 'address:{c[0]['address']}' }})"); time.sleep(.6)
    rows = raw(lambda: (swipe([-2] * 6, lift=False), time.sleep(.3)), "mission"); mm("swipe end"); time.sleep(.5)
    f = next((list(map(float, r[1:])) for r in rows if 0 < float(r[1]) < .03), None)
    off = min(max(abs(f[i] - at[0]), abs(f[i + 1] - at[1])) for i in range(1, len(f), 3)) if f else 999
    say(off < 25, "a dragged window sets off from where it is", f"{off:.0f} px away at {f[0] if f else '-'} open")
sys.exit(bad > 0)
