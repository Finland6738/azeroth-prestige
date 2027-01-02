-- Domain/Attestation.lua (M4.6, SPEC-05 §11.2-§11.4, SPEC-06 §12.2.4-§12.2.6, §12.7): the witnesses of group events, their
-- weight, the verified ratio, the log of what we told and the questions to witnesses. T1-T8 are the cases of SPEC-05 §11.3.
-- Several clients run in turns (T.newClient, Tests/lib/harness.lua) and `run` carries the messages between them.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local DAY = 86400
local PREFIX = "AZPRES"
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local OFF = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false, ui = false,
	celebrations = false }
local ALICE, BOB, CARL = "Testchar-Ashgrove", "Bob-Stormrage", "Carl-Stormrage"
local A, B, C = ALICE .. "-Forever", BOB .. "-Forever", CARL .. "-Forever"

local function config(features)
	return function(M)
		M.features = { network = true }
		for name, on in pairs(OFF) do M.features[name] = on end
		for name, on in pairs(features or {}) do M.features[name] = on end
		M.SetServerTime(NOW)
		M.player.guild = "Dawn"
		M.player.realm, M.player.surname = "", "Ashgrove"
	end
end

local function char() return AzerothPrestigeCharDB end
local function now() return GetServerTime() end
local function L() return NS.Ledger end
local function Att() return NS.Attestation end
local function party(raid)
	local members = {}
	for i = 1, 4 do members[i] = { name = "Member" .. i, level = 60 } end
	Mock.group.Set{ raid = raid, members = members }
end
-- What this client sent: the data of each message of the kind.
local function sent(kind)
	local out = {}
	for _, e in ipairs(Mock.chat.SentWithPrefix(PREFIX)) do
		if e.message:match("^1(%u%u%u)") == kind then
			local m = assert(NS.Codec.Decode(e.message, now()))
			out[#out + 1] = { dist = e.chatType, target = e.target, data = m.data, seq = m.seq, time = e.time }
		end
	end
	return out
end
-- Another player tells that they were at these events.
local function tells(sender, t, keys, dist)
	local text = assert(NS.Codec.Encode("ATT", 0, { t = t, k = type(keys) == "table" and keys or { keys } }))
	truthy(Mock.chat.Receive(PREFIX, text, dist or "PARTY", sender))
end
local function sender(i) return ("P%s-Stormrage"):format(string.char(97 + math.floor(i / 26), 97 + i % 26)) end
local function boss(k, opts) return assert(L():Record("DEL_BOSS", k or "enc:1", { l = 60 }, opts)) end
local serial = 0
-- An event of the time t, already in the past.
local function old(t, k, more)
	serial = serial + 1
	local ev = { id = ("e%015x"):format(serial), t = t, r = "DEL_BOSS", k = k or "enc:1", rv = 1, c = { l = 60, pl = 60, gmx = 60 } }
	for name, value in pairs(more or {}) do ev[name] = value end
	assert(L():Append(ev, t))
	return char().ledger[#char().ledger]
end
local function between(v, low, high) truthy(v >= low and v <= high, v) end
local function vr() return Att().RatioOf(L():Summary()) end
-- Same text, whatever the order of the keys: to see that nothing was written.
local function dump(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i, k in ipairs(keys) do keys[i] = tostring(k) .. "=" .. dump(v[k]) end
	return "{" .. table.concat(keys, ",") .. "}"
end

---------------------------------------------------------------------------------------------------------------------
-- Several clients
---------------------------------------------------------------------------------------------------------------------
local all   -- { { client, sender, told }, ... }

local function carry(from)
	local list, new = Mock.chat.SentWithPrefix(PREFIX), {}
	for i = from.told + 1, #list do new[#new + 1] = list[i] end
	from.told = #list
	for _, to in ipairs(all) do
		if to ~= from and new[1] then
			T.switchTo(to.client)
			for _, e in ipairs(new) do
				if e.chatType ~= "WHISPER" or e.target == to.sender then
					Mock.chat.Receive(PREFIX, e.message, e.chatType, from.sender)
				end
			end
		end
	end
end
local function run(seconds)
	local here = T.client()
	for _ = 1, seconds do
		for _, one in ipairs(all) do
			T.switchTo(one.client)
			Mock.Advance(1, 0.5)
			carry(one)
		end
	end
	T.switchTo(here)
end
local function everybody(fn)
	local here = T.client()
	for _, one in ipairs(all) do
		T.switchTo(one.client)
		fn(one)
		eq(#Mock.errors, 0)
	end
	T.switchTo(here)
end
local function as(who, fn)
	everybody(function(one) if one.sender == who then fn() end end)
end
-- Alice, the client of the test, with Bob and Carl.
local function meet()
	all = { { client = T.client(), sender = ALICE, told = 0 } }
	for i, who in ipairs({ "Bob", "Carl" }) do
		local client = T.newClient(function(M)
			M.player.name, M.player.surname, M.player.guid = who, "Stormrage", "Player-1-0000B00" .. i
		end)
		all[#all + 1] = { client = client, sender = who .. "-Stormrage", told = 0 }
	end
	T.switchTo(all[1].client)
end

---------------------------------------------------------------------------------------------------------------------
describe("with the switch network off", function()
	before_boot(config({ network = false, ui = true }))

	it("nothing is listened to, sent, timed or saved, and the page is as before", function()
		party()
		local ev = boss()
		falsy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("ATT", 0, { t = now(), k = { "enc:1" } })), "PARTY", BOB))
		Att():Heard(B, now(), { "enc:1" })
		Att():Verify(B)
		Mock.Advance(400, 1)
		isNil(ev.w)
		eq(ev.tl, 1)
		eq(#Mock.chat.attempts, 0)
		isNil(char().witness)
		isNil(char().witnessLog)
		eq(NS.Bus:Count("LEDGER_WITNESSED"), 0)
		for _, key in ipairs({ "attest.send", "attest.ask" }) do falsy(NS.Timers:Waiting(key)) end
		deepEq(Att():DebugLines(), {})
		Mock.Slash("/prestige")
		eq(NS.Bus:Count("LEDGER_WITNESSED"), 0)
		contains(NS.ProfileView.pages.overview.profile.me.vr:GetText(), "— (M4)")
	end)
end)

describe("a boss killed by a group of 5, 3 of them with the addon (A1, T1)", function()
	before_boot(config({ delver = true }))

	it("gives each of the three the other two as witnesses, on every event of the kill", function()
		meet()
		everybody(function()
			NS.Encounters.Set({
				instances = { [9001] = { l = 60, g = 5, raid = false, last = 90011, bosses = { 90011 }, optional = {}, src = "obs" } },
				encounters = { [90011] = { i = 9001, src = "obs" } },
			})
			party()
			Mock.EnterInstance({ instanceID = 9001, difficultyID = 1, maxPlayers = 5, type = "party" })
			Mock.StepClock(40)
			Mock.StartEncounter(90011)
			Mock.chat.lockdown = true
		end)
		run(60)
		everybody(function() Mock.EndEncounter(true) end)
		run(20)
		local ids = {}
		everybody(function()
			eq(#char().ledger >= 4, true, "the boss, the first kill, the clear, the full clear")
			for _, ev in ipairs(char().ledger) do isNil(ev.w, "nobody can speak yet") end
			eq(#sent("ATT"), 0)
			Mock.chat.lockdown = false
		end)
		run(20)
		everybody(function(one)
			local others = {}
			for _, key in ipairs({ A, B, C }) do if key ~= one.sender .. "-Forever" then others[key] = true end end
			for _, ev in ipairs(char().ledger) do
				eq(#ev.w, 2, ev.r)
				for _, name in ipairs(ev.w) do truthy(others[name], "a witness is one of the other two") end
				eq(ev.tl, 3)
				ids[ev.id] = (ids[ev.id] or 0) + 1
			end
			eq(#sent("ATT"), 1, "one message for the whole kill")
			deepEq(sent("ATT")[1].data.k, { "enc:90011", "inst:9001" })
			eq(vr().total, 100)
			eq(#char().witnessLog, 2)
			for _, entry in ipairs(char().witnessLog) do eq(#entry[3], 2) end
		end)
		for _, n in pairs(ids) do eq(n, 1, "each has their own events") end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- One client, and players who are only messages
---------------------------------------------------------------------------------------------------------------------
describe("a witness", function()
	before_boot(config())

	it("is never a character of our own account, with an old name neither (T2)", function()
		local chars = AzerothPrestigeDB.myChars
		chars[B] = { guid = "Player-1-0000A002", firstSeen = 1, lastSeen = 1 }
		chars[C] = { guid = "Player-1-0000A001", firstSeen = 1, lastSeen = 1, renamedTo = A }
		party()
		local ev = boss()
		for _, who in ipairs({ BOB, CARL, ALICE }) do tells(who, now(), "enc:1") end
		Mock.Advance(5)
		for _, who in ipairs({ BOB, CARL }) do tells(who, now(), "enc:1") end
		isNil(ev.w)
		eq(ev.tl, 1)
		isNil(char().witness)
		deepEq(char().witnessLog[1][3], {})
		eq(Att().Stats().ignored.MINE, 4)
	end)

	it("counts also when they speak before our event, or after half an hour of lockdown (T3)", function()
		party()
		local at = now()
		tells(BOB, at, "enc:1")
		eq(Att().Stats().early, 1)
		Mock.Advance(60)
		local ev = boss()
		Mock.Advance(3)
		deepEq(ev.w, { B })
		eq(Att().Stats().early, 0)
		Mock.Advance(1740, 10)
		tells(CARL, at, "enc:1")
		deepEq(ev.w, { B, C })
		-- our own message left: both are in what we remember of it
		deepEq(char().witnessLog[1][3], { B, C })
	end)

	it("needs the same event, within 120 seconds (T3)", function()
		party()
		local ev = boss()
		local t = ev.t
		Mock.Advance(130)
		tells(BOB, t + 121, "enc:1")
		tells(BOB, t - 121, "enc:1")
		tells(BOB, t, "enc:2")
		tells(BOB, t, "inst:1")
		Mock.Advance(3)
		isNil(ev.w)
		tells(BOB, t + 120, "enc:1")
		tells(CARL, t - 120, "enc:1")
		deepEq(ev.w, { B, C })
	end)

	it("who speaks before our event is forgotten after 5 minutes", function()
		party()
		tells(BOB, now(), "enc:1")
		Mock.Advance(301)
		local ev = old(now() - 200, "enc:1")
		boss("enc:5")
		Mock.Advance(3)
		isNil(ev.w)
		eq(Att().Stats().early, 0)
	end)

	it("counts only from the party, the raid or the instance (T4)", function()
		party()
		local ev = boss()
		for _, dist in ipairs({ "WHISPER", "GUILD", "CHANNEL" }) do tells(BOB, now(), "enc:1", dist) end
		isNil(ev.w)
		eq(Att().Stats().heard, 0)
		for i, dist in ipairs({ "PARTY", "RAID", "INSTANCE_CHAT" }) do
			tells(sender(i), now(), "enc:1", dist)
			eq(#ev.w, i, dist)
		end
	end)

	it("is written once, five for an event, and the sixth is only in the log", function()
		party()
		local ev = boss()
		Mock.Advance(3)
		for i = 1, 8 do
			tells(sender(i), now(), "enc:1")
			tells(sender(i), now(), "enc:1")
		end
		eq(#ev.w, 5)
		eq(#char().witnessLog[1][3], 8)
		eq(char().witness.n, 1)
	end)

	it("confirms the occurrences of a context by its subject, and no event of another rule", function()
		party()
		local ev = old(now(), "enc:1#2")
		local quest = assert(L():Record("ADV_QUEST", "enc:1", { l = 30 }))
		local sim = assert(L():Record("DEL_BOSS", "enc:1", { l = 60 }, { src = "SIM", t = now() - 60 }))
		tells(BOB, now(), "enc:1")
		deepEq(ev.w, { B })
		isNil(quest.w)
		isNil(sim.w)
		eq(sim.tl, 0)
	end)

	it("changes no point, no rank, no id and no digest, only the trust", function()
		party()
		local ev = boss()
		local id, points, peak, digest = ev.id, L():Points(), L():Peak(), L():Digest()
		local risen = {}
		NS.Bus:On("LEDGER_WITNESSED", function(...) risen[#risen + 1] = { ... } end)
		eq(vr().DEL, 0)
		tells(BOB, now(), "enc:1")
		tells(CARL, now(), "enc:1")
		deepEq(risen, { { id, 3 } }, "told once")
		eq(ev.id, id)
		deepEq(L():Points(), points)
		deepEq(L():Peak(), peak)
		deepEq(L():Digest(), digest)
		eq(vr().DEL, 100)
		NS.Ledger:Recompute()
		deepEq(L():Points(), points)
		Mock.Reload()
		deepEq(char().ledger[1].w, { B, C })
		deepEq(L():Digest(), digest)
		eq(vr().total, 100)
	end)

	it("nothing is written in data that is read only", function()
		party()
		local ev = boss()
		Mock.Advance(3)
		NS.Config.IsReadOnly = function() return true end
		local before = dump(char())
		tells(BOB, now(), "enc:1")
		isNil(ev.w)
		eq(dump(char()), before)
		falsy(Att():Confirms(B, now(), "enc:1"))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the weight of a witness", function()
	before_boot(config())

	-- `n` events, each told by all of these players at once.
	local function evenings(n, who)
		for i = 1, n do
			old(NOW + i * 600, "enc:" .. i)
			for _, name in ipairs(who) do Att():Heard(name, NOW + i * 600, { "enc:" .. i }) end
		end
	end

	it("the same one a hundred times confirms about a fifth (T5)", function()
		evenings(4, { B })
		eq(vr().DEL, 100, "the first five always")
		for i = 5, 100 do
			old(NOW + i * 600, "enc:" .. i)
			Att():Heard(B, NOW + i * 600, { "enc:" .. i })
		end
		eq(char().witness.n, 100)
		between(char().witness.by[B], 19, 21)
		between(vr().DEL, 19, 21)
		for _, ev in ipairs(char().ledger) do deepEq(ev.w, { B }, "the name stays in every event") end
	end)

	it("four fixed ones about four fifths, and five everything but a few (T5)", function()
		local four = { B, C, sender(1) .. "-Forever", sender(2) .. "-Forever" }
		evenings(100, four)
		between(vr().DEL, 76, 84)
		for _, name in ipairs(four) do between(char().witness.by[name], 18, 21) end
	end)

	it("a name that comes later can make rise what the first could not", function()
		evenings(40, { B })
		local ev = char().ledger[39]
		eq(ev.tl, 1)
		Att():Heard(C, ev.t, { ev.k })
		eq(ev.tl, 3)
		eq(char().witness.n, 40, "the same event")
		eq(char().witness.by[C], 1)
	end)

	it("an event without points gets the name and counts for nothing (T6)", function()
		local ev = old(NOW + 600, "enc:1", { why = "BOOST:G" })
		eq(ev.pp, 0)
		Att():Heard(B, ev.t, { "enc:1" })
		deepEq(ev.w, { B })
		eq(ev.tl, 1)
		eq(vr().total, 0)
		isNil(char().witness)
	end)

	it("keeps 500 names, and those with the fewest events leave", function()
		old(NOW + 600, "enc:1")
		char().witness = { n = 2000, by = {} }
		for i = 1, 500 do char().witness.by["N" .. i] = i == 77 and 1 or 2 end
		Att():Heard(B, NOW + 600, { "enc:1" })
		local by, n = char().witness.by, 0
		for _ in pairs(by) do n = n + 1 end
		eq(n, 500)
		eq(by[B], 1)
		isNil(by.N77)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the verified ratio", function()
	before_boot(config())

	it("counts live events of the rules the server can confirm, without writing in them (Q41)", function()
		local quest = assert(L():Record("ADV_QUEST", "q:1", { l = 30 }))
		local area = assert(L():Record("PAT_AREA", "area:1"))
		local flight = assert(L():Record("PAT_FLIGHT", "node:1", nil, { src = "BF", tl = 2 }))
		local secret = assert(L():Record("PAT_SECRET", "s:1", { v = 250 }))
		local ev = boss()
		deepEq({ Att().Level(quest), Att().Level(area), Att().Level(flight), Att().Level(secret), Att().Level(ev) },
			{ 2, 2, 2, 1, 1 })
		eq(Att().Level({ r = "ADV_QUEST", src = "SIM", tl = 3 }), 0)
		eq(quest.tl, 1)
		local r = vr()
		eq(r.ADV, 100)
		eq(r.PAT, math.floor(100 * 85 / 335), "rounded down")
		eq(r.DEL, 0)
		eq(r.VAN, 0, "no points")
		eq(r.total, math.floor(100 * (quest.pp + 85) / (quest.pp + 335 + 60)))
	end)

	it("is the same before and after a compaction (T8)", function()
		for i = 1, 120 do
			old(NOW + i * 600, "enc:" .. i % 9)
			if i % 3 == 0 then Att():Heard(({ B, C })[1 + i % 2], NOW + i * 600, { "enc:" .. i % 9 }) end
			if i % 4 == 0 then old(NOW + i * 600 + 1, "area:" .. i, { r = "PAT_AREA" }) end
			if i % 5 == 0 then old(NOW + i * 600 + 2, "s:" .. i, { r = "PAT_SECRET", c = { v = 200 } }) end
		end
		local before, s = vr(), L():Summary()
		truthy(before.DEL > 0 and before.DEL < 100 and before.PAT > 0 and before.PAT < 100)
		eq(L():Compact(NOW + 40 * DAY), #char().ledger + 120 + 30 + 24)
		eq(#char().ledger, 0)
		deepEq(vr(), before)
		deepEq(L():Summary().rules, s.rules)
	end)

	it("is never above 100, with an aggregate changed by hand neither", function()
		char().compact["DEL_BOSS:enc:1"] = { n = 1, pp = 100, pv = 5000, t1 = NOW - 40 * DAY, t2 = NOW - 40 * DAY }
		L():Recompute()
		deepEq(vr().DEL, 100)
		eq(L():Summary().rules.DEL_BOSS.pv, 100)
	end)

	it("is given at once to who can wait for it, and the page never reads the ledger itself", function()
		isNil(NS.Attestation:Ratio())
		party()
		boss()
		tells(BOB, now(), "enc:1")
		local got
		Att():Ratio(function(ratio) got = ratio end)
		Mock.Advance(1)
		eq(got.total, 100)
		eq(Att():Ratio().total, 100)
	end)

	it("is never the one of a character whose data was replaced: it is read again (D-65)", function()
		local empty = NS.Config.Copy(NS.Config:Char())
		party()
		boss()
		tells(BOB, now(), "enc:1")
		Att():Ratio()
		Mock.Advance(1)
		eq(Att():Ratio().total, 100)
		Mock.Advance(1)
		NS.Config.db.char = empty
		contains(table.concat(Att():DebugLines(), "\n"), "verified: not read yet")
		local got
		local known = Att():Ratio(function(ratio) got = ratio end)
		truthy(known == nil or known.total == 0, "the last one known was of the other one")
		Mock.Advance(1)
		eq(got.total, 0)
		eq(Att():Ratio().total, 0)
	end)

	it("nor is it while the ledger is being read: who waits is told the one of the new data", function()
		for i = 1, 450 do old(now(), "enc:" .. i, { tl = 3 }) end
		local empty, full, clock, got = NS.Config.Copy(NS.Config.defaults.char), char(), 0, {}
		debugprofilestop = function() clock = clock + 5 return clock end   -- one piece of work for each frame
		Att():Ratio(function(ratio) got[#got + 1] = ratio and ratio.total or "none" end)
		deepEq(got, {})
		NS.Config.db.char = empty
		isNil(Att():Ratio())
		Mock.Advance(3)
		deepEq(got, { 0 })
		NS.Config.db.char = full
		isNil(Att():Ratio(), "and back")
		Mock.Advance(3)
		eq(Att():Ratio().total, 100)
	end)

	it("a summary read while an event is being added is not kept without its points", function()
		NS.Bus:On("LEDGER_APPENDED", function() L():Summary() end)
		NS.Bus:On("POINTS_CHANGED", function() L():Summary() end)
		L():Record("DEL_PROGRESS", "raid:1", { g = 40 })
		eq(L():Summary().points.DEL, 5000)
		deepEq(L():Summary().peak, L():Peak())
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("what we tell the group", function()
	before_boot(config())

	it("leaves 2 seconds after the last event of a kill, three events in a message", function()
		party(true)
		local t = now()
		for i = 1, 4 do old(t, "enc:" .. i) end
		old(t, "enc:1", { r = "DEL_CLEAR" })
		Mock.Advance(1.5, 0.5)
		old(t, "inst:1", { r = "DEL_FULL_CLEAR" })
		Mock.Advance(1.5, 0.5)
		eq(#sent("ATT"), 0)
		Mock.Advance(2, 0.5)
		local list = sent("ATT")
		eq(#list, 2)
		eq(list[1].dist, "RAID")
		deepEq({ list[1].data, list[2].data }, { { t = t, k = { "enc:1", "enc:2", "enc:3" } }, { t = t, k = { "enc:4", "inst:1" } } })
		eq(#char().witnessLog, 5)
	end)

	it("is nothing for an event that is not of a group, for a simulated or an old one, and when alone", function()
		party()
		L():Record("ADV_QUEST", "q:1", { l = 30 })
		boss("enc:2", { src = "SIM" })
		old(now() - 121, "enc:3")
		Mock.Advance(5)
		Mock.group.Leave()
		boss("enc:4")
		Mock.Advance(5)
		eq(#sent("ATT"), 0)
		isNil(char().witnessLog)
		eq(Att().Stats().leaving, 0)
	end)

	it("waits for the end of the lockdown, and is remembered only when it has left", function()
		party()
		Mock.chat.lockdown = true
		boss()
		Mock.Advance(600, 1)
		tells(BOB, now() - 600, "enc:1")
		eq(Att().Stats().leaving, 1)
		isNil(char().witnessLog)
		falsy(Att():Confirms(B, now() - 600, "enc:1"))
		Mock.chat.lockdown = false
		Mock.Advance(20, 1)
		eq(#sent("ATT"), 1)
		eq(#char().witnessLog, 1)
		deepEq(char().witnessLog[1][3], { B }, "who spoke while we waited is there")
		truthy(Att():Confirms(B, now() - 620, "enc:1"))
	end)

	it("a lockdown longer than the message lives, or a logout in the middle, loses one confirmation and nothing else", function()
		party()
		Mock.chat.lockdown = true
		boss()
		Mock.Advance(1900, 5)
		eq(Att().Stats().leaving, 0)
		isNil(char().witnessLog)
		eq(Att().Stats().sent, 0)
		boss("enc:2")
		Mock.Advance(1, 0.5)
		Mock.Reload()
		eq(#char().ledger, 2)
		isNil(char().witnessLog)
		party()
		tells(BOB, now(), "enc:2")
		deepEq(char().ledger[2].w, { B }, "who speaks after our /reload still counts")
		boss("enc:3")
		Mock.chat.lockdown = false
		Mock.Advance(10)
		eq(#char().witnessLog, 1)
	end)

	it("the log keeps 3 000 entries of 90 days with 39 names, in order of time", function()
		local log = {}
		for i = 1, 3200 do log[i] = { NOW - 80 * DAY + i * 600, "enc:" .. i, {} } end
		table.insert(log, 1, { NOW - 91 * DAY, "enc:0", { B } })
		char().witnessLog = log
		Mock.Reload()
		party()
		eq(#char().witnessLog, 3000)
		eq(char().witnessLog[1][2], "enc:201")
		boss("enc:9")
		Mock.Advance(4)
		log = char().witnessLog
		eq(#log, 3000)
		eq(log[3000][2], "enc:9")
		eq(log[1][2], "enc:202")
		for i = 1, 60 do Att():Heard(sender(i) .. "-Forever", now(), { "enc:9" }) end
		eq(#log[3000][3], 39)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("hostile data", function()
	before_boot(config())

	it("confirmations of events that do not exist, by the thousand, cost little memory and change nothing", function()
		party(true)
		for i = 1, 5000 do old(NOW - 5000 + i, "enc:" .. i, { r = i % 2 == 0 and "DEL_BOSS" or "PAT_AREA" }) end
		local before = dump(char())
		local start = os.clock()
		for i = 1, 40 do
			for n = 1, 60 do tells(sender(i), now() - n * 5, { "enc:none" .. n, "enc:x", "inst:y" }) end
		end
		local took = os.clock() - start
		truthy(took < 10, took)
		eq(Att().Stats().early, 50)
		eq(dump(char()), before)
		eq(#sent("ATT"), 0)
		truthy(Att().Stats().heard <= 40 * 20, "the budget of the router")
	end)

	it("one player has five of the places for who speaks early", function()
		party()
		for i = 1, 15 do tells(BOB, now(), "enc:no" .. i) end
		tells(CARL, now(), "enc:1")
		eq(Att().Stats().early, 6)
		local ev = boss()
		Mock.Advance(3)
		deepEq(ev.w, { C })
	end)

	it("saved lists changed by hand are repaired or thrown away, and a question about them is answered", function()
		party()
		boss()
		tells(BOB, now(), "enc:1")
		Mock.Advance(4)
		for i, broken in ipairs({
			{ witness = { n = "x", by = { [B] = -1, [3] = 2, [C] = 4 } }, witnessLog = { 7, { "a", 1, {} }, { now(), "enc:1", "no" },
				{ now(), "enc:1", { 5, {}, B } }, { now() - 60, "enc:3", {} }, x = { now(), "enc:4", {} } } },
			{ witness = { by = 4 }, witnessLog = { { now() + 30 * DAY, "enc:1", { C } } } },
			{ witness = 5, witnessLog = "text" },
		}) do
			for name, value in pairs(broken) do char()[name] = value end
			char().ledger[1].w = { {}, 5, "", B }
			Mock.Reload()
			party()
			if i == 1 then
				deepEq(char().witness, { n = 0, by = { [C] = 4 } })
				eq(#char().witnessLog, 3)
				truthy(char().witnessLog[1][1] < char().witnessLog[2][1])
				truthy(Att():Confirms(B, now(), "enc:1"))
			end
			falsy(Att():Confirms(C, now(), "enc:1"))
			tells(CARL, now() - 1, "enc:1")
			boss("enc:" .. 10 + i)
			Mock.Advance(4)
			eq(#Mock.errors, 0)
			eq(Att().Rows(L():Summary().confirmed)[1].w, B, "only what is a key is told")
		end
	end)

	it("nobody's name is in the report, in the log of the addon or in the timers", function()
		party()
		tells(BOB, now(), "enc:1")
		boss()
		tells(CARL, now(), "enc:1")
		Att():Heard(sender(3) .. "-Forever", now(), { "enc:7" })
		Mock.Advance(4)
		local text = table.concat(NS.Net:DebugLines(), "\n") .. table.concat(NS.Timers:DebugLines(), "\n")
			.. dump(NS.Log) .. table.concat(Mock.PlainOutput(), "\n")
		contains(text, "confirmations: 1 told, 0 waiting, not told: none; 3 heard, 1 without an event yet, ignored: none")
		contains(text, "witnesses: 2 name(s) written, 1 event(s) confirmed now; saved: 1 event(s) with one, 1 name(s), 1 told")
		for _, word in ipairs({ "Bob", "Carl", "Stormrage", "Pad" }) do falsy(text:find(word, 1, true), word) end
	end)

	it("a raid evening on a ledger of 5 000 events holds no frame", function()
		for i = 1, 5000 do
			old(NOW - 6 * DAY + i * 60, "enc:" .. i % 50, { r = i % 3 == 0 and "PAT_SECRET" or "DEL_BOSS", k = "s:" .. i })
		end
		party(true)
		local worst = 0
		for kill = 1, 10 do
			local t = now()
			for _, r in ipairs({ "DEL_BOSS_RAID", "DEL_FIRST_KILL", "DEL_CLEAR" }) do old(t, "enc:" .. 900 + kill, { r = r }) end
			for i = 1, 39 do
				local start = os.clock()
				tells(sender(i), t, { "enc:" .. 900 + kill, "inst:1" }, "RAID")
				worst = math.max(worst, os.clock() - start)
			end
			Mock.Advance(5)
		end
		truthy(worst < 0.05, worst)
		eq(#sent("ATT"), 10)
		eq(#char().witnessLog, 10)
		eq(#char().witnessLog[10][3], 39)
		-- the whole is read by a job, in many pieces
		local pauses = 0
		L():Summary(function() pauses = pauses + 1 end)
		truthy(pauses >= 50, pauses)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- What the others see
---------------------------------------------------------------------------------------------------------------------
describe("section W", function()
	before_boot(config())

	it("has the newest confirmed events, one for each witness as far as possible, and never a character of ours", function()
		AzerothPrestigeDB.myChars["Alt-Ashgrove-Forever"] = { firstSeen = 1, lastSeen = 1 }
		local function confirmed(i, w, k) return { t = NOW + i, k = k or "enc:" .. i, w = w } end
		local rows = Att().Rows({ confirmed(9, { B }), confirmed(8, { B, C }), confirmed(7, { "Alt-Ashgrove-Forever" }),
			confirmed(6, { C, "no key" }), confirmed(5, { B }, "enc:5#2"), confirmed(4, { B }, "bad key\1") })
		deepEq(rows, { { t = NOW + 9, k = "enc:9", w = B }, { t = NOW + 8, k = "enc:8", w = C }, { t = NOW + 6, k = "enc:6", w = C },
			{ t = NOW + 5, k = "enc:5", w = B } })
		local many = {}
		for i = 40, 1, -1 do many[#many + 1] = confirmed(i, { i > 5 and B or sender(i) .. "-Forever" }) end
		rows = Att().Rows(many)
		eq(#rows, 10)
		local who = {}
		for _, row in ipairs(rows) do who[row.w] = true end
		for i = 1, 5 do truthy(who[sender(i) .. "-Forever"], i) end
		isNil(Att().Rows({}))
	end)
end)

describe("the profile of an honest player with witnesses", function()
	before_boot(config())

	-- Alice plays with Bob; Carl opens her profile, twice. Returns what he has.
	local function seen(play)
		meet()
		play()
		run(50)
		local p
		as(CARL, function()
			truthy(NS.Sync:Want(A, 2))
			run(8)
			p = NS.ProfileStore:Get(A)
			notNil(p and p.sections, "the whole came")
			falsy(p.flagged, "check C" .. tostring(p.why))
			eq(NS.ProfileStore.Stats().rewritten, 0)
		end)
		return p
	end

	it("passes every check, with its ratio, its counters and its witnesses", function()
		local p = seen(function()
			for i = 1, 12 do
				old(NOW - 1200 + i, "enc:" .. i)
				Att():Heard(B, NOW - 1200 + i, { "enc:" .. i })
			end
			L():Record("PAT_AREA", "area:1")
		end)
		eq(p.head.vrc.DEL, 41)
		eq(p.head.vrc.PAT, 100)
		eq(p.vr, p.head.vr)
		deepEq(p.sections.S[1], { r = "DEL_BOSS", n = 12, pp = 720, pv = 300 })
		eq(p.sections.S[2].pv, 25)
		eq(#p.sections.W, 5)
		eq(p.sections.W[1].w, B)
		eq(p.sections.E[1].tl, 2)
	end)

	it("passes them again when a witness comes later: same points, same digest, another version", function()
		local first = seen(function()
			for i = 1, 3 do boss("enc:" .. i) end
		end)
		eq(first.vr, 0)
		isNil(first.sections.W)
		for i = 1, 3 do Att():Heard(B, NOW, { "enc:" .. i }) end
		run(1100)
		as(CARL, function()
			local p = NS.ProfileStore:Get(A)
			falsy(p.flagged, "check C" .. tostring(p.why))
			eq(p.vr, 100)
			truthy(p.v > first.v)
			ne(p.h, first.h)
			eq(p.head.dh, first.head.dh)
			deepEq(p.head.pts, first.head.pts)
		end)
	end)

	it("passes them after a compaction, and the ratio is the same", function()
		local before
		local p = seen(function()
			for i = 1, 60 do
				old(NOW - 20 * DAY + i * 600, "enc:" .. i % 7)
				for _, who in ipairs(i % 2 == 0 and { B } or { B, C }) do Att():Heard(who, NOW - 20 * DAY + i * 600, { "enc:" .. i % 7 }) end
			end
			before = vr()
			eq(L():Compact(NOW + 11 * DAY), 60)
			char().createdAt = NOW - 25 * DAY
		end)
		truthy(before.DEL > 20 and before.DEL < 100)
		eq(p.head.vrc.DEL, before.DEL)
		isNil(p.sections.W, "the events are not there any more")
		truthy(p.sections.S[1].pv > 0 and p.sections.S[1].pv < p.sections.S[1].pp)
	end)

	it("does not tell the witnesses with the detail off, and says at once when it goes off", function()
		meet()
		party()
		boss()
		Att():Heard(B, NOW, { "enc:1" })
		NS.Config:Set("account.settings.net.detail", false)
		run(50)
		as(CARL, function()
			truthy(NS.Sync:Want(A, 2) ~= nil)
			run(8)
			local p = NS.ProfileStore:Get(A)
			isNil(p.sections)
			eq(p.vr, 100, "the ratio is in the head")
		end)
		for _, e in ipairs(Mock.chat.attempts) do falsy(e.message:find("Bob", 1, true)) end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Questions to witnesses
---------------------------------------------------------------------------------------------------------------------
describe("the questions to witnesses", function()
	before_boot(config())
	-- Somebody asks us whether we confirmed `who`.
	local function asks(from, who, t, k, seq)
		truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("ATQ", seq or 1, { who = who, t = t, k = k })), "WHISPER", from))
		Mock.Advance(2, 0.5)
	end
	local function answers()
		local out = {}
		for i, e in ipairs(sent("ATA")) do out[i] = e.data.a end
		return out
	end

	it("are answered yes only for who told the same event (T7)", function()
		party()
		asks(CARL, B, now(), "enc:1")
		boss()
		tells(BOB, now(), "enc:1")
		Mock.Advance(4)
		local t = now()
		asks(CARL, B, t, "enc:1", 7)
		asks(CARL, A, t, "enc:1")
		asks(CARL, B, t, "enc:2")
		asks(CARL, B, t - 300, "enc:1")
		deepEq(answers(), { 0, 1, 0, 0, 0 })
		eq(sent("ATA")[2].target, CARL)
		eq(sent("ATA")[2].seq, 7)
	end)

	it("get no answer with the detail off", function()
		party()
		boss()
		tells(BOB, now(), "enc:1")
		Mock.Advance(4)
		NS.Config:Set("account.settings.net.detail", false)
		asks(CARL, B, now(), "enc:1")
		deepEq(answers(), {})
		eq(NS.Sync.Stats().ignored.DETAIL, 1)
	end)

	it("get 6 answers a minute for one player, 30 in all", function()
		for i = 1, 10 do for n = 1, 8 do
			Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("ATQ", n, { who = B, t = now(), k = "enc:1" })), "WHISPER", sender(i))
		end end
		Mock.Advance(40, 1)
		truthy(#answers() <= 30, #answers())
		eq(NS.Sync.Stats().confirmed, 30)
		Mock.Advance(30, 1)
		asks(sender(30), B, now(), "enc:1")
		eq(NS.Sync.Stats().confirmed, 31)
	end)

	it("go out when a profile is opened: the witness in person says yes", function()
		meet()
		everybody(party)
		everybody(function() boss("enc:1") end)
		run(50)
		as(CARL, function()
			local changed = 0
			truthy(NS.Sync:Want(A, 2))
			run(10)
			eq(#NS.ProfileStore:Get(A).sections.W >= 1, true)
			NS.Bus:On("PROFILE_CHANGED", function(key) if key == A then changed = changed + 1 end end)
			run(30)
			-- Bob was asked; of himself Carl looks in his own log
			local v = Att():Verified(A)
			eq(v.yes, #NS.ProfileStore:Get(A).sections.W)
			for _, e in ipairs(sent("ATQ")) do
				eq(e.target, BOB)
				eq(e.data.who, A)
			end
			falsy(NS.ProfileStore:Get(A).flagged)
		end)
	end)

	-- The profile of Bob, opened here, with these rows.
	local function open(rows)
		NS.ProfileStore.Get = function(_, key) return key == B and { key = B, sections = { W = rows } } or nil end
		Att():Verify(B)
	end
	local function hear(from)
		local hel = { v = math.floor((now() - 1767225600) / 60), rv = 1, gp = 0, peak = { GP = 1 }, fc = 0, vr = 0, h = 9, fl = 0,
			av = { 0, 4, 0 } }
		for _, cat in ipairs(CATS) do hel.peak[cat] = 1 end
		Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("HEL", 0, hel)), "GUILD", from)
	end

	it("are three for a profile, one every 10 seconds, only to who was heard, never to the owner", function()
		local rows = { { k = "enc:1", t = NOW, w = B }, { k = "enc:2", t = NOW, w = "Nobody-Stormrage-Forever" } }
		for i = 1, 5 do
			hear(sender(i))
			rows[#rows + 1] = { k = "enc:" .. i, t = NOW, w = sender(i) .. "-Forever" }
			rows[#rows + 1] = { k = "enc:9", t = NOW, w = sender(i) .. "-Forever" }
		end
		open(rows)
		Mock.Advance(60, 1)
		local list = sent("ATQ")
		eq(#list, 3)
		local who = {}
		for i, e in ipairs(list) do
			falsy(who[e.target], "another witness each time")
			who[e.target] = true
			if i > 1 then between(e.time - list[i - 1].time, 8, 12) end   -- the queue adds a second or two
		end
		isNil(who[BOB])
		-- a no and a silence are the same: nothing
		Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("ATA", list[1].seq, { a = 0 })), "WHISPER", list[1].target)
		Mock.Advance(200, 1)
		deepEq(Att():Verified(B), { asked = 3, yes = 0 })
	end)

	it("keep the yes, which is not asked again, and forget old profiles", function()
		hear(CARL)
		local rows = { { k = "enc:1", t = NOW, w = C } }
		open(rows)
		Mock.Advance(2)
		local q = sent("ATQ")[1]
		-- an answer of somebody else counts for nothing
		Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("ATA", q.seq, { a = 1 })), "WHISPER", sender(1))
		eq(Att():Verified(B).yes, 0)
		Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("ATA", q.seq, { a = 1 })), "WHISPER", CARL)
		deepEq(Att():Verified(B), { asked = 1, yes = 1 })
		open(rows)
		Mock.Advance(30, 1)
		eq(#sent("ATQ"), 1)
		NS.ProfileStore.Get = function(_, key) return { key = key, sections = { W = rows } } end
		for i = 1, 60 do Att():Verify(sender(i) .. "-Forever") end
		isNil(Att():Verified(B))
		eq(Att().Stats().questions <= 30, true)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the profile page with the network on", function()
	before_boot(config({ ui = true }))

	it("shows the verified share, and the new one when a witness comes", function()
		party()
		boss()
		Mock.Slash("/prestige")
		Mock.Advance(2)
		local function text()
			local out = {}
			for _, holder in pairs(NS.ProfileView.pages) do
				local me = holder.me or holder.profile and holder.profile.me
				if me then out[#out + 1] = me.vr:GetText() end
			end
			return table.concat(out, "\n")
		end
		contains(text(), "Verified share (vr): 0%")
		tells(BOB, now(), "enc:1")
		Mock.Advance(2)
		contains(text(), "Verified share (vr): 100%")
	end)
end)
