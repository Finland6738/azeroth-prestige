-- The profiles of the others, what is believed: the checks C1-C10 (SPEC-05 §11.5). A profile that fails one is kept and shown, with
-- the number of the check: it is marked, never refused. Lua 5.1. New in Azeroth Prestige.
--
-- To add a check, add an entry to CHECKS, and nothing else. An entry has
--   n         its number, which is what the saved line keeps: never used again for another check
--   on        what it looks at, and so what `fails` gets:
--               "beacon"    fails(hel)            the data of a HEL
--               "head"      fails(head)           the head of a PRF, alone
--               "change"    fails(before, head)   the head and the one before it, of the same start and the same ruleset
--               "sections"  fails(data)           the sections that came, with v, rv, cr and pts of their head
--   ruleset   true when it means something only with a ruleset that we have (G16)
--   fails     answers true when the profile cannot be true
-- The checks of one kind are made in the order of the list and the first that fails is the one that is saved: the order counts.
--
-- Time is measured with the version of the profile, never with the clock: everybody gives the same verdict, whenever the profile
-- arrives. For the same reason C10 asks the rule of the anti-boost (Boost/Rule.lua), which cannot read this client.
--
-- Pure: it knows the profile it is given, which has passed the checks of Codec, and `rules`, which answers Get(rv) (ns.Ruleset).
-- No game, no clock, no settings, no saved data (PURE of tools/check_layers.py, Tests/test_profile_parts.lua).
local _, ns = ...
local Plausibility = {}
ns.Plausibility, ns.modules = Plausibility, ns.modules or {}
ns.modules.Plausibility = Plausibility

local ipairs = ipairs
local floor, max, min, sub = math.floor, math.max, math.min, string.sub
local BoostRule, Codec, Ladder, Scoring = ns.BoostRule, ns.Codec, ns.Ladder, ns.Scoring
local CATEGORIES = Ladder.CATEGORIES

-- The numbers of the checks, all here; ns.ProfileStore.LIMITS is this table.
Plausibility.LIMITS = {
	DAY_PP = 20000,                                          -- C3, C5: points a day, in one category
	IMPORT = { ADV = 200000, ART = 100000, PAT = 80000 },    -- and what an import can bring at once; 0 for the others
	OLD_LADDER = 1796083200,                                 -- C2: a start before 2026-12-01 may have the ladder of v0.1.0
	OLD_STEPS = 1, OLD_GLOBAL_STEPS = 13,                    -- and its peaks may be this far above today's points
	MARK = 7 * 86400,                                        -- seconds a mark of C4, C5 or C6 stays
	SUM_PP = 500, SUM_SHARE = 0.01,                          -- C8: the larger of the two may be missing from the counters
	-- C9: how often the rules that count once can have counted, together; `daily` more for each day since the start
	TOTALS = {
		{ rules = { "PAT_FLIGHT" }, most = 300 },
		{ rules = { "PAT_AREA" }, most = 3000 },
		{ rules = { "PAT_ZONE_FULL" }, most = 150 },
		{ rules = { "PAT_CONTINENT" }, most = 10 },
		{ rules = { "ADV_QUEST", "ADV_QUEST_ELITE" }, most = 12000, daily = 200 },   -- repeatable quests have no end
		{ rules = { "ART_RECIPE", "ART_RECIPE_RARE" }, most = 6000 },
		{ rules = { "DEL_FIRST_KILL" }, most = 1000 },
	},
}
local LIMITS = Plausibility.LIMITS

-- Whole days from one moment to another, the first counts.
local function days(seconds) return max(floor(seconds / 86400), 0) + 1 end

local function mayGain(cat, seconds)
	return (LIMITS.IMPORT[cat] or 0) + LIMITS.DAY_PP * days(seconds)
end

local function versionTime(v) return Codec.VERSION_EPOCH + v * 60 end

-- C7: the player's own client says that the ledger does not explain all the points.
local function isUncovered(data) return Codec.HasFlag(data.fl, Codec.FLAG_UNCOVERED) end

Plausibility.CHECKS = {
	{ n = 1, on = "head", ruleset = true, fails = function(head)
		return Scoring.GlobalPrestige(head.pts) ~= head.gp
	end },

	-- The Global alone: a beacon has no start, so it gets the tolerance of the old ladder.
	{ n = 2, on = "beacon", ruleset = true, fails = function(hel)
		return hel.peak.GP > Ladder.StepOf(hel.gp, true) + LIMITS.OLD_GLOBAL_STEPS
	end },

	{ n = 2, on = "head", ruleset = true, fails = function(head)
		local old = head.cr < LIMITS.OLD_LADDER
		for _, cat in ipairs(CATEGORIES) do
			if head.peak[cat] > Ladder.StepOf(head.pts[cat]) + (old and LIMITS.OLD_STEPS or 0) then return true end
		end
		return head.peak.GP > Ladder.StepOf(head.gp, true) + (old and LIMITS.OLD_GLOBAL_STEPS or 0)
	end },

	{ n = 3, on = "head", ruleset = true, fails = function(head)
		for _, cat in ipairs(CATEGORIES) do
			if head.pts[cat] > mayGain(cat, versionTime(head.v) - head.cr) then return true end
		end
		return false
	end },

	{ n = 4, on = "change", fails = function(before, head)
		local fell = false
		for _, cat in ipairs(CATEGORIES) do
			local change = head.pts[cat] - before.pts[cat]
			-- A client that crashes forgets the session, and its player comes back with less: as much as a day can give.
			if -change > mayGain(cat, 0) then return true end
			if head.peak[cat] < before.peak[cat] and change >= 0 then return true end
			fell = fell or change < 0
		end
		return head.peak.GP < before.peak.GP and not fell
	end },

	{ n = 5, on = "change", ruleset = true, fails = function(before, head)
		for _, cat in ipairs(CATEGORIES) do
			if head.pts[cat] - before.pts[cat] > mayGain(cat, (head.v - before.v) * 60) then return true end
		end
		return false
	end },

	-- More points from the same events.
	{ n = 6, on = "change", fails = function(before, head)
		if head.dn ~= before.dn or head.dh ~= before.dh then return false end
		for _, cat in ipairs(CATEGORIES) do
			if head.pts[cat] > before.pts[cat] then return true end
		end
		return false
	end },

	{ n = 7, on = "beacon", fails = isUncovered },
	{ n = 7, on = "head", fails = isUncovered },

	-- The counters against the points, when they came.
	{ n = 8, on = "sections", ruleset = true, fails = function(data)
		local rows = data.sections.S
		if not rows then return false end
		local sums = {}
		for _, row in ipairs(rows) do
			if row.pv > row.pp then return true end
			local cat = sub(row.r, 1, 3)
			sums[cat] = (sums[cat] or 0) + row.pp
		end
		for _, cat in ipairs(CATEGORIES) do
			local pts = data.pts[cat]
			if pts - (sums[cat] or 0) > max(LIMITS.SUM_PP, pts * LIMITS.SUM_SHARE) then return true end
		end
		return false
	end },

	{ n = 9, on = "sections", ruleset = true, fails = function(data)
		local rows = data.sections.S
		if not rows then return false end
		local times = {}
		for _, row in ipairs(rows) do times[row.r] = (times[row.r] or 0) + row.n end
		for _, total in ipairs(LIMITS.TOTALS) do
			local n = 0
			for _, rule in ipairs(total.rules) do n = n + (times[rule] or 0) end
			if n > total.most + (total.daily or 0) * days(versionTime(data.v) - data.cr) then return true end
		end
		return false
	end },

	-- An event that counted beside somebody far above.
	{ n = 10, on = "sections", ruleset = true, fails = function(data)
		for _, event in ipairs(data.sections.E or {}) do
			local pl, gmx = event.pl, event.gmx
			if pl == Codec.LEVEL_UNREAD then pl = nil end
			if gmx == Codec.LEVEL_UNREAD then gmx = nil elseif gmx == Codec.LEVEL_SKULL then gmx = -1 end
			if event.pp > 0 and BoostRule.ViolatesG({ pl = pl, gmx = gmx }) then return true end
		end
		return false
	end },
}

-- The same checks by what they look at; the highest number, which bounds what a saved line may say; those of the sections.
local BY = { beacon = {}, head = {}, change = {}, sections = {} }
local ofSections = {}
Plausibility.LAST = 0
for _, check in ipairs(Plausibility.CHECKS) do
	local list = BY[check.on]
	list[#list + 1] = check
	Plausibility.LAST = max(Plausibility.LAST, check.n)
	if check.on == "sections" then ofSections[check.n] = true end
end

-- The number of the first check of a kind that fails, nil when all pass. `rv` is the ruleset of the data.
local function first(list, rules, rv, a, b)
	local known = rules.Get(rv) ~= nil
	for i = 1, #list do
		local check = list[i]
		if (known or not check.ruleset) and check.fails(a, b) then return check.n end
	end
	return nil
end

function Plausibility.OfBeacon(hel, rules) return first(BY.beacon, rules, hel.rv, hel) end
function Plausibility.OfHead(head, rules) return first(BY.head, rules, head.rv, head) end
function Plausibility.OfSections(data, rules) return first(BY.sections, rules, data.rv, data) end

-- Another start is another story: a new installation, a second computer. Another ruleset counts the same events in another way.
function Plausibility.OfChange(before, head, rules)
	if before.cr ~= head.cr or before.rv ~= head.rv then return nil end
	return first(BY.change, rules, head.rv, before, head)
end

-- Whether a number is of a check of the sections. What one of them said stays until the head changes: the other checks can be
-- made again at any time, and the sections may be gone.
function Plausibility.IsOfSections(n) return ofSections[n] == true end

-- Whether the points of a ledger's summary are above those its events explain, by more than who receives forgives: what the
-- player's own client says with the bit that C7 reads, and what an exported text is asked before it is let in.
function Plausibility.IsUncovered(summary)
	for _, cat in ipairs(CATEGORIES) do
		local pts = summary.points[cat]
		if pts - summary.covered[cat] > max(LIMITS.SUM_PP, pts * LIMITS.SUM_SHARE) then return true end
	end
	return false
end

-- The smaller of two numbers of checks, where 0 and nil are no check.
function Plausibility.Lowest(a, b)
	a, b = a or 0, b or 0
	if a == 0 or b == 0 then return max(a, b) end
	return min(a, b)
end
