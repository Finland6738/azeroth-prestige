-- Boost: the anti-boost rule in the game (SPEC-01 §9.7.14, SPEC-02 §8.6, SPEC-04 §10.1, SPEC-11 Q12, Q13). Lua 5.1. New in
-- Azeroth Prestige.
--
-- The rule is in Rule.lua, loaded before this file: what the triggers G and A1-A4 are, how long they last, what they void.
-- It is pure, and other players repeat it. This file is its eyes and its door. It looks at the client:
--   G        the levels of the group, at the events of the roster and of the levels
--   A1, A2   the nameplates and "targettarget": a scan at 2 Hz, only in combat, outside instances and where the rule is on
--   A3       the player's auras; one received out of combat sets nothing by itself (A18)
--   flags    the quest log and the standings, while BOOSTED
-- and it keeps the state of this character in AzerothPrestigeCharDB.boost, so a /reload or a logout does not end a window. That
-- table can be replaced during a session (Config:SetAsideFormer): nothing here keeps it, each function asks for it (stateOf).
-- Each change of (boosted, trigger) emits BOOST_CHANGED(boosted, trigger). The client is read only through ns.Compat and
-- ns.Restrictions.
--
-- The level where the rule ends comes from the cap of the game (live.limit, #120), and the rule gets it as an argument. The
-- check that the other players repeat on an event, ViolatesG, has a fixed one: its answer is the same on every client.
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
local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local mathCeil, mathMax, huge, concat = math.ceil, math.max, math.huge, table.concat
local Rule = ns.BoostRule

Boost.SCAN_HZ = 2             -- A1/A2 nameplate scan (SPEC-01 §17)
Boost.LEVEL_WAIT = 5          -- seconds before the group is looked at again while a member's level is unknown
Boost.LEVEL_TRIES = 12        -- and how many times, for each change of the roster
Boost.REP_DELAY = 1           -- the standings are read once for the UPDATE_FACTION of this many seconds
Boost.QUEST_DELAY = 1         -- and so is the quest log for its events

-- The parts of Rule.lua that others ask here: what they do is written there.
Boost.LEVEL_GAP, Boost.ASSIST_WINDOW, Boost.MAX_LEVEL = Rule.LEVEL_GAP, Rule.ASSIST_WINDOW, Rule.MAX_LEVEL
Boost.HORIZON, Boost.MAX_SPANS, Boost.MAX_FLAGS = Rule.HORIZON, Rule.MAX_SPANS, Rule.MAX_FLAGS
Boost.TRIGGERS, Boost.New, Boost.Prune = Rule.TRIGGERS, Rule.New, Rule.Prune
Boost.IsFarAbove, Boost.GroupTrigger, Boost.ContextFields = Rule.IsFarAbove, Rule.GroupTrigger, Rule.ContextFields
Boost.Signal, Boost.SetGroup, Boost.EndAll = Rule.Signal, Rule.SetGroup, Rule.EndAll
Boost.WasBoosted, Boost.IsBoosted = Rule.WasBoosted, Rule.IsBoosted
Boost.FlagQuest, Boost.FlagRep = Rule.FlagQuest, Rule.FlagRep
Boost.Verdict, Boost.ViolatesG, Boost.Violations = Rule.Verdict, Rule.ViolatesG, Rule.Violations

local SCAN_TAG, EXPIRY_TAG, LEVELS_TAG = "boost.scan", "boost", "boost.levels"
local REP_TAG, QUEST_TAG = "boost.reputation", "boost.quests"

---------------------------------------------------------------------------------------------------------------------
-- The state of this character
---------------------------------------------------------------------------------------------------------------------
local live = {
	session = Rule.New(),   -- the state when the CharDB cannot be written (not loaded, read-only)
	started = false, boosted = false, trigger = nil,
	levelUp = nil,           -- the level PLAYER_LEVEL_UP gave, until UnitLevel says the same
	quests = nil, reps = nil,   -- the quest progress and standings seen while BOOSTED (nil while not)
	unfinished = nil,           -- the quests of that reading with an objective still to do
	gone = {},                  -- questID -> trigger: it left the log while BOOSTED, and had advanced unseen (session only)
	rows = nil, count = nil,    -- the size of the quest log at that reading (Compat.Quests.Count)
	limit = Rule.MAX_LEVEL, -- the last level where the rule is on: the game's level cap minus the gap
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
	return Rule.IsReadable(t) and t or 0
end

local function stateOf()
	local Config = ns.Config
	local char = Config and Config:Char()
	if char and not Config:IsReadOnly("char") and Rule.IsState(char.boost) then return char.boost end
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
	return Rule.IsBoosted(stateOf(), now)
end

-- What other modules put off and must judge by the state of now (BeforeChange): run before that state changes.
local putOff = {}
local function settle()
	for _, fn in ipairs(putOff) do
		local ok, err = pcall(fn)
		if not ok then note("Error", "before a change: %s", tostring(err)) end
	end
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
	local expiry = boosted and Rule.NextExpiry(stateOf(), now) or nil
	if expiry then
		-- always more than half a second: Rule.NextExpiry gives only ends after now, and they are finite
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
		if before ~= nil and n > before then Rule.FlagQuest(stateOf(), id, now, trigger) end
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
		if before ~= nil and standing > before then Rule.FlagRep(stateOf(), id, now, trigger) end
	end
	live.reps = current
end

-- Reads at once the quest log that waits to be read, if any. Also when the time of the boost is over and nobody has looked
-- since: after a client that stood still, a turn-in may come before everything else.
local function settleQuests()
	local waited = ns.Timers:Cancel(QUEST_TAG)
	if not live.boosted then return end
	local now = finiteNow()
	if waited or not Rule.IsBoosted(stateOf(), now) then compareQuests(live.trigger, now) end
end

-- Before the verdict of a quest: what waits is read, and one that left the log finished but unread is flagged now.
local function settleTurnIn(ev, span)
	settleQuests()
	local questID = type(ev) == "table" and Rule.QuestOf(ev, type(span) == "table" and span or {})
	local trigger = questID and live.gone[questID]
	if trigger then Rule.FlagQuest(stateOf(), questID, finiteNow(), trigger) end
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
	if rows == live.rows and count == live.count and Rule.IsBoosted(stateOf(), now + Boost.QUEST_DELAY + 1) then
		ns.Timers:Within(Boost.QUEST_DELAY, questsDue, QUEST_TAG)
	else
		ns.Timers:Cancel(QUEST_TAG)
		compareQuests(live.trigger, now)
	end
end

local function signal(trigger, now)
	if not live.boosted then settle() end
	if Rule.Signal(stateOf(), trigger, now) then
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
		Rule.EndAll(state, now)
		watchLevels({})
	else
		local levels = Compat.Group.InGroup() and Compat.Group.MemberLevels() or {}
		local on = Rule.GroupTrigger(currentLevel(), levels, live.limit)
		local s = Rule.LastSpan(state, "G")
		if on ~= (s ~= nil and s.b == nil) then settle() end
		Rule.SetGroup(state, on, now)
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
	return Rule.IsFarAbove(pl, Unit.Level(unit), live.limit)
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
	live.limit = ns.Compat.Player.MaxLevel() - Rule.LEVEL_GAP
end

local function onCombat(inCombat)
	if not live.started then return end
	if inCombat and live.preCombat then
		local now = finiteNow()
		if now - live.preCombat <= Rule.ASSIST_WINDOW and (currentLevel() or huge) <= live.limit then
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
	-- The data of an older character was put aside during the session (D-65): in the new table no boost of the group is open,
	-- and no event of the roster has to come.
	ns.Bus:On("CHARACTER_REGISTERED", function(_, late)
		if late and live.started then evaluateGroup() end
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
	live.levelUp = Rule.PlayerLevel(newLevel)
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
	local dropped = Rule.Prune(state, now)
	if dropped > 0 then note("Info", "dropped %d old or bad entr(ies) of the saved state", dropped) end
	Rule.SetGroup(state, false, now)   -- the roster of this session decides again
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
			if Rule.IsFarAbove(pl, level, live.limit)
				and (best == nil or (best ~= -1 and (level == -1 or level > best))) then
				best = level
				reason.name, reason.helper = Compat.Unit.Name(unit), level
			end
		end
	else
		local helper = live.helpers[trigger]
		if helper then reason.name, reason.helper = helper.name, helper.level end
		local s = Rule.LastSpan(stateOf(), trigger)
		if s and s.b then reason.remaining = mathMax(0, mathCeil(s.b - now)) end
	end
	return reason
end

-- The context fields of an event: { pl, gmx } (pl given: the tracker's level for the event).
function Boost:Context(pl)
	local Compat = ns.Compat
	if pl == nil then pl = currentLevel() end
	local levels = Compat.Group.InGroup() and Compat.Group.MemberLevels() or {}
	local p, gmx = Rule.ContextFields(pl, levels)
	return { pl = p, gmx = gmx }
end

-- WasBoosted on the current state (an encounter from START to END).
function Boost:Span(from, to)
	return Rule.WasBoosted(stateOf(), from, to)
end

-- The verdict of an event on the current state: "BOOST:*" or nil (Domain/Ledger/Ledger.lua, Ledger:Record).
function Boost:Judge(rule, ev, span)
	if type(rule) == "table" and rule.boost == "quest" then settleTurnIn(ev, span) end
	return Rule.Verdict(stateOf(), rule, ev, span, live.limit)
end

function Boost:QuestTainted(questID)
	settleQuests()
	return Rule.FlagWhy(stateOf().quests, questID) ~= nil
end

function Boost:RepTainted(factionID)
	return Rule.FlagWhy(stateOf().reps, factionID) ~= nil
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
	if not Rule.IsReadable(questID) then return end
	stateOf().quests[questID], live.gone[questID] = nil, nil
	if live.unfinished then live.unfinished[questID] = nil end   -- it leaves the log for a reason already known
end

-- A quest was accepted: if it had left the log before, that was no turn-in.
function Boost:QuestAccepted(questID)
	if Rule.IsReadable(questID) then live.gone[questID] = nil end
end

-- After the next standing with a faction is recorded (the tracker of M2).
function Boost:ClearRep(factionID)
	if Rule.IsReadable(factionID) then stateOf().reps[factionID] = nil end
end

-- A4: "BOOST:A4" when the trade partner who gave you items or gold is 10+ levels above you, else nil.
function Boost:TradeFrom(level)
	if Rule.IsFarAbove(currentLevel(), level, live.limit) then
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
