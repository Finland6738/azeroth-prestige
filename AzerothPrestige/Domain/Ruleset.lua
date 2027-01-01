-- Ruleset: the versioned rulesets, looked up by the `rv` saved in every event (SPEC-01 §9.7.11, SPEC-02 §8.1,
-- SPEC-04 §10.7, ADR 0003). Lua 5.1. No game API, no _G. New in Azeroth Prestige.
--
-- Each Data/Ruleset_v<N>.lua registers ns.Rulesets[N]: either a whole ruleset, or `{ rv = N, base = M, changes = ... }`
-- (a version made from another one with Ruleset.Derive, resolved here when this file loads, because Data/ loads
-- before Domain/). Ruleset.Current() is the highest version loaded: it counts for the new events. An old event is
-- always scored with its own `rv`, so a newer ruleset never changes what it was worth.
--
-- An unknown rule or an unknown `rv` gives 0 points and one Log.Warn line, never an error: the event stays in the ledger.
local _, ns = ...
local Ruleset = {}
ns.Ruleset, ns.modules = Ruleset, ns.modules or {}
ns.modules.Ruleset = Ruleset
ns.Rulesets = ns.Rulesets or {}

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local tsort, mathFloor, huge = table.sort, math.floor, math.huge

Ruleset.FORMAT = 1
Ruleset.BOOST = { instant = true, encounter = true, run = true, quest = true, rep = true }
Ruleset.WINDOWS = { day = true, week = true }
-- §8.2: the only families with diminishing returns and caps, and the rules each one may hold (Lua patterns).
Ruleset.FAMILIES = {
	DUEL = { "^VAN_DUEL_" },
	CRAFT = { "^ART_CRAFT$", "^ART_CRAFT_FOR_OTHER$" },
	TRADE = { "^MER_" },
	COMMEND = { "^DIP_COMMEND$", "^DIP_MENTOR$", "^STE_COMMEND$" },
}
-- The fields of a rule (SPEC-04 §10.7) and their type; anything else is a mistake (a typo would silently do nothing).
local FIELDS = {
	cat = "string", points = "function", boost = "string", once = "boolean", lowLevel = "boolean",
	family = "string", window = "string", cap = "number", perKey = "number", maxCount = "number",
	counterpart = "boolean", status = "string", backfill = "boolean", witness = "boolean", sample = "table", commend = "table",
}
local REQUIRED = { "cat", "points", "boost" }
local WINDOWED = { "window", "cap", "perKey", "maxCount" }   -- only with a family

local function warn(fmt, ...)
	local Log = ns.Log
	if Log and Log.Warn then Log.Warn("Ruleset", fmt, ...) end
end

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end
local function positiveInteger(v) return finite(v) and v >= 1 and v == mathFloor(v) end

-- A deep copy; functions are shared (they are pure). Cycles are kept as cycles.
local function deepCopy(v, seen)
	if type(v) ~= "table" then return v end
	seen = seen or {}
	if seen[v] then return seen[v] end
	local c = {}
	seen[v] = c
	for k, x in pairs(v) do c[deepCopy(k, seen)] = deepCopy(x, seen) end
	return c
end

-- The ruleset of version rv, or nil for an unknown version (or a declaration that could not be resolved).
function Ruleset.Get(rv)
	if type(rv) ~= "number" then return nil end
	local rs = ns.Rulesets[rv]
	if type(rs) ~= "table" or type(rs.rules) ~= "table" then return nil end
	return rs
end

-- The highest version loaded: the one new events are recorded under. nil when no ruleset is loaded.
function Ruleset.Current()
	local best
	for rv in pairs(ns.Rulesets) do
		if positiveInteger(rv) and Ruleset.Get(rv) and (not best or rv > best) then best = rv end
	end
	return best
end

-- The rule ruleId of version rv, or nil.
function Ruleset.Rule(rv, ruleId)
	local rs = Ruleset.Get(rv)
	if not rs or type(ruleId) ~= "string" then return nil end
	local rule = rs.rules[ruleId]
	return type(rule) == "table" and rule or nil
end

-- The name the player reads for a rule (RULE_<ID> of the locale); a rule this version does not know is never shown by
-- its id. It is here, and not in UI/, because /azp stats says it with the switch "ui" off too.
function Ruleset.RuleName(ruleId)
	if Ruleset.Rule(Ruleset.Current(), ruleId) then return ns.L["RULE_" .. ruleId] end
	return ns.L["UI_STATS_OTHER_RULE"]
end

-- The raw points (a number >= 0, maybe with decimals) of rule ruleId of version rv for the context ctx, before the
-- chain of Scoring.EventPoints. 0 and a reason when there are none: "UNKNOWN_RV", "UNKNOWN_RULE" (both logged),
-- "OFF", "BAD_POINTS" (logged). The points function gets a copy of the context, so it cannot change the event.
function Ruleset.Points(rv, ruleId, ctx)
	if not Ruleset.Get(rv) then
		warn("unknown ruleset rv=%s for %s", tostring(rv), tostring(ruleId))
		return 0, "UNKNOWN_RV"
	end
	local rule = Ruleset.Rule(rv, ruleId)
	if not rule then
		warn("unknown rule %s in ruleset rv=%s", tostring(ruleId), tostring(rv))
		return 0, "UNKNOWN_RULE"
	end
	if rule.status == "off" then return 0, "OFF" end
	if type(rule.points) ~= "function" then
		warn("rule %s rv=%s has no points function", ruleId, tostring(rv))
		return 0, "BAD_POINTS"
	end
	local ok, raw = pcall(rule.points, deepCopy(type(ctx) == "table" and ctx or {}))
	if not ok or not finite(raw) or raw < 0 then
		warn("bad points from rule %s rv=%s", ruleId, tostring(rv))
		return 0, "BAD_POINTS"
	end
	return raw, nil
end

-- A constant of version rv (APEX_MIN_VR, DR, LOW_LEVEL_GAP); a table comes back as a copy. nil and
-- "UNKNOWN_RV" | "UNKNOWN_CONSTANT".
function Ruleset.Constant(rv, name)
	local rs = Ruleset.Get(rv)
	if not rs then return nil, "UNKNOWN_RV" end
	local value = type(rs.constants) == "table" and rs.constants[name]
	if value == nil or value == false then return nil, "UNKNOWN_CONSTANT" end
	return deepCopy(value)
end

-- The rule ids of version rv, in alphabetical order (an empty list for an unknown version).
function Ruleset.RuleIds(rv)
	local ids = {}
	local rs = Ruleset.Get(rv)
	if rs then
		for id, rule in pairs(rs.rules) do
			if type(id) == "string" and type(rule) == "table" then ids[#ids + 1] = id end
		end
	end
	tsort(ids)
	return ids
end

local function familyAllows(family, id)
	for _, pattern in ipairs(Ruleset.FAMILIES[family] or {}) do
		if id:find(pattern) then return true end
	end
	return false
end

-- The problems of a ruleset, as short English lines (an empty list = valid). `catalog` (optional) is the list of the
-- rule ids of SPEC-03, or a set { [id] = true }: then every rule must be in it and every id of it must be a rule.
-- Used by the tests (Tests/test_ruleset.lua), and at the login of a development build (below); never in a release.
function Ruleset.Validate(rs, catalog)
	local problems = {}
	local function bad(fmt, ...) problems[#problems + 1] = fmt:format(...) end
	if type(rs) ~= "table" then
		bad("not a table")
		return problems
	end
	if not positiveInteger(rs.rv) then bad("rv is not a whole number >= 1") end
	if rs.format ~= Ruleset.FORMAT then bad("format is not %d", Ruleset.FORMAT) end
	local k = type(rs.constants) == "table" and rs.constants or {}
	if type(rs.constants) ~= "table" then bad("no constants") end
	if type(k.DR) ~= "table" or #k.DR == 0 then
		bad("constant DR is not a list")
	else
		for i, m in ipairs(k.DR) do
			if not finite(m) or m <= 0 or m > 1 or (i > 1 and m > k.DR[i - 1]) then
				bad("constant DR[%d] is not in (0, 1] or grows", i)
			end
		end
	end
	if not positiveInteger(k.LOW_LEVEL_GAP) then bad("constant LOW_LEVEL_GAP is not a whole number >= 1") end
	if not finite(k.APEX_MIN_VR) or k.APEX_MIN_VR < 0 or k.APEX_MIN_VR > 1 then
		bad("constant APEX_MIN_VR is not in [0, 1]")
	end
	if type(rs.rules) ~= "table" then
		bad("no rules")
		return problems
	end

	local cats = {}
	for _, cat in ipairs(ns.Ladder and ns.Ladder.CATEGORIES or {}) do cats[cat] = true end
	local ids = {}
	for id in pairs(rs.rules) do ids[#ids + 1] = tostring(id) end
	tsort(ids)
	for _, id in ipairs(ids) do
		local rule = rs.rules[id]
		if type(id) ~= "string" or not id:find("^%u+_[%u%d_]+$") then
			bad("%s: the id is not UPPER_SNAKE", id)
		elseif type(rule) ~= "table" then
			bad("%s: not a table", id)
		else
			for field, value in pairs(rule) do
				local want = FIELDS[field]
				if not want then
					bad("%s: unknown field %s", id, tostring(field))
				elseif type(value) ~= want then
					bad("%s: %s is not a %s", id, field, want)
				end
			end
			for _, field in ipairs(REQUIRED) do
				if rule[field] == nil then bad("%s: no %s", id, field) end
			end
			if type(rule.cat) == "string" then
				if not cats[rule.cat] then bad("%s: unknown category %s", id, rule.cat) end
				if id:sub(1, #rule.cat + 1) ~= rule.cat .. "_" then bad("%s: the id does not start with %s_", id, rule.cat) end
			end
			if type(rule.boost) == "string" and not Ruleset.BOOST[rule.boost] then
				bad("%s: unknown boost kind %s", id, rule.boost)
			end
			if rule.status ~= nil and rule.status ~= "off" then bad("%s: status is not \"off\"", id) end
			if rule.family == nil then
				for _, field in ipairs(WINDOWED) do
					if rule[field] ~= nil then bad("%s: %s without a family", id, field) end
				end
				if rule.commend ~= nil then bad("%s: commend without a family", id) end
			elseif type(rule.family) == "string" then
				if not Ruleset.FAMILIES[rule.family] then
					bad("%s: unknown family %s", id, rule.family)
				elseif not familyAllows(rule.family, id) then
					bad("%s: not a rule of family %s (§8.2)", id, rule.family)
				end
				if rule.window == nil then bad("%s: family without a window", id) end
			end
			if type(rule.window) == "string" and not Ruleset.WINDOWS[rule.window] then
				bad("%s: unknown window %s", id, rule.window)
			end
			for _, field in ipairs({ "cap", "perKey", "maxCount" }) do
				if type(rule[field]) == "number" and not positiveInteger(rule[field]) then
					bad("%s: %s is not a whole number >= 1", id, field)
				end
			end
			if type(rule.points) == "function" and rule.status ~= "off" then
				local ok, raw = pcall(rule.points, deepCopy(type(rule.sample) == "table" and rule.sample or {}))
				if not ok or not finite(raw) or raw < 0 then bad("%s: bad points for its sample", id) end
			end
		end
	end

	if catalog ~= nil then
		local set = {}
		if type(catalog) == "table" then
			for key, value in pairs(catalog) do
				if type(key) == "number" then set[value] = true elseif value then set[key] = true end
			end
		end
		for _, id in ipairs(ids) do
			if not set[id] then bad("%s: not in the catalog of SPEC-03", id) end
		end
		local missing = {}
		for id in pairs(set) do
			if rs.rules[id] == nil then missing[#missing + 1] = tostring(id) end
		end
		tsort(missing)
		for _, id in ipairs(missing) do bad("%s: in the catalog of SPEC-03 but not in the ruleset", id) end
	end
	return problems
end

-- A new version rv made from version baseRv: a deep copy of the base with `changes` applied, the base untouched.
--   changes.constants = { NAME = value, ... }     replaces those constants
--   changes.rules     = { ID = { field = value } | false, ... }
--                       a table is merged over the base rule (a new id is a new rule; the value false removes a
--                       field: { cap = false }); false removes the rule
-- The result is not registered: a Data/Ruleset_v<N>.lua does that. nil and "UNKNOWN_RV" | "BAD_RV" | "BAD_CHANGES".
function Ruleset.Derive(baseRv, rv, changes)
	local base = Ruleset.Get(baseRv)
	if not base then return nil, "UNKNOWN_RV" end
	if not positiveInteger(rv) or rv <= baseRv then return nil, "BAD_RV" end
	if changes ~= nil and type(changes) ~= "table" then return nil, "BAD_CHANGES" end
	changes = changes or {}
	local rs = deepCopy(base)
	rs.rv = rv
	rs.base, rs.changes = nil, nil
	if changes.constants ~= nil then
		if type(changes.constants) ~= "table" then return nil, "BAD_CHANGES" end
		for name, value in pairs(changes.constants) do rs.constants[name] = deepCopy(value) end
	end
	if changes.rules ~= nil then
		if type(changes.rules) ~= "table" then return nil, "BAD_CHANGES" end
		for id, change in pairs(changes.rules) do
			if change == false then
				rs.rules[id] = nil
			elseif type(change) == "table" then
				local rule = rs.rules[id] or {}
				for field, value in pairs(change) do
					if value == false and FIELDS[field] ~= "boolean" then
						rule[field] = nil
					else
						rule[field] = deepCopy(value)
					end
				end
				rs.rules[id] = rule
			else
				return nil, "BAD_CHANGES"
			end
		end
	end
	return rs
end

-- Turns the declarations { rv = N, base = M, changes = ... } of ns.Rulesets into whole rulesets, lowest first, so a
-- version can be based on another derived one. A declaration that cannot be resolved is left out and logged.
function Ruleset.ResolveDeclarations()
	local pending = {}
	for rv, rs in pairs(ns.Rulesets) do
		if type(rs) == "table" and rs.rules == nil and rs.base ~= nil then
			if positiveInteger(rv) then
				pending[#pending + 1] = rv
			else
				ns.Rulesets[rv] = nil
				warn("ruleset rv=%s not loaded: %s", tostring(rv), "BAD_RV")
			end
		end
	end
	tsort(pending)
	for _, rv in ipairs(pending) do
		local decl = ns.Rulesets[rv]
		local rs, why = Ruleset.Derive(decl.base, rv, decl.changes)
		if rs then
			ns.Rulesets[rv] = rs
		else
			ns.Rulesets[rv] = nil
			warn("ruleset rv=%s not loaded: %s", tostring(rv), tostring(why))
		end
	end
end

Ruleset.ResolveDeclarations()

-- Development builds only (#129): the newest ruleset registered, the one a developer edits, is checked at the login, also
-- when it is too broken to be used. Each problem is a warning in the log; nothing stops.
local function checkNewest()
	if not (ns.Config and ns.Config.DEV) then return end
	local newest
	for rv in pairs(ns.Rulesets) do
		if positiveInteger(rv) and (not newest or rv > newest) then newest = rv end
	end
	if not newest then return warn("no ruleset is loaded") end
	local ok, problems = pcall(Ruleset.Validate, ns.Rulesets[newest])
	if not ok then return warn("rv=%d: not checked: %s", newest, tostring(problems)) end
	for _, problem in ipairs(problems) do warn("rv=%d: %s", newest, problem) end
end

ns.OnEnable(checkNewest)
