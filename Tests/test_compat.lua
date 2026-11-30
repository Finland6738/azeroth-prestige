-- Core/Compat.lua (M1.4, SPEC-01 §9.7.5): the only door to the game API. Every accessor answers from the client, and a
-- missing, failing or secret-returning API gives nil (or false, or an empty list), never a Lua error and never a secret.

-- Every accessor with arguments that make it read the client: { name, function }.
local function accessors()
	local C = NS.Compat
	return {
		{ "Player.Name", C.Player.Name }, { "Player.Realm", C.Player.Realm }, { "Player.CharKey", C.Player.CharKey },
		{ "Player.GUID", C.Player.GUID }, { "Player.Level", C.Player.Level }, { "Player.MaxLevel", C.Player.MaxLevel },
		{ "Player.ClassID", C.Player.ClassID }, { "Player.Faction", C.Player.Faction },
		{ "Player.IsTrial", C.Player.IsTrial },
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
		{ "Instance.Info", C.Instance.Info },
		{ "Quests.Progress", C.Quests.Progress }, { "Reputation.Standings", C.Reputation.Standings },
		{ "Time.Server", C.Time.Server }, { "Time.Monotonic", C.Time.Monotonic }, { "Time.RealmDate", C.Time.RealmDate },
		{ "Timer.After", function() return C.Timer.After(1, function() end) end },
		{ "Timer.NewTicker", function()
			local h = C.Timer.NewTicker(1, function() end)
			if h then h:Cancel() end
			return h
		end },
		{ "Chat.Line", function() return C.Chat.Line("a line") end },
		{ "Player.RealmName", C.Player.RealmName }, { "Errors.Handler", C.Errors.Handler },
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
		{ "Quests.Traits", function() return C.Quests.Traits(812) end },
		{ "Quests.IsCompleted", function() return C.Quests.IsCompleted(812) end },
		{ "Quests.AllCompleted", C.Quests.AllCompleted },
		{ "Quests.RequestLoad", function() return C.Quests.RequestLoad(812) end },
		{ "Map.Best", C.Map.Best }, { "Map.Position", function() return C.Map.Position(9411) end },
		{ "Map.WorldSize", function() return C.Map.WorldSize(9411) end },
		{ "Map.ExploredAreas", function() return C.Map.ExploredAreas(9411, 0.5, 0.5) end },
		{ "Map.ExploredOverlays", function() return C.Map.ExploredOverlays(9411) end },
		{ "Taxi.MapID", C.Taxi.MapID }, { "Taxi.Nodes", function() return C.Taxi.Nodes(9414) end },
		{ "Taxi.KnownOnMap", function() return C.Taxi.KnownOnMap(9414) end },
		{ "Professions.List", C.Professions.List }, { "Professions.Recipes", C.Professions.Recipes },
		{ "Professions.OwnWindow", C.Professions.OwnWindow }, { "Professions.OpenLine", C.Professions.OpenLine },
		{ "Text.Matches", function() return C.Text.Matches("ERR_ZONE_EXPLORED", "Discovered: Somewhere") end },
		{ "Time.Precise", C.Time.Precise }, { "PvP.LifetimeHK", C.PvP.LifetimeHK },
		-- M3.8
		{ "Unit.Speed", function() return C.Unit.Speed("player") end }, { "Cinematic.Playing", C.Cinematic.Playing },
		{ "UI.Panel", function() return C.UI.Panel("left") end },
		{ "UI.FrameShown", function() return C.UI.FrameShown("WorldMapFrame") end },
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
	local out = {}
	for _, entry in ipairs(NS.Compat.API) do
		if type(NS.Compat.Resolve(entry.path)) == "function" then out[#out + 1] = entry.path end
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

describe("Resolve and Call", function()
	it("resolves a path to the client's value, or nil without an error", function()
		eq(NS.Compat.Resolve("C_ChatInfo.InChatMessagingLockdown"), C_ChatInfo.InChatMessagingLockdown)
		eq(NS.Compat.Resolve("UnitName"), UnitName)
		isNil(NS.Compat.Resolve("C_Nothing.Here"))
		isNil(NS.Compat.Resolve("UnitName.field"))
		isNil(NS.Compat.Resolve(""))
		isNil(NS.Compat.Resolve(nil))
		isNil(NS.Compat.Resolve(42))
	end)

	it("survives a table whose index raises", function()
		C_Trap = setmetatable({}, { __index = function() error("no access") end })
		isNil(NS.Compat.Resolve("C_Trap.Anything"))
		C_Trap = nil
	end)

	it("tells available, missing, error and restricted apart", function()
		local C = NS.Compat
		local state, value = C.Call("GetLocale")
		eq(state, "available")
		eq(value, "enUS")
		eq((C.Call("C_Nothing.Here")), "missing")
		C_Test = { Boom = function() error("broken") end, Hidden = function() return 1, Mock.SECRET, 3 end }
		eq((C.Call("C_Test.Boom")), "error")
		local s, a, b, c = C.Call("C_Test.Hidden")
		eq(s, "restricted")
		eq(a, 1)
		isNil(b, "the secret value is dropped")
		eq(c, 3, "the values after it keep their place")
		C_Test = nil
	end)

	it("keeps nil and false answers and their count", function()
		C_Test = { Many = function() return nil, false, nil end }
		local n = select("#", NS.Compat.Call("C_Test.Many"))
		eq(n, 4, "the state and three values")
		eq(select(3, NS.Compat.Call("C_Test.Many")), false)
		C_Test = nil
	end)

	it("Run guards a function the caller holds", function()
		local s, v = NS.Compat.Run(function(x) return x * 2 end, 21)
		eq(s, "available")
		eq(v, 42)
		eq((NS.Compat.Run(nil)), "missing")
		eq((NS.Compat.Run(function() error("x") end)), "error")
		eq((NS.Compat.Run(function() return Mock.SECRET end)), "restricted")
	end)
end)

describe("secret values", function()
	it("are recognised through issecretvalue and canaccessvalue, read at every call", function()
		local C = NS.Compat
		truthy(C.IsSecret(Mock.SECRET))
		falsy(C.IsSecret("plain"))
		falsy(C.IsSecret(nil))
		falsy(C.Readable(Mock.SECRET))
		truthy(C.Readable(12))
		truthy(C.Readable(nil))
		local original = issecretvalue
		issecretvalue = function() return true end
		truthy(C.IsSecret("plain"), "the client function is looked up on every call")
		issecretvalue = original
		local access = canaccessvalue
		canaccessvalue = function() return false end
		truthy(C.IsSecret(3), "canaccessvalue false also means secret")
		canaccessvalue = access
	end)

	it("a client without the secret API treats nothing as secret", function()
		issecretvalue, canaccessvalue = nil, nil
		falsy(NS.Compat.IsSecret("plain"))
		eq(NS.Compat.Player.Name(), "Testchar")
	end)

	it("a failing issecretvalue counts as a secret", function()
		issecretvalue = function() error("tainted") end
		truthy(NS.Compat.IsSecret("plain"))
		isNil(NS.Compat.Player.Name())
	end)
end)

describe("the accessors", function()
	it("read the player", function()
		local P = NS.Compat.Player
		eq(P.Name(), "Testchar")
		eq(P.Realm(), "TestRealm")
		eq(P.CharKey(), "Testchar-TestRealm")
		eq(P.GUID(), "Player-1-0000A001")
		eq(P.Level(), 60)
		eq(P.MaxLevel(), 60)
		eq(P.ClassID(), 1)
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
		eq(NS.Compat.Player.CharKey(), "Testchar-Ashgrove-Forever")
		UnitName = function() return nil end
		isNil(NS.Compat.Player.CharKey())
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
		deepEq(T0.RealmDate(), { year = 2026, month = 1, day = 1 })
		Mock.clock.realmOffset = -3600
		deepEq(T0.RealmDate(), { year = 2025, month = 12, day = 31 }, "the realm calendar wins")
		C_DateAndTime = nil
		deepEq(T0.RealmDate(), { year = 2026, month = 1, day = 1 }, "the UTC date of the server time otherwise")
	end)

	it("hand out timers, or nil without C_Timer", function()
		local ran = 0
		local h = NS.Compat.Timer.After(1, function() ran = ran + 1 end)
		notNil(h)
		Mock.Advance(1.2)
		eq(ran, 1)
		local t = NS.Compat.Timer.NewTicker(1, function() ran = ran + 1 end)
		Mock.Advance(2.05)
		eq(ran, 3)
		t:Cancel()
		eq(type(h), "userdata", "WoW Forever hands out a userdata (seen in game): it is a handle too")
		truthy(NS.Compat.Timer.Cancel(t))
		falsy(NS.Compat.Timer.Cancel(nil))
		falsy(NS.Compat.Timer.Cancel({}), "a handle without Cancel does not raise")
		local h2 = NS.Compat.Timer.After(1, function() ran = ran + 100 end)
		truthy(NS.Compat.Timer.Cancel(h2))
		Mock.Advance(2)
		eq(ran, 3, "a cancelled timer does not run")
		C_Timer = nil
		isNil(NS.Compat.Timer.After(1, function() end))
		isNil(NS.Compat.Timer.NewTicker(1, function() end))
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
		deepEq(C.Professions.Recipes(), {}, "the window is closed")
		Mock.recipes.open = true
		deepEq(C.Professions.Recipes(), { [92329] = { learned = true }, [97187] = { learned = false } })
		eq(select(2, C.Professions.Recipes()), false, "the whole list was read")
		local info = C_TradeSkillUI.GetRecipeInfo
		C_TradeSkillUI.GetRecipeInfo = function(id) if id == 92329 then return Mock.SECRET end return info(id) end
		deepEq({ C.Professions.Recipes() }, { { [97187] = { learned = false } }, true }, "a hidden entry is told")
		C_TradeSkillUI.GetRecipeInfo = info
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
		isNil(C.Player.CharKey())
		isNil(C.Player.Level())
		isNil(C.Player.IsTrial())
		eq(C.Player.MaxLevel(), 60, "the level cap of Forever when the client does not say")
		isNil(C.Instance.Info())
		deepEq(C.Auras.HelpfulOnPlayer(), {})
		deepEq(C.NamePlates.Units(), {})
		isNil(C.Timer.After(1, function() end))
	end)

	it("with every API raising", function()
		busy()
		for _, path in ipairs(functionPaths()) do
			local holder, key = path:match("^(.-)%.([^.]+)$")
			if holder then NS.Compat.Resolve(holder)[key] = function() error("broken") end
			else _G[path] = function() error("broken") end end
		end
		callAll()
	end)

	it("with every API missing", function()
		busy()
		for _, path in ipairs(functionPaths()) do
			local holder, key = path:match("^(.-)%.([^.]+)$")
			if holder then NS.Compat.Resolve(holder)[key] = nil else _G[path] = nil end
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
		for _, file in ipairs({ "AzerothPrestige/Core/Compat.lua", "AzerothPrestige/Core/Restrictions.lua" }) do
			local source = Mock.ReadSource(file)
			notNil(source, file)
			for _, helper in ipairs({ "first", "call", "Call", "Resolve", "ask" }) do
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
			min = true, max = true, floor = true, ceil = true }
		-- UI/ and the celebration views of Celebrations/ (M3.9) draw with the client's widget API (SPEC-01 §9.7.16);
		-- game data, timers, sounds and the combat lockdown still go through Compat.
		local widgetApi = { CreateFrame = true, CreateFont = true, UIParent = true, UISpecialFrames = true,
			GameTooltip = true, GetPhysicalScreenSize = true, Enum = true, RAID_CLASS_COLORS = true }
		local offenders = {}
		for _, name in ipairs(Mock.loadedFiles) do
			local own = name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/")
			local exempt = name == "AzerothPrestige/Core/Compat.lua" or name == "AzerothPrestige/Core/Init.lua"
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
		deepEq(offenders, {}, "game API used outside Core/Compat.lua")
	end)
end)
