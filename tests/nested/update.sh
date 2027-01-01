#!/usr/bin/env bash
# the shell as it is now into the rehearsal home, and restarted there
cd "$(dirname "$0")/../.."; T="$PWD/build/home/.local/opt/mac-motion"
pkill -f "quickshell -p $T/shell"; cp -r orchard/shell orchard/hypr orchard/bin orchard/motion.json "$T/"; sleep .5
(tests/nested/run.sh sh env MAC_MOTION_PROBE=1 dbus-run-session -- orchard shell > build/shell2.log 2>&1 </dev/null &); sleep 4
grep -aE 'WARN|ERROR' build/shell2.log | grep -vE 'qt.svg|dbus|pipewire|powerprof|portal|built against'; true
