#!/usr/bin/env python3
"""The genie through the real shell in the test compositor: minimise, restore, turning around half-way.
Prints frame times, continuity of position and speed, the handover events. tests/genie.py"""
import json, os, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUN = ROOT + "/tests/nested/run.sh"
def hc(*a): return subprocess.run([RUN, "sh", "hyprctl", *a], capture_output=True, text=True, timeout=5).stdout.strip()
def ipc(*a): return subprocess.run([ROOT + "/tests/nested/ipc.sh", *a], capture_output=True, text=True, timeout=5)
CL = lambda: [c for c in json.loads(hc("-j", "clients")) if c["class"] == "kitty"]
A = CL()[0]["address"]
def win(): return next(c for c in CL() if c["address"] == A)
def trace():
    rows = []
    for l in hc("macmotion", "trace").splitlines():
        f = l.split()
        if len(f) == 4: rows.append((float(f[0]), float(f[2]), float(f[3])))
    return rows
def report(name, rows):
    if len(rows) < 3: print(f"{name:26s} NO FLIGHT"); return False
    dt = [b[0] - a[0] for a, b in zip(rows, rows[1:])]
    dp = [abs(b[1] - a[1]) for a, b in zip(rows, rows[1:])]
    # speed may only change by what the spring's force gives in one frame
    jump = max(abs(b[2] - a[2]) for a, b in zip(rows[1:], rows[2:]) if b[1] not in (0, 1))
    late = sum(d > 25 for d in dt)
    print(f"{name:26s} {len(rows):3d} frames {rows[-1][0]-rows[0][0]:5.0f} ms  avg {sum(dt)/len(dt):5.2f}  worst {max(dt):5.1f}  >25ms {late}"
          f"  max step {max(dp):.3f}  max dv/frame {jump:.2f}  p {rows[0][1]:.2f}→{rows[-1][1]:.2f}")
    return True
def go(what): r = ipc("window", what, A); return r.stderr if r.returncode else ""
ev = subprocess.Popen([RUN, "sh", "python3", "-u", ROOT + "/tests/nested/events.py", "14", "macmotion"], stdout=subprocess.PIPE, text=True)
time.sleep(0.3); trace()
for k in range(2):
    err = go("minimize"); time.sleep(1.1); report("minimise", trace()); print(err, end="")
    print("   parked on", win()["workspace"]["name"], "|", hc("macmotion", "state"))
    go("restore"); time.sleep(1.1); report("restore", trace())
    print("   back on", win()["workspace"]["name"], "|", hc("macmotion", "state"))
for wait in (0.12, 0.25):
    go("minimize"); time.sleep(wait); go("restore"); time.sleep(1.1); report(f"min, turned at {wait*1000:.0f} ms", trace())
    print("   on", win()["workspace"]["name"], "|", hc("macmotion", "state"))
go("minimize"); time.sleep(0.12); go("restore"); time.sleep(0.05); go("minimize"); time.sleep(1.1); report("min, back, min", trace())
print("   on", win()["workspace"]["name"])
go("restore"); time.sleep(1); trace()
print(ev.communicate()[0].replace(A, "W"))
