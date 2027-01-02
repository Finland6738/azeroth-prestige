# Development roadmap

One file per milestone; each file lists the **development steps** of that milestone. A step is one branch and one pull request, shipped automatically with `tools/ship_step.py` when the local checks are green ([ADR 0007](../adr/0007-git-flow-and-automated-shipping.md)). The short overview is in [ROADMAP.md](../../ROADMAP.md); the behaviour every step implements is in the [specification](../specs/README.md) (Italian).

| Milestone | File | Goal | Steps | Version |
|---|---|---|---|---|
| **M0** | [M0-spike.md](M0-spike.md) | Answer the risky API questions (V1-V21) in the real client with a probe addon | 9 | none (the probe is never distributed) |
| **M1** | [M1-foundations.md](M1-foundations.md) | Addon skeleton, offline tests, Core, Restrictions, Config, Ladder, Scoring, Ruleset, Ledger, Boost: points computed locally | 12 | `v0.1.0` |
| **M2** | [M2-objective-trackers.md](M2-objective-trackers.md) | Delver, Adventurer, Pathfinder, Artisan and the backfill | 10 | `v0.3.0` (with M3, no `v0.2.0`) |
| **M3** | [M3-ui-celebrations.md](M3-ui-celebrations.md) | The ecosystem look, placeholder badges, main window, profile, history, settings, celebrations | 12 | `v0.3.0` (with M2) |
| **M4** | [M4-network-badges.md](M4-network-badges.md) | Codec, transport, beacons, profiles, attestations, simulator; badges on tooltip, nameplates, frames, chat, menu | 13 | `v0.4.0` (public beta) |
| **L** | [L-azeroth-lib.md](L-azeroth-lib.md) | The shared library replaces our own events, timers, guarded calls and report, **before M4** ([D-54](../specs/SPEC-00-vision-scope.md)); then the corrections of the saved identity, with the library's *Client*. L.9 and L.10, what is left to refactor, wait for the owner's go | 12 (5 the port, 5 the corrections, 2 waiting) | none for now ([Q38](../specs/SPEC-11-risks-open-questions.md)) |
| **K** | [K-azeroth-kit.md](K-azeroth-kit.md) | The family's interface and tools replace our copies, **before M5** ([D-59](../specs/SPEC-00-vision-scope.md)); M4.11 comes before it ([D-63](../specs/SPEC-00-vision-scope.md)), M4.12 and M4.13 after it. K.0, the kit in the repository at `v1.0.0`, is done; the refactor (K.1 to K.9) is not started. Its last step evaluates an addon in modules ([D-60](../specs/SPEC-00-vision-scope.md)) | 10 (1 done, 9 not started) | none of its own |
| **S** | [S-code-structure.md](S-code-structure.md) | The structure of the code that stays ours: one job for each file, layers that are checked, patterns where they answer a problem ([D-64](../specs/SPEC-00-vision-scope.md)). **Opened** by the owner on 2027-01-02, all ten steps ([Q46](../specs/SPEC-11-risks-open-questions.md)) | 10 (S.1 to S.8 done) | none of its own |
| **E** | [E-export-import.md](E-export-import.md) | The player copies a character's points and history as JSON and brings them back if the game loses them; imported points count and are marked until others confirm them ([D-67](../specs/SPEC-00-vision-scope.md)). E.1 to E.3 do not wait for the kit, E.4 comes after K.8, E.5 after M6.3 | 5 (not started) | none of its own |
| **M5** | [M5-social-trackers.md](M5-social-trackers.md) | Vanguard, Merchant, Commendations, Diplomat, Prestige Events, Steward, Hardcore memorial | 11 | `v0.5.0` |
| **M6** | [M6-leaderboards-apex.md](M6-leaderboards-apex.md) | Leaderboards, relays, weekly apex seats, consensus, reigns, Hall of Prestige, rewards | 12 | `v0.6.0` |
| **M7** | [M7-extensions-release.md](M7-extensions-release.md) | Public API, Prestige Contracts, adapters, guild and friends lists, final art, translation kit, full release check | 11 | `v1.0.0` |

## Order and dependencies

```mermaid
flowchart LR
  M0[M0 Spike] --> M1[M1 Foundations] --> M2[M2 Objective trackers] --> M3[M3 UI and celebrations]
  M3 --> L[L Shared library] --> M4[M4 Network and badges] --> K[K Family interface] --> M5[M5 Social trackers] --> M6[M6 Leaderboards and apex] --> M7[M7 Extensions] --> V1[v1.0.0]
```

**The kit comes before M5** (the owner's decision of 2027-01-01, [D-59](../specs/SPEC-00-vision-scope.md)). The kit is released and in the repository since K.0 (now at `v1.2.0`); the refactor starts when it is the turn of Prestige and the owner opens it. M4.5 to M4.11 and the work that is not about the interface go on until then (M4.11 by [D-63](../specs/SPEC-00-vision-scope.md)); M4.12, M4.13 and M5 wait for it ([what waits](K-azeroth-kit.md#what-goes-on-in-the-meantime)). This is the one exception to "the first unticked step is the next one". In the wait, S.1 to S.8 of [S](S-code-structure.md), which the owner opened on 2027-01-02, were done; S.9 comes between K.8 and K.9 and S.10 before M5.1. So **the next work is the kit**, and the owner opens it.

**The game is tried once, at the end** (the owner's decision of 2027-01-01, [D-56](../specs/SPEC-00-vision-scope.md)): after the shared library, the kit, every feature, every open issue and every bug. No step waits for the game, the probe of M0 included: the steps go on with the specification's assumptions, marked 🔍, and what the results contradict is corrected after that test. The exit criteria "in game" of the milestones, and M0.9, are checked then, in one run ([M7.9](M7-extensions-release.md)).

## Rules of every milestone

1. **It opens with a specification step** (`M<N>.1`): the session re-reads the specs of the milestone and the results of earlier milestones, settles what the steps need (module interfaces, message formats, data shapes, the open questions that block them) and writes it into `docs/specs/` (Italian) and, for a new decision, an ADR.
2. **It closes with its in-game checklist** (`docs/checklists/M<N>.md`): what only the real client can confirm, written so that the owner can run it alone, in the one test at the end (D-56). The next milestone does not wait for it.
3. **A release-preparation step follows the checklist** (from M1): every switch of an unfinished feature is off ([ADR 0017](../adr/0017-feature-switches.md)), the changelog is promoted with `tools/release_notes.py --promote 0.<N>.0`, both READMEs and the wiki state the status, the Release workflow runs as a dry run. Then the coordinator makes the annotated tag with the noreply identity, pushes it, and checks the GitHub Release and its zip ([RELEASING](../RELEASING.md)).
4. **The first unticked step is always the next one**, and its checkboxes are ticked in its own pull request with a short *Done* note.
5. **No half-finished feature ships**: a step that lands ahead of its milestone stays behind its switch.

## Who runs a step: one fresh session per step

The coordinating session starts a new session for each step: fresh context, the same folder, no worktree, one at a time ([ADR 0018](../adr/0018-one-fresh-session-per-step.md)). The model and effort of each step are in the table at the top of its milestone file, chosen with this rule:

| Kind of step | Model | Effort |
|---|---|---|
| Specification, architecture, network protocol, protected or taint-sensitive APIs, security, data migrations | Opus | high |
| Non-trivial data logic | Opus | medium |
| UI views, standard features on existing foundations | Sonnet | medium |
| Features with many edge cases or heavy tests | Sonnet | high |
| Checklists, documentation, release preparation | Sonnet | low or medium |

The brief of every step session contains: "only this step"; the flow of [CLAUDE.md](../../CLAUDE.md); the ship command; the step's section of its milestone file; the specs to read; the feature switches to respect; "never `gh pr merge`"; "never run `tools/sync_wiki.py`"; "report in Italian: pull request, commit on `main`, number of tests, what was not verified in the game".

## How a step is written

```
### M<N>.<k> — Title
- Branch:      step/m<N>-<k>-<short-name>
- Model:       Opus · high        (from the table above)
- Depends on:  previous steps
- Spec:        the sections it implements
- Scope:       what it creates or changes
- Done when:   acceptance criteria (checkboxes), ticked in the step's own pull request
- Tests:       offline tests that must exist and pass
- Docs:        what to update in the same pull request
- Real client: what only the game can confirm (listed in the pull request as "not verified")
```

## Definition of done (every step)

- [ ] The acceptance criteria of the step are met and ticked, with a short *Done* note.
- [ ] `python -I -X utf8 tools/check_docs.py` and, from M1.3 on, the test files the step touches pass locally (no workflow runs them). The full suite is for `v1.0.0` only ([ADR 0007](../adr/0007-git-flow-and-automated-shipping.md) point 11).
- [ ] `CHANGELOG.md` ("Unreleased"), the affected specs and ADRs (and the ADR index), both READMEs when features or status change, and `docs/wiki/` in **both languages** for anything a user can see are updated in the same pull request.
- [ ] Every new visible string is a locale key in `enUS` and `itIT`.
- [ ] The pull request lists what was **not** verified in the real client.
- [ ] No personal data; every new API is checked against the Forever dump and guarded by Compat.
