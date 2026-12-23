# Scenario: foot and Ghostty with the same settings look the same, at several Glass values.
# Each one opens alone in the same place over the test backdrop, so the same backdrop is under both, and a
# patch of empty terminal is compared. Screenshots: foot-GLASS.png and ghostty-GLASS.png.
# shellcheck shell=bash disable=SC2329,SC2154
# Sourced by session.sh.
failed=0
gs() { n "$H/.config/omarchy/plugins/io.github.bmaltais.glassy/glassy-settings" "$@"; }
place() {
  hc dispatch "hl.dsp.window.resize({ x = 700, y = 420, relative = false, window = \"title:$1\" })" >/dev/null
  hc dispatch "hl.dsp.window.move({ x = 400, y = 300, relative = false, window = \"title:$1\" })" >/dev/null
}
# the patch: 40 x 40 pixels near the window's bottom right, no text
mean() { magick "$1" -crop 40x40+980+660 +repage -scale 1x1 -format '%[fx:int(255*r+.5)] %[fx:int(255*g+.5)] %[fx:int(255*b+.5)]' info:; }
waitwin() { for _ in $(seq 60); do sleep 0.5; hc -j clients | jq -e --arg t "$1" '.[] | select(.title == $t)' >/dev/null && break; done; sleep 2; }
command -v ghostty >/dev/null || { echo "skip: no ghostty"; exit 0; }

for g in ${GLASS_LIST:-0 50 100}; do
  gs set glass "$g" >/dev/null
  launch foot -T FootT sh -c 'exec sleep 600'; waitwin FootT; place FootT; sleep 2
  shot "foot-$g"; hc dispatch 'hl.dsp.window.close({ window = "title:FootT" })' >/dev/null; sleep 1
  launch ghostty --gtk-single-instance=false --title=GhosT -e sh -c 'exec sleep 600'; waitwin GhosT; place GhosT; sleep 2
  shot "ghostty-$g"; hc dispatch 'hl.dsp.window.close({ window = "title:GhosT" })' >/dev/null; sleep 1
  read -r fr fg fb <<<"$(mean "$out/foot-$g.png")"
  read -r gr gg gb <<<"$(mean "$out/ghostty-$g.png")"
  worst=$(printf '%s\n' $((fr - gr)) $((fg - gg)) $((fb - gb)) | tr -d - | sort -n | tail -1)
  if ((worst <= 5)); then echo "PASS: glass $g: foot $fr,$fg,$fb and Ghostty $gr,$gg,$gb differ by at most $worst"
  else echo "FAIL: glass $g: foot $fr,$fg,$fb and Ghostty $gr,$gg,$gb differ by $worst"; failed=1; fi
done

# A Ghostty that is already open follows the setting: opened solid, it ends up as one opened at 100.
gs set glass 0 >/dev/null
launch ghostty --gtk-single-instance=false --title=GhosT -e sh -c 'exec sleep 600'; waitwin GhosT; place GhosT; sleep 2
shot ghostty-live-before
gs set glass 100 >/dev/null; sleep 2
shot ghostty-live-after
before=$(mean "$out/ghostty-live-before.png") after=$(mean "$out/ghostty-live-after.png") fresh=$(mean "$out/ghostty-100.png")
if [[ $before != "$after" && $after == "$fresh" ]]; then echo "PASS: an open Ghostty follows: $before, then $after"
else echo "FAIL: an open Ghostty: before $before, after $after, a new one $fresh"; failed=1; fi
echo "config errors: [$(hc configerrors)]"
exit "$failed"
