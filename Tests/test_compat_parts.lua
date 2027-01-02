-- What ns.Compat is from outside, written down before the file was cut in parts (step S.4, docs/roadmap/S-code-structure.md):
-- every function with its group, every other value, and every line of Compat.API in its order. The parts of
-- Core/Compat/ must give the same. A new call to the game adds its lines here too, on purpose.

-- The functions of each group, in alphabetical order.
local FUNCTIONS = {
	Auras = "HelpfulOnPlayer Watch",
	Channel = "Hide Join Leave Number",
	Chat = "AddFilter Line Mute",
	Cinematic = "Playing",
	Client = "Build Interface Locale RealmType",
	Creature = "Class Race",
	Encoding = "Pack Unpack",
	Errors = "Handler SetHandler",
	Friends = "Name Size",
	Group = "Channel InGroup InRaid MemberLevels Units",
	Guild = "Ask Member Size",
	Instance = "AskSaved Details DungeonInfo DungeonLevels EncounterInProgress Info LockoutDone LockoutId Name",
	Journal = "Encounters Instances SelectTier Tiers",
	Map = "AreaName Best Children ExploredAreas ExploredOverlays Info Position WorldSize",
	Menu = "AddButton Modify Who",
	NamePlates = "For Units",
	Player = "AskPlayed Class ClassID Faction GUID Identified IsTrial Level MaxLevel Name Race RaceID Realm RealmKey ShownName Surname",
	Professions = "Learned List OpenLine OwnWindow RecipeCount RecipeIDs RecipeName",
	PvP = "LifetimeHK",
	Quests = "AllCompleted Count HasTitle InLog IsCompleted IsOnQuest Progress RequestLoad Title Traits",
	Reputation = "Name Reactions Standings",
	Sound = "Play Stop",
	Taxi = "KnownOnMap MapID Nodes",
	Text = "Captures Matches MessageName Pattern",
	Time = "Date DateTime Monotonic Precise RealmDate Server",
	Tooltip = "AddLine OnUnit Unit",
	UI = "AddToCompartment AfterGame Anchor CreateFrame Cursor FrameShown GameFrame InLockdown LevelOf MayTouch Panel Parent Part RegisterSettingsPanel UnitOf",
	Unit = "AffectingCombat BossLevel InMyGroup IsAFK IsDeadOrGhost IsPlayer IsUnit Level Name NameParts OnTaxi Speed",
}

-- The other values of the groups.
local VALUES = {
	["Auras.MAX"] = 100,
	["Instance.MAX_SAVED"] = 100,
	["Journal.MAX"] = 200,
	["Map.MAX"] = 500,
	["Map.MAX_CHILDREN"] = 1000,
	["Map.TYPE_CONTINENT"] = 2,
	["Map.TYPE_ZONE"] = 3,
	["Player.NO_REALM"] = "Forever",
	["Professions.MAX_RECIPES"] = 2000,
	["Quests.MAX_COMPLETED"] = 50000,
	["Quests.MIN_ROWS"] = 200,
	["Reputation.MAX"] = 300,
	["Taxi.MAX"] = 300,
}

-- The lines of Compat.API: id, path, note, and true for a path the dump lacks.
local API = {
	{ "Player.Name", "UnitName" },
	{ "Player.Name", "UNKNOWNOBJECT", "a FrameXML global string: a name not loaded yet", true },
	{ "Player.Realm", "GetNormalizedRealmName", "gives \"\" on Forever (seen in game, 2026-11-29)" },
	{ "Player.ShownName", "UnitName", "with Player.Surname" },
	{ "Player.Surname", "UnitFullName", "2nd result: the surname on Forever (Accord, 2026-11-27)" },
	{ "Player.Realm", "GetRealmName" },
	{ "Player.GUID", "UnitGUID" },
	{ "Player.Level", "UnitLevel" },
	{ "Player.MaxLevel", "GetMaxPlayerLevel" },
	{ "Player.AskPlayed", "RequestTimePlayed", "the answer is TIME_PLAYED_MSG 🔍" },
	{ "Player.ClassID", "UnitClass" },
	{ "Player.Faction", "UnitFactionGroup" },
	{ "Player.Class", "UnitClass", "the profile (M3.5)" },
	{ "Player.Race", "UnitRace", "the profile (M3.5)" },
	{ "Player.RaceID", "UnitRace", "the profile of the network (M4.5)" },
	{ "Client.Guild", "GetGuildInfo", "azeroth-lib's Client, the profile (M3.5)" },
	{ "Creature.Class", "C_CreatureInfo.GetClassInfo", "the page of another player (M4.11) 🔍" },
	{ "Creature.Race", "C_CreatureInfo.GetRaceInfo", "the page of another player (M4.11) 🔍" },
	{ "Player.IsTrial", "IsTrialAccount" },
	{ "Player.IsTrial", "IsVeteranTrialAccount" },
	{ "Client.Locale", "GetLocale" },
	{ "Client.Build", "GetBuildInfo" },
	{ "Client.RealmType", "C_GameRules.IsHardcoreActive", "no API is known for PvP and RP realms 🔍 V17" },
	{ "Group.InGroup", "IsInGroup" },
	{ "Group.InRaid", "IsInRaid" },
	{ "Group.Units", "GetNumGroupMembers" },
	{ "Unit.IsPlayer", "UnitIsPlayer" },
	{ "Unit.Name", "UnitName", "the helper of the boost indicator (M3.4), shown to the player only" },
	{ "Unit.NameParts", "UnitName", "the key of another player for a badge (M4.8) 🔍 V13" },
	{ "Unit.NameParts", "UnitFullName", "where UnitName gives no second part 🔍 V13" },
	{ "Unit.IsUnit", "UnitIsUnit", "🔍 V21" },
	{ "Unit.InMyGroup", "UnitInParty" },
	{ "Unit.InMyGroup", "UnitInRaid" },
	{ "Unit.AffectingCombat", "UnitAffectingCombat" },
	{ "NamePlates.Units", "C_NamePlate.GetNamePlates", "the token is the FrameXML field namePlateUnitToken 🔍 V3" },
	{ "Auras.HelpfulOnPlayer", "C_UnitAuras.GetAuraDataByIndex", "🔍 V20" },
	{ "Auras.Watch", "CreateFrame", "a frame for UNIT_AURA of the player only" },
	{ "Instance.Info", "IsInInstance" },
	{ "Quests.Progress", "C_QuestLog.GetNumQuestLogEntries", "🔍 V6" },
	{ "Quests.Progress", "C_QuestLog.GetInfo", "🔍 V6" },
	{ "Quests.Progress", "C_QuestLog.GetQuestObjectives", "🔍 V6" },
	{ "Quests.Progress", "C_QuestLog.GetMaxNumQuestsCanAccept", "the limit of the rows 🔍 V6" },
	{ "Quests.IsOnQuest", "C_QuestLog.IsOnQuest", "🔍 V6" },
	{ "Reputation.Standings", "C_Reputation.GetNumFactions", "collapsed headers hide rows 🔍" },
	{ "Reputation.Standings", "C_Reputation.GetFactionDataByIndex", "collapsed headers hide rows 🔍" },
	{ "Reputation.Reactions", "C_Reputation.GetNumFactions", "🔍 I10" },
	{ "Reputation.Reactions", "C_Reputation.GetFactionDataByIndex", "reaction 1..8 🔍 I10" },
	{ "Time.Server", "GetServerTime" },
	{ "Time.Monotonic", "GetTime" },
	{ "Time.RealmDate", "C_DateAndTime.GetCurrentCalendarTime", "the realm's calendar and time of day 🔍 Q23" },
	{ "Timer.After", "C_Timer.NewTimer" },
	{ "Timer.NewTicker", "C_Timer.NewTicker" },
	{ "Chat.Line", "DEFAULT_CHAT_FRAME", "a FrameXML global", true },
	{ "Errors.Handler", "geterrorhandler" },
	{ "Errors.SetHandler", "seterrorhandler" },
	{ "UI.CreateFrame", "CreateFrame" },
	{ "UI.Parent", "UIParent", "a FrameXML global", true },
	{ "UI.Cursor", "GetCursorPosition", "the drag of the window (M3.4)" },
	{ "UI.AddToCompartment", "AddonCompartmentFrame", "a FrameXML frame 🔍", true },
	{ "UI.RegisterSettingsPanel", "Settings.RegisterCanvasLayoutCategory", "a FrameXML table 🔍 M3.7", true },
	{ "UI.RegisterSettingsPanel", "Settings.RegisterAddOnCategory", "a FrameXML table 🔍 M3.7", true },
	{ "Restrictions.combat", "InCombatLockdown" },
	{ "UI.InLockdown", "InCombatLockdown", "the skip key frame of the celebrations (M3.9)" },
	{ "Sound.Play", "PlaySoundFile", "the jingles of the celebrations (M3.9) 🔍" },
	{ "Sound.Stop", "StopSound", "a skipped or suspended celebration (M3.9) 🔍" },
	{ "Restrictions.encounter", "C_InstanceEncounter.IsEncounterInProgress" },
	{ "Restrictions.chatLockdown", "C_ChatInfo.InChatMessagingLockdown", "🔍 V5" },
	{ "Instance.Details", "GetInstanceInfo", "🔍 I3" },
	{ "Instance.EncounterInProgress", "C_InstanceEncounter.IsEncounterInProgress", "🔍 I1" },
	{ "Instance.LockoutDone", "C_RaidLocks.IsEncounterComplete", "🔍 I4" },
	{ "Instance.LockoutId", "GetNumSavedInstances", "🔍 Q30" },
	{ "Instance.LockoutId", "GetSavedInstanceInfo", "🔍 Q30" },
	{ "Instance.AskSaved", "RequestRaidInfo", "answered by UPDATE_INSTANCE_INFO 🔍 Q30" },
	{ "Instance.DungeonLevels", "GetLFGDungeonInfo", "🔍 I5" },
	{ "Unit.IsAFK", "UnitIsAFK", "🔍 I2" },
	{ "Unit.IsDeadOrGhost", "UnitIsDeadOrGhost" },
	{ "Unit.OnTaxi", "UnitOnTaxi", "🔍 I15" },
	{ "Unit.BossLevel", "UnitLevel", "boss1..boss5 🔍 I5" },
	{ "Quests.Count", "C_QuestLog.GetNumQuestLogEntries", "🔍 V6" },
	{ "Quests.InLog", "C_QuestLog.GetNumQuestLogEntries", "🔍 V6" },
	{ "Quests.InLog", "C_QuestLog.GetInfo", "🔍 V6" },
	{ "Quests.InLog", "C_QuestLog.GetMaxNumQuestsCanAccept", "the limit of the rows 🔍 V6" },
	{ "Quests.Traits", "C_QuestLog.GetQuestDifficultyLevel", "🔍 I8" },
	{ "Quests.Traits", "C_QuestLog.GetQuestTagInfo", "🔍 I7" },
	{ "Quests.Traits", "C_QuestLog.IsRepeatableQuest", "🔍 I7" },
	{ "Quests.Traits", "C_QuestLog.GetLogIndexForQuestID", "🔍 I7" },
	{ "Quests.IsCompleted", "C_QuestLog.IsQuestFlaggedCompleted", "🔍 I6" },
	{ "Quests.AllCompleted", "C_QuestLog.GetAllCompletedQuestIDs", "🔍 I9" },
	{ "Quests.RequestLoad", "C_QuestLog.RequestLoadQuestByID", "🔍 I8" },
	{ "Map.Best", "C_Map.GetBestMapForUnit", "🔍 I14" },
	{ "Map.Position", "C_Map.GetPlayerMapPosition", "🔍 I14" },
	{ "Map.WorldSize", "C_Map.GetMapWorldSize", "🔍 I14" },
	{ "Map.ExploredAreas", "C_MapExplorationInfo.GetExploredAreaIDsAtPosition", "🔍 I12" },
	{ "Map.ExploredAreas", "CreateVector2D", "a plain { x, y } without it" },
	{ "Map.ExploredOverlays", "C_MapExplorationInfo.GetExploredMapTextures", "🔍 I12" },
	{ "Taxi.MapID", "GetTaxiMapID", "🔍 I13" },
	{ "Taxi.Nodes", "C_TaxiMap.GetAllTaxiNodes", "🔍 I13" },
	{ "Taxi.KnownOnMap", "C_TaxiMap.GetTaxiNodesForMap", "🔍 I13" },
	{ "Professions.List", "GetProfessions", "🔍 I16" },
	{ "Professions.List", "GetProfessionInfo", "🔍 I16" },
	{ "Professions.RecipeCount", "C_TradeSkillUI.GetAllRecipeIDs", "with the window open 🔍 I17" },
	{ "Professions.RecipeIDs", "C_TradeSkillUI.GetAllRecipeIDs", "with the window open 🔍 I17" },
	{ "Professions.Learned", "C_TradeSkillUI.GetRecipeInfo", "with the window open 🔍 I17" },
	{ "Professions.OwnWindow", "C_TradeSkillUI.IsTradeSkillReady", "🔍 I17" },
	{ "Professions.OwnWindow", "C_TradeSkillUI.IsTradeSkillLinked", "🔍 I17" },
	{ "Professions.OwnWindow", "C_TradeSkillUI.IsTradeSkillGuild", "🔍 I17" },
	{ "Professions.OwnWindow", "C_TradeSkillUI.IsTradeSkillGuildMember", "🔍 I17" },
	{ "Professions.OwnWindow", "C_TradeSkillUI.IsNPCCrafting", "🔍 I17" },
	{ "Professions.OwnWindow", "C_TradeSkillUI.IsDataSourceChanging", "🔍 I17" },
	{ "Professions.OpenLine", "C_TradeSkillUI.GetBaseProfessionInfo", "with the window open 🔍 I17" },
	{ "Text.Matches", "ERR_ZONE_EXPLORED", "a FrameXML global string 🔍 I12", true },
	{ "Text.Matches", "ERR_ZONE_EXPLORED_XP", "a FrameXML global string 🔍 I12", true },
	{ "Text.Matches", "ERR_NEWTAXIPATH", "a FrameXML global string 🔍 I13", true },
	{ "Text.MessageName", "GetGameMessageInfo", "the name of a message type 🔍 I12, I13" },
	{ "Time.Precise", "debugprofilestop" },
	{ "PvP.LifetimeHK", "GetPVPLifetimeStats" },
	{ "Instance.DungeonInfo", "GetLFGDungeonInfo", "the 13th value is the size, the 23rd the instance id 🔍 Q29" },
	{ "Journal.Tiers", "EJ_GetNumTiers", "🔍 Q29" },
	{ "Journal.SelectTier", "EJ_SelectTier", "🔍 Q29" },
	{ "Journal.Instances", "EJ_GetInstanceByIndex", "the 11th value is the instance id 🔍 Q29" },
	{ "Journal.Encounters", "EJ_GetEncounterInfoByIndex", "the 7th value is the encounter id 🔍 Q29" },
	{ "Map.Info", "C_Map.GetMapInfo", "🔍 Q29" },
	{ "Map.Children", "C_Map.GetMapChildrenInfo", "🔍 Q29" },
	{ "Map.AreaName", "C_Map.GetAreaInfo", "🔍 Q29" },
	{ "Professions.RecipeName", "C_TradeSkillUI.GetRecipeInfo", "with the window open 🔍 Q29" },
	{ "Quests.Title", "C_QuestLog.GetTitleForQuestID", "nil until the client has the quest 🔍" },
	{ "Quests.HasTitle", "C_QuestLog.GetTitleForQuestID", "false also until the client has the quest 🔍" },
	{ "Reputation.Name", "C_Reputation.GetFactionDataByID", "🔍" },
	{ "Instance.Name", "GetRealZoneText", "with an instance id 🔍" },
	{ "Unit.Speed", "GetUnitSpeed", "0 while a ship or zeppelin carries the character 🔍" },
	{ "Cinematic.Playing", "InCinematic", "🔍" },
	{ "Cinematic.Playing", "IsInCinematicScene", "🔍" },
	{ "UI.Panel", "GetUIPanel", "the slots left, center, right, doublewide, fullscreen 🔍" },
	{ "UI.FrameShown", "WorldMapFrame", "a FrameXML frame 🔍", true },
	{ "UI.FrameShown", "CinematicFrame", "a FrameXML frame 🔍", true },
	{ "UI.FrameShown", "MovieFrame", "a FrameXML frame 🔍", true },
	{ "Group.Channel", "IsInGroup", "with 2, the group of the group finder 🔍" },
	{ "Group.Channel", "IsInRaid" },
	{ "Channel.Join", "JoinTemporaryChannel", "🔍 V4" },
	{ "Channel.Leave", "LeaveChannelByName", "🔍 V4" },
	{ "Channel.Number", "GetChannelName", "🔍 V4" },
	{ "Channel.Hide", "ChatFrame_RemoveChannel", "🔍 V4" },
	{ "Channel.Hide", "RemoveChatWindowChannel", "where the first is not there 🔍 V4" },
	{ "Guild.Size", "IsInGuild" },
	{ "Guild.Size", "GetNumGuildMembers", "0 until the client has the list 🔍" },
	{ "Guild.Member", "GetGuildRosterInfo", "who is offline too, and with the surname? 🔍" },
	{ "Guild.Ask", "C_GuildInfo.GuildRoster", "🔍" },
	{ "Friends.Size", "C_FriendList.GetNumFriends", "🔍" },
	{ "Friends.Name", "C_FriendList.GetFriendInfoByIndex", "with the surname? 🔍" },
	{ "Channel.Hide", "ChatFrame1", "a FrameXML frame, and ChatFrame2 to ChatFrame10", true },
	{ "Chat.Mute", "ChatFrame1", "the same frames, which listen to TIME_PLAYED_MSG 🔍", true },
	{ "Tooltip.OnUnit", "TooltipDataProcessor.AddTooltipPostCall", "FrameXML 🔍 V13", true },
	{ "Tooltip.OnUnit", "Enum.TooltipDataType.Unit", "FrameXML 🔍 V13", true },
	{ "Menu.Modify", "Menu.ModifyMenu", "FrameXML 🔍 V13", true },
	{ "NamePlates.For", "C_NamePlate.GetNamePlateForUnit", "nothing for a forbidden plate 🔍 V3" },
	{ "UI.MayTouch", "InCombatLockdown" },
	{ "UI.AfterGame", "hooksecurefunc" },
	{ "UI.AfterGame", "CompactUnitFrame_SetUnit", "the unit of a group frame changes 🔍" },
	{ "UI.GameFrame", "TargetFrame", "a FrameXML frame, with its portrait 🔍", true },
	{ "UI.GameFrame", "FocusFrame", "a FrameXML frame, with its portrait 🔍", true },
	{ "UI.GameFrame", "CompactPartyFrameMember1", "FrameXML frames, 1 to 5 🔍", true },
	{ "UI.GameFrame", "CompactRaidFrame1", "FrameXML frames, as many as the raid asked for 🔍", true },
	{ "UI.GameFrame", "CompactRaidGroup1Member1", "FrameXML frames, 8 groups of 5 🔍", true },
	{ "UI.GameFrame", "PartyFrame", "FrameXML, with MemberFrame1..4 and their portraits 🔍", true },
	{ "UI.GameFrame", "PartyMemberFrame1", "FrameXML frames, 1 to 4, where there is no PartyFrame 🔍", true },
	{ "Chat.AddFilter", "ChatFrameUtil.AddMessageEventFilter", "FrameXML 🔍 V12", true },
	{ "Chat.AddFilter", "ChatFrame_AddMessageEventFilter", "the older way, in the dump 🔍 V12" },
	{ "Encoding.Pack", "C_EncodingUtil.CompressString", "Deflate, when no method is given 🔍" },
	{ "Encoding.Pack", "C_EncodingUtil.EncodeBase64", "the standard alphabet 🔍" },
	{ "Encoding.Unpack", "C_EncodingUtil.DecodeBase64", "raises on a broken text? 🔍" },
	{ "Encoding.Unpack", "C_EncodingUtil.DecompressString", "raises on a broken text? 🔍" },
}

describe("the shape of Compat (S.4)", function()
	it("has the same functions in the same groups", function()
		local found = {}
		for group, members in pairs(NS.Compat) do
			if group ~= "API" then
				eq(type(members), "table", group .. " is a group")
				local names = {}
				for name, value in pairs(members) do
					if type(value) == "function" then names[#names + 1] = name end
				end
				table.sort(names)
				found[group] = table.concat(names, " ")
			end
		end
		deepEq(found, FUNCTIONS)
	end)

	it("has the same other values", function()
		local found = {}
		for group, members in pairs(NS.Compat) do
			if group ~= "API" then
				for name, value in pairs(members) do
					if type(value) ~= "function" then found[group .. "." .. name] = value end
				end
			end
		end
		deepEq(found, VALUES)
	end)

	it("has the same lines of Compat.API in the same order", function()
		local found = {}
		for i, entry in ipairs(NS.Compat.API) do
			for key in pairs(entry) do
				truthy(key == "id" or key == "path" or key == "note" or key == "absent", "a key " .. tostring(key))
			end
			found[i] = table.concat({ entry.id, entry.path, entry.note or "-", tostring(entry.absent == true) }, " | ")
		end
		local want = {}
		for i, row in ipairs(API) do
			want[i] = table.concat({ row[1], row[2], row[3] or "-", tostring(row[4] == true) }, " | ")
		end
		eq(#found, #want, "the number of lines")
		for i = 1, math.max(#found, #want) do eq(found[i], want[i], "line " .. i) end
	end)
end)

-- The files of Core/Compat/ (S.4): Common and Close around the parts.
local PARTS = { "Player", "Units", "Instances", "Quests", "Maps", "Professions", "Time", "Sound", "Chat", "Frames", "Encoding" }

-- What one part asks of another, each time when called and never as the files load.
local ACROSS = { Units = { "Player.Realm", "UI.CreateFrame" } }

local function path(name) return "AzerothPrestige/Core/Compat/" .. name .. ".lua" end

-- Runs a file of the addon in a namespace of the test's own.
local function run(ns, name)
	local chunk = assert(loadstring(Mock.ReadSource(path(name)), "@" .. path(name)))
	chunk("AzerothPrestige", ns)
end

describe("the parts of Compat (S.4)", function()
	it("are all listed here, between Common and Close", function()
		local want, found = { "Common", "Close" }, {}
		for _, name in ipairs(PARTS) do want[#want + 1] = name end
		for _, file in ipairs(Mock.loadedFiles) do
			local name = file:match("^AzerothPrestige/Core/Compat/(%a+)%.lua$")
			if name then found[#found + 1] = name end
		end
		eq(found[1], "Common", "the common part loads first")
		eq(found[#found], "Close", "and Close last")
		table.sort(want)
		table.sort(found)
		deepEq(found, want)
	end)

	it("each load with the common one alone", function()
		for _, name in ipairs(PARTS) do
			local ns = {}
			run(ns, "Common")
			run(ns, name)
			run(ns, "Close")
			isNil(ns.Compat.tools, name)
		end
	end)

	it("leave no tool on ns.Compat", function()
		isNil(NS.Compat.tools)
	end)

	it("name no group of another part but those written here", function()
		-- the part of each group, by what it adds to Compat as it loads
		local owner = {}
		for _, name in ipairs(PARTS) do
			local ns = {}
			run(ns, "Common")
			run(ns, name)
			for group in pairs(ns.Compat) do
				if group ~= "API" and group ~= "tools" then owner[group] = name end
			end
		end
		for _, name in ipairs(PARTS) do
			local code = Mock.ReadSource(path(name)):gsub("%-%-[^\n]*", ""):gsub("\"[^\"\n]*\"", "\"\"")
			local seen, across = {}, {}
			for group, member in code:gmatch("Compat%.(%u%a*)%.([%a_]+)") do
				local id = group .. "." .. member
				if owner[group] and owner[group] ~= name and not seen[id] then
					seen[id] = true
					across[#across + 1] = id
				end
			end
			table.sort(across)
			deepEq(across, ACROSS[name] or {}, name)
		end
	end)

	it("ask the library about the player in one part only", function()
		for _, name in ipairs(PARTS) do
			local code = Mock.ReadSource(path(name))
			eq(code:find("AzerothLib-Client-1.0", 1, true) ~= nil, name == "Player", name)
		end
	end)
end)
