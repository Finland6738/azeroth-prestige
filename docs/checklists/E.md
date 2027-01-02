# E in-game check: the export and the import of a character's data

`/azp export` gives the points and the history of a character as a text to keep ([plan](../roadmap/E-export-import.md), [SPEC-04 §10.9](../specs/SPEC-04-data-model.md)). `/azp import` puts it back. **Not run yet** (2027-01-02).

**You need** the character you play most, and a text editor. Before step 9 make a copy of the whole `WTF` folder: it is your real data. **Time:** half an hour.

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
| ☐ | 7 | `/azp import`, paste the text of step 2, **Check** | Write down how long the paste takes, and whether the game stops. The line says *Checking the text…*, then *You already have everything in this text.* | E.3: a long text is pasted whole |
| ☐ | 8 | Take one character away from the middle of the pasted text, **Check**; then one from the end, **Check** | Two refusals: changed or incomplete, never a Lua error, and `/azp stats` is the same | E.3 |
| ☐ | 9 | Write down `/azp stats`. Log out and **close the game**. Move `AzerothPrestige.lua` and `AzerothPrestige.lua.bak` of this character (`WTF/Account/<account>/<realm>/<character>/SavedVariables`) to another folder. Start the game and log in | `/azp stats` starts again; your past quests may be imported again after a minute | the loss |
| ☐ | 10 | Kill a boss or finish a quest. `/azp import`, paste, **Check** | The preview: the character's name and the day of the text, points now and after, events added, that the others will see the mark, 7 days to go back. Nothing has changed yet | E.3 |
| ☐ | 11 | **Import** | One line in the chat, **no celebration**, and the window, if open, shows the new points at once. `/azp stats`: the points of step 9 plus what you did in step 10. Write down whether the game stopped for a moment | E.3 |
| ☐ | 12 | `/reload`, `/azp stats`; then play a little: a quest, a new area | The same points, then the new ones on top; nothing is counted twice | E.3 |
| ☐ | 13 | `/azp import undo`, read, **Undo** | The points of before the import, plus what you did in step 12 | E.3 |
| ☐ | 14 | `/azp import` again with the same text, **Import** | The points of step 12 again | E.3 |
| ☐ | 15 | `/azp import` during a fight; `/azp import` with the text of **another** of your characters | *Not during a fight.*; *This text belongs to another character.* | E.3 |
