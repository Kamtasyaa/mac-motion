#!/usr/bin/env bash
# nested/run.sh start [config] | stop | sh CMD... : a second Hyprland for tests. Its window sits on a
# hidden workspace of the desktop session and never takes focus; it draws on a headless output.
# Every command for it goes through `sh`, which refuses to run if the test instance isn't there,
# so nothing meant for the test can reach the desktop session.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
HOST_RT="/run/user/$(id -u)"
RT="$HOST_RT/mmt"            # short: the IPC socket path has a 107 byte limit
CFG="${2:-$HERE/hyprland.lua}"
inside() {
    local sock sig way
    sock=$(ls -t "$RT"/hypr/*/.socket.sock 2>/dev/null | head -1) || true
    [ -n "$sock" ] || { echo "test compositor is not running" >&2; return 1; }
    [ -S "$(dirname "$sock")/.socket2.sock" ] || { echo "no event socket" >&2; return 1; }
    sig=$(basename "$(dirname "$sock")")
    way=$(basename "$(ls "$RT"/wayland-* | grep -v lock | head -1)")
    if [ -f "$RT/home" ]; then MM_RT="$RT" MM_SIG="$sig" "$HERE/../home.sh" env WAYLAND_DISPLAY="$way" "$@"
    else env -u DISPLAY XDG_RUNTIME_DIR="$RT" HYPRLAND_INSTANCE_SIGNATURE="$sig" WAYLAND_DISPLAY="$way" "$@"; fi
}
case "$1" in
start)
    [ ! -e "$RT" ] || { echo "already running (stop first)" >&2; exit 1; }
    mkdir -p -m700 "$RT"
    XDG_RUNTIME_DIR="$HOST_RT" hyprctl eval \
        'hl.window_rule({ name = "mac-motion-test", match = { class = "^aquamarine$" }, workspace = "special:mac-motion-test silent", no_initial_focus = true })' >/dev/null
    # `home` as the third word: everything as installed in the rehearsal home, cut off from the real one
    CLEAN=(env -u HYPRLAND_INSTANCE_SIGNATURE -u DISPLAY -u NOTIFY_SOCKET)
    if [ "${3:-}" = home ]; then touch "$RT/home"; export MM_RT="$RT"; CLEAN=("$HERE/../home.sh" env); fi
    "${CLEAN[@]}" \
        XDG_RUNTIME_DIR="$RT" WAYLAND_DISPLAY="$HOST_RT/${WAYLAND_DISPLAY:-wayland-1}" \
        HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_TARGET=1 HYPRLAND_NO_CRASHREPORTER=1 \
        setsid Hyprland --config "$CFG" >"$RT/log" 2>&1 </dev/null &
    echo $! >"$RT/pid"
    for _ in $(seq 60); do inside true 2>/dev/null && break; sleep 0.1; done
    sleep 1
    inside hyprctl output create headless TEST
    inside hyprctl eval 'hl.monitor({ output = "WAYLAND-1", disabled = true })' ;;
sh) shift; inside "$@" ;;
stop)
    [ -f "$RT/pid" ] && kill "$(cat "$RT/pid")" 2>/dev/null || true
    sleep 0.5
    # everything the test session started, recognised by its runtime dir; never anything else
    for p in /proc/[0-9]*; do
        tr '\0' '\n' <"$p/environ" 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$RT" && kill "${p#/proc/}" 2>/dev/null || true
    done 2>/dev/null
    sleep 0.5
    for m in gvfs doc; do mountpoint -q "$RT/$m" 2>/dev/null && fusermount3 -uz "$RT/$m" || true; done
    rm -rf "$RT" ;;
esac
