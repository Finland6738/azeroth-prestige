-- Sync: the player's own profile, the beacons that announce it, and the questions and answers that carry it (SPEC-06 §12.2,
-- §12.3, §12.7, M4.5), and the messages of the witnesses (M4.6). Lua 5.1. New in Azeroth Prestige.
--
-- A beacon (HEL) is enough for a badge, and one of the guild or of the channel never starts a question (D-61). The head
-- (PRQ 1) is asked of who is in our group, once, when their beacon there has a hash that is not the one of the head we have;
-- the whole (PRQ 2) when the player opens that profile. The answer is a PRF. What arrives goes to Domain/ProfileStore.lua,
-- which judges it. The confirmations (ATT, ATQ, ATA) are decided in Domain/Attestation.lua: here they only leave and arrive.
-- With the traffic level "low" (setting net.traffic, M4.11) the beacons come half as often and only an opened profile is
-- asked for.
--
--   Sync:Want(key, level) -> true | false, reason   asks a player for the head (1: a page shows them in a list; never for a
--       badge, which needs only the beacon) or for the whole (2: their profile was opened, and only then). true: the question
--       waits its turn; what comes is told by PROFILE_CHANGED.
--       reasons: OFF, LEVEL, KEY (not a key), MINE (a character of this account), TRIAL (this account cannot send),
--       UNHEARD (not heard lately, so nobody we may write to), LOW (the traffic level: nothing but an opened profile),
--       FRESH (we have it), SILENT (did not answer a short while ago)
--   Sync:Asking(key) -> true while a question about this player waits its turn or its answer. Every question ends with
--       PROFILE_QUESTION_ENDED(key, why): no why when the answer came.
--   Sync.Stats()   Sync:DebugLines()
--
-- What leaves this computer is only what is written in this file, in `assemble`, `alts`, `onWitnessQuestion` and `toWitnesses`:
-- the table of §12.7. The specification lists what must never leave; above all the other characters of the account, unless the
-- player publishes them, and the SIM events (Q22), which Ledger:Summary takes away from points and peaks.
--
-- With the switch "network" off nothing here runs: nothing is built, sent, timed or saved.
local _, ns = ...
local Sync = {}
ns.Sync, ns.modules = Sync, ns.modules or {}
ns.modules.Sync = Sync

local type, pairs, ipairs, pcall, next, tostring = type, pairs, ipairs, pcall, next, tostring
local floor, ceil, max, min, huge = math.floor, math.ceil, math.max, math.min, math.huge
local tsort = table.sort
local Codec, Config, Ladder, Net, Router, Discovery = ns.Codec, ns.Config, ns.Ladder, ns.Net, ns.Router, ns.Discovery
local Compat = ns.Compat
local Client = LibStub("AzerothLib-Client-1.0")

-- Every rate of SPEC-06 §12.2.8, in seconds unless it says otherwise.
Sync.RATES = {
	BUILD = 60,                     -- a profile is used this long before it is built again
	FIRST = { 10, 40 },             -- the first beacon, after the login: at random, so that a realm does not speak at once
	EVERY = 15, JITTER = 0.2,       -- minutes between two beacons (Discovery.Interval on the channel), 20% more or less
	LOW = 2,                        -- times that interval, with the traffic level "low"
	PROMOTION = 5,                  -- after the last of some promotions
	GROUP = { 3, 10 },              -- after entering a group, or when somebody does
	AGAIN = 60,                     -- between two beacons for a promotion, and between two for a group
	RETRY = 5, RETRY_MOST = 300,    -- a beacon that could not leave: then twice as long each time
	ASK = 2,                        -- between two questions
	OPEN = 15,                      -- questions without an answer yet
	WAIT = { 30, 120 },             -- for an answer: the head, the whole
	SILENT = 600,                   -- who did not answer is not asked again
	SECOND = { 30, 90 },            -- but one of the group once more, after this: a message was lost, or they were busy
	HEARD = 4 / 3,                  -- of the interval of the channel: who was heard longer ago may be gone
	ANSWER = { 30, 120 },           -- between two answers to one player: the head, the whole
	KEPT = 200,                     -- players remembered for the two lines above, before those that are over are forgotten
	PIECES = 50, PIECES_IN = 60,    -- pieces of answers in all, in this time
	CONFIRM = 30, CONFIRM_IN = 60,  -- answers to an ATQ in all, in this time. The pace of ATT and ATQ: Attestation.LIMITS
}
local RATES = Sync.RATES

local PLACES = { "GUILD", "CHANNEL", "GROUP" }
local BEACON, ASK, BUILD = "net.beacon", "net.ask", "net.profile"
local CATEGORIES = Ladder.CATEGORIES
local PIECE = { 249, 248 }             -- bytes of a message in one piece, and of each piece of a longer one (§12.1)
local MOST = { S = 64, E = 40, K = 5, A = 10 }
local OPENED, SHOWN, MEMBER = 1, 2, 3   -- whose question goes first: a profile opened, a row of a page, one of the group

local started, loginAt = false, 0
local stats = { built = 0, beacons = {}, asked = 0, answers = 0, failed = {}, sent = 0, ignored = {},
	confirmed = 0 }

local steadyNow, tally = ns.Clock.Steady, ns.Values.Tally
local function between(range) return range[1] + math.random() * (range[2] - range[1]) end
-- A whole number between low and high: with high = math.huge, infinity passes. Celebrations/Queue refuses it.
local function wholeWithin(v, low, high) return type(v) == "number" and v >= low and v <= high and v == floor(v) end

---------------------------------------------------------------------------------------------------------------------
-- The player's own profile
---------------------------------------------------------------------------------------------------------------------
-- mine = { at, key, v, hel, head, sections }: what leaves, ready for the codec
local mine
local versioned = false                -- this session has given the profile a version
local building, waiting = false, {}    -- who waits for a profile: fn(profile) or fn(nil, reason)

-- Why there is no profile to tell now, nil when there is one. Nothing is told before the client has said who the player is
-- (ADR 0021), nor before the recompute of the login. Data that is read only is of a later version of the addon, or its
-- migration failed: its numbers may mean something else.
local function blocked()
	if not started then return "OFF" end
	if Compat.Player.IsTrial() == true then return "TRIAL" end
	if not Compat.Player.Identified() or not Config.myKey or not ns.Ledger:IsRecounted() then return "WAIT" end
	if Config:IsReadOnly("char") then return "READONLY" end
	return nil
end

local function sharesDetail() return Config:Setting("net.detail") ~= false end
local function isLow() return Config:Setting("net.traffic") == "low" end

local function addonVersion()
	local a, b, c = tostring(ns.addon:Version()):match("^v?(%d+)%.(%d+)%.(%d+)")
	return { min(tonumber(a) or 0, 63), min(tonumber(b) or 0, 63), min(tonumber(c) or 0, 63) }
end

-- The category the player shows, 0 for the highest one.
local function featured(char)
	local chosen = type(char.settings) == "table" and char.settings.featuredCategory
	for i, cat in ipairs(CATEGORIES) do if cat == chosen then return i end end
	return 0
end

-- Whether the saved points are above those the ledger explains, by more than who receives forgives (SPEC-05 §11.5, C7, C8).
local function isUncovered(summary)
	local limits = ns.ProfileStore.LIMITS
	for _, cat in ipairs(CATEGORIES) do
		local pts = summary.points[cat]
		if pts - summary.covered[cat] > max(limits.SUM_PP, pts * limits.SUM_SHARE) then return true end
	end
	return false
end

local function level(v)
	if v == -1 then return Codec.LEVEL_SKULL end
	return wholeWithin(v, 1, Codec.LEVEL_SKULL - 1) and v or Codec.LEVEL_UNREAD
end

-- The counters, the last events and the best weeks. An event says its day, never its hour nor what it was about.
local function sectionsOf(summary)
	local S, E, K, rowOf = {}, {}, {}, {}
	for ruleId, rule in pairs(summary.rules) do
		if #ruleId <= 24 and ruleId:find("^[%w_]+$") then
			S[#S + 1] = { r = ruleId, n = min(rule.n, 64 ^ 4 - 1), pp = min(rule.pp, 64 ^ 5 - 1), pv = min(rule.pv, 64 ^ 5 - 1) }
		end
	end
	tsort(S, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.r < b.r
	end)
	for i = #S, MOST.S + 1, -1 do S[i] = nil end
	for i, row in ipairs(S) do rowOf[row.r] = i end
	for _, ev in ipairs(summary.recent) do
		if rowOf[ev.r] and #E < MOST.E then
			E[#E + 1] = { s = rowOf[ev.r], dy = ev.dy, pp = min(ev.pp, 64 ^ 4 - 1), pl = level(ev.pl), gmx = level(ev.gmx),
				tl = wholeWithin(ev.tl, 0, 3) and ev.tl or 0 }
		end
	end
	for week, pp in pairs(summary.weeks) do K[#K + 1] = { wk = week, pp = min(pp, 64 ^ 5 - 1) } end
	tsort(K, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.wk > b.wk
	end)
	for i = #K, MOST.K + 1, -1 do K[i] = nil end
	return { S = S, E = E, K = K, W = ns.Attestation.Rows(summary.confirmed) }
end

-- The other characters that the player publishes. Only if this one is published too: otherwise its profile would tell whose
-- character it is. Never a name of before a rename. Read when an answer leaves, so a change counts at once.
local function alts()
	local account, list = Config:Account(), {}
	local chars = account and account.myChars or {}
	local me = chars[Config.myKey]
	if type(me) ~= "table" or me.publicAlt ~= true then return nil end
	for key, entry in pairs(chars) do
		if key ~= Config.myKey and type(entry) == "table" and entry.publicAlt == true and entry.renamedTo == nil
			and Config.IsCharKey(key) then
			list[#list + 1] = key
		end
	end
	tsort(list)
	for i = #list, MOST.A + 1, -1 do list[i] = nil end
	return list[1] and list or nil
end

-- The version of a profile with this hash (§12.2.7). It rises when the hash changes, and at the first profile of a session:
-- after a crash, or on a second computer, the saved one is older than the one the others remember, and they would refuse the
-- beacon as old. One that is too far ahead comes from a clock that was wrong, and everybody would refuse it.
local function versionOf(char, hash)
	local minutes = max(floor((Compat.Time.Server() - Codec.VERSION_EPOCH) / 60), 0)
	local saved = char.profileVersion
	if not wholeWithin(saved, 1, minutes + Codec.VERSION_AHEAD - 1) then saved = nil end
	if versioned and saved and char.profileHash == hash then return saved end
	return max(minutes, (saved or 0) + 1)
end

-- The profile as it is now, or nil and the reason. In one go, after a job has read the ledger.
local function assemble()
	local why = blocked()
	if why then return nil, why end
	local Player, Ruleset, char = Compat.Player, ns.Ruleset, Config:Char()
	local digest, summary = ns.Ledger:Digest(), ns.Ledger:Summary()
	if not digest then return nil, "HASH" end
	local ratio = ns.Attestation.RatioOf(summary)
	local head = {
		key = Config.myKey, v = 1,
		rv = Ruleset.Get(char.rv) and char.rv or Ruleset.Current(),
		cr = max(char.createdAt or Compat.Time.Server(), Codec.FIRST_START),
		pts = summary.points, peak = summary.peak, gp = summary.gp,
		fc = featured(char), vr = ratio.total, vrc = ratio,
		cls = Player.ClassID(), race = Player.RaceID(), lvl = Player.Level(), fac = Player.Faction() or "N",
		gld = (Client.Guild()) or "",
		fl = (sharesDetail() and Codec.FLAG_DETAIL or 0) + (isUncovered(summary) and Codec.FLAG_UNCOVERED or 0),
		av = addonVersion(), dn = digest.n, dh = digest.h,
	}
	local text, _, field = Codec.WriteFields("PRF", head)
	if not text and field == "gld" then   -- too long, or with a sign that would be a colour: as if there was none
		head.gld = ""
		text, _, field = Codec.WriteFields("PRF", head)
	end
	if not text then return nil, "FIELD " .. tostring(field) end   -- the client has not said the class, the race or the level
	local hash = Codec.HeadHash(head)
	head.v = versionOf(char, hash)
	char.profileVersion, char.profileHash, versioned = head.v, hash, true
	stats.built = stats.built + 1
	return { at = steadyNow(), key = head.key, v = head.v, head = head, sections = sharesDetail() and sectionsOf(summary) or nil,
		hel = { v = head.v, rv = head.rv, gp = head.gp, peak = head.peak, fc = head.fc, vr = head.vr, h = hash, fl = head.fl,
			av = head.av } }
end

local function built(profile, why)
	local list = waiting
	building, waiting, mine = false, {}, profile
	for _, fn in ipairs(list) do
		local ok, err = pcall(fn, profile, why)
		if not ok then ns.Log.Error("Sync", "after a profile: %s", tostring(err):sub(1, 160)) end
	end
end

-- The ledger is read in pieces, at most 4 ms of a frame and 1 ms in a fight; what it gives is kept there, so the rest is short.
local function build(yield)
	local Ledger = ns.Ledger
	while yield and not Ledger:IsRead() do   -- an event that comes meanwhile makes it start again
		if not Ledger:Digest(yield) then break end   -- no bit library: `assemble` says so
		Ledger:Summary(yield)
	end
	built(assemble())
end

local jobs = LibStub("AzerothLib-Jobs-1.0"):New("AzerothPrestige", { quietErrors = true, onError = function(err)
	ns.Log.Error("Sync", "the profile was not built: %s", tostring(err):sub(1, 160))
	built(nil, "ERROR")
end })

-- Calls fn with the profile, at once when it was built in the last minute.
local function withProfile(fn)
	local why, now = blocked(), steadyNow()
	if why then return fn(nil, why) end
	if mine and mine.key == Config.myKey and now >= mine.at and now - mine.at < RATES.BUILD then return fn(mine) end
	waiting[#waiting + 1] = fn
	if building then return end
	building = true
	if not jobs:Run(build, BUILD, { combat = true }) then build() end
end

---------------------------------------------------------------------------------------------------------------------
-- The beacons
---------------------------------------------------------------------------------------------------------------------
local due, tries = {}, {}              -- a place, or "PROMOTION" -> when; how often in a row it could not leave
local sentAt, sentV = {}, {}           -- place -> when the last one went, and the version in it
local atOnce = {}                      -- place -> true: planned by a switch, not to be put off to the next period
local promotedAt                       -- when the last beacon for a promotion was due
local groupSize = 0
local member = {}                      -- key -> true: of the group, asked for the head since we are in it

local tick
local function arm()
	local first = huge
	for _, at in pairs(due) do first = min(first, at) end
	if first == huge then ns.Timers:Cancel(BEACON)
	else ns.Timers:After(max(first - steadyNow(), 0), tick, BEACON) end
end

-- Not later than it was.
local function plan(place, at)
	due[place] = min(due[place] or huge, at)
	arm()
end

-- It could not leave: the channel is not joined yet, a fight lasted longer than the message lives, the client said no.
local function again(place)
	tries[place] = (tries[place] or 0) + 1
	sentAt[place], sentV[place] = nil, nil
	plan(place, steadyNow() + min(RATES.RETRY * 2 ^ (tries[place] - 1), RATES.RETRY_MOST))
end

local function minutesOf(place)
	local minutes = place == "CHANNEL" and Discovery.Interval(Compat.Time.Server()) or RATES.EVERY
	return isLow() and minutes * RATES.LOW or minutes
end

local function period(place)
	return minutesOf(place) * 60 * between({ 1 - RATES.JITTER, 1 + RATES.JITTER })
end

-- Where the beacon of a place goes now: nil when there is nobody, false when there may be soon.
local function channelOf(place)
	if place == "GUILD" then return Client.Guild() and "GUILD" or nil end
	if place == "GROUP" then return Compat.Group.Channel() end
	if not Discovery.Wanted() then return nil end
	return Discovery.Target() and "CHANNEL" or false
end

local function announce(place, profile, promoted)
	if promoted and sentV[place] == profile.v then return end   -- nothing that the others can see has changed
	local now, dist = steadyNow(), channelOf(place)
	if dist == nil then
		if place == "GUILD" and not promoted then due[place] = now + period(place) end   -- there may be a guild then
		return
	end
	local told, failed = false, false
	local sent = dist and Net:Send("HEL", profile.hel, dist, nil, nil, function(how)
		if how == nil then tries[place] = 0
		elseif how == "REPLACED" then return
		elseif told then again(place)
		else failed = true end
	end)
	told = true
	if not sent or failed then return again(place) end
	tally(stats.beacons, place)
	sentAt[place], sentV[place], due[place] = now, profile.v, now + period(place)
end

function tick()
	local now, places = steadyNow(), {}
	local promoted = due.PROMOTION and due.PROMOTION <= now
	if promoted then
		due.PROMOTION, promotedAt = nil, now
		for _, place in ipairs(PLACES) do places[place] = "promoted" end
	end
	for _, place in ipairs(PLACES) do
		if due[place] and due[place] <= now then
			due[place] = nil
			local early = sentAt[place] and sentAt[place] + minutesOf(place) * 60 * (1 - RATES.JITTER)
			if place == "CHANNEL" and early and now < early and not atOnce[place] then   -- the channel got busy meanwhile
				due[place] = sentAt[place] + period(place)
			else
				places[place] = "due"
			end
			atOnce[place] = nil
		end
	end
	if next(places) then
		withProfile(function(profile)
			for _, place in ipairs(PLACES) do
				if places[place] then
					if profile then announce(place, profile, places[place] == "promoted") else again(place) end
				end
			end
			arm()
		end)
	end
	arm()
end

-- Some seconds after the last one, and with a profile that has it: the one in hand may be of before.
local function onPromotion()
	due.PROMOTION = max(steadyNow() + RATES.PROMOTION, loginAt + RATES.FIRST[1], promotedAt and promotedAt + RATES.AGAIN or 0,
		mine and mine.at + RATES.BUILD or 0)
	arm()
end

-- The names of a group can be secret, its size is not: a group that grows has somebody who has not heard us.
local function onGroup()
	local size = Compat.Group.Channel() and #Compat.Group.Units() + 1 or 0
	local grew = size > groupSize
	groupSize = size
	if size == 0 then
		-- Only now: in a battleground or an open raid players come and go all the time, and who comes back was asked already. A
		-- party that becomes a raid is the same stay.
		member = {}
		due.GROUP, sentV.GROUP = nil, nil
		arm()
	elseif grew then
		plan("GROUP", max(steadyNow() + between(RATES.GROUP), loginAt + RATES.FIRST[1],
			sentAt.GROUP and sentAt.GROUP + RATES.AGAIN or 0))
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The questions
---------------------------------------------------------------------------------------------------------------------
local wanted, order = {}, 0                   -- key -> { level, rank, order, from = not before, second }
local asking, open = {}, 0                    -- key -> true while its question is open
local nextAsk = 0                             -- when a question may leave
local rest, restCount = {}, 0                 -- key -> { [level] = not again before, silent = the same for both }
local pumping = false

local function isHeard(at)
	return at ~= nil and Compat.Time.Server() - at <= Discovery.Interval(Compat.Time.Server()) * 60 * RATES.HEARD
end

local function restOf(key, now)
	if not rest[key] then
		if restCount >= RATES.KEPT then   -- those that are over; at our pace the others are few
			for other, r in pairs(rest) do
				if max(r[1] or 0, r[2] or 0, r.silent or 0) <= now then rest[other], restCount = nil, restCount - 1 end
			end
		end
		rest[key], restCount = {}, restCount + 1
	end
	return rest[key]
end

-- The one to ask now, and when the next one can be asked if nobody can. Of those the player looks at, the last goes first: who
-- was seen long ago may be out of sight.
local function pick(now)
	local best, soonest
	for key, want in pairs(wanted) do
		if not asking[key] then
			local r = rest[key]
			local from = max(r and r[want.level] or 0, want.from or 0)
			if from > now then
				soonest = min(soonest or huge, from)
			elseif not best or want.rank < wanted[best].rank
				or want.rank == wanted[best].rank and want.order > wanted[best].order then
				best = key
			end
		end
	end
	return best, soonest
end

local pump

-- The end of a question, always once: the answer, or nil and why there is none. Another one for the same player may wait behind
-- it: who did not answer is not asked that one either, and it ends with this one.
local function ended(key, want, data, why)
	asking[key], open = nil, open - 1
	local now, asked = steadyNow(), want.level
	if data then
		stats.answers = stats.answers + 1
		restOf(key, now)[asked] = now + RATES.ANSWER[asked]   -- it would not answer before
		local at = Compat.Time.Server()
		if ns.ProfileStore:Head(key, data, at) and asked == 2 and ns.ProfileStore:Detail(key, data, at) then
			ns.Attestation:Verify(key)
		end
	else
		local behind = wanted[key]
		tally(stats.failed, why)
		if want.rank == MEMBER and why == "EXPIRED" then   -- our own lockdown kept it: back in line
			wanted[key] = wanted[key] or want
		elseif want.rank == MEMBER and why == "TIMEOUT" and not want.second then
			want.second, want.from = true, now + between(RATES.SECOND)
			if not behind or behind.rank == MEMBER then wanted[key] = want end   -- one the player looks at goes now, in its place
		else
			if why == "TIMEOUT" or why == "REFUSED" then
				restOf(key, now).silent = now + RATES.SILENT
				wanted[key] = nil
				if behind and behind.rank == MEMBER then member[key] = nil end   -- never asked: a beacon after the wait does it
			end
			if why ~= "TIMEOUT" then member[key] = nil end   -- it never left: their next beacon in the group asks again
		end
	end
	if not wanted[key] then ns.Bus:Emit("PROFILE_QUESTION_ENDED", key, not data and why or nil) end
	pump()
end

-- Asks; false when there was no need or no way.
local function ask(key, want)
	local sender, at = Router.SenderOf(key)
	if not sender or not isHeard(at) then
		member[key] = nil   -- a long lockdown: their next beacon in the group asks again
		return false
	end
	if want.level == 1 and ns.ProfileStore:State(key) == false then return false end   -- it came meanwhile
	if want.rank == MEMBER and not Compat.Group.Channel() then return false end         -- we left the group
	asking[key], open = true, open + 1
	local ok, why = Net:Ask("PRQ", { want = want.level }, sender, RATES.WAIT[want.level],
		function(data, info) ended(key, want, data, info) end)
	if not ok then
		asking[key], open, member[key] = nil, open - 1, nil
		tally(stats.failed, why)
		return false
	end
	stats.asked = stats.asked + 1
	return true
end

function pump()
	if pumping then return end
	pumping = true
	local now, wait = steadyNow(), nil
	while open < RATES.OPEN and next(wanted) do
		if now < nextAsk then
			wait = nextAsk - now
			break
		end
		local key, soonest = pick(now)
		if not key then
			wait = soonest and soonest - now
			break
		end
		local want = wanted[key]
		wanted[key] = nil
		if ask(key, want) then nextAsk = now + RATES.ASK
		else ns.Bus:Emit("PROFILE_QUESTION_ENDED", key, "UNSENT") end
	end
	pumping = false
	-- With every question open, or nobody but those asked already, the end of a question comes back here.
	if wait then ns.Timers:After(max(wait, 0), pump, ASK) else ns.Timers:Cancel(ASK) end
end

local function want(key, asked, rank)
	local sender, at = Router.SenderOf(key)
	if not sender or not isHeard(at) then return false, "UNHEARD" end
	if rank ~= OPENED and isLow() then return false, "LOW" end
	local now, r = steadyNow(), rest[key]
	local stale, shares = ns.ProfileStore:State(key)
	if asked == 2 and shares == false then asked = 1 end   -- there is no more than the head
	if stale == false and (asked == 1 or r and (r[2] or 0) > now) then return false, "FRESH" end
	if r and (r.silent or 0) > now then return false, "SILENT" end
	order = order + 1
	local had = wanted[key]
	if had then
		had.level, had.rank, had.order = max(had.level, asked), min(had.rank, rank), order
		if rank ~= MEMBER then had.from = nil end   -- the player looks at them: now
	else
		-- Who enters a group hears the same beacons as all the others: in the same order, they would all ask the same player.
		wanted[key] = { level = asked, rank = rank, order = rank == MEMBER and math.random() or order }
	end
	pump()
	return true
end

function Sync:Want(key, asked)
	if not started then return false, "OFF" end
	if asked ~= 1 and asked ~= 2 then return false, "LEVEL" end
	if not Config.IsCharKey(key) then return false, "KEY" end
	if Config:IsMyChar(key) then return false, "MINE" end
	if Compat.Player.IsTrial() == true then return false, "TRIAL" end
	return want(key, asked, asked == 2 and OPENED or SHOWN)
end

function Sync:Asking(key)
	return wanted[key] ~= nil or asking[key] == true
end

-- Data is asked only when it is needed (D-61): the beacons of the guild and of the channel only tell us something. Of those
-- in our group we want the head, once while we are in it.
local function onBeacon(data, from, info)
	if not ns.ProfileStore:Beacon(from, data, Compat.Time.Server()) then return end
	if info.dist == "GUILD" or info.dist == "CHANNEL" or member[from] then return end
	if not ns.ProfileStore:State(from) then return end
	member[from] = true   -- first: the question may leave, and fail, at once
	if not want(from, 1, MEMBER) then member[from] = nil end
end

---------------------------------------------------------------------------------------------------------------------
-- The answers
---------------------------------------------------------------------------------------------------------------------
local answered, answeredCount = {}, 0    -- key -> { [level] = when a question of theirs was taken }
local spent = {}                         -- { at, pieces } of the answers of the last minute
local pending = 0                        -- answers that wait for the profile: each is a piece at least

local function spentUntil(now)
	local total = 0
	for i = #spent, 1, -1 do
		if now - spent[i].at >= RATES.PIECES_IN or now < spent[i].at then table.remove(spent, i)
		else total = total + spent[i].pieces end
	end
	return total
end

local function reply(profile, asked, info)
	local data = {}
	for name, value in pairs(profile.head) do data[name] = value end
	if asked == 2 and profile.sections and sharesDetail() then
		data.sections = { S = profile.sections.S, E = profile.sections.E, K = profile.sections.K, W = profile.sections.W, A = alts() }
	end
	local text, why = Codec.Encode("PRF", info.seq, data)
	if not text then return tally(stats.ignored, why) end
	local pieces = #text <= PIECE[1] and 1 or ceil(#text / PIECE[2])
	local now = steadyNow()
	if spentUntil(now) + pieces > RATES.PIECES then return tally(stats.ignored, "MANY") end
	local ok, reason = Net:Send("PRF", data, "WHISPER", info.sender, info.seq)
	if not ok then return tally(stats.ignored, reason) end
	spent[#spent + 1] = { at = now, pieces = pieces }
	stats.sent = stats.sent + 1
end

-- Who asks too often, or when we have said enough, gets no answer. The limit for all goes first: so those we remember are few,
-- however many ask.
local function onQuestion(data, from, info)
	local asked = data.want == 2 and sharesDetail() and 2 or 1
	local now = steadyNow()
	if spentUntil(now) + pending >= RATES.PIECES then return tally(stats.ignored, "MANY") end
	local last = answered[from]
	if last and last[asked] and now - last[asked] < RATES.ANSWER[asked] and now >= last[asked] then
		return tally(stats.ignored, "OFTEN")
	end
	if not last then
		if answeredCount >= RATES.KEPT then
			for key, times in pairs(answered) do
				if now - max(times[1] or 0, times[2] or 0) >= RATES.ANSWER[2] then
					answered[key], answeredCount = nil, answeredCount - 1
				end
			end
		end
		last = {}
		answered[from], answeredCount = last, answeredCount + 1
	end
	last[asked] = now
	pending = pending + 1
	withProfile(function(profile, why)
		pending = pending - 1
		if profile then reply(profile, asked, info) else tally(stats.ignored, why) end
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The witnesses
---------------------------------------------------------------------------------------------------------------------
local confirmedFrom, confirmedCount = nil, 0   -- the answers to an ATQ of this minute

-- Whether we told the group of this event together with that player. It says with whom we played, so it follows the setting of
-- the detailed profile; without it there is no answer at all, which means the same as a no.
local function onWitnessQuestion(data, _, info)
	if not sharesDetail() then return tally(stats.ignored, "DETAIL") end
	local now = steadyNow()
	if not confirmedFrom or now - confirmedFrom >= RATES.CONFIRM_IN or now < confirmedFrom then
		confirmedFrom, confirmedCount = now, 0
	end
	if confirmedCount >= RATES.CONFIRM then return tally(stats.ignored, "MANY") end
	confirmedCount = confirmedCount + 1
	local ok, why = Net:Send("ATA", { a = ns.Attestation:Confirms(data.who, data.t, data.k) and 1 or 0 }, "WHISPER", info.sender,
		info.seq)
	if not ok then return tally(stats.ignored, why) end
	stats.confirmed = stats.confirmed + 1
end

local toWitnesses = {
	tell = function(data, dist, done) return Net:Send("ATT", data, dist, nil, nil, done) end,
	reach = function(key)
		local sender, at = Router.SenderOf(key)
		return sender ~= nil and isHeard(at)
	end,
	ask = function(key, data, done)
		local sender = Router.SenderOf(key)
		if not sender then return false, "UNHEARD" end
		return Net:Ask("ATQ", data, sender, RATES.WAIT[1], done)
	end,
}

---------------------------------------------------------------------------------------------------------------------
-- Start and report
---------------------------------------------------------------------------------------------------------------------
local events = LibStub("AceEvent-3.0"):Embed({})

-- A new traffic level: what is waiting to be asked and is not of an opened profile goes (with "low"), and the next beacons
-- of the guild and of the channel move to the new interval.
local function onTraffic()
	if isLow() then
		for key, question in pairs(wanted) do
			if question.rank ~= OPENED then wanted[key], member[key] = nil, nil end
		end
		pump()
	end
	for _, place in ipairs({ "GUILD", "CHANNEL" }) do
		if sentAt[place] and due[place] then due[place] = max(steadyNow() + RATES.RETRY, sentAt[place] + period(place)) end
	end
	arm()
end

local function onConfig(path)
	-- the category in evidence is in the beacon: told like a promotion, once after the last of some choices
	if path == "char.settings.featuredCategory" then return onPromotion() end
	local key = path:match("^account%.settings%.(.+)$")
	if key == "net" or key == "net.detail" then mine = nil end   -- at once: nobody waits a minute to stop sharing
	if key == "net" or key == "net.traffic" then onTraffic() end
	if key == "net" or key == "net.channel" then
		-- at once, not at the next periodic time: a switch turned on and off again and again gives one beacon a minute at most
		local at = max(steadyNow() + RATES.RETRY, loginAt + RATES.FIRST[1], sentAt.CHANNEL and sentAt.CHANNEL + RATES.AGAIN or 0)
		atOnce.CHANNEL, sentV.CHANNEL, tries.CHANNEL = true, nil, 0
		plan("CHANNEL", at)
	end
end

-- Another key is another player for everybody else. The beacons that waited for the client to say who we are leave soon.
local function onRegistered()
	mine, sentV = nil, {}
	local soon = false
	for _, place in ipairs(PLACES) do
		if (tries[place] or 0) > 0 then
			tries[place], soon = 0, true
			due[place] = min(due[place] or huge, steadyNow() + RATES.RETRY)
		end
	end
	if soon then arm() end
end

-- A trial account cannot send addon messages: said once in a session.
local trialSaid = false
local function warnTrial()
	if trialSaid or Compat.Player.IsTrial() ~= true then return end
	trialSaid = true
	ns.addon:Print(ns.L["TRIAL_NO_SEND"])
end

function Sync:Start()
	if started then return end
	started, loginAt = true, steadyNow()
	warnTrial()
	ns.Bus:On("RESTRICTIONS_CHANGED", function(name) if name == "trial" then warnTrial() end end)
	Router:On("HEL", onBeacon)
	Router:On("PRQ", onQuestion)
	Router:On("ATT", function(data, from) ns.Attestation:Heard(from, data.t, data.k) end)   -- Router.CHANNELS: of a group only
	Router:On("ATQ", onWitnessQuestion)
	ns.Attestation:Start(toWitnesses)
	ns.Bus:On("PROMOTION", onPromotion)
	ns.Bus:On("CONFIG_CHANGED", onConfig)
	ns.Bus:On("CHARACTER_REGISTERED", onRegistered)
	pcall(events.RegisterEvent, events, "GROUP_ROSTER_UPDATE", onGroup)
	local first = loginAt + between(RATES.FIRST)
	due.GUILD, due.CHANNEL = first, first
	if Compat.Group.Channel() then due.GROUP, groupSize = first, #Compat.Group.Units() + 1 end
	arm()
end

-- A copy of the numbers of this session: { built, beacons, asked, answers, failed, sent, ignored, confirmed, version, wanted,
-- open }.
function Sync.Stats()
	local copy, waits = Config.Copy(stats), 0
	for _ in pairs(wanted) do waits = waits + 1 end
	copy.version, copy.wanted, copy.open = mine and mine.v, waits, open
	return copy
end

-- Part of the section "Network" of /azp debug (Network/Comm.lua). Numbers only: never the name of a player.
function Sync:DebugLines()
	if not started then return {} end
	local now, parts = steadyNow(), {}
	for _, place in ipairs({ "GUILD", "CHANNEL", "GROUP", "PROMOTION" }) do
		if due[place] then parts[#parts + 1] = ("%s in %d s"):format(place, max(ceil(due[place] - now), 0)) end
	end
	local why = blocked()
	return {
		("my profile: %s, built %d time(s)"):format(why and "none (" .. why .. ")" or mine and "version " .. mine.v or "not built yet",
			stats.built),
		("beacons: %s; next: %s"):format(Net.Counts(stats.beacons), parts[1] and table.concat(parts, ", ") or "none"),
		("questions: %d asked, %d answered, %d open, %d waiting; without an answer: %s"):format(stats.asked, stats.answers, open,
			Sync.Stats().wanted, Net.Counts(stats.failed)),
		("answers: %d sent, %d for a witness, ignored: %s"):format(stats.sent, stats.confirmed, Net.Counts(stats.ignored)),
	}
end

ns.OnEnable(function()
	if Net:IsOn() then Sync:Start() end
end)
