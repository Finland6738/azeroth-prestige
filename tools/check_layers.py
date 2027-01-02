"""Who may name whom in the addon: the check of the layers (step S.1, ADR 0023, docs/roadmap/S-code-structure.md).

It reads the code without running it (tools/lua_names.py: a parser, so comments and strings are not code and a local is not
taken for a name of the game). Rules:

  * Every file has one place: a layer and a part of it (PLACES). A file in a folder that PLACES does not know is an error.
  * A file uses only what is in a layer UNDER its own, or in its own part. So `Trackers` and `Network` do not name each other,
    nor do the pages, the celebrations and the badges; what a lower part needs from a higher one is registered by the higher
    one, or told with an event of the bus. `local Codec = ns.Codec` is a use.
  * A name of `ns` that no file defines, one that files of different places define (SHARED excepted) and everything that
    cannot be followed (`ns[key]`, `ns` given away) is an error, not silence.
  * A pure file names only what PURE lists for it: it cannot reach the game.
  * The game is called in the DOORS. Anywhere else the names a file may take from outside are the Lua library, LibStub and, in
    the layers that draw, CreateFrame, CreateFont and UIParent: making frames and working on our own is free. Every other name
    is one of the game that can be missing or secret, and is an error; so are a call through azeroth-lib's Safe, which is
    Compat's work, and the methods of METHODS: those a fight forbids, or that answer with values of the game.
  * EXCEPTIONS is what breaks a rule today, one line for each pair of file and name, with the step that removes it and the
    reason. A line that is no longer needed is an error too: the list can only become shorter. Adding one needs a reason in
    the pull request.

What it does not see: what a file reaches through an object that it was given (a method of a table of another part), the
pages of the window that name each other, and names built at run time.

Usage: python -I -X utf8 tools/check_layers.py          (also called by tools/check_docs.py)
       python -I -X utf8 tools/check_layers.py --list   the place of every file, what it uses, and the exceptions by step
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import lua_names     # noqa: E402
import check_addon   # noqa: E402  (the list of the addon's files)

ADDON = check_addon.ADDON
LAYERS = ("Core", "Data", "Domain", "Ears", "Look", "Seen", "Top")
# The place of a file: (layer, part). The longest prefix wins, so a file may be somewhere else than its folder.
PLACES = {
    "Locales/": ("Core", "core"),
    "Core/": ("Core", "core"),
    "Data/": ("Data", "data"),
    "Domain/": ("Domain", "domain"),
    "Trackers/": ("Ears", "trackers"),
    "Network/": ("Ears", "network"),
    "UI/Widgets/": ("Look", "look"),
    "UI/Theme.lua": ("Look", "look"),
    "UI/Assets.lua": ("Look", "look"),
    "UI/Motion.lua": ("Look", "look"),
    "Badges/Provider.lua": ("Look", "look"),     # the pictures of the badges: every page and every celebration draws them
    "UI/": ("Seen", "window"),
    "Celebrations/": ("Seen", "celebrations"),
    "Badges/": ("Seen", "badges"),
    "Commands/": ("Top", "top"),
}
# Names that more than one place defines, each with `ns.X = ns.X or {}`: they belong to the lowest.
SHARED = ("Rulesets",)
# What a pure file may name of `ns` and of the libraries ("AzerothLib-Safe-1.0"), and nothing else, nor the game (SPEC-01 §9.7).
# The longest prefix wins.
PURE = {
    "Core/Hash.lua": (),
    "Core/Values.lua": ("AzerothLib-Safe-1.0",),
    "Core/Config/Rules.lua": (),
    "Core/Config/Repair.lua": ("Config", "Values"),       # of Config the rules only: Tests/test_config_parts.lua
    "Core/Config/Migrations.lua": ("Config", "Values"),
    "Data/": (),
    "Data/Ruleset_v1.lua": ("Rulesets",),
    "Domain/Scoring.lua": ("Ladder", "Log", "Values"),
    "Domain/Codec.lua": ("Config", "Hash", "Ladder"),
    "Domain/Backup/Text.lua": ("Config", "Hash", "LedgerEvents", "Values"),   # a text may come from anywhere
    "Domain/Backup/Join.lua": ("Ladder", "LedgerCompaction", "LedgerEvents", "LedgerIndex", "Scoring", "Values"),
    "Domain/Profiles/Plausibility.lua": ("BoostRule", "Codec", "Ladder", "Scoring"),   # everybody gives the same verdict
    "Domain/Profiles/Line.lua": ("Codec", "Plausibility"),
    "Domain/Profiles/Eviction.lua": ("Codec", "Ladder", "ProfileLine"),
    "Domain/Boost/Rule.lua": ("AzerothLib-Safe-1.0",),        # others repeat it (A19): it cannot read this client
    "Domain/Ledger/Events.lua": ("Hash", "Ladder", "Values"),
    "Domain/Ledger/Windows.lua": ("LedgerEvents", "Scoring", "Values"),
    "Domain/Ledger/Compaction.lua": ("Ladder", "LedgerEvents", "Values"),
    "Domain/Ledger/Index.lua": ("LedgerCompaction", "LedgerEvents", "LedgerWindows", "Values"),
    "Domain/Ledger/Digest.lua": ("Hash", "Ladder", "LedgerCompaction", "LedgerEvents", "Scoring", "Values"),
}

LUA = frozenset("assert error ipairs pairs next pcall xpcall select tonumber tostring type unpack rawget rawset rawequal "
                "setmetatable getmetatable string table math coroutine".split())
DRAWING = frozenset(("CreateFrame", "CreateFont", "UIParent"))
DRAWS = ("Look", "Seen")
ANY = object()
# The files that talk to the game, with the names each may take from it; a key that ends with "/" is a folder.
DOORS = {
    "Core/Compat/": ANY,
    "Core/Init.lua": ANY,                         # loads before Compat: the Forever check, the version, the first line of chat
    "Core/Restrictions.lua": ("Safe.Call",),      # the other reader of the client (SPEC-01 §9.7.7); its path is in Compat.API
    "Core/Config/Load.lua": ("_G",),              # the two SavedVariables, by name
    "Core/Config/Character.lua": ("_G",),         # the character's one, when a new character takes an old name
    "Core/Hash.lua": ("bit",),                    # the client's library of bit operations: pure
}
# Methods of a frame or of a tooltip of the game.
METHODS = {
    "SetPropagateKeyboardInput": "forbidden in a fight", "SetPassThroughButtons": "forbidden in a fight",
    "SetAttribute": "forbidden in a fight", "SetAttributeNoHandler": "forbidden in a fight",
    "GetUnit": "may be secret", "GetItem": "may be secret", "GetSpell": "may be secret",
    "SetHyperlink": "may be missing", "SetItemByID": "may be missing", "SetUnit": "may be missing",
    "SetSpellByID": "may be missing", "IsForbidden": "Compat.UI.MayTouch asks it",
}
SAFE_CALLS = ("Call", "Find", "Get")   # of azeroth-lib's Safe: they reach the client by the name of a function

# (file, name, the step that removes it, the reason). "ns.X" a part, "X" a name of the game, ":X" a method.
EXCEPTIONS = (
    ("Celebrations/Player.lua", ":SetPropagateKeyboardInput", "S.9", "ESC skips a celebration; asked only out of a fight"),
    ("UI/Theme.lua", "Enum", "K.3", "the mode of a 9-slice texture, 0 without it"),
    ("UI/Theme.lua", "GetPhysicalScreenSize", "K.3", "lines of one pixel; guarded"),
    ("UI/Theme.lua", "_G", "K.3", "the colours of the game by name, each with a value of ours without it"),
    ("UI/Theme.lua", "STANDARD_TEXT_FONT", "K.3", "the font of the game for the languages ours do not write"),
    ("UI/Theme.lua", "UNIT_NAME_FONT", "K.3", "the font of the names"),
    ("UI/Theme.lua", "CreateScrollBoxListLinearView", "K.3", "a probe of /azp debug: is it there"),
    ("UI/Theme.lua", "ScrollUtil", "K.3", "a probe of /azp debug: is it there"),
    ("UI/Theme.lua", "CreateDataProvider", "K.3", "a probe of /azp debug: is it there"),
    ("UI/Widgets/Core.lua", "UISpecialFrames", "K.4", "Esc closes the window"),
    ("UI/Widgets/Core.lua", "RAID_CLASS_COLORS", "K.4", "the colour of a name by class; guarded"),
    ("UI/Widgets/Tooltip.lua", "GameTooltip", "K.4", "the game's own tooltip, for items"),
    ("UI/Widgets/Tooltip.lua", ":SetItemByID", "K.4", "the game's own tooltip, for items; guarded"),
    ("UI/Widgets/Tooltip.lua", ":SetHyperlink", "K.4", "the game's own tooltip, for items; guarded"),
)


def longest(table, rel):
    """The value of `table` for the longest key that `rel` starts with, or None."""
    keys = [key for key in table if rel == key or key.endswith("/") and rel.startswith(key)]
    return table[max(keys, key=len)] if keys else None


def read(addon):
    """{file: its Names}, and the files that could not be read as problems."""
    names, problems = {}, []
    for rel in check_addon.addon_files(addon, (".lua",)):
        with open(os.path.join(addon, *rel.split("/")), encoding="utf-8") as f:
            text = f.read()
        try:
            names[rel] = lua_names.names_of(text)
        except lua_names.LuaSyntaxError as e:
            problems.append(f"{rel}: not read: {e}")
    return names, problems


def homes(names, problems, places, shared):
    """{name of ns: the place that defines it}."""
    where = {}
    for rel, found in names.items():
        for name, line in found.defines.items():
            place = longest(places, rel)
            if place:
                where.setdefault(name, []).append((LAYERS.index(place[0]), place, rel, line))
    for name, files in where.items():
        files.sort()
        if name not in shared and len({place for _, place, _, _ in files}) > 1:
            problems.append(f"ns.{name} is defined in different places: " + ", ".join(rel for _, _, rel, _ in files))
    return {name: files[0][1] for name, files in where.items()}


def broken_rules(names, home, problems, places, pure, doors):
    """{(file, name): (line, what is wrong)}: what EXCEPTIONS may allow. What it may not is added to `problems`."""
    broken = {}
    for rel, found in names.items():
        place = longest(places, rel)
        if not place:
            problems.append(f"{rel}: PLACES of tools/check_layers.py does not say its layer")
            continue
        for line, why in found.unplaced:
            problems.append(f"{rel}:{line}: {why}: the check of the layers cannot follow it")
        layer = LAYERS.index(place[0])
        allowed = longest(pure, rel)
        for name, line in found.uses.items():
            its = home.get(name)
            if not its:
                problems.append(f"{rel}:{line}: no file defines ns.{name}")
            elif its != place and LAYERS.index(its[0]) >= layer:
                broken[rel, "ns." + name] = (line, f"{place[0]} ({place[1]}) may not use ns.{name} of {its[0]} ({its[1]})")
            elif allowed is not None and name not in allowed and name not in found.defines:
                broken[rel, "ns." + name] = (line, f"a pure file: it may not use ns.{name}")
        if allowed is not None:
            for name, line in found.libraries.items():
                if name in allowed:
                    continue
                broken[rel, name] = (line, f"a pure file: it may not use the library {name}")
        door = longest(doors, rel) or ()
        if door is ANY:
            continue
        for name, line in found.globals.items():
            if name in LUA or name in door or name == "LibStub" or name in DRAWING and place[0] in DRAWS:
                continue
            broken[rel, name] = (line, f"{name} is a name of the game: it goes through Compat")
        for name, line in found.safe.items():
            if name in SAFE_CALLS and "Safe." + name not in door:
                broken[rel, "Safe." + name] = (line, f"Safe.{name} calls the game: it goes through Compat")
        for name, line in found.methods.items():
            if name in METHODS:
                broken[rel, ":" + name] = (line, f":{name}() is a call to the game ({METHODS[name]}): it goes through Compat")
    return broken


def check_layers(names, problems, places=PLACES, shared=SHARED, pure=PURE, doors=DOORS, exceptions=EXCEPTIONS):
    found = []
    home = homes(names, found, places, shared)
    broken = broken_rules(names, home, found, places, pure, doors)
    listed = {}
    for entry in exceptions:
        rel, name, step, reason = entry
        if (rel, name) in listed:
            found.append(f"EXCEPTIONS has {rel}, {name} twice")
        if not step or not reason:
            found.append(f"EXCEPTIONS: {rel}, {name} needs its step and its reason")
        listed[rel, name] = entry
    for (rel, name), (line, what) in broken.items():
        if (rel, name) not in listed:
            found.append(f"{rel}:{line}: {what}")
    for rel, name in listed:
        if (rel, name) not in broken:
            found.append(f"EXCEPTIONS: {rel} no longer needs {name}: take the line away")
    problems.extend("layers: " + p for p in found)


# --- self-test ----------------------------------------------------------------------------------------------------

HEAD = "local ADDON, ns = ...\n"
GOOD = {
    "Core/Bus.lua": HEAD + "ns.Bus = {}\nns.modules = ns.modules or {}\nns.modules.Bus = ns.Bus\n",
    "Core/Compat/Common.lua": HEAD + "ns.Compat = { Name = function() return UnitName('player') end }\n",
    "Data/Rules.lua": HEAD + "ns.Rules = ns.Rules or {}\n",
    "Domain/Ledger.lua": HEAD + "ns.Rules = ns.Rules or {}\nlocal Bus = ns.Bus\nns.Ledger = { rules = ns.Rules, bus = Bus }\n",
    "Trackers/A.lua": HEAD + "ns.Trackers = { ns.Ledger, ns.Compat }\n",
    "Network/Net.lua": HEAD + "ns.Net = { ns.Ledger }   -- ns.Trackers\n",
    "UI/Theme.lua": HEAD + "ns.Theme = CreateFrame('Frame', nil, UIParent)\n",
    "UI/Page.lua": HEAD + "ns.Page = { ns.Theme, ns.Net }\nlocal tip = GameTooltip\n",
    "Badges/Mark.lua": HEAD + "ns.Mark = 'ns.Page'\n",
}


def self_test(problems):
    """A good addon passes; a name that goes up, and every other break of a rule, is found."""
    rules = {"places": PLACES, "shared": ("Rules",), "pure": {"Data/": ("Rules",)}, "doors": {"Core/Compat/": ANY},
             "exceptions": (("UI/Page.lua", "GameTooltip", "K.4", "its own tooltip"),)}

    def run(changes=None, **other):
        found = []
        sources = {**GOOD, **(changes or {})}
        check_layers({rel: lua_names.names_of(text) for rel, text in sources.items()}, found, **{**rules, **other})
        return found

    good = run()
    if good:
        problems.append(f"tools/check_layers.py: the good test addon was refused: {good}")
    parts = run({"Core/Compat/Units.lua": HEAD + "ns.Compat.Level = function() return UnitLevel('player') end\n"})
    if parts:
        problems.append(f"tools/check_layers.py: a folder that is a door was refused: {parts}")
    add = {rel: (lambda code, rel=rel: {rel: GOOD[rel] + code}) for rel in GOOD}
    cases = {
        "a name that goes up": (run(add["Domain/Ledger.lua"]("ns.Page.Open()\n")), "Domain (domain) may not use ns.Page"),
        "a local copy of a higher name": (run(add["Core/Bus.lua"]("local L = ns.Ledger\n")), "Core (core) may not use ns.Ledger"),
        "a higher name through ns.modules": (run(add["Core/Bus.lua"]("local L = ns.modules.Ledger\n")), "may not use ns.Ledger"),
        "trackers that name the network": (run(add["Trackers/A.lua"]("ns.Net:Send()\n")), "Ears (trackers) may not use ns.Net"),
        "a badge that names a page": (run(add["Badges/Mark.lua"]("ns.Page.Open()\n")), "Seen (badges) may not use ns.Page"),
        "a name nobody defines": (run(add["UI/Page.lua"]("ns.Pagee.Open()\n")), "no file defines ns.Pagee"),
        "a name by value": (run(add["UI/Page.lua"]("local x = ns[tip]\n")), "cannot follow it"),
        "a file without a place": (run({"Extra/X.lua": HEAD}), "does not say its layer"),
        "a name of two places": (run(add["UI/Page.lua"]("ns.Ledger = {}\n")), "defined in different places"),
        "a pure file that names the bus": (run(add["Data/Rules.lua"]("local b = ns.Bus\n")), "a pure file: it may not use ns.Bus"),
        "a pure file with a library": (run(add["Data/Rules.lua"]("local a = LibStub('AceEvent-3.0')\n")), "the library AceEvent"),
        "a pure file that calls the game": (run(add["Data/Rules.lua"]("local S = LibStub('AzerothLib-Safe-1.0')\nS.Call('A')\n"),
                                                pure={"Data/": ("Rules", "AzerothLib-Safe-1.0")}), "Safe.Call calls the game"),
        "the game outside Compat": (run(add["Trackers/A.lua"]("local n = UnitName('player')\n")), "UnitName is a name of the game"),
        "the game by _G": (run(add["Trackers/A.lua"]("local n = _G.UnitName\n")), "UnitName is a name of the game"),
        "the game by Safe": (run(add["Trackers/A.lua"]("local S = LibStub('AzerothLib-Safe-1.0')\nS.Call('UnitName')\n")),
                             "Safe.Call calls the game"),
        "a frame made in the domain": (run(add["Domain/Ledger.lua"]("CreateFrame('Frame')\n")), "CreateFrame is a name of the game"),
        "a method a fight forbids": (run(add["UI/Page.lua"]("ns.Theme:SetAttribute('a', 1)\n")), "forbidden in a fight"),
        "an exception no longer needed": (run({"UI/Page.lua": HEAD + "ns.Page = {}\n"}), "no longer needs GameTooltip"),
        "an exception without a reason": (run(exceptions=(("UI/Page.lua", "GameTooltip", "K.4", ""),)), "its step and its reason"),
    }
    for label, (found, expect) in cases.items():
        if len(found) != 1 or expect not in found[0]:
            problems.append(f"tools/check_layers.py: {label} was not caught alone (got {found})")


def check(problems):
    lua_names.self_test(problems)
    self_test(problems)
    names, unread = read(ADDON)
    problems.extend("layers: " + p for p in unread)
    if not unread:
        check_layers(names, problems)


def show():
    names, _ = read(ADDON)
    for rel in sorted(names, key=lambda r: (LAYERS.index(longest(PLACES, r)[0]), longest(PLACES, r)[1], r)):
        layer, part = longest(PLACES, rel)
        uses = sorted(set(names[rel].uses) - set(names[rel].defines))
        print(f"{LAYERS.index(layer)} {layer:6} {part:12} {rel:32} {' '.join(uses)}")
    print()
    for step in sorted({e[2] for e in EXCEPTIONS}):
        mine = [e for e in EXCEPTIONS if e[2] == step]
        print(f"{step}: {len(mine)} exception(s)")
        for rel, name, _, reason in mine:
            print(f"  {rel}: {name} ({reason})")


def main(argv):
    if argv == ["--list"]:
        show()
        return 0
    if argv:
        sys.exit(__doc__)
    problems = []
    check(problems)
    for p in problems:
        print(p)
    print(f"Layer check: {len(problems)} problem(s), {len(EXCEPTIONS)} exception(s) listed.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
