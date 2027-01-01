#!/usr/bin/env bash
# appearance.sh: Light / Dark must look the same right after the switch and after a config reload
# (borders, title bars, glass). In the rehearsal session: tests/rehearse.sh first.
cd "$(dirname "$0")/.."; R="timeout 15 tests/nested/run.sh sh"; bad=0
$R true || exit 1
colours() { for o in general:col.active_border general:col.inactive_border plugin:hyprbars:bar_color plugin:hyprbars:col.text \
    plugin:hyprbars:inactive_button_color plugin:hyprglass:default_theme; do echo "$o $($R hyprctl getoption $o | head -1)"; done; }
last=""
for m in light dark light dark; do
    $R orchard appearance $m 2>/dev/null; sleep 0.5; a="$(colours)"
    $R hyprctl reload >/dev/null; sleep 1; b="$(colours)"
    if [ "$a" != "$b" ]; then echo "FAIL $m: a reload changes the colours"; diff <(echo "$a") <(echo "$b"); bad=1
    elif [ "$a" = "$last" ]; then echo "FAIL $m: nothing changed"; bad=1
    elif [ "$(wc -l <<<"$a")" != 6 ] || grep -qi 'no such' <<<"$a"; then echo "FAIL $m: option missing"; echo "$a"; bad=1
    else echo "ok $m"; fi
    last="$a"
done
e="$($R hyprctl configerrors | tr -d '[:space:]')"; [ -z "$e" ] || { echo "config errors: $e"; bad=1; }
exit $bad
