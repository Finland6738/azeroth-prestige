# In-game checklists

What only the real WoW Forever client can confirm. Every milestone ends with its checklist (`M<N>.md`), written by its second-to-last step so that the owner can run it alone, without reading the code; `release.md` merges every open check before `v1.0.0` ([roadmap](../roadmap/README.md)).

Report each result with the *In-game test report* issue form, using the check's id (for example `V3` or `M2 step 4`), and paste the `/azp debug` report (or the probe export during M0). Replace player, guild and account names with placeholders.

**They are all run once, at the end of the development** (the owner's decision of 2027-01-01, [D-56](../specs/SPEC-00-vision-scope.md)). Until then they are only kept up to date.

| Checklist | Milestone | Status |
|---|---|---|
| [`M0.md`](M0.md) | the probe: checks V1-V21 and L | written (M0.8), not run yet |
| [`M1.md`](M1.md) | foundations: load, commands, `sim` and `/reload`, boost, restrictions, saved data | written (M1.11), not run yet |
| [`M2.md`](M2.md) | the four objective trackers and the backfill: dungeons, quests, exploration, professions, a boosted run, assumptions I1-I22 | written (M2.9), not run yet |
| [`M3.md`](M3.md) | the window and the celebrations: themes, profile, history, settings, every blocking condition, levels and rites, skip, sounds, boost warning | written (M3.11), not run yet |
| [`L.md`](L.md) | the shared library: same points and history, events, celebrations, a clean report | written (L.8), not run yet |
| [`S.md`](S.md) | the structure of the code: nothing looks different, `/azp debug` gives the same lines, the data of `v0.3.0` loads with the same points, and a real history stays the same | written (S.4, S.5, S.6), not run yet |
| [`E.md`](E.md) | the export and the import: a real history is copied whole, the game does not stop, the client's Deflate and Base64 | written for the export (E.2), not run yet; E.3 adds the import |
| `M4.md` … `M7.md` | one per milestone | written in the checklist step of each milestone |
| `release.md` | everything still open, before `v1.0.0` | written in step M7.9 |
