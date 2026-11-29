-- Data/Ladder.lua (M1.6, M2.11, M2.12): categories, the 26 material ranks x 4 divisions, the five families, the 9 apex ranks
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
	{ "IRON", "Iron", "FORGE", 4340, 4640, 4970, 5310 },
	{ "STEEL", "Steel", "FORGE", 5660, 6040, 6430, 6840 },
	{ "SILVER", "Silver", "NOBLE", 7270, 7730, 8210, 8710 },
	{ "GOLD", "Gold", "NOBLE", 9250, 9810, 10400, 11020 },
	{ "PLATINUM", "Platinum", "NOBLE", 11670, 12360, 13090, 13860 },
	{ "MITHRIL", "Mithril", "NOBLE", 14680, 15540, 16450, 17410 },
	{ "TRUESILVER", "Truesilver", "NOBLE", 18420, 19490, 20630, 21830 },
	{ "DARK_IRON", "Dark Iron", "NOBLE", 23110, 24460, 25890, 27410 },
	{ "THORIUM", "Thorium", "NOBLE", 29020, 30730, 32550, 34470 },
	{ "TOPAZ", "Topaz", "CRYSTAL", 36520, 38700, 41010, 43470 },
	{ "AMETHYST", "Amethyst", "CRYSTAL", 46090, 48880, 51840, 55000 },
	{ "SAPPHIRE", "Sapphire", "CRYSTAL", 58370, 61960, 65790, 69880 },
	{ "EMERALD", "Emerald", "CRYSTAL", 74230, 78890, 83860, 89170 },
	{ "RUBY", "Ruby", "CRYSTAL", 94840, 100910, 107400, 114350 },
	{ "DIAMOND", "Diamond", "CRYSTAL", 121780, 129740, 138270, 147410 },
	{ "OBSIDIAN", "Obsidian", "CRYSTAL", 157200, 167710, 178980, 191070 },
	{ "ARCANITE", "Arcanite", "MYTH", 204050, 218000, 232980, 249090 },
	{ "ORICHALCUM", "Orichalcum", "MYTH", 266400, 285020, 305060, 326630 },
	{ "ELEMENTIUM", "Elementium", "MYTH", 349860, 374880, 401840, 430900 },
	{ "DRAGONITE", "Dragonite", "MYTH", 462240, 496060, 532550, 571940 },
}

-- The 9 apex ranks of §6.3, from the lowest (Q31 rescaled by M2.12; Legend is Q11).
local APEX = {
	{ "CHALLENGER", "Challenger", 571940 }, { "MASTER", "Master", 690000 }, { "GRANDMASTER", "Grandmaster", 800000 },
	{ "ASCENDANT", "Ascendant", 950000 }, { "ASPECT", "Aspect", 1130000 }, { "KEEPER", "Keeper", 1330000 },
	{ "TITAN", "Titan", 1570000 }, { "CELESTIAL", "Celestial", 1860000 }, { "LEGEND", "Legend", 2210000 },
}

-- The Q31 ladder of M2.11: round10(100 x (1.048^n - 1) / 0.048), n = 0..103. M2.12 keeps it up to Bronze I.
local function q31(step)
	local raw = 100 * ((1.048 ^ (step - 1) - 1) / 0.048)
	return math.floor(raw / 10 + 0.5) * 10
end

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

	it("follow the formula of §6.3: the Q31 growth 1.048, rising by 0.0004 per step after Bronze I (M2.12)", function()
		eq(L().GROWTH, 1.048)
		eq(L().GROWTH_STEP, 0.0004)
		eq(L().GROWTH_FROM, 24)
		eq(L().BASE, 100)
		local d, total = 100, 0
		eq(L().Threshold(1), 0)
		for j = 1, 103 do
			if j > 1 then d = d * (1.048 + (j > 24 and 0.0004 * (j - 24) or 0)) end
			total = total + d
			eq(L().Threshold(j + 1), math.floor(total / 10 + 0.5) * 10, "n = " .. j)
		end
	end)

	it("keep the Q31 thresholds from Wood to Bronze, and never ask less than Q31 above", function()
		for step = 1, 24 do eq(L().Threshold(step), q31(step), "step " .. step) end
		eq(L().Threshold(24), 4040, "Bronze I")
		for step = 25, 104 do truthy(L().Threshold(step) >= q31(step), "step " .. step) end
	end)

	it("put Dragonite I within 5% of 570 000 PP, about 2 years at 10 h a week and 550 PP an hour", function()
		eq(L().Threshold(2), 100)
		eq(L().Threshold(104), 571940)
		truthy(math.abs(L().Threshold(104) / 570000 - 1) <= 0.05)
		local weeks = L().Threshold(104) / (550 * 10)
		truthy(weeks > 95 and weeks < 113, "about 104 weeks")
		truthy(L().Threshold(104) < L().LEGEND_THRESHOLD)
	end)

	it("never take a step smaller than the one before", function()
		for step = 3, 104 do
			truthy(L().Threshold(step) - L().Threshold(step - 1) >= L().Threshold(step - 1) - L().Threshold(step - 2),
				"step " .. step)
		end
	end)

	it("grow at every step", function()
		for step = 2, 104 do truthy(L().Threshold(step) > L().Threshold(step - 1), "step " .. step) end
	end)

	it("are x 8 on the Global ladder (§6.4, M2.12), all 104 values", function()
		eq(L().GLOBAL_FACTOR, 8)
		for step = 1, 104 do eq(L().Threshold(step, true), tableThreshold(step) * 8, "step " .. step) end
	end)

	it("Silver IV is step 33, at 7 270 PP (the variety bonus of §6.4)", function()
		eq(L().SILVER_IV_STEP, 33)
		eq(L().Threshold(33), 7270)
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
		eq(L().StepOf(7270 * 8, true), 33)
		eq(L().StepOf(7270 * 8 - 1, true), 32)
		eq(L().StepOf(7270, true), L().StepOf(7270 / 8))
		eq(L().StepOf(571940 * 8, true), 104)
		eq(L().StepOf(571940 * 8 - 1, true), 103)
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

	it("Legend is at 2 210 000 PP, its single point (Q11), the Q31 apex scaled as Dragonite I (M2.12)", function()
		eq(L().LEGEND_THRESHOLD, 2210000)
		local q31Apex = { 258510, 310000, 360000, 430000, 510000, 600000, 710000, 840000, 1000000 }
		local scale = L().Threshold(104) / 258510
		for i = 2, 9 do
			eq(L().APEX[i].threshold, math.floor(q31Apex[i] * scale / 10000 + 0.5) * 10000, L().APEX[i].id)
		end
		eq(L().APEX[9].threshold, L().LEGEND_THRESHOLD)
	end)

	it("ApexFor lists the ranks whose threshold is reached, from the lowest", function()
		deepEq(L().ApexFor(0), {})
		deepEq(L().ApexFor(571939), {})
		deepEq(L().ApexFor(571940), { "CHALLENGER" })
		deepEq(L().ApexFor(1330000), { "CHALLENGER", "MASTER", "GRANDMASTER", "ASCENDANT", "ASPECT", "KEEPER" })
		deepEq(L().ApexFor(2210000), { "CHALLENGER", "MASTER", "GRANDMASTER", "ASCENDANT", "ASPECT", "KEEPER", "TITAN",
			"CELESTIAL", "LEGEND" })
		for i, row in ipairs(APEX) do
			eq(#L().ApexFor(row[3]), i, row[1])
			eq(#L().ApexFor(row[3] - 1), i - 1, row[1])
		end
		eq(select(2, L().ApexFor(-5)), "BAD_PP")
	end)

	it("the Global apex thresholds are x 8: Challenger >= 4 575 520 GP, Legend >= 17 680 000 GP (§6.4)", function()
		deepEq(L().ApexFor(4575519, true), {})
		deepEq(L().ApexFor(4575520, true), { "CHALLENGER" })
		for i, row in ipairs(APEX) do
			eq(#L().ApexFor(row[3] * 8, true), i, row[1])
			eq(#L().ApexFor(row[3] * 8 - 1, true), i - 1, row[1])
		end
		eq(#L().ApexFor(17679999, true), 8)
		eq(#L().ApexFor(17680000, true), 9)
		deepEq(L().ApexFor(2210000, true), {}, "a category Legend total is not a Global Challenger")
	end)
end)
