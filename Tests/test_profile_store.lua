-- Domain/Profiles/ (M4.4): the merge (SPEC-06 §12.4), the plausibility checks (SPEC-05 §11.5), the size and the
-- eviction (SPEC-04 §10.3). The names of the cases are the ones of the specification. G17 is in test_router.lua.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local DAY = 86400
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local JAINA, THRALL, UTHER, VARIAN = "Jaina-Stormrage-Forever", "Thrall-Stormrage-Forever", "Uther-Stormrage-Forever",
	"Varian-Stormrage-Forever"

local function config(features)
	return function(M)
		M.features = { network = true, delver = false, adventurer = false, pathfinder = false, artisan = false,
			backfill = false, ui = false, celebrations = false }
		for name, on in pairs(features or {}) do M.features[name] = on end
		M.SetServerTime(NOW)
		M.player.realm, M.player.surname = "", "Ashgrove"
	end
end

local function me() return NS.Config:MyCharKey() end
local function store() return NS.ProfileStore end
local function lines() return AzerothPrestigeDB.profiles or {} end
local function minutes(t) return math.floor((t - 1767225600) / 60) end
local function refused(why) return store().Stats().refused[why] or 0 end

-- The points of every category: 0, but those given.
local function points(given)
	local pts = {}
	for _, cat in ipairs(CATS) do pts[cat] = given and given[cat] or 0 end
	return pts
end

-- The head of an honest player with these points, `days` old at the time `at`. `more` changes its fields.
local digest = 0
local function head(key, given, at, more)
	at = at or NOW
	local pts = points(given)
	digest = digest + 1
	local h = { key = key, v = minutes(at), rv = 1, cr = NOW - 20 * DAY, pts = pts, peak = {}, fc = 0, vr = 50, vrc = points(),
		cls = 8, race = 25, lvl = 60, fac = "H", gld = "Dawn", fl = 2, av = { 0, 4, 0 }, dn = 3,
		dh = ("%016x"):format(digest), sections = {} }
	for _, cat in ipairs(CATS) do h.peak[cat] = NS.Ladder.StepOf(pts[cat]) end
	h.gp = NS.Scoring.GlobalPrestige(pts)
	h.peak.GP = NS.Ladder.StepOf(h.gp, true)
	for name, value in pairs(more or {}) do h[name] = value end
	return h
end

-- The beacon the same player sends.
local function beacon(h, more)
	local b = { v = h.v, rv = h.rv, gp = h.gp, peak = h.peak, fc = h.fc, vr = h.vr, h = NS.Codec.HeadHash(h), fl = h.fl,
		av = h.av }
	for name, value in pairs(more or {}) do b[name] = value end
	return b
end

local function takes(what, h, at) deepEq({ store()[what](store(), h.key, h, at or NOW) }, { true }) end
local function why(key) return store():Get(key or JAINA).why end
local function clean(key, label)
	local p = store():Get(key or JAINA)
	falsy(p.flagged, label)
	isNil(p.why, label)
end

describe("the merge", function()
	before_boot(config())

	it("merge: first hand, higher v, replaces", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		local newer = head(JAINA, { DEL = 900 }, NOW + 600)
		takes("Head", newer, NOW + 600)
		local p = store():Get(JAINA)
		eq(p.v, newer.v)
		eq(p.head.pts.DEL, 900)
		eq(p.gp, 900)
		eq(p.src, 1)
		falsy(p.stale)
		falsy(p.flagged)
		eq(store():Count(), 1)
	end)

	it("merge: first hand, same v and hash, touches seen only", function()
		local h = head(JAINA, { DEL = 500 })
		takes("Head", h)
		local line = lines()[JAINA]
		for _, what in ipairs({ "Head", "Beacon" }) do
			deepEq({ store()[what](store(), JAINA, what == "Head" and h or beacon(h), NOW + 60) }, { true })
			eq(lines()[JAINA], line, "within the hour the line stays")
		end
		store():Beacon(JAINA, beacon(h), NOW + 3600)
		eq(store():Get(JAINA).seen, NOW + 3600)
		local later = lines()[JAINA]
		eq(later:sub(1, 1) .. later:sub(8), line:sub(1, 1) .. line:sub(8), "nothing else changed")
	end)

	it("merge: first hand, same v, other hash, last one wins", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		takes("Head", head(JAINA, { DEL = 510 }))
		eq(store():Get(JAINA).head.pts.DEL, 510)
		eq(store().Stats().rewritten, 1)
		local b = beacon(head(JAINA, { DEL = 520 }))
		deepEq({ store():Beacon(JAINA, b, NOW) }, { true })
		local p = store():Get(JAINA)
		eq(p.gp, 520)
		eq(p.head.pts.DEL, 510)
		truthy(p.stale)
		eq(store().Stats().rewritten, 2)
	end)

	it("merge: first hand, lower v, ignored", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		local line = lines()[JAINA]
		local late = head(JAINA, { DEL = 400 }, NOW - 600)
		deepEq({ store():Head(JAINA, late, NOW + 7200) }, { false, "OLD" })
		deepEq({ store():Beacon(JAINA, beacon(late), NOW + 7200) }, { false, "OLD" })
		eq(lines()[JAINA], line)
		eq(refused("OLD"), 2)
	end)

	it("merge: beacon newer than the head", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		local newest = head(JAINA, { DEL = 900 }, NOW + 1200)
		store():Beacon(JAINA, beacon(newest), NOW + 1200)
		local p = store():Get(JAINA)
		eq(p.gp, 900, "the badge is the new one")
		eq(p.head.pts.DEL, 500, "the head is the one of before")
		truthy(p.stale)
		-- an answer that was on its way: newer than the head, older than the beacon
		takes("Head", head(JAINA, { DEL = 700 }, NOW + 600), NOW + 1210)
		p = store():Get(JAINA)
		eq(p.gp, 900)
		eq(p.head.pts.DEL, 700)
		truthy(p.stale)
		takes("Head", newest, NOW + 1220)
		falsy(store():Get(JAINA).stale)
		clean()
	end)

	it("a beacon alone is a profile without a head", function()
		store():Beacon(JAINA, beacon(head(JAINA, { DEL = 500 })), NOW)
		local p = store():Get(JAINA)
		eq(p.key, JAINA)
		eq(p.gp, 500)
		isNil(p.head)
		truthy(p.stale)
		clean()
	end)

	it("merge: first hand beats second hand of any v", function()
		local lie = head(JAINA, { DEL = 300000 }, NOW + DAY, { cr = NOW - 50 * DAY })
		deepEq({ store():Relay(JAINA, lie, THRALL, NOW) }, { true })
		eq(store():Get(JAINA).src, 3)
		local truth = head(JAINA, { DEL = 500 }, NOW)
		takes("Head", truth)
		local p = store():Get(JAINA)
		eq(p.src, 1)
		eq(p.v, truth.v)
		eq(p.gp, 500)
		clean(JAINA, "and it is not compared with what the relay said")
		-- the same with a beacon: the head of the relay does not stay under the name of the owner
		deepEq({ store():Relay(UTHER, head(UTHER, { DEL = 300000 }, NOW + DAY, { cr = NOW - 50 * DAY }), THRALL, NOW) }, { true })
		store():Beacon(UTHER, beacon(head(UTHER, { DEL = 500 })), NOW)
		p = store():Get(UTHER)
		eq(p.src, 1)
		eq(p.gp, 500)
		isNil(p.head)
	end)

	it("merge: second hand under a first hand, ignored", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		local line = lines()[JAINA]
		for _, at in ipairs({ NOW - 600, NOW, NOW + 600 }) do
			deepEq({ store():Relay(JAINA, head(JAINA, { DEL = 900 }, at), THRALL, NOW) }, { false, "FIRST" })
		end
		eq(lines()[JAINA], line)
	end)

	it("merge: one relay gives src 3", function()
		deepEq({ store():Relay(JAINA, head(JAINA, { DEL = 500 }), THRALL, NOW) }, { true })
		local p = store():Get(JAINA)
		eq(p.src, 3)
		eq(p.seen, 0, "its owner was not heard")
		eq(p.head.pts.DEL, 500)
		falsy(p.stale)
	end)

	it("merge: two distinct relays give src 2", function()
		local h = head(JAINA, { DEL = 500 })
		store():Relay(JAINA, h, THRALL, NOW)
		deepEq({ store():Relay(JAINA, h, UTHER, NOW) }, { true })
		eq(store():Get(JAINA).src, 2)
		-- a newer version starts again from one
		store():Relay(JAINA, head(JAINA, { DEL = 600 }, NOW + 600), UTHER, NOW + 600)
		eq(store():Get(JAINA).src, 3)
	end)

	it("merge: the same relay twice stays src 3", function()
		local h = head(JAINA, { DEL = 500 })
		store():Relay(JAINA, h, THRALL, NOW)
		store():Relay(JAINA, h, THRALL, NOW + 60)
		eq(store():Get(JAINA).src, 3)
		deepEq({ store():Relay(JAINA, h, JAINA, NOW) }, { false, "RELAY" }, "nor its owner")
		deepEq({ store():Relay(JAINA, h, me(), NOW) }, { false, "RELAY" }, "nor we")
		deepEq({ store():Relay(JAINA, h, "Thrall", NOW) }, { false, "RELAY" }, "nor who has no key")
		eq(store():Get(JAINA).src, 3)
		-- after a reload nobody knows who told it: two more are needed
		Mock.Reload()
		store():Relay(JAINA, h, UTHER, NOW)
		eq(store():Get(JAINA).src, 3)
		store():Relay(JAINA, h, VARIAN, NOW)
		eq(store():Get(JAINA).src, 2)
	end)

	it("merge: relays that disagree stay src 3", function()
		store():Relay(JAINA, head(JAINA, { DEL = 500 }), THRALL, NOW)
		deepEq({ store():Relay(JAINA, head(JAINA, { DEL = 900 }), UTHER, NOW) }, { false, "DISAGREE" })
		local p = store():Get(JAINA)
		eq(p.src, 3)
		eq(p.head.pts.DEL, 500, "the first stays")
	end)

	it("merge: second hand never lowers", function()
		store():Relay(JAINA, head(JAINA, { DEL = 500, ART = 800 }), THRALL, NOW)
		local line = lines()[JAINA]
		local after = NOW + 600
		deepEq({ store():Relay(JAINA, head(JAINA, { DEL = 400, ART = 5000 }, after), UTHER, after) }, { false, "LOWER" }, "points")
		local peaks = head(JAINA, { DEL = 500, ART = 5000 }, after)
		peaks.peak.DEL = peaks.peak.DEL - 1
		deepEq({ store():Relay(JAINA, peaks, UTHER, after) }, { false, "LOWER" }, "a peak")
		deepEq({ store():Relay(JAINA, head(JAINA, { DEL = 500, ART = 800 }, after, { gp = 1299 }), UTHER, after) },
			{ false, "LOWER" }, "the Global")
		deepEq({ store():Relay(JAINA, head(JAINA, { DEL = 9000 }, NOW - 600), UTHER, after) }, { false, "OLD" })
		eq(lines()[JAINA], line)
	end)

	it("merge: lower points, same start, flagged", function()
		takes("Head", head(JAINA, { DEL = 90000 }))
		takes("Head", head(JAINA, { DEL = 60000 }, NOW + 600), NOW + 600)
		local p = store():Get(JAINA)
		eq(p.gp, 60000 * 21 / 20, "it is taken all the same")
		truthy(p.flagged)
		eq(p.why, 4)
		eq(p.markedUntil, NOW + 600 + 7 * DAY)
	end)

	it("merge: lower points, new start, accepted", function()
		takes("Head", head(JAINA, { DEL = 90000 }))
		takes("Head", head(JAINA, { DEL = 100 }, NOW + 600, { cr = NOW }), NOW + 600)
		eq(store():Get(JAINA).gp, 100)
		clean()
	end)

	it("merge: my own characters are never written", function()
		AzerothPrestigeDB.myChars["Old-Ashgrove-Forever"] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false, renamedTo = me() }
		for _, key in ipairs({ me(), "Old-Ashgrove-Forever" }) do
			local h = head(key, { DEL = 500 })
			deepEq({ store():Head(key, h, NOW) }, { false, "MINE" })
			deepEq({ store():Beacon(key, beacon(h), NOW) }, { false, "MINE" })
			deepEq({ store():Detail(key, h, NOW) }, { false, "MINE" })
			deepEq({ store():Relay(key, h, THRALL, NOW) }, { false, "MINE" })
			isNil(store():Get(key))
		end
		isNil(AzerothPrestigeDB.profiles)
		-- one that became ours after it was heard
		takes("Head", head(JAINA, { DEL = 500 }))
		takes("Head", head(THRALL, { DEL = 500 }))
		AzerothPrestigeDB.myChars[JAINA] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false }
		NS.Bus:Emit("CHARACTER_REGISTERED", JAINA)
		isNil(lines()[JAINA])
		eq(store():Count(), 1)
		-- and one that somebody wrote in the file
		lines()[me()] = lines()[THRALL]
		Mock.Reload()
		isNil(lines()[me()])
		eq(store():Count(), 1)
	end)

	it("merge: unknown ruleset, stored unchecked", function()
		-- the friend with another version of the addon: other points, other ladder
		takes("Head", head(JAINA, { VAN = 900000 }, NOW, { rv = 9, gp = 5, cr = NOW }))
		clean()
		eq(store():Get(JAINA).rv, 9)
		-- what does not need the ruleset is checked
		takes("Head", head(THRALL, { VAN = 90000 }, NOW, { rv = 9, fl = 6 }))
		eq(why(THRALL), 7)
		takes("Head", head(JAINA, { VAN = 90000 }, NOW + 600, { rv = 9, cr = NOW }), NOW + 600)
		eq(why(), 4)
	end)

	it("merge: no sections, the head stays", function()
		local h = head(JAINA, { DEL = 500 })
		h.sections = { S = { { r = "DEL_BOSS", n = 5, pp = 500, pv = 0 } } }
		takes("Head", h)
		takes("Detail", h)
		local p = store():Get(JAINA)
		deepEq(p.sections, h.sections)
		eq(p.sectionsV, h.v)
		h.sections = {}
		takes("Head", h)
		takes("Detail", h)
		p = store():Get(JAINA)
		isNil(p.sections)
		eq(p.head.pts.DEL, 500)
		-- the detail is not saved
		h.sections = { S = { { r = "DEL_BOSS", n = 5, pp = 500, pv = 0 } } }
		takes("Detail", h)
		notNil(store():Get(JAINA).sections)
		Mock.Reload()
		p = store():Get(JAINA)
		isNil(p.sections)
		eq(p.head.pts.DEL, 500)
	end)

	it("takes the sections of the stored head only, and keeps those of the last twenty profiles", function()
		local h = head(JAINA, { DEL = 500 })
		h.sections = { S = { { r = "DEL_BOSS", n = 5, pp = 500, pv = 0 } } }
		deepEq({ store():Detail(JAINA, h, NOW) }, { false, "HEAD" }, "no head")
		takes("Head", h)
		local other = head(JAINA, { DEL = 510 })
		deepEq({ store():Detail(JAINA, other, NOW) }, { false, "HEAD" }, "another head")
		takes("Detail", h)
		for i = 1, 19 do
			local o = head(("P%s-Row-Forever"):format(string.char(96 + i)), { DEL = 500 })
			o.sections = h.sections
			takes("Head", o)
			takes("Detail", o)
		end
		notNil(store():Get(JAINA).sections)   -- opened again: another one is the oldest now
		local o = head("Last-Row-Forever", { DEL = 500 })
		o.sections = h.sections
		takes("Head", o)
		takes("Detail", o)
		notNil(store():Get(JAINA).sections)
		isNil(store():Get("Pa-Row-Forever").sections)
		notNil(store():Get("Pb-Row-Forever").sections)
	end)

	it("gives copies, and refuses what is not a key, a time or a field", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		local p = store():Get(JAINA)
		p.head.pts.DEL, p.peak.GP, p.gp = 9, 9, 9
		p = store():Get(JAINA)
		eq(p.head.pts.DEL, 500)
		eq(p.gp, 500)
		for _, key in ipairs({ "", "Jaina", 7, false, {}, "Jaina|cff-Stormrage-Forever", ("J"):rep(80) .. "-A-Forever" }) do
			deepEq({ store():Beacon(key, beacon(head(JAINA)), NOW) }, { false, "KEY" })
			isNil(store():Get(key))
		end
		deepEq({ store():Beacon(Mock.Secret(JAINA), beacon(head(JAINA)), NOW) }, { false, "KEY" })
		isNil(store():Get(Mock.Secret(JAINA)))
		isNil(store():Get(nil))
		for _, now in ipairs({ "x", -1, 0 / 0, math.huge, 64 ^ 6 }) do
			deepEq({ store():Head(JAINA, head(JAINA), now) }, { false, "TIME" })
		end
		deepEq({ store():Head(JAINA, head(JAINA, nil, NOW + 3 * DAY), NOW) }, { false, "TIME" })
		deepEq({ store():Head(JAINA, head(THRALL), NOW) }, { false, "KEY" })
		deepEq({ store():Head(JAINA, head(JAINA, nil, NOW, { lvl = -1 }), NOW) }, { false, "DATA" })
		deepEq({ store():Head(JAINA, nil, NOW) }, { false, "DATA" })
		eq(store():Count(), 1)
	end)
end)

describe("the checks", function()
	before_boot(config())

	it("check: global not from the points", function()
		takes("Head", head(JAINA, { DEL = 90000 }))
		clean()
		takes("Head", head(THRALL, { DEL = 90000 }, NOW, { gp = 94501 }))
		eq(why(THRALL), 1)
	end)

	it("check: a peak above the points", function()
		local h = head(JAINA, { DEL = 9000 })
		h.peak.DEL = h.peak.DEL + 1
		takes("Head", h)
		eq(why(), 2)
		h = head(THRALL, { DEL = 9000 })
		h.peak.GP = h.peak.GP + 1
		takes("Head", h)
		eq(why(THRALL), 2)
		-- a beacon has no start: only what no honest player can have
		local b = beacon(head(UTHER, { DEL = 9000 }))
		b.peak.GP = b.peak.GP + 13
		store():Beacon(UTHER, b, NOW)
		clean(UTHER)
		b.peak.GP, b.v = b.peak.GP + 1, b.v + 1
		store():Beacon(UTHER, b, NOW)
		eq(why(UTHER), 2)
	end)

	it("check: a character of the old ladder passes", function()
		-- The worst that the ladder of v0.1.0 can leave: every category between the two thresholds of Silver IV (6 850 then,
		-- 7 270 now), so the variety bonus of then is gone (SPEC-02 §6.4).
		local given = {}
		for _, cat in ipairs(CATS) do given[cat] = 6850 end
		local h = head(JAINA, given, NOW, { cr = NOW - 32 * DAY })   -- 2026-11-30
		for _, cat in ipairs(CATS) do h.peak[cat] = h.peak[cat] + 1 end
		h.peak.GP = h.peak.GP + 13
		takes("Head", h)
		clean()
		store():Beacon(THRALL, beacon(h), NOW)
		clean(THRALL, "its beacon alone")
		h.cr, h.key = NOW - 31 * DAY, UTHER   -- 2026-12-01
		takes("Head", h)
		eq(why(UTHER), 2)
	end)

	it("check: too many points for its age", function()
		takes("Head", head(JAINA, { DEL = 20000 }, NOW, { cr = NOW }))
		clean(JAINA, "the first day counts whole")
		takes("Head", head(THRALL, { DEL = 20001 }, NOW, { cr = NOW }))
		eq(why(THRALL), 3)
		takes("Head", head(UTHER, { ADV = 220000, ART = 120000, PAT = 100000 }, NOW, { cr = NOW }))
		clean(UTHER, "a new installation that imports an old character")
		takes("Head", head(VARIAN, { DEL = 40000 }, NOW, { cr = NOW - DAY }))
		clean(VARIAN)
	end)

	it("check: a jump between versions", function()
		takes("Head", head(JAINA, { DEL = 1000 }))
		takes("Head", head(JAINA, { DEL = 21001 }, NOW + 3600), NOW + 3600)
		eq(why(), 5)
		takes("Head", head(THRALL, { DEL = 1000 }))
		takes("Head", head(THRALL, { DEL = 41000 }, NOW + DAY), NOW + DAY)
		clean(THRALL)
	end)

	it("check: points grew, same digest", function()
		local h = head(JAINA, { DEL = 1000 })
		takes("Head", h)
		takes("Head", head(JAINA, { DEL = 1100 }, NOW + 600, { dh = h.dh }), NOW + 600)
		eq(why(), 6)
		-- a level, a guild, a peak: the same events
		h = head(THRALL, { DEL = 1000 })
		takes("Head", h)
		takes("Head", head(THRALL, { DEL = 1000 }, NOW + 600, { dh = h.dh, gld = "" }), NOW + 600)
		clean(THRALL)
	end)

	it("check: points the ledger does not hold", function()   -- A6
		takes("Head", head(JAINA, { DEL = 1000 }, NOW, { fl = 2 + 4 }))
		eq(why(), 7)
		store():Beacon(THRALL, beacon(head(THRALL, { DEL = 1000 }, NOW, { fl = 4 })), NOW)
		eq(why(THRALL), 7)
		-- a new beacon does not take away what the head says, the new head does
		local good = head(JAINA, { DEL = 1000 }, NOW + 600)
		store():Beacon(JAINA, beacon(good), NOW + 600)
		eq(why(), 7)
		takes("Head", good, NOW + 610)
		clean()
	end)

	local function detailed(key, pts, sections, at, more)
		local h = head(key, pts, at, more)
		h.sections = sections
		takes("Head", h, at)
		takes("Detail", h, at)
		return h
	end

	it("check: counters that do not add up", function()   -- A6
		detailed(JAINA, { DEL = 9000 }, { S = { { r = "DEL_BOSS", n = 90, pp = 8500, pv = 100 } } })
		clean(JAINA, "500 may be missing")
		detailed(THRALL, { DEL = 9000 }, { S = { { r = "DEL_BOSS", n = 90, pp = 8499, pv = 100 } } })
		eq(why(THRALL), 8)
		detailed(UTHER, { DEL = 90000 }, { S = { { r = "DEL_BOSS", n = 90, pp = 89100, pv = 100 } } })
		clean(UTHER, "or one in a hundred")
		detailed(VARIAN, { DEL = 9000 }, { S = { { r = "DEL_BOSS", n = 90, pp = 9000, pv = 9001 } } })
		eq(why(VARIAN), 8)
		-- the mark stays while the profile is the same, also in a new session; a new version is judged anew
		Mock.Reload()
		eq(why(THRALL), 8)
		store():Beacon(THRALL, beacon(head(THRALL, { DEL = 9100 }, NOW + 600)), NOW + 600)
		eq(why(THRALL), 8, "the beacon says nothing of the counters")
		takes("Head", head(THRALL, { DEL = 9100 }, NOW + 1200), NOW + 1200)
		clean(THRALL)
	end)

	it("a mark of the sections stays until the head changes, whatever a beacon says", function()
		local bad = { S = { { r = "DEL_BOSS", n = 1, pp = 1, pv = 0 } } }
		local h = detailed(JAINA, { DEL = 9000 }, bad)
		eq(why(), 8)
		local b = beacon(h, { v = h.v + 1, fl = 4, h = 1 })
		store():Beacon(JAINA, b, NOW)
		eq(why(), 8)
		store():Beacon(JAINA, beacon(h, { v = h.v + 2 }), NOW)
		eq(why(), 8, "a clean beacon after a bad one")
		takes("Head", h)
		eq(why(), 8, "the same head again")
		-- and when the beacon failed first
		h = head(THRALL, { DEL = 9000 })
		h.sections = bad
		takes("Head", h)
		store():Beacon(THRALL, beacon(h, { v = h.v + 1, fl = 4, h = 1 }), NOW)
		takes("Detail", h)
		store():Beacon(THRALL, beacon(h, { v = h.v + 2 }), NOW)
		eq(why(THRALL), 8)
	end)

	it("check: more flight paths than there are", function()
		local function paths(n) return { S = { { r = "PAT_FLIGHT", n = n, pp = n * 60, pv = 0 } } } end
		detailed(JAINA, { PAT = 18000 }, paths(300))
		clean()
		detailed(THRALL, { PAT = 18060 }, paths(301))
		eq(why(THRALL), 9)
		-- quests can be repeated: more of them with the days
		local function quests(n) return { S = { { r = "ADV_QUEST", n = n, pp = 200000, pv = 0 },
			{ r = "ADV_QUEST_ELITE", n = 1000, pp = 1000, pv = 0 } } } end
		detailed(UTHER, { ADV = 200000 }, quests(11000 + 21 * 200))
		clean(UTHER)
		detailed(VARIAN, { ADV = 200000 }, quests(11001 + 21 * 200))
		eq(why(VARIAN), 9)
	end)

	it("check: a full-point event in a boosted group", function()   -- A19
		local function event(pl, gmx, pp)
			return { S = { { r = "DEL_BOSS", n = 9, pp = 900, pv = 0 } }, E = { { s = 1, dy = 400, pp = pp or 100, pl = pl, gmx = gmx, tl = 1 } } }
		end
		for i, case in ipairs({ { 30, 40, 10 }, { 30, 39 }, { 30, 4095, 10 }, { 30, 0 }, { 0, 60 }, { 51, 4095 }, { 50, 60, 10 },
			{ 30, 40, nil, 0 } }) do
			local key = ("B%s-Row-Forever"):format(string.char(96 + i))
			detailed(key, { DEL = 900 }, event(case[1], case[2], case[4]))
			eq(why(key), case[3], ("%d in a group of %d"):format(case[1], case[2]))
		end
	end)

	it("keeps a mark of C4, C5 and C6 for seven days, whatever comes next", function()
		takes("Head", head(JAINA, { DEL = 90000 }))
		takes("Head", head(JAINA, { DEL = 60000 }, NOW + 60), NOW + 60)
		takes("Head", head(JAINA, { DEL = 60100 }, NOW + 120), NOW + 120)
		eq(why(), 4, "sent twice")
		Mock.SetServerTime(NOW + 60 + 7 * DAY - 1)
		eq(why(), 4)
		Mock.SetServerTime(NOW + 60 + 7 * DAY)
		clean(JAINA, "seven days after")
	end)

	it("keeps its numbers in one place, and the ruleset fits in the section S", function()
		eq(NS.ProfileStore.LIMITS.OLD_LADDER, 1796083200)
		truthy(#NS.Ruleset.RuleIds(1) <= 64)
		local known = {}
		for _, id in ipairs(NS.Ruleset.RuleIds(1)) do known[id] = true end
		for _, total in ipairs(NS.ProfileStore.LIMITS.TOTALS) do
			for _, id in ipairs(total.rules) do truthy(known[id], id) end
		end
		for _, id in ipairs(NS.Ruleset.RuleIds(1)) do notNil(points()[id:sub(1, 3)], id .. " starts with its category") end
	end)
end)

describe("an honest player is not flagged", function()
	before_boot(config())

	it("a new character, from nothing", function()
		takes("Head", head(JAINA, {}, NOW, { cr = NOW + 3000, lvl = 1, dn = 0 }))
		clean()
		takes("Head", head(JAINA, { ADV = 150 }, NOW + 3600, { cr = NOW + 3000 }), NOW + 3600)
		clean()
	end)

	it("an import that comes late", function()
		takes("Head", head(JAINA, { ART = 300 }))
		takes("Head", head(JAINA, { ART = 100300 }, NOW + 600), NOW + 600)
		clean()
	end)

	it("a second login on the same day, also within a minute", function()
		local h = head(JAINA, { DEL = 3000 })
		takes("Head", h)
		takes("Head", head(JAINA, { DEL = 9000 }, NOW + 60), NOW + 60)
		takes("Head", head(JAINA, { DEL = 9900 }, NOW + 120, { v = h.v + 2 }), NOW + 61)
		clean()
	end)

	it("a new installation and a second computer, with another start, also an older one", function()
		takes("Head", head(JAINA, { DEL = 90000 }))
		takes("Head", head(JAINA, { ADV = 150000 }, NOW + 600, { cr = NOW + 300 }), NOW + 600)
		clean()
		takes("Head", head(JAINA, { DEL = 90000 }, NOW + 1200, { cr = NOW - 20 * DAY }), NOW + 1200)
		clean()
	end)

	it("a client that crashed and lost the session", function()
		takes("Head", head(JAINA, { DEL = 30000, ADV = 150000 }))
		local back = head(JAINA, { DEL = 24000, ADV = 2000 }, NOW + 600)
		truthy(back.peak.ADV < store():Get(JAINA).peak.ADV, "its rank is lower too")
		takes("Head", back, NOW + 600)
		clean()
		-- a rank that falls while the points stay is no crash
		local h = head(THRALL, { DEL = 9000 })
		takes("Head", h)
		h.v = h.v + 1
		h.peak.DEL = h.peak.DEL - 1
		takes("Head", h)
		eq(why(THRALL), 4)
	end)

	it("a new ruleset that counts the same events in another way", function()
		local h = head(JAINA, { DEL = 90000 }, NOW, { rv = 9 })
		takes("Head", h)
		takes("Head", head(JAINA, { DEL = 30000 }, NOW + 600, { dh = h.dh }), NOW + 600)
		clean()
		takes("Head", head(JAINA, { DEL = 90000 }, NOW + 1200, { rv = 9, dh = h.dh }), NOW + 1200)
		clean()
	end)
end)

describe("the saved data", function()
	before_boot(config())

	it("is one line of text for each profile, as SPEC-04 says", function()
		local h = head(JAINA, { DEL = 500 })
		takes("Head", h)
		local line = lines()[JAINA]
		local Codec = NS.Codec
		eq(line, "1" .. Codec.WriteNumber(NOW, 6) .. "1" .. "0" .. "0" .. "000000" .. Codec.WriteFields("HEL", beacon(h))
			.. Codec.WriteNumber(#line - 60, 2) .. Codec.WriteFields("PRF", h))
		eq(#Codec.WriteFields("HEL", beacon(h)), 42)
		local long = head(("Ä"):rep(12) .. "-" .. ("B"):rep(31) .. "-Forever", { DEL = 500 }, NOW, { gld = ("G"):rep(96) })
		eq(#long.key, 64)
		takes("Head", long)
		eq(#lines()[long.key], 348, "the longest")
		eq(store():Get(long.key).gp, 500)
		-- a beacon alone
		store():Beacon(THRALL, beacon(h), NOW)
		eq(#lines()[THRALL], 60)
		Mock.Relog()
		eq(store():Count(), 3)
		eq(store():Get(JAINA).head.pts.DEL, 500)
	end)

	it("keeps what a later version added to a line", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		lines()[JAINA] = lines()[JAINA] .. "X003abc"
		eq(store():Get(JAINA).head.pts.DEL, 500)
		store():Beacon(JAINA, beacon(head(JAINA, { DEL = 600 }, NOW + 600)), NOW + 600)
		eq(lines()[JAINA]:sub(-7), "X003abc")
		takes("Head", head(JAINA, { DEL = 700 }, NOW + 1200), NOW + 1200)
		eq(lines()[JAINA]:sub(-7), "X003abc")
		store():Beacon(THRALL, beacon(head(THRALL, { DEL = 600 })), NOW)
		lines()[THRALL] = lines()[THRALL] .. "X003abc"
		truthy(store():Get(THRALL).stale, "without a head it is no head")
		isNil(store():Get(THRALL).head)
	end)

	it("drops a line that cannot be read, without an error", function()
		takes("Head", head(JAINA, { DEL = 500 }))
		local good = lines()[JAINA]
		local future = NS.Codec.WriteNumber(minutes(NOW + 10 * DAY), 4)
		local bad = { "", "1", "2" .. good:sub(2), good:sub(1, 59), good:sub(1, -2), good:sub(1, 7) .. "0" .. good:sub(9),
			good:sub(1, 7) .. "4" .. good:sub(9), good:sub(1, 2) .. "|" .. good:sub(4), good:sub(1, 16) .. future .. good:sub(21),
			good:gsub("Jaina", "Xaina"), good:sub(1, 30) .. "__" .. good:sub(33), ("x"):rep(400), 7, true, {}, { 1 } }
		local before = NS.Log.Counts()
		for i, line in ipairs(bad) do
			lines()[JAINA] = line
			isNil(store():Get(JAINA), "line " .. i)
			isNil(lines()[JAINA], "line " .. i .. " is gone")
			lines()[JAINA] = line
			deepEq({ store():Beacon(JAINA, beacon(head(JAINA, { DEL = 500 })), NOW) }, { true }, "line " .. i)
			eq(store():Get(JAINA).gp, 500)
		end
		eq(store().Stats().unreadable, 2 * #bad)
		deepEq(NS.Log.Counts(), before, "nothing in the log")
		-- every shorter piece of a good line, and every byte changed
		for n = 0, #good - 1 do
			lines()[JAINA] = good:sub(1, n)
			store():Get(JAINA)
		end
		for n = 1, #good do
			lines()[JAINA] = good:sub(1, n - 1) .. "\1" .. good:sub(n + 1)
			isNil(store():Get(JAINA))
		end
		lines()[JAINA] = good
		eq(store():Get(JAINA).gp, 500)
	end)

	describe("of another shape", function()
		before_boot(function(M)
			config()(M)
			M.SetSavedVariables({ AzerothPrestigeDB = { schema = 2, myChars = {}, settings = {}, profiles = "edited" } })
		end)
		it("is dropped, and the store starts empty", function()
			eq(store():Count(), 0)
			isNil(store():Get(JAINA))
			takes("Head", head(JAINA, { DEL = 500 }))
			eq(store():Count(), 1)
		end)
	end)

	describe("of a newer version", function()
		before_boot(function(M)
			config()(M)
			M.SetSavedVariables({ AzerothPrestigeDB = { schema = 99, myChars = {}, settings = {}, profiles = { [THRALL] = "9x" } } })
		end)
		it("is not touched", function()
			truthy(NS.Config:IsReadOnly("account"))
			store():Head(JAINA, head(JAINA, { DEL = 500 }), NOW)
			isNil(store():Get(THRALL))
			deepEq(AzerothPrestigeDB.profiles, { [THRALL] = "9x" })
		end)
	end)

	it("keeps few profiles read", function()
		for i = 1, 150 do
			local key = ("C%s%s-Row-Forever"):format(string.char(97 + i % 26), string.char(97 + math.floor(i / 26)))
			takes("Head", head(key, { DEL = i }))
			eq(store():Get(key).gp, i)
			eq(store():Get(key).gp, i)
		end
		local reads, readFields = 0, NS.Codec.ReadFields
		NS.Codec.ReadFields = function(...) reads = reads + 1 return readFields(...) end
		for i = 150, 121, -1 do
			store():Get(("C%s%s-Row-Forever"):format(string.char(97 + i % 26), string.char(97 + math.floor(i / 26))))
		end
		eq(reads, 0, "the last ones are at hand")
		store():Get("Cba-Row-Forever")
		eq(reads, 2, "an old one is read again")
		NS.Codec.ReadFields = readFields
	end)
end)

describe("with the switch off", function()
	before_boot(config({ network = false }))

	it("nothing is stored, listened to or timed, and the saved data does not change", function()
		falsy(NS.Features.On("network"))
		local before, timers = NS.Config.Copy(AzerothPrestigeDB), Mock.PendingTimers()
		local h = head(JAINA, { DEL = 500 })
		for _, what in ipairs({ "Head", "Beacon", "Detail" }) do
			deepEq({ store()[what](store(), JAINA, h, NOW) }, { false, "OFF" })
		end
		deepEq({ store():Relay(JAINA, h, THRALL, NOW) }, { false, "OFF" })
		isNil(store():Get(JAINA))
		eq(store():Count(), 0)
		falsy(store():Evict(NOW))
		deepEq(Mock.PendingTimers(), timers)
		deepEq(AzerothPrestigeDB, before)
		isNil(AzerothPrestigeDB.profiles)
		deepEq(store():DebugLines(), { "off" })
	end)

	it("profiles saved before stay as they are", function()
		AzerothPrestigeDB.profiles = { [JAINA] = "1x" }
		Mock.Relog()
		isNil(store():Get(JAINA))
		deepEq(AzerothPrestigeDB.profiles, { [JAINA] = "1x" })
	end)
end)

describe("PROFILE_CHANGED", function()
	before_boot(config())

	it("comes when something changed, at most once a second for each profile", function()
		local heard = {}
		NS.Bus:On("PROFILE_CHANGED", function(key) heard[#heard + 1] = key end)
		local h = head(JAINA, { DEL = 500 })
		takes("Head", h)
		deepEq(heard, { JAINA })
		store():Beacon(JAINA, beacon(h), NOW + 7200)
		for i = 1, 5 do store():Beacon(JAINA, beacon(head(JAINA, { DEL = 500 + i }, NOW + 60 * i)), NOW + 60 * i) end
		takes("Head", head(THRALL, { DEL = 500 }))
		deepEq(heard, { JAINA, THRALL })
		Mock.Advance(0.5)
		eq(#heard, 2)
		Mock.Advance(2)
		deepEq(heard, { JAINA, THRALL, JAINA })
		Mock.Advance(3)
		eq(#heard, 3)
		store():Beacon(JAINA, beacon(head(JAINA, { DEL = 900 }, NOW + 900)), NOW + 900)
		eq(#heard, 4)
		Mock.Advance(3)
		falsy(NS.Timers:Waiting("profiles.changed"), "no timer without a reason")
		store():Head(JAINA, head(JAINA, { DEL = 1 }, NOW - 900), NOW + 900)
		eq(#heard, 4, "nor for what is refused")
	end)
end)

describe("the report", function()
	before_boot(config())

	it("has numbers and no name", function()
		takes("Head", head(JAINA, { DEL = 90000 }))
		takes("Head", head(JAINA, { DEL = 50000 }, NOW + 60), NOW + 60)
		takes("Head", head(THRALL, { DEL = 90000 }, NOW, { gp = 1 }))
		store():Relay(UTHER, head(UTHER, { DEL = 5 }), VARIAN, NOW)
		store():Beacon(VARIAN, beacon(head(VARIAN, { DEL = 5 })), NOW)
		store():Beacon(me(), beacon(head(me(), { DEL = 5 })), NOW)
		local text = table.concat(store():DebugLines(), "\n")
		contains(text, "4: 3 first hand, 0 from two relays, 1 from one; 1 without a head")
		contains(text, "flagged: C1 1, C4 1")
		contains(text, "refused: MINE 1")
		for _, name in ipairs({ "Jaina", "Thrall", "Uther", "Varian", "Ashgrove", "Stormrage", "Dawn" }) do
			falsy(text:find(name, 1, true), name)
		end
	end)

	it("the module knows nothing of the messages", function()
		for _, part in ipairs({ "Plausibility", "Line", "Eviction", "ProfileStore" }) do
			local source = Mock.ReadSource("AzerothPrestige/Domain/Profiles/" .. part .. ".lua"):gsub("%-%-[^\n]*", "")
			for _, name in ipairs({ "ns.Net", "ns.Router", "ns.Discovery", "ns.Sync", "ns.Comm", "Codec.Encode", "Codec.Decode" }) do
				falsy(source:find(name, 1, true), part .. " " .. name)
			end
		end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The size
---------------------------------------------------------------------------------------------------------------------
-- A key for a number: letters only, as the names of the game are.
local function name(i)
	local t = {}
	for p = 4, 1, -1 do
		t[p] = string.char(97 + i % 26)
		i = math.floor(i / 26)
	end
	return "R" .. table.concat(t) .. "-Stormrage-Forever"
end

-- Fills the saved table quickly, without the checks: `of(i)` gives seen, points (false: a beacon alone), src and chk.
local function fill(from, to, of)
	local Codec, profiles = NS.Codec, AzerothPrestigeDB.profiles or {}
	for i = from, to do
		local seen, pts, src, chk = of(i)
		local key = name(i)
		local h = head(key, type(pts) == "table" and pts or { DEL = pts or 0 }, NOW)
		local text = pts and Codec.WriteFields("PRF", h) or ""
		profiles[key] = "1" .. Codec.WriteNumber(seen, 6) .. (src or 1) .. (chk or 0) .. "0000000"
			.. Codec.WriteFields("HEL", beacon(h)) .. Codec.WriteNumber(#text, 2) .. text
	end
	AzerothPrestigeDB.profiles = profiles
end

-- Runs until the eviction is over, and gives its numbers.
local function evicted()
	for _ = 1, 2000 do
		local eviction = store().Stats().eviction
		if eviction and eviction.removed then return eviction end
		Mock.Advance(0.02, 0.02)
	end
	error("the eviction did not end")
end

-- The same rules with small numbers: 30 profiles start it, 20 stay, 2 tops of each list.
local function small()
	local S = store()
	S.TARGET, S.TRIGGER, S.CEILING, S.TOPS = 20, 30, 40, 2
end

local function left(from, to)
	local there = {}
	for i = from, to do
		if lines()[name(i)] then there[#there + 1] = i end
	end
	return there
end

describe("the eviction", function()
	before_boot(config())

	it("E1: takes the groups in their order, and in each who was heard longest ago", function()
		-- 1-6 protected by the last seven days, 7-12 others, 13-18 flagged or from one relay, 19-24 a beacon alone; the
		-- groups that go first were heard last
		local function of(i)
			if i <= 6 then return NOW - DAY + i, { DEL = 0 } end
			if i <= 12 then return NOW - 100 * DAY + i, { DEL = 0 } end
			if i <= 18 then return NOW - 50 * DAY + i, { DEL = 0 }, i % 2 == 0 and 3 or 1, i % 2 == 0 and 0 or 8 end
			return NOW - 20 * DAY + i, false
		end
		-- how many stay: the groups that stay whole, and the last heard of the one that is cut
		for _, case in ipairs({ { 20, 18, 23, 24 }, { 15, 12, 16, 18 }, { 9, 6, 10, 12 }, { 3, 0, 4, 6 } }) do
			AzerothPrestigeDB.profiles = nil
			fill(1, 24, of)
			Mock.Reload()
			small()
			store().TARGET = case[1]
			truthy(store():Evict(NOW))
			local eviction = evicted()
			eq(eviction.left, case[1])
			eq(store():Count(), case[1])
			local want = {}
			for i = 1, 24 do
				if i <= case[2] or i >= case[3] and i <= case[4] then want[#want + 1] = i end
			end
			deepEq(left(1, 24), want, "down to " .. case[1])
		end
	end)

	it("E2: the first of a category, heard a year ago, stays", function()
		fill(1, 31, function(i)
			if i == 5 then return NOW - 365 * DAY, { STE = 9000 } end
			if i == 6 then return NOW - 365 * DAY, { STE = 8000 } end
			if i == 7 then return NOW - 365 * DAY, { STE = 7000 } end
			if i == 8 or i == 9 then return NOW - 300 * DAY, { VAN = 50000 } end
			return NOW - 100 * DAY + i, { DEL = 0 }
		end)
		Mock.Reload()
		small()
		store():Evict(NOW)
		evicted()
		deepEq(left(5, 9), { 5, 6, 8, 9 })
		eq(store():Count(), 20)
	end)

	it("E3: a guild member and a friend with a beacon alone stay", function()
		Mock.player.guild = "Dawn"
		Mock.social.guild = { "Somebody-Ashgrove", (name(3):gsub("%-Forever", "")), "Nobody", "" }
		Mock.social.friends = { (name(4):gsub("%-Stormrage%-Forever", " Stormrage")), "Jaina" }
		Mock.social.late = 12
		fill(1, 31, function(i)
			if i == 3 or i == 4 or i == 5 then return NOW - 365 * DAY, false end
			return NOW - 100 * DAY + i, { DEL = 0 }
		end)
		Mock.Reload()
		small()
		store():Evict(NOW)
		Mock.Advance(5)
		isNil(store().Stats().eviction.removed, "it waits for the list of the guild")
		contains(store():DebugLines()[6], "running or waiting")
		falsy(evicted().missing)
		deepEq(left(3, 5), { 3, 4 })
		eq(store():Count(), 20)
	end)

	it("goes on without the list of a guild that never comes", function()
		Mock.player.guild, Mock.social.late = "Dawn", 1e9
		fill(1, 31, function(i) return NOW - 100 * DAY + i, { DEL = 0 } end)
		Mock.Reload()
		small()
		store():Evict(NOW)
		truthy(evicted().missing)
		eq(Mock.social.asked, 3)
		eq(store():Count(), 20)
		contains(store():DebugLines()[6], "11 out, 20 left, without the list of the guild")
	end)

	it("E4: all heard in the last seven days: the oldest that nothing else protects go", function()
		fill(1, 31, function(i) return NOW - DAY + i, { DEL = i <= 2 and 9000 or 0 } end)
		Mock.Reload()
		small()
		store():Evict(NOW)
		evicted()
		local want = { 1, 2 }
		for i = 14, 31 do want[#want + 1] = i end
		deepEq(left(1, 31), want)
	end)

	it("E5: a flagged profile with enormous points takes no place among the first", function()
		fill(1, 31, function(i)
			if i <= 3 then return NOW - 365 * DAY, { DEL = 900000 }, i == 3 and 3 or 1, i == 3 and 0 or 1 end
			if i <= 5 then return NOW - 365 * DAY, { DEL = 100 } end
			return NOW - 100 * DAY + i, { DEL = 0 }
		end)
		Mock.Reload()
		small()
		store():Evict(NOW)
		evicted()
		deepEq(left(1, 5), { 4, 5 })
	end)

	it("starts above the trigger and some time after the login, and a full store takes no new profile", function()
		fill(1, 30, function(i) return NOW - 100 * DAY + i, { DEL = 0 } end)
		Mock.Reload()
		small()
		takes("Head", head(name(1), { DEL = 5 }))
		isNil(store().Stats().eviction, "30 are not too many")
		Mock.SetCombat(true)
		for i = 31, 40 do takes("Head", head(name(i), { DEL = 5 })) end
		Mock.Advance(5)
		eq(store():Count(), 40, "not in combat")
		deepEq({ store():Head(name(41), head(name(41), { DEL = 5 }), NOW) }, { false, "FULL" })
		deepEq({ store():Beacon(name(41), beacon(head(name(41), { DEL = 5 })), NOW) }, { false, "FULL" })
		deepEq({ store():Relay(name(41), head(name(41), { DEL = 5 }), THRALL, NOW) }, { false, "FULL" })
		takes("Head", head(name(40), { DEL = 6 }, NOW + 60), NOW + 60)
		Mock.SetCombat(false)
		evicted()
		eq(store():Count(), 20)
		takes("Head", head(name(41), { DEL = 5 }))
		eq(store():Count(), 21)
	end)

	it("does not take out who was heard while it was running", function()
		Mock.player.guild, Mock.social.late = "Dawn", 5
		fill(1, 31, function(i) return NOW - 100 * DAY + i, { DEL = 0 } end)
		Mock.Reload()
		small()
		store():Evict(NOW)
		store():Beacon(name(1), beacon(head(name(1), { DEL = 9 }, NOW + 60)), NOW + 60)
		evicted()
		notNil(store():Get(name(1)))
	end)

	it("takes out the lines that cannot be read first", function()
		fill(1, 31, function(i) return NOW - DAY + i, { DEL = 0 } end)
		for i = 1, 6 do lines()[name(i)] = "edited" end
		lines()[name(7)] = lines()[name(7)]:sub(1, 7) .. "9" .. lines()[name(7)]:sub(9)
		lines()[name(8)] = lines()[name(8)]:sub(1, 8) .. "B" .. lines()[name(8)]:sub(10)
		lines()[7], lines()["Jaina"] = lines()[name(9)], lines()[name(9)]
		lines()[name(10)] = "1" .. NS.Codec.WriteNumber(NOW + 900 * DAY, 6) .. lines()[name(10)]:sub(8)
		Mock.Reload()
		small()
		store():Evict(NOW)
		evicted()
		local want = {}
		for i = 12, 31 do want[#want + 1] = i end
		deepEq(left(1, 31), want, "and one heard in the future was not heard")
		isNil(lines()[7])
		eq(store():Count(), 20)
	end)
end)

describe("with all the profiles there can be", function()
	before_boot(config())

	it("E1, E6: 20 201 full profiles fit in the memory, go down to 19 000, and no frame waits", function()
		-- The longest line there is: a key of 64 bytes and a guild of 96
		local function key(i) return name(i):gsub("%-Stormrage", "-" .. ("S"):rep(50)) end
		local Codec = NS.Codec
		local h = head(key(1), { DEL = 0 }, NOW, { gld = ("G"):rep(96) })
		eq(#h.key, 64)
		local text, flat = Codec.WriteFields("PRF", h), Codec.WriteFields("HEL", beacon(h))
		-- seen and DEL change, and the key: the rest of the line is the same
		local function line(i, seen, pp)
			local pts = text:sub(1, 2) .. key(i) .. text:sub(67, 78) .. "00000" .. Codec.WriteNumber(pp, 5) .. text:sub(89)
			return "1" .. Codec.WriteNumber(seen, 6) .. "100000000" .. flat .. Codec.WriteNumber(#pts, 2) .. pts
		end
		collectgarbage("collect") collectgarbage("collect")
		local empty = collectgarbage("count")
		local profiles = {}
		for i = 1, 20200 do
			-- 300 of an old time, then everybody in the last days; the last ones have the points
			profiles[key(i)] = line(i, i <= 300 and NOW - 50 * DAY + i or NOW - 2 * DAY + i, i > 19000 and i or 0)
		end
		AzerothPrestigeDB.profiles = profiles
		profiles = nil
		eq(#AzerothPrestigeDB.profiles[key(5)], 348)
		collectgarbage("collect") collectgarbage("collect")
		local full = collectgarbage("count") - empty
		T.log(("%d profiles of 348 bytes: %.1f MB"):format(20200, full / 1024))
		truthy(full < 15 * 1024, "the budget of SPEC-01 §17")

		Mock.Reload()   -- they are counted at the login
		eq(store():Count(), 20200)
		eq(store():Get(key(20200)).head.pts.DEL, 20200)
		-- A clock that goes on with the work: each number read from a line takes a hundredth of a millisecond.
		local reads, number, clock = 0, NS.Codec.ReadNumber, debugprofilestop
		NS.Codec.ReadNumber = function(...)
			reads = reads + 1
			return number(...)
		end
		local all = 0
		debugprofilestop = function() return clock() + (all + reads) * 0.01 end
		collectgarbage("collect") collectgarbage("collect")
		local before, most, more, frames = collectgarbage("count"), 0, 0, 0
		takes("Head", head(key(20201), { DEL = 5 }))   -- one too many
		local eviction
		repeat
			most, all, reads = math.max(most, reads), all + reads, 0
			frames = frames + 1
			if frames % 100 == 0 then
				collectgarbage("collect")
				more = math.max(more, collectgarbage("count") - before)
			end
			Mock.Advance(0.02, 0.02)
			eviction = store().Stats().eviction
		until eviction.removed or frames == 20000
		debugprofilestop, NS.Codec.ReadNumber = clock, number
		eq(eviction.removed, 1201)
		eq(eviction.left, 19000)
		eq(store():Count(), 19000)
		isNil(lines()[key(300)])
		isNil(lines()[key(1201)])
		notNil(lines()[key(1202)])
		notNil(lines()[key(20201)])
		T.log(("the eviction: %.1f MB more, %d frames, at most %.2f ms in one"):format(more / 1024, frames, most * 0.01))
		truthy(most * 0.01 < 4 + 25 * 16 * 0.01 + 0.01, "4 ms and one unit of work at most")
		truthy(frames > 1000)
		truthy(full + more < 15 * 1024, "the budget holds while it runs too")
	end)
end)
