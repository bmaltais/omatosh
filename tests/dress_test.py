#!/usr/bin/env python3
"""The colour logic of `omatosh dress` (colour/dress_colour.py, colour/dress_files.py), the macOS rules included on hand-made palettes. No file is touched
except Omarchy's own parser being run on fixtures, when it is installed."""
import random
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "colour"))
import accent_colour as ac  # noqa: E402
import dress_colour as dc  # noqa: E402
import dress_files as df  # noqa: E402

ANSI = """red = "#e06c75"
yellow = "#e5c07b"
green = "#98c379"
cyan = "#56b6c2"
blue = "#61afef"
magenta = "#c678dd"
"""


def theme(background="#1e222a", foreground="#abb2bf", accent="#61afef", extra="", ansi=ANSI):
    return f'background = "{background}"\nforeground = "{foreground}"\naccent = "{accent}"\n{ansi}{extra}'


def adapt(text, force=None):
    return dc.adapt(dc.resolve_source(text), force)


class Resolve(unittest.TestCase):
    def test_a_plain_palette_gets_every_key_omarchy_resolves(self):
        got = dc.resolve_source(theme())
        for key in ("accent", "background", "foreground", "red", "yellow", "green", "cyan", "blue", "magenta", "orange", "brown",
                    "bright_red", "bright_blue", "muted", "dark_background", "lighter_background", "bright_foreground", "mode"):
            self.assertIn(key, got)
        self.assertEqual(got["mode"], "dark")
        self.assertEqual(got["orange"], got["yellow"])  # omarchy: orange falls back to yellow
        self.assertEqual(got["bright_red"], ac.to_hex(*[int(c * 0.8 + 255 * 0.2 + 0.5) for c in ac.parse_hex(got["red"])]))

    def test_mode_precedence(self):
        self.assertEqual(dc.resolve_source(theme(background="#fafafa"))["mode"], "light")
        self.assertEqual(dc.resolve_source(theme(background="#fafafa", extra='mode = "dark"\n'))["mode"], "dark")
        self.assertEqual(dc.resolve_source(theme(extra='theme_type = "light"\n'))["mode"], "light")
        self.assertEqual(dc.resolve_source(theme(), light_mode_file=True)["mode"], "light")
        # Omarchy keeps a mode as written and only "light" is light: no lowercasing, no auto-detect for a word it does not know.
        self.assertEqual(dc.resolve_source(theme(extra='theme_type = "Light"\n'))["mode"], "dark")
        self.assertEqual(dc.resolve_source(theme(background="#fafafa", extra='mode = "sepia"\n'))["mode"], "dark")

    def test_accent_falls_back_to_color4_not_blue(self):
        # omarchy: `accent` falls back to color4, even when `blue` is another colour
        both = theme(accent="#61afef", ansi=ANSI).replace('accent = "#61afef"\n', "") + 'color4 = "#ff8800"\n'
        self.assertEqual(dc.resolve_source(both)["accent"], "#ff8800")
        self.assertEqual(dc.resolve_source(both)["blue"], "#61afef")
        only_blue = theme(ansi=ANSI).replace('accent = "#61afef"\n', "")
        self.assertEqual(dc.resolve_source(only_blue)["accent"], "#61afef")

    def test_what_omarchy_tolerates_is_tolerated(self):
        # an unused key with an 8-digit colour, a repeated key (the last wins), a [header], an inline comment, quotes of both kinds
        got = dc.resolve_source(theme(extra='selection_background = "#3b425280"\nselection_foreground = "x"\n[more]\naccent = \'#112233\' # mine\n'))
        self.assertEqual(got["accent"], "#112233")
        repeated = dc.resolve_source(theme(extra='red = "#aa0000"\n'))
        self.assertEqual(repeated["red"], "#aa0000")
        self.assertEqual(dc.parse_colors("a = \nb = '#abcdef'\n[h]\nc d = 1\n"), {"b": "#abcdef", "cd": "1"})

    def test_the_old_short_names_and_ansi_slots(self):
        text = 'bg = "#101010"\nfg = "#eeeeee"\ncolor1 = "#d00000"\ncolor2 = "#00d000"\ncolor3 = "#d0d000"\ncolor4 = "#0000d0"\ncolor5 = "#d000d0"\ncolor6 = "#00d0d0"\n'
        got = dc.resolve_source(text)
        self.assertEqual((got["background"], got["foreground"], got["red"], got["accent"]), ("#101010", "#eeeeee", "#d00000", "#0000d0"))
        self.assertEqual(dc.resolve_source(theme(ansi=ANSI.replace("magenta", "purple")))["magenta"], "#c678dd")

    def test_uppercase_and_tables_are_read(self):
        got = dc.resolve_source(theme(accent="#AABBCC", extra="[extra]\norange = \"#FF8800\"\n"))
        self.assertEqual((got["accent"], got["orange"]), ("#aabbcc", "#ff8800"))

    def test_a_missing_or_bad_colour_names_its_key(self):
        for key in ("cyan", "red", "background", "foreground"):
            text = "\n".join(line for line in theme().splitlines() if not line.startswith(key)) + "\n"
            with self.assertRaisesRegex(dc.SourceError, key):
                dc.resolve_source(text)
        with self.assertRaisesRegex(dc.SourceError, "accent"):
            dc.resolve_source(theme(accent="blue"))
        with self.assertRaisesRegex(dc.SourceError, "red"):
            dc.resolve_source(theme(ansi=ANSI.replace('"#e06c75"', '"#e06"')))
        with self.assertRaisesRegex(dc.SourceError, "accent is missing"):
            dc.resolve_source("accent = \n")  # an empty value is no value, as for Omarchy

    def test_it_agrees_with_omarchys_own_parser(self):
        parser = shutil.which("omarchy-theme-color") or "/usr/share/omarchy/bin/omarchy-theme-color"
        if not Path(parser).is_file():
            self.skipTest("omarchy-theme-color not installed")
        legacy = 'bg = "#101010"\nfg = "#eeeeee"\ncolor1 = "#d00000"\ncolor2 = "#00d000"\ncolor3 = "#d0d000"\ncolor4 = "#0000d0"\ncolor5 = "#d000d0"\ncolor6 = "#00d0d0"\n'
        for text in (theme(), theme(background="#fafafa", foreground="#202020"), legacy, theme(extra='orange = "#ff8800"\nmuted = "#777777"\n'),
                     theme(extra='red = "#aa0000"\n[more]\nselection_background = "#3b425280"\n'),
                     theme(ansi=ANSI).replace('accent = "#61afef"\n', "") + 'color4 = "#ff8800"\n'):
            with tempfile.TemporaryDirectory() as tmp:
                (Path(tmp) / "colors.toml").write_text(text)
                out = subprocess.run([parser, "--file", str(Path(tmp) / "colors.toml"), "--all"], capture_output=True, text=True, check=True).stdout
            theirs = dict(line.split("\t") for line in out.splitlines())
            ours = dc.resolve_source(text)
            for key, value in ours.items():
                self.assertEqual(theirs[key].lower(), value, f"{key} differs from omarchy-theme-color")


class Adapt(unittest.TestCase):
    def check_contrast(self, result):
        p, surface = result.palette, result.palette["background"]
        self.assertGreaterEqual(ac.contrast(p["accent"], surface), 4.5)
        self.assertGreaterEqual(ac.contrast(p["selection_foreground"], p["selection_background"]), 7)
        self.assertGreaterEqual(ac.contrast(p["foreground"], surface), 7)
        for key in (*dc.ANSI_KEYS, "muted"):
            self.assertGreaterEqual(ac.contrast(p[key], surface), 3, key)

    def lightness(self, colour):
        return ac.to_hsl(colour)[2]

    def test_every_output_key_is_a_colour_and_the_mode_follows_the_theme(self):
        dark, light = adapt(theme()), adapt(theme(background="#fdf6e3", foreground="#586e75", accent="#268bd2"))
        for result, mode in ((dark, "dark"), (light, "light")):
            self.assertEqual(set(result.palette), set(dc.OUTPUT_KEYS))
            self.assertEqual(result.palette["mode"], mode)
            for key, value in result.palette.items():
                if key != "mode":
                    self.assertRegex(value, r"^#[0-9a-f]{6}$", key)
            self.check_contrast(result)

    def test_the_surface_keeps_the_hue_and_the_clamp_bands_hold(self):
        # dark: too light, too dark, inside the band
        for background, low, high in (("#3a4a6a", 0.08, 0.16), ("#000000", 0.08, 0.16), ("#1e222a", 0.08, 0.16),
                                      ("#ffffff", 0.92, 0.975), ("#cccccc", 0.92, 0.975), ("#f2f0e8", 0.92, 0.975)):
            light = background in ("#ffffff", "#cccccc", "#f2f0e8")
            result = adapt(theme(background=background, foreground="#101010" if light else "#f0f0f0"))
            self.assertEqual(result.palette["mode"], "light" if light else "dark", background)
            surface = result.palette["background"]
            self.assertTrue(low - 0.006 <= self.lightness(surface) <= high + 0.006, (background, surface, self.lightness(surface)))
        # the hue of the theme's background is the hue of the surface
        result = adapt(theme(background="#2a1a40"))
        self.assertAlmostEqual(ac.hue(result.palette["background"]), ac.hue("#2a1a40"), delta=4)
        self.assertTrue(any(r.startswith("surfaces:") for r in result.rules))
        # the other surfaces follow: darker ones darker, lighter one lighter, on dark; on light the lighter one is the lightest
        dark = adapt(theme()).palette
        self.assertLess(self.lightness(dark["darker_background"]), self.lightness(dark["dark_background"]))
        self.assertLess(self.lightness(dark["dark_background"]), self.lightness(dark["background"]))
        self.assertLess(self.lightness(dark["background"]), self.lightness(dark["lighter_background"]))
        light = adapt(theme(background="#f4f0e8", foreground="#101010")).palette
        self.assertLess(self.lightness(light["darker_background"]), self.lightness(light["dark_background"]))
        self.assertLess(self.lightness(light["dark_background"]), self.lightness(light["background"]))
        self.assertLessEqual(self.lightness(light["background"]), self.lightness(light["lighter_background"]))

    def test_the_surface_saturation_is_capped(self):
        result = adapt(theme(background="#2b0a0a"))  # saturation 0.65
        self.assertGreater(ac.to_hsl("#2b0a0a")[1], 0.6)
        for key in dc.SURFACE_KEYS:
            self.assertLessEqual(ac.to_hsl(result.palette[key])[1], dc.SURFACE_SATURATION_MAX + 0.03, key)
        self.assertAlmostEqual(ac.to_hsl(result.palette["background"])[1], dc.SURFACE_SATURATION_MAX, delta=0.03)
        # a grey background stays grey
        grey = adapt(theme(background="#303030")).palette
        self.assertEqual(ac.to_hsl(grey["background"])[1], 0)
        # a less saturated one is not raised
        pale = adapt(theme(background="#1e2024")).palette
        self.assertLess(ac.to_hsl(pale["background"])[1], 0.1)

    def test_a_default_look_theme_comes_out_as_it_goes_in(self):
        # the shipped Glassy backgrounds are inside the bands, so dressing a theme with them gives surfaces close to them
        for name, mode in (("glassy", "dark"), ("glassy-light", "light")):
            shipped = tomllib.loads((ROOT / "themes" / name / "colors.toml").read_text())
            result = dc.adapt({**dc.resolve_source(theme(background=shipped["background"], foreground=shipped["foreground"], accent=shipped["accent"])), "mode": mode})
            for key in dc.SURFACE_KEYS:  # the offsets were taken from them: each lands within 2% of lightness
                self.assertAlmostEqual(self.lightness(result.palette[key]), self.lightness(shipped[key]), delta=0.02, msg=f"{name} {key}")

    def test_the_glass_numbers_are_the_shipped_ones_and_a_dim_text_is_said(self):
        for name, mode in (("glassy", "dark"), ("glassy-light", "light")):
            folder = ROOT / "themes" / name
            self.assertEqual(float(re.search(r"^alpha=([0-9.]+)$", (folder / "foot.ini").read_text(), re.M).group(1)), dc.DESIGNED_OPACITY[mode])
            self.assertEqual(float(re.search(r"brightness = ([0-9.]+)", (folder / "hyprland.lua").read_text()).group(1)), dc.BLUR_BRIGHTNESS[mode])
            g = dc.GLASSY[mode]
            self.assertGreaterEqual(dc.glass_contrast(g["foreground"], g["background"], mode, dc.DESIGNED_OPACITY[mode]), dc.CONTRAST_GLASS)
        # a theme whose text is bright enough says nothing about the glass; one whose text is dimmer than that says so, and the number is the one reported
        bright = adapt(theme(background="#14161c", foreground="#f4f4f8"))
        self.assertFalse(any(r.startswith("glass:") for r in bright.rules))
        dim = adapt(theme(background="#1b1b1b", foreground="#d4be98"))  # gruvbox cream: 9.5:1 on the surface, 3.6:1 over the glass
        self.assertTrue(any(r.startswith("glass:") and "will not make this theme more see-through than designed" in r for r in dim.rules), dim.rules)
        self.assertLess(dim.numbers["glass"], dc.CONTRAST_GLASS)

    def test_a_readable_accent_and_foreground_are_kept(self):
        result = adapt(theme(background="#14161c", foreground="#f4f4f8", accent="#7daea3"))
        self.assertEqual((result.palette["foreground"], result.palette["accent"]), ("#f4f4f8", "#7daea3"))
        self.assertFalse(any("accent clamped" in r or r.startswith("foreground") for r in result.rules))

    def test_a_dark_accent_is_clamped_by_lightness_only(self):
        result = adapt(theme(accent="#203060"))
        self.assertNotEqual(result.palette["accent"], "#203060")
        self.assertAlmostEqual(ac.hue(result.palette["accent"]), ac.hue("#203060"), delta=4)
        self.assertTrue(any(r.startswith("accent clamped") for r in result.rules))
        self.check_contrast(result)

    def test_a_low_contrast_foreground_falls_back_to_the_glassy_text(self):
        result = adapt(theme(background="#202020", foreground="#4a4a4a"))
        self.assertEqual(result.palette["foreground"], dc.GLASSY["dark"]["foreground"])
        self.assertTrue(any(r.startswith("foreground") for r in result.rules))

    def test_the_accent_falls_back_to_the_glassy_blue_when_none_reaches(self):
        original = ac.derive
        ac.derive = lambda *args, **kwargs: None
        try:
            dark = adapt(theme())
            light = adapt(theme(background="#f6f6fa", foreground="#101010"))
        finally:
            ac.derive = original
        self.assertEqual((dark.palette["accent"], dark.palette["selection"]), (dc.GLASSY["dark"]["accent"], dc.GLASSY["dark"]["selection"]))
        self.assertEqual(dark.palette["accent"], "#78a8ff")
        self.assertEqual((light.palette["accent"], light.palette["selection"]), (dc.GLASSY["light"]["accent"], dc.GLASSY["light"]["selection"]))
        self.assertTrue(any("the Glassy blue" in r for r in dark.rules))

    def test_neon_keeps_its_hue_and_caps_the_selection(self):
        result = adapt(theme(accent="#00ff9c"))
        self.assertTrue(any(r.startswith("neon accent") for r in result.rules))
        self.assertAlmostEqual(ac.hue(result.palette["accent"]), ac.hue("#00ff9c"), delta=3)
        self.assertLessEqual(ac.to_hsl(result.palette["selection"])[1], dc.SELECTION_SATURATION_MAX + 0.03)
        self.check_contrast(result)
        self.assertFalse(dc.is_neon("#1f5fd6"))

    def test_a_grey_accent_that_reads_is_kept_and_one_that_does_not_is_lightened(self):
        kept = adapt(theme(accent="#9aa0a6"))
        self.assertEqual(kept.palette["accent"], "#9aa0a6")
        self.assertTrue(any(r.startswith("grey accent") for r in kept.rules))
        lightened = adapt(theme(accent="#303030"))
        self.assertGreaterEqual(ac.contrast(lightened.palette["accent"], lightened.palette["background"]), 4.5)
        self.assertLess(ac.to_hsl(lightened.palette["accent"])[1], 0.05)  # still grey

    def test_a_chosen_accent_goes_through_the_same_rules(self):
        own = adapt(theme())
        chosen = dc.adapt(dc.resolve_source(theme()), None, "#e5c07b")
        self.assertNotEqual(chosen.palette["accent"], own.palette["accent"])
        self.assertTrue(any(r.startswith("accent #e5c07b chosen by you") for r in chosen.rules))
        self.check_contrast(chosen)
        dark = dc.adapt(dc.resolve_source(theme()), None, "#101820")  # unreadable on the surface: clamped like any accent
        self.assertGreaterEqual(ac.contrast(dark.palette["accent"], dark.palette["background"]), 4.5)
        self.assertTrue(any(r.startswith("accent clamped") for r in dark.rules))
        self.assertEqual(dc.adapt(dc.resolve_source(theme()), None, None).palette, own.palette)

    def test_the_ansi_rule_says_darkened_on_a_light_surface(self):
        light = adapt(theme(background="#fdf6e3", foreground="#586e75", accent="#268bd2", ansi=ANSI.replace("#e06c75", "#f0e8c0")))
        self.assertTrue(any(r.startswith("ANSI darkened") and "red #f0e8c0" in r for r in light.rules), light.rules)

    def test_dull_ansi_colours_are_lightened_and_the_rest_stay_verbatim(self):
        ansi = ANSI.replace("#e06c75", "#303a60")  # red that vanishes on the dark surface
        result = adapt(theme(ansi=ansi))
        self.assertNotEqual(result.palette["red"], "#303a60")
        self.assertGreaterEqual(ac.contrast(result.palette["red"], result.palette["background"]), 3)
        self.assertEqual(result.palette["green"], "#98c379")
        self.assertTrue(any(r.startswith("ANSI lightened") and "red #303a60" in r for r in result.rules))

    def test_a_forced_mode_uses_the_glassy_lightness_and_resolves_contrast(self):
        result = adapt(theme(background="#0a2a5a"), "light")
        self.assertEqual(result.palette["mode"], "light")
        self.assertAlmostEqual(self.lightness(result.palette["background"]), self.lightness(dc.GLASSY["light"]["background"]), delta=0.01)
        self.assertAlmostEqual(ac.hue(result.palette["background"]), ac.hue("#0a2a5a"), delta=6)  # the theme's hue stays
        self.assertTrue(any(r.startswith("mode forced to light") for r in result.rules))
        self.check_contrast(result)
        self.check_contrast(adapt(theme(background="#f4f0e8", foreground="#101010"), "dark"))
        self.assertFalse(any("mode forced" in r for r in adapt(theme(background="#fafafa", foreground="#202020"), "light").rules))  # the theme is light already

    def test_the_guarantees_hold_for_any_palette(self):
        rng = random.Random(7)
        names = ("accent", "foreground", "background", "red", "yellow", "green", "cyan", "blue", "magenta", "muted")
        for _ in range(300):
            text = "".join(f'{n} = "#%02x%02x%02x"\n' % (rng.randrange(256), rng.randrange(256), rng.randrange(256)) for n in names)
            for force in (None, "dark", "light"):
                result = dc.adapt(dc.resolve_source(text), force)
                self.check_contrast(result)
                low, high = dc.SURFACE_BANDS[result.palette["mode"]]
                self.assertTrue(low - 0.006 <= self.lightness(result.palette["background"]) <= high + 0.006 or result.palette["background"] == dc.GLASSY[result.palette["mode"]]["background"])
                self.assertLessEqual(ac.to_hsl(result.palette["background"])[1], dc.SURFACE_SATURATION_MAX + 0.04)


class Files(unittest.TestCase):
    """The shipped themes' hyprland.lua, foot.ini and ghostty.conf are what dress_files renders from their palettes: one source of truth."""

    def shipped(self, name):
        folder = ROOT / "themes" / name
        palette = tomllib.loads((folder / "colors.toml").read_text())
        palette["selection_background"], palette["selection_foreground"] = palette["selection"], palette["bright_foreground"]
        return folder, palette

    def test_the_shipped_terminal_files_are_rendered_from_their_palettes(self):
        for name in ("glassy", "glassy-light"):
            folder, palette = self.shipped(name)
            self.assertEqual(df.foot_ini(palette, name), (folder / "foot.ini").read_text(), f"{name} foot.ini")
            self.assertEqual(df.ghostty_conf(palette, name), (folder / "ghostty.conf").read_text(), f"{name} ghostty.conf")
            self.assertEqual(df.hyprland_lua(palette), (folder / "hyprland.lua").read_text(), f"{name} hyprland.lua")
            self.assertEqual(df.shell_bar_toml(palette), (folder / "shell.bar.toml").read_text(), f"{name} shell.bar.toml")

    def test_the_bar_is_the_themes_colours_over_the_designed_glass(self):
        for mode in ("dark", "light"):
            palette = adapt(theme(background="#10121a" if mode == "dark" else "#f4f5fa", foreground="#e8eaf2" if mode == "dark" else "#20222c")).palette
            bar = tomllib.loads(df.shell_bar_toml(palette))
            self.assertEqual((bar["background"], bar["text"], bar["active"]), (palette["background"], palette["foreground"], palette["red"]))
            self.assertEqual(bar["background-alpha"], dc.DESIGNED_OPACITY[palette["mode"]])
            self.assertEqual(bar["size-horizontal"], df.BAR_HEIGHT)
            self.assertGreater(bar["background-alpha"], 0.3)  # Hyprland leaves a pixel at or under 0.3 alpha sharp (ignore_alpha in lua/glassy.lua)
            # the text keeps 4.5:1 over the bar on a black and a white backdrop: the same contract as the terminals
            self.assertGreaterEqual(dc.glass_contrast(palette["foreground"], palette["background"], palette["mode"], bar["background-alpha"]), 4.5, mode)

    def test_a_dressed_theme_names_its_own_settings_files(self):
        palette = adapt(theme()).palette
        self.assertIn("include=~/.config/omatosh/foot-macos-x.ini\n", df.foot_ini(palette, "macos-x"))
        self.assertIn('config-file = ?"~/.config/omatosh/ghostty-macos-x.conf"\n', df.ghostty_conf(palette, "macos-x"))
        self.assertIn("-- Glassy, dressed from x (dark). ", df.hyprland_lua(palette, "Glassy, dressed from x (dark)"))

    def test_colors_toml_round_trips(self):
        palette = adapt(theme()).palette
        self.assertEqual(tomllib.loads(df.colors_toml(palette)), palette)


class Derive(unittest.TestCase):
    def test_the_selection_cap_changes_nothing_by_default(self):
        self.assertEqual(ac.derive("#2b88d8", "#202020", "#ffffff"), ac.derive("#2b88d8", "#202020", "#ffffff", None))
        capped = ac.derive("#00ff9c", "#202020", "#ffffff", 0.5)
        self.assertLessEqual(ac.to_hsl(capped.selection)[1], 0.53)


if __name__ == "__main__":
    unittest.main()
