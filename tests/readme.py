#!/usr/bin/env python3
"""Pictures and short films for the README, from the rehearsal session (tests/rehearse.sh first):
tests/readme.py [genie|pointer|stills …]  → docs/*.webp, docs/*.jpg. Look at every one before publishing:
the menus read the real machine (Wi-Fi name, devices)."""
import glob, json, math, os, signal, socket, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RUN = ROOT + "/tests/nested/run.sh"
T = ROOT + "/build/home/.local/opt/mac-motion"; os.environ["SHELL_DIR"] = T + "/shell"
SOCK = max(glob.glob(f"/run/user/{os.getuid()}/mmt/hypr/*/.socket.sock"), key=os.path.getmtime)   # the test one, never the desktop's
os.makedirs(ROOT + "/docs", exist_ok=True); os.makedirs(ROOT + "/build/readme", exist_ok=True)
def sh(*a): return subprocess.run([RUN, "sh", *a], capture_output=True, text=True, timeout=20).stdout
def ipc(*a): return subprocess.run([ROOT + "/tests/nested/ipc.sh", *a], capture_output=True, text=True, timeout=5)
def ctl(cmd):
    s = socket.socket(socket.AF_UNIX); s.connect(SOCK); s.sendall(cmd.encode()); r = b""
    while (d := s.recv(1 << 20)): r += d
    s.close(); return r.decode()
hand = lambda x, y: ctl(f"/macmotion hand {x:.0f} {y:.0f}")
clients = lambda: json.loads(ctl("j/clients"))
def window(x, y, w, h, file, first, light=False):
    """the Terminal with something to read in it"""
    old = {c["address"] for c in clients()}
    subprocess.Popen([RUN, "sh", T + "/bin/orchard-term", "-o", "listen_on=none", "--title", os.path.basename(file), "sh", "-c",
        f"printf '\\033[?25l'; bat --style=plain --paging=never --color=always --wrap=never --theme={'OneHalfLight' if light else 'OneHalfDark'} -r {first}:{first + 45} '{file}'; sleep 600"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    for _ in range(50):
        time.sleep(.1); new = [c["address"] for c in clients() if c["address"] not in old]
        if new: break
    sel = f"window = 'address:{new[0]}'"; time.sleep(.3)
    ctl(f"/dispatch hl.dsp.window.resize({{ x = {w}, y = {h}, {sel} }})"); ctl(f"/dispatch hl.dsp.window.move({{ x = {x}, y = {y}, {sel} }})")
    return new[0]
def desk(m):
    """Light or Dark, with two fresh windows (ours: everything in the rehearsal session is)"""
    for c in [c for c in clients() if "quickshell" not in c["class"]]: ctl(f"/dispatch hl.dsp.window.kill({{ window = 'address:{c['address']}' }})")
    ipc("shell", "appearance", m); time.sleep(1.5); l = m == "light"
    w = window(560, 80, 700, 480, T + "/hypr/orchard.lua", 88, l), window(170, 200, 760, 480, T + "/motion.json", 3, l); time.sleep(1); return w
def film(name, act, crop, width, fps=30, quality=72):
    mkv = f"{ROOT}/build/readme/{name}.mkv"
    p = subprocess.Popen([RUN, "sh", "wf-recorder", "-y", "-o", "TEST", "-r", "60", "-c", "libx264", "-p", "preset=ultrafast", "-p", "crf=10", "-x", "yuv420p", "-f", mkv],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    time.sleep(1.2); act(); os.killpg(p.pid, signal.SIGINT); p.wait(10)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "0.9", "-i", mkv, "-vf", f"{crop + ',' if crop else ''}fps={fps},scale={width}:-2:flags=lanczos",
        "-c:v", "libwebp_anim", "-quality", str(quality), "-compression_level", "4", "-loop", "0", f"{ROOT}/docs/{name}.webp"], check=True)
    print(name, os.path.getsize(f"{ROOT}/docs/{name}.webp") // 1024, "KB")
def still(name):
    png = f"{ROOT}/build/readme/{name}.png"; sh("grim", "-o", "TEST", png)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", png, "-q:v", "3", f"{ROOT}/docs/{name}.jpg"], check=True)
    print(name, os.path.getsize(f"{ROOT}/docs/{name}.jpg") // 1024, "KB")

what = sys.argv[1:] or ["stills", "genie", "pointer"]
# the copy in the rehearsal home must not show the real network name
cc = open(T + "/shell/bar/ControlCenter.qml").read()
if "Sys.activeNetwork.name" in cc: open(T + "/shell/bar/ControlCenter.qml", "w").write(cc.replace("Sys.activeNetwork.name", "\"Home\"")); time.sleep(3)
# and not the user's own apps in the Dock either
st = ROOT + "/build/home/.config/orchard/settings.json"; d = json.load(open(st))
d.update(dockPinned=["orchard:finder", "orchard:launchpad", "firefox", "orchard:terminal", "org.gnome.TextEditor", "orchard:settings"],
    recentApps=[], dockRecents=False, showVpn=False, showMic=False, showInput=False)
json.dump(d, open(st, "w"), indent=4); time.sleep(1)
hand(1400, 620)
if "stills" in what: desk("light"); still("desktop-light")
b, a = desk("dark")
if "stills" in what:
    still("desktop-dark")
    ipc("shell", "controlCenter"); time.sleep(1); still("control-centre"); ipc("shell", "close"); time.sleep(.5)
    ipc("shell", "mission"); time.sleep(1.2); still("mission-control"); ipc("shell", "close"); time.sleep(.8)
if "genie" in what:
    def act():
        for k in range(2):
            ipc("window", "minimize", a); time.sleep(1.3); ipc("window", "restore", a); time.sleep(1.3)
            if not k: ipc("window", "minimize", a); time.sleep(.35); ipc("window", "restore", a); time.sleep(1.2); break     # turned around half-way
    film("genie", act, "", 960)
if "pointer" in what:
    X, Y = 1150, 300
    def act():
        t0 = time.monotonic()
        while (t := time.monotonic() - t0) < 3.2:
            hand(X + (150 * math.sin(2 * math.pi * 3 * t) if .4 < t < 1.9 else 0), Y); time.sleep(.008)
    for c in (a, b): ctl(f"/dispatch hl.dsp.window.move({{ x = 60, y = 400, window = 'address:{c}' }})")
    time.sleep(.8); film("pointer", act, "crop=800:400:980:180", 640)
