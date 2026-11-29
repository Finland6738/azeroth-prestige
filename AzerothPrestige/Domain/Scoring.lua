-- Scoring: the pure functions of the points (SPEC-01 §9.7.10, SPEC-02 §6.3, §6.4, §8.1, §8.2, §8.7, SPEC-04 §10.7).
-- Lua 5.1. No game API, no _G, no state: the same input always gives the same output, here and in every peer.
-- New in Azeroth Prestige.
--
-- Scoring.EventPoints is the chain of SPEC-04 §10.7. It reads the rule and the context of one event and what the
-- Ledger (M1.8) counted before it in the same window (`s`): it never looks at the ledger itself.
local _, ns = ...
local Scoring = {}
ns.Scoring, ns.modules = Scoring, ns.modules or {}
ns.modules.Scoring = Scoring

local type, ipairs, pcall = type, ipairs, pcall
local mathFloor, huge = math.floor, math.huge

-- Defaults until the ruleset gives its constants (Data/Ruleset_v1.lua, M1.7: DR, LOW_LEVEL_GAP).
Scoring.DR_STEPS = { 1, 0.75, 0.5, 0.25, 0.10 }   -- §8.2: 1st, 2nd, 3rd, 4th, from the 5th on
Scoring.LOW_LEVEL_GAP = 10                         -- §8.7
Scoring.VARIETY_BONUS = 0.05                       -- §6.4: + 5% per category at Silver IV or above

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end

local function warn(fmt, ...)
	local Log = ns.Log
	if Log and Log.Warn then Log.Warn("Scoring", fmt, ...) end
end

-- The rank of a total: step 1..104, the tier (index and id), its family, the division (index, 1 = IV, and its
-- numeral), the threshold reached, the next one (nil at Dragonite I) and the PP still missing (0 at Dragonite I).
-- The apex ranks are not steps: Ladder.ApexFor gives the eligibility, the weekly cascade the seats (M6).
-- nil, "BAD_PP" for a value that is not a finite number >= 0.
function Scoring.Rank(pp, global)
	local Ladder = ns.Ladder
	local step, why = Ladder.StepOf(pp, global)
	if not step then return nil, why end
	local tierIndex, divisionIndex, tierId, familyId = Ladder.StepInfo(step)
	local threshold = Ladder.Threshold(step, global)
	local nextThreshold = step < Ladder.STEPS and Ladder.Threshold(step + 1, global) or nil
	return {
		step = step,
		tier = tierId,
		tierIndex = tierIndex,
		family = familyId,
		division = Ladder.DIVISIONS[divisionIndex],
		divisionIndex = divisionIndex,
		threshold = threshold,
		nextThreshold = nextThreshold,
		toNext = nextThreshold and (nextThreshold - pp) or 0,
	}
end

-- The PP of one category as Scoring counts them: a whole number >= 0 (anything else counts as 0).
local function categoryPP(v)
	if not finite(v) or v < 0 then return 0 end
	return mathFloor(v)
end

-- §6.4: GP = floor(sum x (1 + 0.05 x n)), n = categories with PP >= Silver IV (0..8, at most +40%).
-- `points` is keyed by category ({ VAN = 1200, ... }, as char.points) or a list in the order of Ladder.CATEGORIES
-- (as `pts` in profiles). The bonus is computed in whole numbers (sum x (20 + n) / 20), so no rounding of 0.05 can
-- take a point away.
function Scoring.GlobalPrestige(points)
	if type(points) ~= "table" then return 0, 0 end
	local Ladder = ns.Ladder
	local silver = Ladder.Threshold(Ladder.SILVER_IV_STEP)
	local list = points[1] ~= nil
	local sum, n = 0, 0
	for i, cat in ipairs(Ladder.CATEGORIES) do
		local pp = categoryPP(list and points[i] or points[cat])
		sum = sum + pp
		if pp >= silver then n = n + 1 end
	end
	local per = mathFloor(1 / Scoring.VARIETY_BONUS + 0.5)   -- 20
	return mathFloor(sum * (per + n) / per), n
end

-- §8.7: the divisor of a rule based on the content level. pl = the player's level at the event, l = the content's.
-- pl - l when it is >= gap (default 10), else 1; 1 when a level is missing.
function Scoring.LowLevelDivisor(pl, l, gap)
	if not finite(pl) or not finite(l) then return 1 end
	gap = finite(gap) and gap > 0 and gap or Scoring.LOW_LEVEL_GAP
	local diff = pl - l
	if diff >= gap then return diff end
	return 1
end

-- §8.2: the multiplier of the n-th occurrence of the same key in the window. steps defaults to Scoring.DR_STEPS;
-- the last step is the floor of every later occurrence. An occurrence below 1 or not a number counts as the 1st.
function Scoring.DR(occurrence, steps)
	if type(steps) ~= "table" or #steps == 0 then steps = Scoring.DR_STEPS end
	local n = finite(occurrence) and mathFloor(occurrence) or 1
	if n < 1 then n = 1 end
	if n > #steps then n = #steps end
	return steps[n]
end

-- The PP a rule with a cap can still give in the window: cap - used, never below 0; math.huge without a cap.
function Scoring.CapRemaining(cap, used)
	if not finite(cap) then return huge end
	used = finite(used) and used > 0 and used or 0
	local left = cap - used
	if left < 0 then return 0 end
	return left
end

-- The chain of SPEC-02 §8.1 in the exact form of SPEC-04 §10.7. Returns pp (a whole number >= 0) and why (nil when
-- the points count; "UNKNOWN_RULE", "OFF", "BAD_POINTS", the event's own void reason, "LIMIT" or "CAP" otherwise).
--   rule  the ruleset entry (nil: unknown rule)
--   raw   the rule's points for this context: a number, or a function(ctx) called in pcall (nil: rule.points)
--   ctx   the event's context (c): pl and l for the low-level divisor
--   s     what the Ledger counted for this event (optional):
--           voidWhy     a reason already decided when the event was added ("BOOST:*", "ALT")
--           occurrence  1 + the counted events of the same ruleId:subject in the window before this one
--           counted     the counted events of the rule in the window before this one (for maxCount)
--           capUsed     the PP already counted for the rule in the window (for cap)
--           dr, gap     the ruleset's constants DR and LOW_LEVEL_GAP (defaults: Scoring.DR_STEPS, LOW_LEVEL_GAP)
function Scoring.EventPoints(rule, raw, ctx, s)
	-- 1. unknown or switched-off rule
	if type(rule) ~= "table" then return 0, "UNKNOWN_RULE" end
	if rule.status == "off" then return 0, "OFF" end
	s = type(s) == "table" and s or {}
	ctx = type(ctx) == "table" and ctx or {}

	-- 2. the raw points: a finite number >= 0
	if raw == nil then raw = rule.points end
	if type(raw) == "function" then
		local ok, value = pcall(raw, ctx)
		raw = ok and value or nil
	end
	if not finite(raw) or raw < 0 then
		warn("bad points from a rule: %s", type(raw) == "number" and "out of range" or type(raw))
		return 0, "BAD_POINTS"
	end
	local pp = raw

	-- 3. a reason decided when the event was added (anti-boost, anti-alt)
	if s.voidWhy ~= nil then return 0, s.voidWhy end

	-- 4. content of a much lower level (§8.7)
	if rule.lowLevel then pp = pp / Scoring.LowLevelDivisor(ctx.pl, ctx.l, s.gap) end

	-- 5. the limited families (§8.2): limits per subject and per rule, then the diminishing returns
	if rule.family then
		local occurrence = finite(s.occurrence) and s.occurrence >= 1 and mathFloor(s.occurrence) or 1
		if finite(rule.perKey) and occurrence > rule.perKey then return 0, "LIMIT" end
		if finite(rule.maxCount) and finite(s.counted) and s.counted >= rule.maxCount then return 0, "LIMIT" end
		pp = pp * Scoring.DR(occurrence, s.dr)
	end

	-- 6. the cap of the window
	if rule.cap ~= nil then
		local left = Scoring.CapRemaining(rule.cap, s.capUsed)
		if left <= 0 then return 0, "CAP" end
		if pp > left then pp = left end
	end

	-- 7. whole points, rounded down
	return mathFloor(pp), nil
end
