#!/usr/bin/env bash
# mac-motion: kurar / geri alır.
#   ./install.sh            kur (açık oturuma dokunmaz, bir sonraki girişte başlar)
#   ./install.sh kaldir     önceki haline döndür
#   ./install.sh durum      ne kurulu, eklenti açık mı
#   ./install.sh ac         çökmeden sonra kapanan eklentiye yeniden izin ver
# ~/.local/opt/orchard, host.lua, GNOME ayarları ve paketler değişmez. Değişen iki şey var, ikisi de
# yedeklenir: ~/.local/share/rice/orchard.rice ve ~/.local/bin/orchard bağlantısı.
set -euo pipefail
HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
OPT="$HOME/.local/opt/mac-motion"; OLD="$HOME/.local/opt/orchard"
RICE="${XDG_DATA_HOME:-$HOME/.local/share}/rice/orchard.rice"; LINK="$HOME/.local/bin/orchard"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/mac-motion"; BACK="$STATE/yedek"
die() { echo "HATA: $*" >&2; exit 1; }
hash_of() { Hyprland --version 2>/dev/null | sed -nE 's/^Hyprland ([0-9][^ ]*) .*/\1/p' | head -1; }
swap_in() { # FILE: rename over, so nobody ever sees half a file
    mv -f "$1.mm-new" "$1"; }

case "${1:-kur}" in
kur)
    [ -d "$HERE/orchard/shell" ] || die "kur, proje klasöründen çalıştırılır."
    [ -f "$RICE" ] && [ -d "$OLD" ] || die "önce orchard kurulu olmalı."
    ver="$(hash_of)"; [ -n "$ver" ] || die "Hyprland sürümü okunamadı."
    mkdir -p "$STATE" "$BACK"
    echo "Eklenti derleniyor (Hyprland $ver)…"
    P="$HERE/orchard/plugins/mac-motion"
    if make -s -C "$P" mac-motion.so 2>"$STATE/derleme.log"; then built=1; else
        built=; echo "Eklenti derlenemedi ($STATE/derleme.log). Onsuz kuruluyor, animasyonların kalanı çalışır." >&2; fi

    rm -rf "$OPT.new"; mkdir -p "$OPT.new"
    tar -C "$HERE/orchard" --exclude=.git --exclude='*.so' --exclude='*.so.new' -cf - . | tar -C "$OPT.new" -xf -
    cp "$HERE/install.sh" "$OPT.new/mac-motion.sh"
    # nothing broken changes places with something that works
    for f in "$OPT.new"/bin/*; do case "$(head -n1 "$f")" in
        *bash*|*/sh*) bash -n "$f" || die "$(basename "$f") bozuk, kurulmadı." ;;
        *python*) python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$f" || die "$(basename "$f") bozuk, kurulmadı." ;;
    esac; done
    if command -v luac >/dev/null; then for f in "$OPT.new"/hypr/*.lua; do luac -p "$f" || die "$(basename "$f") bozuk, kurulmadı."; done; fi
    python3 -m json.tool "$OPT.new/motion.json" >/dev/null || die "motion.json bozuk, kurulmadı."
    if [ -n "$built" ]; then
        install -m755 "$P/mac-motion.so" "$OPT.new/plugins/mac-motion/mac-motion.so"
        echo "$ver" >"$OPT.new/plugins/mac-motion/built-for"
    fi
    # the session this runs in keeps what it has. Without the plugin: it starts with the next login.
    # With it: the loaded one stays (leaving it out of the config would unload it under the windows)
    if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
        if hyprctl plugin list 2>/dev/null | grep -q '^Plugin mac-motion '; then rm -f "$STATE/skip-session"
        else echo "$HYPRLAND_INSTANCE_SIGNATURE" >"$STATE/skip-session"; fi
    fi
    rm -f "$STATE/off"

    # a library in use must never be written to: whole folders change places
    # (in one step where mv can: the open session watches these files)
    rm -rf "$OPT.old"
    if [ -e "$OPT" ] && mv --exchange -T "$OPT.new" "$OPT" 2>/dev/null; then mv "$OPT.new" "$OPT.old"
    else [ ! -e "$OPT" ] || mv "$OPT" "$OPT.old"; mv "$OPT.new" "$OPT"; fi
    rm -rf "$OPT.old"

    grep -q "$OPT/" "$RICE" || cp -p "$RICE" "$BACK/orchard.rice"
    sed "s|=$OLD/|=$OPT/|" "$RICE" >"$RICE.mm-new"; swap_in "$RICE"
    now="$(readlink "$LINK" 2>/dev/null || true)"
    [ "$now" = "$OPT/bin/orchard" ] || printf '%s\n' "$now" >"$BACK/link"
    ln -sfn "$OPT/bin/orchard" "$LINK.mm-new"; mv -Tf "$LINK.mm-new" "$LINK"
    echo "Kuruldu. Oturumu kapatıp açınca başlar. Geri almak için: bash $OPT/mac-motion.sh kaldir" ;;
kaldir)
    [ -f "$BACK/orchard.rice" ] || [ -f "$BACK/link" ] || die "yedek bulunamadı ($BACK), hiçbir şey değiştirilmedi."
    if [ -f "$BACK/orchard.rice" ] && [ -f "$RICE" ]; then cp -p "$BACK/orchard.rice" "$RICE.mm-new"; swap_in "$RICE"; fi
    if [ "$(readlink "$LINK" 2>/dev/null || true)" = "$OPT/bin/orchard" ]; then
        was="$(cat "$BACK/link" 2>/dev/null || true)"; [ -n "$was" ] || was="$OLD/bin/orchard"
        ln -sfn "$was" "$LINK.mm-new"; mv -Tf "$LINK.mm-new" "$LINK"
    fi
    # an open session may still be running from there: it keeps its files until it ends
    if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && pgrep -f "quickshell -p $OPT/shell" >/dev/null; then
        hyprctl reload >/dev/null 2>&1 || true
        systemctl --user restart orchard-shell.service || true
    fi
    # orchard linked some of its own files (kitty colours, fonts, themes) from where it ran
    find "$HOME/.config" "$HOME/.local/state" "$HOME/.local/share" "$HOME/.local/bin" -maxdepth 5 -type l -lname "$OPT/*" 2>/dev/null |
        while IFS= read -r l; do ln -sfn "$OLD/$(readlink "$l" | cut -c$((${#OPT} + 2))-)" "$l"; done
    rm -rf "$OPT" "$STATE"
    echo "Kaldırıldı, önceki kurulum geri geldi." ;;
durum)
    [ -d "$OPT" ] && echo "kurulu: $OPT" || { echo "kurulu değil"; exit 0; }
    f="$OPT/plugins/mac-motion/built-for"
    if [ ! -f "$f" ]; then echo "eklenti: derlenmemiş"
    elif [ "$(cat "$f")" != "$(hash_of)" ]; then echo "eklenti: Hyprland $(cat "$f") için derlenmiş, şimdiki $(hash_of). Yeniden kur: bash $HERE/install.sh"
    elif [ -f "$STATE/off" ]; then echo "eklenti: çökmeden sonra kapatıldı ($(cat "$STATE/off"))"
    elif [ "$(cat "$STATE/skip-session" 2>/dev/null)" = "${HYPRLAND_INSTANCE_SIGNATURE:-yok}" ]; then echo "eklenti: bir sonraki girişte başlar"
    else echo "eklenti: $(hyprctl macmotion ping 2>/dev/null || echo yüklü değil)"; fi ;;
ac) rm -f "$STATE/off"; echo "Tamam, bir sonraki girişte (ya da hyprctl reload ile) yüklenir." ;;
*) sed -n '2,8p' "${BASH_SOURCE[0]}"; exit 1 ;;
esac
