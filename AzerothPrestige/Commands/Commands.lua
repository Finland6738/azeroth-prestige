-- Commands: /azp stats [category], /azp debug, /azp privacy (with the switch "network" on), /azp export and /azp import
-- (with the switch "backup" on) and, in development builds, /azp sim, /azp export content and /azp where (SPEC-01 §9.7.15,
-- SPEC-04 §10.9.10, SPEC-10 §20.2, SPEC-11 Q22, Q28, Q29). Lua 5.1. New in Azeroth Prestige.
--
-- Every answer is localized (Locales/); category and tier names are English proper names (ADR 0010 point 3). The
-- file loads last, and reads the other parts only when a command runs.
local ADDON, ns = ...
local Commands = {}
ns.Commands, ns.modules = Commands, ns.modules or {}
ns.modules.Commands = Commands

local type, ipairs, pairs, tonumber, tostring, rawget = type, ipairs, pairs, tonumber, tostring, rawget
local mathFloor, mathCeil = math.floor, math.ceil
local concat, tsort = table.concat, table.sort

local addon, L = ns.addon, ns.L

Commands.SIM_MAX = 50   -- events of one /azp sim
Commands.LAST_EVENTS = 5   -- events listed by /azp stats <category>

-- What the player typed is shown back: a doubled "|" cannot start a chat escape sequence.
local function typed(text) return (tostring(text):gsub("|", "||")) end

---------------------------------------------------------------------------------------------------------------------
-- /azp stats
---------------------------------------------------------------------------------------------------------------------
-- "Wood", "IV" of a ladder step: the rank name from the locale (RANK_<ID>, a proper name, ADR 0010 point 3).
local function rankNames(step)
	local Ladder = ns.Ladder
	local _, divisionIndex, tierId = Ladder.StepInfo(step)
	return L["RANK_" .. tierId], Ladder.DIVISIONS[divisionIndex]
end

local function description(cat)
	return rawget(L, "CAT_" .. cat .. "_DESC") or cat
end

-- The text of a reason of a 0-point event (WHY_<REASON>), the code itself when there is none.
local function reasonText(why)
	return rawget(L, "WHY_" .. why:gsub("[^%w]", "_")) or why
end

-- The rank of one category, its points and the next division.
local function standingLine(cat, pp)
	local Ladder, Scoring = ns.Ladder, ns.Scoring
	local rank = Scoring.Rank(pp) or Scoring.Rank(0)
	local tier, division = rankNames(rank.step)
	local name = Ladder.CATEGORY_NAMES[cat]
	if rank.nextThreshold then
		local nextTier, nextDivision = rankNames(rank.step + 1)
		return L["STATS_CATEGORY"]:format(name, description(cat), tier, division, pp, rank.toNext, nextTier,
			nextDivision)
	end
	return L["STATS_CATEGORY_TOP"]:format(name, description(cat), tier, division, pp)
end

-- The line of one category; one whose tracker is switched off says it is not counted yet.
local function categoryLine(cat, pp)
	local line = standingLine(cat, pp)
	return ns.Features.Counts(cat) and line or L["STATS_NOT_COUNTED"]:format(line)
end

-- The lines of /azp stats: one per category, the Global Prestige and the size of the ledger.
function Commands.StatsLines()
	local Ladder, Scoring, Ledger, Config = ns.Ladder, ns.Scoring, ns.Ledger, ns.Config
	local points = Ledger:Points()
	local lines = { L["STATS_HEADER"] }
	for _, cat in ipairs(Ladder.CATEGORIES) do lines[#lines + 1] = categoryLine(cat, points[cat] or 0) end
	local gp, n = Ledger:GP()
	local rank = Scoring.Rank(gp, true) or Scoring.Rank(0, true)
	local tier, division = rankNames(rank.step)
	if rank.nextThreshold then
		local nextTier, nextDivision = rankNames(rank.step + 1)
		lines[#lines + 1] = L["STATS_GLOBAL"]:format(tier, division, gp, rank.toNext, nextTier, nextDivision, n)
	else
		lines[#lines + 1] = L["STATS_GLOBAL_TOP"]:format(tier, division, gp, n)
	end
	local size = Ledger:Size()
	local bytes = 0
	for _, db in ipairs({ Config:Account() or {}, Config:Char() or {} }) do bytes = bytes + Config.EstimateSize(db) end
	lines[#lines + 1] = L["STATS_LEDGER"]:format(size.events, size.compact, mathCeil(bytes / 1024))
	return lines
end

-- The category that matches what was typed, its id ("del") or its name ("delver"), whatever the case, or nil.
function Commands.FindCategory(text)
	local Ladder = ns.Ladder
	local wanted = tostring(text):upper()
	for _, cat in ipairs(Ladder.CATEGORIES) do
		if wanted == cat or wanted == Ladder.CATEGORY_NAMES[cat]:upper() then return cat end
	end
	return nil
end

-- "just now", "5 min ago", "3 h ago", "2 d ago": the age of an event of the time t. A relative age needs no time zone.
local function age(t, now)
	local seconds = now - t
	if seconds < 60 then return L["STATS_AGE_NOW"] end
	if seconds < 3600 then return L["STATS_AGE_MINUTES"]:format(mathFloor(seconds / 60)) end
	if seconds < 86400 then return L["STATS_AGE_HOURS"]:format(mathFloor(seconds / 3600)) end
	return L["STATS_AGE_DAYS"]:format(mathFloor(seconds / 86400))
end

-- One event: "<age>: <name of the rule>, <pp> PP", with the reason of a 0-point one; the names are those of the History.
-- An imported event (src "BF") says so: its time is the one of the import, not of the activity.
local function eventLine(ev, now)
	local when = age(ev.t, now)
	if ev.src == "BF" then when = L["STATS_IMPORTED"]:format(when) end
	local name = ns.Ruleset.RuleName(ev.r)
	if ev.why ~= nil then return L["STATS_EVENT_VOID"]:format(when, name, ev.pp or 0, reasonText(ev.why)) end
	return L["STATS_EVENT"]:format(when, name, ev.pp or 0)
end

-- The lines of /azp stats <category>: the category's line, then its newest events in the ledger (at most
-- LAST_EVENTS; the events older than a month are only totals in compact).
function Commands.CategoryLines(cat)
	local Ledger = ns.Ledger
	local lines = { categoryLine(cat, Ledger:Points()[cat] or 0) }
	local now = ns.Compat.Time.Server() or 0
	local events = {}
	for ev in Ledger:Iterate({ cat = cat }) do
		events[#events + 1] = eventLine(ev, now)
		if #events >= Commands.LAST_EVENTS then break end
	end
	if #events == 0 then
		lines[#lines + 1] = L["STATS_NO_EVENTS"]
	else
		lines[#lines + 1] = L["STATS_EVENTS_HEADER"]
		for _, line in ipairs(events) do lines[#lines + 1] = line end
	end
	return lines
end

-- "Vanguard (VAN), Delver (DEL), ..."
local function categoryList()
	local Ladder = ns.Ladder
	local out = {}
	for _, cat in ipairs(Ladder.CATEGORIES) do out[#out + 1] = ("%s (%s)"):format(Ladder.CATEGORY_NAMES[cat], cat) end
	return concat(out, ", ")
end

-- /azp stats [category]. args = the words after "stats".
function Commands.Stats(args)
	local lines
	if args and args[1] then
		local cat = #args == 1 and Commands.FindCategory(args[1]) or nil
		if cat then
			lines = Commands.CategoryLines(cat)
		else
			lines = { L["STATS_UNKNOWN_CATEGORY"]:format(typed(concat(args, " "))),
				L["STATS_CATEGORIES"]:format(categoryList()) }
		end
	else
		lines = Commands.StatsLines()
	end
	for _, line in ipairs(lines) do addon:Print(line) end
end

---------------------------------------------------------------------------------------------------------------------
-- /azp privacy
---------------------------------------------------------------------------------------------------------------------
-- The other characters that a question about this one would name, as they are shown; only with the detail shared and with
-- this character public too (Network/Sync/Profile.lua, SPEC-06 §12.2.3).
local function publishedAlts()
	local names, current = {}, false
	if ns.Config:Setting("net.detail") == false then return names end
	for _, char in ipairs(ns.Config:OwnCharacters()) do
		if char.current then
			current = char.publicAlt
		elseif char.publicAlt then
			names[#names + 1] = ns.Config.ShownName(char.key)
		end
	end
	return current and names or {}
end

-- What leaves this computer, what never does and what stays with the others (SPEC-06 §12.7), with the player's own
-- choices as they are now.
function Commands.PrivacyLines()
	local Config = ns.Config
	local lines = { L["PRIVACY_HEADER"] }
	local function add(key, ...) lines[#lines + 1] = L[key]:format(...) end
	if ns.Compat.Player.IsTrial() == true then add("TRIAL_NO_SEND") end
	add(Config:Setting("net.channel") ~= false and "PRIVACY_ALWAYS_CHANNEL" or "PRIVACY_ALWAYS")
	add("PRIVACY_PROFILE")
	add(Config:Setting("net.detail") ~= false and "PRIVACY_DETAIL_ON" or "PRIVACY_DETAIL_OFF")
	local alts = publishedAlts()
	add("PRIVACY_ALTS", #alts > 0 and concat(alts, ", ") or L["PRIVACY_NONE"])
	add("PRIVACY_BOSS")
	add("PRIVACY_ASKS")
	add("PRIVACY_NEVER")
	add("PRIVACY_STAYS")
	return lines
end

function Commands.Privacy()
	for _, line in ipairs(Commands.PrivacyLines()) do addon:Print(line) end
end

---------------------------------------------------------------------------------------------------------------------
-- /azp debug
---------------------------------------------------------------------------------------------------------------------
function Commands.Debug()
	local boxed, leftOut = ns.Diagnostics.Show()
	if boxed then return addon:Print(L["CMD_DEBUG_OPENED"]) end
	-- of a report that was cut ShowText has said it already
	if leftOut == 0 then addon:Print(L["CMD_DEBUG_CHAT"]) end
end

---------------------------------------------------------------------------------------------------------------------
-- /azp sim (development builds only, Q22)
---------------------------------------------------------------------------------------------------------------------
-- The rule id that matches what was typed, whatever its case, or nil.
local function findRule(text)
	local id = tostring(text):upper()
	if ns.Ruleset.Rule(ns.Ruleset.Current(), id) then return id end
	return nil
end

-- "reason: n" pairs of a table reason -> count, in alphabetical order.
local function sortedReasons(counts)
	local reasons = {}
	for reason in pairs(counts) do reasons[#reasons + 1] = reason end
	tsort(reasons)
	return reasons
end

local sequence = 0   -- makes the subjects of this session distinct; the server time does it across sessions

local function simClear()
	local removed, reason = ns.Ledger:ClearSim()
	if not removed then return addon:Print(L["CMD_SIM_FAILED"]:format(tostring(reason))) end
	addon:Print(L["CMD_SIM_CLEARED"]:format(removed))
end

-- Records n events of the rule through the real path (Ledger:Record, so the anti-boost verdict, the caps and the
-- save are the live ones), each with its own subject, the rule's sample context, tl = 0 and src = "SIM".
local function simRecord(ruleId, n)
	local rule = ns.Ruleset.Rule(ns.Ruleset.Current(), ruleId)
	local added, pp, voided, refused = 0, 0, {}, {}
	for _ = 1, n do
		local ev, reason
		for _ = 1, Commands.SIM_MAX + 1 do
			sequence = sequence + 1
			local c = {}
			for k, v in pairs(rule.sample or {}) do c[k] = v end
			local key = ("sim:%d-%d"):format(mathFloor(ns.Compat.Time.Server()), sequence)
			ev, reason = ns.Ledger:Record(ruleId, key, c, { src = "SIM", tl = 0 })
			-- the same second and number as a run before a /reload: try the next number
			if ev or (reason ~= "DUP" and reason ~= "ONCE") then break end
		end
		if ev then
			added = added + 1
			pp = pp + (ev.pp or 0)
			if ev.why then voided[ev.why] = (voided[ev.why] or 0) + 1 end
		else
			reason = tostring(reason)
			refused[reason] = (refused[reason] or 0) + 1
		end
	end
	addon:Print(L["CMD_SIM_DONE"]:format(ruleId, added, pp))
	for _, why in ipairs(sortedReasons(voided)) do
		addon:Print(L["CMD_SIM_VOID"]:format(voided[why], reasonText(why)))
	end
	local parts = {}
	for _, reason in ipairs(sortedReasons(refused)) do parts[#parts + 1] = reason .. " x" .. refused[reason] end
	if #parts > 0 then addon:Print(L["CMD_SIM_FAILED"]:format(concat(parts, ", "))) end
end

-- /azp sim <ruleId> [n] | /azp sim clear. args = the words after "sim".
function Commands.Sim(args)
	if not (ns.Config and ns.Config.DEV) then return addon:Print(L["CMD_DEV_ONLY"]:format("sim")) end
	local first, count = args[1], args[2]
	if not first or #args > 2 then return addon:Print(L["CMD_SIM_USAGE"]) end
	if first:lower() == "clear" then
		if count then return addon:Print(L["CMD_SIM_USAGE"]) end
		return simClear()
	end
	local n = 1
	if count then
		n = count:find("^%d+$") and tonumber(count) or nil
		if not n or n < 1 or n > Commands.SIM_MAX then return addon:Print(L["CMD_SIM_USAGE"]) end
	end
	local ruleId = findRule(first)
	if not ruleId then return addon:Print(L["CMD_SIM_UNKNOWN_RULE"]:format(typed(first))) end
	return simRecord(ruleId, n)
end

---------------------------------------------------------------------------------------------------------------------
-- /azp export content, /azp export cancel and /azp where (development builds only, Q22, Q28, Q29)
---------------------------------------------------------------------------------------------------------------------
-- The code that reads the client lives in Commands/Export.lua, inside the debug block that a release package comments out:
-- without it (a release) both commands answer CMD_DEV_ONLY, like the dispatcher does when Config.DEV is false.
local function devOnly(name)
	if ns.Config and ns.Config.DEV and ns.Export then return false end
	addon:Print(L["CMD_DEV_ONLY"]:format(name))
	return true
end

-- The progress of the export: a line when a part starts, and for the zones how many are checked (Export.PROGRESS_MS).
local function exportProgress(part, done, total, found)
	if part ~= "zones" then return addon:Print(L["CMD_EXPORT_PART"]:format(part)) end
	if done == 0 then return addon:Print(L["CMD_EXPORT_PART_ZONES"]:format(total)) end
	addon:Print(L["CMD_EXPORT_ZONES"]:format(done, total, found))
end

-- What the export holds, and when a part gave little because of the character, which character to export it from.
local function exportDone(parts, text, stats)
	if not text then return addon:Print(L["CMD_EXPORT_FAILED"]:format(tostring(stats))) end
	ns.Diagnostics.ShowText(text, L["CMD_EXPORT_TITLE"])
	addon:Print(L["CMD_EXPORT_DONE"]:format(stats.lines, stats.skipped))
	for _, part in ipairs(parts) do
		if part == "zones" then
			addon:Print(L["CMD_EXPORT_ZONES_DONE"]:format(stats.zones or 0, stats.explored or 0, stats.areas or 0))
			if (stats.explored or 0) < ns.Export.FEW_ZONES then addon:Print(L["CMD_EXPORT_FEW_ZONES"]) end
		elseif part == "observed" then
			if (stats.observed or 0) == 0 then
				addon:Print(L["CMD_EXPORT_NO_OBSERVED"])
			else
				addon:Print(L["CMD_EXPORT_OBSERVED_DONE"]:format(stats.observed, stats.observedInstances or 0))
			end
		elseif part == "recipes" then
			if (stats.recipes or 0) == 0 then
				addon:Print(L["CMD_EXPORT_NO_RECIPES"])
			else
				addon:Print(L["CMD_EXPORT_RECIPES_DONE"]:format(stats.recipes))
			end
		end
	end
end

-- /azp export alone, with the switch `backup` on: the character's data, to copy (Domain/Backup/Backup.lua). In development builds
-- also /azp export content [encounters|observed|zones|recipes] and /azp export cancel. args = the words after "export".
function Commands.Export(args)
	local open = ns.Features.On("backup")
	if open and not args[1] then return ns.Backup:Export() end
	if devOnly(open and "export " .. typed(args[1]) or "export") then return end
	local Export = ns.Export
	local verb = (args[1] or ""):lower()
	if verb == "cancel" and #args == 1 then
		if Export.Cancel() then return addon:Print(L["CMD_EXPORT_CANCELLED"]) end
		return addon:Print(L["CMD_EXPORT_NOT_RUNNING"])
	end
	if verb ~= "content" or #args > 2 then return addon:Print(L["CMD_EXPORT_USAGE"]) end
	local parts = Export.Parts(args[2])
	if not parts then return addon:Print(L["CMD_EXPORT_USAGE"]) end
	if Export.Running() then return addon:Print(L["CMD_EXPORT_BUSY"]) end
	addon:Print(L["CMD_EXPORT_STARTED"])
	Export.Start(parts, function(text, stats) exportDone(parts, text, stats) end, exportProgress)
end

-- /azp import: a box for the text of an export; /azp import undo: back to before the last one (Domain/Backup/Backup.lua).
-- args = the words after "import".
function Commands.Import(args)
	if not args[1] then return ns.Backup:Import() end
	if #args == 1 and args[1]:lower() == "undo" then return ns.Backup:Undo() end
	addon:Print(L["CMD_IMPORT_USAGE"])
end

-- /azp where: the map, the position and a line for Data/Secrets.lua (Q28).
function Commands.Where(args)
	if devOnly("where") then return end
	if #args > 0 then return addon:Print(L["CMD_WHERE_USAGE"]) end
	local here = ns.Export.Where()
	if not here then return addon:Print(L["CMD_WHERE_NO_MAP"]) end
	addon:Print(L["CMD_WHERE_MAP"]:format(here.mapID, here.name or "?"))
	if not here.x then return addon:Print(L["CMD_WHERE_NO_POSITION"]) end
	local x, y = ns.Export.Coord(here.x), ns.Export.Coord(here.y)
	addon:Print(L["CMD_WHERE_POSITION"]:format(x, y))
	if #here.areas > 0 then addon:Print(L["CMD_WHERE_AREAS"]:format(concat(here.areas, ", "))) end
	addon:Print(L["CMD_WHERE_LINE"]:format(('{ id = "new", m = %d, x = %s, y = %s, r = 15, v = 100, src = "obs" },')
		:format(here.mapID, x, y)))
end

addon:RegisterCommand("stats", Commands.Stats, "HELP_STATS")
addon:RegisterCommand("debug", Commands.Debug, "HELP_DEBUG")
addon:RegisterCommand("sim", Commands.Sim, "HELP_SIM", { dev = true })
addon:RegisterCommand("export", Commands.Export, "HELP_EXPORT", { dev = true, open = "backup", openHelp = "HELP_BACKUP" })
addon:RegisterCommand("import", Commands.Import, "HELP_IMPORT", { switch = "backup" })
addon:RegisterCommand("where", Commands.Where, "HELP_WHERE", { dev = true })
addon:RegisterCommand("privacy", Commands.Privacy, "HELP_PRIVACY", { switch = "network" })
