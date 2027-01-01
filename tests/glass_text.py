#!/usr/bin/env python3
"""Can text on glass be read with a window of the opposite colour behind it? Light panels over black, dark ones over
white, measured in the picture (the thinnest strokes are paler than their colour, so 4.2 stands for 4.5 here).
In the rehearsal. tests/glass_text.py → build/glass-text/*.png   (about 20 s)"""
import glob, json, os, re, shutil, socket, subprocess, sys, time
from dock_measure import *
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = b""
    while (b := s.recv(1 << 16)): r += b
    s.close(); return r.decode()
mm = lambda c: ctl("/macmotion " + c)
OUT = f"{ROOT}/build/glass-text"; os.makedirs(OUT, exist_ok=True); HOME = f"{ROOT}/build/home"; D = f"{HOME}/Masaüstü"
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
from PIL import Image
# logical boxes around words
WORDS = {"app": [("About Terminal", (90, 42, 190, 58))], "wifi": [("Known Networks", (945, 86, 1040, 100)), ("network", (980, 112, 1165, 128))], "cc": [("Display", (915, 290, 970, 300)), ("network", (954, 80, 1050, 92))],
         "nc": [("date", (1395, 178, 1490, 190))], "spot": [("hint", (465, 222, 620, 246))], "ask": [("body", (630, 463, 910, 490))], "osd": [("Sound", (1232, 42, 1290, 56))]}
OPEN = {"app": ("shell", "popup", "app:0", "60"), "wifi": ("shell", "popup", "wifi", "1200"), "cc": ("shell", "popup", "cc", "1200"), "nc": ("shell", "popup", "nc", "1200"),
        "spot": ("shell", "spotlight"), "ask": ("shell", "confirm", "restart"), "osd": ("osd", "volume")}
def lum(c):
    f = [x / 255 / 12.92 if x / 255 <= .04045 else ((x / 255 + .055) / 1.055) ** 2.4 for x in c]; return .2126 * f[0] + .7152 * f[1] + .0722 * f[2]
bad, was = 0, json.load(open(CONF))["appearance"]
ctl("/dispatch hl.dsp.window.close({ window = 'class:org.quickshell' })"); time.sleep(.3)
for mode, behind in (("light", "#000000"), ("dark", "#ffffff")):
    for c in json.loads(ctl("j/clients")):
        if "quickshell" not in c["class"]: ctl(f"/dispatch hl.dsp.window.kill({{ window = 'address:{c['address']}' }})")
    ipc("shell", "close"); ipc("shell", "appearance", mode); time.sleep(.5)
    subprocess.Popen([f"{ROOT}/tests/nested/run.sh", "sh", "kitty", "-o", f"background={behind}", "-o", "background_opacity=1", "sh", "-c", "sleep 999"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    kitty = lambda: [c["address"] for c in json.loads(ctl("j/clients")) if c["class"] == "kitty"]
    until(kitty); time.sleep(.4); run("orchard", "place", kitty()[0], "0", "0", "1", "1"); time.sleep(.6); mm("hand 20 500")
    for n, cmd in OPEN.items():
        ipc("shell", "close"); ipc(*cmd); time.sleep(.6); shoot(f"{mode}-{n}"); pic = Image.open(f"{OUT}/{mode}-{n}.png").convert("RGB")
        for word, box in WORDS[n]:
            b = pic.crop([int(v * 1.25) for v in box]).tobytes(); px = sorted(lum(b[i:i + 3]) for i in range(0, len(b), 3))
            ground, ink = px[len(px) // 2], px[int(len(px) * .004)] if mode == "light" else px[-1 - int(len(px) * .004)]
            r = (max(ground, ink) + .05) / (min(ground, ink) + .05); bad += r < 4.2; print("ok  " if r >= 4.2 else "FAIL", f"{mode:5} {n:5} {word:16} {r:5.2f}", flush=True)
ipc("shell", "close"); ipc("shell", "appearance", was)
sys.exit(bad > 0)
