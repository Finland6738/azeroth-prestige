-- Adapted from Azeroth Accord (Tests/test_mock.lua), same owner, GPL-3.0 (ADR 0013).
-- Tests of the mock client and of the assertion library themselves: they pin the behaviour later tests rely on.

-- These tests count the timers of one module, so no tracker and no import of the first start runs beside it.
before_boot(function(M)
	M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
end)

describe("the assertion library", function()
	it("fails with the expected and the actual value", function()
		contains(raises(function() eq(1, 2) end), "expected 2, got 1")
		contains(raises(function() eq(1, 2, "the count") end), "the count: expected 2")
		contains(raises(function() deepEq({ a = { 1 } }, { a = { 2 } }) end), "expected {a={")
		contains(raises(function() truthy(false) end), "expected a true value")
		contains(raises(function() falsy(1) end), "expected a false value")
		contains(raises(function() isNil(1) end), "expected nil")
		contains(raises(function() notNil(nil) end), "got nil")
		contains(raises(function() contains({ "a" }, "b") end), "to contain")
		contains(raises(function() matches("abc", "%d") end), "to match")
		contains(raises(function() near(1, 2) end), "+/-")
		contains(raises(function() raises(function() end) end), "expected an error")
		contains(raises(function() fail("on purpose") end), "on purpose")
	end)

	it("compares tables by content, including cycles", function()
		local a, b = {}, {}
		a.self, b.self = a, b
		deepEq(a, b)
		raises(function() deepEq({ 1 }, { 1, 2 }) end)
		raises(function() deepEq({ 1, 2 }, { 1 }) end)
	end)
end)

describe("clock and timers", function()
	it("time moves only through Mock.Advance", function()
		local t0, s0 = GetTime(), GetServerTime()
		eq(GetTime(), t0)
		Mock.Advance(2.5)
		near(GetTime() - t0, 2.5, 1e-6)
		eq(GetServerTime() - s0, 2)
	end)

	it("date and time are UTC and follow the fake epoch", function()
		eq(date("%Y-%m-%d %H:%M:%S", GetServerTime()), "2026-01-01 00:00:00")
		eq(time({ year = 2026, month = 1, day = 2, hour = 0 }), GetServerTime() + 86400)
		eq(time(), GetServerTime())
	end)

	it("the realm calendar follows the server time and the realm's offset", function()
		local t = C_DateAndTime.GetCurrentCalendarTime()
		deepEq(t, { year = 2026, month = 1, monthDay = 1, weekday = 5, hour = 0, minute = 0 })   -- a Thursday
		Mock.clock.realmOffset = -3600
		eq(C_DateAndTime.GetCurrentCalendarTime().monthDay, 31)
		eq(C_DateAndTime.GetCurrentCalendarTime().hour, 23)
	end)

	it("C_Timer.After fires once, in order, after its delay", function()
		local log = {}
		C_Timer.After(2, function() log[#log + 1] = "b" end)
		C_Timer.After(1, function() log[#log + 1] = "a" end)
		Mock.Advance(0.5)
		deepEq(log, {})
		Mock.Advance(1)
		deepEq(log, { "a" })
		Mock.Advance(5)
		deepEq(log, { "a", "b" })
	end)

	it("a ticker repeats, stops after its iterations and can be cancelled", function()
		local n, m = 0, 0
		Mock.Advance(2)   -- azeroth-lib's Client looks again for a second after the loading screen
		local own = Mock.PendingTimers()
		C_Timer.NewTicker(1, function() n = n + 1 end, 3)
		local ticker = C_Timer.NewTicker(1, function() m = m + 1 end)
		Mock.Advance(10)
		eq(n, 3)
		eq(m, 10)
		ticker:Cancel()
		Mock.Advance(5)
		eq(m, 10)
		truthy(ticker:IsCancelled())
		eq(Mock.PendingTimers(), own)
	end)

	it("NewTimer and NewTicker hand out a userdata with Cancel, like WoW Forever, not a table", function()
		local ran = 0
		local timer = C_Timer.NewTimer(1, function() ran = ran + 1 end)
		local ticker = C_Timer.NewTicker(1, function() end)
		eq(type(timer), "userdata")
		eq(type(ticker), "userdata")
		contains(tostring(timer), "LuaFunctionContainer")
		timer:Cancel()
		ticker:Cancel()
		truthy(timer:IsCancelled())
		Mock.Advance(2)
		eq(ran, 0)
	end)

	it("format stops %d and %i at 32 bits, like the client", function()
		eq(("%d"):format(2147483647), "2147483647")
		eq(format("%d %s", -2147483648, "x"), "-2147483648 x")
		eq(("%.0f %s"):format(4294967290, "ok"), "4294967290 ok", "%f and %s take any number")
		local ok, err = pcall(string.format, "END %d %d", 5, 3703090849)
		falsy(ok)
		contains(err, "integer overflow attempting to store 3703090849")
		falsy((pcall(function() return ("%i"):format(-2147483649) end)))
		eq(("100%% %d"):format(7), "100% 7", "an escaped %% takes no argument")
	end)

	it("a timer created inside a callback waits for a later frame", function()
		local log = {}
		C_Timer.After(0, function()
			log[#log + 1] = "outer"
			C_Timer.After(0, function() log[#log + 1] = "inner" end)
		end)
		Mock.Advance(0.1)
		deepEq(log, { "outer" })
		Mock.Advance(0.1)
		deepEq(log, { "outer", "inner" })
	end)

	it("a reload forgets the timers", function()
		local ran = false
		local own = Mock.PendingTimers()   -- of a client that has just started (azeroth-lib's Client)
		C_Timer.After(1, function() ran = true end)
		Mock.Reload()
		eq(Mock.PendingTimers(), own)
		Mock.Advance(2)
		falsy(ran)
	end)

	it("runs OnUpdate of visible frames with the elapsed time", function()
		local total, frames = 0, 0
		local f = CreateFrame("Frame")
		f:SetScript("OnUpdate", function(_, elapsed) total = total + elapsed; frames = frames + 1 end)
		Mock.Advance(1)
		near(total, 1, 1e-6)
		eq(frames, 10)
		f:Hide()
		Mock.Advance(1)
		eq(frames, 10)
	end)
end)

describe("frames and events", function()
	it("delivers events to registered frames only", function()
		local got = {}
		local a, b = CreateFrame("Frame"), CreateFrame("Frame")
		a:RegisterEvent("GROUP_ROSTER_UPDATE")
		a:SetScript("OnEvent", function(_, event, ...) got[#got + 1] = { event, ... } end)
		b:SetScript("OnEvent", function() got[#got + 1] = "b" end)
		Mock.Fire("GROUP_ROSTER_UPDATE", 1, 2)
		deepEq(got, { { "GROUP_ROSTER_UPDATE", 1, 2 } })
		a:UnregisterEvent("GROUP_ROSTER_UPDATE")
		Mock.Fire("GROUP_ROSTER_UPDATE")
		eq(#got, 1)
	end)

	it("keeps a record of the events fired since the last boot", function()
		Mock.Reload()
		local entered
		for _, e in ipairs(Mock.fired) do
			if e[1] == "PLAYER_ENTERING_WORLD" then entered = e end
		end
		deepEq(entered, { "PLAYER_ENTERING_WORLD", false, true })
		eq(Mock.fired[1][1], "ADDON_LOADED")
	end)

	it("rejects event names the Forever client does not have (when the API dump is present)", function()
		if not Mock.validEvents then return T.log("skipped: no API dump") end
		raises(function() CreateFrame("Frame"):RegisterEvent("NOT_A_REAL_EVENT") end, "unknown event")
		raises(function() Mock.Fire("NOT_A_REAL_EVENT") end, "not an event")
	end)

	it("catches errors in handlers like the client does and reports them to the test", function()
		local f = CreateFrame("Frame")
		f:RegisterEvent("PLAYER_LOGIN")
		f:SetScript("OnEvent", function() error("boom") end)
		Mock.Fire("PLAYER_LOGIN")
		eq(#Mock.errors, 1)
		contains(Mock.errors[1].message, "boom")
		Mock.ClearErrors()
	end)

	it("gives the client's xpcall, which forwards arguments (AceAddon needs it)", function()
		local ok, sum = xpcall(function(a, b) return a + b end, geterrorhandler(), 2, 3)
		truthy(ok)
		eq(sum, 5)
	end)

	it("Show and Hide run OnShow and OnHide; visibility follows the parent", function()
		local log = {}
		local parent = CreateFrame("Frame")
		local child = CreateFrame("Frame", nil, parent)
		child:SetScript("OnHide", function() log[#log + 1] = "hide" end)
		truthy(child:IsVisible())
		parent:Hide()
		falsy(child:IsVisible())
		truthy(child:IsShown())
		deepEq(log, { "hide" }, "a shown child runs its OnHide when its parent hides, as in the client")
		child:Hide()
		eq(#log, 2)
		parent:Show()
		child:Show()
		child:SetParent(CreateFrame("Frame"))
		deepEq({ parent:GetNumChildren() }, { 0 }, "SetParent moves the child between the parents' lists")
	end)

	it("an unknown widget method is nil, so calling it fails loudly", function()
		raises(function() CreateFrame("Frame"):NoSuchMethod() end, "NoSuchMethod")
	end)

	it("runs a slash command registered through AceConsole", function()
		falsy(Mock.Slash("/nothing"))
		truthy(Mock.Slash("/azp help"))
	end)
end)

describe("addon messages", function()
	local R

	it("records accepted sends and returns Success", function()
		R = Enum.SendAddonMessageResult
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "hello", "GUILD"), R.GeneralError, "not in a guild")
		Mock.player.guild = "G"
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "hello", "GUILD"), R.Success)
		eq(#Mock.chat.sent, 1)
		eq(Mock.chat.sent[1].message, "hello")
	end)

	it("needs a group for PARTY and RAID", function()
		R = Enum.SendAddonMessageResult
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "PARTY"), R.NotInGroup)
		Mock.group.Set{ members = { {} } }
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "PARTY"), R.Success)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "RAID"), R.NotInGroup)
		Mock.group.Set{ raid = true, members = { {} } }
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "RAID"), R.Success)
	end)

	it("answers AddOnMessageLockdown during a chat lockdown, and records the attempt only", function()
		R = Enum.SendAddonMessageResult
		eq(R.AddOnMessageLockdown, 11)
		Mock.player.guild = "G"
		Mock.chat.lockdown = true
		truthy(C_ChatInfo.InChatMessagingLockdown())
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "GUILD"), R.AddOnMessageLockdown)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "WHISPER", "Other-Realm"), R.AddOnMessageLockdown)
		eq(#Mock.chat.sent, 0)
		eq(#Mock.chat.attempts, 2)
		Mock.chat.lockdown = false
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "GUILD"), R.Success)
	end)

	it("a trial account cannot send", function()
		Mock.player.guild, Mock.player.trial = "G", true
		truthy(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted())
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "GUILD"), Enum.SendAddonMessageResult.AddOnMessageLockdown)
		eq(#Mock.chat.sent, 0)
	end)

	it("throttles each prefix: a burst of 10, then one a second; whispers outside instances are exempt", function()
		R = Enum.SendAddonMessageResult
		Mock.player.guild = "G"
		local function send(prefix, chatType, target)
			return C_ChatInfo.SendAddonMessage(prefix, "x", chatType or "GUILD", target)
		end
		for i = 1, 10 do eq(send("AzPrA"), R.Success, "message " .. i) end
		eq(send("AzPrA"), R.AddonMessageThrottle)
		eq(send("AzPrB"), R.Success, "another prefix has its own bucket")
		Mock.Advance(1)
		eq(send("AzPrA"), R.Success)
		eq(send("AzPrA"), R.AddonMessageThrottle)
		eq(send("AzPrA", "WHISPER", "Other-Realm"), R.Success)
		Mock.SetInstance("party")
		eq(send("AzPrA", "WHISPER", "Other-Realm"), R.AddonMessageThrottle)
		Mock.Advance(60)
		for _ = 1, 10 do eq(send("AzPrA"), R.Success) end
		eq(send("AzPrA"), R.AddonMessageThrottle, "no more than a burst is saved up")
		Mock.chat.throttle = false
		eq(send("AzPrA"), R.Success)
	end)

	it("gives forced and queued results", function()
		R = Enum.SendAddonMessageResult
		Mock.player.guild = "G"
		Mock.chat.QueueResults(R.ChannelThrottle)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "GUILD"), R.ChannelThrottle)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "GUILD"), R.Success)
		Mock.chat.forceResult = R.TargetOffline
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "GUILD"), R.TargetOffline)
		eq(#Mock.chat.sent, 1)
		eq(#Mock.chat.attempts, 3)
		Mock.chat.ClearSent()
		eq(#Mock.chat.attempts, 0)
	end)

	it("checks the arguments: prefix, length, NUL, chat type, channel", function()
		R = Enum.SendAddonMessageResult
		Mock.player.guild = "G"
		eq(C_ChatInfo.SendAddonMessage("", "x", "GUILD"), R.InvalidPrefix)
		eq(C_ChatInfo.SendAddonMessage(string.rep("p", 17), "x", "GUILD"), R.InvalidPrefix)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", string.rep("x", 255), "GUILD"), R.Success)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", string.rep("x", 256), "GUILD"), R.InvalidMessage)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "a\0b", "GUILD"), R.InvalidMessage)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "NOPE"), R.InvalidChatType)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "WHISPER"), R.InvalidChatType)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "CHANNEL", 5), R.InvalidChannel)
		local id = Mock.chat.AddChannel("AzPrTestChannel")
		eq(GetChannelName("azprtestchannel"), id)
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "CHANNEL", id), R.Success)
		Mock.chat.channelsRejectAddon = true
		eq(C_ChatInfo.SendAddonMessage("AzPrTest", "x", "CHANNEL", id), R.InvalidChannel)
	end)

	it("CHAT_MSG_ADDON reaches handlers only for registered prefixes, which a reload forgets", function()
		local got = {}
		local f = CreateFrame("Frame")
		f:RegisterEvent("CHAT_MSG_ADDON")
		f:SetScript("OnEvent", function(_, _, prefix, text, channel, sender) got[#got + 1] = { prefix, text, channel, sender } end)
		falsy(Mock.chat.Receive("AzPrMock", "hi", "WHISPER", "Other-Realm"))
		eq(C_ChatInfo.RegisterAddonMessagePrefix("AzPrMock"), Enum.RegisterAddonMessagePrefixResult.Success)
		eq(C_ChatInfo.RegisterAddonMessagePrefix("AzPrMock"), Enum.RegisterAddonMessagePrefixResult.DuplicatePrefix)
		truthy(Mock.chat.Receive("AzPrMock", "hi", "WHISPER", "Other-Realm"))
		deepEq(got, { { "AzPrMock", "hi", "WHISPER", "Other-Realm" } })
		Mock.Reload()
		falsy(C_ChatInfo.IsAddonMessagePrefixRegistered("AzPrMock"))
	end)
end)

describe("the group", function()
	it("is empty by default", function()
		falsy(IsInGroup())
		falsy(IsInRaid())
		eq(GetNumGroupMembers(), 0)
		falsy(UnitExists("party1"))
		falsy(UnitInParty("player"))
		isNil(UnitName("party1"))
		eq(UnitLevel("party1"), 0)
	end)

	it("answers for the members of a party, with their levels and -1 for one far above", function()
		local seen = 0
		local f = CreateFrame("Frame")
		f:RegisterEvent("GROUP_ROSTER_UPDATE")
		f:SetScript("OnEvent", function() seen = seen + 1 end)
		Mock.group.Set{ members = {
			{ name = "Low", level = 20 },
			{ name = "High", level = -1, class = "MAGE", connected = false, combat = true },
		} }
		eq(seen, 1)
		truthy(IsInGroup())
		falsy(IsInRaid())
		eq(GetNumGroupMembers(), 3)
		eq(GetNumSubgroupMembers(), 2)
		eq(UnitLevel("party1"), 20)
		eq(UnitLevel("party2"), -1)
		eq(UnitLevel("player"), 60)
		eq(UnitName("party1"), "Low")
		eq(select(2, UnitClass("party2")), "MAGE")
		matches(UnitGUID("party1"), "^Player%-")
		truthy(UnitExists("party2"))
		falsy(UnitExists("party3"))
		truthy(UnitIsPlayer("party1"))
		truthy(UnitInParty("party1"))
		falsy(UnitInRaid("party1"))
		falsy(UnitIsConnected("party2"))
		truthy(UnitAffectingCombat("party2"))
		falsy(UnitAffectingCombat("party1"))
		truthy(UnitIsUnit("party1", "party1"))
		falsy(UnitIsUnit("party1", "party2"))
		falsy(UnitIsUnit("party1", "player"))
		truthy(UnitIsUnit("player", "player"))
		Mock.group.Leave()
		falsy(IsInGroup())
		eq(seen, 2)
	end)

	it("changes a level with UNIT_LEVEL", function()
		Mock.group.Set{ members = { { level = 30 } } }
		local unit
		local f = CreateFrame("Frame")
		f:RegisterEvent("UNIT_LEVEL")
		f:SetScript("OnEvent", function(_, _, token) unit = token end)
		Mock.group.SetLevel(1, 31)
		eq(unit, "party1")
		eq(UnitLevel("party1"), 31)
	end)

	it("gives raid tokens, with the player last", function()
		Mock.group.Set{ raid = true, members = { { name = "A", level = 50, subgroup = 2 }, { name = "B", level = -1 } } }
		truthy(IsInRaid())
		eq(UnitName("raid3"), "Testchar")
		eq(UnitLevel("raid3"), 60)
		truthy(UnitIsUnit("raid3", "player"))
		truthy(UnitInRaid("raid1"))
		isNil(UnitName("party1"))
		eq(GetNumSubgroupMembers(), 1)
		eq((GetRaidRosterInfo(1)), "A")
		eq(select(4, GetRaidRosterInfo(2)), -1)
		eq((GetRaidRosterInfo(3)), "Testchar")
		isNil(GetRaidRosterInfo(4))
	end)

	it("hides names, GUIDs and levels as secret values", function()
		Mock.group.Set{ members = { { name = "Hidden", level = 55 }, { level = Mock.SECRET } } }
		truthy(issecretvalue(UnitLevel("party2")))
		falsy(issecretvalue(UnitLevel("party1")))
		Mock.group.secretGUIDs, Mock.group.secretLevels = true, true
		truthy(issecretvalue(UnitGUID("party1")))
		truthy(issecretvalue((UnitName("party1"))))
		truthy(issecretvalue(UnitLevel("party1")))
		eq(type(UnitLevel("party1")), "number", "type() answers the hidden type")
		falsy(issecretvalue(UnitLevel("player")))
		raises(function() return UnitLevel("party1") >= 50 end)
		Mock.Reload()
		truthy(issecretvalue(UnitLevel("party2")), "a secret stays secret through a reload")
	end)

	it("knows guild mates and the leader", function()
		Mock.player.guild = "G"
		Mock.group.Set{ members = { { inGuild = true }, { inGuild = false } } }
		truthy(UnitIsInMyGuild("party1"))
		falsy(UnitIsInMyGuild("party2"))
		truthy(UnitIsGroupLeader("player"))
		Mock.group.notLeader = true
		falsy(UnitIsGroupLeader("player"))
		C_PartyInfo.InviteUnit("Newbie")
		deepEq(Mock.group.invites, { "Newbie" })
	end)
end)

describe("the client", function()
	it("identifies the player, the realm and the project", function()
		eq(UnitName("player"), "Testchar")
		eq(GetRealmName(), "Test Realm")
		eq(GetNormalizedRealmName(), "TestRealm")
		deepEq({ UnitFullName("player") }, { "Testchar", "TestRealm" })
		eq(UnitFactionGroup("player"), "Horde")
		eq(UnitLevel("player"), 60)
		eq(select(3, UnitClass("player")), 1)
		eq(GetLocale(), "enUS")
		eq(WOW_PROJECT_ID, WOW_PROJECT_CAMELOT)
		eq(select(4, GetBuildInfo()), 16001)
		eq(C_AddOns.GetAddOnMetadata("AzerothPrestige", "Title"), "Azeroth Prestige")
		eq(C_CreatureInfo.GetClassInfo(8).classFile, "MAGE")
		eq(GetNumClasses(), 13)
	end)

	it("takes a normalized realm name without spaces, hyphens or apostrophes", function()
		Mock.player.realm = "Zul'jin - Two Words"
		eq(GetNormalizedRealmName(), "ZuljinTwoWords")
	end)

	it("reports a Hardcore realm and trial accounts", function()
		falsy(C_GameRules.IsHardcoreActive())
		falsy(IsTrialAccount())
		falsy(IsVeteranTrialAccount())
		falsy(IsRestrictedAccount())
		Mock.player.realmType, Mock.player.trial = "hardcore", true
		truthy(C_GameRules.IsHardcoreActive())
		truthy(IsTrialAccount())
		truthy(IsRestrictedAccount())
		Mock.player.trial, Mock.player.veteranTrial = false, true
		truthy(IsVeteranTrialAccount())
		truthy(IsRestrictedAccount())
	end)

	it("moves into an instance and out, with the loading screen and zone events", function()
		local events = {}
		local f = CreateFrame("Frame")
		f:RegisterEvent("PLAYER_ENTERING_WORLD")
		f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
		f:SetScript("OnEvent", function(_, event) events[#events + 1] = event end)
		deepEq({ IsInInstance() }, { false, "none" })
		Mock.SetInstance("raid")
		deepEq({ IsInInstance() }, { true, "raid" })
		Mock.SetInstance(nil)
		falsy(IsInInstance())
		eq(#events, 4)
	end)

	it("print goes to Mock.output, not to the console", function()
		print("a", 1)
		DEFAULT_CHAT_FRAME:AddMessage("|cffff0000red|r text")
		deepEq(Mock.output, { "a 1", "|cffff0000red|r text" })
		deepEq(Mock.PlainOutput(), { "a 1", "red text" })
		Mock.ClearOutput()
		eq(#Mock.output, 0)
	end)

	it("Ambiguate follows the client's contexts", function()
		eq(Ambiguate("Bob-TestRealm", "none"), "Bob")
		eq(Ambiguate("Bob-OtherRealm", "none"), "Bob-OtherRealm")
		eq(Ambiguate("Bob-OtherRealm", "short"), "Bob")
		eq(Ambiguate("Bob", "all"), "Bob")
	end)

	it("provides the helpers addons expect, and no math.randomseed (as on Forever)", function()
		isNil(math.randomseed)
		deepEq({ strsplit(",", "a,b,,c") }, { "a", "b", "", "c" })
		deepEq({ strsplit(" ", "a b c", 2) }, { "a", "b c" })
		eq(strtrim("  x  "), "x")
		eq(strjoin("-", 1, 2, 3), "1-2-3")
		eq(strlenutf8("h\195\169llo"), 5)
		-- the bit library of WoW Forever (seen in game on 2026-11-29): unsigned results, no ror, rol nor tobit
		eq(bit.bxor(0xFF, 0x0F), 0xF0)
		eq(bit.band(0xFFFFFFFF, 0xFF), 0xFF)
		eq(bit.bxor(4294967295, 1), 4294967294)
		eq(bit.band(3000000000, 2147483648), 2147483648)
		eq(bit.lshift(1, 31), 2147483648)
		eq(bit.rshift(-1, 28), 15)
		eq(bit.bnot(0), 4294967295)
		isNil(bit.ror)
		isNil(bit.rol)
		isNil(bit.tobit)
		-- the LuaBitOp library another client may have: signed results, with ror and rol
		Mock.LuaBitOp()
		eq(bit.lshift(1, 31), -2147483648)
		eq(bit.bnot(0), -1)
		eq(bit.ror(1, 1), -2147483648)
		eq(bit.tobit(4294967295), -1)
		local t = { 1, 2, 3 }
		wipe(t)
		eq(#t, 0)
	end)

	it("wraps a hooked function and remembers the wrapper", function()
		local log = {}
		local t = { f = function(x) log[#log + 1] = "f" .. x return x end }
		hooksecurefunc(t, "f", function(x) log[#log + 1] = "hook" .. x end)
		eq(t.f(1), 1)
		deepEq(log, { "f1", "hook1" })
		truthy(Mock.secureHooks[t.f])
	end)
end)

describe("the frames the game protects (M4.9)", function()
	local function refused(fn)
		local before = #Mock.protected.violations
		local ok, err = pcall(fn)
		falsy(ok)
		contains(tostring(err), "ADDON_ACTION_BLOCKED")
		eq(#Mock.protected.violations, before + 1)
		eq(#Mock.errors, 1, "a swallowed error still fails the test")
		Mock.ClearErrors()
	end

	it("refuse every call that touches them in combat, and take it out of combat", function()
		Mock.gameFrames.Group{ party = 1 }
		local frame = CompactPartyFrameMember1
		local child, free = CreateFrame("Frame", nil, frame), CreateFrame("Frame")
		child:SetSize(10, 10)
		free:SetPoint("TOP", child, "TOP")
		Mock.SetCombat(true)
		refused(function() frame:Hide() end)
		refused(function() child:SetSize(20, 20) end)
		refused(function() child:SetPoint("TOP") end)
		refused(function() free:SetAlpha(0.5) end)
		refused(function() CreateFrame("Frame", nil, frame) end)
		refused(function() CreateFrame("Frame"):SetPoint("TOP", frame, "TOP") end)
		refused(function() CreateFrame("Frame"):SetParent(child) end)
		child:CreateTexture():SetTexture(nil)   -- a texture of ours is not a frame
		CreateFrame("Frame"):SetPoint("CENTER", UIParent, "CENTER")
		Mock.SetCombat(false)
		child:SetSize(20, 20)
		eq(#Mock.errors, 0)
	end)

	it("count a field written on them as an error, and keep those the game writes", function()
		Mock.gameFrames.Group{ party = 2 }
		Mock.gameFrames.Give({ "party1" }, "CompactPartyFrameMember")
		eq(CompactPartyFrameMember1.unit, "party1")
		isNil(CompactPartyFrameMember2.unit)
		CompactPartyFrameMember1.badge = true
		eq(#Mock.errors, 1)
		contains(Mock.errors[1].message, "badge")
		Mock.ClearErrors()
	end)
end)

describe("the party frames and the chat filters (M4.10)", function()
	it("build the party frames with portraits, protected and built once", function()
		Mock.gameFrames.Party()
		Mock.gameFrames.Party()
		truthy(PartyFrame.MemberFrame4.Portrait)
		isNil(PartyFrame.MemberFrame5)
		truthy(PartyFrame.MemberFrame1._protected)
		Mock.gameFrames.Party("global")
		truthy(PartyMemberFrame1Portrait)
	end)

	it("replace every argument with those a filter gives back, and stop at a true", function()
		local F = Mock.chatFilters
		F.Add("CHAT_MSG_SAY", function(_, event, a, b) return false, a .. "!" end)
		local out = F.Show("CHAT_MSG_SAY", "hi", "Jaina", 3)
		eq(out.n, 1, "what is not given back is lost")
		eq(out[1], "hi!")
		F.Add("CHAT_MSG_YELL", function() return true end)
		F.Add("CHAT_MSG_YELL", function() error("never reached") end)
		isNil(F.Show("CHAT_MSG_YELL", "hi"))
		eq(F.Show("CHAT_MSG_GUILD", "hi", nil).n, 2, "no filter: as it came")
		local again = function() end
		F.Add("CHAT_MSG_GUILD", again)
		F.Add("CHAT_MSG_GUILD", again)
		eq(#F.list.CHAT_MSG_GUILD, 1)
		eq(ChatFrame_AddMessageEventFilter, F.Add)
		eq(ChatFrameUtil.AddMessageEventFilter, F.Add)
	end)
end)

describe("nameplates and auras", function()
	it("give a plate to another unit, and let nobody read a forbidden one", function()
		Mock.nameplates.Set{ { player = true, name = "A" }, { player = true, name = "B" } }
		local one, two = C_NamePlate.GetNamePlateForUnit("nameplate1"), C_NamePlate.GetNamePlateForUnit("nameplate2")
		Mock.nameplates.Remove(1)
		isNil(C_NamePlate.GetNamePlateForUnit("nameplate1"))
		falsy(UnitExists("nameplate1"))
		eq(#C_NamePlate.GetNamePlates(), 1)
		Mock.nameplates.Remove(2)
		Mock.nameplates.Add(1, { player = true, name = "C" }, 2)
		eq(C_NamePlate.GetNamePlateForUnit("nameplate1"), two)
		eq(UnitName("nameplate1"), "C")
		Mock.nameplates.Add(2, { forbidden = true, handed = true })
		local plate = C_NamePlate.GetNamePlateForUnit("nameplate2")
		eq(plate, one)
		truthy(plate:IsForbidden())
		falsy(pcall(function() return plate:GetFrameLevel() end))
		Mock.nameplates.Add(2, { name = "D" })
		eq(one:GetFrameLevel(), 1)
	end)

	it("hand out the plates that are not forbidden, with their unit tokens", function()
		eq(#C_NamePlate.GetNamePlates(), 0)
		Mock.nameplates.Set{ { level = 60, player = true, target = "player" }, { level = 3, forbidden = true } }
		local plates = C_NamePlate.GetNamePlates()
		eq(#plates, 1)
		eq(plates[1].namePlateUnitToken, "nameplate1")
		eq(#C_NamePlate.GetNamePlates(true), 2)
		eq(C_NamePlate.GetNamePlateForUnit("nameplate1"), plates[1])
		isNil(C_NamePlate.GetNamePlateForUnit("nameplate2"))
		truthy(C_NamePlate.GetNamePlateForUnit("nameplate2", true):IsForbidden())
		eq(Mock.fired[#Mock.fired][1], "NAME_PLATE_UNIT_ADDED")
	end)

	it("answer the unit functions for plate tokens and their targets", function()
		Mock.nameplates.Set{ { level = 58, player = true, target = "player" }, { level = 12 } }
		truthy(UnitExists("nameplate1"))
		falsy(UnitExists("nameplate3"))
		eq(UnitLevel("nameplate2"), 12)
		truthy(UnitIsPlayer("nameplate1"))
		falsy(UnitIsPlayer("nameplate2"))
		truthy(UnitIsUnit("nameplate1target", "player"))
		falsy(UnitIsUnit("nameplate2target", "player"), "a plate without a target")
		truthy(UnitIsUnit("nameplate2", "nameplate2"))
		falsy(UnitIsUnit("nameplate1", "nameplate2"))
		eq(UnitLevel("player"), 60, "other units keep their answers")
	end)

	it("keep the plates across a reload", function()
		Mock.nameplates.Set{ { level = 9 } }
		Mock.Reload()
		eq(C_NamePlate.GetNamePlates()[1].namePlateUnitToken, "nameplate1")
	end)

	it("list the auras on the player by filter, with their source", function()
		Mock.auras.Set{ { auraInstanceID = 5, sourceUnit = "party1" }, { auraInstanceID = 6, harmful = true },
			{ auraInstanceID = 7, sourceUnit = Mock.SECRET } }
		eq(C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL").sourceUnit, "party1")
		eq(C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL").auraInstanceID, 7)
		truthy(issecretvalue(C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL").sourceUnit))
		isNil(C_UnitAuras.GetAuraDataByIndex("player", 3, "HELPFUL"))
		eq(C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL").auraInstanceID, 6)
		isNil(C_UnitAuras.GetAuraDataByIndex("target", 1, "HELPFUL"))
	end)
end)


describe("the player's target and what plates target (M1.9)", function()
	it("follows target and targettarget through the plates", function()
		Mock.nameplates.Set{ { level = 27, target = "nameplate2" }, { level = 50, player = true, target = "target" },
			{ level = 40, player = true, target = "player", combat = false, inGroup = true } }
		falsy(UnitExists("target"), "no target yet")
		Mock.nameplates.SetTarget(1)
		truthy(UnitExists("target"))
		eq(UnitLevel("target"), 27)
		truthy(UnitIsUnit("target", "nameplate1"))
		truthy(UnitIsUnit("targettarget", "nameplate2"))
		eq(UnitLevel("targettarget"), 50)
		truthy(UnitIsPlayer("targettarget"))
		truthy(UnitIsUnit("nameplate2target", "target"), "plate 2 targets the player's target")
		falsy(UnitIsUnit("nameplate2target", "player"))
		truthy(UnitIsUnit("nameplate3target", "player"))
		truthy(UnitAffectingCombat("nameplate2"))
		falsy(UnitAffectingCombat("nameplate3"))
		falsy(UnitInParty("nameplate2"))
		truthy(UnitInParty("nameplate3"))
		Mock.nameplates.SetTarget(nil)
		falsy(UnitIsUnit("nameplate2target", "target"))
		falsy(UnitExists("targettarget"))
		truthy(UnitIsUnit("player", "player"), "the other units keep their answers")
		raises(function() Mock.nameplates.SetTarget(9) end, "no plate")
	end)

	it("drops the target when its plate goes", function()
		Mock.nameplates.Set{ { level = 27 } }
		Mock.nameplates.SetTarget(1)
		Mock.nameplates.Set{}
		falsy(UnitExists("target"))
	end)
end)

describe("the quest log and the reputation list (M1.9)", function()
	it("answers the quest log and fires its events", function()
		local fired = {}
		local frame = CreateFrame("Frame")
		frame:RegisterEvent("QUEST_LOG_UPDATE")
		frame:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
		frame:SetScript("OnEvent", function(_, event, unit) fired[#fired + 1] = event .. (unit and (":" .. unit) or "") end)
		Mock.quests.Set{ { header = true, questID = 0 }, { questID = 812, level = 30, objectives = { { numRequired = 8 } } } }
		deepEq({ C_QuestLog.GetNumQuestLogEntries() }, { 2, 1 })
		truthy(C_QuestLog.GetInfo(1).isHeader)
		eq(C_QuestLog.GetInfo(2).questID, 812)
		isNil(C_QuestLog.GetInfo(3))
		Mock.quests.Progress(812, 1, 8)
		local o = C_QuestLog.GetQuestObjectives(812)[1]
		deepEq({ o.numFulfilled, o.numRequired, o.finished }, { 8, 8, true })
		truthy(C_QuestLog.IsOnQuest(812))
		Mock.quests.Remove(812)
		falsy(C_QuestLog.IsOnQuest(812))
		deepEq(C_QuestLog.GetQuestObjectives(812), {})
		deepEq(fired, { "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED:player", "QUEST_LOG_UPDATE", "QUEST_LOG_UPDATE" })
		raises(function() Mock.quests.Progress(1, 1, 1) end, "no quest")
	end)

	it("answers the reputation list and fires UPDATE_FACTION", function()
		local n = 0
		local frame = CreateFrame("Frame")
		frame:RegisterEvent("UPDATE_FACTION")
		frame:SetScript("OnEvent", function() n = n + 1 end)
		Mock.reputation.Set{ { factionID = 69, standing = 3000 } }
		eq(C_Reputation.GetNumFactions(), 1)
		Mock.reputation.Gain(69, 250)
		eq(C_Reputation.GetFactionDataByIndex(1).currentStanding, 3250)
		isNil(C_Reputation.GetFactionDataByIndex(2))
		eq(n, 2)
	end)

	it("keeps the log through a /reload", function()
		Mock.quests.Set{ { questID = 5, objectives = { { numFulfilled = 1, numRequired = 3 } } } }
		Mock.Reload()
		eq(C_QuestLog.GetQuestObjectives(5)[1].numFulfilled, 1)
	end)
end)
describe("secret values", function()
	it("are recognised by issecretvalue and the access functions", function()
		local s = Mock.SECRET
		truthy(issecretvalue(s))
		falsy(issecretvalue("x"))
		falsy(issecretvalue(nil))
		falsy(canaccessvalue(s))
		truthy(canaccessvalue(1))
		falsy(canaccesssecrets())
		truthy(hasanysecretvalues(1, s))
		falsy(hasanysecretvalues(1, nil))
		falsy(canaccessallvalues(s))
		truthy(canaccessallvalues(1, 2))
		truthy(issecrettable({ s }))
		truthy(canaccesstable({ x = s }), "a secret field does not close the table")
		falsy(canaccesstable(Mock.Secret({})), "a secret table is closed")
		local a, b, c = scrubsecretvalues(1, s, 3)
		eq(a, 1)
		isNil(b)
		eq(c, 3)
	end)

	it("answer type() with the hidden type", function()
		eq(type(Mock.Secret(5)), "number")
		eq(type(Mock.Secret("x")), "string")
		eq(type(Mock.Secret(true)), "boolean")
		eq(type(Mock.SECRET), "string")
		eq(type(1), "number")
		eq(type(nil), "nil")
		raises(function() type() end)
	end)

	it("raise on every operation the client forbids", function()
		local s, other = Mock.Secret(5), Mock.Secret(5)
		for label, fn in pairs({
			add = function() return s + 1 end, subtract = function() return 1 - s end,
			multiply = function() return s * 2 end, divide = function() return s / 2 end,
			modulo = function() return s % 2 end, power = function() return s ^ 2 end, negate = function() return -s end,
			concatenate = function() return "a" .. s end, compare = function() return s < other end,
			atLeast = function() return s >= other end, equal = function() return s == other end,
			withNumber = function() return s > 3 end, index = function() return s.field end,
			assign = function() s.field = 1 end, call = function() return s() end, length = function() return #s end,
		}) do
			truthy(not pcall(fn), label .. " must raise")
		end
		eq(tostring(s), "<secret>")
	end)

	it("come out of any API a test hides, until it shows it again, also after a reload", function()
		Mock.HideReturns("UnitLevel")
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown")
		truthy(issecretvalue(UnitLevel("player")))
		truthy(issecretvalue(C_ChatInfo.InChatMessagingLockdown()))
		Mock.HideReturns("UnitLevel")   -- twice is once
		Mock.Reload()
		truthy(issecretvalue(UnitLevel("player")))
		Mock.HideReturns("UnitLevel", false)
		eq(UnitLevel("player"), 60)
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", false)
		eq(C_ChatInfo.InChatMessagingLockdown(), false)
		Mock.Reload()
		eq(UnitLevel("player"), 60)
		raises(function() Mock.HideReturns("C_Nothing.Here") end, "no function")
		raises(function() Mock.HideReturns("NothingHere") end, "no function")
	end)

	it("keep the nil values and the number of returns of a hidden API", function()
		Mock.HideReturns("UnitFullName")
		eq(select("#", UnitFullName("player")), 2)
		eq(select("#", UnitFullName("target")), 0)
		Mock.HideReturns("UnitName")
		local name, realm = UnitName("player")
		truthy(issecretvalue(name))
		isNil(realm)
	end)
end)

describe("restrictions", function()
	local function record(...)
		local seen = {}
		local f = CreateFrame("Frame")
		for i = 1, select("#", ...) do f:RegisterEvent((select(i, ...))) end
		f:SetScript("OnEvent", function(_, event, ...) seen[#seen + 1] = { event, ... } end)
		return seen
	end

	it("combat fires the regen events and the Combat restriction", function()
		local seen = record("PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED")
		local combat = Enum.AddOnRestrictionType.Combat
		falsy(InCombatLockdown())
		Mock.SetCombat(true)
		Mock.SetCombat(true)
		truthy(InCombatLockdown())
		truthy(C_RestrictedActions.InCombatLockdown())
		truthy(UnitAffectingCombat("player"))
		truthy(C_RestrictedActions.IsAddOnRestrictionActive(combat))
		eq(C_RestrictedActions.GetAddOnRestrictionState(combat), Enum.AddOnRestrictionState.Active)
		Mock.SetCombat(false)
		falsy(InCombatLockdown())
		falsy(C_RestrictedActions.IsAddOnRestrictionActive(combat))
		deepEq(seen, {
			{ "PLAYER_REGEN_DISABLED" },
			{ "ADDON_RESTRICTION_STATE_CHANGED", combat, Enum.AddOnRestrictionState.Active },
			{ "PLAYER_REGEN_ENABLED" },
			{ "ADDON_RESTRICTION_STATE_CHANGED", combat, Enum.AddOnRestrictionState.Inactive },
		})
	end)

	it("an encounter fires its start and end", function()
		local seen = record("ENCOUNTER_START", "ENCOUNTER_END")
		falsy(C_InstanceEncounter.IsEncounterInProgress())
		Mock.StartEncounter(663, "Lucifron", 9, 40)
		truthy(C_InstanceEncounter.IsEncounterInProgress())
		truthy(C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Encounter))
		Mock.EndEncounter()
		falsy(C_InstanceEncounter.IsEncounterInProgress())
		Mock.StartEncounter()
		Mock.EndEncounter(false)
		deepEq(seen, {
			{ "ENCOUNTER_START", 663, "Lucifron", 9, 40 }, { "ENCOUNTER_END", 663, "Lucifron", 9, 40, 1 },
			{ "ENCOUNTER_START", 1, "Test Boss", 1, 5 }, { "ENCOUNTER_END", 1, "Test Boss", 1, 5, 0 },
		})
		raises(function() Mock.EndEncounter() end, "no encounter")
	end)

	it("forced restrictions turn everything on, and off again", function()
		falsy(C_Secrets.HasSecretRestrictions())
		Mock.ForceRestrictions(true)
		truthy(C_Secrets.HasSecretRestrictions())
		truthy(C_Secrets.ShouldAurasBeSecret())
		truthy(C_Secrets.ShouldUnitIdentityBeSecret("target"))
		truthy(C_ChatInfo.InChatMessagingLockdown())
		for _, kind in pairs(Enum.AddOnRestrictionType) do
			truthy(C_RestrictedActions.IsAddOnRestrictionActive(kind))
		end
		Mock.Reload()
		truthy(C_Secrets.HasSecretRestrictions(), "the world keeps them")
		Mock.ForceRestrictions(false)
		falsy(C_ChatInfo.InChatMessagingLockdown())
		falsy(C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Map))
		raises(function() Mock.SetRestriction("Nope", true) end, "unknown restriction")
	end)
end)

describe("C_EncodingUtil", function()
	-- the game's globals are rebuilt for every test: look C_EncodingUtil up when it is used, not when the file loads
	local enc = setmetatable({}, { __index = function(_, key) return C_EncodingUtil[key] end })

	it("Base64 round trips and matches the standard", function()
		eq(enc.EncodeBase64("Man"), "TWFu")
		eq(enc.EncodeBase64("Ma"), "TWE=")
		eq(enc.EncodeBase64("M"), "TQ==")
		eq(enc.DecodeBase64("TWE="), "Ma")
		local binary = ""
		for i = 0, 255 do binary = binary .. string.char(i) end
		eq(enc.DecodeBase64(enc.EncodeBase64(binary)), binary)
		local url = enc.EncodeBase64("\251\255\254", Enum.Base64Variant.StandardUrlSafe)
		eq(url, "-__-")
		eq(enc.DecodeBase64(url, Enum.Base64Variant.StandardUrlSafe), "\251\255\254")
		raises(function() enc.DecodeBase64("a") end, "invalid")
		raises(function() enc.DecodeBase64("@@@@") end, "invalid")
	end)

	it("hex round trips", function()
		eq(enc.EncodeHex("\0\255A"), "00ff41")
		eq(enc.DecodeHex("00ff41"), "\0\255A")
		raises(function() enc.DecodeHex("zz") end, "invalid")
	end)

	it("CBOR matches known encodings (RFC 8949 appendix A)", function()
		local function hex(v) return enc.EncodeHex(enc.SerializeCBOR(v)) end
		eq(hex(0), "00")
		eq(hex(23), "17")
		eq(hex(24), "1818")
		eq(hex(1000), "1903e8")
		eq(hex(1000000), "1a000f4240")
		eq(hex(-1), "20")
		eq(hex(-1000), "3903e7")
		eq(hex(1.1), "fb3ff199999999999a")
		eq(hex(-4.1), "fbc010666666666666")
		eq(hex(true), "f5")
		eq(hex("IETF"), "6449455446")
		eq(hex({ 1, 2, 3 }), "83010203")
		eq(hex({ a = 1, b = { 2, 3 } }), "a26161016162820203")
		eq(hex({}), "80")
	end)

	it("CBOR round trips every value kind", function()
		local value = {
			v = 1, t = "PRF", name = "H\195\169llo", ratio = 0.1, big = 2 ^ 40, neg = -123456, flags = { true, false },
			nested = { list = { 1, 2, { x = "y" } } }, huge = 1e300, tiny = 5e-324,
		}
		deepEq(enc.DeserializeCBOR(enc.SerializeCBOR(value)), value)
		eq(enc.DeserializeCBOR("\249\60\0"), 1.0)              -- half precision 1.0
		eq(enc.DeserializeCBOR("\250\71\195\80\0"), 100000.0)  -- single precision
	end)

	it("CBOR rejects malformed input with an error, never garbage", function()
		raises(function() enc.DeserializeCBOR("") end, "truncated")
		raises(function() enc.DeserializeCBOR("\131\1\2") end, "longer than the data")
		raises(function() enc.DeserializeCBOR("\1\2") end, "trailing")
		raises(function() enc.DeserializeCBOR("\31") end, "unsupported")
		raises(function() enc.SerializeCBOR({ f = print }) end, "cannot serialize")
		eq(enc.EncodeHex(enc.SerializeCBOR({ f = print }, { ignoreSerializationErrors = true })), "a16166f6")
	end)

	it("compression round trips with all three methods and shrinks repetitive data", function()
		local text = string.rep("azeroth prestige ", 100)
		for _, method in pairs(Enum.CompressionMethod) do
			local packed = enc.CompressString(text, method, Enum.CompressionLevel.Default)
			truthy(#packed < #text / 4)
			eq(enc.DecompressString(packed, method), text)
		end
		eq(enc.CompressString(text, Enum.CompressionMethod.Gzip):sub(1, 2), "\31\139")
		raises(function() enc.DecompressString("not compressed", Enum.CompressionMethod.Zlib) end, "DecompressString")
		raises(function() enc.DecompressString(enc.CompressString(text, 1):sub(1, 10), 1) end, "DecompressString")
	end)
end)
