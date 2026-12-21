#!/usr/bin/env python3
"""Checks every themes/*/colors.toml: all the keys Omarchy's themes have, the right mode, and contrast."""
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


def main(root):
    failures = []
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
