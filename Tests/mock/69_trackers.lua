-- Mock client, part 7d: what the trackers of M2 read (SPEC-01 §9.12.3, SPEC-03 §7.12). New in Azeroth Prestige
-- (step M2.2).
--
-- Imitates: GetInstanceInfo, C_RaidLocks.IsEncounterComplete, GetNumSavedInstances, GetSavedInstanceInfo, RequestRaidInfo,
-- GetLFGDungeonInfo, UnitIsAFK, UnitIsDeadOrGhost, UnitOnTaxi, UnitLevel("boss1".."boss5"),
-- C_QuestLog.GetQuestDifficultyLevel / GetQuestTagInfo / IsRepeatableQuest / GetLogIndexForQuestID /
-- IsQuestFlaggedCompleted / GetAllCompletedQuestIDs / RequestLoadQuestByID, C_Map.GetBestMapForUnit /
-- GetPlayerMapPosition / GetMapWorldSize, C_MapExplorationInfo.GetExploredAreaIDsAtPosition / GetExploredMapTextures,
-- CreateVector2D, GetTaxiMapID, C_TaxiMap.GetAllTaxiNodes / GetTaxiNodesForMap, GetProfessions, GetProfessionInfo,
-- C_TradeSkillUI.GetAllRecipeIDs / GetRecipeInfo, GetPVPLifetimeStats, GetGameMessageInfo, and the global strings
-- ERR_ZONE_EXPLORED, ERR_ZONE_EXPLORED_XP, ERR_NEWTAXIPATH (their English text).
-- Dump: every function is in api.json (the signatures of GetInstanceInfo, C_RaidLocks, C_Map, C_MapExplorationInfo and
-- C_TaxiMap come from it); the global strings and CreateVector2D are FrameXML. How Forever answers is the probe's to
-- say (assumptions I1-I22, all 🔍): this mock answers as the specification assumes, nothing more.
--
-- Configure (kept across Mock.Reload):
--   Mock.EnterInstance{ instanceID = 9001, difficultyID = 1, maxPlayers = 5, type = "party", lfgID = 55, name = "X" }
--                   moves the player into that instance (IsInInstance follows); Mock.EnterInstance(nil) leaves it
--   Mock.lockouts   = { { instanceID, lockoutID, difficultyID, locked = true, done = { [encounterID] = true } } }
--   Mock.raidInfo.asked   how many times the list of the saved instances was asked with RequestRaidInfo; the answer comes only
--                   when the test sends it: it changes Mock.lockouts and fires UPDATE_INSTANCE_INFO
--   Mock.lfg        = { [lfgID] = { min = 50, max = 56 } }
--   Mock.flags      = { afk = false, dead = false, taxi = false }; Mock.SetAFK(on) fires PLAYER_FLAGS_CHANGED
--   Mock.bossLevels = { [1] = 62 }   UnitLevel("boss1") .. ("boss5"); 0 when not set
--   Mock.questData  = { [812] = { l = 30, elite = true, tag = 81, repeatable = false, frequency = 0 } }
--   Mock.completed  = { [812] = true }; Mock.TurnIn(questID, xp, money) flags it, removes it from the log and fires
--                   QUEST_TURNED_IN(questID, xp, money)
--   Mock.questLoads = { questID, ... }   the quests asked with RequestLoadQuestByID; the answer comes only when the test
--                   sends it: Mock.LoadQuest(questID, data, success) sets Mock.questData[questID] = data (if given) and
--                   fires QUEST_DATA_LOAD_RESULT(questID, success ~= false)
--   Mock.map        = { best = 9411, x = 0.5, y = 0.5, sizes = { [9411] = { 3200, 2133 } },
--                       explored = { [9411] = { 90362 } }, overlays = { [9411] = { 1001 } },
--                       on = { [9410] = { 0.3, 0.6 } } }   the player's position on other maps that hold the current one
--                   An explored area answers on the whole map, or only inside its rectangle where the map has
--                   rectangles (Mock.map.rects, 71_content.lua), as in the client.
--   Mock.Discover(areaID, name) adds the area to the explored ones of the current map and fires
--                   UI_INFO_MESSAGE(its type, ERR_ZONE_EXPLORED with the name)
--   Mock.gameMessages = { [901] = "ERR_ZONE_EXPLORED", ... }   the name GetGameMessageInfo gives to a message type (the
--                   numbers are made up); none for the others
--   Mock.taxi       = { open = nil, nodes = { [9414] = { { nodeID = 23, state = 1 } } }, known = { [9414] = { 23 } } }
--   Mock.OpenTaxi(mapID) fires TAXIMAP_OPENED; Mock.LearnTaxi(mapID, nodeID) fires UI_INFO_MESSAGE(its type,
--                   ERR_NEWTAXIPATH)
--   Mock.professions = { { skillLine = 9171, rank = 225, max = 300 }, ... } (up to five: prof1, prof2, archaeology,
--                   fishing, cooking); Mock.SkillUp(i, rank) fires SKILL_LINES_CHANGED
--   Mock.recipes    = { open = false, list = { [92329] = true } }  (recipeID -> learned), line = the skill line of the
--                   open window, source = "linked" | "guild" | "member" | "npc" | "changing" (not the player's own),
--                   ready = false while the window loads; Mock.OpenTradeSkill(line, list) fires TRADE_SKILL_SHOW and
--                   TRADE_SKILL_LIST_UPDATE, Mock.CloseTradeSkill() TRADE_SKILL_CLOSE; Mock.LearnRecipe(id) fires
--                   NEW_RECIPE_LEARNED(id); Mock.Cast(spellID, castGUID) fires UNIT_SPELLCAST_SUCCEEDED("player")
--                   (C_TradeSkillUI.IsTradeSkill*, IsNPCCrafting, IsDataSourceChanging, GetBaseProfessionInfo)
--   Mock.pvp        = { hk = 0 }
local Mock, H = ...
local W = Mock.world

W.trackers = W.trackers or {
	details = nil,
	lockouts = {}, raidInfo = { asked = 0 }, lfg = {},
	flags = { afk = false, dead = false, taxi = false },
	bossLevels = {},
	questData = {}, completed = {},
	map = { best = nil, x = nil, y = nil, sizes = {}, explored = {}, overlays = {} },
	taxi = { open = nil, nodes = {}, known = {} },
	professions = {},
	recipes = { open = false, list = {} },
	pvp = { hk = 0 },
}
local S = W.trackers
Mock.raidInfo = S.raidInfo
Mock.lockouts, Mock.lfg, Mock.flags, Mock.bossLevels = S.lockouts, S.lfg, S.flags, S.bossLevels
Mock.questData, Mock.completed, Mock.map, Mock.taxi = S.questData, S.completed, S.map, S.taxi
Mock.professions, Mock.recipes, Mock.pvp = S.professions, S.recipes, S.pvp

ERR_ZONE_EXPLORED = "Discovered: %s"
ERR_ZONE_EXPLORED_XP = "Discovered %s: %d experience gained"
ERR_NEWTAXIPATH = "New flight path discovered!"

local EXPLORED, EXPLORED_XP, NEW_PATH = 901, 902, 903
Mock.gameMessages = { [EXPLORED] = "ERR_ZONE_EXPLORED", [EXPLORED_XP] = "ERR_ZONE_EXPLORED_XP",
	[NEW_PATH] = "ERR_NEWTAXIPATH" }

function GetGameMessageInfo(gameErrorIndex)
	if type(gameErrorIndex) ~= "number" then error("bad argument #1 to 'GetGameMessageInfo'", 2) end
	return Mock.gameMessages[gameErrorIndex]
end

-- Instances ----------------------------------------------------------------------------------------------------------
function Mock.EnterInstance(details)
	if details == nil then
		S.details = nil
		Mock.SetInstance(nil)
		return
	end
	S.details = { instanceID = details.instanceID, difficultyID = details.difficultyID or 1,
		maxPlayers = details.maxPlayers or 5, type = details.type or "party", lfgID = details.lfgID, name = details.name }
	Mock.SetInstance(S.details.type)
end

function GetInstanceInfo()
	local d = S.details
	if d and W.instance then
		return d.name or ("Instance " .. d.instanceID), d.type, d.difficultyID, "Normal", d.maxPlayers, 0, false, d.instanceID,
			d.maxPlayers, d.lfgID or 0, false
	end
	return "Test Zone", "none", 0, "", 0, 0, false, 0, 0, 0, false
end

C_RaidLocks = C_RaidLocks or {}
function C_RaidLocks.IsEncounterComplete(mapID, encounterID, difficultyID)
	for _, lock in ipairs(S.lockouts) do
		if lock.instanceID == mapID and (lock.difficultyID or 1) == difficultyID and lock.done
			and lock.done[encounterID] then
			return true
		end
	end
	return false
end

function GetNumSavedInstances() return #S.lockouts end

function RequestRaidInfo() S.raidInfo.asked = S.raidInfo.asked + 1 end

function GetSavedInstanceInfo(index)
	local lock = S.lockouts[index]
	if not lock then return nil end
	return "Instance " .. lock.instanceID, lock.lockoutID, 3600, lock.difficultyID or 1, lock.locked ~= false, false,
		0, true, 40, "Normal", 0, 0, false, lock.instanceID
end

function GetLFGDungeonInfo(lfgID)
	local d = S.lfg[lfgID]
	if not d then return nil end
	return "Dungeon " .. lfgID, 1, 0, d.min, d.max, d.max, d.min, d.max
end

-- Units --------------------------------------------------------------------------------------------------------------
local function isPlayer(unit) return unit == "player" or unit == nil end

function UnitIsAFK(unit) if isPlayer(unit) then return S.flags.afk == true end return false end
function UnitIsDeadOrGhost(unit) if isPlayer(unit) then return S.flags.dead == true end return false end
function UnitOnTaxi(unit) if isPlayer(unit) then return S.flags.taxi == true end return false end

function Mock.SetAFK(on)
	S.flags.afk = on and true or false
	Mock.Fire("PLAYER_FLAGS_CHANGED", "player")
end

local unitLevel = UnitLevel
function UnitLevel(unit)
	local i = type(unit) == "string" and tonumber(unit:match("^boss(%d)$"))
	if i then return S.bossLevels[i] or 0 end
	return unitLevel(unit)
end

-- Quests -------------------------------------------------------------------------------------------------------------
C_QuestLog = C_QuestLog or {}

local function inLog(questID)
	for i, q in ipairs(Mock.quests.list) do
		if q.questID == questID and not q.header then return i, q end
	end
	return nil
end

function C_QuestLog.GetQuestDifficultyLevel(questID)
	local d = S.questData[questID]
	if d and d.l then return d.l end
	local _, q = inLog(questID)
	return q and q.level or 0
end

function C_QuestLog.GetQuestTagInfo(questID)
	local d = S.questData[questID]
	if not d or (d.tag == nil and d.elite == nil) then return nil end
	return { tagName = "Tag", tagID = d.tag or 0, isElite = d.elite == true }
end

function C_QuestLog.IsRepeatableQuest(questID)
	local d = S.questData[questID]
	return d ~= nil and d.repeatable == true
end

function C_QuestLog.GetLogIndexForQuestID(questID) return (inLog(questID)) end

-- The quest log rows of 68_quests.lua get the frequency of Mock.questData.
local getInfo = C_QuestLog.GetInfo
function C_QuestLog.GetInfo(index)
	local info = getInfo(index)
	if info and info.questID then
		local d = S.questData[info.questID]
		info.frequency = d and d.frequency or 0
	end
	return info
end

function C_QuestLog.IsQuestFlaggedCompleted(questID) return S.completed[questID] == true end

function C_QuestLog.GetAllCompletedQuestIDs()
	local out = {}
	for id, done in pairs(S.completed) do if done then out[#out + 1] = id end end
	table.sort(out)
	return out
end

Mock.questLoads = {}
function C_QuestLog.RequestLoadQuestByID(questID) Mock.questLoads[#Mock.questLoads + 1] = questID end

function Mock.LoadQuest(questID, data, success)
	if data then S.questData[questID] = data end
	Mock.Fire("QUEST_DATA_LOAD_RESULT", questID, success ~= false)
end

function Mock.TurnIn(questID, xp, money)
	S.completed[questID] = true
	if inLog(questID) then Mock.quests.Remove(questID) end
	Mock.Fire("QUEST_TURNED_IN", questID, xp or 0, money or 0)
end

-- Map ----------------------------------------------------------------------------------------------------------------
C_Map = C_Map or {}
function C_Map.GetBestMapForUnit(unit) if isPlayer(unit) then return S.map.best end end

function C_Map.GetPlayerMapPosition(mapID, unit)
	if not isPlayer(unit) or W.instance then return nil end
	local there = S.map.on and S.map.on[mapID]
	if there then return { x = there[1], y = there[2] } end
	if mapID ~= S.map.best or not S.map.x then return nil end
	return { x = S.map.x, y = S.map.y }
end

function C_Map.GetMapWorldSize(mapID)
	local size = S.map.sizes[mapID]
	if not size then return 0, 0 end
	return size[1], size[2]
end

function CreateVector2D(x, y) return { x = x, y = y } end

C_MapExplorationInfo = C_MapExplorationInfo or {}
function C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, point)
	if type(point) ~= "table" or type(point.x) ~= "number" then error("bad position", 2) end
	local list = S.map.explored[mapID]
	if not list then return nil end
	local out = {}
	for i, a in ipairs(list) do out[i] = a end
	return out
end

function C_MapExplorationInfo.GetExploredMapTextures(mapID)
	local list = S.map.overlays[mapID]
	if not list then return {} end
	local out = {}
	for i, fileID in ipairs(list) do out[i] = { fileDataIDs = { fileID }, textureWidth = 256, textureHeight = 256 } end
	return out
end

function Mock.Discover(areaID, name)
	local mapID = S.map.best or error("Mock.Discover: no current map (Mock.map.best)", 2)
	S.map.explored[mapID] = S.map.explored[mapID] or {}
	table.insert(S.map.explored[mapID], areaID)
	Mock.Fire("UI_INFO_MESSAGE", EXPLORED, ERR_ZONE_EXPLORED:format(name or ("Area " .. areaID)))
end

-- Flight paths -------------------------------------------------------------------------------------------------------
function GetTaxiMapID() return S.taxi.open end

C_TaxiMap = C_TaxiMap or {}
function C_TaxiMap.GetAllTaxiNodes(mapID)
	local out = {}
	for i, node in ipairs(S.taxi.nodes[mapID] or {}) do out[i] = { nodeID = node.nodeID, state = node.state or 1 } end
	return out
end

function C_TaxiMap.GetTaxiNodesForMap(mapID)
	local known = {}
	for _, nodeID in ipairs(S.taxi.known[mapID] or {}) do known[nodeID] = true end
	local out = {}
	for _, node in ipairs(S.taxi.nodes[mapID] or {}) do
		out[#out + 1] = { nodeID = node.nodeID, isUndiscovered = not known[node.nodeID] }
	end
	for nodeID in pairs(known) do
		local listed = false
		for _, node in ipairs(S.taxi.nodes[mapID] or {}) do if node.nodeID == nodeID then listed = true end end
		if not listed then out[#out + 1] = { nodeID = nodeID, isUndiscovered = false } end
	end
	return out
end

function Mock.OpenTaxi(mapID)
	S.taxi.open = mapID
	Mock.Fire("TAXIMAP_OPENED", 1)
end

function Mock.LearnTaxi(mapID, nodeID)
	S.taxi.known[mapID] = S.taxi.known[mapID] or {}
	table.insert(S.taxi.known[mapID], nodeID)
	Mock.Fire("UI_INFO_MESSAGE", NEW_PATH, ERR_NEWTAXIPATH)
end

-- Professions --------------------------------------------------------------------------------------------------------
function GetProfessions()
	local p = S.professions
	return p[1] and 1 or nil, p[2] and 2 or nil, p[3] and 3 or nil, p[4] and 4 or nil, p[5] and 5 or nil
end

function GetProfessionInfo(index)
	local p = S.professions[index]
	if not p then return nil end
	return "Profession " .. p.skillLine, 136240, p.rank, p.max, 0, 0, p.skillLine, p.modifier or 0, 0, 0
end

function Mock.SkillUp(index, rank)
	local p = S.professions[index] or error("Mock.SkillUp: no profession " .. tostring(index), 2)
	p.rank = rank
	Mock.Fire("SKILL_LINES_CHANGED")
end

C_TradeSkillUI = C_TradeSkillUI or {}
function C_TradeSkillUI.GetAllRecipeIDs()
	if not S.recipes.open then return {} end
	local out = {}
	for id in pairs(S.recipes.list) do out[#out + 1] = id end
	table.sort(out)
	return out
end

function C_TradeSkillUI.GetRecipeInfo(recipeID)
	local learned = S.recipes.list[recipeID]
	if learned == nil then return nil end
	return { recipeID = recipeID, learned = learned == true, name = "Recipe " .. recipeID }
end

function C_TradeSkillUI.IsTradeSkillReady() return S.recipes.ready ~= false end
function C_TradeSkillUI.IsTradeSkillLinked() return S.recipes.source == "linked" end
function C_TradeSkillUI.IsTradeSkillGuild() return S.recipes.source == "guild" end
function C_TradeSkillUI.IsTradeSkillGuildMember() return S.recipes.source == "member" end
function C_TradeSkillUI.IsNPCCrafting() return S.recipes.source == "npc" end
function C_TradeSkillUI.IsDataSourceChanging() return S.recipes.source == "changing" end

function C_TradeSkillUI.GetBaseProfessionInfo()
	return { professionID = S.recipes.open and S.recipes.line or 0 }
end

-- The window of the profession `line` opens, showing `list` (recipeID -> learned; the current list without it).
function Mock.OpenTradeSkill(line, list)
	S.recipes.open, S.recipes.line = true, line
	if list then
		for id in pairs(S.recipes.list) do S.recipes.list[id] = nil end
		for id, learned in pairs(list) do S.recipes.list[id] = learned end
	end
	Mock.Fire("TRADE_SKILL_SHOW")
	Mock.Fire("TRADE_SKILL_LIST_UPDATE")
end

function Mock.CloseTradeSkill()
	S.recipes.open, S.recipes.source = false, nil
	Mock.Fire("TRADE_SKILL_CLOSE")
end

-- A successful cast of the player: UNIT_SPELLCAST_SUCCEEDED("player", castGUID, spellID).
function Mock.Cast(spellID, castGUID, unit)
	S.casts = (S.casts or 0) + 1
	Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", unit or "player", castGUID or ("Cast-3-0-0-0-" .. spellID .. "-" .. S.casts),
		spellID)
end

function Mock.LearnRecipe(recipeID)
	S.recipes.list[recipeID] = true
	Mock.Fire("NEW_RECIPE_LEARNED", recipeID)
end

-- PvP ----------------------------------------------------------------------------------------------------------------
function GetPVPLifetimeStats() return S.pvp.hk or 0, 0 end
