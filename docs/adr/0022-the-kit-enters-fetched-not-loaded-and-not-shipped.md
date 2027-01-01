# 0022. The kit enters first: fetched, not loaded and not shipped

- Status: Accepted (the owner's yes of 2027-01-01 to the kit in every addon; that the game does not load it at first was proposed to them, without an objection). Applies [ADR 0020](0020-shared-code-comes-from-azeroth-lib-and-the-kit.md); amends the fetcher of [ADR 0006](0006-embedded-ace3-savedvariables-and-schema-versions.md)
- Date: 2027-01-01

## Context

`azeroth-kit`, the common interface and tools of the owner's addons, has its first version, `v1.0.0`, published after its whole suite passed; the owner left out the
last checks in the game ([what was not seen there](https://github.com/Finland6738/azeroth-kit/blob/v1.0.0/docs/not-seen-in-the-game.md)). The owner asked to add it to
every addon now and to keep each roadmap of the refactor up to date, without starting the refactor. So it enters in two rounds
([the kit's plan](https://github.com/Finland6738/azeroth-kit/blob/v1.0.0/docs/roadmap/K4-addons.md)); Threatwarden was the pilot. Three facts decide how:

- Loaded and not used, its core would take about 1 200 KB of memory.
- The files of it that would ship are about 13 MB (fonts, icons, shapes), useless to a player while nothing loads them.
- `tools/fetch_libs.py` and the kit's `tools/kit.py fetch` both download what `.pkgmeta` lists, and each writes its own mark in the folder. The first would delete what
  the second put there and download it again, and `kit.py check` would then fail.

## Decision

1. **Now (step K.0).** The kit is an external of `.pkgmeta` at a tag, in `AzerothPrestige/Libs/AzerothKit`, with its `tools/kit.py` (an exact copy, never edited) and a
   `kit.toml`. No TOC and no `embeds.xml` names it. Nothing changes for the player.
2. **One fetcher, `tools/kit.py fetch`.** `tools/fetch_libs.py` stays as a thin door: the old command, which hands the download to `kit.py`, and the list of the externals in
   the shape `tools/check_package.py` reads, also parsed by `kit.py`.
3. **It stays out of the package** with one entry in `ignore:` of `.pkgmeta`, `AzerothPrestige/Libs/AzerothKit`, with no slash and no comment at its end: with either the
   packager leaves nothing out. `tools/check_package.py` (`KIT_HELD`) fails if the kit would ship, if the game would load it, or if an entry of `ignore:` is written so.
   `kit.toml`, at the root, has an entry of its own: without it, it would ship. `tools/install_addon.py` leaves out what `ignore:` names.
4. **`kit.py check` is a local check** of `tools/ship_step.py`: one tag everywhere, the copy untouched, `tools/kit.py` the one of the kit, no local kit in use.
   `kit.py fetch` runs just before it, for a working copy that has no libraries yet.
5. **Later, and only when the owner opens it:** the refactor, steps K.1 to K.9 of [the plan](../roadmap/K-azeroth-kit.md). The first step that loads the kit (K.3) removes the
   `ignore` entry and `KIT_HELD` with its uses. From now on every new tag of the kit is taken, with `tools/kit.py raise <tag>`.

## Alternatives considered

- **Load the kit at once.** 1 200 KB for every player and nothing to see.
- **Ship it without loading it.** A download several times larger for nothing.
- **Delete `tools/fetch_libs.py`.** The checklists, the tests and the manual for developers name it: they would change for a command that means the same. K.2 looks at it again.
- **Keep both fetchers and teach ours the new mark.** Two programs that must agree on a file, for ever.
- **Do not list the kit in `.pkgmeta`.** The tag would be written somewhere else, and `kit.py` reads it only there.

## Consequences

- The package does not change. Worked out here with `tools/check_package.py`; no package was built here. The packager itself (`release.sh` v2.7.0, the one of the release
  workflows) was tried with the same kind of entry on Threatwarden, where the package stayed the same file by file.
- The packager still downloads the kit to build a release.
- The tools that fetch the libraries need Python 3.11 or later, as the kit does.
- The first fetch after this change downloads the libraries again, once: `kit.py` recognises the old marks and replaces them.
- A working copy takes about 28 MB more on the disk of the developer.
- The reader of `ignore:` in `tools/check_package.py` now keeps a comment at the end of a line as part of the value, as the packager does.
