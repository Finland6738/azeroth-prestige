# Settings

*Italiano: [[Impostazioni|Settings-it]]*

![Settings, page General: the Appearance card and the start of the Celebrations card](../specs/mockups/img/ap-settings-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

> **Status: new in `v0.3.0`.** The settings have not been checked in the real game yet.

## Where they are

- In the window of the addon: `/prestige`, tab **Settings**, page **General** (a right click on the minimap button opens it directly; see [[Interface Tour|Interface-Tour]]).
- In the **game's own Settings window**, in the AddOns list, under *Azeroth Prestige*, with the pages **General** and **About**.

Both show the same settings. Every choice applies **at once**, without reloading the interface. Settings are saved for your whole account.

## Appearance

| Setting | Choices | At first |
|---|---|---|
| Theme | Prestige, Nebula, Aurora | Prestige |
| Font | Addon font, Game font | Addon font |
| Animations | on, off | on |
| Glow effects | on, off | on |
| Minimap button | shown, hidden | shown |

If a text does not change at once after you change the font, it will when you restart the game.

## Celebrations

These choices are for the [[Celebrations]].

| Setting | What it does | At first |
|---|---|---|
| Duration | 3 to 15 seconds, in steps of half a second. It makes the material, family and apex celebrations and the demotion shorter or longer **in proportion**: at 15 seconds they last twice as long as at 7.5. The division notice always lasts 2 seconds | 7.5 s |
| Skip with ESC | after 2 seconds ESC closes a celebration | on |
| Wait for the end of | a celebration waits while one of these lasts: boss encounter, NPC windows, game windows, open world map, flights, ships and zeppelins, cinematics, death or ghost form | all on |
| Preview | choose a level and press **Try**: the same as `/azp celebrate test <level>` (see [[Celebrations]]) | |

**Combat** and **loading screens** are always waited for and cannot be switched off: ESC cannot work in combat, and a loading screen hides the interface.

## Sounds

No sound file ships yet, so the celebrations are silent whatever you choose here.

| Setting | Choices | At first |
|---|---|---|
| Celebration sounds | on, off | on |
| Audio channel | Master, SFX, Dialog (the volume is the one of that channel in the game's options) | SFX |
| Sound set | Discreet, Epic | Discreet |
| Apex fanfare | on, off | on |

## Accessibility

- **High contrast** (off at first): stronger secondary texts and borders, thicker progress bars, the high contrast version of the badges, and *VOIDED* written on the events that gave no points in [[History|History]].
- **Reduce effects** (off at first): celebrations without particles, flashes, shakes and shock waves. Their timing stays the same.

## Badge, Network and Privacy

> **Not active yet.** These three sections appear when the network and the badges are switched on, in a later version. No version shows them today, and nothing is sent.

**Badge** is about the [[Badges]]:

| Setting | Choices | At first |
|---|---|---|
| Badges of other players | Global and category, Global only, None, or one category for everybody | Global and category |
| On nameplates, On target and focus, On group and raid frames, In chat messages | on, off | all on |
| Size | 75% to 175% | 100% |
| Place on nameplates | Above, Left, Right | Above |
| Opacity | 30% to 100% | 100% |
| Category shown (your own badge) | The highest rank, or one of the 8 categories. Saved for each character | The highest rank |

Other players always see your badge: none of these hides it.

**Network**:

| Setting | What it does | At first |
|---|---|---|
| Realm channel | When off, only your guild and your group receive your badge, and you receive theirs only | on |
| Traffic | **Low**: your badge is announced half as often, and nothing is asked of other players until you open a profile. Others can then ask for your profile only part of the time | Normal |

A trial account reads here that it cannot send anything.

**Privacy** (see [[Privacy and Data|Privacy-and-Data]]):

| Setting | What it does | At first |
|---|---|---|
| Share your detailed profile | Who opens your profile also sees your activities, events, weeks and who confirmed your events | on |
| Show my characters as alts | One switch for each of your characters. A character is named only when it and the one you are playing are both on | all off |
| What leaves my computer | The same as `/azp privacy` | |

## Debug

- **Log level** (Warnings at first): which lines of the addon's log the diagnostic report lists, from this level up. *Information* and *Everything* list more of them.
- **Statistics** is the same as `/azp stats`, **Diagnostics** the same as `/azp debug` (see [[Commands]]).

## If the controls are locked

If the saved data comes from a newer version of the addon, it is only read: the settings are shown but cannot be changed, and a line says so.

[[Back to the home page|Home]]
