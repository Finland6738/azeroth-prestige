-- The report of /azp debug (SPEC-01 §9.7.15, SPEC-10 §20.2, ADR 0010 point 7): AzerothLib-Report-1.0 makes it,
-- Core/Diagnostics.lua gives it the names to hide, the "Client" section and the wrapped error handler, and shows it in
-- the copy box. Above all: it holds no character name, realm name, account name or folder of the player's PC, in English
-- and on an Italian client. The group "what stays hidden" was written on the report before AzerothLib-Report (step
-- L.7) and passed there.
-- Partly adapted from Azeroth Accord (Tests/test_report.lua), same owner, GPL-3.0 (ADR 0013).

local function D() return NS.Diagnostics end
local function report() return NS.Report:Text() end

-- Made-up personal folders, put together here so that tools/check_docs.py does not take them for real ones.
local UNIX, MAC = "/ho" .. "me/", "/Us" .. "ers/"

local function fails(text, needle, what)
	if text:find(needle, 1, true) then
		fail("the report holds '" .. needle .. "'" .. (what and (" (" .. what .. ")") or "") .. ":\n" .. text)
	end
end

-- An error of this addon, as the game gives it to its error handler.
local function gameError(message)
	geterrorhandler()("AzerothPrestige: " .. message)
	Mock.ClearErrors()
end

---------------------------------------------------------------------------------------------------------------------
-- What the player must never post: made-up names everywhere a name can be
---------------------------------------------------------------------------------------------------------------------
local function entry(renamedTo) return { firstSeen = 1, lastSeen = 1, publicAlt = false, renamedTo = renamedTo } end

-- A character of a client with realm names, with another one and a renamed one on the account.
local function named(M)
	M.player.name = "Quillon"
	M.player.realm = "Moon Guard"
	M.SetSavedVariables{ AzerothPrestigeDB = { schema = 1, settings = {}, myChars = {
		["Altrude-MoonGuard"] = entry(),
		["Oldname-Silvermoon"] = entry("Newname-Thunderhorn"),
	} } }
end

-- A character of WoW Forever, which gives no realm name and a surname.
local function forever(M)
	M.player.name, M.player.realm, M.player.surname = "Quillon", "", "Duskmantle"
	M.SetSavedVariables{ AzerothPrestigeDB = { schema = 1, settings = {}, myChars = {
		["Altrude-Brightwater-Forever"] = entry(),
		["Oldname-Forever"] = entry("Newname-Stormsong-Forever"),
	} } }
end

-- Someone met: the counterpart and a witness of an event of the ledger.
local function meet(opponent, witness)
	truthy(NS.Ledger:Record("VAN_DUEL_WIN", "opp:" .. opponent, { o = opponent }, { w = { witness } }))
end

-- Puts each text in a section of the report, in an error of the game, in an error of a listener and in a logged line.
local function everywhere(texts)
	NS.addon:AddDebugSection("Careless", function() return texts end)
	gameError(table.concat(texts, " ; "):sub(1, 280))
	NS.Bus:On("CONFIG_CHANGED", function() error(texts[#texts]) end)
	NS.Bus:Emit("CONFIG_CHANGED", "x")
	NS.Log.Error("Test", "%s", texts[1])
end

local function hidden(text, secrets)
	for _, secret in ipairs(secrets) do fails(text, secret) end
end

describe("what stays hidden", function()
	it("the character, its realm in both forms, the characters of the account and the ledger", function()
		T.boot(named)
		meet("Rivalis-Silvermoon", "Witnessa-Ravencrest")
		everywhere({
			"Quillon-MoonGuard did it", "Quillon of Moon Guard", "Quillon on MoonGuard.", "(Quillon) and Quillon's",
			"Altrude and Oldname, Silvermoon", "Newname-Thunderhorn", "Rivalis and Witnessa of Ravencrest",
			"Altrude-MoonGuard; Oldname-Silvermoon; Rivalis-Silvermoon; Witnessa-Ravencrest",
		})
		hidden(report(), { "Quillon", "Moon Guard", "MoonGuard", "Altrude", "Oldname", "Silvermoon", "Newname",
			"Thunderhorn", "Rivalis", "Witnessa", "Ravencrest" })
	end)

	it("the name and surname of a WoW Forever character, of the account and of the ledger", function()
		T.boot(forever)
		meet("Rivalis-Emberfall-Forever", "Witnessa-Forever")
		everywhere({
			"Quillon Duskmantle, Quillon-Duskmantle and Quillon-Duskmantle-Forever", "Duskmantle's and Quillon",
			"Altrude Brightwater, Altrude-Brightwater-Forever, Oldname-Forever", "Newname-Stormsong",
			"Rivalis Emberfall and Witnessa",
		})
		local text = report()
		hidden(text, { "Quillon", "Duskmantle", "Altrude", "Brightwater", "Oldname", "Newname", "Stormsong", "Rivalis",
			"Emberfall", "Witnessa" })
		contains(text, "(WoW Forever)", "the realm of the keys is no one's name")
	end)

	it("every player GUID", function()
		everywhere({ "guid Player-1-0000A001", "Player-4321-0AB1C2D3 and Player-1-0000A001." })
		hidden(report(), { "Player-1-", "Player-4321", "0000A001", "0AB1C2D3" })
	end)

	it("every folder of the player's PC and the account's folder, in the errors of the game and of a section", function()
		local cases = {
			{ "C:\\Games\\World of Warcraft\\_forever_\\Interface\\AddOns\\AzerothPrestige\\Core\\Log.lua:12: marker1",
				{ "Games", "World of Warcraft", "_forever_" } },
			{ "d:/Games/World of Warcraft/_forever_/Interface/AddOns/AzerothPrestige/Core/Log.lua:12: marker2",
				{ "Games", "World of Warcraft", "_forever_" } },
			{ UNIX .. "janedoe/wow/Interface/AddOns/AzerothPrestige/Core/Log.lua:1: marker3", { "janedoe", "wow/" } },
			{ "marker4 cannot open D:\\My Folder\\Jane Doe\\file.txt: denied", { "My Folder", "Jane", "Doe" } },
			{ "marker5 cannot open E:/Jane Doe/x.lua", { "Jane", "Doe" } },
			{ "marker6 at " .. MAC .. "janedoe/Documents/x", { "janedoe", "Documents" } },
			{ "marker7 at " .. UNIX .. "janedoe/x", { "janedoe" } },
			{ "marker8 '" .. "C:" .. MAC .. "Jane Doe/x.lua' failed", { "Jane", "Doe" } },
			{ "marker9 WTF\\Account\\12345#1\\SavedVariables\\X.lua:3: y", { "12345" } },
			{ "marker10 WTF/Account/JANEDOE/SavedVariables/X.lua:3: y", { "JANEDOE" } },
			{ "marker11 WTF/Account/JANEDOE", { "JANEDOE" } },
			{ "marker12 C:/Games/_forever_/WTF/Account/JANEDOE/Silvermoon/Quillon/SavedVariables/X.lua: z",
				{ "JANEDOE", "Silvermoon", "Quillon", "_forever_" } },
			{ "marker13 \"D:\\Jane Doe\\a b\\c.dll\" refused", { "Jane", "Doe" } },
		}
		for i, case in ipairs(cases) do
			T.boot(named)
			gameError(case[1])
			local text = report()
			contains(text, "marker" .. i)
			hidden(text, case[2])
			T.boot(named)
			NS.addon:AddDebugSection("Broken", function() error(case[1], 0) end)
			text = report()
			contains(text, "marker" .. i)
			hidden(text, case[2])
		end
	end)

	it("on an Italian client, in the box and in the chat too", function()
		local function italian(M) named(M); M.player.locale = "itIT" end
		T.boot(italian)
		everywhere({ "Quillon-MoonGuard did it" })
		truthy(D().Show())
		hidden(D().Box().edit:GetText(), { "Quillon", "MoonGuard" })
		T.boot(italian)
		CreateFrame = function() error("no frames") end
		everywhere({ "Quillon-MoonGuard did it" })
		Mock.ClearOutput()
		falsy(D().Show())
		local chat = table.concat(Mock.PlainOutput(), "\n")
		hidden(chat, { "Quillon", "MoonGuard" })
		contains(chat, "did it")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The names, as AzerothLib-Report shows them
---------------------------------------------------------------------------------------------------------------------
describe("names", function()
	before_boot(named)

	it("are numbered, the same name with the same number, in a text", function()
		eq(NS.Report:Clean("Quillon met Altrude and Quillon on Moon Guard (MoonGuard)."),
			"<name 1> met <name 2> and <name 1> on <name 3> (<name 3>).")
		eq(NS.Report:Clean("Quillon-MoonGuard."), "<name 1>-<name 2>.")
	end)

	it("hide whole words only, in any capitals", function()
		eq(NS.Report:Clean("quillon met Quillonette"), "<name 1> met Quillonette")
		eq(NS.Report:Clean("guid Player-1-0000A001"), "guid <guid>")
		eq(NS.Report:Clean(""), "")
	end)

	it("hide name and surname of WoW Forever and keep the word Forever, a real realm is hidden", function()
		T.boot(forever)
		-- "Forever" written right after a name is taken for one more part of it; on its own it stays
		eq(NS.Report:Clean("Quillon Duskmantle, Quillon-Duskmantle and Quillon-Duskmantle-Forever on WoW Forever"),
			"<name 1> <name 2>, <name 1>-<name 2> and <name 1>-<name 2>-<name 3> on WoW Forever")
		-- the key of someone the list does not hold keeps it
		eq(NS.Report:Clean("Carl-Forever on WoW Forever"), "<name 1>-Forever on WoW Forever")
		T.boot(function(M) M.player.name, M.player.realm = "Quillon", "Stormrage" end)
		eq(NS.Report:Clean("Quillon on Stormrage, WoW Forever"), "<name 1> on <name 2>, WoW Forever")
	end)

	it("hide a surname the client gives after the login", function()
		T.boot(function(M) M.player.name, M.player.realm = "Quillon", "" end)
		contains(NS.Report:Clean("Duskmantle"), "Duskmantle")
		Mock.player.surname = "Duskmantle"
		eq(NS.Report:Clean("Duskmantle"), "<name 1>")
	end)

	it("hide the surname also before the world, while it is not sure yet", function()
		local early
		T.boot(function(M)
			forever(M)
			M.world.beforeWorld = function()
				isNil(NS.Compat.Player.Surname())
				early = NS.Report:Clean("Quillon and Duskmantle")
			end
		end)
		eq(early, "<name 1> and <name 2>")
	end)

	it("hide the guild of the player", function()
		contains(NS.Report:Clean("in Lamplighters"), "Lamplighters")
		Mock.player.guild = "Lamplighters"
		eq(NS.Report:Clean("in Lamplighters"), "in <name 1>")
	end)

	-- A list that lacks a part would look complete: nothing is shown instead.
	it("withhold the whole report when the saved data cannot be read", function()
		local breaks = {
			function() NS.Config.Account = function() error("Altrude is broken") end end,
			function() NS.Config.Account = function() return nil end end,
			function() NS.Config.Char = function() return nil end end,
			function() NS.Config.db.account.myChars = 5 end,
			function() NS.Config.db.char.ledger = 5 end,
			function() LibStub("AzerothLib-Client-1.0").Names = function() error("broken") end end,
		}
		for i, break_ in ipairs(breaks) do
			T.boot(named)
			NS.Log.Error("Test", "Altrude and Quillon")
			break_()
			local text = report()
			contains(text, "<withheld>", "case " .. i)
			contains(text, "AzerothPrestige dev")
			hidden(text, { "Altrude", "Quillon", "== Client ==" })
			eq(NS.Report:Clean("Altrude"), "<withheld>")
			eq(#Mock.errors, 0)
		end
	end)

	it("hide the others when one entry of the saved data is of the wrong kind", function()
		NS.Config.db.char.ledger[1] = { id = "x", t = 1, c = 5, w = { 7, "Witnessa-Ravencrest", {} } }
		NS.Config.db.account.myChars[5] = true
		eq(NS.Report:Clean("Witnessa"), "<name 1>")
		contains(report(), "== Client ==")
	end)

	it("take each character once, so only more than 20000 different ones withhold the report", function()
		local function witnesses(n, name)
			local w = {}
			for i = 1, n do w[i] = name(i) end
			NS.Config:Char().ledger[1] = { id = "x", t = 1, w = w }
		end
		witnesses(30000, function() return "Witnessa-Ravencrest" end)
		eq(NS.Report:Clean("Witnessa"), "<name 1>")
		witnesses(2000, function(i) return "Witness" .. i .. "x-Ravencrest" end)
		eq(NS.Report:Clean("Witness1999x"), "<name 1>")
		witnesses(20001, function(i) return "Witness" .. i .. "x-Ravencrest" end)
		local text = report()
		contains(text, "<withheld>")
		contains(text, "more than 20000 names")
		hidden(text, { "Quillon", "Witness1" })
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Paths
---------------------------------------------------------------------------------------------------------------------
describe("paths", function()
	it("keep the message after them, and hide the whole path (defect 4 of the plan)", function()
		eq(NS.Report:Clean("cannot open D:\\Games\\file.lua because it is locked"),
			"cannot open <path> because it is locked")
		eq(NS.Report:Clean("D:/Games/Jane O'Neil/x.lua"), "<path>")
	end)

	it("keep the folder of the addons, and name the account's folder without the account", function()
		eq(NS.Report:Clean("C:\\Games\\_forever_\\Interface\\AddOns\\AzerothPrestige\\Core\\Log.lua:12: boom"),
			"Interface\\AddOns\\AzerothPrestige\\Core\\Log.lua:12: boom")
		eq(NS.Report:Clean("WTF\\Account\\12345#1\\SavedVariables\\X.lua:3: y"),
			"WTF\\Account\\<account>\\SavedVariables\\X.lua:3: y")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Errors
---------------------------------------------------------------------------------------------------------------------
describe("the errors", function()
	it("count a repeated one once, also with another between, and keep the last ten different ones", function()
		NS.Report:Error("same")
		NS.Report:Error("other")
		NS.Report:Error("same")
		eq(NS.Report:Count(), 2)
		eq(NS.Report:Errors()[1].message, "same")
		eq(NS.Report:Errors()[1].count, 2)
		for i = 1, 15 do NS.Report:Error("error " .. i) end
		eq(NS.Report:Count(), 10)
		eq(NS.Report:Errors()[1].message, "error 15")
		eq(NS.Report:Errors()[10].message, "error 6")
	end)

	it("are collected from the game's error handler for the addon's files only, and passed on", function()
		geterrorhandler()("Interface/AddOns/AzerothPrestige/Core/Log.lua:1: ours")
		geterrorhandler()("Interface/AddOns/OtherAddon/x.lua:1: theirs")
		geterrorhandler()(Mock.SECRET)
		eq(NS.Report:Count(), 1)
		eq(NS.Report:Errors()[1].message, "Interface/AddOns/AzerothPrestige/Core/Log.lua:1: ours")
		eq(#Mock.errors, 3, "the previous handler still gets them all")
		Mock.ClearErrors()
		falsy(D().Install(), "once")
	end)

	it("include those logged by the addon, without a stack", function()
		NS.Log.Error("Ledger", "broken %d", 7)
		NS.Log.Warn("Ledger", "only a warning")
		eq(NS.Report:Count(), 1)
		eq(NS.Report:Errors()[1].message, "Ledger: broken 7")
		isNil(NS.Report:Errors()[1].stack)
	end)

	it("take anything", function()
		NS.Report:Error(Mock.SECRET)
		eq(NS.Report:Errors()[1].message, "<secret>")
		eq(NS.Report:Clean(Mock.SECRET), "<secret>")
		eq(#Mock.errors, 0)
	end)

	it("do without an error handler API", function()
		T.boot(function() geterrorhandler, seterrorhandler = nil, nil end)
		falsy(D().Install())
		contains(report(), "AzerothPrestige dev")
		eq(#Mock.errors, 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
local function titles(text)
	local out = {}
	for title in ("\n" .. text):gmatch("\n== (.-) ==") do out[#out + 1] = title end
	return out
end

describe("the report", function()
	it("has the header of the library and the facts of the client and the build in the section Client", function()
		local text = report()
		contains(text, "AzerothPrestige dev\nclient 1.60.1, build 70170, interface 16001\n\n== Errors: none ==\n")
		contains(text, "\n\n== Client ==\naddon: dev (development build)\nclient: 1.60.1 (build 70170)\n"
			.. "interface: 16001 (WoW Forever)\nlocale: enUS\nrealm type: unknown (not Hardcore)\n"
			.. "switches on: adventurer, artisan, backfill, backup, celebrations, delver, pathfinder, ui\n\n")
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

	it("has the errors first, then Client and every section of the modules in order", function()
		NS.Report:Error("boom")
		NS.Report:Error("boom")
		local text = report()
		contains(text, "== Errors: 1 different, 2 in all ==\nx2 from 0 s to 0 s: boom\n")
		local all = titles(text)
		deepEq(all, { "Errors: 1 different, 2 in all", "Client", "Log", "Events", "Timers", "Restrictions",
			"Saved data", "Time played", "Boost", "Ledger", "Profiles", "Network", "Tracker delver", "Tracker adventurer",
			"Tracker pathfinder", "Tracker artisan", "Backfill", "Celebrations", "Badges", "Chat badges", "Celebration player", "Theme" })
		eq(#NS.addon.debugSections, #all - 2, "each one registered is there")
		contains(text, "schema found 2, current 2, about ")
		contains(text, "combat=false")
		contains(text, "BOOSTED: false")
		contains(text, "listener(s)")
		contains(text, "Timers: ")
		contains(text, "Events: 0")
	end)

	it("takes a section added later at its end, and a second function under the same title in its place", function()
		NS.addon:AddDebugSection("Late", function() return { "first" } end)
		NS.addon:AddDebugSection("Log", function() return { "replaced" } end)
		local text = report()
		local all = titles(text)
		eq(all[#all], "Late")
		eq(all[3], "Log")
		contains(text, "== Log ==\nreplaced\n")
	end)

	it("says the read-only state", function()
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } } end)
		contains(report(), "READ-ONLY (newer schema)")
	end)

	it("reports a failing section instead of raising, and survives secrets", function()
		NS.addon:AddDebugSection("Broken", function() error("no lines") end)
		NS.addon:AddDebugSection("Secret", function() return { Mock.SECRET } end)
		NS.addon:AddDebugSection("Empty", function() return {} end)
		NS.addon:AddDebugSection("Nothing", function() return nil end)
		NS.addon:AddDebugSection("After", function() return { "still here" } end)
		local text = report()
		matches(text, "== Broken ==\nerror: [^\n]*no lines")
		contains(text, "== Secret ==\n<secret>")
		contains(text, "== Empty ==\n(nothing)")
		contains(text, "== After ==\nstill here")
		fails(text, "== Nothing ==")
		eq(#Mock.errors, 0)
	end)

	it("survives a client whose APIs answer with secrets", function()
		GetBuildInfo = function() return Mock.SECRET, Mock.SECRET, Mock.SECRET, Mock.SECRET end
		GetLocale = function() return Mock.SECRET end
		local text = report()
		contains(text, "client ?, build ?, interface ?")
		contains(text, "client: unknown (build unknown)")
		contains(text, "locale: unknown")
		eq(#Mock.errors, 0)
	end)

	it("is withheld, without an error, by a client that says everything is secret", function()
		issecretvalue = function() return true end
		contains(report(), "<withheld>")
		eq(#Mock.errors, 0)
	end)

	it("cuts a very long report on its last sections", function()
		NS.addon:AddDebugSection("Long", function()
			local lines = {}
			for i = 1, 2000 do lines[i] = string.rep("x", 50) end
			return lines
		end)
		local text = report()
		truthy(#text <= 30000, "length " .. #text)
		contains(text, "== Client ==")
		contains(text, "... report cut at 30000 bytes")
	end)

	-- Context keys such as "rc:12345#6789abcd" would be taken for BattleTags and lose their digits. No line of the report
	-- holds one: the trackers log only rule ids and reasons.
	it("holds no key of the ledger, so no id looks like a BattleTag", function()
		truthy(NS.Config:Set("account.settings.logLevel", "debug"))
		local tracker = NS.Trackers.Get("artisan")
		local key = NS.Trackers.Key("rc", 12345, "6789abcd")
		for _ = 1, 2 do
			tracker:Record("ART_CRAFT", key)
			tracker:Record("ART_CRAFT", key .. "#")
			NS.Ledger:Record("ADV_QUEST_N", "q:55012", { l = 10 })
		end
		truthy(#NS.Config:Char().ledger > 0, "recorded")
		local text = report()
		contains(text, "not recorded: ")
		fails(text, "#")
		fails(text, "<battletag>")
		fails(text, "55012")
		fails(text, "12345")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The copy box and the chat
---------------------------------------------------------------------------------------------------------------------
describe("the copy box", function()
	it("shows the report ready to copy, again with a fresh one, and closes with Escape", function()
		truthy(D().Show())
		local box = D().Box()
		contains(box.edit:GetText(), "AzerothPrestige dev")
		truthy(box.edit:HasFocus())
		eq(box.edit._highlighted, true)
		Mock.TypeInto(box.edit, "typed over")
		contains(box.edit:GetText(), "AzerothPrestige dev")
		Mock.RunScript(box.edit, "OnEscapePressed")
		falsy(box:IsShown())
		NS.Report:Error("later")
		truthy(D().Show())
		eq(D().Box(), box)
		truthy(box:IsShown())
		contains(box.edit:GetText(), "later")
	end)

	it("keeps a | as it is, and the chat without a box doubles it", function()
		NS.addon:AddDebugSection("Pipe", function() return { "a | b" } end)
		truthy(D().Show())
		contains(D().Box().edit:GetText(), "== Pipe ==\na | b")
		T.boot()
		CreateFrame = function() error("no frames") end
		Mock.ClearOutput()
		falsy(D().ShowText("a | b"))
		local raw = {}
		for _, line in ipairs(Mock.output) do raw[#raw + 1] = line end
		contains(table.concat(raw, "\n"), "a || b")
	end)

	it("without a box the chat gets 30 lines at most, then one that says how many were left out", function()
		local function text(n)
			local list = {}
			for i = 1, n do list[i] = "line " .. i end
			return table.concat(list, "\n")
		end
		for lang, note in pairs({ enUS = "The copy window could not open: %d more line(s) left out.",
			itIT = "La finestra di copia non si è aperta: altre righe lasciate fuori %d." }) do
			T.boot(function(M) M.player.locale = lang end)
			CreateFrame = function() error("no frames") end
			NS.Log.echo = false
			for _, case in ipairs({ { 1000, 970 }, { 31, 1 } }) do
				Mock.ClearOutput()
				local ok, left = D().ShowText(text(case[1]))
				falsy(ok)
				eq(left, case[2])
				eq(#Mock.output, 31)
				eq(Mock.output[1], "Azeroth Prestige: line 1")
				eq(Mock.output[30], "Azeroth Prestige: line 30")
				contains(Mock.output[31], note:format(case[2]))
				contains(Mock.output[31], "/reload")
			end
			for _, n in ipairs({ 1, 30 }) do
				Mock.ClearOutput()
				local ok, left = D().ShowText(text(n))
				falsy(ok)
				eq(left, 0)
				eq(#Mock.output, n, "a short text is whole, with no note")
			end
			Mock.ClearOutput()
			D().ShowText(text(30) .. "\n")
			eq(#Mock.output, 30, "the newline at the end is not a line")
		end
		eq(#Mock.errors, 0)
	end)

	it("opens a text with a line above it, and tells once who had the box that it is lost", function()
		local lost, other = 0, 0
		local function mine() lost = lost + 1 end
		truthy(D().Open("one", "A title", "A line", mine))
		local box = D().Box()
		eq(box.title:GetText(), "A title")
		eq(box.note:GetText(), "A line")
		local _, _, _, _, low = box.scroll:GetPoint(1)
		truthy(D().Open("two", "A title", "A line", mine))
		eq(lost, 0, "the same one goes on")
		truthy(D().Open("three", nil, nil, function() other = other + 1 end))
		eq(lost, 1)
		eq(box.note:GetText(), "")
		local _, _, _, _, high = box.scroll:GetPoint(1)
		truthy(high > low, "without a line the text has its place")
		box:Hide()
		box:Hide()
		eq(other, 1)
		eq(lost, 1)
		D().Open("four", nil, nil, mine)
		UIParent:Hide()
		UIParent:Show()
		eq(lost, 1, "hidden with the whole interface it is still there")
		D().Show()
		eq(lost, 2)
		D().Show()
		eq(lost, 2)
	end)

	it("a box that never had a line above it has none made", function()
		D().Show()
		isNil(D().Box().note)
	end)

	it("creates no global", function()
		D().Show()
		for _, name in ipairs(Mock.NewGlobals()) do
			falsy(name:find("Diagnostic", 1, true), name)
			falsy(name:find("Report", 1, true), name)
		end
	end)
end)
