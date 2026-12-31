#!/usr/bin/env bash
# home.sh CMD...: runs CMD in the rehearsal home (build/home), cut off from the real one, the
# user's systemd and D-Bus. XDG_* must go too: they name the real folders whatever HOME says.
H="$(cd "$(dirname "$0")/.." && pwd)/build/home"; [ -d "$H" ] || { echo "no rehearsal home" >&2; exit 1; }
exec env -i HOME="$H" PATH="$H/.local/bin:/usr/local/bin:/usr/bin" LANG="$LANG" TERM="${TERM:-xterm}" USER="$USER" \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent XDG_RUNTIME_DIR="${MM_RT:-/nonexistent}" \
    ${MM_SIG:+HYPRLAND_INSTANCE_SIGNATURE="$MM_SIG"} "$@"
