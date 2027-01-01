-- Ledger: the append-only list of Prestige events of the character, with idempotent ids, the one-time keys, the
-- day and week windows of the limited families, the compaction, the full recompute, the peaks that never go down,
-- the promotions, and for the network the digest and the summary (SPEC-01 §9.7.13, SPEC-02 §8.1, §8.2, §8.4, SPEC-04
-- §10.1, §10.3, §10.5, §10.7, §10.8, SPEC-05 §11.2, ADR 0003). Lua 5.1. New in Azeroth Prestige.
--
-- The saved data is AzerothPrestigeCharDB (Core/Config.lua): ledger, compact, oneTime, points, peak, rv. The core is
-- pure: the functions take the time as an argument and never call the game. Only Record (for the trackers) and
-- Start read the client, through ns.Compat (the server time, the realm's date, the player's level) and ns.Boost (the
-- context fields pl and gmx and the anti-boost verdict, SPEC-02 §8.6).
--
-- What stays in memory (rebuilt from the saved data at Start, after a /reload too):
--   ids        the eventIds of the ledger (duplicates are dropped: "DUP")
--   counters   per rule and window: the counted events, the PP counted and the events per subject (DR, perKey,
--              maxCount, cap of SPEC-04 §10.7 step 5 and 6), and the window's events in the order of the ledger
--   totals     per category, the PP that compact and the ledger give: what a full recompute finds
--   repeats    the one-time keys of the turn-ins of repeatable quests that are in the ledger: their subject has the
--              time in it, so they are not saved in oneTime
--   watermark  the time of the newest compacted event: an event at or before it could be a compacted duplicate,
--              so it is refused ("STALE"), and the recompute keeps the stored pp of the events up to KEEP after it,
--              whose windows may have lost events to the compaction
--   days, aggregates, digest, summary   what the network reads, kept until it changes (M4.5); `revision` says when,
--              `levels` when only a trust level or a witness did (M4.6): the digest has neither
--
-- Points never go down (SPEC-04 §10.6 point 6): a recompute that finds less than the saved value keeps the saved
-- value and logs it. The only exception is Ledger:ClearSim (/azp sim clear, development builds only, SPEC-11 Q22). The
-- peaks of before the first SIM event are kept in the CharDB's `dev` table: ClearSim and the network need the true ones.
local _, ns = ...
local Ledger = {}
ns.Ledger, ns.modules = Ledger, ns.modules or {}
ns.modules.Ledger = Ledger

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local mathFloor, mathMax, mathMin, huge = math.floor, math.max, math.min, math.huge
local concat, tsort, tinsertAt = table.concat, table.sort, table.insert

local DAY = 86400
Ledger.BUCKET = 60                 -- §8.4: the time bucket of the eventId, in seconds
Ledger.HORIZON = 30 * DAY          -- §10.3: older events go to compact; a new event older than this is "STALE"
Ledger.MAX_EVENTS = 5000           -- §10.3: past this, the oldest events go to compact too
Ledger.KEEP = 8 * DAY              -- §10.3: the events of the last 8 days are never compacted (DR and caps)
Ledger.COMPACT_DELAY = 10          -- §10.3, SPEC-01 §17: the first compaction, seconds after the login
Ledger.COMPACT_EVERY = DAY         -- then once a day of play

-- Reasons a void decided when the event was added (anti-boost, anti-alt): the chain keeps them (§10.7 step 3).
local function isVoid(why)
	return why == "ALT" or (type(why) == "string" and why:find("^BOOST:") ~= nil)
end

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end
local function epoch(v) return finite(v) and v >= 0 and v == mathFloor(v) end

local function note(level, fmt, ...)
	local Log = ns.Log
	if Log and Log[level] then Log[level]("Ledger", fmt, ...) end
end

local function emit(event, ...)
	if ns.Bus then ns.Bus:Emit(event, ...) end
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end

local function serverNow()
	local t = ns.Compat and ns.Compat.Time.Server()
	return epoch(t) and t or 0
end

local function charDB() return ns.Config and ns.Config:Char() end
local function readOnly() return ns.Config ~= nil and ns.Config:IsReadOnly("char") end

local CATEGORY = {}
for _, cat in ipairs(ns.Ladder.CATEGORIES) do CATEGORY[cat] = true end

---------------------------------------------------------------------------------------------------------------------
-- Pure helpers (SPEC-04 §10.5)
---------------------------------------------------------------------------------------------------------------------
-- The eventId: the first 16 hex characters of SHA-256(charKey \31 ruleId \31 k \31 bucket), bucket = floor(t / 60),
-- or "*" for a one-time rule. nil when a part is missing or the client cannot hash.
function Ledger.EventId(charKey, ruleId, k, t, once)
	if type(charKey) ~= "string" or charKey == "" or type(ruleId) ~= "string" or ruleId == "" then return nil end
	if k ~= nil and type(k) ~= "string" then return nil end
	local bucket = "*"
	if not once then
		if not finite(t) then return nil end
		bucket = tostring(mathFloor(t / Ledger.BUCKET))
	end
	return ns.Hash.Short(concat({ charKey, ruleId, k or "", bucket }, "\31"), 16)
end

-- The subject of a contextKey: the part before "#" (the occurrence). "" for nil.
function Ledger.Subject(k)
	if type(k) ~= "string" then return "" end
	return (k:match("^([^#]*)"))
end

-- The key of the oneTime set and of the DR, and of compact but for a repeat: "ruleId:subject".
function Ledger.Key(ruleId, k)
	return tostring(ruleId) .. ":" .. Ledger.Subject(k)
end

-- A one-time subject that ends with "@<time>" can come again at another time: a turn-in of a repeatable quest
-- ("qr:812@1764200000", SPEC-03 §7.4). Returns the time and the subject without it, or nil.
local function repeatOf(k)
	local what, t = Ledger.Subject(k):match("^(.+)@(%d+)$")
	if t then return tonumber(t), what end
end

-- The key of an event in compact: all the repeats of a subject share one.
local function aggregateKey(ev)
	local _, what = repeatOf(ev.k)
	return Ledger.Key(ev.r, what or ev.k)
end

-- Days since 1970-01-01 of a date { year, month, day } (days from civil, proleptic Gregorian). nil for a bad date.
function Ledger.DayIndex(date)
	if type(date) ~= "table" then return nil end
	local y, m, d = date.year, date.month, date.day
	if not (epoch(y) and epoch(m) and epoch(d)) or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
	if m <= 2 then y = y - 1 end
	local era = mathFloor(y / 400)
	local yoe = y - era * 400
	local mp = (m + 9) % 12
	local doy = mathFloor((153 * mp + 2) / 5) + d - 1
	local doe = yoe * 365 + mathFloor(yoe / 4) - mathFloor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

-- The week of a day index, weeks starting on Monday (SPEC-11 Q23). Day 0 (1970-01-01) was a Thursday, so the week
-- of day 4 (Monday 1970-01-05) is 1.
function Ledger.WeekIndex(dy)
	if not finite(dy) then return nil end
	return mathFloor((mathFloor(dy) + 3) / 7)
end

-- The category of a ruleId: its prefix (Ruleset.Validate makes every id start with its category).
local function categoryOf(ruleId)
	local cat = type(ruleId) == "string" and ruleId:match("^(%u+)_") or nil
	return CATEGORY[cat] and cat or nil
end
Ledger.CategoryOf = categoryOf

-- The order of the ledger: (t, id).
local function before(a, b)
	if a.t ~= b.t then return a.t < b.t end
	return a.id < b.id
end

---------------------------------------------------------------------------------------------------------------------
-- The chain of SPEC-04 §10.7 with the windows
---------------------------------------------------------------------------------------------------------------------
local state = { db = nil, ids = {}, counters = {}, totals = {}, repeats = {}, watermark = nil, revision = 0, levels = 0,
	days = {} }
Ledger.rejected = {}     -- reason -> count, this session
Ledger.lowered = {}      -- the categories the last recompute found lower than saved (kept)
Ledger.lastCompact = nil -- { at, moved }

-- The ledger changed: on this UTC day, or only in a part that is in no day (nil).
local function touch(day)
	state.revision = state.revision + 1
	state.digest, state.summary = nil, nil
	if day then state.days[day] = nil end
end

local function dayOf(ev) return mathFloor(ev.t / DAY) end

local constants = {}     -- rv -> { dr, gap }
local function constantsOf(rv)
	local k = constants[rv]
	if not k then
		local Ruleset = ns.Ruleset
		k = { dr = Ruleset.Constant(rv, "DR"), gap = Ruleset.Constant(rv, "LOW_LEVEL_GAP") }
		constants[rv] = k
	end
	return k
end

local function ruleOf(ev) return ns.Ruleset.Rule(ev.rv, ev.r) end

-- The window counter key of an event of a limited family, or nil: "ruleId|window|index". The index is c.dy for a
-- day window, Ledger.WeekIndex(c.dy) for a week window; an event without a valid c.dy uses its UTC day.
local function windowKey(ev, rule)
	if not rule or not rule.family or (rule.window ~= "day" and rule.window ~= "week") then return nil end
	local dy = type(ev.c) == "table" and ev.c.dy or nil
	if not epoch(dy) then dy = mathFloor(ev.t / DAY) end
	local index = rule.window == "week" and Ledger.WeekIndex(dy) or dy
	return ev.r .. "|" .. rule.window .. "|" .. index
end

local function newCounter() return { counted = 0, used = 0, keys = {}, events = {} } end

-- The counter of the window `key` in `counters`, made when missing; nil outside every window.
local function counterOf(counters, key)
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
	if not counter or why ~= nil then return end
	local subject = Ledger.Subject(k)
	counter.counted = counter.counted + 1
	counter.used = counter.used + (finite(pp) and pp or 0)
	counter.keys[subject] = (counter.keys[subject] or 0) + 1
end

-- What Scoring.EventPoints is told of one event: one table for all of them, filled again each time (#127).
local scoring = {}

-- pp and why of an event by the chain, given the counter of its window (nil outside the limited families). A void
-- decided when the event was added cannot be decided again, so no reason of the ruleset replaces it.
local function score(ev, rule, counter)
	local raw, why = ns.Ruleset.Points(ev.rv, ev.r, ev.c)
	local void = isVoid(ev.why) and ev.why or nil
	if why then return 0, void or why end
	local k = constantsOf(ev.rv)
	local s = scoring
	s.voidWhy, s.dr, s.gap = void, k.dr, k.gap
	s.occurrence = counter and 1 + (counter.keys[Ledger.Subject(ev.k)] or 0) or nil
	s.counted = counter and counter.counted or nil
	s.capUsed = counter and counter.used or nil
	return ns.Scoring.EventPoints(rule, raw, ev.c, s)
end

-- Scores a saved event again and counts it in its window. The stored pp and why stay when this version does not know the
-- event's ruleset or rule (a version that knows it gave them), and up to `frozenUntil`: the window may have lost events
-- to the compaction. Returns pp, and whether the event was written again (never with `ro`).
local function rescore(ev, rule, counter, frozenUntil, ro)
	local pp, why = ev.pp, ev.why
	local unknown = not rule and finite(pp)
	if not unknown and not (frozenUntil and ev.t <= frozenUntil) then pp, why = score(ev, rule, counter) end
	pp = finite(pp) and pp > 0 and mathFloor(pp) or 0
	local changed = not ro and (pp ~= ev.pp or why ~= ev.why)
	if changed then
		ev.pp, ev.why = pp, why
		touch(dayOf(ev))
	end
	if counter then
		count(counter, ev.k, pp, why)
		counter.events[#counter.events + 1] = ev
	end
	return pp, changed
end

-- Sorts the ledger by (t, id) when it is not sorted (data edited by hand, an old file). Returns true when sorted now.
local function ensureSorted(ledger)
	for i = 2, #ledger do
		if before(ledger[i], ledger[i - 1]) then
			tsort(ledger, before)
			return true
		end
	end
	return false
end

-- The newest compacted time (the watermark), from compact's t2.
local function watermarkOf(db)
	local w
	for _, agg in pairs(db.compact) do
		if type(agg) == "table" and finite(agg.t2) and (not w or agg.t2 > w) then w = agg.t2 end
	end
	return w
end

local function frozenOf(watermark) return watermark and (watermark + Ledger.KEEP) or nil end

-- The PP of compact per category.
local function compactTotals(db)
	local totals = {}
	for _, cat in ipairs(ns.Ladder.CATEGORIES) do totals[cat] = 0 end
	for key, agg in pairs(db.compact) do
		local cat = categoryOf(type(key) == "string" and key:match("^([^:]+)") or nil)
		if cat and type(agg) == "table" and finite(agg.pp) and agg.pp > 0 then
			totals[cat] = totals[cat] + mathFloor(agg.pp)
		end
	end
	return totals
end

local function setIndex(db, ids, counters, totals, repeats, watermark)
	if state.db ~= db then state.days, state.aggregates = {}, nil end
	state.db, state.ids, state.counters, state.totals, state.repeats = db, ids, counters, totals, repeats
	state.watermark = watermark
	touch()
end

-- The in-memory indexes from the saved data, without scoring (the stored pp and why count as they are).
local function buildIndex(db)
	ensureSorted(db.ledger)
	local ids, counters, totals, repeats = {}, {}, compactTotals(db), {}
	for _, ev in ipairs(db.ledger) do
		ids[ev.id] = true
		local rule = ruleOf(ev)
		local counter = counterOf(counters, windowKey(ev, rule))
		if counter then
			count(counter, ev.k, ev.pp, ev.why)
			counter.events[#counter.events + 1] = ev
		end
		if rule and rule.once and repeatOf(ev.k) then repeats[Ledger.Key(ev.r, ev.k)] = true end
		local cat = rule and rule.cat or categoryOf(ev.r)
		if cat and finite(ev.pp) and ev.pp > 0 then totals[cat] = totals[cat] + mathFloor(ev.pp) end
	end
	setIndex(db, ids, counters, totals, repeats, watermarkOf(db))
end

local function ensureIndex(db)
	if state.db ~= db then buildIndex(db) end
end

---------------------------------------------------------------------------------------------------------------------
-- Points, peaks and promotions
---------------------------------------------------------------------------------------------------------------------
-- Raises the peaks to the steps of the current points; emits PROMOTION(cat, fromStep, toStep, t, src) for every
-- category that rose (in the order of Ladder.CATEGORIES), then for the Global. `only` limits the categories looked at
-- to the one that changed; src = "BF" when an event of the backfill made it rise (the celebrations of M3 skip it).
-- Returns true when a peak rose.
local function promote(db, t, only, src)
	local Ladder, Scoring = ns.Ladder, ns.Scoring
	local rose = false
	for _, cat in ipairs(only and { only } or Ladder.CATEGORIES) do
		local step = Ladder.StepOf(db.points[cat] or 0) or 1
		local from = db.peak[cat] or 1
		if step > from then
			db.peak[cat] = step
			rose = true
			emit("PROMOTION", cat, from, step, t, src)
		end
	end
	local gp = Scoring.GlobalPrestige(db.points)
	local step = Ladder.StepOf(gp, true) or 1
	local from = db.peak.GP or 1
	if step > from then
		db.peak.GP = step
		rose = true
		emit("PROMOTION", "GP", from, step, t, src)
	end
	return rose
end

local function reject(reason, ev, detail)
	Ledger.rejected[reason] = (Ledger.rejected[reason] or 0) + 1
	local ruleId = type(ev) == "table" and type(ev.r) == "string" and ev.r or nil
	note(reason == "BAD_EVENT" and "Warn" or "Debug", "event refused: %s %s%s", reason, tostring(ruleId),
		detail and (" (" .. detail .. ")") or "")
	emit("LEDGER_REJECTED", reason, ruleId)
	return nil, reason
end

-- The peaks without the SIM events: what they were before the first one (absent in the data of an older build), or the
-- steps of the points without them when those are higher.
local function truePeaks(db, points)
	local Ladder = ns.Ladder
	local before = type(db.dev) == "table" and type(db.dev.peak) == "table" and db.dev.peak or {}
	local out = {}
	for _, cat in ipairs(Ladder.CATEGORIES) do out[cat] = Ladder.StepOf(points[cat]) or 1 end
	out.GP = Ladder.StepOf(ns.Scoring.GlobalPrestige(points), true) or 1
	for cat, step in pairs(out) do
		local was = before[cat]
		if epoch(was) and was > step then out[cat] = was end
		-- never above the saved one: nobody can have a rank that they do not see
		if finite(db.peak[cat]) and out[cat] > db.peak[cat] then out[cat] = db.peak[cat] end
	end
	return out
end

-- Before the first SIM event: the peaks that are true.
local function rememberPeaks(db)
	local dev = type(db.dev) == "table" and db.dev or {}   -- Core/Export.lua keeps something there too
	if dev.peak ~= nil then return end
	for _, ev in ipairs(db.ledger) do if ev.src == "SIM" then return end end
	dev.peak = copy(db.peak)
	db.dev = dev
end

-- The saved points after a recompute, from state.totals: a category that comes out lower keeps the saved value (logged,
-- Ledger.lowered) unless `allowLower`. Then the peaks, and LEDGER_RECOMPUTED when something changed here or `changed`.
local function settle(db, t, changed, allowLower)
	local changes = {}
	Ledger.lowered = {}
	for _, cat in ipairs(ns.Ladder.CATEGORIES) do
		local old, new = db.points[cat] or 0, state.totals[cat]
		if new < old and not allowLower then
			Ledger.lowered[#Ledger.lowered + 1] = cat
			note("Warn", "recompute: %s would go from %d to %d PP, the saved value stays", cat, old, new)
		elseif new ~= old then
			db.points[cat] = new
			changes[#changes + 1] = { cat, old, new }
		end
	end
	if allowLower then
		for cat, step in pairs(truePeaks(db, db.points)) do db.peak[cat] = step end
	end
	for _, change in ipairs(changes) do emit("POINTS_CHANGED", change[1], change[2], change[3]) end
	local rose = promote(db, t)
	touch()   -- as in `append`
	local points = copy(db.points)
	-- Only when something changed: a login with nothing to fix stays quiet.
	if changed or #changes > 0 or rose or allowLower then emit("LEDGER_RECOMPUTED", copy(points)) end
	return points
end

---------------------------------------------------------------------------------------------------------------------
-- Append and Record
---------------------------------------------------------------------------------------------------------------------
-- The position of `ev` in the sorted ledger, or in the events of a window (binary search on (t, id)).
local function position(ledger, ev)
	local lo, hi = 1, #ledger + 1
	while lo < hi do
		local mid = mathFloor((lo + hi) / 2)
		if before(ledger[mid], ev) then lo = mid + 1 else hi = mid end
	end
	return lo
end

-- Puts `e` before later events of its window `key`. Their DR, limits and cap change, and nothing else in the ledger does:
-- only they are scored again, with the result of a full recompute. Returns true when one of them was written again.
local function insertInWindow(e, rule, key)
	local events = state.counters[key].events
	local pos = position(events, e)
	local counter = newCounter()
	for i = 1, pos - 1 do
		local ev = events[i]
		count(counter, ev.k, ev.pp, ev.why)
		counter.events[i] = ev
	end
	e.pp, e.why = score(e, rule, counter)
	count(counter, e.k, e.pp, e.why)
	counter.events[pos] = e
	local frozen, cat = frozenOf(state.watermark), rule.cat
	local total, rewritten = state.totals[cat] + e.pp, false
	for i = pos, #events do
		local ev = events[i]
		local old = finite(ev.pp) and ev.pp > 0 and mathFloor(ev.pp) or 0
		local pp, changed = rescore(ev, ruleOf(ev), counter, frozen)
		total, rewritten = total + pp - old, rewritten or changed
	end
	state.counters[key], state.totals[cat] = counter, total
	return rewritten
end

-- Adds a complete event; returns the stored event, or nil and the reason.
local function append(ev, now)
	local db = charDB()
	if not db then return reject("NOT_LOADED", ev) end
	if readOnly() then return reject("READONLY", ev) end
	local ok, why = ns.Config.ValidateEvent(ev)
	if not ok then return reject("BAD_EVENT", ev, why) end
	now = epoch(now) and now or serverNow()
	ensureIndex(db)

	local e = copy(ev)
	e.rv = e.rv or ns.Ruleset.Current() or 1
	e.tl = e.tl or 1
	if e.c == nil then e.c = {} end
	if e.src == "SIM" then e.tl = 0 end            -- Q22: never trusted, never sent
	local rule = ns.Ruleset.Rule(e.rv, e.r)

	if state.ids[e.id] then return reject("DUP", e) end
	local onceKey = rule and rule.once and Ledger.Key(e.r, e.k) or nil
	if onceKey and (db.oneTime[onceKey] ~= nil or state.repeats[onceKey]) then return reject("ONCE", e) end
	-- A repeat is not in oneTime: once it is compacted, its own time says that it may have been counted.
	local again = onceKey and repeatOf(e.k)
	local backfill = e.src == "BF" and onceKey and not again and rule.backfill
	if not backfill and (e.t < now - Ledger.HORIZON
		or (state.watermark and mathMin(e.t, again or e.t) <= state.watermark)) then
		return reject("STALE", e)
	end
	if rule and rule.family and not epoch(e.c.dy) then e.c.dy = mathFloor(e.t / DAY) end

	-- The points by the chain. Only a void decided when the event was added is kept; any other pp or why sent with
	-- the event is computed again (a total is never trusted, ADR 0003).
	e.why = isVoid(e.why) and e.why or nil
	e.pp = nil
	local ledger = db.ledger
	if e.src == "SIM" then rememberPeaks(db) end
	local key = windowKey(e, rule)
	local counter = counterOf(state.counters, key)
	local last = counter and counter.events[#counter.events]
	local late = last ~= nil and not before(last, e)   -- there are later events in its window
	local cat = rule and rule.cat or categoryOf(e.r)
	local rewritten
	if late then
		rewritten = insertInWindow(e, rule, key)
	else
		e.pp, e.why = score(e, rule, counter)
		if counter then
			count(counter, e.k, e.pp, e.why)
			counter.events[#counter.events + 1] = e
		end
		if cat then state.totals[cat] = state.totals[cat] + e.pp end
	end
	tinsertAt(ledger, position(ledger, e), e)
	state.ids[e.id] = true
	-- consumed even when voided (Q13)
	if again then state.repeats[onceKey] = true elseif onceKey then db.oneTime[onceKey] = e.t end
	db.rv = ns.Ruleset.Current() or e.rv
	touch(dayOf(e))

	if ns.Timers and not ns.Timers:Waiting("ledger") then Ledger:ScheduleCompaction(now) end
	emit("LEDGER_APPENDED", e)
	if late then
		-- The later events of the window may have lost more than this one gives (an early and cheap sale takes the full
		-- value from a dear one): then the saved total stays and the event adds nothing. Accepted (SPEC-04 §10.8).
		settle(db, e.t, rewritten)
	else
		-- Outside every window, or after all the events of its own: no other event's DR or cap changes, so the points just
		-- add up, wherever the event is in the ledger (the backfill adds thousands of one-time events in the same second,
		-- in the order of their ids; an event of the future stays the last one, issue 99).
		if cat and e.pp > 0 then
			local old = db.points[cat] or 0
			db.points[cat] = old + e.pp
			emit("POINTS_CHANGED", cat, old, db.points[cat])
			promote(db, e.t, cat, e.src == "BF" and "BF" or nil)
		end
	end
	touch()   -- a listener of these events may have read a summary with the event and without its points or its rank
	return e
end

-- Adds a complete event (tests, backfill, SPEC-01 §9.7.13). Returns true, or false and the reason: "DUP" | "ONCE" |
-- "READONLY" | "STALE" | "BAD_EVENT" | "NOT_LOADED". `now` (optional) is the server time, for the horizon.
function Ledger:Append(ev, now)
	local stored, reason = append(ev, now)
	if not stored then return false, reason end
	return true
end

-- The realm's day index of the time t: today's index from the realm's calendar, and the whole days from the realm's last
-- midnight to t (#101). That midnight is now less the realm's time of day; the seconds are those of now, because a realm is
-- whole minutes away from UTC. Without a readable hour the days between now and t are those of UTC.
local function realmDay(t, now)
	local date = ns.Compat.Time.RealmDate()
	local today = Ledger.DayIndex(date)
	if not today then return mathFloor(t / DAY) end
	local midnight = mathFloor(now / DAY) * DAY
	if date.hour then midnight = now - (date.hour * 3600 + date.minute * 60 + now % 60) end
	return today + mathFloor((t - midnight) / DAY)
end

-- For the trackers: builds the event and adds it. t = opts.t or the server time, rv = Ruleset.Current(); c.pl = the
-- player's level and c.gmx = the group's highest level (Domain/Boost.lua, §8.6.3) unless given, c.gmx = c.pl for a
-- backfill event (src "BF"); c.dy for a rule with a window. why = opts.why for an anti-boost verdict ("BOOST:*") the
-- tracker decided, else the verdict of Boost:Judge on the current state (§8.6.2; never for backfill), else "ALT" when
-- the counterpart c.o is one of the account's characters (§8.5). opts = { t, tl (default 1, §11.2), w, src, why, span }
-- where span tells Boost what the rule's kind needs: { from, to } of an encounter, bossVoid of a run, quest, faction,
-- giver (the level of a trade partner who gave you something, A4). Returns the stored event, or nil and the reason
-- (those of Append, "NO_CHARKEY", "NO_HASH").
function Ledger:Record(ruleId, k, c, opts)
	opts = type(opts) == "table" and opts or {}
	if readOnly() then return reject("READONLY", { r = ruleId }) end
	local charKey = ns.Config and ns.Config:MyCharKey()
	if not charKey then return reject("NO_CHARKEY", { r = ruleId }) end
	local now = serverNow()
	local t = epoch(opts.t) and opts.t or now
	local rv = ns.Ruleset.Current() or 1
	local rule = ns.Ruleset.Rule(rv, ruleId)
	local ctx = type(c) == "table" and copy(c) or {}
	local Boost = ns.Boost
	local backfill = opts.src == "BF"
	if ctx.pl == nil then ctx.pl = ns.Compat.Player.Level() end
	if ctx.gmx == nil then
		ctx.gmx = ctx.pl
		if Boost and not backfill then ctx.gmx = Boost:Context(ctx.pl).gmx end
	end
	if rule and rule.family and ctx.dy == nil then ctx.dy = realmDay(t, now) end
	local why
	if type(opts.why) == "string" and opts.why:find("^BOOST:%w+$") then why = opts.why end
	if not why and Boost and not backfill and rule then
		why = Boost:Judge(rule, { t = t, k = k, c = ctx, src = opts.src }, opts.span)
	end
	if not why and rule and rule.counterpart and type(ctx.o) == "string" and ns.Config:IsMyChar(ctx.o) then
		why = "ALT"
	end
	local id = Ledger.EventId(charKey, ruleId, k, t, rule and rule.once)
	if not id then return reject("NO_HASH", { r = ruleId }) end
	return append({ id = id, t = t, r = ruleId, k = k, c = ctx, rv = rv, tl = opts.tl or 1, w = opts.w, why = why,
		src = opts.src }, now)
end

---------------------------------------------------------------------------------------------------------------------
-- Recompute (SPEC-04 §10.6 point 6, §10.7)
---------------------------------------------------------------------------------------------------------------------
local function setAside(db, why, ev, now)
	if ns.Config.SetAside then ns.Config.SetAside(db, "ledger", why, ev, now) end
end

-- Recomputes the points from compact and the ledger, in (t, id) order, with the chain of every event and its own rv.
-- The events up to KEEP after the newest compacted one keep their stored pp (their windows may have lost events to
-- the compaction), and so do those whose ruleset or rule this version does not know; the others get their pp and why
-- again. A duplicate id, or a second event of a consumed one-time key, goes to char.bad. A category that comes out lower than saved keeps the saved value (logged, Ledger.lowered),
-- unless opts.allowLower (Ledger:ClearSim only). Peaks only rise, with PROMOTION. LEDGER_RECOMPUTED only when
-- something changed. In read-only mode nothing is written: the points are only returned. Returns a copy of them.
function Ledger:Recompute(opts)
	local db = charDB()
	if not db then return nil, "NOT_LOADED" end
	opts = type(opts) == "table" and opts or {}
	local ro = readOnly()
	local now = serverNow()
	local ledger = db.ledger
	if not ro then ensureSorted(ledger) end

	local totals = compactTotals(db)
	local watermark = watermarkOf(db)
	local frozen = frozenOf(watermark)
	local ids, counters, onceSeen, repeats, kept, removed, rewritten, unknown = {}, {}, {}, {}, {}, 0, 0, 0
	for _, ev in ipairs(ledger) do
		local rule = ruleOf(ev)
		local onceKey = rule and rule.once and Ledger.Key(ev.r, ev.k) or nil
		if ids[ev.id] or (onceKey and onceSeen[onceKey]) then
			removed = removed + 1
			if not ro then
				setAside(db, ids[ev.id] and "DUP" or "ONCE", ev, now)
				touch(dayOf(ev))
			end
		else
			ids[ev.id] = true
			if onceKey then onceSeen[onceKey] = true end
			local pp, changed = rescore(ev, rule, counterOf(counters, windowKey(ev, rule)), frozen, ro)
			if changed then rewritten = rewritten + 1 end
			if not rule then unknown = unknown + 1 end
			local cat = rule and rule.cat or categoryOf(ev.r)
			if cat then totals[cat] = totals[cat] + pp end
			kept[#kept + 1] = ev
			if onceKey and repeatOf(ev.k) then
				repeats[onceKey] = true
			elseif onceKey and not ro and db.oneTime[onceKey] == nil then
				db.oneTime[onceKey] = ev.t
			end
		end
	end
	if ro then return totals end

	if removed > 0 then
		for i = #ledger, 1, -1 do ledger[i] = nil end
		for i, ev in ipairs(kept) do ledger[i] = ev end
		note("Warn", "recompute: %d duplicate event(s) set aside in char.bad", removed)
	end
	if rewritten > 0 then note("Info", "recompute: %d event(s) scored again", rewritten) end
	if unknown > 0 then note("Warn", "recompute: %d event(s) of a ruleset or rule unknown to this version", unknown) end
	setIndex(db, ids, counters, totals, repeats, watermark)
	return settle(db, now, removed > 0 or rewritten > 0, opts.allowLower)
end

---------------------------------------------------------------------------------------------------------------------
-- Compaction (SPEC-04 §10.3)
---------------------------------------------------------------------------------------------------------------------
-- Moves into compact the events older than HORIZON and, while more than MAX_EVENTS remain, the oldest ones, never
-- those of the last KEEP. SIM events are never compacted (Ledger:ClearSim must find them, Q22). Each moved event adds
-- n = 1, its pp, its pp to pv when tl >= 2, and widens t1 / t2 of its "ruleId:subject"; the turn-ins of a repeatable quest
-- share the one of the quest ("ADV_QUEST:qr:812"). The totals do not change.
-- Returns the number of events moved (0 and "READONLY" | "NOT_LOADED" when nothing can be written).
function Ledger:Compact(now)
	local db = charDB()
	if not db then return 0, "NOT_LOADED" end
	if readOnly() then return 0, "READONLY" end
	now = epoch(now) and now or serverNow()
	ensureIndex(db)
	local ledger = db.ledger
	ensureSorted(ledger)
	local old, recent = now - Ledger.HORIZON, now - Ledger.KEEP
	local excess = #ledger - Ledger.MAX_EVENTS
	local kept, moved = {}, 0
	for _, ev in ipairs(ledger) do
		local move = ev.src ~= "SIM" and (ev.t < old or (excess > 0 and ev.t < recent))
		if move then
			local key = aggregateKey(ev)
			local agg = db.compact[key]
			if type(agg) ~= "table" then
				agg = { n = 0, pp = 0, pv = 0, t1 = ev.t, t2 = ev.t }
				db.compact[key] = agg
			end
			local pp = finite(ev.pp) and ev.pp or 0
			agg.n = agg.n + 1
			agg.pp = agg.pp + pp
			if (ev.tl or 1) >= 2 then agg.pv = (agg.pv or 0) + pp end
			if not finite(agg.t1) or ev.t < agg.t1 then agg.t1 = ev.t end
			if not finite(agg.t2) or ev.t > agg.t2 then agg.t2 = ev.t end
			moved = moved + 1
			excess = excess - 1
			state.days[dayOf(ev)], state.aggregates = nil, nil
		else
			kept[#kept + 1] = ev
		end
	end
	Ledger.lastCompact = { at = now, moved = moved }
	if moved == 0 then return 0 end
	for i = #ledger, 1, -1 do ledger[i] = nil end
	for i, ev in ipairs(kept) do ledger[i] = ev end
	buildIndex(db)
	note("Info", "compacted %d event(s), %d left", moved, #ledger)
	emit("LEDGER_COMPACTED", moved)
	return moved
end

---------------------------------------------------------------------------------------------------------------------
-- SIM events (SPEC-11 Q22)
---------------------------------------------------------------------------------------------------------------------
-- Development builds only (/azp sim clear, M1.10): removes the SIM events, frees the one-time keys they consumed and
-- recomputes. The one case where points and peaks may go down, to what they would be without those events. Returns the
-- number removed, or nil and "NOT_DEV" | "READONLY" | "NOT_LOADED".
function Ledger:ClearSim()
	if not (ns.Config and ns.Config.DEV) then return nil, "NOT_DEV" end
	local db = charDB()
	if not db then return nil, "NOT_LOADED" end
	if readOnly() then return nil, "READONLY" end
	local kept, removed = {}, 0
	for _, ev in ipairs(db.ledger) do
		if ev.src == "SIM" then
			removed = removed + 1
			local rule = ruleOf(ev)
			if rule and rule.once then db.oneTime[Ledger.Key(ev.r, ev.k)] = nil end
		else
			kept[#kept + 1] = ev
		end
	end
	for i = #db.ledger, 1, -1 do db.ledger[i] = nil end
	for i, ev in ipairs(kept) do db.ledger[i] = ev end
	self:Recompute({ allowLower = true })
	if type(db.dev) == "table" then db.dev.peak = nil end
	note("Info", "removed %d SIM event(s)", removed)
	return removed
end

---------------------------------------------------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------------------------------------------------
function Ledger:Points()
	local db = charDB()
	return copy(db and db.points or {})
end

function Ledger:Peak()
	local db = charDB()
	return copy(db and db.peak or {})
end

function Ledger:GP()
	local db = charDB()
	return ns.Scoring.GlobalPrestige(db and db.points or {})
end

-- true when the one-time key ruleId:subject is consumed. A repeat is when it is in the ledger, or so old that it may have
-- been compacted.
function Ledger:IsConsumed(ruleId, subject)
	local db = charDB()
	if not db then return false end
	local key = tostring(ruleId) .. ":" .. tostring(subject or "")
	if db.oneTime[key] ~= nil then return true end
	local t = repeatOf(subject)
	if not t then return false end
	ensureIndex(db)
	return state.repeats[key] == true or (state.watermark ~= nil and t <= state.watermark)
end

-- The summaries of the compacted events, in key order: { ruleId, cat, n, pp, t1, t2 } (a copy). A summary with
-- values that are not numbers, or of an unknown category, is left out.
function Ledger:Aggregates()
	local db = charDB()
	local keys, out = {}, {}
	local compact = db and db.compact or {}
	for key in pairs(compact) do
		if type(key) == "string" then keys[#keys + 1] = key end
	end
	tsort(keys)
	for _, key in ipairs(keys) do
		local agg, ruleId = compact[key], key:match("^([^:]+)")
		local cat = categoryOf(ruleId)
		if cat and type(agg) == "table" and finite(agg.n) and finite(agg.pp) and finite(agg.t2) then
			out[#out + 1] = { ruleId = ruleId, cat = cat, n = agg.n, pp = agg.pp, t1 = agg.t1, t2 = agg.t2 }
		end
	end
	return out
end

-- The events from the newest; filter = { cat, ruleId, why } (each optional, exact match; why = false for counted).
function Ledger:Iterate(filter)
	local db = charDB()
	local ledger = db and db.ledger or {}
	filter = type(filter) == "table" and filter or {}
	local i = #ledger + 1
	return function()
		while true do
			i = i - 1
			local ev = ledger[i]
			if not ev then return nil end
			local ok = (filter.ruleId == nil or ev.r == filter.ruleId)
				and (filter.cat == nil or categoryOf(ev.r) == filter.cat)
				and (filter.why == nil or (filter.why == false and ev.why == nil) or ev.why == filter.why)
			if ok then return ev end
		end
	end
end

-- The first event at or after the time t.
local function firstFrom(ledger, t)
	local lo, hi = 1, #ledger + 1
	while lo < hi do
		local mid = mathFloor((lo + hi) / 2)
		if ledger[mid].t < t then lo = mid + 1 else hi = mid end
	end
	return lo
end

-- The events within `seconds` of the time t, the oldest first. They are the saved ones: read them, never change them.
function Ledger:Near(t, seconds)
	local db = charDB()
	local ledger = db and db.ledger or {}
	if db then ensureIndex(db) end
	local i = firstFrom(ledger, t - seconds) - 1
	return function()
		i = i + 1
		local ev = ledger[i]
		if ev and ev.t <= t + seconds then return ev end
	end
end

-- Writes a witness in a saved event, one of Near, and the trust level `tl` it rises to (nil: it stays where it is). Points,
-- ids and digest are the same; who decides is Domain/Attestation.lua (M4.6). Returns false when nothing can be written.
function Ledger:Confirm(ev, witness, tl)
	if not charDB() or readOnly() then return false end
	if type(ev.w) ~= "table" then ev.w = {} end
	ev.w[#ev.w + 1] = witness
	if tl then ev.tl = tl end
	state.levels, state.summary = state.levels + 1, nil
	return true
end

local function size(t)
	local n = 0
	if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
	return n
end

function Ledger:Size()
	local db = charDB() or {}
	return { events = #(db.ledger or {}), compact = size(db.compact), oneTime = size(db.oneTime), bad = #(db.bad or {}) }
end

---------------------------------------------------------------------------------------------------------------------
-- For the network (M4.5, SPEC-04 §10.8)
---------------------------------------------------------------------------------------------------------------------
-- Digest and Summary read the whole ledger, thousands of events. With `yield`, the one of a job of azeroth-lib's Jobs, they
-- call it between two pieces of work, and start again when the ledger changed meanwhile; what was finished stays.
Ledger.PIECE = 100       -- lines hashed, or events looked at, in one piece of work
Ledger.RECENT = 40       -- events of Summary().recent
Ledger.CONFIRMED = 100   -- and of Summary().confirmed

-- A function that gives way, and true when the ledger has changed since it was made.
local function pauseOf(yield)
	local revision = state.revision
	return function()
		if yield then yield() end
		return state.revision ~= revision
	end
end

-- Hash.Fast of lines joined by "\n", in pieces: add(line), and close() -> { n = lines, b = 8 hex digits }.
local function newBlock()
	local block = { n = 0, parts = {} }
	local function hash()
		if not block.parts[1] then return end
		block.h = ns.Hash.Fast((block.h and "\n" or "") .. concat(block.parts, "\n"), block.h)
		block.parts = {}
	end
	function block.add(line)
		block.n = block.n + 1
		block.parts[#block.parts + 1] = line
		if #block.parts < Ledger.PIECE then return false end
		hash()
		return true      -- a piece of work is done
	end
	function block.close()
		hash()
		local h = block.h or 0
		return { n = block.n, b = ("%04x%04x"):format(mathFloor(h / 65536), h % 65536) }
	end
	return block
end

-- The keys of compact, in one go: a table that may get new keys cannot be walked in pieces.
local function keysOf(compact)
	local keys, n = {}, 0
	for key in pairs(compact) do
		n = n + 1
		keys[n] = key
	end
	return keys, n
end

-- The same in order, nil when the ledger changed. In pieces too: one sort of 10 000 texts would be seen.
local function sortedKeys(compact, pause)
	local keys, count = keysOf(compact)
	local runs = {}
	for first = 1, mathMax(count, 1), Ledger.PIECE do
		local run = {}
		for i = first, mathMin(first + Ledger.PIECE - 1, count) do run[#run + 1] = keys[i] end
		tsort(run)
		runs[#runs + 1] = run
		if pause() then return nil end
	end
	while #runs > 1 do
		local merged = {}
		for i = 1, #runs, 2 do
			local a, b = runs[i], runs[i + 1]
			if b then
				local out, x, y = {}, 1, 1
				for n = 1, #a + #b do
					if b[y] == nil or (a[x] ~= nil and a[x] < b[y]) then out[n], x = a[x], x + 1
					else out[n], y = b[y], y + 1 end
					if n % Ledger.PIECE == 0 and pause() then return nil end
				end
				a = out
			end
			merged[#merged + 1] = a
		end
		runs = merged
	end
	return runs[1]
end

-- The blocks that are missing, then the last text; nil when the ledger changed meanwhile.
local function digestOf(db, pause)
	local ledger, days, lines, n = db.ledger, state.days, {}, 0
	local at = 1
	while ledger[at] do
		local day = dayOf(ledger[at])
		local block = days[day]
		local stop = firstFrom(ledger, (day + 1) * DAY)
		if not block then
			local new = newBlock()
			for i = at, stop - 1 do
				local ev = ledger[i]
				if ev.src ~= "SIM" and new.add(ev.id .. ":" .. tostring(ev.pp or 0)) and pause() then return nil end
			end
			block = new.close()
			days[day] = block
			if pause() then return nil end
		end
		if block.n > 0 then   -- a day of SIM events alone is not told
			n = n + block.n
			lines[#lines + 1] = ("%d:%d:%s"):format(day, block.n, block.b)
		end
		at = stop
	end
	local block = state.aggregates
	if not block then
		local keys = sortedKeys(db.compact, pause)
		if not keys then return nil end
		local new = newBlock()
		for _, key in ipairs(keys) do
			local agg = db.compact[key]
			if new.add(key .. ":" .. tostring(agg.n) .. ":" .. tostring(agg.pp)) and pause() then return nil end
		end
		block = new.close()
		state.aggregates = block
	end
	if block.n > 0 then lines[#lines + 1] = ("c:%d:%s"):format(block.n, block.b) end
	local h = ns.Hash.Short(concat(lines, "\n"), 16)
	return { n = n + block.n, h = h }
end

-- The digest of the ledger, { n, h }: whether two profiles come from the same one. n = the events plus the keys of compact;
-- h = Hash.Short (16 hex) of one line for each UTC day, "day:events:block", and "c:keys:block" for compact; a block is
-- Hash.Fast of its lines, "id:pp" in (t, id) order and "key:n:pp" in key order. A new event hashes its day again and
-- nothing else. SIM events never enter it (Q22). nil without the bit library.
function Ledger:Digest(yield)
	local db = charDB()
	if not db then return nil end
	while true do
		ensureIndex(db)
		local digest = state.digest or digestOf(db, pauseOf(yield))
		if digest then
			state.digest = digest
			return digest.h and copy(digest) or nil
		end
	end
end

local function whole(v) return finite(v) and v > 0 and mathFloor(v) or 0 end

local function summaryOf(db, pause)
	local out = { rules = {}, covered = {}, verified = {}, weeks = {}, recent = {}, confirmed = {}, points = {} }
	local sim, Attestation = {}, ns.Attestation
	for _, cat in ipairs(ns.Ladder.CATEGORIES) do out.covered[cat], out.verified[cat], sim[cat] = 0, 0, 0 end
	local function add(ruleId, cat, n, pp, pv)
		local r = out.rules[ruleId]
		if not r then
			r = { n = 0, pp = 0, pv = 0 }
			out.rules[ruleId] = r
		end
		r.n, r.pp, r.pv = r.n + n, r.pp + pp, r.pv + pv
		out.covered[cat], out.verified[cat] = out.covered[cat] + pp, out.verified[cat] + pv
	end
	local ledger = db.ledger
	for i = #ledger, 1, -1 do
		local ev = ledger[i]
		local cat, pp = categoryOf(ev.r), whole(ev.pp)
		if cat and ev.src == "SIM" then
			sim[cat] = sim[cat] + pp
		elseif cat and pp > 0 then
			local tl = Attestation.Level(ev)
			add(ev.r, cat, 1, pp, tl >= 2 and pp or 0)
			local c = type(ev.c) == "table" and ev.c or {}
			if ev.src ~= "BF" then
				local week = Ledger.WeekIndex(epoch(c.dy) and c.dy or dayOf(ev))
				out.weeks[week] = (out.weeks[week] or 0) + pp
			end
			if #out.recent < Ledger.RECENT then
				out.recent[#out.recent + 1] = { r = ev.r, dy = dayOf(ev), pp = pp, pl = c.pl, gmx = c.gmx, tl = tl }
			end
			if tl == 3 and type(ev.w) == "table" and #out.confirmed < Ledger.CONFIRMED then
				out.confirmed[#out.confirmed + 1] = ev
			end
		end
		if i % Ledger.PIECE == 0 and pause() then return nil end
	end
	local keys, n = keysOf(db.compact)
	if pause() then return nil end
	for i = 1, n do
		local key, agg = keys[i], db.compact[keys[i]]
		local ruleId = type(key) == "string" and key:match("^([^:]+)")
		local cat, pp = categoryOf(ruleId), type(agg) == "table" and whole(agg.pp) or 0
		if cat and pp > 0 then
			add(ruleId, cat, whole(agg.n), pp, Attestation.IsCorroborated(ruleId) and pp or mathMin(whole(agg.pv), pp))
		end
		if i % Ledger.PIECE == 0 and pause() then return nil end
	end
	for _, cat in ipairs(ns.Ladder.CATEGORIES) do out.points[cat] = mathMax(whole(db.points[cat]) - sim[cat], 0) end
	out.gp = ns.Scoring.GlobalPrestige(out.points)
	out.simulated = false
	for _, pp in pairs(sim) do out.simulated = out.simulated or pp > 0 end
	out.peak = out.simulated and truePeaks(db, out.points) or copy(db.peak)
	return out
end

-- What the network tells of the ledger, always without the SIM events (Q22):
--   points, gp, peak   those the player sees, less what the SIM events gave; simulated = true when they gave something
--   covered            the PP that events and aggregates explain, per category
--   verified           the part of it with trust level 2 or more (SPEC-05 §11.2)
--   rules              ruleId -> { n, pp, pv }: the events that gave points, those of compact too; pv is the verified part
--   weeks              week -> PP, of the events not imported and not compacted yet
--   recent             the newest RECENT events that gave points: { r, dy (UTC day), pp, pl, gmx, tl }
--   confirmed          the newest CONFIRMED events that gave points and have trust level 3: the saved ones, with their names
-- The tables are kept: read them, never change them.
function Ledger:Summary(yield)
	local db = charDB()
	if not db then return nil end
	while true do
		ensureIndex(db)
		local levels = state.levels
		local summary = state.summary or summaryOf(db, pauseOf(yield))
		if summary and state.levels == levels then
			state.summary = summary
			return summary
		end
	end
end

-- True while Digest and Summary have nothing to read again.
function Ledger:IsRead() return state.db == charDB() and state.digest ~= nil and state.summary ~= nil end

function Ledger:DebugLines()
	local db = charDB()
	if not db then return { "Ledger: not loaded" } end
	local sim = 0
	for _, ev in ipairs(db.ledger) do if ev.src == "SIM" then sim = sim + 1 end end
	local s = self:Size()
	local gp, n = self:GP()
	local lines = {
		("Events: %d (%d SIM), %d aggregate(s), %d one-time key(s), %d set aside"):format(s.events, sim, s.compact,
			s.oneTime, s.bad),
		("Global Prestige: %d (%d categories at Silver IV or above), peak step %d"):format(gp, n, db.peak.GP or 1),
	}
	local reasons = {}
	for reason, n in pairs(Ledger.rejected) do reasons[#reasons + 1] = reason .. " " .. n end
	tsort(reasons)
	lines[#lines + 1] = "Refused this session: " .. (#reasons > 0 and concat(reasons, ", ") or "none")
	if state.watermark then
		lines[#lines + 1] = ("Compacted up to %d day(s) ago"):format(mathFloor((serverNow() - state.watermark) / DAY))
	end
	if Ledger.lastCompact then
		lines[#lines + 1] = ("Last compaction: %d event(s) moved"):format(Ledger.lastCompact.moved)
	end
	if #Ledger.lowered > 0 then
		lines[#lines + 1] = "Recompute lower than saved (kept): " .. concat(Ledger.lowered, ", ")
	end
	return lines
end

---------------------------------------------------------------------------------------------------------------------
-- Start (PLAYER_LOGIN)
---------------------------------------------------------------------------------------------------------------------
-- The compaction timer (key "ledger"): COMPACT_DELAY seconds from now when there is something to compact, else a day
-- of play; none while the ledger is empty (an event arms it). After each run it is armed again.
local function compactable(db, now)
	local ledger = db.ledger
	local oldest
	for _, ev in ipairs(ledger) do
		if ev.src ~= "SIM" then oldest = ev break end
	end
	if not oldest then return false end
	return oldest.t < now - Ledger.HORIZON or (#ledger > Ledger.MAX_EVENTS and oldest.t < now - Ledger.KEEP)
end

function Ledger:ScheduleCompaction(now)
	local Timers, db = ns.Timers, charDB()
	if not Timers or not db or readOnly() then return nil end
	Timers:Cancel("ledger")
	if #db.ledger == 0 then return nil end
	now = epoch(now) and now or serverNow()
	local delay = compactable(db, now) and Ledger.COMPACT_DELAY or Ledger.COMPACT_EVERY
	return Timers:After(delay, function()
		local t = serverNow()
		Ledger:Compact(t)
		Ledger:ScheduleCompaction(t)
	end, "ledger")
end

-- Recomputes the points from the saved data, which builds the indexes too (#127), and arms the compaction. In read-only
-- mode nothing is scored again: the indexes come from the stored points, and only the order is put right, in memory.
function Ledger:Start()
	local db = charDB()
	if not db then return false end
	state.db = nil
	if readOnly() then buildIndex(db) else self:Recompute() end
	state.recounted = true
	self:ScheduleCompaction(serverNow())
	return true
end

-- True after the recompute of the login: before it the points may be those of another version of the addon.
function Ledger:IsRecounted() return state.recounted == true end

ns.OnEnable(function() Ledger:Start() end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Ledger", function() return Ledger:DebugLines() end)
end
