-- Ladder: the 8 categories, the 26 material ranks x 4 divisions with their thresholds, the 9 apex ranks, the five
-- families and the Global ladder (SPEC-01 §9.7.9, SPEC-02 §6.2-§6.4). Lua 5.1. Pure data and pure functions: no game
-- API, no _G. New in Azeroth Prestige.
--
-- Step 1 is Wood IV (0 PP), step 104 is Dragonite I. The increment of step j is d(1) = 100 and
-- d(j) = d(j - 1) x (1.048 + 0.0004 x max(0, j - 24)); threshold(n) = round10(d(1) + ... + d(n)) for n = step - 1 =
-- 0..103 (SPEC-02 §6.3: the Q31 growth up to Bronze I, then rising, M2.12). The Global ladder has every threshold x 8
-- (§6.4). Tests/test_ladder.lua checks the 104 values and the 9 apex against the table of §6.3. Rank and category names
-- are English proper names, never translated (ADR 0010 point 3); the family names are translated (RANK_<ID> and
-- FAMILY_<ID> in Locales/). Divisions are Roman numerals.
--
-- The saved peaks are step indexes (SPEC-04 §10.1): a change of the steps or of the growth needs a schema migration of
-- the peaks that would ask less (Core/Config/Migrations.lua, number 2 maps the 88 steps of v0.1.0 to these 104). M2.12 only
-- raised thresholds of the same 104 steps, so the peaks saved under Q31 keep their step.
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

-- The five families of the owner's decision of 2026-11-29 (SPEC-00 §22 D-47), from the lowest. `name` is the English
-- name (proposed, SPEC-11 Q31); the shown name is FAMILY_<ID> of the locale. `dot` is the colour of the family dot on
-- the badges (SPEC-08 §14.7).
Ladder.FAMILIES = {
	{ id = "FORGE", name = "Forge Origins", dot = "white" },
	{ id = "NOBLE", name = "Noble and Arcane Metals", dot = "green" },
	{ id = "CRYSTAL", name = "Crystal Hearts", dot = "blue" },
	{ id = "MYTH", name = "Mythic Alloys", dot = "purple" },
	{ id = "ASCENSION", name = "Eternal Ascension", dot = "orange" },
}

-- The 26 material ranks, from the lowest, each with its family (§6.3). The field is still `TIERS` (the code calls a
-- material rank a tier); every one has the 4 divisions.
Ladder.TIERS = {
	{ id = "WOOD", name = "Wood", family = "FORGE" }, { id = "BONE", name = "Bone", family = "FORGE" },
	{ id = "STONE", name = "Stone", family = "FORGE" }, { id = "COPPER", name = "Copper", family = "FORGE" },
	{ id = "TIN", name = "Tin", family = "FORGE" }, { id = "BRONZE", name = "Bronze", family = "FORGE" },
	{ id = "IRON", name = "Iron", family = "FORGE" }, { id = "STEEL", name = "Steel", family = "FORGE" },
	{ id = "SILVER", name = "Silver", family = "NOBLE" }, { id = "GOLD", name = "Gold", family = "NOBLE" },
	{ id = "PLATINUM", name = "Platinum", family = "NOBLE" }, { id = "MITHRIL", name = "Mithril", family = "NOBLE" },
	{ id = "TRUESILVER", name = "Truesilver", family = "NOBLE" },
	{ id = "DARK_IRON", name = "Dark Iron", family = "NOBLE" }, { id = "THORIUM", name = "Thorium", family = "NOBLE" },
	{ id = "TOPAZ", name = "Topaz", family = "CRYSTAL" }, { id = "AMETHYST", name = "Amethyst", family = "CRYSTAL" },
	{ id = "SAPPHIRE", name = "Sapphire", family = "CRYSTAL" }, { id = "EMERALD", name = "Emerald", family = "CRYSTAL" },
	{ id = "RUBY", name = "Ruby", family = "CRYSTAL" }, { id = "DIAMOND", name = "Diamond", family = "CRYSTAL" },
	{ id = "OBSIDIAN", name = "Obsidian", family = "CRYSTAL" },
	{ id = "ARCANITE", name = "Arcanite", family = "MYTH" }, { id = "ORICHALCUM", name = "Orichalcum", family = "MYTH" },
	{ id = "ELEMENTIUM", name = "Elementium", family = "MYTH" }, { id = "DRAGONITE", name = "Dragonite", family = "MYTH" },
}

-- SPEC-11 Q2 (single point): division IV is the entry of every tier and I its top.
Ladder.DIVISIONS = { "IV", "III", "II", "I" }

Ladder.STEPS = #Ladder.TIERS * #Ladder.DIVISIONS   -- 104
Ladder.GLOBAL_FACTOR = 8                             -- §6.4: the Global thresholds are the category ones x 8 (M2.12)
Ladder.SEATS = 100                                   -- seats of every apex rank, per category and realm (§6.3)
Ladder.SILVER_IV_STEP = 33                           -- the variety bonus of §6.4 counts categories at Silver IV
Ladder.BASE = 100                                    -- §6.3: base increment in PP

-- SPEC-11 Q31 (single point, answered by the owner on 2026-11-29): the growth per step and the thresholds of the apex
-- ranks.
Ladder.GROWTH = 1.048
-- M2.12 (owner, 2026-11-29): after Bronze I the growth of step j rises by GROWTH_STEP per step, so the climb to
-- Dragonite I lasts about 2 years at the reference pace (SPEC-02 §6.3). Steps up to GROWTH_FROM keep the Q31 growth.
Ladder.GROWTH_STEP = 0.0004
Ladder.GROWTH_FROM = 24

-- SPEC-11 Q11 (single point): the Legend threshold (Global: x 8 = 17 680 000).
Ladder.LEGEND_THRESHOLD = 2210000

-- The category thresholds of the 104 steps, from the formula of §6.3 (round half up to the nearest 10).
-- d(1) = BASE, d(j) = d(j - 1) x (GROWTH + GROWTH_STEP x max(0, j - GROWTH_FROM)); threshold(n) = round10(d(1) + ...
-- + d(n)). Up to j = 24 this is the Q31 sum 100 x (1.048^n - 1) / 0.048.
local THRESHOLDS = { 0 }
do
	local d, total = Ladder.BASE, 0
	for j = 1, Ladder.STEPS - 1 do
		if j > 1 then
			local extra = j > Ladder.GROWTH_FROM and Ladder.GROWTH_STEP * (j - Ladder.GROWTH_FROM) or 0
			d = d * (Ladder.GROWTH + extra)
		end
		total = total + d
		THRESHOLDS[j + 1] = mathFloor(total / 10 + 0.5) * 10
	end
end
Ladder.THRESHOLDS = THRESHOLDS

-- The 9 apex ranks of the family Eternal Ascension, without divisions, from the lowest: the Q31 values x 571 940 /
-- 258 510, rounded to 10 000 (M2.12). Challenger starts
-- at Dragonite I, the single minimum to enter the apex ranks (§6.3, D-35); Legend is Q11. The field is `threshold`
-- (not `min`: test_compat flags names of the client's functions).
Ladder.APEX = {
	{ id = "CHALLENGER", name = "Challenger", threshold = THRESHOLDS[Ladder.STEPS] },
	{ id = "MASTER", name = "Master", threshold = 690000 },
	{ id = "GRANDMASTER", name = "Grandmaster", threshold = 800000 },
	{ id = "ASCENDANT", name = "Ascendant", threshold = 950000 },
	{ id = "ASPECT", name = "Aspect", threshold = 1130000 },
	{ id = "KEEPER", name = "Keeper", threshold = 1330000 },
	{ id = "TITAN", name = "Titan", threshold = 1570000 },
	{ id = "CELESTIAL", name = "Celestial", threshold = 1860000 },
	{ id = "LEGEND", name = "Legend", threshold = Ladder.LEGEND_THRESHOLD },
}
for _, apex in ipairs(Ladder.APEX) do apex.family = "ASCENSION" end

local function isStep(step)
	return type(step) == "number" and step >= 1 and step <= Ladder.STEPS and step == mathFloor(step)
end

local function isPP(pp)
	return type(pp) == "number" and pp == pp and pp >= 0 and pp < huge
end

local function factor(global) return global and Ladder.GLOBAL_FACTOR or 1 end

-- The threshold of a step 1..104 (x 8 for the Global ladder); nil, "BAD_STEP" for anything else.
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

-- tierIndex 1..26, divisionIndex 1..4 (1 = IV), the tier id and the family id of a step; nil, "BAD_STEP" for anything
-- else.
function Ladder.StepInfo(step)
	if not isStep(step) then return nil, "BAD_STEP" end
	local per = #Ladder.DIVISIONS
	local tierIndex = mathFloor((step - 1) / per) + 1
	local divisionIndex = (step - 1) % per + 1
	local tier = Ladder.TIERS[tierIndex]
	return tierIndex, divisionIndex, tier.id, tier.family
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
