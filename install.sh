#!/bin/bash
# Installs the Glassy themes into ~/.config/omarchy/themes, and the settings panel (a shell plugin)
# into ~/.config/omarchy/plugins. Safe to run again: that is also how you update, and your settings
# file (~/.config/omatosh/glassy.conf) is never touched. It switches neither theme nor plugin; it
# prints the commands that do. Needs no root.
# --files-only prints no hints. Turning the panel, the dock and the menu bar on and off is ./extras (omalook uses it).
# Any other Omarchy theme can wear the look too: ./dress THEME makes macos-THEME (a dressed theme). ./accent (not an install
# flag) makes the accent follow the wallpaper, in the look's own themes and in dressed ones; a reinstall puts the colour you set
# back into the new theme files and brings the Lua module of the dressed themes up to date (./dress --refresh-modules).
set -eu

files_only=0
for arg in "$@"; do
  case $arg in
    --files-only) files_only=1 ;;
    *) echo "usage: install.sh [--files-only]" >&2; exit 1 ;;
  esac
done

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest=$HOME/.config/omarchy/themes
plugin_id=io.github.bmaltais.glassy
plugin_dest=$HOME/.config/omarchy/plugins/$plugin_id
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

if [[ -e $plugin_dest && ! -f $plugin_dest/$marker ]]; then
  echo "install: $plugin_dest exists and is not an omatosh plugin; not touching it." >&2
  echo "install: move or rename it, then run this again." >&2
  exit 1
fi

# The themes include the terminal files in ~/.config/omatosh, and foot stops at one that is missing:
# they exist before any theme does.
"$here/plugin/glassy-settings" sync

mkdir -p "$dest"
stage=
trap '[[ -z $stage ]] || rm -rf "$stage"' EXIT
for name in "${themes[@]}"; do
  stage=$(mktemp -d "$dest/.$name.XXXXXX")
  chmod 755 "$stage"
  cp -R "$here/themes/$name/." "$stage/"
  cp "$here/lua/glassy.lua" "$stage/glassy.lua"
  echo "Installed by omatosh install.sh. Reinstalling replaces this folder; uninstall.sh removes it." >"$stage/$marker"
  # The look ships no wallpapers (no backgrounds/ folder). An earlier version did: replacing the look's own folder whole also
  # removes the wallpapers it installed there, and nothing outside this folder.
  rm -rf "${dest:?}/$name"
  mv "$stage" "$dest/$name"
  echo "installed $name"
done

mkdir -p "$(dirname "$plugin_dest")"
stage=$(mktemp -d "$(dirname "$plugin_dest")/.$plugin_id.XXXXXX")
chmod 755 "$stage"
cp -R "$here/plugin/." "$stage/"
echo "Installed by omatosh install.sh. Reinstalling replaces this folder; uninstall.sh removes it." >"$stage/$marker"
rm -rf "${plugin_dest:?}"
mv "$stage" "$plugin_dest"
stage=
echo "installed the settings panel"

# An accent colour you set with ./accent survives the reinstall: it is written into the fresh theme files again.
if [[ -f $state/accent.json ]]; then
  "$here/accent" --reapply || echo "install: could not put your accent colour back; run ./accent --status, or ./accent --reset." >&2
fi

# The dressed themes carry their own copy of glassy.lua: bring them up to date with this checkout.
"$here/dress" --refresh-modules >/dev/null || echo "install: could not refresh the module of the dressed themes; run ./dress --refresh-modules" >&2

# Remember the theme to go back to: the active one, unless it is a Glassy theme.
active=$(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || true)
if [[ -n $active && ! -f $dest/$active/$marker ]]; then
  mkdir -p "$state"
  echo "$active" >"$state/previous-theme"
fi

if ((files_only)); then
  exit 0
fi

echo
echo "Turn on the settings panel (an icon on the bar; also: omarchy-shell io.github.bmaltais.glassy toggle):"
echo "  omarchy plugin enable $plugin_id --section right"
echo
echo "Turn StartBar off and use a dock at the bottom, as macOS does (omalook does this with the look):"
echo "  ./extras on dock"
echo
echo "Make the bar a macOS menu bar (slim, frosted, on top, a clock like Tue 23 Dec 14:05; omalook does this with the look):"
echo "  ./extras on menubar"
echo
echo "Switch with one of:"
for name in "${themes[@]}"; do
  echo "  omarchy theme set $name"
done
if [[ -n $active && -f $dest/$active/$marker ]]; then
  echo "$active is active: run 'omarchy theme set $active' again to load this update."
fi
