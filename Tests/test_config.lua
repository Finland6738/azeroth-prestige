-- Core/Config/ (M1.5, M2.11): the two SavedVariables, schema 2, defaults, validation, migrations, read-only mode, the
-- character key and myChars (SPEC-01 §9.7.8, SPEC-04 §10.1, §10.2, §10.6, SPEC-02 §8.5). New in Azeroth Prestige; the
-- cases follow Azeroth Accord's Tests/test_config.lua (same owner, GPL-3.0, ADR 0013).
-- Saved data goes on the fake disk in before_boot (Mock.SetSavedVariables): the harness restores it before
-- ADDON_LOADED, as the client does. Mock.Reload() is a /reload, Mock.Relog() a logout and a login.
local KEY, GUID = "Testchar-TestRealm", "Player-1-0000A001"

local function C() return NS.Config end
local function issuesText() return table.concat(C().issues, "\n") end
local function output() return table.concat(Mock.PlainOutput(), "\n") end

-- Load again with a listener of CONFIG_LOADED; returns Load's result and the readOnly argument of the event.
local function reload()
	local seen
	local fn = function(readOnly) seen = readOnly end
	NS.Bus:On("CONFIG_LOADED", fn)
	local ok = C():Load()
	NS.Bus:Off("CONFIG_LOADED", fn)
	return ok, seen
end

describe("a fresh install", function()
	it("creates both variables with schema 2 and every default, without problems", function()
		eq(AzerothPrestigeDB.schema, 2)
		eq(AzerothPrestigeCharDB.schema, 2)
		eq(C().SCHEMA, 2)
		eq(C().issueCount, 0)
		deepEq(C().issues, {})
		falsy(C():IsReadOnly())
		deepEq(AzerothPrestigeDB.settings, { minimap = {} }, "only LibDBIcon's own table of the minimap button")
		local char = AzerothPrestigeCharDB
		eq(char.rv, 1)
		deepEq(char.points, { VAN = 0, DEL = 0, PAT = 0, ADV = 0, DIP = 0, ART = 0, MER = 0, STE = 0 })
		deepEq(char.peak, { VAN = 1, DEL = 1, PAT = 1, ADV = 1, DIP = 1, ART = 1, MER = 1, STE = 1, GP = 1 })
		deepEq(char.ledger, {})
		deepEq(char.compact, {})
		deepEq(char.oneTime, {})
		deepEq(char.boost, { spans = {}, quests = {}, reps = {} })
		deepEq(char.bad, {})
		deepEq(char.settings, {})
	end)

	it("works on the saved tables themselves, and the defaults are copies", function()
		eq(C():Account(), AzerothPrestigeDB)
		eq(C():Char(), AzerothPrestigeCharDB)
		ne(AzerothPrestigeCharDB.points, C().defaults.char.points)
		AzerothPrestigeCharDB.points.DEL = 5
		eq(C().defaults.char.points.DEL, 0)
	end)

	it("registers the character at login: charKey, GUID, createdAt and the myChars entry", function()
		local now = GetServerTime()
		eq(AzerothPrestigeCharDB.charKey, KEY)
		eq(AzerothPrestigeCharDB.guid, GUID)
		eq(AzerothPrestigeCharDB.createdAt, now)
		deepEq(AzerothPrestigeDB.myChars, { [KEY] = { guid = GUID, firstSeen = now, lastSeen = now, publicAlt = false } })
		eq(C():MyCharKey(), KEY)
	end)

	it("stays quiet: nothing printed, nothing logged above debug", function()
		eq(#Mock.output, 0)
		eq(NS.Log.Counts().warn, 0)
		eq(NS.Log.Counts().error, 0)
	end)

	it("emits CONFIG_LOADED(false), and a second Load changes nothing", function()
		local ok, readOnly = reload()
		truthy(ok)
		eq(readOnly, false)
		eq(C().issueCount, 0)
		eq(C():Account(), AzerothPrestigeDB)
	end)

	it("treats an empty table like a missing one", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeDB = {}, AzerothPrestigeCharDB = {} } end)
		eq(C().issueCount, 0)
		eq(AzerothPrestigeDB.schema, 2)
		eq(AzerothPrestigeCharDB.schema, 2)
	end)

	it("replaces a variable that is not a table, with a problem noted", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeDB = "garbage", AzerothPrestigeCharDB = 7 } end)
		eq(type(AzerothPrestigeDB), "table")
		eq(AzerothPrestigeCharDB.schema, 2)
		contains(issuesText(), "AzerothPrestigeDB: not a table (string), replaced by the defaults")
		contains(issuesText(), "AzerothPrestigeCharDB: not a table (number), replaced by the defaults")
		falsy(C():IsReadOnly())
	end)
end)

describe("/reload", function()
	it("keeps what the session wrote and finds nothing to fix", function()
		-- A whole event: the login recomputes it (Domain/Ledger.lua, M1.8), and the chain gives the same 55.
		local ev = { id = "9f3a0c1d2b4e5f60", t = GetServerTime(), r = "DEL_BOSS", k = "enc:1234",
			c = { l = 55, pl = 55, gmx = 55 }, pp = 55, rv = 1, tl = 1 }
		AzerothPrestigeCharDB.ledger[1] = ev
		AzerothPrestigeCharDB.points.DEL = 55
		AzerothPrestigeCharDB.oneTime["PAT_FLIGHT:node:23"] = GetServerTime()
		Mock.Reload()
		eq(C().issueCount, 0)
		deepEq(AzerothPrestigeCharDB.ledger, { ev })
		eq(AzerothPrestigeCharDB.points.DEL, 55)
		notNil(AzerothPrestigeCharDB.oneTime["PAT_FLIGHT:node:23"])
		eq(C():Char(), AzerothPrestigeCharDB)
	end)

	it("is idempotent: a second /reload saves exactly the same text", function()
		Mock.Reload()
		local first = Mock.savedText
		Mock.Reload()
		deepEq(Mock.savedText, first)
	end)

	it("keeps createdAt and firstSeen, and moves lastSeen", function()
		local start = GetServerTime()
		Mock.Advance(120)
		local later = GetServerTime()
		truthy(later > start)
		Mock.Reload()
		eq(AzerothPrestigeCharDB.createdAt, start)
		eq(AzerothPrestigeDB.myChars[KEY].firstSeen, start)
		eq(AzerothPrestigeDB.myChars[KEY].lastSeen, later)
	end)
end)

describe("an older schema (fake 0, Tests/fixtures/*_schema_0.lua)", function()
	before_boot(function(M)
		M.SetSavedVariables{ AzerothPrestigeDB = T.fixture("account_schema_0"),
			AzerothPrestigeCharDB = T.fixture("char_schema_0") }
	end)

	it("migrates both variables to schema 2 in the same tables, not read-only", function()
		eq(AzerothPrestigeDB.schema, 2)
		eq(AzerothPrestigeCharDB.schema, 2)
		eq(C().found.account, 0)
		eq(C().found.char, 0)
		falsy(C():IsReadOnly())
		eq(C():Account(), AzerothPrestigeDB)
		eq(C():Char(), AzerothPrestigeCharDB)
		contains(issuesText(), "AzerothPrestigeDB: no schema, treated as 0")
		contains(issuesText(), "AzerothPrestigeCharDB: no schema, treated as 0")
	end)

	it("keeps every value: points, peaks, settings, the characters already known", function()
		local char = AzerothPrestigeCharDB
		-- The recompute at login (M1.8) scores the PAT_FLIGHT event again (60, not the 15 saved), and keeps ADV at 40
		-- although no event explains it: points never go down (SPEC-04 §10.6 point 6). Step 2 moves the peaks to the
		-- ladder of 104 steps: DEL 3 (Wood II, 210) becomes 4 (Wood I, 310), the Global peak GP 2 keeps its step.
		deepEq(char.points, { VAN = 0, DEL = 120, PAT = 60, ADV = 40, DIP = 0, ART = 0, MER = 0, STE = 0 })
		eq(char.peak.DEL, 4)
		eq(char.peak.GP, 2)
		eq(char.createdAt, 1764000000, "createdAt is never changed")
		eq(AzerothPrestigeDB.settings.kept, "yes")
		notNil(AzerothPrestigeDB.myChars["Oldmain-TestRealm"])
		eq(AzerothPrestigeDB.myChars["Oldalt-TestRealm"].publicAlt, false, "a missing publicAlt gets its default")
		notNil(AzerothPrestigeDB.myChars[KEY], "and the character playing is added")
	end)

	it("sets the broken event aside in bad, keeps the others in order", function()
		local char = AzerothPrestigeCharDB
		eq(#char.ledger, 2)
		eq(char.ledger[1].r, "DEL_BOSS")
		eq(char.ledger[2].r, "PAT_FLIGHT")
		eq(#char.bad, 1)
		eq(char.bad[1].why, "BAD_RULE")
		eq(char.bad[1].from, "ledger")
		eq(char.bad[1].e.id, "a1c07e9b33d21f08")
		contains(issuesText(), "char.ledger: 1 broken event(s) set aside in char.bad")
	end)

	it("never frees a one-time key: a bad time becomes 0", function()
		eq(AzerothPrestigeCharDB.oneTime["PAT_FLIGHT:node:23"], 1764207200)
		eq(AzerothPrestigeCharDB.oneTime["PAT_FLIGHT:node:24"], 0)
		deepEq(AzerothPrestigeCharDB.compact["DEL_BOSS:enc:1200"], { n = 2, pp = 65, pv = 0, t1 = 1763000000, t2 = 1763100000 })
	end)

	it("after a /reload the data is schema 2 and nothing more is found", function()
		Mock.Reload()
		eq(C().issueCount, 0)
		eq(C().found.char, 2)
		eq(AzerothPrestigeCharDB.peak.DEL, 4, "the peaks are moved once")
		eq(#AzerothPrestigeCharDB.bad, 1)
	end)
end)

describe("the ladder of 35 ranks (schema 1 -> 2, M2.11, Tests/fixtures/char_schema_1.lua)", function()
	before_boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = T.fixture("char_schema_1") } end)

	-- The ladder of v0.1.0 as its formula gave it (88 steps, +6%); the current one is NS.Ladder (M2.12).
	local function oldThreshold(step)
		return math.floor(100 * ((1.06 ^ (step - 1) - 1) / 0.06) / 10 + 0.5) * 10
	end

	it("migrates the character variable to schema 2, not read-only, with no problem", function()
		eq(AzerothPrestigeCharDB.schema, 2)
		eq(C().found.char, 1)
		falsy(C():IsReadOnly())
		eq(C().issueCount, 0)
		eq(C():Char(), AzerothPrestigeCharDB)
	end)

	it("moves every peak to the new ladder, never lower: Silver IV stays Silver IV, the old top is Orichalcum IV", function()
		deepEq(AzerothPrestigeCharDB.peak,
			{ VAN = 1, DEL = 33, PAT = 94, ADV = 15, DIP = 2, ART = 33, MER = 1, STE = 1, GP = 69 })
		eq(C().PEAK_MAP_2[88], 93, "the old Dragonite I becomes Orichalcum IV...")
		eq(NS.Ladder.StepOf(300000), 94, "...and the login raises it to the rank of the 300 000 PP, Orichalcum III")
		local old = T.fixture("char_schema_1").peak
		for k, v in pairs(old) do truthy(AzerothPrestigeCharDB.peak[k] >= v, k) end
		eq(select(3, NS.Ladder.StepInfo(AzerothPrestigeCharDB.peak.DEL)), "SILVER")
		eq(select(2, NS.Ladder.StepInfo(AzerothPrestigeCharDB.peak.DEL)), 1, "division IV")
		eq(select(3, NS.Ladder.StepInfo(AzerothPrestigeCharDB.peak.PAT)), "ORICHALCUM")
		truthy(NS.Ladder.Threshold(93) >= 263460, "Orichalcum IV asks at least the old Dragonite I")
	end)

	it("the recompute at login gives the same points, and lowers nothing", function()
		deepEq(AzerothPrestigeCharDB.points, T.fixture("char_schema_1").points)
		deepEq(NS.Ledger.lowered, {})
		eq(AzerothPrestigeCharDB.ledger[1].pp, 55, "the recent boss is scored again to the same 55")
		eq(#AzerothPrestigeCharDB.bad, 0)
		notNil(AzerothPrestigeCharDB.oneTime["PAT_FLIGHT:node:23"])
	end)

	it("a peak above the rank of the points stays: 7 000 PP is Steel I, the peak keeps Silver IV", function()
		eq(NS.Ladder.StepOf(7000), 32)
		eq(AzerothPrestigeCharDB.peak.DEL, 33)
		local gp, n = NS.Ledger:GP()
		eq(n, 1, "only PAT counts at the new Silver IV (7 270): DEL and ART at 7 000 and 6 850 no longer do")
		eq(gp, math.floor(315950 * 21 / 20))
		eq(NS.Ladder.StepOf(gp, true), 63, "x 8 since M2.12")
		eq(AzerothPrestigeCharDB.peak.GP, 69, "the Global peak is never lowered")
	end)

	it("after a /reload nothing moves again", function()
		local peak = C().Copy(AzerothPrestigeCharDB.peak)
		Mock.Reload()
		eq(C().found.char, 2)
		eq(C().issueCount, 0)
		deepEq(AzerothPrestigeCharDB.peak, peak)
		deepEq(AzerothPrestigeCharDB.points, T.fixture("char_schema_1").points)
	end)

	it("PEAK_MAP_2 is the lowest new step whose threshold is at least the old one, never a lower index", function()
		local map = C().PEAK_MAP_2
		eq(#map, 88)
		for old = 1, 88 do
			local want = NS.Ladder.STEPS
			for step = 1, NS.Ladder.STEPS do
				if NS.Ladder.Threshold(step) >= oldThreshold(old) then want = step; break end
			end
			eq(map[old], math.max(want, old), "old step " .. old)
			truthy(map[old] >= old, "never a lower index, old step " .. old)
			truthy(NS.Ladder.Threshold(map[old]) >= oldThreshold(old), "old step " .. old)
			truthy(NS.Ladder.Threshold(old, true) >= oldThreshold(old) * 4, "the Global step keeps its index, " .. old)
			if old > 1 then truthy(map[old] >= map[old - 1], "in order, old step " .. old) end
		end
		eq(oldThreshold(88), 263460, "the old Dragonite I")
		eq(map[88], 93, "Orichalcum IV, 266 400")
		eq(map[29], 33, "the old Silver IV is the new Silver IV")
	end)

	it("step 2 is pure and idempotent, and keeps what is not a whole step 1..88 for the validation", function()
		local db = T.fixture("char_schema_1")
		db.peak.MER = 2.5
		db.peak.STE = 200
		db.peak.VAN = "x"
		C().migrations.char[2](db, 0)
		eq(db.schema, 2)
		eq(db.peak.MER, 4, "2.5 is rounded up to the old step 3, Wood II, then moved")
		eq(db.peak.STE, 200, "Sanitize clamps it")
		eq(db.peak.VAN, "x", "Sanitize resets it")
		eq(db.peak.DEL, 33)
		local once = C().Copy(db)
		C().migrations.char[2](db, 0)
		deepEq(db, once)
		local account = T.fixture("account_schema_0")
		local copy = C().Copy(account)
		C().migrations.account[2](account, 0)
		deepEq(account, copy, "nothing to move in the account variable")
		local nopeak = { schema = 1 }
		C().migrations.char[2](nopeak, 0)
		deepEq(nopeak, { schema = 2 })
	end)
end)

describe("the ladder paced in years (Q31 schema 2 -> M2.12, Tests/fixtures/char_schema_2_q31.lua)", function()
	before_boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = T.fixture("char_schema_2_q31") } end)

	-- The Q31 ladder of M2.11 as its formula gave it (104 steps, +4.8%, Global x 4).
	local function q31(step)
		return math.floor(100 * ((1.048 ^ (step - 1) - 1) / 0.048) / 10 + 0.5) * 10
	end

	it("loads the Q31 character as it is: schema 2, not read-only, no problem", function()
		eq(AzerothPrestigeCharDB.schema, 2)
		eq(C().found.char, 2)
		falsy(C():IsReadOnly())
		eq(C().issueCount, 0)
	end)

	it("keeps every peak and the same points: no peak goes down", function()
		local fixture = T.fixture("char_schema_2_q31")
		deepEq(AzerothPrestigeCharDB.peak, fixture.peak)
		deepEq(AzerothPrestigeCharDB.points, fixture.points)
		deepEq(NS.Ledger.lowered, {})
		eq(AzerothPrestigeCharDB.peak.PAT, 104, "Dragonite I stays, above the 300 000 PP of Orichalcum III")
		eq(AzerothPrestigeCharDB.peak.GP, 81)
	end)

	it("needs no step because every step of M2.12 asks at least what it asked under Q31, Global included", function()
		for step = 1, NS.Ladder.STEPS do
			truthy(NS.Ladder.Threshold(step) >= q31(step), "step " .. step)
			truthy(NS.Ladder.Threshold(step, true) >= q31(step) * 4, "Global step " .. step)
		end
		eq(C().SCHEMA, 2)
	end)

	it("after a /reload nothing moves", function()
		local peak = C().Copy(AzerothPrestigeCharDB.peak)
		Mock.Reload()
		eq(C().issueCount, 0)
		deepEq(AzerothPrestigeCharDB.peak, peak)
		deepEq(AzerothPrestigeCharDB.points, T.fixture("char_schema_2_q31").points)
	end)
end)

describe("a damaged schema", function()
	for _, value in ipairs({ "one", -1, 1.5 }) do
		it("treats schema " .. tostring(value) .. " as 0, with a problem", function()
			T.boot(function(M)
				M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = value, points = { DEL = 9 } } }
			end)
			eq(AzerothPrestigeCharDB.schema, 2)
			eq(C().found.char, 0)
			contains(issuesText(), "AzerothPrestigeCharDB: damaged schema, treated as 0")
			eq(AzerothPrestigeCharDB.points.DEL, 9)
			falsy(C():IsReadOnly())
		end)
	end

	for _, value in ipairs({ "2", -1, 1.5 }) do
		it("does not move the peaks again with schema " .. tostring(value) .. " (issue 92)", function()
			local points = { DEL = NS.Ladder.Threshold(3) }
			T.boot(function(M)
				M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = value, points = points, peak = { DEL = 3, PAT = 50, GP = 2 } } }
			end)
			for _ = 1, 2 do
				eq(AzerothPrestigeCharDB.schema, 2)
				eq(AzerothPrestigeCharDB.peak.DEL, 3)
				eq(AzerothPrestigeCharDB.peak.PAT, 50)
				eq(AzerothPrestigeCharDB.peak.GP, 2)
				eq(AzerothPrestigeCharDB.points.DEL, points.DEL)
				falsy(C():IsReadOnly())
				if C().found.char == 0 then contains(issuesText(), "AzerothPrestigeCharDB: damaged schema, treated as 0") end
				Mock.Reload()
			end
			eq(C().issueCount, 0, "the second load finds nothing to do")
		end)
	end

	it("the recompute at login still raises a peak that the points have passed", function()
		local points = { DEL = NS.Ladder.Threshold(9) }
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = "2", points = points, peak = { DEL = 3 } } }
		end)
		eq(AzerothPrestigeCharDB.peak.DEL, 9)
	end)

	it("data with no schema at all is old data: its peaks move to the new ladder", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { points = { DEL = 9 }, peak = { DEL = 3 } } } end)
		eq(AzerothPrestigeCharDB.peak.DEL, C().PEAK_MAP_2[3])
	end)
end)

describe("events of the future in the saved ledger (issue 99)", function()
	local function load(ahead)
		local now = GetServerTime()
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 2, ledger = {
				{ id = "00000000000000a1", t = now + ahead, r = "DEL_BOSS", k = "enc:1", c = { l = 60, pl = 60, gmx = 60 }, pp = 60, rv = 1, tl = 1 },
			}, points = { DEL = 60 } } }
		end)
		return now + ahead
	end

	it("more than a day ahead: kept as it is, with a line in the report, at every load", function()
		local t = load(20 * 86400)
		for _ = 1, 2 do
			eq(#AzerothPrestigeCharDB.ledger, 1)
			eq(AzerothPrestigeCharDB.ledger[1].t, t)
			eq(AzerothPrestigeCharDB.points.DEL, 60)
			eq(#AzerothPrestigeCharDB.bad, 0)
			eq(C().issueCount, 1)
			contains(issuesText(), "char.ledger: 1 event(s) more than a day in the future, kept")
			Mock.Reload()
		end
	end)

	it("a few seconds ahead: a clock that drifts, nothing to say", function()
		load(30)
		eq(#AzerothPrestigeCharDB.ledger, 1)
		eq(C().issueCount, 0)
	end)
end)

describe("a newer schema (fake 99)", function()
	local ACCOUNT = { schema = 99, myChars = { ["Other-TestRealm"] = { guid = "Player-1-0000C001" } },
		futureThing = { a = 1 } }
	local CHAR = { schema = 99, points = { DEL = "a new shape" }, ledger = { { newer = true } } }
	before_boot(function(M)
		M.world.afterLoad = function(ns) ns.Log.echo = false end
		M.SetSavedVariables{ AzerothPrestigeDB = ACCOUNT, AzerothPrestigeCharDB = CHAR }
	end)

	it("goes read-only on both variables and works on copies", function()
		truthy(C():IsReadOnly())
		truthy(C():IsReadOnly("account"))
		truthy(C():IsReadOnly("char"))
		eq(C().readOnly.char, "NEWER_SCHEMA")
		ne(C():Account(), AzerothPrestigeDB)
		ne(C():Char(), AzerothPrestigeCharDB)
		contains(issuesText(), "AzerothPrestigeDB: schema 99 is newer than 2, read-only")
	end)

	it("never touches the saved tables, not even the login registration", function()
		deepEq(AzerothPrestigeDB, ACCOUNT)
		deepEq(AzerothPrestigeCharDB, CHAR)
		notNil(C():Account().myChars[KEY], "the copy knows the character for this session")
		truthy(C():IsMyChar(KEY))
	end)

	it("saves back exactly the text it found, /reload after /reload", function()
		local account = Mock.world.disk.account.AzerothPrestigeDB
		Mock.Reload()
		eq(Mock.world.disk.account.AzerothPrestigeDB, account)
		Mock.Reload()
		eq(Mock.world.disk.account.AzerothPrestigeDB, account)
		deepEq(AzerothPrestigeCharDB, CHAR)
	end)

	it("refuses writes with READONLY", function()
		C().rules["char.settings.test"] = { type = "boolean" }
		local ok, why = C():Set("char.settings.test", true)
		falsy(ok)
		eq(why, "READONLY")
		C().rules["char.settings.test"] = nil
	end)

	it("warns the player once per session, in their language", function()
		contains(output(), "Azeroth Prestige: Your saved data comes from a newer version of Azeroth Prestige")
		contains(output(), "until you update the addon")
		eq(#Mock.output, 1, "one line for the two variables")
		Mock.ClearOutput()
		falsy(C():WarnReadOnly())
		NS.addon:OnEnable()
		falsy(output():find("newer version", 1, true))
	end)

	it("says which variable and why in the debug lines", function()
		local text = table.concat(C():DebugLines(), "\n")
		contains(text, "AzerothPrestigeDB: schema found 99, current 2")
		contains(text, "READ-ONLY (newer schema), never rewritten")
	end)

	it("emits CONFIG_LOADED(true)", function()
		local _, readOnly = reload()
		eq(readOnly, true)
	end)
end)

describe("only the character variable newer", function()
	before_boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } } end)

	it("keeps the account writable", function()
		truthy(C():IsReadOnly("char"))
		falsy(C():IsReadOnly("account"))
		truthy(C():IsReadOnly())
		notNil(AzerothPrestigeDB.myChars[KEY], "the account variable registers the character")
		eq(AzerothPrestigeCharDB.schema, 99)
		isNil(AzerothPrestigeCharDB.charKey, "the character variable is not written")
	end)
end)

describe("the migration runner", function()
	-- A step 3 for the test: Config.SCHEMA moves to 3 and Load runs again on the schema 2 data; the other scope gets a
	-- step that changes nothing.
	local function withStep(scope, step)
		C().SCHEMA = 3
		C().migrations.account[3] = function() end
		C().migrations.char[3] = function() end
		C().migrations[scope][3] = step
		return reload()
	end

	it("runs a step on a copy and puts the result back into the same table", function()
		local saved = AzerothPrestigeCharDB
		local ran = 0
		withStep("char", function(db, now)
			ran = ran + 1
			ne(db, saved, "the step works on a copy")
			eq(now, GetServerTime(), "the time is an argument")
			db.settings.moved = true
		end)
		eq(ran, 1)
		eq(AzerothPrestigeCharDB, saved)
		eq(AzerothPrestigeCharDB.schema, 3)
		eq(AzerothPrestigeCharDB.settings.moved, true)
		falsy(C():IsReadOnly())
	end)

	it("leaves the original intact and goes read-only when a step fails", function()
		AzerothPrestigeCharDB.points.DEL = 30
		local before = C().Copy(AzerothPrestigeCharDB)
		local _, readOnly = withStep("char", function(db) db.points.DEL = 99; error("boom") end)
		eq(readOnly, true)
		eq(C().readOnly.char, "MIGRATION_FAILED")
		deepEq(AzerothPrestigeCharDB, before)
		eq(C():Char().points.DEL, 30, "the working copy is the unmigrated data")
		contains(issuesText(), "AzerothPrestigeCharDB: migration step 3 failed")
		falsy(C():IsReadOnly("account"))
	end)

	it("refuses a step that lowers points, peaks or one-time keys", function()
		AzerothPrestigeCharDB.points.DEL = 30
		AzerothPrestigeCharDB.oneTime["PAT_FLIGHT:node:23"] = 1
		withStep("char", function(db) db.points.DEL = 10 end)
		eq(C().readOnly.char, "MIGRATION_FAILED")
		eq(AzerothPrestigeCharDB.points.DEL, 30)
		contains(issuesText(), "it lowered points.DEL")
		withStep("char", function(db) db.oneTime = {} end)
		contains(issuesText(), "it lowered oneTime")
		withStep("char", function(db) db.peak.GP = 0 end)
		contains(issuesText(), "it lowered peak.GP")
	end)

	it("needs every step: a missing one means read-only", function()
		withStep("account", nil)
		eq(C().readOnly.account, "MIGRATION_FAILED")
		contains(issuesText(), "step 3 is missing")
		eq(AzerothPrestigeDB.schema, 2)
	end)

	it("has a pure, idempotent step 1 for both scopes", function()
		for _, scope in ipairs({ "account", "char" }) do
			local db = T.fixture(scope .. "_schema_0")
			local copy = C().Copy(db)
			C().migrations[scope][1](db, 0)
			C().migrations[scope][1](db, 0)
			deepEq(db, copy, scope)
		end
	end)
end)

describe("validation", function()
	it("resets values of the wrong type and clamps numbers out of range", function()
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, rv = 0, settings = 5,
				points = { DEL = "lots", ADV = 12.7, PAT = -3 }, peak = { DEL = 200, GP = 0.5 } } }
		end)
		local char = AzerothPrestigeCharDB
		eq(char.rv, 1)
		deepEq(char.settings, {})
		eq(char.points.DEL, 0)
		eq(char.points.ADV, 12, "a fraction is floored, not reset")
		eq(char.points.PAT, 0)
		eq(char.peak.DEL, 104)
		eq(char.peak.GP, 1, "step 2 rounds 0.5 up to step 1, never lower")
		contains(issuesText(), "char.points.DEL: reset (expected number, got string)")
		contains(issuesText(), "char.peak.DEL: clamped (above 104)")
	end)

	it("sets a data table of the wrong type aside in bad before resetting it", function()
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, ledger = "x", boost = { spans = 3 } } }
		end)
		local char = AzerothPrestigeCharDB
		deepEq(char.ledger, {})
		deepEq(char.boost.spans, {})
		eq(#char.bad, 2)
		local from = { char.bad[1].from, char.bad[2].from }
		table.sort(from)
		deepEq(from, { "char.boost.spans", "char.ledger" })
	end)

	it("closes gaps in the ledger and sets aside entries that are not in the list", function()
		local ev = function(id) return { id = id, t = 1764200000, r = "DEL_BOSS" } end
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1,
				ledger = { [1] = ev("a"), [3] = ev("b"), [5] = ev("c"), x = ev("d") } } }
		end)
		local ledger = AzerothPrestigeCharDB.ledger
		deepEq({ #ledger, ledger[1].id, ledger[2].id, ledger[3].id }, { 3, "a", "b", "c" })
		eq(AzerothPrestigeCharDB.bad[1].why, "BAD_INDEX")
	end)

	it("keeps at most 100 entries in bad, dropping the oldest", function()
		local bad = {}
		for i = 1, 105 do bad[i] = { why = "BAD_ID", at = i } end
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, bad = bad, ledger = { { t = 1 } } } }
		end)
		local kept = AzerothPrestigeCharDB.bad
		eq(#kept, 100)
		eq(kept[1].at, 7, "106 entries with the new one: the 6 oldest go")
		eq(kept[100].why, "BAD_ID")
		eq(kept[100].from, "ledger", "the newest entry is the one set aside at this load")
	end)

	-- More than MAX_ISSUES problems: every field and every setting that is not a table, with a table in its place.
	local function manyProblems()
		local saved = { account = { schema = 2, settings = {} }, char = { schema = 2, points = {}, peak = {}, settings = {} } }
		local n = 0
		for path, rule in pairs(C().rules) do
			if rule.type ~= "table" and not path:find("%.schema$") then
				local parts, node = NS.Values.PathParts(path), saved
				for i = 1, #parts - 1 do node = NS.Values.Subtable(node, parts[i]) end
				node[parts[#parts]] = {}
				n = n + 1
			end
		end
		return saved, n
	end

	it("keeps the notes of the first 50 problems and counts them all (MAX_ISSUES)", function()
		local saved, n = manyProblems()
		truthy(n > 51, "the data has more problems than notes: " .. n)
		AzerothPrestigeDB, AzerothPrestigeCharDB = C().Copy(saved.account), C().Copy(saved.char)
		C().MAX_ISSUES = 1000
		falsy(C():Load())
		local all = C().issues
		eq(#all, n, "a note for each")
		C().MAX_ISSUES = 50
		AzerothPrestigeDB, AzerothPrestigeCharDB = C().Copy(saved.account), C().Copy(saved.char)
		falsy(C():Load())
		eq(#C().issues, 50)
		eq(C().issueCount, n, "the others are counted")
		for i = 1, 50 do eq(C().issues[i], all[i], "note " .. i) end
		local lines = C():DebugLines()
		contains(lines, ("Saved data: %d problem(s) fixed or noted:"):format(n))
		eq(lines[#lines], "  ...", "the report shows the first 15")
		eq(lines[#lines - 1], "  " .. all[15])
	end)

	it("notes the problem number 50 and not the number 51", function()
		C().issues, C().issueCount = {}, 0
		for i = 1, 51 do C().Issue("problem " .. i) end
		eq(C().issues[50], "problem 50")
		isNil(C().issues[51])
		eq(C().issueCount, 51)
	end)

	it("clamps a creation time in the future to now", function()
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, createdAt = 4000000000 } }
		end)
		eq(AzerothPrestigeCharDB.createdAt, GetServerTime())
		contains(issuesText(), "char.createdAt: future time clamped")
	end)

	it("repairs myChars entries and drops keys that cannot be a character", function()
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeDB = { schema = 1, myChars = {
				["Broken-TestRealm"] = true,
				["Odd-TestRealm"] = { guid = 5, firstSeen = "x", lastSeen = 4000000000, publicAlt = "no" },
				[42] = { guid = "Player-1-0000D001" } } } }
		end)
		local m = AzerothPrestigeDB.myChars
		deepEq(m["Broken-TestRealm"], { firstSeen = 0, lastSeen = 0, publicAlt = false })
		deepEq(m["Odd-TestRealm"], { firstSeen = 0, lastSeen = GetServerTime(), publicAlt = false })
		isNil(m[42])
		contains(issuesText(), "account.myChars: 2 entry(ies) repaired")
		falsy(issuesText():find("Broken", 1, true), "the issues hold no character name")
	end)

	it("validates a ledger event (Config.ValidateEvent)", function()
		local V = C().ValidateEvent
		local good = { id = "9f3a0c1d2b4e5f60", t = 1764200000, r = "DEL_BOSS", k = "enc:1", c = { pl = 5 }, pp = 3,
			rv = 1, tl = 0, src = "SIM" }
		truthy(V(good))
		local function why(change)
			local ev = C().Copy(good)
			for k, v in pairs(change) do ev[k] = v end
			return select(2, V(ev))
		end
		eq(select(2, V("x")), "NOT_TABLE")
		eq(why({ id = "" }), "BAD_ID")
		eq(why({ r = 5 }), "BAD_RULE")
		eq(why({ t = -1 }), "BAD_TIME")
		eq(why({ t = 1.5 }), "BAD_TIME")
		eq(why({ k = {} }), "BAD_KEY")
		eq(why({ c = "x" }), "BAD_CONTEXT")
		eq(why({ pp = -1 }), "BAD_POINTS")
		eq(why({ rv = 0 }), "BAD_RULESET")
		eq(why({ tl = 4 }), "BAD_TRUST")
		eq(why({ why = 3 }), "BAD_FIELD")
	end)
end)

describe("Get and Set", function()
	it("reads by path", function()
		eq(C():Get("char.points.DEL"), 0)
		eq(C():Get("account.schema"), 2)
		isNil(C():Get("char.nothing.here"))
		isNil(C():Get(nil))
	end)

	it("has the settings of the badges on the frames of the game and in the chat (M4.9, M4.10): defaults, limits and nothing saved", function()
		local function get(key) return C():Setting("badge." .. key) end
		local function set(key, value) return (C():Set("account.settings.badge." .. key, value)) end
		for _, surface in ipairs({ "plates", "target", "group", "chat" }) do eq(get("show." .. surface), true, surface) end
		eq(get("size"), 1)
		eq(get("position"), "above")
		eq(get("opacity"), 1)
		isNil(AzerothPrestigeDB.settings.badge)
		for _, case in ipairs({ { "show.plates", "yes" }, { "show.chat", "no" }, { "show.raid", true }, { "size", 0.5 }, { "size", 2 }, { "size", "1" },
			{ "position", "below" }, { "opacity", 0.1 }, { "opacity", 1.1 } }) do
			falsy(set(case[1], case[2]), case[1] .. " = " .. tostring(case[2]))
		end
		truthy(set("show.group", false))
		truthy(set("show.chat", false))
		truthy(set("size", 1.75))
		truthy(set("position", "left"))
		truthy(set("opacity", 0.3))
		deepEq(AzerothPrestigeDB.settings.badge, { show = { group = false, chat = false }, size = 1.75, position = "left",
			opacity = 0.3 })
		eq(get("show.group"), false)
		eq(get("show.plates"), true)
	end)

	it("writes only settings that have a rule, and emits CONFIG_CHANGED", function()
		local changed = {}
		NS.Bus:On("CONFIG_CHANGED", function(path) changed[#changed + 1] = path end)
		eq(select(2, C():Set("char.points.DEL", 5)), "BAD_PATH", "data fields belong to their modules")
		eq(select(2, C():Set("char.settings.unknown", 1)), "BAD_PATH", "M1 has no setting")
		eq(select(2, C():Set("nowhere.settings.x", 1)), "BAD_PATH")
		eq(select(2, C():Set(42, 1)), "BAD_PATH")
		C().rules["account.settings.sound"] = { type = "boolean" }
		eq(select(2, C():Set("account.settings.sound", "yes")), "BAD_VALUE")
		eq(select(2, C():Set("account.settings.sound", Mock.SECRET)), "BAD_VALUE")
		truthy(C():Set("account.settings.sound", true))
		eq(AzerothPrestigeDB.settings.sound, true)
		deepEq(changed, { "account.settings.sound" })
		C().rules["account.settings.sound"] = nil
	end)
end)

describe("a value the client hides (secret)", function()
	it("is never stored as a setting", function()
		for _, case in ipairs({ { "animations", true }, { "cel.duration", 5 }, { "theme", "nebula" }, { "minimap", {} } }) do
			local before = C().Copy(AzerothPrestigeDB.settings)
			local ok, why = C():Set("account.settings." .. case[1], Mock.Secret(case[2]))
			falsy(ok, case[1])
			eq(why, "BAD_VALUE", case[1])
			deepEq(AzerothPrestigeDB.settings, before, case[1])
		end
	end)

	it("is never a part of a key, nor looked for among the account's characters", function()
		isNil(C().CharKey(Mock.Secret("Testchar"), "TestRealm"))
		isNil(C().CharKey("Testchar", Mock.Secret("TestRealm")))
		isNil(C().CharKey("Testchar", "Forever", Mock.Secret("Ashgrove")))
		-- the client refuses a secret as the key of a table, which the mock cannot do by itself
		setmetatable(AzerothPrestigeDB.myChars, { __index = function(_, key)
			if issecretvalue(key) then error("a secret value as the key of a table") end
		end })
		falsy(C():IsMyChar(Mock.Secret(KEY)))
		setmetatable(AzerothPrestigeDB.myChars, nil)
		truthy(C():IsMyChar(KEY))
	end)

	it("is not kept as the error of a load", function()
		C():LoadFailed(Mock.Secret("text"))
		eq(C().loadError, "an error of type string")
		contains(C():DebugLines()[1], "an error of type string")
	end)
end)

describe("the character key", function()
	it("is Name-NormalizedRealm (Config.CharKey)", function()
		local K = C().CharKey
		eq(K("Thrall", "Forever"), "Thrall-Forever")
		eq(K("Jaina", "Argent Dawn"), "Jaina-ArgentDawn")
		eq(K("Rexxar", "Azjol-Nerub"), "Rexxar-AzjolNerub")
		eq(K("Vol'jin", "Kel'Thuzad"), "Vol'jin-KelThuzad")
		isNil(K("", "Forever"))
		isNil(K("Thrall", " "))
		isNil(K("Thrall-Forever", "Forever"))
		isNil(K(nil, "Forever"))
		isNil(K("Thrall", Mock.SECRET))
		isNil(K(string.rep("a", 60), "Forever"))
	end)

	it("takes the surname of a WoW Forever character before the realm, which stays after the last hyphen", function()
		local K = C().CharKey
		eq(K("Thrall", "Forever", "Ashgrove"), "Thrall-Ashgrove-Forever")
		eq(K("Thrall", "Forever", ""), "Thrall-Forever", "an empty surname is none")
		eq(K("Thrall", "Forever", nil), "Thrall-Forever")
		isNil(K("Thrall", "Forever", "Winter mane"))
		isNil(K("Thrall", "Forever", "Winter-mane"))
		isNil(K("Thrall", "Forever", Mock.SECRET))
		isNil(K("Thrall", "Forever", 5))
	end)

	it("on WoW Forever, which gives no realm name, is Name-Surname-Forever, and the character registers", function()
		-- Seen in game on 2026-11-29: GetNormalizedRealmName() and GetRealmName() give "", UnitName a single word,
		-- UnitFullName the surname; every event was refused (NO_CHARKEY) before this key.
		Mock.Relog(60, function() Mock.player.realm = ""; Mock.player.surname = "Ashgrove" end)
		eq(NS.Compat.Player.Realm(), nil)
		eq(NS.Compat.Player.Surname(), "Ashgrove")
		eq(NS.Compat.Player.RealmKey(), "Forever")
		eq(C():MyCharKey(), "Testchar-Ashgrove-Forever")
		eq(AzerothPrestigeCharDB.charKey, "Testchar-Ashgrove-Forever")
		notNil(AzerothPrestigeDB.myChars["Testchar-Ashgrove-Forever"])
		falsy(issuesText():find("character key unknown at login", 1, true))
		truthy(NS.Ledger:Record("VAN_DUEL_WIN", "opp:Rival-Forever", { o = "Rival-Forever" }), "events are recorded")
	end)

	it("without a surname on a client without realms is Name-Forever, and never takes a surname with a realm", function()
		Mock.Relog(60, function() Mock.player.realm = ""; Mock.player.surname = nil end)
		eq(C():MyCharKey(), "Testchar-Forever")
		eq(NS.Compat.Player.Surname(), nil)
		Mock.player.realm, Mock.player.surname = "Test Realm", "Ashgrove"
		eq(NS.Compat.Player.Surname(), nil, "with a realm the second result of UnitFullName is the realm")
	end)

	it("falls back to the saved one when the client gives no name", function()
		Mock.Relog(60, function() Mock.player.name = "" end)
		isNil(AzerothPrestigeCharDB.charKey, "a new per-character slot, and no key from the client")
		local ok, why = C():RegisterCharacter(GetServerTime())
		falsy(ok)
		eq(why, "NO_CHARKEY")
		contains(issuesText(), "character key unknown at login")
		AzerothPrestigeCharDB.charKey = KEY
		truthy(C():RegisterCharacter(GetServerTime()))
		eq(C():MyCharKey(), KEY)
	end)

	it("refuses to register before Load", function()
		local db = C().db
		C().db = {}
		eq(select(2, C():RegisterCharacter(0)), "NOT_LOADED")
		C().db = db
	end)
end)

describe("the key of another player (M4.4)", function()
	before_boot(function(M) M.player.realm, M.player.surname = "", "Ashgrove" end)

	it("comes from a name with its surname, and from nothing else", function()
		local K = C().KeyOfName
		eq(K("Jaina-Stormrage"), "Jaina-Stormrage-Forever")
		eq(K("Jaina Stormrage"), "Jaina-Stormrage-Forever")
		for _, name in ipairs({ "Jaina", "", 7, "Ja|ina-Stormrage", ("J"):rep(200) }) do
			deepEq({ K(name) }, { nil, "NAME" })
		end
		deepEq({ K(nil) }, { nil, "NAME" })
		deepEq({ K(Mock.Secret("Jaina-Stormrage")) }, { nil, "SECRET" })
	end)

	it("has one of the two forms, and no colour or control character", function()
		local Is = C().IsCharKey
		truthy(Is("Jaina-Stormrage-Forever"))
		truthy(Is("Jaina-TestRealm"))
		for _, key in ipairs({ "", "Jaina", "Ja|ina-TestRealm", "Ja\nina-TestRealm", ("J"):rep(60) .. "-Realm", 7, false, {} }) do
			falsy(Is(key))
		end
		falsy(Is(nil))
		falsy(Is(Mock.Secret("Jaina-TestRealm")))
	end)
end)

describe("who the player is comes from azeroth-lib's Client (L.5, ADR 0021)", function()
	local GOOD = "Testchar-Ashgrove-Forever"

	-- WoW Forever; full: what stands in the place of UnitFullName; char: the saved data of the character
	local function boot(full, char)
		T.boot(function(M)
			M.player.realm, M.player.surname = "", "Ashgrove"
			M.SetSavedVariables{ AzerothPrestigeCharDB = char }
			if full then UnitFullName = full end
		end)
	end
	local UNREADABLE = {
		{ "secret", function() return "Testchar", Mock.SECRET end },
		{ "an error", function() error("broken") end },
	}

	for _, case in ipairs(UNREADABLE) do
		it("a surname that is " .. case[1] .. " is not a missing one: no poor key, and the saved one serves", function()
			boot(case[2])
			Mock.Advance(10)
			isNil(C():MyCharKey())
			eq(next(AzerothPrestigeDB.myChars), nil)
			UnitFullName = function() return "Testchar", "Ashgrove" end
			Mock.Advance(5.2)
			eq(C().myKey, GOOD)

			boot(case[2], { schema = 2, charKey = GOOD })
			Mock.Advance(10)
			eq(C():MyCharKey(), GOOD)
			eq(next(AzerothPrestigeDB.myChars), nil, "nothing is written while it is not known")
		end)
	end

	it("name and surname given in one text make the same key", function()
		boot(function() return "Testchar Ashgrove", nil end)
		UnitName = function() return "Testchar Ashgrove", nil end
		Mock.SetInstance(nil)
		eq(C().myKey, GOOD)
		eq(NS.Compat.Player.ShownName(), "Testchar Ashgrove")
	end)

	it("the library's own key is never saved", function()
		boot()
		eq(LibStub("AzerothLib-Client-1.0").PlayerKey(), "Testchar Ashgrove-")
		eq(AzerothPrestigeCharDB.charKey, GOOD)
		deepEq({ next(AzerothPrestigeDB.myChars) }, { GOOD, AzerothPrestigeDB.myChars[GOOD] })
		isNil(next(AzerothPrestigeDB.myChars, GOOD))
	end)

	-- SavedName and ShownName (azeroth-lib v0.7.0) against our own names. They are not used in their place because of the
	-- last four rows: a key that we refuse, or that the library does not give. When a row changes, read the ADR again.
	local LONG, LONGER = string.rep("a", 40), string.rep("b", 40)
	local NAMES = {   -- name, surname, realm, WoW Forever, our key, the library's
		{ "Testchar", "Ashgrove", "", true, GOOD, GOOD },
		{ "Éowyn", "Brúnhild", "", true, "Éowyn-Brúnhild-Forever", "Éowyn-Brúnhild-Forever" },
		{ "Vol'jin", "O'Brien", "", true, "Vol'jin-O'Brien-Forever", "Vol'jin-O'Brien-Forever" },
		{ "Testchar", nil, "", true, "Testchar-Forever", "Testchar-Forever" },
		{ "Testchar", nil, "Kel'Thuzad", false, "Testchar-KelThuzad", "Testchar-KelThuzad" },
		{ "Testchar", nil, "Azjol-Nerub", false, "Testchar-AzjolNerub", "Testchar-AzjolNerub" },
		{ "Testchar", "Winter mane", "", true, nil, "Testchar-Winter mane-Forever" },
		{ "Testchar", "Winter-mane", "", true, nil, "Testchar-Winter-mane-Forever" },
		{ LONG, LONGER, "", true, nil, LONG .. "-" .. LONGER .. "-Forever" },
		{ "Testchar", nil, "Test Realm", true, "Testchar-TestRealm", nil },
	}
	for i, row in ipairs(NAMES) do
		it("row " .. i .. ": our key next to the library's SavedName", function()
			T.boot(function(M)
				M.player.name, M.player.surname, M.player.realm = row[1], row[2], row[3]
				if not row[4] then WOW_PROJECT_ID = WOW_PROJECT_MAINLINE end
			end)
			Mock.Advance(6)
			local Lib = LibStub("AzerothLib-Client-1.0")
			eq(C():MyCharKey(), row[5])
			eq(AzerothPrestigeCharDB.charKey, row[5], "what is saved")
			eq((Lib.SavedName()), row[6])
			if row[3] == "" then eq((Lib.ShownName()), NS.Compat.Player.ShownName(), "on the screen") end
		end)
	end
end)

describe("the saved identity survives the load (L.3, issues 69 and 93)", function()
	local GOOD, POOR = "Testchar-Ashgrove-Forever", "Testchar-Forever"

	local function forever(M)
		M.player.realm, M.player.surname = "", "Ashgrove"
	end
	local function logForever() Mock.Relog(60, function() forever(Mock) end) end
	-- Since L.3b a poorer key no longer replaces a better saved one (ADR 0021, point 4; Tests/test_identity.lua): the wrong
	-- key of test 6 is the one an older version left in the saved data.
	local function olderVersionWrote(good, wrong)
		local m, now = AzerothPrestigeDB.myChars, GetServerTime()
		m[good].renamedTo = wrong
		m[wrong] = { guid = GUID, firstSeen = now, lastSeen = now, publicAlt = false }
		AzerothPrestigeCharDB.charKey = wrong
	end

	it("accepts Name-Realm and Name-Surname-Forever up to 64 characters, and nothing else", function()
		local rule = C().rules["char.charKey"]
		local function why(v) return C().Violation(rule, v) end
		isNil(why(KEY))
		isNil(why(POOR))
		isNil(why(GOOD))
		isNil(why(string.rep("a", 47) .. "-Ashgrove-Forever"), "64 characters")
		eq(why(string.rep("a", 48) .. "-Ashgrove-Forever"), "too long", "65 characters")
		for _, bad in ipairs({ "Testchar", "Testchar-Ash-Grove-Forever", "-Ashgrove-Forever", "Testchar--Forever",
				"Testchar-Ashgrove-", "-Forever", "Testchar-", "Testchar-Ashgrove-TestRealm" }) do
			eq(why(bad), "bad format", bad)
		end
	end)

	it("on WoW Forever keeps the saved key at a /reload, before the login writes it again", function()
		logForever()
		Mock.Reload()
		falsy(issuesText():find("char.charKey", 1, true), issuesText())
		-- The load alone, without the login that would write the key again
		C():Load()
		eq(AzerothPrestigeCharDB.charKey, GOOD)
		eq(C().issueCount, 0)
	end)

	it("does not mark the good key as renamed after a wrong one (test 6), on WoW Forever", function()
		logForever()
		olderVersionWrote(GOOD, POOR)
		Mock.Reload()
		local m = AzerothPrestigeDB.myChars
		isNil(m[GOOD].renamedTo)
		eq(m[POOR].renamedTo, GOOD)
		eq(AzerothPrestigeCharDB.charKey, GOOD)
		contains(table.concat(C():DebugLines(), "\n"), "Own characters: 3 (2 renamed)")   -- the wrong key and Testchar-TestRealm of the first boot
	end)

	it("does not mark the good key as renamed after a wrong one (test 6), with a realm", function()
		olderVersionWrote(KEY, POOR)
		truthy(C():RegisterCharacter(GetServerTime()))
		isNil(AzerothPrestigeDB.myChars[KEY].renamedTo)
		eq(AzerothPrestigeDB.myChars[POOR].renamedTo, KEY)
	end)

	it("heals data already damaged, in one login, with or without a GUID", function()
		for _, guid in ipairs({ GUID, false }) do
			Mock.Relog(60, function()
				forever(Mock)
				Mock.player.guid = guid or nil
				Mock.SetSavedVariables{
					AzerothPrestigeDB = { schema = 2, settings = {}, myChars = {
						[GOOD] = { guid = guid or nil, firstSeen = 1, lastSeen = 2, publicAlt = false, renamedTo = POOR },
						[POOR] = { guid = guid or nil, firstSeen = 1, lastSeen = 2, publicAlt = false, renamedTo = GOOD },
					} },
				}
			end)
			isNil(AzerothPrestigeDB.myChars[GOOD].renamedTo, tostring(guid))
			eq(AzerothPrestigeDB.myChars[POOR].renamedTo, GOOD)
		end
	end)

	it("points the old entry to the new one after a real rename, and back (test 8), on WoW Forever", function()
		local renamed = "Newname-Ashgrove-Forever"
		logForever()
		Mock.Relog(60, function() Mock.player.name = "Newname" end)
		local m = AzerothPrestigeDB.myChars
		eq(m[GOOD].renamedTo, renamed)
		isNil(m[renamed].renamedTo)
		Mock.Relog(60, function() Mock.player.name = "Testchar" end)
		m = AzerothPrestigeDB.myChars
		isNil(m[GOOD].renamedTo)
		eq(m[renamed].renamedTo, GOOD)
	end)

	it("recognises a rename without a GUID by the saved key (test 8), on WoW Forever", function()
		local before = "Before-Ashgrove-Forever"
		Mock.Relog(60, function()
			forever(Mock)
			Mock.player.guid = nil
			Mock.SetSavedVariables{
				AzerothPrestigeDB = { schema = 2, settings = {}, myChars = {
					[before] = { firstSeen = 1, lastSeen = 2, publicAlt = false },
				} },
				AzerothPrestigeCharDB = { schema = 2, charKey = before },
			}
		end)
		eq(AzerothPrestigeDB.myChars[before].renamedTo, GOOD)
		eq(AzerothPrestigeCharDB.charKey, GOOD)
	end)
end)

describe("myChars", function()
	it("lists every character of the account that logged in, shared by all of them", function()
		local first = GetServerTime()
		Mock.Relog(3600, function() Mock.player.name = "Altchar"; Mock.player.guid = "Player-1-0000A002" end)
		Mock.Relog(3600, function() Mock.player.name = "Thirdchar"; Mock.player.guid = "Player-1-0000A003" end)
		Mock.Relog(60, function() Mock.player.name = "Testchar"; Mock.player.guid = GUID end)
		local m = AzerothPrestigeDB.myChars
		local keys = {}
		for k in pairs(m) do keys[#keys + 1] = k end
		table.sort(keys)
		deepEq(keys, { "Altchar-TestRealm", "Testchar-TestRealm", "Thirdchar-TestRealm" })
		eq(m[KEY].firstSeen, first)
		eq(m[KEY].lastSeen, first + 7260)
		eq(m["Altchar-TestRealm"].guid, "Player-1-0000A002")
		eq(m["Thirdchar-TestRealm"].lastSeen, first + 7200)
		for _, k in ipairs(keys) do truthy(C():IsMyChar(k), k) end
		truthy(C():IsMyChar("Player-1-0000A003"))
		falsy(C():IsMyChar("Stranger-TestRealm"))
		falsy(C():IsMyChar("Player-1-0000FFFF"))
		falsy(C():IsMyChar(nil))
		falsy(C():IsMyChar(Mock.SECRET))
	end)

	it("keeps a renamed character, found by its GUID", function()
		Mock.Relog(60, function() Mock.player.name = "Newname" end)
		local m = AzerothPrestigeDB.myChars
		eq(m[KEY].renamedTo, "Newname-TestRealm")
		eq(m["Newname-TestRealm"].guid, GUID)
		truthy(C():IsMyChar(KEY), "the old name still counts")
		truthy(C():IsMyChar("Newname-TestRealm"))
		local text = table.concat(C():DebugLines(), "\n")
		contains(text, "Own characters: 2 (1 renamed); this one registered")
		falsy(text:find("Newname", 1, true), "the debug lines hold no character name")
	end)

	it("keeps a renamed character, found by the key the CharDB had", function()
		AzerothPrestigeDB.myChars["Before-TestRealm"] = { firstSeen = 1, lastSeen = 2, publicAlt = false }
		AzerothPrestigeCharDB.charKey = "Before-TestRealm"
		AzerothPrestigeCharDB.guid = nil
		Mock.player.guid = nil
		truthy(C():RegisterCharacter(GetServerTime()))
		eq(AzerothPrestigeDB.myChars["Before-TestRealm"].renamedTo, KEY)
		eq(AzerothPrestigeCharDB.charKey, KEY)
	end)

	it("gives an old name back to a new character with another GUID", function()
		AzerothPrestigeDB.myChars[KEY].renamedTo = "Gone-TestRealm"
		AzerothPrestigeDB.myChars[KEY].guid = "Player-1-0000E001"
		Mock.Reload()
		local entry = AzerothPrestigeDB.myChars[KEY]
		isNil(entry.renamedTo)
		eq(entry.guid, GUID)
	end)
end)

describe("the development build", function()
	it("is on in a checkout and off once the packager comments out the debug block", function()
		eq(C().DEV, true)
		local source = Mock.ReadSource("AzerothPrestige/Core/Config/Rules.lua")
		local packaged = source:gsub("%-%-@debug@", "--[==[@debug@"):gsub("%-%-@end%-debug@", "--@end-debug@]==]")
		local chunk = assert(loadstring(packaged))
		local ns = { OnEnable = function() end, Values = NS.Values, Clock = NS.Clock }
		chunk("AzerothPrestige", ns)
		eq(ns.Config.DEV, false)
	end)
end)

describe("sizes", function()
	it("estimates the saved size of a value", function()
		local E = C().EstimateSize
		eq(E("abc"), 5)
		eq(E(1), 8)
		eq(E(true), 5)
		eq(E({}), 2)
		eq(E({ a = 1 }), 2 + 3 + 8 + 4)
		local loop = {}
		loop.self = loop
		truthy(E(loop) > 0, "a cycle does not loop forever")
	end)
end)


describe("what the player reads when the saved data is moved or cannot be (issues #117 and #118)", function()
	local NEWER, FAILED = "comes from a newer version", "could not be updated to this version"
	local UPDATED = "The addon was updated and moved your saved data to its new format."

	-- Boots with the given saved data; `broken` is the scope whose step 2 fails, in every session of the test.
	local function boot(saved, broken, lang)
		T.boot(function(M)
			M.player.locale = lang or "enUS"
			M.SetSavedVariables(saved)
			M.world.afterLoad = function(ns)
				ns.Log.echo = false   -- as in a release: the chat holds only what the player reads
				if broken then ns.Config.migrations[broken][2] = function() error("boom") end end
			end
		end)
	end

	it("a migration that failed: report it, never 'update the addon', once per session", function()
		boot({ AzerothPrestigeCharDB = T.fixture("char_schema_1") }, "char")
		eq(C().readOnly.char, "MIGRATION_FAILED")
		eq(#Mock.output, 1)
		contains(output(), FAILED)
		contains(output(), "/azp debug")
		falsy(output():find("update the addon", 1, true))
		Mock.ClearOutput()
		NS.addon:OnEnable()
		falsy(output():find(FAILED, 1, true))
		Mock.ClearOutput()
		Mock.Reload()
		eq(#Mock.output, 1, "again in the next session")
		contains(output(), FAILED)
		deepEq(AzerothPrestigeCharDB, T.fixture("char_schema_1"))
	end)

	it("the same reason on both variables is said once", function()
		boot({ AzerothPrestigeDB = { schema = 99 }, AzerothPrestigeCharDB = { schema = 99 } })
		eq(#Mock.output, 1)
		contains(output(), NEWER)
	end)

	it("two reasons are two lines, each once", function()
		boot({ AzerothPrestigeDB = { schema = 99 }, AzerothPrestigeCharDB = T.fixture("char_schema_1") }, "char")
		eq(#Mock.output, 2)
		contains(output(), NEWER)
		contains(output(), FAILED)
		Mock.ClearOutput()
		falsy(C():WarnReadOnly())
		eq(#Mock.output, 0)
	end)

	it("a migration that worked is said once, and not at the next login", function()
		boot({ AzerothPrestigeCharDB = T.fixture("char_schema_1") })
		eq(#Mock.output, 1)
		contains(output(), UPDATED)
		contains(output(), "your points are kept")
		Mock.ClearOutput()
		NS.addon:OnEnable()
		falsy(output():find(UPDATED, 1, true), "once per session")
		Mock.ClearOutput()
		Mock.Reload()
		eq(#Mock.output, 0)
		Mock.Relog(60)
		eq(#Mock.output, 0)
	end)

	it("one line when both variables moved, none when one of them could not", function()
		boot({ AzerothPrestigeDB = { schema = 1 }, AzerothPrestigeCharDB = T.fixture("char_schema_1") })
		eq(#Mock.output, 1)
		contains(output(), UPDATED)
		boot({ AzerothPrestigeDB = { schema = 1 }, AzerothPrestigeCharDB = T.fixture("char_schema_1") }, "char")
		eq(#Mock.output, 1)
		contains(output(), FAILED)
	end)

	it("nothing for a fresh install, for data of this schema, and for a damaged schema that is repaired", function()
		boot({})
		eq(#Mock.output, 0)
		boot({ AzerothPrestigeCharDB = { schema = 2 } })
		eq(#Mock.output, 0)
		for _, schema in ipairs({ "x", -3 }) do
			boot({ AzerothPrestigeCharDB = { schema = schema } })
			eq(#Mock.output, 0, "no version of the addon wrote it: it is not an update")
		end
	end)

	it("in Italian", function()
		boot({ AzerothPrestigeCharDB = { schema = 99 } }, nil, "itIT")
		contains(output(), "vengono da una versione più nuova di Azeroth Prestige")
		boot({ AzerothPrestigeCharDB = { schema = 1 } }, "char", "itIT")
		contains(output(), "Non è stato possibile portare i tuoi dati salvati a questa versione")
		boot({ AzerothPrestigeCharDB = { schema = 1 } }, nil, "itIT")
		contains(output(), "L'addon è stato aggiornato")
	end)
end)

describe("a load that fails", function()
	it("changes neither variable: the two are written together, at the end", function()
		AzerothPrestigeDB.schema, AzerothPrestigeCharDB.schema = 1, 1
		AzerothPrestigeCharDB.points.DEL = -5
		local account, char = AzerothPrestigeDB, AzerothPrestigeCharDB
		local before = { C().Copy(account), C().Copy(char) }
		local sanitize = C().Sanitize
		C().Sanitize = function(scope, db, now)
			sanitize(scope, db, now)
			if scope == "char" then error("stop") end
		end
		raises(function() C():Load() end)
		eq(AzerothPrestigeDB, account)
		eq(AzerothPrestigeCharDB, char)
		deepEq(account, before[1])
		deepEq(char, before[2])
		isNil(C():Account(), "nothing of the load before is left to work on")
		isNil(C():Char())
		C().Sanitize = sanitize
		C():Load()
		eq(C():Char(), char, "the same table again")
		eq(char.schema, 2)
		eq(char.points.DEL, 0)
	end)
end)
