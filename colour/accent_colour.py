"""The colour logic of the `accent` and `dress` commands (shared by the Omarchy looks), with no files of the theme touched.

pick_dominant   the most vibrant colour of a picture: saturation-weighted hue buckets, deterministic
adjust_lightness  the same hue, lighter or darker until it reads on a background (WCAG contrast ratio)
derive          accent and selection for one theme from a base colour, the way the shipped palettes relate them
"""
import colorsys
import re
import subprocess
from typing import NamedTuple

HEX = re.compile(r"^#[0-9a-f]{6}$")

# What counts as a vibrant pixel (HSV saturation and value, HSL lightness): near-grey, near-black and near-white are ignored.
SATURATION_MIN = 0.35
VALUE_MIN = 0.25
LIGHTNESS_MAX = 0.92
# Hue buckets of 30 degrees centred on 0 (so red is one bucket). A picture whose vibrant pixels are fewer than this
# share of all its pixels has no colour worth following.
BUCKETS = 12
VIBRANT_SHARE_MIN = 0.005
# A wallpaper's dominant colour is brought into this HSL lightness range (same hue and saturation) so that a deep navy or a
# pastel sky gives a colour that still looks like an accent; the contrast step after it only moves it further when it must.
LIGHTNESS_RANGE = (0.30, 0.65)
# The picture is read at this size at most (its aspect ratio is kept).
SAMPLE_SIZE = 128

# WCAG 2 contrast ratios. 4.5 is the AA ratio for text; the accent is used as text and as a UI line. The selection
# has to carry the theme's brightest text (the palettes check this at 7, AAA).
ACCENT_CONTRAST_MIN = 4.5
SELECTION_CONTRAST_MIN = 7.0
# How the shipped palettes relate selection to accent (#2b88d8 -> #1e4a73, #0067c0 -> #c2daf3): the accent's hue, a
# fixed lightness, and a share of its HSL saturation.
SELECTION_DARK = {"lightness": 0.28, "saturation": 0.85}
SELECTION_LIGHT = {"lightness": 0.86, "saturation": 0.67}
LIGHTNESS_STEP = 0.005


class Pick(NamedTuple):
    colour: str
    vibrant_share: float  # of all the pixels
    bucket_share: float  # of the vibrant pixels


class Derived(NamedTuple):
    accent: str
    selection: str
    accent_ratio: float
    selection_ratio: float


def parse_hex(colour):
    if not HEX.match(colour):
        raise ValueError(f"{colour!r} is not a #rrggbb colour")
    return tuple(int(colour[i:i + 2], 16) for i in (1, 3, 5))


def to_hex(r, g, b):
    return "#%02x%02x%02x" % (max(0, min(255, round(r))), max(0, min(255, round(g))), max(0, min(255, round(b))))


def luminance(colour):
    r, g, b = [c / 255 for c in parse_hex(colour)]
    r, g, b = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in (r, g, b)]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def hue(colour):
    """Hue in degrees, 0 to 360."""
    r, g, b = [c / 255 for c in parse_hex(colour)]
    return colorsys.rgb_to_hls(r, g, b)[0] * 360


def to_hsl(colour):
    r, g, b = [c / 255 for c in parse_hex(colour)]
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    return h, s, l


def from_hsl(h, s, l):
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    return to_hex(r * 255, g * 255, b * 255)


def pick_dominant(pixels):
    """The dominant vibrant colour of `pixels` (an iterable of (r, g, b) bytes), or None when there is none.

    Each vibrant pixel votes for its hue bucket with its saturation; the bucket with most votes wins (the lowest
    bucket on a tie) and its colour is the saturation-weighted mean of its pixels, with its lightness kept in LIGHTNESS_RANGE."""
    votes = [0.0] * BUCKETS
    sums = [[0.0, 0.0, 0.0] for _ in range(BUCKETS)]
    counts = [0] * BUCKETS
    total = vibrant = 0
    for r, g, b in pixels:
        total += 1
        h, l, s_hsl = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        hi, lo = max(r, g, b) / 255, min(r, g, b) / 255
        if hi < VALUE_MIN or l > LIGHTNESS_MAX or hi == lo:
            continue
        saturation = (hi - lo) / hi
        if saturation < SATURATION_MIN:
            continue
        vibrant += 1
        bucket = int((h * 360 + 180 / BUCKETS) // (360 / BUCKETS)) % BUCKETS
        votes[bucket] += saturation
        counts[bucket] += 1
        for i, c in enumerate((r, g, b)):
            sums[bucket][i] += saturation * c
    if total == 0 or vibrant / total < VIBRANT_SHARE_MIN:
        return None
    best = max(range(BUCKETS), key=lambda i: (votes[i], -i))
    r, g, b = [c / votes[best] for c in sums[best]]
    h, saturation, lightness = to_hsl(to_hex(r, g, b))
    colour = from_hsl(h, saturation, min(max(lightness, LIGHTNESS_RANGE[0]), LIGHTNESS_RANGE[1]))
    return Pick(colour, vibrant / total, counts[best] / vibrant)


def read_pixels(path):
    """The pixels of the first frame of an image, downscaled, as (r, g, b) tuples. Raises OSError when it cannot be read."""
    try:
        done = subprocess.run(
            ["magick", f"{path}[0]", "-auto-orient", "-resize", f"{SAMPLE_SIZE}x{SAMPLE_SIZE}", "-colorspace", "sRGB",
             "-background", "black", "-alpha", "remove", "-depth", "8", "rgb:-"],
            capture_output=True, timeout=60, check=False)
    except FileNotFoundError as error:
        raise OSError("ImageMagick (magick) is not installed") from error
    except subprocess.TimeoutExpired as error:
        raise OSError("ImageMagick took too long to read it") from error
    data = done.stdout
    if done.returncode != 0 or len(data) < 3:
        raise OSError(done.stderr.decode(errors="replace").strip().splitlines()[0] if done.stderr.strip() else "not an image ImageMagick can read")
    return [(data[i], data[i + 1], data[i + 2]) for i in range(0, len(data) - 2, 3)]


def adjust_lightness(colour, background, minimum):
    """`colour` itself when it reaches `minimum` contrast on `background`; otherwise the same hue and saturation,
    lighter on a dark background and darker on a light one, by the smallest step that does. None when none does."""
    if contrast(colour, background) >= minimum:
        return colour
    h, s, l = to_hsl(colour)
    sign = 1 if luminance(background) < 0.5 else -1
    steps = int(1 / LIGHTNESS_STEP)
    for i in range(1, steps + 1):
        l2 = l + sign * i * LIGHTNESS_STEP
        if not 0 <= l2 <= 1:
            return None
        candidate = from_hsl(h, s, l2)
        if contrast(candidate, background) >= minimum:
            return candidate
    return None


def derive(base, background, text, selection_saturation_max=None):
    """Accent and selection of one theme (its `background` and brightest text colour `text`) from `base`.

    The accent is `base` made readable on the background. The selection keeps its hue and relates to it as the shipped
    ones do, then moves away from the background until `text` reads on it. None when no colour of that hue does.
    `selection_saturation_max` (default none) caps the selection's starting saturation, for neon accents."""
    accent = adjust_lightness(base, background, ACCENT_CONTRAST_MIN)
    if accent is None:
        return None
    h, s, _ = to_hsl(accent)
    dark = luminance(background) < 0.5
    shape = SELECTION_DARK if dark else SELECTION_LIGHT
    start = from_hsl(h, min(1.0 if selection_saturation_max is None else selection_saturation_max, s * shape["saturation"]), shape["lightness"])
    # Text reads better on a darker selection under light text and on a lighter one under dark text.
    selection = adjust_lightness(start, text, SELECTION_CONTRAST_MIN)
    if selection is None:
        return None
    return Derived(accent, selection, contrast(accent, background), contrast(text, selection))
