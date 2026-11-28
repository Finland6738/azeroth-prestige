-- Commands: /azp stats, /azp debug and, in development builds, /azp sim (SPEC-01 §9.7.15, SPEC-10 §20.2, SPEC-11
-- Q22). Lua 5.1. New in Azeroth Prestige.
--
-- Every answer is localized (Locales/); category and tier names are English proper names (ADR 0010 point 3). The
-- file loads before Data/ and Domain/, so it reads Ladder, Scoring, Ledger and Ruleset only when a command runs.
local ADDON, ns = ...
local Commands = {}
ns.Commands, ns.modules = Commands, ns.modules or {}
ns.modules.Commands = Commands

local type, ipairs, pairs, tonumber, tostring, rawget = type, ipairs, pairs, tonumber, tostring, rawget
local mathFloor, mathCeil = math.floor, math.ceil
local concat, tsort = table.concat, table.sort

local addon, L = ns.addon, ns.L

Commands.SIM_MAX = 50   -- events of one /azp sim

-- What the player typed is shown back: a doubled "|" cannot start a chat escape sequence.
local function typed(text) return (tostring(text):gsub("|", "||")) end

---------------------------------------------------------------------------------------------------------------------
-- /azp stats
---------------------------------------------------------------------------------------------------------------------
-- "Wood", "IV" of a ladder step.
local function rankNames(step)
	local Ladder = ns.Ladder
	local tierIndex, divisionIndex = Ladder.StepInfo(step)
	return Ladder.TIERS[tierIndex].name, Ladder.DIVISIONS[divisionIndex]
end

local function description(cat)
	return rawget(L, "CAT_" .. cat .. "_DESC") or cat
end

-- The lines of /azp stats: one per category, the Global Prestige and the size of the ledger.
function Commands.StatsLines()
	local Ladder, Scoring, Ledger, Config = ns.Ladder, ns.Scoring, ns.Ledger, ns.Config
	local points = Ledger:Points()
	local lines = { L["STATS_HEADER"] }
	for _, cat in ipairs(Ladder.CATEGORIES) do
		local pp = points[cat] or 0
		local rank = Scoring.Rank(pp) or Scoring.Rank(0)
		local tier, division = rankNames(rank.step)
		local name = Ladder.CATEGORY_NAMES[cat]
		if rank.nextThreshold then
			local nextTier, nextDivision = rankNames(rank.step + 1)
			lines[#lines + 1] = L["STATS_CATEGORY"]:format(name, description(cat), tier, division, pp, rank.toNext,
				nextTier, nextDivision)
		else
			lines[#lines + 1] = L["STATS_CATEGORY_TOP"]:format(name, description(cat), tier, division, pp)
		end
	end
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

function Commands.Stats()
	for _, line in ipairs(Commands.StatsLines()) do addon:Print(line) end
end

---------------------------------------------------------------------------------------------------------------------
-- /azp debug
---------------------------------------------------------------------------------------------------------------------
function Commands.Debug()
	local boxed = ns.Diagnostics.Show()
	addon:Print(boxed and L["CMD_DEBUG_OPENED"] or L["CMD_DEBUG_CHAT"])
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

-- The text of a reason of a 0-point event (WHY_<REASON>), the code itself when there is none.
local function reasonText(why)
	return rawget(L, "WHY_" .. why:gsub("[^%w]", "_")) or why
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

addon:RegisterCommand("stats", Commands.Stats, "HELP_STATS")
addon:RegisterCommand("debug", Commands.Debug, "HELP_DEBUG")
addon:RegisterCommand("sim", Commands.Sim, "HELP_SIM", { dev = true })
