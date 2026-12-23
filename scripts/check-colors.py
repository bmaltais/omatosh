#!/usr/bin/env python3
"""Checks every themes/*/colors.toml: all the keys Omarchy's themes have, the right mode, and contrast."""
import re
import sys
import tomllib
from pathlib import Path

KEYS = """mode accent selection muted background dark_background darker_background lighter_background
foreground dark_foreground light_foreground bright_foreground red yellow green cyan blue magenta orange brown
bright_red bright_yellow bright_green bright_cyan bright_blue bright_magenta""".split()
# Text colours: they have to read on the background. The rest of the palette is surfaces.
ACCENTS = "accent red yellow green cyan blue magenta orange brown muted".split() + [f"bright_{c}" for c in "red yellow green cyan blue magenta".split()]
MODES = {"glassy": "dark", "glassy-light": "light"}


def luminance(hex_colour):
    channels = [int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    r, g, b = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def hex_rgb(hex_colour):
    return [int(hex_colour[i:i + 2], 16) for i in (1, 3, 5)]


def check_glass_floor(root, failures):
    """The Glass setting never makes a terminal more see-through than GLASS_FLOOR (lua/glassy.lua and
    plugin/glassy-settings say the same number). The theme's foreground must keep 4.5:1 over that
    background on a black backdrop and on a white one (the white one dimmed by the theme's blur brightness)."""
    lua = re.search(r"GLASS_FLOOR = ([0-9.]+)", (root / "lua/glassy.lua").read_text())
    script = re.search(r"GLASS_FLOOR=([0-9.]+)", (root / "plugin/glassy-settings").read_text())
    if not lua or not script or lua.group(1) != script.group(1):
        failures.append("GLASS_FLOOR is not the same number in lua/glassy.lua and plugin/glassy-settings")
        return
    floor = float(lua.group(1))
    for folder in sorted((root / "themes").iterdir()):
        colours = tomllib.loads((folder / "colors.toml").read_text())
        brightness = float(re.search(r"brightness = ([0-9.]+)", (folder / "hyprland.lua").read_text()).group(1))
        fg, bg = colours["foreground"], hex_rgb(colours["background"])
        for backdrop in (0, 255 * brightness):
            composite = "#" + "".join(f"{round(c * floor + backdrop * (1 - floor)):02x}" for c in bg)
            ratio = contrast(fg, composite)
            if ratio < 4.5:
                failures.append(f"{folder.name}: text over the glass floor {floor} and a {backdrop:.0f} backdrop is {ratio:.2f}:1, under 4.5")


def check_bar(root, failures):
    """shell.bar.toml of every theme: the theme's own colours, slim, and the same glass as the titlebars and terminals. The text keeps
    4.5:1 over the bar on a black backdrop and on a white one (dimmed by the theme's blur brightness), like the terminals' floor, and the
    alpha stays above 0.3: Hyprland blurs only what is more opaque than that (ignore_alpha in lua/glassy.lua)."""
    floor = float(re.search(r"GLASS_FLOOR = ([0-9.]+)", (root / "lua/glassy.lua").read_text()).group(1))
    for folder in sorted((root / "themes").iterdir()):
        colours = tomllib.loads((folder / "colors.toml").read_text())
        bar = tomllib.loads((folder / "shell.bar.toml").read_text())
        brightness = float(re.search(r"brightness = ([0-9.]+)", (folder / "hyprland.lua").read_text()).group(1))
        alpha = bar["background-alpha"]
        if (bar["background"], bar["text"]) != (colours["background"], colours["foreground"]):
            failures.append(f"{folder.name}: the bar's colours are not the theme's background and foreground")
        if alpha < floor or alpha <= 0.3:
            failures.append(f"{folder.name}: the bar's alpha {alpha} is under the glass floor {floor} (or too faint for Hyprland to blur)")
        if not 20 <= bar["size-horizontal"] <= 26:
            failures.append(f"{folder.name}: the bar is {bar['size-horizontal']} px, not slim (20 to 26)")
        bg = hex_rgb(bar["background"])
        for backdrop in (0, 255 * brightness):
            composite = "#" + "".join(f"{round(c * alpha + backdrop * (1 - alpha)):02x}" for c in bg)
            ratio = contrast(bar["text"], composite)
            if ratio < 4.5:
                failures.append(f"{folder.name}: bar text over a {backdrop:.0f} backdrop is {ratio:.2f}:1, under 4.5")


def main(root):
    failures = []
    check_glass_floor(root, failures)
    check_bar(root, failures)
    for folder in sorted((root / "themes").iterdir()):
        colours = tomllib.loads((folder / "colors.toml").read_text())
        name = folder.name
        for key in KEYS:
            if key not in colours:
                failures.append(f"{name}: colors.toml has no {key}")
        if colours.get("mode") != MODES.get(name):
            failures.append(f"{name}: mode is {colours.get('mode')!r}, expected {MODES.get(name)!r}")
        bg = colours["background"]
        if contrast(colours["foreground"], bg) < 7:
            failures.append(f"{name}: foreground on background is under 7:1")
        for key in ACCENTS:
            if key in colours and contrast(colours[key], bg) < 3:
                failures.append(f"{name}: {key} on background is under 3:1")
    for line in failures:
        print("FAIL", line)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(Path(__file__).resolve().parent.parent))
