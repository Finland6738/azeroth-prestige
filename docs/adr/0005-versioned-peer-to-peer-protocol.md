# 0005. A versioned peer-to-peer protocol on addon messages

- Status: Accepted
- Date: 2026-11-26 ([SPEC-06](../specs/SPEC-06-network-protocol.md))

## Context

WoW Forever has one mega-realm per ruleset and region, so thousands of addon users can share a realm. Addon messages are limited to 255 bytes, throttled per prefix and blocked during chat lockdown; trial accounts cannot send them.

## Decision

1. One prefix, `AZPRES`, and an envelope `<ver><type><seq><payload>`; messages longer than 255 bytes are split with AceComm and every send goes through ChatThrottleLib with priorities.
2. Message types: `HEL` beacon, `PRQ`/`PRF` profile request and reply, `ATT`/`ATQ`/`ATA` attestations, `RLY` relays of offline profiles, `LBD` apex digests, `CMD` commendations, `EVT` Prestige Events, `CTR` contracts. An unknown type or a higher protocol version is ignored, never an error.
3. **Discovery** beyond guild and group uses a hidden custom channel, with rare beacons, lazy profile fetch on demand and, above a traffic threshold, longer beacon intervals and channel sharding.
4. A **lockdown queue** keeps outgoing messages (TTL 30 minutes) while `C_ChatInfo.InChatMessagingLockdown()` is true or a send returns `AddOnMessageLockdown`.
5. First-hand data always wins; second-hand data is accepted only when two distinct relays agree and can never lower known points.
6. Trial accounts track locally and receive, but never send.

## Consequences

- Positive: bounded traffic, tolerant of old and new clients, proven offline in the network simulator before any in-game test.
- Negative: the channel limits on Forever are unknown until M0 (V4, V5); the design may need a revision there.

## Update: the protocol in detail (M4.1, 2027-01-01)

The layouts, sizes and rules are in [SPEC-06](../specs/SPEC-06-network-protocol.md). The decision stands, with these changes:

- **Point 1:** the library's *Comm* splits and sends, not AceComm ([ADR 0020](0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)). The payload is plain text with fixed fields: no serializer, compression or Base64. A beacon is 48 bytes, a whole profile at most 5 520. Fields are added only at the end of a message or in a new section, so the version rises only when an existing field changes. Considered and left: CBOR, Deflate and Base64 through `C_EncodingUtil`, which works on Forever; on messages this short they save little, hide the size, and add the risk of a text that grows when it is unpacked.
- **Point 3:** the beacon alone is enough for a badge; the head of a profile is fetched when a player is seen, the details only when the profile is opened. Sharding is a build constant, off: who wants to see everybody must listen to every channel, so it does not lower the traffic that arrives.
- **Point 4:** the queue asks whether the chat is locked at the moment of sending, and an unknown answer counts as locked. Only attestations live 30 minutes; the other messages are worth nothing after a few.
- **Point 5:** first-hand data wins over second-hand data of any version. Before, a false relay with a huge version could have blocked the true profile.

Not verified in the game: no step waits for the probe ([D-56](../specs/SPEC-00-vision-scope.md)). SPEC-06 §12.8 lists each assumption with what changes if it is wrong; the channel, the shards and the rates are constants, and the format depends on none of them.
