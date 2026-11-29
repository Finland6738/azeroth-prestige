-- Domain/Scoring.lua (M1.6, M2.11, M2.12): rank from PP, PP to the next division, Global Prestige with the variety bonus, the
-- diminishing returns, the cap, the low-level divisor and the chain of SPEC-02 §8.1 / SPEC-04 §10.7 (SPEC-01 §9.7.10).
-- Acceptance cases A12, A14, A15b, A16 of SPEC-10 §20. New in Azeroth Prestige.
local function S() return NS.Scoring end

-- Rules shaped like those of SPEC-04 §10.7 (the real ones arrive with Data/Ruleset_v1.lua, M1.7).
local BOSS = { cat = "DEL", boost = "encounter", lowLevel = true, points = function(c) return c.l * 1.0 end }
local FIRST_KILL = { cat = "DEL", boost = "encounter", lowLevel = true, once = true,
	points = function(c) return c.l * 3 end }
local QUEST = { cat = "ADV", boost = "quest", lowLevel = true,
	points = function(c) return math.max(10, c.l * 1.5) end }
local DUEL = { cat = "VAN", boost = "instant", family = "DUEL", window = "day", perKey = 3,
	points = function() return 15 end }
local CRAFT = { cat = "ART", boost = "instant", family = "CRAFT", window = "day", cap = 100,
	points = function() return 2 end }

local function points(rule, ctx, s) return S().EventPoints(rule, nil, ctx, s) end

describe("Rank", function()
	it("gives step, tier, division, thresholds and the PP to the next division", function()
		deepEq(S().Rank(0), { step = 1, tier = "WOOD", tierIndex = 1, family = "FORGE", division = "IV",
			divisionIndex = 1, threshold = 0, nextThreshold = 100, toNext = 100 })
		deepEq(S().Rank(7300), { step = 33, tier = "SILVER", tierIndex = 9, family = "NOBLE", division = "IV",
			divisionIndex = 1, threshold = 7270, nextThreshold = 7730, toNext = 430 })
		local r = S().Rank(310)
		eq(r.tier, "WOOD")
		eq(r.division, "I")
		eq(r.toNext, 120, "from Wood I to Bone IV")
		eq(S().Rank(430).tier, "BONE")
		eq(NS.modules.Scoring, S())
	end)

	it("gives the family of every material rank", function()
		eq(S().Rank(6840).family, "FORGE", "Steel I")
		eq(S().Rank(34470).family, "NOBLE", "Thorium I")
		eq(S().Rank(36520).family, "CRYSTAL", "Topaz IV")
		eq(S().Rank(204050).family, "MYTH", "Arcanite IV")
	end)

	it("has no next threshold at Dragonite I, and the apex ranks are not steps", function()
		local r = S().Rank(571940)
		eq(r.step, 104)
		eq(r.tier, "DRAGONITE")
		eq(r.division, "I")
		isNil(r.nextThreshold)
		eq(r.toNext, 0)
		eq(S().Rank(571939).step, 103)
		eq(S().Rank(5000000).step, 104)
		eq(S().Rank(5000000).tier, "DRAGONITE")
	end)

	it("reads the Global ladder (x 8, M2.12) when asked", function()
		local r = S().Rank(7270 * 8, true)
		eq(r.step, 33)
		eq(r.threshold, 58160)
		eq(r.nextThreshold, 7730 * 8)
		eq(r.toNext, (7730 - 7270) * 8)
		eq(S().Rank(571940 * 8, true).step, 104)
		eq(S().Rank(571940 * 8 - 1, true).step, 103)
		eq(S().Rank(4040 * 8, true).step, 24, "Bronze I of the Global ladder")
		eq(S().Rank(4040 * 8 - 1, true).step, 23)
	end)

	it("refuses a bad total", function()
		local r, why = S().Rank(-1)
		isNil(r)
		eq(why, "BAD_PP")
		eq(select(2, S().Rank("10")), "BAD_PP")
	end)
end)

describe("GlobalPrestige (§6.4)", function()
	it("is the plain sum without categories at Silver IV", function()
		local gp, n = S().GlobalPrestige({ VAN = 1200, DEL = 5400, PAT = 300, ADV = 2200, DIP = 0, ART = 800,
			MER = 0, STE = 150 })
		eq(gp, 10050)
		eq(n, 0)
	end)

	it("A14: 5 categories at Silver IV or above give the sum x 1.25", function()
		local pts = { VAN = 7270, DEL = 10000, PAT = 7400, ADV = 20000, DIP = 7270, ART = 7269, MER = 0, STE = 100 }
		local sum = 7270 + 10000 + 7400 + 20000 + 7270 + 7269 + 0 + 100
		local gp, n = S().GlobalPrestige(pts)
		eq(n, 5)
		eq(gp, math.floor(sum * 1.25))
	end)

	it("counts a category at Silver IV from 7 270 PP, the threshold of step 33 (M2.12)", function()
		eq(select(2, S().GlobalPrestige({ VAN = 7270 })), 1)
		eq(select(2, S().GlobalPrestige({ VAN = 7269 })), 0)
		eq(select(2, S().GlobalPrestige({ VAN = 7260 })), 0, "the Silver IV of Q31 (M2.11) is Steel I now")
		eq(select(2, S().GlobalPrestige({ VAN = 6850 })), 0, "the old Silver IV of v0.1.0 is Steel I now")
		eq(S().GlobalPrestige({ VAN = 6850 }), 6850)
	end)

	it("adds 5% per category at Silver IV, up to +40% with all 8", function()
		for k = 0, 8 do
			local pts = {}
			for i, cat in ipairs(NS.Ladder.CATEGORIES) do pts[cat] = i <= k and 10000 or 100 end
			local sum = k * 10000 + (8 - k) * 100
			local gp, n = S().GlobalPrestige(pts)
			eq(n, k)
			eq(gp, math.floor(sum * (20 + k) / 20), k .. " categories")
		end
		eq(S().GlobalPrestige({ 10000, 10000, 10000, 10000, 10000, 10000, 10000, 10000 }), 112000)
	end)

	it("never loses a point to the rounding of 0.05", function()
		-- 7 280 x 3 = 21 840 with n = 3: 21 840 x 1.15 in floating point is 25 115.999...
		local pts = { VAN = 7280, DEL = 7280, PAT = 7280 }
		local gp, n = S().GlobalPrestige(pts)
		eq(n, 3)
		eq(gp, 25116)
		eq(S().GlobalPrestige({ VAN = 7300, DEL = 7400, PAT = 7350 }), math.floor(22050 * 23 / 20))
	end)

	it("reads the list of a profile in the order of Ladder.CATEGORIES", function()
		local gp, n = S().GlobalPrestige({ 1200, 5400, 300, 2200, 0, 800, 0, 150 })
		eq(gp, 10050)
		eq(n, 0)
	end)

	it("counts a missing, broken or negative category as 0", function()
		local gp, n = S().GlobalPrestige({ VAN = -50, DEL = "x", PAT = 0 / 0, ADV = 100.9 })
		eq(gp, 100)
		eq(n, 0)
		gp, n = S().GlobalPrestige(nil)
		eq(gp, 0)
		eq(n, 0)
	end)

	it("only grows when a category grows (the bonus uses the current PP)", function()
		local pts = { VAN = 7269, DEL = 9000 }
		local before = S().GlobalPrestige(pts)
		pts.VAN = 7270
		truthy(S().GlobalPrestige(pts) > before)
	end)
end)

describe("LowLevelDivisor (§8.7)", function()
	it("divides by the difference when it is 10 or more", function()
		eq(S().LowLevelDivisor(60, 45), 15)
		eq(S().LowLevelDivisor(60, 50), 10)
		eq(S().LowLevelDivisor(60, 51), 1)
		eq(S().LowLevelDivisor(60, 58), 1)
		eq(S().LowLevelDivisor(40, 60), 1, "content above the player")
	end)

	it("A16: a difference of 9 gives full points", function()
		eq(S().LowLevelDivisor(39, 30), 1)
		eq(points(BOSS, { pl = 39, l = 30 }), 30)
		eq(points(QUEST, { pl = 39, l = 30 }), 45)
	end)

	it("takes the gap of the ruleset, and 1 when a level is missing", function()
		eq(S().LowLevelDivisor(60, 45, 20), 1)
		eq(S().LowLevelDivisor(60, 40, 20), 20)
		eq(S().LowLevelDivisor(60, 45, 0), 15, "a bad gap falls back to 10")
		eq(S().LowLevelDivisor(nil, 45), 1)
		eq(S().LowLevelDivisor(60, nil), 1)
		eq(S().LOW_LEVEL_GAP, 10)
	end)
end)

describe("the examples of §8.7", function()
	it("level 60 kills a level 58 boss: full points (A15b)", function()
		eq(points(BOSS, { pl = 60, l = 58 }), 58)
	end)

	it("level 60 kills a level 45 boss: 45 / 15 = 3", function()
		eq(points(BOSS, { pl = 60, l = 45 }), 3)
	end)

	it("level 60 turns in a level 30 quest: max(10, 45) / 30, rounded down to 1", function()
		eq(points(QUEST, { pl = 60, l = 30 }), 1)
	end)

	it("level 60 first kills a level 40 boss: 40 x 3 / 20 = 6", function()
		eq(points(FIRST_KILL, { pl = 60, l = 40 }), 6)
	end)

	it("only applies to the rules marked lowLevel, and can give 0", function()
		local flat = { cat = "DEL", boost = "run", points = function(c) return c.l * 2 end }
		eq(points(flat, { pl = 60, l = 20 }), 40)
		eq(points({ cat = "DEL", boost = "encounter", lowLevel = true, points = function() return 5 end },
			{ pl = 60, l = 30 }), 0)
	end)
end)

describe("DR (§8.2)", function()
	it("is 100%, 75%, 50%, 25%, then 10% from the 5th occurrence on", function()
		eq(S().DR(1), 1)
		eq(S().DR(2), 0.75)
		eq(S().DR(3), 0.5)
		eq(S().DR(4), 0.25)
		eq(S().DR(5), 0.10)
		eq(S().DR(50), 0.10)
		deepEq(S().DR_STEPS, { 1, 0.75, 0.5, 0.25, 0.10 })
	end)

	it("takes the steps of the ruleset, and counts a bad occurrence as the first", function()
		eq(S().DR(2, { 1, 0.5 }), 0.5)
		eq(S().DR(9, { 1, 0.5 }), 0.5)
		eq(S().DR(0), 1)
		eq(S().DR(nil), 1)
		eq(S().DR(2, {}), 0.75, "an empty list falls back to the defaults")
	end)
end)

describe("CapRemaining", function()
	it("is the cap minus what was counted, never below 0", function()
		eq(S().CapRemaining(100, 0), 100)
		eq(S().CapRemaining(100, 60), 40)
		eq(S().CapRemaining(100, 100), 0)
		eq(S().CapRemaining(100, 150), 0)
		eq(S().CapRemaining(100, nil), 100)
		eq(S().CapRemaining(nil, 500), math.huge, "no cap")
	end)
end)

describe("EventPoints (the chain of §8.1)", function()
	it("A12: 10 full clears of the same dungeon give full points every time", function()
		-- Dungeon of level 55 with 5 boss: 275 (boss) + 110 (clear) + 165 (full clear) = 550 PP (§6.3).
		local CLEAR = { cat = "DEL", boost = "run", lowLevel = true, points = function(c) return c.l * 2 end }
		local FULL = { cat = "DEL", boost = "run", lowLevel = true, points = function(c) return c.l * 3 end }
		local ctx = { pl = 55, l = 55 }
		for run = 1, 10 do
			local total = 0
			for _ = 1, 5 do total = total + points(BOSS, ctx, { occurrence = run }) end
			total = total + points(CLEAR, ctx, { occurrence = run }) + points(FULL, ctx, { occurrence = run })
			eq(total, 550, "run " .. run)
		end
	end)

	it("an unknown or switched-off rule gives 0 with its reason", function()
		local pp, why = S().EventPoints(nil, 10, {})
		eq(pp, 0)
		eq(why, "UNKNOWN_RULE")
		pp, why = points({ cat = "VAN", boost = "instant", status = "off", points = function() return 9 end }, {})
		eq(pp, 0)
		eq(why, "OFF")
	end)

	it("bad raw points give 0, BAD_POINTS and a warning", function()
		for _, raw in ipairs({ -1, 0 / 0, math.huge, "5", true }) do
			local pp, why = S().EventPoints(BOSS, raw, { pl = 60, l = 60 })
			eq(pp, 0)
			eq(why, "BAD_POINTS")
		end
		local pp, why = points({ cat = "DEL", boost = "run", points = function() error("boom") end }, {})
		eq(pp, 0)
		eq(why, "BAD_POINTS")
		local warned = false
		for _, line in ipairs(NS.Log.Lines()) do
			if tostring(line):find("bad points", 1, true) then warned = true end
		end
		truthy(warned, "a warning in the log")
	end)

	it("takes the raw points as given, or from the rule's function", function()
		eq(S().EventPoints(BOSS, 40, { pl = 60, l = 60 }), 40)
		eq(S().EventPoints(BOSS, function(c) return c.l + 1 end, { pl = 60, l = 60 }), 61)
		eq(points(BOSS, { pl = 60, l = 60 }), 60)
	end)

	it("a reason decided when the event was added gives 0 with that reason", function()
		local pp, why = points(BOSS, { pl = 60, l = 60 }, { voidWhy = "BOOST:G" })
		eq(pp, 0)
		eq(why, "BOOST:G")
		pp, why = points(DUEL, {}, { voidWhy = "ALT" })
		eq(pp, 0)
		eq(why, "ALT")
	end)

	it("applies the DR to the limited families only", function()
		local got = {}
		for occ = 1, 3 do got[occ] = { points(DUEL, {}, { occurrence = occ }) } end
		deepEq(got, { { 15 }, { 11 }, { 7 } }, "15, 15 x 0.75 = 11.25, 15 x 0.5 = 7.5, rounded down")
		eq(points(BOSS, { pl = 60, l = 60 }, { occurrence = 7 }), 60, "boss kills are never reduced")
	end)

	it("stops at perKey and at maxCount with LIMIT", function()
		local pp, why = points(DUEL, {}, { occurrence = 4 })
		eq(pp, 0)
		eq(why, "LIMIT")
		local NEW = { cat = "VAN", boost = "instant", family = "DUEL", window = "day", maxCount = 10,
			points = function() return 20 end }
		eq(points(NEW, {}, { occurrence = 1, counted = 9 }), 20)
		pp, why = points(NEW, {}, { occurrence = 1, counted = 10 })
		eq(pp, 0)
		eq(why, "LIMIT")
		local _, many = points({ cat = "ART", boost = "instant", family = "CRAFT", window = "day",
			points = function() return 2 end }, {}, { occurrence = 40 })
		isNil(many, "without perKey a long series keeps the 10% floor")
	end)

	it("cuts at the cap of the window, and gives CAP once it is used", function()
		eq(points(CRAFT, {}, { occurrence = 1, capUsed = 0 }), 2)
		local BIG = { cat = "MER", boost = "instant", family = "TRADE", window = "day", cap = 100,
			points = function() return 30 end }
		eq(points(BIG, {}, { occurrence = 1, capUsed = 80 }), 20)
		local pp, why = points(BIG, {}, { occurrence = 1, capUsed = 100 })
		eq(pp, 0)
		eq(why, "CAP")
	end)

	it("uses the ruleset's DR and gap when given", function()
		eq(points(DUEL, {}, { occurrence = 2, dr = { 1, 0.5 } }), 7)
		eq(points(BOSS, { pl = 60, l = 45 }, { gap = 20 }), 45)
	end)

	it("always gives a whole number >= 0, and the same result for the same input", function()
		for l = 1, 60 do
			for pl = l, 60 do
				local a, why = points(QUEST, { pl = pl, l = l })
				isNil(why)
				eq(a, math.floor(a))
				truthy(a >= 0)
				eq(points(QUEST, { pl = pl, l = l }), a)
			end
		end
	end)
end)
