# Scenario: the menu bar. The real Omarchy shell's bar, in the private session, with the Glassy theme and `./extras on menubar`:
# its height, the glass (measured on a black, a white and a plasma backdrop) and the text on it. Needs the Omarchy shell (start_shell).
# The clock goes from the centre to the far right of the bar and back (read from the layout and from screenshots over a flat black backdrop).
# Screenshots: bar-clock-before.png, bar-plasma.png, bar-black.png, bar-white.png (the whole screen) and bar-off.png (after `extras off menubar`).
# shellcheck shell=bash disable=SC2329,SC2154,SC2016
# Sourced by session.sh.
failed=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; failed=1; }
check() { local what=$1; shift; if "$@"; then pass "$what"; else fail "$what"; fi; }
await() { local what=$1; for _ in $(seq 30); do eval "$2" && { pass "$what"; return 0; }; sleep 0.2; done; fail "$what"; return 1; }

BAR_H=24 # shell.bar.toml: size-horizontal at the font base of 12
bar_layer() { hc -j layers | jq -r '[.. | objects | select(.namespace? == "omarchy-bar")] | first | "\(.x) \(.y) \(.w) \(.h)"'; }
bar_look() { omarchy_state=$(n omarchy bar background); echo "$omarchy_state $(n omarchy bar position)"; }

# Backdrops: a picture of one colour, drawn on the background layer by the session's wallpaper tool; the last one is on top.
backdrop_pid=
backdrop() { # backdrop NAME COLOUR|plasma
  local file=$RT/backdrop-$1.png
  if [[ $2 == plasma ]]; then magick -seed 7 -size "${W}x${HGT}" plasma:fractal "$file"
  elif [[ $2 == checker ]]; then # 8 px squares, pure black and white
    magick \( -size 8x8 xc:black -size 8x8 xc:white +append \) \( -size 8x8 xc:white -size 8x8 xc:black +append \) -append -write mpr:t +delete \
      -size "${W}x${HGT}" tile:mpr:t "$file"
  else magick -size "${W}x${HGT}" "xc:$2" "$file"; fi
  launch env OMATOSH_WALLPAPER="$file" quickshell -p "$here/wallpaper.qml"
  local previous=$backdrop_pid
  backdrop_pid=${pids[-1]}
  [[ -z $previous ]] || kill "$previous" 2>/dev/null
  sleep 3
}
# The mean grey (0-255) of a patch of the bar with nothing on it, from a screenshot: between the workspaces and the middle, where the bar has no widget.
patch() { magick "$1" -crop 200x16+300+4 +repage -colorspace Gray -scale 1x1 -format '%[fx:int(255*r+.5)]' info:; }
# How much the bar's empty patch varies, from a screenshot: 0 is flat, a sharp black-and-white backdrop under a half-clear bar gives 40 or more.
spread() { magick "$1" -crop 200x16+300+4 +repage -colorspace Gray -format '%[fx:int(255*standard_deviation+.5)]' info:; }
# The contrast of the text of the clock over the bar (the clock is at the far right with the extra on): the extreme pixel of the
# clock's patch against the patch's median.
text_contrast() { # text_contrast SHOT dark|light
  magick "$1" -crop 130x20+$((W - 142))+2 +repage -depth 8 txt:- | python3 -I -c '
import re, sys
def lin(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
lums = []
for line in sys.stdin:
    m = re.search(r"\((\d+),(\d+),(\d+)", line)
    if m:
        r, g, b = (lin(int(x)) for x in m.groups())
        lums.append(0.2126 * r + 0.7152 * g + 0.0722 * b)
lums.sort()
bg = lums[len(lums) // 2]
text = lums[-1] if sys.argv[1] == "dark" else lums[0]
hi, lo = max(bg, text), min(bg, text)
print(f"{(hi + 0.05) / (lo + 0.05):.2f}")' "$2"
}
no_errors() { [[ -z $(hc configerrors) ]]; }
# Where the clock is in the session's layout, "section:index" and how many widgets the right section has.
clock_at() { jq -r '[.bar.layout | to_entries[] | .key as $k | .value | to_entries[] | select(.value.id == "omarchy.clock") | "\($k):\(.key)"] | first // "none"' "$H/.config/omarchy/shell.json"; }
right_len() { jq -r '.bar.layout.right | length' "$H/.config/omarchy/shell.json"; }
# How much of a region of the bar is not flat: over a black backdrop the bar is flat except for its widgets' text and icons, so a region with a widget
# in it spreads (the clock text: 11 to 65 in the two themes), an empty one does not (0). Regions: the middle of the bar, the part of it that the clock's text fills
# (the widgets of centerBegin and centerEnd, left alone, meet at the middle once the clock is gone: bar-clock-right.png), and the right end where macOS has the clock.
CENTRE=300x16+650+4 CLOCK_GAP=70x16+835+4 RIGHT_END=170x16+$((W - 190))+4
region_spread() { magick "$1" -crop "$2" +repage -colorspace Gray -format '%[fx:int(255*standard_deviation+.5)]' info:; }

# ---- 1. the theme brings the bar's tokens: the [bar] section of shell.toml is the theme's
shell_toml=$H/.local/state/omarchy/current/theme/shell.toml
check "the theme's bar section is in the generated shell.toml" \
  grep -qx 'size-horizontal  = 24' "$shell_toml"
check "the theme's bar glass is in the generated shell.toml" grep -qE '^background-alpha = 0\.(62|73)$' "$shell_toml"
check "no config errors at load" no_errors

# ---- 2. the real bar, with the menu bar extra on
start_shell || exit 1
n omarchy bar set omarchy.clock format "dddd HH:mm" >/dev/null
n omarchy bar set omarchy.clock formatAlt "d MMMM" >/dev/null # an option of the clock's own: it has to survive the moves
for id in omarchy.audio omarchy.network omarchy.bluetooth; do n omarchy bar put "$id" --section right >/dev/null; done
n omarchy bar put omarchy.menu --section left >/dev/null
n omarchy bar put omarchy.workspaces --section left >/dev/null
# widgets on both sides of the clock's box, as on a full bar: they must not move with the clock
n omarchy bar put omarchy.indicators --section centerBegin >/dev/null
n omarchy bar put omarchy.weather --section centerEnd >/dev/null
around() { jq -c '[.bar.layout.left, .bar.layout.centerBegin, .bar.layout.centerEnd, (.bar.layout.right | map(select(.id != "omarchy.clock")))]' "$H/.config/omarchy/shell.json"; }
around_before=$(around)
echo "before: $(bar_look), clock at $(clock_at), right section of $(right_len)"
check "before: the clock is in the centre" [ "$(clock_at)" = "center:0" ]
backdrop black black
shot bar-clock-before
echo "before: centre spread $(region_spread "$out/bar-clock-before.png" "$CENTRE"), right end $(region_spread "$out/bar-clock-before.png" "$RIGHT_END")"
check "before: the clock text is in the middle of the bar" [ "$(region_spread "$out/bar-clock-before.png" "$CENTRE")" -ge 8 ]
backdrop plasma plasma
n "$root/extras" on menubar >"$out/extras-on.txt" 2>&1; cat "$out/extras-on.txt"
check "the bar is opaque (the theme's own glass), on top" [ "$(bar_look)" = "opaque top" ]
check "the clock reads like Tue 23 Dec 14:05" [ "$(n omarchy bar get omarchy.clock format)" = "ddd d MMM HH:mm" ]
check "no other widget moved" [ "$(around)" = "$around_before" ]
check "the clock is at the far right, with its own options" [ "$(clock_at)" = "right:$(($(right_len) - 1))" ] &&
  [ "$(n omarchy bar get omarchy.clock formatAlt)" = "d MMMM" ]
sleep 3
shot bar-clock-right
echo "after on: clock gap spread $(region_spread "$out/bar-clock-right.png" "$CLOCK_GAP"), centre spread $(region_spread "$out/bar-clock-right.png" "$CENTRE"), right end $(region_spread "$out/bar-clock-right.png" "$RIGHT_END")"
check "the clock's old place in the middle of the bar is empty" [ "$(region_spread "$out/bar-clock-right.png" "$CLOCK_GAP")" -lt 4 ]
check "the other widgets stay in the middle, now side by side" [ "$(region_spread "$out/bar-clock-right.png" "$CENTRE")" -ge 8 ]
check "the clock text is at the right end of the bar" [ "$(region_spread "$out/bar-clock-right.png" "$RIGHT_END")" -ge 8 ]
read -r bx by bw bh <<<"$(bar_layer)"
echo "bar layer: x=$bx y=$by w=$bw h=$bh"
check "the bar is $BAR_H px high" [ "$bh" = "$BAR_H" ]
check "the bar spans the screen" [ "$bx" = 0 ] && [ "$bw" = "$W" ]
shot bar-plasma
check "no config errors with the bar" no_errors

if [[ $theme == glassy ]]; then low=70 high=120 mode=dark; else low=165 high=215 mode=light; fi

# ---- 3. the glass: the bar shows the backdrop through itself, blurred, tinted by the theme, and the text keeps 4.5:1
for shade in black white; do
  backdrop "$shade" "$shade"
  shot "bar-$shade"
  grey=$(patch "$out/bar-$shade.png")
  c=$(text_contrast "$out/bar-$shade.png" "$mode")
  echo "$theme over $shade: bar grey $grey, clock text contrast $c"
  if [[ $mode == dark && $shade == white ]] || [[ $mode == light && $shade == black ]]; then
    # the hard case: the backdrop is the opposite of the theme's. The bar is a tint, not the backdrop and not solid
    check "$shade backdrop: the bar is the theme's tint ($grey between $low and $high)" [ "$grey" -ge "$low" ] && [ "$grey" -le "$high" ]
  fi
  check "$shade backdrop: the clock text is at least 4.5:1 ($c)" awk -v c="$c" 'BEGIN { exit !(c >= 4.5) }'
done
# Hyprland blurs behind the bar (the theme's layer rule): a backdrop of small black and white squares comes through smooth
backdrop checker checker
shot bar-checker
spread=$(spread "$out/bar-checker.png")
echo "$theme over small squares: spread $spread"
check "the backdrop is blurred behind the bar (spread $spread, under 8)" [ "$spread" -lt 8 ]
backdrop plasma plasma

# ---- 4. off puts the bar back (the session's own bar was glassy, at the top)
n "$root/extras" off menubar >"$out/extras-off.txt" 2>&1; cat "$out/extras-off.txt"
await "off: the bar is as it was" '[ "$(bar_look)" = "glassy top" ]'
check "off: the clock is as it was" [ "$(n omarchy bar get omarchy.clock format)" = "dddd HH:mm" ]
check "off: no other widget moved" [ "$(around)" = "$around_before" ]
check "off: the clock is back in the centre, with its own options" [ "$(clock_at)" = "center:0" ] && [ "$(n omarchy bar get omarchy.clock formatAlt)" = "d MMMM" ]
backdrop black black
sleep 2
shot bar-off
check "off: the clock text is in the middle of the bar again" [ "$(region_spread "$out/bar-off.png" "$CENTRE")" -ge 8 ]
check "no config errors at the end" no_errors
echo "guard log: $(head -3 "$RT/guard.log" 2>/dev/null)"
exit "$failed"
