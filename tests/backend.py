#!/usr/bin/env python3
"""bin/orchard with everything around it replaced: a home of its own and stand-ins for hyprctl, systemctl,
brightnessctl, grim … that write down what they were asked. Nothing on the computer is touched."""
import json, os, pathlib, shutil, subprocess, sys, tempfile, time, urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent / "orchard"
T = pathlib.Path(tempfile.mkdtemp(prefix="orchard-backend-"))
HOME, RUN, BIN, LOG = T / "home", T / "run", T / "bin", T / "log"
for d in (HOME / ".config/orchard", HOME / ".local/state/orchard", HOME / ".local/share", RUN, BIN): d.mkdir(parents=True)
bad = 0


def say(name, ok, more=""):
    global bad
    bad += not ok
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f"   {more}"))


def stub(name, body="", log=True):
    p = BIN / name
    p.write_text("#!/bin/bash\n" + (f'printf "%s" "{name}" >>"{LOG}"; printf " %s" "$@" >>"{LOG}"; echo >>"{LOG}"\n' if log else "") + body + "\n")
    p.chmod(0o755)


def orchard(*a, **env):
    LOG.write_text("")
    e = {"HOME": str(HOME), "PATH": f"{BIN}:/usr/bin:/bin", "XDG_RUNTIME_DIR": str(RUN), "USER": "test", "LANG": "C.UTF-8",
         "HYPRLAND_INSTANCE_SIGNATURE": "one", **env}
    r = subprocess.run([str(ROOT / "bin/orchard"), *a], env=e, capture_output=True, text=True, timeout=40)
    return r, LOG.read_text()


def settings(**v): (HOME / ".config/orchard/settings.json").write_text(json.dumps(v))


def clients(*c): (T / "clients.json").write_text(json.dumps(list(c)))


def win(a, cls="firefox", at=(100, 100), size=(600, 400), ws=1):
    return {"address": a, "class": cls, "title": cls, "at": list(at), "size": list(size), "mapped": True, "hidden": False, "floating": True,
            "fullscreen": 0, "monitor": 0, "workspace": {"id": ws, "name": str(ws), "type": "normal"}}


mon = {"id": 0, "name": "TEST", "x": 0, "y": 0, "width": 1920, "height": 1080, "scale": 1.25, "reserved": [0, 30, 0, 70], "focused": True,
       "activeWorkspace": {"id": 1, "name": "1"}}
(T / "monitors.json").write_text(json.dumps([mon]))
(T / "workspaces.json").write_text(json.dumps([{"name": "1", "monitor": "TEST"}, {"name": "2", "monitor": "TEST"}]))
clients()
# closing a window takes it out of the list, unless it is the stubborn one
stub("hyprctl", f'''case "$1" in decorations) cat "{T}/bars" 2>/dev/null ;; clients|monitors|workspaces) cat "{T}/$1.json" ;; activewindow) echo '{{}}' ;;
dispatch) [[ "$2" == *window.close* ]] && python3 - "$2" "{T}/clients.json" <<'PY'
import json, re, sys
a = re.search("address:(\\w+)", sys.argv[1])[1]
c = [w for w in json.load(open(sys.argv[2])) if w["address"] != a or w["class"] == "org.app.stubborn"]
json.dump(c, open(sys.argv[2], "w"))
PY
;; esac; true''')
for n in ("systemctl", "wl-copy", "pw-play", "paplay", "hyprlock", "hypridle", "gsettings", "quickshell", "qs", "loginctl", "kitty"): stub(n)
stub("wl-copy", "cat >/dev/null")
stub("pidof", "exit 1", log=False)
stub("notify-send", f'cat "{T}/answer" 2>/dev/null')
stub("brightnessctl", f'''for a; do case "$a" in get) cat "{T}/bl"; exit;; set) s=1;; *) [[ "${{s:-}}" ]] && {{ printf "%s" "$a" >"{T}/bl"; exit; }};; esac; done''')
stub("xdg-user-dir", f'echo "{T}/shots"', log=False)
stub("grim", 'f="${@: -1}"; [[ "$f" == - ]] && exit 0; echo png >"$f"')
stub("date", '[[ "$1" == +* ]] && echo "2027-01-02 at 03.04.05" || /usr/bin/date "$@"', log=False)

# ---- the words
r, _ = orchard("help")
say("help shows the whole list", r.returncode == 0 and all(w in r.stdout for w in ("orchard ipc", "orchard sleep-on-battery", "orchard leave")) and "set -e" not in r.stdout, r.stdout[-200:])
r, _ = orchard("nonsense"); say("an unknown word: the list and an error", r.returncode == 1 and "orchard leave" in r.stdout)

# ---- snapping and back
clients(win("0xa"), win("0xb"))
geo = HOME / ".local/state/orchard/geometry.json"
orchard("place", "0xa", "0", "0", ".5", "1"); say("size kept before snapping", json.loads(geo.read_text()) == {"0xa": [100, 100, 600, 400]})
clients(win("0xb")); orchard("place", "0xb", "0", "0", ".5", "1")
say("a closed window is forgotten", list(json.loads(geo.read_text())) == ["0xb"], geo.read_text())
_, log = orchard("place", "0xb", "-1", "-1", "-1", "-1"); say("back to the size before", "x = 600, y = 400" in log and json.loads(geo.read_text()) == {}, log)

# ---- Spaces survive a restart of the shell
clients(win("0xa", ws=2))
_, log = orchard("fit"); say("first start of a login: one Space", 'workspace = "1"' in log, log)
_, log = orchard("fit"); say("the shell restarts: Spaces stay", "workspace =" not in log, log)
_, log = orchard("fit", HYPRLAND_INSTANCE_SIGNATURE="two"); say("next login: one Space again", 'workspace = "1"' in log, log)

# ---- a title bar of ours stays below the menu bar; an app with its own gets the whole height
bars = T / "bars"; bars.write_text("Hyprbar")
clients(win("0xk", "kitty")); _, log = orchard("place", "0xk", "0", "0", ".5", "1"); say("left half, under the menu bar with its title bar", "x = 762, y = 736" in log and "x = 0, y = 58" in log, log)
clients(win("0xf", "firefox")); _, log = orchard("place", "0xf", "0", "0", "1", "1"); say("Firefox fills it all", "y = 764" in log and "x = 0, y = 30" in log, log)
clients(win("0xk", "kitty", at=(50, 35))); _, log = orchard("fit"); say("a title bar under the menu bar: slid out", "x = 50, y = 58" in log, log)
bars.write_text("")

# ---- restart, shut down, log out
clients(win("0xa"), win("0xq", "org.quickshell")); _, log = orchard("power", "restart", ORCHARD_CLOSE_WAIT="1")
say("restart closes the apps, then restarts", "window.close" in log and log.index("window.close") < log.index("systemctl reboot") and "0xq" not in log, log)
clients(win("0xa", "org.app.stubborn")); _, log = orchard("power", "shutdown", ORCHARD_CLOSE_WAIT=".5")
say("an app that stays open stops it, by name", "poweroff" not in log and "Still open: Stubborn" in log, log)
(T / "answer").write_text("now\n"); _, log = orchard("power", "shutdown", ORCHARD_CLOSE_WAIT=".5"); (T / "answer").unlink()
say("Shut Down Anyway", "systemctl poweroff" in log, log)
_, log = orchard("power", "logout", "--now"); say("--now doesn't wait", "hl.dsp.exit()" in log and "window.close" not in log, log)
_, log = orchard("power", "sleep"); say("sleep closes nothing", log == "systemctl suspend\n", log)

# ---- idle
conf = HOME / ".local/state/orchard/hypridle.conf"
times = lambda: [int(l.split("=")[1]) for l in conf.read_text().splitlines() if "timeout = " in l and "on-" not in l]
orchard("idle"); say("idle without settings: 4:30, 5, 10, 30 min", times() == [270, 300, 600, 1800], times())
settings(lockAfterMinutes=0, displayOffMinutes=2); orchard("idle"); say("never lock, display off after 2", times() == [90, 120, 1800], times())
settings(lockAfterMinutes=0, displayOffMinutes=0); orchard("idle"); say("never at all", times() == [1800], times())
settings(lockAfterMinutes=60, displayOffMinutes=60); orchard("idle"); say("never asleep before the lock", times()[-1] > 3600, times())
bl = T / "bl"
bl.write_text("40"); orchard("dim"); say("dim halves", bl.read_text() == "20"); orchard("undim"); say("and back", bl.read_text() == "40")
bl.write_text("3"); orchard("dim"); say("dim never brightens", int(bl.read_text()) <= 3); orchard("undim")
bl.write_text("40"); orchard("dim"); bl.write_text("77"); orchard("undim"); say("brightness set meanwhile stays", bl.read_text() == "77")
r, _ = orchard("undim"); say("undim without dim", r.returncode == 0 and bl.read_text() == "77")
ps = T / "ps"
def supply(**k):
    shutil.rmtree(ps, ignore_errors=True)
    for n, v in k.items():
        (ps / n).mkdir(parents=True)
        for a, b in v.items(): (ps / n / a).write_text(b + "\n")
sleeps = lambda: "suspend" in orchard("sleep-on-battery", ORCHARD_POWER_SUPPLY=str(ps))[1]
supply(BAT0={"type": "Battery", "status": "Discharging"}); say("on battery: sleeps", sleeps())
supply(BAT0={"type": "Battery", "status": "Charging"}); say("charging: stays awake", not sleeps())
supply(mouse={"type": "Battery", "scope": "Device", "status": "Discharging"}); say("a desktop with a wireless mouse: stays awake", not sleeps())

# ---- lock screen
(HOME / ".face").write_text("x"); odd = HOME / "a&b|c\\d #1.jpg"; odd.write_text("x"); settings(wallpaper=str(odd), clock24=False); orchard("lock")
lk = (HOME / ".local/state/orchard/hyprlock.conf").read_text()
say("odd wallpaper names reach the lock screen", str(odd).replace("#", "##") in lk and "@" not in lk.replace("@import", ""), lk[:900])
say("12 hour clock there too", "%-I:%M" in lk)

stub("hyprlock", '[[ "$*" != *-c* ]]'); _, log = orchard("lock", "--immediate"); say("a lock screen that won't start: the plain one", "--grace 0" in log and log.endswith("hyprlock \n") or log.endswith("hyprlock\n"), log); stub("hyprlock")

# ---- pictures
settings()
for _ in range(2): orchard("screenshot", "screen")
say("two pictures in one second", len(list((T / "shots").iterdir())) == 2, list((T / "shots").iterdir()))
stub("grim", "exit 1"); r, log = orchard("screenshot", "screen")
say("a failed picture says so", r.returncode == 1 and "wasn’t taken" in log and len(list((T / "shots").iterdir())) == 2, log)

# ---- out of the Bin again
tr = HOME / ".local/share/Trash"; (tr / "files").mkdir(parents=True); (tr / "info").mkdir()
def binned(name, at, when, what):
    (tr / "files" / name).write_text(what); (tr / "info" / (name + ".trashinfo")).write_text(f"[Trash Info]\nPath={urllib.parse.quote(str(at))}\nDeletionDate={when}\n")
note = HOME / "ç %20 note.txt"
binned("a", note, "2027-01-01T10:00:00", "old"); binned("b", note, "2027-01-02T10:00:00", "new")
r, _ = orchard("unbin", str(note)); say("the newest comes back to its place", r.returncode == 0 and note.read_text() == "new" and not (tr / "info/b.trashinfo").exists() and (tr / "files/a").exists(), r.stderr)
r, _ = orchard("unbin", str(note)); say("never over what is there", r.returncode == 1 and note.read_text() == "new" and (tr / "files/a").exists())

# ---- light and dark
r, log = orchard("appearance", "purple"); say("only light or dark", r.returncode == 1 and not (HOME / ".local/state/orchard/appearance").exists(), log)

shutil.rmtree(T)
print("backend:", "ok" if not bad else f"{bad} failed"); sys.exit(bool(bad))
