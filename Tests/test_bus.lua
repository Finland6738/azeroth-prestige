-- Core/EventBus.lua, Core/Timers.lua and Core/Log.lua (M1.4, L.1, L.2, SPEC-01 §9.7.3, §9.7.4, §9.7.6, §9.8).

-- These tests count the timers and the listeners of one module, so no tracker, no import of the first start and no
-- interface runs beside it.
before_boot(function(M)
	M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false,
		ui = false, celebrations = false }
end)

describe("the bus", function()
	it("knows exactly the events of SPEC-01 §9.8", function()
		local names = {}
		for name in pairs(NS.Bus.EVENTS) do names[#names + 1] = name end
		table.sort(names)
		deepEq(names, { "BACKFILL_DONE", "BOOST_CHANGED", "CELEBRATION_ENDED", "CELEBRATION_QUEUED",
			"CELEBRATION_STARTED", "CHARACTER_REGISTERED", "CONFIG_CHANGED", "CONFIG_LOADED", "CORE_READY",
			"LEDGER_APPENDED", "LEDGER_COMPACTED", "LEDGER_RECOMPUTED", "LEDGER_REJECTED", "LEDGER_WITNESSED", "POINTS_CHANGED",
			"PROFILE_CHANGED", "PROFILE_QUESTION_ENDED", "PROMOTION", "RESTRICTIONS_CHANGED", "SETTINGS_CHANGED",
			"THEME_CHANGED" })
	end)

	it("is the bus of azeroth-lib, told our events, with its errors kept out of the client's handler", function()
		eq(getmetatable(NS.Bus), LibStub("AzerothLib-Bus-1.0").meta)
		eq(NS.Bus.events, NS.Bus.EVENTS)
		truthy(NS.Bus.quietErrors)
		eq(NS.modules.Bus, NS.Bus)
	end)

	it("a failing listener is logged once, and stops no other", function()
		local after = 0
		NS.Bus:On("LEDGER_REJECTED", function() error("listener broke") end)
		NS.Bus:On("LEDGER_REJECTED", function() after = after + 1 end)
		NS.Log.Clear()
		eq(NS.Bus:Emit("LEDGER_REJECTED", "DUP", "DEL_BOSS"), 1)
		eq(after, 1)
		local errors = NS.Log.Lines(nil, "error")
		eq(#errors, 1)
		matches(errors[1], "ERROR Bus: listener of LEDGER_REJECTED failed: .*listener broke$")
		eq(#Mock.errors, 0, "nothing reaches the client's error handler")
		NS.Bus:Emit("LEDGER_REJECTED")
		eq(#NS.Log.Lines(nil, "error"), 2, "once for each failure, also of the same text")
	end)

	it("has a debug section named Events", function()
		NS.Bus:On("LEDGER_REJECTED", function() error("listener broke") end)
		NS.Bus:Emit("LEDGER_REJECTED")
		local text = NS.Report:Text()
		contains(text, "== Events ==")
		contains(text, "1 error(s)")
		contains(text, "error in LEDGER_REJECTED: ")
	end)

	it("an unknown event is a warning in the log, not an error (an error in the tests)", function()
		NS.Log.Clear()
		NS.Bus:On("NOT_AN_EVENT", function() end)
		eq(NS.Bus:Emit("NOT_AN_EVENT"), 1, "still delivered in the game")
		eq(#NS.Log.Lines(nil, "error"), 0)
		contains(table.concat(NS.Log.Lines(nil, "warn"), "\n"), "WARN Bus: Emit of an unknown event: NOT_AN_EVENT")
		contains(table.concat(NS.Bus:DebugLines(), "\n"), "unknown event: NOT_AN_EVENT")
		contains(T.unknownEvents(NS.Bus), "Bus.EVENTS (2): On of an unknown event: NOT_AN_EVENT")
		-- or the harness fails this test
		for i = #NS.Bus.errors, 1, -1 do NS.Bus.errors[i] = nil end
		NS.Bus.unknownCount = 0
		isNil(T.unknownEvents(NS.Bus))
	end)

	it("still fails a test when later errors push the unknown event out of the kept ones", function()
		NS.Bus:Emit("NOT_AN_EVENT")
		NS.Bus:On("LEDGER_REJECTED", function() error("again") end)
		for _ = 1, 15 do NS.Bus:Emit("LEDGER_REJECTED") end
		eq(#NS.Bus.errors, 10)
		for _, entry in ipairs(NS.Bus.errors) do isNil(entry.kind) end
		contains(T.unknownEvents(NS.Bus), "Bus.EVENTS (1): Emit of an unknown event: NOT_AN_EVENT")
		NS.Bus.unknownCount = 0
		isNil(T.unknownEvents(NS.Bus))
	end)

	it("is the bus Init emits CORE_READY on, after the start functions", function()
		local ready, startedFirst = 0, nil
		NS.Bus:On("CORE_READY", function()
			ready = ready + 1
			startedFirst = NS.Restrictions.registered.ENCOUNTER_START
		end)
		NS.addon:OnEnable()   -- what PLAYER_LOGIN runs; Restrictions:Start does nothing the second time
		eq(ready, 1)
		truthy(startedFirst)
	end)
end)

describe("the timers", function()
	before_boot(function(M) M.world.afterLoad = function() RequestTimePlayed = nil end end)   -- its timer would be counted here

	it("are those of azeroth-lib, with their errors kept out of the client's handler", function()
		eq(getmetatable(NS.Timers), LibStub("AzerothLib-Timers-1.0").meta)
		eq(NS.modules.Timers, NS.Timers)
		truthy(NS.Timers.quietErrors)
		isNil(NS.Timers.maxFailures, "a repetition that always fails goes on (issue 125)")
	end)

	-- WoW Forever hands out a userdata from C_Timer.NewTimer (seen in game on 2026-11-29), and so does the mock client.
	it("run with the handles of the client, once or again and again", function()
		local once, ticks = 0, 0
		NS.Timers:After(1, function() once = once + 1 end, "once")
		local tick = NS.Timers:Every(1, function() ticks = ticks + 1 end, "tick")
		Mock.Advance(3.05)
		eq(once, 1)
		eq(ticks, 3)
		truthy(tick:Cancel())
		Mock.Advance(3)
		eq(ticks, 3)
		eq(Mock.PendingTimers(), 0, "the client's timer is cancelled too")
	end)

	it("log a failing callback and go on", function()
		local ran = 0
		NS.Log.Clear()
		NS.Timers:After(1, function() error("timer broke") end, "bad")
		NS.Timers:Every(1, function() ran = ran + 1; if ran == 1 then error("first tick broke") end end, "tick")
		NS.Timers:After(1, function() error("no key broke") end)
		Mock.Advance(2.05)
		eq(ran, 2, "the repetition keeps going after an error")
		eq(#Mock.errors, 0, "nothing reaches the client's error handler")
		local errors = table.concat(NS.Log.Lines(nil, "error"), "\n")
		eq(#NS.Log.Lines(nil, "error"), 3)
		matches(errors, "ERROR Timers: timer bad failed: [^\n]*timer broke")
		matches(errors, "ERROR Timers: timer tick failed: [^\n]*first tick broke")
		matches(errors, "ERROR Timers: timer %- failed: [^\n]*no key broke")
	end)

	-- UI/Minimap.lua and UI/Settings.lua leave their work to AfterCombat.
	it("log work kept for the end of combat that fails, and run the rest", function()
		local after = 0
		Mock.SetCombat(true)
		NS.Timers:AfterCombat(function() error("broken frame") end, "bad")
		NS.Timers:AfterCombat(function() after = after + 1 end, "good")
		eq(after, 0)
		Mock.SetCombat(false)
		eq(after, 1)
		eq(#Mock.errors, 0)
		matches(table.concat(NS.Log.Lines(nil, "error"), "\n"), "ERROR Timers: timer bad failed: [^\n]*broken frame")
	end)

	it("have a debug section named Timers", function()
		NS.Timers:Every(5, function() end, "clock")
		local text = NS.Report:Text()
		contains(text, "== Timers ==")
		contains(text, "Timers: 1 waiting, 0 error(s)")
		contains(text, "clock: every 5 s")
	end)

	it("return nil without C_Timer, and the callers do without", function()
		C_Timer = nil
		isNil(NS.Timers:After(1, function() end, "a"))
		isNil(NS.Timers:Every(1, function() end, "b"))
		falsy(NS.Timers:Waiting("a"))
		eq(NS.Timers:DebugLines()[1], "Timers: 0 waiting, 0 error(s)")
		Mock.SetCombat(true)   -- the library cannot look again, and the event alone still says it
		truthy(NS.Restrictions.InCombat())
	end)

	it("are the only timers of the addon", function()
		for _, name in ipairs(Mock.loadedFiles) do
			if name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/")
				and name ~= "AzerothPrestige/Core/Compat/Common.lua" then   -- its list of APIs names C_Timer for /azp debug
				local code = Mock.ReadSource(name):gsub("%-%-[^\n]*", "")
				falsy(code:find("C_Timer", 1, true), name)
			end
		end
	end)

	it("no file of the addon uses OnUpdate (SPEC-01 §17)", function()
		for _, name in ipairs(Mock.loadedFiles) do
			if name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/") then
				local code = Mock.ReadSource(name):gsub("%-%-[^\n]*", "")
				falsy(code:find("OnUpdate", 1, true), name)
			end
		end
		-- Two libraries have one on a frame of their own, which is shown, and so runs, only while there is work:
		-- ChatThrottleLib (M4.3) while messages wait, azeroth-lib's Jobs (M4.4) while a job does
		local theirs = { [ChatThrottleLib.Frame] = true, [LibStub("AzerothLib-Jobs-1.0").frame] = true }
		for frame in pairs(theirs) do falsy(frame:IsShown()) end
		for _, frame in ipairs(Mock.frames) do
			if not theirs[frame] then isNil(frame._scripts.OnUpdate) end
		end
	end)
end)

describe("the log", function()
	it("writes leveled lines with the area", function()
		NS.Log.Clear()
		NS.Log.Debug("Test", "a %d", 1)
		NS.Log.Info("Test", "b %s", "x")
		NS.Log.Warn("Test", "c")
		NS.Log.Error("Test", "d")
		local lines = NS.Log.Lines()
		eq(#lines, 4)
		matches(lines[1], "^%d+%.%d DEBUG Test: a 1$")
		matches(lines[2], "INFO Test: b x$")
		matches(lines[3], "WARN Test: c$")
		matches(lines[4], "ERROR Test: d$")
		deepEq(NS.Log.Counts(), { debug = 1, info = 1, warn = 1, error = 1 })
		eq(#NS.Log.Lines(nil, "warn"), 2)
		eq(#NS.Log.Lines(nil, 4), 1)
		deepEq(NS.Log.Lines(1), { lines[4] }, "the last n lines")
		eq(#NS.Log.Lines(2, "debug"), 2)
	end)

	it("keeps the last 200 lines and counts all of them", function()
		NS.Log.Clear()
		for i = 1, 250 do NS.Log.Info("Test", "line %d", i) end
		local lines = NS.Log.Lines()
		eq(#lines, 200)
		matches(lines[1], "line 51$")
		matches(lines[200], "line 250$")
		eq(NS.Log.Counts().info, 250)
	end)

	it("never raises: a bad format, a missing argument, a secret, a table", function()
		NS.Log.Clear()
		NS.Log.Info("Test", "%d apples", "many")
		NS.Log.Info("Test", "%s and %s", "one")
		NS.Log.Info("Test", "value %s", Mock.SECRET)
		NS.Log.Info("Test", "table %s", {})
		NS.Log.Info(Mock.SECRET, Mock.SECRET)
		NS.Log.Info(nil, nil)
		local lines = NS.Log.Lines()
		eq(#lines, 6)
		contains(lines[1], "%d apples many")
		contains(lines[3], "value <secret>")
		contains(lines[4], "table table")
		contains(lines[5], "?: <bad format>")
	end)

	it("echoes to the chat only when asked (by default in development builds)", function()
		NS.Config.DEV = false
		Mock.ClearOutput()
		NS.Log.Info("Test", "quiet")
		eq(#Mock.output, 0)
		NS.Log.echo = true
		NS.Log.Info("Test", "loud")
		contains(Mock.PlainOutput()[1], "INFO Test: loud")
		NS.Log.echo = nil
		NS.Config.DEV = true
		NS.Log.Warn("Test", "dev")
		eq(#Mock.output, 2)
		NS.Log.echo = false
		NS.Log.Warn("Test", "off")
		eq(#Mock.output, 2)
	end)

	it("passes errors to the report, and works before there is one", function()
		NS.Log.Error("Ledger", "bad event %s", "DEL_BOSS")
		NS.Log.Warn("Ledger", "only a warning")
		eq(NS.Report:Count(), 1)
		eq(NS.Report:Errors()[1].message, "Ledger: bad event DEL_BOSS")
		NS.Report = nil
		NS.Log.Error("Ledger", "still fine")
		eq(#Mock.errors, 0)
	end)

	it("has a debug section", function()
		NS.Log.Warn("Test", "something")
		contains(table.concat(NS.Log:DebugLines(), "\n"), "WARN Test: something")
	end)
end)
