-- Ladder: the 8 categories, the 22 tiers x 4 divisions with their thresholds, the 7 apex ranks and the Global ladder
-- (SPEC-01 §9.7.9, SPEC-02 §6.2-§6.4). Lua 5.1. Pure data and pure functions: no game API, no _G.
-- New in Azeroth Prestige.
--
-- Step 1 is Wood IV (0 PP), step 88 is Dragonite I. threshold(n) = round10(100 x (1.06^n - 1) / 0.06) for
-- n = step - 1 = 0..87 (SPEC-02 §6.3); the Global ladder has every threshold x 4 (§6.4). Tests/test_ladder.lua checks
-- the 88 values against the table of §6.3. Category, tier and apex names are English proper names, never translated
-- (ADR 0010 point 3); divisions are Roman numerals.
local _, ns = ...
local Ladder = {}
ns.Ladder, ns.modules = Ladder, ns.modules or {}
ns.modules.Ladder = Ladder

local type, ipairs = type, ipairs
local mathFloor, huge = math.floor, math.huge

-- The categories in the fixed order of SPEC-02 §6.2 (also the order of `pts` in profiles, SPEC-04).
Ladder.CATEGORIES = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
Ladder.CATEGORY_NAMES = {
	VAN = "Vanguard", DEL = "Delver", PAT = "Pathfinder", ADV = "Adventurer",
	DIP = "Diplomat", ART = "Artisan", MER = "Merchant", STE = "Steward",
}

Ladder.TIERS = {
	{ id = "WOOD", name = "Wood" }, { id = "STONE", name = "Stone" }, { id = "COPPER", name = "Copper" },
	{ id = "TIN", name = "Tin" }, { id = "BRONZE", name = "Bronze" }, { id = "IRON", name = "Iron" },
	{ id = "STEEL", name = "Steel" }, { id = "SILVER", name = "Silver" }, { id = "GOLD", name = "Gold" },
	{ id = "MITHRIL", name = "Mithril" }, { id = "TRUESILVER", name = "Truesilver" },
	{ id = "DARK_IRON", name = "Dark Iron" }, { id = "THORIUM", name = "Thorium" }, { id = "RUBY", name = "Ruby" },
	{ id = "SAPPHIRE", name = "Sapphire" }, { id = "EMERALD", name = "Emerald" }, { id = "TOPAZ", name = "Topaz" },
	{ id = "AMETHYST", name = "Amethyst" }, { id = "DIAMOND", name = "Diamond" }, { id = "ARCANITE", name = "Arcanite" },
	{ id = "ELEMENTIUM", name = "Elementium" }, { id = "DRAGONITE", name = "Dragonite" },
}

-- SPEC-11 Q2 (single point): division IV is the entry of every tier and I its top.
Ladder.DIVISIONS = { "IV", "III", "II", "I" }

Ladder.STEPS = #Ladder.TIERS * #Ladder.DIVISIONS   -- 88
Ladder.GLOBAL_FACTOR = 4                             -- §6.4: the Global thresholds are the category ones x 4
Ladder.SEATS = 100                                   -- seats of every apex rank, per category and realm (§6.3)
Ladder.SILVER_IV_STEP = 29                           -- the variety bonus of §6.4 counts categories at Silver IV
Ladder.BASE = 100                                    -- §6.3: base increment in PP
Ladder.GROWTH = 1.06                                 -- §6.3: growth per step

-- SPEC-11 Q11 (single point): the Legend threshold (Global: x 4 = 4 000 000).
Ladder.LEGEND_THRESHOLD = 1000000

-- From the lowest to the highest. Master starts at Dragonite I: the single minimum to enter the apex ranks (§6.3).
-- The field is `threshold` (not `min`: test_compat flags names of the client's functions).
Ladder.APEX = {
	{ id = "MASTER", name = "Master", threshold = 263460 },
	{ id = "GRANDMASTER", name = "Grandmaster", threshold = 340000 },
	{ id = "CHALLENGER", name = "Challenger", threshold = 410000 },
	{ id = "TITAN", name = "Titan", threshold = 500000 },
	{ id = "KEEPER", name = "Keeper", threshold = 620000 },
	{ id = "ASPECT", name = "Aspect", threshold = 780000 },
	{ id = "LEGEND", name = "Legend", threshold = Ladder.LEGEND_THRESHOLD },
}

-- The category thresholds of the 88 steps, from the formula of §6.3 (round half up to the nearest 10).
local THRESHOLDS = {}
for step = 1, Ladder.STEPS do
	local n = step - 1
	local raw = Ladder.BASE * ((Ladder.GROWTH ^ n - 1) / (Ladder.GROWTH - 1))
	THRESHOLDS[step] = mathFloor(raw / 10 + 0.5) * 10
end
Ladder.THRESHOLDS = THRESHOLDS

local function isStep(step)
	return type(step) == "number" and step >= 1 and step <= Ladder.STEPS and step == mathFloor(step)
end

local function isPP(pp)
	return type(pp) == "number" and pp == pp and pp >= 0 and pp < huge
end

local function factor(global) return global and Ladder.GLOBAL_FACTOR or 1 end

-- The threshold of a step 1..88 (x 4 for the Global ladder); nil, "BAD_STEP" for anything else.
function Ladder.Threshold(step, global)
	if not isStep(step) then return nil, "BAD_STEP" end
	return THRESHOLDS[step] * factor(global)
end

-- The highest step whose threshold is <= pp; nil, "BAD_PP" for a value that is not a finite number >= 0.
function Ladder.StepOf(pp, global)
	if not isPP(pp) then return nil, "BAD_PP" end
	local f = factor(global)
	for step = Ladder.STEPS, 2, -1 do
		if pp >= THRESHOLDS[step] * f then return step end
	end
	return 1
end

-- tierIndex 1..22, divisionIndex 1..4 (1 = IV) and the tier id of a step; nil, "BAD_STEP" for anything else.
function Ladder.StepInfo(step)
	if not isStep(step) then return nil, "BAD_STEP" end
	local per = #Ladder.DIVISIONS
	local tierIndex = mathFloor((step - 1) / per) + 1
	local divisionIndex = (step - 1) % per + 1
	return tierIndex, divisionIndex, Ladder.TIERS[tierIndex].id
end

-- The ids of the apex ranks whose threshold is <= pp, from the lowest. Only eligibility: the seats are given by the
-- weekly cascade of §13.3 (M6). nil, "BAD_PP" for a bad value.
function Ladder.ApexFor(pp, global)
	if not isPP(pp) then return nil, "BAD_PP" end
	local f, list = factor(global), {}
	for _, apex in ipairs(Ladder.APEX) do
		if pp >= apex.threshold * f then list[#list + 1] = apex.id end
	end
	return list
end
