-- Compat, the frames of the game (SPEC-01 §9.7.5): frames of ours and of the game, nameplates, tooltips, menus,
-- cinematics and the error handler. A part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, call, str = tools.api, tools.first, tools.field, tools.call, tools.str
local num, bool = tools.num, tools.bool
local Safe = LibStub("AzerothLib-Safe-1.0")
local type = type

api(30, {
	{ id = "NamePlates.Units", path = "C_NamePlate.GetNamePlates", note = "the token is the FrameXML field namePlateUnitToken 🔍 V3" },
})
api(100, {
	{ id = "Errors.Handler", path = "geterrorhandler" },
	{ id = "Errors.SetHandler", path = "seterrorhandler" },
	{ id = "UI.CreateFrame", path = "CreateFrame" },
	{ id = "UI.Parent", path = "UIParent", absent = true, note = "a FrameXML global" },
	{ id = "UI.Cursor", path = "GetCursorPosition", note = "the drag of the window (M3.4)" },
	{ id = "UI.AddToCompartment", path = "AddonCompartmentFrame", absent = true, note = "a FrameXML frame 🔍" },
	{ id = "UI.RegisterSettingsPanel", path = "Settings.RegisterCanvasLayoutCategory", absent = true, note = "a FrameXML table 🔍 M3.7" },
	{ id = "UI.RegisterSettingsPanel", path = "Settings.RegisterAddOnCategory", absent = true, note = "a FrameXML table 🔍 M3.7" },
})
api(120, {
	{ id = "UI.InLockdown", path = "InCombatLockdown", note = "the skip key frame of the celebrations (M3.9)" },
})
api(290, {
	{ id = "Cinematic.Playing", path = "InCinematic", note = "🔍" },
	{ id = "Cinematic.Playing", path = "IsInCinematicScene", note = "🔍" },
	{ id = "UI.Panel", path = "GetUIPanel", note = "the slots left, center, right, doublewide, fullscreen 🔍" },
	{ id = "UI.FrameShown", path = "WorldMapFrame", absent = true, note = "a FrameXML frame 🔍" },
	{ id = "UI.FrameShown", path = "CinematicFrame", absent = true, note = "a FrameXML frame 🔍" },
	{ id = "UI.FrameShown", path = "MovieFrame", absent = true, note = "a FrameXML frame 🔍" },
})
api(340, {
	-- M4.8: the tooltips and the menus of units are FrameXML, not in the dump 🔍 V13
	{ id = "Tooltip.OnUnit", path = "TooltipDataProcessor.AddTooltipPostCall", absent = true, note = "FrameXML 🔍 V13" },
	{ id = "Tooltip.OnUnit", path = "Enum.TooltipDataType.Unit", absent = true, note = "FrameXML 🔍 V13" },
	{ id = "Menu.Modify", path = "Menu.ModifyMenu", absent = true, note = "FrameXML 🔍 V13" },
	-- M4.9: the frames of the game that carry a badge (Badges/Overlay.lua). The frames are FrameXML, not in the dump
	{ id = "NamePlates.For", path = "C_NamePlate.GetNamePlateForUnit", note = "nothing for a forbidden plate 🔍 V3" },
	{ id = "UI.MayTouch", path = "InCombatLockdown" },
	{ id = "UI.AfterGame", path = "hooksecurefunc" },
	{ id = "UI.AfterGame", path = "CompactUnitFrame_SetUnit", note = "the unit of a group frame changes 🔍" },
	{ id = "UI.GameFrame", path = "TargetFrame", absent = true, note = "a FrameXML frame, with its portrait 🔍" },
	{ id = "UI.GameFrame", path = "FocusFrame", absent = true, note = "a FrameXML frame, with its portrait 🔍" },
	{ id = "UI.GameFrame", path = "CompactPartyFrameMember1", absent = true, note = "FrameXML frames, 1 to 5 🔍" },
	{ id = "UI.GameFrame", path = "CompactRaidFrame1", absent = true, note = "FrameXML frames, as many as the raid asked for 🔍" },
	{ id = "UI.GameFrame", path = "CompactRaidGroup1Member1", absent = true, note = "FrameXML frames, 8 groups of 5 🔍" },
	-- M4.10: the default party frames with portraits (Badges/PartyFrames.lua) and the chat filters (Badges/Chat.lua)
	{ id = "UI.GameFrame", path = "PartyFrame", absent = true, note = "FrameXML, with MemberFrame1..4 and their portraits 🔍" },
	{ id = "UI.GameFrame", path = "PartyMemberFrame1", absent = true, note = "FrameXML frames, 1 to 4, where there is no PartyFrame 🔍" },
})

Compat.NamePlates = {}

-- The tokens ("nameplate3") of the nameplates the client shows and lets the addon touch (forbidden plates are not in
-- the answer of GetNamePlates 🔍 V3).
function Compat.NamePlates.Units()
	local out = {}
	local plates = first("C_NamePlate.GetNamePlates")
	if type(plates) ~= "table" then return out end
	for i = 1, 100 do
		local plate = field(plates, i)
		if plate == nil then break end
		local token = str(field(plate, "namePlateUnitToken"))
		if token and token:find("^nameplate%d+$") then out[#out + 1] = token end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Cinematics (the blocking conditions of M3.8, 🔍)
---------------------------------------------------------------------------------------------------------------------
Compat.Cinematic = {}

-- true while a cinematic plays (InCinematic or IsInCinematicScene), false when the client says none does, nil when
-- it says nothing readable.
function Compat.Cinematic.Playing()
	local film, scene = bool(first("InCinematic")), bool(first("IsInCinematicScene"))
	if film or scene then return true end
	if film == false or scene == false then return false end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- The tooltips and the menus of units (M4.8, Badges/) 🔍 V13: only the game's official ways to add to them
---------------------------------------------------------------------------------------------------------------------
Compat.Tooltip, Compat.Menu = {}, {}

-- Has fn(tooltip, data) called after the game has filled the tooltip of a unit. false when the client has no such way.
function Compat.Tooltip.OnUnit(fn)
	local add, kind = Safe.Find("TooltipDataProcessor.AddTooltipPostCall"), Safe.Find("Enum.TooltipDataType.Unit")
	if type(add) ~= "function" or kind == nil then return false end
	return (Safe.Call(add, kind, fn)) == "ok"
end

-- The unit token a tooltip shows; nil when there is none, or it is secret.
function Compat.Tooltip.Unit(tooltip)
	local get = field(tooltip, "GetUnit")
	if type(get) ~= "function" then return nil end
	local state, _, unit = Safe.Call(get, tooltip)
	if state ~= "ok" and state ~= "secret" then return nil end
	return str(unit)
end

-- One more line of text, in the colour the game gives it; `wrap` for a long one.
function Compat.Tooltip.AddLine(tooltip, text, wrap)
	local add = field(tooltip, "AddLine")
	if type(add) ~= "function" then return false end
	return (Safe.Call(add, tooltip, text, nil, nil, nil, wrap == true)) == "ok"
end

-- Has fn(owner, rootDescription, contextData) called each time the menu `tag` opens. false when the client has no such
-- way.
function Compat.Menu.Modify(tag, fn)
	local modify = Safe.Find("Menu.ModifyMenu")
	if type(modify) ~= "function" then return false end
	return (Safe.Call(modify, tag, fn)) == "ok"
end

-- Who a menu is about: the unit token, the name and the server of its context; each nil when absent or secret.
function Compat.Menu.Who(context)
	return str(field(context, "unit")), str(field(context, "name")), str(field(context, "server"))
end

-- A divider and one button at the end of a menu.
function Compat.Menu.AddButton(root, text, fn)
	local divider, button = field(root, "CreateDivider"), field(root, "CreateButton")
	if type(button) ~= "function" then return false end
	if type(divider) == "function" then Safe.Call(divider, root) end
	return (Safe.Call(button, root, text, fn)) == "ok"
end

---------------------------------------------------------------------------------------------------------------------
-- The error handler and plain frames (Core/Diagnostics.lua)
---------------------------------------------------------------------------------------------------------------------
Compat.Errors = {}

-- The client's current Lua error handler, or nil.
function Compat.Errors.Handler()
	local fn = first("geterrorhandler")
	if type(fn) == "function" then return fn end
	return nil
end

-- Installs fn as the Lua error handler. false when fn is not a function or the client refuses.
function Compat.Errors.SetHandler(fn)
	if type(fn) ~= "function" then return false end
	return (Safe.Call("seterrorhandler", fn)) == "ok"
end

Compat.UI = {}

-- A new unnamed frame of the kind (a template optional), or nil when the client cannot build it.
function Compat.UI.CreateFrame(kind, parent, template)
	local frame = first("CreateFrame", kind, nil, parent, template)
	if type(frame) == "table" then return frame end
	return nil
end

-- A method of a frame the client gave: its first result, nil when missing, failing, refused or secret.
local function method(frame, name)
	local fn = field(frame, name)
	if type(fn) ~= "function" then return nil end   -- a text would be taken for the path of a global function
	return (first(fn, frame))
end

-- Whether the frame of that global name ("WorldMapFrame") is shown; nil when there is no such frame or it does not
-- say.
function Compat.UI.FrameShown(name)
	if type(name) ~= "string" then return nil end
	return bool(method(Safe.Find(name), "IsShown"))
end

-- The name of the shown frame in a UI panel slot (GetUIPanel("left")), "?" when it has none; nil when the slot is
-- empty or unreadable.
function Compat.UI.Panel(slot)
	local frame = first("GetUIPanel", slot)
	if Safe.IsSecret(frame) or type(frame) ~= "table" or not method(frame, "IsShown") then return nil end
	return str(method(frame, "GetName")) or "?"
end

-- The frames of the game under a badge (M4.9, Badges/Overlay.lua) 🔍. A forbidden frame answers IsForbidden and raises
-- on everything else, so it is asked first; whatever does not plainly say "no" is left alone.
local function usable(frame)
	if type(frame) ~= "table" or Safe.IsSecret(frame) then return nil end
	if method(frame, "IsForbidden") ~= false then return nil end
	return frame
end

-- The frame of the game with that global name, and what a frame holds under a key (a portrait, a container); nil when
-- absent, secret or forbidden.
function Compat.UI.GameFrame(name) return usable(field(_G, name)) end
function Compat.UI.Part(frame, key) return usable(field(usable(frame), key)) end

-- The unit token a frame of the game is for, nil when it has none or does not say.
function Compat.UI.UnitOf(frame) return str(field(usable(frame), "unit")) end

-- The level of a frame of the game, nil when it does not say.
function Compat.UI.LevelOf(frame) return num(method(usable(frame), "GetFrameLevel")) end

-- Whether something may be made, anchored, sized or moved on a frame of the game now: always out of combat; in combat
-- only when the game says that it does not protect the frame. A client that does not say is taken as in combat.
function Compat.UI.MayTouch(frame)
	if not usable(frame) then return false end
	if bool(first("InCombatLockdown")) == false then return true end
	return method(frame, "IsProtected") == false
end

-- Anchors a frame of ours to a frame or a region of the game, alone. false when the client refuses.
function Compat.UI.Anchor(frame, point, to, toPoint, x, y)
	if not usable(to) then return false end
	frame:ClearAllPoints()
	return (Safe.Call(frame.SetPoint, frame, point, to, toPoint, x, y)) == "ok"
end

-- Has fn(...) called after each call of a global function of the game, with its arguments: nothing is replaced and
-- nothing is tainted. It cannot be undone. false when the client has no such function.
function Compat.UI.AfterGame(name, fn)
	if type(Safe.Find(name)) ~= "function" then return false end
	return (Safe.Call("hooksecurefunc", name, fn)) == "ok"
end

-- The plate of a unit, nil when there is none or the addon may not touch it (forbidden: friends inside instances 🔍 V3).
function Compat.NamePlates.For(unit) return usable((first("C_NamePlate.GetNamePlateForUnit", unit))) end

-- Where the pointer is, in screen pixels, or nil.
function Compat.UI.Cursor()
	local values = call("GetCursorPosition")
	if not values then return nil end
	local x, y = num(values[1]), num(values[2])
	if x and y then return x, y end
	return nil
end

-- Adds an entry to the AddOn Compartment of the minimap (AddonCompartmentFrame:RegisterAddon). Registered at run time
-- and not with the TOC fields, so that a switched-off interface adds nothing and creates no global (ADR 0017). false
-- when the client has no compartment or refuses.
function Compat.UI.AddToCompartment(info)
	local frame = Safe.Find("AddonCompartmentFrame")
	local add = field(frame, "RegisterAddon")
	if type(add) ~= "function" then return false end
	local state = Safe.Call(add, frame, info)
	return state == "ok" or state == "secret"
end

-- Adds a canvas page to the game's Settings window (Settings.RegisterCanvasLayoutCategory and
-- RegisterAddOnCategory, as Azeroth Accord's UI/SettingsModel.lua does). false when the client has no such window or
-- refuses.
function Compat.UI.RegisterSettingsPanel(frame, name)
	local register = Safe.Find("Settings.RegisterCanvasLayoutCategory")
	local add = Safe.Find("Settings.RegisterAddOnCategory")
	if type(register) ~= "function" or type(add) ~= "function" then return false end
	-- one guarded call for the two: the category goes from one to the other as the client gives it
	return (Safe.Call(function() add(register(frame, name)) end)) == "ok"
end

-- true while the client is in combat lockdown (InCombatLockdown), when an addon may not change the keyboard
-- propagation of a frame; false otherwise (an unreadable answer counts as false).
function Compat.UI.InLockdown()
	return bool(first("InCombatLockdown")) == true
end

-- The frame new windows attach to, or nil.
function Compat.UI.Parent()
	local frame = Safe.Find("UIParent")
	if type(frame) == "table" then return frame end
	return nil
end
