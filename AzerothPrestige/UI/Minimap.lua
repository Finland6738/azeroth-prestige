-- Minimap: the button next to the minimap (LibDBIcon), the data broker (LibDataBroker) and the entry of the AddOn
-- Compartment (SPEC-08 §14.1, ui-style §5.8). Lua 5.1. New in Azeroth Prestige; Azeroth Accord uses the same libraries
-- and the compartment through the TOC fields, which Prestige cannot use: with the switch "ui" off nothing may appear.
--
-- A left click opens or closes the window, a right click opens Settings. The tooltip is the addon's own. While BOOSTED
-- the button carries the orange dot, the broker's text starts with the warning sign and the tooltip says why
-- (UI/BoostIndicator.lua). account.settings.minimap is LibDBIcon's table ({ hide, minimapPos }).
local _, ns = ...

local MinimapButton = {}
ns.MinimapButton, ns.modules = MinimapButton, ns.modules or {}
ns.modules.MinimapButton = MinimapButton

local L, Assets = ns.L, ns.Assets
local type, ipairs = type, ipairs

MinimapButton.NAME = "AzerothPrestige"

local broker, icons, db

local function library(name)
	return LibStub(name, true)
end

---------------------------------------------------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------------------------------------------------
-- The category with the most points of the local character (the first of the ladder's order when equal), or nil while
-- every category has none.
function MinimapButton.BestCategory()
	local Ladder = ns.Ladder
	local points = ns.Ledger:Points()
	local best, bestPoints
	for _, cat in ipairs(Ladder.CATEGORIES) do
		local pp = points[cat] or 0
		if pp > 0 and (not bestPoints or pp > bestPoints) then best, bestPoints = cat, pp end
	end
	return best, bestPoints
end

-- The lines of the tooltip: the name, the Global rank, the best category, the boost reason and the two clicks.
function MinimapButton.TooltipLines()
	local Scoring, Ladder = ns.Scoring, ns.Ladder
	local lines = { L["ADDON_TITLE"] }
	local gp = ns.Ledger:GP()
	local rank = Scoring.Rank(gp, true) or Scoring.Rank(0, true)
	lines[#lines + 1] = L["UI_TIP_GLOBAL"]:format(L["RANK_" .. rank.tier], rank.division, ns.MainFrame.Number(gp))
	local cat, pp = MinimapButton.BestCategory()
	if cat then
		local best = Scoring.Rank(pp)
		lines[#lines + 1] = L["UI_TIP_BEST"]:format(Ladder.CATEGORY_NAMES[cat], L["RANK_" .. best.tier], best.division)
	end
	for _, line in ipairs(ns.BoostIndicator.TooltipLines()) do lines[#lines + 1] = line end
	lines[#lines + 1] = { text = L["UI_TIP_CLICK"], token = "text-3" }
	lines[#lines + 1] = { text = L["UI_TIP_RIGHT_CLICK"], token = "text-3" }
	return lines
end

-- The broker's text: the name, with the warning sign in front while BOOSTED.
function MinimapButton.Text()
	if ns.BoostIndicator.State() then return ns.BoostIndicator.Sign() .. " " .. L["ADDON_TITLE"] end
	return L["ADDON_TITLE"]
end

---------------------------------------------------------------------------------------------------------------------
-- Clicks and tooltip
---------------------------------------------------------------------------------------------------------------------
function MinimapButton.Click(button)
	ns.BoostIndicator.HideTooltip()
	if button == "RightButton" then return ns.MainFrame:Open("settings") end
	return ns.MainFrame:Toggle()
end

local function enter(frame)
	if type(frame) == "table" then ns.BoostIndicator.ShowTooltip(frame, MinimapButton.TooltipLines, "LEFT") end
end

local function leave() ns.BoostIndicator.HideTooltip() end

---------------------------------------------------------------------------------------------------------------------
-- The state
---------------------------------------------------------------------------------------------------------------------
-- The LibDBIcon button, or nil while it is hidden and was never made.
function MinimapButton.Button()
	return icons and icons:GetMinimapButton(MinimapButton.NAME) or nil
end

function MinimapButton.Broker() return broker end

-- The mark of the boost state on the button and in the broker's text.
function MinimapButton.Update()
	if broker then broker.text = MinimapButton.Text() end
	local button = MinimapButton.Button()
	if button then ns.BoostIndicator.Dot(button):SetShown(ns.BoostIndicator.State()) end
end

-- Shows or hides the button as account.settings.minimap says.
function MinimapButton.Apply()
	if not icons then return end
	db = ns.Config:Get("account.settings.minimap") or db
	icons:Refresh(MinimapButton.NAME, db)
	MinimapButton.Update()
end

local function onConfigChanged(path)
	if path == "account.settings.minimap" then MinimapButton.Apply() end
end

---------------------------------------------------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------------------------------------------------
local function compartment()
	return ns.Compat.UI.AddToCompartment({
		text = L["ADDON_TITLE"],
		icon = Assets.logos.logo_64.path,
		notCheckable = true,
		registerForAnyClick = true,
		func = function(_, input)
			MinimapButton.Click(type(input) == "table" and input.buttonName or "LeftButton")
		end,
		funcOnEnter = enter,
		funcOnLeave = leave,
	})
end

-- PLAYER_LOGIN. Returns false while the switch "ui" is off, or without the libraries.
function MinimapButton.Start()
	if broker or not ns.Features.On("ui") then return false end
	local ldb = library("LibDataBroker-1.1")
	if ldb then
		broker = ldb:GetDataObjectByName(MinimapButton.NAME) or ldb:NewDataObject(MinimapButton.NAME, {
			type = "data source",
			label = L["ADDON_TITLE"],
			text = MinimapButton.Text(),
			icon = Assets.logos.logo_64.path,
			OnClick = function(_, button) MinimapButton.Click(button) end,
			OnEnter = enter,
			OnLeave = leave,
		})
		icons = library("LibDBIcon-1.0")
	end
	if icons then
		db = ns.Config:Get("account.settings.minimap")
		if type(db) ~= "table" then
			db = {}
			ns.Config:Set("account.settings.minimap", db)   -- refused when the data is read-only: a table of the session
		end
		icons:Register(MinimapButton.NAME, broker, db)
		ns.Bus:On("CONFIG_CHANGED", onConfigChanged)
	end
	ns.BoostIndicator.OnChange(MinimapButton.Update)
	MinimapButton.Update()
	-- a frame of the game's own: after a /reload in combat it waits for the end of the fight
	ns.Restrictions.OutOfCombat("ui.compartment", compartment)
	return broker ~= nil
end

ns.OnEnable(MinimapButton.Start)
