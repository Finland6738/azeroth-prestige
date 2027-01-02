-- What ns.Boost is from outside, written down from the file before it was cut in two (step S.7, docs/roadmap/S-code-structure.md),
-- and its rule alone: with the Lua library and a stand-in of azeroth-lib's Safe, in a world where anything else raises. Then what
-- the eyes ask the client and when, and the saved table of the character replaced during a session.
local T0 = 1767225600   -- 2026-01-01 00:00 UTC, the clock of the tests

local FUNCTIONS = "BeforeChange ClearQuest ClearRep Context ContextFields DebugLines EndAll FlagQuest FlagRep GroupTrigger IsBoosted "
	.. "IsFarAbove Judge New Now Prune QuestAccepted QuestTainted Reason RepTainted Scan SetGroup Signal Span Start State "
	.. "SyncReputation TradeFrom Verdict Violations ViolatesG WasBoosted"
local VALUES = { LEVEL_GAP = 10, ASSIST_WINDOW = 60, SCAN_HZ = 2, MAX_LEVEL = 50, LEVEL_WAIT = 5, LEVEL_TRIES = 12, REP_DELAY = 1,
	QUEST_DELAY = 1, HORIZON = 86400, MAX_SPANS = 200, MAX_FLAGS = 200 }
local LISTS = { TRIGGERS = { "G", "A1", "A2", "A3", "A4" }, EVENTS = { "GROUP_ROSTER_UPDATE", "UNIT_LEVEL", "PLAYER_LEVEL_UP",
	"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED", "UPDATE_FACTION",
	"PLAYER_LOGOUT" } }
local STATE = { registered = true }   -- of the session

local RULE = "AzerothPrestige/Domain/Boost/Rule.lua"

describe("the shape of the anti-boost (S.7)", function()
	it("has the same functions, the same fixed values, and nothing else but the events that were registered", function()
		local names = {}
		for name, value in pairs(NS.Boost) do
			if type(value) == "function" then names[#names + 1] = name
			else truthy(VALUES[name] ~= nil or LISTS[name] or STATE[name], "Boost." .. name .. " is not written here") end
		end
		table.sort(names, function(a, b) return a:lower() < b:lower() end)
		local wanted = {}
		for name in FUNCTIONS:gmatch("%a+") do wanted[#wanted + 1] = name end
		table.sort(wanted, function(a, b) return a:lower() < b:lower() end)
		deepEq(names, wanted)
		for name, value in pairs(VALUES) do eq(NS.Boost[name], value, name) end
		for name, value in pairs(LISTS) do deepEq(NS.Boost[name], value, name) end
	end)

	it("the rule loads first, and what both have is one and the same", function()
		local found = {}
		for _, file in ipairs(Mock.loadedFiles) do found[#found + 1] = file:match("^AzerothPrestige/Domain/Boost/(%a+)%.lua$") end
		deepEq(found, { "Rule", "Boost" })
		eq(NS.modules.BoostRule, NS.BoostRule)
		eq(NS.modules.Boost, NS.Boost)
		for name, value in pairs(NS.BoostRule) do
			if NS.Boost[name] ~= nil then eq(NS.Boost[name], value, name) end
		end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The rule alone
---------------------------------------------------------------------------------------------------------------------
local LUA = { "pairs", "ipairs", "next", "select", "tostring", "tonumber", "pcall", "error", "setmetatable", "string", "table", "math" }

-- The rule, loaded again where there is no game, no clock, no settings, no log and no other part; and `secret(kind)`, a value
-- that says it is of this type and raises when it is read, as those of the client do.
local function pure()
	local secrets, world = setmetatable({}, { __mode = "k" }), {}
	local function secret(kind)
		local s = newproxy(true)
		local meta = getmetatable(s)
		for _, op in ipairs({ "add", "sub", "mul", "div", "mod", "unm", "concat", "eq", "lt", "le", "index", "newindex", "call", "len" }) do
			meta["__" .. op] = function() error("the rule reads a secret value: " .. op, 2) end
		end
		secrets[s] = kind or "number"
		return s
	end
	for _, name in ipairs(LUA) do world[name] = _G[name] end
	world.type = function(v) return secrets[v] or type(v) end
	world.LibStub = function(name)
		eq(name, "AzerothLib-Safe-1.0")
		return setmetatable({ IsSecret = function(v) return secrets[v] ~= nil end }, {
			__index = function(_, other) error("the rule asks Safe." .. tostring(other), 2) end,
		})
	end
	setmetatable(world, {
		__index = function(_, name) error("the rule reads the global " .. tostring(name), 2) end,
		__newindex = function(_, name) error("the rule writes the global " .. tostring(name), 2) end,
	})
	local ns = setmetatable({ modules = {} }, { __index = function(_, name) error("the rule reads ns." .. tostring(name), 2) end })
	setfenv(assert(loadstring(Mock.ReadSource(RULE), "@" .. RULE)), world)("AzerothPrestige", ns)
	return rawget(ns, "BoostRule"), secret
end

local function spans(R, list)
	local state = R.New()
	for i, s in ipairs(list) do state.spans[i] = { a = s[2], b = s[3], g = s[1] } end
	return state
end

describe("the rule of the anti-boost alone (S.7)", function()
	it("the levels: 10 above or '??', up to the limit it is given, and its own fixed one without it", function()
		local R = pure()
		truthy(R.IsFarAbove(30, 40))
		falsy(R.IsFarAbove(30, 39))
		truthy(R.IsFarAbove(50, 60))
		falsy(R.IsFarAbove(51, 61))
		truthy(R.IsFarAbove(51, 61, 60))
		falsy(R.IsFarAbove(41, -1, 40))
		truthy(R.IsFarAbove(40, -1, 40))
		truthy(R.GroupTrigger(30, { 12, false, 40 }))
		falsy(R.GroupTrigger(30, { 12, false, 39 }))
		falsy(R.GroupTrigger(41, { 60 }, 40), "the limit is handed on")
		deepEq({ R.ContextFields(30, { 12, false, 39 }) }, { 30, 39 })
		deepEq({ R.ContextFields(30, { 60, -1, 61 }) }, { 30, -1 })
		deepEq({ R.PlayerLevel(30.9), R.PlayerLevel(-1) or "none", R.PlayerLevel(0) or "none", R.PlayerLevel(1001) or "none" },
			{ 30, "none", "none", "none" })
	end)

	it("the spans: both edges, the one that goes on, the newest of a trigger, and when the last one ends", function()
		local R = pure()
		local state = R.New()
		truthy(R.Signal(state, "A1", T0))
		truthy(R.Signal(state, "A1", T0 + 59))
		deepEq(state.spans, { { a = T0, b = T0 + 119, g = "A1" } })
		truthy(R.Signal(state, "A1", T0 + 119), "the window is over in that second")
		eq(#state.spans, 2)
		truthy(R.Signal(state, "A1", T0 + 50), "a clock that goes back opens its own")
		eq(#state.spans, 3)
		for _, trigger in ipairs({ "G", "A4", "A5" }) do falsy(R.Signal(state, trigger, T0), trigger) end

		state = spans(R, { { "A1", T0, T0 + 60 }, { "A2", T0 + 10, T0 + 70 }, { "A3", T0 + 90, T0 + 95 } })
		eq(R.NextExpiry(state, T0 + 20), T0 + 70, "the last one that runs")
		eq(R.NextExpiry(state, T0), T0 + 60, "not one that has not begun")
		eq(R.NextExpiry(state, T0 + 60), T0 + 70, "nor one that ends now")
		isNil(R.NextExpiry(state, T0 + 70))
		isNil(R.LastSpan(state, "G"))
		R.SetGroup(state, true, T0 + 30)
		isNil(R.NextExpiry(state, T0 + 40), "G ends with the roster")
		eq(R.LastSpan(state, "G").a, T0 + 30)
		R.SetGroup(state, true, T0 + 35)
		eq(#state.spans, 4, "it is open already")
		R.SetGroup(state, false, T0 + 25)
		eq(R.LastSpan(state, "G").b, T0 + 30, "never closed before it began")
		R.EndAll(state, T0 + 50)
		deepEq(state.spans, { { a = T0, b = T0 + 50, g = "A1" }, { a = T0 + 10, b = T0 + 50, g = "A2" },
			{ a = T0 + 90, b = T0 + 90, g = "A3" }, { a = T0 + 30, b = T0 + 30, g = "G" } })
	end)

	it("the trigger that is told when more than one holds: G, A1, A2, A3, A4, whatever came first", function()
		local R = pure()
		local order = { "G", "A1", "A2", "A3", "A4" }
		for i = 1, #order do
			for j = i + 1, #order do
				for _, pair in ipairs({ { order[i], order[j] }, { order[j], order[i] } }) do
					local state = spans(R, { { pair[1], T0, T0 + 10 }, { pair[2], T0, T0 + 10 } })
					eq(select(2, R.IsBoosted(state, T0)), order[i], pair[1] .. " then " .. pair[2])
				end
			end
		end
	end)

	it("the verdict of each kind, with the limit as an argument", function()
		local R = pure()
		local state = spans(R, { { "A2", T0, T0 + 60 } })
		local function why(kind, ev, span, limit)
			ev.c = ev.c or { pl = 25, gmx = 25 }
			return R.Verdict(state, { boost = kind }, ev, span, limit)
		end
		eq(why(nil, { t = T0 + 59 }), "BOOST:A2", "instant when the rule does not say")
		isNil(why("instant", { t = T0 + 60 }))
		eq(why("encounter", { t = T0 + 90 }, { from = T0 + 59, to = T0 + 90 }), "BOOST:A2")
		isNil(why("encounter", { t = T0 + 90 }, { from = T0 + 60, to = T0 + 90 }))
		eq(why("run", { t = T0 + 90 }, { bossVoid = "BOOST:A3" }), "BOOST:A3")
		isNil(why("quest", { t = T0 + 90, k = "q:812" }))
		truthy(R.FlagQuest(state, 812, T0, "A1"))
		truthy(R.FlagRep(state, 69, T0, "G"))
		eq(why("quest", { t = T0 + 90, k = "qr:812@5" }), "BOOST:A1")
		isNil(why("quest", { t = T0 + 90, k = "qr:812@5" }, { quest = 813 }), "the quest of the span comes first")
		eq(why("quest", { t = T0 + 30, k = "q:812" }), "BOOST:A2", "the state at the turn-in comes before the flag")
		eq(why("rep", { t = T0 + 90 }, { faction = 69 }), "BOOST:G")
		isNil(why("rep", { t = T0 + 90 }, { faction = 812 }), "a faction is not a quest")
		eq(why("instant", { t = T0 + 90 }, { giver = 35 }), "BOOST:A4")
		-- the limit of who asks: with a cap of 70 level 55 is under the rule, with one of 40 level 35 is not
		eq(why("instant", { t = T0 + 90, c = { pl = 55, gmx = 65 } }, nil, 60), "BOOST:G")
		isNil(why("instant", { t = T0 + 1, c = { pl = 55, gmx = 65 } }, nil, 50))
		isNil(why("instant", { t = T0 + 1, c = { pl = 35, gmx = 35 } }, nil, 30))
		eq(why("instant", { t = T0 + 1, c = { pl = 35, gmx = 45 } }, nil, 30), "BOOST:G", "the others would find it")
		isNil(why("instant", { t = T0 + 1, src = "BF", c = { pl = 25, gmx = 60 } }))
	end)

	it("what the others repeat: two copies of it, each in its own world, answer the same and take no limit", function()
		local events = {}
		for pl = 45, 55 do
			for _, gmx in ipairs({ pl, pl + 9, pl + 10, -1 }) do
				for _, src in ipairs({ "", "BF" }) do
					events[#events + 1] = { id = pl .. "/" .. gmx .. src, pp = 5, c = { pl = pl, gmx = gmx }, src = src ~= "" and src or nil }
				end
			end
		end
		local one, other = pure(), pure()
		local found = one.Violations(events)
		deepEq(found, other.Violations(events))
		deepEq(found, NS.Boost.Violations(events))
		eq(#found, 12, "level 45 to 50, 10 above and '??'")
		falsy(one.ViolatesG({ pl = 55, gmx = -1 }, 60), "no limit is taken")
		local c = { pl = 30, gmx = 60 }
		deepEq(one.Violations({ { id = 1, pp = 5, why = "ALT", c = c }, { id = 2, pp = 0, c = c }, { id = 3, pp = 5, c = c } }), { 3 },
			"only what counts points, whatever a hand-made profile says")
	end)

	it("the pruning: both edges of a day, the newest stay, and the time of a flag decides", function()
		local R = pure()
		local now = T0 + 86400
		local state = spans(R, { { "A1", T0 - 60, T0 - 1 }, { "A1", T0 - 60, T0 }, { "G", T0 - 5 }, { "Q", T0, T0 + 1 }, { "A1", T0, T0 - 1 } })
		eq(R.Prune(state, now), 3)
		deepEq(state.spans, { { a = T0 - 60, b = T0, g = "A1" }, { a = T0 - 5, g = "G" } })
		for i = 1, 203 do state.quests[i] = { t = T0 + (i * 11) % 203, g = "G" } end
		eq(R.Prune(state, now), 3)
		for i = 1, 203 do eq(state.quests[i] == nil, (i * 11) % 203 < 3, i) end
		for i = 1, 210 do state.spans[i] = { a = T0 + i, b = T0 + i, g = "A1" } end
		eq(R.Prune(state, now), 10)
		eq(#state.spans, 200)
		eq(state.spans[1].a, T0 + 11)
	end)

	it("no secret value is read, wherever it is, and none counts", function()
		local R, secret = pure()
		local n, t, s = secret("number"), secret("table"), secret("string")
		falsy(R.IsFarAbove(n, 60))
		falsy(R.IsFarAbove(30, n))
		falsy(R.GroupTrigger(30, t))
		falsy(R.GroupTrigger(30, { n, 39 }))
		truthy(R.GroupTrigger(30, { n, 40 }))
		deepEq({ R.ContextFields(30, { n, 33 }) }, { 30, 33 })
		deepEq({ R.ContextFields(30, t) }, { 30, 30 })
		isNil((R.ContextFields(n, {})))
		falsy(R.ViolatesG(t))
		falsy(R.ViolatesG({ pl = n, gmx = 60 }))
		falsy(R.ViolatesG({ pl = 30, gmx = n }))
		deepEq(R.Violations(t), {})
		deepEq(R.Violations({ { id = 1, pp = n, c = { pl = 30, gmx = 60 } }, { id = 2, pp = 5, c = t } }), {})
		local state = R.New()
		falsy(R.Signal(state, "A1", n))
		falsy(R.SetGroup(state, true, n))
		falsy(R.FlagQuest(state, n, T0, "G"))
		falsy(R.FlagQuest(state, 1, n, "G"))
		isNil(R.FlagWhy({}, n))
		deepEq({ R.WasBoosted(state, n, T0) }, { false })
		deepEq(state, R.New())
		state = spans(R, { { "A1", n, T0 }, { "G", T0, n }, { "A3", T0, T0 + 60 } })
		deepEq({ R.WasBoosted(state, T0, n) }, { true, "A3" }, "an unreadable end is the start")
		local function why(kind, ev, span) return R.Verdict(state, { boost = kind }, ev, span) end
		local c = { pl = 25, gmx = 25 }
		isNil(why("instant", t))
		eq(why("instant", { t = T0, c = t }, t), "BOOST:A3")
		isNil(why("instant", { t = n, c = c }))
		isNil(why("instant", { t = T0 + 90, c = c }, { giver = n }))
		isNil(why("run", { t = T0 + 90, c = c }, { bossVoid = s }))
		isNil(why("quest", { t = T0 + 90, c = c, k = s }, { quest = n }))
		isNil(why("rep", { t = T0 + 90, c = c }, { faction = n }))
		eq(why("encounter", { t = T0 + 30, c = c }, { from = T0, to = n }), "BOOST:A3")
		eq(why("encounter", { t = T0 + 30, c = c }, { from = n, to = n }), "BOOST:A3")
		eq(R.Prune(state, n), 0)
		eq(R.Prune(state, T0), 2)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The eyes
---------------------------------------------------------------------------------------------------------------------
describe("the saved table of the character replaced during the session: the state of the boost", function()
	before_boot(function(M)
		M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
		M.player.level = 25
	end)
	local function B() return NS.Boost end

	-- Gives the character an empty table in place of its own; returns the old one and a copy of what it held.
	local function replace()
		local old = NS.Config:Char()
		NS.Config.db.char = NS.Config.Copy(old)
		NS.Config.db.char.boost = B().New()
		return old, NS.Config.Copy(old)
	end

	local function signalNow()
		Mock.nameplates.Set{ { level = 27, target = "player" }, { level = 50, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.nameplates.Set{}
		Mock.SetCombat(false)
	end

	it("every answer is of the new one at once, and the old one is not written again", function()
		Mock.reputation.Set{ { factionID = 69, standing = 3000, reaction = 4 } }
		Mock.quests.Set{ { questID = 812, level = 25, objectives = { { numRequired = 8 } } } }
		signalNow()
		deepEq({ B():Now() }, { true, "A1" })
		Mock.quests.Progress(812, 1, 3)
		Mock.reputation.Gain(69, 10)
		Mock.Advance(2)
		truthy(B():QuestTainted(812))
		truthy(B():RepTainted(69))
		local t = GetServerTime()
		local instant, quest = { boost = "instant" }, { boost = "quest" }
		eq(B():Judge(instant, { t = t, c = { pl = 25, gmx = 25 } }), "BOOST:A1")
		truthy(B():Reason().remaining > 50)

		local old, held = replace()
		eq(B().State(), NS.Config:Char().boost)
		falsy(B():Now())
		isNil(B():Reason())
		falsy(B():Span(t - 100, t))
		falsy(B():QuestTainted(812))
		falsy(B():RepTainted(69))
		isNil(B():Judge(instant, { t = t, c = { pl = 25, gmx = 25 } }))
		isNil(B():Judge(quest, { t = t, k = "q:812", c = { pl = 25, gmx = 25 } }))
		contains(table.concat(B():DebugLines(), "\n"), "Spans: 0; quest flags: 0; reputation flags: 0")
		-- what happens from now on is written there, and only there
		B():ClearQuest(812)
		B():ClearRep(69)
		signalNow()
		deepEq({ B():Now() }, { true, "A1" })
		Mock.group.Set{ members = { { level = 45 } } }
		deepEq({ B():Now() }, { true, "G" })
		Mock.group.Leave()
		Mock.Advance(70)
		falsy(B():Now())
		eq(#NS.Config:Char().boost.spans, 2)
		deepEq(old, held)
	end)

	it("a reading that waits writes its flag in the one that is there when it is read", function()
		Mock.reputation.Set{ { factionID = 69, standing = 3000, reaction = 4 } }
		Mock.quests.Set{ { questID = 812, level = 25, objectives = { { numRequired = 8 } } } }
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.quests.Progress(812, 1, 3)
		Mock.reputation.Gain(69, 10)
		truthy(NS.Timers:Waiting("boost.quests"))
		truthy(NS.Timers:Waiting("boost.reputation"))
		local old, held = replace()
		Mock.Advance(2)
		eq(NS.Config:Char().boost.quests[812].g, "G")
		eq(NS.Config:Char().boost.reps[69].g, "G")
		deepEq(old, held)
	end)
end)

describe("what the eyes do at a change of the state, and when", function()
	before_boot(function(M)
		M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
		M.player.level = 25
		M.quests.Set{ { questID = 812, level = 25, objectives = { { numRequired = 8 } } } }
		M.reputation.list = { { factionID = 69, standing = 3000, reaction = 4, header = false, name = "Faction" } }
	end)
	local function B() return NS.Boost end

	-- What happens, in order: "before, <is a span running>" for who asked to be warned, and the changes.
	local function told()
		local seen = {}
		B():BeforeChange(function()
			local t = GetServerTime()
			seen[#seen + 1] = "before, " .. tostring((B():Span(t, t)))
		end)
		NS.Bus:On("BOOST_CHANGED", function(boosted, trigger) seen[#seen + 1] = tostring(boosted) .. "/" .. tostring(trigger) end)
		return seen
	end
	local function window()
		Mock.nameplates.Set{ { level = 27, target = "player" }, { level = 60, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.nameplates.Set{}
		Mock.SetCombat(false)
		return B().State().spans[1].b
	end
	local function join(level) Mock.group.Set{ members = { { level = level } } } end

	it("who asked is warned before the state changes, and again before the change is said", function()
		local seen = told()
		join(45)
		deepEq(seen, { "before, false", "before, true", "true/G" })
		for i = #seen, 1, -1 do seen[i] = nil end
		Mock.group.Leave()
		deepEq(seen, { "before, true", "before, false", "false/nil" })
		for i = #seen, 1, -1 do seen[i] = nil end
		window()
		deepEq(seen, { "before, false", "before, true", "true/A1" })
		for i = #seen, 1, -1 do seen[i] = nil end
		Mock.Advance(62)
		deepEq(seen, { "before, false", "false/nil" }, "the time is over: nobody could say it before")
	end)

	it("at level 51 and at the logout too, and not when nothing changes", function()
		T.boot(function(M) M.player.level = 50 end)
		join(60)
		local seen = told()
		Mock.Fire("GROUP_ROSTER_UPDATE")
		Mock.Fire("ZONE_CHANGED_NEW_AREA")
		deepEq(seen, {})
		Mock.Fire("PLAYER_LOGOUT")
		deepEq(seen, { "before, true" })
		Mock.player.level = 51
		Mock.Fire("PLAYER_LEVEL_UP", 51)
		deepEq(seen, { "before, true", "before, true", "before, false", "false/nil" })
	end)

	it("at level 51 every span ends in that second, and no aura is read any more", function()
		T.boot(function(M) M.player.level = 50 end)
		window()
		join(60)
		local calls, real = 0, C_UnitAuras.GetAuraDataByIndex
		C_UnitAuras.GetAuraDataByIndex = function(...) calls = calls + 1 return real(...) end
		Mock.auras.Set{ { auraInstanceID = 1, sourceUnit = "player" } }
		truthy(calls > 0)
		calls = 0
		Mock.Advance(3)
		Mock.player.level = 51
		Mock.Fire("PLAYER_LEVEL_UP", 51)
		for _, s in ipairs(B().State().spans) do eq(s.b, GetServerTime(), s.g) end
		eq(#B().State().spans, 2)
		eq(calls, 0)
	end)

	it("a login closes the G of before, and opens another when the member is still there", function()
		join(45)
		Mock.Advance(5)
		Mock.Reload()
		local spans, now = B().State().spans, GetServerTime()
		deepEq(spans[#spans], { a = now, g = "G" })
		deepEq({ #spans, spans[1].b }, { 2, now })
	end)

	it("one buff of before the fight is one signal, also when a second fight begins in its minute", function()
		Mock.nameplates.Set{ { level = 60, player = true } }
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		Mock.Advance(1)
		Mock.nameplates.Set{}
		Mock.SetCombat(true)
		local b = B().State().spans[1].b
		Mock.SetCombat(false)
		Mock.Advance(30)
		Mock.SetCombat(true)
		eq(B().State().spans[1].b, b)
		eq(#B().State().spans, 1)
	end)

	it("the reason names the highest of those far above, and '??' before every number", function()
		Mock.group.Set{ members = { { level = 41 }, { level = 58 }, { level = 50 } } }
		eq(B():Reason().helper, 58)
		Mock.group.Set{ members = { { level = 41 }, { level = -1 }, { level = 58 } } }
		eq(B():Reason().helper, -1)
	end)

	it("says the end of a window once, half a second after its minute", function()
		local at = {}
		NS.Bus:On("BOOST_CHANGED", function() at[#at + 1] = Mock.clock.epoch end)
		window()
		Mock.Advance(65)
		eq(#at, 2)
		truthy(at[2] - at[1] > 60.3 and at[2] - at[1] < 60.7, tostring(at[2] - at[1]))
	end)

	it("a buff counts for a fight that begins within its minute, the last second included", function()
		for wait, counts in pairs({ [60] = true, [61] = false }) do
			T.boot(function(M) M.player.level = 25 end)
			Mock.nameplates.Set{ { level = 60, player = true } }
			Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
			Mock.StepClock(wait)
			Mock.SetCombat(true)
			eq(B():Now(), counts, wait .. " s")
		end
	end)

	it("reads the quest log at once when the window may be over before a reading that waits", function()
		for late, atOnce in pairs({ [1.5] = true, [2.5] = false }) do   -- seconds before the end; the client's clock says whole ones
			T.boot(function(M)
				M.player.level = 25
				M.quests.Set{ { questID = 812, level = 25, objectives = { { numRequired = 8 } } } }
			end)
			local b = window()
			Mock.Advance(b - Mock.clock.epoch - late)
			Mock.quests.Progress(812, 1, 3)
			eq(B().State().quests[812] ~= nil, atOnce, late .. " s")
			eq(NS.Timers:Waiting("boost.quests") == true, not atOnce, late .. " s")
		end
	end)

	it("a gain of reputation that waits is flagged with the trigger it was made under, and at the end of the window", function()
		window()
		Mock.reputation.Gain(69, 10)
		join(45)
		deepEq({ B():Now() }, { true, "G" })
		eq(B().State().reps[69].g, "A1")
		Mock.group.Leave()
		Mock.Advance(70)
		falsy(B():Now())
		B():ClearRep(69)
		window()
		Mock.reputation.list[1].standing = 3500   -- the client has not said it when the window ends
		Mock.Advance(62)
		falsy(B():Now())
		eq(B().State().reps[69].g, "A1")
	end)

	it("a gain of reputation that waits is not lost at the logout", function()
		join(45)
		Mock.reputation.Gain(69, 10)
		isNil(B().State().reps[69])
		Mock.Fire("PLAYER_LOGOUT")
		eq(B().State().reps[69].g, "G")
	end)

	it("forgets nothing, and raises nothing, for an id that is none or cannot be read", function()
		join(45)
		Mock.quests.Progress(812, 1, 3)
		Mock.reputation.Gain(69, 10)
		Mock.Advance(2)
		local held = NS.Config.Copy(B().State())
		for _, name in ipairs({ "ClearQuest", "QuestAccepted", "ClearRep" }) do
			for _, id in ipairs({ 0 / 0, "812", Mock.Secret(812), false }) do B()[name](B(), id or nil) end
		end
		deepEq(B().State(), held)
		truthy(held.quests[812] and held.reps[69])
	end)

	it("counts a level-up with a level that cannot be read for nothing", function()
		join(45)
		Mock.Fire("PLAYER_LEVEL_UP", Mock.Secret(26))
		deepEq({ B():Now() }, { true, "G" })
		eq(B():Context().pl, 25)
		eq(#Mock.errors, 0)
	end)

	it("in read-only mode the state lives in the session, also when the saved one is good", function()
		T.boot(function(M)
			M.player.level = 25
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99, boost = { spans = {}, quests = {}, reps = {} } } }
		end)
		truthy(NS.Config:IsReadOnly("char"))
		notNil(NS.Config:Char().boost)
		join(45)
		truthy(B():Now())
		deepEq(NS.Config:Char().boost.spans, {})
		ne(B().State(), NS.Config:Char().boost)
	end)
end)
