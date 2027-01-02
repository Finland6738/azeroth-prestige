# 0020. Shared code comes from azeroth-lib and the kit, embedded in the package

- Status: Accepted (the owner's decision; the adoption began on 2026-12-31 with *Bus* in L.1, and the kit enters before M5). Amends points 2 and 3 of [ADR 0013](0013-reuse-azeroth-accord-and-unspoken-foundations.md) and point 1 of [ADR 0016](0016-interface-follows-the-ecosystem-style.md)
- Date: 2026-12-26

## Context

ADR 0013 (foundations from Accord and Unspoken) and ADR 0016 (the look of the family) chose copies and no shared library, so that the addons could be installed together and evolve separately. ADR 0016 named the cost: duplicated code to keep in step by hand.

On 2026-12-26 the owner's six addons were compared. The copies have drifted apart, and fixes made in one did not reach the others. The owner wants a change to be made once, in a shared place. The earlier objections were against a shared addon that players install, or against one addon depending on another. Neither is needed: shared code can travel inside the package, as Ace3 already does here.

## Decision

1. **Shared code comes from two repositories** ([azeroth-lib ADR 0003](https://github.com/Finland6738/azeroth-lib/blob/main/docs/adr/0003-one-library-for-everybody-one-kit-for-the-owners-addons.md)):
   - **`azeroth-lib`** (MIT), generic modules that run in the game, each a LibStub library: events, long messages, and in time timers, guarded calls, the player's identity, saved variables, long work and the error report;
   - **the kit** (working name `azeroth-kit`, GPL-3.0), the interface of the family (theme engine, common themes, motion, widgets, media) and the development tools (mock client, checks, release scripts, workflows). Its interface files are embedded and run in this addon's own namespace, so another addon never changes the look of this one.
2. **The addon stays independent.** Both are embedded at a fixed tag. The player installs nothing more, there is no load order between addons, and no addon comes to need another one because of them.
3. **Our own code stays until its replacement is ready:** the module or the kit part is released, the tests of this addon pass with it, and one pull request makes the change. Only what the addon uses is embedded.
4. **Until then the copies are valid.** A fix found in one copy is carried to the others by hand, and to the shared module when there is one. No new code is copied from another addon when the library or the kit already has it.
5. **What stays here:** ranks, scores, badges and celebrations, the trackers, the Prestige theme, the settings, and the wrappers of client functions that only Prestige uses.
6. **Prestige still reads no other addon** ([ADR 0019](0019-integrations-public-api-only.md)): embedded code is part of Prestige, not another addon.

## Alternatives considered

- **Go on with copies.** No work now, and every fix must be repeated in each addon, or is lost.
- **A library addon that players install.** Still rejected, for the reason given before: one more thing to install and update.
- **The interface as a LibStub library.** The newest copy would serve every addon, so a release of one would restyle the others.

## Consequences

- Positive: a fix is written and tested once, and the addons stop drifting apart.
- Negative: this addon must raise its tag and be released to receive a fix, and moving to the shared code is work spread over many steps.
- For `azeroth-lib` the newest copy embedded by any addon is the one that runs in the game, so its released functions must keep working.
- Not verified in the game. The steps, and the answer for each module, are in the [plan of the adoption](../roadmap/L-azeroth-lib.md).

## Amendment: before M4, and only the port (2026-12-31)

On 2026-12-27 the owner had put the adoption after M4 (D-53). On 2026-12-31 the owner started it without M4, and only as a port: the same behaviour and the same saved data, with corrections and new features left for afterwards (D-54, [SPEC-00](../specs/SPEC-00-vision-scope.md)).

- *Bus*, *Timers*, *Safe* and *Report* are taken now, from `v0.6.0`.
- *Client* waits for the corrections of the saved identity ([ADR 0021](0021-the-character-key-keeps-its-form-and-waits-for-the-client.md)): without them it would save every character of WoW Forever under a second key. Taken with step L.5 on 2027-01-01 for who the player is; combat and chat follow with L.6.
- *Store* and *Jobs* are not needed today; *Comm* is decided by M4.1.

## Amendment: *Comm* carries the messages of M4 (2027-01-01)

Decided by M4.1 ([SPEC-06 §12.1](../specs/SPEC-06-network-protocol.md)).

- **Taken, with step M4.3:** *Comm*, in place of AceComm: the prefix, long messages in pieces, priorities through ChatThrottleLib, the result of each message. From Ace3 only `ChatThrottleLib.lua` is added.
- **Ours:** the message format, the queue that waits for the end of the chat lockdown, the limits for each sender, the hidden channel. They are the protocol of this addon, or the library has them only as a page to follow.
- **Nothing is copied from Accord's transport or codec** (point 4). What is missing is asked of the library, in the [plan](../roadmap/L-azeroth-lib.md#what-prestige-asks-of-the-library), 12 to 14.

## Amendment: *Jobs* cuts the eviction of the profiles (2027-01-01)

The plan said "not now, to look at again when M4 brings long work". Step M4.4 brings it: with more than 20 200 known profiles, about a thousand leave, and finding them means reading every saved line ([SPEC-04 §10.3](../specs/SPEC-04-data-model.md)).

- **Taken, with step M4.4:** *Jobs*, for the eviction alone: at most 4 ms of a frame, shared with the other addons that use the library, and only out of combat. The other way was one more copy of the code that cuts the import of the past.
- **Not changed:** the import (`Trackers/Backfill.lua`) keeps its own slices. It works, and moving it is not part of M4.
- Its frame is hidden while no work waits, so nothing runs with the switch `network` off.

## Amendment: the kit enters before M5, and the Prestige theme gives way (2027-01-01)

The owner asked for the kit before M5 (D-59, [SPEC-00](../specs/SPEC-00-vision-scope.md)). The steps are in the [plan](../roadmap/K-azeroth-kit.md).

- **When:** after the kit's gate and its first release, and in the turn of Prestige ([Q43](../specs/SPEC-11-risks-open-questions.md)). Until then points 3 and 4 hold: our copies are valid.
- **Point 5 changes for the theme.** It said that the Prestige theme stays here. On 2026-12-27 the owner decided, in the kit, that the family has the same three themes and that Comet takes the place of *Prestige* ([azeroth-kit ADR 0002](https://github.com/Finland6738/azeroth-kit/blob/main/docs/adr/0002-one-look-for-the-whole-family.md)). It happens with step K.3. Ranks, badges, emblems and celebrations stay here.

## Amendment: the kit is in the repository, not yet in the game (2027-01-01)

The kit is at `v1.0.0` in `.pkgmeta` with its tools; the game does not load it and it is not in the package ([ADR 0022](0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md)). It entered every addon at once, so "in the turn of Prestige" above is now about the refactor: until then points 3 and 4 hold, and our copies are valid.

From 2027-01-02 the tag is `v1.1.0`, and the same day `v1.2.0`.
