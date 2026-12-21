#!/bin/bash
# A private Hyprland, inside a headless sway, with its own HOME and runtime folder, so no Omarchy
# command or input ever reaches the real desktop. Installs the themes, applies one, runs a
# scenario that looks around and takes screenshots, and always tears everything down.
#
#   tests/session.sh THEME SCENARIO OUTDIR [SCENARIO ARGS...]
#     THEME     glassy | glassy-light | any theme in /usr/share/omarchy/themes (stock look)
#     SCENARIO  a bash file (tests/look.sh, tests/behave.sh) that is sourced once the session is up
#     OUTDIR    screenshots and logs go here
#
# What a scenario can use: n CMD (run in the session, T=seconds, default 20), launch CMD (same, in the
# background, stopped at teardown), hc ARGS (hyprctl), shot NAME, vp VERB ARGS (virtual pointer, see
# vptr.c), use_theme NAME (apply and reload).
# shellcheck disable=SC2329  # the helpers are used by the scenarios
set -u

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/.." && pwd)
theme=${1:?theme} scenario=${2:?scenario} out=${3:?outdir}
shift 3
mkdir -p "$out"
out=$(cd "$out" && pwd)

# The runtime folder holds a socket path, which has a short limit: a short name directly under /tmp.
RT=$(mktemp -d /tmp/omasess.XXXXXX)
H=$RT/h
OMARCHY=/usr/share/omarchy
sway_pid=
pids=()

teardown() {
  local pid
  for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null; done
  [[ -z $sway_pid ]] || kill "$sway_pid" 2>/dev/null
  # Hyprland is sway's client and goes with it; make sure, but only a Hyprland that lives in our folder.
  for pid in $hypr_pid; do
    if tr '\0' '\n' <"/proc/$pid/environ" 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$RT"; then kill "$pid" 2>/dev/null; fi
  done
  sleep 1
  [[ ! -f $RT/hypr.log ]] || cp "$RT/hypr.log" "$out/hypr.log"
  [[ ! -f $RT/sway.log ]] || cp "$RT/sway.log" "$out/sway.log"
  [[ ! -f $RT/clients.log ]] || cp "$RT/clients.log" "$out/clients.log"
  rm -rf "$RT"
}
hypr_pid=
trap teardown EXIT
trap 'exit 130' INT TERM

# --- helpers for the scenario
base_env=(PATH="$RT:$OMARCHY/bin:/usr/bin" HOME="$H" XDG_RUNTIME_DIR="$RT" LANG=C.UTF-8 OMARCHY_PATH="$OMARCHY")
session_env() {
  local sig wd
  sig=$(find "$RT/hypr" -mindepth 1 -maxdepth 1 -printf '%T@ %f\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2)
  wd=$(find "$RT" -maxdepth 1 -name 'wayland-[0-9]*' ! -name '*.lock' -printf '%f\n' | sort -V | tail -1)
  printf '%s\n' "${base_env[@]}" HYPRLAND_INSTANCE_SIGNATURE="$sig" WAYLAND_DISPLAY="$RT/$wd" DEVKIT_ONLY_SOCKET_UNDER="$RT"
}
n() { local e; mapfile -t e < <(session_env); env -i "${e[@]}" timeout "${T:-20}" "$@"; }
launch() { T=${T:-600} n "$@" >>"$RT/clients.log" 2>&1 & pids+=("$!"); }
hc() { n hyprctl "$@"; }
shot() { n grim "$out/$1.png"; }
vp() { n vptr "$@"; }
# The size a click is given is the output's: the session's monitor is 1600x1000.
W=1600 HGT=1000

use_theme() {
  env -i "${base_env[@]}" OMARCHY_THEME_HEADLESS=1 timeout 60 omarchy-theme-set "$1" >"$RT/theme-set.log" 2>&1 || { cat "$RT/theme-set.log"; return 1; }
  [[ ! -d $RT/hypr ]] || hc reload >/dev/null
  sleep 2
}

# --- build the tools
read -ra wl <<<"$(pkg-config --cflags --libs wayland-client)"
gcc -O2 -shared -fPIC -o "$RT/shim.so" "$here/shim.c" "${wl[@]}" || exit 1
wayland-scanner client-header "$here/wlr-virtual-pointer-unstable-v1.xml" "$RT/wlr-vp.h"
wayland-scanner private-code "$here/wlr-virtual-pointer-unstable-v1.xml" "$RT/wlr-vp.c"
sed 's|"wlr-virtual-pointer-unstable-v1-client-protocol.h"|"wlr-vp.h"|' "$here/vptr.c" >"$RT/vptr.c"
gcc -O2 -I"$RT" -o "$RT/vptr" "$RT/vptr.c" "$RT/wlr-vp.c" "${wl[@]}" || exit 1

# --- OMATOSH_VARIANT: Omarchy with something changed under it, to see that Glassy leaves stock behaviour
#   renamed   workspace-modes' apply is called finish (as an Omarchy refactor might)
#   noplugin  the titlebar plugin is not installed
# The copy lives in our folder; /usr/share/omarchy is never touched.
if [[ -n ${OMATOSH_VARIANT:-} ]]; then
  mkdir -p "$RT/om"
  for entry in "$OMARCHY"/*; do [[ $(basename "$entry") == default ]] || ln -s "$entry" "$RT/om/"; done
  cp -R "$OMARCHY/default" "$RT/om/default"
  modes=$RT/om/default/hypr/workspace-modes.lua
  case $OMATOSH_VARIANT in
    renamed)
      sed -i 's/^function M.apply()/function M.finish()/' "$modes"
      sed -i 's/workspace_modes.apply()/workspace_modes.finish()/' "$RT/om/default/hypr/workspace-layouts.lua" ;;
    noplugin)
      sed -i 's|^local TITLEBARS = .*|local TITLEBARS = "/nonexistent/titlebars.so"|' "$modes" ;;
    *) echo "session: unknown OMATOSH_VARIANT $OMATOSH_VARIANT"; exit 1 ;;
  esac
  OMARCHY=$RT/om
  base_env=(PATH="$RT:$OMARCHY/bin:/usr/bin" HOME="$H" XDG_RUNTIME_DIR="$RT" LANG=C.UTF-8 OMARCHY_PATH="$OMARCHY")
fi

# --- the scratch home: Omarchy's own terminal configs, floating workspaces, the stubbed autostart
mkdir -p "$H/.config/hypr" "$H/.config/foot" "$H/.config/ghostty" "$H/.config/folio" \
  "$H/.local/state/omarchy/current" "$H/.local/state/omarchy/workspace-layouts" "$H/.local/state/omarchy/toggles/hypr"
cp "$OMARCHY/config/foot/foot.ini" "$H/.config/foot/"
cp "$OMARCHY/config/ghostty/config" "$H/.config/ghostty/"
printf '[General]\nviewMode=columns\nzoom=1\n' >"$H/.config/folio/folio.conf"
echo 'o.workspace_mode({ default = "floating" })' >"$H/.local/state/omarchy/workspace-layouts/default.lua"
cat >"$H/.config/hypr/hyprland.lua" <<LUA
dofile("$OMARCHY/default/hypr/bootstrap.lua")
package.loaded["default.hypr.autostart"] = true -- the one departure from the stock load order: start no desktop services
require("default.hypr.omarchy")
require("default.hypr.toggles")
hl.monitor({ output = "", mode = "1600x1000@60", position = "0x0", scale = 1 })
LUA

env -i "${base_env[@]}" "$root/install.sh" >"$out/install.log" 2>&1 || { cat "$out/install.log"; exit 1; }
if [[ -d $H/.config/omarchy/themes/$theme || -d $OMARCHY/themes/$theme ]]; then
  use_theme "$theme" || exit 1
fi
wallpaper=$(readlink -f "$H/.local/state/omarchy/current/background")

# --- start sway (headless), and Hyprland as its client
cat >"$RT/sway.conf" <<CONF
output HEADLESS-1 resolution ${W}x${HGT}
default_border none
exec env -u DISPLAY LD_PRELOAD=$RT/shim.so Hyprland --config $H/.config/hypr/hyprland.lua > $RT/hypr.log 2>&1
CONF
env -i "${base_env[@]}" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 \
  HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_TARGET=1 HYPRLAND_NO_CRASHREPORTER=1 \
  timeout -k 5 900 sway --unsupported-gpu -c "$RT/sway.conf" >"$RT/sway.log" 2>&1 &
sway_pid=$!

for _ in $(seq 60); do
  sleep 0.5
  hc version >/dev/null 2>&1 && break
done
hc version >/dev/null 2>&1 || { echo "session: Hyprland did not come up"; tail -20 "$RT/hypr.log" "$RT/sway.log"; exit 1; }
hypr_pid=$(hc -j instances 2>/dev/null | grep -o '"pid": *[0-9]*' | grep -o '[0-9]*' | head -1)
[[ -z $wallpaper || ! -f $wallpaper ]] || launch env OMATOSH_WALLPAPER="$wallpaper" quickshell -p "$here/wallpaper.qml"
sleep 3

# shellcheck disable=SC1090
source "$scenario" "$@"
status=$?
exit "$status"
