-- Trackers/Base.lua (M2.2, SPEC-01 §9.12.1, SPEC-03 §7.12.1): the registry of the trackers, their switches, the game
-- events they listen to, the contextKeys, the context fields, the hand-off to the ledger with pl, gmx and l, the
-- anti-boost verdict and the anti-alt hook, the skips, the saved state and the debug lines. The trackers here are
-- fakes built in the tests; the real ones (M2.3-M2.7) have their own files. New in Azeroth Prestige.
local KEY = "Testchar-TestRealm"
local GUID = "Player-1-0000A001"
local REAL = { "delver", "adventurer", "pathfinder", "artisan" }   -- the addon's own trackers, in load order

local function Tr() return NS.Trackers end
local function level(n) return function(M) M.player.level = n end end
-- The switches of the real trackers and of the import are off here unless a test turns one on: the fakes are alone.
local function switches(list)
	return function(M)
		M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
		for name, on in pairs(list or {}) do M.features[name] = on end
	end
end
before_boot(switches())

-- A fake tracker of the category `cat` on the switch `switch`, registered after the login.
local function fake(name, switch, cat, start)
	local t, reason = Tr().Register(name or "fake", { switch = switch or "delver", cat = cat or "DEL", start = start })
	notNil(t, tostring(reason))
	return t
end

local function ledger() return AzerothPrestigeCharDB.ledger end
local function warnings() return table.concat(NS.Log.Lines(nil, "warn"), "\n") end
local function errorsLogged() return table.concat(NS.Log.Lines(nil, "error"), "\n") end

---------------------------------------------------------------------------------------------------------------------
describe("the keys and the context (pure)", function()
	it("builds the contextKeys of SPEC-03 §7.12", function()
		local K = Tr().Key
		eq(K("enc", 1234), "enc:1234")
		eq(K("inst", 9001), "inst:9001")
		eq(K("q", 812), "q:812")
		eq(K("qr", 812, 1764200000), "qr:812@1764200000")
		eq(K("rep", 69, 6), "rep:69:6")
		eq(K("st", "c01"), "st:c01")
		eq(K("sec", "s01"), "sec:s01")
		eq(K("sk", 9171, 225), "sk:9171:225")
		eq(K("rc", 2329), "rc:2329")
		eq(K("rc", 2329, "a1b2c3d4"), "rc:2329#a1b2c3d4")
		eq(K("node", 23), "node:23")
		eq(K("wk", 2926), "wk:2926")
	end)

	it("refuses an unknown kind, a wrong number of parts and a bad part", function()
		local K = Tr().Key
		deepEq({ K("opp", "Foe") }, { nil, "BAD_KIND" })
		deepEq({ K("enc") }, { nil, "BAD_PART" })
		deepEq({ K("enc", 1, 2) }, { nil, "BAD_PART" }, "enc has no occurrence")
		deepEq({ K("rep", 69) }, { nil, "BAD_PART" })
		deepEq({ K("enc", -1) }, { nil, "BAD_PART" })
		deepEq({ K("enc", 1.5) }, { nil, "BAD_PART" })
		deepEq({ K("st", "a b") }, { nil, "BAD_PART" })
		deepEq({ K("st", "a#b") }, { nil, "BAD_PART" })
		deepEq({ K("st", "a\31b") }, { nil, "BAD_PART" })
		deepEq({ K("st", string.rep("x", 70)) }, { nil, "BAD_KEY" }, "longer than 64 bytes")
	end)

	it("checks the shape of SPEC-04 §10.5", function()
		local C = Tr().CheckKey
		isNil(C("enc:1234"))
		isNil(C("rc:2329#a1"))
		isNil(C(string.rep("a", 60) .. ":123"))
		notNil(C(string.rep("a", 62) .. ":123"))
		notNil(C(nil))
		notNil(C(12))
		notNil(C(""))
		notNil(C("enc"))
		notNil(C("enc:"))
		notNil(C("enc:1\31x"))
		notNil(C("enc:1\n"))
		notNil(C("rc:1#a#b"))
		notNil(C("rc:1#"))
		notNil(C("rc:#1"))
		notNil(C("ENC:1"))
	end)

	it("lets a tracker of M2 set only the context fields of SPEC-03 §7.12.1", function()
		local C = Tr().CheckContext
		isNil(C(nil))
		isNil(C({}))
		isNil(C({ l = 58, d = 1, g = 5, r = 1, v = 250, s = 6, sec = true, rs = 275, lp = 0, pl = 60, gmx = 60 }))
		eq(C({ l = 58, n = 3 }), "n")
		eq(C({ o = KEY }), "o", "a counterpart only for the rules that have one")
		isNil(C({ o = KEY }, true))
		eq(C({ l = {} }), "l")
		eq(C({ l = 0 / 0 }), "l")
		eq(C({ l = math.huge }), "l")
		eq(C("x"), "c")
	end)

	it("knows the account's characters (anti-alt, SPEC-02 §8.5)", function()
		truthy(Tr().IsAlt(KEY))
		truthy(Tr().IsAlt(GUID))
		falsy(Tr().IsAlt("Foe-TestRealm"))
		falsy(Tr().IsAlt(nil))
		falsy(Tr().IsAlt(Mock.SECRET))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the registry", function()
	it("loads after the ledger, with the real trackers registered", function()
		notNil(NS.Trackers)
		eq(NS.modules.Trackers, NS.Trackers)
		deepEq(Tr().Names(), REAL)
		truthy(Tr().started, "started at PLAYER_LOGIN")
		local order = {}
		for i, file in ipairs(Mock.loadedFiles) do order[file] = i end
		truthy(order["AzerothPrestige/Trackers/Base.lua"] > order["AzerothPrestige/Domain/Ledger/Ledger.lua"])
		truthy(order["AzerothPrestige/Data/Professions.lua"] < order["AzerothPrestige/Domain/Ruleset.lua"])
	end)

	it("registers, finds and lists the trackers in order, and refuses a name twice", function()
		local a = fake("alpha")
		local b = fake("beta", "pathfinder", "PAT")
		eq(Tr().Get("alpha"), a)
		eq(Tr().Get("beta"), b)
		isNil(Tr().Get("gamma"))
		deepEq(Tr().Names(), { REAL[1], REAL[2], REAL[3], REAL[4], "alpha", "beta" })
		deepEq({ Tr().Register("alpha", { switch = "delver", cat = "DEL" }) }, { nil, "DUP" })
		eq(a.cat, "DEL")
		eq(b.switch, "pathfinder")
	end)

	it("refuses a bad name or definition", function()
		local R = Tr().Register
		deepEq({ R("Bad", { switch = "delver", cat = "DEL" }) }, { nil, "BAD_TRACKER" })
		deepEq({ R("", { switch = "delver", cat = "DEL" }) }, { nil, "BAD_TRACKER" })
		deepEq({ R("x", nil) }, { nil, "BAD_TRACKER" })
		deepEq({ R("x", { cat = "DEL" }) }, { nil, "BAD_TRACKER" })
		deepEq({ R("x", { switch = "delver", cat = "XYZ" }) }, { nil, "BAD_TRACKER" })
		deepEq({ R("x", { switch = "delver", cat = "DEL", start = 1 }) }, { nil, "BAD_TRACKER" })
		deepEq(Tr().Names(), REAL)
	end)

	it("adds a debug section per tracker", function()
		fake("alpha")
		local found
		for _, section in ipairs(NS.addon.debugSections) do
			if section.title == "Tracker alpha" then found = section end
		end
		notNil(found)
		contains(table.concat(found.linesFn(), "\n"), "Switch delver: off")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a tracker with its switch off", function()
	it("does not start, registers no game event, records nothing and writes no state", function()
		local started = 0
		local t = fake("alpha", "delver", "DEL", function() started = started + 1 end)
		falsy(t:On())
		falsy(t:Start())
		eq(started, 0)
		eq(t:Listen("ENCOUNTER_END", function() error("never") end), false)
		deepEq(t.listening, {})
		Mock.StartEncounter(90011)
		Mock.EndEncounter(true)
		deepEq({ t:Record("DEL_BOSS", "enc:90011", { l = 58 }) }, { nil, "OFF_SWITCH" })
		eq(#ledger(), 0)
		local state = t:State()
		state.x = 1
		isNil(AzerothPrestigeCharDB.trackers.alpha, "no state written")
		deepEq(AzerothPrestigeCharDB.trackers, {})
		eq(t.refused.OFF_SWITCH, 1)
	end)

	it("stops handling the events it registered when the switch goes off", function()
		T.boot(switches({ delver = true }))
		local seen = 0
		local t = fake("alpha")
		truthy(t:Listen("ENCOUNTER_END", function() seen = seen + 1 end))
		Mock.StartEncounter(90011)
		Mock.EndEncounter(true)
		eq(seen, 1)
		NS.Features.delver = false
		Mock.StartEncounter(90011)
		Mock.EndEncounter(true)
		eq(seen, 1, "read again at every event")
		deepEq({ t:Record("DEL_BOSS", "enc:90011", { l = 58 }) }, { nil, "OFF_SWITCH" })
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a tracker with its switch on", function()
	before_boot(switches({ delver = true }))

	it("starts once at registration after the login; an error in start is logged, never raised", function()
		local started = 0
		local t = fake("alpha", "delver", "DEL", function(self)
			started = started + 1
			eq(self.name, "alpha")
		end)
		eq(started, 1)
		truthy(t.running)
		truthy(t:Start())
		eq(started, 1)
		fake("beta", "delver", "DEL", function() error("broken start") end)
		contains(errorsLogged(), "beta: start failed")
		Mock.ClearErrors()
	end)

	it("is started at PLAYER_LOGIN when it registered before (a /reload)", function()
		local started = 0
		local t = fake("alpha", "delver", "DEL", function() started = started + 1 end)
		Tr().started = false
		t.running = nil
		Tr().StartAll()
		eq(started, 2)
		truthy(Tr().started)
	end)

	it("listens to a game event with its arguments, and to the events of one unit", function()
		local t = fake("alpha")
		local args, units = nil, {}
		truthy(t:Listen("ENCOUNTER_END", function(...) args = { ... } end))
		truthy(t:Listen("PLAYER_FLAGS_CHANGED", function(unit) units[#units + 1] = unit end, "player"))
		Mock.StartEncounter(90011, "Boss", 1, 5)
		Mock.EndEncounter(true)
		deepEq(args, { 90011, "Boss", 1, 5, 1 })
		Mock.SetAFK(true)
		Mock.Fire("PLAYER_FLAGS_CHANGED", "party1")
		deepEq(units, { "player" })
		truthy(t.listening.ENCOUNTER_END)
		eq(t.counts.events, 2)
	end)

	it("leaves out an event whose unit is secret, before comparing it (issue 67)", function()
		local t = fake("alpha")
		local units = {}
		-- A secret as the expected unit too: comparing the two raises, so this fails when the question comes late.
		truthy(t:Listen("PLAYER_FLAGS_CHANGED", function(unit) units[#units + 1] = unit end, Mock.Secret("player")))
		Mock.Fire("PLAYER_FLAGS_CHANGED", Mock.SECRET)
		truthy(t:Listen("PLAYER_FLAGS_CHANGED", function(unit) units[#units + 1] = unit end, "player"))
		local ask = issecretvalue
		issecretvalue = function(v) return v == "player" or ask(v) end   -- the client says this unit is secret
		Mock.Fire("PLAYER_FLAGS_CHANGED", "player")
		Mock.Fire("PLAYER_FLAGS_CHANGED", Mock.SECRET)
		issecretvalue = ask
		deepEq(units, {})
		eq(t.counts.events, 0)
		eq(#Mock.errors, 0)
		Mock.Fire("PLAYER_FLAGS_CHANGED", "player")
		deepEq(units, { "player" }, "a readable unit is handled as before")
	end)

	it("logs an error of a handler and goes on", function()
		local t = fake("alpha")
		t:Listen("ENCOUNTER_END", function() error("handler bug") end)
		Mock.StartEncounter(1)
		Mock.EndEncounter(true)
		contains(errorsLogged(), "alpha: ENCOUNTER_END failed")
		eq(t.counts.errors, 1)
		eq(#Mock.errors, 0, "nothing reaches the client's error handler")
	end)

	it("warns about an event the client does not have", function()
		if not Mock.validEvents then
			log("skipped: the API dump is not next to the repository")
			return
		end
		local t = fake("alpha")
		eq(t:Listen("NOT_AN_EVENT_OF_THE_CLIENT", function() end), false)
		isNil(t.listening.NOT_AN_EVENT_OF_THE_CLIENT)
		contains(warnings(), "alpha: event NOT_AN_EVENT_OF_THE_CLIENT could not be registered")
	end)

	it("counts the skipped game events by reason", function()
		local t = fake("alpha")
		t:Skip("AFK")
		t:Skip("AFK")
		t:Skip("PRESENCE")
		t:Skip(nil)
		deepEq(t.skipped, { AFK = 2, PRESENCE = 1, OTHER = 1 })
		eq(#ledger(), 0, "a skip is not a 0-point event")
		contains(table.concat(t:DebugLines(), "\n"), "Skipped: AFK 2, OTHER 1, PRESENCE 1")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the hand-off to the ledger", function()
	before_boot(switches({ delver = true, vanguard = true }))

	it("an event built by the framework reaches the ledger with its context pl, gmx and l (done-when of M2.2)", function()
		local t = fake("alpha")
		local now = GetServerTime()
		local k = Tr().Key("enc", 90011)
		local ev = t:Record("DEL_BOSS", k, { l = 58, d = 1 }, { t = now })
		notNil(ev)
		eq(#ledger(), 1)
		local saved = ledger()[1]
		eq(saved.id, ev.id)
		eq(saved.r, "DEL_BOSS")
		eq(saved.k, "enc:90011")
		eq(saved.t, now)
		deepEq({ saved.c.pl, saved.c.gmx, saved.c.l, saved.c.d }, { 60, 60, 58, 1 })
		isNil(saved.why)
		eq(saved.pp, 58)
		eq(NS.Ledger:Points().DEL, 58)
		eq(t.counts.recorded, 1)
		eq(t.counts.voided, 0)
	end)

	it("the same event is voided while BOOSTED, with pl and gmx of the group", function()
		T.boot(level(30))
		local t = fake("alpha")
		Mock.group.Set{ members = { { name = "Helper", level = 45 } } }
		truthy(NS.Boost:Now())
		local ev = t:Record("DEL_BOSS", Tr().Key("enc", 90011), { l = 30 },
			{ span = { from = GetServerTime() - 60, to = GetServerTime() } })
		notNil(ev)
		eq(ev.why, "BOOST:G")
		eq(ev.pp, 0)
		deepEq({ ev.c.pl, ev.c.gmx, ev.c.l }, { 30, 45, 30 })
		eq(NS.Ledger:Points().DEL, 0)
		eq(t.counts.voided, 1)
		contains(table.concat(t:DebugLines(), "\n"), "recorded 1 (1 voided)")
		-- A voided one-time event stays consumed (Q13): the framework does not offer it again.
		local first = t:Record("DEL_FIRST_KILL", "enc:90011", { l = 30 })
		eq(first.why, "BOOST:G")
		Mock.group.Leave()
		deepEq({ t:Record("DEL_FIRST_KILL", "enc:90011", { l = 30 }) }, { nil, "CONSUMED" })
	end)

	it("keeps pl and gmx given by the tracker (the backfill sets pl = l)", function()
		local t = fake("alpha")
		local ev = t:Record("DEL_BOSS", "enc:1", { l = 40, pl = 40, gmx = 40 }, { src = "BF" })
		deepEq({ ev.c.pl, ev.c.gmx }, { 40, 40 })
	end)

	it("refuses a rule of another category, an unknown rule, a bad key and a bad context", function()
		local t = fake("alpha")
		deepEq({ t:Record("ADV_QUEST", "q:812", { l = 30 }) }, { nil, "WRONG_CAT" })
		deepEq({ t:Record("DEL_NOTHING", "enc:1", {}) }, { nil, "NO_RULE" })
		deepEq({ t:Record(nil, "enc:1", {}) }, { nil, "NO_RULE" })
		deepEq({ t:Record("DEL_BOSS", "enc 1", { l = 58 }) }, { nil, "BAD_KEY" })
		deepEq({ t:Record("DEL_BOSS", nil, { l = 58 }) }, { nil, "BAD_KEY" })
		deepEq({ t:Record("DEL_BOSS", "enc:1", { l = 58, o = KEY }) }, { nil, "BAD_CONTEXT" })
		deepEq({ t:Record("DEL_BOSS", "enc:1", { l = {} }) }, { nil, "BAD_CONTEXT" })
		eq(#ledger(), 0)
		deepEq(t.refused, { WRONG_CAT = 1, NO_RULE = 2, BAD_KEY = 2, BAD_CONTEXT = 2 })
	end)

	it("asks the ledger before a one-time rule, and passes on the ledger's refusals", function()
		local t = fake("alpha")
		notNil(t:Record("DEL_FIRST_KILL", "enc:90011", { l = 58 }))
		truthy(t:Consumed("DEL_FIRST_KILL", "enc:90011"))
		falsy(t:Consumed("DEL_FIRST_KILL", "enc:90012"))
		deepEq({ t:Record("DEL_FIRST_KILL", "enc:90011", { l = 58 }) }, { nil, "CONSUMED" })
		notNil(t:Record("DEL_BOSS", "enc:90011", { l = 58 }))
		deepEq({ t:Record("DEL_BOSS", "enc:90011", { l = 58 }) }, { nil, "DUP" }, "the same minute: the same eventId")
		eq(#ledger(), 2)
		eq(t.refused.CONSUMED, 1)
		eq(t.refused.DUP, 1)
	end)

	it("the anti-alt hook: a counterpart among the account's characters voids the event (ALT)", function()
		local t = fake("duels", "vanguard", "VAN")
		local alt = "Altchar-TestRealm"
		AzerothPrestigeDB.myChars[alt] = { guid = "Player-1-0000A002", firstSeen = 1, lastSeen = 1, publicAlt = false }
		truthy(Tr().IsAlt(alt))
		truthy(Tr().IsAlt("Player-1-0000A002"))
		local ev = t:Record("VAN_DUEL_WIN", "opp:Altchar-TestRealm", { o = alt })
		notNil(ev)
		eq(ev.why, "ALT")
		eq(ev.pp, 0)
		local other = t:Record("VAN_DUEL_WIN", "opp:Foe-TestRealm", { o = "Foe-TestRealm" })
		isNil(other.why)
		truthy(other.pp > 0)
	end)

	it("in read-only mode nothing reaches the ledger", function()
		local t = fake("alpha")
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		deepEq({ t:Record("DEL_BOSS", "enc:1", { l = 58 }) }, { nil, "READONLY" })
		eq(#ledger(), 0)
		NS.Config.readOnly.char = nil
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the saved state of a tracker", function()
	before_boot(switches({ delver = true }))

	it("is CharDB.trackers[name], created when missing, and survives a /reload", function()
		local t = fake("alpha")
		local state = t:State()
		deepEq(state, {})
		eq(AzerothPrestigeCharDB.trackers.alpha, state)
		state.run = { i = 9001, a = 5 }
		eq(t:State(), state)
		Mock.Reload()
		deepEq(AzerothPrestigeCharDB.trackers.alpha, { run = { i = 9001, a = 5 } })
		local again = fake("alpha")
		deepEq(again:State().run, { i = 9001, a = 5 })
	end)

	it("comes back empty when it has the wrong type, with an issue", function()
		T.boot(function(M)
			switches({ delver = true })(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, trackers = { alpha = 5, beta = { x = 1 } } } }
		end)
		local t = fake("alpha")
		deepEq(t:State(), {})
		deepEq(AzerothPrestigeCharDB.trackers.beta, { x = 1 }, "the other parts are kept")
		contains(table.concat(NS.Config.issues, "\n"), "char.trackers.alpha: reset (expected table, got number)")
	end)

	it("a trackers table of the wrong type is reset by the validation of the saved data", function()
		T.boot(function(M)
			switches({ delver = true })(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, trackers = "x" } }
		end)
		deepEq(AzerothPrestigeCharDB.trackers, {})
		contains(table.concat(NS.Config.issues, "\n"), "char.trackers: reset")
	end)

	it("is a copy of the session in read-only mode, never saved", function()
		local t = fake("alpha")
		t:State().x = 1
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		local copy = t:State()
		eq(copy.x, 1)
		copy.x = 2
		eq(AzerothPrestigeCharDB.trackers.alpha.x, 1)
		NS.Config.readOnly.char = nil
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the debug lines", function()
	before_boot(switches({ delver = true }))

	it("say the switch, the events, the counts and the reasons, without names", function()
		local t = fake("alpha")
		t:Listen("ENCOUNTER_START", function() end)
		t:Listen("ENCOUNTER_END", function() end)
		t:Record("DEL_BOSS", "enc:1", { l = 58 })
		t:Record("ADV_QUEST", "q:1", { l = 58 })
		t:Skip("NO_LEVEL")
		local text = table.concat(t:DebugLines(), "\n")
		contains(text, "Switch delver: on, running")
		contains(text, "Game events: ENCOUNTER_END, ENCOUNTER_START")
		contains(text, "recorded 1 (0 voided), errors 0")
		contains(text, "Not recorded: WRONG_CAT 1")
		contains(text, "Skipped: NO_LEVEL 1")
		falsy(text:find("Testchar", 1, true))
	end)
end)
