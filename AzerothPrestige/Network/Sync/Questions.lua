-- The questions (PRQ): whom we ask for a profile, when, and what the answer does (SPEC-06 §12.3, D-61, M4.5, M4.7b). Lua 5.1. New
-- in Azeroth Prestige.
--
-- A beacon is enough for a badge, and one of the guild or of the channel never starts a question (D-61). The head (1) is asked
-- of who is in our group, once, when their beacon there has a hash that is not the one of the head we have; the whole (2) when
-- the player opens that profile. What arrives goes to ns.ProfileStore, which judges it. With the traffic level "low" only an
-- opened profile is asked for.
--
-- A question has one number, 1 or 2, and nothing of the player: that is all this file puts in a message.
local _, ns = ...
local Questions = {}
ns.SyncQuestions, ns.modules = Questions, ns.modules or {}
ns.modules.SyncQuestions = Questions

local pairs, next = pairs, next
local max, min, huge = math.max, math.min, math.huge
local Compat, Net, Router, Common = ns.Compat, ns.Net, ns.Router, ns.SyncCommon
local RATES, stats, between, isLow, isHeard = Common.RATES, Common.stats, Common.Between, Common.IsLow, Common.IsHeard
local steadyNow, tally = ns.Clock.Steady, ns.Values.Tally

local ASK = "net.ask"
local OPENED, SHOWN, MEMBER = 1, 2, 3   -- whose question goes first: a profile opened, a row of a page, one of the group

local member = {}                             -- key -> true: of the group, asked for the head since we are in it
local wanted, order = {}, 0                   -- key -> { level, rank, order, from = not before, second }
local asking, open = {}, 0                    -- key -> true while its question is open
local nextAsk = 0                             -- when a question may leave
local rest, restCount = {}, 0                 -- key -> { [level] = not again before, silent = the same for both }
local pumping = false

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

-- For a player who looks: the whole of a profile that was opened, or the head for a row of a page.
function Questions.Want(key, asked) return want(key, asked, asked == 2 and OPENED or SHOWN) end

function Questions.IsAsking(key) return wanted[key] ~= nil or asking[key] == true end

-- How many wait for their turn, and how many for their answer.
function Questions.Counts()
	local waits = 0
	for _ in pairs(wanted) do waits = waits + 1 end
	return waits, open
end

-- Data is asked only when it is needed (D-61): the beacons of the guild and of the channel only tell us something. Of those
-- in our group we want the head, once while we are in it.
function Questions.OnBeacon(data, from, info)
	if not ns.ProfileStore:Beacon(from, data, Compat.Time.Server()) then return end
	if info.dist == "GUILD" or info.dist == "CHANNEL" or member[from] then return end
	if not ns.ProfileStore:State(from) then return end
	member[from] = true   -- first: the question may leave, and fail, at once
	if not want(from, 1, MEMBER) then member[from] = nil end
end

-- We are in no group any more: who is met again is asked again. Only now: in a battleground or an open raid players come and go
-- all the time, and who comes back was asked already. A party that becomes a raid is the same stay.
function Questions.OnGroupLeft() member = {} end

-- A new traffic level: with "low" what waits to be asked and is not of an opened profile goes.
function Questions.OnTraffic()
	if not isLow() then return end
	for key, question in pairs(wanted) do
		if question.rank ~= OPENED then wanted[key], member[key] = nil, nil end
	end
	pump()
end
