#!/usr/bin/env bash
# rehearse.sh: a home of its own (build/home) with the user's orchard setup copied in, mac-motion
# installed there, and the whole desktop started as a nested session. Nothing real is written to.
set -euo pipefail
cd "$(dirname "$0")/.."; A="$PWD/build/home"
tests/nested/run.sh stop
[ ! -e "$A" ] || rm -r "$A"
mkdir -p "$A"/.local/{bin,share/rice,share/orchard,state/rice,opt} "$A"/.config/orchard
cp -a ~/.local/opt/orchard "$A/.local/opt/orchard"
for b in orchard orchard-qs; do ln -s "$A/.local/opt/orchard/bin/$b" "$A/.local/bin/$b"; done
ln -s "$A/.local/opt/orchard/hypr/hook.lua" "$A/.local/share/rice/hook.lua"
sed -e "s|=$HOME/.local/opt/orchard/|=$A/.local/opt/orchard/|" -e "s|=$HOME/.local/opt/mac-motion/|=$A/.local/opt/orchard/|" ~/.local/share/rice/orchard.rice >"$A/.local/share/rice/orchard.rice"
! grep -q "=$HOME/.local/" "$A/.local/share/rice/orchard.rice" || { echo "the rehearsal still points at the real install" >&2; exit 1; }
echo orchard >"$A/.local/state/rice/active"
# `orchard appearance` recolours every kitty listening in /tmp, the real terminals too: not from here
printf '#!/bin/sh\n[ "$1" = "@" ] && exit 0\nexec /usr/bin/kitty "$@"\n' >"$A/.local/bin/kitty"; chmod +x "$A/.local/bin/kitty"
cp ~/.config/user-dirs.dirs "$A/.config/"; mkdir -p "$A/Masaüstü/Klasör" "$A/İndirilenler"; touch "$A/Masaüstü/"{bir.txt,iki.pdf,üç.md}
cp ~/.config/orchard/{host.lua,cila.lua,settings.json} "$A/.config/orchard/"
[ ! -e ~/.config/orchard/glass-plugin ] || cp ~/.config/orchard/glass-plugin "$A/.config/orchard/"
for d in icons themes fonts applications; do [ ! -e ~/.local/share/$d ] || ln -s ~/.local/share/$d "$A/.local/share/$d"; done
ln -s ~/.config/fontconfig "$A/.config/fontconfig"
cp -a ~/.local/share/orchard/plugins "$A/.local/share/orchard/"; ln -s ~/.local/share/orchard/wallpapers "$A/.local/share/orchard/wallpapers"
make -s -C orchard/plugins/mac-motion mac-motion-test.so
tests/home.sh bash install.sh >/dev/null
P="$A/.local/opt/mac-motion/plugins/mac-motion/mac-motion.so"
install -m755 orchard/plugins/mac-motion/mac-motion-test.so "$P.new"; mv -f "$P.new" "$P"   # with the recorder
tests/nested/run.sh start "$PWD/tests/nested/installed.lua" home
tests/nested/update.sh
timeout 5 tests/nested/run.sh sh hyprctl dispatch 'hl.dsp.focus({ workspace = 1 })'
timeout 5 tests/nested/run.sh sh hyprctl macmotion ping
