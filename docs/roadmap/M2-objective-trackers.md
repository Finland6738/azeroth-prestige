# M2 — Objective trackers: Delver, Adventurer, Pathfinder, Artisan

**Goal:** the four categories whose events the game itself confirms, each with its tracker behind its switch, plus the one-time backfill at the first install.

**Exit criterion (in game):** a full dungeon clear in a group gives the Delver points of §7.2 to every member with the addon (A1, A12 without witnesses yet); a quest turn-in, a new flight path, a new sub-zone and a skill-up add their rules; a character already advanced gets its backfill with a single "Welcome" message; nothing is counted while BOOSTED.

**Release:** `v0.3.0`, together with M3, after step [M3.12](M3-ui-celebrations.md#m312--release-preparation-v030); there is no `v0.2.0` (the owner's decision of 2026-11-30, [D-52](../specs/SPEC-00-vision-scope.md)).

| Step | Title | Kind | Model | Effort |
|---|---|---|---|---|
| M2.1 | Specification of the trackers (after M0) | specification | Opus | high |
| M2.2 | Tracker framework and content tables | non-trivial data logic | Opus | medium |
| M2.3 | Delver | many edge cases | Sonnet | high |
| M2.4 | Adventurer | many edge cases | Sonnet | high |
| M2.5 | Pathfinder | many edge cases | Sonnet | high |
| M2.6 | Artisan (own crafting) | many edge cases | Sonnet | high |
| M2.7 | Backfill | non-trivial data logic | Opus | medium |
| M2.8 | Switches on and `/azp stats` per category | standard | Sonnet | medium |
| M2.9 | M2 in-game checklist | checklist | Sonnet | low |
| M2.10 | Content export and generator (`/azp export content`, `/azp where`, `tools/gen_content.py`) | non-trivial data logic | Opus | medium |
| M2.11 | Ladder of 35 ranks in five families | specification, data migration | Opus | high |
| M2.12 | Ladder pacing in years and Global × 8 | non-trivial data logic | Opus | medium |
| M2.13 | Observed bosses and complete zones | non-trivial data logic | Opus | high |
| M2.14 | Release preparation `v0.2.0` | release preparation | Sonnet | medium |

### M2.1 — Specification of the trackers
- Branch: `step/m2-1-spec`
- Model: Opus · high
- Depends on: M1, M0.9 (the results; if M0 is not done, the step writes the assumptions and marks them)
- Spec: SPEC-03 §7.2-§7.6, §7.9; SPEC-02 §8.3-§8.7; `docs/spike/M0-results.md`
- Scope: for each of the four categories, the final event sources, the eligibility rules (AFK, ≥ 50% of the encounter, same instance), the context keys, the anti-boost hooks; the source of content levels (risk R13) and the shape of `Data/Encounters.lua`, `Quests.lua`, `Zones.lua`, `Secrets.lua`; switches `delver`, `adventurer`, `pathfinder`, `artisan`, `backfill`.
- Done when:
  - [x] Every rule of the four categories has a source confirmed by M0 or a marked assumption; the content tables are specified.
  - *Done:* [SPEC-03 §7.12](../specs/SPEC-03-activity-catalog.md) and [SPEC-01 §9.12](../specs/SPEC-01-platform-architecture.md). The M0 probe has not been run yet, so every source is a 🔍 assumption (I1-I22, each with its probe check and fallback) until M0.9; the content tables add `Data/Professions.lua`; new owner questions Q26-Q30.
- Tests: `check_docs.py`.
- Docs: SPEC-03, SPEC-01, SPEC-11, CHANGELOG.
- Real client: nothing.

### M2.2 — Tracker framework and content tables
- Branch: `step/m2-2-tracker-framework`
- Model: Opus · medium
- Depends on: M2.1
- Spec: SPEC-03 conventions, SPEC-02 §8.3, §8.5
- Scope: `Trackers/Base.lua` (build a `PrestigeEvent` with context `pl`, `gmx`, `l`; eligibility; anti-alt hook for counterparties in `myChars`; hand-off to the Ledger), the content tables of M2.1 with their generator or curation notes (no data copied from third-party databases), the mock events they need.
- Done when:
  - [x] An event built by the framework reaches the ledger with its context and is voided when BOOSTED.
  - *Done:* `Trackers/Base.lua` with the Compat accessors of SPEC-01 §9.12.3 and the mock `Tests/mock/69_trackers.lua`; `Tests/test_trackers_base.lua` proves the path with a fake tracker (`pl`, `gmx`, `l` in the ledger, `BOOST:G` when BOOSTED, `ALT` for a counterpart in `myChars`). The five content tables ship empty (format, readers, curation notes; Q29), checked by `Tests/test_content.lua` with made-up data in `Tests/fixtures/content_sample.lua`. `/azp export content` and `tools/gen_content.py` wait for M0.9.
- Tests: `test_trackers_base.lua`, mock additions.
- Docs: CHANGELOG.
- Real client: nothing.

### M2.3 — Delver
- Branch: `step/m2-3-delver`
- Model: Sonnet · high
- Depends on: M2.2
- Spec: SPEC-03 §7.2, SPEC-02 §8.6.2 (encounters, clears)
- Scope: `Trackers/Delver.lua` behind `delver`: `DEL_BOSS`, `DEL_BOSS_RAID`, `DEL_FIRST_KILL`, `DEL_CLEAR`, `DEL_FULL_CLEAR`, `DEL_FIRST_FULL_CLEAR`, `DEL_PROGRESS`, `DEL_WIPE_LEARN`; run tracking per instance; presence ≥ 50%; clears voided if a boss of the run was boosted.
- Done when:
  - [x] The worked example of §7.2 (550 PP, then the first-time bonuses) passes; A1 (local part), A2, A12 pass.
  - *Done:* `Trackers/Delver.lua` behind `delver` (still off): the eight rules, the run saved in `CharDB.trackers.delver` (Q30), presence and AFK, the kills seen late through the raid lockout, the clears voided by a boosted boss. `Tests/test_delver.lua` passes the worked example, A1 (local part: the same points on three clients of a group of five), A2 and A12 with a made-up content table. Only the primary sources are coded: the fallbacks of V1 (`BOSS_KILL`, the start from `IsEncounterInProgress`) wait for M0.9. The shipped `Data/Encounters.lua` is still empty (Q29), so in the game a boss counts only when the client gives its level, and no clear until the table is filled. No new strings.
- Tests: `test_delver.lua`.
- Docs: wiki *Categories* (both languages: Delver), CHANGELOG.
- Real client: a dungeon and a raid run (M2 checklist).

### M2.4 — Adventurer
- Branch: `step/m2-4-adventurer`
- Model: Sonnet · high
- Depends on: M2.2
- Spec: SPEC-03 §7.4, SPEC-02 §8.6.2 (quests, reputation)
- Scope: `Trackers/Adventurer.lua` behind `adventurer`: `ADV_QUEST`, `ADV_QUEST_ELITE`, `ADV_STORY`, `ADV_REP_STANDING`, `ADV_LEGACY` (only if M0 found the Legacy API); daily and repeatable quests; quest-progress boost flags.
- Done when:
  - [x] A15 passes; accept/abandon gives nothing; a boosted objective voids the turn-in.
  - *Done:* `Trackers/Adventurer.lua` behind `adventurer` (still off): turn-ins (once, or every time for daily, weekly and repeatable quests; an elite or group quest in place of the normal rule), the traits saved while a quest is in the log, the boost flags passed to the ledger and cleared at the turn-in, the abandon or the recorded standing, storylines and standings against a per-faction baseline. `Tests/test_adventurer.lua` passes A15 (without `DIP_HELP_LOW`, M5), accept and abandon and the boosted objective, with made-up chains and factions. The shipped storyline list is still empty (Q28) and `ADV_LEGACY` has no code (no source until M0.9, R11). Only the primary source of the turn-in is coded. New `Compat.Quests.InLog`, `Compat.Reputation.Reactions` and `Boost:SyncReputation`. No new strings.
- Tests: `test_adventurer.lua`.
- Docs: wiki *Categories* (Adventurer), CHANGELOG.
- Real client: quests and reputation (checklist).

### M2.5 — Pathfinder
- Branch: `step/m2-5-pathfinder`
- Model: Sonnet · high
- Depends on: M2.2
- Spec: SPEC-03 §7.3, SPEC-01 §17 (polling budget)
- Scope: `Trackers/Pathfinder.lua` behind `pathfinder`: `PAT_AREA`, `PAT_ZONE_FULL`, `PAT_FLIGHT`, `PAT_SECRET` (1 Hz polling only outside instances and near a secret), `PAT_LEGACY`, `PAT_CONTINENT`; `Data/Secrets.lua` with a first curated set.
- Done when:
  - [x] Every rule is one-time; crossing a border back and forth gives nothing; polling stops in instances.
  - *Done:* `Trackers/Pathfinder.lua` behind `pathfinder` (still off): areas after the discovery message, zones and continents from `Data/Zones.lua`, flight paths against a saved baseline per flight map, secrets with the polling of §17. `Tests/test_pathfinder.lua` passes the one-time rules, the border crossed back and forth, the polling that stops in instances, never starts with an empty list and reads the position at most once a second. The "first curated set" of the scope is **replaced by the proposal of Q28**: `Data/Secrets.lua` ships with its format and no real secret (the made-up sample data is in `Tests/fixtures/content_sample.lua`), so `PAT_SECRET` gives no points until the owner chooses and measures the places. `Data/Zones.lua` is empty too (Q29). `PAT_LEGACY` has no code: disabled until M0 finds a Legacy source (🔍 V7, R11, Q29). Only the primary sources are coded: the fallbacks (explored textures, nodes known from anywhere) wait for M0.9 and M2.7. No new strings.
- Tests: `test_pathfinder.lua`.
- Docs: wiki *Categories* (Pathfinder), CHANGELOG.
- Real client: discoveries and flight paths (checklist).

### M2.6 — Artisan (own crafting)
- Branch: `step/m2-6-artisan`
- Model: Sonnet · high
- Depends on: M2.2
- Spec: SPEC-03 §7.6 (without `ART_CRAFT_FOR_OTHER`, which needs trades: M5.3)
- Scope: `Trackers/Artisan.lua` behind `artisan`: `ART_SKILL`, `ART_SKILL_MAX`, `ART_RECIPE`, `ART_RECIPE_RARE`, `ART_FIRST_CRAFT`, `ART_CRAFT` with DR and the daily cap.
- Done when:
  - [x] DR and cap apply only to `ART_CRAFT`; skill points are counted once.
  - *Done:* `Trackers/Artisan.lua` behind `artisan` (still off): skill points against a saved baseline per profession, the maximum, recipes from the learn event and from the player's own profession window (the first reading of each profession is its baseline), the first craft and the repeated ones recognised by their spell id. `Tests/test_artisan.lua` passes both points of the done-when: a day of more than 100 PP of skill points, recipes and first crafts is paid in full while the repeated crafts stop at 100, and a point read again, lost and regained, or seen after a `/reload` counts once. Only the primary sources are coded: the fallbacks (`C_SkillInfo`, the secondary lines of the table) wait for M0.9. `Data/Professions.lua` is still empty (Q29), so in the game every recipe counts as required skill 0 and none as rare (Q26). New `Compat.Professions.OwnWindow` and `OpenLine`. No new strings.
- Tests: `test_artisan.lua`.
- Docs: wiki *Categories* (Artisan), CHANGELOG.
- Real client: skill-ups, recipes, crafts (checklist).

### M2.7 — Backfill
- Branch: `step/m2-7-backfill`
- Model: Opus · medium
- Depends on: M2.3-M2.6
- Spec: SPEC-03 §7.9
- Scope: `Trackers/Backfill.lua` behind `backfill`: at the first start on a character, import what the server can confirm (completed quests, reputations, skills and recipes, flight paths, exploration, lifetime HK counter saved for M5, Legacy) as `BACKFILL` events at 100%, `tl = 2`; one combined welcome message; spread over frames to stay inside the login budget of §17.
- Done when:
  - [x] A second start imports nothing; boss kills and social events are never backfilled.
  - *Done:* `Trackers/Backfill.lua` behind `backfill` (still off): 15 s after `CORE_READY`, out of combat and instances, it imports completed quests and storylines, standings, skill points, recipes, flight paths, explored areas, zones and continents as `src = "BF"`, `tl = 2` events at 100% (`pl = l` for quests, Q27) through the tracker of each category, in slices of 50 entries or 4 ms, source by source (`trackers.bf.done`), and saves the lifetime HK for M5. One welcome line (`BF_WELCOME`) and `BACKFILL_DONE`; late imports of recipes, flight maps and late factions with `BF_LATE`. `Tests/test_backfill.lua` (29 tests) passes the done-when: a second start adds nothing and no second welcome, and only the backfill rules ever appear (no boss kill, secret, craft, social or trade event); plus a large character (3 987 events within the slice limits), a `/reload` in the middle and live events never imported again. The Ledger no longer runs the whole chain for a one-time event added before others outside every window, and `PROMOTION` carries `src`. Legacy has no code (R11).
- Tests: `test_backfill.lua` (a large character, timing budget).
- Docs: wiki *Getting Started* (both languages), CHANGELOG.
- Real client: an advanced character (checklist).

### M2.8 — Switches on and `/azp stats` per category
- Branch: `step/m2-8-switches-on`
- Model: Sonnet · medium
- Depends on: M2.7
- Scope: turn on `delver`, `adventurer`, `pathfinder`, `artisan`, `backfill`; `/azp stats <category>` with the last events; README and wiki status.
- Done when:
  - [x] `test_features.lua` proves the M2 switches on and the later ones off.
  - *Done:* `delver`, `adventurer`, `pathfinder`, `artisan` and `backfill` are on in `Core/Features.lua`; every switch of M3 and later stays off. `Tests/test_features.lua` proves both, that each tracker registers its game events and handles them with its switch on, that the import is armed, and that with the five off nothing of them runs. `/azp stats <category>` (id or name) shows the category's line and its last five events, with an answer for an unknown category, in English and Italian (`Tests/test_commands.lua`). The tests of one module now say which switches they need. The event sources stay assumptions I1-I22 until M0.9, and nothing was tried in the real client (M2.9).
- Tests: the whole suite.
- Docs: READMEs, wiki, CHANGELOG.
- Real client: the checklist.

### M2.9 — M2 in-game checklist
- Branch: `step/m2-9-checklist`
- Model: Sonnet · low
- Depends on: M2.8
- Scope: `docs/checklists/M2.md`: dungeon and raid runs, quests, exploration, professions, backfill, a boosted run.
- Done when:
  - [x] The checklist covers the exit criterion and the "real client" items of M2.
  - *Done:* [`docs/checklists/M2.md`](../checklists/M2.md): 43 steps (the import, dungeon and raid runs, quests, exploration, professions, a boosted run, `/azp stats` in both languages) and the assumptions I1-I22. With the shipped content tables empty, clears, whole zones, secrets, storylines and rare recipes can be tried only through the optional hand edits it describes; `/azp where` and `/azp export content` do not exist yet. Not run in the game.
- Tests: `check_docs.py`.
- Docs: `docs/checklists/README.md`, CHANGELOG.
- Real client: the owner runs it.

### M2.10 — Content export and generator
- Branch: `step/m2-10-content-export`
- Model: Opus · medium
- Depends on: M2.9
- Added on 2026-11-29 at the owner's request: M2.2 left the content export to M0.9, which only records the probe results, so no step built it. Without it the content tables stay empty and clears, full clears, whole zones, continents, secrets, storylines and rare recipes never give points.
- Spec: SPEC-03 §7.12.8, SPEC-11 Q22, Q28, Q29, R13
- Scope: two development-only commands (only in development builds, like `/azp sim`, Q22; never in a release package): `/azp export content` reads from the client what it can give (instances and encounters from the Encounter Journal, LFG levels, the map tree, explored areas, flight nodes, recipes of the open profession window) through `Compat` with `pcall` (every source 🔍 until M0.9), skips secret values, and writes one text block into the copy box of `/azp debug`, in a versioned format; `/azp where` prints the map id and the position for measuring a secret (Q28). `tools/gen_content.py` reads a pasted export and writes `Data/Encounters.lua`, `Quests.lua`, `Zones.lua`, `Secrets.lua` and the recipe table with `src = "api"`, keeping hand corrections (`src = "obs"`) and refusing a malformed or newer export. No data from third-party databases.
- Done when:
  - [x] An export made by the mock client, passed through `gen_content.py`, gives tables that the trackers read and that award the clear, full zone and rare-recipe rules in the offline tests.
  - [x] Both commands are refused outside development builds and answer in English and Italian; `check_package.py` proves they cannot run from the release zip.
  - *Done:* `Core/Export.lua` (all inside the debug block) builds the versioned export (`AZP-CONTENT 1` … `END <lines> <hash>`) of the journal, the LFG dungeons, the map tree with a point inside each explored area, the known flight nodes and the open profession window, in slices, into the copy window; `/azp where` gives map, position, areas and a `Data/Secrets.lua` line. `tools/gen_content.py` writes the `@content-begin` … `@content-end` blocks of the five Data files (`src = "api"`, hand entries `src = "obs"` kept, `version` raised, the rules of `test_content.lua` checked, a malformed, cut, edited or newer export refused; self-test in `check_docs.py`). `Tests/test_export.lua` runs the mock export through the generator (via `Tests/run_tests.py`) and gets `DEL_CLEAR`, `DEL_FULL_CLEAR`, `PAT_ZONE_FULL` and `ART_RECIPE_RARE` (the rare flag from a hand correction: the client gives none, 🔍 I18); `check_package.py` checks the `{ dev = true }` registrations and that `Core/Export.lua` has no active code in a package. The tables stay empty until the owner's export; which APIs answer on Forever is 🔍. Not run in the game.
- Tests: `test_export.lua`, a Python self-test of `gen_content.py` in `check_docs.py` (or `Tests/`), mock additions.
- Docs: wiki *Commands* (both languages, development section), `docs/checklists/M2.md` (replace the `/run` lines with the new commands and add the export run), SPEC-03 §7.12.8, SPEC-11 Q28 and Q29 (punto unico), CHANGELOG.
- Real client: the owner runs the export once in game and pastes it into an issue; a following data pull request runs `gen_content.py` and commits the tables, before M2.11.

### M2.11 — Ladder of 35 ranks in five families
- Branch: `step/m2-11-ladder-35`
- Model: Opus · high
- Depends on: M2.10
- Added on 2026-11-29: the owner's decision of the same day replaces the ladder of 22 tiers and 7 apex.
  - **26 material ranks × 4 divisions** (104 steps; IV is the entry and I the top, Q2) in four families:
    - *Le Origini della Forgia* (white dot): Wood, Bone, Stone, Copper, Tin, Bronze, Iron, Steel;
    - *Metalli Nobili e Arcani* (green): Silver, Gold, Platinum, Mithril, Truesilver, Dark Iron, Thorium;
    - *Cuori Cristallini* (blue): Topaz, Amethyst, Sapphire, Emerald, Ruby, Diamond, Obsidian;
    - *Leghe del Mito* (purple): Arcanite, Orichalcum, Elementium, Dragonite.
  - A fifth family, *Ascensione Eterna* (orange), holds **9 apex ranks without divisions**: Challenger, Master, Grandmaster, Ascendant, Aspect, Keeper, Titan, Celestial, Legend. Each keeps 100 seats per category and realm, assigned weekly by cascade (§13.3); Legend stays at 1 000 000 PP (Q11). Global keeps every threshold × 4.
  - Badges change style:
    - a small badge is an original icon in a material-design style, drawn by the project's tools and not taken from an icon set. The icon gains detail at each division, with 1–4 pips under it and a dot in the family colour;
    - the celebration emblem is a transparent PNG joining the category symbol, the material, the family colour and the division.
- Spec: SPEC-02 §6.3–§6.5, SPEC-07 §13.3, SPEC-08 §14.5 and §14.7, SPEC-00 §22, SPEC-11 Q2, Q10, Q11.
- Scope:
  - **SPEC-02 §6.3**: the new table with the 104 thresholds, the families and the apex.
    - With the current formula (+6% per step) the top of Dragonite would be about 672 000 PP. That leaves almost no room for 9 apex under Legend.
    - Propose a new growth rate in a new SPEC-11 question. The proposal is about 4.8% per step, which keeps the top near 263 000 PP and the first ranks as quick as today. Also propose the apex thresholds between the top of Dragonite and Legend.
  - **SPEC-02 §6.4**: the Global variety bonus keeps counting categories at Silver IV, with its new value.
  - **SPEC-00 §22**: a new decision line.
  - **SPEC-08 §14.5 and §14.7**:
    - the art bible: material-design icons and family dots, replacing the painted emblems;
    - the asset counts: 104 material icons and 9 apex, the category emblems, and the celebration PNGs;
    - the palette of the new materials;
    - the English names of the families (proposed) with the owner's Italian names in the locale.
  - **`Data/Ladder.lua`** and **`Domain/Scoring.lua`**: whatever depends on 88 steps or 7 apex.
  - **Migration**: the saved `peak` is a step index, so a schema migration maps old peaks to the step whose threshold the character's points reach under the new ladder. Peaks never go down: a new step at or above the old threshold. Follow the migration contract of SPEC-04 and ADR 0006.
  - Update the scope of M3.3 (`tools/make_badges.py`) and of the badge steps in M3/M4 that count 29 badges.
- Done when:
  - [x] The thresholds equal the new table of §6.3 (all 104 values plus the 9 apex), and the Global ones are × 4.
    - *Done:* `Data/Ladder.lua` has the 26 material ranks with their families, the 9 apex ranks (`family = "ASCENSION"`) and `Ladder.FAMILIES`; the growth is the proposal of the new SPEC-11 Q31 (4.8%, Dragonite I at 258 510 PP; apex 258 510 … 1 000 000). `Tests/test_ladder.lua` checks the 104 values against the table copied from §6.3, the formula, the 9 apex and every value × 4 for the Global; Silver IV is step 33 (7 260 PP).
  - [x] A character saved with the old ladder is migrated without any peak going down, and recompute gives the same points.
    - *Done:* schema 2, `Config.PEAK_MAP_2` (old step → lowest new step whose threshold is at least the old one; the old Dragonite I → Dragonite I), fixture `Tests/fixtures/char_schema_1.lua`, cases in `Tests/test_config.lua` (peaks, same points after the recompute, the map checked against both formulas, idempotent step).
  - [x] The art bible, the asset counts and the later badge steps describe the new badges.
    - *Done:* SPEC-08 §14.5 and §14.7 (material-design icons, family dots, PNG emblem layers, counts, palette); M3.3 (now *Rank badges and emblem layers*), M6.4, M6.6, M6.9 and M7.6 updated.
- Tests: `test_ladder.lua`, `test_scoring.lua`, `test_config.lua` (the migration, with a fixture of the old schema), the whole suite.
- Docs: SPEC-00, SPEC-02, SPEC-07, SPEC-08, SPEC-11, the wiki pages that list ranks (both languages), READMEs if they list ranks, CHANGELOG.
- Real client: nothing new (the M2 checklist covers `/azp stats`).

### M2.12 — Ladder pacing in years and Global × 8
- Branch: `step/m2-12-ladder-pacing`
- Model: Opus · medium
- Depends on: M2.11
- Added on 2026-11-29. That day the owner accepted Q31 (the 35 ranks, the English family names, the layered emblems) and decided three more points:
  - **The climb lasts years.** The reference player plays about 10 hours a week in one category, at about 550 PP per hour, as in the Delver example of §6.3. That player reaches Dragonite I, the top of the materials, in about **2 years**: roughly 2 × the Q31 value, near 570 000 PP. The apex thresholds and Legend grow in proportion; Legend is no longer 1 000 000 (Q11 changes).
  - **The start stays quick.** Wood to Bronze keep their Q31 thresholds; the slope grows through the higher families.
  - **Global = sum × variety bonus with every threshold × 8**, no longer × 4. It reads like an average of the 8 categories but rewards playing several.
- Spec: SPEC-02 §6.3–§6.5, SPEC-07 §13.3, SPEC-00 §22, SPEC-11 Q11, Q16, Q31.
- Scope:
  - **New curve in `Data/Ladder.lua`** (its "punto unico") and in SPEC-02 §6.3.
    - Keep the Q31 values up to Bronze I.
    - Make the growth rise smoothly after that, with no step smaller than the one before, so Dragonite I lands near 570 000 PP. Give the formula.
    - Rescale the 9 apex thresholds in proportion, Challenger = Dragonite I.
    - Rewrite the pace table of §6.3 in activities and in time at the reference pace.
  - **Global** (§6.4): every threshold × 8, including the apex. The Silver IV of the variety bonus keeps its rank but takes its new value.
  - **Records:**
    - SPEC-00 §22: a new decision line (✅, date).
    - SPEC-11 Q31: answered by the owner on 2026-11-29, with the step that applies it.
    - SPEC-11 Q11: the new Legend threshold.
    - SPEC-11 Q16: the target pace, which the beta calibrates.
  - **Migration:** nothing is released with the Q31 curve, but `main` may hold peaks saved under it in development. Extend or replace the M2.11 migration so that a peak is never lowered under any earlier ladder, following SPEC-04 §10.6.
  - **Fix the text that quotes the old numbers:** the wiki pages that list thresholds (both languages), the READMEs, and the later roadmap steps.
- Done when:
  - [x] The thresholds equal the new table of §6.3 (104 + 9), Wood–Bronze unchanged from Q31, Dragonite I within ±5% of 570 000, and every Global threshold is × 8.
    - *Done:* the growth of step j is 1.048 + 0.0004 × max(0, j − 24) (`Ladder.GROWTH_STEP`, `GROWTH_FROM`), so the thresholds equal Q31 up to Iron III and never go below it; no increment is smaller than the one before. Dragonite I is 571 940 PP (+0.3%), about 104 weeks at 5 500 PP a week. The apex are the Q31 values × 571 940 / 258 510 rounded to 10 000 (Challenger 571 940 … Legend 2 210 000); `GLOBAL_FACTOR` is 8, and Silver IV is 7 270 PP. `test_ladder.lua` checks the 104 + 9 values, the formula, Q31 up to Bronze I, the pace and × 8; `test_scoring.lua` the Global × 8 and the bonus.
  - [x] A character saved under the 22-tier ladder or the Q31 ladder is migrated with no peak going down and the same points.
    - *Done:* `Config.PEAK_MAP_2` is redone on the new ladder (the old Dragonite I becomes Orichalcum IV, never a lower index) and the Global peak keeps its step. Schema stays 2: data saved under Q31 has the same 104 steps and loads unchanged, since every threshold only rose. A new fixture `char_schema_2_q31.lua` and the schema 1 fixture are tested in `test_config.lua`. 902 tests.
- Tests: `test_ladder.lua`, `test_scoring.lua` (Global × 8 and the variety bonus), `test_config.lua` (the migration), the whole suite.
- Docs: SPEC-00, SPEC-02, SPEC-07, SPEC-11, the wiki pages with thresholds, CHANGELOG.
- Real client: nothing new.

### M2.13 — Observed bosses and complete zones
- Branch: `step/m2-13-observed-content`
- Model: Opus · high
- Depends on: M2.12, the data PR of issue #42 (PR #43)
- Added on 2026-11-29 at the owner's request, after the first in-game export (issue #42).
  - **Bosses:** on WoW Forever the Encounter Journal is empty and LFG gives no instance id. The export finds no boss, `Data/Encounters.lua` stays empty, and by Q26 an unknown boss gives no points, so Delver gives nothing.
  - **Zones:** the export only sees what the exporting character explored. Only 18 of the 50 zones had areas, many of them partial; Elwynn and Moonglade look explored even on new characters; the 74 flight nodes are suspect. So PR #43 held the zones back: partial zones would give permanent, wrong `PAT_ZONE_FULL`, `PAT_CONTINENT` and flight-backfill points.
- Spec: SPEC-03 §7.2, §7.3, §7.12 (Delver and Pathfinder sources, §7.12.8 content), SPEC-11 Q26, Q29, Q30, R13.
- Scope:
  - **Observed bosses.** In development builds, record every encounter the player finishes from `ENCOUNTER_END` (encounter id, name, difficulty, group size, success) with the instance from `GetInstanceInfo` (instance id, name, type, difficulty) and the level information the client gives (🔍). Write them into a new export part (`/azp export content observed`, format version bumped if needed) that `tools/gen_content.py` merges into `Data/Encounters.lua` with `src = "obs"`.
  - **The level of an observed boss** and what a kill of a boss not yet in the table is worth: owner decisions. Write a new SPEC-11 question with a proposal and apply it from one "punto unico". Options: hand-curated instance levels in the table; the level of the instance from the client; and for unknown bosses, keep Q26 (no event) or record the kill with `l` unknown and give it later, when the table knows it.
  - **Complete zones.** Make `gen_content.py` merge several zone exports and keep only zones it can prove complete. Ignore zones flagged as explored by default on new characters, such as starting zones and Moonglade, unless an export proves them. Validate flight nodes against the known continents. A zone that is not complete stays out, and the PR or report lists it.
  - **Instructions:** checklist M2 steps 44–46 and the wiki *Commands* page (both languages) say how to collect observed bosses (play dungeons and raids, then export) and complete zones.
- Done when:
  - [x] A mock dungeon run recorded, exported and merged gives an `Encounters.lua` that Delver reads and that awards `DEL_BOSS` and the clear rules in the offline tests.
  - [x] The zone merge keeps only complete zones; the issue #42 export, run through it, gives no partial zone; a test proves a partial zone is refused.
  - [x] The new owner questions are in SPEC-11 with a proposal.
  - *Done:* the code reached main in PR #45 (shipped together with the NO_HASH fix by mistake); this follow-up records it. `Core/Export.lua` (debug block only) records every encounter finished in a dungeon or raid into `AzerothPrestigeDB.dev.observed`, with the boss-unit level, the instance of `GetInstanceInfo` and its longest run (Q30); export format 2 adds `part observed` (`V`, `O`, `S` lines) and the `C` line (a random export id and the level, never a name). `tools/gen_content.py` merges it into `Data/Encounters.lua` with `src = "obs"` (new **Q33**: the level of the last boss, else the highest boss, else the LFG maximum; an unknown boss stays as Q26), and keeps a zone only when `zone_proof` proves it (new **Q34**: two characters with all its areas, one new character, no zone proven by default areas); every zone left out is listed, and the flight nodes are checked. `Tests/test_export.lua` plays a mock dungeon run, exports and merges it, and Delver then awards `DEL_BOSS`, `DEL_CLEAR`, `DEL_FULL_CLEAR`; a partial zone is refused there and in the generator's self-test. The issue #42 export gives no zone (one format-1 block, no character). No game data shipped; nothing tried in the real client.
- Tests: `test_export.lua`, `test_delver.lua`, the `gen_content.py` self-test, the whole suite.
- Docs: SPEC-03, SPEC-11, checklist M2, wiki *Commands* (both languages), CHANGELOG.
- Real client: the owner plays a few dungeons and exports; the data PR follows before M2.14.

### M2.14 — Release preparation `v0.2.0`
- Branch: `step/m2-14-release-prep`
- Model: Sonnet · medium
- Depends on: M2.13, and the content tables generated from the owner's export (otherwise the release notes must say which rules give no points yet)
- Scope: as M1.12, for `0.2.0`.
- Done when:
  - [ ] Dry run green, zip inspected, changelog section `0.2.0`.
  - *Folded into M3.12 by the owner's decision of 2026-11-30 (D-52); there is no `v0.2.0`.* The box stays unticked: this step is not run.
- Tests: the whole suite.
- Docs: CHANGELOG, READMEs, wiki *Home*.
- Real client: the zip loads.
