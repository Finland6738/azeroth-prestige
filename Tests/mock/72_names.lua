-- Mock client, part 7f: the names History shows for the subject of an event. New in Azeroth Prestige (step M3.6).
--
-- Imitates: C_QuestLog.GetTitleForQuestID, C_Reputation.GetFactionDataByID, GetRealZoneText. Dump: the three are in
-- api.json; how Forever answers for a quest it has not loaded or an instance the player is not in is not known yet:
-- this mock answers nil for anything it was not given. A quest whose data it was given (Mock.questData) has a title too, as
-- a real one has: with title = false in that data it is a hidden one, that the game uses as a flag.
--
-- Configure (kept across Mock.Reload):
--   Mock.questTitles = { [questID] = title }
--   Mock.factionNames = { [factionID] = name }
--   Mock.instanceNames = { [instanceID] = name }
local Mock = ...
local W = Mock.world

W.names = W.names or { quests = {}, factions = {}, instances = {} }
Mock.questTitles, Mock.factionNames, Mock.instanceNames = W.names.quests, W.names.factions, W.names.instances

C_QuestLog = C_QuestLog or {}
function C_QuestLog.GetTitleForQuestID(questID)
	local given, data = Mock.questTitles[questID], Mock.questData[questID]
	if given ~= nil or not data or data.title == false then return given end
	return data.title or ("Quest " .. tostring(questID))
end

C_Reputation = C_Reputation or {}
function C_Reputation.GetFactionDataByID(factionID)
	local name = Mock.factionNames[factionID]
	if not name then return nil end
	return { factionID = factionID, name = name }
end

function GetRealZoneText(instanceID) return Mock.instanceNames[instanceID] end
