# Third-party material and licences

Azeroth Prestige has a mixed licence: the code is GPL-3.0-or-later, the artwork and sounds are all rights reserved, the
documentation is CC BY 4.0 ([LICENSING.md](../LICENSING.md)). This page records where every library, font, picture and
sound that ships with the addon, or that the repository holds, comes from and under which licence. It is the single place
to update when one is added; a media check (`tools/check_addon.py`) fails when a file of
`AzerothPrestige/Media/` is missing from it.

## Libraries (embedded by the packager, never committed)

Pinned in [`.pkgmeta`](../.pkgmeta) and downloaded by `tools/fetch_libs.py` (from M1.2) for development and CI.

| Library | Version | Licence | Used for |
|---|---|---|---|
| Ace3 (AceAddon, AceEvent, AceComm, AceDB, AceLocale, AceConsole, CallbackHandler, LibStub, ChatThrottleLib) | `Release-r1403` | its own terms (BSD-style; LibStub public domain) | addon structure, events, comms with throttling, saved data, locales, commands |
| LibDataBroker-1.1 | `v1.1.4` | its own terms | the data broker |
| LibDBIcon-1.0 | `v8.0.4` | its own terms | the minimap button |

LibSerialize and LibDeflate will be added only if the M0 check V14 finds `C_EncodingUtil` missing.

## The logo (`assets/`)

| File | Origin | Licence |
|---|---|---|
| `assets/logo-source.png` | The project's logo (1024×1024), made for Azeroth Prestige with an image generation tool and chosen by the owner, 2026-11-26 | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |

`tools/make_media.py` derives the two in-game logo files of the table below from it.

## The media of the addon (`AzerothPrestige/Media/`)

Every file of the folder is listed here; `tools/check_addon.py` fails when one is missing. The folder ships
[`NOTICE.md`](../AzerothPrestige/Media/NOTICE.md), which says which files are all rights reserved.

| File | Origin | Licence |
|---|---|---|
| `Media/NOTICE.md` | written for the project | CC BY 4.0 |
| `Media/logo_64.tga`, `Media/logo_256.tga` | `assets/logo-source.png`, resized by `tools/make_media.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/rr_fill_4.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_fill_8.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_fill_12.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_fill_16.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_fill_18.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_fill_20.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_fill_28.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_4.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_8.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_12.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_16.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_18.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_20.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring_28.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring2_4.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/rr_ring2_16.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/shadow.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/glow_s.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/glow_l.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/pill.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/circle.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |
| `Media/blob_radial.tga` | drawn by `tools/make_media.py` (white shape, tinted by the theme) | GPL-3.0-or-later |

### Icons

| File | Origin | Licence |
|---|---|---|
| `Media/symbols.tga` | the glyphs of Google's Material Symbols Rounded listed in `tools/make_icons.py`, rendered into one atlas; source <https://github.com/google/material-design-icons>, commit `10ecc14790612ca8fd164e3f4ffe9c16fc50d5b7`, checked by SHA-256 (the font itself is not shipped) | Apache License 2.0 |
| `Media/symbols-LICENSE.txt` | the licence text of that repository | Apache License 2.0 |

### Fonts

Copied byte for byte by `tools/make_fonts.py` from the same owner's Azeroth Accord, which has them from Finland Dragon
Credit Points. Outfit and JetBrains Mono are static, Latin-subset instances of the variable fonts of
<https://github.com/google/fonts> (no Reserved Font Name); Orbitron is the original author's file
(<https://github.com/theleagueof/orbitron>), unmodified, because it declares the Reserved Font Name "Orbitron".

| File | Family | Licence |
|---|---|---|
| `Media/Fonts/Outfit-Regular.ttf`, `Media/Fonts/Outfit-Medium.ttf`, `Media/Fonts/Outfit-SemiBold.ttf` | Outfit | SIL OFL 1.1 |
| `Media/Fonts/Outfit-OFL.txt` | its licence text | SIL OFL 1.1 |
| `Media/Fonts/JetBrainsMono-Regular.ttf`, `Media/Fonts/JetBrainsMono-Medium.ttf` | JetBrains Mono | SIL OFL 1.1 |
| `Media/Fonts/JetBrainsMono-OFL.txt` | its licence text | SIL OFL 1.1 |
| `Media/Fonts/Orbitron-Bold.ttf` | Orbitron | SIL OFL 1.1 |
| `Media/Fonts/Orbitron-OFL.txt` | its licence text | SIL OFL 1.1 |

## Badges and sounds

None yet. From M3.3 the placeholder badges drawn by the project's own tools (code licence), and later the final badges,
emblems, frames and sounds (all rights reserved). No Blizzard artwork, icon, texture, font or sound is included.
