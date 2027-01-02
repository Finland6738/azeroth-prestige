-- The ledger, its windows: the points of one event by the chain of SPEC-04 §10.7, with what was counted before it in the day
-- or week of its rule (diminishing returns, perKey, maxCount, cap; SPEC-02 §8.2). Pure (see Events.lua). Lua 5.1.
--
-- A counter is one window of one rule: { counted = events counted, used = their PP, keys = subject -> events counted,
-- events = all the events of the window, in the order (t, id) }. A new kind of limit is a field of the rule that
-- Scoring.EventPoints reads, and what it needs to know of the window is counted here.
--
-- `rules` is the door to the rulesets: Rule(rv, ruleId), Points(rv, ruleId, c) and Constant(rv, name), as ns.Ruleset.
local _, ns = ...
local Windows = {}
ns.LedgerWindows, ns.modules = Windows, ns.modules or {}
ns.modules.LedgerWindows = Windows

local type, setmetatable, mathFloor = type, setmetatable, math.floor
local finite, epoch = ns.Values.Finite, ns.Values.IsEpoch
local Events, Scoring = ns.LedgerEvents, ns.Scoring
local subjectOf, dayOf, weekOf = Events.Subject, Events.DayOf, Events.WeekIndex

-- Reasons a void decided when the event was added (anti-boost, anti-alt): the chain keeps them (§10.7 step 3).
function Windows.IsVoid(why)
	return why == "ALT" or (type(why) == "string" and why:find("^BOOST:") ~= nil)
end
local isVoid = Windows.IsVoid

-- The constants of each version, asked once: a version never changes (SPEC-04 §10.7), and each answer is a copy.
local known = setmetatable({}, { __mode = "k" })     -- rules -> rv -> { dr, gap }
local function constantsOf(rules, rv)
	local versions = known[rules]
	if not versions then
		versions = {}
		known[rules] = versions
	end
	local k = versions[rv]
	if not k then
		k = { dr = rules.Constant(rv, "DR"), gap = rules.Constant(rv, "LOW_LEVEL_GAP") }
		versions[rv] = k
	end
	return k
end

-- The window counter key of an event of a limited family, or nil: "ruleId|window|index". The index is c.dy for a
-- day window, the week of c.dy for a week window; an event without a valid c.dy uses its UTC day.
function Windows.KeyOf(ev, rule)
	if not rule or not rule.family or (rule.window ~= "day" and rule.window ~= "week") then return nil end
	local dy = type(ev.c) == "table" and ev.c.dy or nil
	if not epoch(dy) then dy = dayOf(ev) end
	local index = rule.window == "week" and weekOf(dy) or dy
	return ev.r .. "|" .. rule.window .. "|" .. index
end

local function newCounter() return { counted = 0, used = 0, keys = {}, events = {} } end

-- The counter of the window `key` in `counters`, made when missing; nil outside every window.
function Windows.Of(counters, key)
	if not key then return nil end
	local counter = counters[key]
	if not counter then
		counter = newCounter()
		counters[key] = counter
	end
	return counter
end

-- Counts a counted event (why nil) in its window.
local function count(counter, k, pp, why)
	if why ~= nil then return end
	local subject = subjectOf(k)
	counter.counted = counter.counted + 1
	counter.used = counter.used + (finite(pp) and pp or 0)
	counter.keys[subject] = (counter.keys[subject] or 0) + 1
end

-- Puts an event with these points at the end of its window; nothing outside every window.
local function put(counter, ev, pp, why)
	if not counter then return end
	count(counter, ev.k, pp, why)
	counter.events[#counter.events + 1] = ev
end
Windows.Put = put

-- What Scoring.EventPoints is told of one event: one table for all of them, filled again each time (#127).
local scoring = {}

-- pp and why of an event by the chain, given the counter of its window (nil outside the limited families). A void
-- decided when the event was added cannot be decided again, so no reason of the ruleset replaces it.
local function score(ev, rule, counter, rules)
	local raw, why = rules.Points(ev.rv, ev.r, ev.c)
	local void = ev.why and isVoid(ev.why) and ev.why or nil
	if why then return 0, void or why end
	local k = constantsOf(rules, ev.rv)
	local s = scoring
	s.voidWhy, s.dr, s.gap = void, k.dr, k.gap
	s.occurrence = counter and 1 + (counter.keys[subjectOf(ev.k)] or 0) or nil
	s.counted = counter and counter.counted or nil
	s.capUsed = counter and counter.used or nil
	return Scoring.EventPoints(rule, raw, ev.c, s)
end
Windows.Score = score

-- Scores a saved event again and counts it in its window. The stored pp and why stay when this version does not know the
-- event's ruleset or rule (a version that knows it gave them), and up to `frozenUntil`: the window may have lost events
-- to the compaction. Returns pp, and whether the event was written again: then touched(its UTC day) is called first. Without
-- `touched` nothing is written.
local function rescore(ev, rule, counter, frozenUntil, rules, touched)
	local pp, why = ev.pp, ev.why
	local unknown = not rule and finite(pp)
	if not unknown and not (frozenUntil and ev.t <= frozenUntil) then pp, why = score(ev, rule, counter, rules) end
	pp = finite(pp) and pp > 0 and mathFloor(pp) or 0
	local changed = touched ~= nil and (pp ~= ev.pp or why ~= ev.why)
	if changed then
		ev.pp, ev.why = pp, why
		touched(dayOf(ev))
	end
	put(counter, ev, pp, why)
	return pp, changed
end
Windows.Rescore = rescore

-- Puts `e` before later events of its window. Their DR, limits and cap change, and nothing else in the ledger does: only
-- they are scored again, with the result of a full recount. Returns the new counter, the PP that the window gained (they may
-- be less than 0) and whether one of the later events was written again.
function Windows.Insert(counter, e, rule, frozenUntil, rules, touched)
	local events = counter.events
	local pos = Events.Position(events, e)
	local new = newCounter()
	for i = 1, pos - 1 do
		local ev = events[i]
		put(new, ev, ev.pp, ev.why)
	end
	e.pp, e.why = score(e, rule, new, rules)
	put(new, e, e.pp, e.why)
	local gained, rewritten = e.pp, false
	for i = pos, #events do
		local ev = events[i]
		local old = finite(ev.pp) and ev.pp > 0 and mathFloor(ev.pp) or 0
		local pp, changed = rescore(ev, rules.Rule(ev.rv, ev.r), new, frozenUntil, rules, touched)
		gained, rewritten = gained + pp - old, rewritten or changed
	end
	return new, gained, rewritten
end
