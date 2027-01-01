-- Players who meet, with the switches "network" and "badges" on in the play only: beacons in the guild, in a group and in the
-- realm channel, questions and answers, witnesses of a kill, a promotion, a fight that holds the messages back, lost pieces, a
-- logout and a login, a trial account, messages that no addon would send, badges beside the names.
local JUNK = { "", "x", "1HEL", "1HEL\t0\tgarbage", "1PRQ\t5\t{}", "9HEL\t0\t1", "1ATT\t0\t1\t2\t3", "1PRF\t7\tnothing of this", ("z"):rep(255),
	"\1" .. ("a"):rep(200), "\3the end of nothing", "1ATQ\t1\tSima-Ashgrove\t1\tenc:1" }

local function look(c, text, who)
	local out = c.Mock.chatFilters.Show("CHAT_MSG_GUILD", text, who, "Common", "", who, "", 0, 0, "", 7, 42, "Player-1-00000001", 0,
		false, false, false, false, nil)
	play.note("see", c.who .. "reads " .. (out and tostring(out[1]) or "nothing"))
end

local function history(c)
	local i, ns = c.index, c.ns
	for n = 1, 2 + i do play.record(ns, "PAT_AREA", ("area:%d"):format(100 * i + n), {}) end
	for n = 1, 1 + i do play.record(ns, "ADV_QUEST", ("q:%d"):format(100 * i + n), { l = 30 }) end
	play.record(ns, "DEL_BOSS", "enc:" .. 1000 + i % 3, { l = 60 })
end

play.meeting("a guild, a group and strangers", { clients = 6, seed = 5, loss = 0.05,
	features = { badges = true, ui = true, celebrations = true, delver = true },
	guild = function(i) return i <= 3 and "Dawn" or nil end,
	trial = function(i) return i == 6 end,
	setup = function(M) M.player.level = 60 end,
}, function(sim)
	local a, b, c, d = sim:client(1), sim:client(2), sim:client(3), sim:client(4)
	play.step("everybody has a history")
	for _, one in ipairs(sim.clients) do history(one) end
	sim:advance(150)

	play.step("a group: questions and answers")
	local group = sim:group({ 1, 2, 4, 6 })
	sim:advance(120)

	play.step("a boss together: the witnesses")
	for _, one in ipairs({ a, b, d }) do
		one.Mock.EnterInstance({ instanceID = play.DUNGEON, difficultyID = 1, maxPlayers = 5, type = "party" })
		one.Mock.StartEncounter(90011)
	end
	sim:advance(60)
	for _, one in ipairs({ a, b, d }) do one.Mock.EndEncounter(true) end
	sim:advance(60)
	for _, one in ipairs({ a, b, d }) do one.Mock.EnterInstance(nil) end
	sim:advance(60)

	play.step("a promotion while the chat is locked for the second")
	b:lockdown(true)
	play.record(a.ns, "DEL_PROGRESS", "raid:1", { g = 40 })
	play.record(b.ns, "DEL_PROGRESS", "raid:1", { g = 40 })
	sim:advance(90)
	b:lockdown(false)
	sim:advance(90)

	play.step("profiles opened")
	play.ask(c, a.key)
	play.ask(d, c.key)
	play.ask(a, sim:client(5).key)
	sim:advance(90)

	play.step("one logs out, and comes back")
	b:logout()
	play.disk(b)
	play.record(a.ns, "DEL_PROGRESS", "raid:2", { g = 40 })
	sim:advance(60)
	play.ask(c, b.key)
	sim:advance(60)
	b:login()
	sim:advance(120)

	play.step("messages no addon would send")
	for _, text in ipairs(JUNK) do
		a.Mock.chat.Receive("AZPRES", text, "WHISPER", "Stranger-Ashgrove")
		a.Mock.chat.Receive("AZPRES", text, "GUILD", b.sender)
	end
	play.step("real messages sent again, whole and with a piece missing")
	for i = math.max(#play.wire - 11, 1), #play.wire do
		local text = play.wire[i]
		a.Mock.chat.Receive("AZPRES", text, "WHISPER", "Stranger-Ashgrove")
		a.Mock.chat.Receive("AZPRES", text:sub(1, -4), "WHISPER", d.sender)
	end
	sim:advance(30)

	play.step("the badge beside a name in the chat")
	look(a, "hello", b.sender)
	look(a, "hello", "Nobody-Ashgrove")
	look(c, "hello", a.sender)
	play.set(a.ns, "badge.show.chat", false)
	look(a, "hello", b.sender)

	play.step("the group ends, hours pass")
	sim:ungroup(group)
	sim:advance(600)
	for _, one in ipairs(sim.clients) do play.state(one) end
	for _, one in ipairs(sim.clients) do
		one:logout()
		play.disk(one)
	end
end)

play.meeting("two strangers and the realm channel, pieces lost", { clients = 2, seed = 9, loss = 0.25,
	features = { badges = true },
	guild = function() return nil end,
}, function(sim)
	local a, b = sim:client(1), sim:client(2)
	history(a)
	history(b)
	sim:advance(200)
	play.ask(a, b.key)
	play.ask(b, a.key)
	sim:advance(200)
	a:logout()
	b:logout()
	play.disk(a)
	play.disk(b)
end)
