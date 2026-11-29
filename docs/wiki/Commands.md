# Commands

*Italiano: [[Comandi|Commands-it]]*

> **Status: `v0.1.0`, a first test version: commands only, no window yet.** This page describes the current development version, where `/azp stats` also takes a category and four categories give points; neither is released yet, and nothing has been tried in the real game.

Type the commands in the chat. `/azp` and `/prestige` are the same command: use the one you prefer.

| Command | What it does |
|---|---|
| `/azp` | The list of commands |
| `/azp help` | The list of commands |
| `/azp stats` | Your points and ranks |
| `/azp stats <category>` | One category with its latest events, for example `/azp stats delver` |
| `/azp debug` | A report to copy into a bug report |

A command that does not exist answers with a short message that points to `/azp help`. Capital letters make no difference (`/azp HELP` works).

## Your points: `/azp stats`

For each of the eight categories it shows your tier and division, your Prestige Points (PP) and how many are missing for the next division. Then it shows your **Global Prestige**, with the number of categories at Silver IV or above (each one raises it), and how many events your character has recorded, with the approximate size of the saved data.

The names of categories and tiers are in English in every language.

In the development version, Delver, Pathfinder, Adventurer and Artisan give points (see [[Categories]]) and your past is [[imported once|Getting-Started]]. In the released `v0.1.0` nothing you do in the game gives points yet.

## One category: `/azp stats <category>`

Write the category's name or its three letters: `/azp stats delver` and `/azp stats DEL` are the same. The letters are VAN, DEL, PAT, ADV, DIP, ART, MER and STE. It shows:

- the category's tier, division and points, and how many points are missing for the next division;
- its **latest five events**, newest first: how long ago, the code of the activity (for example `DEL_BOSS`, a dungeon boss) and the points. An event worth 0 points says why. An event that came with the import says *imported*, and its time is the time of the import.

Events older than about a month are kept only as totals, so they are not listed. A name the addon does not know answers with the list of the categories.

## Reporting a problem: `/azp debug`

It opens a window with a technical report, already selected: press **Ctrl+C** to copy it, then paste it into your bug report. **Esc** closes the window. The report says the addon and game versions, the language, the state of the addon and its latest errors. It holds **no character names, no realm names and no folders** of your computer. It is always in English. If the window cannot open, the report is printed in the chat.

## Development builds only: `/azp sim`

`/azp sim` exists only for whoever develops the addon, in a copy installed from the source code. In a released version it answers that the command is only for development builds.

| Command | What it does |
|---|---|
| `/azp sim <rule> [n]` | Adds `n` made-up events (1 to 50, 1 if you leave it out) of a rule, for example `/azp sim DEL_BOSS 5` |
| `/azp sim clear` | Removes every made-up event and recalculates the points |

Made-up events count in your own points, so the screens can be tried, but they are never trusted and never sent to other players. They follow the same rules as real events: if you are boosted they give 0 points, and the answer says why.

## Language

The answers are in the language of your game client: **Italian** on an Italian client, **English** on any other.

## See also

- [[Installation]]

[[Back to the home page|Home]]
