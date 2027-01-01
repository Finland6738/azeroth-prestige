-- Badges/UnitMenu: "Open Prestige profile" in the menus of players (SPEC-08 §14.4, M4.8). Lua 5.1. New in Azeroth
-- Prestige.
--
--   UnitMenu.Page(key) -> fn | nil     opens the page of that player; nil while there is no page that can open, and then
--                                      there is no entry. Today only the character playing has a page (the Profile tab);
--                                      the page of another player is M4.11, which completes this function
--   UnitMenu.Open(key)                 what the entry does: opening the profile of another player is when their data is
--                                      needed (D-61), so it is asked for, and the page opens
--
-- The menus are changed with Menu.ModifyMenu (Compat.Menu), so nothing of the game's is replaced (no taint). With the
-- switch "badges" off no menu is changed.
local _, ns = ...
local UnitMenu = {}
ns.UnitMenu, ns.modules = UnitMenu, ns.modules or {}
ns.modules.UnitMenu = UnitMenu

local ipairs = ipairs
local Compat, Features, L = ns.Compat, ns.Features, ns.L

-- The menus of players. "target" and "focus" also open on creatures, so they need a player's unit.
UnitMenu.TAGS = { "MENU_UNIT_SELF", "MENU_UNIT_PLAYER", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_PARTY",
	"MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID", "MENU_UNIT_FRIEND", "MENU_UNIT_GUILD", "MENU_UNIT_TARGET",
	"MENU_UNIT_FOCUS" }
local NEEDS_UNIT = { MENU_UNIT_TARGET = true, MENU_UNIT_FOCUS = true }

function UnitMenu.Page(key)
	if ns.Viewer.IsMine(key) and Features.On("ui") and ns.MainFrame then
		return function() ns.MainFrame:Open("profile") end
	end
	return nil
end

function UnitMenu.Open(key)
	local page = UnitMenu.Page(key)
	if not page then return end
	if not ns.Viewer.IsMine(key) then ns.Sync:Want(key, 2) end
	page()
end

-- The player a menu is about; nil for a creature and for what cannot be read.
function UnitMenu.KeyOf(tag, context)
	local unit, name, server = Compat.Menu.Who(context)
	if unit then return ns.Viewer.KeyOfUnit(unit) end
	if NEEDS_UNIT[tag] then return nil end
	return ns.Viewer.KeyOfName(name, server)
end

-- The callback of a menu: `root` is its description, `context` what the game says it is about.
function UnitMenu.Fill(tag, root, context)
	if not Features.On("badges") then return end
	local key = UnitMenu.KeyOf(tag, context)
	if not key or not UnitMenu.Page(key) then return end
	Compat.Menu.AddButton(root, L["MENU_OPEN_PROFILE"], function() UnitMenu.Open(key) end)
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	for _, tag in ipairs(UnitMenu.TAGS) do
		Compat.Menu.Modify(tag, function(_, root, context) UnitMenu.Fill(tag, root, context) end)
	end
end)
