#!/usr/bin/env bash
# firefox.sh: Firefox opens at a usable size, keeps the one it was given, and its pop-ups stay small.
# In the rehearsal session (tests/rehearse.sh first), with an empty profile of its own; about 35 s.
cd "$(dirname "$0")/.."; R="timeout 10 tests/nested/run.sh sh"; bad=0
$R true || exit 1
S="$PWD/build/home/.local/state/orchard/firefox-size"; P="$(mktemp -d "$PWD/build/ffprof.XXXX")"; rm -f "$S"
trap '[ ! -d "$P" ] || rm -r "$P"' EXIT
cat >"$P/user.js" <<'J'
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("termsofuse.bypassNotification", true);
user_pref("dom.disable_open_during_load", false);
J
# what Firefox itself writes after its first run on Hyprland
echo '{"chrome://browser/content/browser.xhtml":{"main-window":{"screenX":"0","screenY":"0","width":"380","height":"380","sizemode":"maximized"}}}' >"$P/xulstore.json"
echo '<script>onload=()=>window.open("about:blank","p","width=520,height=420")</script>' >"$P/popup.html"
ff() { (timeout 25 tests/nested/run.sh sh firefox --no-remote --name firefoxtest --profile "$P" "$1" >/dev/null 2>&1 &)
    for _ in $(seq 80); do a="$(addr)"; [ -n "$a" ] && break; sleep .1; done; sleep "${2:-1}"; }
list() { $R hyprctl clients -j | jq -r '.[]|select(.class=="firefoxtest")|"\(.address) \(.size[0]) \(.size[1])"'; }
addr() { list | head -1 | cut -d' ' -f1; }
size() { list | head -1 | cut -d' ' -f2-; }
shut() { for w in $(list | cut -d' ' -f1); do $R hyprctl dispatch "hl.dsp.window.close({ window = 'address:$w' })" >/dev/null; done
    for _ in $(seq 50); do [ -z "$(list)" ] && break; sleep .1; done; sleep 1.5; }
say() { if [ "$2" = "$3" ]; then echo "ok   $1: $2"; else echo "FAIL $1: $2, expected $3"; bad=1; fi; }
ff about:blank; s="$(size)"; w="${s% *}"; h="${s#* }"
if [ "${w:-0}" -ge 1000 ] && [ "${h:-0}" -ge 600 ]; then echo "ok   first time: $s"; else echo "FAIL first time: $s"; bad=1; fi
$R hyprctl dispatch "hl.dsp.window.resize({ x = 1040, y = 610, window = 'address:$a' })" >/dev/null; sleep .8; shut
ff about:blank; say "opens as it was left" "$(size)" "1040 610"
$R hyprctl dispatch "hl.dsp.window.fullscreen({ mode = 'maximized', window = 'address:$a' })" >/dev/null; sleep .8
[ "$(size)" != "1040 610" ] && echo "ok   zoomed: $(size)" || { echo "FAIL did not zoom"; bad=1; }; shut
ff "file://$P/popup.html" 3; say "after closing it zoomed" "$(list | sort -k2n | tail -1 | cut -d' ' -f2-)" "1040 610"
n="$(list | wc -l)"; p="$(list | sort -k2n | head -1 | cut -d' ' -f2-)"; say "windows with the pop-up" "$n" 2
say "the pop-up" "$p" "560 640"
shut; say "remembered" "$(cat "$S")" "1040 610"; exit $bad
