# E in-game check: the export and the import of a character's data

`/azp export` gives the points and the history of a character as a text to keep ([plan](../roadmap/E-export-import.md), [SPEC-04 §10.9](../specs/SPEC-04-data-model.md)). The import comes with step E.3, which adds its lines here. **Not run yet** (2027-01-02).

**You need** the character you play most, and a text editor. The command is behind the switch `backup`, which is off: until E.3 turns it on, set `backup = true` in `AzerothPrestige/Core/Features.lua` of the copy you install. **Time:** ten minutes.

Install as in [M1, Install](M1.md#install). New files were added, so **close the game and start it again**: a `/reload` is not enough.

## The check

| Done | Step | Do | Expected result | Proves |
|---|---|---|---|---|
| ☐ | 1 | Out of combat, `/azp export` | No Lua error. A box opens with a line that says the text names the players who confirmed your events; it says *Preparing the text…*, then the text is there, already selected. The game does not stop while it is made, except perhaps for one short moment | E.2 |
| ☐ | 2 | Ctrl+C, paste into the text editor, and save. Look at the end of the text, and at its length | A short history starts with `{"format":"AzerothPrestige"` and ends with `"check":"` and eight characters, `"}`. A long one starts with `AZP1:` and holds only letters, digits, `+`, `/` and `=`. Write down how many characters it has: a text that stops at a round number was cut by the box | E.2 |
| ☐ | 3 | Only for a text that starts with `AZP1:`. In a terminal, with the text saved as `export.txt`: `python -c "import base64,zlib;d=base64.b64decode(open('export.txt').read().strip()[5:]);print(zlib.decompressobj(-15).decompress(d)[-40:])"` | It prints the end of the JSON, with `"check":"` and eight characters. If it raises an error, try `15` in place of `-15` and report which of the two works | E.2: the client gives plain Deflate and standard Base64 |
| ☐ | 4 | `/azp export`, and at once Escape | The box closes and does not open again | E.2 |
| ☐ | 5 | `/azp export` during a fight | One line in the chat: *Not during a fight.* | E.2 |
| ☐ | 6 | `/azp debug` after all this | No line in the errors about `Backup` | E.2 |
