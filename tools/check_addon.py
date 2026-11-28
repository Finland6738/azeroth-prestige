"""Offline checks of the addon folder: the TOC fields and file list, the XML files it loads, and the locale tables.

Adapted from Azeroth Accord (tools/check_addon.py), same owner, GPL-3.0 (ADR 0013). The media, widget and bug report
checks of Accord come back with what they check (M3 and later).

Rules:
  * TOC: Interface 16001, the required fields, the two SavedVariables, '## Version: @project-version@'; every listed
    entry follows the load order of SPEC-01 §9.4.
  * Files: everything the TOC and its XML files load exists (the libraries only once fetched), and every Lua and XML
    file of the addon, outside Libs/, is loaded.
  * Locales (ADR 0010, SPEC-01 §9.10): every Locales/*.lua has the keys of enUS.lua in the same order; keys are
    UPPER_SNAKE; every value is a non-empty string; the placeholders are %s and %d, the same ones in the same order in
    every language; no colour codes; every key the code reads exists in English.

It also runs the self-tests of these rules and of tools/fetch_libs.py and tools/install_addon.py (no network).

Usage: python -I -X utf8 tools/check_addon.py (also called by tools/check_docs.py)
"""
import os
import re
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import fetch_libs     # noqa: E402
import install_addon  # noqa: E402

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
             "UI/UI.xml", "API/Public.lua")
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


def check_addon(addon, problems):
    toc = os.path.join(addon, NAME + ".toc")
    if not os.path.isfile(toc):
        problems.append(f"{NAME}/{NAME}.toc is missing")
        return
    meta, files = read_toc(_read(toc))
    check_toc(meta, files, problems)
    check_files(addon, files, problems)
    check_locales(addon, problems)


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


def check(problems):
    check_addon(ADDON, problems)
    self_test(problems)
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
