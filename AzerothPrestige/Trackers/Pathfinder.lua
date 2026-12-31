-- Trackers/Pathfinder: sub-zones, whole zones, continents, flight paths and curated secrets (SPEC-03 §7.3, §7.12.4,
-- SPEC-01 §9.12.2, §17, SPEC-11 Q28, Q29, R11). Lua 5.1. New in Azeroth Prestige (step M2.5), behind the switch
-- "pathfinder".
--
-- Every source is still an assumption (🔍 I12-I15, SPEC-03 §7.12.10) until the M0 probe runs: the client is read only
-- through ns.Compat (guarded calls), a secret value is skipped, and only the primary sources are used (the fallbacks,
-- the explored overlays and the nodes known from anywhere, wait for M0.9 and the backfill). PAT_LEGACY has no code
-- (🔍 V7, I11, risk R11): no Legacy source is known until M0.9, so the rule stays disabled.
--
-- Every rule is one-time, so running back and forth over a border gives nothing. PAT_ZONE_FULL and PAT_CONTINENT need
-- Data/Zones.lua (empty until the development export, Q29); PAT_SECRET needs Data/Secrets.lua (empty until the owner
-- chooses and measures the places, Q28): while that list is empty no timer of the polling ever starts.
--
-- Saved state, CharDB.trackers.pathfinder (SPEC-04 §10.1):
--   taxi = { [taxiMapID] = { [nodeID] = true } }   the baseline of each flight map: the nodes seen known, never lowered
-- The baseline of the explored areas is of the session only.
local _, ns = ...
local Pathfinder = {}
ns.Pathfinder, ns.modules = Pathfinder, ns.modules or {}
ns.modules.Pathfinder = Pathfinder

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs = type, pairs, ipairs
local mathSqrt, huge = math.sqrt, math.huge
local tsort = table.sort

Pathfinder.SECRET_RANGE = 500      -- yards: within this distance of a secret the position is read at SECRET_HZ (§17)
Pathfinder.SECRET_HZ = 1
Pathfinder.COARSE_EVERY = 10       -- seconds between two coarse checks, on a map with secrets left (§17)
Pathfinder.NEW_TAXI_WINDOW = 5     -- seconds between ERR_NEWTAXIPATH and the reading of the nodes
Pathfinder.AREA_RETRIES = { 1, 1 } -- a discovery with no new area yet is read again 1 s and 2 s after the signal
Pathfinder.BASELINE_DELAY = 5      -- seconds after a zone change before what is explored there joins the baseline
Pathfinder.CURRENT_STATE = 0       -- Enum.FlightPathState: Current (🔍 I13)
Pathfinder.KNOWN_STATES = { [0] = true, [1] = true }   -- Current, Reachable; 2 is Unreachable (🔍 I13)
local POLL_TAG, COARSE_TAG = "pathfinder.secret", "pathfinder.coarse"
local BASELINE_TAG = "pathfinder.baseline"

-- What this session knows and does not save.
local session = {
	explored = {},   -- uiMapID -> { [areaID] = true }: what was seen explored on that map
	newPath = nil,   -- the time of the last ERR_NEWTAXIPATH still waiting for its node
}

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end

local function serverNow() return ns.Compat.Time.Server() end

-- The player's map and normalised position, nil when the client does not give them (inside instances too).
local function whereAmI()
	local mapID = ns.Compat.Map.Best()
	if not mapID then return nil end
	local x, y = ns.Compat.Map.Position(mapID)
	if not x then return nil end
	return mapID, x, y
end

local function sortedKeys(set)
	local out = {}
	for key in pairs(set) do out[#out + 1] = key end
	tsort(out)
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Pure
---------------------------------------------------------------------------------------------------------------------
-- The distance in yards between two normalised points of a map w yards wide and h yards high; nil for a bad input.
function Pathfinder.Distance(x1, y1, x2, y2, w, h)
	if not (finite(x1) and finite(y1) and finite(x2) and finite(y2) and finite(w) and finite(h)) then return nil end
	if w <= 0 or h <= 0 then return nil end
	local dx, dy = (x1 - x2) * w, (y1 - y2) * h
	return mathSqrt(dx * dx + dy * dy)
end

---------------------------------------------------------------------------------------------------------------------
-- Zones and continents
---------------------------------------------------------------------------------------------------------------------
local function consumed(ruleId, kind, id)
	local k = ns.Trackers.Key(kind, id)
	return k ~= nil and Pathfinder.tracker:Consumed(ruleId, k)
end

-- true when Data/Zones.lua knows the areas of the zone and PAT_AREA used every one of them (live or backfilled).
function Pathfinder.ZoneComplete(zoneID)
	local zone = ns.Zones.Zone(zoneID)
	local areas = type(zone) == "table" and zone.areas
	if type(areas) ~= "table" or #areas == 0 then return false end
	for _, area in ipairs(areas) do
		if type(area) ~= "table" or not consumed("PAT_AREA", "area", area.a) then return false end
	end
	return true
end

-- true when Data/Zones.lua knows the zones of the continent and PAT_ZONE_FULL used every one of them.
function Pathfinder.ContinentComplete(continentID)
	local zones = ns.Zones.ZonesOf(continentID)
	if #zones == 0 then return false end
	for _, zoneID in ipairs(zones) do
		if not consumed("PAT_ZONE_FULL", "zone", zoneID) then return false end
	end
	return true
end

-- PAT_ZONE_FULL and then PAT_CONTINENT, after the area areaID was recorded.
local function checkZone(tracker, areaID, t)
	local zoneID = ns.Zones.ZoneOfArea(areaID)
	if not zoneID or not Pathfinder.ZoneComplete(zoneID) then return end
	if not consumed("PAT_ZONE_FULL", "zone", zoneID) then
		tracker:Record("PAT_ZONE_FULL", ns.Trackers.Key("zone", zoneID), nil, { t = t })
	end
	local continentID = ns.Zones.Zone(zoneID).c
	if continentID and Pathfinder.ContinentComplete(continentID)
		and not consumed("PAT_CONTINENT", "cont", continentID) then
		tracker:Record("PAT_CONTINENT", ns.Trackers.Key("cont", continentID), nil, { t = t })
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Areas
---------------------------------------------------------------------------------------------------------------------
local function knownOn(mapID)
	local known = session.explored[mapID]
	if not known then
		known = {}
		session.explored[mapID] = known
	end
	return known
end

-- Records every area explored at the point that was not in the baseline and whose key is free. true when there was one.
local function discover(tracker, mapID, x, y, t)
	local areas = ns.Compat.Map.ExploredAreas(mapID, x, y)
	if not areas or not tracker:HasKey() then return false end   -- no key: the signal is read again (seek)
	local known = knownOn(mapID)
	local found = false
	for _, areaID in ipairs(sortedKeys(areas)) do
		if not known[areaID] then
			known[areaID] = true
			local k = ns.Trackers.Key("area", areaID)
			if k and not tracker:Consumed("PAT_AREA", k) then
				found = true
				tracker:Record("PAT_AREA", k, nil, { t = t })
				checkZone(tracker, areaID, t)
			end
		end
	end
	return found
end

-- After the client's message: the point of the signal is read until it shows the new area, for 2 seconds.
local function seek(tracker, mapID, x, y, t, attempt)
	if discover(tracker, mapID, x, y, t) then return end
	local wait = Pathfinder.AREA_RETRIES[attempt]
	if not wait then return end
	-- no key: the search of another discovery waits beside this one, and a shared key would lose an area and its points
	ns.Timers:After(wait, function()
		if tracker:On() then seek(tracker, mapID, x, y, t, attempt + 1) end
	end)
end

-- strong: the "Discovered" message. The other signal (MAP_EXPLORATION_UPDATED) says less, so it counts only against a
-- baseline of the map already taken: without one an area explored long ago could not be told from a new one.
local function onDiscovery(tracker, strong)
	local mapID, x, y = whereAmI()
	if not mapID then
		if strong then tracker:Skip("NO_DATA") end
		return
	end
	if strong then
		seek(tracker, mapID, x, y, serverNow(), 1)
	elseif session.explored[mapID] then
		discover(tracker, mapID, x, y, serverNow())
	end
end

-- What is explored where the zone changed joins the baseline, later: a discovery of that moment is signalled first.
local function takeBaseline(tracker)
	local mapID, x, y = whereAmI()
	if not mapID then return end
	ns.Timers:After(Pathfinder.BASELINE_DELAY, function()
		if not tracker:On() then return end
		local areas = ns.Compat.Map.ExploredAreas(mapID, x, y)
		if not areas or not tracker:HasKey() then return end
		local known = knownOn(mapID)
		for areaID in pairs(areas) do known[areaID] = true end
	end, BASELINE_TAG)
end

---------------------------------------------------------------------------------------------------------------------
-- Flight paths
---------------------------------------------------------------------------------------------------------------------
-- The open flight map against its baseline. The first reading of a map is the baseline (those nodes are the backfill's),
-- except the node just learned: the current one, within NEW_TAXI_WINDOW of ERR_NEWTAXIPATH.
local function checkTaxi(tracker)
	local mapID = ns.Compat.Taxi.MapID()
	if not mapID then return end
	local nodes = ns.Compat.Taxi.Nodes(mapID)
	if not nodes then return tracker:Skip("NO_DATA") end
	local known = {}
	for _, nodeID in ipairs(sortedKeys(nodes)) do
		if Pathfinder.KNOWN_STATES[nodes[nodeID]] then known[#known + 1] = nodeID end
	end
	if #known == 0 then return end   -- nothing readable yet: an empty baseline would make every node new
	if not tracker:HasKey() then return end
	local state = tracker:State()
	if type(state.taxi) ~= "table" then state.taxi = {} end
	local baseline = state.taxi[mapID]
	local firstVisit = type(baseline) ~= "table"
	if firstVisit then
		baseline = {}
		state.taxi[mapID] = baseline
	end
	local t = serverNow()
	local learnedAt = session.newPath
	if learnedAt and t - learnedAt > Pathfinder.NEW_TAXI_WINDOW then learnedAt = nil end
	for _, nodeID in ipairs(known) do
		local learned = learnedAt ~= nil and nodes[nodeID] == Pathfinder.CURRENT_STATE
		if learned then session.newPath = nil end
		if learned or (not firstVisit and not baseline[nodeID]) then
			local k = ns.Trackers.Key("node", nodeID)
			if k and not tracker:Consumed("PAT_FLIGHT", k) then
				tracker:Record("PAT_FLIGHT", k, nil, { t = learned and learnedAt or t })
			end
		end
		baseline[nodeID] = true
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Secrets (SPEC-01 §17: coarse check at zone changes and every 10 s, 1 Hz only near a secret, never in instances)
---------------------------------------------------------------------------------------------------------------------
local function stopSecrets()
	ns.Timers:Cancel(POLL_TAG)
	ns.Timers:Cancel(COARSE_TAG)
end

-- The player's map and its secrets still to be found, or nil when there is nothing to watch: no secret at all, the
-- switch off, inside an instance (or the client does not say), or no secret left on this map.
local function watched(tracker)
	if #ns.Secrets.list == 0 or not tracker:On() then return nil end
	if ns.Compat.Instance.Info() ~= false then return nil end
	local mapID = ns.Compat.Map.Best()
	if not mapID or not ns.Secrets.HasMap(mapID) then return nil end
	local list = {}
	for _, s in ipairs(ns.Secrets.OnMap(mapID)) do
		local k = ns.Trackers.Key("sec", s.id)
		if k and finite(s.x) and finite(s.y) and finite(s.r) and finite(s.v)
			and not tracker:Consumed("PAT_SECRET", k) then
			list[#list + 1] = { s = s, k = k }
		end
	end
	if #list == 0 then return nil end
	return mapID, list
end

-- A secret counts on foot: not from a flight path, not as a ghost (without an answer from the client it counts).
local function onFoot()
	local Unit = ns.Compat.Unit
	return Unit.OnTaxi("player") ~= true and Unit.IsDeadOrGhost("player") ~= true
end

-- One reading of the position: records the secrets in reach. Returns the distance in yards of the nearest one not
-- recorded (nil when unknown or none) and how many are still to be found.
local function look(tracker, mapID, list)
	local x, y = ns.Compat.Map.Position(mapID)
	if not x then return nil, #list end
	local w, h = ns.Compat.Map.WorldSize(mapID)
	if not w then
		local zone = ns.Zones.Zone(mapID)
		w, h = zone and zone.w, zone and zone.h
	end
	local nearest, left = nil, #list
	for _, entry in ipairs(list) do
		local s = entry.s
		local d = Pathfinder.Distance(x, y, s.x, s.y, w, h)
		if not d then
			tracker:Skip("NO_DATA")   -- the size of the map is unknown
		elseif d <= s.r and onFoot() and tracker:Record("PAT_SECRET", entry.k, { v = s.v }, { t = serverNow() }) then
			left = left - 1
		elseif not nearest or d < nearest then
			nearest = d
		end
	end
	return nearest, left
end

-- The coarse check and every tick of the polling: starts and stops the two timers.
local function checkSecrets(tracker)
	local mapID, list = watched(tracker)
	if not mapID then return stopSecrets() end
	local nearest, left = look(tracker, mapID, list)
	if left == 0 then return stopSecrets() end
	if not ns.Timers:Waiting(COARSE_TAG) then
		ns.Timers:Every(Pathfinder.COARSE_EVERY, function()
			if not ns.Timers:Waiting(POLL_TAG) then checkSecrets(tracker) end   -- while polling, 1 Hz is all (§17)
		end, COARSE_TAG)
	end
	if not nearest or nearest > Pathfinder.SECRET_RANGE then
		ns.Timers:Cancel(POLL_TAG)
	elseif not ns.Timers:Waiting(POLL_TAG) then
		ns.Timers:Every(1 / Pathfinder.SECRET_HZ, function() checkSecrets(tracker) end, POLL_TAG)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The tracker
---------------------------------------------------------------------------------------------------------------------
-- UI_INFO_MESSAGE(errorType, message): the discovery of an area or of a flight path.
local function onMessage(tracker, message)
	if Safe.IsSecret(message) then return tracker:Skip("SECRET") end
	local Text = ns.Compat.Text
	if Text.Matches("ERR_NEWTAXIPATH", message) then
		session.newPath = serverNow()
		checkTaxi(tracker)
	elseif Text.Matches("ERR_ZONE_EXPLORED", message) or Text.Matches("ERR_ZONE_EXPLORED_XP", message) then
		onDiscovery(tracker, true)
	end
end

local function onZone(tracker)
	takeBaseline(tracker)
	checkSecrets(tracker)
end

local function start(tracker)
	tracker:Listen("UI_INFO_MESSAGE", function(_, message) onMessage(tracker, message) end)
	tracker:Listen("MAP_EXPLORATION_UPDATED", function() onDiscovery(tracker, false) end)
	tracker:Listen("TAXIMAP_OPENED", function() checkTaxi(tracker) end)
	tracker:Listen("TAXI_NODE_STATUS_CHANGED", function() checkTaxi(tracker) end)
	for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
		"PLAYER_ENTERING_WORLD" }) do
		tracker:Listen(event, function() onZone(tracker) end)
	end
	onZone(tracker)
end

-- The character has its key: the flight map, if it is still open, and the baseline of the areas are read now.
local function retry(tracker)
	checkTaxi(tracker)
	takeBaseline(tracker)
end

Pathfinder.tracker = ns.Trackers.Register("pathfinder", { switch = "pathfinder", cat = "PAT", start = start,
	retry = retry })
