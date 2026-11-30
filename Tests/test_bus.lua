-- Core/EventBus.lua, Core/Scheduler.lua and Core/Log.lua (M1.4, SPEC-01 §9.7.3, §9.7.4, §9.7.6, §9.8).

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
			"CELEBRATION_STARTED", "CONFIG_CHANGED", "CONFIG_LOADED", "CORE_READY", "LEDGER_APPENDED",
			"LEDGER_COMPACTED", "LEDGER_RECOMPUTED", "LEDGER_REJECTED", "POINTS_CHANGED", "PROMOTION",
			"RESTRICTIONS_CHANGED", "SETTINGS_CHANGED", "THEME_CHANGED" })
	end)

	it("calls the listeners in order with the arguments", function()
		local log = {}
		NS.Bus:On("POINTS_CHANGED", function(cat, old, new) log[#log + 1] = "a:" .. cat .. old .. new end)
		NS.Bus:On("POINTS_CHANGED", function(cat) log[#log + 1] = "b:" .. cat end)
		eq(NS.Bus:Emit("POINTS_CHANGED", "DEL", 1, 2), 2)
		deepEq(log, { "a:DEL12", "b:DEL" })
		eq(NS.Bus:ListenerCount("POINTS_CHANGED"), 2)
	end)

	it("registers the same function once per event", function()
		local fn = function() end
		truthy(NS.Bus:On("PROMOTION", fn))
		falsy(NS.Bus:On("PROMOTION", fn))
		eq(NS.Bus:ListenerCount("PROMOTION"), 1)
		falsy(NS.Bus:On("PROMOTION", "not a function"))
		falsy(NS.Bus:On(nil, fn))
	end)

	it("removes one listener, or all of an event", function()
		local a, b = function() end, function() end
		NS.Bus:On("PROMOTION", a)
		NS.Bus:On("PROMOTION", b)
		truthy(NS.Bus:Off("PROMOTION", a))
		falsy(NS.Bus:Off("PROMOTION", a))
		eq(NS.Bus:ListenerCount("PROMOTION"), 1)
		truthy(NS.Bus:Off("PROMOTION"))
		eq(NS.Bus:ListenerCount("PROMOTION"), 0)
		falsy(NS.Bus:Off("PROMOTION"))
		eq(NS.Bus:Emit("PROMOTION"), 0)
	end)

	it("a failing listener does not stop the others and is reported", function()
		local after = 0
		NS.Bus:On("LEDGER_REJECTED", function() error("listener broke") end)
		NS.Bus:On("LEDGER_REJECTED", function() after = after + 1 end)
		eq(NS.Bus:Emit("LEDGER_REJECTED", "DUP", "DEL_BOSS"), 1)
		eq(after, 1)
		eq(NS.Bus.errorCount, 1)
		contains(table.concat(NS.Bus:DebugLines(), "\n"), "listener broke")
		contains(table.concat(NS.Log.Lines(nil, "error"), "\n"), "listener of LEDGER_REJECTED failed")
		eq(#Mock.errors, 0, "nothing reaches the client's error handler")
	end)

	it("keeps only the last ten listener errors", function()
		NS.Bus:On("LEDGER_REJECTED", function() error("again") end)
		for _ = 1, 15 do NS.Bus:Emit("LEDGER_REJECTED") end
		eq(#NS.Bus.errors, 10)
		eq(NS.Bus.errorCount, 15)
	end)

	it("lets a listener subscribe and unsubscribe while the event is delivered", function()
		local log = {}
		local second = function() log[#log + 1] = "second" end
		local first
		first = function()
			log[#log + 1] = "first"
			NS.Bus:Off("PROMOTION", first)
			NS.Bus:On("PROMOTION", second)
		end
		NS.Bus:On("PROMOTION", first)
		NS.Bus:Emit("PROMOTION")
		deepEq(log, { "first" })
		NS.Bus:Emit("PROMOTION")
		deepEq(log, { "first", "second" })
	end)

	it("warns about an event that is not in Bus.EVENTS (an error in the tests)", function()
		NS.Bus:On("NOT_AN_EVENT", function() end)
		eq(NS.Bus:Emit("NOT_AN_EVENT"), 1, "still delivered in the game")
		deepEq(NS.Bus.unknown, { "NOT_AN_EVENT", "NOT_AN_EVENT" })
		contains(table.concat(NS.Log.Lines(nil, "warn"), "\n"), "unknown event NOT_AN_EVENT")
		contains(table.concat(NS.Bus:DebugLines(), "\n"), "unknown event: NOT_AN_EVENT")
		for i = #NS.Bus.unknown, 1, -1 do NS.Bus.unknown[i] = nil end   -- or the harness fails this test
	end)

	it("is the bus Init emits CORE_READY on, after the start functions", function()
		local ready, startedFirst = 0, nil
		NS.Bus:On("CORE_READY", function()
			ready = ready + 1
			startedFirst = NS.Restrictions.registered.PLAYER_REGEN_DISABLED
		end)
		NS.addon:OnEnable()   -- what PLAYER_LOGIN runs; Restrictions:Start does nothing the second time
		eq(ready, 1)
		truthy(startedFirst)
	end)
end)

describe("the scheduler", function()
	it("runs a timer once after its delay", function()
		local ran = 0
		local h = NS.Scheduler.After(2, function() ran = ran + 1 end, "test")
		notNil(h)
		eq(NS.Scheduler.Count(), 1)
		truthy(NS.Scheduler.Has("test"))
		Mock.Advance(1.5)
		eq(ran, 0)
		Mock.Advance(1)
		eq(ran, 1)
		eq(NS.Scheduler.Count(), 0)
		Mock.Advance(5)
		eq(ran, 1)
		falsy(NS.Scheduler.Cancel(h), "a timer that fired is no longer running")
	end)

	it("repeats until cancelled", function()
		local ran = 0
		local h = NS.Scheduler.Every(1, function() ran = ran + 1 end, "tick")
		Mock.Advance(3.05)
		eq(ran, 3)
		truthy(NS.Scheduler.Cancel(h))
		Mock.Advance(3)
		eq(ran, 3)
		eq(NS.Scheduler.Count(), 0)
		eq(Mock.PendingTimers(), 0, "the C_Timer ticker is cancelled too")
	end)

	it("cancels by tag", function()
		local ran = 0
		NS.Scheduler.After(1, function() ran = ran + 1 end, "a")
		NS.Scheduler.Every(1, function() ran = ran + 1 end, "a")
		NS.Scheduler.After(1, function() ran = ran + 10 end, "b")
		eq(NS.Scheduler.CancelTag("a"), 2)
		eq(NS.Scheduler.CancelTag(nil), 0)
		Mock.Advance(1.5)
		eq(ran, 10)
	end)

	it("debounces: one timer per tag, the deadline moves with each call", function()
		local ran = 0
		local bump = function() ran = ran + 1 end
		NS.Scheduler.Debounce("save", 2, bump)
		Mock.Advance(1.5)
		NS.Scheduler.Debounce("save", 2, bump)
		Mock.Advance(1.5)
		eq(ran, 0)
		eq(NS.Scheduler.Count(), 1)
		Mock.Advance(1)
		eq(ran, 1)
		isNil(NS.Scheduler.Debounce(nil, 1, bump))
	end)

	it("logs a failing callback and goes on", function()
		local ran = 0
		NS.Scheduler.After(1, function() error("timer broke") end, "bad")
		NS.Scheduler.Every(1, function() ran = ran + 1; if ran == 1 then error("first tick broke") end end, "tick")
		Mock.Advance(2.05)
		eq(ran, 2, "the ticker keeps going after an error")
		eq(#Mock.errors, 0)
		local errors = table.concat(NS.Log.Lines(nil, "error"), "\n")
		contains(errors, "timer bad failed")
		contains(errors, "first tick broke")
		contains(table.concat(NS.Scheduler:DebugLines(), "\n"), "2 failed")
	end)

	it("refuses bad arguments", function()
		isNil(NS.Scheduler.After(-1, function() end))
		isNil(NS.Scheduler.After(1, nil))
		isNil(NS.Scheduler.After("1", function() end))
		isNil(NS.Scheduler.After(0 / 0, function() end))
		isNil(NS.Scheduler.Every(0, function() end))
		falsy(NS.Scheduler.Cancel({}))
		eq(NS.Scheduler.Count(), 0)
	end)

	it("returns nil without C_Timer, and the caller does without", function()
		C_Timer = nil
		isNil(NS.Scheduler.After(1, function() end))
		isNil(NS.Scheduler.Every(1, function() end))
		eq(NS.Scheduler.Count(), 0)
		Mock.SetCombat(true)   -- Restrictions cannot poll the lockdown, but nothing breaks
		truthy(NS.Restrictions.InCombat())
	end)

	it("no file of the addon uses OnUpdate (SPEC-01 §17)", function()
		for _, name in ipairs(Mock.loadedFiles) do
			if name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/") then
				local code = Mock.ReadSource(name):gsub("%-%-[^\n]*", "")
				falsy(code:find("OnUpdate", 1, true), name)
			end
		end
		for _, frame in ipairs(Mock.frames) do isNil(frame._scripts.OnUpdate) end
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

	it("passes errors to Diagnostics.Record when it exists", function()
		local recorded = {}
		NS.Diagnostics = { Record = function(text) recorded[#recorded + 1] = text end }
		NS.Log.Error("Ledger", "bad event %s", "DEL_BOSS")
		NS.Log.Warn("Ledger", "only a warning")
		deepEq(recorded, { "Ledger: bad event DEL_BOSS" })
		NS.Diagnostics = { Record = function() error("diagnostics broke") end }
		NS.Log.Error("Ledger", "still fine")
		eq(#Mock.errors, 0)
	end)

	it("has a debug section", function()
		NS.Log.Warn("Test", "something")
		contains(table.concat(NS.Log:DebugLines(), "\n"), "WARN Test: something")
	end)
end)
