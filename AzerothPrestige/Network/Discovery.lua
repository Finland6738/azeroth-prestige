-- Discovery: the hidden channel of the realm, which reaches who is in neither our guild nor our group (SPEC-06 §12.3,
-- M4.3). Lua 5.1.
-- It is joined some seconds after the login and out of combat, and taken out of every chat window. The player can switch
-- it off (Q42, the setting "net.channel", on when installed): then the client leaves it, and nothing is sent or read there.
--
--   Discovery.Target()       the number of the channel to write to, nil while the player is not in it
--   Discovery.Wanted()       true while the addon may be in the channel: the switch, the constant and the setting
--   Discovery.Count(now)     Router.lua: one of our messages came from the channel
--   Discovery.Rate(now)      messages a second in the last five minutes
--   Discovery.Interval(now)  minutes between two beacons on the channel: 15, 30 or 60, by the traffic
--   Discovery.Apply()        does what the setting says now
--
-- What only the game can confirm (V4) is in the constants below. Nothing runs here with the switch "network" off, and no
-- timer stays once the channel is joined or given up. A player who leaves the channel by hand stays out until the next
-- login or the next change of the setting.
local _, ns = ...
local Discovery = {}
ns.Discovery, ns.modules = Discovery, ns.modules or {}
ns.modules.Discovery = Discovery

local floor, max, min, find = math.floor, math.max, math.min, string.find
local Channel = ns.Compat.Channel

-- Constants of the build. CHANNEL = false: no channel at all. SHARDS: how many channels, "AzPrestige1" to "AzPrestige4"; who
-- writes uses the one of their key, everybody listens to all of them.
Discovery.CHANNEL = "AzPrestige"
ns.HiddenChannel.Tell(function() return Discovery.CHANNEL end)   -- the badges leave its messages alone
Discovery.SHARDS = 1
Discovery.LOGIN_WAIT = 10        -- seconds from the login to the join: the client's own channels take their numbers first
Discovery.CHECK = 3              -- seconds from a join to the look at how it went
Discovery.TRIES, Discovery.TRY_AGAIN = 3, 30
Discovery.SETTING = "net.channel"
-- The pace of the beacons
Discovery.INTERVALS = { 15, 30, 60 }   -- minutes
Discovery.BUSY, Discovery.CALM = 20, 16   -- messages a second: above the first a longer interval, a shorter one only if
                                          -- the traffic would then stay below the second
Discovery.WINDOW = 300           -- seconds of traffic measured, and between two changes: what a change did is seen first

local SLICE = 30                 -- seconds of each part of the window
local LEAST = 60                 -- a shorter measure counts as one of this length
local TIMER, COMBAT = "net.channel", "net.channel.combat"

local started, loginAt = false, 0
local state, tries = "off", 0    -- off, waiting, joining, joined, refused
local slices, since = {}, nil    -- slice number -> messages; when the measure began
local level, changedAt = 1, nil

local serverNow = ns.Clock.Server

---------------------------------------------------------------------------------------------------------------------
-- The channel
---------------------------------------------------------------------------------------------------------------------

function Discovery.Wanted()
	return started and Discovery.CHANNEL ~= false and ns.Config:Setting(Discovery.SETTING) ~= false
end

-- The names of the channels to be in.
function Discovery.Names()
	local names = {}
	if Discovery.CHANNEL then
		for i = 1, Discovery.SHARDS do names[i] = Discovery.CHANNEL .. i end
	end
	return names
end

-- The name of the channel we write to.
function Discovery.Own()
	if not Discovery.CHANNEL then return nil end
	local key = Discovery.SHARDS > 1 and ns.Config:MyCharKey()
	return Discovery.CHANNEL .. (key and ns.Hash.Fast(key) % Discovery.SHARDS + 1 or 1)
end

function Discovery.Target()
	if not Discovery.Wanted() then return nil end
	return Channel.Number(Discovery.Own())
end

local function isIn()
	for _, name in ipairs(Discovery.Names()) do
		if not Channel.Number(name) then return false end
	end
	return true
end

local function hide()
	for _, name in ipairs(Discovery.Names()) do
		if Channel.Number(name) then Channel.Hide(name) end
	end
end

local join

-- How the join went: the client answers later, and does not say why it refuses.
local function look()
	if not Discovery.Wanted() then return end
	hide()   -- here and not only at the join: the client may have put the channel in a window since
	if isIn() then
		state = "joined"
		since = since or serverNow()
	elseif tries >= Discovery.TRIES then
		state = "refused"
		ns.Log.Warn("Discovery", "the channel could not be joined")
	else
		ns.Timers:After(Discovery.TRY_AGAIN, join, TIMER)
	end
end

local function joinNow()
	if not Discovery.Wanted() then return end
	state, tries = "joining", tries + 1
	for _, name in ipairs(Discovery.Names()) do
		if not Channel.Number(name) then Channel.Join(name) end
	end
	hide()
	ns.Timers:After(Discovery.CHECK, look, TIMER)
end

function join() ns.Timers:AfterCombat(joinNow, COMBAT) end

local function leaveNow()
	if Discovery.Wanted() then return end
	for _, name in ipairs(Discovery.Names()) do
		if Channel.Number(name) then Channel.Leave(name) end
	end
end

function Discovery.Apply()
	if not started then return end
	if Discovery.Wanted() then
		if state ~= "off" and state ~= "refused" then return end
		state, tries = "waiting", 0
		ns.Timers:After(max(0, loginAt + Discovery.LOGIN_WAIT - serverNow()), join, TIMER)
	else
		state, since, slices = "off", nil, {}
		ns.Timers:Cancel(TIMER)
		ns.Timers:AfterCombat(leaveNow, COMBAT)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The traffic and the interval
---------------------------------------------------------------------------------------------------------------------

function Discovery.Rate(now)
	now = now or serverNow()
	if not since then return 0 end
	local first, total = floor((now - Discovery.WINDOW) / SLICE) + 1, 0
	for at, n in pairs(slices) do
		if at < first then slices[at] = nil elseif at * SLICE <= now then total = total + n end
	end
	return total / min(Discovery.WINDOW, max(LEAST, now - since))
end

-- One step at a time, and never two within a window: everybody else changes too, and the new traffic is seen only then.
local function adapt(now)
	if not since or changedAt and now - changedAt < Discovery.WINDOW and now >= changedAt then return end
	local rate, steps = Discovery.Rate(now), Discovery.INTERVALS
	if rate > Discovery.BUSY and steps[level + 1] then
		level, changedAt = level + 1, now
	elseif steps[level - 1] and rate * steps[level] / steps[level - 1] < Discovery.CALM then
		level, changedAt = level - 1, now
	else
		return
	end
	ns.Log.Info("Discovery", "%.1f messages a second: a beacon every %d minutes", rate, steps[level])
end

function Discovery.Count(now)
	if not since then return end
	local at = floor(now / SLICE)
	local new = slices[at] == nil
	slices[at] = (slices[at] or 0) + 1
	if new then adapt(now) end
end

function Discovery.Interval(now)
	adapt(now or serverNow())
	return Discovery.INTERVALS[level]
end

---------------------------------------------------------------------------------------------------------------------
-- Start and report
---------------------------------------------------------------------------------------------------------------------

function Discovery:Start()
	if started then return end
	started, loginAt = true, serverNow()
	ns.Bus:On("CONFIG_CHANGED", function(path)
		-- the setting itself, or the table it is in
		if path == "account.settings." .. Discovery.SETTING or find(path, "^account%.settings%.net$") then
			Discovery.Apply()
		end
	end)
	Discovery.Apply()
end

-- Part of the section "Network" of /azp debug (Network/Comm.lua).
function Discovery:DebugLines()
	return { ("channel: %s, %.1f messages a second, a beacon every %d minutes"):format(
		Discovery.CHANNEL and state or "none in this build", Discovery.Rate(), Discovery.INTERVALS[level]) }
end

ns.OnEnable(function()
	if ns.Net:IsOn() then Discovery:Start() end   -- not without our prefix: the channel would serve nobody
end)
