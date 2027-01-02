-- The ledger, its compaction: which events are old enough to become one line for each subject in `compact`, and what those
-- lines say (SPEC-04 §10.3). Pure (see Events.lua). Lua 5.1.
--
-- compact = { ["ruleId:subject"] = { n = events, pp, pv = the PP of trust level 2 or more, t1, t2 = first and last time } }.
-- `limits` has HORIZON, KEEP and MAX_EVENTS, as ns.Ledger.
local _, ns = ...
local Compaction = {}
ns.LedgerCompaction, ns.modules = Compaction, ns.modules or {}
ns.modules.LedgerCompaction = Compaction

local type, pairs, ipairs, mathFloor, tsort = type, pairs, ipairs, math.floor, table.sort
local finite = ns.Values.Finite
local Events, CATEGORIES = ns.LedgerEvents, ns.Ladder.CATEGORIES
local categoryOf, dayOf = Events.CategoryOf, Events.DayOf

-- The key of an event in compact: all the repeats of a subject share one.
local function keyOf(ev)
	local _, what = Events.RepeatOf(ev.k)
	return Events.Key(ev.r, what or ev.k)
end

-- The rule of a key of compact, nil when it is not a text.
local function ruleOf(key) return type(key) == "string" and key:match("^([^:]+)") or nil end
Compaction.RuleOf = ruleOf

-- Whether there is something to move now.
function Compaction.IsDue(ledger, now, limits)
	local oldest
	for _, ev in ipairs(ledger) do
		if ev.src ~= "SIM" then oldest = ev break end
	end
	if not oldest then return false end
	return oldest.t < now - limits.HORIZON or (#ledger > limits.MAX_EVENTS and oldest.t < now - limits.KEEP)
end

-- Moves into compact the events older than HORIZON and, while more than MAX_EVENTS remain, the oldest ones, never
-- those of the last KEEP. SIM events are never compacted (Ledger:ClearSim must find them, Q22). Each moved event adds
-- n = 1, its pp, its pp to pv when tl >= 2, and widens t1 / t2 of its "ruleId:subject"; the turn-ins of a repeatable quest
-- share the one of the quest ("ADV_QUEST:qr:812"). The totals do not change.
-- It writes in `compact` and not in the sorted `ledger`: it returns the events that stay, in a new list, and how many went.
-- touched(UTC day) is called for each one that went.
function Compaction.Move(ledger, compact, now, limits, touched)
	local old, recent = now - limits.HORIZON, now - limits.KEEP
	local excess = #ledger - limits.MAX_EVENTS
	local kept, moved = {}, 0
	for _, ev in ipairs(ledger) do
		local move = ev.src ~= "SIM" and (ev.t < old or (excess > 0 and ev.t < recent))
		if move then
			local key = keyOf(ev)
			local agg = compact[key]
			if type(agg) ~= "table" then
				agg = { n = 0, pp = 0, pv = 0, t1 = ev.t, t2 = ev.t }
				compact[key] = agg
			end
			local pp = finite(ev.pp) and ev.pp or 0
			agg.n = agg.n + 1
			agg.pp = agg.pp + pp
			if (ev.tl or 1) >= 2 then agg.pv = (agg.pv or 0) + pp end
			if not finite(agg.t1) or ev.t < agg.t1 then agg.t1 = ev.t end
			if not finite(agg.t2) or ev.t > agg.t2 then agg.t2 = ev.t end
			moved = moved + 1
			excess = excess - 1
			touched(dayOf(ev))
		else
			kept[#kept + 1] = ev
		end
	end
	return kept, moved
end

-- The newest compacted time (the watermark), from compact's t2; nil when nothing was compacted.
function Compaction.Watermark(compact)
	local w
	for _, agg in pairs(compact) do
		if type(agg) == "table" and finite(agg.t2) and (not w or agg.t2 > w) then w = agg.t2 end
	end
	return w
end

-- Up to this time the events keep the pp they have: their windows may have lost events to the compaction.
function Compaction.FrozenUntil(watermark, keep) return watermark and (watermark + keep) or nil end

-- The PP of compact per category.
function Compaction.Totals(compact)
	local totals = {}
	for _, cat in ipairs(CATEGORIES) do totals[cat] = 0 end
	for key, agg in pairs(compact) do
		local cat = categoryOf(ruleOf(key))
		if cat and type(agg) == "table" and finite(agg.pp) and agg.pp > 0 then
			totals[cat] = totals[cat] + mathFloor(agg.pp)
		end
	end
	return totals
end

-- The lines of compact, in key order: { ruleId, cat, n, pp, t1, t2 } (a copy). One with values that are not numbers, or of
-- an unknown category, is left out.
function Compaction.List(compact)
	local keys, out = {}, {}
	for key in pairs(compact) do
		if type(key) == "string" then keys[#keys + 1] = key end
	end
	tsort(keys)
	for _, key in ipairs(keys) do
		local agg, ruleId = compact[key], ruleOf(key)
		local cat = categoryOf(ruleId)
		if cat and type(agg) == "table" and finite(agg.n) and finite(agg.pp) and finite(agg.t2) then
			out[#out + 1] = { ruleId = ruleId, cat = cat, n = agg.n, pp = agg.pp, t1 = agg.t1, t2 = agg.t2 }
		end
	end
	return out
end
