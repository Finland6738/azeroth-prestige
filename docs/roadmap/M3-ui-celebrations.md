# M3 — Interface and celebrations

**Goal:** the window of the addon in the look of the owner's addon family, with placeholder badges, the profile at three levels, the readable history, the settings, and the celebration queue with all its blocking conditions.

**Exit criterion (in game):** `/prestige` opens the window with the Profile, History and Settings tabs in the Prestige theme (and in Nebula and Aurora); a promotion during combat or with an NPC window open is celebrated only afterwards (A3, A4); three promotions at once give one combined celebration with the Global first (A5); skip works after 2 s; the boost indicator shows on the minimap button while BOOSTED.

**Release:** `v0.3.0` after M3.12, with M2 ([D-52](../specs/SPEC-00-vision-scope.md)).

| Step | Title | Kind | Model | Effort |
|---|---|---|---|---|
| M3.1 | Specification of the interface (`ui-style.md`) | specification | Opus | high |
| M3.2 | Theme, assets, motion and widgets from Accord | standard on existing foundations | Sonnet | medium |
| M3.3 | Rank badges and emblem layers | standard tooling | Sonnet | high |
| M3.4 | Main window, minimap, compartment, boost indicator, About | UI | Sonnet | medium |
| M3.5 | Profile view, three levels | UI | Sonnet | medium |
| M3.6 | History view | UI | Sonnet | medium |
| M3.7 | Settings, accessibility options | UI | Sonnet | medium |
| M3.8 | Celebration queue and blocking conditions | many edge cases | Sonnet | high |
| M3.9 | Celebration renderers, skip and sounds | UI, protected input | Opus | high |
| M3.10 | Design previews and wiki pictures | documentation tooling | Sonnet | medium |
| M3.11 | M3 in-game checklist | checklist | Sonnet | low |
| M3.12 | Release preparation `v0.3.0` | release preparation | Sonnet | medium |

### M3.1 — Specification of the interface
- Branch: `step/m3-1-spec`
- Model: Opus · high
- Depends on: M2
- Spec: SPEC-08 §14, SPEC-09 §15, ADR 0014, 0016; Accord's `docs/specs/ui-style.md` (read only)
- Scope: `docs/specs/ui-style.md` (Italian): only the differences from Accord's: names and prefixes, the Prestige theme's colour tokens from the logo, the window layout (~820×560) and its tabs, badge sizes, the celebration panel and cinematic layers, accessibility (high contrast, reduce effects); views and switches of M3 (`ui`, `celebrations`); Q3-Q7 and Q14 applied as proposed. Also the **celebration prototype in the browser** (D-49, SPEC-09 §15.4): one scene for each of the four intensity levels, one for each family rite and the apex demotion, with timings, lights and particles, as a page the owner can open (placeholder vector shapes, no final art). The owner approves it before M3.9.
- Done when:
  - [x] Every view of M3 is laid out; the theme tokens are listed; every setting of §14.6 that M3 delivers is named.
  - *Done:* [`ui-style.md`](../specs/ui-style.md) (differences from Accord's: names, the Prestige theme from the logo with its contrast table, family and celebration tokens, the 820 × 560 window with tabs on top, every M3 view, badge geometry, the celebration layers, high contrast and reduce effects, the switches `ui` and `celebrations`, Q3-Q7 and Q14 applied), [SPEC-09 §15.4.1](../specs/SPEC-09-celebrations.md) (the timeline) and the prototype [`docs/prototypes/celebrations.html`](../prototypes/celebrations.html), checked offline by `check_docs.py`. New question Q35 (the duration setting with four levels). Run before M2 was complete, at the owner's request: M2.14 waits for the in-game content export.
  - [x] The celebration prototype shows the four levels, the five family rites and the demotion, and the owner has approved it.
  - *Done:* approved by the owner on 2026-11-30; [SPEC-09 §15.4](../specs/SPEC-09-celebrations.md) records the prototype as the approved reference of M3.9.
- Tests: `check_docs.py`.
- Docs: `ui-style.md`, SPEC-08, SPEC-09, specs index, CHANGELOG.
- Real client: nothing.

### M3.2 — Theme, assets, motion and widgets from Accord
- Branch: `step/m3-2-theme-widgets`
- Model: Sonnet · medium
- Depends on: M3.1
- Spec: ADR 0016, `ui-style.md`
- Scope: copy and rename `UI/Theme.lua` (Nebula, Aurora, Prestige; `DEFAULT_THEME`), `UI/Assets.lua`, `UI/Motion.lua`, `UI/Widgets/*`, `tools/make_media.py` (logo `logo_64`/`logo_256` from `assets/logo-source.png`, shapes, icons), `tools/make_fonts.py` and the three font families with their licences; `AzerothPrestige/Media/NOTICE.md` (ADR 0012); `docs/third-party.md` rows.
- Done when:
  - [x] Switching theme needs no `/reload`; no colour outside `UI/Theme.lua` (`check_addon.py`).
  - *Done:* `UI/Theme.lua` (Prestige by default, Nebula, Aurora, the family and celebration colours), `UI/Assets.lua`, `UI/Motion.lua` and `UI/Widgets/` copied from Accord (without `Provenance`); `tools/make_media.py`, `make_icons.py` (Material Symbols atlas), `make_fonts.py`; the logo, shapes, icons and the three OFL families in `Media/` with `NOTICE.md`; the media, colour and text checks in `check_addon.py`; `test_theme.lua`, `test_widgets.lua`. The `ui` switch stays off: nothing starts. Nothing checked in the real client.
- Tests: `test_theme.lua`, `test_widgets.lua`, a media check (every file listed, every font with its licence).
- Docs: `docs/third-party.md`, CHANGELOG.
- Real client: fonts and textures render.

### M3.3 — Rank badges and emblem layers
- Branch: `step/m3-3-badges`
- Model: Sonnet · high
- Depends on: M3.2
- Spec: SPEC-08 §14.5, §14.7 (the art bible of 2026-11-29, D-47), SPEC-02 §6.3, SPEC-11 Q31 (d)
- Scope (updated by M2.11 for the ladder of 35 ranks):
  - `tools/make_badges.py` draws original icons in a material-design style from simple vector shapes, with no image or icon set from outside: **104 material icons** (26 ranks × 4 divisions, more detail at each division), **9 apex icons** (Legend at 128×128), each with **1–4 pips** (none on the apex) and the **dot of its family colour** (white, green, blue, purple, orange), 64×64 and 16×16 `.tga`; the **9 "Ex-apex" seals**; the **9 emblems** (8 categories + Global);
  - the first version of the **celebration emblem layers** (transparent PNG, 256×256): 35 material frames (26 + 9 apex), 9 category symbols, 5 family rings, 4 Roman numerals;
  - `Badges/Provider.lua`: texture, coordinates and label for a rank (from `Ladder.StepInfo`, `RANK_<ID>`, `FAMILY_<ID>`), the layer stack of a celebration emblem, the high-contrast variant.
- Done when:
  - [x] Every one of the 104 steps and 9 apex ranks, every seal, emblem and emblem layer has a texture; silhouettes differ in greyscale; every family dot is readable at 16 px.
  - *Done:* `tools/make_badges.py` draws 559 files (`Media/Badges/` 506 `.tga`, 4.4 MB; `Media/Emblem/` 53 `.png`, 1.2 MB), identical at every run; `Badges/Provider.lua` (behind `ui` or `celebrations`, both off); `tools/check_badges.py` measures the dots at 16 px (solid core of the family colour, ring contrast at least 4.0:1), the pips and the greyscale differences of every pair; `test_badges_provider.lua`. The effect textures of `ui-style.md` §7.1 (rays, wings, crown, sheen, shock wave, rite tools, particles) were not in this scope: M3.9 draws them. New question Q36 (licence of the drawn badges), answered by the owner on 2026-11-30: reserved artwork (D-51). Nothing checked in the real client: readability at 16 px and the loading of PNG layers.
- Tests: `test_badges_provider.lua`, a check that every texture file exists.
- Docs: `docs/third-party.md` (drawn by the project's tool), CHANGELOG.
- Real client: readability at 16 px.

### M3.4 — Main window, minimap, compartment, boost indicator, About
- Branch: `step/m3-4-main-window`
- Model: Sonnet · medium
- Depends on: M3.3
- Spec: SPEC-08 §14.1, §14.8
- Scope: `UI/MainFrame.lua` (window, title bar with logo, tabs), `UI/Minimap.lua` (LibDBIcon, LDB broker), the addon compartment, the boost indicator and toast with reasons, `UI/About.lua` (credits per Q14, licences), `/prestige` toggles the window.
- Done when:
  - [x] The window opens, moves, remembers its position; the boost indicator follows the BOOSTED state with its tooltip.
  - *Done:* `UI/MainFrame.lua` (820 × 560, tabs Profile, History, Settings with placeholders for M3.5-M3.7, sub-pages), `UI/Minimap.lua` (LibDBIcon, broker, AddOn Compartment registered at run time), `UI/BoostIndicator.lua` (title tag, minimap dot, broker sign, ticking tooltip from the new `Boost:Reason`, group notice), `UI/About.lua` (Q14, licences as in Q36); `/prestige` toggles the window while `ui` is on. The switch stays off. `test_ui_shell.lua`, `test_boost_indicator.lua`. Nothing checked in the real client.
- Tests: `test_ui_shell.lua`, `test_boost_indicator.lua`.
- Docs: wiki *Interface Tour*, *About* (both languages), CHANGELOG.
- Real client: the window and the minimap button.

### M3.5 — Profile view, three levels
- Branch: `step/m3-5-profile`
- Model: Sonnet · medium
- Depends on: M3.4
- Spec: SPEC-08 §14.2 (Q3)
- Scope: `UI/ProfileView.lua`: Overview (Global badge, 8 categories with progress bars, `vr` placeholder until M4), Category Details (rank timeline, PP to the next division and to the apex threshold), the title roll (empty until M6), Statistics (counters per rule).
- Done when:
  - [x] Every level shows the local character's data in both languages and all themes.
  - *Done:* `UI/ProfileView.lua`: the pages Overview (a category opens its details in its place), Titles (empty until M6) and Statistics (counters per rule, best weeks, distribution); `RULE_<ID>` names for every rule; `test_profile_view.lua`. The `ui` switch stays off. Nothing checked in the real client.
- Tests: `test_profile_view.lua`.
- Docs: wiki *Profile* (both languages), CHANGELOG.
- Real client: the profile.

### M3.6 — History view
- Branch: `step/m3-6-history`
- Model: Sonnet · medium
- Depends on: M3.4
- Spec: SPEC-08 §14.1 (Cronologia), §14.8
- Scope: `UI/HistoryView.lua`: the ledger with filters per category, the rule explained, PP, voided events struck through with their reason (`BOOST:G`, `ALT`), compacted totals.
- Done when:
  - [x] A ledger of 5 000 events scrolls without stalls (pooled rows).
  - *Done:* `UI/HistoryView.lua`: the ledger newest first with a chip per tracked category and **Show voided**, the rule explained in each row's tooltip, PP, voided events struck through with their reason in words (code in the tooltip), compacted totals per rule at the end. `test_history_view.lua` scrolls 5 000 events to the end with a pool of 12 rows (40 at most) and checks that no frame or region is made. Frame times and scrolling are not checked in the real client; the high-contrast label of voided events comes with M3.7.
- Tests: `test_history_view.lua`.
- Docs: wiki *History* (both languages), CHANGELOG.
- Real client: scrolling.

### M3.7 — Settings, accessibility options
- Branch: `step/m3-7-settings`
- Model: Sonnet · medium
- Depends on: M3.4
- Spec: SPEC-08 §14.6 (the parts of M3), §18
- Scope: `UI/Settings.lua` in the window and in the game's settings (`Settings.RegisterCanvasLayoutCategory`): appearance (theme, font, animations), celebrations (duration 3-15 s, skip, blocking conditions, preview), sounds, accessibility (high contrast, reduce effects), debug; settings saved with a Config migration if needed.
- Done when:
  - [x] Every setting changes behaviour without `/reload`; defaults match the spec.
  - *Done:* `UI/Settings.lua` (the page Settings → General and the canvas page of the game's Settings window): Appearance, Celebrations and Sounds (only with `celebrations`), Accessibility, Debug; the new keys in `Core/Config.lua` with `Config:Setting`, no migration (schema 2, only new optional keys); high contrast on tokens, thin bars, badges and History; `Timeline.Scale` for Q35. Celebration and sound settings and **Reduce effects** are saved and read by M3.8-M3.9; the preview waits for `/azp celebrate` (M3.9). `test_settings.lua`. Both switches stay off. Nothing checked in the real client.
- Tests: `test_settings.lua`.
- Docs: wiki *Settings* (both languages), CHANGELOG.
- Real client: the game's settings window.

### M3.8 — Celebration queue and blocking conditions
- Branch: `step/m3-8-celebration-queue`
- Model: Sonnet · high
- Depends on: M3.4
- Spec: SPEC-09 §15.2-§15.3 (Q4, Q6, Q7)
- Scope: `Celebrations/Queue.lua` (the state machine IDLE, QUEUED, WAITING, PLAYING, SUSPENDED; combining within 3 s; persistence in `celebrationQueue`; older than 24 h → one toast), `Celebrations/Conditions.lua` (combat, encounter, NPC interaction, blocking panels, map → suspend, automatic transports, cinematics, loading screens, dead or ghost).
- Done when:
  - [x] Every transition of the state machine is tested; A3, A4, A5 pass offline.
  - *Done:* `Celebrations/Queue.lua` (the five states, combining within 3 s with the Global first, the levels division, material, family, apex and demotion, the saved `celebrationQueue`, the summary after 24 h, `AddApex` and `AddDemotion` for M6, `SetPlayer` for M3.9) and `Celebrations/Conditions.lua` (the nine conditions of SPEC-09 §15.3); `test_celebration_queue.lua` drives a stub player. Ships and zeppelins are recognised by a heuristic (moving at speed 0), since no API is known. The `celebrations` switch stays off. No condition is checked in the real client.
- Tests: `test_celebration_queue.lua`.
- Docs: SPEC-09 if anything changed, CHANGELOG.
- Real client: each blocking condition (checklist).

### M3.9 — Celebration renderers, skip and sounds
- Branch: `step/m3-9-celebration-render`
- Model: Opus · high
- Depends on: M3.8
- Spec: SPEC-09 §15.4, SPEC-08 §18 (reduce effects)
- Scope: the effect textures of `ui-style.md` §7.1 and §7.3 (rays, apex wings and crown, sheen, shock wave, rite tools, particle flipbooks), drawn by the project's tools; the four intensity levels of SPEC-09 §15.4 as approved in the M3.1 prototype: `Celebrations/ToastView.lua` (division), `Celebrations/PanelView.lua` (material), `Celebrations/SceneView.lua` (family, with the rite of each family), `Celebrations/CinematicView.lua` (apex and Legend, `FULLSCREEN_DIALOG`, dimmed background) and the apex demotion animation; emblems built from layers animated with `AnimationGroup`; skip after 2 s with an `OnKeyDown` frame that propagates every key but ESC and is active only out of combat (`SetPropagateKeyboardInput`), `Celebrations/Sounds.lua` (two sets, audio channel; placeholder `.ogg` made by the project or none), `/azp celebrate test <tier>`.
- Done when:
  - [x] Skip never swallows a key other than ESC and never runs in combat; reduce effects removes particles and flashes.
  - *Done:* `tools/make_effects.py` draws the 18 effect textures of `Media/Effects/` (rays, wing, crown, sheen, shock wave, aura, vignette, rune, the rite tools hammer, stream, shard and flame, six particle flipbooks; 126 KB, reserved artwork); `Celebrations/Timeline.lua` has the phases of the approved prototype; `Fx.lua` (director on the Scheduler, animations, particle pool, emblem), `Rites.lua` (the five rites), `Stage.lua`, `ToastView.lua`, `PanelView.lua`, `SceneView.lua`, `CinematicView.lua` (`FULLSCREEN_DIALOG`), `DemotionView.lua`, `Sounds.lua` (two sets and the channel; no sound file yet) and `Player.lua` (the player of the queue, the skip key frame, `/azp celebrate test <level>` in every build, as the Settings preview needs it). New `Compat.Sound` and `Compat.UI.InLockdown`. `test_celebration_views.lua` (44 tests). Both switches stay off. Nothing checked in the real client.
- Tests: `test_celebration_views.lua`.
- Docs: wiki *Celebrations* (both languages), CHANGELOG.
- Real client: keyboard propagation, full-screen layer, sounds.

### M3.10 — Design previews and wiki pictures
- Branch: `step/m3-10-previews`
- Model: Sonnet · medium
- Depends on: M3.5-M3.9
- Spec: ADR 0014
- Scope: `tools/mockup_lib.py`, `tools/make_mockups.py` adapted from Accord and Unspoken: previews of the window, profile, history, settings, a panel and a cinematic celebration, in English and Italian, invented data; `check_docs.py` runs its check; README and wiki show them.
- Done when:
  - [x] Every preview is up to date (`check_docs.py`) and every wiki page with a picture has its Italian twin with the same picture name.
  - *Done:* `tools/make_mockups.py` and `tools/mockup_lib.py` draw six scenes (window, profile, history, settings, panel and cinematic celebration) in English and Italian with invented data into `docs/specs/mockups/img/` (12 WebP, about 0.4 MB), with a manifest that `check_docs.py` compares without a browser; both READMEs and the wiki pages Home, Interface Tour, Profile, History, Settings and Celebrations show them. The picture of a language is `<name>-en` / `<name>-it`, and the twin check compares the name. The History preview shows that the *When* column (128 points) cuts a date with its time in the addon's mono font: to check in the client and fix apart.
- Tests: `check_docs.py`.
- Docs: READMEs, wiki, CHANGELOG.
- Real client: nothing.

### M3.11 — M3 in-game checklist
- Branch: `step/m3-11-checklist`
- Model: Sonnet · low
- Depends on: M3.10
- Scope: `docs/checklists/M3.md`: window, themes, profile, history, settings, every blocking condition, skip, sounds, boost indicator.
- Done when:
  - [x] The checklist covers the exit criterion and the "real client" items of M3.
  - *Done:* [`docs/checklists/M3.md`](../checklists/M3.md): 44 numbered steps plus the sub-steps of the blocking conditions and the boost (how to turn the two switches on before M3.12 by editing the installed `Core/Features.lua`, the window, themes, profile, history, settings, levels and rites with `/azp celebrate test` and `/azp sim`, each blocking condition, A3-A5, skip, duration, reduce effects, silent sounds, boost warning, 16 px badges, Italian). The `/azp sim` sequences were checked offline. Not run in the game.
- Tests: `check_docs.py`.
- Docs: `docs/checklists/README.md`, CHANGELOG.
- Real client: the owner runs it.

### M3.12 — Release preparation `v0.3.0`
- Branch: `step/m3-12-release-prep`
- Model: Sonnet · medium
- Depends on: M3.11
- Scope: as M1.12, for `0.3.0`; switches `ui` and `celebrations` on.
- Done when:
  - [x] Dry run green, zip inspected (fonts and media with `NOTICE.md`), changelog section `0.3.0`.
  - *Done:* `ui` and `celebrations` are on (M2 stays on, M4 and later off, proved by `Tests/test_features.lua`); the release carries M2 too and there is no `v0.2.0` ([D-52](../specs/SPEC-00-vision-scope.md), amendment of [ADR 0015](../adr/0015-one-version-per-milestone.md)). [Dry run](https://github.com/Finland6738/azeroth-prestige/actions/runs/46456985687) green on the step branch (commit `70d871d`, no `draft_tag`, nothing published): 763 files in one `AzerothPrestige/` folder, 3,774,697 bytes zipped and 9,552,550 unpacked: the addon, the three pinned libraries, `Media/` with `NOTICE.md`, the fonts with their licence texts, `LICENSE`, `LICENSING.md`, `LICENSE-CONTENT.md` and the `CHANGELOG.md` the packager writes from the git history; no test, tool, doc, probe or prototype. `sim`, `export` and `where` cannot run from it (`tools/check_package.py`). Status updated in both READMEs and the wiki. The tag `v0.3.0` is the coordinator's, after the owner's go-ahead; the zip has not been loaded in the game.
- Tests: the whole suite.
- Docs: CHANGELOG, READMEs, wiki *Home*.
- Real client: the zip loads.
