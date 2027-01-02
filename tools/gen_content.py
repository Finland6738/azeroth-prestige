"""Turns a content export of the game into the content tables of AzerothPrestige/Data/ (SPEC-03 §7.12.8, SPEC-11 Q29,
Q33, Q34, risk R13). New in Azeroth Prestige (step M2.10; observed bosses and complete zones: step M2.13).

The export is the text that `/azp export content` writes into the copy window of a development build (Commands/Export.lua):
the owner runs it once in the game and pastes it into an issue. Nothing here comes from a third-party database: every
value is one the client gave. Usage:

  python -I -X utf8 tools/gen_content.py <export.txt> [<more exports> ...] [--dry-run]

Several exports (or several blocks in one file: one per profession window for the recipes, one per character for the
zones) are merged. Lines outside the blocks (the text of an issue, a ``` fence) are ignored. A block that is malformed,
cut, changed by hand (its count or its hash does not match) or of a newer format than this tool is refused, and nothing
is written. Format 2 (M2.13) adds the C line (the exporting character: a random export id and its level, never a name)
and the part "observed"; format 1 blocks are still read.

What it writes, between the `-- @content-begin` and `-- @content-end` lines of each Data file:
  * Encounters.lua (part "encounters"): an instance of the journal with its level and size from the LFG dungeons
    (l = the highest max level, at most 63; g = the LFG size, else 5 for a dungeon), its encounters in the journal's
    order as `bosses`, the last one as `last`, `optional` empty. An instance without a level, a raid without a size, or
    without encounters is left out and listed in the report: a hand entry (src = "obs") fills it.
  * Encounters.lua (part "observed", SPEC-11 Q33): the bosses a development build saw the player finish. An instance
    not in the table gets the kills of its longest observed run as `bosses` (in their order, the last one as `last`),
    its other observed bosses as `optional`, the level of observed_level() and g = its size (5 for a dungeon), all with
    src = "obs". An instance already in the table is kept: its observed bosses the table lacks are added to
    `encounters` only, and listed. An instance without a level, a raid without a size of 10, 20 or 40, or without a
    kill is left out and listed.
  * Zones.lua (part "zones"): a zone with its continent, its size and the explored areas of the exports (an area found
    in several zones goes to the one with the most points of the grid, then the lower id), only when zone_proof()
    proves it complete (SPEC-11 Q34): at least two characters (their C lines) have explored exactly all the areas any
    export shows there, one export comes from a new character (level 1), and the zone has an area that new character
    has not (a zone a new character sees explored, such as a starting zone, is not proven by it). Every zone left out
    is listed with the reason; so are the flight maps that are no continent of the table, and the flight nodes a new
    character lists as known (Trackers/Backfill.lua would import them).
  * Professions.lua (part "recipes"): the skill lines (sec = the slot after the first two) and the recipes, added to
    those already there (rs and rare are not given by the client, 🔍 I18: a hand entry gives them).
  * Quests.lua and Secrets.lua: no export part feeds them; their hand entries are checked and written back.
Every entry read from the export has src = "api". An entry with src = "obs" already in the file is a hand correction:
it is kept as it is and the export does not replace it. A table whose part is not in the export keeps its entries.
The `version` of a table rises by one when its content changes. The result is checked with the rules of
Tests/test_content.lua (types, ranges, references) before anything is written.

Also called by tools/check_docs.py (its self-test, with made-up data only) and by Tests/run_tests.py (the export of the
mock client in Tests/test_export.lua).
"""
import argparse
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "AzerothPrestige", "Data")

FORMAT = 2   # 1: M2.10; 2: M2.13, the C line and the part "observed"
HEADER = re.compile(r"^AZP-CONTENT (\d+)$")
END = re.compile(r"^END (\d+) (\d+)$")
PARTS = ("encounters", "observed", "zones", "recipes")
TABLES = ("Encounters", "Quests", "Zones", "Secrets", "Professions")
FIELDS = {   # the fields of each table, in the order they are written
    "Encounters": ("version", "instances", "encounters"),
    "Quests": ("version", "quests", "chains"),
    "Zones": ("version", "zones"),
    "Secrets": ("version", "list"),
    "Professions": ("version", "MAX_SKILL", "lines", "recipes"),
}
BEGIN_MARK, END_MARK = "-- @content-begin", "-- @content-end"
MAX_LEVEL, SIZES, PRIMARY_SLOTS = 63, (5, 10, 20, 40), 2
PROOF_CHARACTERS = 2       # SPEC-11 Q34: the characters that must have explored all the areas of a zone
NEW_CHARACTER_LEVEL = 1    # SPEC-11 Q34: an export of a character of this level shows what is explored by default


class ExportError(Exception):
    """A refused export."""


class LuaError(Exception):
    """A content block that cannot be read."""


# --- the hash of Core/Hash.lua (Hash.Fast) --------------------------------------------------------------------------

def fast_hash(text):
    """Hash.Fast of Core/Hash.lua: h = (h * 33 + byte) mod 4294967291 over the UTF-8 bytes, from 5381."""
    h = 5381
    for byte in text.encode("utf-8"):
        h = (h * 33 + byte) % 4294967291
    return h


# --- the export ---------------------------------------------------------------------------------------------------

def blocks(text):
    """The blocks of a pasted text: [(format, [body lines], line number of the header)]. Raises ExportError."""
    lines = [line.rstrip() for line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n")]
    out, i = [], 0
    while i < len(lines):
        m = HEADER.match(lines[i].strip())
        if not m:
            i += 1
            continue
        start, fmt = i + 1, int(m.group(1))
        if fmt > FORMAT:
            raise ExportError(f"line {start}: export format {fmt} is newer than this tool ({FORMAT}): update it")
        if fmt < 1:
            raise ExportError(f"line {start}: export format {fmt} is not known")
        body, j = [], i + 1
        while j < len(lines) and not END.match(lines[j].strip()):
            if HEADER.match(lines[j].strip()):
                raise ExportError(f"line {start}: the block has no END line (it was cut)")
            body.append(lines[j].strip())
            j += 1
        if j >= len(lines):
            raise ExportError(f"line {start}: the block has no END line (it was cut)")
        count, digest = (int(v) for v in END.match(lines[j].strip()).groups())
        if count != len(body):
            raise ExportError(f"line {start}: END says {count} lines, the block has {len(body)} (lines lost or added)")
        if digest != fast_hash("\n".join(body)):
            raise ExportError(f"line {start}: the hash does not match (the block was changed after the export)")
        out.append((fmt, body, start))
        i = j + 1
    if not out:
        raise ExportError("no export found: the text has no AZP-CONTENT line")
    return out


def number(value, where):
    try:
        v = float(value)
    except ValueError:
        raise ExportError(f"{where}: {value!r} is not a number") from None
    if v != v or v in (float("inf"), float("-inf")):
        raise ExportError(f"{where}: {value!r} is not a number")
    return int(v) if v == int(v) and "." not in value else v


def ident(value, where):
    v = number(value, where)
    if not isinstance(v, int) or v <= 0:
        raise ExportError(f"{where}: {value!r} is not an id")
    return v


# kind -> (the fields it must have, the fields it may have); every value is a number
KINDS = {
    "I": ({"j", "raid"}, set()),
    "E": ({"i", "n"}, set()),
    "L": ({"i", "min", "max"}, {"size"}),
    "Z": (set(), {"c", "w", "h"}),
    "A": ({"z", "x", "y"}, {"n"}),
    "P": ({"slot"}, {"rank", "max"}),
    "R": ({"p", "learned"}, set()),
    "C": (set(), {"level"}),
    "V": ({"raid"}, {"size", "min", "max"}),
    "O": ({"i", "kills", "wipes"}, {"bl"}),
}
LISTS = ("T", "S")   # <kind> <id> <id>,<id>,...: the flight nodes of a map, the kills of an instance's longest run


def parse(text):
    """The merged content of every block: {parts, client, rows: {kind: [row]}, notes: {source: count}, blocks}. A row
    is {"id", fields..., "name", "blk"} (blk = the index of its block); a T or S row is {"id", "nodes": [...], "blk"}.
    blocks[i] = {"fmt", "start", "parts", "char", "level"}: char and level come from the block's C line (None without
    one, as in format 1)."""
    out = {"parts": set(), "client": None, "rows": {k: [] for k in list(KINDS) + list(LISTS)}, "notes": {},
           "blocks": []}
    for blk, (fmt, body, start) in enumerate(blocks(text)):
        info = {"fmt": fmt, "start": start, "parts": set(), "char": None, "level": None}
        out["blocks"].append(info)
        for offset, line in enumerate(body):
            where = f"line {start + offset + 1}"
            if not line or line.startswith("#"):
                continue
            content, _, name = line.partition(" # ")
            words = content.split()
            kind = words[0]
            if kind == "client":
                out["client"] = " ".join(words[1:])
            elif kind == "part":
                if len(words) != 2 or words[1] not in PARTS:
                    raise ExportError(f"{where}: unknown part {' '.join(words[1:])!r}")
                out["parts"].add(words[1])
                info["parts"].add(words[1])
            elif kind == "N":
                if len(words) != 3:
                    raise ExportError(f"{where}: a note needs a source and a count")
                count = number(words[2], where)
                if not isinstance(count, int) or count < 0:
                    raise ExportError(f"{where}: {words[2]!r} is not a count")
                out["notes"][words[1]] = out["notes"].get(words[1], 0) + count
            elif kind in LISTS:
                if len(words) != 3:
                    raise ExportError(f"{where}: a {kind} line needs an id and a list of ids")
                out["rows"][kind].append({"id": ident(words[1], where), "blk": blk,
                                          "nodes": [ident(n, where) for n in words[2].split(",")]})
            elif kind in KINDS:
                if len(words) < 2:
                    raise ExportError(f"{where}: a {kind} line needs an id")
                row = {"id": ident(words[1], where)}
                for word in words[2:]:
                    key, eq, value = word.partition("=")
                    if not eq or key in row:
                        raise ExportError(f"{where}: bad field {word!r}")
                    row[key] = number(value, where)
                need, may = KINDS[kind]
                if not need <= set(row) - {"id"} or not set(row) - {"id"} <= need | may:
                    raise ExportError(f"{where}: a {kind} line needs {sorted(need)} and may have {sorted(may)}")
                row["name"] = name.strip() or None
                row["blk"] = blk
                if kind == "C":
                    if info["char"] is not None:
                        raise ExportError(f"{where}: a block has one C line")
                    info["char"], info["level"] = row["id"], row.get("level")
                out["rows"][kind].append(row)
            else:
                raise ExportError(f"{where}: unknown line kind {kind!r}")
    return out


# --- a small reader of the Lua content blocks ---------------------------------------------------------------------

TOKEN = re.compile(r"""\s+|--\[(=*)\[.*?\]\1\]|--[^\n]*|(?P<str>"(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')"""
                   r"""|(?P<num>-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)|(?P<name>[A-Za-z_][A-Za-z0-9_]*)|(?P<op>[{}\[\]=,;().])""",
                   re.S)
ESCAPES = {"n": "\n", "t": "\t", "\\": "\\", '"': '"', "'": "'"}


def tokens(text):
    pos, out = 0, []
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m:
            raise LuaError(f"cannot read {text[pos:pos + 20]!r}")
        pos = m.end()
        if m.group("str"):
            raw = m.group("str")[1:-1]
            out.append(("str", re.sub(r"\\(.)", lambda e: ESCAPES.get(e.group(1), e.group(1)), raw)))
        elif m.group("num"):
            v = float(m.group("num"))
            out.append(("num", int(v) if v == int(v) and "." not in m.group("num") and "e" not in m.group("num").lower() else v))
        elif m.group("name"):
            out.append(("name", m.group("name")))
        elif m.group("op"):
            out.append(("op", m.group("op")))
    return out


def lua_value(toks, i):
    kind, value = toks[i]
    if kind in ("str", "num"):
        return value, i + 1
    if kind == "name" and value in ("true", "false"):
        return value == "true", i + 1
    if kind == "name" and value == "nil":
        return None, i + 1
    if (kind, value) != ("op", "{"):
        raise LuaError(f"unexpected {value!r}")
    i += 1
    table, n = {}, 0
    while toks[i] != ("op", "}"):
        if toks[i] == ("op", "["):
            key, i = lua_value(toks, i + 1)
            if toks[i] != ("op", "]") or toks[i + 1] != ("op", "="):
                raise LuaError("bad [key] =")
            table[key], i = lua_value(toks, i + 2)
        elif toks[i][0] == "name" and toks[i + 1] == ("op", "="):
            table[toks[i][1]], i = lua_value(toks, i + 2)
        else:
            n += 1
            table[n], i = lua_value(toks, i)
        if toks[i] in (("op", ","), ("op", ";")):
            i += 1
        elif toks[i] != ("op", "}"):
            raise LuaError(f"expected , or }} and found {toks[i][1]!r}")
    if n and set(table) == set(range(1, n + 1)):
        return [table[k] for k in range(1, n + 1)], i + 1
    if not table:
        return [], i + 1   # an empty table: a list or a map, its reader decides
    return table, i + 1


def split_block(source, name):
    """(before, block, after) of a Data file around its content markers. Raises LuaError."""
    begin, end = source.find(BEGIN_MARK), source.find(END_MARK)
    if begin < 0 or end < begin:
        raise LuaError(f"Data/{name}.lua has no {BEGIN_MARK} ... {END_MARK} block")
    after = source.index("\n", end) + 1 if "\n" in source[end:] else len(source)
    return source[:begin], source[begin:after], source[after:]


def read_block(source, name):
    """The data of the content block of a Data file: {field: value}."""
    _, block, _ = split_block(source, name)
    toks = tokens(block)
    if toks[:4] != [("name", name), ("op", "."), ("name", "Set"), ("op", "(")]:
        raise LuaError(f"Data/{name}.lua: the content block must be {name}.Set({{ ... }})")
    data, i = lua_value(toks, 4)
    if data == []:
        data = {}
    if toks[i:] != [("op", ")")] or not isinstance(data, dict):
        raise LuaError(f"Data/{name}.lua: the content block must hold one table")
    return data


# --- writing Lua ---------------------------------------------------------------------------------------------------

def lua(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        text = f"{value:.4f}".rstrip("0").rstrip(".")
        return text if text not in ("", "-0") else "0"
    if isinstance(value, str):
        return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    if isinstance(value, list):
        return "{}" if not value else "{ " + ", ".join(lua(v) for v in value) + " }"
    if isinstance(value, dict):
        if not value:
            return "{}"
        return "{ " + ", ".join(f"{key(k)} = {lua(v)}" for k, v in ordered(value)) + " }"
    raise TypeError(f"cannot write {value!r}")


ORDER = ("id", "a", "i", "c", "m", "l", "g", "raid", "last", "bosses", "optional", "w", "h", "x", "y", "r", "v", "e", "rp",
         "q", "areas", "rs", "rare", "sec", "src")


def ordered(table):
    rank = {k: n for n, k in enumerate(ORDER)}
    return sorted(table.items(), key=lambda kv: (rank.get(kv[0], len(ORDER)), str(kv[0])))


def key(k):
    if isinstance(k, str) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k):
        return k
    return f"[{lua(k)}]"


def comment(name):
    name = re.sub(r"[\x00-\x1f]", " ", name or "").strip()
    return f"   -- {name}" if name else ""


def render(name, data, names):
    """The content block of a table. names: {(field, key): name} for the comments."""
    out = [f"{BEGIN_MARK}: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with",
           '-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".',
           f"{name}.Set({{"]
    for field in FIELDS[name]:
        value = data.get(field)
        if not isinstance(value, (dict, list)):
            out.append(f"\t{field} = {lua(value)},")
            continue
        if not value:
            out.append(f"\t{field} = {{}},")
            continue
        out.append(f"\t{field} = {{")
        items = list(enumerate(value, 1)) if isinstance(value, list) else sorted(value.items(), key=lambda kv: (str(type(kv[0])), kv[0]))
        for k, v in items:
            label = names.get((field, v.get("id") if isinstance(value, list) else k), "") if isinstance(v, dict) else ""
            prefix = "" if isinstance(value, list) else f"{key(k)} = "
            out.append(f"\t\t{prefix}{lua(v)},{comment(label)}")
        out.append("\t},")
    out.append("})")
    out.append(END_MARK)
    return "\n".join(out) + "\n"


# --- the checks of Tests/test_content.lua -------------------------------------------------------------------------

def is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def is_id(v):
    return is_int(v) and v > 0


def in_range(v, lo, hi):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and lo <= v <= hi


def is_level(v):
    return is_int(v) and 1 <= v <= MAX_LEVEL


ID_RE = re.compile(r"^[A-Za-z0-9_]{1,16}$")


def validate(t):
    """The problems of the five tables, as English lines (the rules of Tests/test_content.lua)."""
    out = []
    bad = out.append

    def src(where, v):
        if v not in ("api", "obs"):
            bad(f"{where}: src {v!r}")

    enc = t["Encounters"]
    if not is_id(enc.get("version")):
        bad("encounters: version")
    owner = {}
    instances, encounters = enc.get("instances") or {}, enc.get("encounters") or {}
    for iid, inst in instances.items():
        w = f"instance {iid}"
        if not is_id(iid):
            bad(f"{w}: id")
        if not is_level(inst.get("l")):
            bad(f"{w}: l")
        if inst.get("g") not in SIZES:
            bad(f"{w}: g")
        if not isinstance(inst.get("raid"), bool):
            bad(f"{w}: raid")
        if not isinstance(inst.get("bosses"), list) or not inst["bosses"]:
            bad(f"{w}: bosses")
        src(w, inst.get("src"))
        listed = set()
        for boss in list(inst.get("bosses") or []) + list(inst.get("optional") or []):
            if owner.get(boss, iid) != iid:
                bad(f"boss {boss}: in two instances")
            if boss in listed:
                bad(f"{w}: boss {boss} twice")
            owner[boss] = iid
            listed.add(boss)
            if (encounters.get(boss) or {}).get("i") != iid:
                bad(f"{w}: boss {boss} does not belong to it")
        if inst.get("last") not in (inst.get("bosses") or []):
            bad(f"{w}: last is not one of its bosses")
    for eid, e in encounters.items():
        w = f"encounter {eid}"
        if not is_id(eid):
            bad(f"{w}: id")
        if e.get("i") not in instances:
            bad(f"{w}: instance {e.get('i')} unknown")
        if e.get("l") is not None and not is_level(e.get("l")):
            bad(f"{w}: l")
        src(w, e.get("src"))

    q = t["Quests"]
    if not is_id(q.get("version")):
        bad("quests: version")
    for qid, entry in (q.get("quests") or {}).items():
        w = f"quest {qid}"
        if not is_id(qid):
            bad(f"{w}: id")
        if entry.get("l") is not None and not is_level(entry["l"]):
            bad(f"{w}: l")
        for flag in ("e", "rp"):
            if entry.get(flag) is not None and not isinstance(entry[flag], bool):
                bad(f"{w}: {flag}")
        src(w, entry.get("src"))
    for cid, chain in (q.get("chains") or {}).items():
        w = f"chain {cid}"
        if not isinstance(cid, str) or not ID_RE.match(cid):
            bad(f"{w}: id")
        if not (is_int(chain.get("v")) and 500 <= chain["v"] <= 2000):
            bad(f"{w}: v")
        quests = chain.get("q")
        if not isinstance(quests, list) or not quests or len(set(quests)) != len(quests) \
                or not all(is_id(x) for x in quests):
            bad(f"{w}: q")
        src(w, chain.get("src"))

    z = t["Zones"]
    if not is_id(z.get("version")):
        bad("zones: version")
    area_owner = {}
    for mid, zone in (z.get("zones") or {}).items():
        w = f"zone {mid}"
        if not is_id(mid):
            bad(f"{w}: id")
        if not is_id(zone.get("c")) or zone.get("c") == mid:
            bad(f"{w}: c")
        if not (in_range(zone.get("w"), 1e-9, 1e9) and in_range(zone.get("h"), 1e-9, 1e9)):
            bad(f"{w}: w, h")
        areas = zone.get("areas")
        if not isinstance(areas, list) or not areas:
            bad(f"{w}: areas")
        for area in areas or []:
            if not is_id(area.get("a")):
                bad(f"{w}: area id")
            if not (in_range(area.get("x"), 0, 1) and in_range(area.get("y"), 0, 1)):
                bad(f"{w}: area {area.get('a')} point")
            if area.get("a") in area_owner:
                bad(f"area {area.get('a')}: in two zones")
            area_owner[area.get("a")] = mid
        src(w, zone.get("src"))

    s = t["Secrets"]
    if not is_id(s.get("version")):
        bad("secrets: version")
    ids = set()
    for n, secret in enumerate(s.get("list") or [], 1):
        w = f"secret {secret.get('id', n)}"
        if not isinstance(secret.get("id"), str) or not ID_RE.match(secret["id"]):
            bad(f"{w}: id")
        if secret.get("id") in ids:
            bad(f"{w}: id twice")
        ids.add(secret.get("id"))
        if not is_id(secret.get("m")):
            bad(f"{w}: m")
        if not (in_range(secret.get("x"), 0, 1) and in_range(secret.get("y"), 0, 1)):
            bad(f"{w}: point")
        if not in_range(secret.get("r"), 5, 50):
            bad(f"{w}: r")
        if not (is_int(secret.get("v")) and 100 <= secret["v"] <= 500):
            bad(f"{w}: v")
        src(w, secret.get("src"))

    p = t["Professions"]
    if not is_id(p.get("version")):
        bad("professions: version")
    if not (is_int(p.get("MAX_SKILL")) and 1 <= p["MAX_SKILL"] <= 300):
        bad("professions: MAX_SKILL")
    for lid, line in (p.get("lines") or {}).items():
        if not is_id(lid) or not isinstance(line.get("sec"), bool):
            bad(f"skill line {lid}")
    for rid, recipe in (p.get("recipes") or {}).items():
        w = f"recipe {rid}"
        if not is_id(rid):
            bad(f"{w}: id")
        if recipe.get("rs") is not None and not (is_int(recipe["rs"]) and 1 <= recipe["rs"] <= 300):
            bad(f"{w}: rs")
        if recipe.get("rare") is not None and not isinstance(recipe["rare"], bool):
            bad(f"{w}: rare")
        src(w, recipe.get("src"))
    return out


# --- building the tables -------------------------------------------------------------------------------------------

def is_obs(entry):
    return isinstance(entry, dict) and entry.get("src") == "obs"


def hand(table):
    """The hand entries (src = "obs") of a keyed table."""
    return {k: v for k, v in (table or {}).items() if is_obs(v)}


def build_encounters(current, export, report, names):
    instances, encounters = hand(current.get("instances")), hand(current.get("encounters"))
    rows = export["rows"]
    levels = {}   # instanceID -> (max, size) of the LFG dungeon with the highest max level
    for row in rows["L"]:
        best = levels.get(row["i"])
        if best is None or row["max"] > best[0]:
            levels[row["i"]] = (row["max"], row.get("size"))
    by_instance = {}
    for row in sorted(rows["E"], key=lambda r: (r["i"], r["n"], r["id"])):
        by_instance.setdefault(row["i"], []).append(row)
    owner = {}
    for eid, e in encounters.items():
        owner[eid] = e.get("i")
    for iid, inst in instances.items():
        for boss in list(inst.get("bosses") or []) + list(inst.get("optional") or []):
            owner.setdefault(boss, iid)
    for row in sorted(rows["I"], key=lambda r: r["id"]):
        iid, raid = row["id"], row["raid"] == 1
        names[("instances", iid)] = row["name"]
        if iid in instances:   # a hand entry: only the encounters the hand did not write come from the export
            for e in by_instance.get(iid, []):
                if e["id"] not in encounters and owner.get(e["id"]) == iid:
                    encounters[e["id"]] = {"i": iid, "src": "api"}
                    names[("encounters", e["id"])] = e["name"]
            continue
        level, size = levels.get(iid, (None, None))
        if size not in SIZES:
            size = None if raid else 5
        bosses = [e for e in by_instance.get(iid, []) if owner.get(e["id"], iid) == iid]
        missing = [what for what, ok in (("level", level is not None), ("size", size is not None),
                                         ("encounters", bool(bosses))) if not ok]
        if missing:
            report.append(f"instance {iid} ({row['name'] or 'no name'}) left out, it has no {' and no '.join(missing)}: "
                          f"add it by hand with src = \"obs\"")
            continue
        ids = []
        for e in bosses:
            if e["id"] in ids:
                continue
            ids.append(e["id"])
            owner[e["id"]] = iid
            if e["id"] not in encounters:
                encounters[e["id"]] = {"i": iid, "src": "api"}
                names[("encounters", e["id"])] = e["name"]
        instances[iid] = {"l": min(level, MAX_LEVEL), "g": size, "raid": raid, "last": ids[-1], "bosses": ids,
                          "optional": [], "src": "api"}
    return {"version": current.get("version", 1), "instances": instances, "encounters": encounters}


def zone_proof(export):
    """SPEC-11 Q34, its one place: the zones the exports prove complete. Returns ({uiMapID: the set of its areas},
    {uiMapID: why it is not proven}). The client never says how many areas a zone has, so a zone is complete only when
    every check holds:
      1. at least PROOF_CHARACTERS characters (told apart by the export id of their C line; a block without one, as in
         format 1, proves nothing) of a level above NEW_CHARACTER_LEVEL have explored exactly all the areas that any
         export shows on the zone (the same character exported twice counts once, with the areas of both);
      2. one export comes from a new character (level NEW_CHARACTER_LEVEL): it shows what the client marks explored
         without a visit;
      3. the zone has an area that the new characters have not: a zone they already see explored (a starting zone,
         Moonglade) is not proven by what they see."""
    blocks = export["blocks"]
    union, explorers, default = {}, {}, {}
    for row in export["rows"]["A"]:
        zone, area, info = row["z"], row["id"], blocks[row["blk"]]
        union.setdefault(zone, set()).add(area)
        if info["char"] is None or info["level"] is None:
            continue
        if info["level"] == NEW_CHARACTER_LEVEL:
            default.setdefault(zone, set()).add(area)
        elif info["level"] > NEW_CHARACTER_LEVEL:
            explorers.setdefault(zone, {}).setdefault(info["char"], set()).add(area)
    baseline = any(b["char"] is not None and b["level"] == NEW_CHARACTER_LEVEL and "zones" in b["parts"]
                   for b in blocks)
    proven, why = {}, {}
    for zone in sorted({row["id"] for row in export["rows"]["Z"]}):
        areas = union.get(zone, set())
        if not areas:
            why[zone] = "no export has explored areas there"
            continue
        full = [c for c, seen in explorers.get(zone, {}).items() if seen == areas]
        if len(full) < PROOF_CHARACTERS:
            why[zone] = (f"{len(full)} character(s) explored all its {len(areas)} known areas, "
                         f"{PROOF_CHARACTERS} are needed")
        elif not baseline:
            why[zone] = (f"no export from a new character (level {NEW_CHARACTER_LEVEL}): the areas explored by "
                         "default are not known")
        elif areas <= default.get(zone, set()):
            why[zone] = "a new character already has all its areas: they look explored by default"
        else:
            proven[zone] = areas
    return proven, why


def build_zones(current, export, report, names):
    zones = hand(current.get("zones"))
    taken = {a.get("a") for z in zones.values() for a in z.get("areas") or []}
    best = {}   # areaID -> the A row with the most hits
    for row in export["rows"]["A"]:
        old = best.get(row["id"])
        if old is None or (row.get("n", 0), -row["z"]) > (old.get("n", 0), -old["z"]):
            best[row["id"]] = row
    areas = {}
    for row in best.values():
        if row["id"] not in taken and 0 <= row["x"] <= 1 and 0 <= row["y"] <= 1:
            areas.setdefault(row["z"], []).append(row)
    proven, why = zone_proof(export)
    rows = {}   # uiMapID -> its Z row, the fields of every block merged (the first value of each wins)
    for row in export["rows"]["Z"]:
        merged = rows.setdefault(row["id"], {})
        for k, v in row.items():
            if merged.get(k) is None:
                merged[k] = v
    for mid in sorted(rows):
        row = rows[mid]
        names[("zones", mid)] = row["name"]
        if mid in zones:
            continue
        mine = sorted(areas.get(mid, []), key=lambda r: r["id"])
        missing = [what for what, ok in (("continent", is_id(row.get("c")) and row.get("c") != mid),
                                         ("size", row.get("w", 0) > 0 and row.get("h", 0) > 0),
                                         ("explored areas", bool(mine))) if not ok]
        if missing:
            report.append(f"zone {mid} ({row['name'] or 'no name'}) left out, it has no {' and no '.join(missing)}")
            continue
        if mid not in proven:
            report.append(f"zone {mid} ({row['name'] or 'no name'}) left out, not proven complete: {why[mid]}")
            continue
        zones[mid] = {"c": row["c"], "w": row["w"], "h": row["h"], "src": "api",
                      "areas": [{"a": a["id"], "x": round(float(a["x"]), 4), "y": round(float(a["y"]), 4)}
                                for a in mine]}
    anonymous = sum(1 for b in export["blocks"] if "zones" in b["parts"] and b["char"] is None)
    if anonymous:
        report.append(f"{anonymous} zones block(s) without a C line (format 1): they prove no zone, export zones again "
                      "with this version")
    flights(zones, export, report)
    return {"version": current.get("version", 1), "zones": zones}


def flights(zones, export, report):
    """The checks of the T lines (no table holds flight nodes): the maps that are not the continent of a zone in the
    table, and the nodes a new character lists as known, which Trackers/Backfill.lua would award as PAT_FLIGHT."""
    continents = {z.get("c") for z in zones.values()}
    maps = sorted({row["id"] for row in export["rows"]["T"]})
    unknown = [m for m in maps if m not in continents]
    if unknown:
        report.append(f"flight nodes of map(s) {', '.join(map(str, unknown))} not checked: no zone in the table is on "
                      "that continent")
    for row in export["rows"]["T"]:
        info = export["blocks"][row["blk"]]
        if info["char"] is not None and info["level"] == NEW_CHARACTER_LEVEL and row["nodes"]:
            report.append(f"WARNING: a new character lists {len(row['nodes'])} flight nodes of map {row['id']} as "
                          "known: the client's known nodes (C_TaxiMap.GetTaxiNodesForMap) are not trustworthy, and "
                          "Trackers/Backfill.lua imports PAT_FLIGHT from them on every continent of Data/Zones.lua")


def observed_level(run, levels, instance):
    """SPEC-11 Q33 (a), its one place: the level of an instance built from observed runs. run = its bosses in kill
    order, levels = {encounterID: the highest boss-unit level read in its kills}, instance = its V row. The level of
    the last boss of the run, else the highest of its bosses, else the highest level of its LFG dungeon (max); at most
    MAX_LEVEL; None when nothing gives one. A boss whose own level differs keeps it in its encounter entry."""
    level = levels.get(run[-1]) if run else None
    if level is None:
        level = max((levels[e] for e in run if e in levels), default=None)
    if level is None and is_id(instance.get("max")):
        level = instance["max"]
    return min(level, MAX_LEVEL) if level is not None else None


def build_observed(table, export, report, names):
    """Adds the observed bosses (part "observed") to the Encounters table `table` (see the docstring at the top)."""
    instances, encounters = dict(table.get("instances") or {}), dict(table.get("encounters") or {})
    rows = export["rows"]
    visits, bosses, runs = {}, {}, {}
    for row in rows["V"]:   # a later block (the observations grow) gives the fields it has
        visits.setdefault(row["id"], {}).update({k: v for k, v in row.items() if v is not None})
    for row in rows["O"]:   # the row with the most kills and wipes is the newest
        old = bosses.get(row["id"])
        if old is None or row["kills"] + row["wipes"] > old["kills"] + old["wipes"]:
            bosses[row["id"]] = row
    for row in rows["S"]:
        if len(row["nodes"]) > len(runs.get(row["id"], [])):
            runs[row["id"]] = row["nodes"]
    owner = {eid: e.get("i") for eid, e in encounters.items()}
    for iid, inst in instances.items():
        for boss in list(inst.get("bosses") or []) + list(inst.get("optional") or []):
            owner.setdefault(boss, iid)
    for iid in sorted(visits):
        visit = visits[iid]
        label = f"instance {iid} ({visit.get('name') or 'no name'})"
        names[("instances", iid)] = visit.get("name")
        mine = []
        for o in sorted((o for o in bosses.values() if o["i"] == iid), key=lambda o: o["id"]):
            names[("encounters", o["id"])] = o["name"]
            if owner.get(o["id"], iid) != iid:
                report.append(f"observed boss {o['id']} ({o['name'] or 'no name'}) left out: the table has it in "
                              f"instance {owner[o['id']]}")
            else:
                mine.append(o)
        levels = {o["id"]: o["bl"] for o in mine if is_level(o.get("bl"))}

        def entry(eid, level=None):
            out = {"i": iid, "src": "obs"}
            if eid in levels and levels[eid] != level:
                out["l"] = levels[eid]
            return out

        if iid in instances:
            new = [o["id"] for o in mine if o["id"] not in encounters]
            for eid in new:
                encounters[eid] = entry(eid)
                owner[eid] = iid
            if new:
                report.append(f"{label} is already in the table: observed boss(es) {', '.join(map(str, new))} added to "
                              "its encounters only; add them by hand to bosses or optional")
            continue
        ids = {o["id"] for o in mine}
        run = []
        for eid in runs.get(iid, []):
            if eid in ids and eid not in run:
                run.append(eid)
        raid = visit.get("raid") == 1
        size = visit.get("size") if raid else 5
        if size not in SIZES:
            size = None
        level = observed_level(run, levels, visit)
        missing = [what for what, ok in (("level", level is not None), ("size of 10, 20 or 40", size is not None),
                                         ("kill in a run", bool(run))) if not ok]
        if missing:
            report.append(f"{label} left out, it has no {' and no '.join(missing)}: play it again or add it by hand "
                          "with src = \"obs\"")
            continue
        optional = sorted(ids - set(run))
        instances[iid] = {"l": level, "g": size, "raid": raid, "last": run[-1], "bosses": run, "optional": optional,
                          "src": "obs"}
        for eid in run + optional:
            encounters[eid] = entry(eid, level)
            owner[eid] = iid
        report.append(f"{label} from observed runs: level {level}, {len(run)} bosses in its longest run (the last "
                      f"{run[-1]}), {len(optional)} optional: check it against the game")
    return {"version": table.get("version", 1), "instances": instances, "encounters": encounters}


def build_professions(current, export, report, names):
    lines = dict(current.get("lines") or {})
    for row in export["rows"]["P"]:
        if row["id"] not in lines:
            lines[row["id"]] = {"sec": row["slot"] > PRIMARY_SLOTS}
    recipes = dict(current.get("recipes") or {})
    for row in sorted(export["rows"]["R"], key=lambda r: r["id"]):
        if row["id"] not in recipes:
            recipes[row["id"]] = {"src": "api"}
        names[("recipes", row["id"])] = row["name"]
    return {"version": current.get("version", 1), "MAX_SKILL": current.get("MAX_SKILL", 300), "lines": lines,
            "recipes": recipes}


def normalize(name, data):
    """A table read from a Data file with every field present (an empty Lua table reads as {})."""
    out = {}
    for field in FIELDS[name]:
        value = data.get(field)
        if field == "version":
            out[field] = value if value is not None else 1
        elif field == "MAX_SKILL":
            out[field] = value if value is not None else 300
        elif field == "list":
            out[field] = list(value.values()) if isinstance(value, dict) and value else (value or [])
        else:
            out[field] = value if isinstance(value, dict) else ({} if not value else dict(enumerate(value, 1)))
    return out


def generate(export_text, sources):
    """The new Data sources: ({name: source}, report lines, the parsed export). sources: {name: the current source of
    Data/<name>.lua}. Only the files whose content changed are in the result. Raises ExportError or LuaError."""
    export = parse(export_text)
    current = {name: normalize(name, read_block(sources[name], name)) for name in TABLES}
    report, names = [], {}
    new = {name: dict(current[name]) for name in TABLES}
    if "encounters" in export["parts"]:
        new["Encounters"] = build_encounters(current["Encounters"], export, report, names)
    if "observed" in export["parts"]:
        new["Encounters"] = build_observed(new["Encounters"], export, report, names)
    if "zones" in export["parts"]:
        new["Zones"] = build_zones(current["Zones"], export, report, names)
    if "recipes" in export["parts"]:
        new["Professions"] = build_professions(current["Professions"], export, report, names)
    problems = validate(new)
    if problems:
        raise ExportError("the tables would break the content rules:\n  " + "\n  ".join(problems))
    out = {}
    for name in TABLES:
        old = {k: v for k, v in current[name].items() if k != "version"}
        changed = {k: v for k, v in new[name].items() if k != "version"} != old
        if changed:
            new[name]["version"] = current[name]["version"] + 1
        before, block, after = split_block(sources[name], name)
        text = before + render(name, new[name], names) + after
        if text != sources[name]:
            out[name] = text
    head = [f"export of {export['client'] or 'an unknown client'}, parts: {', '.join(sorted(export['parts']))}"]
    for kind, label in (("C", "character lines"), ("I", "instances"), ("E", "encounters"), ("L", "LFG dungeons"),
                        ("V", "instances with observed bosses"), ("O", "observed bosses"), ("Z", "zones"),
                        ("A", "areas"), ("T", "flight maps (not used by any table)"), ("P", "professions"),
                        ("R", "recipes")):
        if export["rows"][kind]:
            head.append(f"read {len(export['rows'][kind])} {label}")
    if export["notes"].get("skipped"):
        head.append(f"the client left out {export['notes']['skipped']} entries (secret or unreadable values)")
    return out, head + report, export


# --- command line ----------------------------------------------------------------------------------------------------

def read_sources(data_dir):
    out = {}
    for name in TABLES:
        with open(os.path.join(data_dir, name + ".lua"), encoding="utf-8", newline="") as f:
            out[name] = f.read()
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("exports", nargs="+", help="text files holding the pasted export")
    ap.add_argument("--data", default=DATA, help="the Data folder of the addon")
    ap.add_argument("--dry-run", action="store_true", help="print what would change, write nothing")
    args = ap.parse_args(argv)
    text = ""
    for path in args.exports:
        with open(path, encoding="utf-8-sig") as f:
            text += f.read() + "\n"
    try:
        out, report, _ = generate(text, read_sources(args.data))
    except (ExportError, LuaError) as e:
        print(f"refused: {e}")
        return 1
    for line in report:
        print(line)
    for name, source in out.items():
        print(f"{'would write' if args.dry_run else 'writes'} Data/{name}.lua")
        if not args.dry_run:
            with open(os.path.join(args.data, name + ".lua"), "w", encoding="utf-8", newline="") as f:
                f.write(source)
    if not out:
        print("nothing changes")
    return 0


# --- self-test (called by check_docs.py), made-up data only --------------------------------------------------------

def sample_export(lines, fmt=FORMAT):
    """A block around made-up body lines, with the right count and hash."""
    body = "\n".join(lines)
    return f"AZP-CONTENT {fmt}\n{body}\nEND {len(lines)} {fast_hash(body)}\n"


SAMPLE = [
    "client 1.0.0 1 16001 enUS", "part encounters", "part zones", "part recipes",
    "I 9001 j=301 raid=0 # Made-up Dungeon", "E 90011 i=9001 n=1 # First", "E 90012 i=9001 n=2 # Last",
    "I 9002 j=302 raid=1 # Made-up Raid", "E 90021 i=9002 n=1",
    "L 55 i=9001 min=50 max=56 size=5", "L 56 i=9001 min=52 max=58",
    "Z 9411 c=9414 w=3200 h=2133 # Made-up Zone", "A 90362 z=9411 x=0.5125 y=0.4375 n=40 # Made-up Area",
    "A 90363 z=9411 x=0.3 y=0.7 n=3", "A 90363 z=9412 x=0.1 y=0.1 n=9", "Z 9412 c=9414 w=10 h=10",
    "Z 9413 w=10 h=10", "T 9414 23,24", "P 9171 slot=1 rank=120 max=150", "P 9185 slot=5 rank=1 max=75",
    "R 92329 p=9171 learned=1 # Made-up Recipe", "R 97187 p=9171 learned=0", "N journal 2", "N skipped 0",
]


def self_test(problems):
    def fail(text):
        problems.append(f"tools/gen_content.py: {text}")

    if fast_hash("") != 5381 or fast_hash("a") != (5381 * 33 + 97) % 4294967291:
        fail("the hash differs from Hash.Fast")
    empty = {name: "local x\n" + render(name, normalize(name, {}), {}) for name in TABLES}
    try:
        out, report, _ = generate(sample_export(SAMPLE), empty)
    except (ExportError, LuaError) as e:
        return fail(f"the sample export was refused: {e}")
    tables = {name: normalize(name, read_block(out.get(name, empty[name]), name)) for name in TABLES}
    enc = tables["Encounters"]
    if enc["instances"].get(9001) != {"l": 58, "g": 5, "raid": False, "last": 90012, "bosses": [90011, 90012],
                                      "optional": [], "src": "api"}:
        fail(f"the dungeon is wrong: {enc['instances'].get(9001)}")
    if 9002 in enc["instances"] or not any("instance 9002" in r for r in report):
        fail("a raid without level and size was not left out and reported")
    if enc["encounters"].get(90011) != {"i": 9001, "src": "api"} or enc["version"] != 2:
        fail(f"the encounters or the version are wrong: {enc}")
    if tables["Zones"]["zones"] or "Zones" in out \
            or not any("zone 9411" in r and "not proven complete" in r for r in report) \
            or not any("zone 9413" in r and "no continent" in r for r in report):
        fail(f"one export proved a zone, or the zones left out are not listed: {report}")
    prof = tables["Professions"]
    if prof["lines"] != {9171: {"sec": False}, 9185: {"sec": True}} or sorted(prof["recipes"]) != [92329, 97187]:
        fail(f"the professions are wrong: {prof}")
    if "Quests" in out or "Secrets" in out:
        fail("the tables no part feeds were rewritten")
    if "Made-up Dungeon" not in out["Encounters"]:
        fail("the names are not in the comments")
    # Hand corrections are kept and win; a second run changes nothing.
    hand_src = dict(out)
    hand_src["Professions"] = out["Professions"].replace('[97187] = { src = "api" }',
                                                         '[97187] = { rs = 275, rare = true, src = "obs" }')
    hand_src["Encounters"] = out["Encounters"].replace('[9001] = { l = 58,', '[9001] = { l = 57,').replace(
        '"api" },   -- Made-up Dungeon', '"obs" },   -- Made-up Dungeon')
    sources = {**empty, **hand_src}
    try:
        again, _, _ = generate(sample_export(SAMPLE), sources)
    except (ExportError, LuaError) as e:
        return fail(f"a run over hand corrections was refused: {e}")
    if again:
        fail(f"a second run over the same export changed {sorted(again)}")
    kept = {name: normalize(name, read_block(sources[name], name)) for name in TABLES}
    if kept["Professions"]["recipes"][97187] != {"rs": 275, "rare": True, "src": "obs"} \
            or kept["Encounters"]["instances"][9001]["l"] != 57:
        fail("the hand corrections were not kept")
    # Refusals: nothing is written.
    good = sample_export(SAMPLE)
    cases = {
        "a newer format": (sample_export(SAMPLE, FORMAT + 1), "newer"),
        "a cut block": (good.split("END")[0], "no END"),
        "a lost line": (good.replace("E 90012 i=9001 n=2 # Last\n", ""), "lines lost"),
        "a changed value": (good.replace("max=56", "max=57"), "hash"),
        "no export": ("hello", "no export"),
        "an unknown kind": (sample_export(SAMPLE + ["X 1"]), "unknown line kind"),
        "a missing field": (sample_export(SAMPLE + ["E 90013 i=9001"]), "needs"),
        "a bad number": (sample_export(SAMPLE + ["L 57 i=9001 min=a max=3"]), "not a number"),
        "a bad part": (sample_export(SAMPLE + ["part quests"]), "unknown part"),
        "a broken hand entry": (good, "content rules"),
    }
    broken = {**empty, "Secrets": empty["Secrets"].replace(
        "\tlist = {},", '\tlist = { { id = "s01", m = 1, x = 0.5, y = 0.5, r = 99, v = 100, src = "obs" } },')}
    for label, (text, expect) in cases.items():
        try:
            generate(text, broken if label == "a broken hand entry" else empty)
            fail(f"{label} was not refused")
        except (ExportError, LuaError) as e:
            if expect not in str(e):
                fail(f"{label} was refused for another reason: {e}")
    # The text of an issue around the block, CRLF line endings and two blocks merge.
    two = "Issue text\r\n```\r\n" + sample_export(SAMPLE[:4] + ["R 1 p=9171 learned=1"]).replace("\n", "\r\n") \
        + "```\n" + sample_export(["part recipes", "R 2 p=9171 learned=0"])
    try:
        merged, _, export = generate(two, empty)
        if sorted(normalize("Professions", read_block(merged["Professions"], "Professions"))["recipes"]) != [1, 2]:
            fail("two blocks were not merged")
    except (ExportError, LuaError) as e:
        fail(f"an export inside an issue was refused: {e}")
    if normalize("Encounters", read_block(empty["Encounters"], "Encounters")) != \
            {"version": 1, "instances": {}, "encounters": {}}:
        fail("an empty block does not read as empty tables")
    try:
        read_block("no block", "Zones")
        fail("a file without content block was accepted")
    except LuaError:
        pass
    # The shipped Data files have their blocks and read back unchanged.
    try:
        shipped = read_sources(DATA)
        for name in TABLES:
            data = normalize(name, read_block(shipped[name], name))
            before, _, after = split_block(shipped[name], name)
            # The names in the comments come from the export, not from the data: left out of the comparison.
            bare = re.sub(r"(?m)^(\t\t.*,)   -- .*?(?=\r?$)", r"\1", shipped[name])
            if before + render(name, data, {}) + after != bare:
                fail(f"Data/{name}.lua: its content block is not in the generator's form")
        if validate({name: normalize(name, read_block(shipped[name], name)) for name in TABLES}):
            fail("the shipped tables break the content rules")
    except (OSError, LuaError) as e:
        fail(str(e))


ZONE_BLOCKS = {   # made-up zones blocks of four characters: 9411 complete, 9412 and 9416 partial, 9415 by default
    "new": ["C 7001 level=1", "part zones", "Z 9411 c=9414 w=3200 h=2133 # Made-up Vale", "Z 9415 c=9414 w=900 h=600",
            "A 90380 z=9415 x=0.5 y=0.5 n=200", "T 9414 23,24,25"],
    "a": ["C 7002 level=60", "part zones", "Z 9411 c=9414 w=3200 h=2133 # Made-up Vale", "Z 9412 c=9414 w=10 h=10",
          "Z 9415 c=9414 w=900 h=600", "Z 9416 c=9414 w=10 h=10", "Z 9417 c=9418 w=10 h=10",
          "A 90362 z=9411 x=0.25 y=0.5 n=800", "A 90363 z=9411 x=0.75 y=0.5 n=790", "A 90364 z=9412 x=0.5 y=0.5 n=9",
          "A 90380 z=9415 x=0.5 y=0.5 n=200", "A 90390 z=9416 x=0.2 y=0.2 n=5", "A 90391 z=9416 x=0.8 y=0.8 n=5",
          "A 90399 z=9417 x=0.5 y=0.5 n=5", "T 9414 23", "T 9419 31"],
    "b": ["C 7003 level=58", "part zones", "Z 9411 c=9414 w=3200 h=2133", "Z 9412 c=9414 w=10 h=10",
          "Z 9415 c=9414 w=900 h=600", "Z 9416 c=9414 w=10 h=10", "Z 9417 c=9418 w=10 h=10",
          "A 90362 z=9411 x=0.26 y=0.5 n=799", "A 90363 z=9411 x=0.74 y=0.5 n=800", "A 90364 z=9412 x=0.5 y=0.5 n=9",
          "A 90365 z=9412 x=0.1 y=0.1 n=9", "A 90380 z=9415 x=0.5 y=0.5 n=200", "A 90390 z=9416 x=0.2 y=0.2 n=5",
          "A 90398 z=9417 x=0.1 y=0.1 n=5", "A 90399 z=9417 x=0.5 y=0.5 n=5"],
    "a again": ["C 7002 level=60", "part zones", "Z 9417 c=9418 w=10 h=10", "A 90398 z=9417 x=0.1 y=0.1 n=5"],
}

OBSERVED = [   # a made-up observed block: a dungeon played to the end, a raid without level, one without a valid size
    "C 7002 level=60", "part observed", "V 9101 raid=0 size=5 min=20 max=26 # Made-up Crypt",
    "O 91011 i=9101 kills=2 wipes=1 bl=24 # Gate Ghoul", "O 91012 i=9101 kills=2 wipes=0 bl=25",
    "O 91013 i=9101 kills=1 wipes=0 bl=27 # Crypt Lord", "O 91014 i=9101 kills=0 wipes=2", "S 9101 91011,91012,91013",
    "V 9102 raid=1 size=40 # Made-up Hall", "O 91021 i=9102 kills=1 wipes=0", "S 9102 91021",
    "V 9103 raid=1 size=25", "O 91031 i=9103 kills=1 wipes=0 bl=60", "S 9103 91031", "N observed 6",
]


def self_test_zones(fail, empty):
    def zones_of(*names):
        text = "".join(sample_export(ZONE_BLOCKS[n]) for n in names)
        out, report, _ = generate(text, empty)
        return normalize("Zones", read_block(out.get("Zones", empty["Zones"]), "Zones"))["zones"], report

    try:
        zones, report = zones_of("new", "a", "b")
        if sorted(zones) != [9411] or [a["a"] for a in zones[9411]["areas"]] != [90362, 90363] \
                or zones[9411]["areas"][0] != {"a": 90362, "x": 0.25, "y": 0.5}:
            fail(f"two characters with all the areas did not prove only zone 9411: {zones}")
        for zone, why in ((9412, "1 character(s) explored all its 2 known areas"), (9416, "1 character(s)"),
                          (9415, "explored by default")):
            if not any(f"zone {zone} " in r and why in r for r in report):
                fail(f"zone {zone} was not refused for {why!r}: {report}")
        if not any("WARNING: a new character lists 3 flight nodes of map 9414" in r for r in report) \
                or not any("map(s) 9419 not checked" in r for r in report):
            fail(f"the flight nodes were not checked: {report}")
        zones, report = zones_of("a", "b")
        if zones or not any("zone 9411 " in r and "no export from a new character" in r for r in report):
            fail(f"zones were proven without a new character: {zones}")
        zones, report = zones_of("new", "a", "a again")
        if zones:
            fail(f"one character exported twice proved {sorted(zones)}")
        zones, report = zones_of("new", "a", "b", "a again")
        if 9417 not in zones:
            fail("a zone proven by two characters, one of them with two blocks, was refused")
        anonymous = sample_export([line for line in ZONE_BLOCKS["a"] if not line.startswith("C ")]) \
            + sample_export([line for line in ZONE_BLOCKS["b"] if not line.startswith("C ")], fmt=1) \
            + sample_export(ZONE_BLOCKS["new"])
        out, report, _ = generate(anonymous, empty)
        if "Zones" in out or not any("2 zones block(s) without a C line" in r for r in report):
            fail("blocks without a character proved a zone")
    except (ExportError, LuaError) as e:
        fail(f"the zones blocks were refused: {e}")
    try:
        generate(sample_export(["C 1 level=1", "C 2 level=1", "part zones"]), empty)
        fail("a block with two C lines was accepted")
    except ExportError as e:
        if "one C line" not in str(e):
            fail(f"two C lines were refused for another reason: {e}")


def self_test_observed(fail, empty):
    try:
        out, report, _ = generate(sample_export(OBSERVED), empty)
    except (ExportError, LuaError) as e:
        return fail(f"the observed block was refused: {e}")
    enc = normalize("Encounters", read_block(out["Encounters"], "Encounters"))
    if enc["instances"].get(9101) != {"l": 27, "g": 5, "raid": False, "last": 91013, "bosses": [91011, 91012, 91013],
                                      "optional": [91014], "src": "obs"}:
        fail(f"the observed dungeon is wrong: {enc['instances'].get(9101)}")
    if enc["encounters"].get(91011) != {"i": 9101, "l": 24, "src": "obs"} \
            or enc["encounters"].get(91013) != {"i": 9101, "src": "obs"} \
            or enc["encounters"].get(91014) != {"i": 9101, "src": "obs"} or enc["version"] != 2:
        fail(f"the observed bosses are wrong: {enc['encounters']}")
    if 9102 in enc["instances"] or 9103 in enc["instances"] \
            or not any("instance 9102" in r and "no level" in r for r in report) \
            or not any("instance 9103" in r and "no size of 10, 20 or 40" in r for r in report):
        fail(f"the raids without level or size were not left out and listed: {report}")
    if "Gate Ghoul" not in out["Encounters"] or "Made-up Crypt" not in out["Encounters"]:
        fail("the observed names are not in the comments")
    # The same block again changes nothing; a newer one with one more boss adds it to the encounters only.
    sources = {**empty, "Encounters": out["Encounters"]}
    try:
        again, _, _ = generate(sample_export(OBSERVED), sources)
        if again:
            fail(f"the same observed block changed {sorted(again)}")
        more = OBSERVED[:-1] + ["O 91015 i=9101 kills=1 wipes=0 bl=26", "N observed 7"]
        grown, report, _ = generate(sample_export(OBSERVED) + sample_export(more), sources)
        grown = normalize("Encounters", read_block(grown["Encounters"], "Encounters"))
        if grown["instances"][9101]["bosses"] != [91011, 91012, 91013] \
                or grown["encounters"].get(91015) != {"i": 9101, "l": 26, "src": "obs"} \
                or not any("91015 added to its encounters only" in r for r in report):
            fail(f"a boss observed later was not added to the encounters only: {grown}")
        # A boss the table has in another instance stays there.
        taken = sample_export(["part observed", "V 9104 raid=0", "O 91011 i=9104 kills=1 wipes=0 bl=20",
                               "S 9104 91011"])
        _, report, _ = generate(taken, sources)
        if not any("observed boss 91011" in r and "instance 9101" in r for r in report):
            fail(f"a boss of another instance was not refused: {report}")
    except (ExportError, LuaError) as e:
        fail(f"a second observed run was refused: {e}")
    # The level: the last boss, else the highest boss, else the LFG dungeon, at most MAX_LEVEL.
    for run, levels, visit, expect in (([1, 2], {1: 30, 2: 28}, {}, 28), ([1, 2], {1: 30}, {"max": 40}, 30),
                                       ([1], {}, {"max": 70}, MAX_LEVEL), ([1], {}, {}, None)):
        if observed_level(run, levels, visit) != expect:
            fail(f"observed_level({run}, {levels}, {visit}) is not {expect}")
    # A boss level of 0 or -1 (a "skull" boss, an invalid unit) is never a level (owner's note on Q33, 2026-11-30):
    # the boss keeps no l, the instance falls back to its LFG level, and without one it stays out.
    for bl in ("0", "-1"):
        block = ["C 7002 level=60", "part observed", "V 9105 raid=0 size=5 min=25 max=30 # Made-up Keep",
                 f"O 91051 i=9105 kills=1 wipes=0 bl={bl}", "S 9105 91051", "N observed 1"]
        try:
            out, _, _ = generate(sample_export(block), empty)
            table = normalize("Encounters", read_block(out["Encounters"], "Encounters"))
            if "l" in table["encounters"].get(91051, {}) or table["instances"].get(9105, {}).get("l") != 30:
                fail(f"a boss level of {bl} was taken as a level: {table}")
            out, _, _ = generate(sample_export([r.replace(" min=25 max=30", "") for r in block]), empty)
            if "Encounters" in out:
                fail(f"an instance whose only boss level is {bl} was not left out")
        except (ExportError, LuaError) as e:
            fail(f"a block with a boss level of {bl} was refused: {e}")


def check(problems):
    self_test(problems)

    def fail(text):
        problems.append(f"tools/gen_content.py: {text}")

    empty = {name: "local x\n" + render(name, normalize(name, {}), {}) for name in TABLES}
    self_test_zones(fail, empty)
    self_test_observed(fail, empty)


if __name__ == "__main__":
    sys.exit(main())
