-- Core/Restrictions.lua (M1.4, SPEC-01 §3.2, §9.7.7): combat, encounter, chat lockdown, restricted map and trial, each
-- change published on the bus; a refused call. Work deferred to the end of combat is ns.Timers:AfterCombat (test_bus.lua).
-- Combat and chat are azeroth-lib's Client (L.6): the addon has no timer of its own here.

-- These tests count the timers of one module, so no tracker and no import of the first start runs beside it.
before_boot(function(M)
	M.world.afterLoad = function() RequestTimePlayed = nil end   -- its timer (Core/Played.lua) would be counted here
	M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
end)

-- How many calls wait in ns.Timers, the addon's own timers (the library's looks are not counted).
local function waiting()
	return tonumber(NS.Timers:DebugLines()[1]:match("^Timers: (%d+) waiting"))
end

-- The same without the work that only waits for the end of a fight (the settings page, the minimap's list): what runs.
local function running()
	local n = 0
	for _, line in ipairs(NS.Timers:DebugLines()) do
		if line:find(" every ") or line:find(" after %d") then n = n + 1 end
	end
	return n
end

-- Records RESTRICTIONS_CHANGED as "key=value" strings.
local function recorder()
	local seen = {}
	NS.Bus:On("RESTRICTIONS_CHANGED", function(key, value) seen[#seen + 1] = key .. "=" .. tostring(value) end)
	return seen
end

describe("the state at login", function()
	it("starts with nothing restricted in the open world", function()
		deepEq(NS.Restrictions.State(), { combat = false, encounter = false, chatLockdown = false, restrictedMap = false,
			instanceType = "none", trial = false })
		falsy(NS.Restrictions.AnyActive())
		eq(waiting(), 0, "no timer of ours")
	end)

	it("gives a copy of the state, not the live table", function()
		local s = NS.Restrictions.State()
		s.combat = true
		falsy(NS.Restrictions.InCombat())
	end)

	it("registers its events", function()
		for _, event in ipairs(NS.Restrictions.EVENTS) do truthy(NS.Restrictions.registered[event], event) end
	end)

	it("skips an event the client does not have, with a warning", function()
		T.boot(function(M)
			local create = CreateFrame
			CreateFrame = function(...)
				local frame = create(...)
				local register = frame.RegisterEvent
				frame.RegisterEvent = function(self, event)
					if event == "ADDON_RESTRICTION_STATE_CHANGED" then error("unknown event") end
					return register(self, event)
				end
				return frame
			end
		end)
		isNil(NS.Restrictions.registered.ADDON_RESTRICTION_STATE_CHANGED)
		truthy(NS.Restrictions.registered.ENCOUNTER_START)
		contains(table.concat(NS.Log.Lines(nil, "warn"), "\n"), "ADDON_RESTRICTION_STATE_CHANGED")
	end)
end)

describe("a trial account", function()
	before_boot(function(M) M.player.trial = true end)

	it("is known at login and published on the bus", function()
		truthy(NS.Restrictions.IsTrial())
		truthy(NS.Restrictions.State().trial)
		-- The listeners of later modules subscribe at load time, before PLAYER_LOGIN; the change is logged with it.
		contains(table.concat(NS.Log.Lines(), "\n"), "Restrictions: trial = true")
	end)

	it("a veteran trial counts too", function()
		T.boot(function(M) M.player.trial, M.player.veteranTrial = false, true end)
		truthy(NS.Restrictions.IsTrial())
	end)

	it("keeps the last known answer when the client stops answering", function()
		Mock.HideReturns("IsTrialAccount")
		Mock.HideReturns("IsVeteranTrialAccount")
		NS.Restrictions.Refresh()
		truthy(NS.Restrictions.IsTrial())
	end)
end)

describe("changes on the bus", function()
	it("publishes combat", function()
		local seen = recorder()
		Mock.SetCombat(true)
		truthy(NS.Restrictions.InCombat())
		Mock.SetCombat(false)
		falsy(NS.Restrictions.InCombat())
		eq(seen[1], "combat=true")
		contains(seen, "combat=false")
	end)

	it("believes PLAYER_REGEN_DISABLED even while InCombatLockdown still says false", function()
		local seen = recorder()
		Mock.Fire("PLAYER_REGEN_DISABLED")
		truthy(NS.Restrictions.InCombat())
		deepEq(seen, { "combat=true" })
	end)

	it("publishes a boss encounter", function()
		local seen = recorder()
		Mock.StartEncounter(1001)
		truthy(NS.Restrictions.InEncounter())
		Mock.EndEncounter(true)
		falsy(NS.Restrictions.InEncounter())
		contains(seen, "encounter=true")
		contains(seen, "encounter=false")
	end)

	it("publishes a restricted map in dungeons and raids, not in the open world or battlegrounds", function()
		local seen = recorder()
		Mock.SetInstance("party")
		truthy(NS.Restrictions.RestrictedMap())
		eq(NS.Restrictions.State().instanceType, "party")
		Mock.SetInstance("raid")
		truthy(NS.Restrictions.RestrictedMap())
		Mock.SetInstance("pvp")
		falsy(NS.Restrictions.RestrictedMap(), "battlegrounds wait for probe check V5")
		Mock.SetInstance(nil)
		falsy(NS.Restrictions.RestrictedMap())
		deepEq(seen, { "restrictedMap=true", "restrictedMap=false" })
	end)

	it("publishes each change once, not every re-read", function()
		local seen = recorder()
		Mock.SetInstance("party")
		NS.Restrictions.Refresh()
		Mock.Fire("ZONE_CHANGED_NEW_AREA")
		eq(#seen, 1)
	end)

	it("emits only the keys of SPEC-01 §9.8", function()
		local keys = {}
		NS.Bus:On("RESTRICTIONS_CHANGED", function(key) keys[key] = true end)
		Mock.ForceRestrictions(true)
		Mock.SetCombat(true)
		Mock.StartEncounter(1)
		Mock.SetInstance("raid")
		Mock.Advance(1.5)
		local valid = { combat = true, encounter = true, chatLockdown = true, restrictedMap = true, trial = true }
		for key in pairs(keys) do truthy(valid[key], key) end
		truthy(keys.chatLockdown)
	end)
end)

describe("the chat lockdown", function()
	it("is looked at by the library while something is restricted, with no timer of ours", function()
		local seen = recorder()
		Mock.SetCombat(true)
		eq(waiting(), 0, "no ticker of ours in combat")
		Mock.chat.lockdown = true
		Mock.Advance(1.05)
		truthy(NS.Restrictions.ChatLockdown())
		contains(seen, "chatLockdown=true")
		Mock.SetCombat(false)
		truthy(NS.Restrictions.ChatLockdown(), "the lockdown can outlast the combat")
		Mock.Advance(1.05)
		truthy(NS.Restrictions.ChatLockdown())
		Mock.chat.lockdown = false
		Mock.Advance(1.05)
		falsy(NS.Restrictions.ChatLockdown())
		Mock.Advance(2.1)
		eq(waiting(), 0)
		eq(Mock.PendingTimers(), 0, "the library stops looking too")
	end)

	it("is read at once when an encounter ends", function()
		Mock.StartEncounter(7)
		Mock.chat.lockdown = true
		Mock.Advance(1.05)
		truthy(NS.Restrictions.ChatLockdown())
		Mock.chat.lockdown = false
		Mock.EndEncounter(true)
		falsy(NS.Restrictions.ChatLockdown())
	end)

	it("is read again on ADDON_RESTRICTION_STATE_CHANGED", function()
		Mock.chat.lockdown = true
		Mock.SetRestriction("Map", true)
		truthy(NS.Restrictions.ChatLockdown())
		Mock.chat.lockdown = false
		Mock.Advance(1.05)
		falsy(NS.Restrictions.ChatLockdown(), "the library looks on while the lockdown is all there is")
	end)

	it("counts a secret or failing answer as a lockdown", function()
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown")
		Mock.SetCombat(true)
		Mock.Advance(1.05)
		truthy(NS.Restrictions.ChatLockdown(), "secret")
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", false)
		C_ChatInfo.InChatMessagingLockdown = function() error("broken") end
		NS.Restrictions.Refresh()
		truthy(NS.Restrictions.ChatLockdown(), "failing")
	end)

	it("counts a missing API as no lockdown", function()
		C_ChatInfo.InChatMessagingLockdown = nil
		Mock.SetCombat(true)
		Mock.Advance(1.05)
		falsy(NS.Restrictions.ChatLockdown())
	end)

	it("forced restrictions turn everything on, and off again", function()
		Mock.ForceRestrictions(true)
		Mock.SetCombat(true)
		Mock.StartEncounter(3)
		Mock.SetInstance("party")
		local s = NS.Restrictions.State()
		truthy(s.combat and s.encounter and s.chatLockdown and s.restrictedMap)
		Mock.EndEncounter(true)
		Mock.SetCombat(false)
		Mock.SetInstance(nil)
		Mock.ForceRestrictions(false)
		Mock.Advance(2.1)
		falsy(NS.Restrictions.AnyActive())
		eq(waiting(), 0)
	end)
end)

describe("after a /reload", function()
	it("reads an encounter and a dungeon that were already running", function()
		Mock.SetInstance("party")
		Mock.StartEncounter(9)
		Mock.Reload()
		truthy(NS.Restrictions.InEncounter())
		truthy(NS.Restrictions.RestrictedMap())
		eq(waiting(), 0)
	end)

	it("in a fight knows it at once, and its end once", function()
		Mock.SetCombat(true)
		Mock.Reload()
		truthy(NS.Restrictions.InCombat())
		local seen = recorder()
		eq(running(), 0, "no timer of ours in combat")
		Mock.SetCombat(false)
		Mock.Advance(2.1)
		falsy(NS.Restrictions.InCombat())
		deepEq(seen, { "combat=false" })
	end)
end)

describe("one fight", function()
	it("is published once when it starts and once when it ends, with no timer of ours", function()
		local seen = recorder()
		Mock.SetCombat(true)
		eq(waiting(), 0)
		Mock.Advance(5)
		eq(waiting(), 0)
		Mock.SetCombat(false)
		Mock.Advance(5)
		deepEq(seen, { "combat=true", "combat=false" })
	end)

	it("starts the work kept for its end", function()
		local runs = 0
		Mock.SetCombat(true)
		NS.Timers:AfterCombat(function() runs = runs + 1 end, "l6")
		Mock.Advance(3)
		eq(runs, 0)
		Mock.SetCombat(false)
		eq(runs, 1)
	end)
end)

describe("the encounter and the restricted map, known only to us", function()
	-- The events alone, with none of the client's restriction states: the library does not look at these two.
	it("are noticed at their events, with no timer of ours", function()
		local seen = recorder()
		Mock.world.encounter = { id = 1 }
		Mock.Fire("ENCOUNTER_START", 1, "Test Boss", 1, 5)
		truthy(NS.Restrictions.InEncounter())
		Mock.world.encounter = nil
		Mock.Fire("ENCOUNTER_END", 1, "Test Boss", 1, 5, 1)
		falsy(NS.Restrictions.InEncounter())
		Mock.SetInstance("raid")
		Mock.SetInstance(nil)
		deepEq(seen, { "encounter=true", "encounter=false", "restrictedMap=true", "restrictedMap=false" })
		eq(waiting(), 0)
	end)

	it("make the library look at the chat, which then sees the lockdown end", function()
		Mock.chat.lockdown = true
		Mock.Fire("ENCOUNTER_START", 1, "Test Boss", 1, 5)
		truthy(NS.Restrictions.ChatLockdown(), "at once")
		Mock.chat.lockdown = false
		Mock.Advance(1.05)
		falsy(NS.Restrictions.ChatLockdown())
		eq(waiting(), 0)
	end)
end)

describe("a client that is late to say", function()
	before_boot(function()
		Mock.HideReturns("InCombatLockdown")
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown")
	end)

	it("counts as restricted until it says, and then the change is published once", function()
		truthy(NS.Restrictions.InCombat(), "combat")
		truthy(NS.Restrictions.ChatLockdown(), "chat")
		local seen = recorder()
		Mock.Advance(10)
		deepEq(seen, {})
		eq(waiting(), 0)
		Mock.HideReturns("InCombatLockdown", false)
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", false)
		Mock.Advance(2.1)
		falsy(NS.Restrictions.InCombat())
		falsy(NS.Restrictions.ChatLockdown())
		table.sort(seen)
		deepEq(seen, { "chatLockdown=false", "combat=false" })
	end)
end)

describe("a client that does not say whether there is a fight", function()
	before_boot(function() Mock.HideReturns("InCombatLockdown") end)

	it("counts as in combat, but for the second its events are believed", function()
		truthy(NS.Restrictions.InCombat())
		Mock.SetCombat(true)
		truthy(NS.Restrictions.InCombat())
		Mock.SetCombat(false)
		falsy(NS.Restrictions.InCombat(), "the event says the fight is over")
		Mock.Advance(2.1)
		truthy(NS.Restrictions.InCombat(), "and then nothing says it any more")
	end)
end)

describe("a refused call (ADDON_ACTION_BLOCKED)", function()
	-- The client announces a refused action while the function runs, and then the function answers as usual.
	local function refuse(holder, key)
		local original = holder[key]
		holder[key] = function(...)
			Mock.Fire("ADDON_ACTION_BLOCKED", "AzerothPrestige", key)
			return original(...)
		end
	end

	-- Combat and chat are asked by the library, with a plain pcall: a refused call is not seen there (L.6).
	it("keeps the last known answer of the encounter, as a failing one does", function()
		Mock.StartEncounter(1)
		Mock.world.encounter = nil
		refuse(C_InstanceEncounter, "IsEncounterInProgress")
		NS.Restrictions.Refresh()
		truthy(NS.Restrictions.InEncounter(), "not the false of a refused call")
		eq(#Mock.errors, 0)
	end)
end)

describe("the debug report", function()
	it("shows the state without names", function()
		Mock.SetCombat(true)
		local text = table.concat(NS.Restrictions:DebugLines(), "\n")
		contains(text, "combat=true")
		contains(text, "Changes: ")
		falsy(text:find("Testchar", 1, true), "no player name")
		local titles = {}
		for _, section in ipairs(NS.addon.debugSections) do titles[#titles + 1] = section.title end
		contains(titles, "Restrictions")
	end)
end)
