#!/bin/bash
# ./extras on|off|status menubar and uninstall.sh, in scratch homes with a stub `omarchy`: nothing outside a temporary folder is read
# or written, and the real `omarchy` never runs. The stub keeps the bar's background, position and clock format in files of the scratch
# home (a clock with no `format` file has none of its own, as `omarchy bar get` says), and records every call. Prints a FAIL line per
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
# STUB_NO_SHELL: `bar set` fails, as it does with no shell running (the other commands edit the file and work).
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
  *) exit 2 ;;
esac
STUB
chmod +x "$scratch/bin/omarchy"

ours='ddd d MMM HH:mm'
record=.local/state/omatosh/menubar.json
# new_home NAME BACKGROUND POSITION CLOCK-FORMAT|none
new_home() {
  home=$scratch/$1
  mkdir -p "$home/.local/state/omarchy/current"
  echo "$2" >"$home/bar-background"; echo "$3" >"$home/bar-position"
  if [[ $4 != none ]]; then echo "$4" >"$home/bar-format"; fi
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 "$@"; }
bar() { echo "$(cat "$home/bar-background") $(cat "$home/bar-position") $(cat "$home/bar-format" 2>/dev/null || echo none)"; }
writes() { grep -cE '^omarchy bar (background|position|set) .' "$home/calls" 2>/dev/null || true; } # calls that change something
status() { run "$root/extras" status menubar; }

# ---- a stock Omarchy: no background, the bar on top, its default clock
new_home a none top "dddd HH:mm"
[[ $(status) == "menubar off" ]] || fail "status: not off before: $(status)"
run "$root/extras" on menubar >"$scratch/out" 2>&1 || fail "on menubar failed: $(cat "$scratch/out")"
[[ $(bar) == "opaque top $ours" ]] || fail "on: the bar is '$(bar)'"
[[ $(status) == "menubar on ours" ]] || fail "status after on: $(status)"
[[ $(jq -r '.background, .position, .clock' "$home/$record" | tr '\n' '|') == "none|top|dddd HH:mm|" ]] || fail "on: the record is wrong: $(cat "$home/$record")"
# nothing but the three settings is called: no layout command, no plugin command
grep -vqE '^omarchy bar (background|position|get|set)( |$)' "$home/calls" && fail "on: called something besides the three settings"
# the second on keeps the original, even when the owner changed things meanwhile, and applies again
echo none >"$home/bar-background"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "second on failed"
[[ $(jq -r '.background, .clock' "$home/$record" | tr '\n' '|') == "none|dddd HH:mm|" && $(bar) == "opaque top $ours" ]] || fail "second on: record changed or bar not applied again"
run "$root/extras" off menubar >"$scratch/out" 2>&1 || fail "off menubar failed: $(cat "$scratch/out")"
[[ $(bar) == "none top dddd HH:mm" ]] || fail "off: the bar is '$(bar)'"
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
new_home c opaque top "$ours"
[[ $(status) == "menubar on" ]] || fail "status of a setup that already is the menu bar: $(status) (want 'menubar on', not ours)"
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on (already set) failed"
[[ $(status) == "menubar on ours" ]] || fail "status (already set, after on): $(status)"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off (already set) failed"
[[ $(bar) == "opaque top $ours" ]] || fail "off (already set): the bar is '$(bar)'"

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
run "$root/extras" on menubar >/dev/null 2>&1 || fail "on again with the shell failed"
[[ $(bar) == "opaque top $ours" && $(jq -r .clock "$home/$record") == "dddd HH:mm" ]] || fail "on again: '$(bar)' or the record lost the first clock"
run STUB_NO_SHELL=1 "$root/extras" off menubar >"$scratch/out" 2>&1 && fail "off without a shell succeeded though the clock was not put back"
[[ -f $home/$record ]] || fail "off without a shell: forgot the record before the clock was back"
grep -q 'run ./extras off menubar again' "$scratch/out" || fail "off without a shell: no hint to run it again"
run "$root/extras" off menubar >/dev/null 2>&1 || fail "off again with the shell failed"
[[ $(bar) == "none top dddd HH:mm" && ! -e $home/$record ]] || fail "off again: '$(bar)'"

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

# ---- the omalook manifest lists it, with a plain label and summary like the others
jq -e '.extras.available | map(select(.name == "menubar")) | first | .label == "Menu bar" and (.summary | length) > 0 and (.description | length) > 0 and .default == true' \
  "$root/omalook.json" >/dev/null || fail "omalook.json: the menubar entry"

# ---- status lists it with the others
new_home k none top "dddd HH:mm"
[[ $(run "$root/extras" status | grep -c '^menubar') == 1 ]] || fail "status: no line for the menubar"

((failed == 0)) && echo "menubar tests: ok"
exit "$failed"
