# Backup and Restore

*Italiano: [[Copia e ripristino|Backup-and-Restore-it]]*

> **Status: new, not in a release yet.** Nothing on this page has been tried in the real game.

The game keeps your points in a file on your computer. If that file is lost (a new computer, a crash, a game installed again), your points are lost with it: the addon has no server to ask. So you can **copy the history of a character as text**, keep it where you like, and put it back later.

## Make a copy: `/azp export`

1. Out of combat, type `/azp export`. A window opens and the text appears, already selected. A long history takes a few seconds.
2. Press **Ctrl+C**, paste it into a file on your computer and save it. Notepad is fine.
3. Keep the file **somewhere other than the game's folder**: another disk, a USB stick, your cloud storage.

One text is one character. Do it again now and then: a copy holds what you had on that day. After a month or so without one, what you lose is that month.

**What is in it:** your points, highest ranks, history and the time played, with the character's name. It also holds **the names of players who confirmed your bosses**, so think before you give it to somebody. Your settings, your other characters and the profiles of other players are not in it.

## Put it back: `/azp import`

1. Log in with **the same character** and type `/azp import`.
2. Paste the whole text with **Ctrl+V** and press **Check**.
3. The addon says what would change: whose text it is and of when, your points now and after, how many events are added. **Nothing has changed yet.**
4. Press **Import**, or **Cancel**.

Your points never go down with an import. What you earned after losing the file stays and is added to the old history. If you still have your data, only what is missing is added. The same text twice adds nothing. Ranks that come back are not celebrated again.

## Changed your mind: `/azp import undo`

For **7 days** after an import you can go back to the data of before. What you earned since the import stays; the points and ranks that came with the text go away. Only the last import can be undone.

## When a text is refused

A refused text changes nothing, and the window says why. The most common reasons:

| The addon says | What to do |
|---|---|
| The text is incomplete | Copy it again from your file, from the first character to the last |
| The text was changed after the export | Use the original: even one changed character is enough |
| This text belongs to another character | Log in with the character of the text. **If you lost the data and then changed name or realm, the text cannot be put back** |
| This text belongs to a deleted character with the same name | A new character does not take the points of an old one |
| This character is younger than the one of the text | The same: it has a lower level or less time played |
| You already have everything in this text | Nothing is missing |
| This text comes from a newer version | Update the addon |

Events older than about a month are kept only as totals. If you still have your data and paste an old text of the same history, the addon cannot tell whether its old events were already counted: it leaves them out and says how many.

## The mark "imported"

Imported points **count** for your ranks. Other players who open your profile read *They imported their data from a text.* (From when the [[network|Privacy-and-Data]] is switched on: today nothing is sent.) It is not an accusation: it says where the points come from. While the mark is there, bosses that others confirmed before the export count as not [[verified|Trust-and-Verification]].

Undoing the import takes the mark off. In a later version it will also go when other players confirm that they had already seen the same points.

## What the check code is worth

The text ends with a check code. It finds a text that was **cut or changed by mistake**, or by hand without much effort. It is **not a seal**: the addon's code is public, so who knows how to program can change the points and work out the code again. That is why the others see the mark.

[[Back to the home page|Home]]
