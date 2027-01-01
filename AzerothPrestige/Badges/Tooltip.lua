-- Badges/Tooltip: the "Prestige:" line on the tooltip of a player (SPEC-08 §14.4, M4.8). Lua 5.1. New in Azeroth
-- Prestige.
--
--   Prestige: [icon] Gold II (Global) · [icon] Delver Diamond IV
--   and a line that says what it measures.
--
-- Added with the post call of the game's tooltips (Compat.Tooltip), so nothing of the game's is replaced (no taint).
-- Nothing for a creature, for a player nothing is known about, with the mode "none", or when a name or a unit is
-- secret. It never asks for data (D-61). A tooltip is built again many times a second: the texts of a rank are made once
-- and kept, and nothing here makes a table after that. With the switch "badges" off no hook is set.
local _, ns = ...
local Tooltip = {}
ns.Tooltip, ns.modules = Tooltip, ns.modules or {}
ns.modules.Tooltip = Tooltip

local tostring = tostring
local Config, Compat, Features, L = ns.Config, ns.Compat, ns.Features, ns.L

Tooltip.ICON = 16                -- points on screen (ui-style §6)
Tooltip.KEPT = 300               -- texts kept; above this they start again
local SEPARATOR = " · "

local lines, helps, kept = {}, {}, 0

-- The picture of a rank as a text of the chat, and its label; nil when there is no such badge.
local function icon(rank, highContrast)
	local badge = ns.Badges.Rank(rank, { size = Tooltip.ICON, highContrast = highContrast })
	if not badge then return nil end
	return "|T" .. badge.texture .. ":" .. Tooltip.ICON .. ":" .. Tooltip.ICON .. "|t", badge.label
end

-- The line "Prestige: ..." and the line that explains it, for a Global rank, a category with its rank, or both; nil when
-- there is no badge for a rank.
function Tooltip.Line(global, category, rank, highContrast)
	local parts, name = nil, category and ns.Ladder.CATEGORY_NAMES[category]
	if global then
		local picture, label = icon(global, highContrast)
		if not picture then return nil end
		parts = picture .. " " .. label .. " (" .. ns.Badges.Category(ns.Badges.GLOBAL).label .. ")"
	end
	if category then
		local picture, label = icon(rank, highContrast)
		if not picture then return nil end
		local part = picture .. " " .. name .. " " .. label
		parts = parts and (parts .. SEPARATOR .. part) or part
	end
	if not parts then return nil end
	local help
	if global and category then
		help = L["BADGE_TIP_BOTH"]:format(name, L["CAT_" .. category .. "_DESC"])
	elseif global then
		help = L["BADGE_TIP_GLOBAL"]
	else
		help = L["BADGE_TIP_CATEGORY"]:format(name, L["CAT_" .. category .. "_DESC"])
	end
	return L["BADGE_TOOLTIP"]:format(parts), help
end

-- The post call: `tooltip` is a tooltip of the game that shows a unit.
function Tooltip.Show(tooltip)
	if not Features.On("badges") then return end
	local unit = Compat.Tooltip.Unit(tooltip)
	if not unit then return end
	local global, category, rank = ns.Viewer.Shown(ns.Viewer.KeyOfUnit(unit))
	if not (global or category) then return end
	local highContrast = Config:Setting("highContrast") == true
	-- the same text is the same string, so a rebuilt tooltip finds it without making anything new
	local id = tostring(global) .. "|" .. tostring(category) .. "|" .. tostring(rank) .. (highContrast and "h" or "")
	local line = lines[id]
	if not line then
		local help
		line, help = Tooltip.Line(global, category, rank, highContrast)
		if not line then return end
		if kept >= Tooltip.KEPT then lines, helps, kept = {}, {}, 0 end
		lines[id], helps[id], kept = line, help, kept + 1
	end
	Compat.Tooltip.AddLine(tooltip, line)
	Compat.Tooltip.AddLine(tooltip, helps[id], true)
end

ns.OnEnable(function()
	if Features.On("badges") then Compat.Tooltip.OnUnit(Tooltip.Show) end
end)
