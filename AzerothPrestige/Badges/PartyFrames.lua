-- Badges/PartyFrames: the badge on the portraits of the game's default party frames (SPEC-08 §14.4, M4.10). Lua 5.1. New
-- in Azeroth Prestige.
--
--   PartyFrames.Refresh()      the four frames again
--
-- With the usual settings of the game these may be the only frames a group of five sees. Which they are 🔍 (FrameXML, not
-- in the dump): PartyFrame.MemberFrame1..4, which the game may give anew when the group changes, or the globals
-- PartyMemberFrame1..4; the frame of place i is for "party<i>". Missing ones, or a missing portrait, have no badge and
-- raise nothing. One icon only, and the setting of the group frames (badge.show.group). The game protects these frames:
-- as on the portraits of target and focus, a badge is made and painted out of combat, and the one of who was there goes
-- away at once. It never asks for data (D-61).
local _, ns = ...
local PartyFrames = {}
ns.PartyFrames, ns.modules = PartyFrames, ns.modules or {}
ns.modules.PartyFrames = PartyFrames

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, ipairs = type, ipairs
local Compat, Features, Overlay = ns.Compat, ns.Features, ns.Overlay

PartyFrames.DELAY = 0.2       -- after a change of the group: the game gives its frames anew first

local SETTING = "badge.show.group"
-- On the lower edge of the portrait, a little below, so that the face stays visible.
local AT = { "BOTTOM", "BOTTOM", 0, -5 }
local PLACE = { size = 16, single = true, At = function() return AT end }

-- frame = the one of this place at the last look, key = who was there
local places = {}
for i = 1, 4 do places[i] = { unit = "party" .. i, member = "MemberFrame" .. i, global = "PartyMemberFrame" .. i } end
local made = {}               -- frame of the game -> its overlay, false where the client refused one

local function refresh() PartyFrames.Refresh() end
local function later() ns.Timers:Within(PartyFrames.DELAY, refresh, "badges.party") end
local wait = Overlay.WhenCalm("badges.party", refresh)

local function frameOf(place)
	return Compat.UI.Part(Compat.UI.GameFrame("PartyFrame"), place.member) or Compat.UI.GameFrame(place.global)
end

local function portraitOf(place, frame)
	return Compat.UI.Part(frame, "Portrait") or Compat.UI.Part(frame, "portrait")
		or Compat.UI.GameFrame(place.global .. "Portrait")
end

local function blank(frame)
	local overlay = frame and made[frame]
	if overlay then overlay:Blank() end
end

-- true when the badge has to wait for the end of the fight.
local function paint(place)
	local frame, key = place.frame, place.key
	if not frame then return false end
	local overlay = made[frame]
	local global, category, rank
	if key then global, category, rank = ns.Viewer.Shown(key) end
	if not (global or category) then
		blank(frame)
		return false
	end
	if overlay == nil then
		local portrait = portraitOf(place, frame)
		if not portrait then return false end
		local why
		overlay, why = Overlay.New(frame, portrait, PLACE)
		if why == "LOCKED" then return true end
		made[frame] = overlay or false
	end
	return overlay and not overlay:Paint(global, category, rank)
end

function PartyFrames.Refresh()
	local wanted = Overlay.Wanted(SETTING)
	-- first empty what no longer belongs there: a frame of one place may be given to another
	for _, place in ipairs(places) do
		local frame = frameOf(place)
		local key = frame and wanted and ns.Viewer.KeyOfUnit(place.unit) or nil
		if frame ~= place.frame or key ~= place.key then
			blank(place.frame)
			place.frame, place.key = frame, key
		end
	end
	local locked = false
	for _, place in ipairs(places) do
		if paint(place) then locked = true end
	end
	if locked then wait() end
end

-- The group changed: a token may be somebody else already, before the game gives the frames again.
local function onRoster()
	if not Overlay.Wanted(SETTING) then return end
	for _, place in ipairs(places) do
		if place.key and ns.Viewer.KeyOfUnit(place.unit) ~= place.key then
			blank(place.frame)
			place.key = nil
		end
	end
	later()
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	Overlay.Hear({
		GROUP_ROSTER_UPDATE = onRoster,
		PLAYER_ENTERING_WORLD = later,
		UNIT_NAME_UPDATE = function(unit)
			unit = Safe.Value(unit)
			if type(unit) == "string" and unit:find("^party%d") then refresh() end
		end,
	})
	Overlay.Listen(function(key)
		-- a setting of the badges (this one too) or our own rank
		if key == nil then return later() end
		for _, place in ipairs(places) do
			if place.key == key then return later() end
		end
	end)
end)
