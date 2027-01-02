-- The ledger, what it tells the others: the digest, which says whether two profiles come from the same ledger, and the summary,
-- which says what the points are made of (SPEC-04 §10.8, SPEC-05 §11.2, M4.5). Pure (see Events.lua). Lua 5.1.
--
-- Both read the whole ledger, thousands of events, so they work in pieces: after each one they call `pause`, which may give the
-- frame back to the game and answers true when the ledger has changed meanwhile. Then what was read is worth nothing: they
-- stop and return nil, and who called starts again. SIM events never enter either of them (Q22).
local _, ns = ...
local Digest = {}
ns.LedgerDigest, ns.modules = Digest, ns.modules or {}
ns.modules.LedgerDigest = Digest

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local mathFloor, mathMax, mathMin = math.floor, math.max, math.min
local concat, tsort = table.concat, table.sort
local finite, epoch, copy = ns.Values.Finite, ns.Values.IsEpoch, ns.Values.Copy
local Events, Hash, Ladder, Scoring = ns.LedgerEvents, ns.Hash, ns.Ladder, ns.Scoring
local categoryOf, dayOf, ruleOf = Events.CategoryOf, Events.DayOf, ns.LedgerCompaction.RuleOf
local DAY = Events.DAY

---------------------------------------------------------------------------------------------------------------------
-- The digest
---------------------------------------------------------------------------------------------------------------------
-- Hash.Fast of lines joined by "\n", `piece` lines at a time: add(line), and close() -> { n = lines, b = 8 hex digits }.
local function newBlock(piece)
	local block = { n = 0, parts = {} }
	local function hash()
		if not block.parts[1] then return end
		block.h = Hash.Fast((block.h and "\n" or "") .. concat(block.parts, "\n"), block.h)
		block.parts = {}
	end
	function block.add(line)
		block.n = block.n + 1
		block.parts[#block.parts + 1] = line
		if #block.parts < piece then return false end
		hash()
		return true      -- a piece of work is done
	end
	function block.close()
		hash()
		local h = block.h or 0
		return { n = block.n, b = ("%04x%04x"):format(mathFloor(h / 65536), h % 65536) }
	end
	return block
end

-- The keys of compact, in one go: a table that may get new keys cannot be walked in pieces.
local function keysOf(compact)
	local keys, n = {}, 0
	for key in pairs(compact) do
		n = n + 1
		keys[n] = key
	end
	return keys, n
end

-- The same in order, nil when the ledger changed. In pieces too: one sort of 10 000 texts would be seen.
local function sortedKeysInPieces(compact, piece, pause)
	local keys, count = keysOf(compact)
	local runs = {}
	for first = 1, mathMax(count, 1), piece do
		local run = {}
		for i = first, mathMin(first + piece - 1, count) do run[#run + 1] = keys[i] end
		tsort(run)
		runs[#runs + 1] = run
		if pause() then return nil end
	end
	while #runs > 1 do
		local merged = {}
		for i = 1, #runs, 2 do
			local a, b = runs[i], runs[i + 1]
			if b then
				local out, x, y = {}, 1, 1
				for n = 1, #a + #b do
					if b[y] == nil or (a[x] ~= nil and a[x] < b[y]) then out[n], x = a[x], x + 1
					else out[n], y = b[y], y + 1 end
					if n % piece == 0 and pause() then return nil end
				end
				a = out
			end
			merged[#merged + 1] = a
		end
		runs = merged
	end
	return runs[1]
end

-- The digest { n, h } of the sorted ledger and of compact, nil when the ledger changed meanwhile: n = the events plus the keys
-- of compact; h = Hash.Short (16 hex, nil without the bit library) of one line for each UTC day, "day:events:block", and
-- "c:keys:block" for compact; a block is Hash.Fast of its lines, "id:pp" in (t, id) order and "key:n:pp" in key order.
-- `blocks` = { days = { [UTC day] = block }, aggregates = block } holds those already hashed: what is missing is hashed and put
-- there, also when the work stops half-way. Who changes an event of a day, or compact, takes its block away.
function Digest.Of(ledger, compact, blocks, piece, pause)
	local days, lines, n = blocks.days, {}, 0
	local at = 1
	while ledger[at] do
		local day = dayOf(ledger[at])
		local block = days[day]
		local stop = Events.FirstFrom(ledger, (day + 1) * DAY)
		if not block then
			local new = newBlock(piece)
			for i = at, stop - 1 do
				local ev = ledger[i]
				if ev.src ~= "SIM" and new.add(ev.id .. ":" .. tostring(ev.pp or 0)) and pause() then return nil end
			end
			block = new.close()
			days[day] = block
			if pause() then return nil end
		end
		if block.n > 0 then   -- a day of SIM events alone is not told
			n = n + block.n
			lines[#lines + 1] = ("%d:%d:%s"):format(day, block.n, block.b)
		end
		at = stop
	end
	local block = blocks.aggregates
	if not block then
		local keys = sortedKeysInPieces(compact, piece, pause)
		if not keys then return nil end
		local new = newBlock(piece)
		for _, key in ipairs(keys) do
			local agg = compact[key]
			if new.add(key .. ":" .. tostring(agg.n) .. ":" .. tostring(agg.pp)) and pause() then return nil end
		end
		block = new.close()
		blocks.aggregates = block
	end
	if block.n > 0 then lines[#lines + 1] = ("c:%d:%s"):format(block.n, block.b) end
	local h = Hash.Short(concat(lines, "\n"), 16)
	return { n = n + block.n, h = h }
end

---------------------------------------------------------------------------------------------------------------------
-- The summary
---------------------------------------------------------------------------------------------------------------------
-- The peaks without the SIM events: what they were before the first one (`dev.peak`, absent in the data of an older build), or
-- the steps of `points`, those without them, when those are higher.
function Digest.TruePeaks(points, peak, dev)
	local before = type(dev) == "table" and type(dev.peak) == "table" and dev.peak or {}
	local out = {}
	for _, cat in ipairs(Ladder.CATEGORIES) do out[cat] = Ladder.StepOf(points[cat]) or 1 end
	out.GP = Ladder.StepOf(Scoring.GlobalPrestige(points), true) or 1
	for cat, step in pairs(out) do
		local was = before[cat]
		if epoch(was) and was > step then out[cat] = was end
		-- never above the saved one: nobody can have a rank that they do not see
		if finite(peak[cat]) and out[cat] > peak[cat] then out[cat] = peak[cat] end
	end
	return out
end

-- A saved total as a number to add: a fraction is cut, and anything not above 0 is 0. Not Values.WholeOrNil.
local function floorOrZero(v) return finite(v) and v > 0 and mathFloor(v) or 0 end

-- What Ledger:Summary gives (its fields are written there), nil when the ledger changed meanwhile.
--   data    the character's: ledger, compact, points, peak, dev
--   trust   Level(ev) -> 0..3 and IsCorroborated(ruleId), as ns.Attestation
--   limits  PIECE, RECENT and CONFIRMED, as ns.Ledger
function Digest.Summary(data, trust, limits, pause)
	local out = { rules = {}, covered = {}, verified = {}, weeks = {}, recent = {}, confirmed = {}, points = {} }
	local sim = {}
	for _, cat in ipairs(Ladder.CATEGORIES) do out.covered[cat], out.verified[cat], sim[cat] = 0, 0, 0 end
	local function add(ruleId, cat, n, pp, pv)
		local r = out.rules[ruleId]
		if not r then
			r = { n = 0, pp = 0, pv = 0 }
			out.rules[ruleId] = r
		end
		r.n, r.pp, r.pv = r.n + n, r.pp + pp, r.pv + pv
		out.covered[cat], out.verified[cat] = out.covered[cat] + pp, out.verified[cat] + pv
	end
	local ledger, compact = data.ledger, data.compact
	for i = #ledger, 1, -1 do
		local ev = ledger[i]
		local cat, pp = categoryOf(ev.r), floorOrZero(ev.pp)
		if cat and ev.src == "SIM" then
			sim[cat] = sim[cat] + pp
		elseif cat and pp > 0 then
			local tl = trust.Level(ev)
			add(ev.r, cat, 1, pp, tl >= 2 and pp or 0)
			local c = type(ev.c) == "table" and ev.c or {}
			if ev.src ~= "BF" then
				local week = Events.WeekIndex(epoch(c.dy) and c.dy or dayOf(ev))
				out.weeks[week] = (out.weeks[week] or 0) + pp
			end
			if #out.recent < limits.RECENT then
				out.recent[#out.recent + 1] = { r = ev.r, dy = dayOf(ev), pp = pp, pl = c.pl, gmx = c.gmx, tl = tl }
			end
			if tl == 3 and type(ev.w) == "table" and #out.confirmed < limits.CONFIRMED then
				out.confirmed[#out.confirmed + 1] = ev
			end
		end
		if i % limits.PIECE == 0 and pause() then return nil end
	end
	local keys, n = keysOf(compact)
	if pause() then return nil end
	for i = 1, n do
		local agg, ruleId = compact[keys[i]], ruleOf(keys[i])
		local cat, pp = categoryOf(ruleId), type(agg) == "table" and floorOrZero(agg.pp) or 0
		if cat and pp > 0 then
			add(ruleId, cat, floorOrZero(agg.n), pp, trust.IsCorroborated(ruleId) and pp or mathMin(floorOrZero(agg.pv), pp))
		end
		if i % limits.PIECE == 0 and pause() then return nil end
	end
	for _, cat in ipairs(Ladder.CATEGORIES) do out.points[cat] = mathMax(floorOrZero(data.points[cat]) - sim[cat], 0) end
	out.gp = Scoring.GlobalPrestige(out.points)
	out.simulated = false
	for _, pp in pairs(sim) do out.simulated = out.simulated or pp > 0 end
	out.peak = out.simulated and Digest.TruePeaks(out.points, data.peak, data.dev) or copy(data.peak)
	return out
end
