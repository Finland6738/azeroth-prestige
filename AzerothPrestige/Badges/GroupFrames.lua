-- Badges/GroupFrames: the badge on the compact party and raid frames (SPEC-08 §14.4, M4.9). Lua 5.1. New in Azeroth
-- Prestige.
--
--   GroupFrames.Scan()          looks at every compact frame: who it is for, and the badge
--
-- The game protects these frames: a badge is made, anchored and painted only out of combat. In a fight a frame that is
-- given to somebody else loses its badge, and gets the new one at the end. Inside instances the names of the group may be
-- secret: then there is no badge. The frames are found by their names 🔍 (FrameXML, not in the dump); missing ones, or
-- those of another addon, have no badge (adapters are M7). One icon only, the Global when the viewer sees it: the frames
-- are small. It never asks for data (D-61).
local _, ns = ...
local GroupFrames = {}
ns.GroupFrames, ns.modules = GroupFrames, ns.modules or {}
ns.modules.GroupFrames = GroupFrames

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, tremove = type, pairs, ipairs, table.remove
local Compat, Features, Overlay = ns.Compat, ns.Features, ns.Overlay

GroupFrames.DELAY = 0.2       -- after a change of the group: the game gives the frames their units first
GroupFrames.MAX_RAID = 100    -- CompactRaidFrame1, 2...: members, pets and main tanks

local SETTING = "badge.show.group"
-- In the middle of the right edge: the name and the debuffs to dispel are above it, the buffs below.
local AT = { "RIGHT", "RIGHT", -2, 0 }
local PLACE = { size = 16, single = true, At = function() return AT end }

local frames = {}             -- the compact frames found so far; the game never takes one away
local names = {}              -- the fixed names not found yet
local nextRaid = 1            -- CompactRaidFrame<n> are made in order, when they are needed
local made = {}               -- frame -> its overlay, false where the client refused one
local units, keys = {}, {}    -- frame -> the unit and the player of the last scan
local hooked = false

for i = 1, 5 do names[#names + 1] = "CompactPartyFrameMember" .. i end
for group = 1, 8 do
	for i = 1, 5 do names[#names + 1] = "CompactRaidGroup" .. group .. "Member" .. i end
end

local function scan() GroupFrames.Scan() end
local function later() ns.Timers:Within(GroupFrames.DELAY, scan, "badges.group") end
local wait = Overlay.WhenCalm("badges.group", scan)

-- After the game gave a compact frame its unit. The nameplates pass here too, also the forbidden ones: `frame` is only
-- looked up among ours, never asked anything.
local function onUnit(frame, unit)
	if Safe.IsSecret(frame) or not Overlay.Wanted(SETTING) then return end
	unit = Safe.Value(unit)
	if units[frame] ~= nil then
		if units[frame] == unit then return end
		if made[frame] then made[frame]:Blank() end
		units[frame], keys[frame] = false, nil
		later()
	elseif type(unit) == "string" and (unit == "player" or unit:find("^party%d") or unit:find("^raid%d")) then
		later()
	end
end

-- The group changed: a token may be somebody else already, before the game gives the frames again.
local function onRoster()
	if not Overlay.Wanted(SETTING) then return end
	for frame, key in pairs(keys) do
		if ns.Viewer.KeyOfUnit(units[frame]) ~= key then
			keys[frame] = nil
			if made[frame] then made[frame]:Blank() end
		end
	end
	later()
end

local function find()
	for i = #names, 1, -1 do
		local frame = Compat.UI.GameFrame(names[i])
		if frame then
			frames[#frames + 1] = frame
			tremove(names, i)
		end
	end
	while nextRaid <= GroupFrames.MAX_RAID do
		local frame = Compat.UI.GameFrame("CompactRaidFrame" .. nextRaid)
		if not frame then break end
		frames[#frames + 1] = frame
		nextRaid = nextRaid + 1
	end
end

-- true when the badge has to wait for the end of the fight.
local function update(frame)
	local unit = Compat.UI.UnitOf(frame)
	local key = unit and ns.Viewer.KeyOfUnit(unit) or nil
	local overlay = made[frame]
	if overlay and keys[frame] ~= key then overlay:Blank() end
	units[frame], keys[frame] = unit or false, key
	local global, category, rank
	if key then global, category, rank = ns.Viewer.Shown(key) end
	if not (global or category) then
		if overlay then overlay:Blank() end
		return false
	end
	if overlay == nil then
		local why
		overlay, why = Overlay.New(frame, frame, PLACE)
		if why == "LOCKED" then return true end
		made[frame] = overlay or false
	end
	return overlay and not overlay:Paint(global, category, rank)
end

function GroupFrames.Scan()
	if not Overlay.Wanted(SETTING) then
		for frame, overlay in pairs(made) do
			if overlay then overlay:Blank() end
			units[frame], keys[frame] = nil, nil
		end
		return
	end
	if not hooked then hooked = Compat.UI.AfterGame("CompactUnitFrame_SetUnit", onUnit) end
	find()
	local locked = false
	for _, frame in ipairs(frames) do
		if update(frame) then locked = true end
	end
	if locked then wait() end
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	Overlay.Hear({
		GROUP_ROSTER_UPDATE = onRoster,
		PLAYER_ENTERING_WORLD = later,
		UNIT_NAME_UPDATE = function(unit)
			unit = Safe.Value(unit)
			if type(unit) == "string" and (unit:find("^party%d") or unit:find("^raid%d")) then later() end
		end,
	})
	Overlay.Listen(function(key)
		if key == nil then return later() end
		for _, other in pairs(keys) do
			if other == key then return later() end
		end
	end)
end)
