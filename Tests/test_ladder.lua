-- Data/Ladder.lua (M1.6): categories, the 22 tiers x 4 divisions, the apex ranks and the Global ladder (SPEC-01
-- §9.7.9, SPEC-02 §6.2-§6.4, SPEC-11 Q2 and Q11). New in Azeroth Prestige.
local function L() return NS.Ladder end

-- The table of SPEC-02 §6.3, copied by hand: one row per tier, divisions IV, III, II, I.
local TABLE = {
	{ "WOOD", "Wood", 0, 100, 210, 320 },
	{ "STONE", "Stone", 440, 560, 700, 840 },
	{ "COPPER", "Copper", 990, 1150, 1320, 1500 },
	{ "TIN", "Tin", 1690, 1890, 2100, 2330 },
	{ "BRONZE", "Bronze", 2570, 2820, 3090, 3380 },
	{ "IRON", "Iron", 3680, 4000, 4340, 4700 },
	{ "STEEL", "Steel", 5080, 5490, 5920, 6370 },
	{ "SILVER", "Silver", 6850, 7360, 7910, 8480 },
	{ "GOLD", "Gold", 9090, 9730, 10420, 11140 },
	{ "MITHRIL", "Mithril", 11910, 12730, 13590, 14510 },
	{ "TRUESILVER", "Truesilver", 15480, 16500, 17600, 18750 },
	{ "DARK_IRON", "Dark Iron", 19980, 21270, 22650, 24110 },
	{ "THORIUM", "Thorium", 25660, 27300, 29030, 30880 },
	{ "RUBY", "Ruby", 32830, 34900, 37090, 39420 },
	{ "SAPPHIRE", "Sapphire", 41880, 44500, 47260, 50200 },
	{ "EMERALD", "Emerald", 53310, 56610, 60110, 63810 },
	{ "TOPAZ", "Topaz", 67740, 71910, 76320, 81000 },
	{ "AMETHYST", "Amethyst", 85960, 91220, 96790, 102700 },
	{ "DIAMOND", "Diamond", 108960, 115600, 122640, 130090 },
	{ "ARCANITE", "Arcanite", 138000, 146380, 155260, 164680 },
	{ "ELEMENTIUM", "Elementium", 174660, 185240, 196450, 208340 },
	{ "DRAGONITE", "Dragonite", 220940, 234300, 248460, 263460 },
}

local APEX = {
	{ "MASTER", "Master", 263460 }, { "GRANDMASTER", "Grandmaster", 340000 }, { "CHALLENGER", "Challenger", 410000 },
	{ "TITAN", "Titan", 500000 }, { "KEEPER", "Keeper", 620000 }, { "ASPECT", "Aspect", 780000 },
	{ "LEGEND", "Legend", 1000000 },
}

local function tableThreshold(step)
	local row = TABLE[math.floor((step - 1) / 4) + 1]
	return row[(step - 1) % 4 + 3]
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

describe("the tiers and divisions", function()
	it("are 22 tiers x 4 divisions = 88 steps, with the names of §6.3", function()
		eq(#L().TIERS, 22)
		eq(L().STEPS, 88)
		for i, row in ipairs(TABLE) do
			eq(L().TIERS[i].id, row[1], "tier " .. i)
			eq(L().TIERS[i].name, row[2], "tier " .. i)
		end
	end)

	it("go from IV, the entry, to I, the top (Q2)", function()
		deepEq(L().DIVISIONS, { "IV", "III", "II", "I" })
		eq(L().Threshold(1), 0, "Wood IV is the start")
		eq(L().Threshold(4), 320, "Wood I is the top of Wood")
		eq(L().Threshold(5), 440, "Stone IV follows Wood I")
	end)

	it("StepInfo gives the tier, the division and the tier id of every step", function()
		local a, b, c = L().StepInfo(1)
		deepEq({ a, b, c }, { 1, 1, "WOOD" })
		a, b, c = L().StepInfo(29)
		deepEq({ a, b, c }, { 8, 1, "SILVER" })
		a, b, c = L().StepInfo(88)
		deepEq({ a, b, c }, { 22, 4, "DRAGONITE" })
		for step = 1, 88 do
			local tier, division = L().StepInfo(step)
			eq((tier - 1) * 4 + division, step)
		end
	end)

	it("StepInfo refuses what is not a step", function()
		for _, bad in ipairs({ 0, 89, 1.5, -1, "1", 0 / 0 }) do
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
	it("equal the table of §6.3, all 88 values", function()
		for step = 1, 88 do
			eq(L().Threshold(step), tableThreshold(step), "step " .. step)
			eq(L().THRESHOLDS[step], tableThreshold(step), "step " .. step)
		end
	end)

	it("follow the formula round10(100 x (1.06^n - 1) / 0.06)", function()
		for n = 0, 87 do
			local raw = 100 * ((1.06 ^ n - 1) / 0.06)
			eq(L().Threshold(n + 1), math.floor(raw / 10 + 0.5) * 10, "n = " .. n)
		end
	end)

	it("grow at every step", function()
		for step = 2, 88 do truthy(L().Threshold(step) > L().Threshold(step - 1), "step " .. step) end
	end)

	it("are x 4 on the Global ladder (§6.4)", function()
		eq(L().GLOBAL_FACTOR, 4)
		for step = 1, 88 do eq(L().Threshold(step, true), tableThreshold(step) * 4, "step " .. step) end
	end)

	it("Silver IV is step 29, at 6 850 PP (the variety bonus of §6.4)", function()
		eq(L().SILVER_IV_STEP, 29)
		eq(L().Threshold(29), 6850)
		eq(select(3, L().StepInfo(29)), "SILVER")
	end)

	it("Threshold refuses a bad step", function()
		local v, why = L().Threshold(0)
		isNil(v)
		eq(why, "BAD_STEP")
		eq(select(2, L().Threshold(89, true)), "BAD_STEP")
	end)
end)

describe("StepOf", function()
	it("gives the highest step reached, on each threshold and just below it", function()
		eq(L().StepOf(0), 1)
		for step = 2, 88 do
			local t = tableThreshold(step)
			eq(L().StepOf(t), step, "on step " .. step)
			eq(L().StepOf(t - 1), step - 1, "below step " .. step)
		end
		eq(L().StepOf(10000000), 88, "above Dragonite I")
	end)

	it("uses the Global thresholds when asked", function()
		eq(L().StepOf(6850 * 4, true), 29)
		eq(L().StepOf(6850 * 4 - 1, true), 28)
		eq(L().StepOf(6850, true), L().StepOf(6850 / 4))
		eq(L().StepOf(263460 * 4, true), 88)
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
	it("are the 7 of §6.3, from the lowest, with 100 seats each", function()
		eq(#L().APEX, 7)
		for i, row in ipairs(APEX) do
			eq(L().APEX[i].id, row[1])
			eq(L().APEX[i].name, row[2])
			eq(L().APEX[i].threshold, row[3])
		end
		eq(L().SEATS, 100)
	end)

	it("Master starts at Dragonite I, the single minimum to enter the apex ranks", function()
		eq(L().APEX[1].threshold, L().Threshold(88))
	end)

	it("Legend is at 1 000 000 PP, its single point (Q11)", function()
		eq(L().LEGEND_THRESHOLD, 1000000)
		eq(L().APEX[7].threshold, L().LEGEND_THRESHOLD)
	end)

	it("ApexFor lists the ranks whose threshold is reached, from the lowest", function()
		deepEq(L().ApexFor(0), {})
		deepEq(L().ApexFor(263459), {})
		deepEq(L().ApexFor(263460), { "MASTER" })
		deepEq(L().ApexFor(800000), { "MASTER", "GRANDMASTER", "CHALLENGER", "TITAN", "KEEPER", "ASPECT" })
		deepEq(L().ApexFor(1000000), { "MASTER", "GRANDMASTER", "CHALLENGER", "TITAN", "KEEPER", "ASPECT", "LEGEND" })
		eq(select(2, L().ApexFor(-5)), "BAD_PP")
	end)

	it("the Global apex thresholds are x 4: Master >= 1 053 840 GP, Legend >= 4 000 000 GP (§6.4)", function()
		deepEq(L().ApexFor(1053839, true), {})
		deepEq(L().ApexFor(1053840, true), { "MASTER" })
		eq(#L().ApexFor(3999999, true), 6)
		eq(#L().ApexFor(4000000, true), 7)
		deepEq(L().ApexFor(1000000, true), {}, "a category Legend total is not a Global Master")
	end)
end)
