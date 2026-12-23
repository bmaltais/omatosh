"""The files of a Glassy theme, written from a palette: colors.toml, shell.bar.toml, hyprland.lua, foot.ini and ghostty.conf.

One source of truth for what the shipped themes/glassy* files hold besides their colours: tests/dress_test.py renders the
shipped palettes and compares them with those files, so the two cannot drift apart. `./dress` uses the same functions.
`raw` and `colors_toml` are copies of omadows's colour/dress_files.py; the rest is the macOS (Glassy) look.
"""
from dress_colour import DESIGNED_OPACITY, OUTPUT_KEYS

# What differs between the dark and the light look, apart from the colours of the palette (the tokens of themes/glassy*/hyprland.lua).
MODE = {
    "dark": {
        "title": "Glassy (dark)", "border": ("ffffff3d", "ffffff24"), "shadow": ("0000007a", "00000052"),
        "blur": {"brightness": "0.8", "vibrancy": "0.45", "vibrancy_darkness": "0.3"},
        "bar": ("9e", "80"), "button_inactive": "ffffff33", "alpha": DESIGNED_OPACITY["dark"],
    },
    "light": {
        "title": "Glassy Light", "border": ("ffffffbf", "ffffff8c"), "shadow": ("00000030", "00000020"),
        "blur": {"brightness": "1.0", "vibrancy": "0.45", "vibrancy_darkness": "0.0"},
        "bar": ("b8", "99"), "button_inactive": "00000026", "alpha": DESIGNED_OPACITY["light"],
    },
}
# Ghostty multiplies its background by the opacity in linear light and Hyprland adds the result up as sRGB, so a light background
# has to be darker than itself for the glass to come out as foot's: colour x opacity^BASE_EXPONENT (plugin/glassy-settings says the same).
BASE_EXPONENT = 0.535


def raw(colour):
    """#rrggbb -> rrggbb"""
    return colour[1:]


def colors_toml(palette):
    """colors.toml text for `palette`, in the order of the shipped files, with a blank line between the groups."""
    lines = [f'mode = "{palette["mode"]}"', ""]
    groups = (("accent", "selection", "selection_background", "selection_foreground", "muted"),
              ("background", "dark_background", "darker_background", "lighter_background"),
              ("foreground", "dark_foreground", "light_foreground", "bright_foreground"),
              ("red", "yellow", "green", "cyan", "blue", "magenta", "orange", "brown"),
              ("bright_red", "bright_yellow", "bright_green", "bright_cyan", "bright_blue", "bright_magenta"))
    assert {k for g in groups for k in g} | {"mode"} == set(OUTPUT_KEYS)
    for group in groups:
        lines += [f'{key} = "{palette[key]}"' for key in group]
        lines.append("")
    return "\n".join(lines[:-1]) + "\n"


# The menu bar: 24 px high at Omarchy's font base of 12 (the macOS menu bar is 24 pt; Omarchy's own is 26), and the same glass as the
# titlebars and the terminals (the designed opacity), so the text keeps the 4.5:1 that scripts/check-colors.py measures over it.
BAR_HEIGHT = 24


def shell_bar_toml(palette):
    """shell.bar.toml: the [bar] section of Omarchy's shell.toml for `palette` (it replaces the whole section, so every token is here).

    The background is the theme's own with the designed glass as its alpha. It shows only while the bar's background is `opaque`
    (Omarchy's `glassy` caps the alpha at 0.35 and `none` has no background): that is what `./extras on menubar` sets."""
    return f"""# The bar: a slim, frosted-glass menu bar. Omarchy replaces its [bar] section with this one (shell.<section>.toml, docs/theming.md).
# background-alpha is the designed glass, as the titlebars and terminals have; Hyprland blurs behind it (lua/glassy.lua).
background       = "{palette["background"]}"
background-alpha = {alpha_text(palette["mode"])}
text             = "{palette["foreground"]}"
active           = "{palette["red"]}"
scale-with-font  = true
size-horizontal  = {BAR_HEIGHT}
size-vertical    = 28
"""


def alpha_text(mode):
    return f"{MODE[mode]['alpha']:.2f}"


def ghostty_base(surface, mode):
    """The darker base colour of a light Ghostty at the designed opacity (the same arithmetic as plugin/glassy-settings)."""
    return "#" + "".join(f"{int(int(surface[i:i + 2], 16) * MODE[mode]['alpha'] ** BASE_EXPONENT + 0.5):02x}" for i in (1, 3, 5))


def hyprland_lua(palette, title=None):
    """The theme's hyprland.lua: the tokens glassy.lua's apply() takes. `title` opens the first comment line (default: the shipped one)."""
    m = MODE[palette["mode"]]
    fg = raw(palette["foreground"])
    return f"""-- {title or m["title"]}. The window logic is in glassy.lua beside this file; this passes the {palette["mode"]} colours.
require("omarchy.current.theme.glassy").apply({{
  border = {{ focus = "rgba({m["border"][0]})", rest = "rgba({m["border"][1]})" }},
  shadow = {{ color = "rgba({m["shadow"][0]})", inactive = "rgba({m["shadow"][1]})" }},
  blur = {{ brightness = {m["blur"]["brightness"]}, vibrancy = {m["blur"]["vibrancy"]}, vibrancy_darkness = {m["blur"]["vibrancy_darkness"]} }},
  bar = {{
    color = "rgba({raw(palette["background"])}{m["bar"][0]})", inactive = "rgba({raw(palette["background"])}{m["bar"][1]})",
    text = "rgb({fg})", glyph = "rgba(000000a0)", button_inactive = "rgba({m["button_inactive"]})",
  }},
}})
"""


def foot_ini(palette, name):
    """foot.ini: Omarchy's template with the palette in it, the see-through lines of Glassy, and the include of the settings file of theme `name`."""
    p = {k: raw(v) for k, v in palette.items() if k != "mode"}
    return f"""[colors-dark]
foreground={p["foreground"]}
background={p["background"]}
alpha={alpha_text(palette["mode"])}
# Blur only applies while the background is see-through, as with Glassy windows,
# and foot reads it only at launch, so it is on from the start.
blur=yes
selection-foreground={p["selection_foreground"]}
selection-background={p["selection_background"]}

cursor={p["background"]} {p["bright_foreground"]}

regular0={p["background"]}
regular1={p["red"]}
regular2={p["green"]}
regular3={p["yellow"]}
regular4={p["blue"]}
regular5={p["magenta"]}
regular6={p["cyan"]}
regular7={p["foreground"]}

bright0={p["muted"]}
bright1={p["bright_red"]}
bright2={p["bright_green"]}
bright3={p["bright_yellow"]}
bright4={p["bright_blue"]}
bright5={p["bright_magenta"]}
bright6={p["bright_cyan"]}
bright7={p["bright_foreground"]}
# The Glassy settings panel writes this file; the alpha above is the look as designed.
# The installer makes it, as foot stops at an include that is missing.
[main]
include=~/.config/omatosh/foot-{name}.ini
"""


def ghostty_conf(palette, name):
    """ghostty.conf: Omarchy's template with the palette in it, the see-through lines of Glassy, and the include of the settings file of theme `name`."""
    p = palette
    mode = p["mode"]
    palette_lines = "\n".join(f"palette = {i}={colour}" for i, colour in enumerate(
        [p["background"], p["red"], p["green"], p["yellow"], p["blue"], p["magenta"], p["cyan"], p["foreground"],
         p["muted"], p["bright_red"], p["bright_green"], p["bright_yellow"], p["bright_blue"], p["bright_magenta"],
         p["bright_cyan"], p["bright_foreground"]]))
    base = ""
    if mode == "light":
        base = f"""# Ghostty multiplies its background by the opacity in linear light, which Hyprland adds up as sRGB:
# light colours then end past white. This darker base lands on the same glass as foot
# ({p["background"]} x {alpha_text(mode)} in sRGB). Remove it if Ghostty changes that.
background = {ghostty_base(p["background"], mode)}
"""
    return f"""background = {p["background"]}
foreground = {p["foreground"]}
cursor-color = {p["bright_foreground"]}
selection-background = {p["selection_background"]}
selection-foreground = {p["selection_foreground"]}

{palette_lines}

# Glassy: see-through background (text stays crisp) and blur behind it.
background-opacity = {alpha_text(mode)}
background-blur = true
{base}# The Glassy settings panel writes this file (glassy-settings, from the Glassy plugin); the values above are the look as designed.
config-file = ?"~/.config/omatosh/ghostty-{name}.conf"
"""
