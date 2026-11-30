"""Generates the design previews of the READMEs and the wiki into docs/specs/mockups/img/ (ADR 0014, step M3.10): the
window, the profile of a category, the history, the settings, a material panel and an apex cinematic, each in English
and in Italian, in the Prestige theme, with invented data.

Adapted from Azeroth Accord (tools/make_mockups.py) and Azeroth Unspoken (tools/make_mockups.py), same owner, GPL-3.0
(ADR 0013): an HTML page per scene built on tools/mockup_lib.py, rendered by headless Chrome or Edge and saved as WebP
with Pillow. The scenes and the manifest are new. The layouts follow UI/MainFrame.lua, UI/ProfileView.lua,
UI/HistoryView.lua, UI/Settings.lua and Celebrations/Stage.lua; they are a drawing of those files, not a run of them,
so a change of a view's layout needs the scene here to follow it.

The images are docs/specs/mockups/img/ap-<scene>-<lang>.webp (unique names: the wiki publishes every image in one flat
folder, and the Italian pages show the -it picture of the same name). docs/specs/mockups/manifest.json records, for
each one, a fingerprint of what it was drawn from (the HTML page and every media file it uses) and the hash of the
picture. check(), run by tools/check_docs.py without a browser and without Pillow, fails when a picture is missing,
obsolete, edited by hand or out of date: a changed text, colour, size or texture changes the fingerprint.

Usage:
    python -X utf8 tools/make_mockups.py               the images that are missing or out of date
    python -X utf8 tools/make_mockups.py --all         every image again
    python -X utf8 tools/make_mockups.py history       only the scenes whose name contains the text, always drawn
    python -X utf8 tools/make_mockups.py --check       what check_docs.py checks

Drawing needs headless Chrome or Edge (the CHROME environment variable overrides the search) and Pillow (which may be
a per-user install, hence no -I).
"""
import base64
import hashlib
import io
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import mockup_lib as M  # noqa: E402

OUT = os.path.join(M.ROOT, "docs", "specs", "mockups")
IMAGES = os.path.join(OUT, "img")
MANIFEST = os.path.join(OUT, "manifest.json")
WIDTH, HEIGHT = 1200, 768 + 34
QUALITY = 80   # ADR 0014
LANGS = ("en", "it")
RENDERER = "1"   # raise it when render() draws the same page differently: every picture is then out of date
PLACEHOLDER = re.compile(r"\{\{([^{}]+)\}\}")

# ---- invented data (ADR 0014): no real character, guild, realm or player --------------------------------------------
NAME, LEVEL, GUILD = "Kaelith", 60, "The Quiet Lantern"
IDENTITY = {"en": "Night Elf Druid", "it": "Elfo della notte Druido"}
DRUID = "#FF7C0A"   # the colour the game gives to the class
# points of the categories that are counted, as (step, points above its threshold); the others have none yet
POINTS = {"DEL": (38, 420), "PAT": (34, 310), "ADV": (41, 880), "ART": (27, 150)}
GLOBAL_VARIETY = 1.2
BOSS = {"en": "The Hollow Warden", "it": "Il Guardiano Cavo"}
# (day, time, category, rule, subject by language, points, status key or None)
EVENTS = [
    ("11-29", "21:42", "DEL", "DEL_BOSS", BOSS, 60, None),
    ("11-29", "21:18", "DEL", "DEL_FIRST_KILL", {"en": "Mirelord Ossk", "it": "Signore del pantano Ossk"}, 120, None),
    ("11-29", "20:05", "ADV", "ADV_QUEST", {"en": "A Light for the Ferry", "it": "Una luce per il traghetto"}, 25, None),
    ("11-28", "22:31", "PAT", "PAT_AREA", {"en": "Glimmerfen Hollow", "it": "Conca di Barlume"}, 0, "BOOST_G"),
    ("11-28", "19:47", "ART", "ART_RECIPE", {"en": "Emberweave Satchel", "it": "Bisaccia di brace"}, 30, None),
    ("11-27", "23:10", "ADV", "ADV_QUEST_ELITE", {"en": "The Last Bell of Tarn", "it": "L'ultima campana di Tarn"}, 60, None),
    ("11-27", "18:02", "PAT", "PAT_FLIGHT", {"en": "Sorrel Landing", "it": "Approdo di Acetosa"}, 20, None),
    ("11-14", "17:30", "PAT", "PAT_AREA", {"en": "Duskwater Steps", "it": "Gradoni dell'Acqua Scura"}, 15, "IMPORTED"),
]
TOTALS = ("ADV", "ADV_QUEST", 214, 4280, "10-30")
YEAR = "2026"


def day(md):
    """Compat.Time.Date: ISO, the same in both languages."""
    return f"{YEAR}-{md}"


def points(ladder):
    out = {cat: 0 for cat in ladder.categories}
    for cat, (step, extra) in POINTS.items():
        out[cat] = ladder.threshold(step) + extra
    return out


def global_points(ladder):
    return int(sum(points(ladder).values()) * GLOBAL_VARIETY / 10) * 10


# ---- the window -----------------------------------------------------------------------------------------------------
TABS = (("profile", "UI_TAB_PROFILE", "person"), ("history", "UI_TAB_HISTORY", "history"),
        ("settings", "UI_TAB_SETTINGS", "settings"))
PAGES = {"profile": (("overview", "UI_PAGE_OVERVIEW"), ("titles", "UI_PAGE_TITLES"), ("stats", "UI_PAGE_STATS")),
         "settings": (("general", "UI_PAGE_GENERAL"), ("about", "UI_PAGE_ABOUT"))}


def window(view, body):
    """MainFrame: the title bar, the tabs, the sub-pages and the holder of the view with `body` in it."""
    ladder = M.Ladder()
    w, h, title_h, margin = M.window_size()
    gp = global_points(ladder)
    tier, division, _ = ladder.rank(ladder.step_of(gp, True))
    bar = M.slice_box(0, 0, w, title_h, fill="surface-1", radius=12)
    bar += M.div(12, title_h - 1, w - 24, 1, "background:var(--border-subtle);")
    bar += M.div(6, -6, 64, 64, "background:radial-gradient(closest-side, var(--accent), transparent);opacity:.3;")
    bar += M.image(20, 10, 32, 32, "logo_64.tga", "border-radius:16px;")
    bar += M.text(64, 8, M.T("ADDON_TITLE").upper(), "Display", style="text-shadow:0 0 12px var(--accent);")
    bar += M.text(64, 34, M.T("UI_SUMMARY", M.T("RANK_" + tier), division, M.number(gp)), "MonoSmall", "text-3")
    bar += M.div(w - 38, 16, 20, 20, inner=M.icon("close", 20, "text-2"))
    tabs = ""
    for ident, key, glyph in TABS:
        on = ident == view
        token = "accent-text" if on else "text-2"
        line = ('<i style="position:absolute;left:2px;right:2px;bottom:0;height:3px;border-radius:3px 3px 0 0;'
                'background:var(--accent)"></i>') if on else ""
        tabs += (f'<div style="display:flex;align-items:center;padding:0 16px;height:48px">'
                 f'<span style="position:relative;display:flex;align-items:center;gap:8px;height:48px">'
                 f'{M.icon(glyph, 20, token, filled=on)}<span class="f-Tab" style="color:var(--{token})">'
                 f'{M.esc(M.T(key))}</span>{line}</span></div>')
    bar += M.div(0, title_h, w, 48, "display:flex;border-bottom:1px solid var(--border);", inner=tabs)
    top = title_h + 48
    if view in PAGES:
        active = "overview" if view == "profile" else "general"
        sub = ""
        for ident, key in PAGES[view]:
            on = ident == active
            line = ('<i style="position:absolute;left:0;right:0;bottom:0;height:2px;background:var(--accent)"></i>'
                    if on else "")
            sub += (f'<span class="f-Tab" style="position:relative;display:flex;align-items:center;height:36px;'
                    f'padding:0 16px;color:var(--{"text-1" if on else "text-2"})">{M.esc(M.T(key))}{line}</span>')
        bar += M.div(margin, top, w - 2 * margin, 36, "display:flex;border-bottom:1px solid var(--border);", inner=sub)
        top += 36
    holder = M.div(margin, top + margin, w - 2 * margin, h - top - 2 * margin, "overflow:hidden;", inner=body)
    grip = M.div(w - 17, h - 17, 14, 14, inner=M.icon("south_east", 14, "text-3"))
    shadow = "box-shadow:inset 0 0 0 1px var(--border), 0 24px 60px -12px rgba(0,0,0,.75);"
    return M.slice_box((WIDTH - w) / 2, (768 - h) / 2, w, h, fill="bg", radius=12, inner=bar + holder + grip,
                       style=shadow)


def large_badge(ladder, x, y, size, category, step):
    """The composed badge: the rank with the category emblem at half its size over its bottom left corner."""
    half = size / 2
    return (M.image(x, y, size, size, ladder.badge(step))
            + M.image(x - size / 8, y + size - half + size / 16, half, half, M.category_badge(category)))


def next_text(entry, key="UI_PROFILE_TO_NEXT"):
    return M.T(key, M.number(entry["to_next"]), entry["next"]) if entry["next"] else M.T("UI_PROFILE_TOP")


# ---- scenes ---------------------------------------------------------------------------------------------------------
def overview():
    ladder, lang = M.Ladder(), M.LANG[0]
    pts, on = points(ladder), M.category_switches()
    me = ladder.standing(global_points(ladder), True)
    left, height = 260, 392
    c = large_badge(ladder, (left - 96) / 2, 12, 96, "GLOBAL", me["step"])
    y = 116

    def row(s, font, token, h, gap=0, style=""):
        nonlocal c, y
        y += gap
        c += M.text(12, y, s, font, token, left - 24, "center", style)
        y += h
    row(f"{NAME} · {LEVEL}", "H1", "text-1", 18)
    row(IDENTITY[lang], "Body", "text-2", 15, style=f"color:{DRUID};")
    row(f"<{GUILD}>", "Small", "text-3", 15)
    row("GLOBAL", "Eyebrow", "accent-text", 14, 6)
    family = ladder.rank(me["step"])[2]
    c += (f'<div class="abs line f-H1" style="left:12px;top:{y}px;width:{left - 24}px;text-align:center;color:var(--text-1)">'
          f'<span class="tint" style="width:10px;height:10px;border-radius:5px;margin-right:7px;'
          f'background:var(--family-{family.lower()});box-shadow:0 0 0 1px var(--family-outline)"></span>'
          f'{M.esc(me["label"])}</div>')
    y += 18
    row(M.T("UI_PROFILE_GP", M.number(me["pp"])), "Mono", "accent-text", 16)
    c += M.bar(16, y + 4, left - 32, me["fraction"])
    y += 12
    row(next_text(me, "UI_PROFILE_TO_NEXT_GP"), "Small", "text-3", 15)
    row(M.T("UI_PROFILE_VR"), "Small", "text-3", 15, 4)
    row(M.T("UI_PROFILE_APEX_SEALS"), "Small", "text-3", 15)
    body = M.panel(0, 0, left, height, c)
    cw, ch, x = 252, 92, 8 + 96 + 8
    for i, cat in enumerate(ladder.categories):
        entry = ladder.standing(pts[cat])
        room = cw - x - 8
        inner = (M.image(8, 6, 48, 48, M.category_badge(cat)) + M.image(56, 6, 48, 48, ladder.badge(entry["step"]))
                 + M.text(x, 3, ladder.names[cat], "H2", w=room)
                 + M.dot(x, 22, 8, "family-" + ladder.rank(entry["step"])[2].lower())
                 + M.text(x + 12, 18, entry["label"], "Body", "text-2", room - 12)
                 + M.text(x, 34, M.T("UI_PROFILE_PP", M.number(entry["pp"])), "Mono", "accent-text", room))
        if on[cat]:
            inner += M.bar(8, ch - 23, cw - 16, entry["fraction"])
        else:
            inner = f'<div style="opacity:.38">{inner}</div>'
        inner += M.text(8, ch - 18, next_text(entry) if on[cat] else M.T("UI_PROFILE_LATER"), "Small", "text-3", cw - 16)
        body += M.panel(left + 12 + (i % 2) * (cw + 12), (i // 2) * (ch + 8), cw, ch, inner)
    return window("profile", body)


def table(x, y, w, h, columns, rows):
    """Widgets.DataTable: a header of 32 in capitals, rows of 32. columns = (title, width or None, align, sorted);
    rows = (cells, options): a cell is HTML placed in its column."""
    fixed = sum(c[1] for c in columns if c[1])
    flex = (w - 16 - fixed) / max(1, sum(1 for c in columns if not c[1]))
    places, at = [], 8
    for c in columns:
        width = c[1] or flex
        places.append((at, width - 8, c[2]))
        at += width
    out = M.slice_box(0, 0, w, 32, fill="surface-2", radius=8)
    for (title, _, align, ordered), (cx, cw, _a) in zip(columns, places):
        token = "accent-text" if ordered else "text-3"
        arrow = M.icon("arrow_downward", 12, "accent-text", style="vertical-align:-2px;margin-left:3px;") if ordered else ""
        out += (f'<div class="abs line f-Eyebrow" style="left:{M.px(cx)};top:9px;width:{M.px(cw)};text-align:{align};'
                f'color:var(--{token})">{M.esc(title.upper())}{arrow}</div>')
    top = 34
    for cells, opts in rows[:int((h - 34) // 32)]:   # only whole rows, as DataTable:Capacity
        if opts.get("fill"):
            out += M.slice_box(0, top, w, 32, fill=opts["fill"], radius=4)
        for cell, (cx, cw, align) in zip(cells, places):
            # the dots of a cut text take the font and the colour of the box: those of the cell's text
            look = re.match(r'<span class="f-(\w+)" style="color:var\(--([\w-]+)\)', cell)
            font, token = look.groups() if look else ("Body", "text-1")
            out += M.div(cx, top, cw, 32, f"text-align:{align};line-height:32px;white-space:nowrap;overflow:hidden;"
                         f"text-overflow:ellipsis;color:var(--{token});", f"f-{font}", cell)
        out += M.div(0, top + 31, w, 1, "background:var(--border-subtle);")
        top += 32
    return M.div(x, y, w, h, "overflow:hidden;", inner=out)


def span(s, font="Body", token="text-1", struck=False):
    line = "text-decoration:line-through;text-decoration-color:var(--text-3);" if struck else ""
    return f'<span class="f-{font}" style="color:var(--{token});line-height:32px;{line}">{M.esc(s)}</span>'


def profile():
    ladder = M.Ladder()
    cat = "DEL"
    entry = ladder.standing(points(ladder)[cat])
    family = ladder.rank(entry["step"])[2]
    next_rank = ((entry["step"] - 1) // 4 + 1) * 4 + 1
    apex_threshold = ladder.threshold(ladder.steps)
    width, height = 788, 392
    body = (M.div(8, 6, 20, 20, inner=M.icon("arrow_back", 20, "accent-text"))
            + M.text(36, 8, M.T("UI_PAGE_OVERVIEW"), "Button", "accent-text"))
    back = 36 + 9 * len(M.T("UI_PAGE_OVERVIEW")) + 12
    body += M.text(back, 5, ladder.names[cat], "TitleLarge")
    x, half = 144, (width - 144 - 16) // 2
    head = (large_badge(ladder, 24, 16, 96, cat, entry["step"])
            + M.text(x, 11, entry["label"], "TitleLarge", w=half)
            + M.dot(x, 39, 10, "family-" + family.lower())
            + M.text(x + 16, 36, M.T("FAMILY_" + family), "Body", "text-2", half - 16)
            + M.text(x, 59, M.T("UI_PROFILE_TOTAL", M.number(entry["pp"])), "Mono", "accent-text", half)
            + M.text(x + half, 36, M.T("UI_PROFILE_NEXT_DIVISION", M.number(entry["to_next"]), entry["next"]),
                     "Body", "text-2", half)
            + M.text(x + half, 58, M.T("UI_PROFILE_NEXT_RANK", M.number(ladder.threshold(next_rank) - entry["pp"]),
                                       M.T("RANK_" + ladder.rank(next_rank)[0])), "Body", "text-2", half)
            + M.bar(x, 110, width - x - 24, entry["fraction"]))
    body += M.panel(0, 40, width, 128, head)
    top = 176
    dates = ["11-12", "10-21", "10-02", "09-14", "08-30"]
    rows = []
    for step in range(entry["step"] + 2, 0, -1):
        state = "next" if step > entry["step"] else "current" if step == entry["step"] else "past"
        token = "text-3" if state == "next" else "on-secondary-container" if state == "current" else "text-1"
        when = (M.T("UI_PROFILE_PP", M.number(ladder.threshold(step))) if state == "next"
                else day(dates[min(entry["step"] - step, len(dates) - 1)]))
        icon = (f'<img src="{{{{{ladder.badge(step)}}}}}" width="24" height="24" style="vertical-align:middle" alt="">'
                f'<span class="tint" style="width:8px;height:8px;border-radius:4px;margin-left:8px;vertical-align:middle;'
                f'background:var(--family-{ladder.rank(step)[2].lower()})"></span>')
        rows.append(([icon, span(ladder.label(step), token=token), span(when, "Mono", token)],
                     {"fill": "secondary-container"} if state == "current" else {}))
    columns = [("", 52, "left", False), (M.T("UI_PROFILE_COL_RANK"), None, "left", False),
               (M.T("UI_PROFILE_COL_REACHED"), M.timeline_when_width(), "right", False)]
    body += table(0, top, 360, height - top, columns, rows)
    aw = width - 360 - 12
    inner, y = "", 10
    for s, font, token, advance in (
            (M.T("UI_PROFILE_RANKING_TITLE"), "H2", "text-1", 22),
            (M.T("UI_PROFILE_APEX_NEXT", M.number(apex_threshold - entry["pp"]), M.T("RANK_CHALLENGER")), "Body", "text-1", 20),
            (M.T("UI_PROFILE_POSITION"), "Body", "text-3", 20), (M.T("UI_PROFILE_BAND"), "Body", "text-3", 24),
            (M.T("UI_PROFILE_ROLL"), "H2", "text-1", 20), (M.T("UI_PROFILE_ROLL_EMPTY"), "Small", "text-3", 28)):
        inner += M.paragraph(16, y, aw - 32, s, font, token)
        y += advance
    body += M.panel(372, top, aw, height - top, inner)
    return window("profile", body)


def chip(label, selected):
    check = M.icon("check", 18, "on-secondary-container", style="margin-right:8px;") if selected else ""
    look = ("background:var(--secondary-container);padding:0 16px 0 8px;color:var(--on-secondary-container);" if selected
            else "box-shadow:inset 0 0 0 1px var(--border);padding:0 16px;color:var(--text-2);")
    return (f'<span class="f-Button" style="display:inline-flex;align-items:center;height:32px;border-radius:8px;{look}">'
            f"{check}{M.esc(label)}</span>")


def history():
    ladder, lang = M.Ladder(), M.LANG[0]
    on = M.category_switches()
    width, height = 788, 428
    chips = chip(M.T("UI_HIST_ALL"), True) + "".join(chip(ladder.names[c], False) for c in ladder.categories if on[c])
    body = M.div(0, 0, None, 32, "display:flex;gap:8px;white-space:nowrap;", inner=chips)
    # the chips of the counted categories leave no room for the switch and the count: a second line (view:Layout)
    body += M.text(width - 230, 50, M.T("UI_HIST_COUNT_TOTALS", M.number(len(EVENTS)), M.number(TOTALS[2])), "Small",
                   "text-3", 230, "right")
    body += M.switch(width - 230 - 16 - 52, 40, True)
    body += M.text(width - 560, 48, M.T("UI_HIST_SHOW_VOIDED"), "Body", "text-2", 560 - 230 - 16 - 60, "right")
    rows = []
    for md, hour, cat, rule, subject, pp, status in EVENTS:
        voided = status == "BOOST_G"
        token = "text-3" if voided else "text-1"
        emblem = (f'<img src="{{{{{M.category_badge(cat, True)}}}}}" width="16" height="16" style="vertical-align:middle" alt="">'
                  f'<span class="f-Small" style="color:var(--{"text-3" if voided else "text-2"});margin-left:4px">{cat}</span>')
        label = ""
        if voided:
            label = M.badge_label(M.T("UI_HIST_WHY_BOOST_G"), "void")
        elif status == "IMPORTED":
            label = M.badge_label(M.T("UI_HIST_IMPORTED"), "neutral")
        rows.append(([span(f"{day(md)} {hour}", "Mono", token, voided), emblem,
                      span(f"{M.T('RULE_' + rule)} · {subject[lang]}", token=token, struck=voided),
                      span(M.number(pp), "Mono", "text-3" if voided else "accent-text", voided), label], {}))
    cat, rule, count, pp, until = TOTALS
    emblem = (f'<img src="{{{{{M.category_badge(cat, True)}}}}}" width="16" height="16" style="vertical-align:middle" alt="">'
              f'<span class="f-Small" style="color:var(--text-2);margin-left:4px">{cat}</span>')
    rows.append(([span(M.T("UI_HIST_UNTIL", day(until)), "Mono"), emblem,
                  span(M.T("UI_HIST_COMPACTED", M.T("RULE_" + rule), M.number(count))),
                  span(M.number(pp), "Mono", "accent-text"), M.badge_label(M.T("UI_HIST_TOTAL"), "neutral")],
                 {"fill": "surface-2"}))
    sizes = M.history_columns()
    columns = [(M.T("UI_HIST_COL_WHEN"), sizes["when"], "left", True),
               (M.T("UI_HIST_COL_CATEGORY"), sizes["cat"], "left", False),
               (M.T("UI_HIST_COL_ACTIVITY"), None, "left", False),
               (M.T("UI_HIST_COL_PP"), sizes["pp"], "right", False),
               (M.T("UI_HIST_COL_STATUS"), sizes["status"], "left", False)]
    body += table(0, 80, width, height - 80, columns, rows)
    return window("history", body)


def segmented(items, active):
    out = ""
    for i, label in enumerate(items):
        on = i == active
        check = M.icon("check", 18, "on-secondary-container", style="margin-right:8px;") if on else ""
        edge = "border-left:1px solid var(--border);" if i else ""
        out += (f'<span class="f-Button" style="display:flex;align-items:center;justify-content:center;min-width:48px;'
                f'padding:0 {12 if on else 25}px;{edge}color:var(--{"on-secondary-container" if on else "text-1"});'
                f'{"background:var(--secondary-container);" if on else ""}">{check}{M.esc(label)}</span>')
    return (f'<div style="display:inline-flex;height:32px;border-radius:16px;overflow:hidden;'
            f'box-shadow:0 0 0 1px var(--border)">{out}</div>')


def settings():
    width, pad, inner_w = 520, 24, 520 - 48
    x = (788 - width) // 2

    def label(y, key):
        return M.text(pad, y + 8, M.T(key), "Body", "text-1")

    def seg(y, items, active):
        return M.div(pad, y, inner_w, 32, "text-align:right;", inner=segmented(items, active))

    card = M.text(pad, 20, M.T("SET_APPEARANCE"), "H2")
    y = 45
    card += label(y, "SET_THEME") + seg(y, [M.T("THEME_PRESTIGE"), M.T("THEME_NEBULA"), M.T("THEME_AURORA")], 0)
    y += 40
    card += label(y, "SET_FONT") + seg(y, [M.T("SET_FONT_ADDON"), M.T("SET_FONT_GAME")], 0)
    for key in ("SET_ANIMATIONS", "SET_EFFECTS", "SET_MINIMAP"):
        y += 40
        card += label(y, key) + M.switch(pad + inner_w - 52, y, True)
    first = y + 32 + 20
    body = M.panel(x, 0, width, first, card)
    card = M.text(pad, 20, M.T("SET_CELEBRATIONS"), "H2")
    y = 49
    seconds = M.T("SET_SECONDS", "7" + M.T("SET_DECIMAL") + "5")
    right = pad + inner_w
    card += label(y, "SET_DURATION") + M.text(right - 56, y + 8, seconds, "Mono", "accent-text", 56, "right")
    knob = (7.5 - 3) / (15 - 3)
    track = right - 56 - 12 - 240
    card += (M.bar(track, y + 14, 240, knob)
             + M.slice_box(track + 240 * knob - 8, y + 8, 16, 16, fill="text-1", radius=8))
    y += 36
    card += M.paragraph(pad, y, inner_w, M.T("SET_DURATION_NOTE"), "Small", "text-3")
    y += 36
    card += label(y, "SET_SKIP") + M.switch(right - 52, y, True)
    body += M.panel(x, first + 16, width, 240, card)
    return window("settings", body)


# ---- celebrations ---------------------------------------------------------------------------------------------------
def random(seed):
    """Fx.Random: the same numbers at every run."""
    s = seed % 2147483647 or 2147483646

    def rnd():
        nonlocal s
        s = (s * 16807) % 2147483647
        return s / 2147483647
    return rnd


def particles(kind, tokens, n, cx, cy, dx, dy, small, large, seed):
    rnd, out = random(seed), ""
    for _ in range(n):
        x, y = cx + (rnd() - 0.5) * dx, cy + (rnd() - 0.5) * dy
        size = 2 * (small + rnd() * (large - small))
        token = tokens[int(rnd() * len(tokens))]
        frame = f"Effects/{kind}.png#crop=16,16,16,16"   # the sixth frame of the flipbook (4 x 4 of 16)
        out += M.tint(frame, size, size, token, x - size / 2, y - size / 2, "mix-blend-mode:plus-lighter;")
    return out


def centred(cx, cy, media, w, h, token, style=""):
    return M.tint(media, w, h, token, cx - w / 2, cy - h / 2, style)


def emblem(ladder, cx, cy, size, category, rank, family):
    """Fx.NewEmblem: the back glow, the ring tinted with the family, the frame, the symbol and the numeral."""
    tier, numeral = (rank, None) if isinstance(rank, str) else (ladder.rank(rank)[0], 4 - (rank - 1) % 4)
    out = centred(cx, cy, "blob_radial.tga", size * 1.9, size * 1.9, "family-" + family.lower(),
                  "opacity:.6;mix-blend-mode:plus-lighter;")
    out += centred(cx, cy, f"Emblem/ring_{family.lower()}.png", size, size, "family-" + family.lower())
    names = [f"frame_{tier.lower()}", f"symbol_{category.lower()}"]
    if numeral:
        names.append(f"numeral_{numeral}")
    for name in names:
        out += M.image(cx - size / 2, cy - size / 2, size, size, f"Emblem/{name}.png")
    return out


def ribbon(cx, cy, form, label, token):
    w, h, font, _ = form["ribbon"]
    return M.slice_box(cx - w / 2, cy - h / 2, w, h, fill="cel-surface", radius=8, ring=token,
                       inner=M.text(0, 0, label.upper(), font, "cel-text", w, "center",
                                    f"line-height:{h + 2}px;height:{h}px;"))


def centre_text(y, s, font, token="cel-text", style=""):
    return M.text(0, y, s, font, token, WIDTH, "center", "text-shadow:0 1px 6px rgba(0,0,0,.9);" + style)


def panel_celebration():
    ladder = M.Ladder()
    form = M.stage_form("L2")
    size, cat, step = form["emblem"], "DEL", 37   # Player.EXAMPLES.material: Silver I to Gold IV
    r, cx, cy = size / 2, WIDTH / 2, 768 / 2 - form["rise"]
    family = ladder.rank(step)[2]
    pp = ladder.threshold(step) + 60
    out = centred(cx, cy + 30, "blob_radial.tga", 520, 520, "cel-surface", "opacity:.7;")
    out += centred(cx, cy + 30, "blob_radial.tga", 520, 520, "cel-surface", "opacity:.7;")
    out += emblem(ladder, cx, cy, size, cat, step, family)
    out += particles("p_spark", ["cel-flash", "family-" + family.lower()], 24, cx, cy, 3.4 * r, 2.6 * r, 3, 8, 5)
    below = form["ribbon"][3]
    out += ribbon(cx, cy + r * below, form, ladder.label(step), "family-" + family.lower())
    out += centre_text(cy - r - r * 0.3 - 14, ladder.names[cat].upper(), "Eyebrow", "cel-text-2")
    line_top = cy + r * below + form["ribbon"][1] / 2 + 16
    out += centre_text(line_top, M.T("CEL_LINE", ladder.names[cat], ladder.label(step), M.number(pp)), "H1")
    out += centre_text(cy + form["skip"] - 7, M.T("CEL_SKIP"), "Small", "cel-text-2", "opacity:.7;")
    return out


def cinematic():
    ladder = M.Ladder()
    form = M.stage_form("L4")
    size, cat, apex = form["emblem"], "DEL", "CHALLENGER"
    r, cx, cy = size / 2, WIDTH / 2, 768 / 2 - form["rise"]
    pp = ladder.threshold(ladder.steps) + 240
    out = M.div(0, 0, WIDTH, 768, f"background:var(--cel-scrim);opacity:{form['scrim']:g};")
    out += centred(cx, cy, "Effects/rays.png", 8 * r, 8 * r, "cel-gold", "opacity:.3;mix-blend-mode:plus-lighter;")
    out += M.tint("Effects/vignette.png", WIDTH, 768, "cel-scrim", 0, 0)
    out += particles("p_star", ["cel-star", "cel-legend-4", "cel-flash"], 52, cx, cy + 40, WIDTH * 0.75, 768 * 0.75,
                     3, 9, 17)
    # the wings and the crown (layer 8), the left wing mirrored
    wing = 0.95 * size
    top = cy - 0.12 * size - wing / 2
    out += M.tint("Effects/wing.png", wing, wing, "cel-gold", cx + r - 0.22 * size, top)
    out += M.tint("Effects/wing.png", wing, wing, "cel-gold", cx - r + 0.22 * size - wing, top, "transform:scaleX(-1);")
    out += emblem(ladder, cx, cy, size, cat, apex, "ASCENSION")
    crown_w, crown_h = 0.62 * size, 0.31 * size
    out += M.tint("Effects/crown.png", crown_w, crown_h, "cel-gold", cx - crown_w / 2, cy - r + 0.12 * size - crown_h)
    below = form["ribbon"][3]
    out += ribbon(cx, cy + r * below, form, M.T("RANK_" + apex), "cel-gold")
    line_top = cy + r * below + form["ribbon"][1] / 2 + 16
    out += centre_text(line_top, M.T("CEL_APEX_" + apex), "TitleLarge")
    hall_top = line_top + 21 + 26
    out += centre_text(hall_top, M.T("CEL_HALL"), "H1", "cel-gold")
    out += centre_text(hall_top + 27, M.T("CEL_HALL_LINE", M.T("RANK_" + apex), M.number(pp)), "MonoMedium", "cel-text-2")
    out += centre_text(768 - 24 - 14, M.T("CEL_SKIP"), "Small", "cel-text-2", "opacity:.7;")
    return out


# name -> (caption in English and Italian, builder)
SCENES = [
    ("window", ("The window: Profile, Overview", "La finestra: Profilo, Panoramica"), overview),
    ("profile", ("Profile: the details of a category", "Profilo: i dettagli di una categoria"), profile),
    ("history", ("History: the ledger, with a voided event", "Cronologia: il registro, con un evento annullato"), history),
    ("settings", ("Settings: General", "Impostazioni: Generali"), settings),
    ("celebration-panel", ("Celebration of a new material (4.5 s): a still of the scene",
                           "Celebrazione di un nuovo materiale (4,5 s): un fotogramma"), panel_celebration),
    ("celebration-cinematic", ("Celebration of an apex rank (12 s): a still of the cinematic",
                               "Celebrazione di un rank apex (12 s): un fotogramma della cinematica"), cinematic),
]


def filename(name, lang):
    return f"ap-{name}-{lang}.webp"


def build(scene, lang):
    name, caption, builder = scene
    M.set_lang(lang)
    return M.page(name, caption[LANGS.index(lang)], builder())


def digest(data):
    return hashlib.sha256(data).hexdigest()


def media_path(placeholder):
    return os.path.join(M.MEDIA, *placeholder.split("#")[0].split("/"))


def fingerprint(page_html, read=None):
    """What a picture is drawn from: the renderer, the page and every media file the page names."""
    def from_disk(path):
        with open(path, "rb") as f:
            return f.read()
    read = read or from_disk
    h = hashlib.sha256()
    h.update(f"{RENDERER}\n{QUALITY}\n".encode())
    h.update(page_html.encode("utf-8"))
    for rel in sorted({p.split("#")[0] for p in PLACEHOLDER.findall(page_html)}):
        h.update(f"\n{rel} {digest(read(media_path(rel)))}".encode("utf-8"))
    return h.hexdigest()


def load_manifest():
    if not os.path.isfile(MANIFEST):
        return {}
    with open(MANIFEST, encoding="utf-8") as f:
        return json.load(f)


def stale(entry, source_hash, image):
    """Why a picture must be drawn again, or None. image = its bytes, or None when the file is missing."""
    if image is None:
        return "is missing"
    if not entry or entry.get("source") != source_hash:
        return "is out of date"
    if entry.get("image") != digest(image):
        return "is not the picture the manifest records"
    return None


def read_image(name):
    path = os.path.join(IMAGES, name)
    if not os.path.isfile(path):
        return None
    with open(path, "rb") as f:
        return f.read()


def unshown(names, texts):
    """The pictures that no wiki page of their language shows. texts: {page name: Markdown} of the wiki."""
    out = []
    for name in names:
        italian = name.endswith("-it.webp")
        if not any(f"/{name})" in t for page, t in texts.items() if page.endswith("-it") == italian):
            out.append(name)
    return out


def wiki_pages():
    folder = os.path.join(M.ROOT, "docs", "wiki")
    texts = {}
    for f in os.listdir(folder):
        if f.endswith(".md"):
            with open(os.path.join(folder, f), encoding="utf-8") as page:
                texts[f[:-3]] = page.read()
    return texts


def check(problems):
    """Called by tools/check_docs.py: every scene builds in both languages and has its picture, up to date, and nothing
    else is in the folder or the manifest; a wiki page of its language shows each picture."""
    how = "run python -X utf8 tools/make_mockups.py"
    try:
        manifest, known = load_manifest(), set()
        for scene in SCENES:
            for lang in LANGS:
                name = filename(scene[0], lang)
                known.add(name)
                why = stale(manifest.get(name), fingerprint(build(scene, lang)), read_image(name))
                if why:
                    problems.append(f"docs/specs/mockups/img/{name} {why}: {how}")
        for name in unshown(sorted(known), wiki_pages()):
            problems.append(f"docs/specs/mockups/img/{name}: no wiki page of its language shows it")
        if os.path.isdir(IMAGES):
            for f in sorted(set(os.listdir(IMAGES)) - known):
                problems.append(f"docs/specs/mockups/img/{f} is not made by tools/make_mockups.py (obsolete: delete it)")
        for name in sorted(set(manifest) - known):
            problems.append(f"docs/specs/mockups/manifest.json lists {name}, which no scene makes: {how}")
        # the check's own cases
        page = "<img src={{logo_64.tga}}>"
        one, two = fingerprint(page, lambda _: b"a"), fingerprint(page, lambda _: b"b")
        good = {"source": one, "image": digest(b"webp")}
        cases = [(good, one, b"webp", None), (good, two, b"webp", "is out of date"), (None, one, b"webp", "is out of date"),
                 (good, one, None, "is missing"), (good, one, b"edited", "is not the picture the manifest records")]
        if one == two or fingerprint(page + " ", lambda _: b"a") == one \
                or any(stale(e, s, i) != expected for e, s, i, expected in cases):
            problems.append("tools/make_mockups.py: the check does not notice a changed preview")
        shown = {"Home": "![a](../a-en.webp)", "Home-it": "![a](../a-en.webp)"}
        if unshown(["a-en.webp", "a-it.webp"], shown) != ["a-it.webp"]:
            problems.append("tools/make_mockups.py: the check does not notice a preview the wiki does not show")
    except Exception as e:  # noqa: BLE001 - a broken generator is a problem to report, not a crash
        problems.append(f"tools/make_mockups.py: the previews do not build: {type(e).__name__}: {e}")


# ---- drawing --------------------------------------------------------------------------------------------------------
def data_uri(placeholder):
    """A media file as the browser reads it: fonts as they are, textures as PNG (a crop when the placeholder asks)."""
    rel, _, crop = placeholder.partition("#crop=")
    path = media_path(rel)
    if rel.endswith(".ttf"):
        with open(path, "rb") as f:
            return "data:font/ttf;base64," + base64.b64encode(f.read()).decode("ascii")
    from PIL import Image
    with Image.open(path) as source:
        picture = source.convert("RGBA")
    if crop:
        x, y, w, h = (int(v) for v in crop.split(","))
        picture = picture.crop((x, y, x + w, y + h))
    out = io.BytesIO()
    picture.save(out, "PNG")
    return "data:image/png;base64," + base64.b64encode(out.getvalue()).decode("ascii")


def find_browser():
    pf, pf86 = os.environ.get("ProgramFiles", ""), os.environ.get("ProgramFiles(x86)", "")
    for path in (os.environ.get("CHROME", ""),
                 os.path.join(pf, "Google", "Chrome", "Application", "chrome.exe"),
                 os.path.join(pf86, "Microsoft", "Edge", "Application", "msedge.exe"),
                 os.path.join(pf, "Microsoft", "Edge", "Application", "msedge.exe")):
        if path and os.path.isfile(path):
            return path
    for name in ("google-chrome", "chromium", "chrome", "msedge"):
        if shutil.which(name):
            return shutil.which(name)
    sys.exit("No Chrome or Edge found: set the CHROME environment variable to its path.")


def render(browser, page_html, target, tmp):
    from PIL import Image
    cache = {}

    def put(m):
        if m.group(1) not in cache:
            cache[m.group(1)] = data_uri(m.group(1))
        return cache[m.group(1)]
    source = os.path.join(tmp, "page.html")
    shot = os.path.join(tmp, "page.png")
    with open(source, "w", encoding="utf-8", newline="\n") as f:
        f.write(PLACEHOLDER.sub(put, page_html))
    if os.path.exists(shot):
        os.remove(shot)
    subprocess.run([browser, "--headless=new", f"--user-data-dir={os.path.join(tmp, 'profile')}", "--disable-gpu",
                    "--hide-scrollbars", "--force-device-scale-factor=1", f"--window-size={WIDTH},{HEIGHT}",
                    "--virtual-time-budget=3000", f"--screenshot={shot}", "file:///" + source.replace("\\", "/")],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=120)
    with Image.open(shot) as picture:
        if picture.size != (WIDTH, HEIGHT):
            sys.exit(f"The browser drew {picture.size}, expected {(WIDTH, HEIGHT)}.")
        picture.convert("RGB").save(target, "WEBP", quality=QUALITY, method=6)


def main():
    args = sys.argv[1:]
    if "--check" in args:
        problems = []
        check(problems)
        print("\n".join(problems + [f"{len(problems)} problem(s)."]))
        return 1 if problems else 0
    only = next((a for a in args if not a.startswith("--")), None)
    os.makedirs(IMAGES, exist_ok=True)
    manifest, known, browser = load_manifest(), [], None
    tmp = tempfile.mkdtemp(prefix="ap-mockups-")
    try:
        for scene in SCENES:
            for lang in LANGS:
                name = filename(scene[0], lang)
                known.append(name)
                page_html = build(scene, lang)
                source_hash = fingerprint(page_html)
                if only:
                    if only not in scene[0]:
                        continue
                elif "--all" not in args and not stale(manifest.get(name), source_hash, read_image(name)):
                    continue
                browser = browser or find_browser()
                target = os.path.join(IMAGES, name)
                render(browser, page_html, target, tmp)
                manifest[name] = {"source": source_hash, "image": digest(read_image(name))}
                print(f"{name}  {os.path.getsize(target) / 1024:.0f} KB", flush=True)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    manifest = {k: manifest[k] for k in sorted(manifest) if k in known}
    with open(MANIFEST, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    total = sum(os.path.getsize(os.path.join(IMAGES, n)) for n in known if os.path.isfile(os.path.join(IMAGES, n)))
    print(f"{len(manifest)} previews, {total / 1024:.0f} KB in docs/specs/mockups/img/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
