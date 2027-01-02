-- Compat, the quest log and the reputation (SPEC-01 §9.7.5). A part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, str, num = tools.api, tools.first, tools.field, tools.str, tools.num
local bool, int, id = tools.bool, tools.int, tools.id
local Safe = LibStub("AzerothLib-Safe-1.0")
local type, ipairs = type, ipairs
local floor, min = math.floor, math.min

api(60, {
	{ id = "Quests.Progress", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetInfo", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetQuestObjectives", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetMaxNumQuestsCanAccept", note = "the limit of the rows 🔍 V6" },
	{ id = "Quests.IsOnQuest", path = "C_QuestLog.IsOnQuest", note = "🔍 V6" },
	{ id = "Reputation.Standings", path = "C_Reputation.GetNumFactions", note = "collapsed headers hide rows 🔍" },
	{ id = "Reputation.Standings", path = "C_Reputation.GetFactionDataByIndex", note = "collapsed headers hide rows 🔍" },
	{ id = "Reputation.Reactions", path = "C_Reputation.GetNumFactions", note = "🔍 I10" },
	{ id = "Reputation.Reactions", path = "C_Reputation.GetFactionDataByIndex", note = "reaction 1..8 🔍 I10" },
})
api(170, {
	{ id = "Quests.Count", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.InLog", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.InLog", path = "C_QuestLog.GetInfo", note = "🔍 V6" },
	{ id = "Quests.InLog", path = "C_QuestLog.GetMaxNumQuestsCanAccept", note = "the limit of the rows 🔍 V6" },
	{ id = "Quests.Traits", path = "C_QuestLog.GetQuestDifficultyLevel", note = "🔍 I8" },
	{ id = "Quests.Traits", path = "C_QuestLog.GetQuestTagInfo", note = "🔍 I7" },
	{ id = "Quests.Traits", path = "C_QuestLog.IsRepeatableQuest", note = "🔍 I7" },
	{ id = "Quests.Traits", path = "C_QuestLog.GetLogIndexForQuestID", note = "🔍 I7" },
	{ id = "Quests.IsCompleted", path = "C_QuestLog.IsQuestFlaggedCompleted", note = "🔍 I6" },
	{ id = "Quests.AllCompleted", path = "C_QuestLog.GetAllCompletedQuestIDs", note = "🔍 I9" },
	{ id = "Quests.RequestLoad", path = "C_QuestLog.RequestLoadQuestByID", note = "🔍 I8" },
})
api(260, {
	-- M3.6: the names History shows for the subject of an event
	{ id = "Quests.Title", path = "C_QuestLog.GetTitleForQuestID", note = "nil until the client has the quest 🔍" },
	{ id = "Quests.HasTitle", path = "C_QuestLog.GetTitleForQuestID", note = "false also until the client has the quest 🔍" },
	{ id = "Reputation.Name", path = "C_Reputation.GetFactionDataByID", note = "🔍" },
})

---------------------------------------------------------------------------------------------------------------------
-- Quest log and reputation (the anti-boost flags of SPEC-02 §8.6.2)
---------------------------------------------------------------------------------------------------------------------

local Quests = {}
Compat.Quests = Quests
Quests.MIN_ROWS = 200   -- the rows of the log are read at least up to here (25 quests, each with a header, are 50)

-- The rows of the quest log to read, whether they are all of them, and how many quests the client says it holds (nil when
-- it does not say). The limit only guards against an absurd answer: twice the quests the client lets a player accept, for
-- the headers 🔍 V6.
local function logRows()
	local rows, quests = first("C_QuestLog.GetNumQuestLogEntries")
	local most = int((first("C_QuestLog.GetMaxNumQuestsCanAccept"))) or 0
	local limit = math.max(2 * most, Quests.MIN_ROWS)
	rows = num(rows)
	return min(rows or 0, limit), rows ~= nil and rows <= limit, int(quests)
end

-- How many rows the quest log shows and how many quests it holds, each nil when unreadable 🔍 V6. One call and no table:
-- what tells cheaply that a quest came or went.
function Quests.Count()
	local rows, quests = first("C_QuestLog.GetNumQuestLogEntries")
	return num(rows), num(quests)
end

-- The progress of every quest in the log: { [questID] = the objectives fulfilled, each finished objective counting one
-- more }. A quest whose id, or an objective whose numbers, are secret or unreadable is left out (its progress is not
-- known) 🔍 V6. Headers are skipped. The second result is { [questID] = true } for those of them with an objective that the
-- client says is not finished.
function Quests.Progress()
	local out, unfinished = {}, {}
	for i = 1, (logRows()) do
		local info = first("C_QuestLog.GetInfo", i)
		local id = num(field(info, "questID"))
		if id and id > 0 and field(info, "isHeader") ~= true then
			local objectives = first("C_QuestLog.GetQuestObjectives", id)
			local total, readable = 0, type(objectives) == "table" and not Safe.IsSecret(objectives)
			local left = nil
			for j = 1, readable and 20 or 0 do
				local o = field(objectives, j)
				if o == nil then break end
				local done = num(field(o, "numFulfilled"))
				if not done then readable = false break end
				local finished = field(o, "finished")
				total = total + done + (finished == true and 1 or 0)
				if finished == false then left = true end
			end
			if readable then out[id], unfinished[id] = total, left end
		end
	end
	return out, unfinished
end

-- Whether the quest is in the log, also where the log does not show it (under a closed header); nil when unreadable 🔍 V6.
function Quests.IsOnQuest(questID)
	if not id(questID) then return nil end
	return bool(first("C_QuestLog.IsOnQuest", questID))
end

-- The ids of the quests in the log, in its order: headers and unreadable ids are left out 🔍 V6. The second result is
-- true when the whole log was read: every row was a header or a quest with an id, and no quest the client counts is
-- missing (a row past the limit, or hidden under a closed header). Without it, a quest that is not listed may be there.
function Quests.InLog()
	local out = {}
	local n, whole, quests = logRows()
	for i = 1, n do
		local info = first("C_QuestLog.GetInfo", i)
		if field(info, "isHeader") ~= true then
			local questID = id(field(info, "questID"))
			if questID then out[#out + 1] = questID else whole = false end
		end
	end
	return out, whole and not (quests and #out < quests)
end

-- The traits of a quest: { l, elite, tag, repeatable, frequency }, each nil when unreadable (🔍 I7, I8); nil when none
-- is readable. frequency comes from the quest log, so only for a quest in the log.
function Quests.Traits(questID)
	if not id(questID) then return nil end
	local out = { l = id(first("C_QuestLog.GetQuestDifficultyLevel", questID)) }
	local tag = first("C_QuestLog.GetQuestTagInfo", questID)
	out.elite = bool(field(tag, "isElite"))
	out.tag = id(field(tag, "tagID"))
	out.repeatable = bool(first("C_QuestLog.IsRepeatableQuest", questID))
	local index = id(first("C_QuestLog.GetLogIndexForQuestID", questID))
	if index then out.frequency = int(field(first("C_QuestLog.GetInfo", index), "frequency")) end
	if out.l == nil and out.elite == nil and out.tag == nil and out.repeatable == nil and out.frequency == nil then
		return nil
	end
	return out
end

-- The title of a quest, nil while the client does not know it.
function Quests.Title(questID)
	if not id(questID) then return nil end
	return str(first("C_QuestLog.GetTitleForQuestID", questID))
end

-- Whether the quest has a title. false: the client was asked and gave none, as it does for a quest it has not loaded and for
-- a hidden one 🔍. nil when it cannot say: no such function, an error, a secret title.
function Quests.HasTitle(questID)
	if not id(questID) then return nil end
	local state, title = Safe.Call("C_QuestLog.GetTitleForQuestID", questID)
	if state ~= "ok" then return nil end
	return str(title) ~= nil
end

-- true when the quest is flagged completed (🔍 I6); nil when unknown.
function Quests.IsCompleted(questID)
	if not id(questID) then return nil end
	return bool(first("C_QuestLog.IsQuestFlaggedCompleted", questID))
end

Quests.MAX_COMPLETED = 50000

-- The ids of the completed quests (🔍 I9), unreadable entries left out; nil when the client does not answer.
function Quests.AllCompleted()
	local list = first("C_QuestLog.GetAllCompletedQuestIDs")
	if type(list) ~= "table" then return nil end
	local out = {}
	for i = 1, Quests.MAX_COMPLETED do
		local v = field(list, i)
		if v == nil then break end
		v = id(v)
		if v then out[#out + 1] = v end
	end
	return out
end

-- Asks the client for the data of a quest that is not in the log (🔍 I8). true when the call ran.
function Quests.RequestLoad(questID)
	if not id(questID) then return false end
	return (Safe.Call("C_QuestLog.RequestLoadQuestByID", questID)) == "ok"
end

local Reputation = {}
Compat.Reputation = Reputation
Reputation.MAX = 300

-- The rows of the reputation list that have a reputation, as { factionID, data }: a collapsed header hides its rows
-- 🔍; headers without reputation and unreadable ids are left out.
local function factionRows()
	local out = {}
	local n = num(first("C_Reputation.GetNumFactions")) or 0
	for i = 1, min(n, Reputation.MAX) do
		local data = first("C_Reputation.GetFactionDataByIndex", i)
		local factionID = num(field(data, "factionID"))
		local header = field(data, "isHeader") == true and field(data, "isHeaderWithRep") ~= true
		if factionID and factionID > 0 and not header then out[#out + 1] = { factionID, data } end
	end
	return out
end

-- { [factionID] = currentStanding } (the reputation value) of the factions the list shows; unreadable rows are left out.
function Reputation.Standings()
	local out = {}
	for _, row in ipairs(factionRows()) do
		out[row[1]] = num(field(row[2], "currentStanding"))
	end
	return out
end

-- The name of a faction, nil when unknown.
function Reputation.Name(factionID)
	if not id(factionID) then return nil end
	return str(field(first("C_Reputation.GetFactionDataByID", factionID), "name"))
end

-- { [factionID] = reaction } of the same rows: the standing 1 (Hated) .. 8 (Exalted), 5 = Friendly (🔍 I10); a row whose
-- standing is secret or out of range is left out.
function Reputation.Reactions()
	local out = {}
	for _, row in ipairs(factionRows()) do
		local v = num(field(row[2], "reaction"))
		if v and v >= 1 and v <= 8 and v == floor(v) then out[row[1]] = v end
	end
	return out
end
