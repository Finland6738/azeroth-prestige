-- Domain/Ruleset.lua and Data/Ruleset_v1.lua (M1.7): every rule of the catalog of SPEC-03 §7 with its values, the
-- families of SPEC-02 §8.2, the lookup by rv and the versioning of ADR 0003 (SPEC-01 §9.7.11, SPEC-04 §10.7).
-- New in Azeroth Prestige.
local function RS() return NS.Ruleset end

-- The rule ids of SPEC-03 §7.1-§7.8: the first cell of every table row that is a ruleId in backticks.
local function catalogIds()
	local ids, seen = {}, {}
	local text = T.doc("specs/SPEC-03-activity-catalog.md")
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local id = line:match("^|%s*`(%u+_[%u%d_]+)`%s*|")
		if id and not seen[id] then
			seen[id] = true
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	return ids
end

-- The same list written out, so that a rule dropped from SPEC-03 by mistake fails here too.
local CATALOG = {
	"VAN_BG_WIN", "VAN_BG_LOSS", "VAN_BG_FIRST", "VAN_KB", "VAN_HK", "VAN_WPVP_HK", "VAN_DUEL_WIN", "VAN_DUEL_LOSS",
	"VAN_DUEL_NEWOPP", "VAN_MIL_OBJ",
	"DEL_BOSS", "DEL_BOSS_RAID", "DEL_FIRST_KILL", "DEL_CLEAR", "DEL_FULL_CLEAR", "DEL_FIRST_FULL_CLEAR",
	"DEL_PROGRESS", "DEL_WIPE_LEARN",
	"PAT_AREA", "PAT_ZONE_FULL", "PAT_FLIGHT", "PAT_SECRET", "PAT_LEGACY", "PAT_CONTINENT",
	"ADV_QUEST", "ADV_QUEST_ELITE", "ADV_STORY", "ADV_REP_STANDING", "ADV_LEGACY",
	"DIP_HELP_LOW", "DIP_MENTOR", "DIP_COMMEND", "DIP_EVENT_ATTEND", "DIP_RP_EVENT", "DIP_GUILD_WELCOME",
	"ART_SKILL", "ART_SKILL_MAX", "ART_RECIPE", "ART_RECIPE_RARE", "ART_FIRST_CRAFT", "ART_CRAFT",
	"ART_CRAFT_FOR_OTHER",
	"MER_AH_SALE", "MER_AH_BUYER", "MER_TRADE", "MER_ITEM_VARIETY", "MER_STREAK", "MER_CONTRACT",
	"STE_EVENT_HOST", "STE_EVENT_SERIES", "STE_RECRUIT", "STE_GUILD_ROLE", "STE_COMMEND", "STE_GROUP_LEAD",
}

-- The raw points of SPEC-03 for a context: { ruleId, context, points }. Every rule is here at least once.
local VALUES = {
	{ "VAN_BG_WIN", {}, 120 }, { "VAN_BG_LOSS", {}, 40 }, { "VAN_BG_FIRST", {}, 200 },
	{ "VAN_KB", { n = 4 }, 32 }, { "VAN_KB", {}, 0 }, { "VAN_HK", { n = 5 }, 15 }, { "VAN_WPVP_HK", { n = 2 }, 4 },
	{ "VAN_DUEL_WIN", {}, 15 }, { "VAN_DUEL_LOSS", {}, 5 }, { "VAN_DUEL_NEWOPP", {}, 10 },
	{ "DEL_BOSS", { l = 55 }, 55 },
	{ "DEL_BOSS_RAID", { l = 60, g = 10, r = 1 }, 120 }, { "DEL_BOSS_RAID", { l = 60, g = 20, r = 1 }, 150 },
	{ "DEL_BOSS_RAID", { l = 60, g = 40, r = 1 }, 180 }, { "DEL_BOSS_RAID", { l = 60, g = 25, r = 1 }, 150 },
	{ "DEL_FIRST_KILL", { l = 55, g = 5 }, 165 }, { "DEL_FIRST_KILL", { l = 60, g = 40, r = 1 }, 600 },
	{ "DEL_CLEAR", { l = 55 }, 110 }, { "DEL_FULL_CLEAR", { l = 55 }, 165 }, { "DEL_FIRST_FULL_CLEAR", { l = 55 }, 330 },
	{ "DEL_PROGRESS", { g = 10 }, 2000 }, { "DEL_PROGRESS", { g = 20 }, 3000 }, { "DEL_PROGRESS", { g = 40 }, 5000 },
	{ "DEL_WIPE_LEARN", { l = 55 }, 55 },
	{ "PAT_AREA", {}, 25 }, { "PAT_ZONE_FULL", {}, 300 }, { "PAT_FLIGHT", {}, 60 },
	{ "PAT_SECRET", { v = 250 }, 250 }, { "PAT_SECRET", { v = 50 }, 100 }, { "PAT_SECRET", { v = 900 }, 500 },
	{ "PAT_SECRET", {}, 0 }, { "PAT_LEGACY", { lp = 10 }, 200 }, { "PAT_CONTINENT", {}, 2000 },
	{ "ADV_QUEST", { l = 30 }, 45 }, { "ADV_QUEST", { l = 4 }, 10 }, { "ADV_QUEST_ELITE", { l = 30 }, 90 },
	{ "ADV_STORY", { v = 1000 }, 1000 }, { "ADV_STORY", { v = 100 }, 500 }, { "ADV_STORY", { v = 5000 }, 2000 },
	{ "ADV_REP_STANDING", { s = 5 }, 100 }, { "ADV_REP_STANDING", { s = 6 }, 250 },
	{ "ADV_REP_STANDING", { s = 7 }, 600 }, { "ADV_REP_STANDING", { s = 8 }, 1500 },
	{ "ADV_REP_STANDING", { s = 4 }, 0 }, { "ADV_LEGACY", { lp = 3 }, 60 },
	{ "DIP_HELP_LOW", { n = 2 }, 60 }, { "DIP_MENTOR", {}, 150 }, { "DIP_COMMEND", {}, 50 },
	{ "DIP_EVENT_ATTEND", {}, 80 }, { "DIP_RP_EVENT", {}, 40 }, { "DIP_GUILD_WELCOME", {}, 40 },
	{ "ART_SKILL", {}, 5 }, { "ART_SKILL", { sec = 1 }, 3 }, { "ART_SKILL_MAX", {}, 1500 },
	{ "ART_RECIPE", { rs = 175 }, 27.5 }, { "ART_RECIPE_RARE", { rs = 275 }, 187.5 }, { "ART_FIRST_CRAFT", {}, 20 },
	{ "ART_CRAFT", {}, 2 }, { "ART_CRAFT_FOR_OTHER", {}, 25 },
	{ "MER_AH_SALE", { gd = 99 }, 25 }, { "MER_AH_SALE", { gd = 0 }, 5 }, { "MER_AH_BUYER", {}, 10 },
	{ "MER_TRADE", {}, 15 }, { "MER_ITEM_VARIETY", {}, 8 }, { "MER_STREAK", {}, 200 }, { "MER_CONTRACT", {}, 100 },
	{ "STE_EVENT_HOST", { n = 8 }, 160 }, { "STE_EVENT_HOST", { n = 40 }, 500 }, { "STE_EVENT_HOST", { n = 4 }, 0 },
	{ "STE_EVENT_SERIES", {}, 1000 }, { "STE_RECRUIT", {}, 150 }, { "STE_GUILD_ROLE", {}, 100 },
	{ "STE_COMMEND", {}, 50 }, { "STE_GROUP_LEAD", {}, 30 },
}

-- The limited rules (⛔ in SPEC-03) with their family and limits; every other rule has none.
local LIMITED = {
	VAN_DUEL_WIN = { family = "DUEL", window = "day", perKey = 3 },
	VAN_DUEL_LOSS = { family = "DUEL", window = "day", perKey = 3 },
	VAN_DUEL_NEWOPP = { family = "DUEL", window = "day", maxCount = 10 },
	ART_CRAFT = { family = "CRAFT", window = "day", cap = 100 },
	ART_CRAFT_FOR_OTHER = { family = "CRAFT", window = "day", perKey = 1, cap = 250 },
	MER_AH_SALE = { family = "TRADE", window = "day", cap = 300 },
	MER_AH_BUYER = { family = "TRADE", window = "week", perKey = 1, cap = 200 },
	MER_TRADE = { family = "TRADE", window = "day", perKey = 2, cap = 150 },
	MER_CONTRACT = { family = "TRADE", window = "day", maxCount = 3 },
	DIP_MENTOR = { family = "COMMEND", window = "week", perKey = 1 },
	DIP_COMMEND = { family = "COMMEND", window = "week", perKey = 1 },
	STE_COMMEND = { family = "COMMEND", window = "week", perKey = 1 },
}

-- The one-time rules of SPEC-03 ("Una tantum", "una volta a settimana" with the week as subject).
local ONCE = {
	"VAN_BG_FIRST", "VAN_DUEL_NEWOPP", "DEL_FIRST_KILL", "DEL_FIRST_FULL_CLEAR", "DEL_PROGRESS", "DEL_WIPE_LEARN",
	"PAT_AREA", "PAT_ZONE_FULL", "PAT_FLIGHT", "PAT_SECRET", "PAT_LEGACY", "PAT_CONTINENT",
	"ADV_QUEST", "ADV_QUEST_ELITE", "ADV_STORY", "ADV_REP_STANDING", "ADV_LEGACY", "DIP_GUILD_WELCOME",
	"ART_SKILL", "ART_SKILL_MAX", "ART_RECIPE", "ART_RECIPE_RARE", "ART_FIRST_CRAFT",
	"MER_ITEM_VARIETY", "MER_STREAK", "STE_EVENT_SERIES", "STE_GUILD_ROLE",
}

local function warned(text)
	for _, line in ipairs(NS.Log.Lines()) do
		if tostring(line):find(text, 1, true) then return true end
	end
	return false
end

describe("Ruleset v1: the catalog of SPEC-03", function()
	it("has every rule id of SPEC-03 and no other", function()
		local fromSpec = catalogIds()
		local written = { unpack(CATALOG) }
		table.sort(written)
		deepEq(fromSpec, written, "the rule ids read from SPEC-03 are the list of this test")
		eq(#fromSpec, 54)
		deepEq(RS().RuleIds(1), fromSpec, "the rules of ruleset v1")
	end)

	it("is valid against the catalog of SPEC-03", function()
		deepEq(RS().Validate(RS().Get(1), catalogIds()), {})
		eq(NS.modules.Ruleset, RS())
	end)

	it("gives the points of SPEC-03 for every rule", function()
		local covered = {}
		for _, case in ipairs(VALUES) do
			local id, ctx, want = case[1], case[2], case[3]
			local raw, why = RS().Points(1, id, ctx)
			eq(raw, want, id)
			isNil(why, id)
			covered[id] = true
		end
		for _, id in ipairs(CATALOG) do
			if id ~= "VAN_MIL_OBJ" then truthy(covered[id], "a value case for " .. id) end
		end
	end)

	it("gives points for every rule's sample, and the samples' points are whole after the chain", function()
		for _, id in ipairs(RS().RuleIds(1)) do
			local rule = RS().Rule(1, id)
			notNil(rule.sample, id .. " has a sample")
			local raw = RS().Points(1, id, rule.sample)
			truthy(raw >= 0, id)
			local pp = NS.Scoring.EventPoints(rule, raw, rule.sample, {})
			eq(pp, math.floor(pp), id)
		end
	end)

	it("puts every rule in the category of its prefix", function()
		for _, id in ipairs(RS().RuleIds(1)) do eq(RS().Rule(1, id).cat, id:sub(1, 3), id) end
	end)

	it("marks the one-time rules of SPEC-03 and no other", function()
		local set = {}
		for _, id in ipairs(ONCE) do set[id] = true end
		for _, id in ipairs(RS().RuleIds(1)) do
			eq(RS().Rule(1, id).once == true, set[id] == true, id)
		end
	end)

	it("has DR and caps only on the families of §8.2, with the limits of SPEC-03", function()
		for _, id in ipairs(RS().RuleIds(1)) do
			local rule, want = RS().Rule(1, id), LIMITED[id] or {}
			eq(rule.family, want.family, id .. " family")
			eq(rule.window, want.window, id .. " window")
			eq(rule.cap, want.cap, id .. " cap")
			eq(rule.perKey, want.perKey, id .. " perKey")
			eq(rule.maxCount, want.maxCount, id .. " maxCount")
		end
	end)

	it("keeps the extra rules of the Commendations received (§7.5) for the Diplomat tracker", function()
		for _, id in ipairs({ "DIP_COMMEND", "STE_COMMEND" }) do
			deepEq(RS().Rule(1, id).commend, { weekFull = 10, weekRate = 0.25, donorFull = 5, donorRate = 0.10 }, id)
		end
		isNil(RS().Rule(1, "DIP_MENTOR").commend)
	end)

	it("Q9: Delver gives points only for bosses and the completion of the instance, never for trash", function()
		for _, id in ipairs(RS().RuleIds(1)) do falsy(id:find("TRASH"), id) end
		local delver = {}
		for _, id in ipairs(RS().RuleIds(1)) do if id:sub(1, 4) == "DEL_" then delver[#delver + 1] = id end end
		eq(#delver, 8)
	end)

	it("Q17: VAN_MIL_OBJ exists but is off, so it gives 0 with OFF", function()
		local rule = RS().Rule(1, "VAN_MIL_OBJ")
		notNil(rule)
		eq(rule.status, "off")
		local raw, why = RS().Points(1, "VAN_MIL_OBJ", {})
		eq(raw, 0)
		eq(why, "OFF")
		local pp, chainWhy = NS.Scoring.EventPoints(rule, nil, {}, {})
		eq(pp, 0)
		eq(chainWhy, "OFF")
		for _, id in ipairs(RS().RuleIds(1)) do
			if id ~= "VAN_MIL_OBJ" then isNil(RS().Rule(1, id).status, id) end
		end
	end)

	it("applies the low-level divisor to the rules based on L (§8.7)", function()
		local lowLevel = { DEL_BOSS = true, DEL_BOSS_RAID = true, DEL_FIRST_KILL = true, DEL_CLEAR = true,
			DEL_FULL_CLEAR = true, DEL_FIRST_FULL_CLEAR = true, DEL_WIPE_LEARN = true, ADV_QUEST = true,
			ADV_QUEST_ELITE = true }
		for _, id in ipairs(RS().RuleIds(1)) do eq(RS().Rule(1, id).lowLevel == true, lowLevel[id] == true, id) end
		-- the examples of §8.7
		local function chain(id, c) return NS.Scoring.EventPoints(RS().Rule(1, id), nil, c, { gap = 10 }) end
		eq(chain("DEL_BOSS", { pl = 60, l = 58 }), 58)
		eq(chain("DEL_BOSS", { pl = 60, l = 45 }), 3)
		eq(chain("ADV_QUEST", { pl = 60, l = 30 }), 1)
		eq(chain("DEL_FIRST_KILL", { pl = 60, l = 40 }), 6)
	end)

	it("gives the dungeon of the example of §7.2: 550 PP a run, 825 + 330 more the first time", function()
		local c = { l = 55, g = 5, pl = 52 }
		local function pp(id) return NS.Scoring.EventPoints(RS().Rule(1, id), nil, c, {}) end
		eq(5 * pp("DEL_BOSS") + pp("DEL_CLEAR") + pp("DEL_FULL_CLEAR"), 550)
		eq(5 * pp("DEL_FIRST_KILL") + pp("DEL_FIRST_FULL_CLEAR"), 825 + 330)
	end)

	it("sets when the anti-boost voids each rule (§8.6.2)", function()
		local want = { DEL_BOSS = "encounter", DEL_BOSS_RAID = "encounter", DEL_FIRST_KILL = "encounter",
			DEL_WIPE_LEARN = "encounter", DEL_CLEAR = "run", DEL_FULL_CLEAR = "run", DEL_FIRST_FULL_CLEAR = "run",
			DEL_PROGRESS = "run", ADV_QUEST = "quest", ADV_QUEST_ELITE = "quest", ADV_STORY = "quest",
			ADV_REP_STANDING = "rep" }
		for _, id in ipairs(RS().RuleIds(1)) do eq(RS().Rule(1, id).boost, want[id] or "instant", id) end
	end)

	it("lets the backfill import only what the server can confirm (§7.9)", function()
		for _, id in ipairs(RS().RuleIds(1)) do
			local rule = RS().Rule(1, id)
			if rule.backfill then
				truthy(id:find("^PAT_") or id:find("^ADV_") or id:find("^ART_") or id == "VAN_HK", id)
				falsy(id == "PAT_SECRET" or id == "ART_FIRST_CRAFT" or id:find("^ART_CRAFT"), id)
			end
		end
		for _, id in ipairs({ "PAT_AREA", "PAT_FLIGHT", "ADV_QUEST", "ADV_REP_STANDING", "ART_SKILL", "ART_RECIPE",
			"VAN_HK", "PAT_LEGACY", "ADV_LEGACY" }) do
			truthy(RS().Rule(1, id).backfill, id)
		end
	end)

	it("has the constants of SPEC-04 §10.7, APEX_MIN_VR of Q10 and the same DR and gap as Scoring", function()
		eq(RS().Constant(1, "APEX_MIN_VR"), 0.6)
		eq(RS().Constant(1, "LOW_LEVEL_GAP"), 10)
		deepEq(RS().Constant(1, "DR"), { 1, 0.75, 0.5, 0.25, 0.10 })
		deepEq(RS().Constant(1, "DR"), NS.Scoring.DR_STEPS)
		eq(RS().Constant(1, "LOW_LEVEL_GAP"), NS.Scoring.LOW_LEVEL_GAP)
		local dr = RS().Constant(1, "DR")
		dr[1] = 0
		eq(RS().Constant(1, "DR")[1], 1, "a constant comes back as a copy")
		local v, why = RS().Constant(1, "NOPE")
		isNil(v)
		eq(why, "UNKNOWN_CONSTANT")
		eq(select(2, RS().Constant(9, "DR")), "UNKNOWN_RV")
	end)
end)

describe("Ruleset lookup", function()
	it("Current is the highest version loaded", function()
		eq(RS().Current(), 1)
		notNil(RS().Get(1))
		isNil(RS().Get(2))
		isNil(RS().Get("1"))
	end)

	it("an unknown rule gives 0, UNKNOWN_RULE and a warning, never an error", function()
		local raw, why = RS().Points(1, "DEL_TRASH", { l = 60 })
		eq(raw, 0)
		eq(why, "UNKNOWN_RULE")
		truthy(warned("unknown rule DEL_TRASH"), "logged")
		isNil(RS().Rule(1, "DEL_TRASH"))
		eq(select(2, RS().Points(1, nil, {})), "UNKNOWN_RULE")
	end)

	it("an unknown rv gives 0, UNKNOWN_RV and a warning", function()
		local raw, why = RS().Points(7, "DEL_BOSS", { l = 60 })
		eq(raw, 0)
		eq(why, "UNKNOWN_RV")
		truthy(warned("unknown ruleset rv=7"), "logged")
		eq(select(2, RS().Points(nil, "DEL_BOSS", {})), "UNKNOWN_RV")
		deepEq(RS().RuleIds(7), {})
	end)

	it("a points function that fails gives 0, BAD_POINTS and a warning", function()
		NS.Rulesets[1].rules.DEL_BOSS.points = function() error("boom") end
		local raw, why = RS().Points(1, "DEL_BOSS", { l = 60 })
		eq(raw, 0)
		eq(why, "BAD_POINTS")
		truthy(warned("bad points from rule DEL_BOSS"), "logged")
		NS.Rulesets[1].rules.DEL_BOSS.points = function() return -3 end
		eq(select(2, RS().Points(1, "DEL_BOSS", {})), "BAD_POINTS")
	end)

	it("a bad or missing context field counts as 0, and the context is never changed", function()
		for _, bad in ipairs({ "55", -5, 0 / 0, math.huge, true }) do
			eq(RS().Points(1, "DEL_BOSS", { l = bad }), 0)
		end
		eq(RS().Points(1, "DEL_BOSS", nil), 0)
		NS.Rulesets[1].rules.DEL_BOSS.points = function(c) c.l = 1; return 5 end
		local ctx = { l = 60 }
		eq(RS().Points(1, "DEL_BOSS", ctx), 5)
		eq(ctx.l, 60, "the points function got a copy")
	end)

	it("does not depend on the feature switches: they gate the trackers, not the rules", function()
		local before = {}
		for _, case in ipairs(VALUES) do before[#before + 1] = RS().Points(1, case[1], case[2]) end
		for _, name in ipairs(NS.Features.Names()) do NS.Features[name] = true end
		for i, case in ipairs(VALUES) do eq(RS().Points(1, case[1], case[2]), before[i], case[1]) end
	end)
end)

describe("Ruleset versioning (ADR 0003)", function()
	-- A fake v2: other values, another DR, a smaller cap, a rule switched on and one switched off.
	local function fakeV2()
		local v2 = RS().Derive(1, 2, {
			constants = { DR = { 1, 0.5, 0.2 }, APEX_MIN_VR = 0.7 },
			rules = {
				DEL_BOSS = { points = function(c) return (c.l or 0) * 5 end },
				ART_CRAFT = { cap = 10 },
				VAN_MIL_OBJ = { status = false, points = function() return 100 end },
				PAT_AREA = { status = "off" },
			},
		})
		NS.Rulesets[2] = v2
		return v2
	end

	it("an event with rv = 1 gives the same points whatever newer ruleset is loaded", function()
		local events = {
			{ r = "DEL_BOSS", c = { l = 55, pl = 52 }, s = {} },
			{ r = "DEL_BOSS", c = { l = 45, pl = 60 }, s = {} },
			{ r = "VAN_DUEL_WIN", c = {}, s = { occurrence = 2 } },
			{ r = "VAN_DUEL_WIN", c = {}, s = { occurrence = 3 } },
			{ r = "ART_CRAFT", c = {}, s = { capUsed = 99 } },
			{ r = "ART_CRAFT", c = {}, s = { capUsed = 20 } },
			{ r = "PAT_AREA", c = {}, s = {} },
			{ r = "VAN_MIL_OBJ", c = {}, s = {} },
			{ r = "ADV_QUEST", c = { l = 30, pl = 60 }, s = {} },
		}
		local function score(ev, rv)
			local s = { occurrence = ev.s.occurrence, capUsed = ev.s.capUsed,
				dr = RS().Constant(rv, "DR"), gap = RS().Constant(rv, "LOW_LEVEL_GAP") }
			local raw, why = RS().Points(rv, ev.r, ev.c)
			if why then return 0, why end
			return NS.Scoring.EventPoints(RS().Rule(rv, ev.r), raw, ev.c, s)
		end
		local before = {}
		for i, ev in ipairs(events) do before[i] = { score(ev, 1) } end
		deepEq(before, { { 55 }, { 3 }, { 11 }, { 7 }, { 1 }, { 2 }, { 25 }, { 0, "OFF" }, { 1 } })

		fakeV2()
		eq(RS().Current(), 2, "new events go under v2")
		for i, ev in ipairs(events) do deepEq({ score(ev, 1) }, before[i], "rv = 1: " .. ev.r) end
		-- and v2 really is different
		eq(score(events[1], 2), 275)
		eq(score(events[3], 2), 7)
		eq(score(events[5], 2), 0)
		deepEq({ score(events[7], 2) }, { 0, "OFF" })
		eq(score(events[8], 2), 100)
		eq(RS().Constant(1, "APEX_MIN_VR"), 0.6)
		eq(RS().Constant(2, "APEX_MIN_VR"), 0.7)
	end)

	it("Derive copies the base: v1 does not change", function()
		local v1 = RS().Get(1)
		local boss, cap = v1.rules.DEL_BOSS.points, v1.rules.ART_CRAFT.cap
		local v2 = fakeV2()
		eq(v2.rv, 2)
		truthy(v2.rules ~= v1.rules)
		eq(v1.rules.DEL_BOSS.points, boss)
		eq(v1.rules.ART_CRAFT.cap, cap)
		eq(v1.rules.VAN_MIL_OBJ.status, "off")
		isNil(v1.rules.PAT_AREA.status)
		isNil(v2.rules.VAN_MIL_OBJ.status)
		deepEq(v1.constants.DR, { 1, 0.75, 0.5, 0.25, 0.10 })
		deepEq(RS().Validate(v2, catalogIds()), {}, "a derived version is valid too")
	end)

	it("Derive removes a rule with false and refuses bad versions or changes", function()
		local v2 = RS().Derive(1, 2, { rules = { MER_CONTRACT = false } })
		isNil(v2.rules.MER_CONTRACT)
		notNil(RS().Get(1).rules.MER_CONTRACT)
		eq(select(2, RS().Derive(9, 10, {})), "UNKNOWN_RV")
		eq(select(2, RS().Derive(1, 1, {})), "BAD_RV")
		eq(select(2, RS().Derive(1, 2.5, {})), "BAD_RV")
		eq(select(2, RS().Derive(1, 2, "x")), "BAD_CHANGES")
		eq(select(2, RS().Derive(1, 2, { rules = { DEL_BOSS = 5 } })), "BAD_CHANGES")
	end)

	it("a declaration { rv, base, changes } in ns.Rulesets is resolved into a whole version", function()
		NS.Rulesets[3] = { rv = 3, base = 2, changes = { rules = { DEL_CLEAR = { points = function() return 1 end } } } }
		NS.Rulesets[2] = { rv = 2, base = 1, changes = { constants = { LOW_LEVEL_GAP = 12 } } }
		NS.Rulesets.x = { rv = 4, base = 1 }
		RS().ResolveDeclarations()
		eq(RS().Current(), 3)
		eq(RS().Constant(2, "LOW_LEVEL_GAP"), 12)
		eq(RS().Constant(3, "LOW_LEVEL_GAP"), 12, "v3 is made from the resolved v2")
		eq(RS().Points(3, "DEL_CLEAR", { l = 50 }), 1)
		eq(RS().Points(1, "DEL_CLEAR", { l = 50 }), 100)
		isNil(NS.Rulesets.x)
		truthy(warned("not loaded"), "a declaration with a bad version is logged")
		NS.Rulesets[5] = { rv = 5, base = 9 }
		RS().ResolveDeclarations()
		isNil(RS().Get(5))
		eq(RS().Current(), 3)
	end)
end)

describe("Ruleset.Validate", function()
	local function broken(edit)
		local rs = RS().Derive(1, 2, {})
		edit(rs)
		return RS().Validate(rs, catalogIds())
	end
	local function has(problems, text)
		for _, p in ipairs(problems) do if p:find(text, 1, true) then return true end end
		return false
	end

	it("refuses DR or caps outside the families of §8.2", function()
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.family = "DUEL"; rs.rules.DEL_BOSS.window = "day" end),
			"DEL_BOSS: not a rule of family DUEL"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.cap = 100 end), "DEL_BOSS: cap without a family"))
		truthy(has(broken(function(rs) rs.rules.MER_TRADE.family = "CRAFT" end), "MER_TRADE: not a rule of family CRAFT"))
		truthy(has(broken(function(rs) rs.rules.MER_TRADE.window = nil end), "MER_TRADE: family without a window"))
		truthy(has(broken(function(rs) rs.rules.MER_TRADE.family = "GOLD" end), "unknown family GOLD"))
		truthy(has(broken(function(rs) rs.rules.MER_TRADE.window = "month" end), "unknown window month"))
		truthy(has(broken(function(rs) rs.rules.MER_TRADE.perKey = 1.5 end), "perKey is not a whole number"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.commend = {} end), "commend without a family"))
	end)

	it("refuses a rule missing from SPEC-03, or a rule of SPEC-03 missing from the ruleset", function()
		truthy(has(broken(function(rs) rs.rules.ADV_QUEST = nil end),
			"ADV_QUEST: in the catalog of SPEC-03 but not in the ruleset"))
		truthy(has(broken(function(rs) rs.rules.DEL_TRASH = { cat = "DEL", boost = "encounter",
			points = function() return 1 end } end), "DEL_TRASH: not in the catalog of SPEC-03"))
	end)

	it("refuses bad fields, categories, kinds and constants", function()
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.famliy = "DUEL" end), "unknown field famliy"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.cat = "XXX" end), "unknown category XXX"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.cat = "ADV" end), "does not start with ADV_"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.boost = "later" end), "unknown boost kind later"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.points = 55 end), "points is not a function"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.boost = nil end), "DEL_BOSS: no boost"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.status = "on" end), "status is not"))
		truthy(has(broken(function(rs) rs.rules.DEL_BOSS.points = function() return -1 end end),
			"DEL_BOSS: bad points for its sample"))
		truthy(has(broken(function(rs) rs.constants.APEX_MIN_VR = 2 end), "APEX_MIN_VR"))
		truthy(has(broken(function(rs) rs.constants.DR = { 1, 1.5 } end), "DR[2]"))
		truthy(has(broken(function(rs) rs.constants.LOW_LEVEL_GAP = 0 end), "LOW_LEVEL_GAP"))
		truthy(has(broken(function(rs) rs.format = 2 end), "format"))
		deepEq(RS().Validate("x"), { "not a table" })
	end)
end)

describe("the ruleset is checked at the login of a development build (#129)", function()
	-- A login where the newest ruleset is the one that `change` leaves. Returns the warnings of the module.
	local function login(change, dev)
		T.boot(function(M)
			M.world.afterLoad = function()
				NS.Log.echo = false
				NS.Config.DEV = dev ~= false
				if change then change() end
			end
		end)
		local out = {}
		for _, line in ipairs(NS.Log.Lines(nil, "warn")) do
			if line:find("Ruleset", 1, true) then out[#out + 1] = line end
		end
		return out
	end
	local function breakTwo()
		NS.Rulesets[1].rules.DEL_BOSS.boost = "sometimes"
		NS.Rulesets[1].rules.VAN_DUEL_WIN.cap = -3
	end

	it("one warning for each problem, and the addon goes on", function()
		local lines = login(breakTwo)
		eq(#lines, 2)
		contains(lines[1], "DEL_BOSS: unknown boost kind sometimes")
		contains(lines[2], "VAN_DUEL_WIN: cap is not a whole number >= 1")
		eq(#Mock.errors, 0)
		truthy(NS.Ledger:IsRecounted())
		eq(NS.Ledger:Record("PAT_AREA", "area:1").pp, 25)
	end)

	it("says nothing of the ruleset that is shipped", function()
		deepEq(login(), {})
	end)

	it("checks the newest version, also one that cannot be used", function()
		contains(table.concat(login(function() NS.Rulesets[2] = { rv = 2, format = 1, constants = {} } end), "\n"), "rv=2: no rules")
		contains(table.concat(login(function() NS.Rulesets[1] = "broken" end), "\n"), "rv=1: not a table")
		eq(#Mock.errors, 0)
	end)

	it("an error of the check itself is logged and stops nothing", function()
		local lines = login(function() NS.Ruleset.Validate = function() error("boom") end end)
		eq(#lines, 1)
		contains(lines[1], "boom")
		eq(#Mock.errors, 0)
		truthy(NS.Ledger:IsRecounted())
	end)

	it("does nothing in a release", function()
		local calls = 0
		deepEq(login(function()
			breakTwo()
			local real = NS.Ruleset.Validate
			NS.Ruleset.Validate = function(...)
				calls = calls + 1
				return real(...)
			end
		end, false), {})
		eq(calls, 0)
	end)
end)
