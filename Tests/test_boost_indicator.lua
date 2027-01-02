-- UI/BoostIndicator (M3.4, SPEC-08 §14.8, ui-style §5.9): the mark of the BOOSTED state on the title bar, the minimap
-- button and the broker, its tooltip with the reason, and the notice on joining a group with a much higher member. It
-- follows BOOST_CHANGED of Domain/Boost/Boost.lua. New in Azeroth Prestige.

before_boot(function(M)
	M.features = { ui = true, delver = false, adventurer = false, pathfinder = false, artisan = false,
		backfill = false }
	M.player.level = 32
end)

local function I() return NS.BoostIndicator end
local function button() return NS.MinimapButton.Button() end
local function toast() return AzerothPrestigeBoostToast end
local function run(frame, script, ...) Mock.RunScript(frame, script, ...) end
local function tip() return table.concat(NS.Widgets.Tooltip.Lines(), "\n") end
local function join(name, level) Mock.group.Set{ members = { { name = name or "Thrall", level = level or 60 } } } end

-- A helper of level 58 outside the group attacks the player's target, in combat: trigger A1.
local function assist()
	Mock.nameplates.Set{ { level = 33, target = "player" }, { level = 58, player = true, target = "target", name = "Jaina" } }
	Mock.nameplates.SetTarget(1)
	Mock.SetCombat(true)
	Mock.Advance(0.6)
end

describe("the marks", function()
	it("are hidden while not BOOSTED", function()
		local f = NS.MainFrame:Open()
		falsy(I().State())
		falsy(f.titleBar.boost:IsShown())
		falsy(button().azpBoost:IsShown())
		eq(NS.MinimapButton.Text(), "Azeroth Prestige")
		eq(toast(), nil)
		deepEq(I().TooltipLines(), {})
	end)

	it("follow the state: title bar, minimap button and broker", function()
		local f = NS.MainFrame:Open()
		join()
		deepEq({ I().State() }, { true, "G" })
		truthy(f.titleBar.boost:IsShown())
		eq(f.titleBar.boost.label:GetText(), "Boost active: points are suspended")
		truthy(button().azpBoost:IsShown())
		local text = NS.MinimapButton.Broker().text
		contains(text, "symbols")
		contains(text, "Azeroth Prestige")
		deepEq({ button().azpBoost.circle:GetVertexColor() }, { NS.Theme.Color("toast-accent") })
		Mock.group.Leave()
		falsy(I().State())
		falsy(f.titleBar.boost:IsShown())
		falsy(button().azpBoost:IsShown())
		eq(NS.MinimapButton.Broker().text, "Azeroth Prestige")
	end)

	it("a window opened while BOOSTED shows the tag", function()
		join()
		truthy(NS.MainFrame:Open().titleBar.boost:IsShown())
	end)

	it("a login in a group already shows them", function()
		join()
		Mock.Reload()
		deepEq({ I().State() }, { true, "G" })
		truthy(button().azpBoost:IsShown())
		truthy(toast():IsShown())
		truthy(NS.MainFrame:Open().titleBar.boost:IsShown())
	end)

	it("a button shown again while BOOSTED carries the dot", function()
		NS.Config:Set("account.settings.minimap", { hide = true })
		join()
		NS.Config:Set("account.settings.minimap", { hide = false })
		truthy(button().azpBoost:IsShown())
	end)
end)

describe("the tooltip", function()
	it("says who in the group, their level and yours", function()
		local f = NS.MainFrame:Open()
		join("Thrall", 60)
		run(f.titleBar.boost, "OnEnter")
		contains(tip(), "Boost active: points are suspended")
		contains(tip(), "In your group: Thrall (60), you are 32")
		run(f.titleBar.boost, "OnLeave")
		falsy(NS.Widgets.Tooltip.IsShown())
		falsy(NS.Timers:Waiting("ui.boost.tooltip"))
	end)

	it("names the highest member, '??' first", function()
		Mock.group.Set{ members = { { name = "Low", level = 45 }, { name = "High", level = 60 }, { name = "Skull", level = -1 } } }
		eq(NS.Boost:Reason().name, "Skull")
		contains(I().ReasonText(), "Skull (much higher)")
		Mock.group.Set{ members = { { name = "Low", level = 45 }, { name = "High", level = 60 } } }
		eq(I().ReasonText(), "In your group: High (60), you are 32")
	end)

	it("copes with a name the client keeps secret", function()
		Mock.group.secretGUIDs = true
		join()
		eq(I().ReasonText(), "In your group: Unknown player (60), you are 32")
		Mock.group.secretGUIDs = false
	end)

	it("names a WoW Forever helper by name and surname, in the group and outside", function()
		Mock.player.realm = ""
		Mock.group.Set{ members = { { name = "Thrall", realm = "Stonewall", level = 60 } } }
		eq(I().ReasonText(), "In your group: Thrall Stonewall (60), you are 32")
		Mock.group.Leave()
		Mock.nameplates.Set{ { level = 33, target = "player" },
			{ level = 58, player = true, target = "target", name = "Jaina", surname = "Silverleaf" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		contains(I().ReasonText(), "Help from outside your group: Jaina Silverleaf (58)")
	end)

	it("counts down the seconds of an outside helper while open", function()
		assist()
		deepEq({ I().State() }, { true, "A1" })
		run(button(), "OnEnter")
		contains(tip(), "Help from outside your group: Jaina (58)")
		local first = tonumber(tip():match("(%d+) s left"))
		Mock.nameplates.Clear()
		Mock.Advance(5)
		local later = tonumber(tip():match("(%d+) s left"))
		truthy(later < first, "the tooltip is read again")
		Mock.Advance(60)
		falsy(I().State())
		falsy(tip():find("s left", 1, true))
		run(button(), "OnLeave")
		falsy(NS.Timers:Waiting("ui.boost.tooltip"))
	end)

	it("without the helper's name after a reload, it still says the time", function()
		assist()
		Mock.Reload()
		contains(I().ReasonText(), "Help from outside your group, ")
	end)

	it("closes when the state ends under the pointer", function()
		local f = NS.MainFrame:Open()
		join()
		run(f.titleBar.boost, "OnEnter")
		Mock.group.Leave()
		falsy(NS.Widgets.Tooltip.IsShown())
		falsy(NS.Timers:Waiting("ui.boost.tooltip"))
	end)
end)

describe("the notice on joining a group", function()
	it("shows the reason and the advice at the bottom left for 10 s", function()
		join()
		truthy(toast():IsShown())
		local point, _, _, x, y = toast():GetPoint(1)
		eq(point, "BOTTOMLEFT")
		truthy(x > 0 and y > 0)
		eq(toast().title:GetText(), "Boost active: points are suspended")
		eq(toast().reason:GetText(), "In your group: Thrall (60), you are 32")
		contains(toast().advice:GetText(), "one-time ones cannot be earned again")
		Mock.Advance(9)
		truthy(toast():IsShown())
		Mock.Advance(2)
		falsy(toast():IsShown())
	end)

	it("a click closes it; the marks stay", function()
		join()
		toast():Click()
		falsy(toast():IsShown())
		truthy(I().State())
	end)

	it("does not come back while the same group stays", function()
		join()
		toast():Click()
		Mock.group.SetLevel(1, 59)
		falsy(toast():IsShown())
		Mock.group.Leave()
		join()
		truthy(toast():IsShown(), "a new group, a new notice")
	end)

	it("goes when you leave the group", function()
		join()
		Mock.group.Leave()
		falsy(toast():IsShown())
	end)

	it("is only for the group: an outside helper shows the marks alone", function()
		assist()
		truthy(I().State())
		eq(toast(), nil)
	end)

	it("a group within 9 levels shows nothing", function()
		join("Friend", 41)
		falsy(I().State())
		eq(toast(), nil)
	end)

	it("is in Italian on an Italian client", function()
		T.boot(function(M) M.player.locale = "itIT"; M.player.level = 32 end)
		join()
		eq(toast().reason:GetText(), "Nel gruppo: Thrall (60), tu sei 32")
	end)
end)
