#!/usr/bin/env bash
# ipc to the shell under test (never the desktop's own shell): in the rehearsal session the one
# installed there, else the one in the source tree
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; D="$ROOT/orchard/shell"
[ ! -e "/run/user/$(id -u)/mmt/home" ] || D="$ROOT/build/home/.local/opt/mac-motion/shell"
exec "$ROOT/tests/nested/run.sh" sh quickshell ipc -p "${SHELL_DIR:-$D}" call "$@"
