-- What ns.Ledger is from outside, written down before the file was cut in parts (step S.6, docs/roadmap/S-code-structure.md),
-- and its pure parts alone: with the Lua library, the pure modules that tools/check_layers.py allows them (PURE) and rules made
-- here, in a world where anything else raises. And the saved table of the character replaced during a session.
local DAY = 86400
local NOW = 1767225600   -- Thursday 2026-01-01, 00:00 UTC, UTC day 20454

local FUNCTIONS = "Aggregates Append CategoryOf ClearSim Compact Confirm DayIndex DebugLines Digest EventId GP IsConsumed IsRead "
	.. "IsRecounted Iterate Key Near Peak Points Recompute Record ScheduleCompaction Size Start Subject Summary WeekIndex"
local VALUES = { BUCKET = 60, HORIZON = 30 * DAY, MAX_EVENTS = 5000, KEEP = 8 * DAY, COMPACT_DELAY = 10, COMPACT_EVERY = DAY,
	PIECE = 100, RECENT = 40, CONFIRMED = 100 }
local STATE = { rejected = true, lowered = true, lastCompact = true }   -- of the session

-- The files of Domain/Ledger/ in the order they load, each with its name on ns; the last one is the door.
local PARTS = { { "Events", "LedgerEvents" }, { "Windows", "LedgerWindows" }, { "Compaction", "LedgerCompaction" },
	{ "Index", "LedgerIndex" }, { "Digest", "LedgerDigest" }, { "Ledger", "Ledger" } }

local function path(name) return "AzerothPrestige/Domain/Ledger/" .. name .. ".lua" end

describe("the shape of the ledger (S.6)", function()
	it("has the same functions, the same fixed values, and nothing else but the state of the session", function()
		local names = {}
		for name, value in pairs(NS.Ledger) do
			if type(value) == "function" then names[#names + 1] = name
			else truthy(VALUES[name] ~= nil or STATE[name], "Ledger." .. name .. " is not written here") end
		end
		table.sort(names)
		eq(table.concat(names, " "), FUNCTIONS)
		for name, value in pairs(VALUES) do eq(NS.Ledger[name], value, name) end
	end)

	it("its parts are all listed here, in the order they load", function()
		local found = {}
		for _, file in ipairs(Mock.loadedFiles) do
			local name = file:match("^AzerothPrestige/Domain/Ledger/(%a+)%.lua$")
			if name then found[#found + 1] = name end
		end
		local names = {}
		for i, part in ipairs(PARTS) do
			names[i] = part[1]
			eq(NS.modules[part[2]], NS[part[2]])
		end
		deepEq(found, names)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The pure parts alone
---------------------------------------------------------------------------------------------------------------------
local LUA = { "type", "pairs", "ipairs", "next", "select", "tostring", "tonumber", "pcall", "error", "setmetatable", "string",
	"table", "math" }

-- The pure parts as a table by name, loaded again where there is no game, no clock, no setting, no log and no ledger.
local function pure()
	local world = {}
	for _, name in ipairs(LUA) do world[name] = _G[name] end
	setmetatable(world, {
		__index = function(_, name) error("a pure part reads the global " .. tostring(name), 2) end,
		__newindex = function(_, name) error("a pure part writes the global " .. tostring(name), 2) end,
	})
	local ns = setmetatable({ Values = NS.Values, Hash = NS.Hash, modules = {} }, {
		__index = function(_, name) error("a pure part reads ns." .. tostring(name), 2) end,
	})
	local function load(file)
		setfenv(assert(loadstring(Mock.ReadSource(file), "@" .. file)), world)("AzerothPrestige", ns)
	end
	load("AzerothPrestige/Data/Ladder.lua")
	load("AzerothPrestige/Domain/Scoring.lua")
	local parts = {}
	for i = 1, #PARTS - 1 do
		load(path(PARTS[i][1]))
		parts[PARTS[i][1]] = rawget(ns, PARTS[i][2])
	end
	return parts
end

-- Rules made here: what a pure part knows of the rulesets is what it is given.
local function rulesOf(list)
	local asked = { Constant = 0 }
	return {
		Rule = function(rv, id) return rv == 1 and list[id] or nil end,
		Points = function(rv, id, c)
			if rv ~= 1 then return 0, "UNKNOWN_RV" end
			if not list[id] then return 0, "UNKNOWN_RULE" end
			return c.v or 10
		end,
		Constant = function(_, name)
			asked.Constant = asked.Constant + 1
			return name == "DR" and { 1, 0.5, 0.1 } or 10
		end,
	}, asked
end
local LIST = {
	DEL_BOSS = { cat = "DEL", boost = "encounter" },
	PAT_FLIGHT = { cat = "PAT", boost = "instant", once = true, backfill = true },
	ADV_QUEST = { cat = "ADV", boost = "quest", once = true },
	MER_DAY = { cat = "MER", boost = "instant", family = "TRADE", window = "day", cap = 25 },
	MER_WEEK = { cat = "MER", boost = "instant", family = "TRADE", window = "week", perKey = 2, maxCount = 3 },
}

local function event(n, t, r, k, more)
	local ev = { id = ("%016x"):format(n), t = t, r = r, k = k, c = {}, rv = 1, tl = 1 }
	for name, v in pairs(more or {}) do ev[name] = v end
	return ev
end

local function nothing() end
local function points(ledger)
	local out = {}
	for i, ev in ipairs(ledger) do out[i] = ev.why and (ev.pp .. " " .. ev.why) or ev.pp end
	return out
end

-- An index with these events, added one by one, and its ledger.
local function added(P, list, rules, keep)
	local index, ledger = P.Index.Build({}, {}, rules), {}
	for _, ev in ipairs(list) do P.Index.Add(index, ledger, ev, rules.Rule(ev.rv, ev.r), rules, keep or 8 * DAY, nothing) end
	return index, ledger
end

describe("the pure parts of the ledger (S.6)", function()
	it("the windows: the steps of the repeats, perKey, maxCount, the cap; a void and a limited event use nothing", function()
		local P, rules = pure(), (rulesOf(LIST))
		local _, day = added(P, { event(1, NOW, "MER_DAY", "a"), event(2, NOW + 1, "MER_DAY", "a#2"),
			event(3, NOW + 2, "MER_DAY", "a", { why = "BOOST:G" }), event(4, NOW + 3, "MER_DAY", "a", { c = { v = 50 } }),
			event(5, NOW + 4, "MER_DAY", "b"), event(6, NOW + 5, "MER_DAY", "c"),
			event(7, NOW + DAY - 1, "MER_DAY", "d"), event(8, NOW + DAY, "MER_DAY", "d") }, rules)
		deepEq(points(day), { 10, 5, "0 BOOST:G", 5, 5, "0 CAP", "0 CAP", 10 })
		local _, week = added(P, { event(1, NOW, "MER_WEEK", "a"), event(2, NOW + 1, "MER_WEEK", "a"),
			event(3, NOW + 2, "MER_WEEK", "a"), event(4, NOW + 3, "MER_WEEK", "b"),
			event(5, NOW + 4 * DAY - 1, "MER_WEEK", "c"), event(6, NOW + 4 * DAY, "MER_WEEK", "a") }, rules)
		deepEq(points(week), { 10, 5, "0 LIMIT", 10, "0 LIMIT", 10 }, "the week starts on Monday")
	end)

	it("the window of an event: the day it says, else its UTC day; none without a family or with another window", function()
		local Windows = pure().Windows
		local function key(c, rule) return Windows.KeyOf(event(1, NOW + DAY - 1, "MER_X", "a", { c = c }), rule) end
		eq(key({ dy = 20400 }, LIST.MER_DAY), "MER_X|day|20400")
		eq(key({}, LIST.MER_DAY), "MER_X|day|20454")
		eq(key({ dy = -1 }, LIST.MER_DAY), "MER_X|day|20454")
		eq(key({ dy = 20400.5 }, LIST.MER_DAY), "MER_X|day|20454")
		eq(key({ dy = 20457 }, LIST.MER_WEEK), "MER_X|week|2922")
		eq(key({ dy = 20458 }, LIST.MER_WEEK), "MER_X|week|2923")
		isNil(key({ dy = 20400 }, LIST.DEL_BOSS))
		isNil(key({ dy = 20400 }, { family = "TRADE", window = "month" }))
		isNil(key({ dy = 20400 }, nil))
	end)

	it("the constants of a version are asked once, and those of other rules never stand for them", function()
		local P = pure()
		local rules, asked = rulesOf(LIST)
		added(P, { event(1, NOW, "MER_DAY", "a"), event(2, NOW, "DEL_BOSS", "a"), event(3, NOW, "MER_DAY", "a") }, rules)
		eq(asked.Constant, 2)
		local other = rulesOf(LIST)
		other.Constant = function(_, name) return name == "DR" and { 1, 0.8 } or 10 end
		local _, ledger = added(P, { event(1, NOW, "MER_DAY", "a"), event(2, NOW, "MER_DAY", "a") }, other)
		deepEq(points(ledger), { 10, 8 })
	end)

	it("an event that comes late: the later ones of its window are scored again, and the day of each one is told", function()
		local P, rules = pure(), (rulesOf(LIST))
		local list = { event(4, NOW + 3 * DAY, "MER_WEEK", "a"), event(3, NOW + 3 * DAY, "MER_WEEK", "b"),
			event(5, NOW + 3 * DAY + 5, "MER_WEEK", "a") }
		local index, ledger = added(P, list, rules)
		deepEq(points(ledger), { 10, 10, 5 }, "in the same second the order is that of the ids")
		local days = {}
		local cat, late, again = P.Index.Add(index, ledger, event(1, NOW, "MER_WEEK", "a"), LIST.MER_WEEK, rules, 8 * DAY,
			function(day) days[#days + 1] = day end)
		deepEq({ cat, late, again }, { "MER", true, true })
		deepEq(points(ledger), { 10, 10, 5, "0 LIMIT" })
		deepEq(days, { 20457, 20457 })
		eq(index.totals.MER, 25)
		deepEq(index.totals, (P.Index.Recount(ledger, {}, rules, 8 * DAY)).totals)
		-- up to KEEP after the last compacted event the later ones stay as they are
		index, ledger = added(P, { event(5, NOW + 5, "MER_DAY", "a"), event(6, NOW + 6, "MER_DAY", "a") }, rules)
		index.watermark = NOW + 5 - 8 * DAY
		_, late, again = P.Index.Add(index, ledger, event(1, NOW, "MER_DAY", "a"), LIST.MER_DAY, rules, 8 * DAY, nothing)
		deepEq({ late, again }, { true, true })
		deepEq(points(ledger), { 10, 10, 1 }, "the one exactly KEEP after it stays, the next one does not")
		eq(index.totals.MER, 21)
	end)

	it("who may enter: not twice, not a used key, not older than the horizon nor than what was compacted", function()
		local P, rules = pure(), (rulesOf(LIST))
		local index = P.Index.Build({ event(1, NOW, "DEL_BOSS", "a"), event(2, NOW, "ADV_QUEST", "qr:5@" .. NOW) },
			{ ["DEL_BOSS:x"] = { n = 1, pp = 10, pv = 0, t1 = NOW - 20 * DAY, t2 = NOW - 20 * DAY }, ["DEL_BOSS:y"] = "x" }, rules)
		eq(index.watermark, NOW - 20 * DAY)
		local function refusal(ev, now)
			return (P.Index.Refusal(index, { ["PAT_FLIGHT:used"] = 0 }, ev, rules.Rule(1, ev.r), now or NOW, 30 * DAY))
		end
		eq(refusal(event(1, NOW + 5, "DEL_BOSS", "b")), "DUP")
		isNil(refusal(event(9, NOW, "DEL_BOSS", "a")))
		eq(refusal(event(9, NOW, "PAT_FLIGHT", "used#3")), "ONCE")
		eq(refusal(event(9, NOW, "ADV_QUEST", "qr:5@" .. NOW)), "ONCE", "a repeat of the index")
		eq(refusal(event(9, NOW - 20 * DAY, "DEL_BOSS", "b")), "STALE", "as old as the last compacted one")
		isNil(refusal(event(9, NOW - 20 * DAY + 1, "DEL_BOSS", "b")))
		eq(refusal(event(9, NOW, "ADV_QUEST", "qr:5@" .. (NOW - 20 * DAY))), "STALE", "the time of a repeat is in its key")
		isNil(refusal(event(9, NOW - 15 * DAY, "DEL_BOSS", "b"), NOW + 15 * DAY), "exactly the horizon")
		eq(refusal(event(9, NOW - 15 * DAY, "DEL_BOSS", "b"), NOW + 15 * DAY + 1), "STALE")
		isNil(refusal(event(9, NOW - 400 * DAY, "PAT_FLIGHT", "new", { src = "BF" })), "what the backfill finds may be old")
		eq(refusal(event(9, NOW - 400 * DAY, "ADV_QUEST", "q:1", { src = "BF" })), "STALE", "of a rule without backfill it may not")
		eq(refusal(event(9, NOW - 400 * DAY, "PAT_FLIGHT", "new")), "STALE")
		local _, onceKey, again = P.Index.Refusal(index, {}, event(9, NOW, "ADV_QUEST", "qr:6@77777777777"), LIST.ADV_QUEST, NOW, 30 * DAY)
		deepEq({ onceKey, again }, { "ADV_QUEST:qr:6@77777777777", 77777777777 })
	end)

	it("the full recount writes only where it is told, and without it nowhere", function()
		local P, rules = pure(), (rulesOf(LIST))
		local function ledger()
			return { event(1, NOW, "MER_DAY", "a", { pp = 99 }), event(1, NOW, "MER_DAY", "a", { pp = 10 }),
				event(2, NOW + 1, "PAT_FLIGHT", "n", { pp = 10 }), event(3, NOW + 2, "PAT_FLIGHT", "n#2", { pp = 10 }),
				event(4, NOW + DAY, "DEL_NOPE", "x", { pp = 7 }), event(5, NOW + DAY, "ADV_QUEST", "qr:1@5", { pp = 10 }) }
		end
		local compact = { ["DEL_BOSS:x"] = { n = 3, pp = 30.5, t2 = 5 }, ["NOPE_X:y"] = { n = 1, pp = 5 }, [7] = { pp = 1 } }
		local list, before = ledger(), NS.Values.Copy(compact)
		local index, kept, removed, rewritten, unknown = P.Index.Recount(list, compact, rules, 8 * DAY)
		deepEq(list, ledger())
		deepEq({ #kept, removed, rewritten, unknown }, { 4, 2, 0, 1 })
		local totals = { VAN = 0, DEL = 37, PAT = 10, ADV = 10, DIP = 0, ART = 0, MER = 10, STE = 0 }
		deepEq(index.totals, totals)
		local days, aside, oneTime = {}, {}, {}
		index, kept, removed, rewritten = P.Index.Recount(list, compact, rules, 8 * DAY, { oneTime = oneTime,
			touched = function(day) days[#days + 1] = day end, aside = function(why, ev) aside[#aside + 1] = why .. " " .. ev.k end })
		deepEq({ #kept, removed, rewritten }, { 4, 2, 1 })
		deepEq(index.totals, totals)
		deepEq(aside, { "DUP a", "ONCE n#2" })
		deepEq(days, { 20454, 20454, 20454 })
		deepEq(oneTime, { ["PAT_FLIGHT:n"] = NOW + 1 }, "a repeat is not in the one-time keys")
		deepEq(index.repeats, { ["ADV_QUEST:qr:1@5"] = true })
		eq(list[1].pp, 10)
		eq(#list, 6, "the ledger itself stays")
		deepEq(compact, before)
	end)

	it("the compaction: the edges of its three limits, one line for each subject, SIM events stay", function()
		local Compaction = pure().Compaction
		local limits = { HORIZON = 30 * DAY, KEEP = 8 * DAY, MAX_EVENTS = 4 }
		local ledger = { event(1, NOW - 30 * DAY - 1, "DEL_BOSS", "sim", { src = "SIM", pp = 9 }),
			event(2, NOW - 30 * DAY - 1, "DEL_BOSS", "a#1", { pp = 5, tl = 2 }), event(3, NOW - 30 * DAY, "DEL_BOSS", "a", { pp = 6 }),
			event(4, NOW - 9 * DAY, "ADV_QUEST", "qr:5@12", { pp = 7, tl = 3 }), event(5, NOW - 8 * DAY - 1, "ADV_QUEST", "qr:5@13", { pp = 8 }),
			event(6, NOW - 8 * DAY, "DEL_BOSS", "a", { pp = 9 }), event(7, NOW, "DEL_BOSS", "a", { pp = 10 }) }
		local compact, days = {}, {}
		local copyOf = NS.Values.Copy(ledger)
		limits.MAX_EVENTS = 100
		local _, past = Compaction.Move(ledger, {}, NOW, limits, nothing)
		eq(past, 1, "with few events only the horizon decides, and exactly the horizon stays")
		-- a line that is there already is widened on both sides, and one that cannot be read is made again
		local line = { ["DEL_BOSS:a"] = { n = 1, pp = 1, t1 = NOW, t2 = 0 }, ["ADV_QUEST:qr:5"] = "?" }
		Compaction.Move(ledger, line, NOW, { HORIZON = 9 * DAY - 1, KEEP = 8 * DAY, MAX_EVENTS = 100 }, nothing)
		deepEq(line, { ["DEL_BOSS:a"] = { n = 3, pp = 12, pv = 5, t1 = NOW - 30 * DAY - 1, t2 = NOW - 30 * DAY },
			["ADV_QUEST:qr:5"] = { n = 1, pp = 7, pv = 7, t1 = NOW - 9 * DAY, t2 = NOW - 9 * DAY } })
		limits.MAX_EVENTS = 4
		local kept, moved = Compaction.Move(ledger, compact, NOW, limits, function(day) days[#days + 1] = day end)
		eq(moved, 3, "one past the horizon, and two more down to MAX_EVENTS")
		deepEq(compact, { ["DEL_BOSS:a"] = { n = 2, pp = 11, pv = 5, t1 = NOW - 30 * DAY - 1, t2 = NOW - 30 * DAY },
			["ADV_QUEST:qr:5"] = { n = 1, pp = 7, pv = 7, t1 = NOW - 9 * DAY, t2 = NOW - 9 * DAY } })
		deepEq(days, { 20423, 20424, 20445 })
		deepEq(ledger, copyOf)
		eq(#kept, 4)
		eq(kept[1].src, "SIM")
		limits.MAX_EVENTS = 1
		kept, moved = Compaction.Move(kept, compact, NOW, limits, nothing)
		deepEq({ #kept, moved }, { 3, 1 }, "never those of the last KEEP")
		eq(Compaction.Watermark(compact), NOW - 8 * DAY - 1)
		eq(Compaction.Totals(compact).ADV, 15)
		-- whether there is something to do
		local one = { event(1, NOW, "DEL_BOSS", "a", { src = "SIM" }), event(2, NOW, "DEL_BOSS", "a") }
		falsy(Compaction.IsDue(one, NOW + 8 * DAY, limits), "two events, one too many, exactly KEEP old")
		truthy(Compaction.IsDue(one, NOW + 8 * DAY + 1, limits))
		limits.MAX_EVENTS = 2
		falsy(Compaction.IsDue(one, NOW + 30 * DAY, limits), "exactly the horizon")
		truthy(Compaction.IsDue(one, NOW + 30 * DAY + 1, limits))
		falsy(Compaction.IsDue({ one[1] }, NOW + 90 * DAY, limits))
	end)

	it("the digest stops when the ledger changes, keeps the blocks that are done, and hashes only those missing", function()
		local Digest = pure().Digest
		local ledger, compact = {}, {}
		for i = 1, 12 do ledger[i] = event(i, NOW + math.floor((i - 1) / 4) * DAY, "DEL_BOSS", "a", { pp = i }) end
		for i = 1, 7 do compact["DEL_BOSS:" .. i] = { n = i, pp = i } end
		local function run(blocks, stopAt, piece)
			local n = 0
			return Digest.Of(ledger, compact, blocks, piece or 2, function()
				n = n + 1
				return n == stopAt
			end), n
		end
		local whole, pauses = run({ days = {} }, nil)
		eq(whole.n, 19)
		eq(#whole.h, 16)
		for stop = 1, pauses do
			local blocks = { days = {} }
			isNil((run(blocks, stop)), "pause " .. stop)
			deepEq((run(blocks)), whole)
		end
		local blocks = { days = {} }
		for piece = 1, 9 do deepEq((run({ days = {} }, nil, piece)), whole, "pieces of " .. piece) end
		run(blocks)
		eq(select(2, run(blocks)), 0, "nothing is missing")
		local day = blocks.days[20455]
		blocks.days[20455] = nil
		eq(select(2, run(blocks)), 3)
		deepEq(blocks.days[20455], day)
	end)

	it("the peaks without the SIM events: of before, or the steps of the points, never above those the player sees", function()
		local Digest = pure().Digest
		local peak = { VAN = 9, DEL = 1, PAT = 4, GP = 9 }
		local out = Digest.TruePeaks({ VAN = 0, DEL = 5000, PAT = 100, ADV = 0, DIP = 0, ART = 0, MER = 0, STE = 0 }, peak,
			{ peak = { VAN = 5, DEL = 2.5, PAT = 3, GP = -1 } })
		deepEq({ out.VAN, out.DEL, out.PAT, out.ADV }, { 5, 1, 3, 1 })
		eq(out.GP, NS.Ladder.StepOf(5100, true))
		deepEq(peak, { VAN = 9, DEL = 1, PAT = 4, GP = 9 })
	end)

	it("give what the door gives on the same events, and change nothing of what the network reads", function()
		local P, list = pure(), {}
		for i, row in ipairs(T.fixture("ledger_sequences").limits) do
			list[i] = event(i * 7919 % 100003, NOW + row[1], row[2], row[3], { c = row[4], why = row[5] and row[5].why })
		end
		local given = NS.Values.Copy(list)
		local index, ledger = P.Index.Build({}, {}, NS.Ruleset), {}
		for _, ev in ipairs(list) do
			local rule = NS.Ruleset.Rule(1, ev.r)
			if not P.Index.Refusal(index, {}, ev, rule, NOW, 30 * DAY) then
				P.Index.Add(index, ledger, ev, rule, NS.Ruleset, 8 * DAY, nothing)
			end
		end
		for i = #given, 1, -1 do NS.Ledger:Append(given[i], NOW) end
		local db = NS.Config:Char()
		eq(#ledger, #db.ledger)
		for i, ev in ipairs(db.ledger) do deepEq({ ledger[i].id, ledger[i].pp, ledger[i].why }, { ev.id, ev.pp, ev.why }, "event " .. i) end
		NS.Ledger:Compact(NOW + 31 * DAY)
		truthy(next(db.compact) ~= nil)
		local compact = {}
		ledger = P.Compaction.Move(ledger, compact, NOW + 31 * DAY, NS.Ledger, nothing)
		deepEq(compact, db.compact)
		deepEq(P.Compaction.List(compact), NS.Ledger:Aggregates())
		deepEq(P.Index.Build(ledger, compact, NS.Ruleset), (P.Index.Recount(ledger, compact, NS.Ruleset, 8 * DAY)))
		local function go() return false end
		deepEq(P.Digest.Of(ledger, compact, { days = {} }, 7, go), NS.Ledger:Digest())
		local data = { ledger = ledger, compact = compact, points = NS.Ledger:Points(), peak = NS.Ledger:Peak() }
		local before = NS.Values.Copy(data)
		local trust = { Level = function() return 1 end, IsCorroborated = NS.Attestation.IsCorroborated,
			CountsCompacted = function() return true end }
		local summary = P.Digest.Summary(data, trust, { PIECE = 7, RECENT = 40, CONFIRMED = 100 }, go)
		deepEq(summary.points, data.points)
		deepEq(summary.rules, NS.Ledger:Summary().rules)
		deepEq(data, before)
	end)

	it("the summary: who is confirmed has the full trust and names, and no line has more verified points than points", function()
		local Digest = pure().Digest
		local data = { points = { DEL = 90 }, peak = {}, ledger = { event(1, NOW, "DEL_BOSS", "a", { pp = 10, tl = 2, w = { "x" } }),
			event(2, NOW, "DEL_BOSS", "b", { pp = 10, tl = 3, w = { "x" } }), event(3, NOW, "DEL_BOSS", "c", { pp = 10, tl = 3 }) },
			compact = { ["DEL_BOSS:d"] = { n = 2, pp = 30, pv = 50 }, ["DEL_RUN:e"] = { n = 1, pp = 30, pv = 5 } } }
		local trust = { Level = function(ev) return ev.tl end, IsCorroborated = function() return false end,
			CountsCompacted = function() return true end }
		local out = Digest.Summary(data, trust, { PIECE = 100, RECENT = 40, CONFIRMED = 100 }, nothing)
		eq(#out.confirmed, 1)
		eq(out.confirmed[1], data.ledger[2])
		deepEq(out.rules, { DEL_BOSS = { n = 5, pp = 60, pv = 60 }, DEL_RUN = { n = 1, pp = 30, pv = 5 } })
		eq(out.verified.DEL, 65)
		trust.CountsCompacted = function() return false end
		out = Digest.Summary(data, trust, { PIECE = 100, RECENT = 40, CONFIRMED = 100 }, nothing)
		eq(out.verified.DEL, 30, "without what is in compact (plan E)")
		deepEq(out.rules, { DEL_BOSS = { n = 5, pp = 60, pv = 30 }, DEL_RUN = { n = 1, pp = 30, pv = 0 } })
	end)

	it("a summary read by a listener of the new event, before its points, is not the one that stays", function()
		local L, early = NS.Ledger, nil
		NS.Bus:On("LEDGER_APPENDED", function() early = L:Summary().points.DEL end)
		assert(L:Record("DEL_BOSS", "enc:1", { l = 60 }))
		eq(early, 0)
		truthy(L:Points().DEL > 0)
		eq(L:Summary().points.DEL, L:Points().DEL)
	end)

	it("an event, or a witness, that comes at any pause of the digest and of the summary is in what they answer", function()
		local L = NS.Ledger
		L.PIECE = 3
		local n = 0
		local function add(t)
			n = n + 1
			assert(L:Append(event(n, t, "DEL_BOSS", "enc:" .. n, { c = { l = 60, pl = 60, gmx = 60 } }), NOW))
		end
		for i = 1, 24 do add(NOW - 5 * DAY + math.floor(i / 6) * DAY + i) end
		for i = 1, 7 do NS.Config:Char().compact["DEL_BOSS:old" .. i] = { n = i, pp = i, pv = 0, t1 = 1, t2 = 1 } end
		local function witness()
			local ev = L:Iterate()()
			L:Confirm(ev, "Somebody", ev.tl == 3 and 1 or 3)
		end
		local jobs = { { "Digest", function() add(NOW - 5 * DAY + 100 + n) end }, { "Summary", function() add(NOW - 5 * DAY + 100 + n) end },
			{ "Summary", witness } }
		for _, job in ipairs(jobs) do
			local name, change = job[1], job[2]
			local at, pauses = 0, nil
			repeat   -- the change at the first pause, then at the second, until the work has no pause left for it
				at, pauses = at + 1, 0
				L:Start()
				local got = NS.Values.Copy(L[name](L, function()
					pauses = pauses + 1
					if pauses == at then change() end
				end))
				L:Start()
				deepEq(got, L[name](L), name .. ", a change at the pause " .. at)
			until pauses < at
			truthy(at > 10, name .. " was made in pieces")
		end
	end)

	it("the door is the only one that keeps something: no part reads Config, and the door not as it loads", function()
		for i, part in ipairs(PARTS) do
			local code = Mock.ReadSource(path(part[1])):gsub("%-%-[^\n]*", "")
			if i < #PARTS then falsy(code:find("Config", 1, true), part[1]) end
			falsy(code:find("Config.db", 1, true), part[1])
			for line in code:gmatch("[^\n]+") do
				if line:find("^local") and not line:find("^local function") then falsy(line:find("Config", 1, true) or line:find("charDB()", 1, true), line) end
			end
		end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Another table for the character (Config:SetAsideFormer, SPEC-04 §10.2.1)
---------------------------------------------------------------------------------------------------------------------
describe("the saved table of the character replaced during the session", function()
	local function L() return NS.Ledger end

	-- Everything that the addon shows or tells of the ledger.
	local function picture()
		local events = {}
		for ev in L():Iterate() do events[#events + 1] = ev.id end
		for ev in L():Near(NOW, 10 * DAY) do events[#events + 1] = ev.id end
		return { L():Points(), L():Peak(), { L():GP() }, L():Size(), L():Digest(), NS.Values.Copy(L():Summary()), L():Aggregates(),
			events, L():IsConsumed("PAT_FLIGHT", "node:1"), L():IsConsumed("ADV_QUEST", "qr:5@" .. NOW),
			L():IsConsumed("ADV_QUEST", "qr:5@" .. NOW - 40 * DAY) }
	end

	local function fill(n)
		for i = 1, n do assert(L():Record("DEL_BOSS", "enc:" .. i, { l = 60 })) end
		assert(L():Record("PAT_FLIGHT", "node:1"))
		assert(L():Record("ADV_QUEST", "qr:5@" .. NOW, { l = 60 }))
		assert(L():Record("VAN_DUEL_WIN", "opp:A-TestRealm", { o = "A-TestRealm" }))
	end

	it("is seen at once by every function, and the old one is not written again", function()
		local empty = NS.Config.Copy(NS.Config:Char())
		local nobody = picture()
		fill(5)
		NS.Config:Char().compact["DEL_BOSS:old"] = { n = 1, pp = 60, pv = 0, t1 = NOW - 40 * DAY, t2 = NOW - 40 * DAY }
		L():Start()
		local old, mine = NS.Config:Char(), picture()
		truthy(L():IsRead())
		local saved = NS.Config.Copy(old)
		NS.Config.db.char = empty
		falsy(L():IsRead(), "what was read is of the other table")
		deepEq(picture(), nobody)
		-- the same events again: none is a duplicate, no key is used, and the first duel counts in full
		fill(2)
		eq(#empty.ledger, 5)
		eq(empty.points.VAN, 15)
		eq(empty.points.DEL, 120)
		L():Recompute()
		eq(L():Compact(NOW + 40 * DAY), 5)
		eq(#empty.ledger, 0)
		deepEq(old, saved)
		-- and back: the index of the other one is not mistaken for this one
		NS.Config.db.char = old
		deepEq(picture(), mine)
		eq(select(2, L():Record("DEL_BOSS", "enc:1", { l = 60 })), "DUP")
		deepEq(old, saved)
	end)

	it("while the digest or the summary is made in pieces, the answer is of the one that is there at the end", function()
		local empty = NS.Config.Copy(NS.Config:Char())
		fill(450)
		local old = NS.Config:Char()
		old.compact["DEL_BOSS:old"] = { n = 1, pp = 60, pv = 0, t1 = NOW - 40 * DAY, t2 = NOW - 40 * DAY }
		L():Start()
		local mine = { Digest = L():Digest(), Summary = NS.Values.Copy(L():Summary()) }
		NS.Config.db.char = empty
		fill(3)
		local other = { Digest = L():Digest(), Summary = NS.Values.Copy(L():Summary()) }
		ne(mine.Digest.h, other.Digest.h)
		for _, name in ipairs({ "Digest", "Summary" }) do
			for _, meanwhile in ipairs({ "nothing", "a reading", "an event" }) do
				NS.Config.db.char = old
				L():Start()
				local pauses, kept = 0, NS.Config.Copy(old)
				local got = L()[name](L(), function()
					pauses = pauses + 1
					if pauses ~= 2 then return end
					NS.Config.db.char = NS.Config.Copy(empty)
					if meanwhile == "a reading" then L():Points() L():IsConsumed("PAT_FLIGHT", "node:1") L():Summary()
					elseif meanwhile == "an event" then assert(L():Record("DEL_BOSS", "enc:late", { l = 60 })) end
				end)
				truthy(pauses >= 2, name .. ", " .. meanwhile)
				if meanwhile ~= "an event" then deepEq(got, other[name], name .. ", " .. meanwhile) end
				deepEq(got, L()[name](L()), name .. ", " .. meanwhile .. ": what the next call says")
				deepEq(old, kept)
			end
		end
	end)

	it("and nothing when it is gone", function()
		fill(450)
		L():Start()
		local db = NS.Config.db.char
		isNil(L():Digest(function() NS.Config.db.char = nil end))
		NS.Config.db.char = db
		isNil(L():Summary(function() NS.Config.db.char = nil end))
		NS.Config.db.char = db
		notNil(L():Digest())
	end)

	it("the compaction that was waiting works on the new one", function()
		local empty = NS.Config.Copy(NS.Config:Char())
		fill(1)
		local old = NS.Config:Char()
		NS.Config.db.char = empty
		assert(L():Append(event(1, NOW, "DEL_BOSS", "a", { c = { l = 60, pl = 60, gmx = 60 } }), NOW))
		Mock.StepClock(31 * DAY)
		L():ScheduleCompaction()
		Mock.Advance(11)
		eq(#empty.ledger, 0)
		eq(#old.ledger, 4)
	end)
end)
