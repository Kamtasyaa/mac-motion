#!/usr/bin/env bash
# the test build of the plugin, as it is now, into the running rehearsal
cd "$(dirname "$0")/../.."; make -s -C orchard/plugins/mac-motion mac-motion-test.so || exit 1
P="$PWD/build/home/.local/opt/mac-motion/plugins/mac-motion/mac-motion.so"; R=tests/nested/run.sh
timeout 5 $R sh hyprctl plugin unload "$P" >/dev/null
install -m755 orchard/plugins/mac-motion/mac-motion-test.so "$P.new"; mv -f "$P.new" "$P"
timeout 5 $R sh hyprctl plugin load "$P"; timeout 5 $R sh hyprctl reload >/dev/null; sleep 1; timeout 5 $R sh hyprctl macmotion ping
