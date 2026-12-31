#!/usr/bin/env python3
"""Windows opening / closing and drag to reorder: does every icon glide, and does the maths agree with the layout?"""
import json, time, subprocess
from dock_measure import *
def opened():
    run("hyprctl", "dispatch", 'hl.dsp.exec_cmd("kitty --class mmtest sleep 100")'); time.sleep(2.2)
def closed():
    a = next(c["address"] for c in json.loads(run("hyprctl", "clients", "-j").stdout) if c["class"] == "mmtest")
    run("hyprctl", "dispatch", f'hl.dsp.window.kill({{ window = "address:{a}" }})'); time.sleep(1.5)
cursor(768, 300); time.sleep(.5)
for name, fn in (("pencere açıldı", opened), ("pencere kapandı", closed)):
    r = record(fn); frames(name, r)
    x0 = [s[2][0][3] for s in r]; print("  ilk simgenin x'i:", " ".join(f"{v:.0f}" for v in x0)); print(f"  en büyük adım {jump(x0):.1f} px, simge sayısı {len(r[0][2])} → {len(r[-1][2])}")
    err = max((abs(t[3] - t[4]) for s in r for t in s[2]), default=0); print(f"  hesapla gerçek yer farkı en çok {err:.1f} px")
print("önce :", ipc("probe", "order").stdout.strip())
def drag(): ipc("probe", "drag", "4", "-70", "0", "false"); time.sleep(1.4)
r = record(drag); frames("sürükle bırak", r)
print("sonra:", ipc("probe", "order").stdout.strip())
def drag2(): ipc("probe", "drag", "3", "70", "0", "false"); time.sleep(1.4)
r = record(drag2); print("geri :", ipc("probe", "order").stdout.strip())
