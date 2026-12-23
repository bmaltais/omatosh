#!/bin/bash
# ./extras and install.sh --files-only in scratch homes with stub `omarchy` and `omarchy-shell`: nothing outside a
# temporary folder is read or written. Prints a FAIL line per problem; exits 1 on any. scripts/check runs it.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

id=io.github.bmaltais.glassy
mkdir -p "$scratch/bin"
cat >"$scratch/bin/omarchy" <<'STUB'
#!/bin/bash
# stub: records the call; `plugin enable` fails when STUB_FAIL is set and marks the plugin enabled otherwise
echo "omarchy $*" >>"$HOME/calls"
case "$1 $2" in
  "plugin enable") [[ -z ${STUB_FAIL:-} ]] && touch "$HOME/enabled" ;;
  "plugin disable") rm -f "$HOME/enabled" ;;
  *) exit 2 ;;
esac
STUB
cat >"$scratch/bin/omarchy-shell" <<'STUB'
#!/bin/bash
echo "omarchy-shell $*" >>"$HOME/calls"
if [[ $1 == shell && $2 == listPlugins ]]; then
  if [[ -f $HOME/enabled ]]; then echo '[{"id":"io.github.bmaltais.glassy","enabled":true}]'; else echo '[{"id":"io.github.bmaltais.glassy","enabled":false}]'; fi
fi
STUB
chmod +x "$scratch"/bin/*

new_home() {
  home=$scratch/$1
  plugin=$home/.config/omarchy/plugins/$id
  themes=$home/.config/omarchy/themes
  mkdir -p "$home/.local/state/omarchy/current"
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 "$@"; }

new_home a tokyo-night
echo tokyo-night >"$home/.local/state/omarchy/current/theme.name"
[[ $(run "$root/extras" status panel) == "panel off" ]] || fail "status: not off in a fresh home"
run "$root/extras" on panel >/dev/null 2>&1 && fail "on: succeeded with the plugin not installed"
run "$root/install.sh" --files-only >"$scratch/out" 2>&1 || fail "install --files-only failed"
[[ -f $themes/glassy/.omatosh && -f $plugin/.omatosh ]] || fail "--files-only: themes or plugin missing"
[[ $(cat "$home/.local/state/omatosh/previous-theme") == tokyo-night ]] || fail "--files-only: previous theme not recorded"
grep -q 'omarchy plugin enable' "$scratch/out" && fail "--files-only: printed the enable hint"
[[ ! -e $home/calls ]] || fail "--files-only: called omarchy"
run "$root/install.sh" >"$scratch/out" 2>&1 || fail "install failed"
grep -q "omarchy plugin enable $id --section right" "$scratch/out" || fail "install: lost the enable hint"

run "$root/extras" on panel >/dev/null 2>&1 || fail "extras on panel failed"
grep -qx "omarchy plugin enable $id --section right" "$home/calls" || fail "on: did not enable the plugin"
grep -qx "omarchy-shell -q shell rescanPlugins" "$home/calls" || fail "on: did not ask the shell to rescan"
[[ $(run "$root/extras" status panel) == "panel on ours" ]] || fail "status after on"
run "$root/extras" off all >/dev/null 2>&1 || fail "extras off all failed"
[[ $(run "$root/extras" status panel) == "panel off" ]] || fail "status after off"
[[ -f $plugin/.omatosh && -f $themes/glassy/.omatosh ]] || fail "off: removed files"
run STUB_FAIL=1 "$root/extras" on panel >"$scratch/out" 2>&1 && fail "on: succeeded although enabling failed"
grep -q "omarchy plugin enable $id" "$scratch/out" || fail "on: no command to run later"

# previous-theme: what install.sh recorded
[[ $(run "$root/extras" previous-theme) == tokyo-night ]] || fail "previous-theme: $(run "$root/extras" previous-theme), not tokyo-night"

# uninstall still disables and removes the plugin
run "$root/extras" on panel >/dev/null 2>&1
run "$root/uninstall.sh" >/dev/null 2>&1 || fail "uninstall failed"
[[ ! -e $plugin ]] || fail "uninstall: left the plugin"
grep -qx "omarchy plugin disable $id" "$home/calls" || fail "uninstall: did not disable the plugin"

# a plugin folder that is not ours: refuse, touch nothing
new_home b
mkdir -p "$plugin" && echo mine >"$plugin/manifest.json"
run "$root/extras" on panel >/dev/null 2>&1 && fail "on: used a foreign plugin folder"
run "$root/extras" check panel >/dev/null 2>&1 && fail "check: accepted a foreign plugin folder"
run "$root/extras" off panel >/dev/null 2>&1
[[ $(cat "$plugin/manifest.json") == mine && ! -e $home/calls ]] || fail "off: touched a foreign plugin folder"
run "$root/extras" on bogus >/dev/null 2>&1 && fail "on: accepted an unknown extra"
run "$root/install.sh" --bogus >/dev/null 2>&1 && fail "install: accepted an unknown flag"

((failed == 0)) && echo "extras tests: ok"
exit "$failed"
