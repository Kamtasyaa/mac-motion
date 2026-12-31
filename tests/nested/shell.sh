#!/usr/bin/env bash
# Runs the shell under test inside the test compositor, with its own settings and D-Bus.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SHELL_DIR="${1:-$ROOT/orchard/shell}"
C="$ROOT/build/config"; mkdir -p "$C/orchard"
cp ~/.config/orchard/settings.json "$C/orchard/"; cp -r ~/.config/fontconfig "$C/" 2>/dev/null || true
exec "$ROOT/tests/nested/run.sh" sh env MAC_MOTION_PROBE=1 XDG_CONFIG_HOME="$C" XDG_STATE_HOME="$ROOT/build/state" dbus-run-session -- quickshell -p "$SHELL_DIR" -n
