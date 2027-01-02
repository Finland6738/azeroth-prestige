-- The ledger, its index: what is known of all the events at once, made from the events and compact, kept right as events come,
-- and made again by the full recount (SPEC-04 §10.5, §10.7, §10.8). Pure (see Events.lua). Lua 5.1.
--
-- An index is never saved:
--   ids        the eventIds of the ledger (duplicates are dropped: "DUP")
--   counters   per rule and window: the counted events, the PP counted and the events per subject (Windows.lua)
--   totals     per category, the PP that compact and the ledger give: what a full recount finds
--   repeats    the one-time keys of the turn-ins of repeatable quests that are in the ledger: their subject has the
--              time in it, so they are not saved in oneTime
--   watermark  the time of the newest compacted event: an event at or before it could be a compacted duplicate,
--              so it is refused ("STALE"), and the recount keeps the stored pp of the events up to KEEP after it,
--              whose windows may have lost events to the compaction
--
-- `rules` is the door to the rulesets, as in Windows.lua.
local _, ns = ...
local Index = {}
ns.LedgerIndex, ns.modules = Index, ns.modules or {}
ns.modules.LedgerIndex = Index

local ipairs, mathFloor, mathMin, tinsertAt = ipairs, math.floor, math.min, table.insert
local finite = ns.Values.Finite
local Events, Windows, Compaction = ns.LedgerEvents, ns.LedgerWindows, ns.LedgerCompaction
local keyOf, repeatOf, categoryOf, dayOf = Events.Key, Events.RepeatOf, Events.CategoryOf, Events.DayOf
local before, position = Events.Before, Events.Position
local windowOf, counterOf, score, rescore, put = Windows.KeyOf, Windows.Of, Windows.Score, Windows.Rescore, Windows.Put

-- From the saved data, without scoring (the stored pp and why count as they are). It puts the ledger in order.
function Index.Build(ledger, compact, rules)
	Events.Sort(ledger)
	local ids, counters, totals, repeats = {}, {}, Compaction.Totals(compact), {}
	for _, ev in ipairs(ledger) do
		ids[ev.id] = true
		local rule = rules.Rule(ev.rv, ev.r)
		put(counterOf(counters, windowOf(ev, rule)), ev, ev.pp, ev.why)
		if rule and rule.once and repeatOf(ev.k) then repeats[keyOf(ev.r, ev.k)] = true end
		local cat = rule and rule.cat or categoryOf(ev.r)
		if cat and finite(ev.pp) and ev.pp > 0 then totals[cat] = totals[cat] + mathFloor(ev.pp) end
	end
	return { ids = ids, counters = counters, totals = totals, repeats = repeats, watermark = Compaction.Watermark(compact) }
end

-- The full recount: compact and the ledger, in the order of the list, with the chain of every event and its own rv. The
-- events up to `keep` after the newest compacted one keep their stored pp, and so do those whose ruleset or rule this version
-- does not know; the others get their pp and why again. A duplicate id, or a second event of a consumed one-time key, does
-- not count. `save` says where to write, nil (read-only data) for nowhere:
--   oneTime             gets the one-time keys that it does not have
--   touched(UTC day)    called when an event of this day was written again, or is put aside
--   aside(why, ev)      called for an event that does not count: "DUP" | "ONCE"
-- Returns the index, the events that count (a new list), and how many were put aside, written again, and are unknown to this
-- version.
function Index.Recount(ledger, compact, rules, keep, save)
	local totals, watermark = Compaction.Totals(compact), Compaction.Watermark(compact)
	local frozen = Compaction.FrozenUntil(watermark, keep)
	local oneTime, touched = save and save.oneTime, save and save.touched or nil
	local ids, counters, onceSeen, repeats, kept, removed, rewritten, unknown = {}, {}, {}, {}, {}, 0, 0, 0
	for _, ev in ipairs(ledger) do
		local rule = rules.Rule(ev.rv, ev.r)
		local onceKey = rule and rule.once and keyOf(ev.r, ev.k) or nil
		if ids[ev.id] or (onceKey and onceSeen[onceKey]) then
			removed = removed + 1
			if save then
				save.aside(ids[ev.id] and "DUP" or "ONCE", ev)
				touched(dayOf(ev))
			end
		else
			ids[ev.id] = true
			if onceKey then onceSeen[onceKey] = true end
			local counter = counterOf(counters, windowOf(ev, rule))
			local pp, changed = rescore(ev, rule, counter, frozen, rules, touched)
			if changed then rewritten = rewritten + 1 end
			if not rule then unknown = unknown + 1 end
			local cat = rule and rule.cat or categoryOf(ev.r)
			if cat then totals[cat] = totals[cat] + pp end
			kept[#kept + 1] = ev
			if onceKey and repeatOf(ev.k) then
				repeats[onceKey] = true
			elseif onceKey and oneTime and oneTime[onceKey] == nil then
				oneTime[onceKey] = ev.t
			end
		end
	end
	return { ids = ids, counters = counters, totals = totals, repeats = repeats, watermark = watermark },
		kept, removed, rewritten, unknown
end

-- Why a new event cannot enter, or nil, its one-time key and the time of a repeat (both nil when it has none). Every event that
-- enters must pass here: this is what makes one that is already there count once.
function Index.Refusal(index, oneTime, e, rule, now, horizon)
	if index.ids[e.id] then return "DUP" end
	local onceKey = rule and rule.once and keyOf(e.r, e.k) or nil
	if onceKey and (oneTime[onceKey] ~= nil or index.repeats[onceKey]) then return "ONCE" end
	-- A repeat is not in oneTime: once it is compacted, its own time says that it may have been counted.
	local again = onceKey and repeatOf(e.k)
	local backfill = e.src == "BF" and onceKey and not again and rule.backfill
	if not backfill and (e.t < now - horizon
		or (index.watermark and mathMin(e.t, again or e.t) <= index.watermark)) then
		return "STALE"
	end
	return nil, onceKey, again
end

-- Gives a new event its points and its place, in the index and in the sorted ledger. Returns its category, whether there are
-- later events in its window, and whether one of them was written again (touched, as in Recount).
function Index.Add(index, ledger, e, rule, rules, keep, touched)
	local key = windowOf(e, rule)
	local counter = counterOf(index.counters, key)
	local last = counter and counter.events[#counter.events]
	local late = last ~= nil and not before(last, e)
	local cat = rule and rule.cat or categoryOf(e.r)
	local gained, rewritten
	if late then
		index.counters[key], gained, rewritten = Windows.Insert(counter, e, rule,
			Compaction.FrozenUntil(index.watermark, keep), rules, touched)
	else
		gained, e.why = score(e, rule, counter, rules)
		e.pp = gained
		if counter then put(counter, e, gained, e.why) end
	end
	if cat then index.totals[cat] = index.totals[cat] + gained end
	tinsertAt(ledger, position(ledger, e), e)
	index.ids[e.id] = true
	return cat, late, rewritten
end
