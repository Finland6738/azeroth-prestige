# Third-party material and licences

Azeroth Prestige has a mixed licence: the code is GPL-3.0-or-later, the artwork and sounds are all rights reserved, the
documentation is CC BY 4.0 ([LICENSING.md](../LICENSING.md)). This page records where every library, font, picture and
sound that ships with the addon, or that the repository holds, comes from and under which licence. It is the single place
to update when one is added; a media check (`tools/check_addon.py`) fails when a file of
`AzerothPrestige/Media/` is missing from it (the generated folders `Media/Badges/`, `Media/Emblem/` and `Media/Effects/`
are listed as folders, with their tool).

## Libraries (embedded by the packager, never committed)

Pinned in [`.pkgmeta`](../.pkgmeta) and downloaded by `tools/kit.py fetch` (or `tools/fetch_libs.py`, which hands it the command) for development.

| Library | Version | Licence | Used for |
|---|---|---|---|
| Ace3 (AceAddon, AceEvent, AceLocale, AceConsole, CallbackHandler, LibStub, ChatThrottleLib) | `Release-r1403` | its own terms (BSD-style; LibStub public domain) | addon structure, events, locales, commands, the pace of the messages; the package holds all of Ace3, `embeds.xml` loads only these parts |
| LibDataBroker-1.1 | `v1.1.4` | its own terms | the data broker |
| LibDBIcon-1.0 | `v8.0.4` | its own terms | the minimap button |
| [azeroth-lib](https://github.com/Finland6738/azeroth-lib) | `v1.0.0` | MIT, Copyright (c) 2026 Finland6738; its `LICENSE` ships in the package | the internal event bus (`AzerothLib-Bus-1.0`), the timers (`AzerothLib-Timers-1.0`), the guarded calls to the game (`AzerothLib-Safe-1.0`), who the player is and whether a fight or a chat lockdown is on (`AzerothLib-Client-1.0`), the diagnostic report (`AzerothLib-Report-1.0`), the messages between players (`AzerothLib-Comm-1.0`) and long work cut into slices (`AzerothLib-Jobs-1.0`); the package holds all its modules, `embeds.xml` loads only those in use ([ADR 0020](adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)) |

**[azeroth-kit](https://github.com/Finland6738/azeroth-kit)** (`v1.1.0`, GPL-3.0, same owner) is fetched into the same folder for development and is **not in the
package**: nothing loads it yet ([ADR 0022](adr/0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md)). Its `tools/kit.py` is copied, unchanged, into `tools/`.
When the kit ships, its fonts and icons and their licences are added to this page.

LibSerialize and LibDeflate are not needed: the messages of M4 are plain text with fixed fields ([SPEC-06 §12.1.2](specs/SPEC-06-network-protocol.md)). AceComm is not loaded either: azeroth-lib's *Comm* sends the messages, with the `ChatThrottleLib.lua` that is inside Ace3.

## The logo (`assets/`)

| File | Origin | Licence |
|---|---|---|
| `assets/logo-source.png` | The project's logo (1024×1024), made for Azeroth Prestige with an image generation tool and chosen by the owner, 2026-11-26 | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `assets/logo-icon.jpg` | The same logo drawn for small sizes (1024×1024), supplied by the owner, 2026-12-29 | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |

`tools/make_media.py` derives the two in-game logo files of the table below from the second.

## The media of the addon (`AzerothPrestige/Media/`)

Every file of the folder is listed here; `tools/check_addon.py` fails when one is missing. The folder ships
[`NOTICE.md`](../AzerothPrestige/Media/NOTICE.md), which says which files are all rights reserved.

| File | Origin | Licence |
|---|---|---|
| `Media/NOTICE.md` | written for the project | CC BY 4.0 |
| `Media/logo_64.tga`, `Media/logo_256.tga` | `assets/logo-icon.jpg`, cut and resized by `tools/make_media.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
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

## Badges, emblems and celebration layers (M3.3)

Drawn by the project's own tool, `tools/make_badges.py`, from simple vector shapes (polygons, circles and curves
written in that file): **no picture, icon set, font or texture from outside** is read, and no AI image tool is used. The
tool is code (GPL-3.0-or-later); the pictures it makes are artwork of Azeroth Prestige
([LICENSING.md](../LICENSING.md), [SPEC-11 Q36](specs/SPEC-11-risks-open-questions.md)). Running the tool again
makes the same files (`--check` compares them), and `tools/check_badges.py` checks them (run by `tools/check_docs.py`). The small badges are
meant to stay (SPEC-08 §14.7); the celebration layers are a first version, to be refined later.

| Files | Content | Origin | Licence |
|---|---|---|---|
| `Media/Badges/rank_<rank>_<division>[_16][_hc].tga` (416) | the 26 material ranks × 4 divisions, 64×64 and 16×16, normal and high contrast | drawn by `tools/make_badges.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/Badges/apex_<rank>[_16][_hc].tga` (36) | the 9 apex ranks, 64×64 (Legend 128×128) and 16×16 | drawn by `tools/make_badges.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/Badges/seal_<rank>[_hc].tga` (18) | the 9 historic "Ex-apex" seals, 32×32 | drawn by `tools/make_badges.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/Badges/cat_<category>[_16][_hc].tga` (36) | the emblems of the 8 categories and of the Global, 64×64 and 16×16 | drawn by `tools/make_badges.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/Emblem/frame_<rank>.png` (35), `symbol_<category>.png` (9), `ring_<family>.png` (5), `numeral_<1-4>.png` (4) | the celebration emblem layers, 256×256 transparent PNG | drawn by `tools/make_badges.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |

## Celebration effects (M3.9)

Drawn by the project's own tool, `tools/make_effects.py`, from simple vector shapes and gradients written in that file,
like the badges above: **no picture, texture or sound from outside**, nothing taken from another game, no AI image tool.
The tool is code (GPL-3.0-or-later); the textures are artwork of Azeroth Prestige, reserved like the emblem layers
(D-51, [LICENSING.md](../LICENSING.md)). `--check` proves the tool makes the same files; `tools/check_addon.py` checks
that `Media/Effects/` holds exactly its files, in their sizes.

| Files | Content | Origin | Licence |
|---|---|---|---|
| `Media/Effects/rays.png`, `wing.png`, `crown.png`, `sheen.png`, `shock.png`, `aura.png`, `vignette.png`, `rune.png` (8) | the lights of the celebrations: rays, apex wing and crown, sheen, shock wave, Legend's aura, the vignette of the cinematic, a rune (white, tinted by the game) | drawn by `tools/make_effects.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/Effects/hammer.png`, `stream.png`, `shard.png`, `flame.png` (4) | the tools of the family rites (the flame is a 4 × 4 flipbook) | drawn by `tools/make_effects.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |
| `Media/Effects/p_<kind>.png` (6) | the particles spark, ember, shard, star, dust and steam, 4 × 4 flipbooks of 16 × 16 | drawn by `tools/make_effects.py` | all rights reserved, [LICENSE-CONTENT.md](../LICENSE-CONTENT.md) |

## Sounds

None yet: `Celebrations/Sounds.lua` (M3.9) knows the names of the jingles and plays only the files listed in it, and
none is listed. The final sounds, made with an AI tool whose terms are checked (D-49), come in a later step. No Blizzard artwork, icon, texture, font or sound is included.
