-- Badges/Nameplates: the badge above the nameplate of a player (SPEC-08 §14.4, M4.9). Lua 5.1. New in Azeroth Prestige.
--
--   Nameplates.Added(unit), .Removed(unit)   the unit tokens of NAME_PLATE_UNIT_ADDED and _REMOVED
--   Nameplates.Refresh()                     every plate again
--
-- The game keeps its plates and gives each one to many units, so the badge of a plate (Badges/Overlay.lua) is made once,
-- stays with the plate and is used again with it: adding a unit changes textures and makes nothing. It is emptied when
-- the unit leaves and once more when a unit comes, so that nobody gets the badge of who was there before. A forbidden
-- plate (friends inside instances 🔍 V3) is never touched. A plate the game protects waits for the end of the fight;
-- the others do not. It never asks for data (D-61).
local _, ns = ...
local Nameplates = {}
ns.Nameplates, ns.modules = Nameplates, ns.modules or {}
ns.modules.Nameplates = Nameplates

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs = type, pairs, ipairs
local Config, Compat, Features, Overlay = ns.Config, ns.Compat, ns.Features, ns.Overlay

local SETTING = "badge.show.plates"
local AT = {
	above = { "BOTTOM", "TOP", 0, 2 },
	left = { "RIGHT", "LEFT", -2, 0 },
	right = { "LEFT", "RIGHT", 2, 0 },
}
local PLACE = { size = 24, At = function() return AT[Config:Setting("badge.position")] or AT.above end }

local made = {}      -- plate -> its overlay, false where the client refused one
local used = {}      -- unit token -> the overlay of its plate
local keys = {}      -- unit token -> the player on that plate

local wait = Overlay.WhenCalm("badges.plates", function() Nameplates.Refresh() end)

local function free(overlay)
	if used[overlay.unit] == overlay then used[overlay.unit] = nil end
	overlay.unit = nil
	overlay:Blank()
end

local function clear()
	for unit in pairs(keys) do keys[unit] = nil end
	for _, overlay in pairs(made) do
		if overlay and overlay.unit then free(overlay) end
	end
end

local function draw(unit, key)
	local global, category, rank = ns.Viewer.Shown(key)
	local overlay = used[unit]
	if not (global or category) then
		if overlay then overlay:Blank() end
		return
	end
	if not overlay then
		local plate = Compat.NamePlates.For(unit)
		if not plate then return end
		overlay = made[plate]
		if overlay == nil then
			local why
			overlay, why = Overlay.New(plate, plate, PLACE)
			if why == "LOCKED" then return wait() end
			made[plate] = overlay or false
		end
		if not overlay then return end
		overlay.unit, used[unit] = unit, overlay
	end
	if not overlay:Paint(global, category, rank) then wait() end
end

-- A token that cannot be read: nobody knows which plate it is, so no plate keeps its badge.
local function readable(unit)
	unit = Safe.Value(unit)
	if type(unit) == "string" then return unit end
	clear()
	return nil
end

function Nameplates.Removed(unit)
	unit = readable(unit)
	if not unit then return end
	keys[unit] = nil
	if used[unit] then free(used[unit]) end
end

function Nameplates.Added(unit)
	unit = readable(unit)
	if not unit then return end
	Nameplates.Removed(unit)
	if not Overlay.Wanted(SETTING) then return end
	local plate = Compat.NamePlates.For(unit)
	if not plate then return end
	local left = made[plate]
	if left and left.unit then free(left) end   -- the game did not say that the last one left
	local key = ns.Viewer.KeyOfUnit(unit)
	if not key then return end
	keys[unit] = key
	draw(unit, key)
end

function Nameplates.Refresh()
	clear()
	if not Overlay.Wanted(SETTING) then return end
	for _, unit in ipairs(Compat.NamePlates.Units()) do Nameplates.Added(unit) end
end

-- A name the client had not loaded yet.
local function onName(unit)
	unit = Safe.Value(unit)
	if type(unit) == "string" and unit:find("^nameplate%d+$") then Nameplates.Added(unit) end
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	Overlay.Hear({ NAME_PLATE_UNIT_ADDED = Nameplates.Added, NAME_PLATE_UNIT_REMOVED = Nameplates.Removed,
		UNIT_NAME_UPDATE = onName, PLAYER_ENTERING_WORLD = Nameplates.Refresh })
	Overlay.Listen(function(key)
		if key == nil then return Nameplates.Refresh() end
		for unit, other in pairs(keys) do
			if other == key then draw(unit, key) end
		end
	end)
end)
