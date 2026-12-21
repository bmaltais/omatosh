# omatosh

Glassy: windows that look and act more like recent macOS, on [Omarchy](https://omarchy.org).
It is two ordinary Omarchy themes (dark and light) and an install script. Nothing of Omarchy's is
edited, so `omarchy update` keeps working.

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

## Update

`git pull && ./install.sh`, then `omarchy theme set glassy` again to load it.

## Undo

```bash
./uninstall.sh
```

If a Glassy theme is active it first switches back to the theme you had when you installed, then
removes the Glassy folders and nothing else. If switching back fails it says so and removes nothing.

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
- Ghostty on the light theme looks nearly white rather than see-through: its alpha seems to blow
  light colours out. Foot shows true glass, and Ghostty on the dark theme is fine.
- Minimize needs a dock to bring a window back, as in Omarchy.

## Testing

`scripts/check` runs in under a second and needs no compositor. `tests/all.sh` runs everything in a
private Hyprland inside a headless sway, with its own home folder: it never touches your session.
See `tests/session.sh` for how to write a scenario.

## Licence

MIT, see `LICENSE`. The idea of wrapping Omarchy's titlebar setup comes from
[robertgarcia/omarchy-macos](https://github.com/robertgarcia/omarchy-macos) (MIT). Wallpapers and
other credits are in `CREDITS.md`.
