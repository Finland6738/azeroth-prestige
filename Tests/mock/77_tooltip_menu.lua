-- Mock client, part 7m: the tooltip of a unit and the menus of units. New in Azeroth Prestige (M4.8).
--
-- Imitates: TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, GameTooltip:GetUnit, Menu.ModifyMenu
-- with the CreateDivider / CreateButton of a menu, and UnitName / UnitFullName / UnitIsPlayer / UnitIsUnit / UnitExists
-- for other players' units. Dump: only the Unit functions are in api.json; the rest is FrameXML, so it is an assumption
-- to verify in game (probe check V13), as are the number of Enum.TooltipDataType.Unit (the retail one) and the fields
-- of a menu's context (unit, name, server).
--
-- Configure (kept across Mock.Reload):
--   Mock.units.Set("mouseover", { name = "Jaina", surname = "Ashgrove", player = true })   another unit; `isPlayerSelf`
--                   makes it the player's own character; `player = false` is a creature; nil removes it
--   Mock.tooltips.Show(unit)   the game shows the tooltip of the unit and runs the post calls; returns GameTooltip's lines
--   Mock.tooltips.calls        the post calls registered
--   Mock.menus.Open(tag, context)   opens a menu; returns the buttons added, as { text, click }, and the dividers
--   Mock.menus.hooks           { [tag] = { fn, ... } }
local Mock = ...
local W = Mock.world

W.units = W.units or {}
local units = {}
Mock.units = units

function units.Set(token, unit) W.units[token] = unit end

local function other(token) return type(token) == "string" and W.units[token] or nil end

local function wrap(name, answer)
	local previous = _G[name]
	_G[name] = function(unit, ...)
		local u = other(unit)
		if u then return answer(u) end
		return previous(unit, ...)
	end
end

wrap("UnitName", function(u) return u.name, u.realm end)
wrap("UnitFullName", function(u) return u.name, u.surname or u.realm end)
wrap("UnitIsPlayer", function(u) return u.player == true end)
wrap("UnitExists", function() return true end)

local previousIsUnit = UnitIsUnit
function UnitIsUnit(a, b)
	local x, y = other(a), other(b)
	if x or y then
		if x and x.isPlayerSelf and b == "player" then return true end
		if y and y.isPlayerSelf and a == "player" then return true end
		return a == b
	end
	return previousIsUnit(a, b)
end

Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2 }

local tooltips = { calls = {} }
Mock.tooltips = tooltips

TooltipDataProcessor = {}
function TooltipDataProcessor.AddTooltipPostCall(kind, fn)
	tooltips.calls[#tooltips.calls + 1] = { kind = kind, fn = fn }
end

function tooltips.Show(unit)
	GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
	function GameTooltip:GetUnit()
		local u = other(unit)
		return u and u.name or UnitName(unit), unit
	end
	for _, call in ipairs(tooltips.calls) do
		if call.kind == Enum.TooltipDataType.Unit then call.fn(GameTooltip, { type = call.kind }) end
	end
	return GameTooltip._lines
end

local menus = { hooks = {} }
Mock.menus = menus

Menu = {}
function Menu.ModifyMenu(tag, fn)
	menus.hooks[tag] = menus.hooks[tag] or {}
	table.insert(menus.hooks[tag], fn)
end

function menus.Open(tag, context)
	local buttons, root = {}, { dividers = 0 }
	function root:CreateDivider() self.dividers = self.dividers + 1 end
	function root:CreateButton(text, click) buttons[#buttons + 1] = { text = text, click = click } end
	for _, fn in ipairs(menus.hooks[tag] or {}) do fn(UIParent, root, context) end
	return buttons, root.dividers
end
