"""Windows and Spaces turned around half-way (test compositor only, test build of the plugin).
Every frame's position is read from the compositor; a jump is a change of place, or of speed, larger
than the spring could make in one frame."""
import json, subprocess, sys, time, os
HERE = os.path.dirname(os.path.abspath(__file__)); RUN = HERE + "/nested/run.sh"
def ctl(*a): return subprocess.run([RUN, "sh", "hyprctl", *a], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=20).stdout
def lua(s):
    r = ctl("dispatch", s)
    if r.strip() != "ok": print("  !", s, r.strip())
def batch(steps):
    """steps: (ms, 'hyprctl args') sent from one shell inside, so timing is even"""
    t0 = time.monotonic(); ps = []
    for ms, a in steps:
        d = t0 + ms / 1000 - time.monotonic()
        if d > 0: time.sleep(d)
        ps.append(subprocess.Popen([RUN, "sh", "hyprctl", *a], stdout=subprocess.DEVNULL, stdin=subprocess.DEVNULL))
    for p in ps: p.wait()
def watch(steps, tail=1.2):
    ctl("macmotion", "watch"); batch(steps); time.sleep(tail)
    rows = []
    for l in ctl("macmotion", "watch").splitlines():
        p = l.split()
        if len(p) < 2 or p[0] == "ok": continue
        d = {"t": float(p[0])}
        for f in p[1:]:
            k, v = f.split("="); d[k] = [float(x) for x in v.rstrip("*").split(",")]; d[k + "*"] = v.endswith("*")
        rows.append(d)
    return rows
def report(name, t, xs, unit, omega, dist, extra=0):
    """omega, dist: of the spring; the most one frame of it can change the speed is about w^2 * dist * dt"""
    v = [(b - a) / (q - p) * 1000 for a, b, p, q in zip(xs, xs[1:], t, t[1:])]
    first = next((i for i, x in enumerate(v) if abs(x) > dist * 0.01), None)
    if first is None: print(f"{name:34} did not move"); return False
    last = max(i for i, x in enumerate(v) if abs(x) > dist * 0.002)
    step, most = abs(xs[first + 1] - xs[first]), omega * omega * dist * 0.0167 ** 2 * 1.5 + extra * 0.0167  # from standstill
    T, V = t[first:last + 2], v[first:last + 1]
    dt = [b - a for a, b in zip(T[1:], T[2:])]  # not the time since the last frame before it moved
    dv = [abs(b - a) for a, b in zip(V, V[1:])]
    lim = omega * omega * dist * 0.0167 + extra
    worst = max(dv[1:] or [0]); ok = worst <= lim and step <= most and max(abs(b - a) for a, b in zip(xs, xs[1:])) < dist * 0.35
    print(f"{name:34} {'ok  ' if ok else 'JUMP'} {T[-1]-T[0]:5.0f} ms  frames avg {sum(dt)/len(dt):.2f} worst {max(dt):.1f}  >25ms: {sum(d > 25 for d in dt)}"
          f"  biggest change of speed {worst:.0f} (limit {lim:.0f}) {unit}/s  first step {step/dist:.1%} (limit {most/dist:.0%})  end {xs[-1]:.2f}")
    if "-v" in sys.argv: print("   ", " ".join(f"{x:.2f}" + (f"[{b-a:.0f}ms]" if b - a > 20 else "") for x, a, b in zip(xs[first:last + 2], T, T[1:] + T[-1:])))
    return ok
def camera(rows):
    """where the view is on the strip, from whichever Space is on it"""
    c = []
    for r in rows:
        seen = [(abs(r[k][0]), int(k[1:]) - r[k][0] / 1536) for k in r if k[0] == "s" and not k.endswith("*") and abs(r[k][0]) < 1536 + 60]
        c.append(min(seen)[1] if seen else c[-1])
    return c
def go(ws): return ["dispatch", f"hl.dsp.focus({{ workspace = {ws} }})"]
def swipe(at, dxs, every=16, fingers=3, end=True):
    s = [(at, ["macmotion", f"swipe begin {fingers}"])] + [(at + 8 + i * every, ["macmotion", f"swipe update {dx}"]) for i, dx in enumerate(dxs)]
    return s + ([(at + 8 + len(dxs) * every, ["macmotion", "swipe end"])] if end else [])
ONLY = next((a[2:] for a in sys.argv if a.startswith("-k")), "")  # -kflick: only tests with that in their name
W = 2 * 3.14159
def spaces():
    ok = []
    ids = {w["id"] for w in json.loads(ctl("workspaces", "-j"))}
    for i in (2, 3):
        if i not in ids:
            lua(f"hl.dsp.focus({{ workspace = {i} }})"); lua("hl.dsp.exec_cmd('kitty -o confirm_os_window_close=0')"); time.sleep(1.2)
    lua("hl.dsp.focus({ workspace = 1 })"); time.sleep(1)
    for name, steps, start in [
        ("Space 1 > 2", [(100, go(2))], 1),
        ("Space 1 > 2 > 1 at 120 ms", [(100, go(2)), (220, go(1))], 1),
        ("Space 1 > 2 > 3 at 120 ms", [(100, go(2)), (220, go(3))], 1),
        ("Space 1 > 2 > 1 > 2 > 1", [(100, go(2)), (200, go(1)), (300, go(2)), (400, go(1))], 1),
        ("swipe far, let go", swipe(100, [-20] * 14), 1),
        ("swipe short, falls back", swipe(100, [-6] * 14), 1),
        ("flick", swipe(100, [-25] * 5), 1),
        ("slide caught by fingers, taken back", [(100, go(2))] + swipe(220, [12] * 14), 1),
        ("swipe, then back during the slide", swipe(100, [-25] * 8) + [(320, go(1))], 1),
    ]:
        if ONLY not in name: continue
        lua(f"hl.dsp.focus({{ workspace = {start} }})"); time.sleep(0.9)
        rows = watch(steps); ok.append(report(name, [r["t"] for r in rows], camera(rows), "Spaces", W / 0.5, 1, 4.0 if "caught" in name else 2.0 if "flick" in name or "swipe" in name else 0))  # the made-up hand turns at once: 12 px per 16 ms
    return ok
def windows():
    ok = []
    lua("hl.dsp.focus({ workspace = 1 })"); time.sleep(0.9)
    a = next(c for c in json.loads(ctl("clients", "-j")) if c["workspace"]["id"] == 1)["address"]
    mv = lambda x, y: ["dispatch", f"hl.dsp.window.move({{ x = {x}, y = {y}, window = 'address:{a}' }})"]
    fs = ["dispatch", f"hl.dsp.window.fullscreen({{ window = 'address:{a}' }})"]
    for name, steps, dist in [
        ("move", [(100, mv(600, 250))], 500),
        ("move, back at 120 ms", [(100, mv(600, 250)), (220, mv(100, 100))], 500),
        ("move, sideways at 120 ms", [(100, mv(600, 100)), (220, mv(300, 280))], 500),
        ("fullscreen", [(100, fs)], 636),
        ("fullscreen, off at 120 ms", [(100, fs), (220, fs)], 636),
        ("leaving fullscreen, on at 100 ms", [(100, fs), (200, fs)], 636),
    ]:
        if ONLY not in name: continue
        big = lambda: next(c for c in json.loads(ctl("clients", "-j")) if c["address"] == a)["fullscreen"] != 0
        if big(): ctl(*fs); time.sleep(0.8)
        ctl(*mv(100, 100)); time.sleep(0.8)
        if "leaving" in name: ctl(*fs); time.sleep(0.9)
        rows = [r for r in watch(steps) if a in r]
        for i, part in enumerate(("x", "y", "width", "height")):
            xs = [r[a][i] for r in rows]
            if max(xs) - min(xs) > 5: ok.append(report(f"{name}: {part}", [r["t"] for r in rows], xs, "px", W / 0.4, 1536 - 640 if part == "width" and "fullscreen" in name else max(dist, max(xs) - min(xs))))
    return ok
if __name__ == "__main__":
    what = [a for a in sys.argv[1:] if a[0] != "-"] or ["spaces", "windows"]
    if "--without" in sys.argv: ctl("macmotion", "momentum off")  # Hyprland alone, to see that the jumps are found
    ok = [x for w in what for x in globals()[w]()]
    ctl("macmotion", "momentum on")
    print(f"{sum(ok)} of {len(ok)} ok"); sys.exit(not all(ok))
