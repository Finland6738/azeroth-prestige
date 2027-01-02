-- Adapted from Azeroth Accord (Tests/test_addon.lua), same owner, GPL-3.0 (ADR 0013).
-- The addon as a whole (M1.2): loading in TOC order, the Forever check, the addon object and its life cycle, the slash
-- commands and the /reload round trip of the SavedVariables (SPEC-01 §9.7.1).
--
-- `Mock` is the fake client, `NS` the addon's private namespace; the game's globals (LibStub, ...) are plain globals
-- here too. Read them inside the test, not at the top of the file: every test boots a fresh client.

local function output() return table.concat(Mock.PlainOutput(), "\n") end

local function clear()
	Mock.ClearOutput()
end

describe("loading", function()
	it("loads every file of the TOC in order without a Lua error", function()
		eq(#Mock.errors, 0)
		local order = {}
		for i, name in ipairs(Mock.loadedFiles) do order[name] = i end
		local files = {
			"AzerothPrestige/Libs/Ace3/LibStub/LibStub.lua",
			"AzerothPrestige/Libs/Ace3/AceAddon-3.0/AceAddon-3.0.lua",
			"AzerothPrestige/Libs/Ace3/AceLocale-3.0/AceLocale-3.0.lua",
			"AzerothPrestige/Libs/AzerothLib/AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua",
			"AzerothPrestige/Libs/AzerothLib/AzerothLib-Timers-1.0/AzerothLib-Timers-1.0.lua",
			"AzerothPrestige/Libs/AzerothLib/AzerothLib-Client-1.0/AzerothLib-Client-1.0.lua",
			"AzerothPrestige/Libs/Ace3/AceComm-3.0/ChatThrottleLib.lua",
			"AzerothPrestige/Libs/AzerothLib/AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua",
			"AzerothPrestige/Libs/AzerothLib/AzerothLib-Jobs-1.0/AzerothLib-Jobs-1.0.lua",
			"AzerothPrestige/Locales/enUS.lua",
			"AzerothPrestige/Locales/itIT.lua",
			"AzerothPrestige/Core/Init.lua",
			"AzerothPrestige/Core/Features.lua",
			"AzerothPrestige/Core/Values.lua",
			"AzerothPrestige/Core/Log.lua",
			"AzerothPrestige/Core/EventBus.lua",
			"AzerothPrestige/Core/Compat/Common.lua",
			"AzerothPrestige/Core/Compat/Player.lua",
			"AzerothPrestige/Core/Compat/Units.lua",
			"AzerothPrestige/Core/Compat/Instances.lua",
			"AzerothPrestige/Core/Compat/Quests.lua",
			"AzerothPrestige/Core/Compat/Maps.lua",
			"AzerothPrestige/Core/Compat/Professions.lua",
			"AzerothPrestige/Core/Compat/Time.lua",
			"AzerothPrestige/Core/Compat/Sound.lua",
			"AzerothPrestige/Core/Compat/Chat.lua",
			"AzerothPrestige/Core/Compat/Frames.lua",
			"AzerothPrestige/Core/Compat/Encoding.lua",
			"AzerothPrestige/Core/Compat/Close.lua",
			"AzerothPrestige/Core/Clock.lua",
			"AzerothPrestige/Core/Timers.lua",
			"AzerothPrestige/Core/Restrictions.lua",
			"AzerothPrestige/Core/Hash.lua",
			"AzerothPrestige/Core/Config/Rules.lua",
			"AzerothPrestige/Core/Config/Repair.lua",
			"AzerothPrestige/Core/Config/Migrations.lua",
			"AzerothPrestige/Core/Config/Load.lua",
			"AzerothPrestige/Core/Config/Access.lua",
			"AzerothPrestige/Core/Config/Character.lua",
			"AzerothPrestige/Core/Config/Report.lua",
			"AzerothPrestige/Core/Diagnostics.lua",
			"AzerothPrestige/Data/Ladder.lua",
			"AzerothPrestige/Data/Ruleset_v1.lua",
			"AzerothPrestige/Domain/Ruleset.lua",
			"AzerothPrestige/Domain/Scoring.lua",
			"AzerothPrestige/Domain/Boost/Boost.lua",
			"AzerothPrestige/Domain/Ledger/Ledger.lua",
			"AzerothPrestige/Domain/Codec.lua",
			"AzerothPrestige/Domain/Profiles/ProfileStore.lua",
			"AzerothPrestige/Domain/Backup/Text.lua",
			"AzerothPrestige/Domain/Backup/Backup.lua",
			"AzerothPrestige/Network/Comm.lua",
			"AzerothPrestige/Network/Router.lua",
			"AzerothPrestige/Network/Discovery.lua",
			"AzerothPrestige/Network/Sync/Sync.lua",
			"AzerothPrestige/UI/Minimap.lua",
			"AzerothPrestige/Commands/Export.lua",
			"AzerothPrestige/Commands/Commands.lua",
		}
		for name in pairs(order) do falsy(name:find("AceComm%-3%.0%.lua$"), "AceComm is not loaded (ADR 0020)") end
		local last = 0
		for _, name in ipairs(files) do
			notNil(order[name], name .. " was loaded")
			truthy(order[name] > last, name .. " keeps the order of the TOC")
			last = order[name]
		end
	end)

	it("creates the addon object and enables it at login", function()
		local addon = LibStub("AceAddon-3.0"):GetAddon("AzerothPrestige")
		eq(addon, NS.addon)
		eq(NS.modules.Init, addon)
		truthy(addon:IsEnabled(), "enabled after PLAYER_LOGIN")
	end)

	local function ownGlobals()
		local own = {}
		for _, name in ipairs(Mock.NewGlobals()) do
			if not name:find("^SLASH_ACECONSOLE_") then own[#own + 1] = name end
		end
		return own
	end

	it("with the interface off creates no global of its own but the two SavedVariables (SPEC-01 §9.7)", function()
		T.boot(function(M) M.features = { ui = false, celebrations = false } end)
		deepEq(ownGlobals(), { "AzerothPrestigeCharDB", "AzerothPrestigeDB" }, "a fresh install creates both")
		isNil(AzerothPrestige)
	end)

	it("as shipped adds only the named objects of the interface, all with its prefix", function()
		local own = ownGlobals()
		for _, name in ipairs(own) do
			-- LibDBIcon names the minimap button itself
			if name ~= "LibDBIcon10_AzerothPrestige" then matches(name, "^AzerothPrestige.") end
		end
		contains(own, "AzerothPrestigeCharDB")
		contains(own, "AzerothPrestigeDB")
		isNil(AzerothPrestige, "the public API arrives in M7")
	end)

	it("recognises Forever and stays quiet", function()
		truthy(NS.addon:IsForever())
		eq(#Mock.output, 0, "nothing printed at login")
	end)

	it("warns once when the client is not Forever", function()
		T.boot(function() WOW_PROJECT_ID = WOW_PROJECT_MAINLINE end)
		falsy(NS.addon:IsForever())
		contains(output(), "Azeroth Prestige: This addon is built for WoW Forever")
		clear()
		NS.addon:OnEnable()
		eq(#Mock.output, 0, "only once")
	end)

	it("falls back to the Interface number when the project constants are missing", function()
		T.boot(function() WOW_PROJECT_ID, WOW_PROJECT_CAMELOT = nil, nil end)
		truthy(NS.addon:IsForever(), "interface 16001 counts as Forever")
		eq(#Mock.output, 0)
	end)

	it("refuses another Interface number, or a client that cannot tell", function()
		T.boot(function()
			WOW_PROJECT_ID, WOW_PROJECT_CAMELOT = nil, nil
			GetBuildInfo = function() return "1.15.0", "1", "x", 11500 end
		end)
		falsy(NS.addon:IsForever())
		GetBuildInfo = function() return "2.0.0", "1", "x", 20000 end
		falsy(NS.addon:IsForever())
		GetBuildInfo = nil
		falsy(NS.addon:IsForever())
		eq(#Mock.errors, 0)
	end)

	it("reports the version 'dev' in a checkout, and the TOC's version when the packager filled it", function()
		eq(NS.addon:Version(), "dev")
		C_AddOns.GetAddOnMetadata = function() return "0.1.0" end
		eq(NS.addon:Version(), "0.1.0")
		C_AddOns.GetAddOnMetadata = function() error("no metadata") end
		eq(NS.addon:Version(), "dev")
		C_AddOns = nil
		eq(NS.addon:Version(), "dev")
	end)

	it("prints one line with its name, to the console when there is no chat frame", function()
		NS.addon:Print("hello")
		deepEq(Mock.output, { "Azeroth Prestige: hello" })
		clear()
		DEFAULT_CHAT_FRAME = nil
		NS.addon:Print("again")
		deepEq(Mock.output, { "Azeroth Prestige: again" })
	end)
end)

describe("life cycle", function()
	it("runs the start functions in order, one failing does not stop the others", function()
		local log = {}
		NS.OnEnable(function() log[#log + 1] = "first" end)
		NS.OnEnable(function() error("broken module") end)
		NS.OnEnable(function() log[#log + 1] = "third" end)
		NS.addon:OnEnable()
		deepEq(log, { "first", "third" })
		eq(#Mock.errors, 1)
		contains(Mock.errors[1].message, "broken module")
		Mock.ClearErrors()
	end)

	it("emits CORE_READY after the start functions, once a bus exists", function()
		local log = {}
		-- the interface says its own events when it starts again (THEME_CHANGED): only CORE_READY counts here
		NS.Bus = { Emit = function(_, event) if event == "CORE_READY" then log[#log + 1] = event end end,
			On = function() end }
		NS.OnEnable(function() log[#log + 1] = "start" end)
		NS.addon:OnEnable()
		deepEq(log, { "start", "CORE_READY" })
	end)

	it("loads the saved data at ADDON_LOADED, once a Config exists", function()
		local loads = 0
		NS.Config = { Load = function() loads = loads + 1 end }
		NS.addon:OnInitialize()
		eq(loads, 1)
	end)
end)

describe("slash commands", function()
	it("/azp help prints the header and every command", function()
		truthy(Mock.Slash("/azp help"))
		local text = output()
		contains(text, "Azeroth Prestige: Commands (/azp or /prestige):")
		contains(text, "Azeroth Prestige: /azp help - show this list")
	end)

	it("/prestige is an alias, and no argument means help", function()
		truthy(Mock.Slash("/prestige help"))
		contains(output(), "Commands (/azp or /prestige):")
		clear()
		truthy(Mock.Slash("/azp"))
		contains(output(), "Commands (/azp or /prestige):")
	end)

	it("reads the command whatever its case, and passes the other words to it", function()
		local got
		NS.addon:RegisterCommand("Echo", function(args) got = args end, "HELP_HELP")
		Mock.Slash("/AZP ECHO one  two")
		deepEq(got, { "one", "two" })
	end)

	it("reports an unknown command, with the pipe doubled so that no chat escape can start", function()
		Mock.Slash("/azp frob|nicate")
		contains(Mock.output[1], "Unknown command 'frob||nicate'. Type /azp help.")
		eq(#Mock.output, 1)
	end)

	it("every registered command has a handler and an English help line", function()
		for _, command in ipairs(NS.addon.commands) do
			eq(type(command.fn), "function", command.name)
			local help = rawget(NS.L, command.helpKey)
			notNil(help, command.name .. ": " .. tostring(command.helpKey) .. " has no string")
		end
	end)

	it("refuses a bad registration and replaces a command registered twice", function()
		local n = #NS.addon.commands
		falsy(NS.addon:RegisterCommand("", function() end))
		falsy(NS.addon:RegisterCommand("x", "not a function"))
		local ok, reason = NS.addon:RegisterCommand(nil, function() end)
		falsy(ok)
		eq(reason, "BAD_COMMAND")
		eq(#NS.addon.commands, n)
		local calls = {}
		NS.addon:RegisterCommand("twice", function() calls[#calls + 1] = 1 end)
		NS.addon:RegisterCommand("TWICE", function() calls[#calls + 1] = 2 end)
		eq(#NS.addon.commands, n + 1)
		Mock.Slash("/azp twice")
		deepEq(calls, { 2 })
	end)

	it("hides and refuses development commands outside development builds", function()
		local ran = 0
		NS.Config.DEV = false   -- what the packager makes of Core/Config/Rules.lua in a release
		NS.addon:RegisterCommand("secretly", function() ran = ran + 1 end, "HELP_HELP", { dev = true })
		Mock.Slash("/azp help")
		falsy(output():find("/azp secretly", 1, true))
		clear()
		Mock.Slash("/azp secretly")
		eq(ran, 0)
		contains(output(), "The command 'secretly' exists only in development builds.")
	end)

	it("lists and runs them in a development build", function()
		local ran = 0
		eq(NS.Config.DEV, true, "a checkout is a development build")
		NS.addon:RegisterCommand("secretly", function() ran = ran + 1 end, "HELP_HELP", { dev = true })
		Mock.Slash("/azp help")
		contains(output(), "/azp secretly - show this list")
		Mock.Slash("/azp secretly")
		eq(ran, 1)
	end)

	it("keeps one debug section per title", function()
		local first, second = function() return { "a" } end, function() return { "b" } end
		local before = #NS.addon.debugSections   -- the sections of the Core modules (Log, Events, Timers, ...)
		NS.addon:AddDebugSection("Part", first)
		NS.addon:AddDebugSection("Part", second)
		eq(#NS.addon.debugSections, before + 1)
		eq(NS.addon.debugSections[before + 1].linesFn, second)
	end)
end)

describe("an Italian client", function()
	before_boot(function(M) M.player.locale = "itIT" end)

	it("answers the commands in Italian", function()
		Mock.Slash("/azp help")
		contains(output(), "Comandi (/azp o /prestige):")
		contains(output(), "/azp help - mostra questo elenco")
		clear()
		Mock.Slash("/azp boh")
		contains(output(), "Comando sconosciuto 'boh'. Scrivi /azp help.")
		eq(#Mock.errors, 0)
	end)

	it("stays Italian after a /reload", function()
		Mock.Reload()
		Mock.ClearOutput()
		Mock.Slash("/azp help")
		contains(output(), "Comandi (/azp o /prestige):")
	end)
end)

describe("a client in another language", function()
	before_boot(function(M) M.player.locale = "deDE" end)

	it("falls back to English", function()
		Mock.Slash("/azp help")
		contains(output(), "Commands (/azp or /prestige):")
		eq(#Mock.errors, 0)
	end)
end)

describe("/reload", function()
	it("passes the SavedVariables from one run to the next", function()
		AzerothPrestigeDB = { counter = 1, nested = { "a", "b" } }
		AzerothPrestigeCharDB = { seen = true, ratio = 0.1 }
		Mock.Reload()
		eq(AzerothPrestigeDB.counter, 1)
		deepEq(AzerothPrestigeDB.nested, { "a", "b" })
		eq(AzerothPrestigeCharDB.seen, true)
		eq(AzerothPrestigeCharDB.ratio, 0.1)
		AzerothPrestigeDB.counter = AzerothPrestigeDB.counter + 1
		Mock.Reload()
		eq(AzerothPrestigeDB.counter, 2)
		contains(Mock.savedText.AzerothPrestigeDB, "counter")
	end)

	it("copies the saved tables: nothing is shared with the old Lua state", function()
		local kept = { list = {} }
		AzerothPrestigeDB = kept
		Mock.Reload()
		ne(AzerothPrestigeDB, kept)
		kept.list[1] = "late"
		deepEq(AzerothPrestigeDB.list, {})
	end)

	it("rebuilds the Lua state: values that are not saved are gone", function()
		AzerothPrestigeDB = { kept = "yes" }
		SomeRuntimeValue = "lost"
		local before = NS.addon
		Mock.Reload()
		isNil(SomeRuntimeValue)
		ne(NS.addon, before, "a new addon object")
		eq(AzerothPrestigeDB.kept, "yes")
		eq(#Mock.errors, 0)
	end)

	it("forgets a variable that was nil at logout: the next load is a fresh install", function()
		AzerothPrestigeDB = { x = 1 }
		Mock.Reload()
		AzerothPrestigeDB = nil
		Mock.Reload()
		isNil(AzerothPrestigeDB.x)
		eq(AzerothPrestigeDB.schema, NS.Config.SCHEMA)
	end)

	it("keeps the world: clock, player and group", function()
		Mock.group.Set{ members = { { name = "Ally", level = 42 } } }
		Mock.Advance(30)
		local now = GetTime()
		Mock.Reload()
		eq(GetTime(), now)
		eq(UnitLevel("party1"), 42)
		eq(UnitName("player"), "Testchar")
	end)

	it("the slash commands work again after a reload", function()
		Mock.Reload()
		Mock.ClearOutput()
		truthy(Mock.Slash("/azp help"))
		contains(output(), "Commands (/azp or /prestige):")
	end)

	it("fires PLAYER_LOGOUT, then the login events with isReloadingUi", function()
		local function entering()
			for _, e in ipairs(Mock.fired) do
				if e[1] == "PLAYER_ENTERING_WORLD" then return e end
			end
		end
		deepEq(entering(), { "PLAYER_ENTERING_WORLD", true, false }, "the first login")
		local seen = {}
		local frame = CreateFrame("Frame")
		frame:RegisterEvent("PLAYER_LOGOUT")
		frame:SetScript("OnEvent", function(_, event) seen[#seen + 1] = event end)
		Mock.Reload()
		deepEq(seen, { "PLAYER_LOGOUT" })
		deepEq(entering(), { "PLAYER_ENTERING_WORLD", false, true })
		deepEq({ Mock.fired[1][1], Mock.fired[2][1] }, { "ADDON_LOADED", "PLAYER_LOGIN" })
	end)

	it("refuses SavedVariables the client could not store, and keeps what was on disk", function()
		AzerothPrestigeDB = { ok = true }
		Mock.Reload()
		AzerothPrestigeDB = { handler = function() end }
		contains(raises(function() Mock.Reload() end), "cannot be saved")
		contains(Mock.world.disk.account.AzerothPrestigeDB, "ok")
		AzerothPrestigeDB = { hidden = Mock.SECRET }
		contains(raises(function() Mock.Reload() end), "cannot be saved")
	end)

	it("another character of the account has its own per-character data and shares the account's", function()
		AzerothPrestigeDB = { shared = 1 }
		AzerothPrestigeCharDB = { owner = "Testchar" }
		Mock.Relog(3600, function() Mock.player.name = "Altchar" end)
		eq(AzerothPrestigeDB.shared, 1)
		isNil(AzerothPrestigeCharDB.owner, "a fresh per-character variable")
		eq(AzerothPrestigeCharDB.charKey, "Altchar-TestRealm")
		AzerothPrestigeCharDB = { owner = "Altchar" }
		AzerothPrestigeDB.shared = 2
		local now = GetServerTime()
		Mock.Relog(60, function() Mock.player.name = "Testchar" end)
		eq(GetServerTime(), now + 60)
		eq(AzerothPrestigeCharDB.owner, "Testchar")
		eq(AzerothPrestigeDB.shared, 2)
	end)

	it("a test can put saved data on disk before the addon loads", function()
		T.boot(function(M)
			M.SetSavedVariables{ AzerothPrestigeDB = { schema = 1, settings = { kept = true } },
				AzerothPrestigeCharDB = { schema = 99 } }
		end)
		eq(AzerothPrestigeDB.settings.kept, true)
		eq(AzerothPrestigeCharDB.schema, 99)
		contains(raises(function() Mock.SetSavedVariables{ OtherDB = {} } end), "does not declare")
	end)
end)


---------------------------------------------------------------------------------------------------------------------
-- The saved data does not load (issue #116)
---------------------------------------------------------------------------------------------------------------------
describe("saved data that does not load", function()
	-- Damaged in many ways, and with a schema to migrate: a load that stops half-way has already repaired some of it.
	local function damaged()
		return { schema = 1, settings = 5, myChars = { ["Oldalt-TestRealm"] = true, ["Oldmain-TestRealm"] = { guid = 5 } } },
			{ schema = 1, charKey = "Testchar-TestRealm", rv = 0, points = { DEL = "lots", PAT = 320 },
				peak = { PAT = 4, GP = 0.5 }, ledger = { { id = "", t = -1 }, "x",
					{ id = "9f3a0c1d2b4e5f60", t = 1764200000, r = "DEL_BOSS", k = "enc:1", pp = 55, c = { o = "Quillon-MoonGuard" } } },
				oneTime = { ["PAT_FLIGHT:node:23"] = "never" }, compact = { broken = 3 }, boost = { spans = 3 } }
	end

	-- The load stops with an error after it has gone through the whole data of the character.
	local function breakLoad(ns)
		ns.Log.echo = false   -- as in a release: the chat holds only what the player reads
		local sanitize = ns.Config.Sanitize
		ns.Config.Sanitize = function(scope, db, now)
			local n = sanitize(scope, db, now)
			if scope == "char" then error("AzerothPrestige: the load broke for Quillon-MoonGuard") end
			return n
		end
	end

	local function bootBroken(setup)
		T.boot(function(M)
			local account, char = damaged()
			M.SetSavedVariables{ AzerothPrestigeDB = account, AzerothPrestigeCharDB = char }
			M.world.afterLoad = breakLoad
			if setup then setup(M) end
		end)
	end

	local TEXT = "Azeroth Prestige: Your saved data could not be loaded, so nothing is counted now."

	it("gives the error to the client's handler once, says it at login and starts nothing", function()
		local ready = 0
		bootBroken(function(M)
			M.world.afterLoad = function(ns)
				breakLoad(ns)
				ns.Bus:On("CORE_READY", function() ready = ready + 1 end)
			end
		end)
		eq(#Mock.errors, 1)
		contains(Mock.errors[1].message, "the load broke")
		Mock.ClearErrors()
		eq(#Mock.output, 1, "one line at login")
		contains(output(), TEXT)
		contains(output(), "/azp debug")
		eq(ready, 0)
		clear()
		NS.addon:OnEnable()
		eq(#Mock.output, 0, "once per session")
	end)

	it("every command but debug answers with that line alone, in both languages, without an error", function()
		for lang, text in pairs({ enUS = TEXT, itIT = "Azeroth Prestige: Non è stato possibile caricare i tuoi dati salvati" }) do
			bootBroken(function(M)
				M.player.locale = lang
				M.features = { network = true }
			end)
			Mock.ClearErrors()
			for _, line in ipairs({ "/azp", "/azp help", "/azp stats", "/azp stats delver", "/azp privacy", "/azp sim DEL_BOSS 5",
				"/azp sim clear", "/azp export content", "/azp where", "/azp celebrate test material", "/azp nope",
				"/prestige", "/prestige stats" }) do
				clear()
				truthy(Mock.Slash(line), line)
				eq(#Mock.output, 1, lang .. " " .. line)
				contains(output(), text, line)
				eq(#Mock.errors, 0, line)
			end
		end
	end)

	it("/azp debug gives a whole report: the error, that nothing was loaded, and no name", function()
		bootBroken()
		Mock.ClearErrors()
		for _, line in ipairs({ "/azp debug", "/prestige debug" }) do
			clear()
			truthy(Mock.Slash(line))
			contains(output(), "Diagnostic report opened")
			local text = NS.Diagnostics.Box().edit:GetText()
			contains(text, "the load broke for")
			contains(text, "The saved data DID NOT LOAD")
			contains(text, "AzerothPrestigeCharDB: table, schema 1")
			contains(text, "== Ledger ==")
			falsy(text:find("withheld", 1, true), "nothing is withheld")
			falsy(text:find("section failed", 1, true))
			for _, name in ipairs({ "Quillon", "MoonGuard", "Oldalt", "Oldmain", "Testchar" }) do
				falsy(text:find(name, 1, true), name)
			end
			eq(#Mock.errors, 0)
		end
	end)

	it("leaves the saved data as it was, through the commands, an hour of play and the logout", function()
		bootBroken(function(M) M.features = { network = true, badges = true } end)
		Mock.ClearErrors()
		local before = { account = Mock.savedText.AzerothPrestigeDB, char = Mock.savedText.AzerothPrestigeCharDB }
		local account, char = damaged()
		deepEq(AzerothPrestigeDB, account)
		deepEq(AzerothPrestigeCharDB, char)
		for _, line in ipairs({ "/azp debug", "/azp stats", "/azp sim DEL_BOSS 5", "/azp sim clear", "/prestige" }) do Mock.Slash(line) end
		Mock.Fire("QUEST_TURNED_IN", 5, 100, 0)
		Mock.Advance(3600)
		eq(#Mock.errors, 0)
		Mock.world.afterLoad = nil
		Mock.Reload()
		-- the next session, whose load works, got what the player had: Mock.savedText is the text read at its start
		eq(Mock.savedText.AzerothPrestigeDB, before.account)
		eq(Mock.savedText.AzerothPrestigeCharDB, before.char)
		isNil(NS.Config.loadError)
		eq(AzerothPrestigeCharDB.schema, NS.Config.SCHEMA)
		eq(AzerothPrestigeCharDB.points.PAT, 320)
		eq(#AzerothPrestigeCharDB.ledger, 1)
		clear()
		Mock.Slash("/azp stats")
		contains(output(), "Your Prestige:")
	end)

	it("creates nothing on a fresh install whose load fails", function()
		T.boot(function(M) M.world.afterLoad = breakLoad end)
		Mock.ClearErrors()
		isNil(AzerothPrestigeDB)
		isNil(AzerothPrestigeCharDB)
		truthy(Mock.Slash("/azp debug"))
		contains(NS.Diagnostics.Box().edit:GetText(), "AzerothPrestigeCharDB: nil")
	end)

	it("keeps the commands when Config.Load itself raises, whatever it raises", function()
		for _, what in ipairs({ "text", "table", "nothing" }) do
			T.boot(function(M)
				M.world.afterLoad = function(ns)
					ns.Config.Load = function() error(what == "table" and {} or what == "text" and "bad" or nil) end
				end
			end)
			Mock.ClearErrors()
			truthy(Mock.Slash("/azp debug"), what)
			contains(NS.Diagnostics.Box().edit:GetText(), "The saved data DID NOT LOAD", what)
			clear()
			truthy(Mock.Slash("/prestige"), what)
			contains(output(), TEXT, what)
			eq(#Mock.errors, 0, what)
		end
	end)
end)
