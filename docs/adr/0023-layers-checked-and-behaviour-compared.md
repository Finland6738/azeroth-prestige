# 0023. Layers that are checked, and behaviour that is compared

- Status: Accepted (the owner opened [the plan of the structure](../roadmap/S-code-structure.md) on 2027-01-02, [D-64](../specs/SPEC-00-vision-scope.md))
- Date: 2027-01-02

## Context

The code that stays ours is going to be cut into parts of one job each (steps S.2 to S.10). Two things were missing for it. Nothing said who may use whom:
`tools/check_addon.py` checks the order in which the files load, not what they name, and two tests read some of the sources with patterns. And nothing could show that a file
cut in three still gives the same points, the same saved data and the same messages: a test says what its writer thought of.

The code is regular, and that decides what is possible. Every module is a name of `ns`, written out (`ns.Ledger`); nobody uses `ns[key]` or hands `ns` around; what is taken from the game is
a plain global. So a parser can read the whole truth of it, without running it.

## Decision

1. **Seven layers.** A part uses only what is in a layer **under** it, or in its own part. What a lower part needs from a higher one is registered by the higher one, or told with an event of
   the bus.

   | | Layer | Parts |
   |---|---|---|
   | 6 | Top | `/azp` and the development tools |
   | 5 | Seen | the window; the celebrations; the badges on the frames of the game: three parts that do not name each other |
   | 4 | Look | theme, media, motion, widgets and the pictures of the badges |
   | 3 | Ears | the trackers; the network: two parts that do not name each other |
   | 2 | Domain | ledger, scoring, anti-boost, profiles, attestations, and the written form of a profile (`Codec`) |
   | 1 | Data | rulesets, ladder, contents |
   | 0 | Core | the door to the game, events, timers, saved data, log, texts |

2. **The place belongs to the file, not to the folder**, so a file in the wrong folder is checked as what it is: `Badges/Provider.lua` and the theme are Look. Three
   more files were in the wrong folder until S.3 moved them: `Codec.lua` is now in `Domain/`, `Commands.lua` and `Export.lua` are in `Commands/`, the top layer, loaded last. A folder nobody gave a place to is an error.
3. **`tools/check_layers.py` checks it**, and `tools/check_docs.py` runs it, so every pull request passes it. It parses the code (`tools/lua_names.py`, a Lua 5.1 parser in the standard library):
   comments and strings are not code, a local copy is a use, and what it cannot follow is an error, not silence.
4. **The game is called in `Core/Compat/`** (one file, `Core/Compat.lua`, until S.4 cut it by subject). The rule is a closed list of what may be taken from outside, not a list of what may not: the Lua library, LibStub, and in the layers that draw
   `CreateFrame`, `CreateFont` and `UIParent`. Any other global is a name of the game, and it may be missing or secret. On top of that, no file calls the game by name through *Safe*, and a few methods are not used: those
   a fight forbids (`SetPropagateKeyboardInput`, `SetAttribute`…) and those that answer with values of the game (`GetUnit`…). Four files of the core are doors too, each for what is written beside it: `Init` (it loads before `Compat`),
   `Restrictions`, `Config` (its two saved variables) and `Hash` (the client's `bit`).
5. **A pure file says what it may name** (`PURE`): the hash, the data, the scoring and the codec today. Nothing else of `ns`, no library, no game. A step that makes a part pure adds its line.
6. **What breaks a rule today is a list** (`EXCEPTIONS`), one line for each pair of file and name, with the reason and the step that removes it. A line no longer needed fails the check, so the list only becomes
   shorter. A new line needs its reason in the pull request. It starts with 19; since S.3 there are 14, and no name of `ns` goes up or across any more.
7. **`tools/compare_play.py` plays the same scripts on two versions** and says the first place where they differ: the working tree and `origin/main` by default. Each version is its own files in the order of its own TOC; the
   mock client, the harness, the libraries and the scripts (`Tests/play/`) are those of the working tree for both. It compares what leaves the addon, in the order it leaves: chat lines and the answers of `/azp`, addon messages byte
   by byte, the events of the bus; and points, peaks, Global, digest, summary and both saved variables, field by field.
8. **Every step of the plan runs it before it ships**, and says in its pull request what it found. A planned difference is left out by name with `--expect`, never in silence.
9. Neither runs in a GitHub workflow ([ADR 0009](0009-automatic-rules-ci-docs-rule-wiki-sync.md)), and nothing of them enters the package.

## Alternatives considered

- **Look for forbidden names with patterns**, as two tests do. A comment that names a module, a local with the name of a function of the game or a copy such as `local Codec = ns.Codec` would each need a case, and what is missed is silent.
- **Ask the API dump which globals belong to the game.** The dump is not in the repository and lacks what is written in FrameXML ([ADR 0002](0002-wow-forever-target-and-api-dump.md)). A closed list needs neither.
- **Layers by folder.** Three files would be wrong today, and the pictures of the badges must be usable by every page while the badges on the frames must not.
- **No list of exceptions: move first, check after.** S.3 would work without the check that it is about.
- **Write the expected results in files and compare with them.** Each planned change would rewrite thousands of lines that nobody reads. Two versions need no file.
- **Trust the tests alone.** They are still needed: the comparison says *the same*, never *right*.
- **Compare what the windows draw.** They are drawn again with the kit ([K.5, K.6](../roadmap/K-azeroth-kit.md)). S.9 has the previews for it.

## Consequences

- What the window can open is registered in `Core/Pages.lua` and asked for by its id, with a yes or a no (S.3, [SPEC-01 §9.7.17](../specs/SPEC-01-platform-architecture.md)). `Core/HiddenChannel.lua` carries the one name that the badges need from the network.
  They are two small files with one job each, not a general system of services.
- The plan gave layer 4 the theme and the pictures of the badges; the widgets are there too, because every page is made of them.
- The pages of the window are one part and may name each other, and they do, 13 times. The check says nothing about it; `--list` shows it, for K.5 and S.9.
- The check sees names, not values: a file can still reach another part through a table it was given.
- AceEvent calls the listeners of a game event in no order that can be relied on: that of their addresses in memory. The comparison calls them in the order they registered, in both versions. In the game it can be any
  order, and the addon must be right in each.
- A step that changes the order of registration moves lines in the comparison: the tool then says *the same lines, in another order*.
- The check takes about three seconds, the comparison about a minute on three processes.
