-- Badges/Viewer, Tooltip and UnitMenu (M4.8, SPEC-08 §14.3, §14.4): what the tooltip of a player says in every mode,
-- for a player who is known, unknown, a creature, secret or one's own character; the entry of the unit menu with and
-- without a page; that a badge asks nobody for anything (D-61); that a rebuilt tooltip makes nothing new; and that with
-- the switch "badges" off no hook is set. The tooltip and menu APIs of the mock are assumptions (Tests/mock/77).

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local JAINA = "Jaina-Ashgrove-Forever"

local function config(features, locale)
	return function(M)
		M.features = { badges = true, ui = true }
		for name, value in pairs(features or {}) do M.features[name] = value end
		M.SetServerTime(NOW)
		M.player.realm, M.player.surname = "", "Stormborn"
		M.player.locale = locale or "enUS"
	end
end
local function on(features, locale) before_boot(config(features, locale)) end

local function store() return NS.ProfileStore end
local function L() return NS.L end

-- The beacon of a player whose peaks are these steps (the others 1), with the Global and the category in evidence.
local function heard(key, steps, fc)
	local peak = { GP = steps.GP or 1 }
	for _, cat in ipairs(CATS) do peak[cat] = steps[cat] or 1 end
	local ok, why = store():Beacon(key, { v = math.floor((NOW - 1767225600) / 60), rv = 1, gp = 0, peak = peak, fc = fc or 0,
		vr = 0, h = 1, fl = 0, av = { 0, 4, 0 } }, NOW)
	truthy(ok, tostring(why))
end

local function unit(name, more)
	local u = { name = name, surname = "Ashgrove", player = true }
	for k, v in pairs(more or {}) do u[k] = v end
	Mock.units.Set("mouseover", u)
end

local function hover() return Mock.tooltips.Show("mouseover") end

local function label(step)
	local _, division, id = NS.Ladder.StepInfo(step)
	return NS.L["RANK_" .. id] .. " " .. NS.Ladder.DIVISIONS[division]
end

local function plain(line) return Mock.Strip(line) end

local function asked()
	local calls = {}
	local real = NS.Sync.Want
	NS.Sync.Want = function(self, key, level) calls[#calls + 1] = { key, level }; return real(self, key, level) end
	return calls
end

describe("the tooltip of a player who is known", function()
	on()

	it("says the Global and the category in evidence, with their icons, and what they measure", function()
		heard(JAINA, { GP = 38, DEL = 81, ADV = 5 }, 2)
		unit("Jaina")
		local lines = hover()
		eq(#lines, 2)
		eq(plain(lines[1]), "Prestige:  " .. label(38) .. " (Global) ·  Delver " .. label(81))
		contains(lines[1], "|TInterface\\AddOns\\AzerothPrestige\\Media\\Badges\\rank_gold_iii_16.tga:16:16|t")
		contains(lines[1], "rank_diamond_iv_16.tga")
		eq(lines[2], L()["BADGE_TIP_BOTH"]:format("Delver", L()["CAT_DEL_DESC"]))
	end)

	it("takes the highest category when none is chosen, the first of the ladder among equals", function()
		heard(JAINA, { GP = 10, PAT = 20, ART = 20 }, 0)
		unit("Jaina")
		contains(plain(hover()[1]), "Pathfinder " .. label(20))
	end)

	it("never asks for data (D-61)", function()
		heard(JAINA, { GP = 3 })
		unit("Jaina")
		local calls = asked()
		for _ = 1, 20 do hover() end
		eq(#calls, 0)
	end)

	it("follows a newer beacon at once", function()
		heard(JAINA, { GP = 3 })
		unit("Jaina")
		contains(plain(hover()[1]), label(3))
		store():Beacon(JAINA, { v = math.floor((NOW - 1767225600) / 60) + 1, rv = 1, gp = 0,
			peak = { VAN = 1, DEL = 1, PAT = 1, ADV = 1, DIP = 1, ART = 1, MER = 1, STE = 1, GP = 9 }, fc = 0, vr = 0, h = 2,
			fl = 0, av = { 0, 4, 0 } }, NOW)
		contains(plain(hover()[1]), label(9))
	end)

	it("uses the high contrast icons of the setting", function()
		heard(JAINA, { GP = 38 })
		unit("Jaina")
		falsy(hover()[1]:find("_hc", 1, true))
		truthy(NS.Config:Set("account.settings.highContrast", true))
		contains(hover()[1], "rank_gold_iii_16_hc.tga")
	end)

	it("makes nothing new when the same tooltip is built again", function()
		heard(JAINA, { GP = 38, DEL = 81 }, 2)
		unit("Jaina")
		local sink = { GetUnit = function() return "Jaina", "mouseover" end, AddLine = function() end }
		NS.Tooltip.Show(sink)
		collectgarbage("collect")
		collectgarbage("stop")
		local before = collectgarbage("count")
		for _ = 1, 1000 do NS.Tooltip.Show(sink) end
		local used = collectgarbage("count") - before
		collectgarbage("restart")
		-- under 20 bytes a call: an empty table alone is more than that
		truthy(used < 20, ("%.1f KB for 1000 tooltips"):format(used))
	end)
end)

describe("the tooltip says nothing", function()
	on()

	it("for a player nothing is known about", function()
		unit("Jaina")
		eq(#hover(), 0)
	end)

	it("for a creature, even one with the name of a known player", function()
		heard(JAINA, { GP = 3 })
		unit("Jaina", { player = false })
		eq(#hover(), 0)
	end)

	it("for a first name alone", function()
		heard(JAINA, { GP = 3 })
		Mock.units.Set("mouseover", { name = "Jaina", player = true })
		eq(#hover(), 0)
	end)

	it("for a secret name, surname or unit, without an error", function()
		heard(JAINA, { GP = 3 })
		unit("Jaina")
		for _, path in ipairs({ "UnitName", "UnitFullName", "UnitIsPlayer" }) do
			Mock.HideReturns(path, true)
			eq(#hover(), 0, path)
			Mock.HideReturns(path, false)
		end
		local shown = { GetUnit = function() return "Jaina", Mock.SECRET end, AddLine = function() error("a line") end }
		NS.Tooltip.Show(shown)
		eq(#hover(), 2, "and again once nothing is secret")
	end)

	it("for another character of this account, which the store never takes", function()
		AzerothPrestigeDB.myChars[JAINA] = { guid = "x", firstSeen = NOW, lastSeen = NOW }
		local peak = { GP = 3 }
		for _, cat in ipairs(CATS) do peak[cat] = 1 end
		local ok, why = store():Beacon(JAINA, { v = math.floor((NOW - 1767225600) / 60), rv = 1, gp = 0, peak = peak, fc = 0,
			vr = 0, h = 1, fl = 0, av = { 0, 4, 0 } }, NOW)
		eq(ok, false)
		eq(why, "MINE")
		unit("Jaina")
		eq(#hover(), 0)
	end)
end)

describe("one's own character", function()
	on()

	it("shows the ranks of the ledger, with the category chosen", function()
		local char = NS.Config:Char()
		char.peak.GP, char.peak.DEL, char.peak.ADV = 21, 9, 30
		Mock.units.Set("mouseover", { name = "Testchar", player = true, isPlayerSelf = true })
		local line = plain(hover()[1])
		contains(line, label(21) .. " (Global)")
		contains(line, "Adventurer " .. label(30))
		char.settings.featuredCategory = "DEL"
		contains(plain(hover()[1]), "Delver " .. label(9))
		eq(store():Count(), 0, "one's own characters are never in the store")
	end)
end)

describe("the viewer's badge mode (§14.3)", function()
	on()

	local function show(mode)
		if mode then truthy(NS.Config:Set("account.settings.badge.mode", mode)) end
		heard(JAINA, { GP = 38, DEL = 81, ADV = 12 }, 2)
		unit("Jaina")
		return hover()
	end

	it("is Global and evidence by default, and nothing is saved until it is chosen", function()
		eq(NS.Viewer.Mode(), "both")
		eq(AzerothPrestigeDB.settings.badge, nil)
		contains(plain(show()[1]), "(Global)")
	end)

	it("shows only the Global", function()
		local lines = show("global")
		eq(plain(lines[1]), "Prestige:  " .. label(38) .. " (Global)")
		eq(lines[2], L()["BADGE_TIP_GLOBAL"])
	end)

	it("shows one category for everybody, whatever they chose", function()
		local lines = show("ADV")
		eq(plain(lines[1]), "Prestige:  Adventurer " .. label(12))
		eq(lines[2], L()["BADGE_TIP_CATEGORY"]:format("Adventurer", L()["CAT_ADV_DESC"]))
	end)

	it("shows nothing", function()
		eq(#show("none"), 0)
	end)

	it("refuses a value it does not know and falls back to the default", function()
		falsy(NS.Config:Set("account.settings.badge.mode", "rainbow"))
		eq(NS.Viewer.Mode(), "both")
	end)
end)

describe("a saved mode that is not one", function()
	before_boot(function(M)
		config()(M)
		M.SetSavedVariables({ AzerothPrestigeDB = { schema = 2, settings = { badge = { mode = "rainbow" } } } })
	end)

	it("is put back to the default at load", function()
		eq(NS.Config:Setting("badge.mode"), "both")
	end)
end)

describe("an apex rank", function()
	on()

	it("is written without a division, with its own icon (the seats come with M6)", function()
		local line = NS.Tooltip.Line("LEGEND", "DEL", "CHALLENGER")
		contains(line, "apex_legend_16.tga")
		eq(plain(line), "Prestige:  Legend (Global) ·  Delver Challenger")
	end)

	it("is not given by points alone: a player at the top has Dragonite I", function()
		heard(JAINA, { GP = 104 })
		unit("Jaina")
		contains(plain(hover()[1]), label(104) .. " (Global)")
	end)
end)

describe("in Italian", function()
	on(nil, "itIT")

	it("keeps the names of ranks and categories and translates the rest", function()
		heard(JAINA, { GP = 38, DEL = 81 }, 2)
		unit("Jaina")
		local lines = hover()
		eq(plain(lines[1]), "Prestige:  Gold III (Global) ·  Delver Diamond IV")
		contains(lines[2], "Rank guadagnati giocando")
		eq(NS.L["MENU_OPEN_PROFILE"], "Apri profilo Prestige")
	end)
end)

describe("the entry of the unit menu", function()
	on()

	local function own() return NS.Config:MyCharKey() end

	it("is in the menu of one's own character, and opens the Profile page without asking anything", function()
		local calls = asked()
		Mock.units.Set("self", { name = "Testchar", player = true, isPlayerSelf = true })
		local buttons, dividers = Mock.menus.Open("MENU_UNIT_SELF", { unit = "self" })
		eq(#buttons, 1)
		eq(dividers, 1)
		eq(buttons[1].text, "Open Prestige profile")
		buttons[1].click()
		truthy(NS.MainFrame:IsShown())
		eq(#calls, 0)
	end)

	it("is not in the menu of a player nothing is known about, nor of another character of this account", function()
		unit("Jaina")
		eq(#Mock.menus.Open("MENU_UNIT_PLAYER", { unit = "mouseover" }), 0)
		eq(#Mock.menus.Open("MENU_UNIT_FRIEND", { name = "Jaina Ashgrove" }), 0)
		eq(NS.UnitMenu.Page(JAINA), nil)
		heard(JAINA, { GP = 3 })
		NS.Config:Account().myChars[JAINA] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false }
		eq(NS.UnitMenu.Page(JAINA), nil)
	end)

	it("opens the page of a player we know, for a unit and for a name, asking once at each opening (D-61)", function()
		heard(JAINA, { GP = 3 })
		unit("Jaina")
		local calls = asked()
		local buttons = Mock.menus.Open("MENU_UNIT_PLAYER", { unit = "mouseover" })
		eq(#buttons, 1)
		eq(#calls, 0, "opening the menu asks nothing")
		buttons[1].click()
		deepEq(calls, { { JAINA, 2 } })
		eq(NS.OtherProfile.key, JAINA)
		truthy(NS.MainFrame:IsShown())
		Mock.menus.Open("MENU_UNIT_FRIEND", { name = "Jaina", server = "Ashgrove" })[1].click()
		deepEq(calls, { { JAINA, 2 }, { JAINA, 2 } })
	end)

	it("is not there for a creature, a secret or an unreadable name, nor for a target without a player's unit", function()
		NS.UnitMenu.Page = function() return function() end end
		unit("Jaina", { player = false })
		eq(#Mock.menus.Open("MENU_UNIT_TARGET", { unit = "mouseover" }), 0)
		eq(#Mock.menus.Open("MENU_UNIT_TARGET", { name = "Jaina Ashgrove" }), 0)
		eq(#Mock.menus.Open("MENU_UNIT_FRIEND", { name = Mock.SECRET }), 0)
		eq(#Mock.menus.Open("MENU_UNIT_FRIEND", { name = "Jaina" }), 0)
		eq(#Mock.menus.Open("MENU_UNIT_PLAYER", {}), 0)
		eq(#Mock.menus.Open("MENU_UNIT_PLAYER", nil), 0)
	end)

	it("changes every menu of players", function()
		for _, tag in ipairs(NS.UnitMenu.TAGS) do eq(#(Mock.menus.hooks[tag] or {}), 1, tag) end
	end)
end)

describe("with the switch badges off", function()
	before_boot(function(M)
		config()(M)
		M.features = { badges = false, network = false, ui = true }
	end)

	it("sets no hook on the tooltip or on a menu, and saves nothing", function()
		eq(#Mock.tooltips.calls, 0)
		eq(next(Mock.menus.hooks), nil)
		unit("Jaina")
		eq(#hover(), 0)
		eq(AzerothPrestigeDB.settings.badge, nil)
		eq(AzerothPrestigeDB.profiles, nil)
	end)
end)
