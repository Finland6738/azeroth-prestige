-- Config, the load (SPEC-01 §9.7.8, SPEC-04 §10.6, ADR 0006): both SavedVariables at ADDON_LOADED, the read-only mode
-- and the list of the problems found.
--
-- Load() runs at ADDON_LOADED (Init's OnInitialize) and does all its work on copies: the result goes back into the saved
-- tables at its end, both together, so a load that stops with an error has changed nothing (Config.loadError). Data
-- without a schema or with an older one is migrated first; data from a NEWER schema (or a failed migration) is never
-- rewritten: the addon goes on with the copy and refuses writes (Config:IsReadOnly). Missing defaults are added, values of
-- the wrong type are reset (or set aside in `bad`) and listed in Config.issues; nothing saved is thrown away.
local ADDON, ns = ...
local Config = ns.Config

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, next = type, pairs, ipairs, next
local copyGraph, mergeDefaults, migrate, Repair = Config.Copy, Config.MergeDefaults, Config.Migrate, Config.Repair
local isEpoch, epochNow = ns.Values.IsEpoch, ns.Clock.Epoch

Config.issues = {}          -- the problems found by the last Load (English, no names)
Config.issueCount = 0       -- all of them, also those past MAX_ISSUES
Config.readOnly = {}        -- readOnly[scope] = "NEWER_SCHEMA" | "MIGRATION_FAILED": writes refused, never saved
Config.db = {}              -- Config.db.account / Config.db.char: the tables the addon works on
Config.found = {}           -- found[scope] = the schema found in the saved data (0 for none or damaged)
Config.moved = false        -- this load moved data of an older version of the addon to the schema of this one
Config.loadError = nil      -- the error that stopped the load, as text: nothing is loaded, nothing is written

local function issue(text)
	Config.issueCount = Config.issueCount + 1
	if #Config.issues < Config.MAX_ISSUES then Config.issues[#Config.issues + 1] = text end
	if ns.Log then ns.Log.Warn("Config", "%s", text) end
end
Config.Issue = issue   -- a problem another module finds in the saved data (Trackers/Base.lua: a part of trackers)

-- What Core/Config/Repair.lua says while it works.
local function tell(text, logOnly)
	if not logOnly then return issue(text) end
	if ns.Log then ns.Log.Warn("Config", "%s", text) end
end

-- Brings `db` (the working table of `scope`) within the rules. Returns the number of problems found.
function Config.Sanitize(scope, db, now)
	local before = Config.issueCount
	Repair.Table(scope, db, isEpoch(now) and now or epochNow(), tell)
	return Config.issueCount - before
end

-- Sets a value aside in char.bad. Domain/Ledger/Ledger.lua sets aside the duplicates its recompute finds (M1.8).
function Config.SetAside(db, from, why, value, now) Repair.SetAside(db, from, why, value, now, tell) end

-- The schema of a saved table: an integer >= 0, 0 when absent, nil when damaged.
local function schemaOf(raw)
	local v = raw.schema
	if v == nil then return 0 end
	if isEpoch(v) then return v end
	return nil
end

local function isEmpty(t) return next(t) == nil end

-- The saved variable of `scope` as the client gave it: any type, nil when there is none.
function Config.Raw(scope) return _G[Config.VARIABLES[scope]] end

-- Makes the working table of `scope` from a copy of the saved one, which it never changes. Returns the working table and
-- the schema the data was moved from, if any.
local function prepare(scope, now)
	local var = Config.VARIABLES[scope]
	local raw = Config.Raw(scope)
	local target = Config.SCHEMA
	local work, movedFrom

	if type(raw) ~= "table" then
		if raw ~= nil then issue(var .. ": not a table (" .. type(raw) .. "), replaced by the defaults") end
		raw = {}
	end
	if isEmpty(raw) then   -- a fresh install
		Config.found[scope] = target
		work = { schema = target }
	else
		local version = schemaOf(raw)
		local damaged = version == nil
		if damaged then
			issue(var .. ": damaged schema, treated as 0")
			version = 0
		elseif raw.schema == nil then
			issue(var .. ": no schema, treated as 0")
		end
		Config.found[scope] = version

		if version > target then
			-- A newer addon wrote this: read it, never rewrite it.
			Config.readOnly[scope] = "NEWER_SCHEMA"
			issue(("%s: schema %d is newer than %d, read-only"):format(var, version, target))
			work = copyGraph(raw)
		elseif version < target then
			local trial = copyGraph(raw)
			local ok, why = migrate(scope, trial, version, target, now, damaged)
			if ok then
				work, movedFrom = trial, version
				if ns.Log then ns.Log.Info("Config", "%s: migrated from schema %d to %d", var, version, target) end
			else
				Config.readOnly[scope] = "MIGRATION_FAILED"
				issue(var .. ": migration " .. why .. ", read-only")
				work = copyGraph(raw)
			end
		else
			work = copyGraph(raw)
		end
	end

	mergeDefaults(work, Config.defaults[scope])
	Config.Sanitize(scope, work, now)
	return work, movedFrom
end

-- Puts a working table back into the saved one, which keeps its identity; a read-only one stays a copy.
local function commit(scope, work)
	if not Config.readOnly[scope] then
		local raw = Config.Raw(scope)
		if type(raw) ~= "table" then
			raw = {}
			_G[Config.VARIABLES[scope]] = raw
		end
		for k in pairs(raw) do raw[k] = nil end
		for k, v in pairs(work) do raw[k] = v end
		work = raw
	end
	Config.db[scope] = work
end

-- Loads both variables (ADDON_LOADED). Safe to call again (tests, /reload): a second run finds nothing to change.
-- Returns true when no problem was found; emits CONFIG_LOADED(readOnly). An error leaves both variables as they were.
function Config:Load()
	Config.issues, Config.issueCount = {}, 0
	Config.warned, Config.keyIssue, Config.loadError, Config.recreated, Config.late = nil, nil, nil, nil, nil
	Config.played, Config.undecided, Config.noAnswer = nil, nil, nil
	Config.db, Config.readOnly, Config.found, Config.moved = {}, {}, {}, false
	local now = epochNow()
	local works = {}
	for _, scope in ipairs(Config.SCOPES) do
		local work, from = prepare(scope, now)
		works[scope] = work
		-- no version wrote a schema below 1: data without one was damaged, not updated
		if from and from >= 1 then Config.moved = true end
	end
	for _, scope in ipairs(Config.SCOPES) do commit(scope, works[scope]) end
	Config.loaded = true
	if ns.Bus then ns.Bus:Emit("CONFIG_LOADED", Config:IsReadOnly()) end
	return Config.issueCount == 0
end

-- The load stopped with `err` (Init): no working table is left, so nothing can be written over the saved data.
function Config:LoadFailed(err)
	Config.db, Config.readOnly, Config.moved, Config.loaded = {}, {}, false, false
	Config.loadError = (type(err) == "string" and not Safe.IsSecret(err) and err ~= "") and err
		or ("an error of type " .. type(err))
end

-- true when `scope` is read-only; with no scope, when at least one of the two is.
function Config:IsReadOnly(scope)
	if scope then return Config.readOnly[scope] ~= nil end
	return Config.readOnly.account ~= nil or Config.readOnly.char ~= nil
end
