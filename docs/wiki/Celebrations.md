# Celebrations

*Italiano: [[Celebrazioni|Celebrations-it]]*

![The panel of a new material: the new emblem, the ribbon Gold IV and the points](../specs/mockups/img/ap-celebration-panel-en.webp)

![The apex cinematic: rays, wings and a crown around the emblem, the ribbon Challenger and the Hall of Prestige](../specs/mockups/img/ap-celebration-cinematic-en.webp)

*Design preview drawn from the addon's texts and media, not a game screenshot; the data is invented.*

> **Status: new in `v0.3.0`.** Nothing has been checked in the real game yet, not even the keyboard or the full-screen scene, and no sound file ships, so the celebrations are silent. Apex ranks cannot be earned yet: their scenes, and the loss of one, show only in the preview.

When you reach a new rank, Azeroth Prestige celebrates it **on your screen only** (showing your badge to other players comes in a later version). The promotion is already saved before the celebration starts, so skipping it or missing it loses nothing.

## Four sizes of celebration

The bigger the step, the bigger the scene. The times below are those of the standard pace; the **Duration** setting (see [[Settings]]) makes the longer ones shorter or longer in proportion.

| You reach | What you see | How long | Does it stop you? |
|---|---|---|---|
| A new **division** (IV → III → II → I) | a small notice at the top of the screen with your badge, whose new pip lights up | 2 s | no: the mouse and the keys go through it |
| A new **material** in the same family (Wood → Bone) | a panel above the centre of the screen: the old emblem is reforged into the new one with one beat of the family rite | 4.5 s | no, it floats over the game |
| A new **family** for the first time (Steel → Silver) | a large scene on a dimmed screen with the whole rite of the new family, a flash, a shock wave and the eyebrow *New family* | 7.5 s | the screen is dimmed |
| An **apex rank**, and Legend | a full-screen cinematic: rays of cosmic light, stars, wings and a crown that open, the name of the apex, its phrase and *Your name enters the Hall of Prestige*. Legend adds an iridescent aura | 12 s (Legend 15 s) | yes, until it ends or you skip it |

Every scene has the same order: the old emblem **charges** (it pulses and lights up), the **rite** of the family reforges it, a **flash**, the new emblem is **revealed** with a little bounce, a **ribbon** opens with the name of the rank and its division, then the category and your points, and it fades out.

## The five rites

| Family | The rite |
|---|---|
| Forge Origins | three blows of a hammer on the anvil (one in a panel): sparks, dust, a small shake |
| Noble and Arcane Metals | molten metal is poured: the new emblem fills the mould from the bottom, runes light up around the ring, steam rises |
| Crystal Hearts | the crystal grows into six shards, with coloured reflections and shards of light |
| Mythic Alloys | dragonfire rises from below with embers, and ends with a shock wave |
| Eternal Ascension (the apex ranks) | cosmic light: turning rays, shining stars, the wings and the crown open |

## Losing an apex rank

When the weekly reset takes an apex rank away, a short scene shows it: the emblem goes dark, its wings close, the crown cracks and falls, and the emblem re-forms in the rank you hold now, with *(apex) lost · now (rank)* and the points you need to win it back. Your title stays in the roll.

## Skipping: ESC

After **2 seconds**, *Skip [ESC]* appears at the bottom and **ESC** closes the scene with a short fade. Every other key keeps working as usual while a celebration plays: only ESC, and only after 2 seconds. The division notice has no skip: it lasts 2 seconds and stops nothing. You can switch the skip off in [[Settings]].

A celebration **never plays in combat**: if a fight starts, the scene pauses and disappears at once and ESC is the game's again; it comes back where it stopped when the fight is over.

## When a celebration waits

A celebration waits, or pauses and later resumes, during combat, a loading screen, a boss encounter, an NPC window, a large game window, the open world map, a flight, a ship or a zeppelin, a cinematic, or while you are dead. Combat and loading screens are always waited for; the others can be switched off in [[Settings]]. Promotions that arrive together become **one** celebration at the biggest of their sizes, with the others shown as small badges under the ribbon. What waited more than a day becomes one notice, *N promotions while you were away*, with the highest rank you reached.

## Reduce effects and high contrast

**Reduce effects** (Settings → Accessibility) keeps the same timing but removes particles, flashes (a soft cross-fade takes their place), shakes, shock waves, turning rays, the sheen and the bounce; the rite itself, the ribbon and the texts stay. **High contrast** puts the texts on a solid plate and gives the ribbon a thicker border.

## Sounds

Each size has its jingle, in two sets, **Discreet** (the default) and **Epic**, on the audio channel you choose (SFX at first); the volume is the one of that channel in the game's sound options. The final sounds are not ready yet: until they arrive the celebrations are silent.

## Trying them: the preview

Settings → Celebrations → **Preview** shows any size without waiting for a promotion, and so does the chat command:

`/azp celebrate test <level>`, where the level is `division`, `material`, `family`, `apex`, `legend` or `demotion`.

The preview shows an example (a Delver rank) and does not save anything. It does not start in combat, nor while a real celebration is on screen.
