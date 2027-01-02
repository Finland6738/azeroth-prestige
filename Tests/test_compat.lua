-- Core/Compat/ (M1.4, SPEC-01 §9.7.5): the only door to the game API. Every accessor answers from the client, and a
-- missing, failing or secret-returning API gives nil (or false, or an empty list), never a Lua error and never a secret.

-- Every accessor with arguments that make it read the client: { name, function }.
local function accessors()
	local C = NS.Compat
	local ours = { ClearAllPoints = function() end, SetPoint = function() end }
	return {
		{ "Player.Name", C.Player.Name }, { "Player.Realm", C.Player.Realm },
		{ "Player.GUID", C.Player.GUID }, { "Player.Level", C.Player.Level }, { "Player.MaxLevel", C.Player.MaxLevel },
		{ "Player.ClassID", C.Player.ClassID }, { "Player.Faction", C.Player.Faction },
		{ "Player.IsTrial", C.Player.IsTrial }, { "Player.AskPlayed", C.Player.AskPlayed },
		{ "Client.Locale", C.Client.Locale }, { "Client.Build", C.Client.Build },
		{ "Client.Interface", C.Client.Interface }, { "Client.RealmType", C.Client.RealmType },
		{ "Group.InGroup", C.Group.InGroup }, { "Group.InRaid", C.Group.InRaid }, { "Group.Units", C.Group.Units },
		{ "Group.MemberLevels", C.Group.MemberLevels },
		{ "Unit.Level", function() return C.Unit.Level("party1") end },
		{ "Unit.IsPlayer", function() return C.Unit.IsPlayer("party1") end },
		{ "Unit.IsUnit", function() return C.Unit.IsUnit("nameplate1target", "player") end },
		{ "Unit.InMyGroup", function() return C.Unit.InMyGroup("party1") end },
		{ "Unit.AffectingCombat", function() return C.Unit.AffectingCombat("party1") end },
		{ "NamePlates.Units", C.NamePlates.Units }, { "Auras.HelpfulOnPlayer", C.Auras.HelpfulOnPlayer },
		{ "Auras.Watch", function() return C.Auras.Watch(function() end) ~= nil end },
		{ "Instance.Info", C.Instance.Info },
		{ "Quests.Progress", C.Quests.Progress }, { "Reputation.Standings", C.Reputation.Standings },
		{ "Time.Server", C.Time.Server }, { "Time.Monotonic", C.Time.Monotonic }, { "Time.RealmDate", C.Time.RealmDate },
		{ "Chat.Line", function() return C.Chat.Line("a line") end },
		{ "Chat.AddFilter", function() return C.Chat.AddFilter("CHAT_MSG_SAY", function() end) end },
		{ "Chat.Mute", function() return C.Chat.Mute("TIME_PLAYED_MSG") ~= nil end },
		{ "Errors.Handler", C.Errors.Handler },
		{ "Errors.SetHandler", function() return C.Errors.SetHandler(function() end) end },
		{ "UI.CreateFrame", function() return C.UI.CreateFrame("Frame") ~= nil end },
		{ "UI.Parent", function() return C.UI.Parent() ~= nil end },
		-- M2.2 (SPEC-01 §9.12.3)
		{ "Instance.Details", C.Instance.Details }, { "Instance.EncounterInProgress", C.Instance.EncounterInProgress },
		{ "Instance.LockoutDone", function() return C.Instance.LockoutDone(9002, 90021, 9) end },
		{ "Instance.LockoutId", function() return C.Instance.LockoutId(9002) end },
		{ "Instance.DungeonLevels", function() return C.Instance.DungeonLevels(55) end },
		{ "Unit.IsAFK", function() return C.Unit.IsAFK("player") end },
		{ "Unit.IsDeadOrGhost", function() return C.Unit.IsDeadOrGhost("player") end },
		{ "Unit.OnTaxi", function() return C.Unit.OnTaxi("player") end },
		{ "Unit.BossLevel", function() return C.Unit.BossLevel(1) end },
		{ "Quests.InLog", C.Quests.InLog }, { "Reputation.Reactions", C.Reputation.Reactions },
		{ "Instance.AskSaved", C.Instance.AskSaved }, { "Quests.Count", C.Quests.Count },
		{ "Quests.Traits", function() return C.Quests.Traits(812) end },
		{ "Quests.IsCompleted", function() return C.Quests.IsCompleted(812) end },
		{ "Quests.IsOnQuest", function() return C.Quests.IsOnQuest(812) end },
		{ "Quests.AllCompleted", C.Quests.AllCompleted },
		{ "Quests.RequestLoad", function() return C.Quests.RequestLoad(812) end },
		{ "Map.Best", C.Map.Best }, { "Map.Position", function() return C.Map.Position(9411) end },
		{ "Map.WorldSize", function() return C.Map.WorldSize(9411) end },
		{ "Map.ExploredAreas", function() return C.Map.ExploredAreas(9411, 0.5, 0.5) end },
		{ "Map.ExploredOverlays", function() return C.Map.ExploredOverlays(9411) end },
		{ "Taxi.MapID", C.Taxi.MapID }, { "Taxi.Nodes", function() return C.Taxi.Nodes(9414) end },
		{ "Taxi.KnownOnMap", function() return C.Taxi.KnownOnMap(9414) end },
		{ "Professions.List", C.Professions.List }, { "Professions.RecipeCount", C.Professions.RecipeCount },
		{ "Professions.RecipeIDs", C.Professions.RecipeIDs },
		{ "Professions.Learned", function() return C.Professions.Learned(92329) end },
		{ "Professions.OwnWindow", C.Professions.OwnWindow }, { "Professions.OpenLine", C.Professions.OpenLine },
		{ "Text.Matches", function() return C.Text.Matches("ERR_ZONE_EXPLORED", "Discovered: Somewhere") end },
		{ "Text.Captures", function() return C.Text.Captures("ERR_ZONE_EXPLORED", "Discovered: Somewhere") end },
		{ "Text.MessageName", function() return C.Text.MessageName(901) end },
		{ "Time.Precise", C.Time.Precise }, { "PvP.LifetimeHK", C.PvP.LifetimeHK },
		-- M3.8
		{ "Unit.Speed", function() return C.Unit.Speed("player") end }, { "Cinematic.Playing", C.Cinematic.Playing },
		{ "UI.Panel", function() return C.UI.Panel("left") end },
		{ "UI.FrameShown", function() return C.UI.FrameShown("WorldMapFrame") end },
		-- M4.9 (`ours` is a frame of the addon)
		{ "NamePlates.For", function() return C.NamePlates.For("nameplate1") end },
		{ "UI.GameFrame", function() return C.UI.GameFrame("TargetFrame") end },
		{ "UI.Part", function() return C.UI.Part(TargetFrame, "portrait") end },
		{ "UI.UnitOf", function() return C.UI.UnitOf(TargetFrame) end },
		{ "UI.LevelOf", function() return C.UI.LevelOf(TargetFrame) end },
		{ "UI.MayTouch", function() return C.UI.MayTouch(TargetFrame) end },
		{ "UI.Anchor", function() return C.UI.Anchor(ours, "TOP", TargetFrame, "TOP", 0, 0) end },
		{ "UI.AfterGame", function() return C.UI.AfterGame("CompactUnitFrame_SetUnit", function() end) end },
		-- the rest of the functions, for the table of cases below
		{ "Player.Surname", C.Player.Surname }, { "Player.RealmKey", C.Player.RealmKey },
		{ "Player.ShownName", C.Player.ShownName }, { "Player.Identified", C.Player.Identified },
		{ "Player.Class", C.Player.Class }, { "Player.Race", C.Player.Race }, { "Player.RaceID", C.Player.RaceID },
		{ "Unit.Name", function() return C.Unit.Name("party1") end },
		-- M4.8
		{ "Unit.NameParts", function() return C.Unit.NameParts("player") end },
		{ "Tooltip.OnUnit", function() return C.Tooltip.OnUnit(function() end) end },
		{ "Tooltip.Unit", function() return C.Tooltip.Unit(GameTooltip) end },
		{ "Tooltip.AddLine", function() return C.Tooltip.AddLine(GameTooltip, "a line") end },
		{ "Menu.Modify", function() return C.Menu.Modify("MENU_UNIT_SELF", function() end) end },
		{ "Menu.Who", function() return C.Menu.Who({ unit = "party1", name = "Ally", server = "Far" }) end },
		{ "Menu.AddButton", function() return C.Menu.AddButton(MenuRoot, "a button", function() end) end },
		{ "Instance.DungeonInfo", function() return C.Instance.DungeonInfo(55) end },
		{ "Instance.Name", function() return C.Instance.Name(9002) end },
		{ "Quests.Title", function() return C.Quests.Title(812) end },
		{ "Quests.HasTitle", function() return C.Quests.HasTitle(812) end },
		{ "Reputation.Name", function() return C.Reputation.Name(69) end },
		{ "Map.Info", function() return C.Map.Info(9411) end },
		{ "Map.Children", function() return C.Map.Children(9410, 3) end },
		{ "Map.AreaName", function() return C.Map.AreaName(90362) end },
		{ "Journal.Tiers", C.Journal.Tiers }, { "Journal.SelectTier", function() return C.Journal.SelectTier(1) end },
		{ "Journal.Instances", function() return C.Journal.Instances(false) end },
		{ "Journal.Encounters", function() return C.Journal.Encounters(1) end },
		{ "Professions.RecipeName", function() return C.Professions.RecipeName(92329) end },
		{ "Sound.Play", function() return C.Sound.Play("x.ogg", "SFX") end },
		{ "Sound.Stop", function() return C.Sound.Stop(1, 100) end },
		{ "UI.Cursor", C.UI.Cursor }, { "UI.InLockdown", C.UI.InLockdown },
		{ "UI.AddToCompartment", function() return C.UI.AddToCompartment({ text = "x" }) end },
		{ "UI.RegisterSettingsPanel", function() return C.UI.RegisterSettingsPanel({}, "x") end },
		{ "Encoding.Pack", function() return C.Encoding.Pack("aaaa") end },
		{ "Encoding.Unpack", function() return C.Encoding.Unpack("S0xMTAQA") end },
		-- M4.3
		{ "Group.Channel", C.Group.Channel },
		{ "Channel.Join", function() return C.Channel.Join("Hidden") end },
		{ "Channel.Number", function() return C.Channel.Number("Known") end },
		{ "Channel.Hide", function() return C.Channel.Hide("Known") end },
		{ "Channel.Leave", function() return C.Channel.Leave("Hidden") end },
		-- M4.4
		{ "Guild.Size", C.Guild.Size }, { "Guild.Ask", C.Guild.Ask },
		{ "Guild.Member", function() return C.Guild.Member(1) end },
		{ "Friends.Size", C.Friends.Size }, { "Friends.Name", function() return C.Friends.Name(1) end },
		-- M4.11
		{ "Creature.Class", function() return C.Creature.Class(1) end },
		{ "Creature.Race", function() return C.Creature.Race(2) end },
	}
end

-- Fails when a secret value is anywhere in the answers (tables included, one level deep and more).
local function noSecret(where, ...)
	local function check(v, path, depth)
		if issecretvalue(v) then fail(where .. " returned a secret value at " .. path) end
		if rawequal(type(v), "table") and depth < 4 then
			for k, x in pairs(v) do
				check(k, path .. ".<key>", depth + 1)
				check(x, path .. "." .. tostring(k), depth + 1)
			end
		end
	end
	for i = 1, select("#", ...) do check((select(i, ...)), "#" .. i, 0) end
end

-- Calls every accessor; none may raise or hand out a secret.
local function callAll()
	for _, a in ipairs(accessors()) do
		local packed = { pcall(a[2]) }
		if not packed[1] then fail(a[1] .. " raised: " .. tostring(packed[2])) end
		noSecret(a[1], unpack(packed, 2, 10))
	end
end

-- The function paths of Compat.API (DEFAULT_CHAT_FRAME is a frame, not a function).
local function functionPaths()
	local out, Safe = {}, LibStub("AzerothLib-Safe-1.0")
	for _, entry in ipairs(NS.Compat.API) do
		if type(Safe.Find(entry.path)) == "function" then out[#out + 1] = entry.path end
	end
	return out
end

local function busy()
	Mock.group.Set{ members = { { name = "Ally", level = 60 }, { name = "Far", level = -1 } } }
	Mock.nameplates.Set{ { level = 58, player = true, target = "player" }, { level = 12 } }
	Mock.auras.Set{ { auraInstanceID = 7, sourceUnit = "party1" }, { auraInstanceID = 9 } }
	Mock.quests.Set{ { header = true }, { questID = 812, objectives = { { numFulfilled = 2, numRequired = 8 } } } }
	Mock.reputation.Set{ { factionID = 69, standing = 3000 } }
	Mock.SetInstance("party")
	-- M2.2
	Mock.EnterInstance{ instanceID = 9002, difficultyID = 9, maxPlayers = 40, type = "raid", lfgID = 55 }
	Mock.lockouts[1] = { instanceID = 9002, lockoutID = 77, difficultyID = 9, done = { [90021] = true } }
	Mock.lfg[55] = { min = 55, max = 60 }
	Mock.bossLevels[1] = 62
	Mock.questData[812] = { l = 30, elite = true, tag = 81, frequency = 0 }
	Mock.completed[812] = true
	Mock.map.best, Mock.map.x, Mock.map.y = 9411, 0.5, 0.5
	Mock.map.sizes[9411], Mock.map.explored[9411], Mock.map.overlays[9411] = { 3200, 2133 }, { 90362 }, { 1001 }
	Mock.taxi.open, Mock.taxi.nodes[9414], Mock.taxi.known[9414] = 9414, { { nodeID = 23, state = 1 } }, { 23 }
	Mock.professions[1] = { skillLine = 9171, rank = 225, max = 300 }
	Mock.recipes.open, Mock.recipes.list[92329] = true, true
	Mock.pvp.hk = 12
end

describe("secret values", function()
	it("a client without the secret API treats nothing as secret", function()
		issecretvalue, canaccessvalue, canaccesstable = nil, nil, nil
		eq(NS.Compat.Player.Name(), "Testchar")
	end)

	it("a failing issecretvalue counts as a secret", function()
		issecretvalue = function() error("tainted") end
		isNil(NS.Compat.Player.Name())
	end)

	it("are asked only of azeroth-lib's Safe: no file of the addon calls the client's checks", function()
		local found = {}
		for _, name in ipairs(Mock.loadedFiles) do
			if name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/") then
				local source = Mock.ReadSource(name)
				for _, word in ipairs({ "issecretvalue", "canaccessvalue", "canaccesstable" }) do
					if source and source:find(word, 1, true) then found[#found + 1] = name .. ": " .. word end
				end
			end
		end
		deepEq(found, {})
	end)
end)

describe("the accessors", function()
	it("read the player", function()
		local P = NS.Compat.Player
		eq(P.Name(), "Testchar")
		eq(P.Realm(), "TestRealm")
		eq(P.GUID(), "Player-1-0000A001")
		eq(P.Level(), 60)
		eq(P.MaxLevel(), 60)
		eq(P.ClassID(), 1)
		eq(P.RaceID(), 2)
		eq(P.Faction(), "H")
		eq(P.IsTrial(), false)
	end)

	it("read the realm without GetNormalizedRealmName, and give the Forever key without a realm (Q32)", function()
		GetNormalizedRealmName = nil
		eq(NS.Compat.Player.Realm(), "TestRealm")
		eq(NS.Compat.Player.Surname(), nil, "with a realm there is no surname")
		GetRealmName = function() return "" end
		isNil(NS.Compat.Player.Realm())
		eq(NS.Compat.Player.RealmKey(), "Forever")
		UnitFullName = function() return "Testchar", "Ashgrove" end
		eq(NS.Compat.Player.Surname(), "Ashgrove")
		truthy(NS.Compat.Player.Identified())
		UnitName = function() return nil end
		isNil(NS.Compat.Player.Name())
		falsy(NS.Compat.Player.Identified())
	end)

	it("read the faction of an Alliance character", function()
		Mock.player.faction = "Alliance"
		eq(NS.Compat.Player.Faction(), "A")
		Mock.player.faction = "Neutral"
		isNil(NS.Compat.Player.Faction())
	end)

	it("know a trial, a veteran trial, and when nothing can be known", function()
		Mock.player.trial = true
		eq(NS.Compat.Player.IsTrial(), true)
		Mock.player.trial, Mock.player.veteranTrial = false, true
		eq(NS.Compat.Player.IsTrial(), true)
		IsTrialAccount, IsVeteranTrialAccount = nil, nil
		isNil(NS.Compat.Player.IsTrial())
	end)

	it("read the client and the realm type", function()
		local C = NS.Compat.Client
		eq(C.Locale(), "enUS")
		local version, build = C.Build()
		eq(version, "1.60.1")
		eq(build, "70170")
		eq(C.Interface(), 16001)
		isNil(C.RealmType(), "no API tells normal, PvP and RP realms apart (V17)")
		Mock.player.realmType = "hardcore"
		eq(C.RealmType(), "hardcore")
	end)

	it("list the other members of a party and their levels", function()
		local G = NS.Compat.Group
		falsy(G.InGroup())
		deepEq(G.Units(), {})
		deepEq(G.MemberLevels(), {})
		Mock.group.Set{ members = { { level = 60 }, { level = -1 }, { level = 30 } } }
		truthy(G.InGroup())
		falsy(G.InRaid())
		deepEq(G.Units(), { "party1", "party2", "party3" })
		deepEq(G.MemberLevels(), { 60, -1, 30 })
		Mock.group.secretLevels = true
		deepEq(G.MemberLevels(), { false, false, false }, "secret levels are unknown, not an error")
	end)

	it("list a raid without the player", function()
		Mock.group.Set{ raid = true, members = { { level = 60 }, { level = 59 } } }
		truthy(NS.Compat.Group.InRaid())
		deepEq(NS.Compat.Group.Units(), { "raid1", "raid2" })
		deepEq(NS.Compat.Group.MemberLevels(), { 60, 59 })
	end)

	it("read units, and give nil for a secret answer", function()
		local U = NS.Compat.Unit
		Mock.group.Set{ members = { { level = 42, combat = true } } }
		eq(U.Level("party1"), 42)
		eq(U.IsPlayer("party1"), true)
		eq(U.IsUnit("player", "player"), true)
		eq(U.IsUnit("party1", "player"), false)
		eq(U.InMyGroup("party1"), true)
		eq(U.InMyGroup("target"), false)
		eq(U.AffectingCombat("party1"), true)
		Mock.HideReturns("UnitIsUnit")
		Mock.HideReturns("UnitAffectingCombat")
		Mock.HideReturns("UnitInParty")
		isNil(U.IsUnit("party1", "player"))
		isNil(U.AffectingCombat("party1"))
		eq(U.InMyGroup("party1"), nil, "UnitInRaid alone cannot say")
	end)

	it("list the nameplates the addon may touch", function()
		Mock.nameplates.Set{ { level = 60, player = true, target = "player" }, { forbidden = true }, { level = 5 } }
		deepEq(NS.Compat.NamePlates.Units(), { "nameplate1", "nameplate3" })
		eq(NS.Compat.Unit.Level("nameplate3"), 5)
		eq(NS.Compat.Unit.IsUnit("nameplate1target", "player"), true)
		eq(NS.Compat.Unit.IsUnit("nameplate3target", "player"), false)
		Mock.nameplates.Clear()
		deepEq(NS.Compat.NamePlates.Units(), {})
	end)

	it("list the helpful auras with their source, nil when it is secret", function()
		Mock.auras.Set{ { auraInstanceID = 7, sourceUnit = "party1" }, { auraInstanceID = 8, harmful = true },
			{ auraInstanceID = 9, sourceUnit = Mock.SECRET }, { auraInstanceID = 10 } }
		deepEq(NS.Compat.Auras.HelpfulOnPlayer(), { { auraInstanceID = 7, sourceUnit = "party1" },
			{ auraInstanceID = 9 }, { auraInstanceID = 10 } })
	end)

	it("read the quest progress and the reputation standings", function()
		Mock.quests.Set{ { header = true, questID = 0 }, { questID = 812, objectives = { { numFulfilled = 3, numRequired = 8 } } },
			{ questID = 813, objectives = { { numFulfilled = 5, numRequired = 5 }, { numFulfilled = 0, numRequired = 1 } } },
			{ questID = 814 } }
		deepEq(NS.Compat.Quests.Progress(), { [812] = 3, [813] = 6, [814] = 0 }, "a finished objective counts one more")
		deepEq(select(2, NS.Compat.Quests.Progress()), { [812] = true, [813] = true }, "those with something left to do")
		Mock.quests.Progress(813, 2, 1)
		deepEq(select(2, NS.Compat.Quests.Progress()), { [812] = true })
		deepEq({ NS.Compat.Quests.IsOnQuest(813), NS.Compat.Quests.IsOnQuest(815) }, { true, false })
		isNil(NS.Compat.Quests.IsOnQuest(Mock.SECRET))
		Mock.reputation.Set{ { factionID = 69, standing = 3000 }, { factionID = 1, header = true }, { factionID = 72 } }
		deepEq(NS.Compat.Reputation.Standings(), { [69] = 3000, [72] = 0 })
		Mock.HideReturns("C_QuestLog.GetQuestObjectives")
		deepEq(NS.Compat.Quests.Progress(), {}, "a quest whose objectives are secret is left out")
		local original = C_Reputation.GetFactionDataByIndex
		C_Reputation.GetFactionDataByIndex = function(i)
			local data = original(i)
			if data and i == 1 then data.currentStanding = Mock.SECRET end
			return data
		end
		deepEq(NS.Compat.Reputation.Standings(), { [72] = 0 }, "a secret standing is left out")
	end)

	it("list the quests of the log and the standings of the factions (M2.4)", function()
		Mock.quests.Set{ { header = true, questID = 0 }, { questID = 813 }, { questID = 812 } }
		deepEq(NS.Compat.Quests.InLog(), { 813, 812 }, "the headers are left out, the order is the log's")
		Mock.reputation.Set{ { factionID = 69, reaction = 5 }, { factionID = 1, header = true, reaction = 8 },
			{ factionID = 72 }, { factionID = 73, reaction = 9 }, { factionID = 74, reaction = 0 } }
		deepEq(NS.Compat.Reputation.Reactions(), { [69] = 5, [72] = 4 }, "headers and impossible standings left out")
		local original = C_Reputation.GetFactionDataByIndex
		C_Reputation.GetFactionDataByIndex = function(i)
			local data = original(i)
			if data and i == 1 then data.reaction = Mock.SECRET end
			return data
		end
		deepEq(NS.Compat.Reputation.Reactions(), { [72] = 4 }, "a secret standing is left out")
		Mock.HideReturns("C_QuestLog.GetInfo")
		deepEq(NS.Compat.Quests.InLog(), {})
	end)

	-- `quests` quests, each under its own header, and `more` headers at the top (#87).
	local function longLog(quests, more)
		local list = {}
		for _ = 1, more or 0 do list[#list + 1] = { header = true, questID = 0 } end
		for i = 1, quests do
			list[#list + 1] = { header = true, questID = 0 }
			list[#list + 1] = { questID = 7000 + i, objectives = { { numFulfilled = i % 5, numRequired = 9 } } }
		end
		Mock.quests.Set(list)
	end
	local function size(t)
		local n = 0
		for _ in pairs(t) do n = n + 1 end
		return n
	end

	it("read every row of a log full of headers", function()
		longLog(25, 20)
		local Quests = NS.Compat.Quests
		local ids, whole = Quests.InLog()
		eq(#ids, 25)
		eq(whole, true)
		eq(size(Quests.Progress()), 25)
		eq(Quests.Progress()[7025], 0)
		eq(Quests.Progress()[7024], 4)
	end)

	it("take the limit of the log from the client, with a generous minimum", function()
		local Quests = NS.Compat.Quests
		longLog(120)   -- 240 rows
		local ids, whole = Quests.InLog()
		eq(#ids, Quests.MIN_ROWS / 2, "25 quests to accept: the minimum")
		eq(whole, false, "the rest was not read")
		Mock.quests.max = 120
		ids, whole = Quests.InLog()
		eq(#ids, 120)
		eq(whole, true)
		eq(size(Quests.Progress()), 120)
		Mock.HideReturns("C_QuestLog.GetMaxNumQuestsCanAccept")
		eq(#Quests.InLog(), Quests.MIN_ROWS / 2, "a secret limit: the minimum")
		C_QuestLog.GetMaxNumQuestsCanAccept = nil
		eq(#Quests.InLog(), Quests.MIN_ROWS / 2, "no limit: the minimum")
	end)

	it("say when a quest of the log was not read", function()
		local Quests = NS.Compat.Quests
		Mock.quests.Set{ { header = true, questID = 0 }, { questID = 812 }, { questID = 813 } }
		eq(select(2, Quests.InLog()), true)
		local info, entries = C_QuestLog.GetInfo, C_QuestLog.GetNumQuestLogEntries
		C_QuestLog.GetInfo = function(i)
			local row = info(i)
			if i == 2 then row.questID = Mock.SECRET end
			return row
		end
		local ids, whole = Quests.InLog()
		deepEq(ids, { 813 })
		eq(whole, false, "a secret id")
		C_QuestLog.GetInfo = info
		C_QuestLog.GetNumQuestLogEntries = function() return 2, 2 end
		ids, whole = Quests.InLog()
		deepEq(ids, { 812 })
		eq(whole, false, "fewer rows than quests: a closed header hides some")
		C_QuestLog.GetNumQuestLogEntries = function() return 3 end
		eq(select(2, Quests.InLog()), true, "the client does not say how many quests there are")
		C_QuestLog.GetNumQuestLogEntries = entries
	end)

	it("read the instance", function()
		local inside, kind = NS.Compat.Instance.Info()
		eq(inside, false)
		eq(kind, "none")
		Mock.SetInstance("raid")
		inside, kind = NS.Compat.Instance.Info()
		eq(inside, true)
		eq(kind, "raid")
		Mock.HideReturns("IsInInstance")
		inside, kind = NS.Compat.Instance.Info()
		isNil(inside)
		isNil(kind)
	end)

	it("read the server time, the monotonic time and the realm's date", function()
		local T0 = NS.Compat.Time
		eq(T0.Server(), GetServerTime())
		eq(T0.Monotonic(), GetTime())
		deepEq(T0.RealmDate(), { year = 2026, month = 1, day = 1, hour = 0, minute = 0 })
		Mock.clock.realmOffset = -3600
		deepEq(T0.RealmDate(), { year = 2025, month = 12, day = 31, hour = 23, minute = 0 }, "the realm calendar wins")
		C_DateAndTime = nil
		deepEq(T0.RealmDate(), { year = 2026, month = 1, day = 1 }, "the UTC date of the server time otherwise")
	end)

	it("write a chat line, and the addon prints through it", function()
		Mock.ClearOutput()
		truthy(NS.Compat.Chat.Line("one"))
		NS.addon:Print("two")
		deepEq(Mock.PlainOutput(), { "one", "Azeroth Prestige: two" })
		DEFAULT_CHAT_FRAME = nil
		falsy(NS.Compat.Chat.Line("three"), "print() when there is no chat frame")
		eq(Mock.PlainOutput()[3], "three")
	end)

	it("write a chat line once when an action is refused during the call", function()
		local frame, printed = DEFAULT_CHAT_FRAME, 0
		local add, raw, plainPrint = frame.AddMessage, rawget(frame, "AddMessage"), print
		frame.AddMessage = function(...)
			Mock.Fire("ADDON_ACTION_BLOCKED", "AzerothPrestige", "AddMessage")
			return add(...)
		end
		print = function(...)
			printed = printed + 1
			return plainPrint(...)
		end
		Mock.ClearOutput()
		local taken = NS.Compat.Chat.Line("once")
		print = plainPrint
		rawset(frame, "AddMessage", raw)
		truthy(taken)
		deepEq(Mock.PlainOutput(), { "once" })
		eq(printed, 0, "print() is not called")
	end)
end)

describe("the names shown to the player", function()
	it("are Name Surname without realms, and never hold a realm", function()
		local C, answer = NS.Compat, { "Jaina", "Silverleaf" }
		UnitName = function() return answer[1], answer[2] end
		eq(C.Unit.Name("party1"), "Jaina", "with realms the second result is a realm")
		GetNormalizedRealmName = function() return "" end
		GetRealmName = function() return "" end
		eq(C.Unit.Name("party1"), "Jaina Silverleaf")
		answer = { "Jaina Silverleaf", "Silverleaf" }
		eq(C.Unit.Name("party1"), "Jaina Silverleaf", "the client gave the two together")
		answer = { "Jaina", "" }
		eq(C.Unit.Name("party1"), "Jaina")
		answer = { "Jaina", Mock.SECRET }
		eq(C.Unit.Name("party1"), "Jaina")
		answer = { Mock.SECRET, "Silverleaf" }
		isNil(C.Unit.Name("party1"))
	end)
end)

describe("the accessors of the trackers (M2.2, all 🔍)", function()
	local C
	before_boot(function() end)

	it("read the instance details, the lockouts and the LFG levels", function()
		C = NS.Compat
		isNil(C.Instance.Details(), "outside an instance the id is 0")
		Mock.EnterInstance{ instanceID = 9001, difficultyID = 1, maxPlayers = 5, type = "party", lfgID = 55 }
		deepEq(C.Instance.Details(), { instanceID = 9001, difficultyID = 1, maxPlayers = 5, instanceType = "party",
			lfgID = 55, name = "Instance 9001" })
		falsy(C.Instance.EncounterInProgress())
		Mock.StartEncounter(90011)
		truthy(C.Instance.EncounterInProgress())
		Mock.EndEncounter(true)
		Mock.lockouts[1] = { instanceID = 9002, lockoutID = 77, difficultyID = 9, done = { [90021] = true } }
		eq(C.Instance.LockoutDone(9002, 90021, 9), true)
		eq(C.Instance.LockoutDone(9002, 90022, 9), false)
		isNil(C.Instance.LockoutDone(9002, "x", 9))
		eq(C.Instance.LockoutId(9002), 77)
		isNil(C.Instance.LockoutId(9001))
		Mock.lockouts[1].locked = false
		isNil(C.Instance.LockoutId(9002), "an expired lockout is not the run's")
		Mock.lfg[55] = { min = 52, max = 58 }
		deepEq({ C.Instance.DungeonLevels(55) }, { 52, 58 })
		isNil(C.Instance.DungeonLevels(56))
		Mock.EnterInstance(nil)
		isNil(C.Instance.Details())
	end)

	it("read AFK, dead, taxi and the boss levels, nil when secret", function()
		C = NS.Compat
		eq(C.Unit.IsAFK("player"), false)
		Mock.SetAFK(true)
		eq(C.Unit.IsAFK("player"), true)
		Mock.flags.dead, Mock.flags.taxi = true, true
		eq(C.Unit.IsDeadOrGhost("player"), true)
		eq(C.Unit.OnTaxi("player"), true)
		Mock.HideReturns("UnitIsAFK")
		isNil(C.Unit.IsAFK("player"))
		isNil(C.Unit.BossLevel(1), "no boss: level 0")
		Mock.bossLevels[1], Mock.bossLevels[2] = 62, -1
		eq(C.Unit.BossLevel(1), 62)
		isNil(C.Unit.BossLevel(2), "-1 is not a level")
		isNil(C.Unit.BossLevel(6))
		isNil(C.Unit.BossLevel("1"))
	end)

	it("read the traits of a quest, the completed ones, and ask for one", function()
		C = NS.Compat
		Mock.quests.Set{ { questID = 812, level = 31 } }
		Mock.questData[812] = { elite = true, tag = 81, frequency = 1 }
		deepEq(C.Quests.Traits(812), { l = 31, elite = true, tag = 81, repeatable = false, frequency = 1 })
		Mock.questData[900] = { l = 12, repeatable = true }
		deepEq(C.Quests.Traits(900), { l = 12, repeatable = true }, "out of the log: no frequency, no tag")
		isNil(C.Quests.Traits(0))
		Mock.HideReturns("C_QuestLog.GetQuestDifficultyLevel")
		Mock.HideReturns("C_QuestLog.IsRepeatableQuest")
		Mock.HideReturns("C_QuestLog.GetLogIndexForQuestID")
		isNil(C.Quests.Traits(901), "nothing readable")
		eq(C.Quests.IsCompleted(812), false)
		Mock.TurnIn(812)
		eq(C.Quests.IsCompleted(812), true)
		Mock.completed[5] = true
		deepEq(C.Quests.AllCompleted(), { 5, 812 })
		eq(C.Quests.RequestLoad(901), true)
		deepEq(Mock.questLoads, { 901 })
		eq(C.Quests.RequestLoad(-1), false)
	end)

	it("read the map, the position, the size and the explored areas and overlays", function()
		C = NS.Compat
		isNil(C.Map.Best())
		Mock.map.best, Mock.map.x, Mock.map.y = 9411, 0.25, 0.75
		eq(C.Map.Best(), 9411)
		deepEq({ C.Map.Position(9411) }, { 0.25, 0.75 })
		isNil(C.Map.Position(9412), "a map the player is not on")
		isNil(C.Map.WorldSize(9411), "0 x 0 is unknown")
		Mock.map.sizes[9411] = { 3200, 2133 }
		deepEq({ C.Map.WorldSize(9411) }, { 3200, 2133 })
		isNil(C.Map.ExploredAreas(9411, 0.5, 0.5), "no answer")
		Mock.Discover(90362, "Somewhere")
		deepEq(C.Map.ExploredAreas(9411, 0.5, 0.5), { [90362] = true })
		isNil(C.Map.ExploredAreas(9411, 1.5, 0.5))
		CreateVector2D = nil
		deepEq(C.Map.ExploredAreas(9411, 0.5, 0.5), { [90362] = true }, "a plain { x, y } without CreateVector2D")
		Mock.map.overlays[9411] = { 1001, 1002 }
		deepEq(C.Map.ExploredOverlays(9411), { [1001] = true, [1002] = true })
		Mock.SetInstance("party")
		isNil(C.Map.Position(9411), "no position inside an instance")
	end)

	it("read the flight map and the known nodes", function()
		C = NS.Compat
		isNil(C.Taxi.MapID())
		Mock.taxi.nodes[9414] = { { nodeID = 23, state = 0 }, { nodeID = 24, state = 1 }, { nodeID = 25, state = 2 } }
		Mock.taxi.known[9414] = { 23, 24 }
		Mock.OpenTaxi(9414)
		eq(C.Taxi.MapID(), 9414)
		deepEq(C.Taxi.Nodes(9414), { [23] = 0, [24] = 1, [25] = 2 })
		deepEq(C.Taxi.KnownOnMap(9414), { [23] = true, [24] = true })
		Mock.LearnTaxi(9414, 25)
		deepEq(C.Taxi.KnownOnMap(9414), { [23] = true, [24] = true, [25] = true })
		deepEq(C.Taxi.Nodes(9999), {})
	end)

	it("read the professions and the recipes of the open window", function()
		C = NS.Compat
		deepEq(C.Professions.List(), {})
		Mock.professions[1] = { skillLine = 9171, rank = 225, max = 300 }
		Mock.professions[5] = { skillLine = 9185, rank = 10, max = 75 }
		deepEq(C.Professions.List(), { { slot = 1, skillLine = 9171, rank = 225, max = 300 },
			{ slot = 5, skillLine = 9185, rank = 10, max = 75 } })
		Mock.recipes.list[92329], Mock.recipes.list[97187] = true, false
		deepEq({ C.Professions.RecipeIDs() }, { {}, true }, "the window is closed")
		eq(C.Professions.RecipeCount(), 0)
		Mock.recipes.open = true
		eq(C.Professions.RecipeCount(), 2)
		deepEq({ C.Professions.RecipeIDs() }, { { 92329, 97187 }, true }, "the whole list was read")
		eq(C.Professions.Learned(92329), true)
		eq(C.Professions.Learned(97187), false)
		isNil(C.Professions.Learned(Mock.SECRET))
		local info, ids = C_TradeSkillUI.GetRecipeInfo, C_TradeSkillUI.GetAllRecipeIDs
		C_TradeSkillUI.GetRecipeInfo = function(id) if id == 92329 then return Mock.SECRET end return info(id) end
		isNil(C.Professions.Learned(92329), "a hidden answer")
		C_TradeSkillUI.GetAllRecipeIDs = function() return { Mock.SECRET, 97187 } end
		deepEq({ C.Professions.RecipeIDs() }, { { 97187 }, false }, "a hidden entry is told")
		eq(C.Professions.RecipeCount(), 2)
		C_TradeSkillUI.GetRecipeInfo, C_TradeSkillUI.GetAllRecipeIDs = info, ids
	end)

	it("hear the auras of the player only, until they are stopped (#77)", function()
		local heard = 0
		local stop = NS.Compat.Auras.Watch(function() heard = heard + 1 end)
		Mock.Fire("UNIT_AURA", "player", { isFullUpdate = true })
		Mock.Fire("UNIT_AURA", "party1", { isFullUpdate = true })
		Mock.Fire("UNIT_AURA", Mock.SECRET, { isFullUpdate = true })
		eq(heard, 1)
		stop()
		Mock.Fire("UNIT_AURA", "player", { isFullUpdate = true })
		eq(heard, 1)
	end)

	it("tell the player's own profession window and its skill line", function()
		C = NS.Compat
		isNil(C.Professions.OpenLine())
		Mock.OpenTradeSkill(9171, { [92329] = true })
		eq(C.Professions.OpenLine(), 9171)
		eq(C.Professions.OwnWindow(), true)
		for _, source in ipairs({ "linked", "guild", "member", "npc", "changing" }) do
			Mock.recipes.source = source
			eq(C.Professions.OwnWindow(), false, source)
		end
		Mock.recipes.source, Mock.recipes.ready = nil, false
		eq(C.Professions.OwnWindow(), false, "not ready")
		Mock.recipes.ready = nil
		local linked = C_TradeSkillUI.IsTradeSkillLinked
		C_TradeSkillUI.IsTradeSkillLinked = function() return Mock.SECRET end
		eq(C.Professions.OwnWindow(), false, "a hidden answer")
		C_TradeSkillUI.IsTradeSkillLinked = function() error("no") end
		eq(C.Professions.OwnWindow(), false, "a failing check")
		C_TradeSkillUI.IsTradeSkillLinked = nil
		eq(C.Professions.OwnWindow(), true, "a check the client does not have")
		C_TradeSkillUI.IsTradeSkillLinked = linked
	end)

	it("match a text against the format of a global string", function()
		C = NS.Compat
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "Discovered: The Old Mill"), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "Discovered The Old Mill: 120 experience gained"), false)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: 120 experience gained"), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: many experience gained"), false)
		eq(C.Text.Matches("ERR_NEWTAXIPATH", "New flight path discovered!"), true)
		eq(C.Text.Matches("ERR_NEWTAXIPATH", "New flight path discovered!!"), false)
		eq(C.Text.Pattern("%1$s (%d%%)."), "^(.+) %((%d+)%%%)%.$")
		isNil(C.Text.Matches("NO_SUCH_STRING", "x"))
		isNil(C.Text.Matches("ERR_NEWTAXIPATH", Mock.SECRET))
		ERR_NEWTAXIPATH = "Nuovo percorso di volo scoperto!"
		eq(C.Text.Matches("ERR_NEWTAXIPATH", "Nuovo percorso di volo scoperto!"), true, "the locale's own text")
	end)

	it("match a format with the client's grammar sequences, resolved or not", function()   -- #95
		C = NS.Compat
		ERR_ZONE_EXPLORED_XP = "Discovered %s: %d |4point:points; of experience"
		eq(C.Text.Matches("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: 1 point of experience"), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: 55 points of experience"), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: 55 |4point:points; of experience"), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: many points of experience"), false)
		ERR_ZONE_EXPLORED = "Decouverte |2 %s."
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "Decouverte d'Arathi."), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "Decouverte de Foo."), true)
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "Decouverte de Foo"), false)
		ERR_ZONE_EXPLORED = "Opened |3-6(%s) (%d |4a:b:c;)"
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "Opened The Mill (3 b)"), true)
		ERR_ZONE_EXPLORED = "%s|1A;B; found"
		eq(C.Text.Matches("ERR_ZONE_EXPLORED", "The MillB found"), true)
		eq(C.Text.Pattern("a|4b"), "^a|4b$", "a sequence that does not close is plain text")
	end)

	it("give the name of a message type, and what a message says", function()   -- #95, #79
		C = NS.Compat
		Mock.gameMessages[77] = "ERR_ZONE_EXPLORED"
		eq(C.Text.MessageName(77), "ERR_ZONE_EXPLORED")
		isNil(C.Text.MessageName(78))
		isNil(C.Text.MessageName(nil))
		isNil(C.Text.MessageName("x"))
		isNil(C.Text.MessageName(Mock.SECRET))
		deepEq(C.Text.Captures("ERR_ZONE_EXPLORED", "Discovered: The Old Mill"), { "The Old Mill" })
		deepEq(C.Text.Captures("ERR_ZONE_EXPLORED_XP", "Discovered The Old Mill: 12 experience gained"),
			{ "The Old Mill", "12" })
		isNil(C.Text.Captures("ERR_ZONE_EXPLORED", "Something else"))
		isNil(C.Text.Captures("ERR_ZONE_EXPLORED", Mock.SECRET))
		isNil(C.Text.Captures("NO_SUCH_STRING", "x"))
	end)

	it("read the precise clock and the lifetime kills", function()
		C = NS.Compat
		eq(C.Time.Precise(), GetTime() * 1000)
		debugprofilestop = nil
		eq(C.Time.Precise(), GetTime() * 1000, "GetTime x 1000 without debugprofilestop")
		eq(C.PvP.LifetimeHK(), 0)
		Mock.pvp.hk = 812
		eq(C.PvP.LifetimeHK(), 812)
		Mock.HideReturns("GetPVPLifetimeStats")
		isNil(C.PvP.LifetimeHK())
	end)
end)

describe("Deflate and Base64 (plan E)", function()
	local function E() return NS.Compat.Encoding end

	it("compat: encoding functions, there and back", function()
		for _, text in ipairs({ "a", ("abc \0\255"):rep(5000), '{"a":1}' }) do
			local packed = E().Pack(text)
			falsy(packed:find("[^%w+/=]"))
			eq(E().Unpack(packed), text)
		end
	end)

	it("compat: encoding functions missing or raising", function()
		for _, text in ipairs({ "", "####", "abc", C_EncodingUtil.EncodeBase64("not a deflate") }) do
			local out, why = E().Unpack(text)
			isNil(out)
			eq(why, "BAD", text)
		end
		C_EncodingUtil = nil
		eq(select(2, E().Pack("a")), "MISSING")
		eq(select(2, E().Unpack("S0xMTAQA")), "MISSING")
		eq(#Mock.errors, 0)
	end)
end)

describe("a secret value never raises", function()
	before_boot(function() end)

	it("every accessor answers normally first", function()
		busy()
		callAll()
	end)

	it("with every API returning secrets", function()
		busy()
		for _, path in ipairs(functionPaths()) do Mock.HideReturns(path) end
		Mock.group.secretGUIDs, Mock.group.secretLevels = true, true
		callAll()
		local C = NS.Compat
		isNil(C.Player.Name())
		falsy(C.Player.Identified())
		isNil(C.Player.Level())
		isNil(C.Player.IsTrial())
		eq(C.Player.MaxLevel(), 60, "the level cap of Forever when the client does not say")
		isNil(C.Instance.Info())
		deepEq(C.Auras.HelpfulOnPlayer(), {})
		deepEq(C.NamePlates.Units(), {})
	end)

	it("with every API raising", function()
		busy()
		for _, path in ipairs(functionPaths()) do
			local holder, key = path:match("^(.-)%.([^.]+)$")
			if holder then LibStub("AzerothLib-Safe-1.0").Find(holder)[key] = function() error("broken") end
			else _G[path] = function() error("broken") end end
		end
		callAll()
	end)

	it("with every API missing", function()
		busy()
		for _, path in ipairs(functionPaths()) do
			local holder, key = path:match("^(.-)%.([^.]+)$")
			if holder then LibStub("AzerothLib-Safe-1.0").Find(holder)[key] = nil else _G[path] = nil end
		end
		callAll()
	end)

	it("with secret fields inside the client's tables", function()
		Mock.nameplates.Set{ { level = 60 } }
		local plate = C_NamePlate.GetNamePlates()[1]
		plate.namePlateUnitToken = Mock.SECRET
		deepEq(NS.Compat.NamePlates.Units(), {})
		Mock.auras.Set{ { auraInstanceID = 1 } }
		local original = C_UnitAuras.GetAuraDataByIndex
		C_UnitAuras.GetAuraDataByIndex = function(...)
			local aura = original(...)
			if aura then aura.auraInstanceID = Mock.SECRET end
			return aura
		end
		deepEq(NS.Compat.Auras.HelpfulOnPlayer(), {}, "an aura whose id is secret is skipped")
		C_DateAndTime.GetCurrentCalendarTime = function() return { year = Mock.SECRET, month = 1, monthDay = 1 } end
		eq(NS.Compat.Time.RealmDate().year, 2026, "a secret calendar falls back to the server time")
	end)

	it("the realm's time of day is given whole or not at all (#101)", function()
		local Time = NS.Compat.Time
		Mock.clock.realmOffset = -5 * 3600 - 30 * 60
		deepEq(Time.RealmDate(), { year = 2025, month = 12, day = 31, hour = 18, minute = 30 })
		local real = C_DateAndTime.GetCurrentCalendarTime
		for _, hide in ipairs({ { "hour", Mock.SECRET }, { "minute", Mock.SECRET }, { "hour", 24 }, { "minute", 60 },
			{ "hour", -1 }, { "minute", 0.5 }, { "hour", "18" } }) do
			C_DateAndTime.GetCurrentCalendarTime = function()
				local t = real()
				t[hide[1]] = hide[2]
				return t
			end
			deepEq(Time.RealmDate(), { year = 2025, month = 12, day = 31 }, hide[1])
		end
		C_DateAndTime.GetCurrentCalendarTime = nil
		deepEq(Time.RealmDate(), { year = 2026, month = 1, day = 1 }, "without a calendar: the UTC date, no time of day")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The table of cases (L.4): what every accessor that calls the client answers when the client function is missing,
-- raises, gives secret results or answers normally, and when the client announces a refused action during the call
-- (ADDON_ACTION_BLOCKED). The answers were written down on the code that had its own guard, before azeroth-lib's Safe
-- took its place: they must stay the same (one exception, marked at its row).
-- Name, surname and realm come from azeroth-lib's Client since L.5, and differ in two cases: its reading does not look at a
-- refused action, so the answer of that call counts (`blocked`); and on a client without a realm name a realm function that
-- raises or hides its answer means "not known yet", so there is no surname and the player is not identified.
---------------------------------------------------------------------------------------------------------------------

-- The worlds of the table: a realm with a normalized name, inside a raid instance, one with no normalized name, WoW
-- Forever (no realm name, a surname), the open world and a raid group.
local function world(name)
	busy()
	Mock.player.realmType, Mock.player.guild = "hardcore", "The Guild"
	Mock.lfg[55] = { min = 55, max = 60, size = 40, instanceID = 9002 }
	Mock.journal.tiers[1] = { dungeons = { { journalID = 1, instanceID = 9001, name = "Deep",
		encounters = { { id = 90011, name = "Boss" } } } } }
	Mock.maps[9410] = { name = "Land", type = 2 }
	Mock.maps[9411] = { name = "Vale", type = 3, parent = 9410 }
	Mock.areaNames[90362] = "Mill"
	Mock.questTitles[812], Mock.factionNames[69], Mock.instanceNames[9002] = "A quest", "A faction", "A raid"
	Mock.recipes.line = 9171
	Mock.SetPanel("left", "CharacterFrame")
	Mock.ShowFrame("WorldMapFrame")
	Mock.cursor = { 10, 20 }
	Mock.gameFrames.Portraits()
	rawset(TargetFrame, "unit", "target")
	GameTooltip.GetUnit = function() return "Ally", "mouseover" end
	MenuRoot = { CreateDivider = function() end, CreateButton = function() end }
	Mock.chat.AddChannel("General")
	Mock.chat.AddChannel("Known")
	Mock.social.guild, Mock.social.friends = { "Member-One" }, { "Friend-One" }
	if name == "forever" then
		GetNormalizedRealmName = function() return "" end
		GetRealmName = function() return "" end
		UnitFullName = function() return "Testchar", "Ashgrove" end
	elseif name == "unnormalized" then
		GetNormalizedRealmName = function() return "" end
	elseif name == "open" then
		Mock.EnterInstance(nil)
	elseif name == "raid" then
		Mock.group.Set{ raid = true, members = { { level = 60 }, { level = 59 } } }
	end
end

local function packed(...) return select("#", ...), { ... } end

-- An answer as text: every result in its place (their count shows), tables with their keys sorted.
local function render(v)
	if issecretvalue(v) then return "SECRET" end
	local kind = type(v)
	if kind == "string" then return '"' .. v .. '"' end
	if kind == "number" then return ("%.14g"):format(v) end
	if kind == "function" then return "function" end
	if kind ~= "table" then return tostring(v) end
	if v.GetObjectType then return "frame" end
	local parts = {}
	for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. render(x) end
	table.sort(parts)
	return "{" .. table.concat(parts, ",") .. "}"
end

local function answer(fn)
	local n, results = packed(pcall(fn))
	if not results[1] then return "RAISED " .. tostring(results[2]) end
	local out = {}
	for i = 2, n do out[#out + 1] = render(results[i]) end
	return table.concat(out, ", ")
end

local function accessor(id)
	for _, a in ipairs(accessors()) do
		if a[1] == id then return a[2] end
	end
	fail("no accessor called " .. id)
end

-- The table and the key behind "C_Map.GetMapInfo" or behind a method of a client's object ("WorldMapFrame.IsShown").
local function locate(path)
	local holder, key = _G, nil
	for part in path:gmatch("[^.]+") do
		if key then holder = holder[key] end
		key = part
	end
	return holder, key
end

-- What stands at a path under each condition, given what stands there normally. "secret" hides every result of a
-- function (or the value itself), "secretN" only its Nth; "blocked" announces a refused action during the call.
local function stand(condition, original, key)
	if condition == "missing" then return nil end
	if condition == "raises" then return function() error("broken") end end
	if condition == "blocked" then
		return function(...)
			Mock.Fire("ADDON_ACTION_BLOCKED", "AzerothPrestige", key)
			return original(...)
		end
	end
	if type(original) ~= "function" then return Mock.Secret(original) end
	local only = tonumber(condition:match("%d+$"))
	return function(...)
		local n, v = packed(original(...))
		for i = 1, n do
			if (not only or i == only) and v[i] ~= nil and not issecretvalue(v[i]) then v[i] = Mock.Secret(v[i]) end
		end
		return unpack(v, 1, n)
	end
end

-- Calls fn with the condition in place at every one of the paths, then puts the client back.
local function under(condition, paths, fn)
	local places = {}
	for _, path in ipairs(paths) do
		local holder, key = locate(path)
		local original = holder[key]
		if condition == "missing" or condition:find("^secret") or type(original) == "function" then
			places[#places + 1] = { holder = holder, key = key, raw = rawget(holder, key), original = original }
		end
	end
	for _, p in ipairs(places) do
		local value = stand(condition, p.original, p.key)
		rawset(p.holder, p.key, value)
		-- a method of a client's frame comes back from its metatable: false stands for "not there"
		if value == nil and p.holder[p.key] ~= nil then rawset(p.holder, p.key, false) end
	end
	local out = answer(fn)
	for _, p in ipairs(places) do rawset(p.holder, p.key, p.raw) end
	return out
end

local CASES = {
	{ "Player.Name", "base", '"Testchar"',
		{ "UnitName", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"Testchar"', only = { [1] = 'nil' } },
		{ "UNKNOWNOBJECT", missing = '"Testchar"', secret = '"Testchar"' }, },
	-- with a realm one of its two functions is enough; without one both must have been asked
	{ "Player.Identified", "base", 'true',
		{ "UnitName", missing = 'false', raises = 'false', secret = 'false', blocked = 'true', only = { [1] = 'false' } },
		{ "GetNormalizedRealmName", missing = 'true', raises = 'true', secret = 'true' },
		{ "GetRealmName", missing = 'true', raises = 'true', secret = 'true' },
		{ "UnitFullName", missing = 'true', raises = 'true', secret = 'true' }, },
	{ "Player.Identified", "forever", 'true',
		{ "UnitName", missing = 'false', raises = 'false', secret = 'false', blocked = 'true', only = { [1] = 'false' } },
		{ "GetNormalizedRealmName", missing = 'true', raises = 'false', secret = 'false', blocked = 'true' },
		{ "GetRealmName", missing = 'true', raises = 'false', secret = 'false', blocked = 'true' },
		{ "UnitFullName", missing = 'false', raises = 'false', secret = 'false', blocked = 'true', only = { [2] = 'false' } }, },
	{ "Player.Realm", "base", '"TestRealm"',
		{ "GetNormalizedRealmName", missing = '"TestRealm"', raises = '"TestRealm"', secret = '"TestRealm"' },
		{ "GetRealmName", missing = '"TestRealm"', raises = '"TestRealm"', secret = '"TestRealm"' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"TestRealm"' }, },
	{ "Player.Realm", "unnormalized", '"TestRealm"',
		{ "GetNormalizedRealmName", missing = '"TestRealm"', raises = '"TestRealm"', secret = '"TestRealm"' },
		{ "GetRealmName", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"TestRealm"' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"TestRealm"' }, },
	{ "Player.Surname", "base", 'nil',
		{ "GetNormalizedRealmName", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "GetRealmName", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "UnitFullName", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Player.Surname", "forever", '"Ashgrove"',
		{ "GetNormalizedRealmName", missing = '"Ashgrove"', raises = 'nil', secret = 'nil', blocked = '"Ashgrove"' },
		{ "GetRealmName", missing = '"Ashgrove"', raises = 'nil', secret = 'nil', blocked = '"Ashgrove"' },
		{ "UnitFullName", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"Ashgrove"', only = { [2] = 'nil' } },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"Ashgrove"' }, },
	{ "Player.ShownName", "base", '"Testchar"',
		{ "UnitName", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"Testchar"', only = { [1] = 'nil' } },
		{ "GetNormalizedRealmName", missing = '"Testchar"', raises = '"Testchar"', secret = '"Testchar"' },
		{ "GetRealmName", missing = '"Testchar"', raises = '"Testchar"', secret = '"Testchar"' },
		{ "UnitFullName", missing = '"Testchar"', raises = '"Testchar"', secret = '"Testchar"' }, },
	{ "Player.ShownName", "forever", '"Testchar Ashgrove"',
		{ "UnitName", missing = 'nil', raises = 'nil', secret = 'nil', blocked = '"Testchar Ashgrove"', only = { [1] = 'nil' } },
		{ "GetNormalizedRealmName", missing = '"Testchar Ashgrove"', raises = '"Testchar"', secret = '"Testchar"', blocked = '"Testchar Ashgrove"' },
		{ "GetRealmName", missing = '"Testchar Ashgrove"', raises = '"Testchar"', secret = '"Testchar"', blocked = '"Testchar Ashgrove"' },
		{ "UnitFullName", missing = '"Testchar"', raises = '"Testchar"', secret = '"Testchar"', blocked = '"Testchar Ashgrove"', only = { [2] = '"Testchar"' } }, },
	{ "Player.RealmKey", "base", '"TestRealm"',
		{ "GetNormalizedRealmName", missing = '"TestRealm"', raises = '"TestRealm"', secret = '"TestRealm"' },
		{ "GetRealmName", missing = '"TestRealm"', raises = '"TestRealm"', secret = '"TestRealm"' },
		{ "*", missing = '"Forever"', raises = '"Forever"', secret = '"Forever"', blocked = '"TestRealm"' }, },
	{ "Player.RealmKey", "forever", '"Forever"',
		{ "GetNormalizedRealmName", missing = '"Forever"', raises = '"Forever"', secret = '"Forever"' },
		{ "GetRealmName", missing = '"Forever"', raises = '"Forever"', secret = '"Forever"' },
		{ "*", missing = '"Forever"', raises = '"Forever"', secret = '"Forever"' }, },
	{ "Player.GUID", "base", '"Player-1-0000A001"',
		{ "UnitGUID", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Player.Level", "base", '60',
		{ "UnitLevel", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Player.MaxLevel", "base", '60',
		{ "GetMaxPlayerLevel", missing = '60', raises = '60', secret = '60' }, },
	{ "Player.ClassID", "base", '1',
		{ "UnitClass", missing = 'nil', raises = 'nil', secret = 'nil', only = { [3] = 'nil' } }, },
	{ "Player.Class", "base", '"Warrior", "WARRIOR"',
		{ "UnitClass", missing = 'nil', raises = 'nil', secret = 'nil, nil', only = { [1] = 'nil, "WARRIOR"',
			[2] = '"Warrior", nil' } }, },
	{ "Player.Race", "base", '"Orc"',
		{ "UnitRace", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Player.RaceID", "base", '2',
		{ "UnitRace", missing = 'nil', raises = 'nil', secret = 'nil', only = { [3] = 'nil' } }, },
	{ "Player.Faction", "base", '"H"',
		{ "UnitFactionGroup", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Player.IsTrial", "base", 'false',
		{ "IsTrialAccount", missing = 'false', raises = 'false', secret = 'false' },
		{ "IsVeteranTrialAccount", missing = 'false', raises = 'false', secret = 'false' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Player.AskPlayed", "base", 'true',
		{ "RequestTimePlayed", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Client.Locale", "base", '"enUS"',
		{ "GetLocale", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Client.Build", "base", '"1.60.1", "70170"',
		{ "GetBuildInfo", missing = 'nil', raises = 'nil', secret = 'nil, nil', only = { [1] = 'nil, "70170"',
			[2] = '"1.60.1", nil' } }, },
	{ "Client.Interface", "base", '16001',
		{ "GetBuildInfo", missing = 'nil', raises = 'nil', secret = 'nil', only = { [4] = 'nil' } }, },
	{ "Client.RealmType", "base", '"hardcore"',
		{ "C_GameRules.IsHardcoreActive", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Group.InGroup", "base", 'true',
		{ "IsInGroup", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "Group.InRaid", "raid", 'true',
		{ "IsInRaid", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "Group.Units", "base", '{1="party1",2="party2"}',
		{ "GetNumGroupMembers", missing = '{}', raises = '{}', secret = '{}' },
		{ "IsInRaid", missing = '{1="party1",2="party2"}', raises = '{1="party1",2="party2"}',
			secret = '{1="party1",2="party2"}' },
		{ "*", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Group.Units", "raid", '{1="raid1",2="raid2"}',
		{ "GetNumGroupMembers", missing = '{}', raises = '{}', secret = '{}' },
		{ "IsInRaid", missing = '{1="party1",2="party2"}', raises = '{1="party1",2="party2"}',
			secret = '{1="party1",2="party2"}' },
		{ "UnitIsUnit", missing = '{1="raid1",2="raid2",3="raid3"}', raises = '{1="raid1",2="raid2",3="raid3"}',
			secret = '{1="raid1",2="raid2",3="raid3"}' },
		{ "*", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Group.MemberLevels", "base", '{1=60,2=-1}',
		{ "GetNumGroupMembers", missing = '{}', raises = '{}', secret = '{}' },
		{ "UnitLevel", missing = '{1=false,2=false}', raises = '{1=false,2=false}', secret = '{1=false,2=false}' },
		{ "*", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Unit.Level", "base", '60',
		{ "UnitLevel", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.Name", "base", '"Ally"',
		{ "UnitName", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Unit.NameParts", "base", '"Testchar"',
		{ "UnitName", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Unit.NameParts", "forever", '"Testchar", "Ashgrove"',
		{ "UnitName", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } },
		{ "UnitFullName", missing = '"Testchar"', raises = '"Testchar"', secret = 'nil',
			only = { [1] = 'nil', [2] = 'nil' } }, },
	{ "Tooltip.OnUnit", "base", 'true',
		{ "TooltipDataProcessor.AddTooltipPostCall", missing = 'false', raises = 'false', secret = 'true' },
		{ "Enum.TooltipDataType.Unit", missing = 'false', secret = 'false' }, },
	{ "Tooltip.Unit", "base", '"mouseover"',
		{ "GameTooltip.GetUnit", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = '"mouseover"',
			[2] = 'nil' } }, },
	{ "Tooltip.AddLine", "base", 'true',
		{ "GameTooltip.AddLine", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Menu.Modify", "base", 'true',
		{ "Menu.ModifyMenu", missing = 'false', raises = 'false', secret = 'true' }, },
	-- reads only the context it is given
	{ "Menu.Who", "base", '"party1", "Ally", "Far"' },
	{ "Menu.AddButton", "base", 'true',
		{ "MenuRoot.CreateDivider", missing = 'true', raises = 'true', secret = 'true' },
		{ "MenuRoot.CreateButton", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Unit.IsPlayer", "base", 'true',
		{ "UnitIsPlayer", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.IsUnit", "base", 'true',
		{ "UnitIsUnit", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.InMyGroup", "base", 'true',
		{ "UnitInParty", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "UnitInRaid", missing = 'true', raises = 'true', secret = 'true' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.InMyGroup", "raid", 'false',
		{ "UnitInParty", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "UnitInRaid", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.AffectingCombat", "base", 'false',
		{ "UnitAffectingCombat", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.IsAFK", "base", 'false',
		{ "UnitIsAFK", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.IsDeadOrGhost", "base", 'false',
		{ "UnitIsDeadOrGhost", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.OnTaxi", "base", 'false',
		{ "UnitOnTaxi", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Unit.Speed", "base", '0',
		{ "GetUnitSpeed", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Unit.BossLevel", "base", '62',
		{ "UnitLevel", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "NamePlates.Units", "base", '{1="nameplate1",2="nameplate2"}',
		{ "C_NamePlate.GetNamePlates", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Auras.HelpfulOnPlayer", "base", '{1={auraInstanceID=7,sourceUnit="party1"},2={auraInstanceID=9}}',
		{ "C_UnitAuras.GetAuraDataByIndex", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Instance.Info", "base", 'true, "raid"',
		{ "IsInInstance", missing = 'nil, nil', raises = 'nil, nil', secret = 'nil, nil', only = {
			[1] = 'nil, nil', [2] = 'nil, nil' } }, },
	{ "Instance.Details", "base", '{difficultyID=9,instanceID=9002,instanceType="raid",lfgID=55,maxPlayers=40,name="Instance 9002"}',
		{ "GetInstanceInfo", missing = 'nil', raises = 'nil', secret = 'nil', only = {
			[1] = '{difficultyID=9,instanceID=9002,instanceType="raid",lfgID=55,maxPlayers=40}',
			[2] = '{difficultyID=9,instanceID=9002,lfgID=55,maxPlayers=40,name="Instance 9002"}',
			[3] = '{difficultyID=0,instanceID=9002,instanceType="raid",lfgID=55,maxPlayers=40,name="Instance 9002"}',
			[5] = '{difficultyID=9,instanceID=9002,instanceType="raid",lfgID=55,maxPlayers=0,name="Instance 9002"}',
			[8] = 'nil',
			[10] = '{difficultyID=9,instanceID=9002,instanceType="raid",maxPlayers=40,name="Instance 9002"}' } }, },
	{ "Instance.EncounterInProgress", "base", 'false',
		{ "C_InstanceEncounter.IsEncounterInProgress", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Instance.LockoutDone", "base", 'true',
		{ "C_RaidLocks.IsEncounterComplete", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Instance.LockoutId", "base", '77',
		{ "GetNumSavedInstances", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "GetSavedInstanceInfo", missing = 'nil', raises = 'nil', secret = 'nil', only = { [2] = 'nil',
			[5] = 'nil', [14] = 'nil' } },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Instance.AskSaved", "base", 'true',
		{ "RequestRaidInfo", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Instance.DungeonLevels", "base", '55, 60',
		{ "GetLFGDungeonInfo", missing = 'nil', raises = 'nil', secret = 'nil', only = { [4] = 'nil',
			[5] = 'nil' } }, },
	{ "Instance.DungeonInfo", "base", '{instanceID=9002,max=60,min=55,name="Dungeon 55",size=40}',
		{ "GetLFGDungeonInfo", missing = 'nil', raises = 'nil', secret = 'nil', only = {
			[1] = '{instanceID=9002,max=60,min=55,size=40}', [4] = 'nil', [5] = 'nil',
			[13] = '{instanceID=9002,max=60,min=55,name="Dungeon 55"}',
			[23] = '{max=60,min=55,name="Dungeon 55",size=40}' } }, },
	{ "Instance.Name", "base", '"A raid"',
		{ "GetRealZoneText", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.Progress", "base", '{812=2}, {812=true}',
		{ "C_QuestLog.GetNumQuestLogEntries", missing = '{}, {}', raises = '{}, {}', secret = '{}, {}', only = {
			[1] = '{}, {}' } },
		{ "C_QuestLog.GetInfo", missing = '{}, {}', raises = '{}, {}', secret = '{}, {}' },
		{ "C_QuestLog.GetQuestObjectives", missing = '{}, {}', raises = '{}, {}', secret = '{}, {}' },
		{ "*", missing = '{}, {}', raises = '{}, {}', secret = '{}, {}' }, },
	{ "Quests.IsOnQuest", "base", 'true',
		{ "C_QuestLog.IsOnQuest", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.Count", "base", '2, 1',
		{ "C_QuestLog.GetNumQuestLogEntries", missing = 'nil, nil', raises = 'nil, nil', secret = 'nil, nil', only = {
			[1] = 'nil, 1', [2] = '2, nil' } }, },
	{ "Quests.InLog", "base", '{1=812}, true',
		{ "C_QuestLog.GetNumQuestLogEntries", missing = '{}, false', raises = '{}, false', secret = '{}, false',
			only = { [1] = '{}, false' } },
		{ "C_QuestLog.GetInfo", missing = '{}, false', raises = '{}, false', secret = '{}, false' },
		{ "C_QuestLog.GetMaxNumQuestsCanAccept", missing = '{1=812}, true', raises = '{1=812}, true',
			secret = '{1=812}, true' },
		{ "*", missing = '{}, false', raises = '{}, false', secret = '{}, false' }, },
	{ "Quests.Traits", "base", '{elite=true,frequency=0,l=30,repeatable=false,tag=81}',
		{ "C_QuestLog.GetQuestDifficultyLevel", missing = '{elite=true,frequency=0,repeatable=false,tag=81}',
			raises = '{elite=true,frequency=0,repeatable=false,tag=81}',
			secret = '{elite=true,frequency=0,repeatable=false,tag=81}' },
		{ "C_QuestLog.GetQuestTagInfo", missing = '{frequency=0,l=30,repeatable=false}',
			raises = '{frequency=0,l=30,repeatable=false}', secret = '{frequency=0,l=30,repeatable=false}' },
		{ "C_QuestLog.IsRepeatableQuest", missing = '{elite=true,frequency=0,l=30,tag=81}',
			raises = '{elite=true,frequency=0,l=30,tag=81}', secret = '{elite=true,frequency=0,l=30,tag=81}' },
		{ "C_QuestLog.GetLogIndexForQuestID", missing = '{elite=true,l=30,repeatable=false,tag=81}',
			raises = '{elite=true,l=30,repeatable=false,tag=81}',
			secret = '{elite=true,l=30,repeatable=false,tag=81}' },
		{ "C_QuestLog.GetInfo", missing = '{elite=true,l=30,repeatable=false,tag=81}',
			raises = '{elite=true,l=30,repeatable=false,tag=81}',
			secret = '{elite=true,l=30,repeatable=false,tag=81}' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.Title", "base", '"A quest"',
		{ "C_QuestLog.GetTitleForQuestID", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.HasTitle", "base", 'true',
		{ "C_QuestLog.GetTitleForQuestID", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.IsCompleted", "base", 'true',
		{ "C_QuestLog.IsQuestFlaggedCompleted", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.AllCompleted", "base", '{1=812}',
		{ "C_QuestLog.GetAllCompletedQuestIDs", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Quests.RequestLoad", "base", 'true',
		{ "C_QuestLog.RequestLoadQuestByID", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Reputation.Standings", "base", '{69=3000}',
		{ "C_Reputation.GetNumFactions", missing = '{}', raises = '{}', secret = '{}' },
		{ "C_Reputation.GetFactionDataByIndex", missing = '{}', raises = '{}', secret = '{}' },
		{ "*", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Reputation.Reactions", "base", '{69=4}',
		{ "C_Reputation.GetNumFactions", missing = '{}', raises = '{}', secret = '{}' },
		{ "C_Reputation.GetFactionDataByIndex", missing = '{}', raises = '{}', secret = '{}' },
		{ "*", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Reputation.Name", "base", '"A faction"',
		{ "C_Reputation.GetFactionDataByID", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.Best", "base", '9411',
		{ "C_Map.GetBestMapForUnit", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.Position", "open", '0.5, 0.5',
		{ "C_Map.GetPlayerMapPosition", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.WorldSize", "base", '3200, 2133',
		{ "C_Map.GetMapWorldSize", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil',
			[2] = 'nil' } }, },
	{ "Map.ExploredAreas", "base", '{90362=true}',
		{ "CreateVector2D", missing = '{90362=true}', raises = '{90362=true}', secret = '{90362=true}' },
		{ "C_MapExplorationInfo.GetExploredAreaIDsAtPosition", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.ExploredOverlays", "base", '{1001=true}',
		{ "C_MapExplorationInfo.GetExploredMapTextures", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.Info", "base", '{mapID=9411,mapType=3,name="Vale",parent=9410}',
		{ "C_Map.GetMapInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.Children", "base", '{1={mapID=9411,mapType=3,name="Vale",parent=9410}}, 0',
		{ "C_Map.GetMapChildrenInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Map.AreaName", "base", '"Mill"',
		{ "C_Map.GetAreaInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Creature.Class", "base", '"Warrior", "WARRIOR"',
		{ "C_CreatureInfo.GetClassInfo", missing = 'nil, nil', raises = 'nil, nil', secret = 'nil, nil' }, },
	{ "Creature.Race", "base", '"Orc"',
		{ "C_CreatureInfo.GetRaceInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Journal.Tiers", "base", '1',
		{ "EJ_GetNumTiers", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Journal.SelectTier", "base", 'true',
		{ "EJ_SelectTier", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Journal.Instances", "base", '{1={instanceID=9001,journalID=1,name="Deep"}}, 0',
		{ "EJ_GetInstanceByIndex", missing = '{}, 0', raises = '{}, 0', secret = '{}, 0', only = { [1] = '{}, 0',
			[2] = '{1={instanceID=9001,journalID=1}}, 0', [11] = '{}, 1' } }, },
	{ "Journal.Encounters", "base", '{1={encounterID=90011,name="Boss"}}, 0',
		{ "EJ_GetEncounterInfoByIndex", missing = '{}, 0', raises = '{}, 0', secret = '{}, 0', only = {
			[1] = '{}, 0', [7] = '{}, 1' } }, },
	{ "Taxi.MapID", "base", '9414',
		{ "GetTaxiMapID", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Taxi.Nodes", "base", '{23=1}',
		{ "C_TaxiMap.GetAllTaxiNodes", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Taxi.KnownOnMap", "base", '{23=true}',
		{ "C_TaxiMap.GetTaxiNodesForMap", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Professions.List", "base", '{1={max=300,rank=225,skillLine=9171,slot=1}}',
		{ "GetProfessions", missing = '{}', raises = '{}', secret = '{}', only = { [1] = '{}' } },
		{ "GetProfessionInfo", missing = '{}', raises = '{}', secret = '{}', only = { [3] = '{}', [4] = '{}',
			[7] = '{}' } },
		{ "*", missing = '{}', raises = '{}', secret = '{}' }, },
	{ "Professions.RecipeCount", "base", '1',
		{ "C_TradeSkillUI.GetAllRecipeIDs", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Professions.RecipeIDs", "base", '{1=92329}, true',
		{ "C_TradeSkillUI.GetAllRecipeIDs", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Professions.Learned", "base", 'true',
		{ "C_TradeSkillUI.GetRecipeInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Professions.RecipeName", "base", '"Recipe 92329"',
		{ "C_TradeSkillUI.GetRecipeInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Professions.OwnWindow", "base", 'true',
		{ "C_TradeSkillUI.IsTradeSkillReady", missing = 'true', raises = 'false', secret = 'false' },
		{ "C_TradeSkillUI.IsTradeSkillLinked", missing = 'true', raises = 'false', secret = 'false' },
		{ "C_TradeSkillUI.IsTradeSkillGuild", missing = 'true', raises = 'false', secret = 'false' },
		{ "C_TradeSkillUI.IsTradeSkillGuildMember", missing = 'true', raises = 'false', secret = 'false' },
		{ "C_TradeSkillUI.IsNPCCrafting", missing = 'true', raises = 'false', secret = 'false' },
		{ "C_TradeSkillUI.IsDataSourceChanging", missing = 'true', raises = 'false', secret = 'false' },
		{ "*", missing = 'true', raises = 'false', secret = 'false' }, },
	{ "Professions.OpenLine", "base", '9171',
		{ "C_TradeSkillUI.GetBaseProfessionInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Text.Matches", "base", 'true',
		{ "ERR_ZONE_EXPLORED", missing = 'nil', secret = 'nil' }, },
	{ "Text.Captures", "base", '{1="Somewhere"}',
		{ "ERR_ZONE_EXPLORED", missing = 'nil', secret = 'nil' }, },
	{ "Text.MessageName", "base", '"ERR_ZONE_EXPLORED"',
		{ "GetGameMessageInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "PvP.LifetimeHK", "base", '12',
		{ "GetPVPLifetimeStats", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Cinematic.Playing", "base", 'false',
		{ "InCinematic", missing = 'false', raises = 'false', secret = 'false' },
		{ "IsInCinematicScene", missing = 'false', raises = 'false', secret = 'false' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Time.Server", "base", '1767225600',
		{ "GetServerTime", missing = '1767225600', raises = '1767225600', secret = '1767225600' }, },
	{ "Time.Monotonic", "base", '1000',
		{ "GetTime", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Time.Precise", "base", '1000000',
		{ "debugprofilestop", missing = '1000000', raises = '1000000', secret = '1000000' },
		{ "GetTime", missing = '1000000', raises = '1000000', secret = '1000000' },
		{ "*", missing = '0', raises = '0', secret = '0' }, },
	{ "Time.RealmDate", "base", '{day=1,hour=0,minute=0,month=1,year=2026}',
		{ "C_DateAndTime.GetCurrentCalendarTime", missing = '{day=1,month=1,year=2026}',
			raises = '{day=1,month=1,year=2026}', secret = '{day=1,month=1,year=2026}' },
		{ "GetServerTime", missing = '{day=1,hour=0,minute=0,month=1,year=2026}',
			raises = '{day=1,hour=0,minute=0,month=1,year=2026}', secret = '{day=1,hour=0,minute=0,month=1,year=2026}' },
		{ "*", missing = '{day=1,month=1,year=2026}', raises = '{day=1,month=1,year=2026}',
			secret = '{day=1,month=1,year=2026}' }, },
	{ "Sound.Play", "base", 'true, 1',
		{ "PlaySoundFile", missing = 'false', raises = 'false', secret = 'false', only = { [1] = 'false',
			[2] = 'true, nil' } }, },
	{ "Sound.Stop", "base", 'true',
		{ "StopSound", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Chat.Line", "base", 'true',
		{ "DEFAULT_CHAT_FRAME", missing = 'false', secret = 'false' },
		-- the exception to "blocked answers as raises": AddMessage is not protected, so after a refusal heard during
		-- the call the line is already in the chat and print() would show it twice
		{ "DEFAULT_CHAT_FRAME.AddMessage", missing = 'false', raises = 'false', blocked = 'true', secret = 'true' },
		{ "*", missing = 'false', raises = 'false', blocked = 'true', secret = 'false' }, },
	-- M4.10: the newer way to add a chat filter, else the older one
	{ "Chat.AddFilter", "base", 'true',
		{ "ChatFrameUtil.AddMessageEventFilter", missing = 'true', raises = 'false', secret = 'true' },
		{ "ChatFrame_AddMessageEventFilter", missing = 'true', raises = 'true', secret = 'true' },
		{ "*", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Chat.Mute", "base", 'true',
		{ "ChatFrame1", missing = 'true', secret = 'true' }, },
	-- M4.3
	{ "Group.Channel", "base", '"PARTY"',
		{ "IsInGroup", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "IsInRaid", missing = '"PARTY"', raises = '"PARTY"', secret = '"PARTY"' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Group.Channel", "raid", '"RAID"',
		{ "IsInGroup", missing = '"RAID"', raises = '"RAID"', secret = '"RAID"' },
		{ "IsInRaid", missing = '"PARTY"', raises = '"PARTY"', secret = '"PARTY"' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Channel.Join", "base", 'true',
		{ "JoinTemporaryChannel", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Channel.Leave", "base", 'true',
		{ "LeaveChannelByName", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Channel.Number", "base", '2',
		{ "GetChannelName", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } }, },
	{ "Channel.Hide", "base", 'true',
		{ "ChatFrame_RemoveChannel", missing = 'true', raises = 'true', secret = 'true' },
		{ "RemoveChatWindowChannel", missing = 'true', raises = 'true', secret = 'true' },
		{ "ChatFrame1", missing = 'true', secret = 'true' },
		{ "*", missing = 'false', raises = 'false', secret = 'true' }, },
	-- M4.4
	{ "Guild.Size", "base", '1',
		{ "IsInGuild", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "GetNumGuildMembers", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil' } },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Guild.Ask", "base", 'true',
		{ "C_GuildInfo.GuildRoster", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Guild.Member", "base", '"Member-One"',
		{ "GetGuildRosterInfo", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Friends.Size", "base", '1',
		{ "C_FriendList.GetNumFriends", missing = '0', raises = '0', secret = '0' }, },
	{ "Friends.Name", "base", '"Friend-One"',
		{ "C_FriendList.GetFriendInfoByIndex", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Errors.Handler", "base", 'function',
		{ "geterrorhandler", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "Errors.SetHandler", "base", 'true',
		{ "seterrorhandler", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "Auras.Watch", "base", 'true',
		{ "CreateFrame", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "UI.CreateFrame", "base", 'true',
		{ "CreateFrame", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "UI.FrameShown", "base", 'true',
		{ "WorldMapFrame", missing = 'nil', secret = 'nil' },
		{ "WorldMapFrame.IsShown", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "UI.Panel", "base", '"CharacterFrame"',
		{ "GetUIPanel", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "CharacterFrame.IsShown", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "CharacterFrame.GetName", missing = '"?"', raises = '"?"', secret = '"?"' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "UI.Cursor", "base", '10, 20',
		{ "GetCursorPosition", missing = 'nil', raises = 'nil', secret = 'nil', only = { [1] = 'nil',
			[2] = 'nil' } }, },
	{ "UI.AddToCompartment", "base", 'true',
		{ "AddonCompartmentFrame.RegisterAddon", missing = 'false', raises = 'false', secret = 'true' }, },
	{ "UI.RegisterSettingsPanel", "base", 'true',
		{ "Settings.RegisterCanvasLayoutCategory", missing = 'false', raises = 'false', secret = 'true' },
		{ "Settings.RegisterAddOnCategory", missing = 'false', raises = 'false', secret = 'true' },
		{ "*", missing = 'false', raises = 'false', secret = 'true' }, },
	-- M4.9: a frame that does not plainly say "not forbidden" is left alone
	{ "NamePlates.For", "base", 'frame',
		{ "C_NamePlate.GetNamePlateForUnit", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "UI.GameFrame", "base", 'frame',
		{ "TargetFrame", missing = 'nil', secret = 'nil' },
		{ "TargetFrame.IsForbidden", missing = 'nil', raises = 'nil', secret = 'nil' },
		{ "*", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "UI.Part", "base", 'frame',
		{ "TargetFrame.portrait", missing = 'nil', secret = 'nil' },
		{ "TargetFrame.IsForbidden", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "UI.UnitOf", "base", '"target"',
		{ "TargetFrame.unit", missing = 'nil', secret = 'nil' },
		{ "TargetFrame.IsForbidden", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	{ "UI.LevelOf", "base", '1',
		{ "TargetFrame.GetFrameLevel", missing = 'nil', raises = 'nil', secret = 'nil' }, },
	-- without an answer about the fight it is a fight, and the game protects the frame
	{ "UI.MayTouch", "base", 'true',
		{ "InCombatLockdown", missing = 'false', raises = 'false', secret = 'false' },
		{ "TargetFrame.IsProtected", missing = 'true', raises = 'true', secret = 'true' },
		{ "TargetFrame.IsForbidden", missing = 'false', raises = 'false', secret = 'false' },
		{ "*", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "UI.Anchor", "base", 'true',
		{ "TargetFrame.IsForbidden", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "UI.AfterGame", "base", 'true',
		{ "hooksecurefunc", missing = 'false', raises = 'false', secret = 'true' },
		{ "CompactUnitFrame_SetUnit", missing = 'false', raises = 'true', secret = 'true' }, },
	-- plan E (SPEC-04 §10.9.5): a function that is missing, or that the client does not let run, is not a broken text
	{ "Encoding.Pack", "base", '"S0xMTAQA"',
		{ "C_EncodingUtil.CompressString", missing = 'nil, "MISSING"', raises = 'nil, "BAD"', secret = 'nil, "BAD"', blocked = 'nil, "MISSING"' },
		{ "C_EncodingUtil.EncodeBase64", missing = 'nil, "MISSING"', raises = 'nil, "BAD"', secret = 'nil, "BAD"', blocked = 'nil, "MISSING"' }, },
	{ "Encoding.Unpack", "base", '"aaaa"',
		{ "C_EncodingUtil.DecodeBase64", missing = 'nil, "MISSING"', raises = 'nil, "BAD"', secret = 'nil, "BAD"', blocked = 'nil, "MISSING"' },
		{ "C_EncodingUtil.DecompressString", missing = 'nil, "MISSING"', raises = 'nil, "BAD"', secret = 'nil, "BAD"', blocked = 'nil, "MISSING"' }, },
	{ "UI.InLockdown", "base", 'false',
		{ "InCombatLockdown", missing = 'false', raises = 'false', secret = 'false' }, },
	{ "UI.Parent", "base", 'true',
		-- the one answer that is not the old one: the old guard did not look for secrets along a path, and handed a
		-- secret UIParent on (never seen: the client gives addons its UIParent)
		{ "UIParent", missing = 'false', secret = 'false' }, },
}

-- How many results the function at `path` gives while fn runs.
local function resultsOf(fn, path)
	local holder, key = locate(path)
	local raw, original = rawget(holder, key), holder[key]
	if type(original) ~= "function" then return 0 end
	local most = 0
	rawset(holder, key, function(...)
		local n, v = packed(original(...))
		most = math.max(most, n)
		return unpack(v, 1, n)
	end)
	answer(fn)
	rawset(holder, key, raw)
	return most
end

-- A row of CASES: { accessor, world, answer, cases... }; a case is { path, missing =, raises =, secret =, only = },
-- and blocked = only where a refused call does not answer as one that raises.
-- "*" is every path of the row at once, `secret` hides every result, and hiding only the Nth of several gives only[N],
-- or the normal answer. A value path (a frame, a global string) cannot raise or be refused.
local function checkRow(row)
	local id, normal = row[1], row[3]
	local fn = accessor(id)
	local every = {}
	for i = 4, #row do
		if row[i][1] ~= "*" then every[#every + 1] = row[i][1] end
	end
	eq(answer(fn), normal, id)
	for i = 4, #row do
		local case = row[i]
		local path = case[1]
		local paths = path == "*" and every or { path }
		local function check(condition, want)
			eq(under(condition, paths, fn), want, id .. ", " .. path .. " " .. condition)
		end
		check("missing", case.missing)
		check("secret", case.secret)
		if case.raises then
			check("raises", case.raises)
			check("blocked", case.blocked or case.raises)
		end
		if path ~= "*" then
			local n = resultsOf(fn, path)
			for j = 1, n > 1 and n or 0 do check("secret" .. j, case.only and case.only[j] or normal) end
		end
	end
end

describe("the table of cases (L.4)", function()
	before_boot(function() end)

	it("has a row for every function of Compat that calls the client", function()
		local listed = {}
		for _, row in ipairs(CASES) do listed[row[1]] = true end
		local pure = { ["Time.Date"] = true, ["Time.DateTime"] = true, ["Text.Pattern"] = true }
		local missing = {}
		for group, functions in pairs(NS.Compat) do
			if type(functions) == "table" and group ~= "API" then
				for name, fn in pairs(functions) do
					local id = group .. "." .. name
					if type(fn) == "function" and not listed[id] and not pure[id] then missing[#missing + 1] = id end
				end
			end
		end
		table.sort(missing)
		deepEq(missing, {})
	end)

	for _, name in ipairs({ "base", "unnormalized", "forever", "open", "raid" }) do
		it("world " .. name .. ": the same answers, and a refused call answers as one that raises", function()
			world(name)
			for _, row in ipairs(CASES) do
				if row[2] == name then checkRow(row) end
			end
		end)
	end
end)

describe("the API list", function()
	it("lists every path the code calls, each with an accessor", function()
		local listed = {}
		for _, entry in ipairs(NS.Compat.API) do
			truthy(type(entry.id) == "string" and entry.id ~= "", "an id for " .. tostring(entry.path))
			truthy(type(entry.path) == "string" and entry.path ~= "", "a path for " .. entry.id)
			listed[entry.path] = true
		end
		local used = {}
		local files = { "AzerothPrestige/Core/Restrictions.lua" }
		for _, name in ipairs(Mock.loadedFiles) do
			if name:find("^AzerothPrestige/Core/Compat/") then files[#files + 1] = name end
		end
		truthy(#files > 2, "the parts of Core/Compat/ were loaded")
		for _, file in ipairs(files) do
			local source = Mock.ReadSource(file)
			notNil(source, file)
			for _, helper in ipairs({ "first", "call", "Call", "Find", "ask" }) do
				for path in source:gmatch("[^%w_]" .. helper .. "%(%s*\"([%a_][%w_%.]*)\"") do used[path] = true end
			end
		end
		local missing = {}
		for path in pairs(used) do if not listed[path] then missing[#missing + 1] = path end end
		table.sort(missing)
		deepEq(missing, {}, "paths called but not listed in Compat.API")
		truthy(next(used) ~= nil)
	end)

	it("names only APIs of the Forever dump, except the ones marked absent", function()
		if not apiDump then
			log("skipped: the API dump is not next to the repository")
			return
		end
		local wrong = {}
		for _, entry in ipairs(NS.Compat.API) do
			local inDump = apiDump[entry.path] == true
			if inDump == (entry.absent == true) then wrong[#wrong + 1] = entry.path end
		end
		deepEq(wrong, {}, "in the dump but marked absent, or absent but not marked")
	end)

	it("the other modules never call the client directly", function()
		if not apiDump then
			log("skipped: the API dump is not next to the repository")
			return
		end
		-- The Lua library and the two functions every file may use; LibStub is a library, not the client.
		local allowed = { LibStub = true, print = true, date = true, time = true, unpack = true, select = true,
			type = true, pairs = true, ipairs = true, pcall = true, error = true, tostring = true, tonumber = true,
			next = true, rawget = true, rawset = true, setmetatable = true, getmetatable = true, assert = true,
			format = true, string = true, table = true, math = true,
			-- locals the files make from the math library (the client has globals of the same names)
			min = true, max = true, floor = true, ceil = true,
			-- and of the table and math libraries, with `log` as a name of the witness log (Domain/Attestation.lua)
			abs = true, tinsert = true, tremove = true, log = true }
		-- UI/ and the celebration views of Celebrations/ (M3.9) draw with the client's widget API (SPEC-01 §9.7.16);
		-- game data, timers, sounds and the combat lockdown still go through Compat.
		local widgetApi = { CreateFrame = true, CreateFont = true, UIParent = true, UISpecialFrames = true,
			GameTooltip = true, GetPhysicalScreenSize = true, Enum = true, RAID_CLASS_COLORS = true }
		local offenders = {}
		for _, name in ipairs(Mock.loadedFiles) do
			local own = name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/")
			local exempt = name:find("^AzerothPrestige/Core/Compat/") or name == "AzerothPrestige/Core/Init.lua"
				or name:find("^AzerothPrestige/Locales/")
			if own and not exempt then
				local code = Mock.ReadSource(name):gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", "")
					:gsub("\"[^\"\n]*\"", "\"\""):gsub("'[^'\n]*'", "''")
				for pos, word in code:gmatch("()([%a_][%w_]*)") do
					local before = code:sub(pos - 1, pos - 1)
					local field = before == "." or before == ":"   -- a field or a method, not a global
					if not field and apiDump[word] and not allowed[word]
						and not (widgetApi[word] and (name:find("^AzerothPrestige/UI/")
							or name:find("^AzerothPrestige/Celebrations/"))) then
						offenders[#offenders + 1] = name .. ": " .. word
					end
				end
			end
		end
		deepEq(offenders, {}, "game API used outside Core/Compat/")
	end)
end)
