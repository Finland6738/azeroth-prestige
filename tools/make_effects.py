"""Draws the effect textures of the celebrations in AzerothPrestige/Media/Effects/ (M3.9, docs/specs/ui-style.md
sections 7.1 and 7.3, SPEC-09 section 15.4).

Everything is original and drawn here from simple vector shapes (polygons, circles, gradients) with Pillow: no picture,
icon set or font from outside is read, and nothing comes from another game. New in Azeroth Prestige. The files are
reserved artwork like the emblem layers (D-51, LICENSING.md); this tool is GPL.

  Media/Effects/rays.png        256x256   16 rays from the centre, white, fading outwards (layer 3, tinted cel-gold)
  Media/Effects/wing.png        256x256   the right wing of an apex, white and greys (layer 8; the left one is the same
                                          texture mirrored with SetTexCoord)
  Media/Effects/crown.png       256x128   the crown of an apex, white and greys (layer 8)
  Media/Effects/sheen.png       128x256   a soft diagonal band of light (layer 10, ADD)
  Media/Effects/shock.png       256x256   a thin soft ring, the shock wave (layer 12)
  Media/Effects/aura.png        256x256   a thick soft ring, Legend's iridescent aura (tinted cel-legend-1..4)
  Media/Effects/rune.png        32x32     one rune of the noble rite (tinted cel-rune)
  Media/Effects/vignette.png    256x256   the dark edges of the apex cinematic (layer 1, tinted cel-scrim)
  Media/Effects/hammer.png      128x128   the hammer of the forge rite, raised: the handle goes up from the pivot at the
                                          middle of the bottom edge to the head
  Media/Effects/stream.png      32x256    the molten stream of the noble rite, gold to white
  Media/Effects/shard.png       64x128    a crystal shard of the crystal rite, pointing up
  Media/Effects/flame.png       256x256   the flame of the myth rite: a flipbook of 4 x 4 frames of 64 x 64
  Media/Effects/p_<kind>.png    64x64     the particles spark, ember, shard, star, dust and steam: a flipbook of 4 x 4
                                          frames of 16 x 16, white (the game tints them), from birth to death

The output depends only on this file and the Pillow version: no randomness, no time stamp (--check proves it). The
format is the one of the emblem layers (make_badges.LAYER_EXT): if the client does not load PNG files, both change.

Usage: python -X utf8 tools/make_effects.py            rewrite the files (needs Pillow)
       python -X utf8 tools/make_effects.py --check    render to a temporary folder and compare with the files
The names and sizes are mirrored in AzerothPrestige/Celebrations/Fx.lua (Fx.TEXTURES); tools/check_addon.py compares
the folder with expected() without Pillow.
"""
import math
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_badges   # noqa: E402 (the path first, for python -I): write_png, LAYER_EXT and the colours

try:   # only drawing needs Pillow: tools/check_addon.py imports expected() without it
    from PIL import Image, ImageDraw, ImageFilter
except ImportError:
    Image = ImageDraw = ImageFilter = None

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(ROOT, "AzerothPrestige", "Media")
FOLDER = "Effects"
EXT = make_badges.LAYER_EXT
SS = 4                                   # supersampling
PARTICLES = ("spark", "ember", "shard", "star", "dust", "steam")
FLIP = 4                                 # every flipbook is 4 x 4 frames

SIZES = {
    "rays": (256, 256), "wing": (256, 256), "crown": (256, 128), "sheen": (128, 256), "shock": (256, 256),
    "aura": (256, 256), "vignette": (256, 256), "rune": (32, 32), "hammer": (128, 128), "stream": (32, 256), "shard": (64, 128),
    "flame": (256, 256),
}
for _kind in PARTICLES:
    SIZES["p_" + _kind] = (64, 64)


def expected():
    """{relative path under Media/: (width, height)} of every file this tool writes."""
    return {f"{FOLDER}/{name}{EXT}": size for name, size in SIZES.items()}


# --- helpers -----------------------------------------------------------------------------------------------------------

def rgb(colour):
    return make_badges.rgb(colour)


def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


class Pic:
    """A picture of w x h pixels drawn SS times larger; coordinates in pixels of the final picture."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))

    def mask(self):
        return Image.new("L", self.img.size, 0)

    def poly(self, points, colour, alpha=255):
        m = self.mask()
        ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in points], fill=alpha)
        self.paint(m, colour)

    def ellipse(self, cx, cy, rx, ry, colour, alpha=255):
        m = self.mask()
        ImageDraw.Draw(m).ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], fill=alpha)
        self.paint(m, colour)

    def paint(self, mask, colour):
        layer = Image.new("RGBA", self.img.size, tuple(rgb(colour) if isinstance(colour, str) else colour) + (0,))
        layer.putalpha(mask)
        self.img = Image.alpha_composite(self.img, layer)

    def blur(self, radius):
        self.img = self.img.filter(ImageFilter.GaussianBlur(radius * SS))

    def done(self):
        return self.img.resize((self.w, self.h), Image.LANCZOS)


def radial(w, h, fn):
    """A white picture whose alpha is fn(distance from the centre / half the width, angle) in 0..1, computed per pixel."""
    img = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    alpha = Image.new("L", (w, h), 0)
    px = alpha.load()
    cx, cy, half = (w - 1) / 2, (h - 1) / 2, w / 2
    for y in range(h):
        for x in range(w):
            dx, dy = x - cx, y - cy
            v = fn(math.hypot(dx, dy) / half, math.atan2(dy, dx))
            px[x, y] = max(0, min(255, int(round(v * 255))))
    img.putalpha(alpha)
    return img


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# --- the pictures ----------------------------------------------------------------------------------------------------

def rays():
    def fn(d, a):
        if d > 1:
            return 0.0
        wave = math.cos(a * 16)                         # 16 rays
        ray = smooth((wave - 0.15) / 0.6)
        return ray * (1 - smooth(d)) * smooth(d / 0.12) * 0.95
    return radial(256, 256, fn)


def ring(width, soft, radius=0.88):
    def fn(d, _):
        return max(0.0, 1 - abs(d - radius) / width) ** soft
    return fn


def shock():
    return radial(256, 256, ring(0.07, 1.6))


def aura():
    return radial(256, 256, ring(0.16, 1.2, 0.80))


def vignette():
    return radial(256, 256, lambda d, _: 0.85 * smooth((d - 0.45) / 0.75))


def sheen():
    pic = Pic(128, 256)
    pic.poly([(40, 256), (88, 256), (88, 0), (40, 0)], "#FFFFFF", 150)
    pic.poly([(54, 256), (74, 256), (74, 0), (54, 0)], "#FFFFFF", 255)
    pic.blur(10)
    img = pic.done()
    return img.rotate(-24, resample=Image.BICUBIC)


def rune():
    pic = Pic(32, 32)
    w = 3.2
    for (x0, y0), (x1, y1) in (((9, 27), (16, 5)), ((16, 5), (23, 27)), ((11, 18), (21, 18))):
        ang = math.atan2(y1 - y0, x1 - x0) + math.pi / 2
        ox, oy = math.cos(ang) * w / 2, math.sin(ang) * w / 2
        pic.poly([(x0 + ox, y0 + oy), (x1 + ox, y1 + oy), (x1 - ox, y1 - oy), (x0 - ox, y0 - oy)], "#FFFFFF")
        pic.ellipse(x0, y0, w / 2, w / 2, "#FFFFFF")
        pic.ellipse(x1, y1, w / 2, w / 2, "#FFFFFF")
    return pic.done()


def wing():
    """The right wing: five feathers fanning out from the root at the left, white with grey under-feathers."""
    pic = Pic(256, 256)
    root = (24, 150)
    for i in range(5):
        a = math.radians(-58 + i * 22)
        length = 206 - i * 26
        tip = (root[0] + math.cos(a) * length, root[1] + math.sin(a) * length)
        side = math.radians(-58 + i * 22 + 90)
        w = 22 - i * 2
        base_l = (root[0] + math.cos(side) * w, root[1] + math.sin(side) * w)
        base_r = (root[0] - math.cos(side) * w * 0.4, root[1] - math.sin(side) * w * 0.4)
        mid = (root[0] + math.cos(a) * length * 0.7 + math.cos(side) * w * 0.9,
               root[1] + math.sin(a) * length * 0.7 + math.sin(side) * w * 0.9)
        shade = "#BFBFBF" if i % 2 else "#E6E6E6"
        pic.poly([base_r, base_l, mid, tip], shade)
        pic.poly([base_r, (mid[0] * 0.5 + base_r[0] * 0.5, mid[1] * 0.5 + base_r[1] * 0.5), tip], "#FFFFFF")
    pic.ellipse(root[0] + 6, root[1], 18, 18, "#FFFFFF")
    return pic.done()


def crown():
    pic = Pic(256, 128)
    points = [(28, 112), (28, 48), (74, 82), (100, 22), (128, 70), (156, 22), (182, 82), (228, 48), (228, 112)]
    pic.poly(points, "#D8D8D8")
    pic.poly([(40, 108), (40, 66), (74, 92), (100, 38), (128, 84), (156, 38), (182, 92), (216, 66), (216, 108)],
             "#FFFFFF")
    pic.poly([(28, 112), (228, 112), (228, 96), (28, 96)], "#BDBDBD")
    for x, y in ((28, 44), (100, 18), (156, 18), (228, 44), (128, 64)):
        pic.ellipse(x, y, 9, 9, "#FFFFFF")
    for x in (64, 128, 192):
        pic.ellipse(x, 104, 6, 6, "#8C8C8C")
    return pic.done()


def hammer():
    """Raised: the handle from the pivot (64, 128: the middle of the bottom edge) up to the head, 100 px away."""
    pic = Pic(128, 128)
    pic.poly([(59, 128), (58, 36), (70, 36), (69, 128)], "#6B4A2B")
    pic.poly([(59, 128), (58, 36), (62, 36), (62, 128)], "#8A6440")
    pic.poly([(30, 14), (34, 10), (94, 10), (98, 14), (98, 42), (94, 46), (34, 46), (30, 42)], "#8E959C")
    pic.poly([(30, 14), (34, 10), (94, 10), (98, 14)], "#B9C0C6")
    pic.poly([(30, 40), (98, 40), (98, 42), (94, 46), (34, 46), (30, 42)], "#5E6469")
    return pic.done()


def stream():
    img = Image.new("RGBA", (32, 256), (0, 0, 0, 0))
    top, bottom = rgb("#FFF6D8"), rgb("#FFB830")
    for y in range(256):
        colour = mix(top, bottom, y / 255)
        for x in range(32):
            d = abs(x - 15.5) / 16
            a = (1 - smooth((d - 0.45) / 0.55)) * (0.85 + 0.15 * math.sin(y * 0.15))
            img.putpixel((x, y), colour + (int(round(255 * max(0.0, min(1.0, a)))),))
    return img


def shard():
    pic = Pic(64, 128)
    pic.poly([(32, 2), (52, 40), (44, 124), (20, 124), (12, 40)], "#2F7BE0", 230)
    pic.poly([(32, 2), (52, 40), (32, 124)], "#7AB8FF", 230)
    pic.poly([(32, 8), (40, 40), (32, 100), (24, 40)], "#BFE3FF", 240)
    pic.poly([(32, 2), (34, 4), (34, 60), (32, 62)], "#FFFFFF", 200)
    return pic.done()


def flame():
    """16 frames of a flame tongue that sways and flickers, yellow at the root, orange, then purple and gone."""
    sheet = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    yellow, orange, purple = rgb("#FFE08A"), rgb("#FF6A1A"), rgb("#9B4FE0")
    for frame in range(16):
        phase = frame / 16 * 2 * math.pi
        cell = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        px = cell.load()
        height = 54 + 6 * math.sin(phase * 2)
        for y in range(64):
            up = (63 - y) / height                     # 0 at the root, 1 at the tip
            if up > 1:
                continue
            centre = 32 + math.sin(phase + up * 3.2) * 6 * up
            half = 15 * (1 - up) ** 0.7 * (1 + 0.15 * math.sin(phase * 3 + up * 5))
            colour = mix(yellow, orange, min(1, up * 1.6)) if up < 0.6 else mix(orange, purple, (up - 0.6) / 0.4)
            for x in range(64):
                d = abs(x - centre) / max(0.5, half)
                if d < 1:
                    a = (1 - d ** 2) * (1 - up ** 2.2)
                    px[x, y] = colour + (int(round(255 * a)),)
        sheet.alpha_composite(cell, ((frame % FLIP) * 64, (frame // FLIP) * 64))
    return sheet


def particle(kind):
    """16 frames of 16 x 16 from birth to death; white with alpha (the game tints them)."""
    sheet = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
    for frame in range(16):
        life = frame / 15
        pic = Pic(16, 16)
        if kind == "spark":                            # a bright streak that shortens
            length, w = 7 - 4 * life, 1.6 - 0.6 * life
            pic.poly([(8 - length, 8), (8, 8 - w), (8 + length, 8), (8, 8 + w)], "#FFFFFF", int(255 * (1 - life * 0.5)))
            pic.ellipse(8, 8, 1.8, 1.8, "#FFFFFF")
        elif kind == "ember":                          # a glowing dot that flickers and shrinks
            r = 3.2 - 1.6 * life + 0.6 * math.sin(life * 20)
            pic.ellipse(8, 8, r + 2, r + 2, "#FFFFFF", 90)
            pic.ellipse(8, 8, r, r, "#FFFFFF")
        elif kind == "shard":                          # a turning sliver of light
            a = life * math.pi
            dx, dy = math.cos(a) * 6, math.sin(a) * 6
            nx, ny = -math.sin(a) * 1.8, math.cos(a) * 1.8
            pic.poly([(8 - dx, 8 - dy), (8 + nx, 8 + ny), (8 + dx, 8 + dy), (8 - nx, 8 - ny)], "#FFFFFF")
        elif kind == "star":                           # a four-pointed twinkle that pulses
            k = 0.6 + 0.4 * abs(math.sin(life * math.pi * 2))
            o, i = 7 * k, 1.6 * k
            pts = []
            for n in range(8):
                r = o if n % 2 == 0 else i
                ang = n * math.pi / 4 - math.pi / 2
                pts.append((8 + math.cos(ang) * r, 8 + math.sin(ang) * r))
            pic.poly(pts, "#FFFFFF")
        elif kind == "dust":                           # a soft puff that grows
            r = 3 + 4 * life
            pic.ellipse(8, 8, r, r, "#FFFFFF", int(200 * (1 - life * 0.6)))
            pic.blur(1.2)
        elif kind == "steam":                          # a wisp that grows and thins
            r = 3.5 + 3.5 * life
            pic.ellipse(8 - life * 1.5, 8, r, r * 0.8, "#FFFFFF", int(170 * (1 - life * 0.7)))
            pic.ellipse(8 + 2, 8 - 2, r * 0.6, r * 0.5, "#FFFFFF", int(120 * (1 - life * 0.7)))
            pic.blur(1.5)
        sheet.alpha_composite(pic.done(), ((frame % FLIP) * 16, (frame // FLIP) * 16))
    return sheet


def pictures():
    yield "rays", rays()
    yield "wing", wing()
    yield "crown", crown()
    yield "sheen", sheen()
    yield "shock", shock()
    yield "aura", aura()
    yield "vignette", vignette()
    yield "rune", rune()
    yield "hammer", hammer()
    yield "stream", stream()
    yield "shard", shard()
    yield "flame", flame()
    for kind in PARTICLES:
        yield "p_" + kind, particle(kind)


def generate(root):
    written = []
    folder = os.path.join(root, FOLDER)
    os.makedirs(folder, exist_ok=True)
    for name, img in pictures():
        assert img.size == SIZES[name], (name, img.size)
        rel = f"{FOLDER}/{name}{EXT}"
        make_badges.save(img, root, rel)
        written.append(rel)
    names = expected()
    assert sorted(written) == sorted(names), "the pictures and expected() differ"
    for name in os.listdir(folder):   # a file this tool no longer makes goes away
        if f"{FOLDER}/{name}" not in names:
            os.remove(os.path.join(folder, name))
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


def main(argv):
    if Image is None:
        print("Pillow is needed to draw: python -m pip install Pillow")
        return 2
    if argv[:1] == ["--check"]:
        return check()
    written = generate(MEDIA)
    total = sum(os.path.getsize(os.path.join(MEDIA, *rel.split("/"))) for rel in written)
    print(f"Media/{FOLDER}: {len(written)} files, {total} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
