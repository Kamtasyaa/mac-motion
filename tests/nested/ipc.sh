#!/usr/bin/env bash
# ipc to the shell under test (never the desktop's own shell)
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec "$ROOT/tests/nested/run.sh" sh quickshell ipc -p "${SHELL_DIR:-$ROOT/orchard/shell}" call "$@"
