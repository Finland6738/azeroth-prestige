-- Compat, the instances (SPEC-01 §9.7.5): where the player is, the lockouts, the LFG dungeons and the Encounter
-- Journal. A part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, call, str, num = tools.api, tools.first, tools.call, tools.str, tools.num
local bool, int, id = tools.bool, tools.int, tools.id
local Safe = LibStub("AzerothLib-Safe-1.0")
local min = math.min

api(50, {
	{ id = "Instance.Info", path = "IsInInstance" },
})
api(150, {
	-- M2.2: the accessors of the trackers (SPEC-01 §9.12.3, the assumptions I1-I22 of SPEC-03 §7.12.10, all 🔍)
	{ id = "Instance.Details", path = "GetInstanceInfo", note = "🔍 I3" },
	{ id = "Instance.EncounterInProgress", path = "C_InstanceEncounter.IsEncounterInProgress", note = "🔍 I1" },
	{ id = "Instance.LockoutDone", path = "C_RaidLocks.IsEncounterComplete", note = "🔍 I4" },
	{ id = "Instance.LockoutId", path = "GetNumSavedInstances", note = "🔍 Q30" },
	{ id = "Instance.LockoutId", path = "GetSavedInstanceInfo", note = "🔍 Q30" },
	{ id = "Instance.AskSaved", path = "RequestRaidInfo", note = "answered by UPDATE_INSTANCE_INFO 🔍 Q30" },
	{ id = "Instance.DungeonLevels", path = "GetLFGDungeonInfo", note = "🔍 I5" },
})
api(230, {
	-- M2.10: the development export of the content tables (Commands/Export.lua, SPEC-03 §7.12.8, SPEC-11 Q29, all 🔍)
	{ id = "Instance.DungeonInfo", path = "GetLFGDungeonInfo", note = "the 13th value is the size, the 23rd the instance id 🔍 Q29" },
	{ id = "Journal.Tiers", path = "EJ_GetNumTiers", note = "🔍 Q29" },
	{ id = "Journal.SelectTier", path = "EJ_SelectTier", note = "🔍 Q29" },
	{ id = "Journal.Instances", path = "EJ_GetInstanceByIndex", note = "the 11th value is the instance id 🔍 Q29" },
	{ id = "Journal.Encounters", path = "EJ_GetEncounterInfoByIndex", note = "the 7th value is the encounter id 🔍 Q29" },
})
api(270, {
	{ id = "Instance.Name", path = "GetRealZoneText", note = "with an instance id 🔍" },
})

local Instance = {}
Compat.Instance = Instance

local INSTANCE_TYPES = { none = true, party = true, raid = true, pvp = true, arena = true, scenario = true }

-- inInstance, instanceType ("none" | "party" | "raid" | "pvp" | "arena" | "scenario"); nil, nil when unknown.
function Instance.Info()
	local values = call("IsInInstance")
	if not values then return nil, nil end
	local inside, kind = values[1], str(values[2])
	if inside == nil or not INSTANCE_TYPES[kind or ""] then return nil, nil end
	return inside and true or false, kind
end

-- The instance the player is in: { instanceID, difficultyID, maxPlayers, instanceType, lfgID, name } (GetInstanceInfo
-- 🔍 I3), nil when the instance id is not readable. lfgID and name (the client's, only for the comments of the content
-- export, M2.13) are nil when the client gives none.
function Instance.Details()
	local v = call("GetInstanceInfo")
	if not v then return nil end
	local instanceID = id(v[8])
	if not instanceID then return nil end
	local kind = str(v[2])
	return { instanceID = instanceID, difficultyID = int(v[3]) or 0, maxPlayers = int(v[5]) or 0,
		instanceType = INSTANCE_TYPES[kind or ""] and kind or nil, lfgID = id(v[10]), name = str(v[1]) }
end

-- true while a boss encounter runs (🔍 I1); nil when the client does not say.
function Instance.EncounterInProgress()
	return bool(first("C_InstanceEncounter.IsEncounterInProgress"))
end

-- true when the lockout says the encounter is done (a kill the addon did not see, 🔍 I4); nil when unknown.
function Instance.LockoutDone(instanceID, encounterID, difficultyID)
	if not (id(instanceID) and id(encounterID) and int(difficultyID)) then return nil end
	return bool(first("C_RaidLocks.IsEncounterComplete", instanceID, encounterID, difficultyID))
end

Instance.MAX_SAVED = 100

-- The id of the player's active lockout of the instance (GetSavedInstanceInfo, 14th value = the instance id, Q30 🔍),
-- nil when there is none or it is not readable.
function Instance.LockoutId(instanceID)
	if not id(instanceID) then return nil end
	local n = int(first("GetNumSavedInstances")) or 0
	for i = 1, min(n, Instance.MAX_SAVED) do
		local v = call("GetSavedInstanceInfo", i)
		if v and id(v[14]) == instanceID and v[5] == true then return num(v[2]) end
	end
	return nil
end

-- Asks the client for a fresh list of the saved instances, the one LockoutId reads: UPDATE_INSTANCE_INFO says that it is
-- there (#122) 🔍. true when the call ran.
function Instance.AskSaved() return call("RequestRaidInfo") ~= nil end

-- min, max level of an LFG dungeon (GetLFGDungeonInfo, the 4th and 5th values; the fallback of L, 🔍 I5), nil when
-- unknown. The LFG id is Instance.Details().lfgID.
function Instance.DungeonLevels(lfgID)
	if not id(lfgID) then return nil end
	local v = call("GetLFGDungeonInfo", lfgID)
	local lo, hi = v and id(v[4]), v and id(v[5])
	if lo and hi and lo <= hi then return lo, hi end
	return nil
end

-- An LFG dungeon for the development export (Commands/Export.lua, Q29): { name, min, max, size, instanceID }, nil when the
-- id is unknown or its levels are not readable. size (the 13th value, maxPlayers) and instanceID (the 23rd, the id of
-- GetInstanceInfo) are nil when unreadable 🔍.
function Instance.DungeonInfo(lfgID)
	if not id(lfgID) then return nil end
	local v = call("GetLFGDungeonInfo", lfgID)
	local lo, hi = v and id(v[4]), v and id(v[5])
	if not (lo and hi and lo <= hi) then return nil end
	return { name = str(v[1]), min = lo, max = hi, size = id(v[13]), instanceID = id(v[23]) }
end

-- The name of an instance by its id, nil when unknown.
function Instance.Name(instanceID)
	if not id(instanceID) then return nil end
	return str(first("GetRealZoneText", instanceID))
end

-- The Encounter Journal (the development export, Commands/Export.lua, Q29; every value 🔍 until the probe runs)
local Journal = {}
Compat.Journal = Journal
Journal.MAX = 200

-- The number of tiers (expansions) of the journal; nil when unknown.
function Journal.Tiers() return id(first("EJ_GetNumTiers")) end

-- Selects a tier; true when the call ran.
function Journal.SelectTier(tier)
	if not id(tier) then return false end
	return (Safe.Call("EJ_SelectTier", tier)) == "ok"
end

-- The instances of the selected tier, dungeons or raids: { { journalID, name, instanceID } }, instanceID being the id
-- GetInstanceInfo gives (the 11th value 🔍). The second result counts the entries left out (an id not readable).
function Journal.Instances(raid)
	local out, skipped = {}, 0
	for i = 1, Journal.MAX do
		local v = call("EJ_GetInstanceByIndex", i, raid == true)
		if not v or v[1] == nil then break end
		local journalID, instanceID = id(v[1]), id(v[11])
		if journalID and instanceID then
			out[#out + 1] = { journalID = journalID, name = str(v[2]), instanceID = instanceID }
		else
			skipped = skipped + 1
		end
	end
	return out, skipped
end

-- The encounters of a journal instance in the journal's order: { { encounterID, name } }, encounterID being the id of
-- ENCOUNTER_END (the 7th value 🔍). The second result counts the entries left out.
function Journal.Encounters(journalID)
	local out, skipped = {}, 0
	if not id(journalID) then return out, skipped end
	for i = 1, Journal.MAX do
		local v = call("EJ_GetEncounterInfoByIndex", i, journalID)
		if not v or v[1] == nil then break end
		local encounterID = id(v[7])
		if encounterID then
			out[#out + 1] = { encounterID = encounterID, name = str(v[1]) }
		else
			skipped = skipped + 1
		end
	end
	return out, skipped
end
