# Contributing to Azeroth Prestige

Thank you for your interest! This guide explains how to report problems, propose ideas and change the project.

> **Licensing.** Code is GPL-3.0-or-later, artwork and sounds are all rights reserved, the documentation is CC BY 4.0 ([LICENSING.md](LICENSING.md)). Read [Licensing of contributions](#licensing-of-contributions) before opening a pull request.

## Language

Issues, pull requests, commit messages, code, comments and public documentation are in **English**. The internal specification in `docs/specs/` is in Italian; the wiki in `docs/wiki/` is in English and Italian (every page has its `-it` twin). The interface is multilingual, English by default ([ADR 0010](docs/adr/0010-interface-and-documentation-languages.md)).

## Contents

1. [Before you start](#1-before-you-start)
2. [Reporting a problem or proposing an idea](#2-reporting-a-problem-or-proposing-an-idea)
3. [Changing the code](#3-changing-the-code)
4. [Checks and tests](#4-checks-and-tests)
5. [Git, issues and pull requests](#5-git-issues-and-pull-requests)
6. [What is not accepted](#6-what-is-not-accepted)
7. [Licensing of contributions](#licensing-of-contributions)

## 1. Before you start

- Read the [specification](docs/specs/README.md) and the [ADRs](docs/adr/README.md): they explain what the addon does and why. The plan is in the [roadmap](ROADMAP.md).
- The addon targets **WoW Forever, Interface 16001**. Check every API in the Forever API dump ([ADR 0002](docs/adr/0002-wow-forever-target-and-api-dump.md)) and guard it with the Compat layer.

## 2. Reporting a problem or proposing an idea

- **Bugs**: open an issue with the *Bug report* form.
- **Ideas and questions**: start a topic in the [Feedback discussions](https://github.com/Finland6738/azeroth-prestige/discussions/categories/feedback); a concrete request can become a *Feature request* issue.
- **Checks in the real client**: use the *In-game test report* form.
- **Privacy**: never paste other players' names, whispers, account names or folder paths from your PC.

## 3. Changing the code

- Points are recomputed from events with the public ruleset, never declared ([ADR 0003](docs/adr/0003-points-recomputed-from-events.md)): domain modules (`Domain/`, `Data/`) are pure Lua with no game API, so they can be tested offline.
- Every game API call goes through `Core/Compat/`; every value that may be secret is read through azeroth-lib's *Safe* (`Safe.Call`, `Safe.Get`; `Safe.IsSecret` says whether the addon may read it, [SPEC-01 §9.7.5](docs/specs/SPEC-01-platform-architecture.md)).
- Every visible string is an AceLocale key (`L["KEY"]`) and exists in every file of `Locales/` (English is the base).
- Saved data changes need a schema migration, and no migration lowers points, peaks or titles ([ADR 0006](docs/adr/0006-embedded-ace3-savedvariables-and-schema-versions.md)).
- Network data follows the trust rules ([ADR 0004](docs/adr/0004-trust-without-a-server.md)): first-hand wins, second-hand never lowers what is known.
- Unfinished features stay behind their switch in `Core/Features.lua` ([ADR 0017](docs/adr/0017-feature-switches.md)).
- The addon lives in `AzerothPrestige/` (Lua 5.1 only). A new file is listed in the XML file of its folder (the TOC lists only the XML files, in the order of [SPEC-01 §9.4](docs/specs/SPEC-01-platform-architecture.md)). Libraries are never committed: they are pinned in `.pkgmeta`.

### Installing the addon from a checkout

You need Python 3.11 or later and WoW Forever. From the repository root:

1. Download the libraries and [azeroth-kit](https://github.com/Finland6738/azeroth-kit), pinned in `.pkgmeta`, into `AzerothPrestige/Libs/` (git-ignored); run it again after a pin changes, `--force` downloads everything anew. The kit is not loaded by the game and is not copied into it ([ADR 0022](docs/adr/0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md)); `tools/kit.py` is the kit's and is never edited here:

   ```
   python -I -X utf8 tools/kit.py fetch
   ```

2. Copy `tools/local.example.ini` to `tools/local.ini` (git-ignored) and set `[paths] addons` to your `<WoW folder>/_forever_/Interface/AddOns`.
3. Copy the addon there, then restart the game or type `/reload`, and try `/azp help`:

   ```
   python -I -X utf8 tools/install_addon.py
   ```

The script replaces the `AzerothPrestige` folder in AddOns and never touches your saved data. What you install from a checkout reports the version `dev`.

## 4. Checks and tests

```
python -I -X utf8 tools/check_docs.py
python -m pip install lupa==2.8            # once
python -X utf8 Tests/run_tests.py          # all offline tests
```

`check_docs.py` checks relative links, the wiki sidebar, links and Italian twins, the design previews (after changing a text, a colour or a view that a preview shows, run `python -X utf8 tools/make_mockups.py`: it needs Chrome or Edge and Pillow), the ADR index, personal data (emails, personal paths, and the names listed in your git-ignored `tools/local.ini`, see `tools/local.example.ini`), your git identity, LF line endings and the changelog; the addon (`tools/check_addon.py`: TOC fields, listed files, the same locale keys in every language), who may use whom inside it (`tools/check_layers.py`, see [below](#the-layers)) and what the release package would contain (`tools/check_package.py`). No GitHub workflow runs the tests (since 2026-12-26, [ADR 0009](docs/adr/0009-automatic-rules-ci-docs-rule-wiki-sync.md)): run both commands on your computer before you open a pull request, and say so in it. **No change without a test.**

### The layers

Each file of the addon has a place in seven layers ([ADR 0023](docs/adr/0023-layers-checked-and-behaviour-compared.md), [SPEC-01 §9.2](docs/specs/SPEC-01-platform-architecture.md)) and uses only what is under it, or in its own part; the game is called in `Core/Compat/` only. `check_docs.py` runs the check; alone it takes three seconds:

```
python -I -X utf8 tools/check_layers.py            # --list shows the place of every file, what it uses, and the exceptions
```

- **A new folder, or a file that does not belong to its folder's layer**: add its place to `PLACES`.
- **The check refuses a name**: let the higher part register itself or emit an event (a page of the window is asked for by its id, `Core/Pages.lua`); for a function of the game, add an entry to `Compat`. A line in `EXCEPTIONS` is the last resort: it needs the step that removes it and a reason, and the pull request says why.
- **It says that an exception is no longer needed**: take the line away.
- **A part that must stay pure** gets a line in `PURE`, with the only names it may use.

### The same behaviour, before and after

`tools/compare_play.py` plays the same scripts (`Tests/play/`) on two versions of the addon and shows the first place where they differ: chat and `/azp`, messages byte by byte, events of the bus, points, digest and both saved variables. Run it **before every pull request that moves or rewrites code without wanting to change what it does** (every step of [the plan of the structure](docs/roadmap/S-code-structure.md)), and after a fix when you want to see that it changed nothing else. It takes about a minute on three processes:

```
python -X utf8 tools/compare_play.py                     # the working tree against origin/main
python -X utf8 tools/compare_play.py boost --base HEAD~1 # one play, another base
python -X utf8 tools/compare_play.py --self-test         # after a change to the tool or to Tests/play/
```

- It says *the same*, never *right*: that is the work of the tests. It does not see what the windows draw, the sounds or the real client.
- A planned difference is left out with `--expect <regex>`, which drops the matching lines of both versions and counts them: say in the pull request which ones and why.
- The plays, the mock client and the libraries of the working tree are used for both versions; the tool says when they differ from the base. Change the mock in a pull request of its own, before the code.
- A new tracker, message, saved field or limit gets its place in a play: what no play reaches, the comparison cannot see. The limits that no play sees are listed in [the plan](docs/roadmap/S-code-structure.md), with the test that looks at each. The names of the addon that the plays need are together in `Tests/play/record.lua`.

### The offline tests

`Tests/run_tests.py` runs the addon in Lua 5.1 (through lupa) on a mock WoW client ([ADR 0011](docs/adr/0011-offline-tests-with-lupa-and-a-mock-client.md)): it reads the TOC, loads the real libraries and the addon files in the client's order, logs in and runs every `Tests/test_*.lua`, each test on a freshly built client. When the libraries are missing it downloads them itself (`tools/fetch_libs.py`, which hands the command to `tools/kit.py fetch`). Run it without `-I`, so that Python finds a lupa installed for your user.

| Option | Effect |
| --- | --- |
| `<text>` | only the tests whose `file > group > test` name contains the text |
| `-v` | a traceback under every failure |
| `--long` | also the long scenarios (or `AZPRES_LONG=1`); none exists before M4. Part of the full suite for a change to `AzerothPrestige/Network/`, `AzerothPrestige/Domain/`, `AzerothPrestige/Core/Compat/`, `Tests/sim/`, `Tests/lib/` or `Tests/run_tests.py` (`tools/ship_step.py --suite` adds it by itself) |

Exit code 0 means every test passed, 1 that a test failed or none ran, 2 that the harness could not start. If the WoW Forever API dump is next to the repository (`../WoW-Addons/docs/api.json`, or the path in `AZPRES_API_DUMP`), the mock also rejects event names the client does not have; the tests run without it too, and the dump is never copied into the repository.

Writing a test:

- `describe`, `it`, `before_boot` and the assertions are listed at the top of `Tests/lib/assert.lua`. `NS` is the addon's private namespace, `Mock` the fake client, and the game's globals are plain globals.
- `before_boot(function(M) ... end)` sets up the client before the addon loads: `M.player.locale = "itIT"`, `M.features = { network = true }` (feature switches), `M.SetSavedVariables{ ... }` (saved data on the fake disk). `T.boot(fn, skip)` does the same inside a test; `skip(fileName)` leaves out files of the addon. `T.fixture("char_schema_0")` returns a fresh copy of the table in `Tests/fixtures/char_schema_0.lua`: the saved data of an older schema, one file per schema and scope ([SPEC-04 §10.6](docs/specs/SPEC-04-data-model.md)). `T.doc("specs/SPEC-03-activity-catalog.md")` returns the text of a Markdown file under `docs/`, for a test that checks the code against the specification (`test_ruleset.lua` reads the rule ids of SPEC-03).
- A checkout is a development build (`Config.DEV` is true, SPEC-11 Q22), so the tests run as one: the log also goes to the chat, and a test of release behaviour sets `NS.Config.DEV = false` first.
- `Mock.Advance(seconds)` moves time; `Mock.Fire(event, ...)` fires a game event; `Mock.Slash("/azp help")` types a command; `Mock.Reload()` is a `/reload` and `Mock.Relog(away, change)` a new login, also with another character. Saved data goes through the fake disk as text, and a value the client could not save fails the test.
- Restrictions and secrets: `Mock.SetCombat`, `Mock.StartEncounter`, `Mock.SetInstance`, `Mock.chat.lockdown`, `Mock.group.Set`, `Mock.nameplates.Set`, `Mock.auras.Set`, `Mock.SECRET` and `Mock.HideReturns("UnitLevel")`. Each file of `Tests/mock/` lists at its top what it imitates and its controls.
- A Lua error that the client's error handler would show fails the test, unless the test expected it and called `Mock.ClearErrors()`. So does an event name outside `Bus.EVENTS` (a warning in the game): a test that uses one on purpose empties `NS.Bus.unknown`.
- The game API goes through `Core/Compat/` only, one file for each subject: a new API gets its accessor in the file of its subject, its line in a block of `Compat.API` there (a new block takes a number after the others), its row in the table of cases of `Tests/test_compat.lua` and its entry in the lists of `Tests/test_compat_parts.lua`. A part uses the tools of `Common.lua` and no other part; what it needs of another it asks of `ns.Compat` when called. With the dump next to the repository, `T.apiDump` holds its function names and `Tests/test_compat.lua` checks every entry against it and that no other module calls the client; without it those two tests log that they were skipped.
- A function the mock lacks is missing on purpose: add it to the file of its area, after checking it in the API dump, and cover it in `Tests/test_mock.lua`.
- A new locale key, placeholder or language is checked by `Tests/test_locales.lua`; a composed key family is listed there. The step that completes a milestone lists it in `Tests/test_features.lua` when it turns its switches on.

## 5. Git, issues and pull requests

- One branch per step or fix from an up-to-date `main`: `step/m<N>-<k>-<name>`, `fix/<name>`, `docs/<name>`, `chore/<name>`.
- Small commits with clear messages in English. Use the GitHub noreply address as your git email in this repository.
- Every pull request updates **in the same PR**: `CHANGELOG.md` ("Unreleased"), the affected docs (specs, ADRs and the ADR index, both READMEs) and **the wiki pages in `docs/wiki/`, in both languages, for any user-visible change**. The *Docs rule* check enforces it for changes to the addon ([ADR 0009](docs/adr/0009-automatic-rules-ci-docs-rule-wiki-sync.md)).
- The wiki is **never edited on GitHub**: it is published from `docs/wiki/` after every merge ([ADR 0008](docs/adr/0008-github-wiki-generated-from-docs-wiki.md)).
- A pull request reaches `main` as one squashed commit when `Docs rule` is green and the tests of what it changes pass on the maintainer's computer; the whole suite runs once, when the project is complete (`v1.0.0`); the maintainer squashes external contributions the same way, keeping the contributor as co-author. The maintainer's steps are shipped with `tools/ship_step.py` ([ADR 0007](docs/adr/0007-git-flow-and-automated-shipping.md)).
- A pull request that fixes an issue says `Closes #N`.

## 6. What is not accepted

- Code that sends anything outside the game, telemetry or external services.
- Files copied from the game client, from other games or from third-party databases of game data.
- Gameplay advantages, rank requirements for groups, or filters that gate players by rank.
- Personal data in the repository.

## Licensing of contributions

By opening a pull request you confirm that you wrote what you submit, or have the right to submit it, and that it copies
nothing from the game or from other projects without a compatible licence (Developer Certificate of Origin: sign off your
commits with `git commit -s`). You keep the copyright of your work, and you agree that:

- **code** you contribute is licensed under **GPL-3.0-or-later**;
- **documentation** you contribute is licensed under **CC BY 4.0**;
- for **artwork and sounds** (the files listed in [LICENSE-CONTENT.md](LICENSE-CONTENT.md)), you grant the project owner a
  perpetual, worldwide, non-exclusive, royalty-free and irrevocable licence to use, change, distribute and sublicense your
  contribution as part of Azeroth Prestige, and to change the licence under which the project's artwork is distributed.
