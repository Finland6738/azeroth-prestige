# Trust and Verification

*Italiano: [[Fiducia e verifica|Trust-and-Verification-it]]*

> **Status: not active yet.** The code is in the addon but switched off: no version sends or receives anything, nobody confirms anything, and the Profile page shows "—" for the verified share. It will be switched on with the badges, in a later version. Nothing on this page has been tried in the real game.

Azeroth Prestige has no server. The files of an addon are on your computer, so anybody could change them and give themselves points. The addon cannot prevent that. What it can do is show **how much of a profile somebody or something else confirms**: the **verified share**.

## What counts as verified

| What you did | Verified? |
| --- | --- |
| Quests, reputations, areas and zones, flight paths, skills and recipes | **Yes, always**: the game's own server knows them. It makes no difference whether you did them with the addon or before |
| Bosses and dungeon or raid runs | **Yes, when somebody confirms them**: another player with the addon who was there |
| Bosses without anybody else with the addon, secrets | No |
| Bosses confirmed before the export, in a profile that was [[imported from a text|Backup-and-Restore]] | **Not while it has the mark "imported"**: who writes a text can write the witnesses too |

The verified share is the part of your points that is verified, as a percentage, for each category and for the whole. Playing alone is no fault: a low share takes away **no points and no ranks**. Only the apex ranks, which are not there yet, will ask for a share of 60% in their category.

## How a boss is confirmed

1. Your group kills a boss. Each player with the addon records their own points, as always.
2. A few seconds later, or when the game unlocks the chat after the fight, your addon tells **the group** "I was at this boss". You have nothing to do or click.
3. Who recorded the same boss at the same time writes your name beside it, and you write theirs.

A confirmation says that two players were **there together**. It says nothing of the points, and never changes them. If the game closes before the message leaves, that confirmation is lost and nothing else.

These never count:

- **your own characters**: one of your account cannot confirm another, not even with an old name;
- messages that do not come from your party, raid or instance group.

**One witness covers a fifth of your confirmed events at most** (the first 5 always count). If you always play with the same friend, about 20% of your bosses are verified; with four fixed companions, about 80%.

## Who can check

Who opens your detailed profile sees how many points are verified and up to 10 confirmed events with the name of a witness. Their addon can ask **the witness directly**: the answer comes from that player, so you cannot make it up. Only a yes counts: a witness who is offline, or who installed the addon again, is not held against you.

## What the others learn about you

- Your group: that you were at the boss, which they saw.
- Who opens your detailed profile: up to 10 names of players who confirmed your bosses, with the boss and the time.
- Who asks with the right name, boss and time: whether you were there together.

The last two follow the setting of the **detailed profile**: with that off, no names leave your computer and no question gets an answer. The verified share itself stays visible with your ranks. The setting is in the [[Settings|Settings]], section **Privacy**, which appears when this is switched on; see [[Privacy and Data|Privacy-and-Data]].

The names of the others stay in your saved data, and never appear in the report of `/azp debug`.

## What it cannot do

Two accounts of the same person can confirm each other, and a changed addon can tell any percentage. The limit for each witness and the questions to witnesses make it harder, not impossible. The addon says so rather than promise more.

[[Back to the home page|Home]]
