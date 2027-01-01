# M4 — Network and badges (public beta)

**Goal:** profiles travel between players with the addon, group events are witnessed, and badges appear on tooltips, nameplates, unit frames, chat and the unit menu.

**Exit criterion (in game):** two players with the addon see each other's badge on tooltip and nameplate outside instances, and on the party frames inside a dungeon (A8); a boss kill in a group of five with three users gives each of them two attestations (A1); a trial account tracks locally and sends nothing (A9); `/azp debug` shows the network queue emptying after a boss (lockdown queue).

**Release:** `v0.4.0` after M4.13, the **public beta**.

**Before M4.1:** the [azeroth-lib plan](L-azeroth-lib.md). First its port, which the owner started on 2026-12-31 ([D-54](../specs/SPEC-00-vision-scope.md)); then its corrections L.3, L.3b, L.3c, L.5 and L.6: from here on the character key travels to other players. M4.1 settled how M4.3 fits [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md) point 4: the library's *Comm* carries the messages, the format and the queue are ours.

**The kit of the family's interface** ([plan](K-azeroth-kit.md), [D-59](../specs/SPEC-00-vision-scope.md)) comes before M5. M4.5 to M4.11 do not wait for it: the badges are our own pictures on frames of the game, and the owner brought M4.11 forward ([D-63](../specs/SPEC-00-vision-scope.md)), although its controls and its page will be drawn again with the kit. **M4.12 and M4.13 come after K.9**: the checklist is written on the final interface, and the release comes last.

| Step | Title | Kind | Model | Effort |
|---|---|---|---|---|
| M4.1 | Specification of the protocol | specification, network protocol | Opus | high |
| M4.2 | Codec and envelope | network protocol | Opus | high |
| M4.3 | Comm: transport, throttle, lockdown queue, discovery channel | network protocol | Opus | high |
| M4.4 | ProfileStore: merge, plausibility, eviction | security, data | Opus | high |
| M4.5 | Beacons and profile fetch (`HEL`, `PRQ`, `PRF`) | network protocol | Opus | high |
| M4.6 | Attestations (`ATT`, `ATQ`, `ATA`) and the verified ratio | security | Opus | high |
| M4.7 | Network simulator and long tests | heavy tests | Sonnet | high |
| M4.7b | Correction: data asked only when needed, answers let the short messages go by | network protocol | Opus | high |
| M4.8 | Badges on the tooltip and the unit menu | UI on existing foundations | Sonnet | medium |
| M4.9 | Badges on nameplates, target, focus and group frames | taint-sensitive | Opus | high |
| M4.10 | Badges in chat | secret values, many edge cases | Sonnet | high |
| M4.11 | Privacy and network settings, profile of others | UI | Sonnet | medium |
| M4.12 | M4 in-game checklist | checklist | Sonnet | medium |
| M4.13 | Release preparation `v0.4.0` | release preparation | Sonnet | medium |

### M4.1 — Specification of the protocol
- Branch: `step/m4-1-spec`
- Model: Opus · high
- Depends on: M3. Not M0.9 any more: the probe runs in the one test at the end ([D-56](../specs/SPEC-00-vision-scope.md))
- Spec: SPEC-05, SPEC-06, ADR 0004, 0005; the assumptions on V4, V5 and V14, marked 🔍, each with what changes if the game says otherwise
- Scope: in SPEC-06 (Italian): the exact envelope, field encodings and sizes of `HEL`, `PRQ`, `PRF` (with the ledger digest), `ATT`, `ATQ`, `ATA`; rates and priorities; the discovery channel and its fallback if M0 said no; merge, plausibility and eviction rules made precise; switches `network` and `badges`; Q21 applied as proposed.
- Done when:
  - [x] Every message has a byte layout and a size bound; every merge rule has a test case listed.
- *Done:* SPEC-06 has the layouts (`HEL` 48 bytes, `PRQ` 7, `PRF` 300 for the head and 5 520 at most, `ATT` 211, `ATQ` 144, `ATA` 7), the queue, the rates, 18 merge rules, the checks on what arrives, what leaves the computer, and the assumptions with what changes for each. SPEC-05 has the rules of the witnesses and ten plausibility checks, SPEC-04 the saved form, the eviction and the digest by days ([#128](https://github.com/Finland6738/azeroth-prestige/issues/128)), SPEC-01 §9.19 the modules. The library's *Comm* replaces AceComm, and the text is plain fixed fields, so V14 decides nothing any more. New questions Q39, Q40, Q41. The sizes were counted with a small script that wrote each message at its longest. Documents only; nothing tried in the game.
- Tests: `check_docs.py`.
- Docs: SPEC-05, SPEC-06, ADR update if a decision changes, CHANGELOG.
- Real client: nothing.

### M4.2 — Codec and envelope
- Branch: `step/m4-2-codec`
- Model: Opus · high
- Depends on: M4.1
- Spec: SPEC-06 §12.1.1-§12.1.2, §12.2; SPEC-01 §9.19
- Scope: `Network/Codec.lua`, pure and ours: the envelope with version, type and sequence, the fixed fields of every M4 message, the checks of each field, the checksum of `PRF`, unknown sections and trailing fields skipped. Nothing from Accord's codec (another format), no `C_EncodingUtil`, no LibSerialize or LibDeflate. Splitting long messages is the library's work (M4.3).
- Done when:
  - [x] Roundtrip of every message type; malformed, truncated and oversized input is rejected without errors.
  - [x] Each type at its longest has exactly the size written in SPEC-06; `|` and control characters are refused in every text.
- *Done:* `Codec.Encode`, `Codec.Decode(text, now)` and `Codec.HeadHash`, loaded and called by nobody yet. The sizes are those of SPEC-06. SPEC-06 and SPEC-01 §9.19 made precise: `Decode` takes the time, because three checks need it, and refuses with `TIME`; the name of the field comes with the reason; `PRF` grows only by sections; an event of `E` names a row of `S` that must be there; character keys must have one of our two forms, wherever they are. The expected texts of the tests were written by a separate script from the tables. Nothing tried in the game.
- Tests: `test_codec.lua` (fuzzed inputs).
- Docs: CHANGELOG.
- Real client: nothing.

### M4.3 — Comm: transport, throttle, lockdown queue, discovery channel
- Branch: `step/m4-3-comm`
- Model: Opus · high
- Depends on: M4.2
- Spec: SPEC-06 §12.1, §12.3, §12.6, §12.8; SPEC-01 §3.2, §9.19; ADR 0020
- Scope: embed *Comm* of azeroth-lib and, from Ace3, only `ChatThrottleLib.lua` (no AceComm; correct the comments of `embeds.xml` and `.pkgmeta`). `Network/Comm.lua`: prefix `AZPRES` on `AzerothLib-Comm-1.0`, and our queue, after the library's page *Send-Queue*: `Client.Restricted("chat")` asked at the moment of sending and anything but `false` counts as locked, the lives and keys of SPEC-06 §12.1.3, one message at a time for each priority, trial accounts receive only. If the library has made the queue a module by then, use it and write none. `Network/Router.lua`: the key of the sender in one function, the budgets per sender, the allowed channels, dispatch by type, unknown types and higher versions ignored. `Network/Discovery.lua`: hidden channel, removed from chat frames, adaptive interval; channel and sharding are build constants.
- Done when:
  - [x] Nothing is sent in lockdown, while the client does not say whether there is one, or from a trial account; the queue drains when lockdown ends, also with no event.
  - [x] With the switch `network` off no prefix, channel, event or timer exists.
- *Done:* `ns.Net` (queue and questions), `ns.Router`, `ns.Discovery`, six accessors of `Compat`, the setting `net.channel` (on when installed; its control is M4.11) and the section "Network" of `/azp debug`. The library has no queue module at `v0.7.0`, so the queue is ours. Nothing is sent yet: nobody calls `Net:Send` before M4.5. SPEC-06 made precise: what waits after each result, when the time of a question begins, one change of the interval in five minutes, who can be answered (the 200 senders of the budget were too few for that), a refused prefix. Two signatures of SPEC-01 §9.19 changed: an answer gives its `seq` to `Net:Send`, and answers go to the `done` of `Net:Ask`, not to `Router:On`. Nothing tried in the game.
- Tests: `test_comm.lua`, `test_router.lua`, `test_discovery.lua`.
- Docs: CHANGELOG.
- Real client, for the checklist of M4.12:
  - the channel `AzPrestige1` is joined 10 s after the login, no line of it is ever seen in a chat window, the numbers of the other channels do not move; the same after a `/reload` and after a loading screen;
  - `/azp debug`, section *Network*: `channel: joined`, and the results of the messages are `0`; no `prefix refused`;
  - a message in the channel, in the guild and in a whisper reaches another player, also of the other faction, and the refusals have no `NAME` (the client writes the senders in a form we know);
  - during a boss the queue fills, after it the queue empties; which results come back (3, 8 or 11), and whether the lockdown lasts the whole instance;
  - in a group of the group finder the messages go to `INSTANCE_CHAT`;
  - the channel left by hand, and the setting off and on.

### M4.4 — ProfileStore: merge, plausibility, eviction
- Branch: `step/m4-4-profile-store`
- Model: Opus · high
- Depends on: M4.2
- Spec: SPEC-05 §11.5, SPEC-06 §12.4, SPEC-04 §10.1-§10.3
- Scope: `Domain/ProfileStore.lua`: one line of text for each profile; the merge rules G1 to G18 (G15 is gone), the second-hand ones too; the plausibility checks C1 to C10 and `flagged`, with the G trigger recomputed (A19); the eviction; the new keys of the saved data with a default.
- Done when:
  - [x] Every case listed in SPEC-06 §12.4, SPEC-05 §11.5 and SPEC-04 §10.3 has its test; A6 and A19 pass; 20 000 profiles stay within the memory budget of §17.
- *Done:* `Domain/ProfileStore.lua` and `test_profile_store.lua` (G17 is in `test_router.lua`). 20 200 lines of the greatest length take 10.9 MB of the 15, measured outside the game. The specification was wrong in some places, now corrected: the saved line says how long its head is and keeps two marks; a relay never touches first-hand data (G7); C2 allows 13 steps on the Global, and C4 a fall that a crash explains, because honest players would have been flagged; C4 to C6 need the same `cr` and `rv`; repeatable quests have no fixed total (C9). *Jobs* of azeroth-lib cuts the eviction. Nothing is stored: `network` and `badges` stay off.
- Tests: `test_profile_store.lua`.
- Docs: SPEC-04 if the shape changed, CHANGELOG.
- Real client, for the checklist of M4.12: in a guild, whether the list of its members has those who are offline, and the names with the surname, and the same for the friends (`GetGuildRosterInfo`, `C_FriendList.GetFriendInfoByIndex`). Otherwise the eviction does not know them.

### M4.5 — Beacons and profile fetch
- Branch: `step/m4-5-beacons`
- Model: Opus · high
- Depends on: M4.3, M4.4
- Spec: SPEC-06 §12.2-§12.3, §12.7; SPEC-04 §10.8
- Scope: `Ledger:Digest()` by blocks of days first ([#128](https://github.com/Finland6738/azeroth-prestige/issues/128)). `Network/Sync.lua`: the self-profile builder with `profileVersion`, which publishes only the current key and never an entry with `renamedTo`; `HEL` at login, every 15 min with jitter, at each promotion and in a new group; `PRQ` for the head when another hash is seen and for the whole when a profile is opened, with the rates of §12.2.8; `PRF` in answer.
- Done when:
  - [x] Two mock clients exchange profiles; rate limits hold under a burst of 200 hashes.
  - [x] One new event hashes only its day again, and the digest equals the one computed from scratch.
- *Done:* the digest by days and `Ledger:Summary`, both read in pieces by a job; `Network/Sync.lua`; `Compat.Player.RaceID`; the setting `net.detail` (on when installed, Q39; its control is M4.11); four lines of `/azp debug`. An honest profile passes every check on another mock client: new, imported, of the old ladder, a little above the recount, compacted, with simulated points. The specification was incomplete in some places, now written: the version also rises at the first profile of a session, or a crash would make a player's beacons refused as old; the questions that only the channel causes are slower; a beacon that cannot leave is tried again after seconds; the alts leave only from a character that is public too; simulated points are taken away from what is told. `/azp sim clear` lowered the peaks of a character of the old ladder: it gives back the true ones now. `vr` is 0, "not known yet", until M4.6. Nothing is sent: `network` and `badges` stay off.
- Tests: `test_sync.lua`, `test_ledger.lua` (the digest).
- Docs: CHANGELOG.
- Real client, for the checklist of M4.12:
  - two players of one guild, then two who share only the channel: within a minute from the login each has the other's head (`/azp debug`, *Network*: `beacons`, `questions … answered`; *Profiles*: none `flagged`);
  - a promotion reaches the other player in about a minute at most, and a new member of the group sees us within 10 s;
  - class, race and level are there at the first beacon (`my profile: version …`, not `none (WAIT)` nor a `FIELD`), and the key is the one with the surname: a profile refused with `KEY` at the other player says it is not;
  - the group: whether `GROUP_ROSTER_UPDATE` and the number of members can be read inside an instance;
  - no stutter when the profile is built, on a character with a long history, in a fight too;
  - with "detailed profile" off the other player gets the head alone; the question to a player who just left writes no yellow line in the chat.

### M4.6 — Attestations and the verified ratio
- Branch: `step/m4-6-attestations`
- Model: Opus · high
- Depends on: M4.5
- Spec: SPEC-05 §11.2-§11.4, SPEC-06 §12.2.4-§12.2.6
- Scope: `Domain/Attestation.lua`: `ATT` after group events (sent after lockdown), `witness = true` on the `DEL_*` rules, received witnesses stored in `w`, the `witnessLog` (90 days), `ATQ`/`ATA` verification by whisper, witnesses of the same account dropped, the 20% weight per witness, live events of the rules the server can confirm counted as Corroborated (Q41), `vr` per category and its display in the profile.
- Done when:
  - [x] The cases T1 to T8 of SPEC-05 §11.3 pass: A1 between mock clients, and an alt cannot witness its own account.
- *Done:* `Domain/Attestation.lua`, which knows nothing of the messages: `Sync` gives it three functions. `witness = true` on the eight `DEL_*` rules. A witness changes no points, rank, event id or digest; an honest profile with witnesses passes every check on another mock client, also when the witness comes later and after a compaction. The verified share replaces the 0 in what is told, and the Profile page shows it when `network` is on. The specification was corrected where it was wrong or silent: `witness` and `witnessLog` have no default; an entry of the log is written when its message has left; an event without points takes nothing from the weight of its witness; one player has 5 of the 50 places for who speaks early; the trust in section `E` is the one an event counts with. Also corrected: a summary of the ledger read while an event was being added stayed without its points. The icon beside the percentage waits for M4.11. Nothing is sent: `network` and `badges` stay off.
- Tests: `test_attestation.lua`.
- Docs: wiki *Trust and Verification* (both languages), CHANGELOG.
- Real client, for the checklist of M4.12:
  - a boss killed by two players with the addon in one party: in `/azp debug`, *Network*, both have `confirmations: 1 told` a few seconds after the fight and at least one event confirmed; the same in a raid and in a group of the group finder (the channels `RAID` and `INSTANCE_CHAT`);
  - when the lock of the chat really ends after a boss: if it lasts until the end of the instance, the messages leave then, within 30 minutes;
  - the clocks of two players agree within 120 seconds;
  - the sender of a party or raid message has the surname, as in the guild: otherwise the name in the event is not the key of the profile;
  - after one of the two opens the other's profile: `questions to witnesses` has one asked and one yes, with a third player who was there;
  - the Profile page shows the percentage, and it rises after the kill;
  - no stutter in a raid when many confirmations arrive together.

### M4.7 — Network simulator and long tests
- Branch: `step/m4-7-simulator`
- Model: Sonnet · high
- Depends on: M4.6
- Spec: ADR 0011 point 4, SPEC-01 §17, SPEC-06 §12.3
- Scope: `Tests/sim/` adapted from Accord, or from the kit if it has a simulator by then (ADR 0020 point 4): N complete clients with latency, loss, lockdown and trial accounts; scenarios for convergence, traffic per client against the budget, and A7 (an uninstalled user stays visible); the large scenario under `--long`.
- Done when:
  - [x] 50 clients converge in the normal suite; the long scenario (≥ 1 000 clients) stays within the traffic budget.
- *Done:* `Tests/sim/sim.lua`, adapted from Accord (the kit has no simulator), runs complete clients of the addon; `test_sync_sim.lua` covers convergence, traffic, A7, confirmations, trial accounts and, with `--long`, 1 000 players for 15 simulated minutes (about 8 minutes of work; the file without it takes about 80 s). The 1 000 clients and the hour of play leave out the pages, which a test shows to change nothing on the wire. **Of the budget of SPEC-01 §17 the average holds and the burst does not**: at most 1 message a second is met by far (0.28 by the busiest of 1 000), "at most 5 in a burst" is not (24 in a second). And when many log in together half the questions get no answer, because everybody asks the same player first. Both are choices of design: measured and proposed in SPEC-06 §12.10, not applied. Nothing of the addon changed.
- Tests: `test_sync_sim.lua`, the long scenario.
- Docs: SPEC-06 (measured numbers), SPEC-11 R3, CHANGELOG.
- Real client: nothing.

### M4.7b — Correction: data asked only when needed, answers let the short messages go by
- Branch: `step/m4-7b-spread-questions`
- Model: Opus · high
- Depends on: M4.7
- Spec: [D-61](../specs/SPEC-00-vision-scope.md); SPEC-06 §12.10 (the two open points of M4.7), §12.1.3, §12.2.8, §12.3; SPEC-01 §17
- Scope: the two problems the simulator found, with the owner's rule of 2027-01-01. A beacon of the guild or of the channel starts no question; the head of who is in our group is asked once for each stay of ours; a profile opened as before (`Network/Sync.lua`). SPEC-01 §17 gets the limits that exist in place of "at most 5 in a burst", and long answers no longer stand before the short messages (`Network/Comm.lua`). No change to the form of the messages, to the saved data or to what leaves the computer.
- Done when:
  - [x] No beacon of the guild or of the channel starts a question, and a test says so.
  - [x] 40 players who enter together have nearly every head in a few minutes, as a raid and in an instance, and a test in the normal file fails if their questions concentrate again.
  - [x] The average stays under 1 message a second and the rates of §12.2.8 hold.
  - [x] A beacon, a question, the answer of a witness and a message of another addon leave while long answers are leaving.
- *Done:* the rank of the questions of the channel, their slower pace and the queue of 200 are gone. Of the group the order is random, because all its members hear the same beacons; and who does not answer is asked a second and last time. With both, in an instance (where whispers are slow too) 99.6% of the 1 560 heads of a raid of 40 are there after 90 s, and all after 3 minutes; without either, 63% and 72%. A random wait before asking added nothing and is not kept. An hour of play of 50 players goes from 0.173 to 0.014 messages a second for each. Answers are `BULK`: a beacon that waited 5 s behind them (33 s in an instance) waits 0.3 s (1.6). In the group "the newest head" is the one of when they met: a promotion later changes the badge, and the head only when the profile is opened or they meet again in another stay. Who leaves the group and comes back is not asked again: in a battleground players come and go all the time, and everybody would ask everybody at each entry. The confirmations of M4.6 do not depend on the questions that are gone. Everything is measured in the simulator, nothing in the game.
- Tests: `test_sync_sim.lua` with its long scenario, `test_sync.lua`, `test_comm.lua`, `test_attestation.lua`, `test_router.lua`.
- Docs: SPEC-06 §12.1, §12.1.3, §12.2.8, §12.3, §12.10, SPEC-01 §9.19 and §17, SPEC-11 R3, CHANGELOG.
- Real client: nothing now. For the one test at the end: a raid or a battleground with several players who have the addon, and whether a whisper to who has just left writes a line in the chat.

### M4.8 — Badges on the tooltip and the unit menu
- Branch: `step/m4-8-tooltip-menu`
- Model: Sonnet · medium
- Depends on: M4.5
- Spec: SPEC-08 §14.3-§14.4 (tooltip, menu)
- Scope: `Badges/Tooltip.lua` (`TooltipDataProcessor.AddTooltipPostCall`, the "Prestige:" line and the "what it measures" line), `Badges/UnitMenu.lua` ("Open Prestige profile"), the viewer's badge mode setting. A badge shows what the last beacon said and never asks for data; opening the profile does (D-61).
- Done when:
  - [x] Secret unit names are skipped silently; the viewer's mode is respected.
- The entry *Open Prestige profile* calls `UnitMenu.Page(key)`: it is shown only when that gives a page. Today only the character playing has one (the Profile tab); M4.11 completes the function for the others.
- *Done:* `Badges/Viewer.lua`, `Tooltip.lua`, `UnitMenu.lua`, the key `account.settings.badge.mode` (no schema change), `ProfileStore:Shown`, the accessors `Compat.Tooltip`, `Compat.Menu` and `Compat.Unit.NameParts`. A badge reads the peaks of the last beacon and asks nothing; one's own ranks come from the ledger; a tooltip built again makes no new table, for which `Config:Setting` no longer splits its path at each call. The wiki page *Badges* is new. The tooltip and menu APIs are FrameXML and not in the dump: the mock (`Tests/mock/77`) imitates what we assume. Nothing is sent: `network` and `badges` stay off.
- Tests: `test_badges_tooltip.lua`.
- Docs: wiki *Badges* (both languages), CHANGELOG.
- Real client, for the checklist of M4.12:
  - the two lines appear on the tooltip of another player with the addon (world, group, friend and enemy), once, with the icons, also after the tooltip has been open for a while; nothing on a creature; no Lua error and no "action blocked" in combat, in a dungeon and in a battleground;
  - the unit of the tooltip is given by `GameTooltip:GetUnit`, and `UnitName` (or `UnitFullName`) gives the surname of **another** player, so that the key is the one of their beacon: otherwise nothing shows;
  - the entry is in one's own unit menu and opens the Profile page, and using other entries of that menu (target, focus, whisper, leave group) raises no taint error; which of the menus in `UnitMenu.TAGS` exist;
  - the menu of a chat name gives `name` and `server` in the form we read (with M4.11);
  - with high contrast the icons are the `_hc` ones; in Italian the lines are in Italian.

### M4.9 — Badges on nameplates, target, focus and group frames
- Branch: `step/m4-9-plates-frames`
- Model: Opus · high
- Depends on: M4.8
- Spec: SPEC-08 §14.4 (nameplate, target, party/raid), SPEC-01 §9.6 (taint)
- Scope: `Badges/Nameplates.lua` (forbidden plates skipped, pooled textures), `Badges/GroupFrames.lua` (overlays on `CompactUnitFrame` created and moved only out of combat), target and focus overlays; budget of §17 for 50 plates. No plate or frame asks for data (D-61).
- Done when:
  - [x] No protected frame is touched in combat; A8 passes offline with forbidden plates.
- *Done:* `Badges/Overlay.lua` (the drawing and the rule of the protected frames, in one place), `Nameplates.lua`, `TargetFrames.lua`, `GroupFrames.lua`; seven accessors of `Compat.UI` and `Compat.NamePlates.For`; the keys `badge.show.plates`, `.target`, `.group`, `badge.size`, `.position` and `.opacity` (no schema change; controls in M4.11). Plates keep one overlay each and use it again with the next unit: 50 plates out and in make no frame and no table. The mock (`Tests/mock/78`) has protected frames where any call in combat, and any field written at any time, fails the test even when the addon swallows the error. With two badges the order is Global, emblem, category; on the group frames only one fits. Names and fields of the game's frames are FrameXML, not in the dump: assumptions. The default party with portraits is not a compact frame and has no badge. Nothing is sent: `network` and `badges` stay off.
- Tests: `test_badges_frames.lua` (combat deferral, forbidden plates, pool reuse).
- Docs: wiki *Badges*, SPEC-08 §14.4, SPEC-01 §9.3, §9.7.5, §9.8 and §9.13, ui-style §2 and §6, CHANGELOG.
- Real client, for the checklist of M4.12:
  - a badge above the nameplate of another player with the addon, in a city and in a battleground, in combat too; none on creatures; none left on the next unit when plates come and go quickly; the surname of a plate's unit is readable (the same question as M4.8); whether the client protects the plates (`IsProtected` on one in combat); what one's own plate shows;
  - friendly plates in a dungeon are forbidden: no Lua error (A8). Whether the names of the group are readable there: if they are secret, no badge shows on the group frames either, and the exit criterion of M4 changes;
  - target and focus: the frames exist with these names, and the portrait is in one of the three places tried; the badge is over the portrait and not under it, and does not cover the level or the role. A player targeted in combat gets the badge when the fight ends;
  - compact party and raid frames, in one block and by groups: the names `CompactPartyFrameMember1`, `CompactRaidGroup1Member1`, `CompactRaidFrame1` and the field `unit` exist; the badge does not cover debuffs, the role or the ready check; members who join, leave and move in and out of combat; main tanks and pets;
  - which party frames the game shows by default: the portraits have their badge since M4.10;
  - no "action blocked" and no taint: in combat, click-casting, targeting from the raid frames, a change of the raid's layout in Edit Mode; the cost with 50 plates (§17: under 0.5 ms a frame);
  - 24, 20 and 16 points are readable at the usual UI scales, in high contrast too.

### M4.10 — Badges in chat
- Branch: `step/m4-10-chat`
- Model: Sonnet · high
- Depends on: M4.8
- Spec: SPEC-08 §14.4 (chat), SPEC-01 §3.2 point 3
- Scope: `Badges/Chat.lua`: a message event filter that prefixes the sender with `|T...|t`, turned off when the sender is secret or during chat lockdown; compatible with other filters.
- Done when:
  - [x] No Lua error with secret senders; channels and whispers covered; the filter can be turned off.
- *Done:* `Badges/Chat.lua` (the icon at the start of the message text: before the name only the argument the game makes the link of could change) and `Badges/PartyFrames.lua`, the addition of M4.10: a badge on the default party frames with portraits, which may be the only ones a group of five sees. `Compat.Chat.AddFilter`, the key `badge.show.chat` (no schema change; its control is M4.11). The filter returns every argument, runs under `pcall` and adds nothing when the sender or an argument is secret, the chat is locked or the channel is ours. `Tests/test_diagnostics.lua` did not list the section *Badges* of M4.9: corrected. The chat filters and the party frames are FrameXML: assumptions. Nothing is sent: `network` and `badges` stay off.
- Tests: `test_badges_chat.lua`, `test_badges_frames.lua` (the party with portraits).
- Docs: wiki *Badges*, SPEC-08 §14.4, SPEC-01 §9.3 and §9.13, ui-style §2 and §6, CHANGELOG.
- Real client, for the checklist of M4.12:
  - V12: which of the two ways to add a filter the client has (`/azp debug`, *Chat badges*: 14 of 14, no failure); the icon on say, yell, guild, party, raid, instance, whispers both ways and channels, once in each chat window; on no line of `AzPrestige1`;
  - the form of the sender's name: with the surname (own messages too), so that the key is the one of the beacon; otherwise no badge at all in the chat;
  - on a line with an icon, click the name (whisper, invite, ignore, the menu), copy it and reply with `R`: nothing changed, no Lua error and no "action blocked"; with another chat addon running;
  - in a dungeon, a raid and a battleground: secret senders and the chat lock give no error and no icon; whether the chat is locked there at all;
  - the party with portraits: `PartyFrame.MemberFrame1`…`4` (or `PartyMemberFrame<n>`) and their portrait exist; the badge is over the portrait, covers neither level nor role nor the health bar; members who join, leave and swap in and out of combat; "raid-style party frames" on and off;
  - the 14 points in a chat line at the usual UI scales, in high contrast too: the pips are readable.

### M4.11 — Privacy and network settings, profile of others
- Branch: `step/m4-11-privacy-network`
- Model: Sonnet · medium
- Depends on: M4.10
- Spec: SPEC-08 §14.6 (Rete, Privacy), §14.2 (other players), SPEC-06 §12.7, Q21, Q39, Q40, Q42
- Scope: settings for the realm channel (on by default; its text says who no longer sees the badge; the relays come with M6), the traffic level and detailed profile sharing (on by default), public alts opt-in per character; the control of the viewer's badge mode (`account.settings.badge.mode`, its key and default are of M4.8) and of the badges on the frames of the game and in the chat (`badge.show.plates`, `.target`, `.group`, `.chat`, `badge.size`, `.position`, `.opacity`: keys, defaults and limits are of M4.9 and M4.10, [ui-style §2](../specs/ui-style.md); `.group` covers the compact frames and the party portraits); the category a player shows (`char.settings.featuredCategory`, [SPEC-08 §14.3](../specs/SPEC-08-ui-badges.md), [SPEC-04](../specs/SPEC-04-data-model.md)): the code reads it and no step writes it, so M4.11 adds its rule in `Config.rules` (a category id, absent = the highest) and its control; `UnitMenu.Page(key)` for another player, so that their unit menu gets *Open Prestige profile*; the Profile tab for another player (levels 1-2 always, 3 with their digest); `/azp privacy`; the trial warning.
- Done when:
  - [x] Every privacy switch changes what is sent, proved by the simulator.
- Tests: `test_privacy_settings.lua`.
- Docs: wiki *Privacy and Data* (both languages), *Settings*, CHANGELOG.
- Real client: the settings.
- *Done:* the cards Badge, Network and Privacy in `UI/Settings.lua`, each behind its switch; `account.settings.net.traffic`, the rule of `char.settings.featuredCategory`, `Config:SetPublicAlt` (no schema change); `UI/OtherProfile.lua`, which draws nothing, under the Profile tab with today's widgets; `/azp privacy`; the trial warning; the event `PROFILE_QUESTION_ENDED` and `Sync:Asking`, so that the page can say when there is no answer. *Low* traffic doubles the time between two beacons and asks only for an opened profile, without a change of the protocol ([SPEC-06 §12.2.8](../specs/SPEC-06-network-protocol.md)): in the simulator, 78 → 44 beacons and 20 → 0 questions in an hour. A realm channel switched on again now announces within seconds, not at the next periodic time. Nothing is sent: `network` and `badges` stay off.
- Real client, for the checklist of M4.12:
  - the three sections of the settings, in the window and in the game's Settings, also in high contrast and at the smallest window;
  - *Open Prestige profile* in the menu of another player (unit frame and name in the chat): their page, the answer arriving, the button back to one's own;
  - the menu of a chat name gives `name` and `server` in the form we read;
  - the names of class and race of another player (`C_CreatureInfo`, an assumption) 🔍;
  - on a trial account: the warning, and that nothing leaves.

### M4.12 — M4 in-game checklist
- Branch: `step/m4-12-checklist`
- Model: Sonnet · medium
- Depends on: M4.11
- Scope: `docs/checklists/M4.md`, with the points listed by the steps above under *Real client*: two or more clients, every badge surface in and out of instances, attestations, lockdown queue, trial, traffic seen in `/azp debug`.
- Done when:
  - [ ] The checklist covers the exit criterion and A1, A7, A8, A9.
- Tests: `check_docs.py`.
- Docs: `docs/checklists/README.md`, CHANGELOG.
- Real client: the owner runs it.

### M4.13 — Release preparation `v0.4.0`
- Branch: `step/m4-13-release-prep`
- Model: Sonnet · medium
- Depends on: M4.12
- Scope: as M1.12, for `0.4.0`, with the public beta wording in the READMEs and the wiki; switches `network` and `badges` on.
- Done when:
  - [ ] Dry run green, zip inspected, changelog section `0.4.0`.
- Tests: the test files it touches, `test_features.lua` among them; the whole suite is for `v1.0.0` ([ADR 0007](../adr/0007-git-flow-and-automated-shipping.md) point 11).
- Docs: CHANGELOG, READMEs, wiki *Home*.
- Real client: the zip loads.
