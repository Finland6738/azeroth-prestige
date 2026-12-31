-- Adapted from Azeroth Accord (Tests/mock/60_client.lua), same owner, GPL-3.0 (ADR 0013).
-- Mock client, part 7: the player, the client build, the realm, the instance and the addon manager.
--
-- Imitates: Ambiguate, UnitName, UnitFullName, UnitGUID, UnitLevel, UnitClass, UnitRace, UnitFactionGroup, UnitIsUnit,
-- UnitIsPlayer, UnitExists, UnitIsConnected, GetRealmName, GetNormalizedRealmName, GetLocale, GetBuildInfo,
-- GetCurrentRegion(Name), WOW_PROJECT_ID / WOW_PROJECT_CAMELOT, IsLoggedIn, IsTrialAccount, IsVeteranTrialAccount,
-- IsRestrictedAccount, C_GameRules.IsHardcoreActive, IsInGuild, GetGuildInfo, IsInInstance, GetMaxPlayerLevel,
-- GetAddOnMetadata, C_AddOns.GetAddOnMetadata / IsAddOnLoaded / DoesAddOnExist / GetAddOnEnableState / GetNumAddOns /
-- GetAddOnInfo.
-- Dump files: ../WoW-Addons/docs/api/ (Player-Character, AddOns-Scripting); api.json "meta" gives the build
-- (1.60.1, interface 16001). The numeric value of WOW_PROJECT_CAMELOT is not in the dump: use the constant, never a
-- number. How the client tells a PvP or RP realm is not confirmed (probe check V17): only Hardcore is mocked, through
-- C_GameRules.IsHardcoreActive. GetMaxPlayerLevel is "to verify" in the spec.
--
-- Configure with Mock.player (kept across Mock.Reload): name, realm (display name, may contain spaces; "" imitates WoW
-- Forever, where GetRealmName and GetNormalizedRealmName give "" and UnitFullName gives the surname), surname, faction
-- ("Horde" or "Alliance"), level, classFile ("WARRIOR"), classId, locale, maxLevel, guid, realmType ("normal", "pvp",
-- "rp", "rppvp", "hardcore"), trial, veteranTrial, guild (the guild's name, nil = none), loggedIn.
-- player.late = { name = true, realm = true, surname = true } is what the client has not said yet: a name not loaded is
-- UNKNOWNOBJECT ("Unknown"; name = "none": no answer at all), a late realm is "" everywhere, a late surname is missing.
-- The fake disk (Tests/lib/harness.lua) still knows who the character is.
-- Mock.SetInstance(type) moves the player into an instance ("party", "raid", "pvp", "arena", "scenario") or out (nil).
local Mock, H = ...
local W = Mock.world

W.player = W.player or {
	name = "Testchar", realm = "Test Realm", faction = "Horde", level = 60, classFile = "WARRIOR", classId = 1,
	race = "Orc", raceFile = "Orc", raceId = 2, realmType = "normal", trial = false, veteranTrial = false,
	locale = "enUS", maxLevel = 60, loggedIn = false, guid = "Player-1-0000A001",
}
local player = W.player
Mock.player = player

WOW_PROJECT_MAINLINE, WOW_PROJECT_CLASSIC = 1, 2
WOW_PROJECT_CAMELOT = 99
WOW_PROJECT_ID = WOW_PROJECT_CAMELOT

local CLASS_NAMES = {
	WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}

local function isPlayer(unit) return unit == "player" or unit == nil end

function GetLocale() return player.locale end
UNKNOWNOBJECT = "Unknown"
local function isLate(what) return player.late ~= nil and player.late[what] end

local function givenRealm() return isLate("realm") and "" or player.realm end
function GetRealmName() return givenRealm() end
function GetNormalizedRealmName() return (givenRealm():gsub("[%s%-']", "")) end
function GetBuildInfo() return "1.60.1", "70170", "Oct  1 2026", 16001, "1.60.1", "Release" end
function GetCurrentRegion() return 3 end   -- EU
function GetCurrentRegionName() return "EU" end

-- Ambiguate(fullName, context): "none" and "mail" drop the realm of the player's own realm, "short" drops every
-- realm, "all" keeps the name as it is.
function Ambiguate(fullName, context)
	local name, realm = fullName:match("^([^%-]+)%-(.+)$")
	if not name then return fullName end
	if context == "all" then return fullName end
	if context == "short" or realm == GetNormalizedRealmName() then return name end
	return fullName
end

local function givenName()
	local late = isLate("name")
	if late == "none" then return nil end
	return late and UNKNOWNOBJECT or player.name
end
function UnitName(unit)
	if isPlayer(unit) then return givenName(), nil end
end
function UnitFullName(unit)
	if not isPlayer(unit) then return end
	if player.realm == "" then   -- WoW Forever: the surname, never a realm
		return givenName(), not isLate("surname") and player.surname or nil
	end
	if isLate("realm") then return givenName(), nil end
	return givenName(), GetNormalizedRealmName()
end
function UnitGUID(unit) if isPlayer(unit) then return player.guid end end
function UnitLevel(unit) if isPlayer(unit) then return player.level end return 0 end
function UnitIsUnit(a, b) return isPlayer(a) and isPlayer(b) end
function UnitIsPlayer(unit) return isPlayer(unit) end
function UnitExists(unit) return isPlayer(unit) end
function UnitIsConnected(unit) return isPlayer(unit) end
function UnitClass(unit)
	if isPlayer(unit) then return CLASS_NAMES[player.classFile] or player.classFile, player.classFile, player.classId end
end
function UnitRace(unit)
	if isPlayer(unit) then return player.race, player.raceFile, player.raceId end
end
function UnitFactionGroup(unit)
	if isPlayer(unit) then return player.faction, player.faction end   -- englishFaction, localizedFaction
end
function GetMaxPlayerLevel() return player.maxLevel end

function IsLoggedIn() return player.loggedIn end
function IsTrialAccount() return player.trial == true end
function IsVeteranTrialAccount() return player.veteranTrial == true end
function IsRestrictedAccount() return player.trial == true or player.veteranTrial == true end

C_GameRules = {}
function C_GameRules.IsHardcoreActive() return player.realmType == "hardcore" end

function IsInGuild() return player.guild ~= nil end
function GetGuildInfo(unit)
	if isPlayer(unit) and player.guild then return player.guild, "Member", 2, nil end
end

-- The instance the player is in (kept across Mock.Reload); the events of a loading screen and of a new zone follow.
function IsInInstance()
	if W.instance then return true, W.instance end
	return false, "none"
end

function Mock.SetInstance(instanceType)
	W.instance = instanceType
	Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
end

-- AddOn metadata comes from the TOC the harness parsed. Other addons: Mock.addons[folder] = { loaded = bool,
-- enabled = bool (default true), version = "1.0.2", title = "Name", security = "INSECURE" }; a folder that is not listed
-- does not exist. Kept across Mock.Reload. By index the addons are this one and the listed ones, by folder name.
W.addons = W.addons or {}
Mock.addons = W.addons
-- The folder of index `i`, or `i` itself when it already is a name.
local function addonName(i)
	if type(i) ~= "number" then return i end
	local names = { H.addonName }
	for name in pairs(W.addons) do names[#names + 1] = name end
	table.sort(names)
	return names[i]
end
local function getMetadata(name, field)
	name = addonName(name)
	if name == H.addonName then return H.tocFields[field] end
	local a = W.addons[name]
	if a and field == "Version" then return a.version end
end
GetAddOnMetadata = getMetadata
C_AddOns = {
	GetAddOnMetadata = getMetadata,
	-- loadedOrLoading, loaded
	IsAddOnLoaded = function(name)
		name = addonName(name)
		if name == H.addonName or name == nil then return true, true end
		local a = W.addons[name]
		local loaded = a ~= nil and a.loaded == true
		return loaded, loaded
	end,
	GetNumAddOns = function()
		local n = 1
		for _ in pairs(W.addons) do n = n + 1 end
		return n
	end,
	-- name, title, notes, loadable, reason, security
	GetAddOnInfo = function(index)
		local name = addonName(index)
		if name == H.addonName then return name, H.tocFields.Title, H.tocFields.Notes, true, nil, "INSECURE" end
		local a = W.addons[name]
		if a then return name, a.title or name, "", true, nil, a.security or "INSECURE" end
	end,
	DoesAddOnExist = function(name) return name == H.addonName or W.addons[name] ~= nil end,
	-- Enum.AddOnEnableState: 0 none, 1 some characters, 2 all
	GetAddOnEnableState = function(name)
		if name == H.addonName then return 2 end
		local a = W.addons[name]
		if not a or a.enabled == false then return 0 end
		return 2
	end,
}
function IsAddOnLoaded(name) return (C_AddOns.IsAddOnLoaded(name)) end
