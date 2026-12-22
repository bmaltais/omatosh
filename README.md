# omatosh

Glassy: windows that look and act more like recent macOS, on [Omarchy](https://omarchy.org).
It is two ordinary Omarchy themes (dark and light) and an install script. Nothing of Omarchy's is
edited, so `omarchy update` keeps working.

*Not affiliated with, endorsed by or sponsored by Apple. macOS is a trademark of Apple Inc. omatosh uses no Apple
wallpaper, font, icon, sound or logo; the name only says what the look is going for.*

![Glassy dark](docs/glassy-dark.jpg)
![Glassy light](docs/glassy-light.jpg)

Frosted-glass windows with big rounded corners and soft shadows, titlebars with red / yellow / green
buttons on the left (symbols show when the pointer is over them, grey when the window is not
focused), see-through foot and Ghostty terminals, and two wallpapers for each theme.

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

## Extras on their own

The settings panel is the one extra. `./extras on panel` enables it on the bar, `./extras off panel` disables it
(the plugin and themes stay), `./extras status` says which (`panel on ours` when the plugin is ours, `panel on` when the
plugin of that id is somebody else's, `panel off`), and `./extras previous-theme` prints the theme `install.sh` recorded as the one to go
back to. `./install.sh --files-only` installs the themes and the
plugin and prints no hints. `omalook` uses these to switch the whole look in one step.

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
removes the Glassy folders, the settings panel and the terminal files it made, and nothing else. Your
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

## Testing

`scripts/check` runs in a few seconds and needs no compositor. `tests/all.sh` runs everything in a
private Hyprland inside a headless sway, with its own home folder: it never touches your session.
It also runs the real Omarchy shell in that session (guarded against power, lock and sign-out commands) and
drives the settings panel with a virtual pointer and keyboard. See `tests/session.sh` for how to write a scenario.

## Licence

MIT, see `LICENSE`. The idea of wrapping Omarchy's titlebar setup comes from
[robertgarcia/omarchy-macos](https://github.com/robertgarcia/omarchy-macos) (MIT). Wallpapers and
other credits are in `CREDITS.md`.
