-- Two histories of one character made into one, Domain/Backup/Join.lua (plan E, SPEC-04 §10.9.6, §10.9.7): I1 to I8 and I16 of
-- §10.9.11, on the data that the real ledger writes. Who may import, the boxes and the saved fields are in
-- Tests/test_backup_import.lua. New in Azeroth Prestige.
local DAY = 86400
before_boot(function(M)
	M.features = { adventurer = false, delver = false, pathfinder = false, artisan = false, backfill = false, ui = false,
		celebrations = false }
end)

-- Every test has a client of its own.
local Join = setmetatable({}, { __index = function(_, name) return NS.BackupJoin[name] end })
local function copy(value) return NS.Values.Copy(value) end

local function char() return NS.Config:Char() end
local function now() return NS.Clock.Epoch() end
local function wait(seconds) Mock.StepClock(seconds) end
local function points() return NS.Ledger:Points() end
local function bosses(n, from)
	for i = 1, n do
		truthy(NS.Ledger:Record("DEL_BOSS", "enc:" .. (from + i), { l = 30, d = 1, g = 5, pl = 30, gmx = 30 }))
		wait(61)
	end
end
local FULL = { l = 30, pl = 30, gmx = 30 }
local function quest(id, c, opts, rule) return NS.Ledger:Record(rule or "ADV_QUEST", "q:" .. id, c or FULL, opts) end
local function imported(id, rule) return quest(id, { l = 30, pl = 30, gmx = 30 }, { src = "BF", tl = 2 }, rule) end

-- What an export of now gives, read and counted again.
local function export()
	local out = { charKey = char().charKey, level = 60 }
	for _, field in ipairs(Join.FIELDS) do out[field] = copy(char()[field]) end
	Join.Recount(out, NS.Ruleset, NS.Ledger.KEEP)
	return out
end
-- The data is lost: a new character's, with another id and another start.
local ids = 0
local function lose()
	local text = export()
	wait(3600)
	ids = ids + 1
	local new = copy(NS.Config.defaults.char)
	new.id, new.createdAt, new.charKey, new.guid = ("ffff%012x"):format(ids), now(), char().charKey, char().guid
	AzerothPrestigeCharDB, NS.Config.db.char = new, new
	NS.Ledger:Start()
	return text
end
local function join(text) return Join.Of(char(), text, NS.Ruleset, NS.Ledger.KEEP) end
local function put(new)
	NS.Config:PutHistory(new)
	NS.Ledger:Recompute({ always = true })
end
-- Joins `text` to the data of now and puts it in place, with what must be true of every import: nobody's points go down, each
-- point has its event, the two it was given did not change, and the same text again gives nothing.
local function import(text)
	local had, theirs, mine = points(), copy(text), copy(char())
	local new, how = join(text)
	notNil(new, "the text gives something")
	deepEq(text, theirs, "the text is not changed")
	deepEq(char(), mine, "nor is the data of now")
	put(new)
	local after = points()
	for cat, pp in pairs(after) do
		truthy(pp >= had[cat], cat .. ": not below now")
		if how.whole then truthy(pp >= text.points[cat], cat .. ": not below the text") end
	end
	deepEq(after, new.points, "the recompute finds the points that the join said")
	deepEq(NS.Ledger:Summary().covered, after, "no point without an event")
	eq(#NS.Ledger.lowered, 0)
	isNil((join(text)), "the same text again")
	return how
end
-- A month of play: bosses, quests in full, halved and refused, half of it compacted.
local function story()
	bosses(5, 0)
	quest(1, { l = 20, pl = 40, gmx = 40 })
	quest(2)
	quest(3, { l = 30, pl = 30, gmx = 60 }, { why = "BOOST:G" })
	wait(40 * DAY)
	truthy(NS.Ledger:Compact(now()) > 0)
	bosses(5, 100)
	quest(4)
	quest(5, { l = 10, pl = 40, gmx = 40 })
end

describe("lost data", function()
	it("lost data: points, peaks, history and id come back", function()
		story()
		local before = copy(char())
		local how = import(lose())
		eq(how.whole, true)
		eq(how.events, 15)
		for _, field in ipairs({ "id", "createdAt", "rv", "points", "peak", "ledger", "compact", "oneTime" }) do
			deepEq(char()[field], before[field], field)
		end
		eq(#char().joined, 1)
		falsy(NS.Plausibility.IsUncovered(NS.Ledger:Summary()))
	end)

	it("lost data: what was earned since is kept", function()
		story()
		local before = points()
		local text = lose()
		-- the import of the past of the new installation gives every quest again, at full points
		for id = 1, 5 do truthy(imported(id)) end
		quest(6)
		bosses(2, 500)
		local since = points()
		truthy(since.ADV > 3 * 45)
		local how = import(text)
		eq(how.added, 3, "the quest and two bosses; the five quests are there, with the higher points")
		eq(points().DEL, before.DEL + since.DEL)
		eq(points().ADV, since.ADV, "each quest once, at the higher points")
		truthy(points().ADV > before.ADV)
	end)

	it("lost data, seen after two months", function()
		story()
		local before = points()
		local text = lose()
		for id = 1, 5 do imported(id) end
		quest(6)
		bosses(5, 0)         -- the same bosses as before the loss: they count every time
		bosses(2, 500)
		wait(60 * DAY)
		truthy(NS.Ledger:Compact(now()) > 0)
		eq(#char().ledger, 0)
		bosses(1, 800)
		local since = points()
		local how = import(text)
		eq(how.added, 1)
		eq(points().DEL, before.DEL + since.DEL)
		eq(char().compact["DEL_BOSS:enc:1"].n, 2)
		eq(points().ADV, since.ADV)
	end)

	it("the same quest under the two names of its rule counts once, at the higher points", function()
		quest(1, { l = 30, pl = 30, gmx = 30 })
		quest(2, { l = 30, pl = 30, gmx = 30 }, nil, "ADV_QUEST_ELITE")
		NS.Ledger:Record("ART_RECIPE", "rec:7", { rs = 175 })
		quest(3)
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		quest(4)
		local text = lose()
		truthy(imported(1, "ADV_QUEST_ELITE"))      -- in compact as the other
		truthy(imported(2))
		truthy(NS.Ledger:Record("ART_RECIPE_RARE", "rec:7", { rs = 175 }, { src = "BF" }))
		truthy(imported(4, "ADV_QUEST_ELITE"))      -- in the ledger as the other
		import(text)
		local function pp(rule, c) return math.floor(NS.Ruleset.Points(1, rule, c)) end
		eq(points().ADV, 3 * pp("ADV_QUEST_ELITE", FULL) + pp("ADV_QUEST", FULL))
		eq(points().ART, pp("ART_RECIPE_RARE", { rs = 175 }))
		for twin, rule in pairs(Join.TWINS) do
			for _, name in ipairs({ twin, rule }) do eq(NS.Ruleset.Rule(1, name).once, true, name) end
		end
		-- and when both sides have compacted theirs
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		local all = points()
		local again = lose()
		for id = 1, 4 do imported(id) end
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		import(again)
		deepEq(points(), all)
	end)

	it("a quest that is an event in the text and a line of compact now counts once, at the higher points", function()
		quest(1, { l = 10, pl = 40, gmx = 40 })          -- of a low level: fewer points
		quest(2)
		local low = points().ADV
		local text = lose()
		imported(1)                                      -- taken again by the import of the past, with full points
		wait(40 * DAY)
		eq(NS.Ledger:Compact(now()), 1)
		import(text)
		local full = math.floor(NS.Ruleset.Points(1, "ADV_QUEST", FULL))
		truthy(2 * full > low)
		eq(points().ADV, 2 * full)
		eq(#char().ledger, 1)
		eq(char().compact["ADV_QUEST:q:1"].n, 1)
	end)

	it("saved points a little above the recount come back as they were", function()
		bosses(5, 0)
		char().points.DEL = 400                          -- the events give 150
		local text = lose()
		bosses(1, 50)
		local new = join(text)
		eq(new.points.DEL, 400)
		put(new)
		eq(points().DEL, 400)
		falsy(NS.Plausibility.IsUncovered(NS.Ledger:Summary()), "within what the others forgive")
	end)

	it("a key that was used by nothing that is left does not take the points away", function()
		quest(1)
		wait(1)
		quest(2)
		local text = lose()
		table.remove(text.ledger, 1)
		quest(1)
		import(text)
		eq(points().ADV, text.points.ADV)
	end)
end)

describe("one history", function()
	it("two joined histories are never added twice", function()
		story()
		local x = lose()                       -- X
		bosses(5, 300)
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		bosses(2, 400)
		local y = export()                     -- Y, what came after the loss
		import(x)
		local both, all = export(), points()
		eq(both.id, x.id)
		deepEq(both.joined, { y.id })
		isNil((join(y)))
		-- lost again and again: the three texts in every order
		for _, order in ipairs({ { x, y, both }, { x, both, y }, { y, x, both }, { y, both, x }, { both, x, y }, { both, y, x } }) do
			lose()
			for _, text in ipairs(order) do
				if join(text) then import(text) end
			end
			deepEq(points(), all)
		end
	end)

	it("two histories that share a third one do not add it twice", function()
		bosses(3, 0)
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		local shared = lose()
		bosses(1, 100)
		import(shared)
		local one = export()
		one.id, one.joined = "aaaa", { shared.id }
		local two = copy(char())
		two.id, two.joined = "bbbb", { shared.id }
		put(two)
		eq(Join.Whose(char(), one), "joined")
		isNil((join(one)))
	end)

	it("an old file without an id got another one: the same start says that it is one history", function()
		bosses(3, 0)
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		local text = export()
		bosses(1, 100)
		char().id = "abcdef"
		eq(Join.Whose(char(), text), "same")
		isNil((join(text)), "nothing twice")
		char().createdAt = char().createdAt + 1
		eq(Join.Whose(char(), text), "other")
	end)

	it("merge: only the missing recent events", function()
		story()
		local here = copy(char())
		bosses(3, 700)
		quest(9)
		local text, most = export(), points()
		put(here)                              -- the other computer, which has not seen them
		wait(DAY)
		bosses(1, 900)
		local how = import(text)
		eq(how.whole, false)
		eq(how.added, 4)
		eq(how.old, 0)
		eq(how.events, 4)
		eq(points().DEL, most.DEL + 30)
		eq(points().ADV, most.ADV)
		eq(char().id, here.id)
		isNil(char().joined)
	end)

	it("merge: old events are counted and left out", function()
		bosses(5, 0)
		local text = export()
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		bosses(4, 50)
		local new, old = join(text)
		isNil(new)
		eq(old, 5)
	end)

	it("merge: an old backfill event is taken", function()
		bosses(1, 0)
		local here = copy(char())
		imported(1)
		quest(2)
		local text = export()
		put(here)
		wait(40 * DAY)
		bosses(1, 20)
		NS.Ledger:Compact(now() + 40 * DAY)
		local new, how = join(text)
		notNil(new)
		eq(how.added, 1, "its key says that it was never counted")
		eq(how.old, 2, "the live quest and the boss")
	end)

	it("an old file put back: the text is the base", function()
		bosses(5, 0)
		local old = copy(char())
		wait(40 * DAY)
		NS.Ledger:Compact(now())
		bosses(4, 50)
		local text, most = export(), points()
		put(old)
		wait(60)
		bosses(1, 90)
		local how = import(text)
		eq(how.whole, true)
		eq(how.added, 1, "the five old ones are in compact")
		eq(points().DEL, most.DEL + 30)
	end)

	it("two computers that compacted different events: the data of now stays the base, and no point is without an event", function()
		bosses(5, 0)
		local start = copy(char())
		bosses(3, 300)                          -- this computer
		wait(35 * DAY)
		NS.Ledger:Compact(now())
		local here = copy(char())
		put(start)                              -- the other one
		wait(5 * DAY)
		bosses(2, 500)
		wait(35 * DAY)
		NS.Ledger:Compact(now())
		bosses(1, 600)
		local text = export()
		put(here)
		local how = import(text)
		eq(how.whole, false)
		eq(how.added, 1)
		eq(how.old, 0)
		eq(points().DEL, 9 * 30)
	end)
end)

describe("peaks and what waits to be celebrated", function()
	local function queue(...) return { { id = 1, kind = "promo", items = { ... } } } end
	it("what the text had is not celebrated again, what the two reach together is", function()
		bosses(1, 0)
		local here = copy(char())
		bosses(8, 100)
		local text = export()
		put(here)
		bosses(8, 200)
		char().celebrationQueue = queue({ cat = "DEL", from = 1, to = char().peak.DEL, at = now(), n = 1 })
		local reached = char().peak.DEL
		truthy(text.peak.DEL >= reached and reached > 1)
		local new = join(text)
		eq(new.peak.DEL, text.peak.DEL)
		truthy(NS.Ladder.StepOf(new.points.DEL) > new.peak.DEL, "the recompute promotes from there")
		isNil(new.celebrationQueue)
	end)

	it("a restore: promotions above the text wait on, and apex, lost and unknown ones are not touched", function()
		quest(1)
		local text = lose()
		text.peak.DEL, text.peak.VAN = 5, 9
		local apex = { cat = "DEL", apex = "MASTER", at = 1, n = 1 }
		local lost = { cat = "VAN", lost = "MASTER", to = 3, at = 1, n = 1 }
		char().peak.DEL, char().peak.ART = 8, 4
		char().celebrationQueue = { { id = 1, kind = "promo", items = { { cat = "DEL", from = 2, to = 8, at = 1, n = 3 },
			{ cat = "VAN", from = 1, to = 9, at = 1, n = 1 }, { cat = "ART", from = 1, to = 4, at = 1, n = 1 }, apex } },
			{ id = 2, kind = "demotion", items = { lost } }, { id = 3, kind = "promo", items = { { cat = "VAN", from = 1, to = 2, at = 1, n = 1 } } } }
		local had = copy(char().celebrationQueue)
		local new = join(text)
		deepEq(new.celebrationQueue, { { id = 1, kind = "promo", items = { { cat = "DEL", from = 5, to = 8, at = 1, n = 3 },
			{ cat = "ART", from = 1, to = 4, at = 1, n = 1 }, apex } }, { id = 2, kind = "demotion", items = { lost } } })
		deepEq(char().celebrationQueue, had)
	end)
end)

describe("the way back", function()
	local function importOver(text)
		local old, new = char(), (join(text))
		new.before, new.imported = { at = now() }, { at = now(), t = now() - 10, points = copy(text.points) }
		for _, field in ipairs(Join.FIELDS) do new.before[field] = old[field] end
		put(new)
	end
	local function back() return Join.Back(char(), char().before, NS.Ruleset, NS.Ledger.KEEP) end

	it("nothing since: field by field", function()
		story()
		local text = lose()
		bosses(2, 500)
		quest(4)
		local before = copy(char())
		importOver(text)
		local new, how = back()
		eq(how.added, 0)
		for _, field in ipairs(Join.FIELDS) do deepEq(new[field], before[field], field) end
	end)

	it("what was earned since stays, and its ranks are not celebrated again", function()
		story()
		local text = lose()
		bosses(2, 500)
		local before = copy(char())
		importOver(text)
		wait(100)
		bosses(8, 800)
		quest(4)                               -- the text has it: refused
		local new, how = back()
		eq(how.added, 8)
		eq(new.points.DEL, before.points.DEL + 8 * 30)
		eq(new.points.ADV, before.points.ADV)
		eq(new.peak.DEL, NS.Ladder.StepOf(new.points.DEL))
		put(new)
		deepEq(NS.Ledger:Summary().covered, points())
	end)

	it("an event written after the import with a time of before it stays too", function()
		bosses(1, 0)
		local text = lose()
		importOver(text)
		truthy(NS.Ledger:Record("DEL_BOSS", "enc:9", { l = 30, d = 1, g = 5, pl = 30, gmx = 30 }, { t = now() - 5 }))
		local _, how = back()
		eq(how.added, 1)
	end)
end)

-- Two histories made by chance from a fixed seed: the same quests, bosses, crafts and areas, in a live run, in an import of the
-- past or refused, some of it compacted.
describe("by chance", function()
	local seed
	local function random(n)
		seed = (seed * 16807) % 2147483647
		return seed % n + 1
	end
	-- As the trackers do, never the same quest under both names.
	local function either(id)
		local elite = random(3) == 1
		local rule, other = elite and "ADV_QUEST_ELITE" or "ADV_QUEST", elite and "ADV_QUEST" or "ADV_QUEST_ELITE"
		return NS.Ledger:IsConsumed(other, "q:" .. id) and other or rule
	end
	local function play()
		for _ = 1, random(10) do
			local what, id = random(6), random(5)
			if what == 1 then bosses(1, id)
			elseif what == 2 then quest(id, { l = 10 * random(4), pl = 40, gmx = 40 }, nil, either(id))
			elseif what == 3 then imported(id, either(id))
			elseif what == 4 then quest(id, FULL, { why = "BOOST:G" }, either(id))
			elseif what == 5 then NS.Ledger:Record("PAT_AREA", "area:" .. id, {})
			else NS.Ledger:Record("ADV_QUEST", "qr:" .. id .. "@" .. now(), FULL) end
			wait(random(5) * 3600)
			if random(8) == 1 then
				wait(35 * DAY)
				NS.Ledger:Compact(now())
			end
		end
	end
	it("points never go down", function()
		NS.Log.echo = false
		local joinedOnes, kinds = 0, {}
		for round = 1, 200 do
			seed = 7919 * round
			local new = copy(NS.Config.defaults.char)
			new.id, new.createdAt, new.charKey, new.guid = ("%x"):format(round + 4096), now(), char().charKey, char().guid
			AzerothPrestigeCharDB, NS.Config.db.char = new, new
			NS.Ledger:Start()
			play()
			local kind, text = random(3), nil
			if kind == 1 then                    -- lost
				text = lose()
			else                                 -- two computers, or an old file put back
				local here = copy(char())
				play()
				text = export()
				put(here)
			end
			if kind ~= 3 then play() end
			if join(text) then
				import(text)
				joinedOnes, kinds[kind] = joinedOnes + 1, true
			end
		end
		truthy(joinedOnes > 150, joinedOnes .. " of 200 gave something")
		truthy(kinds[1] and kinds[2] and kinds[3])
	end)
end)
