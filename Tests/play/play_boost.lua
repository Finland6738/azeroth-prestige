-- A boost that starts, changes and ends: the group (G), a helper outside it (A1, A2), a buff (A3), a trade (A4), with the
-- quest and the standing that were helped, a /reload inside a window, and the end of the rule at level 51.
play.scene("a boost", function(M)
	M.player.level = 25
	M.reputation.Set({ { factionID = 69, standing = 2500, reaction = 4 }, { factionID = 72, standing = 2500, reaction = 4 } })
end, function()
	local function helper(level, target)
		Mock.nameplates.Set({ { level = 27, target = "player" }, { level = level, player = true, target = target } })
		Mock.nameplates.SetTarget(1)
	end
	Mock.Advance(20)
	play.accept(812, { l = 25 })
	play.accept(813, { l = 25 }, { { numRequired = 5 } })
	play.accept(814, { l = 25 })

	play.discover(90370, 9412)

	play.step("a member far above: G")
	play.party(24, 45)
	Mock.Advance(1)
	Mock.quests.Progress(812, 1, 4)
	Mock.reputation.Gain(69, 250)
	Mock.Advance(2)
	play.discover(90362, 9411)
	play.step("one level at a time")
	Mock.group.SetLevel(2, 34)
	Mock.Advance(2)
	play.quest(820, { l = 25 })
	Mock.group.SetLevel(2, 35)
	Mock.Advance(2)
	play.quest(821, { l = 25 })
	Mock.group.Leave()
	Mock.Advance(5)

	play.step("a helper outside the group: A1")
	helper(50, "target")
	Mock.SetCombat(true)
	Mock.Advance(1)
	Mock.quests.Progress(813, 1, 5)
	Mock.Advance(5)
	play.reload()
	Mock.Advance(20)
	play.step("the window goes on, then ends")
	Mock.nameplates.Set({ { level = 27 } })
	Mock.SetCombat(false)
	play.quest(822, { l = 25 })
	Mock.Advance(70)
	play.quest(823, { l = 25 })

	play.step("the target attacks a helper: A2, and G takes its place")
	Mock.nameplates.Set({ { level = 27, target = "nameplate2" }, { level = 45, player = true, combat = false } })
	Mock.nameplates.SetTarget(1)
	Mock.SetCombat(true)
	Mock.Advance(1)
	play.party(-1)
	Mock.Advance(1)
	Mock.group.Leave()
	Mock.nameplates.Set({})
	Mock.SetCombat(false)
	Mock.Advance(70)

	play.step("a quest turned in while its progress waits to be read")
	local function waiting(id, freeze, turnedInFirst)
		play.accept(id, { l = 25 })
		helper(50, "target")
		Mock.SetCombat(true)
		Mock.Advance(1)
		Mock.nameplates.Set({})
		Mock.SetCombat(false)
		Mock.Advance(56)
		Mock.quests.Progress(id, 1, 3)
		if freeze then Mock.StepClock(8) end   -- the game stands still: the turn-in comes before any timer
		if turnedInFirst then   -- the client's order is not known (I6)
			Mock.completed[id] = true
			Mock.Fire("QUEST_TURNED_IN", id, 100, 0)
			Mock.quests.Remove(id)
			Mock.Fire("QUEST_REMOVED", id, false)
		else
			play.turnIn(id)
		end
		Mock.Advance(70)
	end
	waiting(815, false)
	waiting(816, true)
	waiting(817, false, true)
	waiting(818, true, true)

	play.step("a buff from outside: A3")
	Mock.nameplates.Set({ { level = 60, player = true } })
	Mock.auras.Set({ { auraInstanceID = 11, sourceUnit = "nameplate1" } })
	Mock.Advance(10)
	Mock.SetCombat(true)
	Mock.Advance(1)
	play.discover(90363, 9411)
	Mock.SetCombat(false)
	Mock.Advance(70)

	play.step("a buff, and the fight a minute later, or more")
	for i, wait in ipairs({ 60, 61 }) do
		Mock.nameplates.Set({ { level = 60, player = true } })
		Mock.auras.Set({ { auraInstanceID = 20 + i, sourceUnit = "nameplate1" } })
		Mock.StepClock(wait)
		Mock.SetCombat(true)
		Mock.Advance(1)
		Mock.SetCombat(false)
		Mock.nameplates.Set({})
		Mock.Advance(70)
	end

	play.step("the last second of a window")
	for _, wait in ipairs({ 59, 60 }) do
		helper(50, "player")
		Mock.SetCombat(true)
		Mock.Advance(1)
		Mock.nameplates.Set({})
		Mock.SetCombat(false)
		Mock.StepClock(wait)
		play.record(NS, "MER_TRADE", "partner:late" .. wait, {})
		Mock.Advance(70)
	end

	play.step("who is no helper")
	for _, plate in ipairs({ { level = 34, player = true, target = "player" }, { level = 50, player = true, target = "player", combat = false },
		{ level = 50, target = "player" }, { level = 50, player = true }, { level = -1, player = true, target = "target" } }) do
		Mock.nameplates.Set({ { level = 27, target = "player" }, plate })
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(1)
		Mock.SetCombat(false)
		Mock.nameplates.Set({})
		Mock.Advance(70)
	end

	play.step("a member whose level comes late")
	play.party(24, 0)
	Mock.Advance(32)
	Mock.group.SetLevel(2, 45)
	Mock.Advance(8)
	Mock.group.Leave()
	Mock.Advance(2)
	play.party(24, 0)
	Mock.Advance(63)
	Mock.nameplates.Set({})
	play.commands({ "/azp debug" })
	Mock.group.Leave()
	Mock.Advance(2)

	play.step("a trade: A4")
	play.record(NS, "MER_TRADE", "partner:Rich", { o = "Rich-TestRealm" }, { span = { giver = 60 } })
	play.record(NS, "MER_TRADE", "partner:Poor", { o = "Poor-TestRealm" }, { span = { giver = 30 } })

	play.saved()
	play.step("what was helped is turned in")
	play.turnIn(812)
	play.turnIn(813)
	play.turnIn(814)
	Mock.reputation.Gain(69, 300, 5)
	Mock.reputation.Gain(72, 600, 5)
	Mock.Advance(5)
	play.relog(600)
	Mock.Advance(5)

	play.step("a dungeon with a helper, and a boss without")
	play.enter(play.DUNGEON)
	play.party(60)
	play.pull(90011, true)
	Mock.group.Leave()
	play.pull(90012, true)
	play.leave()

	play.step("a helper who leaves in the middle of a fight")
	play.enter(play.DUNGEON)
	Mock.SetCombat(true)
	play.party(60)
	Mock.StartEncounter(90013)
	Mock.StepClock(30)
	Mock.group.Leave()
	Mock.StepClock(30)
	Mock.EndEncounter(true)
	Mock.SetCombat(false)
	play.leave()

	play.step("level 51 ends it")
	Mock.player.level = 50
	Mock.Fire("PLAYER_LEVEL_UP", 50)
	play.party(60)
	Mock.Advance(1)
	Mock.player.level = 51
	Mock.Fire("PLAYER_LEVEL_UP", 51)
	Mock.Advance(1)
	play.quest(830, { l = 50 })
	play.commands({ "/azp stats", "/azp debug" })
	play.finish()
end)

-- What the last session left of the anti-boost: too old, too many, not true.
local NOW, DAY = 1767225600, 86400
play.scene("the saved state of a boost", function(M)
	M.player.level = 25
	local spans, quests, reps = {}, {}, {}
	for i = 1, 205 do spans[i] = { a = NOW - 5000 + i, b = NOW - 4000 + i, g = "A1" } end
	for i, b in ipairs({ NOW - DAY - 1, NOW - DAY, NOW - DAY + 1 }) do spans[#spans + 1] = { a = NOW - 2 * DAY + i, b = b, g = "A3" } end
	spans[#spans + 1] = { a = NOW - 60, g = "G" }
	spans[#spans + 1] = { a = NOW - 10, b = NOW - 20, g = "A1" }
	spans[#spans + 1] = { a = NOW - 10, b = NOW + 20, g = "B1" }
	spans[#spans + 1] = { a = NOW - 30, b = NOW + 30, g = "A2" }
	for i = 1, 203 do quests[700 + i], reps[i] = { t = NOW - 1000 + i, g = "G" }, { t = NOW - 1000 - i, g = "A1" } end
	quests[1], reps[999] = { t = "x", g = "G" }, 7
	M.SetSavedVariables({ AzerothPrestigeCharDB = { schema = 2, charKey = "Testchar-TestRealm", guid = "Player-1-0000A001",
		createdAt = NOW - 90 * DAY, rv = 1, boost = { spans = spans, quests = quests, reps = reps } } })
end, function()
	Mock.Advance(5)
	play.quest(901, { l = 25 })
	play.quest(702, { l = 25 })
	Mock.Advance(40)
	play.quest(902, { l = 25 })
	play.finish()
end)

-- The moments in which the state changes: what was gained just before, and just after.
play.scene("the moments of a boost", function(M)
	M.player.level = 25
	M.features = { ui = false, celebrations = false, backfill = false }
	M.reputation.Set({ { factionID = 69, standing = 2500, reaction = 4 }, { factionID = 72, standing = 2500, reaction = 4 },
		{ factionID = 73, standing = 2500, reaction = 4 }, { factionID = 74, standing = 2500, reaction = 4 } })
end, function()
	local function over()
		Mock.nameplates.Set({})
		Mock.SetCombat(false)
		Mock.StepClock(61)
		Mock.Advance(2)
	end
	local function helped()   -- A1
		Mock.nameplates.Set({ { level = 27, target = "player" }, { level = 50, player = true, target = "target" } })
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(1)
	end
	Mock.Advance(20)
	for id = 841, 848 do play.accept(id, { l = 25 }) end
	Mock.Advance(2)

	play.step("gained a moment before the help begins")
	Mock.reputation.Gain(69, 600, 5)
	play.party(60)
	Mock.Advance(3)
	play.step("and a moment before it ends")
	Mock.reputation.Gain(72, 600, 5)
	Mock.quests.Progress(841, 1, 2)
	Mock.group.Leave()
	Mock.Advance(3)
	play.turnIn(841)
	play.step("another trigger takes its place, with something that waits")
	helped()
	Mock.reputation.Gain(73, 100)
	Mock.quests.Progress(842, 1, 2)
	play.party(60)
	Mock.Advance(2)
	Mock.group.Leave()
	over()
	Mock.reputation.Gain(73, 500, 5)
	Mock.Advance(3)
	play.saved()
	play.turnIn(842)
	play.step("a quest accepted while it lasts, advanced at once")
	helped()
	play.accept(849, { l = 25 })
	Mock.quests.Progress(849, 1, 2)
	Mock.Advance(2)
	play.accept(850, { l = 25 })
	Mock.Advance(2)
	over()
	Mock.quests.Progress(850, 1, 2)
	play.turnIn(849)
	play.turnIn(850)
	play.step("the last seconds: advanced while the end is near")
	helped()
	Mock.nameplates.Set({})
	Mock.SetCombat(false)
	Mock.StepClock(58)
	Mock.quests.Progress(843, 1, 2)
	Mock.StepClock(6)
	play.turnIn(843)
	Mock.Advance(2)
	play.step("a quest abandoned, and taken again")
	helped()
	Mock.quests.Progress(844, 1, 2)
	Mock.Advance(2)
	over()
	play.abandon(844)
	Mock.Advance(3)
	play.accept(844)
	Mock.Advance(1)
	play.turnIn(844)
	play.step("who helps, as the player sees it")
	helped()
	play.reason(NS)
	play.party(30, 60, 50)
	play.reason(NS)
	Mock.group.Leave()
	over()
	Mock.nameplates.Set({ { level = 60, player = true } })
	Mock.auras.Set({ { auraInstanceID = 31, sourceUnit = "nameplate1" } })
	Mock.SetCombat(true)
	Mock.Advance(1)
	play.reason(NS)
	play.step("the same buff does not count twice; a new one in the fight does")
	Mock.SetCombat(false)
	Mock.StepClock(30)
	Mock.SetCombat(true)
	Mock.StepClock(20)
	Mock.auras.Set({ { auraInstanceID = 31, sourceUnit = "nameplate1" }, { auraInstanceID = 32, sourceUnit = "nameplate1" } })
	Mock.Advance(1)
	play.reason(NS)
	over()
	play.step("an unknown level again, after many looks")
	play.party(24, 0)
	Mock.Advance(63)
	play.party(24, 0, 24)
	Mock.Advance(7)
	Mock.group.members[2].level = 60   -- no event says it
	Mock.Advance(6)
	play.reason(NS)
	Mock.group.Leave()
	Mock.Advance(1)

	play.step("the verdict, from what an event says")
	play.record(NS, "MER_STREAK", "week:1", { pl = 25, gmx = 35 })
	play.record(NS, "MER_STREAK", "week:2", { pl = 25, gmx = 34 })
	play.record(NS, "MER_STREAK", "week:3", { pl = 25, gmx = -1 })
	play.record(NS, "MER_STREAK", "week:4", { pl = 50, gmx = 60 })
	play.record(NS, "MER_STREAK", "week:5", { pl = 51, gmx = 61 })
	play.record(NS, "DEL_CLEAR", "run:1", { l = 25, g = 5 }, { span = { bossVoid = "BOOST:A2" } })
	play.record(NS, "DEL_CLEAR", "run:2", { l = 25, g = 5 }, { span = { bossVoid = "other" } })
	local from = GetServerTime()
	helped()
	over()
	local to = GetServerTime()
	for i, span in ipairs({ { from = from - 9, to = from - 1 }, { from = from - 9, to = to }, { from = to, to = to + 5 }, { from = from - 9 }, {},
		{ from = from + 5, to = from - 5 }, { from = from - 9, to = from } }) do
		play.record(NS, "DEL_BOSS", "enc:" .. i, { l = 25, g = 5 }, { span = span })
	end
	helped()
	play.record(NS, "PAT_AREA", "area:bf", {}, { src = "BF" })
	play.record(NS, "MER_STREAK", "week:50", { pl = 50 })
	play.record(NS, "MER_STREAK", "week:51", { pl = 51 })
	Mock.quests.Progress(845, 1, 2)
	Mock.Advance(2)
	over()
	play.record(NS, "ADV_STORY", "st:1", { v = 500 }, { span = { quest = 845 } })
	play.record(NS, "ADV_STORY", "st:2", { v = 500 }, { span = { quest = 846 } })

	play.step("the logout with something that waits")
	helped()
	Mock.nameplates.Set({})
	Mock.SetCombat(false)
	Mock.quests.Progress(846, 1, 2)
	Mock.reputation.Gain(74, 100)
	play.relog(300)
	Mock.Advance(3)
	play.turnIn(846)
	Mock.reputation.Gain(74, 500, 5)
	Mock.Advance(3)

	play.step("the next level is told before the client shows it")
	Mock.player.level = 50
	Mock.Fire("PLAYER_LEVEL_UP", 50)
	play.party(60)
	Mock.Advance(1)
	Mock.Fire("PLAYER_LEVEL_UP", 51)
	play.record(NS, "MER_STREAK", "week:52", { pl = 51 })
	Mock.Advance(1)
	Mock.player.level = 51
	Mock.Advance(1)
	Mock.group.Leave()
	play.finish()
end)

-- The client stands still over the end of a window, and a quest whose last objective advanced before it leaves the log before its
-- turn-in: what happened is told in every order. Beside it, quests that must keep their points.
play.scene("a client that stands still at the end of a boost", function(M)
	M.player.level = 25
	M.features = { ui = false, celebrations = false, backfill = false }
end, function()
	local function helped(id, objectives)   -- A1, and 4 s before it ends
		play.accept(id, { l = 25 }, objectives)
		Mock.nameplates.Set({ { level = 27, target = "player" }, { level = 50, player = true, target = "target" } })
		Mock.nameplates.SetTarget(1)
		Mock.SetCombat(true)
		Mock.Advance(1)
		Mock.nameplates.Set({})
		Mock.SetCombat(false)
		Mock.Advance(55)
	end
	local function gone(id)   -- out of the log, and nobody has said it yet
		for i, q in ipairs(Mock.quests.list) do
			if q.questID == id then table.remove(Mock.quests.list, i) break end
		end
	end
	local function turnedIn(id)
		Mock.completed[id] = true
		Mock.Fire("QUEST_TURNED_IN", id, 100, 0)
	end
	local function log() Mock.Fire("QUEST_LOG_UPDATE") end
	local function removed(id) Mock.Fire("QUEST_REMOVED", id, false) end
	Mock.Advance(20)

	local stuck = {
		{ "the log first", function(id) gone(id) log() removed(id) turnedIn(id) end },
		{ "the timers first", function(id) gone(id) Mock.Advance(0.2) removed(id) log() turnedIn(id) end },
		{ "the turn-in first", function(id) gone(id) turnedIn(id) log() removed(id) end },
		{ "the removal, and it stands still again", function(id)
			gone(id) log() removed(id)
			Mock.StepClock(7)
			Mock.Advance(0.2)
			turnedIn(id)
		end },
	}
	for i, case in ipairs(stuck) do
		play.step("the last objective, then: " .. case[1])
		local id = 860 + i
		helped(id)
		Mock.quests.Progress(id, 1, 8)
		Mock.StepClock(8)
		case[2](id)
		Mock.Advance(10)
	end

	play.step("finished before the boost: it keeps its points")
	play.accept(870, { l = 25 })
	Mock.quests.Progress(870, 1, 8)
	helped(871)
	Mock.quests.Progress(871, 1, 2)
	Mock.StepClock(8)
	gone(870) log() removed(870) turnedIn(870)
	Mock.Advance(10)
	play.step("advanced after the end was seen: it keeps its points")
	helped(872)
	Mock.StepClock(8)
	Mock.Advance(1)
	Mock.quests.Progress(872, 1, 8)
	gone(872) log() removed(872) turnedIn(872)
	Mock.Advance(10)
	play.step("abandoned with nothing done, taken again and done alone: it keeps its points")
	helped(873)
	play.abandon(873)
	Mock.Advance(20)
	play.accept(873, { l = 25 })
	Mock.quests.Progress(873, 1, 8)
	play.turnIn(873)
	Mock.Advance(3)
	play.finish()
end)

play.scene("a client with a higher cap", function(M)
	M.player.level, M.player.maxLevel = 55, 70
	M.features = { ui = false, celebrations = false, backfill = false }
end, function()
	Mock.Advance(20)
	for _, level in ipairs({ 64, 65 }) do
		play.party(level)
		Mock.Advance(1)
		play.quest(850 + level, { l = 55 })
	end
	play.finish()
end)
