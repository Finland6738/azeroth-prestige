"""HTML building blocks for tools/make_mockups.py: the design previews of Azeroth Prestige (ADR 0014, step M3.10).

Adapted from Azeroth Accord (tools/mockup_lib.py) and Azeroth Unspoken (tools/mockup_lib.py), same owner, GPL-3.0
(ADR 0013): pure string helpers, no browser and no network, the look of the widget kit drawn with HTML and CSS, every
interface text read from the addon's locale files. The pieces and the readers are new for Prestige.

What a preview shows comes from the addon's own sources, so it cannot disagree with them: the texts (Locales/), the
Prestige theme and the font sizes (UI/Theme.lua), the font files and the icon atlas (UI/Assets.lua), the ladder
(Data/Ladder.lua), the window sizes (UI/MainFrame.lua), the celebration forms (Celebrations/Stage.lua) and the tracker
switches (Core/Features.lua). A reader that does not find what it needs raises, and tools/check_docs.py reports it.

Media is named by a placeholder, {{path under AzerothPrestige/Media}}, optionally {{path#crop=x,y,w,h}} (pixels of the
source); tools/make_mockups.py turns each into a data: URI when it renders. Original art only: the addon's own logo,
badges, emblem layers, effects, icons (Material Symbols, docs/third-party.md) and fonts, plus the scenery drawn here.
Standard library only: the check runs without Pillow.
"""
import html
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "AzerothPrestige")
MEDIA = os.path.join(ADDON, "Media")

_sources = {}


def source(path):
    """The text of a file of the addon, e.g. "UI/Theme.lua"."""
    if path not in _sources:
        with open(os.path.join(ADDON, path), encoding="utf-8") as f:
            _sources[path] = f.read()
    return _sources[path]


def need(pattern, text, what, flags=0):
    m = re.search(pattern, text, flags)
    if not m:
        raise ValueError(f"tools/mockup_lib.py: {what} was not found in the addon's sources")
    return m


def block(path, start, end):
    """The part of a source between the first `start` and the `end` that follows it."""
    text = source(path)
    i = text.find(start)
    j = text.find(end, i + len(start)) if i >= 0 else -1
    if j < 0:
        raise ValueError(f"tools/mockup_lib.py: {start!r} ... {end!r} was not found in {path}")
    return text[i + len(start):j]


# ---- texts ----------------------------------------------------------------------------------------------------------
LANGS = {"en": "enUS", "it": "itIT"}
_LINE = re.compile(r'^L\["([A-Z0-9_]+)"\] = "((?:[^"\\]|\\.)*)"\s*$', re.M)
_texts = {}
LANG = ["en"]


def set_lang(lang):
    LANG[0] = lang


def T(key, *args):
    """The interface text of `key` in the current language, formatted like Lua's string.format. A missing key is an
    error, never a fallback: a preview cannot show a text the addon does not have."""
    lang = LANG[0]
    if lang not in _texts:
        pairs = _LINE.findall(source(f"Locales/{LANGS[lang]}.lua"))
        _texts[lang] = {k: v.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\") for k, v in pairs}
    if key not in _texts[lang]:
        raise KeyError(f"tools/mockup_lib.py: the locale key {key} is not in Locales/{LANGS[lang]}.lua")
    text = _texts[lang][key]
    return text % args if args else text


def esc(s):
    return html.escape(str(s), quote=False)


def number(n):
    """MainFrame.Number: 66120 -> "66 120"."""
    return f"{int(n):,}".replace(",", " ")


# ---- theme, fonts, icons --------------------------------------------------------------------------------------------
_COLOUR = re.compile(r'(?:\["([a-z0-9-]+)"\]|\b([a-z][a-z0-9-]*))\s*=\s*(?:hex\("(#[0-9A-Fa-f]{6})"\)|rgba\(([\d.,\s]+)\))')


def tokens():
    """The colour tokens of the Prestige theme (the default) and the common ones, as CSS colours."""
    out = {}
    for text in (block("UI/Theme.lua", "local COMMON = {", "Theme.COMMON_TOKENS"),
                 block("UI/Theme.lua", "\tprestige = {", "\tnebula = {")):
        for quoted, bare, hexa, rgb in _COLOUR.findall(text):
            out[quoted or bare] = hexa if hexa else "rgba(%s)" % rgb.replace(" ", "")
    for needed in ("bg", "text-1", "accent", "cel-surface", "family-noble"):
        if needed not in out:
            raise ValueError(f"tools/mockup_lib.py: the token {needed} was not read from UI/Theme.lua")
    return out


def font_faces():
    """{font id: (family key, size)} from Theme.fontSpecs and {family key: file} from Assets.fonts."""
    specs = {i: (k, int(s)) for i, k, s in re.findall(
        r'(\w+) = \{ "(\w+)", (\d+) \}', block("UI/Theme.lua", "Theme.fontSpecs = {", "Theme.TYPE_ROLES"))}
    files = dict(re.findall(r'(\w+)\s*=\s*\{ path = "[^"]*?Fonts\\\\([\w.-]+)"', source("UI/Assets.lua")))
    if not specs or not files:
        raise ValueError("tools/mockup_lib.py: the fonts were not read from UI/Theme.lua and UI/Assets.lua")
    return specs, files


def font_css():
    specs, files = font_faces()
    out = [f"@font-face {{ font-family: 'ap-{key}'; src: url('{{{{Fonts/{name}}}}}') format('truetype'); }}"
           for key, name in sorted(files.items())]
    for ident, (key, size) in sorted(specs.items()):
        out.append(f".f-{ident} {{ font-family: 'ap-{key}', sans-serif; font-size: {size}px; line-height: {size + 3}px; }}")
    return "\n".join(out)


def icon(name, size, token, filled=False, style=""):
    """An icon of Media/symbols.tga (the cell order of UI/Assets.lua), tinted with a theme token."""
    glyphs = re.findall(r'"(\w+)"', block("UI/Assets.lua", "Assets.glyphs = {", "}"))
    solid = re.findall(r'"(\w+)"', block("UI/Assets.lua", "Assets.filledGlyphs = {", "}"))
    sheet = need(r'icons\s*=\s*\{[^}]*w = (\d+), h = \d+, cell = (\d+)', source("UI/Assets.lua"), "the icon atlas")
    width, cell = int(sheet.group(1)), int(sheet.group(2))
    if filled and name in solid:
        index = len(glyphs) + solid.index(name)
    else:
        index = glyphs.index(name)
    per = width // cell
    crop = f"symbols.tga#crop={(index % per) * cell},{(index // per) * cell},{cell},{cell}"
    return tint(crop, size, size, token, style=style)


# ---- the ladder -----------------------------------------------------------------------------------------------------
class Ladder:
    """Data/Ladder.lua: the ranks, the divisions and the thresholds (the formula of SPEC-02 §6.3)."""

    def __init__(self):
        text = source("Data/Ladder.lua")
        self.tiers = re.findall(r'id = "(\w+)", name = "[^"]+", family = "(\w+)"',
                                block("Data/Ladder.lua", "Ladder.TIERS = {", "Ladder.DIVISIONS"))
        self.divisions = re.findall(r'"(\w+)"', need(r"Ladder\.DIVISIONS = \{([^}]*)\}", text, "the divisions").group(1))
        self.names = dict(re.findall(r'(\w{3}) = "(\w+)"', block("Data/Ladder.lua", "Ladder.CATEGORY_NAMES = {", "}")))
        self.categories = re.findall(r'"(\w+)"', need(r"Ladder\.CATEGORIES = \{([^}]*)\}", text, "the categories").group(1))

        def constant(name):
            return float(need(rf"^Ladder\.{name} = ([\d.]+)", text, f"Ladder.{name}", re.M).group(1))
        base, growth = constant("BASE"), constant("GROWTH")
        rise, start = constant("GROWTH_STEP"), constant("GROWTH_FROM")
        self.global_factor = int(constant("GLOBAL_FACTOR"))
        self.steps = len(self.tiers) * len(self.divisions)
        self.thresholds, d, total = [0], base, 0.0
        for j in range(1, self.steps):
            if j > 1:
                d *= growth + (rise * (j - start) if j > start else 0)
            total += d
            self.thresholds.append(int(total / 10 + 0.5) * 10)
        self.apex = [i for i in re.findall(r'\{ id = "(\w+)"', block("Data/Ladder.lua", "Ladder.APEX = {", "\n}"))]
        if self.steps != 104 or len(self.apex) != 9 or len(self.categories) != 8:
            raise ValueError("tools/mockup_lib.py: Data/Ladder.lua was not read as expected")

    def threshold(self, step, global_=False):
        return self.thresholds[step - 1] * (self.global_factor if global_ else 1)

    def step_of(self, pp, global_=False):
        return max(s for s in range(1, self.steps + 1) if pp >= self.threshold(s, global_))

    def rank(self, step):
        """(tier id, division, family id) of a step 1..104."""
        tier, family = self.tiers[(step - 1) // len(self.divisions)]
        return tier, self.divisions[(step - 1) % len(self.divisions)], family

    def label(self, step):
        tier, division, _ = self.rank(step)
        return f"{T('RANK_' + tier)} {division}"

    def standing(self, pp, global_=False):
        """ProfileView.Standing."""
        step = self.step_of(pp, global_)
        out = {"pp": pp, "step": step, "label": self.label(step), "to_next": None, "next": None, "fraction": 1.0}
        if step < self.steps:
            low, high = self.threshold(step, global_), self.threshold(step + 1, global_)
            out.update(to_next=high - pp, next=self.label(step + 1), fraction=(pp - low) / (high - low))
        return out

    def badge(self, step_or_apex, small=False):
        """The file of Badges/Provider.Rank."""
        suffix = "_16" if small else ""
        if isinstance(step_or_apex, str):
            return f"Badges/apex_{step_or_apex.lower()}{suffix}.tga"
        tier, division, _ = self.rank(step_or_apex)
        return f"Badges/rank_{tier.lower()}_{division.lower()}{suffix}.tga"


def category_badge(category, small=False):
    return f"Badges/cat_{category.lower()}{'_16' if small else ''}.tga"


# ---- constants of the views -----------------------------------------------------------------------------------------
def window_size():
    m = need(r"MainFrame\.WIDTH, MainFrame\.HEIGHT = (\d+), (\d+)", source("UI/MainFrame.lua"), "the window size")
    bar = need(r"MainFrame\.TITLE_BAR, MainFrame\.MARGIN = (\d+), (\d+)", source("UI/MainFrame.lua"), "the title bar")
    return int(m.group(1)), int(m.group(2)), int(bar.group(1)), int(bar.group(2))


def history_columns():
    """The fixed widths of the columns of UI/HistoryView.lua."""
    text = block("UI/HistoryView.lua", "local function columns()", "-- The summaries stay at the end")
    out = {i: int(w) for i, w in re.findall(r'id = "(\w+)", title = L\["\w+"\], width = (\d+)', text)}
    if set(out) != {"when", "cat", "pp", "status"}:
        raise ValueError("tools/mockup_lib.py: the columns of UI/HistoryView.lua were not read")
    return out


def timeline_when_width():
    """The width of the date column of the timeline in UI/ProfileView.lua."""
    return int(need(r'title = L\["UI_PROFILE_COL_REACHED"\], width = (\d+)', source("UI/ProfileView.lua"),
                    "the date column of the timeline").group(1))


def category_switches():
    """{category: on} from Features.TRACKERS and the switches of Core/Features.lua."""
    trackers = dict(re.findall(r'(\w{3}) = "(\w+)"', block("Core/Features.lua", "Features.TRACKERS = {", "}")))
    switches = dict(re.findall(r"(\w+) = (true|false),", block("Core/Features.lua", "local Features = {", "\n}")))
    if not trackers or not all(name in switches for name in trackers.values()):
        raise ValueError("tools/mockup_lib.py: the tracker switches were not read")
    return {cat: switches[name] == "true" for cat, name in trackers.items()}


def stage_form(form):
    """A form of Stage.FORMS: emblem, rise, the ribbon (w, h, font, below), scrim and skipBelow."""
    text = block("Celebrations/Stage.lua", "Stage.FORMS = {", "Stage.EXTRAS")
    body = need(rf"\b{form} = \{{(.*?)(?=\n\t\w+ = \{{|\n\}})", text, f"the form {form}", re.S).group(1)

    def num(name, default=None):
        m = re.search(rf"\b{name} = ([\d.]+)", body)
        return float(m.group(1)) if m else default
    ribbon = need(r'ribbon = \{ (\d+), (\d+), "(\w+)", ([\d.]+) \}', body, f"the ribbon of {form}")
    return {"emblem": num("emblem"), "rise": num("rise"), "scrim": num("scrim", 0.0), "skip": num("skipBelow"),
            "ribbon": (int(ribbon.group(1)), int(ribbon.group(2)), ribbon.group(3), float(ribbon.group(4)))}


# ---- pieces ---------------------------------------------------------------------------------------------------------
def px(v):
    return f"{round(v, 2):g}px"


def div(x, y, w=None, h=None, style="", cls="", inner=""):
    """A box at (x, y) of its parent."""
    size = (f"width:{px(w)};" if w is not None else "") + (f"height:{px(h)};" if h is not None else "")
    return f'<div class="abs {cls}" style="left:{px(x)};top:{px(y)};{size}{style}">{inner}</div>'


def text(x, y, s, font="Body", token="text-1", w=None, align="left", style=""):
    """One line of text, cut with dots at `w` like the addon's lines."""
    width = f"width:{px(w)};" if w is not None else ""
    return (f'<div class="abs line f-{font}" style="left:{px(x)};top:{px(y)};{width}text-align:{align};'
            f'color:var(--{token});{style}">{esc(s)}</div>')


def paragraph(x, y, w, s, font="Small", token="text-3", align="left", style=""):
    return (f'<div class="abs f-{font}" style="left:{px(x)};top:{px(y)};width:{px(w)};text-align:{align};'
            f'color:var(--{token});{style}">{esc(s)}</div>')


def image(x, y, w, h, media, style=""):
    return f'<img class="abs" src="{{{{{media}}}}}" style="left:{px(x)};top:{px(y)};width:{px(w)};height:{px(h)};{style}" alt="">'


def tint(media, w, h, token, x=None, y=None, style=""):
    """A white texture tinted with a theme token (Theme.Tint): the alpha is the texture's."""
    at = "" if x is None else f"position:absolute;left:{px(x)};top:{px(y)};"
    url = f"url('{{{{{media}}}}}')"
    return (f'<i class="tint" style="{at}width:{px(w)};height:{px(h)};background:var(--{token});'
            f'-webkit-mask-image:{url};mask-image:{url};{style}"></i>')


def slice_box(x, y, w, h, fill=None, radius=0, ring=None, ring_width=1, style="", inner=""):
    """A 9-slice shape of the theme (Theme.Slice): a fill, a ring, rounded corners."""
    css = f"border-radius:{px(radius)};"
    if fill:
        css += f"background:var(--{fill});"
    if ring:
        css += f"box-shadow:inset 0 0 0 {px(ring_width)} var(--{ring});"
    return div(x, y, w, h, css + style, inner=inner)


def panel(x, y, w, h, inner="", radius=12, fill="surface-1"):
    """Theme.Panel of a card: the fill, the corners and the light line of the dark themes."""
    return slice_box(x, y, w, h, fill=fill, radius=radius, inner=inner,
                     style="box-shadow:inset 0 1px 0 var(--highlight);overflow:hidden;")


def dot(x, y, size, token):
    """The dot of a family on its dark outline (ui-style §3.3)."""
    return (slice_box(x, y, size, size, fill="family-outline", radius=size)
            + slice_box(x + 1, y + 1, size - 2, size - 2, fill=token, radius=size))


def bar(x, y, w, fraction, h=4):
    """Widgets.ThinBar."""
    fill = max(w * min(max(fraction, 0), 1), 1) if fraction > 0 else 0
    return (div(x, y, w, h, "background:var(--surface-3);")
            + (div(x, y, fill, h, "background:var(--accent);") if fill else ""))


def switch(x, y, on):
    """Widgets.Switch: a track of 52 x 32, the handle of 16 (off) or 24 (on)."""
    if on:
        return (slice_box(x, y, 52, 32, fill="accent", radius=16)
                + slice_box(x + 24, y + 4, 24, 24, fill="on-accent", radius=12))
    return (slice_box(x, y, 52, 32, fill="raised", radius=16, ring="border-strong", ring_width=2)
            + slice_box(x + 8, y + 8, 16, 16, fill="text-2", radius=8))


def badge_label(text_, tone):
    """Widgets.Badge, a status label: 16 high, the tone's text over its colour at 16 %."""
    token = {"err": "err", "void": "err", "warn": "warn", "ok": "ok", "accent": "accent-text", "neutral": "text-2"}[tone]
    return (f'<span class="badge f-Th" style="color:var(--{token});'
            f'background:color-mix(in srgb, var(--{token}) 16%, transparent)">{esc(text_)}</span>')


CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
body { width: 1200px; background: #000; overflow: hidden; }
.stage { position: relative; width: 1200px; height: 768px; overflow: hidden; }
.abs { position: absolute; display: block; }
.line { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.tint { display: inline-block; -webkit-mask-size: 100% 100%; mask-size: 100% 100%; -webkit-mask-repeat: no-repeat; mask-repeat: no-repeat; }
.add { mix-blend-mode: plus-lighter; }
.badge { display: inline-block; height: 16px; line-height: 16px; padding: 0 8px; border-radius: 8px; white-space: nowrap; }
.strip { width: 1200px; height: 34px; display: flex; align-items: center; gap: 14px; padding: 0 16px; background: #000; color: #bbb; font: 12px/1 'Segoe UI', sans-serif; }
.strip b { color: #fff; letter-spacing: .12em; white-space: nowrap; }
.strip span { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.strip .r { margin-left: auto; color: #888; }
"""

STRIP = {
    "en": ("DESIGN PREVIEW · NOT A GAME SCREENSHOT", "Invented data · nothing verified in the game yet"),
    "it": ("ANTEPRIMA DI DESIGN · NON È UNO SCREENSHOT", "Dati inventati · nulla ancora verificato in gioco"),
}


def world():
    """The scenery behind the interface: a night sky and two ridges, drawn here (never the game's art)."""
    stars = "".join(f'<circle cx="{(i * 197) % 1200}" cy="{(i * 83) % 330}" r="{0.6 + (i % 3) * 0.35:g}" '
                    f'fill="#cfe3dc" opacity="{0.25 + (i % 5) * 0.1:g}"/>' for i in range(1, 90))
    return f"""<svg class="abs" style="left:0;top:0" width="1200" height="768" viewBox="0 0 1200 768">
<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#101c2e"/>
<stop offset="0.55" stop-color="#23414a"/><stop offset="0.75" stop-color="#5b5a46"/><stop offset="1" stop-color="#15201c"/>
</linearGradient></defs><rect width="1200" height="768" fill="url(#sky)"/>{stars}
<circle cx="965" cy="150" r="46" fill="#e9e2c8" opacity="0.8"/><circle cx="983" cy="138" r="42" fill="#1b3040"/>
<path d="M0 540 L140 420 L250 505 L390 360 L540 520 L690 430 L820 530 L990 385 L1110 490 L1200 440 L1200 768 L0 768Z" fill="#17302f"/>
<path d="M0 620 L180 545 L330 615 L520 560 L700 640 L880 575 L1040 635 L1200 580 L1200 768 L0 768Z" fill="#0b1a19"/>
</svg>"""


def page(name, caption, body):
    """The HTML page of one preview: the stage and the strip that says what the picture is."""
    lang = LANG[0]
    variables = "".join(f"--{k}:{v};" for k, v in sorted(tokens().items()))
    title, note = STRIP[lang]
    return (f'<!doctype html>\n<html lang="{lang}"><head><meta charset="utf-8"><title>{name}</title><style>\n'
            f":root {{ {variables} }}\n{font_css()}\n{CSS}</style></head><body>\n"
            f'<div class="stage">{world()}\n{body}\n</div>\n'
            f'<div class="strip"><b>{title}</b><span>{esc(caption)}</span><span class="r">{note}</span></div>\n'
            "</body></html>\n")
