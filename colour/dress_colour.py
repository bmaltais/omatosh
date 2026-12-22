"""The colour logic of `omatosh dress`: read any Omarchy theme's colors.toml, adapt it to the macOS (Glassy) look.

resolve_source  a theme's colors.toml text -> every key Omarchy resolves (omarchy-theme-color --all), validated
adapt           those keys -> the palette of the dressed theme, and the list of rules that fired

No file is read or written here. Everything down to `adapt` (parse_colors, resolve_source and the constants of the
plumbing) is a copy of omadows's colour/dress_colour.py; only GLASSY and `adapt` are the macOS rules (Glassy: glass
over tinted surfaces, colour in the accent and the theme's hue):
  surfaces      the theme background's hue, its saturation capped at SURFACE_SATURATION_MAX, its lightness clamped into
                a band (dark 8-16%, light 92-97.5%); the other three surfaces follow at Glassy's lightness offsets
  glass         the terminals are see-through (DESIGNED_OPACITY); a text that reads less than 4.5:1 over that glass on a
                white window behind is said in the rules. plugin/glassy-settings holds the Glass setting back for such a
                theme, so that it never goes more see-through than where the text keeps 4.5:1, or than the designed look
  foreground    the theme's when it reads 7:1 on the surface, else the Glassy text
  accent        the theme's accent through derive(): 4.5:1 on the surface; the Glassy blue when none reaches it
  ANSI colours  verbatim; any under 3:1 on the surface gets its lightness moved (adjust_lightness)
  accent        optionally one you give instead of the theme's (`accent=`), through the same rules
"""
import re
from typing import NamedTuple

import accent_colour as ac

CONTRAST_FOREGROUND = 7.0
CONTRAST_ANSI = 3.0
# A neon accent (HSV saturation and value both high: #00ff9c, not a deep blue like #0067c0) keeps its hue and
# saturation; only the selection, a large patch of colour behind text, is held to SELECTION_SATURATION_MAX.
NEON_SATURATION = 0.85
NEON_VALUE = 0.9
SELECTION_SATURATION_MAX = 0.65
# Under this HSL saturation an accent counts as grey.
GREY_SATURATION = 0.10

# The keys Omarchy needs of a palette, in the order the dressed colors.toml lists them.
SURFACE_KEYS = ("background", "dark_background", "darker_background", "lighter_background")
TEXT_KEYS = ("foreground", "dark_foreground", "light_foreground", "bright_foreground")
ANSI_KEYS = ("red", "yellow", "green", "cyan", "blue", "magenta", "orange", "brown",
             "bright_red", "bright_yellow", "bright_green", "bright_cyan", "bright_blue", "bright_magenta")
REQUIRED = ("accent", "background", "foreground", "red", "yellow", "green", "cyan", "blue", "magenta")
OUTPUT_KEYS = ("mode", "accent", "selection", "selection_background", "selection_foreground", "muted",
               *SURFACE_KEYS, *TEXT_KEYS, *ANSI_KEYS)

# The shipped Glassy palettes (themes/glassy*/colors.toml): what a dressed theme falls back to.
GLASSY = {
    "dark": {
        "accent": "#78a8ff", "selection": "#3a3d50", "muted": "#7c7f94",
        "background": "#181921", "dark_background": "#14151c", "darker_background": "#101117", "lighter_background": "#242631",
        "foreground": "#eceef6", "dark_foreground": "#9a9cad", "light_foreground": "#c3c4cf", "bright_foreground": "#ffffff",
    },
    "light": {
        "accent": "#1f5fd6", "selection": "#c9d4ef", "muted": "#6d7186",
        "background": "#f6f7fb", "dark_background": "#eceef5", "darker_background": "#dfe2ec", "lighter_background": "#ffffff",
        "foreground": "#1c1d26", "dark_foreground": "#5c5f73", "light_foreground": "#3a3c4a", "bright_foreground": "#0b0c12",
    },
}
# The surfaces keep the theme background's hue. Its saturation is capped and its lightness clamped into a band (HSL lightness).
SURFACE_SATURATION_MAX = 0.25
SURFACE_BANDS = {"dark": (0.08, 0.16), "light": (0.92, 0.975)}
# The other three surfaces sit at these lightness offsets from the background, as in the shipped Glassy palettes.
SURFACE_OFFSETS = {
    "dark": {"dark_background": -0.019, "darker_background": -0.035, "lighter_background": 0.065},
    "light": {"dark_background": -0.035, "darker_background": -0.075, "lighter_background": 0.025},
}
# See-through terminals as designed (themes/glassy*/foot.ini alpha=). The Glass setting never goes past the opacity where the
# text keeps CONTRAST_GLASS over a black and over a white backdrop (dimmed by the blur brightness of the shipped hyprland.lua:
# dark 0.8, light 1.0), as scripts/check-colors.py demands of the shipped themes; plugin/glassy-settings does that per theme.
DESIGNED_OPACITY = {"dark": 0.62, "light": 0.73}
CONTRAST_GLASS = 4.5
BLUR_BRIGHTNESS = {"dark": 0.8, "light": 1.0}

# Omarchy's aliases (omarchy-theme-color): the short names, the 16 ANSI slots and `purple`.
SHORT = {"background": "bg", "dark_background": "dark_bg", "darker_background": "darker_bg", "lighter_background": "lighter_bg",
         "foreground": "fg", "dark_foreground": "dark_fg", "light_foreground": "light_fg", "bright_foreground": "bright_fg"}
COLOUR_N = {"red": "color1", "green": "color2", "yellow": "color3", "blue": "color4", "magenta": "color5", "cyan": "color6",
            "bright_red": "color9", "bright_green": "color10", "bright_yellow": "color11", "bright_blue": "color12",
            "bright_magenta": "color13", "bright_cyan": "color14"}
# selection, selection_background and selection_foreground are not here: dress derives its own, so a value Omarchy
# accepts there (an 8-digit #rrggbbaa, say) is no reason to refuse the theme.
COLOUR_KEYS = ({*SHORT, *SHORT.values(), *COLOUR_N, *COLOUR_N.values(), "accent", "muted", "orange", "brown", "purple", "bright_purple"}
               | {f"color{i}" for i in range(16)} | set(ANSI_KEYS) | set(SURFACE_KEYS) | set(TEXT_KEYS))
HEX_ANY = re.compile(r"^#[0-9a-fA-F]{6}$")
# What omarchy-theme-color accepts as a key and as a value (it skips the others).
KEY_OK = re.compile(r"^[A-Za-z0-9_-]+$")
VALUE_OK = re.compile(r"^[A-Za-z0-9#(),._+/% -]*$")


class SourceError(Exception):
    """The source theme's colors.toml cannot be used; the message names the key."""


class Adapted(NamedTuple):
    palette: dict  # OUTPUT_KEYS -> value
    rules: list  # one sentence per rule that fired
    numbers: dict  # contrast figures for the report


def parse_colors(text):
    """{key: value} of a colors.toml the way omarchy-theme-color reads it: line by line, [headers] and TOML rules ignored,
    quotes stripped, the last of a repeated key wins, a key or value it would skip is skipped, an empty value is no value."""
    table = {}
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        key = re.sub(r"[\"' ]", "", key)
        if not sep or not key or key.startswith("#"):
            continue
        quote = re.search(r"[\"']", value)
        value = value[quote.end():].split('"')[0].split("'")[0] if quote else value.strip()
        if KEY_OK.match(key) and VALUE_OK.match(value):
            table[key] = value
    return {key: value for key, value in table.items() if value}


def _mix(start, end, share):
    """Omarchy's mix_color: `share` of `end` into `start`, per channel, rounded."""
    a, b = ac.parse_hex(start), ac.parse_hex(end)
    return ac.to_hex(*[int(x * (1 - share) + y * share + 0.5) for x, y in zip(a, b)])


def resolve_source(text, light_mode_file=False):
    """The keys of a colors.toml the way Omarchy resolves them, as lowercase #rrggbb, plus `mode`.

    SourceError (naming the key) for a colour that is not #rrggbb, or a required colour with no value (after the
    aliases: bg, color0..15, purple...). `light_mode_file`: the theme has a light.mode file beside it."""
    table = parse_colors(text)
    values = {}
    for key, value in table.items():
        if key not in COLOUR_KEYS:
            continue
        if not HEX_ANY.match(value):
            raise SourceError(f"{key} is {value!r}, not a #rrggbb colour")
        values[key] = value.lower()

    def alias(key, *fallbacks):
        if key not in values:
            for other in fallbacks:
                if other in values:
                    values[key] = values[other]
                    return

    for key, short in SHORT.items():
        alias(key, short)
    alias("background", "color0")
    alias("foreground", "color7")
    for key, slot in COLOUR_N.items():
        alias(key, slot)
    alias("magenta", "purple")
    alias("bright_magenta", "bright_purple")
    alias("light_foreground", "color7", "foreground")
    alias("bright_foreground", "color15", "foreground")
    alias("lighter_background", "color0", "background")
    alias("dark_foreground", "color8", "foreground")
    alias("muted", "color8", "dark_foreground")
    for key in REQUIRED:
        if key == "accent":
            alias("accent", "color4", "blue")  # omarchy: accent falls back to color4, even when `blue` says otherwise
        if key not in values:
            raise SourceError(f"{key} is missing")
    alias("orange", "yellow")
    if "brown" not in values:
        values["brown"] = _mix(values["orange"], "#000000", 0.5)
    for key, base in (("red", "bright_red"), ("yellow", "bright_yellow"), ("green", "bright_green"), ("cyan", "bright_cyan"),
                      ("blue", "bright_blue"), ("magenta", "bright_magenta")):
        if base not in values:
            values[base] = _mix(values[key], "#ffffff", 0.2)
    for key, share in (("dark_background", 0.25), ("darker_background", 0.5)):
        if key not in values:
            values[key] = _mix(values["background"], "#000000", share)
    # Omarchy keeps a `mode` (else a `theme_type`) as written, and only "light" is light: "Light" or "sepia" are not.
    mode = table.get("mode") or table.get("theme_type")
    if not mode:
        if light_mode_file:
            mode = "light"
        else:
            r, g, b = ac.parse_hex(values["background"])
            mode = "light" if r + g + b > 382 else "dark"
    values["mode"] = "light" if mode == "light" else "dark"
    return values


def _saturation(colour):
    return ac.to_hsl(colour)[1]


def is_neon(colour):
    top, bottom = max(ac.parse_hex(colour)) / 255, min(ac.parse_hex(colour)) / 255
    return top >= NEON_VALUE and (top - bottom) / top >= NEON_SATURATION


def glass_contrast(text, surface, mode, opacity):
    """The worst contrast of `text` over a terminal of `surface` at `opacity`, on a black backdrop and on a white one."""
    r, g, b = ac.parse_hex(surface)
    return min(ac.contrast(text, ac.to_hex(*[c * opacity + backdrop * (1 - opacity) for c in (r, g, b)]))
               for backdrop in (0, 255 * BLUR_BRIGHTNESS[mode]))


def surfaces(background, mode, follow_theme):
    """(hue, saturation, lightness) of the surfaces of a dressed theme in `mode`.

    The hue and the saturation (capped) are the theme background's. The lightness is the theme's, clamped into the band, when the mode is the
    theme's own (`follow_theme`); under a forced mode it is the Glassy one, as the theme's lightness belongs to the other mode."""
    h, s, l = ac.to_hsl(background)
    low, high = SURFACE_BANDS[mode]
    lightness = min(max(l, low), high) if follow_theme else ac.to_hsl(GLASSY[mode]["background"])[2]
    return h, min(s, SURFACE_SATURATION_MAX), lightness


def surface_palette(h, s, l, mode):
    base = {"background": l, **{key: l + offset for key, offset in SURFACE_OFFSETS[mode].items()}}
    return {key: ac.from_hsl(h, s, min(max(value, 0.0), 1.0)) for key, value in base.items()}


def adapt(source, force_mode=None, accent=None):
    """The dressed palette for a resolved `source` (see resolve_source), under the macOS (Glassy) look.

    `force_mode` is "light" or "dark", or None to follow the theme. `accent` is a #rrggbb that replaces the theme's own
    accent and then goes through the same rules. The rules list says what was changed and why."""
    rules = []
    if accent:
        rules.append(f"accent {accent} chosen by you replaces the theme's own {source['accent']}; it goes through the rules below like any accent")
        source = {**source, "accent": accent}
    mode = force_mode or source["mode"]
    if force_mode and force_mode != source["mode"]:
        rules.append(f"mode forced to {mode} (the theme is {source['mode']}): the Glassy {mode} lightness is used for the surfaces and every colour is re-checked on them")
    glassy = GLASSY[mode]
    palette = {"mode": mode, **{key: glassy[key] for key in (*TEXT_KEYS, "muted")}}
    hue, saturation, lightness = surfaces(source["background"], mode, mode == source["mode"])
    palette.update(surface_palette(hue, saturation, lightness, mode))
    surface = palette["background"]
    numbers = {"surface": surface}
    low, high = SURFACE_BANDS[mode]
    rules.append(f"surfaces: the theme's background {source['background']} keeps its hue; saturation {_saturation(source['background']):.2f} -> {ac.to_hsl(surface)[1]:.2f} "
                 f"(at most {SURFACE_SATURATION_MAX:g}), lightness {ac.to_hsl(source['background'])[2]:.0%} -> {ac.to_hsl(surface)[2]:.0%} (band {low * 100:g}%-{high * 100:g}%): "
                 f"{surface}, {palette['dark_background']}, {palette['darker_background']}, {palette['lighter_background']}")

    # Foreground: the theme's own when it reads 7:1 on the surface.
    ratio = ac.contrast(source["foreground"], surface)
    numbers["foreground"] = (source["foreground"], ratio)
    if ratio >= CONTRAST_FOREGROUND:
        palette["foreground"] = source["foreground"]
    else:
        rules.append(f"foreground {source['foreground']} replaced by the Glassy text {glassy['foreground']}: it was {ratio:.1f}:1 on {surface}, under {CONTRAST_FOREGROUND:g}:1")
    over_glass = glass_contrast(palette["foreground"], surface, mode, DESIGNED_OPACITY[mode])
    numbers["glass"] = over_glass
    if over_glass < CONTRAST_GLASS:
        rules.append(f"glass: the text reads {over_glass:.1f}:1 over the designed glass ({DESIGNED_OPACITY[mode]:g}) with a "
                     f"{'bright' if mode == 'dark' else 'dark'} window behind, under {CONTRAST_GLASS:g}:1; the Glass setting will not make this theme more see-through than designed")

    # Accent and selection: derive() against the surface and the brightest text; the Glassy blue when none reaches it.
    base = source["accent"]
    sat = _saturation(base)
    neon = is_neon(base)
    derived = ac.derive(base, surface, palette["bright_foreground"], SELECTION_SATURATION_MAX if neon else None)
    if derived is None:
        rules.append(f"accent {base} cannot be made readable on {surface} with a selection to match: the Glassy blue {glassy['accent']} is used")
        palette["accent"], palette["selection"] = glassy["accent"], glassy["selection"]
    else:
        palette["accent"], palette["selection"] = derived.accent, derived.selection
        if derived.accent != base:
            rules.append(f"accent clamped for contrast: {base} -> {derived.accent} (lightness only), {ac.contrast(base, surface):.1f}:1 -> {derived.accent_ratio:.1f}:1 on {surface}")
        if neon:
            rules.append(f"neon accent {base}: its hue and saturation are kept, only its lightness moves; the selection's saturation is capped at {SELECTION_SATURATION_MAX:g}")
        elif sat < GREY_SATURATION:
            rules.append(f"grey accent (saturation {sat:.2f}) kept: it reads {derived.accent_ratio:.1f}:1")
    palette["selection_background"] = palette["selection"]
    palette["selection_foreground"] = palette["bright_foreground"]
    numbers["accent"] = (palette["accent"], ac.contrast(palette["accent"], surface))
    numbers["selection"] = (palette["selection"], ac.contrast(palette["bright_foreground"], palette["selection"]))

    # ANSI colours: verbatim, lightness only when under 3:1 on the surface.
    fixed, stuck = [], []
    worst = 21.0
    for key in (*ANSI_KEYS, "muted"):
        colour = source[key] if key != "muted" else source["muted"]
        if ac.contrast(colour, surface) < CONTRAST_ANSI:
            moved = ac.adjust_lightness(colour, surface, CONTRAST_ANSI)
            if moved is None:
                stuck.append(f"{key} {colour}")
            else:
                fixed.append(f"{key} {colour} -> {moved}")
                colour = moved
        palette[key] = colour
        worst = min(worst, ac.contrast(colour, surface))
    if fixed:
        # Dull on a dark surface means too dark, so they are lightened; on a light surface too light, so darkened.
        rules.append(f"ANSI {'darkened' if mode == 'light' else 'lightened'} for {CONTRAST_ANSI:g}:1 on {surface}: " + ", ".join(fixed))
    if stuck:
        rules.append("ANSI left as the theme has them (no lightness reaches 3:1): " + ", ".join(stuck))
    numbers["ansi_worst"] = worst
    return Adapted({key: palette[key] for key in OUTPUT_KEYS}, rules, numbers)
