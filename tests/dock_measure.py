#!/usr/bin/env python3
"""Drives the Dock in the test compositor and reports what it did, frame by frame."""
import os, subprocess, sys, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = f"{ROOT}/build/probe.csv"
run = lambda *a: subprocess.run([f"{ROOT}/tests/nested/run.sh", "sh", *a], capture_output=True, text=True)
ipc = lambda *a: subprocess.run([f"{ROOT}/tests/nested/ipc.sh", *a], capture_output=True, text=True)
def cursor(x, y): run("hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {x}, y = {y} }})")
def raw(fn, what="dock"):
    r = ipc("probe", "start", what, OUT)
    if r.returncode: sys.exit("probe: " + r.stdout + r.stderr)
    fn(); ipc("probe", "stop"); time.sleep(.1)
    return [l.split(",") for l in open(OUT).read().split("\n") if l]
def record(fn):
    rows = []
    for c in raw(fn):
        rows.append((int(c[0]), [float(x) for x in c[1:5]], [tuple(map(float, t.split(":"))) for t in c[5:]]))
    return rows
def frames(name, rows):
    d = [b[0] - a[0] for a, b in zip(rows, rows[1:])]
    d = [x for x in d if x < 200]
    if not d: print(name, "kare yok"); return
    print(f"{name}: {len(rows)} kare, ortalama {sum(d)/len(d):.2f} ms, en kötü {max(d)} ms, kaçan {sum(round(x/16.667)-1 for x in d if x > 25)}")
def jump(vals): return max((abs(b - a) for a, b in zip(vals, vals[1:])), default=0)

if __name__ == "__main__":
    cursor(768, 300); time.sleep(.8)
    def leave():
        cursor(700, 825); time.sleep(.7); cursor(768, 300); time.sleep(.7)
    r = record(leave); frames("büyüteç gir/çık", r)
    big = [max(t[0] for t in s[2]) for s in r]
    print("  en büyük simge:", " ".join(f"{v:.0f}" for v in big)); print(f"  kareler arası en büyük değişim {jump(big):.1f} px")
    def hide():
        ipc("probe", "revealed", "false"); time.sleep(.12); ipc("probe", "revealed", "true"); time.sleep(.8)
    r = record(hide); frames("gizlenirken geri dön", r)
    y = [s[1][1] for s in r]; print("  y:", " ".join(f"{v:.0f}" for v in y))
    def bounce():
        ipc("probe", "bounce", "3"); time.sleep(.85); ipc("probe", "stopBounce", "3"); time.sleep(.8)
    r = record(bounce); frames("zıplama", r)
    l = [s[2][3][2] for s in r]; print("  yükseklik:", " ".join(f"{v:.0f}" for v in l)); print(f"  iniş sıçraması {jump(l):.1f} px")
