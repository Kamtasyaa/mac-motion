#!/usr/bin/env python3
"""Opens every panel, menu, window and settings pane in the rehearsal, photographs each into build/tour/ and
fails on anything the shell complains about while it does. tour.py [name…] = only those.
tour.py setting=value … [name…]: with these settings meanwhile, into build/tour-value…/ (appearance=light increaseContrast=true)"""
import json, os, pathlib, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "build/tour"; OUT.mkdir(parents=True, exist_ok=True)
LOG = ROOT / "build/shell2.log"
RUN = [str(ROOT / "tests/nested/run.sh"), "sh"]
ipc = lambda *a: subprocess.run([str(ROOT / "tests/nested/ipc.sh"), *map(str, a)], capture_output=True, text=True, timeout=10)
sh = lambda *a: subprocess.run([*RUN, *a], capture_output=True, text=True, timeout=15)
only = [a for a in sys.argv[1:] if "=" not in a]
CONF = ROOT / "build/home/.config/orchard/settings.json"      # the rehearsal's
before = CONF.read_text()
if extra := dict(a.split("=", 1) for a in sys.argv[1:] if "=" in a):
    OUT = ROOT / ("build/tour-" + "-".join(k if v == "true" else v for k, v in extra.items())); OUT.mkdir(parents=True, exist_ok=True)
    CONF.write_text(json.dumps({**json.loads(before), **{k: json.loads(v) if v in ("true", "false") else v for k, v in extra.items()}}, indent=4)); time.sleep(1.5)
PANES = "wifi bluetooth network battery general update accessibility appearance controlcenter desktop displays wallpaper notifications sound focus lockscreen keyboard trackpad".split()
stops = [("apple", ["shell", "popup", "apple", 8]), ("app", ["shell", "popup", "app:0", 60]), ("edit", ["shell", "popup", "app:2", 200])]
stops += [(p, ["shell", "popup", p, 1200]) for p in ("wifi", "bt", "battery", "sound", "input", "cc", "nc")]
stops += [("spotlight", ["shell", "spotlight"]), ("launchpad", ["shell", "launchpad"]), ("mission", ["shell", "mission"]), ("forcequit", ["shell", "forceQuit"]),
          ("restart", ["shell", "confirm", "restart"]), ("emptytrash", ["shell", "confirm", "emptytrash"]), ("shotbar", ["shell", "screenshotBar"]),
          ("osd", ["osd", "volume"]), ("osd-mic", ["osd", "mic"]), ("osd-key", ["osd", "keyboard"]), ("about", ["shell", "about"])]
stops += [("s-" + p, ["shell", "settings", p]) for p in PANES]
bad, mark = [], LOG.stat().st_size
for name, cmd in stops:
    if only and name not in only: continue
    if not name.startswith("s-"): ipc("shell", "close")
    r = ipc(*cmd)
    time.sleep(.3 if name.startswith("osd") else .55)
    sh("grim", "-o", "TEST", str(OUT / f"{name}.png"))
    with LOG.open("rb") as f: f.seek(mark); new = f.read().decode("utf-8", "replace"); mark = f.tell()
    lines = [l for l in new.splitlines() if ("WARN" in l or "ERROR" in l) and not any(k in l for k in ("qt.svg", "dbus", "pipewire", "powerprof", "portal", "built against", "Image: Failed to get image from provider", "removePath: path is empty"))]
    if r.returncode or lines: bad.append(name); print("FAIL", name, r.stderr.strip()[:200], *lines[:6], sep="\n     ")
ipc("shell", "close")
if extra: CONF.write_text(before)
print("tour:", "ok" if not bad else "trouble in " + ", ".join(bad)); sys.exit(bool(bad))
