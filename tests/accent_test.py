#!/usr/bin/env python3
"""The colour logic of the `accent` command (colour/accent_colour.py) on small pictures made with ImageMagick. No other file is touched."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "colour"))
import accent_colour as ac  # noqa: E402

DARK_BG, WHITE = "#202020", "#ffffff"
LIGHT_BG, BLACK = "#f3f3f3", "#000000"


def picture(folder, name, *magick_args):
    path = Path(folder) / name
    subprocess.run(["magick", *magick_args, str(path)], check=True)
    return str(path)


def hue_distance(a, b):
    d = abs(a - b) % 360
    return min(d, 360 - d)


class Pictures(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.TemporaryDirectory()
        d = cls.dir.name
        cls.red = picture(d, "red.png", "-size", "200x120", "xc:#d01a1a")
        cls.blue = picture(d, "blue.png", "-size", "200x120", "xc:#1a5fd0")
        cls.grey = picture(d, "grey.png", "-size", "200x120", "xc:#808080")
        cls.black = picture(d, "black.png", "-size", "200x120", "xc:#050505")
        cls.white = picture(d, "white.png", "-size", "200x120", "xc:#fbfbfb")
        cls.pastel = picture(d, "pastel.png", "-size", "200x120", "xc:#f5e9e9")
        # 90% grey, a small vivid green patch, and a few red pixels (fewer than the green)
        cls.mixed = picture(d, "mixed.png", "-size", "200x100", "xc:#707070",
                            "-fill", "#10c040", "-draw", "rectangle 0,0 39,49",
                            "-fill", "#e02020", "-draw", "rectangle 190,90 199,99")
        # red counts across the 0 degree hue wrap: half pure red, half a little toward magenta
        cls.wrap = picture(d, "wrap.png", "-size", "200x100", "xc:#e01010", "-fill", "#e0103a", "-draw", "rectangle 0,0 99,99")
        cls.notanimage = str(Path(d) / "text.png")
        Path(cls.notanimage).write_text("not an image")

    @classmethod
    def tearDownClass(cls):
        cls.dir.cleanup()

    def pick(self, path):
        return ac.pick_dominant(ac.read_pixels(path))

    def test_flat_colours_are_found(self):
        self.assertLess(hue_distance(ac.hue(self.pick(self.red).colour), 0), 5)
        self.assertLess(hue_distance(ac.hue(self.pick(self.blue).colour), ac.hue("#1a5fd0")), 5)

    def test_grey_black_white_and_pastel_have_no_colour(self):
        for path in (self.grey, self.black, self.white, self.pastel):
            self.assertIsNone(self.pick(path), path)

    def test_a_small_vivid_patch_wins_over_grey_and_over_fewer_pixels(self):
        found = self.pick(self.mixed)
        self.assertLess(hue_distance(ac.hue(found.colour), ac.hue("#10c040")), 8)
        self.assertLess(found.vibrant_share, 0.3)

    def test_red_either_side_of_zero_is_one_bucket(self):
        found = self.pick(self.wrap)
        self.assertGreater(found.bucket_share, 0.99)

    def test_the_choice_is_deterministic(self):
        self.assertEqual(self.pick(self.mixed), self.pick(self.mixed))

    def test_unreadable_files_raise(self):
        with self.assertRaises(OSError):
            ac.read_pixels(self.notanimage)
        with self.assertRaises(OSError):
            ac.read_pixels("/nonexistent/picture.png")

    def test_lightness_is_kept_in_range(self):
        for pixel in ((0, 20, 100), (255, 235, 90)):  # deep navy, pale yellow
            pick = ac.pick_dominant([pixel] * 50)
            self.assertIsNotNone(pick, pixel)
            self.assertTrue(ac.LIGHTNESS_RANGE[0] - 0.01 <= ac.to_hsl(pick.colour)[2] <= ac.LIGHTNESS_RANGE[1] + 0.01, pick)

    def test_a_tie_goes_to_the_lowest_bucket(self):
        pixels = [(200, 20, 20)] * 10 + [(20, 20, 200)] * 10
        self.assertEqual(ac.pick_dominant(pixels).colour, "#c81414")


class Contrast(unittest.TestCase):
    def test_wcag_reference_values(self):
        self.assertAlmostEqual(ac.contrast("#000000", "#ffffff"), 21.0, places=1)
        self.assertAlmostEqual(ac.contrast("#777777", "#ffffff"), 4.48, places=1)

    def test_a_colour_that_already_reads_is_kept_as_it_is(self):
        self.assertEqual(ac.adjust_lightness("#5aa0ff", DARK_BG, 4.5), "#5aa0ff")

    def test_dark_blue_is_lightened_on_the_dark_theme_with_its_hue(self):
        out = ac.adjust_lightness("#001a66", DARK_BG, ac.ACCENT_CONTRAST_MIN)
        self.assertGreaterEqual(ac.contrast(out, DARK_BG), ac.ACCENT_CONTRAST_MIN)
        self.assertLess(hue_distance(ac.hue(out), ac.hue("#001a66")), 6)

    def test_pale_yellow_is_darkened_on_the_light_theme(self):
        out = ac.adjust_lightness("#ffe680", LIGHT_BG, ac.ACCENT_CONTRAST_MIN)
        self.assertGreaterEqual(ac.contrast(out, LIGHT_BG), ac.ACCENT_CONTRAST_MIN)
        self.assertLess(ac.luminance(out), ac.luminance("#ffe680"))

    def test_nothing_reaches_contrast_on_a_mid_grey_background_that_asks_too_much(self):
        self.assertIsNone(ac.adjust_lightness("#808080", "#808080", 30))


class Derive(unittest.TestCase):
    def test_the_shipped_pairs_come_out_almost_as_shipped(self):
        dark = ac.derive("#2b88d8", DARK_BG, WHITE)
        light = ac.derive("#0067c0", LIGHT_BG, BLACK)
        for got, want in ((dark.selection, "#1e4a73"), (light.selection, "#c2daf3")):
            self.assertTrue(all(abs(a - b) <= 4 for a, b in zip(ac.parse_hex(got), ac.parse_hex(want))), (got, want))
        self.assertEqual(light.accent, "#0067c0")

    def test_every_hue_reads_on_both_themes(self):
        for h in range(0, 360, 15):
            for s in (0.4, 0.8, 1.0):
                for l in (0.2, 0.5, 0.8):
                    base = ac.from_hsl(h / 360, s, l)
                    for bg, text in ((DARK_BG, WHITE), (LIGHT_BG, BLACK)):
                        out = ac.derive(base, bg, text)
                        self.assertIsNotNone(out, (base, bg))
                        self.assertGreaterEqual(out.accent_ratio, ac.ACCENT_CONTRAST_MIN, (base, bg))
                        self.assertGreaterEqual(out.selection_ratio, ac.SELECTION_CONTRAST_MIN, (base, bg))

    def test_selection_keeps_the_accent_hue(self):
        out = ac.derive("#c01030", DARK_BG, WHITE)
        self.assertLess(hue_distance(ac.hue(out.selection), ac.hue(out.accent)), 8)

    def test_pale_wallpaper_colour_gives_different_accents_per_theme(self):
        dark = ac.derive("#ffe680", DARK_BG, WHITE)
        light = ac.derive("#ffe680", LIGHT_BG, BLACK)
        self.assertNotEqual(dark.accent, light.accent)
        self.assertGreater(ac.luminance(dark.accent), ac.luminance(light.accent))


if __name__ == "__main__":
    unittest.main()
