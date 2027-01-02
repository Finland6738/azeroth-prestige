-- The limits of the ledger: families that reach their cap, repeats of one subject, windows of a day and of a week, events that
-- arrive late and out of order in a full window, a realm whose day is not that of UTC, a window cut by the compaction, a ledger
-- too long, and events at the very edge of each limit.
local DAY = 86400
local NOW = 1767225600   -- where the clock of the mock starts: a Thursday, 00:00 UTC

local function setup(M)
	M.player.level = 60
	M.features = { backfill = false }
end

local function families()
	local out = {}
	for _, id in ipairs(play.rules(NS)) do
		if play.rule(NS, id).family then out[#out + 1] = id end
	end
	return out
end

-- Every limited rule past its limits: one subject again and again, then as many as the cap needs. short: a few of each.
local function fill(tag, short)
	for _, id in ipairs(families()) do
		local rule = play.rule(NS, id)
		for n = 1, short and 2 or 6 do play.record(NS, id, ("same:%s#%s%d"):format(id, tag, n), "sample") end
		local most = rule.cap and math.ceil(rule.cap / rule.points(rule.sample)) or rule.maxCount or 1
		for n = 1, short and 1 or most + 1 do play.record(NS, id, ("one:%d#%s"):format(n, tag), "sample") end
	end
end

play.scene("full windows, and events that come late", setup, function()
	Mock.StepClock(12 * 3600)
	Mock.Advance(20)
	play.step("Thursday at noon")
	fill("a")
	play.step("what was voided does not count as a repeat")
	for n = 1, 2 do
		play.record(NS, "MER_CONTRACT", "void:1#" .. n, {}, { why = "BOOST:A4" })
		play.record(NS, "VAN_DUEL_WIN", "void:1#" .. n, { o = "Testchar-TestRealm" })
	end
	for n = 3, 7 do play.record(NS, "VAN_DUEL_WIN", "void:1#" .. n, {}) end
	play.state()
	play.step("earlier the same day, the last ones first")
	for hour = 9, 6, -3 do
		for _, id in ipairs(families()) do
			play.record(NS, id, ("same:%s#late%d"):format(id, hour), "sample", { t = NOW + hour * 3600 })
			play.record(NS, id, ("new:%d"):format(hour), "sample", { t = NOW + hour * 3600 })
		end
		-- worth little, and it takes the place of one worth much
		play.record(NS, "MER_AH_SALE", "same:MER_AH_SALE#cheap" .. hour, { gd = 0 }, { t = NOW + hour * 3600 - 60 })
	end
	play.state()
	play.step("the last second of the day, and the first of the next")
	Mock.StepClock(NOW + DAY - 1 - GetServerTime())
	play.record(NS, "MER_TRADE", "one:99", {})
	Mock.StepClock(1)
	fill("b", true)
	play.step("Sunday, then Monday")
	Mock.StepClock(3 * DAY - 1)
	for _, id in ipairs(families()) do play.record(NS, id, "one:1#sunday", "sample") end
	Mock.StepClock(1)
	for _, id in ipairs(families()) do play.record(NS, id, "one:1#monday", "sample") end
	play.step("late, for the week that is over")
	for _, id in ipairs({ "MER_AH_BUYER", "DIP_MENTOR", "DIP_COMMEND", "STE_COMMEND" }) do
		play.record(NS, id, "new:week", "sample", { t = NOW + 2 * DAY })
		play.record(NS, id, "one:1#again", "sample", { t = NOW + 2 * DAY })
	end
	play.reload()
	Mock.Advance(20)
	play.record(NS, "MER_TRADE", "one:1#after", {})
	play.state()
	play.commands({ "/azp stats", "/azp stats merchant", "/azp debug" })
	play.finish()
end)

for _, realm in ipairs({ { "five hours behind", -5 * 3600 }, { "nine hours and a half ahead", 9.5 * 3600 } }) do
	play.scene("a realm " .. realm[1], function(M)
		setup(M)
		M.clock.realmOffset = realm[2]
	end, function()
		Mock.Advance(20)
		for _, hour in ipairs({ 1, 6, 15, 20 }) do
			play.step(("%d:00 UTC"):format(hour))
			Mock.StepClock(3 * DAY + NOW + hour * 3600 - GetServerTime() % DAY - math.floor(NOW / DAY) * DAY)
			for _, before in ipairs({ 0, 1, 2, 5, 7, 12, 24, 30 }) do
				play.record(NS, "MER_TRADE", ("one:%d#%d"):format(before, hour), {}, { t = GetServerTime() - before * 3600 })
				play.record(NS, "MER_AH_BUYER", ("one:%d#%d"):format(before, hour), {}, { t = GetServerTime() - before * 3600 })
			end
		end
		play.finish()
	end)
end

-- Saved by hand: what a compaction left. The points of the events up to eight days after it stay as they are.
local function event(n, t, rule, key, pp, more)
	local ev = { id = ("%016x"):format(n), t = t, r = rule, k = key, c = { pl = 60, gmx = 60, dy = math.floor(t / DAY) }, pp = pp,
		rv = 1, tl = 1 }
	for k, v in pairs(more or {}) do ev[k] = v end
	return ev
end

local CUT = NOW - 20 * DAY
play.scene("a window cut by the compaction", function(M)
	setup(M)
	local ledger = {}
	for n, days in ipairs({ 1, 3, 6.5, 7.5, 7.99, 8, 8.01, 8.5, 9 }) do
		ledger[#ledger + 1] = event(n, CUT + math.floor(days * DAY), "MER_TRADE", "one:" .. n, 7)   -- a new count gives 15
	end
	ledger[9].c.dy = nil
	ledger[2].tl, ledger[3].tl = 2, 3   -- seen by others
	ledger[8], ledger[9] = ledger[9], ledger[8]   -- a file changed by hand: not in the order of the time
	M.SetSavedVariables({ AzerothPrestigeCharDB = { schema = 2, charKey = "Testchar-TestRealm", guid = "Player-1-0000A001",
		createdAt = NOW - 90 * DAY, rv = 1, points = { MER = 1063 }, ledger = ledger,
		compact = { ["MER_TRADE:one:0"] = { n = 80, pp = 1000, pv = 0, t1 = CUT - 30 * DAY, t2 = CUT } } } })
end, function()
	play.state()
	play.saved()
	play.step("late, in windows that have lost events and in one that has not")
	for _, days in ipairs({ -1, 0, 1, 3, 7.5, 8.5 }) do
		for n = 1, 3 do
			play.record(NS, "MER_TRADE", "two:" .. n, {}, { t = CUT + math.floor(days * DAY) + 60 * (n - 1) })
			play.record(NS, "MER_AH_BUYER", "one:" .. n, {}, { t = CUT + math.floor(days * DAY) + 60 * n })
		end
	end
	play.step("the compaction, with a window open")
	fill("a", true)
	Mock.StepClock(12 * DAY)
	Mock.Advance(20)
	local at = GetServerTime()
	fill("b", true)
	Mock.Advance(86400, 3600)
	play.record(NS, "MER_TRADE", "two:late", {}, { t = GetServerTime() - 13 * DAY })
	play.step("an event of exactly thirty days")
	play.compact(NS, at + 30 * DAY)
	play.state()
	play.finish()
end)

play.scene("a ledger too long", function(M)
	setup(M)
	local ledger, oneTime = {}, {}
	for n = 1, 5012 do
		-- the first ones are older than the last eight days, the others are not
		local t = n <= 6 and NOW - 9 * DAY + n * 3600 or n <= 10 and NOW - 8 * DAY + (n - 8) * 1800 or NOW - 7 * DAY + n * 60
		ledger[n] = event(n, t, "VAN_HK", "hk:" .. n % 40, 3, { c = { n = 1, pl = 60, gmx = 60 } })
		if n > 4905 then ledger[n].tl, ledger[n].w = 3, { "Sima-Ashgrove-Forever" } end   -- more than a profile may choose from
	end
	M.SetSavedVariables({ AzerothPrestigeCharDB = { schema = 2, charKey = "Testchar-TestRealm", guid = "Player-1-0000A001",
		createdAt = NOW - 90 * DAY, rv = 1, points = { VAN = 5012 * 3 }, ledger = ledger, oneTime = oneTime } })
end, function()
	Mock.Advance(20)
	play.state()
	play.step("too many, and one of exactly eight days")
	play.compact(NS, NOW + DAY + 12 * 60)
	play.step("eight days later, the next compaction")
	Mock.StepClock(2 * DAY)
	Mock.Advance(20)
	play.state()
end)

play.scene("the edges", setup, function()
	Mock.Advance(20)
	local now = GetServerTime()
	play.step("one key twice: in one minute, and in two")
	Mock.StepClock(60 - now % 60)
	for _, seconds in ipairs({ 0, 59, 1, 30 }) do
		Mock.StepClock(seconds)
		play.record(NS, "VAN_BG_WIN", "bg:1", {})
	end
	play.step("as old as an event can be")
	now = GetServerTime()
	for i, old in ipairs({ 30 * DAY - 1, 30 * DAY, 30 * DAY + 1 }) do play.record(NS, "PAT_AREA", "area:" .. i, {}, { t = now - old }) end
	play.step("content of a lower level")
	for _, l in ipairs({ 61, 60, 52, 51, 50, 49, 30, 1 }) do
		play.record(NS, "ADV_QUEST", "q:" .. l, { l = l })
		play.record(NS, "DEL_BOSS", "enc:" .. l, { l = l, g = 5 })
	end
	play.record(NS, "ADV_QUEST", "q:none", {})
	play.step("the size of the group and the other numbers of a rule")
	for _, size in ipairs({ 5, 10, 19, 20, 39, 40 }) do
		play.record(NS, "DEL_BOSS_RAID", "raid:" .. size, { l = 60, g = size, r = 1 })
		play.record(NS, "DEL_PROGRESS", "raid:" .. size, { g = size })
		play.record(NS, "STE_EVENT_HOST", "event:" .. size, { n = size })
	end
	for _, n in ipairs({ 4, 24, 25, 26 }) do play.record(NS, "STE_EVENT_HOST", "event:" .. n, { n = n }) end
	for s = 4, 8 do play.record(NS, "ADV_REP_STANDING", "rep:1:" .. s, { s = s }) end
	for _, v in ipairs({ 0, 99, 101, 499, 501, 1999, 2001 }) do
		play.record(NS, "PAT_SECRET", "secret:" .. v, { v = v })
		play.record(NS, "ADV_STORY", "st:" .. v, { v = v })
	end
	play.step("bad numbers, an unknown rule, a rule that is off")
	for i, v in ipairs({ -1, 0 / 0, math.huge, "x" }) do play.record(NS, "VAN_HK", "bad:" .. i, { n = v }) end
	play.record(NS, "VAN_MIL_OBJ", "mil:1", {})
	play.record(NS, "VAN_NOTHING", "x:1", {})
	play.step("a turn-in that repeats, and its time")
	for _, t in ipairs({ now - 100, now - 100, now - 40, now - 31 * DAY }) do
		play.record(NS, "ADV_QUEST", ("qr:812@%d"):format(t), { l = 60 }, { t = math.max(t, now - 20 * DAY) })
	end
	play.step("one of our own characters")
	play.record(NS, "MER_TRADE", "partner:me", { o = "Testchar-TestRealm" })
	play.step("Silver, to the point")
	local silver = NS.Ladder.Threshold(NS.Ladder.SILVER_IV_STEP)
	play.record(NS, "DIP_HELP_LOW", "help:1", { n = (silver - 1 - NS.Ledger:Points().DIP) / 30 })
	play.state()
	play.record(NS, "VAN_HK", "hk:few", { n = 1 / 3 })
	play.record(NS, "ART_SKILL", "skill:1", {})
	for n = 1, 3 do play.record(NS, "DIP_HELP_LOW", "help:few" .. n, { n = 1 / 30 }) end
	play.state()
	play.step("the eighth category reaches Silver")
	for _, rule in ipairs({ "VAN_BG_FIRST", "DIP_RP_EVENT", "MER_STREAK", "STE_RECRUIT", "ART_SKILL_MAX", "PAT_ZONE_FULL" }) do
		for n = 1, 9 do play.record(NS, rule, "many:" .. n, {}, { t = now - n * 60 }) end
		play.state()
	end
	play.step("simulated events, and without them")
	play.commands({ "/azp sim VAN_BG_WIN 9", "/azp sim DEL_PROGRESS 2", "/azp stats" })
	play.state()
	Mock.StepClock(31 * DAY)
	Mock.Advance(86400, 3600)
	play.state()
	play.commands({ "/azp sim clear", "/azp debug" })
	play.finish()
end)
