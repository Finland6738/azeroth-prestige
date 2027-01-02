-- Adapted from Azeroth Accord (Tests/test_features.lua), same owner, GPL-3.0 (ADR 0013).
-- The feature switches (Core/Features.lua, ADR 0017, SPEC-01 §9.9): every switch of the specification exists, the
-- shipped values are those of the finished milestones, On follows IMPLIES (not further), and a test can turn a switch
-- on or off before the addon loads. M1 has no switch of its own: nothing it ships changes with them.

-- SPEC-01 §9.9: the switches of each milestone.
local MILESTONES = {
	M2 = { "delver", "adventurer", "pathfinder", "artisan", "backfill" },
	M3 = { "ui", "celebrations" },
	M4 = { "network", "badges" },
	M5 = { "vanguard", "merchant", "diplomat", "steward", "hardcore" },
	M6 = { "leaderboards", "apex" },
	M7 = { "api", "contracts", "adapters", "lists" },
	E = { "backup" },       -- the plan of the export and the import (docs/roadmap/E-export-import.md)
}

-- The milestones that are complete: the last step of a milestone adds it here when it turns its switches on
-- (docs/RELEASING.md checks that every other switch is off).
local COMPLETE = { M2 = true, M3 = true, E = true }

local function allSwitches()
	local names = {}
	for _, list in pairs(MILESTONES) do
		for _, name in ipairs(list) do names[#names + 1] = name end
	end
	table.sort(names)
	return names
end

local function output() return table.concat(Mock.PlainOutput(), "\n") end

describe("the switches", function()
	it("are exactly the ones of the specification, listed in alphabetical order", function()
		deepEq(NS.Features.Names(), allSwitches())
		eq(#NS.Features.Names(), 21)
		eq(NS.modules.Features, NS.Features)
	end)

	it("ship on for the finished milestones and off for every other one", function()
		local expected = {}
		for milestone, list in pairs(MILESTONES) do
			for _, name in ipairs(list) do expected[name] = COMPLETE[milestone] == true end
		end
		for _, name in ipairs(NS.Features.Names()) do
			eq(NS.Features[name], expected[name], "the shipped value of " .. name)
		end
	end)

	it("are booleans, and a name without a switch is off", function()
		for _, name in ipairs(NS.Features.Names()) do eq(type(NS.Features[name]), "boolean", name) end
		falsy(NS.Features.On("unknown"))
		falsy(NS.Features.On("On"))
		falsy(NS.Features.On("IMPLIES"))
		falsy(NS.Features.On(""))
	end)

	it("On answers true when the switch is on and false when it is off", function()
		for _, name in ipairs(NS.Features.Names()) do
			local shipped = NS.Features[name]
			NS.Features[name] = true
			truthy(NS.Features.On(name), name .. " on")
			NS.Features[name] = false
			if not NS.Features.IMPLIES[name] then falsy(NS.Features.On(name), name .. " off") end
			NS.Features[name] = shipped
		end
	end)
end)

describe("IMPLIES", function()
	local function allOff()
		for _, name in ipairs(NS.Features.Names()) do NS.Features[name] = false end
	end

	it("is the table of the specification, naming only switches", function()
		deepEq(NS.Features.IMPLIES, {
			network = { "badges", "leaderboards", "apex", "contracts" },
			leaderboards = { "apex" },
		})
		local known = {}
		for _, name in ipairs(NS.Features.Names()) do known[name] = true end
		for name, others in pairs(NS.Features.IMPLIES) do
			truthy(known[name], name)
			for _, other in ipairs(others) do truthy(known[other], other) end
		end
	end)

	it("turns the network on with badges, leaderboards, apex or contracts, and the leaderboards with apex", function()
		for _, other in ipairs({ "badges", "leaderboards", "apex", "contracts" }) do
			allOff()
			falsy(NS.Features.On("network"))
			NS.Features[other] = true
			truthy(NS.Features.On("network"), other .. " turns the network on")
		end
		allOff()
		NS.Features.apex = true
		truthy(NS.Features.On("leaderboards"))
		truthy(NS.Features.On("network"))
	end)

	it("works in one direction only, and does not follow a chain", function()
		allOff()
		NS.Features.network = true
		falsy(NS.Features.On("badges"))
		falsy(NS.Features.On("apex"))
		allOff()
		NS.Features.leaderboards = true
		falsy(NS.Features.On("apex"))
		-- apex is listed under network itself: a switch that is only implied by an implied one would stay off
		allOff()
		NS.Features.IMPLIES.badges = { "adapters" }
		NS.Features.adapters = true
		truthy(NS.Features.On("badges"))
		falsy(NS.Features.On("network"))
	end)
end)

describe("features: backup", function()
	it("is on, implies nothing and nothing implies it: no event, no timer, no field saved until somebody asks", function()
		eq(NS.Features.backup, true)
		isNil(NS.Features.IMPLIES.backup)
		for _, others in pairs(NS.Features.IMPLIES) do
			for _, other in ipairs(others) do truthy(other ~= "backup") end
		end
		local function state()
			return { NS.Bus:Count("CHARACTER_REGISTERED"), NS.Bus:Count("LEDGER_APPENDED"), Mock.PendingTimers(), NS.Config.Copy(AzerothPrestigeCharDB), NS.Config.Copy(AzerothPrestigeDB) }
		end
		local on = state()
		T.boot(function(M) M.features = { backup = false } end)
		deepEq(state(), on)
		T.boot()
		for _, line in ipairs({ "/azp export", "/azp import", "/azp import undo", "/azp import x" }) do Mock.Slash(line) end
		NS.AskBox.Close()
		NS.Diagnostics.Box():Hide()
		Mock.Advance(5)
		deepEq(NS.Config.Copy(AzerothPrestigeCharDB).before, nil)
		for _, field in ipairs({ "joined", "imported", "before" }) do isNil(AzerothPrestigeCharDB[field], field) end
	end)
end)

describe("a test turns switches on", function()
	before_boot(function(M) M.features = { network = true, delver = false } end)

	it("before the addon loads, leaving the others as shipped", function()
		eq(NS.Features.network, true)
		falsy(NS.Features.On("delver"))
		truthy(NS.Features.On("adventurer"))
		falsy(NS.Features.On("vanguard"))
	end)

	it("and they stay through a /reload", function()
		Mock.Reload()
		eq(NS.Features.network, true)
		eq(NS.Features.delver, false)
		eq(NS.Features.adventurer, true)
	end)
end)

describe("the switches are constants of the build", function()
	it("a change in a running game is lost at the next /reload", function()
		NS.Features.ui = false
		NS.Features.vanguard = true
		Mock.Reload()
		eq(NS.Features.ui, true)
		eq(NS.Features.vanguard, false)
	end)

	it("a misspelled switch in a test is an error, not a silent pass", function()
		contains(raises(function() T.boot(function(M) M.features = { nettwork = true } end) end), "nettwork")
		contains(raises(function() T.boot(function(M) M.features = { IMPLIES = false } end) end), "IMPLIES")
	end)
end)

-- M2.8: the four category trackers and the import ship on; the later milestones ship off.
local M2_EVENTS = {
	delver = { "ENCOUNTER_END", "ENCOUNTER_START", "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "PLAYER_ENTERING_WORLD",
		"PLAYER_FLAGS_CHANGED", "UPDATE_INSTANCE_INFO" },
	adventurer = { "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_REMOVED",
		"QUEST_TURNED_IN", "UPDATE_FACTION" },
	pathfinder = { "MAP_EXPLORATION_UPDATED", "PLAYER_ENTERING_WORLD", "TAXIMAP_OPENED", "TAXI_NODE_STATUS_CHANGED",
		"UI_INFO_MESSAGE", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" },
	artisan = { "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW",
		"UNIT_SPELLCAST_SUCCEEDED" },
}

local function listened(name)
	local out = {}
	for event in pairs(NS.Trackers.Get(name).listening) do out[#out + 1] = event end
	table.sort(out)
	return out
end

describe("the M2 switches as shipped", function()
	it("are on", function()
		for _, name in ipairs(MILESTONES.M2) do
			eq(NS.Features[name], true, name)
			truthy(NS.Features.On(name), name)
		end
	end)

	for name, events in pairs(M2_EVENTS) do
		it("start the " .. name .. " tracker, which registers its game events and handles them", function()
			local tracker = NS.Trackers.Get(name)
			truthy(tracker.running)
			deepEq(listened(name), events)
			local before = tracker.counts.events
			local event = events[1]
			Mock.Fire(event)
			eq(tracker.counts.events, before + 1, event .. " reaches the tracker")
			eq(tracker.counts.errors, 0)
		end)
	end

	it("start the import of the first start", function()
		truthy(NS.Timers:Waiting("backfill.start"))
		Mock.Advance(60)
		truthy(AzerothPrestigeCharDB.trackers.bf.finished)
		eq(#Mock.errors, 0)
	end)
end)

describe("with the M2 switches off nothing of the trackers runs", function()
	before_boot(function(M)
		local off = {}
		for _, name in ipairs(MILESTONES.M2) do off[name] = false end
		M.features = off
	end)

	it("registers no game event, starts no timer and writes no state", function()
		NS.Timers:Cancel("played.ask")   -- of Core/Played.lua, which every session has
		eq(NS.Timers:DebugLines()[1], "Timers: 0 waiting, 0 error(s)")
		for name, events in pairs(M2_EVENTS) do
			falsy(NS.Trackers.Get(name).running, name)
			deepEq(listened(name), {})
			for _, event in ipairs(events) do Mock.Fire(event) end
			eq(NS.Trackers.Get(name).counts.events, 0, name)
		end
		Mock.Advance(60)
		for _, tag in ipairs({ "artisan.login", "artisan.scan", "backfill.start", "pathfinder.baseline",
			"pathfinder.coarse", "pathfinder.secret" }) do
			falsy(NS.Timers:Waiting(tag), tag)
		end
		deepEq(AzerothPrestigeCharDB.trackers, {})
		deepEq(AzerothPrestigeCharDB.ledger, {})
		falsy(output():find("Welcome", 1, true), "no welcome of the import")
	end)
end)

-- M3.12: the window and the celebrations ship on; everything of M4 and later ships off.
local function registeredCommand(name)
	for _, command in ipairs(NS.addon.commands) do
		if command.name == name then return command end
	end
end

describe("the M3 switches as shipped", function()
	it("are on, with those of M2, and every switch of M4 and later is off", function()
		local on = {}
		for _, name in ipairs(NS.Features.Names()) do
			if NS.Features.On(name) then on[#on + 1] = name end
		end
		deepEq(on, { "adventurer", "artisan", "backfill", "backup", "celebrations", "delver", "pathfinder", "ui" })
		for _, milestone in ipairs({ "M4", "M5", "M6", "M7" }) do
			for _, name in ipairs(MILESTONES[milestone]) do
				eq(NS.Features[name], false, name)
				falsy(NS.Features.On(name), name)
			end
		end
	end)

	it("open the window with /prestige and make the minimap button", function()
		notNil(NS.MinimapButton.Button())
		eq(AzerothPrestigeFrame, nil, "the window is not made before it is asked for")
		Mock.Slash("/prestige")
		truthy(AzerothPrestigeFrame:IsShown())
		eq(#Mock.errors, 0)
	end)

	it("start the celebration queue, with its preview command, which is not a development one", function()
		eq(NS.Bus:Count("PROMOTION") > 0, true)
		local command = registeredCommand("celebrate")
		notNil(command)
		eq(command.dev, false)
		NS.Config.DEV = false
		Mock.LoadingScreen(false)
		Mock.Advance(2)
		Mock.Slash("/azp celebrate test division")
		notNil(NS.CelebrationPlayer.Current())
		eq(#Mock.errors, 0)
	end)

	it("keep sim, the export of the content and where for development builds only", function()
		NS.Config.DEV = false
		for _, name in ipairs({ "sim", "where" }) do
			eq(registeredCommand(name).dev, true, name)
			Mock.ClearOutput()
			Mock.Slash("/azp " .. name)
			deepEq(Mock.PlainOutput(),
				{ "Azeroth Prestige: The command '" .. name .. "' exists only in development builds." }, name)
		end
	end)
end)

describe("with the M3 switches off nothing of the interface exists", function()
	before_boot(function(M) M.features = { ui = false, celebrations = false } end)

	it("has no window, no minimap button, no listener of promotions and no preview command", function()
		eq(NS.MinimapButton.Button(), nil)
		Mock.Slash("/prestige")
		eq(AzerothPrestigeFrame, nil)
		eq(NS.Bus:Count("PROMOTION"), 0)
		eq(registeredCommand("celebrate"), nil)
		eq(#Mock.errors, 0)
	end)
end)

-- M1 ships nothing behind a switch: with every switch off or on the addon says and does the same, but for the commands
-- of the celebrations (M3.9) and of the network's privacy (M4.11).
local function m1Behaviour()
	describe("loads and answers /azp help", function()
		it("without errors, printing the same lines", function()
			eq(#Mock.errors, 0)
			eq(#Mock.output, 0)
			Mock.Slash("/azp help")
			local lines = {
				"Azeroth Prestige: Commands (/azp or /prestige):",
				"Azeroth Prestige: /azp help - show this list",
				"Azeroth Prestige: /azp stats - your points and ranks; add a category for its last events",
				"Azeroth Prestige: /azp debug - a report to copy into a bug report",
				"Azeroth Prestige: /azp sim - add simulated events: <ruleId> [1-50], or clear",
				"Azeroth Prestige: /azp export - content [encounters, observed, zones or recipes]: what the game gives "
					.. "for the content tables, to paste into an issue; cancel: stops it",
				"Azeroth Prestige: /azp where - your map and position, for measuring a secret",
			}
			if NS.Features.backup then
				table.insert(lines, 7, "Azeroth Prestige: /azp import - put back an exported text, to paste; undo: goes back "
					.. "to before the last import")
				table.insert(lines, 6, "Azeroth Prestige: /azp export - this character's points and history as a text, to copy "
					.. "and keep")
			end
			-- the commands behind a switch: /azp privacy (M4.11) and the preview of the celebrations (M3.9)
			if NS.Features.network then
				lines[#lines + 1] = "Azeroth Prestige: /azp privacy - what the addon sends to other players, and what "
					.. "it never sends"
			end
			if NS.Features.celebrations then
				lines[#lines + 1] = "Azeroth Prestige: /azp celebrate - test <level>: preview a celebration (division, "
					.. "material, family, apex, legend or demotion)"
			end
			deepEq(Mock.PlainOutput(), lines)
			falsy(output():find("coming", 1, true))
		end)
	end)
end

describe("with every switch off", function()
	before_boot(function(M)
		local off = {}
		for _, name in ipairs(allSwitches()) do off[name] = false end
		M.features = off
	end)
	m1Behaviour()
end)

describe("with every switch on", function()
	before_boot(function(M)
		local on = {}
		for _, name in ipairs(allSwitches()) do on[name] = true end
		M.features = on
	end)
	m1Behaviour()
end)
