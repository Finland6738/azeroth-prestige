-- Zones: the areas of each zone and the continent of each zone, for Pathfinder (SPEC-03 §7.12.4, §7.12.8,
-- SPEC-01 §9.12). Lua 5.1. Pure data and pure functions: no game API, no _G. New in Azeroth Prestige.
--
-- Curation notes (SPEC-11 Q29, risk R13): nothing here is copied from a third-party database. The development export
-- reads the map tree, the map sizes and a point inside each explorable area from the client (src = "api"); a fix by
-- hand after watching the game has src = "obs". A zone enters only when several exports prove it complete (M2.13,
-- SPEC-11 Q34: tools/gen_content.py zone_proof). Until that export exists the table is empty: PAT_ZONE_FULL and
-- PAT_CONTINENT give no points, PAT_AREA still counts from the client's discoveries. Zones have no level
-- (SPEC-03 §7.12.7). Made-up sample data for the tests is in Tests/fixtures/content_sample.lua (never shipped). Raise
-- `version` whenever the content changes.
--
--   zones[uiMapID] = { c = continent uiMapID, w, h = size in yards, areas = { { a = areaID, x, y }, ... }, src }
--   (x, y: a normalised point inside the area). The continents are derived from `c` (Set, and at load).
local _, ns = ...
local Zones = { version = 1, zones = {} }
ns.Zones, ns.modules = Zones, ns.modules or {}
ns.modules.Zones = Zones

local type, pairs, ipairs = type, pairs, ipairs
local tsort = table.sort

local continents, areaZone = {}, {}   -- continent -> sorted zone ids; areaID -> zone id (rebuilt by Set)

local function index()
	continents, areaZone = {}, {}
	for mapID, zone in pairs(Zones.zones) do
		if type(zone) == "table" then
			if type(zone.c) == "number" then
				continents[zone.c] = continents[zone.c] or {}
				continents[zone.c][#continents[zone.c] + 1] = mapID
			end
			for _, area in ipairs(type(zone.areas) == "table" and zone.areas or {}) do
				if type(area) == "table" and area.a ~= nil then areaZone[area.a] = mapID end
			end
		end
	end
	for _, list in pairs(continents) do tsort(list) end
end

function Zones.Zone(mapID) return Zones.zones[mapID] end

-- The zone that has the area, nil when unknown.
function Zones.ZoneOfArea(areaID) return areaZone[areaID] end

-- The zone ids of a continent, sorted; an empty list when unknown.
function Zones.ZonesOf(continentID)
	local out = {}
	for i, mapID in ipairs(continents[continentID] or {}) do out[i] = mapID end
	return out
end

-- The continent ids, sorted.
function Zones.Continents()
	local out = {}
	for c in pairs(continents) do out[#out + 1] = c end
	tsort(out)
	return out
end

-- The key of the content: the version and the number of zones and areas, "1:0:0". The backfill keeps it with the
-- areas and taxi sources and runs them again when it changes (SPEC-03 §7.12.6), so a zone added by a later version
-- is still imported for a character that installed an earlier one.
function Zones.ContentKey()
	local zones, areas = 0, 0
	for _, zone in pairs(Zones.zones) do
		zones = zones + 1
		if type(zone) == "table" and type(zone.areas) == "table" then areas = areas + #zone.areas end
	end
	return ("%s:%d:%d"):format(tostring(Zones.version), zones, areas)
end

-- Replaces the content (the content block below, written by tools/gen_content.py, or a fixture in the tests).
function Zones.Set(data)
	data = type(data) == "table" and data or {}
	Zones.version = data.version or Zones.version
	Zones.zones = type(data.zones) == "table" and data.zones or {}
	index()
end

-- @content-begin: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with
-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".
Zones.Set({
	version = 1,
	zones = {},
})
-- @content-end
