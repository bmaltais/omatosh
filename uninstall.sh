#!/bin/bash
# Removes the Glassy themes (and the themes ./dress made, macos-*) and the settings panel, puts the dock back as it was before
# `extras on dock` (StartBar enabled again if it was) and the bar as it was before `extras on menubar`, and nothing else. If a Glassy theme is active,
# switches back first to the theme that was active when you installed; if that fails, nothing is
# removed. Your settings file (~/.config/omatosh/glassy.conf) is kept.
set -eu

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest=$HOME/.config/omarchy/themes
plugin_id=io.github.bmaltais.glassy
plugin_dest=$HOME/.config/omarchy/plugins/$plugin_id
settings=$HOME/.config/omatosh
state=${XDG_STATE_HOME:-$HOME/.local/state}/omatosh
marker=.omatosh

ours=()
for dir in "$dest"/*/; do
  [[ -f $dir$marker ]] && ours+=("$(basename "$dir")")
done
active=$(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || true)
for name in "${ours[@]}"; do
  [[ $name == "$active" ]] || continue
  previous=$(cat "$state/previous-theme" 2>/dev/null || true)
  if [[ -z $previous ]]; then
    echo "uninstall: $active is active and no earlier theme is recorded." >&2
    echo "uninstall: pick another theme with 'omarchy theme set', then run this again. Nothing removed." >&2
    exit 1
  fi
  if ! omarchy theme set "$previous"; then
    echo "uninstall: could not switch back to $previous. Nothing removed." >&2
    echo "uninstall: switch to another theme yourself, then run this again." >&2
    exit 1
  fi
  echo "switched back to $previous"
done

for name in "${ours[@]}"; do
  rm -rf "${dest:?}/$name"
  echo "removed $name"
done
((${#ours[@]} > 0)) || echo "uninstall: no omatosh themes in $dest"
rm -f "$state/previous-theme" "$state/accent.json" # the themes, with the accent written in them, are gone
rmdir "$state" 2>/dev/null || true

# The extras off: the settings panel is disabled and the dock (StartBar, Omarchy's dock) and the bar are put back as remembered. The
# shell may not be running; then they stay remembered for ./extras off dock and ./extras off menubar, and the rest goes on.
"$here/extras" off all || echo "uninstall: not everything was put back (see above); run ./extras off all when the shell runs." >&2
rmdir "$state" 2>/dev/null || true
if [[ -f $plugin_dest/$marker ]]; then
  rm -rf "${plugin_dest:?}"
  echo "removed the settings panel"
fi

# The terminal files the themes included. The settings file stays.
for name in "${ours[@]}"; do
  rm -f "$settings/foot-$name.ini" "$settings/ghostty-$name.conf"
done
rm -f "$settings"/foot-glassy.ini "$settings"/foot-glassy-light.ini "$settings"/ghostty-glassy.conf "$settings"/ghostty-glassy-light.conf
if [[ -f $settings/glassy.conf ]]; then
  echo "kept your settings: $settings/glassy.conf (delete it to forget them)"
else
  rmdir "$settings" 2>/dev/null || true
fi
