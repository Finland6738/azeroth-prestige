# 0021. The character key keeps its form and waits for the client

- Status: Accepted (2026-12-31, with step L.3b of the [adoption of azeroth-lib](../roadmap/L-azeroth-lib.md), which applies points 1 to 6 in our own code; since step L.5, 2027-01-01, the answers come from the library's *Client*, and the rules are the same)
- Date: 2026-12-27

## Context

The character's key is saved in three places: `charKey` of the character's data, the keys of `myChars` (the anti-alt rule), and inside the hash of every event id of the ledger ([SPEC-04 §10](../specs/SPEC-04-data-model.md)). Its form is `Name-Realm`, or `Name-Surname-Forever` on WoW Forever, which gives no realm; the owner approved it (D-50, [Q32](../specs/SPEC-11-risks-open-questions.md)).

The module *Client* of azeroth-lib ([ADR 0020](0020-shared-code-comes-from-azeroth-lib-and-the-kit.md)) gives a key too. With a realm it is the same; on Forever it is `Name Surname-`. It also knows something Prestige does not: whether the client has already said who the player is. Prestige takes the key once, at `PLAYER_LOGIN`, and a realm that comes later leaves a wrong key for the whole session.

M4 sends the key to other players. So the rules below are first written in our own code, before M4 (step L.3b), and the library takes its place under them later (L.5). The rest of the library is adopted before that (D-54, 2026-12-31): the port does not touch the identity.

## Decision

1. **The keys already saved stay as they are**: neither rebuilt nor normalised, no migration, no new schema. The form stays ours: `Config.CharKey` builds the key of the character playing from the name, surname and realm that the client gives.
2. **The key is built only when the client has said who the player is** (with the library: `PlayerKey()` is not `nil`). On Forever that is at `PLAYER_ENTERING_WORLD`.
3. **Until then the saved key serves.** A character without one records nothing, and no tracker moves a baseline meanwhile.
4. **A poorer key never replaces a better saved one:** when the client gives neither realm nor surname and the saved key of the same character has one, the saved key stays in use.
5. **If the key changes during the session, the character is registered again.** The wrong entry of `myChars` stays, marked `renamedTo`; the entry of the current key never has that mark.
6. **The event ids already written are not rewritten.** They are compared only inside one ledger, and one-time rewards are protected apart from the key.
7. **A guild key**, when one is needed (M5), is the library's `Client.GuildKey()` from the start: nothing is saved today.

## Alternatives considered

- **Move to the library's key.** One form for all the addons. Every Forever character would be moved in `myChars` or counted twice, the ledger would hold ids of two forms, and going back to an older version would double the character again. It buys nothing a player can see.
- **Read both, with `Client.Find`.** It gives the old key to who has data and the new one to who has not, so two installations would name the same character in two ways, and M4 sends that name to other players. It does not recognise a wrong key either.
- **Take the library's `Client.SavedName()`** (since its `v0.7.0`, looked at on 2027-01-01). It writes our form, `Name-Surname-Forever`, and for an ordinary name it is the same key. It is not for a surname with a space or a hyphen, a key over 64 bytes, or a Forever client with a realm ([the comparison](../roadmap/L-azeroth-lib.md#after-the-steps-the-library-at-v070)), and point 4 would still need our code around it.
- **Wait for the key before any module starts.** Simple to reason about, but every tracker would start later and lose the events in between, though the saved key is right almost always.

## Consequences

- Positive: a player's data does not change, an older version still reads it, and a late answer of the client no longer leaves a wrong key.
- Negative: Prestige keeps some lines the library could have replaced, and its key differs from the one other addons may use on Forever.
- The saved key must survive the load, which today it does not on Forever ([#69](https://github.com/Finland6738/azeroth-prestige/issues/69)): step L.3 comes first.
- What happens to the data of a recreated character with the same name ([#70](https://github.com/Finland6738/azeroth-prestige/issues/70)) is not decided here. The owner decided it on 2027-01-02: it is put aside and the new one starts from zero, and only when the old one was deleted: a character that moves to another realm or ruleset keeps its data and its id ([D-65 and D-66](../specs/SPEC-00-vision-scope.md), [SPEC-04 §10.2.1](../specs/SPEC-04-data-model.md)). The rules above do not change; the new one has no saved key until the client says who it is (point 3), and while the addon waits to know whose the data is, the key is missing as in point 3.
- Not verified in the game: whether a realm or a surname ever comes after `PLAYER_ENTERING_WORLD`. In the library's check with one client on Forever (2026-12-27) the surname was there from the loading on.
