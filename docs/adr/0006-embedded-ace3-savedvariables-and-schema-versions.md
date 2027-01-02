# 0006. Embedded Ace3, SavedVariables and schema versions

- Status: Accepted
- Date: 2026-11-26 (as in Azeroth Accord, ADR 0011 there)

## Context

The addon needs events, comms with throttling, a database with defaults, localization and configuration, and its saved data will change shape over the milestones.

## Decision

1. Ace3 (AceAddon, AceEvent, AceComm with ChatThrottleLib, AceDB, AceLocale, AceConsole), LibDataBroker and LibDBIcon are **embedded**, pinned by tag in `.pkgmeta` and never committed: `tools/fetch_libs.py` downloads them for development and CI. LibSerialize and LibDeflate are added only if `C_EncodingUtil` is missing on Forever (M0 check V14).
2. Two saved variables: `AzerothPrestigeDB` (account-wide: known profiles, own characters for the anti-alt rule, weekly snapshots, Hall of Prestige, witness log, settings) and `AzerothPrestigeCharDB` (per character: ledger, points, peaks, caps, celebration queue).
3. Every saved table has a `schema` number; one migration function per version runs at `ADDON_LOADED` and is tested offline; an unknown future version is kept untouched and the addon runs **read-only**.
4. Migrations never lower points, peaks or titles ([ADR 0003](0003-points-recomputed-from-events.md)).

## Update (2026-11-28, step M1.1)

- **AceDB-3.0 is not loaded.** As in Azeroth Accord, `Core/Config/` (one file, `Core/Config.lua`, until S.5 cut it by job) manages the two saved tables directly: the schema, migration and read-only rules need the raw tables, and Prestige has no profiles. Settings are plain tables inside the two variables. The whole Ace3 repository stays the `.pkgmeta` external; `embeds.xml` loads only LibStub, CallbackHandler, AceAddon, AceEvent, AceConsole and AceLocale in M1, AceComm with ChatThrottleLib from M4, LibDataBroker and LibDBIcon from M3.
- The version field is `schema`. Adding a field with a default needs no new schema; changing the meaning or shape of a field does. The full migration contract is in [SPEC-04 §10.6](../specs/SPEC-04-data-model.md).

## Update (2027-01-01, step M4.1)

- **AceComm-3.0 will not be loaded** either, and LibSerialize and LibDeflate are not needed: from M4.3 azeroth-lib's *Comm* sends the messages with Ace3's ChatThrottleLib ([ADR 0020](0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)), and their text is plain fixed fields ([ADR 0005](0005-versioned-peer-to-peer-protocol.md)).

## Update (2027-01-01, step K.0)

- The libraries are downloaded by `tools/kit.py fetch`, with the kit; `tools/fetch_libs.py` only hands the command over ([ADR 0022](0022-the-kit-enters-fetched-not-loaded-and-not-shipped.md)).

## Consequences

- Positive: proven libraries, safe upgrades.
- Negative: a few hundred KB of libraries in the package.
