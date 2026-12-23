#!/bin/bash
# ./extras on|off|status menubar and uninstall.sh, in scratch homes with a stub `omarchy`: nothing outside a temporary folder is read
# or written, and the real `omarchy` never runs. The stub keeps the bar's background, position and clock format in files of the scratch
# home (a clock with no `format` file has none of its own, as `omarchy bar get` says), keeps the layout in the scratch home's
# shell.json (`omarchy bar move` edits it, clamping the index as the shell does), and records every call. Prints a FAIL line per
# problem; exits 1 on any. scripts/check runs it.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

mkdir -p "$scratch/bin"
cat >"$scratch/bin/omarchy" <<'STUB'
#!/bin/bash
# stub of `omarchy bar`: background, position and the clock's format in $HOME/bar-*; every call in $HOME/calls.
# STUB_NO_SHELL: `bar set` and `bar move` fail, as they do with no shell running (the other commands edit the file and work).
# STUB_NO_BAR: nothing can be read.
echo "omarchy $*" >>"$HOME/calls"
[[ $1 == bar ]] || exit 2
[[ -z ${STUB_NO_BAR:-} ]] || exit 1
case "$2" in
  background | position)
    if (($# == 2)); then cat "$HOME/bar-$2"; else echo "$3" >"$HOME/bar-$2"; fi ;;
  get)
    [[ $3 == omarchy.clock && $4 == format && -f $HOME/bar-format ]] || exit 1
    cat "$HOME/bar-format" ;;
  set)
    [[ -z ${STUB_NO_SHELL:-} ]] || exit 1
    [[ $3 == omarchy.clock && $4 == format ]] || exit 2
    echo "$5" >"$HOME/bar-format" ;;
  move)
    [[ -z ${STUB_NO_SHELL:-} ]] || exit 1
    # omarchy bar move ID [--from-section S] [--from-index N] --section S --index N, as PluginRegistry.moveBarEntry does it: with a
    # --from-index the entry there must be the widget; without, the first one in the shell's section order (barSections)
    id=$3; shift 3; fs=; fi=null; ts=; ti=
    while (($#)); do
      case $1 in
        --section) ts=$2 ;; --index) ti=$2 ;; --from-section) fs=$2 ;; --from-index) fi=$2 ;; *) exit 2 ;;
      esac
      shift 2
    done
    [[ -n $ts && -n $ti ]] || exit 2
    f=$HOME/.config/omarchy/shell.json
    jq --arg id "$id" --arg s "$ts" --argjson i "$ti" --arg fs "$fs" --argjson fi "$fi" '
      def eid: if type == "object" then .id else . end;
      ["left", "centerBegin", "center", "centerEnd", "right", "tray"] as $order
      | . as $c | (if $fi != null then
           (if $fs == "" then error("from-index requires from-section")
            elif (($c.bar.layout[$fs] // [])[$fi] | eid) == $id then {s: $fs, i: $fi}
            else error("widget at \($fs)[\($fi)] is not \($id)") end)
         else
           ([$order[] | select($fs == "" or . == $fs) as $k | ($c.bar.layout[$k] // []) | to_entries[] | select(.value | eid == $id) | {s: $k, i: .key}] | first)
           // error("could not find widget")
         end) as $at
      | $c | .bar.layout[$at.s][$at.i] as $e | .bar.layout[$at.s] |= (.[:$at.i] + .[$at.i + 1:])
      | .bar.layout[$s] = (.bar.layout[$s] // []) | .bar.layout[$s] |= (.[:([$i, length] | min)] + [$e] + .[([$i, length] | min):])' \
      "$f" >"$f.new" && mv "$f.new" "$f" ;;
  *) exit 2 ;;
esac
STUB
chmod +x "$scratch/bin/omarchy"

ours='ddd d MMM HH:mm'
record=.local/state/omatosh/menubar.json
# new_home NAME BACKGROUND POSITION CLOCK-FORMAT|none [LAYOUT-JSON]: the layout is the bar's sections (default: the clock, with an option
# of its own, in the centre; the tray, audio and power on the right)
default_layout='{"left":[{"id":"omarchy.menu"}],"centerBegin":[{"id":"omarchy.indicators"}],"center":[{"id":"omarchy.clock","formatAlt":"d MMMM"}],"right":[{"id":"omarchy.tray"},{"id":"omarchy.audio"},{"id":"omarchy.power"}]}'
new_home() {
  home=$scratch/$1
  mkdir -p "$home/.local/state/omarchy/current" "$home/.config/omarchy"
  jq -n --argjson l "${5:-$default_layout}" '{version: 1, bar: {layout: $l}}' >"$home/.config/omarchy/shell.json"
  echo "$2" >"$home/bar-background"; echo "$3" >"$home/bar-position"
  if [[ $4 != none ]]; then echo "$4" >"$home/bar-format"; fi
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 "$@"; }
bar() { echo "$(cat "$home/bar-background") $(cat "$home/bar-position") $(cat "$home/bar-format" 2>/dev/null || echo none)"; }
writes() { grep -cE '^omarchy bar (background|position|set|move) .' "$home/calls" 2>/dev/null || true; } # calls that change something
moves() { grep -c '^omarchy bar move ' "$home/calls" 2>/dev/null || true; }
# Where the clock is on the bar, "section:index" ("none" with no clock); the other widgets, section by section, without the clock
# (an entry is an object with an id, or a bare string, as in the real layout)
eid='def eid: if type == "object" then .id else . end;'
clockat() { jq -r "$eid"'[.bar.layout | to_entries[] | .key as $k | .value | to_entries[] | select(.value | eid == "omarchy.clock") | "\($k):\(.key)"] | first // "none"' "$home/.config/omarchy/shell.json"; }
# every clock on the bar, "section:index" each, in the shell's order
clocks() { jq -r "$eid"'.bar.layout as $l | [("left","centerBegin","center","centerEnd","right","tray") as $k | ($l[$k] // []) | to_entries[] | select(.value | eid == "omarchy.clock") | "\($k):\(.key)"] | join(" ")' "$home/.config/omarchy/shell.json"; }
others() { jq -c "$eid"'.bar.layout | map_values(map(select(eid != "omarchy.clock") | eid))' "$home/.config/omarchy/shell.json"; }
clockopt() { jq -r '[.bar.layout[][] | select(.id == "omarchy.clock") | .formatAlt] | first // "none"' "$home/.config/omarchy/shell.json"; }
status() { run "$root/extras" status menubar; }

# ---- a stock Omarchy: no background, the bar on top, its default clock
new_home a none top "dddd HH:mm"
[[ $(status) == "menubar off" ]] || fail "status: not off before: $(status)"
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "on menubar failed: $(cat "$scratch/out")"
[[ $(bar) == "opaque top $ours" ]] || fail "on: the bar is '$(bar)'"
[[ $(status) == "menubar on ours" ]] || fail "status after on: $(status)"
[[ $(jq -r '.background, .position, .clock' "$home/$record" | tr '\n' '|') == "none|top|dddd HH:mm|" ]] || fail "on: the record is wrong: $(cat "$home/$record")"
# nothing but the three settings is called: no layout command, no plugin command
grep -vqE '^omarchy bar (background|position|get|set|move)( |$)' "$home/calls" && fail "on: called something besides the settings and the clock's move"
[[ $(grep -c '^omarchy bar move ' "$home/calls") == 1 && $(clockat) == "right:3" && $(clockopt) == "d MMMM" ]] || fail "on: the clock is at '$(clockat)', option '$(clockopt)'"
[[ $(others) == '{"left":["omarchy.menu"],"centerBegin":["omarchy.indicators"],"center":[],"right":["omarchy.tray","omarchy.audio","omarchy.power"]}' ]] || fail "on: another widget moved: $(others)"
grep -q 'the clock is at the far right' "$scratch/out" || fail "on: did not say the clock moved"
[[ $(jq -c .clockPos "$home/$record") == '{"section":"center","index":0}' ]] || fail "on: the record has no place for the clock: $(cat "$home/$record")"
# the second on keeps the original, even when the owner changed things meanwhile, and applies again
echo none >"$home/bar-background"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "second on failed"
[[ $(jq -r '.background, .clock' "$home/$record" | tr '\n' '|') == "none|dddd HH:mm|" && $(bar) == "opaque top $ours" ]] || fail "second on: record changed or bar not applied again"
[[ $(jq -c .clockPos "$home/$record") == '{"section":"center","index":0}' && $(clockat) == "right:3" ]] || fail "second on: the clock's record or place changed"
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off menubar failed: $(cat "$scratch/out")"
[[ $(bar) == "none top dddd HH:mm" ]] || fail "off: the bar is '$(bar)'"
[[ $(clockat) == "center:0" && $(clockopt) == "d MMMM" && $(others | jq -c 'del(.center)') == '{"left":["omarchy.menu"],"centerBegin":["omarchy.indicators"],"right":["omarchy.tray","omarchy.audio","omarchy.power"]}' ]] || fail "off: the clock is at '$(clockat)' (option '$(clockopt)'), others $(others)"
[[ ! -e $home/$record && ! -d $home/.local/state/omatosh ]] || fail "off: kept the record"
[[ $(status) == "menubar off" ]] || fail "status after off: $(status)"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "a second off failed"

# ---- the bar at the bottom, glassy: put back as it was
new_home b glassy bottom "HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on (bottom, glassy) failed"
[[ $(bar) == "opaque top $ours" ]] || fail "on (bottom, glassy): the bar is '$(bar)'"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off (bottom, glassy) failed"
[[ $(bar) == "glassy bottom HH:mm" ]] || fail "off (bottom, glassy): the bar is '$(bar)'"

# ---- the owner's own setup already is the menu bar: on and off leave it as it is
new_home c opaque top "$ours" '{"left":[{"id":"omarchy.menu"}],"center":[],"right":[{"id":"omarchy.tray"},{"id":"omarchy.audio"},{"id":"omarchy.clock","formatAlt":"d MMMM"}]}'
[[ $(status) == "menubar on" ]] || fail "status of a setup that already is the menu bar: $(status) (want 'menubar on', not ours)"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on (already set) failed"
[[ $(status) == "menubar on ours" ]] || fail "status (already set, after on): $(status)"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off (already set) failed"
[[ $(bar) == "opaque top $ours" && $(clockat) == "right:2" ]] || fail "off (already set): the bar is '$(bar)', the clock '$(clockat)'"
[[ $(moves) == 0 ]] || fail "already set: moved the clock"
# the same bar with the clock in the centre is not the menu bar yet
new_home c2 opaque top "$ours"
[[ $(status) == "menubar off" ]] || fail "status of the menu bar settings with the clock in the centre: $(status) (want off)"

# ---- a change of the owner's after on stays after off
new_home d none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
echo glassy >"$home/bar-background"; echo bottom >"$home/bar-position"; echo "HH:mm" >"$home/bar-format"
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off after later changes failed"
[[ $(bar) == "glassy bottom HH:mm" ]] || fail "off: undid a later change of the owner: '$(bar)'"
grep -q 'kept as it is' "$scratch/out" || fail "off: did not say it kept the later changes"
[[ ! -e $home/$record ]] || fail "off after later changes: kept the record"

# ---- a clock with no format of its own is left alone (the supported commands cannot take a format back out)
new_home e none top none
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "on with no clock format failed: $(cat "$scratch/out")"
[[ $(bar) == "opaque top none" ]] || fail "on with no clock format: the bar is '$(bar)'"
grep -q 'omarchy bar set' "$home/calls" && fail "on with no clock format: wrote a format"
[[ $(jq -r '.clock' "$home/$record") == null ]] || fail "on with no clock format: the record has one"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off with no clock format failed"
[[ $(bar) == "none top none" ]] || fail "off with no clock format: the bar is '$(bar)'"
grep -q 'omarchy bar set' "$home/calls" && fail "off with no clock format: wrote a format"

# ---- no shell running: the file edits go in, the clock cannot; say so, keep the record, and a second run finishes it
new_home f none top "dddd HH:mm"
run STUB_NO_SHELL=1 "$root/extras" on menubar >"$scratch/out" 2>&1 && fail "on without a shell succeeded"
grep -q 'run: ./extras on menubar' "$scratch/out" || fail "on without a shell: no command to run later"
[[ $(bar) == "opaque top dddd HH:mm" && -f $home/$record ]] || fail "on without a shell: '$(bar)' or no record"
[[ $(clockat) == "center:0" && $(jq -c .clockPos "$home/$record") == '{"section":"center","index":0}' ]] || fail "on without a shell: the clock is at '$(clockat)' or the record lost its place"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on again with the shell failed"
[[ $(bar) == "opaque top $ours" && $(jq -r .clock "$home/$record") == "dddd HH:mm" && $(clockat) == "right:3" ]] || fail "on again: '$(bar)', clock '$(clockat)' or the record lost the first clock"
run STUB_NO_SHELL=1 "$root/extras" off menubar >"$scratch/out" 2>&1 && fail "off without a shell succeeded though the clock was not put back"
[[ -f $home/$record && $(clockat) == "right:3" ]] || fail "off without a shell: forgot the record before the clock was back"
grep -q 'back as it was' "$scratch/out" && fail "off without a shell: said the bar is back"
grep -q 'run ./extras off menubar again' "$scratch/out" || fail "off without a shell: no hint to run it again"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off again with the shell failed"
[[ $(bar) == "none top dddd HH:mm" && ! -e $home/$record && $(clockat) == "center:0" ]] || fail "off again: '$(bar)', clock '$(clockat)'"

# ---- a clock that gets a format of the owner's after an on that skipped it: remembered by the next on
new_home g none top none
run "$root/extras" on menubar >/dev/null 2>&1
echo "HH:mm:ss" >"$home/bar-format"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on after the clock got a format failed"
[[ $(jq -r .clock "$home/$record") == "HH:mm:ss" && $(bar) == "opaque top $ours" ]] || fail "on after the clock got a format: record '$(jq -r .clock "$home/$record")', bar '$(bar)'"
run "$root/extras" off menubar >/dev/null 2>&1
[[ $(bar) == "none top HH:mm:ss" ]] || fail "off: the clock is '$(bar)'"

# ---- a damaged record is said plainly and nothing changes
new_home h none top "dddd HH:mm"
mkdir -p "$home/.local/state/omatosh"
for bad in 'not json' '{"background":"purple","position":"top","clock":null}' '{"background":"none","position":"top"}' '{"background":"none","position":7,"clock":null}'; do
  mkdir -p "$home/.local/state/omatosh"; echo "$bad" >"$home/$record"
  : >"$home/calls"
  run "$root/extras" on menubar >"$scratch/out" 2>&1 && fail "on: accepted the damaged record '$bad'"
  run "$root/extras" off menubar >>"$scratch/out" 2>&1 && fail "off: accepted the damaged record '$bad'"
  grep -q 'is damaged' "$scratch/out" || fail "a damaged record ('$bad') is not said plainly"
  [[ $(writes) == 0 && $(bar) == "none top dddd HH:mm" ]] || fail "a damaged record ('$bad') changed the bar: '$(bar)'"
  [[ $(cat "$home/$record") == "$bad" ]] || fail "a damaged record ('$bad') was rewritten"
done

# ---- the bar cannot be read: nothing is changed, no record is made
new_home i none top "dddd HH:mm"
run STUB_NO_BAR=1 "$root/extras" on menubar >"$scratch/out" 2>&1 && fail "on succeeded with the bar unreadable"
[[ ! -e $home/$record && $(writes) == 0 ]] || fail "on with the bar unreadable: made a record or a change"

# ---- the bar cannot be read on off: the record (the only copy of the earlier values) stays, nothing is restored, a rerun finishes it
new_home m none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
before=$(bar)
run STUB_NO_BAR=1 "$root/extras" off menubar >"$scratch/out" 2>&1 && fail "off succeeded with the bar unreadable"
[[ -f $home/$record ]] || fail "off with the bar unreadable: deleted the record"
[[ $(bar) == "$before" ]] || fail "off with the bar unreadable: changed the bar: '$(bar)'"
grep -q 'back as it was' "$scratch/out" && fail "off with the bar unreadable: said the bar is back"
grep -q 'could not read the bar' "$scratch/out" || fail "off with the bar unreadable: did not say so"
grep -q 'kept as it is' "$scratch/out" && fail "off with the bar unreadable: called it a change of the owner's"
run STUB_NO_BAR=1 "$root/extras" off all >/dev/null 2>&1 && fail "off all succeeded with the bar unreadable"
[[ -f $home/$record ]] || fail "off all with the bar unreadable: deleted the record"
run "$root/extras" on menubar >/dev/null 2>&1
run STUB_NO_BAR=1 "$root/uninstall.sh" >/dev/null 2>&1
[[ -f $home/$record ]] || fail "uninstall with the bar unreadable: deleted the record"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off again with the bar readable failed"
[[ $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "off again: '$(bar)'"

# ---- settings that already equal the recorded original are 'already as before', not 'changed since'
new_home n none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
echo none >"$home/bar-background"
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off (already as before) failed"
grep -q 'bar background is already as before' "$scratch/out" || fail "off: did not say the background is already as before"
grep -q 'kept as it is' "$scratch/out" && fail "off: called a value equal to the original a change"
[[ $(bar) == "none top dddd HH:mm" ]] || fail "off (already as before): '$(bar)'"

# ---- uninstall.sh puts the bar back, with the other extras
new_home j none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
run "$root/uninstall.sh" >/dev/null 2>&1 || fail "uninstall failed"
[[ $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "uninstall: the bar is '$(bar)'"

# ---- one extra that cannot be put back does not keep another from going back (the dock needs a shell the stub does not have)
new_home l none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
mkdir -p "$home/.local/state/omatosh"; echo '{"startbar":{"state":"enabled","entry":{}},"dock":{"state":"disabled","position":"left","visibility":"always","background":"none"},"startdock":"absent"}' >"$home/.local/state/omatosh/dock.json"
run "$root/extras" off all >/dev/null 2>&1 && fail "off all: succeeded although the dock could not be put back"
[[ $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "off all: the dock failing kept the bar from going back: '$(bar)'"

# ---- the clock: moved by the owner after on stays where they put it; the rest of the bar goes back
new_home p none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
run omarchy bar move omarchy.clock --section left --index 1 # the owner's own move
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off after the owner moved the clock failed: $(cat "$scratch/out")"
[[ $(clockat) == "left:1" && $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "off: undid the owner's move of the clock: '$(clockat)'"
grep -q 'the clock was moved since: kept as it is' "$scratch/out" || fail "off: did not say the clock was kept: $(cat "$scratch/out")"
# a widget added after the clock means it is no longer at the end: also the owner's layout now
new_home p2 none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
jq '.bar.layout.right += [{id: "omarchy.network"}]' "$home/.config/omarchy/shell.json" >"$home/x" && mv "$home/x" "$home/.config/omarchy/shell.json"
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off with a widget after the clock failed"
[[ $(clockat) == "right:3" ]] || fail "off: moved the clock though it was no longer at the end: '$(clockat)'"
grep -q 'kept as it is' "$scratch/out" || fail "off: moved the clock though it was no longer at the end: '$(clockat)'"
# the clock is back at its first place by the owner: already as before
new_home p3 none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
run omarchy bar move omarchy.clock --section center --index 0
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off with the clock back failed"
[[ $(clockat) == "center:0" ]] || fail "off: the clock back at its place moved: '$(clockat)'"
grep -q 'the clock is already as before' "$scratch/out" || fail "off: the clock back at its place: $(cat "$scratch/out")"

# ---- the clock in the middle of the right section, or on the far left: moved to the end, put back to that section and index
new_home q none top "dddd HH:mm" '{"left":[{"id":"omarchy.menu"}],"center":[],"right":[{"id":"omarchy.tray"},{"id":"omarchy.clock","formatAlt":"d MMMM"},{"id":"omarchy.audio"}]}'
run "$root/extras" on menubar >/dev/null 2>&1
[[ $(clockat) == "right:2" && $(jq -c .clockPos "$home/$record") == '{"section":"right","index":1}' ]] || fail "a clock in the middle of the right section: at '$(clockat)', record $(jq -c .clockPos "$home/$record")"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off (clock in the right section) failed"
[[ $(clockat) == "right:1" && $(others) == '{"left":["omarchy.menu"],"center":[],"right":["omarchy.tray","omarchy.audio"]}' ]] || fail "off: the clock is at '$(clockat)', others $(others)"
new_home q2 none top "dddd HH:mm" '{"left":[{"id":"omarchy.menu"},{"id":"omarchy.clock"}],"center":[],"right":[{"id":"omarchy.tray"}]}'
run "$root/extras" on menubar >/dev/null 2>&1
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off (clock on the left) failed"
[[ $(clockat) == "left:1" ]] || fail "off: a clock that was on the left is at '$(clockat)'"
# no clock: nothing to move, no record of a place
new_home r none top "dddd HH:mm" '{"left":[{"id":"omarchy.menu"}],"center":[{"id":"omarchy.weather"}],"right":[{"id":"omarchy.tray"}]}'
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "on with no clock on the bar failed: $(cat "$scratch/out")"
[[ $(moves) == 0 && $(jq -c .clockPos "$home/$record") == null ]] || fail "no clock: moved something or recorded a place"
grep -q 'no clock; nothing to move' "$scratch/out" || fail "no clock: not said: $(cat "$scratch/out")"
[[ $(bar) == "opaque top $ours" ]] || fail "no clock: the other settings were not applied: '$(bar)'"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off with no clock failed"
[[ $(moves) == 0 && $(bar) == "none top dddd HH:mm" ]] || fail "off with no clock: '$(bar)'"
# already at the far right: nothing to move, nothing to record, and off leaves it there
new_home s none top "dddd HH:mm" '{"center":[],"right":[{"id":"omarchy.tray"},{"id":"omarchy.clock","formatAlt":"d MMMM"}]}'
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "on with the clock at the far right failed"
[[ $(moves) == 0 && $(jq -c .clockPos "$home/$record") == null && $(clockat) == "right:1" ]] || fail "already right: moved or recorded"
grep -q 'already at the far right' "$scratch/out" || fail "already right: not said: $(cat "$scratch/out")"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off with the clock at the far right failed"
[[ $(moves) == 0 && $(clockat) == "right:1" ]] || fail "off: moved a clock that was always at the far right"

# ---- an old record (made before the clock moved) is valid: off puts back what it knows and leaves the clock; a new on adds the place
new_home t none top "dddd HH:mm"
run "$root/extras" on menubar >/dev/null 2>&1
jq 'del(.clockPos)' "$home/$record" >"$home/x" && mv "$home/x" "$home/$record"
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off with an old record failed: $(cat "$scratch/out")"
[[ $(bar) == "none top dddd HH:mm" && ! -e $home/$record && $(clockat) == "right:3" ]] || fail "off with an old record: '$(bar)', clock '$(clockat)' (the old version moved no clock, so none is moved back)"
new_home t2 none top "dddd HH:mm"
mkdir -p "$home/.local/state/omatosh"; echo '{"background":"none","position":"top","clock":"dddd HH:mm"}' >"$home/$record"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on over an old record failed"
[[ $(jq -c .clockPos "$home/$record") == '{"section":"center","index":0}' && $(clockat) == "right:3" ]] || fail "on over an old record: no place recorded or the clock not moved"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off after on over an old record failed"
[[ $(clockat) == "center:0" && $(bar) == "none top dddd HH:mm" ]] || fail "off after on over an old record: clock '$(clockat)'"
# damaged places in a record
new_home t3 none top "dddd HH:mm"
for bad in '{"background":"none","position":"top","clock":null,"clockPos":{"section":"nowhere","index":0}}' '{"background":"none","position":"top","clock":null,"clockPos":{"section":"center","index":-1}}' '{"background":"none","position":"top","clock":null,"clockPos":"center"}'; do
  mkdir -p "$home/.local/state/omatosh"; echo "$bad" >"$home/$record"; : >"$home/calls"
  run "$root/extras" off menubar >"$scratch/out" 2>&1 && fail "off: accepted the damaged place '$bad'"
  grep -q 'is damaged' "$scratch/out" && [[ $(writes) == 0 ]] || fail "a damaged place ('$bad') is not said plainly or changed the bar"
done

# ---- the layout cannot be read (an unreadable shell.json): on changes nothing; off keeps the record and says so; a rerun finishes it
new_home u none top "dddd HH:mm"
cp "$home/.config/omarchy/shell.json" "$scratch/shell.u"
echo 'not json' >"$home/.config/omarchy/shell.json"
run "$root/extras" on menubar >"$scratch/out" 2>&1 && fail "on succeeded with the layout unreadable"
[[ ! -e $home/$record && $(writes) == 0 ]] || fail "on with the layout unreadable: made a record or a change"
cp "$scratch/shell.u" "$home/.config/omarchy/shell.json"
run "$root/extras" on menubar >/dev/null 2>&1
echo 'not json' >"$home/.config/omarchy/shell.json"; before=$(bar)
run "$root/extras" off menubar >"$scratch/out" 2>&1 && fail "off succeeded with the layout unreadable"
[[ -f $home/$record && $(bar) == "$before" ]] || fail "off with the layout unreadable: lost the record or changed the bar"
grep -q 'back as it was' "$scratch/out" && fail "off with the layout unreadable: said the bar is back"
grep -q 'could not read the bar' "$scratch/out" || fail "off with the layout unreadable: did not say so"
jq '.bar.layout.right = [{id: "omarchy.tray"}, {id: "omarchy.audio"}, {id: "omarchy.power"}, {id: "omarchy.clock", formatAlt: "d MMMM"}] | .bar.layout.center = []' "$scratch/shell.u" >"$home/.config/omarchy/shell.json"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off again with the layout readable failed"
[[ $(clockat) == "center:0" && $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "off again: clock '$(clockat)', bar '$(bar)'"

# ---- two clocks on a hand-edited bar: the measured one is moved and put back, the other stays; the record goes only after the move back
dup_off() { # the rest of the case: off puts clock A back exactly, B stays where it was
  run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "$1: off failed: $(cat "$scratch/out")"
  [[ $(clocks) == "$2" && $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "$1: after off the clocks are '$(clocks)' (want '$2'), bar '$(bar)'"
  [[ $(others) == "$3" ]] || fail "$1: another widget moved: $(others)"
}
# clock A in the centre, clock B in the middle of the right section
new_home v1 none top "dddd HH:mm" '{"left":[{"id":"omarchy.menu"}],"center":[{"id":"omarchy.clock","formatAlt":"A"}],"right":[{"id":"omarchy.tray"},{"id":"omarchy.clock","formatAlt":"B"},{"id":"omarchy.audio"}]}'
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "two clocks: on failed: $(cat "$scratch/out")"
[[ $(clocks) == "right:1 right:3" && $(jq -c .clockPos "$home/$record") == '{"section":"center","index":0}' ]] || fail "two clocks: on left the clocks at '$(clocks)', record $(jq -c .clockPos "$home/$record")"
grep -q 'omarchy bar move omarchy.clock --from-section center --from-index 0 --section right' "$home/calls" || fail "two clocks: the move does not name the measured clock: $(grep 'bar move' "$home/calls")"
[[ $(jq -r '.bar.layout.right[3].formatAlt, .bar.layout.right[1].formatAlt' "$home/.config/omarchy/shell.json" | tr '\n' ' ') == "A B " ]] || fail "two clocks: A is not the one at the end"
dup_off "two clocks (B in the right section)" "center:0 right:1" '{"left":["omarchy.menu"],"center":[],"right":["omarchy.tray","omarchy.audio"]}'
[[ $(jq -r '.bar.layout.center[0].formatAlt, .bar.layout.right[1].formatAlt' "$home/.config/omarchy/shell.json" | tr '\n' ' ') == "A B " ]] || fail "two clocks: A and B were swapped"
# clock A in the centre, clock B (a bare string, as the real layout may have it) at the end of right: already the menu bar, nothing moves
new_home v2 none top "dddd HH:mm" '{"center":[{"id":"omarchy.clock"}],"right":[{"id":"omarchy.tray"},"omarchy.clock"]}'
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "two clocks (B at the end): on failed"
[[ $(moves) == 0 && $(clocks) == "center:0 right:1" ]] || fail "two clocks (B at the end): moved a clock: '$(clocks)'"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "two clocks (B at the end): off failed"
[[ $(moves) == 0 && $(clocks) == "center:0 right:1" ]] || fail "two clocks (B at the end): off moved a clock: '$(clocks)'"
# clock A in the middle of left, clock B in the middle of right
new_home v3 none top "dddd HH:mm" '{"left":[{"id":"omarchy.menu"},{"id":"omarchy.clock","formatAlt":"A"},{"id":"omarchy.workspaces"}],"right":[{"id":"omarchy.clock","formatAlt":"B"},{"id":"omarchy.audio"}]}'
run "$root/extras" on menubar >/dev/null 2>&1 || fail "two clocks (left, right): on failed"
[[ $(clocks) == "right:0 right:2" && $(jq -r '.bar.layout.right[2].formatAlt' "$home/.config/omarchy/shell.json") == A ]] || fail "two clocks (left, right): on left '$(clocks)'"
dup_off "two clocks (left, right)" "left:1 right:0" '{"left":["omarchy.menu","omarchy.workspaces"],"right":["omarchy.audio"]}'
[[ $(jq -r '.bar.layout.left[1].formatAlt' "$home/.config/omarchy/shell.json") == A ]] || fail "two clocks (left, right): A is not back"
# the move back fails (no shell): the record stays; with the shell, the next off finishes and only then deletes it
new_home v4 none top "dddd HH:mm" '{"center":[{"id":"omarchy.clock","formatAlt":"A"}],"right":[{"id":"omarchy.tray"},{"id":"omarchy.clock","formatAlt":"B"},{"id":"omarchy.audio"}]}'
run "$root/extras" on menubar >/dev/null 2>&1
run STUB_NO_SHELL=1 "$root/extras" off menubar >/dev/null 2>&1 && fail "two clocks: off without a shell succeeded"
[[ -f $home/$record && $(clocks) == "right:1 right:3" ]] || fail "two clocks: off without a shell lost the record or moved a clock: '$(clocks)'"
dup_off "two clocks (off again)" "center:0 right:1" '{"center":[],"right":["omarchy.tray","omarchy.audio"]}'

# ---- a shell.json without a bar key (the shell draws its built-in bar, the clock in the centre) is read like the default file
new_home w opaque top "$ours"
echo '{"version":1}' >"$home/.config/omarchy/shell.json"
[[ $(status) == "menubar off" ]] || fail "no bar key: status is '$(status)' (the default bar has the clock in the centre: not the menu bar)"
# a blank shell.json is an empty one: the defaults, not 'could not read'
new_home w2 none top "dddd HH:mm"
printf ' \n\t\n' >"$home/.config/omarchy/shell.json"
run "$root/extras" on menubar >"$scratch/out" 2>&1
grep -q 'could not read' "$scratch/out" && fail "a blank shell.json was called unreadable: $(cat "$scratch/out")"

# ---- the omalook manifest lists it, with a plain label and summary like the others
jq -e '.extras.available | map(select(.name == "menubar")) | first | .label == "Menu bar" and (.summary | length) > 0 and (.description | length) > 0 and .default == true' \
  "$root/omalook.json" >/dev/null || fail "omalook.json: the menubar entry"

# ---- status lists it with the others
new_home k none top "dddd HH:mm"
[[ $(run "$root/extras" status | grep -c '^menubar') == 1 ]] || fail "status: no line for the menubar"

((failed == 0)) && echo "menubar tests: ok"
exit "$failed"
