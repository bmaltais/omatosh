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
# OMATOSH_SHELL=1 also runs the real Omarchy shell (bar and plugins) in the session: see start_shell below.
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
  [[ ! -f $RT/guard.log ]] || cp "$RT/guard.log" "$out/guard.log"
  rm -rf "$RT"
}
hypr_pid=
trap teardown EXIT
trap 'exit 130' INT TERM

# --- helpers for the scenario
base_env=(PATH="$RT/guard:$RT:$OMARCHY/bin:/usr/bin" HOME="$H" XDG_RUNTIME_DIR="$RT" LANG=C.UTF-8 OMARCHY_PATH="$OMARCHY")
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
key() { n wtype -s 200 -k "$1"; }  # key Down; key l (wtype is a keyboard that exists for one command: the first key needs a moment)
# The size a click is given is the output's: the session's monitor is 1600x1000.
W=1600 HGT=1000

use_theme() {
  env -i "${base_env[@]}" OMARCHY_THEME_HEADLESS=1 timeout 60 omarchy-theme-set "$1" >"$RT/theme-set.log" 2>&1 || { cat "$RT/theme-set.log"; return 1; }
  [[ ! -d $RT/hypr ]] || hc reload >/dev/null
  sleep 1
}

# --- the guard: the session shares your user, your systemd and your system bus, so a click on a power,
# lock or sign-out button would act on the real machine. Stand-ins for those commands come first on the
# session's PATH and refuse (they log the attempt to $RT/guard.log, which the teardown copies out).
mkdir -p "$RT/guard"
for name in omarchy-system omarchy-system-lock omarchy-system-sleep-lock omarchy-system-lid-close omarchy-system-factory-reset \
  poweroff reboot shutdown halt hyprlock uwsm; do
  printf '#!/bin/bash\necho "%s $*" >>"%s/guard.log"\necho "test session: %s refused" >&2\nexit 1\n' "$name" "$RT" "$name" >"$RT/guard/$name"
  chmod +x "$RT/guard/$name"
done
for name in systemctl loginctl; do
  real=$(command -v "$name" || echo "/usr/bin/$name")
  # shellcheck disable=SC2016  # the stand-in's own $@ and $a
  printf '#!/bin/bash\nfor a in "$@"; do\n  case $a in poweroff|reboot|suspend|hibernate|hybrid-sleep|halt|kexec|exit|isolate|lock-session|lock-sessions|unlock-session|terminate-session|terminate-user|kill-session|kill-user)\n    echo "%s $*" >>"%s/guard.log"; echo "test session: %s refused" >&2; exit 1 ;; esac\ndone\nexec %s "$@"\n' "$name" "$RT" "$name" "$real" >"$RT/guard/$name"
  chmod +x "$RT/guard/$name"
done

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
  base_env=(PATH="$RT/guard:$RT:$OMARCHY/bin:/usr/bin" HOME="$H" XDG_RUNTIME_DIR="$RT" LANG=C.UTF-8 OMARCHY_PATH="$OMARCHY")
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
# The look ships no wallpaper, so the session draws its own backdrop: a seeded plasma, with bright and dark parts and
# enough detail for the blur to show. Without ImageMagick the session shows whatever the theme set linked.
wallpaper=$(readlink -f "$H/.local/state/omarchy/current/background")
if command -v magick >/dev/null && magick -seed 7 -size "${W}x${HGT}" plasma:fractal "$RT/backdrop.png" 2>/dev/null; then
  wallpaper=$RT/backdrop.png
fi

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

# --- the Omarchy shell, when the scenario needs it: the bar with the clock and whatever PLUGINS lists,
# and none of the services that act on the machine or the session (idle, lock, polkit, power and so on).
# The shell answers `omarchy-shell` on a socket in $RT, so the real shell is never reached. It runs with
# OMARCHY_THEME_HEADLESS=1, so a theme switch from its panel skips the retints that signal every foot and
# Ghostty of your user (and the Hyprland reload: a scenario does that itself).
start_shell() { # start_shell [PLUGIN-ID ...]: those plugins are enabled from the start
  local ids=("$@") listed disabled
  # A pointer that stays, so the shell's Qt windows get the events of the pointers that come and go (see vptr.c, hold).
  launch vptr hold 0 0 "$W" "$HGT"
  launch wtype -s 600000  # and a keyboard that stays, for the same reason
  disabled='["omarchy.agents","omarchy.background","omarchy.battery","omarchy.dock","omarchy.idle","omarchy.local-models","omarchy.lock","omarchy.media","omarchy.nightlight","omarchy.notifications","omarchy.polkit","omarchy.remote-session","omarchy.system-update","omarchy.voice","omarchy.reminders","omarchy.clipboard","omarchy.emojis","omarchy.image-picker","omarchy.osd"]'
  listed=$(printf '%s\n' "${ids[@]}" | jq -R 'select(. != "") | {id: .}' | jq -s .)
  jq -n --argjson plugins "$listed" --argjson disabled "$disabled" '{version: 1, disabledPlugins: $disabled, plugins: $plugins,
    bar: {position: "top", background: "glassy", layout: {left: [], center: [{id: "omarchy.clock"}], right: [($plugins[] | {id: .id})]}}}' \
    >"$H/.config/omarchy/shell.json"
  launch env OMARCHY_THEME_HEADLESS=1 QS_DISABLE_FILE_WATCHER=1 QS_NO_RELOAD_POPUP=1 quickshell -n -p "$OMARCHY/shell"
  for _ in $(seq 40); do
    sleep 0.5
    [[ $(n omarchy-shell shell ping 2>/dev/null) == *pong* || $(n omarchy-shell shell ping 2>/dev/null) == *ok* ]] && return 0
  done
  echo "session: the Omarchy shell did not come up"; tail -20 "$RT/clients.log"; return 1
}

# shellcheck disable=SC1090
source "$scenario" "$@"
status=$?
exit "$status"
