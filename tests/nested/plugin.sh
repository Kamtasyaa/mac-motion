#!/usr/bin/env bash
# build mac-motion.so and (re)load it into the test compositor only
set -euo pipefail
cd "$(dirname "$0")/../.."
P="$PWD/orchard/plugins/mac-motion/mac-motion-test.so"; H="tests/nested/run.sh sh hyprctl"
make -s -j2 -C orchard/plugins/mac-motion mac-motion.so mac-motion-test.so 2>&1 | { ! grep -E "error|warning" -A3; } || exit 1
$H plugin unload "$P" >/dev/null || true; $H plugin unload "${P/-test/}" >/dev/null || true
$H plugin load "$P"; $H macmotion ping
