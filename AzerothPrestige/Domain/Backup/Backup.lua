-- Backup: the export and the import of the character's data, /azp export and /azp import (plan E, SPEC-04 §10.9). Lua 5.1.
-- New in Azeroth Prestige.
--
-- This file is the door: it reads the client, the saved data and the ledger, opens the boxes and puts the new data in its
-- place. What the text looks like is in Text.lua, how two histories become one in Join.lua: both are pure. Nothing runs until
-- somebody asks, but for the history of before an import, which goes at a login after KEEP_BEFORE; who asks looks at the switch
-- `backup`.
--
-- A full ledger takes a couple of seconds, cut in slices (AzerothLib-Jobs-1.0), and the data may change meanwhile. So all that
-- goes out is copied in one frame, and the text is made from the copy: it is the character of one moment, whatever comes after
-- (§10.9.10). An export changes nothing in the saved data, so it works on read-only data too.
--
-- An import (§10.9.5-10.9.8) has three moments:
--   the text    read and checked in slices. What it holds stays in memory, never in the saved data nor in the log
--   the preview the join on the data of now, which changes nothing. The box waits for a yes
--   the yes     in one frame, all that says something of this character is asked again and the join is made again on the data
--               of that moment: an event may have come. Then one assignment puts the new table in its place (Config:PutHistory)
-- An error before the assignment changes nothing. One in the recount after it puts the old table back, which nobody touched. Later
-- ones cannot be undone by us, and do not need it: the new data is whole, and who failed reads it at the next login.
local _, ns = ...
local Backup = {}
ns.Backup, ns.modules = Backup, ns.modules or {}
ns.modules.Backup = Backup

Backup.KEEP_BEFORE = 7 * 86400   -- seconds an import can be undone (Q51). Less than Ledger.KEEP: what comes after the import is
                                 -- still in the ledger, event by event

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local floor, max, concat = math.floor, math.max, table.concat
local L, Text, Join = ns.L, ns.BackupText, ns.BackupJoin
local AskBox = ns.AskBox

local KEY, IMPORT = "export", "import"
local running = false       -- the text is being prepared, and the box waits for it
local read                  -- what the pasted text holds, { at, data }, while its preview waits for a yes

local function say(code) ns.addon:Print(L["IMPORT_" .. code]) end
local refuse                -- below: an import says why in its box

-- Whether it is known whose data this is, and its points are those of this version of the addon.
local function isReady()
	local Config = ns.Config
	local char = Config:Char()
	return char ~= nil and char.id ~= nil and char.charKey ~= nil and Config.myKey ~= nil and not Config.undecided
		and ns.Ledger:IsRecounted() and ns.Clock.Epoch() > 0 and (ns.Compat.Player.Level() or 0) >= 1
end

-- The export ends without a text: the box goes and the chat says why. `detail` is for the log.
local function stop(code, detail)
	running = false
	if detail then ns.Log.Error("Backup", "the export stopped: %s", tostring(detail):sub(1, 160)) end
	ns.Diagnostics.Box():Hide()
	say(code)
end

local jobs = LibStub("AzerothLib-Jobs-1.0"):New("AzerothPrestige", { quietErrors = true,
	onError = function(err, key)
		if key == IMPORT then refuse("FAILED", err) else stop("FAILED", err) end
	end })

-- The box was closed, or shows another text: there is nobody to prepare this one for.
local function lost()
	if not running then return end
	running = false
	jobs:Cancel(KEY)
end

local function show(text) return ns.Diagnostics.Open(text, L["BACKUP_TITLE"], L["BACKUP_NOTE"], lost) end

-- The saved table, the copy of what goes out and its time, all of one moment; nil when it is not known any more whose data it is.
-- Summary starts again by itself when the ledger changes, and gives way no more once it has what it returns: from there to the
-- end of this function no event, no compaction and no recompute can come in between.
local function picture(yield)
	local summary = ns.Ledger:Summary(yield)
	if not isReady() then return nil end
	local char = ns.Config:Char()
	return char, Text.Take(char, summary, ns.Compat.Player.Level()), ns.Clock.Epoch()
end

-- The whole work, in a job: without combat = true it waits for the end of a fight by itself.
local function prepare(yield)
	local char, json, count
	repeat
		local data, at
		char, data, at = picture(yield)
		if not char then return stop("NOT_READY") end
		if yield then yield() end
		local tidy, wrong = Text.Tidy(data, at, yield)
		if not tidy then return stop("FAILED", wrong) end
		json, count = Text.Write(ns.addon:Version(), at, tidy, yield), #tidy.ledger
		-- the data was put aside meanwhile (Config:SetAsideFormer): this text is of a deleted character
	until ns.Config:Char() == char
	local text = Text.Pack(json, ns.Compat.Encoding.Pack)
	ns.Log.Info("Backup", "export: %d event(s), %d byte(s), %d in the box", count, #json, #text)
	running = false
	if not show(text) then say("NO_BOX") end
end

-- Opens the copy box, which says that the text is being prepared and then holds it. Asked again meanwhile it changes nothing: the
-- box is there. Returns true, or false and the code of what the chat was told: "NOT_READY" | "COMBAT" | "NO_BOX".
function Backup:Export()
	local refused = not isReady() and "NOT_READY" or ns.Restrictions.InCombat() and "COMBAT" or nil
	if not refused then
		if running then return true end
		if not show(L["BACKUP_PREPARING"]) then refused = "NO_BOX" end
	end
	if refused then
		say(refused)
		return false, refused
	end
	running = true
	if not jobs:Run(prepare, KEY) then     -- a client without frames for the jobs: in one go
		local ok, err = pcall(prepare)
		if not ok then stop("FAILED", err) end
	end
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- The import: who may, and whose the text is (§10.9.5, §10.9.6)
---------------------------------------------------------------------------------------------------------------------
-- The reason why nothing can be written now, nil when it can.
local function blocked()
	if ns.Config:IsReadOnly("char") then return "READONLY" end
	if not isReady() then return "NOT_READY" end
	if ns.Restrictions.InCombat() then return "COMBAT" end
	for _, ev in ipairs(ns.Config:Char().ledger) do if ev.src == "SIM" then return "SIMULATED" end end
	return nil
end

-- Why the text is not of this character, nil when it is. A history that is here already needs no other proof; another one must
-- have the same name, not be of a deleted character, and not have seen more than this character has.
local function strangerIn(char, data, at)
	if Join.Whose(char, data) ~= "other" then return nil end
	if data.charKey ~= char.charKey then return "OTHER_CHAR" end
	for _, former in ipairs(char.former or {}) do
		if type(former) == "table" and (former.id == data.id or at <= (former.at or 0)) then return "FORMER" end
	end
	local played = ns.Config.played or char.played
	if data.played and not played then return "NOT_READY" end
	if ns.Compat.Player.Level() < data.level or data.played and played + ns.Config.PLAYED_MARGIN < data.played then
		return "NEW_CHAR"
	end
	return nil
end

-- Whether the numbers of a text cannot be true: the checks that another client makes on a profile alone (SPEC-05 §11.5), on
-- what this character would send of it. The events were counted again before (Join.Recount), so points written by hand in an
-- event are not among those the ledger explains.
local function isImplausible(data, at, yield)
	local Codec, Plausibility, Ruleset = ns.Codec, ns.Plausibility, ns.Ruleset
	local summary = ns.LedgerDigest.Summary(data, ns.Attestation, ns.Ledger, function()
		if yield then yield() end
		return false
	end)
	local head = { v = floor((at - Codec.VERSION_EPOCH) / 60), rv = data.rv, cr = max(data.createdAt, Codec.FIRST_START),
		pts = summary.points, peak = summary.peak, gp = summary.gp,
		fl = Plausibility.IsUncovered(summary) and Codec.FLAG_UNCOVERED or 0, sections = { S = {}, E = summary.recent } }
	local rows = head.sections.S
	for ruleId, rule in pairs(summary.rules) do rows[#rows + 1] = { r = ruleId, n = rule.n, pp = rule.pp, pv = rule.pv } end
	return Plausibility.OfHead(head, Ruleset) or Plausibility.OfSections(head, Ruleset)
end

---------------------------------------------------------------------------------------------------------------------
-- What would change
---------------------------------------------------------------------------------------------------------------------
-- The mark (§10.9.8) of this text, with that of an earlier import: for each category the higher points, and the newer times.
local function markOf(old, now)
	local mark = { at = now, t = read.at, points = {} }
	for cat, points in pairs(read.data.points) do mark.points[cat] = max(points, old and old.points[cat] or 0) end
	if old then mark.at, mark.t = max(mark.at, old.at), max(mark.t, old.t) end
	return mark
end

-- What an import puts aside, to go back to: the tables are those of `char`, which is not the saved one any more by then.
local function beforeOf(char, now)
	local before = { at = now, imported = char.imported }
	for _, field in ipairs(Join.FIELDS) do before[field] = char[field] end
	return before
end

-- The history after the import, and how it was joined; or nil, the refusal and the events that are too old. It changes nothing:
-- the preview shows it, and the yes makes it again.
local function joined()
	local char = ns.Config:Char()
	local code = blocked() or strangerIn(char, read.data, read.at)
	if code then return nil, code end
	local new, how = Join.Of(char, read.data, ns.Ruleset, ns.Ledger.KEEP)
	if not new then return nil, "NOTHING", how end
	local now = ns.Clock.Epoch()
	new.imported, new.before = markOf(char.imported, now), beforeOf(char, now)
	return new, how
end

-- The history of before the last import, while one can go back to it.
local function undoable(char)
	local before = char and char.before
	return before and ns.Clock.Epoch() - before.at < Backup.KEEP_BEFORE and before or nil
end

-- The history after the undo, as `joined`. The import of the past looks at everything again: what it found meanwhile and did not
-- count, because the text had it, is not in the data of before. What is there is never counted twice: its key is used.
local function undone()
	local char = ns.Config:Char()
	local code = blocked() or not undoable(char) and "NOTHING_TO_UNDO"
	if code then return nil, code end
	local new, how = Join.Back(char, char.before, ns.Ruleset, ns.Ledger.KEEP)
	new.imported = char.before.imported
	local trackers = type(char.trackers) == "table" and char.trackers or {}
	if type(trackers.bf) == "table" then
		new.trackers = {}
		for name, state in pairs(trackers) do new.trackers[name] = state end
		new.trackers.bf = {}
		for name, value in pairs(trackers.bf) do if name ~= "done" then new.trackers.bf[name] = value end end
	end
	return new, how
end

---------------------------------------------------------------------------------------------------------------------
-- The box
---------------------------------------------------------------------------------------------------------------------
-- An import does not go on: the box says why, with the text still in it. `old`: the events that are too old to come in.
function refuse(code, detail, old)
	if detail then ns.Log[code == "FAILED" and "Error" or "Info"]("Backup", "import: %s, %s", code, tostring(detail):sub(1, 160)) end
	local text = L["IMPORT_" .. code]
	if (old or 0) > 0 then text = text .. " " .. L["IMPORT_OLD"]:format(old) end
	AskBox.Say(text)
	return code
end

local function closed()
	jobs:Cancel(IMPORT)
	read = nil
end

local function cancelButton() return { text = L["IMPORT_CANCEL"], run = AskBox.Close } end

local function pointsLine(name, from, to)
	return (from == to and L["IMPORT_SAME"] or L["IMPORT_POINTS"]):format(name, from, to)
end

-- The preview: the lines of `first`, the points of now and those after, and the lines of `last`.
local function previewOf(char, new, first, last)
	local lines = { concat(first, "\n"), "", L["IMPORT_HEADER"] }
	for _, cat in ipairs(ns.Ladder.CATEGORIES) do
		lines[#lines + 1] = pointsLine(ns.Ladder.CATEGORY_NAMES[cat], char.points[cat], new.points[cat])
	end
	local global = ns.Scoring.GlobalPrestige
	lines[#lines + 1] = pointsLine("Global Prestige", (global(char.points)), (global(new.points)))
	lines[#lines + 1] = ""
	lines[#lines + 1] = concat(last, "\n")
	return concat(lines, "\n")
end

-- Puts a history in its place, and tells everybody that reads the saved data. False when it could not: then all is as before.
-- The steps are those of §10.9.6; they share one frame, so nobody sees half of them.
local function put(new)
	local Config, Ledger = ns.Config, ns.Ledger
	local ok, old = pcall(Config.PutHistory, Config, new)
	if not ok then return false, old end
	local err
	ok, err = pcall(Ledger.Recompute, Ledger, { always = true })
	if not ok then
		Config:PutBack(old)
		pcall(Ledger.Recompute, Ledger, { always = true })   -- whoever heard of the new points reads the old ones again
		return false, err
	end
	ok, err = pcall(function()
		Ledger:ScheduleCompaction(ns.Clock.Epoch())
		ns.Bus:Emit("CHARACTER_REGISTERED", Config.myKey, true)
	end)
	if not ok then ns.Log.Error("Backup", "after the new data: %s", tostring(err):sub(1, 160)) end
	return true
end

-- The yes: make() is `joined` or `undone`, called again on the data of now.
local function accept(make, done)
	local ok, new, how, old = pcall(make)
	if not ok then return refuse("FAILED", new) end
	if not new then return refuse(how, nil, old) end
	local isPut, why = put(new)
	if not isPut then return refuse("FAILED", why) end
	ns.Log.Info("Backup", "%s: %d event(s) more", done, how.added)
	AskBox.Close()
	ns.addon:Print(L[done])
end

-- The text was read: what an import of it would change, in the box.
local function preview()
	local char = ns.Config:Char()
	local new, how, old = joined()
	if not new then
		read = nil
		return refuse(how, nil, old)
	end
	local first = { L["IMPORT_FROM"]:format(ns.Config.ShownName(read.data.charKey), ns.Compat.Time.DateTime(read.at)) }
	local last = { L["IMPORT_EVENTS"]:format(how.events) }
	if how.old > 0 then last[#last + 1] = L["IMPORT_OLD"]:format(how.old) end
	last[#last + 1] = L["IMPORT_MARKED"]
	last[#last + 1] = L["IMPORT_UNDO_LATER"]:format(floor(Backup.KEEP_BEFORE / 86400))
	if undoable(char) then last[#last + 1] = L["IMPORT_REPLACES"] end
	AskBox.Open({ title = L["IMPORT_TITLE"], note = L["IMPORT_ASK"], fixed = true, lost = closed,
		text = previewOf(char, new, first, last), buttons = {
			{ text = L["IMPORT_YES"], run = function() accept(joined, "IMPORT_DONE") end }, cancelButton() } })
end

-- Reads and checks a pasted text, in a job. A refusal leaves it in the box.
local function check(pasted, yield)
	local opened, code, what = Text.Open(pasted, { now = ns.Clock.Epoch(), rv = ns.Ruleset.Current(),
		unpack = ns.Compat.Encoding.Unpack }, yield)
	if not opened then return refuse(code, what) end
	local data, at = opened.data, opened.at
	if yield then yield() end
	Join.Recount(data, ns.Ruleset, ns.Ledger.KEEP)
	if yield then yield() end
	code = blocked() or strangerIn(ns.Config:Char(), data, at)
	if code then return refuse(code) end
	local failed = isImplausible(data, at, yield)
	if failed then return refuse("IMPLAUSIBLE", "C" .. failed) end
	read = { at = at, data = data }
	return preview()
end

-- The button under the pasted text.
local function onCheck()
	local code = blocked()
	if code then return refuse(code) end
	local pasted = AskBox.Text()
	AskBox.Say(L["IMPORT_CHECKING"], true)
	if not jobs:Run(function(yield) return check(pasted, yield) end, IMPORT) then
		local ok, err = pcall(check, pasted)
		if not ok then refuse("FAILED", err) end
	end
end

-- Opens a box for an import or an undo, unless something is in the way: then the chat says what. Returns true, or false and the
-- code.
local function ask(code, view)
	if not code and not AskBox.Open(view) then code = "NO_BOX" end
	if code then
		say(code)
		return false, code
	end
	return true
end

-- /azp import: the box for the text. Asked again it starts again, with an empty one.
function Backup:Import()
	local code = blocked()
	if not code then closed() end
	return ask(code, { title = L["IMPORT_TITLE"], note = L["IMPORT_PASTE"], lost = closed,
		buttons = { { text = L["IMPORT_CHECK"], run = onCheck }, cancelButton() } })
end

-- /azp import undo: the points of now and those of before the import, and a yes.
function Backup:Undo()
	local char = ns.Config:Char()
	local ok, new, how = pcall(undone)
	if not ok then
		ns.Log.Error("Backup", "undo: %s", tostring(new):sub(1, 160))
		new, how = nil, "FAILED"
	end
	if not new then return ask(how) end
	closed()
	local first = { L["UNDO_FROM"]:format(ns.Compat.Time.DateTime(char.before.at)) }
	local last = { how.added > 0 and L["UNDO_KEEPS"]:format(how.added) or L["UNDO_NOTHING_SINCE"], L["UNDO_LOWER"] }
	return ask(nil, { title = L["UNDO_TITLE"], note = L["UNDO_ASK"], fixed = true, lost = closed,
		text = previewOf(char, new, first, last), buttons = {
			{ text = L["UNDO_YES"], run = function() accept(undone, "UNDO_DONE") end }, cancelButton() } })
end

-- At the login: the history of before an import that is too old to go back to.
ns.OnEnable(function()
	local char = ns.Config:Char()
	if char and char.before and ns.Clock.Epoch() > 0 and not ns.Config:IsReadOnly("char") and not undoable(char) then
		char.before = nil
		ns.Log.Info("Backup", "the data of before the import was removed")
	end
end)
