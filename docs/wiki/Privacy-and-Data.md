# Privacy and Data

*Italiano: [[Privacy e dati|Privacy-and-Data-it]]*

> **Status: not active yet.** The network is in the addon but switched off: no version sends or receives anything. The settings and the command on this page appear when it is switched on, in a later version. Nothing on this page has been tried in the real game.

The addon has no server. What other players know about you is what your own copy sends them, **under your character's name**.

## What leaves your computer

| What | To whom | Can you turn it off? |
|---|---|---|
| Your ranks, your Global points, the category your [[badge|Badges]] shows, how much of your record is [[verified|Trust-and-Verification]], the addon version | Your guild, your group and the channel of the realm, in a short message | The realm channel, yes. The badge itself, no |
| Level, class, race, faction, guild, points in each category, when you started using the addon, whether you [[imported your data|Backup-and-Restore]] (not when, nor how many points) | Whoever opens your profile | No |
| How often you did each activity, your last 40 events (the day, not the hour), your best weeks, who confirmed your events (up to 10, with the boss, date and time) | Whoever opens your profile | Yes: **Share your detailed profile** |
| The names of your other characters | Whoever opens your profile | Off at first. You turn them on one by one |
| A short "I was there" when you defeat a boss | Your group | No |
| Whether you were at a boss with somebody | Only who asks with the right name, boss and time | Yes: with the detailed profile off, no question gets an answer |

When **you** open another player's profile, your game asks them for it, and asks up to 3 of the witnesses they name whether they were there.

## What never leaves

Your account or BattleTag, how long you have played, the id the addon gives each of your characters, your other characters unless you show them, gold, prices, trades, auctions, duel opponents, where you are, your settings.

## What stays with others

What has left stays on the computers of the players who got it. There is **no command to make them forget it**: switching something off stops what is sent from then on.

## Your choices

They are in the [[Settings|Settings]], and each one applies **at once**:

- **Realm channel:** when off, only your guild and your group receive your badge. Other players no longer do (what they already have may stay), and you receive the badges of your guild and group only.
- **Share your detailed profile:** when off, who opens your profile sees your rank, points and character only.
- **Show my characters as alts:** one switch for each of your characters, all off at first. A character is named only when **it and the one you are playing** are both on, and only with the detailed profile shared.

Nobody can hide their own badge: a rank is like a licence, and who runs the addon shows it.

The command `/azp privacy` writes in the chat what leaves your computer with the choices as they are now.

## Trial accounts

A trial account cannot send addon messages. Your points are counted, but nobody sees your badge and you cannot ask for other players' profiles. You can still see their badges. The addon says so once when you log in.

## What is kept of other players

The addon saves what it receives of others in your saved variables, to show their badges and profiles. Old and little used entries are removed on their own. The report of `/azp debug` holds no names.

## The text of `/azp export`

It is made only when you ask for it and goes nowhere by itself: it is in a window, for you to copy. It holds your character's name, its history and the names of players who confirmed your bosses. See [[Backup and Restore|Backup-and-Restore]].

[[Back to the home page|Home]]
