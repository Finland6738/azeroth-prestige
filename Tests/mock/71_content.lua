-- Mock client, part 7e: what the content export of development builds reads (Commands/Export.lua, SPEC-03 §7.12.8,
-- SPEC-11 Q29). New in Azeroth Prestige (step M2.10).
--
-- Imitates: EJ_GetNumTiers, EJ_SelectTier, EJ_GetInstanceByIndex, EJ_GetEncounterInfoByIndex, C_Map.GetMapInfo,
-- C_Map.GetMapChildrenInfo, C_Map.GetAreaInfo; and extends two functions of 69_trackers.lua: GetLFGDungeonInfo gives
-- the name, the size (13th value) and the instance id (23rd), and C_MapExplorationInfo.GetExploredAreaIDsAtPosition
-- answers by the position on a map that has rectangles. Dump: every function is in api.json (the shapes of
-- UiMapDetails come from it); the positions of the values in EJ_GetInstanceByIndex (11th = instance id),
-- EJ_GetEncounterInfoByIndex (7th = encounter id) and GetLFGDungeonInfo are those of the retail client, and how Forever
-- answers is the probe's to say (🔍 Q29): this mock answers as Core/Compat.lua assumes, nothing more.
--
-- Configure (kept across Mock.Reload):
--   Mock.journal = { tiers = { { dungeons = { { journalID, instanceID, name, encounters = { { id, name } } } },
--                                raids = { ... } } } }   (EJ_GetNumTiers = the number of tiers)
--   Mock.lfg[lfgID] = { min, max, size, instanceID, name }   (the table of 69_trackers.lua)
--   Mock.maps = { [mapID] = { name, type = Enum.UIMapType number, parent = mapID } }
--   Mock.map.rects = { [mapID] = { { a = areaID, x1, y1, x2, y2 } } }: on such a map an explored area answers only
--                    for the points inside its rectangle (without rects the whole explored list answers, as before)
--   Mock.areaNames = { [areaID] = name }
local Mock, H = ...
local W = Mock.world

W.content = W.content or { journal = { tiers = {} }, maps = {}, areaNames = {}, tier = 1 }
local S = W.content
Mock.journal, Mock.maps, Mock.areaNames = S.journal, S.maps, S.areaNames
Mock.map.rects = Mock.map.rects or {}

-- Encounter Journal -----------------------------------------------------------------------------------------------
function EJ_GetNumTiers() return #S.journal.tiers end
function EJ_SelectTier(tier) S.tier = tier end

function EJ_GetInstanceByIndex(index, isRaid)
	local tier = S.journal.tiers[S.tier or 1]
	local inst = tier and (isRaid and tier.raids or tier.dungeons or {})[index]
	if not inst then return nil end
	return inst.journalID, inst.name, "", 0, 0, 0, 0, inst.mapID or 0, "", true, inst.instanceID
end

function EJ_GetEncounterInfoByIndex(index, journalID)
	for _, tier in ipairs(S.journal.tiers) do
		for _, list in ipairs({ tier.dungeons or {}, tier.raids or {} }) do
			for _, inst in ipairs(list) do
				if inst.journalID == journalID then
					local e = (inst.encounters or {})[index]
					if not e then return nil end
					return e.name, "", index, 0, "", journalID, e.id, inst.instanceID
				end
			end
		end
	end
	return nil
end

-- LFG dungeons ----------------------------------------------------------------------------------------------------
function GetLFGDungeonInfo(lfgID)
	local d = Mock.lfg[lfgID]
	if not d then return nil end
	return d.name or ("Dungeon " .. lfgID), 1, 0, d.min, d.max, d.max, d.min, d.max, 0, 0, "", 1, d.size or 5, "",
		false, 0, 1, false, "", 0, false, 0, d.instanceID or 0
end

-- Map tree --------------------------------------------------------------------------------------------------------
local function details(mapID)
	local m = S.maps[mapID]
	if not m then return nil end
	return { mapID = mapID, name = m.name or ("Map " .. mapID), mapType = m.type or 3, parentMapID = m.parent or 0,
		flags = 0 }
end

function C_Map.GetMapInfo(mapID) return details(mapID) end

function C_Map.GetMapChildrenInfo(mapID, mapType, allDescendants)
	local function below(id)
		local node = S.maps[id]
		for _ = 1, 20 do
			if not node or not node.parent then return false end
			if node.parent == mapID then return true end
			if not allDescendants then return false end
			node = S.maps[node.parent]
		end
		return false
	end
	local ids = {}
	for id, m in pairs(S.maps) do
		if below(id) and (mapType == nil or (m.type or 3) == mapType) then ids[#ids + 1] = id end
	end
	table.sort(ids)
	local out = {}
	for i, id in ipairs(ids) do out[i] = details(id) end
	return out
end

function C_Map.GetAreaInfo(areaID) return S.areaNames[areaID] end

-- Explored areas by position ---------------------------------------------------------------------------------------
local exploredAt = C_MapExplorationInfo.GetExploredAreaIDsAtPosition
function C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, point)
	local list = exploredAt(mapID, point)
	local rects = Mock.map.rects[mapID]
	if not list or not rects then return list end
	local explored = {}
	for _, a in ipairs(list) do explored[a] = true end
	local out = {}
	for _, r in ipairs(rects) do
		if explored[r.a] and point.x >= r.x1 and point.x <= r.x2 and point.y >= r.y1 and point.y <= r.y2 then
			out[#out + 1] = r.a
		end
	end
	return out
end
