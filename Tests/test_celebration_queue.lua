-- Celebrations/Queue and Celebrations/Conditions (M3.8, SPEC-09 §15.2-§15.4, SPEC-11 Q4, Q6, Q7): every transition
-- of IDLE, QUEUED, WAITING, PLAYING and SUSPENDED, the acceptance cases A3, A4 and A5 (SPEC-10 §20), combining, the
-- intensity levels, the saved queue across /reload and logout, the summary after 24 hours, and every blocking
-- condition. The player is a stub the tests drive in place of the real one (M3.9, Tests/test_celebration_views.lua).

local function on() before_boot(function(M) M.features = { celebrations = true } end) end

-- A new client whose character already has this saved data (with the switches of the group).
local function saved(char)
	char.schema = 2
	T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = char } end)
end

local function Q() return NS.CelebrationQueue end
local function C() return NS.CelebrationConditions end
local function queue() return AzerothPrestigeCharDB.celebrationQueue end

-- A player that records what it is told. p.log = { "start:<id>:<level>", "suspend", "resume:<position>", "stop" }.
local function stub()
	local p = { log = {} }
	function p:Start(celebration, done)
		self.shown, self.done = celebration, done
		self.log[#self.log + 1] = ("start:%d:%s"):format(celebration.id, celebration.level)
	end
	function p:Suspend() self.log[#self.log + 1] = "suspend" end
	function p:Resume(position)
		self.position = position
		self.log[#self.log + 1] = "resume"
	end
	function p:Stop() self.log[#self.log + 1] = "stop" end
	function p:Starts()
		local n = 0
		for _, line in ipairs(self.log) do if line:find("^start:") then n = n + 1 end end
		return n
	end
	return p
end

-- The loading screen of the login gone, the settle over, and a stub player in place.
local function ready()
	Mock.LoadingScreen(false)
	Mock.Advance(2)
	local p = stub()
	truthy(Q().SetPlayer(p))
	return p
end

local function events()
	local seen = {}
	for _, name in ipairs({ "CELEBRATION_QUEUED", "CELEBRATION_STARTED", "CELEBRATION_ENDED" }) do
		NS.Bus:On(name, function(id, what) seen[#seen + 1] = ("%s:%d:%s"):format(name:sub(13), id, what) end)
	end
	return seen
end

local function promote(cat, from, to, src) NS.Bus:Emit("PROMOTION", cat, from, to, GetServerTime(), src) end

-- Past the combine window.
local function wait(seconds) Mock.Advance(seconds or 3.5) end

local function cats(celebration)
	local out = {}
	for i, item in ipairs(celebration.items) do out[i] = item.cat end
	return table.concat(out, ",")
end

describe("with the switch off", function()
	before_boot(function(M) M.features = { celebrations = false } end)

	it("listens to no promotion, saves nothing and registers no event", function()
		eq(NS.Bus:Count("PROMOTION"), 0)
		promote("DEL", 1, 2)
		eq(queue(), nil)
		local ok, why = Q().AddPromotion("DEL", 1, 2)
		eq(ok, false)
		eq(why, "OFF")
		ok, why = Q().AddApex("DEL", "KEEPER")
		eq(why, "OFF")
		eq(next(C().registered), nil)
		eq(NS.Timers:Waiting(Q().TAG), false)
		eq(Q().State(), "IDLE")
		contains(table.concat(Q():DebugLines(), "\n"), "off")
	end)

	it("leaves a saved queue as it is", function()
		saved({ celebrationQueue = {
			{ id = 4, kind = "promo", items = { { cat = "DEL", from = 1, to = 2, at = 5, n = 1 } } } } })
		eq(queue()[1].id, 4)
	end)
end)

describe("the states", function()
	on()

	it("starts IDLE, with no timer", function()
		local p = ready()
		eq(Q().State(), "IDLE")
		eq(Q().Current(), nil)
		eq(#Q().Pending(), 0)
		eq(NS.Timers:Waiting(Q().TAG), false)
		eq(p:Starts(), 0)
	end)

	it("IDLE -> QUEUED -> PLAYING after the combine window -> IDLE at the end", function()
		local p = ready()
		local seen = events()
		promote("DEL", 1, 2)
		eq(Q().State(), "QUEUED")
		eq(#queue(), 1)
		truthy(NS.Timers:Waiting(Q().TAG))
		Mock.Advance(2.5)
		eq(p:Starts(), 0, "inside the 3 seconds")
		Mock.Advance(1)
		eq(Q().State(), "PLAYING")
		eq(p.shown.level, "division")
		eq(p.shown.intensity, 1)
		eq(Q().Current().id, p.shown.id)
		eq(#queue(), 1, "the one that plays stays saved")
		truthy(p.done("done"))
		eq(Q().State(), "IDLE")
		eq(queue(), nil)
		eq(NS.Timers:Waiting(Q().TAG), false)
		deepEq(seen, { "QUEUED:1:division", "STARTED:1:division", "ENDED:1:done" })
	end)

	it("a skip ends it too, and done answers once", function()
		local p = ready()
		local seen = events()
		promote("DEL", 1, 2)
		wait()
		local done = p.done
		truthy(done("skip"))
		eq(done("done"), false)
		eq(Q().State(), "IDLE")
		eq(seen[#seen], "ENDED:1:skip")
		eq(#seen, 3)
	end)

	it("QUEUED -> WAITING while a condition holds -> QUEUED -> PLAYING after a settle", function()
		local p = ready()
		promote("DEL", 1, 2)
		eq(Q().State(), "QUEUED")
		Mock.SetCombat(true)
		eq(Q().State(), "WAITING")
		eq(Q().BlockedBy(), "combat")
		wait(10)
		eq(p:Starts(), 0)
		Mock.SetCombat(false)
		eq(Q().State(), "QUEUED")
		Mock.Advance(0.5)
		eq(p:Starts(), 0, "the settle")
		Mock.Advance(1)
		eq(Q().State(), "PLAYING")
	end)

	it("goes straight to WAITING for a promotion in a blocked moment", function()
		local p = ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		eq(Q().State(), "WAITING")
		eq(p:Starts(), 0)
	end)

	it("a block that returns during the settle waits again", function()
		local p = ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		wait()
		Mock.SetCombat(false)
		Mock.Advance(0.5)
		Mock.SetCombat(true)
		eq(Q().State(), "WAITING")
		Mock.Advance(1)
		Mock.SetCombat(false)
		Mock.Advance(0.5)
		eq(p:Starts(), 0)
		Mock.Advance(1)
		eq(p:Starts(), 1)
	end)

	it("PLAYING -> SUSPENDED when the map opens -> PLAYING from the same point", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait(3.25)
		eq(Q().State(), "PLAYING")
		Mock.Advance(1.5)
		Mock.ShowFrame("WorldMapFrame", true)
		Mock.Advance(0.3)
		eq(Q().State(), "SUSPENDED")
		eq(p.log[#p.log], "suspend")
		wait(30)
		Mock.ShowFrame("WorldMapFrame", false)
		Mock.Advance(0.5)
		eq(Q().State(), "SUSPENDED", "the settle")
		Mock.Advance(1)
		eq(Q().State(), "PLAYING")
		eq(p.log[#p.log], "resume")
		truthy(p.position > 1.5 and p.position < 2.3, "played " .. tostring(p.position))
		eq(p:Starts(), 1, "resumed, not started again")
	end)

	it("adds up the time played across two suspensions", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait(3.25)
		for _ = 1, 2 do
			Mock.Advance(2)
			Mock.SetCombat(true)
			eq(Q().State(), "SUSPENDED", "at once at the start of a fight")
			wait(20)
			Mock.SetCombat(false)
			Mock.Advance(1.5)
			eq(Q().State(), "PLAYING")
		end
		truthy(p.position > 4 and p.position < 5.5, "played " .. tostring(p.position))
	end)

	it("SUSPENDED -> IDLE when the player says it is done", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		Mock.SetCombat(true)
		truthy(p.done("done"))
		eq(Q().State(), "IDLE")
		eq(queue(), nil)
	end)

	it("plays the next one after the one that ended, with a pause", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		promote("PAT", 1, 2)
		eq(Q().State(), "PLAYING")
		eq(#queue(), 2, "what arrives while one plays does not join it")
		wait(10)
		eq(p:Starts(), 1)
		p.done("done")
		eq(Q().State(), "QUEUED")
		Mock.Advance(0.5)
		eq(p:Starts(), 1)
		Mock.Advance(1)
		eq(p:Starts(), 2)
		eq(cats(p.shown), "PAT")
	end)

	it("joins what arrives while one is suspended into the next one, not into it", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		Mock.ShowFrame("WorldMapFrame", true)
		Mock.Advance(0.3)
		promote("PAT", 1, 2)
		promote("ADV", 1, 2)
		eq(#Q().Pending(), 1)
		eq(cats(Q().Current()), "DEL")
		eq(cats(Q().Pending()[1]), "PAT,ADV")
		eq(Q().State(), "SUSPENDED")
		eq(p:Starts(), 1)
	end)

	it("keeps the queue without a player and polls only with one", function()
		Mock.LoadingScreen(false)
		Q().SetPlayer(nil)   -- the real player of M3.9 registers itself at login
		promote("DEL", 1, 2)
		wait(10)
		eq(Q().State(), "QUEUED")
		eq(#queue(), 1)
		eq(NS.Timers:Waiting(Q().TAG), false)
		local p = stub()
		Q().SetPlayer(p)
		Mock.Advance(2)
		eq(p:Starts(), 1)
	end)

	it("gives the celebration back to the queue when the player is taken away", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		Q().SetPlayer(nil)
		eq(p.log[#p.log], "stop")
		eq(Q().State(), "QUEUED")
		eq(Q().Current(), nil)
		eq(#queue(), 1)
		eq(p.done("done"), false, "the old callback is dead")
		local other = stub()
		Q().SetPlayer(other)
		Mock.Advance(2)
		eq(other:Starts(), 1)
		eq(Q().SetPlayer({}), false)
	end)

	it("takes a done called inside Start", function()
		local p = ready()
		function p:Start(_, done) done("done") end
		promote("DEL", 1, 2)
		wait()
		eq(Q().State(), "IDLE")
		eq(queue(), nil)
	end)

	it("drops a celebration whose player fails, and goes on", function()
		local p = ready()
		local seen = events()
		local start = p.Start
		function p:Start() error("broken scene") end
		promote("DEL", 1, 2)
		wait()
		eq(Q().State(), "IDLE")
		eq(seen[#seen], "ENDED:1:error")
		contains(table.concat(NS.Log.Lines(nil, "error"), "\n"), "broken scene")
		p.Start = start
		promote("DEL", 2, 3)
		wait()
		eq(p:Starts(), 1)
		function p:Suspend() error("no pause") end
		Mock.SetCombat(true)
		eq(Q().State(), "IDLE")
	end)

	it("works with a player that has only Start", function()
		Mock.LoadingScreen(false)
		Mock.Advance(2)
		local done
		Q().SetPlayer({ Start = function(_, _, d) done = d end })
		promote("DEL", 1, 2)
		wait()
		Mock.SetCombat(true)
		eq(Q().State(), "SUSPENDED")
		Mock.SetCombat(false)
		Mock.Advance(1.5)
		eq(Q().State(), "PLAYING")
		truthy(done("done"))
	end)

	it("names its five states", function()
		deepEq(Q().STATES, { "IDLE", "QUEUED", "WAITING", "PLAYING", "SUSPENDED" })
		eq(Q().COMBINE_WINDOW, 3)
		eq(Q().EXPIRY, 86400)
	end)
end)

describe("a client that does not say whether there is a fight (L.6)", function()
	before_boot(function(M)
		M.features = { celebrations = true }
		M.HideReturns("InCombatLockdown")
	end)

	it("makes the celebration wait, and plays it once the client answers", function()
		local p = ready()
		promote("DEL", 4, 5)
		wait(30)
		eq(p:Starts(), 0)
		eq(Q().BlockedBy(), "combat")
		Mock.HideReturns("InCombatLockdown", false)
		Mock.Advance(3)
		eq(p:Starts(), 1)
	end)
end)

describe("the acceptance cases", function()
	on()

	it("A3: a promotion during combat is celebrated only after PLAYER_REGEN_ENABLED", function()
		local p = ready()
		Mock.SetCombat(true)
		promote("DEL", 4, 5)
		wait(120)
		eq(p:Starts(), 0)
		eq(Q().State(), "WAITING")
		Mock.SetCombat(false)
		Mock.Advance(1.5)
		eq(p:Starts(), 1)
		eq(p.shown.level, "material")
	end)

	it("A4: a promotion with the gossip window open is celebrated when it closes", function()
		local p = ready()
		Mock.Fire("GOSSIP_SHOW")
		promote("ADV", 1, 2)
		wait(60)
		eq(p:Starts(), 0)
		eq(Q().BlockedBy(), "npc")
		Mock.Fire("GOSSIP_CLOSED")
		Mock.Advance(1.5)
		eq(p:Starts(), 1)
	end)

	it("A4: the same through the interaction manager, and from gossip to quest", function()
		local p = ready()
		Mock.Interact(3, true)
		Mock.Fire("GOSSIP_SHOW")
		promote("ADV", 1, 2)
		wait()
		Mock.Fire("GOSSIP_CLOSED")
		Mock.Fire("QUEST_DETAIL")
		Mock.Interact(3, false)
		wait()
		eq(p:Starts(), 0)
		Mock.Fire("QUEST_FINISHED")
		Mock.Advance(1.5)
		eq(p:Starts(), 1)
	end)

	it("A5: three promotions at once make one celebration, the Global first", function()
		local p = ready()
		promote("DEL", 32, 33)
		promote("PAT", 4, 5)
		promote("GP", 1, 2)
		wait()
		eq(p:Starts(), 1)
		eq(cats(p.shown), "GP,DEL,PAT")
		eq(p.shown.main.cat, "GP")
		eq(p.shown.level, "family", "the highest level of the three")
		eq(p.shown.items[1].level, "division")
		eq(p.shown.items[2].level, "family")
		eq(p.shown.items[3].level, "material")
		p.done("done")
		wait(10)
		eq(p:Starts(), 1)
	end)

	it("A5: the Ledger's own promotions combine", function()
		local p = ready()
		local db = AzerothPrestigeCharDB
		db.points.DEL, db.points.PAT, db.points.ADV = 400000, 300000, 20000
		NS.Ledger:Recompute()
		wait()
		eq(p:Starts(), 1)
		eq(p.shown.main.cat, "GP")
		eq(cats(p.shown), "GP,DEL,PAT,ADV")
	end)
end)

describe("combining", function()
	on()

	it("restarts the 3 seconds at every promotion", function()
		local p = ready()
		promote("DEL", 1, 2)
		Mock.Advance(2.5)
		promote("PAT", 1, 2)
		Mock.Advance(2.5)
		promote("ADV", 1, 2)
		eq(p:Starts(), 0)
		wait()
		eq(p:Starts(), 1)
		eq(#p.shown.items, 3)
	end)

	it("keeps promotions more than 3 seconds apart separate when nothing blocks", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		p.done("done")
		wait(5)
		promote("PAT", 1, 2)
		wait()
		eq(p:Starts(), 2)
		eq(cats(p.shown), "PAT")
	end)

	it("joins everything that gathered while blocked", function()
		local p = ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		wait(60)
		promote("PAT", 1, 2)
		wait(60)
		promote("DEL", 2, 6)
		Mock.SetCombat(false)
		wait()
		eq(p:Starts(), 1)
		eq(#p.shown.items, 2)
		local del = p.shown.items[1]
		eq(del.cat, "DEL")
		eq(del.from, 1)
		eq(del.to, 6)
		eq(del.n, 2)
		eq(del.level, "material")
	end)

	it("orders by the height of the rank, then by the order of the categories", function()
		local p = ready()
		promote("STE", 1, 9)
		promote("ADV", 1, 5)
		promote("VAN", 1, 5)
		Q().AddApex("MER", "CHALLENGER")
		Q().AddApex("ART", "KEEPER")
		wait()
		eq(cats(p.shown), "ART,MER,STE,VAN,ADV")
		eq(p.shown.level, "apex")
		eq(p.shown.intensity, 4)
	end)

	it("keeps the highest apex of a category, beside its ladder promotion", function()
		local p = ready()
		promote("DEL", 103, 104)
		Q().AddApex("DEL", "CHALLENGER")
		Q().AddApex("DEL", "MASTER")
		Q().AddApex("DEL", "CHALLENGER")
		wait()
		eq(#p.shown.items, 2)
		eq(p.shown.main.apex, "MASTER")
		eq(p.shown.main.n, 3)
		eq(p.shown.items[2].level, "division")
	end)

	it("skips the promotions of the backfill", function()
		local p = ready()
		promote("DEL", 1, 40, "BF")
		eq(queue(), nil)
		local ok, why = Q().AddPromotion("DEL", 1, 40, 0, "BF")
		eq(ok, false)
		eq(why, "BACKFILL")
		wait()
		eq(p:Starts(), 0)
	end)

	it("refuses what is not a promotion", function()
		ready()
		for _, args in ipairs({ { "XXX", 1, 2 }, { "DEL", 2, 2 }, { "DEL", 3, 2 }, { "DEL", 0, 2 }, { "DEL", 1, 105 },
			{ "DEL", 1.5, 2 }, { "DEL" }, {} }) do
			local ok, why = Q().AddPromotion(unpack(args, 1, 3))
			eq(ok, false)
			eq(why, "BAD_CELEBRATION")
		end
		eq((Q().AddApex("DEL", "NOPE")), false)
		eq((Q().AddApex("DEL")), false)
		eq((Q().AddDemotion("DEL", "NOPE", 104)), false)
		eq((Q().AddDemotion("DEL", "KEEPER")), false)
		eq((Q().AddDemotion("DEL", nil, 104)), false)
		eq(queue(), nil)
		eq(Q().State(), "IDLE")
	end)
end)

describe("the intensity levels", function()
	on()

	-- from, to, the level (SPEC-09 §15.4, D-49): steps 1-32 Forge, 33 = Silver IV opens the second family
	local cases = {
		{ 1, 2, "division", 1 }, { 2, 4, "division", 1 }, { 4, 5, "material", 2 }, { 1, 32, "material", 2 },
		{ 32, 33, "family", 3 }, { 1, 104, "family", 3 }, { 33, 34, "division", 1 }, { 60, 61, "family", 3 },
		{ 88, 89, "family", 3 }, { 96, 97, "material", 2 },
	}

	it("come from the family, the material and the division of the steps", function()
		for _, case in ipairs(cases) do
			eq(Q().ItemLevel({ from = case[1], to = case[2] }), case[3], case[1] .. " -> " .. case[2])
			eq(Q().LEVELS[case[3]], case[4])
		end
	end)

	it("give each celebration its level", function()
		local p = ready()
		for _, case in ipairs(cases) do
			promote("DEL", case[1], case[2])
			wait()
			eq(p.shown.level, case[3], case[1] .. " -> " .. case[2])
			eq(p.shown.intensity, case[4])
			p.done("done")
		end
	end)

	it("is apex for every apex rank, Legend included", function()
		local p = ready()
		for _, apex in ipairs(NS.Ladder.APEX) do
			truthy(Q().AddApex("DEL", apex.id))
			wait()
			eq(p.shown.level, "apex")
			eq(p.shown.main.apex, apex.id)
			p.done("done")
		end
	end)

	it("has the demotion, in the form of level 3, apart from the promotions", function()
		local p = ready()
		Mock.SetCombat(true)
		truthy(Q().AddDemotion("VAN", "KEEPER", "ASPECT"))
		promote("DEL", 1, 2)
		truthy(Q().AddDemotion("DEL", "CHALLENGER", 104))
		eq(#Q().Pending(), 2)
		Mock.SetCombat(false)
		wait()
		eq(p.shown.level, "demotion")
		eq(p.shown.intensity, 3)
		eq(cats(p.shown), "VAN,DEL")
		eq(p.shown.main.lost, "KEEPER")
		eq(p.shown.main.apex, "ASPECT")
		eq(p.shown.items[2].to, 104)
		p.done("done")
		wait()
		eq(p.shown.level, "division")
	end)

	it("keeps the highest rank lost and the newest rank held", function()
		local p = ready()
		Mock.SetCombat(true)
		Q().AddDemotion("VAN", "KEEPER", "ASPECT")
		Mock.Advance(2)
		Q().AddDemotion("VAN", "ASPECT", 104)
		Mock.SetCombat(false)
		wait()
		eq(#p.shown.items, 1)
		eq(p.shown.main.lost, "KEEPER")
		eq(p.shown.main.apex, nil)
		eq(p.shown.main.to, 104)
	end)

	it("hands the player a copy", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		p.shown.items[1].to = 99
		eq(queue()[1].items[1].to, 2)
	end)
end)

describe("the saved queue", function()
	on()

	it("survives a /reload, and the interrupted celebration plays again", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		eq(p:Starts(), 1)
		Mock.Reload()
		eq(Q().Current(), nil)
		eq(#Q().Pending(), 1)
		local again = ready()
		Mock.Advance(1.5)
		eq(again:Starts(), 1)
		eq(again.shown.id, 1)
		eq(cats(again.shown), "DEL")
	end)

	it("joins the interrupted one with what waited behind it", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		promote("PAT", 1, 2)
		eq(#queue(), 2)
		Mock.Reload()
		eq(#queue(), 1)
		eq(cats(Q().Pending()[1]), "DEL,PAT")
		eq(p:Starts(), 1)
	end)

	it("survives a logout, apex and demotion included, and numbers go on", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		Q().AddDemotion("VAN", "KEEPER", "ASPECT")
		Q().AddApex("PAT", "LEGEND")
		Mock.SetCombat(false)
		Mock.Relog(3600)
		local pending = Q().Pending()
		eq(#pending, 2)
		eq(pending[1].level, "apex")
		eq(pending[2].level, "demotion")
		eq(pending[2].main.apex, "ASPECT")
		local p = ready()
		Mock.Advance(1.5)
		p.done("done")
		wait()
		p.done("done")
		eq(queue(), nil)
		promote("DEL", 2, 3)
		truthy(queue()[1].id >= 3)
	end)

	it("waits for the loading screen of the login", function()
		promote("DEL", 1, 2)
		Mock.Reload()
		local p = stub()
		Q().SetPlayer(p)
		Mock.Advance(5)
		eq(p:Starts(), 0)
		eq(Q().BlockedBy(), "loading")
		Mock.LoadingScreen(false)
		Mock.Advance(1.5)
		eq(p:Starts(), 1)
	end)

	it("does not wait for ever when the end of the loading screen never comes", function()
		promote("DEL", 1, 2)
		Mock.Reload()
		local p = stub()
		Q().SetPlayer(p)
		Mock.Advance(9)
		eq(p:Starts(), 0)
		Mock.Advance(3)
		eq(p:Starts(), 1)
	end)

	it("keeps a promotion made at login before the queue starts", function()
		saved({ points = { DEL = 500 } })
		eq(#queue(), 1)
		contains(cats(Q().Pending()[1]), "DEL")
	end)

	it("sets broken entries aside and keeps the good ones", function()
		local t = GetServerTime()
		saved({ celebrationQueue = {
			"junk",
			{ id = 7, kind = "other", items = {} },
			{ id = 8, kind = "promo", items = "no" },
			{ id = 9, kind = "promo", items = { { cat = "DEL", from = 1, to = 2, at = t }, { cat = "??", at = t } } },
			{ id = 9, kind = "demotion", items = { { cat = "VAN", lost = "KEEPER", to = 104, at = t + 999999 } } },
			{ id = 10, kind = "promo", items = { { cat = "PAT", lost = "KEEPER", to = 104, at = t } } },
			{ kind = "promo", items = { { cat = "PAT", from = 1, to = 2, at = t, n = -3 } } },
		} })
		eq(#queue(), 2)
		eq(queue()[1].id, 9)
		eq(#queue()[1].items, 2)
		eq(queue()[1].items[2].n, 1)
		truthy(queue()[2].id ~= 9, "a number used twice is given again")
		eq(queue()[2].items[1].at, GetServerTime(), "a time in the future is now")
		local bad = 0
		for _, entry in ipairs(AzerothPrestigeCharDB.bad) do
			if entry.from == "celebrationQueue" then bad = bad + 1 end
		end
		eq(bad, 5)
	end)

	it("resets a queue that is not a table", function()
		saved({ celebrationQueue = "broken" })
		eq(queue(), nil)
		eq(AzerothPrestigeCharDB.bad[1].from, "char.celebrationQueue")
		eq(Q().State(), "IDLE")
	end)
end)

describe("after 24 hours in the queue", function()
	on()

	it("summarises what waited into one toast with the count and the highest rank", function()
		ready()
		Mock.SetCombat(true)
		local seen = events()
		promote("DEL", 1, 2)
		promote("DEL", 2, 40)
		promote("PAT", 1, 5)
		promote("GP", 1, 3)
		Q().AddDemotion("VAN", "KEEPER", "ASPECT")
		Mock.SetCombat(false)
		Mock.Relog(24 * 3600 + 60)
		local p = ready()
		Mock.Advance(1.5)
		eq(p.shown.level, "summary")
		eq(p.shown.intensity, 1)
		eq(p.shown.count, 4)
		eq(p.shown.best.cat, "DEL")
		eq(p.shown.best.to, 40)
		eq(#p.shown.items, 4)
		eq(#queue(), 1)
		p.done("done")
		eq(Q().State(), "IDLE")
		truthy(#seen > 0)
	end)

	it("says which entries expired", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		local seen = events()
		Mock.StepClock(24 * 3600 + 1)
		Q().Evaluate()
		deepEq(seen, { "ENDED:1:expired", "QUEUED:2:summary" })
		eq(Q().State(), "WAITING", "the toast waits like any celebration")
	end)

	it("is not summarised at exactly 24 hours", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		Mock.StepClock(24 * 3600)
		Q().Evaluate()
		eq(Q().Pending()[1].level, "division")
	end)

	it("keeps the fresh promotions apart, after the summary", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		Mock.StepClock(23 * 3600)
		promote("PAT", 1, 2)
		Mock.StepClock(2 * 3600)
		Mock.SetCombat(false)
		local p = stub()
		Q().SetPlayer(p)
		Mock.Advance(1.5)
		eq(p.shown.level, "summary")
		eq(cats(p.shown), "DEL")
		p.done("done")
		Mock.Advance(1.5)
		eq(p.shown.level, "division")
		eq(cats(p.shown), "PAT")
	end)

	it("renews a category that rose again", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		Mock.StepClock(23 * 3600)
		promote("DEL", 2, 3)
		Mock.StepClock(2 * 3600)
		Q().Evaluate()
		eq(#Q().Pending(), 1)
		eq(Q().Pending()[1].level, "division")
		eq(Q().Pending()[1].main.from, 1)
	end)

	it("adds later arrivals to the summary that still waits", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		Mock.StepClock(25 * 3600)
		Q().Evaluate()
		promote("PAT", 1, 2)
		Mock.StepClock(25 * 3600)
		Q().Evaluate()
		eq(#queue(), 1)
		eq(Q().Pending()[1].count, 2)
	end)

	it("a summary of lost ranks alone has no highest rank", function()
		ready()
		Mock.SetCombat(true)
		Q().AddDemotion("VAN", "KEEPER", "ASPECT")
		Mock.StepClock(25 * 3600)
		Q().Evaluate()
		local summary = Q().Pending()[1]
		eq(summary.level, "summary")
		eq(summary.count, 0)
		eq(summary.best, nil)
	end)

	it("gives up a celebration suspended for a day", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		Mock.SetCombat(true)
		Mock.StepClock(25 * 3600)
		Q().Evaluate()
		eq(p.log[#p.log], "stop")
		eq(Q().Current(), nil)
		eq(Q().Pending()[1].level, "summary")
		eq(Q().State(), "WAITING")
	end)

	it("leaves a celebration that plays alone", function()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		Mock.StepClock(25 * 3600)
		Q().Evaluate()
		eq(Q().State(), "PLAYING")
		eq(Q().Current().level, "division")
		eq(p:Starts(), 1)
	end)
end)

describe("the blocking conditions", function()
	on()

	-- id, how to make it hold, how to end it
	local cases = {
		{ "combat", function() Mock.SetCombat(true) end, function() Mock.SetCombat(false) end },
		{ "loading", function() Mock.LoadingScreen(true) end, function() Mock.LoadingScreen(false) end },
		{ "loading", function() Mock.Fire("PLAYER_LEAVING_WORLD") end,
			function() Mock.Fire("PLAYER_ENTERING_WORLD", false, false) end },
		{ "encounter", function() Mock.StartEncounter() end, function() Mock.EndEncounter(true) end },
		{ "npc", function() Mock.Interact(5, true) end, function() Mock.Interact(5, false) end },
		{ "npc", function() Mock.Fire("GOSSIP_SHOW") end, function() Mock.Fire("GOSSIP_CLOSED") end },
		{ "npc", function() Mock.Fire("QUEST_GREETING") end, function() Mock.Fire("QUEST_FINISHED") end },
		{ "npc", function() Mock.Fire("QUEST_PROGRESS") end, function() Mock.Fire("QUEST_FINISHED") end },
		{ "npc", function() Mock.Fire("QUEST_COMPLETE") end, function() Mock.Fire("QUEST_FINISHED") end },
		{ "npc", function() Mock.Fire("MERCHANT_SHOW") end, function() Mock.Fire("MERCHANT_CLOSED") end },
		{ "npc", function() Mock.Fire("MAIL_SHOW") end, function() Mock.Fire("MAIL_CLOSED") end },
		{ "npc", function() Mock.Fire("TRADE_SHOW") end, function() Mock.Fire("TRADE_CLOSED") end },
		{ "npc", function() Mock.Fire("TAXIMAP_OPENED", 0) end, function() Mock.Fire("TAXIMAP_CLOSED") end },
		{ "npc", function() Mock.ShowFrame("BankFrame", true) end, function() Mock.ShowFrame("BankFrame", false) end },
		{ "panels", function() Mock.SetPanel("left", "SomeWindow") end, function() Mock.SetPanel("left", nil) end },
		{ "panels", function() Mock.SetPanel("doublewide", "SomeWindow") end,
			function() Mock.ShowFrame("SomeWindow", false) end },
		{ "panels", function() Mock.ShowFrame("CharacterFrame", true) end,
			function() Mock.ShowFrame("CharacterFrame", false) end },
		{ "panels", function() Mock.ShowFrame("GameMenuFrame", true) end,
			function() Mock.ShowFrame("GameMenuFrame", false) end },
		{ "map", function() Mock.ShowFrame("WorldMapFrame", true) end,
			function() Mock.ShowFrame("WorldMapFrame", false) end },
		{ "transport", function() Mock.flags.taxi = true end, function() Mock.flags.taxi = false end },
		{ "cinematic", function() Mock.Cinematic(true) end, function() Mock.Cinematic(false) end },
		{ "cinematic", function() Mock.Fire("PLAY_MOVIE", 1) end, function() Mock.Fire("STOP_MOVIE") end },
		{ "cinematic", function() Mock.ShowFrame("MovieFrame", true) end,
			function() Mock.ShowFrame("MovieFrame", false) end },
		{ "dead", function() Mock.SetDead(true) end, function() Mock.SetDead(false) end },
	}

	it("has the nine conditions of the specification", function()
		deepEq(C().IDS, { "combat", "loading", "encounter", "npc", "panels", "map", "transport", "cinematic", "dead" })
		for _, case in ipairs(cases) do truthy(C().Enabled(case[1]), case[1]) end
		falsy(C().Enabled("unknown"))
		falsy(C().Holds("unknown"))
	end)

	it("registers its events", function()
		for _, event in ipairs(C().EVENTS) do truthy(C().registered[event], event) end
	end)

	it("each one makes a celebration wait and lets it go", function()
		local p = ready()
		for i, case in ipairs(cases) do
			local before = p:Starts()
			case[2]()
			Mock.Advance(0.5)
			deepEq(C().Active(), { case[1] }, "case " .. i)
			promote("DEL", 1, 2)
			wait(5)
			eq(Q().State(), "WAITING", "case " .. i)
			eq(Q().BlockedBy(), case[1], "case " .. i)
			eq(p:Starts(), before, "case " .. i)
			case[3]()
			Mock.Advance(1.75)
			eq(p:Starts(), before + 1, "case " .. i .. " " .. case[1])
			p.done("done")
		end
	end)

	it("each one suspends a celebration that plays", function()
		local p = ready()
		for i, case in ipairs(cases) do
			promote("DEL", 1, 2)
			wait(4.5)
			eq(Q().State(), "PLAYING", "case " .. i)
			case[2]()
			Mock.Advance(0.5)
			eq(Q().State(), "SUSPENDED", "case " .. i .. " " .. case[1])
			case[3]()
			Mock.Advance(1.75)
			eq(Q().State(), "PLAYING", "case " .. i)
			eq(p.log[#p.log], "resume")
			p.done("done")
		end
	end)

	it("waits for all of them to end", function()
		local p = ready()
		Mock.SetCombat(true)
		Mock.ShowFrame("WorldMapFrame", true)
		promote("DEL", 1, 2)
		deepEq(C().Active(), { "combat", "map" })
		eq(C().Blocking(), "combat")
		Mock.SetCombat(false)
		wait()
		eq(Q().BlockedBy(), "map")
		eq(p:Starts(), 0)
		Mock.ShowFrame("WorldMapFrame", false)
		Mock.Advance(1.75)
		eq(p:Starts(), 1)
	end)

	it("can be switched off one by one, at once", function()
		local p = ready()
		Mock.ShowFrame("WorldMapFrame", true)
		promote("DEL", 1, 2)
		wait()
		eq(p:Starts(), 0)
		NS.SettingsView.Set("cel.wait.map", false)
		Mock.Advance(1.75)
		eq(p:Starts(), 1)
		for _, id in ipairs(NS.Config.CEL_CONDITIONS) do
			NS.SettingsView.Set("cel.wait." .. id, false)
			falsy(C().Enabled(id), id)
		end
		Mock.SetDead(true)
		Mock.Fire("GOSSIP_SHOW")
		deepEq(C().Active(), {})
	end)

	it("always waits for combat and loading screens", function()
		ready()
		for _, id in ipairs(C().ALWAYS) do
			falsy((NS.Config:Set("account.settings.cel.wait." .. id, false)))
			truthy(C().Enabled(id), id)
		end
	end)

	it("a map the client puts in a panel slot is the map, not a panel", function()
		ready()
		Mock.SetPanel("center", "WorldMapFrame")
		deepEq(C().Active(), { "map" })
		NS.SettingsView.Set("cel.wait.map", false)
		deepEq(C().Active(), {})
	end)

	it("an NPC window in a panel slot is the interaction, not a panel", function()
		ready()
		Mock.SetPanel("left", "MerchantFrame")
		deepEq(C().Active(), { "npc" })
		NS.SettingsView.Set("cel.wait.npc", false)
		deepEq(C().Active(), {})
	end)

	it("counts a panel without a name", function()
		ready()
		GetUIPanel = function(slot) if slot == "left" then return { IsShown = function() return true end } end end
		deepEq(C().Active(), { "panels" })
	end)

	it("closes every NPC window at a loading screen", function()
		ready()
		Mock.Fire("MERCHANT_SHOW")
		Mock.Interact(5, true)
		Mock.LoadingScreen(true)
		Mock.LoadingScreen(false)
		deepEq(C().Active(), {})
		Mock.Fire("MAIL_SHOW")
		Mock.Fire("PLAYER_LEAVING_WORLD")
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		deepEq(C().Active(), {})
	end)

	it("takes an interaction whose kind is secret or missing", function()
		ready()
		Mock.Interact(Mock.Secret(5), true)
		deepEq(C().Active(), { "npc" })
		Mock.Interact(5, false)
		deepEq(C().Active(), {})
		Mock.Interact(5, true)
		Mock.Interact(nil, true)
		Mock.Interact(Mock.Secret(5), false)
		deepEq(C().Active(), {})
	end)

	it("a movie that ends by itself ends when its frame is gone", function()
		ready()
		Mock.ShowFrame("MovieFrame", false)
		Mock.Fire("PLAY_MOVIE", 1)
		deepEq(C().Active(), { "cinematic" }, "the frame may show after the event")
		Mock.Advance(1.2)
		deepEq(C().Active(), {})
	end)

	it("heals a cinematic whose end was lost", function()
		ready()
		Mock.ShowFrame("CinematicFrame", false)
		Mock.Fire("CINEMATIC_START")
		deepEq(C().Active(), { "cinematic" })
		Mock.Advance(1.2)
		deepEq(C().Active(), {})
	end)

	it("keeps a cinematic without a frame until its end", function()
		ready()
		Mock.Fire("CINEMATIC_START")
		Mock.Advance(60)
		deepEq(C().Active(), { "cinematic" })
		Mock.Fire("CINEMATIC_STOP")
		deepEq(C().Active(), {})
	end)

	it("never blocks on an answer that is secret, missing or raising", function()
		ready()
		for _, name in ipairs({ "UnitIsDeadOrGhost", "UnitOnTaxi", "GetUnitSpeed", "InCinematic",
			"IsInCinematicScene", "GetUIPanel" }) do
			Mock.HideReturns(name)
		end
		deepEq(C().Active(), {})
		for _, name in ipairs({ "UnitIsDeadOrGhost", "UnitOnTaxi", "GetUnitSpeed", "InCinematic",
			"IsInCinematicScene", "GetUIPanel" }) do
			Mock.HideReturns(name, false)
			_G[name] = function() error("broken") end
		end
		WorldMapFrame = { IsShown = function() error("broken") end }
		deepEq(C().Active(), {})
		WorldMapFrame = nil
		for _, name in ipairs({ "UnitIsDeadOrGhost", "UnitOnTaxi", "GetUnitSpeed", "InCinematic",
			"IsInCinematicScene", "GetUIPanel" }) do
			_G[name] = nil
		end
		deepEq(C().Active(), {})
	end)
end)

describe("ships and zeppelins", function()
	on()

	local function atSea() Mock.map.best, Mock.map.x, Mock.map.y = 9411, 0.1, 0.5 end

	it("wait while the position changes and the character stands still", function()
		atSea()
		local p = ready()
		promote("DEL", 1, 2)
		Mock.Sail(20)
		eq(p:Starts(), 0)
		eq(Q().BlockedBy(), "transport")
		Mock.Advance(5)
		eq(p:Starts(), 1, "at the dock")
	end)

	it("suspend a celebration when the ship leaves", function()
		atSea()
		local p = ready()
		promote("DEL", 1, 2)
		wait(4.5)
		eq(p:Starts(), 1)
		Mock.Sail(2)
		eq(Q().State(), "SUSPENDED")
	end)

	it("do not wait for a character who walks or rides", function()
		atSea()
		local p = ready()
		Mock.speed = 7
		promote("DEL", 1, 2)
		Mock.Sail(5)
		eq(p:Starts(), 1)
	end)

	it("do not wait standing still on land, or where there is no position", function()
		atSea()
		local p = ready()
		promote("DEL", 1, 2)
		wait()
		eq(p:Starts(), 1)
		Mock.map.x = nil
		falsy(C().Holds("transport"))
	end)

	it("do not compare two maps, nor an old sample", function()
		atSea()
		ready()
		falsy(C().Holds("transport"))
		Mock.StepClock(0.5)
		Mock.map.best, Mock.map.x = 9412, 0.9
		falsy(C().Holds("transport"))
		Mock.StepClock(60)
		Mock.map.x = 0.2
		falsy(C().Holds("transport"))
		Mock.StepClock(0.5)
		Mock.map.x = 0.21
		truthy(C().Holds("transport"))
	end)
end)

describe("the debug report", function()
	on()

	it("tells the state, what blocks and what waits", function()
		ready()
		Mock.SetCombat(true)
		promote("DEL", 1, 2)
		local text = table.concat(Q():DebugLines(), "\n")
		contains(text, "WAITING")
		contains(text, "combat")
		contains(text, "1 division (1 item(s))")
		Mock.SetCombat(false)
		wait()
		contains(table.concat(Q():DebugLines(), "\n"), "current")
		local found = false
		for _, section in ipairs(NS.addon.debugSections) do found = found or section.title == "Celebrations" end
		truthy(found)
	end)
end)
