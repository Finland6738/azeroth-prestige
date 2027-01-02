-- Boost: the anti-boost rule (SPEC-01 §9.7.14, SPEC-02 §8.6, SPEC-04 §10.1, SPEC-11 Q12, Q13). Lua 5.1. New in
-- Azeroth Prestige.
--
-- A player carried by someone at least 10 levels higher earns nothing while it lasts, in every category. The state
-- BOOSTED is a list of time spans, each with the trigger that opened it:
--   G    a member of the party or raid is 10+ levels higher (or "??", level -1): open while that member stays
--   A1   an out-of-group player 10+ levels higher, in combat, targets your target or you (nameplate scan)
--   A2   your target is attacking an out-of-group player 10+ levels higher ("targettarget")
--   A3   a helpful aura from an out-of-group player 10+ levels higher, applied in combat or in the 60 s before it
--   A4   a trade that gave you items or gold from a player 10+ levels higher: that trade event only, no span
-- A1-A3 keep the state for ASSIST_WINDOW seconds after the last signal (Q12). A buff received out of combat sets
-- nothing by itself (A18). Near the level cap nobody can be 10 levels above: the rule is off from 9 levels below it (51
-- with the cap of 60). This client takes the cap from the game (live.limit, #120); the check the other players repeat on
-- an event, ViolatesG, has a fixed one (MAX_LEVEL), so its answer is the same on every client.
--
-- The core is pure: Boost.New, GroupTrigger, ContextFields, Signal, SetGroup, IsBoosted, WasBoosted, Verdict,
-- ViolatesG and Violations take the time as an argument and never call the game. Secret values are skipped, never
-- read (they come in only through hand-made input: Compat already turns them into nil). The adapter (Boost:Start and
-- the methods) reads the client only through ns.Compat and ns.Restrictions, scans with ns.Timers (2 Hz, only in
-- combat, outside instances and where the rule is on) and keeps its state in AzerothPrestigeCharDB.boost, so a /reload
-- or a logout does not end a window. Each change of (boosted, trigger) emits BOOST_CHANGED(boosted, trigger).
--
-- What is heavy is read seldom: the auras only where the rule is on (#77), the standings once for the UPDATE_FACTION
-- that come together (#96), and the quest log once for its own events (questLogChanged). What a module reads later must
-- still be judged by the state of its moment: BeforeChange calls it before the state changes. A group member whose level
-- is not known is looked at again a few times (#121).
--
-- Domain/Ledger/Ledger.lua asks Boost for the context fields c.pl and c.gmx of every event and for the verdict (why
-- "BOOST:G" .. "BOOST:A4") by the rule's kind (SPEC-02 §8.6.2). A voided one-time event stays consumed (Q13): the
-- Ledger marks its key in oneTime as for any other event.
local _, ns = ...
local Boost = {}
ns.Boost, ns.modules = Boost, ns.modules or {}
ns.modules.Boost = Boost

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, tostring, tonumber = type, pairs, ipairs, tostring, tonumber
local mathFloor, mathCeil, mathMax, huge = math.floor, math.ceil, math.max, math.huge
local concat, tsort, tableRemove = table.concat, table.sort, table.remove

Boost.LEVEL_GAP = 10          -- §8.6: "at least 10 levels higher"
Boost.ASSIST_WINDOW = 60      -- Q12: seconds after the last out-of-group signal
Boost.SCAN_HZ = 2             -- A1/A2 nameplate scan (SPEC-01 §17)
Boost.MAX_LEVEL = 50          -- the level cap 60 minus the gap: from 51 the rule is off. Fixed: every client must agree
Boost.LEVEL_WAIT = 5          -- seconds before the group is looked at again while a member's level is unknown
Boost.LEVEL_TRIES = 12        -- and how many times, for each change of the roster
Boost.REP_DELAY = 1           -- the standings are read once for the UPDATE_FACTION of this many seconds
Boost.QUEST_DELAY = 1         -- and so is the quest log for its events
Boost.HORIZON = 86400         -- SPEC-04 §10.1: closed spans older than a day are dropped at login
Boost.MAX_SPANS = 200         -- and never more than these (the newest stay)
Boost.MAX_FLAGS = 200         -- quest and reputation flags kept at most (the oldest go first)
Boost.TRIGGERS = { "G", "A1", "A2", "A3", "A4" }   -- the order of priority when more than one holds

local RANK = {}
for i, g in ipairs(Boost.TRIGGERS) do RANK[g] = i end
local ASSIST = { A1 = true, A2 = true, A3 = true }
local SCAN_TAG, EXPIRY_TAG, LEVELS_TAG = "boost.scan", "boost", "boost.levels"
local REP_TAG, QUEST_TAG = "boost.reputation", "boost.quests"

-- Not Values.Finite: this one refuses a secret value first.
local function readableFinite(v) return not Safe.IsSecret(v) and type(v) == "number" and v == v and v > -huge and v < huge end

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

local function isBoostWhy(why)
	return not Safe.IsSecret(why) and type(why) == "string" and why:find("^BOOST:%w+$") ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- Pure core
---------------------------------------------------------------------------------------------------------------------
-- A fresh state: the shape of AzerothPrestigeCharDB.boost (SPEC-04 §10.1).
--   spans  { { a = start, b = end (nil while open), g = trigger }, ... } in the order they opened; a span covers the
--          seconds a <= t < b, so an assist signal at t covers t .. t + 59 and a G span closed at t no longer covers t
--   quests { [questID] = { t = time, g = trigger } }   an objective advanced while BOOSTED
--   reps   { [factionID] = { t = time, g = trigger } } reputation gained while BOOSTED
function Boost.New()
	return { spans = {}, quests = {}, reps = {} }
end

local function validState(state)
	return type(state) == "table" and type(state.spans) == "table" and type(state.quests) == "table"
		and type(state.reps) == "table"
end

local function validSpan(s)
	return type(s) == "table" and readableFinite(s.a) and RANK[s.g] ~= nil and (s.b == nil or (readableFinite(s.b) and s.b >= s.a))
end

-- true when the level `other` counts as 10+ levels above the player's level `pl`: other >= pl + 10, or -1 ("??").
-- Always false when pl is unknown or above `limit`, the last level where the rule is on (MAX_LEVEL without it).
function Boost.IsFarAbove(pl, other, limit)
	pl, other = playerLevelOf(pl), levelOf(other)
	if not pl or not other or pl > (limit or Boost.MAX_LEVEL) then return false end
	return other == -1 or other >= pl + Boost.LEVEL_GAP
end

-- Trigger G: a member level (a list, false for an unknown one) counts as 10+ above pl. Never above `limit`.
function Boost.GroupTrigger(pl, levels, limit)
	if Safe.IsSecret(levels) or type(levels) ~= "table" then return false end
	for _, v in ipairs(levels) do
		if Boost.IsFarAbove(pl, v, limit) then return true end
	end
	return false
end

-- The context fields of an event (§8.6.3): pl, and gmx = the highest level of the group with the player in it (pl
-- alone outside a group, -1 when a member is "??"). Unknown members are left out.
function Boost.ContextFields(pl, levels)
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

-- true when an event's context breaks G: pl <= MAX_LEVEL and gmx >= pl + 10 or -1. What a peer recomputes (A19): only
-- the context decides, never something read from this client, or two clients would disagree on the same event.
function Boost.ViolatesG(c)
	if Safe.IsSecret(c) or type(c) ~= "table" then return false end
	return Boost.IsFarAbove(c.pl, c.gmx)
end

-- The ids of the events that count points (pp > 0, no why) while their context breaks G: a profile with any is
-- Flagged by the peers (§8.6.3, A19; the trust levels arrive with SPEC-05 in M4/M5). Backfill events are exempt.
function Boost.Violations(events)
	local out = {}
	if Safe.IsSecret(events) or type(events) ~= "table" then return out end
	for _, ev in ipairs(events) do
		if type(ev) == "table" and ev.src ~= "BF" and ev.why == nil and readableFinite(ev.pp) and ev.pp > 0
			and Boost.ViolatesG(ev.c) then
			out[#out + 1] = ev.id
		end
	end
	return out
end

-- Keeps the spans list within MAX_SPANS (the newest stay).
local function addSpan(state, s)
	local spans = state.spans
	spans[#spans + 1] = s
	while #spans > Boost.MAX_SPANS do tableRemove(spans, 1) end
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

-- A1, A2, A3: BOOSTED from now for ASSIST_WINDOW seconds; a signal while the trigger's window is open extends it.
-- Returns true when the state took the signal.
function Boost.Signal(state, trigger, now)
	if not validState(state) or not ASSIST[trigger] or not readableFinite(now) then return false end
	local b = now + Boost.ASSIST_WINDOW
	local s = lastSpan(state, trigger)
	if s and s.b and s.b > now and s.a <= now then
		if b > s.b then s.b = b end
	else
		addSpan(state, { a = now, b = b, g = trigger })
	end
	return true
end

-- G: opens a span when `on` and none is open, closes the open one (b = now) when not.
function Boost.SetGroup(state, on, now)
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
function Boost.EndAll(state, now)
	if not validState(state) or not readableFinite(now) then return end
	for _, s in ipairs(state.spans) do
		if validSpan(s) and (s.b == nil or s.b > now) then s.b = now >= s.a and now or s.a end
	end
end

-- Whether a span touched the interval [from, to] (a span covers a <= t < b), and the trigger of highest priority.
function Boost.WasBoosted(state, from, to)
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

function Boost.IsBoosted(state, now)
	return Boost.WasBoosted(state, now, now)
end

-- Marks a quest (or a faction) as advanced while BOOSTED, once: the first trigger stays.
local function flag(map, id, now, trigger)
	if type(map) ~= "table" or not readableFinite(id) or not readableFinite(now) or not RANK[trigger] then return false end
	if type(map[id]) ~= "table" then map[id] = { t = now, g = trigger } end
	return true
end

function Boost.FlagQuest(state, questID, now, trigger)
	return validState(state) and flag(state.quests, questID, now, trigger)
end

function Boost.FlagRep(state, factionID, now, trigger)
	return validState(state) and flag(state.reps, factionID, now, trigger)
end

local function flagWhy(map, id)
	local f = readableFinite(id) and type(map) == "table" and map[id] or nil
	if type(f) == "table" and RANK[f.g] then return "BOOST:" .. f.g end
	return nil
end

-- The questID of an event: span.quest, else the contextKey "q:<id>" or "qr:<id>@<t>" (SPEC-03 §7.11).
local function questOf(ev, span)
	if readableFinite(span.quest) then return span.quest end
	local k = not Safe.IsSecret(ev.k) and type(ev.k) == "string" and ev.k or ""
	return tonumber(k:match("^qr?:(%d+)"))
end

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
function Boost.Verdict(state, rule, ev, span, limit)
	if type(rule) ~= "table" or type(ev) ~= "table" or Safe.IsSecret(ev) or ev.src == "BF" then return nil end
	span = (not Safe.IsSecret(span) and type(span) == "table") and span or {}
	local c = (not Safe.IsSecret(ev.c) and type(ev.c) == "table") and ev.c or {}
	local pl = playerLevelOf(c.pl)
	if Boost.ViolatesG(c) or Boost.IsFarAbove(pl, c.gmx, limit) then return "BOOST:G" end
	if pl and pl > (limit or Boost.MAX_LEVEL) then return nil end
	if span.giver ~= nil and Boost.IsFarAbove(pl, span.giver, limit) then return "BOOST:A4" end
	if not validState(state) then return nil end

	local t = ev.t
	local function at(from, to)
		local yes, g = Boost.WasBoosted(state, from, to)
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
function Boost.Prune(state, now)
	if not validState(state) or not readableFinite(now) then return 0 end
	local dropped, kept = 0, {}
	for _, s in ipairs(state.spans) do
		if validSpan(s) and (s.b == nil or s.b >= now - Boost.HORIZON) then kept[#kept + 1] = s
		else dropped = dropped + 1 end
	end
	while #kept > Boost.MAX_SPANS do tableRemove(kept, 1) dropped = dropped + 1 end
	for i = #state.spans, 1, -1 do state.spans[i] = nil end
	for i, s in ipairs(kept) do state.spans[i] = s end
	for _, map in ipairs({ state.quests, state.reps }) do
		local ids = {}
		for id, f in pairs(map) do
			if readableFinite(id) and type(f) == "table" and readableFinite(f.t) and RANK[f.g] then ids[#ids + 1] = id
			else map[id] = nil dropped = dropped + 1 end
		end
		if #ids > Boost.MAX_FLAGS then
			tsort(ids, function(x, y) return map[x].t < map[y].t end)
			for i = 1, #ids - Boost.MAX_FLAGS do map[ids[i]] = nil dropped = dropped + 1 end
		end
	end
	return dropped
end

---------------------------------------------------------------------------------------------------------------------
-- Adapter: the state of this character, the game events, the scan
---------------------------------------------------------------------------------------------------------------------
local live = {
	session = Boost.New(),   -- the state when the CharDB cannot be written (not loaded, read-only)
	started = false, boosted = false, trigger = nil,
	levelUp = nil,           -- the level PLAYER_LEVEL_UP gave, until UnitLevel says the same
	quests = nil, reps = nil,   -- the quest progress and standings seen while BOOSTED (nil while not)
	unfinished = nil,           -- the quests of that reading with an objective still to do
	gone = {},                  -- questID -> trigger: it left the log while BOOSTED, and had advanced unseen (session only)
	rows = nil, count = nil,    -- the size of the quest log at that reading (Compat.Quests.Count)
	limit = Boost.MAX_LEVEL, -- the last level where the rule is on: the game's level cap minus the gap
	looks = 0,               -- how many times the group was looked at again for an unknown level
	auras = nil,             -- auraInstanceID -> true: the helpful auras already seen on the player (nil: none read yet)
	stopAuras = nil,         -- stops the player's UNIT_AURA; nil while the client is not asked for it
	helpers = {},            -- trigger -> { name, level } of the last helper seen (session only, for Boost:Reason)
	preCombat = nil,         -- time of the last qualifying A3 aura received out of combat
	signals = { A1 = 0, A2 = 0, A3 = 0, A4 = 0 },   -- this session, for /azp debug
	changes = 0,
}

local function note(level, fmt, ...)
	local Log = ns.Log
	if Log and Log[level] then Log[level]("Boost", fmt, ...) end
end

-- Not Clock.Epoch: a fraction and a negative number pass, and Compat is not asked whether it is there.
local function finiteNow()
	local t = ns.Compat.Time.Server()
	return readableFinite(t) and t or 0
end

local function stateOf()
	local Config = ns.Config
	local char = Config and Config:Char()
	if char and not Config:IsReadOnly("char") and validState(char.boost) then return char.boost end
	return live.session
end
Boost.State = stateOf   -- for the tests and /azp debug: the live table, never change it from outside

-- The player's level now (PLAYER_LEVEL_UP may come before UnitLevel says the new level).
local function currentLevel()
	local l = ns.Compat.Player.Level()
	if live.levelUp and (not l or l < live.levelUp) then return live.levelUp end
	live.levelUp = nil
	return l
end

-- true when the player's level is known and the rule is off there.
local function ruleOff()
	local pl = currentLevel()
	return pl ~= nil and pl > live.limit
end

local function activeNow(now)
	if ruleOff() then return false, nil end
	return Boost.IsBoosted(stateOf(), now)
end

-- What other modules put off and must judge by the state of now (BeforeChange): run before that state changes.
local putOff = {}
local function settle()
	for _, fn in ipairs(putOff) do
		local ok, err = pcall(fn)
		if not ok then note("Error", "before a change: %s", tostring(err)) end
	end
end

-- The latest end of the assist spans running at `now`; nil when G holds (it ends with the roster) or none runs.
local function nextExpiry(state, now)
	local last
	for _, s in ipairs(state.spans) do
		if validSpan(s) and s.a <= now and (s.b == nil or s.b > now) then
			if s.b == nil then return nil end
			if not last or s.b > last then last = s.b end
		end
	end
	return last
end

local readQuests, compareQuests, compareReps

-- Reads the state again: BOOST_CHANGED when (boosted, trigger) changed, the expiry timer, the quest and reputation
-- baselines (taken when BOOSTED starts, compared a last time when it ends).
local function refresh(now)
	now = now or finiteNow()
	local boosted, trigger = activeNow(now)
	if boosted ~= live.boosted or trigger ~= live.trigger then
		settle()
		-- the flags of what was gained with the trigger that held until now
		if boosted and live.boosted then
			if ns.Timers:Cancel(REP_TAG) then compareReps(live.trigger, now) end
			if ns.Timers:Cancel(QUEST_TAG) then compareQuests(live.trigger, now) end
		end
	end
	if boosted and not live.boosted then
		live.quests, live.unfinished = readQuests()
		live.reps = ns.Compat.Reputation.Standings()
	elseif not boosted and live.boosted then
		compareQuests(live.trigger, now)
		compareReps(live.trigger, now)
		ns.Timers:Cancel(REP_TAG)
		ns.Timers:Cancel(QUEST_TAG)
		live.quests, live.unfinished, live.reps = nil, nil, nil
	end
	if boosted ~= live.boosted or trigger ~= live.trigger then
		live.boosted, live.trigger = boosted, trigger
		live.changes = live.changes + 1
		note("Debug", "boosted = %s (%s)", tostring(boosted), tostring(trigger))
		if ns.Bus then ns.Bus:Emit("BOOST_CHANGED", boosted, trigger) end
	end
	local expiry = boosted and nextExpiry(stateOf(), now) or nil
	if expiry then
		-- always more than half a second: nextExpiry gives only ends after now, and they are finite
		ns.Timers:After(expiry - now + 0.5, function() refresh() end, EXPIRY_TAG)
	else
		ns.Timers:Cancel(EXPIRY_TAG)
	end
end

readQuests = function()
	live.rows, live.count = ns.Compat.Quests.Count()
	return ns.Compat.Quests.Progress()
end

-- Flags the quests whose progress grew since the last look, while BOOSTED by `trigger`. What is between two looks belongs to
-- the state of the first one: a client that stood still over the end of the boost cannot say on which side it was.
-- A quest that had something left to do and is in the log no more was finished since that look, or abandoned: its turn-in
-- will tell (Judge), and the abandon forgets it (ClearQuest). One the log only does not show is still there.
compareQuests = function(trigger, now)
	if not live.quests or not trigger then return end
	local current, unfinished = readQuests()
	for id, n in pairs(current) do
		local before = live.quests[id]
		if before ~= nil and n > before then Boost.FlagQuest(stateOf(), id, now, trigger) end
	end
	for id in pairs(live.unfinished) do
		if current[id] == nil and ns.Compat.Quests.IsOnQuest(id) == false then live.gone[id] = trigger end
	end
	live.quests, live.unfinished = current, unfinished
end

compareReps = function(trigger, now)
	if not live.reps or not trigger then return end
	local current = ns.Compat.Reputation.Standings()
	for id, standing in pairs(current) do
		local before = live.reps[id]
		if before ~= nil and standing > before then Boost.FlagRep(stateOf(), id, now, trigger) end
	end
	live.reps = current
end

-- Reads at once the quest log that waits to be read, if any. Also when the time of the boost is over and nobody has looked
-- since: after a client that stood still, a turn-in may come before everything else.
local function settleQuests()
	local waited = ns.Timers:Cancel(QUEST_TAG)
	if not live.boosted then return end
	local now = finiteNow()
	if waited or not Boost.IsBoosted(stateOf(), now) then compareQuests(live.trigger, now) end
end

-- Before the verdict of a quest: what waits is read, and one that left the log finished but unread is flagged now.
local function settleTurnIn(ev, span)
	settleQuests()
	local questID = type(ev) == "table" and questOf(ev, type(span) == "table" and span or {})
	local trigger = questID and live.gone[questID]
	if trigger then Boost.FlagQuest(stateOf(), questID, finiteNow(), trigger) end
end

local function questsDue()
	if live.boosted then compareQuests(live.trigger, finiteNow()) end
end

-- The quest log changed: while BOOSTED it is read once for the events of QUEST_DELAY seconds. It is read at once where a
-- later reading would give another verdict:
--   a quest came or went: a new one is compared with what it has now, before it advances
--   the state may be over by then (the clock of the server has whole seconds: one more): a quest turned in just after the
--   end leaves the log with its progress
-- What waits is also read before (boosted, trigger) changes, at a turn-in, before a flag is cleared and at the logout.
local function questLogChanged()
	if not live.boosted then return end
	local now = finiteNow()
	local rows, count = ns.Compat.Quests.Count()
	if rows == live.rows and count == live.count and Boost.IsBoosted(stateOf(), now + Boost.QUEST_DELAY + 1) then
		ns.Timers:Within(Boost.QUEST_DELAY, questsDue, QUEST_TAG)
	else
		ns.Timers:Cancel(QUEST_TAG)
		compareQuests(live.trigger, now)
	end
end

local function signal(trigger, now)
	if not live.boosted then settle() end
	if Boost.Signal(stateOf(), trigger, now) then
		live.signals[trigger] = live.signals[trigger] + 1
		return true
	end
	return false
end

local evaluateGroup

-- A member's level may arrive after the roster, with no event of its own: while one is unknown the group is looked at
-- again every LEVEL_WAIT seconds, LEVEL_TRIES times at most (in an instance a level may stay secret). Until then the
-- member counts for nothing (Q25).
local function watchLevels(levels)
	local unknown = false
	for _, v in ipairs(levels) do
		if v == false then unknown = true break end
	end
	if not unknown or live.looks >= Boost.LEVEL_TRIES then
		ns.Timers:Cancel(LEVELS_TAG)
		return
	end
	ns.Timers:Within(Boost.LEVEL_WAIT, function()
		live.looks = live.looks + 1
		evaluateGroup()
	end, LEVELS_TAG)
end

-- Trigger G from the roster; above the limit every running span ends.
evaluateGroup = function(now)
	now = now or finiteNow()
	local Compat = ns.Compat
	local state = stateOf()
	if ruleOff() then
		if live.boosted then settle() end
		Boost.EndAll(state, now)
		watchLevels({})
	else
		local levels = Compat.Group.InGroup() and Compat.Group.MemberLevels() or {}
		local on = Boost.GroupTrigger(currentLevel(), levels, live.limit)
		local s = lastSpan(state, "G")
		if on ~= (s ~= nil and s.b == nil) then settle() end
		Boost.SetGroup(state, on, now)
		watchLevels(levels)
	end
	refresh(now)
end

-- An out-of-group player 10+ levels above the player, possibly in combat: the helper of A1, A2, A3.
local function outsideHelper(unit, pl, needCombat)
	local Unit = ns.Compat.Unit
	if Unit.IsPlayer(unit) ~= true or Unit.IsUnit(unit, "player") ~= false then return false end
	if Unit.InMyGroup(unit) == true then return false end   -- a member: G decides
	if needCombat and Unit.AffectingCombat(unit) == false then return false end
	return Boost.IsFarAbove(pl, Unit.Level(unit), live.limit)
end

-- Who gave the assist signal, for the tooltip of the indicator. Kept in memory only: a name is never saved.
local function remember(trigger, unit)
	local Unit = ns.Compat.Unit
	live.helpers[trigger] = { name = Unit.Name(unit), level = Unit.Level(unit) }
end

local function outsideInstance()
	return ns.Restrictions.State().instanceType == "none"
end

local function shouldScan()
	return live.started and ns.Restrictions.InCombat() and outsideInstance() and currentLevel() ~= nil and not ruleOff()
end

-- One scan (A1, A2). Every answer goes through Compat: a secret or failing one is nil and counts as "no".
local function scan()
	if not shouldScan() then
		ns.Timers:Cancel(SCAN_TAG)
		return
	end
	local Compat, now, pl = ns.Compat, finiteNow(), currentLevel()
	local found = false
	for _, unit in ipairs(Compat.NamePlates.Units()) do
		local target = unit .. "target"
		if outsideHelper(unit, pl, true)
			and (Compat.Unit.IsUnit(target, "target") == true or Compat.Unit.IsUnit(target, "player") == true) then
			remember("A1", unit)
			found = signal("A1", now) or found
			break
		end
	end
	if outsideHelper("targettarget", pl, false) then
		remember("A2", "targettarget")
		found = signal("A2", now) or found
	end
	if found then refresh(now) end
end
Boost.Scan = scan   -- for the tests

local function updateScan()
	local running = ns.Timers:Waiting(SCAN_TAG)
	if shouldScan() then
		if not running then ns.Timers:Every(1 / Boost.SCAN_HZ, scan, SCAN_TAG) end
	elseif running then
		ns.Timers:Cancel(SCAN_TAG)
	end
end

-- A3: the helpful auras new since the last look. One from an out-of-group player 10+ above counts at once in combat;
-- out of combat it only counts if combat starts within ASSIST_WINDOW (Q12: a buff in town sets nothing). The first look
-- only takes what is already there. Where the rule is off nothing is read, and a look after that is a first one again.
local function scanAuras()
	if ruleOff() then
		live.auras = nil
		return
	end
	local before, seen, fresh = live.auras, {}, {}
	for _, aura in ipairs(ns.Compat.Auras.HelpfulOnPlayer()) do
		seen[aura.auraInstanceID] = true
		if before and not before[aura.auraInstanceID] then fresh[#fresh + 1] = aura end
	end
	live.auras = seen
	local pl = currentLevel()
	if not pl then return end
	for _, aura in ipairs(fresh) do
		local source = aura.sourceUnit
		if source and source ~= "player" and outsideHelper(source, pl, false) then
			local now = finiteNow()
			remember("A3", source)
			if ns.Restrictions.InCombat() then
				if signal("A3", now) then refresh(now) end
			else
				live.preCombat = now
			end
			return
		end
	end
end

-- Asks the client for the player's auras only where the rule is on (or may be: the level is not known yet).
local function watchAuras()
	local wanted = not ruleOff()
	if wanted == (live.stopAuras ~= nil) then return end
	if wanted then
		live.stopAuras = ns.Compat.Auras.Watch(scanAuras)
		if not live.stopAuras then note("Warn", "event %s could not be registered", "UNIT_AURA") end
	else
		live.stopAuras()
		live.stopAuras = nil
	end
	scanAuras()
end

-- The last level where the rule is on, from the game's level cap (60 when the client does not say: 50).
local function readLimit()
	live.limit = ns.Compat.Player.MaxLevel() - Boost.LEVEL_GAP
end

local function onCombat(inCombat)
	if not live.started then return end
	if inCombat and live.preCombat then
		local now = finiteNow()
		if now - live.preCombat <= Boost.ASSIST_WINDOW and (currentLevel() or huge) <= live.limit then
			if signal("A3", now) then refresh(now) end
		end
	end
	if inCombat then live.preCombat = nil end
	updateScan()
end

-- The Restrictions module publishes the combat state; subscribed at load time to see the first change.
if ns.Bus then
	ns.Bus:On("RESTRICTIONS_CHANGED", function(key, value)
		if key == "combat" then onCombat(value == true)
		elseif key == "restrictedMap" then updateScan() end
	end)
end

-- A unit the client hands over as secret raises when compared or searched: its event is left out.
local handlers = {}
function handlers.GROUP_ROSTER_UPDATE()
	live.looks = 0
	evaluateGroup()
end
function handlers.UNIT_LEVEL(unit)
	if Safe.IsSecret(unit) or type(unit) ~= "string" then return end
	if unit:find("^party%d") or unit:find("^raid%d") then evaluateGroup() end
end
function handlers.PLAYER_LEVEL_UP(newLevel)
	live.levelUp = playerLevelOf(newLevel)
	evaluateGroup()
	updateScan()
	watchAuras()
end
function handlers.PLAYER_ENTERING_WORLD()
	readLimit()
	live.looks = 0
	evaluateGroup()
	updateScan()
	watchAuras()
end
function handlers.ZONE_CHANGED_NEW_AREA() updateScan() end
function handlers.QUEST_LOG_UPDATE() questLogChanged() end
function handlers.UNIT_QUEST_LOG_CHANGED(unit)
	if not Safe.IsSecret(unit) and unit == "player" then questLogChanged() end
end
-- The flags of the reputation gained while BOOSTED. They are also taken whenever (boosted, trigger) changes, when a
-- tracker asks (SyncReputation) and at the logout, so what this delays is never judged by a later state.
function handlers.UPDATE_FACTION()
	if not live.boosted then return end
	ns.Timers:Within(Boost.REP_DELAY, function()
		if live.boosted then compareReps(live.trigger, finiteNow()) end
	end, REP_TAG)
end
function handlers.PLAYER_LOGOUT()
	settle()
	settleQuests()
	if ns.Timers:Cancel(REP_TAG) and live.boosted then compareReps(live.trigger, finiteNow()) end
end

-- UNIT_AURA is not among them: Compat.Auras.Watch asks for it, for the player only and only where the rule is on.
Boost.EVENTS = { "GROUP_ROSTER_UPDATE", "UNIT_LEVEL", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
	"ZONE_CHANGED_NEW_AREA", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED", "UPDATE_FACTION", "PLAYER_LOGOUT" }

local events = LibStub("AceEvent-3.0"):Embed({})
Boost.registered = {}

-- Registers the events, cleans the saved state, closes a G span left open by the last session and reads the roster
-- (ns.OnEnable, at PLAYER_LOGIN, after Restrictions). The auras already on the player are not new.
function Boost:Start()
	if live.started then return end
	live.started = true
	for _, event in ipairs(Boost.EVENTS) do
		local ok = pcall(events.RegisterEvent, events, event, function(_, ...)
			local h = handlers[event]
			if h then h(...) end
		end)
		Boost.registered[event] = ok or nil
		if not ok then note("Warn", "event %s could not be registered", event) end
	end
	local now = finiteNow()
	local state = stateOf()
	local dropped = Boost.Prune(state, now)
	if dropped > 0 then note("Info", "dropped %d old or bad entr(ies) of the saved state", dropped) end
	Boost.SetGroup(state, false, now)   -- the roster of this session decides again
	readLimit()
	watchAuras()
	evaluateGroup(now)
	updateScan()
end

-- fn() runs before the state changes (BOOSTED starts, ends or gets another trigger), and at the logout: for a module that
-- reads what happened a little later and must have it judged by the state of its moment. Cheap when nothing waits.
function Boost:BeforeChange(fn)
	if type(fn) == "function" then putOff[#putOff + 1] = fn end
end

-- BOOSTED now, and the trigger. Never above the limit (level 51 or more with the cap of 60).
function Boost:Now()
	return activeNow(finiteNow())
end

-- Why the player is BOOSTED now, for the indicator (SPEC-08 §14.8), or nil when not:
--   { trigger, level (the player's), name, helper (the helper's level, -1 for "??"), remaining (seconds, A1-A3) }
-- A field the client does not give (or a helper seen before a /reload) is nil.
function Boost:Reason()
	local now = finiteNow()
	local boosted, trigger = activeNow(now)
	if not boosted then return nil end
	local pl = currentLevel()
	local reason = { trigger = trigger, level = pl }
	if trigger == "G" then
		local Compat, best = ns.Compat, nil
		for _, unit in ipairs(Compat.Group.Units()) do
			local level = Compat.Unit.Level(unit)
			if Boost.IsFarAbove(pl, level, live.limit)
				and (best == nil or (best ~= -1 and (level == -1 or level > best))) then
				best = level
				reason.name, reason.helper = Compat.Unit.Name(unit), level
			end
		end
	else
		local helper = live.helpers[trigger]
		if helper then reason.name, reason.helper = helper.name, helper.level end
		local s = lastSpan(stateOf(), trigger)
		if s and s.b then reason.remaining = mathMax(0, mathCeil(s.b - now)) end
	end
	return reason
end

-- The context fields of an event: { pl, gmx } (pl given: the tracker's level for the event).
function Boost:Context(pl)
	local Compat = ns.Compat
	if pl == nil then pl = currentLevel() end
	local levels = Compat.Group.InGroup() and Compat.Group.MemberLevels() or {}
	local p, gmx = Boost.ContextFields(pl, levels)
	return { pl = p, gmx = gmx }
end

-- WasBoosted on the current state (an encounter from START to END).
function Boost:Span(from, to)
	return Boost.WasBoosted(stateOf(), from, to)
end

-- The verdict of an event on the current state: "BOOST:*" or nil (Domain/Ledger/Ledger.lua, Ledger:Record).
function Boost:Judge(rule, ev, span)
	if type(rule) == "table" and rule.boost == "quest" then settleTurnIn(ev, span) end
	return Boost.Verdict(stateOf(), rule, ev, span, live.limit)
end

function Boost:QuestTainted(questID)
	settleQuests()
	return flagWhy(stateOf().quests, questID) ~= nil
end

function Boost:RepTainted(factionID)
	return flagWhy(stateOf().reps, factionID) ~= nil
end

-- Compares the standings now, while BOOSTED: a tracker that judges a standing at an UPDATE_FACTION calls it first, so
-- the flag of that very gain does not depend on which handler of the event ran first.
function Boost:SyncReputation()
	if live.boosted then compareReps(live.trigger, finiteNow()) end
end

-- After the turn-in or the abandon of a quest (the tracker of M2). Another quest may take its place with the log as long as
-- before, so the next event reads it at once.
function Boost:ClearQuest(questID)
	settleQuests()
	live.rows, live.count = nil, nil
	if not readableFinite(questID) then return end
	stateOf().quests[questID], live.gone[questID] = nil, nil
	if live.unfinished then live.unfinished[questID] = nil end   -- it leaves the log for a reason already known
end

-- A quest was accepted: if it had left the log before, that was no turn-in.
function Boost:QuestAccepted(questID)
	if readableFinite(questID) then live.gone[questID] = nil end
end

-- After the next standing with a faction is recorded (the tracker of M2).
function Boost:ClearRep(factionID)
	if readableFinite(factionID) then stateOf().reps[factionID] = nil end
end

-- A4: "BOOST:A4" when the trade partner who gave you items or gold is 10+ levels above you, else nil.
function Boost:TradeFrom(level)
	if Boost.IsFarAbove(currentLevel(), level, live.limit) then
		live.signals.A4 = live.signals.A4 + 1
		return "BOOST:A4"
	end
	return nil
end

local entries = ns.Values.Entries

function Boost:DebugLines()
	local state = stateOf()
	local boosted, trigger = self:Now()
	local counts = {}
	for _, g in ipairs({ "A1", "A2", "A3", "A4" }) do counts[#counts + 1] = g .. " " .. live.signals[g] end
	return {
		("BOOSTED: %s%s; changes this session: %d"):format(tostring(boosted), trigger and (" (" .. trigger .. ")") or "",
			live.changes),
		("Spans: %d; quest flags: %d; reputation flags: %d; scan: %s"):format(#state.spans, entries(state.quests),
			entries(state.reps), ns.Timers:Waiting(SCAN_TAG) and "on" or "off"),
		"Signals this session: " .. concat(counts, ", "),
		("Rule on up to level %d; player's auras: %s; group looked at again for an unknown level: %d time(s)%s"):format(
			live.limit, live.stopAuras and "read" or "not read", live.looks,
			ns.Timers:Waiting(LEVELS_TAG) and ", waiting" or ""),
	}
end

ns.OnEnable(function() Boost:Start() end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Boost", function() return Boost:DebugLines() end)
end
