# S in-game check: the structure of the code

The code was put in order, one job for each file ([plan](../roadmap/S-code-structure.md)). **Nothing should look different.** Each step of the plan that asks for a check in the real client adds its line here. **Not run yet** (2027-01-02).

**You need** a development build and one character. **Time:** a few minutes.

## Before you install the new version

1. With the old version, log in and run `/azp debug`. Copy the report into a file.

Then install as in [M1, Install](M1.md#install). New files were added, so **close the game and start it again**: a `/reload` is not enough.

## The check

| Done | Step | Do | Expected result | Proves |
|---|---|---|---|---|
| ☐ | 1 | Log in; `/azp debug`; compare it with the report you saved | No Lua error. The same sections in the same order, with the same lines; only numbers that count what happened in the session may differ | S.4 |
