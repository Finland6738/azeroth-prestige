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
}

-- The milestones that are complete: the last step of a milestone adds it here when it turns its switches on
-- (docs/RELEASING.md checks that every other switch is off).
local COMPLETE = {}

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
		eq(#NS.Features.Names(), 20)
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

describe("a test turns switches on", function()
	before_boot(function(M) M.features = { network = true, delver = true } end)

	it("before the addon loads, leaving the others as shipped", function()
		eq(NS.Features.network, true)
		truthy(NS.Features.On("delver"))
		falsy(NS.Features.On("adventurer"))
	end)

	it("and they stay through a /reload", function()
		Mock.Reload()
		eq(NS.Features.network, true)
		eq(NS.Features.delver, true)
		eq(NS.Features.adventurer, false)
	end)
end)

describe("the switches are constants of the build", function()
	it("a change in a running game is lost at the next /reload", function()
		NS.Features.ui = true
		Mock.Reload()
		eq(NS.Features.ui, false)
	end)

	it("a misspelled switch in a test is an error, not a silent pass", function()
		contains(raises(function() T.boot(function(M) M.features = { nettwork = true } end) end), "nettwork")
		contains(raises(function() T.boot(function(M) M.features = { IMPLIES = false } end) end), "IMPLIES")
	end)
end)

-- M1 ships nothing behind a switch: with every switch off or on the addon says and does the same.
local function m1Behaviour()
	describe("loads and answers /azp help", function()
		it("without errors, printing the same lines", function()
			eq(#Mock.errors, 0)
			eq(#Mock.output, 0)
			Mock.Slash("/azp help")
			deepEq(Mock.PlainOutput(), {
				"Azeroth Prestige: Commands (/azp or /prestige):",
				"Azeroth Prestige: /azp help - show this list",
				"Azeroth Prestige: /azp stats - your points and ranks",
				"Azeroth Prestige: /azp debug - a report to copy into a bug report",
				"Azeroth Prestige: /azp sim - add simulated events: <ruleId> [1-50], or clear",
			})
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
