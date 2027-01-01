#!/usr/bin/env python3
"""The desktop without a mouse, in the rehearsal session: Mission Control, menu bar, Dock, settings, alerts, taking back
a deletion and a new name, notifications. tests/keys.py → build/keys/*.png   (about 35 s)"""
import glob, json, os, re, shutil, socket, subprocess, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = b""
    while (b := s.recv(1 << 16)): r += b
    s.close(); return r.decode()
mm = lambda c: ctl("/macmotion " + c)
OUT = f"{ROOT}/build/keys"; os.makedirs(OUT, exist_ok=True); HOME = f"{ROOT}/build/home"; D = f"{HOME}/Masaüstü"
CONF = f"{HOME}/.config/orchard/settings.json"
def shoot(n): run("grim", "-o", "TEST", f"{OUT}/{n}.png")
def key(*k, mod=None, wait=.12):
    for x in k: run("wtype", *(["-M", mod] if mod else []), "-k", x, *(["-m", mod] if mod else [])); time.sleep(wait)
state = lambda: json.loads(ipc("probe", "state").stdout)
conf = lambda: json.load(open(CONF))
def click(x, y): mm(f"hand {x} {y}"); time.sleep(.05); mm(f"hand {x} {y} down"); time.sleep(.05); mm(f"hand {x} {y} up"); time.sleep(.25)
def until(f, t=3):
    end = time.time() + t
    while time.time() < end:
        if f(): return True
        time.sleep(.08)
    return False
bad = 0
def say(ok, name, more=""):
    global bad; bad += not ok; print("ok  " if ok else "FAIL", name, "" if ok else more, flush=True)
def part_desktop():
    for c in json.loads(ctl("j/clients")):      # not System Settings: that is the shell itself
        if "quickshell" not in c["class"]: ctl(f"/dispatch hl.dsp.window.kill({{ window = 'address:{c['address']}' }})")
    shutil.rmtree(f"{HOME}/.local/share/Trash", ignore_errors=True)     # the rehearsal's own home
    for n in ("bir.txt", "iki.pdf"):
        if not os.path.exists(f"{D}/{n}"): open(f"{D}/{n}", "w").write("Merhaba.\n")
    time.sleep(.4); mm("hand 700 500"); names = sorted(os.listdir(D), key=lambda n: (not os.path.isdir(f"{D}/{n}"), n.lower()))
    ipc("probe", "deskSort", "name"); time.sleep(.4)
    at = lambda n: (1476, 73 + 104 * names.index(n))
    click(*at("bir.txt")); say(state()["selected"] == ["bir.txt"], "one file chosen", state())
    key("Delete"); say(until(lambda: not os.path.exists(f"{D}/bir.txt")), "Delete: into the Bin"); say(until(lambda: state()["undo"] == "Move to Bin"), "can be taken back", state())
    key("z", mod="ctrl"); say(until(lambda: os.path.exists(f"{D}/bir.txt")), "Ctrl+Z: back on the desktop", state()); time.sleep(.5)
    click(*at("bir.txt")); key("Return"); run("wtype", "-M", "ctrl", "a", "-m", "ctrl"); run("wtype", "iki.pdf"); key("Return"); time.sleep(.4)
    s = state(); say(s["dialog"] == "ask" and "can’t be used" in s["title"], "a taken name: says why", s); shoot("alert"); key("Return"); say(state()["dialog"] == "", "Return: OK")
    click(*at("bir.txt")); key("Return"); run("wtype", "başka"); key("Return"); say(until(lambda: os.path.exists(f"{D}/başka.txt")), "renamed"); until(lambda: state()["undo"] == "Rename"); time.sleep(.5)
    key("z", mod="ctrl"); say(until(lambda: os.path.exists(f"{D}/bir.txt")), "Ctrl+Z: the old name", state())
    time.sleep(.6); say(state()["undo"] == "", "nothing left to take back", state())
    if os.path.exists(f"{D}/başka.txt"): os.rename(f"{D}/başka.txt", f"{D}/bir.txt")
    os.chmod(D, 0o555)
    try: click(*at("bir.txt")); key("Delete"); say(until(lambda: state()["dialog"] == "ask"), "a file that can't be moved: says so", state())
    finally: os.chmod(D, 0o755)
    key("Return", "Escape")
def part_mission():
    for a in range(3):
        subprocess.Popen([f"{ROOT}/tests/nested/run.sh", "sh", "kitty", "--title", f"<b>pencere</b> {a}", "sh", "-c", "sleep 999"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True); time.sleep(.5)
    until(lambda: len(json.loads(ctl("j/clients"))) == 3); time.sleep(.6)
    mm("hand 760 845"); ipc("shell", "mission"); time.sleep(1); key("Right"); a = state()["pick"]; say(a.startswith("0x"), "an arrow chooses a window", state())
    key("Right"); b = state()["pick"]; say(b != a and b.startswith("0x"), "the next one", state()); time.sleep(.25); shoot("mission-window")
    key("Up", "Up", "Up"); say(state()["pick"].startswith("space:"), "up into the Spaces", state()); time.sleep(.2); shoot("mission-space")
    key("Down"); c = state()["pick"]; key("Return"); time.sleep(.9)
    say(json.loads(ctl("j/activewindow")).get("address") == c and not state()["mission"], "Return opens it", state())
    ipc("shell", "mission"); time.sleep(.9); key("Tab", "Tab", "Tab", "Tab"); say(state()["pick"].startswith("space:"), "Tab walks through all", state()); key("Escape"); time.sleep(.6); say(not state()["mission"], "Esc closes")
def part_bar():
    ipc("shell", "menuBar"); time.sleep(.4); s = state(); say(s["popup"] == "apple", "Super+F2: the menu bar", s)
    key("Right"); time.sleep(.25); say(state()["popup"] != "apple" and state()["popup"], "right: the next menu", state())
    key("Down", "Down"); shoot("menu"); key("Escape"); say(not state()["popup"], "Esc closes", state())
    ipc("shell", "menuBar"); time.sleep(.35); run("wtype", "sys"); time.sleep(.15); key("Return"); say(until(lambda: state()["settings"]), "typing finds System Settings", state())
    ipc("shell", "popup", "cc", "1200"); time.sleep(.4); key("Tab"); shoot("cc-tab"); key("Tab", "Tab"); shoot("cc-tab3"); key("Escape"); say(not state()["popup"], "Esc closes Control Centre")
def part_settings():
    ipc("shell", "settings", "accessibility"); time.sleep(.8)
    front = lambda: json.loads(ctl("j/activewindow")).get("title", "")
    say(front() == "System Settings", "opens in front", front())
    subprocess.Popen([f"{ROOT}/tests/nested/run.sh", "sh", "kitty", "sh", "-c", "sleep 99"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True); until(lambda: front() != "System Settings"); time.sleep(.4)
    ipc("shell", "settings", "accessibility"); say(until(lambda: front() == "System Settings"), "asked for again: comes to the front", front())
    mine = next(c["address"] for c in json.loads(ctl("j/clients")) if c["title"] == "System Settings")
    ipc("window", "minimize", mine); until(lambda: front() != "System Settings"); time.sleep(1); ipc("shell", "settings", "accessibility"); say(until(lambda: front() == "System Settings"), "asked for from the Dock: comes back", front()); time.sleep(.6)
    ipc("shell", "spotlight"); time.sleep(.4); run("wtype", "wallpaper"); time.sleep(.6); key("Return"); time.sleep(.6); say(front() == "System Settings", "from Spotlight: in front", (front(), state())); ipc("shell", "settings", "accessibility"); time.sleep(.3)
    before = conf().get("increaseContrast", False); hit = False
    for i in range(14):
        key("Tab", wait=.06); 
        if i == 5: shoot("settings-tab")
        key("space", wait=.35)
        if conf().get("increaseContrast", False) != before: hit = True; shoot("settings-contrast"); key("space", wait=.4); break
        if state()["pane"] != "accessibility": break
    say(hit and conf().get("increaseContrast", False) == before, "Tab and Space flip a switch, and back", (i, state()))
def part_dock():
    ipc("shell", "dockKeys"); time.sleep(.4); key("Right", "Right"); shoot("dock"); say(state()["dockKeys"], "Super+F3: the Dock", state()); key("Escape"); say(not state()["dockKeys"], "Esc leaves it")
def part_notes():
    ipc("shell", "close")
    addr = next((m[1] for m in [re.search(rb"DBUS_SESSION_BUS_ADDRESS=([^\0]+)", open(f"/proc/{p}/environ", "rb").read()) for p in subprocess.run(["pgrep", "-f", f"quickshell -p {HOME}/.local/opt/mac-motion/shell"], capture_output=True, text=True).stdout.split()] if m), b"").decode()
    if not addr or "/run/user/" + str(os.getuid()) + "/bus" in addr: return say(False, "the rehearsal's own bus", addr)    # never the desktop's notifications
    note = lambda *a: subprocess.Popen(["env", "DBUS_SESSION_BUS_ADDRESS=" + addr, "notify-send", *a], stdout=subprocess.PIPE, text=True)
    note("-t", "3500", "Kısa", "3,5 saniye"); until(lambda: state()["banners"] == 1); t = time.time(); until(lambda: state()["banners"] == 0, 9); t = time.time() - t
    say(2.8 < t < 5, "a banner stays as long as its app asked", f"{t:.1f} s")
    p = note("-A", "yes=Evet", "-A", "no=Hayır", "Soru", "<img src='http://127.0.0.1:9/x.png'>Gelsin mi?"); until(lambda: state()["banners"] == 1); time.sleep(.6); shoot("note-actions")
    ipc("shell", "notifications"); time.sleep(.7); shoot("nc"); ipc("shell", "close"); p.terminate()
    ipc("shell", "close"); until(lambda: state()["banners"] == 0, 12)
    p = note("-A", "yes=Evet", "-A", "no=Hayır", "Soru iki", "Gelsin mi?"); until(lambda: state()["banners"] == 1); time.sleep(.7); click(1433, 109)
    try: say(p.communicate(timeout=3)[0].strip() == "yes", "a click on its button reaches the app")
    except subprocess.TimeoutExpired: p.terminate(); say(False, "a click on its button reaches the app", state())
    say("Soru" in state()["notes"], "kept in Notification Centre", state())
parts = {k[5:]: v for k, v in list(globals().items()) if k.startswith("part_")}
for n in sys.argv[1:] or parts:
    print("—", n); ipc("shell", "close"); parts[n]()
ipc("shell", "close")
print("keys:", "ok" if not bad else f"{bad} failed"); sys.exit(bool(bad))
