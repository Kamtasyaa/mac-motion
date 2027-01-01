#!/usr/bin/env python3
"""An app asks for the focus (a clicked notification) while its window is in the Dock or hidden: it must
come back as if its tile had been clicked. Rehearsal session only. build/venv/bin/python tests/activate.py"""
import json, os, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RUN = ROOT + "/tests/nested/run.sh"; RT = f"/run/user/{os.getuid()}/mmt"
env = {**os.environ, "SHELL_DIR": ROOT + "/build/home/.local/opt/mac-motion/shell"}; bad = 0
def sh(*a): return subprocess.run([RUN, "sh", *a], capture_output=True, text=True, timeout=10, stdin=subprocess.DEVNULL).stdout
def j(w): return json.loads(sh("hyprctl", "-j", w))
def ipc(*a): subprocess.run([ROOT + "/tests/nested/ipc.sh", "window", *a], capture_output=True, timeout=10, env=env)
def win(c): return next(w for w in j("clients") if w["class"] == c)
def at(c): return win(c)["workspace"]["name"]
def special(): return next(m for m in j("monitors") if m["name"] == "TEST")["specialWorkspace"]["name"]
def term(c):
    subprocess.Popen([RUN, "sh", "kitty", "--class", c, "-o", "allow_remote_control=yes", "--listen-on", f"unix:{RT}/{c}", "sh", "-c", "sleep 120"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, start_new_session=True)
    for _ in range(40):
        time.sleep(.15)
        if any(w["class"] == c for w in j("clients")): break
    time.sleep(.8)
def ask(c): sh("kitty", "@", "--to", f"unix:{RT}/{c}", "focus-window")   # the way kitty does it after a click: xdg-activation
def say(ok, what, more=""):
    global bad; bad += not ok; print("ok  " if ok else "FAIL", what, more, flush=True)
def seen(c, secs=1.4):   # was the hidden workspace ever on the screen?
    ask(c); t = time.time(); s = set()
    while time.time() - t < secs: s.add(special())
    return s - {""}
def mini(c): ipc("minimize", win(c)["address"]); time.sleep(1.2)
go = lambda n: (sh("hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {n} }})"), time.sleep(1))
go(1); term("aa"); term("bb")
mini("aa"); mini("bb"); say(at("aa") == at("bb") == "special:orchard-minimized", "two windows in the Dock")
s = seen("aa"); say(at("aa") == "1" and not s, "asked for: back on its Space, hidden workspace never shown", f"{at('aa')} {s or ''}")
say(at("bb") == "special:orchard-minimized", "the other one stays in the Dock"); say(j("activewindow").get("class") == "aa", "it has the focus")
mini("aa"); say(at("aa") == "special:orchard-minimized" and special() == "", "and can be minimised again", at("aa"))
go(2); seen("aa"); time.sleep(.5); say(at("aa") == "1" and j("activeworkspace")["id"] == 1, "asked for from another Space: goes there", f"{at('aa')}, looking at {j('activeworkspace')['id']}")
ipc("minimize", win("aa")["address"]); time.sleep(.25); seen("aa"); say(at("aa") == "1", "asked for while it flies into the Dock", at("aa"))
sh("hyprctl", "dispatch", f"hl.dsp.window.move({{ workspace = \"special:orchard-hidden\", window = \"address:{win('aa')['address']}\", follow = false }})"); time.sleep(.6)
s = seen("aa"); say(at("aa") == "1" and not s, "hidden app asked for", f"{at('aa')} {s or ''}")
sh("hyprctl", "dispatch", f"hl.dsp.focus({{ window = \"address:{win('bb')['address']}\" }})"); time.sleep(2); say(at("bb") == "1" and special() == "", "focused from outside, hidden workspace opened: put right", f"{at('bb')} {special()}")
time.sleep(.5); go(2); ask("aa"); time.sleep(1); say(j("activeworkspace")["id"] == 1, "an open window on another Space: goes there as before")
say(sh("hyprctl", "macmotion", "state").strip() == "idle", "nothing left flying")
for c in ("aa", "bb"): sh("kitty", "@", "--to", f"unix:{RT}/{c}", "close-window")   # a second run must not find these
time.sleep(1); say(not [w for w in j("clients") if w["class"] in ("aa", "bb")], "windows closed"); sys.exit(bad > 0)
