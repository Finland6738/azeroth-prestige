# 0024. The export text is written and read by our own code

- Status: Accepted (step E.1 of [the plan](../roadmap/E-export-import.md); the form, JSON with a check code and no encryption, is the owner's, [D-67](../specs/SPEC-00-vision-scope.md))
- Date: 2027-01-02

## Context

The player copies a character's points and history as JSON and may bring them back later, on another version of the addon or of the game. The first plan used the game's own functions,
`C_EncodingUtil.SerializeJSON` and `DeserializeJSON`. The API dump lists them and says nothing of what they do: the order of the keys, how a number with decimals is written, what an
empty table or a numeric key becomes, and what happens with a text that is not valid. The text needs a check code, which needs one fixed form, and a hostile text must never raise an error.

## Decision

1. **A small pure writer and reader of our own** (`Domain/Backup/Text.lua`, E.2). The result is valid JSON; the reader accepts only what the writer writes, plus spaces and any order of keys.
   The exact form is in [SPEC-04 §10.9.1](../specs/SPEC-04-data-model.md).
2. **The check code is taken on the text**, not on the data put back in order, and is compared before the JSON is read.
3. **The game compresses**, with `CompressString` and `EncodeBase64` behind `Compat`, and only above 30,000 bytes. Without those functions the plain text is shown.

## Alternatives considered

- **The game's JSON functions.** Faster, but each unknown above would need the real client, which is tried once, at the end, and a change of the client could make old texts unreadable. The check code
  would still need our own fixed form, so the writer would exist anyway.
- **A JSON library.** None is in azeroth-lib, and a general one accepts much more than we need to.
- **Always compress.** Shorter, but nobody could read their own text, and the owner asked for JSON.
- **Never compress.** A full ledger is 1.15 MB of JSON, and 0.28 MB compressed: a box of the game is more likely to take the second whole.

## Consequences

- Every byte of the text is tested without the game, on the worked examples of the specification.
- Writing a full ledger takes about half a second on the computer and is done in slices.
- `DecompressString` cannot be stopped: a text made on purpose can take about 100 MB for a moment, only for who pastes it.
- A new optional field does not change the format; a change of form raises `v` and keeps the old reader.
