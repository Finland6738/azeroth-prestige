-- A character deleted and made again with the same name (issue 70): the game gives it the old one's saved file. What the old one
-- leaves, with a run open and a boost that lasts, then the new one's first hour; the character that only moved to another realm,
-- the one the game says nothing of, and those in doubt.
local KEY = "Testchar-TestRealm"

local function setup(M)
	M.player.level = 30
	M.professions[1] = { skillLine = 9171, rank = 1, max = 300 }
	M.reputation.Set({ { factionID = 69, standing = 2900, reaction = 4 } })
end

-- What the old one does: something of every tracker, and it leaves in the middle of a run, with a boost that lasts.
local function life()
	Mock.Advance(40)
	play.quest(812)
	play.quest(813, { l = 32 })
	play.discover(90362, 9411)
	Mock.taxi.nodes[9414] = { { nodeID = 23, state = 1 } }
	Mock.OpenTaxi(9414)
	Mock.Advance(6)
	Mock.SkillUp(1, 75)
	Mock.reputation.Gain(69, 300, 5)
	Mock.Advance(5)
	play.set(NS, "char.settings.featuredCategory", "DEL")
	play.set(NS, "theme", "aurora")
	play.enter(play.DUNGEON)
	play.pull(90011, true)
	play.party(60)
	Mock.Advance(2)
end

-- Another character takes the name, and the client says of it what a new one has.
local function again(guid, level, more)
	play.relog(7200, function()
		if Mock.played then Mock.played.total = 0 end
		Mock.EnterInstance(nil)   -- the client of the old one still hears this: the new one comes after
		Mock.group.Leave()
		Mock.player.guid, Mock.player.level = guid, level
		for id in pairs(Mock.completed) do Mock.completed[id] = nil end
		for id in pairs(Mock.map.explored) do Mock.map.explored[id] = nil end
		Mock.taxi.nodes[9414] = nil
		Mock.professions[1] = nil
		Mock.reputation.Set({ { factionID = 69, standing = 100, reaction = 4 } })
		if more then more() end
	end)
end

local function firstHour()
	play.saved()
	Mock.Advance(40)
	play.quest(812, { l = 2 })
	play.discover(90362, 9411)
	Mock.taxi.nodes[9414] = { { nodeID = 23, state = 1 } }
	Mock.OpenTaxi(9414)
	Mock.Advance(6)
	Mock.reputation.Gain(69, 3000, 5)
	Mock.Advance(5)
	play.enter(play.DUNGEON)
	play.pull(90011, true)
	play.leave()
	play.commands({ "/azp stats", "/azp debug" })
	play.reload()
	Mock.Advance(20)
end

play.scene("a new character with the same name", setup, function()
	life()
	again("Player-1-0000B001", 1)
	firstHour()
	play.step("and it is made again too")
	Mock.player.level = 12
	play.quest(820, { l = 12 })
	again("Player-1-0000B002", 1)
	Mock.Advance(40)
	play.quest(812, { l = 2 })
	play.finish()
end)

play.scene("on WoW Forever, with a GUID that comes late", function(M)
	setup(M)
	M.player.realm, M.player.surname = "", "Ashgrove"
end, function()
	life()
	again("Player-1-0000B001", 1)
	Mock.Advance(40)
	Mock.player.level = 12
	play.quest(820, { l = 12 })
	again(nil, 1, function()
		Mock.world.beforeWorld = function()
			play.saved()
			Mock.player.guid = "Player-1-0000B002"
		end
	end)
	firstHour()
	play.finish()
end)

play.scene("a new character at the same level, told by the time played", setup, function()
	life()
	again("Player-1-0000B001", 30)
	Mock.Advance(0.5)
	play.quest(812, { l = 2 })   -- before the game has answered: nobody gets it
	firstHour()
	play.finish()
end)

play.scene("the same character in another realm, on a Hardcore one", setup, function()
	life()
	play.relog(7200, function() Mock.player.guid, Mock.player.realmType = "Player-2-0000C001", "hardcore" end)
	play.saved()
	Mock.Advance(40)
	play.quest(814)
	play.commands({ "/azp stats", "/azp debug" })
	play.reload()
	Mock.Advance(20)
	play.finish()
end)

-- The client says the GUID of the new one a minute after the login: its table takes the place of the old one while the network
-- reads the ledger a piece at a time, and after the page has read how much of it is verified.
play.scene("a GUID that comes while the ledger is read", function(M)
	setup(M)
	M.features = { network = true, ui = false, celebrations = false }
	M.player.guild = "Dawn"
end, function()
	for round, what in ipairs({ "Digest", "Summary" }) do
		play.step("the old one, with a long ledger: " .. what)
		local now = GetServerTime()
		for i = 1, 250 do play.record(NS, "PAT_AREA", ("area:%d"):format(1000 * round + i), {}, { t = now - 300 + i }) end
		again(nil, 1)
		Mock.Advance(30)
		play.ratio(NS)
		Mock.Advance(2)
		play.record(NS, "PAT_AREA", "area:" .. 900 + round, {})   -- there is something to read again
		play.pieces(NS, what, function()
			Mock.player.guid = "Player-1-0000B00" .. round
			Mock.Advance(61)
		end)
		play.state()
		play.commands({ "/azp debug" })   -- before the page asks again
		play.ratio(NS)
		Mock.Advance(2)
		Mock.player.level = 30
		Mock.Fire("PLAYER_LEVEL_UP", 30)
	end
	play.finish()
end)

play.scene("no answer from the game", setup, function()
	life()
	play.relog(600, function() Mock.player.guid, Mock.played.answers = "Player-2-0000C001", false end)
	Mock.Advance(50)
	play.quest(815)
	play.commands({ "/azp debug" })
	play.finish()
end)

play.scene("only in doubt", setup, function()
	life()
	for _, case in ipairs({ { "another GUID, the same level", "Player-2-0000C001", 30 }, { "the same GUID, a lower level", "Player-2-0000C001", 1 },
		{ "no GUID", nil, 1 }, { "another GUID, a higher level", "Player-2-0000C002", 31 } }) do
		play.step(case[1])
		play.relog(600, function() Mock.player.guid, Mock.player.level = case[2], case[3] end)
		Mock.Advance(20)
		play.commands({ "/azp debug" })
	end
	play.finish()
end)

play.scene("only read: the data of a newer version", function(M)
	M.player.level = 1
	M.SetSavedVariables({ AzerothPrestigeCharDB = { schema = 99, charKey = KEY, guid = "Player-1-0000B001", createdAt = 1764000000,
		rv = 1, ledger = { { id = "0000000000000001", t = 1767000000, r = "PAT_FLIGHT", k = "node:23", c = { pl = 40 }, pp = 60,
			rv = 1, tl = 1 } } } })
end, function()
	play.saved()
	Mock.Advance(40)
	play.quest(812)
	play.finish()
end)
