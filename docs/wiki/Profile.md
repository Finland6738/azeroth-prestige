# Profile

*Italiano: [[Profilo|Profile-it]]*

![The window of the addon on the Profile tab: the Global badge on the left and a card for each of the eight categories](../specs/mockups/img/ap-window-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

> **Status: not released and switched off.** The Profile tab is part of the window being built (milestone M3): you will not see it in `v0.1.0` or in the current development version. Nothing has been tried in the real game.

The **Profile** tab of the window (see [[Interface Tour|Interface-Tour]]) shows **your own character**. Other players' profiles arrive later. It has three pages: **Overview**, **Titles** and **Statistics**.

## Overview

On the left:

- your name, level, race, class and guild;
- your **Global** badge with its rank and division, your Global Prestige points (**GP**) and the bar to the next division;
- the **verified share** (vr) and your **apex ranks and seals**: they show "—" until the features that fill them exist.

On the right, a card for each of the 8 [[categories|Categories]]: its badge, your rank and division with the dot of the rank's family, your points (**PP**), the bar and the points still missing for the next division. Point at a card to read what the category measures. The categories that are not counted yet (Vanguard, Diplomat, Merchant and Steward) are dimmed and cannot be opened.

## The details of a category

![The details of a category: rank, points, the timeline of the divisions and the apex card](../specs/mockups/img/ap-profile-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

**Click a category** to open its details in place of the overview; **Overview**, at the top left, takes you back. You see:

- your rank, its family, your total points, and what is still missing for the **next division** and for the **next rank**;
- the **timeline**: the two divisions to come with the points they ask, your current one, and all those below it with the **date** you reached them. A date written *by 2026-10-01* means you reached that division on that day or earlier: old activities are kept only as totals. A "—" means the date is not known;
- **leaderboard and apex**: the points still missing for the next apex threshold. The leaderboard position, the position in the apex band and the title roll stay empty for now.

Reaching an apex threshold does not give you the apex rank: apex ranks have limited seats and arrive with a later update.

## Titles

The roll of every apex title you have held, with its dates. It is **empty** until apex ranks exist.

## Statistics

- **Where your points come from**: how your points are shared among the categories.
- **A table** of the activities that counted: how many times, how many points and the last time. Click a column title to sort it. Activities that gave no points, for example while boosted, are not counted. In the totals of old activities, the few that gave nothing may be counted among the others.
- **Best weeks**: the 5 weeks with the most points, with the main category of each. A week starts on Monday. Activities imported from your past and activities old enough to be kept only as totals (about 30 days) are left out.

[[Back to the home page|Home]]
