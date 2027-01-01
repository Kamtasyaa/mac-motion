#!/usr/bin/env python3
"""Can the text be read? WCAG contrast of the theme's colours (shell/config/Theme.qml) on what they are drawn on,
light and dark, normal and Increase Contrast. Apple's minimum: 4.5 up to 17 pt, 3 above or bold; 3 for a control's
own shape (accessibility.md). tests/contrast.py"""
import os, re, sys
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../orchard/shell/config/Theme.qml")).read()
def lum(c):
    f = [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c]; return .2126 * f[0] + .7152 * f[1] + .0722 * f[2]
over = lambda c, a, b: tuple(x * a + y * (1 - a) for x, y in zip(c, b))
ratio = lambda a, b: (max(lum(a), lum(b)) + .05) / (min(lum(a), lum(b)) + .05)
hexa = lambda h: tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))
def text(name, dark, strong):
    line = re.search(rf"color {name}:\s*(.*)", src)[1]
    q = re.findall(r"Qt\.rgba\((\d[\d.]*), [\d.]+, [\d.]+, (?:strong \? ([\d.]+) : )?([\d.]+)\)", line)[0 if dark else 1]
    return (float(q[0]),) * 3, float(q[1] if strong and q[1] else q[2])
palette = {n: [hexa(h) for h in re.findall(r"#\w{6}", v)] for n, v in re.findall(r"^\s+(\w+):\s*\[(.*?)\]", src, re.M)}
if len(palette) != 9: sys.exit("the palette isn't where it was")
bad = 0
def say(what, r, need):
    global bad; ok = r >= need; bad += not ok; print("ok  " if ok else "FAIL", f"{what:46} {r:5.2f} (needs {need})")
for dark in (False, True):
    solid = (.118,) * 3 if dark else (1, 1, 1); group = over((1,) * 3 if dark else (0,) * 3, .05 if dark else .035, solid); look = "dark " if dark else "light "
    for strong in (False, True):
        for name in ("text", "textSecondary", "textTertiary"):
            c, a = text(name, dark, strong); say(look + name + (", increased" if strong else ""), min(ratio(over(c, a, b), b) for b in (solid, group)), 7 if strong and name != "textTertiary" else 4.5)
    say(look + "red words", min(ratio(palette["red"][3] if dark else hexa(re.search(r'redText:.*"(#\w{6})"', src)[1]), b) for b in (solid, group)), 4.5)
    say(look + "keyboard ring, blue", min(ratio(palette["blue"][1 if dark else 0], b) for b in (solid, group)), 3)
for n, v in palette.items(): say(f"white on the {n} selection", ratio((1, 1, 1), v[2]), 4.5)
sys.exit(bad > 0)
