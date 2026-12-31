#!/usr/bin/env bash
# Freeze the genie at several points and take a picture of each: tests/genie_frames.sh [OUTDIR]
set -euo pipefail
cd "$(dirname "$0")/.."; OUT="${1:-build/genie}"; mkdir -p "$OUT"
N=tests/nested/run.sh; hc() { $N sh hyprctl "$@"; }
A=$(hc -j clients | python3 -c 'import json,sys;c=json.load(sys.stdin);print(c[0]["address"])')
hc macmotion freeze 0 >/dev/null
hc macmotion minimize "$A" 900 830 48 special:orchard-minimized
for p in 0 0.1 0.25 0.4 0.55 0.7 0.85 1; do
    hc macmotion freeze $p >/dev/null; sleep 0.12; $N sh grim "$OUT/p$p.png"
done
hc macmotion state
hc macmotion freeze -1; hc macmotion restore "$A" 900 830 48 1; sleep 0.9; hc macmotion state; $N sh grim "$OUT/after.png"
magick montage "$OUT"/p{0,0.1,0.25,0.4,0.55,0.7,0.85,1}.png "$OUT/after.png" -tile 3x3 -geometry 800x+4+4 "$OUT/sheet.png"
