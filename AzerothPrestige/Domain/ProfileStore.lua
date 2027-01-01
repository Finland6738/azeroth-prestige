-- ProfileStore: the profiles of the other players (SPEC-01 §9.19, SPEC-04 §10.2-§10.3, SPEC-05 §11.5, SPEC-06 §12.4, M4.4).
-- Lua 5.1. New in Azeroth Prestige.
--
-- It keeps one line of text for each player, decides which of two versions stays (G1-G18), marks a profile that cannot be
-- true (C1-C10) and takes profiles out when they are too many (E1-E6). It knows nothing of the messages: who receives them
-- (Network/Sync.lua, M4.5) gives the data of Codec.Decode and the key of the sender. Nothing here sends or asks.
--
--   ProfileStore:Beacon(key, hel, now)          first hand: the data of a HEL
--   ProfileStore:Head(key, head, now)           first hand: the data of a PRF; its sections are not looked at
--   ProfileStore:Detail(key, data, now)         first hand: the sections of a PRF whose head was given to Head just before
--   ProfileStore:Relay(key, head, relay, now)   second hand: the head of `key`, told by `relay`. No message of M4 calls it
--     -> true | false, reason: "OFF" the switch is off, "KEY" not a key or not the one in the data, "MINE" a character of
--        this account, "TIME" an impossible time or version, "DATA" a field that does not fit, "OLD" something newer is
--        known, "FULL" no room, "HEAD" the sections of a head that is not the stored one, "RELAY" who cannot be a relay,
--        "FIRST" first hand data is known, "LOWER" second hand that lowers, "DISAGREE" second hand unlike the one known
--   ProfileStore:Get(key) -> a copy, nil when unknown (fields: publicOf, below)
--   ProfileStore:Shown(key) -> peak, fc | nil   for a badge (M4.8), without a copy: read it, never change it
--   ProfileStore:State(key) -> stale, shares | nil   without a copy: whether the head is missing or not the one of the last
--                                               beacon, and whether the owner shares the detail; nil when unknown
--   ProfileStore:Count()   :Evict(now) -> true when it runs or waits   .Stats()   :DebugLines()
--
-- Saved in AzerothPrestigeDB.profiles[key], which is there only after the first profile (ADR 0017). The line has the
-- texts of Network/Codec.lua, the one file of Network/ that is read here, and only when it is used:
--   byte 1       "1", the format
--   2-7    N6    seen: when its owner was heard last, 0 for second hand
--   8      N1    src: 1 first hand, 2 second hand from two relays, 3 from one
--   9      N1    chk: the check this version fails, the first one; but one of the sections (C8-C10) goes before; 0 none
--   10     N1    old: the check C4, C5 or C6 that an earlier version failed, 0 none
--   11-16  N6    until: how long `old` counts
--   17-58        the fields of HEL
--   59-60  N2    bytes of the head, 0 without one
--   61-          the head of PRF, then what a later version added, which is kept as it is
-- The player can edit the file by hand: a line that cannot be read goes away without an error, and comes back with the next
-- message of its owner.
local _, ns = ...
local ProfileStore = {}
ns.ProfileStore, ns.modules = ProfileStore, ns.modules or {}
ns.modules.ProfileStore = ProfileStore

local type, pairs, ipairs, next, tostring = type, pairs, ipairs, next, tostring
local floor, max, min, sub = math.floor, math.max, math.min, string.sub
local Config, Ladder = ns.Config, ns.Ladder

-- The numbers of the plausibility checks (SPEC-05 §11.5), all here.
ProfileStore.LIMITS = {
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
local LIMITS = ProfileStore.LIMITS

-- The size (SPEC-04 §10.3)
ProfileStore.TARGET = 19000       -- what an eviction leaves
ProfileStore.TRIGGER = 20200      -- above this many it starts
ProfileStore.CEILING = 22000      -- no new profile from here on: an eviction waits for the end of a long fight
ProfileStore.TOPS = 1000          -- of each category and of the Global, never taken out
ProfileStore.RECENT = 7 * 86400   -- heard within: they go last
ProfileStore.LOGIN_WAIT = 30
ProfileStore.EVICT_AGAIN = 60     -- seconds between the starts of two evictions
ProfileStore.ROSTER_TRIES, ProfileStore.ROSTER_WAIT = 3, 10
ProfileStore.SEEN_STEP = 3600     -- `seen` is written once in this many seconds
ProfileStore.OPENED = 50          -- profiles kept read, at most twice as many
ProfileStore.DETAILS = 20         -- profiles whose sections are kept, for the session
ProfileStore.QUIET = 1            -- seconds between two PROFILE_CHANGED of one profile

local FORMAT = "1"
local AT_SEEN, AT_SRC, AT_CHK, AT_OLD, AT_UNTIL, AT_BEACON, AT_LENGTH, AT_HEAD = 2, 8, 9, 10, 11, 17, 59, 61
local AT_GP = AT_BEACON + 6       -- after `v` and `rv`
local KEY_TO_POINTS = 12          -- in the head, between the key and the points: `v`, `rv`, `cr`
local LAST_TIME = 64 ^ 6 - 1
local UNIT = 25                   -- profiles of one unit of work of the eviction
local EVICT, LOGIN, CHANGED = "profiles.evict", "profiles.login", "profiles.changed"
local CATEGORIES = Ladder.CATEGORIES
local SECTIONS = { "S", "E", "K", "A", "W" }

local started, count = false, 0
local young, aged, opened = {}, {}, 0   -- key -> { line, profile }: read lines in two generations
local details, detailCount, detailUse = {}, 0, 0   -- key -> { v, sections, use }
local relays = {}                       -- key -> who told the second hand profile; for the session
local told, again = {}, {}              -- key -> when PROFILE_CHANGED went out; changed since then
local lastEvict                         -- { at, removed, left, missing }
local stats = { accepted = {}, refused = {}, rewritten = 0, unreadable = 0 }

local jobs = LibStub("AzerothLib-Jobs-1.0"):New("AzerothPrestige", { quietErrors = true, onError = function(err)
	ns.Log.Error("Profiles", "the eviction failed: %s", tostring(err):sub(1, 160))
end })

local function serverTime() return ns.Compat.Time.Server() end
local function tally(list, name) list[name] = (list[name] or 0) + 1 end

-- The smaller of two numbers of checks, where 0 and nil are no check.
local function lowest(a, b)
	a, b = a or 0, b or 0
	if a == 0 or b == 0 then return max(a, b) end
	return min(a, b)
end

---------------------------------------------------------------------------------------------------------------------
-- The saved lines
---------------------------------------------------------------------------------------------------------------------
local function saved(create)
	local account = Config:Account()
	if not account then return nil end
	if create and type(account.profiles) ~= "table" then account.profiles = {} end
	return type(account.profiles) == "table" and account.profiles or nil
end

-- A version from the future would close the door to the true ones.
local function versionIsPossible(v, now)
	return v <= (now - ns.Codec.VERSION_EPOCH) / 60 + ns.Codec.VERSION_AHEAD
end

-- A line as { seen, src, chk, old, untilTime, beacon, hel, head (""), prf (nil without a head), tail }; nil when it cannot
-- be read. beacon and head are the texts, hel and prf their fields.
local function parse(key, line, now)
	local Codec = ns.Codec
	if type(line) ~= "string" or sub(line, 1, 1) ~= FORMAT then return nil end
	local number = Codec.ReadNumber
	local r = { seen = number(line, AT_SEEN, 6), src = number(line, AT_SRC, 1), chk = number(line, AT_CHK, 1),
		old = number(line, AT_OLD, 1), untilTime = number(line, AT_UNTIL, 6) }
	local length = number(line, AT_LENGTH, 2)
	if not (r.seen and r.src and r.chk and r.old and r.untilTime and length) then return nil end
	if r.src < 1 or r.src > 3 or r.chk > 10 or r.old > 10 or #line < AT_HEAD - 1 + length then return nil end
	local hel, after = Codec.ReadFields("HEL", line, AT_BEACON, AT_LENGTH - 1)
	if not hel or after ~= AT_LENGTH or not versionIsPossible(hel.v, now) then return nil end
	if length > 0 then
		local prf, last = Codec.ReadFields("PRF", line, AT_HEAD, AT_HEAD - 1 + length)
		if not prf or last ~= AT_HEAD + length or prf.key ~= key or prf.v > hel.v then return nil end
		r.prf = prf
	end
	r.hel, r.beacon = hel, sub(line, AT_BEACON, AT_LENGTH - 1)
	r.head, r.tail = sub(line, AT_HEAD, AT_HEAD - 1 + length), sub(line, AT_HEAD + length)
	return r
end

local function forget(profiles, key)
	profiles[key] = nil
	count = max(count - 1, 0)
	if details[key] then details[key], detailCount = nil, detailCount - 1 end
	relays[key] = nil
end

-- The profile of a key, read; nil when there is none. A line that cannot be read goes away here.
local function open(key, now)
	local profiles = saved()
	local line = profiles and profiles[key]
	if line == nil then return nil end
	local r = parse(key, line, now)
	if r then return r end
	stats.unreadable = stats.unreadable + 1
	forget(profiles, key)
	return nil
end

local function save(key, r)
	local write = ns.Codec.WriteNumber
	local profiles = saved(true)
	if profiles[key] == nil then count = count + 1 end
	profiles[key] = FORMAT .. write(r.seen, 6) .. write(r.src, 1) .. write(r.chk, 1) .. write(r.old, 1)
		.. write(r.untilTime, 6) .. r.beacon .. write(#r.head, 2) .. r.head .. r.tail
end

-- Heard again with nothing new: the line changes once an hour at most.
local function touch(key, r, now)
	if now - r.seen < ProfileStore.SEEN_STEP and now >= r.seen then return end
	r.seen = now
	save(key, r)
end

---------------------------------------------------------------------------------------------------------------------
-- PROFILE_CHANGED: at once, then at most once a second for each profile, with one timer for all
---------------------------------------------------------------------------------------------------------------------
local function monotonic() return ns.Compat.Time.Monotonic() or serverTime() end

local sweep
local function arm()
	if ns.Timers:Waiting(CHANGED) then return true end
	return ns.Timers:After(ProfileStore.QUIET, sweep, CHANGED) ~= nil
end

local function tell(key)
	if told[key] then
		again[key] = true
		return
	end
	if arm() then told[key] = monotonic() end
	ns.Bus:Emit("PROFILE_CHANGED", key)
end

function sweep()
	local now, due = monotonic(), {}
	for key, at in pairs(told) do
		if now - at >= ProfileStore.QUIET or now < at then due[#due + 1] = key end
	end
	for _, key in ipairs(due) do told[key] = nil end
	if next(told) then arm() end
	for _, key in ipairs(due) do
		if again[key] then
			again[key] = nil
			tell(key)
		end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Plausibility (SPEC-05 §11.5). Each gives the number of the first check that fails, or nil. Time is measured with the
-- version of the profile, never with the clock: everybody gives the same verdict, whenever the profile arrives.
---------------------------------------------------------------------------------------------------------------------
local function isUncovered(fl) return floor(fl / ns.Codec.FLAG_UNCOVERED) % 2 == 1 end

-- Whole days from one moment to another, the first counts.
local function days(seconds) return max(floor(seconds / 86400), 0) + 1 end

local function mayGain(cat, seconds)
	return (LIMITS.IMPORT[cat] or 0) + LIMITS.DAY_PP * days(seconds)
end

local function versionTime(v) return ns.Codec.VERSION_EPOCH + v * 60 end

-- C2 (the Global alone: a beacon has no start, so it gets the tolerance of the old ladder) and C7.
local function checkBeacon(hel)
	if ns.Ruleset.Get(hel.rv) and hel.peak.GP > Ladder.StepOf(hel.gp, true) + LIMITS.OLD_GLOBAL_STEPS then return 2 end
	return isUncovered(hel.fl) and 7 or nil
end

-- C1, C2, C3 and C7, on a head alone.
local function checkHead(head)
	if ns.Ruleset.Get(head.rv) then
		if ns.Scoring.GlobalPrestige(head.pts) ~= head.gp then return 1 end
		local old = head.cr < LIMITS.OLD_LADDER
		for _, cat in ipairs(CATEGORIES) do
			if head.peak[cat] > Ladder.StepOf(head.pts[cat]) + (old and LIMITS.OLD_STEPS or 0) then return 2 end
		end
		if head.peak.GP > Ladder.StepOf(head.gp, true) + (old and LIMITS.OLD_GLOBAL_STEPS or 0) then return 2 end
		for _, cat in ipairs(CATEGORIES) do
			if head.pts[cat] > mayGain(cat, versionTime(head.v) - head.cr) then return 3 end
		end
	end
	return isUncovered(head.fl) and 7 or nil
end

-- C4, C5 and C6, on a head and the one before it. Another start is another story: a new installation, a second computer.
-- Another ruleset counts the same events in another way.
local function checkChange(before, head)
	if before.cr ~= head.cr or before.rv ~= head.rv then return nil end
	local fell, grew = false, false
	for _, cat in ipairs(CATEGORIES) do
		local change = head.pts[cat] - before.pts[cat]
		-- A client that crashes forgets the session, and its player comes back with less: as much as a day can give.
		if -change > mayGain(cat, 0) then return 4 end
		if head.peak[cat] < before.peak[cat] and change >= 0 then return 4 end
		fell, grew = fell or change < 0, grew or change > 0
	end
	if head.peak.GP < before.peak.GP and not fell then return 4 end
	if ns.Ruleset.Get(head.rv) then
		for _, cat in ipairs(CATEGORIES) do
			if head.pts[cat] - before.pts[cat] > mayGain(cat, (head.v - before.v) * 60) then return 5 end
		end
	end
	if grew and head.dn == before.dn and head.dh == before.dh then return 6 end
	return nil
end

-- C8, C9 and C10, on the sections that came.
local function checkSections(data)
	local rows, events = data.sections.S, data.sections.E
	if rows and ns.Ruleset.Get(data.rv) then
		local sums, times = {}, {}
		for _, row in ipairs(rows) do
			local cat = sub(row.r, 1, 3)
			if row.pv > row.pp then return 8 end
			sums[cat] = (sums[cat] or 0) + row.pp
			times[row.r] = (times[row.r] or 0) + row.n
		end
		for _, cat in ipairs(CATEGORIES) do
			local pts = data.pts[cat]
			if pts - (sums[cat] or 0) > max(LIMITS.SUM_PP, pts * LIMITS.SUM_SHARE) then return 8 end
		end
		for _, total in ipairs(LIMITS.TOTALS) do
			local n = 0
			for _, rule in ipairs(total.rules) do n = n + (times[rule] or 0) end
			if n > total.most + (total.daily or 0) * days(versionTime(data.v) - data.cr) then return 9 end
		end
	end
	if events and ns.Ruleset.Get(data.rv) then
		local Codec = ns.Codec
		for _, event in ipairs(events) do
			local pl, gmx = event.pl, event.gmx
			if pl == Codec.LEVEL_UNREAD then pl = nil end
			if gmx == Codec.LEVEL_UNREAD then gmx = nil elseif gmx == Codec.LEVEL_SKULL then gmx = -1 end
			if event.pp > 0 and ns.Boost.ViolatesG({ pl = pl, gmx = gmx }) then return 10 end
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- What arrives
---------------------------------------------------------------------------------------------------------------------
local function refuse(why)
	tally(stats.refused, why)
	return false, why
end

local function accept(what)
	tally(stats.accepted, what)
	return true
end

-- The time of a message as a whole number when a profile of this key may be written, else nil and the reason.
local function admit(key, now)
	if not started then return nil, "OFF" end
	if not Config.IsCharKey(key) then return nil, "KEY" end
	if Config:IsMyChar(key) then return nil, "MINE" end
	if type(now) ~= "number" or not (now >= 0 and now + LIMITS.MARK <= LAST_TIME) then return nil, "TIME" end
	return floor(now)
end

-- What to write in `chk` for a profile whose head did not change: what its sections failed (C8-C10) stays, because the
-- other checks can be made again at any time, and the sections may be gone.
local function stillFails(r, failed)
	return r.chk >= 8 and r.chk or failed
end

local function isFull(r) return r == nil and count >= ProfileStore.CEILING end

-- The text of the fields of a message, nil and the reason.
local function textOf(kind, data, now)
	local text = ns.Codec.WriteFields(kind, data)
	if not text then return nil, "DATA" end
	if not versionIsPossible(data.v, now) then return nil, "TIME" end
	return text
end

-- An empty profile; what a later version wrote at the end of the line of `r` stays.
local function fresh(src, r)
	return { seen = 0, src = src, chk = 0, old = 0, untilTime = 0, head = "", tail = r and r.tail or "" }
end

-- The beacon that the owner of a head sends with it.
local function setBeaconOf(r, head, hash)
	r.hel = { v = head.v, rv = head.rv, gp = head.gp, peak = head.peak, fc = head.fc, vr = head.vr, h = hash, fl = head.fl,
		av = head.av }
	r.beacon = ns.Codec.WriteFields("HEL", r.hel)
end

local function written(key, r, now)
	if r.untilTime <= now then r.old, r.untilTime = 0, 0 end
	save(key, r)
	tell(key)
	if count > ProfileStore.TRIGGER and not (lastEvict and now - lastEvict.at < ProfileStore.EVICT_AGAIN
		and now >= lastEvict.at) then
		ProfileStore:Evict(now)
	end
end

function ProfileStore:Beacon(key, hel, now)
	local why, text
	now, why = admit(key, now)
	if not now then return refuse(why) end
	text, why = textOf("HEL", hel, now)
	if not text then return refuse(why) end
	local r = open(key, now)
	if isFull(r) then return refuse("FULL") end
	local chk = checkBeacon(hel)
	if r and r.src == 1 then
		if hel.v < r.hel.v then return refuse("OLD") end
		if hel.v == r.hel.v then
			if hel.h == r.hel.h then
				touch(key, r, now)
				return accept("same")
			end
			stats.rewritten = stats.rewritten + 1
		end
		-- What the head we have failed still counts, until the new head comes.
		if r.chk ~= 0 and r.prf then chk = stillFails(r, lowest(chk, checkHead(r.prf))) end
	else
		-- A head of second hand does not stay: it would pass for one its owner sent.
		r = fresh(1, r)
		relays[key] = nil
	end
	r.hel, r.beacon, r.chk, r.seen = hel, text, chk or 0, now
	written(key, r, now)
	return accept("beacon")
end

function ProfileStore:Head(key, head, now)
	local why, text
	now, why = admit(key, now)
	if not now then return refuse(why) end
	text, why = textOf("PRF", head, now)
	if not text then return refuse(why) end
	if head.key ~= key then return refuse("KEY") end
	local hash = ns.Codec.HeadHash(head)
	local r = open(key, now)
	if isFull(r) then return refuse("FULL") end
	if not r or r.src ~= 1 then
		r = fresh(1, r)
		relays[key] = nil
	end
	local before = r.prf
	local chk = checkHead(head)
	if before then
		if head.v < before.v then return refuse("OLD") end
		if text == r.head then
			if r.hel.v > head.v or r.hel.h == hash then
				touch(key, r, now)
				return accept("same")
			end
			chk = stillFails(r, chk)
		else
			if head.v == before.v then stats.rewritten = stats.rewritten + 1 end
			local failed = checkChange(before, head)
			if failed then r.old, r.untilTime = failed, now + LIMITS.MARK end
		end
	end
	if r.hel and r.hel.v > head.v then
		chk = lowest(chk, checkBeacon(r.hel))   -- an answer that came late, another head: the beacon is newer
	else
		setBeaconOf(r, head, hash)
	end
	r.head, r.prf, r.chk, r.seen = text, head, chk or 0, now
	written(key, r, now)
	return accept("head")
end

function ProfileStore:Detail(key, data, now)
	local why, text
	now, why = admit(key, now)
	if not now then return refuse(why) end
	text, why = textOf("PRF", data, now)
	if not text then return refuse(why) end
	local r = open(key, now)
	if not r or r.src ~= 1 or r.head ~= text then return refuse("HEAD") end
	local came = type(data.sections) == "table" and data.sections or {}
	local sections = {}
	for _, id in ipairs(SECTIONS) do
		if type(came[id]) == "table" then sections[id] = Config.Copy(came[id]) end
	end
	local had = details[key]
	if had then details[key], detailCount = nil, detailCount - 1 end
	if next(sections) == nil then
		if had then tell(key) end
		return accept("no detail")
	end
	detailUse = detailUse + 1
	details[key], detailCount = { v = data.v, sections = sections, use = detailUse }, detailCount + 1
	if detailCount > ProfileStore.DETAILS then
		local first
		for other, detail in pairs(details) do
			if not first or detail.use < details[first].use then first = other end
		end
		details[first], detailCount = nil, detailCount - 1
	end
	r.chk = checkSections({ v = data.v, rv = data.rv, cr = data.cr, pts = data.pts, sections = sections }) or r.chk
	written(key, r, now)
	return accept("detail")
end

local function lowers(known, head)
	if head.gp < known.hel.gp or head.peak.GP < known.hel.peak.GP then return true end
	for _, cat in ipairs(CATEGORIES) do
		if head.peak[cat] < known.hel.peak[cat] or known.prf and head.pts[cat] < known.prf.pts[cat] then return true end
	end
	return false
end

function ProfileStore:Relay(key, head, relay, now)
	local why, text
	now, why = admit(key, now)
	if not now then return refuse(why) end
	if not Config.IsCharKey(relay) or relay == key or Config:IsMyChar(relay) then return refuse("RELAY") end
	text, why = textOf("PRF", head, now)
	if not text then return refuse(why) end
	if head.key ~= key then return refuse("KEY") end
	local r = open(key, now)
	if isFull(r) then return refuse("FULL") end
	if r then
		if r.src == 1 then return refuse("FIRST") end
		if head.v < r.hel.v then return refuse("OLD") end
		if head.v == r.hel.v then
			if text ~= r.head then return refuse("DISAGREE") end
			if r.src == 3 then
				if relays[key] == nil then
					relays[key] = relay   -- a new session: who told it first is not known any more
				elseif relays[key] ~= relay then
					r.src, relays[key] = 2, nil
					written(key, r, now)
				end
			end
			return accept("same")
		end
		if lowers(r, head) then return refuse("LOWER") end
	end
	r = fresh(3, r)
	setBeaconOf(r, head, ns.Codec.HeadHash(head))
	r.head, r.prf, r.chk = text, head, checkHead(head) or 0
	relays[key] = relay
	written(key, r, now)
	return accept("relay")
end

---------------------------------------------------------------------------------------------------------------------
-- What others read
---------------------------------------------------------------------------------------------------------------------
-- key, src and seen as in the line; of the last beacon v, rv, gp, peak, fc, vr, h, fl and av; head: the fields of the
-- head, nil without one; stale: there is no head, or it is not the one of the beacon. ProfileStore:Get adds flagged, why
-- (the number of the first check that failed), markedUntil (when a mark of C4, C5 or C6 ends), and sections with
-- sectionsV, the version they belong to, when they came in this session.
local function publicOf(key, r)
	local p = { key = key, src = r.src, seen = r.seen, head = r.prf }
	for name, value in pairs(r.hel) do p[name] = value end
	p.stale = r.prf == nil or ns.Codec.HeadHash(r.prf) ~= r.hel.h
	return p
end

-- A read line stays good while the line is the same text, so nobody has to take it out of here.
local function read(key)
	local profiles = saved()
	local line = profiles and profiles[key]
	if line == nil then return nil end
	local entry = young[key] or aged[key]
	if not entry or entry.line ~= line then
		local r = open(key, serverTime())
		if not r then return nil end
		entry = { line = line, chk = r.chk, old = r.old, untilTime = r.untilTime, profile = publicOf(key, r) }
	end
	if young[key] ~= entry then
		if opened >= ProfileStore.OPENED then young, aged, opened = {}, young, 0 end
		if young[key] == nil then opened = opened + 1 end
		young[key] = entry
	end
	return entry
end

function ProfileStore:Get(key)
	if not started or not Config.IsCharKey(key) then return nil end
	local entry = read(key)
	if not entry then return nil end
	local profile = Config.Copy(entry.profile)
	local old = entry.untilTime > serverTime() and entry.old or 0
	local why = lowest(entry.chk, old)
	profile.flagged, profile.why = why ~= 0, why ~= 0 and why or nil
	profile.markedUntil = old ~= 0 and entry.untilTime or nil
	local detail = details[key]
	if detail then
		detailUse = detailUse + 1
		detail.use = detailUse
		profile.sections, profile.sectionsV = Config.Copy(detail.sections), detail.v
	end
	return profile
end

function ProfileStore:State(key)
	local entry = started and Config.IsCharKey(key) and read(key)
	if not entry then return nil end
	return entry.profile.stale, floor(entry.profile.fl / ns.Codec.FLAG_DETAIL) % 2 == 1
end

-- What a badge needs of the last beacon: the peaks and the category in evidence (1..8, 0 = the highest); nil when
-- unknown. The table is the store's own, to read and never to change: a tooltip asks many times a second, so no copy.
function ProfileStore:Shown(key)
	local entry = started and Config.IsCharKey(key) and read(key)
	if not entry then return nil end
	return entry.profile.peak, entry.profile.fc
end

function ProfileStore:Count() return count end

---------------------------------------------------------------------------------------------------------------------
-- The eviction (SPEC-04 §10.3). In slices, out of combat: azeroth-lib's Jobs gives it at most 4 ms of a frame.
---------------------------------------------------------------------------------------------------------------------
-- What it needs of a line, without reading all of it: seen, src, whether it is flagged, and where the points start (nil
-- without a head). nil when the line cannot be read.
local function glance(line, now)
	if type(line) ~= "string" or sub(line, 1, 1) ~= FORMAT then return nil end
	local number = ns.Codec.ReadNumber
	local seen, src, chk = number(line, AT_SEEN, 6), number(line, AT_SRC, 1), number(line, AT_CHK, 1)
	local old, untilTime = number(line, AT_OLD, 1), number(line, AT_UNTIL, 6)
	local length = number(line, AT_LENGTH, 2)
	if not (seen and src and chk and old and untilTime and length) then return nil end
	if src < 1 or src > 3 or chk > 10 or old > 10 then return nil end
	if seen > now + 86400 then seen = 0 end   -- not true: it would stay for ever
	local points
	if length > 0 then
		local key = number(line, AT_HEAD, 2)
		if not key then return nil end
		points = AT_HEAD + 2 + key + KEY_TO_POINTS
	end
	return seen, src, chk ~= 0 or old ~= 0 and now < untilTime, points
end

-- The order in which the profiles that may go do go: the group, then who was heard longest ago.
local function rankOf(line, now)
	local seen, src, flagged, points = glance(line, now)
	if not seen then return 0 end
	local group = 3
	if seen > now - ProfileStore.RECENT then group = 4
	elseif not points then group = 1
	elseif src == 3 or flagged then group = 2 end
	return group * 1e11 + seen
end

-- The `size` largest values that are put in, each with its item: a heap with the smallest on top.
local function newHeap(size) return { size = size, n = 0, value = {}, item = {} } end

local function put(heap, value, item)
	local values, items, n = heap.value, heap.item, heap.n
	local at
	if n < heap.size then
		at = n + 1
		heap.n = at
		while at > 1 do
			local up = floor(at / 2)
			if values[up] <= value then break end
			values[at], items[at] = values[up], items[up]
			at = up
		end
	else
		if n == 0 or value <= values[1] then return end
		at = 1
		while true do
			local down = 2 * at
			if down > n then break end
			if down < n and values[down + 1] < values[down] then down = down + 1 end
			if values[down] >= value then break end
			values[at], items[at] = values[down], items[down]
			at = down
		end
	end
	values[at], items[at] = value, item
end

-- The keys of the guild and of the friends. A guild whose list the client has not yet is asked for it, and waited for. All
-- the names are taken in one frame, at most 1 000: a list that changes its order between two frames would hide somebody.
local function companions(yield)
	local keys, Guild, Friends = {}, ns.Compat.Guild, ns.Compat.Friends
	local size = Guild.Size()
	for _ = 1, ProfileStore.ROSTER_TRIES do
		if size then break end
		Guild.Ask()
		yield(ProfileStore.ROSTER_WAIT)
		size = Guild.Size()
	end
	local names, n = {}, 0
	local function add(name)
		if name then n = n + 1 names[n] = name end
	end
	for i = 1, size or 0 do add(Guild.Member(i)) end
	for i = 1, Friends.Size() do add(Friends.Name(i)) end
	for i = 1, n do
		local key = Config.KeyOfName(names[i])
		if key then keys[key] = true end
		if i % UNIT == 0 then yield() end
	end
	return keys, size == nil
end

local function evict(yield)
	local friends, missing = companions(yield)
	local now = serverTime()
	local profiles = saved()
	if not profiles then return end

	-- All the keys at once: a table that gets new keys cannot be walked in slices.
	local keys, n = {}, 0
	for key in pairs(profiles) do
		n = n + 1
		keys[n] = key
	end
	local removed = 0
	local function remove(key)
		forget(profiles, key)
		removed = removed + 1
	end

	local number, tops = ns.Codec.ReadNumber, {}
	for i = 1, #CATEGORIES + 1 do tops[i] = newHeap(ProfileStore.TOPS) end
	for i = 1, n do
		local key = keys[i]
		local line = profiles[key]
		if line ~= nil then
			local seen, src, flagged, points = glance(line, now)
			if not seen or not Config.IsCharKey(key) then
				remove(key)
			elseif src ~= 3 and not flagged then
				local gp = number(line, AT_GP, 5) or 0
				if gp > 0 then put(tops[#CATEGORIES + 1], gp, i) end
				for c = 1, points and #CATEGORIES or 0 do
					local pp = number(line, points + 5 * (c - 1), 5) or 0
					if pp > 0 then put(tops[c], pp, i) end
				end
			end
		end
		if i % UNIT == 0 then yield() end
	end
	local kept = {}
	for _, heap in ipairs(tops) do
		for i = 1, heap.n do kept[heap.item[i]] = true end
		yield()
	end
	tops = nil

	-- Who goes: as many as there are too many, the first in the order of the groups.
	local leaving = newHeap(max(count - ProfileStore.TARGET, 0))
	for i = 1, n do
		local key = keys[i]
		local line = profiles[key]
		if line ~= nil and not kept[i] and not friends[key] then put(leaving, -rankOf(line, now), key) end
		if i % UNIT == 0 then yield() end
	end
	for i = 1, leaving.n do
		local key = leaving.item[i]
		local line = profiles[key]
		-- Not who was heard, or sent a head, while this was running.
		if line ~= nil and rankOf(line, now) <= -leaving.value[i] then remove(key) end
		if i % UNIT == 0 then yield() end
	end
	lastEvict.removed, lastEvict.left, lastEvict.missing = removed, count, missing
	ns.Log.Info("Profiles", "%d profiles taken out, %d left", removed, count)
end

function ProfileStore:Evict(now)
	if not started or count <= ProfileStore.TARGET then return false end
	if jobs:Waiting(EVICT) then return true end
	lastEvict = { at = type(now) == "number" and now or serverTime() }
	return jobs:Run(evict, EVICT) ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- Start and report
---------------------------------------------------------------------------------------------------------------------
-- No character of this account has a line, whoever wrote it (G14).
local function dropMine()
	local profiles, account = saved(), Config:Account()
	if not profiles or type(account.myChars) ~= "table" then return end
	for key in pairs(account.myChars) do
		if profiles[key] ~= nil then forget(profiles, key) end
	end
end

function ProfileStore:Start()
	if started then return end
	started = true
	for _ in pairs(saved() or {}) do count = count + 1 end
	dropMine()
	ns.Bus:On("CHARACTER_REGISTERED", dropMine)
	if count > ProfileStore.TARGET then
		ns.Timers:After(ProfileStore.LOGIN_WAIT, function() ProfileStore:Evict() end, LOGIN)
	end
end

-- A copy of the numbers of this session: { accepted, refused, rewritten, unreadable, details, eviction = nil or
-- { at, removed, left, missing } } (removed is nil until the eviction is over; missing: the guild had no list).
function ProfileStore.Stats()
	local copy = Config.Copy(stats)
	copy.details, copy.eviction = detailCount, Config.Copy(lastEvict)
	return copy
end

-- "A 3, B 1", in alphabetical order; "none" for an empty table.
local function counts(list)
	local parts = {}
	for name, n in pairs(list) do parts[#parts + 1] = ("%s %d"):format(name, n) end
	table.sort(parts)
	return parts[1] and table.concat(parts, ", ") or "none"
end

-- The section "Profiles" of /azp debug. Numbers only: never the name of a player.
function ProfileStore:DebugLines()
	if not started then return { "off" } end
	local now, sources, beacons, flagged = serverTime(), { 0, 0, 0 }, 0, {}
	for _, line in pairs(saved() or {}) do
		local seen, src, isFlagged, points = glance(line, now)
		if seen then
			sources[src] = (sources[src] or 0) + 1
			if not points then beacons = beacons + 1 end
			if isFlagged then
				local number = ns.Codec.ReadNumber
				local untilTime = number(line, AT_UNTIL, 6)
				tally(flagged, "C" .. lowest(number(line, AT_CHK, 1), now < untilTime and number(line, AT_OLD, 1)))
			end
		end
	end
	local lines = {
		("%d: %d first hand, %d from two relays, %d from one; %d without a head"):format(count, sources[1], sources[2],
			sources[3], beacons),
		"flagged: " .. counts(flagged),
		"accepted: " .. counts(stats.accepted),
		"refused: " .. counts(stats.refused),
		("same version, other content: %d; unreadable lines: %d; with sections: %d"):format(stats.rewritten,
			stats.unreadable, detailCount),
	}
	if lastEvict then
		lines[#lines + 1] = lastEvict.removed
			and ("last eviction: %d out, %d left%s"):format(lastEvict.removed, lastEvict.left,
				lastEvict.missing and ", without the list of the guild" or "")
			or "eviction: running or waiting"
	end
	return lines
end

ns.addon:AddDebugSection("Profiles", function() return ProfileStore:DebugLines() end)

ns.OnEnable(function()
	if ns.Features.On("network") then ProfileStore:Start() end
end)
