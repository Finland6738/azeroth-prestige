-- Ledger: the append-only list of Prestige events of the character (SPEC-01 §9.7.13, SPEC-02 §8.1, §8.2, §8.4, SPEC-04
-- §10.1, §10.3, §10.5, §10.7, §10.8, SPEC-05 §11.2, ADR 0003). Lua 5.1. New in Azeroth Prestige.
--
-- This file is the door: it reads the client, writes the saved data, emits the events of the bus and keeps what stays in
-- memory. How points are counted is in the pure parts, loaded before it, which know only what they are given:
--   Events.lua      the id, the keys, the day and the category of an event, and the order of the ledger
--   Windows.lua     the points of an event, with the diminishing returns, the limits and the caps of its window
--   Compaction.lua  which events go to compact, and what compact says
--   Index.lua       what is known of all the events at once: who may enter, where they go, the full recount
--   Digest.lua      what the network tells of the ledger
--
-- The saved data is AzerothPrestigeCharDB (Core/Config/): ledger, compact, oneTime, points, peak, rv. Its table can be
-- replaced during a session (Config:SetAsideFormer, Config:PutHistory), so nothing here keeps it: each function asks Config
-- for it, and the index says of which table it is. Only Record (for the trackers), Append and Start read the client, through ns.Compat, ns.Clock
-- (the server time, the realm's date, the player's level) and ns.Boost (the context fields pl and gmx and the anti-boost
-- verdict, SPEC-02 §8.6).
--
-- What stays in memory (`state`, rebuilt from the saved data at Start, after a /reload too):
--   db, index     the saved table the index was made from, and the index (Index.lua)
--   blocks, digest, summary   what the network reads, kept until it changes (M4.5); `revision` says when, `levels` when only
--              a trust level or a witness did (M4.6): the digest has neither
--
-- Points never go down (SPEC-04 §10.6 point 6): a recompute that finds less than the saved value keeps the saved
-- value and logs it. The only exception is Ledger:ClearSim (/azp sim clear, development builds only, SPEC-11 Q22). The
-- peaks of before the first SIM event are kept in the CharDB's `dev` table: ClearSim and the network need the true ones.
local _, ns = ...
local Ledger = {}
ns.Ledger, ns.modules = Ledger, ns.modules or {}
ns.modules.Ledger = Ledger

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local mathFloor, concat, tsort = math.floor, table.concat, table.sort
local Events, Windows, Compaction, Index, Digest = ns.LedgerEvents, ns.LedgerWindows, ns.LedgerCompaction, ns.LedgerIndex,
	ns.LedgerDigest

local DAY = Events.DAY
Ledger.BUCKET = Events.BUCKET
Ledger.HORIZON = 30 * DAY          -- §10.3: older events go to compact; a new event older than this is "STALE"
Ledger.MAX_EVENTS = 5000           -- §10.3: past this, the oldest events go to compact too
Ledger.KEEP = 8 * DAY              -- §10.3: the events of the last 8 days are never compacted (DR and caps)
Ledger.COMPACT_DELAY = 10          -- §10.3, SPEC-01 §17: the first compaction, seconds after the login
Ledger.COMPACT_EVERY = DAY         -- then once a day of play

local epoch = ns.Values.IsEpoch

local function note(level, fmt, ...)
	local Log = ns.Log
	if Log and Log[level] then Log[level]("Ledger", fmt, ...) end
end

local function emit(event, ...)
	if ns.Bus then ns.Bus:Emit(event, ...) end
end

local copy = ns.Values.Copy

local epochNow = ns.Clock.Epoch

local function charDB() return ns.Config and ns.Config:Char() end
local function readOnly() return ns.Config ~= nil and ns.Config:IsReadOnly("char") end

-- The parts of Events.lua that others ask here (SPEC-04 §10.5): what they do is written there.
Ledger.EventId, Ledger.Subject, Ledger.Key = Events.EventId, Events.Subject, Events.Key
Ledger.DayIndex, Ledger.WeekIndex, Ledger.CategoryOf = Events.DayIndex, Events.WeekIndex, Events.CategoryOf
local categoryOf = Events.CategoryOf

---------------------------------------------------------------------------------------------------------------------
-- What stays in memory
---------------------------------------------------------------------------------------------------------------------
local function noBlocks() return { days = {} } end

local state = { db = nil, index = Index.Build({}, {}), blocks = noBlocks(), revision = 0, levels = 0 }
Ledger.rejected = {}     -- reason -> count, this session
Ledger.lowered = {}      -- the categories the last recompute found lower than saved (kept)
Ledger.lastCompact = nil -- { at, moved }

-- The ledger changed: on this UTC day, or only in a part that is in no day (nil).
local function touch(day)
	state.revision = state.revision + 1
	state.digest, state.summary = nil, nil
	if day then state.blocks.days[day] = nil end
end

-- An event of this UTC day went to compact: for the blocks only, the index that is made again after it does the rest.
local function forget(day) state.blocks.days[day], state.blocks.aggregates = nil, nil end

local function setIndex(db, index)
	if state.db ~= db then state.blocks = noBlocks() end
	state.db, state.index = db, index
	touch()
end

local function buildIndex(db) setIndex(db, Index.Build(db.ledger, db.compact, ns.Ruleset)) end

local function ensureIndex(db)
	if state.db ~= db then buildIndex(db) end
end

-- The events of `kept` instead of those of the ledger, in the same table: it is the saved one.
local function refill(ledger, kept)
	for i = #ledger, 1, -1 do ledger[i] = nil end
	for i, ev in ipairs(kept) do ledger[i] = ev end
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

-- Before the first SIM event: the peaks that are true.
local function rememberPeaks(db)
	local dev = type(db.dev) == "table" and db.dev or {}   -- Commands/Export.lua keeps something there too
	if dev.peak ~= nil then return end
	for _, ev in ipairs(db.ledger) do if ev.src == "SIM" then return end end
	dev.peak = copy(db.peak)
	db.dev = dev
end

-- The saved points after a recompute, from the totals of the index: a category that comes out lower keeps the saved value
-- (logged, Ledger.lowered) unless `allowLower`. Then the peaks, and LEDGER_RECOMPUTED when something changed here or `changed`,
-- or when somebody else changed it (`always`).
local function settle(db, t, changed, allowLower, always)
	local changes = {}
	Ledger.lowered = {}
	for _, cat in ipairs(ns.Ladder.CATEGORIES) do
		local old, new = db.points[cat] or 0, state.index.totals[cat]
		if new < old and not allowLower then
			Ledger.lowered[#Ledger.lowered + 1] = cat
			note("Warn", "recompute: %s would go from %d to %d PP, the saved value stays", cat, old, new)
		elseif new ~= old then
			db.points[cat] = new
			changes[#changes + 1] = { cat, old, new }
		end
	end
	if allowLower then
		for cat, step in pairs(Digest.TruePeaks(db.points, db.peak, db.dev)) do db.peak[cat] = step end
	end
	for _, change in ipairs(changes) do emit("POINTS_CHANGED", change[1], change[2], change[3]) end
	local rose = promote(db, t)
	touch()   -- as in `append`
	local points = copy(db.points)
	-- Only when something changed: a login with nothing to fix stays quiet.
	if changed or #changes > 0 or rose or allowLower or always then emit("LEDGER_RECOMPUTED", copy(points)) end
	return points
end

---------------------------------------------------------------------------------------------------------------------
-- Append and Record
---------------------------------------------------------------------------------------------------------------------
-- Adds a complete event; returns the stored event, or nil and the reason.
local function append(ev, now)
	local db = charDB()
	if not db then return reject("NOT_LOADED", ev) end
	if readOnly() then return reject("READONLY", ev) end
	local ok, why = ns.Config.ValidateEvent(ev)
	if not ok then return reject("BAD_EVENT", ev, why) end
	now = epoch(now) and now or epochNow()
	ensureIndex(db)

	local e = copy(ev)
	e.rv = e.rv or ns.Ruleset.Current() or 1
	e.tl = e.tl or 1
	if e.c == nil then e.c = {} end
	if e.src == "SIM" then e.tl = 0 end            -- Q22: never trusted, never sent
	local rule = ns.Ruleset.Rule(e.rv, e.r)

	local refusal, onceKey, again = Index.Refusal(state.index, db.oneTime, e, rule, now, Ledger.HORIZON)
	if refusal then return reject(refusal, e) end
	if rule and rule.family and not epoch(e.c.dy) then e.c.dy = Events.DayOf(e) end

	-- The points by the chain. Only a void decided when the event was added is kept; any other pp or why sent with
	-- the event is computed again (a total is never trusted, ADR 0003).
	e.why = e.why and Windows.IsVoid(e.why) and e.why or nil
	e.pp = nil
	if e.src == "SIM" then rememberPeaks(db) end
	local cat, late, rewritten = Index.Add(state.index, db.ledger, e, rule, ns.Ruleset, Ledger.KEEP, touch)
	-- consumed even when voided (Q13)
	if again then state.index.repeats[onceKey] = true elseif onceKey then db.oneTime[onceKey] = e.t end
	db.rv = ns.Ruleset.Current() or e.rv
	touch(Events.DayOf(e))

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

-- For the trackers: builds the event and adds it. t = opts.t or the server time, rv = Ruleset.Current(); c.pl = the
-- player's level and c.gmx = the group's highest level (Domain/Boost/, §8.6.3) unless given, c.gmx = c.pl for a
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
	local now = epochNow()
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
	if rule and rule.family and ctx.dy == nil then ctx.dy = Events.RealmDay(t, now, ns.Compat.Time.RealmDate()) end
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
-- Recomputes the points from compact and the ledger, in (t, id) order, with the chain of every event and its own rv.
-- The events up to KEEP after the newest compacted one keep their stored pp (their windows may have lost events to
-- the compaction), and so do those whose ruleset or rule this version does not know; the others get their pp and why
-- again. A duplicate id, or a second event of a consumed one-time key, goes to char.bad. A category that comes out lower
-- than saved keeps the saved value (logged, Ledger.lowered), unless opts.allowLower (Ledger:ClearSim only). Peaks only
-- rise, with PROMOTION. LEDGER_RECOMPUTED only when something changed, and with opts.always in any case: the saved data is
-- another one, and may have all it needs already (Domain/Backup/Backup.lua). In read-only mode nothing is written: the points
-- are only returned. Returns a copy of them.
function Ledger:Recompute(opts)
	local db = charDB()
	if not db then return nil, "NOT_LOADED" end
	opts = type(opts) == "table" and opts or {}
	local ro = readOnly()
	local now = epochNow()
	local ledger = db.ledger
	if not ro then Events.Sort(ledger) end
	local save = not ro and { oneTime = db.oneTime, touched = touch, aside = function(why, ev)
		if ns.Config.SetAside then ns.Config.SetAside(db, "ledger", why, ev, now) end
	end } or nil
	local index, kept, removed, rewritten, unknown = Index.Recount(ledger, db.compact, ns.Ruleset, Ledger.KEEP, save)
	if ro then return index.totals end

	if removed > 0 then
		refill(ledger, kept)
		note("Warn", "recompute: %d duplicate event(s) set aside in char.bad", removed)
	end
	if rewritten > 0 then note("Info", "recompute: %d event(s) scored again", rewritten) end
	if unknown > 0 then note("Warn", "recompute: %d event(s) of a ruleset or rule unknown to this version", unknown) end
	setIndex(db, index)
	return settle(db, now, removed > 0 or rewritten > 0, opts.allowLower, opts.always)
end

---------------------------------------------------------------------------------------------------------------------
-- Compaction (SPEC-04 §10.3)
---------------------------------------------------------------------------------------------------------------------
-- Moves the old events into compact (Compaction.Move says which). The totals do not change.
-- Returns the number of events moved (0 and "READONLY" | "NOT_LOADED" when nothing can be written).
function Ledger:Compact(now)
	local db = charDB()
	if not db then return 0, "NOT_LOADED" end
	if readOnly() then return 0, "READONLY" end
	now = epoch(now) and now or epochNow()
	ensureIndex(db)
	local ledger = db.ledger
	Events.Sort(ledger)
	local kept, moved = Compaction.Move(ledger, db.compact, now, Ledger, forget)
	Ledger.lastCompact = { at = now, moved = moved }
	if moved == 0 then return 0 end
	refill(ledger, kept)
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
			local rule = ns.Ruleset.Rule(ev.rv, ev.r)
			if rule and rule.once then db.oneTime[Ledger.Key(ev.r, ev.k)] = nil end
		else
			kept[#kept + 1] = ev
		end
	end
	refill(db.ledger, kept)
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
	local t = Events.RepeatOf(subject)
	if not t then return false end
	ensureIndex(db)
	local index = state.index
	return index.repeats[key] == true or (index.watermark ~= nil and t <= index.watermark)
end

-- The summaries of the compacted events, in key order: { ruleId, cat, n, pp, t1, t2 } (a copy). A summary with
-- values that are not numbers, or of an unknown category, is left out.
function Ledger:Aggregates()
	local db = charDB()
	return Compaction.List(db and db.compact or {})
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

-- The events within `seconds` of the time t, the oldest first. They are the saved ones: read them, never change them.
function Ledger:Near(t, seconds)
	local db = charDB()
	local ledger = db and db.ledger or {}
	if db then ensureIndex(db) end
	local i = Events.FirstFrom(ledger, t - seconds) - 1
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

local entriesOrZero = ns.Values.EntriesOrZero

function Ledger:Size()
	local db = charDB() or {}
	return { events = #(db.ledger or {}), compact = entriesOrZero(db.compact), oneTime = entriesOrZero(db.oneTime), bad = #(db.bad or {}) }
end

---------------------------------------------------------------------------------------------------------------------
-- For the network (M4.5, SPEC-04 §10.8)
---------------------------------------------------------------------------------------------------------------------
-- Digest and Summary read the whole ledger, thousands of events. With `yield`, the one of a job of azeroth-lib's Jobs, they
-- call it between two pieces of work, and start again when the ledger changed meanwhile, or its saved table is another one; what
-- was finished stays.
Ledger.PIECE = 100       -- lines hashed, or events looked at, in one piece of work
Ledger.RECENT = 40       -- events of Summary().recent
Ledger.CONFIRMED = 100   -- and of Summary().confirmed

-- A function that gives way, and true when the ledger has changed since it was made, or is not that of the index any more.
local function pauseOf(yield)
	local revision = state.revision
	return function()
		if yield then yield() end
		return state.revision ~= revision or state.db ~= charDB()
	end
end

-- The digest of the ledger, { n, h }: whether two profiles come from the same one (Digest.lua says what is in it). A new event
-- hashes its day again and nothing else. nil without the bit library.
function Ledger:Digest(yield)
	while true do
		local db = charDB()
		if not db then return nil end
		ensureIndex(db)
		local digest = state.digest or Digest.Of(db.ledger, db.compact, state.blocks, Ledger.PIECE, pauseOf(yield))
		if digest then
			state.digest = digest
			return digest.h and copy(digest) or nil
		end
	end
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
	while true do
		local db = charDB()
		if not db then return nil end
		ensureIndex(db)
		local levels = state.levels
		local summary = state.summary or Digest.Summary(db, ns.Attestation, Ledger, pauseOf(yield))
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
	local watermark = state.index.watermark
	if watermark then
		lines[#lines + 1] = ("Compacted up to %d day(s) ago"):format(mathFloor((epochNow() - watermark) / DAY))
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
function Ledger:ScheduleCompaction(now)
	local Timers, db = ns.Timers, charDB()
	if not Timers or not db or readOnly() then return nil end
	Timers:Cancel("ledger")
	if #db.ledger == 0 then return nil end
	now = epoch(now) and now or epochNow()
	local delay = Compaction.IsDue(db.ledger, now, Ledger) and Ledger.COMPACT_DELAY or Ledger.COMPACT_EVERY
	return Timers:After(delay, function()
		local t = epochNow()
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
	self:ScheduleCompaction(epochNow())
	return true
end

-- True after the recompute of the login: before it the points may be those of another version of the addon.
function Ledger:IsRecounted() return state.recounted == true end

ns.OnEnable(function() Ledger:Start() end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Ledger", function() return Ledger:DebugLines() end)
end
