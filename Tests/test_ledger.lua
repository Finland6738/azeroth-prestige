-- Domain/Ledger.lua (M1.8, SPEC-01 §9.7.13, SPEC-02 §8.4, SPEC-04 §10.1, §10.3, §10.5, §10.7, SPEC-05 §11.2): the
-- eventId and its bucket, append with duplicates dropped, the oneTime set, the day and week windows, compaction,
-- recompute, peaks that never go down, the promotions on the bus, ClearSim (Q22) and the digest. Acceptance cases A2
-- (no duplicate after /reload) and A12 (10 full clears at full points) of SPEC-10 §20. New in Azeroth Prestige.
--
-- The clock starts at 2026-01-01 00:00:00 UTC, a Thursday, on a minute boundary. Mock.StepClock jumps (no timers run),
-- Mock.Advance runs the timers; Mock.Reload() is a /reload (the SavedVariables go through the fake disk).
local KEY = "Testchar-TestRealm"
local FOE = "Foe-TestRealm"
local DAY = 86400

local function L() return NS.Ledger end
local function char() return AzerothPrestigeCharDB end

-- Records the bus events named, as { name, args... }, in the order they come.
local function bus(...)
	local seen = {}
	for _, name in ipairs({ ... }) do
		NS.Bus:On(name, function(...) seen[#seen + 1] = { name, ... } end)
	end
	return seen
end

-- A complete event for Append, with an id of its own (no hashing: thousands of events stay fast).
local seq = 0
local function fake(r, k, t, c, extra)
	seq = seq + 1
	local e = { id = string.format("f%015x", seq), t = t, r = r, k = k, c = c or {}, rv = 1, tl = 1 }
	for key, v in pairs(extra or {}) do e[key] = v end
	return e
end

local function boss(l) return { l = l or 60, pl = l or 60, gmx = l or 60 } end

local function sumPP(list)
	local n = 0
	for _, ev in ipairs(list) do n = n + ev.pp end
	return n
end

local function compactPP()
	local n = 0
	for _, agg in pairs(char().compact) do n = n + agg.pp end
	return n
end

local function warnings() return table.concat(NS.Log.Lines(nil, "warn"), "\n") end

describe("the eventId (SPEC-04 §10.5)", function()
	it("is the first 16 hex characters of SHA-256 of the key, the rule, the context and the minute", function()
		-- Checked with Python: sha256("Testchar-TestRealm\31DEL_BOSS\31enc:1234\31" .. 29453762)[:16]
		eq(L().EventId(KEY, "DEL_BOSS", "enc:1234", 1767225725, false), "b83436f82328e066")
		-- a one-time rule has "*" in place of the bucket
		eq(L().EventId(KEY, "PAT_FLIGHT", "node:23", 123, true), "e58c28e517857577")
		eq(L().EventId(KEY, "PAT_FLIGHT", "node:23", 1767225725, true), "e58c28e517857577")
	end)

	it("is the same within a minute and changes with the minute, the rule, the context and the character", function()
		local t0 = 1767225600
		local id = L().EventId(KEY, "DEL_BOSS", "enc:1", t0)
		eq(#id, 16)
		truthy(id:find("^%x+$"))
		eq(L().EventId(KEY, "DEL_BOSS", "enc:1", t0 + 59), id)
		ne(L().EventId(KEY, "DEL_BOSS", "enc:1", t0 + 60), id)
		ne(L().EventId(KEY, "DEL_BOSS_RAID", "enc:1", t0), id)
		ne(L().EventId(KEY, "DEL_BOSS", "enc:2", t0), id)
		ne(L().EventId(FOE, "DEL_BOSS", "enc:1", t0), id, "two characters never share an id")
		ne(L().EventId(KEY, "DEL_BOSS", nil, t0), id)
	end)

	it("is nil when a part is missing", function()
		isNil(L().EventId(nil, "DEL_BOSS", "k", 1))
		isNil(L().EventId(KEY, "", "k", 1))
		isNil(L().EventId(KEY, "DEL_BOSS", 12, 1))
		isNil(L().EventId(KEY, "DEL_BOSS", "k", nil))
		notNil(L().EventId(KEY, "PAT_FLIGHT", "k", nil, true), "a one-time rule needs no time")
	end)

	it("splits the contextKey into subject and occurrence", function()
		eq(L().Subject("hk:812#5"), "hk:812")
		eq(L().Subject("enc:1234"), "enc:1234")
		eq(L().Subject(nil), "")
		eq(L().Key("PAT_FLIGHT", "node:23"), "PAT_FLIGHT:node:23")
		eq(L().Key("VAN_HK", "hk#12"), "VAN_HK:hk")
	end)
end)

describe("days and weeks (Q23)", function()
	it("counts the days since 1970-01-01 of a calendar date", function()
		eq(L().DayIndex({ year = 1970, month = 1, day = 1 }), 0)
		eq(L().DayIndex({ year = 1999, month = 12, day = 31 }), 10956)
		eq(L().DayIndex({ year = 2000, month = 3, day = 1 }), 11017)
		eq(L().DayIndex({ year = 2024, month = 2, day = 29 }), 19782)
		eq(L().DayIndex({ year = 2026, month = 1, day = 1 }), 20454)
		eq(L().DayIndex({ year = 2026, month = 1, day = 1 }), math.floor(GetServerTime() / DAY))
		isNil(L().DayIndex({ year = 2026, month = 13, day = 1 }))
		isNil(L().DayIndex({ year = 2026, month = 1 }))
		isNil(L().DayIndex("2026-01-01"))
	end)

	it("starts every week on Monday", function()
		eq(L().WeekIndex(3), 0, "Sunday 1970-01-04")
		eq(L().WeekIndex(4), 1, "Monday 1970-01-05")
		local sunday, monday, nextSunday = 20457, 20458, 20464   -- 4, 5 and 11 January 2026
		ne(L().WeekIndex(sunday), L().WeekIndex(monday))
		eq(L().WeekIndex(monday), L().WeekIndex(nextSunday))
		eq(L().WeekIndex(20454), L().WeekIndex(sunday), "Thursday 1 January is in the week of Sunday 4")
		isNil(L().WeekIndex(nil))
	end)

	it("saves the realm's day in the events of a rule with a window", function()
		Mock.StepClock(1800)                 -- 00:30 UTC
		Mock.clock.realmOffset = -3600       -- the realm's calendar still says 31 December
		local ev = L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE })
		eq(ev.c.dy, 20453)
		local boss1 = L():Record("DEL_BOSS", "enc:1", { l = 60 })
		isNil(boss1.c.dy, "a rule without a window has no day")
	end)
end)

describe("Record and Append", function()
	it("records an event with its id, time, context and points, and announces it", function()
		local seen = bus("LEDGER_APPENDED", "POINTS_CHANGED", "PROMOTION")
		local given = { l = 60 }
		local ev = L():Record("DEL_BOSS", "enc:1234", given)
		eq(ev.id, L().EventId(KEY, "DEL_BOSS", "enc:1234", GetServerTime()))
		eq(ev.t, GetServerTime())
		eq(ev.r, "DEL_BOSS")
		eq(ev.k, "enc:1234")
		deepEq(ev.c, { l = 60, pl = 60, gmx = 60 }, "pl from the client, gmx = pl until Boost (M1.9)")
		isNil(given.pl, "the context given is not changed")
		eq(ev.rv, 1)
		eq(ev.tl, 1)
		eq(ev.pp, 60)
		isNil(ev.why)
		eq(char().ledger[1], ev)
		eq(char().points.DEL, 60)
		eq(char().rv, 1)
		deepEq(seen, { { "LEDGER_APPENDED", ev }, { "POINTS_CHANGED", "DEL", 0, 60 } })
	end)

	it("A2: a /reload right after a boss adds no duplicate", function()
		local t = GetServerTime()
		local seen
		local ev = L():Record("DEL_BOSS", "enc:1234", { l = 60 })
		Mock.StepClock(20)
		Mock.Reload()
		eq(#char().ledger, 1, "the event was saved")
		seen = bus("LEDGER_REJECTED", "LEDGER_APPENDED")
		local again, why = L():Record("DEL_BOSS", "enc:1234", { l = 60 })
		isNil(again)
		eq(why, "DUP")
		-- the tracker gives the time of the game event: still the same id ten minutes later
		Mock.StepClock(600)
		isNil(L():Record("DEL_BOSS", "enc:1234", { l = 60 }, { t = t }))
		eq(#char().ledger, 1)
		eq(char().ledger[1].id, ev.id)
		eq(char().points.DEL, 60)
		deepEq(seen, { { "LEDGER_REJECTED", "DUP", "DEL_BOSS" }, { "LEDGER_REJECTED", "DUP", "DEL_BOSS" } })
		Mock.Reload()
		eq(#char().ledger, 1)
		eq(char().points.DEL, 60)
	end)

	it("a one-time key is used once, even days later and after a /reload, also when voided (Q13)", function()
		eq(L():Record("PAT_FLIGHT", "node:23").pp, 60)
		truthy(L():IsConsumed("PAT_FLIGHT", "node:23"))
		eq(char().oneTime["PAT_FLIGHT:node:23"], GetServerTime())
		Mock.StepClock(3 * DAY)
		Mock.Reload()
		local ev, why = L():Record("PAT_FLIGHT", "node:23")
		isNil(ev)
		eq(why, "DUP", "a one-time id has no time in it: the same event again")
		ev, why = L():Record("PAT_FLIGHT", "node:23#2")
		isNil(ev)
		eq(why, "ONCE", "another occurrence of the same subject: the key is used")
		local voided = L():Record("PAT_FLIGHT", "node:24", nil, { why = "BOOST:G" })
		eq(voided.pp, 0)
		eq(voided.why, "BOOST:G")
		truthy(L():IsConsumed("PAT_FLIGHT", "node:24"), "the key is consumed anyway")
		eq(select(2, L():Record("PAT_FLIGHT", "node:24#b")), "ONCE")
		eq(char().points.PAT, 60)
		falsy(L():IsConsumed("PAT_FLIGHT", "node:99"))
	end)

	it("refuses what is broken, too old or written read-only, and says why on the bus", function()
		local now = GetServerTime()
		local seen = bus("LEDGER_REJECTED")
		eq(select(2, L():Append({ t = now, r = "DEL_BOSS" })), "BAD_EVENT")
		contains(warnings(), "BAD_EVENT")
		eq(select(2, L():Append(fake("DEL_BOSS", "enc:1", now - 31 * DAY, boss()), now)), "STALE")
		-- the backfill of a one-time rule may be older than the horizon; a rule without backfill may not
		truthy(L():Append(fake("PAT_FLIGHT", "node:9", now - 40 * DAY, {}, { src = "BF" }), now))
		eq(select(2, L():Append(fake("PAT_SECRET", "s:1", now - 40 * DAY, { v = 200 }, { src = "BF" }), now)), "STALE")
		eq(#char().ledger, 1)
		NS.Config.readOnly.char = "NEWER_SCHEMA"
		eq(select(2, L():Record("DEL_BOSS", "enc:2", { l = 60 })), "READONLY")
		eq(select(2, L():Append(fake("DEL_BOSS", "enc:3", now, boss()), now)), "READONLY")
		eq(select(2, L():Compact(now + 90 * DAY)), "READONLY")
		eq(#char().ledger, 1)
		eq(char().points.DEL, 0)
		local reasons = {}
		for _, e in ipairs(seen) do reasons[#reasons + 1] = e[2] end
		deepEq(reasons, { "BAD_EVENT", "STALE", "STALE", "READONLY", "READONLY" })
		eq(L().rejected.STALE, 2)
	end)

	it("computes the points itself: a pp or a why sent with the event is not trusted, an anti-boost void is", function()
		local now = GetServerTime()
		truthy(L():Append(fake("DEL_BOSS", "enc:2", now, boss(), { pp = 99999, why = "CAP" })))
		eq(char().ledger[1].pp, 60)
		isNil(char().ledger[1].why)
		truthy(L():Append(fake("DEL_BOSS", "enc:3", now + 1, boss(), { why = "BOOST:A1" })))
		eq(char().ledger[2].pp, 0)
		eq(char().ledger[2].why, "BOOST:A1")
		local ev = L():Record("DEL_BOSS", "enc:4", { l = 60 }, { why = "nonsense" })
		isNil(ev.why)
		eq(char().points.DEL, 120)
	end)

	it("anti-alt: a counterpart who is one of the account's characters gives 0 with ALT (§8.5)", function()
		local alt = L():Record("VAN_DUEL_WIN", "opp:" .. KEY, { o = KEY })
		eq(alt.pp, 0)
		eq(alt.why, "ALT")
		eq(L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE }).pp, 15)
		eq(char().points.VAN, 15)
	end)

	it("keeps an event of an unknown rule or ruleset with 0 points and its reason", function()
		local now = GetServerTime()
		truthy(L():Append(fake("DEL_NOPE", "x:1", now)))
		truthy(L():Append(fake("DEL_BOSS", "x:2", now, boss(), { rv = 99 })))
		eq(char().ledger[1].pp, 0)
		eq(char().ledger[2].pp, 0)
		local whys = { char().ledger[1].why, char().ledger[2].why }
		table.sort(whys)
		deepEq(whys, { "UNKNOWN_RULE", "UNKNOWN_RV" })
	end)

	it("a SIM event has trust level 0 and counts in the local points (Q22)", function()
		local ev = L():Record("DEL_BOSS", "sim:1", { l = 60 }, { src = "SIM", tl = 3 })
		eq(ev.tl, 0)
		eq(ev.src, "SIM")
		eq(char().points.DEL, 60)
	end)
end)

describe("the windows of the limited families (§8.2, §10.7)", function()
	local function duel() return L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE }) end

	it("duels with the same opponent: 100%, 75%, 50%, then LIMIT; the next day full again", function()
		local pps, whys = {}, {}
		for i = 1, 4 do
			local ev = duel()
			pps[i], whys[i] = ev.pp, tostring(ev.why)
			Mock.StepClock(120)
		end
		deepEq(pps, { 15, 11, 7, 0 })
		deepEq(whys, { "nil", "nil", "nil", "LIMIT" })
		Mock.StepClock(DAY)
		eq(duel().pp, 15)
		eq(char().points.VAN, 48)
	end)

	it("caps a rule per day: CAP once the 150 PP of MER_TRADE are used", function()
		for i = 1, 10 do
			eq(L():Record("MER_TRADE", "partner:P" .. i, { o = "P" .. i .. "-TestRealm" }).pp, 15)
			Mock.StepClock(60)
		end
		local capped = L():Record("MER_TRADE", "partner:P11", { o = "P11-TestRealm" })
		eq(capped.pp, 0)
		eq(capped.why, "CAP")
		Mock.StepClock(DAY)
		eq(L():Record("MER_TRADE", "partner:P12", { o = "P12-TestRealm" }).pp, 15)
		eq(char().points.MER, 165)
	end)

	it("counts at most 10 new opponents a day (maxCount of VAN_DUEL_NEWOPP)", function()
		for i = 1, 10 do
			eq(L():Record("VAN_DUEL_NEWOPP", "opp:O" .. i, { o = "O" .. i .. "-TestRealm" }).pp, 10)
			Mock.StepClock(1)
		end
		local eleventh = L():Record("VAN_DUEL_NEWOPP", "opp:O11", { o = "O11-TestRealm" })
		eq(eleventh.why, "LIMIT")
		truthy(L():IsConsumed("VAN_DUEL_NEWOPP", "opp:O11"), "a one-time key is consumed by a limited event too")
		eq(char().points.VAN, 100)
	end)

	it("in the same second the order is (t, id): exactly one of 11 new opponents is the eleventh", function()
		for i = 1, 11 do L():Record("VAN_DUEL_NEWOPP", "opp:O" .. i, { o = "O" .. i .. "-TestRealm" }) end
		local limited = 0
		for _, ev in ipairs(char().ledger) do if ev.why == "LIMIT" then limited = limited + 1 end end
		eq(limited, 1)
		eq(char().ledger[11].why, "LIMIT", "the last in (t, id) order")
		eq(char().points.VAN, 100)
	end)

	it("a week window starts on Monday (Q23)", function()
		local function buy() return L():Record("MER_AH_BUYER", "buyer:" .. FOE, { o = FOE }) end
		eq(buy().pp, 10)                      -- Thursday 1 January
		Mock.StepClock(3 * DAY)
		eq(buy().why, "LIMIT", "Sunday 4 January: the same week")
		Mock.StepClock(DAY)
		eq(buy().pp, 10, "Monday 5 January: a new week")
	end)

	it("A12: 10 full clears of the same dungeon in a row give full points every time", function()
		for _ = 1, 10 do
			local ev = L():Record("DEL_FULL_CLEAR", "inst:36", { l = 60 })
			eq(ev.pp, 180)
			isNil(ev.why)
			Mock.StepClock(1800)
		end
		eq(#char().ledger, 10)
		eq(char().points.DEL, 1800)
	end)

	it("the counters of the windows survive a /reload", function()
		duel()
		Mock.StepClock(120)
		duel()
		Mock.Reload()
		Mock.StepClock(120)
		eq(duel().pp, 7)
	end)

	it("an event added out of order runs the chain again, and never takes points away", function()
		local now = GetServerTime()
		local seen = bus("LEDGER_RECOMPUTED")
		L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE }, { t = now + 600 })
		L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE }, { t = now + 1200 })
		eq(char().points.VAN, 26)
		local early = L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE }, { t = now })
		eq(early.pp, 15)
		eq(char().ledger[1], early, "kept in (t, id) order")
		deepEq({ char().ledger[1].pp, char().ledger[2].pp, char().ledger[3].pp }, { 15, 11, 7 })
		eq(char().points.VAN, 33)
		eq(#seen, 1)
	end)
end)

describe("recompute", function()
	it("gives the same points from the ledger, and stays quiet when nothing changed", function()
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		L():Record("PAT_FLIGHT", "node:1")
		L():Record("VAN_DUEL_WIN", "opp:" .. FOE, { o = FOE })
		local points = L():Points()
		local seen = bus("LEDGER_RECOMPUTED", "POINTS_CHANGED", "PROMOTION")
		deepEq(L():Recompute(), points)
		deepEq(L():Points(), points)
		deepEq(seen, {})
	end)

	it("never lowers the points: an edited pp is scored again, the saved total stays", function()
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		char().ledger[1].pp = 5000            -- edited by hand
		char().points.DEL = 5000
		local points = L():Recompute()
		eq(char().ledger[1].pp, 60, "the event gets its own points back")
		eq(points.DEL, 5000)
		eq(char().points.DEL, 5000, "the saved value stays (SPEC-04 §10.6 point 6)")
		deepEq(L().lowered, { "DEL" })
		contains(warnings(), "DEL would go from 5000 to 60 PP, the saved value stays")
		contains(table.concat(L():DebugLines(), "\n"), "Recompute lower than saved (kept): DEL")
		-- and a total below what the ledger gives goes up
		char().points.DEL = 0
		local seen = bus("POINTS_CHANGED", "LEDGER_RECOMPUTED")
		eq(L():Recompute().DEL, 60)
		deepEq(seen[1], { "POINTS_CHANGED", "DEL", 0, 60 })
		eq(seen[2][1], "LEDGER_RECOMPUTED")
	end)

	it("sets aside a duplicate id and a second use of a one-time key, and sorts the ledger", function()
		local a = L():Record("DEL_BOSS", "enc:1", { l = 60 })
		Mock.StepClock(60)
		local b = L():Record("PAT_FLIGHT", "node:1")
		local ledger = char().ledger
		ledger[1], ledger[2] = ledger[2], ledger[1]   -- out of order
		ledger[3] = NS.Config.Copy(a)                 -- the same id twice
		local again = NS.Config.Copy(b)               -- the same one-time key with another id
		again.id, again.t = "0000000000000001", b.t + 5
		ledger[4] = again
		L():Recompute()
		eq(#ledger, 2)
		eq(ledger[1].id, a.id)
		eq(ledger[2].id, b.id)
		local bad = char().bad
		eq(bad[#bad - 1].why, "DUP")
		eq(bad[#bad].why, "ONCE")
		eq(bad[#bad].from, "ledger")
		deepEq(L():Points(), { VAN = 0, DEL = 60, PAT = 60, ADV = 0, DIP = 0, ART = 0, MER = 0, STE = 0 })
	end)

	it("in read-only mode only returns the points and writes nothing", function()
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		char().ledger[1].pp = 7
		NS.Config.readOnly.char = "MIGRATION_FAILED"
		eq(L():Recompute().DEL, 60)
		eq(char().ledger[1].pp, 7)
		eq(char().points.DEL, 60)
	end)
end)

describe("compaction (SPEC-04 §10.3)", function()
	it("moves the events older than 30 days into compact, and the totals stay identical", function()
		local now = GetServerTime()
		local start = now - 40 * DAY
		local old, pv = 0, 0
		for i = 0, 159 do                     -- one boss every 6 hours for 40 days
			local t = start + i * 6 * 3600
			local tl = i % 2 == 0 and 2 or 1
			truthy(L():Append(fake("DEL_BOSS", "enc:" .. (i % 4), t, boss(), { tl = tl }), t))
			if t < now - 30 * DAY then
				old = old + 1
				if tl >= 2 then pv = pv + 60 end
			end
		end
		local before = L():Points()
		eq(before.DEL, 160 * 60)
		local seen = bus("LEDGER_COMPACTED", "POINTS_CHANGED")
		local moved = L():Compact(now)
		eq(moved, old)
		deepEq(seen, { { "LEDGER_COMPACTED", old } })
		eq(#char().ledger, 160 - old)
		for _, ev in ipairs(char().ledger) do truthy(ev.t >= now - 30 * DAY) end
		local n, sumPv = 0, 0
		for key, agg in pairs(char().compact) do
			truthy(key:find("^DEL_BOSS:enc:%d$"), key)
			n = n + agg.n
			sumPv = sumPv + agg.pv
			truthy(agg.t1 <= agg.t2)
			truthy(agg.t2 < now - 30 * DAY)
		end
		eq(n, old)
		eq(sumPv, pv)
		eq(compactPP() + sumPP(char().ledger), before.DEL)
		deepEq(L():Points(), before, "compacting does not touch the points")
		deepEq(L():Recompute(), before, "and the recompute from compact + ledger gives the same totals")
		Mock.Reload()
		deepEq(L():Points(), before)
		deepEq(L():Recompute(), before)
		eq(L():Compact(now), 0, "nothing more to move")
	end)

	it("thousands of events: keeps at most 5 000, never those of the last 8 days, totals identical", function()
		local now = GetServerTime()
		local start = now - 25 * DAY
		local step = math.floor(25 * DAY / 6000)
		for i = 1, 6000 do
			local t = start + i * step
			local ev
			if i % 6 == 0 then
				local foe = "F" .. (i % 5) .. "-TestRealm"
				ev = fake("VAN_DUEL_WIN", "opp:" .. foe, t, { o = foe, pl = 60, gmx = 60 })
			else
				ev = fake("DEL_BOSS", "enc:" .. (i % 50), t, boss(10))
			end
			assert(L():Append(ev, now))
		end
		eq(#char().ledger, 6000)
		local before, peak = L():Points(), L():Peak()
		eq(before.DEL, 5000 * 10)
		truthy(before.VAN > 0)
		local moved = L():Compact(now)
		eq(moved, 1000)
		eq(#char().ledger, 5000)
		truthy(char().ledger[1].t < now - 8 * DAY)
		deepEq(L():Points(), before)
		deepEq(L():Recompute(), before, "the windows cut by the compaction keep their stored points")
		deepEq(L():Peak(), peak)
		eq(L():Size().events, 5000)
		eq(L():Size().compact, 55)
		Mock.Reload()
		eq(#char().ledger, 5000)
		deepEq(L():Points(), before)
		deepEq(L():Peak(), peak)
		eq(L():Compact(now), 0)
		truthy(select(2, L():Append(fake("DEL_BOSS", "enc:1", start + step, boss(10)), now)) == "STALE",
			"an event before the newest compacted one could be a compacted duplicate")
	end)

	it("never compacts the events of the last 8 days, even beyond the limit", function()
		NS.Ledger.MAX_EVENTS = 20
		local now = GetServerTime()
		for i = 1, 30 do assert(L():Append(fake("DEL_BOSS", "enc:" .. i, now - 7 * DAY + i * 3600, boss()), now)) end
		eq(L():Compact(now), 0)
		eq(#char().ledger, 30)
		eq(L():Compact(now + 2 * DAY), 10 + 0, "two days later the oldest ones may go, down to the limit")
		eq(#char().ledger, 20)
		eq(char().points.DEL, 1800)
	end)

	it("keeps the stored points of a window that lost events to the compaction", function()
		NS.Ledger.MAX_EVENTS = 3
		local now = GetServerTime()
		local day = now - 20 * DAY + 36000    -- 10:00, twenty days ago
		local dy = math.floor(day / DAY)
		for i = 0, 2 do
			assert(L():Append(fake("VAN_DUEL_WIN", "opp:" .. FOE, day + i * 120, { o = FOE, pl = 60, gmx = 60, dy = dy }),
				now))
		end
		assert(L():Append(fake("DEL_BOSS", "enc:1", now - DAY, boss()), now))
		assert(L():Append(fake("DEL_BOSS", "enc:2", now - 3600, boss()), now))
		eq(char().points.VAN, 15 + 11 + 7)
		eq(L():Compact(now), 2)
		eq(char().compact["VAN_DUEL_WIN:opp:" .. FOE].pp, 26)
		eq(char().ledger[1].pp, 7)
		eq(L():Recompute().VAN, 33)
		eq(char().ledger[1].pp, 7, "not scored again as the first duel of its day")
		deepEq(L().lowered, {})
	end)

	it("a compacted event cannot come back: STALE for its id, ONCE for its one-time key", function()
		local now = GetServerTime()
		local oldBoss = fake("DEL_BOSS", "enc:1", now - 29 * DAY, boss())
		local oldFlight = fake("PAT_FLIGHT", "node:5", now - 29 * DAY, {})
		assert(L():Append(oldBoss, now))
		assert(L():Append(oldFlight, now))
		Mock.StepClock(2 * DAY)
		eq(L():Compact(GetServerTime()), 2)
		Mock.Reload()
		eq(select(2, L():Append(oldBoss, GetServerTime())), "STALE")
		local backfilled = fake("PAT_FLIGHT", "node:5", GetServerTime(), {}, { src = "BF" })
		eq(select(2, L():Append(backfilled, GetServerTime())), "ONCE")
		eq(char().points.DEL, 60)
		eq(char().points.PAT, 60)
	end)

	it("never compacts SIM events: /azp sim clear must find them", function()
		L():Record("DEL_BOSS", "sim:1", { l = 60 }, { src = "SIM" })
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		Mock.StepClock(40 * DAY)
		eq(L():Compact(GetServerTime()), 1)
		eq(#char().ledger, 1)
		eq(char().ledger[1].src, "SIM")
	end)

	it("runs 10 s after the login when there is something to compact, else once a day of play", function()
		falsy(NS.Timers:Waiting("ledger"), "an empty ledger has no timer")
		local now = GetServerTime()
		assert(L():Append(fake("DEL_BOSS", "enc:1", now - 29 * DAY, boss()), now))
		assert(L():Append(fake("DEL_BOSS", "enc:2", now, boss()), now))
		truthy(NS.Timers:Waiting("ledger"), "the first event arms the daily run")
		Mock.StepClock(2 * DAY)
		Mock.Reload()
		eq(#char().ledger, 2)
		Mock.Advance(11)
		eq(#char().ledger, 1, "compacted 10 s after the login")
		eq(char().points.DEL, 120)
		truthy(NS.Timers:Waiting("ledger"), "and armed again for the next day")
	end)
end)

describe("promotions and peaks (§6.5)", function()
	it("emits PROMOTION for every new step of the category and of the Global, after POINTS_CHANGED", function()
		local seen = bus("LEDGER_APPENDED", "POINTS_CHANGED", "PROMOTION")
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		eq(#seen, 2)
		local second = L():Record("DEL_BOSS", "enc:2", { l = 60 })
		deepEq(seen[3], { "LEDGER_APPENDED", second })
		deepEq(seen[4], { "POINTS_CHANGED", "DEL", 60, 120 })
		deepEq(seen[5], { "PROMOTION", "DEL", 1, 2, GetServerTime() }, "100 PP: Wood III")
		eq(#seen, 5, "the Global needs 400 PP")
		local big = L():Record("DEL_PROGRESS", "raid:1", { g = 40 })
		eq(big.pp, 5000)
		local del, gp = NS.Ladder.StepOf(5120), NS.Ladder.StepOf(5120, true)
		deepEq(seen[8], { "PROMOTION", "DEL", 2, del, GetServerTime() }, "one event for a jump of several steps")
		deepEq(seen[9], { "PROMOTION", "GP", 1, gp, GetServerTime() })
		eq(#seen, 9)
		eq(char().peak.DEL, del)
		eq(char().peak.GP, gp)
	end)

	it("peaks never go down across recompute, compaction and /reload", function()
		L():Record("DEL_PROGRESS", "raid:1", { g = 40 })
		local peak = L():Peak()
		truthy(peak.DEL > 1)
		char().points.DEL = 0
		char().ledger[1].pp = 0
		L():Recompute()
		deepEq(L():Peak(), peak)
		Mock.StepClock(40 * DAY)
		eq(L():Compact(GetServerTime()), 1)
		deepEq(L():Peak(), peak)
		Mock.Reload()
		deepEq(L():Peak(), peak)
		eq(char().points.DEL, 5000)
	end)

	it("ClearSim: development builds only, the one case where points and peaks go down (Q22)", function()
		L():Record("DEL_PROGRESS", "sim:raid", { g = 40 }, { src = "SIM" })
		L():Record("PAT_FLIGHT", "sim:node", nil, { src = "SIM" })
		local real = L():Record("DEL_BOSS", "enc:1", { l = 60 })
		truthy(char().peak.DEL > 1)
		NS.Config.DEV = false
		eq(select(2, L():ClearSim()), "NOT_DEV")
		eq(#char().ledger, 3)
		NS.Config.DEV = true
		local seen = bus("LEDGER_RECOMPUTED")
		eq(L():ClearSim(), 2)
		eq(#char().ledger, 1)
		eq(char().ledger[1], real)
		eq(char().points.DEL, 60)
		eq(char().points.PAT, 0)
		eq(char().peak.DEL, 1)
		eq(char().peak.GP, 1)
		falsy(L():IsConsumed("PAT_FLIGHT", "sim:node"), "the keys of the SIM events are free again")
		eq(#seen, 1)
	end)
end)

describe("a migration (Tests/fixtures/char_schema_0.lua)", function()
	before_boot(function(M)
		M.SetSavedVariables{ AzerothPrestigeDB = T.fixture("account_schema_0"),
			AzerothPrestigeCharDB = T.fixture("char_schema_0") }
	end)

	it("points and peaks never go down across the migration and the recompute that follows", function()
		local char0 = T.fixture("char_schema_0")
		for cat, v in pairs(char0.points) do truthy(char().points[cat] >= v, cat) end
		for cat, v in pairs(char0.peak) do truthy(char().peak[cat] >= v, cat) end
		eq(char().points.DEL, 65 + 55, "compact + the boss of the ledger")
		eq(char().points.ADV, 40, "kept although no event explains it")
		Mock.Reload()
		for cat, v in pairs(char0.points) do truthy(char().points[cat] >= v, cat) end
		for cat, v in pairs(char0.peak) do truthy(char().peak[cat] >= v, cat) end
		eq(select(2, L():Record("PAT_FLIGHT", "node:23")), "ONCE")
	end)
end)

describe("the digest (SPEC-04 §10.8, #128)", function()
	-- The definition, written again in the simplest way: every line of every block, from the saved data.
	local function fromScratch()
		local order, blocks, n, lines = {}, {}, 0, {}
		for _, ev in ipairs(char().ledger) do
			if ev.src ~= "SIM" then
				local day = math.floor(ev.t / DAY)
				if not blocks[day] then
					blocks[day] = {}
					order[#order + 1] = day
				end
				table.insert(blocks[day], ev.id .. ":" .. ev.pp)
				n = n + 1
			end
		end
		local function line(name, list)
			lines[#lines + 1] = ("%s:%d:%08x"):format(name, #list, NS.Hash.Fast(table.concat(list, "\n")))
		end
		for _, day in ipairs(order) do line(tostring(day), blocks[day]) end
		local keys, list = {}, {}
		for key in pairs(char().compact) do keys[#keys + 1] = key end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local agg = char().compact[key]
			list[#list + 1] = key .. ":" .. agg.n .. ":" .. agg.pp
		end
		if list[1] then line("c", list) end
		return { n = n + #keys, h = NS.Hash.Short(table.concat(lines, "\n"), 16) }
	end

	-- What is hashed by `fn`, as the texts given to Hash.Fast.
	local function hashed(fn)
		local real, texts = NS.Hash.Fast, {}
		NS.Hash.Fast = function(text, from)
			texts[#texts + 1] = text
			return real(text, from)
		end
		local ok, err = pcall(fn)
		NS.Hash.Fast = real
		if not ok then error(err, 0) end
		return texts
	end

	local function fill(days, each)
		local now = GetServerTime()
		for day = days - 1, 0, -1 do
			for i = 1, each do
				assert(L():Append(fake("DEL_BOSS", "enc:" .. i, now - day * DAY + i, boss()), now))
			end
		end
	end

	it("is one line for each day, of the day, its events and their hash; SIM events stay out", function()
		local now = GetServerTime()
		local a, b = fake("DEL_BOSS", "enc:1", now, boss()), fake("DEL_BOSS", "enc:2", now + 1, boss())
		local c = fake("DEL_BOSS", "enc:3", now + DAY, boss())
		for _, ev in ipairs({ a, b, c }) do assert(L():Append(ev, now)) end
		local d = L():Digest()
		eq(d.n, 3)
		local function block(text) return ("%08x"):format(NS.Hash.Fast(text)) end
		eq(d.h, NS.Hash.Short("20454:2:" .. block(a.id .. ":60\n" .. b.id .. ":60") .. "\n20455:1:" .. block(c.id .. ":60"), 16))
		L():Record("DEL_BOSS", "sim:1", { l = 60 }, { src = "SIM" })
		L():Record("DEL_BOSS", "sim:2", { l = 60 }, { src = "SIM", t = now + 3 * DAY })
		deepEq(L():Digest(), d, "a SIM event never enters the digest, nor a day that has only those")
		Mock.Reload()
		deepEq(L():Digest(), d)
		Mock.StepClock(40 * DAY)
		eq(L():Compact(GetServerTime()), 3)
		c = L():Digest()
		eq(c.n, 3, "three aggregates, no event (the SIM ones are left out)")
		eq(c.h, NS.Hash.Short("c:3:" .. block("DEL_BOSS:enc:1:1:60\nDEL_BOSS:enc:2:1:60\nDEL_BOSS:enc:3:1:60"), 16))
		L():Record("DEL_BOSS", "enc:4", { l = 60 })
		ne(L():Digest().h, c.h)
		eq(L():Digest().n, 4)
	end)

	it("an empty ledger has one too", function()
		deepEq(L():Digest(), { n = 0, h = NS.Hash.Short("", 16) })
	end)

	it("one new event hashes only its day again", function()
		fill(10, 30)
		eq(#hashed(function() L():Digest() end), 10, "ten days; compact is empty")
		deepEq(hashed(function() L():Digest() end), {}, "nothing changed")
		local ev = L():Record("DEL_BOSS", "enc:99", { l = 60 })
		local texts = hashed(function() L():Digest() end)
		eq(#texts, 1)
		contains(texts[1], ev.id .. ":60")
		eq(select(2, texts[1]:gsub("\n", "")), 30, "the 31 events of today")
		deepEq(L():Digest(), fromScratch())
		-- and one that comes late, in the middle of the ledger
		assert(L():Append(fake("DEL_BOSS", "enc:98", GetServerTime() - 5 * DAY, boss()), GetServerTime()))
		eq(#hashed(function() L():Digest() end), 1)
		deepEq(L():Digest(), fromScratch())
	end)

	it("equals the one from scratch after a compaction, which hashes compact again and the days it took", function()
		fill(20, 20)
		L():Digest()
		Mock.StepClock(15 * DAY + 10)
		eq(L():Compact(GetServerTime()), 4 * 20 + 9, "four whole days and a part of the next one: older than 30 days")
		eq(#hashed(function() L():Digest() end), 2, "the day that was cut in two, and compact")
		deepEq(L():Digest(), fromScratch())
		local d = L():Digest()
		Mock.Reload()
		deepEq(L():Digest(), d)
	end)

	it("equals the one from scratch after a recompute that changes points, or takes an event away", function()
		fill(6, 20)
		L():Digest()
		char().ledger[50].pp = 7          -- edited by hand: the recompute writes the true one again
		char().ledger[51].id = char().ledger[1].id
		L():Recompute()
		eq(#char().ledger, 119)
		eq(#hashed(function() L():Digest() end), 1, "both on the same day")
		deepEq(L():Digest(), fromScratch())
		eq(L():Digest().n, 119)
	end)

	it("in pieces gives the same, and starts again when the ledger changes meanwhile", function()
		fill(3, 250)
		for i = 1, 450 do char().compact[("PAT_AREA:area:%d"):format(i * 7919 % 1000)] = { n = 1, pp = i, pv = 0, t1 = 1, t2 = 2 } end
		Mock.Reload()
		local longest, pauses = 0, 0
		for _, text in ipairs(hashed(function() L():Digest(function() pauses = pauses + 1 end) end)) do
			longest = math.max(longest, select(2, text:gsub("[^\n]+", "")))
		end
		eq(longest, L().PIECE)
		truthy(pauses > 12, "it gives way while it sorts and while it hashes")
		deepEq(L():Digest(), fromScratch())
		Mock.Reload()
		local calls = 0
		local d = L():Digest(function()
			calls = calls + 1
			if calls == 4 then L():Record("DEL_BOSS", "enc:late", { l = 60 }) end
		end)
		eq(d.n, 751 + 450)
		deepEq(d, fromScratch())
	end)
end)

describe("the summary for the network (SPEC-04 §10.8)", function()
	local function summary() return L():Summary() end

	it("has the events that gave points, those of compact too, and the weeks without the imported ones", function()
		local now = GetServerTime()
		assert(L():Append(fake("DEL_BOSS", "enc:1", now, boss()), now))
		assert(L():Append(fake("DEL_BOSS", "enc:2", now + 1, boss(20), { c = { l = 20, pl = 60, gmx = 60 } }), now))
		assert(L():Append(fake("PAT_FLIGHT", "node:1", now + 2, { pl = 12, gmx = 12 }, { src = "BF" }), now))
		local s = summary()
		eq(s.rules.DEL_BOSS.pp, char().points.DEL)
		eq(s.covered.DEL, char().points.DEL)
		eq(s.covered.PAT, char().points.PAT)
		deepEq(s.weeks, { [L().WeekIndex(20454)] = char().points.DEL })
		eq(s.recent[1].r, "PAT_FLIGHT")
		deepEq({ s.recent[1].dy, s.recent[1].pl, s.recent[1].gmx, s.recent[1].tl }, { 20454, 12, 12, 2 }, "a flight path counts as confirmed (Q41)")
		deepEq({ s.verified.PAT, s.verified.DEL, s.rules.PAT_FLIGHT.pv, s.rules.DEL_BOSS.pv }, { 60, 0, 60, 0 })
		deepEq(s.confirmed, {})
		eq(summary(), s, "kept until the ledger changes")
		Mock.StepClock(40 * DAY)
		truthy(L():Compact(GetServerTime()) > 0)
		local later = summary()
		ne(later, s)
		deepEq(later.covered, s.covered)
		deepEq(later.verified, s.verified)
		deepEq(later.rules, s.rules)
		deepEq(later.recent, {})
		deepEq(later.weeks, {})
	end)

	it("tells the newest events, and no more than RECENT", function()
		local now = GetServerTime()
		for i = 1, 60 do assert(L():Append(fake("DEL_BOSS", "enc:" .. i, now + i, boss()), now)) end
		local s = summary()
		eq(#s.recent, L().RECENT)
		eq(s.rules.DEL_BOSS.n, 60)
	end)

	it("takes the SIM events away from points and peaks (Q22)", function()
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		char().peak.DEL, char().peak.GP = 5, 7      -- of the old ladder: above the points
		char().dev = { exportID = "abc" }           -- of /azp export content (M2.13): it stays
		falsy(summary().simulated)
		deepEq(summary().peak, char().peak)
		L():Record("DEL_PROGRESS", "sim:raid", { g = 40 }, { src = "SIM" })
		truthy(char().peak.DEL > 5)
		for _ = 1, 2 do
			local s = summary()
			truthy(s.simulated)
			eq(s.points.DEL, 60)
			eq(s.gp, NS.Scoring.GlobalPrestige({ DEL = 60 }))
			eq(s.peak.DEL, 5)
			eq(s.peak.GP, 7)
			eq(s.covered.DEL, 60)
			isNil(s.rules.DEL_PROGRESS)
			eq(#s.recent, 1)
			Mock.Reload()
		end
		L():ClearSim()
		eq(char().peak.DEL, 5, "ClearSim gives back the true peaks")
		eq(char().peak.GP, 7)
		deepEq(char().dev, { exportID = "abc" })
		falsy(summary().simulated)
		L():Record("PAT_FLIGHT", "sim:node", nil, { src = "SIM" })
		eq(char().dev.peak.DEL, 5, "and the next time they are kept again")
	end)

	it("a true promotion counts while SIM events are there", function()
		L():Record("DEL_PROGRESS", "sim:raid", { g = 40 }, { src = "SIM" })
		for i = 1, 4 do L():Record("DEL_BOSS", "enc:" .. i, { l = 60 }) end
		eq(summary().peak.DEL, NS.Ladder.StepOf(240))
		L():ClearSim()
		eq(char().peak.DEL, NS.Ladder.StepOf(240))
	end)

	it("SIM events of an older build, which kept no peaks: the steps of the true points", function()
		L():Record("DEL_PROGRESS", "sim:raid", { g = 40 }, { src = "SIM" })
		char().dev = nil
		L():Record("DEL_BOSS", "sim:x", { l = 60 }, { src = "SIM" })
		isNil(char().dev, "the peaks are those of the SIM events already")
		eq(summary().peak.DEL, 1)
		char().dev = { peak = { DEL = "x", GP = 0 / 0 } }   -- edited by hand
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		eq(summary().peak.DEL, 1)
	end)
end)

describe("reading the ledger", function()
	it("iterates from the newest, with filters, and gives its sizes and debug lines", function()
		L():Record("DEL_BOSS", "enc:1", { l = 60 })
		Mock.StepClock(60)
		L():Record("PAT_FLIGHT", "node:1")
		Mock.StepClock(60)
		L():Record("VAN_DUEL_WIN", "opp:" .. KEY, { o = KEY })
		Mock.StepClock(60)
		L():Record("DEL_BOSS", "enc:1", { l = 60 }, { t = GetServerTime() - 180 })   -- a duplicate
		local all = {}
		for ev in L():Iterate() do all[#all + 1] = ev.r end
		deepEq(all, { "VAN_DUEL_WIN", "PAT_FLIGHT", "DEL_BOSS" })
		local dels = 0
		for _ in L():Iterate({ cat = "DEL" }) do dels = dels + 1 end
		eq(dels, 1)
		local alts = {}
		for ev in L():Iterate({ why = "ALT" }) do alts[#alts + 1] = ev.r end
		deepEq(alts, { "VAN_DUEL_WIN" })
		local counted = 0
		for _ in L():Iterate({ why = false }) do counted = counted + 1 end
		eq(counted, 2)
		for _ in L():Iterate({ ruleId = "PAT_FLIGHT" }) do counted = counted + 1 end
		eq(counted, 3)
		deepEq(L():Size(), { events = 3, compact = 0, oneTime = 1, bad = 0 })
		local gp, n = L():GP()
		eq(gp, 120)
		eq(n, 0)
		local text = table.concat(L():DebugLines(), "\n")
		contains(text, "Events: 3 (0 SIM), 0 aggregate(s), 1 one-time key(s), 0 set aside")
		contains(text, "Refused this session: DUP 1")
		local found = false
		for _, section in ipairs(NS.addon.debugSections) do found = found or section.title == "Ledger" end
		truthy(found, "a section of /azp debug")
	end)
end)
