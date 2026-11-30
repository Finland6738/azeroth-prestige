"""Draws the rank badges, seals, category emblems and celebration emblem layers of AzerothPrestige/Media/ (M3.3,
docs/specs/SPEC-08-ui-badges.md sections 14.5 and 14.7, docs/specs/ui-style.md sections 6 and 7).

Everything is original and drawn here from simple vector shapes (polygons, circles, curves) with Pillow: no picture,
icon set or font from outside is read. New in Azeroth Prestige.

  Media/Badges/rank_<rank>_<division>[_16][_hc].tga   26 material ranks x 4 divisions: 64x64 and 16x16
  Media/Badges/apex_<rank>[_16][_hc].tga              9 apex ranks: 64x64 (Legend 128x128) and 16x16
  Media/Badges/seal_<rank>[_hc].tga                   9 historic "Ex-<apex>" seals, 32x32
  Media/Badges/cat_<category>[_16][_hc].tga           8 category emblems and the Global one: 64x64 and 16x16
  Media/Emblem/frame_<rank>.png                       35 material frames (26 + 9 apex), 256x256
  Media/Emblem/symbol_<category>.png                  9 category symbols
  Media/Emblem/ring_<family>.png                      5 family rings, white and grey: the game tints them
  Media/Emblem/numeral_<1-4>.png                      the Roman numerals I to IV (numeral_4 is IV)

`_hc` is the high contrast variant (ui-style.md sections 6 and 8.1). A badge carries the dot of its family colour
(top right) and, for a material rank, 1 to 4 pips (division IV = 1 pip). The 16 px dot and pips are placed on whole
pixels. The detail grows with the division: IV the base shape, III adds a rim, II an inlay, I a crest and a glint.

The output depends only on this file and the Pillow version: no randomness, no time stamp. Running it twice gives
identical files (--check proves it against the committed ones).

Usage: python -X utf8 tools/make_badges.py            rewrite the files (needs Pillow)
       python -X utf8 tools/make_badges.py --check    render to a temporary folder and compare with the files
       python -X utf8 tools/make_badges.py --sheet <file.png>   a contact sheet of every picture, to look at them
The lists of names and colours below are the ones Badges/Provider.lua composes paths from; tools/check_badges.py (no
Pillow needed) compares them with Data/Ladder.lua and UI/Theme.lua and measures the pictures.
"""
import math
import os
import struct
import sys
import tempfile
import zlib

try:   # only drawing needs Pillow: tools/check_badges.py imports the lists below without it
    from PIL import Image, ImageChops, ImageDraw, ImageFilter
except ImportError:
    Image = ImageChops = ImageDraw = ImageFilter = None

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "AzerothPrestige", "Media")
BADGES, EMBLEM = "Badges", "Emblem"
# The format of the celebration layers (SPEC-08 section 14.7: the client loading PNG files is still to be tried in game;
# if it does not, write ".tga" here and in Badges/Provider.lua).
LAYER_EXT = ".png"

# --- names and colours ---------------------------------------------------------------------------------------------

# Family dot colours: the family-* tokens of UI/Theme.lua (SPEC-08 section 14.7).
FAMILY_COLOURS = {"forge": "#F4F4F4", "noble": "#3DBE4E", "crystal": "#2F7BE0", "myth": "#9B4FE0",
                  "ascension": "#F58A1F"}
OUTLINE = "#101418"     # family-outline
CREAM = "#F6F1E4"       # cel-text
SURFACE = "#0B1518"     # cel-surface
GOLD = "#E8C46A"        # cel-gold
DEMOTE = "#7D8A90"      # cel-demote
PIP = "#F4F4F4"
LEGEND_COLOURS = ("#FF7AD9", "#7AD7FF", "#9BFFB0", "#FFE27A")   # cel-legend-1..4

# The 26 material ranks of Data/Ladder.lua, from the lowest: id (lower case), family, dominant colour (SPEC-08 §14.7).
MATERIALS = [
    ("wood", "forge", "#8B5A2B"), ("bone", "forge", "#E3D9C6"), ("stone", "forge", "#8A8A8A"),
    ("copper", "forge", "#B87333"), ("tin", "forge", "#A9ACB6"), ("bronze", "forge", "#CD7F32"),
    ("iron", "forge", "#5A5F66"), ("steel", "forge", "#7B8FA1"),
    ("silver", "noble", "#C0C0C0"), ("gold", "noble", "#D4AF37"), ("platinum", "noble", "#A7B4BE"),
    ("mithril", "noble", "#5FB3C9"), ("truesilver", "noble", "#DDE6EA"), ("dark_iron", "noble", "#2B2B30"),
    ("thorium", "noble", "#7A3FB0"),
    ("topaz", "crystal", "#FFC87C"), ("amethyst", "crystal", "#9966CC"), ("sapphire", "crystal", "#0F52BA"),
    ("emerald", "crystal", "#2E8B57"), ("ruby", "crystal", "#C41E3A"), ("diamond", "crystal", "#E8F4F8"),
    ("obsidian", "crystal", "#2A1E3A"),
    ("arcanite", "myth", "#E0457B"), ("orichalcum", "myth", "#D4823A"), ("elementium", "myth", "#FF6A1A"),
    ("dragonite", "myth", "#1FA37A"),
]
DIVISIONS = ("iv", "iii", "ii", "i")          # Ladder.DIVISIONS: index 0 = IV = 1 pip
APEX = ["challenger", "master", "grandmaster", "ascendant", "aspect", "keeper", "titan", "celestial", "legend"]
CATEGORIES = ["van", "del", "pat", "adv", "dip", "art", "mer", "ste", "global"]
FAMILIES = ["forge", "noble", "crystal", "myth", "ascension"]
NUMERALS = (1, 2, 3, 4)

ICON, SMALL, LEGEND_ICON, SEAL, LAYER = 64, 16, 128, 32, 256


def icon_files(stem, size):
    """(file name, size, high contrast) of one subject: the large icon and the 16 px one, normal and high contrast."""
    return [(f"{stem}.tga", size, False), (f"{stem}_16.tga", SMALL, False),
            (f"{stem}_hc.tga", size, True), (f"{stem}_16_hc.tga", SMALL, True)]


def expected():
    """{relative path under Media/: (width, height)} of every file this tool writes."""
    out = {}
    for rank, _, _ in MATERIALS:
        for division in DIVISIONS:
            for name, size, _ in icon_files(f"rank_{rank}_{division}", ICON):
                out[f"{BADGES}/{name}"] = (size, size)
    for rank in APEX:
        for name, size, _ in icon_files(f"apex_{rank}", LEGEND_ICON if rank == "legend" else ICON):
            out[f"{BADGES}/{name}"] = (size, size)
        for suffix in ("", "_hc"):
            out[f"{BADGES}/seal_{rank}{suffix}.tga"] = (SEAL, SEAL)
    for cat in CATEGORIES:
        for name, size, _ in icon_files(f"cat_{cat}", ICON):
            out[f"{BADGES}/{name}"] = (size, size)
    layers = ([f"frame_{rank}" for rank, _, _ in MATERIALS] + [f"frame_{rank}" for rank in APEX]
              + [f"symbol_{cat}" for cat in CATEGORIES] + [f"ring_{family}" for family in FAMILIES]
              + [f"numeral_{n}" for n in NUMERALS])
    for name in layers:
        out[f"{EMBLEM}/{name}{LAYER_EXT}"] = (LAYER, LAYER)
    return out


# --- colours ---------------------------------------------------------------------------------------------------------

def rgb(colour):
    return tuple(int(colour[i:i + 2], 16) for i in (1, 3, 5))


def mix(a, b, t):
    """The colour `t` of the way from a to b (tuples)."""
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


WHITE, BLACK = (255, 255, 255), (0, 0, 0)


def luminance(c):
    def channel(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * channel(c[0]) + 0.7152 * channel(c[1]) + 0.0722 * channel(c[2])


def tones(colour):
    """Two or three tones of a material (SPEC-08 §14.7) and its edge: a dark material gets a light edge, so it reads on
    the dark interface."""
    base = rgb(colour) if isinstance(colour, str) else colour
    dim = luminance(base) < 0.12
    return {
        "hi": mix(base, WHITE, 0.62), "light": mix(base, WHITE, 0.40 if dim else 0.34), "base": base,
        "dark": mix(base, BLACK, 0.24), "deep": mix(base, BLACK, 0.52),
        "edge": mix(base, WHITE, 0.46) if dim else mix(base, BLACK, 0.68),
        "outline": rgb(OUTLINE), "cream": rgb(CREAM), "gold": rgb(GOLD), "surface": rgb(SURFACE),
        "white": WHITE, "black": BLACK,
    }


# --- geometry (unit coordinates: x right, y down, the subject within -1..1) -------------------------------------------

def ellipse(cx, cy, rx, ry=None, n=72, start=0.0, end=360.0):
    ry = rx if ry is None else ry
    steps = max(2, int(n * abs(end - start) / 360.0))
    full = abs(end - start) >= 360.0
    out = []
    for i in range(steps if full else steps + 1):
        a = math.radians(start + (end - start) * i / steps)
        out.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
    return out


def regular(n, r, rot=-90.0, cx=0.0, cy=0.0):
    return [(cx + r * math.cos(math.radians(rot + 360.0 * i / n)), cy + r * math.sin(math.radians(rot + 360.0 * i / n)))
            for i in range(n)]


def star(n, outer, inner, rot=-90.0, cx=0.0, cy=0.0):
    out = []
    for i in range(2 * n):
        r = outer if i % 2 == 0 else inner
        a = math.radians(rot + 180.0 * i / n)
        out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def cubic(p0, p1, p2, p3, n=18):
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(tuple(u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
                         for a, b, c, d in zip(p0, p1, p2, p3)))
    return out


def rounded(points, radius):
    """A polygon with its corners rounded (a quadratic curve at each vertex)."""
    out = []
    n = len(points)
    for i in range(n):
        p, v, q = points[i - 1], points[i], points[(i + 1) % n]

        def toward(other):
            dx, dy = other[0] - v[0], other[1] - v[1]
            length = math.hypot(dx, dy) or 1.0
            k = min(radius, length / 2) / length
            return v[0] + dx * k, v[1] + dy * k

        a, b = toward(p), toward(q)
        for s in range(7):
            t = s / 6
            u = 1 - t
            out.append((u * u * a[0] + 2 * u * t * v[0] + t * t * b[0], u * u * a[1] + 2 * u * t * v[1] + t * t * b[1]))
    return out


def turn(points, degrees, cx=0.0, cy=0.0):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in points]


def scaled(points, k, dx=0.0, dy=0.0):
    return [(x * k + dx, y * k + dy) for x, y in points]


def mirrored(points):
    return [(-x, y) for x, y in reversed(points)]


# Shape items: a polygon (list of points) or ("stroke", points, width, closed).
def stroke(points, width, closed=False):
    return ("stroke", points, width, closed)


def move_item(item, fn):
    if isinstance(item, tuple) and item[0] == "stroke":
        return ("stroke", fn(item[1]), item[2], item[3])
    return fn(item)


# --- drawing -----------------------------------------------------------------------------------------------------------

class Canvas:
    """A picture of `size` pixels drawn `ss` times larger. Coordinates are design units: `unit` design units wide."""

    def __init__(self, size, unit, ss):
        self.size, self.ss = size, ss
        self.px = size * ss
        self.k = self.px / unit
        self.img = Image.new("RGBA", (self.px, self.px), (0, 0, 0, 0))
        # the transform of unit shapes: centre and radius in design units
        self.cx = self.cy = unit / 2
        self.r = unit / 2

    def place(self, cx, cy, r):
        self.cx, self.cy, self.r = cx, cy, r

    def at(self, p):
        return ((self.cx + p[0] * self.r) * self.k, (self.cy + p[1] * self.r) * self.k)

    def empty(self):
        return Image.new("L", (self.px, self.px), 0)

    def mask(self, items, grow=0.0):
        """The union of shape items, grown by `grow` design units."""
        m = self.empty()
        d = ImageDraw.Draw(m)
        g = grow * self.k

        def thick(points, width, closed):
            if closed:
                points = points + points[:1]
            r = width / 2
            for a, b in zip(points, points[1:]):
                d.line([a, b], fill=255, width=max(1, int(round(width))))
            for x, y in points:
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)

        for item in items:
            if isinstance(item, tuple) and item[0] == "stroke":
                width = max(1.0, item[2] * self.r * self.k) + 2 * g
                thick([self.at(p) for p in item[1]], width, item[3])
            else:
                points = [self.at(p) for p in item]
                d.polygon(points, fill=255)
                if g > 0:
                    thick(points, 2 * g, True)
                elif g < 0:   # shrink: erase along the outline
                    closed = points + points[:1]
                    for a, b in zip(closed, closed[1:]):
                        d.line([a, b], fill=0, width=int(round(-2 * g)))
                    for x, y in points:
                        d.ellipse([x + g, y + g, x - g, y - g], fill=0)
        return m

    def paint(self, mask, colour, alpha=255):
        layer = Image.new("RGBA", (self.px, self.px), tuple(colour) + (0,))
        layer.putalpha(mask if alpha == 255 else mask.point(lambda v: v * alpha // 255))
        self.img = Image.alpha_composite(self.img, layer)

    def gradient(self, mask, top, bottom, y0, y1):
        """Fills `mask` with a vertical gradient between the design heights y0 and y1."""
        column = Image.new("RGBA", (1, self.px))
        for y in range(self.px):
            t = min(1.0, max(0.0, (y / self.k - y0) / max(0.001, y1 - y0)))
            column.putpixel((0, y), mix(top, bottom, t) + (255,))
        layer = column.resize((self.px, self.px), Image.NEAREST)
        layer.putalpha(mask)
        self.img = Image.alpha_composite(self.img, layer)

    def disc(self, x, y, radius, colour, alpha=255):
        """A circle given in design units (not through the shape transform)."""
        m = self.empty()
        k = self.k
        ImageDraw.Draw(m).ellipse([(x - radius) * k, (y - radius) * k, (x + radius) * k - 1, (y + radius) * k - 1],
                                  fill=255)
        self.paint(m, colour, alpha)

    def done(self):
        return self.img.resize((self.size, self.size), Image.LANCZOS if self.size > SMALL else Image.BOX)


def intersect(a, b):
    return ImageChops.multiply(a, b)


# --- the 26 materials: shape and facets -------------------------------------------------------------------------------

def m_wood():
    trunk = [(-.62, -.46), (.62, -.46), (.64, .40), (.94, .84), (.50, .74), (.16, .90), (-.18, .76), (-.58, .90),
             (-.94, .80), (-.64, .40)]
    top = ellipse(0, -.46, .62, .30)
    f = [(rect(.24, -.5, 1, 1), "dark"), (top, "hi"), (ellipse(0, -.46, .50, .23), "light"),
         (stroke(ellipse(0, -.46, .36, .16), .07, True), "dark"), (stroke(ellipse(.02, -.46, .17, .075), .07, True), "dark"),
         (stroke([(-.38, -.02), (-.42, .48), (-.58, .78)], .09), "deep"),
         (stroke([(-.04, .06), (-.02, .66)], .09), "deep"), (stroke([(.34, -.04), (.38, .44), (.54, .74)], .09), "deep")]
    return [trunk, top], f


def m_bone():
    shaft = rect(-.62, -.17, .62, .17)
    knobs = [ellipse(x, y, .27) for x in (-.66, .66) for y in (-.21, .21)]
    body = [turn(p, -42) for p in [shaft] + knobs]
    f = [(turn(rect(-1.2, .04, 1.2, .7), -42), "dark"), (stroke(turn([(-.46, -.07), (.40, -.07)], -42), .08), "hi")]
    return body, f


def m_stone():
    block = rounded([(-.80, -.52), (-.54, -.76), (.60, -.72), (.84, -.48), (.78, .60), (.54, .80), (-.62, .76),
                     (-.84, .54)], .10)
    face = [(-.54, -.46), (.52, -.44), (.56, .50), (-.56, .48)]
    f = [([(-1, -1), (1, -1), (.52, -.44), (-.54, -.46)], "light"), ([(1, -1), (1, 1), (.56, .50), (.52, -.44)], "dark"),
         ([(-1, 1), (1, 1), (.56, .50), (-.56, .48)], "deep"), (face, "base"),
         (stroke([(-.10, -.44), (.04, -.14), (-.12, .08), (.02, .30)], .06), "deep"),
         (stroke([(.04, -.14), (.28, -.04)], .05), "deep")]
    return [block], f


def m_copper():
    dome = cubic((-.86, .66), (-.84, -.30), (-.54, -.78), (-.10, -.78)) + cubic((.10, -.78), (.54, -.78), (.84, -.30),
                                                                               (.86, .66))
    body = rounded(dome, .12)
    f = [(rect(-1, .26, 1, 1), "dark"), (cubic((-.64, .14), (-.58, -.52), (-.30, -.66), (.24, -.60))
                                         + cubic((.24, -.40), (-.20, -.44), (-.42, -.30), (-.46, .14)), "light"),
         (stroke([(-.78, .26), (.78, .26)], .07), "deep")]
    return [body], f


def m_tin():
    side = rect(-.88, -.14, .88, .30)
    top, bottom = ellipse(0, -.14, .88, .40), ellipse(0, .30, .88, .40)
    f = [(side, "dark"), (bottom, "dark"), (rect(.30, -.14, 1, .8), "deep"), (top, "light"),
         (ellipse(0, -.14, .58, .24), "base"), (stroke(ellipse(0, -.14, .58, .24), .06, True), "deep"),
         (stroke([(-.58, .30), (-.58, .52)], .07), "light")]
    return [side, top, bottom], f


def bar(cx, cy, w, h):
    """One small ingot, a trapezoid seen from the front."""
    return rounded([(cx - w * .66, cy - h), (cx + w * .66, cy - h), (cx + w, cy + h), (cx - w, cy + h)], .06)


def m_bronze():
    bars = [bar(-.52, .46, .46, .28), bar(.52, .46, .46, .28), bar(0, -.20, .48, .30)]
    f = []
    for cx, cy, w, h in ((-.52, .46, .46, .28), (.52, .46, .46, .28), (0, -.20, .48, .30)):
        f += [(rect(cx - w, cy + h * .3, cx + w, cy + h), "dark"), (bar(cx, cy - h * .42, w * .58, h * .34), "light")]
    return bars, f


def m_iron():
    anvil = [(-1.0, -.50), (-.36, -.62), (.90, -.62), (.90, -.24), (.46, -.14), (.24, .06), (.30, .36), (.74, .54),
             (.74, .80), (-.62, .80), (-.62, .54), (-.20, .36), (-.14, .06), (-.40, -.12), (-.70, -.22)]
    f = [(rect(-1, -.66, 1, -.46), "light"), (rect(.18, -.46, 1, 1), "dark"), (rect(-.7, .56, .8, .62), "deep"),
         (stroke([(-.34, -.30), (.62, -.30)], .08), "deep")]
    return [rounded(anvil, .07)], f


def m_steel():
    plate = rounded(regular(8, .93, -67.5), .08)
    f = [([(-1, -1), (1, -1), (0, 0)], "light"), ([(-1, 1), (1, 1), (0, 0)], "dark"), (regular(8, .58, -67.5), "base"),
         (stroke(regular(8, .58, -67.5), .06, True), "deep")]
    f += [(ellipse(x, y, .075), "hi") for x, y in regular(4, .73, -90)]
    f += [(stroke([(-.28, .28), (.28, -.28)], .09), "light")]
    return [plate], f


def m_silver():
    hexagon = rounded([(0, -.98), (.58, -.62), (.58, .62), (0, .98), (-.58, .62), (-.58, -.62)], .07)
    f = [(rect(-1, -1, 0, 1), "light"), (rect(0, -1, 1, 1), "dark"),
         ([(0, -.70), (.30, -.46), (.30, .46), (0, .70), (-.30, .46), (-.30, -.46)], "base"),
         (stroke([(0, -.66), (0, .66)], .07), "hi")]
    return [hexagon], f


def m_gold():
    body = rounded([(-.62, -.52), (.62, -.52), (1.0, .50), (-1.0, .50)], .07)
    f = [([(-.62, -.52), (.62, -.52), (.50, -.18), (-.50, -.18)], "hi"), (rect(-1, .24, 1, 1), "dark"),
         ([(.50, -.18), (.62, -.52), (1.0, .50), (.80, .50)], "deep"),
         (stroke(ellipse(0, .06, .17), .07, True), "deep"), (stroke([(-.80, .24), (.80, .24)], .05), "light")]
    return [body], f


def m_platinum():
    shield = rounded([(-.78, -.80), (0, -.68), (.78, -.80), (.74, .10), (0, .96), (-.74, .10)], .09)
    f = [(rect(0, -1, 1, 1), "dark"), ([(-.54, -.52), (0, -.44), (.54, -.52), (.50, .04), (0, .64), (-.50, .04)], "light"),
         (stroke([(-.40, -.16), (0, .10), (.40, -.16)], .11), "deep"),
         (stroke([(-.28, -.34), (0, -.16), (.28, -.34)], .08), "deep")]
    return [shield], f


def m_mithril():
    leaf = cubic((0, -1.02), (.78, -.50), (.82, .38), (0, 1.02)) + cubic((0, 1.02), (-.82, .38), (-.78, -.50), (0, -1.02))
    leaf = turn(leaf, 32)
    f = [(turn(rect(0, -1.2, 1, 1.2), 32), "dark"), (stroke(turn([(0, -.84), (0, .96)], 32), .08), "hi")]
    for y in (-.38, .04, .44):
        f += [(stroke(turn([(0, y + .12), (-.34, y - .16)], 32), .06), "light"),
              (stroke(turn([(0, y + .12), (.34, y - .16)], 32), .06), "light")]
    return [leaf], f


def m_truesilver():
    body = rounded(star(4, 1.04, .40), .05)
    f = [([(0, 0), (0, -1.1), (.5, -.5)], "dark"), ([(0, 0), (1.1, 0), (.5, .5)], "dark"),
         ([(0, 0), (0, 1.1), (-.5, .5)], "dark"), ([(0, 0), (-1.1, 0), (-.5, -.5)], "dark"),
         (regular(4, .24), "hi"), (stroke(regular(4, .24), .05, True), "deep")]
    return [body], f


def m_dark_iron():
    body = star(6, 1.02, .70, -90)
    f = [(regular(6, .66, -60), "dark"), (stroke(regular(6, .66, -60), .07, True), "light"),
         (regular(6, .30, -90), "deep"), (stroke(regular(6, .30, -90), .06, True), "hi")]
    f += [(stroke([(0, 0), p], .05), "light") for p in regular(6, .30, -90)]
    return [body], f


def m_thorium():
    lobes = [ellipse(x, y, .47) for x, y in regular(3, .52, -90)]
    f = [(rect(-1, .16, 1, 1), "dark")]
    f += [(ellipse(x * .98, y * .98, .24), "light") for x, y in regular(3, .52, -90)]
    f += [(stroke([(0, 0), p], .10), "deep") for p in regular(3, .30, -30)]
    f += [(ellipse(0, 0, .17), "hi")]
    return lobes + [regular(3, .52, -90)], f


def m_topaz():
    drop = cubic((0, -1.04), (.20, -.62), (.76, -.18), (.74, .30)) + cubic((.74, .30), (.72, .74), (.38, .96), (0, .96)) \
        + cubic((0, .96), (-.38, .96), (-.72, .74), (-.74, .30)) + cubic((-.74, .30), (-.76, -.18), (-.20, -.62),
                                                                         (0, -1.04))
    table = [(0, -.46), (.38, .12), (.28, .52), (0, .66), (-.28, .52), (-.38, .12)]
    f = [([(0, -1.1), (-1, .1), (-.38, .12), (0, -.46)], "hi"), ([(0, -1.1), (1, .1), (.38, .12), (0, -.46)], "light"),
         ([(1, .1), (1, 1.1), (.28, .52), (.38, .12)], "dark"), ([(-1, 1.1), (1, 1.1), (.28, .52), (0, .66),
                                                                 (-.28, .52)], "deep"),
         (table, "light"), (stroke(table, .045, True), "hi")]
    return [drop], f


def m_amethyst():
    centre = [(-.28, -.62), (0, -1.02), (.28, -.62), (.30, .70), (-.30, .70)]
    left = turn([(-.66, -.34), (-.46, -.66), (-.24, -.34), (-.22, .60), (-.64, .60)], -26, -.4, .6)
    right = turn([(.24, -.20), (.46, -.50), (.66, -.20), (.64, .60), (.22, .60)], 28, .4, .6)
    base = rounded([(-.80, .48), (.80, .48), (.58, .88), (-.58, .88)], .08)
    f = [(left, "dark"), (right, "dark"), (centre, "base"), ([(0, -1.02), (.28, -.62), (.30, .70), (0, .70)], "light"),
         ([(0, -1.02), (.28, -.62), (0, -.46), (-.28, -.62)], "hi"), (stroke([(0, -.46), (0, .70)], .05), "hi"),
         (base, "deep")]
    return [centre, left, right, base], f


def m_sapphire():
    outer = ellipse(0, 0, .76, .96, 12)
    inner = ellipse(0, 0, .42, .56, 12)
    f = [([(-1, -1), (0, -1), (0, 0), (-1, 0)], "light"), ([(0, 0), (1, 0), (1, 1), (0, 1)], "deep"),
         ([(0, -1), (1, -1), (1, 0), (0, 0)], "dark"), (inner, "base"), (stroke(inner, .05, True), "hi")]
    f += [(stroke([a, b], .035), "light") for a, b in zip(outer, inner)]
    f += [([(-.26, -.30), (-.02, -.40), (-.24, .00)], "hi")]
    return [outer], f


def octagon(w, h, cut):
    return [(-w + cut, -h), (w - cut, -h), (w, -h + cut), (w, h - cut), (w - cut, h), (-w + cut, h), (-w, h - cut),
            (-w, -h + cut)]


def m_emerald():
    f = [([(-1, -1), (1, -1), (0, 0)], "light"), ([(-1, 1), (1, 1), (0, 0)], "deep"),
         ([(1, -1), (1, 1), (0, 0)], "dark"), (octagon(.74, .46, .20), "base"),
         (stroke(octagon(.74, .46, .20), .045, True), "hi"), (octagon(.48, .24, .12), "light"),
         (stroke([(-.34, .10), (-.14, -.12)], .08), "hi")]
    return [octagon(1.0, .70, .30)], f


def m_ruby():
    heart = cubic((0, -.42), (.14, -.90), (.98, -.92), (.96, -.24)) + cubic((.96, -.24), (.94, .22), (.40, .56),
                                                                            (0, .96)) \
        + cubic((0, .96), (-.40, .56), (-.94, .22), (-.96, -.24)) + cubic((-.96, -.24), (-.98, -.92), (-.14, -.90),
                                                                          (0, -.42))
    table = [(0, -.22), (.44, -.38), (.50, -.06), (0, .46), (-.50, -.06), (-.44, -.38)]
    f = [(rect(-1, -1, 0, 1), "light"), (rect(0, -1, 1, 1), "dark"), ([(-1, 1), (1, 1), (0, .46)], "deep"),
         (table, "base"), (stroke(table, .05, True), "hi"), (stroke([(-.64, -.44), (-.38, -.62)], .09), "hi")]
    return [heart], f


def m_diamond():
    body = [(-.50, -.66), (.50, -.66), (1.02, -.18), (0, .94), (-1.02, -.18)]
    f = [(rect(-1.1, -1, 1.1, -.18), "light"), ([(-.50, -.66), (0, -.66), (-.26, -.18)], "hi"),
         ([(0, -.66), (.50, -.66), (.26, -.18)], "hi"), ([(-1.02, -.18), (-.34, -.18), (0, .94)], "base"),
         ([(-.34, -.18), (.34, -.18), (0, .94)], "light"), ([(.34, -.18), (1.02, -.18), (0, .94)], "dark"),
         (stroke([(-1.02, -.18), (1.02, -.18)], .05), "deep"), (stroke([(-.34, -.18), (0, .94), (.34, -.18)], .045),
                                                                 "deep")]
    return [body], f


def m_obsidian():
    body = [(-.14, -1.04), (.22, -.46), (.66, -.66), (.50, -.08), (.98, .34), (.38, .42), (.30, .96), (-.16, .56),
            (-.80, .76), (-.58, .16), (-.98, -.22), (-.38, -.36)]
    f = [([(-.14, -1.04), (.22, -.46), (0, 0), (-.38, -.36)], "light"), ([(.66, -.66), (.50, -.08), (0, 0)], "dark"),
         ([(.98, .34), (.38, .42), (0, 0)], "light"), ([(.30, .96), (-.16, .56), (0, 0)], "deep"),
         ([(-.80, .76), (-.58, .16), (0, 0)], "dark"), (stroke([(-.98, -.22), (0, 0), (-.14, -1.04)], .045), "hi"),
         (stroke([(0, 0), (.50, -.08)], .045), "hi"), (stroke([(0, 0), (-.16, .56)], .045), "light")]
    return [body], f


def rune(kind, k=1.0, dy=0.0):
    """An original geometric mark (no letter of any alphabet)."""
    lines = {
        "arc": [[(0, -.34), (0, .34)], [(0, -.12), (.20, -.30)], [(0, .12), (-.20, .30)], [(-.18, -.14), (.18, .14)]],
        "sun": [[(-.20, 0), (0, -.20), (.20, 0), (0, .20), (-.20, 0)], [(0, -.36), (0, -.20)], [(0, .20), (0, .36)]],
    }[kind]
    return [stroke(scaled(line, k, 0, dy), .075 * k) for line in lines]


def m_arcanite():
    body = [(0, -1.04), (.80, 0), (0, 1.04), (-.80, 0)]
    nodes = [ellipse(x, y, .17) for x, y in ((0, -.86), (.66, 0), (0, .86), (-.66, 0))]
    f = [(rect(0, -1.2, 1, 1.2), "dark"), ([(0, -.66), (.48, 0), (0, .66), (-.48, 0)], "deep")]
    f += [(ellipse(x, y, .08), "hi") for x, y in ((0, -.86), (.66, 0), (0, .86), (-.66, 0))]
    f += [(item, "hi") for item in rune("arc", 1.15)]
    return [body] + nodes, f


def m_orichalcum():
    body = star(12, 1.0, .76, -90)
    f = [(ellipse(0, 0, .68), "light"), (ellipse(0, 0, .54), "deep"), (ellipse(0, 0, .42), "base"),
         (stroke(ellipse(0, 0, .60), .05, True), "hi")]
    f += [(item, "hi") for item in rune("sun", 1.0)]
    return [body], f


def m_elementium():
    flame = (cubic((.04, -1.06), (.12, -.62), (.58, -.52), (.52, -.12)) + cubic((.52, -.12), (.80, -.22), (.84, -.46),
                                                                                (.80, -.58))
             + cubic((.80, -.58), (1.10, -.08), (1.00, .44), (.66, .72)) + cubic((.66, .72), (.40, .96), (.18, .98),
                                                                                 (0, .98))
             + cubic((0, .98), (-.58, .98), (-.98, .60), (-.90, .08)) + cubic((-.90, .08), (-.86, -.20), (-.68, -.36),
                                                                              (-.66, -.62))
             + cubic((-.66, -.62), (-.48, -.44), (-.40, -.28), (-.40, -.14))
             + cubic((-.40, -.14), (-.44, -.58), (-.28, -.88), (.04, -1.06)))
    inner = scaled(flame, .58, 0, .30)
    f = [(rect(.30, -1.2, 1.2, 1.2), "dark"), (inner, "light"), (scaled(flame, .28, 0, .52), "hi"),
         (stroke([(-.58, .58), (.58, .58)], .07), "deep")]
    return [flame], f


def m_dragonite():
    body = [(-.94, -.82), (-.48, -.38), (-.22, -.78), (0, -1.04), (.22, -.78), (.48, -.38), (.94, -.82), (.84, .14),
            (.56, .56), (0, 1.0), (-.56, .56), (-.84, .14)]
    f = [(rect(0, -1.2, 1.2, 1.2), "dark")]
    for row, xs in ((-.10, (-.42, 0, .42)), (.24, (-.21, .21)), (.54, (0,))):
        for x in xs:
            f += [(stroke(ellipse(x, row, .22, .24, 48, 15, 165), .065), "hi")]
    f += [([(0, -.82), (.16, -.50), (0, -.24), (-.16, -.50)], "light")]
    return [body], f


MATERIAL_SHAPES = {
    "wood": m_wood, "bone": m_bone, "stone": m_stone, "copper": m_copper, "tin": m_tin, "bronze": m_bronze,
    "iron": m_iron, "steel": m_steel, "silver": m_silver, "gold": m_gold, "platinum": m_platinum,
    "mithril": m_mithril, "truesilver": m_truesilver, "dark_iron": m_dark_iron, "thorium": m_thorium,
    "topaz": m_topaz, "amethyst": m_amethyst, "sapphire": m_sapphire, "emerald": m_emerald, "ruby": m_ruby,
    "diamond": m_diamond, "obsidian": m_obsidian, "arcanite": m_arcanite, "orichalcum": m_orichalcum,
    "elementium": m_elementium, "dragonite": m_dragonite,
}


# --- the 9 apex ranks: heraldic shapes (gold on the family colour, SPEC-08 §14.7) ------------------------------------

def a_challenger():
    shield = rounded([(-.82, -.62), (-.42, -.90), (0, -.70), (.42, -.90), (.82, -.62), (.70, .30), (0, .96), (-.70, .30)],
                     .08)
    f = [(rect(0, -1, 1, 1), "dark"), (stroke([(-.46, .26), (0, -.16), (.46, .26)], .20), "family"),
         (stroke([(-.46, -.14), (0, -.52), (.46, -.14)], .12), "family")]
    return [shield], f


def a_master():
    crown = [(-.94, -.52), (-.46, -.08), (0, -.86), (.46, -.08), (.94, -.52), (.76, .50), (-.76, .50)]
    base = rounded(rect(-.78, .54, .78, .82), .08)
    orbs = [ellipse(x, y, .15) for x, y in ((-.94, -.56), (0, -.90), (.94, -.56))]
    f = [(rect(0, -1.2, 1.2, 1.2), "dark"), (base, "family"), (ellipse(0, .16, .17), "family"),
         (ellipse(0, .13, .08), "hi")]
    return [crown, base] + orbs, f


def a_grandmaster():
    crown = [(-.96, -.20), (-.66, .02), (-.52, -.60), (-.24, -.14), (0, -.82), (.24, -.14), (.52, -.60), (.66, .02),
             (.96, -.20), (.78, .56), (-.78, .56)]
    base = rounded(rect(-.84, .58, .84, .92), .08)
    orbs = [ellipse(x, y, .12) for x, y in ((-.96, -.26), (-.52, -.66), (.52, -.66), (.96, -.26))]
    cross = [rect(-.07, -1.08, .07, -.74), rect(-.18, -1.0, .18, -.87)]
    f = [(rect(0, -1.2, 1.2, 1.2), "dark"), (base, "family"), ([(-.20, .30), (0, .02), (.20, .30), (0, .50)], "family")]
    f += [(ellipse(x, .75, .07), "hi") for x in (-.54, -.18, .18, .54)]
    return [crown, base] + orbs + cross, f


def wing(points):
    return [points, mirrored(points)]


def a_ascendant():
    right = [(.14, .50), (.40, -.30), (.98, -1.02), (.88, -.52), (1.02, -.50), (.80, -.14), (.92, -.06), (.60, .20),
             (.66, .34), (.14, .80)]
    spire = [(0, -.92), (.22, -.34), (.18, .72), (0, 1.0), (-.18, .72), (-.22, -.34)]
    f = [(rect(0, -1.2, 1.2, 1.2), "dark"), (spire, "family"), (stroke([(0, -.62), (0, .66)], .08), "hi")]
    return wing(right) + [spire], f


def a_aspect():
    right = [(.10, -.30), (.62, -.62), (1.08, -.54), (.86, -.30), (1.04, -.14), (.74, -.02), (.88, .20), (.52, .20),
             (.58, .42), (.10, .32)]
    gem = [(0, -.74), (.38, -.04), (0, .86), (-.38, -.04)]
    f = [(rect(0, -1.2, 1.2, 1.2), "dark"), (gem, "family"), ([(0, -.46), (.18, -.04), (0, .40), (-.18, -.04)], "hi")]
    return wing(right) + [gem], f


def a_keeper():
    bow = ellipse(0, -.42, .58)
    shaft = rect(-.17, 0, .17, .98)
    teeth = [rect(.10, .48, .56, .66), rect(.10, .76, .44, .96)]
    spikes = [star(4, .80, .28, -45, 0, -.42)]
    f = [(ellipse(0, -.42, .38), "family"), (ellipse(0, -.42, .18), "hi"), (rect(0, .12, 1, 1.2), "dark")]
    return [bow, shaft] + teeth + spikes, f


def a_titan():
    body = [(-.94, -.40), (-.94, -.90), (-.62, -.90), (-.62, -.68), (-.34, -.68), (-.34, -.90), (-.16, -.90),
            (-.16, -.68), (.16, -.68), (.16, -.90), (.34, -.90), (.34, -.68), (.62, -.68), (.62, -.90), (.94, -.90),
            (.94, -.40), (.76, -.24), (.76, .46), (.98, .70), (.98, .96), (-.98, .96), (-.98, .70), (-.76, .46),
            (-.76, -.24)]
    f = [(rect(0, -1.2, 1.2, 1.2), "dark"), (regular(6, .46, -90, 0, .10), "family"),
         (regular(6, .20, -90, 0, .10), "hi"), (stroke([(-.76, .60), (.76, .60)], .08), "deep")]
    return [body], f


def a_celestial():
    big = star(4, 1.10, .30, -90)
    small = star(4, .70, .26, -45)
    f = [([(0, 0), (0, -1.2), (1.2, -1.2), (1.2, 0)], "light"), (ellipse(0, 0, .36), "family"),
         (star(4, .34, .10, -90), "hi")]
    return [big, small], f


def a_legend():
    rays = star(16, .86, .58, -90)
    right = [(.40, -.10), (.92, -.62), (1.10, -.60), (.94, -.30), (1.12, -.18), (.90, .02), (1.02, .22), (.70, .24),
             (.74, .46), (.40, .38)]
    crown = [(-.46, -.46), (-.52, -1.02), (-.24, -.76), (0, -1.12), (.24, -.76), (.52, -1.02), (.46, -.46)]
    f = [(ellipse(0, .10, .50), "family"), (ellipse(0, .10, .40), "deep"), (star(8, .36, .15, -90, 0, .10), "cream"),
         (ellipse(0, .10, .11), "hi"), (crown, "gold")]
    return [rays, crown] + wing(right), f


APEX_SHAPES = {
    "challenger": a_challenger, "master": a_master, "grandmaster": a_grandmaster, "ascendant": a_ascendant,
    "aspect": a_aspect, "keeper": a_keeper, "titan": a_titan, "celestial": a_celestial, "legend": a_legend,
}


# --- the 8 category symbols and the Global one ------------------------------------------------------------------------

def sword(angle):
    parts = [[(-.10, -.74), (0, -1.02), (.10, -.74), (.10, .34), (-.10, .34)], rounded(rect(-.36, .32, .36, .50), .08),
             rect(-.075, .48, .075, .80), ellipse(0, .86, .14)]
    return [turn(p, angle) for p in parts]


def s_van():
    f = [(stroke(turn([(0, -.78), (0, .28)], a), .05), "dark") for a in (-43, 43)]
    f += [(turn(rect(-.36, .32, .36, .50), a), "gold") for a in (-43, 43)]
    f += [(turn(ellipse(0, .86, .14), a), "gold") for a in (-43, 43)]
    return sword(-43) + sword(43), f


def s_del():
    arch = ellipse(0, -.10, .78, .76, 72, 180, 360) + [(.78, .84), (-.78, .84)]
    key = [(-.22, -.98), (.22, -.98), (.13, -.58), (-.13, -.58)]
    door = ellipse(0, -.04, .42, .42, 72, 180, 360) + [(.42, .84), (-.42, .84)]
    f = [(door, "surface"), (key, "gold"), (stroke([(-.78, .30), (-.42, .30)], .06), "dark"),
         (stroke([(.42, .30), (.78, .30)], .06), "dark"), (stroke([(-.64, -.46), (-.34, -.22)], .06), "dark"),
         (stroke([(.64, -.46), (.34, -.22)], .06), "dark"), (rect(-.42, .66, .42, .84), "gold")]
    return [arch, key], f


def s_pat():
    ring = stroke(ellipse(0, 0, .64), .13, True)
    rose = star(4, 1.06, .26, -90)
    f = [([(0, -1.06), (.19, -.19), (0, 0)], "gold"), ([(0, 1.06), (-.19, .19), (0, 0)], "gold"),
         ([(1.06, 0), (.19, .19), (0, 0)], "dark"), ([(-1.06, 0), (-.19, -.19), (0, 0)], "dark"),
         (ellipse(0, 0, .13), "surface")]
    return [ring, rose], f


def s_adv():
    pole = rounded(rect(-.72, -.98, -.52, .98), .09)
    flag = [(-.54, -.86), (.92, -.70), (.52, -.32), (.92, .10), (-.54, .24)]
    knob = ellipse(-.62, -.96, .15)
    base = rounded(rect(-.92, .80, -.24, .98), .08)
    f = [(pole, "gold"), (base, "gold"), (stroke([(-.40, -.52), (.50, -.40)], .09), "dark"),
         (star(4, .26, .10, -90, -.05, -.30), "surface")]
    return [pole, flag, knob, base], f


def s_dip():
    left = stroke(ellipse(-.36, 0, .52), .24, True)
    right = stroke(ellipse(.36, 0, .52), .24, True)
    f = [(right, "gold"), (stroke(ellipse(-.36, 0, .52, .52, 72, -75, 5), .24), "cream")]
    return [left, right], f


def s_art():
    head = [(-.80, -.72), (-.52, -.94), (.46, -.94), (.46, -.30), (-.52, -.30), (-.80, -.52)]
    claw = [(.46, -.94), (.86, -.78), (.94, -.40), (.70, -.56), (.46, -.50)]
    handle = rounded(rect(-.16, -.34, .16, 1.06), .12)
    parts = [turn(p, 38) for p in (rounded(head, .08), claw, handle)]
    f = [(turn(handle, 38), "gold"), (turn(rect(-.16, .56, .16, .66), 38), "surface"),
         (stroke(turn([(-.56, -.72), (.30, -.72)], 38), .09), "dark")]
    return parts, f


def s_mer():
    post = rect(-.09, -.80, .09, .78)
    base = rounded([(-.52, .74), (.52, .74), (.66, .96), (-.66, .96)], .08)
    beam = rounded(rect(-.84, -.66, .84, -.48), .08)
    cap = ellipse(0, -.84, .17)
    strings = [stroke([(x, -.56), (x + d, .18)], .08) for x in (-.70, .70) for d in (-.28, .28)]
    pans = [ellipse(x, .18, .36, .30, 72, 0, 180) for x in (-.70, .70)]
    f = [(beam, "gold"), (cap, "gold"), (base, "gold")]
    f += [(stroke([(x - .30, .24), (x + .30, .24)], .07), "dark") for x in (-.70, .70)]
    return [post, base, beam, cap] + strings + pans, f


def s_ste():
    roof = [(-.98, -.40), (0, -.98), (.98, -.40)]
    lintel = rect(-.90, -.36, .90, -.18)
    columns = [rect(x - .13, -.20, x + .13, .66) for x in (-.60, 0, .60)]
    steps = [rect(-.88, .64, .88, .80), rect(-1.0, .78, 1.0, .98)]
    f = [(roof, "gold"), (ellipse(0, -.60, .12), "surface")]
    f += [(stroke([(x + .05, -.14), (x + .05, .60)], .055), "dark") for x in (-.60, 0, .60)]
    f += [(steps[1], "gold")]
    return [roof, lintel] + columns + steps, f


def s_global():
    globe = ellipse(0, .14, .82)
    crown = [(-.42, -.62), (-.50, -1.06), (-.22, -.86), (0, -1.14), (.22, -.86), (.50, -1.06), (.42, -.62)]
    f = [(stroke(ellipse(0, .14, .34, .80), .08, True), "dark"), (stroke([(0, -.66), (0, .94)], .08), "dark"),
         (stroke([(-.82, .14), (.82, .14)], .08), "dark"),
         (stroke(ellipse(0, -.46, .82, .30, 72, 25, 155), .08), "dark"),
         (stroke(ellipse(0, .74, .82, .30, 72, 205, 335), .08), "dark"), (crown, "gold")]
    return [globe, crown], f


SYMBOLS = {"van": s_van, "del": s_del, "pat": s_pat, "adv": s_adv, "dip": s_dip, "art": s_art, "mer": s_mer,
           "ste": s_ste, "global": s_global}

SYMBOL_TONES = {"cream": rgb(CREAM), "gold": rgb(GOLD), "dark": mix(rgb(CREAM), rgb(SURFACE), 0.45),
                "surface": rgb(SURFACE)}


# --- badges ------------------------------------------------------------------------------------------------------------

def top_of(canvas, mask):
    box = mask.getbbox()
    return box[1] / canvas.k if box else 0


def family_dot(img, colour, hc, scale):
    """The dot at the top right (ui-style §6): 14 across with a 2 px outline, 18 and 3 px in high contrast. Drawn on
    the finished picture and smoothed by plain averaging, so its core keeps exactly the family colour."""
    x, y = 53 * scale, 11 * scale
    outer, width = (9, 3) if hc else (7, 2)
    ss = 8
    for radius, fill in ((outer, rgb(OUTLINE)), (outer - width, rgb(colour))):
        r = radius * scale
        mask = Image.new("L", (img.width * ss, img.height * ss), 0)
        ImageDraw.Draw(mask).ellipse([(x - r) * ss, (y - r) * ss, (x + r) * ss - 1, (y + r) * ss - 1], fill=255)
        layer = Image.new("RGBA", img.size, fill + (0,))
        layer.putalpha(mask.resize(img.size, Image.BOX))
        img.alpha_composite(layer)


def pips(canvas, count, hc, scale):
    """1 to 4 pips, 6 across and 4 apart, centred on y = 58 (ui-style §6)."""
    total = count * 6 + (count - 1) * 4
    for i in range(count):
        x = (32 - total / 2 + 3 + i * 10) * scale
        if hc:
            canvas.disc(x, 58 * scale, 5 * scale, BLACK)
        else:
            canvas.disc(x, 58 * scale, 4 * scale, rgb(OUTLINE))
        canvas.disc(x, 58 * scale, 3 * scale, rgb(PIP))


def pixel_dot(img, colour, hc):
    """The family dot of a 16 px icon on whole pixels: a 3 x 3 core in a 1 px outline (5 x 5 core in high contrast)."""
    px = img.load()
    span = 7 if hc else 5
    x0 = 16 - span
    for y in range(span):
        for x in range(span):
            corner = x in (0, span - 1) and y in (0, span - 1)
            edge = x in (0, span - 1) or y in (0, span - 1)
            if corner:
                under = px[x0 + x, y]
                px[x0 + x, y] = mix(under[:3], rgb(OUTLINE), 0.6) + (max(under[3], 150),)
            elif edge:
                px[x0 + x, y] = rgb(OUTLINE) + (255,)
            else:
                px[x0 + x, y] = rgb(colour) + (255,)


def pixel_pips(img, count, hc):
    """1 to 4 pips of 2 x 2 pixels, 1 px apart, on the last two rows, framed by a dark line (ui-style §6)."""
    px = img.load()
    width = count * 3 - 1
    x0 = (16 - width) // 2
    dark = (BLACK if hc else rgb(OUTLINE)) + (255,)
    for x in range(x0 - 1, x0 + width + 1):
        for y in (13, 14, 15):
            px[x, y] = dark
    for i in range(count):
        for dx in (0, 1):
            for y in (14, 15):
                px[x0 + i * 3 + dx, y] = rgb(PIP) + (255,)


def subject(canvas, body, details, t, hc, small, division=0, apex_family=None, scale=1.0, disc=True):
    """The subject of a badge in the square 8..56 of a 64 design: shadow, rim, inlay, crest, glint. `division` is
    0 = IV .. 3 = I; an apex (`apex_family`) has a backing in its family colour instead of divisions."""
    cx, cy, r = 32, 32.5, 20.0
    k = scale

    def place():
        canvas.place(cx * k, cy * k, r * k)

    place()
    rim = 0.0
    if apex_family:
        rim = 3.2
    elif division >= 1:
        rim = 2.8
    edge = 1.7 if not small else 2.4
    silhouette = canvas.mask(body)
    outer = canvas.mask(body, grow=rim * k)
    if hc:
        if disc:
            canvas.disc(32 * k, 32 * k, 31.5 * k, BLACK, 217)
        canvas.paint(canvas.mask(body, grow=(rim + (2.2 if not small else 3.0)) * k), WHITE)
    else:
        if not small:
            shadow = canvas.empty()
            box = outer.getbbox()
            bottom = box[3] / canvas.k / k
            ImageDraw.Draw(shadow).ellipse([12 * k * canvas.k, (bottom - 4) * k * canvas.k, 52 * k * canvas.k,
                                            (bottom + 5) * k * canvas.k], fill=140)
            shadow = shadow.filter(ImageFilter.GaussianBlur(2.2 * k * canvas.k))
            canvas.paint(shadow, BLACK)
        canvas.paint(canvas.mask(body, grow=(rim + edge) * k), t["edge"])
    if rim:
        if apex_family:
            canvas.paint(outer, mix(rgb(apex_family), BLACK, 0.06))
        else:
            canvas.paint(outer, t["hi"] if luminance(t["base"]) < 0.5 else t["gold"] if division >= 2 else t["deep"])
        canvas.paint(canvas.mask(body, grow=1.0 * k), t["edge"])
    canvas.gradient(silhouette, mix(t["base"], t["light"], 0.55), mix(t["base"], t["dark"], 0.65), (cy - r) * k,
                    (cy + r) * k)
    for item, tone in details:
        canvas.paint(intersect(canvas.mask([item]), silhouette), t[tone])
    if not apex_family and division >= 2:
        # II: an inlaid groove inside the edge and a cut stone in the middle (the groove is too fine for 16 px)
        if not small:
            groove = ImageChops.subtract(inset(canvas, silhouette, 3.0 * k), inset(canvas, silhouette, 4.4 * k))
            canvas.paint(groove, t["hi"] if luminance(t["base"]) < 0.6 else t["deep"], 225)
        canvas.place(cx * k, (cy + 3) * k, k)
        stone = [(0, -6.6), (5.2, 0), (0, 6.6), (-5.2, 0)]
        canvas.paint(canvas.mask([stone], grow=1.3 * k), t["outline"])
        canvas.paint(canvas.mask([stone]), t["gold"])
        canvas.paint(canvas.mask([[(0, -4.4), (3.2, 0), (0, 0)]]), t["hi"])
        canvas.paint(canvas.mask([[(0, 4.4), (-3.2, 0), (0, 0)]]), mix(t["gold"], BLACK, 0.35))
    if not apex_family and division >= 3:
        top = top_of(canvas, outer) / k
        bottom = min(max(top + 4.5, 13.0), 18.0)
        canvas.place(32 * k, bottom * k, k)
        shape = [(-10, 0), (-11.5, -8.5), (-5, -5), (0, -11.5), (5, -5), (11.5, -8.5), (10, 0)]
        canvas.paint(canvas.mask([shape], grow=2.0 * k), WHITE if hc else t["outline"])
        canvas.paint(canvas.mask([shape], grow=0.5 * k), t["gold"])
        canvas.paint(canvas.mask([[(0, -8), (3, -4), (0, -1), (-3, -4)]]), t["hi"])
        canvas.place(18 * k, 21 * k, k)
        glint = star(4, 8.0, 1.7, -90)
        canvas.paint(canvas.mask([glint], grow=0.7 * k), t["outline"])
        canvas.paint(canvas.mask([glint]), WHITE)
    place()


def inset(canvas, mask, amount):
    """`mask` shrunk by `amount` design units (a blur and a high threshold: smooth for any shape)."""
    radius = amount * canvas.k / 1.5
    soft = mask.filter(ImageFilter.GaussianBlur(radius))
    return soft.point(lambda v: 255 if v >= 237 else 0)


def badge(rank_id, family, colour, division, size, hc):
    """One material badge (division 0 = IV)."""
    small = size == SMALL
    canvas = Canvas(size, ICON, 16 if small else 8)
    body, details = MATERIAL_SHAPES[rank_id]()
    t = tones(colour)
    subject(canvas, body, details, t, hc, small, division=division)
    if not small:
        pips(canvas, division + 1, hc, 1.0)
    img = canvas.done()
    if small:
        pixel_dot(img, FAMILY_COLOURS[family], hc)
        pixel_pips(img, division + 1, hc)
    else:
        family_dot(img, FAMILY_COLOURS[family], hc, 1.0)
    return img


def apex_tones(rank_id):
    colour = "#F3E7C4" if rank_id == "legend" else GOLD
    t = tones(colour)
    t["family"] = rgb(FAMILY_COLOURS["ascension"])
    if rank_id == "legend":
        t["light"], t["base"], t["dark"] = (255, 250, 236), (243, 231, 196), (214, 192, 142)
    t["edge"] = mix(rgb(GOLD), BLACK, 0.68)
    return t


def aura(canvas, hc):
    """Legend's iridescent aura: four coloured lobes blurred into one ring."""
    k = canvas.k
    layer = Image.new("RGBA", (canvas.px, canvas.px), (0, 0, 0, 0))
    centre, outer = canvas.px / 2, 31.0 * 2 * k
    d = ImageDraw.Draw(layer)
    for i in range(16):
        colour = rgb(LEGEND_COLOURS[(i // 2) % 4])
        start = i * 22.5 - 100
        d.pieslice([centre - outer, centre - outer, centre + outer, centre + outer], start, start + 23.5,
                   fill=colour + (255,))
    ring = canvas.empty()
    dr = ImageDraw.Draw(ring)
    dr.ellipse([centre - outer * .97, centre - outer * .97, centre + outer * .97, centre + outer * .97], fill=235)
    dr.ellipse([centre - outer * .70, centre - outer * .70, centre + outer * .70, centre + outer * .70], fill=60)
    ring = ring.filter(ImageFilter.GaussianBlur(2.6 * k))
    if hc:
        ring = ring.point(lambda v: v // 2)
    # the lobes melt into each other: blur the colours alone, over a ground of one of them so no black bleeds in
    ground = Image.new("RGBA", layer.size, rgb(LEGEND_COLOURS[0]) + (255,))
    layer = Image.alpha_composite(ground, layer).filter(ImageFilter.GaussianBlur(4.5 * k))
    layer.putalpha(ring)
    canvas.img = Image.alpha_composite(canvas.img, layer)


def apex_badge(rank_id, size, hc):
    small = size == SMALL
    legend = rank_id == "legend"
    design = LEGEND_ICON if legend and not small else ICON
    canvas = Canvas(size, design, 16 if small else 8 if design == ICON else 6)
    scale = design / ICON
    body, details = APEX_SHAPES[rank_id]()
    t = apex_tones(rank_id)
    iridescent = legend and not small
    if iridescent:
        if hc:
            canvas.disc(32 * scale, 32 * scale, 31.5 * scale, BLACK, 217)
        aura(canvas, hc)
    subject(canvas, body, details, t, hc, small, apex_family=FAMILY_COLOURS["ascension"], scale=scale,
            disc=not iridescent)
    img = canvas.done()
    if small:
        pixel_dot(img, FAMILY_COLOURS["ascension"], hc)
    else:
        family_dot(img, FAMILY_COLOURS["ascension"], hc, scale)
    return img


def seal(rank_id, hc):
    """The "Ex-<apex>" seal: a muted wax seal with the shape of the apex; the lobes of its edge differ per rank."""
    canvas = Canvas(SEAL, SEAL, 10)
    body, _ = APEX_SHAPES[rank_id]()
    index = APEX.index(rank_id)
    lobes = 8 + index
    canvas.place(16, 16, 1)
    edge = star(lobes, 15.0, 12.9, -90)
    muted = mix(rgb(GOLD), rgb(DEMOTE), 0.55)
    if hc:
        canvas.paint(canvas.mask([edge], grow=0.9), WHITE)
        canvas.paint(canvas.mask([edge], grow=-0.6), BLACK)
    else:
        canvas.paint(canvas.mask([edge], grow=0.9), rgb(OUTLINE))
        canvas.paint(canvas.mask([edge]), muted)
        canvas.paint(canvas.mask([ellipse(0, 0, 11.4)]), mix(muted, BLACK, 0.62))
    canvas.place(16, 16.2, 8.6)
    canvas.paint(canvas.mask(body, grow=0.7), BLACK if hc else rgb(OUTLINE))
    canvas.paint(canvas.mask(body), WHITE if hc else mix(rgb(CREAM), muted, 0.18))
    return canvas.done()


def symbol_shapes(canvas, cat, grow_edge, hc):
    body, details = SYMBOLS[cat]()
    if hc:
        canvas.paint(canvas.mask(body, grow=grow_edge * 1.9), BLACK)
        canvas.paint(canvas.mask(body, grow=grow_edge), WHITE)
    else:
        canvas.paint(canvas.mask(body, grow=grow_edge), rgb(OUTLINE))
    silhouette = canvas.mask(body)
    cream = rgb(CREAM)
    canvas.gradient(silhouette, WHITE if hc else mix(cream, WHITE, .5), mix(cream, rgb(DEMOTE), 0.0 if hc else 0.28),
                    canvas.cy - canvas.r, canvas.cy + canvas.r)
    for item, tone in details:
        canvas.paint(intersect(canvas.mask([item]), silhouette), SYMBOL_TONES[tone])


def emblem_icon(cat, size, hc):
    small = size == SMALL
    canvas = Canvas(size, ICON, 16 if small else 8)
    if hc:
        canvas.disc(32, 32, 31.5, BLACK, 217)
    canvas.place(32, 33, 23.0 if hc else 25.0)
    symbol_shapes(canvas, cat, 2.4 if not small else 2.8, hc)
    return canvas.done()


# --- celebration layers (256 x 256; ui-style §7.1) ---------------------------------------------------------------------

RING_R = 118.0   # the outer radius of the family ring in the 256 design


def annulus(canvas, outer, inner, grow=0.0):
    m = canvas.mask([outer], grow=grow)
    return ImageChops.subtract(m, inset_polygon(canvas, inner, grow))


def inset_polygon(canvas, points, grow):
    m = canvas.mask([points])
    if grow <= 0:
        return m
    d = ImageDraw.Draw(m)
    pts = [canvas.at(p) for p in points]
    for a, b in zip(pts, pts[1:] + pts[:1]):
        d.line([a, b], fill=0, width=max(1, int(round(2 * grow * canvas.k))))
    for x, y in pts:
        r = grow * canvas.k
        d.ellipse([x - r, y - r, x + r, y + r], fill=0)
    return m


def ring_layer(family):
    """The ring of a family in white and greys: UI tints it with the family token (SetVertexColor), so the dark outline
    stays dark. Each family has its own ornament."""
    canvas = Canvas(LAYER, LAYER, 4)
    canvas.place(128, 128, 1)
    outline, white, mid, low = rgb(OUTLINE), WHITE, (208, 208, 208), (160, 160, 160)
    R = RING_R
    outer = ellipse(0, 0, R, R, 180)
    inner = ellipse(0, 0, R - 13, R - 13, 180)
    extra = []
    if family == "crystal":
        outer, inner = regular(16, R + 2, -90), regular(16, R - 14, -90)
    elif family == "myth":
        extra = [turn([(-9, -R + 6), (0, -R - 9.5), (9, -R + 6)], 30 * i) for i in range(12)]
    elif family == "ascension":
        extra = [turn([(-5, -R + 6), (0, -R - 9.5 + (4 if i % 2 else 0)), (5, -R + 6)], 15 * i) for i in range(24)]
    for shape in extra:
        canvas.paint(canvas.mask([shape], grow=2.2), outline)
        canvas.paint(canvas.mask([shape]), mid)
    canvas.paint(annulus(canvas, outer, inner, 0.0), white)
    ring_mask = annulus(canvas, outer, inner)
    # shading: the lower half a step darker
    half = canvas.mask([rect(-130, 10, 130, 130)])
    canvas.paint(intersect(ring_mask, half), mid)
    canvas.paint(canvas.mask([stroke(outer, 3.0, True)]), outline)
    canvas.paint(canvas.mask([stroke(inner, 3.0, True)]), outline)
    if family == "forge":
        for x, y in regular(8, R - 6.5, -67.5):
            canvas.paint(canvas.mask([ellipse(x, y, 7.4)]), outline)
            canvas.paint(canvas.mask([ellipse(x, y, 5.0)]), low)
            canvas.paint(canvas.mask([ellipse(x - 1.4, y - 1.4, 2.0)]), white)
    elif family == "noble":
        canvas.paint(canvas.mask([stroke(ellipse(0, 0, R - 6.5, R - 6.5, 180), 2.0, True)]), low)
        for x, y in regular(24, R - 6.5, -90):
            canvas.paint(canvas.mask([ellipse(x, y, 4.0)]), outline)
            canvas.paint(canvas.mask([ellipse(x, y, 2.4)]), white)
    elif family == "crystal":
        for i, (a, b) in enumerate(zip(outer, inner)):
            canvas.paint(canvas.mask([stroke([a, b], 2.2)]), outline)
            if i % 2 == 0:
                quad = [a, outer[(i + 1) % 16], inner[(i + 1) % 16], b]
                canvas.paint(intersect(canvas.mask([scaled(quad, .985)]), ring_mask), low, 190)
    elif family == "myth":
        for i in range(24):
            tick = turn([(-4, -R + 10), (0, -R + 3), (4, -R + 10), (0, -R + 8)], 15 * i + 7.5)
            canvas.paint(canvas.mask([tick]), outline)
    else:
        canvas.paint(canvas.mask([stroke(ellipse(0, 0, R - 6.5, R - 6.5, 180), 2.4, True)]), outline)
        for x, y in regular(12, R - 6.5, -90):
            canvas.paint(canvas.mask([star(4, 8.0, 2.6, -90, x, y)], grow=1.2), outline)
            canvas.paint(canvas.mask([star(4, 8.0, 2.6, -90, x, y)]), white)
    return canvas.done()


def family_frame(family, tier=0):
    """The base outline of a material frame, unit coordinates (the shapes of the prototype of M3.1)."""
    if family == "forge":
        return rounded(regular(6, 1.0, -90), .10)
    if family == "noble":
        return rounded([(-.80, -.66), (-.40, -.90), (.40, -.90), (.80, -.66), (.78, .22), (0, 1.0), (-.78, .22)], .10)
    if family == "crystal":
        return rounded([(-.97, -.26), (-.50, -.86), (.50, -.86), (.97, -.26), (0, 1.0)], .06)
    if family == "myth":
        return rounded(star(8, 1.02, .80, -90), .05)
    return star(8 + tier, 1.0, .80, -90)


# The ornaments of each material frame: with the shape of the family, every frame has a silhouette of its own, and two
# ranks of a family with a similar colour differ in more than one ornament.
FRAME_ORNAMENTS = {
    "wood": (), "bone": ("studs",), "stone": ("top",), "copper": ("sides",), "tin": ("studs", "bottom"),
    "bronze": ("studs", "sides", "bottom"), "iron": ("top", "sides"), "steel": ("top", "sides", "bottom"),
    "silver": (), "gold": ("studs", "bottom"), "platinum": ("top", "sides"), "mithril": ("sides", "bottom"),
    "truesilver": ("top", "studs"), "dark_iron": ("studs", "sides", "bottom"), "thorium": ("top", "sides", "bottom"),
    "topaz": (), "amethyst": ("studs", "bottom"), "sapphire": ("top",), "emerald": ("sides",),
    "ruby": ("top", "studs"), "diamond": ("studs", "sides", "bottom"), "obsidian": ("top", "sides", "bottom"),
    "arcanite": (), "orichalcum": ("studs", "bottom"), "elementium": ("top",), "dragonite": ("top", "sides"),
}


def ornament_shapes(name):
    if name == "studs":
        return [[(x, y - .15), (x + .13, y), (x, y + .15), (x - .13, y)]
                for x, y in ((-.82, -.62), (.82, -.62), (-.82, .58), (.82, .58))]
    if name == "top":
        return [[(-.40, -.78), (-.44, -1.20), (-.20, -1.02), (0, -1.28), (.20, -1.02), (.44, -1.20), (.40, -.78)]]
    if name == "sides":
        wing_r = [(.74, -.34), (1.24, -.52), (1.10, -.20), (1.28, -.02), (1.08, .14), (1.20, .36), (.74, .26)]
        return [wing_r, mirrored(wing_r)]
    return [[(-.46, .66), (.46, .66), (.30, 1.02), (0, 1.36), (-.30, 1.02)]]


def frame_material(canvas, rank_id, family, colour):
    t = tones(colour)
    radius = 78.0
    base = family_frame(family)
    canvas.place(128, 128, radius)
    for name in FRAME_ORNAMENTS[rank_id]:
        shapes = ornament_shapes(name)
        canvas.paint(canvas.mask(shapes, grow=3.4), t["edge"])
        mask = canvas.mask(shapes)
        canvas.gradient(mask, t["hi"], t["dark"], 128 - radius * 1.25, 128 + radius * 1.25)
    canvas.paint(canvas.mask([base], grow=4.2), t["edge"])
    outer = canvas.mask([base])
    canvas.gradient(outer, mix(t["base"], WHITE, .35), mix(t["base"], BLACK, .38), 128 - radius, 128 + radius)
    bevel = scaled(base, .80)
    canvas.paint(canvas.mask([bevel], grow=2.2), t["deep"])
    canvas.gradient(canvas.mask([bevel]), mix(t["base"], BLACK, .30), mix(t["base"], WHITE, .14), 128 - radius * .8,
                    128 + radius * .8)
    texture_lines(canvas, canvas.mask([scaled(base, .76)]), rank_id, t)
    for a in base[:: max(1, len(base) // 8)]:
        canvas.paint(intersect(canvas.mask([stroke([scaled([a], .82)[0], scaled([a], .98)[0]], .03)]), outer), t["hi"])


def texture_lines(canvas, clip, rank_id, t):
    """The mark of the material inside the frame: the facets of its small badge, large and faint."""
    body, details = MATERIAL_SHAPES[rank_id]()
    marks = canvas.empty()
    for item, tone in details:
        if tone in ("deep", "hi"):
            moved = move_item(item, lambda pts: scaled(pts, .74))
            marks = ImageChops.lighter(marks, canvas.mask([moved]))
    shape = canvas.mask([move_item(item, lambda pts: scaled(pts, .74)) for item in body])
    outline = ImageChops.subtract(shape, inset(canvas, shape, 3.0))
    canvas.paint(intersect(ImageChops.lighter(intersect(marks, shape), outline), clip), t["light"], 120)


def frame_apex(canvas, rank_id):
    tier = APEX.index(rank_id)
    t = apex_tones(rank_id)
    family = rgb(FAMILY_COLOURS["ascension"])
    radius = 86.0
    base = family_frame("ascension", tier)
    canvas.place(128, 128, radius)
    if rank_id == "legend":
        for i, colour in enumerate(LEGEND_COLOURS * 2):
            petal = turn([(-.28, -.80), (0, -1.34), (.28, -.80)], 45 * i)
            canvas.paint(canvas.mask([petal], grow=2.6), t["edge"])
            canvas.paint(canvas.mask([petal]), rgb(colour))
    canvas.paint(canvas.mask([base], grow=4.2), t["edge"])
    outer = canvas.mask([base])
    canvas.gradient(outer, t["hi"], mix(rgb(GOLD), BLACK, .36), 128 - radius, 128 + radius)
    canvas.paint(canvas.mask([ellipse(0, 0, .70)], grow=3.0), t["edge"])
    canvas.gradient(canvas.mask([ellipse(0, 0, .70)]), mix(family, BLACK, .52), mix(family, BLACK, .08),
                    128 - radius * .7, 128 + radius * .7)
    canvas.paint(canvas.mask([stroke(ellipse(0, 0, .62), .035, True)]), rgb(GOLD))
    # the mark of the rank on the top of the frame
    body, details = APEX_SHAPES[rank_id]()
    canvas.place(128, 128 - radius * .99, 29.0)
    canvas.paint(canvas.mask(body, grow=3.6), t["edge"])
    silhouette = canvas.mask(body)
    canvas.gradient(silhouette, t["hi"], t["base"], canvas.cy - 29, canvas.cy + 29)
    for item, tone in details:
        canvas.paint(intersect(canvas.mask([item]), silhouette), t[tone])


def frame_layer(rank_id):
    canvas = Canvas(LAYER, LAYER, 4)
    if rank_id in APEX:
        frame_apex(canvas, rank_id)
    else:
        _, family, colour = next(m for m in MATERIALS if m[0] == rank_id)
        frame_material(canvas, rank_id, family, colour)
    return canvas.done()


def symbol_layer(cat):
    canvas = Canvas(LAYER, LAYER, 4)
    canvas.place(128, 128, 48.0)
    body, _ = SYMBOLS[cat]()
    shadow = canvas.mask(body, grow=5.0).filter(ImageFilter.GaussianBlur(5 * canvas.k))
    shifted = Image.new("L", shadow.size, 0)
    shifted.paste(shadow, (0, int(5 * canvas.k)))
    canvas.paint(shifted, BLACK, 150)
    symbol_shapes(canvas, cat, 4.4, False)
    return canvas.done()


def numeral_strokes(value):
    """The Roman numeral as shapes: bars with serifs for I, two slanted bars for V."""
    def i_bar(x):
        return [rect(x - 3.2, -14, x + 3.2, 14), rect(x - 6.2, -14, x + 6.2, -9.5), rect(x - 6.2, 9.5, x + 6.2, 14)]

    def v_mark(x):
        return [[(x - 12.5, -14), (x - 5.0, -14), (x + 3.0, 14), (x - 3.0, 14)],
                [(x + 5.5, -14), (x + 11.5, -14), (x + 3.0, 14), (x - 1.0, 6)],
                rect(x - 15, -14, x - 2.5, -9.5), rect(x + 3.0, -14, x + 14, -9.5)]

    if value == 4:
        return i_bar(-17) + v_mark(8)
    xs = {1: (0,), 2: (-8.5, 8.5), 3: (-16, 0, 16)}[value]
    return [shape for x in xs for shape in i_bar(x)]


def numeral_layer(value):
    canvas = Canvas(LAYER, LAYER, 4)
    canvas.place(128, 212, 1)
    plate = rounded(rect(-36, -23, 36, 23), 14)
    canvas.paint(canvas.mask([plate], grow=4.6), rgb(OUTLINE))
    canvas.paint(canvas.mask([plate], grow=2.6), rgb(GOLD))
    canvas.paint(canvas.mask([plate]), rgb(SURFACE))
    shapes = numeral_strokes(value)
    canvas.paint(canvas.mask(shapes, grow=1.6), rgb(OUTLINE))
    canvas.paint(canvas.mask(shapes), rgb(CREAM))
    return canvas.done()


# --- writing -----------------------------------------------------------------------------------------------------------

def write_png(img, path):
    """An 8 bit RGBA PNG with the "Up" filter on every row: small for flat shapes and quick for the checker to read."""
    width, height = img.size
    raw = img.tobytes()
    stride = width * 4
    rows, previous = bytearray(), bytes(stride)
    for y in range(height):
        row = raw[y * stride:(y + 1) * stride]
        rows.append(2)
        rows += bytes((a - b) & 255 for a, b in zip(row, previous))
        previous = row

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))


def save(img, root, rel):
    path = os.path.join(root, *rel.split("/"))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if path.endswith(".png"):
        write_png(img, path)
    else:
        img.save(path, compression=None)   # uncompressed 32-bit, as tools/make_media.py writes


def pictures():
    """(relative path, picture) of every file."""
    for rank, family, colour in MATERIALS:
        for index, division in enumerate(DIVISIONS):
            for name, size, hc in icon_files(f"rank_{rank}_{division}", ICON):
                yield f"{BADGES}/{name}", badge(rank, family, colour, index, size, hc)
    for rank in APEX:
        for name, size, hc in icon_files(f"apex_{rank}", LEGEND_ICON if rank == "legend" else ICON):
            yield f"{BADGES}/{name}", apex_badge(rank, size, hc)
        for suffix, hc in (("", False), ("_hc", True)):
            yield f"{BADGES}/seal_{rank}{suffix}.tga", seal(rank, hc)
    for cat in CATEGORIES:
        for name, size, hc in icon_files(f"cat_{cat}", ICON):
            yield f"{BADGES}/{name}", emblem_icon(cat, size, hc)
    for rank in [m[0] for m in MATERIALS] + APEX:
        yield f"{EMBLEM}/frame_{rank}{LAYER_EXT}", frame_layer(rank)
    for cat in CATEGORIES:
        yield f"{EMBLEM}/symbol_{cat}{LAYER_EXT}", symbol_layer(cat)
    for family in FAMILIES:
        yield f"{EMBLEM}/ring_{family}{LAYER_EXT}", ring_layer(family)
    for value in NUMERALS:
        yield f"{EMBLEM}/numeral_{value}{LAYER_EXT}", numeral_layer(value)


def generate(root):
    written = []
    for rel, img in pictures():
        save(img, root, rel)
        written.append(rel)
    names = expected()
    assert sorted(written) == sorted(names), "the pictures and expected() differ"
    for folder in (BADGES, EMBLEM):   # a file this tool no longer makes goes away
        full = os.path.join(root, folder)
        for name in os.listdir(full):
            if f"{folder}/{name}" not in names:
                os.remove(os.path.join(full, name))
    return written


def check():
    """Renders everything again and compares it byte for byte with the committed files."""
    problems = 0
    with tempfile.TemporaryDirectory() as tmp:
        for rel in generate(tmp):
            parts = rel.split("/")
            with open(os.path.join(tmp, *parts), "rb") as f:
                new = f.read()
            target = os.path.join(MEDIA, *parts)
            old = None
            if os.path.isfile(target):
                with open(target, "rb") as f:
                    old = f.read()
            if old != new:
                problems += 1
                print(f"differs: Media/{rel}")
    print(f"{len(expected())} files checked, {problems} differ.")
    return 1 if problems else 0


def contact_sheet(path):
    """Every picture on one sheet, over a dark and a light background, to look at them (not part of the addon)."""
    def load(rel):
        return Image.open(os.path.join(MEDIA, *rel.split("/"))).convert("RGBA")

    rows = []
    for rank, _, _ in MATERIALS:
        rows.append([f"{BADGES}/rank_{rank}_{d}.tga" for d in DIVISIONS]
                    + [f"{BADGES}/rank_{rank}_{d}_hc.tga" for d in DIVISIONS]
                    + [f"{BADGES}/rank_{rank}_{d}_16.tga" for d in DIVISIONS])
    sheet = Image.new("RGBA", (13 * 2 * 4 * 74 // 4, 13 * 74), (16, 34, 38, 255))
    half = sheet.width // 2
    for i, row in enumerate(rows):
        x0, y = (i // 13) * half, (i % 13) * 74
        for j, rel in enumerate(row):
            img = load(rel)
            x = x0 + 8 + j * 72 if j < 8 else x0 + 8 + 8 * 72 + (j - 8) * 30
            sheet.alpha_composite(img, (x, y + 5 if img.width == 64 else y + 28))
    other = ([f"{BADGES}/apex_{a}.tga" for a in APEX] + [f"{BADGES}/apex_{a}_hc.tga" for a in APEX]
             + [f"{BADGES}/cat_{c}.tga" for c in CATEGORIES] + [f"{BADGES}/cat_{c}_hc.tga" for c in CATEGORIES]
             + [f"{BADGES}/seal_{a}.tga" for a in APEX] + [f"{BADGES}/apex_{a}_16.tga" for a in APEX]
             + [f"{BADGES}/cat_{c}_16.tga" for c in CATEGORIES])
    layers = [rel for rel in expected() if rel.startswith(EMBLEM)]
    extra = Image.new("RGBA", (9 * 140, 3 * 140 * 2 + ((len(layers) + 8) // 9) * 140), (16, 34, 38, 255))
    y = 0
    for n in range(0, len(other), 9):
        for j, rel in enumerate(other[n:n + 9]):
            img = load(rel)
            extra.alpha_composite(img, (j * 140 + (140 - img.width) // 2, y + 4))
        y += 134 if any("legend" in rel for rel in other[n:n + 9]) else 76
    for n, rel in enumerate(layers):
        extra.alpha_composite(load(rel).resize((136, 136), Image.LANCZOS), ((n % 9) * 140, y + (n // 9) * 140))
    full = Image.new("RGBA", (max(sheet.width, extra.width), sheet.height + extra.height), (16, 34, 38, 255))
    full.alpha_composite(sheet, (0, 0))
    full.alpha_composite(extra, (0, sheet.height))
    full.save(path)
    print(path)
    return 0


def main(argv):
    if Image is None:
        print("Pillow is needed to draw: python -m pip install Pillow")
        return 2
    if argv[:1] == ["--check"]:
        return check()
    if argv[:1] == ["--sheet"]:
        return contact_sheet(argv[1])
    written = generate(MEDIA)
    sizes = {BADGES: 0, EMBLEM: 0}
    for rel in written:
        sizes[rel.split("/")[0]] += os.path.getsize(os.path.join(MEDIA, *rel.split("/")))
    for folder, total in sizes.items():
        print(f"Media/{folder}: {sum(r.startswith(folder) for r in written)} files, {total} bytes")
    print(f"total {sum(sizes.values())} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
