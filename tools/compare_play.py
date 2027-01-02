"""Plays the same scripts on two versions of the addon and says where they begin to differ (step S.1, ADR 0023).

Usage: python -X utf8 tools/compare_play.py [filter] [--base <commit>] [--new <commit>] [--expect <regex>] [--save <folder>]
       python -X utf8 tools/compare_play.py --list | --self-test
  filter     only the plays (Tests/play/play_<name>.lua) whose name contains this text
  --base     the version to compare with (default: origin/main, as it was fetched last)
  --new      the other version (default: the files of the working tree, saved or not in git)
  --expect   a planned difference: lines that match are left out of both recordings, and counted. Say in the pull request
             which ones and why. It may be given more than once.
  --save     also writes both recordings there, for a comparison by hand
  --self-test  proves that the tool sees: a version against itself has no difference, and a changed point, saved field,
             message, chat line, order of two messages and lost event are each found
Exit code: 0 no difference, 1 a difference (or an error in the new version only), 2 the comparison could not be made.

What is compared (Tests/play/record.lua): chat lines and the answer of every /azp command, addon messages byte by byte, the
events of the bus, all three in the order they happen; points, peaks, Global Prestige, size, digest and summary; both saved
variables, in memory and as the logout writes them. What is not: what the windows draw, the sounds, what the real client does.

Each version is its own files, in the order of its own AzerothPrestige.toc, in a temporary folder: a step that moves files needs
no change here. Everything else is the same for both: the plays, the mock client, the harness and the libraries of the
working tree. The tool says when those differ from the base.

It needs what the tests need (Tests/run_tests.py: lupa, and the libraries fetched by tools/kit.py fetch), and runs PROCESSES plays
at a time.
"""
import argparse
import concurrent.futures
import os
import re
import subprocess
import sys
import tempfile
import time
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = "AzerothPrestige"
PLAYS = os.path.join(ROOT, "Tests", "play")
RECORD = "record.lua"
LOADED = (".lua", ".xml", ".toc")
PROCESSES = 3
# The longest first, so that the last process does not wait for one of them alone.
LONGEST = ("limits", "boost", "meet", "saved", "others", "history", "commands")
SHARED = ("Tests/mock", "Tests/lib", "Tests/sim", "Tests/play", "Tests/fixtures", "Tests/run_tests.py")


def fail(message):
    print(message, file=sys.stderr)
    sys.exit(2)


def git(*args):
    result = subprocess.run(["git", "-C", ROOT, *args], capture_output=True)
    if result.returncode != 0:
        fail(f"git {' '.join(args[:3])}: {result.stderr.decode('utf-8', 'replace').strip()}")
    return result.stdout


# --- the two versions ----------------------------------------------------------------------------------------------

def write(root, rel, data):
    path = os.path.join(root, *rel.split("/"))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def files_of(commit):
    """{path: bytes} of what the client would load, without the libraries; commit None = the working tree."""
    if commit is None:
        names = git("ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", ADDON).decode().split("\0")
        names = [n for n in names if n.endswith(LOADED) and os.path.isfile(os.path.join(ROOT, *n.split("/")))]
        out = {}
        for name in names:
            with open(os.path.join(ROOT, *name.split("/")), "rb") as f:
                out[name] = f.read()
        return out
    names = [n for n in git("ls-tree", "-r", "-z", "--name-only", commit, "--", ADDON).decode().split("\0")
             if n.endswith(LOADED)]
    asked = "".join(f"{commit}:{n}\n" for n in names).encode()
    data = subprocess.run(["git", "-C", ROOT, "cat-file", "--batch"], input=asked, capture_output=True, check=True).stdout
    out, at = {}, 0
    for name in names:
        end = data.index(b"\n", at)
        size = int(data[at:end].split()[2])
        out[name] = data[end + 1:end + 1 + size]
        at = end + 1 + size + 1
    return out


def libraries(versions):
    """The files of the fetched libraries; the kit only when one of the versions loads it (it is large)."""
    kit = any(b"AzerothKit" in files.get(f"{ADDON}/embeds.xml", b"") for files in versions)
    base = os.path.join(ROOT, ADDON, "Libs")
    if not os.path.isdir(base):
        fail("The libraries are missing. Run: python -I -X utf8 tools/kit.py fetch")
    out = {}
    for folder, dirs, names in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith(".") and (kit or d != "AzerothKit")]
        for name in names:
            if name.endswith((".lua", ".xml")):
                path = os.path.join(folder, name)
                with open(path, "rb") as f:
                    out[os.path.relpath(path, ROOT).replace(os.sep, "/")] = f.read()
    return out


def lay_out(root, files, libs):
    for rel, data in {**files, **libs}.items():
        write(root, rel, data)


def notes(base, new):
    """What both versions share although the base had it otherwise."""
    against = [base] if new is None else [base, new]
    changed = git("diff", "--name-only", *against, "--", *SHARED).decode().split()
    changed += git("ls-files", "--others", "--exclude-standard", "--", *SHARED).decode().split()
    if changed:
        more = f" and {len(changed) - 4} more" if len(changed) > 4 else ""
        yield (f"note: {', '.join(sorted(changed)[:4])}{more} differ from the base: both versions are played with those of the "
               "working tree")
    pins = [re.findall(rb"^  (\S+):\s*\n\s+url:.*\n\s+tag: (\S+)", source, re.M) for source in (
        git("show", f"{base}:.pkgmeta"), open(os.path.join(ROOT, ".pkgmeta"), "rb").read() if new is None
        else git("show", f"{new}:.pkgmeta"))]
    if pins[0] != pins[1]:
        yield "note: .pkgmeta asks for other libraries than the base: both versions are played with those fetched here"


# AceEvent keeps the listeners of a game event in a table whose keys are the objects that listen, and calls them in the order of
# `next`: that of their addresses in memory, so another one at every run (and in the game). Here they are called in the order
# they registered, in both versions, or a version would differ from itself. Nothing else of the library changes.
CALLBACKS = "CallbackHandler-1.0.lua"
IN_ORDER = (
    (b"local meta = {__index = function(tbl, key) tbl[key] = {} return tbl[key] end}", b"""
local order = setmetatable({}, { __mode = "k" })
local inner = { __newindex = function(t, k, v)
    rawset(t, k, v)
    local o = order[t]
    for i = #o, 1, -1 do if o[i] == k then table.remove(o, i) end end
    o[#o + 1] = k
end }
local meta = { __index = function(tbl, key)
    local t = {}
    order[t] = {}
    tbl[key] = setmetatable(t, inner)
    return t
end }"""),
    (b"local next, select, pairs, type, tostring = next, select, pairs, type, tostring", b"""
local select, type, tostring, anyNext = select, type, tostring, next
local function next(t, k)
    local o = order[t]
    if not o then return anyNext(t, k) end
    local i = 1
    if k ~= nil then
        while o[i] ~= nil and o[i] ~= k do i = i + 1 end
        i = i + 1
    end
    while o[i] ~= nil do
        local v = rawget(t, o[i])
        if v ~= nil then return o[i], v end
        i = i + 1
    end
end
local function pairs(t) return next, t end"""),
)


def in_order(path):
    with open(path, "rb") as f:
        source = f.read().replace(b"\r\n", b"\n")
    for old, new in IN_ORDER:
        if source.count(old) != 1:
            raise RuntimeError(f"{CALLBACKS} is another one: IN_ORDER of tools/compare_play.py must follow it")
        source = source.replace(old, new.lstrip())
    return source


# --- one play of one version, in a process of its own ------------------------------------------------------------------

EVENTS = None


def start_process(events):
    global EVENTS
    EVENTS = events


def perform(root, play):
    """Plays Tests/play/<play> on the addon in `root`: ({scene: [line]}, [what failed], seconds)."""
    began = time.perf_counter()
    sys.path.insert(0, os.path.join(ROOT, "Tests"))
    import run_tests as tests
    tests.ROOT, tests.ADDON_DIR = root, os.path.join(root, ADDON)
    fields, plan, missing = tests.build_plan()
    if missing:
        return {}, ["the load list names files that are not there: " + ", ".join(tests.rel(m) for m in missing)], 0
    b = tests.b
    lua = tests.lua51.LuaRuntime(encoding=None, unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    scenes, failures = {}, []

    def log(text):
        if text.startswith(b"    == scene: "):
            lines = text[4:-1].decode("utf-8", "backslashreplace").split("\n")
            scenes[lines[0][len("== scene: "):]] = lines[1:]
        elif text.startswith(b"  FAIL"):
            failures.append(text.decode("utf-8", "replace").strip())
        elif failures and text.startswith(b"          "):
            failures[-1] += "\n      " + text.decode("utf-8", "replace").strip()

    def read_file(path):
        with open(path.decode("utf-8"), "rb") as f:
            return f.read()

    def table(items):
        return lua.table_from(items)

    def file_list(paths):
        return table([table({b"path": b(path), b"name": b(name)}) for path, name in paths])

    def variables(field):
        return table([b(v.strip()) for v in fields.get(field, "").split(",") if v.strip()])

    here = tests.HERE
    cfg = table({
        b"addonName": b(ADDON), b"assertPath": b(os.path.join(here, "lib", "assert.lua")),
        b"simPath": b(os.path.join(here, "sim", "sim.lua")), b"fixturesDir": b(os.path.join(here, "fixtures")),
        b"docsDir": b(os.path.join(ROOT, "docs")), b"mediaDir": b(os.path.join(ROOT, ADDON, "Media")),
        b"tocFields": table({b(k): b(v) for k, v in fields.items()}),
        b"accountVars": variables("SavedVariables"), b"charVars": variables("SavedVariablesPerCharacter"),
        b"plan": table([table({b"code": in_order(p["path"]), b"name": b(p["name"])}) if p["name"].endswith(CALLBACKS)
                        else table({(b"code" if "code" in p else b"path"): b(p.get("code") or p["path"]), b"name": b(p["name"])})
                        for p in plan]),
        b"mockFiles": file_list([(os.path.join(here, "mock", n), "Tests/mock/" + n)
                                 for n in sorted(os.listdir(os.path.join(here, "mock"))) if n.endswith(".lua")]),
        b"testFiles": file_list([(os.path.join(PLAYS, n), n) for n in (RECORD, play)]),
        b"events": table({b(e): True for e in EVENTS}) if EVENTS else None,
        b"filter": b"", b"verbose": False, b"long": False, b"readfile": read_file, b"log": log,
        b"zcompress": tests.zcompress, b"zdecompress": tests.zdecompress, b"bitop": tests.bitop,
    })
    compiled = lua.eval(b"function(s, n) return assert(loadstring(s, n)) end")
    harness = compiled(read_file(b(os.path.join(here, "lib", "harness.lua"))), b"@Tests/lib/harness.lua")(cfg)
    harness.run()
    if not scenes and not failures:
        failures.append(f"{play} recorded nothing")
    return scenes, failures, time.perf_counter() - began


# --- the comparison ------------------------------------------------------------------------------------------------

def kind_of(line):
    """"chat", "sent", ... of a recorded line ("c2 " first for a client of the simulator)."""
    words = line.split(None, 3)
    words = words[1:] if re.fullmatch(r"c\d+", words[0]) else words
    return words[1] if len(words) > 1 else words[0]


def differences(play, old, new):
    """The text that says where two recordings of a play ({scene: lines}) begin to differ, one for each scene."""
    found = []
    for scene in list(old) + [s for s in new if s not in old]:
        a, z = old.get(scene), new.get(scene)
        if a == z:
            continue
        if a is None or z is None:
            found.append(f"{play}, scene \"{scene}\": only the {'new version' if a is None else 'base'} has it")
            continue
        at = next((i for i, (x, y) in enumerate(zip(a, z)) if x != y), min(len(a), len(z)))
        step = next((line[3:] for line in reversed(a[:at]) if line.startswith("== ")), "the login")
        out = [f"{play}, scene \"{scene}\", step \"{step}\", line {at + 1}:"]
        out += [f"      {line}" for line in a[max(at - 2, 0):at]]
        out.append("    - " + (a[at] if at < len(a) else "(the recording of the base ends here)"))
        out.append("    + " + (z[at] if at < len(z) else "(the recording of the new version ends here)"))
        lost, more = Counter(a) - Counter(z), Counter(z) - Counter(a)
        if lost or more:
            kinds = Counter(), Counter()
            for count, lines in zip(kinds, (lost, more)):
                for line, n in lines.items():
                    count[kind_of(line)] += n
            out.append("    in all: " + ", ".join(f"{k} -{kinds[0][k]} +{kinds[1][k]}" for k in sorted(set(kinds[0]) | set(kinds[1]))))
        else:
            out.append("    the lines are the same, in another order")
        found.append("\n".join(out))
    return found


def play_names(wanted=""):
    names = sorted(n for n in os.listdir(PLAYS) if re.fullmatch(r"play_\w+\.lua", n) and wanted.lower() in n.lower())
    return sorted(names, key=lambda n: LONGEST.index(n[5:-4]) if n[5:-4] in LONGEST else len(LONGEST))


def perform_all(tasks):
    """{key: result of perform} for tasks {key: (root, play)}, PROCESSES at a time."""
    sys.path.insert(0, os.path.join(ROOT, "Tests"))
    import run_tests
    events = run_tests.load_events()
    if not events:
        print("note: no API dump (AZPRES_API_DUMP): the mock client does not check the names of the events")
    with concurrent.futures.ProcessPoolExecutor(PROCESSES, initializer=start_process, initargs=(events,)) as pool:
        running = {key: pool.submit(perform, *task) for key, task in tasks.items()}
        return {key: future.result() for key, future in running.items()}


def compare(options):
    began = time.perf_counter()
    base = git("rev-parse", "--verify", options.base + "^{commit}").decode().strip()
    new = options.new and git("rev-parse", "--verify", options.new + "^{commit}").decode().strip()
    plays = play_names(options.filter)
    if not plays:
        fail(f"No play of Tests/play/ matches '{options.filter}'.")
    print(f"base: {options.base} ({base[:7]}), new: {options.new + ' (' + new[:7] + ')' if new else 'the working tree'}", flush=True)
    for note in notes(base, new or None):
        print(note, flush=True)
    versions = files_of(base), files_of(new or None)
    if versions[0] == versions[1]:
        print("note: the files of the addon are the same in the two versions")
    with tempfile.TemporaryDirectory(prefix="azpres-") as temp:
        roots = [os.path.join(temp, "base"), os.path.join(temp, "new")]
        libs = libraries(versions)
        for root, files in zip(roots, versions):
            lay_out(root, files, libs)
        results = perform_all({(play, i): (roots[i], play) for play in plays for i in (0, 1)})
    expected = [re.compile(e) for e in options.expect]
    found, broken, left_out, scenes, lines = [], [], 0, 0, 0
    for play in plays:
        recordings = []
        for i, version in enumerate(("base", "new")):
            recording, _, _ = results[play, i]
            kept = {s: [x for x in of if not any(e.search(x) for e in expected)] for s, of in recording.items()}
            left_out += sum(map(len, recording.values())) - sum(map(len, kept.values()))
            recordings.append(kept)
            if options.save:
                os.makedirs(options.save, exist_ok=True)
                with open(os.path.join(options.save, f"{play[5:-4]}.{version}.txt"), "w", encoding="utf-8", newline="\n") as f:
                    for scene, of in recording.items():
                        f.write("\n".join([f"== scene: {scene}", *of, ""]))
        scenes, lines = scenes + len(recordings[0]), lines + sum(map(len, recordings[0].values()))
        if results[play, 0][1]:
            broken.append(f"{play} does not run on the base: " + "; ".join(results[play, 0][1]))
        elif results[play, 1][1]:
            found.append(f"{play} fails on the new version only: " + "; ".join(results[play, 1][1]))
        found += differences(play, *recordings)
    if options.times:
        for play in plays:
            print(f"  {play}: {results[play, 0][2]:.1f} s and {results[play, 1][2]:.1f} s, "
                  f"{sum(map(len, results[play, 0][0].values()))} lines")
    for text in found + broken:
        print(text)
    if expected:
        print(f"{left_out} line(s) left out as expected: " + ", ".join(e.pattern for e in expected))
    print(f"{len(plays)} plays, {scenes} scenes, {lines} lines in {time.perf_counter() - began:.0f} s: "
          + ("the two versions do the same." if not found and not broken else f"{len(found)} scene(s) differ."))
    return 2 if broken else 1 if found else 0


# --- self-test -----------------------------------------------------------------------------------------------------

# A change made on purpose: its name, the play that must see it, the code it changes (found wherever it is, once), what it
# becomes, and what the report must say of the first difference.
CHANGES = (
    ("a point", "boost", "boost = \"instant\", once = true, backfill = true, points = fixed(25)",
     "boost = \"instant\", once = true, backfill = true, points = fixed(26)", r"\+ .* LEDGER_APPENDED .*\[\"pp\"\]=26,"),
    ("a saved field", "boost", "entry.lastSeen = now", "entry.lastSeen = now + 1", r"\+ .* save .*lastSeen = "),
    ("a chat line", "boost", "\"Your Prestige:\"", "\"Your  Prestige:\"", r"\+ .* chat .*Your  Prestige:"),
    ("a message", "meet", "vr = ratio.total, vrc", "vr = ratio.total + 1, vrc", r"\+ .* sent .* AZPRES .*1HEL"),
    ("the order of two messages", "meet", "local PLACES = { \"GUILD\", \"CHANNEL\", \"GROUP\" }",
     "local PLACES = { \"CHANNEL\", \"GUILD\", \"GROUP\" }", r"- .* sent .* GUILD .*\n.*\+ .* sent .* CHANNEL "),
    ("a lost event", "newcomer", "if ns.Bus then ns.Bus:Emit(\"BACKFILL_DONE\", total, copy(bf.points)) end", "",
     r"- .* bus .*BACKFILL_DONE"),
    ("a daily cap", "limits", "cap = 300", "cap = 299", r"\+ .* POINTS_CHANGED \"MER\" \d+ 499"),
    ("a wait", "others", "WAIT = { 30, 120 }", "WAIT = { 31, 120 }", r"- .* PROFILE_QUESTION_ENDED .*TIMEOUT"),
    ("a check left out", "boost", "if type(rule) == \"table\" and rule.boost == \"quest\" then settleTurnIn(ev, span) end", "",
     r"- .* LEDGER_APPENDED .*ADV_QUEST.*BOOST:"),
    ("an error", "boost", "entry.lastSeen = now", "entry.lastSeen = now + nil", "fails on the new version only"),
)
MOVED = "Codec.lua"   # a file moved to another folder, in the load list too: no difference


def changed(files, name, old, new):
    old, new = old.encode(), new.encode()
    holders = [path for path, data in files.items() if path.endswith(".lua") and data.count(old)]
    if len(holders) != 1 or files[holders[0]].count(old) != 1:
        fail(f"self-test: CHANGES of tools/compare_play.py does not find the code of \"{name}\" once: {old.decode()}")
    return {**files, holders[0]: files[holders[0]].replace(old, new)}


def moved(files):
    path = next(p for p in files if p.endswith("/" + MOVED))
    folder = path.rsplit("/", 1)[0]
    entry = b'file="' + MOVED.encode() + b'"'   # the load list of a folder is its own .xml
    out = {p: data.replace(entry, b'file="..\\Moved\\' + MOVED.encode() + b'"') if p.startswith(folder + "/") and p.endswith(".xml")
           else data for p, data in files.items() if p != path}
    out[f"{ADDON}/Moved/{MOVED}"] = files[path]
    return out


def self_test():
    began = time.perf_counter()
    problems = []
    same = {"s": ["== one", "1.00 chat  a", "1.00 sent  b"]}
    cases = [
        (same, {}), ("only the base", {"s": same["s"], "t": []}, same), ("another order", same, {"s": [same["s"][0], *same["s"][:0:-1]]}),
        ("chat -0 +1", same, {"s": same["s"] + ["2.00 chat  c"]}), ("ends here", {"s": same["s"] + ["2.00 chat  c"]}, same)]
    if differences("p", *(cases[0][0], cases[0][0])):
        problems.append("two equal recordings were found different")
    for expect, old, new in cases[1:]:
        found = differences("p", old, new)
        if len(found) != 1 or expect not in found[0]:
            problems.append(f"differences(): \"{expect}\" was expected, got {found}")
    here = files_of(None)
    versions = {"itself": here, "a moved file": moved(here)}
    versions.update({name: changed(here, name, old, new) for name, _, old, new, _ in CHANGES})
    tasks = {(c[1], "base"): ("base", f"play_{c[1]}.lua") for c in CHANGES}
    tasks.update({(play, "itself"): ("itself", f"play_{play}.lua") for play in ("meet", "newcomer", "boost")})
    tasks["meet", "a moved file"] = ("a moved file", "play_meet.lua")
    tasks.update({(play, name): (name, f"play_{play}.lua") for name, play, _, _, _ in CHANGES})
    with tempfile.TemporaryDirectory(prefix="azpres-") as temp:
        libs = libraries([here])
        roots = {name: os.path.join(temp, str(i)) for i, name in enumerate(["base", *versions])}
        for name, root in roots.items():
            lay_out(root, versions.get(name, here), libs)
        results = perform_all({key: (roots[name], play) for key, (name, play) in tasks.items()})

    def report(play, name):
        scenes, failures, _ = results[play, name]
        broken = [f"{play} fails on the new version only: {f}" for f in failures]
        return "\n".join(broken + differences(play, results[play, "base"][0], scenes))

    for play, name in tasks:
        if name in ("base", "itself", "a moved file") and report(play, name):
            problems.append(f"{play}, {name}: a difference where there is none:\n{report(play, name)}")
    for name, play, _, _, expect in CHANGES:
        text = report(play, name)
        if not re.search(expect, text):
            problems.append(f"{name} changed on purpose: the play \"{play}\" should say {expect!r}, it says:\n{text or 'nothing'}")
        else:
            print(f"found, {name} ({play}):\n  " + "\n  ".join(line[:200] for line in text.split("\n")[:5]))
    for p in problems:
        print("PROBLEM: " + p)
    print(f"Self-test: {len(CHANGES)} changes, {len(problems)} problem(s), {time.perf_counter() - began:.0f} s.")
    return 1 if problems else 0


def main(argv):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(usage=__doc__.split("Usage: ")[1].split("\nWhat is compared")[0], add_help=False)
    parser.add_argument("filter", nargs="?", default="")
    parser.add_argument("--base", default="origin/main")
    parser.add_argument("--new")
    parser.add_argument("--expect", action="append", default=[])
    parser.add_argument("--save")
    parser.add_argument("--times", action="store_true")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    options = parser.parse_args(argv)
    if options.list:
        for name in play_names():
            with open(os.path.join(PLAYS, name), encoding="utf-8") as f:
                print(f"{name[5:-4]:10} {f.readline().lstrip('- ').strip()}")
        return 0
    return self_test() if options.self_test else compare(options)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
