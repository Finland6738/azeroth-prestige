-- Compat, the player and the client (SPEC-01 §9.7.5): who we are, on which client, the names of the class and race
-- of another player, and our lifetime honorable kills. A part of the door to the game: see Common.lua.
-- Adapted from Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013).
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, call, str = tools.api, tools.first, tools.field, tools.call, tools.str
local num, bool, int, id, shownName = tools.num, tools.bool, tools.int, tools.id, tools.shownName
local Who = LibStub("AzerothLib-Client-1.0")   -- not "Client": that is Compat.Client below
local floor = math.floor

api(10, {
	{ id = "Player.Name", path = "UnitName" },
	{ id = "Player.Name", path = "UNKNOWNOBJECT", absent = true, note = "a FrameXML global string: a name not loaded yet" },
	{ id = "Player.Realm", path = "GetNormalizedRealmName", note = "gives \"\" on Forever (seen in game, 2026-11-29)" },
	{ id = "Player.ShownName", path = "UnitName", note = "with Player.Surname" },
	{ id = "Player.Surname", path = "UnitFullName", note = "2nd result: the surname on Forever (Accord, 2026-11-27)" },
	{ id = "Player.Realm", path = "GetRealmName" },
	{ id = "Player.GUID", path = "UnitGUID" },
	{ id = "Player.Level", path = "UnitLevel" },
	{ id = "Player.MaxLevel", path = "GetMaxPlayerLevel" },
	{ id = "Player.AskPlayed", path = "RequestTimePlayed", note = "the answer is TIME_PLAYED_MSG 🔍" },
	{ id = "Player.ClassID", path = "UnitClass" },
	{ id = "Player.Faction", path = "UnitFactionGroup" },
	{ id = "Player.Class", path = "UnitClass", note = "the profile (M3.5)" },
	{ id = "Player.Race", path = "UnitRace", note = "the profile (M3.5)" },
	{ id = "Player.RaceID", path = "UnitRace", note = "the profile of the network (M4.5)" },
	{ id = "Client.Guild", path = "GetGuildInfo", note = "azeroth-lib's Client, the profile (M3.5)" },
	{ id = "Creature.Class", path = "C_CreatureInfo.GetClassInfo", note = "the page of another player (M4.11) 🔍" },
	{ id = "Creature.Race", path = "C_CreatureInfo.GetRaceInfo", note = "the page of another player (M4.11) 🔍" },
	{ id = "Player.IsTrial", path = "IsTrialAccount" },
	{ id = "Player.IsTrial", path = "IsVeteranTrialAccount" },
	{ id = "Client.Locale", path = "GetLocale" },
	{ id = "Client.Build", path = "GetBuildInfo" },
	{ id = "Client.RealmType", path = "C_GameRules.IsHardcoreActive", note = "no API is known for PvP and RP realms 🔍 V17" },
})
api(220, {
	{ id = "PvP.LifetimeHK", path = "GetPVPLifetimeStats" },
})

---------------------------------------------------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------------------------------------------------
local Player = {}
Compat.Player = Player

-- Who the player is comes from azeroth-lib's Client (L.5, ADR 0021), which also knows whether the client has said it yet.
-- The first name, nil when unknown: also while the client says "Unknown", its word for a name not loaded yet.
function Player.Name() return (Who.Name()) end

-- The realm without spaces, hyphens and apostrophes; nil on a client without realm names (WoW Forever), and while it may
-- only be late.
function Player.Realm() return (Who.Realm()) end

-- The surname of a WoW Forever character; nil with a realm, and until the client has said that there is none.
function Player.Surname() return (Who.Surname()) end

-- The name as the player reads it: "Name Surname" on WoW Forever, else the name alone; nil when unknown. Only to show it:
-- what is saved is Config.CharKey (the owner's rule for all the addons, 2026-12-31).
function Player.ShownName()
	return shownName(Player.Name(), Player.Surname())
end

-- The realm part of the keys: Player.Realm, else Player.NO_REALM on a client without realm names (WoW Forever), as
-- Azeroth Accord does (Player.RealmKey), so a character there still has a key (SPEC-11 Q32).
Player.NO_REALM = "Forever"
function Player.RealmKey() return Player.Realm() or Player.NO_REALM end

-- Whether the client has said who the player is, so that Name, Realm and Surname make a key. Without a realm the answer is
-- no until PLAYER_ENTERING_WORLD: before it a realm or a surname that is missing may only be late. The only place that
-- decides it (ADR 0021). The library's own key serves only for this: ours is made by Config.CharKey.
function Player.Identified() return Who.PlayerKey() ~= nil end

function Player.GUID()
	return str(first("UnitGUID", "player"))
end

function Player.Level()
	local v = num(first("UnitLevel", "player"))
	if v and v >= 1 then return v end
	return nil
end

-- The highest level of the game (GetMaxPlayerLevel); 60, the level cap of Forever, when the client does not say.
function Player.MaxLevel()
	local v = num(first("GetMaxPlayerLevel"))
	if v and v >= 1 and v <= 1000 and v == floor(v) then return v end
	return 60
end

-- Asks the game for the time played; the answer comes as the event TIME_PLAYED_MSG(total, this level), in seconds, and
-- the chat windows print it unless Chat.Mute holds them. false when the client has no such function.
function Player.AskPlayed() return call("RequestTimePlayed") ~= nil end

function Player.ClassID()
	local values = call("UnitClass", "player")
	return values and num(values[3]) or nil
end

-- The class name in the client's language and the class file ("WARRIOR"), nil when unknown.
function Player.Class()
	local values = call("UnitClass", "player")
	if not values then return nil end
	return str(values[1]), str(values[2])
end

-- The race name in the client's language, nil when unknown.
function Player.Race()
	return str(first("UnitRace", "player"))
end

-- The number of the race, nil when unknown.
function Player.RaceID()
	local values = call("UnitRace", "player")
	return values and num(values[3]) or nil
end

-- "A" or "H", nil when unknown (or neutral).
function Player.Faction()
	local v = first("UnitFactionGroup", "player")
	if v == "Horde" then return "H" end
	if v == "Alliance" then return "A" end
	return nil
end

-- true on a trial or veteran-trial account (no addon messages, SPEC-01 §3.1); nil when neither answer is readable.
function Player.IsTrial()
	local trial = call("IsTrialAccount")
	local veteran = call("IsVeteranTrialAccount")
	local a, b = trial and bool(trial[1]), veteran and bool(veteran[1])
	if a == nil and b == nil then return nil end
	return a == true or b == true
end

---------------------------------------------------------------------------------------------------------------------
-- Client
---------------------------------------------------------------------------------------------------------------------
local Client = {}
Compat.Client = Client

function Client.Locale()
	return str(first("GetLocale"))
end

-- The client version and build ("1.60.1", "70170"), nil when unknown.
function Client.Build()
	local values = call("GetBuildInfo")
	if not values then return nil end
	return str(values[1]), str(values[2])
end

-- The Interface number of the client (16001 on Forever 1.60.1), nil when unknown.
function Client.Interface()
	local values = call("GetBuildInfo")
	return values and num(values[4]) or nil
end

-- "hardcore" when the realm's game rules say so (C_GameRules.IsHardcoreActive); nil otherwise: no API is known that
-- tells normal, PvP, RP and RP-PvP realms apart 🔍 V17.
function Client.RealmType()
	if first("C_GameRules.IsHardcoreActive") == true then return "hardcore" end
	return nil
end

-- The class and the race of another player, by the numbers their profile carries (M4.11, 🔍): the names in the client's
-- language and, for the colour, the class file ("WARRIOR"); nil when unknown.
local Creature = {}
Compat.Creature = Creature

function Creature.Class(classID)
	if not id(classID) then return nil end
	local info = first("C_CreatureInfo.GetClassInfo", classID)
	return str(field(info, "className")), str(field(info, "classFile"))
end

function Creature.Race(raceID)
	if not id(raceID) then return nil end
	return str(field(first("C_CreatureInfo.GetRaceInfo", raceID), "raceName"))
end

Compat.PvP = {}

-- The lifetime honorable kills (GetPVPLifetimeStats), nil when unknown: saved by the backfill for M5.
function Compat.PvP.LifetimeHK() return int(first("GetPVPLifetimeStats")) end
