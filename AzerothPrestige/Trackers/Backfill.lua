-- Trackers/Backfill: the one-time import at the first start on a character (SPEC-03 §7.9, §7.12.6, SPEC-01 §9.12.2,
-- §17, SPEC-11 Q26, Q27, R11). Lua 5.1. New in Azeroth Prestige (step M2.7), behind the switch "backfill".
--
-- A character that installs the addon late gets credit, once, for what the server can confirm: completed quests and
-- storylines, reputation standings, skill points, recipes, flight paths, explored areas, zones and continents. Every
-- imported entry is a one-time event of the tracker of its category with src = "BF" and tl = 2 (Corroborated), at the
-- time of the import, at 100% of its points: no anti-boost verdict, gmx = pl, and for the quests pl = l, so the
-- low-level divisor does not apply (Q27). The lifetime honorable kills are only saved (bf.hk), as the base of VAN_HK
-- for M5. Boss kills, PAT_SECRET, crafts, repeatable quests, social and trade events are never imported: the server
-- cannot confirm them. Legacy has no source until M0.9 (🔍 V7, risk R11), so there is no code for it.
--
-- Every source is still an assumption (🔍 I8, I9, I12, I13, I16, I17, SPEC-03 §7.12.10) until the M0 probe runs: the
-- client is read only through ns.Compat (guarded calls, a secret value becomes nil), and through the baselines the
-- trackers saved (recipes, flight maps, standings, ranks).
--
-- When: 15 s after CORE_READY, out of combat and out of instances. The work runs as one coroutine, resumed by a timer
-- once per frame, that gives the frame back after SLICE_ITEMS entries or SLICE_MS milliseconds (§17); in combat or in
-- an instance it waits RETRY seconds and looks again. A source is marked done in bf.done when it finishes: a /reload in
-- the middle starts the unfinished sources again, and the one-time keys already consumed are skipped, so nothing is
-- imported twice. A source whose category switch is off is left to do, and runs at the first start with it on.
--
-- Content (SPEC-03 §7.12.6): the quests source reads the storylines of Data/Quests.lua, the areas and taxi sources the
-- zones and continents of Data/Zones.lua, and these tables fill up from one version to the next (Q28, Q34). With
-- each of these sources done the backfill keeps the key of its content (Data's ContentKey); a start that finds another
-- key runs the source again, and only what the new content adds is imported (the one-time keys already consumed are
-- skipped), with the short line BF_LATE. A source done without a key (saved before this was added) runs again once.
-- The other sources read only the server and the trackers' baselines: done is done.
--
-- Late imports (Q27): the recipes can be read only with the profession window open, and the flight paths of a map
-- that C_TaxiMap.GetTaxiNodesForMap does not answer only at its flight master. Artisan and Pathfinder save what they
-- read as their baselines; after the first window or flight map the backfill imports what is new there, with a short
-- line (BF_LATE) and no welcome. The standings of factions that show later (a collapsed header) are imported the same
-- way.
--
-- Saved state, CharDB.trackers.bf (SPEC-04 §10.1):
--   started = t                 the first run
--   done = { [source] = t }     the sources finished
--   keys = { [source] = key }   the content key each source of CONTENT read when it finished
--   finished = t                the end of the last run
--   events = n                  the events imported, all runs
--   points = { [cat] = pp }     their points
--   welcomed = t                the welcome line was shown (once per character)
--   hk = n                      the lifetime honorable kills at the import (M5)
--   late = { [source] = n }     the events of the late imports
local ADDON, ns = ...
local Backfill = {}
ns.Backfill, ns.modules = Backfill, ns.modules or {}
ns.modules.Backfill = Backfill

local type, pairs, ipairs, tostring, pcall = type, pairs, ipairs, tostring, pcall
local mathMax, mathMin = math.max, math.min
local tsort, concat, tableRemove = table.sort, table.concat, table.remove
local co = coroutine

Backfill.DELAY = 15          -- seconds after CORE_READY (SPEC-01 §17)
Backfill.SLICE_MS = 4        -- the longest slice of work in a frame
Backfill.SLICE_ITEMS = 50    -- the most entries in a slice
Backfill.RETRY = 5           -- seconds before looking again, in combat or in an instance
Backfill.QUEST_WAIT = 5      -- seconds the client gets to load the data of quests without a level (🔍 I8)
Backfill.LATE_DELAY = 7      -- seconds after a profession window or a flight map before its late import: after the
                             -- tracker's own reading (Artisan.SCAN_DELAY + LEARN_WINDOW)
Backfill.TL = 2              -- Corroborated (SPEC-03 §7.9)
Backfill.SOURCES = { "quests", "reputation", "skills", "areas", "taxi", "recipes", "hk" }   -- "legacy" after M0.9
local TAG, LATE_TAG = "backfill", "backfill.late."

-- The tracker whose category each source feeds (nil: no category, the source only saves a number).
local TRACKER = { quests = "adventurer", reputation = "adventurer", skills = "artisan", recipes = "artisan",
	areas = "pathfinder", taxi = "pathfinder" }

-- What this session knows and does not save.
local session = {
	thread = nil,        -- the coroutine of the work
	jobs = {},           -- the jobs waiting: { kind = "run" } or { kind = "late", source = name }
	slice = nil,         -- { start, items } of the slice running now
	slices = 0,          -- the slices run
	longest = 0,         -- ms of the longest slice
	errors = 0,
	waiting = false,     -- Run found no character key: it runs again once the character is registered
}

local function serverNow() return ns.Compat.Time.Server() end
local function clock() return ns.Compat.Time.Precise() end

local function note(level, fmt, ...)
	local Log = ns.Log
	if Log and Log[level] then Log[level]("Backfill", fmt, ...) end
end

local function sortedKeys(set)
	local out = {}
	for key in pairs(set) do out[#out + 1] = key end
	tsort(out)
	return out
end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end

local function part(t, name)
	if type(t[name]) ~= "table" then t[name] = {} end
	return t[name]
end

-- true while the switch is on and the character's data can be written.
local function on()
	return ns.Features ~= nil and ns.Features.On("backfill") == true and ns.Config ~= nil
		and ns.Config:Char() ~= nil and not ns.Config:IsReadOnly("char")
end

-- CharDB.trackers.bf, created when missing (a part of the wrong type comes back empty, with an issue).
local function bfState()
	local db = ns.Config:Char()
	if type(db.trackers) ~= "table" then db.trackers = {} end
	local bf = db.trackers.bf
	if bf ~= nil and type(bf) ~= "table" then
		if ns.Config.Issue then ns.Config.Issue("char.trackers.bf: reset (expected table, got " .. type(bf) .. ")") end
		bf = nil
	end
	if bf == nil then
		bf = {}
		db.trackers.bf = bf
	end
	part(bf, "done")
	part(bf, "keys")
	part(bf, "late")
	part(bf, "points")
	return bf
end

-- The tables of Data/ each source reads, as the key of their content (nil: the source reads no Data/ table whose
-- entries decide what it imports). The recipes take only their value from Data/Professions.lua, never which ones.
local CONTENT = {
	quests = function() return "Q" .. ns.Quests.ContentKey() end,
	areas = function() return "Z" .. ns.Zones.ContentKey() end,
	taxi = function() return "Z" .. ns.Zones.ContentKey() end,
}

-- The key of the content a source reads now, nil for a source that reads only the server and the baselines.
function Backfill.ContentKey(source)
	local key = CONTENT[source]
	return key and key() or nil
end

-- true when the source is done with the content of this version: done, and done with the same content key.
local function isDone(bf, source)
	if not bf.done[source] then return false end
	local key = Backfill.ContentKey(source)
	return key == nil or bf.keys[source] == key
end

local function trackerOf(source)
	local name = TRACKER[source]
	return name and ns.Trackers.Get(name) or nil
end

-- A source runs only while the switch of its category is on (SPEC-03 §7.12.6).
local function sourceOn(source)
	local name = TRACKER[source]
	if not name then return true end
	local tracker = ns.Trackers.Get(name)
	return tracker ~= nil and tracker:On()
end

---------------------------------------------------------------------------------------------------------------------
-- Slices
---------------------------------------------------------------------------------------------------------------------
-- Called after every entry: gives the frame back once the slice is full (SLICE_ITEMS entries or SLICE_MS ms).
local function tick()
	local slice = session.slice
	if not slice then return end
	slice.items = slice.items + 1
	if slice.items >= Backfill.SLICE_ITEMS or clock() - slice.start >= Backfill.SLICE_MS then co.yield() end
end

-- Gives the frame back and asks to be resumed `seconds` later.
local function wait(seconds) co.yield(seconds) end

-- The run in progress: what it imported, also added at once to the saved totals (a /reload may come next).
local function newRun(bf) return { n = 0, points = {}, t = serverNow(), bf = bf } end

-- One Record of a source's tracker, as a backfill event.
local function record(run, tracker, ruleId, k, c)
	if not k then return nil end
	local ev = tracker:Record(ruleId, k, c, { t = run.t, tl = Backfill.TL, src = "BF" })
	if ev then
		local cat, pp, bf = tracker.cat, ev.pp or 0, run.bf
		run.n = run.n + 1
		run.points[cat] = (run.points[cat] or 0) + pp
		bf.events = (bf.events or 0) + 1
		bf.points[cat] = (bf.points[cat] or 0) + pp
	end
	return ev
end

---------------------------------------------------------------------------------------------------------------------
-- The sources: each returns false when the client did not answer (the source stays to do), else true
---------------------------------------------------------------------------------------------------------------------
local Source = {}

-- One completed quest: ADV_QUEST, or ADV_QUEST_ELITE in its place, never a repeatable one. A quest whose level is not
-- known yet goes to `waiting` (the client is asked for its data); on the second pass (waiting = nil) it is recorded
-- without l, worth the minimum of its rule (Q26).
local function importQuest(run, tracker, questID, waiting)
	local k = ns.Trackers.Key("q", questID)
	if not k or tracker:Consumed("ADV_QUEST", k) or tracker:Consumed("ADV_QUEST_ELITE", k) then return end
	local Adventurer = ns.Adventurer
	local traits = ns.Compat.Quests.Traits(questID) or {}
	local entry = ns.Quests.Quest(questID)
	if type(entry) == "table" then
		if entry.e ~= nil then traits.e = entry.e == true end
		if entry.rp ~= nil then traits.rp = entry.rp == true end
	end
	if Adventurer.Repeatable(traits) then return end
	local l = Adventurer.Level(questID, traits)
	if not l and waiting then
		ns.Compat.Quests.RequestLoad(questID)
		waiting[#waiting + 1] = questID
		return
	end
	local rule = Adventurer.Elite(traits) and "ADV_QUEST_ELITE" or "ADV_QUEST"
	record(run, tracker, rule, k, { l = l, pl = l })   -- pl = l: 100% of the points (Q27)
end

function Source.quests(run, tracker)
	local list = ns.Compat.Quests.AllCompleted()
	tick()
	if not list then return false end
	local completed, waiting = {}, {}
	for _, questID in ipairs(list) do
		completed[questID] = true
		importQuest(run, tracker, questID, waiting)
		tick()
	end
	if #waiting > 0 then
		wait(Backfill.QUEST_WAIT)
		for _, questID in ipairs(waiting) do
			importQuest(run, tracker, questID, nil)
			tick()
		end
	end
	-- The storylines of Data/Quests.lua whose quests are all completed (Q28).
	for _, chainId in ipairs(sortedKeys(ns.Quests.chains)) do
		local chain = ns.Quests.Chain(chainId)
		local k = ns.Trackers.Key("st", chainId)
		if k and type(chain) == "table" and type(chain.q) == "table" and #chain.q > 0 and type(chain.v) == "number"
			and not tracker:Consumed("ADV_STORY", k) then
			local all = true
			for _, questID in ipairs(chain.q) do
				if not completed[questID] then all = false break end
			end
			if all then record(run, tracker, "ADV_STORY", k, { v = chain.v }) end
		end
		tick()
	end
	return true
end

-- ADV_REP_STANDING for every standing from Friendly to the current one (or the highest the tracker saw).
function Source.reputation(run, tracker)
	local Adventurer = ns.Adventurer
	local current = ns.Compat.Reputation.Reactions()
	local saved = tracker:State().rep
	saved = type(saved) == "table" and saved or {}
	local factions = {}
	for factionID in pairs(current) do factions[factionID] = true end
	for factionID in pairs(saved) do factions[factionID] = true end
	for _, factionID in ipairs(sortedKeys(factions)) do
		local a, b = current[factionID], saved[factionID]
		local top = mathMax(type(a) == "number" and a or 0, type(b) == "number" and b or 0)
		for s = Adventurer.FIRST_STANDING, mathMin(top, Adventurer.LAST_STANDING) do
			local k = ns.Trackers.Key("rep", factionID, s)
			if k and not tracker:Consumed("ADV_REP_STANDING", k) then
				record(run, tracker, "ADV_REP_STANDING", k, { s = s })
			end
			tick()
		end
		tick()
	end
	return true
end

-- ART_SKILL for every point from 1 to the rank (or the highest the tracker saw), ART_SKILL_MAX at the maximum.
function Source.skills(run, tracker)
	local Artisan, Key = ns.Artisan, ns.Trackers.Key
	local saved = tracker:State().skill
	saved = type(saved) == "table" and saved or {}
	for _, profession in ipairs(ns.Compat.Professions.List()) do
		local line, rank = profession.skillLine, profession.rank
		if rank >= 1 and rank <= Artisan.MAX_RANK then
			local before = saved[line]
			local top = mathMin(mathMax(rank, type(before) == "number" and before or 0), Artisan.MAX_RANK)
			local sec = profession.slot > Artisan.PRIMARY_SLOTS and 1 or nil
			for point = 1, top do
				local k = Key("sk", line, point)
				if k and not tracker:Consumed("ART_SKILL", k) then record(run, tracker, "ART_SKILL", k, { sec = sec }) end
				tick()
			end
			local k = Key("skm", line)
			if top >= ns.Professions.MAX_SKILL and k and not tracker:Consumed("ART_SKILL_MAX", k) then
				record(run, tracker, "ART_SKILL_MAX", k, nil)
			end
			tick()
		end
	end
	return true
end

-- ART_RECIPE, or ART_RECIPE_RARE in its place, for the recipes Artisan saved from the player's own windows.
function Source.recipes(run, tracker)
	local saved = tracker:State().recipes
	if type(saved) ~= "table" then return true end
	for _, recipeID in ipairs(sortedKeys(saved)) do
		local k = ns.Trackers.Key("rc", recipeID)
		if k and not tracker:Consumed("ART_RECIPE", k) and not tracker:Consumed("ART_RECIPE_RARE", k) then
			local rs, rare = ns.Artisan.RequiredSkill(recipeID)
			record(run, tracker, rare and "ART_RECIPE_RARE" or "ART_RECIPE", k, { rs = rs })
		end
		tick()
	end
	return true
end

-- PAT_FLIGHT for the nodes known on the continents' maps (C_TaxiMap.GetTaxiNodesForMap, 🔍 I13), and for the nodes
-- Pathfinder saved from the flight maps already opened.
function Source.taxi(run, tracker)
	local nodes = {}
	for _, mapID in ipairs(ns.Zones.Continents()) do
		for nodeID in pairs(ns.Compat.Taxi.KnownOnMap(mapID) or {}) do nodes[nodeID] = true end
		tick()
	end
	local saved = tracker:State().taxi
	for _, known in pairs(type(saved) == "table" and saved or {}) do
		if type(known) == "table" then
			for nodeID, v in pairs(known) do
				if v == true then nodes[nodeID] = true end
			end
		end
	end
	for _, nodeID in ipairs(sortedKeys(nodes)) do
		local k = ns.Trackers.Key("node", nodeID)
		if k and not tracker:Consumed("PAT_FLIGHT", k) then record(run, tracker, "PAT_FLIGHT", k, nil) end
		tick()
	end
	return true
end

-- PAT_AREA for every area of Data/Zones.lua explored at its sample point (🔍 I12: the client answers for a map other
-- than the current one), then PAT_ZONE_FULL and PAT_CONTINENT for what is now complete.
function Source.areas(run, tracker)
	local Zones, Key, Pathfinder = ns.Zones, ns.Trackers.Key, ns.Pathfinder
	local zoneIds = sortedKeys(Zones.zones)
	for _, zoneID in ipairs(zoneIds) do
		local zone = Zones.Zone(zoneID)
		for _, area in ipairs(type(zone) == "table" and type(zone.areas) == "table" and zone.areas or {}) do
			local k = type(area) == "table" and Key("area", area.a)
			if k and not tracker:Consumed("PAT_AREA", k) then
				local explored = ns.Compat.Map.ExploredAreas(zoneID, area.x, area.y)
				if explored and explored[area.a] then record(run, tracker, "PAT_AREA", k, nil) end
			end
			tick()
		end
	end
	for _, zoneID in ipairs(zoneIds) do
		local k = Key("zone", zoneID)
		if k and not tracker:Consumed("PAT_ZONE_FULL", k) and Pathfinder.ZoneComplete(zoneID) then
			record(run, tracker, "PAT_ZONE_FULL", k, nil)
		end
		tick()
	end
	for _, continentID in ipairs(Zones.Continents()) do
		local k = Key("cont", continentID)
		if k and not tracker:Consumed("PAT_CONTINENT", k) and Pathfinder.ContinentComplete(continentID) then
			record(run, tracker, "PAT_CONTINENT", k, nil)
		end
		tick()
	end
	return true
end

-- The lifetime honorable kills, saved for M5 (VAN_HK): no event in M2.
function Source.hk(_, _, bf)
	local n = ns.Compat.PvP.LifetimeHK()
	if not n then return false end
	bf.hk = n
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------------------------------------------------
-- "Bronze", "II" of the Global step now.
local function globalRank()
	local Ladder = ns.Ladder
	local step = Ladder.StepOf(ns.Ledger:GP(), true) or 1
	local _, divisionIndex, tierId = Ladder.StepInfo(step)
	return ns.L["RANK_" .. tierId], Ladder.DIVISIONS[divisionIndex]
end

local function say(text)
	if ns.addon and ns.addon.Print then ns.addon:Print(text) end
end

---------------------------------------------------------------------------------------------------------------------
-- Jobs
---------------------------------------------------------------------------------------------------------------------
-- The import of the first start (and of the sources left to do): every source not done whose category is on, in
-- order, also a source done with older content. At the end of the first one, the welcome: BACKFILL_DONE and one chat
-- line; a later run that imports something (a category switched on later, new content) gives the short line.
local function runJob()
	local bf = bfState()
	bf.started = bf.started or serverNow()
	local run = newRun(bf)
	for _, source in ipairs(Backfill.SOURCES) do
		if not isDone(bf, source) and sourceOn(source) then
			local key = Backfill.ContentKey(source)
			local finished = Source[source](run, trackerOf(source), bf)
			if not on() then return end   -- the data went read-only, or the switch went off, in the middle
			if finished then bf.done[source], bf.keys[source] = serverNow(), key end
		end
	end
	bf.finished = serverNow()
	if bf.welcomed == nil then
		bf.welcomed = serverNow()
		if ns.Bus then ns.Bus:Emit("BACKFILL_DONE", run.n, copy(run.points)) end
		local tier, division = globalRank()
		say(ns.L["BF_WELCOME"]:format(run.n, tier, division))
	elseif run.n > 0 then
		say(ns.L["BF_LATE"]:format(run.n))
	end
	note("Info", "import: %d event(s)", run.n)
end

-- A late import (Q27): what a tracker added to its baseline since the source was done.
local function lateJob(source)
	local bf = bfState()
	if not bf.done[source] or not sourceOn(source) then return end
	local run = newRun(bf)
	Source[source](run, trackerOf(source), bf)
	if not on() or run.n == 0 then return end
	bf.late[source] = (bf.late[source] or 0) + run.n
	say(ns.L["BF_LATE"]:format(run.n))
	note("Info", "late import of %s: %d event(s)", source, run.n)
end

local function work()
	while #session.jobs > 0 do
		local job = tableRemove(session.jobs, 1)
		if job.kind == "run" then runJob() else lateJob(job.source) end
		if not on() then
			session.jobs = {}
			return
		end
	end
end

-- In combat or in an instance the work waits (SPEC-01 §17).
local function blocked()
	return (ns.Restrictions and ns.Restrictions.InCombat() == true) or ns.Compat.Instance.Info() == true
end

local step

local function schedule(seconds)
	ns.Timers:After(seconds or 0, step, TAG)
end

-- One slice: resumes the coroutine until it gives the frame back, then asks for the next frame (or a later one).
step = function()
	local thread = session.thread
	if not thread then return end
	if not on() then
		session.thread, session.jobs = nil, {}
		return
	end
	if blocked() then return schedule(Backfill.RETRY) end
	local start = clock()
	session.slice = { start = start, items = 0 }
	local ok, delay = co.resume(thread)
	session.slice = nil
	local spent = clock() - start
	session.slices = session.slices + 1
	if spent > session.longest then session.longest = spent end
	if not ok then
		session.errors = session.errors + 1
		session.thread, session.jobs = nil, {}
		note("Error", "import failed: %s", tostring(delay))
		return
	end
	if co.status(thread) == "dead" then
		session.thread = nil
		return
	end
	schedule(type(delay) == "number" and delay or 0)
end

-- Adds a job; starts the coroutine when none is running.
local function queue(job)
	for _, waiting in ipairs(session.jobs) do
		if waiting.kind == job.kind and waiting.source == job.source then return end
	end
	session.jobs[#session.jobs + 1] = job
	if session.thread then return end
	session.thread = co.create(work)
	schedule(0)
end

---------------------------------------------------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------------------------------------------------
-- Starts or resumes the import (CORE_READY + DELAY). Idempotent: nothing when the switch is off, the data is read-only,
-- an import is running, or every source whose category is on is done with the content of this version. Without a
-- character key it waits: the ledger would refuse every event, and the sources would be marked done with nothing imported
-- (ADR 0021). Returns true when a run was queued.
function Backfill:Run()
	if not on() then return false end
	session.waiting = ns.Config:MyCharKey() == nil
	if session.waiting then return false end
	local bf = bfState()
	local todo = false
	for _, source in ipairs(Backfill.SOURCES) do
		if not isDone(bf, source) and sourceOn(source) then todo = true end
	end
	if not todo then return false end
	queue({ kind = "run" })
	return true
end

-- A copy of the saved state: { started, finished, done = { [source] = t }, keys = { [source] = key }, events, points,
-- welcomed, hk, late }, plus the session's running, slices and longest (ms), and stale = { [source] = true } for the
-- sources done with older content; an empty table with the switch off.
function Backfill:Status()
	local db = ns.Config and ns.Config:Char()
	local saved = db and type(db.trackers) == "table" and type(db.trackers.bf) == "table" and db.trackers.bf or {}
	local out = copy(saved)
	out.done, out.late, out.points = out.done or {}, out.late or {}, out.points or {}
	out.keys = type(out.keys) == "table" and out.keys or {}
	out.stale = {}
	for _, source in ipairs(Backfill.SOURCES) do
		local key = Backfill.ContentKey(source)
		if out.done[source] and key ~= nil and out.keys[source] ~= key then out.stale[source] = true end
	end
	out.running = session.thread ~= nil
	out.slices, out.longest = session.slices, session.longest
	return out
end

-- English lines without player names: the switch, the sources done, the events, the late imports, the slices.
function Backfill:DebugLines()
	local status = self:Status()
	local done = {}
	for _, source in ipairs(Backfill.SOURCES) do
		done[#done + 1] = source .. (status.stale[source] and " to do again (new content)"
			or status.done[source] and " done" or " to do")
	end
	local late = {}
	for _, source in ipairs(sortedKeys(status.late)) do late[#late + 1] = source .. " " .. status.late[source] end
	return {
		("Switch backfill: %s%s"):format(ns.Features.On("backfill") and "on" or "off", status.running and ", running" or ""),
		"Sources: " .. concat(done, ", "),
		("Events %d, late %s, lifetime HK %s"):format(status.events or 0, #late > 0 and concat(late, ", ")
			or "none", tostring(status.hk or "-")),
		("Slices %d, longest %.1f ms, errors %d"):format(status.slices, status.longest, session.errors),
	}
end

---------------------------------------------------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------------------------------------------------
-- The late imports: a profession window or a flight map read by its tracker, a faction that showed later.
local events = LibStub("AceEvent-3.0"):Embed({})
local LATE = { TRADE_SKILL_SHOW = "recipes", TRADE_SKILL_LIST_UPDATE = "recipes", TAXIMAP_OPENED = "taxi",
	UPDATE_FACTION = "reputation" }

local function onLate(source)
	if not on() then return end
	ns.Timers:After(Backfill.LATE_DELAY, function()
		if on() then queue({ kind = "late", source = source }) end
	end, LATE_TAG .. source)
end

local function start()
	if not on() then return end
	for _, event in ipairs(sortedKeys(LATE)) do
		local source = LATE[event]
		pcall(events.RegisterEvent, events, event, function() onLate(source) end)
	end
	ns.Timers:After(Backfill.DELAY, function() Backfill:Run() end, TAG .. ".start")
end

if ns.Bus then
	ns.Bus:On("CORE_READY", start)
	ns.Bus:On("CHARACTER_REGISTERED", function()
		if session.waiting then Backfill:Run() end
	end)
end

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Backfill", function() return Backfill:DebugLines() end)
end
