"""Checks the pictures tools/make_badges.py draws (M3.3, docs/specs/ui-style.md sections 6 and 7). Standard library only:
CI has no Pillow, so the TGA and PNG files are read here.

Rules:
  * Files: Media/Badges and Media/Emblem hold exactly the files of make_badges.expected(), in the right size, 32 bit.
  * One source of truth: the ranks and families are those of Data/Ladder.lua, the dot colours the family-* tokens of
    UI/Theme.lua, the material colours the table of SPEC-08 section 14.7, and Badges/Provider.lua names the same format
    for the layers.
  * Family dot, readable at 16 px: the core of every 16 px badge is exactly the family colour, solid, inside a solid
    ring of the outline colour with a contrast of at least 3:1 (WCAG, non-text); the 64 px dot likewise. The five family
    colours are far enough from each other (CIE76 colour difference).
  * Pips: a material badge shows as many pips as its division (IV = 1 .. I = 4), at 64 and at 16 px; an apex none.
  * Silhouettes differ in greyscale: the pictures are turned grey over the dark and over a light background, the dot and
    the pips are masked out (so colour and counting do not help), and every pair of one set must differ in at least the
    share of pixels of MINIMUM below; 64 px material and apex shapes must differ in their outline too.

Usage: python -I -X utf8 tools/check_badges.py [--measure]   (also called by tools/check_addon.py)
  --measure   print the smallest difference found in every set, next to its minimum
"""
import functools
import itertools
import operator
import os
import re
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import make_badges as spec   # noqa: E402 (the path first, for python -I)

ADDON = os.path.join(ROOT, "AzerothPrestige")
SPEC08 = os.path.join(ROOT, "docs", "specs", "SPEC-08-ui-badges.md")

CONTRAST_MIN = 3.0       # WCAG 2.x, graphical objects: the dot against its ring
FAMILY_DELTA_MIN = 25.0  # CIE76 between two family colours: clearly different colours (2.3 is "just noticeable")
GREY_STEP = 24           # two grey pixels differ when their luma differs by more than this (of 255)
SOLID = 160              # the alpha from which a pixel belongs to the outline of a shape (the soft shadow stays below)
BACKGROUNDS = ((16, 20, 24), (232, 234, 236))   # family-outline and a light surface
# The smallest share of differing pixels each set must keep (of the pixels either picture covers).
MINIMUM = {
    "material shapes 64": 0.05, "material grey 64": 0.12, "material grey 16": 0.12, "material grey 64 hc": 0.08,
    "material grey 16 hc": 0.06,
    "apex shapes 64": 0.08, "apex grey 64": 0.12, "apex grey 16": 0.10,
    "divisions 64": 0.035, "divisions 16": 0.05, "divisions 64 hc": 0.025,
    "categories grey 64": 0.20, "categories grey 16": 0.18, "seals grey 32": 0.05,
    "frames grey": 0.12, "symbols grey": 0.18, "rings grey": 0.12, "numerals grey": 0.01,
}


# --- reading the pictures -------------------------------------------------------------------------------------------

def read_tga(data):
    """(width, height, RGBA bytes from the top row down) of an uncompressed 32 bit TGA."""
    if len(data) < 18 or data[1] != 0 or data[2] != 2 or data[16] != 32:
        raise ValueError("not an uncompressed 32 bit TGA")
    width, height = data[12] | data[13] << 8, data[14] | data[15] << 8
    start = 18 + data[0]
    body = bytearray(data[start:start + width * height * 4])
    if len(body) != width * height * 4:
        raise ValueError("the TGA is cut short")
    body[0::4], body[2::4] = body[2::4], body[0::4]   # BGRA -> RGBA
    if not data[17] & 0x20:   # bottom-left origin
        stride = width * 4
        body = bytearray(b"".join(bytes(body[y * stride:(y + 1) * stride]) for y in range(height - 1, -1, -1)))
    return width, height, bytes(body)


def read_png(data):
    """(width, height, RGBA bytes) of an 8 bit RGBA PNG without interlacing."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    pos, header, packed = 8, None, b""
    while pos + 8 <= len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        chunk = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            packed += chunk
        pos += 12 + length
    if header is None or header[2:4] != (8, 6) or header[6] != 0:
        raise ValueError("not an 8 bit RGBA PNG without interlacing")
    width, height = header[0], header[1]
    raw, stride = zlib.decompress(packed), width * 4
    if len(raw) != height * (stride + 1):
        raise ValueError("the PNG is cut short")
    out, previous = bytearray(), bytes(stride)
    for y in range(height):
        kind = raw[y * (stride + 1)]
        row = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        if kind == 2:   # byte by byte addition without carry, on the whole row at once
            a, b = int.from_bytes(row, "little"), int.from_bytes(previous, "little")
            low = int.from_bytes(b"" * stride, "little")
            total = ((a & low) + (b & low)) ^ ((a ^ b) & ~low)
            row = bytearray(total.to_bytes(stride, "little"))
        elif kind:
            for i in range(stride):
                left = row[i - 4] if i >= 4 else 0
                up = previous[i]
                corner = previous[i - 4] if i >= 4 else 0
                if kind == 1:
                    add = left
                elif kind == 3:
                    add = (left + up) // 2
                elif kind == 4:
                    p = left + up - corner
                    pa, pb, pc = abs(p - left), abs(p - up), abs(p - corner)
                    add = left if pa <= pb and pa <= pc else up if pb <= pc else corner
                else:
                    raise ValueError(f"unknown PNG filter {kind}")
                row[i] = (row[i] + add) & 255
        previous = bytes(row)
        out += row
    return width, height, bytes(out)


def read_picture(path):
    with open(path, "rb") as f:
        data = f.read()
    return read_png(data) if path.endswith(".png") else read_tga(data)


def pixel(picture, x, y):
    width, _, data = picture
    i = (y * width + x) * 4
    return tuple(data[i:i + 4])


# --- measures ---------------------------------------------------------------------------------------------------------

def luminance(c):
    return spec.luminance(c)


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    if la < lb:
        la, lb = lb, la
    return (la + 0.05) / (lb + 0.05)


def lab(c):
    def channel(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (channel(v) for v in c[:3])
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    fx, fy, fz = (v ** (1 / 3) if v > 0.008856 else 7.787 * v + 16 / 116 for v in (x, y, z))
    return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)


def delta_e(a, b):
    return sum((x - y) ** 2 for x, y in zip(lab(a), lab(b))) ** 0.5


@functools.lru_cache(maxsize=None)
def excluded_pixels(size, pips):
    """The pixels of a badge that colour or counting would tell apart: the family dot and, for materials, the pips."""
    out = set()
    if size == 16:
        out |= {(x, y) for x in range(9, 16) for y in range(0, 7)}
        if pips:
            out |= {(x, y) for x in range(16) for y in range(13, 16)}
    else:
        k = size / 64
        cx, cy, r = 53 * k, 11 * k, 10 * k
        out |= {(x, y) for x in range(size) for y in range(size) if (x + .5 - cx) ** 2 + (y + .5 - cy) ** 2 <= r * r}
        if pips:
            out |= {(x, y) for x in range(size) for y in range(int(52 * k), size)
                    if (x, y) not in out and y >= int(52.5 * k)}
    return frozenset(out)


_COVERED = bytes(49 if a >= 32 else 48 for a in range(256))     # "1" / "0"
_SOLID = bytes(49 if a >= SOLID else 48 for a in range(256))


def prepare(picture, excluded=frozenset(), step=1):
    """(greys over each background, covered bit mask, solid bit mask), on every step-th pixel, without `excluded`."""
    width, height, data = picture
    if step > 1:
        data = b"".join(data[(y * width + x) * 4:(y * width + x) * 4 + 4]
                        for y in range(0, height, step) for x in range(0, width, step))
        excluded = {(x // step, y // step) for x, y in excluded}
        width = len(range(0, width, step))
    alpha = bytearray(data[3::4])
    for x, y in excluded:
        alpha[y * width + x] = 0
    luma = [(2126 * r + 7152 * g + 722 * b) // 10000 for r, g, b in zip(data[0::4], data[1::4], data[2::4])]
    greys = []
    for back in BACKGROUNDS:
        under = (2126 * back[0] + 7152 * back[1] + 722 * back[2]) // 10000
        greys.append(bytes((v * a + under * (255 - a)) // 255 for v, a in zip(luma, alpha)))
    reverse = bytes(alpha[::-1])
    return greys, int(reverse.translate(_COVERED), 2), int(reverse.translate(_SOLID), 2)


# 1 for a difference of grey above GREY_STEP; a negative difference indexes the list from its end.
_DIFFERS = [int(abs(d if d <= 255 else d - 511) > GREY_STEP) for d in range(511)]


def grey_difference(a, b):
    """The smallest share, over the backgrounds, of the covered pixels whose grey differs."""
    area = bin(a[1] | b[1]).count("1") or 1
    return min(sum(map(_DIFFERS.__getitem__, map(operator.sub, ga, gb))) for ga, gb in zip(a[0], b[0])) / area


def shape_difference(a, b):
    """The share of the solid pixels that only one of the two has (1 - intersection over union)."""
    union = bin(a[2] | b[2]).count("1") or 1
    return bin(a[2] ^ b[2]).count("1") / union


def smallest(pairs, measure):
    """(value, name a, name b) of the closest pair of {name: prepared}."""
    return min(((measure(a, b), na, nb) for (na, a), (nb, b) in pairs), default=(1.0, "", ""))


def pairs_of(group):
    return itertools.combinations(group.items(), 2)


# --- rules ---------------------------------------------------------------------------------------------------------

def _read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def check_sources(problems, ladder=None, theme=None, spec08=None, provider=None):
    """The lists of make_badges.py against the Lua sources and the specification."""
    if ladder is None:
        ladder = _read(os.path.join(ADDON, "Data", "Ladder.lua"))
    if theme is None:
        theme = _read(os.path.join(ADDON, "UI", "Theme.lua"))
    if spec08 is None:
        spec08 = _read(SPEC08)
    if provider is None:
        path = os.path.join(ADDON, "Badges", "Provider.lua")
        provider = _read(path) if os.path.isfile(path) else ""
    tiers = re.findall(r'\{ id = "([A-Z_]+)", name = "[^"]+", family = "([A-Z]+)" \}', ladder)
    if [(i.lower(), f.lower()) for i, f in tiers] != [(r, f) for r, f, _ in spec.MATERIALS]:
        problems.append("tools/make_badges.py: MATERIALS differ from the ranks of Data/Ladder.lua")
    apex = re.findall(r'\{ id = "([A-Z_]+)", name = "[^"]+", threshold', ladder)
    if [a.lower() for a in apex] != spec.APEX:
        problems.append("tools/make_badges.py: APEX differs from the apex ranks of Data/Ladder.lua")
    categories = re.search(r"Ladder\.CATEGORIES = \{([^}]*)\}", ladder)
    if not categories or [c.lower() for c in re.findall(r'"([A-Z]+)"', categories.group(1))] + ["global"] \
            != spec.CATEGORIES:
        problems.append("tools/make_badges.py: CATEGORIES differ from Data/Ladder.lua")
    for family, colour in spec.FAMILY_COLOURS.items():
        if f'["family-{family}"] = hex("{colour}")' not in theme:
            problems.append(f"tools/make_badges.py: the colour of family {family} is not UI/Theme.lua's")
    if f'["family-outline"] = hex("{spec.OUTLINE}")' not in theme:
        problems.append("tools/make_badges.py: OUTLINE is not the family-outline token of UI/Theme.lua")
    names = dict(re.findall(r"\| ([A-Z][A-Za-z ]+?) \| `(#[0-9A-Fa-f]{6})` ", spec08))
    names.update(re.findall(r"\| `#[0-9A-Fa-f]{6}` \| ([A-Z][A-Za-z ]+?) \| `(#[0-9A-Fa-f]{6})` \|", spec08))
    for rank, _, colour in spec.MATERIALS:
        title = rank.replace("_", " ").title()
        if names.get(title, "").upper() != colour:
            problems.append(f"tools/make_badges.py: the colour of {title} is not the one of SPEC-08 §14.7")
    m = re.search(r'LAYER_EXT\s*=\s*"(\.[a-z]+)"', provider)
    if provider and (not m or m.group(1) != spec.LAYER_EXT):
        problems.append("Badges/Provider.lua: LAYER_EXT differs from tools/make_badges.py")


def check_dot(name, picture, family, hc, problems):
    """The family dot of one badge, on the pixels."""
    colour = spec.rgb(spec.FAMILY_COLOURS[family])
    outline = spec.rgb(spec.OUTLINE)
    size = picture[0]
    core, ring = [], []
    if size == 16:
        span = 7 if hc else 5
        for y in range(span):
            for x in range(span):
                edge = x in (0, span - 1) or y in (0, span - 1)
                corner = x in (0, span - 1) and y in (0, span - 1)
                if not corner:
                    (ring if edge else core).append((16 - span + x, y))
        tolerance = 0
    else:
        k = size / 64
        outer, width = (9, 3) if hc else (7, 2)
        cx, cy = 53 * k, 11 * k
        for y in range(int(cy - outer * k), min(size, int(cy + outer * k) + 1)):
            for x in range(int(cx - outer * k), min(size, int(cx + outer * k) + 1)):
                d = ((x + .5 - cx) ** 2 + (y + .5 - cy) ** 2) ** .5
                if d <= (outer - width) * k - .75:
                    core.append((x, y))
                elif (outer - width) * k + .75 <= d <= outer * k - .75:
                    ring.append((x, y))
        tolerance = 2
    for where, points, want in (("dot", core, colour), ("ring of the dot", ring, outline)):
        wrong = [p for p in points if pixel(picture, *p)[3] < 250
                 or max(abs(a - b) for a, b in zip(pixel(picture, *p)[:3], want)) > tolerance]
        if wrong or len(points) < 8:
            problems.append(f"Media/{name}: the {where} is not solid {want} ({len(wrong)} of {len(points)} pixels)")
            return
    if contrast(colour, outline) < CONTRAST_MIN:
        problems.append(f"Media/{name}: the dot has a contrast below {CONTRAST_MIN}:1 on its ring")


def count_pips(picture):
    """How many pips a material badge shows."""
    size = picture[0]
    y = 15 if size == 16 else 58 * size // 64
    runs, inside = 0, False
    for x in range(size):
        r, g, b, a = pixel(picture, x, y)
        white = a >= 250 and min(r, g, b) >= 225
        if white and not inside:
            runs += 1
        inside = white
    return runs


def check_pictures(pictures, problems, measured=None):
    """Dots, pips and differences of {relative path: (width, height, RGBA)}."""
    for a, b in itertools.combinations(spec.FAMILY_COLOURS, 2):
        d = delta_e(spec.rgb(spec.FAMILY_COLOURS[a]), spec.rgb(spec.FAMILY_COLOURS[b]))
        if d < FAMILY_DELTA_MIN:
            problems.append(f"the dot colours of {a} and {b} are too close ({d:.1f})")
    for name, picture in pictures.items():
        data = picture[2]
        if not any(data[3::4]):
            problems.append(f"Media/{name} is empty")
        elif data[3] != 0:
            problems.append(f"Media/{name}: the top left corner is not transparent")

    def have(name):
        return pictures.get(f"Badges/{name}.tga")

    def verdict(rule, found):
        value, a, b = found
        if measured is not None:
            old = measured.get(rule)
            if old is None or value < old[0]:
                measured[rule] = found
        if value < MINIMUM[rule]:
            problems.append(f"{rule}: {a} and {b} differ in {value:.3f} of the pixels, at least {MINIMUM[rule]} needed")

    for rank, family, _ in spec.MATERIALS:
        for index, division in enumerate(spec.DIVISIONS):
            for suffix, hc in (("", False), ("_16", False), ("_hc", True), ("_16_hc", True)):
                name = f"rank_{rank}_{division}{suffix}"
                picture = have(name)
                if picture:
                    check_dot(f"Badges/{name}.tga", picture, family, hc, problems)
                    if count_pips(picture) != index + 1:
                        problems.append(f"Media/Badges/{name}.tga shows {count_pips(picture)} pips, not {index + 1}")
    for rank in spec.APEX:
        for suffix, hc in (("", False), ("_16", False), ("_hc", True), ("_16_hc", True)):
            picture = have(f"apex_{rank}{suffix}")
            if picture:
                check_dot(f"Badges/apex_{rank}{suffix}.tga", picture, "ascension", hc, problems)

    cache = {}

    def group(names, pips=False, dot=True):
        out = {}
        for name in names:
            picture = have(name)
            if picture:
                if (name, pips, dot) not in cache:
                    excluded = excluded_pixels(picture[0], pips) if dot else frozenset()
                    cache[name, pips, dot] = prepare(picture, excluded)
                out[name] = cache[name, pips, dot]
        return out

    for suffix, size, hc in (("", 64, ""), ("_16", 16, ""), ("_hc", 64, " hc"), ("_16_hc", 16, " hc")):
        for division in spec.DIVISIONS:
            ranks = group([f"rank_{r}_{division}{suffix}" for r, _, _ in spec.MATERIALS], pips=True)
            verdict(f"material grey {size}{hc}", smallest(pairs_of(ranks), grey_difference))
            if suffix == "":
                verdict("material shapes 64", smallest(pairs_of(ranks), shape_difference))
    for rank, _, _ in spec.MATERIALS:
        for suffix, rule, pips in (("", "divisions 64", True), ("_16", "divisions 16", False),
                                   ("_hc", "divisions 64 hc", True)):
            steps = group([f"rank_{rank}_{d}{suffix}" for d in spec.DIVISIONS], pips=pips)
            verdict(rule, smallest(pairs_of(steps), grey_difference))
    for suffix, rule in (("", "apex grey 64"), ("_16", "apex grey 16"), ("_hc", "apex grey 64"),
                         ("_16_hc", "apex grey 16")):
        # Legend is 128 px: it is compared at 64 px, every second pixel
        apex = group([f"apex_{r}{suffix}" for r in spec.APEX if r != "legend"])
        legend = have(f"apex_legend{suffix}")
        if legend:
            step = 2 if legend[0] == 128 else 1
            apex[f"apex_legend{suffix}"] = prepare(legend, excluded_pixels(legend[0], False), step)
        verdict(rule, smallest(pairs_of(apex), grey_difference))
        if suffix == "":
            verdict("apex shapes 64", smallest(pairs_of(apex), shape_difference))
    for suffix, rule in (("", "categories grey 64"), ("_16", "categories grey 16"), ("_hc", "categories grey 64"),
                         ("_16_hc", "categories grey 16")):
        cats = group([f"cat_{c}{suffix}" for c in spec.CATEGORIES], dot=False)
        verdict(rule, smallest(pairs_of(cats), grey_difference))
    for suffix in ("", "_hc"):
        seals = group([f"seal_{r}{suffix}" for r in spec.APEX], dot=False)
        verdict("seals grey 32", smallest(pairs_of(seals), grey_difference))
    for prefix, rule, names in (("frame", "frames grey", [r for r, _, _ in spec.MATERIALS] + spec.APEX),
                                ("symbol", "symbols grey", spec.CATEGORIES), ("ring", "rings grey", spec.FAMILIES),
                                ("numeral", "numerals grey", [str(n) for n in spec.NUMERALS])):
        layers = {}
        for item in names:
            picture = pictures.get(f"Emblem/{prefix}_{item}{spec.LAYER_EXT}")
            if picture:
                layers[f"{prefix}_{item}"] = prepare(picture, step=4)
        verdict(rule, smallest(pairs_of(layers), grey_difference))


def load(media, problems):
    """Every picture of Media/Badges and Media/Emblem, after checking the list, the sizes and the format."""
    expected = spec.expected()
    present = {f"{folder}/{name}" for folder in (spec.BADGES, spec.EMBLEM)
               if os.path.isdir(os.path.join(media, folder)) for name in os.listdir(os.path.join(media, folder))}
    for rel in sorted(set(expected) - present):
        problems.append(f"Media/{rel} is missing (run tools/make_badges.py)")
    for rel in sorted(present - set(expected)):
        problems.append(f"Media/{rel} is not a file tools/make_badges.py makes")
    pictures = {}
    for rel in sorted(present & set(expected)):
        try:
            picture = read_picture(os.path.join(media, *rel.split("/")))
        except (ValueError, zlib.error, struct.error) as e:
            problems.append(f"Media/{rel}: {e}")
            continue
        if picture[:2] != expected[rel]:
            problems.append(f"Media/{rel} is {picture[0]}x{picture[1]}, not {expected[rel][0]}x{expected[rel][1]}")
            continue
        pictures[rel] = picture
    return pictures


# --- self-test ----------------------------------------------------------------------------------------------------

def _picture(size, colour=(0, 0, 0, 0), boxes=()):
    data = bytearray(bytes(colour) * (size * size))
    for x0, y0, x1, y1, fill in boxes:
        for y in range(y0, y1):
            for x in range(x0, x1):
                data[(y * size + x) * 4:(y * size + x) * 4 + 4] = bytes(fill)
    return size, size, bytes(data)


def self_test(problems):
    """The readers read what the writers write, and each broken rule is reported."""
    red, white = (255, 0, 0, 255), (255, 255, 255, 255)
    # a 2 x 2 TGA, bottom-left origin: the stored first row is the lower one, in BGRA
    tga = bytes([0, 0, 2] + [0] * 9 + [2, 0, 2, 0, 32, 8]) + bytes([0, 0, 255, 255] * 2 + [255, 255, 255, 255] * 2)
    if read_tga(tga)[2] != bytes(white) * 2 + bytes(red) * 2:
        problems.append("tools/check_badges.py: the TGA reader is wrong")
    for kind in range(5):   # every PNG filter, on a row below a red one
        first, second = bytes(red) * 2, bytes(white) * 2

        def filtered(row, previous):
            out = bytearray()
            for i, v in enumerate(row):
                left = row[i - 4] if i >= 4 else 0
                up, corner = previous[i], previous[i - 4] if i >= 4 else 0
                p = left + up - corner
                paeth = min((abs(p - left), 0, left), (abs(p - up), 1, up), (abs(p - corner), 2, corner))[2]
                out.append((v - (0, left, up, (left + up) // 2, paeth)[kind]) & 255)
            return bytes([kind]) + bytes(out)

        packed = zlib.compress(filtered(first, bytes(8)) + filtered(second, first))
        png = b"\x89PNG\r\n\x1a\n"
        for name, chunk in ((b"IHDR", struct.pack(">IIBBBBB", 2, 2, 8, 6, 0, 0, 0)), (b"IDAT", packed), (b"IEND", b"")):
            png += struct.pack(">I", len(chunk)) + name + chunk + struct.pack(">I", zlib.crc32(name + chunk))
        if read_png(png)[2] != first + second:
            problems.append(f"tools/check_badges.py: the PNG reader is wrong for filter {kind}")
    grey = (128, 128, 128, 255)
    a = prepare(_picture(16, boxes=[(2, 2, 10, 10, grey)]))
    b = prepare(_picture(16, boxes=[(6, 6, 14, 14, grey)]))
    if grey_difference(a, a) != 0 or shape_difference(a, a) != 0 or grey_difference(a, b) < 0.5:
        problems.append("tools/check_badges.py: the difference measures are wrong")
    # a good dot, then a dot of another family and a pale ring
    outline = spec.rgb(spec.OUTLINE) + (255,)
    green = spec.rgb(spec.FAMILY_COLOURS["noble"]) + (255,)

    def dot(core, ring):
        return _picture(16, boxes=[(11, 0, 16, 5, ring), (12, 1, 15, 4, core)])

    for label, picture, expect in (("a good dot", dot(green, outline), 0), ("a wrong dot", dot(red, outline), 1),
                                   ("a pale ring", dot(green, white), 1),
                                   ("no dot", _picture(16), 1)):
        found = []
        check_dot("x.tga", picture, "noble", False, found)
        if len(found) != expect:
            problems.append(f"tools/check_badges.py: {label} gave {found}")
    if count_pips(_picture(16, boxes=[(5, 14, 7, 16, white), (8, 14, 10, 16, white)])) != 2:
        problems.append("tools/check_badges.py: the pips are counted wrong")
    # two identical pictures in one set are reported
    twins = {f"Badges/cat_{c}.tga": _picture(64, boxes=[(8, 8, 40, 40, white)]) for c in ("van", "del")}
    found = []
    check_pictures(twins, found)
    if not any(p.startswith("categories grey 64") for p in found):
        problems.append("tools/check_badges.py: two identical emblems were not caught")
    cases = [("a colour changed in the theme", dict(theme="")), ("a rank missing in the ladder", dict(ladder="")),
             ("a palette without a colour", dict(spec08="")),
             ("another layer format", dict(provider='Provider.LAYER_EXT = ".tga"'))]
    for label, change in cases:
        found = []
        check_sources(found, **change)
        if not found:
            problems.append(f"tools/check_badges.py: {label} was not caught")


def check(problems, media=None, measured=None):
    check_sources(problems)
    check_pictures(load(media or os.path.join(ADDON, "Media"), problems), problems, measured)


def main(argv):
    problems, measured = [], {}
    self_test(problems)
    check(problems, measured=measured)
    if argv[:1] == ["--measure"]:
        for rule, (value, a, b) in sorted(measured.items()):
            print(f"{rule:22s} smallest {value:.3f} (minimum {MINIMUM[rule]}): {a} / {b}")
        for a, b in itertools.combinations(spec.FAMILY_COLOURS, 2):
            print(f"dot colours {a} / {b}: delta E {delta_e(spec.rgb(spec.FAMILY_COLOURS[a]), spec.rgb(spec.FAMILY_COLOURS[b])):.1f}")
        for family, colour in spec.FAMILY_COLOURS.items():
            print(f"dot {family} on its ring: {contrast(spec.rgb(colour), spec.rgb(spec.OUTLINE)):.2f}:1")
    for p in problems:
        print(p)
    print(f"Badge check: {len(problems)} problem(s).")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
