# Scenario: what Glassy does and what it must not break. Prints PASS/FAIL lines; fails if any FAIL.
#   options, blur and the toggles; real pointer clicks on the titlebar; then the theme taken away.
# shellcheck shell=bash disable=SC2329
# Sourced by session.sh.
failed=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; failed=1; }
check() { local what=$1; shift; if "$@"; then pass "$what"; else fail "$what"; fi; }

opt() { hc -j getoption "$1" | jq -r '. as $o | ["int","float","str","bool"] | map(select($o[.] != null)) | first as $k | $o[$k] | tostring'; }
no_errors() { [[ -z $(hc configerrors) ]]; }
reload() { hc reload >/dev/null; sleep 2; }
client() { hc -j clients | jq -r --arg a "$1" '.[] | select(.address == $a) | '"$2"; }
toggles=$H/.local/state/omarchy/toggles/hypr
glassy_toggle() { cp "$OMARCHY/default/hypr/toggles/$1.lua" "$toggles/"; }

# ---- 1. load and reload
check "no config errors at load" no_errors
reload
check "no config errors after hyprctl reload" no_errors
check "buttons on the left" [ "$(opt plugin:hyprbars:bar_buttons_alignment)" = left ]
check "bar height 32" [ "$(opt plugin:hyprbars:bar_height)" = 32 ]
check "blur size is Glassy's (10)" [ "$(opt decoration:blur:size)" = 10 ]

# ---- 2. blur survives the bar-glassy toggle, and still goes off with no-animations
glassy_toggle bar-glassy
reload
check "bar-glassy toggle present: no config errors" no_errors
check "bar-glassy toggle present: blur size still Glassy's" [ "$(opt decoration:blur:size)" = 10 ]
check "bar-glassy toggle present: blur passes still Glassy's" [ "$(opt decoration:blur:passes)" = 3 ]
check "bar-glassy toggle present: blur on" [ "$(opt decoration:blur:enabled)" = true ]
glassy_toggle no-animations
reload
check "no-animations toggle: blur off" [ "$(opt decoration:blur:enabled)" = false ]
check "no-animations toggle: no config errors" no_errors
rm "$toggles/no-animations.lua"
reload
check "no-animations removed: blur on again" [ "$(opt decoration:blur:enabled)" = true ]

# ---- 3. real pointer clicks
launch foot -T "Click me" sh -c 'exec sleep 600'
sleep 3
addr=$(hc -j clients | jq -r '.[] | select(.class == "foot") | .address' | head -1)
check "a foot window opened" [ -n "$addr" ]
bar_y() { echo $(($(client "$addr" '.at[1]') - 16)); }
bar_x() { echo $(($(client "$addr" '.at[0]') + $1)); }
fs() { client "$addr" .fullscreen; }

# the buttons are 13 px, 8 apart, 14 from the edge: centres at 20, 41, 62 from the window's left
vp click "$(bar_x 62)" "$(bar_y)" "$W" "$HGT"; sleep 1
check "maximize button maximizes" [ "$(fs)" = 1 ]
vp click "$(bar_x 62)" "$(bar_y)" "$W" "$HGT"; sleep 1
check "maximize button toggles back" [ "$(fs)" = 0 ]

mid=$(($(client "$addr" '.size[0]') - 120))
vp dblclick "$(bar_x "$mid")" "$(bar_y)" "$W" "$HGT"; sleep 1
check "double click on the bar maximizes" [ "$(fs)" = 1 ]
vp dblclick "$(bar_x "$mid")" "$(bar_y)" "$W" "$HGT"; sleep 1
check "double click on the bar restores" [ "$(fs)" = 0 ]

x0=$(client "$addr" '.at[0]'); y0=$(client "$addr" '.at[1]')
vp dragto "$(bar_x "$mid")" "$(bar_y)" "$W" "$HGT" $(($(bar_x "$mid") + 200)) $(($(bar_y) + 120)) 500 100; sleep 1
dx=$(($(client "$addr" '.at[0]') - x0)); dy=$(($(client "$addr" '.at[1]') - y0))
check "dragging the bar moves the window right (moved $dx, wanted about 200)" [ "$dx" -gt 150 ]
check "dragging the bar moves the window down (moved $dy, wanted about 120)" [ "$dy" -gt 80 ]

# minimize runs Omarchy's own script, which asks omarchy-dock whether a dock exists to bring the window back:
# there is no dock here, so a stub says yes. What is tested is that the click reaches the script and the window moves away.
printf '#!/bin/sh\necho on\n' >"$RT/omarchy-dock"; chmod +x "$RT/omarchy-dock"
vp click "$(bar_x 41)" "$(bar_y)" "$W" "$HGT"; sleep 2
check "minimize button sends the window to special:minimized" [ "$(client "$addr" .workspace.name)" = "special:minimized" ]

launch foot -T "Close me" sh -c 'exec sleep 600'
sleep 3
addr=$(hc -j clients | jq -r '.[] | select(.title == "Close me") | .address' | head -1)
before=$(hc -j clients | jq length)
vp click "$(bar_x 20)" "$(bar_y)" "$W" "$HGT"; sleep 2
check "close button closes the window" [ "$(hc -j clients | jq length)" = $((before - 1)) ]

# ---- 4. the theme taken away: Omarchy's own titlebars come back
launch foot -T "Stock bar" sh -c 'exec sleep 600'
sleep 3
shot with-glassy
rm -f "$H/.local/state/omarchy/current/theme/hyprland.lua" "$H/.local/state/omarchy/current/theme/glassy.lua"
reload
check "theme file removed: no config errors" no_errors
check "theme file removed: buttons on the right again" [ "$(opt plugin:hyprbars:bar_buttons_alignment)" = right ]
check "theme file removed: stock bar height 30" [ "$(opt plugin:hyprbars:bar_height)" = 30 ]
shot stock-after-removal
use_theme tokyo-night
check "stock theme applied: no config errors" no_errors
check "stock theme applied: stock bar height 30" [ "$(opt plugin:hyprbars:bar_height)" = 30 ]

echo "config errors at the end: [$(hc configerrors)]"
exit "$failed"
