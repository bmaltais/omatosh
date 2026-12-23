#!/bin/bash
# ./extras on|off|status dock and uninstall.sh, in scratch homes with a stub `omarchy` (and `omarchy-shell`): nothing outside a
# temporary folder is read or written, and the real `omarchy` never runs. The stub keeps the plugin states and the dock's
# settings in files of the scratch home, records every call, and (like the real shell) deletes a plugin's entry in shell.json
# when it is disabled and writes a bare one when it is enabled. Prints a FAIL line per problem; exits 1 on any.
# scripts/check runs it.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

mkdir -p "$scratch/bin"
cat >"$scratch/bin/omarchy" <<'STUB'
#!/bin/bash
# stub: plugin states in $HOME/plugins (lines "ID STATE"), dock settings in $HOME/dock-KEY; every call in $HOME/calls
echo "omarchy $*" >>"$HOME/calls"
cfg=$HOME/.config/omarchy/shell.json
set_state() { sed -i "s/^$1 .*/$1 $2/" "$HOME/plugins"; }
case "$1 $2" in
  "plugin list")
    [[ -z ${STUB_NO_SHELL:-} ]] || exit 1
    echo "ID STATE SOURCE KINDS NAME"
    awk '{ print $1, $2, "third-party", "service", $1 }' "$HOME/plugins" ;;
  "plugin enable")
    grep -q "^$3 " "$HOME/plugins" || exit 1
    set_state "$3" enabled
    if [[ $3 != omarchy.dock ]]; then jq --arg id "$3" '.plugins += [{id: $id}]' "$cfg" >"$cfg.new" && mv "$cfg.new" "$cfg"; fi ;;
  "plugin disable")
    grep -q "^$3 " "$HOME/plugins" || exit 1
    set_state "$3" disabled
    jq --arg id "$3" '.plugins |= map(select(.id != $id))' "$cfg" >"$cfg.new" && mv "$cfg.new" "$cfg" ;;
  "dock position" | "dock visibility" | "dock background")
    if (($# == 2)); then cat "$HOME/dock-$2"; else echo "$3" >"$HOME/dock-$2"; fi ;;
  *) exit 2 ;;
esac
STUB
cat >"$scratch/bin/omarchy-shell" <<'STUB'
#!/bin/bash
echo "omarchy-shell $*" >>"$HOME/calls"
STUB
chmod +x "$scratch"/bin/*

bar=io.github.bmaltais.startbar
sdock=io.github.bmaltais.startdock
mine='{"id":"io.github.bmaltais.startbar","alignment":"center","pins":["google-chrome"]}'

# new_home NAME STARTBAR-STATE|none STARTDOCK-STATE|none DOCK-PLUGIN-STATE POSITION VISIBILITY BACKGROUND
new_home() {
  home=$scratch/$1
  mkdir -p "$home/.config/omarchy"
  : >"$home/plugins"
  [[ $2 == none ]] || echo "$bar $2" >>"$home/plugins"
  [[ $3 == none ]] || echo "$sdock $3" >>"$home/plugins"
  echo "omarchy.dock $4" >>"$home/plugins"
  echo "$5" >"$home/dock-position"; echo "$6" >"$home/dock-visibility"; echo "$7" >"$home/dock-background"
  echo '{"version":1,"plugins":[{"id":"other"}]}' >"$home/.config/omarchy/shell.json"
  if [[ $2 == enabled ]]; then
    jq --argjson e "$mine" '.plugins += [$e]' "$home/.config/omarchy/shell.json" >"$home/s.new" && mv "$home/s.new" "$home/.config/omarchy/shell.json"
  fi
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 "$@"; }
state() { awk -v id="$1" '$1 == id { print $2 }' "$home/plugins"; }
dock() { echo "$(cat "$home/dock-position") $(cat "$home/dock-visibility") $(cat "$home/dock-background")"; }
entry() { jq -c --arg id "$bar" '[.plugins[] | select(.id == $id)] | first // null' "$home/.config/omarchy/shell.json"; }
record=.local/state/omatosh/dock.json

# ---- the owner's machine: StartBar on with settings, Omarchy's dock disabled, the dock at the left
new_home a enabled none disabled left always none
[[ $(run "$root/extras" status dock) == "dock off" ]] || fail "status: not off before"
run "$root/extras" on dock >"$scratch/out" 2>&1 || fail "on dock failed: $(cat "$scratch/out")"
[[ $(state $bar) == disabled ]] || fail "on: StartBar still enabled"
[[ $(state omarchy.dock) == enabled ]] || fail "on: Omarchy's dock not enabled"
[[ $(dock) == "bottom always glassy" ]] || fail "on: dock is '$(dock)'"
[[ $(state $sdock) == "" ]] || fail "on: invented StartDock"
[[ $(run "$root/extras" status dock) == "dock on ours" ]] || fail "status after on"
[[ $(jq -r '.startbar.state, .dock.state, .dock.position, .startbar.entry.pins[0]' "$home/$record" | tr '\n' ' ') == "enabled disabled left google-chrome " ]] ||
  fail "on: the record is wrong: $(cat "$home/$record")"
# the second on keeps the original, even with the owner's changes meanwhile, and applies again
run "$root/extras" on dock >/dev/null 2>&1 || fail "second on failed"
[[ $(jq -r '.startbar.state, .dock.state, .dock.position, .dock.visibility' "$home/$record" | tr '\n' ' ') == "enabled disabled left always " ]] ||
  fail "second on: overwrote the remembered original"
echo top >"$home/dock-position"
run "$root/extras" on dock >/dev/null 2>&1
[[ $(jq -r .dock.position "$home/$record") == left && $(dock) == "bottom always glassy" ]] || fail "second on: record changed or dock not applied again"
# off: everything back, StartBar's settings too, memory gone
run "$root/extras" off dock >/dev/null 2>&1 || fail "off dock failed"
[[ $(state $bar) == enabled && $(state omarchy.dock) == disabled ]] || fail "off: plugin states are not back"
[[ $(dock) == "left always none" ]] || fail "off: dock settings are '$(dock)'"
[[ $(entry) == "$mine" ]] || fail "off: StartBar's settings are not back: $(entry)"
[[ ! -e $home/$record && ! -d $home/.local/state/omatosh ]] || fail "off: kept the record"
[[ $(run "$root/extras" status dock) == "dock off" ]] || fail "status after off"
n=$(wc -l <"$home/calls")
run "$root/extras" off dock >/dev/null 2>&1 || fail "off with nothing remembered failed"
[[ $(wc -l <"$home/calls") == "$n" ]] || fail "off with nothing remembered called omarchy"

# ---- uninstall restores (the look is installed first, so uninstall has something to remove)
run "$root/install.sh" --files-only >/dev/null 2>&1 || fail "install --files-only failed"
run "$root/extras" on dock >/dev/null 2>&1
run "$root/uninstall.sh" >/dev/null 2>&1 || fail "uninstall failed"
[[ $(state $bar) == enabled && $(state omarchy.dock) == disabled && $(dock) == "left always none" && $(entry) == "$mine" ]] || fail "uninstall: did not put the dock and StartBar back"
[[ ! -e $home/.local/state/omatosh ]] || fail "uninstall: left its state"
# uninstall with the shell not running: goes on, keeps the record for later
run "$root/install.sh" --files-only >/dev/null 2>&1
run "$root/extras" on dock >/dev/null 2>&1
run STUB_NO_SHELL=1 "$root/uninstall.sh" >/dev/null 2>&1 || fail "uninstall: failed with the shell not running"
[[ ! -e $home/.config/omarchy/themes/glassy ]] || fail "uninstall: stopped at the dock"
[[ -f $home/$record ]] || fail "uninstall: lost the record although the dock was not put back"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off dock after uninstall failed"
[[ $(state $bar) == enabled && $(dock) == "left always none" ]] || fail "off after uninstall: not back"

# ---- the shell is not running: nothing changes, nothing is remembered
new_home b enabled none enabled left always none
run STUB_NO_SHELL=1 "$root/extras" on dock >/dev/null 2>&1 && fail "on: succeeded with the shell not running"
[[ ! -e $home/$record && $(state $bar) == enabled && $(dock) == "left always none" ]] || fail "on: changed something with the shell not running"
[[ $(run STUB_NO_SHELL=1 "$root/extras" status dock) == "dock off" ]] || fail "status with the shell not running"

# ---- StartBar not installed: skipped without a word, the dock is set
new_home c none none enabled right first-app auto
run "$root/extras" on dock >"$scratch/out" 2>&1 || fail "on: failed with no StartBar"
grep -q "plugin disable" "$home/calls" && fail "on: tried to disable a StartBar that is not installed"
[[ $(dock) == "bottom always glassy" ]] || fail "on, no StartBar: dock is '$(dock)'"
[[ $(jq -r '.startbar.state, .startbar.entry' "$home/$record" | tr '\n' ' ') == "absent null " ]] || fail "on, no StartBar: record"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off with no StartBar failed"
[[ $(dock) == "right first-app auto" && $(state omarchy.dock) == enabled ]] || fail "off, no StartBar: not back"
grep -q "plugin enable $bar" "$home/calls" && fail "off: enabled a StartBar that was never there"

# ---- StartBar was disabled by the owner: stays disabled after off
new_home d disabled none enabled bottom hidden none
run "$root/extras" on dock >/dev/null 2>&1 || fail "on: failed with StartBar disabled"
grep -q "plugin disable $bar" "$home/calls" && fail "on: disabled StartBar again"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $bar) == disabled ]] || fail "off: enabled a StartBar the owner had disabled"
[[ $(dock) == "bottom hidden none" ]] || fail "off: dock settings"

# ---- the owner enabled StartBar again by hand meanwhile: left as it is
new_home e enabled none enabled left always none
run "$root/extras" on dock >/dev/null 2>&1
run omarchy plugin enable $bar
jq --arg id "$bar" '(.plugins[] | select(.id == $id)) += {alignment: "left"}' "$home/.config/omarchy/shell.json" >"$home/s.new" && mv "$home/s.new" "$home/.config/omarchy/shell.json"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(entry | jq -r .alignment) == left && $(entry | jq 'has("pins")') == false ]] || fail "off: touched StartBar's entry that the owner set up again"

# ---- StartDock installed: it is the dock, Omarchy's dock goes off
new_home f enabled disabled enabled left first-app none
run "$root/extras" on dock >/dev/null 2>&1 || fail "on: failed with StartDock"
[[ $(state $bar) == disabled && $(state $sdock) == enabled ]] || fail "StartDock: StartBar not off or StartDock not on"
[[ $(cat "$home/dock-visibility") == off && $(cat "$home/dock-position") == left ]] || fail "StartDock: Omarchy's dock is not just turned off: $(dock)"
[[ $(run "$root/extras" status dock) == "dock on ours" ]] || fail "StartDock: status"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off: failed with StartDock"
[[ $(state $bar) == enabled && $(state $sdock) == disabled && $(dock) == "left first-app none" && $(entry) == "$mine" ]] || fail "StartDock: off did not put everything back"
# StartDock already enabled by the owner stays enabled
new_home g enabled enabled enabled left first-app none
run "$root/extras" on dock >/dev/null 2>&1
grep -q "plugin enable $sdock" "$home/calls" && fail "StartDock already on: enabled again"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $sdock) == enabled ]] || fail "off: turned off a StartDock that was on before"
# StartDock installed after the first on: off turns it off again
new_home h enabled none enabled left first-app none
run "$root/extras" on dock >/dev/null 2>&1
echo "$sdock disabled" >>"$home/plugins"
run "$root/extras" on dock >/dev/null 2>&1
[[ $(state $sdock) == enabled ]] || fail "StartDock installed later: not enabled by the second on"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $sdock) == disabled && $(dock) == "left first-app none" ]] || fail "StartDock installed later: off"

# ---- status without a record: on when it already looks like this, and nobody's record
new_home i disabled none enabled bottom always glassy
[[ $(run "$root/extras" status dock) == "dock on" ]] || fail "status: not 'on' for a dock the owner set up"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $bar) == disabled && $(dock) == "bottom always glassy" ]] || fail "off: touched something it holds no record of"

# ---- all, and the manifest
new_home j enabled none enabled left always none
[[ $(run "$root/extras" status | tr '\n' ',') == "panel off,dock off," ]] || fail "status of all"
jq -e '.extras.available | map(select(.name == "dock")) | .[0] | .default == true and .label == "Dock instead of taskbar"
  and .summary == "Turns StartBar off and uses a dock at the bottom, as macOS does." and (.description | length) > 0' "$root/omalook.json" >/dev/null ||
  fail "omalook.json: the dock entry"

((failed == 0)) && echo "dock tests: ok"
exit "$failed"
