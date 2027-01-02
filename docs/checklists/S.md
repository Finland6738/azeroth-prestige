# S in-game check: the structure of the code

The code was put in order, one job for each file ([plan](../roadmap/S-code-structure.md)). **Nothing should look different.** Each step of the plan that asks for a check in the real client adds its line here. **Not run yet** (2027-01-02).

**You need** a development build and one character. **Time:** a few minutes.

## Before you install the new version

1. With the old version, log in and run `/azp debug`. Copy the report into a file.
2. For step 2 you need data saved by `v0.3.0`, the last version released: a character with some points, played with that version. Log in with it, copy the answer of `/azp stats`, close the game, and copy `<WoW folder>/_forever_/WTF/Account/<account>/<realm>/<character>/SavedVariables/AzerothPrestige.lua` and the file of the same name in `<account>/SavedVariables/` somewhere safe.
3. For step 3, with the old version and the character you play most: copy the answer of `/azp stats`, and take a picture of the first page of the History.

Then install as in [M1, Install](M1.md#install). New files were added, so **close the game and start it again**: a `/reload` is not enough.

## The check

| Done | Step | Do | Expected result | Proves |
|---|---|---|---|---|
| ☐ | 1 | Log in; `/azp debug`; compare it with the report you saved | No Lua error. The same sections in the same order, with the same lines; only numbers that count what happened in the session may differ | S.4 |
| ☐ | 2 | The same character, with the data that `v0.3.0` saved: log in, `/azp stats`, the History page, `/azp debug`; then `/reload` and the same again | No Lua error. The same points and ranks as before, and the same history. In the report: `schema found 2, current 2` for both variables, `this one registered`, `Saved data: no problems`, and no `READ-ONLY`. After the `/reload` nothing is different | S.5 |
| ☐ | 3 | The character you play most, with the numbers of point 3 above: log in, `/azp stats`, the History page with each filter, `/azp debug`. Then finish a quest or kill a boss, and log out and in again | No Lua error. The same points and ranks in every category, the same number of events in the line *Ledger*, and the same lines in the History with the same points and the same reasons. The new event adds its points once and is still there, once, after the login | S.6 |
