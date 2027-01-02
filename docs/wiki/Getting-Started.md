# Getting Started

*Italiano: [[Primi passi|Getting-Started-it]]*

> **Status: in `v0.3.0`.** The import is active, with the Delver, Pathfinder, Adventurer and Artisan categories. What it reads from the game is **still an assumption**: it has not been checked in the real game. The lists of zones and storylines are still empty, so **explored areas, whole zones, continents and storylines are not imported** in this version. The import runs again for them when a later version fills the lists, and adds only what is new, with a short chat line (see [[Categories]]).

## You installed the addon late? Your past still counts

The first time you log in with a character after installing Azeroth Prestige, the addon imports, **once**, what you did before and the game server can confirm:

- the **quests** you completed (not daily, weekly or other repeatable ones), and the storylines whose quests are all completed;
- your **reputation** standings, from Friendly up;
- the skill points of your **professions**, and a profession at its maximum;
- your **recipes** and **flight paths** (see below);
- the **areas** you explored, whole zones and whole continents;
- your lifetime **honorable kills**, kept for the Vanguard category of a later version.

Everything imported is worth **100% of its points**: a quest done at a low level gives its full points, even though you are now far above it. Nothing imported causes a celebration: you get **one welcome message** in the chat, with how many past activities were imported and the Global Prestige rank you start from. A second line says how to open the window:

> Welcome to Azeroth Prestige! 412 past activities the server confirms were imported; your Global Prestige starts at Copper III.
> Type /prestige or click the minimap button to see your ranks.

If you hid the minimap button, the line names only `/prestige`. A character with nothing to import yet reads *Nothing to import yet: your activities count from now.*

**Never imported**: boss kills, secret places, crafts, repeatable quests, and anything done with or for other players. The server cannot confirm them, so they count only from the moment the addon is installed.

## When it runs

- About **15 seconds after you log in**, and only out of combat and outside dungeons and raids: in combat it waits and goes on afterwards.
- It works in small pieces, a little in each frame, so a character with thousands of quests does not freeze the game.
- If you `/reload` or log out in the middle, the next login finishes the job, and nothing is counted twice.
- A second login imports nothing again: everything already imported is used.
- A quest whose **level** the game does not tell yet is left for later, so that it gives its full points and not the minimum: the addon asks the game for it once at each login, and imports it when the level comes, with a short line in the chat. The same happens to a **profession** the game shows late.
- The game's list of completed quests may also hold **hidden quests**, which it uses as flags and you never see. They have no title, and the addon leaves them out. It does so only when the game has loaded the quest and there is still no title: a real quest the game is slow to load is tried again at a later login.

## Recipes and flight paths

The game shows your recipes only with the **profession window** open, and some flight paths only at a **flight master**. These are imported the first time you open each profession window or each flight map, with a short line in the chat.

## What you can check

`/azp stats` shows your points by category after the import, and `/azp stats <category>` the latest events of one, marked as imported when they come from here (see [[Commands]]). `/azp debug` has a *Backfill* section with the parts already done, the number of imported activities how many quests still wait for their level or title, and the numbers of those left out because they have no title; it holds no character or realm name.
