-- Compat, the others (SPEC-01 §9.7.5): the group, the units and their auras, the guild and the friends. A part of the
-- door to the game: see Common.lua. From other parts, asked of ns.Compat when called: Player.Realm and UI.CreateFrame.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, call, str = tools.api, tools.first, tools.field, tools.call, tools.str
local num, bool, id, shownName = tools.num, tools.bool, tools.id, tools.shownName
local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pcall, ipairs = type, pcall, ipairs
local floor, min = math.floor, math.min

api(20, {
	{ id = "Group.InGroup", path = "IsInGroup" },
	{ id = "Group.InRaid", path = "IsInRaid" },
	{ id = "Group.Units", path = "GetNumGroupMembers" },
	{ id = "Unit.IsPlayer", path = "UnitIsPlayer" },
	{ id = "Unit.Name", path = "UnitName", note = "the helper of the boost indicator (M3.4), shown to the player only" },
	{ id = "Unit.NameParts", path = "UnitName", note = "the key of another player for a badge (M4.8) 🔍 V13" },
	{ id = "Unit.NameParts", path = "UnitFullName", note = "where UnitName gives no second part 🔍 V13" },
	{ id = "Unit.IsUnit", path = "UnitIsUnit", note = "🔍 V21" },
	{ id = "Unit.InMyGroup", path = "UnitInParty" },
	{ id = "Unit.InMyGroup", path = "UnitInRaid" },
	{ id = "Unit.AffectingCombat", path = "UnitAffectingCombat" },
})
api(40, {
	{ id = "Auras.HelpfulOnPlayer", path = "C_UnitAuras.GetAuraDataByIndex", note = "🔍 V20" },
	{ id = "Auras.Watch", path = "CreateFrame", note = "a frame for UNIT_AURA of the player only" },
})
api(160, {
	{ id = "Unit.IsAFK", path = "UnitIsAFK", note = "🔍 I2" },
	{ id = "Unit.IsDeadOrGhost", path = "UnitIsDeadOrGhost" },
	{ id = "Unit.OnTaxi", path = "UnitOnTaxi", note = "🔍 I15" },
	{ id = "Unit.BossLevel", path = "UnitLevel", note = "boss1..boss5 🔍 I5" },
})
api(280, {
	-- M3.8: the blocking conditions of the celebrations (Celebrations/Conditions.lua, which names the other frames)
	{ id = "Unit.Speed", path = "GetUnitSpeed", note = "0 while a ship or zeppelin carries the character 🔍" },
})
api(300, {
	-- M4.3: the channel of the realm and the chat of the group (Network/Discovery.lua), 🔍 V4
	{ id = "Group.Channel", path = "IsInGroup", note = "with 2, the group of the group finder 🔍" },
	{ id = "Group.Channel", path = "IsInRaid" },
})
api(320, {
	-- M4.4: who is never evicted from the known profiles (Domain/Profiles/ProfileStore.lua), 🔍
	{ id = "Guild.Size", path = "IsInGuild" },
	{ id = "Guild.Size", path = "GetNumGuildMembers", note = "0 until the client has the list 🔍" },
	{ id = "Guild.Member", path = "GetGuildRosterInfo", note = "who is offline too, and with the surname? 🔍" },
	{ id = "Guild.Ask", path = "C_GuildInfo.GuildRoster", note = "🔍" },
	{ id = "Friends.Size", path = "C_FriendList.GetNumFriends", note = "🔍" },
	{ id = "Friends.Name", path = "C_FriendList.GetFriendInfoByIndex", note = "with the surname? 🔍" },
})

---------------------------------------------------------------------------------------------------------------------
-- Group, units, auras
---------------------------------------------------------------------------------------------------------------------
local Group = {}
Compat.Group = Group

function Group.InGroup()
	return first("IsInGroup") == true
end

function Group.InRaid()
	return first("IsInRaid") == true
end

-- Where a message for the whole group goes: "INSTANCE_CHAT" in a group of the group finder, else "RAID" or "PARTY"; nil
-- out of a group.
function Group.Channel()
	if first("IsInGroup", 2) == true then return "INSTANCE_CHAT" end   -- LE_PARTY_CATEGORY_INSTANCE, a FrameXML constant
	if first("IsInRaid") == true then return "RAID" end
	if first("IsInGroup") == true then return "PARTY" end
	return nil
end

-- The unit tokens of the other members: "party1".."party4", or "raid1".."raid40" without the player.
function Group.Units()
	local units = {}
	local n = num(first("GetNumGroupMembers")) or 0
	if n <= 1 then return units end
	if Group.InRaid() then
		for i = 1, min(n, 40) do
			local unit = "raid" .. i
			if first("UnitIsUnit", unit, "player") ~= true then units[#units + 1] = unit end
		end
	else
		for i = 1, min(n - 1, 4) do units[#units + 1] = "party" .. i end
	end
	return units
end

-- One element per other member, in the order of Group.Units: the level, -1 (a "??" level, far above the player), or
-- false when it is secret or unknown 🔍 V19.
function Group.MemberLevels()
	local out = {}
	for i, unit in ipairs(Group.Units()) do
		local v = num(first("UnitLevel", unit))
		if v and (v >= 1 or v == -1) then out[i] = v else out[i] = false end
	end
	return out
end

local Unit = {}
Compat.Unit = Unit

-- The level of a unit (-1 for "??"), nil when secret or unknown.
function Unit.Level(unit)
	local v = num(first("UnitLevel", unit))
	if v and (v >= 1 or v == -1) then return v end
	return nil
end

-- The name of a unit as the player reads it, nil when secret or unknown. The second result of UnitName is a realm, left
-- out, or the surname on a client without realm names (seen in game for the player only; for the others to verify 🔍).
function Unit.Name(unit)
	local v = call("UnitName", unit)
	local name, second = v and str(v[1]), v and str(v[2])
	if second and Compat.Player.Realm() then second = nil end
	return shownName(name, second)
end

function Unit.IsPlayer(unit)
	return bool(first("UnitIsPlayer", unit))
end

-- The two parts of another player's name, as the client gives them: the name and the realm, or on a client without
-- realms the surname 🔍; the second is nil when there is none. Nothing at all when a part is secret. Without tables:
-- a tooltip asks many times a second.
function Unit.NameParts(unit)
	local state, name, second = Safe.Call("UnitName", unit)
	if state ~= "ok" or not str(name) then return nil end
	if str(second) then return name, second end
	if not Compat.Player.Realm() then   -- UnitFullName gives the surname where UnitName does not (seen for the player only)
		local full, _, surname = Safe.Call("UnitFullName", unit)
		if full == "secret" then return nil end
		if full == "ok" and str(surname) then return name, surname end
	end
	return name
end

-- Whether two tokens are the same unit; nil when the answer is secret 🔍 V21.
function Unit.IsUnit(a, b)
	return bool(first("UnitIsUnit", a, b))
end

-- true when the unit is in the player's party or raid (UnitInRaid answers an index or nil); nil when an answer is
-- secret or missing and the other does not say yes.
function Unit.InMyGroup(unit)
	local party, partyState = call("UnitInParty", unit)
	local raid, raidState = call("UnitInRaid", unit)
	if (party and party[1]) or (raid and raid[1] ~= nil and raid[1] ~= false) then return true end
	if partyState == "ok" and raidState == "ok" then return false end
	return nil
end

function Unit.AffectingCombat(unit)
	return bool(first("UnitAffectingCombat", unit))
end

-- AFK, dead or ghost, on a flight path: nil when the answer is secret or missing (🔍 I2, I15).
function Unit.IsAFK(unit) return bool(first("UnitIsAFK", unit)) end
function Unit.IsDeadOrGhost(unit) return bool(first("UnitIsDeadOrGhost", unit)) end
function Unit.OnTaxi(unit) return bool(first("UnitOnTaxi", unit)) end

-- The speed of a unit now, in yards per second (0 standing still); nil when the answer is secret or missing 🔍.
function Unit.Speed(unit)
	local v = num(first("GetUnitSpeed", unit))
	if v and v >= 0 then return v end
	return nil
end

-- The level of "boss<i>" (i = 1..5) during an encounter, only a number above 0 (-1, 0 and secret give nil): a fallback
-- of the level table (SPEC-03 §7.12.7, 🔍 I5).
function Unit.BossLevel(i)
	if type(i) ~= "number" or i < 1 or i > 5 or i ~= floor(i) then return nil end
	local v = num(first("UnitLevel", "boss" .. i))
	if v and v > 0 and v == floor(v) then return v end
	return nil
end

Compat.Auras = {}

-- The helpful auras on the player: { auraInstanceID, sourceUnit } per aura, sourceUnit nil when secret or absent
-- 🔍 V20. An aura whose id is secret is skipped.
Compat.Auras.MAX = 100
function Compat.Auras.HelpfulOnPlayer()
	local out = {}
	for i = 1, Compat.Auras.MAX do
		local values, state = call("C_UnitAuras.GetAuraDataByIndex", "player", i, "HELPFUL")
		if not values then break end
		local aura = values[1]
		if aura == nil and state ~= "secret" then break end
		local id = num(field(aura, "auraInstanceID"))
		if id then out[#out + 1] = { auraInstanceID = id, sourceUnit = str(field(aura, "sourceUnit")) } end
	end
	return out
end

-- fn() at every UNIT_AURA of the player. The client is asked for that unit only, so the auras of the others never reach
-- the addon and no unit is compared here (AceEvent has no unit events). Returns the function that stops it, or nil when it
-- cannot be registered.
function Compat.Auras.Watch(fn)
	local frame = Compat.UI.CreateFrame("Frame")
	local ok = frame and pcall(function()
		frame:SetScript("OnEvent", function() fn() end)
		frame:RegisterUnitEvent("UNIT_AURA", "player")
	end)
	if not ok then return nil end
	return function() frame:UnregisterEvent("UNIT_AURA") end
end

---------------------------------------------------------------------------------------------------------------------
-- The guild and the friends (M4.4, Domain/Profiles/ProfileStore.lua) 🔍. The names are as the client writes them:
-- Config.KeyOfName reads them. One name for each call.
---------------------------------------------------------------------------------------------------------------------
Compat.Guild, Compat.Friends = {}, {}

-- How many members the guild has, the player included; 0 out of a guild; nil while the client has not the list, or does
-- not say: Guild.Ask asks it for the list, which comes some seconds later.
function Compat.Guild.Size()
	local inGuild = bool((first("IsInGuild")))
	if inGuild == false then return 0 end
	return inGuild and id((first("GetNumGuildMembers"))) or nil
end

function Compat.Guild.Ask() return call("C_GuildInfo.GuildRoster") ~= nil end

function Compat.Guild.Member(i) return str((first("GetGuildRosterInfo", i))) end

-- The list of friends of the character. The friends of Battle.net are not read: what the client gives is their account.
function Compat.Friends.Size() return id((first("C_FriendList.GetNumFriends"))) or 0 end

function Compat.Friends.Name(i) return str(field(first("C_FriendList.GetFriendInfoByIndex", i), "name")) end
