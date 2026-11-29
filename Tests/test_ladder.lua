-- Data/Ladder.lua (M1.6, M2.11): categories, the 26 material ranks x 4 divisions, the five families, the 9 apex ranks
-- and the Global ladder (SPEC-01 §9.7.9, SPEC-02 §6.2-§6.4, SPEC-11 Q2, Q11 and Q31). New in Azeroth Prestige.
local function L() return NS.Ladder end

-- The table of SPEC-02 §6.3, copied by hand: one row per material rank, its family, divisions IV, III, II, I.
local TABLE = {
	{ "WOOD", "Wood", "FORGE", 0, 100, 200, 310 },
	{ "BONE", "Bone", "FORGE", 430, 550, 680, 810 },
	{ "STONE", "Stone", "FORGE", 950, 1090, 1250, 1410 },
	{ "COPPER", "Copper", "FORGE", 1570, 1750, 1930, 2130 },
	{ "TIN", "Tin", "FORGE", 2330, 2540, 2760, 2990 },
	{ "BRONZE", "Bronze", "FORGE", 3240, 3490, 3760, 4040 },
	{ "IRON", "Iron", "FORGE", 4340, 4640, 4970, 5300 },
	{ "STEEL", "Steel", "FORGE", 5660, 6030, 6420, 6830 },
	{ "SILVER", "Silver", "NOBLE", 7260, 7700, 8170, 8670 },
	{ "GOLD", "Gold", "NOBLE", 9180, 9720, 10290, 10880 },
	{ "PLATINUM", "Platinum", "NOBLE", 11510, 12160, 12840, 13560 },
	{ "MITHRIL", "Mithril", "NOBLE", 14310, 15100, 15920, 16790 },
	{ "TRUESILVER", "Truesilver", "NOBLE", 17690, 18640, 19630, 20680 },
	{ "DARK_IRON", "Dark Iron", "NOBLE", 21770, 22910, 24110, 25370 },
	{ "THORIUM", "Thorium", "NOBLE", 26690, 28070, 29520, 31040 },
	{ "TOPAZ", "Topaz", "CRYSTAL", 32630, 34290, 36040, 37870 },
	{ "AMETHYST", "Amethyst", "CRYSTAL", 39780, 41790, 43900, 46110 },
	{ "SAPPHIRE", "Sapphire", "CRYSTAL", 48420, 50840, 53390, 56050 },
	{ "EMERALD", "Emerald", "CRYSTAL", 58840, 61760, 64830, 68040 },
	{ "RUBY", "Ruby", "CRYSTAL", 71400, 74930, 78630, 82500 },
	{ "DIAMOND", "Diamond", "CRYSTAL", 86560, 90820, 95280, 99950 },
	{ "OBSIDIAN", "Obsidian", "CRYSTAL", 104850, 109980, 115360, 121000 },
	{ "ARCANITE", "Arcanite", "MYTH", 126910, 133100, 139590, 146390 },
	{ "ORICHALCUM", "Orichalcum", "MYTH", 153510, 160980, 168810, 177010 },
	{ "ELEMENTIUM", "Elementium", "MYTH", 185610, 194620, 204060, 213950 },
	{ "DRAGONITE", "Dragonite", "MYTH", 224320, 235190, 246580, 258510 },
}

-- The 9 apex ranks of §6.3, from the lowest (Q31; Legend is Q11).
local APEX = {
	{ "CHALLENGER", "Challenger", 258510 }, { "MASTER", "Master", 310000 }, { "GRANDMASTER", "Grandmaster", 360000 },
	{ "ASCENDANT", "Ascendant", 430000 }, { "ASPECT", "Aspect", 510000 }, { "KEEPER", "Keeper", 600000 },
	{ "TITAN", "Titan", 710000 }, { "CELESTIAL", "Celestial", 840000 }, { "LEGEND", "Legend", 1000000 },
}

local FAMILIES = {
	{ "FORGE", "Forge Origins", "white" }, { "NOBLE", "Noble and Arcane Metals", "green" },
	{ "CRYSTAL", "Crystal Hearts", "blue" }, { "MYTH", "Mythic Alloys", "purple" },
	{ "ASCENSION", "Eternal Ascension", "orange" },
}

local function tableThreshold(step)
	local row = TABLE[math.floor((step - 1) / 4) + 1]
	return row[(step - 1) % 4 + 4]
end

describe("the categories", function()
	it("are the 8 of SPEC-02 §6.2 in their fixed order, with their English names", function()
		deepEq(L().CATEGORIES, { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" })
		deepEq(L().CATEGORY_NAMES, { VAN = "Vanguard", DEL = "Delver", PAT = "Pathfinder", ADV = "Adventurer",
			DIP = "Diplomat", ART = "Artisan", MER = "Merchant", STE = "Steward" })
		eq(NS.modules.Ladder, L())
	end)

	it("match Config's list and its number of steps", function()
		deepEq(NS.Config.CATEGORIES, L().CATEGORIES)
		eq(NS.Config.MAX_STEP, L().STEPS)
	end)
end)

describe("the families (the owner's decision of 2026-11-29)", function()
	it("are five, from the lowest, with their dot colours: white, green, blue, purple, orange", function()
		eq(#L().FAMILIES, 5)
		for i, row in ipairs(FAMILIES) do
			eq(L().FAMILIES[i].id, row[1], "family " .. i)
			eq(L().FAMILIES[i].name, row[2], "family " .. i)
			eq(L().FAMILIES[i].dot, row[3], "family " .. i)
		end
	end)

	it("hold 8, 7, 7 and 4 material ranks, and the 9 apex ranks in the fifth", function()
		local count = {}
		for _, tier in ipairs(L().TIERS) do count[tier.family] = (count[tier.family] or 0) + 1 end
		deepEq(count, { FORGE = 8, NOBLE = 7, CRYSTAL = 7, MYTH = 4 })
		for _, apex in ipairs(L().APEX) do eq(apex.family, "ASCENSION", apex.id) end
	end)

	it("never go back: the families of the material ranks follow their order", function()
		local order = {}
		for i, family in ipairs(L().FAMILIES) do order[family.id] = i end
		for i = 2, #L().TIERS do
			truthy(order[L().TIERS[i].family] >= order[L().TIERS[i - 1].family], L().TIERS[i].id)
		end
	end)

	it("every rank and family has its name in both locales; rank names stay English (ADR 0010 point 3)", function()
		for _, list in ipairs({ L().TIERS, L().APEX }) do
			for _, rank in ipairs(list) do eq(NS.L["RANK_" .. rank.id], rank.name, rank.id) end
		end
		for _, family in ipairs(L().FAMILIES) do eq(NS.L["FAMILY_" .. family.id], family.name, family.id) end
	end)
end)

describe("the material ranks and divisions", function()
	it("are 26 material ranks x 4 divisions = 104 steps, with the names and families of §6.3", function()
		eq(#L().TIERS, 26)
		eq(L().STEPS, 104)
		for i, row in ipairs(TABLE) do
			eq(L().TIERS[i].id, row[1], "tier " .. i)
			eq(L().TIERS[i].name, row[2], "tier " .. i)
			eq(L().TIERS[i].family, row[3], "tier " .. i)
		end
	end)

	it("go from IV, the entry, to I, the top (Q2)", function()
		deepEq(L().DIVISIONS, { "IV", "III", "II", "I" })
		eq(L().Threshold(1), 0, "Wood IV is the start")
		eq(L().Threshold(4), 310, "Wood I is the top of Wood")
		eq(L().Threshold(5), 430, "Bone IV follows Wood I")
	end)

	it("StepInfo gives the tier, the division, the tier id and the family of every step", function()
		local a, b, c, d = L().StepInfo(1)
		deepEq({ a, b, c, d }, { 1, 1, "WOOD", "FORGE" })
		a, b, c, d = L().StepInfo(33)
		deepEq({ a, b, c, d }, { 9, 1, "SILVER", "NOBLE" })
		a, b, c, d = L().StepInfo(61)
		deepEq({ a, b, c, d }, { 16, 1, "TOPAZ", "CRYSTAL" })
		a, b, c, d = L().StepInfo(104)
		deepEq({ a, b, c, d }, { 26, 4, "DRAGONITE", "MYTH" })
		for step = 1, 104 do
			local tier, division, id, family = L().StepInfo(step)
			eq((tier - 1) * 4 + division, step)
			eq(id, TABLE[tier][1])
			eq(family, TABLE[tier][3])
		end
	end)

	it("StepInfo refuses what is not a step", function()
		for _, bad in ipairs({ 0, 105, 1.5, -1, "1", 0 / 0 }) do
			local v, why = L().StepInfo(bad)
			isNil(v)
			eq(why, "BAD_STEP")
		end
		local v, why = L().StepInfo(nil)
		isNil(v)
		eq(why, "BAD_STEP")
	end)
end)

describe("the thresholds", function()
	it("equal the table of §6.3, all 104 values", function()
		for step = 1, 104 do
			eq(L().Threshold(step), tableThreshold(step), "step " .. step)
			eq(L().THRESHOLDS[step], tableThreshold(step), "step " .. step)
		end
		eq(#L().THRESHOLDS, 104)
	end)

	it("follow the formula round10(100 x (1.048^n - 1) / 0.048), the growth proposed in Q31", function()
		eq(L().GROWTH, 1.048)
		eq(L().BASE, 100)
		for n = 0, 103 do
			local raw = 100 * ((1.048 ^ n - 1) / 0.048)
			eq(L().Threshold(n + 1), math.floor(raw / 10 + 0.5) * 10, "n = " .. n)
		end
	end)

	it("keep the first steps quick and the top of Dragonite near the old one", function()
		eq(L().Threshold(2), 100)
		eq(L().Threshold(104), 258510)
		truthy(L().Threshold(104) < L().LEGEND_THRESHOLD)
	end)

	it("grow at every step", function()
		for step = 2, 104 do truthy(L().Threshold(step) > L().Threshold(step - 1), "step " .. step) end
	end)

	it("are x 4 on the Global ladder (§6.4), all 104 values", function()
		eq(L().GLOBAL_FACTOR, 4)
		for step = 1, 104 do eq(L().Threshold(step, true), tableThreshold(step) * 4, "step " .. step) end
	end)

	it("Silver IV is step 33, at 7 260 PP (the variety bonus of §6.4)", function()
		eq(L().SILVER_IV_STEP, 33)
		eq(L().Threshold(33), 7260)
		eq(select(3, L().StepInfo(33)), "SILVER")
		eq(select(2, L().StepInfo(33)), 1, "division IV")
	end)

	it("Threshold refuses a bad step", function()
		local v, why = L().Threshold(0)
		isNil(v)
		eq(why, "BAD_STEP")
		eq(select(2, L().Threshold(105, true)), "BAD_STEP")
	end)
end)

describe("StepOf", function()
	it("gives the highest step reached, on each threshold and just below it", function()
		eq(L().StepOf(0), 1)
		for step = 2, 104 do
			local t = tableThreshold(step)
			eq(L().StepOf(t), step, "on step " .. step)
			eq(L().StepOf(t - 1), step - 1, "below step " .. step)
		end
		eq(L().StepOf(10000000), 104, "above Dragonite I")
	end)

	it("uses the Global thresholds when asked", function()
		eq(L().StepOf(7260 * 4, true), 33)
		eq(L().StepOf(7260 * 4 - 1, true), 32)
		eq(L().StepOf(7260, true), L().StepOf(7260 / 4))
		eq(L().StepOf(258510 * 4, true), 104)
		eq(L().StepOf(258510 * 4 - 1, true), 103)
	end)

	it("refuses what is not a finite number >= 0", function()
		for _, bad in ipairs({ -1, 0 / 0, math.huge, "100", true }) do
			local v, why = L().StepOf(bad)
			isNil(v)
			eq(why, "BAD_PP")
		end
		eq(select(2, L().StepOf(nil)), "BAD_PP")
	end)
end)

describe("the apex ranks", function()
	it("are the 9 of §6.3, from the lowest, without divisions, with 100 seats each", function()
		eq(#L().APEX, 9)
		for i, row in ipairs(APEX) do
			eq(L().APEX[i].id, row[1])
			eq(L().APEX[i].name, row[2])
			eq(L().APEX[i].threshold, row[3])
			isNil(L().APEX[i].divisions)
		end
		eq(L().SEATS, 100)
	end)

	it("grow from one to the next", function()
		for i = 2, 9 do truthy(L().APEX[i].threshold > L().APEX[i - 1].threshold, L().APEX[i].id) end
	end)

	it("Challenger starts at Dragonite I, the single minimum to enter the apex ranks (D-35)", function()
		eq(L().APEX[1].threshold, L().Threshold(104))
	end)

	it("Legend is at 1 000 000 PP, its single point (Q11)", function()
		eq(L().LEGEND_THRESHOLD, 1000000)
		eq(L().APEX[9].threshold, L().LEGEND_THRESHOLD)
	end)

	it("ApexFor lists the ranks whose threshold is reached, from the lowest", function()
		deepEq(L().ApexFor(0), {})
		deepEq(L().ApexFor(258509), {})
		deepEq(L().ApexFor(258510), { "CHALLENGER" })
		deepEq(L().ApexFor(600000), { "CHALLENGER", "MASTER", "GRANDMASTER", "ASCENDANT", "ASPECT", "KEEPER" })
		deepEq(L().ApexFor(1000000), { "CHALLENGER", "MASTER", "GRANDMASTER", "ASCENDANT", "ASPECT", "KEEPER", "TITAN",
			"CELESTIAL", "LEGEND" })
		for i, row in ipairs(APEX) do
			eq(#L().ApexFor(row[3]), i, row[1])
			eq(#L().ApexFor(row[3] - 1), i - 1, row[1])
		end
		eq(select(2, L().ApexFor(-5)), "BAD_PP")
	end)

	it("the Global apex thresholds are x 4: Challenger >= 1 034 040 GP, Legend >= 4 000 000 GP (§6.4)", function()
		deepEq(L().ApexFor(1034039, true), {})
		deepEq(L().ApexFor(1034040, true), { "CHALLENGER" })
		for i, row in ipairs(APEX) do
			eq(#L().ApexFor(row[3] * 4, true), i, row[1])
			eq(#L().ApexFor(row[3] * 4 - 1, true), i - 1, row[1])
		end
		eq(#L().ApexFor(3999999, true), 8)
		eq(#L().ApexFor(4000000, true), 9)
		deepEq(L().ApexFor(1000000, true), {}, "a category Legend total is not a Global Challenger")
	end)
end)
