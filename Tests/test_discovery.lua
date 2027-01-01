-- Network/Discovery.lua (M4.3, SPEC-06 §12.3): the hidden channel of the realm, the setting that switches it off (Q42), the
-- traffic and the interval of the beacons.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CHANNEL, SETTING = "AzPrestige1", "account.settings.net.channel"

local function with(change)
	before_boot(function(M)
		M.features = { network = true, delver = false, adventurer = false, pathfinder = false, artisan = false,
			backfill = false, ui = false, celebrations = false }
		M.SetServerTime(NOW)
		if change then change(M) end
	end)
end

local function D() return NS.Discovery end
local function isIn(name) return GetChannelName(name or CHANNEL) ~= 0 end
local function timers() return NS.Timers:Waiting("net.channel") == true or NS.Timers:Waiting("net.channel.combat") == true end

describe("the channel", function()
	with()

	it("is joined 10 s after the login, hidden, and then no timer stays", function()
		Mock.Advance(9)
		deepEq(Mock.chat.joins, {})
		eq(D().Target(), nil)
		Mock.Advance(2)
		deepEq(Mock.chat.joins, { CHANNEL })
		truthy(isIn())
		truthy(Mock.chat.Showing(CHANNEL), "the client puts it in the chat window")
		Mock.Advance(3)
		falsy(Mock.chat.Showing(CHANNEL))
		eq(D().Target(), 1)
		falsy(timers())
		Mock.Advance(600, 5)
		deepEq(Mock.chat.joins, { CHANNEL })
		contains(D():DebugLines()[1], "channel: joined")
	end)

	it("waits for the end of a fight", function()
		Mock.SetCombat(true)
		Mock.Advance(30)
		deepEq(Mock.chat.joins, {})
		Mock.SetCombat(false)
		Mock.Advance(1)
		deepEq(Mock.chat.joins, { CHANNEL })
	end)

	it("is not joined again after a /reload, and is hidden again", function()
		Mock.Advance(20)
		Mock.Reload()
		Mock.chat.shown[CHANNEL:lower()] = true
		Mock.Advance(20)
		eq(#Mock.chat.joins, 1)
		falsy(Mock.chat.Showing(CHANNEL))
		eq(D().Target(), 1)
	end)

	it("is tried three times, then given up until something changes", function()
		Mock.chat.joinIgnored = true
		Mock.Advance(300, 1)
		eq(#Mock.chat.joins, 3)
		falsy(timers())
		eq(D().Target(), nil)
		contains(D():DebugLines()[1], "channel: refused")
		Mock.chat.joinIgnored = false
		NS.Config:Set(SETTING, true)
		Mock.Advance(5)
		eq(D().Target(), 1)
	end)

	it("without the functions of the client nothing breaks", function()
		JoinTemporaryChannel, LeaveChannelByName, GetChannelName, ChatFrame_RemoveChannel, RemoveChatWindowChannel = nil
		Mock.Advance(300, 1)
		NS.Config:Set(SETTING, false)
		Mock.Advance(5)
		eq(D().Target(), nil)
		eq(#Mock.errors, 0)
		falsy(timers())
	end)

	it("a player who leaves it by hand stays out", function()
		Mock.Advance(20)
		LeaveChannelByName(CHANNEL)
		Mock.Advance(600, 5)
		falsy(isIn())
		eq(D().Target(), nil)
	end)
end)

describe("the setting (Q42)", function()
	with()

	it("is on when installed, and writes nothing until the player chooses", function()
		eq(NS.Config:Setting("net.channel"), true)
		Mock.Advance(20)
		eq(AzerothPrestigeDB.settings.net, nil)
		truthy(D().Wanted())
	end)

	it("off: the client leaves, on: it comes back, with no second wait of 10 s", function()
		Mock.Advance(20)
		truthy(NS.Config:Set(SETTING, false))
		falsy(isIn())
		falsy(D().Wanted())
		eq(D().Target(), nil)
		falsy(timers())
		Mock.Advance(600, 5)
		eq(#Mock.chat.joins, 1)
		contains(D():DebugLines()[1], "channel: off")
		truthy(NS.Config:Set(SETTING, true))
		Mock.Advance(1)
		truthy(isIn())
		Mock.Advance(5)
		falsy(Mock.chat.Showing(CHANNEL))
		falsy(timers())
	end)

	it("off at the login: never joined", function()
		NS.Config:Set(SETTING, false)
		Mock.Reload()
		Mock.Advance(300, 1)
		deepEq(Mock.chat.joins, {})
		eq(NS.Config:Setting("net.channel"), false)
	end)

	it("off and on again before the join keeps the 10 s", function()
		Mock.Advance(2)
		NS.Config:Set(SETTING, false)
		Mock.Advance(2)
		NS.Config:Set(SETTING, true)
		Mock.Advance(4)
		deepEq(Mock.chat.joins, {})
		Mock.Advance(4)
		deepEq(Mock.chat.joins, { CHANNEL })
	end)

	it("off in a fight: nothing more is sent there at once, and the client leaves when it ends", function()
		Mock.Advance(20)
		Mock.SetCombat(true)
		NS.Config:Set(SETTING, false)
		eq(D().Target(), nil)
		truthy(isIn())
		Mock.SetCombat(false)
		Mock.Advance(1)
		falsy(isIn())
	end)

	it("follows also its table, and no other setting", function()
		Mock.Advance(20)
		NS.Config:Set("account.settings.logLevel", "info")
		truthy(isIn())
		truthy(NS.Config:Set("account.settings.net", { channel = false }))
		falsy(isIn())
		falsy(NS.Config:Set(SETTING, "no"), "a boolean only")
	end)
end)

describe("the constants of the build", function()
	with()

	it("CHANNEL = false: no channel at all", function()
		D().CHANNEL = false
		D().Apply()
		Mock.Advance(300, 1)
		deepEq(Mock.chat.joins, {})
		eq(D().Target(), nil)
		falsy(timers())
		contains(D():DebugLines()[1], "none in this build")
	end)

	it("SHARDS = 4: listens to all of them and writes on its own", function()
		D().SHARDS = 4
		Mock.Advance(20)
		deepEq(Mock.chat.joins, { "AzPrestige1", "AzPrestige2", "AzPrestige3", "AzPrestige4" })
		local own = D().Own()
		eq(own, "AzPrestige" .. NS.Hash.Fast(NS.Config:MyCharKey()) % 4 + 1)
		eq(D().Target(), (GetChannelName(own)))
		for i = 1, 4 do falsy(Mock.chat.Showing("AzPrestige" .. i)) end
		NS.Config:Set(SETTING, false)
		for i = 1, 4 do falsy(isIn("AzPrestige" .. i)) end
	end)
end)

describe("the interval of the beacons", function()
	with()

	-- `rate` messages a second for `seconds`, with no timer running.
	local function traffic(rate, seconds)
		for _ = 1, seconds do
			Mock.StepClock(1)
			for _ = 1, rate do D().Count(GetServerTime()) end
		end
	end

	it("is 15 minutes, and measures nothing out of the channel", function()
		traffic(30, 120)
		eq(D().Rate(), 0)
		eq(D().Interval(), 15)
		Mock.Advance(20)
		traffic(10, 300)
		truthy(math.abs(D().Rate() - 10) < 0.5, D().Rate())
		eq(D().Interval(), 15)
	end)

	it("is 30 above 20 messages a second, then 60, one step in five minutes", function()
		Mock.Advance(20)
		traffic(25, 50)
		eq(D().Interval(), 30, "not enough seconds measured to divide by, but enough messages")
		traffic(25, 200)
		eq(D().Interval(), 30)
		traffic(25, 120)
		eq(D().Interval(), 60)
		traffic(25, 700)
		eq(D().Interval(), 60, "the longest")
	end)

	it("goes back only if the traffic would stay below 16 with the shorter one", function()
		Mock.Advance(20)
		traffic(25, 60)
		eq(D().Interval(), 30)
		traffic(9, 700)
		eq(D().Interval(), 30, "18 with the shorter one")
		traffic(7, 700)
		eq(D().Interval(), 15, "14")
	end)

	it("goes back also when nothing arrives any more", function()
		Mock.Advance(20)
		traffic(25, 400)
		eq(D().Interval(), 60)
		Mock.StepClock(301)
		eq(D().Interval(), 30)
		eq(D().Interval(), 30, "not twice at once")
		Mock.StepClock(301)
		eq(D().Interval(), 15)
	end)

	it("the router counts what the channel brings, good or not", function()
		Mock.Advance(20)
		for _ = 1, 120 do NS.Router.Receive("1XYZ00", "CHANNEL", "Jaina-Stormrage") end
		NS.Router.Receive("1XYZ00", "GUILD", "Jaina-Stormrage")
		eq(D().Rate(), 2)
	end)
end)
