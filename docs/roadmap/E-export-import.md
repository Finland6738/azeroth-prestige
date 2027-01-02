# E — Export and import of the player's data

> **In the plan since 2027-01-02**, decided by the owner ([D-67](../specs/SPEC-00-vision-scope.md)). The owner opened E.1 the same day: the specification is done. Since E.3 a player can export a character, import the text and go back: the switch `backup` is on. The window (E.4) and the confirmation of the others (E.5) are left.

**Goal:** a player can copy the points and the history of a character as JSON, keep the text where they want, and bring it back if the game loses the saved file.

**Exit criterion:** a character that lost its data gets back the same points, peaks, history and id from its own text; a text changed by hand, or of another character, changes nothing; who looks at the profile sees that it holds imported points until other players confirm them.

**Release:** none of its own. The switch `backup` is on since E.3.

**When:** E.1 to E.3 draw no page, so they do not wait for [the kit](K-azeroth-kit.md). E.4 comes after K.8. E.5 needs the messages of M6.

## What the owner decided

| | Decision |
|---|---|
| Form | JSON, to export and, when needed, to import |
| Changes by hand | the text carries a check code, and the import refuses one that does not match |
| Rank | the imported points **count** in the rank; the others see them **marked as imported** |
| The mark | it goes away when other players confirm that they had already seen the same data |
| Encryption | no. A key inside the addon is public like the rest of its code, so it would hide nothing |

**What the check code is worth:** it finds a text that was cut or changed by hand. It does not stop who reads the code and computes it again: against them there are the mark, the checks of [SPEC-05 §11.5](../specs/SPEC-05-ledger-trust.md) and the confirmation of the others. The manual must not promise more.

The behaviour is in [SPEC-04 §10.9](../specs/SPEC-04-data-model.md); what is still a proposal is in [Q51](../specs/SPEC-11-risks-open-questions.md).

## Steps

| # | Step | Kind | Model | Effort |
|---|---|---|---|---|
| E.1 | Specification of the text, the import and the mark | specification, security | Opus | high |
| E.2 | The text, its check code and `/azp export` | data logic | Opus | high |
| E.3 | `/azp import`: preview, restore, merge, and the mark | saved data, security | Opus | high |
| E.4 | Export and import in the window | UI | Sonnet | high |
| E.5 | The confirmation of the other players | network protocol, security | Opus | high |

### E.1 — Specification
- Branch: `step/e-1-spec`
- Model: Opus · high
- Depends on: the owner's word to start
- Scope: make SPEC-04 §10.9 exact: every field of the text, how the check code is counted whatever order the game gives to the keys, every reason of refusal, what a restore and a merge write, the way back, the bit of the mark in `HEL` and `PRF`. Measure on the computer how long the text of a full ledger is, and decide from which size it is compressed. Write the cases of test.
- Done when:
  - [x] E.2 and E.3 can be written without deciding anything else.
  - [x] Each refusal and each case of §10.9 has a test with a name.
- *Done (2027-01-02)*: [SPEC-04 §10.9](../specs/SPEC-04-data-model.md) is exact, with worked examples, the refusals in order, and the tests of E.2 (T1–T20) and E.3 (I1–I24). The text is written and read by our own code, not by the game's JSON functions ([ADR 0024](../adr/0024-the-export-text-is-written-by-our-own-code.md)); the check code is taken on the text; the baselines of the trackers stay out; who notices the loss after months can still restore. A full ledger is 1.15 MB of JSON and 0.28 MB compressed; it is compressed above 30,000 bytes. The rules that join two histories were tried on the real functions of the ledger, outside the repository.
- Tests: none (documents); the measure is written in the specification.
- Docs: SPEC-01 §9.9 (switch `backup`), SPEC-04 §10.9, SPEC-05 §11.1, SPEC-06 §12.2 and §12.7, SPEC-11 Q51; an ADR if the form of the text needs one.
- Real client: nothing.

### E.2 — The text, its check code and `/azp export`
- Branch: `step/e-2-export`
- Model: Opus · high
- Depends on: E.1
- Scope: a pure part that writes the text from the saved data and reads it back, with the check code, and refuses what is not valid (SPEC-04 §10.9.1 to §10.9.5, rows 5 to 13); the game's Deflate and Base64 behind `Compat`; `/azp export` in the copy box that exists, behind the switch `backup`, in slices. `/azp export content`, of the development builds, stays.
- Done when:
  - [x] What is written and read back is equal to what was saved, simulated events left out.
  - [x] A text cut, or with one value changed, is refused, and never raises an error.
  - [x] Nothing that §10.9 leaves out is in the text.
- *Done (2027-01-02)*: `Domain/Backup/Text.lua` (pure: writes, checks and reads the text, one list of fields), `Core/Compat/Encoding.lua`, and the export in `Domain/Backup/Backup.lua`. What goes out is copied in one frame, so the text is of one moment even if an event or a compaction comes while it is made; a fight makes it wait, a closed box ends it, the command given twice makes one text. Corrected in SPEC-04 §10.9: the reading is not under `pcall`, which slices do not allow; the export can also answer `FAILED`; our own data is put right before it is written. The messages of the refusals that only an import gives come with E.3.
- Tests: T1 to T20 of SPEC-04 §10.9.11; commands, compat, features, privacy; `tools/compare_play.py` with no difference.
- Docs: SPEC-01 §9.7, SPEC-04 §10.9, CHANGELOG.
- Real client: the text of a real character can be copied whole, and the game does not stop while it is written.

### E.3 — `/azp import`: preview, restore, merge, and the mark
- Branch: `step/e-3-import`
- Model: Opus · high
- Depends on: E.2
- Scope: the box where the text is pasted; the preview (whose data, of when, points now and after) and the explicit yes; the restore of the whole copy for who lost the data; the merge of the missing recent events for who still has it; the data before the import kept for 7 days, with `/azp import undo`; the mark saved and sent, bit 8 of `fl`. The rules are in SPEC-04 §10.9.5 to §10.9.8. The count of the points that the ledger does not explain moves from `Network/Sync/Profile.lua` to `Plausibility`. The switch `backup` goes on, and the manual says how to use it.
- Done when:
  - [x] A character with no data gets back points, peaks, history and id, and keeps what it earned since.
  - [x] The same text twice adds nothing.
  - [x] The text of another character, or of a deleted one with the same name, is refused.
  - [x] No import lowers points, and the way back gives the data of before, field by field, with what was earned since.
- *Done (2027-01-02)*: `Domain/Backup/Join.lua` (pure) makes one history of two; `Backup.lua` refuses, shows, puts in place and goes back; `Core/AskBox.lua` is the box; `Config:PutHistory` changes the saved table with one assignment, and an error in the recount puts the old one back. The mark goes out as bit 8 and is a sentence on the profile of another player. Corrected in SPEC-04 §10.9, each place says so: with two computers the text is the base only when no points are left without an event; a quest under the two names of its rule counts once; the start is the older of the two; what the two histories reach together in a restore is not celebrated; the text is counted again before it is checked. Declared limit: who lost the data and then changed name or realm cannot put it back.
- Tests: I1 to I24 of SPEC-04 §10.9.11; recreated characters, ledger, config parts, codec, sync, profile store; `tools/compare_play.py` with no difference for who does not import.
- Docs: SPEC-04 §10.1 and §10.9, SPEC-06 §12.2, wiki in both languages, the in-game checklist, READMEs, CHANGELOG.
- Real client: export, log out, move the saved file away with the game closed, log in, import: the same `/azp stats`.

### E.4 — Export and import in the window
- Branch: `step/e-4-window`
- Model: Sonnet · high
- Depends on: E.3, K.8
- Scope: the two buttons in Settings, and the preview and the mark drawn with the kit; the mark on the profile of another player.
- Done when:
  - [ ] Everything the two commands do can be done from the window, in both languages.
- Tests: settings, profile view, locales.
- Docs: SPEC-08 §14.2 and §14.6, wiki in both languages, CHANGELOG.
- Real client: the two buttons, in each theme.

### E.5 — The confirmation of the other players
- Branch: `step/e-5-confirm`
- Model: Opus · high
- Depends on: E.3, M6.3
- Scope: the question "had you already seen this character with at least these points?", asked of players who were heard in this session, and the answer, taken from what they knew **before** the import arrived; the mark goes away with the number of answers of Q51. Before M6.4, so that the apex seats know what to do with a marked profile.
- Done when:
  - [ ] An honest player who was seen before loses the mark; who raised the points in the text does not.
  - [ ] Our own characters, and the same player twice, do not count.
  - [ ] An older client is not disturbed by the new message.
- Tests: codec, router, sync, profile store, the simulator with `--long`.
- Docs: SPEC-05 §11, SPEC-06 §12.2 and §12.7, wiki in both languages, CHANGELOG.
- Real client: with two other players, in the one test at the end.
