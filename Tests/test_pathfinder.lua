-- Trackers/Pathfinder.lua (M2.5, SPEC-03 §7.3, §7.12.4, SPEC-01 §9.12.2, §17, SPEC-02 §8.6.2, SPEC-11 Q28, Q29, R11):
-- the discovered sub-zones, the whole zones and continents, the flight paths, the curated secrets and their polling
-- within the budget, the disabled Legacy rule, and the switch. The content here is made up (never shipped). New in
-- Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC; Mock.StepClock moves it without running the timers, Mock.Advance runs
-- them.
local ZONE, OTHER_ZONE, FAR_ZONE = 9411, 9412, 9421
local CONTINENT = 9414
local A1, A2, A3, A4 = 90362, 90363, 90370, 90401
local TAXI = 9414
-- Secret s01 of the sample content: map 9411 (3200 x 2133 yards), radius 15 yards, 250 PP.
local SX, SY = 0.4512, 0.3301

local function P() return NS.Pathfinder end
local function tracker() return NS.Pathfinder.tracker end
local function ledger() return AzerothPrestigeCharDB.ledger end
local function saved() return AzerothPrestigeCharDB.trackers.pathfinder end
local function skipped() return tracker().skipped end

local function events(rule)
	local out = {}
	for _, ev in ipairs(ledger()) do
		if not rule or ev.r == rule then out[#out + 1] = ev end
	end
	return out
end
local function count(rule) return #events(rule) end
local function points() return NS.Ledger:Points().PAT or 0 end
local function at(k)
	for _, ev in ipairs(ledger()) do
		if ev.k == k then return ev end
	end
	fail("no event " .. k)
end
local function only(rule)
	local list = events(rule)
	eq(#list, 1, "events of " .. tostring(rule))
	return list[1]
end

local function on(level)
	return function(M)
		M.features = { pathfinder = true, backfill = false }
		M.player.level = level or 30
	end
end

local function content() NS.Zones.Set(T.fixture("content_sample").zones) end
local function secrets(list)
	NS.Secrets.Set(list and { version = 1, list = list } or T.fixture("content_sample").secrets)
end

local function helper(level) Mock.group.Set{ members = { { level = level or 45 } } } end
local function alone()
	Mock.group.Leave()
	Mock.StepClock(10)
end

-- The player stands on the map at x, y; `explored` is what the client says is explored there.
local function stand(mapID, x, y, explored)
	Mock.map.best, Mock.map.x, Mock.map.y = mapID, x or 0.5, y or 0.5
	Mock.map.sizes[ZONE] = Mock.map.sizes[ZONE] or { 3200, 2133 }
	if explored then Mock.map.explored[mapID] = explored end
end

-- The player walks into the unexplored area: the client marks it explored and says "Discovered".
local function discover(areaID, mapID)
	stand(mapID or ZONE, 0.5, 0.5, {})
	Mock.Discover(areaID)
end

local function crossing(mapID, areas)
	stand(mapID, 0.5, 0.5, areas)
	Mock.Fire("ZONE_CHANGED")
end

local function message(text) Mock.Fire("UI_INFO_MESSAGE", 0, text) end

local function nodes(list) Mock.taxi.nodes[TAXI] = list end
local function node(id, state) return { nodeID = id, state = state or 1 } end
local function open() Mock.OpenTaxi(TAXI) end

local function polling() return NS.Timers:Waiting("pathfinder.secret") end
local function watching() return NS.Timers:Waiting("pathfinder.coarse") end

-- Counts the readings of the player's position from now on.
local function positionReads()
	local n = 0
	local real = C_Map.GetPlayerMapPosition
	C_Map.GetPlayerMapPosition = function(...)
		n = n + 1
		return real(...)
	end
	return function() return n end
end

-- The player stands `yards` east of the secret s01, and the zone event that makes the tracker look.
local function nearSecret(yards)
	stand(ZONE, SX + yards / 3200, SY)
	Mock.Fire("ZONE_CHANGED")
end

---------------------------------------------------------------------------------------------------------------------
describe("the constants and the distance (pure)", function()
	it("has the constants of SPEC-01 §9.12.2 and §17", function()
		eq(P().SECRET_RANGE, 500)
		eq(P().SECRET_HZ, 1)
		eq(P().COARSE_EVERY, 10)
		eq(P().NEW_TAXI_WINDOW, 5)
		eq(P().BASELINE_DELAY, 5)
		deepEq(P().AREA_RETRIES, { 1, 1 })
		deepEq(P().KNOWN_STATES, { [0] = true, [1] = true })
	end)

	it("measures yards between two normalised points of a map", function()
		near(P().Distance(0, 0, 1, 0, 3200, 2133), 3200, 1e-9)
		near(P().Distance(0, 0, 0, 1, 3200, 2133), 2133, 1e-9)
		near(P().Distance(0.1, 0.1, 0.4, 0.5, 1000, 1000), 500, 1e-9)
		eq(P().Distance(0.2, 0.2, 0.2, 0.2, 100, 100), 0)
	end)

	it("gives no distance for a bad point or size", function()
		local D = P().Distance
		isNil(D(nil, 0, 1, 0, 100, 100))
		isNil(D(0, 0, 1, 0, nil, 100))
		isNil(D(0, 0, 1, 0, 0, 100))
		isNil(D(0, 0, 1, 0, 100, -1))
		isNil(D(0, 0, 0 / 0, 0, 100, 100))
		isNil(D(0, 0, math.huge, 0, 100, 100))
		isNil(D(Mock.SECRET, 0, 1, 0, 100, 100))
	end)

	it("uses only one-time rules", function()
		for _, id in ipairs({ "PAT_AREA", "PAT_ZONE_FULL", "PAT_FLIGHT", "PAT_SECRET", "PAT_LEGACY",
			"PAT_CONTINENT" }) do
			eq(NS.Ruleset.Rule(1, id).once, true, id)
		end
	end)

	it("has no code for PAT_LEGACY until M0 finds a source (R11)", function()
		local source = Mock.ReadSource("AzerothPrestige/Trackers/Pathfinder.lua")
		notNil(source)
		isNil(source:find("\"PAT_LEGACY\"", 1, true))
	end)

	it("ships no secret and no zone (Q28, Q29)", function()
		eq(#NS.Secrets.list, 0)
		isNil(next(NS.Zones.zones))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a discovery", function()
	before_boot(on(30))

	it("gives PAT_AREA 25 PP, keyed by the area, at the time of the message", function()
		discover(A1)
		local ev = only("PAT_AREA")
		eq(ev.k, "area:90362")
		eq(ev.pp, 25)
		eq(ev.c.pl, 30)
		eq(ev.c.gmx, 30)
		isNil(ev.c.l)
		isNil(ev.why)
		eq(ev.t, GetServerTime())
		eq(count(), 1)
		eq(points(), 25)
	end)

	it("reads the message with the experience gained too", function()
		stand(ZONE, 0.5, 0.5, { A1 })
		message(ERR_ZONE_EXPLORED_XP:format("Somewhere", 55))
		eq(only("PAT_AREA").k, "area:90362")
	end)

	it("gives nothing for crossing a border back and forth", function()
		discover(A1)
		discover(A2)
		eq(count(), 2)
		for _ = 1, 10 do
			crossing(ZONE, { A1 })
			Mock.Advance(7)
			crossing(ZONE, { A2 })
			Mock.Advance(7)
			Mock.Fire("MAP_EXPLORATION_UPDATED")
			message(ERR_ZONE_EXPLORED:format("Again"))
			Mock.Advance(3)
		end
		eq(count(), 2)
		eq(points(), 50)
		eq(tracker().counts.errors, 0)
	end)

	it("gives nothing for walking in an explored area without a message", function()
		crossing(ZONE, { A1 })
		Mock.Advance(30)
		Mock.Fire("MAP_EXPLORATION_UPDATED")
		crossing(ZONE, { A2 })
		Mock.Advance(30)
		eq(count(), 0)
	end)

	it("leaves out what was explored when the zone was entered", function()
		crossing(ZONE, { A1 })
		Mock.Advance(P().BASELINE_DELAY + 1)
		stand(ZONE, 0.5, 0.5, { A1, A2 })
		message(ERR_ZONE_EXPLORED:format("New"))
		eq(only("PAT_AREA").k, "area:90363")
	end)

	it("counts a discovery that comes with the zone change, before the baseline is read", function()
		crossing(ZONE, {})
		Mock.Discover(A1)
		Mock.Advance(P().BASELINE_DELAY + 1)
		eq(only("PAT_AREA").k, "area:90362")
	end)

	it("takes the other signal only against a baseline of the map", function()
		stand(ZONE, 0.5, 0.5, { A1 })
		Mock.Fire("MAP_EXPLORATION_UPDATED")
		eq(count(), 0, "no baseline: an old area cannot be told from a new one")
		Mock.Fire("ZONE_CHANGED_NEW_AREA")
		Mock.Advance(P().BASELINE_DELAY + 1)
		stand(ZONE, 0.5, 0.5, { A1, A2 })
		Mock.Fire("MAP_EXPLORATION_UPDATED")
		eq(only("PAT_AREA").k, "area:90363")
		message(ERR_ZONE_EXPLORED:format("Same one"))
		Mock.Advance(5)
		eq(count(), 1, "both signals of one discovery give one event")
	end)

	it("reads the area for 2 seconds after the message", function()
		local when = GetServerTime()
		stand(ZONE, 0.5, 0.5, {})
		message(ERR_ZONE_EXPLORED:format("Late"))
		Mock.Advance(1.5)
		eq(count(), 0)
		Mock.map.explored[ZONE] = { A1 }
		Mock.Advance(1)
		eq(only("PAT_AREA").t, when)
	end)

	it("stops looking after those 2 seconds", function()
		stand(ZONE, 0.5, 0.5, {})
		message(ERR_ZONE_EXPLORED:format("Nothing"))
		Mock.Advance(2.5)
		Mock.map.explored[ZONE] = { A1 }
		Mock.Advance(10)
		eq(count(), 0)
		-- the search has no key: no one-time timer without a key waits any more
		for _, line in ipairs(NS.Timers:DebugLines()) do falsy(line:find("^%-: "), line) end
	end)

	-- Each message waits on its own: a key shared by the retries would lose the first area and its points.
	it("gives the points of two areas discovered within those 2 seconds", function()
		stand(ZONE, 0.5, 0.5, {})
		message(ERR_ZONE_EXPLORED:format("First"))
		Mock.Advance(0.5)
		stand(OTHER_ZONE, 0.5, 0.5, {})
		message(ERR_ZONE_EXPLORED:format("Second"))
		Mock.map.explored[ZONE], Mock.map.explored[OTHER_ZONE] = { A1 }, { A3 }
		Mock.Advance(3)
		eq(count(), 2)
		eq(points(), 2 * 25)
	end)

	it("reads again the point of the message, and where the player is now (#79)", function()
		local asked = {}
		local real = C_MapExplorationInfo.GetExploredAreaIDsAtPosition
		C_MapExplorationInfo.GetExploredAreaIDsAtPosition = function(mapID, point)
			asked[#asked + 1] = point.x
			return real(mapID, point)
		end
		stand(ZONE, 0.25, 0.5, {})
		message(ERR_ZONE_EXPLORED:format("There"))
		Mock.map.x = 0.75
		Mock.Advance(2.5)
		deepEq(asked, { 0.25, 0.25, 0.75, 0.25, 0.75 })
	end)

	-- A1 is the left half of the zone, A2 the right one: an explored area answers only inside its rectangle.
	local function halves()
		Mock.map.rects[ZONE] = { { a = A1, x1 = 0, y1 = 0, x2 = 0.5, y2 = 1 }, { a = A2, x1 = 0.5001, y1 = 0, x2 = 1, y2 = 1 } }
		Mock.areaNames[A1], Mock.areaNames[A2] = "Old Mill", "New Ford"
	end

	it("finds the area the player walks into when the point of the message is still outside (#79)", function()
		halves()
		crossing(ZONE, { A1 })
		Mock.Advance(P().BASELINE_DELAY + 1)
		local when = GetServerTime()
		stand(ZONE, 0.499, 0.5)
		Mock.Discover(A2, "New Ford")
		eq(count(), 0, "the point still belongs to the old area")
		Mock.map.x = 0.51
		Mock.Advance(3)
		local ev = only("PAT_AREA")
		eq(ev.k, "area:" .. A2)
		eq(ev.t, when, "the time of the message")
		crossing(ZONE)
		Mock.Advance(10)
		message(ERR_ZONE_EXPLORED:format("New Ford"))
		Mock.Advance(10)
		eq(count(), 1)
	end)

	it("finds it also when the map has no baseline yet, and when the baseline is read meanwhile", function()
		halves()
		stand(ZONE, 0.51, 0.5, { A1 })
		Mock.Fire("ZONE_CHANGED")   -- the baseline of this point comes in 5 s
		Mock.Advance(4)
		Mock.map.x = 0.499
		Mock.Discover(A2, "New Ford")
		Mock.Advance(0.5)
		Mock.map.x = 0.52
		Mock.Advance(5)
		at("area:" .. A2)
	end)

	it("never records an area already explored because the player walked on into it (#79)", function()
		halves()
		stand(ZONE, 0.6, 0.5, { A1 })
		message(ERR_ZONE_EXPLORED:format("New Ford"))   -- its area does not show yet
		Mock.map.x = 0.4                                  -- and the player is back in the old one
		Mock.Advance(5)
		eq(count(), 0)
		Mock.areaNames[A1] = nil
		Mock.map.x = 0.6
		message(ERR_ZONE_EXPLORED:format("New Ford"))
		Mock.map.x = 0.4
		Mock.Advance(5)
		eq(count(), 0, "without its name nobody can tell")
	end)

	it("judges a discovery found later by the state at the message (#79)", function()
		halves()
		stand(ZONE, 0.499, 0.5, {})
		helper()
		Mock.Discover(A2, "New Ford")
		Mock.Advance(1.2)
		Mock.group.Leave()
		Mock.map.x = 0.6
		Mock.Advance(2)
		eq(only("PAT_AREA").why, "BOOST:G")
		alone()
		stand(ZONE, 0.501, 0.5)
		Mock.map.x = 0.50005   -- between the two: nothing shows here
		Mock.Discover(A1, "Old Mill")
		Mock.Advance(1.2)
		helper()
		Mock.map.x = 0.4
		Mock.Advance(2)
		isNil(at("area:" .. A1).why)
		eq(points(), 25)
	end)

	it("reads the map above a small map, at the message and later (#79)", function()
		local CAVE = 9499
		Mock.maps[ZONE] = { name = "Zone", type = 3, parent = CONTINENT }
		Mock.maps[CAVE] = { name = "Cave", type = 5, parent = ZONE }
		halves()
		stand(CAVE, 0.5, 0.5, {})
		Mock.map.on = { [ZONE] = { 0.7, 0.5 } }
		Mock.map.explored[ZONE] = { A1, A2 }
		message(ERR_ZONE_EXPLORED:format("New Ford"))
		eq(only("PAT_AREA").k, "area:" .. A2)
		Mock.map.explored[ZONE] = { A2 }
		Mock.map.on[ZONE] = { 0.50005, 0.5 }
		message(ERR_ZONE_EXPLORED:format("Old Mill"))
		Mock.map.on[ZONE] = { 0.3, 0.5 }
		Mock.map.explored[ZONE] = { A1, A2 }
		Mock.Advance(3)
		eq(count(), 2)
		at("area:" .. A1)
		-- an area of the map above that the message does not name is not a discovery
		Mock.areaNames[A3] = "Third"
		Mock.map.rects[ZONE] = nil
		Mock.map.explored[ZONE] = { A3 }
		message(ERR_ZONE_EXPLORED:format("Something else"))
		Mock.Advance(5)
		eq(count(), 2)
	end)

	it("does not read the map above a zone (#79)", function()
		Mock.maps[ZONE] = { name = "Zone", type = 3, parent = CONTINENT }
		Mock.areaNames[A1] = "Old Mill"
		stand(ZONE, 0.5, 0.5, {})
		Mock.map.on = { [CONTINENT] = { 0.5, 0.5 } }
		Mock.map.explored[CONTINENT] = { A1 }
		message(ERR_ZONE_EXPLORED:format("Old Mill"))
		Mock.Advance(5)
		eq(count(), 0)
	end)

	it("knows the message by its type, whatever its text (#95)", function()
		Mock.gameMessages[77], Mock.gameMessages[78] = "ERR_ZONE_EXPLORED", "ERR_ZONE_EXPLORED_XP"
		stand(ZONE, 0.5, 0.5, { A1 })
		Mock.Fire("UI_INFO_MESSAGE", 77, "Neue Gegend!")
		eq(only("PAT_AREA").k, "area:" .. A1)
		stand(ZONE, 0.5, 0.5, { A1, A2 })
		Mock.Fire("UI_INFO_MESSAGE", 78, Mock.SECRET)
		eq(count(), 2)
		eq(skipped().SECRET, nil)
		stand(ZONE, 0.5, 0.5, { A3 })
		Mock.Fire("UI_INFO_MESSAGE", Mock.SECRET, ERR_ZONE_EXPLORED:format("Third"))
		eq(count(), 3, "the text, when the type is not readable")
		GetGameMessageInfo = nil
		stand(ZONE, 0.5, 0.5, { A4 })
		Mock.Fire("UI_INFO_MESSAGE", 77, ERR_ZONE_EXPLORED:format("Fourth"))
		eq(count(), 4, "the text, without the client's function")
		eq(tracker().counts.errors, 0)
	end)

	it("ignores another message and skips a secret one", function()
		stand(ZONE, 0.5, 0.5, { A1 })
		message("Inventory is full.")
		eq(count(), 0)
		message(Mock.SECRET)
		eq(count(), 0)
		eq(skipped().SECRET, 1)
		eq(tracker().counts.errors, 0)
	end)

	it("records nothing when the position or the areas are not readable", function()
		stand(ZONE, 0.5, 0.5, { A1 })
		Mock.map.x = Mock.SECRET
		message(ERR_ZONE_EXPLORED:format("Hidden"))
		eq(count(), 0)
		eq(skipped().NO_DATA, 1)
		Mock.map.x = 0.5
		Mock.map.explored[ZONE] = { Mock.SECRET }
		message(ERR_ZONE_EXPLORED:format("Hidden"))
		Mock.Advance(3)
		eq(count(), 0)
		C_MapExplorationInfo.GetExploredAreaIDsAtPosition = nil
		message(ERR_ZONE_EXPLORED:format("Hidden"))
		Mock.Advance(3)
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
	end)

	it("records nothing in an instance, where the client gives no position", function()
		Mock.EnterInstance{ instanceID = 9001 }
		stand(ZONE, 0.5, 0.5, { A1 })
		message(ERR_ZONE_EXPLORED:format("Inside"))
		Mock.Advance(10)
		eq(count(), 0)
	end)

	it("is void while boosted and the area stays used", function()
		helper()
		discover(A1)
		local ev = only("PAT_AREA")
		eq(ev.why, "BOOST:G")
		eq(ev.pp, 0)
		alone()
		discover(A1)
		Mock.Advance(5)
		eq(count(), 1)
		eq(points(), 0)
	end)

	it("keeps the keys through a /reload", function()
		discover(A1)
		Mock.Reload()
		discover(A1)
		Mock.Advance(5)
		eq(count(), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a whole zone and a whole continent", function()
	before_boot(on(30))

	it("gives PAT_ZONE_FULL when every area of the zone is used, once", function()
		content()
		discover(A1)
		eq(count("PAT_ZONE_FULL"), 0)
		discover(A2)
		local ev = only("PAT_ZONE_FULL")
		eq(ev.k, "zone:9411")
		eq(ev.pp, 300)
		eq(ev.t, GetServerTime())
		eq(count("PAT_CONTINENT"), 0)
		discover(A1)
		discover(A2)
		Mock.Advance(5)
		eq(count(), 3)
	end)

	it("gives PAT_CONTINENT when every zone of the continent is full, once", function()
		content()
		discover(A1)
		discover(A2)
		discover(A3, OTHER_ZONE)
		eq(count("PAT_ZONE_FULL"), 2)
		local ev = only("PAT_CONTINENT")
		eq(ev.k, "cont:" .. CONTINENT)
		eq(ev.pp, 2000)
		eq(points(), 3 * 25 + 2 * 300 + 2000)
		discover(A3, OTHER_ZONE)
		Mock.Advance(5)
		eq(count(), 6)
	end)

	it("counts the areas used before, by whatever path", function()
		content()
		truthy(NS.Ledger:Record("PAT_AREA", "area:90362"))
		falsy(P().ZoneComplete(ZONE))
		discover(A2)
		eq(count("PAT_ZONE_FULL"), 1)
		truthy(P().ZoneComplete(ZONE))
		falsy(P().ContinentComplete(CONTINENT))
	end)

	it("counts a voided area, and judges the zone at its own moment", function()
		content()
		helper()
		discover(A1)
		alone()
		discover(A2)
		eq(at("area:90362").why, "BOOST:G")
		eq(only("PAT_ZONE_FULL").pp, 300)
		helper()
		discover(A3, OTHER_ZONE)
		eq(at("zone:9412").why, "BOOST:G")
		eq(only("PAT_CONTINENT").why, "BOOST:G")
		eq(only("PAT_CONTINENT").pp, 0)
	end)

	it("gives only the area for an area or a continent the table does not know", function()
		content()
		discover(99999)
		eq(count("PAT_AREA"), 1)
		eq(count(), 1)
		discover(A4, FAR_ZONE)
		eq(only("PAT_ZONE_FULL").k, "zone:9421")
		eq(only("PAT_CONTINENT").k, "cont:9424")
	end)

	it("completes nothing with the shipped empty table, or with a zone without areas", function()
		discover(A1)
		discover(A2)
		eq(count(), 2)
		falsy(P().ZoneComplete(ZONE))
		falsy(P().ContinentComplete(CONTINENT))
		NS.Zones.Set({ zones = { [ZONE] = { c = CONTINENT, areas = {} } } })
		falsy(P().ZoneComplete(ZONE))
		falsy(P().ContinentComplete(CONTINENT))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a flight path", function()
	before_boot(on(30))

	it("takes the first reading of a flight map as its baseline, without points", function()
		nodes({ node(23, 0), node(24, 1), node(26, 2) })
		open()
		eq(count(), 0)
		deepEq(saved().taxi[TAXI], { [23] = true, [24] = true })
	end)

	it("gives PAT_FLIGHT 60 PP for a node that was not in the baseline, once", function()
		nodes({ node(23, 0), node(24, 2) })
		open()
		Mock.StepClock(600)
		nodes({ node(23, 0), node(24, 1) })
		open()
		local ev = only("PAT_FLIGHT")
		eq(ev.k, "node:24")
		eq(ev.pp, 60)
		eq(ev.t, GetServerTime())
		isNil(ev.why)
		open()
		Mock.Fire("TAXI_NODE_STATUS_CHANGED")
		eq(count(), 1)
	end)

	it("never lowers the baseline", function()
		nodes({ node(23, 0), node(24, 1) })
		open()
		nodes({ node(23, 0), node(24, 2) })
		open()
		nodes({ node(23, 0), node(24, 1) })
		open()
		eq(count(), 0)
		truthy(saved().taxi[TAXI][24])
	end)

	it("keeps a baseline for each flight map", function()
		nodes({ node(23, 0) })
		open()
		Mock.taxi.nodes[9424] = { node(50, 0), node(51, 1) }
		Mock.OpenTaxi(9424)
		eq(count(), 0)
		deepEq(saved().taxi[9424], { [50] = true, [51] = true })
	end)

	it("knows the message of a new path by its type (#95)", function()
		Mock.gameMessages[79] = "ERR_NEWTAXIPATH"
		nodes({ node(23, 1), node(25, 0) })
		Mock.Fire("UI_INFO_MESSAGE", 79, "Neuer Flugpunkt")
		open()
		eq(only("PAT_FLIGHT").k, "node:25")
	end)

	it("gives the node just learned even on the first visit", function()
		nodes({ node(23, 1), node(25, 0) })
		local learned = GetServerTime()
		Mock.LearnTaxi(TAXI, 25)
		Mock.StepClock(3)
		open()
		local ev = only("PAT_FLIGHT")
		eq(ev.k, "node:25")
		eq(ev.t, learned)
		open()
		eq(count(), 1)
	end)

	it("gives it too when the message comes after the map", function()
		nodes({ node(23, 1), node(25, 0) })
		open()
		eq(count(), 0)
		Mock.LearnTaxi(TAXI, 25)
		eq(only("PAT_FLIGHT").k, "node:25")
	end)

	it("forgets the message after 5 seconds", function()
		nodes({ node(23, 1), node(25, 0) })
		Mock.LearnTaxi(TAXI, 25)
		Mock.StepClock(P().NEW_TAXI_WINDOW + 1)
		open()
		eq(count(), 0)
		truthy(saved().taxi[TAXI][25])
	end)

	it("uses the message once", function()
		nodes({ node(25, 0) })
		Mock.LearnTaxi(TAXI, 25)
		open()
		Mock.taxi.nodes[9424] = { node(50, 0) }
		Mock.OpenTaxi(9424)
		eq(count(), 1)
	end)

	it("reads nothing with no flight map open, and takes no empty baseline", function()
		nodes({ node(23, 0) })
		Mock.Fire("TAXI_NODE_STATUS_CHANGED")
		isNil(saved() and saved().taxi)
		nodes({ node(23, 2) })
		open()
		isNil(saved() and saved().taxi and saved().taxi[TAXI])
		nodes({})
		open()
		isNil(saved() and saved().taxi and saved().taxi[TAXI])
		eq(count(), 0)
	end)

	it("keeps the baseline through a /reload", function()
		nodes({ node(23, 0) })
		open()
		Mock.Reload()
		nodes({ node(23, 0), node(24, 1) })
		open()
		eq(only("PAT_FLIGHT").k, "node:24")
		Mock.Reload()
		open()
		eq(count(), 1)
	end)

	it("is void while boosted and the node stays used", function()
		nodes({ node(23, 0) })
		open()
		helper()
		nodes({ node(23, 0), node(24, 1) })
		open()
		eq(only("PAT_FLIGHT").why, "BOOST:G")
		alone()
		open()
		eq(count(), 1)
		eq(points(), 0)
	end)

	it("skips what the client does not let it read", function()
		nodes({ node(Mock.SECRET, 0), node(23, Mock.SECRET), node(24, 0) })
		open()
		deepEq(saved().taxi[TAXI], { [24] = true })
		C_TaxiMap.GetAllTaxiNodes = nil
		open()
		eq(skipped().NO_DATA, 1)
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
	end)

	it("replaces damaged saved data without an error", function()
		T.boot(function(M)
			on()(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1,
				trackers = { pathfinder = { taxi = { [TAXI] = "x" } } } } }
		end)
		nodes({ node(23, 0) })
		open()
		deepEq(saved().taxi[TAXI], { [23] = true })
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the polling of the secrets (SPEC-01 §17)", function()
	before_boot(on(30))

	it("never starts while the list of secrets is empty", function()
		stand(ZONE, SX, SY)
		for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
			Mock.Fire(event)
		end
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		falsy(polling())
		falsy(watching())
		Mock.Advance(P().BASELINE_DELAY + 1)
		local reads = positionReads()
		Mock.Advance(120)
		eq(reads(), 0)
		falsy(polling())
		falsy(watching())
		eq(count(), 0)
	end)

	it("looks once every 10 seconds while the nearest secret is far", function()
		secrets()
		nearSecret(800)
		truthy(watching())
		falsy(polling())
		Mock.Advance(P().BASELINE_DELAY + 1)
		local reads = positionReads()
		Mock.Advance(100)
		truthy(reads() >= 9 and reads() <= 10, "reads in 100 s: " .. reads())
		falsy(polling())
	end)

	it("reads once a second within 500 yards, and no more", function()
		secrets()
		nearSecret(400)
		truthy(polling())
		Mock.Advance(P().BASELINE_DELAY + 1)
		local reads = positionReads()
		Mock.Advance(60)
		truthy(reads() >= 59 and reads() <= 60, "reads in 60 s: " .. reads())
		eq(count(), 0)
	end)

	it("starts when the coarse check finds the secret near, and stops beyond 500 yards", function()
		secrets()
		nearSecret(900)
		falsy(polling())
		Mock.map.x = SX + 300 / 3200
		Mock.Advance(P().COARSE_EVERY + 1)
		truthy(polling())
		Mock.map.x = SX + 600 / 3200
		Mock.Advance(2)
		falsy(polling())
		truthy(watching())
	end)

	it("gives the secret within its radius, once, with its value, and then stops", function()
		secrets()
		nearSecret(100)
		Mock.map.x = SX + 16 / 3200
		Mock.Advance(2)
		eq(count(), 0, "16 yards is outside a radius of 15")
		Mock.map.x = SX + 14 / 3200
		Mock.Advance(1.5)
		local ev = only("PAT_SECRET")
		eq(ev.k, "sec:s01")
		eq(ev.c.v, 250)
		eq(ev.pp, 250)
		falsy(polling())
		falsy(watching(), "no secret left on the map")
		for _ = 1, 3 do
			nearSecret(600)
			Mock.Advance(12)
			nearSecret(0)
			Mock.Advance(12)
		end
		eq(count(), 1)
		falsy(polling())
	end)

	it("goes on for the other secrets of the map", function()
		secrets({
			{ id = "s01", m = ZONE, x = SX, y = SY, r = 15, v = 250, src = "obs" },
			{ id = "s03", m = ZONE, x = SX + 200 / 3200, y = SY, r = 15, v = 100, src = "obs" },
		})
		nearSecret(0)
		eq(only("PAT_SECRET").k, "sec:s01")
		truthy(polling())
		Mock.map.x = SX + 200 / 3200
		Mock.Advance(1.5)
		eq(at("sec:s03").pp, 100)
		falsy(polling())
		falsy(watching())
	end)

	it("stops in an instance and starts again outside", function()
		secrets()
		nearSecret(100)
		truthy(polling())
		Mock.EnterInstance{ instanceID = 9001 }
		falsy(polling())
		falsy(watching())
		Mock.Advance(P().BASELINE_DELAY + 1)
		local reads = positionReads()
		Mock.map.x = SX
		Mock.Advance(60)
		eq(reads(), 0)
		eq(count(), 0)
		Mock.map.x = SX + 100 / 3200
		Mock.EnterInstance(nil)
		truthy(polling())
		truthy(watching())
	end)

	it("stops at the next tick when no event announced the instance", function()
		secrets()
		nearSecret(100)
		Mock.world.instance = "party"
		Mock.map.x = SX
		Mock.Advance(1.5)
		falsy(polling())
		falsy(watching())
		eq(count(), 0)
	end)

	it("does not poll when the client does not say where the player is", function()
		secrets()
		IsInInstance = nil
		nearSecret(0)
		falsy(polling())
		falsy(watching())
		eq(count(), 0)
	end)

	it("does not poll on a map without secrets", function()
		secrets()
		nearSecret(100)
		truthy(polling())
		stand(OTHER_ZONE, SX, SY)
		Mock.Fire("ZONE_CHANGED_NEW_AREA")
		falsy(polling())
		falsy(watching())
	end)

	it("does not count a secret flown over or reached as a ghost", function()
		secrets()
		Mock.flags.taxi = true
		nearSecret(0)
		Mock.Advance(3)
		eq(count(), 0)
		truthy(polling(), "still near")
		Mock.flags.taxi, Mock.flags.dead = false, true
		Mock.Advance(3)
		eq(count(), 0)
		Mock.flags.dead = false
		Mock.Advance(1.5)
		eq(count("PAT_SECRET"), 1)
	end)

	it("is void while boosted and the secret stays used", function()
		secrets()
		helper()
		nearSecret(0)
		eq(only("PAT_SECRET").why, "BOOST:G")
		eq(only("PAT_SECRET").pp, 0)
		falsy(polling())
		alone()
		nearSecret(0)
		Mock.Advance(12)
		eq(count(), 1)
	end)

	it("takes the size of the map from Data/Zones when the client gives none", function()
		content()
		secrets()
		stand(ZONE, SX, SY)
		Mock.map.sizes[ZONE] = nil
		Mock.Fire("ZONE_CHANGED")
		eq(count("PAT_SECRET"), 1)
	end)

	it("counts nothing and does not poll when the size is unknown", function()
		secrets()
		stand(ZONE, SX, SY)
		Mock.map.sizes[ZONE] = nil
		Mock.Fire("ZONE_CHANGED")
		eq(count(), 0)
		falsy(polling())
		truthy((skipped().NO_DATA or 0) >= 1)
	end)

	it("waits without an error while the position is secret", function()
		secrets()
		stand(ZONE, SX, SY)
		Mock.map.x = Mock.SECRET
		Mock.Fire("ZONE_CHANGED")
		falsy(polling())
		Mock.Advance(15)
		eq(count(), 0)
		Mock.map.x = SX
		Mock.Advance(P().COARSE_EVERY + 1)
		eq(count("PAT_SECRET"), 1)
		eq(tracker().counts.errors, 0)
	end)

	it("ignores a damaged entry of the list", function()
		secrets({
			{ id = "bad id", m = ZONE, x = SX, y = SY, r = 15, v = 250 },
			{ id = "s04", m = ZONE, x = SX, y = SY, r = 15 },
			{ id = "s05", m = ZONE, y = SY, r = 15, v = 250 },
		})
		nearSecret(0)
		falsy(polling())
		falsy(watching())
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
	end)

	it("stops when the switch goes off", function()
		secrets()
		nearSecret(100)
		NS.Features.pathfinder = false
		Mock.map.x = SX
		Mock.Advance(12)
		falsy(polling())
		falsy(watching())
		eq(count(), 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the switch and the saved data", function()
	local function everything()
		content()
		secrets()
		nodes({ node(23, 0) })
		Mock.LearnTaxi(TAXI, 23)
		open()
		discover(A1)
		discover(A2)
		Mock.Fire("MAP_EXPLORATION_UPDATED")
		nearSecret(0)
		Mock.Advance(15)
	end

	it("with the switch off registers nothing, starts no timer, writes nothing and records nothing", function()
		T.boot(function(M) M.features = { pathfinder = false, backfill = false } end)
		falsy(NS.Features.pathfinder)
		notNil(tracker())
		deepEq(tracker().listening, {})
		everything()
		eq(count(), 0)
		falsy(polling())
		falsy(watching())
		falsy(NS.Timers:Waiting("pathfinder.baseline"))
		isNil(AzerothPrestigeCharDB.trackers.pathfinder)
	end)

	it("listens to the map and flight events with the switch on, and to nothing of the Legacy", function()
		T.boot(on())
		local listened = {}
		for event in pairs(tracker().listening) do listened[#listened + 1] = event end
		table.sort(listened)
		deepEq(listened, { "MAP_EXPLORATION_UPDATED", "PLAYER_ENTERING_WORLD", "TAXIMAP_OPENED",
			"TAXI_NODE_STATUS_CHANGED", "UI_INFO_MESSAGE", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
			"ZONE_CHANGED_NEW_AREA" })
		everything()
		eq(count("PAT_LEGACY"), 0)
		eq(tracker().counts.errors, 0)
	end)

	it("in read-only mode records nothing and changes no saved data", function()
		T.boot(on())
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		everything()
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.pathfinder and AzerothPrestigeCharDB.trackers.pathfinder.taxi)
		eq(tracker().counts.errors, 0)
		NS.Config.readOnly.char = nil
	end)
end)
