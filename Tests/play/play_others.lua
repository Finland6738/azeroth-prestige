-- The other players as one client meets them: one who never answers and is asked again, one heard again after half an hour and
-- after hours, profiles that cannot be true, questions and witnesses in such a number that the limits are reached.
local NOW, DAY = 1798761600, 86400   -- where the clock of the simulator starts
local OFF = { delver = false }

local function store(c, label)
	local lines = c.E.AzerothPrestigeDB.profiles or {}
	local keys = {}
	for key in pairs(lines) do keys[#keys + 1] = key end
	table.sort(keys)
	for _, key in ipairs(keys) do play.note("save", ("%s %s %s"):format(label, key, lines[key]), c) end
end

play.meeting("one who never answers", { clients = 2, seed = 3, lean = true, features = OFF }, function(sim)
	local a, silent = sim:client(1), sim:client(2)
	play.record(silent.ns, "PAT_AREA", "area:1", {})
	sim:advance(60)
	play.step("the head, then the whole, and the other is gone")
	silent.online = false   -- like a computer that is turned off: no logout, no answer
	play.ask(a, silent.key, 1)
	sim:advance(34)
	for _, wait in ipairs({ 1, 440, 60, 60, 20, 12, 10 }) do
		sim:advance(wait)
		play.ask(a, silent.key, 2)
	end
	sim:advance(125)
	play.ask(a, silent.key, 2)
	play.step("heard too long ago")
	for _ = 1, 8 do
		sim:advance(60)
		play.ask(a, silent.key, 2)
	end
	play.step("back again")
	silent.online = true
	for _ = 1, 10 do
		sim:advance(60)
		play.ask(a, silent.key, 2)
	end
	store(a, "after")
end)

play.meeting("one of the group who never answers", { clients = 2, seed = 4, features = OFF, guild = function() end }, function(sim)
	local a, silent = sim:client(1), sim:client(2)
	sim:advance(50)
	sim:group({ 1, 2 })
	for _ = 1, 40 do
		sim:advance(1)
		if play.asking(a, silent.key) then silent.online = false end
	end
	sim:advance(200)
	silent.online = true
	sim:advance(100)
end)

play.meeting("heard for hours", { clients = 2, seed = 6, step = 5, lean = true, features = OFF }, function(sim)
	local a = sim:client(1)
	play.record(a.ns, "PAT_AREA", "area:1", {})
	for hour = 1, 9 do
		sim:advance(20 * 60)
		store(a, hour * 20 .. " minutes")
	end
	play.step("less traffic")
	play.set(a.ns, "net.traffic", "low")
	play.ask(a, sim:client(2).key, 1)
	sim:advance(3600)
	store(a, "low")
end)

-- A profile with these points, `days` after its start.
local pts = { DEL = 5000, ADV = 3000, PAT = 2000 }
local function with(more)
	local out = {}
	for cat, n in pairs(pts) do out[cat] = n end
	for cat, n in pairs(more) do out[cat] = n end
	return out
end

play.meeting("profiles that cannot be true", { clients = 1, seed = 8, features = OFF }, function(sim)
	local c, n = sim:client(1), 0
	sim:advance(30)
	local function one(label, points, fields, at)
		n = n + 1
		local key = ("Other%s-Ashgrove-Forever"):format(string.char(97 + math.floor(n / 26), 97 + n % 26))
		play.store(c, label, "Head", key, play.profile(c, key, points, fields, at), at)
		return key
	end
	play.step("the sums and the ranks")
	one("honest", pts)
	one("another sum", pts, { gp = 12345 })
	for _, old in ipairs({ NOW - 20 * DAY, 1796083199, 1796083200 }) do
		for up = 0, 2 do one("a rank too high", pts, { cr = old, up = up }) end
		for up = 12, 14 do one("a Global too high", pts, { cr = old, global = up }) end
	end
	play.step("too much for its days")
	for _, cat in ipairs({ "DEL", "PAT", "ADV", "ART" }) do
		local import = ({ PAT = 80000, ADV = 200000, ART = 100000 })[cat] or 0
		for _, over in ipairs({ 0, 1 }) do
			one(cat .. " of a day", { [cat] = import + 20000 + over }, { cr = NOW })
			one(cat .. " of two days", { [cat] = import + 40000 + over }, { cr = NOW - DAY })
		end
	end
	play.step("uncovered")
	one("uncovered", pts, { fl = 4 })

	play.step("changes of one profile")
	local function change(label, points, fields, later, wait)
		local key = one(label, pts, { dn = 3, dh = ("a"):rep(16) })
		play.store(c, label .. ", then", "Head", key, play.profile(c, key, points, fields, NOW + later), NOW + later)
		for _, after in ipairs(wait or {}) do
			play.store(c, label .. ", seen again", "Head", key, play.profile(c, key, with({ DEL = 9000 }), nil, NOW + after), NOW + after)
		end
	end
	change("the same digest", with({ DEL = 5001 }), { dn = 3, dh = ("a"):rep(16) }, 600, { 7 * DAY + 599, 7 * DAY + 601 })
	change("lower by a day", with({ PAT = 0, DEL = 0 }), nil, 600)
	for _, over in ipairs({ 0, 1 }) do
		change("more than a day", with({ DEL = 25000 + over }), nil, 600)
		change("more than two days", with({ DEL = 45000 + over }), nil, DAY)
	end
	change("a lower rank", pts, { up = -1 }, 600)
	change("another start", with({ DEL = 60000 }), { cr = NOW - 30 * DAY }, 600)
	change("older", pts, nil, -600)
	change("too far ahead", pts, nil, 1440 * 60 + 60)
	local late = one("a big loss", with({ DEL = 30000 }), { cr = NOW - 30 * DAY })
	for _, left in ipairs({ 10000, 9999 }) do
		play.store(c, "a big loss, then", "Head", late, play.profile(c, late, with({ DEL = left }), { cr = NOW - 30 * DAY }, NOW + 60), NOW + 60)
	end

	play.step("sections that do not fit")
	local function detail(label, points, sections, fields)
		local key = one(label, points, fields)
		local p = play.profile(c, key, points, fields)
		p.sections = sections
		play.store(c, label, "Head", key, p)
		play.store(c, label, "Detail", key, p)
	end
	for _, gap in ipairs({ 500, 501 }) do
		detail("missing " .. gap, { DEL = 9000 }, { S = { { r = "DEL_BOSS", n = 90, pp = 9000 - gap, pv = 0 } } })
	end
	for _, gap in ipairs({ 800, 801 }) do
		detail("missing " .. gap, { DEL = 80000 }, { S = { { r = "DEL_BOSS", n = 900, pp = 80000 - gap, pv = 0 } } })
	end
	detail("more verified than earned", { DEL = 9000 }, { S = { { r = "DEL_BOSS", n = 90, pp = 9000, pv = 9001 } } })
	for _, pair in ipairs({ { "PAT_FLIGHT", 300 }, { "PAT_AREA", 3000 }, { "PAT_ZONE_FULL", 150 }, { "PAT_CONTINENT", 10 },
		{ "ART_RECIPE", 6000 }, { "DEL_FIRST_KILL", 1000 }, { "ADV_QUEST", 12000 + 200 * 21 } }) do
		local rule, most = pair[1], pair[2]
		for _, over in ipairs({ 0, 1 }) do
			detail(("%s %d times"):format(rule, most + over), { [rule:sub(1, 3)] = 900 }, { S = { { r = rule, n = most + over, pp = 900, pv = 0 } } })
		end
	end
	for _, pair in ipairs({ { 50, 59 }, { 50, 60 }, { 51, 61 }, { 0, 60 }, { 20, 4095 }, { 20, 0 } }) do
		detail(("a boost %d %d"):format(pair[1], pair[2]), { DEL = 900 }, { S = { { r = "DEL_BOSS", n = 9, pp = 900, pv = 0 } },
			E = { { s = 1, dy = 20800, pp = 50, pl = pair[1], gmx = pair[2], tl = 1 } } })
	end

	play.step("a beacon, older, the same and newer")
	local key = one("with a beacon", pts)
	for _, later in ipairs({ 0, 1800, 3599, 3600, 9000, 60, 9600 }) do
		local p = play.profile(c, key, pts, nil, later == 60 and NOW - 60 or later == 9600 and NOW + 9600 or NOW)
		play.store(c, "beacon " .. later, "Beacon", key, play.beacon(c, p), NOW + later)
	end
	play.step("told by others")
	local relays = { "Onea-Ashgrove-Forever", "Twob-Ashgrove-Forever" }
	for i, told in ipairs({ { pts, 0 }, { pts, 0 }, { with({ DEL = 6000 }), 60 }, { with({ DEL = 5500 }), 120 }, { with({ DEL = 7000 }), 60 } }) do
		play.store(c, "a relay " .. i, "Relay", "Far-Ashgrove-Forever",
			play.profile(c, "Far-Ashgrove-Forever", told[1], { dn = 3, dh = ("b"):rep(16) }, NOW + told[2]), NOW + 600, relays[i % 2 + 1])
	end
	play.store(c, "a relay of a known one", "Relay", key, play.profile(c, key, pts, nil, NOW + 9900), NOW + 9900, relays[1])
	store(c, "all")
end)

-- Players who are only messages: with a beacon they can be asked, and they never answer.
local function name(i) return ("Ask%s-Ashgrove"):format(string.char(97 + math.floor(i / 26), 97 + i % 26)) end
local function says(c, i, channel, fields, at)
	play.hear(c, "HEL", play.beacon(c, play.profile(c, name(i) .. "-Forever", pts, fields, at or NOW + math.floor(c.sim.time))), channel,
		name(i), 0)
end

play.meeting("asked again while the first question is out", { clients = 1, seed = 18, lean = true, features = OFF }, function(sim)
	local c = sim:client(1)
	sim:advance(60)
	local function asked(i)
		play.ask(c, name(i) .. "-Forever", 1)
		sim:advance(2)
		play.ask(c, name(i) .. "-Forever", 2)
	end
	play.step("the head, then the whole before the answer, which never comes")
	says(c, 1, "GUILD")
	asked(1)
	sim:advance(40)
	play.note("see", "still asking: " .. tostring(play.asking(c, name(1) .. "-Forever")), c)
	play.ask(c, name(1) .. "-Forever", 2)
	sim:advance(600)
	says(c, 1, "GUILD")
	play.ask(c, name(1) .. "-Forever", 2)
	sim:advance(130)
	play.step("the client refuses to write to them")
	says(c, 2, "GUILD")
	c:lockdown(true)   -- it waits, and the other one behind it
	asked(2)
	c.Mock.chat.QueueResults(12)
	c:lockdown(false)
	sim:advance(40)
	play.step("our own lockdown kept it")
	says(c, 3, "GUILD")
	c:lockdown(true)
	asked(3)
	sim:advance(130)
	c:lockdown(false)
	sim:advance(130)
	play.step("one of the group, opened while the first question is out")
	c.Mock.group.Set({ raid = true, members = { { name = name(4):match("^%a+"), level = 60 } } })
	says(c, 4, "RAID")
	sim:advance(4)
	play.ask(c, name(4) .. "-Forever", 2)
	sim:advance(200)
end)

play.meeting("whom we ask, and when", { clients = 1, seed = 12, lean = true, features = OFF }, function(sim)
	local c = sim:client(1)
	sim:advance(50)
	play.step("those of a page, then one that is opened")
	for i = 1, 20 do says(c, i, "GUILD", { fl = i == 5 and 0 or 2 }) end
	sim:advance(1)
	for i = 1, 4 do play.ask(c, name(i) .. "-Forever", 1) end
	play.ask(c, name(5) .. "-Forever", 2)   -- who shares no more than the head
	play.ask(c, name(2) .. "-Forever", 2)
	sim:advance(50)
	play.step("more questions than can be open")
	for i = 6, 20 do play.ask(c, name(i) .. "-Forever", 2) end
	play.ask(c, name(3) .. "-Forever", 2)
	sim:advance(200)
	play.step("who cannot be asked")
	play.ask(c, "nobody", 2)
	play.ask(c, c.key, 2)
	play.ask(c, "Unheard-Ashgrove-Forever", 2)
	play.ask(c, name(4) .. "-Forever", 3)
	play.step("a group: each once, and again after a while")
	c.partners = { members = { 1 } }
	local function group(n)
		local members = {}
		for i = 1, n do members[i] = { name = name(30 + i):match("^%a+"), level = 60 } end
		c.Mock.group.Set({ members = members })
	end
	group(4)
	for i = 31, 34 do says(c, i, "PARTY") end
	sim:advance(20)
	says(c, 31, "PARTY", { fc = 3 })
	sim:advance(110)
	play.step("the group ends while the questions wait")
	c.Mock.group.Leave()
	sim:advance(2)
	group(4)
	for i = 31, 34 do says(c, i, "PARTY", { dh = ("d"):rep(16) }) end
	sim:advance(1)
	c.Mock.group.Leave()
	sim:advance(150)
	play.step("less traffic while they wait")
	for i = 21, 26 do says(c, i, "GUILD") end
	sim:advance(1)
	for i = 21, 25 do play.ask(c, name(i) .. "-Forever", 1) end
	play.ask(c, name(26) .. "-Forever", 2)
	play.set(c.ns, "net.traffic", "low")
	sim:advance(60)
end)

play.meeting("what we say", { clients = 1, seed = 13, lean = true, features = OFF, setup = function(M)
	M.player.level = 60
	M.SetSavedVariables({ AzerothPrestigeDB = { schema = 2, settings = {}, myChars = {
		["Zed-Ashgrove-Forever"] = { guid = "Player-1-1", firstSeen = 1, lastSeen = 1, publicAlt = true },
		["Abe-Ashgrove-Forever"] = { guid = "Player-1-2", firstSeen = 1, lastSeen = 1, publicAlt = true },
		["Moe-Ashgrove-Forever"] = { guid = "Player-1-3", firstSeen = 1, lastSeen = 1, publicAlt = false },
		["Old-Ashgrove-Forever"] = { guid = "Player-1-4", firstSeen = 1, lastSeen = 1, publicAlt = true, renamedTo = "Abe-Ashgrove-Forever" },
		["Sima-Ashgrove-Forever"] = { guid = "Player-1-0000A001", firstSeen = 1, lastSeen = 1, publicAlt = true } } },
		AzerothPrestigeCharDB = { schema = 2, charKey = "Sima-Ashgrove-Forever", guid = "Player-1-0000A001", createdAt = NOW - 50 * DAY, rv = 1,
			profileVersion = 64 ^ 4 - 1, points = { STE = 500 } } })
end }, function(sim)
	local c = sim:client(1)
	for week = 1, 9 do
		for n = 1, week % 4 + 1 do
			play.record(c.ns, "DIP_RP_EVENT", ("rp:%d:%d"):format(week, n), { dy = 20000 + week * 7 }, { t = NOW - week * 3600 - n * 60 })
		end
	end
	for _, rule in ipairs({ "VAN_BG_FIRST", "MER_STREAK", "STE_GUILD_ROLE", "STE_RECRUIT" }) do play.record(c.ns, rule, "x:1", {}) end
	local asked = 0
	local function question(level, label)
		asked = asked + 1
		play.step(label)
		play.hear(c, "PRQ", { want = level }, "WHISPER", name(40 + asked), asked)
		sim:advance(8)
	end
	sim:advance(60)
	question(1, "the head")
	question(2, "the whole")
	play.step("the same player again, at the edge of the wait")
	for _, one in ipairs({ { 2, 0 }, { 2, 119 }, { 2, 1 }, { 1, 0 }, { 1, 29 }, { 1, 1 } }) do
		sim:advance(one[2])
		play.hear(c, "PRQ", { want = one[1] }, "WHISPER", name(1), 77)
	end
	sim:advance(61)
	play.step("points that the events do not explain")
	local char = c.E.AzerothPrestigeCharDB
	for _, over in ipairs({ 500, 501 }) do
		char.points.ART = over
		play.record(c.ns, "VAN_KB", "kb:" .. over, { n = 1 })
		sim:advance(61)
		question(2, "over by " .. over)
	end
	play.step("the settings")
	play.set(c.ns, "char.settings.featuredCategory", "STE")
	sim:advance(70)
	play.set(c.ns, "char.settings.featuredCategory", "VAN")
	play.set(c.ns, "char.settings.featuredCategory", "STE")   -- nothing has changed in the end
	sim:advance(70)
	play.set(c.ns, "net.detail", false)
	question(2, "the whole, not shared")
	play.hear(c, "ATQ", { who = name(1) .. "-Forever", t = NOW, k = "enc:1" }, "WHISPER", name(1), 9)
	play.set(c.ns, "net.detail", true)
	question(2, "the whole, shared again")
	play.set(c.ns, "net.channel", false)
	sim:advance(1000)
	play.set(c.ns, "net.channel", true)
	sim:advance(30)
	play.set(c.ns, "net.channel", false)
	play.set(c.ns, "net.channel", true)
	sim:advance(80)
	play.state(c)
end)

-- Who is in a group at the login is told of us like the guild; who was not asked is asked at their next beacon.
play.meeting("a group since the login", { clients = 1, seed = 16, step = 5, lean = true, features = OFF, setup = function(M)
	M.group.members = { { name = name(1):match("^%a+"), level = 60 }, { name = name(2):match("^%a+"), level = 60 } }
end }, function(sim)
	local c = sim:client(1)
	sim:advance(60)
	play.step("a lockdown longer than the time in which they are heard")
	says(c, 1, "PARTY")
	says(c, 2, "PARTY")
	c:lockdown(true)
	sim:advance(1500)
	c:lockdown(false)
	sim:advance(150)
	says(c, 1, "PARTY", { fc = 3 })
	says(c, 2, "PARTY", { fc = 3 })
	sim:advance(150)
	play.step("the group gives way to a raid, and a member is opened while they wait for the second question")
	c.Mock.group.Set({ raid = true, members = { { name = name(3):match("^%a+"), level = 60 }, { name = name(4):match("^%a+"), level = 60 } } })
	says(c, 3, "RAID")
	sim:advance(35)
	play.ask(c, name(3) .. "-Forever", 2)
	sim:advance(150)
end)

play.meeting("a fight that lasts an hour", { clients = 1, seed = 14, step = 5, lean = true, features = OFF }, function(sim)
	local c = sim:client(1)
	sim:advance(20)
	c:lockdown(true)
	sim:advance(3600)
	c:lockdown(false)
	sim:advance(900)
end)

play.meeting("data of a newer version", { clients = 1, seed = 15, step = 5, lean = true, features = OFF, setup = function(M)
	M.SetSavedVariables({ AzerothPrestigeCharDB = { schema = 99, points = { DEL = 800 } } })
end }, function(sim)
	local c = sim:client(1)
	sim:advance(1200)
	says(c, 1, "GUILD")
	play.hear(c, "PRQ", { want = 2 }, "WHISPER", name(1), 9)
	sim:advance(60)
end)

play.meeting("when there is no room for all", { clients = 1, seed = 17, lean = true, features = OFF, guild = function() return "Dawn" end }, function(sim)
	local c = sim:client(1)
	sim:advance(20)
	play.small(c, 20, 30, 40, 2)
	c.Mock.social.guild = { name(7), name(19), "Else-Ashgrove" }
	c.Mock.social.friends, c.Mock.social.late = { name(8) }, 15
	local function put(what, i, points, at, fields, relay)
		local data = play.profile(c, name(i) .. "-Forever", points, fields, at)
		if what == "Beacon" then data = play.beacon(c, data) end
		play.store(c, "player " .. i, what, name(i) .. "-Forever", data, at, relay and name(relay) .. "-Forever")
	end
	local function days(n) return NOW - n * DAY end
	local function fill(from)
		for i = 0, 5 do put("Head", from + i, { DEL = 10 + i }, days(2) + i) end                        -- heard this week
		for i = 6, 11 do put("Head", from + i, { DEL = 10 + i }, days(60) + i) end
		for i = 12, 14 do put("Relay", from + i, { DEL = 900 + i }, days(40) + i, nil, from) end        -- told by another
		for i = 15, 17 do put("Head", from + i, { DEL = 900 + i }, days(30) + i, { gp = 5 }) end        -- cannot be true
		for i = 18, 23 do put("Beacon", from + i, { DEL = 10 }, days(20) + i) end                       -- a beacon alone
	end
	play.step("a few too many")
	fill(1)
	put("Head", 25, { STE = 9000 }, days(300))
	put("Head", 26, { STE = 8000 }, days(301))
	put("Head", 27, { STE = 7000 }, days(302))
	put("Head", 28, { DEL = 11 }, days(7) + 30)
	put("Beacon", 29, { DEL = 11 }, days(7.5))
	put("Head", 30, { DEL = 11 }, days(7) + 60)
	sim:advance(1)
	store(c, "before")
	put("Beacon", 31, { DEL = 10 }, NOW + 20)
	sim:advance(30)
	store(c, "after")
	play.step("again within the minute, then after it")
	for i = 40, 51 do put("Head", i, { DEL = i }, NOW + 60 + (i > 50 and 21 or 0)) end   -- a minute after the first: with the last
	sim:advance(2)
	store(c, "waits")
	sim:advance(60)
	put("Head", 52, { DEL = 52 }, NOW + 140)
	sim:advance(30)
	store(c, "after")
	play.step("a long fight: no room at all")
	c.Mock.SetCombat(true)
	for i = 60, 82 do put("Head", i, { DEL = i }, NOW + 200 + i) end
	sim:advance(2)
	store(c, "full")
	c.Mock.SetCombat(false)
	sim:advance(30)
	store(c, "after")
end)

play.meeting("many questions, many witnesses", { clients = 1, seed = 2, features = { delver = true }, setup = function(M)
	M.player.level = 60
end }, function(sim)
	local c = sim:client(1)
	play.record(c.ns, "PAT_AREA", "area:1", {})
	sim:advance(70)
	play.step("more questions than we answer")
	for i = 1, 60 do play.hear(c, "PRQ", { want = 1 + i % 2 }, "WHISPER", name(i), i) end
	for i, wait in ipairs({ 30, 29, 1, 1 }) do
		sim:advance(wait)
		play.hear(c, "PRQ", { want = 1 }, "WHISPER", name(70 + i), 100 + i)
	end
	sim:advance(60)

	play.step("kills, with who tells of them too early, in time and too late")
	local members = {}
	for i = 1, 4 do members[i] = { name = "Ask" .. string.char(97, 97 + i), level = 60 } end
	c.Mock.group.Set({ members = members })
	sim:advance(5)
	local function tells(i, t, key) play.hear(c, "ATT", { t = t, k = { key } }, "PARTY", name(i), 0) end
	for kill = 1, 14 do
		local key, t = "enc:" .. 90010 + kill, NOW + sim.time
		for i = 1, kill % 8 do tells(i, t, key) end
		sim:advance(kill == 3 and 290 or kill == 4 and 301 or 1)
		play.record(c.ns, "DEL_BOSS", key, { l = 60, g = 5 }, { t = t })
		if kill % 4 == 0 then
			for n = 1, 4 do play.record(c.ns, "DEL_FIRST_KILL", key .. ":" .. n, { l = 60, g = 5 }, { t = t }) end
		end
		sim:advance(3)
		tells(1 + kill % 3, t + 120, key)
		tells(5, t + 121, key)
		tells(6, t - 120, key)
		sim:advance(10)
	end
	play.step("one who tells too much")
	for n = 1, 7 do tells(2, NOW + sim.time, "enc:" .. 91000 + n) end
	for n = 1, 7 do play.record(c.ns, "DEL_BOSS", "enc:" .. 91000 + n, { l = 60, g = 5 }) end
	sim:advance(20)
	play.step("were you there?")
	local log = c.E.AzerothPrestigeCharDB.witnessLog or {}
	for i = 1, 35 do
		local entry = log[1 + i % math.max(#log, 1)]
		play.hear(c, "ATQ", { who = name(1 + i % 7) .. "-Forever", t = entry[1] + (i % 3) * 120, k = entry[2] }, "WHISPER", name(i), i)
	end
	for i, wait in ipairs({ 59, 1, 1 }) do
		sim:advance(wait)
		play.hear(c, "ATQ", { who = name(1) .. "-Forever", t = log[1][1], k = log[1][2] }, "WHISPER", name(1), 98 + i)
	end
	sim:advance(30)
	play.state(c)
	play.saved(c)

	play.step("the witnesses of a profile that is opened")
	local key = "Opened-Ashgrove-Forever"
	for i = 1, 6 do play.hear(c, "HEL", play.beacon(c, play.profile(c, name(i) .. "-Forever", pts)), "PARTY", name(i), 0) end
	local rows = {}
	for i = 1, 6 do rows[i] = { k = "enc:" .. 90010 + i, t = NOW - 60 * i, w = name(i) .. "-Forever" } end
	local p = play.profile(c, key, { DEL = 900 }, { dh = ("c"):rep(16) })
	p.sections = { S = { { r = "DEL_BOSS", n = 9, pp = 900, pv = 0 } }, W = rows }
	play.store(c, "opened", "Head", key, p)
	play.store(c, "opened", "Detail", key, p)
	play.verify(c, key)
	sim:advance(60)
	play.verify(c, key)
	sim:advance(60)
end)
