-- Config, the repair (SPEC-04 §10.6 point 4): the check of a value against its rule, and what brings a saved table
-- within the rules of Core/Config/Rules.lua. A value of the wrong type is reset, or set aside in `bad` first; nothing is thrown away.
-- Pure (S.5, tools/check_layers.py): it changes only the table it is given. No global, no game, no clock, no log and not the
-- state of ns.Config: the time is an argument, and what it finds it says to `tell`, a function of who calls:
--   tell(text)         a problem of the saved data (Config.Issue)
--   tell(text, true)   only a line of the log
-- The texts never hold a character name.
local ADDON, ns = ...
local Config, Values = ns.Config, ns.Values

local type, pairs, ipairs, select = type, pairs, ipairs, select
local mathFloor, mathMax, mathMin = math.floor, math.max, math.min
local tsort, remove = table.sort, table.remove
local isFinite, isEpoch, split, locate, entriesOrZero = Values.Finite, Values.IsEpoch, Values.PathParts, Values.ParentOf,
	Values.EntriesOrZero

-- Not Values.Copy: this one copies the keys too, keeps one copy of a table met twice and copes with a table that holds
-- itself, as damaged saved data may.
local function copyGraph(value, seen)
	if type(value) ~= "table" then return value end
	seen = seen or {}
	if seen[value] then return seen[value] end
	local out = {}
	seen[value] = out
	for k, v in pairs(value) do out[copyGraph(k, seen)] = copyGraph(v, seen) end
	return out
end
Config.Copy = copyGraph

-- nil when `value` satisfies `rule`, else the reason. Timestamps are checked for shape only (clamping is separate).
local function violation(rule, value)
	if value == nil then return (not rule.optional) and "missing" or nil end
	local t = rule.type
	if t == "timestamp" then
		if not isEpoch(value) then return "not an epoch" end
		return nil
	end
	if type(value) ~= t then return "expected " .. t .. ", got " .. type(value) end
	if t == "number" then
		if not isFinite(value) then return "not a finite number" end
		if rule.integer and value ~= mathFloor(value) then return "not an integer" end
		if rule.minimum and value < rule.minimum then return "below " .. rule.minimum end
		if rule.maximum and value > rule.maximum then return "above " .. rule.maximum end
	elseif t == "string" then
		if rule.maxLen and #value > rule.maxLen then return "too long" end
		if rule.pattern and not value:find(rule.pattern) then return "bad format" end
		if rule.patterns then
			local found = false
			for _, pattern in ipairs(rule.patterns) do
				if value:find(pattern) then found = true end
			end
			if not found then return "bad format" end
		end
		if rule.values then
			for _, allowed in ipairs(rule.values) do
				if value == allowed then return nil end
			end
			return "not one of the choices"
		end
	end
	return nil
end
Config.Violation = violation

local function defaultAt(scope, parts)
	local node = Config.defaults[scope]
	for i = 2, #parts do
		if type(node) ~= "table" then return nil end
		node = node[parts[i]]
	end
	return copyGraph(node)
end

-- Fills what is missing from `defaults`, recursively; an existing value is never overwritten.
local function mergeDefaults(db, defaults)
	for k, v in pairs(defaults) do
		if db[k] == nil then
			db[k] = copyGraph(v)
		elseif type(v) == "table" and type(db[k]) == "table" then
			mergeDefaults(db[k], v)
		end
	end
end
Config.MergeDefaults = mergeDefaults

---------------------------------------------------------------------------------------------------------------------
-- Validation (SPEC-04 §10.6 point 4)
---------------------------------------------------------------------------------------------------------------------
-- Sets a value aside in char.bad: { why, at, from, e }. Past MAX_BAD the oldest entry goes, with a log line.
local function setAside(db, from, why, value, now, tell)
	if type(db.bad) ~= "table" then db.bad = {} end
	local bad = db.bad
	bad[#bad + 1] = { why = why, at = now, from = from, e = value }
	while #bad > Config.MAX_BAD do
		remove(bad, 1)
		tell(("char.bad: dropped the oldest entry (more than %d)"):format(Config.MAX_BAD), true)
	end
end

local function optionalString(v, maxLen) return v == nil or (type(v) == "string" and #v <= (maxLen or 64)) end
local function optionalNumber(v) return v == nil or isFinite(v) end
local function optionalTable(v) return v == nil or type(v) == "table" end

-- A ledger event of SPEC-04 §10.4: true, or false and the reason ("NOT_TABLE", "BAD_ID", ...).
-- Domain/Ledger/Ledger.lua (M1.8) uses it before an append too.
function Config.ValidateEvent(ev)
	if type(ev) ~= "table" then return false, "NOT_TABLE" end
	if type(ev.id) ~= "string" or ev.id == "" or #ev.id > 64 then return false, "BAD_ID" end
	if type(ev.r) ~= "string" or ev.r == "" or #ev.r > 64 then return false, "BAD_RULE" end
	if not isEpoch(ev.t) then return false, "BAD_TIME" end
	if not optionalString(ev.k) then return false, "BAD_KEY" end
	if not optionalTable(ev.c) then return false, "BAD_CONTEXT" end
	if not optionalNumber(ev.pp) or (ev.pp and ev.pp < 0) then return false, "BAD_POINTS" end
	if ev.rv ~= nil and not (isEpoch(ev.rv) and ev.rv >= 1) then return false, "BAD_RULESET" end
	if ev.tl ~= nil and not (isEpoch(ev.tl) and ev.tl <= 3) then return false, "BAD_TRUST" end
	if not optionalTable(ev.w) or not optionalString(ev.why) or not optionalString(ev.src) then
		return false, "BAD_FIELD"
	end
	return true
end

-- The ledger stays a list in its saved order: valid events keep their place, the others go to bad.
local function sanitizeLedger(db, now, tell)
	local ledger, keys = db.ledger, {}
	for k in pairs(ledger) do keys[#keys + 1] = k end
	local numeric, other = {}, {}
	for _, k in ipairs(keys) do
		if isEpoch(k) and k >= 1 then numeric[#numeric + 1] = k else other[#other + 1] = k end
	end
	tsort(numeric)
	local kept, moved = {}, 0
	for _, k in ipairs(numeric) do
		local ev = ledger[k]
		local ok, why = Config.ValidateEvent(ev)
		if ok then kept[#kept + 1] = ev else setAside(db, "ledger", why, ev, now, tell); moved = moved + 1 end
	end
	for _, k in ipairs(other) do
		setAside(db, "ledger", "BAD_INDEX", ledger[k], now, tell)
		moved = moved + 1
	end
	local holes = #numeric > 0 and numeric[#numeric] ~= #numeric
	if moved > 0 or holes then
		for k in pairs(ledger) do ledger[k] = nil end
		for i, ev in ipairs(kept) do ledger[i] = ev end
	end
	if moved > 0 then tell(("char.ledger: %d broken event(s) set aside in char.bad"):format(moved)) end
	if holes then tell("char.ledger: gaps in the list closed, the order kept") end
	-- A wrong clock, or a file edited by hand. The time may be in the event's id (SPEC-04 §10.5), so it is not corrected.
	local ahead = 0
	for _, ev in ipairs(ledger) do if ev.t > now + Config.CLOCK_DRIFT then ahead = ahead + 1 end end
	if ahead > 0 and now > 0 then tell(("char.ledger: %d event(s) more than a day in the future, kept"):format(ahead)) end
end

-- oneTime: ["ruleId:subject"] = time. A used key is never freed (SPEC-11 Q13): a bad time becomes 0, still used.
local function sanitizeOneTime(db, now, tell)
	local fixed, moved = 0, 0
	for key, t in pairs(db.oneTime) do
		if type(key) ~= "string" then
			db.oneTime[key] = nil
			setAside(db, "oneTime", "BAD_KEY", { k = key, t = t }, now, tell)
			moved = moved + 1
		elseif not isEpoch(t) then
			db.oneTime[key] = 0
			fixed = fixed + 1
		elseif t > now and now > 0 then
			db.oneTime[key] = now
			fixed = fixed + 1
		end
	end
	if fixed > 0 then tell(("char.oneTime: %d time(s) fixed, the keys stay used"):format(fixed)) end
	if moved > 0 then tell(("char.oneTime: %d entry(ies) with a bad key set aside in char.bad"):format(moved)) end
end

local function isAggregate(key, agg)
	return type(key) == "string" and type(agg) == "table" and isEpoch(agg.n) and isFinite(agg.pp)
		and agg.pp >= 0 and optionalNumber(agg.pv) and optionalNumber(agg.t1) and optionalNumber(agg.t2)
end

-- compact: ["ruleId:subject"] = { n, pp, pv, t1, t2 }; a broken aggregate goes to bad.
local function sanitizeCompact(db, now, tell)
	local moved = 0
	for key, agg in pairs(db.compact) do
		if not isAggregate(key, agg) then
			db.compact[key] = nil
			setAside(db, "compact", "BAD_AGGREGATE", { k = key, v = agg }, now, tell)
			moved = moved + 1
		end
	end
	if moved > 0 then tell(("char.compact: %d broken aggregate(s) set aside in char.bad"):format(moved)) end
end

-- What an import leaves (SPEC-04 §10.9.6-10.9.8). None of it can be put right: a mark, or a history of before, that is not whole
-- goes to bad.
local function isEvery(t, check)
	if type(t) ~= "table" then return false end
	for key, value in pairs(t) do if not check(key, value) then return false end end
	return true
end

-- A list without holes of what `check` takes.
local function isListOf(list, check)
	local n = entriesOrZero(list)
	return isEvery(list, function(key, value) return isEpoch(key) and key >= 1 and key <= n and check(value) end)
end

local function isJoined(list)
	return isListOf(list, function(id) return violation(Config.rules["char.id"], id) == nil end) and #list <= Config.MAX_JOINED
end

-- Numbers by name, each within the rule of the same field of the character.
local function areNumbers(t, field, more)
	if type(t) ~= "table" then return false end
	local function isRight(name) return t[name] ~= nil and violation(Config.rules[field .. "." .. name], t[name]) == nil end
	for _, cat in ipairs(Config.CATEGORIES) do if not isRight(cat) then return false end end
	return more == nil or isRight(more)
end

local function isMark(mark)
	return type(mark) == "table" and isEpoch(mark.at) and isEpoch(mark.t) and areNumbers(mark.points, "char.points")
end

local function isBefore(old)
	return type(old) == "table" and isEpoch(old.at) and violation(Config.rules["char.id"], old.id) == nil
		and (old.createdAt == nil or isEpoch(old.createdAt)) and isEpoch(old.rv) and old.rv >= 1
		and areNumbers(old.points, "char.points") and areNumbers(old.peak, "char.peak", "GP")
		and isListOf(old.ledger, Config.ValidateEvent) and isEvery(old.compact, isAggregate)
		and isEvery(old.oneTime, function(key, t) return type(key) == "string" and isEpoch(t) end)
		and (old.joined == nil or isJoined(old.joined)) and (old.imported == nil or isMark(old.imported))
end

local function sanitizeImport(db, now, tell)
	for _, part in ipairs({ { "joined", isJoined }, { "imported", isMark }, { "before", isBefore } }) do
		local name, isRight = part[1], part[2]
		local value = db[name]
		if value ~= nil and not isRight(value) then
			setAside(db, "char." .. name, "BAD_IMPORT", value, now, tell)
			db[name] = nil
			tell("char." .. name .. ": broken, set aside in char.bad")
		elseif value ~= nil and name ~= "joined" and now > 0 and value.at > now then
			value.at = now
			tell("char." .. name .. ": future time clamped")
		end
	end
end

-- myChars: [charKey] = { guid, firstSeen, lastSeen, publicAlt, renamedTo }. An entry under a key that is a string is
-- repaired, never dropped (it would open a hole in the anti-alt rule); a key that is not a string cannot be a character.
local function sanitizeMyChars(db, now, tell)
	local fixed, dropped = 0, 0
	for key, entry in pairs(db.myChars) do
		if type(key) ~= "string" or key == "" then
			db.myChars[key] = nil
			dropped = dropped + 1
		else
			local changed = false
			if type(entry) ~= "table" then entry = {}; db.myChars[key] = entry; changed = true end
			if not optionalString(entry.guid) then entry.guid = nil; changed = true end
			if not optionalString(entry.renamedTo) then entry.renamedTo = nil; changed = true end
			for _, field in ipairs({ "firstSeen", "lastSeen" }) do
				if not isEpoch(entry[field]) then
					entry[field] = 0; changed = true
				elseif now > 0 and entry[field] > now then
					entry[field] = now; changed = true
				end
			end
			if type(entry.publicAlt) ~= "boolean" then
				changed = changed or entry.publicAlt ~= nil
				entry.publicAlt = false
			end
			if changed then fixed = fixed + 1 end
		end
	end
	if fixed > 0 then tell(("account.myChars: %d entry(ies) repaired"):format(fixed)) end
	if dropped > 0 then tell(("account.myChars: %d entry(ies) with a key that is not a character dropped"):format(dropped)) end
end

local function sortedRulePaths(scope)
	local paths, prefix = {}, scope .. "."
	for path in pairs(Config.rules) do
		if path:sub(1, #prefix) == prefix then paths[#paths + 1] = path end
	end
	tsort(paths, function(a, b)   -- parents first, so a reset parent is validated again below
		local da, db = select(2, a:gsub("%.", "")), select(2, b:gsub("%.", ""))
		if da ~= db then return da < db end
		return a < b
	end)
	return paths
end

-- Brings `db` (the working table of `scope`) within the rules; `now` is a time as Values.IsEpoch wants it, 0 when unknown.
local function repair(scope, db, now, tell)
	if scope == "char" and type(db.bad) ~= "table" then
		if db.bad ~= nil then tell("char.bad: reset (expected table, got " .. type(db.bad) .. ")") end
		db.bad = {}
	end
	for _, path in ipairs(sortedRulePaths(scope)) do
		local rule = Config.rules[path]
		local parts = split(path)
		local parent, key = locate(db, parts, 2)
		if parent then
			local value = parent[key]
			local why = violation(rule, value)
			if why and rule.clamp and isFinite(value) then
				local fixed = mathFloor(value)
				if rule.minimum then fixed = mathMax(rule.minimum, fixed) end
				if rule.maximum then fixed = mathMin(rule.maximum, fixed) end
				parent[key] = fixed
				tell(path .. ": clamped (" .. why .. ")")
			elseif why then
				if rule.keepBad and value ~= nil and scope == "char" then
					setAside(db, path, "NOT_TABLE", value, now, tell)
				end
				parent[key] = defaultAt(scope, parts)
				tell(path .. ": reset (" .. why .. ")")
			elseif rule.type == "timestamp" and value and now > 0 and value > now then
				parent[key] = now
				tell(path .. ": future time clamped")
			end
		end
	end
	if scope == "account" then
		sanitizeMyChars(db, now, tell)
	else
		sanitizeLedger(db, now, tell)
		sanitizeOneTime(db, now, tell)
		sanitizeCompact(db, now, tell)
		sanitizeImport(db, now, tell)
		if #db.bad > Config.MAX_BAD then
			tell(("char.bad: %d entries, the oldest beyond %d dropped"):format(#db.bad, Config.MAX_BAD))
			while #db.bad > Config.MAX_BAD do remove(db.bad, 1) end
		end
	end
end

-- For Core/Config/Load.lua, which gives them the time and hears what they say: Config.Sanitize, Config.SetAside.
Config.Repair = { Table = repair, SetAside = setAside }
