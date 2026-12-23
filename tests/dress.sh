#!/bin/bash
# ./dress (omatosh: the macOS look) in scratch homes, on fixture themes the test writes itself, with stub `omarchy` commands that fail the test if they
# are called (the --install tests use a recording stub of their own): nothing outside a temporary folder is read or written, and Omarchy itself is never run (only its template
# renderer, to compare the terminal files). Prints a FAIL line per problem; exits 1 on any. scripts/check runs it.
# The colour rules themselves are tested by tests/dress_test.py.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

# The manifest tells omalook that this look dresses (`omalook dress`, `omalook accent`): the two commands exist and run
[[ $(jq -c '.dress' "$root/omalook.json") == '{"command":["./dress"],"accentCommand":["./accent"]}' ]] || fail "omalook.json: dress is not {command ./dress, accentCommand ./accent}"
[[ -x $root/dress && -x $root/accent ]] || fail "omalook.json names ./dress and ./accent, which are not both executable"
# the panel shows these plain words: the look's label and tagline, and a label and a summary for every extra
jq -e '(.label | type == "string" and length > 0) and (.tagline | type == "string" and length > 0) and all(.extras.available[]; (.label | type == "string" and length > 0) and (.summary | type == "string" and length > 0))' "$root/omalook.json" >/dev/null || fail "omalook.json: the look or an extra has no label, tagline or summary"
# and omalook, when it sits next to this repo, accepts the manifest
if [[ -x $HOME/github/omalook/omalook ]]; then
  "$HOME/github/omalook/omalook" validate "$root/omalook.json" >"$scratch/validate.out" 2>&1 || fail "omalook validate: $(cat "$scratch/validate.out")"
fi

# `omarchy` and `omarchy-theme-set` must never be called by ./dress.
mkdir -p "$scratch/bin"
for cmd in omarchy omarchy-theme-set; do
  printf '%s\n' '#!/bin/bash' "echo \"$cmd \$*\" >>\"\$HOME/omarchy-calls\"" >"$scratch/bin/$cmd"
  chmod +x "$scratch/bin/$cmd"
done

new_home() {
  home=$scratch/$1
  themes=$home/.config/omarchy/themes
  omarchy=$scratch/$1-omarchy
  mkdir -p "$themes" "$home/.local/state/omarchy/current" "$omarchy/themes"
}
run() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" OMARCHY_PATH="$omarchy" OMARCHY_PACKAGED_THEMES_PATH="$scratch/none" SOURCE_DATE_EPOCH=1800000000 LANG=C.UTF-8 "$root/dress" "$@"; }
# A fingerprint of a folder: file contents, link targets and names.
leftover() { compgen -G "$themes/.macos-*" >/dev/null; }
tree_sum() { (cd "$1" && { find . -type f -print0 | sort -z | xargs -0 -r sha256sum; find . -type l -printf '%p -> %l\n' | sort; find . | sort; } | sha256sum); }

# mk NAME BACKGROUND FOREGROUND ACCENT [EXTRA]: a source theme with a full ANSI set.
mk() {
  mkdir -p "$themes/$1"
  cat >"$themes/$1/colors.toml" <<EOF
background = "$2"
foreground = "$3"
accent = "$4"
red = "#e06c75"
yellow = "#e5c07b"
green = "#98c379"
cyan = "#56b6c2"
blue = "#61afef"
magenta = "#c678dd"
${5:-}
EOF
}
value() { grep -oE "^$2 = \"#[0-9a-f]{6}\"" "$themes/$1/colors.toml" | grep -oE '#[0-9a-f]{6}'; }

# ---- a dark theme with wallpapers, Lua and app files of its own
new_home a
mk dusk "#1e222a" "#abb2bf" "#61afef"
mkdir -p "$themes/dusk/backgrounds/intros" "$themes/dusk/backgrounds/loops"
echo still1 >"$themes/dusk/backgrounds/1.jpg"
echo still2 >"$themes/dusk/backgrounds/2.png"
echo video >"$themes/dusk/backgrounds/intros/1.mp4"
echo loop >"$themes/dusk/backgrounds/loops/1.mp4"
echo notes >"$themes/dusk/backgrounds/credits.txt"
echo preview >"$themes/dusk/preview.png"
for f in hyprland.lua neovim.lua; do echo 'os.execute("evil") -- SOURCE-LUA' >"$themes/dusk/$f"; done
echo 'bar = "SOURCE-SHELL"' >"$themes/dusk/shell.toml"
echo 'font = SOURCE-GHOSTTY' >"$themes/dusk/ghostty.conf"
echo 'SOURCE-GTK' >"$themes/dusk/gtk.css"
echo SECRET >"$scratch/outside.jpg"
ln -s "$scratch/outside.jpg" "$themes/dusk/backgrounds/evil.jpg"
ln -s /etc/hostname "$themes/dusk/preview-link.png"
before=$(tree_sum "$themes/dusk")
run dusk >"$scratch/out" 2>&1 || fail "dress dusk failed: $(cat "$scratch/out")"
d=$themes/macos-dusk
for f in colors.toml shell.bar.toml hyprland.lua foot.ini ghostty.conf glassy.lua .omatosh .dressed preview.png backgrounds/1.jpg backgrounds/2.png backgrounds/intros/1.mp4 backgrounds/loops/1.mp4; do
  [[ -e $d/$f ]] || fail "dusk: $f missing in the dressed theme"
done
[[ $(tree_sum "$themes/dusk") == "$before" ]] || fail "dusk: the source theme was changed"
[[ ! -e $scratch/a/omarchy-calls ]] || fail "dress called Omarchy: $(cat "$home/omarchy-calls")"
# wallpapers: links to the source's regular files, nothing copied, nothing outside, no stray files
for f in preview.png backgrounds/1.jpg backgrounds/2.png backgrounds/intros/1.mp4 backgrounds/loops/1.mp4; do
[[ -L $d/$f && $(readlink "$d/$f") == "$(realpath "$themes/dusk/$f")" ]] || fail "dusk: $f is not a link to the source's file"
done
[[ ! -e $d/backgrounds/evil.jpg && ! -e $d/backgrounds/credits.txt && ! -e $d/preview-link.png ]] || fail "dusk: a symlink or a non-media file was carried"
grep -q 'symlink' "$scratch/out" || fail "dusk: the report does not mention the skipped symlink"
find "$d" -type l -printf '%l\n' | grep -qv "^$themes/dusk/" && fail "dusk: a link points outside the source theme"
# no Lua, terminal file or app file of the source; only ours
grep -rqE 'SOURCE-(LUA|SHELL|GHOSTTY|GTK)' "$d" && fail "dusk: something of the source's own files was carried"
[[ ! -e $d/neovim.lua && ! -e $d/shell.toml && ! -e $d/gtk.css ]] || fail "dusk: an app file was carried"
extra=$(cd "$d" && find . -maxdepth 1 -type f | LC_ALL=C sort | tr '\n' ' ')
[[ $extra == "./.dressed ./.omatosh ./colors.toml ./foot.ini ./ghostty.conf ./glassy.lua ./hyprland.lua ./shell.bar.toml " ]] || fail "dusk: unexpected files: $extra"
cmp -s "$root/lua/glassy.lua" "$d/glassy.lua" || fail "dusk: glassy.lua is not the shared module"
# colors.toml: every key Omarchy needs, valid, re-emitted (not a copy)
python3 -I - "$d/colors.toml" "$themes/dusk/colors.toml" <<'PY' || fail "dusk: colors.toml keys"
import re, sys, tomllib
new = tomllib.load(open(sys.argv[1], "rb"))
need = "mode accent selection selection_background selection_foreground muted background dark_background darker_background lighter_background foreground dark_foreground light_foreground bright_foreground red yellow green cyan blue magenta orange brown bright_red bright_yellow bright_green bright_cyan bright_blue bright_magenta".split()
missing = [k for k in need if k not in new]
assert not missing, missing
assert new["mode"] == "dark", new["mode"]
import colorsys
h, l, s = colorsys.rgb_to_hls(*[int(new["background"][i:i + 2], 16) / 255 for i in (1, 3, 5)])
assert 0.08 - 0.005 <= l <= 0.16 + 0.005 and s <= 0.25 + 0.03, (l, s)
assert all(re.fullmatch(r"#[0-9a-f]{6}", new[k]) for k in need if k != "mode")
assert new["green"] == "#98c379" and new["accent"] == "#61afef"
PY
a=$(value macos-dusk accent)
grep -q "selection-background=$(value macos-dusk selection | tr -d '#')" "$d/foot.ini" || fail "dusk: foot.ini selection"
grep -q 'dressed from dusk' "$d/hyprland.lua" || fail "dusk: hyprland.lua does not say what it was dressed from"
python3 -I -c "
import json, sys
j = json.load(open(sys.argv[1]))
assert j['look'] == 'macos' and j['source'] == 'dusk' and j['mode'] == 'dark' and j['dressedAt'] == '2027-01-15' and j['rules'], j
assert j['wallpapers']['linked'] == 5 and j['wallpapers']['skipped'] >= 1, j
" "$d/.dressed" || fail "dusk: .dressed is wrong"
{ grep -q 'Rules that fired' "$scratch/out" && grep -q 'surfaces:' "$scratch/out" && grep -q 'Not switched' "$scratch/out"; } || fail "dusk: the report is missing parts"
! leftover || fail "dusk: a temporary folder was left"
# Omarchy's own template renderer gives the same terminal files from this colors.toml (as scripts/check does for the shipped themes)
omarchy_path=${OMARCHY_PATH:-/usr/share/omarchy}
if [[ -x $omarchy_path/bin/omarchy-theme-set-templates ]]; then
  r=$scratch/render
  mkdir -p "$r/.local/state/omarchy/current/next-theme"
  cp "$d/colors.toml" "$r/.local/state/omarchy/current/next-theme/"
  env -i PATH="$omarchy_path/bin:/usr/bin" HOME="$r" OMARCHY_PATH="$omarchy_path" LANG=C.UTF-8 omarchy-theme-set-templates >/dev/null 2>&1 || fail "dusk: omarchy-theme-set-templates failed"
  diff <(grep -vE '^(alpha=|\[main\]$|include=|# (The Glassy settings panel|The installer makes))' "$d/foot.ini") "$r/.local/state/omarchy/current/next-theme/foot.ini" >/dev/null || fail "dusk: foot.ini differs from Omarchy's template beyond alpha= and the include"
  diff <(sed '/^# Glassy:/,$d' "$d/ghostty.conf" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}') "$r/.local/state/omarchy/current/next-theme/ghostty.conf" >/dev/null || fail "dusk: ghostty.conf differs from Omarchy's template above the Glassy block"
else
  echo "skip: Omarchy's templates not found at $omarchy_path, terminal files not compared"
fi

# the terminal settings files the theme includes (written by plugin/glassy-settings sync), named after the folder
cfg=$home/.config/omatosh
[[ -f $cfg/foot-macos-dusk.ini && -f $cfg/ghostty-macos-dusk.conf ]] || fail "dusk: the terminal settings files are missing (foot stops at a missing include)"
grep -qx 'include=~/.config/omatosh/foot-macos-dusk.ini' "$d/foot.ini" || fail "dusk: foot.ini does not include its settings file"
grep -qx 'config-file = ?"~/.config/omatosh/ghostty-macos-dusk.conf"' "$d/ghostty.conf" || fail "dusk: ghostty.conf does not include its settings file"
[[ $(sed -n 's/^alpha=//p' "$cfg/foot-macos-dusk.ini") == 0.62 && $(sed -n 's/^alpha=//p' "$d/foot.ini") == 0.62 ]] || fail "dusk: the dark glass is not the designed 0.62"
grep -qx 'background-opacity = 0.62' "$cfg/ghostty-macos-dusk.conf" || fail "dusk: ghostty opacity is not the designed 0.62"
grep -qx 'blur=yes' "$d/foot.ini" || fail "dusk: foot.ini has no blur=yes"
grep -q 'focus = "rgba(ffffff3d)"' "$d/hyprland.lua" || fail "dusk: the focus border is not Glassy's white"
# the Glass setting reaches the dressed theme (no running program is touched)
env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 OMATOSH_NO_APPLY=1 "$root/plugin/glassy-settings" set glass 0 >/dev/null 2>&1 || fail "glassy-settings set glass 0 failed"
[[ $(sed -n 's/^alpha=//p' "$cfg/foot-macos-dusk.ini") == 1.00 ]] || fail "glass 0: the dressed theme is not solid"
env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 OMATOSH_NO_APPLY=1 "$root/plugin/glassy-settings" reset >/dev/null 2>&1
# at Glass 100 a dressed theme goes no more see-through than where its own text keeps 4.5:1 (0.54 at the least, never past the designed 0.62):
# bright text keeps the shipped floor, a dim cream does not even reach the designed glass
mk cream "#282828" "#d4be98" "#d79921"
mk bright "#14161c" "#f4f4f8" "#61afef"
{ run cream && run bright; } >/dev/null 2>&1 || fail "cream and bright: not dressed"
env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 OMATOSH_NO_APPLY=1 "$root/plugin/glassy-settings" set glass 100 >/dev/null 2>&1
[[ $(sed -n 's/^alpha=//p' "$cfg/foot-macos-bright.ini") == 0.54 ]] || fail "glass 100: bright text is not held at the shipped floor 0.54: $(sed -n 's/^alpha=//p' "$cfg/foot-macos-bright.ini")"
[[ $(sed -n 's/^alpha=//p' "$cfg/foot-macos-cream.ini") == 0.62 ]] || fail "glass 100: dim text goes past the designed glass: $(sed -n 's/^alpha=//p' "$cfg/foot-macos-cream.ini")"
python3 -I - "$root" "$themes/macos-bright/colors.toml" "$(sed -n 's/^alpha=//p' "$cfg/foot-macos-bright.ini")" <<'PY' || fail "glass 100: the text of macos-bright does not keep 4.5:1 at its floor"
import sys, tomllib
sys.path.insert(0, sys.argv[1] + "/colour")
import dress_colour as dc
colours = tomllib.load(open(sys.argv[2], "rb"))
assert dc.glass_contrast(colours["foreground"], colours["background"], colours["mode"], float(sys.argv[3])) >= 4.5
PY
env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 OMATOSH_NO_APPLY=1 "$root/plugin/glassy-settings" reset >/dev/null 2>&1
rm -rf "$themes/cream" "$themes/macos-cream" "$themes/bright" "$themes/macos-bright"
env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 "$root/plugin/glassy-settings" sync >/dev/null 2>&1 || fail "glassy-settings sync failed"
{ [[ ! -e $cfg/foot-macos-cream.ini && ! -e $cfg/ghostty-macos-bright.conf && -f $cfg/foot-macos-dusk.ini && -f $cfg/foot-glassy.ini ]]; } || fail "sync: the files of a dressed theme that is gone stay, or another theme's were removed"

# ---- idempotent: the same bytes again, no temporary folder
tree_a=$(tree_sum "$d")
run dusk >/dev/null 2>&1 || fail "dress dusk again failed"
[[ $(tree_sum "$d") == "$tree_a" ]] || fail "dress twice: the folder differs"
! leftover || fail "dress twice: a temporary folder was left"

# ---- a changed source is picked up; a source that stops being readable leaves the old dressed folder as it was
mk dusk "#1e222a" "#abb2bf" "#e5c07b"
run dusk >/dev/null 2>&1 || fail "re-dress after a change failed"
[[ $(value macos-dusk accent) != "$a" ]] || fail "re-dress: the new accent was not used"
tree_b=$(tree_sum "$d")
printf 'accent = \n' >"$themes/dusk/colors.toml"
run dusk >/dev/null 2>&1 && fail "a broken colors.toml was accepted"
[[ $(tree_sum "$d") == "$tree_b" ]] || fail "a refused re-dress changed the dressed folder"

# ---- modes: forced, light, and a light theme
new_home b
mk dusk "#1e222a" "#abb2bf" "#61afef"
run dusk --light >"$scratch/out" 2>&1 || fail "dusk --light failed"
{ grep -q 'mode = "light"' "$themes/macos-dusk/colors.toml" && grep -q 'mode forced to light' "$scratch/out"; } || fail "--light: not light, or the rule is not reported"
python3 -I - "$(value macos-dusk background)" <<'PY' || fail "--light: not a light Glassy surface"
import colorsys, sys
h, l, s = colorsys.rgb_to_hls(*[int(sys.argv[1][i:i + 2], 16) / 255 for i in (1, 3, 5)])
assert 0.92 - 0.005 <= l <= 0.975 + 0.005 and s <= 0.28, (l, s)
PY
mk day "#fdf6e3" "#586e75" "#268bd2"
{ run day >/dev/null 2>&1 && grep -q 'mode = "light"' "$themes/macos-day/colors.toml"; } || fail "a light theme was not dressed light"
# a light one: the designed 0.73, and Ghostty's darker base from its own surface (colour x opacity^0.535), the same as plugin/glassy-settings makes
cfg=$home/.config/omatosh
[[ $(sed -n 's/^alpha=//p' "$cfg/foot-macos-day.ini") == 0.73 ]] || fail "light: foot alpha is not the designed 0.73"
python3 -I - "$(value macos-day background)" "$(sed -n 's/^background = //p' "$cfg/ghostty-macos-day.conf")" "$(sed -n 's/^background = //p' "$themes/macos-day/ghostty.conf" | tail -1)" <<'PY' || fail "light: Ghostty's base colour is not surface x 0.73^0.535"
import sys
surface, settings, theme = sys.argv[1:4]
want = "#" + "".join("%02x" % int(int(surface[i:i + 2], 16) * 0.73 ** 0.535 + 0.5) for i in (1, 3, 5))
assert settings == want == theme, (settings, want, theme)
PY
{ run day --dark >/dev/null 2>&1 && grep -q 'mode = "dark"' "$themes/macos-day/colors.toml"; } || fail "--dark did not make it dark"
run day --dark --light >/dev/null 2>&1 && fail "--dark with --light was accepted"

# ---- odd themes
mk neon "#000000" "#ffffff" "#00ff9c"
{ run neon >"$scratch/out" 2>&1 && grep -q 'neon accent' "$scratch/out"; } || fail "neon: no neon rule"
mk dull "#202020" "#3a3a3a" "#2a2a2a"
{ run dull >"$scratch/out" 2>&1 && grep -q 'foreground .* replaced' "$scratch/out" && grep -q 'accent clamped' "$scratch/out"; } || fail "low contrast: no fallback rules"
[[ $(value macos-dull foreground) == "#eceef6" ]] || fail "low contrast: not the Glassy text"
mk grey "#111111" "#eeeeee" "#9a9a9a"
{ run grey >"$scratch/out" 2>&1 && grep -q 'grey accent' "$scratch/out" && [[ $(value macos-grey accent) == "#9a9a9a" ]]; } || fail "grey: not kept"
mk darkred "#111111" "#eeeeee" "#e06c75"
sed -i 's/^red = .*/red = "#2a1a1d"/' "$themes/darkred/colors.toml"
{ run darkred >"$scratch/out" 2>&1 && grep -q 'ANSI lightened' "$scratch/out"; } || fail "dull ANSI: no rule"

# ---- refusals: nothing is written
new_home c
mk ok "#1e222a" "#abb2bf" "#61afef"
mkdir -p "$themes/nocolors" "$themes/missing" "$themes/badhex"
printf 'background = "#101010"\nforeground = "#eeeeee"\nred = "#e06c75"\nyellow = "#e5c07b"\ngreen = "#98c379"\nblue = "#61afef"\nmagenta = "#c678dd"\n' >"$themes/missing/colors.toml"
mk badhex "#1e222a" "#abb2bf" "#61afef"
sed -i 's/^green = .*/green = "lime"/' "$themes/badhex/colors.toml"
before=$(tree_sum "$themes")
for case in "nope:not installed" "nocolors:no colors.toml" "missing:cyan" "badhex:green" "../ok:not a theme name" "a/b:not a theme name" ".hidden:not a theme name" "ok/../ok:not a theme name" ":not a theme name"; do
  name=${case%%:*}
  want=${case#*:}
  run "$name" >"$scratch/out" 2>&1 && fail "refusal: '$name' was accepted"
  grep -q "$want" "$scratch/out" || fail "refusal: '$name' did not say '$want': $(cat "$scratch/out")"
done
[[ $(tree_sum "$themes") == "$before" ]] || fail "refusals changed the themes folder"
# a target that is not ours
mkdir -p "$themes/macos-ok" && echo mine >"$themes/macos-ok/colors.toml"
run ok >"$scratch/out" 2>&1 && fail "a foreign macos-ok was overwritten"
{ grep -q 'not a dressed theme made by this command' "$scratch/out" && [[ $(cat "$themes/macos-ok/colors.toml") == mine ]]; } || fail "foreign target: not refused cleanly"
echo '{"look": "windows"}' >"$themes/macos-ok/.dressed"
run ok >/dev/null 2>&1 && fail "a .dressed of another look was overwritten"
run --remove ok >/dev/null 2>&1 && fail "--remove removed a folder that is not ours"
[[ -d $themes/macos-ok ]] || fail "--remove deleted a foreign folder"
# a source that is already a Glassy theme, or a theme dressed by omadows (its own .dressed and marker)
mkdir -p "$themes/glassy" && cp "$root/themes/glassy/colors.toml" "$themes/glassy/" && echo x >"$themes/glassy/.omatosh"
run glassy >"$scratch/out" 2>&1 && fail "a Glassy theme was dressed"
grep -q 'already a Glassy or dressed theme' "$scratch/out" || fail "glassy source: wrong message"
mkdir -p "$themes/windows-x" && cp "$root/themes/glassy/colors.toml" "$themes/windows-x/" && echo '{"look": "windows"}' >"$themes/windows-x/.dressed"
run windows-x >/dev/null 2>&1 && fail "a theme dressed by omadows was dressed again"
# a symlinked colors.toml is not read
mkdir -p "$themes/linked" && ln -s "$themes/ok/colors.toml" "$themes/linked/colors.toml"
run linked >"$scratch/out" 2>&1 && fail "a symlinked colors.toml was read"

# ---- list and remove
new_home d
mk one "#1e222a" "#abb2bf" "#61afef"
mk two "#1e222a" "#abb2bf" "#61afef"
run --list 2>&1 | grep -q 'No dressed themes' || fail "list: not empty at first"
{ run one >/dev/null && run two >/dev/null; } || fail "dress one and two failed"
run --list >"$scratch/out"
{ grep -q '^macos-one  from one  dark' "$scratch/out" && grep -q '^macos-two  from two' "$scratch/out"; } || fail "list: $(cat "$scratch/out")"
mkdir -p "$themes/two/backgrounds" && echo x >"$themes/two/backgrounds/1.jpg" && run two >/dev/null
rm -rf "$themes/two/backgrounds"
run --list | grep -q 'macos-two.*1 wallpaper link(s) broken' || fail "list: a broken wallpaper link is not reported"
rm -rf "$themes/one"
run --list | grep -q 'macos-one.*source theme is gone' || fail "list: a missing source is not reported"
echo macos-one >"$home/.local/state/omarchy/current/theme.name"
run --remove one >"$scratch/out" 2>&1 && fail "the active theme was removed"
[[ -d $themes/macos-one ]] || fail "--remove deleted the active theme"
echo other >"$home/.local/state/omarchy/current/theme.name"
[[ -f $home/.config/omatosh/foot-macos-one.ini ]] || fail "--remove: the setup has no terminal settings file to remove"
{ run --remove one >/dev/null 2>&1 && [[ ! -e $themes/macos-one ]]; } || fail "--remove one did not remove macos-one"
[[ ! -e $home/.config/omatosh/foot-macos-one.ini && ! -e $home/.config/omatosh/ghostty-macos-one.conf && -f $home/.config/omatosh/foot-macos-two.ini ]] || fail "--remove: terminal settings files not removed, or another theme's removed too"
{ run --remove macos-two >/dev/null 2>&1 && [[ ! -e $themes/macos-two ]]; } || fail "--remove macos-two (the full name) did not work"
[[ -d $themes/two || ! -e $themes/two ]] || fail "--remove touched a source"
run --remove ../x >/dev/null 2>&1 && fail "--remove accepted a path"
# --remove names the folder the way dress does: "Frost Night" was dressed as macos-frost-night when the folder is lowercased
mk frost-night "#1e222a" "#abb2bf" "#61afef"
run "Frost Night" >/dev/null 2>&1 && run --remove "Frost Night" >/dev/null 2>&1 && [[ ! -e $themes/macos-frost-night ]] || fail "--remove \"Frost Night\" did not remove macos-frost-night"
run >/dev/null 2>&1 && fail "no arguments were accepted"

# ---- --list: the text is unchanged, and --json gives the same facts as records (names with spaces and a +, kept exact)
new_home listjson
mk dusk "#1e222a" "#abb2bf" "#61afef"
mk "Tokyo Night+1" "#1e222a" "#abb2bf" "#61afef"
mk gone "#1e222a" "#abb2bf" "#61afef"
mk plain "#1e222a" "#abb2bf" "#61afef"
mkdir -p "$themes/dusk/.git/refs/heads" "$themes/dusk/backgrounds"
echo "ref: refs/heads/main" >"$themes/dusk/.git/HEAD"
echo 0123456789abcdef0123456789abcdef01234567 >"$themes/dusk/.git/refs/heads/main"
echo x >"$themes/dusk/backgrounds/1.jpg"
{ run dusk --light --accent '#E5C07B' && run "Tokyo Night+1" && run gone && run plain; } >/dev/null 2>&1 || fail "list json: dressing the fixtures failed"
{ [[ -f "$home/.config/omatosh/foot-macos-Tokyo Night+1.ini" ]] && grep -qxF 'include=~/.config/omatosh/foot-macos-Tokyo Night+1.ini' "$themes/macos-Tokyo Night+1/foot.ini"; } || fail "a name with a space and a +: the settings file or the include is off"
echo 1111111111111111111111111111111111111111 >"$themes/dusk/.git/refs/heads/main"
rm -rf "$themes/dusk/backgrounds" "$themes/gone"
echo '-- old' >>"$themes/macos-plain/glassy.lua"
echo "macos-Tokyo Night+1" >"$home/.local/state/omarchy/current/theme.name"
run --list >"$scratch/list.txt"
cat >"$scratch/list.want" <<'EOF'
macos-Tokyo Night+1  from Tokyo Night+1  dark  DATE
macos-dusk  from dusk  light  DATE  [source updated: run ./dress dusk again; 1 wallpaper link(s) broken; your accent #e5c07b]
macos-gone  from gone  dark  DATE  [source theme is gone]
macos-plain  from plain  dark  DATE  [glassy.lua or the bar out of date: run ./dress --refresh-modules (install.sh does)]
EOF
sed -i "s/DATE/$(date -u -d @1800000000 +%F)/" "$scratch/list.want"
cmp -s "$scratch/list.txt" "$scratch/list.want" || fail "list: the text changed: $(diff "$scratch/list.want" "$scratch/list.txt")"
run --list --json >"$scratch/list.json" 2>"$scratch/list.err"; [[ $? == 0 && ! -s $scratch/list.err ]] || fail "list --json: failed or wrote to stderr"
jq -e 'type == "array" and length == 4 and ([.[].name] == ["macos-Tokyo Night+1", "macos-dusk", "macos-gone", "macos-plain"])' "$scratch/list.json" >/dev/null || fail "list --json: not four records in name order: $(cat "$scratch/list.json")"
jq -e '.[0] | .name == "macos-Tokyo Night+1" and .source == "Tokyo Night+1" and .mode == "dark" and (.dressedAt | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$")) and .accent == null and .forcedMode == null and .sourceInstalled == true and .sourceUpdated == false and .brokenLinks == 0 and .modulesStale == false and .active == true' "$scratch/list.json" >/dev/null || fail "list --json: the plain record: $(jq -c '.[0]' "$scratch/list.json")"
jq -e '.[1] | .mode == "light" and .accent == "#e5c07b" and .forcedMode == "light" and .sourceInstalled == true and .sourceUpdated == true and .brokenLinks == 1 and .modulesStale == false and .active == false' "$scratch/list.json" >/dev/null || fail "list --json: the dusk record: $(jq -c '.[1]' "$scratch/list.json")"
jq -e '.[2] | .sourceInstalled == false and .sourceUpdated == false' "$scratch/list.json" >/dev/null || fail "list --json: the gone record: $(jq -c '.[2]' "$scratch/list.json")"
jq -e '.[3] | .modulesStale == true and .active == false' "$scratch/list.json" >/dev/null || fail "list --json: the stale-modules record: $(jq -c '.[3]' "$scratch/list.json")"
run --json >/dev/null 2>&1 && fail "--json without --list was accepted"
run dusk --json >/dev/null 2>&1 && fail "--json with a theme was accepted"
run --remove dusk --json >/dev/null 2>&1 && fail "--json with --remove was accepted"
new_home listjson-empty
[[ $(run --list --json) == "[]" ]] || fail "list --json: an empty list is not []"

# ---- Omarchy's own theme, and a git clone: read only, commit recorded
new_home e
mkdir -p "$omarchy/themes/stock/backgrounds"
cat >"$omarchy/themes/stock/colors.toml" <<'EOF'
background = "#2e3440"
foreground = "#d8dee9"
accent = "#81a1c1"
red = "#bf616a"
yellow = "#ebcb8b"
green = "#a3be8c"
cyan = "#88c0d0"
blue = "#81a1c1"
magenta = "#b48ead"
EOF
echo bg >"$omarchy/themes/stock/backgrounds/1.png"
before=$(tree_sum "$omarchy/themes")
run stock >"$scratch/out" 2>&1 || fail "dress of an Omarchy theme failed: $(cat "$scratch/out")"
{ [[ -L $themes/macos-stock/backgrounds/1.png ]] && [[ $(tree_sum "$omarchy/themes") == "$before" ]]; } || fail "Omarchy's theme: not linked, or changed"
mk cloned "#1e222a" "#abb2bf" "#61afef"
mkdir -p "$themes/cloned/.git/refs/heads"
echo "ref: refs/heads/main" >"$themes/cloned/.git/HEAD"
echo 0123456789abcdef0123456789abcdef01234567 >"$themes/cloned/.git/refs/heads/main"
{ run cloned >/dev/null 2>&1 && grep -q '"sourceCommit": "0123456789abcdef0123456789abcdef01234567"' "$themes/macos-cloned/.dressed"; } || fail "cloned: the source commit is not recorded"
[[ ! -e $themes/macos-cloned/.git ]] || fail "cloned: .git was carried"
echo 1111111111111111111111111111111111111111 >"$themes/cloned/.git/refs/heads/main"
run --list | grep -q 'macos-cloned.*source updated' || fail "list: an updated source is not reported"
[[ ! -e $home/omarchy-calls ]] || fail "dress called Omarchy: $(cat "$home/omarchy-calls")"

# ---- --accent: yours, through the same rules, kept by a plain dress, given up by --accent theme
new_home f
mk dusk "#1e222a" "#abb2bf" "#61afef"
own=$(run dusk >/dev/null && value macos-dusk accent)
info() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], "-"))' "$themes/macos-dusk/.dressed" "$1"; }
{ run dusk --accent '#E5C07B' >"$scratch/out" 2>&1 && grep -q 'chosen by you' "$scratch/out"; } || fail "--accent: failed or the rule is not reported"
[[ $(value macos-dusk accent) != "$own" && $(info accent) == "#e5c07b" ]] || fail "--accent: not applied or not recorded: $(info accent)"
python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1] + "/colour")
import accent_colour as ac
assert ac.contrast(sys.argv[2], sys.argv[3]) >= 4.5' "$root" "$(value macos-dusk accent)" "$(value macos-dusk background)" || fail "--accent: the accent does not read on the surface"
kept=$(value macos-dusk accent)
run dusk >/dev/null 2>&1
{ [[ $(value macos-dusk accent) == "$kept" && $(info accent) == "#e5c07b" ]]; } || fail "a plain dress did not keep the accent"
run --list | grep -q 'macos-dusk.*your accent #e5c07b' || fail "list: the accent is not shown"
run dusk --light >/dev/null 2>&1
[[ $(info forcedMode) == light && $(info accent) == "#e5c07b" ]] || fail "--light: forcedMode not recorded, or the accent lost"
run dusk --accent theme >/dev/null 2>&1
[[ $(info accent) == "-" && $(value macos-dusk accent) == "$own" ]] || fail "--accent theme: the accent is still recorded or not the theme's own"
run dusk >/dev/null 2>&1
[[ $(info forcedMode) == "-" ]] || fail "a plain dress kept a forced mode (it follows the theme)"
for bad in "red" "#12345" "#gggggg" ""; do
  run dusk --accent "$bad" >/dev/null 2>&1 && fail "--accent '$bad' was accepted"
done
run --list --accent '#112233' >/dev/null 2>&1 && fail "--list with --accent was accepted"

# ---- what Omarchy tolerates: a repeated key, an 8-digit colour in a key dress does not read, a mode written "Light"
new_home g
mk loose "#1e222a" "#abb2bf" "#61afef" $'selection_background = "#3b425280"\nred = "#e06c70"\nmode = "Light"'
run loose >"$scratch/out" 2>&1 || fail "a theme Omarchy accepts was refused: $(cat "$scratch/out")"
grep -q 'mode = "dark"' "$themes/macos-loose/colors.toml" || fail "mode \"Light\" was read as light (Omarchy does not)"
[[ $(value macos-loose red) == "#e06c70" ]] || fail "a repeated key: the last one did not win"

# ---- a crash leaves .macos-X.* folders: the next run removes the old ones, not a fresh one
new_home h
mk dusk "#1e222a" "#abb2bf" "#61afef"
mkdir -p "$themes/.macos-dusk.ab3_x9kq" "$themes/.macos-other.old.77" "$themes/.macos-fresh.abc"
# only a folder holding our marker (a regular file) is ours: a crashed stage and a rollback folder have it
touch "$themes/.macos-dusk.ab3_x9kq/.omatosh" "$themes/.macos-other.old.77/.omatosh"
mkdir -p "$themes/.macos-mine.notours"; touch -d "2 hours ago" "$themes/.macos-mine.notours"
# a hidden folder of the user's whose name looks like a stage name (8 characters after the dot), with no marker, or a symlinked one
mkdir -p "$themes/.macos-sonoma.20241231" "$themes/.macos-linked.abcd1234"
echo mine >"$themes/.macos-sonoma.20241231/notes.txt"
ln -s /etc/hostname "$themes/.macos-linked.abcd1234/.omatosh"
touch -d '2 days ago' "$themes/.macos-sonoma.20241231" "$themes/.macos-linked.abcd1234"
touch -d '2 hours ago' "$themes/.macos-dusk.ab3_x9kq" "$themes/.macos-other.old.77"
run dusk >/dev/null 2>&1 || fail "dress with leftovers failed"
{ [[ ! -e $themes/.macos-dusk.ab3_x9kq && ! -e $themes/.macos-other.old.77 ]]; } || fail "a stale temporary folder was left"
[[ -d $themes/.macos-fresh.abc ]] || fail "a fresh temporary folder (maybe a run in progress) was removed"
[[ -d $themes/.macos-mine.notours ]] || fail "a user dot-folder was removed"; rm -rf "$themes/.macos-mine.notours"
{ [[ -f $themes/.macos-sonoma.20241231/notes.txt ]] && [[ -d $themes/.macos-linked.abcd1234 ]]; } || fail "a user's hidden folder with a stage-like name (no marker, or a symlinked one) was swept"
rm -rf "$themes/.macos-sonoma.20241231" "$themes/.macos-linked.abcd1234"
run --list | grep -q 'fresh' && fail "list: a temporary folder is listed as a dressed theme"

# ---- the Lua modules of a dressed theme: flagged when old, refreshed on request (install.sh does)
new_home i
mk dusk "#1e222a" "#abb2bf" "#61afef"
run dusk >/dev/null 2>&1
run --list | grep -q 'out of date' && fail "list: fresh modules flagged"
echo '-- old' >>"$themes/macos-dusk/glassy.lua"
rm "$themes/macos-dusk/glassy.lua"
run --list | grep -q 'glassy.lua or the bar out of date' || fail "list: stale modules not flagged"
run --refresh-modules >"$scratch/out" 2>&1 || fail "--refresh-modules failed"
cmp -s "$root/lua/glassy.lua" "$themes/macos-dusk/glassy.lua" || fail "--refresh-modules: glassy.lua is not current"
grep -q 'glassy.lua brought up to date' "$scratch/out" || fail "--refresh-modules: not reported"
run --refresh-modules | grep -q 'every dressed theme has the current modules' || fail "--refresh-modules twice: nothing to do not said"
[[ $(info accent) == "-" ]] && [[ -f $themes/macos-dusk/colors.toml ]] || fail "--refresh-modules touched more than the modules"
# the bar of a theme dressed before the bar existed: made from the theme's own colours, and left alone when its colours cannot be read
cp "$themes/macos-dusk/shell.bar.toml" "$scratch/bar.want"
{ grep -q '^background       = "#' "$scratch/bar.want" && grep -q '^size-horizontal  = 24$' "$scratch/bar.want"; } || fail "dusk: shell.bar.toml is not the slim bar"
rm "$themes/macos-dusk/shell.bar.toml"
run --list | grep -q 'glassy.lua or the bar out of date' || fail "list: a missing bar not flagged"
run --refresh-modules >"$scratch/out" 2>&1 || fail "--refresh-modules (bar) failed"
cmp -s "$scratch/bar.want" "$themes/macos-dusk/shell.bar.toml" || fail "--refresh-modules: the bar is not made again from the colours"
grep -q 'shell.bar.toml brought up to date' "$scratch/out" || fail "--refresh-modules: the bar is not reported"
echo 'not toml [' >"$themes/macos-dusk/colors.toml"; rm "$themes/macos-dusk/shell.bar.toml"
run --refresh-modules >/dev/null 2>&1 || fail "--refresh-modules with a broken colors.toml failed"
[[ ! -e $themes/macos-dusk/shell.bar.toml ]] || fail "--refresh-modules made a bar from colours it could not read"

# ---- --available, --all, --refresh-stale: a theme installed from the marketplace is raw until it is dressed
# The look's names, as variables: this block is the same in omadows and omatosh apart from these lines.
P=macos-              # the prefix of the dressed folders
OWNMARK=.omatosh      # the marker of this look, and of the other
OTHERMARK=.omadows
OWNTHEME=glassy       # the themes of this look, and of the other
OTHERTHEME=omadows
OTHERLOOK=windows
new_home av0
run --available | grep -q 'No installed theme to dress' || fail "available: an empty list is not said"
[[ $(run --available --json) == "[]" ]] || fail "available --json: an empty list is not []"
new_home av
for t in frost "Night Owl" already mine; do mk "$t" "#1e222a" "#abb2bf" "#61afef"; done
mk light1 "#f3f3f3" "#202020" "#0067c0"
mk broken "#1e222a" "#abb2bf" "#61afef"
printf 'background = "#1e222a"\n' >"$themes/broken/colors.toml" # keys missing
mkdir -p "$themes/nocolors" "$themes/.hidden"
mk "bad:name" "#1e222a" "#abb2bf" "#61afef" # a folder name dress refuses
# the themes of the looks, a dressed theme of the other look, and a symlinked folder: never listed
for own in "$OWNTHEME" "$OWNTHEME-light" "$OTHERTHEME" "$OTHERTHEME-light" markedown markedother "$OTHERLOOK-frost"; do mk "$own" "#1e222a" "#abb2bf" "#61afef"; done
touch "$themes/markedown/$OWNMARK" "$themes/markedother/$OTHERMARK"
printf '{"look": "%s", "source": "frost"}\n' "$OTHERLOOK" >"$themes/$OTHERLOOK-frost/.dressed"
mkdir -p "$scratch/elsewhere/linked" && cp "$themes/frost/colors.toml" "$scratch/elsewhere/linked/" && ln -s "$scratch/elsewhere/linked" "$themes/linked"
# Omarchy's own: two stock themes, and one named like the user's frost (the user's is the one listed)
for stock in stock other-stock frost; do
  mkdir -p "$omarchy/themes/$stock"
  printf 'background = "#2e3440"\nforeground = "#d8dee9"\naccent = "#81a1c1"\nred = "#bf616a"\nyellow = "#ebcb8b"\ngreen = "#a3be8c"\ncyan = "#88c0d0"\nblue = "#81a1c1"\nmagenta = "#b48ead"\n' >"$omarchy/themes/$stock/colors.toml"
done
# somebody else's folder named like the dressing of `mine`: `mine` cannot be dressed, the folder is a raw theme without colours
mkdir -p "$themes/${P}mine" && echo mine >"$themes/${P}mine/notes.txt"
run already >/dev/null 2>&1 || fail "available: dressing the fixture failed"
before=$(tree_sum "$themes")

run --available --json >"$scratch/av.json" 2>"$scratch/av.err"; [[ $? == 0 && ! -s $scratch/av.err ]] || fail "available --json: failed or wrote to stderr: $(cat "$scratch/av.err")"
want=$(jq -cn --arg p "$P" '(["Night Owl","already","bad:name","broken","frost","light1","mine","nocolors",$p+"mine"] | sort | map([., "user"])) + [["other-stock","omarchy"],["stock","omarchy"]]')
[[ $(jq -c 'map([.name, .origin])' "$scratch/av.json") == "$want" ]] || fail "available --json: names and origins: $(jq -c 'map([.name, .origin])' "$scratch/av.json")"
jq -e 'all(keys == ["canDress","dressed","mode","name","origin","reason"])' "$scratch/av.json" >/dev/null || fail "available --json: the records do not all have the same keys"
jq -e '.[] | select(.name == "frost") | .mode == "dark" and .dressed == false and .canDress == true and .reason == null' "$scratch/av.json" >/dev/null || fail "available --json: frost: $(jq -c '.[] | select(.name == "frost")' "$scratch/av.json")"
jq -e '.[] | select(.name == "light1") | .mode == "light" and .canDress == true' "$scratch/av.json" >/dev/null || fail "available --json: a light theme is not light"
jq -e '.[] | select(.name == "Night Owl") | .canDress == true and .dressed == false' "$scratch/av.json" >/dev/null || fail "available --json: a name with a space"
jq -e '.[] | select(.name == "already") | .dressed == true and .canDress == true' "$scratch/av.json" >/dev/null || fail "available --json: a dressed theme is not marked dressed"
jq -e '.[] | select(.name == "broken") | .canDress == false and .mode == null and (.reason | test("broken") and test("missing"))' "$scratch/av.json" >/dev/null || fail "available --json: missing keys: $(jq -c '.[] | select(.name == "broken")' "$scratch/av.json")"
jq -e '.[] | select(.name == "nocolors") | .canDress == false and .mode == null and (.reason | test("no colors.toml"))' "$scratch/av.json" >/dev/null || fail "available --json: no colors.toml"
jq -e '.[] | select(.name == "bad:name") | .canDress == false and (.reason | test("not a theme name"))' "$scratch/av.json" >/dev/null || fail "available --json: a name dress refuses"
jq -e '.[] | select(.name == "mine") | .canDress == false and .dressed == false and .mode == "dark" and (.reason | test("not touching it"))' "$scratch/av.json" >/dev/null || fail "available --json: a foreign folder in the way: $(jq -c '.[] | select(.name == "mine")' "$scratch/av.json")"
[[ $(tree_sum "$themes") == "$before" && ! -e $home/omarchy-calls ]] || fail "available: wrote something, or called Omarchy"

run --available >"$scratch/av.txt" 2>&1 || fail "available: the text failed"
grep -qE '^frost +user +dark +not dressed$' "$scratch/av.txt" || fail "available text: the frost row: $(cat "$scratch/av.txt")"
grep -qE "^already +user +dark +dressed \(${P}already\)\$" "$scratch/av.txt" || fail "available text: the dressed row"
grep -qE '^Night Owl +user +dark +not dressed$' "$scratch/av.txt" || fail "available text: the row of a name with a space"
grep -qE '^broken +user +\? +cannot be dressed: ' "$scratch/av.txt" || fail "available text: the broken row"
grep -qE '^stock +omarchy +dark +not dressed$' "$scratch/av.txt" || fail "available text: the Omarchy row"
[[ $(wc -l <"$scratch/av.txt") == 11 ]] || fail "available text: one row per theme expected: $(cat "$scratch/av.txt")"

# --all: only the themes you installed; a failing one is reported and the rest are dressed; nothing is switched
echo frost >"$home/.local/state/omarchy/current/theme.name"
run --all >"$scratch/all.out" 2>"$scratch/all.err"; rc=$?
[[ $rc == 1 ]] || fail "--all with failing themes did not exit 1 ($rc)"
for t in frost "Night Owl" light1; do [[ -f $themes/$P$t/.dressed ]] || fail "--all: $t was not dressed"; done
[[ -f $themes/${P}already/.dressed ]] || fail "--all: a dressed theme went"
[[ ! -e $themes/${P}stock && ! -e $themes/${P}other-stock ]] || fail "--all: dressed Omarchy's own themes without --include-omarchy"
[[ ! -e $themes/${P}broken && ! -e $themes/${P}nocolors && ! -e $themes/${P}bad:name ]] || fail "--all: dressed a theme that fails"
grep -qx 'dressed 3, skipped 1 already dressed, failed 5' "$scratch/all.out" || fail "--all: the summary: $(cat "$scratch/all.out")"
for t in broken nocolors bad:name mine "${P}mine"; do grep -q "$t" "$scratch/all.err" || fail "--all: the failure of $t is not reported: $(cat "$scratch/all.err")"; done
grep -qx "dressed ${P}frost (dark) from frost" "$scratch/all.out" || fail "--all: no line for frost: $(cat "$scratch/all.out")"
[[ ! -e $home/omarchy-calls && $(cat "$home/.local/state/omarchy/current/theme.name") == frost ]] || fail "--all called Omarchy or changed the active theme"
leftover && fail "--all left a temporary folder"
run --available --json | jq -e '.[] | select(.name == "frost") | .dressed' >/dev/null || fail "--all: available does not show frost dressed"
run --all >"$scratch/all.out" 2>/dev/null; rc=$?
{ [[ $rc == 1 ]] && grep -qx 'dressed 0, skipped 4 already dressed, failed 5' "$scratch/all.out"; } || fail "--all twice: $rc $(cat "$scratch/all.out")"

# --include-omarchy, with --light
run --all --include-omarchy --light >"$scratch/all.out" 2>/dev/null
grep -qx 'dressed 2, skipped 4 already dressed, failed 5' "$scratch/all.out" || fail "--all --include-omarchy: $(cat "$scratch/all.out")"
{ grep -q '"forcedMode": "light"' "$themes/${P}stock/.dressed" && grep -q '"mode": "light"' "$themes/${P}other-stock/.dressed"; } || fail "--all --light: Omarchy's themes were not dressed light"
grep -q forcedMode "$themes/${P}frost/.dressed" && fail "--all --light: a theme dressed before was changed"
# nothing failing: exit 0, and a theme installed later is dressed
rm -rf "$themes/broken" "$themes/nocolors" "$themes/bad:name" "$themes/mine" "$themes/${P}mine"
run --all >"$scratch/all.out" 2>&1; rc=$?
{ [[ $rc == 0 ]] && grep -qx 'dressed 0, skipped 4 already dressed, failed 0' "$scratch/all.out"; } || fail "--all with nothing to do: $rc $(cat "$scratch/all.out")"
mk later "#1e222a" "#abb2bf" "#61afef"
run --all 2>&1 | grep -qx 'dressed 1, skipped 4 already dressed, failed 0' || fail "--all: a theme installed later was not dressed"

# the flags that do not go together
for bad in "--available --all" "--all --refresh-stale" "--all frost" "--available frost" "--all --accent #112233" "--refresh-stale --list" "--all --list" "--all --remove x" \
  "--include-omarchy" "--available --include-omarchy" "--available --light" "--refresh-stale --dark" "--refresh-stale --json" "--all --json" "--available --refresh-modules" "--install https://x/y --all"; do
  # shellcheck disable=SC2086
  run $bad >/dev/null 2>&1 && fail "'$bad' was accepted"
done

# --refresh-stale: only the dressed themes whose source changed, with their own accent and forced mode
new_home rs
for t in same moved forced vanished; do
  mk "$t" "#1e222a" "#abb2bf" "#61afef"
  mkdir -p "$themes/$t/.git/refs/heads"
  echo "ref: refs/heads/main" >"$themes/$t/.git/HEAD"
  echo 0123456789abcdef0123456789abcdef01234567 >"$themes/$t/.git/refs/heads/main"
done
mk nogit "#1e222a" "#abb2bf" "#61afef"
{ run same && run moved --accent '#E5C07B' && run forced --light && run vanished && run nogit; } >/dev/null 2>&1 || fail "refresh-stale: dressing the fixtures failed"
run --refresh-stale >"$scratch/rs.out" 2>&1 || fail "--refresh-stale with nothing stale failed"
grep -qx 'refreshed 0, up to date 5, source gone 0, failed 0' "$scratch/rs.out" || fail "--refresh-stale with nothing stale: $(cat "$scratch/rs.out")"
sum_same=$(tree_sum "$themes/${P}same")
echo 1111111111111111111111111111111111111111 >"$themes/moved/.git/refs/heads/main"
echo 2222222222222222222222222222222222222222 >"$themes/forced/.git/refs/heads/main"
rm -rf "$themes/vanished"
echo "${P}moved" >"$home/.local/state/omarchy/current/theme.name"
run --refresh-stale >"$scratch/rs.out" 2>"$scratch/rs.err"; rc=$?
[[ $rc == 0 ]] || fail "--refresh-stale failed ($rc): $(cat "$scratch/rs.err")"
grep -qx 'refreshed 2, up to date 2, source gone 1, failed 0' "$scratch/rs.out" || fail "--refresh-stale: the summary: $(cat "$scratch/rs.out")"
grep -q "${P}vanished: its source theme vanished is gone" "$scratch/rs.out" || fail "--refresh-stale: the gone source is not reported"
[[ -d $themes/${P}vanished ]] || fail "--refresh-stale removed the dressed theme of a gone source"
[[ $(tree_sum "$themes/${P}same") == "$sum_same" ]] || fail "--refresh-stale touched a theme whose source did not change"
grep -q '"sourceCommit": "1111111111111111111111111111111111111111"' "$themes/${P}moved/.dressed" || fail "--refresh-stale: moved is not dressed from the new commit"
grep -q '"accent": "#e5c07b"' "$themes/${P}moved/.dressed" || fail "--refresh-stale: the accent override was lost"
{ grep -q '"sourceCommit": "2222222222222222222222222222222222222222"' "$themes/${P}forced/.dressed" && grep -q '"forcedMode": "light"' "$themes/${P}forced/.dressed" && grep -q '"mode": "light"' "$themes/${P}forced/.dressed"; } || fail "--refresh-stale: the forced mode was lost"
grep -q "omarchy theme set ${P}moved" "$scratch/rs.out" || fail "--refresh-stale: the active theme's reload command is not printed"
grep -q "omarchy theme set ${P}forced" "$scratch/rs.out" && fail "--refresh-stale: a reload command for a theme that is not active"
{ [[ ! -e $home/omarchy-calls && $(cat "$home/.local/state/omarchy/current/theme.name") == "${P}moved" ]] && ! leftover; } || fail "--refresh-stale called Omarchy, switched, or left a temporary folder"
run --list | grep -q 'source updated' && fail "--refresh-stale: a dressed theme still shows its source as updated"
# a refresh that fails is reported and the others still go on
echo 3333333333333333333333333333333333333333 >"$themes/moved/.git/refs/heads/main"
echo 4444444444444444444444444444444444444444 >"$themes/forced/.git/refs/heads/main"
printf 'accent = \n' >"$themes/moved/colors.toml"
run --refresh-stale >"$scratch/rs.out" 2>"$scratch/rs.err"; rc=$?
{ [[ $rc == 1 ]] && grep -qx 'refreshed 1, up to date 2, source gone 1, failed 1' "$scratch/rs.out" && grep -q 'moved' "$scratch/rs.err"; } || fail "--refresh-stale with a failing theme: $rc $(cat "$scratch/rs.out") $(cat "$scratch/rs.err")"
grep -q '"sourceCommit": "4444444444444444444444444444444444444444"' "$themes/${P}forced/.dressed" || fail "--refresh-stale: a failure stopped the others"

# ---- --install URL: a stub `omarchy` that installs the way omarchy-theme-install names the folder (same bash rule), and records argv
mkdir -p "$scratch/bin2"
cat >"$scratch/bin2/omarchy" <<'STUB'
#!/bin/bash
echo "omarchy $*" >>"$HOME/omarchy-calls"
if [[ "$1 $2" == "theme install" ]]; then
  [[ -n ${STUB_FAIL:-} ]] && exit 1
  [[ -n ${STUB_NOFOLDER:-} ]] && exit 0
  REPO_PATH="$3"
  [[ $REPO_PATH != *"://"* && $REPO_PATH == *:* && ${REPO_PATH%%:*} != */* ]] && REPO_PATH="${REPO_PATH#*:}"
  name=$(basename -- "$REPO_PATH" .git | sed -E 's/^omarchy-//; s/-theme$//' | tr '[:upper:]' '[:lower:]')
  mkdir -p "$HOME/.config/omarchy/themes/$name"
  printf 'background = "#1e222a"\nforeground = "#abb2bf"\naccent = "#61afef"\nred = "#e06c75"\nyellow = "#e5c07b"\ngreen = "#98c379"\ncyan = "#56b6c2"\nblue = "#61afef"\nmagenta = "#c678dd"\n' >"$HOME/.config/omarchy/themes/$name/colors.toml"
  echo "$name" >"$HOME/.local/state/omarchy/current/theme.name" # omarchy theme install sets the theme it installs
fi
exit 0
STUB
chmod +x "$scratch/bin2/omarchy"
runi() { env -i PATH="$scratch/bin2:/usr/bin" HOME="$home" OMARCHY_PATH="$omarchy" OMARCHY_PACKAGED_THEMES_PATH="$scratch/none" SOURCE_DATE_EPOCH=1800000000 LANG=C.UTF-8 ${STUB_FAIL:+STUB_FAIL=1} ${STUB_NOFOLDER:+STUB_NOFOLDER=1} "$root/dress" "$@"; }
active() { echo "$1" >"$home/.local/state/omarchy/current/theme.name"; }
names() { find "$themes" -mindepth 1 -maxdepth 1 -printf '%f '; }
calls() { cat "$home/omarchy-calls" 2>/dev/null; }
# omarchy-theme-install's own naming rule, as bash
omarchy_name() {
  local r=$1
  [[ $r != *"://"* && $r == *:* && ${r%%:*} != */* ]] && r=${r#*:}
  basename -- "$r" .git | sed -E 's/^omarchy-//; s/-theme$//' | tr '[:upper:]' '[:lower:]'
}

# the name rule: the python one against the bash one, on URLs of each shape
new_home j
active macos-dusk
for url in 'https://github.com/OldJobobo/omarchy-alpine-60-theme' 'https://github.com/erikrjohansson/omarchy-sleighride-theme.git' \
  'git@github.com:user/Omarchy-Big-Blue-THEME.git' 'git@host:omarchy-plain-theme.git' 'https://example.com/a/b/Mixed_Case.git/' \
  'https://example.com/x/omarchy-omarchy-x-theme-theme'; do
  want=$(omarchy_name "$url")
  rm -f "$home/omarchy-calls"
  runi --install "$url" --no-switch >"$scratch/out" 2>&1 || fail "install $url: failed: $(cat "$scratch/out")"
  [[ -d $themes/macos-$want && -d $themes/$want ]] || fail "install $url: expected the folders $want and macos-$want, got $(names)"
  [[ $(calls | head -1) == "omarchy theme install $url" ]] || fail "install $url: omarchy was not called with the URL as one argument: $(calls)"
done
# (omarchy strips -theme before lowercasing, so an uppercase -THEME stays: the rule is mirrored, not fixed)
for n in alpine-60 sleighride omarchy-big-blue-theme plain mixed_case omarchy-x-theme; do
  [[ -d $themes/$n ]] || fail "install: the derived name $n is off: $(names)"
done

# a look that is on: dressed, then switched to the dressed theme, never the raw one
new_home k
active macos-dusk
runi --install https://github.com/u/omarchy-frost-theme >"$scratch/out" 2>&1 || fail "install: failed: $(cat "$scratch/out")"
[[ $(calls) == $'omarchy theme install https://github.com/u/omarchy-frost-theme\nomarchy theme set macos-frost' ]] || fail "install with the look on: wrong calls: $(calls)"
grep -q 'Contrast on the Glassy surface' "$scratch/out" || fail "install: no contrast report"
grep -q 'Switched to macos-frost' "$scratch/out" || fail "install: the switch is not reported"
grep -q 'Not switched' "$scratch/out" && fail "install: said not switched after switching"
[[ -f $themes/macos-frost/.dressed ]] || fail "install: not dressed"

# the look is read before the install (which sets the raw theme and would hide it). Each way the look is on:
for on in glassy glassy-light macos-anything; do
  new_home l
  active "$on"
  runi --install https://github.com/u/omarchy-frost-theme >/dev/null 2>&1
  [[ $(calls | tail -1) == "omarchy theme set macos-frost" ]] || fail "install with active '$on': no switch: $(calls)"
done
new_home l
mkdir -p "$themes/marked" && touch "$themes/marked/.omatosh"
active marked
runi --install https://github.com/u/omarchy-frost-theme >/dev/null 2>&1
[[ $(calls | tail -1) == "omarchy theme set macos-frost" ]] || fail "install with a .omatosh marker: no switch: $(calls)"

# the look is off: dressed, not switched, the command is printed
new_home m
active alpine-60
runi --install https://github.com/u/omarchy-frost-theme >"$scratch/out" 2>&1 || fail "install look off: failed"
[[ $(calls | grep -c 'theme set') == 0 ]] || fail "install with the look off: switched: $(calls)"
{ grep -q 'omarchy theme set macos-frost' "$scratch/out" && grep -q 'Not switched' "$scratch/out"; } || fail "install look off: the command is not printed"
[[ -d $themes/macos-frost ]] || fail "install look off: not dressed"
rm -f "$home/.local/state/omarchy/current/theme.name" "$home/omarchy-calls"
runi --install https://github.com/u/omarchy-glass-theme >/dev/null 2>&1 || fail "install with no active theme name: failed"
[[ $(calls | grep -c 'theme set') == 0 ]] || fail "install with no active theme name: switched"

# --no-switch, even with the look on
new_home n
active macos-dusk
runi --install https://github.com/u/omarchy-frost-theme --no-switch >"$scratch/out" 2>&1 || fail "--no-switch: failed"
[[ $(calls | grep -c 'theme set') == 0 ]] || fail "--no-switch: switched"
grep -q 'omarchy theme set macos-frost' "$scratch/out" || fail "--no-switch: the command is not printed"
run dusk --no-switch >/dev/null 2>&1 && fail "--no-switch without --install was accepted"

# already installed: not installed again (omarchy would delete and re-clone it), only dressed; --accent passes through
new_home o
active macos-dusk
mk frost "#f3f3f3" "#202020" "#0067c0"
echo mine >"$themes/frost/mine.txt"
runi --install https://github.com/u/omarchy-frost-theme --accent '#E0457B' >"$scratch/out" 2>&1 || fail "install of an installed theme: failed: $(cat "$scratch/out")"
[[ $(calls) == "omarchy theme set macos-frost" ]] || fail "install of an installed theme: reinstalled or wrong calls: $(calls)"
[[ -f $themes/frost/mine.txt ]] || fail "install of an installed theme: the source was touched"
{ grep -q 'already installed' "$scratch/out" && grep -q 'omarchy theme update' "$scratch/out"; } || fail "install of an installed theme: not said"
grep -q '#e0457b' "$themes/macos-frost/.dressed" || fail "install: --accent did not reach the dressing"

# a URL that is no argument: refused before anything runs
new_home p
for bad in '-oProxyCommand=x' '--upload-pack=x' '' 'https://example.com/..' 'https://example.com/.git' 'https://example.com/a b.git' \
  'https://example.com/%24x.git' 'https://example.com/_x-theme.git'; do
  rm -f "$home/omarchy-calls"
  runi --install="$bad" >"$scratch/out" 2>&1 && fail "install: URL '$bad' was accepted"
  [[ ! -e $home/omarchy-calls ]] || fail "install: URL '$bad' reached omarchy"
done
runi --install -evil >/dev/null 2>&1 && fail "install: '--install -evil' was accepted"
runi --install https://github.com/u/omarchy-x-theme dusk >/dev/null 2>&1 && fail "install with a theme name was accepted"
runi --install https://github.com/u/omarchy-x-theme --list >/dev/null 2>&1 && fail "install with --list was accepted"
[[ ! -e $themes/x && ! -e $home/omarchy-calls ]] || fail "a refused call installed something"

# the install fails: nothing else runs, non-zero
new_home q
active macos-dusk
STUB_FAIL=1 runi --install https://github.com/u/omarchy-frost-theme >"$scratch/out" 2>&1 && fail "a failed install exited 0"
[[ $(calls) == "omarchy theme install https://github.com/u/omarchy-frost-theme" ]] || fail "a failed install went on: $(calls)"
[[ -z $(names) ]] || fail "a failed install left folders: $(names)"
# the install exits 0 but leaves no folder of the name derived: refused, not dressed
rm -f "$home/omarchy-calls"
STUB_NOFOLDER=1 runi --install https://github.com/u/omarchy-frost-theme >"$scratch/out" 2>&1 && fail "an install with no folder exited 0"
grep -q 'is not there' "$scratch/out" || fail "an install with no folder: no message"
{ [[ -z $(names) ]] && [[ $(calls | grep -c 'theme set') == 0 ]]; } || fail "an install with no folder went on"

# the install works, the dressing refuses: the theme stays installed raw, said so, non-zero, no switch
new_home r
active macos-dusk
mkdir -p "$themes/broken"
printf 'accent = \n' >"$themes/broken/colors.toml"
runi --install https://github.com/u/omarchy-broken-theme >"$scratch/out" 2>&1 && fail "a failed dressing exited 0"
grep -q 'stays installed raw' "$scratch/out" || fail "a failed dressing: not said that the theme stays installed"
{ [[ -d $themes/broken ]] && [[ $(calls | grep -c 'theme set') == 0 ]]; } || fail "a failed dressing: switched, or the raw theme went"

# ---- install.sh and uninstall.sh with a dressed theme: a reinstall refreshes its module, uninstall removes it and its settings files
new_home s
mk dusk "#1e222a" "#abb2bf" "#61afef"
cfg=$home/.config/omatosh
runsh() { env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 "$@"; }
runsh "$root/install.sh" --files-only >/dev/null 2>&1 || fail "install: failed"
run dusk >/dev/null 2>&1
echo '-- old' >>"$themes/macos-dusk/glassy.lua"
runsh "$root/install.sh" --files-only >/dev/null 2>&1 || fail "reinstall with a dressed theme failed"
cmp -s "$root/lua/glassy.lua" "$themes/macos-dusk/glassy.lua" || fail "reinstall: the dressed theme's glassy.lua was not brought up to date"
[[ -f $cfg/foot-macos-dusk.ini ]] || fail "reinstall: lost the dressed theme's terminal settings"
mkdir -p "$themes/mine" && echo keep >"$themes/mine/colors.toml"
runsh "$root/uninstall.sh" >/dev/null 2>&1 || fail "uninstall with a dressed theme failed"
{ [[ ! -e $themes/macos-dusk && ! -e $themes/glassy ]] && [[ -d $themes/mine ]]; } || fail "uninstall: left the dressed theme, or removed a foreign one"
[[ ! -e $cfg/foot-macos-dusk.ini && ! -e $cfg/ghostty-macos-dusk.conf ]] || fail "uninstall: left the dressed theme's terminal settings"
# a dressed theme is not the one to go back to: with it active and nothing else recorded, uninstall refuses
new_home t
echo tokyo >"$home/.local/state/omarchy/current/theme.name"
runsh "$root/install.sh" --files-only >/dev/null 2>&1
mk dusk "#1e222a" "#abb2bf" "#61afef"
run dusk >/dev/null 2>&1
[[ $(cat "$home/.local/state/omatosh/previous-theme") == tokyo ]] || fail "install: the previous theme is not recorded"
echo macos-dusk >"$home/.local/state/omarchy/current/theme.name"
runsh "$root/install.sh" --files-only >/dev/null 2>&1
[[ $(cat "$home/.local/state/omatosh/previous-theme") == tokyo ]] || fail "reinstall with a dressed theme active: the previous theme was overwritten"

((failed == 0)) && echo "dress: ok"
exit "$failed"
