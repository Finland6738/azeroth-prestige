-- Mock client, part 7c: the quest log and the reputation list. New in Azeroth Prestige (step M1.9).
--
-- Imitates: C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo, C_QuestLog.GetQuestObjectives, C_QuestLog.IsOnQuest,
-- C_QuestLog.GetMaxNumQuestsCanAccept, C_Reputation.GetNumFactions, C_Reputation.GetFactionDataByIndex; the events
-- QUEST_LOG_UPDATE, UNIT_QUEST_LOG_CHANGED("player") and UPDATE_FACTION.
-- Dump: C_QuestLog and C_Reputation are api.json namespaces with these functions (QuestInfo, QuestObjectiveInfo,
-- FactionData). Whether the quest log answers in the same way on Forever is probe check V6; the reputation list shows
-- only the rows of expanded headers (not mocked: every row is shown).
--
-- Configure (kept across Mock.Reload):
--   Mock.quests.Set{ { questID = 812, level = 30, objectives = { { numFulfilled = 0, numRequired = 8 } } }, ... }
--                   the quests in the log (a header row has header = true); fires QUEST_LOG_UPDATE
--   Mock.quests.max = 25   the quests a player can accept (GetMaxNumQuestsCanAccept): headers are more rows
--   Mock.quests.Progress(questID, objective, n)   numFulfilled of that objective becomes n (finished when it reaches
--                   numRequired); fires UNIT_QUEST_LOG_CHANGED("player") and QUEST_LOG_UPDATE
--   Mock.quests.Remove(questID)                   turned in or abandoned; fires QUEST_LOG_UPDATE
--   Mock.reputation.Set{ { factionID = 69, standing = 3000, reaction = 4 }, ... }   fires UPDATE_FACTION
--                   (standing is the reputation value, reaction the standing 1..8, 4 = Neutral when not given)
--   Mock.reputation.Gain(factionID, amount, reaction)   the value grows and, with `reaction`, the standing becomes it;
--                   fires UPDATE_FACTION
local Mock, H = ...
local W = Mock.world

W.quests = W.quests or { list = {} }
local quests = W.quests
Mock.quests = quests

W.reputation = W.reputation or { list = {} }
local reputation = W.reputation
Mock.reputation = reputation

local function find(list, key, id)
	for _, entry in ipairs(list) do
		if entry[key] == id then return entry end
	end
	return nil
end

function quests.Set(list)
	quests.list = {}
	for i, q in ipairs(list or {}) do
		local objectives = {}
		for j, o in ipairs(q.objectives or {}) do
			objectives[j] = { numFulfilled = o.numFulfilled or 0, numRequired = o.numRequired or 1,
				text = o.text or ("Objective " .. j), type = o.type or "monster" }
		end
		quests.list[i] = { questID = q.questID, level = q.level or 1, header = q.header == true,
			title = q.title or ("Quest " .. tostring(q.questID)), objectives = objectives }
	end
	Mock.Fire("QUEST_LOG_UPDATE")
end

function quests.Progress(questID, objective, n)
	local q = find(quests.list, "questID", questID) or error("Mock.quests.Progress: no quest " .. tostring(questID), 2)
	local o = q.objectives[objective] or error("Mock.quests.Progress: no objective " .. tostring(objective), 2)
	o.numFulfilled = n
	Mock.Fire("UNIT_QUEST_LOG_CHANGED", "player")
	Mock.Fire("QUEST_LOG_UPDATE")
end

function quests.Remove(questID)
	for i, q in ipairs(quests.list) do
		if q.questID == questID then table.remove(quests.list, i) break end
	end
	Mock.Fire("QUEST_LOG_UPDATE")
end

C_QuestLog = C_QuestLog or {}
function C_QuestLog.GetNumQuestLogEntries()
	local n = 0
	for _, q in ipairs(quests.list) do if not q.header then n = n + 1 end end
	return #quests.list, n
end

function C_QuestLog.GetMaxNumQuestsCanAccept() return quests.max or 25 end

function C_QuestLog.GetInfo(index)
	local q = quests.list[index]
	if not q then return nil end
	return { title = q.title, questLogIndex = index, questID = q.header and 0 or q.questID, level = q.level,
		isHeader = q.header, isHidden = false }
end

function C_QuestLog.GetQuestObjectives(questID)
	local q = find(quests.list, "questID", questID)
	if not q then return {} end
	local out = {}
	for j, o in ipairs(q.objectives) do
		out[j] = { text = o.text, type = o.type, numFulfilled = o.numFulfilled, numRequired = o.numRequired,
			finished = o.numFulfilled >= o.numRequired }
	end
	return out
end

function C_QuestLog.IsOnQuest(questID)
	local q = find(quests.list, "questID", questID)
	return q ~= nil and not q.header
end

function reputation.Set(list)
	reputation.list = {}
	for i, f in ipairs(list or {}) do
		reputation.list[i] = { factionID = f.factionID, standing = f.standing or 0, header = f.header == true,
			name = f.name or ("Faction " .. tostring(f.factionID)), reaction = f.reaction or 4 }
	end
	Mock.Fire("UPDATE_FACTION")
end

function reputation.Gain(factionID, amount, reaction)
	local f = find(reputation.list, "factionID", factionID)
		or error("Mock.reputation.Gain: no faction " .. tostring(factionID), 2)
	f.standing = f.standing + amount
	f.reaction = reaction or f.reaction
	Mock.Fire("UPDATE_FACTION")
end

C_Reputation = C_Reputation or {}
function C_Reputation.GetNumFactions() return #reputation.list end

function C_Reputation.GetFactionDataByIndex(index)
	local f = reputation.list[index]
	if not f then return nil end
	return { factionID = f.factionID, name = f.name, currentStanding = f.standing, isHeader = f.header,
		isHeaderWithRep = false, isCollapsed = false, isWatched = false, reaction = f.reaction }
end
