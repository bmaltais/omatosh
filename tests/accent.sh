#!/bin/bash
# ./accent in scratch homes, with a stub `omarchy-theme-refresh`: nothing outside a temporary folder is read or written, and
# Omarchy itself is never called. Prints a FAIL line per problem; exits 1 on any. scripts/check runs it.
# The colour logic itself is tested by tests/accent_test.py.
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
failed=0
fail() { echo "FAIL: $*"; failed=1; }

mkdir -p "$scratch/bin"
cat >"$scratch/bin/omarchy-theme-refresh" <<'STUB'
#!/bin/bash
echo "refresh" >>"$HOME/calls"
STUB
chmod +x "$scratch/bin/omarchy-theme-refresh"

new_home() {
  home=$scratch/$1
  themes=$home/.config/omarchy/themes
  state=$home/.local/state/omatosh
  cur=$home/.local/state/omarchy/current
  mkdir -p "$cur"
  env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 "$root/install.sh" --files-only >/dev/null 2>&1 || fail "install --files-only failed in $1"
}
run() { env -i PATH="$scratch/bin:/usr/bin:/usr/sbin" HOME="$home" LANG=C.UTF-8 "$root/accent" "$@"; }
sums() { (cd "$themes" && find . -type f -print0 | sort -z | xargs -0 sha256sum); }
accent_of() { grep -oE '^accent = "#[0-9a-f]{6}"' "$themes/$1/colors.toml" | grep -oE '#[0-9a-f]{6}'; }
wallpaper() { # wallpaper NAME MAGICK-ARGS... : an image the current background link points to
  local name=$1
  shift
  magick "$@" "$home/$name" && ln -nsf "$home/$name" "$cur/background"
}

# ---- fresh install: nothing is overridden, and --status says so
new_home a
pristine=$(sums)
run --status | grep -q 'shipped blue' || fail "status: not the shipped blue in a fresh home"

# ---- a colour: both themes, all five places, nothing else, state recorded once
echo glassy >"$cur/theme.name"
run '#cc3311' >"$scratch/out" 2>&1 || fail "accent COLOR failed: $(cat "$scratch/out")"
grep -qx refresh "$home/calls" || fail "COLOR: Omarchy was not refreshed with an Glassy theme active"
for t in glassy glassy-light; do
  a=$(accent_of "$t")
  [[ $a != "#78a8ff" && $a != "#1f5fd6" ]] || fail "$t: accent not changed"
  s=$(grep -oE '^selection = "#[0-9a-f]{6}"' "$themes/$t/colors.toml" | grep -oE '#[0-9a-f]{6}')
  grep -qx "selection-background=${s#\#}" "$themes/$t/foot.ini" || fail "$t: foot.ini selection is not $s"
  grep -qx "selection-background = $s" "$themes/$t/ghostty.conf" || fail "$t: ghostty.conf selection is not $s"
  # only those lines differ from the shipped theme
  changed=$(diff -r "$root/themes/$t" "$themes/$t" | grep -c '^>' || true)
  [[ $changed == 4 ]] || fail "$t: $changed lines changed, expected 4 (accent and selection in colors.toml, foot, ghostty)"
done
[[ -f $state/accent.json ]] || fail "COLOR: no accent.json"
first=$(sha256sum "$state/accent.json")
after=$(sums)
run '#cc3311' >/dev/null 2>&1
[[ $(sums) == "$after" ]] || fail "COLOR twice: files differ (not idempotent)"
[[ $(sha256sum "$state/accent.json") == "$first" ]] || fail "COLOR twice: the recorded originals changed"
run '#CC3311' >/dev/null 2>&1 && [[ $(sums) == "$after" ]] || fail "uppercase colour: different result"
run --status | grep -q 'following #cc3311' || fail "status: not following #cc3311"

# ---- reinstall keeps the accent; a fresh install with the old record still resets to the shipped files exactly
env -i PATH="/usr/bin" HOME="$home" LANG=C.UTF-8 "$root/install.sh" --files-only >/dev/null 2>&1
[[ $(sums) == "$after" ]] || fail "reinstall: the accent was lost"
run --reset --no-refresh >/dev/null 2>&1 || fail "reset failed"
[[ $(sums) == "$pristine" ]] || fail "reset: the themes are not byte-for-byte the shipped ones"
[[ ! -e $state/accent.json ]] || fail "reset: accent.json left"
run --reset 2>&1 | grep -q 'Nothing to reset' || fail "reset twice: no message"

# ---- refresh only when an Glassy theme is active; --no-refresh never
: >"$home/calls"
echo tokyo-night >"$cur/theme.name"
run '#3366cc' >"$scratch/out" 2>&1
[[ ! -s $home/calls ]] || fail "refreshed with another theme active"
grep -q 'omarchy theme set' "$scratch/out" || fail "no hint when the active theme is another"
echo glassy >"$cur/theme.name"
run '#3366cc' --no-refresh >/dev/null 2>&1
[[ ! -s $home/calls ]] || fail "--no-refresh refreshed"
run --reset >/dev/null 2>&1
[[ $(wc -l <"$home/calls") == 1 ]] || fail "reset did not refresh once"
[[ $(sums) == "$pristine" ]] || fail "reset 2: not the shipped themes"

# ---- from the wallpaper; the wallpaper link is not changed by the (stub) refresh
wallpaper red.png -size 300x200 xc:#d01a1a
link_before=$(readlink "$cur/background")
run --from-wallpaper >"$scratch/out" 2>&1 || fail "--from-wallpaper failed: $(cat "$scratch/out")"
[[ $(readlink "$cur/background") == "$link_before" ]] || fail "wallpaper link changed"
a=$(accent_of glassy)
(( 16#${a:1:2} > 16#${a:3:2} + 60 && 16#${a:1:2} > 16#${a:5:2} + 60 )) || fail "wallpaper red: accent is not red ($a)"
grep -q 'dominant colour' "$scratch/out" || fail "no dominant colour line"
# an explicit file wins over the link
wallpaper grey.png -size 300x200 xc:#808080
run --from-wallpaper "$home/red.png" --no-refresh >/dev/null 2>&1 || fail "--from-wallpaper FILE failed"
[[ $(accent_of glassy) == "$a" ]] || fail "--from-wallpaper FILE: not the same result as the link to the same picture"
# a grey wallpaper falls back to the shipped accent and says so
run --from-wallpaper >"$scratch/out" 2>&1 || fail "grey wallpaper: failed"
grep -q 'no vibrant colour' "$scratch/out" || fail "grey wallpaper: no message"
[[ $(sums) == "$pristine" ]] || fail "grey wallpaper: not back to the shipped accent"

# ---- a video, a missing file, an unreadable file: said, and nothing changed
run '#cc3311' --no-refresh >/dev/null 2>&1
changed=$(sums)
touch "$home/clip.mp4" && ln -nsf "$home/clip.mp4" "$cur/background"
run --from-wallpaper >"$scratch/out" 2>&1 && fail "video: exit 0"
grep -q 'video' "$scratch/out" || fail "video: not said"
echo junk >"$home/junk.png"
run --from-wallpaper "$home/junk.png" >"$scratch/out" 2>&1 && fail "unreadable: exit 0"
run --from-wallpaper "$home/none.png" >"$scratch/out" 2>&1 && fail "missing: exit 0"
run notacolour >/dev/null 2>&1 && fail "bad colour accepted"
[[ $(sums) == "$changed" ]] || fail "a refused request changed files"
run --reset --no-refresh >/dev/null 2>&1

# ---- a folder without the marker is never touched; the other theme still is
rm "$themes/glassy-light/.omatosh"
before_light=$(cd "$themes/glassy-light" && find . -type f -print0 | sort -z | xargs -0 sha256sum)
run '#cc3311' --no-refresh >/dev/null 2>&1
[[ $(cd "$themes/glassy-light" && find . -type f -print0 | sort -z | xargs -0 sha256sum) == "$before_light" ]] || fail "touched a theme without the marker"
[[ $(accent_of glassy) != "#78a8ff" ]] || fail "marked theme not changed"
run --reset --no-refresh >/dev/null 2>&1

# ---- a theme file that was edited after we wrote it is left alone by reset, and the edit becomes the new original on apply
new_home b
run '#cc3311' --no-refresh >/dev/null 2>&1
sed -i 's/^muted = .*/muted = "#999999"/' "$themes/glassy/colors.toml"   # an edit elsewhere in the file: not ours, kept
run --reset --no-refresh >/dev/null 2>&1
grep -q '^muted = "#999999"' "$themes/glassy/colors.toml" || fail "reset lost an edit of another line"
[[ $(accent_of glassy) == "#78a8ff" ]] || fail "reset: accent not back with another line edited"

# ---- a theme with an unexpected file layout is refused whole, nothing written
new_home c
sed -i 's/^selection-background=.*//' "$themes/glassy/foot.ini"
before=$(sums)
run '#cc3311' --no-refresh >"$scratch/out" 2>&1 && fail "layout change: exit 0"
[[ $(sums) == "$before" ]] || fail "layout change: files written"
grep -q 'not touching' "$scratch/out" || fail "layout change: no message"

# ---- dressed themes: ./accent dresses them again with the colour, and never edits slots in them
dressrun() { env -i PATH="$scratch/bin:/usr/bin:/usr/sbin" HOME="$home" OMARCHY_PATH="$scratch/none" OMARCHY_PACKAGED_THEMES_PATH="$scratch/none" SOURCE_DATE_EPOCH=1800000000 LANG=C.UTF-8 "$root/dress" "$@"; }
mktheme() { # mktheme NAME BACKGROUND FOREGROUND ACCENT
  mkdir -p "$themes/$1"
  printf 'background = "%s"\nforeground = "%s"\naccent = "%s"\nred = "#e06c75"\nyellow = "#e5c07b"\ngreen = "#98c379"\ncyan = "#56b6c2"\nblue = "#61afef"\nmagenta = "#c678dd"\n' "$2" "$3" "$4" >"$themes/$1/colors.toml"
}
dressed_accent() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("accent", "-"))' "$themes/$1/.dressed"; }
tree() { (cd "$1" && { find . -type f -print0 | sort -z | xargs -0 -r sha256sum; find . -type l -printf '%p -> %l\n' | sort; } | sha256sum); }
new_home e
mktheme dusk "#1e222a" "#abb2bf" "#61afef"
mktheme vanished "#1e222a" "#abb2bf" "#61afef"
{ dressrun dusk && dressrun vanished; } >/dev/null 2>&1 || fail "dressed: could not dress the fixtures"
rm -rf "$themes/vanished"
own=$(accent_of macos-dusk)
gone_before=$(tree "$themes/macos-vanished")
echo macos-dusk >"$cur/theme.name"
: >"$home/calls"
run '#cc3311' >"$scratch/out" 2>&1 || fail "dressed: accent COLOR failed: $(cat "$scratch/out")"
a=$(accent_of macos-dusk)
[[ $a != "$own" && $(dressed_accent macos-dusk) == "#cc3311" ]] || fail "dressed: the accent was not applied or not recorded ($a, $(dressed_accent macos-dusk))"
python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1] + "/colour")
import accent_colour as ac
assert ac.contrast(sys.argv[2], sys.argv[3]) >= 4.5, sys.argv[2]' "$root" "$a" "$(grep -oE '^background = "#[0-9a-f]{6}"' "$themes/macos-dusk/colors.toml" | grep -oE '#[0-9a-f]{6}')" || fail "dressed: the accent does not read on the surface"
grep -q 'macos-vanished.*source theme vanished is gone' "$scratch/out" || fail "dressed: a gone source is not said"
[[ $(tree "$themes/macos-vanished") == "$gone_before" ]] || fail "dressed: a theme whose source is gone was touched"
[[ $(grep -c . "$home/calls") == 1 ]] || fail "dressed: Omarchy not refreshed once with the dressed theme active"
! grep -q 'macos-' "$state/accent.json" || fail "dressed: slots were recorded for a dressed theme"
# ./dress keeps the accent; --accent theme gives it up
dressrun dusk >/dev/null 2>&1
[[ $(accent_of macos-dusk) == "$a" && $(dressed_accent macos-dusk) == "#cc3311" ]] || fail "dressed: a plain dress lost the accent"
run --status >"$scratch/out" 2>&1
grep -q 'macos-dusk.*yours: #cc3311' "$scratch/out" || fail "dressed: status does not show the accent: $(cat "$scratch/out")"
grep -q 'macos-vanished.*is gone' "$scratch/out" || fail "dressed: status does not say the source is gone"
# --status --json: the same facts as the text (which is pinned here), one JSON object, nothing else on stdout
run --status >"$scratch/status.txt" 2>&1
cmp -s "$scratch/status.txt" "$root/tests/accent-status.want" || fail "status: the text changed: $(diff "$root/tests/accent-status.want" "$scratch/status.txt")"
run --status --json >"$scratch/status.json" 2>"$scratch/status.err"; [[ $? == 0 && ! -s $scratch/status.err ]] || fail "status --json: failed or wrote to stderr"
jq -e '.mode == "given" and .base == "#cc3311" and ([.themes[] | select(.kind == "own") | .name] | sort == ["glassy", "glassy-light"])' "$scratch/status.json" >/dev/null || fail "status --json: mode, base or own themes: $(cat "$scratch/status.json")"
jq -e '[.themes[] | select(.kind == "own")] | all(.[]; (.accent | test("^#[0-9a-f]{6}$")) and (.accentContrast | type == "number") and (.selectionContrast | type == "number") and .override == null and (.surface | test("^#[0-9a-f]{6}$")))' "$scratch/status.json" >/dev/null || fail "status --json: an own theme record is incomplete"
jq -e '.themes[] | select(.name == "macos-dusk") | .kind == "dressed" and .override == "#cc3311" and .accent == "'"$a"'" and (.accentContrast >= 4.5) and (.selection | test("^#[0-9a-f]{6}$")) and (.selectionContrast | type == "number") and (.surface | test("^#[0-9a-f]{6}$")) and .sourceInstalled == true' "$scratch/status.json" >/dev/null || fail "status --json: the dressed record: $(jq -c '.themes[] | select(.name == "macos-dusk")' "$scratch/status.json")"
jq -e '.themes[] | select(.name == "macos-vanished") | .kind == "dressed" and .sourceInstalled == false' "$scratch/status.json" >/dev/null || fail "status --json: the vanished record"
run --json >/dev/null 2>&1 && fail "--json without --status was accepted"
run '#cc3311' --json --no-refresh >/dev/null 2>&1 && fail "--json with a colour was accepted"
dressrun dusk --accent theme >/dev/null 2>&1
[[ $(accent_of macos-dusk) == "$own" && $(dressed_accent macos-dusk) == "-" ]] || fail "dressed: --accent theme did not go back"
# a forced mode survives the accent; reset goes back to the theme's own accent and only touches themes that have one
dressrun dusk --light >/dev/null 2>&1
run '#cc3311' --no-refresh >/dev/null 2>&1
grep -q 'mode = "light"' "$themes/macos-dusk/colors.toml" || fail "dressed: the forced mode was lost by accent"
: >"$home/calls"
run --reset >"$scratch/out" 2>&1 || fail "dressed: reset failed: $(cat "$scratch/out")"
[[ $(dressed_accent macos-dusk) == "-" ]] || fail "dressed: reset kept the accent"
grep -q 'mode = "light"' "$themes/macos-dusk/colors.toml" || fail "dressed: reset lost the forced mode"
[[ $(grep -c . "$home/calls") == 1 ]] || fail "dressed: reset did not refresh once"
run --reset 2>&1 | grep -q 'Nothing to reset' || fail "dressed: a second reset found something"
# the look's own themes were never edited by all this
diff <(sums | grep -v "macos-\|\./dusk/") <(echo "$pristine") >"$scratch/diff" || fail "dressed: the shipped themes changed: $(head -5 "$scratch/diff")"
# a source that no longer parses: said, exit 1, that dressed theme as it was
printf 'accent = "#zzzzzz"\nbackground = "#1e222a"\n' >"$themes/dusk/colors.toml"
before_dusk=$(tree "$themes/macos-dusk")
run '#cc3311' --no-refresh >"$scratch/out" 2>&1 && fail "dressed: a broken source gave exit 0"
grep -q 'macos-dusk: not dressed again' "$scratch/out" || fail "dressed: a broken source is not said"
[[ $(tree "$themes/macos-dusk") == "$before_dusk" ]] || fail "dressed: a failed re-dress changed the folder"
# dressed themes alone are enough: no theme of the look's own installed
rm -rf "$themes/glassy" "$themes/glassy-light"
mktheme dusk "#1e222a" "#abb2bf" "#61afef"
run '#cc3311' --no-refresh >/dev/null 2>&1 || fail "dressed: not accepted with only dressed themes installed"
[[ $(dressed_accent macos-dusk) == "#cc3311" ]] || fail "dressed: only-dressed: accent not applied"

# ---- uninstall forgets the record
new_home d
run '#cc3311' --no-refresh >/dev/null 2>&1
env -i PATH="$scratch/bin:/usr/bin" HOME="$home" LANG=C.UTF-8 "$root/uninstall.sh" >/dev/null 2>&1
[[ ! -e $state/accent.json ]] || fail "uninstall: accent.json left"

((failed == 0)) || echo "accent.sh: FAILED"
exit "$failed"
