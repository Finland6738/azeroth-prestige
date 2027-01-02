-- Two histories of one character made into one (SPEC-04 §10.9.6, §10.9.7): the saved data of now and that of an exported text,
-- or of before an import. Lua 5.1. New in Azeroth Prestige.
--
-- Pure (tools/check_layers.py): it knows the two it is given and `rules` (ns.Ruleset), works on copies and changes neither.
--
--   Join.Whose(now, text)               "same" | "joined" | "other": what the text is to the data of now
--   Join.Of(now, text, rules, keep)     the joined history and what changes, or nil when the text has nothing to add
--   Join.Back(now, before, rules, keep) the history of before the import, with what was earned since
--
-- `text` is what Text.Open gives, recounted by Join.Recount; `now` and `before` are the saved tables. Both are in the order of
-- the ledger. What comes back has the fields of Join.FIELDS, all of them new tables.
--
-- One of the two is the base, and the other adds to it. A restore has the text as its base: the points of now were earned on a
-- history that was lost. In a merge the base is the data of now.
local _, ns = ...
local Join = {}
ns.BackupJoin, ns.modules = Join, ns.modules or {}
ns.modules.BackupJoin = Join

local type, pairs, ipairs, max, min, huge = type, pairs, ipairs, math.max, math.min, math.huge
local remove = table.remove
local copy = ns.Values.Copy
local Ladder, Scoring, Events, Compaction, Index = ns.Ladder, ns.Scoring, ns.LedgerEvents, ns.LedgerCompaction, ns.LedgerIndex
local CATEGORIES = Ladder.CATEGORIES

-- The fields of a history; every other one of the character is not touched by an import.
Join.FIELDS = { "id", "joined", "createdAt", "rv", "points", "peak", "ledger", "compact", "oneTime" }
Join.MAX_JOINED = 20

-- The rules that are one thing under two names: whoever records one never records the other for the same quest or recipe
-- (Data/Ruleset_v1.lua). Two histories may have chosen differently, so here they share one key.
Join.TWINS = { ADV_QUEST_ELITE = "ADV_QUEST", ART_RECIPE_RARE = "ART_RECIPE" }
local TWINS = Join.TWINS

local function sharedKey(key)
	local rule = Compaction.RuleOf(key)
	return TWINS[rule] and TWINS[rule] .. key:sub(#rule + 1) or key
end

-- The one-time key of an event, nil when its rule counts every time, and the rule.
local function onceKeyOf(ev, rules)
	local rule = rules.Rule(ev.rv, ev.r)
	if rule and rule.once then return Events.Key(TWINS[ev.r] or ev.r, ev.k), rule end
end

local function setOf(list)
	local set = {}
	for _, id in ipairs(list or {}) do set[id] = true end
	return set
end

---------------------------------------------------------------------------------------------------------------------
-- What a history holds
---------------------------------------------------------------------------------------------------------------------
-- The points that the ledger explains, the events and the one-time keys.
local function holds(data)
	local points, events, keys = Compaction.Totals(data.compact), #data.ledger, 0
	for _, ev in ipairs(data.ledger) do
		local cat = Events.CategoryOf(ev.r)
		if cat then points[cat] = points[cat] + max(ev.pp or 0, 0) end
	end
	for _, line in pairs(data.compact) do events = events + line.n end
	for _ in pairs(data.oneTime) do keys = keys + 1 end
	return { points = points, events = events, keys = keys }
end

local function atLeast(a, b)
	for cat, value in pairs(b) do if a[cat] < value then return false end end
	return true
end

local function sum(points)
	local total = 0
	for _, pp in pairs(points) do total = total + pp end
	return total
end

-- Whether the history `new` has anything that `old` has not.
local function gives(new, old)
	local a, b = holds(new), holds(old)
	return a.events > b.events or a.keys > b.keys or not atLeast(b.points, a.points)
		or not atLeast(old.points, new.points) or not atLeast(old.peak, new.peak)
end

-- Counts the events of a history again, in its own tables, as the login does with the saved ones (Ledger:Recompute): the
-- points of an event are those its facts give, whatever the text says. Its `points` stay as they are.
function Join.Recount(data, rules, keep)
	Events.Sort(data.ledger)
	local function nothing() end
	local index, kept = Index.Recount(data.ledger, data.compact, rules, keep,
		{ oneTime = data.oneTime, touched = nothing, aside = nothing })
	data.ledger = kept
	return index.totals
end

---------------------------------------------------------------------------------------------------------------------
-- Whose the text is
---------------------------------------------------------------------------------------------------------------------
-- An id is a history, and `joined` the ids of those that are in it already. Two ids with the same start and the same key are one
-- history too: a file of before the ids were there got another one when it came back.
function Join.Whose(now, text)
	if text.id == now.id or setOf(text.joined)[now.id] then return "same" end
	local mine = setOf(now.joined)
	if mine[text.id] then return "joined" end
	for _, id in ipairs(text.joined or {}) do if mine[id] then return "joined" end end
	if (now.createdAt or 0) > 0 and now.createdAt == text.createdAt and now.charKey == text.charKey then return "same" end
	return "other"
end

-- Whether the text holds a history that is not in the data of now.
local function holdsMore(now, text)
	local mine = setOf(now.joined)
	mine[now.id or ""] = true
	if not mine[text.id] then return true end
	for _, id in ipairs(text.joined or {}) do if not mine[id] then return true end end
	return false
end

-- The ids that `base` holds once `other` is in it: the newest MAX_JOINED, nil when there are none.
local function joinedOf(base, other)
	local out, seen = {}, { [base.id or ""] = true }
	for _, list in ipairs({ base.joined or {}, other.joined or {}, { other.id } }) do
		for _, id in ipairs(list) do
			if not seen[id] then
				seen[id] = true
				out[#out + 1] = id
			end
		end
	end
	while #out > Join.MAX_JOINED do remove(out, 1) end
	return out[1] and out or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The events
---------------------------------------------------------------------------------------------------------------------
-- The ledger, compact and oneTime of `base` with what `other` has more, and how many of its events came in and were too old.
--   whole   a restore: of a thing that both have and that counts once, the higher points stay. An import of the past made after
--           the loss gives full points also to what the true history had halved or refused, and the points of now never go down
--   apart   the two have nothing in common, so what `other` has compacted comes too, and none of its events can be in the
--           compact of the base already
local function joinEvents(base, other, rules, keep, whole, apart)
	local ledger, compact, oneTime = copy(base.ledger), copy(base.compact), copy(base.oneTime)
	local watermark = Compaction.Watermark(base.compact) or -1
	local byId, byKey, used, lines = {}, {}, {}, {}   -- lines: one-time key -> its key in compact
	for i, ev in ipairs(ledger) do
		byId[ev.id] = i
		local key = onceKeyOf(ev, rules)
		if key then byKey[key] = i end
	end
	for key in pairs(oneTime) do
		used[sharedKey(key)] = true
		if compact[key] then lines[sharedKey(key)] = key end
	end
	local added, old = 0, 0

	local function raise(line, pp) if line.pp < pp then line.pp = pp end end
	local function add(ev, key)
		ledger[#ledger + 1] = copy(ev)
		added = added + 1
		byId[ev.id] = #ledger
		if key then byKey[key] = #ledger end
	end
	for _, ev in ipairs(other.ledger) do
		local key, rule = onceKeyOf(ev, rules)
		local at, pp = byId[ev.id] or key and byKey[key], ev.pp or 0
		if at then
			if whole and (ledger[at].pp or 0) < pp then
				local id = ledger[at].id
				ledger[at] = copy(ev)
				ledger[at].id = id
			end
		elseif key and used[key] then
			if whole and lines[key] then
				raise(compact[lines[key]], pp)
			elseif whole and pp > 0 then
				add(ev, key)      -- a key used by nothing that is left: the base has no points for it
			end
		elseif not apart and ev.t <= watermark and not (key and ev.src == "BF" and rule.backfill and not Events.RepeatOf(ev.k)) then
			old = old + 1         -- it is in compact, or may be; not one of the import of the past, whose key would be used
		else
			add(ev, key)
		end
	end

	if apart then
		local gone = {}
		for key, line in pairs(other.compact) do
			local shared, mine = sharedKey(key), compact[key]
			local at = byKey[shared]
			if other.oneTime[key] == nil then
				if mine then                                      -- a rule that counts every time
					compact[key] = { n = mine.n + line.n, pp = mine.pp + line.pp, pv = (mine.pv or 0) + (line.pv or 0),
						t1 = min(mine.t1 or huge, line.t1 or huge), t2 = max(mine.t2 or 0, line.t2 or 0) }
				else
					compact[key] = copy(line)
				end
			elseif lines[shared] then
				raise(compact[lines[shared]], line.pp)
			elseif not at or (ledger[at].pp or 0) < line.pp then
				if at then gone[at] = true end
				compact[key], lines[shared] = copy(line), key
			end
		end
		for i = #ledger, 1, -1 do if gone[i] then remove(ledger, i) end end
	end
	if whole then
		for key, t in pairs(other.oneTime) do oneTime[key] = min(oneTime[key] or t, t) end
	end
	local data = { ledger = ledger, compact = compact, oneTime = oneTime }
	return data, Join.Recount(data, rules, keep), added, old
end

---------------------------------------------------------------------------------------------------------------------
-- Points, peaks and what waits to be celebrated
---------------------------------------------------------------------------------------------------------------------
local function stepsOf(points)
	local steps = { GP = Ladder.StepOf(Scoring.GlobalPrestige(points), true) or 1 }
	for _, cat in ipairs(CATEGORIES) do steps[cat] = Ladder.StepOf(points[cat]) or 1 end
	return steps
end

-- combine(a, b) of each entry of `a`.
local function eachOf(a, b, combine)
	local out = {}
	for name, value in pairs(a) do out[name] = combine(value, b[name] or value) end
	return out
end

-- The promotions that wait, each within the ranks that are still new: above `floors` and up to `tops`, both by category. What
-- is not a promotion on the ladder, or not one we know, stays as it is.
local function queueWithin(queue, floors, tops)
	if type(queue) ~= "table" then return queue end
	local out = {}
	for _, entry in ipairs(queue) do
		local kept = copy(entry)
		if type(entry) == "table" and type(entry.items) == "table" then
			kept.items = {}
			for _, item in ipairs(entry.items) do
				local new = copy(item)
				if type(new) == "table" and type(new.from) == "number" and type(new.to) == "number" and floors[new.cat] then
					new.from, new.to = max(new.from, floors[new.cat]), min(new.to, tops[new.cat])
					if new.from >= new.to then new = nil end
				end
				kept.items[#kept.items + 1] = new
			end
			if not kept.items[1] and entry.items[1] then kept = nil end
		end
		out[#out + 1] = kept
	end
	return out[1] and out or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The two joins
---------------------------------------------------------------------------------------------------------------------
-- The smaller start: points older than the start would look too many for its age (SPEC-05 §11.5, C3). 0 is not a start.
local function startOf(a, b)
	if (a or 0) <= 0 or (b or 0) <= 0 then return max(a or 0, b or 0) end
	return min(a, b)
end

local function joinWith(now, text, rules, keep, whose, whole)
	local base, other = whole and text or now, whole and now or text
	local new, totals, added, old = joinEvents(base, other, rules, keep, whole, whose == "other")
	new.id, new.joined, new.createdAt, new.rv = base.id, joinedOf(base, other), startOf(now.createdAt, text.createdAt),
		max(now.rv, text.rv)
	local points = whole and eachOf(now.points, text.points, max) or now.points
	new.points = eachOf(points, totals, max)
	local steps = stepsOf(new.points)
	if whole then
		-- what comes back is not celebrated, and neither is what the two together reach
		new.peak = eachOf(eachOf(now.peak, text.peak, max), steps, max)
	else
		-- a rank that the text had was celebrated there; one above both is new, and the recompute celebrates it
		new.peak = eachOf(now.peak, eachOf(text.peak, steps, min), max)
	end
	new.celebrationQueue = queueWithin(now.celebrationQueue, text.peak, new.peak)
	return new, { whole = whole, added = added, old = old }, totals
end

-- The joined history, and { whole = a restore, added, old, events = how many more there are }. nil, and the events that were too
-- old, when the text gives nothing. `now` and the recounted `text` are not changed.
function Join.Of(now, text, rules, keep)
	local whose = Join.Whose(now, text)
	local ofText, ofNow = Compaction.Watermark(text.compact) or -1, Compaction.Watermark(now.compact) or -1
	-- Of one history the text can be the base when it compacted more: the events of now are still there to be looked at. But with two
	-- computers each side may have compacted what the other never had, and that is lost with the side that is not the base: so the
	-- text is taken only when it explains all the points of now, and no less than the data of now does with the events of the text.
	local whole = whose == "other" or whose == "same" and (ofText > ofNow or ofText == ofNow and holdsMore(now, text))
	local new, how, totals = joinWith(now, text, rules, keep, whose, whole)
	if whole and whose == "same" then
		local other, otherHow, otherTotals = joinWith(now, text, rules, keep, whose, false)
		if not atLeast(totals, holds(now).points) or sum(totals) < sum(otherTotals) then new, how = other, otherHow end
	end
	if not gives(new, now) then return nil, how.old end
	how.events = max(holds(new).events - holds(now).events, 0)
	return new, how
end

-- `before` is what was there before the import (§10.9.7), `at` its time. What was earned since is what is newer than that, or
-- than the text: an event may be written a little after its own time.
function Join.Back(now, before, rules, keep)
	local since, newest = { ledger = {} }, now.imported and now.imported.t or huge
	for _, ev in ipairs(now.ledger) do
		if ev.t >= before.at or ev.t > newest then since.ledger[#since.ledger + 1] = ev end
	end
	local new, totals, added = joinEvents(before, since, rules, keep, false, false)
	new.id, new.joined, new.createdAt, new.rv = before.id, copy(before.joined), before.createdAt, max(before.rv, now.rv)
	new.points = eachOf(before.points, totals, max)
	new.peak = eachOf(before.peak, stepsOf(new.points), max)
	local none = eachOf(new.peak, new.peak, function() return 1 end)
	new.celebrationQueue = queueWithin(now.celebrationQueue, none, new.peak)
	return new, { added = added }
end
