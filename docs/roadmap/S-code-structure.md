# S — The structure of the code

> **Opened by the owner on 2027-01-02, all ten steps** ([Q46](../specs/SPEC-11-risks-open-questions.md), [D-64](../specs/SPEC-00-vision-scope.md)). **S.1 to S.8 are done.** S.9 waits for K.8 and S.10 comes before M5.1, so the next work is [the kit](K-azeroth-kit.md), which the owner opens.

**Goal:** the code that stays ours is in parts of one job each, each part uses only what is under it, and a check says so when it is no longer true. A design pattern is used where it answers a problem named here, not for its own sake.

**Exit criterion:** the check of the layers passes with a short written list of exceptions; the files named below hold one job each; the same recorded play gives the same points, the same saved data and the same messages before and after every step.

**Release:** none of its own. **The player sees no change.**

**When:** S.1 to S.8 do not touch the interface and were done while Prestige waited for its turn with [the kit](K-azeroth-kit.md). S.9 comes after K.8 and before K.9, so that the evaluation of the modules looks at the finished structure. S.10 closes it, before M5.1: the trackers, the leaderboards and the relays of M5 and M6 are then written once, in the right place.

Written on 2027-01-01 from `c590b1f`. The code was read and measured on the computer; nothing was changed and nothing was tried in the game. **Each step counts again before it starts.**

## What is good already, and stays

The code was not built without a design. These patterns are in place and work: no step replaces them.

| Pattern | The problem it answers | Where |
|---|---|---|
| Gateway (one door) | the game's functions change, are missing or answer secret values | `Core/Compat.lua`, over azeroth-lib's *Safe* |
| Observer | something happened and several parts want to know | `Core/EventBus.lua`, over azeroth-lib's *Bus* |
| Registry | a part adds itself and the list does not know it beforehand | `Trackers.Register`, `Router:On`, `MainFrame.AddView` and `AddPage`, the pages others may ask for in `Core/Pages.lua`, the words of `/azp` in `Core/Init.lua` |
| Rules as data | the points change by version, and every client must count the same | `Data/Ruleset_v1.lua`, `Domain/Ruleset.lua` ([ADR 0003](../adr/0003-points-recomputed-from-events.md)) |
| Event log | points that can always be counted again from what happened | `Domain/Ledger/` |
| Pure core | rules that can be tested without the game | `Domain/Scoring.lua`, `Domain/Boost/Rule.lua`, the parts of `Domain/Profiles/` but the door |
| Model and view apart | what to show can be tested without a window | `UI/OtherProfile.lua`, which draws nothing |
| One place for a dangerous rule | a protected frame must not be touched in a fight | `Badges/Overlay.lua` |
| Work in slices | a long job must not stop the game | azeroth-lib's *Jobs*; `Trackers/Backfill.lua` has its own ([L.10](L-azeroth-lib.md)) |

## What is wrong

78 files and about 20,500 lines of code, without comments and empty lines. The sizes of files below include comments.

| # | Problem | Evidence | Why it matters | Step |
|---|---|---|---|---|
| 1 | **Nothing checks who may use whom** | `tools/check_addon.py` checks the order in which files load, not what they name | a wrong dependency is found only by who reads the code | S.1 |
| 2 | **Names that go up** | `Core` names `Data` and `Domain` on 15 lines (`Commands.lua`), `UI` on 2 (`Init.lua`) and `Trackers` on 2 (`Export.lua`). `Domain` names `Network` on 16 (`ProfileStore.lua` reads `Codec`), while `Network` names `Domain` on 19 | the lower part cannot be tested or moved without the higher one; modules (K.9) need the opposite | S.3 |
| 3 | **Circles among what is shown** | `Badges` and `Celebrations` open the window by name (5 and 3 lines), `UI` names `Badges` on 10 | a page that the player could untick one day would leave broken calls | S.3 |
| 4 | **One file with every call to the game** | `Core/Compat.lua`: 1,484 lines, about 20 subjects, and the file changed most often (31 commits since November 2026) | every tracker of M5 adds to it | S.4 |
| 5 | **The saved data has five jobs in one file** | `Core/Config.lua`, 1,037 lines: defaults and rules, validation, load and migrations, reading and writing, the identity of the character. 24 commits | a change to a setting is made beside the code that saves everybody's points | S.5 |
| 6 | **So has the ledger** | `Domain/Ledger.lua`, 1,140 lines: event ids, windows and caps, promotions, append, recompute, compaction, reading, the summary for the network | M5 adds capped rules, M6 adds the head and the weeks | S.6 |
| 7 | **The anti-boost rule and its eyes are together** | `Domain/Boost.lua`, 824 lines: a pure core, then about 500 lines that read the game | other players repeat the rule (A19): what they repeat must not be able to read this client | S.7 |
| 8 | **The profiles of others, and the questions to them** | `Domain/ProfileStore.lua`, 820 lines (the lines saved, plausibility, arrival, reading, eviction); `Network/Sync.lua`, 740 (our profile, beacons, questions, answers, witnesses) | M6 puts relays, leaderboards and consensus on both | S.8 |
| 9 | **Small helpers copied, with different meanings** | `finite` in 9 files, one of which also refuses secret values; `serverNow` in 8, in more than one form; `copy` in 5; `whole` in 4, with three meanings; `sortedKeys` in 4 | a line moved from one file to another can change meaning, and no error appears | S.2 |
| 10 | **Long functions** | 9 over 100 lines, of about 2,200. Five are components that leave with the kit (`DataTable` 388, `Tabs` 273, `Sheet` 176, `Segmented` 122, `Select` 108) | four are left: `Stage:Play` 156, `ProfileView.BuildStatistics` 130, `Rites.Play` 120, `Ruleset.Validate` 107 | S.9 |

## What is left alone, and why

- **`Ruleset.Validate`**: long, but a plain list of checks that runs only in the tests and, in a development build, once at the login ([#129](https://github.com/Finland6738/azeroth-prestige/issues/129)).
- **`Trackers/Backfill.lua`**: 715 lines about one thing. Its slices are the question of [L.10](L-azeroth-lib.md).
- **The widgets and the pages**: the kit replaces the first ([K.4 to K.6](K-azeroth-kit.md)), and the pages are drawn again with it. Separating them now would be done twice.
- **`Data/`**: tables, no logic.
- **The form of the saved data and of the messages**: not touched by any step.

**Not wanted:** classes for things of which there is one (a table with functions is enough in Lua 5.1), inheritance, a container that builds every part, a layer that only passes calls on, a second event bus, and a pattern that adds code without taking a problem away.

## The layers

Decided in [ADR 0023](../adr/0023-layers-checked-and-behaviour-compared.md), checked by `tools/check_layers.py`. A part uses only what is **under** it, or in its own part. What a lower part needs from a higher one is registered by the higher one, or told with an event of the bus.

| | Layer | What it holds |
|---|---|---|
| 6 | Commands and development tools | `/azp`, the export of the contents |
| 5 | What the player sees | pages, celebrations, badges on the frames of the game: they reach each other only by registry or event |
| 4 | Look | theme (the kit's, after K.3), media, motion, widgets and the pictures of the badges |
| 3 | Ears | `Trackers` and `Network`; neither names the other, and it is so today |
| 2 | Domain | ledger, scoring, anti-boost, profiles, attestations, and the written form of a profile (`Codec`) |
| 1 | Data | rulesets, ladder, contents |
| 0 | Core | the door to the game, events, timers, saved data, log |

## Rules of the steps

1. One step, one session, one pull request. No other step that changes code is open meanwhile.
2. **The same behaviour.** No feature, no fix and no new text here. What looks like a bug becomes an issue.
3. **The same points, saved data and messages**, proved with the comparison of S.1 and not believed. No new schema, no new ruleset.
4. **The same names on `ns`.** A part that moves keeps its name and its functions, so who uses it and the tests do not change.
5. Code is moved first and changed after, in separate commits while the step is written.
6. A file is cut where a job ends, not at a number of lines. The first lines of a new file say its one job.
7. A new file is listed in the XML of its folder, in the order of its layer. It needs a restart of the game, not a `/reload`: the release notes say it once.
8. The tests of every module touched pass before and after with the same expectations. A test changes only where it names a file that moved, and the pull request lists each one. The full suite stays for `v1.0.0` ([D-57](../specs/SPEC-00-vision-scope.md)).

## With the other plans

| Work | Order |
|---|---|
| Bugs and issues on the same files | **before** the step that moves the file: [#101](https://github.com/Finland6738/azeroth-prestige/issues/101) and [#127](https://github.com/Finland6738/azeroth-prestige/issues/127) before S.6 (both done on 2027-01-01), [#70](https://github.com/Finland6738/azeroth-prestige/issues/70) before S.5 (done on 2027-01-02, [SPEC-04 §10.2.1](../specs/SPEC-04-data-model.md)) |
| L.9 and L.10 | independent; L.10 not together with S.2 |
| The kit, K.1 to K.8 | if its turn comes, the open step is finished and S stops; it goes on after K.8. K.2 moves the tests to the kit's mock client, so a step of S is never open during it |
| K.9, modules | after S.9 |
| M4.12, M4.13, M5 | after S.10 |
| Seen by S.1: `Sync:Want` for a player whose question is still open queued a second one, which left right after the wait in spite of `SILENT` | **before** S.8: done on 2027-01-02, with the line below ([SPEC-06 §12.3](../specs/SPEC-06-network-protocol.md)) |
| Seen by S.1: a quest could give its points when its last objective advanced at the very end of a boost, the client was stuck for over a second and the quest left the log before the turn-in | **before** S.7: done on 2027-01-02 ([SPEC-02 §8.6.2](../specs/SPEC-02-progression-scoring.md)) |
| Seen by S.6: a digest, a summary or a verified share read in pieces while the data of the character was put aside ([#70](https://github.com/Finland6738/azeroth-prestige/issues/70)) answered with the old ledger | **before** S.8, which uses them: done on 2027-01-02 ([SPEC-04 §10.8](../specs/SPEC-04-data-model.md)) |

## Steps

| Step | Title | Pattern | Use / risk | Model | Effort |
|---|---|---|---|---|---|
| S.1 | The safety net: layers checked, behaviour compared | characterization tests | high / low | Opus | high |
| S.2 | One home for the small helpers | – | medium / low | Sonnet | medium |
| S.3 | No name goes up | registry, observer | high / low | Opus | high |
| S.4 | *Compat* in parts, one door | gateway | medium / low | Sonnet | high |
| S.5 | The saved data by job | one job for each file | medium / medium | Opus | high |
| S.6 | The ledger by job | one job for each file, pure core | high / **high** | Opus | high |
| S.7 | The anti-boost: the rule and its eyes | pure core and adapter | high / medium | Opus | high |
| S.8 | The profiles of others and the questions | repository, one job for each file | high / medium | Opus | high |
| S.9 | What the kit left: pages and celebrations | model and view apart | medium / low | Sonnet | high |
| S.10 | The rules, written for who adds code | – | high / low | Sonnet | medium |

S.1 is first, always. S.2 to S.4 are small and independent. S.6 comes after S.2 and S.5, when the net has been proved on less delicate files. **If only some are wanted, the best for their cost are S.1, S.3, S.6 and S.8**: they are the parts on which M5 and M6 build.

### S.1 — The safety net: layers checked, behaviour compared
- Branch: `step/s-1-net`
- Model: Opus · high
- Depends on: nothing; the owner opened the plan on 2027-01-02
- Spec: SPEC-01 §9.2 and §9.6
- Scope: no file of the addon changes. (a) A check beside `tools/check_addon.py`: who names whom by the layers above, and a function of the game that should go through `Compat` called elsewhere; making a frame stays free. What breaks the rule today goes in a list with its reason, and the list can only become shorter. (b) A tool that plays the same recorded sequence, with the same clock, on two versions of the code and compares the points, the saved data, the messages sent and the answers of `/azp`: a character from nothing, one with a long history, one with data of each older schema, a boost, two players who meet. (c) The ADR of the layers.
- Done when:
  - [x] A name that goes up, added on purpose, fails the check; a self-test shows it.
  - [x] A point, a saved field and a message changed on purpose are each found by the comparison.
  - [x] The check runs in under ten seconds with the other local checks, the comparison in about a minute.
- Tests: the self-tests, `check_docs.py`, `check_addon.py`.
- Docs: the ADR and its index, SPEC-01, CONTRIBUTING, CHANGELOG.
- Real client: nothing.
- *Done (2027-01-02)*: `tools/check_layers.py` (with `tools/lua_names.py`, a parser) and `tools/compare_play.py` (with `Tests/play/`), [ADR 0023](../adr/0023-layers-checked-and-behaviour-compared.md). The check takes three seconds, the comparison 45 to 60 (10 plays, 44 scenes, 41,000 lines, three processes). Its self-test makes ten changes on purpose, among them a point, a saved field, a message, a chat line, the order of two messages, a cap and a wait, and finds each; a moved file and a version against itself give nothing.
- *The limits (S.1b, 2027-01-02)*: two more plays, `limits` and `others`, and new scenes in `boost` and `saved`. Seven changes that no play found (the eight days of `Ledger.KEEP`, the hour of the realm's day, a daily cap, the quests read before a verdict, the two waits of a question, the hour of `SEEN_STEP`) are all found now. About 750 more were tried, one at a time; *What no play sees*, below, says what is left.
- **Counted again**, on `4c956b3`: 78 files, 26,600 lines, 20,700 without comments and empty lines.
  - Problem 2, by name and not by line: three files are not in the folder of their layer (`Commands.lua`, `Export.lua`, `Codec.lua`). With these in their place, **five names go up or across**: `Init.lua`, `UnitMenu.lua` and `ToastView.lua` name `MainFrame`, `UnitMenu.lua` names `OtherProfile`, `OtherProfile.lua` names `Viewer`.
  - Problem 3: what `UI` names of `Badges` is `Provider.lua`, which is Look, and once `Viewer`.
  - Problems 4 to 8, lines of each file: `Compat` 1,501, `Config` 1,108, `Ledger` 1,147, `Boost` 868, `ProfileStore` 820, `Sync` 740. Problem 9: the same counts, and `isWhole` in 2 more files.
  - The game outside `Compat`: **14 names**, 13 in the theme and the widgets, which leave with the kit, and one in `Celebrations/Player.lua`.
- **The list of exceptions**, 19 lines: 5 for S.3, 1 for S.9, 8 for K.3 and 5 for K.4.

**What the next steps must know**

- **S.2**: a helper file in `Core/` is found by every pure file, which may name only what `PURE` lists: add it there. Two helpers with one name and two meanings are not seen by the check.
- **S.3**: change `PLACES` when the three files move, and take the five lines away. The pages of the window are one part and name each other 13 times: the check allows it, K.5 and S.9 look at it.
- **S.5 and all after**: a new call to the game goes in the file of its subject in `Core/Compat/` and in the two lists of `Tests/test_compat_parts.lua`. A part takes no name of another part while the files load.
- **S.6 and S.7**: each pure part gets its line in `PURE`. That is how the check enforces that the rule of the boost names nothing but *Safe*: its line is `("AzerothLib-Safe-1.0",)`.
- **All, and S.5 to S.8 above all**: *What no play sees* is the code to read twice, with the tests that look at it.
- **All**: what the comparison says is *the same*, not *right*. When only the order of the listeners of a game event changes it says *the same lines, in another order*: the game promises no order there either.

**What no play sees** (S.1b). Each rule and limit of these files was changed on a copy, and every play near it was played. Besides what is here, what is left changes nothing that leaves the addon: a guard against data that cannot come, two events of the very same second, a reading done twice.

| Step | What | Who looks at it |
|---|---|---|
| S.5 | The limits of the settings: seconds of a celebration, size of a badge | `test_settings`, `test_config` |
| S.5 | `MAX_ISSUES` (50 notes on bad data) | `test_config`, since S.5 |
| S.6 | `Ledger.PIECE`, and how the digest is shared among frames | `test_ledger`, `test_attestation`, since S.6 `test_ledger_parts` |
| S.6 | `APEX_MIN_VR`; the steps and the gap that `Scoring` uses when a ruleset gives none | `test_ruleset`, `test_scoring` |
| S.7 | In `refresh`, the last reading of the quests and of the reputation before the state changes is done in two places. Either of the two can go and no play says it: keep both, or show why one is enough. S.7 kept both | since S.7 `test_boost_parts` and `test_boost`, which find each of the four if it goes |
| S.8 | The size of the store: `TARGET`, `TRIGGER`, `DETAILS`. The play *when there is no room for all* makes the store small, so it sees the rules and not these numbers | `test_profile_store` |
| S.8 | `CEILING`, `TOPS`, `OPENED`, `LOGIN_WAIT` of the store and `KEPT` of `Sync`: the numbers alone | since S.8 `test_profile_parts` and `test_sync_parts` |
| S.8 | In `Sync`, the 50 pieces a minute are counted when a question comes and again when the answer leaves: either count can go and no play says it. S.8 kept both: the first keeps those we remember few, the second knows how many pieces there are | since S.8 `test_sync_parts`, which finds each of the two if it goes |
| – | The weight of a witness, `NAMES`, `LOG`, `LOG_NAMES`, `ROWS`, `QUEUE`, `EARLY` of `Attestation`, which no step moves | `test_attestation` |
| – | `LOG_AGE` (90 days) and `PROFILES` (50) of `Attestation` | **nobody** |

Where it says *nobody*, read the number in the diff: a step that only moves code does not change it.

### S.2 — One home for the small helpers
- Branch: `step/s-2-helpers`
- Model: Sonnet · medium
- Depends on: S.1
- Scope: one file in `Core/` for what problem 9 lists; each file keeps a local name, for speed. What differs gets a different name: the number that refuses secret values, and the three meanings of `whole`. What azeroth-lib already has is used from there.
- Done when:
  - [x] No helper of problem 9 is written twice, and two meanings never share a name.
- Tests: the files that use them; the comparison of S.1.
- Docs: SPEC-01 §9.7, CHANGELOG.
- Real client: nothing.
- *Done (2027-01-02)*: `Core/Values.lua` (pure: only *Safe*) and `Core/Clock.lua` (the time, through `Compat`), with `Tests/test_values.lua` on the awkward inputs; SPEC-01 §9.7.16 lists the functions. azeroth-lib's *Safe* had none of them.
- **Counted again**, on `e93cebb`: `finite` 9 copies of the plain one (`Config.isFinite` among them) and `Boost`'s, which refuses a secret value; `serverNow`, under four names, had three meanings; `whole` three, and the two `isWhole` differ from each other on infinity; `copy` 4 and `Config`'s; `sortedKeys` 3 and the ledger's, in pieces. Also written twice: the counter `list[name] + 1` (5), the entries of a table (2 and 2, by what they say of a value that is not a table), the counters as a text (2, and `Attestation`'s, which writes a fraction), `positive`, `part` (the sub-table), the four readings of the time and `epoch`. What differs stayed in its file under a name of its own.
- **Left as they are**, written more than once and not a value helper of `Core`: `versionIsPossible` (`Codec` and `ProfileStore`, the same rule of the protocol: in one place since S.8), the listeners of `Overlay`, `OtherProfile` and `BoostIndicator` (S.3), the repeated functions of the views and of their cards (S.9 and the kit), the one-line loggers of each file; and names shared by unrelated functions: `num` (`Compat`, `Ruleset_v1`), `part` (`Diagnostics`, `Base`), `isUncovered` (`ProfileStore`, `Sync`).

### S.3 — No name goes up
- Branch: `step/s-3-no-name-up`
- Model: Opus · high
- Depends on: S.1
- Scope: `Commands.lua` and `Export.lua` leave `Core` for the top layer; the registry of the words of `/azp` stays where it is. `Codec.lua` goes under the domain: it is pure, and names only `Core` and `Data`. Who wants a page opened asks for it by its id, without knowing the window; with the page missing, the answer is a clear "no". The same for the channel's name that `Badges/Chat.lua` reads from `Network`.
- Done when:
  - [x] The list of exceptions of S.1 is empty, or each line left has a reason the owner has seen.
  - [x] The messages are the same, byte by byte.
  - [x] A page missing on purpose breaks no badge, no celebration and no command.
- Tests: commands, export, codec, profile store, badges, celebrations, main window; the comparison of S.1.
- Docs: SPEC-01 §9.3 and §9.7, CHANGELOG.
- Real client: a page opened from the menu of a player and from the summary of the celebrations.
- *Done (2027-01-02)*: `Commands/Commands.lua` and `Commands/Export.lua` (a new folder, loaded last) and `Domain/Codec.lua`. `Core/Pages.lua`: the window registers `"window"`, `"profile"` and `"player"`, and `/prestige`, the summary and the menu of a player ask for them by id (`Can`, `Ask`; [SPEC-01 §9.7.17](../specs/SPEC-01-platform-architecture.md)). `Viewer.IsMine` is now `Config:IsPlaying`, with the same answer. `Core/HiddenChannel.lua` carries the channel's name to the badges. The five lines of S.3 left the list: 14 stay, for S.9, K.3 and K.4. `Tests/test_pages.lua` takes the files of the window away.
- **The order of the help**: loaded last, `Commands.lua` would have put `/azp privacy` after `/azp celebrate`. A word of `/azp` can now name its switch (`opts.switch`), so it is registered in its place and exists only with the switch on.
- **Seen, not fixed**: with the page of another player open, a click on the summary of the celebrations opens the Profile tab as it is, that is on the other player and not on our own ranks. `"profile"` keeps it so.
- **For K.5**: the new window registers the same three ids; nothing else has to know it.

### S.4 — *Compat* in parts, one door
- Branch: `step/s-4-compat`
- Model: Sonnet · high
- Depends on: S.1
- Scope: one file for each subject in `Core/Compat/` (player, groups and units, instances, quests and reputation, maps and flight, professions, time, sound, chat and channels, frames and menus). `ns.Compat` stays the only name, with the same functions; `Compat.API` stays one list, filled by the parts.
- Done when:
  - [x] The functions of `ns.Compat` and the list of the API are the same before and after.
  - [x] No part names another but the common one, and secret values are met in one place.
- Tests: compat, mock, every tracker; the comparison of S.1.
- Docs: SPEC-01 §9.3, CHANGELOG.
- Real client: `/azp debug` gives the same lines ([checklist S](../checklists/S.md)).
- *Done (2027-01-02)*: `Core/Compat.lua` (1,501 lines) is `Core/Compat/`, with the same bodies in the same order inside each subject:

  | File | Lines | `ns.Compat` |
  |---|---|---|
  | `Common.lua` | 107 | the list of the API, the tools that guard a call, `shownName` |
  | `Player.lua` | 179 | `Player`, `Client`, `Creature`, `PvP` |
  | `Units.lua` | 234 | `Group`, `Unit`, `Auras`, `Guild`, `Friends` |
  | `Instances.lua` | 166 | `Instance`, `Journal` |
  | `Quests.lua` | 199 | `Quests`, `Reputation` |
  | `Maps.lua` | 178 | `Map`, `Taxi` |
  | `Professions.lua` | 119 | `Professions` |
  | `Time.lua` | 66 | `Time` |
  | `Sound.lua` | 29 | `Sound` |
  | `Chat.lua` | 140 | `Chat`, `Channel`, `Text` |
  | `Frames.lua` | 270 | `UI`, `NamePlates`, `Tooltip`, `Menu`, `Cinematic`, `Errors` |
  | `Close.lua` | 4 | takes the tools away |

- **Borders**: `NamePlates` is whole with the frames (the plate of a unit needs the guard of a forbidden frame); `Instance.Name`, which stood with the quest log, and the Encounter Journal are with the instances; the guild and the friends are with the units; the client's strings (`Text`) are with the chat; cinematics are with the frames that `Conditions` reads beside them.
- **Between parts**: two calls, both in `Units.lua` and both asked of `ns.Compat` when called: `Unit.Name` and `Unit.NameParts` ask `Player.Realm`, `Auras.Watch` asks `UI.CreateFrame`. `shownName`, which two parts use, went to the common one.
- **How the parts get the tools**: `Common.lua` leaves them in `Compat.tools` and `Close.lua` takes them away, so there is no new name on `ns` and nothing to reach after the load. The library's *Safe* is not handed over (the check of the layers follows it only as its own local): each part that needs it takes it from LibStub, as `Compat.lua` did.
- **The list of the API**: its lines were in the order of the milestones, so each part adds them in blocks with a number that keeps that order.
- **Checked**: `Tests/test_compat_parts.lua` holds the 132 functions, the 13 other values and the 163 lines, written before the cut; the comparison of S.1 found no difference, and the report of `/azp debug` is the same in the offline client.
- **Seen, not fixed**: the comment on `Compat.API`, and SPEC-01 §9.7.5, say that `/azp debug` shows from these rows what the client lacks. The report does not read the list.

### S.5 — The saved data by job
- Branch: `step/s-5-saved-data`
- Model: Opus · high
- Depends on: S.2
- Scope: the jobs of problem 5 in files of their own; `ns.Config` keeps every function. Each migration is one function with its number, in a list. The code that repairs data touches nothing but the data it is given.
- Done when:
  - [x] Data of every older schema, and damaged data, load with the same result as before.
  - [x] The identity of the character behaves as [ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md) says, and a character made again as [SPEC-04 §10.2.1](../specs/SPEC-04-data-model.md) says (`Config:SetAsideFormer`, `Config:SetPlayed`, `Config.undecided`; `Tests/test_recreated.lua` and the play `recreated`).
- Tests: config, identity, settings, ledger, privacy; the comparison of S.1.
- Docs: SPEC-01 §9.7, SPEC-04, CHANGELOG.
- Real client: a login with the data of `v0.3.0` ([checklist S](../checklists/S.md)).
- *Done (2027-01-02)*: `Core/Config.lua` (1,276 lines) is `Core/Config/`, with the same bodies in the same order inside each job:

  | File | Lines | Its job |
  |---|---|---|
  | `Rules.lua` | 221 | what the data is: schema, names, limits, defaults, the rule of every field and setting, `Config.DEV` |
  | `Repair.lua` | 277 | the check of a value, and what brings a saved table within the rules; **pure** |
  | `Migrations.lua` | 95 | one function for each schema, and what runs those needed in order; **pure** |
  | `Load.lua` | 160 | the load of the two variables, read-only mode, the list of the problems |
  | `Access.lua` | 83 | `Account`, `Char`, `Get`, `Setting`, `Set` |
  | `Character.lua` | 356 | the key, the id, `myChars`, a character made again with an old name |
  | `Report.lua` | 138 | sizes, what the player is told at login, the lines of `/azp debug` |

- **Seven files and not six**: the migrations are apart from the load because they are pure and the load is not, so the check of the layers can hold them to it, and a new schema does not touch the code that writes the saved data.
- **The repair touches only what it is given**: the time is an argument, and what it finds goes to a function of who calls (`tell`), which the load ties to `Config.issues` and to the log. `Config.Sanitize` and `Config.SetAside` stay the door, and the only new name on `ns.Config` is `Config.Repair`, the two pure functions. The way through a path, which the repair and `Set` share, went to `Core/Values.lua` (`PathParts`, `ParentOf`).
- **Checked**: the comparison of S.1 finds no difference in its 11 plays. `Tests/test_config_parts.lua` holds the 36 functions, the fixed values, the 89 rules with their limits and the defaults of the settings, written before the cut, and runs the pure files with the Lua library alone and a `Config` that raises when anything but a rule is read or anything is written. 30 changes made on purpose, one at a time, are all found, by a play or by a test. Nothing saw three of them at first, the guards for a secret value in `Set`, `IsMyChar` and `LoadFailed`: they have their tests now.
- **`MAX_ISSUES`** has its tests. `tools/check_package.py` looked at the development flag only if its file was there: now a missing one is an error.

### S.6 — The ledger by job
- Branch: `step/s-6-ledger`
- Model: Opus · high
- Depends on: S.2, S.5
- Spec: SPEC-02, SPEC-04 §10.3 to §10.8
- Scope: the jobs of problem 6 in files of their own. The arithmetic (ids, windows, caps, points, compaction, summary) becomes pure: it receives the events and the time, and reads neither the game nor the settings. What is left in `Ledger.lua` is the door: it records, saves and tells. The cost of a login and of an event is written before and after, and neither gets worse.
- Done when:
  - [x] Points, peaks, promotions, digest and summary are the same on every sequence of S.1, and on events that arrive in another order.
  - [x] The pure parts are tested without the mock client.
- Tests: ledger, scoring, ladder, boost, every tracker, attestation, sync, profile, history; the comparison of S.1.
- Docs: SPEC-01 §9.7, SPEC-04, CHANGELOG.
- Real client: the history and the points of a real character before and after ([checklist S](../checklists/S.md)).
- *Done (2027-01-02)*: `Domain/Ledger.lua` (1,135 lines) is `Domain/Ledger/`:

  | File | Lines | Its job |
  |---|---|---|
  | `Events.lua` | 139 | one event: its id, keys, category, day and week, and the order of the ledger; **pure** |
  | `Windows.lua` | 140 | the points of an event with what its window has counted: repeats, `perKey`, `maxCount`, cap; an event that comes late; **pure** |
  | `Compaction.lua` | 112 | which events become lines of `compact`, and what those lines say; **pure** |
  | `Index.lua` | 123 | what is known of all the events at once: who may enter, where it goes, the full recount; **pure** |
  | `Digest.lua` | 210 | what the network says of the ledger: the fingerprint by days, the summary; **pure** |
  | `Ledger.lua` | 584 | the door: it reads the client, saves, tells, keeps the memory of the session, and answers what others ask |

- **What the pure parts get**: the events, the time, and the rules as a door with `Rule`, `Points` and `Constant`, which is `ns.Ruleset`. They write only in the tables they are given, and say what changed by what they return or through a function of who calls (`touched`, `aside`), as the repair of S.5 does.
- **The promotions, the peaks and the readings stay in the door**: they write the saved data and emit an event between one write and the next, and that order is what the others see. Apart they would share all its state.
- **Checked**: the comparison of S.1 finds no difference in its 11 plays. `Tests/test_ledger_orders.lua` holds what the code before the step gave for the events of 4 plays in 6 orders each, whole and compacted half way; 102 orders of each were also compared once between the two versions, 816 results, all the same. `Tests/test_ledger_parts.lua` holds the functions and fixed values of `ns.Ledger`, runs the pure parts with the Lua library alone, and replaces the saved table of the character during a session. 64 changes were made on purpose, one at a time: 63 are found, and the last changes nothing (a reason that comes with a new event is left out twice). Nothing saw six of them at first: the first date of a line of `compact` that is there already, the names of who is confirmed only at trust level 3, a line with more verified points than points, a summary read by a listener of the new event, and the ledger or a trust level that changes between two pieces of the digest or of the summary. They have their tests now.
- **The cost**, before and after, on the same computer with the same script, the versions in turn, 5,000 events (milliseconds, lowest and median): a login 55 and 58, now 54 and 58; the digest 70 and 73, now 70 and 73; the summary 73 and 78, now 74 and 80; 20 events of a day already passed, each before 200 others, 56 and 65, now 58 and 66; 20 `Record` 27 and 28, the same now. One event, measured on 6,000 at a time in both turns: 0.030 ms outside every window and 0.028 inside, both before and after. The differences are within what changes from one run to the next. The memory left after a login, with digest and summary read, goes from 10,547 to 10,558 KB: 11 KB more, the code of five more files, whatever the length of the ledger.
- **Seen, and the same before the step**: when the saved table is replaced while a digest or a summary is being made a piece at a time, that one answer is of the old table; the next is right. `Sync` asks again by itself, the ratio of `Attestation` stays old until it is read again.

### S.7 — The anti-boost: the rule and its eyes
- Branch: `step/s-7-boost`
- Model: Opus · high
- Depends on: S.1
- Spec: SPEC-02 §8.6, SPEC-05
- Scope: the pure core in a file that cannot reach the client; what looks at the group, the auras and the nameplates in another. `ns.Boost` keeps every function.
- Done when:
  - [x] The file of the rule names no other part but *Safe*, and the check of S.1 enforces it.
  - [x] Every verdict is the same as before.
- Tests: boost, boost indicator, ledger, adventurer, attestation; the comparison of S.1.
- Docs: SPEC-01 §9.7, CHANGELOG.
- Real client: nothing new.
- *Done (2027-01-02)*: `Domain/Boost.lua` (893 lines) is `Domain/Boost/`, with the same bodies in the same order:

  | File | Lines | Its job |
  |---|---|---|
  | `Rule.lua` | 338 | the rule: levels, triggers, spans, flags, the verdict, the violations that the others look for, the pruning; **pure** |
  | `Boost.lua` | 609 | its eyes and its door: group, nameplates, auras, quest log, standings, the timers, the memory of the session, the state of the character, `BOOST_CHANGED`, and what others ask |

- **The rule names only *Safe***, and its line in `PURE` says so. It did not need `ns.Values`: the one function that is close, `Finite`, does not refuse a secret value. The limit of this client comes to it as an argument; `ViolatesG` and `Violations` take none and use `MAX_LEVEL`, so two clients give the same answer. The only new name on `ns` is `BoostRule`; `ns.Boost` has every function and constant as before.
- **The eyes are one file**: group, nameplates, auras, quests and standings share the level, the state and the same `refresh`, and the order between a last reading and the change of the state is what decides a verdict. Apart they would share all of it.
- **Checked**: the comparison of S.1 finds no difference in its 11 plays (54 scenes, 52,118 lines). `Tests/test_boost_parts.lua` holds the 32 functions and the fixed values of `ns.Boost`, runs the rule with the Lua library and a stand-in of *Safe* alone, with secret values that raise when they are read, and replaces the saved table of the character during a session; what it says of the eyes also passes on the code of before the step. 96 changes were made on purpose, one at a time: 95 are found, and the last changes nothing (the readings of a boost that is over, kept in memory: the next one takes its own). `test_boost` did not see at least 21 of them, among them who is warned before a change, the standings read at a new trigger and at the end of a window, the spans that end at level 51, a secret level in `PLAYER_LEVEL_UP`, and a buff that counts for two fights: they have their tests now.
- **The cost**, before and after, on the same computer with the same script, the versions in turn (lowest and median, in milliseconds): the context and the verdict of 6 events 0.130 and 0.139, now 0.130 and 0.138, and with 200 spans saved 2.53 and 2.60, the same now; one `Record` with 200 spans 1.76 and 1.80, the same; a log event 0.004 and 0.005 while not BOOSTED, the same, and while BOOSTED 0.420 and 0.435, now 0.415 and 0.435; with its reading of 25 quests 1.27 and 1.33, the same; a scan of 40 nameplates 1.07 and 1.13, the same, and 1.87 and 2.07 when the last one helps, now 1.93 and 2.07. The differences are of one tick of the clock.
- **Seen, and the same before the step**: when the saved table is replaced while a group member is far above, `Boost:Now()` says no until the next event of the roster, so the mark of the boost may be missing; the events are void all the same, because their context says who was there.

### S.8 — The profiles of others and the questions
- Branch: `step/s-8-profiles`
- Model: Opus · high
- Depends on: S.3
- Spec: SPEC-04 §10.3, SPEC-05 §11.5, SPEC-06 §12.3
- Scope: `ProfileStore` by job: how a line is written and read, what is believed, what stays when there is no room, and the door. `Sync` by job: what we say, what we ask, what we answer. The plausibility checks become a list with their numbers, so M6 adds one without touching the others. [D-61](../specs/SPEC-00-vision-scope.md) does not change: data is asked only when it is needed.
- Done when:
  - [x] The simulator gives the same messages in the same order, and the same store at the end.
  - [x] The cost of reading a full store is not higher than before.
- Tests: codec, profile store, attestation, sync, simulator with `--long`; the comparison of S.1.
- Docs: SPEC-01 §9.19, CHANGELOG.
- Real client: nothing new; the network is off.
- *Done (2027-01-02)*: `Domain/ProfileStore.lua` (814 lines) is `Domain/Profiles/`, and `Network/Sync.lua` (746) is `Network/Sync/`. `ns.ProfileStore` and `ns.Sync` have the same functions and values, and no caller changed:

  | File | Lines | Its job |
  |---|---|---|
  | `Domain/Profiles/Plausibility.lua` | 201 | what is believed: the checks C1 to C10 as a list, and their numbers; **pure** |
  | `Domain/Profiles/Line.lua` | 91 | how a saved line is written and read; **pure** |
  | `Domain/Profiles/Eviction.lua` | 121 | who goes when there is no room; **pure** |
  | `Domain/Profiles/ProfileStore.lua` | 534 | the door: which version stays (G1 to G18), what is written, told and answered |
  | `Network/Sync/Common.lua` | 48 | the rates, the numbers of the session, what the parts share |
  | `Network/Sync/Profile.lua` | 218 | our own profile: the one file that decides what is told of the player |
  | `Network/Sync/Beacons.lua` | 182 | when it is announced, and where; sends `HEL` |
  | `Network/Sync/Questions.lua` | 197 | whom we ask, and when; sends `PRQ` |
  | `Network/Sync/Answers.lua` | 71 | who is answered, and how much in a minute; sends `PRF` |
  | `Network/Sync/Witnesses.lua` | 48 | the confirmations of `Attestation`; sends `ATT`, `ATQ`, `ATA` |
  | `Network/Sync/Sync.lua` | 130 | the door: starts the parts, tells them what changed, reports |

- **A check is an entry of `CHECKS`**, with its number, what it looks at and its function, in the order of before: the first that fails is the one saved. A test adds a C11 with one entry and nothing else.
- **The merge stays in the door**: the rules G1 to G18 use the count, who relayed, the sections of the session and the saved table together.
- **What leaves this computer is checked in one file**, as before: `Network/Sync/Profile.lua`. A test says that nobody else there reads the data of the player, and that in the whole addon only four files send, each the messages that the head of `Sync.lua` names.
- **Checked**: the comparison of S.1 finds no difference in its 11 plays (54 scenes, 52,118 lines), and a store of 22,000 profiles made with a fixed seed, which reaches every check, an eviction and every way to read, has the same lines at the end and gives the same answers (79,060 lines recorded). `Tests/test_profile_parts.lua` and `Tests/test_sync_parts.lua` hold the shape of the two doors, the sizes that nobody looked at and the two counts of the 50 pieces, all written on the code of before; then the pure parts run with the Lua library and the names of `PURE` alone: every mix of checks that fail together, a line cut at each byte and with each byte changed, and an eviction against a plain sort in 200 stores made at random.
- **75 changes were made on purpose**, one at a time: 71 are found. Three are two guards of the same thing (the detail that is not shared is left out when the profile is built and again when an answer leaves; a profile of another character is forgotten and not used), found when both go. One changes nothing (who relayed, remembered after first hand came). For 15 of them a test was added, among them **another character that the player keeps hidden, or a name of before a rename, told in an answer**: in the test of before twelve public characters came first and the list ends at ten. The code was right; it has its test now.
- **The cost**, before and after, on the same computer with the same script, the versions in turn (lowest and median of five, in seconds): 20,200 profiles read 3.22 and 3.26, now 3.21 and 3.29; the same asked for their state 2.24 and 2.29, now 2.27 and 2.29; 6,000 beacons 0.560 and 0.577, now 0.570 and 0.588; 3,000 heads 0.676 and 0.687, now 0.691 and 0.702; an eviction of 1,200 0.336 and 0.342, now 0.334 and 0.343. A head may take 5 millionths of a second more, for the list of the checks.

### S.9 — What the kit left: pages and celebrations
- Branch: `step/s-9-pages`
- Model: Sonnet · high
- Depends on: S.3, K.8
- Scope: the pages and the celebrations counted again. The pages are drawn again in K.5 and K.6, which already keep what to show apart from how: this step finishes what was left, and gives names to the phases of `Stage:Play` and `Rites.Play`.
- Done when:
  - [ ] What each page shows is tested without a window.
  - [ ] The previews of each page and of each celebration are the same before and after.
- Tests: the views and the celebrations touched.
- Docs: SPEC-08, SPEC-09, CHANGELOG.
- Real client: each page and one celebration of each level (checklist).

### S.10 — The rules, written for who adds code
- Branch: `docs/s-10-rules`
- Model: Sonnet · medium
- Depends on: the steps above
- Scope: in SPEC-01 the layers, the table of the patterns with an example from the code for each, and *where does my code go* for the usual cases: a new tracker, a new call to the game, a new saved field, a new message, a new page, a new check on the profiles. The numbers of [What is wrong](#what-is-wrong) counted again beside the old ones.
- Done when:
  - [ ] Each case names the files to touch and the test to write.
  - [ ] The files that M5.1 and M6.1 will add have their place.
- Tests: `check_docs.py`.
- Docs: SPEC-01, CONTRIBUTING, M5 and M6 where they name a file that moved, CHANGELOG.
- Real client: nothing.
