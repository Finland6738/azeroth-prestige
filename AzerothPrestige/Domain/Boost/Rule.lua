-- The anti-boost, its rule (SPEC-02 §8.6, SPEC-01 §9.7.14, SPEC-11 Q12, Q13, Q25): which level counts as far above, how long a
-- help lasts, and which events it voids. Lua 5.1. New in Azeroth Prestige.
--
-- A player carried by someone at least 10 levels higher earns nothing while it lasts, in every category. The state
-- BOOSTED is a list of time spans, each with the trigger that opened it:
--   G    a member of the party or raid is 10+ levels higher (or "??", level -1): open while that member stays
--   A1   an out-of-group player 10+ levels higher, in combat, targets your target or you
--   A2   your target is attacking an out-of-group player 10+ levels higher
--   A3   a helpful aura from an out-of-group player 10+ levels higher, applied in combat or in the 60 s before it
--   A4   a trade that gave you items or gold from a player 10+ levels higher: that trade event only, no span
-- A1-A3 keep the state for ASSIST_WINDOW seconds after the last signal (Q12). Near the level cap nobody can be 10 levels
-- above: the rule is off from 9 levels below it (51 with the cap of 60).
--
-- Pure: it knows only the state, the event, the levels and the time it is given. No game, no clock, no settings, no saved
-- data that it looks for by itself (tools/check_layers.py lets it name azeroth-lib's Safe and nothing else;
-- Tests/test_boost_parts.lua). Other players repeat it on the events they receive (A19), so it must not be able to read this
-- client: what depends on it, the level where the rule ends with the cap of this game, comes as the argument `limit`, and
-- ViolatesG takes none: its limit is MAX_LEVEL, the same on every client. Secret values are skipped, never read (they come in
-- only through hand-made input: Compat already turns them into nil).
--
-- `ns.Boost` (Boost.lua) is the door: who asks for a verdict or for the state asks there.
local _, ns = ...
local Rule = {}
ns.BoostRule, ns.modules = Rule, ns.modules or {}
ns.modules.BoostRule = Rule

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, tonumber = type, pairs, ipairs, tonumber
local mathFloor, huge, tsort, tableRemove = math.floor, math.huge, table.sort, table.remove

Rule.LEVEL_GAP = 10          -- §8.6: "at least 10 levels higher"
Rule.ASSIST_WINDOW = 60      -- Q12: seconds after the last out-of-group signal
Rule.MAX_LEVEL = 50          -- the level cap 60 minus the gap: from 51 the rule is off. Fixed: every client must agree
Rule.HORIZON = 86400         -- SPEC-04 §10.1: closed spans older than a day are dropped at login
Rule.MAX_SPANS = 200         -- and never more than these (the newest stay)
Rule.MAX_FLAGS = 200         -- quest and reputation flags kept at most (the oldest go first)
Rule.TRIGGERS = { "G", "A1", "A2", "A3", "A4" }   -- the order of priority when more than one holds

local RANK = {}
for i, g in ipairs(Rule.TRIGGERS) do RANK[g] = i end
local ASSIST = { A1 = true, A2 = true, A3 = true }

-- Not Values.Finite: this one refuses a secret value first.
local function readableFinite(v) return not Safe.IsSecret(v) and type(v) == "number" and v == v and v > -huge and v < huge end
Rule.IsReadable = readableFinite

-- A level as the client gives it: a whole number 1..1000, or -1 ("??", far above). nil for anything else.
local function levelOf(v)
	if not readableFinite(v) then return nil end
	if v == -1 then return -1 end
	if v >= 1 and v <= 1000 then return mathFloor(v) end
	return nil
end

-- The player's own level: 1..1000, never -1.
local function playerLevelOf(v)
	local l = levelOf(v)
	if l and l >= 1 then return l end
	return nil
end
Rule.PlayerLevel = playerLevelOf

local function isBoostWhy(why)
	return not Safe.IsSecret(why) and type(why) == "string" and why:find("^BOOST:%w+$") ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- The state and the levels
---------------------------------------------------------------------------------------------------------------------
-- A fresh state: the shape of AzerothPrestigeCharDB.boost (SPEC-04 §10.1).
--   spans  { { a = start, b = end (nil while open), g = trigger }, ... } in the order they opened; a span covers the
--          seconds a <= t < b, so an assist signal at t covers t .. t + 59 and a G span closed at t no longer covers t
--   quests { [questID] = { t = time, g = trigger } }   an objective advanced while BOOSTED
--   reps   { [factionID] = { t = time, g = trigger } } reputation gained while BOOSTED
function Rule.New()
	return { spans = {}, quests = {}, reps = {} }
end

local function validState(state)
	return type(state) == "table" and type(state.spans) == "table" and type(state.quests) == "table"
		and type(state.reps) == "table"
end
Rule.IsState = validState

local function validSpan(s)
	return type(s) == "table" and readableFinite(s.a) and RANK[s.g] ~= nil and (s.b == nil or (readableFinite(s.b) and s.b >= s.a))
end

-- true when the level `other` counts as 10+ levels above the player's level `pl`: other >= pl + 10, or -1 ("??").
-- Always false when pl is unknown or above `limit`, the last level where the rule is on (MAX_LEVEL without it).
function Rule.IsFarAbove(pl, other, limit)
	pl, other = playerLevelOf(pl), levelOf(other)
	if not pl or not other or pl > (limit or Rule.MAX_LEVEL) then return false end
	return other == -1 or other >= pl + Rule.LEVEL_GAP
end

-- Trigger G: a member level (a list, false for an unknown one) counts as 10+ above pl. Never above `limit`.
function Rule.GroupTrigger(pl, levels, limit)
	if Safe.IsSecret(levels) or type(levels) ~= "table" then return false end
	for _, v in ipairs(levels) do
		if Rule.IsFarAbove(pl, v, limit) then return true end
	end
	return false
end

-- The context fields of an event (§8.6.3): pl, and gmx = the highest level of the group with the player in it (pl
-- alone outside a group, -1 when a member is "??"). Unknown members are left out.
function Rule.ContextFields(pl, levels)
	local p = playerLevelOf(pl)
	local gmx = p
	if not Safe.IsSecret(levels) and type(levels) == "table" then
		for _, v in ipairs(levels) do
			local l = levelOf(v)
			if l == -1 then
				gmx = -1
			elseif l and gmx ~= -1 and (gmx == nil or l > gmx) then
				gmx = l
			end
		end
	end
	return p, gmx
end

---------------------------------------------------------------------------------------------------------------------
-- What the others look for (A19)
---------------------------------------------------------------------------------------------------------------------
-- true when an event's context breaks G: pl <= MAX_LEVEL and gmx >= pl + 10 or -1. What a peer recomputes (A19): only
-- the context decides, never something read from this client, or two clients would disagree on the same event.
function Rule.ViolatesG(c)
	if Safe.IsSecret(c) or type(c) ~= "table" then return false end
	return Rule.IsFarAbove(c.pl, c.gmx)
end

-- The ids of the events that count points (pp > 0, no why) while their context breaks G: a profile with any is
-- Flagged by the peers (§8.6.3, A19; the trust levels arrive with SPEC-05 in M4/M5). Backfill events are exempt.
function Rule.Violations(events)
	local out = {}
	if Safe.IsSecret(events) or type(events) ~= "table" then return out end
	for _, ev in ipairs(events) do
		if type(ev) == "table" and ev.src ~= "BF" and ev.why == nil and readableFinite(ev.pp) and ev.pp > 0
			and Rule.ViolatesG(ev.c) then
			out[#out + 1] = ev.id
		end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- The spans
---------------------------------------------------------------------------------------------------------------------
-- Keeps the spans list within MAX_SPANS (the newest stay).
local function addSpan(state, s)
	local spans = state.spans
	spans[#spans + 1] = s
	while #spans > Rule.MAX_SPANS do tableRemove(spans, 1) end
	return s
end

-- The newest span of a trigger, or nil.
local function lastSpan(state, trigger)
	local spans = state.spans
	for i = #spans, 1, -1 do
		local s = spans[i]
		if validSpan(s) and s.g == trigger then return s end
	end
	return nil
end
Rule.LastSpan = lastSpan

-- A1, A2, A3: BOOSTED from now for ASSIST_WINDOW seconds; a signal while the trigger's window is open extends it.
-- Returns true when the state took the signal.
function Rule.Signal(state, trigger, now)
	if not validState(state) or not ASSIST[trigger] or not readableFinite(now) then return false end
	local b = now + Rule.ASSIST_WINDOW
	local s = lastSpan(state, trigger)
	if s and s.b and s.b > now and s.a <= now then
		if b > s.b then s.b = b end
	else
		addSpan(state, { a = now, b = b, g = trigger })
	end
	return true
end

-- G: opens a span when `on` and none is open, closes the open one (b = now) when not.
function Rule.SetGroup(state, on, now)
	if not validState(state) or not readableFinite(now) then return false end
	local s = lastSpan(state, "G")
	local open = s ~= nil and s.b == nil
	if on and not open then
		addSpan(state, { a = now, g = "G" })
	elseif not on and open then
		s.b = now >= s.a and now or s.a
	end
	return true
end

-- Ends every span still running at `now` (the player reached level 51: never BOOSTED again).
function Rule.EndAll(state, now)
	if not validState(state) or not readableFinite(now) then return end
	for _, s in ipairs(state.spans) do
		if validSpan(s) and (s.b == nil or s.b > now) then s.b = now >= s.a and now or s.a end
	end
end

-- Whether a span touched the interval [from, to] (a span covers a <= t < b), and the trigger of highest priority.
function Rule.WasBoosted(state, from, to)
	if not validState(state) or not readableFinite(from) then return false, nil end
	if not readableFinite(to) or to < from then to = from end
	local best
	for _, s in ipairs(state.spans) do
		if validSpan(s) and s.a <= to and (s.b == nil or s.b > from) and (not best or RANK[s.g] < RANK[best]) then
			best = s.g
		end
	end
	return best ~= nil, best
end

function Rule.IsBoosted(state, now)
	return Rule.WasBoosted(state, now, now)
end

-- The latest end of the assist spans running at `now`; nil when G holds (it ends with the roster) or none runs.
function Rule.NextExpiry(state, now)
	local last
	for _, s in ipairs(state.spans) do
		if validSpan(s) and s.a <= now and (s.b == nil or s.b > now) then
			if s.b == nil then return nil end
			if not last or s.b > last then last = s.b end
		end
	end
	return last
end

---------------------------------------------------------------------------------------------------------------------
-- The flags
---------------------------------------------------------------------------------------------------------------------
-- Marks a quest (or a faction) as advanced while BOOSTED, once: the first trigger stays.
local function flag(map, id, now, trigger)
	if type(map) ~= "table" or not readableFinite(id) or not readableFinite(now) or not RANK[trigger] then return false end
	if type(map[id]) ~= "table" then map[id] = { t = now, g = trigger } end
	return true
end

function Rule.FlagQuest(state, questID, now, trigger)
	return validState(state) and flag(state.quests, questID, now, trigger)
end

function Rule.FlagRep(state, factionID, now, trigger)
	return validState(state) and flag(state.reps, factionID, now, trigger)
end

local function flagWhy(map, id)
	local f = readableFinite(id) and type(map) == "table" and map[id] or nil
	if type(f) == "table" and RANK[f.g] then return "BOOST:" .. f.g end
	return nil
end
Rule.FlagWhy = flagWhy

---------------------------------------------------------------------------------------------------------------------
-- The verdict, and the pruning
---------------------------------------------------------------------------------------------------------------------
-- The questID of an event: span.quest, else the contextKey "q:<id>" or "qr:<id>@<t>" (SPEC-03 §7.11).
local function questOf(ev, span)
	if readableFinite(span.quest) then return span.quest end
	local k = not Safe.IsSecret(ev.k) and type(ev.k) == "string" and ev.k or ""
	return tonumber(k:match("^qr?:(%d+)"))
end
Rule.QuestOf = questOf

-- The verdict of §8.6.2 for an event `ev` = { t, c, k, src } of `rule`, by rule.boost:
--   instant    BOOSTED at ev.t
--   encounter  BOOSTED at any moment of [span.from, span.to] (ENCOUNTER_START .. ENCOUNTER_END), else at ev.t
--   run        span.bossVoid is the "BOOST:*" of a boss of the run, else BOOSTED at ev.t
--   quest      BOOSTED at the turn-in, or an objective of the quest advanced while BOOSTED (state.quests)
--   rep        BOOSTED at ev.t, or reputation with span.faction gained while BOOSTED (state.reps)
-- Before the kind: the event's own context breaks G ("BOOST:G"), for the others (ViolatesG, so no counted event ever
-- breaks it) or with this client's `limit`; and span.giver, the level of who gave you items or gold in a trade, is 10+
-- above ("BOOST:A4"). A player above the limit (MAX_LEVEL without it) and a backfill event (src "BF": no way to know,
-- §8.6.3) are never voided by the state. Returns "BOOST:<trigger>" or nil.
function Rule.Verdict(state, rule, ev, span, limit)
	if type(rule) ~= "table" or type(ev) ~= "table" or Safe.IsSecret(ev) or ev.src == "BF" then return nil end
	span = (not Safe.IsSecret(span) and type(span) == "table") and span or {}
	local c = (not Safe.IsSecret(ev.c) and type(ev.c) == "table") and ev.c or {}
	local pl = playerLevelOf(c.pl)
	if Rule.ViolatesG(c) or Rule.IsFarAbove(pl, c.gmx, limit) then return "BOOST:G" end
	if pl and pl > (limit or Rule.MAX_LEVEL) then return nil end
	if span.giver ~= nil and Rule.IsFarAbove(pl, span.giver, limit) then return "BOOST:A4" end
	if not validState(state) then return nil end

	local t = ev.t
	local function at(from, to)
		local yes, g = Rule.WasBoosted(state, from, to)
		return yes and ("BOOST:" .. g) or nil
	end
	local kind = rule.boost or "instant"
	if kind == "encounter" then
		local from, to = span.from, span.to
		if readableFinite(from) then
			if not readableFinite(to) or to < from then to = readableFinite(t) and t >= from and t or from end
			return at(from, to)
		end
		return at(t, t)
	elseif kind == "run" then
		if isBoostWhy(span.bossVoid) then return span.bossVoid end
		return at(t, t)
	elseif kind == "quest" then
		return at(t, t) or flagWhy(state.quests, questOf(ev, span))
	elseif kind == "rep" then
		return at(t, t) or flagWhy(state.reps, span.faction)
	end
	return at(t, t)
end

-- Drops what is not valid or too old (at login): closed spans that ended before now - HORIZON, any span past
-- MAX_SPANS, bad flags and flags past MAX_FLAGS (the oldest go). Returns how many entries went.
function Rule.Prune(state, now)
	if not validState(state) or not readableFinite(now) then return 0 end
	local dropped, kept = 0, {}
	for _, s in ipairs(state.spans) do
		if validSpan(s) and (s.b == nil or s.b >= now - Rule.HORIZON) then kept[#kept + 1] = s
		else dropped = dropped + 1 end
	end
	while #kept > Rule.MAX_SPANS do tableRemove(kept, 1) dropped = dropped + 1 end
	for i = #state.spans, 1, -1 do state.spans[i] = nil end
	for i, s in ipairs(kept) do state.spans[i] = s end
	for _, map in ipairs({ state.quests, state.reps }) do
		local ids = {}
		for id, f in pairs(map) do
			if readableFinite(id) and type(f) == "table" and readableFinite(f.t) and RANK[f.g] then ids[#ids + 1] = id
			else map[id] = nil dropped = dropped + 1 end
		end
		if #ids > Rule.MAX_FLAGS then
			tsort(ids, function(x, y) return map[x].t < map[y].t end)
			for i = 1, #ids - Rule.MAX_FLAGS do map[ids[i]] = nil dropped = dropped + 1 end
		end
	end
	return dropped
end
