-- Commands/Export.lua and the commands /azp export content and /azp where (M2.10, SPEC-03 §7.12.8, SPEC-11 Q22, Q28, Q29):
-- the export of the mock client, passed through tools/gen_content.py (Tests/run_tests.py runs it), gives tables that
-- the trackers read and that award a clear, a full clear, a whole zone and a rare recipe; both commands exist only in
-- development builds and answer in English and Italian; the code is gone once the packager comments out the debug
-- block; the export skips the zones the character has not explored, says how far it got, can be cancelled and writes a
-- hash above the client's 32-bit %d (the fixes after the first run in game). Since M2.13: the bosses a development build
-- observes in a dungeon run, exported and merged, give a table on which Delver awards the boss and clear rules; the zones
-- enter the table only when two characters explored all their areas (SPEC-11 Q33, Q34). Every id, name and value here
-- is made up (never game data). New in Azeroth Prestige.
local DUNGEON, RAID, ZONE, OTHER_ZONE, CONTINENT, WORLD = 9001, 9002, 9411, 9412, 9414, 9400
local BOSSES = { 90011, 90012, 90013 }
local A1, A2, A3 = 90362, 90363, 90370
local SMITH, PLAIN, RARE, NEW = 9171, 92329, 97187, 92330
local TABLES = { "Encounters", "Quests", "Zones", "Secrets", "Professions" }

local function output() return table.concat(Mock.PlainOutput(), "\n") end
local function run(line)
	Mock.ClearOutput()
	truthy(Mock.Slash(line), line)
	return output()
end
local function ledger() return AzerothPrestigeCharDB.ledger end
local function events(rule)
	local out = {}
	for _, ev in ipairs(ledger()) do if ev.r == rule then out[#out + 1] = ev end end
	return out
end
local function count(rule) return #events(rule) end

-- The made-up world of the mock: one dungeon and one raid in the journal, their LFG dungeons, a continent with two
-- zones whose areas are rectangles, two known flight nodes, a profession and its open window.
local function world(M)
	M.features = { delver = true, pathfinder = true, artisan = true, adventurer = false, backfill = false }
	M.player.level = 55
end

local function content()
	Mock.journal.tiers[1] = {
		dungeons = { { journalID = 301, instanceID = DUNGEON, name = "Made-up Keep", encounters = {
			{ id = BOSSES[1], name = "First Warden" }, { id = BOSSES[2], name = "Second Warden" },
			{ id = BOSSES[3], name = "Last Lord" } } } },
		raids = { { journalID = 302, instanceID = RAID, name = "Made-up Hall", encounters = {
			{ id = 90021, name = "Raid Boss" }, { id = 90022, name = "Raid End" } } } },
	}
	Mock.lfg[55] = { min = 50, max = 56, size = 5, instanceID = DUNGEON, name = "Made-up Keep" }
	Mock.lfg[56] = { min = 58, max = 60, size = 40, instanceID = RAID, name = "Made-up Hall" }
	Mock.lfg[57] = { min = 10, max = 20, name = "Random dungeon" }   -- no instance: left out
	Mock.maps[WORLD] = { name = "Made-up World", type = 1 }
	Mock.maps[CONTINENT] = { name = "Made-up Land", type = 2, parent = WORLD }
	Mock.maps[ZONE] = { name = "Made-up Vale", type = 3, parent = CONTINENT }
	Mock.maps[OTHER_ZONE] = { name = "Made-up Wood", type = 3, parent = CONTINENT }
	Mock.map.best, Mock.map.x, Mock.map.y = ZONE, 0.25, 0.5
	Mock.map.sizes[ZONE], Mock.map.sizes[OTHER_ZONE] = { 3200, 2133 }, { 2800, 1866 }
	Mock.map.explored[ZONE], Mock.map.explored[OTHER_ZONE] = { A1, A2 }, { A3 }
	Mock.map.rects[ZONE] = { { a = A1, x1 = 0, y1 = 0, x2 = 0.5, y2 = 1 }, { a = A2, x1 = 0.5, y1 = 0, x2 = 1, y2 = 1 } }
	Mock.map.rects[OTHER_ZONE] = { { a = A3, x1 = 0, y1 = 0, x2 = 1, y2 = 1 } }
	Mock.areaNames[A1], Mock.areaNames[A2] = "West Field", "East Field"
	Mock.taxi.known[CONTINENT] = { 24, 23 }
	Mock.professions[1] = { skillLine = SMITH, rank = 120, max = 150 }
	Mock.OpenTradeSkill(SMITH, { [PLAIN] = true, [RARE] = false, [NEW] = false })
	Mock.Advance(2)
end

-- Runs the export and waits for it; the text of the copy box.
local function export(args)
	run("/azp export content" .. (args and (" " .. args) or ""))
	Mock.Advance(10)
	falsy(NS.Export.Running(), "the export finished")
	return NS.Diagnostics.Box().edit:GetText()
end

local function lines(text)
	local out = {}
	for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
	return out
end

-- The shipped Data sources, with an optional change { [name] = function(source) return newSource end }.
local function sources(changes)
	local out = {}
	for _, name in ipairs(TABLES) do
		local source = Mock.ReadSource("AzerothPrestige/Data/" .. name .. ".lua")
		notNil(source, name)
		if changes and changes[name] then source = changes[name](source) end
		out[name] = source
	end
	return out
end

-- The hand correction of the owner: the recipe RARE is rare and needs 275 (src = "obs").
local function rareByHand(source)
	local out, n = source:gsub("\trecipes = {\n",
		"\trecipes = {\n\t\t[" .. RARE .. "] = { rs = 275, rare = true, src = \"obs\" },\n")
	eq(n, 1, "the recipes field of the shipped content block")
	return out
end

-- Loads a generated Data file the way the client does (its own private table) and returns its module.
local function load(name, source)
	local chunk, err = loadstring(source, "@generated/" .. name .. ".lua")
	notNil(chunk, err)
	local private = { modules = {} }
	chunk("AzerothPrestige", private)
	return private[name]
end

-- The zones export of another character: a new export id, its level and what it explored ({ [mapID] = { areaID } }).
local function zonesOf(level, explored)
	NS.Config.db.char.dev = nil
	Mock.player.level = level
	Mock.map.explored[ZONE], Mock.map.explored[OTHER_ZONE] = explored[ZONE] or {}, explored[OTHER_ZONE] or {}
	local text = export("zones")
	Mock.player.level = 55
	return text
end

-- The zones blocks that prove both zones (Q34): a new character, then two that explored everything.
local function provingZones()
	return zonesOf(1, {}) .. "\n" .. zonesOf(58, { [ZONE] = { A1, A2 }, [OTHER_ZONE] = { A3 } }) .. "\n"
		.. zonesOf(60, { [ZONE] = { A1, A2 }, [OTHER_ZONE] = { A3 } })
end

-- The export through the generator into the live tables of the addon.
local function generateAndUse(text, changes)
	local result = T.genContent(text, sources(changes))
	truthy(result.ok, tostring(result.error))
	local files = result.files
	local enc, zones, prof = load("Encounters", files.Encounters), load("Zones", files.Zones),
		load("Professions", files.Professions)
	NS.Encounters.Set({ version = enc.version, instances = enc.instances, encounters = enc.encounters })
	NS.Zones.Set({ version = zones.version, zones = zones.zones })
	NS.Professions.Set({ version = prof.version, MAX_SKILL = prof.MAX_SKILL, lines = prof.lines,
		recipes = prof.recipes })
	return result
end

---------------------------------------------------------------------------------------------------------------------
describe("the export of the mock client", function()
	before_boot(world)

	it("is one versioned block whose count and hash match", function()
		content()
		local text = export()
		local all = lines(text)
		eq(all[1], "AZP-CONTENT 2")
		local n, hash = all[#all]:match("^END (%d+) (%d+)$")
		notNil(n, all[#all])
		eq(tonumber(n), #all - 2)
		local body = table.concat(all, "\n", 2, #all - 1)
		eq(tonumber(hash), NS.Hash.Fast(body))
		contains(text, "\nclient ")
		contains(text, "\npart encounters\npart observed\npart zones\npart recipes\n")
		truthy(text:find("\nC %d+ level=55\npart encounters\n"), "the character: an export id and its level")
		contains(output(), "Content export ready: ")
		contains(output(), "Press Ctrl+C and paste it into an issue")
	end)

	it("holds the journal, the LFG levels, the zones, a point inside each area, the nodes and the recipes", function()
		content()
		local text = export()
		contains(text, "\nI 9001 j=301 raid=0 # Made-up Keep\n")
		contains(text, "\nE 90011 i=9001 n=1 # First Warden\n")
		contains(text, "\nE 90013 i=9001 n=3 # Last Lord\n")
		contains(text, "\nI 9002 j=302 raid=1 # Made-up Hall\n")
		contains(text, "\nL 55 i=9001 min=50 max=56 size=5 # Made-up Keep\n")
		falsy(text:find("\nL 57 ", 1, true), "an LFG entry without an instance is left out")
		contains(text, "\nZ 9411 c=9414 w=3200 h=2133 # Made-up Vale\n")
		contains(text, "\nZ 9412 c=9414 w=2800 h=1866 # Made-up Wood\n")
		contains(text, "\nA 90362 z=9411 x=0.2625 y=0.5125 n=800 # West Field\n")
		contains(text, "\nA 90363 z=9411 x=0.7375 y=0.5125 n=800 # East Field\n")
		contains(text, "\nT 9414 23,24\n")
		contains(text, "\nP 9171 slot=1 rank=120 max=150\n")
		contains(text, "\nR 97187 p=9171 learned=0 # Recipe 97187\n")
		contains(text, "\nN journal 2\nN encounters 5\nN lfg 2\n")
		contains(text, "\nN skipped 1\n")
	end)

	it("leaves out a secret value and counts it", function()
		content()
		Mock.journal.tiers[1].dungeons[1].instanceID = Mock.SECRET
		local text = export("encounters")
		falsy(text:find("\nI 9001 ", 1, true))
		contains(text, "\nN journal 1\n")
		contains(text, "\nN skipped 2\n", "the secret instance and the LFG entry without one")
	end)

	it("exports one part, and asks for the profession window when the recipes are missing", function()
		content()
		Mock.CloseTradeSkill()
		local text = export("recipes")
		contains(text, "\npart recipes\nP 9171 ")
		falsy(text:find("\npart zones", 1, true))
		falsy(text:find("\nR ", 1, true))
		contains(output(), "No recipes: open the window of one of your professions")
	end)

	it("runs in slices, one at a time", function()
		content()
		run("/azp export content")
		truthy(NS.Export.Running())
		contains(output(), "Reading the content from the game")
		contains(run("/azp export content"), "An export is already running")
		Mock.Advance(10)
		falsy(NS.Export.Running())
	end)

	it("refuses what it does not know", function()
		for _, line in ipairs({ "/azp export", "/azp export zones", "/azp export content quests",
			"/azp export content zones more", "/azp export cancel now" }) do
			contains(run(line), "Usage: /azp export content [encounters, observed, zones or recipes], or /azp export cancel",
				line)
		end
		falsy(NS.Export.Running())
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the speed, the progress and the cancel of the export", function()
	before_boot(world)

	-- Counts the calls of GetExploredAreaIDsAtPosition per map.
	local function countCalls()
		local calls, plain = {}, C_MapExplorationInfo.GetExploredAreaIDsAtPosition
		C_MapExplorationInfo.GetExploredAreaIDsAtPosition = function(mapID, point)
			calls[mapID] = (calls[mapID] or 0) + 1
			return plain(mapID, point)
		end
		return calls
	end

	it("scans only the zones the character has explored, and reads each point of the grid once", function()
		content()
		local UNSEEN, SMALL, A4 = 9413, 9415, 90371
		Mock.maps[UNSEEN] = { name = "Made-up Waste", type = 3, parent = CONTINENT }
		Mock.maps[SMALL] = { name = "Made-up Nook", type = 3, parent = CONTINENT }
		-- SMALL: one area between the points of the probe, found because the world map shows it explored (overlay)
		Mock.map.explored[SMALL], Mock.map.overlays[SMALL] = { A4 }, { 1001 }
		Mock.map.rects[SMALL] = { { a = A4, x1 = 0, y1 = 0, x2 = 0.02, y2 = 0.02 } }
		local calls = countCalls()
		local text = export("zones")
		eq(calls[ZONE], 1600, "the probe's 100 points are kept for the full scan")
		eq(calls[OTHER_ZONE], 1600)
		eq(calls[UNSEEN], 100, "only the probe on a zone with nothing explored")
		eq(calls[SMALL], 1600, "an explored overlay asks for the full scan, without the probe")
		contains(text, "\nZ 9413 c=9414 # Made-up Waste\n", "the zone is still listed")
		falsy(text:find(" z=9413 ", 1, true))
		contains(text, "\nA 90371 z=9415 x=0.0125 y=0.0125 n=1\n")
		contains(text, "\nA 90362 z=9411 x=0.2625 y=0.5125 n=800 # West Field\n", "the same points as before")
		contains(text, "\nN zones 4\nN areas 4\n")
	end)

	it("says how far it got, what it found, and which character to export from", function()
		content()
		NS.Export.PROGRESS_MS = 0
		Mock.maps[9413] = { name = "Made-up Waste", type = 3, parent = CONTINENT }
		local said = run("/azp export content")
		contains(said, "Reading the content from the game: the zones take a minute or more, and the progress shows "
			.. "here. /azp export cancel stops it.")
		Mock.Advance(10)
		said = output()
		contains(said, "Export: reading encounters...")
		contains(said, "Export: checking 3 zones...")
		contains(said, "Export: zones 1/3 checked, 1 with areas you explored.")
		contains(said, "Export: zones 3/3 checked, 2 with areas you explored.")
		contains(said, "Export: reading recipes...")
		contains(said, "Content export ready: ")
		contains(said, "Zones: 3 checked, 2 with areas you explored, 3 areas.")
		contains(said, "This character has explored little, so the zones part holds few areas: export zones again "
			.. "from the character that has explored the most, and put every block in the same issue.")
		contains(said, "Recipes: 3 from the open profession window. Do the same for every profession of every "
			.. "character, and put every block in the same issue.")
	end)

	it("gives a progress line at most every PROGRESS_MS, and says nothing of zones for encounters alone", function()
		content()
		local text = export("encounters")
		local said = output()
		contains(said, "Export: reading encounters...")
		falsy(said:find("Export: zones", 1, true), "the zones are not read")
		falsy(said:find("Zones: ", 1, true))
		falsy(said:find("explored little", 1, true))
		contains(text, "\npart encounters\n")
		content()
		run("/azp export content zones")
		Mock.Advance(10)
		falsy(output():find("Export: zones 1/2", 1, true), "within 10 seconds: no line between the start and the end")
	end)

	it("stops on /azp export cancel, and a new export can start", function()
		content()
		NS.Export.SLICE_ITEMS = 50
		run("/azp export content")
		truthy(NS.Export.Running())
		Mock.Advance(0.3)
		truthy(NS.Export.Running(), "50 steps per frame: still running")
		contains(run("/azp export cancel"), "Export cancelled.")
		falsy(NS.Export.Running())
		Mock.Advance(30)
		falsy(output():find("Content export ready", 1, true), "the cancelled export never ends")
		eq(NS.Diagnostics.Box(), nil, "no window opens")
		contains(run("/azp export cancel"), "No export is running.")
		NS.Export.SLICE_ITEMS = 5000
		local text = export("encounters")
		contains(text, "AZP-CONTENT 2")
	end)

	it("gives the frame back after SLICE_MS of work", function()
		content()
		local ms = 0
		NS.Compat.Time.Precise = function() ms = ms + 1; return ms end   -- every reading of the clock: 1 ms later
		run("/azp export content encounters")
		local frames = 0
		while NS.Export.Running() and frames < 2000 do
			Mock.Advance(0.1)
			frames = frames + 1
		end
		falsy(NS.Export.Running())
		truthy(frames > 100, "about 8 steps per frame: " .. frames .. " frames")
	end)

	it("writes a hash above 2^31 without the integer overflow of the client's %d", function()
		content()
		NS.Hash.Fast = function() return 4294967290 end
		local text = export("encounters")
		truthy(text:find("\nEND %d+ 4294967290$"), text:sub(-40))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the export through tools/gen_content.py", function()
	before_boot(world)

	it("gives tables the trackers read: a clear and a full clear, a whole zone, a rare recipe", function()
		content()
		local text = export()
		local result = generateAndUse(text .. "\n" .. provingZones(), { Professions = rareByHand })
		local inst = NS.Encounters.Instance(DUNGEON)
		deepEq(inst.bosses, BOSSES)
		eq(inst.last, BOSSES[3])
		eq(inst.l, 56)
		eq(inst.src, "api")
		eq(NS.Encounters.Level(BOSSES[1]), 56, "a boss takes the level of its instance")
		eq(NS.Encounters.Instance(RAID).g, 40)
		eq(#NS.Zones.Zone(ZONE).areas, 2)
		deepEq(NS.Zones.ZonesOf(CONTINENT), { ZONE, OTHER_ZONE })
		deepEq(NS.Professions.Recipe(RARE), { rs = 275, rare = true, src = "obs" }, "the hand correction is kept")
		eq(NS.Professions.Recipe(NEW).src, "api")
		eq(NS.Professions.IsSecondary(SMITH), false)
		eq(result.files.Quests, nil, "no part feeds the quests")

		-- Delver: the three bosses of the dungeon, in a run.
		Mock.EnterInstance({ instanceID = DUNGEON, difficultyID = 1, maxPlayers = 5, type = "party" })
		for _, id in ipairs(BOSSES) do
			Mock.StepClock(40)
			Mock.StartEncounter(id)
			Mock.StepClock(60)
			Mock.EndEncounter(true)
		end
		eq(count("DEL_BOSS"), 3)
		eq(events("DEL_BOSS")[1].c.l, 56)
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 1)
		Mock.EnterInstance(nil)

		-- Pathfinder: both areas of the zone.
		Mock.map.best, Mock.map.x, Mock.map.y = ZONE, 0.25, 0.5
		Mock.map.explored[ZONE] = {}
		Mock.Discover(A1)
		Mock.map.x = 0.75
		Mock.Discover(A2)
		eq(count("PAT_AREA"), 2)
		eq(count("PAT_ZONE_FULL"), 1)
		eq(events("PAT_ZONE_FULL")[1].k, "zone:" .. ZONE)

		-- Artisan: the rare recipe of the hand correction, and a plain one of the export.
		Mock.LearnRecipe(RARE)
		Mock.LearnRecipe(NEW)
		local rare = events("ART_RECIPE_RARE")
		eq(#rare, 1)
		eq(rare[1].c.rs, 275)
		eq(rare[1].pp, 187)
		eq(events("ART_RECIPE")[1].k, "rc:" .. NEW)
	end)

	it("changes nothing when the same export runs again over its own output", function()
		content()
		local text = export() .. "\n" .. provingZones()
		local first = T.genContent(text, sources())
		truthy(first.ok, tostring(first.error))
		local again = T.genContent(text, sources({
			Encounters = function() return first.files.Encounters end,
			Zones = function() return first.files.Zones end,
			Professions = function() return first.files.Professions end,
		}))
		truthy(again.ok, tostring(again.error))
		eq(next(again.files), nil)
	end)

	it("refuses an export changed after it was made, or cut", function()
		content()
		local text = export()
		local changed = T.genContent((text:gsub("max=56", "max=57")), sources())
		falsy(changed.ok)
		contains(changed.error, "hash")
		local cut = T.genContent(text:sub(1, #text - 30), sources())
		falsy(cut.ok)
		contains(cut.error, "END")
		local newer = T.genContent((text:gsub("^AZP%-CONTENT 2", "AZP-CONTENT 3")), sources())
		falsy(newer.ok)
		contains(newer.error, "newer")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("complete zones only (Q34)", function()
	before_boot(world)

	local function zonesTable(text)
		local result = T.genContent(text, sources())
		truthy(result.ok, tostring(result.error))
		local zones = result.files.Zones and load("Zones", result.files.Zones).zones or {}
		return zones, table.concat(result.report, "\n")
	end

	it("refuses a zone that only one character explored in full, and takes it once a second one has", function()
		content()
		local new = zonesOf(1, {})
		local full = zonesOf(58, { [ZONE] = { A1, A2 }, [OTHER_ZONE] = { A3 } })
		local partial = zonesOf(60, { [ZONE] = { A1 }, [OTHER_ZONE] = { A3 } })
		local zones, report = zonesTable(new .. "\n" .. full .. "\n" .. partial)
		eq(zones[ZONE], nil, "a partial zone is refused")
		notNil(zones[OTHER_ZONE])
		contains(report, "zone 9411 (Made-up Vale) left out, not proven complete: 1 character(s) explored all its 2 "
			.. "known areas, 2 are needed")
		local again = zonesOf(55, { [ZONE] = { A1, A2 } })
		zones = zonesTable(new .. "\n" .. full .. "\n" .. partial .. "\n" .. again)
		eq(#zones[ZONE].areas, 2)
	end)

	it("needs a new character, and distrusts what a new character already sees explored", function()
		content()
		local both = { [ZONE] = { A1, A2 }, [OTHER_ZONE] = { A3 } }
		local a, b = zonesOf(58, both), zonesOf(60, both)
		local zones, report = zonesTable(a .. "\n" .. b)
		eq(next(zones), nil)
		contains(report, "no export from a new character (level 1): the areas explored by default are not known")
		Mock.taxi.known[CONTINENT] = { 23, 24, 25 }
		local new = zonesOf(1, { [OTHER_ZONE] = { A3 } })
		zones, report = zonesTable(new .. "\n" .. a .. "\n" .. b)
		notNil(zones[ZONE])
		eq(zones[OTHER_ZONE], nil)
		contains(report, "zone 9412 (Made-up Wood) left out, not proven complete: a new character already has all its "
			.. "areas: they look explored by default")
		contains(report, "WARNING: a new character lists 3 flight nodes of map 9414 as known")
	end)

	it("takes no zone from one character, nor from a block without a character line", function()
		content()
		local text = zonesOf(1, {}) .. "\n" .. export("zones")
		local zones = zonesTable(text)
		eq(next(zones), nil)
		local bare = export("zones"):gsub("\nC %d+ level=%d+\n", "\n")
		local body = bare:match("^AZP%-CONTENT 2\n(.*)\nEND %d+ %d+$")
		local n = select(2, body:gsub("\n", "\n")) + 1
		bare = ("AZP-CONTENT 1\n%s\nEND %d %s"):format(body, n, tostring(NS.Hash.Fast(body)))
		local report
		zones, report = zonesTable(zonesOf(1, {}) .. "\n" .. bare .. "\n" .. bare)
		eq(next(zones), nil)
		contains(report, "zones block(s) without a C line (format 1): they prove no zone")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the bosses observed while playing (M2.13)", function()
	before_boot(world)

	local NAMES = { "First Warden", "Second Warden", "Last Lord" }

	-- WoW Forever: no journal, LFG dungeons without an instance; the dungeon only through GetInstanceInfo.
	local function forever()
		content()
		Mock.journal.tiers[1] = nil
		Mock.lfg[55], Mock.lfg[56] = nil, nil
	end

	local function pull(id, name, success, level)
		Mock.StepClock(40)
		Mock.bossLevels[1] = level
		Mock.StartEncounter(id, name)
		Mock.StepClock(60)
		Mock.EndEncounter(success)
		Mock.bossLevels[1] = nil
	end

	local function playRun(levels)
		Mock.EnterInstance({ instanceID = DUNGEON, difficultyID = 1, maxPlayers = 5, type = "party",
			name = "Made-up Keep" })
		for i, id in ipairs(BOSSES) do pull(id, NAMES[i], true, levels and levels[i]) end
		Mock.EnterInstance(nil)
	end

	it("records a run, and the merged table gives the boss and clear rules", function()
		forever()
		Mock.EnterInstance({ instanceID = DUNGEON, difficultyID = 1, maxPlayers = 5, type = "party",
			name = "Made-up Keep" })
		pull(BOSSES[1], NAMES[1], false, 54)
		Mock.ClearOutput()
		for i, id in ipairs(BOSSES) do pull(id, NAMES[i], true, 53 + i) end
		contains(output(), "Content export: Last Lord observed (boss 3 of this run).")
		Mock.EnterInstance(nil)
		eq(count("DEL_CLEAR"), 0, "without the table: no clear")
		local text = export("observed")
		contains(text, "\npart observed\nV 9001 raid=0 size=5 # Made-up Keep\n")
		contains(text, "\nO 90011 i=9001 kills=1 wipes=1 bl=54 # First Warden\n")
		contains(text, "\nO 90013 i=9001 kills=1 wipes=0 bl=56 # Last Lord\n")
		contains(text, "\nS 9001 90011,90012,90013\nN observed 3\n")
		contains(output(), "Observed bosses: 3 in 1 dungeons and raids.")
		local result = T.genContent(text, sources())
		truthy(result.ok, tostring(result.error))
		contains(table.concat(result.report, "\n"), "instance 9001 (Made-up Keep) from observed runs: level 56, 3 "
			.. "bosses in its longest run (the last 90013), 0 optional: check it against the game")
		local enc = load("Encounters", result.files.Encounters)
		deepEq(enc.instances[DUNGEON], { l = 56, g = 5, raid = false, last = BOSSES[3], bosses = BOSSES, optional = {},
			src = "obs" })
		deepEq(enc.encounters[BOSSES[1]], { i = DUNGEON, l = 54, src = "obs" })
		NS.Encounters.Set({ version = enc.version, instances = enc.instances, encounters = enc.encounters })

		local before = count("DEL_BOSS")
		Mock.StepClock(3600)
		playRun()   -- no boss level now: the table gives it
		eq(count("DEL_BOSS") - before, 3)
		eq(events("DEL_BOSS")[before + 1].c.l, 54, "the boss's own level")
		eq(events("DEL_BOSS")[before + 3].c.l, 56)
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(count("DEL_FIRST_FULL_CLEAR"), 1)
		eq(events("DEL_CLEAR")[1].c.l, 56)
	end)

	it("keeps the longest run, in its order, and the other bosses as optional", function()
		forever()
		Mock.EnterInstance({ instanceID = DUNGEON, difficultyID = 1, maxPlayers = 5, type = "party" })
		pull(BOSSES[1], NAMES[1], true, 50)
		pull(90019, "Rare Beast", true, 51)
		Mock.StepClock(5 * 3600)   -- Q30: a new run
		pull(BOSSES[2], NAMES[2], true, 52)
		pull(BOSSES[1], NAMES[1], true, 50)
		pull(BOSSES[3], NAMES[3], true, 55)
		pull(BOSSES[3], NAMES[3], true, 55)   -- killed twice: the instance was reset, a new run
		Mock.EnterInstance(nil)
		local text = export("observed")
		contains(text, "\nS 9001 90012,90011,90013\n")
		local enc = load("Encounters", T.genContent(text, sources()).files.Encounters)
		deepEq(enc.instances[DUNGEON].bosses, { 90012, 90011, 90013 })
		deepEq(enc.instances[DUNGEON].optional, { 90019 })
		eq(enc.instances[DUNGEON].l, 55)
		eq(AzerothPrestigeDB.dev.observed.encounters[BOSSES[3]].kills, 2, "saved account-wide")
	end)

	it("leaves out what it cannot read, a world boss, and everything outside development builds", function()
		forever()
		Mock.EnterInstance({ instanceID = DUNGEON, type = "party" })
		Mock.Fire("ENCOUNTER_START", Mock.Secret(90011), "Boss", 1, 5)
		Mock.Fire("ENCOUNTER_END", Mock.Secret(90011), "Boss", 1, 5, 1)
		Mock.EnterInstance(nil)
		pull(90099, "World Boss", true, 63)
		NS.Config.DEV = false
		Mock.EnterInstance({ instanceID = DUNGEON, type = "party" })
		pull(BOSSES[1], NAMES[1], true, 50)
		Mock.EnterInstance(nil)
		NS.Config.DEV = true
		local text = export("observed")
		falsy(text:find("\nV ", 1, true), "nothing observed")
		contains(text, "\nN observed 0\nN skipped 1\n")
		contains(output(), "No boss observed yet: kill the bosses of a dungeon or a raid with this development build, "
			.. "then type /azp export content observed.")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("/azp where", function()
	before_boot(world)

	it("prints the map, the position, the areas there and a line for Data/Secrets.lua", function()
		content()
		Mock.map.x, Mock.map.y = 0.4512, 0.3301
		local text = run("/azp where")
		contains(text, "Map 9411 (Made-up Vale).")
		contains(text, "Position: x = 0.4512, y = 0.3301.")
		contains(text, "Explored areas here: 90362.")
		contains(text, 'For Data/Secrets.lua (choose id, r and v): { id = "new", m = 9411, x = 0.4512, y = 0.3301, '
			.. 'r = 15, v = 100, src = "obs" },')
	end)

	it("says when there is no position or no map", function()
		content()
		Mock.EnterInstance({ instanceID = DUNGEON })
		contains(run("/azp where"), "The game gives no position here (there is none inside an instance).")
		Mock.EnterInstance(nil)
		Mock.map.best = nil
		contains(run("/azp where"), "The game gives no map here.")
		contains(run("/azp where now"), "Usage: /azp where")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("in Italian", function()
	before_boot(function(M)
		world(M)
		M.player.locale = "itIT"
	end)

	it("answers both commands", function()
		content()
		Mock.map.x, Mock.map.y = 0.4512, 0.3301
		local text = run("/azp where")
		contains(text, "Mappa 9411 (Made-up Vale).")
		contains(text, "Posizione: x = 0.4512, y = 0.3301.")
		contains(run("/azp export"), "Uso: /azp export content [encounters, observed, zones o recipes], oppure /azp "
			.. "export cancel")
		NS.Export.PROGRESS_MS = 0
		contains(run("/azp export content"), "Lettura dei contenuti dal gioco: le zone richiedono un minuto o più, e "
			.. "l'avanzamento compare qui. /azp export cancel lo ferma.")
		contains(run("/azp export content"), "Un export è già in corso: aspetta che finisca, o fermalo con /azp export cancel.")
		contains(run("/azp export cancel"), "Export annullato.")
		contains(run("/azp export cancel"), "Nessun export in corso.")
		export()
		local said = output()
		contains(said, "Export: lettura di encounters...")
		contains(said, "Export: controllo di 2 zone...")
		contains(said, "Export: zone 2/2 controllate, 2 con aree che hai esplorato.")
		contains(said, "Export dei contenuti pronto: ")
		contains(said, "Zone: 2 controllate, 2 con aree che hai esplorato, 3 aree.")
		contains(said, "Questo personaggio ha esplorato poco, quindi la parte zones ha poche aree: rifai l'export di "
			.. "zones con il personaggio che ha esplorato di più, e metti ogni blocco nello stesso issue.")
		contains(said, "Ricette: 3 dalla finestra di professione aperta. Fai lo stesso per ogni professione di ogni "
			.. "personaggio, e metti ogni blocco nello stesso issue.")
		contains(said, "Ancora nessun boss osservato: uccidi i boss di un dungeon o di un raid con questa build di "
			.. "sviluppo, poi scrivi /azp export content observed.")
		Mock.EnterInstance({ instanceID = DUNGEON, name = "Made-up Keep" })
		Mock.StartEncounter(BOSSES[1], "First Warden")
		Mock.EndEncounter(true)
		contains(output(), "Export dei contenuti: First Warden osservato (boss 1 di questa run).")
		Mock.EnterInstance(nil)
		export("observed")
		contains(output(), "Boss osservati: 1 in 1 dungeon e raid. Uccidi tutti i boss di un dungeon in una sola run, "
			.. "così l'export conosce il dungeon intero.")
		NS.Config.DEV = false
		contains(run("/azp export content"), "Il comando 'export' esiste solo nelle build di sviluppo.")
		contains(run("/azp where"), "Il comando 'where' esiste solo nelle build di sviluppo.")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("outside development builds", function()
	before_boot(world)

	it("refuses both commands and leaves them out of the help", function()
		NS.Config.DEV = false
		contains(run("/azp export content"), "The command 'export' exists only in development builds.")
		contains(run("/azp where"), "The command 'where' exists only in development builds.")
		local help = run("/azp help")
		falsy(help:find("/azp export", 1, true))
		falsy(help:find("/azp where", 1, true))
		NS.Config.DEV = true
		contains(run("/azp help"), "/azp export - content [encounters, observed, zones or recipes]: what the game gives "
			.. "for the content tables")
		contains(run("/azp help"), "; cancel: stops it")
		contains(run("/azp help"), "/azp where - your map and position, for measuring a secret")
	end)

	it("has none of the export code once the packager comments out the debug block", function()
		local source = Mock.ReadSource("AzerothPrestige/Commands/Export.lua")
		notNil(source)
		local packaged = source:gsub("%-%-@debug@", "--[==[@debug@"):gsub("%-%-@end%-debug@", "--@end-debug@]==]")
		local chunk = loadstring(packaged, "@packaged/Commands/Export.lua")
		notNil(chunk)
		local private = { modules = {} }
		chunk("AzerothPrestige", private)
		eq(next(private.modules), nil)
		eq(private.Export, nil)
		-- Without the module, even a development flag left on answers the refusal.
		local Export = NS.Export
		NS.Export = nil
		contains(run("/azp export content"), "The command 'export' exists only in development builds.")
		contains(run("/azp where"), "The command 'where' exists only in development builds.")
		NS.Export = Export
	end)
end)
