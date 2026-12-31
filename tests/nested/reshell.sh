#!/usr/bin/env bash
# restart the shell under test and print its own warnings
cd "$(dirname "$0")/../.."
pkill -f "quickshell -p $PWD/orchard/shell"; sleep 0.7
(tests/nested/shell.sh > build/shell.log 2>&1 &)
sleep "${1:-4.5}"; grep -aE 'WARN|ERROR' build/shell.log | grep -vE 'qt.svg|dbus|pipewire|powerprof|portal|built against'; true
