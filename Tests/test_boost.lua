-- Domain/Boost.lua (M1.9, SPEC-01 §9.7.14, SPEC-02 §8.6, §8.7, SPEC-11 Q12, Q13): the BOOSTED state with trigger G
-- (group levels, -1 as "+10") and the assist signals A1-A4, the 60 s window, the verdict per kind of event, the quest
-- and reputation flags, the context fields pl and gmx, the one-time events that stay consumed, and the acceptance
-- cases A15-A19 of SPEC-10 §20. New in Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC. Mock.Advance runs the timers (frames of 0.1 s); Mock.StepClock jumps.
-- These tests count the timers of one module, so no tracker and no import of the first start runs beside it.
before_boot(function(M)
	M.features = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false }
end)

local T0 = 1767225600

-- The only timer that waits is the one of the time played (Core/Played.lua), which every session has.
local function noTimer()
	NS.Timers:Cancel("played.ask")
	NS.Timers:Cancel("played.count")
	eq(NS.Timers:DebugLines()[1], "Timers: 0 waiting, 0 error(s)")
end

local function B() return NS.Boost end
local function S() return NS.Boost.State() end
local function L() return NS.Ledger end
local function now() return GetServerTime() end
local function rule(id) return NS.Ruleset.Rule(1, id) end

-- Records BOOST_CHANGED as "boosted/trigger" strings.
local function changes()
	local seen = {}
	NS.Bus:On("BOOST_CHANGED", function(boosted, trigger) seen[#seen + 1] = tostring(boosted) .. "/" .. tostring(trigger) end)
	return seen
end

local function level(n) return function(M) M.player.level = n end end

-- A fresh pure state with the given spans.
local function withSpans(spans)
	local state = NS.Boost.New()
	for i, s in ipairs(spans or {}) do state.spans[i] = s end
	return state
end

local function warnings() return table.concat(NS.Log.Lines(nil, "warn"), "\n") end

---------------------------------------------------------------------------------------------------------------------
describe("the level test (pure)", function()
	it("counts 10 or more levels above, and -1 as 10 or more", function()
		truthy(B().IsFarAbove(30, 40))
		truthy(B().IsFarAbove(30, 60))
		falsy(B().IsFarAbove(30, 39), "a difference of 9 is not enough (A16)")
		falsy(B().IsFarAbove(30, 30))
		falsy(B().IsFarAbove(30, 20))
		truthy(B().IsFarAbove(30, -1), "a '??' level counts as +10 (V19)")
		truthy(B().IsFarAbove(1, 11))
		falsy(B().IsFarAbove(1, 10))
	end)

	it("is off from level 51: the level cap is 60", function()
		truthy(B().IsFarAbove(50, 60))
		truthy(B().IsFarAbove(50, -1))
		falsy(B().IsFarAbove(51, 61))
		falsy(B().IsFarAbove(51, -1))
		falsy(B().IsFarAbove(60, -1))
		eq(B().MAX_LEVEL, 50)
		truthy(B().IsFarAbove(55, 65, 60), "a limit given by the caller")
		falsy(B().IsFarAbove(45, -1, 40))
		eq(B().LEVEL_GAP, 10)
		eq(B().ASSIST_WINDOW, 60, "Q12")
		eq(B().SCAN_HZ, 2)
	end)

	it("answers false for unknown, bad or secret levels, without an error", function()
		for _, bad in ipairs({ { nil, 60 }, { 30, nil }, { 0, 60 }, { -1, 60 }, { 30, 0 }, { 30, -2 }, { "30", 60 },
			{ 30, "60" }, { 0 / 0, 60 }, { 30, 0 / 0 }, { math.huge, 60 }, { 30, math.huge }, { {}, 60 } }) do
			falsy(B().IsFarAbove(bad[1], bad[2]), tostring(bad[1]) .. ", " .. tostring(bad[2]))
		end
		falsy(B().IsFarAbove(Mock.Secret(30), 60))
		falsy(B().IsFarAbove(30, Mock.Secret(60)))
		falsy(B().IsFarAbove(Mock.SECRET, Mock.SECRET))
	end)
end)

describe("trigger G and the context fields (pure)", function()
	it("needs one member 10+ above", function()
		falsy(B().GroupTrigger(30, {}))
		falsy(B().GroupTrigger(30, { 39, 20, 35 }))
		truthy(B().GroupTrigger(30, { 20, 40 }))
		truthy(B().GroupTrigger(30, { false, -1 }), "an unknown member is skipped, a '??' one counts")
		falsy(B().GroupTrigger(30, { false, false }))
		falsy(B().GroupTrigger(51, { 61, -1, 60 }), "never at 51 or more")
		truthy(B().GroupTrigger(50, { 60 }))
		falsy(B().GroupTrigger(nil, { 60 }), "the player's level unknown: nothing to compare")
	end)

	it("skips secret members and bad lists", function()
		falsy(B().GroupTrigger(30, { Mock.Secret(60) }))
		truthy(B().GroupTrigger(30, { Mock.Secret(60), 45 }))
		falsy(B().GroupTrigger(30, Mock.SECRET))
		falsy(B().GroupTrigger(30, nil))
		falsy(B().GroupTrigger(30, "60"))
	end)

	it("gives pl and gmx: the group's highest level, the player included, -1 for a '??'", function()
		deepEq({ B().ContextFields(30, {}) }, { 30, 30 })
		deepEq({ B().ContextFields(30, nil) }, { 30, 30 })
		deepEq({ B().ContextFields(30, { 45, 20 }) }, { 30, 45 })
		deepEq({ B().ContextFields(45, { 30 }) }, { 45, 45 }, "the helper's own level when it is the highest")
		deepEq({ B().ContextFields(30, { -1, 45 }) }, { 30, -1 })
		deepEq({ B().ContextFields(30, { 45, -1, 50 }) }, { 30, -1 })
		deepEq({ B().ContextFields(30, { false, Mock.Secret(60), 33 }) }, { 30, 33 })
		deepEq({ B().ContextFields(60, { -1 }) }, { 60, -1 })
		local pl, gmx = B().ContextFields(nil, { 40 })
		isNil(pl)
		eq(gmx, 40)
		pl, gmx = B().ContextFields(Mock.SECRET, Mock.SECRET)
		isNil(pl)
		isNil(gmx)
	end)

	it("tells the events whose context breaks G (what a peer recomputes)", function()
		truthy(B().ViolatesG({ pl = 30, gmx = 40 }))
		truthy(B().ViolatesG({ pl = 30, gmx = -1 }))
		falsy(B().ViolatesG({ pl = 30, gmx = 39 }))
		falsy(B().ViolatesG({ pl = 51, gmx = -1 }))
		falsy(B().ViolatesG({ pl = 30 }))
		falsy(B().ViolatesG({}))
		falsy(B().ViolatesG(nil))
		falsy(B().ViolatesG(Mock.SECRET))
		falsy(B().ViolatesG({ pl = Mock.SECRET, gmx = 60 }))
	end)
end)

describe("the window and the spans (pure)", function()
	it("an assist signal keeps the state for the 60 s after it", function()
		local state = B().New()
		truthy(B().Signal(state, "A1", T0))
		deepEq({ B().IsBoosted(state, T0) }, { true, "A1" })
		deepEq({ B().IsBoosted(state, T0 + 59) }, { true, "A1" })
		deepEq({ B().IsBoosted(state, T0 + 59.9) }, { true, "A1" })
		deepEq({ B().IsBoosted(state, T0 + 60) }, { false })
		eq(state.spans[1].b, T0 + 60)
		deepEq({ B().IsBoosted(state, T0 - 1) }, { false }, "nothing before the signal")
	end)

	it("a new signal inside the window extends the same span", function()
		local state = B().New()
		B().Signal(state, "A2", T0)
		B().Signal(state, "A2", T0 + 30)
		B().Signal(state, "A2", T0 + 10)   -- an earlier end never shortens it
		eq(#state.spans, 1)
		eq(state.spans[1].b, T0 + 90)
		truthy(B().IsBoosted(state, T0 + 89))
		falsy(B().IsBoosted(state, T0 + 90))
	end)

	it("a signal after the window opens a new span", function()
		local state = B().New()
		B().Signal(state, "A1", T0)
		B().Signal(state, "A1", T0 + 60)
		eq(#state.spans, 2, "the window had just closed")
		B().Signal(state, "A1", T0 + 200)
		falsy(B().WasBoosted(state, T0 + 120, T0 + 199.9), "a gap between two windows")
	end)

	it("takes only A1, A2 and A3 as signals, and a valid time", function()
		local state = B().New()
		for _, bad in ipairs({ "G", "A4", "X", "", 1 }) do falsy(B().Signal(state, bad, T0), tostring(bad)) end
		falsy(B().Signal(state, "A1", nil))
		falsy(B().Signal(state, "A1", 0 / 0))
		falsy(B().Signal(state, "A1", Mock.SECRET))
		falsy(B().Signal(nil, "A1", T0))
		falsy(B().Signal({}, "A1", T0))
		eq(#state.spans, 0)
	end)

	it("G stays open until the group changes, once", function()
		local state = B().New()
		B().SetGroup(state, true, T0)
		B().SetGroup(state, true, T0 + 5)
		eq(#state.spans, 1)
		isNil(state.spans[1].b)
		truthy(B().IsBoosted(state, T0 + 100000), "open: no end")
		B().SetGroup(state, false, T0 + 100)
		eq(state.spans[1].b, T0 + 100)
		B().SetGroup(state, false, T0 + 200)
		eq(state.spans[1].b, T0 + 100, "closing twice changes nothing")
		truthy(B().IsBoosted(state, T0 + 99))
		falsy(B().IsBoosted(state, T0 + 100), "closed at 100: an event of that second after the change counts")
	end)

	it("an interval that crossed a span counts, with G first when several triggers hold", function()
		local state = withSpans({ { a = T0 + 10, b = T0 + 20, g = "A3" }, { a = T0 + 15, b = T0 + 18, g = "G" },
			{ a = T0 + 16, b = T0 + 40, g = "A1" } })
		deepEq({ B().WasBoosted(state, T0, T0 + 10) }, { true, "A3" }, "touching the start")
		deepEq({ B().WasBoosted(state, T0 + 17, T0 + 17) }, { true, "G" })
		deepEq({ B().WasBoosted(state, T0 + 19, T0 + 25) }, { true, "A1" })
		deepEq({ B().WasBoosted(state, T0, T0 + 100) }, { true, "G" })
		deepEq({ B().WasBoosted(state, T0 + 41, T0 + 100) }, { false })
		deepEq({ B().WasBoosted(state, T0 + 30, T0 + 1) }, { true, "A1" }, "an end before the start is the start")
		deepEq({ B().WasBoosted(state, nil, T0) }, { false })
	end)

	it("skips spans that are not valid (hand-edited data)", function()
		local state = withSpans({ { a = T0, b = T0 - 5, g = "A1" }, { a = "x", g = "G" }, { a = T0, g = "Z" }, 7,
			{ a = Mock.SECRET, g = "G" }, { a = T0, b = Mock.SECRET, g = "A1" } })
		deepEq({ B().IsBoosted(state, T0) }, { false })
	end)

	it("ends every running span (level 51)", function()
		local state = B().New()
		B().SetGroup(state, true, T0)
		B().Signal(state, "A1", T0 + 10)
		B().EndAll(state, T0 + 20)
		falsy(B().IsBoosted(state, T0 + 21))
		truthy(B().WasBoosted(state, T0, T0 + 20), "the past stays")
	end)
end)

describe("the verdict per kind of event (pure, §8.6.2)", function()
	local function boosted(from, to, g) return withSpans({ { a = from, b = to, g = g or "A1" } }) end
	local function ev(t, c, k) return { t = t, c = c or { pl = 25, gmx = 25 }, k = k } end

	it("instant: BOOSTED at the moment of the event", function()
		local state = boosted(T0, T0 + 60)
		eq(B().Verdict(state, rule("PAT_AREA"), ev(T0 + 30)), "BOOST:A1")
		isNil(B().Verdict(state, rule("PAT_AREA"), ev(T0 + 60)))
		isNil(B().Verdict(state, rule("PAT_AREA"), ev(T0 - 1)))
		eq(B().Verdict(state, rule("ART_CRAFT"), ev(T0 + 1)), "BOOST:A1", "Artisan at the moment of the craft")
		eq(B().Verdict(state, rule("VAN_HK"), ev(T0 + 1)), "BOOST:A1", "PvP at the HK")
	end)

	it("encounter: BOOSTED at any moment between ENCOUNTER_START and ENCOUNTER_END", function()
		local state = boosted(T0 + 100, T0 + 110)
		eq(B().Verdict(state, rule("DEL_BOSS"), ev(T0 + 300), { from = T0 + 50, to = T0 + 300 }), "BOOST:A1")
		isNil(B().Verdict(state, rule("DEL_BOSS"), ev(T0 + 300), { from = T0 + 200, to = T0 + 300 }),
			"boosted before the pull only")
		isNil(B().Verdict(state, rule("DEL_BOSS"), ev(T0 + 99), { from = T0, to = T0 + 99 }))
		eq(B().Verdict(state, rule("DEL_FIRST_KILL"), ev(T0 + 120), { from = T0 + 105 }), "BOOST:A1",
			"no end: the event's time")
		eq(B().Verdict(state, rule("DEL_BOSS"), ev(T0 + 105)), "BOOST:A1", "no span: the moment of the kill")
	end)

	it("run: a boss of the run was voided by boost", function()
		local state = B().New()
		eq(B().Verdict(state, rule("DEL_CLEAR"), ev(T0), { bossVoid = "BOOST:G" }), "BOOST:G")
		eq(B().Verdict(state, rule("DEL_FULL_CLEAR"), ev(T0), { bossVoid = "BOOST:A2" }), "BOOST:A2")
		isNil(B().Verdict(state, rule("DEL_CLEAR"), ev(T0), { bossVoid = "ALT" }), "only an anti-boost reason")
		isNil(B().Verdict(state, rule("DEL_CLEAR"), ev(T0), { bossVoid = Mock.SECRET }))
		isNil(B().Verdict(state, rule("DEL_CLEAR"), ev(T0)))
		eq(B().Verdict(boosted(T0, T0 + 5), rule("DEL_PROGRESS"), ev(T0 + 1)), "BOOST:A1")
	end)

	it("quest: BOOSTED at the turn-in, or an objective advanced while BOOSTED", function()
		local state = boosted(T0, T0 + 60)
		eq(B().Verdict(state, rule("ADV_QUEST"), ev(T0 + 10, nil, "q:812")), "BOOST:A1", "at the turn-in")
		isNil(B().Verdict(state, rule("ADV_QUEST"), ev(T0 + 100, nil, "q:812")))
		truthy(B().FlagQuest(state, 812, T0 + 20, "A1"))
		eq(B().Verdict(state, rule("ADV_QUEST"), ev(T0 + 1000, nil, "q:812")), "BOOST:A1", "from the contextKey")
		eq(B().Verdict(state, rule("ADV_QUEST"), ev(T0 + 1000, nil, "qr:812@123")), "BOOST:A1", "a repeatable quest")
		eq(B().Verdict(state, rule("ADV_STORY"), ev(T0 + 1000, nil, "story:3"), { quest = 812 }), "BOOST:A1")
		isNil(B().Verdict(state, rule("ADV_QUEST"), ev(T0 + 1000, nil, "q:813")))
		B().FlagQuest(state, 812, T0 + 30, "G")
		eq(state.quests[812].g, "A1", "the first trigger stays")
		falsy(B().FlagQuest(state, "812", T0, "A1"))
		falsy(B().FlagQuest(state, 900, T0, "X"))
	end)

	it("rep: the standing came with reputation gained while BOOSTED", function()
		local state = B().New()
		isNil(B().Verdict(state, rule("ADV_REP_STANDING"), ev(T0), { faction = 69 }))
		B().FlagRep(state, 69, T0, "G")
		eq(B().Verdict(state, rule("ADV_REP_STANDING"), ev(T0 + 5000), { faction = 69 }), "BOOST:G")
		isNil(B().Verdict(state, rule("ADV_REP_STANDING"), ev(T0 + 5000), { faction = 70 }))
		isNil(B().Verdict(state, rule("ADV_REP_STANDING"), ev(T0 + 5000)))
	end)

	it("G from the event's own context, and A4 from the giver, before the kind", function()
		local state = B().New()
		eq(B().Verdict(state, rule("PAT_AREA"), ev(T0, { pl = 30, gmx = 45 })), "BOOST:G")
		eq(B().Verdict(state, rule("DEL_BOSS"), ev(T0, { pl = 30, gmx = -1 }), { from = T0 }), "BOOST:G")
		eq(B().Verdict(state, rule("MER_TRADE"), ev(T0, { pl = 25, gmx = 25 }), { giver = 60 }), "BOOST:A4")
		eq(B().Verdict(state, rule("MER_TRADE"), ev(T0, { pl = 25, gmx = 25 }), { giver = -1 }), "BOOST:A4")
		isNil(B().Verdict(state, rule("MER_TRADE"), ev(T0, { pl = 25, gmx = 25 }), { giver = 34 }))
		isNil(B().Verdict(state, rule("MER_TRADE"), ev(T0, { pl = 25, gmx = 25 }), { giver = Mock.SECRET }))
	end)

	it("never voids a player above level 50, nor a backfill event", function()
		local state = boosted(T0, T0 + 60, "G")
		isNil(B().Verdict(state, rule("PAT_AREA"), ev(T0 + 1, { pl = 51, gmx = -1 })))
		isNil(B().Verdict(state, rule("MER_TRADE"), ev(T0 + 1, { pl = 55, gmx = 55 }), { giver = 60 }))
		isNil(B().Verdict(state, rule("ADV_QUEST"), { t = T0 + 1, c = { pl = 20, gmx = 60 }, src = "BF", k = "q:1" }))
		eq(B().Verdict(state, rule("PAT_AREA"), ev(T0 + 1, { pl = 50, gmx = 50 })), "BOOST:G")
	end)

	it("never raises on bad or secret input", function()
		local state = boosted(T0, T0 + 60)
		local inputs = { nil, Mock.SECRET, {}, 5, "x" }
		for _, a in ipairs(inputs) do
			for _, b in ipairs(inputs) do
				B().Verdict(a, b, ev(T0), b)
				B().Verdict(state, rule("ADV_QUEST"), a, b)
				B().Verdict(state, rule("ADV_QUEST"), { t = a, c = b, k = a })
				B().Verdict(state, rule("DEL_BOSS"), ev(T0), { from = a, to = b })
				B().WasBoosted(a, b, b)
				B().Violations(a)
				B().Prune(a, b)
				B().ContextFields(a, b)
				B().FlagRep(a, b, T0, "G")
			end
		end
		isNil(B().Verdict(state, nil, ev(T0)), "an unknown rule")
	end)
end)

describe("the audit of a profile (pure, A19)", function()
	it("lists the counted events whose context breaks G", function()
		local events = {
			{ id = "a", pp = 45, c = { pl = 30, gmx = 30 } },
			{ id = "b", pp = 45, c = { pl = 30, gmx = 45 } },           -- full points with a level 45 in the group
			{ id = "c", pp = 0, why = "BOOST:G", c = { pl = 30, gmx = 45 } },   -- voided: fine
			{ id = "d", pp = 10, c = { pl = 30, gmx = -1 } },
			{ id = "e", pp = 10, c = { pl = 55, gmx = -1 } },           -- the rule is off at 55
			{ id = "f", pp = 10, c = { pl = 20, gmx = 60 }, src = "BF" },   -- backfill: unknowable
			{ id = "g", pp = 0, c = { pl = 30, gmx = 45 } },            -- no points
			{ id = "h", pp = 45, c = { pl = 30, gmx = 39 } },
		}
		deepEq(B().Violations(events), { "b", "d" })
		deepEq(B().Violations({}), {})
		deepEq(B().Violations(nil), {})
	end)
end)

describe("pruning the saved state (pure)", function()
	it("drops old closed spans, bad entries and what is past the limits", function()
		local state = withSpans({ { a = T0 - 90000, b = T0 - 87000, g = "A1" }, { a = T0 - 90000, g = "G" },
			{ a = T0 - 100, b = T0 - 50, g = "A3" }, { a = "bad" } })
		state.quests[812] = { t = T0, g = "A1" }
		state.quests[813] = T0
		state.quests.x = { t = T0, g = "A1" }
		state.reps[69] = { t = T0, g = "Q" }
		eq(B().Prune(state, T0), 5)
		eq(#state.spans, 2)
		isNil(state.spans[1].b, "an open span stays")
		eq(state.spans[2].g, "A3")
		deepEq(state.quests, { [812] = { t = T0, g = "A1" } })
		deepEq(state.reps, {})
	end)

	it("keeps the newest spans and flags", function()
		local state = B().New()
		for i = 1, B().MAX_SPANS + 30 do B().Signal(state, "A1", T0 + i * 100) end
		eq(#state.spans, B().MAX_SPANS, "Signal keeps the limit")
		eq(state.spans[B().MAX_SPANS].a, T0 + (B().MAX_SPANS + 30) * 100)
		for i = 1, B().MAX_FLAGS + 5 do B().FlagQuest(state, i, T0 + i, "G") end
		B().Prune(state, T0 + 100000)
		local n = 0
		for _ in pairs(state.quests) do n = n + 1 end
		eq(n, B().MAX_FLAGS)
		isNil(state.quests[1], "the oldest went")
		notNil(state.quests[B().MAX_FLAGS + 5])
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("trigger G in the game", function()
	before_boot(level(30))

	it("starts idle: no state, no timer", function()
		deepEq({ NS.Boost:Now() }, { false })
		noTimer()
		for _, event in ipairs(B().EVENTS) do truthy(B().registered[event], event) end
	end)

	it("a member 10+ above makes BOOSTED, leaving the group ends it", function()
		local seen = changes()
		Mock.group.Set{ members = { { name = "Helper", level = 45 } } }
		deepEq({ NS.Boost:Now() }, { true, "G" })
		Mock.group.Leave()
		deepEq({ NS.Boost:Now() }, { false })
		deepEq(seen, { "true/G", "false/nil" })
		eq(#S().spans, 1)
		notNil(S().spans[1].b)
	end)

	it("a difference of 9 is not enough (A16), a '??' member is (V19)", function()
		Mock.group.Set{ members = { { level = 39 }, { level = 20 } } }
		falsy(NS.Boost:Now())
		Mock.group.SetLevel(2, -1)
		deepEq({ NS.Boost:Now() }, { true, "G" })
	end)

	it("follows the members' levels and the player's level-up", function()
		Mock.group.Set{ members = { { level = 39 } } }
		falsy(NS.Boost:Now())
		Mock.group.SetLevel(1, 40)
		truthy(NS.Boost:Now(), "UNIT_LEVEL of the member")
		Mock.player.level = 31
		Mock.Fire("PLAYER_LEVEL_UP", 31)
		falsy(NS.Boost:Now(), "40 is now only 9 above")
	end)

	it("uses the level of PLAYER_LEVEL_UP before UnitLevel says it", function()
		Mock.group.Set{ members = { { level = 40 } } }
		truthy(NS.Boost:Now())
		Mock.Fire("PLAYER_LEVEL_UP", 31)   -- UnitLevel still answers 30
		falsy(NS.Boost:Now())
		eq(NS.Boost:Context().pl, 31)
	end)

	it("counts a member far away or offline", function()
		Mock.group.Set{ members = { { level = 60, connected = false } } }
		truthy(NS.Boost:Now())
	end)

	it("counts in a raid", function()
		Mock.group.Set{ raid = true, members = { { level = 32 }, { level = 31 }, { level = 41, subgroup = 4 } } }
		deepEq({ NS.Boost:Now() }, { true, "G" })
	end)

	it("skips secret levels without an error", function()
		Mock.group.secretLevels = true
		Mock.group.Set{ members = { { level = 60 } } }
		falsy(NS.Boost:Now())
		eq(NS.Boost:Context().gmx, 30)
		Mock.group.secretLevels = false
		Mock.group.SetLevel(1, 60)
		truthy(NS.Boost:Now())
	end)

	it("gives the context fields of every event", function()
		deepEq(NS.Boost:Context(), { pl = 30, gmx = 30 })
		Mock.group.Set{ members = { { level = 45 }, { level = 20 } } }
		deepEq(NS.Boost:Context(), { pl = 30, gmx = 45 })
		Mock.group.SetLevel(2, -1)
		deepEq(NS.Boost:Context(), { pl = 30, gmx = -1 })
		deepEq(NS.Boost:Context(28), { pl = 28, gmx = -1 }, "a level given by the tracker")
	end)

	it("survives a /reload while the member stays, and ends after it when the member left", function()
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.Reload()
		truthy(NS.Boost:Now())
		Mock.group.Leave()
		falsy(NS.Boost:Now())
		Mock.Reload()
		falsy(NS.Boost:Now())
		for _, s in ipairs(S().spans) do notNil(s.b, "no span left open") end
	end)

	it("writes only to the session in read-only mode", function()
		T.boot(function(M)
			M.player.level = 30
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99 } }
		end)
		truthy(NS.Config:IsReadOnly("char"))
		Mock.group.Set{ members = { { level = 45 } } }
		truthy(NS.Boost:Now())
		ne(S(), AzerothPrestigeCharDB.boost)
	end)
end)

describe("level 51 or more is never BOOSTED", function()
	before_boot(level(51))

	-- Every trigger at once: a group with "??" and 60 members, a helper attacking the target, a buff in combat.
	local function everything()
		Mock.group.Set{ members = { { level = -1 }, { level = 61 } } }
		Mock.nameplates.Set{ { level = 52 }, { level = -1, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.auras.Set{ { auraInstanceID = 5, sourceUnit = "nameplate2" } }
		Mock.Advance(2)
	end

	it("from 51 to 60, whatever happens", function()
		for l = 51, 60 do
			T.boot(level(l))
			local seen = changes()
			everything()
			deepEq({ NS.Boost:Now() }, { false }, "level " .. l)
			falsy(NS.Timers:Waiting("boost.scan"), "no scan at level " .. l)
			isNil(NS.Boost:TradeFrom(-1))
			deepEq(seen, {})
			local ev = L():Record("ADV_QUEST", "q:" .. l, { l = l })
			isNil(ev.why, "level " .. l)
			eq(ev.c.gmx, -1, "the context still says who was there")
			deepEq(B().Violations({ ev }), {})
		end
	end)

	it("level 50 is the last one the rule covers", function()
		T.boot(level(50))
		everything()
		deepEq({ NS.Boost:Now() }, { true, "G" })
		truthy(NS.Timers:Waiting("boost.scan"))
	end)

	it("reaching 51 ends every running window at once", function()
		T.boot(level(50))
		everything()
		Mock.group.Leave()
		deepEq({ NS.Boost:Now() }, { true, "A1" }, "A1 still running")
		local seen = changes()
		Mock.player.level = 51
		Mock.Fire("PLAYER_LEVEL_UP", 51)
		deepEq({ NS.Boost:Now() }, { false })
		deepEq(seen, { "false/nil" })
		Mock.Advance(1)
		falsy(NS.Timers:Waiting("boost.scan"), "the scan stops on its next tick")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("A1 and A2: the nameplate scan", function()
	before_boot(level(25))

	-- A mob of level 27 the player targets, and an out-of-group player of level `helper` that `targets`.
	local function scene(helper, targets, extra)
		local p = { level = helper, player = true, target = targets }
		for k, v in pairs(extra or {}) do p[k] = v end
		Mock.nameplates.Set{ { level = 27, target = "player" }, p }
		Mock.nameplates.SetTarget(1)
	end

	it("A1: a helper 10+ above in combat targets your target", function()
		local seen = changes()
		scene(50, "target")
		Mock.SetCombat(true)
		truthy(NS.Timers:Waiting("boost.scan"))
		Mock.Advance(0.6)
		deepEq({ NS.Boost:Now() }, { true, "A1" })
		deepEq(seen, { "true/A1" })
	end)

	it("A1: a helper targets you", function()
		scene(40, "player")
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		deepEq({ NS.Boost:Now() }, { true, "A1" })
	end)

	it("A1: a '??' helper counts", function()
		scene(-1, "target")
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		truthy(NS.Boost:Now())
	end)

	it("not A1: 9 levels, a mob, a member, out of combat, another target", function()
		local cases = {
			{ 34, "target" },
			{ 50, "target", { player = false } },
			{ 50, "target", { inGroup = true } },
			{ 50, "target", { combat = false } },
			{ 50, "nameplate1" },        -- it targets the mob's plate... which is your target: see below
			{ 50, nil },
		}
		for i, case in ipairs(cases) do
			T.boot(level(25))
			scene(case[1], case[2], case[3])
			if i == 5 then Mock.nameplates.SetTarget(nil) end   -- no target of yours: nothing to share
			Mock.SetCombat(true)
			Mock.Advance(1)
			falsy(NS.Boost:Now(), "case " .. i)
		end
	end)

	it("A2: your target is attacking an out-of-group player 10+ above", function()
		Mock.nameplates.Set{ { level = 27, target = "nameplate2" }, { level = 45, player = true, combat = false } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		deepEq({ NS.Boost:Now() }, { true, "A2" })
	end)

	it("not A2: the target attacks you, a member, or a player 9 above", function()
		local cases = {
			{ { level = 27, target = "player" } },
			{ { level = 27, target = "party1" } },
			{ { level = 27, target = "nameplate2" }, { level = 34, player = true } },
		}
		for i, plates in ipairs(cases) do
			T.boot(level(25))
			Mock.group.Set{ members = { { level = 30 } } }
			Mock.nameplates.Set(plates)
			Mock.nameplates.SetTarget(1)
			Mock.SetCombat(true)
			Mock.Advance(1)
			falsy(NS.Boost:Now(), "case " .. i)
		end
	end)

	it("lasts 60 s after the last signal (Q12), then ends with BOOST_CHANGED", function()
		local seen = changes()
		scene(50, "target")
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		local last = now()
		Mock.nameplates.Set{ { level = 27 } }   -- the helper leaves
		Mock.SetCombat(false)
		Mock.Advance(55)
		truthy(NS.Boost:Now(), "still inside the window, out of combat too")
		Mock.Advance(7)
		falsy(NS.Boost:Now())
		deepEq(seen, { "true/A1", "false/nil" })
		eq(S().spans[1].b, last + 60)
		noTimer()
	end)

	it("a helper that stays keeps extending the window", function()
		scene(50, "target")
		Mock.SetCombat(true)
		Mock.Advance(150)
		truthy(NS.Boost:Now())
		eq(#S().spans, 1, "one span")
		truthy(S().spans[1].b >= now() + 59)
	end)

	it("scans at 2 Hz only in combat", function()
		scene(50, "target")
		falsy(NS.Timers:Waiting("boost.scan"), "out of combat")
		Mock.Advance(5)
		falsy(NS.Boost:Now())
		Mock.SetCombat(true)
		contains(table.concat(NS.Timers:DebugLines(), "\n"), "boost.scan: every 0.5 s")
		Mock.SetCombat(false)
		falsy(NS.Timers:Waiting("boost.scan"))
	end)

	it("does not scan inside an instance", function()
		for _, kind in ipairs({ "party", "raid", "pvp", "arena", "scenario" }) do
			T.boot(level(25))
			Mock.SetInstance(kind)
			scene(50, "target")
			Mock.SetCombat(true)
			Mock.Advance(1)
			falsy(NS.Timers:Waiting("boost.scan"), kind)
			falsy(NS.Boost:Now(), kind)
		end
	end)

	it("stops on its next tick when the player enters an instance", function()
		scene(50, "target")
		Mock.SetCombat(true)
		truthy(NS.Timers:Waiting("boost.scan"))
		Mock.SetInstance("party")
		Mock.Advance(1)
		falsy(NS.Timers:Waiting("boost.scan"))
	end)

	it("never raises with secret answers, and finds nothing", function()
		for _, path in ipairs({ "UnitLevel", "UnitIsUnit", "UnitIsPlayer", "C_NamePlate.GetNamePlates" }) do
			T.boot(level(25))
			scene(50, "target")
			Mock.HideReturns(path)
			Mock.SetCombat(true)
			Mock.Advance(1)
			falsy(NS.Boost:Now(), path)
		end
	end)

	it("counts a client that does not say whether there is a fight as in a fight (L.6)", function()
		Mock.HideReturns("InCombatLockdown")
		NS.Restrictions.Refresh()
		truthy(NS.Restrictions.InCombat())
		truthy(NS.Timers:Waiting("boost.scan"))
	end)

	it("never raises under every restriction (lockdown)", function()
		scene(50, "target")
		Mock.ForceRestrictions(true)
		Mock.SetCombat(true)
		Mock.Advance(1)
		truthy(NS.Boost:Now(), "the scan reads only what Compat lets through")
		Mock.HideReturns("UnitAffectingCombat")
		Mock.HideReturns("UnitInParty")
		Mock.Advance(1)
		truthy(NS.Boost:Now(), "unknown combat or group state does not hide a helper")
	end)

	it("keeps the window through a /reload", function()
		scene(50, "target")
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.nameplates.Set{ { level = 27 } }
		Mock.SetCombat(false)
		Mock.Advance(20)
		Mock.Reload()
		deepEq({ NS.Boost:Now() }, { true, "A1" })
		truthy(NS.Timers:Waiting("boost"), "the expiry timer again")
		Mock.Advance(45)
		falsy(NS.Boost:Now())
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("A3: buffs and heals from out of the group", function()
	before_boot(level(25))

	local function helperPlate(lvl) Mock.nameplates.Set{ { level = lvl or 60, player = true } } end

	it("A18: a buff received in town out of combat has no effect", function()
		local seen = changes()
		helperPlate(60)
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		falsy(NS.Boost:Now())
		Mock.Advance(65)
		Mock.SetCombat(true)
		falsy(NS.Boost:Now(), "combat long after the buff")
		Mock.Advance(5)
		Mock.Fire("UNIT_AURA", "player", { isFullUpdate = true })
		falsy(NS.Boost:Now(), "the same aura is not new")
		deepEq(seen, {})
		eq(L():Record("PAT_AREA", "area:1").pp, 25, "full points")
	end)

	it("an aura applied in combat counts at once, for 60 s", function()
		helperPlate(60)
		Mock.SetCombat(true)
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		deepEq({ NS.Boost:Now() }, { true, "A3" })
		local t = now()
		eq(S().spans[1].b, t + 60)
		Mock.SetCombat(false)
		Mock.Advance(62)
		falsy(NS.Boost:Now())
	end)

	it("an aura applied in the 60 s before combat counts when combat starts", function()
		helperPlate(-1)
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		falsy(NS.Boost:Now())
		Mock.Advance(50)
		Mock.SetCombat(true)
		deepEq({ NS.Boost:Now() }, { true, "A3" })
	end)

	it("only once: the next combat does not count the same buff again", function()
		helperPlate(60)
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		Mock.Advance(70)
		falsy(NS.Boost:Now())
		Mock.SetCombat(true)
		falsy(NS.Boost:Now())
	end)

	it("not from a member, yourself, someone 9 above, a mob or a secret source", function()
		Mock.group.Set{ members = { { level = 34 } } }
		Mock.nameplates.Set{ { level = 34, player = true }, { level = 60 } }
		Mock.SetCombat(true)
		Mock.auras.Set{ { auraInstanceID = 1, sourceUnit = "party1" }, { auraInstanceID = 2, sourceUnit = "player" },
			{ auraInstanceID = 3, sourceUnit = "nameplate1" }, { auraInstanceID = 4, sourceUnit = "nameplate2" },
			{ auraInstanceID = 5, sourceUnit = Mock.SECRET }, { auraInstanceID = 6 } }
		falsy(NS.Boost:Now())
	end)

	it("the auras already there at login are not new", function()
		helperPlate(60)
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		Mock.SetCombat(true)
		Mock.SetCombat(false)
		Mock.Advance(70)
		Mock.Reload()
		Mock.SetCombat(true)
		Mock.Fire("UNIT_AURA", "player", { isFullUpdate = true })
		falsy(NS.Boost:Now())
	end)

	it("never raises when the aura API answers secrets", function()
		helperPlate(60)
		Mock.HideReturns("C_UnitAuras.GetAuraDataByIndex")
		Mock.SetCombat(true)
		Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } }
		falsy(NS.Boost:Now())
	end)
end)

describe("A4: the trade", function()
	before_boot(level(25))

	it("voids only that trade event, with no window", function()
		eq(NS.Boost:TradeFrom(60), "BOOST:A4")
		eq(NS.Boost:TradeFrom(-1), "BOOST:A4")
		isNil(NS.Boost:TradeFrom(34))
		isNil(NS.Boost:TradeFrom(Mock.SECRET))
		isNil(NS.Boost:TradeFrom(nil))
		falsy(NS.Boost:Now(), "no state")
		local ev = L():Record("MER_TRADE", "partner:Rich", { o = "Rich-TestRealm" }, { span = { giver = 60 } })
		eq(ev.why, "BOOST:A4")
		eq(ev.pp, 0)
		eq(L():Record("MER_TRADE", "partner:Poor", { o = "Poor-TestRealm" }, { span = { giver = 30 } }).pp, 15)
		contains(table.concat(NS.Boost:DebugLines(), "\n"), "A4 2")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the quest and reputation flags", function()
	before_boot(level(25))

	local function quests()
		Mock.quests.Set{ { header = true, questID = 0 }, { questID = 812, level = 25, objectives = { { numRequired = 8 } } },
			{ questID = 813, level = 25, objectives = { { numRequired = 5 }, { numRequired = 1 } } } }
	end

	it("sees the progress of a quest past row 50 of the log (#87)", function()
		local list = {}
		for i = 1, 30 do
			list[#list + 1] = { header = true, questID = 0 }
			list[#list + 1] = { questID = 900 + i, level = 25, objectives = { { numRequired = 8 } } }
		end
		Mock.quests.Set(list)
		Mock.group.Set{ members = { { level = 60 } } }
		Mock.quests.Progress(930, 1, 3)
		Mock.Advance(2)
		truthy(NS.Boost:QuestTainted(930))
		falsy(NS.Boost:QuestTainted(929))
	end)

	it("an objective advanced while BOOSTED flags the quest; the turn-in later is voided", function()
		quests()
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.quests.Progress(812, 1, 3)
		truthy(NS.Boost:QuestTainted(812))
		falsy(NS.Boost:QuestTainted(813))
		eq(S().quests[812].g, "G")
		Mock.group.Leave()
		Mock.quests.Progress(813, 1, 5)
		falsy(NS.Boost:QuestTainted(813), "progress after the boost counts")
		local voided = L():Record("ADV_QUEST", "q:812", { l = 25 })
		eq(voided.why, "BOOST:G")
		eq(voided.pp, 0)
		eq(L():Record("ADV_QUEST", "q:813", { l = 25 }).pp, 37)
		NS.Boost:ClearQuest(812)
		falsy(NS.Boost:QuestTainted(812))
	end)

	it("progress made in the last moment of a window is caught when it ends", function()
		quests()
		Mock.nameplates.Set{ { level = 27, target = "player" }, { level = 50, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.nameplates.Set{ { level = 27 } }
		Mock.SetCombat(false)
		Mock.quests.list[2].objectives[1].numFulfilled = 8   -- the log changes, its event comes later
		Mock.Advance(62)
		falsy(NS.Boost:Now())
		eq(S().quests[812].g, "A1")
	end)

	it("a quest picked up while BOOSTED is not flagged by what it already had", function()
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.quests.Set{ { questID = 812, objectives = { { numFulfilled = 4, numRequired = 8 } } } }
		falsy(NS.Boost:QuestTainted(812))
		Mock.quests.Progress(812, 1, 5)
		truthy(NS.Boost:QuestTainted(812), "then its progress counts")
	end)

	it("reputation gained while BOOSTED flags the faction until its next standing", function()
		Mock.reputation.Set{ { factionID = 69, standing = 3000 }, { factionID = 72, standing = 100 } }
		Mock.group.Set{ members = { { level = 60 } } }
		Mock.reputation.Gain(69, 250)
		Mock.Advance(B().REP_DELAY + 0.2)
		truthy(NS.Boost:RepTainted(69))
		falsy(NS.Boost:RepTainted(72))
		Mock.group.Leave()
		Mock.reputation.Gain(72, 500)
		falsy(NS.Boost:RepTainted(72))
		eq(L():Record("ADV_REP_STANDING", "rep:69:6", { s = 6 }, { span = { faction = 69 } }).why, "BOOST:G")
		NS.Boost:ClearRep(69)
		local ev = L():Record("ADV_REP_STANDING", "rep:69:7", { s = 7 }, { span = { faction = 69 } })
		isNil(ev.why)
		truthy(ev.pp > 0)
	end)

	it("compares the standings on demand, for a tracker judging at the same event (M2.4)", function()
		Mock.reputation.Set{ { factionID = 69, standing = 3000 } }
		NS.Boost:SyncReputation()
		falsy(NS.Boost:RepTainted(69), "nothing while not BOOSTED")
		Mock.group.Set{ members = { { level = 60 } } }
		Mock.reputation.list[1].standing = 3250   -- gained, the event not yet handled
		NS.Boost:SyncReputation()
		truthy(NS.Boost:RepTainted(69))
		NS.Boost:ClearRep(69)
		Mock.Fire("UPDATE_FACTION")
		Mock.Advance(B().REP_DELAY + 0.2)
		falsy(NS.Boost:RepTainted(69), "the same gain is not flagged twice")
	end)

	it("the flags survive /reload and logout", function()
		quests()
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.quests.Progress(812, 1, 1)
		Mock.group.Leave()
		Mock.Relog(3600)
		truthy(NS.Boost:QuestTainted(812))
		eq(AzerothPrestigeCharDB.boost.quests[812].g, "G")
	end)

	it("never raises when the quest and reputation APIs answer secrets", function()
		quests()
		Mock.reputation.Set{ { factionID = 69, standing = 3000 } }
		for _, path in ipairs({ "C_QuestLog.GetInfo", "C_QuestLog.GetQuestObjectives", "C_QuestLog.GetNumQuestLogEntries",
			"C_Reputation.GetFactionDataByIndex", "C_Reputation.GetNumFactions" }) do
			Mock.HideReturns(path)
		end
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.quests.Progress(812, 1, 3)
		Mock.reputation.Gain(69, 10)
		Mock.Advance(B().REP_DELAY + 0.2)
		falsy(NS.Boost:QuestTainted(812))
		falsy(NS.Boost:RepTainted(69))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Counts the calls of a function of the client.
local function counted(api, name)
	local real, calls = api[name], { n = 0 }
	api[name] = function(...)
		calls.n = calls.n + 1
		return real(...)
	end
	return calls
end

describe("the auras are read only where the rule can apply (#77)", function()
	local function buff(id) Mock.auras.Set{ { auraInstanceID = id, sourceUnit = "nameplate1" } } end
	local function helperPlate() Mock.nameplates.Set{ { level = 60, player = true } } end

	it("reads no aura at level 51, at the login and at any change", function()
		local calls
		T.boot(function(M)
			M.player.level = 51
			calls = counted(C_UnitAuras, "GetAuraDataByIndex")
		end)
		helperPlate()
		Mock.SetCombat(true)
		for i = 1, 20 do buff(i) end
		eq(calls.n, 0)
		falsy(NS.Boost:Now())
	end)

	it("stops reading them when the player reaches level 51", function()
		T.boot(level(50))
		local calls = counted(C_UnitAuras, "GetAuraDataByIndex")
		buff(1)
		truthy(calls.n > 0, "read at level 50")
		Mock.player.level = 51
		Mock.Fire("PLAYER_LEVEL_UP", 51)
		calls.n = 0
		buff(2)
		eq(calls.n, 0)
	end)

	it("still counts a new aura of an outside helper at level 50", function()
		T.boot(level(50))
		helperPlate()
		Mock.SetCombat(true)
		buff(11)
		deepEq({ NS.Boost:Now() }, { true, "A3" })
	end)

	it("reads nothing for another unit: the client is asked for the player's event only", function()
		T.boot(level(30))
		local calls = counted(C_UnitAuras, "GetAuraDataByIndex")
		for _, unit in ipairs({ "party1", "nameplate3", "target" }) do
			Mock.Fire("UNIT_AURA", unit, { isFullUpdate = true })
		end
		eq(calls.n, 0)
		local units, all = 0, 0
		for _, frame in ipairs(Mock.frames) do
			local asked = frame._events.UNIT_AURA
			if asked == true then all = all + 1 elseif asked then units = units + 1 deepEq(asked, { player = true }) end
		end
		deepEq({ units, all }, { 1, 0 })
	end)

	it("does not take for new the auras seen while the player's level was not known", function()
		T.boot(function(M) M.player.level = 0 end)
		helperPlate()
		Mock.SetCombat(true)
		buff(11)
		Mock.player.level = 30
		Mock.Fire("UNIT_AURA", "player", { isFullUpdate = true })
		falsy(NS.Boost:Now())
		buff(12)
		truthy(NS.Boost:Now())
	end)
end)

describe("the quest log is read once for the events that come together, while BOOSTED", function()
	before_boot(level(25))

	local function quests()
		Mock.quests.Set{ { questID = 812, level = 25, objectives = { { numRequired = 8 } } },
			{ questID = 813, level = 25, objectives = { { numRequired = 5 } } } }
	end
	local function helped() Mock.group.Set{ members = { { level = 45 } } } end
	-- The window of an outside helper: signals until the scan of now, then nobody near.
	local function window()
		Mock.nameplates.Set{ { level = 27, target = "player" }, { level = 50, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.nameplates.Set{}
		Mock.SetCombat(false)
		eq(select(2, NS.Boost:Now()), "A1")
		return S().spans[1].b
	end
	local function voided(questID)
		return L():Record("ADV_QUEST", "q:" .. questID, { l = 25 }, { span = { quest = questID } }).why
	end

	it("40 events of a fight are one reading of the log", function()
		quests()
		helped()
		local calls = counted(C_QuestLog, "GetQuestObjectives")
		for i = 1, 20 do Mock.quests.Progress(812, 1, i % 8) end
		eq(calls.n, 0)
		Mock.Advance(B().QUEST_DELAY + 0.2)
		eq(calls.n, 2, "the two quests, once")
		eq(S().quests[812].g, "G")
		isNil(S().quests[813])
		Mock.Advance(5)
		eq(calls.n, 2)
		Mock.group.Leave()
		calls.n = 0
		Mock.quests.Progress(812, 1, 8)
		Mock.Advance(5)
		eq(calls.n, 0, "nothing while not BOOSTED")
	end)

	it("what was done in the second before the state ends is judged by that state", function()
		quests()
		helped()
		Mock.quests.Progress(812, 1, 3)
		Mock.group.Leave()
		eq(S().quests[812].g, "G")
		Mock.quests.Progress(813, 1, 5)
		Mock.Advance(5)
		isNil(S().quests[813])
		eq(voided(812), "BOOST:G")
		isNil(voided(813))
	end)

	it("and by its trigger, when another one takes its place", function()
		quests()
		window()
		Mock.quests.Progress(812, 1, 3)
		helped()
		eq(select(2, NS.Boost:Now()), "G")
		eq(S().quests[812].g, "A1")
		Mock.quests.Progress(813, 1, 3)
		Mock.Advance(2)
		eq(S().quests[813].g, "G")
	end)

	it("at level 51 too, where every window ends", function()
		T.boot(level(50))
		quests()
		Mock.group.Set{ members = { { level = 60 } } }
		Mock.quests.Progress(812, 1, 3)
		Mock.player.level = 51
		Mock.Fire("PLAYER_LEVEL_UP", 51)
		eq(S().quests[812].g, "G")
	end)

	it("is not lost at a logout or a /reload", function()
		quests()
		helped()
		Mock.quests.Progress(812, 1, 3)
		Mock.Reload()
		eq(S().quests[812].g, "G")
		Mock.quests.Progress(813, 1, 3)
		Mock.Relog(3600, function() Mock.group.Leave() end)
		eq(S().quests[813].g, "G")
	end)

	it("a turn-in in the same second sees it", function()
		quests()
		helped()
		Mock.quests.Progress(812, 1, 8)
		truthy(NS.Boost:QuestTainted(812))
		Mock.quests.Progress(813, 1, 5)
		eq(voided(813), "BOOST:G")
		eq(S().quests[813].g, "G")
	end)

	it("a turn-in just after the end of a window sees what was done in its last second", function()
		for _, late in ipairs({ 0.1, 0.9, 1.4, 2, 2.9 }) do   -- how long before the end the quest advances
			T.boot(level(25))
			quests()
			local b = window()
			Mock.Advance(b - Mock.clock.epoch - late)
			truthy(NS.Boost:Now())
			Mock.quests.Progress(812, 1, 8)
			Mock.Advance(b - Mock.clock.epoch + 0.05)
			falsy(NS.Boost:Now())
			Mock.TurnIn(812)   -- gone from the log before the addon hears of it
			eq(voided(812), "BOOST:A1", late .. " s")
		end
	end)

	-- The client stands still over the end of a window; what it tells then comes in any order, and the quest leaves the log
	-- before its turn-in. `steps`: what happens after the progress (812, its last objective).
	local function stuck(steps, before)
		T.boot(level(25))
		quests()
		if before then before() end
		local b = window()
		Mock.Advance(b - Mock.clock.epoch - 5)
		truthy(NS.Boost:Now())
		steps({
			progress = function() Mock.quests.Progress(812, 1, 8) end,
			unheard = function() Mock.quests.list[1].objectives[1].numFulfilled = 8 end,
			freeze = function() Mock.StepClock(8) end,
			frame = function() Mock.Advance(0.2) end,
			gone = function() table.remove(Mock.quests.list, 1) end,
			told = function() Mock.Fire("QUEST_LOG_UPDATE") end,
		})
		falsy(NS.Boost:Now())
		return voided(812)
	end

	it("the last objective at the end of a window, a client that stands still, and a quest gone before it is read", function()
		for name, steps in pairs({
			["the log says it"] = function(d) d.progress() d.freeze() d.gone() d.told() end,
			["the timers say it"] = function(d) d.progress() d.freeze() d.gone() d.frame() end,
			["the log, then the timers"] = function(d) d.progress() d.freeze() d.gone() d.told() d.frame() end,
			["nobody says it before the turn-in"] = function(d) d.progress() d.freeze() d.gone() end,
			["the progress was not told at all"] = function(d) d.unheard() d.freeze() d.gone() end,
			["gone before the client stood still"] = function(d) d.progress() d.gone() d.told() d.freeze() d.frame() end,
		}) do
			eq(stuck(steps), "BOOST:A1", name)
			isNil(voided(813), name .. ": the other quest did nothing")
		end
	end)

	it("but not a quest that had nothing left to do, nor one that advances when it is over", function()
		isNil(stuck(function(d) Mock.quests.Progress(813, 1, 3) d.freeze() d.gone() d.told() d.frame() end,
			function() Mock.quests.Progress(812, 1, 8) end), "finished before the boost")
		isNil(stuck(function(d) d.freeze() d.frame() d.progress() d.gone() d.told() end), "advanced after the end was seen")
	end)

	it("nor one that is only out of sight: under a closed header, or not readable", function()
		local rows, hidden = Mock.quests.list, nil
		isNil(stuck(function(d)
			rows = Mock.quests.list
			hidden = rows[1]
			local original = C_QuestLog.IsOnQuest
			C_QuestLog.IsOnQuest = function(id) return id == 812 or original(id) end
			table.remove(rows, 1)
			d.told()
			table.insert(rows, 1, hidden)
			d.told()
			d.freeze() d.frame()
			d.progress() d.gone() d.told()
		end), "a closed header")
		isNil(stuck(function(d)
			Mock.HideReturns("C_QuestLog.IsOnQuest")
			d.gone() d.told() d.freeze() d.frame()
		end), "the client does not say whether it is there")
	end)

	it("a quest abandoned and taken again starts clean", function()
		isNil(stuck(function(d)
			local quest = Mock.quests.list[1]
			d.gone() d.told()
			NS.Boost:ClearQuest(812)
			d.freeze() d.frame()
			table.insert(Mock.quests.list, 1, quest)
			d.progress() d.gone() d.told()
		end), "abandoned")
		isNil(stuck(function(d)
			d.gone()
			NS.Boost:ClearQuest(812)   -- before the log is read
			d.told() d.freeze() d.frame()
		end), "the abandon is known before the log")
		isNil(stuck(function(d)
			local quest = Mock.quests.list[1]
			d.gone() d.told()
			d.freeze() d.frame()
			NS.Boost:QuestAccepted(812)
			table.insert(Mock.quests.list, 1, quest)
			d.progress() d.gone() d.told()
		end), "a repeatable one: nobody knew it was abandoned")
	end)

	it("a quest taken while BOOSTED and advanced at once is flagged; not for what it had", function()
		quests()
		helped()
		table.insert(Mock.quests.list, { questID = 900, level = 25, title = "New", objectives = {
			{ numFulfilled = 2, numRequired = 8, text = "x", type = "item" } } })
		Mock.Fire("QUEST_LOG_UPDATE")
		isNil(S().quests[900])
		Mock.quests.Progress(900, 1, 3)
		truthy(NS.Boost:QuestTainted(900))
	end)

	it("the same when the new quest takes the place of the one just turned in", function()
		quests()
		helped()
		Mock.Advance(2)
		Mock.quests.list[1] = { questID = 900, level = 25, title = "Next", objectives = {
			{ numFulfilled = 0, numRequired = 8, text = "x", type = "item" } } }
		NS.Boost:ClearQuest(812)
		Mock.Fire("QUEST_LOG_UPDATE")
		Mock.quests.Progress(900, 1, 1)
		truthy(NS.Boost:QuestTainted(900))
	end)

	it("a flag that was cleared does not come back from a reading that waited", function()
		quests()
		helped()
		Mock.quests.Progress(812, 1, 3)
		NS.Boost:ClearQuest(812)
		Mock.Advance(5)
		falsy(NS.Boost:QuestTainted(812))
	end)

	it("hidden answers: no error, no flag, and no reading at every event", function()
		quests()
		for _, path in ipairs({ "C_QuestLog.GetNumQuestLogEntries", "C_QuestLog.GetInfo" }) do Mock.HideReturns(path) end
		helped()
		local calls = counted(C_QuestLog, "GetInfo")
		for i = 1, 10 do Mock.quests.Progress(812, 1, i % 8) end
		Mock.Advance(2)
		falsy(NS.Boost:QuestTainted(812))
		truthy(calls.n <= 2)
		eq(#Mock.errors, 0)
	end)
end)

describe("the level where the rule ends comes from the game's cap (#120)", function()
	local function cap(max, lvl)
		return function(M) M.player.maxLevel, M.player.level = max, lvl end
	end
	local function with(lvl) Mock.group.Set{ members = { { level = lvl } } } end

	it("with a cap of 70, level 55 in a group with a 65 is BOOSTED and its points are void", function()
		T.boot(cap(70, 55))
		with(65)
		deepEq({ NS.Boost:Now() }, { true, "G" })
		eq(L():Record("PAT_AREA", "area:1").why, "BOOST:G")
		T.boot(cap(70, 61))
		with(-1)
		falsy(NS.Boost:Now(), "off from 61")
	end)

	it("with a cap of 70 the outside helpers count up to level 60 too", function()
		T.boot(cap(70, 60))
		Mock.nameplates.Set{ { level = 62, target = "player" }, { level = 70, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		deepEq({ NS.Boost:Now() }, { true, "A1" })
		eq(NS.Boost:Reason().helper, 70)
		eq(NS.Boost:TradeFrom(70), "BOOST:A4")
	end)

	it("with a cap of 60, level 51 is never BOOSTED and level 50 is", function()
		T.boot(cap(60, 51))
		with(-1)
		falsy(NS.Boost:Now())
		T.boot(cap(60, 50))
		with(60)
		truthy(NS.Boost:Now())
	end)

	it("is 50 when the client does not answer", function()
		T.boot(cap(nil, 51))
		with(-1)
		falsy(NS.Boost:Now())
		T.boot(cap(nil, 50))
		with(60)
		truthy(NS.Boost:Now())
	end)

	it("ViolatesG says the same on every client, whatever its cap", function()
		local contexts = { { pl = 30, gmx = 40 }, { pl = 50, gmx = 60 }, { pl = 50, gmx = -1 }, { pl = 51, gmx = 61 },
			{ pl = 55, gmx = 65 }, { pl = 55, gmx = -1 }, { pl = 45, gmx = -1 }, { pl = 30, gmx = 39 } }
		for _, max in ipairs({ 60, 70, 50, 20 }) do
			T.boot(cap(max, 30))
			local said = {}
			for i, c in ipairs(contexts) do said[i] = NS.Boost.ViolatesG(c) end
			deepEq(said, { true, true, true, false, false, false, true, false }, "cap " .. max)
		end
	end)

	it("never counts an event the others would say breaks G, with a lower cap too", function()
		T.boot(cap(50, 45))
		with(-1)
		local ev = L():Record("PAT_AREA", "area:1")
		eq(ev.why, "BOOST:G")
		deepEq(NS.Boost.Violations({ ev }), {})
	end)
end)

describe("a member whose level comes late (#121)", function()
	before_boot(level(30))
	local function waits() return NS.Timers:Waiting("boost.levels") end
	local function join(...)
		local members = {}
		for i, lvl in ipairs({ ... }) do members[i] = { level = lvl } end
		Mock.group.Set{ members = members }
	end

	it("opens G once the level can be read, without any event", function()
		join(0)
		falsy(NS.Boost:Now(), "an unknown level never voids points (Q25)")
		isNil(L():Record("PAT_AREA", "area:1").why)
		Mock.group.members[1].level = 45
		Mock.Advance(B().LEVEL_WAIT + 0.2)
		deepEq({ NS.Boost:Now() }, { true, "G" })
		eq(L():Record("PAT_AREA", "area:2").why, "BOOST:G")
		falsy(waits(), "every level is known")
	end)

	it("stops when every level is known, also without a helper", function()
		join(0, 32)
		truthy(waits())
		Mock.group.members[1].level = 31
		Mock.Advance(B().LEVEL_WAIT + 0.2)
		falsy(waits())
		falsy(NS.Boost:Now())
	end)

	it("stops when the group is left, and never starts with known levels or alone", function()
		falsy(waits())
		join(31, 32)
		falsy(waits())
		join(0)
		truthy(waits())
		Mock.group.Leave()
		falsy(waits())
		noTimer()
	end)

	it("stops after the last try, and an unreadable level never makes BOOSTED", function()
		Mock.group.secretLevels = true
		join(60)
		local calls = counted(_G, "UnitLevel")
		Mock.Advance(B().LEVEL_WAIT * B().LEVEL_TRIES + 2)
		falsy(waits())
		falsy(NS.Boost:Now())
		truthy(calls.n > 0)
		calls.n = 0
		Mock.Advance(300)
		eq(calls.n, 0)
		eq(#Mock.errors, 0)
	end)

	it("tries again when the roster changes, and one change does not put the next look off", function()
		Mock.group.secretLevels = true
		join(60)
		Mock.Advance(B().LEVEL_WAIT * B().LEVEL_TRIES + 2)
		falsy(waits())
		join(60, 31)
		truthy(waits())
		Mock.Advance(B().LEVEL_WAIT - 1)
		Mock.Fire("GROUP_ROSTER_UPDATE")
		Mock.group.secretLevels = false
		Mock.Advance(1.2)
		truthy(NS.Boost:Now())
	end)

	it("does not look again above the level where the rule is off", function()
		T.boot(level(51))
		join(0)
		falsy(waits())
	end)
end)

describe("a reputation gain read later is judged by its moment (#96)", function()
	local function on(M)
		M.features = { adventurer = true, backfill = false }
		M.player.level = 30
		M.reputation.list = { { factionID = 69, standing = 3000, reaction = 4, header = false, name = "Faction" } }
	end
	before_boot(on)
	local function standing()
		local found
		for _, ev in ipairs(AzerothPrestigeCharDB.ledger) do
			if ev.r == "ADV_REP_STANDING" then
				isNil(found, "one event")
				found = ev
			end
		end
		notNil(found, "recorded")
		return found
	end
	local function helper() Mock.group.Set{ members = { { level = 45 } } } end

	it("voids a gain made while BOOSTED, read after the helper left", function()
		helper()
		Mock.reputation.Gain(69, 3000, 5)
		Mock.group.Leave()
		Mock.Advance(3)
		eq(standing().why, "BOOST:G")
	end)

	it("counts a gain made in the same second before the helper joined", function()
		Mock.reputation.Gain(69, 3000, 5)
		helper()
		Mock.Advance(3)
		isNil(standing().why)
		falsy(NS.Boost:RepTainted(69))
	end)

	it("counts a gain made just before an outside helper, and voids the next", function()
		Mock.reputation.Gain(69, 3000, 5)
		Mock.nameplates.Set{ { level = 32, target = "player" }, { level = 60, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		truthy(NS.Boost:Now())
		isNil(standing().why)
		Mock.reputation.Gain(69, 6000, 6)
		Mock.Advance(2)
		local why = {}
		for _, ev in ipairs(AzerothPrestigeCharDB.ledger) do why[ev.k] = ev.why or "counted" end
		deepEq(why, { ["rep:69:5"] = "counted", ["rep:69:6"] = "BOOST:A1" })
	end)

	it("voids a gain made in the last second of a window, read after its end", function()
		Mock.nameplates.Set{ { level = 32, target = "player" }, { level = 60, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.nameplates.Set{}
		Mock.SetCombat(false)
		while S().spans[1].b - now() > 1 do Mock.Advance(0.1) end
		Mock.reputation.Gain(69, 3000, 5)
		Mock.Advance(3)
		falsy(NS.Boost:Now())
		eq(standing().why, "BOOST:A1")
	end)

	it("loses nothing at a /reload right after the event: the gain is read and judged first", function()
		helper()
		Mock.reputation.Gain(69, 3000, 5)
		Mock.group.raid, Mock.group.members = false, {}
		Mock.Reload()
		Mock.Advance(3)
		eq(standing().why, "BOOST:G")
	end)

	it("keeps the flag of a partial gain made just before a /reload", function()
		helper()
		Mock.reputation.Gain(69, 500)
		Mock.Reload()
		truthy(NS.Boost:RepTainted(69))
	end)

	it("reads the list once for many events while BOOSTED", function()
		helper()
		local calls = counted(C_Reputation, "GetFactionDataByIndex")
		for _ = 1, 10 do Mock.Fire("UPDATE_FACTION") end
		Mock.Advance(3)
		truthy(calls.n >= 1 and calls.n <= 2, "one reading for the standings, one for the flags: " .. calls.n)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("an event whose unit is secret is left out (issue 67)", function()
	before_boot(level(30))

	-- Runs fn while the client says that `unit`, a readable text here, is secret: the handler must ask before it compares
	-- or searches it. A real secret follows too.
	local function hidden(unit, fn)
		local ask = issecretvalue
		issecretvalue = function(v) return v == unit or ask(v) end
		fn()
		issecretvalue = ask
	end

	it("UNIT_LEVEL", function()
		Mock.group.Set{ members = { { level = 39 } } }
		hidden("party1", function() Mock.group.SetLevel(1, 45) end)
		Mock.Fire("UNIT_LEVEL", Mock.SECRET)
		falsy(NS.Boost:Now())
		eq(#Mock.errors, 0)
		Mock.Fire("UNIT_LEVEL", "party1")
		truthy(NS.Boost:Now(), "a readable unit is handled as before")
	end)

	it("UNIT_AURA: the client compares the unit, the handler never looks at it (#77)", function()
		Mock.nameplates.Set{ { level = 60, player = true } }
		Mock.SetCombat(true)
		Mock.Fire("UNIT_AURA", Mock.SECRET, { isFullUpdate = true })
		falsy(NS.Boost:Now())
		hidden("player", function() Mock.auras.Set{ { auraInstanceID = 11, sourceUnit = "nameplate1" } } end)
		eq(#Mock.errors, 0)
		deepEq({ NS.Boost:Now() }, { true, "A3" }, "an event of the player, whatever the client says of its text")
	end)

	it("UNIT_QUEST_LOG_CHANGED", function()
		Mock.quests.Set{ { questID = 812, objectives = { { numRequired = 8 } } } }
		Mock.group.Set{ members = { { level = 45 } } }
		truthy(NS.Boost:Now())
		Mock.quests.list[1].objectives[1].numFulfilled = 3   -- the log changes, no event yet
		hidden("player", function() Mock.Fire("UNIT_QUEST_LOG_CHANGED", "player") end)
		Mock.Fire("UNIT_QUEST_LOG_CHANGED", Mock.SECRET)
		falsy(NS.Boost:QuestTainted(812))
		eq(#Mock.errors, 0)
		Mock.Fire("UNIT_QUEST_LOG_CHANGED", "player")
		truthy(NS.Boost:QuestTainted(812), "a readable unit is handled as before")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the ledger and the anti-boost verdict", function()
	before_boot(level(30))

	it("A15: level 30 with a level 45 in the group gets 0 (BOOST:G); the 45 gets 3 PP and DIP_HELP_LOW", function()
		Mock.group.Set{ members = { { name = "Helper", level = 45 } } }
		local low = L():Record("ADV_QUEST", "q:812", { l = 30 })
		eq(low.pp, 0)
		eq(low.why, "BOOST:G")
		deepEq({ low.c.pl, low.c.gmx }, { 30, 45 })
		eq(L():Points().ADV, 0)
		-- The helper's own client: level 45, the level 30 in the group.
		Mock.group.Leave()
		Mock.Relog(60, function()
			Mock.player.name, Mock.player.level, Mock.player.guid = "Helper", 45, "Player-1-0000B002"
		end)
		Mock.group.Set{ members = { { name = "Testchar", level = 30 } } }
		falsy(NS.Boost:Now(), "the rule hits only who is helped")
		local high = L():Record("ADV_QUEST", "q:812", { l = 30 })
		eq(high.pp, 3, "max(10, 30 x 1.5) / (45 - 30)")
		isNil(high.why)
		deepEq({ high.c.pl, high.c.gmx }, { 45, 45 })
		eq(L():Record("DIP_HELP_LOW", "help:q:812", { n = 1 }).pp, 30)
	end)

	it("A15b: level 60 alone kills a boss of level 58: full points", function()
		T.boot(level(60))
		eq(L():Record("DEL_BOSS", "enc:1", { l = 58 }).pp, 58)
	end)

	it("A16: level 30 with a level 39 in the group: full points", function()
		Mock.group.Set{ members = { { level = 39 } } }
		local ev = L():Record("ADV_QUEST", "q:812", { l = 30 })
		eq(ev.pp, 45)
		isNil(ev.why)
		eq(ev.c.gmx, 39)
	end)

	it("A17: a level 50 out of the group attacks the mob of a level 25: 60 s voided, kills and quest progress", function()
		T.boot(level(25))
		Mock.quests.Set{ { questID = 500, level = 25, objectives = { { numRequired = 10 } } } }
		Mock.nameplates.Set{ { level = 25, target = "player" }, { level = 50, player = true, target = "target" } }
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		local pull = now()
		Mock.Advance(0.6)
		deepEq({ NS.Boost:Now() }, { true, "A1" })
		Mock.quests.Progress(500, 1, 1)        -- the kill advances the quest
		Mock.nameplates.Set{}                    -- mob dead, the helper rides away
		Mock.SetCombat(false)
		local kill = L():Record("DEL_BOSS", "enc:77", { l = 25 }, { span = { from = pull, to = now() } })
		eq(kill.why, "BOOST:A1")
		eq(L():Record("PAT_AREA", "area:9").why, "BOOST:A1", "a discovery inside the window")
		Mock.Advance(30)
		truthy(NS.Boost:Now())
		Mock.Advance(35)
		falsy(NS.Boost:Now(), "60 s after the last signal")
		local later = L():Record("PAT_AREA", "area:10")
		isNil(later.why)
		eq(later.pp, 25)
		local quest = L():Record("ADV_QUEST", "q:500", { l = 25 })
		eq(quest.why, "BOOST:A1", "its objective advanced while BOOSTED")
		eq(quest.pp, 0)
	end)

	it("A18: the buff in town changes no points", function()
		Mock.nameplates.Set{ { level = 60, player = true } }
		Mock.auras.Set{ { auraInstanceID = 3, sourceUnit = "nameplate1" } }
		local ev = L():Record("PAT_AREA", "area:1")
		isNil(ev.why)
		eq(ev.pp, 25)
	end)

	it("A19: a profile with full points while gmx >= pl + 10 is Flagged; ours never is", function()
		local theirs = {
			{ id = "x1", t = T0, r = "ADV_QUEST", k = "q:1", pp = 45, c = { l = 30, pl = 30, gmx = 30 } },
			{ id = "x2", t = T0 + 60, r = "ADV_QUEST", k = "q:2", pp = 45, c = { l = 30, pl = 30, gmx = 45 } },
		}
		deepEq(B().Violations(theirs), { "x2" })
		Mock.group.Set{ members = { { level = 45 }, { level = -1 } } }
		for i = 1, 5 do L():Record("ADV_QUEST", "q:" .. i, { l = 30 }) end
		L():Record("VAN_HK", "hk:1", { n = 2 })
		Mock.group.Leave()
		L():Record("ADV_QUEST", "q:99", { l = 30 })
		local ours = {}
		for ev in L():Iterate() do ours[#ours + 1] = ev end
		eq(#ours, 7)
		deepEq(B().Violations(ours), {})
	end)

	it("Q13: a voided one-time event stays consumed", function()
		Mock.group.Set{ members = { { level = 45 } } }
		local first = L():Record("PAT_FLIGHT", "node:23")
		eq(first.why, "BOOST:G")
		truthy(L():IsConsumed("PAT_FLIGHT", "node:23"))
		Mock.group.Leave()
		local again, why = L():Record("PAT_FLIGHT", "node:23")
		isNil(again)
		eq(why, "DUP")
		isNil((L():Record("PAT_FLIGHT", "node:23#2")))
		eq(L():Points().PAT, 0, "never recovered")
		Mock.Reload()
		truthy(L():IsConsumed("PAT_FLIGHT", "node:23"))
		eq(L():Points().PAT, 0, "the recompute keeps the void")
	end)

	it("every event carries pl and gmx; a backfill event gets gmx = pl and no verdict", function()
		Mock.group.Set{ members = { { level = 45 } } }
		for _, id in ipairs({ "PAT_AREA", "VAN_HK", "ART_CRAFT", "STE_GROUP_LEAD", "DIP_EVENT_ATTEND" }) do
			local ev = L():Record(id, "x:" .. id, { n = 1, o = "Other-TestRealm" })
			deepEq({ ev.c.pl, ev.c.gmx }, { 30, 45 }, id)
			eq(ev.why, "BOOST:G", id)
		end
		local bf = L():Record("ADV_QUEST", "q:7", { l = 20 }, { src = "BF" })
		deepEq({ bf.c.pl, bf.c.gmx }, { 30, 30 })
		isNil(bf.why)
	end)

	it("the verdict the tracker gives is kept, and Judge decides when it gives none", function()
		local ev = L():Record("PAT_AREA", "area:1", nil, { why = "BOOST:A2" })
		eq(ev.why, "BOOST:A2")
		Mock.group.Set{ members = { { level = 45 } } }
		eq(L():Record("PAT_AREA", "area:2", nil, { why = "nonsense" }).why, "BOOST:G")
	end)

	it("an encounter is voided when BOOSTED at any moment between START and END", function()
		local start = now()
		Mock.StepClock(30)
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.StepClock(10)
		Mock.group.Leave()
		Mock.StepClock(60)
		eq(L():Record("DEL_BOSS", "enc:1", { l = 30 }, { span = { from = start, to = now() } }).why, "BOOST:G")
		local clean = L():Record("DEL_BOSS", "enc:2", { l = 30 }, { span = { from = now() - 20, to = now() } })
		isNil(clean.why)
		eq(clean.pp, 30)
		eq(NS.Boost:Span(start, now()), true)
	end)

	it("a clear is voided when a boss of the run was", function()
		eq(L():Record("DEL_CLEAR", "run:1", { l = 30 }, { span = { bossVoid = "BOOST:G" } }).why, "BOOST:G")
		eq(L():Record("DEL_CLEAR", "run:2", { l = 30 }).pp, 60)
	end)

	it("low-level content: a level 60 doing level 30 content gets divided points (§8.7)", function()
		T.boot(level(60))
		eq(L():Record("ADV_QUEST", "q:1", { l = 30 }).pp, 1, "45 / 30")
		eq(L():Record("DEL_BOSS", "enc:1", { l = 45 }).pp, 3, "45 / 15")
		eq(L():Record("DEL_FIRST_KILL", "enc:2", { l = 40 }).pp, 6, "120 / 20")
	end)
end)

describe("the saved state and /azp debug", function()
	before_boot(level(30))

	it("drops spans older than a day at login", function()
		Mock.group.Set{ members = { { level = 45 } } }
		Mock.group.Leave()
		eq(#AzerothPrestigeCharDB.boost.spans, 1)
		Mock.Relog(2 * 86400)
		eq(#AzerothPrestigeCharDB.boost.spans, 0)
	end)

	it("cleans bad saved entries with a note", function()
		T.boot(function(M)
			M.player.level = 30
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1, charKey = "Testchar-TestRealm",
				boost = { spans = { { a = "x" }, { a = T0 - 10, b = T0 + 30, g = "A1" } }, quests = { [5] = 1 },
				reps = {} } } }
		end)
		eq(#S().spans, 1)
		deepEq(S().quests, {})
		truthy(NS.Boost:Now(), "the valid window goes on")
	end)

	it("lists its state without names", function()
		Mock.group.Set{ members = { { name = "Thrall", level = 60 } } }
		local text = table.concat(NS.Boost:DebugLines(), "\n")
		contains(text, "BOOSTED: true (G)")
		contains(text, "Spans: 1")
		falsy(text:find("Thrall", 1, true))
		falsy(text:find("Testchar", 1, true))
	end)

	it("registers its debug section", function()
		local found = false
		for _, section in ipairs(NS.addon.debugSections) do
			if section.title == "Boost" then found = true end
		end
		truthy(found)
	end)
end)
