-- The beacons (HEL), which announce the player's profile: when one goes, and where (SPEC-06 §12.2.1, §12.2.8, M4.5). Lua 5.1. New
-- in Azeroth Prestige.
-- What is in a beacon is decided in Profile.lua, and sent here as it is. With the traffic level "low" (setting net.traffic,
-- M4.11) they come half as often.
local _, ns = ...
local Beacons = {}
ns.SyncBeacons, ns.modules = Beacons, ns.modules or {}
ns.modules.SyncBeacons = Beacons

local pairs, ipairs, next = pairs, ipairs, next
local ceil, max, min, huge = math.ceil, math.max, math.min, math.huge
local Compat, Net, Discovery, Common, Profile = ns.Compat, ns.Net, ns.Discovery, ns.SyncCommon, ns.SyncProfile
local Client = LibStub("AzerothLib-Client-1.0")
local RATES, stats, between, isLow = Common.RATES, Common.stats, Common.Between, Common.IsLow
local steadyNow, tally = ns.Clock.Steady, ns.Values.Tally

local PLACES = { "GUILD", "CHANNEL", "GROUP" }
local BEACON = "net.beacon"

local due, tries = {}, {}              -- a place, or "PROMOTION" -> when; how often in a row it could not leave
local sentAt, sentV = {}, {}           -- place -> when the last one went, and the version in it
local atOnce = {}                      -- place -> true: planned by a switch, not to be put off to the next period
local promotedAt                       -- when the last beacon for a promotion was due
local groupSize = 0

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
		Profile.With(function(profile)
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
function Beacons.OnPromotion()
	local builtAt = Profile.BuiltAt()
	due.PROMOTION = max(steadyNow() + RATES.PROMOTION, Common.startedAt + RATES.FIRST[1], promotedAt and promotedAt + RATES.AGAIN or 0,
		builtAt and builtAt + RATES.BUILD or 0)
	arm()
end

-- The names of a group can be secret, its size is not: a group that grows has somebody who has not heard us. size: with us, 0
-- without a group.
function Beacons.OnGroup(size)
	local grew = size > groupSize
	groupSize = size
	if size == 0 then
		due.GROUP, sentV.GROUP = nil, nil
		arm()
	elseif grew then
		plan("GROUP", max(steadyNow() + between(RATES.GROUP), Common.startedAt + RATES.FIRST[1],
			sentAt.GROUP and sentAt.GROUP + RATES.AGAIN or 0))
	end
end

-- A new traffic level: the next beacons of the guild and of the channel move to the new interval.
function Beacons.OnTraffic()
	for _, place in ipairs({ "GUILD", "CHANNEL" }) do
		if sentAt[place] and due[place] then due[place] = max(steadyNow() + RATES.RETRY, sentAt[place] + period(place)) end
	end
	arm()
end

-- The setting of the channel: at once, not at the next periodic time. A switch turned on and off again and again gives one beacon
-- a minute at most.
function Beacons.OnChannel()
	local at = max(steadyNow() + RATES.RETRY, Common.startedAt + RATES.FIRST[1], sentAt.CHANNEL and sentAt.CHANNEL + RATES.AGAIN or 0)
	atOnce.CHANNEL, sentV.CHANNEL, tries.CHANNEL = true, nil, 0
	plan("CHANNEL", at)
end

-- Another key is another player for everybody else. The beacons that waited for the client to say who we are leave soon.
function Beacons.OnRegistered()
	sentV = {}
	local soon = false
	for _, place in ipairs(PLACES) do
		if (tries[place] or 0) > 0 then
			tries[place], soon = 0, true
			due[place] = min(due[place] or huge, steadyNow() + RATES.RETRY)
		end
	end
	if soon then arm() end
end

-- The first ones. size: as OnGroup.
function Beacons.Start(size)
	local first = Common.startedAt + between(RATES.FIRST)
	due.GUILD, due.CHANNEL = first, first
	if size > 0 then due.GROUP, groupSize = first, size end
	arm()
end

-- When the next ones go, for the report: a list of texts.
function Beacons.Next()
	local now, parts = steadyNow(), {}
	for _, place in ipairs({ "GUILD", "CHANNEL", "GROUP", "PROMOTION" }) do
		if due[place] then parts[#parts + 1] = ("%s in %d s"):format(place, max(ceil(due[place] - now), 0)) end
	end
	return parts
end
