#!/usr/bin/env python3
"""How long from the command to the first presented frame of a full-screen surface, and the gaps after it."""
import subprocess, sys, time, os
from dock_measure import *
for what in sys.argv[1:] or ["launchpad", "mission"]:
    for k in range(4):
        t0 = {}
        def go():
            t0["t"] = time.time() * 1000; ipc("probe", what, "true"); time.sleep(.9)
        r = raw(go, what); t = [int(x[0]) for x in r]
        ipc("probe", what, "false"); time.sleep(.7)
        d = [b - a for a, b in zip(t, t[1:])]
        print(f"{what:10} #{k} first frame {t[0]-t0['t']:5.0f} ms after the call, {len(t)} frames, gaps: {d[:8]} worst later {max(d[8:] or [0])}")
