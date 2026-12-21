#!/bin/bash
# Removes the Glassy themes, and nothing else. If one is active, switches back first to the
# theme that was active when you installed; if that fails, nothing is removed.
set -eu

dest=$HOME/.config/omarchy/themes
state=${XDG_STATE_HOME:-$HOME/.local/state}/omatosh
marker=.omatosh

ours=()
for dir in "$dest"/*/; do
  [[ -f $dir$marker ]] && ours+=("$(basename "$dir")")
done
if ((${#ours[@]} == 0)); then
  echo "uninstall: no omatosh themes in $dest"
  exit 0
fi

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
rm -f "$state/previous-theme"
rmdir "$state" 2>/dev/null || true
