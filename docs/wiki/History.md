# History

*Italiano: [[Cronologia|History-it]]*

![The History tab: filters and a table of events, one of them struck through with its reason](../specs/mockups/img/ap-history-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

> **Status: not released and switched off.** The History tab is part of the window being built (milestone M3): you will not see it in `v0.1.0` or in the current development version. Nothing has been tried in the real game.

The **History** tab of the window (see [[Interface Tour|Interface-Tour]]) lists what **your own character** has recorded, the newest first.

## The list

Each row shows:

- **When**: date and time;
- **Category**: the emblem and short name of the [[category|Categories]];
- **Activity**: what you did, with the boss, quest, zone or recipe when it is known. When the game does not give its name, you see its number;
- **PP**: the Prestige points it gave;
- **Status**: empty for an ordinary event, *Imported* for a past activity imported at the first start, or why it gave nothing.

**Point at a row** to read how that activity works: whether it counts only once, its daily or weekly limit, and whether it is worth less when repeated or below your level.

Click a column title to sort the list by it; click again to reverse the order. The list remembers your choice.

## Filters

At the top, **All** or one category (only the categories that are counted have a button). **Show voided** hides or shows the events that gave nothing. On the right, the number of events listed. The filters are remembered for each character.

## Events that gave no points

Their text is **struck through**, their points are 0 and **Status** says why:

| Status | Meaning |
|---|---|
| Boost: in your group | a group member was 10 or more levels above you |
| Boost: help in a fight | a much higher level player was fighting at your side |
| Boost: tanked for you | your target was attacking a much higher level player |
| Boost: buff or heal | a much higher level player buffed or healed you in combat |
| Boost: trade | a much higher level player gave you items or gold in a trade |
| Your own character | the other player was one of your own characters |
| Points limit | the points limit of the day or week was reached |
| Count limit | the number of times that count was reached |
| Switched off | the activity was switched off |
| Unknown rule, No points | the version of the addon cannot score the event |

With **high contrast** on (see [[Settings]]) their activity also starts with *VOIDED*.

Point at the row to read the full reason and its code (for example `BOOST:G` or `ALT`). A one-time activity that was voided, such as a discovery, **cannot be earned again**: see [[Categories]].

## Old events

To stay small, the addon keeps old events only as **totals**. They are at the **end of the list**, one row for each activity: how many events, until which date and how many points. The category filter applies to them too.

[[Back to the home page|Home]]
