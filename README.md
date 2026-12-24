# omatosh

Glassy: windows that look and act more like recent macOS, on [Omarchy](https://omarchy.org).
It is two ordinary Omarchy themes (dark and light) and an install script, and it can dress any other Omarchy theme in the look
(`./dress`, below). Nothing of Omarchy's is
edited, so `omarchy update` keeps working.

*Not affiliated with, endorsed by or sponsored by Apple. macOS is a trademark of Apple Inc. omatosh uses no Apple
wallpaper, font, icon, sound or logo; the name only says what the look is going for.*

![Glassy dark](docs/glassy-dark.jpg)
![Glassy light](docs/glassy-light.jpg)

Frosted-glass windows with big rounded corners and soft shadows, titlebars with red / yellow / green
buttons on the left (symbols show when the pointer is over them, grey when the window is not
focused), see-through foot and Ghostty terminals, and a slim frosted-glass top bar like the macOS menu bar (below).

**No wallpapers.** The look ships none: a theme with no `backgrounds/` folder gets a background drawn from its colours by
Omarchy. To get wallpapers, pick themes from the Omarchy marketplace: `omarchy theme install URL`, then
`./dress --install URL` to wear the look (with [omalook](https://github.com/bmaltais/omalook): `omalook dress --install URL`),
or dress a local theme with `./dress THEME`. The screenshots above were taken over NASA public-domain pictures that are no longer
shipped (see `CREDITS.md`).

## Install

```bash
git clone https://github.com/bmaltais/omatosh.git
cd omatosh
./install.sh
```

It copies `glassy` and `glassy-light` into `~/.config/omarchy/themes/`, and refuses to overwrite a
folder of that name that it did not make. It does not switch theme. Do that with:

```bash
omarchy theme set glassy          # or: omarchy theme set glassy-light
```

Do not use `omarchy theme install <url>` for these: Omarchy drops Lua files and terminal configs from a
theme installed that way, and Glassy needs both.

## Settings

A small panel tunes the look: **Appearance** (dark or light), **Corners**, **Shadow**, **Glass**, **Blur** and
which side the window **Buttons** are on, with a reset. It is an Omarchy shell plugin that the installer
copies in but does not turn on. Turn it on, and it puts an icon on the bar:

```bash
omarchy plugin enable io.github.bmaltais.glassy --section right
```

![Glassy settings](docs/settings.jpg)

`omarchy-shell io.github.bmaltais.glassy toggle` opens it from a key binding. In the panel, the arrow keys (or
`j` `k` `h` `l`) move between rows and change values, Enter presses, Esc closes. If no Glassy theme is on, it
says so and offers to switch to one.

The values are kept in `~/.config/omatosh/glassy.conf` (it follows `XDG_CONFIG_HOME`), plain `key = value` lines
that you can edit or script, and `omarchy update` and a reinstall leave them alone:

```
corners = 18      pixels, 0 to 28
shadow = 50       0 to 100
glass = 50        0 to 100
blur = 50         0 to 100
buttons = left    left or right
```

50 is the look as designed, 0 is none (no shadow, solid, no blur) and 100 is about twice, or for
glass the most see-through that keeps text readable. A missing file, a
missing key or a bad value is that key's default, with no config error. `plugin/glassy-settings` (also
installed with the plugin) reads and writes the file: `glassy-settings set glass 70`, `glassy-settings reset`.
Appearance is not in the file; it is the theme in use (`omarchy theme set glassy-light`).

Notes:

- Glass sets how see-through the terminals and the titlebars are, and never past where the theme's text keeps a
  4.5:1 contrast over both a black and a white backdrop (an opacity of 0.54). Windows of other apps get their
  see-through look from Omarchy's own Glassy window toggle, which this does not change.
- Blur 0 turns Hyprland's blur off. A setting never turns blur or shadows on under Omarchy's no-animations toggle.
- Ghostty follows a change at once. foot reads its settings for new windows only.
- The terminal settings reach the themes through small files in `~/.config/omatosh/` that the themes include;
  the installer makes them, and the panel rewrites them.

## Menu bar

![The bar in Glassy dark and light](docs/menubar.jpg)

The themes also restyle Omarchy's own top bar: 24 px high, the theme's colours over frosted glass (the same glass as the titlebars
and terminals, with the text kept at 4.5:1 over a black and a white wallpaper), blurred behind. Omarchy's menu icon and workspaces stay on the left,
its widgets where you put them; the clock moves to the far right, as in macOS, when you turn the extra on. There are no File / Edit menus: Omarchy cannot offer an app's real menus to a shell, and fake ones would do nothing.

The theme alone gives the height and the glass colours. What a theme cannot set, the `menubar` extra does:

```bash
./extras on menubar     # bar background opaque (the theme's own glass), position top, clock like Tue 23 Dec 14:05, at the far right
./extras off menubar    # puts back what was there (the clock to its old place); a setting or the clock you changed since is kept
```

It goes through `omarchy bar` only, moves no widget but the clock (to the end of the right section, keeping its options; the widgets in the centre sections stay and meet in the middle), adds and removes none, remembers what was there in `~/.local/state/omatosh/menubar.json`, and sets
the clock's format only if the clock has one of its own on the bar (Omarchy can set a format but not take it back out). The glass shows only while the
bar's background is `opaque`; Omarchy's `glassy` background is capped at too little alpha to keep the text readable, and `none` draws no background
(the slim height stays). The Glass setting of the panel does not move the bar; Blur does. Every decision, with its measurement, is in
[docs/menubar.md](docs/menubar.md).

## Dress any Omarchy theme (experimental)

Glassy can wear any other Omarchy theme's colours and wallpapers. `./dress THEME` writes `macos-THEME` into
`~/.config/omarchy/themes/` (a *dressed theme*), rendered for this look; the theme itself is read, never changed.

```bash
./dress frost                  # then: omarchy theme set macos-frost
./dress frost --light          # --dark / --light force the variant (not remembered: dressing again follows the theme)
./dress frost --accent '#e0457b'   # your accent instead of the theme's; kept for the next time, `--accent theme` gives it up
./dress --install https://github.com/erikrjohansson/omarchy-sleighride-theme [--no-switch]
./dress --list [--json]        # the dressed themes, whether their source changed or went away (--json: for a panel)
./dress --remove frost         # deletes macos-frost (a folder this command made, never the active theme)
./dress --refresh-modules      # copy the current glassy.lua into every dressed theme (install.sh does it)
./accent '#e0457b' | --from-wallpaper [FILE] | --reset | --status [--json]
```

`--install` runs `omarchy theme install URL`, dresses the result, and switches to it when the macOS look is on. `./accent` sets
the accent colour of Glassy's own themes and dresses every dressed theme again with it (see "Accent" below).

**Themes you install from the marketplace.** A theme installed with `omarchy theme install`, the Super+Space menu or the
marketplace plugin is a raw folder in `~/.config/omarchy/themes`: set, but not dressed. Dress them in four steps:

1. Install themes by any route.
2. `./dress --available` lists the installed themes that could be dressed, and why one cannot (a missing key, no `colors.toml`).
3. `./dress --all` dresses every one of yours that is not dressed yet and switches nothing (`omarchy theme set macos-THEME` to use one).
4. `./dress --refresh-stale` dresses again the themes whose source changed after `omarchy theme update`.

```bash
./dress --available            # name, origin (user, omarchy), mode, and "dressed", "not dressed" or why not
./dress --available --json     # the same as a JSON array: name, origin, mode, dressed, canDress, reason (null when it can)
./dress --all                  # dress your installed themes that are not dressed yet; one that fails is reported, the rest go on
./dress --all --light          # (or --dark) forced mode for the ones it dresses now
./dress --all --include-omarchy    # Omarchy's own themes too (about twenty), not just the ones you installed
./dress --refresh-stale        # dress again every dressed theme whose source commit changed, keeping its accent and forced mode
```

`--available` leaves out the look's own themes, every dressed theme and the other look's themes (Windows, Omadows), and ignores a
symlinked folder. `--all` exits 1 when any theme failed, but dresses the others, and ends with a line such as
`dressed 3, skipped 1 already dressed, failed 0`. `--refresh-stale` reads a theme's commit from its `.git` folder, so it sees what
`omarchy theme update` changed; a dressed theme whose source is gone is named and left as it is, and when the active theme is
refreshed it prints the `omarchy theme set` command that loads it. Picking a raw theme in Omarchy's own picker while the look is on
drops the look (there is no redress hook here, unlike omadows): run `./dress --all` once, then pick the `macos-` one.

What the dresser writes: `colors.toml`, `shell.bar.toml` (the menu bar, from the palette), `hyprland.lua`, `foot.ini`, `ghostty.conf`, `glassy.lua`, the `.omatosh` marker and a
`.dressed` file (look, source, source commit, mode, date, the rules that fired, accent, forced mode), plus one symlink per
wallpaper file of the source. Safety: wallpapers are linked, never copied (their licence is the theme's, and removing the
source breaks them: `--list` says so); only regular files are linked and a symlink in the source is never followed; no Lua,
terminal config or app file of the source is ever copied; only a folder holding a `.dressed` made here is touched, written
into a temporary folder and renamed, so a failure leaves the old folder or none; theme names are checked.
Terminal see-through settings reach a dressed theme through `~/.config/omatosh/foot-macos-THEME.ini` and
`ghostty-macos-THEME.conf`, which `plugin/glassy-settings` writes (a dressed theme is also covered by the Glass setting and the panel).

### The colour rules

All of them are in `colour/dress_colour.py`, and the report of `./dress` (and `rules` in `.dressed`) names each one that fired.

- **Mode** follows the theme: only a `mode = "light"` is light (as for Omarchy); `--light` / `--dark` force it.
- **Surfaces** keep the hue of the theme's background; its saturation is capped at 0.25 and its lightness clamped into a band:
  **dark 8-16 %, light 92-97.5 %** (HSL; Glassy's own backgrounds are at 11 % and 97.5 %). The other three surfaces
  follow at Glassy's lightness offsets. Under a forced mode the Glassy lightness is used (the theme's belongs to the other mode)
  and the hue stays.
- **Glass, blur, shadows, borders, titlebar tokens** are Glassy's own, unchanged: foot alpha 0.62 dark / 0.73 light, Ghostty
  opacity the same (a light Ghostty gets its darker base from its own surface, colour x opacity^0.535), blur brightness
  0.8 / 1.0, vibrancy 0.45, borders white at low alpha (dark `ffffff3d`/`ffffff24`, light `ffffffbf`/`ffffff8c`), the same
  shadows and bar alphas. The focus border is white, not the accent, as in Glassy. Titlebar buttons and their side come from `glassy.lua`.
- **Accent** is the theme's accent at 4.5:1 on the clamped surface (lightness only moves); a neon accent keeps its hue and
  saturation and its selection colour is capped at saturation 0.65; a grey accent that reads is kept; when none reaches it, the
  Glassy blue (`#78a8ff` dark, `#1f5fd6` light). The selection must carry the brightest text at 7:1.
- **Foreground** is the theme's when it reads 7:1 on the surface, else Glassy's (`#eceef6` / `#1c1d26`).
- **ANSI colours** verbatim; any under 3:1 on the surface gets its lightness moved (hue and saturation kept).
- **Glass legibility.** When the theme's text reads under 4.5:1 over the designed glass with a bright (dark look) or dark (light look)
  window behind, the report says so, and the Glass setting is held back for that theme: `glassy-settings` raises that theme's
  floor (0.54 for the shipped themes) to the lowest opacity where the text keeps 4.5:1, and never more see-through than the
  designed 0.62 / 0.73. So a dressed theme with dim text keeps the shipped guarantee, with less range on the Glass slider.

### Accent

`./accent COLOR` / `--from-wallpaper` / `--reset` / `--status [--json]` work as in omadows: the colour goes into the accent and
selection of `glassy` and `glassy-light` (their `colors.toml`, `foot.ini`, `ghostty.conf`; the shipped values are recorded in
`~/.local/state/omatosh/accent.json` and a reinstall puts the colour back) and every dressed theme is dressed again with it
(through the same contrast rules, kept in its `.dressed`). `--reset` goes back to each theme's own. A dressed theme whose source
is gone is left as it is, and the output says so. It then runs `omarchy-theme-refresh` when the active theme was changed.

### What is copied from omadows

Written to share plumbing with [omadows](https://github.com/bmaltais/omadows) later, so the plain parts are copies, taken from
omadows at commit `9d78cca` ("dress --list --json and accent --status --json") and kept unchanged where they can be:

- `colour/accent_colour.py` and `tests/accent_test.py`: identical files.
- `colour/dress_colour.py`: everything down to the aliases, `parse_colors`, `_mix`, `resolve_source`, `_saturation`, `is_neon` and
  the contrast constants is a copy. New here: `GLASSY`, the surface bands and offsets, `glass_contrast`, `adapt` (the macOS rules above).
- `colour/dress_files.py`: `raw` and `colors_toml` are copies. New here: the macOS tokens, `hyprland_lua`, `foot_ini`, `ghostty_conf`.
- `dress` and `accent`: the same scripts (name rules, `find_source`, wallpaper linking, `swap_in`, refusals, `--list`/`--json`,
  `--install`, `--remove`, `status` JSON) with the look's constants changed (`macos`, `macos-`, `.omatosh`, `glassy.lua`), the
  terminal settings sync added to `dress`, and the focus-border slot removed from `accent`. `--available`, `--all` and
  `--refresh-stale` are copies too (omadows `feat/dress-all`). The omadows redress hook (`OMADOWS_REDRESS`) is not part of omatosh.
- `tests/dress.sh` and `tests/accent.sh`: the same scenarios on this look's files.

`omalook.json` declares `dress: {command: ["./dress"], accentCommand: ["./accent"]}` so that omalook can drive them.

## Extras on their own

Three extras, all on by default with omalook. `panel` is the settings panel: `./extras on panel` enables it on the bar,
`./extras off panel` disables it (the plugin and themes stay). `dock` gives the look a dock at the bottom instead of a
taskbar, as macOS has: `./extras on dock` disables StartBar and turns on Omarchy's own dock (bottom, always out, glassy shelf),
until the StartDock plugin (`io.github.bmaltais.startdock`) is installed, which then becomes the dock and Omarchy's is turned
off. The first `on` remembers what was there (whether StartBar and Omarchy's dock were enabled, the dock's position,
visibility and background, and StartBar's own settings, which Omarchy deletes when a plugin is disabled) in
`~/.local/state/omatosh/dock.json`; `./extras off dock` and `./uninstall.sh` put all of it back and forget it. StartBar's
settings go back in one edit of `shell.json` that writes the whole entry (the shell treats a plugin with an entry as enabled and
starts it), not `omarchy plugin enable` followed by a merge, which could interleave with the shell's own saves; the edit is
checked by reading the file again and repeated up to 3 times, and the record is deleted only once the settings are confirmed
back (otherwise `off` says so, exits 1, and `./extras off dock` can be run again). Running `on` again after an unfinished `off`
keeps the newest StartBar settings: known limit, if you enabled StartBar by hand after an `off` that did not finish and pinned an app,
StartBar writes a whole `pins` list from its bare view, so that list replaces the saved pins (the rest of the saved entry still
comes back). `off` ends with one more read of the plugins and puts StartDock and Omarchy's dock plugin right again if a write of
the shell landed meanwhile; if StartBar's id is in `disabledPlugins` of `shell.json` (by hand), the shell keeps it off, so `off` says so
at once, keeps the record (nothing is lost) and waits for you to take the id out and run it again. `on` and `off` (also
`./uninstall.sh`) hold one lock, `~/.local/state/omatosh/lock`, so two runs never interleave their records: a second one says
another run is in progress and stops at once without changing anything (`status` does not need the lock). A StartBar you
had turned off yourself stays off. `./extras status` says which (`NAME on ours` when we hold a record or the plugin is ours,
`NAME on` when it is somebody else's setup, `NAME off`), and `./extras previous-theme` prints the theme `install.sh`
recorded as the one to go back to. `./install.sh --files-only` installs the themes and the plugin and prints no hints.
`menubar` is described under "Menu bar" above and in docs/menubar.md. `omalook` uses these to switch the whole look in one step.

omatosh sets no StartBar keys itself, so it has nothing to declare. But with omalook, **your tweaks of StartBar's settings
(icon alignment, position, opacity) are kept for this look**: a change made while the macOS look is on comes back the next
time you `omalook set macos`, and the Windows look and stock keep their own. The rules and limits are in omalook's README,
"Your tweaks are remembered per look".

## Update

`git pull && ./install.sh`, then `omarchy theme set glassy` again to load it.

## Undo

```bash
./uninstall.sh
```

If a Glassy theme is active it first switches back to the theme you had when you installed, then
removes the Glassy folders (the `macos-*` themes `./dress` made included), the settings panel and the terminal files it made, and nothing else. Your
settings file is kept. If switching back fails it says so and removes nothing.

## How it works

Omarchy sets up its titlebars after a theme's `hyprland.lua` has loaded. `lua/glassy.lua` (copied into
each theme) wraps that step: Omarchy does its work, then Glassy lays its titlebar options and buttons on
top. If the titlebar plugin is missing, or Omarchy renames or changes those internals, the wrapper steps
aside and you get Omarchy's own titlebars, with no config error. The blur values are set again after
Omarchy's Glassy toggles run, but blur is never switched on or off by Glassy, so the no-animations
toggle and software rendering still turn it off.

## Limits

- Titlebars exist on floating windows only, as in Omarchy.
- Microsoft Edge and Chrome need "Use system title bar and borders" in their settings to get a Glassy
  titlebar; otherwise they keep their own frame, as in Omarchy.
- A faint curved seam shows under the titlebar. It comes from the titlebar plugin, not from the theme.
- Minimize needs a dock to bring a window back, as in Omarchy.
- The Glass setting does not move the menu bar's glass (Omarchy renders the bar's colours when a theme is set); Blur 0 turns its blur off, and
  over a pure white wallpaper the dark bar's text is then about 4.3:1.

## Testing

`scripts/check` runs in a few seconds and needs no compositor (it includes the menu bar's colour contract and the `menubar` extra, the dress and accent tests, in scratch homes with stub `omarchy` commands). `tests/all.sh` runs everything in a
private Hyprland inside a headless sway, with its own home folder: it never touches your session.
It also runs the real Omarchy shell in that session (guarded against power, lock and sign-out commands) and
drives the settings panel with a virtual pointer and keyboard, and reads the menu bar's glass and text contrast back from screenshots (`tests/bar.sh`). See `tests/session.sh` for how to write a scenario.

## Licence

MIT, see `LICENSE`. The idea of wrapping Omarchy's titlebar setup comes from
[robertgarcia/omarchy-macos](https://github.com/robertgarcia/omarchy-macos) (MIT). Credits are in `CREDITS.md`.
