-- The character key waits for the client (step L.3b, ADR 0021, SPEC-01 §9.7, SPEC-02 §6.1, SPEC-04 §10.1-§10.2): the
-- fifteen tests of docs/roadmap/L-azeroth-lib.md, with their numbers, then what they rest on. New in Azeroth Prestige.
-- Step L.5 (who the player is comes from azeroth-lib) must pass them unchanged.
--
-- Mock.player.late is what the client has not said yet; Mock.world.beforeWorld runs between PLAYER_LOGIN and
-- PLAYER_ENTERING_WORLD. "Same" means the same points, peaks, number of events, event ids and one-time keys.
local GUID, OTHER_GUID = "Player-1-0000A001", "Player-1-0000A002"
local KEY, GOOD, POOR = "Testchar-TestRealm", "Testchar-Ashgrove-Forever", "Testchar-Forever"
local CATEGORIES = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }

local function C() return NS.Config end
local function chars() return AzerothPrestigeDB.myChars end
local function forever(M) M.player.realm, M.player.surname = "", "Ashgrove" end
local function record(rule, k, c, t) return NS.Ledger:Record(rule, k, c, { t = t }) end

-- Boots a new client. o = { realm (true: a client with realms), late, account, char (saved data), before (the function
-- between login and world), features, setup }
local function boot(o)
	T.boot(function(M)
		M.features = { adventurer = false, delver = false, pathfinder = false, artisan = false, backfill = false,
			ui = false, celebrations = false }
		for name, on in pairs(o.features or {}) do M.features[name] = on end
		M.player.level = 30
		M.StepClock(86400)   -- after the times of forever_v0_3_0
		if not o.realm then forever(M) end
		M.player.late = o.late
		M.world.beforeWorld = o.before
		M.SetSavedVariables{ AzerothPrestigeDB = o.account, AzerothPrestigeCharDB = o.char }
		if o.setup then o.setup(M) end
	end)
end

local function savedForever() return T.fixture("forever_v0_3_0") end

-- "points | peaks | event=points ... | one-time key=time ..."
local function snapshot(db)
	db = db or AzerothPrestigeCharDB
	local points, peaks, events, once = {}, {}, {}, {}
	for i, cat in ipairs(CATEGORIES) do points[i], peaks[i] = db.points[cat], db.peak[cat] end
	peaks[#peaks + 1] = db.peak.GP
	for i, ev in ipairs(db.ledger) do events[i] = ev.id .. "=" .. ev.pp end
	for key, t in pairs(db.oneTime) do once[#once + 1] = key .. "=" .. t end
	table.sort(once)
	return table.concat(points, " ") .. " | " .. table.concat(peaks, " ") .. " | " .. table.concat(events, " ") .. " | "
		.. table.concat(once, " ")
end

-- The entries of myChars without renamedTo, sorted, in one text; and the number of all the entries.
local function current()
	local keys, n = {}, 0
	for key, entry in pairs(chars()) do
		n = n + 1
		if entry.renamedTo == nil then keys[#keys + 1] = key end
	end
	table.sort(keys)
	return table.concat(keys, " "), n
end

-- The character is `key`: one entry without renamedTo, every other one points to it.
local function isOnly(key, label)
	eq(current(), key, label)
	for other, entry in pairs(chars()) do
		if other ~= key then eq(entry.renamedTo, key, tostring(label) .. ": " .. other) end
	end
	eq(AzerothPrestigeCharDB.charKey, key, label)
	eq(C():MyCharKey(), key, label)
end

-- What the code before L.3b gave for each fixture (main at 2657a6c; v0.3.0 for the last one).
local SAME = {
	char_schema_0 = "0 120 60 40 0 0 0 0 | 1 4 2 2 1 1 1 1 2 | 9f3a0c1d2b4e5f60=55 b2d18f0a44e32a19=60 | "
		.. "PAT_FLIGHT:node:23=1764207200 PAT_FLIGHT:node:24=0",
	char_schema_1 = "0 7000 300000 2000 100 6850 0 0 | 1 33 94 15 2 33 1 1 69 | 9f3a0c1d2b4e5f60=55 | "
		.. "PAT_FLIGHT:node:23=1762100000",
	char_schema_2_q31 = "0 7000 300000 2000 100 6850 0 0 | 1 33 104 15 2 33 1 1 81 | 9f3a0c1d2b4e5f60=55 | "
		.. "PAT_FLIGHT:node:23=1762100000",
	forever = "0 30 60 145 0 0 0 0 | 1 1 1 2 1 1 1 1 1 | 078e0599c9d76cb4=45 cacdff18be1fa8a8=60 0fce4eee4d4c34e1=100 "
		.. "63ffa81d93dd8a19=30 | ADV_QUEST:q:812=1767225700 ADV_REP_STANDING:rep:69:5=1767225900 "
		.. "PAT_FLIGHT:node:23=1767225800",
}

-- Core/Config.lua of v0.3.0 on the saved variables `account` and `char`: its Config after Load, and its globals.
local function oldConfig(account, char)
	local env = setmetatable({ AzerothPrestigeDB = account, AzerothPrestigeCharDB = char }, { __index = _G })
	env._G = env
	local Player = NS.Compat.Player
	local ns = { OnEnable = function() end, Compat = { Time = NS.Compat.Time, IsSecret = function() return false end,
		Player = { Name = Player.Name, Surname = Player.Surname, RealmKey = Player.RealmKey, GUID = Player.GUID } } }
	setfenv(T.fixture("config_v0_3_0"), env)("AzerothPrestige", ns)
	ns.Config:Load()
	return ns.Config, env
end

describe("the fifteen tests of the plan", function()
	for _, name in ipairs({ "char_schema_0", "char_schema_1", "char_schema_2_q31" }) do
		it("1. " .. name .. " loads and gives the same", function()
			boot{ realm = true, account = T.fixture("account_schema_0"), char = T.fixture(name) }
			eq(snapshot(), SAME[name])
			eq(AzerothPrestigeCharDB.charKey, KEY)
			eq(current(), "Oldalt-TestRealm Oldmain-TestRealm " .. KEY)
		end)
	end

	it("2. WoW Forever, saved by v0.3.0: one entry, not renamed, the same", function()
		local saved = savedForever()
		boot{ account = saved.account, char = saved.char }
		isOnly(GOOD)
		eq(select(2, current()), 1)
		eq(snapshot(), SAME.forever)
		Mock.Advance(10)
		Mock.Reload()
		isOnly(GOOD)
		eq(select(2, current()), 1)
		eq(snapshot(), SAME.forever)
	end)

	it("3. an event between the login and the world has the saved key, and counts once", function()
		local saved = savedForever()
		boot{ account = saved.account, char = saved.char }
		local t, early, before = GetServerTime()
		Mock.world.beforeWorld = function()
			before = C():MyCharKey()
			early = record("DEL_BOSS", "enc:77", { l = 30, d = 1, g = 5 }, t)
		end
		Mock.Reload()
		eq(before, GOOD)
		eq(early.id, NS.Ledger.EventId(GOOD, "DEL_BOSS", "enc:77", t))
		local again, why = record("DEL_BOSS", "enc:77", { l = 30, d = 1, g = 5 }, t)
		isNil(again)
		eq(why, "DUP")
		eq(#AzerothPrestigeCharDB.ledger, 5)
	end)

	-- What comes late, alone and together, and when it comes.
	local LATE = {
		{ "the name", { name = true } },
		{ "a name the client does not give at all", { name = "none" } },
		{ "the surname", { surname = true } },
		{ "name and surname", { name = true, surname = true } },
		{ "the realm", { realm = true }, true },
		{ "name and realm", { name = true, realm = true }, true },
	}
	local WHEN = {
		{ "at the first look", function() end, true },
		{ "one second later", function()
			Mock.player.late = nil
			Mock.Advance(5.2)   -- a second for a realm or a surname, five for a client that gives no name
		end },
		{ "after a fight", function()
			Mock.Advance(12)
			Mock.SetCombat(true)
			Mock.player.late = nil
			Mock.SetCombat(false)
		end },
	}
	for _, late in ipairs(LATE) do
		it("4. late: " .. late[1], function()
			local key = late[3] and KEY or GOOD
			for _, when in ipairs(WHEN) do
				for _, known in ipairs({ false, true }) do
					local label = when[1] .. (known and ", with a saved key" or ", a new character")
					boot{ realm = late[3], late = late[2],
						account = known and { schema = 2, settings = {}, myChars = {
							[key] = { guid = GUID, firstSeen = 1, lastSeen = 2, publicAlt = false } } } or nil,
						char = known and { schema = 2, charKey = key, guid = GUID } or nil,
						before = when[3] and function() Mock.player.late = nil end or nil }
					when[2]()
					isOnly(key, label)
					if known then eq(select(2, current()), 1, label .. ": no wrong entry") end
					Mock.Reload()
					isOnly(key, label .. ", after a /reload")
				end
			end
		end)
	end

	for _, case in ipairs({ { POOR }, { "Unknown-Forever" }, { "Testchar-TestRealm-Forever", true } }) do
		it("5. a character saved as " .. case[1] .. " is healed and counted once, the same", function()
			local wrong, key = case[1], case[2] and KEY or GOOD
			for _, late in ipairs({ false, true }) do
				local char = savedForever().char
				char.charKey = wrong
				boot{ realm = case[2], char = char, late = late and { surname = true, realm = true } or nil,
					account = { schema = 2, settings = {}, myChars = {
						[wrong] = { guid = GUID, firstSeen = 1, lastSeen = 2, publicAlt = false } } } }
				if late then
					Mock.player.late = nil
					Mock.Advance(1.2)
				end
				isOnly(key, "late: " .. tostring(late))
				eq(chars()[wrong].renamedTo, key)
				eq(snapshot(), SAME.forever)
			end
		end)
	end

	it("6. good key, wrong key, good key again: the good entry is not marked as renamed", function()
		local saved = savedForever()
		saved.char.charKey = POOR   -- the wrong key of a session with the version before
		saved.account.myChars[GOOD].renamedTo = POOR
		saved.account.myChars[POOR] = { guid = GUID, firstSeen = 5, lastSeen = 6, publicAlt = false }
		boot{ account = saved.account, char = saved.char, late = { surname = true } }
		Mock.player.late = nil
		Mock.Advance(1.2)
		isOnly(GOOD)
		eq(snapshot(), SAME.forever)
	end)

	it("7. reputation gained while offline, with no saved key, is recorded once when the key comes", function()
		local saved = savedForever()
		saved.char.charKey = nil
		boot{ char = saved.char, late = { name = "none" }, features = { adventurer = true },
			setup = function(M) M.reputation.list = { { factionID = 69, standing = 9000, reaction = 6 } } end }
		local baseline = AzerothPrestigeCharDB.trackers.adventurer.rep
		Mock.Fire("UPDATE_FACTION")
		eq(baseline[69], 5, "without a key the baseline does not move")
		eq(snapshot(), SAME.forever)
		Mock.player.late = nil
		Mock.Advance(5.2)
		eq(baseline[69], 6)
		eq(#AzerothPrestigeCharDB.ledger, 5)
		local ev = AzerothPrestigeCharDB.ledger[5]
		eq(ev.k, "rep:69:6")
		eq(ev.id, NS.Ledger.EventId(GOOD, "ADV_REP_STANDING", "rep:69:6", 0, true))
		Mock.Fire("UPDATE_FACTION")
		Mock.Reload()
		eq(#AzerothPrestigeCharDB.ledger, 5, "once")
	end)

	for _, guid in ipairs({ GUID, false }) do
		it("8. a real rename " .. (guid and "with" or "without") .. " a GUID: the old entry points to the new one", function()
			for _, late in ipairs({ false, true }) do
				local before = "Before-Ashgrove-Forever"
				boot{ account = { schema = 2, settings = {}, myChars = {
						[before] = { guid = guid or nil, firstSeen = 1, lastSeen = 2, publicAlt = false } } },
					char = { schema = 2, charKey = before, guid = guid or nil }, late = late and { surname = true } or nil,
					setup = function(M) M.player.guid = guid or nil end }
				Mock.player.late = nil
				Mock.Advance(1.2)
				isOnly(GOOD, "late: " .. tostring(late))
			end
		end)
	end

	it("9. two characters with the same first name and other surnames: two entries, no shared points", function()
		local saved = savedForever()
		boot{ account = saved.account, char = saved.char }
		Mock.Relog(60, function()
			Mock.player.surname, Mock.player.guid, Mock.player.late = "Winterborn", OTHER_GUID, { surname = true }
		end)
		Mock.player.late = nil
		Mock.Advance(1.2)
		eq(current(), GOOD .. " Testchar-Winterborn-Forever")
		eq(#AzerothPrestigeCharDB.ledger, 0)
		truthy(record("PAT_FLIGHT", "node:23"), "a one-time key of the other one is free here")
		Mock.Relog(60, function() Mock.player.surname, Mock.player.guid = "Ashgrove", GUID end)
		eq(current(), GOOD .. " Testchar-Winterborn-Forever")
		eq(AzerothPrestigeCharDB.charKey, GOOD)
		eq(snapshot(), SAME.forever)
	end)

	it("10. v0.3.0 loads what this version writes, and finds the same", function()
		for _, late in ipairs({ false, true }) do
			local saved = savedForever()
			boot{ account = saved.account, char = saved.char, late = late and { surname = true } or nil }
			record("DEL_BOSS", "enc:78", { l = 30, d = 1, g = 5 })
			Mock.Advance(2)
			Mock.player.late = nil
			Mock.Reload()
			local mine, entries = snapshot(), select(2, current())
			local old, env = oldConfig(C().Copy(AzerothPrestigeDB), C().Copy(AzerothPrestigeCharDB))
			falsy(old:IsReadOnly())
			-- The one problem v0.3.0 has with every file of WoW Forever, its own too (issue 69)
			deepEq(old.issues, { "char.charKey: reset (bad format)" })
			truthy(old:RegisterCharacter(GetServerTime()))
			eq(old:MyCharKey(), GOOD)
			eq(snapshot(env.AzerothPrestigeCharDB), mine)
			local n = 0
			for _, entry in pairs(env.AzerothPrestigeDB.myChars) do
				n = n + 1
				isNil(entry.renamedTo)
			end
			eq(n, entries)
			eq(n, 1)
		end
	end)

	it("11. nothing is written to data of a newer schema", function()
		local saved = savedForever()
		saved.account.schema, saved.char.schema = 99, 99
		boot{ account = saved.account, char = saved.char, late = { surname = true } }
		local account, char = Mock.savedText.AzerothPrestigeDB, Mock.savedText.AzerothPrestigeCharDB
		eq(C():MyCharKey(), GOOD)
		Mock.player.late = nil
		Mock.Advance(2)
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		eq(C():MyCharKey(), GOOD)
		Mock.Reload()
		eq(Mock.savedText.AzerothPrestigeDB, account)
		eq(Mock.savedText.AzerothPrestigeCharDB, char)
	end)

	it("12. a client that never gives a key: no error, no entry, no lost baseline", function()
		local saved = savedForever()
		saved.char.charKey = nil
		boot{ char = saved.char, late = { name = true, surname = true }, features = { adventurer = true },
			setup = function(M) M.reputation.list = { { factionID = 69, standing = 9000, reaction = 6 } } end }
		Mock.Advance(30)
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		eq(select(2, current()), 0)
		isNil(AzerothPrestigeCharDB.charKey)
		isNil(C():MyCharKey())
		eq(AzerothPrestigeCharDB.trackers.adventurer.rep[69], 5)
		eq(snapshot(), SAME.forever)
		eq(C().issueCount, 0)
		contains(table.concat(C():DebugLines(), "\n"), "this one not registered yet")
	end)

	it("13. a client that says only the first name never replaces the saved Name-Surname-Forever", function()
		local saved = savedForever()
		boot{ account = saved.account, char = saved.char, late = { surname = true } }
		Mock.Advance(10)
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		eq(record("DEL_BOSS", "enc:79", { l = 30, d = 1, g = 5 }).id,
			NS.Ledger.EventId(GOOD, "DEL_BOSS", "enc:79", GetServerTime()))
		isOnly(GOOD)
		Mock.Reload()
		isOnly(GOOD)
		eq(select(2, current()), 1)
		isNil(chars()[POOR])
	end)

	it("14. the key of a realm is the one of v0.3.0, letter by letter", function()
		local old = oldConfig({}, {})
		local expected = {
			["Argent Dawn"] = "Testchar-ArgentDawn", ["Azjol-Nerub"] = "Testchar-AzjolNerub",
			["Kel'Thuzad"] = "Testchar-KelThuzad", ["Pozzo dell'Eternitá"] = "Testchar-PozzodellEternitá",
			["Festung der Stürme"] = "Testchar-FestungderStürme", ["Marécage de Zangar"] = "Testchar-MarécagedeZangar",
			["Area 52"] = "Testchar-Area52", ["Гордунни"] = "Testchar-Гордунни",
		}
		for realm, key in pairs(expected) do
			eq(C().CharKey("Testchar", realm), key)
			eq(old.CharKey("Testchar", realm), key)
			Mock.player.realm = realm
			C().myKey, old.myKey = nil, nil
			eq(C():MyCharKey(), key)
			eq(old:MyCharKey(), key)
		end
		-- The last byte of "à" counts as a space for the Lua of these tests on Windows: whatever it does, both do it.
		eq(C().CharKey("Testchar", "Pozzo dell'Eternità"), old.CharKey("Testchar", "Pozzo dell'Eternità"))
	end)

	it("15. the one-time keys are the same, and an activity already used gives nothing", function()
		for _, late in ipairs({ false, true }) do
			for _, name in ipairs({ "char_schema_0", "char_schema_1", "char_schema_2_q31", "forever" }) do
				local isForever = name == "forever"
				local char = isForever and savedForever().char or T.fixture(name)
				local keys = {}
				for key in pairs(char.oneTime) do keys[key] = true end
				boot{ realm = not isForever, char = char, late = late and { realm = true, surname = true } or nil }
				Mock.player.late = nil
				Mock.Advance(1.2)
				local after = {}
				for key in pairs(AzerothPrestigeCharDB.oneTime) do after[key] = true end
				deepEq(after, keys, name)
				local ev, why = record("PAT_FLIGHT", "node:23")
				isNil(ev)
				truthy(why == "ONCE" or why == "DUP", why)
				eq(snapshot(), SAME[name])
			end
		end
	end)
end)

describe("when the client has said who the player is", function()
	it("is at once with a realm, and only in the world without one (Compat.Player.Identified)", function()
		local seen
		boot{ realm = true, before = function() seen = { NS.Compat.Player.Identified(), C().myKey } end }
		deepEq(seen, { true, KEY })
		boot{ before = function() seen = { NS.Compat.Player.Identified(), tostring(C().myKey) } end }
		deepEq(seen, { false, "nil" })
		truthy(NS.Compat.Player.Identified())
		eq(C().myKey, GOOD)
	end)

	it("takes the client's word for a name not loaded yet as no name", function()
		boot{ realm = true, late = { name = true } }
		eq(UnitName("player"), "Unknown")
		isNil(NS.Compat.Player.Name())
		falsy(NS.Compat.Player.Identified())
		Mock.player.late = nil
		eq(NS.Compat.Player.Name(), "Testchar")
	end)

	it("tells it once, and again only when the key changes (CHARACTER_REGISTERED)", function()
		boot{ late = { surname = true } }
		local keys = {}
		NS.Bus:On("CHARACTER_REGISTERED", function(key) keys[#keys + 1] = key end)
		eq(C().myKey, POOR, "a new character without a surname, so far")
		Mock.player.late = nil
		Mock.Advance(1.2)
		Mock.SetInstance("party")
		Mock.SetInstance(nil)
		Mock.Advance(2)
		deepEq(keys, { GOOD })
	end)

	it("starts no timer on a client with realms", function()
		boot{ realm = true }
		falsy(NS.Timers:Waiting("character"))
		boot{}
		truthy(NS.Timers:Waiting("character"))
		Mock.Advance(1.2)
		falsy(NS.Timers:Waiting("character"), "one more look, then no other")
	end)

	it("says once that the key cannot be made, however often it is asked", function()
		boot{ setup = function(M) M.player.surname = "Winter mane" end }
		Mock.Advance(2)
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		deepEq(C().issues, { "character key unknown at login: myChars not updated" })
		eq(select(2, current()), 0)
	end)
end)

describe("the saved key and a poorer one", function()
	it("does not serve another character: both GUIDs are known and differ", function()
		local saved = savedForever()
		boot{ account = saved.account, char = saved.char, late = { surname = true },
			setup = function(M) M.player.guid = OTHER_GUID end }
		eq(C():MyCharKey(), POOR)
	end)

	it("stays when the client gives the realm in the place of the surname", function()
		boot{ realm = true, late = { realm = true }, char = { schema = 2, charKey = KEY, guid = GUID },
			setup = function(M)
				local full = UnitFullName
				function UnitFullName(unit) return (full(unit)), "TestRealm" end
			end }
		eq(NS.Compat.Player.Surname(), "TestRealm")
		isOnly(KEY)
		eq(select(2, current()), 1)
	end)
end)

describe("without a key no baseline moves", function()
	local NONE = { name = "none" }

	local function comes()
		Mock.player.late = nil
		Mock.Advance(5.2)
		eq(C().myKey, GOOD)
	end

	it("Artisan: a skill point gained while offline, and the first reading of the ranks", function()
		boot{ late = NONE, features = { artisan = true },
			char = { schema = 2, trackers = { artisan = { read = true, skill = { [9171] = 224 } } } },
			setup = function(M) M.professions[1] = { skillLine = 9171, rank = 225, max = 300 } end }
		Mock.Fire("SKILL_LINES_CHANGED")
		Mock.Advance(6)
		eq(AzerothPrestigeCharDB.trackers.artisan.skill[9171], 224)
		comes()
		eq(AzerothPrestigeCharDB.trackers.artisan.skill[9171], 225)
		eq(#AzerothPrestigeCharDB.ledger, 1)
		eq(AzerothPrestigeCharDB.ledger[1].k, "sk:9171:225")

		boot{ late = NONE, features = { artisan = true } }   -- no profession: the reading after the login is put off too
		Mock.Advance(6)
		isNil(AzerothPrestigeCharDB.trackers.artisan and AzerothPrestigeCharDB.trackers.artisan.read)
		comes()
		eq(AzerothPrestigeCharDB.trackers.artisan.read, true)
	end)

	it("Artisan: a recipe learned, and the window read again", function()
		boot{ late = NONE, features = { artisan = true },
			char = { schema = 2, trackers = { artisan = { recipes = { [92400] = 9171 }, scanned = { [9171] = 1 } } } } }
		local state = AzerothPrestigeCharDB.trackers.artisan
		Mock.OpenTradeSkill(9171, { [92400] = true, [92401] = true })
		Mock.Fire("NEW_RECIPE_LEARNED", 92401)
		Mock.Advance(1.5)
		isNil(state.recipes[92401])
		comes()
		Mock.Advance(1.5)
		eq(state.recipes[92401], 9171)
		eq(#AzerothPrestigeCharDB.ledger, 1)
		eq(AzerothPrestigeCharDB.ledger[1].k, "rc:92401")
	end)

	it("Pathfinder: a flight path of a map already read, and the explored areas", function()
		boot{ late = NONE, features = { pathfinder = true },
			char = { schema = 2, trackers = { pathfinder = { taxi = { [9414] = { [23] = true } } } } } }
		Mock.taxi.nodes[9414] = { { nodeID = 23, state = 0 }, { nodeID = 24, state = 1 } }
		Mock.OpenTaxi(9414)
		local baseline = AzerothPrestigeCharDB.trackers.pathfinder.taxi[9414]
		isNil(baseline[24])
		eq(NS.Pathfinder.tracker.skipped.NO_CHARKEY > 0, true)
		comes()
		eq(baseline[24], true)
		eq(#AzerothPrestigeCharDB.ledger, 1)
		eq(AzerothPrestigeCharDB.ledger[1].k, "node:24")
	end)

	it("Delver: a kill seen late from the lockout", function()
		boot{ late = NONE, features = { delver = true },
			char = { schema = 2, trackers = { delver = { enc = { e = 90011, i = 90001, d = 1, a = 1767311900, afk = 0, g = 5,
				raid = false, bl = 30 } } } },
			setup = function(M)
				M.EnterInstance{ instanceID = 90001, difficultyID = 1, maxPlayers = 5, instanceType = "party" }
				M.lockouts[1] = { instanceID = 90001, lockoutID = 777, difficultyID = 1, done = { [90011] = true } }
			end }
		truthy(AzerothPrestigeCharDB.trackers.delver.enc, "the open encounter is kept")
		eq(#AzerothPrestigeCharDB.ledger, 0)
		comes()
		isNil(AzerothPrestigeCharDB.trackers.delver.enc)
		truthy(AzerothPrestigeCharDB.oneTime["DEL_FIRST_KILL:enc:90011"])
	end)

	it("Backfill: the import of the first start waits, and no source is marked done", function()
		boot{ late = NONE, features = { adventurer = true, backfill = true },
			setup = function(M)
				M.completed[812] = true
				M.questData[812] = { l = 30 }
			end }
		Mock.Advance(30)
		deepEq(NS.Backfill:Status().done, {})
		eq(#AzerothPrestigeCharDB.ledger, 0)
		comes()
		Mock.Advance(20)
		truthy(NS.Backfill:Status().done.quests)
		eq(AzerothPrestigeCharDB.oneTime["ADV_QUEST:q:812"] ~= nil, true)
	end)
end)
