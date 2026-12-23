#!/bin/bash
# ./extras on|off|status dock and uninstall.sh, in scratch homes with a stub `omarchy` (and `omarchy-shell`): nothing outside a
# temporary folder is read or written, and the real `omarchy` never runs. The stub keeps the plugin states and the dock's
# settings in files of the scratch home, records every call, and (like the real shell) deletes a plugin's entry in shell.json
# when it is disabled and writes a bare one when it is enabled. Prints a FAIL line per problem; exits 1 on any.
# scripts/check runs it.
# shellcheck disable=SC2016 # $id and $e are jq variables
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

mkdir -p "$scratch/bin"
cat >"$scratch/bin/omarchy" <<'STUB'
#!/bin/bash
# stub of the shell's plugin registry: Omarchy's dock plugin state in $HOME/dock-plugin, the installed third-party plugins in
# $HOME/installed, and a third-party plugin is enabled when its entry is in plugins[] of shell.json, as in PluginRegistry.qml:
# disable removes the entry, enable writes a bare {id}. $HOME/memory.json is the shell's own copy of the config.
# Dock settings in $HOME/dock-KEY; every call in $HOME/calls.
echo "omarchy $*" >>"$HOME/calls"
cfg=$HOME/.config/omarchy/shell.json
write_cfg() { cat "$cfg.new" >"$cfg" && rm -f "$cfg.new" && cp "$cfg" "$HOME/memory.json"; } # keeps the file's mode and link
case "$1 $2" in
  "plugin list")
    [[ -z ${STUB_NO_SHELL:-} ]] || exit 1
    echo "ID STATE SOURCE KINDS NAME"
    echo "omarchy.dock $(cat "$HOME/dock-plugin") first-party service Dock"
    while read -r id; do
      if jq -e --arg id "$id" '[.plugins[] | select(type == "object" and .id == $id)] | length > 0' "$cfg" >/dev/null 2>&1; then st=enabled; else st=disabled; fi
      echo "$id $st third-party service $id"
    done <"$HOME/installed" ;;
  "plugin enable" | "plugin disable")
    if [[ $3 == omarchy.dock ]]; then echo "${2}d" >"$HOME/dock-plugin"; exit 0; fi
    grep -qx "$3" "$HOME/installed" || exit 1
    if [[ $2 == enable ]]; then
      jq --arg id "$3" 'if any(.plugins[]; type == "object" and .id == $id) then . else .plugins += [{id: $id}] end' "$cfg" >"$cfg.new"
    else
      jq --arg id "$3" '.plugins |= map(select(type != "object" or .id != $id))' "$cfg" >"$cfg.new"
    fi
    write_cfg ;;
  "dock position" | "dock visibility" | "dock background")
    if (($# == 2)); then cat "$HOME/dock-$2"; else echo "$3" >"$HOME/dock-$2"; fi ;;
  *) exit 2 ;;
esac
STUB
cat >"$scratch/bin/omarchy-shell" <<'STUB'
#!/bin/bash
# stub: reloadConfig makes the shell read shell.json, except that while $HOME/late holds a number above 0 it writes its own
# (older) copy over the file instead, once per call: the race of a shell that saves its config after our edit.
echo "omarchy-shell $*" >>"$HOME/calls"
cfg=$HOME/.config/omarchy/shell.json
if [[ $* == *reloadConfig* ]]; then
  late=$(cat "$HOME/late" 2>/dev/null || echo 0)
  if ((late > 0)); then echo $((late - 1)) >"$HOME/late"; cat "$HOME/memory.json" >"$cfg"; else cp "$cfg" "$HOME/memory.json"; fi
fi
STUB
chmod +x "$scratch"/bin/*

bar=io.github.bmaltais.startbar
sdock=io.github.bmaltais.startdock
mine='{"id":"io.github.bmaltais.startbar","alignment":"center","pins":["google-chrome"]}'

# new_home NAME STARTBAR-STATE|none STARTDOCK-STATE|none DOCK-PLUGIN-STATE POSITION VISIBILITY BACKGROUND
new_home() {
  home=$scratch/$1
  mkdir -p "$home/.config/omarchy"
  : >"$home/installed"
  echo '{"version":1,"plugins":[{"id":"other"}]}' >"$home/.config/omarchy/shell.json"
  if [[ $2 != none ]]; then echo "$bar" >>"$home/installed"; fi
  if [[ $3 != none ]]; then echo "$sdock" >>"$home/installed"; fi
  if [[ $2 == enabled ]]; then edit_cfg --argjson e "$mine" '.plugins += [$e]'; fi
  if [[ $3 == enabled ]]; then edit_cfg --arg id "$sdock" '.plugins += [{id: $id}]'; fi
  echo "$4" >"$home/dock-plugin"
  echo "$5" >"$home/dock-position"; echo "$6" >"$home/dock-visibility"; echo "$7" >"$home/dock-background"
  cp "$home/.config/omarchy/shell.json" "$home/memory.json"
}
# edit_cfg JQ-ARGS...: the owner (or the shell) changes shell.json; the shell's own copy follows
edit_cfg() {
  local cfg=$home/.config/omarchy/shell.json
  jq "$@" "$cfg" >"$cfg.new" && cat "$cfg.new" >"$cfg" && rm -f "$cfg.new" && cp "$cfg" "$home/memory.json"
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 OMATOSH_DOCK_POLLS=2 "$@"; }
state() { # the plugin's state in the stub: enabled, disabled, or nothing when it is not installed
  if [[ $1 == omarchy.dock ]]; then cat "$home/dock-plugin"; return; fi
  grep -qx "$1" "$home/installed" || return 0
  if [[ $(entry "$1") == null ]]; then echo disabled; else echo enabled; fi
}
dock() { echo "$(cat "$home/dock-position") $(cat "$home/dock-visibility") $(cat "$home/dock-background")"; }
entry() { jq -cS --arg id "${1:-$bar}" '[.plugins[] | select(.id == $id)] | first // null' "$home/.config/omarchy/shell.json"; }
mine_s=$(jq -cS . <<<"$mine")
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
[[ $(entry) == "$mine_s" ]] || fail "off: StartBar's settings are not back: $(entry)"
[[ ! -e $home/$record && ! -d $home/.local/state/omatosh ]] || fail "off: kept the record"
[[ $(run "$root/extras" status dock) == "dock off" ]] || fail "status after off"
n=$(wc -l <"$home/calls")
run "$root/extras" off dock >/dev/null 2>&1 || fail "off with nothing remembered failed"
[[ $(wc -l <"$home/calls") == "$n" ]] || fail "off with nothing remembered called omarchy"

# ---- uninstall restores (the look is installed first, so uninstall has something to remove)
run "$root/install.sh" --files-only >/dev/null 2>&1 || fail "install --files-only failed"
run "$root/extras" on dock >/dev/null 2>&1
run "$root/uninstall.sh" >/dev/null 2>&1 || fail "uninstall failed"
[[ $(state $bar) == enabled && $(state omarchy.dock) == disabled && $(dock) == "left always none" && $(entry) == "$mine_s" ]] || fail "uninstall: did not put the dock and StartBar back"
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

# ---- the owner enabled StartBar again by hand meanwhile: what they set up stays, the rest of the old entry comes back
new_home e enabled none enabled left always none
run "$root/extras" on dock >/dev/null 2>&1
run omarchy plugin enable $bar
edit_cfg --arg id "$bar" '(.plugins[] | select(.id == $id)) += {alignment: "left"}'
run "$root/extras" off dock >/dev/null 2>&1 || fail "off: failed with StartBar enabled by hand"
[[ $(entry | jq -r .alignment) == left && $(entry | jq -c .pins) == '["google-chrome"]' ]] || fail "off: the owner's alignment lost, or the old pins not back: $(entry)"

# ---- StartDock installed: it is the dock, Omarchy's dock goes off
new_home f enabled disabled enabled left first-app none
run "$root/extras" on dock >/dev/null 2>&1 || fail "on: failed with StartDock"
[[ $(state $bar) == disabled && $(state $sdock) == enabled ]] || fail "StartDock: StartBar not off or StartDock not on"
[[ $(cat "$home/dock-visibility") == off && $(cat "$home/dock-position") == left ]] || fail "StartDock: Omarchy's dock is not just turned off: $(dock)"
[[ $(run "$root/extras" status dock) == "dock on ours" ]] || fail "StartDock: status"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off: failed with StartDock"
[[ $(state $bar) == enabled && $(state $sdock) == disabled && $(dock) == "left first-app none" && $(entry) == "$mine_s" ]] || fail "StartDock: off did not put everything back"
# StartDock already enabled by the owner stays enabled
new_home g enabled enabled enabled left first-app none
run "$root/extras" on dock >/dev/null 2>&1
grep -q "plugin enable $sdock" "$home/calls" && fail "StartDock already on: enabled again"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $sdock) == enabled ]] || fail "off: turned off a StartDock that was on before"
# StartDock installed after the first on: off turns it off again
new_home h enabled none enabled left first-app none
run "$root/extras" on dock >/dev/null 2>&1
echo "$sdock" >>"$home/installed"
run "$root/extras" on dock >/dev/null 2>&1
[[ $(state $sdock) == enabled ]] || fail "StartDock installed later: not enabled by the second on"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $sdock) == disabled && $(dock) == "left first-app none" ]] || fail "StartDock installed later: off"

# ---- status without a record: on when it already looks like this, and nobody's record
new_home i disabled none enabled bottom always glassy
[[ $(run "$root/extras" status dock) == "dock on" ]] || fail "status: not 'on' for a dock the owner set up"
run "$root/extras" off dock >/dev/null 2>&1
[[ $(state $bar) == disabled && $(dock) == "bottom always glassy" ]] || fail "off: touched something it holds no record of"

# ---- the shell never keeps our edit (B1): off says so, exits 1 and keeps the record; the retry works
new_home k enabled none disabled left always none
run "$root/extras" on dock >/dev/null 2>&1
echo 99 >"$home/late"
run "$root/extras" off dock >"$scratch/out" 2>&1 && fail "off: succeeded although the shell overwrote StartBar's settings every time"
[[ -f $home/$record ]] || fail "off: deleted the record although StartBar's settings are not back"
grep -q "back as they were" "$scratch/out" && fail "off: said everything is back"
grep -q "./extras off dock" "$scratch/out" || fail "off: did not say how to retry"
[[ $(jq -c '.startbar.entry' "$home/$record") == "$mine" ]] || fail "off: the record lost StartBar's settings"
rm -f "$home/late"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off: the retry failed"
[[ $(entry) == "$mine_s" && $(state $bar) == enabled && ! -e $home/$record ]] || fail "off: the retry did not put StartBar back and forget the record"

# ---- the shell overwrites our edit twice, then keeps it (B2): restored within the tries
new_home l enabled none disabled left always none
run "$root/extras" on dock >/dev/null 2>&1
echo 2 >"$home/late"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off: did not get past two overwrites by the shell"
[[ $(entry) == "$mine_s" && ! -e $home/$record && $(cat "$home/late") == 0 ]] || fail "off: StartBar's settings not back after two overwrites"

# ---- StartBar is not installed at off time: the record stays, a retry after the install works
new_home m enabled none disabled left always none
run "$root/extras" on dock >/dev/null 2>&1
: >"$home/installed"
run "$root/extras" off dock >"$scratch/out" 2>&1 && fail "off: succeeded with StartBar not installed"
[[ -f $home/$record ]] || fail "off: deleted the record with StartBar not installed"
grep -q "not installed" "$scratch/out" || fail "off: did not say StartBar is missing"
echo "$bar" >"$home/installed"
run "$root/extras" off dock >/dev/null 2>&1 || fail "off: failed after StartBar came back"
[[ $(entry) == "$mine_s" && ! -e $home/$record ]] || fail "off: not restored after StartBar came back"

# ---- a stale record (B3): an off did not finish, the owner changes pins, on and off again: the newest pins win
new_home n enabled none disabled left always none
run "$root/extras" on dock >/dev/null 2>&1
echo 99 >"$home/late"
run "$root/extras" off dock >/dev/null 2>&1 && fail "stale: the first off should not finish"
rm -f "$home/late"
run omarchy plugin enable $bar
edit_cfg --arg id "$bar" '(.plugins[] | select(.id == $id)) += {pins: ["newest"]}'
run "$root/extras" on dock >/dev/null 2>&1 || fail "stale: on failed"
[[ $(state $bar) == disabled ]] || fail "stale: StartBar not off after on"
[[ $(jq -r '.dock.position' "$home/$record") == left ]] || fail "stale: on changed the remembered dock settings"
run "$root/extras" off dock >/dev/null 2>&1 || fail "stale: off failed"
[[ $(entry | jq -c .pins) == '["newest"]' && $(entry | jq -r .alignment) == center ]] || fail "stale: the old record won over the owner's newer pins: $(entry)"

# ---- shell.json keeps its mode (0640, not the 0600 a temporary file gets) and stays a link
new_home o enabled none disabled left always none
chmod 640 "$home/.config/omarchy/shell.json"
run "$root/extras" on dock >/dev/null 2>&1; run "$root/extras" off dock >/dev/null 2>&1
[[ $(stat -c %a "$home/.config/omarchy/shell.json") == 640 && $(entry) == "$mine_s" ]] || fail "mode: shell.json is not 0640 after off"
new_home p enabled none disabled left always none
mkdir -p "$home/real" && mv "$home/.config/omarchy/shell.json" "$home/real/shell.json" && ln -s "$home/real/shell.json" "$home/.config/omarchy/shell.json"
chmod 640 "$home/real/shell.json"
run "$root/extras" on dock >/dev/null 2>&1; run "$root/extras" off dock >/dev/null 2>&1
[[ -L $home/.config/omarchy/shell.json && $(stat -c %a "$home/real/shell.json") == 640 && $(entry) == "$mine_s" ]] || fail "link: shell.json is no longer a link to a 0640 file with StartBar's settings"
for f in "$home/real"/shell.json.* "$home/.config/omarchy"/shell.json.*; do [[ ! -e $f ]] || fail "link: left a temporary file $f"; done

# ---- a damaged record: said plainly, nothing changes
new_home q enabled none disabled left always none
run "$root/extras" on dock >/dev/null 2>&1
echo garbage >"$home/$record"
run "$root/extras" off dock >"$scratch/out" 2>&1 && fail "damaged: off succeeded"
grep -q "damaged" "$scratch/out" || fail "damaged: off did not say so"
run "$root/extras" on dock >"$scratch/out" 2>&1 && fail "damaged: on succeeded"
grep -q "damaged" "$scratch/out" || fail "damaged: on did not say so"
[[ $(cat "$home/$record") == garbage ]] || fail "damaged: the record was overwritten"

# ---- all, and the manifest
new_home j enabled none enabled left always none
[[ $(run "$root/extras" status | tr '\n' ',') == "panel off,dock off,menubar off," ]] || fail "status of all"
jq -e '.extras.available | map(select(.name == "dock")) | .[0] | .default == true and .label == "Dock instead of taskbar"
  and .summary == "Turns StartBar off and uses a dock at the bottom, as macOS does." and (.description | length) > 0' "$root/omalook.json" >/dev/null ||
  fail "omalook.json: the dock entry"

((failed == 0)) && echo "dock tests: ok"
exit "$failed"
