"""Documentation checks run before every PR, by hand and by tools/ship_step.py (ADR 0009).

  1. Every relative link in a tracked Markdown file points to an existing file (anchors are not checked).
  2. Every page of docs/wiki/ is listed in docs/wiki/_Sidebar.md, and wiki links ([[Text|Page]] or (Page)) resolve.
     Every wiki page also has an Italian twin <Page>-it.md (ADR 0010) that shows the same pictures (a picture that
     exists per language, <name>-en.webp and <name>-it.webp, is shown in the page's language) and links only to
     Italian pages (apart from its language link to the English page); _Sidebar and _Footer hold both languages.
  3. The ADR index (docs/adr/README.md) lists every ADR file, and every listed ADR exists.
  4. Privacy: no tracked text file contains an email address (except GitHub noreply addresses), a personal path
     (a drive letter path, /home/<name> or /Users/<name>) or a real name of the owner. The names are listed in the
     git-ignored tools/local.ini ([privacy] names = ..., one per line or comma separated, see local.example.ini), so
     they never enter the repository themselves; without a local.ini only emails and paths are checked. The
     git identity of this repository must be the GitHub noreply address (git config user.email), and the owner's
     private notes (prompt.txt, .gpt-ideas/) must not be tracked.
  5. Text files use LF line endings.
  6. The rules of tools/check_pr_docs.py behave as documented (a few fixed cases).
  7. From M1.2 on: the addon (tools/check_addon.py), who may name whom in it and where the game is called
     (tools/check_layers.py, from S.1, ADR 0023) and the release package (tools/check_package.py). Each check runs
     only once its tool exists, so the design-phase repository passes without them.
  8. The throwaway probe addon (tools/check_probe.py, from M0.2): its TOC and check registry.
  9. The content generator (tools/gen_content.py, from M2.10): its self-test on made-up exports, and the content blocks
     of the shipped Data files.
 10. The browser prototypes (docs/prototypes/*.html, from M3.1) are self-contained: they open offline with a double
     click, so they load nothing (no http(s) address, no src or href other than "#" or data:, no <link>, @import or
     url() to a file).
 11. The design previews (tools/make_mockups.py, from M3.10, ADR 0014): every one is there, up to date with the
     addon's texts, colours, sizes and media, and shown by a wiki page of its language; no obsolete file.

Usage: python -I -X utf8 tools/check_docs.py      (exit code 0 = all good, 1 = problems, listed one per line)
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXT_EXT = (".md", ".py", ".yml", ".yaml", ".lua", ".toc", ".xml", ".html", ".css", ".js", ".sh", ".json", ".txt",
            ".gitignore", ".gitattributes", ".pkgmeta")
LINK = re.compile(r"(?<!!)\[[^\]]*\]\(([^)\s]+)\)|!\[[^\]]*\]\(([^)\s]+)\)")
WIKI_LINK = re.compile(r"\[\[(?:[^\]|]*\|)?([^\]]+)\]\]")
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
PERSONAL_PATH = re.compile(r"(?<![A-Za-z])[A-Za-z]:[\\/](?:Users|Documents|repository|Program|Blizzard|SteamLibrary)"
                           r"|/home/[a-z]|/Users/[A-Za-z]", re.IGNORECASE)
THIRD_PARTY_LICENCES = ("AzerothPrestige/Media/Fonts/",)
PRIVATE_NOTES = ("prompt.txt", ".gpt-ideas/")
LOCAL_INI = os.path.join(ROOT, "tools", "local.ini")
ALLOWED_EMAIL = ("users.noreply.github.com", "example.com", "noreply@anthropic.com")


def tracked_files():
    out = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard"], cwd=ROOT,
                         capture_output=True, text=True, check=True).stdout
    return [f for f in out.splitlines() if f and os.path.isfile(os.path.join(ROOT, f))]


def read(path):
    with open(os.path.join(ROOT, path), "rb") as f:
        return f.read()


def check_links(md_files, problems):
    for path in md_files:
        text = read(path).decode("utf-8", errors="replace")
        text = re.sub(r"```.*?```", "", text, flags=re.S)       # skip code blocks
        text = re.sub(r"`[^`\n]*`", "", text)                   # skip inline code
        base = os.path.dirname(os.path.join(ROOT, path))
        for m in LINK.finditer(text):
            target = m.group(1) or m.group(2)
            if re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I) or target.startswith("#"):
                continue
            target = target.split("#")[0].split("?")[0]
            if not target:
                continue
            if path.startswith("docs/wiki/") and "/" not in target and "." not in target:
                continue   # a wiki page link, checked below
            if not os.path.exists(os.path.normpath(os.path.join(base, target))):
                problems.append(f"{path}: broken link -> {target}")


def prose(text):
    """`text` without its code blocks and code spans: a [[link]] shown there is an example, not a wiki link."""
    return re.sub(r"`[^`\n]*`", "", re.sub(r"```.*?```", "", text, flags=re.S))


def check_wiki(problems):
    folder = os.path.join(ROOT, "docs", "wiki")
    if not os.path.isdir(folder):
        problems.append("docs/wiki/ is missing")
        return
    pages = {f[:-3] for f in os.listdir(folder) if f.endswith(".md")}
    if "Home" not in pages:
        problems.append("docs/wiki/Home.md is missing")
    sidebar = read("docs/wiki/_Sidebar.md").decode("utf-8") if "_Sidebar" in pages else ""
    listed = set(WIKI_LINK.findall(sidebar)) | set(re.findall(r"\]\(([A-Za-z0-9-]+)\)", sidebar))
    for page in sorted(pages - {"_Sidebar", "_Footer"}):
        if page not in listed:
            problems.append(f"docs/wiki/{page}.md is not listed in docs/wiki/_Sidebar.md")
    for page in sorted(pages):
        text = prose(read(f"docs/wiki/{page}.md").decode("utf-8"))
        refs = WIKI_LINK.findall(text) + re.findall(r"\]\(([A-Za-z0-9-]+)(?:#[^)]*)?\)", text)
        for ref in refs:
            if ref.split("#")[0] not in pages:
                problems.append(f"docs/wiki/{page}.md: link to a missing wiki page -> {ref}")


IMAGE = re.compile(r"!\[[^\]]*\]\(([^)\s]+)\)")
WIKI_REF = re.compile(r"\[\[(?:[^\]|]*\|)?([^\]]+)\]\]|\]\(([A-Za-z0-9-]+)(?:#[^)]*)?\)")


LANGUAGE_PICTURE = re.compile(r"-(en|it)(\.webp)$")


def pictures(text):
    """(the pictures a page shows, whatever their language; the language suffixes it uses)."""
    links = IMAGE.findall(text)
    return ({LANGUAGE_PICTURE.sub(r"\2", link) for link in links},
            {m.group(1) for m in map(LANGUAGE_PICTURE.search, links) if m})


def twin_problems(texts):
    """texts: {page name: Markdown text} of the wiki. Returns the problems with the Italian twins: a page without its
    -it twin (or a twin without its English page), a different set of pictures, a picture in the other language, or
    an Italian page that links to an English one other than through its language line (the first line after the title
    that starts with 'English:')."""
    problems = []
    for page in sorted(texts):
        if page in ("_Sidebar", "_Footer"):
            continue
        if page.endswith("-it"):
            if page[:-3] not in texts:
                problems.append(f"docs/wiki/{page}.md has no English page {page[:-3]}.md")
                continue
            body = "\n".join(l for l in texts[page].splitlines() if not l.startswith("*English:"))
            body = prose(body)
            for m in WIKI_REF.finditer(body):
                ref = (m.group(1) or m.group(2)).split("#")[0]
                if not ref.endswith("-it"):
                    problems.append(f"docs/wiki/{page}.md: link to an English page -> {ref}")
            continue
        twin = texts.get(page + "-it")
        if twin is None:
            problems.append(f"docs/wiki/{page}.md has no Italian twin {page}-it.md")
            continue
        (shown, languages), (twin_shown, twin_languages) = pictures(texts[page]), pictures(twin)
        if shown != twin_shown:
            problems.append(f"docs/wiki/{page}.md and {page}-it.md do not show the same images")
        if "it" in languages or "en" in twin_languages:
            problems.append(f"docs/wiki/{page}.md and {page}-it.md: a picture is not in the page's language")
    for page in ("_Sidebar", "_Footer"):
        if page in texts and "-it" not in texts[page] and page == "_Sidebar":
            problems.append("docs/wiki/_Sidebar.md does not list the Italian pages")
    return problems


def check_twins(problems):
    folder = os.path.join(ROOT, "docs", "wiki")
    texts = {}
    for f in os.listdir(folder):
        if f.endswith(".md"):
            texts[f[:-3]] = read(f"docs/wiki/{f}").decode("utf-8")
    problems.extend(twin_problems(texts))
    # the check's own cases
    img = "![a](../x.webp)"
    cases = [
        ({"Home": img, "Home-it": img}, 0),
        ({"Home": img}, 1),
        ({"Home": img, "Home-it": ""}, 1),
        ({"Home": "", "Home-it": "[[Home|Home]]"}, 1),
        ({"Home": "", "Home-it": "*English: [[Home|Home]]*\n[[Altro|Other-it]]", "Other": "", "Other-it": ""}, 0),
        ({"Home-it": ""}, 1),
        ({"Home": "![a](../a-en.webp)", "Home-it": "![a](../a-it.webp)"}, 0),
        ({"Home": "![a](../a-en.webp)", "Home-it": "![a](../b-it.webp)"}, 1),
        ({"Home": "![a](../a-en.webp)", "Home-it": "![a](../a-en.webp)"}, 1),
        ({"Home": "![a](../a-it.webp)", "Home-it": "![a](../a-it.webp)"}, 1),
    ]
    for texts_, expected in cases:
        got = len([p for p in twin_problems(texts_) if "_Sidebar" not in p])
        if got != expected:
            problems.append(f"tools/check_docs.py: twin check gave {got} problem(s) for {sorted(texts_)}, expected {expected}")


def check_adr_index(problems):
    folder = os.path.join(ROOT, "docs", "adr")
    files = sorted(f for f in os.listdir(folder) if re.match(r"^\d{4}-.+\.md$", f))
    index = read("docs/adr/README.md").decode("utf-8")
    listed = set(re.findall(r"\((\d{4}-[^)]+\.md)\)", index))
    for f in files:
        if f not in listed:
            problems.append(f"docs/adr/README.md does not list {f}")
    for f in sorted(listed - set(files)):
        problems.append(f"docs/adr/README.md lists a missing ADR: {f}")


def private_names():
    """The owner's real names from the git-ignored tools/local.ini ([privacy] names), lower case; empty without it."""
    if not os.path.isfile(LOCAL_INI):
        return []
    import configparser
    cfg = configparser.ConfigParser()
    cfg.read(LOCAL_INI, encoding="utf-8")
    raw = cfg.get("privacy", "names", fallback="")
    return [n.strip().lower() for n in re.split(r"[,\n]", raw) if len(n.strip()) >= 3]


def names_in(text, names):
    """The listed names that appear in `text` as whole words, case-insensitive."""
    low = text.lower()
    return [n for n in names if re.search(r"(?<![a-z0-9])" + re.escape(n) + r"(?![a-z0-9])", low)]


def check_identity(files, problems):
    for path in files:
        if path == "prompt.txt" or path.startswith(PRIVATE_NOTES):
            problems.append(f"{path}: the owner's private notes must stay out of git (.gitignore)")
    if os.environ.get("GITHUB_ACTIONS"):
        return
    email = subprocess.run(["git", "config", "user.email"], cwd=ROOT, capture_output=True, text=True).stdout.strip()
    if email and not email.lower().endswith("@users.noreply.github.com"):
        problems.append("git config user.email of this repository is not the GitHub noreply address (CLAUDE.md, Privacy)")
    # the check's own cases
    if names_in("Hello Mario-Realm", ["mario"]) != ["mario"] or names_in("Marioland", ["mario"]):
        problems.append("tools/check_docs.py: the name check does not match whole words only")


def check_text_files(files, problems):
    names = private_names()
    for path in files:
        if not path.endswith(TEXT_EXT) and os.path.basename(path) not in TEXT_EXT:
            continue
        data = read(path)
        if b"\r\n" in data:
            problems.append(f"{path}: CRLF line endings (use LF)")
        text = data.decode("utf-8", errors="replace")
        if path == "tools/check_docs.py":
            continue   # this file contains the patterns themselves
        for m in EMAIL.finditer(text):
            if path.startswith(THIRD_PARTY_LICENCES):
                break   # the unmodified licence text of a font author (an OFL.txt may name its author's address)
            if not m.group(0).lower().endswith(ALLOWED_EMAIL):
                problems.append(f"{path}: email address -> {m.group(0)}")
        for m in PERSONAL_PATH.finditer(text):
            problems.append(f"{path}: personal path -> {m.group(0)}")
        for _ in names_in(text, names):
            problems.append(f"{path}: a real name listed in tools/local.ini [privacy]")   # the name is not printed


PROTOTYPES = "docs/prototypes/"
LOADS = (
    (re.compile(r"https?://", re.I), "an http(s) address"),
    (re.compile(r"\b(?:src|href)\s*=\s*[\"']?(?!#|data:)[^\s\"'>]", re.I), "a src or href to a file"),
    (re.compile(r"<link\b", re.I), "a <link> element"),
    (re.compile(r"@import\b", re.I), "an @import"),
    (re.compile(r"url\(\s*[\"']?(?!data:|#)[^)\s\"']", re.I), "a url() to a file"),
)


def external_loads(text):
    """What a prototype page would load from outside itself: short descriptions, empty when self-contained."""
    return [what for pattern, what in LOADS if pattern.search(text)]


def check_prototypes(files, problems):
    for path in files:
        if path.startswith(PROTOTYPES) and path.endswith(".html"):
            for what in external_loads(read(path).decode("utf-8", errors="replace")):
                problems.append(f"{path}: loads {what}; a prototype must open offline (ui-style.md §12)")
    # the check's own cases
    cases = [
        ('<canvas id="stage"></canvas><a href="#top">top</a><img src="data:image/png;base64,AA">', []),
        ('<script src="https://cdn.example.com/x.js"></script>', ["an http(s) address", "a src or href to a file"]),
        ("<link rel=stylesheet href=style.css>", ["a src or href to a file", "a <link> element"]),
        ("<style>@import 'a.css'; body{background:url(bg.png)}</style>", ["an @import", "a url() to a file"]),
    ]
    for text, expected in cases:
        if external_loads(text) != expected:
            problems.append(f"tools/check_docs.py: the prototype check gave {external_loads(text)} for {text!r}")


def check_rules(problems):
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import check_pr_docs as rule
    cases = [
        (["docs/specs/README.md"], [], True),
        (["AzerothPrestige/Core/Config.lua"], [], False),
        (["AzerothPrestige/Core/Config.lua", "CHANGELOG.md"], [], False),
        (["AzerothPrestige/Core/Config.lua", "CHANGELOG.md", "docs/wiki/Home.md"], [], True),
        (["AzerothPrestige/Core/Config.lua"], ["no-docs-needed"], True),
    ]
    for files, labels, expected in cases:
        ok, _ = rule.evaluate(files, labels)
        if ok != expected:
            problems.append(f"tools/check_pr_docs.py: {files} {labels} gave {ok}, expected {expected}")


def check_optional(module, problems):
    """Runs tools/<module>.py's check() once that tool exists (from M1.1 on)."""
    if not os.path.isfile(os.path.join(ROOT, "tools", module + ".py")):
        return
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    __import__(module).check(problems)


def main():
    problems = []
    files = tracked_files()
    check_links([f for f in files if f.endswith(".md")], problems)
    check_wiki(problems)
    check_twins(problems)
    check_adr_index(problems)
    check_text_files(files, problems)
    check_identity(files, problems)
    check_prototypes(files, problems)
    check_rules(problems)
    check_optional("check_addon", problems)
    check_optional("check_layers", problems)
    check_optional("check_package", problems)
    check_optional("check_probe", problems)
    check_optional("release_notes", problems)
    check_optional("make_mockups", problems)
    check_optional("gen_content", problems)
    for p in problems:
        print(p)
    print(f"{len(files)} files checked, {len(problems)} problem(s).")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
