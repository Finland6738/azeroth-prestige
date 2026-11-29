# M1 — Foundations: points computed locally

**Goal:** the addon skeleton and the pure core of the scoring: ladder, rulesets, ledger, anti-boost, saved data with schema versions, all tested offline, with English and Italian from the first string.

**Exit criterion (in game):** the addon loads on Forever without errors; `/azp sim DEL_BOSS 5` (debug mode) adds five events to the ledger that survive `/reload` without duplicates; `/azp stats` shows the points, the rank of each category and the Global Prestige computed from them; in an Italian client the commands answer in Italian.

**Release:** `v0.1.0` after M1.12 (commands only, no window yet).

| Step | Title | Kind | Model | Effort |
|---|---|---|---|---|
| M1.1 | Specification of the foundations | specification, architecture | Opus | high |
| M1.2 | Addon skeleton, libraries, locales, package checks | standard on existing foundations | Sonnet | medium |
| M1.3 | Offline test harness and mock client | heavy tests | Sonnet | high |
| M1.4 | Compat, Restrictions, Log, EventBus, Scheduler | secret values, protected APIs | Opus | high |
| M1.5 | Config: SavedVariables, schema 1, migrations, own characters | data migrations | Opus | high |
| M1.6 | Ladder and Scoring | non-trivial data logic | Opus | medium |
| M1.7 | Ruleset v1 and versioning | non-trivial data logic | Opus | medium |
| M1.8 | Ledger: idempotency, compaction, recompute | data integrity | Opus | high |
| M1.9 | Boost: the anti-boost and low-level rules | security, many edge cases | Opus | high |
| M1.10 | Commands and diagnostics | standard features | Sonnet | medium |
| M1.11 | M1 in-game checklist | checklist | Sonnet | low |
| M1.12 | Release preparation `v0.1.0` | release preparation | Sonnet | medium |

### M1.1 — Specification of the foundations
- Branch: `step/m1-1-spec`
- Model: Opus · high
- Depends on: the bootstrap (M0 may still be running)
- Spec: SPEC-01 §9, SPEC-02, SPEC-04, SPEC-05 §11.2, the ADRs 0003, 0006, 0010, 0011, 0017
- Scope: in SPEC-01 and SPEC-04 (Italian): the module list of M1 with their public functions and the events of the internal bus; the exact shape of `AzerothPrestigeDB` and `AzerothPrestigeCharDB` schema 1 and the migration contract; the ruleset file format (`rules[ruleId] = { cat, points = function(ctx), once, family, window, cap }`), the `eventId` hash and its time bucket; the feature switches of M1 (none visible yet) and of later milestones; the locale key naming; which Accord files are copied (Compat, Config, Bus, Hash, Diagnostics, the test harness) and what changes in each.
- Done when:
  - [x] Every module of M1.2-M1.10 has its interface written; schema 1 is complete; the ruleset format is fixed.
  - [x] Open questions that block M1 are in SPEC-11 with a proposal.
  - *Done:* SPEC-01 §9.7-§9.11 (module interfaces, load order and life cycle, bus events, feature switches, locale keys, the files copied from Accord) and SPEC-04 §10 (schema 1 of both variables, compaction, the ledger event, `eventId`, the migration contract, the ruleset format and the exact scoring chain); new questions Q22 (debug mode and `/azp sim`) and Q23 (start of the week of the caps); ADR 0006 updated (AceDB not loaded). Parts that depend on the probe are marked 🔍. No code.
- Tests: `check_docs.py`.
- Docs: SPEC-01, SPEC-04, SPEC-11, CHANGELOG.
- Real client: nothing.

### M1.2 — Addon skeleton, libraries, locales, package checks
- Branch: `step/m1-2-skeleton`
- Model: Sonnet · medium
- Depends on: M1.1
- Spec: SPEC-01 §9.3-§9.6, ADR 0002, 0006, 0010
- Scope: `AzerothPrestige/AzerothPrestige.toc` (Interface 16001, `Notes-itIT`, SavedVariables, `IconTexture` placeholder until M3.2, `X-License`), `embeds.xml`, `Core/Init.lua` (addon object, Forever check, `/prestige` and `/azp` with help), `Core/Features.lua`, `Locales/enUS.lua` and `Locales/itIT.lua` with the same keys; `tools/fetch_libs.py`, `tools/install_addon.py`, `tools/check_addon.py` (TOC fields, file list, locale keys in both tables), `tools/check_package.py` (what `.pkgmeta` ships: `LICENSE`, `LICENSING.md`, `LICENSE-CONTENT.md` in, development files out), all adapted from Accord.
- Done when:
  - [x] `check_docs.py` runs `check_addon` and `check_package` and both pass.
  - [ ] `/azp help` lists the commands in English and Italian. *(in game: waits for the M1 checklist, M1.11)*
  - *Done:* the TOC, `embeds.xml`, `Core/Init.lua` (with `/prestige`, `/azp`, `help`), `Core/Features.lua` (every switch off) and the two locale files; `fetch_libs.py`, `install_addon.py`, `check_addon.py` and `check_package.py`, whose self-tests run with `check_docs.py`. `fetch_libs.py` was not run against GitHub in this step; nothing was loaded in the real client.
- Tests: the Python checks; the first Lua tests arrive with M1.3.
- Docs: README status, CONTRIBUTING (install for developers), wiki *Installation* and *Commands* (both languages), CHANGELOG.
- Real client: loading on Forever, the TOC name.

### M1.3 — Offline test harness and mock client
- Branch: `step/m1-3-test-harness`
- Model: Sonnet · high
- Depends on: M1.2
- Spec: ADR 0011, SPEC-10 §20.1
- Scope: `Tests/run_tests.py`, `Tests/lib/` (assert, harness), `Tests/mock/` (core, clock, frames, timers, chat and addon messages with lockdown, group, client info, encoding, secret values) adapted from Accord; `/reload` simulation; `Tests/test_addon.lua`, `Tests/test_locales.lua` (ADR 0010 point 7), `Tests/test_features.lua`.
- Done when:
  - [x] `python -X utf8 Tests/run_tests.py` runs locally and in CI, and the CI job installs lupa and fetches the libraries.
  - [x] The locale test fails on a missing key, a placeholder mismatch or an unknown key (proved by its own cases).
  - *Done:* the runner, `Tests/lib/` and `Tests/mock/` (with the new `90_secrets.lua`) adapted from Accord, `/reload` and relog through a fake disk, and `test_addon.lua`, `test_locales.lua`, `test_features.lua` and `test_mock.lua`; CI and *Long tests* always run the suite. Nameplates, auras and the mocks of the trackers arrive with the steps that use them; the network simulator with M4. Nothing needs the real client; what the mock assumes about it is not confirmed.
- Tests: the above.
- Docs: CONTRIBUTING §4, CHANGELOG.
- Real client: nothing.

### M1.4 — Compat, Restrictions, Log, EventBus, Scheduler
- Branch: `step/m1-4-core`
- Model: Opus · high
- Depends on: M1.3
- Spec: SPEC-01 §3.2, §9.2 (`Core`, `Restrictions`), §9.6
- Scope: `Core/Compat.lua` (every game API through one place, `pcall` on 🔍 APIs, the dump checked), `Core/Restrictions.lua` (combat, encounter, chat lockdown, restricted map, trial; `SafeGet(fn, ...)` with `issecretvalue`/`canaccessvalue` returning `nil`), `Core/Log.lua`, `Core/EventBus.lua` (internal pub/sub), `Core/Scheduler.lua` (`C_Timer` only, no permanent `OnUpdate`).
- Done when:
  - [x] A secret value never raises: every accessor returns `nil` and the caller skips.
  - [x] Restrictions state changes are published on the bus.
  - *Done:* `Core/Log.lua`, `Core/EventBus.lua` (adapted from Accord's `Bus.lua`, with `Bus.EVENTS`), `Core/Compat.lua` (adapted from Accord: `Compat.API` lists every API used and the tests check it against the dump and that no other module calls the client), `Core/Scheduler.lua` and `Core/Restrictions.lua`; `addon:Print` goes through `Compat.Chat.Line`. The tests call every accessor with every API secret, failing and missing. The mock gained nameplates and auras (`67_units.lua`); the harness gives the tests the dump's names and fails a test that uses an event outside `Bus.EVENTS`. SPEC-01 §9.7.3-§9.7.7 completed with what the code added. Nothing was loaded in the real client.
- Tests: `test_compat.lua`, `test_restrictions.lua` (secret values, lockdown, trial), `test_bus.lua`.
- Docs: SPEC-01 if anything changed, CHANGELOG.
- Real client: secret values and lockdown states (in the M1 checklist).

### M1.5 — Config: SavedVariables, schema 1, migrations, own characters
- Branch: `step/m1-5-config`
- Model: Opus · high
- Depends on: M1.4
- Spec: SPEC-04 §10.1-§10.2, ADR 0006, SPEC-02 §8.5 (`myChars`)
- Scope: `Core/Config.lua`: defaults, schema 1 of both variables, the migration runner, read-only mode for a newer schema, `charKey` (`Name-NormalizedRealm`) and GUID, registration in `myChars` at login.
- Done when:
  - [x] A fresh install, a `/reload`, an older schema (fake 0) and a newer schema (fake 99, read-only) behave as specified.
  - [x] `myChars` lists every character of the account that logged in.
  - *Done:* `Core/Config.lua`, adapted from Accord: the defaults and validation of schema 1 (broken ledger events, aggregates and one-time keys set aside in `bad`, never deleted), the migration runner on a copy (a step that fails, is missing or lowers points, peaks or one-time keys leaves the data intact and read-only), read-only mode for a newer schema, `Config.CharKey`, `RegisterCharacter` at login with renames kept through the GUID, `IsMyChar`, `Set` for settings with a rule, `WARN_READ_ONLY` once per session and the `--@debug@` `Config.DEV`. Fixtures of schema 0 in `Tests/fixtures/`, read with the new `T.fixture`. The tests now run as a development build. Nothing was loaded in the real client.
- Tests: `test_config.lua` with the `/reload` simulation.
- Docs: SPEC-04, CHANGELOG.
- Real client: account-wide variables shared by characters of the same account; the realm name on Forever (the character key); the per-character data after a rename (in the M1 checklist).

### M1.6 — Ladder and Scoring
- Branch: `step/m1-6-ladder-scoring`
- Model: Opus · medium
- Depends on: M1.3
- Spec: SPEC-02 §6.3-§6.5, §8.1-§8.2, §8.7
- Scope: `Data/Ladder.lua` (22 tiers × 4 divisions from the formula, the 7 apex thresholds, Global × 4; Q2, Q11), `Domain/Scoring.lua` (pure: rank from PP, PP to the next division, GP with the variety bonus, DR multipliers, cap remaining, the low-level divisor, `floor`).
- Done when:
  - [x] The thresholds equal the table of §6.3 (all 88 values) and the Global ones are × 4.
  - [x] The examples of §6.4 and §8.7 and the cases A12, A14, A15b, A16 pass.
  - *Done:* `Data/Ladder.lua` computes the 88 thresholds from the formula of §6.3 (they equal the table: no discrepancy), the Global ladder × 4, the 7 apex ranks (field `threshold`) with Q2 (`DIVISIONS`) and Q11 (`LEGEND_THRESHOLD`) at their single point. `Domain/Scoring.lua` is pure: `Rank`, `GlobalPrestige` (in whole numbers, so 0.05 never loses a point to the rounding), `LowLevelDivisor`, `DR`, `CapRemaining` (new) and `EventPoints` with the chain of SPEC-04 §10.7 (a bad raw value gives `BAD_POINTS`). SPEC-01 §9.7.9-§9.7.10, SPEC-02 §6.4 and SPEC-04 §10.7 updated. Nothing in the real client was needed.
- Tests: `test_ladder.lua`, `test_scoring.lua`.
- Docs: SPEC-02 if anything changed, CHANGELOG.
- Real client: nothing.

### M1.7 — Ruleset v1 and versioning
- Branch: `step/m1-7-ruleset`
- Model: Opus · medium
- Depends on: M1.6
- Spec: SPEC-02 §8.1, SPEC-03 §7 (all rule ids), ADR 0003
- Scope: `Data/Ruleset_v1.lua` with every `ruleId` of SPEC-03 (points functions, one-time flags, families with DR and caps, windows), `APEX_MIN_VR` (Q10); `Domain/Ruleset.lua` (lookup by `rv`, unknown rule → 0 and logged); a test that every rule of SPEC-03 exists.
- Done when:
  - [x] Every rule id of SPEC-03 is in the ruleset with its values; DR and caps only on the families of §8.2.
  - [x] An event with `rv = 1` gives the same points whatever newer ruleset is loaded.
  - *Done:* `Data/Ruleset_v1.lua` has the 54 rules of SPEC-03 §7.1-§7.8 with their points functions, one-time flags, anti-boost kinds, backfill flags and a sample each, the families with DR and limits only where §8.2 puts them, `VAN_MIL_OBJ` present but off (Q17), no trash rule (Q9) and `APEX_MIN_VR = 0.6` (Q10). `Domain/Ruleset.lua`: lookup by `rv`, `Current`, `Points` (an unknown rule or `rv` gives 0 and a warning), `Constant`, `Validate` against the ids that `test_ruleset.lua` reads from SPEC-03 (new `T.doc` in the harness), `Derive` and the derived declarations `{ rv, base, changes }`. A fake `rv = 2` proves that `rv = 1` events keep their points. The literal readings are in SPEC-03 §7.11 and the owner's in Q24. SPEC-01 §9.7.11 and SPEC-04 §10.4, §10.7 updated. Nothing in the real client was needed.
- Tests: `test_ruleset.lua`.
- Docs: SPEC-03 if a value was unclear, CHANGELOG.
- Real client: nothing.

### M1.8 — Ledger: idempotency, compaction, recompute
- Branch: `step/m1-8-ledger`
- Model: Opus · high
- Depends on: M1.5, M1.7
- Spec: SPEC-02 §8.4, SPEC-04 §10.1, §10.3, SPEC-05 §11.2
- Scope: `Domain/Ledger.lua`: append with `eventId` (hash, 60 s bucket, one-time keys without time), duplicates dropped, `oneTime` set, day and week caps, compaction of events older than 30 days or beyond 5 000 into `compact`, full recompute from ledger plus `compact`, `peak` never decreasing, a digest for the network (M4), the promotion events on the bus.
- Done when:
  - [x] A2 (no duplicate after `/reload`) and A12 pass; compaction keeps totals identical.
  - [x] Points and peaks never go down across recompute, compaction and migration.
  - *Done:* `Core/Hash.lua` (from Accord, without HMAC and random bytes) and `Domain/Ledger.lua`: `Record` and `Append` with the `eventId` of SPEC-04 §10.5 (`DUP`, `ONCE`, `STALE` before the horizon or the newest compacted event, `READONLY`, `BAD_EVENT`), points from the ruleset chain with day and week counters (Monday weeks, Q23) rebuilt at every login, out-of-order events scored again, compaction past 30 days or 5 000 events (never the last 8 days nor SIM events) with a timer only when needed, a recompute at login that never lowers points or peaks and keeps the stored pp of windows cut by the compaction, `PROMOTION` once per category and Global, `ClearSim` (Q22) and the digest. `test_ledger.lua` (6 000 events, `/reload`, A2, A12, migration) and `test_hash.lua`; two tests of `test_config.lua` adapted to the recompute at login. SPEC-01 §9.7.12-§9.7.13, §9.8 and SPEC-04 §10.1, §10.3, §10.5, new §10.8 updated. Nothing in the real client was needed.
- Tests: `test_ledger.lua` (thousands of events, compaction, recompute, promotions).
- Docs: SPEC-04, CHANGELOG.
- Real client: nothing.

### M1.9 — Boost: the anti-boost and low-level rules
- Branch: `step/m1-9-boost`
- Model: Opus · high
- Depends on: M1.4, M1.8
- Spec: SPEC-02 §8.6 (all), §8.7
- Scope: `Domain/Boost.lua`: the BOOSTED state with trigger G (group levels, `-1` as +10), A1-A4 as hooks fed by Compat (A1/A2 scan at 2 Hz only in combat, outside instances, player level ≤ 50), the 60 s window (Q12), voiding per event kind (§8.6.2), the quest-progress flags, `why = "BOOST:G"`; one-time events consumed (Q13); the context fields `pl` and `gmx` on every event.
- Done when:
  - [x] A15, A16, A17, A18, A19 pass offline.
  - [x] A player of level 51 or more is never BOOSTED.
  - *Done:* `Domain/Boost.lua`: a pure core (spans `a ≤ t < b` with their trigger, `GroupTrigger` with `-1` as +10 and unknown members skipped, new Q25, `Signal` with the 60 s window of Q12, `WasBoosted` for encounters, `Verdict` per kind of §8.6.2, `ViolatesG` and `Violations` for the peers' check of A19, `Prune`) and an adapter: G from the roster and the levels, the A1/A2 nameplate scan at 2 Hz through the Scheduler only in combat, outside instances and at level ≤ 50, A3 from new auras in combat or in the 60 s before it (a buff in town sets nothing), A4 per trade, the quest and reputation flags taken from the progress seen while BOOSTED, `BOOST_CHANGED`, state saved in `char.boost` (survives `/reload`), everything closed at level 51. `Ledger:Record` takes `c.pl`/`c.gmx` and the verdict from Boost (`opts.span`), never for backfill; a voided one-time event stays consumed (Q13). `Compat.Quests` and `Compat.Reputation` are new; the mock gained the player's target, plate combat and group flags, the quest log and the reputation list (`68_quests.lua`). SPEC-01 §9.7.5, §9.7.13, §9.7.14, SPEC-02 §8.6, SPEC-04 §10.1 updated. A1-A3 detection, the quest log and reputation APIs were not run in the real client.
- Tests: `test_boost.lua`.
- Docs: SPEC-02 if anything changed, CHANGELOG.
- Real client: A1-A3 detection (M1 checklist).

### M1.10 — Commands and diagnostics
- Branch: `step/m1-10-commands`
- Model: Sonnet · medium
- Depends on: M1.9
- Spec: SPEC-10 §20.2, SPEC-01 §9.6
- Scope: `/azp stats` (points, rank and next division per category, GP, ledger size), `/azp debug` (copy box with version, client, locale, realm type, restrictions, sizes, last errors; no names), `/azp sim <ruleId> [n]` only in debug mode (events with `tl = 0`, never sent), `Core/Diagnostics.lua` adapted from Accord.
- Done when:
  - [x] Every command answers in English and Italian; `sim` is refused outside debug mode.
  - *Done:* `Core/Commands.lua` (`stats` with a short category description, rank, PP, next division, GP and ledger size; `debug`; `sim <ruleId> [1-50]` and `sim clear`, development builds only, through `Ledger:Record` with `tl = 0` and `src = "SIM"`) and `Core/Diagnostics.lua` adapted from Accord (error handler and buffer, `CleanError`, `Redact` of names, realms and GUIDs on every line, report, plain copy box with a chat fallback); `Compat` gained the error handler and plain frames; `CAT_<ID>_DESC` and `WHY_<REASON>` strings added. SPEC-01 §9.7.5, §9.7.15, §9.8, §9.10, §9.11 updated. The commands and the copy box were not run in the real client.
- Tests: `test_commands.lua`, `test_diagnostics.lua`.
- Docs: wiki *Commands* (both languages), CHANGELOG.
- Real client: the commands in game.

### M1.11 — M1 in-game checklist
- Branch: `step/m1-11-checklist`
- Model: Sonnet · low
- Depends on: M1.10
- Scope: `docs/checklists/M1.md`: load, `/azp help` in both languages, `sim` and `/reload`, `stats`, a group with a higher-level player (BOOSTED), the secret-value and lockdown states seen in `/azp debug`.
- Done when:
  - [x] The checklist covers the exit criterion and the "real client" items of M1.2-M1.10.
  - *Done:* [`docs/checklists/M1.md`](../checklists/M1.md), 26 steps: install and load, the commands in English and Italian, `sim` with `/reload` and relog, speed of 500 events, boost triggers G and A1-A3, quest and reputation flags, restriction states, realm name, realm calendar time, two characters and rename, read-only data, the release zip. A4 cannot be tried until M2 watches trades. The owner has not run it yet.
- Tests: `check_docs.py`.
- Docs: `docs/checklists/README.md`, CHANGELOG.
- Real client: the owner runs it.

### M1.12 — Release preparation `v0.1.0`
- Branch: `step/m1-12-release-prep`
- Model: Sonnet · medium
- Depends on: M1.11
- Scope: switches of later milestones off; `python -I -X utf8 tools/release_notes.py --promote 0.1.0`; status in both READMEs and the wiki *Home*; Release workflow dry run (Actions → Release → Run workflow) and its zip inspected. After the merge, the coordinator tags `v0.1.0` (annotated, noreply), pushes it, and checks the GitHub Release and the zip.
- Done when:
  - [x] The dry run is green and the zip holds only the addon, its libraries and the licence files.
  - [x] The changelog section `0.1.0` exists.
  - *Done:* every switch is off; [dry run](https://github.com/Finland6738/azeroth-prestige/actions/runs/46206808276) green on the step branch (commit `8ef7de3`, nothing published): 104 files in one `AzerothPrestige/` folder (the addon, the three pinned libraries with the files their authors ship, the three licence files) and the `CHANGELOG.md` the packager writes from the git history, which `tools/check_package.py` allows. Status updated in both READMEs and the wiki (*Home*, *Installation*, *Commands*). The tag `v0.1.0` is the coordinator's, after the merge; installing and loading the zip is step 26 of the M1 checklist, not run.
- Tests: the whole suite.
- Docs: CHANGELOG, READMEs, wiki *Home*.
- Real client: the zip installs and loads (in the checklist).
