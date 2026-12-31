#!/usr/bin/env python3
"""The dragged Dock icon settling into its gap, measured on the window that draws it."""
from overlays import *
cursor(768, 300); time.sleep(.3)
for a in (("4", "-70"), ("3", "70")):
    r = raw(lambda: (ipc("probe", "drag", *a, "0", "false"), time.sleep(1)), "fx")
    frames2("bırakma " + a[1], r); print("  x:", show([x[2] for x in r], ".0f"))
