# K — The family's interface (azeroth-kit)

**Goal:** the window, its parts, themes, fonts, icons and motion of Prestige, and its development tools, come from [azeroth-kit](https://github.com/Finland6738/azeroth-kit), as [ADR 0020](../adr/0020-shared-code-comes-from-azeroth-lib-and-the-kit.md) decided, and the copies taken from Accord are deleted.

**Exit criterion (in game):** every page opens in each theme of the family, and every setting, point and rank is as before, except the theme that gives way. It is checked in the one test at the end ([D-56](../specs/SPEC-00-vision-scope.md)).

**Release:** none of its own.

**When:** **before M5** (the owner's decision of 2027-01-01, [D-59](../specs/SPEC-00-vision-scope.md)). M5.1 does not start before K.9 is merged. The views of M5, M6 and M7 are then written once, with the components of the kit.

Written on 2027-01-01 from Prestige `cc975d8` and the kit's `main` at `e0948af`, before it had a tag. Only its documents were read: K.1 reads the code and may change the steps after it.

**State (2027-01-02):** the kit is in the repository at `v1.2.0` and **K.0 is done** (it entered at `v1.0.0`); the game does not load it. **K.1 to K.9, the refactor, are not started** and wait for the owner: none of them is "the next step". The names below were checked against the kit's `docs/components.md` and `docs/look.md` at `v1.0.0`.

| Step | Title | Kind | Model | Effort |
|---|---|---|---|---|
| K.0 | The kit enters: fetched, not loaded, not shipped (done) | standard on existing foundations | Sonnet | high |
| K.1 | Reading of the kit at its tag, and the answer for each part | specification, architecture | Opus | high |
| K.2 | The tools: mock client, checks, package | heavy tests | Sonnet | high |
| K.3 | The look: themes, fonts, icons, motion, Escape | data migration, many edge cases | Opus | high |
| K.4 | The small components and the tooltip | many call sites | Sonnet | high |
| K.5 | The window, its pages, Settings and About | UI, many edge cases | Sonnet | high |
| K.6 | Tables and sheets: Profile and History | UI, many edge cases | Sonnet | high |
| K.7 | Celebrations, boost indicator, minimap; no copy left | many edge cases | Sonnet | high |
| K.8 | The interface issues read again, checklist, manual | checklist, documentation | Sonnet | medium |
| K.9 | Modules: does splitting the addon save memory, and is it worth it | measures, architecture | Opus | high |

## What has to be true first

1. **The kit's gate is passed** ([its step K4.1](https://github.com/Finland6738/azeroth-kit/blob/v1.0.0/docs/roadmap/K4-addons.md)): `v1.0.0` was published on 2027-01-01, after its whole suite of tests passed, and the owner said yes for every addon. **The owner left out the checks in the game**: what was not seen there is listed in [the kit's page](https://github.com/Finland6738/azeroth-kit/blob/v1.0.0/docs/not-seen-in-the-game.md).
2. **It is the turn of Prestige for the refactor.** The kit entered every addon at once (the owner's decision of 2027-01-01, [D-62](../specs/SPEC-00-vision-scope.md), K.0). What is made again with it goes one addon at a time: Threatwarden, then Accord, then Unspoken, and only then Prestige. The owner confirmed that place ([Q43](../specs/SPEC-11-risks-open-questions.md)).
3. **The owner opens the refactor.** K.1 does not start before.

These are decided in the kit's repository: nobody works on the kit from here. What Prestige misses in it is asked there, and enters with a new tag.

## What goes on in the meantime

The order depends on when the refactor of Prestige starts:

| Work | Waits for the kit? | Why |
|---|---|---|
| M4.5 to M4.7 | no | network, no screen |
| [L.9 and L.10](L-azeroth-lib.md) | no | what is left to refactor with azeroth-lib, not the kit: nothing of it is repeated here. Better done before K.7, which touches the celebrations; both wait for the owner |
| M4.8 to M4.10 | no | the badges are our own pictures on frames of the game: tooltip, nameplates, groups, chat |
| M4.11 | no | the owner brought it forward ([D-63](../specs/SPEC-00-vision-scope.md)): the wait may be long, and much of it is not drawing. Its controls in Settings move to the kit in K.5, the page of another player in K.6 |
| M4.12 and M4.13 | **yes, after K.9** | the checklist is written on the final interface, and the release closes the milestone |
| Bugs and issues that are not about the interface | no | they fill the wait |
| [The structure of the code](S-code-structure.md), S.1 to S.8 | no | no interface in them; the owner opened them on 2027-01-02, and they are done. S.9 comes after K.8 |
| [Export and import of the data](E-export-import.md), E.1 to E.3 | no | commands and the plain copy box; the buttons in the window, E.4, come after K.8 |
| Interface issues | yes, after K.8 | the kit may have closed some of them already |
| M5 | **yes** | D-59 |

If the refactor can start before M4.8, K goes first. A step that has started is always finished before K.1.

## The answer for each part

From the documents of the kit at `v1.0.0`; K.1 reads its code and confirms it.

| Ours today | With the kit |
|---|---|
| `UI/Theme.lua`, `UI/Motion.lua`, `UI/Assets.lua` | the kit's theme engine, motion and media, with our settings in `KitSettings.lua` |
| `UI/Widgets/*` | the kit's components. Names that differ: our slider is `Range`, the segmented buttons `ButtonGroup`, the side sheet `Drawer`, the skeleton `Placeholder`, the thin bar `Progress`, the snackbar `Toast`, the edit box `TextBox`, the data table `Table` |
| fonts, icon sheet, shapes in `Media/` | the kit's |
| `UI/MainFrame.lua`, `Settings.lua`, `About.lua`, `ProfileView.lua`, `HistoryView.lua`, `BoostIndicator.lua`, `Minimap.lua` | **stay ours**, rewritten on the components |
| `Celebrations/*`, `Badges/*`, badges, emblems, effects, logo | **stay ours** (all rights reserved, they never enter the kit); colours and fonts are asked of the kit |
| `Tests/mock/*`, `Tests/lib/*` | the kit's mock client and runner; the domains only Prestige uses stay here |
| `tools/` shared with the family | the kit's, through `tools/kit.py` (there since K.0, used for `fetch` and `check` only); what makes badges, content and mockups stays here |

**The theme "Prestige" goes away.** The owner decided on 2026-12-27, in the kit, that the whole family has the same three themes, Nebula, Aurora and Comet, and that Comet takes the place of *Prestige* ([its ADR 0002](https://github.com/Finland6738/azeroth-kit/blob/main/docs/adr/0002-one-look-for-the-whole-family.md)). Prestige opens with Nebula; a player who had chosen the theme Prestige finds Comet. This replaces the proposed default of Q14 and point 5 of our ADR 0020 about the theme, **from K.3 on**: until then nothing changes.

## What the kit weighs in memory

An order of size, measured by the kit on its mock client on 2027-01-01, not in the game. The core, loaded, takes about **1 200 KB**. The families an addon names come on top:

| Actions | Charts | Choices | Content | Data | Feedback | Game | Navigation | Windows |
|---|---|---|---|---|---|---|---|---|
| 217 KB | 869 KB | 462 KB | 155 KB | 112 KB | 163 KB | 495 KB | 125 KB | 245 KB |

With every component it is about 4 MB. K.1 reads which families Prestige needs and what they weigh with it; our own copies go away as the kit's come in.

## What `v1.1.0` changes for the steps

From [its changelog](https://github.com/Finland6738/azeroth-kit/blob/v1.1.0/CHANGELOG.md); nothing of it was seen in the game. K.1 confirms it.

- **K.2:** the mock client has more controls: `Mock.StepClock`, `Mock.Listeners`, `Mock.FinishAnimations`, `Mock.AddMethod` and more getters.
- **K.3:** the colour of what is on is a choice of the player, `activeColour` (teal or the theme's): our settings keep it, with its four texts in our languages.
- **K.3 to K.6:** a name in another alphabet takes a font that draws it when it is written with `Theme.SetText`. The kit's fonts for those alphabets are one more external (9.1 MB): whether Prestige takes them is for K.1.
- **K.3 and K.9:** a family of components may live in a second folder that the game loads when it is asked. `LineChart` has a list of its own, and `Charts.xml` wants `LineChart.xml` before it: the weights above are those of `v1.0.0`.

**`v1.2.0`, for K.6:** the page of another player shows their level, not coloured today. If it is coloured there, the limits are those of the kit's `LevelScale` ([changed in `v1.2.0`](https://github.com/Finland6738/azeroth-kit/blob/v1.2.0/CHANGELOG.md), the owner's decision of 2027-01-02): no limits of our own.

## Rules

1. The kit is named in `.pkgmeta` at a tag, fetched and never committed or edited.
2. One pull request replaces one thing, and deletes the old code of that thing.
3. The tests of the files touched pass before and after. The look changes: the owner sees the new previews before K.3 is merged.
4. No setting is lost but the theme that gives way.
5. Something missing is asked of the kit. It is not copied here.
6. A correction or an issue found on the way goes into an issue, not into the step.
7. A page that is drawn again (K.5, K.6) keeps what to show apart from how to draw it, as `UI/OtherProfile.lua` does: the plan of [the structure](S-code-structure.md) asks it, so that no page is done twice.

## Steps

### K.0 — The kit enters
- Branch: `step/k-0-enters`
- Model: Sonnet · high
- Depends on: `v1.0.0` of the kit, and the owner's yes (2027-01-01)
- Spec: [ADR 0022](../adr/0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md)
- Scope: the external in `.pkgmeta`, `tools/kit.py`, `kit.toml`; one fetcher; `kit.py check` among the local checks; the kit kept out of the package and of a local install. Nothing of the refactor.
- Done when:
  - [x] An empty clone fetches everything with `tools/kit.py fetch`, and `tools/kit.py check` passes.
  - [x] No TOC and no XML file loads the kit, and `tools/check_package.py` fails if it would ship or be loaded.
  - [x] No file of the addon changed.
- Tests: the self-tests of the tools touched, `check_docs.py`.
- Docs: ADR 0022, CHANGELOG, CONTRIBUTING, third-party, SPEC-01, this file.
- Real client: nothing.
- *Done (2027-01-01):* as above. No theme, widget, mock client or tool of this repository was replaced, but the download inside `tools/fetch_libs.py`. The package was worked out with `tools/check_package.py`; no package was built here.
- **For the first step that loads the kit (K.3):** remove the entry of the kit in `ignore:` of `.pkgmeta`, and `KIT_HELD` with its uses in `tools/check_package.py`.

### K.1 — Reading of the kit at its tag, and the answer for each part
- Branch: `step/k-1-plan`
- Model: Opus · high
- Depends on: [what has to be true first](#what-has-to-be-true-first)
- Spec: [ui-style](../specs/ui-style.md), SPEC-08, SPEC-09; the kit's ADR 0001 to 0003, its `docs/look.md` and `docs/components.md`
- Scope: for each file of `UI/`, each widget call and each token, its part in the kit, or what is missing; the settings and their new names; the weight in memory and in the package; the requests to the kit; K.2 to K.8 corrected.
- Done when:
  - [ ] Every component and token in use has an answer, and the requests are written.
  - [ ] The steps after it are confirmed or corrected.
- Tests: `check_docs.py`.
- Docs: this file, ui-style, ADR 0016 and 0020, CHANGELOG.
- Real client: nothing.

### K.2 — The tools: mock client, checks, package
- Branch: `step/k-2-tools`
- Model: Sonnet · high
- Depends on: K.1
- Scope: our test files on the kit's mock client and runner; the shared checks and the package from the kit. The external, `tools/kit.py`, `kit.toml` and the one fetcher are there since K.0; `tools/fetch_libs.py` goes away here if nothing needs its old name. `ship_step.py` keeps the rules of ADR 0007: no test in a workflow, no merge from GitHub.
- Done when:
  - [ ] Every test file passes on the kit's mock client, run in groups of files as they move.
  - [ ] No copy of a shared tool is left, and a local package holds the same files as before.
- Tests: the files as they move. Together that is every file, once: it is what the step changes, not the full suite of ADR 0007 point 11.
- Docs: CONTRIBUTING, ADR 0011, CHANGELOG.
- Real client: nothing.

### K.3 — The look: themes, fonts, icons, motion, Escape
- Branch: `step/k-3-look`
- Model: Opus · high
- Depends on: K.2, and the owner who has seen the previews
- Scope: `KitSettings.lua`, `Kit.xml`, the theme engine, the media and the motion of the kit under our widgets; the saved theme `prestige` becomes `comet`, the default is `nebula`, the other settings of the look keep their meaning; the old files and fonts deleted. **This is the first step that loads the kit in the game**: it removes the entry of the kit in `ignore:` of `.pkgmeta` and `KIT_HELD` with its uses in `tools/check_package.py` (K.0), so the kit ships, about 13 MB of files, with the licences of its fonts and icons; the weight in memory and of the package is measured before and after.
- Done when:
  - [ ] Saved data of every earlier version opens with the right theme, and nothing else of it changes.
  - [ ] Every text can be read on every surface, in each theme and palette.
- Tests: theme, motion, assets, settings, config.
- Docs: ui-style, SPEC-08, wiki *Settings* (both languages), pictures, NOTICE, third-party, CHANGELOG.
- Real client: fonts applied, each theme on each page (checklist).

### K.4 — The small components and the tooltip
- Branch: `step/k-4-components`
- Model: Sonnet · high
- Depends on: K.3
- Scope: texts, buttons, switches, sliders, selects, cards, bars and our tooltip on the kit's components; `Widgets/Core.lua`, `Controls.lua`, `ThinBar.lua` and `Tooltip.lua` deleted.
- Done when:
  - [ ] No view calls the old widgets named here.
- Tests: the widgets and the views that use them.
- Docs: ui-style, CHANGELOG.
- Real client: each page (checklist).

### K.5 — The window, its pages, Settings and About
- Branch: `step/k-5-window`
- Model: Sonnet · high
- Depends on: K.4
- Scope: `MainFrame.lua`, `Settings.lua` and `About.lua` on the kit's window, navigation and forms, with the sections Badge, Network and Privacy of M4.11 (and its list of the account's characters). Place and size of the window are kept, and closing it still goes back to one's own profile (`MainFrame.OnClose`).
- Done when:
  - [ ] Every setting of today is there, reads and writes the same key.
- Tests: main window, settings, about.
- Docs: SPEC-08, wiki *Interface Tour* and *Settings* (both languages), CHANGELOG.
- Real client: drag, resize, Escape (checklist).

### K.6 — Tables and sheets: Profile and History
- Branch: `step/k-6-tables`
- Model: Sonnet · high
- Depends on: K.5
- Scope: `ProfileView.lua`, with the page of another player of M4.11 (what it shows comes from `UI/OtherProfile.lua`, which draws nothing and stays as it is), and `HistoryView.lua` on the kit's table, sheet and charts; `DataTable.lua` and `Sheet.lua` deleted. The saved order of the tables is kept.
- Done when:
  - [ ] Both views show the same numbers as before, with a long history too.
- Tests: profile, history.
- Docs: SPEC-08, wiki (both languages), CHANGELOG.
- Real client: both views with a real history (checklist).

### K.7 — Celebrations, boost indicator, minimap; no copy left
- Branch: `step/k-7-last-copies`
- Model: Sonnet · high
- Depends on: K.6
- Scope: the celebrations, which stay ours, take colours, fonts and the setting of the animations from the kit; the boost indicator and the minimap button; the last copied files deleted, and a check that none comes back.
- Done when:
  - [ ] No copy of a file of the kit is left: the kit's K4.6 can be ticked.
  - [ ] The celebrations last and look as approved in M3, in each theme.
- Tests: celebrations, boost indicator, minimap, addon.
- Docs: SPEC-09, ui-style, ADR 0016, CHANGELOG.
- Real client: one celebration of each level (checklist).

### K.8 — The interface issues read again, checklist, manual
- Branch: `step/k-8-checklist`
- Model: Sonnet · medium
- Depends on: K.7
- Scope: each open issue with the label `ui` tried on the new interface: solved by the kit, still there, or to ask of the kit; the list goes in this file and nothing is closed without the owner. `docs/checklists/K.md` for the one test at the end; the pictures of the manual.
- Done when:
  - [ ] Every open interface issue has an answer.
  - [ ] The checklist covers what K.3 to K.7 could not verify.
- Tests: `check_docs.py`.
- Docs: `docs/checklists/README.md`, wiki (both languages), READMEs, CHANGELOG.
- Real client: the checklist, in the one test at the end.

### K.9 — Modules: does splitting the addon save memory, and is it worth it
- Branch: `step/k-9-modules`
- Model: Opus · high
- Depends on: K.8
- Spec: SPEC-01 §9.4 and §17, SPEC-04 §10.3, [D-60](../specs/SPEC-00-vision-scope.md); Threatwarden's [ADR 0026](https://github.com/Finland6738/azeroth-threatwarden/blob/main/docs/adr/0026-plateswarden-is-a-module-addon-the-player-can-untick.md)
- Scope: **an evaluation, no code of the addon.** Measured with the library and the kit in place: what each part weighs once loaded, its code, its frames and its saved data. Then the ways to split, each with what it saves, what it costs and what it risks:
  - a module the player can untick in the AddOns list, as Threatwarden does;
  - a module that the addon loads when it is needed (`LoadOnDemand`), such as the window and its pages, the celebrations, and the leaderboards of M6;
  - data that loads only when it is read, such as the detail of old events or the profiles of other players;
  - no split.

  For each: two or more folders in one package with one version, the saved data that must not be lost, loading in a fight, what a badge or a celebration needs at once, and the tools and tests that must know it.
- Done when:
  - [ ] The weight of every part is written in SPEC-01 §17, with how it was measured and what only the game can tell.
  - [ ] An ADR with the status *proposed* compares the ways and recommends one. The owner decides; if the answer is a split, its steps are written here and come before M4.12.
- Tests: `check_docs.py`, the script of the measure.
- Docs: SPEC-01, SPEC-11 (the question), the ADR, CHANGELOG.
- Real client: the memory the client counts for the addon, before and after the window is opened (checklist).

**First measure, 2027-01-01**, on `9c5633b`, outside the game: the files of the release, compiled one by one by Lua 5.1. Frames, tables made at run time and pictures are not in it.

| Part | Compiled code |
|---|---|
| Window and pages (`UI/`) | 226 KB |
| Celebrations | 109 KB |
| Points, history and profiles (`Domain/`) | 100 KB |
| Foundations (`Core/`) | 91 KB |
| Texts in two languages | 68 KB |
| Network | 58 KB |
| Trackers | 45 KB |
| Data and badges | 40 KB |
| **All of ours** | **737 KB** |
| Libraries | 131 KB |
| For comparison: 20 200 profiles of other players at their longest ([SPEC-04 §10.3](../specs/SPEC-04-data-model.md)) | 10.9 MB |

So the code that could wait, the window and the celebrations, is about 335 KB; the profiles of a crowded realm can weigh thirty times as much. To start from: a split of the code alone may save little, and the data decides.

**The owner's idea, 2027-01-01, to evaluate first:** the entries of the main menu are the modules, except the mandatory ones. The player unticks an entry in the AddOns list and it is not in the menu. If a necessary module is missing, the addon may refuse to start.

| Entry | Comes with | To start from |
|---|---|---|
| Profile | there | mandatory |
| Settings, with About | there | mandatory |
| History | there | module |
| Leaderboards | M6.7 | module |
| Hall of Prestige | M6.8 | module |
| Events | M5.8 | module |
| Later features, named by the owner on 2027-01-01: loading screen, overlay, metrics and others | not planned yet ([Q44](../specs/SPEC-11-risks-open-questions.md)) | modules: the split must let one be added without touching the core |
| Celebrations (not an entry of the menu) | there | to evaluate: 109 KB, and they have a switch of their own |

What K.9 has to answer about it:
- **Mandatory parts: inside the core, or modules that can be unticked?** Proposed: inside the core, so nobody can untick them by mistake and no start has to be refused. A refused start gives no points for what is done meanwhile. If a necessary module has to exist, or its version is another one, the addon says which one is missing and how to put it back, and touches no saved data.
- **A page without its module never changes the ladder.** Points, events, network, leaderboard data and apex seats are counted in the core: a module only shows them. To prove for each one.
- **What a missing page leaves behind:** links from other pages, the view open last, the minimap menu and the chat commands go on working, and say how to enable it.
- `MainFrame.AddView` and `AddPage` already let a page register itself, and the History uses parts of the Profile: what they share goes in the core first.
- Unticked, a page weighs nothing; ticked, whether it can also wait until it is opened (`LoadOnDemand`), so that memory is saved for everybody.

## New tags of the kit

From K.0 on, Prestige takes every new tag of the kit, in a pull request of its own, with `python -I -X utf8 tools/kit.py raise <tag>` (the kit's rule, 2027-01-01).
