#!/usr/bin/env python3
"""Mission Control, app grid and banners: frame times, and no jump when turned around half-way."""
from dock_measure import *
def frames2(name, rows):
    t = [int(r[0]) for r in rows]; d = [b - a for a, b in zip(t, t[1:])]
    if not d: print(name, "kare yok"); return
    print(f"{name}: {len(rows)} kare, ortalama {sum(d)/len(d):.2f} ms, en kötü {max(d)} ms, >25 ms: {sum(x > 25 for x in d)}")
def show(l, f=".2f"): return " ".join(format(float(x), f) for x in l)
if __name__ == "__main__":
    for i in range(3): run("hyprctl", "dispatch", f'hl.dsp.exec_cmd("kitty --class mm{i} sh -c \\"ls --color=always -la /usr/lib | head -200; sleep 200\\"")')
    time.sleep(2.5)
    def mc():
        ipc("probe", "mission", "true"); time.sleep(.9); ipc("probe", "mission", "false"); time.sleep(.9)
    r = raw(mc, "mission"); frames2("Mission Control aç/kapa", r); print("  t:", show([x[1] for x in r]))
    def turn():
        ipc("probe", "mission", "true"); time.sleep(.2); ipc("probe", "mission", "false"); time.sleep(.06); ipc("probe", "mission", "true"); time.sleep(.8)
    r = raw(turn, "mission"); frames2("Mission Control yön değiştirme", r); t = [float(x[1]) for x in r]; print("  t:", show(t)); print(f"  en büyük adım {jump(t):.3f}")
    run("grim", "-o", "TEST", f"{ROOT}/build/mission.png"); ipc("probe", "mission", "false"); time.sleep(.9)
    def lp():
        ipc("probe", "launchpad", "true"); time.sleep(.6)
    r = raw(lp, "launchpad"); frames2("Uygulama ızgarası", r)
    run("grim", "-o", "TEST", f"{ROOT}/build/launchpad.png"); ipc("probe", "launchpad", "false")
    pid = subprocess.run("pgrep -f '^quickshell -p .*mac-motion/orchard/shell' | head -1", shell=True, capture_output=True, text=True).stdout.strip()
    env = dict(l.split("=", 1) for l in open(f"/proc/{pid}/environ").read().split("\0") if "=" in l)
    note = lambda s: subprocess.run(["notify-send", "-a", "Deneme", s, "mac-motion"], env=env)
    def ban():
        note("Bir"); time.sleep(.5); note("İki"); time.sleep(.6)
    r = raw(ban, "banners"); frames2("Bildirimler", r)
    for x in r[::6]: print("   ", " | ".join(f"#{x[i]} x={float(x[i+1]):.0f} y={float(x[i+2]):.0f}" for i in range(1, len(x), 3)))
    run("grim", "-o", "TEST", f"{ROOT}/build/banners.png")
    r = raw(lambda: time.sleep(5.6), "banners"); frames2("Bildirim çıkışı", r)
    for x in r[::6]: print("   ", " | ".join(f"#{x[i]} x={float(x[i+1]):.0f} y={float(x[i+2]):.0f}" for i in range(1, len(x), 3)))
