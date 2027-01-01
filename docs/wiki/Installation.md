# Installation

*Italiano: [[Installazione|Installation-it]]*

> **Status: `v0.3.0`, a test version.** The zip has the window, the celebrations and four [[categories|Categories]]; several rules give no points yet. This version has not been checked in the real game.

Azeroth Prestige is for **World of Warcraft: Forever** only (Interface 16001).

## From a release

From the first test version (`v0.1.0`) the zip is on the [Releases page](https://github.com/Finland6738/azeroth-prestige/releases):

1. Close the game, or plan a `/reload`.
2. Extract the zip into `<WoW folder>/_forever_/Interface/AddOns`. You should get one folder, `AzerothPrestige`, with `AzerothPrestige.toc` directly inside.
3. Start the game and check that **Azeroth Prestige** is enabled in the AddOns list.
4. Type `/azp help` in the chat: the list of [[commands|Commands]] appears. Type `/prestige` to open the [[window|Interface-Tour]].

The libraries the addon needs are inside the zip. It requires no other addon.

## From the source code

This is for people who help with development. The download from the green **Code** button of the repository does not work as it is, because the libraries are not stored there. Follow [Installing from a checkout](https://github.com/Finland6738/azeroth-prestige/blob/main/CONTRIBUTING.md#installing-the-addon-from-a-checkout) in the contribution guide.

## Updating and removing

To update, replace the `AzerothPrestige` folder with the new one. To remove the addon, delete that folder. Your saved data lives apart, in the `WTF` folder of the game: the data of the account (your own characters, the settings) is shared by every character of the account, and each character has its own points and history. An update converts the saved data by itself when its format changes, and says so once in the chat: your points are kept, but a rank or the Global Prestige may look different. If the conversion does not work, nothing is lost: the addon shows your points but saves nothing new, and asks you to report it with `/azp debug`.

If you go back to an older version after a newer one has saved your data, the older version does not understand it and does not touch it: it shows your points but changes and saves nothing, and says so once in the chat ("Your saved data comes from a newer version of Azeroth Prestige…"). Install the newer version again to go on.

[[Back to the home page|Home]]
