-- Trackers/Delver: dungeon and raid bosses, clears and full clears (SPEC-03 §7.2, §7.12.2, SPEC-02 §8.3, §8.6.2,
-- SPEC-01 §9.12.2, SPEC-11 Q9, Q16, Q24, Q26, Q30). Lua 5.1. New in Azeroth Prestige (step M2.3), behind the switch
-- "delver".
--
-- Every source is still an assumption (🔍 I1-I5, SPEC-03 §7.12.10) until the M0 probe runs: the client is read only
-- through ns.Compat, a secret value is skipped, and only the primary sources are used (the fallbacks BOSS_KILL and
-- the "encounter in progress" start wait for M0.9). Only boss encounters count, never trash (Q9).
--
-- Saved state, CharDB.trackers.delver (SPEC-04 §10.1):
--   enc = the open encounter, so that a /reload, a disconnection or a kill seen late (lockout) keeps its start:
--         { e, i, d, a, afk, af, g, raid, lfg, bl }
--         e = encounterID, i = instanceID, d = difficulty, a = the start, afk = AFK seconds already closed, af = since
--         when AFK now, g = maxPlayers, raid = the instance type is "raid", bl = a boss level read from the client
--   run = the open run (Q30), at most one: { i, d, a, b, lock, full, bosses, wipes }
--         a, b = the end of its first and of its last encounter, lock = the raid lockout id, full = the full clear is
--         done, bosses[encounterID] = { t, ok, why } for every boss killed (ok = the kill was eligible, why = its
--         "BOOST:*"), wipes[encounterID] = the eligible wipes
local _, ns = ...
local Delver = {}
ns.Delver, ns.modules = Delver, ns.modules or {}
ns.modules.Delver = Delver

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs = type, pairs, ipairs
local mathFloor, mathMax, mathMin, huge = math.floor, math.max, math.min, math.huge

Delver.RUN_TIMEOUT = 4 * 3600      -- Q30: seconds between two encounters of a run
Delver.WIPES_TO_LEARN = 5          -- DEL_WIPE_LEARN, Q16
Delver.PRESENCE = 0.5              -- §8.3: the share of the encounter the player has to be present for
Delver.LOST_KILL_MAX_AGE = 3600    -- an open encounter older than this is not recovered
Delver.LOST_CHECK_DELAY = 5        -- the second look at the lockout after entering the world
Delver.REPEAT_WINDOW = 30          -- an end without its start, this soon after the kill of the same boss, is the same kill
Delver.BOSS_UNITS = 5              -- boss1 .. boss5
local LOST_TAG = "delver.lost"

-- What this session knows of the list of the saved instances, which the client has only after it was asked (#122).
local session = {
	raid = nil,        -- the raid the list was asked for, until the player is somewhere else
	waiting = false,   -- asked, and the answer has not come
	early = nil,       -- the run whose lockout id was read while waiting: it may be that of an old list
}

local INSTANCES = { party = true, raid = true }

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end

-- A whole number >= 0 that the client lets the addon read, else nil (a secret is never compared).
local function whole(v)
	if Safe.IsSecret(v) or not finite(v) or v < 0 or v ~= mathFloor(v) then return nil end
	return v
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end

local function isBoost(why) return type(why) == "string" and why:find("^BOOST:") ~= nil end

---------------------------------------------------------------------------------------------------------------------
-- Pure
---------------------------------------------------------------------------------------------------------------------
-- The eligibility of SPEC-03 §7.12.2 (conditions 1-4) for an encounter that ends at `now`:
-- enc = { start, i, at, afk, afkFrom }, i = the instance of ENCOUNTER_START, at = the instance the player is in at the
-- end. Returns true, or false and "PRESENCE" (no start seen, or AFK for more than half of it), "ELSEWHERE" (not in
-- the same instance) or "AFK" (AFK at the end). AFK comes last: a wipe counts for DEL_WIPE_LEARN with it.
-- Death, a released spirit and a disconnection count as presence: only the AFK time is taken away.
function Delver.Eligible(enc, now)
	if type(enc) ~= "table" or not finite(enc.start) or not finite(now) then return false, "PRESENCE" end
	if enc.i == nil or enc.at ~= enc.i then return false, "ELSEWHERE" end
	local duration = mathMax(0, now - enc.start)
	local afk = finite(enc.afk) and mathMax(0, enc.afk) or 0
	if finite(enc.afkFrom) then afk = afk + mathMax(0, now - mathMax(enc.afkFrom, enc.start)) end
	afk = mathMin(afk, duration)
	if duration - afk < Delver.PRESENCE * duration then return false, "PRESENCE" end
	if enc.afkFrom ~= nil then return false, "AFK" end
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Reading the client and the saved state
---------------------------------------------------------------------------------------------------------------------
local function serverNow() return ns.Compat.Time.Server() end

-- The details of the dungeon or raid the player is in, nil outside one (or when the client does not say).
local function here()
	local details = ns.Compat.Instance.Details()
	if details and INSTANCES[details.instanceType or ""] then return details end
	return nil
end

-- The saved open encounter, nil when there is none or it is not usable.
local function openEncounter(state)
	local enc = state.enc
	if type(enc) == "table" and finite(enc.e) and finite(enc.i) and finite(enc.a) then return enc end
	state.enc = nil
	return nil
end

local function openRun(state)
	local run = state.run
	if type(run) == "table" and finite(run.i) and finite(run.b) and type(run.bosses) == "table"
		and type(run.wipes) == "table" then
		return run
	end
	return nil
end

-- The highest level of the boss units now, nil when none is readable (a fallback of the level table, 🔍 I5).
local function bossUnitLevel()
	local best
	for i = 1, Delver.BOSS_UNITS do
		local l = ns.Compat.Unit.BossLevel(i)
		if l and (not best or l > best) then best = l end
	end
	return best
end

local function readBossLevel(enc)
	local l = bossUnitLevel()
	if l and (not finite(enc.bl) or l > enc.bl) then enc.bl = l end
end

-- L of a boss (SPEC-03 §7.12.7): the table, else the boss units read during the encounter, else the highest level of
-- the instance in the dungeon finder; nil = NO_LEVEL (Q26: no event).
local function bossLevel(enc, encounterID)
	local l = ns.Encounters.Level(encounterID)
	if l then return l end
	if finite(enc.bl) then return enc.bl end
	local _, high = ns.Compat.Instance.DungeonLevels(enc.lfg)
	return high
end

---------------------------------------------------------------------------------------------------------------------
-- The run (Q30)
---------------------------------------------------------------------------------------------------------------------
-- The run an encounter ending at t belongs to: the open one, or a new one when there is none, the instance or the
-- difficulty differ, the boss was already killed in it (the instance was reset), more than RUN_TIMEOUT passed since
-- its last encounter, or the raid lockout changed.
local function runFor(state, instanceID, difficulty, raid, encounterID, t)
	local lock = raid and ns.Compat.Instance.LockoutId(instanceID) or nil
	local run = openRun(state)
	if not run or run.i ~= instanceID or run.d ~= difficulty or run.bosses[encounterID] ~= nil
		or t - run.b > Delver.RUN_TIMEOUT or (lock and run.lock and lock ~= run.lock) then
		run = { i = instanceID, d = difficulty, a = t, bosses = {}, wipes = {} }
		state.run = run
	end
	if lock and not run.lock then
		run.lock = lock
		if session.waiting then session.early = run end
	end
	run.b = t
	return run
end

-- Asks for the list of the saved instances when the player is in a raid, once until they are somewhere else.
local function askSaved()
	local at = here()
	local raid = at and at.instanceType == "raid" and at.instanceID or nil
	if raid == session.raid then return end
	session.raid = raid
	session.waiting = raid ~= nil and ns.Compat.Instance.AskSaved()
end

-- A fresh list (UPDATE_INSTANCE_INFO). The open run takes its id when it had none, or had one that was read before the
-- list was fresh: the same run goes on. Any other id stays, so that a different one starts a new run at the next encounter.
local function onSaved(tracker)
	local early = session.early
	session.waiting, session.early = false, nil
	local at, run = here(), openRun(tracker:State())
	if not at or at.instanceType ~= "raid" or not run or run.i ~= at.instanceID or run.d ~= at.difficultyID then return end
	if run.lock == nil or run == early then run.lock = ns.Compat.Instance.LockoutId(run.i) end
end

-- true when the end of an encounter whose start was not seen only repeats a kill of the open run: the client told it
-- twice, or the lockout had already told it. Later than REPEAT_WINDOW it is another kill, after a reset.
local function repeated(state, enc, at, encounterID, t)
	if enc and enc.e == encounterID then return false end
	local run = openRun(state)
	if not run or run.i ~= at.instanceID or run.d ~= at.difficultyID then return false end
	local boss = run.bosses[encounterID]
	return type(boss) == "table" and finite(boss.t) and t - boss.t <= Delver.REPEAT_WINDOW
end

-- The "BOOST:*" of the first boss of the run that has one, nil for a clean run (span.bossVoid, §8.6.2).
local function bossVoid(run)
	local first, why
	for _, boss in pairs(run.bosses) do
		if type(boss) == "table" and isBoost(boss.why) and finite(boss.t) and (not first or boss.t < first) then
			first, why = boss.t, boss.why
		end
	end
	return why
end

local function allKilled(run, bosses)
	if type(bosses) ~= "table" or #bosses == 0 then return false end
	for _, id in ipairs(bosses) do
		local boss = run.bosses[id]
		if type(boss) ~= "table" or not boss.ok then return false end
	end
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------------------------------------------------
-- A one-time rule: recorded unless its key is used.
local function once(tracker, ruleId, k, c, opts)
	if tracker:Consumed(ruleId, k) then return nil end
	return tracker:Record(ruleId, k, c, opts)
end

-- The boost verdict of a boss for the run: that of its event, else (an eligibility not met, a refused record) the
-- one Boost gives for the time of the encounter.
local function bossVerdict(ev, from, t)
	if ev then return isBoost(ev.why) and ev.why or nil end
	local Boost = ns.Boost
	if not Boost then return nil end
	local rule = ns.Ruleset.Rule(ns.Ruleset.Current() or 1, "DEL_BOSS")
	local why = Boost:Judge(rule, { t = t, c = Boost:Context() }, { from = from, to = t })
	return isBoost(why) and why or nil
end

-- The table's entry of the instance of `enc` (or nil), whether it is a raid and its nominal size (c.g): the table's
-- where it says, else what the client says.
local function shapeOf(enc)
	local inst = ns.Encounters.Instance(enc.i)
	local raid = enc.raid == true
	if inst and inst.raid ~= nil then raid = inst.raid == true end
	local g = inst and inst.g
	if not g and finite(enc.g) and enc.g > 0 then g = enc.g end
	return inst, raid, g
end

-- DEL_CLEAR, DEL_FULL_CLEAR, DEL_FIRST_FULL_CLEAR and DEL_PROGRESS, after an eligible kill.
local function runRules(tracker, run, enc, encounterID, t)
	local inst, raid, g = shapeOf(enc)
	if not inst then
		tracker:Skip("NO_DATA")   -- without the table nobody knows the final boss nor the bosses of a full clear
		return
	end
	local last = inst.last == encounterID
	local full = not run.full and ns.Encounters.IsRequired(enc.i, encounterID) and allKilled(run, inst.bosses)
	if not (last or full) then return end
	local k = ns.Trackers.Key("inst", enc.i)
	local c = { l = inst.l, d = enc.d, g = g, r = raid and 1 or nil }
	local opts = { t = t, span = { bossVoid = bossVoid(run) } }
	if not finite(inst.l) then
		tracker:Skip("NO_LEVEL")
	else
		if last then tracker:Record("DEL_CLEAR", k, c, opts) end
		if full then
			tracker:Record("DEL_FULL_CLEAR", k, c, opts)
			once(tracker, "DEL_FIRST_FULL_CLEAR", k, c, opts)
		end
	end
	if full then
		run.full = true
		if raid then once(tracker, "DEL_PROGRESS", k, { g = g, r = 1 }, opts) end
	end
end

-- Delver.Eligible for the open encounter `enc`, the player being in the instance `at` at t.
local function eligibility(enc, at, t)
	return Delver.Eligible({ start = enc.a, i = enc.i, at = at.instanceID, afk = enc.afk, afkFrom = enc.af }, t)
end

-- A boss killed at t while the player is in the instance `at`. `enc` is the open encounter, nil when its start was
-- not seen (the player came in during the pull).
local function kill(tracker, state, at, enc, encounterID, t)
	local seen = enc ~= nil
	enc = enc or { i = at.instanceID, d = at.difficultyID, g = at.maxPlayers, raid = at.instanceType == "raid" }
	local run = runFor(state, at.instanceID, enc.d, enc.raid, encounterID, t)
	local ok, reason = false, "PRESENCE"
	if seen then
		ok, reason = eligibility(enc, at, t)
	end
	local level
	if ok then
		level = bossLevel(enc, encounterID)
		if not level then ok, reason = false, "NO_LEVEL" end
	end

	local from = enc.a or t
	local ev
	if ok then
		local _, raid, g = shapeOf(enc)
		local k = ns.Trackers.Key("enc", encounterID)
		local c = { l = level, d = enc.d, g = g, r = raid and 1 or nil }
		local opts = { t = t, span = { from = from, to = t } }
		ev = tracker:Record(raid and "DEL_BOSS_RAID" or "DEL_BOSS", k, c, opts)
		once(tracker, "DEL_FIRST_KILL", k, c, opts)
		if (run.wipes[encounterID] or 0) >= Delver.WIPES_TO_LEARN then
			once(tracker, "DEL_WIPE_LEARN", k, c, opts)
		end
	else
		tracker:Skip(reason)
	end

	run.bosses[encounterID] = { t = t, ok = ok, why = bossVerdict(ev, from, t) }
	if ok then runRules(tracker, run, enc, encounterID, t) end
end

-- A wipe at t: it counts when the conditions 1-3 are met (AFK at the end does not take it away).
local function failedPull(tracker, state, at, enc, encounterID, t)
	local difficulty = enc and enc.d or at.difficultyID
	local run = runFor(state, at.instanceID, difficulty, at.instanceType == "raid", encounterID, t)
	local ok, reason = false, "PRESENCE"
	if enc then
		ok, reason = eligibility(enc, at, t)
	end
	if ok or reason == "AFK" then
		run.wipes[encounterID] = (run.wipes[encounterID] or 0) + 1
	else
		tracker:Skip(reason)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The AFK time of the open encounter
---------------------------------------------------------------------------------------------------------------------
-- Takes the reading `afk` (true, false, or nil when the client hides it) at t into the open encounter.
local function setAFK(enc, afk, t)
	if afk == true then
		enc.af = enc.af or t
	elseif afk == false and finite(enc.af) then
		enc.afk = (finite(enc.afk) and enc.afk or 0) + mathMax(0, t - enc.af)
		enc.af = nil
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Game events
---------------------------------------------------------------------------------------------------------------------
local function onStart(tracker, encounterID)
	local state = tracker:State()
	state.enc = nil
	local id = whole(encounterID)
	if not id then return tracker:Skip("SECRET") end
	local at = here()
	if not at then return end   -- the end says why: a world boss is not Delver's
	local t = serverNow()
	local enc = { e = id, i = at.instanceID, d = at.difficultyID, a = t, afk = 0, g = at.maxPlayers,
		raid = at.instanceType == "raid", lfg = at.lfgID }
	setAFK(enc, ns.Compat.Unit.IsAFK("player"), t)
	readBossLevel(enc)
	state.enc = enc
end

local function onEnd(tracker, encounterID, _, _, _, success)
	local state = tracker:State()
	local enc = openEncounter(state)
	local id, result = whole(encounterID), whole(success)
	local at = here()
	if id and at and repeated(state, enc, at, id, serverNow()) then
		return tracker:Skip("REPEAT")   -- the run, and the pull of another boss already started, stay as they are
	end
	state.enc = nil   -- the pull is over
	if not id or not result then return tracker:Skip("SECRET") end
	if result ~= 0 and result ~= 1 then return tracker:Skip("NO_DATA") end
	if not at then return tracker:Skip("ELSEWHERE") end
	if enc and enc.e ~= id then enc = nil end
	if enc and enc.i ~= at.instanceID then return tracker:Skip("ELSEWHERE") end
	local t = serverNow()
	if enc then
		local afk = ns.Compat.Unit.IsAFK("player")
		-- Unreadable: the AFK requirement does not apply (I2), the open AFK time is not counted.
		if afk == nil then enc.af = nil else setAFK(enc, afk, t) end
		readBossLevel(enc)
	end
	if result == 1 then kill(tracker, state, at, enc, id, t) else failedPull(tracker, state, at, enc, id, t) end
end

local function onFlags(tracker)
	local enc = openEncounter(tracker:State())
	if enc then setAFK(enc, ns.Compat.Unit.IsAFK("player"), serverNow()) end
end

local function onBossUnits(tracker)
	local enc = openEncounter(tracker:State())
	if enc then readBossLevel(enc) end
end

-- A kill the client did not show (a disconnection, a spirit outside the instance, a /reload): the open encounter, no
-- longer in progress, that the lockout of the same instance says is done (🔍 I4). The conditions are judged on the
-- last saved state, and the time away counts as presence.
local function checkLost(tracker)
	if not tracker:On() then return end
	local at = here()
	if not at then return end   -- outside an instance the open encounter waits for the way back
	local state = tracker:State()
	local enc = openEncounter(state)
	if not enc then return end
	local t = serverNow()
	if enc.i ~= at.instanceID or t - enc.a > Delver.LOST_KILL_MAX_AGE then
		state.enc = nil
		return
	end
	if ns.Compat.Instance.EncounterInProgress() == true then return end
	if ns.Compat.Instance.LockoutDone(enc.i, enc.e, enc.d) ~= true then return end
	if not tracker:HasKey() then return end   -- the kill would be refused and the open encounter lost
	state.enc = nil   -- first, so that a second look never counts it again
	kill(tracker, state, at, enc, enc.e, t)
end

local function onEnteringWorld(tracker, isLogin, isReload)
	askSaved()
	checkLost(tracker)
	-- Back in a pull that still runs, and no longer AFK: when the AFK time ended is not known, so it is not counted.
	if (isLogin == true or isReload == true) and ns.Compat.Instance.EncounterInProgress() == true then
		local enc = openEncounter(tracker:State())
		if enc and ns.Compat.Unit.IsAFK("player") == false then enc.af = nil end
	end
	ns.Timers:After(Delver.LOST_CHECK_DELAY, function()
		if tracker:On() then askSaved() end   -- the client may know the instance only now
		checkLost(tracker)
	end, LOST_TAG)
end

---------------------------------------------------------------------------------------------------------------------
-- The tracker
---------------------------------------------------------------------------------------------------------------------
local function start(tracker)
	tracker:Listen("ENCOUNTER_START", function(...) onStart(tracker, ...) end)
	tracker:Listen("ENCOUNTER_END", function(...) onEnd(tracker, ...) end)
	tracker:Listen("PLAYER_FLAGS_CHANGED", function() onFlags(tracker) end, "player")
	tracker:Listen("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() onBossUnits(tracker) end)
	tracker:Listen("UPDATE_INSTANCE_INFO", function() onSaved(tracker) end)
	tracker:Listen("PLAYER_ENTERING_WORLD", function(...) onEnteringWorld(tracker, ...) end)
end

Delver.tracker = ns.Trackers.Register("delver", { switch = "delver", cat = "DEL", start = start, retry = checkLost })

-- A copy of the open run, nil when there is none.
function Delver:Run()
	local run = openRun(self.tracker:State())
	return run and copy(run) or nil
end
