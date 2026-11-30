# Settings

*Italiano: [[Impostazioni|Settings-it]]*

![Settings, page General: the Appearance card and the start of the Celebrations card](../specs/mockups/img/ap-settings-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

> **Status: not released and switched off.** The settings are part of the window being built (milestone M3): you will not see them in `v0.1.0` or in the current development version. Nothing has been tried in the real game.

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

These choices are for the celebrations, which are being built: the card appears together with them.

| Setting | What it does | At first |
|---|---|---|
| Duration | 3 to 15 seconds, in steps of half a second. It makes the material, family and apex celebrations and the demotion shorter or longer **in proportion**: at 15 seconds they last twice as long as at 7.5. The division notice always lasts 2 seconds | 7.5 s |
| Skip with ESC | after 2 seconds ESC closes a celebration | on |
| Wait for the end of | a celebration waits while one of these lasts: boss encounter, NPC windows, game windows, open world map, flights, ships and zeppelins, cinematics, death or ghost form | all on |
| Preview | choose a level and press **Try**: the same as `/azp celebrate test <level>` (see [[Celebrations]]) | |

**Combat** and **loading screens** are always waited for and cannot be switched off: ESC cannot work in combat, and a loading screen hides the interface.

## Sounds

Like the celebrations, this card appears together with them.

| Setting | Choices | At first |
|---|---|---|
| Celebration sounds | on, off | on |
| Audio channel | Master, SFX, Dialog (the volume is the one of that channel in the game's options) | SFX |
| Sound set | Discreet, Epic | Discreet |
| Apex fanfare | on, off | on |

## Accessibility

- **High contrast** (off at first): stronger secondary texts and borders, thicker progress bars, the high contrast version of the badges, and *VOIDED* written on the events that gave no points in [[History|History]].
- **Reduce effects** (off at first): celebrations without particles, flashes, shakes and shock waves. Their timing stays the same. It takes effect when the celebrations arrive.

## Debug

- **Log level** (Warnings at first): which lines of the addon's log the diagnostic report lists, from this level up. *Information* and *Everything* list more of them.
- **Statistics** is the same as `/azp stats`, **Diagnostics** the same as `/azp debug` (see [[Commands]]).

## If the controls are locked

If the saved data comes from a newer version of the addon, it is only read: the settings are shown but cannot be changed, and a line says so.

[[Back to the home page|Home]]
