# Azeroth Prestige

*Italiano: [[Azeroth Prestige|Home-it]]*

![Azeroth Prestige logo](../../assets/logo-source.png)

![The window of the addon on the Profile tab: the Global badge on the left and a card for each of the eight categories](../specs/mockups/img/ap-window-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

**Prestige ranks, badges and leaderboards for World of Warcraft: Forever.** Azeroth Prestige rewards what you complete in the game with **Prestige Points** in eight categories, and shows your rank as a badge to the other players who run the addon.

> **Status: `v0.3.0`, a test version: the window, the celebrations and four categories.** It counts Delver, Pathfinder, Adventurer and Artisan, imports your past once, and has the window (Profile, History, Settings), the minimap button and the celebrations. The game data it ships is mostly empty, so several rules give no points yet (see [[Categories]]). The in-game checks of this version have not been run: what the addon reads from the game is still an assumption, and the window and the celebrations have not been checked in the real game. There is no `v0.2.0`. This manual grows with every milestone: each page arrives with the feature it describes. The plan is in the [roadmap](https://github.com/Finland6738/azeroth-prestige/blob/main/ROADMAP.md).

## What it will do

- **Eight categories**: Vanguard (PvP), Delver (dungeons and raids), Pathfinder (exploration), Adventurer (quests and reputation), Diplomat (helping and mentoring), Artisan (professions), Merchant (trade), Steward (events and guilds). A ninth progression, **Global Prestige**, sums them with a bonus for variety.
- **A ladder of 35 ranks in five families.** The first four families hold **26 material ranks**, each with the divisions IV (entry) to I (top), and they are permanent: they never go down.
  - *Forge Origins*: Wood, Bone, Stone, Copper, Tin, Bronze, Iron, Steel;
  - *Noble and Arcane Metals*: Silver, Gold, Platinum, Mithril, Truesilver, Dark Iron, Thorium;
  - *Crystal Hearts*: Topaz, Amethyst, Sapphire, Emerald, Ruby, Diamond, Obsidian;
  - *Mythic Alloys*: Arcanite, Orichalcum, Elementium, Dragonite.
- **Nine apex ranks** in the fifth family, *Eternal Ascension*: Challenger, Master, Grandmaster, Ascendant, Aspect, Keeper, Titan, Celestial and **Legend**. They have no divisions; each has a points threshold and **at most 100 seats** per category, assigned again at every weekly reset. A seat can be lost to others, but every title you held stays in your roll with its dates.
- **Badges** on nameplates, tooltips, unit frames and chat, a **profile** at three levels, a **history** of every point, **leaderboards** and the **Hall of Prestige**.
- **Celebrations** when you rank up, never during combat, a boss or a conversation with an NPC.

## What it will never do

- Give a gameplay advantage, or let anyone filter groups by rank: it measures commitment and variety, not skill.
- Count time spent: only completed activities count.
- Count interactions between your own characters, or points earned while a player 10 or more levels above you carries you.
- Send anything outside the game. There is no server: data travels between players with the addon, and the leaderboards show what that network knows.

## Languages

The addon speaks **English** (the default) and **Italian**, and more languages can be added later. This manual is in both: every page has an Italian twin.

## More

- [[Installation]]
- [[Getting Started|Getting-Started]]
- [[Commands]]
- [[Categories]]
- [[Interface Tour|Interface-Tour]]
- [[Profile|Profile]]
- [[Trust and Verification|Trust-and-Verification]]
- [[History|History]]
- [[Settings]]
- [[Celebrations]]
- [[Badges]]
- [[About and credits|About]]
