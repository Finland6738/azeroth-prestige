-- Compat, the maps and the flight paths (SPEC-01 §9.7.5). A part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, call, str = tools.api, tools.first, tools.field, tools.call, tools.str
local num, int, id = tools.num, tools.int, tools.id
local Safe = LibStub("AzerothLib-Safe-1.0")
local type = type

api(180, {
	{ id = "Map.Best", path = "C_Map.GetBestMapForUnit", note = "🔍 I14" },
	{ id = "Map.Position", path = "C_Map.GetPlayerMapPosition", note = "🔍 I14" },
	{ id = "Map.WorldSize", path = "C_Map.GetMapWorldSize", note = "🔍 I14" },
	{ id = "Map.ExploredAreas", path = "C_MapExplorationInfo.GetExploredAreaIDsAtPosition", note = "🔍 I12" },
	{ id = "Map.ExploredAreas", path = "CreateVector2D", note = "a plain { x, y } without it" },
	{ id = "Map.ExploredOverlays", path = "C_MapExplorationInfo.GetExploredMapTextures", note = "🔍 I12" },
	{ id = "Taxi.MapID", path = "GetTaxiMapID", note = "🔍 I13" },
	{ id = "Taxi.Nodes", path = "C_TaxiMap.GetAllTaxiNodes", note = "🔍 I13" },
	{ id = "Taxi.KnownOnMap", path = "C_TaxiMap.GetTaxiNodesForMap", note = "🔍 I13" },
})
api(240, {
	{ id = "Map.Info", path = "C_Map.GetMapInfo", note = "🔍 Q29" },
	{ id = "Map.Children", path = "C_Map.GetMapChildrenInfo", note = "🔍 Q29" },
	{ id = "Map.AreaName", path = "C_Map.GetAreaInfo", note = "🔍 Q29" },
})

---------------------------------------------------------------------------------------------------------------------
-- Map and flight paths (the trackers of M2, SPEC-01 §9.12.3, all 🔍)
---------------------------------------------------------------------------------------------------------------------
local Map = {}
Compat.Map = Map

local function unit01(v)
	v = num(v)
	if v and v >= 0 and v <= 1 then return v end
	return nil
end

-- The uiMapID the player is on, nil when unknown (🔍 I14).
function Map.Best() return id(first("C_Map.GetBestMapForUnit", "player")) end

-- The player's normalised position on the map: x, y in [0, 1]; nil when unknown (inside instances the client gives
-- none, 🔍 I14).
function Map.Position(mapID)
	if not id(mapID) then return nil end
	local pos = first("C_Map.GetPlayerMapPosition", mapID, "player")
	local x, y = unit01(field(pos, "x")), unit01(field(pos, "y"))
	if x and y then return x, y end
	return nil
end

-- The size of the map in yards: w, h above 0; nil when unknown (the fallback is w, h of Data/Zones.lua, 🔍 I14).
function Map.WorldSize(mapID)
	if not id(mapID) then return nil end
	local v = call("C_Map.GetMapWorldSize", mapID)
	local w, h = v and num(v[1]), v and num(v[2])
	if w and h and w > 0 and h > 0 then return w, h end
	return nil
end

-- A set of ids out of a list the client gave; nil when it is not a table.
local function idSet(list, key, max)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, max do
		local entry = field(list, i)
		if entry == nil then break end
		local v = id(key and field(entry, key) or entry)
		if v then out[v] = true end
	end
	return out
end

Map.MAX = 500

-- The areas explored at a point of the map: { [areaID] = true }; nil when the client does not answer (🔍 I12).
function Map.ExploredAreas(mapID, x, y)
	if not (id(mapID) and unit01(x) and unit01(y)) then return nil end
	local point = first("CreateVector2D", x, y)
	if type(point) ~= "table" then point = { x = x, y = y } end
	return idSet(first("C_MapExplorationInfo.GetExploredAreaIDsAtPosition", mapID, point), nil, Map.MAX)
end

-- The file ids of the explored overlays of a map: { [fileID] = true } (the fallback of I12); nil when unknown.
function Map.ExploredOverlays(mapID)
	if not id(mapID) then return nil end
	local list = first("C_MapExplorationInfo.GetExploredMapTextures", mapID)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, Map.MAX do
		local info = field(list, i)
		if info == nil then break end
		local ids = field(info, "fileDataIDs")
		for j = 1, 50 do
			local f = id(field(ids, j))
			if not f then break end
			out[f] = true
		end
	end
	return out
end

Map.TYPE_CONTINENT, Map.TYPE_ZONE = 2, 3   -- Enum.UIMapType
Map.MAX_CHILDREN = 1000

-- One map of the map tree: { mapID, name, mapType, parent }, nil when its id is not readable (🔍 Q29).
local function mapInfo(info)
	local mapID = id(field(info, "mapID"))
	if not mapID then return nil end
	return { mapID = mapID, name = str(field(info, "name")), mapType = int(field(info, "mapType")),
		parent = id(field(info, "parentMapID")) }
end

-- The map of an id: { mapID, name, mapType, parent }; nil when unknown.
function Map.Info(mapID)
	if not id(mapID) then return nil end
	return mapInfo(first("C_Map.GetMapInfo", mapID))
end

-- Every map of the type below the map (all descendants), each as Map.Info gives it; nil when the client does not
-- answer. An entry whose id is not readable is left out, and counted in the second result.
function Map.Children(mapID, mapType)
	if not id(mapID) then return nil end
	local list = first("C_Map.GetMapChildrenInfo", mapID, mapType, true)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out, skipped = {}, 0
	for i = 1, Map.MAX_CHILDREN do
		local entry = field(list, i)
		if entry == nil then break end
		local info = mapInfo(entry)
		if info then out[#out + 1] = info else skipped = skipped + 1 end
	end
	return out, skipped
end

-- The name of an area, nil when unknown.
function Map.AreaName(areaID)
	if not id(areaID) then return nil end
	return str(first("C_Map.GetAreaInfo", areaID))
end

local Taxi = {}
Compat.Taxi = Taxi
Taxi.MAX = 300

-- The uiMapID of the flight map open now (🔍 I13), nil when none.
function Taxi.MapID() return id(first("GetTaxiMapID")) end

-- The nodes of the open flight map: { [nodeID] = state } (Enum.FlightPathState: 0 current, 1 reachable,
-- 2 unreachable); nil when the client does not answer (🔍 I13).
function Taxi.Nodes(mapID)
	if not id(mapID) then return nil end
	local list = first("C_TaxiMap.GetAllTaxiNodes", mapID)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, Taxi.MAX do
		local node = field(list, i)
		if node == nil then break end
		local nodeID, state = id(field(node, "nodeID")), int(field(node, "state"))
		if nodeID and state then out[nodeID] = state end
	end
	return out
end

-- The nodes of a map the player knows, from anywhere: { [nodeID] = true }; nil when unknown (🔍 I13).
function Taxi.KnownOnMap(mapID)
	if not id(mapID) then return nil end
	local list = first("C_TaxiMap.GetTaxiNodesForMap", mapID)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, Taxi.MAX do
		local node = field(list, i)
		if node == nil then break end
		local nodeID = id(field(node, "nodeID"))
		if nodeID and field(node, "isUndiscovered") ~= true then out[nodeID] = true end
	end
	return out
end
