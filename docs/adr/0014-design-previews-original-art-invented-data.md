# 0014. Design previews: original art, invented data, drawn from the addon's texts

- Status: Accepted
- Date: 2026-11-26 (as in Azeroth Accord, ADR 0019 there)

## Decision

1. Until the owner takes screenshots in the game, the pictures of the wiki and the READMEs are **design previews, not screenshots**, and say so in a strip at the bottom of every image.
2. They are drawn from the addon's own layout and **locale texts** by `tools/make_mockups.py` (from M3), so they cannot disagree with the interface, and the Italian previews come from `itIT`.
3. **Original art only**: the addon's logo, its own badges and shapes, the fonts it ships; no game screenshot, icon, texture or font, nothing loaded from a network.
4. **Invented data**: characters, guilds, realms and points are made up; no real player appears.
5. WebP, quality 80, under `docs/specs/mockups/`; `tools/check_docs.py` fails when a preview is missing or out of date.

## Applied in M3.10

- `tools/make_mockups.py` and `tools/mockup_lib.py`; the pictures are `docs/specs/mockups/img/ap-<scene>-<lang>.webp` (the wiki publishes every image in one flat folder, so the language is in the name). A wiki page shows the picture of its language; the twin check compares the pictures without that suffix.
- "Out of date" is decided without a browser: `docs/specs/mockups/manifest.json` keeps, for each picture, a fingerprint of the page it was drawn from and of every media file the page uses, and the hash of the picture.
- The tool reads from the addon the texts, the theme tokens, the fonts and icons, the ladder, the window size, the History column widths, the celebration forms and the tracker switches. The placement of the pieces is written again in the scenes: **a change of a view's layout needs its scene to follow**, which the check cannot see.
- The previews show the interface as with the M3 switches on, in the Prestige theme.

## Consequences

- Positive: a manual with pictures before the first run in the game; no licensing question about game art.
- Negative: previews can differ from the real window and must be regenerated when a view changes.
