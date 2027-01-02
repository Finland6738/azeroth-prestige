-- ProfileStore: the profiles of the other players (SPEC-01 §9.19, SPEC-04 §10.2-§10.3, SPEC-05 §11.5, SPEC-06 §12.4, M4.4).
-- Lua 5.1. New in Azeroth Prestige.
--
-- It keeps one line of text for each player in AzerothPrestigeDB.profiles[key], which is there only after the first profile
-- (ADR 0017). This file is the door: it decides which of two versions stays (G1-G18), writes, tells and answers. The rest is in
-- three pure parts, loaded before it:
--   Plausibility.lua  which profile cannot be true (C1-C10), and the numbers of the checks
--   Line.lua          how a saved line is written and read
--   Eviction.lua      who goes when they are too many (E1-E6)
-- It knows nothing of the messages: who receives them (Network/Sync/) gives the data of Codec.Decode and the key of the sender.
-- Nothing here sends or asks.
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
local _, ns = ...
local ProfileStore = {}
ns.ProfileStore, ns.modules = ProfileStore, ns.modules or {}
ns.modules.ProfileStore = ProfileStore

local type, pairs, ipairs, next, tostring = type, pairs, ipairs, next, tostring
local floor, max = math.floor, math.max
local Config, Codec, Ruleset = ns.Config, ns.Codec, ns.Ruleset
local Plausibility, Line, Eviction = ns.Plausibility, ns.ProfileLine, ns.ProfileEviction
local lowest = Plausibility.Lowest

ProfileStore.LIMITS = Plausibility.LIMITS   -- the numbers of the plausibility checks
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

local EVICT, LOGIN, CHANGED = "profiles.evict", "profiles.login", "profiles.changed"
local CATEGORIES = ns.Ladder.CATEGORIES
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

local serverTime = ns.Clock.Server
local tally = ns.Values.Tally

---------------------------------------------------------------------------------------------------------------------
-- The saved lines
---------------------------------------------------------------------------------------------------------------------
local function saved(create)
	local account = Config:Account()
	if not account then return nil end
	if create and type(account.profiles) ~= "table" then account.profiles = {} end
	return type(account.profiles) == "table" and account.profiles or nil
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
	local r = Line.Read(key, line, now)
	if r then return r end
	stats.unreadable = stats.unreadable + 1
	forget(profiles, key)
	return nil
end

local function save(key, r)
	local profiles = saved(true)
	if profiles[key] == nil then count = count + 1 end
	profiles[key] = Line.Write(r)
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
local steadyNow = ns.Clock.Steady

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
	if arm() then told[key] = steadyNow() end
	ns.Bus:Emit("PROFILE_CHANGED", key)
end

function sweep()
	local now, due = steadyNow(), {}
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
	if type(now) ~= "number" or not (now >= 0 and now + LIMITS.MARK <= Line.LAST_TIME) then return nil, "TIME" end
	return floor(now)
end

-- What to write in `chk` for a profile whose head did not change.
local function stillFails(r, failed)
	return Plausibility.IsOfSections(r.chk) and r.chk or failed
end

local function isFull(r) return r == nil and count >= ProfileStore.CEILING end

-- The text of the fields of a message, nil and the reason.
local function textOf(kind, data, now)
	local text = Codec.WriteFields(kind, data)
	if not text then return nil, "DATA" end
	if not Codec.VersionIsPossible(data.v, now) then return nil, "TIME" end
	return text
end

-- The beacon that the owner of a head sends with it.
local function setBeaconOf(r, head, hash)
	r.hel = { v = head.v, rv = head.rv, gp = head.gp, peak = head.peak, fc = head.fc, vr = head.vr, h = hash, fl = head.fl,
		av = head.av }
	r.beacon = Codec.WriteFields("HEL", r.hel)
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
	local chk = Plausibility.OfBeacon(hel, Ruleset)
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
		if r.chk ~= 0 and r.prf then chk = stillFails(r, lowest(chk, Plausibility.OfHead(r.prf, Ruleset))) end
	else
		-- A head of second hand does not stay: it would pass for one its owner sent.
		r = Line.New(1, r)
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
	local hash = Codec.HeadHash(head)
	local r = open(key, now)
	if isFull(r) then return refuse("FULL") end
	if not r or r.src ~= 1 then
		r = Line.New(1, r)
		relays[key] = nil
	end
	local before = r.prf
	local chk = Plausibility.OfHead(head, Ruleset)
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
			local failed = Plausibility.OfChange(before, head, Ruleset)
			if failed then r.old, r.untilTime = failed, now + LIMITS.MARK end
		end
	end
	if r.hel and r.hel.v > head.v then
		chk = lowest(chk, Plausibility.OfBeacon(r.hel, Ruleset))   -- an answer that came late, another head: the beacon is newer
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
	r.chk = Plausibility.OfSections({ v = data.v, rv = data.rv, cr = data.cr, pts = data.pts, sections = sections }, Ruleset) or r.chk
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
	r = Line.New(3, r)
	setBeaconOf(r, head, Codec.HeadHash(head))
	r.head, r.prf, r.chk = text, head, Plausibility.OfHead(head, Ruleset) or 0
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
	p.stale = r.prf == nil or Codec.HeadHash(r.prf) ~= r.hel.h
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
	return entry.profile.stale, floor(entry.profile.fl / Codec.FLAG_DETAIL) % 2 == 1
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
		if i % Eviction.UNIT == 0 then yield() end
	end
	return keys, size == nil
end

local function evict(yield)
	local friends, missing = companions(yield)
	local profiles = saved()
	if not profiles then return end
	local removed = 0
	Eviction.Run({ profiles = profiles, now = serverTime(), target = ProfileStore.TARGET, tops = ProfileStore.TOPS,
		recent = ProfileStore.RECENT, companions = friends, isKey = Config.IsCharKey, count = function() return count end,
		remove = function(key)
			forget(profiles, key)
			removed = removed + 1
		end }, yield)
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

local tallies = ns.Values.Tallies

-- The section "Profiles" of /azp debug. Numbers only: never the name of a player.
function ProfileStore:DebugLines()
	if not started then return { "off" } end
	local now, sources, beacons, flagged = serverTime(), { 0, 0, 0 }, 0, {}
	for _, line in pairs(saved() or {}) do
		local seen, src, isFlagged, points = Line.Glance(line, now)
		if seen then
			sources[src] = (sources[src] or 0) + 1
			if not points then beacons = beacons + 1 end
			if isFlagged then tally(flagged, "C" .. Line.Failed(line, now)) end
		end
	end
	local lines = {
		("%d: %d first hand, %d from two relays, %d from one; %d without a head"):format(count, sources[1], sources[2],
			sources[3], beacons),
		"flagged: " .. tallies(flagged),
		"accepted: " .. tallies(stats.accepted),
		"refused: " .. tallies(stats.refused),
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
