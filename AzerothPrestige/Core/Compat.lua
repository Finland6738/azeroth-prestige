-- Compat: the only door to the game API (SPEC-01 §9.7.5). Every call is guarded: a missing, failing or secret-returning
-- API turns one feature off, never the addon. Code outside this file (and Core/Init.lua, which loads before it) never
-- calls the client directly (SPEC-01 §9.6); Tests/test_compat.lua checks it. The guard itself (missing, raising,
-- refused, secret) is azeroth-lib's Safe module (ADR 0020). Lua 5.1.
-- Adapted from Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013): Player, the time and the timers
-- come from there; guild, club, LFG, professions, guild bank, calendar, BattleTag and
-- channels are left out; the chat restrictions moved to Core/Restrictions.lua; Client, Group.MemberLevels, Unit,
-- NamePlates, Auras, Instance, Quests and Reputation are new, and so are Map, Taxi, Professions, Text and PvP (M2.2)
-- and Journal (M2.10), and Cinematic, Unit.Speed and the frames of the blocking conditions (M3.8), and Group.Channel and
-- Channel (M4.3), and Guild and Friends (M4.4), and the frames of the game under a badge (M4.9).
--
-- Every API used is listed in Compat.API, and Tests/test_compat.lua checks each path against the WoW Forever API dump
-- (../WoW-Addons/docs/api.json, read only, ADR 0002); the paths the dump lacks are marked `absent`. The M0 probe results
-- are not in yet: what depends on them is marked 🔍 with its check, and degrades to nil / false / {} without an error.
local ADDON, ns = ...
local Compat = {}
ns.Compat, ns.modules = Compat, ns.modules or {}
ns.modules.Compat = Compat

local Safe = LibStub("AzerothLib-Safe-1.0")
local Who = LibStub("AzerothLib-Client-1.0")   -- not "Client": that is Compat.Client below

local type, pcall, select, ipairs, tostring = type, pcall, select, ipairs, tostring
local floor, min = math.floor, math.min

-- The APIs this file (and Core/Restrictions.lua through Safe.Call) uses: { id = the accessor, path, note, absent }.
-- absent = true: not in the dump (a FrameXML global, or a name to verify in game). Name, surname, realm and guild are read
-- by azeroth-lib's Client: their rows tell in /azp debug what the client lacks.
Compat.API = {
	{ id = "Player.Name", path = "UnitName" },
	{ id = "Player.Name", path = "UNKNOWNOBJECT", absent = true, note = "a FrameXML global string: a name not loaded yet" },
	{ id = "Player.Realm", path = "GetNormalizedRealmName", note = "gives \"\" on Forever (seen in game, 2026-11-29)" },
	{ id = "Player.ShownName", path = "UnitName", note = "with Player.Surname" },
	{ id = "Player.Surname", path = "UnitFullName", note = "2nd result: the surname on Forever (Accord, 2026-11-27)" },
	{ id = "Player.Realm", path = "GetRealmName" },
	{ id = "Player.GUID", path = "UnitGUID" },
	{ id = "Player.Level", path = "UnitLevel" },
	{ id = "Player.MaxLevel", path = "GetMaxPlayerLevel" },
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
	{ id = "NamePlates.Units", path = "C_NamePlate.GetNamePlates", note = "the token is the FrameXML field namePlateUnitToken 🔍 V3" },
	{ id = "Auras.HelpfulOnPlayer", path = "C_UnitAuras.GetAuraDataByIndex", note = "🔍 V20" },
	{ id = "Auras.Watch", path = "CreateFrame", note = "a frame for UNIT_AURA of the player only" },
	{ id = "Instance.Info", path = "IsInInstance" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetInfo", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetQuestObjectives", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetMaxNumQuestsCanAccept", note = "the limit of the rows 🔍 V6" },
	{ id = "Reputation.Standings", path = "C_Reputation.GetNumFactions", note = "collapsed headers hide rows 🔍" },
	{ id = "Reputation.Standings", path = "C_Reputation.GetFactionDataByIndex", note = "collapsed headers hide rows 🔍" },
	{ id = "Reputation.Reactions", path = "C_Reputation.GetNumFactions", note = "🔍 I10" },
	{ id = "Reputation.Reactions", path = "C_Reputation.GetFactionDataByIndex", note = "reaction 1..8 🔍 I10" },
	{ id = "Time.Server", path = "GetServerTime" },
	{ id = "Time.Monotonic", path = "GetTime" },
	{ id = "Time.RealmDate", path = "C_DateAndTime.GetCurrentCalendarTime", note = "the realm's calendar and time of day 🔍 Q23" },
	{ id = "Timer.After", path = "C_Timer.NewTimer" },
	{ id = "Timer.NewTicker", path = "C_Timer.NewTicker" },
	{ id = "Chat.Line", path = "DEFAULT_CHAT_FRAME", absent = true, note = "a FrameXML global" },
	{ id = "Errors.Handler", path = "geterrorhandler" },
	{ id = "Errors.SetHandler", path = "seterrorhandler" },
	{ id = "UI.CreateFrame", path = "CreateFrame" },
	{ id = "UI.Parent", path = "UIParent", absent = true, note = "a FrameXML global" },
	{ id = "UI.Cursor", path = "GetCursorPosition", note = "the drag of the window (M3.4)" },
	{ id = "UI.AddToCompartment", path = "AddonCompartmentFrame", absent = true, note = "a FrameXML frame 🔍" },
	{ id = "UI.RegisterSettingsPanel", path = "Settings.RegisterCanvasLayoutCategory", absent = true, note = "a FrameXML table 🔍 M3.7" },
	{ id = "UI.RegisterSettingsPanel", path = "Settings.RegisterAddOnCategory", absent = true, note = "a FrameXML table 🔍 M3.7" },
	{ id = "Restrictions.combat", path = "InCombatLockdown" },
	{ id = "UI.InLockdown", path = "InCombatLockdown", note = "the skip key frame of the celebrations (M3.9)" },
	{ id = "Sound.Play", path = "PlaySoundFile", note = "the jingles of the celebrations (M3.9) 🔍" },
	{ id = "Sound.Stop", path = "StopSound", note = "a skipped or suspended celebration (M3.9) 🔍" },
	{ id = "Restrictions.encounter", path = "C_InstanceEncounter.IsEncounterInProgress" },
	{ id = "Restrictions.chatLockdown", path = "C_ChatInfo.InChatMessagingLockdown", note = "🔍 V5" },
	-- M2.2: the accessors of the trackers (SPEC-01 §9.12.3, the assumptions I1-I22 of SPEC-03 §7.12.10, all 🔍)
	{ id = "Instance.Details", path = "GetInstanceInfo", note = "🔍 I3" },
	{ id = "Instance.EncounterInProgress", path = "C_InstanceEncounter.IsEncounterInProgress", note = "🔍 I1" },
	{ id = "Instance.LockoutDone", path = "C_RaidLocks.IsEncounterComplete", note = "🔍 I4" },
	{ id = "Instance.LockoutId", path = "GetNumSavedInstances", note = "🔍 Q30" },
	{ id = "Instance.LockoutId", path = "GetSavedInstanceInfo", note = "🔍 Q30" },
	{ id = "Instance.AskSaved", path = "RequestRaidInfo", note = "answered by UPDATE_INSTANCE_INFO 🔍 Q30" },
	{ id = "Instance.DungeonLevels", path = "GetLFGDungeonInfo", note = "🔍 I5" },
	{ id = "Unit.IsAFK", path = "UnitIsAFK", note = "🔍 I2" },
	{ id = "Unit.IsDeadOrGhost", path = "UnitIsDeadOrGhost" },
	{ id = "Unit.OnTaxi", path = "UnitOnTaxi", note = "🔍 I15" },
	{ id = "Unit.BossLevel", path = "UnitLevel", note = "boss1..boss5 🔍 I5" },
	{ id = "Quests.Count", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.InLog", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.InLog", path = "C_QuestLog.GetInfo", note = "🔍 V6" },
	{ id = "Quests.InLog", path = "C_QuestLog.GetMaxNumQuestsCanAccept", note = "the limit of the rows 🔍 V6" },
	{ id = "Quests.Traits", path = "C_QuestLog.GetQuestDifficultyLevel", note = "🔍 I8" },
	{ id = "Quests.Traits", path = "C_QuestLog.GetQuestTagInfo", note = "🔍 I7" },
	{ id = "Quests.Traits", path = "C_QuestLog.IsRepeatableQuest", note = "🔍 I7" },
	{ id = "Quests.Traits", path = "C_QuestLog.GetLogIndexForQuestID", note = "🔍 I7" },
	{ id = "Quests.IsCompleted", path = "C_QuestLog.IsQuestFlaggedCompleted", note = "🔍 I6" },
	{ id = "Quests.AllCompleted", path = "C_QuestLog.GetAllCompletedQuestIDs", note = "🔍 I9" },
	{ id = "Quests.RequestLoad", path = "C_QuestLog.RequestLoadQuestByID", note = "🔍 I8" },
	{ id = "Map.Best", path = "C_Map.GetBestMapForUnit", note = "🔍 I14" },
	{ id = "Map.Position", path = "C_Map.GetPlayerMapPosition", note = "🔍 I14" },
	{ id = "Map.WorldSize", path = "C_Map.GetMapWorldSize", note = "🔍 I14" },
	{ id = "Map.ExploredAreas", path = "C_MapExplorationInfo.GetExploredAreaIDsAtPosition", note = "🔍 I12" },
	{ id = "Map.ExploredAreas", path = "CreateVector2D", note = "a plain { x, y } without it" },
	{ id = "Map.ExploredOverlays", path = "C_MapExplorationInfo.GetExploredMapTextures", note = "🔍 I12" },
	{ id = "Taxi.MapID", path = "GetTaxiMapID", note = "🔍 I13" },
	{ id = "Taxi.Nodes", path = "C_TaxiMap.GetAllTaxiNodes", note = "🔍 I13" },
	{ id = "Taxi.KnownOnMap", path = "C_TaxiMap.GetTaxiNodesForMap", note = "🔍 I13" },
	{ id = "Professions.List", path = "GetProfessions", note = "🔍 I16" },
	{ id = "Professions.List", path = "GetProfessionInfo", note = "🔍 I16" },
	{ id = "Professions.RecipeCount", path = "C_TradeSkillUI.GetAllRecipeIDs", note = "with the window open 🔍 I17" },
	{ id = "Professions.RecipeIDs", path = "C_TradeSkillUI.GetAllRecipeIDs", note = "with the window open 🔍 I17" },
	{ id = "Professions.Learned", path = "C_TradeSkillUI.GetRecipeInfo", note = "with the window open 🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillReady", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillLinked", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillGuild", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsTradeSkillGuildMember", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsNPCCrafting", note = "🔍 I17" },
	{ id = "Professions.OwnWindow", path = "C_TradeSkillUI.IsDataSourceChanging", note = "🔍 I17" },
	{ id = "Professions.OpenLine", path = "C_TradeSkillUI.GetBaseProfessionInfo", note = "with the window open 🔍 I17" },
	{ id = "Text.Matches", path = "ERR_ZONE_EXPLORED", absent = true, note = "a FrameXML global string 🔍 I12" },
	{ id = "Text.Matches", path = "ERR_ZONE_EXPLORED_XP", absent = true, note = "a FrameXML global string 🔍 I12" },
	{ id = "Text.Matches", path = "ERR_NEWTAXIPATH", absent = true, note = "a FrameXML global string 🔍 I13" },
	{ id = "Text.MessageName", path = "GetGameMessageInfo", note = "the name of a message type 🔍 I12, I13" },
	{ id = "Time.Precise", path = "debugprofilestop" },
	{ id = "PvP.LifetimeHK", path = "GetPVPLifetimeStats" },
	-- M2.10: the development export of the content tables (Commands/Export.lua, SPEC-03 §7.12.8, SPEC-11 Q29, all 🔍)
	{ id = "Instance.DungeonInfo", path = "GetLFGDungeonInfo", note = "the 13th value is the size, the 23rd the instance id 🔍 Q29" },
	{ id = "Journal.Tiers", path = "EJ_GetNumTiers", note = "🔍 Q29" },
	{ id = "Journal.SelectTier", path = "EJ_SelectTier", note = "🔍 Q29" },
	{ id = "Journal.Instances", path = "EJ_GetInstanceByIndex", note = "the 11th value is the instance id 🔍 Q29" },
	{ id = "Journal.Encounters", path = "EJ_GetEncounterInfoByIndex", note = "the 7th value is the encounter id 🔍 Q29" },
	{ id = "Map.Info", path = "C_Map.GetMapInfo", note = "🔍 Q29" },
	{ id = "Map.Children", path = "C_Map.GetMapChildrenInfo", note = "🔍 Q29" },
	{ id = "Map.AreaName", path = "C_Map.GetAreaInfo", note = "🔍 Q29" },
	{ id = "Professions.RecipeName", path = "C_TradeSkillUI.GetRecipeInfo", note = "with the window open 🔍 Q29" },
	-- M3.6: the names History shows for the subject of an event
	{ id = "Quests.Title", path = "C_QuestLog.GetTitleForQuestID", note = "nil until the client has the quest 🔍" },
	{ id = "Reputation.Name", path = "C_Reputation.GetFactionDataByID", note = "🔍" },
	{ id = "Instance.Name", path = "GetRealZoneText", note = "with an instance id 🔍" },
	-- M3.8: the blocking conditions of the celebrations (Celebrations/Conditions.lua, which names the other frames)
	{ id = "Unit.Speed", path = "GetUnitSpeed", note = "0 while a ship or zeppelin carries the character 🔍" },
	{ id = "Cinematic.Playing", path = "InCinematic", note = "🔍" },
	{ id = "Cinematic.Playing", path = "IsInCinematicScene", note = "🔍" },
	{ id = "UI.Panel", path = "GetUIPanel", note = "the slots left, center, right, doublewide, fullscreen 🔍" },
	{ id = "UI.FrameShown", path = "WorldMapFrame", absent = true, note = "a FrameXML frame 🔍" },
	{ id = "UI.FrameShown", path = "CinematicFrame", absent = true, note = "a FrameXML frame 🔍" },
	{ id = "UI.FrameShown", path = "MovieFrame", absent = true, note = "a FrameXML frame 🔍" },
	-- M4.3: the channel of the realm and the chat of the group (Network/Discovery.lua), 🔍 V4
	{ id = "Group.Channel", path = "IsInGroup", note = "with 2, the group of the group finder 🔍" },
	{ id = "Group.Channel", path = "IsInRaid" },
	{ id = "Channel.Join", path = "JoinTemporaryChannel", note = "🔍 V4" },
	{ id = "Channel.Leave", path = "LeaveChannelByName", note = "🔍 V4" },
	{ id = "Channel.Number", path = "GetChannelName", note = "🔍 V4" },
	{ id = "Channel.Hide", path = "ChatFrame_RemoveChannel", note = "🔍 V4" },
	{ id = "Channel.Hide", path = "RemoveChatWindowChannel", note = "where the first is not there 🔍 V4" },
	-- M4.4: who is never evicted from the known profiles (Domain/ProfileStore.lua), 🔍
	{ id = "Guild.Size", path = "IsInGuild" },
	{ id = "Guild.Size", path = "GetNumGuildMembers", note = "0 until the client has the list 🔍" },
	{ id = "Guild.Member", path = "GetGuildRosterInfo", note = "who is offline too, and with the surname? 🔍" },
	{ id = "Guild.Ask", path = "C_GuildInfo.GuildRoster", note = "🔍" },
	{ id = "Friends.Size", path = "C_FriendList.GetNumFriends", note = "🔍" },
	{ id = "Friends.Name", path = "C_FriendList.GetFriendInfoByIndex", note = "with the surname? 🔍" },
	{ id = "Channel.Hide", path = "ChatFrame1", absent = true, note = "a FrameXML frame, and ChatFrame2 to ChatFrame10" },
	-- M4.8: the tooltips and the menus of units are FrameXML, not in the dump 🔍 V13
	{ id = "Tooltip.OnUnit", path = "TooltipDataProcessor.AddTooltipPostCall", absent = true, note = "FrameXML 🔍 V13" },
	{ id = "Tooltip.OnUnit", path = "Enum.TooltipDataType.Unit", absent = true, note = "FrameXML 🔍 V13" },
	{ id = "Menu.Modify", path = "Menu.ModifyMenu", absent = true, note = "FrameXML 🔍 V13" },
	-- M4.9: the frames of the game that carry a badge (Badges/Overlay.lua). The frames are FrameXML, not in the dump
	{ id = "NamePlates.For", path = "C_NamePlate.GetNamePlateForUnit", note = "nothing for a forbidden plate 🔍 V3" },
	{ id = "UI.MayTouch", path = "InCombatLockdown" },
	{ id = "UI.AfterGame", path = "hooksecurefunc" },
	{ id = "UI.AfterGame", path = "CompactUnitFrame_SetUnit", note = "the unit of a group frame changes 🔍" },
	{ id = "UI.GameFrame", path = "TargetFrame", absent = true, note = "a FrameXML frame, with its portrait 🔍" },
	{ id = "UI.GameFrame", path = "FocusFrame", absent = true, note = "a FrameXML frame, with its portrait 🔍" },
	{ id = "UI.GameFrame", path = "CompactPartyFrameMember1", absent = true, note = "FrameXML frames, 1 to 5 🔍" },
	{ id = "UI.GameFrame", path = "CompactRaidFrame1", absent = true, note = "FrameXML frames, as many as the raid asked for 🔍" },
	{ id = "UI.GameFrame", path = "CompactRaidGroup1Member1", absent = true, note = "FrameXML frames, 8 groups of 5 🔍" },
	-- M4.10: the default party frames with portraits (Badges/PartyFrames.lua) and the chat filters (Badges/Chat.lua)
	{ id = "UI.GameFrame", path = "PartyFrame", absent = true, note = "FrameXML, with MemberFrame1..4 and their portraits 🔍" },
	{ id = "UI.GameFrame", path = "PartyMemberFrame1", absent = true, note = "FrameXML frames, 1 to 4, where there is no PartyFrame 🔍" },
	{ id = "Chat.AddFilter", path = "ChatFrameUtil.AddMessageEventFilter", absent = true, note = "FrameXML 🔍 V12" },
	{ id = "Chat.AddFilter", path = "ChatFrame_AddMessageEventFilter", note = "the older way, in the dump 🔍 V12" },
}

---------------------------------------------------------------------------------------------------------------------
-- Guarded calls
---------------------------------------------------------------------------------------------------------------------
-- Safe.Call says what happened: "ok", "secret" (each secret result as nil), "missing", "error" (then the text of the
-- error), "blocked" (the client announced a refused action during the call). Only "ok" and "secret" give results.
-- Safe.Get gives EVERY result of those two and one nil otherwise, or nothing when the function returns nothing: where
-- only one value may pass, put it in parentheses.
local first, field = Safe.Get, Safe.Field

local function index(value, part) return value[part] end   -- for a pcall that must tell a secret entry from no entry

-- The results of a call that ran, secret ones as nil, as a table with their count, plus the state; nil, state when it
-- did not run.
local function pack(state, ...)
	if state == "ok" or state == "secret" then return { n = select("#", ...), ... }, state end
	return nil, state
end
local function call(path, ...)
	return pack(Safe.Call(path, ...))
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and v == v and v or nil end
local function bool(v)
	if v == nil then return nil end
	return v and true or false
end

---------------------------------------------------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------------------------------------------------
local Player = {}
Compat.Player = Player

-- "Name Surname". A name that already holds a space has its surname: the client may give the two together.
local function shownName(name, surname)
	if not name or not surname or name:find(" ", 1, true) then return name end
	return name .. " " .. surname
end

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

---------------------------------------------------------------------------------------------------------------------
-- Group, units, nameplates, auras, instance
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
	if second and Player.Realm() then second = nil end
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
	if not Player.Realm() then   -- UnitFullName gives the surname where UnitName does not (seen for the player only)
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

Compat.NamePlates = {}

-- The tokens ("nameplate3") of the nameplates the client shows and lets the addon touch (forbidden plates are not in
-- the answer of GetNamePlates 🔍 V3).
function Compat.NamePlates.Units()
	local out = {}
	local plates = first("C_NamePlate.GetNamePlates")
	if type(plates) ~= "table" then return out end
	for i = 1, 100 do
		local plate = field(plates, i)
		if plate == nil then break end
		local token = str(field(plate, "namePlateUnitToken"))
		if token and token:find("^nameplate%d+$") then out[#out + 1] = token end
	end
	return out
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

local function int(v)
	v = num(v)
	if v and v >= 0 and v == floor(v) then return v end
	return nil
end
local function id(v)
	v = int(v)
	if v and v > 0 then return v end
	return nil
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

---------------------------------------------------------------------------------------------------------------------
-- Quest log and reputation (the anti-boost flags of SPEC-02 §8.6.2)
---------------------------------------------------------------------------------------------------------------------
-- The name of an instance by its id, nil when unknown.
function Instance.Name(instanceID)
	if not id(instanceID) then return nil end
	return str(first("GetRealZoneText", instanceID))
end

local Quests = {}
Compat.Quests = Quests
Quests.MIN_ROWS = 200   -- the rows of the log are read at least up to here (25 quests, each with a header, are 50)

-- The rows of the quest log to read, whether they are all of them, and how many quests the client says it holds (nil when
-- it does not say). The limit only guards against an absurd answer: twice the quests the client lets a player accept, for
-- the headers 🔍 V6.
local function logRows()
	local rows, quests = first("C_QuestLog.GetNumQuestLogEntries")
	local most = int((first("C_QuestLog.GetMaxNumQuestsCanAccept"))) or 0
	local limit = math.max(2 * most, Quests.MIN_ROWS)
	rows = num(rows)
	return min(rows or 0, limit), rows ~= nil and rows <= limit, int(quests)
end

-- How many rows the quest log shows and how many quests it holds, each nil when unreadable 🔍 V6. One call and no table:
-- what tells cheaply that a quest came or went.
function Quests.Count()
	local rows, quests = first("C_QuestLog.GetNumQuestLogEntries")
	return num(rows), num(quests)
end

-- The progress of every quest in the log: { [questID] = the objectives fulfilled, each finished objective counting one
-- more }. A quest whose id, or an objective whose numbers, are secret or unreadable is left out (its progress is not
-- known) 🔍 V6. Headers are skipped.
function Quests.Progress()
	local out = {}
	for i = 1, (logRows()) do
		local info = first("C_QuestLog.GetInfo", i)
		local id = num(field(info, "questID"))
		if id and id > 0 and field(info, "isHeader") ~= true then
			local objectives = first("C_QuestLog.GetQuestObjectives", id)
			local total, readable = 0, type(objectives) == "table" and not Safe.IsSecret(objectives)
			for j = 1, readable and 20 or 0 do
				local o = field(objectives, j)
				if o == nil then break end
				local done = num(field(o, "numFulfilled"))
				if not done then readable = false break end
				total = total + done + (field(o, "finished") == true and 1 or 0)
			end
			if readable then out[id] = total end
		end
	end
	return out
end

-- The ids of the quests in the log, in its order: headers and unreadable ids are left out 🔍 V6. The second result is
-- true when the whole log was read: every row was a header or a quest with an id, and no quest the client counts is
-- missing (a row past the limit, or hidden under a closed header). Without it, a quest that is not listed may be there.
function Quests.InLog()
	local out = {}
	local n, whole, quests = logRows()
	for i = 1, n do
		local info = first("C_QuestLog.GetInfo", i)
		if field(info, "isHeader") ~= true then
			local questID = id(field(info, "questID"))
			if questID then out[#out + 1] = questID else whole = false end
		end
	end
	return out, whole and not (quests and #out < quests)
end

-- The traits of a quest: { l, elite, tag, repeatable, frequency }, each nil when unreadable (🔍 I7, I8); nil when none
-- is readable. frequency comes from the quest log, so only for a quest in the log.
function Quests.Traits(questID)
	if not id(questID) then return nil end
	local out = { l = id(first("C_QuestLog.GetQuestDifficultyLevel", questID)) }
	local tag = first("C_QuestLog.GetQuestTagInfo", questID)
	out.elite = bool(field(tag, "isElite"))
	out.tag = id(field(tag, "tagID"))
	out.repeatable = bool(first("C_QuestLog.IsRepeatableQuest", questID))
	local index = id(first("C_QuestLog.GetLogIndexForQuestID", questID))
	if index then out.frequency = int(field(first("C_QuestLog.GetInfo", index), "frequency")) end
	if out.l == nil and out.elite == nil and out.tag == nil and out.repeatable == nil and out.frequency == nil then
		return nil
	end
	return out
end

-- true when the quest is flagged completed (🔍 I6); nil when unknown.
-- The title of a quest, nil while the client does not know it.
function Quests.Title(questID)
	if not id(questID) then return nil end
	return str(first("C_QuestLog.GetTitleForQuestID", questID))
end

function Quests.IsCompleted(questID)
	if not id(questID) then return nil end
	return bool(first("C_QuestLog.IsQuestFlaggedCompleted", questID))
end

Quests.MAX_COMPLETED = 50000

-- The ids of the completed quests (🔍 I9), unreadable entries left out; nil when the client does not answer.
function Quests.AllCompleted()
	local list = first("C_QuestLog.GetAllCompletedQuestIDs")
	if type(list) ~= "table" then return nil end
	local out = {}
	for i = 1, Quests.MAX_COMPLETED do
		local v = field(list, i)
		if v == nil then break end
		v = id(v)
		if v then out[#out + 1] = v end
	end
	return out
end

-- Asks the client for the data of a quest that is not in the log (🔍 I8). true when the call ran.
function Quests.RequestLoad(questID)
	if not id(questID) then return false end
	return (Safe.Call("C_QuestLog.RequestLoadQuestByID", questID)) == "ok"
end

local Reputation = {}
Compat.Reputation = Reputation
Reputation.MAX = 300

-- The rows of the reputation list that have a reputation, as { factionID, data }: a collapsed header hides its rows
-- 🔍; headers without reputation and unreadable ids are left out.
local function factionRows()
	local out = {}
	local n = num(first("C_Reputation.GetNumFactions")) or 0
	for i = 1, min(n, Reputation.MAX) do
		local data = first("C_Reputation.GetFactionDataByIndex", i)
		local factionID = num(field(data, "factionID"))
		local header = field(data, "isHeader") == true and field(data, "isHeaderWithRep") ~= true
		if factionID and factionID > 0 and not header then out[#out + 1] = { factionID, data } end
	end
	return out
end

-- { [factionID] = currentStanding } (the reputation value) of the factions the list shows; unreadable rows are left out.
function Reputation.Standings()
	local out = {}
	for _, row in ipairs(factionRows()) do
		out[row[1]] = num(field(row[2], "currentStanding"))
	end
	return out
end

-- The name of a faction, nil when unknown.
function Reputation.Name(factionID)
	if not id(factionID) then return nil end
	return str(field(first("C_Reputation.GetFactionDataByID", factionID), "name"))
end

-- { [factionID] = reaction } of the same rows: the standing 1 (Hated) .. 8 (Exalted), 5 = Friendly (🔍 I10); a row whose
-- standing is secret or out of range is left out.
function Reputation.Reactions()
	local out = {}
	for _, row in ipairs(factionRows()) do
		local v = num(field(row[2], "reaction"))
		if v and v >= 1 and v <= 8 and v == floor(v) then out[row[1]] = v end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Map, flight paths, professions, texts, PvP (the trackers of M2, SPEC-01 §9.12.3, all 🔍)
---------------------------------------------------------------------------------------------------------------------
local Map = {}
Compat.Map = Map

local function unit01(v)
	v = num(v)
	if v and v >= 0 and v <= 1 then return v end
	return nil
end

-- The uiMapID the player is on, nil when unknown (🔍 I14).
function Map.Best() return id(first("C_Map.GetBestMapForUnit", "player")) end

-- The player's normalised position on the map: x, y in [0, 1]; nil when unknown (inside instances the client gives
-- none, 🔍 I14).
function Map.Position(mapID)
	if not id(mapID) then return nil end
	local pos = first("C_Map.GetPlayerMapPosition", mapID, "player")
	local x, y = unit01(field(pos, "x")), unit01(field(pos, "y"))
	if x and y then return x, y end
	return nil
end

-- The size of the map in yards: w, h above 0; nil when unknown (the fallback is w, h of Data/Zones.lua, 🔍 I14).
function Map.WorldSize(mapID)
	if not id(mapID) then return nil end
	local v = call("C_Map.GetMapWorldSize", mapID)
	local w, h = v and num(v[1]), v and num(v[2])
	if w and h and w > 0 and h > 0 then return w, h end
	return nil
end

-- A set of ids out of a list the client gave; nil when it is not a table.
local function idSet(list, key, max)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, max do
		local entry = field(list, i)
		if entry == nil then break end
		local v = id(key and field(entry, key) or entry)
		if v then out[v] = true end
	end
	return out
end

Map.MAX = 500

-- The areas explored at a point of the map: { [areaID] = true }; nil when the client does not answer (🔍 I12).
function Map.ExploredAreas(mapID, x, y)
	if not (id(mapID) and unit01(x) and unit01(y)) then return nil end
	local point = first("CreateVector2D", x, y)
	if type(point) ~= "table" then point = { x = x, y = y } end
	return idSet(first("C_MapExplorationInfo.GetExploredAreaIDsAtPosition", mapID, point), nil, Map.MAX)
end

-- The file ids of the explored overlays of a map: { [fileID] = true } (the fallback of I12); nil when unknown.
function Map.ExploredOverlays(mapID)
	if not id(mapID) then return nil end
	local list = first("C_MapExplorationInfo.GetExploredMapTextures", mapID)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, Map.MAX do
		local info = field(list, i)
		if info == nil then break end
		local ids = field(info, "fileDataIDs")
		for j = 1, 50 do
			local f = id(field(ids, j))
			if not f then break end
			out[f] = true
		end
	end
	return out
end

Map.TYPE_CONTINENT, Map.TYPE_ZONE = 2, 3   -- Enum.UIMapType
Map.MAX_CHILDREN = 1000

-- One map of the map tree: { mapID, name, mapType, parent }, nil when its id is not readable (🔍 Q29).
local function mapInfo(info)
	local mapID = id(field(info, "mapID"))
	if not mapID then return nil end
	return { mapID = mapID, name = str(field(info, "name")), mapType = int(field(info, "mapType")),
		parent = id(field(info, "parentMapID")) }
end

-- The map of an id: { mapID, name, mapType, parent }; nil when unknown.
function Map.Info(mapID)
	if not id(mapID) then return nil end
	return mapInfo(first("C_Map.GetMapInfo", mapID))
end

-- Every map of the type below the map (all descendants), each as Map.Info gives it; nil when the client does not
-- answer. An entry whose id is not readable is left out, and counted in the second result.
function Map.Children(mapID, mapType)
	if not id(mapID) then return nil end
	local list = first("C_Map.GetMapChildrenInfo", mapID, mapType, true)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out, skipped = {}, 0
	for i = 1, Map.MAX_CHILDREN do
		local entry = field(list, i)
		if entry == nil then break end
		local info = mapInfo(entry)
		if info then out[#out + 1] = info else skipped = skipped + 1 end
	end
	return out, skipped
end

-- The name of an area, nil when unknown.
function Map.AreaName(areaID)
	if not id(areaID) then return nil end
	return str(first("C_Map.GetAreaInfo", areaID))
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

local Taxi = {}
Compat.Taxi = Taxi
Taxi.MAX = 300

-- The uiMapID of the flight map open now (🔍 I13), nil when none.
function Taxi.MapID() return id(first("GetTaxiMapID")) end

-- The nodes of the open flight map: { [nodeID] = state } (Enum.FlightPathState: 0 current, 1 reachable,
-- 2 unreachable); nil when the client does not answer (🔍 I13).
function Taxi.Nodes(mapID)
	if not id(mapID) then return nil end
	local list = first("C_TaxiMap.GetAllTaxiNodes", mapID)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, Taxi.MAX do
		local node = field(list, i)
		if node == nil then break end
		local nodeID, state = id(field(node, "nodeID")), int(field(node, "state"))
		if nodeID and state then out[nodeID] = state end
	end
	return out
end

-- The nodes of a map the player knows, from anywhere: { [nodeID] = true }; nil when unknown (🔍 I13).
function Taxi.KnownOnMap(mapID)
	if not id(mapID) then return nil end
	local list = first("C_TaxiMap.GetTaxiNodesForMap", mapID)
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	local out = {}
	for i = 1, Taxi.MAX do
		local node = field(list, i)
		if node == nil then break end
		local nodeID = id(field(node, "nodeID"))
		if nodeID and field(node, "isUndiscovered") ~= true then out[nodeID] = true end
	end
	return out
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

local Professions = {}
Compat.Professions = Professions
Professions.MAX_RECIPES = 2000

-- The professions of the player: { { slot, skillLine, rank, max } } in the order of GetProfessions (prof1, prof2,
-- archaeology, fishing, cooking), rank without modifiers (🔍 I16). Unreadable ones are left out.
function Professions.List()
	local out = {}
	local slots = call("GetProfessions")
	if not slots then return out end
	for slot = 1, 5 do
		local index = id(slots[slot])
		local v = index and call("GetProfessionInfo", index)
		local skillLine, rank, max = v and id(v[7]), v and int(v[3]), v and int(v[4])
		if skillLine and rank and max then
			out[#out + 1] = { slot = slot, skillLine = skillLine, rank = rank, max = max }
		end
	end
	return out
end

-- The list of the recipes of the open profession window, nil when no window is open or the client does not answer.
local function recipeList()
	local list = first("C_TradeSkillUI.GetAllRecipeIDs")
	if type(list) ~= "table" or Safe.IsSecret(list) then return nil end
	return list
end

local function length(list) return #list end

-- How many recipes the open profession window lists, learned or not; nil like recipeList (🔍 I17). One call of the
-- client, whatever the number: what a change of the list is judged by before its recipes are read one by one.
function Professions.RecipeCount()
	local list = recipeList()
	local ok, n = pcall(length, list)
	return list and ok and num(n) or nil
end

-- Their ids, in the client's order; nil like recipeList (🔍 I17). The second result is false when an entry could not be
-- read and was left out.
function Professions.RecipeIDs()
	local list = recipeList()
	if not list then return nil end
	local out, whole = {}, true
	for i = 1, Professions.MAX_RECIPES do
		local ok, entry = pcall(index, list, i)
		local secret = ok and Safe.IsSecret(entry)
		if ok and not secret and entry == nil then break end
		local recipeID = ok and not secret and id(entry) or nil
		if recipeID then out[#out + 1] = recipeID else whole = false end
	end
	return out, whole
end

-- Whether the character has learned a recipe of the open window, nil when the client does not answer (🔍 I17). The skill
-- it requires comes from Data/Professions.lua until V10 names a field of the client (🔍 I18).
function Professions.Learned(recipeID)
	if not id(recipeID) then return nil end
	return bool(field(first("C_TradeSkillUI.GetRecipeInfo", recipeID), "learned"))
end

-- The name of a recipe of the open profession window, nil when unknown (the development export, 🔍 Q29).
function Professions.RecipeName(recipeID)
	if not id(recipeID) then return nil end
	return str(field(first("C_TradeSkillUI.GetRecipeInfo", recipeID), "name"))
end

-- What makes the profession window show something else than the player's own recipes.
local NOT_OWN = { "C_TradeSkillUI.IsTradeSkillLinked", "C_TradeSkillUI.IsTradeSkillGuild",
	"C_TradeSkillUI.IsTradeSkillGuildMember", "C_TradeSkillUI.IsNPCCrafting", "C_TradeSkillUI.IsDataSourceChanging" }

-- A state that answers nothing about the window. After "error" and "blocked" the second result of Safe.Call is a text,
-- not an answer.
local UNKNOWN = { error = true, blocked = true, secret = true }

-- true when the profession window can be read as the player's own: the client does not say it is not ready, nor that
-- it shows a linked or guild member's profession, an NPC's, or that its source is changing (🔍 I17). A check the
-- client does not have is passed; one that raises, is refused or answers with a secret is not.
function Professions.OwnWindow()
	local state, ready = Safe.Call("C_TradeSkillUI.IsTradeSkillReady")
	if UNKNOWN[state] or ready == false then return false end
	for _, path in ipairs(NOT_OWN) do
		local answered, yes = Safe.Call(path)
		if UNKNOWN[answered] or yes then return false end
	end
	return true
end

-- The skill line of the profession the window shows, nil when unknown (🔍 I17).
function Professions.OpenLine()
	return id(field(first("C_TradeSkillUI.GetBaseProfessionInfo"), "professionID"))
end

local Text = {}
Compat.Text = Text
local PATTERNS = {}   -- global name -> { format, pattern }

-- The grammar sequences of the client's strings, which it may resolve before it shows them: |4one:many; (plural),
-- |1a;b; (particle) and "|2 " (article) become any text, |3-6(%s) (declension) what it holds.
local function withoutGrammar(format)
	format = format:gsub("|3%-%d+(%b())", function(inside) return inside:sub(2, -2) end)
	return (format:gsub("|4[^;]*;", "\1"):gsub("|1[^;]*;[^;]*;", "\1"):gsub("|2 ", "\1"))
end

-- The Lua pattern of a format string of the client: the magic characters escaped, %s and %d (also %1$s) as captures,
-- the grammar sequences as any text.
function Text.Pattern(format)
	if type(format) ~= "string" or format == "" then return nil end
	local out = withoutGrammar(format):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
	out = out:gsub("%%%d?%%?%$?([sd])", function(kind) return kind == "d" and "(%d+)" or "(.+)" end)
	return "^" .. out:gsub("\1", ".-") .. "$"
end

-- The pattern of a global string, nil when text or the string is not readable.
local function patternOf(globalName, text)
	if type(globalName) ~= "string" or Safe.IsSecret(text) or type(text) ~= "string" then return nil end
	local format = Safe.Find(globalName)
	if Safe.IsSecret(format) or type(format) ~= "string" or format == "" then return nil end
	local cached = PATTERNS[globalName]
	if not cached or cached.format ~= format then
		cached = { format = format, pattern = Text.Pattern(format) }
		PATTERNS[globalName] = cached
	end
	return cached.pattern
end

-- true when text follows the format of the client's global string (ERR_ZONE_EXPLORED, ERR_ZONE_EXPLORED_XP,
-- ERR_NEWTAXIPATH, 🔍 I12, I13), false when not; nil when the string or the text is not readable.
function Text.Matches(globalName, text)
	local pattern = patternOf(globalName, text)
	if not pattern then return nil end
	return text:find(pattern) ~= nil
end

-- What the %s and %d of the client's global string are in text, in their order: { "The Old Mill" }; nil when text does
-- not follow the string or is not readable.
function Text.Captures(globalName, text)
	local pattern = patternOf(globalName, text)
	if not pattern or not text:find(pattern) then return nil end
	return { text:match(pattern) }
end

-- The name of a message type of UI_INFO_MESSAGE ("ERR_ZONE_EXPLORED"), the same in every language; nil when unknown.
function Text.MessageName(errorType)
	if Safe.IsSecret(errorType) or not id(errorType) then return nil end
	return str((first("GetGameMessageInfo", errorType)))
end

Compat.PvP = {}

-- The lifetime honorable kills (GetPVPLifetimeStats), nil when unknown: saved by the backfill for M5.
function Compat.PvP.LifetimeHK() return int(first("GetPVPLifetimeStats")) end

---------------------------------------------------------------------------------------------------------------------
-- Cinematics (the blocking conditions of M3.8, 🔍)
---------------------------------------------------------------------------------------------------------------------
Compat.Cinematic = {}

-- true while a cinematic plays (InCinematic or IsInCinematicScene), false when the client says none does, nil when
-- it says nothing readable.
function Compat.Cinematic.Playing()
	local film, scene = bool(first("InCinematic")), bool(first("IsInCinematicScene"))
	if film or scene then return true end
	if film == false or scene == false then return false end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- Time, timers, chat
---------------------------------------------------------------------------------------------------------------------
local Time = {}
Compat.Time = Time

-- Seconds since the epoch, UTC (GetServerTime; the Lua clock when the client does not say).
function Time.Server()
	local v = num(first("GetServerTime"))
	if v then return v end
	return time()
end

-- Monotonic seconds with sub-second precision (GetTime); nil when the client does not say.
function Time.Monotonic()
	return num(first("GetTime"))
end

-- Milliseconds of a precise clock (debugprofilestop), else GetTime x 1000, else 0: the slices of the backfill.
function Time.Precise()
	local ms = num(first("debugprofilestop"))
	if ms then return ms end
	local s = Time.Monotonic()
	return s and s * 1000 or 0
end

-- { year, month, day, hour, minute } of the realm's calendar (C_DateAndTime.GetCurrentCalendarTime 🔍), else the UTC date
-- of Time.Server. hour and minute are both nil when one of them is not readable, and with the UTC date (#101).
function Time.RealmDate()
	local t = first("C_DateAndTime.GetCurrentCalendarTime")
	local year, month, day = num(field(t, "year")), num(field(t, "month")), num(field(t, "monthDay"))
	if year and month and day then
		local hour, minute = int(field(t, "hour")), int(field(t, "minute"))
		if not (hour and minute and hour < 24 and minute < 60) then hour, minute = nil, nil end
		return { year = year, month = month, day = day, hour = hour, minute = minute }
	end
	local d = date("!*t", Time.Server())
	return { year = d.year, month = d.month, day = d.day }
end

-- "2026-11-30": the date of the time t in the computer's time zone, or in UTC when `utc` is true.
function Time.Date(t, utc)
	return date(utc and "!%Y-%m-%d" or "%Y-%m-%d", t)
end

-- "2026-11-30 21:05": date and time of t in the computer's time zone, or in UTC when `utc` is true.
function Time.DateTime(t, utc)
	return date(utc and "!%Y-%m-%d %H:%M" or "%Y-%m-%d %H:%M", t)
end

---------------------------------------------------------------------------------------------------------------------
-- Sounds (the celebrations, M3.9 🔍)
---------------------------------------------------------------------------------------------------------------------
Compat.Sound = {}

-- Plays a sound file of the addon on a channel ("Master", "SFX", "Dialog"): true and the handle when the client
-- plays it, false otherwise (never raises).
function Compat.Sound.Play(path, channel)
	local values = call("PlaySoundFile", path, channel)
	if not values or values[1] ~= true then return false end
	return true, values[2]
end

-- Stops a sound of Compat.Sound.Play, fading it out in `fadeMs` milliseconds; false when the client cannot.
function Compat.Sound.Stop(handle, fadeMs)
	if handle == nil then return false end
	return call("StopSound", handle, fadeMs) ~= nil
end

local Chat = {}
Compat.Chat = Chat

-- One line in the default chat frame; print() when the client has none. Returns true when the chat frame took it.
-- AddMessage is not protected: after "blocked" (another refused action, heard during the call) the line is already
-- there, so printing it would show it twice.
function Chat.Line(text)
	local frame = Safe.Find("DEFAULT_CHAT_FRAME")
	local add = field(frame, "AddMessage")
	local state = type(add) == "function" and Safe.Call(add, frame, text) or "missing"
	if state ~= "missing" and state ~= "error" then return true end
	print(text)
	return false
end

-- Has fn(chatFrame, event, ...) asked before a chat window shows a message of the event (the game's chat filters,
-- 🔍 V12: the newer way first, then the older one). false when the client has no such way or refuses.
function Chat.AddFilter(event, fn)
	local add = Safe.Find("ChatFrameUtil.AddMessageEventFilter") or Safe.Find("ChatFrame_AddMessageEventFilter")
	if type(add) ~= "function" then return false end
	return (Safe.Call(add, event, fn)) == "ok"
end

---------------------------------------------------------------------------------------------------------------------
-- Custom channels (M4.3, Network/Discovery.lua) 🔍 V4
---------------------------------------------------------------------------------------------------------------------
local Channel = {}
Compat.Channel = Channel

local WINDOWS, WINDOW = 10, "ChatFrame%d"   -- NUM_CHAT_WINDOWS, a FrameXML constant

-- Asks the client to join the channel until the logout. true when the client took the request: whether the player is in
-- it, Channel.Number says, a moment later.
function Channel.Join(name) return call("JoinTemporaryChannel", name) ~= nil end

-- true when the client took the request.
function Channel.Leave(name) return call("LeaveChannelByName", name) ~= nil end

-- The number of a channel the player is in, nil in no such channel. It changes when another channel is left.
function Channel.Number(name) return id((first("GetChannelName", name))) end

-- Takes the channel out of every chat window, so that nothing of it is ever shown. true when a window took the request.
function Channel.Hide(name)
	local taken = false
	for i = 1, WINDOWS do
		local frame = Safe.Find(WINDOW:format(i))
		local done = frame ~= nil and call("ChatFrame_RemoveChannel", frame, name) or call("RemoveChatWindowChannel", i, name)
		taken = taken or done ~= nil
	end
	return taken
end

---------------------------------------------------------------------------------------------------------------------
-- The guild and the friends (M4.4, Domain/ProfileStore.lua) 🔍. The names are as the client writes them:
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

---------------------------------------------------------------------------------------------------------------------
-- The tooltips and the menus of units (M4.8, Badges/) 🔍 V13: only the game's official ways to add to them
---------------------------------------------------------------------------------------------------------------------
Compat.Tooltip, Compat.Menu = {}, {}

-- Has fn(tooltip, data) called after the game has filled the tooltip of a unit. false when the client has no such way.
function Compat.Tooltip.OnUnit(fn)
	local add, kind = Safe.Find("TooltipDataProcessor.AddTooltipPostCall"), Safe.Find("Enum.TooltipDataType.Unit")
	if type(add) ~= "function" or kind == nil then return false end
	return (Safe.Call(add, kind, fn)) == "ok"
end

-- The unit token a tooltip shows; nil when there is none, or it is secret.
function Compat.Tooltip.Unit(tooltip)
	local get = field(tooltip, "GetUnit")
	if type(get) ~= "function" then return nil end
	local state, _, unit = Safe.Call(get, tooltip)
	if state ~= "ok" and state ~= "secret" then return nil end
	return str(unit)
end

-- One more line of text, in the colour the game gives it; `wrap` for a long one.
function Compat.Tooltip.AddLine(tooltip, text, wrap)
	local add = field(tooltip, "AddLine")
	if type(add) ~= "function" then return false end
	return (Safe.Call(add, tooltip, text, nil, nil, nil, wrap == true)) == "ok"
end

-- Has fn(owner, rootDescription, contextData) called each time the menu `tag` opens. false when the client has no such
-- way.
function Compat.Menu.Modify(tag, fn)
	local modify = Safe.Find("Menu.ModifyMenu")
	if type(modify) ~= "function" then return false end
	return (Safe.Call(modify, tag, fn)) == "ok"
end

-- Who a menu is about: the unit token, the name and the server of its context; each nil when absent or secret.
function Compat.Menu.Who(context)
	return str(field(context, "unit")), str(field(context, "name")), str(field(context, "server"))
end

-- A divider and one button at the end of a menu.
function Compat.Menu.AddButton(root, text, fn)
	local divider, button = field(root, "CreateDivider"), field(root, "CreateButton")
	if type(button) ~= "function" then return false end
	if type(divider) == "function" then Safe.Call(divider, root) end
	return (Safe.Call(button, root, text, fn)) == "ok"
end

---------------------------------------------------------------------------------------------------------------------
-- The error handler and plain frames (Core/Diagnostics.lua)
---------------------------------------------------------------------------------------------------------------------
Compat.Errors = {}

-- The client's current Lua error handler, or nil.
function Compat.Errors.Handler()
	local fn = first("geterrorhandler")
	if type(fn) == "function" then return fn end
	return nil
end

-- Installs fn as the Lua error handler. false when fn is not a function or the client refuses.
function Compat.Errors.SetHandler(fn)
	if type(fn) ~= "function" then return false end
	return (Safe.Call("seterrorhandler", fn)) == "ok"
end

Compat.UI = {}

-- A new unnamed frame of the kind (a template optional), or nil when the client cannot build it.
function Compat.UI.CreateFrame(kind, parent, template)
	local frame = first("CreateFrame", kind, nil, parent, template)
	if type(frame) == "table" then return frame end
	return nil
end

-- A method of a frame the client gave: its first result, nil when missing, failing, refused or secret.
local function method(frame, name)
	local fn = field(frame, name)
	if type(fn) ~= "function" then return nil end   -- a text would be taken for the path of a global function
	return (first(fn, frame))
end

-- Whether the frame of that global name ("WorldMapFrame") is shown; nil when there is no such frame or it does not
-- say.
function Compat.UI.FrameShown(name)
	if type(name) ~= "string" then return nil end
	return bool(method(Safe.Find(name), "IsShown"))
end

-- The name of the shown frame in a UI panel slot (GetUIPanel("left")), "?" when it has none; nil when the slot is
-- empty or unreadable.
function Compat.UI.Panel(slot)
	local frame = first("GetUIPanel", slot)
	if Safe.IsSecret(frame) or type(frame) ~= "table" or not method(frame, "IsShown") then return nil end
	return str(method(frame, "GetName")) or "?"
end

-- The frames of the game under a badge (M4.9, Badges/Overlay.lua) 🔍. A forbidden frame answers IsForbidden and raises
-- on everything else, so it is asked first; whatever does not plainly say "no" is left alone.
local function usable(frame)
	if type(frame) ~= "table" or Safe.IsSecret(frame) then return nil end
	if method(frame, "IsForbidden") ~= false then return nil end
	return frame
end

-- The frame of the game with that global name, and what a frame holds under a key (a portrait, a container); nil when
-- absent, secret or forbidden.
function Compat.UI.GameFrame(name) return usable(field(_G, name)) end
function Compat.UI.Part(frame, key) return usable(field(usable(frame), key)) end

-- The unit token a frame of the game is for, nil when it has none or does not say.
function Compat.UI.UnitOf(frame) return str(field(usable(frame), "unit")) end

-- The level of a frame of the game, nil when it does not say.
function Compat.UI.LevelOf(frame) return num(method(usable(frame), "GetFrameLevel")) end

-- Whether something may be made, anchored, sized or moved on a frame of the game now: always out of combat; in combat
-- only when the game says that it does not protect the frame. A client that does not say is taken as in combat.
function Compat.UI.MayTouch(frame)
	if not usable(frame) then return false end
	if bool(first("InCombatLockdown")) == false then return true end
	return method(frame, "IsProtected") == false
end

-- Anchors a frame of ours to a frame or a region of the game, alone. false when the client refuses.
function Compat.UI.Anchor(frame, point, to, toPoint, x, y)
	if not usable(to) then return false end
	frame:ClearAllPoints()
	return (Safe.Call(frame.SetPoint, frame, point, to, toPoint, x, y)) == "ok"
end

-- Has fn(...) called after each call of a global function of the game, with its arguments: nothing is replaced and
-- nothing is tainted. It cannot be undone. false when the client has no such function.
function Compat.UI.AfterGame(name, fn)
	if type(Safe.Find(name)) ~= "function" then return false end
	return (Safe.Call("hooksecurefunc", name, fn)) == "ok"
end

-- The plate of a unit, nil when there is none or the addon may not touch it (forbidden: friends inside instances 🔍 V3).
function Compat.NamePlates.For(unit) return usable((first("C_NamePlate.GetNamePlateForUnit", unit))) end

-- Where the pointer is, in screen pixels, or nil.
function Compat.UI.Cursor()
	local values = call("GetCursorPosition")
	if not values then return nil end
	local x, y = num(values[1]), num(values[2])
	if x and y then return x, y end
	return nil
end

-- Adds an entry to the AddOn Compartment of the minimap (AddonCompartmentFrame:RegisterAddon). Registered at run time
-- and not with the TOC fields, so that a switched-off interface adds nothing and creates no global (ADR 0017). false
-- when the client has no compartment or refuses.
function Compat.UI.AddToCompartment(info)
	local frame = Safe.Find("AddonCompartmentFrame")
	local add = field(frame, "RegisterAddon")
	if type(add) ~= "function" then return false end
	local state = Safe.Call(add, frame, info)
	return state == "ok" or state == "secret"
end

-- Adds a canvas page to the game's Settings window (Settings.RegisterCanvasLayoutCategory and
-- RegisterAddOnCategory, as Azeroth Accord's UI/SettingsModel.lua does). false when the client has no such window or
-- refuses.
function Compat.UI.RegisterSettingsPanel(frame, name)
	local register = Safe.Find("Settings.RegisterCanvasLayoutCategory")
	local add = Safe.Find("Settings.RegisterAddOnCategory")
	if type(register) ~= "function" or type(add) ~= "function" then return false end
	-- one guarded call for the two: the category goes from one to the other as the client gives it
	return (Safe.Call(function() add(register(frame, name)) end)) == "ok"
end

-- true while the client is in combat lockdown (InCombatLockdown), when an addon may not change the keyboard
-- propagation of a frame; false otherwise (an unreadable answer counts as false).
function Compat.UI.InLockdown()
	return bool(first("InCombatLockdown")) == true
end

-- The frame new windows attach to, or nil.
function Compat.UI.Parent()
	local frame = Safe.Find("UIParent")
	if type(frame) == "table" then return frame end
	return nil
end
