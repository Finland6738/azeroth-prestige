"""Offline checks of the addon folder: the TOC fields and file list, the XML files it loads, and the locale tables.

Adapted from Azeroth Accord (tools/check_addon.py), same owner, GPL-3.0 (ADR 0013). The bug report check of Accord
comes back with what it checks (a later milestone).

Rules:
  * TOC: Interface 16001, the required fields, the two SavedVariables, '## Version: @project-version@'; every listed
    entry follows the load order of SPEC-01 §9.4.
  * Files: everything the TOC and its XML files load exists (the libraries only once fetched), and every Lua and XML
    file of the addon, outside Libs/, is loaded.
  * Locales (ADR 0010, SPEC-01 §9.10): every Locales/*.lua has the keys of enUS.lua in the same order; keys are
    UPPER_SNAKE; every value is a non-empty string; the placeholders are %s and %d, the same ones in the same order in
    every language; no colour codes; every key the code reads exists in English.
  * Media (from M3.2, once UI/Assets.lua or Media/ exists): every path of UI/Assets.lua exists and every file of Media/
    is listed there (NOTICE.md and the licence texts excepted) and in docs/third-party.md; the texture sizes are those
    of the TGA headers; Media/NOTICE.md says the artwork is reserved (ADR 0012); the three font families have their
    font files and OFL texts; the icon lists are those of tools/make_icons.py and the atlas has its licence; the TOC
    icon is the logo.
  * Generated media (M3.3): the files of Media/Badges and Media/Emblem are those tools/make_badges.py makes, which
    names them instead of UI/Assets.lua; docs/third-party.md names both folders and the tool. tools/check_badges.py
    checks the files, their sizes and the pictures (the family dots at 16 px, the pips, the differences in greyscale).
    M3.9: Media/Effects holds exactly the files of tools/make_effects.py, in their sizes, and the third-party page names
    the folder with that tool.
  * Colours (ADR 0016): no Lua file but UI/Theme.lua writes a colour (a line the engine needs is marked theme-ok).
  * Widgets: no file of UI/ writes its own text; every text comes from a locale key.

It also runs the self-tests of these rules and of tools/fetch_libs.py and tools/install_addon.py (no network).

Usage: python -I -X utf8 tools/check_addon.py (also called by tools/check_docs.py)
"""
import os
import re
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import check_badges   # noqa: E402  (the standard library only, no Pillow)
import fetch_libs     # noqa: E402
import install_addon  # noqa: E402
import make_icons     # noqa: E402  (the one list of the icons; the standard library only until it draws)
import make_effects   # noqa: E402  (the list of the effect textures; the standard library only until it draws)

NAME = "AzerothPrestige"
ADDON = os.path.join(ROOT, NAME)
INTERFACE = "16001"
REQUIRED_TOC_KEYS = ("Title", "Notes", "Notes-itIT", "Author", "Version", "SavedVariables",
                     "SavedVariablesPerCharacter", "IconTexture", "X-License")
FIXED_TOC_VALUES = {"Version": "@project-version@", "SavedVariables": "AzerothPrestigeDB",
                    "SavedVariablesPerCharacter": "AzerothPrestigeCharDB"}
# The entries a TOC may list, in load order (SPEC-01 §9.4); only those that exist are listed.
TOC_ORDER = ("embeds.xml", "Locales/Locales.xml", "Core/Core.xml", "Data/Data.xml", "Domain/Domain.xml",
             "Network/Network.xml", "Trackers/Trackers.xml", "Celebrations/Celebrations.xml", "Badges/Badges.xml",
             "UI/UI.xml", "API/Public.lua", "Commands/Commands.xml")
LOCALES, BASE = "Locales", "enUS.lua"
KEY = re.compile(r"^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$")
ENTRY = re.compile(r'^L\["([^"]*)"\]\s*=\s*(.*)$')
STRING = re.compile(r'^"((?:\\.|[^"\\])*)"\s*(?:--.*)?$')
PLACEHOLDER = re.compile(r"%(.?)")


def _read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def read_toc(text):
    meta, files = {}, []
    for line in text.splitlines():
        m = re.match(r"^##\s*([\w-]+)\s*:\s*(.*)$", line)
        if m:
            meta[m.group(1)] = m.group(2).strip()
        elif line.strip() and not line.startswith("#"):
            files.append(line.strip().replace("\\", "/"))
    return meta, files


def check_toc(meta, files, problems):
    if meta.get("Interface") != INTERFACE:
        problems.append(f"TOC Interface is {meta.get('Interface')!r}, expected {INTERFACE}")
    for key in REQUIRED_TOC_KEYS:
        if not meta.get(key):
            problems.append(f"TOC is missing ## {key}")
    for key, value in FIXED_TOC_VALUES.items():
        if meta.get(key) and meta[key] != value:
            problems.append(f"TOC ## {key} is {meta[key]!r}, expected {value!r}")
    if not files:
        problems.append("TOC lists no files")
    for rel in files:
        if rel not in TOC_ORDER:
            problems.append(f"TOC lists {rel}, which is not in the load order of SPEC-01 §9.4")
    known = [rel for rel in files if rel in TOC_ORDER]
    if known != sorted(known, key=TOC_ORDER.index):
        problems.append(f"TOC entries are not in the load order of SPEC-01 §9.4: {', '.join(known)}")


def addon_files(addon, suffixes):
    """Paths (relative, forward slashes) of the addon's own files, without the libraries."""
    found = []
    for folder, dirs, names in os.walk(addon):
        if folder == addon and "Libs" in dirs:
            dirs.remove("Libs")
        for name in names:
            if name.lower().endswith(suffixes):
                found.append(os.path.relpath(os.path.join(folder, name), addon).replace(os.sep, "/"))
    return sorted(found)


def check_files(addon, listed, problems):
    """Follows the TOC and its XML files; then every Lua and XML file outside Libs/ must have been reached."""
    have_libs = os.path.isdir(os.path.join(addon, "Libs"))
    loaded, queue = set(), [("TOC", rel) for rel in listed]
    while queue:
        origin, rel = queue.pop(0)
        if rel in loaded:
            continue
        loaded.add(rel)
        if rel.startswith("Libs/") and not have_libs:
            continue   # libraries are fetched, not committed
        path = os.path.join(addon, *rel.split("/"))
        if not os.path.isfile(path):
            problems.append(f"{origin} loads a missing file: {rel}")
        elif rel.lower().endswith(".xml") and not rel.startswith("Libs/"):
            xml = re.sub(r"<!--.*?-->", "", _read(path), flags=re.S)
            for inc in re.findall(r'<(?:Script|Include)\s+file="([^"]+)"', xml):
                target = os.path.normpath(os.path.join(os.path.dirname(rel), inc.replace("\\", "/")))
                queue.append((rel, target.replace(os.sep, "/")))
    for rel in addon_files(addon, (".lua", ".xml")):
        if rel not in loaded:
            problems.append(f"{NAME}/{rel} is not loaded by the TOC or its XML files")


def parse_locale(text, where, problems):
    """[(key, value)] of a locale file, in file order (value None when malformed); reports the malformed entries."""
    entries, seen = [], set()
    for number, line in enumerate(text.splitlines(), 1):
        m = ENTRY.match(line.strip())
        if not m:
            continue
        key, rest = m.group(1), m.group(2)
        at = f'{where}:{number}: L["{key}"]'
        if not KEY.match(key):
            problems.append(f"{at} is not an UPPER_SNAKE key of the form <AREA>_<NAME>")
        if key in seen:
            problems.append(f"{at} is defined twice")
            continue
        seen.add(key)
        value = STRING.match(rest)
        if not value or not value.group(1).strip():
            problems.append(f"{at} must be a non-empty string in double quotes on one line")
            entries.append((key, None))
            continue
        text_value = value.group(1)
        if any(p not in ("s", "d", "%") for p in PLACEHOLDER.findall(text_value)):
            problems.append(f"{at} uses a placeholder other than %s and %d")
        if re.search(r"\|c[0-9A-Fa-f]{8}|\|cn|\|r", text_value):
            problems.append(f"{at} has a colour code (colours belong to the theme)")
        entries.append((key, text_value))
    return entries


def placeholders(value):
    return [p for p in PLACEHOLDER.findall(value or "") if p != "%"]


def check_locales(addon, problems):
    folder = os.path.join(addon, LOCALES)
    names = sorted(n for n in os.listdir(folder) if n.endswith(".lua")) if os.path.isdir(folder) else []
    for required in (BASE, "itIT.lua"):
        if required not in names:
            problems.append(f"{NAME}/{LOCALES}/{required} is missing")
    if BASE not in names:
        return
    tables = {}
    for name in names:
        where = f"{NAME}/{LOCALES}/{name}"
        text = _read(os.path.join(folder, name))
        lang = name[:-4]
        default = r",\s*true" if name == BASE else ""
        if not re.search(rf'NewLocale\(\s*ADDON\s*,\s*"{lang}"{default}\s*\)', text):
            expected = f'NewLocale(ADDON, "{lang}"' + (", true)" if default else ")")
            problems.append(f"{where}: expected {expected}")
        tables[name] = parse_locale(text, where, problems)
    base = dict(tables[BASE])
    order = [k for k, _ in tables[BASE]]
    for name in names:
        if name == BASE:
            continue
        where = f"{NAME}/{LOCALES}/{name}"
        other = dict(tables[name])
        for key in order:
            if key not in other:
                problems.append(f'{where}: L["{key}"] has no string (every language has every key)')
        for key, value in tables[name]:
            if key not in base:
                problems.append(f'{where}: L["{key}"] is not an English key (typo?)')
            elif value is not None and base[key] is not None and placeholders(value) != placeholders(base[key]):
                problems.append(f'{where}: L["{key}"] has other placeholders than the English string')
        common = [k for k, _ in tables[name] if k in base]
        if common != [k for k in order if k in other]:
            problems.append(f"{where}: the keys are not in the order of {BASE}")
    # Keys the code reads: L["KEY"], and the help keys passed as strings to RegisterCommand.
    for rel in addon_files(addon, (".lua",)):
        if rel.startswith(LOCALES + "/"):
            continue
        text = _read(os.path.join(addon, *rel.split("/")))
        used = set(re.findall(r'\bL\["([^"]+)"\]', text)) | set(re.findall(r'"(HELP_[A-Z0-9_]+)"', text))
        for key in sorted(used - set(base)):
            problems.append(f"{NAME}/{rel}: the key {key} has no string in {LOCALES}/{BASE}")


FONT_FAMILIES = ("Outfit", "JetBrainsMono", "Orbitron")
ASSETS = "UI/Assets.lua"
THEME = "UI/Theme.lua"
NOTICE = "NOTICE.md"
LICENCE_SUFFIXES = ("-OFL.txt", "-LICENSE.txt")
# The folders whose files a tool makes, and the tool: tools/make_badges.py for those Badges/Provider.lua names (checked
# by tools/check_badges.py), tools/make_effects.py for the effect textures of the celebrations (M3.9).
GENERATOR = "tools/make_badges.py"
GENERATORS = {check_badges.spec.BADGES: GENERATOR, check_badges.spec.EMBLEM: GENERATOR,
              make_effects.FOLDER: "tools/make_effects.py"}
GENERATED = tuple(folder + "/" for folder in GENERATORS)
MEDIA_PATH = re.compile(r'Media(?:\\\\|/)+([A-Za-z0-9_.\\/-]+?\.(?:tga|ttf|png|ogg|mp3))"')
ASSET_SIZE = re.compile(r'path\s*=\s*"[^"]*?Media\\\\([A-Za-z0-9_]+\.tga)"\s*,\s*w\s*=\s*(\d+)\s*,\s*h\s*=\s*(\d+)')


def media_files(addon):
    media = os.path.join(addon, "Media")
    return sorted(os.path.relpath(os.path.join(folder, name), media).replace(os.sep, "/")
                  for folder, _, names in os.walk(media) for name in names)


def lua_table(text, name):
    """The body of `Assets.<name> = { ... }` in UI/Assets.lua, or "" without one."""
    m = re.search(rf"^Assets\.{name}\s*=\s*\{{(.*?)\}}", text, re.M | re.S)
    return m.group(1) if m else ""


def check_media(addon, third_party, toc_meta, problems):
    everything = media_files(addon)
    generated = [rel for rel in everything if rel.startswith(GENERATED)]
    files = [rel for rel in everything if not rel.startswith(GENERATED)]
    for folder in sorted({rel.split("/")[0] for rel in generated}):
        tool = GENERATORS[folder]
        if f"Media/{folder}/" not in third_party or tool not in third_party:
            problems.append(f"Media/{folder}/ is not listed in docs/third-party.md with {tool} (its source and "
                            "licence)")
    table = os.path.join(addon, *ASSETS.split("/"))
    if not files and not os.path.isfile(table):
        return
    for rel in files:
        if os.path.basename(rel) not in third_party:
            problems.append(f"Media/{rel} is not listed in docs/third-party.md (its source and licence)")
    notice = os.path.join(addon, "Media", NOTICE)
    if not os.path.isfile(notice):
        problems.append(f"Media/{NOTICE} is missing (ADR 0012)")
    else:
        text = _read(notice)
        for needed in ("all rights reserved", "LICENSE-CONTENT.md"):
            if needed.lower() not in text.lower():
                problems.append(f"Media/{NOTICE} does not say {needed!r}")
    if not os.path.isfile(table):
        problems.append(f"{ASSETS} is missing (the table of the media)")
        return
    assets = _read(table)
    used = {re.sub(r"[\\/]+", "/", m.group(1)) for m in MEDIA_PATH.finditer(assets)}
    for rel in sorted(used - set(files)):
        problems.append(f"{ASSETS} uses Media/{rel} but the file is missing")
    for rel in files:
        if rel != NOTICE and not rel.endswith(LICENCE_SUFFIXES) and rel not in used:
            problems.append(f"Media/{rel} is not listed in {ASSETS}")
    for name, w, h in ASSET_SIZE.findall(assets):
        path = os.path.join(addon, "Media", name)
        if os.path.isfile(path):
            with open(path, "rb") as f:
                header = f.read(18)
            real = (header[12] | header[13] << 8, header[14] | header[15] << 8) if len(header) == 18 else None
            if real != (int(w), int(h)):
                problems.append(f"{ASSETS} says Media/{name} is {w}x{h}, its header says {real}")
    for family in FONT_FAMILIES:
        if not any(f.startswith(f"Fonts/{family}-") and f.endswith(".ttf") for f in files):
            problems.append(f"Media/Fonts has no {family} font file")
    for rel in files:
        if rel.endswith((".ttf", ".otf")):
            family = os.path.basename(rel).split("-")[0]
            licence = os.path.join(addon, "Media", "Fonts", family + "-OFL.txt")
            if not os.path.isfile(licence):
                problems.append(f"Media/Fonts/{family}-OFL.txt (the licence of {rel}) is missing")
            elif "SIL OPEN FONT LICENSE" not in _read(licence).upper():
                problems.append(f"Media/Fonts/{family}-OFL.txt is not the SIL Open Font License")
    for rel in (make_icons.ATLAS_NAME, make_icons.LICENSE_NAME):
        if rel not in files:
            problems.append(f"Media/{rel} is missing (tools/make_icons.py writes it)")
    for name, expected in (("glyphs", make_icons.GLYPHS), ("filledGlyphs", make_icons.FILLED)):
        if re.findall(r'"([a-z0-9_]+)"', lua_table(assets, name)) != expected:
            problems.append(f"{ASSETS}: Assets.{name} differs from the list of tools/make_icons.py")
    if dict(re.findall(r'(\w+)\s*=\s*"([a-z0-9_]+)"', lua_table(assets, "iconNames"))) != make_icons.NAMES:
        problems.append(f"{ASSETS}: Assets.iconNames differs from NAMES of tools/make_icons.py")
    if not toc_meta.get("IconTexture", "").lower().endswith("media\\logo_64"):
        problems.append("TOC ## IconTexture must be the addon's logo (...\\Media\\logo_64)")


# Colours written as values: a hex colour, a |c escape, or numbers given to a colour setter or to a tooltip line.
HARD_COLOURS = (
    (re.compile(r"#[0-9A-Fa-f]{6}\b"), "a hex colour"),
    (re.compile(r"\|c[0-9A-Fa-f]{8}"), "a |c colour escape"),
    (re.compile(r"\b(?:SetColorTexture|SetVertexColor|SetTextColor|SetShadowColor|SetGradient|CreateColor)\s*\(\s*-?\.?[0-9]"),
     "a colour given as numbers"),
    (re.compile(r"\bAdd(?:Double)?Line\s*\(.*,\s*-?\.?[0-9][0-9.]*\s*,\s*-?\.?[0-9][0-9.]*\s*,\s*-?\.?[0-9]"),
     "a tooltip line coloured with numbers"),
)
UI_TEXT = re.compile(r"""\bSetText\(\s*(["'])[^"']*[A-Za-z]""")


def check_colours_and_texts(addon, problems):
    for rel in addon_files(addon, (".lua",)):
        for number, line in enumerate(_read(os.path.join(addon, *rel.split("/"))).splitlines(), 1):
            code = line.split("--", 1)[0]
            where = f"{NAME}/{rel}:{number}"
            if rel != THEME and "theme-ok" not in line:
                for pattern, what in HARD_COLOURS:
                    if pattern.search(code):
                        problems.append(f"{where}: {what} outside {THEME} (use a theme token, or mark the line theme-ok)")
            if rel.startswith("UI/") and UI_TEXT.search(code):
                problems.append(f"{where}: the interface writes its own text; use a locale key")


def check_addon(addon, problems, third_party=None):
    toc = os.path.join(addon, NAME + ".toc")
    if not os.path.isfile(toc):
        problems.append(f"{NAME}/{NAME}.toc is missing")
        return
    meta, files = read_toc(_read(toc))
    check_toc(meta, files, problems)
    check_files(addon, files, problems)
    check_locales(addon, problems)
    if third_party is None:
        page = os.path.join(ROOT, "docs", "third-party.md")
        third_party = _read(page) if os.path.isfile(page) else ""
    check_media(addon, third_party, meta, problems)
    check_colours_and_texts(addon, problems)


# --- self-test ----------------------------------------------------------------------------------------------------

_HEAD = 'local ADDON = ...\nlocal L = LibStub("AceLocale-3.0"):NewLocale(ADDON, "%s"%s)\n'
GOOD = {
    NAME + ".toc": "## Interface: 16001\n## Title: T\n## Notes: N\n## Notes-itIT: N\n## Author: A\n"
                   "## Version: @project-version@\n## SavedVariables: AzerothPrestigeDB\n"
                   "## SavedVariablesPerCharacter: AzerothPrestigeCharDB\n## IconTexture: x\n## X-License: x\n\n"
                   "embeds.xml\nLocales\\Locales.xml\nCore\\Core.xml\n",
    "embeds.xml": '<Ui><Script file="Libs\\Ace3\\x.lua"/></Ui>',
    "Locales/Locales.xml": '<Ui><Script file="enUS.lua"/><Script file="itIT.lua"/></Ui>',
    "Locales/enUS.lua": _HEAD % ("enUS", ", true") + 'L["A_ONE"] = "one %s %d"\nL["HELP_TWO"] = "100%% two"\n',
    "Locales/itIT.lua": _HEAD % ("itIT", "") + 'L["A_ONE"] = "uno %s %d"\nL["HELP_TWO"] = "due"\n',
    "Core/Core.xml": '<Ui><Script file="Init.lua"/></Ui>',
    "Core/Init.lua": 'print(L["A_ONE"], "HELP_TWO")\n',
}


def self_test(problems):
    """A good addon passes; each kind of mistake is reported."""
    def run(changes):
        with tempfile.TemporaryDirectory() as tmp:
            for rel, text in {**GOOD, **changes}.items():
                if text is None:
                    continue
                path = os.path.join(tmp, *rel.split("/"))
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8") as f:
                    f.write(text)
            found = []
            check_addon(tmp, found)
            return found

    def edit(rel, old, new):
        if old not in GOOD[rel]:
            problems.append(f"tools/check_addon.py: the self-test cannot find {old!r} in {rel}")
        return {rel: GOOD[rel].replace(old, new)}

    toc, it = NAME + ".toc", "Locales/itIT.lua"
    good = run({})
    if good:
        problems.append(f"tools/check_addon.py: the good test addon was refused: {good}")
    cases = {
        "a wrong Interface": (edit(toc, "16001", "11507"), "Interface"),
        "a missing field": (edit(toc, "## Notes-itIT: N\n", ""), "## Notes-itIT"),
        "a wrong SavedVariables": (edit(toc, "AzerothPrestigeDB", "OtherDB"), "SavedVariables is"),
        "a hand-written version": (edit(toc, "@project-version@", "1.0"), "## Version"),
        "a wrong load order": (edit(toc, "Locales\\Locales.xml\nCore\\Core.xml", "Core\\Core.xml\nLocales\\Locales.xml"),
                               "load order"),
        "an unknown TOC entry": (edit(toc, "embeds.xml\n", "embeds.xml\nExtra.lua\n"), "not in the load order"),
        "a missing file": ({"Core/Init.lua": None}, "missing file: Core/Init.lua"),
        "a file nothing loads": ({"Core/Extra.lua": ""}, "Core/Extra.lua is not loaded"),
        "a commented-out script": (edit("Core/Core.xml", '<Script file="Init.lua"/>', '<!--<Script file="Init.lua"/>-->'),
                                   "Init.lua is not loaded"),
        "no Italian": ({it: None}, "itIT.lua is missing"),
        "a missing key": (edit(it, 'L["HELP_TWO"] = "due"\n', ""), "has no string"),
        "an unknown key": ({it: GOOD[it] + 'L["A_EXTRA"] = "x"\n'}, "not an English key"),
        "another order": ({it: _HEAD % ("itIT", "") + 'L["HELP_TWO"] = "due"\nL["A_ONE"] = "uno %s %d"\n'}, "order"),
        "swapped placeholders": (edit(it, "uno %s %d", "uno %d %s"), "other placeholders"),
        "a format of another kind": (edit(it, '"due"', '"due %.1f"'), "other than %s and %d"),
        "a colour code": (edit(it, '"due"', '"|cffff0000due|r"'), "colour code"),
        "an empty string": (edit(it, '"due"', '""'), "non-empty"),
        "a true value": (edit(it, '"due"', "true"), "non-empty"),
        "a duplicate key": ({it: GOOD[it] + 'L["HELP_TWO"] = "due"\n'}, "defined twice"),
        "a bad key name": ({it: GOOD[it] + 'L["lower"] = "x"\n'}, "UPPER_SNAKE"),
        "an Italian default": (edit(it, '"itIT")', '"itIT", true)'), "expected NewLocale"),
        "a key without English": ({"Core/Init.lua": 'print(L["A_NONE"])\n'}, "A_NONE has no string"),
        "a help key without English": ({"Core/Init.lua": 'x("HELP_NONE")\n'}, "HELP_NONE has no string"),
    }
    for label, (changes, expect) in cases.items():
        found = run(changes)
        if not any(expect in p for p in found):
            problems.append(f"tools/check_addon.py: {label} was not caught (got {found})")


def _tga(w, h):
    return bytes([0, 0, 2] + [0] * 9 + [w & 255, w >> 8, h & 255, h >> 8, 32, 8])


def media_self_test(problems):
    """A small addon with every kind of media passes; each mistake of the media, colour and text rules is reported."""
    quoted = lambda items: ", ".join(f'"{i}"' for i in items)
    assets = ('Assets.textures = {\n\ta = { path = "Interface\\\\AddOns\\\\X\\\\Media\\\\a.tga", w = 64, h = 32 },\n'
              '\ti = { path = "Interface\\\\AddOns\\\\X\\\\Media\\\\symbols.tga", w = 512, h = 512 },\n}\n'
              + "".join(f'Assets.f{n} = {{ path = "Interface\\\\X\\\\Media\\\\Fonts\\\\{n}-R.ttf" }}\n' for n in FONT_FAMILIES)
              + f"Assets.glyphs = {{ {quoted(make_icons.GLYPHS)} }}\nAssets.filledGlyphs = {{ {quoted(make_icons.FILLED)} }}\n"
              + "Assets.iconNames = { " + ", ".join(f'{k} = "{v}"' for k, v in make_icons.NAMES.items()) + " }\n")
    good = {"UI/Assets.lua": assets.encode(), "UI/Theme.lua": b'local c = "#FFFFFF"\n',
            "Media/a.tga": _tga(64, 32), "Media/symbols.tga": _tga(512, 512), "Media/symbols-LICENSE.txt": b"Apache",
            "Media/NOTICE.md": b"All rights reserved, see LICENSE-CONTENT.md"}
    for n in FONT_FAMILIES:
        good[f"Media/Fonts/{n}-R.ttf"] = b"x"
        good[f"Media/Fonts/{n}-OFL.txt"] = b"SIL Open Font License"
    listed = " ".join(os.path.basename(rel) for rel in good)
    toc = {"IconTexture": "Interface\\AddOns\\X\\Media\\logo_64"}

    def run(changes, page=listed, meta=toc):
        with tempfile.TemporaryDirectory() as tmp:
            for rel, data in {**good, **changes}.items():
                if data is None:
                    continue
                path = os.path.join(tmp, *rel.split("/"))
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "wb") as f:
                    f.write(data)
            found = []
            check_media(tmp, page, meta, found)
            check_colours_and_texts(tmp, found)
            return found

    found = run({})
    if found:
        problems.append(f"tools/check_addon.py: the good test media were refused: {found}")
    found = run({"Media/Badges/x.tga": _tga(1, 1)}, f"{listed} Media/Badges/ {GENERATOR}")
    if found:
        problems.append(f"tools/check_addon.py: a listed generated folder was refused: {found}")
    cases = {
        "a file not on the third-party page": (run({}, listed.replace("a.tga", "")), "docs/third-party.md"),
        "a file the table does not list": (run({"Media/b.tga": _tga(1, 1)}), "not listed in UI/Assets.lua"),
        "an unlisted generated folder": (run({"Media/Badges/x.tga": _tga(1, 1)}), "Media/Badges/ is not listed"),
        "a generated folder without its tool": (run({"Media/Emblem/x.png": b"x"}, listed + " Media/Emblem/"),
                                                "Media/Emblem/ is not listed"),
        "an effect folder without its tool": (run({"Media/Effects/x.png": b"x"}, listed + " Media/Effects/"),
                                               "tools/make_effects.py"),
        "a missing texture": (run({"Media/a.tga": None}), "but the file is missing"),
        "a wrong size": (run({"Media/a.tga": _tga(64, 64)}), "its header says"),
        "no notice": (run({"Media/NOTICE.md": None}), "NOTICE.md is missing"),
        "an open notice": (run({"Media/NOTICE.md": b"free"}), "does not say"),
        "a font without licence": (run({"Media/Fonts/Orbitron-OFL.txt": None}), "Orbitron-OFL.txt"),
        "a missing family": (run({"Media/Fonts/Outfit-R.ttf": None}), "no Outfit font file"),
        "no icon licence": (run({"Media/symbols-LICENSE.txt": None}), "symbols-LICENSE.txt is missing"),
        "other icons": (run({"UI/Assets.lua": assets.replace('"check", ', "", 1).encode()}), "Assets.glyphs differs"),
        "no logo icon": (run({}, meta={"IconTexture": "x"}), "IconTexture"),
        "a colour in a view": (run({"UI/View.lua": b"t:SetVertexColor(1, 0, 0)\n"}), "outside UI/Theme.lua"),
        "a hex colour in Core": (run({"Core/X.lua": b'local c = "#FF0000"\n'}), "hex colour"),
        "a sentence in a view": (run({"UI/View.lua": b'fs:SetText("Hello")\n'}), "its own text"),
    }
    with tempfile.TemporaryDirectory() as tmp:
        os.makedirs(os.path.join(tmp, make_effects.FOLDER))
        with open(os.path.join(tmp, make_effects.FOLDER, "extra.png"), "wb") as f:
            f.write(b"x")
        found = []
        check_effects(tmp, found)
        cases["a missing effect"] = (found, "is missing (run tools/make_effects.py)")
        cases["a stray effect"] = (found, "is not a file tools/make_effects.py makes")
    for label, (found, expect) in cases.items():
        if not any(expect in p for p in found):
            problems.append(f"tools/check_addon.py: {label} was not caught (got {found})")


def check_effects(media, problems):
    """Media/Effects holds exactly the files of tools/make_effects.py, each in its size (M3.9)."""
    expected = make_effects.expected()
    folder = os.path.join(media, make_effects.FOLDER)
    present = {f"{make_effects.FOLDER}/{name}" for name in os.listdir(folder)} if os.path.isdir(folder) else set()
    for rel in sorted(set(expected) - present):
        problems.append(f"Media/{rel} is missing (run tools/make_effects.py)")
    for rel in sorted(present - set(expected)):
        problems.append(f"Media/{rel} is not a file tools/make_effects.py makes")
    for rel in sorted(present & set(expected)):
        try:
            picture = check_badges.read_picture(os.path.join(media, *rel.split("/")))
        except Exception as e:   # noqa: BLE001 (a broken file is a problem to report, whatever the reader raised)
            problems.append(f"Media/{rel}: {e}")
            continue
        if tuple(picture[:2]) != tuple(expected[rel]):
            problems.append(f"Media/{rel} is {picture[0]}x{picture[1]}, not {expected[rel][0]}x{expected[rel][1]}")


def check(problems):
    check_addon(ADDON, problems)
    check_effects(os.path.join(ADDON, "Media"), problems)
    check_badges.self_test(problems)
    check_badges.check(problems)
    self_test(problems)
    media_self_test(problems)
    fetch_libs.self_test(problems)
    install_addon.self_test(problems)


def main():
    problems = []
    check(problems)
    for p in problems:
        print(p)
    print(f"Addon check: {len(problems)} problem(s).")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
