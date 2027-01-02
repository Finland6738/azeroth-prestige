-- A character made again with the name of a deleted one (issue 70, D-65, SPEC-04 §10.2.1): the game gives it the old
-- one's saved file. What belongs to the old one is put aside whole in char.former, and the new one starts from zero. New in
-- Azeroth Prestige. The same GUID, one that cannot be read, and a character that moved to another realm never lose anything (D-66).
local KEY, OLD, NEW = "Testchar-TestRealm", "Player-1-0000A001", "Player-1-0000B002"
local FOREVER = "Testchar-Ashgrove-Forever"

local function C() return NS.Config end
local function char() return AzerothPrestigeCharDB end
local function printed() return table.concat(Mock.PlainOutput(), "\n") end
local function said() return select(2, printed():gsub("same name as one you had", "")) end
local function record(rule, k, c, opts) return NS.Ledger:Record(rule, k, c, opts) end

-- Another character takes the name: what the client says from the next login on. client = { guid, level }
local function recreate(client, away)
	client = client or {}
	Mock.Relog(away or 3600, function()
		Mock.player.guid, Mock.player.level = client.guid or NEW, client.level or 1
		if client.change then client.change() end
	end)
end

-- A life at level 30: points, a one-time key, a boost that runs, an open run, what the network and the queue keep.
local function live()
	Mock.player.level = 30
	record("PAT_FLIGHT", "node:23")
	record("ADV_QUEST", "q:812", { l = 30 })
	record("DEL_BOSS", "enc:77", { l = 30, d = 1, g = 5 })
	local db = char()
	db.compact["DEL_BOSS:enc:5"] = { n = 3, pp = 90, pv = 0, t1 = 5, t2 = 6 }
	NS.Ledger:Recompute()
	db.boost.spans[1] = { a = GetServerTime() - 5, b = GetServerTime() + 5000, g = "A1" }
	db.boost.quests[812] = { t = GetServerTime(), g = "A1" }
	db.trackers.delver = { run = { i = 9001, d = 1, a = 5, b = GetServerTime(), bosses = {} } }
	db.trackers.bf = { started = 5, finished = 6, welcomed = 7, done = { taxi = 6 }, keys = {}, late = {}, points = {}, events = 2 }
	db.bad[1] = { why = "DUP", at = 5, from = "ledger", e = {} }
	db.celebrationQueue = { { id = 1, kind = "promo", items = { { cat = "PAT", from = 1, to = 2, at = GetServerTime(), n = 1 } } } }
	db.witness = { n = 1, by = { ["Jaina-TestRealm"] = 1 } }
	db.witnessLog = { { 5, "enc:77", { "Jaina-TestRealm" } } }
	db.profileVersion, db.profileHash = 77, 88
	db.dev = { exportID = "abcd" }
	db.unknownField = "of a later version"
	C():Set("char.settings.featuredCategory", "PAT")
	C():Set("account.settings.theme", "aurora")
end

before_boot(function(M)
	M.features = { adventurer = false, delver = false, pathfinder = false, artisan = false, backfill = false, ui = false,
		celebrations = false }
	M.player.level = 30
end)

describe("a character made again with the same name", function()
	it("starts from zero, and what belongs to the old one is put aside whole", function()
		live()
		local before, started = C().Copy(char()), char().createdAt
		local seen = AzerothPrestigeDB.myChars[KEY].lastSeen
		recreate()
		local db, now = char(), GetServerTime()
		deepEq(db.points, C().defaults.char.points)
		deepEq(db.peak, C().defaults.char.peak)
		for _, field in ipairs({ "ledger", "compact", "oneTime", "bad", "trackers" }) do deepEq(db[field], {}, field) end
		deepEq(db.boost, { spans = {}, quests = {}, reps = {} })
		for _, field in ipairs({ "celebrationQueue", "witness", "witnessLog", "profileHash", "dev", "unknownField" }) do
			isNil(db[field], field)
		end
		eq(db.guid, NEW)
		eq(db.charKey, KEY)
		eq(db.createdAt, now)
		eq(db.profileVersion, 77, "the version belongs to the name that the others know")
		deepEq(db.settings, { featuredCategory = "PAT" }, "the settings are the player's")
		eq(C():Setting("theme"), "aurora")
		deepEq({ NS.Ledger:GP() }, { 0, 0 })
		eq(C():Char(), char(), "the addon works on what the game saves")

		eq(#db.former, 1)
		local old = db.former[1]
		eq(old.why, "LEVEL")
		eq(old.at, now)
		eq(old.guid, OLD)
		eq(old.charKey, KEY)
		eq(old.level, 30)
		eq(old.seen, seen)
		eq(old.last, before.ledger[#before.ledger].t)
		eq(old.data.createdAt, started)
		-- All of it but the settings, as it was at the logout.
		before.settings = nil
		deepEq(old.data, before)
	end)

	it("is said once in the chat, in the log and in /azp debug, without a name", function()
		live()
		recreate()
		eq(said(), 1)
		contains(printed(), "Nothing was deleted")
		contains(table.concat(C().issues, "\n"), "put aside")
		local lines = table.concat(C():DebugLines(), "\n")
		contains(lines, "Put aside from older characters with this name: 1 (3 event(s)")
		falsy(lines:find("Testchar", 1, true))
		falsy(lines:find("Player-", 1, true))
		for _ = 1, 2 do
			local saved = C().Copy(char().former)
			Mock.Relog(60)
			eq(said(), 1, "the chat keeps its lines: a second login adds none")
			deepEq(char().former, saved, "and moves nothing")
			eq(C().issueCount, 0)
		end
		Mock.Reload()
		eq(said(), 1)
		eq(#char().former, 1)
	end)

	it("is said in Italian too", function()
		live()
		recreate{ change = function() Mock.player.locale = "itIT" end }
		contains(printed(), "Non è stato cancellato nulla")
	end)

	it("can earn again a one-time activity the old one had used, and its boost does not count", function()
		live()
		isNil(record("PAT_FLIGHT", "node:23"))
		recreate()
		local ev = record("PAT_FLIGHT", "node:23")
		notNil(ev)
		truthy(ev.pp > 0)
		isNil(ev.why)
		falsy(NS.Boost:Now())
		eq(#char().former[1].data.ledger, 3, "the old ledger does not grow")
		Mock.Relog(60)
		eq(#char().ledger, 1)
		eq(char().points.PAT, ev.pp)
	end)

	it("keeps every one of several, in their order", function()
		for i = 1, 4 do
			Mock.player.level = 10 * i
			record("PAT_FLIGHT", "node:" .. i)
			recreate{ guid = ("Player-1-0000C%03d"):format(i) }
		end
		eq(#char().former, 4)
		for i, old in ipairs(char().former) do
			eq(old.level, 10 * i)
			eq(old.data.ledger[1].k, "node:" .. i)
			isNil(old.data.former)
		end
		eq(char().former[1].guid, OLD)
		eq(char().former[4].guid, "Player-1-0000C003")
		contains(table.concat(C():DebugLines(), "\n"), "with this name: 4 (4 event(s)")
	end)

	it("has the entry of its name in myChars, as before, and no rename", function()
		live()
		recreate()
		local entry = AzerothPrestigeDB.myChars[KEY]
		eq(entry.guid, NEW)
		isNil(entry.renamedTo)
	end)

	it("on WoW Forever starts before the client says the surname, without the old key", function()
		T.boot(function(M) M.player.realm, M.player.surname = "", "Ashgrove" end)
		live()
		local atLogin
		recreate{ change = function()
			Mock.world.beforeWorld = function() atLogin = { C():MyCharKey() or "none", #char().ledger, #char().former } end
		end }
		deepEq(atLogin, { "none", 0, 1 })
		eq(char().charKey, FOREVER)
		eq(#char().former, 1)
		eq(char().former[1].charKey, FOREVER)
	end)
end)

describe("who was not made again", function()
	-- Logs in with what `change` sets; the data must be what it was, and the GUID `guid`.
	local function stays(change, guid, label)
		live()
		local before = C().Copy(char())
		Mock.Relog(3600, change)
		local db = char()
		isNil(db.former, label)
		eq(said(), 0, label)
		eq(db.guid, guid, label)
		for _, field in ipairs({ "points", "peak", "ledger", "compact", "oneTime", "createdAt", "witnessLog", "charKey" }) do
			deepEq(db[field], before[field], tostring(label) .. ": " .. field)
		end
		return table.concat(C().issues, "\n")
	end

	it("with the same GUID keeps everything, also at a lower level", function()
		eq(stays(function() Mock.player.level = 1 end, OLD), "")
	end)

	it("with a GUID that is missing, secret or raises an error keeps everything", function()
		stays(function() Mock.player.guid, Mock.player.level = nil, 1 end, OLD, "missing")
		stays(function() Mock.player.guid, Mock.player.level = Mock.Secret(NEW), 1 end, OLD, "secret")
		stays(function() Mock.player.level = 1; UnitGUID = function() error("broken") end end, OLD, "an error")
	end)

	it("with no saved GUID takes the client's", function()
		live()
		char().guid = nil
		Mock.Relog(60, function() Mock.player.guid, Mock.player.level = NEW, 1 end)
		isNil(char().former)
		eq(char().guid, NEW)
		eq(#char().ledger, 3)
	end)

	it("with another GUID at the same or a higher level, and no time played saved, is in doubt: the data stays, with the new GUID and a line in the log", function()
		for _, level in ipairs({ 30, 31, 60 }) do
			T.boot()
			stays(function() Mock.player.guid, Mock.player.level = NEW, level end, NEW, "level " .. level)
			truthy(NS.Log.Counts().warn > 0)
			eq(AzerothPrestigeDB.myChars[KEY].guid, NEW)
			Mock.Relog(60, function() Mock.player.level = 1 end)
			isNil(char().former, "decided once")
		end
	end)

	it("with another GUID and no level of its own in the events is in doubt: an import and a test event do not say it", function()
		Mock.player.level = 20
		record("ADV_QUEST", "q:900", { l = 58, pl = 58 }, { src = "BF" })
		record("ADV_QUEST", "q:901", { l = 58, pl = 58 }, { src = "SIM" })
		record("ADV_QUEST", "q:902", { l = 20 })
		Mock.Relog(60, function() Mock.player.guid = NEW end)
		isNil(char().former)
		eq(#char().ledger, 3)
		eq(char().guid, NEW)
	end)

	it("with data of a newer schema is never touched", function()
		T.boot(function(M)
			M.player.guid, M.player.level = NEW, 1
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99, charKey = KEY, guid = OLD, ledger = {
				{ id = "a", t = 5, r = "PAT_FLIGHT", k = "node:1", c = { pl = 40 }, pp = 60 } } } }
		end)
		local text = Mock.savedText.AzerothPrestigeCharDB
		isNil(C():Char().former)
		eq(#C():Char().ledger, 1)
		eq(said(), 0)
		Mock.Relog(60)
		eq(Mock.savedText.AzerothPrestigeCharDB, text)
	end)
end)

describe("what goes wrong on the way", function()
	it("an error while the data is put aside leaves all of it, and the next login does it", function()
		live()
		local saved, defaults = C().Copy(char()), C().defaults.char
		Mock.player.guid, Mock.player.level = NEW, 1
		C().defaults.char = nil   -- raises in the middle
		falsy(pcall(C().SetAsideFormer, C()))
		C().defaults.char = defaults
		deepEq(char(), saved)
		eq(C():Char(), char())
		truthy(C():SetAsideFormer())
		eq(#char().former, 1)
		eq(#char().ledger, 0)
	end)

	it("a GUID or a level that comes after the login still puts the old data aside, once", function()
		for _, late in ipairs({ "guid", "level" }) do
			T.boot()
			live()
			recreate{ change = function()
				Mock.player[late] = late == "level" and 0 or nil
				Mock.world.beforeWorld = function()
					eq(#char().ledger, 3, "nothing is decided yet")
					eq(char().guid, OLD)
					Mock.player.guid, Mock.player.level = NEW, 1
				end
			end }
			eq(#char().former, 1, late)
			eq(#char().ledger, 0, late)
			eq(char().guid, NEW, late)
			eq(said(), 1, late)
			eq((NS.Ledger:GP()), 0, late)
			notNil(record("PAT_FLIGHT", "node:23"), late)
			Mock.Relog(60)
			eq(#char().former, 1, late)
			eq(said(), 1, late)
		end
	end)

	-- The client says who it is a minute after the login, with the group already there: nobody tells of the roster again.
	local function lateWithAGroup(level)
		live()
		recreate{ change = function()
			Mock.player.guid = nil
			Mock.group.Set{ members = { { level = level } } }
		end }
		local heard = {}
		NS.Bus:On("BOOST_CHANGED", function(on, trigger) heard[#heard + 1] = tostring(on) .. ":" .. tostring(trigger) end)
		local before = { NS.Boost:Now() }
		Mock.player.guid = NEW
		Mock.Advance(61)
		eq(#char().former, 1)
		return before, heard
	end

	it("the group is looked at again when the data goes aside: a member far above still marks the boost", function()
		local before, heard = lateWithAGroup(45)
		deepEq(before, { true, "G" })
		deepEq({ NS.Boost:Now() }, { true, "G" })
		eq(#char().boost.spans, 1, "in the new character's own data")
		isNil(char().boost.spans[1].b)
		deepEq(heard, {}, "nothing changed for who shows it")
		eq(record("PAT_FLIGHT", "node:23").why, "BOOST:G")
		Mock.group.Leave()
		falsy(NS.Boost:Now())
		deepEq(heard, { "false:nil" })
	end)

	it("and with nobody far above it marks nothing", function()
		lateWithAGroup(3)
		falsy(NS.Boost:Now())
		deepEq(char().boost.spans, {})
	end)

	it("a list of old characters that is not a list goes to char.bad, and the rest loads", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 2, charKey = KEY, guid = OLD, former = "x" } } end)
		isNil(char().former)
		eq(char().bad[1].from, "char.former")
	end)
end)

describe("the import of the past", function()
	it("runs again for the new character, and takes only what the client says of it", function()
		T.boot(function(M)
			M.features.backfill, M.features.adventurer = true, true
			M.player.level = 30
			for _, id in ipairs({ 701, 702, 703 }) do M.completed[id], M.questData[id] = true, { l = 20 } end
		end)
		Mock.Advance(60)
		record("PAT_FLIGHT", "node:1")
		local imported = NS.Backfill:Status().events
		truthy(imported >= 3, "the old one imported its quests")
		recreate{ change = function()
			for id in pairs(Mock.completed) do Mock.completed[id] = nil end
			Mock.completed[702] = true
		end }
		Mock.Advance(60)
		local once = {}
		for key in pairs(char().oneTime) do once[#once + 1] = key end
		deepEq(once, { "ADV_QUEST:q:702" })
		eq(NS.Backfill:Status().events, 1)
		eq(char().former[1].data.trackers.bf.events, imported)
	end)

	it("runs again, and the baselines are taken, when the GUID came after the start", function()
		T.boot(function(M)
			M.features.backfill, M.features.adventurer = true, true
			M.player.realm, M.player.surname, M.player.level = "", "Ashgrove", 30
			M.questData[701] = { l = 20 }
			M.questData[702] = { l = 20 }
			M.reputation.Set({ { factionID = 69, standing = 9000, reaction = 6 } })
			M.completed[701] = true
		end)
		Mock.Advance(60)
		record("PAT_FLIGHT", "node:1")
		recreate{ change = function()
			Mock.player.guid, Mock.completed[701], Mock.completed[702] = nil, nil, true
			Mock.reputation.Set({ { factionID = 69, standing = 100, reaction = 4 } })
			Mock.world.beforeWorld = function() Mock.player.guid = NEW end
		end }
		eq(#char().former, 1)
		eq(char().trackers.adventurer.rep[69], 4)
		Mock.Advance(60)
		notNil(char().oneTime["ADV_QUEST:q:702"])
		isNil(char().oneTime["ADV_QUEST:q:701"])
		eq(#char().ledger, 1)
		notNil(char().trackers.bf.finished)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The id of a character, and the time played that tells who moved from who is new (D-66)
---------------------------------------------------------------------------------------------------------------------
local HOUR = 3600

-- A life whose time played is known: the game answered, and the saved data has it.
local function known()
	live()
	Mock.Advance(5)
	truthy(char().played > 0)
end

-- The next login, as another GUID at the same level; `more` seconds played more (or fewer) than at the logout.
local function another(more, change)
	Mock.Relog(HOUR, function()
		Mock.player.guid = NEW
		Mock.played.total = math.max(0, Mock.played.total + more)
		if change then change() end
	end)
end

describe("the id of a character", function()
	it("is made once, and stays at every login and /reload", function()
		local id = char().id
		truthy(id:find("^%x+$") and #id == 16)
		Mock.Reload()
		eq(char().id, id)
		Mock.Relog(HOUR)
		eq(char().id, id)
	end)

	it("is given to data saved before it, which changes in nothing else", function()
		live()
		char().id, char().played = nil, nil
		local before = C().Copy(char())
		Mock.Relog(60)
		local after = C().Copy(char())
		truthy(after.id)
		after.id = nil
		deepEq(after, before)
	end)

	it("is another one for a new character of the same name, and the old one keeps its own", function()
		live()
		local id = char().id
		recreate()
		truthy(char().id and char().id ~= id)
		eq(char().former[1].id, id)
		eq(char().former[1].data.id, id)
		local second = char().id
		Mock.player.level = 9
		record("PAT_FLIGHT", "node:1")
		recreate{ guid = OLD }
		truthy(char().id ~= id and char().id ~= second, "also with a GUID seen before")
	end)

	it("is given to a deleted character whose data had none", function()
		live()
		char().id = nil
		recreate()
		truthy(char().former[1].id)
		truthy(char().former[1].id ~= char().id)
	end)

	it("that is broken is made again, and read-only data gets none", function()
		char().id = "not an id"
		Mock.Relog(60)
		truthy(char().id:find("^%x+$"))
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99, charKey = KEY, guid = OLD } } end)
		isNil(C():Char().id)
	end)

	it("does not enter the profile, the messages or the report", function()
		local report = table.concat(C():DebugLines(), "\n")
		falsy(report:find(char().id, 1, true))
	end)
end)

describe("a character that moved to another realm or ruleset", function()
	for _, more in ipairs({ 0, 10 * HOUR }) do
		it("keeps its points, its history and its id: another GUID, " .. more / HOUR .. " hours played more", function()
			known()
			local before = C().Copy(char())
			another(more, function() Mock.player.realmType = "hardcore" end)
			Mock.Advance(5)
			local db = char()
			eq(db.guid, NEW)
			isNil(db.former)
			eq(said(), 0)
			for _, field in ipairs({ "id", "points", "peak", "ledger", "compact", "oneTime", "createdAt", "charKey", "settings" }) do
				deepEq(db[field], before[field], field)
			end
			truthy(db.played >= before.played)
			eq(C():MyCharKey(), KEY)
			isNil(record("PAT_FLIGHT", "node:23"), "its one-time activities stay used")
			notNil(record("PAT_FLIGHT", "node:24"))
			Mock.Relog(60)
			eq(#char().ledger, 4)
			eq(char().id, before.id)
		end)
	end

	it("on WoW Forever too", function()
		T.boot(function(M) M.player.realm, M.player.surname = "", "Ashgrove" end)
		known()
		local id = char().id
		another(0)
		Mock.Advance(5)
		eq(char().id, id)
		eq(#char().ledger, 3)
		eq(C():MyCharKey(), FOREVER)
	end)

	it("keeps its data also when the count of the addon was a little ahead of the game's", function()
		known()
		another(-C().PLAYED_MARGIN)
		Mock.Advance(5)
		isNil(char().former)
		eq(#char().ledger, 3)
	end)
end)

describe("a new character at the level of the deleted one", function()
	it("is told by the time played, which is less", function()
		known()
		another(-math.huge)
		eq(#char().ledger, 3, "the game has not answered yet")
		Mock.Advance(5)
		eq(#char().ledger, 0)
		eq(char().former[1].why, "PLAYED")
		eq(#char().former[1].data.ledger, 3)
		truthy(char().played < 10)
		eq(said(), 1)
		notNil(record("PAT_FLIGHT", "node:23"))
		Mock.Relog(60)
		Mock.Advance(5)
		eq(#char().former, 1)
		eq(said(), 1)
	end)

	it("is not asked about when the level already says it", function()
		known()
		another(-math.huge, function() Mock.player.level = 2 end)
		eq(char().former[1].why, "LEVEL")
		eq(C():MyCharKey(), KEY)
	end)
end)

describe("while the game has not said the time played", function()
	it("nothing is scored on either side, and then it is on the right one", function()
		for _, case in ipairs({ { -math.huge, 1 }, { 0, 4 } }) do
			T.boot()
			known()
			Mock.played.delay = 8
			another(case[1])
			isNil(C():MyCharKey())
			eq(C().undecided, true)
			local _, why = record("PAT_FLIGHT", "node:50")
			eq(why, "NO_CHARKEY")
			eq(#char().ledger, 3)
			eq(char().guid, OLD, "the evidence stays")
			contains(table.concat(C():DebugLines(), "\n"), "waiting for the time played")
			Mock.Advance(9)
			falsy(C().undecided)
			notNil(record("PAT_FLIGHT", "node:50"))
			eq(#char().ledger, case[2])
		end
	end)

	it("the trackers and the import wait too, and begin with who it is", function()
		for _, more in ipairs({ -math.huge, 0 }) do
			T.boot(function(M)
				M.features.backfill, M.features.adventurer = true, true
				M.player.level = 30
				M.questData[701], M.questData[702], M.questData[703] = { l = 20 }, { l = 20 }, { l = 20 }
				M.completed[701] = true
				M.reputation.Set({ { factionID = 69, standing = 9000, reaction = 6 } })
			end)
			Mock.Advance(60)
			record("PAT_FLIGHT", "node:1")
			record("PAT_FLIGHT", "node:2")
			local had = #char().ledger
			Mock.played.delay = 25   -- longer than the delay of the import
			another(more, function()
				Mock.completed[701] = more == 0 or nil
				Mock.completed[702] = true
				Mock.reputation.Set({ { factionID = 69, standing = 100, reaction = more == 0 and 6 or 4 } })
			end)
			Mock.Advance(20)
			eq(#char().ledger, had, "nothing yet")
			eq(NS.Adventurer.tracker.counts.recorded, 0)
			Mock.Advance(60)
			if more == 0 then
				isNil(char().former)
				notNil(char().oneTime["ADV_QUEST:q:701"])
				truthy(#char().ledger >= had)
			else
				isNil(char().oneTime["ADV_QUEST:q:701"])
				notNil(char().oneTime["ADV_QUEST:q:702"])
				eq(char().trackers.adventurer.rep[69], 4)
				eq(#char().former[1].data.ledger, had)
				eq(#char().ledger, 1)
			end
		end
	end)

	it("a celebration of the saved queue does not start", function()
		T.boot(function(M) M.features.celebrations = true end)
		known()
		Mock.played.delay = 20
		another(-math.huge)
		NS.CelebrationQueue.Evaluate()
		eq(NS.CelebrationQueue.BlockedBy(), "character")
		Mock.Advance(25)
		isNil(char().celebrationQueue)
	end)

	it("without an answer the data stays, the play goes on, and the next login decides", function()
		known()
		Mock.played.answers = false
		another(-math.huge)
		Mock.Advance(NS.Played.LIMIT - 1)
		eq(C().undecided, true)
		eq(Mock.played.asked, 3)
		Mock.Advance(2)
		falsy(C().undecided)
		notNil(record("PAT_FLIGHT", "node:60"))
		eq(char().guid, OLD, "still not decided")
		isNil(char().former)
		Mock.Relog(60, function() Mock.played.answers = true end)
		Mock.Advance(5)
		eq(#char().former, 1)
		eq(#char().former[1].data.ledger, 4)
		eq(#char().ledger, 0)
	end)

	it("an answer that comes after the wait decides at once", function()
		known()
		Mock.played.delay = NS.Played.LIMIT + 5
		another(-math.huge)
		Mock.Advance(NS.Played.LIMIT + 6)
		eq(#char().former, 1)
		eq(char().guid, NEW)
	end)

	it("a client that cannot be asked makes nobody wait", function()
		known()
		another(-math.huge, function() Mock.world.beforeWorld = function() RequestTimePlayed = nil end end)
		falsy(C().undecided)
		eq(#char().ledger, 3)
		eq(C():MyCharKey(), KEY)
	end)

	it("a secret answer is no answer", function()
		known()
		another(0, function()
			Mock.world.beforeWorld = function() Mock.PlayedNow = function() return Mock.Secret(5) end end
		end)
		Mock.Advance(NS.Played.LIMIT + 2)
		isNil(char().former)
		eq(char().guid, OLD)
		eq(#char().ledger, 3)
	end)

	it("the same GUID never waits", function()
		known()
		Mock.Relog(60, function() Mock.played.total = 0 end)
		eq(C():MyCharKey(), KEY)
		Mock.Advance(5)
		isNil(char().former)
		truthy(char().played < 10, "the game's word")
	end)
end)

describe("the time played", function()
	local function printedPlayed() return select(2, printed():gsub("Total time played", "")) end

	it("is asked once per login without a line in the chat, and a /played of the player prints", function()
		Mock.Advance(30)
		eq(Mock.played.asked, 1)
		eq(printedPlayed(), 0)
		Mock.SetInstance("party")
		Mock.SetInstance(nil)
		Mock.Advance(30)
		eq(Mock.played.asked, 1)
		RequestTimePlayed()
		Mock.Advance(2)
		eq(printedPlayed(), 1)
	end)

	it("gives the chat windows their event back when the game does not answer", function()
		T.boot(function(M) M.world.afterLoad = function() Mock.played.answers = false end end)
		falsy(ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"))
		Mock.Advance(NS.Played.RETRY + 1)
		truthy(ChatFrame1:IsEventRegistered("TIME_PLAYED_MSG"))
		isNil(char().played)
		eq(Mock.played.asked, 1)
	end)

	it("is counted between the answers, never ahead, also when the computer slept", function()
		Mock.Advance(5)
		local start = char().played
		Mock.Advance(HOUR)
		truthy(char().played <= Mock.PlayedNow() and char().played >= Mock.PlayedNow() - NS.Played.TICK)
		truthy(char().played > start)
		local before = char().played
		Mock.StepClock(8 * HOUR)
		Mock.Advance(1)
		truthy(char().played <= before + 2 * NS.Played.TICK)
	end)

	it("is not saved over the one of a character whose GUID cannot be read", function()
		known()
		local played = char().played
		Mock.Relog(60, function() Mock.player.guid, Mock.played.total = nil, 0 end)
		Mock.Advance(5)
		eq(char().played, played)
		Mock.Relog(60, function() Mock.player.guid = NEW end)
		Mock.Advance(5)
		eq(char().former[1].why, "PLAYED")
	end)

	it("of data saved before it was kept is missing: another GUID at the same level keeps the data", function()
		live()
		char().played = nil
		another(-math.huge)
		eq(C():MyCharKey(), KEY, "nothing to wait for")
		Mock.Advance(5)
		isNil(char().former)
		eq(#char().ledger, 3)
		truthy(char().played < 10)
	end)
end)
