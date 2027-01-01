-- Mock client, part 7n: the frames the game protects, and the ones a badge stands on. New in Azeroth Prestige (M4.9).
--
-- Imitates: the combat lockdown of protected frames; the compact party and raid frames with CompactUnitFrame_SetUnit;
-- TargetFrame and FocusFrame with their portrait. Dump: only IsProtected, InCombatLockdown and CompactUnitFrame_SetUnit
-- are there. The names of the frames, the fields `unit` and `portrait` and which frames are protected are FrameXML:
-- assumptions to verify in game.
--
-- In combat every call that shows, hides, moves, sizes or re-parents a protected frame, a frame inside one or one
-- anchored to one, and every CreateFrame inside one, is an error: it is kept in Mock.protected.violations AND in
-- Mock.errors, so a test fails even when the addon swallows it, ADDON_ACTION_BLOCKED is fired and the call raises. This is
-- stricter than the client, which lets an addon do some of these to its own frames: the rule of the addon is "no
-- protected frame is touched in combat". A field written on such a frame by the addon is an error at any moment.
--
--   Mock.protected.Protect(frame)          the game protects that frame
--   Mock.protected.violations              { "SetPoint", ... }
--   Mock.gameFrames.Group{ party = 5, raid = 40, groups = true }   builds CompactPartyFrameMember1.., and CompactRaidFrame1..
--                                          or, with groups, CompactRaidGroup1Member1..; they have no unit
--   Mock.gameFrames.Give({ "party1", ... }, prefix)   the game gives the frames of that prefix ("CompactPartyFrameMember",
--                                          "CompactRaidFrame") their units, in order, and takes it from the others
--   Mock.gameFrames.Party(style)           builds the party frames with portraits (M4.10): PartyFrame.MemberFrame1..4,
--                                          or, with "global", PartyMemberFrame1..4; "none": without a portrait
--   Mock.gameFrames.Portraits(style)       builds TargetFrame and FocusFrame, with the portrait in the field `portrait`,
--                                          in TargetFrameContainer.Portrait ("container"), in a global ("global"), or
--                                          nowhere ("none")
local Mock = ...
local W = Mock.world

local Widget = getmetatable(UIParent).__index
local protected = { violations = {} }
Mock.protected = protected

-- true for a protected frame, and for a frame inside one or anchored to one
local function held(frame, depth)
	depth = depth or 0
	if type(frame) ~= "table" or depth > 8 then return false end
	if rawget(frame, "_protected") then return true end
	if held(rawget(frame, "_parent"), depth + 1) then return true end
	for _, point in ipairs(rawget(frame, "_points") or {}) do
		if held(point[2], depth + 1) then return true end
	end
	return false
end

local function refuse(what)
	protected.violations[#protected.violations + 1] = what
	Mock.errors[#Mock.errors + 1] = { message = "a protected frame touched: " .. what, trace = debugstack() }
	Mock.Fire("ADDON_ACTION_BLOCKED", "AzerothPrestige", what)
	error("ADDON_ACTION_BLOCKED: " .. what, 3)
end

-- The textures and texts of a frame are regions: they can be changed, not moved.
local function region(frame) return frame._type == "Texture" or frame._type == "FontString" end

-- Installed with the first protected frame, so the other tests pay nothing.
local installed = false
local function install()
	if installed then return end
	installed = true
	for _, name in ipairs({ "Show", "Hide", "SetShown", "SetParent", "SetPoint", "SetAllPoints", "ClearAllPoints", "SetSize",
		"SetWidth", "SetHeight", "SetScale", "SetAlpha", "SetFrameLevel", "SetFrameStrata", "SetAttribute", "EnableMouse",
		"SetID", "Raise" }) do
		local previous = Widget[name] or function() end
		local moves = name == "SetPoint" or name == "SetAllPoints" or name == "SetParent"
		Widget[name] = function(self, a, b, ...)
			if W.inCombat and not region(self) and (held(self) or (moves and (held(a) or held(b)))) then refuse(name) end
			return previous(self, a, b, ...)
		end
	end
	local create = CreateFrame
	function CreateFrame(kind, name, parent, template)
		if W.inCombat and held(parent) then refuse("CreateFrame") end
		return create(kind, name, parent, template)
	end
end

function protected.Protect(frame)
	install()
	frame._protected = true
	setmetatable(frame, { __index = Widget, __newindex = function(t, key, value)
		if type(key) == "string" and key:sub(1, 1) == "_" then return rawset(t, key, value) end
		protected.violations[#protected.violations + 1] = "field " .. tostring(key)
		Mock.errors[#Mock.errors + 1] = { message = "a field written on a frame of the game: " .. tostring(key),
			trace = debugstack() }
	end })
	return frame
end

local game = {}
Mock.gameFrames = game

local function build(name)
	return _G[name] or protected.Protect(CreateFrame("Button", name, UIParent))
end

function game.Group(config)
	for i = 1, config.party or 0 do build("CompactPartyFrameMember" .. i) end
	for i = 1, config.raid or 0 do
		build(config.groups and ("CompactRaidGroup%dMember%d"):format(math.ceil(i / 5), (i - 1) % 5 + 1)
			or "CompactRaidFrame" .. i)
	end
end

-- The game does it in combat too: it is its own code.
function CompactUnitFrame_SetUnit(frame, unit)
	rawset(frame, "unit", unit)
end

function game.Give(units, prefix)
	local i = 1
	while _G[prefix .. i] do
		CompactUnitFrame_SetUnit(_G[prefix .. i], units[i])
		i = i + 1
	end
end

-- The default party frames with portraits (M4.10): PartyFrame.MemberFrame1..4 with their .Portrait, or, with "global",
-- PartyMemberFrame1..4 and PartyMemberFrame1Portrait..4; "none" builds them without a portrait. The frames show
-- "party<i>" by their place; the game gives them no unit field of ours to read.
function game.Party(style)
	local parent = style ~= "global" and build("PartyFrame")
	for i = 1, 4 do
		if style == "global" then
			local frame = build("PartyMemberFrame" .. i)
			if not _G["PartyMemberFrame" .. i .. "Portrait"] then frame:CreateTexture("PartyMemberFrame" .. i .. "Portrait") end
		else
			local frame = rawget(parent, "MemberFrame" .. i)
			if not frame then
				frame = protected.Protect(CreateFrame("Button", nil, parent))
				rawset(parent, "MemberFrame" .. i, frame)
				if style ~= "none" then rawset(frame, "Portrait", frame:CreateTexture()) end
			end
		end
	end
end

function game.Portraits(style)
	for _, name in ipairs({ "TargetFrame", "FocusFrame" }) do
		local frame = build(name)
		if style == "container" then
			local container = CreateFrame("Frame", nil, frame)
			rawset(container, "Portrait", container:CreateTexture())
			rawset(frame, "TargetFrameContainer", container)
		elseif style == "global" then
			frame:CreateTexture(name .. "Portrait")
		elseif style ~= "none" then
			rawset(frame, "portrait", frame:CreateTexture())
		end
	end
end
