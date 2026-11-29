# Categories

*Italiano: [[Categorie|Categories-it]]*

> **Status: not active yet.** In `v0.1.0` and in the current development version nothing you do in the game gives points: every category tracker is switched off until a later test version, and none has been tried in the real game. This page describes how each category will count, and grows as the trackers are written.

Points are **Prestige Points** (PP). Every category has its own total and its own rank. A fraction of a point is dropped.

## Rules that hold for every category

- **While boosted you earn nothing.** If a player 10 or more levels above you is carrying you, the points of that moment are zero. A first-time reward earned like that stays used. From level 51 the rule never applies.
- **Content far below your level gives less.** If what you did is 10 or more levels below you, the points based on its level are divided by the difference in levels.
- **No time rewards.** Only what you complete counts.

## Delver: dungeons and raids

**Not active yet.**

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

## Other categories

Vanguard, Pathfinder, Adventurer, Diplomat, Artisan, Merchant and Steward are added here as they are written.
