#!/usr/bin/env python3
"""Things that go wrong in real life, in the test compositor. Each line says ok or what broke."""
import json, os, subprocess, sys, time, random
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RUN = ROOT + "/tests/nested/run.sh"
P = ROOT + "/build/home/.local/opt/mac-motion/plugins/mac-motion/mac-motion.so"   # the one the session's config asks for
if not os.path.exists(f"/run/user/{os.getuid()}/mmt/home"): P = ROOT + "/orchard/plugins/mac-motion/mac-motion-test.so"
def hc(*a):
    r = subprocess.run([RUN, "sh", "hyprctl", *a], capture_output=True, text=True, timeout=8); return r.stdout.strip()
def ipc(w, a): subprocess.run([ROOT + "/tests/nested/ipc.sh", "window", w, a], capture_output=True, timeout=5)
def wins(): return {c["address"]: c for c in json.loads(hc("-j", "clients")) if c["class"] == "kitty"}
def term(n):
    before = set(wins())
    for _ in range(n):
        subprocess.Popen([RUN, "sh", "kitty", "-o", "confirm_os_window_close=0", "-o", "background_opacity=0.8", "sh", "-c", "exec top -d 0.5"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    for _ in range(40):
        time.sleep(0.1)
        if len(set(wins()) - before) == n: break
    time.sleep(0.4); return list(set(wins()) - before)
def ws(a): return wins().get(a, {}).get("workspace", {}).get("name")
def say(name, ok, more=""): print(f"{'ok  ' if ok else 'FAIL'} {name} {more}", flush=True)
MIN = "special:orchard-minimized"
new = term(3)
for a in new: ipc("minimize", a)
time.sleep(1); say("three at once, down", all(ws(a) == MIN for a in new) and hc("macmotion", "state") == "idle", hc("macmotion", "state"))
for a in new: ipc("restore", a)
time.sleep(1.1); say("three at once, up", all(ws(a) == "1" for a in new) and hc("macmotion", "state") == "idle")
a = new[0]; random.seed(4)
for k in range(14): ipc("minimize" if k % 2 == 0 else "restore", a); time.sleep(random.uniform(0, 0.12))
time.sleep(1.2); say("14 quick presses, ends up", ws(a) == "1", str(ws(a)))
ipc("minimize", a); time.sleep(0.15); hc("dispatch", f"hl.dsp.window.kill({{window='address:{a}'}})"); time.sleep(0.8)
say("killed while flying", a not in wins() and hc("macmotion", "state") == "idle")
a = new[1]
ipc("minimize", a); time.sleep(0.9); ipc("restore", a); time.sleep(0.1); hc("dispatch", f"hl.dsp.window.kill({{window='address:{a}'}})"); time.sleep(0.8)
say("killed while restoring", a not in wins() and hc("macmotion", "state") == "idle")
a = new[2]
ipc("minimize", a); time.sleep(0.15); hc("dispatch", f"hl.dsp.window.move({{workspace='1',window='address:{a}'}})"); time.sleep(0.4)
say("someone else took it back", ws(a) == "1" and hc("macmotion", "state") == "idle", hc("macmotion", "state"))
ipc("minimize", a); time.sleep(0.2); hc("reload"); time.sleep(0.9); say("config reload while flying", ws(a) == MIN and hc("macmotion", "ping").startswith("mac-motion"))
ipc("restore", a); time.sleep(1); say("  and back", ws(a) == "1")
ipc("minimize", a); time.sleep(0.2); hc("plugin", "unload", P); time.sleep(0.5); say("unloaded while flying: parked, compositor alive", ws(a) == MIN, str(ws(a)))
hc("reload"); time.sleep(0.6)     # the shell hears "configreloaded" and asks again: no plugin
ipc("restore", a); time.sleep(1.4); say("restore without the plugin", ws(a) == "1", str(ws(a)))
ipc("minimize", a); time.sleep(1.4); say("minimise without the plugin", ws(a) == MIN, str(ws(a)))
hc("reload"); time.sleep(0.6)
if "mac-motion by" not in hc("plugin", "list"): hc("plugin", "load", P); hc("reload"); time.sleep(0.6)
say("one copy loaded", hc("plugin", "list").count("Plugin mac-motion by") == 1)
ipc("restore", a); time.sleep(1.1); say("plugin back: restore", ws(a) == "1", str(ws(a)))
hc("dispatch", f"hl.dsp.window.kill({{window='address:{a}'}})")
left = os.listdir("/run/user/1000/mmt/mac-motion"); time.sleep(0.3)
print("thumbnails left:", os.listdir("/run/user/1000/mmt/mac-motion"))
