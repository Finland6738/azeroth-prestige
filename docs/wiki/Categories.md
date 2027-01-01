# Categories

*Italiano: [[Categorie|Categories-it]]*

> **Status: in `v0.3.0`.** Delver, Pathfinder, Adventurer and Artisan are active, together with the [[import of your past|Getting-Started]]. Some rules give no points yet, because the lists of game data that ship with the addon are mostly empty (see *Not yet possible* under each category). What the addon reads from the game is **still an assumption**: it has not been checked in the real game. The other four categories are not counted yet.

Points are **Prestige Points** (PP). Every category has its own total and its own rank. A fraction of a point is dropped.

## Rules that hold for every category

- **While boosted you earn nothing.** If a player 10 or more levels above you is carrying you, the points of that moment are zero. A first-time reward earned like that stays used. From level 51 the rule never applies.
- **Content far below your level gives less.** If what you did is 10 or more levels below you, the points based on its level are divided by the difference in levels.
- **No time rewards.** Only what you complete counts.

## Delver: dungeons and raids

Only **boss fights** and **completing an instance** give points: ordinary enemies give nothing. A repeatable reward is given in full every time.

`L` is the level of the boss; for a clear it is the level of the instance.

| What you do | Points | How often |
|---|---|---|
| Defeat a dungeon boss | L | Every time |
| Defeat a raid boss | L × 2 (10 players), × 2.5 (20), × 3 (40) | Every time (the game's own lockout applies) |
| Defeat a boss for the first time | L × 3 (dungeon), L × 10 (raid) | Once per boss |
| Defeat the final boss (clear) | L × 2 | Every time |
| Defeat **every boss** of the instance in the same run (full clear) | L × 3 | Every time |
| First full clear of an instance | L × 6 | Once per instance |
| First full clear of a raid | 2,000 (10 players), 3,000 (20), 5,000 (40) | Once per raid |
| Defeat a boss after at least 5 failed attempts in the same run | L | Once per boss |

A raid with a size in between counts as the smaller one (25 players count as 20). Rare or event bosses are not needed for a full clear.

**Example.** A level 55 dungeon with 5 bosses, cleared completely by a character of level 50 to 60: 275 for the bosses + 110 for the clear + 165 for the full clear = **550 PP** every time. The first time you also get 825 (the five first defeats) + 330 (the first full clear).

### When a boss counts for you

All of these must be true:

- you are in the dungeon or raid, and the addon saw the fight **start** (if you arrive while it is already going on, that boss does not count);
- you were there for at least **half** of the fight. Only time spent **away** (AFK) is taken from it: being dead, releasing your spirit or being disconnected still counts as being there;
- you are **not AFK** when the boss dies;
- the addon knows the boss's level. If it does not, nothing is recorded, and the first-time reward stays available.

You do not need a group, and everybody who qualifies gets the full points: they are not split.

If you are disconnected, or your spirit is outside the instance, when the boss dies, the addon can still count it if you come back within an hour of the start of the fight, but only where the game keeps a record of the defeated boss (raid lockouts). In most dungeons that kill is lost.

### What a run is

A run is your series of boss fights in one instance. It goes on if you reload the interface, disconnect or step out to repair. A new run starts when you enter another instance or difficulty, when you fight a boss you already defeated in it (the instance was reset), when more than 4 hours pass between two fights, or when a raid lockout changes.

If you miss a boss of the run (you joined late, or you were away), you can still get the clear for the final boss, but not the full clear. If **any** boss of the run was fought while you were boosted, that run gives no points for the clear, the full clear or the raid reward.

### Not yet possible

The list of instances and bosses that ships with the addon is **still empty**: it will be filled from the game itself. Until then a boss counts only if the game tells the addon its level, and clears cannot be recognised.

## Pathfinder: exploration

Everything here counts **once** per character, so running back and forth over a border gives nothing.

| What you do | Points | How often |
|---|---|---|
| Discover a new sub-zone | 25 | Once per area |
| Explore a whole zone | 300 | Once per zone |
| Learn a new flight path | 60 | Once per flight path |
| Reach a hidden place chosen for the addon (a *secret*) | 100 to 500 | Once per secret |
| Explore a whole continent (all its zones) | 2,000 | Once per continent |

While you are boosted these give nothing, and the reward stays used.

### Areas and zones

An area counts at the moment the game tells you that you discovered it, also if you run on across a border or are in a cave with its own map. Walking through an area you had already explored gives nothing (what you explored before is [[imported once|Getting-Started]]). A whole zone is complete when every one of its areas has counted.

### Flight paths

The first time the addon sees the flight map of a continent, it takes note of the flight paths you already know: those are not new discoveries (they come in with the [[import of your past|Getting-Started]]). After that, each new one counts when the addon sees it on that map. On that very first visit, the flight path you have just learned counts only if the map opens within 5 seconds of the game's message.

### Secrets

A secret counts when you stand within a few yards of it: on foot, alive and outside dungeons and raids. Flying over it on a flight path does not count. The addon reads your position once a second only while a secret you have not found is within 500 yards; farther away it looks every 10 seconds on a map that has secrets, and otherwise not at all.

### Not yet possible

- The list of **secrets** that ships with the addon is **empty** until the places are chosen and measured in the game: no secret gives points yet.
- The list of **zones and their areas** is **still empty**: it will be filled from the game itself. Until then single areas count, but no whole zone or continent can be recognised. The areas you explored before installing the addon are not imported yet either: they will be, once, when a version with the list comes.
- **Legacy** rewards are not counted: the addon does not know yet how to read them from the game.

## Adventurer: quests and reputation

Points come only when you **turn a quest in** and when you **reach a new standing** with a faction. Accepting or abandoning a quest gives nothing.

`L` is the level of the quest, not yours.

| What you do | Points | How often |
|---|---|---|
| Turn in a quest | L × 1.5, at least 10 | Once per quest |
| Turn in an elite, group, dungeon or raid quest | Twice that (instead of the normal points, not in addition) | Once per quest |
| Turn in a daily, weekly or repeatable quest | As above | Every time |
| Complete a storyline | 500 to 2,000 | Once per storyline |
| Become Friendly with a faction | 100 | Once per faction |
| Become Honored | 250 | Once per faction |
| Become Revered | 600 | Once per faction |
| Become Exalted | 1,500 | Once per faction |

If the game does not tell the addon the level of a quest, the turn-in is worth the minimum: 10 (20 for an elite one). A quest done before the addon was installed waits for its level instead (see [[Getting Started|Getting-Started]]).

**Example.** A level 40 quest is worth 60, or 120 if it is elite. For a character of level 55 it is 15 levels below, so the 60 become 4. A character of level 30 who turns in a level 30 quest while grouped with a level 45 gets nothing; the level 45, for whom the quest is 15 levels below, gets 3.

### Boost and quests

A quest gives no points if you are boosted when you turn it in, **or** if one of its objectives advanced while you were boosted, even long before. The quest stays used: turning it in again, where the game allows it, gives nothing (a daily or repeatable quest is judged again each time). If you abandon the quest and take it again, its progress starts over, and so does the check.

In the same way, a standing gives no points if you are boosted when you reach it, or if part of the reputation towards it came while you were boosted.

### Reputation

The addon takes note of your standings the first time it sees each faction, and counts what you reach **after** that; the standings you already had are [[imported once|Getting-Started]]. A standing lost and regained does not count twice. The game hides the factions under a closed heading of the reputation list: what you reach with one of them is counted when it shows again, if the addon had already seen it.

### Not yet possible

- The list of **storylines** that ships with the addon is **empty** until it is chosen: no storyline gives points yet. When a version adds them, the storylines you finished before are imported then.
- **Legacy** rewards are not counted: the addon does not know yet how to read them from the game.

## Artisan: professions

This category is about **your own** progress in your professions: skill points, recipes you learn and things you craft. Everything counts once, except crafting a recipe again.

| What you do | Points | How often |
|---|---|---|
| Gain a skill point in a primary profession | 5 | Once per point |
| Gain a skill point in a secondary profession | 3 | Once per point |
| Bring a profession to its maximum (300) | 1,500 | Once per profession |
| Learn a recipe | 10 + the skill it requires / 10 | Once per recipe |
| Learn a rare recipe (from a drop or a reputation) | Five times that (instead of the normal points, not in addition) | Once per recipe |
| Craft a recipe for the first time | 20 | Once per recipe |
| Craft it again | 2, less each time | Limited, see below |

While you are boosted these give nothing, and a reward that counts once stays used.

### Repeated crafts

Crafting again is the only thing in this category with a limit:

- the **same recipe** gives less each time in a day: 2, then 1, then 1, and nothing from the fourth repeat on;
- all your repeated crafts together give at most **100 points a day**.

The day is the realm's calendar day. Skill points, recipes and first crafts have no daily limit.

**Example.** You craft a new recipe six times in a day: 20 for the first one, then 2 + 1 + 1, then nothing: **24 PP**.

### Skill points

The addon takes note of your skill the first time it sees each profession, and counts what you gain **after** that; the points you already had are [[imported once|Getting-Started]]. Temporary or racial bonuses do not count. Each point counts once: if you drop a profession and learn it again, the points you already had give nothing. A profession you learn later counts from its first point, if the addon sees it while it is still at 1.

Gathering, fishing and disenchanting give points only through the skill points.

### Recipes and crafts

The first time you open the window of each profession, the addon takes note of the recipes you already know: those are not new recipes (they come in with the [[import of your past|Getting-Started]]). After that, a new recipe counts when you learn it, or the next time you open the window. Windows showing another player's recipes (a link, a guild member) are ignored.

A craft counts only for a recipe the addon knows: one you learned while it was on, or one it saw in your profession window.

### Not yet possible

- The list of recipes that ships with the addon holds the **Leatherworking** recipes so far, read from the game itself; the other professions will follow. The game does not tell the addon the **skill a recipe requires** or whether it is **rare**, so for now every recipe counts as requiring no skill: 10 points, and none is treated as rare. A recipe counted this way is not counted again later.
- Crafting **for other players** comes in a later version.

## Other categories

Vanguard, Diplomat, Merchant and Steward give no points yet; they are added here as they are written.
