#!/usr/bin/env python3
"""Pictures of Mission Control in the rehearsal session, to look at: closed, just set out, open, pointer on a window,
pointer on a Space. tests/mission_look.py NAME → build/mission/NAME-*.png   (about 12 s)"""
import glob, json, os, socket, subprocess, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = s.recv(1 << 20).decode(); s.close(); return r
out = f"{ROOT}/build/mission"; os.makedirs(out, exist_ok=True)
clients = lambda: json.loads(ctl("j/clients"))
def shoot(n): run("grim", "-o", "TEST", f"{out}/{sys.argv[1]}-{n}.png")
def kitty(*a): subprocess.Popen([f"{ROOT}/tests/nested/run.sh", "sh", "kitty", *a], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
if not clients():
    ctl("/dispatch hl.dsp.focus({ workspace = 2 })"); kitty("sh", "-c", "ls --color -la /usr; sleep 9999"); time.sleep(1.2)
    ctl("/dispatch hl.dsp.focus({ workspace = 1 })")
    for a in (("sh", "-c", "ls --color -la /; sleep 9999"), ("--class", "app", "-o", "background=#f4f4f4", "-o", "foreground=#222222", "sh", "-c", "ls -la /etc; sleep 9999"), ("sh", "-c", "ls --color /usr/bin | head -300 | column; sleep 9999")): kitty(*a); time.sleep(.7)
cursor(900, 650); time.sleep(.5); shoot("0-closed")
mm = lambda c: ctl("/macmotion " + c)
mm("swipe begin 3"); [(mm("swipe update 0 -3"), time.sleep(.008)) for _ in range(4)]; time.sleep(.4); shoot("1-set-out")
mm("swipe update 0 -900"); mm("swipe end"); time.sleep(1.4); shoot("2-open")
m = [l for l in ipc("probe", "start", "mission", OUT).stdout.split()]; cursor(1100, 520); time.sleep(.4); shoot("3-window")
cursor(740, 60); time.sleep(.4); shoot("4-space"); ipc("probe", "stop"); ipc("probe", "mission", "false")
