-- Core/Diagnostics.lua (M1.10, SPEC-01 §9.7.15, ADR 0010 point 7): the error buffer and the wrapped error handler,
-- CleanError, the report of /azp debug (client, switches, saved data, restrictions, timers, listeners, last errors),
-- the copy box, and above all that the report holds no character name, realm name or folder of the player's PC, in
-- English and on an Italian client.
-- Partly adapted from Azeroth Accord (Tests/test_report.lua), same owner, GPL-3.0 (ADR 0013).

local function D() return NS.Diagnostics end
local function report() return D().Report() end

-- Made-up personal folders, put together here so that tools/check_docs.py does not take them for real ones.
local UNIX, MAC = "/ho" .. "me/", "/Us" .. "ers/"

local function fails(text, needle)
	if text:find(needle, 1, true) then fail("the report holds '" .. needle .. "':\n" .. text) end
end

describe("CleanError", function()
	it("removes the folders of the player's PC", function()
		local C = D().CleanError
		eq(C("C:\\Games\\World of Warcraft\\_forever_\\Interface\\AddOns\\AzerothPrestige\\Core\\Log.lua:12: boom"),
			"AzerothPrestige/Core/Log.lua:12: boom")
		eq(C(UNIX .. "someone/wow/Interface/AddOns/AzerothPrestige/Core/Log.lua:1: x"),
			"AzerothPrestige/Core/Log.lua:1: x")
		eq(C("Interface\\AddOns\\AzerothPrestige\\Core\\Log.lua:1: x"), "AzerothPrestige/Core/Log.lua:1: x")
		eq(C("cannot open D:\\My Folder\\Jane Doe\\file.txt: denied"), "cannot open <path>: denied")
		eq(C("WTF\\Account\\12345#1\\SavedVariables\\X.lua:3: y"),
			"WTF/Account/<account>/SavedVariables/X.lua:3: y")
		falsy(C("at " .. MAC .. "jane/Documents/x"):find("jane", 1, true))
		falsy(C("at " .. UNIX .. "jane/x"):find("jane", 1, true))
	end)

	it("keeps one line of a limited length, and takes anything", function()
		eq(D().CleanError("a\r\nb"), "a | b")
		eq(#D().CleanError(string.rep("x", 1000)), D().MAX_LENGTH)
		eq(D().CleanError(nil), "")
		eq(D().CleanError(42), "42")
		eq(D().CleanError(Mock.SECRET), "<secret>")
	end)
end)

describe("the error buffer", function()
	it("counts a repeated error once and keeps the last ten distinct ones", function()
		D().ClearErrors()
		D().Record("same")
		D().Record("same")
		eq(#D().Errors(), 1)
		eq(D().Errors()[1].count, 2)
		for i = 1, 15 do D().Record("error " .. i) end
		eq(#D().Errors(), D().MAX_ERRORS)
		eq(D().Errors()[D().MAX_ERRORS].text, "error 15")
		D().ClearErrors()
		eq(#D().Errors(), 0)
	end)

	it("collects the errors of the addon's files from the error handler, and passes them on", function()
		D().ClearErrors()
		geterrorhandler()("Interface/AddOns/AzerothPrestige/Core/Log.lua:1: ours")
		geterrorhandler()("Interface/AddOns/OtherAddon/x.lua:1: theirs")
		eq(#D().Errors(), 1)
		eq(D().Errors()[1].text, "AzerothPrestige/Core/Log.lua:1: ours")
		eq(#Mock.errors, 2, "the previous handler still gets both")
		Mock.ClearErrors()
		falsy(D().Install(), "once")
	end)

	it("takes the errors logged by the addon", function()
		D().ClearErrors()
		NS.Log.Error("Ledger", "broken %d", 7)
		eq(D().Errors()[1].text, "Ledger: broken 7")
	end)

	it("does without an error handler API", function()
		T.boot(function() geterrorhandler, seterrorhandler = nil, nil end)
		falsy(D().Install())
		contains(report(), "Azeroth Prestige diagnostics")
		eq(#Mock.errors, 0)
	end)
end)

describe("the report", function()
	it("has the facts of the client and the build", function()
		local text = report()
		for _, needle in ipairs({ "Azeroth Prestige diagnostics", "addon: dev (development build)",
			"client: 1.60.1 (build 70170)", "interface: 16001 (WoW Forever)", "locale: enUS",
			"realm type: unknown (not Hardcore)",
			"switches on: adventurer, artisan, backfill, celebrations, delver, pathfinder, ui" }) do
			contains(text, needle)
		end
	end)

	it("says Hardcore, a release build and the switches that are on", function()
		T.boot(function(M)
			M.player.realmType = "hardcore"
			M.features = { network = true }
		end)
		NS.Config.DEV = false
		local text = report()
		contains(text, "realm type: hardcore")
		contains(text, "(release build)")
		contains(text, "switches on: ")
		contains(text, "network")
	end)

	it("has the last errors first and then every section of the modules", function()
		D().ClearErrors()
		contains(report(), "== Last errors ==\nNo addon errors recorded this session")
		D().Record("boom")
		D().Record("boom")
		local sections = D().Collect()
		eq(sections[1].title, "Last errors")
		eq(sections[1].lines[1], "x2 boom")
		local titles = {}
		for _, s in ipairs(sections) do titles[s.title] = table.concat(s.lines, "\n") end
		for _, title in ipairs({ "Log", "Events", "Timers", "Restrictions", "Saved data", "Boost", "Ledger" }) do
			notNil(titles[title], title)
		end
		contains(titles["Saved data"], "schema found 2, current 2, about ")
		contains(titles.Restrictions, "combat=false")
		contains(titles.Boost, "BOOSTED: false")
		contains(titles.Events, "listener(s)")
		contains(titles.Timers, "Timers: ")
		contains(titles.Ledger, "Events: 0")
	end)

	it("says the read-only state", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } } end)
		contains(report(), "READ-ONLY (newer schema)")
	end)

	it("reports a failing section instead of raising, and survives secrets", function()
		NS.addon:AddDebugSection("Broken", function() error("no lines") end)
		NS.addon:AddDebugSection("Secret", function() return { Mock.SECRET } end)
		NS.addon:AddDebugSection("Nothing", function() return nil end)
		local text = report()
		contains(text, "== Broken ==\nerror: ")
		contains(text, "== Secret ==\n<secret>")
		contains(text, "== Nothing ==")
		eq(#Mock.errors, 0)
	end)

	it("survives a client whose APIs answer with secrets", function()
		issecretvalue = function() return true end
		local text = report()
		contains(text, "client: unknown (build unknown)")
		contains(text, "locale: unknown")
		eq(#Mock.errors, 0)
	end)

	it("cuts a very long report", function()
		NS.addon:AddDebugSection("Long", function()
			local lines = {}
			for i = 1, 2000 do lines[i] = string.rep("x", 50) end
			return lines
		end)
		local text = report()
		truthy(#text <= D().MAX_CHARS + 60)
		contains(text, "report cut at")
	end)
end)

-- A character with names everywhere: its own, an alt, a renamed one, counterparts and witnesses in the ledger, and
-- errors that quote them.
local NAMES = { "Quillon", "Altrude", "Oldname", "Rivalis", "Witnessa", "Zoë", "Moon Guard", "MoonGuard",
	"Silvermoon", "Player-1-0000A001" }

local function named(M)
	M.player.name = "Quillon"
	M.player.realm = "Moon Guard"
	M.SetSavedVariables{ AzerothPrestigeDB = { schema = 1, settings = {}, myChars = {
		["Altrude-MoonGuard"] = { firstSeen = 1, lastSeen = 1, publicAlt = false },
		["Oldname-Silvermoon"] = { firstSeen = 1, lastSeen = 1, publicAlt = false, renamedTo = "Zoë-Silvermoon" },
	} } }
end

local function fillNames()
	truthy(NS.Ledger:Record("VAN_DUEL_WIN", "opp:Rivalis-Silvermoon", { o = "Rivalis-Silvermoon" },
		{ w = { "Witnessa-Silvermoon" } }))
	for _, text in ipairs({
		"Quillon-MoonGuard did it", "Quillon of Moon Guard", "Altrude and Oldname", "Zoë, Rivalis and Witnessa",
		"realm MoonGuard / Silvermoon", "guid Player-1-0000A001",
		"C:\\Users\\Quillon\\WoW\\file.lua:1: boom",
	}) do
		NS.Log.Error("Test", "%s", text)
	end
	NS.addon:AddDebugSection("Careless", function() return { "me: Quillon-MoonGuard (Moon Guard)" } end)
	NS.Bus:On("CONFIG_CHANGED", function() error("Altrude broke Quillon") end)
	NS.Bus:Emit("CONFIG_CHANGED", "x")
end

local function noNames(text)
	for _, name in ipairs(NAMES) do fails(text, name) end
	contains(text, "<name>")
	contains(text, "<realm>")
	contains(text, "<guid>")
end

describe("names", function()
	before_boot(named)

	it("never appear in the report, in the box or in the chat", function()
		fillNames()
		noNames(report())
		truthy(D().Show())
		noNames(D().Box().edit:GetText())
		T.boot(named)
		CreateFrame = function() error("no frames") end
		fillNames()
		Mock.ClearOutput()
		falsy(D().Show())
		local chat = table.concat(Mock.PlainOutput(), "\n")
		-- the errors echoed to the chat by the development log came before Show; only the report counts
		chat = chat:sub((chat:find("Azeroth Prestige diagnostics", 1, true)))
		noNames(chat)
	end)

	it("never appear on an Italian client either", function()
		T.boot(function(M) named(M); M.player.locale = "itIT" end)
		fillNames()
		noNames(report())
	end)

	it("a report with no errors holds no name", function()
		local text = report()
		for _, name in ipairs(NAMES) do fails(text, name) end
		fails(text, "Testchar")
	end)

	it("hide the name and surname of a WoW Forever character, but not the word Forever", function()
		T.boot(function(M)
			M.player.name, M.player.realm, M.player.surname = "Quillon", "", "Duskmantle"
		end)
		NS.Log.Error("Test", "%s", "Quillon Duskmantle, Quillon-Duskmantle and Quillon-Duskmantle-Forever")
		local text = report()
		fails(text, "Quillon")
		fails(text, "Duskmantle")
		contains(text, "<name> <name>, <name> and <name>")
		contains(text, "(WoW Forever)", "the realm of the keys is no one's name")
	end)

	it("Redact hides whole words only", function()
		eq(D().Redact("Quillon met Quillonette"), "<name> met Quillonette")
		eq(D().Redact("Quillon-MoonGuard."), "<name>.")
		eq(D().Redact("(Zoë) Zoëy"), "(<name>) Zoëy")
		eq(D().Redact("on Moon Guard"), "on <realm>")
		eq(D().Redact(""), "")
		eq(D().Redact(nil), nil)
	end)
end)

describe("the copy box", function()
	it("shows the report ready to copy, again with a fresh one, and closes with Escape", function()
		truthy(D().Show())
		local box = D().Box()
		contains(box.edit:GetText(), "Azeroth Prestige diagnostics")
		truthy(box.edit:HasFocus())
		eq(box.edit._highlighted, true)
		Mock.TypeInto(box.edit, "typed over")
		contains(box.edit:GetText(), "Azeroth Prestige diagnostics")
		Mock.RunScript(box.edit, "OnEscapePressed")
		falsy(box:IsShown())
		D().Record("later")
		truthy(D().Show())
		eq(D().Box(), box)
		truthy(box:IsShown())
		contains(box.edit:GetText(), "later")
	end)

	it("creates no global", function()
		D().Show()
		for _, name in ipairs(Mock.NewGlobals()) do
			falsy(name:find("Diagnostic", 1, true), name)
		end
	end)
end)
