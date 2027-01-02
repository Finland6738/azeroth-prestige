-- The network with many players (M4.7, ADR 0011 point 4, SPEC-06 §12, SPEC-01 §17): complete clients of the addon in the
-- network simulator (Tests/sim/sim.lua, T.sim), with latency, loss, chat lockdown and trial accounts. The simulator turns
-- the switch `network` on for its clients only; the build keeps it off.
--
-- Fixed seeds and a clock of its own: every run gives the same numbers. The large scenario (1 000 clients) runs with
-- --long only: python -X utf8 Tests/run_tests.py test_sync_sim --long. The measured numbers are in SPEC-06 §12.10.

local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }

local function new(opts) return T.sim().new(opts) end
local function char(c) return c.E.AzerothPrestigeCharDB end

-- Some history for a client, different for each, so that a profile has counters, events and weeks to send.
local function history(c)
	local L = c.ns.Ledger
	local i = c.index
	for n = 1, 2 + i % 5 do L:Record("PAT_AREA", ("area:%d"):format(100 * i + n)) end
	for n = 1, 1 + i % 7 do L:Record("ADV_QUEST", ("q:%d"):format(100 * i + n), { l = 30 }) end
	L:Record("PAT_FLIGHT", "node:" .. i % 9)
	L:Record("DEL_BOSS", "enc:" .. (1000 + i % 3), { l = 60 })
end

-- A promotion: the others have to see the new rank.
local function promote(c, n) c.ns.Ledger:Record("DEL_PROGRESS", "raid:" .. n, { g = 40 }) end

-- Data is asked only when it is needed (D-61), so "everybody has everything" means two things: in the guild and in the channel
-- the newest beacon of everybody (`unheard`), in a group and of a profile opened the newest head too (`behind`).
-- Which of the clients in `list` do not have the newest beacon of which: its hash is the one of the head the other saved
-- last, and its rank is the one of the other's ledger. Returns how many pairs are missing, and one of them.
local function unheard(list)
	local missing, first = 0, nil
	for _, b in ipairs(list) do
		local gp, hash = b.ns.Ledger:GP(), char(b).profileHash
		for _, a in ipairs(list) do
			if a ~= b then
				local p = a.ns.ProfileStore:Get(b.key)
				if not (p and p.h == hash and p.gp == gp) then
					missing = missing + 1
					first = first or ("%s has not heard the newest beacon of %s"):format(a.name, b.name)
				end
			end
		end
	end
	return missing, first
end

-- How many pairs of `list` have the head, and it is not older than the last beacon heard.
local function withHead(list)
	local n = 0
	for _, a in ipairs(list) do
		for _, b in ipairs(list) do
			local p = a ~= b and a.ns.ProfileStore:Get(b.key)
			if p and p.head and not p.stale then n = n + 1 end
		end
	end
	return n
end

-- Whether `a` does not have the newest head of `b`: the head it holds is not the one `b` saved last, or its points are not the
-- ones of the ledger of `b`.
local function lacks(a, b)
	local p = a.ns.ProfileStore:Get(b.key)
	if not (p and p.head) or p.stale or p.h ~= char(b).profileHash then return true end
	local points = b.ns.Ledger:Points()
	for _, cat in ipairs(CATS) do if p.head.pts[cat] ~= points[cat] then return true end end
	return false
end

-- The pairs of `list` where the first does not have the newest head of the second.
local function behind(list)
	local missing = {}
	for _, a in ipairs(list) do
		for _, b in ipairs(list) do
			if a ~= b and lacks(a, b) then missing[#missing + 1] = { a, b } end
		end
	end
	return missing
end

-- What the clients counted of their own, added up.
local function stats(list)
	local sum = { asked = 0, answers = 0, timeout = 0, many = 0, often = 0, sent = 0, confirmed = 0, waiting = 0 }
	for _, c in ipairs(list) do
		local s = c.ns.Sync.Stats()
		sum.asked, sum.answers, sum.sent = sum.asked + s.asked, sum.answers + s.answers, sum.sent + s.sent
		sum.confirmed, sum.waiting = sum.confirmed + s.confirmed, sum.waiting + s.wanted
		sum.timeout = sum.timeout + (s.failed.TIMEOUT or 0)
		sum.many, sum.often = sum.many + (s.ignored.MANY or 0), sum.often + (s.ignored.OFTEN or 0)
	end
	return sum
end

---------------------------------------------------------------------------------------------------------------------
-- The rates of SPEC-06 §12.2.8, read on what left each client
---------------------------------------------------------------------------------------------------------------------
-- The most pieces of a kind (and of one place) in any window of `seconds`.
local function window(wire, kind, dist, seconds)
	local times = {}
	for _, w in ipairs(wire) do
		if w.kind == kind and (not dist or w.dist == dist) then times[#times + 1] = w.at end
	end
	local most, from = 0, 1
	for i, at in ipairs(times) do
		while times[from] <= at - seconds do from = from + 1 end
		most = math.max(most, i - from + 1)
	end
	return most
end

-- The rates of §12.2.8 that the wire shows, in the worst window of 60 s of any client, and the limit they are held to.
-- Sync and Attestation count what they hand to the queue (a question every 2 s, 50 pieces of answers a minute),
-- but what waits in the queue behind long answers leaves together: on the wire a window may then hold a few more, as
-- many as were waiting (SPEC-06 §12.10).
local RATES = {
	{ name = "questions", kind = "PRQ", most = 32 },                       -- 30 a minute
	{ name = "pieces of answers", kind = "PRF", most = 55 },            -- 50 a minute
	{ name = "questions to witnesses", kind = "ATQ", most = 9 },           -- 6 a minute
	{ name = "answers of a witness", kind = "ATA", most = 30 },
	{ name = "confirmations", kind = "ATT", most = 20 },                    -- the budget of a sender in Router
	{ name = "beacons of the guild", kind = "HEL", dist = "GUILD", most = 2 },
	{ name = "beacons of the channel", kind = "HEL", dist = "CHANNEL", most = 2 },
	{ name = "beacons of a party", kind = "HEL", dist = "PARTY", most = 2 },
}

local function withinRates(s)
	local worst = {}
	for _, c in ipairs(s.clients) do
		for i, rate in ipairs(RATES) do worst[i] = math.max(worst[i] or 0, window(c.wire, rate.kind, rate.dist, 60)) end
	end
	local parts = {}
	for i, rate in ipairs(RATES) do
		parts[i] = ("%s %d"):format(rate.name, worst[i])
		truthy(worst[i] <= rate.most, ("%s: %d in a minute, more than %d"):format(rate.name, worst[i], rate.most))
	end
	T.log("  worst minute of one client: " .. table.concat(parts, ", "))
end

-- SPEC-01 §17: at most one message a second on average, for the busiest client too.
local function withinBudget(s, seconds)
	local t = s:traffic(seconds)
	truthy(t.perClient.max <= 1, ("the busiest client sends %.3f messages a second"):format(t.perClient.max))
	return t
end

local function logTraffic(s, title, seconds)
	T.log(title)
	for _, line in ipairs(s:trafficLines(seconds)) do T.log("  " .. line) end
end

---------------------------------------------------------------------------------------------------------------------
-- The simulator itself: the same every time, and a lean client like a complete one
---------------------------------------------------------------------------------------------------------------------
-- A small world with every type of message: guild, group, channel, a kill, profiles opened, a logout and loss.
local function small(opts)
	local s = new({ clients = 10, seed = opts.seed or 3, loss = 0.05, lean = opts.lean, trace = true,
		guild = function(i) return i <= 6 and "Dawn" or nil end })
	local g = s:group({ 1, 2, 7, 8, 9 })
	for _, c in ipairs(s.clients) do history(c) end
	s:advance(120)
	for _, i in ipairs({ 1, 2, 7, 8, 9 }) do s:client(i).ns.Ledger:Record("DEL_BOSS", "enc:42", { l = 60 }) end
	s:advance(120)
	s:client(10):logout()
	promote(s:client(1), 1)
	s:advance(300)
	s:client(10):login()
	s:advance(200)
	for _, i in ipairs({ 2, 7 }) do s:client(i).ns.Sync:Want(s:client(1).key, 2) end
	s:advance(900)
	s:ungroup(g)
	s:advance(1000)
	s:check()
	return s
end

describe("the simulator", function()
	it("gives the same run every time, and another with another seed", function()
		local a, b = small({}), small({})
		eq(#a.log, #b.log)
		deepEq(a.log, b.log)
		local other = small({ seed = 4 })
		falsy(table.concat(a.log, "\n") == table.concat(other.log, "\n"))
	end)

	it("has lean clients that send and receive the same pieces as complete ones, of every type", function()
		local full, lean = small({}), small({ lean = true })
		truthy(#full.log > 100, #full.log)
		eq(#lean.log, #full.log)
		deepEq(lean.log, full.log, "the large scenario runs lean clients")
		local kinds = {}
		for _, line in ipairs(full.log) do
			local kind = line:match(" %u+ %S+ .-1(%u%u%u)")
			if kind then kinds[kind] = true end
		end
		for _, kind in ipairs({ "HEL", "PRQ", "PRF", "ATT", "ATQ", "ATA" }) do truthy(kinds[kind], kind) end
		for i, c in ipairs(full.clients) do
			deepEq(lean.clients[i].received, c.received, "client " .. i)
			eq(lean.clients[i].ns.ProfileStore:Count(), c.ns.ProfileStore:Count())
		end
		truthy(lean.clients[1].ns.ProfileView == nil and full.clients[1].ns.ProfileView ~= nil, "lean leaves out the pages")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Convergence
---------------------------------------------------------------------------------------------------------------------
describe("50 players in two guilds, ten groups and the realm channel", function()
	it("know each other's newest rank with loss, a lockdown in the middle and players who come and go", function()
		local s = new({ clients = 50, seed = 11, loss = 0.05,
			guild = function(i) if i <= 20 then return "Dawn" elseif i <= 40 then return "Dusk" end end })
		for _, c in ipairs(s.clients) do history(c) end
		s:advance(900)
		isNil(s:traffic().byType.PRQ, "no beacon of the guild or of the channel asks for anything (D-61)")
		local parties, groups = {}, {}
		for g = 0, 9 do
			local members = { 2 * g + 1, 2 * g + 2, 21 + 2 * g, 22 + 2 * g, 41 + g }
			parties[g], groups[g] = {}, s:group(members)
			for m, i in ipairs(members) do parties[g][m] = s:client(i) end
		end

		for i = 1, 20 do s:client(i):lockdown(true) end
		for i = 31, 38 do s:client(i):logout() end
		for i = 1, 10 do promote(s:client(i), 1) end
		for i = 41, 45 do promote(s:client(i), 1) end
		s:advance(1200)   -- longer than the life of a beacon in the queue
		for i = 1, 20 do s:client(i):lockdown(false) end
		for i = 31, 38 do s:client(i):login() end
		promote(s:client(31), 2)

		local start = s.time
		local ok, took = s:advanceUntil(function() return unheard(s.clients) == 0 end, 4 * 3600, 300)
		local missing, first = unheard(s.clients)
		truthy(ok, ("%d pairs behind: %s"):format(missing, tostring(first)))
		T.log(("the newest beacon of everybody %d s after the lockdown (at %d s of the run), %d pairs"):format(took, start + took,
			50 * 49))

		-- the groups part and meet again: who has an old head of another, or none, asks for it
		for g = 0, 9 do s:ungroup(groups[g]) end
		s:advance(60)
		for g = 0, 9 do s:group(groups[g].members) end
		s:advance(300)
		local open = {}
		for g = 0, 9 do
			for _, pair in ipairs(behind(parties[g])) do open[#open + 1] = pair end
		end
		T.log(("five minutes after the groups met again %d pairs of 200 have no newest head"):format(#open))
		truthy(#open <= 20, #open)   -- one beacon in 20 is lost, or both questions

		-- a profile opened has everything: those who were missed, and somebody of no group of theirs
		for i = 46, 50 do open[#open + 1] = { s:client(i), s:client(1) } end
		for _ = 1, 4 do   -- a question or an answer may be lost: the player opens it again after the silence
			for _, pair in ipairs(open) do pair[1].ns.Sync:Want(pair[2].key, 2) end
			s:advance(700)
		end
		for _, pair in ipairs(open) do
			falsy(lacks(pair[1], pair[2]), pair[1].name .. " opened " .. pair[2].name)
		end
		for g = 0, 9 do eq(#behind(parties[g]), 0) end
		local sum = stats(s.clients)
		T.log(("%d questions, %d answers, %d without an answer"):format(sum.asked, sum.answers, sum.timeout))
		logTraffic(s, "the whole run, with its start:")

		-- nobody asks by themself, also when somebody logs in again or gets a rank
		s:resetTraffic()
		for i = 45, 50 do s:client(i):logout() end
		s:advance(600)
		for i = 45, 50 do s:client(i):login() end
		promote(s:client(45), 3)
		s:advance(1800)
		local t = s:traffic()
		-- but for who met 45 and lost the beacon of then: for them it is the first one in the group
		truthy(not t.byType.PRQ or t.byType.PRQ.WHISPER.pieces <= 4, "one for each of the group at most")
		truthy(t.byType.HEL.CHANNEL.pieces >= 50)
		s:check()
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- A group that forms at once
---------------------------------------------------------------------------------------------------------------------
-- 40 players who have never met enter a raid in the same second, in the world or in an instance, where whispers have the
-- rate limit too; `locked`: and the chat is locked for that long, as in a fight. Returns the share of the 1 560 heads that
-- arrived after each of the times, and the simulator.
local function enter(where, times)
	local s = new({ clients = 40, seed = 29, lean = true, times = true, guild = function() return nil end })
	local all = {}
	for i, c in ipairs(s.clients) do
		history(c)
		all[i] = i
	end
	s:advance(60)
	isNil(s:traffic().byType.PRQ)
	s:resetTraffic()
	s:group(all, true)
	for _, c in ipairs(s.clients) do
		if where.instance then
			c.Mock.EnterInstance({ instanceID = 9001, difficultyID = 1, maxPlayers = 40, type = where.instance })
		end
		if where.locked then c:lockdown(true) end
	end
	if where.locked then
		s:advance(where.locked)
		eq(withHead(s.clients), 0)
		for _, c in ipairs(s.clients) do c:lockdown(false) end
	end
	local got, from = {}, s.time
	for i, at in ipairs(times) do
		s:advance(from + at - s.time)
		got[i] = withHead(s.clients) / (40 * 39)
	end
	local sum, t = stats(s.clients), withinBudget(s)
	withinRates(s)
	T.log(("  heads after %s s: %.1f%%, %.1f%%; %d questions, %d without an answer, %d ignored as too many; pieces/s of a "
		.. "client %.3f, peak %d, in 10 s %d"):format(table.concat(times, " and "), 100 * got[1], 100 * got[2], sum.asked, sum.timeout,
		sum.many, t.perClient.avg, t.perClient.peak, t.perClient.peak10))
	s:check()
	return got, sum
end

-- If everybody asked the same player first, in an instance 28% of the questions would have no answer in time, and after 90 s
-- only 65% of the heads would be there (SPEC-06 §12.10).
local function spread(got, sum)
	truthy(got[1] >= 0.97, got[1])
	eq(got[2], 1)
	truthy(sum.timeout <= 0.05 * sum.asked, ("%d of %d questions without an answer"):format(sum.timeout, sum.asked))
	eq(sum.many, 0)
end

describe("40 players who enter a group together have every head in a few minutes", function()
	it("as a raid in the world", function()
		local got, sum = enter({}, { 90, 180 })
		spread(got, sum)
		eq(sum.asked, 40 * 39, "each once")
	end)

	it("in an instance, where whispers are slow too", function() spread(enter({ instance = "raid" }, { 90, 240 })) end)

	it("in a battleground with the chat locked for three minutes", function()
		spread(enter({ instance = "pvp", locked = 180 }, { 150, 300 }))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Traffic
---------------------------------------------------------------------------------------------------------------------
describe("the traffic of an hour of play", function()
	-- 50 players, all in the channel, 30 in one guild, in groups of five: each group kills a boss every ten minutes, some
	-- get a rank, and each opens three profiles.
	it("stays within the rates of SPEC-06 §12.2.8 and the average of SPEC-01 §17", function()
		-- lean clients, which send the same (above): with complete ones the hour takes half of the file's time again
		local s = new({ clients = 50, seed = 5, times = true, lean = true,
			guild = function(i) return i <= 30 and "Dawn" or nil end })
		for g = 0, 9 do s:group({ 5 * g + 1, 5 * g + 2, 5 * g + 3, 5 * g + 4, 5 * g + 5 }) end
		for _, c in ipairs(s.clients) do history(c) end

		s:advance(1200)   -- the first hours after everybody logged in at once
		logTraffic(s, "the first 20 minutes, everybody logging in at once:")
		withinBudget(s)
		withinRates(s)

		s:resetTraffic()
		for minute = 0, 59 do
			if minute % 10 == 0 then
				for g = 0, 9 do
					for m = 1, 5 do
						s:client(5 * g + m).ns.Ledger:Record("DEL_BOSS", ("enc:%d"):format(2000 + 10 * g + minute / 10), { l = 60 })
					end
				end
			end
			if minute % 7 == 3 then promote(s:client(1 + minute % 50), minute) end
			if minute % 5 == 2 then
				for i = 1, 50 do
					if i % 12 == (minute - 2) / 5 % 12 then
						for k = 1, 3 do s:client(i).ns.Sync:Want(s:client((i + 7 * k - 1) % 50 + 1).key, 2) end
					end
				end
			end
			s:advance(60)
		end
		s:advance(120)
		logTraffic(s, "an hour of play:")
		local t = withinBudget(s)
		withinRates(s)
		truthy(t.byType.ATT and t.byType.ATQ and t.byType.ATA and t.byType.PRF)
		-- no limit of ours counts the messages of a moment: ChatThrottleLib decides, in bytes (SPEC-01 §17). What holds is the
		-- limit of the answers of a minute.
		truthy(t.perClient.peak <= 50, t.perClient.peak)
		local sum = stats(s.clients)
		T.log(("questions %d, answered %d, without an answer %d, ignored as too many %d, as too often %d"):format(sum.asked,
			sum.answers, sum.timeout, sum.many, sum.often))
		s:check()
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- A7: who uninstalled stays
---------------------------------------------------------------------------------------------------------------------
describe("a player who uninstalled the addon (A7)", function()
	it("stays visible to the others with the last data known, a month later too", function()
		local s = new({ clients = 8, seed = 9, times = true })
		for _, c in ipairs(s.clients) do history(c) end
		local gone = s:client(8)
		promote(gone, 1)
		s:advance(900)
		truthy(s:client(1).ns.Sync:Want(gone.key, 2))
		for i = 2, 4 do truthy(s:client(i).ns.Sync:Want(gone.key, 1)) end   -- a row of a page; the others have only the beacon
		s:advance(120)
		eq(unheard(s.clients), 0)
		for i = 1, 4 do falsy(s:client(i).ns.ProfileStore:Get(gone.key).stale) end
		notNil(s:client(1).ns.ProfileStore:Get(gone.key).sections, "somebody had opened it")
		local known = {}
		for i = 1, 7 do known[i] = s:client(i).ns.ProfileStore:Get(gone.key) end
		gone:logout()   -- and never comes back: nothing else is needed to uninstall

		s:advance(1800)
		for i = 1, 7 do s:client(i):logout() end
		s:jump(30 * 86400)
		s:resetTraffic()
		for i = 1, 7 do s:client(i):login() end
		s:advance(3600)

		for i = 1, 7 do
			local c = s:client(i)
			local p = c.ns.ProfileStore:Get(gone.key)
			notNil(p, c.name)
			deepEq(p.head, known[i].head)
			eq(p.h, known[i].h)
			deepEq(p.peak, known[i].peak)
			eq(p.gp, known[i].gp)
			eq(p.src, 1)
			eq(p.seen, known[i].seen, "nothing has heard them since")
			eq(p.head ~= nil, i <= 4)
			eq(p.stale, known[i].stale)
			falsy(p.flagged)
			isNil(p.sections, "the detail is of the session")
			deepEq({ c.ns.Sync:Want(gone.key, 2) }, { false, "UNHEARD" }, "nobody to write to")
		end
		for i = 1, 7 do
			for _, e in ipairs(s:client(i).wire) do
				falsy(e.to == gone.sender, e.kind .. " sent to who is gone")
			end
		end
		s:check()
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- A character made again with the same name
---------------------------------------------------------------------------------------------------------------------
-- The others know the old one by the same key, with more points (D-65, SPEC-04 §10.2.1). The new profile has a later
-- version and another start (`cr`), so it takes the place of the old one and no check compares the two.
describe("a character deleted and made again with the same name", function()
	for _, case in ipairs({ { "after an hour" }, { "with a saved version ahead of the clock", 200 } }) do
		it(case[1] .. " is known by the others with its own few points, and is not flagged", function()
			local again = false
			local s = new({ clients = 6, seed = 41, guild = function(i) return i <= 4 and "Dawn" or nil end,
				setup = function(Mock, _, i)
					if again and i == 1 then Mock.player.guid, Mock.player.level = "Player-1-0000F001", 1 end
				end })
			local dead = s:client(1)
			history(dead)
			promote(dead, 1)
			s:advance(900)
			for i = 2, 3 do truthy(s:client(i).ns.Sync:Want(dead.key, 2)) end
			s:advance(120)
			if case[2] then   -- its clock was ahead, or it changed many times in a few minutes
				char(dead).profileVersion = char(dead).profileVersion + case[2]
				promote(dead, 2)
				s:advance(900)
				for i = 2, 3 do s:client(i).ns.Sync:Want(dead.key, 2) end
				s:advance(120)
			end
			local old = {}
			for i = 2, 6 do old[i] = s:client(i).ns.ProfileStore:Get(dead.key) end
			truthy(old[2].head and old[2].gp > 100)
			truthy(old[6].gp > 100, "by the channel alone")
			dead:logout()
			s:advance(3600)
			again = true
			dead:login()
			eq(#char(dead).former, 1)
			eq((dead.ns.Ledger:GP()), 0)
			dead.ns.Ledger:Record("PAT_FLIGHT", "node:77")
			local gp = dead.ns.Ledger:GP()
			truthy(gp < old[2].gp)
			s:advance(1800)
			for i = 2, 6 do
				local p = s:client(i).ns.ProfileStore:Get(dead.key)
				eq(p.gp, gp, "client " .. i)
				truthy(p.v > old[i].v, "a later version")
				falsy(p.flagged)
			end
			for i = 2, 3 do truthy(s:client(i).ns.Sync:Want(dead.key, 2)) end
			s:advance(120)
			for i = 2, 3 do
				local p = s:client(i).ns.ProfileStore:Get(dead.key)
				falsy(lacks(s:client(i), dead), "the page shows the new one")
				eq(p.head.lvl, 1)
				truthy(p.head.cr > old[i].head.cr, "another start")
				falsy(p.flagged)
			end
			s:check()
		end)
	end

	it("but one that only moved to another realm stays the same for the others", function()
		local moved = false
		local s = new({ clients = 4, seed = 42, guild = function() return "Dawn" end,
			setup = function(Mock, _, i) if moved and i == 1 then Mock.player.guid = "Player-2-0000F001" end end })
		local c = s:client(1)
		history(c)
		promote(c, 1)
		s:advance(900)
		local before = s:client(2).ns.ProfileStore:Get(c.key)
		local id, gp = char(c).id, c.ns.Ledger:GP()
		truthy(char(c).played > 0)
		c:logout()
		s:advance(3600)
		moved = true
		c:login()
		isNil(c.ns.Config.myKey, "it waits for the time played")
		s:advance(1800)
		eq(char(c).id, id)
		isNil(char(c).former)
		eq(c.ns.Ledger:GP(), gp)
		for i = 2, 4 do
			local p = s:client(i).ns.ProfileStore:Get(c.key)
			eq(p.gp, gp, "client " .. i)
			truthy(p.v >= before.v)
			falsy(p.flagged)
		end
		s:check()
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The confirmations of a boss
---------------------------------------------------------------------------------------------------------------------
-- Every group is in its own instance and kills its boss, with the chat locked from the pull until `locked` seconds after.
local function raid(loss, groups, locked)
	local s = new({ clients = 5 * groups, seed = 13, loss = loss, features = { delver = true } })
	local list = {}
	for g = 0, groups - 1 do
		local members = {}
		for m = 1, 5 do members[m] = 5 * g + m end
		list[g + 1] = { g = g, members = members, party = s:group(members), instance = 9001 + g, boss = 90011 + g }
	end
	for _, one in ipairs(list) do
		for _, i in ipairs(one.members) do
			local c = s:client(i)
			c.ns.Encounters.Set({
				instances = { [one.instance] = { l = 60, g = 5, raid = false, last = one.boss, bosses = { one.boss }, optional = {},
					src = "obs" } },
				encounters = { [one.boss] = { i = one.instance, src = "obs" } },
			})
			c.Mock.EnterInstance({ instanceID = one.instance, difficultyID = 1, maxPlayers = 5, type = "party" })
		end
	end
	s:advance(60)
	for _, one in ipairs(list) do
		for _, i in ipairs(one.members) do
			local c = s:client(i)
			c.Mock.StartEncounter(one.boss)
			c:lockdown(true)
		end
	end
	s:advance(60)
	for _, one in ipairs(list) do
		for _, i in ipairs(one.members) do s:client(i).Mock.EndEncounter(true) end
	end
	s:advance(locked)
	for _, c in ipairs(s.clients) do c:lockdown(false) end
	s:advance(300)
	s:check()
	return s, list
end

-- How many of the witnesses that an event could have it has: every other player of the group. None from outside.
local function witnesses(s, list)
	local got, could = 0, 0
	for _, one in ipairs(list) do
		local keys = {}
		for _, i in ipairs(one.members) do keys[s:client(i).key] = true end
		for _, i in ipairs(one.members) do
			local c = s:client(i)
			truthy(#char(c).ledger >= 3, "the boss, the first kill, the clear")
			for _, ev in ipairs(char(c).ledger) do
				could = could + 4
				for _, name in ipairs(ev.w or {}) do
					truthy(keys[name] and name ~= c.key, "a witness is another one of the group")
					got = got + 1
				end
			end
		end
	end
	return got, could
end

describe("bosses killed by four groups of five", function()
	it("are confirmed by everybody when the chat locked for the fight and nothing is lost", function()
		local s, list = raid(0, 4, 120)
		local got, could = witnesses(s, list)
		eq(got, could, "every event has the four others")
		for _, c in ipairs(s.clients) do
			for _, ev in ipairs(char(c).ledger) do eq(ev.tl, 3, ev.r) end
			eq(c.ns.Attestation.Stats().sent, 1, "one message for a kill")
		end
	end)

	it("lose a confirmation for each lost message, and no more", function()
		local s, list = raid(0.2, 4, 120)
		local got, could = witnesses(s, list)
		local share = got / could
		T.log(("with 20%% of the messages lost: %.0f%% of the witnesses arrive (%d of %d)"):format(100 * share, got, could))
		truthy(share > 0.7 and share < 0.9, share)
		for _, c in ipairs(s.clients) do eq(c.ns.Attestation.Stats().sent, 1, "told once, never again") end
	end)

	it("are not confirmed when the chat stays locked longer than a confirmation waits (V5-a)", function()
		local s, list = raid(0, 1, 35 * 60)
		local got = witnesses(s, list)
		eq(got, 0)
		for _, c in ipairs(s.clients) do eq(c.ns.Attestation.Stats().lost.EXPIRED, 1) end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Trial accounts
---------------------------------------------------------------------------------------------------------------------
describe("trial accounts, which cannot send", function()
	it("send nothing, learn the others, and disturb nobody", function()
		local s = new({ clients = 12, seed = 17, trial = function(i) return i % 4 == 0 end })
		for g = 0, 1 do s:group({ 6 * g + 1, 6 * g + 2, 6 * g + 3, 6 * g + 4, 6 * g + 5 }) end   -- a trial in each
		for _, c in ipairs(s.clients) do history(c) end
		s:advance(900)
		for _, members in ipairs({ { 1, 2, 3, 5 }, { 7, 9, 10, 11 } }) do   -- 4 and 8 are trials
			for m, i in ipairs(members) do members[m] = s:client(i) end
			eq(#behind(members), 0)
		end
		for _, i in ipairs({ 1, 2, 3, 4, 5 }) do s:client(i).ns.Ledger:Record("DEL_BOSS", "enc:7", { l = 60 }) end
		s:advance(1800)

		local others, trials = {}, {}
		for _, c in ipairs(s.clients) do
			local list = c.trial and trials or others
			list[#list + 1] = c
		end
		eq(#trials, 3)
		eq(unheard(others), 0)
		for _, c in ipairs(trials) do
			eq(c.attempts, 0, "not even tried")
			deepEq(c.sent, {})
			truthy(c.ns.ProfileStore:Count() >= 9, "they hear the others")
			for _, other in ipairs(others) do isNil(other.ns.ProfileStore:Get(c.key), "nobody has heard them") end
		end
		local sum = stats(others)
		eq(sum.timeout, 0)
		eq(sum.many + sum.often, 0)
		local confirmed = 0
		for _, ev in ipairs(char(s:client(1)).ledger) do
			if ev.r == "DEL_BOSS" and ev.k:find("enc:7", 1, true) then
				eq(#ev.w, 3, "the three others of the group who can tell")
				confirmed = confirmed + 1
			end
		end
		eq(confirmed, 1)
		s:check()
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- A thousand players (--long)
---------------------------------------------------------------------------------------------------------------------
-- The first client of the group g: 16 groups of a guild each, 24 of players without one or of the last guilds.
local function firstOf(g)
	if g < 16 then return 1 + 50 * g end
	return 801 + 5 * (g - 16)
end

describe("a mega-realm", function()
	it("of 1 000 players stays within the traffic budget (--long)", function()
		if not T.long then return T.log("skipped: run with --long") end
		local n, minutes = 1000, 15
		-- 800 in 16 guilds of 50, 200 without; the logins spread over the first 10 minutes, as after a restart of the server
		local s = new({ clients = n, seed = 23, lean = true, times = true, loginWithin = 600, ready = history,
			guild = function(i) return i <= 800 and ("Guild" .. math.floor((i - 1) / 50)) or nil end })
		for g = 0, 39 do
			local first = firstOf(g)
			s:group({ first, first + 1, first + 2, first + 3, first + 4 })
		end
		for minute = 1, minutes do
			s:advance(60)
			if minute == 12 then   -- a boss for each group
				for g = 0, 39 do
					for m = 0, 4 do
						s:client(firstOf(g) + m).ns.Ledger:Record("DEL_BOSS", "enc:" .. (3000 + 100 * g + minute), { l = 60 })
					end
				end
			end
			if minute == 13 then   -- 200 players open two profiles each
				for i = 1, 200 do
					local c = s:client(5 * i)
					for k = 1, 2 do c.ns.Sync:Want(s:client((5 * i + k) % n + 1).key, 2) end
				end
			end
		end
		s:check()
		logTraffic(s, ("%d minutes of %d players:"):format(minutes, n), minutes * 60)
		local t = withinBudget(s, minutes * 60)
		withinRates(s)
		truthy(t.perClient.peak <= 50, t.perClient.peak)
		local sum = stats(s.clients)
		T.log(("questions %d, answered %d, without an answer %d (%.0f%%), ignored as too many %d, players still waiting "
			.. "to be asked %d"):format(sum.asked, sum.answers, sum.timeout, 100 * sum.timeout / math.max(sum.asked, 1),
			sum.many, sum.waiting))

		-- Nobody asks by themself, so the questions are those of the groups and of the profiles opened. Who logged in later than
		-- another hears them only at their next beacon, up to 18 minutes after the one before.
		local guild = {}
		for i = 1, 50 do guild[i] = s:client(i) end
		local missing = unheard(guild)
		local known, met = 0, 0
		for _, c in ipairs(s.clients) do known = known + c.ns.ProfileStore:Count() end
		for g = 0, 39 do
			local party = {}
			for m = 0, 4 do party[m + 1] = s:client(firstOf(g) + m) end
			for _, a in ipairs(party) do
				for _, b in ipairs(party) do
					local p = a ~= b and a.ns.ProfileStore:Get(b.key)
					if p and p.head then met = met + 1 end
				end
			end
		end
		T.log(("a guild of 50: %d of %d pairs without the newest beacon; players known per client: %.0f of %d; heads in the groups: "
			.. "%d of 800"):format(missing, 50 * 49, known / n, n - 1, met))
		truthy(met >= 780, met)
		truthy(sum.asked <= 800 + 400 + 40, sum.asked)
	end)
end)
