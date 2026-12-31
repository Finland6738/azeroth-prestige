# Licensing

Azeroth Prestige has **three licences**, one for each kind of work in the repository. In short:

| What | Files | Licence |
|---|---|---|
| **Code**: the addon, its rulesets and data tables, tests, tools and workflows | everything not listed below, for example `AzerothPrestige/` (except its artwork and sounds), the `.toc` file, `Tests/`, `tools/`, `.github/` | **GPL-3.0-or-later** ([`LICENSE`](LICENSE)) |
| **Artwork and sounds**: the logo, rank badges, category emblems, seals, celebration emblem layers, profile frames, particles and sounds | `assets/`, and the badge, emblem, frame, particle and sound files of `AzerothPrestige/Media/` (listed in [docs/third-party.md](docs/third-party.md)) | **All rights reserved**, with the permitted uses listed in [`LICENSE-CONTENT.md`](LICENSE-CONTENT.md) |
| **Documentation** | `README.md`, `README.it.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `ROADMAP.md`, `CHANGELOG.md`, `LICENSING.md`, `CLAUDE.md`, `docs/` (specification, ADRs, roadmap, wiki, checklists and preview images) except its code | **CC BY 4.0** ([legal code](https://creativecommons.org/licenses/by/4.0/legalcode)) |

Copyright © 2026 Finland6738 and the contributors. The reasons for this choice are in
[ADR 0012](docs/adr/0012-licensing-gpl-code-cc-docs-reserved-art.md).

## Code: GPL-3.0-or-later

You may use, study, change and share the code under the terms of the GNU General Public License, version 3 or (at your
option) any later version. If you distribute the code or a modified version of it, it must stay under the same licence,
with its source available and the copyright notices kept. The full text is in [`LICENSE`](LICENSE).

The rulesets (`AzerothPrestige/Data/Ruleset_v*.lua`) and the other data tables are code: every client must be able to read
them to recompute anybody's points ([ADR 0003](docs/adr/0003-points-recomputed-from-events.md)).

### The name is not licensed (GPL-3.0, section 7(e))

The licence does not grant rights to the name **"Azeroth Prestige"** or to the project's identity. A modified version
that you distribute to others must have a different name, must say that it is modified, and must not present itself as
the official addon or be published under this project's name on addon sites. Distributing the unmodified official release
is not affected.

## Artwork and sounds: all rights reserved

The logo, the rank badges, the category emblems, the historic seals, the profile frames, the particles and the sounds are
the visual and audio identity of the project. They are **not** under an open licence. You may use them as part of the
addon, show them in screenshots, videos and streams, and propose improvements to this project; anything else needs
written permission. The full terms are in [`LICENSE-CONTENT.md`](LICENSE-CONTENT.md).

A version of the addon built from the GPL code must therefore ship **its own artwork and sounds**, unless the owner gives
written permission.

The artwork and sound files are a **separate work** distributed together with the GPL program, under their own terms. The
media folder of the addon carries a [`NOTICE.md`](AzerothPrestige/Media/NOTICE.md) that says so, names the licence and the owner
(Finland6738) and links [`LICENSE-CONTENT.md`](LICENSE-CONTENT.md).

The plain interface shapes drawn by the project's own tools (the white shapes of `tools/make_media.py`) are generated
by GPL code and covered by the code licence. The badges, seals, emblems and celebration layers that
`tools/make_badges.py` draws are artwork, all rights reserved: the small badges are meant to be the final ones
([SPEC-08 §14.7](docs/specs/SPEC-08-ui-badges.md); the owner's answer to
[SPEC-11 Q36](docs/specs/SPEC-11-risks-open-questions.md)). The tool itself is code.
The icons (`Media/symbols.tga`) are glyphs of Google's Material Symbols, under the Apache License 2.0.

## Contributions

By opening a pull request you agree to the terms in [CONTRIBUTING.md](CONTRIBUTING.md#licensing-of-contributions): code
under GPL-3.0-or-later, documentation under CC BY 4.0, and for artwork and sounds a licence to the project owner that
allows them to be distributed with the addon and relicensed in the future. You keep the copyright of what you make.

This is not legal advice: if the project gains commercial value, a specialist should review these terms.

## Fonts and third-party libraries

The fonts that ship with the addon are under the SIL Open Font License 1.1, each with its licence
text. The libraries (Ace3, LibDataBroker, LibDBIcon, azeroth-lib) keep their own licences and are added by the packager. The list,
with the origin and the licence of each file, is [docs/third-party.md](docs/third-party.md). No Blizzard artwork is
included.

## Third-party names

World of Warcraft®, Azeroth and the names of places and characters of the game are trademarks or works of Blizzard
Entertainment, Inc. Azeroth Prestige is an independent fan project, not affiliated with or endorsed by Blizzard; these
licences cover only the original work of the project. The addon follows Blizzard's UI Add-On Development Policy: it is
free of charge and its code is visible to everyone.
