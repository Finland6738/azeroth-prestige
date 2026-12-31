# L in-game check: the shared library

The foundations of Prestige now come from a shared library ([plan](../roadmap/L-azeroth-lib.md)). **Nothing should look different.** This checklist looks for what was lost on the way. Nothing here has been run in the game yet, and it is written before the code: each step corrects it if needed. The library comes before M4 (the owner's decision of 2026-12-31) and without the corrections of the saved identity (L.3, L.3b, L.5, L.6), which come later: L.8 takes out of this page what belongs to them.

**You need** a development build (step 5 needs `/azp sim`), one client and one character that already has points. **Time:** about 30 minutes. As in [M3](M3.md#warnings-read-these-first), replace names before you post anything.

## Before you install the new version

1. With the old version, `/azp stats` and the History tab: take a screenshot of the points of every category and of the newest events.
2. Close the game and copy the two files `AzerothPrestige.lua` under `<WoW folder>/_forever_/WTF/Account/` (one in `SavedVariables` of the account, one in that of the character). They are your way back.

Then install as in [M1, Install](M1.md#install), with `fetch_libs.py`: there is a new library.

## The check

| Done | Step | Do | Expected result | Proves |
|---|---|---|---|---|
| ☐ | 1 | Log in; `/azp debug` | No Lua error. The sections *Events* and *Timers* say 0 errors | L.1, L.2 |
| ☐ | 2 | Compare `/azp stats` and the History tab with your screenshot. `/reload`; compare again | The same points, ranks and events, both times. In the report, the section *Saved data* shows no `bad format` | L.3, L.5 |
| ☐ | 3 | Look at the Profile page | Your name **and surname**, level, class and guild are right, and the level is not cut | L.4, D-55 |
| ☐ | 4 | Do something that gives points (a quest, a flight path, a skill-up), `/reload` at once, look at History. Log out to the character list, log in, look again | The event is there once, every time | L.5 |
| ☐ | 5 | With a character you do not care about, or followed by `/azp sim clear`: `/azp celebrate test material`, then fight an easy enemy; during the fight type `/azp sim DEL_BOSS_RAID 5` | The preview plays smoothly. The celebration of the second command waits, and starts after the fight | L.2, L.6 |
| ☐ | 6 | Open the window, drag it around for some seconds, resize it, close it | It follows the pointer without jumps | L.2 |
| ☐ | 7 | `/reload` **during** a fight, then end the fight; open the game's Settings and the addon list by the minimap | Prestige is in both, with no error and no "action blocked" message | L.2 |
| ☐ | 8 | `/azp debug` again, and read the whole report | No name or surname of yours, no name of your characters or of your account and no folder of your computer is in it; where a name would be there is `<name 1>`, `<name 2>` (with no error there may be none). The section *Client* has the `addon:`, `client:` and `locale:` lines, and "(WoW Forever)" can be read | L.4, L.7 |
| ☐ | 9 | `/run error("AzerothPrestige: cannot open D:/Games/file.lua because it is locked")`, then `/azp debug` | Under *Errors*, at the top, the error ends with `cannot open <path> because it is locked`; the game or your error addon still shows it | L.7 |
| ☐ | 10 | Close the game; look in the account's `AzerothPrestige.lua` at `["myChars"]` | One entry for each of your characters, `Name-Surname-Forever`. An entry `Name-Forever` or `Unknown-Forever` is an old mistake and must have `renamedTo`; your real one must not | L.3, L.5 |

*Optional.* If you group with a player 10 or more levels above you: point at the orange dot of the minimap button. It names that player with the surname (D-55).

*Optional.* Another character that has the same first name, or a surname with a space or a hyphen: does it get points? Tell us only the form (for example "surname with a hyphen"), not the name.

## What this check cannot say

It needs other people, other clients or luck, so it stays open: a client with realms; a realm or surname that comes late; the chat lockdown and a boss fight; a trial account.

## If the points are different

Close the game, put your two copies back, install the version you had before, and open an issue with step 2 and the report. Your points come back with the files.
