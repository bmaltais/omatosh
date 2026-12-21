#!/bin/bash
# Installs the Glassy themes into ~/.config/omarchy/themes. Safe to run again: that is also how
# you update. It does not switch theme; it prints the command that does. Needs no root.
set -eu

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest=$HOME/.config/omarchy/themes
state=${XDG_STATE_HOME:-$HOME/.local/state}/omatosh
marker=.omatosh

themes=()
for dir in "$here"/themes/*/; do
  themes+=("$(basename "$dir")")
done

# A folder with one of our names that is not ours is somebody's own theme: touch nothing.
for name in "${themes[@]}"; do
  if [[ -e $dest/$name && ! -f $dest/$name/$marker ]]; then
    echo "install: $dest/$name exists and is not an omatosh theme; not touching it." >&2
    echo "install: move or rename it, then run this again." >&2
    exit 1
  fi
done

mkdir -p "$dest"
stage=
trap '[[ -z $stage ]] || rm -rf "$stage"' EXIT
for name in "${themes[@]}"; do
  stage=$(mktemp -d "$dest/.$name.XXXXXX")
  chmod 755 "$stage"
  cp -R "$here/themes/$name/." "$stage/"
  cp "$here/lua/glassy.lua" "$stage/glassy.lua"
  echo "Installed by omatosh install.sh. Reinstalling replaces this folder; uninstall.sh removes it." >"$stage/$marker"
  rm -rf "${dest:?}/$name"
  mv "$stage" "$dest/$name"
  echo "installed $name"
done

# Remember the theme to go back to: the active one, unless it is a Glassy theme.
active=$(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || true)
if [[ -n $active && ! -f $dest/$active/$marker ]]; then
  mkdir -p "$state"
  echo "$active" >"$state/previous-theme"
fi

echo
echo "Switch with one of:"
for name in "${themes[@]}"; do
  echo "  omarchy theme set $name"
done
if [[ -n $active && -f $dest/$active/$marker ]]; then
  echo "$active is active: run 'omarchy theme set $active' again to load this update."
fi
