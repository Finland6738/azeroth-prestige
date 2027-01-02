# L — The shared library (azeroth-lib)

**Goal:** the foundations Prestige wrote for itself come from [azeroth-lib](https://github.com/Finland6738/azeroth-lib), as [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md) decided, and the old code is deleted. **The port** takes events, timers, guarded calls and the diagnostic report, with the same behaviour for the player and the same saved data. Who the player is comes later, together with the corrections of the saved identity.

**Exit criterion (in game):** the [checklist](../checklists/L.md) passes with one client and one character: same character, same points, same history as before, and a clean `/azp debug`.

**Release:** none for now ([Q38](../specs/SPEC-11-risks-open-questions.md)): the checklist runs in the one test at the end ([D-56](../specs/SPEC-00-vision-scope.md)). From the merge of L.4 to the merge of L.8 no version of Prestige was released ([why](#the-release-gate)); L.8 removed the hold.

**When:** **now, before M4**: the owner's decision of 2026-12-31 ([D-54](../specs/SPEC-00-vision-scope.md)), which replaces D-53 (after M4, [Q37](../specs/SPEC-11-risks-open-questions.md)). The same day the owner said that this is only the port: corrections, open issues and new features come afterwards. So L.3, L.3b and L.3c, which are corrections, and L.5 and L.6, which need them, wait for that round of corrections, **still before M4.1**, because M4 sends the character key to other players.

**Read again on 2026-12-31** against library tag `v0.6.0` and Prestige `7b0be2d`; the first reading (2026-12-27) was against `v0.1.0`, when *Safe*, *Client* and *Report* were not final. Where a line says "tried" it was a local test on the mock client. Nothing here has been tried in the game.

| Step | Title | Kind | Model | Effort | Why |
|---|---|---|---|---|---|
| L.1 | Embedding and *Bus* | standard on existing foundations | Sonnet | medium | one file, two functions used, the recipe exists in another addon |
| L.2 | *Timers* and `AfterCombat` | many call sites | Sonnet | high | about 50 calls in 16 files, and a key means something else than a tag |
| L.3 | *Later.* Fix: the saved identity survives the load | small data fix | Sonnet | medium | two corrections named line by line, no library |
| L.3b | *Later.* Fix: the key waits for the client | saved data | Opus | high | a mistake costs a player's points or doubles a character |
| L.3c | *Later.* Fix: a secret unit in an event raises nothing | small fix | Sonnet | medium | four lines, one check already there |
| L.4 | *Safe* under `Compat` | many call sites | Sonnet | high | about 30 places by hand, and the mock client changes |
| L.5 | *Later.* *Client*: who the player is | many edge cases | Opus | high | the rules and their tests come with L.3b; only the source of the answers changes |
| L.6 | *Later.* *Client*: combat and chat | standard on existing foundations | Sonnet | medium | one file, few callers |
| L.7 | *Report* | many edge cases | Sonnet | high | privacy: nothing that is hidden today may show |
| L.8 | Final tag, in-game check, release preparation | checklist, release preparation | Sonnet | low | no design left |
| L.9 | *Waits for the owner's go.* *Timers*: a repetition that always fails stops | many edge cases | Sonnet | high | one option of the library, but a celebration that stops must leave the screen clean |
| L.10 | *Waits for the owner's go.* The backfill and *Jobs*: measure, then decide | points, measures | Opus | high | the points of a character are given once, and must be the same |

**The port is L.1, L.2, L.4, L.7, L.8, in this order.** L.2 and L.4 need only L.1; L.7 needs L.4. The steps marked *later* are the round of corrections, in the order L.3, L.3b, L.3c, L.5, L.6: L.5 needs L.3b and L.4, L.6 needs L.2 and L.5.

**L.9 and L.10 are what is left to refactor with the library** (written on 2027-01-01, with the library at `v1.0.0`). **Neither is started, and neither is "the next step"**: a session skips them until the owner says go, and the steps of M4 go on. They are better done before [K](K-azeroth-kit.md), which rewrites the celebrations.

## The answer for each module

| Module | Answer | Why |
|---|---|---|
| *Bus* | **taken**, L.1 | the same functions as `Core/EventBus.lua` |
| *Timers* | **taken**, L.2 | the same work as `Core/Scheduler.lua` and `Restrictions.OutOfCombat` |
| *Safe* | **taken**, L.4 | the lower half of `Core/Compat.lua` |
| *Report* | **taken**, L.7 | the first half of `Core/Diagnostics.lua`. It does not need *Client*: the names come from `knownNames`, which stays ours |
| *Client* | **later**, L.5 and L.6 | it cannot give today's key at the moment we take it ([tried](#why-client-waits-for-the-corrections)). For combat and chat alone it would bring 44 KB in the place of about 40 lines, and nobody reads the chat state before M4 |
| *Store* | **not needed** | `Core/Config.lua` already works on a copy, takes a missing step for a failure, keeps newer data read-only and says why. The module would replace about 60 lines, change nothing for the player and put his saved data at risk. To look at again when a schema changes |
| *Jobs* | **not now** | one user, the backfill, which runs once for a character, already in slices of 4 ms out of combat and out of instances. The export of development builds is the other one. To look at again when M4 or M6 brings long work. **Taken with M4.4** (2027-01-01) for the eviction of the known profiles, and only for it ([ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)). The backfill is looked at again in [L.10](#l10--the-backfill-and-jobs) |
| *Comm* | **with M4.3** (decided by M4.1, 2027-01-01) | It does all that AceComm would: prefix, splitting, priorities, and the result of each message. The format, the queue and the limits stay ours ([what M4 takes](#what-m4-takes-from-comm)) |

**A first real use.** On 2026-12-31 only *Jobs* is inside a released addon (Threatwarden). *Bus* and *Timers* are on the main branch of Finland Dragon Credit Points, in no release. *Safe* and *Report* are in no addon at all: Prestige or Unspoken, whichever comes first, is their first use outside the library's own tests. The owner knows (2026-12-31).

**Weight:** loaded alone, outside the game, *Bus* takes 21 KB, *Timers* 29, *Safe* 18, *Report* about 76.

## What each module replaces

Rules for every row: the module is called directly, with no wrapper of ours around it; what is replaced is deleted in the same pull request; only the modules in use are listed in `embeds.xml`. *Comm* replaces nothing, since Prestige sends no messages today: [what M4 takes from it](#what-m4-takes-from-comm) was settled by M4.1.

### *Bus* → `Core/EventBus.lua`

| Today | Becomes | Called by |
|---|---|---|
| `Bus:On(event, fn)`, `Bus:Emit(event, ...)` | the same names on `ns.Bus = Bus:New("AzerothPrestige", { events = EVENTS, quietErrors = true, onError = … })`; `onError` calls `Log.Error` | Queue, Conditions, Config, Init, Restrictions, Boost, Ledger, Backfill, BoostIndicator, HistoryView, MainFrame, Minimap, ProfileView, Settings, Theme |
| `Bus:Off`, `Bus:ListenerCount` | `Off(event, fn)`, `Count` | tests only |
| `Bus:DebugLines`, `Bus.errors` | the same names | the debug section, tests |

Differences:
- `Off(event)` without a function removes nothing and returns `false`; today it removes every listener.
- A listener removed while its event is delivered does not run any more; today it still runs that once.
- An event that is not in the list is recorded in `Bus.errors` with `kind = "unknown"` ("On of an unknown event: X"); today it is in `Bus.unknown`. The check in `Tests/lib/harness.lua` that fails such a test must read the new place. It also goes to `onError`, so it would reach the log as an error; today it is a warning.
- The library calls `xpcall` with arguments. Our mock client already passes them on, so nothing changes there (tried).

**Stays:** the list `EVENTS` and its comments: they are our contract ([SPEC-01 §9.8](../specs/SPEC-01-platform-architecture.md)).

### *Timers* → `Core/Scheduler.lua`, `Compat.Timer`, `Restrictions.OutOfCombat`

| Today | Becomes | Called by |
|---|---|---|
| `After(s, fn, tag)`, `Every(s, fn, tag)` | `ns.Timers:After(s, fn, key)`, `:Every(s, fn, key)` | Fx, Queue, Export, Restrictions, Boost, Ledger, Adventurer, Artisan, Backfill, Pathfinder, BoostIndicator, MainFrame, Controls |
| `Debounce(tag, s, fn)` | `:After(s, fn, key)`: **the order of the arguments changes** | Boost, Adventurer, Artisan, Backfill, Delver, Pathfinder, BoostIndicator, HistoryView, ProfileView |
| `CancelTag(tag)`, `Has(tag)` | `:Cancel(key)`, `:Waiting(key)` | the same files |
| `Cancel(handle)`, `Count()` | `handle:Cancel()`; no count, only the first line of `DebugLines` | tests only |
| `Restrictions.OutOfCombat(tag, fn)` | `:AfterCombat(fn, key)` | `UI/Minimap.lua`, `UI/Settings.lua` |

Differences:
- **One key holds one waiting call.** Today two `After` with one tag both run; with the library only the second does (tried: 11 becomes 10). Two places count on it. `seek` in `Trackers/Pathfinder.lua`: two areas found within 2 seconds would lose the first, **and its points**: no key there. The snackbar in `UI/Widgets/Controls.lua`: the key is the snackbar itself, so two of them do not stop each other.
- Wrong arguments raise; today they return `nil`. **A negative delay runs at the next frame; today it never runs** (tried). Delays that come from a calculation, such as the expiry in `Domain/Boost.lua`, are looked at one by one.
- A repetition asks the client for a new timer at each beat; today one ticker serves them all. It matters only for the two fast ones, `Fx.TICK` and the window drag: to watch in the game.
- `maxFailures` stays unset: a repetition that always fails goes on, as today ([#125](https://github.com/Finland6738/azeroth-prestige/issues/125) is a correction, not the port; it is [L.9](#l9--a-repetition-that-always-fails-stops)).
- `Every` is a chain of single timers that keeps its beat, and a missed beat is not made up. In the mock client (10 frames a second) `Every(0.02)` runs 10 times a second and not 50, so the tests of `Celebrations/Fx.lua` and of the window drag must advance in small steps. In the game a ticker does not run more than once a frame either.
- `AfterCombat` runs its work at the event of the client, maybe before our `Restrictions` says that combat is over. Neither caller asks it.

**Stays:** nothing of the file. The rows of `Compat.API` for `C_Timer` stay: they tell in `/azp debug` what the client lacks.

### *Safe* → the lower half of `Core/Compat.lua`, `Restrictions.SafeGet`

| Today | Becomes | Called by |
|---|---|---|
| `Resolve(path)` | `Safe.Find` | 7 places in `Compat` |
| `first(path, ...)`, `field(t, key)` | `Safe.Get` (in parentheses where one value may pass), `Safe.Field` | about 125 places in `Compat`; a `local` keeps the names |
| `IsSecret` | `Safe.IsSecret` | `Compat`, and Conditions, Config, Diagnostics, Export, Log, Boost, Adventurer, Artisan, Delver, Pathfinder |
| `call(path, ...)` and `values[2]` | stays a local helper of a few lines that packs the results of `Safe.Call` | 23 places in `Compat` |
| `Compat.Call`, `Compat.Run`, `Compat.Readable` | `Safe.Call`; `not Safe.IsSecret(v)` | 7 places; tests |
| `Restrictions.SafeGet(fn, ...)` | deleted | tests only |

Differences:
- The states are `ok`, `secret`, `missing`, `error` and the new `blocked`, for `available`, `restricted`, `missing`, `error`: about 10 comparisons change by hand. A state that is not `ok` or `secret` gives no result; `blocked` must be treated as `error`, never as "no".
- **`blocked` is new:** when the client announces a refused action during one of our calls, also one of another addon, the call counts as failed. Today its result is used. Rare; the owner was told on 2026-12-31.
- After `error` comes the text of the error, not a result: code that reads the second value without looking at the state would take it for data.
- `canaccesstable` is asked too. The mock answers `false` for a table with a single secret field, and *Safe* would then lose the whole table: the mock is corrected in the same step ([library ADR 0006](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0006-safe-calls-with-a-state.md)).

**Stays:** `Compat` itself, with everything that knows the game (`Player`, `Quests`, `Reputation`, …), and `Compat.API`. Its loops stay on `Safe.Field`: `Safe.Copy` stops at 20 000 entries, and a character may have up to 50 000 completed quests (`Quests.MAX_COMPLETED`).

### *Client* → parts of `Core/Compat.lua`, `Core/Config.lua`, `Core/Restrictions.lua`

| Today | Becomes | Called by |
|---|---|---|
| `Player.Name`, `Player.Surname`, `Player.Realm` | `(Client.Name())`, `(Client.Surname())`, `(Client.Realm())` | `Config`, `Diagnostics`, `Compat` |
| `Player.Guild` | `(Client.Guild())` | `UI/ProfileView.lua` |
| `Player.CharKey` | `Config:MyCharKey()` | `Diagnostics` |
| `Config:RegisterCharacter` once at `PLAYER_LOGIN` | the same function when the key is ready, and again when it changes ([below](#the-saved-data)) | `Core/Init.lua` |
| `InCombat`, `state.combat` | `Client.Restricted("combat")` | Conditions, Player, Boost, Backfill |
| `ChatLockdown`, the 1 second poll | `Client.Restricted("chat")`, no poll of ours | nobody until M4 |
| the events of combat behind `RESTRICTIONS_CHANGED` | a `Client.Listen` that emits it | Conditions, Boost |

Differences:
- **On WoW Forever there is no key at `PLAYER_LOGIN`:** the library says `nil, "wait"` until `PLAYER_ENTERING_WORLD`, because only then is a missing realm really missing. Today we take the key at `PLAYER_LOGIN`.
- The library's own key on Forever is `Name Surname-`, ours is `Name-Surname-Forever`. With a realm the two are equal.
- `Restricted` answers `nil` when the client does not say. For combat and chat that means "wait", so callers test `~= false`.
- The library looks every second only while something it knows is restricted. A boss fight or a restricted map known only to us does not make it look.
- *Client* starts one or two short timers at each `PLAYER_ENTERING_WORLD`, also when nobody listens. Two cases of `Tests/test_mock.lua` count timers and fail as soon as it is embedded (tried; the other four modules change no test).

**Stays:** our key and its builder `Config.CharKey` ([ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)); `Player.NO_REALM`, `Player.RealmName`, GUID, class, level and the rest; `InEncounter`, `RestrictedMap`, `IsTrial`, `instanceType`: the library does not have them.

### *Report* → the first half of `Core/Diagnostics.lua`

| Today | Becomes | Called by |
|---|---|---|
| `Diag.CleanError(text)` | `ns.Report:Clean(text)` | `Core/Export.lua` |
| `Diag.Record(text)` | `ns.Report:Error(text, stack)` | `Core/Log.lua` |
| `Diag.Redact`, `replaceWord` | the option `names`, a function that returns **a list** | inside the file |
| `Diag.Collect`, `Diag.Report`, `errorLines` | `ns.Report:Text()`; `addon:AddDebugSection` calls `Report:Add` | `Core/Commands.lua` through `Show` |
| `Diag.Errors`, `Diag.ClearErrors` | `Report:Errors()`, the list, and `Report:Count()`, two numbers; a new report for each test | tests only |

Differences the reader of a report sees:
- the message after a path stays (defect 4 below);
- names become `<name 1>`, `<name 2>`, the same number for the same name, instead of `<name>` and `<realm>`; they are found in any capitals, and a capitalised word beside a name is hidden too;
- repeated errors are counted wherever they are in the list, and are shown up to 1000 characters and not 300; paths keep `Interface/AddOns/`.

To take care of (tried again with `v0.6.0`):
- "Forever" is no one's name: the option `keep = { "Forever" }` says so, and "WoW Forever" stays readable;
- the header is the library's: `AzerothPrestige <version>` and one `client` line. The `addon:`, `client:` and `locale:` lines that `.github/ISSUE_TEMPLATE/` asks for go in our section "Client", or the templates change with them;
- no stack is passed to `Report:Error`: today's report has none, and adding it is not the port;
- a function that returns names one by one and not in a list hides **everything** (`<withheld>`, tried);
- a `#` and four digits after a word is taken for a BattleTag: `quest#55012` becomes `<battletag>` and `rc:12345#6789abcd` becomes `rc:<battletag>abcd` (tried). The second is the context key of a craft.

**Stays:** `Core/Log.lua` (levels, areas, ring); `Diag.Install`, `Show`, `ShowText` and the copy box; `knownNames`, which knows our ledger; a section "Client" with locale, realm type and switches, which the library's header does not have.

## The saved data

**Where the character's key is saved:** `AzerothPrestigeCharDB.charKey`; the keys of `AzerothPrestigeDB.myChars` and their `renamedTo`; inside the hash of every event id of the ledger. **No guild key is saved anywhere.** When M5 needs one, it uses `Client.GuildKey()` from the start.

| | Our key | `Client.PlayerKey()` |
|---|---|---|
| with a realm | `Name-Realm` | `Name-Realm`, the same |
| Forever | `Name-Surname-Forever` | `Name Surname-` |
| Forever, no surname | `Name-Forever` | `Name-` |
| not known yet | a wrong key, or none | `nil, "wait"` |

### Why *Client* waits for the corrections

Tried on 2026-12-31: `Player.Name`, `Realm` and `Surname` answered by *Client* at the moment of today, `PLAYER_LOGIN`, without L.3b. A character of WoW Forever that is `Testchar-Ashgrove-Forever` is saved as **`Testchar-Forever`**, at the first login and at each one after it: a second character, with events under another key. The reason is a rule of the library: before `PLAYER_ENTERING_WORLD` it says `"wait"` for the realm and so for the surname. With a realm the key does not change.

So the key must be taken later, which is what L.3b does, with L.3 before it so that the saved key serves in the meantime. Both change how the identity is saved. The owner chose on 2026-12-31 to leave them, and with them L.5 and L.6, to the round of corrections. The port leaves the code of the identity exactly as it is.

**What no step may change.** Players have data of `v0.1.0` and `v0.3.0`, and will have data of `v0.4.0`. The names of the saved variables, the migrations that exist, the character keys and the one-time event keys (`oneTime`) go on working as they are. No step deletes or resets a player's data: that is only the owner's decision.

**Proposal: the saved keys stay as they are** ([ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)). They are neither rebuilt nor normalised. *Client* only says who is playing now, the form stays ours, the adoption brings no new schema, no data is moved. We found no reason stronger than the risk to do otherwise.

1. When `Client.PlayerKey()` answers, `Config.CharKey` builds our key from `Client.Name`, `Realm` and `Surname`, and the character is registered: at `PLAYER_LOGIN` if it is ready, else when `Client.Listen` says `"player"`.
2. Until then the key saved by the last session serves the events (`AzerothPrestigeCharDB.charKey`, which L.3 makes survive the load).
3. A character with neither has no key for the moment between the two events, and its events are refused, as today. Whoever moves a baseline must first see a key: `checkReputation` in `Trackers/Adventurer.lua` moves it **before** it records, and the gain would be lost.
4. **A poorer key never replaces a better saved one.** The library may first say `Name-` and correct itself a second later (tried). If the client gives neither realm nor surname, and the saved key has the same first name and one of them, the saved key stays in use, unless both GUIDs can be read and differ.
5. If the key changes during the session, the character is registered again: the wrong entry gets `renamedTo`, by GUID or by the saved key, and the right one loses its own.
6. A wrong key already saved stays in `myChars`, marked `renamedTo`. The ids of the events already in the ledger are not rewritten: they are only compared inside the same ledger, and one-time rewards are protected by `oneTime`, which has no key in it.

**Why not the library's key.** Every Forever character would get a second entry in `myChars`; every new event id would change form in the middle of the ledger; the owner approved today's form ([D-50](../specs/SPEC-00-vision-scope.md)); and M4 sends the key to other players, so two forms would meet.

**Why not `Client.Find`.** It returns the older key only where data has it, so a new installation would get the other form. It looks in one table, and cannot recognise a wrong key (`Name-Forever`, `Unknown-Forever`) or search by GUID, which is what heals them.

**Going back to the version before** works: same schema, same key. For L.3 and L.3b that version is `v0.3.0`. That version drops `charKey` at the load on Forever and writes it again at login, as it does today.

**Known limit, unchanged:** a surname with a space or a hyphen gives no key, so no points. Nobody has seen one; the [checklist](../checklists/L.md) asks what the client gives.

### The tests that prove it

All in L.3b unless said, on our own code; L.5 must pass them again, unchanged, on the library's. "Same" means the same points, peaks, number of events and event ids.

1. Each old fixture (`char_schema_0`, `char_schema_1`, `char_schema_2_q31`, `account_schema_0`) loads and gives the same before and after the change.
2. Forever, saved by `v0.3.0`: after the login one entry in `myChars`, no `renamedTo`, the same.
3. `/reload`, and an event recorded between `PLAYER_LOGIN` and `PLAYER_ENTERING_WORLD`: it has the saved key, and the same event told twice counts once.
4. Name, realm and surname that come late, one by one and together: at the first look, one second later, after a fight. One entry without `renamedTo` in the end.
5. A character saved as `Name-Forever`, `Name-Realm-Forever` or `Unknown-Forever`: healed, counted once, the same.
6. Good key, wrong key, good key again: the good entry is not marked as renamed (L.3).
7. Reputation gained while offline, with no saved key: it is recorded once when the key comes.
8. A real rename, with and without a GUID: the old entry points to the new one.
9. Two characters of the account with the same first name and different surnames: two entries, no shared points.
10. The files written by the new version, loaded by the code of the version before (`v0.3.0` for L.3b, `v0.4.0` for L.5; a copy of its `Config.lua` rules as a fixture): the same.
11. Read-only data (a newer schema): nothing is written.
12. A client that never gives a key: no error, no entry, no lost baseline.
13. Saved `Name-Surname-Forever`, and a client that says only the first name for the whole session: the saved key is used, no `Name-Forever` is written.
14. A list of realm names with spaces, hyphens, apostrophes and accents: the key is the one today's code builds, letter by letter.
15. The `oneTime` keys of the fixtures are the same before and after, and a one-time activity already used gives nothing.

## The defects

Each one was reproduced on 2026-12-27 with a small local test that is not in the repository. Numbers 2 and 3 were already known from the code review ([#69](https://github.com/Finland6738/azeroth-prestige/issues/69), [#93](https://github.com/Finland6738/azeroth-prestige/issues/93)); 1 and 4 have no issue.

| # | Defect | What the test showed | Corrected in |
|---|---|---|---|
| 1 | **A realm that comes late gives a wrong key for the whole session.** `RegisterCharacter` runs once, at `PLAYER_LOGIN`, and keeps its answer | With the realm missing at login: `Testchar-Forever`, and still so after the client says `Testchar-TestRealm`. A name not loaded yet gives `Unknown-TestRealm`. The next login heals the character by its GUID; the wrong entry stays for ever and the events of that session have ids of the wrong key. No points are lost | L.3b |
| 2 | ([#69](https://github.com/Finland6738/azeroth-prestige/issues/69)) **On WoW Forever the saved key is thrown away at every load.** The rule of `char.charKey` allows one hyphen, `Name-Surname-Forever` has two | `char.charKey: reset (bad format)` after every `/reload`; so the saved key never serves as a reserve, and a rename without a GUID is not recognised. No points are lost | L.3 |
| 3 | ([#93](https://github.com/Finland6738/azeroth-prestige/issues/93)) **After a wrong key, or a rename and back, the right character stays marked as renamed.** `renamedTo` is taken off only when the GUID changes | Good, wrong, good: `Testchar-TestRealm → Testchar-Forever` and `Testchar-Forever → Testchar-TestRealm`, each renamed to the other. Harmless today; M4 would publish it | L.3 |
| 4 | **When an error text is cleaned, a path swallows the message after it.** | `cannot open D:\Games\file.lua because it is locked` becomes `cannot open <path>`; and a folder with an apostrophe stays half visible: `D:/Games/Jane O'Neil/x.lua` leaves `'Neil/x.lua`. The library keeps the message and hides the whole path. After `WTF/Account/<account>` with nothing behind it both lose the words that follow: accepted, since the words could be the account's name | L.7 |

## The open issues on the same files

The issues of the code review ([index](https://github.com/Finland6738/azeroth-prestige/issues/179)) that touch the files above. None is corrected by this plan's pull request.

**The move, or a step of it, corrects them**

| Issue | Where |
|---|---|
| [#67](https://github.com/Finland6738/azeroth-prestige/issues/67), first half: `Compat.IsSecret` compares before asking | L.4 deletes that function; `Safe.IsSecret` asks `type()` and the client first, and compares under `pcall`. In the game this half did no harm: a secret compared with `nil` did not raise ([library ADR 0006](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0006-safe-calls-with-a-state.md)) |
| [#69](https://github.com/Finland6738/azeroth-prestige/issues/69): the saved key is reset at every load | L.3 |
| [#93](https://github.com/Finland6738/azeroth-prestige/issues/93): a stale `renamedTo` | L.3 |

**Corrected in Prestige, before the move**

| Issue | Why before |
|---|---|
| [#67](https://github.com/Finland6738/azeroth-prestige/issues/67), second half: event handlers compare a unit with a text, outside `pcall` | **No module corrects it, and in the game a secret text compared with a text did raise.** Four places: `Tracker:Dispatch` in `Trackers/Base.lua`, and `UNIT_AURA`, `UNIT_QUEST_LOG_CHANGED` and `UNIT_LEVEL` in `Domain/Boost.lua` (the issue names the first two; the last one searches inside the text, which raises too). L.3c corrects them with `Safe.IsSecret` (it ran after L.4). Whether these events ever bring a secret is not known |

**Corrected in Prestige, after the step that changes the same lines**

| Issue | After | Note |
|---|---|---|
| [#70](https://github.com/Finland6738/azeroth-prestige/issues/70): a recreated character inherits the old ledger | L.3b | Done on 2027-01-02, before S.5 (D-65). It waited for the owner's decision and did not block the plan. L.3b left the saved GUID and the ledger exactly as today, so that every answer stays possible |
| [#96](https://github.com/Finland6738/azeroth-prestige/issues/96): every `UPDATE_FACTION` reads all the factions | L.2 | the limit it asks for is `ns.Timers:Within`; L.3b touches the same function. If it cannot wait for M4, it is corrected after L.3b with the timers of today |
| [#78](https://github.com/Finland6738/azeroth-prestige/issues/78): every craft reads the whole profession window | L.2 | same timers in Artisan and Backfill |
| [#121](https://github.com/Finland6738/azeroth-prestige/issues/121): a group member whose level comes late | L.2 | it needs a new timer: written once, in the new form |
| [#125](https://github.com/Finland6738/azeroth-prestige/issues/125): a ticker that always fails | L.2 | **the library does not correct it**: a repetition that raises goes on, and `onError` reaches our log each time. Asked to the library (11 in the list below) |
| [#126](https://github.com/Finland6738/azeroth-prestige/issues/126): the chat fallback of the report | L.7 | `ShowText` stays ours |

**Nothing to do with the move**: they can be corrected at any time, in a pull request of their own and not while a step has the same file open.

- `Compat`: [#77](https://github.com/Finland6738/azeroth-prestige/issues/77), [#87](https://github.com/Finland6738/azeroth-prestige/issues/87), [#95](https://github.com/Finland6738/azeroth-prestige/issues/95), [#101](https://github.com/Finland6738/azeroth-prestige/issues/101), [#120](https://github.com/Finland6738/azeroth-prestige/issues/120), [#122](https://github.com/Finland6738/azeroth-prestige/issues/122), [#124](https://github.com/Finland6738/azeroth-prestige/issues/124). They are in what knows the game, which stays.
- `Config`: [#92](https://github.com/Finland6738/azeroth-prestige/issues/92) and [#99](https://github.com/Finland6738/azeroth-prestige/issues/99) (corrected on 2027-01-01, with [#76](https://github.com/Finland6738/azeroth-prestige/issues/76), [#84](https://github.com/Finland6738/azeroth-prestige/issues/84) and [#97](https://github.com/Finland6738/azeroth-prestige/issues/97) of the ledger; [#98](https://github.com/Finland6738/azeroth-prestige/issues/98) is documented as accepted in [SPEC-04 §10.8](../specs/SPEC-04-data-model.md)), [#117](https://github.com/Finland6738/azeroth-prestige/issues/117), [#118](https://github.com/Finland6738/azeroth-prestige/issues/118). No step touches migrations, the validation of events or the read-only warnings. [#118](https://github.com/Finland6738/azeroth-prestige/issues/118) would announce a migration: the adoption makes none.
- `Restrictions`: [#75](https://github.com/Finland6738/azeroth-prestige/issues/75). Its fix listens to `RESTRICTIONS_CHANGED`, which L.6 keeps as it is.
- `EventBus`, `Diagnostics`: [#139](https://github.com/Finland6738/azeroth-prestige/issues/139), [#166](https://github.com/Finland6738/azeroth-prestige/issues/166), [#167](https://github.com/Finland6738/azeroth-prestige/issues/167) are new features. They use the bus or the copy box, whose names stay; the adoption adds no feature.

[#178](https://github.com/Finland6738/azeroth-prestige/issues/178) lists what only the game can say. Its first check has an answer from the library's trial on Forever (above); So has the one about the character's file: seen on Forever on 2026-12-27, each character has a folder of its own, named first name, hyphen, surname ([library checklist M2](https://github.com/Finland6738/azeroth-lib/blob/main/docs/checklists/M2.md), line 3.3), so two characters with the same first name do not share their data. What a character deleted and made again with the same full name finds is still not known. The letters of a surname are among the optional checks of the [checklist](../checklists/L.md).

## The release gate

In the game, the newest copy of a module embedded by any addon serves all of them. The gate was written because the names of *Safe*, *Client* and *Report* were not fixed yet. They are since `v0.5.0`, so that reason is gone. The gate stays for another one: *Safe* and *Report* have never been in a released addon, and one in-game check at the end covers them together. L.1 and L.2 alone may be released.

So L.4 wrote in [RELEASING](../RELEASING.md) that nothing is released until L.8, which removed the line. Every step embedded `v0.6.0`, the newest tag of the library on 2026-12-31; since 2027-01-01 it was [`v0.7.0`](#after-the-steps-the-library-at-v070), then [`v0.7.1`](#the-library-at-v071) and [`v1.0.0`](#the-library-at-v100).

## After the steps: the library at `v0.7.0`

Taken on 2027-01-01 (the owner's decision). Only *Client* changed since `v0.6.0`; the other seven modules are the same files. What Prestige asks of it (`Name`, `Surname`, `Realm`, `Guild`, `Names`, `PlayerKey`, `Restricted`, `Listen`) answers as before. `IsPlayer` now also says `true` for the player's own `Name-Surname-Forever`: nothing of ours calls it (`Unit.IsPlayer` is our own question about a unit).

The version brings `Client.SavedName` and `Client.ShownName`, the owner's rule for names on all the addons, which Prestige already follows (D-55). **Our own code stays**, because not every name would be the same. Tried on the mock client, and kept as a test in `Tests/test_config.lua`:

| | Prestige | The library |
|---|---|---|
| WoW Forever, name and surname, accents and apostrophes too | `Name-Surname-Forever`, shown `Name Surname` | the same |
| No surname; a client with realms | `Name-Forever`; `Name-Realm` | the same |
| A surname with a space or a hyphen, or a key over 64 bytes | no key, no points ([known limit](#the-saved-data)) | a key, which an older version would refuse |
| WoW Forever with a realm (never seen) | `Name-Realm` | `nil`, "wait": no key, so no points |
| On the screen, on a client with realms | the name alone | `Name-Realm` |
| On the screen, another player whose surname the client does not give | the first name | `nil` |

`SavedName` also knows nothing of point 4 of [ADR 0021](../adr/0021-the-character-key-keeps-its-form-and-waits-for-the-client.md) (a poorer key never replaces a better saved one), so our function would stay around it. To look at again when surnames with a space or a hyphen are decided.

## The library at `v0.7.1`

Taken on 2027-01-01: every release of the library goes into the addons that embed it (the owner's rule, the same day). Only *Comm* changed since `v0.7.0`: `Register` answers `false, "refused"` and the client's code when the client refuses the prefix, as Prestige had asked (line 15 of the table of M4.1, at the end of this page).

**Our own protection is gone**, with `Compat.Chat.HasPrefix`, which only it used: `Net:Start` registered, asked the client whether the prefix was there, and took it back at a no. It did the same as the library for every refusal the client is known to give (`2`, `3`, `false`). One case is lost: an unknown code, a hidden answer or none at all, with a prefix that is not there, now counts as registered. Then no message arrives, and `/azp debug` shows *Network* on. The codes on WoW Forever are still to be seen in the game (V4).

## The library at `v1.0.0`

Taken on 2027-01-01. The eight modules are the files of `v0.7.1`, byte for byte (compared between the two tags): nothing changes in Prestige but the number. The library checked them in the game that day with one client and one character; not checked there: a second client, groups, encounters, the chat lockdown and a refused prefix. Inside Prestige nothing was tried ([D-56](../specs/SPEC-00-vision-scope.md)).

## What the corrections add to the checklist

Taken out of the [checklist](../checklists/L.md) by L.8, because the port does not change it. The step named puts it back:

- **L.3b**, lines 2, 3, 4 and 10: L.3b wrote itself beside them in the checklist, with the optional check on the surname.
- **L.5**, the same four lines: L.5 wrote itself beside them (line 3 for the guild, line 4 for an event got just before a `/reload` or a logout). **L.6**, line 5: the celebration waits for the end of the fight; it stays in the checklist for the port: run it again.

## The steps

The port: L.1, L.2, L.4, L.7, L.8. The round of corrections after it, before M4.1: L.3, L.3b, L.3c, L.5, L.6. The sections are in the order of their numbers.

### L.1 — Embedding and *Bus*
- Branch: `step/l-1-bus`
- Model: Sonnet · medium
- Depends on: nothing (D-54)
- Spec: SPEC-01 §9.7.4, §9.8, §9.11; ADR 0020; the table of *Bus* above
- Scope: `.pkgmeta` (external `AzerothPrestige/Libs/AzerothLib`, tag `v0.6.0`), `embeds.xml` (only *Bus*, after Ace3), `tools/fetch_libs.py`, `tools/check_package.py` and `tools/check_addon.py` if they list the libraries; `Core/EventBus.lua` keeps the event list and makes the bus; `Tests/lib/harness.lua` (unknown events).
- Done when:
  - [x] `Core/EventBus.lua` holds no delivery code; a listener that raises reaches `Log.Error` once and stops no other; an unknown event still fails a test.
  - [x] The package check finds the module and the library's `LICENSE`.
- *Done:* the library at `v0.6.0`, only *Bus* loaded; `ns.Bus` is the library's bus and `ListenerCount` is now `Count` (tests only). No addon code calls `Off` or removes a listener during a delivery, so the two differences change nothing. The harness also reads a counter of ours, for an unknown name pushed out by ten later errors. `check_package.py` asks for the `LICENSE` in a built zip; no zip was built. Targeted tests only; nothing tried in the game.
- Tests: `test_bus.lua` keeps only what is ours (the event list, the wiring to the log, the debug section); the whole suite.
- The player sees: nothing.
- Docs: `docs/third-party.md` (the library, MIT), CLAUDE.md (shared code comes from the library, no longer from the other addon), SPEC-01, ADR 0020 (status), CHANGELOG.
- Real client: checklist 1.

### L.2 — *Timers* and `AfterCombat`
- Branch: `step/l-2-timers`
- Model: Sonnet · high
- Depends on: L.1
- Spec: SPEC-01 §9.7.6-§9.7.7, §17; the table of *Timers* above
- Scope: delete `Core/Scheduler.lua`, `Compat.Timer` and `Restrictions.OutOfCombat`; make `ns.Timers`; change every caller; no key in `seek` of Pathfinder, the snackbar as its own key.
- Done when:
  - [x] No `Scheduler` is left in the addon; no timer of the client is used outside the library.
  - [x] Two areas discovered within 2 seconds both give their points; two snackbars do not stop each other.
- *Done:* `Core/Timers.lua` makes `ns.Timers` (`quietErrors`, `onError` to `Log.Error`, no `maxFailures`); `Core/Scheduler.lua`, `Compat.Timer` and `Restrictions.OutOfCombat` are deleted, and the `C_Timer` rows of `Compat.API` stay. Only the search of a discovered area takes no key, and each snackbar is its own; the two tests were red with a shared key. The one computed delay that reaches a timer is the boost's end of window, always more than half a second (no caller gives a snackbar a duration). The tests of the scenes run the mock client in frames of 0.02 s. No test file has long scenarios. Targeted tests only; nothing tried in the game.
- Tests: those two cases, written first and red with a shared key; the tests that ask `Scheduler.Has` and `Count` ask `Waiting` and `DebugLines`; `Fx` and drag advance in steps of 0.02 s. Long tests (`Compat.lua` changes).
- The player sees: nothing; celebrations and window drag as smooth as before.
- Docs: SPEC-01 (§9.7.6 and the places that name the scheduler), CHANGELOG.
- Real client: checklist 5, 6, 7.

### L.3 — Fix: the saved identity survives the load
- Branch: `fix/saved-charkey-forever`
- Model: Sonnet · medium
- Depends on: nothing; before M4.1
- Spec: SPEC-04 §10.1-§10.2; defects 2 and 3 (closes issues 69 and 93)
- Scope: `Core/Config.lua`: the rule of `char.charKey` also accepts `Name-Surname-Forever` (three parts, none empty); `RegisterCharacter` takes `renamedTo` off the entry of the current key whenever it has one.
- Done when:
  - [x] After a `/reload` on Forever there is no "bad format" and the key is there before the login.
  - [x] Data already damaged by defect 3 is right after one login.
- *Done:* the rule of `char.charKey` takes a list of patterns and accepts the two forms `Config.CharKey` builds: the third part of the long one must be `Forever`. `RegisterCharacter` takes `renamedTo` off the entry of the current key every time. Tests 6 and 8 and the refused forms are in `Tests/test_config.lua`; the seven new cases failed on the old code. No schema change, no migration, no saved key rewritten. Both boxes are ticked on the offline tests: the [checklist](../checklists/L.md) got lines 2 and 10 back and **is not run**, so nothing was tried in the game.
- Tests: tests 6 and 8 of the list, for Forever too; three hyphens, an empty part and 65 characters are still refused.
- The player sees: nothing.
- Docs: SPEC-04 (what the field accepts), CHANGELOG.
- Real client: checklist 2.

### L.3b — Fix: the key waits for the client
- Branch: `fix/late-character-key`
- Model: Opus · high
- Depends on: L.3; before M4.1
- Spec: ADR 0021; SPEC-02 §6.1; SPEC-04 §10.1-§10.2; SPEC-01 §9.7 (life cycle, point 2), §9.7.8; [the saved data](#the-saved-data); defect 1
- Scope: the rules of the saved data with our own code: a missing realm or surname counts only from `PLAYER_ENTERING_WORLD`, a name not loaded yet is no name; `Core/Config.lua` (`MyCharKey`, `RegisterCharacter`), `Core/Init.lua` (register when ready, again if the key changes), the `Player` functions of `Core/Compat.lua`, `Trackers/Adventurer.lua` (no baseline is moved without a key; the same check on the other trackers that keep one). One function tells whether the key is ready, so that L.5 changes only that one.
- Done when:
  - [x] The fifteen tests above pass, and tests 4, 7 and 13 were red on the old code.
  - [x] No schema change and no migration; [#70](https://github.com/Finland6738/azeroth-prestige/issues/70) is neither solved nor made harder.
- *Done:* `Compat.Player.Identified()` is the one function that tells whether the key is ready; `Config:UpdateCharacter` registers the character then, and again if the key changes. Until then the saved key serves. `tracker:HasKey()` is asked before a baseline moves, in all four trackers, and the import of the past waits too: without a key it marked its sources as done with nothing imported. The fifteen tests are in `Tests/test_identity.lua`, with data written by `v0.3.0` on the mock client and that version's `Config.lua` as fixtures. Two cases of test 6 that L.3 wrote now take the wrong key from data already saved: they expected a poorer key to replace a good one, which point 4 of the ADR forbids. Targeted tests only, no long ones; the [checklist](../checklists/L.md) is **not run**, so nothing was tried in the game.
- Tests: the fifteen; long tests.
- The player sees: nothing.
- Docs: SPEC-01, SPEC-02 §6.1, SPEC-04, ADR 0021 (accepted), CHANGELOG.
- Real client: checklist 2, 3, 4, 10.

### L.3c — Fix: a secret unit in an event raises nothing
- Branch: `fix/secret-event-units`
- Model: Sonnet · medium
- Depends on: nothing; before M4.1
- Spec: SPEC-01 §9.6; [#67](https://github.com/Finland6738/azeroth-prestige/issues/67), second half
- Scope: `Tracker:Dispatch` in `Trackers/Base.lua`; `UNIT_AURA`, `UNIT_QUEST_LOG_CHANGED` and `UNIT_LEVEL` in `Domain/Boost.lua`: `Safe.IsSecret` is asked before the unit is compared or searched. An event whose unit is secret is left out.
- Done when:
  - [x] No event argument is compared, searched or used as a key in these two files before it is known to be readable.
- Tests: `test_trackers_base.lua` and `test_boost.lua`: each of the four events with a secret unit runs no handler and raises nothing; with a readable unit nothing changes. The mock cannot make `==` raise, so a spy proves the order.
- The player sees: nothing.
- Docs: SPEC-01 if it describes the unit filter, CHANGELOG.
- *Done:* the four places ask `Safe.IsSecret` first; the other event arguments of the two files are not compared, searched or used as a key (`PLAYER_LEVEL_UP`'s level already goes through `Safe.IsSecret` in `playerLevelOf`). The mock cannot make `==` with a text raise, so for `UNIT_AURA` and `UNIT_QUEST_LOG_CHANGED` the tests only show that a unit the client calls secret is left out. Targeted tests only; nothing tried in the game. The step was written before L.4: the call is *Safe*'s, not `Compat`'s.
- Real client: whether these events ever bring a secret unit ([#178](https://github.com/Finland6738/azeroth-prestige/issues/178)); not known.

### L.4 — *Safe* under `Compat`
- Branch: `step/l-4-safe`
- Model: Sonnet · high
- Depends on: L.1
- Spec: SPEC-01 §9.6, §9.7.5; the table of *Safe* above
- Scope: `Core/Compat.lua`, `Restrictions.SafeGet`, the ten files that ask `Compat.IsSecret`, `Tests/mock/90_secrets.lua`; `embeds.xml`.
- Done when:
  - [x] No `issecretvalue`, `canaccessvalue` or `canaccesstable` is left in the addon's own files.
  - [x] For every function of `Compat`: missing, raising, blocked and secret give the same answer as before (`blocked` as `error`).
- *Done:* the table of cases is in `Tests/test_compat.lua`, one row for each function and each client function it calls; its answers were written on the old code, where only the `blocked` cases were red. One answer differs: with a secret `UIParent` (never seen) the old guard handed the secret on, and now the answer is nil. `Chat.Line`, `FrameShown`, `Panel`, the compartment and the settings page had their own `pcall`: they go through `Safe.Call` too, so a refused call counts there as well, except in `Chat.Line`: `AddMessage` is not protected, the line is already in the chat, and `print` would show it twice. A full reading of 50 000 completed quests takes about 0.145 s on the mock and took 0.108 before. Targeted tests only; nothing tried in the game.
- Tests: that table of cases, run on the old code first; `test_compat.lua`, `test_restrictions.lua`; long tests.
- The player sees: nothing.
- Docs: SPEC-01, RELEASING (the gate), CHANGELOG.
- Real client: checklist 3, 8.

### L.5 — *Client*: who the player is
- Branch: `step/l-5-identity`
- Model: Opus · high
- Depends on: L.3b, L.4
- Spec: ADR 0021; SPEC-02 §6.1; SPEC-04 §10.1-§10.2; SPEC-01 §9.7 (life cycle, point 2), §9.7.8; [the saved data](#the-saved-data)
- Scope: the answers come from `Client` and not from our own reading: `Core/Init.lua` (listen for `"player"`), the `Player` functions of `Core/Compat.lua`, `Core/Diagnostics.lua` (where it asks the key), `UI/ProfileView.lua` (guild); `Tests/test_mock.lua` (the library's timers).
- Done when:
  - [x] The fifteen tests pass without being changed.
  - [x] No schema change and no migration; our own reading of name, surname and realm is deleted.
- *Done:* `Compat.Player.Name`, `Realm`, `Surname` and `Identified` (`Client.PlayerKey()` is not `nil`) are one line each on *Client*: they stay because the fifteen tests ask them. `Player.CharKey`, `RealmName`, `Guild` and `EnteredWorld` are deleted, the Profile page asks `Client.Guild()`, and the report hides `Client.Names()`, so also the guild. `Client.Listen` replaces the look at the login, the one at the end of a fight and the one every 5 seconds. **Two looks stay ours**: at each loading screen, and one second later on a client without realms, because the library does not promise to tell a surname that comes after a key made of the name alone. `Tests/test_identity.lua` is unchanged, all 37 cases. Three answers differ: a realm or surname that is secret or raises now means "not known yet" and the saved key serves, where a poorer key was made; a call the client announces as refused counts; name and surname given in one text make a key. The old report code that L.7 left unused in `Core/Diagnostics.lua` was the last caller of the deleted functions and is gone. Test 10 has no `v0.4.0` to load: that version does not exist, and `Core/Config.lua` changes only in a comment. Targeted tests only, no long ones; the [checklist](../checklists/L.md) is **not run**, so nothing was tried in the game.
- Tests: the fifteen; long tests.
- The player sees: nothing.
- Docs: SPEC-01, CHANGELOG.
- Real client: checklist 2, 3, 4, 10.

### L.6 — *Client*: combat and chat
- Branch: `step/l-6-restrictions`
- Model: Sonnet · medium
- Depends on: L.2, L.5
- Spec: SPEC-01 §9.7.7; the table of *Client* above
- Scope: `Core/Restrictions.lua` keeps encounter, map, trial and instance type; combat and chat come from `Client`; the poll goes.
- Done when:
  - [x] `RESTRICTIONS_CHANGED` comes with the same keys and values, once for each change; no timer of ours runs in combat because of it.
  - [x] An unknown answer counts as restricted.
- *Done:* `Core/Restrictions.lua` listens to `Client` for combat and chat and turns a `nil` into `true`, so no caller changes; the 1 second poll and the two events of combat are gone. The poll read only the chat: the encounter and the restricted map always came from their events, and still do. At each of those events `Client.Listen(fn, true)` is asked again, which makes the library look at once and go on while something is restricted; no timer of ours was kept. Not covered: a lockdown that begins with no event while only the encounter or the map is restricted is seen at the next event (nobody reads it before M4, which should ask `Client.Restricted("chat")` when it sends). On a client that never says whether there is a fight, celebrations and the import of the past now wait for ever (before, they ran), and the boost scans outside instances and counts a helper's buff at once; `AfterCombat`, so the settings page and the minimap list, is not affected. The library asks with a plain `pcall`, so a refused call is not seen for combat and chat. [Issue 75](https://github.com/Finland6738/azeroth-prestige/issues/75) is not solved by this and stays open. Targeted tests only, no long ones; the [checklist](../checklists/L.md) is **not run**, so nothing was tried in the game.
- Tests: `test_restrictions.lua` (start and end of a fight, `/reload` in combat, a client that is late, a client that does not say), `test_celebration_queue.lua`, `test_boost.lua`.
- The player sees: nothing.
- Docs: SPEC-01, CHANGELOG.
- Real client: checklist 5.

### L.7 — *Report*
- Branch: `step/l-7-report`
- Model: Sonnet · high
- Depends on: L.4
- Spec: SPEC-01 §9.7.15, SPEC-10 §20.2; the table of *Report* above; defect 4
- Scope: `Core/Diagnostics.lua` keeps the handler, the names, the "Client" section and the box; `Core/Log.lua`, `Core/Export.lua`, `Core/Init.lua` (`AddDebugSection`).
- Done when:
  - [x] Defect 4 is gone, with both examples of the table as tests.
  - [x] Everything the old report hid is hidden: the old tests pass with the new placeholders. "WoW Forever" stays readable.
  - [x] A context key such as `rc:12345#6789abcd` can be read in the report, or no line of the report holds one.
- *Done:* `Core/Diagnostics.lua` makes `ns.Report` and keeps the names, the "Client" section, the error handler and the box. The cases of what was hidden were written first and passed on the old report. No line of the report holds a ledger key, so none was rewritten. `Forever` is in `keep` and our special case is gone; written right after a name it is numbered like one. The names function gives `nil` (the report is withheld) when the client or the saved data cannot be read. A comparison of the old and new cleaning found no leak in paths of the shapes a computer writes; it found forms the game does not write that the library shows (`Account/<name>` without `WTF`, `home/` or `Users/` inside a relative path, `~` or relative folders before `Interface/AddOns`) and a name glued to the next word by a colour code. They are listed in the pull request. Targeted tests only; nothing tried in the game.
- Tests: `test_diagnostics.lua` rewritten on `Report:Text()`; one test with a surname, a realm, a counterpart of the ledger and a character of the account; a `names` function that raises gives `<withheld>` and no error.
- The player sees: `/azp debug` with numbered names, whole messages after a path, and the errors in a slightly different form.
- Docs: SPEC-01, SPEC-10, the wiki page *Commands* in both languages if it shows a placeholder, CHANGELOG.
- Real client: checklist 8, 9.

### L.8 — Final tag, in-game check, release preparation
- Branch: `step/l-8-close`
- Model: Sonnet · low
- Depends on: L.1, L.2, L.4, L.7
- Scope: the gate leaves RELEASING; the [checklist](../checklists/L.md) is corrected where a step changed; if Q38 is yes, the preparation of `v0.3.1` (changelog, READMEs, dry run). The tag of the release is asked to the owner first.
- Done when:
  - [x] The tests of saved data, identity and points pass, and the whole suite if the owner says yes; the dry run is green and the zip holds the modules and the library's `LICENSE`.
  - [x] The owner has run the checklist, or it is written as not run.
- *Done:* the hold is out of RELEASING; the checklist has only what the port can change, and what belongs to the corrections is [kept above](#what-the-corrections-add-to-the-checklist). The checklist is **not run**, and it says so. The [dry run](https://github.com/Finland6738/azeroth-prestige/actions/runs/53033635896) on `c5413d8` is green and published nothing: one `AzerothPrestige/` folder, 3.6 MB, with the library's modules and its `LICENSE`, without its tests, documents and tools. The full suite was not run (the owner was asked at L.1, no yes). `v0.3.1` waits for the owner's yes: the changelog has its summary under "Unreleased"; on that day one pull request gives the section its number and date (`release_notes.py --promote`) and changes the version in the READMEs and the wiki, so that they never name a version nobody can download.
- Tests: the whole suite.
- Docs: CHANGELOG, RELEASING, `docs/third-party.md`, checklists index, READMEs if released.
- Real client: the checklist.

### L.9 — A repetition that always fails stops
- Branch: `step/l-9-failing-timers`
- Model: Sonnet · high
- Depends on: L.2, the owner's go
- Scope: `ns.Timers` gets `maxFailures = 5`: after five errors in a row a repetition stops, and the error is told once ([#125](https://github.com/Finland6738/azeroth-prestige/issues/125)). Each repetition is looked at one by one for what it leaves behind: **a celebration that stops this way could stay on the screen**, so it must close cleanly.
- Done when:
  - [ ] A repetition that always fails stops after five errors and is told once; one that fails and then works goes on.
  - [ ] A celebration whose repetition stops leaves nothing on the screen, and the next one plays.
  - [ ] `/azp debug` says which repetitions were stopped.
- Tests: `Tests/test_bus.lua` (the timers), the tests of the celebrations.
- Docs: SPEC-01 (it says that `maxFailures` is not set), CHANGELOG.
- Real client: none of its own.

### L.10 — The backfill and *Jobs*
- Branch: `step/l-10-backfill-jobs`
- Model: Opus · high
- Depends on: L.2, the owner's go
- Scope: **first a measure, then the decision.** The points of the first start are already given in slices of 4 ms a frame by our own code. With *Jobs* that time would be shared with the other addons that use the library, so the gain at the login may be small. Without a real gain the step ends by writing the numbers here, and the code stays.
- Done when:
  - [ ] The cost of a frame is measured with both, alone and with other work in *Jobs*, and written here.
  - [ ] If *Jobs* is taken: the points are the same as before, also when the player leaves halfway and comes back, and our own slices are gone.
- Tests: the tests of the backfill, with a case for a logout halfway.
- Docs: the table of the modules above, ADR 0020, SPEC-01 if the code changes, CHANGELOG.
- Real client: none of its own.

## What M4 takes from *Comm*

Settled by M4.1 on 2027-01-01, on the library at `v0.7.0` ([ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md) point 4; the protocol is in [SPEC-06](../specs/SPEC-06-network-protocol.md)).

| From the library, in M4.3 | Ours |
|---|---|
| the prefix, sending and receiving, long messages in pieces and back together | the format of every message (`Network/Codec.lua`, M4.2) |
| the priorities and the pace, through ChatThrottleLib | the queue that waits for the end of the chat lockdown, its lives and keys |
| the result of each message, and no secret value to the handler | who sent it, as our key; the budget of each sender; the allowed channels |
| whether the chat is locked (*Client*) | the hidden channel |

- **AceComm is not embedded.** *Comm* needs the global ChatThrottleLib, one file of Ace3.
- **The library's page *Texts-From-Others*** (CBOR, Deflate and Base64) is not followed: our messages are short, with fixed fields, and a text that is not unpacked cannot grow. The library asked the addons to say so when they had their messages (its ADR 0013): Prestige needs no such module.
- **The queue** is written after the page *Send-Queue*, with one difference: the page lets a message go when the client does not say whether the chat is locked, ours holds it. It is the third addon with these rules, and the library said that then the page becomes a module (its ADR 0012): request 12.

## What Prestige asks of the library

Written on 2026-12-27 and answered by the library in its [ADR 0009](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0009-what-the-addons-need-before-the-names-are-kept.md): **all met in `v0.6.0`, except number 4**, refused (nothing tells an id from a BattleTag; we write our lines another way). Two names are other ones: `Report:List()` is `Report:Errors()`, `Client.Find` is `Client.SavedKey`. The table stays as the reason of each request.

| # | Module | What I must write today | What I would like to write |
|---|---|---|---|
| 1 | *Client* | A key without realm and surname (`Name-`) is given as final, and may be corrected a second later. I cannot tell it from a true one, so I register, then repair | `local key, sure = Client.PlayerKey()`, with `"name only"` as second result when neither a realm nor a surname was found: I would not write it over a better key |
| 2 | *Client* | `if not Client.PlayerKey() then return end; local name, surname, realm = (Client.Name()), (Client.Surname()), (Client.Realm())`: four questions, each with a second result to throw away | `local name, surname, realm = Client.Identity()`, or `nil, "wait"`: the parts of one same answer. Every addon that keeps its own form needs it |
| 3 | *Report* | My `names` function takes "Forever" out of every key by hand, or "WoW Forever" is hidden | `Report:New(name, { names = fn, keep = { "Forever" } })` |
| 4 | *Report* | Texts such as `quest#55012` and `rc:12345#6789…` become `<battletag>`; I must write my lines another way | nothing: a BattleTag begins with a letter and has at most 12 characters before the `#`. For the rest, an option `battletags = false` |
| 5 | *Report* | If `names` returns texts and not a list, everything is `<withheld>` and nothing says why | the same safe answer, and one line in `Text()`: "names: not a list" |
| 6 | *Client* | Two tests of ours change, because at `PLAYER_ENTERING_WORLD` it starts timers with no listener, while its rules say that nothing runs then | no timer without a listener, or the exception written in the rules |
| 7 | *Client* | `Client.Listen(fn)` and then a first question of my own, since `fn` hears only changes | `Client.Listen(fn, true)`: `fn` is told the present state at once |
| 8 | *Safe* | I do not use `Copy`: it stops at 20 000 entries, and `false` does not say whether something was secret or too much | `Safe.Copy(t, max)`, with `"secret"` or `"limit"` as third result |
| 9 | *Report* | To test one kept error I search the whole `Text()` | `Report:List()`: the kept errors, cleaned, with their count |
| 10 | *Bus* (names fixed: only additions) | An unknown event name is among the errors of the listeners, and my test harness must recognise it by its text | a field on the entry, `kind = "unknown"` |
| 11 | *Timers* (names fixed: only additions) | A repetition that always raises goes on for ever and calls `onError` at every beat; to stop it I count the failures myself, and I am not told when it works again ([#125](https://github.com/Finland6738/azeroth-prestige/issues/125)) | `Timers:New(name, { maxFailures = 5 })`: after that many in a row it stops, and `onError` is told once |

Added on 2027-01-01 by M4.1, and number 15 by M4.3, not answered yet. No step waits for them.

| # | Module | What I must write today | What I would like to write |
|---|---|---|---|
| 12 | *Comm*, or a new one | The whole page *Send-Queue*, about 130 lines: hold while the chat is locked, a life and a key for each message, try again after 3, 8 and 11. Azeroth Accord and Finland Dragon Credit Points have the same rules | `Outbox:New(comm, { retry = 5, max = 100, unknown = "hold" })` and `outbox:Send(prefix, text, dist, target, prio, { ttl = 1800, key = "…" })`, with one message at a time **for each priority**, a check of mine (the trial account), and its counters |
| 13 | *Comm* | Nothing: I accept that a whisper to somebody who has just left may print "No player named …" in the chat, and that a name that worked may stop working after a loading screen. Accord solved both in its own transport | whispers that hide that line when the message was ours, and that try the other spellings of the same character; `done("offline")` when none works |
| 14 | *Client* | `SavedName(sender)`, and for a client with realms a line of mine: a sender without a realm is of my realm, but `SavedName` says `"name only"` | `Client.SenderKey(sender)`: the key of who sent an addon message, in the form for files, or `nil` and why |
| 15 | *Comm* | *(done in `v0.7.1`, as `"refused"`)* `Comm:Register` says `true` also when the client refused the prefix, as it has room for a limited number of them: I ask the client myself, then `Unregister` | `Register` gives `false, "client"` when `RegisterAddonMessagePrefix` refuses, but for a prefix already there |

Not asked: a change to `Client.Find`. It does what it says; Prestige has no use for it.

## Questions for the owner

[Q37](../specs/SPEC-11-risks-open-questions.md) is answered again: the port comes before M4 (D-54, 2026-12-31). [Q38](../specs/SPEC-11-risks-open-questions.md) is open (whether a version comes out before the test at the end; proposed: no). The form of the key is not a question: the owner approved it on 2026-11-30 (D-50) and the plan keeps it.
