-- A character made again with the name of a deleted one (issue 70, D-65, SPEC-04 §10.2.1): the game gives it the old
-- one's saved file. What belongs to the old one is put aside whole in char.former, and the new one starts from zero. New in
-- Azeroth Prestige. The same GUID, one that cannot be read and a level that is not lower never move anything.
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

	it("with another GUID at the same or a higher level is in doubt: the data stays, with the new GUID and a line in the log", function()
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
