# Commands

*Italiano: [[Comandi|Commands-it]]*

> **Status: `v0.3.0`, a test version.** These commands have not been checked in the real game for this version.

Type the commands in the chat. `/azp` and `/prestige` are the same command, with one difference: `/prestige` **alone** opens and closes the [[window|Interface-Tour]], while `/azp` alone lists the commands. With words after them they do the same.

| Command | What it does |
|---|---|
| `/azp` | The list of commands |
| `/azp help` | The list of commands |
| `/prestige` | Opens or closes the window |
| `/azp stats` | Your points and ranks |
| `/azp stats <category>` | One category with its latest events, for example `/azp stats delver` |
| `/azp debug` | A report to copy into a bug report |
| `/azp export` | This character's points and history as a text, to copy and keep (new, not in a release yet: see [[Backup and Restore|Backup-and-Restore]]) |
| `/azp import` | Puts an exported text back: paste it, see what would change, say yes |
| `/azp import undo` | Goes back to before the last import, for 7 days |
| `/azp celebrate test <level>` | A preview of a celebration |
| `/azp privacy` | What leaves your computer (**not active yet**: it appears with the network, see [[Privacy and Data|Privacy-and-Data]]) |

A command that does not exist answers with a short message that points to `/azp help`. Capital letters make no difference (`/azp HELP` works).

## Your points: `/azp stats`

For each of the eight categories it shows your rank and division, your Prestige Points (PP) and how many are missing for the next division. A category the addon does not count yet says *not counted yet*. Then it shows your **Global Prestige**, with the number of categories at Silver IV or above (each one raises it), and how many events your character has recorded, with the approximate size of the saved data.

The names of categories and ranks are in English in every language. The ladder has 26 material ranks from Wood to Dragonite, each with four divisions (see [[Home]]); Silver IV starts at 7 270 PP.

`v0.1.0` had an older ladder of 22 tiers. Data saved by it moves to the new ladder at the first login: your points stay the same, the highest rank saved for each category never goes down, and `/azp stats` shows the rank your points reach on the new ladder.

Delver, Pathfinder, Adventurer and Artisan give points (see [[Categories]]) and your past is [[imported once|Getting-Started]]. The other four categories give no points yet.

## One category: `/azp stats <category>`

Write the category's name or its three letters: `/azp stats delver` and `/azp stats DEL` are the same. The letters are VAN, DEL, PAT, ADV, DIP, ART, MER and STE. It shows:

- the category's rank, division and points, and how many points are missing for the next division;
- its **latest five events**, newest first: how long ago, the name of the activity, the same as in the [[History]] (for example *Dungeon boss defeated*), and the points. An event worth 0 points says why. An event that came with the import says *imported*, and its time is the time of the import.

Events older than about a month are kept only as totals, so they are not listed. A name the addon does not know answers with the list of the categories.

## Reporting a problem: `/azp debug`

It opens a window with a technical report, already selected: press **Ctrl+C** to copy it, then paste it into your bug report. **Esc** closes the window. The report says the addon and game versions, the latest errors, the language and the state of the addon. It holds **no character names, no realm names and no folders** of your computer: where a name would be, you read `<name 1>`, `<name 2>`, the same number for the same name. It is always in English. If the window cannot open, the first 30 lines of the report are printed in the chat, and a last line says how many were left out: type `/reload` and try again.

### When the saved data cannot be loaded

If an error stops the addon while it loads your saved data, a line in the chat says so. In that session nothing is counted and your saved data is not touched: what you had is still there. Type `/reload` to try again. If the line comes back, `/azp debug` still works: copy the report into a bug report. Every other command answers with the same line.

## Previewing the celebrations: `/azp celebrate test <level>`

It shows a celebration without waiting for a promotion: the level is `division`, `material`, `family`, `apex`, `legend` or `demotion`. See [[Celebrations]].

## Development builds only: `/azp sim`, `/azp export content`, `/azp where`

These commands exist only for whoever develops the addon, in a copy installed from the source code. In a released version each one answers that the command is only for development builds, and its code is not even in the released files.

| Command | What it does |
|---|---|
| `/azp sim <rule> [n]` | Adds `n` made-up events (1 to 50, 1 if you leave it out) of a rule, for example `/azp sim DEL_BOSS 5` |
| `/azp sim clear` | Removes every made-up event and recalculates the points |

Made-up events count in your own points, so the screens can be tried, but they are never trusted and never sent to other players. They follow the same rules as real events: if you are boosted they give 0 points, and the answer says why.

| Command | What it does |
|---|---|
| `/azp export content` | Reads from the game the dungeons and raids with their bosses and levels, the bosses you have killed with this copy, the zones with their areas, the flight paths you know and your professions, and writes it all as text into a window like the one of `/azp debug` |
| `/azp export content <part>` | Only one part: `encounters`, `observed` (the bosses you have killed), `zones` or `recipes` (the recipes of the profession window you have open) |
| `/azp export cancel` | Stops an export that is running |
| `/azp where` | Your map, your position on it, the explored areas there and a ready line for the table of secrets |

The zones take a minute or more; the game stays smooth, and the chat shows the progress every 10 seconds. Its text starts with `AZP-CONTENT` and ends with `END`: copy it with **Ctrl+C** and paste it whole, unchanged, into an issue on GitHub. The project turns it into the tables of dungeons, zones and recipes that give the points of clears, whole zones and rare recipes; nothing is taken from websites. It holds no character, guild or realm names.

Each part comes from the right character:

- `encounters`: from any character, because it is the same for all. On WoW Forever the game gives no list of bosses, so this part is empty and the bosses come from `observed`.
- `observed`: a development copy notes every boss you finish in a dungeon or raid, with any character of the account, and says so in the chat at each kill. Kill **every boss of a dungeon in one run**: the longest run gives the list of its bosses and its final boss.
- `zones`: it lists only the areas the exporting character has explored. A zone counts only when **two characters** have explored all its areas, and next to the export of a **new character** (level 1), which shows what the game marks as explored from the start. Export zones from a new character and from at least two characters that have explored a lot. Each export carries a random number for its character and its level, never a name. The chat says when a character has explored too little.
- `recipes`: from each character with professions, once for each profession, with its window open.

Put all the blocks in the same issue: they are merged. The [M2 checklist](https://github.com/Finland6738/azeroth-prestige/blob/main/docs/checklists/M2.md#the-content-export-once) says how to paste it.

## Language

The answers are in the language of your game client: **Italian** on an Italian client, **English** on any other.

## See also

- [[Installation]]

[[Back to the home page|Home]]
