-- Backup: the export of the character's data, /azp export (plan E, SPEC-04 §10.9). Lua 5.1. New in Azeroth Prestige.
--
-- This file is the door: it reads the client, the saved data and the ledger, and opens the copy box. What the text looks like is
-- in Text.lua, which is pure. Nothing is registered and nothing runs until somebody asks; who asks looks at the switch `backup`.
--
-- A full ledger takes a couple of seconds, cut in slices (AzerothLib-Jobs-1.0), and the data may change meanwhile. So all that
-- goes out is copied in one frame, and the text is made from the copy: it is the character of one moment, whatever comes after
-- (§10.9.10). An export changes nothing in the saved data, so it works on read-only data too.
local _, ns = ...
local Backup = {}
ns.Backup, ns.modules = Backup, ns.modules or {}
ns.modules.Backup = Backup

local pcall, tostring = pcall, tostring
local L, Text = ns.L, ns.BackupText

local KEY = "export"
local running = false       -- the text is being prepared, and the box waits for it

local function say(code) ns.addon:Print(L["IMPORT_" .. code]) end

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
	onError = function(err) stop("FAILED", err) end })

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
