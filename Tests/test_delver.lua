-- Trackers/Delver.lua (M2.3, SPEC-03 §7.2, §7.12.2, SPEC-02 §8.3, §8.6.2): the Delver rules of dungeons and raids,
-- the eligibility of a kill, the run, DEL_WIPE_LEARN, the anti-boost of boss and run, the kills seen late, and the
-- acceptance cases A1 (local part), A2 and A12 of SPEC-10 §20. The content table here is made up (never shipped).
-- New in Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC; Mock.StepClock moves it without running the timers.
local DUNGEON, RAID, UNKNOWN = 9001, 9002, 9099
local BOSSES = { 90011, 90012, 90013, 90014, 90015 }
local OPTIONAL, LAST = 90016, 90015
local RAID_BOSSES = { 90021, 90022 }

local function D() return NS.Delver end
local function tracker() return NS.Delver.tracker end
local function ledger() return AzerothPrestigeCharDB.ledger end
local function skipped() return tracker().skipped end
local function now() return GetServerTime() end

-- The made-up content: a dungeon of level `level` with 5 bosses of that level and one optional boss, and a raid of
-- level 60 with 2 bosses.
local function content(level)
	level = level or 55
	local encounters = {}
	for _, id in ipairs(BOSSES) do encounters[id] = { i = DUNGEON, src = "obs" } end
	encounters[OPTIONAL] = { i = DUNGEON, src = "obs" }
	for _, id in ipairs(RAID_BOSSES) do encounters[id] = { i = RAID, l = 60, src = "obs" } end
	NS.Encounters.Set({
		instances = {
			[DUNGEON] = { l = level, g = 5, raid = false, last = LAST, bosses = BOSSES, optional = { OPTIONAL },
				src = "obs" },
			[RAID] = { l = 60, g = 40, raid = true, last = 90022, bosses = RAID_BOSSES, optional = {}, src = "obs" },
		},
		encounters = encounters,
	})
end

local function enter(instanceID, extra)
	local details = { instanceID = instanceID or DUNGEON, difficultyID = 1, maxPlayers = 5, type = "party" }
	if instanceID == RAID then details.difficultyID, details.maxPlayers, details.type = 9, 40, "raid" end
	for k, v in pairs(extra or {}) do details[k] = v end
	Mock.EnterInstance(details)
end

local function start(id) Mock.StartEncounter(id) end
local function finish(success, seconds)
	Mock.StepClock(seconds or 60)
	Mock.EndEncounter(success)
end
-- A pull that ends in a kill, 100 s after the one before it.
local function kill(id)
	Mock.StepClock(40)
	start(id)
	finish(true, 60)
end
local function wipe(id)
	Mock.StepClock(40)
	start(id)
	finish(false, 60)
end
local function clearAll(ids)
	for _, id in ipairs(ids or BOSSES) do kill(id) end
end

-- The events of a rule (all of them without a rule), and the sum of their points.
local function events(rule)
	local out = {}
	for _, ev in ipairs(ledger()) do
		if not rule or ev.r == rule then out[#out + 1] = ev end
	end
	return out
end
local function pp(rule)
	local sum = 0
	for _, ev in ipairs(events(rule)) do sum = sum + ev.pp end
	return sum
end
local function count(rule) return #events(rule) end

local function on(level)
	return function(M)
		M.features = { delver = true, backfill = false }
		M.player.level = level or 55
	end
end

local function lockout(instanceID, done, lockoutID, difficultyID)
	local set = {}
	for _, id in ipairs(done or {}) do set[id] = true end
	Mock.lockouts[1] = { instanceID = instanceID, lockoutID = lockoutID or 777, difficultyID = difficultyID or 1,
		done = set }
end

---------------------------------------------------------------------------------------------------------------------
describe("the eligibility (pure)", function()
	local function eligible(enc, t)
		local ok, reason = D().Eligible(enc, t)
		return ok and "OK" or reason
	end
	local function enc(extra)
		local e = { start = 1000, i = 9001, at = 9001, afk = 0 }
		for k, v in pairs(extra or {}) do e[k] = v end
		return e
	end

	it("has the constants of SPEC-01 §9.12.2", function()
		eq(D().RUN_TIMEOUT, 4 * 3600, "Q30")
		eq(D().WIPES_TO_LEARN, 5, "Q16")
		eq(D().PRESENCE, 0.5, "§8.3")
		eq(D().LOST_KILL_MAX_AGE, 3600)
	end)

	it("needs the same instance and a start", function()
		eq(eligible(enc(), 1100), "OK")
		eq(eligible(enc({ at = 9002 }), 1100), "ELSEWHERE")
		eq(eligible({ start = 1000, i = 9001 }, 1100), "ELSEWHERE", "outside any instance")
		eq(eligible({ i = 9001, at = 9001 }, 1100), "PRESENCE", "the start was not seen")
		eq(eligible(nil, 1100), "PRESENCE")
	end)

	it("needs half of the encounter without AFK time; only the AFK time is taken away", function()
		eq(eligible(enc({ afk = 50 }), 1100), "OK", "exactly half")
		eq(eligible(enc({ afk = 51 }), 1100), "PRESENCE")
		eq(eligible(enc({ afk = 500 }), 1100), "PRESENCE")
		eq(eligible(enc(), 1000), "OK", "a pull of 0 seconds counts in full")
		eq(eligible(enc({ afk = 30, afkFrom = 1075 }), 1100), "PRESENCE", "the open AFK time counts too")
	end)

	it("refuses a player AFK at the end, after the presence", function()
		eq(eligible(enc({ afkFrom = 1090 }), 1100), "AFK")
		eq(eligible(enc({ afkFrom = 900 }), 1100), "PRESENCE", "AFK from before the start: nothing present")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the worked example of SPEC-03 §7.2", function()
	before_boot(on(55))

	it("gives 550 PP for a full clear of a level 55 dungeon, plus 825 + 330 the first time", function()
		content()
		enter()
		clearAll()
		eq(pp("DEL_BOSS"), 275)
		eq(pp("DEL_CLEAR"), 110)
		eq(pp("DEL_FULL_CLEAR"), 165)
		eq(pp("DEL_FIRST_KILL"), 825)
		eq(pp("DEL_FIRST_FULL_CLEAR"), 330)
		eq(count(), 5 + 5 + 3)
		eq(NS.Ledger:Points().DEL, 550 + 825 + 330)

		Mock.StepClock(600)
		clearAll()   -- the instance was reset: the first boss is killed again, a new run
		eq(NS.Ledger:Points().DEL, 550 * 2 + 825 + 330)
		eq(count("DEL_FIRST_KILL"), 5)
		eq(count("DEL_FIRST_FULL_CLEAR"), 1)
		eq(count("DEL_PROGRESS"), 0, "only raids")
	end)

	it("gives the same at level 60: the difference is below 10", function()
		T.boot(on(60))
		content()
		enter()
		clearAll()
		eq(NS.Ledger:Points().DEL, 550 + 825 + 330)
	end)

	it("puts l, d, g in the context of every rule, and no r in a dungeon", function()
		content()
		enter(DUNGEON, { difficultyID = 2 })
		clearAll()
		for _, ev in ipairs(events()) do
			eq(ev.c.l, 55, ev.r)
			eq(ev.c.d, 2, ev.r)
			eq(ev.c.g, 5, ev.r)
			isNil(ev.c.r, ev.r)
			eq(ev.c.pl, 55, ev.r)
			eq(ev.t % 1, 0, ev.r)
		end
		eq(events("DEL_BOSS")[1].k, "enc:90011")
		eq(events("DEL_CLEAR")[1].k, "inst:9001")
		eq(events("DEL_CLEAR")[1].t, events("DEL_BOSS")[5].t, "the time of the kill that completed it")
	end)

	it("divides the points of content 10 or more levels below the player", function()
		T.boot(on(60))
		content(45)
		enter()
		kill(BOSSES[1])
		eq(pp("DEL_BOSS"), 3, "45 / 15")
		eq(pp("DEL_FIRST_KILL"), 9)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("acceptance cases (SPEC-10 §20)", function()
	before_boot(on(55))

	it("A1 (local part): every member of a group of 5 with the addon gets the same points", function()
		local results = {}
		for _, me in ipairs({ { name = "Alfa", level = 55 }, { name = "Bravo", level = 58 },
			{ name = "Charlie", level = 60 } }) do
			T.boot(function(M)
				M.features = { delver = true, backfill = false }
				M.player.name, M.player.level = me.name, me.level
			end)
			content()
			Mock.group.Set{ members = { { level = 57 }, { level = 58 }, { level = 59 }, { level = 60 } } }
			enter()
			kill(BOSSES[1])
			eq(NS.Config:MyCharKey():match("^[^-]+"), me.name)
			results[#results + 1] = { pp("DEL_BOSS"), pp("DEL_FIRST_KILL") }
		end
		deepEq(results, { { 55, 165 }, { 55, 165 }, { 55, 165 } })
	end)

	it("A2: a /reload right after a boss adds no event", function()
		content()
		enter()
		kill(BOSSES[1])
		eq(count(), 2)
		lockout(DUNGEON, { BOSSES[1] })
		Mock.Reload()
		content()
		Mock.Fire("PLAYER_ENTERING_WORLD", false, true)
		Mock.Advance(6)
		eq(count(), 2)
		isNil(AzerothPrestigeCharDB.trackers.delver.enc)
		Mock.Fire("ENCOUNTER_END", BOSSES[1], "Boss", 1, 5, 1)   -- even a repeated end adds nothing
		eq(count(), 2)
		eq(NS.Ledger:Points().DEL, 220)
	end)

	it("A12: 10 full clears in a row give 10 times the full points", function()
		content()
		enter()
		for _ = 1, 10 do
			clearAll()
			Mock.StepClock(300)
		end
		eq(count("DEL_BOSS"), 50)
		eq(count("DEL_CLEAR"), 10)
		eq(count("DEL_FULL_CLEAR"), 10)
		eq(pp("DEL_BOSS") + pp("DEL_CLEAR") + pp("DEL_FULL_CLEAR"), 5500)
		eq(NS.Ledger:Points().DEL, 5500 + 825 + 330)
		for _, ev in ipairs(events()) do isNil(ev.why, ev.r) end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("raids", function()
	before_boot(on(60))

	it("records DEL_BOSS_RAID with r = 1, the first kill times 10, and DEL_PROGRESS once", function()
		content()
		enter(RAID)
		clearAll(RAID_BOSSES)
		eq(count("DEL_BOSS"), 0)
		eq(pp("DEL_BOSS_RAID"), 360, "2 x 60 x 3")
		eq(pp("DEL_FIRST_KILL"), 1200, "2 x 60 x 10")
		eq(pp("DEL_CLEAR"), 120)
		eq(pp("DEL_FULL_CLEAR"), 180)
		eq(pp("DEL_FIRST_FULL_CLEAR"), 360)
		eq(pp("DEL_PROGRESS"), 5000)
		for _, ev in ipairs(events()) do
			eq(ev.c.r, 1, ev.r)
			eq(ev.c.g, 40, ev.r)
		end
		local progress = events("DEL_PROGRESS")[1]
		eq(progress.k, "inst:9002")
		isNil(progress.c.l)
		isNil(progress.c.d)

		Mock.StepClock(7 * 86400)
		clearAll(RAID_BOSSES)
		eq(count("DEL_FULL_CLEAR"), 2)
		eq(count("DEL_PROGRESS"), 1)
		eq(count("DEL_FIRST_FULL_CLEAR"), 1)
	end)

	it("starts a new run when the raid lockout changes", function()
		content()
		enter(RAID)
		lockout(RAID, { 90021 }, 100, 9)
		kill(90021)
		eq(D():Run().lock, 100)
		lockout(RAID, {}, 101, 9)
		kill(90022)
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 0, "the two bosses are of different lockouts")
		eq(D():Run().lock, 101)
	end)

	it("keeps the run when the lockout appears after the first encounter", function()
		content()
		enter(RAID)
		wipe(90021)
		isNil(D():Run().lock)
		lockout(RAID, {}, 100, 9)
		kill(90021)
		kill(90022)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(D():Run().wipes[90021], 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the list of the saved instances is fresh in a raid (#122)", function()
	before_boot(on(60))

	local function asked() return Mock.raidInfo.asked end
	local function enterWorld() Mock.Fire("PLAYER_ENTERING_WORLD", false, false) end
	-- The client takes a new list from the server: `lockoutID`, or no lockout at all.
	local function answer(lockoutID)
		Mock.lockouts[1] = nil
		if lockoutID then lockout(RAID, {}, lockoutID, 9) end
		Mock.Fire("UPDATE_INSTANCE_INFO")
	end

	it("is asked once when a raid is entered, and never again inside it", function()
		content()
		enter(RAID)
		enterWorld()
		eq(asked(), 1)
		Mock.Advance(10)
		answer(100)
		kill(90021)
		answer(100)
		wipe(90022)
		enterWorld()   -- a loading screen inside the raid
		Mock.Advance(10)
		eq(asked(), 1)
		Mock.EnterInstance(nil)
		enterWorld()
		eq(asked(), 1, "not outside")
		enter(RAID)
		enterWorld()
		eq(asked(), 2, "entered again")
	end)

	it("is asked a moment later when the client does not know the raid yet, at the login too", function()
		content()
		enter(RAID)
		eq(asked(), 1)
		Mock.Relog(60)
		eq(asked(), 2, "a login inside the raid")
		Mock.EnterInstance(nil)
		local real = GetInstanceInfo
		GetInstanceInfo = function() return nil end
		enter(RAID)
		enterWorld()
		eq(asked(), 2)
		GetInstanceInfo = real   -- known only after the loading screen
		Mock.Advance(6)
		eq(asked(), 3)
	end)

	it("is not asked in a dungeon, nor with the switch off", function()
		content()
		enter()
		enterWorld()
		Mock.Advance(6)
		eq(asked(), 0)
		T.boot(function(M) M.features = { delver = false, backfill = false } end)
		enter(RAID)
		enterWorld()
		Mock.Advance(6)
		eq(asked(), 0)
	end)

	it("another id after the answer: the next kill starts a new run", function()
		content()
		enter(RAID)
		enterWorld()
		answer(100)
		kill(90021)
		Mock.EnterInstance(nil)
		enterWorld()
		enter(RAID)
		enterWorld()
		answer(101)
		eq(D():Run().lock, 100, "the run that is open stays as it is until a kill")
		kill(90022)
		eq(D():Run().lock, 101)
		eq(count("DEL_FULL_CLEAR"), 0)
	end)

	it("an id that arrives late for the first time is the one of the open run, which goes on", function()
		content()
		enter(RAID)
		enterWorld()
		answer()
		kill(90021)
		local a = D():Run().a
		isNil(D():Run().lock)
		answer(100)
		eq(D():Run().lock, 100)
		kill(90022)
		eq(D():Run().a, a, "the same run")
		eq(count("DEL_FULL_CLEAR"), 1)
	end)

	it("the id the run got between two kills counts: a different one later starts a new run", function()
		content()
		enter(RAID)
		enterWorld()
		answer()
		kill(90021)
		answer(100)
		answer(101)
		eq(D():Run().lock, 100)
		kill(90022)
		eq(D():Run().lock, 101)
		eq(count("DEL_FULL_CLEAR"), 0)
	end)

	it("an id read before the answer may be an old one: the fresh one takes its place and splits nothing", function()
		content()
		lockout(RAID, {}, 90, 9)   -- what the client still had from before
		enter(RAID)
		enterWorld()
		kill(90021)
		answer(100)
		eq(D():Run().lock, 100)
		kill(90022)
		eq(count("DEL_FULL_CLEAR"), 1)
	end)

	it("an id of the run itself is not replaced: the kill before the answer was of that run", function()
		content()
		enter(RAID)
		enterWorld()
		answer(100)
		kill(90021)
		Mock.Reload()
		content()
		eq(asked(), 2)
		wipe(90022)
		answer(101)
		eq(D():Run().lock, 100)
	end)

	it("changes nothing outside, in a dungeon, in another raid, or without an open run", function()
		content()
		enter(RAID)
		enterWorld()
		answer()
		isNil(D():Run())
		kill(90021)
		Mock.EnterInstance(nil)
		answer(100)
		isNil(D():Run().lock)
		enter()
		answer(100)
		isNil(D():Run().lock)
		enter(UNKNOWN, { type = "raid", difficultyID = 9 })
		answer(100)
		isNil(D():Run().lock)
		eq(#Mock.errors, 0)
	end)

	it("works as before on a client without the request, and with a hidden list", function()
		RequestRaidInfo = nil
		content()
		lockout(RAID, {}, 100, 9)
		enter(RAID)
		enterWorld()
		kill(90021)
		eq(D():Run().lock, 100)
		Mock.HideReturns("GetSavedInstanceInfo")
		Mock.Fire("UPDATE_INSTANCE_INFO")
		eq(D():Run().lock, 100)
		kill(90022)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(#Mock.errors, 0)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the run", function()
	before_boot(on(55))

	it("does not need the optional boss, and an optional kill after it completes nothing again", function()
		content()
		enter()
		clearAll()
		eq(count("DEL_FULL_CLEAR"), 1)
		kill(OPTIONAL)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_BOSS"), 6)
	end)

	it("completes the full clear on any boss when the order changes", function()
		content()
		enter()
		clearAll({ LAST, 90011, 90012, 90013 })
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 0)
		kill(90014)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(events("DEL_FULL_CLEAR")[1].t, events("DEL_BOSS")[5].t)
	end)

	it("gives the clear but no full clear when a boss is missing", function()
		content()
		enter()
		clearAll({ 90011, 90012, 90014, LAST })
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 0)
		eq(count("DEL_FIRST_FULL_CLEAR"), 0)
	end)

	it("goes on through leaving the instance and a /reload", function()
		content()
		enter()
		clearAll({ 90011, 90012 })
		Mock.EnterInstance(nil)
		Mock.StepClock(1800)
		Mock.Reload()
		content()
		enter()
		clearAll({ 90013, 90014, LAST })
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(NS.Ledger:Points().DEL, 550 + 825 + 330)
	end)

	it("starts again after more than 4 hours, another instance, another difficulty or a reset", function()
		content()
		enter()
		kill(90011)
		Mock.StepClock(D().RUN_TIMEOUT - 100)
		kill(90012)
		truthy(D():Run().bosses[90011], "4 hours exactly: the same run")
		Mock.StepClock(D().RUN_TIMEOUT - 99)
		kill(90013)
		isNil(D():Run().bosses[90011], "more than 4 hours: a new run")

		enter(DUNGEON, { difficultyID = 2 })
		kill(90014)
		isNil(D():Run().bosses[90013])

		enter(UNKNOWN)
		Mock.bossLevels[1] = 55
		kill(555)
		eq(D():Run().i, UNKNOWN)

		enter()
		kill(90011)
		kill(90012)
		kill(90011)   -- killed twice: the instance was reset
		isNil(D():Run().bosses[90012])
		truthy(D():Run().bosses[90011])
	end)

	it("a wipe on a boss already killed also starts a new run", function()
		content()
		enter()
		clearAll({ 90011, 90012 })
		wipe(90011)
		isNil(D():Run().bosses[90012])
		eq(D():Run().wipes[90011], 1)
	end)

	-- A second end of a boss just killed: no start before it (#71).
	local function again(id, success) Mock.Fire("ENCOUNTER_END", id, "Boss", 1, 5, success or 1) end

	it("stays as it is when the client tells twice the end of a boss just killed", function()
		content()
		enter()
		kill(90011)
		wipe(90013)
		kill(90012)
		local before = D():Run()
		again(90012)
		Mock.StepClock(D().REPEAT_WINDOW)
		again(90012)
		again(90012, 0)
		deepEq(D():Run(), before)
		eq(skipped().REPEAT, 3)
		clearAll({ 90013, 90014, LAST })
		eq(count("DEL_BOSS"), 5)
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(count("DEL_FIRST_FULL_CLEAR"), 1)
		eq(NS.Ledger:Points().DEL, 550 + 825 + 330)
	end)

	it("keeps the pull of the next boss when the second end comes after its start", function()
		content()
		enter()
		kill(90011)
		start(90012)
		again(90011)
		finish(true, 60)
		eq(count("DEL_BOSS"), 2)
		eq(D():Run().bosses[90012].ok, true)
		truthy(D():Run().bosses[90011])
	end)

	it("keeps the wipes of a raid and its progress through a second end", function()
		content()
		enter(RAID)
		for _ = 1, D().WIPES_TO_LEARN do wipe(90022) end
		kill(90021)
		Mock.Fire("ENCOUNTER_END", 90021, "Boss", 9, 40, 1)
		eq(D():Run().wipes[90022], D().WIPES_TO_LEARN)
		kill(90022)
		eq(count("DEL_WIPE_LEARN"), 1)
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(count("DEL_PROGRESS"), 1)
	end)

	it("is one run when the kill read from the lockout is followed by the real end", function()
		content()
		enter()
		kill(90011)
		start(90012)
		Mock.world.encounter = nil
		Mock.SetRestriction("Encounter", false)
		Mock.StepClock(60)
		Mock.Reload()
		content()
		lockout(DUNGEON, { 90011, 90012 })
		Mock.Fire("PLAYER_ENTERING_WORLD", false, true)
		eq(count("DEL_BOSS"), 2, "from the lockout")
		Mock.StepClock(2)
		again(90012)
		eq(count("DEL_BOSS"), 2)
		truthy(D():Run().bosses[90011], "the same run")
		clearAll({ 90013, 90014, LAST })
		eq(count("DEL_FULL_CLEAR"), 1)
	end)

	it("starts again for a boss killed much later, also without its start, and at once for one pulled again", function()
		content()
		enter()
		clearAll({ 90011, 90012 })
		Mock.StepClock(900)
		again(90012)   -- the player came in during the pull, after a reset
		isNil(D():Run().bosses[90011])
		eq(D():Run().bosses[90012].ok, false)
		start(90012)
		finish(true, 5)   -- a start was seen: a real pull
		eq(D():Run().bosses[90012].ok, true)
		eq(count("DEL_BOSS"), 3)
	end)

	it("saves the run and the open encounter in the shape of SPEC-04 §10.1", function()
		content()
		enter()
		wipe(90011)
		kill(90012)
		local run = AzerothPrestigeCharDB.trackers.delver.run
		eq(run.i, DUNGEON)
		eq(run.d, 1)
		eq(run.b - run.a, 100)
		deepEq(run.bosses[90012], { t = run.b, ok = true })
		deepEq(run.wipes, { [90011] = 1 })
		start(90013)
		deepEq(AzerothPrestigeCharDB.trackers.delver.enc,
			{ e = 90013, i = DUNGEON, d = 1, a = now(), afk = 0, g = 5, raid = false })
	end)

	it("hands out a copy of the open run", function()
		content()
		isNil(D():Run())
		enter()
		kill(90011)
		local run = D():Run()
		run.bosses[90012] = { ok = true }
		isNil(D():Run().bosses[90012])
		eq(run.i, DUNGEON)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("who gets a kill", function()
	before_boot(on(55))

	it("a player who joins during the pull gets nothing for that boss, and no full clear in that run", function()
		content()
		enter()
		Mock.Fire("ENCOUNTER_END", 90011, "Boss", 1, 5, 1)
		eq(count(), 0)
		eq(skipped().PRESENCE, 1)
		clearAll({ 90012, 90013, 90014, LAST })
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 0)
		Mock.StepClock(300)
		kill(90011)   -- the first kill is still there to take
		eq(count("DEL_FIRST_KILL"), 5)
	end)

	it("a player AFK for more than half of the pull gets nothing", function()
		content()
		enter()
		start(90011)
		Mock.SetAFK(true)
		Mock.StepClock(70)
		Mock.SetAFK(false)
		finish(true, 30)
		eq(count(), 0)
		eq(skipped().PRESENCE, 1)
	end)

	it("a player AFK for less than half and back before the end gets the kill", function()
		content()
		enter()
		start(90011)
		Mock.StepClock(10)
		Mock.SetAFK(true)
		Mock.StepClock(40)
		Mock.SetAFK(false)
		finish(true, 50)
		eq(count("DEL_BOSS"), 1)
	end)

	it("a player AFK at the end gets nothing", function()
		content()
		enter()
		start(90011)
		Mock.StepClock(90)
		Mock.SetAFK(true)
		finish(true, 10)
		eq(count(), 0)
		eq(skipped().AFK, 1)
	end)

	it("counts the AFK time that was running at the start", function()
		content()
		enter()
		Mock.SetAFK(true)
		start(90011)
		Mock.StepClock(80)
		Mock.SetAFK(false)
		finish(true, 20)
		eq(skipped().PRESENCE, 1)
		eq(count(), 0)
	end)

	it("death counts as presence", function()
		content()
		enter()
		start(90011)
		Mock.flags.dead = true
		finish(true)
		eq(count("DEL_BOSS"), 1)
	end)

	it("a secret AFK answer drops the AFK requirement", function()
		content()
		enter()
		Mock.flags.afk = true
		Mock.HideReturns("UnitIsAFK", true)
		kill(90011)
		eq(count("DEL_BOSS"), 1)
	end)

	it("a player alone gets the kill: no group is needed", function()
		content()
		enter()
		kill(90011)
		eq(count("DEL_BOSS"), 1)
	end)

	it("a world boss is not Delver's", function()
		content()
		kill(90011)
		eq(count(), 0)
		eq(skipped().ELSEWHERE, 1)
		isNil(D():Run())
	end)

	it("a battleground is not a dungeon", function()
		content()
		enter(DUNGEON, { type = "pvp" })
		kill(90011)
		eq(count(), 0)
		eq(skipped().ELSEWHERE, 1)
	end)

	it("a pull started in another instance does not count", function()
		content()
		enter(RAID)
		start(90021)
		enter()
		finish(true)
		eq(count(), 0)
		eq(skipped().PRESENCE, 1, "entering the other instance forgot the open encounter")
	end)

	it("a pull that ends in another instance, with no loading screen seen, is elsewhere", function()
		content()
		enter(RAID)
		start(90021)
		AzerothPrestigeCharDB.trackers.delver.enc.i = DUNGEON
		finish(true)
		eq(count(), 0)
		eq(skipped().ELSEWHERE, 1)
		isNil(D():Run())
	end)

	it("an unreadable instance records nothing, without an error", function()
		content()
		enter()
		Mock.HideReturns("GetInstanceInfo", true)
		clearAll()
		eq(count(), 0)
		eq(skipped().ELSEWHERE, 5)
	end)

	it("skips secret encounter values without an error", function()
		content()
		enter()
		Mock.Fire("ENCOUNTER_START", Mock.SECRET, "Boss", 1, 5)
		Mock.Fire("ENCOUNTER_END", Mock.SECRET, "Boss", 1, 5, 1)
		start(90011)
		Mock.Fire("ENCOUNTER_END", 90011, "Boss", 1, 5, Mock.Secret(1))
		Mock.world.encounter = nil
		eq(count(), 0)
		eq(skipped().SECRET, 3)
		eq(tracker().counts.errors, 0)
	end)

	it("ignores an end with a success that is neither 0 nor 1", function()
		content()
		enter()
		start(90011)
		Mock.Fire("ENCOUNTER_END", 90011, "Boss", 1, 5, 7)
		Mock.world.encounter = nil
		eq(count(), 0)
		eq(skipped().NO_DATA, 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the level of a boss (SPEC-03 §7.12.7)", function()
	before_boot(on(55))

	it("gives no event for a boss without a level, and keeps the first kill", function()
		content()
		enter()
		kill(555)
		eq(count(), 0)
		eq(skipped().NO_LEVEL, 1)
		eq(D():Run().bosses[555].ok, false)
		Mock.bossLevels[1] = 55
		Mock.StepClock(300)
		kill(555)
		eq(count("DEL_FIRST_KILL"), 1)
	end)

	it("takes the table first, then the boss units, then the dungeon finder", function()
		content()
		enter(DUNGEON, { lfgID = 31 })
		Mock.bossLevels[1] = 62
		Mock.lfg[31] = { min = 50, max = 58 }
		kill(90011)
		eq(events("DEL_BOSS")[1].c.l, 55, "the table")
		Mock.bossLevels[2] = 57
		kill(555)
		eq(events("DEL_BOSS")[2].c.l, 62, "the highest boss unit")
		Mock.bossLevels[1], Mock.bossLevels[2] = nil, nil
		kill(556)
		eq(events("DEL_BOSS")[3].c.l, 58, "the dungeon finder's highest level")
	end)

	it("reads the boss units that appear during the pull, also after they are gone", function()
		content()
		enter()
		start(555)
		Mock.bossLevels[1] = 56
		Mock.Fire("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
		Mock.bossLevels[1] = nil
		finish(true)
		eq(events("DEL_BOSS")[1].c.l, 56)
	end)

	it("an instance the table does not know gives the boss rules and no clear", function()
		content()
		enter(UNKNOWN)
		Mock.bossLevels[1] = 50
		kill(555)
		eq(count("DEL_BOSS"), 1)
		eq(count("DEL_FIRST_KILL"), 1)
		eq(count("DEL_CLEAR"), 0)
		eq(events("DEL_BOSS")[1].c.g, 5, "the client's size")
		eq(skipped().NO_DATA, 1)
	end)

	it("a boss the observed merge added to a known instance gives the boss rules and does not block the full clear",
		function()
		-- tools/gen_content.py (M2.13, Q33): a boss observed after its instance entered the table is in `encounters`
		-- only, in neither `bosses` nor `optional`, until the owner places it by hand.
		content()
		NS.Encounters.encounters[90017] = { i = DUNGEON, src = "obs" }
		enter()
		clearAll({ BOSSES[1], BOSSES[2], 90017, BOSSES[3], BOSSES[4], BOSSES[5] })
		eq(count("DEL_BOSS"), 6)
		eq(events("DEL_BOSS")[3].c.l, 55, "the level of its instance")
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(count("DEL_CLEAR"), 1)
	end)

	it("with the empty tables that ship, a kill without a client level is left for later", function()
		enter()
		kill(90011)
		eq(count(), 0)
		eq(skipped().NO_LEVEL, 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("DEL_WIPE_LEARN", function()
	before_boot(on(55))

	it("needs 5 wipes on the boss in the same run, and is given once per boss", function()
		content()
		enter()
		for _ = 1, 4 do wipe(90011) end
		kill(90011)
		eq(count("DEL_WIPE_LEARN"), 0, "4 wipes are not enough")
		for _ = 1, 5 do wipe(90012) end
		kill(90012)
		eq(count("DEL_WIPE_LEARN"), 1)
		eq(pp("DEL_WIPE_LEARN"), 55)
		eq(events("DEL_WIPE_LEARN")[1].k, "enc:90012")
		Mock.StepClock(D().RUN_TIMEOUT + 1)
		for _ = 1, 5 do wipe(90012) end
		kill(90012)
		eq(count("DEL_WIPE_LEARN"), 1)
	end)

	it("counts the wipes of the run only", function()
		content()
		enter()
		for _ = 1, 3 do wipe(90011) end
		Mock.StepClock(D().RUN_TIMEOUT + 1)
		for _ = 1, 3 do wipe(90011) end
		kill(90011)
		eq(count("DEL_WIPE_LEARN"), 0)
	end)

	it("counts a wipe the player was AFK at the end of, not one joined late or mostly AFK", function()
		content()
		enter()
		for _ = 1, 3 do wipe(90011) end
		start(90011)
		Mock.StepClock(90)
		Mock.SetAFK(true)
		finish(false, 10)
		Mock.SetAFK(false)
		eq(D():Run().wipes[90011], 4)
		Mock.Fire("ENCOUNTER_END", 90011, "Boss", 1, 5, 0)   -- no start seen
		start(90011)
		Mock.SetAFK(true)
		finish(false, 100)
		Mock.SetAFK(false)
		eq(D():Run().wipes[90011], 4)
		eq(skipped().PRESENCE, 2)
		wipe(90011)
		kill(90011)
		eq(count("DEL_WIPE_LEARN"), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("anti-boost (SPEC-02 §8.6.2)", function()
	before_boot(on(40))

	-- A pull during which a member 15 levels higher joins the group and leaves again.
	local function boostedKill(id)
		Mock.StepClock(40)
		start(id)
		Mock.StepClock(10)
		Mock.group.Set{ members = { { name = "Helper", level = 55 } } }
		Mock.StepClock(10)
		Mock.group.Leave()
		finish(true, 40)
	end

	it("voids a boss boosted at any moment of the encounter, and the clears of that run", function()
		content(40)
		enter()
		boostedKill(90011)
		clearAll({ 90012, 90013, 90014, LAST })
		local first = events("DEL_BOSS")[1]
		eq(first.why, "BOOST:G")
		eq(first.pp, 0)
		eq(events("DEL_FIRST_KILL")[1].why, "BOOST:G")
		for i = 2, 5 do isNil(events("DEL_BOSS")[i].why, "the other bosses count") end
		for _, rule in ipairs({ "DEL_CLEAR", "DEL_FULL_CLEAR", "DEL_FIRST_FULL_CLEAR" }) do
			eq(events(rule)[1].why, "BOOST:G", rule)
			eq(pp(rule), 0, rule)
		end
		eq(NS.Ledger:Points().DEL, 4 * 40 + 4 * 120)
		eq(D():Run().bosses[90011].why, "BOOST:G")
		isNil(D():Run().bosses[90012].why)

		Mock.StepClock(300)
		clearAll()   -- a clean run: the repeatable rules count again, the voided one-time ones stay used (Q13)
		eq(pp("DEL_CLEAR"), 80)
		eq(pp("DEL_FULL_CLEAR"), 120)
		eq(count("DEL_FIRST_FULL_CLEAR"), 1)
		eq(count("DEL_FIRST_KILL"), 5)
	end)

	it("a boosted boss voids the clear even when the player was not eligible for it", function()
		content(40)
		enter()
		Mock.group.Set{ members = { { name = "Helper", level = 55 } } }
		Mock.Fire("ENCOUNTER_END", 90011, "Boss", 1, 5, 1)   -- joined late, while boosted
		Mock.group.Leave()
		kill(LAST)
		isNil(events("DEL_BOSS")[1].why)
		eq(events("DEL_CLEAR")[1].why, "BOOST:G")
	end)

	it("voids the raid progress of a boosted run", function()
		T.boot(on(50))
		content()
		enter(RAID)
		Mock.group.Set{ raid = true, members = { { name = "Helper", level = 60 } } }
		kill(90021)
		Mock.group.Leave()
		kill(90022)
		eq(events("DEL_PROGRESS")[1].why, "BOOST:G")
		eq(NS.Ledger:Points().DEL, 60 * 3 + 600, "the second boss and its first kill")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("a /reload and the kills seen late", function()
	before_boot(on(55))

	local function enc() return AzerothPrestigeCharDB.trackers.delver.enc end

	-- A pull, then the player disconnects for `away` seconds while the group kills the boss.
	local function disconnect(away, change)
		Mock.Relog(away or 120, function()
			Mock.world.encounter = nil
			if change then change() end
		end)
		content()
	end

	it("keeps the open encounter through a /reload during the pull", function()
		content()
		enter()
		start(90011)
		Mock.StepClock(10)
		Mock.Reload()
		content()
		eq(enc().e, 90011)
		finish(true)
		eq(count("DEL_BOSS"), 1)
		isNil(enc())
	end)

	it("drops the open AFK time after a /reload in a pull when the player is back", function()
		content()
		enter()
		Mock.SetAFK(true)
		start(90011)
		Mock.StepClock(80)
		Mock.flags.afk = false
		Mock.Reload()
		content()
		isNil(enc().af)
		finish(true, 20)
		eq(count("DEL_BOSS"), 1)
	end)

	it("records a kill seen late from the lockout, once, at the time of the check", function()
		content()
		enter()
		start(90011)
		local from = now()
		disconnect()
		eq(count(), 0)
		lockout(DUNGEON, { 90011 })
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		eq(count("DEL_BOSS"), 1)
		eq(count("DEL_FIRST_KILL"), 1)
		eq(events("DEL_BOSS")[1].t, now())
		truthy(now() - from >= 120)
		isNil(enc())
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		Mock.Advance(10)
		Mock.Reload()
		content()
		Mock.Fire("PLAYER_ENTERING_WORLD", false, true)
		Mock.Advance(10)
		eq(count(), 2)
	end)

	it("looks again 5 seconds after entering the world", function()
		content()
		enter()
		start(90011)
		disconnect()
		lockout(DUNGEON, { 90011 })
		Mock.Advance(4)
		eq(count(), 0)
		Mock.Advance(2)
		eq(count("DEL_BOSS"), 1)
	end)

	it("completes the run with a kill seen late", function()
		content()
		enter()
		clearAll({ 90011, 90012, 90013, 90014 })
		start(LAST)
		disconnect()
		lockout(DUNGEON, { LAST })
		Mock.Advance(6)
		eq(count("DEL_CLEAR"), 1)
		eq(count("DEL_FULL_CLEAR"), 1)
	end)

	it("judges the boost over the whole span", function()
		T.boot(on(40))
		content(40)
		enter()
		start(90011)
		Mock.group.Set{ members = { { name = "Helper", level = 55 } } }
		Mock.StepClock(10)
		Mock.group.Leave()
		disconnect()
		lockout(DUNGEON, { 90011 })
		Mock.Advance(6)
		eq(events("DEL_BOSS")[1].why, "BOOST:G")
	end)

	it("waits while the boss is not done, then forgets it after an hour", function()
		content()
		enter()
		start(90011)
		disconnect()
		Mock.Advance(6)
		eq(count(), 0)
		eq(enc().e, 90011, "kept: the lockout does not say it is done")
		Mock.StepClock(D().LOST_KILL_MAX_AGE)
		lockout(DUNGEON, { 90011 })
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		eq(count(), 0)
		isNil(enc())
	end)

	it("waits while the encounter is still in progress", function()
		content()
		enter()
		start(90011)
		lockout(DUNGEON, { 90011 })
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		Mock.Advance(6)
		eq(count(), 0)
		eq(enc().e, 90011)
	end)

	it("waits outside the instance and forgets it in another one", function()
		content()
		enter()
		start(90011)
		disconnect(60, function() Mock.EnterInstance(nil) end)
		lockout(DUNGEON, { 90011 })
		Mock.Advance(6)
		eq(count(), 0)
		eq(enc().e, 90011)
		enter(RAID)
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		isNil(enc())
		enter()
		Mock.Fire("PLAYER_ENTERING_WORLD", false, false)
		eq(count(), 0)
	end)

	it("gives nothing to a player whose last saved state was AFK", function()
		content()
		enter()
		start(90011)
		Mock.StepClock(30)
		Mock.SetAFK(true)
		disconnect(60, function() Mock.flags.afk = false end)
		lockout(DUNGEON, { 90011 })
		Mock.Advance(6)
		eq(count(), 0)
		isNil(enc())
	end)
end)

---------------------------------------------------------------------------------------------------------------------
describe("the switch and the saved data", function()
	it("with the switch off registers nothing, writes nothing and records nothing", function()
		T.boot(function(M) M.features = { delver = false, backfill = false } end)
		falsy(NS.Features.delver)
		notNil(NS.Delver.tracker)
		deepEq(tracker().listening, {})
		content()
		enter()
		clearAll()
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.delver)
	end)

	it("stops when the switch goes off", function()
		T.boot(on())
		content()
		enter()
		NS.Features.delver = false
		kill(90011)
		eq(count(), 0)
	end)

	it("listens to the encounter events with the switch on", function()
		T.boot(on())
		for _, event in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_FLAGS_CHANGED", "PLAYER_ENTERING_WORLD",
			"INSTANCE_ENCOUNTER_ENGAGE_UNIT", "UPDATE_INSTANCE_INFO" }) do
			truthy(tracker().listening[event], event)
		end
	end)

	it("in read-only mode records nothing and changes no saved data", function()
		T.boot(on())
		content()
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		enter()
		clearAll()
		eq(count(), 0)
		isNil(AzerothPrestigeCharDB.trackers.delver)
		eq(tracker().counts.errors, 0)
		NS.Config.readOnly.char = nil
	end)

	it("drops a damaged saved run or encounter without an error", function()
		T.boot(function(M)
			M.features = { delver = true, backfill = false }
			M.player.level = 55
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 1,
				trackers = { delver = { run = { i = "x" }, enc = { e = 90011 } } } } }
		end)
		content()
		enter()
		isNil(D():Run())
		clearAll()
		eq(count("DEL_FULL_CLEAR"), 1)
		eq(tracker().counts.errors, 0)
	end)
end)
