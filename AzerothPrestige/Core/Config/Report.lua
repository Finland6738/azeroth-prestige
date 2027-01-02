-- Config, what is said of the saved data (SPEC-04 §10.6 point 5): the lines the player reads at login, the sizes
-- of /azp stats and the section "Saved data" of /azp debug. It reads and never writes what is saved. The last part of
-- Core/Config/: it asks to be started at the login.
local ADDON, ns = ...
local Config = ns.Config

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local mathFloor, mathMax = math.floor, math.max
local isEpoch, entriesOrZero, epochNow = ns.Values.IsEpoch, ns.Values.EntriesOrZero, ns.Clock.Epoch

local function L() return ns.L or {} end

-- Once per session, at login: the read-only warning, one line for each reason (SPEC-04 §10.6 point 5).
function Config:WarnReadOnly()
	if Config.warned or not Config:IsReadOnly() then return false end
	Config.warned = true
	local said = {}
	for _, scope in ipairs(Config.SCOPES) do
		local why = Config.readOnly[scope]
		if why and not said[why] then
			said[why] = true
			ns.addon:Print(L()[why == "NEWER_SCHEMA" and "WARN_NEWER_SCHEMA" or "WARN_MIGRATION_FAILED"])
		end
	end
	return true
end

-- Once, at the login that moved the saved data of an older version to this schema; not when a variable could not be
-- moved, which WarnReadOnly says. The next login finds the schema of this version, so it needs no saved field.
function Config:SayMoved()
	if not Config.moved or Config:IsReadOnly() then return false end
	Config.moved = false
	ns.addon:Print(L()["WARN_DATA_MOVED"])
	return true
end

-- Once, at the login that put the data of an older character aside (SetAsideFormer).
function Config:SayRecreated()
	if not Config.recreated then return false end
	Config.recreated = false
	ns.addon:Print(L()["WARN_RECREATED"])
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Sizes (/azp stats, /azp debug) and the debug report
---------------------------------------------------------------------------------------------------------------------
-- An estimate of the bytes a value takes in the saved file: keys, values and punctuation, as the client writes it.
function Config.EstimateSize(value, seen)
	local t = type(value)
	if t == "string" then return #value + 2 end
	if t == "number" then return 8 end
	if t == "boolean" then return 5 end
	if t ~= "table" then return 0 end
	seen = seen or {}
	if seen[value] then return 0 end
	seen[value] = true
	local total = 2
	for k, v in pairs(value) do
		total = total + Config.EstimateSize(k, seen) + Config.EstimateSize(v, seen) + 4
	end
	return total
end

local function addIssues(lines)
	for i, text in ipairs(Config.issues) do
		if i > 15 then lines[#lines + 1] = "  ..." break end
		lines[#lines + 1] = "  " .. text
	end
	return lines
end

-- The same after a load that failed: the error, and what the saved variables are like.
local function failedLines()
	local lines = { "The saved data DID NOT LOAD: " .. Config.loadError,
		"Nothing of it is used or changed in this session." }
	for _, scope in ipairs(Config.SCOPES) do
		local raw = Config.Raw(scope)
		local schema = type(raw) == "table" and raw.schema
		lines[#lines + 1] = type(raw) ~= "table" and ("%s: %s"):format(Config.VARIABLES[scope], type(raw))
			or ("%s: table, schema %s, about %.1f KB"):format(Config.VARIABLES[scope],
				type(schema) == "number" and tostring(schema) or type(schema), Config.EstimateSize(raw) / 1024)
	end
	lines[#lines + 1] = ("Problems found before the error: %d"):format(Config.issueCount)
	return addIssues(lines)
end

-- What is put aside of older characters with this name; nil when there is nothing.
local function formerLine(former)
	if type(former) ~= "table" or #former == 0 then return nil end
	local events = 0
	for _, old in ipairs(former) do
		events = events + entriesOrZero(type(old) == "table" and type(old.data) == "table" and old.data.ledger)
	end
	local at = type(former[#former]) == "table" and former[#former].at
	return ("Put aside from older characters with this name: %d (%d event(s), about %.1f KB), last %s day(s) ago"):format(
		#former, events, Config.EstimateSize(former) / 1024,
		isEpoch(at) and tostring(mathFloor(mathMax(epochNow() - at, 0) / 86400)) or "?")
end

-- English lines without player names: schemas, read-only state, sizes, counts and the issues.
function Config:DebugLines()
	if Config.loadError then return failedLines() end
	local lines = {}
	for _, scope in ipairs(Config.SCOPES) do
		local db = Config.db[scope]
		local why = Config.readOnly[scope]
		lines[#lines + 1] = ("%s: schema found %s, current %d, about %.1f KB%s"):format(Config.VARIABLES[scope],
			tostring(Config.found[scope]), Config.SCHEMA, (db and Config.EstimateSize(db) or 0) / 1024,
			why and (" - READ-ONLY (" .. (why == "NEWER_SCHEMA" and "newer schema" or "migration failed")
				.. "), never rewritten") or "")
	end
	local account, char = Config.db.account or {}, Config.db.char or {}
	local renamed = 0
	for _, entry in pairs(account.myChars or {}) do
		if type(entry) == "table" and entry.renamedTo then renamed = renamed + 1 end
	end
	lines[#lines + 1] = ("Own characters: %d (%d renamed); this one %s"):format(entriesOrZero(account.myChars), renamed,
		Config.myKey and "registered" or Config.undecided and "waiting for the time played" or "not registered yet")
	lines[#lines + 1] = ("Character: %d event(s), %d aggregate(s), %d one-time key(s), %d set aside"):format(
		entriesOrZero(char.ledger), entriesOrZero(char.compact), entriesOrZero(char.oneTime), entriesOrZero(char.bad))
	lines[#lines + 1] = formerLine(char.former)
	lines[#lines + 1] = ("Development build: %s"):format(Config.DEV and "yes" or "no")
	lines[#lines + 1] = Config.issueCount == 0 and "Saved data: no problems" or
		("Saved data: %d problem(s) fixed or noted:"):format(Config.issueCount)
	return addIssues(lines)
end

ns.OnEnable(function()
	Config.enabled = true
	Config:WarnReadOnly()
	Config:SayMoved()
	Config:SayRecreated()
end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Saved data", function() return Config:DebugLines() end)
end
