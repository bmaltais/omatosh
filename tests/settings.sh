# Scenario: the settings panel and what the settings do. Needs the Omarchy shell (start_shell).
# Real pointer and keyboard events into the panel, then Hyprland's own values and the settings file read back.
# shellcheck shell=bash disable=SC2329,SC2154,SC2016
# Sourced by session.sh.
failed=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; failed=1; }
check() { local what=$1; shift; if "$@"; then pass "$what"; else fail "$what"; fi; }

ID=io.github.bmaltais.glassy
conf=$H/.config/omatosh/glassy.conf
opt() { hc -j getoption "$1" | jq -r '. as $o | ["int","float","str","bool","vec2"] | map(select($o[.] != null)) | first as $k | $o[$k] | tostring'; }
no_errors() { [[ -z $(hc configerrors) ]]; }
reload() { hc reload >/dev/null; sleep 1; }
# check WHAT CONDITION: CONDITION (shell text, evaluated again each time) becomes true within about 6 seconds
await() { local what=$1; for _ in $(seq 30); do eval "$2" && { pass "$what"; return 0; }; sleep 0.2; done; fail "$what"; return 1; }
setting() { grep -E "^$1 = " "$conf" 2>/dev/null | head -1 | sed 's/.*= //'; }
gs() { n "$H/.config/omarchy/plugins/$ID/glassy-settings" "$@"; }
# every value the six settings move, as one line
look() {
  echo "rounding=$(opt decoration:rounding) range=$(opt decoration:shadow:range) offset=$(opt decoration:shadow:offset)" \
    "blur=$(opt decoration:blur:size)/$(opt decoration:blur:enabled) shadow=$(opt decoration:shadow:enabled)" \
    "align=$(opt plugin:hyprbars:bar_buttons_alignment) bar=$(opt plugin:hyprbars:bar_color) bar_blur=$(opt plugin:hyprbars:bar_blur)"
}
# a point on a slider of the open panel (1600x1000 session, panel under the bar's right edge): where the track is for a value
slider_x() { awk -v v="$1" -v m="${2:-100}" 'BEGIN { printf "%d", 1285 + 278 * v / m }'; }
Y_CORNERS=202 Y_SHADOW=259 Y_GLASS=316 Y_BLUR=373
drag_to() { vp dragto "$(slider_x "$2" "${3:-100}")" "$1" "$W" "$HGT" "$(slider_x "$4" "${3:-100}")" "$1" 500 100; sleep 0.6; }

# ---- 1. the look with no file is the look as designed
check "no config errors at load" no_errors
designed=$(look)
designed_bar=${designed#* bar=}; designed_bar=${designed_bar%% *}
echo "designed: $designed"
check "designed: corners 18, shadow range 60 offset 18, blur size 10, buttons left" \
  [ "${designed%% bar=*}" = "rounding=18 range=60 offset=[0,18] blur=10/true shadow=true align=left" ]
check "no settings file yet" [ ! -e "$conf" ]

# ---- 2. the plugin goes on with the command install.sh prints, and the panel opens
start_shell || exit 1
n omarchy plugin enable "$ID" --section right >/dev/null; sleep 3
check "plugin enabled by the printed command" [ "$(n omarchy-shell shell listPlugins | jq -r --arg id "$ID" '.[] | select(.id == $id) | .enabled')" = true ]
n omarchy-shell "$ID" toggle >/dev/null; sleep 2
shot panel-open

# ---- 3. the keyboard: j wakes the cursor, j moves to Corners, l raises it
key j; key j; key l; key l; key l
await "keyboard: Corners +3 in the file" '[ "$(setting corners)" = 21 ]'
await "keyboard: Corners live in Hyprland" '[ "$(opt decoration:rounding)" = 21 ]'
key j; key h; key h
await "keyboard: Shadow -10 in the file" '[ "$(setting shadow)" = 40 ]'
await "keyboard: Shadow live (range 48)" '[ "$(opt decoration:shadow:range)" = 48 ]'
shot panel-keyboard

# ---- 4. the pointer: drag each slider
drag_to $Y_CORNERS 18 28 10; check "drag Corners to about 10 ($(setting corners))" [ "$(setting corners)" -ge 8 ] && [ "$(setting corners)" -le 12 ]
check "Corners live ($(opt decoration:rounding))" [ "$(opt decoration:rounding)" = "$(setting corners)" ]
drag_to $Y_SHADOW 40 100 90; s=$(setting shadow); check "drag Shadow to about 90 ($s)" [ "$s" -ge 86 ] && [ "$s" -le 94 ]
check "Shadow live (range $(opt decoration:shadow:range))" [ "$(opt decoration:shadow:range)" = "$(awk -v s="$s" 'BEGIN { r = int(60 * s / 50 + 0.5); print (r > 100 ? 100 : r) }')" ]
drag_to $Y_BLUR 50 100 100; check "drag Blur to 100 ($(setting blur))" [ "$(setting blur)" = 100 ]
check "Blur live (size $(opt decoration:blur:size))" [ "$(opt decoration:blur:size)" = 20 ]
drag_to $Y_GLASS 50 100 0; check "drag Glass to 0 ($(setting glass))" [ "$(setting glass)" = 0 ]
check "Glass live: titlebars solid ($(opt plugin:hyprbars:bar_color))" [ "$(opt plugin:hyprbars:bar_color)" != "$designed_bar" ]
drag_to $Y_BLUR 100 100 0; check "drag Blur to 0 ($(setting blur))" [ "$(setting blur)" = 0 ]
check "Blur 0: blur off" [ "$(opt decoration:blur:enabled)" = false ]
shot panel-dragged

# ---- 5. window buttons and appearance, by the pointer
vp click 1359 435 "$W" "$HGT"
await "Buttons: Right in the file" '[ "$(setting buttons)" = right ]'
await "Buttons: moved live" '[ "$(opt plugin:hyprbars:bar_buttons_alignment)" = right ]'
launch foot -T "Buttons" sh -c 'exec sleep 600'; sleep 2
shot buttons-right
# the other appearance: Light chip when Glassy is on, Dark chip when Glassy Light is
if [ "$theme" = glassy ]; then other=glassy-light x_chip=1359; else other=glassy x_chip=1302; fi
vp click "$x_chip" 141 "$W" "$HGT"
await "Appearance: switches the theme to $other" '[ "$(cat "$H/.local/state/omarchy/current/theme.name")" = "$other" ]'
check "settings survive the switch (file untouched: glass $(setting glass))" [ "$(setting glass)" = 0 ]
reload
check "settings survive a Hyprland reload and the new theme: glass still solid" [ "$(opt plugin:hyprbars:bar_color)" != "$designed_bar" ]
check "reload: buttons still right" [ "$(opt plugin:hyprbars:bar_buttons_alignment)" = right ]
check "reload: no config errors" no_errors
shot after-light

# ---- 6. reset
vp click 1565 65 "$W" "$HGT"
await "Reset: the file is the designed values" '[ "$(grep -cE "^(corners = 18|shadow = 50|glass = 50|blur = 50|buttons = left)$" "$conf")" = 5 ]'
sleep 0.5
use_theme "$theme"
n omarchy-shell "$ID" close >/dev/null
await "Reset: exactly today's values" '[ "$(look)" = "$designed" ]'
reload
check "Reset, after a reload: still today's values" [ "$(look)" = "$designed" ]

# ---- 7. settings survive: theme away and back, reinstall
gs set corners 9 shadow 80 glass 70 blur 30 buttons right
sleep 1
changed=$(look)
use_theme tokyo-night
use_theme "$theme"
check "theme away and back keeps the settings" [ "$(look)" = "$changed" ]
env -i "${base_env[@]}" "$root/install.sh" >"$out/reinstall.log" 2>&1
check "reinstall keeps glassy.conf" [ "$(setting corners)" = 9 ] && [ "$(setting buttons)" = right ]
check "reinstall: terminal files in place" [ -f "$H/.config/omatosh/foot-glassy.ini" ] && [ -f "$H/.config/omatosh/ghostty-glassy-light.conf" ]
reload
check "reinstall and reload: same look" [ "$(look)" = "$changed" ]

# ---- 8. a settings file that is broken, missing or unreadable is today's look, with no config error
printf 'corners = banana\nshadow = 500\nglass 50\n\0\0\nblur = -3\nbuttons = up\n=\n# comment\ncorners=18 # trailing\n' >"$conf"
reload
check "garbage file: no config error" no_errors
check "garbage file: today's look" [ "$(look)" = "$designed" ]
rm -f "$conf"; reload
check "missing file: no config error" no_errors
check "missing file: today's look" [ "$(look)" = "$designed" ]
echo "corners = 5" >"$conf"; chmod 000 "$conf"; reload
check "unreadable file: no config error" no_errors
check "unreadable file: today's look" [ "$(look)" = "$designed" ]
chmod 644 "$conf"
printf 'corners = 5\nshadow = abc\n' >"$conf"; reload
check "partly good file: the good key counts, the bad one is the default" [ "$(opt decoration:rounding)" = 5 ] && [ "$(opt decoration:shadow:range)" = 60 ]
check "partly good file: no config error" no_errors

# ---- 9. no-animations still turns blur off, and a setting never turns it back on
rm -f "$conf"
cp "$OMARCHY/default/hypr/toggles/no-animations.lua" "$H/.local/state/omarchy/toggles/hypr/"
reload
check "no-animations: blur off" [ "$(opt decoration:blur:enabled)" = false ]
gs set blur 70
sleep 1
check "no-animations: a setting does not turn blur on" [ "$(opt decoration:blur:enabled)" = false ]
rm -f "$H/.local/state/omarchy/toggles/hypr/no-animations.lua"
gs reset; reload

echo "guard log: $(cat "$RT/guard.log" 2>/dev/null | head -3)"
echo "config errors at the end: [$(hc configerrors)]"
exit "$failed"
