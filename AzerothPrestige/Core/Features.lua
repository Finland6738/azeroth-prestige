-- Features: the switches of the unfinished features (ADR 0017, SPEC-01 §9.9). Lua 5.1.
-- Adapted from Azeroth Accord (Core/Features.lua), same owner, GPL-3.0 (ADR 0013).
-- A switch that is off means: no event registered, nothing written, sent or shown. The values are constants of the
-- build: no command changes them in game. A milestone turns its switches on in its last step.
local _, ns = ...

local Features = {
	-- M2: category trackers and the import at first install
	delver = true, adventurer = true, pathfinder = true, artisan = true, backfill = true,
	-- M3: interface and celebrations
	ui = true, celebrations = true,
	-- M4: network and badges
	network = false, badges = false,
	-- M5: social trackers and the Hardcore memorial
	vanguard = false, merchant = false, diplomat = false, steward = false, hardcore = false,
	-- M6: leaderboards and apex ranks
	leaderboards = false, apex = false,
	-- M7: extensions
	api = false, contracts = false, adapters = false, lists = false,
	-- plan E: the export and the import of the character's data
	backup = false,
}
ns.Features, ns.modules = Features, ns.modules or {}
ns.modules.Features = Features

-- A switch that is also on while another one is. The lists are not followed further: "apex" needs the network
-- through the leaderboards, so it is listed under both.
local IMPLIES = {
	network = { "badges", "leaderboards", "apex", "contracts" },
	leaderboards = { "apex" },
}
Features.IMPLIES = IMPLIES

-- True while the switch `name` is on, or a switch that implies it is; false for a name without a switch.
function Features.On(name)
	if Features[name] == true then return true end
	for _, other in ipairs(IMPLIES[name] or {}) do
		if Features[other] == true then return true end
	end
	return false
end

-- The switch of each category's tracker.
Features.TRACKERS = {
	VAN = "vanguard", DEL = "delver", PAT = "pathfinder", ADV = "adventurer",
	DIP = "diplomat", ART = "artisan", MER = "merchant", STE = "steward",
}

-- True when the activities of a category are counted: its tracker is switched on.
function Features.Counts(cat) return Features.On(Features.TRACKERS[cat]) end

-- Every switch, in alphabetical order (tests, /azp debug).
function Features.Names()
	local names = {}
	for name, value in pairs(Features) do
		if type(value) == "boolean" then names[#names + 1] = name end
	end
	table.sort(names)
	return names
end
