# Scenario: a terminal, a files window and Ghostty, first side by side over the test backdrop, then
# overlapping with one unfocused. Screenshots: apart.png and overlap.png.
# shellcheck shell=bash
# Sourced by session.sh.
place() { # place CLASS X Y W H
  hc dispatch "hl.dsp.window.resize({ x = $4, y = $5, relative = false, window = \"class:$1\" })" >/dev/null
  hc dispatch "hl.dsp.window.move({ x = $2, y = $3, relative = false, window = \"class:$1\" })" >/dev/null
}
focus() { hc dispatch "hl.dsp.focus({ window = \"class:$1\" })" >/dev/null; }

launch foot -T "Foot" sh -c 'ls --color=always /usr/share/omarchy | head -12; echo; for i in 1 2 3 4 5 6; do printf "\033[3%dmcolour %d\033[0m  " $i $i; done; echo; exec sleep 600'
sleep 3
launch folio
sleep 4
have_ghostty=
if command -v ghostty >/dev/null; then
  launch ghostty --gtk-single-instance=false -e sh -c 'echo "Ghostty on glass"; ls --color=always /usr/share/omarchy; exec sleep 600'
  have_ghostty=1
  sleep 5
fi

place foot 40 60 560 440
place folio 640 60 920 560
[[ -z $have_ghostty ]] || place "GTK Application" 160 560 760 360
focus folio
sleep 1
shot apart

place foot 120 130 700 460
place folio 340 220 900 560
[[ -z $have_ghostty ]] || place "GTK Application" 760 90 760 420
focus foot
sleep 1
shot overlap

# the pointer over the buttons of the focused window shows their symbols
read -r bx by < <(hc -j clients | jq -r '.[] | select(.class == "foot" and .focusHistoryID == 0) | "\(.at[0] + 41) \(.at[1] - 16)"')
vp move "$bx" "$by" "$W" "$HGT"
sleep 1
shot hover

hc clients | grep -E "class:|floating:|at:" | paste - - - | head
echo "config errors: $(hc configerrors)"

# Text on the brightest and the darkest parts of the test backdrop: two terminals low on the screen, away from the others.
hc dispatch 'hl.dsp.window.close({ window = "class:folio" })' >/dev/null
launch foot -T "Left" sh -c 'ls --color=always -R /usr/share/omarchy/default | head -40; exec sleep 600'
launch foot -T "Right" sh -c 'ls --color=always -R /usr/share/omarchy/default | head -40; exec sleep 600'
sleep 4
for title in Left Right; do
  addr=$(hc -j clients | jq -r --arg t "$title" '.[] | select(.title == $t) | .address')
  x=30; [[ $title == Right ]] && x=830
  hc dispatch "hl.dsp.window.resize({ x = 740, y = 380, relative = false, window = \"address:$addr\" })" >/dev/null
  hc dispatch "hl.dsp.window.move({ x = $x, y = 580, relative = false, window = \"address:$addr\" })" >/dev/null
done
sleep 1
shot text
