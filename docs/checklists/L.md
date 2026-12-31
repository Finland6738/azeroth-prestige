# L in-game check: the shared library

The foundations of Prestige now come from a shared library ([plan](../roadmap/L-azeroth-lib.md)). **Nothing should look different.** This checklist looks for what was lost on the way. It covers the port (steps L.1, L.2, L.4, L.7), the surname on the Profile page and the first two corrections of the saved identity (L.3, L.3b). **Not run yet** (2026-12-31). What belongs to the other corrections of the saved identity is not here: it is [in the plan](../roadmap/L-azeroth-lib.md#what-the-corrections-add-to-the-checklist).

**You need** a development build (step 5 needs `/azp sim`), one client and one character that already has points. **Time:** about 30 minutes. As in [M3](M3.md#warnings-read-these-first), replace names before you post anything.

## Before you install the new version

1. With the old version, `/azp stats` and the History tab: take a screenshot of the points of every category and of the newest events.
2. Close the game and copy the two files `AzerothPrestige.lua` under `<WoW folder>/_forever_/WTF/Account/` (one in `SavedVariables` of the account, one in that of the character). They are your way back.

Then install as in [M1, Install](M1.md#install), with `fetch_libs.py`: there is a new library.

## The check

| Done | Step | Do | Expected result | Proves |
|---|---|---|---|---|
| ☐ | 1 | Log in; `/azp debug` | No Lua error. The sections *Events* and *Timers* say 0 errors | L.1, L.2 |
| ☐ | 2 | Compare `/azp stats` and the History tab with your screenshot. `/reload`; compare again | The same points, ranks and events, both times. After a `/reload`, `/azp debug` shows no `bad format` under *Saved data* ([#69](https://github.com/Finland6738/azeroth-prestige/issues/69)); any problem there is worth a report | all, L.3, L.3b |
| ☐ | 3 | Look at the Profile page | Your name **and surname**, level, class and guild are right, and the level is not cut | L.4, D-55, L.3b |
| ☐ | 4 | Do something that gives points (a quest, a flight path, a skill-up), `/reload` at once, look at History. Log out to the character list, log in, look again | The event is there once, every time | L.1, L.2, L.3b |
| ☐ | 5 | With a character you do not care about, or followed by `/azp sim clear`: `/azp celebrate test material`, then fight an easy enemy; during the fight type `/azp sim DEL_BOSS_RAID 5` | The preview plays smoothly. The celebration of the second command waits, and starts after the fight | L.1, L.2 |
| ☐ | 6 | Open the window, drag it around for some seconds, resize it, close it | It follows the pointer without jumps | L.2 |
| ☐ | 7 | `/reload` **during** a fight, then end the fight; open the game's Settings and the addon list by the minimap | Prestige is in both, with no error and no "action blocked" message | L.2 |
| ☐ | 8 | `/azp debug` again, and read the whole report | No name or surname of yours, no name of your characters or of your account and no folder of your computer is in it; where a name would be there is `<name 1>`, `<name 2>` (with no error there may be none). The section *Client* has the `addon:`, `client:` and `locale:` lines, and "(WoW Forever)" can be read | L.4, L.7 |
| ☐ | 9 | `/run error("AzerothPrestige: cannot open D:/Games/file.lua because it is locked")`, then `/azp debug` | Under *Errors*, at the top, the error ends with `cannot open <path> because it is locked`; the game or your error addon still shows it | L.7 |
| ☐ | 10 | Close the game; open the account's `AzerothPrestige.lua` and the copy you made, and look at `["myChars"]` in both | The same characters in both, one entry for each, written `Name-Surname-Forever`: the surname on the Profile page did not change the saved name. An entry `Name-Forever` or `Unknown-Forever` is an old mistake and must have `renamedTo`; the real one must not. No new entry of that kind has appeared since your copy | D-55, L.3, L.3b |

*Optional.* If you group with a player 10 or more levels above you: point at the orange dot of the minimap button. It names that player with the surname (D-55).

*Optional* (L.3b). If you have another character with the same first name, or one with a space or a hyphen in the surname: does it get points? In the report say only the form ("two words", "a hyphen"), not the name.

## What this check cannot say

It needs other people, other clients or luck, so it stays open: a client with realms; a realm or surname that comes late; the chat lockdown and a boss fight; a trial account.

## If the points are different

Close the game, put your two copies back, install the version you had before, and open an issue with step 2 and the report. Your points come back with the files.
