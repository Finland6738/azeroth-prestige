-- Core/Restrictions.lua (M1.4, SPEC-01 §3.2, §9.7.7): combat, encounter, chat lockdown, restricted map and trial, each
-- change published on the bus; SafeGet; work deferred to the end of combat.

-- These tests count the timers of one module, so no tracker and no import of the first start runs beside it.
before_boot(function(M)
	M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
end)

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
		eq(NS.Scheduler.Count(), 0, "no polling while nothing is restricted")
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
		truthy(NS.Restrictions.registered.PLAYER_REGEN_DISABLED)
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
	it("is re-read every second while something is restricted, and the polling stops after", function()
		local seen = recorder()
		Mock.SetCombat(true)
		eq(NS.Scheduler.Count(), 1, "one ticker")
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
		Mock.Advance(1.05)
		eq(NS.Scheduler.Count(), 0, "no polling once nothing is restricted")
		eq(Mock.PendingTimers(), 0)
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
		eq(NS.Scheduler.Count(), 1, "the lockdown alone keeps the polling on")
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
		eq(NS.Scheduler.Count(), 0)
	end)
end)

describe("after a /reload", function()
	it("reads an encounter and a dungeon that were already running", function()
		Mock.SetInstance("party")
		Mock.StartEncounter(9)
		Mock.Reload()
		truthy(NS.Restrictions.InEncounter())
		truthy(NS.Restrictions.RestrictedMap())
		eq(NS.Scheduler.Count(), 1)
	end)
end)

describe("SafeGet", function()
	it("returns the values of a plain function", function()
		local a, b, c = NS.Restrictions.SafeGet(function(x) return x, nil, "c" end, 1)
		eq(a, 1)
		isNil(b)
		eq(c, "c")
		eq(select("#", NS.Restrictions.SafeGet(function() return 1, nil, nil end)), 3, "the count of values is kept")
	end)

	it("turns every secret value into nil", function()
		local a, b, c = NS.Restrictions.SafeGet(function() return Mock.SECRET, 2, Mock.Secret(3) end)
		isNil(a)
		eq(b, 2)
		isNil(c)
		Mock.HideReturns("UnitLevel")
		isNil(NS.Restrictions.SafeGet(UnitLevel, "player"))
	end)

	it("gives nil for an error or something that is not a function", function()
		isNil(NS.Restrictions.SafeGet(function() error("boom") end))
		isNil(NS.Restrictions.SafeGet(nil))
		isNil(NS.Restrictions.SafeGet("UnitLevel"))
		isNil(NS.Restrictions.SafeGet(Mock.SECRET))
	end)

	it("never raises, even when the function does arithmetic on a secret", function()
		isNil(NS.Restrictions.SafeGet(function(v) return v + 1 end, Mock.SECRET))
		isNil(NS.Restrictions.SafeGet(function(v) return v < 1 end, Mock.SECRET))
		isNil(NS.Restrictions.SafeGet(function(v) return v.field end, Mock.SECRET))
		eq(#Mock.errors, 0)
	end)
end)

describe("out of combat", function()
	it("runs at once out of combat", function()
		local ran = 0
		truthy(NS.Restrictions.OutOfCombat("frames", function() ran = ran + 1 end))
		eq(ran, 1)
	end)

	it("waits for the end of combat, once per tag, in order", function()
		local log = {}
		Mock.SetCombat(true)
		NS.Restrictions.OutOfCombat("a", function() log[#log + 1] = "a1" end)
		NS.Restrictions.OutOfCombat("b", function() log[#log + 1] = "b" end)
		NS.Restrictions.OutOfCombat("a", function() log[#log + 1] = "a2" end)
		deepEq(log, {})
		Mock.SetCombat(false)
		deepEq(log, { "a2", "b" })
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		eq(#log, 2, "nothing runs twice")
	end)

	it("logs an error of the deferred work instead of raising", function()
		local after = 0
		Mock.SetCombat(true)
		NS.Restrictions.OutOfCombat("bad", function() error("broken frame") end)
		NS.Restrictions.OutOfCombat("good", function() after = after + 1 end)
		Mock.SetCombat(false)
		eq(after, 1)
		eq(#Mock.errors, 0)
		contains(table.concat(NS.Log.Lines(nil, "error"), "\n"), "broken frame")
	end)

	it("refuses something that is not a function", function()
		falsy(NS.Restrictions.OutOfCombat("x", nil))
	end)
end)

describe("the debug report", function()
	it("shows the state without names", function()
		Mock.SetCombat(true)
		local text = table.concat(NS.Restrictions:DebugLines(), "\n")
		contains(text, "combat=true")
		contains(text, "lockdown polling: on")
		falsy(text:find("Testchar", 1, true), "no player name")
		local titles = {}
		for _, section in ipairs(NS.addon.debugSections) do titles[#titles + 1] = section.title end
		contains(titles, "Restrictions")
	end)
end)
