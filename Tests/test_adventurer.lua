-- Trackers/Adventurer.lua (M2.4, SPEC-03 §7.4, §7.12.3, SPEC-02 §8.6.2, §8.7, SPEC-11 Q24, Q26, Q28, R11): the quest
-- turn-ins (once, daily and repeatable, elite in place of the normal rule), the traits saved while a quest is in the
-- log, accept and abandon, the anti-boost flags, the storylines, the reputation standings and the acceptance case A15
-- of SPEC-10 §20 (without DIP_HELP_LOW, which is Diplomat's, M5). The content here is made up (never shipped). New in
-- Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC; Mock.StepClock moves it without running the timers.
local QUEST, ELITE, REPEAT = 812, 813, 814
local FACTION, OTHER = 69, 72

local function A() return NS.Adventurer end
local function tracker() return NS.Adventurer.tracker end
local function ledger() return AzerothPrestigeCharDB.ledger end
local function saved() return AzerothPrestigeCharDB.trackers.adventurer end
local function skipped() return tracker().skipped end
local function flags() return NS.Boost.State() end

local function events(rule)
	local out = {}
	for _, ev in ipairs(ledger()) do
		if not rule or ev.r == rule then out[#out + 1] = ev end
	end
	return out
end
local function count(rule) return #events(rule) end
local function points() return NS.Ledger:Points().ADV or 0 end
-- The event with the context key k (events of the same second are not in the order they were added).
local function at(k)
	for _, ev in ipairs(ledger()) do
		if ev.k == k then return ev end
	end
	fail("no event " .. k)
end
local function quests() return saved() and saved().log or {} end
local function only(rule)
	local list = events(rule)
	eq(#list, 1, "events of " .. tostring(rule))
	return list[1]
end

local function on(level)
	return function(M)
		M.features = { adventurer = true, backfill = false }
		M.player.level = level or 30
	end
end

-- The quest enters the log (with the client data `data`, if given) and the client says it was accepted.
local function accept(id, data, objectives)
	Mock.questData[id] = data or Mock.questData[id] or { l = 30 }
	local list = {}
	for _, q in ipairs(Mock.quests.list) do
		if q.questID ~= id then list[#list + 1] = q end
	end
	list[#list + 1] = { questID = id, level = Mock.questData[id].l or 0,
		objectives = objectives or { { numRequired = 8 } } }
	Mock.quests.Set(list)
	Mock.Fire("QUEST_ACCEPTED", id)
end

-- The turn-in as the client is expected to show it: out of the log, QUEST_TURNED_IN, then QUEST_REMOVED.
local function turnIn(id)
	Mock.TurnIn(id, 100, 0)
	Mock.Fire("QUEST_REMOVED", id, false)
end

local function abandon(id)
	Mock.quests.Remove(id)
	Mock.Fire("QUEST_REMOVED", id, false)
end

local function complete(id, data)
	accept(id, data)
	turnIn(id)
end

-- A repeatable quest is not left flagged completed: it can be taken again.
local function again(id)
	Mock.completed[id] = nil
	Mock.StepClock(60)
	complete(id)
end

local function helper(level) Mock.group.Set{ members = { { level = level or 45 } } } end
local function alone()
	Mock.group.Leave()
	Mock.StepClock(10)
end

-- The made-up storylines of Tests/fixtures/content_sample.lua: c01 = 90810, 90811, 90812 (1000), c02 = 90812, 90820
-- (500). The entry of 90812 says level 30 and elite, that of 90813 repeatable.
local function content() NS.Quests.Set(T.fixture("content_sample").quests) end

---------------------------------------------------------------------------------------------------------------------
describe("the traits of a quest (pure)", function()
	it("has the constants of SPEC-03 §7.12.3", function()
		eq(A().ABANDON_WINDOW, 2)
		eq(A().FIRST_STANDING, 5)
		eq(A().LAST_STANDING, 8)
	end)

	it("is repeatable for a daily, a weekly or a repeatable quest, or when the table says so", function()
		local R = A().Repeatable
		truthy(R({ frequency = 1 }))
		truthy(R({ frequency = 2 }))
		truthy(R({ repeatable = true }))
		truthy(R({ rp = true }))
		falsy(R({ frequency = 0 }))
		falsy(R({ frequency = 3 }))
		falsy(R({ repeatable = false, frequency = 0 }))
		falsy(R({ rp = false, repeatable = true }), "the decided answer wins")
		falsy(R({}))
		falsy(R(nil))
	end)

	it("is elite for an elite quest or a group, dungeon or raid tag, or when the table says so", function()
		local E = A().Elite
		truthy(E({ elite = true }))
		for _, tag in ipairs({ 1, 62, 81, 85, 88, 89 }) do truthy(E({ tag = tag }), tag) end
		truthy(E({ e = true }))
		for _, tag in ipairs({ 0, 41, 83, 98, 102 }) do falsy(E({ tag = tag }), tag) end
		falsy(E({ elite = false }))
		falsy(E({ e = false, elite = true }), "the decided answer wins")
		falsy(E({}))
		falsy(E(nil))
	end)

	it("takes the level from the table, then from the client, else none (Q26)", function()
		content()
		eq(A().Level(90812, { l = 45 }), 30, "the table wins")
		eq(A().Level(QUEST, { l = 45 }), 45)
		isNil(A().Level(QUEST, {}))
		isNil(A().Level(QUEST, nil))
		isNil(A().Level(QUEST, { l = 0 }))
		isNil(A().Level(QUEST, { l = 2.5 }))
		isNil(A().Level(QUEST, { l = Mock.SECRET }))
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a turn-in", function()
	before_boot(on(30))

	it("gives max(10, L x 1.5), with the key q: and the level of the quest", function()
		complete(QUEST, { l = 30 })
		local ev = only("ADV_QUEST")
		eq(ev.pp, 45)
		eq(ev.k, "q:812")
		eq(ev.c.l, 30)
		eq(ev.c.pl, 30)
		eq(ev.c.gmx, 30)
		isNil(ev.why)
		eq(ev.t, GetServerTime())
		eq(count(), 1)
		eq(points(), 45)
	end)

	it("gives at least 10 PP to a low quest", function()
		T.boot(on(5))
		complete(2, { l = 2 })
		eq(at("q:2").pp, 10)
	end)

	it("counts once: a replayed quest finds its key used", function()
		complete(QUEST)
		again(QUEST)
		eq(count(), 1)
		eq(skipped().CONSUMED, 1)
		Mock.Fire("QUEST_TURNED_IN", QUEST, 0, 0)
		eq(count(), 1, "a repeated event adds nothing")
	end)

	it("records an elite quest as ADV_QUEST_ELITE in place of ADV_QUEST, at twice the points", function()
		complete(ELITE, { l = 30, elite = true })
		eq(only("ADV_QUEST_ELITE").pp, 90)
		eq(count("ADV_QUEST"), 0)
		eq(count(), 1)
	end)

	it("takes a group, dungeon or raid tag for elite", function()
		for i, tag in ipairs({ 1, 81, 62 }) do complete(900 + i, { l = 30, tag = tag }) end
		eq(count("ADV_QUEST_ELITE"), 3)
		complete(910, { l = 30, tag = 41 })
		eq(count("ADV_QUEST"), 1, "a PvP tag is not elite")
	end)

	it("takes elite and level from Data/Quests where it has them", function()
		content()
		complete(90812, { l = 45, elite = false })
		local ev = only("ADV_QUEST_ELITE")
		eq(ev.c.l, 30)
		eq(ev.pp, 90)
	end)

	it("never gives a quest twice when its elite flag changes", function()
		complete(QUEST, { l = 30 })
		Mock.completed[QUEST] = nil
		complete(QUEST, { l = 30, elite = true })
		eq(count(), 1)
		complete(ELITE, { l = 30, elite = true })
		Mock.completed[ELITE] = nil
		complete(ELITE, { l = 30 })
		eq(count(), 2)
	end)

	it("divides the points of a quest 10 or more levels below the player", function()
		T.boot(on(45))
		complete(QUEST, { l = 30 })
		eq(only("ADV_QUEST").pp, 3, "45 / 15")
		complete(2, { l = 36 })
		eq(at("q:2").pp, 54, "9 levels: full")
	end)

	it("gives the minimum, without a divisor, to a quest without a level (Q26)", function()
		T.boot(on(60))
		complete(QUEST, {})
		local ev = only("ADV_QUEST")
		isNil(ev.c.l)
		eq(ev.pp, 10)
		complete(ELITE, { elite = true })
		eq(only("ADV_QUEST_ELITE").pp, 20)
	end)

	it("records a turn-in of a quest never seen in the log", function()
		Mock.questData[QUEST] = { l = 30 }
		Mock.TurnIn(QUEST)
		eq(only("ADV_QUEST").pp, 45)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("daily and repeatable quests", function()
	before_boot(on(30))

	local function repeats(data, note)
		complete(REPEAT, data)
		local first = GetServerTime()
		again(REPEAT)
		again(REPEAT)
		eq(count("ADV_QUEST"), 3, note)
		eq(points(), 135, "full points every time, no diminishing returns")
		eq(events("ADV_QUEST")[1].k, "qr:814@" .. first)
		for _, ev in ipairs(ledger()) do isNil(ev.why, note) end
	end

	it("repeats a daily", function() repeats({ l = 30, frequency = 1 }, "daily") end)
	it("repeats a weekly", function() repeats({ l = 30, frequency = 2 }, "weekly") end)
	it("repeats a quest the client calls repeatable", function() repeats({ l = 30, repeatable = true }, "rp") end)

	it("repeats a quest Data/Quests calls repeatable", function()
		content()
		Mock.questData[90813] = { l = 30 }
		complete(90813)
		again(90813)
		eq(count("ADV_QUEST"), 2)
		matches(events("ADV_QUEST")[2].k, "^qr:90813@%d+$")
	end)

	it("keeps what it saw in the log when the client stops answering", function()
		accept(REPEAT, { l = 30, frequency = 1, elite = true })
		Mock.questData[REPEAT] = {}
		turnIn(REPEAT)
		local ev = only("ADV_QUEST_ELITE")
		matches(ev.k, "^qr:814@")
		eq(ev.c.l, 30)
	end)

	it("the same turn-in told twice pays once, also as elite and after a /reload, with no one-time key (issue 97)", function()
		complete(REPEAT, { l = 30, repeatable = true })
		Mock.questData[REPEAT].elite = true
		for _ = 1, 2 do
			Mock.Fire("QUEST_TURNED_IN", REPEAT, 0, 0)
			eq(#ledger(), 1)
			eq(points(), 45)
			isNil(next(AzerothPrestigeCharDB.oneTime))
			Mock.Reload()
		end
		Mock.StepClock(60)
		Mock.Fire("QUEST_TURNED_IN", REPEAT, 0, 0)
		eq(#ledger(), 2, "another turn-in")
	end)

	it("adds nothing for an event repeated in the same second", function()
		complete(REPEAT, { l = 30, repeatable = true })
		Mock.Fire("QUEST_TURNED_IN", REPEAT, 0, 0)
		eq(count(), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the traits saved while a quest is in the log", function()
	before_boot(on(30))

	it("saves them at the accept and drops them at the turn-in", function()
		accept(QUEST, { l = 31, tag = 81 })
		deepEq(saved().log[QUEST], { l = 31, e = true, rp = false })
		turnIn(QUEST)
		isNil(saved().log[QUEST])
		eq(only("ADV_QUEST_ELITE").c.l, 31)
	end)

	it("keeps the saved level at the turn-in", function()
		accept(QUEST, { l = 31 })
		Mock.questData[QUEST] = { l = 55 }
		turnIn(QUEST)
		eq(only("ADV_QUEST").c.l, 31)
	end)

	it("reads the quests already in the log at the login, and again after a change", function()
		T.boot(function(M)
			on(30)(M)
			M.quests.list = { { questID = QUEST, level = 30, header = false, title = "Quest", objectives = {} },
				{ questID = 0, level = 0, header = true, title = "Zone", objectives = {} } }
			M.trackers = nil
		end)
		deepEq(saved().log[QUEST], { l = 30, e = false, rp = false })
		isNil(saved().log[0])
		Mock.questData[ELITE] = { l = 33, elite = true }
		Mock.quests.Set({ { questID = QUEST, level = 30 }, { questID = ELITE, level = 33 } })
		isNil(saved().log[ELITE], "the log is read after a delay")
		Mock.Advance(A().SCAN_DELAY + 0.1)
		deepEq(saved().log[ELITE], { l = 33, e = true, rp = false })
	end)

	it("reads a quest again once the log lists it: the frequency may come after the accept", function()
		Mock.questData[REPEAT] = { l = 30, frequency = 1 }
		Mock.Fire("QUEST_ACCEPTED", REPEAT)   -- not listed yet: no frequency
		deepEq(saved().log[REPEAT], { l = 30, e = false, rp = false })
		Mock.quests.Set({ { questID = REPEAT, level = 30 } })
		Mock.Advance(A().SCAN_DELAY + 0.1)
		turnIn(REPEAT)
		matches(only("ADV_QUEST").k, "^qr:814@")
	end)

	it("reads the log at most once per delay, however often it changes", function()
		local reads = 0
		local original = C_QuestLog.GetNumQuestLogEntries
		C_QuestLog.GetNumQuestLogEntries = function() reads = reads + 1 return original() end
		for _ = 1, 20 do Mock.Fire("QUEST_LOG_UPDATE") end
		Mock.Advance(A().SCAN_DELAY + 0.1)
		C_QuestLog.GetNumQuestLogEntries = original
		eq(reads, 1)
	end)

	it("keeps them through a /reload", function()
		accept(QUEST, { l = 31, frequency = 1 })
		Mock.questData[QUEST], Mock.quests.list[1].level = {}, 0   -- the client says nothing more
		Mock.Reload()
		turnIn(QUEST)
		local ev = only("ADV_QUEST")
		eq(ev.c.l, 31)
		matches(ev.k, "^qr:812@")
	end)

	it("drops at the login the traits of quests that left the log unseen", function()
		accept(QUEST)
		accept(ELITE)
		Mock.quests.Remove(ELITE)   -- no event: the addon did not see it go
		Mock.Reload()
		notNil(saved().log[QUEST])
		isNil(saved().log[ELITE])
	end)

	it("keeps at the login the traits of a quest past row 50 of the log", function()   -- #87
		accept(QUEST, { l = 31, elite = true })
		local list = { { questID = REPEAT, level = 30, title = "First", objectives = {} } }
		for _ = 1, 60 do list[#list + 1] = { questID = 0, header = true, title = "Zone", objectives = {} } end
		list[#list + 1] = Mock.quests.list[1]
		Mock.quests.list = list
		Mock.questData[QUEST] = { elite = true }
		Mock.quests.list[62].level = 0   -- the client no longer says the level
		Mock.Reload()
		deepEq(saved().log[QUEST], { l = 31, e = true, rp = false })
		turnIn(QUEST)
		eq(only("ADV_QUEST_ELITE").c.l, 31)
	end)

	it("drops nothing while a quest of the log was not read, and cleans at the first whole reading", function()   -- #87
		local log = { [ELITE] = { l = 30 }, [REPEAT] = { l = 33, rp = true } }   -- saved by an earlier session
		AzerothPrestigeCharDB.trackers.adventurer = { log = log }
		local info = C_QuestLog.GetInfo
		C_QuestLog.GetInfo = function(i)
			local row = info(i)
			if row and row.questID == REPEAT then row.questID = Mock.SECRET end
			return row
		end
		Mock.quests.Set({ { questID = QUEST, level = 30 }, { questID = REPEAT, level = 33 } })
		Mock.Advance(A().SCAN_DELAY + 0.1)
		notNil(saved().log[QUEST])
		notNil(saved().log[REPEAT], "in the log, only not readable")
		notNil(saved().log[ELITE], "nobody knows yet")
		C_QuestLog.GetInfo = info
		Mock.Fire("QUEST_LOG_UPDATE")
		Mock.Advance(A().SCAN_DELAY + 0.1)
		eq(saved().log[REPEAT].rp, true)
		isNil(saved().log[ELITE], "gone unseen")
	end)

	it("forgets the traits of an earlier time when the quest is taken again", function()
		accept(QUEST, { l = 30, elite = true })
		abandon(QUEST)
		accept(QUEST, { l = 30 })
		turnIn(QUEST)
		eq(count("ADV_QUEST"), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("accept and abandon", function()
	before_boot(on(30))

	it("give nothing, however often", function()
		for _ = 1, 10 do
			accept(QUEST)
			Mock.quests.Progress(QUEST, 1, 8)
			abandon(QUEST)
			Mock.Advance(A().ABANDON_WINDOW + 1)
		end
		eq(count(), 0)
		eq(points(), 0)
		isNil(saved().log[QUEST])
	end)

	it("drop the saved traits after the wait for a turn-in", function()
		accept(QUEST)
		abandon(QUEST)
		notNil(saved().log[QUEST], "the turn-in may still come")
		Mock.Advance(A().ABANDON_WINDOW + 0.1)
		isNil(saved().log[QUEST])
		eq(NS.Timers:Waiting("adventurer.removed.812"), false)
	end)

	it("clear the boost flag of the quest: taken again and done alone, it counts", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 3)
		alone()
		notNil(flags().quests[QUEST])
		abandon(QUEST)
		Mock.Advance(A().ABANDON_WINDOW + 0.1)
		isNil(flags().quests[QUEST])
		accept(QUEST)
		Mock.quests.Progress(QUEST, 1, 8)
		turnIn(QUEST)
		eq(only("ADV_QUEST").pp, 45)
	end)

	it("count as an abandon when the quest is taken again before the wait is over", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 3)
		alone()
		abandon(QUEST)
		accept(QUEST)
		isNil(flags().quests[QUEST])
		Mock.Advance(A().ABANDON_WINDOW + 1)
		notNil(saved().log[QUEST], "the new one stays")
	end)

	it("are not an abandon when the client stood still between the removal and the turn-in", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 8)
		alone()
		abandon(QUEST)
		Mock.StepClock(6)
		Mock.Advance(0.1)   -- the timers run before the client says the turn-in
		Mock.TurnIn(QUEST)
		eq(only("ADV_QUEST").why, "BOOST:G")
		abandon(ELITE)
		Mock.Advance(A().ABANDON_WINDOW + 1)
		eq(NS.Timers:Waiting("adventurer.removed.812"), false)
	end)

	it("are still an abandon after the client stood still, a little later", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 3)
		alone()
		abandon(QUEST)
		Mock.StepClock(6)
		Mock.Advance(0.1)
		notNil(saved().log[QUEST])
		Mock.Advance(A().ABANDON_WINDOW + 0.1)
		isNil(saved().log[QUEST])
		isNil(flags().quests[QUEST])
	end)

	it("of a repeatable quest done once before: taken again and done alone, it counts", function()
		Mock.completed[REPEAT] = true   -- the client says so of a repeatable quest too
		accept(REPEAT, { l = 30, repeatable = true })
		helper()
		Mock.Advance(2)
		abandon(REPEAT)   -- nothing done
		alone()
		Mock.Advance(A().ABANDON_WINDOW + 1)
		accept(REPEAT, { l = 30, repeatable = true })
		Mock.quests.Progress(REPEAT, 1, 8)
		turnIn(REPEAT)
		local ev = only("ADV_QUEST")
		isNil(ev.why)
		eq(ev.pp, 45)
	end)

	-- A repeatable quest done before, taken again and advanced while BOOSTED. The client says it is completed all the time.
	local function boostedAgain()
		Mock.completed[REPEAT] = true
		accept(REPEAT, { l = 30, repeatable = true })
		helper()
		Mock.quests.Progress(REPEAT, 1, 3)
		alone()
		notNil(flags().quests[REPEAT])
	end

	it("clear the flag of a repeatable quest done once before too", function()
		boostedAgain()
		abandon(REPEAT)
		notNil(flags().quests[REPEAT], "the turn-in may still come")
		Mock.Advance(A().ABANDON_WINDOW + 0.1)
		isNil(flags().quests[REPEAT])
		isNil(saved().log[REPEAT])
		accept(REPEAT, { l = 30, repeatable = true })
		Mock.quests.Progress(REPEAT, 1, 8)
		turnIn(REPEAT)
		local ev = only("ADV_QUEST")
		isNil(ev.why)
		eq(ev.pp, 45)
	end)

	it("clear it also when that quest is taken again at once, or was in the log at the login", function()
		boostedAgain()
		abandon(REPEAT)
		accept(REPEAT, { l = 30, repeatable = true })
		isNil(flags().quests[REPEAT])
		Mock.Advance(A().ABANDON_WINDOW + 1)
		notNil(saved().log[REPEAT], "the new one stays")
		helper()
		Mock.quests.Progress(REPEAT, 1, 3)
		alone()
		Mock.Reload()
		notNil(flags().quests[REPEAT])
		abandon(REPEAT)
		Mock.Advance(A().ABANDON_WINDOW + 0.1)
		isNil(flags().quests[REPEAT])
	end)

	it("keep the verdict of a real turn-in of that quest, whatever comes first", function()
		for name, hand in pairs({
			["the turn-in first"] = function() turnIn(REPEAT) end,
			["the removal first"] = function() abandon(REPEAT) Mock.Advance(1) Mock.TurnIn(REPEAT) end,
			["the client stood still between"] = function()
				abandon(REPEAT)
				Mock.StepClock(6)
				Mock.Advance(0.1)
				Mock.TurnIn(REPEAT)
			end,
		}) do
			T.boot(on(30))
			boostedAgain()
			hand()
			eq(only("ADV_QUEST").why, "BOOST:G", name)
			isNil(flags().quests[REPEAT], name .. ": the flag has served")
			Mock.Advance(A().ABANDON_WINDOW + 1)
			eq(count(), 1, name)
		end
	end)

	it("leave alone the one taken again right after its turn-in, when the removal comes last", function()
		Mock.completed[REPEAT] = true
		accept(REPEAT, { l = 30, repeatable = true })
		Mock.TurnIn(REPEAT)
		accept(REPEAT, { l = 30, repeatable = true })
		helper()
		Mock.quests.Progress(REPEAT, 1, 3)
		Mock.Fire("QUEST_REMOVED", REPEAT, false)
		alone()
		Mock.Advance(A().ABANDON_WINDOW + 1)
		notNil(flags().quests[REPEAT])
		notNil(saved().log[REPEAT])
	end)

	it("keep the flag when nobody knows whether the quest was done before", function()
		boostedAgain()
		Mock.HideReturns("C_QuestLog.IsQuestFlaggedCompleted")
		accept(REPEAT, { l = 30, repeatable = true })
		Mock.HideReturns("C_QuestLog.IsQuestFlaggedCompleted", false)
		abandon(REPEAT)
		Mock.Advance(A().ABANDON_WINDOW + 1)
		notNil(flags().quests[REPEAT])
	end)

	it("are not an abandon when the turn-in comes after the removal, and the flag stays for it", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 8)
		alone()
		abandon(QUEST)
		Mock.Advance(1)
		notNil(flags().quests[QUEST])
		Mock.TurnIn(QUEST)
		eq(only("ADV_QUEST").why, "BOOST:G")
		Mock.Advance(A().ABANDON_WINDOW + 1)
		eq(count(), 1)
	end)

	it("are not an abandon for a completed quest whose turn-in was not seen", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 8)
		alone()
		Mock.completed[QUEST] = true
		abandon(QUEST)
		Mock.Advance(A().ABANDON_WINDOW + 1)
		notNil(flags().quests[QUEST])
		notNil(saved().log[QUEST])
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("anti-boost (SPEC-02 §8.6.2)", function()
	before_boot(on(30))

	it("A15: a level 30 grouped with a level 45 turns in a level 30 quest for 0 PP, BOOST:G", function()
		accept(QUEST, { l = 30 })
		helper(45)
		Mock.quests.Progress(QUEST, 1, 8)
		turnIn(QUEST)
		local ev = only("ADV_QUEST")
		eq(ev.pp, 0)
		eq(ev.why, "BOOST:G")
		eq(ev.c.pl, 30)
		eq(ev.c.gmx, 45)
		eq(points(), 0)
	end)

	it("A15: the level 45 of that group gets 45 / 15 = 3 PP for it", function()
		T.boot(on(45))
		accept(QUEST, { l = 30 })
		helper(30)
		turnIn(QUEST)
		local ev = only("ADV_QUEST")
		eq(ev.pp, 3)
		isNil(ev.why)
		eq(count(), 1, "DIP_HELP_LOW is Diplomat's (M5)")
	end)

	it("voids the turn-in of a quest whose objective advanced while boosted, and keeps it used", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 1)
		alone()
		Mock.quests.Progress(QUEST, 1, 8)
		Mock.StepClock(3600)
		turnIn(QUEST)
		local ev = only("ADV_QUEST")
		eq(ev.why, "BOOST:G")
		eq(ev.pp, 0)
		eq(ev.c.gmx, 30, "alone at the turn-in")
		isNil(flags().quests[QUEST], "the flag is cleared at the turn-in")
		again(QUEST)
		eq(count(), 1, "a voided one-time event stays used (Q13)")
	end)

	it("counts a quest whose objectives all advanced before the helper came", function()
		accept(QUEST)
		Mock.quests.Progress(QUEST, 1, 8)
		helper()
		alone()
		turnIn(QUEST)
		eq(only("ADV_QUEST").pp, 45)
	end)

	it("voids a turn-in made while boosted, even with clean objectives", function()
		accept(QUEST)
		Mock.quests.Progress(QUEST, 1, 8)
		helper()
		turnIn(QUEST)
		eq(only("ADV_QUEST").why, "BOOST:G")
	end)

	it("voids an objective advanced with the help of a player out of the group (A1)", function()
		accept(QUEST)
		Mock.nameplates.Set({ { level = 27, target = "player" }, { level = 50, player = true, target = "target" } })
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(0.6)
		Mock.quests.Progress(QUEST, 1, 8)
		Mock.SetCombat(false)
		Mock.nameplates.Set({})
		Mock.Advance(120)
		turnIn(QUEST)
		eq(only("ADV_QUEST").why, "BOOST:A1")
	end)

	it("voids only that turn-in of a repeatable quest", function()
		accept(REPEAT, { l = 30, frequency = 1 })
		helper()
		Mock.quests.Progress(REPEAT, 1, 8)
		alone()
		turnIn(REPEAT)
		again(REPEAT)
		eq(events("ADV_QUEST")[1].why, "BOOST:G")
		eq(events("ADV_QUEST")[2].pp, 45)
	end)

	it("keeps the flag through a /reload", function()
		accept(QUEST)
		helper()
		Mock.quests.Progress(QUEST, 1, 8)
		alone()
		Mock.Reload()
		turnIn(QUEST)
		eq(only("ADV_QUEST").why, "BOOST:G")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("storylines (ADV_STORY, made-up chains)", function()
	before_boot(on(30))

	it("ships without any chain, so no storyline gives points (Q28)", function()
		deepEq(NS.Quests.chains, {})
		for _, id in ipairs({ 90810, 90811, 90812 }) do complete(id) end
		eq(count("ADV_STORY"), 0)
	end)

	it("records the chain at the turn-in that completes it, once", function()
		content()
		complete(90810)
		complete(90811)
		eq(count("ADV_STORY"), 0)
		complete(90812)
		local ev = only("ADV_STORY")
		eq(ev.k, "st:c01")
		eq(ev.c.v, 1000)
		eq(ev.pp, 1000)
		eq(ev.t, events("ADV_QUEST_ELITE")[1].t)
		Mock.completed[90812] = nil
		Mock.StepClock(60)
		complete(90812)
		eq(count("ADV_STORY"), 1)
	end)

	it("counts the quest just turned in before the client flags it", function()
		content()
		Mock.completed[90810], Mock.completed[90811] = true, true
		Mock.Fire("QUEST_TURNED_IN", 90812, 0, 0)
		eq(count("ADV_STORY"), 1)
	end)

	it("completes every chain that shares the quest, in any order of the quests", function()
		content()
		Mock.completed[90811], Mock.completed[90812] = true, true
		complete(90820)
		eq(only("ADV_STORY").pp, 500)
		complete(90810)
		eq(count("ADV_STORY"), 2)
		eq(at("st:c01").pp, 1000)
	end)

	it("is voided when the turn-in that completes it is boosted", function()
		content()
		Mock.completed[90810], Mock.completed[90811] = true, true
		accept(90812)
		helper()
		turnIn(90812)
		eq(only("ADV_STORY").why, "BOOST:G")
		eq(only("ADV_STORY").pp, 0)
	end)

	it("is voided when an objective of that quest advanced while boosted", function()
		content()
		Mock.completed[90810], Mock.completed[90811] = true, true
		accept(90812)
		helper()
		Mock.quests.Progress(90812, 1, 8)
		alone()
		turnIn(90812)
		eq(only("ADV_STORY").why, "BOOST:G")
	end)

	it("keeps the key of a chain without a value", function()
		NS.Quests.Set({ chains = { c09 = { q = { QUEST }, src = "obs" } } })
		complete(QUEST)
		eq(count("ADV_STORY"), 0)
		eq(skipped().NO_DATA, 1)
		falsy(NS.Ledger:IsConsumed("ADV_STORY", "st:c09"))
	end)

	it("ignores a chain without quests", function()
		NS.Quests.Set({ chains = { c09 = { v = 500, q = {}, src = "obs" } } })
		complete(QUEST)
		eq(count("ADV_STORY"), 0)
		eq(tracker().counts.errors, 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("reputation standings", function()
	-- Boots with these factions in the list: { [factionID] = reaction }.
	local function withFactions(list, level)
		return function(M)
			on(level or 30)(M)
			local rows = {}
			for factionID, reaction in pairs(list) do
				rows[#rows + 1] = { factionID = factionID, standing = reaction * 1000, reaction = reaction, header = false,
					name = "Faction" }
			end
			table.sort(rows, function(a, b) return a.factionID < b.factionID end)
			M.reputation.list = rows
		end
	end
	-- The list is read a moment after the event.
	local function settle() Mock.Advance(A().REP_DELAY + 0.2) end
	local function reach(factionID, reaction)
		Mock.reputation.Gain(factionID, 1000, reaction)
		settle()
	end
	before_boot(withFactions({ [FACTION] = 4, [OTHER] = 8 }))

	it("takes the first reading as the baseline: no points", function()
		eq(count(), 0)
		deepEq(saved().rep, { [FACTION] = 4, [OTHER] = 8 })
	end)

	it("gives each standing from Friendly to Exalted once", function()
		local worth = { 100, 250, 600, 1500 }
		for i, s in ipairs({ 5, 6, 7, 8 }) do
			Mock.StepClock(60)
			reach(FACTION, s)
			local ev = at("rep:69:" .. s)
			eq(ev.c.s, s)
			eq(ev.pp, worth[i])
			isNil(ev.why)
		end
		reach(FACTION, 8)
		eq(count(), 4)
		eq(points(), 2450)
	end)

	it("records every standing passed at once", function()
		reach(FACTION, 7)
		eq(count(), 3)
		eq(points(), 950)
	end)

	it("gives nothing below Friendly", function()
		T.boot(withFactions({ [FACTION] = 1 }))
		reach(FACTION, 2)
		reach(FACTION, 4)
		eq(count(), 0)
		eq(saved().rep[FACTION], 4)
		reach(FACTION, 5)
		eq(only("ADV_REP_STANDING").pp, 100)
	end)

	it("never lowers the baseline: a standing lost and regained gives nothing", function()
		reach(OTHER, 4)
		eq(saved().rep[OTHER], 8)
		reach(OTHER, 8)
		eq(count(), 0)
	end)

	it("only takes the baseline of a faction seen for the first time", function()
		Mock.reputation.Set({ { factionID = FACTION, standing = 1, reaction = 4 },
			{ factionID = 90, standing = 9000, reaction = 6 } })
		settle()
		eq(count(), 0)
		reach(90, 7)
		eq(only("ADV_REP_STANDING").k, "rep:90:7")
	end)

	it("records a standing that rose while the faction was hidden", function()
		Mock.reputation.Set({})
		Mock.reputation.Set({ { factionID = FACTION, standing = 3000, reaction = 5 } })
		settle()
		eq(only("ADV_REP_STANDING").k, "rep:69:5")
	end)

	it("keeps the baseline through a /reload, and records at the login what rose meanwhile", function()
		reach(FACTION, 5)
		Mock.reputation.list[1].reaction = 6
		Mock.StepClock(60)
		Mock.Reload()
		eq(count("ADV_REP_STANDING"), 2)
		eq(at("rep:69:6").pp, 250)
		Mock.Reload()
		eq(count(), 2)
	end)

	it("voids a standing reached while boosted, and not the next one", function()
		helper()
		reach(FACTION, 5)
		eq(only("ADV_REP_STANDING").why, "BOOST:G")
		eq(only("ADV_REP_STANDING").pp, 0)
		Mock.StepClock(60)
		isNil(flags().reps[FACTION], "cleared once the standing is recorded")
		alone()
		reach(FACTION, 6)
		eq(at("rep:69:6").pp, 250)
	end)

	it("voids a standing whose reputation came in part while boosted", function()
		helper()
		Mock.reputation.Gain(FACTION, 500)
		alone()
		notNil(flags().reps[FACTION])
		Mock.StepClock(3600)
		reach(FACTION, 6)
		eq(count("ADV_REP_STANDING"), 2)
		for _, ev in ipairs(ledger()) do eq(ev.why, "BOOST:G") end
		isNil(flags().reps[FACTION])
		Mock.StepClock(60)
		reach(FACTION, 7)
		eq(at("rep:69:7").pp, 600)
	end)

	it("keeps the flag while the faction passes standings that give nothing", function()
		T.boot(withFactions({ [FACTION] = 2 }))
		helper()
		Mock.reputation.Gain(FACTION, 500)
		alone()
		reach(FACTION, 4)
		notNil(flags().reps[FACTION])
		reach(FACTION, 5)
		eq(only("ADV_REP_STANDING").why, "BOOST:G")
	end)

	-- Counts the rows of the list the client was asked for.
	local function rows()
		local real, calls = C_Reputation.GetFactionDataByIndex, { n = 0 }
		C_Reputation.GetFactionDataByIndex = function(...)
			calls.n = calls.n + 1
			return real(...)
		end
		return calls
	end

	it("reads the list once for the events that come together, and records the gain once (#96)", function()
		local list = {}
		for i = 1, 80 do
			list[i] = { factionID = 100 + i, standing = 3000, reaction = 4 }
		end
		Mock.reputation.Set(list)
		Mock.Advance(3)
		local calls = rows()
		Mock.reputation.list[1].reaction = 5
		for _ = 1, 10 do Mock.Fire("UPDATE_FACTION") end
		Mock.Advance(3)
		eq(calls.n, 80, "one reading of 80 rows")
		eq(only("ADV_REP_STANDING").k, "rep:101:5")
	end)

	it("reads again for events that come later, and nothing without an event (#96)", function()
		local calls = rows()
		Mock.Fire("UPDATE_FACTION")
		Mock.Advance(3)
		eq(calls.n, 2)
		Mock.Advance(60)
		eq(calls.n, 2)
		Mock.Fire("UPDATE_FACTION")
		Mock.Advance(3)
		eq(calls.n, 4)
	end)

	it("dates a gain at its event, not at the reading (#96)", function()
		local t = GetServerTime()
		Mock.reputation.Gain(FACTION, 1000, 5)
		Mock.Advance(3)
		eq(only("ADV_REP_STANDING").t, t)
	end)

	it("takes the group of the moment of the gain, also when the members change before the reading (#96)", function()
		Mock.reputation.Gain(FACTION, 1000, 5)
		Mock.group.members = { { name = "Late", guid = "Player-1-00002001", level = 45, class = "WARRIOR", subgroup = 1,
			connected = true } }   -- the roster changes, its event comes later
		Mock.Advance(3)
		local ev = only("ADV_REP_STANDING")
		eq(ev.c.gmx, 30)
		isNil(ev.why)
	end)

	it("skips a secret or impossible standing without an error", function()
		local original = C_Reputation.GetFactionDataByIndex
		C_Reputation.GetFactionDataByIndex = function(i)
			local data = original(i)
			if data and data.factionID == FACTION then data.reaction = Mock.SECRET end
			if data and data.factionID == OTHER then data.reaction = 12 end
			return data
		end
		Mock.Fire("UPDATE_FACTION")
		settle()
		C_Reputation.GetFactionDataByIndex = original
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
		deepEq(saved().rep, { [FACTION] = 4, [OTHER] = 8 })
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("what the client does not say", function()
	before_boot(on(30))

	it("skips a secret quest id at the accept, the turn-in and the removal", function()
		for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED" }) do
			Mock.Fire(event, Mock.Secret(812), 0, 0)
		end
		eq(count(), 0)
		eq(skipped().SECRET, 3)
		eq(tracker().counts.errors, 0)
		deepEq(quests(), {})
	end)

	it("records the minimum when the level is secret", function()
		Mock.HideReturns("C_QuestLog.GetQuestDifficultyLevel", true)
		complete(QUEST, { l = 30 })
		Mock.HideReturns("C_QuestLog.GetQuestDifficultyLevel", false)
		eq(only("ADV_QUEST").pp, 10)
		isNil(only("ADV_QUEST").c.l)
	end)

	it("never raises with every quest and reputation API secret or missing", function()
		local paths = { "C_QuestLog.GetNumQuestLogEntries", "C_QuestLog.GetInfo", "C_QuestLog.GetQuestDifficultyLevel",
			"C_QuestLog.GetQuestTagInfo", "C_QuestLog.IsRepeatableQuest", "C_QuestLog.GetLogIndexForQuestID",
			"C_QuestLog.IsQuestFlaggedCompleted", "C_Reputation.GetNumFactions", "C_Reputation.GetFactionDataByIndex" }
		content()
		for _, path in ipairs(paths) do Mock.HideReturns(path, true) end
		complete(90812)
		abandon(QUEST)
		Mock.Fire("UPDATE_FACTION")
		Mock.Advance(5)
		for _, path in ipairs(paths) do Mock.HideReturns(path, false) end
		C_QuestLog, C_Reputation = nil, nil
		Mock.Fire("QUEST_ACCEPTED", QUEST)
		Mock.Fire("QUEST_TURNED_IN", QUEST, 0, 0)
		Mock.Fire("QUEST_REMOVED", ELITE, false)
		Mock.Fire("QUEST_LOG_UPDATE")
		Mock.Fire("UPDATE_FACTION")
		Mock.Advance(5)
		eq(tracker().counts.errors, 0)
		eq(count("ADV_STORY"), 0)
	end)

	it("records nothing for Legacy: there is no source yet (V7, R11)", function()
		complete(QUEST)
		eq(count("ADV_LEGACY"), 0)
		notNil(NS.Ruleset.Rule(1, "ADV_LEGACY"), "the rule stays in the ruleset")
		falsy(NS.Compat.Legacy)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the switch and the saved data", function()
	it("with the switch off registers nothing, writes nothing and records nothing", function()
		T.boot(function(M) M.features = { adventurer = false, backfill = false } end)
		falsy(NS.Features.adventurer)
		notNil(tracker())
		deepEq(tracker().listening, {})
		Mock.reputation.Set({ { factionID = FACTION, reaction = 4 } })
		complete(QUEST)
		Mock.reputation.Gain(FACTION, 1000, 8)
		Mock.Advance(5)
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.adventurer)
	end)

	it("listens to the quest and reputation events with the switch on", function()
		T.boot(on())
		for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
			"UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }) do
			truthy(tracker().listening[event], event)
		end
	end)

	it("stops when the switch goes off, the waiting timers too", function()
		T.boot(on())
		accept(QUEST)
		abandon(QUEST)
		Mock.Fire("QUEST_LOG_UPDATE")
		NS.Features.adventurer = false
		Mock.Advance(5)
		notNil(saved().log[QUEST], "nothing written after the switch went off")
		complete(ELITE)
		eq(count(), 0)
		eq(tracker().counts.errors, 0)
	end)

	it("in read-only mode records nothing and changes no saved data", function()
		T.boot(on())
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		complete(QUEST)
		Mock.reputation.Set({ { factionID = FACTION, reaction = 4 } })
		Mock.reputation.Gain(FACTION, 1000, 5)
		Mock.Advance(3)
		eq(count(), 0)
		local state = AzerothPrestigeCharDB.trackers.adventurer
		deepEq(state and state.log or {}, {})
		isNil(state and state.rep and state.rep[FACTION])
		eq(tracker().counts.errors, 0)
		NS.Config.readOnly.char = nil
	end)

	it("replaces damaged saved data without an error", function()
		T.boot(function(M)
			on()(M)
			M.reputation.list = { { factionID = FACTION, standing = 1, reaction = 5, header = false, name = "Faction" } }
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1,
				trackers = { adventurer = { log = "x", rep = { [FACTION] = "high" } } } } }
		end)
		eq(saved().rep[FACTION], 5, "a bad baseline is taken again")
		eq(count(), 0)
		complete(QUEST)
		eq(count("ADV_QUEST"), 1)
		eq(tracker().counts.errors, 0)
	end)
end)
