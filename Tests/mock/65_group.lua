-- Adapted from Azeroth Accord (Tests/mock/65_group.lua), same owner, GPL-3.0 (ADR 0013).
-- Mock client, part 7a: the party or raid.
--
-- Imitates: IsInGroup, IsInRaid, GetNumGroupMembers, GetNumSubgroupMembers, GetRaidRosterInfo, UnitIsInMyGuild,
-- UnitInParty, UnitInRaid, UnitIsGroupLeader, C_PartyInfo.InviteUnit, and UnitGUID / UnitName / UnitExists /
-- UnitLevel / UnitClass / UnitIsPlayer / UnitIsConnected / UnitAffectingCombat / UnitIsUnit for party1..4 and
-- raid1..40 (the player's own answers stay those of Tests/mock/60_client.lua).
-- Dump: IsInGroup, IsInRaid, GetNumGroupMembers, GetRaidRosterInfo are api.json globals; the Unit functions are in the
-- Unit system. UnitLevel answers -1 for a unit far above the player (probe check V19), and members' values may be
-- secret in instances (V2, V19).
--
-- Configure (kept across Mock.Reload):
--   Mock.group.instance = true    the group is one of the group finder
--   Mock.group.Set{ raid = false, members = { { name = "Ally", guid = "Player-1-...", inGuild = true, class = "MAGE",
--                   level = 60, subgroup = 1, connected = true, combat = false }, ... } }
--                   the OTHER members; level may be -1 ("??") or Mock.SECRET; fires GROUP_ROSTER_UPDATE
--   Mock.group.Leave()
--   Mock.group.SetLevel(index, level)    one member's level; fires UNIT_LEVEL with the unit token
--   Mock.group.secretGUIDs / secretLevels   true: every other member's GUID and name / level is a secret value
--   Mock.group.invites     names given to C_PartyInfo.InviteUnit
--   Mock.group.notLeader   true: UnitIsGroupLeader("player") answers false
local Mock, H = ...
local W = Mock.world

W.group = W.group or { raid = false, members = {}, secretGUIDs = false, secretLevels = false, invites = {} }
local group = W.group
Mock.group = group

C_PartyInfo = C_PartyInfo or {}
function C_PartyInfo.InviteUnit(name) group.invites[#group.invites + 1] = name end

function group.Set(config)
	group.raid = config.raid == true
	group.members = {}
	for i, m in ipairs(config.members or {}) do
		local level = m.level
		if level == nil then level = 60 end
		group.members[i] = { name = m.name or ("Member" .. i), guid = m.guid or string.format("Player-1-%08X", 0x2000 + i),
			inGuild = m.inGuild == true, class = m.class or "WARRIOR", level = level, subgroup = m.subgroup or 1,
			realm = m.realm, connected = m.connected ~= false, combat = m.combat == true }
	end
	Mock.Fire("GROUP_ROSTER_UPDATE")
end

function group.Leave()
	group.raid, group.members = false, {}
	Mock.Fire("GROUP_ROSTER_UPDATE")
end

function group.SetLevel(index, level)
	local m = group.members[index] or error("Mock.group.SetLevel: no member " .. tostring(index), 2)
	m.level = level
	Mock.Fire("UNIT_LEVEL", (group.raid and "raid" or "party") .. index)
end

local function inGroup() return #group.members > 0 end

-- category: 1 a group made by the players, 2 one of the group finder (Mock.group.instance = true); without it, any.
function IsInGroup(category)
	return inGroup() and (category == nil or (category == 2) == (group.instance == true))
end
function IsInRaid() return inGroup() and group.raid end
function GetNumGroupMembers() return inGroup() and (#group.members + 1) or 0 end
-- The other members of the player's own party (subgroup 1 in a raid).
function GetNumSubgroupMembers()
	if not group.raid then return #group.members end
	local n = 0
	for _, m in ipairs(group.members) do if m.subgroup == 1 then n = n + 1 end end
	return n
end

-- The member behind a unit token, "player" for the player's own raid token, nil for another token. The player is the
-- last raid index here (the client may put them anywhere); party tokens never include them.
local function memberOf(unit)
	if type(unit) ~= "string" then return nil end
	local n = tonumber(unit:match("^party(%d)$"))
	if n and not group.raid then return group.members[n] end
	n = tonumber(unit:match("^raid(%d+)$"))
	if n and group.raid then
		if n == #group.members + 1 then return "player" end
		return group.members[n]
	end
	return nil
end

-- Replaces a Unit function: member(m) for another member's token, the previous function for every other unit (with
-- "player" for the player's own raid token).
local function forMembers(name, member)
	local previous = _G[name]
	_G[name] = function(unit, ...)
		local m = memberOf(unit)
		if m == "player" then return previous("player", ...) end
		if m then return member(m) end
		return previous(unit, ...)
	end
end

forMembers("UnitGUID", function(m)
	if group.secretGUIDs then return Mock.Secret(m.guid) end
	return m.guid
end)
forMembers("UnitName", function(m)
	if group.secretGUIDs then return Mock.Secret(m.name), nil end
	return m.name, m.realm
end)
forMembers("UnitLevel", function(m)
	if group.secretLevels then return Mock.Secret(0) end
	return m.level
end)
forMembers("UnitClass", function(m) return m.class, m.class end)
forMembers("UnitExists", function() return true end)
forMembers("UnitIsPlayer", function() return true end)
forMembers("UnitIsConnected", function(m) return m.connected end)

-- Two tokens are the same unit when they lead to the same member (or both to the player).
local playerIsUnit = UnitIsUnit
function UnitIsUnit(a, b)
	local x, y = memberOf(a), memberOf(b)
	if x == "player" then a, x = "player", nil end
	if y == "player" then b, y = "player", nil end
	if x or y then return x == y end
	return playerIsUnit(a, b)
end

function UnitAffectingCombat(unit)
	local m = memberOf(unit)
	if unit == "player" or m == "player" then return W.inCombat == true end
	return m ~= nil and m.combat == true
end

local function inMyGroup(unit)
	return inGroup() and (unit == "player" or memberOf(unit) ~= nil)
end
function UnitInParty(unit) return inMyGroup(unit) end
function UnitInRaid(unit) return group.raid and inMyGroup(unit) end

function UnitIsInMyGuild(unit)
	local m = memberOf(unit)
	if unit == "player" or m == "player" then return IsInGuild() end
	if m then return m.inGuild and IsInGuild() end
	return false
end

-- name, rank, subgroup, level, class, fileName, zone, online, isDead, role, isML
function GetRaidRosterInfo(index)
	if not group.raid then return nil end
	local m = memberOf("raid" .. index)
	if m == "player" then
		local p = W.player
		return p.name, 0, 1, p.level, p.classFile, p.classFile, "Orgrimmar", true, false, "NONE", false
	end
	if not m then return nil end
	local name, level = m.name, m.level
	if group.secretGUIDs then name = Mock.Secret(name) end
	if group.secretLevels then level = Mock.Secret(0) end
	return name, 0, m.subgroup, level, m.class, m.class, "Orgrimmar", m.connected, false, "NONE", false
end

-- The player leads the group unless Mock.group.notLeader is true.
function UnitIsGroupLeader(unit)
	if unit ~= "player" then return false end
	return inGroup() and group.notLeader ~= true
end
