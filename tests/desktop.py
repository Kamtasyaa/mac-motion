#!/usr/bin/env python3
"""The desktop's icons in the rehearsal session, with a made-up hand and keyboard: app shortcuts, Quick Look, arrows,
renaming, sorting. tests/desktop.py → build/desktop/*.png   (about 30 s)"""
import glob, json, os, socket, subprocess, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = s.recv(1 << 20).decode(); s.close(); return r
mm = lambda c: ctl("/macmotion " + c)
out = f"{ROOT}/build/desktop"; os.makedirs(out, exist_ok=True); HOME = f"{ROOT}/build/home"; D = f"{HOME}/Masaüstü"
def shoot(n): run("grim", "-o", "TEST", f"{out}/{n}.png")
def key(*k): run("wtype", *sum((["-k", x] for x in k), [])); time.sleep(.15)
def click(x, y): mm(f"hand {x} {y}"); time.sleep(.05); mm(f"hand {x} {y} down"); time.sleep(.05); mm(f"hand {x} {y} up"); time.sleep(.25)
bad = 0
def say(ok, name, more=""):
    global bad; bad += not ok; print("ok  " if ok else "FAIL", name, more, flush=True)
for c in [c for c in json.loads(ctl("j/clients")) if "quickshell" not in c["class"]]: ctl(f"/dispatch hl.dsp.window.kill({{ window = 'address:{c['address']}' }})")
for f in ("yeni ad.txt",): 
    if os.path.exists(f"{D}/{f}"): os.rename(f"{D}/{f}", f"{D}/bir.txt")
time.sleep(.5); ipc("shell", "close"); shoot("0-icons")
X = lambda c: 1430 + 46 - c * 98
Y = lambda r: 37 + 36 + r * 104
names = sorted(os.listdir(D), key=lambda n: (not os.path.isdir(f"{D}/{n}"), n.lower())); print(names)
row = {n: i for i, n in enumerate(names)}
click(X(0), Y(row["bir.txt"])); key("space"); time.sleep(.08); shoot("1-grows"); time.sleep(.7); shoot("2-text")
key("Down"); time.sleep(.8); shoot("3-next")
for n in range(6):
    key("Down"); time.sleep(.6); shoot(f"4-{n}")
key("space"); time.sleep(.6); shoot("5-closed")
click(X(0), Y(row["bir.txt"])); key("Return"); time.sleep(.2); shoot("6-rename")
run("wtype", "yeni ad"); key("Return"); time.sleep(.9); shoot("7-renamed")
say(os.path.exists(f"{D}/yeni ad.txt") and not os.path.exists(f"{D}/bir.txt"), "renamed, ending kept")
key("Return"); run("wtype", "-M", "ctrl", "a", "-m", "ctrl"); run("wtype", "iki.pdf"); key("Return"); time.sleep(.5)
say(os.path.exists(f"{D}/yeni ad.txt"), "never over another file")
key("Return"); run("wtype", "-M", "ctrl", "a", "-m", "ctrl"); run("wtype", "../kaçtı"); key("Return"); time.sleep(.5)
say(os.path.exists(f"{D}/yeni ad.txt") and not os.path.exists(f"{HOME}/kaçtı"), "a name cannot lead out of the folder")
if os.path.exists(f"{D}/yeni ad.txt"): os.rename(f"{D}/yeni ad.txt", f"{D}/bir.txt")
key("Escape"); ipc("osd", "volume"); time.sleep(.12); shoot("8-osd-a"); time.sleep(.6); shoot("9-osd-b")
sys.exit(bad > 0)
