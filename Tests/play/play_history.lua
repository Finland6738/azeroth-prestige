-- A long history: three months of play, with the compaction of what is older than a month, records of every rule, the totals
-- of the weeks, and events that are refused.
local NOW = 1767225600   -- where the clock of the mock starts

play.scene("three months", function(M)
	M.player.level = 60
	M.features = { backfill = false }
end, function()
	Mock.Advance(5)
	local ids = play.rules(NS)
	for day = 1, 90 do
		if day % 10 == 1 then play.step("day " .. day) end
		for n = 1, 3 do
			play.quest(20000 + day * 10 + n, { l = 40 + (day + n) % 20, elite = n == 3 })
		end
		if day % 3 == 0 then
			play.enter(play.DUNGEON)
			play.pull(90011, true)
			play.pull(90015, true)
			play.leave()
		end
		play.record(NS, ids[day % #ids + 1], "sim:" .. day, "sample")
		Mock.StepClock(86400 - 200)
		Mock.Advance(15)
		if day % 30 == 0 then
			play.state()
			play.reload()
			Mock.Advance(15)
		end
	end
	play.step("events that are refused")
	local t = GetServerTime()
	play.record(NS, "PAT_AREA", "area:1", {}, { t = t - 40 * 86400 })
	play.record(NS, "PAT_AREA", "area:2", {}, { t = t + 86400 })
	play.record(NS, "PAT_AREA", "area:3", {}, { t = NOW - 86400 })
	play.record(NS, "NO_RULE", "area:3", {})
	play.record(NS, "PAT_AREA", "no key", {})
	play.record(NS, "PAT_AREA", "area:4", {})
	play.record(NS, "PAT_AREA", "area:4", {})
	play.commands({ "/azp stats", "/azp debug" })
	play.finish()
end)
