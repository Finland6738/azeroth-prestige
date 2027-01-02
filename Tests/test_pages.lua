-- Core/Pages.lua and Core/HiddenChannel.lua (S.3, SPEC-01 §9.7.17): a page is asked for by its id and the answer is yes or
-- no; who may open which page; and the addon with the window taken away: a badge, the menu of a player, a celebration and its
-- summary, /prestige and /azp work, raise nothing and offer no page that cannot open.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local JAINA = "Jaina-Ashgrove-Forever"

local function on(features)
	before_boot(function(M)
		M.features = { badges = true, ui = true, celebrations = true }
		for name, value in pairs(features or {}) do M.features[name] = value end
		M.SetServerTime(NOW)
		M.player.realm, M.player.surname = "", "Stormborn"
	end)
end

-- The files of the window: what is in UI/ and is not the look that badges and celebrations are made with.
local function isWindow(name)
	local file = name:match("^AzerothPrestige/UI/(.*)$")
	return file ~= nil and not file:find("^Widgets/") and file ~= "Theme.lua" and file ~= "Assets.lua"
		and file ~= "Motion.lua"
end

local function own() return NS.Config:MyCharKey() end
local function output() return table.concat(Mock.PlainOutput(), "\n") end

local function heard()
	local peak = { GP = 38 }
	for _, cat in ipairs(CATS) do peak[cat] = 1 end
	local ok, why = NS.ProfileStore:Beacon(JAINA, { v = math.floor((NOW - 1767225600) / 60), rv = 1, gp = 0, peak = peak,
		fc = 2, vr = 0, h = 1, fl = 0, av = { 0, 4, 0 } }, NOW)
	truthy(ok, tostring(why))
end

local function unit(id, name, more)
	local u = { name = name, surname = "Ashgrove", player = true }
	for k, v in pairs(more or {}) do u[k] = v end
	Mock.units.Set(id, u)
end

-- The entries in the menu of the character playing and in the one of a player we know.
local function entries()
	heard()
	unit("mouseover", "Jaina")
	Mock.units.Set("self", { name = "Testchar", player = true, isPlayerSelf = true })
	return Mock.menus.Open("MENU_UNIT_SELF", { unit = "self" }), Mock.menus.Open("MENU_UNIT_PLAYER", { unit = "mouseover" })
end

-- The toast of what waited for more than a day, on screen.
local function summary()
	Mock.LoadingScreen(false)
	Mock.Advance(2)
	local player = NS.CelebrationPlayer
	NS.CelebrationQueue.SetPlayer(nil)
	NS.Bus:Emit("PROMOTION", "DEL", 1, 9, GetServerTime())
	Mock.Advance(25 * 3600, 60)
	NS.CelebrationQueue.SetPlayer(player)
	Mock.Advance(1.5)
	eq(player.Current().level, "summary")
	return NS.CelebrationToast.Get()
end

describe("the registry of the pages", function()
	on()

	it("says no to an id nobody registered, and to no id", function()
		eq(NS.Pages.Can("nothing"), false)
		eq(NS.Pages.Ask("nothing"), false)
		eq(NS.Pages.Can(nil), false)
		eq(NS.Pages.Ask(nil), false)
	end)

	it("gives the key to the page, and opens it only while it says that it can", function()
		local can, opened = false, {}
		truthy(NS.Pages.Add("test", function(key) return can and key == "a" end, function(key) opened[#opened + 1] = key end))
		eq(NS.Pages.Ask("test", "a"), false)
		can = true
		eq(NS.Pages.Can("test", "b"), false)
		eq(NS.Pages.Ask("test", "b"), false)
		eq(NS.Pages.Can("test", "a"), true)
		deepEq(opened, {}, "asking beforehand opens nothing")
		eq(NS.Pages.Ask("test", "a"), true, "yes, whatever the page returns")
		deepEq(opened, { "a" })
	end)

	it("answers a plain no when a page gives nothing, replaces an id and refuses what is not a page", function()
		NS.Pages.Add("test", function() end, function() error("not opened") end)
		eq(NS.Pages.Can("test"), false)
		eq(NS.Pages.Ask("test"), false)
		local opened = 0
		NS.Pages.Add("test", function() return true end, function() opened = opened + 1 end)
		eq(NS.Pages.Ask("test"), true)
		eq(opened, 1)
		deepEq({ NS.Pages.Add("test", nil, function() end) }, { false, "BAD_PAGE" })
		deepEq({ NS.Pages.Add(nil, function() end, function() end) }, { false, "BAD_PAGE" })
		eq(NS.Pages.Ask("test"), true, "the good one is still there")
	end)
end)

describe("the pages of the window", function()
	on()

	it("window opens and closes, on the page open last", function()
		NS.MainFrame:Open("history")
		eq(NS.Pages.Ask("window"), true)
		falsy(NS.MainFrame:IsShown())
		eq(NS.Pages.Ask("window"), true)
		truthy(NS.MainFrame:IsShown())
		eq(NS.MainFrame.view, "history")
	end)

	it("player is our own profile for who is playing, after the page of another player is closed", function()
		heard()
		eq(NS.Pages.Ask("player", JAINA), true)
		eq(NS.OtherProfile.key, JAINA)
		NS.MainFrame:Open("history")
		eq(NS.Pages.Ask("player", own()), true)
		eq(NS.OtherProfile.key, nil)
		eq(NS.MainFrame.view, "profile")
	end)

	it("profile opens the Profile tab as it is: the page of another player stays", function()
		heard()
		NS.Pages.Ask("player", JAINA)
		NS.MainFrame:Open("history")
		eq(NS.Pages.Ask("profile"), true)
		eq(NS.MainFrame.view, "profile")
		eq(NS.OtherProfile.key, JAINA)
	end)

	it("player says no to who is unknown, to another character of ours and to what is not a key", function()
		heard()
		NS.Config:Account().myChars[JAINA] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false }
		for _, key in ipairs({ JAINA, "Nobody-Ashgrove-Forever", "not a key", "", 5 }) do
			eq(NS.Pages.Can("player", key), false, tostring(key))
			eq(NS.Pages.Ask("player", key), false, tostring(key))
		end
		eq(NS.Pages.Can("player", nil), false)
		falsy(NS.MainFrame:IsShown())
	end)
end)

describe("who is the character playing", function()
	on()

	it("is known also before it is one of the characters of this account", function()
		local key = own()
		eq(NS.Config:IsPlaying(key), true)
		NS.Config:Account().myChars[key] = nil
		eq(NS.Config:IsMyChar(key), false)
		eq(NS.Config:IsPlaying(key), true)
		eq(NS.OtherProfile.Can(key), false)
		eq(NS.Pages.Can("player", key), true)
	end)

	it("is nobody else: another character of ours, another player, nothing", function()
		NS.Config:Account().myChars[JAINA] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false }
		eq(NS.Config:IsPlaying(JAINA), false)
		eq(NS.Config:IsPlaying(""), false)
		eq(NS.Config:IsPlaying(nil), false)
		local real = NS.Config.MyCharKey
		NS.Config.MyCharKey = function() return nil end
		eq(NS.Config:IsPlaying(nil), false, "nobody is known, and nothing was asked")
		NS.Config.MyCharKey = real
	end)
end)

-- What every part does when no page can open: with the files that skip(name) names left out, or as the group has it.
local function noPage(skip)
	local function test(name, fn)
		it(name, function()
			if skip then T.boot(nil, skip) end
			eq(NS.MainFrame == nil, skip ~= nil)
			fn()
		end)
	end

	test("says no to every page", function()
		for _, id in ipairs({ "window", "profile", "player" }) do
			eq(NS.Pages.Can(id, own()), false, id)
			eq(NS.Pages.Ask(id, own()), false, id)
		end
	end)

	test("the badge of a player is on their tooltip and in the chat", function()
		heard()
		unit("mouseover", "Jaina")
		contains(Mock.Strip(Mock.tooltips.Show("mouseover")[1]), "Gold III (Global)")
		local text = Mock.chatFilters.Show("CHAT_MSG_SAY", "hello", "Jaina Ashgrove", "Common", "", "Jaina Ashgrove", "", 0, 0,
			"", 7, 42, "Player-1-00000001", 0, false, false, false, false, nil)[1]
		contains(text, "rank_gold_iii_16")
		eq(NS.Chat.stats.failed, 0)
	end)

	test("the menu of a player has no entry, and opening it anyway does nothing", function()
		local mine, theirs = entries()
		eq(#mine, 0)
		eq(#theirs, 0)
		eq(NS.UnitMenu.Page(own()), nil)
		eq(NS.UnitMenu.Page(JAINA), nil)
		NS.UnitMenu.Open(own())
		NS.UnitMenu.Open(JAINA)
	end)

	test("a celebration plays", function()
		Mock.LoadingScreen(false)
		Mock.Advance(2)
		for _, level in ipairs({ "division", "material", "demotion" }) do
			truthy(NS.CelebrationPlayer.Preview(level), level)
			Mock.Advance(20)
			eq(NS.CelebrationPlayer.Current(), nil, level)
		end
	end)

	test("the summary lets the mouse through, and a click does nothing", function()
		local t = summary()
		falsy(t.frame:IsMouseEnabled())
		t.frame:GetScript("OnMouseUp")(t.frame, "LeftButton")
	end)

	test("/prestige alone is the help, and /azp answers", function()
		truthy(Mock.Slash("/prestige"))
		contains(output(), "Commands (/azp or /prestige):")
		for _, line in ipairs({ "/azp", "/azp stats", "/azp debug", "/azp privacy", "/prestige stats" }) do
			Mock.ClearOutput()
			truthy(Mock.Slash(line), line)
			truthy(#Mock.output > 0, line)
			falsy(output():find("Unknown command", 1, true), line)
		end
	end)
end

describe("with the window taken away", function()
	on()
	noPage(isWindow)
end)

describe("with the switch ui off", function()
	on({ ui = false })
	noPage()
end)

describe("with the window there", function()
	on()

	it("the menus have their entries and the click on the summary opens the profile", function()
		local mine, theirs = entries()
		eq(#mine, 1)
		eq(#theirs, 1)
		theirs[1].click()
		eq(NS.OtherProfile.key, JAINA)
		mine[1].click()
		eq(NS.OtherProfile.key, nil)
		NS.MainFrame:Close()
		local t = summary()
		truthy(t.frame:IsMouseEnabled())
		t.frame:GetScript("OnMouseUp")(t.frame, "LeftButton")
		truthy(NS.MainFrame:IsShown())
		eq(NS.MainFrame.view, "profile")
	end)

	it("a toast that is not the summary opens nothing", function()
		Mock.LoadingScreen(false)
		Mock.Advance(2)
		truthy(NS.CelebrationPlayer.Preview("division"))
		local t = NS.CelebrationToast.Get()
		falsy(t.frame:IsMouseEnabled())
		t.frame:GetScript("OnMouseUp")(t.frame, "LeftButton")
		falsy(NS.MainFrame:IsShown())
	end)
end)

describe("the name of our hidden channel", function()
	on()

	local function onChannel(name)
		return Mock.chatFilters.Show("CHAT_MSG_CHANNEL", "hello", "Jaina Ashgrove", "Common", "1. " .. name, "Jaina Ashgrove",
			"", 0, 1, name, 7, 42, "Player-1-00000001", 0, false, false, false, false, nil)[1]
	end

	it("reaches the badges as the network has it, also when there is no channel", function()
		heard()
		eq(NS.HiddenChannel.Name(), "AzPrestige")
		eq(onChannel("AzPrestige1"), "hello")
		NS.Discovery.CHANNEL = false
		eq(NS.HiddenChannel.Name(), false)
		contains(onChannel("AzPrestige1"), "rank_gold_iii_16", "a channel of somebody else")
		NS.Discovery.CHANNEL = "Other"
		eq(onChannel("Other2"), "hello")
		contains(onChannel("AzPrestige1"), "rank_gold_iii_16")
	end)

	it("is false when nobody says it", function()
		NS.HiddenChannel.Tell(nil)
		eq(NS.HiddenChannel.Name(), false)
		heard()
		contains(onChannel("AzPrestige1"), "rank_gold_iii_16")
		eq(NS.Chat.stats.failed, 0)
	end)
end)

describe("a command with a switch", function()
	before_boot(function(M) M.features = { network = false, badges = false } end)

	it("is not in the help and is unknown while its switch is off, and keeps its place when it is on", function()
		local function names()
			Mock.ClearOutput()
			Mock.Slash("/azp help")
			local out = {}
			for _, line in ipairs(Mock.PlainOutput()) do out[#out + 1] = line:match("/azp (%l+) %-") end
			return out
		end
		NS.addon:RegisterCommand("before", function() end, "HELP_HELP", { switch = "network" })
		NS.addon:RegisterCommand("after", function() end, "HELP_HELP")
		local all = names()
		eq(all[#all], "after")
		falsy(table.concat(all, " "):find("before"))
		Mock.ClearOutput()
		Mock.Slash("/azp before")
		contains(output(), "Unknown command 'before'")
		NS.Features.network = true
		all = names()
		eq(all[#all - 1], "before")
		Mock.ClearOutput()
		Mock.Slash("/azp before")
		eq(#Mock.output, 0)
	end)
end)
