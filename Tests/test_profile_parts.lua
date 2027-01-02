-- What ns.ProfileStore is from outside, written down before the file was cut in parts (step S.8,
-- docs/roadmap/S-code-structure.md), and the numbers of its size that only a full store shows.
local NOW, DAY = 1798761600, 86400   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }

local FUNCTIONS = "Beacon Count DebugLines Detail Evict Get Head Relay Shown Start State Stats"
local VALUES = { TARGET = 19000, TRIGGER = 20200, CEILING = 22000, TOPS = 1000, RECENT = 7 * DAY, LOGIN_WAIT = 30, EVICT_AGAIN = 60,
	ROSTER_TRIES = 3, ROSTER_WAIT = 10, SEEN_STEP = 3600, OPENED = 50, DETAILS = 20, QUIET = 1 }
local LIMITS = { DAY_PP = 20000, IMPORT = { ADV = 200000, ART = 100000, PAT = 80000 }, OLD_LADDER = 1796083200, OLD_STEPS = 1,
	OLD_GLOBAL_STEPS = 13, MARK = 7 * DAY, SUM_PP = 500, SUM_SHARE = 0.01, TOTALS = {
		{ rules = { "PAT_FLIGHT" }, most = 300 }, { rules = { "PAT_AREA" }, most = 3000 }, { rules = { "PAT_ZONE_FULL" }, most = 150 },
		{ rules = { "PAT_CONTINENT" }, most = 10 }, { rules = { "ADV_QUEST", "ADV_QUEST_ELITE" }, most = 12000, daily = 200 },
		{ rules = { "ART_RECIPE", "ART_RECIPE_RARE" }, most = 6000 }, { rules = { "DEL_FIRST_KILL" }, most = 1000 } } }

local function config(M)
	M.features = { network = true, delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false, ui = false,
		celebrations = false }
	M.SetServerTime(NOW)
	M.player.realm, M.player.surname = "", "Ashgrove"
end

local function store() return NS.ProfileStore end
local function lines() return AzerothPrestigeDB.profiles end
local function name(i)
	local t = {}
	for p = 4, 1, -1 do
		t[p] = string.char(97 + i % 26)
		i = math.floor(i / 26)
	end
	return "R" .. table.concat(t) .. "-Stormrage-Forever"
end

-- The head an honest player would send, and the beacon that goes with it.
local function head(key, given, more)
	local zero, pts, peak = {}, {}, {}
	for _, cat in ipairs(CATS) do
		zero[cat], pts[cat] = 0, given and given[cat] or 0
		peak[cat] = NS.Ladder.StepOf(pts[cat])
	end
	local gp = NS.Scoring.GlobalPrestige(pts)
	peak.GP = NS.Ladder.StepOf(gp, true)
	local h = { key = key, v = math.floor((NOW - 1767225600) / 60), rv = 1, cr = NOW - 20 * DAY, pts = pts, peak = peak, gp = gp,
		fc = 0, vr = 50, vrc = zero, cls = 8, race = 25, lvl = 60, fac = "H", gld = "Dawn", fl = 2, av = { 0, 4, 0 }, dn = 3,
		dh = "0123456789abcdef", sections = {} }
	for field, value in pairs(more or {}) do h[field] = value end
	return h
end
local function beacon(h)
	return { v = h.v, rv = h.rv, gp = h.gp, peak = h.peak, fc = h.fc, vr = h.vr, h = NS.Codec.HeadHash(h), fl = h.fl, av = h.av }
end

-- The saved line of a profile, written here as SPEC-04 §10.2 says.
local function line(h, seen, alone)
	local Codec = NS.Codec
	local text = alone and "" or Codec.WriteFields("PRF", h)
	return "1" .. Codec.WriteNumber(seen, 6) .. "100000000" .. Codec.WriteFields("HEL", beacon(h)) .. Codec.WriteNumber(#text, 2) .. text
end

-- A store with n profiles that are a beacon alone, all with the same one: as the file would have them at the login.
local function crowd(n, seen)
	local same, profiles = line(head(name(1)), seen or NOW - 100 * DAY, true), {}
	for i = 1, n do profiles[name(i)] = same end
	AzerothPrestigeDB.profiles = profiles
	Mock.Reload()
	eq(store():Count(), n)
end

describe("the pace of the evictions (S.8)", function()
	before_boot(config)

	it("EVICT_AGAIN: a minute from the start of one to the start of the next", function()
		store().TARGET, store().TRIGGER = 2, 3
		local function comes(i, at)
			truthy(store():Head(name(i), head(name(i)), at))
			Mock.Advance(1)
			return store().Stats().eviction
		end
		for i = 1, 3 do isNil(comes(i, NOW)) end
		eq(comes(4, NOW).at, NOW)
		eq(store():Count(), 2)
		comes(5, NOW + 59)
		eq(comes(6, NOW + 59).at, NOW)
		eq(store():Count(), 4)
		eq(comes(6, NOW + 60).at, NOW, "the same again writes nothing")
		eq(comes(7, NOW + 60).at, NOW + 60)
		eq(store():Count(), 2)
	end)
end)

describe("the shape of the store of the profiles (S.8)", function()
	before_boot(config)

	it("has the same functions, the same fixed values and the same limits, and nothing else", function()
		local names = {}
		for key, value in pairs(NS.ProfileStore) do
			if type(value) == "function" then names[#names + 1] = key
			else truthy(VALUES[key] ~= nil or key == "LIMITS", "ProfileStore." .. key .. " is not written here") end
		end
		table.sort(names)
		eq(table.concat(names, " "), FUNCTIONS)
		for key, value in pairs(VALUES) do eq(NS.ProfileStore[key], value, key) end
		deepEq(NS.ProfileStore.LIMITS, LIMITS)
		eq(NS.modules.ProfileStore, NS.ProfileStore)
	end)
end)

describe("the size of the store (S.8)", function()
	before_boot(config)

	it("CEILING: the 22 000th profile comes in and the next does not, while a fight keeps the eviction waiting", function()
		crowd(21999)
		Mock.SetCombat(true)
		local function comes(i) return { store():Head(name(i), head(name(i)), NOW) } end
		deepEq(comes(22000), { true })
		deepEq(comes(22001), { false, "FULL" })
		deepEq(comes(5), { true }, "one that is known changes")
		eq(store():Count(), 22000)
	end)

	it("TOPS: the first 1 000 of a category and of the Global stay, whatever their age, and the next goes", function()
		local function last(points)   -- the 1 001 players with these points, heard long ago, and 500 places
			local profiles = {}
			for i = 1, 1001 do profiles[name(i)] = line(head(name(i), points(i)), NOW - 100 * DAY) end
			AzerothPrestigeDB.profiles = profiles
			Mock.Reload()
			store().TARGET = 500
			truthy(store():Evict(NOW))
			for _ = 1, 600 do Mock.Advance(0.02, 0.02) end
			local gone = {}
			for i = 1, 1001 do if not lines()[name(i)] then gone[#gone + 1] = i end end
			return gone
		end
		deepEq(last(function(i) return { STE = i } end), { 1 }, "the same order in the category and in the Global")
		-- 1 to 1 000 are the first of STE. The Global is 1 alone, who has more of something else than all the others together
		deepEq(last(function(i) return i == 1001 and { DEL = 3 } or { DEL = 5 + i, STE = i } end), { 1001 })
	end)

	it("OPENED: the last fifty that were read are at hand, and those of the fifty before", function()
		local profiles = {}
		for i = 1, 101 do profiles[name(i)] = line(head(name(i), { DEL = i }), NOW) end
		AzerothPrestigeDB.profiles = profiles
		Mock.Reload()
		for i = 1, 101 do eq(store():Get(name(i)).gp, i) end
		local reads, readFields = 0, NS.Codec.ReadFields
		NS.Codec.ReadFields = function(...) reads = reads + 1 return readFields(...) end
		for i = 51, 100 do store():Shown(name(i)) end
		store():Shown(name(101))
		eq(reads, 0)
		NS.Codec.ReadFields = readFields
		Mock.Reload()
		for i = 1, 101 do store():Get(name(i)) end
		readFields = NS.Codec.ReadFields
		NS.Codec.ReadFields = function(...) reads = reads + 1 return readFields(...) end
		store():Get(name(50))
		eq(reads, 2, "the one before them is read again: its beacon and its head")
	end)

	it("LOGIN_WAIT: a store that is too large starts to shrink 30 s after the login, and not before", function()
		crowd(19001, NOW - DAY)
		truthy(NS.Timers:Waiting("profiles.login"))
		Mock.Advance(29.9)
		isNil(store().Stats().eviction)
		Mock.Advance(0.2)
		notNil(store().Stats().eviction)
		Mock.Advance(5)
		eq(store():Count(), 19000)
		crowd(19000)
		falsy(NS.Timers:Waiting("profiles.login"), "not one more than there may be")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The pure parts alone
---------------------------------------------------------------------------------------------------------------------
local PARTS = { "Plausibility", "Line", "Eviction" }   -- as they load, before the door
local LUA = { "type", "pairs", "ipairs", "next", "tostring", "tonumber", "string", "table", "math" }
local function path(part) return "AzerothPrestige/Domain/Profiles/" .. part .. ".lua" end

-- The parts, loaded again where there is no game, no clock, no settings, no log and no other part than those they say
-- (PURE of tools/check_layers.py). change(part, source) -> another source for a part.
local function pure(change)
	local world = {}
	for _, global in ipairs(LUA) do world[global] = _G[global] end
	setmetatable(world, {
		__index = function(_, global) error("a pure part reads the global " .. tostring(global), 2) end,
		__newindex = function(_, global) error("a pure part writes the global " .. tostring(global), 2) end,
	})
	local ns = setmetatable({ BoostRule = NS.BoostRule, Codec = NS.Codec, Ladder = NS.Ladder, Scoring = NS.Scoring, modules = {} }, {
		__index = function(_, part) error("a pure part reads ns." .. tostring(part), 2) end,
	})
	for _, part in ipairs(PARTS) do
		local source = Mock.ReadSource(path(part))
		if change then source = change(part, source) or source end
		setfenv(assert(loadstring(source, "@" .. path(part))), world)("AzerothPrestige", ns)
	end
	return rawget(ns, "Plausibility"), rawget(ns, "ProfileLine"), rawget(ns, "ProfileEviction")
end

local RULES = { Get = function(rv) return rv == 1 and {} or nil end }
local ANNA = "Anna-Stormrage-Forever"

-- Calls fn with every subset of three numbers, as { [number] = true }, and the smallest of them (nil for none).
local function subsets(a, b, c, fn)
	for bits = 0, 7 do
		local set, first = {}, nil
		for i, n in ipairs({ a, b, c }) do
			if math.floor(bits / 2 ^ (i - 1)) % 2 == 1 then
				set[n], first = true, first or n
			end
		end
		fn(set, first)
	end
end

describe("what is believed, alone (S.8)", function()
	it("the parts load before the door, each once, and every file of the folder is one of them", function()
		local found = {}
		for _, file in ipairs(Mock.loadedFiles) do found[#found + 1] = file:match("^AzerothPrestige/Domain/Profiles/(%a+)%.lua$") end
		deepEq(found, { "Plausibility", "Line", "Eviction", "ProfileStore" })
		eq(NS.ProfileStore.LIMITS, NS.Plausibility.LIMITS, "one and the same table")
		for _, part in ipairs({ "Plausibility", "ProfileLine", "ProfileEviction" }) do eq(NS.modules[part], NS[part]) end
	end)

	it("the list: each check has its number, what it looks at and its function, in the order of today", function()
		local P = pure()
		local list = {}
		for i, check in ipairs(P.CHECKS) do
			list[i] = check.n .. " " .. check.on .. (check.ruleset and " ruleset" or "")
			eq(type(check.fails), "function")
		end
		deepEq(list, { "1 head ruleset", "2 beacon ruleset", "2 head ruleset", "3 head ruleset", "4 change", "5 change ruleset",
			"6 change", "7 beacon", "7 head", "8 sections ruleset", "9 sections ruleset", "10 sections ruleset" })
		eq(P.LAST, 10)
		for n = 0, 11 do eq(P.IsOfSections(n), n >= 8 and n <= 10, n) end
		deepEq({ P.Lowest(nil, nil), P.Lowest(3, 0), P.Lowest(nil, 8), P.Lowest(7, 2) }, { 0, 3, 8, 2 })
	end)

	it("the head: whatever else fails, the first of C1, C2, C3 and then C7 is the one", function()
		local P = pure()
		subsets(1, 2, 3, function(fails, first)
			local h = head(ANNA, { VAN = fails[3] and 500000 or 100 })
			if fails[2] then h.peak.VAN = h.peak.VAN + 1 end
			if fails[1] then h.gp = h.gp + 1 end
			eq(P.OfHead(h, RULES), first)
			h.fl = 6
			eq(P.OfHead(h, RULES), first or 7)
			h.rv = 2
			eq(P.OfHead(h, RULES), 7, "with a ruleset we do not have only what its own client says")
		end)
		for i, cr in ipairs({ 1796083199, 1796083200 }) do   -- the last second of the old ladder, the first of today's
			local most = i == 1 and { VAN = 1, GP = 13 } or { VAN = 0, GP = 0 }
			for what, steps in pairs(most) do
				local h = head(ANNA, { VAN = 100 }, { cr = cr })
				h.peak[what] = h.peak[what] + steps
				isNil(P.OfHead(h, RULES), what)
				h.peak[what] = h.peak[what] + 1
				eq(P.OfHead(h, RULES), 2, what)
			end
		end
		local hel = beacon(head(ANNA))
		isNil(P.OfBeacon(hel, RULES))
		hel.peak.GP = hel.peak.GP + 13
		isNil(P.OfBeacon(hel, RULES), "it may be of the old ladder")
		hel.peak.GP = hel.peak.GP + 1
		eq(P.OfBeacon(hel, RULES), 2)
		hel.fl = 4
		eq(P.OfBeacon(hel, RULES), 2)
		hel.rv = 2
		eq(P.OfBeacon(hel, RULES), 7)
	end)

	it("the change of a head: the first of C4, C5 and C6, and none with another start or another ruleset", function()
		local P = pure()
		subsets(4, 5, 6, function(fails, first)
			local before = head(ANNA, { VAN = 30000, PAT = 100 })
			local after = head(ANNA, { VAN = fails[4] and 0 or 30000, DEL = fails[5] and 30000 or 0, PAT = 101 },
				{ v = before.v + 1, dn = fails[6] and 3 or 4 })
			eq(P.OfChange(before, after, RULES), first)
			before.cr = before.cr - 1
			isNil(P.OfChange(before, after, RULES))
			before.cr, before.rv = after.cr, 2
			isNil(P.OfChange(before, after, RULES))
			after.rv = 2
			eq(P.OfChange(before, after, RULES), fails[4] and 4 or fails[6] and 6 or nil, "C5 needs the ruleset")
		end)
	end)

	it("the sections: the first of C8, C9 and C10, and none of those that did not come", function()
		local P = pure()
		subsets(8, 9, 10, function(fails, first)
			local data = head(ANNA, { PAT = 100 }, { sections = {
				S = { { r = "PAT_FLIGHT", n = fails[9] and 301 or 300, pp = 100, pv = fails[8] and 101 or 100 } },
				E = { { s = 1, dy = 1, pp = 10, pl = 30, gmx = fails[10] and 40 or 39, tl = 0 } } } })
			eq(P.OfSections(data, RULES), first)
			data.sections.E[1].pp = 0
			eq(P.OfSections(data, RULES), first ~= 10 and first or nil, "an event of no points beside anybody")
			data.sections.E = nil
			eq(P.OfSections(data, RULES), first ~= 10 and first or nil)
			data.sections.S = nil
			isNil(P.OfSections(data, RULES))
		end)
	end)

	it("a new check is one more entry of the list: it is made in its place, and a saved line may say its number", function()
		local P, Line = pure(function(part, source)
			if part ~= "Plausibility" then return nil end
			local changed, n = source:gsub("\n}\n\n%-%- The same checks by what they look at", [[

	{ n = 11, on = "sections", fails = function(data) return data.sections.X ~= nil end },
%0]])
			eq(n, 1)
			return changed
		end)
		eq(P.LAST, 11)
		truthy(P.IsOfSections(11))
		local data = head(ANNA, nil, { rv = 9, sections = { X = {} } })
		eq(P.OfSections(data, RULES), 11)
		local saved = line(head(ANNA), NOW)
		local said = saved:sub(1, 8) .. NS.Codec.WriteNumber(11, 1) .. saved:sub(10)
		eq(Line.Read(ANNA, said, NOW).chk, 11)
		eq(Line.Failed(said, NOW), 11)
		local _, Today = pure()
		isNil(Today.Read(ANNA, said, NOW), "today it is not a number of a check")
		isNil(Today.Glance(said, NOW))
	end)
end)

describe("a saved line, alone (S.8)", function()
	it("is read and written as the same text, with what a later version added", function()
		local _, Line = pure()
		for _, alone in ipairs({ false, true }) do
			local text = line(head(ANNA, { DEL = 1234, STE = 7 }), NOW - 5, alone) .. "more"
			local r = Line.Read(ANNA, text, NOW)
			eq(Line.Write(r), text)
			deepEq({ r.seen, r.src, r.chk, r.old, r.untilTime, r.tail, r.prf ~= nil }, { NOW - 5, 1, 0, 0, 0, "more", not alone })
			eq(Line.New(3, r).tail, "more")
			local seen, src, flagged, points = Line.Glance(text, NOW)
			deepEq({ seen, src, flagged, points ~= nil }, { NOW - 5, 1, false, not alone })
			eq(NS.Codec.ReadNumber(text, Line.AT_GP, Line.DIGITS), r.hel.gp)
			if points then eq(NS.Codec.ReadNumber(text, points + Line.DIGITS, Line.DIGITS), 1234, "the second category is DEL") end
		end
	end)

	it("whatever the file has, nothing raises: every cut, every byte changed, and what is not a text", function()
		local _, Line = pure()
		local text = line(head(ANNA, { DEL = 1234 }), NOW - 5)
		local function try(value)
			local r = Line.Read(ANNA, value, NOW)
			local seen = Line.Glance(value, NOW)
			if r then
				eq(Line.Write(r), value)
				notNil(seen, "what can be read can be glanced at")
				Line.Failed(value, NOW)
			end
			return r ~= nil
		end
		for i = 0, #text - 1 do falsy(try(text:sub(1, i)), i) end
		local read = 0
		for i = 1, #text do
			for _, c in ipairs({ "0", "_", "|", "\0", "\255", " " }) do
				if try(text:sub(1, i - 1) .. c .. text:sub(i + 1)) then read = read + 1 end
			end
		end
		truthy(read > 20, "a number that is another number can be read")
		for _, value in ipairs({ 0, -1, 1 / 0, 0 / 0, true, false, {}, print, "", ("1"):rep(5000), ("_"):rep(60) }) do falsy(try(value)) end
		falsy(Line.Read("Bea-Stormrage-Forever", text, NOW), "the line of somebody else")
		local h = head(ANNA)
		local prf = NS.Codec.WriteFields("PRF", h)
		for more = -1, 1 do
			h.v = h.v + more
			local said = text:sub(1, 16) .. NS.Codec.WriteFields("HEL", beacon(h)) .. NS.Codec.WriteNumber(#prf, 2) .. prf
			eq(Line.Read(ANNA, said, NOW) ~= nil, more >= 0, "a head that is newer than the beacon")
			h.v = h.v - more
		end
	end)

	it("a mark of before counts until its time, and a time that cannot be true is long ago", function()
		local _, Line = pure()
		local r = Line.Read(ANNA, line(head(ANNA), NOW), NOW)
		r.old, r.untilTime, r.chk = 4, NOW + 10, 7
		eq(Line.Failed(Line.Write(r), NOW + 9), 4)
		eq(Line.Failed(Line.Write(r), NOW + 10), 7)
		r.chk = 0
		eq(select(3, Line.Glance(Line.Write(r), NOW + 9)), true)
		eq(select(3, Line.Glance(Line.Write(r), NOW + 10)), false)
		r.seen = NOW + DAY
		eq((Line.Glance(Line.Write(r), NOW)), NOW + DAY)
		r.seen = NOW + DAY + 1
		eq((Line.Glance(Line.Write(r), NOW)), 0)
	end)
end)

describe("who goes, alone (S.8)", function()
	-- The same choice, made here without a heap and in one go.
	local function expected(all, job)
		local gone, left, kept = {}, {}, {}
		for key, p in pairs(all) do
			if p.bad then gone[key] = true else left[#left + 1] = key end
		end
		for c = 1, 9 do
			local list = {}
			for _, key in ipairs(left) do
				local p = all[key]
				if p.score[c] > 0 and p.src ~= 3 and p.chk == 0 and (c == 9 or not p.alone) then list[#list + 1] = key end
			end
			table.sort(list, function(a, b) return all[a].score[c] > all[b].score[c] end)
			for i = 1, math.min(job.tops, #list) do kept[list[i]] = true end
		end
		local may = {}
		for _, key in ipairs(left) do if not kept[key] and not job.companions[key] then may[#may + 1] = key end end
		local function group(p)
			if p.seen > NOW - job.recent then return 4 end
			if p.alone then return 1 end
			return (p.src == 3 or p.chk ~= 0) and 2 or 3
		end
		table.sort(may, function(a, b)
			local one, two = group(all[a]), group(all[b])
			if one ~= two then return one < two end
			return all[a].seen < all[b].seen
		end)
		for i = 1, math.min(#may, math.max(#left - job.target, 0)) do gone[may[i]] = true end
		return gone
	end

	it("takes the same as a sort of them all, in two hundred stores made at random", function()
		local _, Line, Eviction = pure()
		local random = math.random
		local groups = {}
		for round = 1, 200 do
			local all, profiles, job = {}, {}, { now = NOW, target = random(0, 40), tops = random(0, 3), recent = 7 * DAY, companions = {} }
			local count, points = random(0, 60), {}
			for i = 1, 600 do points[i] = i end   -- no two alike: between two alike either may stay
			for i = 600, 2, -1 do
				local j = random(i)
				points[i], points[j] = points[j], points[i]
			end
			for i = 1, count do
				local key, p = name(i), { seen = NOW - i * 60 - random(0, 20) * DAY, src = random(3), chk = random(4) == 1 and 7 or 0,
					alone = random(3) == 1, bad = random(12) == 1, score = {} }
				local pts = {}
				for c, cat in ipairs(CATS) do
					p.score[c] = random(3) == 1 and 0 or points[(i - 1) * 9 + c]
					pts[cat] = p.score[c]
				end
				local h = head(key, pts)
				p.score[9] = random(3) == 1 and 0 or points[i * 9]
				h.gp = p.score[9]
				local r = Line.Read(key, line(h, p.seen, p.alone), NOW)
				r.src, r.chk = p.src, p.chk
				if random(6) == 1 then job.companions[key] = true end
				all[key], profiles[key] = p, p.bad and "1?" or Line.Write(r)
			end
			if random(2) == 1 and count > 0 then   -- a good line under what is not a key
				count = count + 1
				profiles["no key"], all["no key"] = profiles[name(1)], { bad = true }
			end
			local gone, pauses = {}, 0
			job.profiles, job.isKey = profiles, function(key) return key ~= "no key" end
			job.count = function() return count end
			job.remove = function(key)
				isNil(gone[key], "once")
				gone[key], profiles[key], count = true, nil, count - 1
			end
			local wanted = expected(all, job)
			Eviction.Run(job, function() pauses = pauses + 1 end)
			deepEq(gone, wanted, "store " .. round)
			truthy(pauses >= 9, "it pauses after each of the nine lists at least")
			for key in pairs(gone) do if all[key].seen then groups[all[key].alone and 1 or 2] = true end end
		end
		deepEq(groups, { true, true })
	end)

	it("who was heard exactly RECENT seconds ago is not one of the last to go", function()
		local _, Line, Eviction = pure()
		local gone = {}
		Eviction.Run({ now = NOW, target = 1, tops = 0, recent = 7 * DAY, companions = {}, isKey = function() return true end,
			count = function() return 2 end, remove = function(key) gone[#gone + 1] = key end,
			profiles = { [name(1)] = line(head(name(1)), NOW - 7 * DAY, true), [name(2)] = line(head(name(2)), NOW - 8 * DAY) } },
			function() end)
		deepEq(gone, { name(1) }, "a beacon alone goes before who was heard longer ago")
		notNil(Line)
	end)

	it("what changes in a pause counts: who was heard meanwhile stays, and who is gone is not taken out again", function()
		local _, Line, Eviction = pure()
		local profiles, gone = {}, {}
		for i = 1, 75 do profiles[name(i)] = line(head(name(i)), NOW - 100 * DAY + i, true) end
		local pauses, count = 0, 75
		Eviction.Run({ profiles = profiles, now = NOW, target = 65, tops = 10, recent = 7 * DAY, companions = {},
			isKey = function() return true end, count = function() return count end,
			remove = function(key) gone[#gone + 1], profiles[key], count = key, nil, count - 1 end }, function()
			pauses = pauses + 1
			if pauses == 15 then   -- three of the reading, nine of the lists, three of the choice: the ten are chosen
				profiles[name(1)] = line(head(name(1)), NOW, true)
				profiles[name(2)], count = nil, count - 1
			end
		end)
		table.sort(gone)
		local wanted = {}
		for i = 3, 10 do wanted[#wanted + 1] = name(i) end
		deepEq(gone, wanted)
		notNil(profiles[name(1)])
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- What the door gets can be anything
---------------------------------------------------------------------------------------------------------------------
describe("hostile data at the door of the store (S.8)", function()
	before_boot(config)

	it("a field of a wrong type, huge or not a number is refused, without an error and without a change", function()
		local S = store()
		truthy(S:Head(ANNA, head(ANNA, { DEL = 100 }), NOW))
		local before, tried = lines()[ANNA], 0
		local WRONG = { "x", "", true, {}, print, -1, 0.5, 1 / 0, -1 / 0, 0 / 0, 2 ^ 60, "\0|cff", ("x"):rep(9000) }
		for _, kind in ipairs({ "Head", "Beacon", "Detail", "Relay" }) do
			local function give(data)
				if kind == "Relay" then return S:Relay(ANNA, data, name(1), NOW) end
				return S[kind](S, ANNA, data, NOW)
			end
			local function fresh()
				local h = head(ANNA, { DEL = 100 })
				return kind == "Beacon" and beacon(h) or h
			end
			for field in pairs(fresh()) do
				if field ~= "sections" then
					for i, value in ipairs(WRONG) do
						-- a text is right where a text is asked for, and so is a number of a kind
						local data = fresh()
						if type(data[field]) ~= type(value) or type(value) == "number" or i > 11 then
							data[field] = value
							local ok, done = pcall(give, data)
							truthy(ok, kind .. "." .. field .. " " .. tostring(value):sub(1, 20) .. ": " .. tostring(done))
							eq(done, false, kind .. "." .. field .. " " .. tostring(value):sub(1, 20))
							tried = tried + 1
						end
					end
				end
			end
			for _, key in ipairs({ "x", "", 5, true, {}, 0 / 0 }) do falsy(S[kind](S, key, fresh(), NOW), kind) end
			for _, at in ipairs({ "x", -1, 1 / 0, 0 / 0, true, {} }) do
				if kind == "Relay" then falsy(S:Relay(ANNA, fresh(), name(1), at)) else falsy(S[kind](S, ANNA, fresh(), at), kind) end
			end
		end
		truthy(tried > 500, tried)
		eq(lines()[ANNA], before)
		eq(S:Count(), 1)
	end)

	it("a message changed on its way is refused, or is stored and read without an error", function()
		local S, Codec = store(), NS.Codec
		local data = head(ANNA, { DEL = 900, PAT = 100 }, { sections = {
			S = { { r = "DEL_BOSS", n = 9, pp = 900, pv = 0 }, { r = "PAT_FLIGHT", n = 2, pp = 100, pv = 0 } },
			E = { { s = 1, dy = 20800, pp = 100, pl = 30, gmx = 31, tl = 0 } }, K = { { wk = 2980, pp = 400 } },
			A = { "Bea-Stormrage-Forever" } } })
		local text, came, whole = assert(Codec.Encode("PRF", 1, data)), 0, 0
		local body = text:sub(1, -7)
		for i = 7, #body do
			for _, c in ipairs({ "0", "_", "z" }) do
				local other = body:sub(1, i - 1) .. c .. body:sub(i + 1)
				-- who wants to lie writes the right checksum
				local message = Codec.Decode(other .. Codec.WriteNumber(NS.Hash.Fast(other), 6), NOW)
				local key = message and message.data.key
				if key and NS.Config.IsCharKey(key) then
					came = came + 1
					if lines() then lines()[key] = nil end   -- each one as if it was the first of this player
					if S:Head(key, message.data, NOW) and S:Detail(key, message.data, NOW) then whole = whole + 1 end
					S:Get(key)
					S:Shown(key)
					S:State(key)
				end
			end
		end
		S:DebugLines()
		truthy(came > 300 and whole > 100, came .. " came, " .. whole .. " of them whole")
		local accepted = S.Stats().accepted.detail
		eq(S.Stats().unreadable, 0, "what was written can be read")
		eq(accepted, whole)
	end)
end)
