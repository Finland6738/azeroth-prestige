-- Badges/TargetFrames: the badge on the portrait of the target and of the focus (SPEC-08 §14.4, M4.9). Lua 5.1. New in
-- Azeroth Prestige.
--
--   TargetFrames.Refresh()      both again
--
-- The game protects both frames: the badge of somebody targeted in combat waits for the end of the fight, and the one
-- of who was there goes away at once. Where the portrait is 🔍 (FrameXML, not in the dump): the three places it may be are
-- tried, and with none of them there is no badge. It never asks for data (D-61).
local _, ns = ...
local TargetFrames = {}
ns.TargetFrames, ns.modules = TargetFrames, ns.modules or {}
ns.modules.TargetFrames = TargetFrames

local Safe = LibStub("AzerothLib-Safe-1.0")
local ipairs = ipairs
local Compat, Features, Overlay = ns.Compat, ns.Features, ns.Overlay

local SETTING = "badge.show.target"
-- On the lower edge of the portrait, a third of it below, so that the face stays visible.
local AT = { "BOTTOM", "BOTTOM", 0, -7 }
local PLACE = { size = 20, At = function() return AT end }

-- key = who is there; overlay = nil until it is made, false where the client refused it
local target = { unit = "target", frame = "TargetFrame" }
local focus = { unit = "focus", frame = "FocusFrame" }
local SIDES = { target, focus }

local wait = Overlay.WhenCalm("badges.target", function() TargetFrames.Refresh() end)

local function portraitOf(side, frame)
	return Compat.UI.Part(frame, "portrait")
		or Compat.UI.Part(Compat.UI.Part(frame, "TargetFrameContainer"), "Portrait")
		or Compat.UI.GameFrame(side.frame .. "Portrait")
end

local function update(side)
	local key = Overlay.Wanted(SETTING) and ns.Viewer.KeyOfUnit(side.unit) or nil
	local overlay = side.overlay
	if key ~= side.key then
		side.key = key
		if overlay then overlay:Blank() end
	end
	if not key then return end
	local global, category, rank = ns.Viewer.Shown(key)
	if not (global or category) then
		if overlay then overlay:Blank() end
		return
	end
	if overlay == nil then
		local frame = Compat.UI.GameFrame(side.frame)
		local portrait = frame and portraitOf(side, frame)
		if not portrait then return end
		local why
		overlay, why = Overlay.New(frame, portrait, PLACE)
		if why == "LOCKED" then return wait() end
		side.overlay = overlay or false
	end
	if overlay and not overlay:Paint(global, category, rank) then wait() end
end

function TargetFrames.Refresh()
	for _, side in ipairs(SIDES) do update(side) end
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	Overlay.Hear({
		PLAYER_TARGET_CHANGED = function() update(target) end,
		PLAYER_FOCUS_CHANGED = function() update(focus) end,
		UNIT_NAME_UPDATE = function(unit)
			unit = Safe.Value(unit)
			for _, side in ipairs(SIDES) do
				if side.unit == unit then update(side) end
			end
		end,
		PLAYER_ENTERING_WORLD = TargetFrames.Refresh,
	})
	Overlay.Listen(function(key)
		for _, side in ipairs(SIDES) do
			if key == nil or side.key == key then update(side) end
		end
	end)
end)
