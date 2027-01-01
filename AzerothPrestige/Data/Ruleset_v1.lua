-- Ruleset v1: every rule of the activity catalog (SPEC-03 §7) with its points, one-time flag, family, window and
-- caps (SPEC-02 §8.1-§8.2, §8.7, SPEC-04 §10.7, ADR 0003). Lua 5.1. Pure data: no game API, no _G.
-- New in Azeroth Prestige.
--
-- A version that shipped in a release never changes again: a new value, or a fixed mistake, is a new version
-- (Data/Ruleset_v2.lua, usually `{ rv = 2, base = 1, changes = { ... } }`, see Domain/Ruleset.lua), and it only counts
-- for the events recorded after it. Every event keeps the `rv` it was earned under, so these values stay its value.
--
-- The values are the initial calibration of SPEC-03 (🟡, Q16): they are tuned in the beta with a new ruleset, never
-- taking points away. The switches of Core/Features.lua turn the trackers on and off, not the rules: a rule is here
-- whether or not its tracker is on, so a recompute never depends on the build.
--
-- Context fields read by the points functions (SPEC-04 §10.4): l = content level L, g = the instance's size,
-- r = 1 in a raid instance, n = how many (killing blows, honourable kills, members helped, participants),
-- v = the value of a curated secret or storyline (from the data tables of M2), lp = Legacy points,
-- s = the reputation standing reached (5 Friendly .. 8 Exalted), sec = 1 for a secondary profession,
-- rs = the recipe's required skill, gd = the sale price in gold. A missing or bad field counts as 0.
local _, ns = ...
ns.Rulesets = ns.Rulesets or {}

local type = type
local mathMax, mathMin, mathLog10 = math.max, math.min, math.log10

-- A context field as a number >= 0: anything else (missing, negative, NaN, infinite, not a number) is 0.
local function num(v)
	if type(v) ~= "number" or v ~= v or v < 0 or v == math.huge then return 0 end
	return v
end

-- A value kept inside [low, high]; 0 when the field is missing (no value, no points).
local function within(v, low, high)
	v = num(v)
	if v == 0 then return 0 end
	return mathMin(high, mathMax(low, v))
end

-- DEL_BOSS_RAID: the factor of the raid size (10-man 2.0, 20-man 2.5, 40-man 3.0). `g` is the instance's size;
-- a size between two classes takes the lower one, a size below 10 the 10-man factor.
local function raidFactor(g)
	g = num(g)
	if g >= 40 then return 3.0 end
	if g >= 20 then return 2.5 end
	return 2.0
end

-- DEL_PROGRESS: the first full clear of a raid, by its size (2 000 / 3 000 / 5 000 for 10 / 20 / 40).
local function progressPoints(g)
	g = num(g)
	if g >= 40 then return 5000 end
	if g >= 20 then return 3000 end
	return 2000
end

-- ADV_QUEST: max(10, L x 1.5).
local function questPoints(c) return mathMax(10, num(c.l) * 1.5) end

-- ART_RECIPE: 10 + reqSkill / 10.
local function recipePoints(c) return 10 + num(c.rs) / 10 end

-- ADV_REP_STANDING: the standing reached (the client's standing ids 5 .. 8).
local STANDING = { [5] = 100, [6] = 250, [7] = 600, [8] = 1500 }

-- A rule worth a fixed number of points.
local function fixed(pp) return function() return pp end end

local R = {}
ns.Rulesets[1] = {
	rv = 1,
	format = 1,                                  -- version of the format of SPEC-04 §10.7
	constants = {
		DR = { 1, 0.75, 0.5, 0.25, 0.10 },         -- §8.2: 1st, 2nd, 3rd, 4th, from the 5th on
		LOW_LEVEL_GAP = 10,                        -- §8.7
		APEX_MIN_VR = 0.6,                         -- §11.4, Q10: every apex needs vr >= 0.6 in the category
	},
	rules = R,
}

-- §7.1 Vanguard. Battlegrounds, killing blows and honourable kills repeat without limits (§8.2); duels are a
-- limited family. The eligibility (70% of the match, the opponent's level) is the tracker's (M5).
R.VAN_BG_WIN = { cat = "VAN", boost = "instant", points = fixed(120), sample = {} }
R.VAN_BG_LOSS = { cat = "VAN", boost = "instant", points = fixed(40), sample = {} }
R.VAN_BG_FIRST = { cat = "VAN", boost = "instant", once = true, points = fixed(200), sample = {} }
R.VAN_KB = { cat = "VAN", boost = "instant",
	points = function(c) return 8 * num(c.n) end, sample = { n = 4 } }
R.VAN_HK = { cat = "VAN", boost = "instant", backfill = true,
	points = function(c) return 3 * num(c.n) end, sample = { n = 5 } }
R.VAN_WPVP_HK = { cat = "VAN", boost = "instant",
	points = function(c) return 2 * num(c.n) end, sample = { n = 2 } }
R.VAN_DUEL_WIN = { cat = "VAN", boost = "instant", counterpart = true,
	family = "DUEL", window = "day", perKey = 3, points = fixed(15), sample = {} }
R.VAN_DUEL_LOSS = { cat = "VAN", boost = "instant", counterpart = true,
	family = "DUEL", window = "day", perKey = 3, points = fixed(5), sample = {} }
R.VAN_DUEL_NEWOPP = { cat = "VAN", boost = "instant", counterpart = true, once = true,
	family = "DUEL", window = "day", maxCount = 10, points = fixed(10), sample = {} }
-- Q17: off until M0 finds the warfare content of Forever; its 50-150 points are defined in M5.1 (a new ruleset).
R.VAN_MIL_OBJ = { cat = "VAN", boost = "instant", status = "off", points = fixed(0), sample = {} }

-- §7.2 Delver. Only boss encounters and the completion of the instance give points, never trash (Q9). Every rule
-- based on L takes the low-level divisor (§8.7). `witness`: the others of the group can confirm the event (SPEC-05 §11.3);
-- it was added in M4.6 and changes no points, so v1 stays v1.
R.DEL_BOSS = { cat = "DEL", witness = true, boost = "encounter", lowLevel = true,
	points = function(c) return num(c.l) * 1.0 end, sample = { l = 55, d = 1, g = 5 } }
R.DEL_BOSS_RAID = { cat = "DEL", witness = true, boost = "encounter", lowLevel = true,
	points = function(c) return num(c.l) * raidFactor(c.g) end, sample = { l = 60, g = 40, r = 1 } }
R.DEL_FIRST_KILL = { cat = "DEL", witness = true, boost = "encounter", lowLevel = true, once = true,
	points = function(c) return num(c.l) * (c.r == 1 and 10 or 3) end, sample = { l = 55, g = 5 } }
R.DEL_CLEAR = { cat = "DEL", witness = true, boost = "run", lowLevel = true,
	points = function(c) return num(c.l) * 2 end, sample = { l = 55, g = 5 } }
R.DEL_FULL_CLEAR = { cat = "DEL", witness = true, boost = "run", lowLevel = true,
	points = function(c) return num(c.l) * 3 end, sample = { l = 55, g = 5 } }
R.DEL_FIRST_FULL_CLEAR = { cat = "DEL", witness = true, boost = "run", lowLevel = true, once = true,
	points = function(c) return num(c.l) * 6 end, sample = { l = 55, g = 5 } }
R.DEL_PROGRESS = { cat = "DEL", witness = true, boost = "run", once = true,
	points = function(c) return progressPoints(c.g) end, sample = { l = 60, g = 40, r = 1 } }
R.DEL_WIPE_LEARN = { cat = "DEL", witness = true, boost = "encounter", lowLevel = true, once = true,   -- 🟡 Q16
	points = function(c) return num(c.l) * 1 end, sample = { l = 55, g = 5 } }

-- §7.3 Pathfinder: everything is one-time, so running back and forth over a border gives nothing.
R.PAT_AREA = { cat = "PAT", boost = "instant", once = true, backfill = true, points = fixed(25), sample = {} }
R.PAT_ZONE_FULL = { cat = "PAT", boost = "instant", once = true, backfill = true, points = fixed(300), sample = {} }
R.PAT_FLIGHT = { cat = "PAT", boost = "instant", once = true, backfill = true, points = fixed(60), sample = {} }
R.PAT_SECRET = { cat = "PAT", boost = "instant", once = true,                    -- the value is in Data/Secrets.lua
	points = function(c) return within(c.v, 100, 500) end, sample = { v = 250 } }
R.PAT_LEGACY = { cat = "PAT", boost = "instant", once = true, backfill = true,   -- 🔍 the Legacy API (V7)
	points = function(c) return num(c.lp) * 20 end, sample = { lp = 10 } }
R.PAT_CONTINENT = { cat = "PAT", boost = "instant", once = true, backfill = true, points = fixed(2000), sample = {} }

-- §7.4 Adventurer. ADV_QUEST is one-time per questID; a daily or repeatable quest names its turn-in in the subject
-- (SPEC-03 §7.4), so it repeats without limits. An elite quest is recorded as ADV_QUEST_ELITE instead of ADV_QUEST.
R.ADV_QUEST = { cat = "ADV", boost = "quest", lowLevel = true, once = true, backfill = true,
	points = questPoints, sample = { l = 30 } }
R.ADV_QUEST_ELITE = { cat = "ADV", boost = "quest", lowLevel = true, once = true, backfill = true,
	points = function(c) return questPoints(c) * 2 end, sample = { l = 30 } }
R.ADV_STORY = { cat = "ADV", boost = "quest", once = true, backfill = true,     -- the value is in the chain's data
	points = function(c) return within(c.v, 500, 2000) end, sample = { v = 1000 } }
R.ADV_REP_STANDING = { cat = "ADV", boost = "rep", once = true, backfill = true,
	points = function(c) return STANDING[c.s] or 0 end, sample = { s = 6 } }
R.ADV_LEGACY = { cat = "ADV", boost = "instant", once = true, backfill = true,  -- 🔍 the Legacy API (V7)
	points = function(c) return num(c.lp) * 20 end, sample = { lp = 10 } }

-- §7.5 Diplomat: the individual relation (Q20). Mentorship and Commendations are a limited family; the extra rules
-- of the Commendations received (§7.5) are kept in `commend` and applied by the Diplomat tracker (M5).
local COMMEND = { weekFull = 10, weekRate = 0.25, donorFull = 5, donorRate = 0.10 }
R.DIP_HELP_LOW = { cat = "DIP", boost = "instant",                                -- the tracker leaves out the alts
	points = function(c) return 30 * num(c.n) end, sample = { n = 2 } }
R.DIP_MENTOR = { cat = "DIP", boost = "instant", counterpart = true,
	family = "COMMEND", window = "week", perKey = 1, points = fixed(150), sample = {} }
R.DIP_COMMEND = { cat = "DIP", boost = "instant", counterpart = true,
	family = "COMMEND", window = "week", perKey = 1, commend = COMMEND, points = fixed(50), sample = {} }
R.DIP_EVENT_ATTEND = { cat = "DIP", boost = "instant", counterpart = true, points = fixed(80), sample = {} }
R.DIP_RP_EVENT = { cat = "DIP", boost = "instant", counterpart = true, points = fixed(40), sample = {} }
R.DIP_GUILD_WELCOME = { cat = "DIP", boost = "instant", counterpart = true, once = true,   -- 🟡 Q16
	points = fixed(40), sample = {} }

-- §7.6 Artisan. Skill points and recipes are one-time; repeated crafts are a limited family. A rare recipe is
-- recorded as ART_RECIPE_RARE instead of ART_RECIPE.
R.ART_SKILL = { cat = "ART", boost = "instant", once = true, backfill = true,
	points = function(c) return c.sec == 1 and 3 or 5 end, sample = {} }
R.ART_SKILL_MAX = { cat = "ART", boost = "instant", once = true, backfill = true, points = fixed(1500), sample = {} }
R.ART_RECIPE = { cat = "ART", boost = "instant", once = true, backfill = true,
	points = recipePoints, sample = { rs = 175 } }
R.ART_RECIPE_RARE = { cat = "ART", boost = "instant", once = true, backfill = true,
	points = function(c) return recipePoints(c) * 5 end, sample = { rs = 275 } }
R.ART_FIRST_CRAFT = { cat = "ART", boost = "instant", once = true, points = fixed(20), sample = {} }
R.ART_CRAFT = { cat = "ART", boost = "instant",
	family = "CRAFT", window = "day", cap = 100, points = fixed(2), sample = {} }
R.ART_CRAFT_FOR_OTHER = { cat = "ART", boost = "instant", counterpart = true,
	family = "CRAFT", window = "day", perKey = 1, cap = 250, points = fixed(25), sample = {} }

-- §7.7 Merchant: variety, distinct counterparts and continuity, never the volume of gold. Trade with an alt gives
-- nothing (§8.5). MER_STREAK is one-time per week: its subject is the week (Q23).
R.MER_AH_SALE = { cat = "MER", boost = "instant", counterpart = true,
	family = "TRADE", window = "day", cap = 300,
	points = function(c) return 5 + 10 * mathLog10(1 + num(c.gd)) end, sample = { gd = 99 } }
R.MER_AH_BUYER = { cat = "MER", boost = "instant", counterpart = true,
	family = "TRADE", window = "week", perKey = 1, cap = 200, points = fixed(10), sample = {} }
R.MER_TRADE = { cat = "MER", boost = "instant", counterpart = true,
	family = "TRADE", window = "day", perKey = 2, cap = 150, points = fixed(15), sample = {} }
R.MER_ITEM_VARIETY = { cat = "MER", boost = "instant", counterpart = true, once = true, points = fixed(8), sample = {} }
R.MER_STREAK = { cat = "MER", boost = "instant", once = true, points = fixed(200), sample = {} }
R.MER_CONTRACT = { cat = "MER", boost = "instant", counterpart = true,               -- the contracts arrive in M7
	family = "TRADE", window = "day", maxCount = 3, points = fixed(100), sample = {} }

-- §7.8 Steward: the collective organization (Q20). STE_GUILD_ROLE is one-time per week and STE_EVENT_SERIES per block
-- of 4 weeks: their subject is the week or the block (Q23).
R.STE_EVENT_HOST = { cat = "STE", boost = "instant",                             -- the tracker leaves out the alts
	points = function(c)
		local n = num(c.n)
		if n < 5 then return 0 end                                -- at least 5 distinct participants with check-in
		return 20 * mathMin(n, 25)
	end, sample = { n = 8 } }
R.STE_EVENT_SERIES = { cat = "STE", boost = "instant", once = true, points = fixed(1000), sample = {} }
R.STE_RECRUIT = { cat = "STE", boost = "instant", counterpart = true, points = fixed(150), sample = {} }
R.STE_GUILD_ROLE = { cat = "STE", boost = "instant", once = true, points = fixed(100), sample = {} }
R.STE_COMMEND = { cat = "STE", boost = "instant", counterpart = true,
	family = "COMMEND", window = "week", perKey = 1, commend = COMMEND, points = fixed(50), sample = {} }
R.STE_GROUP_LEAD = { cat = "STE", boost = "instant", points = fixed(30), sample = {} }
