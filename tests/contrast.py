#!/usr/bin/env python3
"""Can the text be read? WCAG contrast of the theme's text colours (shell/config/Theme.qml) on what they are drawn
on, light and dark, glass over a dark, a middle and a bright background. Apple's minimum: 4.5 up to 17 pt, 3 above
or bold (accessibility.md). tests/contrast.py"""
import re, sys, os
src = open(os.path.join(os.path.dirname(__file__), "../orchard/shell/config/Theme.qml")).read()
def lum(c):
    f = [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c]; return .2126 * f[0] + .7152 * f[1] + .0722 * f[2]
over = lambda c, a, b: tuple(x * a + y * (1 - a) for x, y in zip(c, b))
ratio = lambda a, b: (max(lum(a), lum(b)) + .05) / (min(lum(a), lum(b)) + .05)
def text(name, dark, strong):
    m = re.search(rf"color {name}:\s*(.*)", src).group(1)
    if strong and "strong ?" in m: m = m.split("strong ?")[1].split(" : ")[0] if False else m
    q = [tuple(map(float, x)) for x in re.findall(r"Qt\.rgba\((\d[\d.]*), ([\d.]+), ([\d.]+), (?:strong \? [\d.]+ : )?([\d.]+)\)", m)]
    s = [float(x) for x in re.findall(r"strong \? ([\d.]+)", m)]
    i = 0 if dark else 1
    return q[i][:3], (s[i] if strong and s else q[i][3])
bad = 0
for dark in (False, True):
    solid = (.118,) * 3 if dark else (1, 1, 1); group = over((1,) * 3 if dark else (0,) * 3, .05 if dark else .035, solid)
    for name, need in (("text", 4.5), ("textSecondary", 4.5), ("textTertiary", 3)):
        for strong in (False, True):
            c, a = text(name, dark, strong); r = min(ratio(over(c, a, b), b) for b in (solid, group)); ok = r >= need; bad += not ok
            print("ok  " if ok else "FAIL", "dark " if dark else "light", f"{name:14}", "increased" if strong else "normal   ", f"{r:5.2f} (needs {need})")
sys.exit(bad > 0)
