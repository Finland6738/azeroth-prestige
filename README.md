# Azeroth Prestige

<img src="assets/logo-source.png" alt="Azeroth Prestige logo" width="160" align="right">

**Prestige ranks, badges and leaderboards for World of Warcraft: Forever.** Azeroth Prestige rewards what you **complete** in the game (a boss, a dungeon, a quest, a battleground, a discovery, a recipe, an event you organised) with **Prestige Points** in **eight categories**. Points raise you through **26 material ranks** in four families (Wood to Dragonite, each with divisions IV to I) and then to **nine apex ranks** (Challenger to Legend) with at most **100 seats each**, won back every week. Your rank shows as a **badge** to the other players who run the addon, on nameplates, tooltips, unit frames and chat, with a profile, a history and leaderboards.

> **Status: `v0.3.0`, a test version: the window, the celebrations and four categories.** The release holds milestones **M1** to **M3** (M2 and M3 are released together; there is no `v0.2.0`): the ladder, the ledger, the scoring and anti-boost rules and the commands; the categories **Delver, Pathfinder, Adventurer and Artisan**, with the one-time import of what a character did before; the **window** with profile, history and settings, the minimap button and the **celebrations**, in English and Italian. The game data it ships is **mostly empty**, so dungeon and raid clears, whole zones and continents, secrets, storylines and rare recipes give **no points yet** (details in the [changelog](CHANGELOG.md)). The other four categories, badges shown to other players and leaderboards come later. The [in-game checklists](docs/checklists/README.md) of M2 and M3 have **not been run**: what the addon reads from the game is **still an assumption**, and the window and the celebrations have not been checked in the real client. Downloads are on the [Releases page](https://github.com/Finland6738/azeroth-prestige/releases); what comes next is in the [roadmap](ROADMAP.md).

[Italiano](README.it.md) · [Roadmap](ROADMAP.md) · [Specification (Italian)](docs/specs/README.md) · [Decisions](docs/adr/README.md) · [User manual](docs/wiki/Home.md) ([Italiano](docs/wiki/Home-it.md))

## A look at the interface

The window and the celebrations are new in `v0.3.0` (milestone M3). These are **design previews, not screenshots**, drawn by `tools/make_mockups.py` from the addon's own texts, colours and media, with invented data ([ADR 0014](docs/adr/0014-design-previews-original-art-invented-data.md)).

|  |  |
|---|---|
| ![The window, Profile overview](docs/specs/mockups/img/ap-window-en.webp) | ![The details of a category](docs/specs/mockups/img/ap-profile-en.webp) |
| ![The History tab](docs/specs/mockups/img/ap-history-en.webp) | ![The settings](docs/specs/mockups/img/ap-settings-en.webp) |
| ![The panel of a new material](docs/specs/mockups/img/ap-celebration-panel-en.webp) | ![The apex cinematic](docs/specs/mockups/img/ap-celebration-cinematic-en.webp) |

## The eight categories

| Category | What it rewards |
|---|---|
| **Vanguard** | Battlegrounds, killing blows, honorable kills, world PvP, duels |
| **Delver** | Dungeon and raid bosses, clears and full clears, first kills |
| **Pathfinder** | Sub-zones, whole zones, flight paths, curated secrets |
| **Adventurer** | Quests, storylines, reputation standings |
| **Diplomat** | Helping lower-level players, mentoring, commendations, social and RP events |
| **Artisan** | Profession skill, recipes, crafting for others |
| **Merchant** | Auction sales to distinct buyers, trades, variety of goods |
| **Steward** | Organising events, recruiting, running a guild, leading groups |

A ninth progression, **Global Prestige**, sums the eight with a bonus for variety (up to +40%).

## Principles

- **Recognition, not power.** Cosmetic only: no gameplay advantage, no rank requirement for groups, no filter by rank.
- **Completions, not hours.** Time spent gives nothing by itself; main activities count in full every time, and only actions farmable in seconds (duels, crafts, trades, commendations) have limits.
- **Never taken away.** Points and tiers never go down; an apex seat can be lost to others, but every title stays in your roll with its dates.
- **Fair play.** No points between characters of the same account, and no points while a player 10 or more levels above you carries you.
- **Honest about its limits.** No server: data travels **peer to peer** between players with the addon, leaderboards show what the network knows, and every profile shows how much of it is verified by witnesses.

## Keep a copy of your history

`/azp export` gives a character's points and history as a text to keep; `/azp import` puts it back if the game loses the saved file, after showing what would change, and `/azp import undo` goes back for 7 days. Imported points count and are marked as imported for the others. New on `main`, not in a release and not tried in the game yet ([manual](docs/wiki/Backup-and-Restore.md)).

## Languages

The interface is multilingual: **English** by default and **Italian**, one file per language, more can be added without code ([ADR 0010](docs/adr/0010-interface-and-documentation-languages.md)). The user manual is in English and Italian.

## For developers

- [CONTRIBUTING](CONTRIBUTING.md) explains the checks, the tests and the git flow; [CLAUDE.md](CLAUDE.md) holds the instructions for development sessions.
- The addon targets **WoW Forever, Interface 16001**, and is tested offline in Lua 5.1 on a mock client ([ADR 0011](docs/adr/0011-offline-tests-with-lupa-and-a-mock-client.md)).
- It reuses the foundations of the owner's other addons, Azeroth Accord and Azeroth Unspoken ([ADR 0013](docs/adr/0013-reuse-azeroth-accord-and-unspoken-foundations.md)), and exposes a read-only public API for other addons ([ADR 0019](docs/adr/0019-integrations-public-api-only.md)).

## Licence

The code is under the **GNU GPL v3.0 or later**; the documentation under **CC BY 4.0**; the logo, badges, emblems and sounds are **all rights reserved** with permitted uses. Details: [LICENSING.md](LICENSING.md).

Azeroth Prestige is an unofficial fan project, not affiliated with or endorsed by Blizzard Entertainment. World of Warcraft and Azeroth are trademarks of Blizzard Entertainment, Inc.
