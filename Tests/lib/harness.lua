-- Adapted from Azeroth Accord (Tests/lib/harness.lua), same owner, GPL-3.0 (ADR 0013).
-- The Lua side of the offline test harness. Tests/run_tests.py loads this chunk with a config table and calls H.run().
--
-- Two Lua "worlds" live in one Lua 5.1 state (lupa.lua51):
--   * the harness (this file, the assertion library, the test files' own helpers) runs in the real globals;
--   * the "game" (mock client, Ace3, the addon) runs in the table E, its global environment, via setfenv.
-- Booting empties E in place and fills it again, so a test that holds `_G` or `Mock` keeps a valid reference, while a
-- value copied out of the game before a reload goes stale, as it would after a real /reload.
--
-- Boot order, as the client does it: the mock client, the addon files in TOC order (each called with the addon name
-- and its private namespace table), the SavedVariables, ADDON_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD.
--
-- SavedVariables live on a fake disk (Mock.world.disk), written as text at logout and read back at the next boot: one
-- slot for the account-wide variables, one per character for the per-character ones, as the client does: "Name-Realm", or
-- "Name-Surname" on WoW Forever (seen in game, 2026-12-27).
--
-- Tests see the addon's private namespace as `NS` (also Mock.ns): the addon creates no global of its own
-- (SPEC-01 §9.7). The network simulator of the client-to-client tests is Tests/sim/sim.lua (T.sim, M4.7).
local cfg = ...

local H = {
	addonName = cfg.addonName,
	tocFields = cfg.tocFields,
	validEvents = cfg.events,
	zcompress = cfg.zcompress,
	zdecompress = cfg.zdecompress,
	bitop = cfg.bitop,   -- (op 1 and / 2 or / 3 xor, a, b) -> unsigned 32-bit result
	traceback = debug.traceback,
	os = os,
}

local E, Mock = {}, {}
H.E, H.Mock = E, Mock

local T = assert(loadstring(cfg.readfile(cfg.assertPath), "@Tests/lib/assert.lua"))()

local STD_GLOBALS = {
	"assert", "error", "ipairs", "pairs", "next", "pcall", "xpcall", "select", "tonumber", "tostring", "type", "unpack",
	"rawget", "rawset", "rawequal", "setmetatable", "getmetatable", "getfenv", "setfenv", "collectgarbage", "newproxy",
}

local function copyTable(t)
	local c = {}
	for k, v in pairs(t) do c[k] = v end
	return c
end

-- The text of a file without a UTF-8 byte order mark.
local function readSource(path)
	local source = cfg.readfile(path)
	if source:sub(1, 3) == "\239\187\191" then source = source:sub(4) end
	return source
end

-- `cache` (path -> compiled chunk) is for the worlds of the simulator: a file is compiled once and its chunk run again in
-- each of them. Setting its environment before a run does not touch what an earlier run made: a function keeps the
-- environment of the function that made it.
local function loadChunk(path, display, env, cache)
	local chunk = cache and cache[path]
	if not chunk then
		local err
		chunk, err = loadstring(readSource(path), "@" .. display)
		if not chunk then error(err, 0) end
		if cache then cache[path] = chunk end
	end
	setfenv(chunk, env or E)
	return chunk
end

-- SavedVariables ---------------------------------------------------------------------------------------------------
-- As the client writes them: a table literal per variable. Functions, userdata (secret values) and cycles cannot be
-- saved; the client drops them silently, the harness fails, because it is always a bug in the addon.
local function serialize(value, path, seen)
	local t = type(value)
	if t == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error("SavedVariables: " .. path .. " is not a finite number", 0)
		end
		return string.format("%.17g", value)
	elseif t == "string" then
		return string.format("%q", value)
	elseif t == "boolean" then
		return tostring(value)
	elseif t == "table" then
		seen = seen or {}
		if seen[value] then error("SavedVariables: " .. path .. " is a circular table", 0) end
		seen[value] = true
		local keys = {}
		for k in pairs(value) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b)
			if ta ~= tb then return ta < tb end
			if ta == "number" or ta == "string" then return a < b end
			return tostring(a) < tostring(b)
		end)
		local parts = {}
		for _, k in ipairs(keys) do
			local kt = type(k)
			if kt ~= "string" and kt ~= "number" and kt ~= "boolean" then
				error("SavedVariables: " .. path .. " has a key of type " .. kt, 0)
			end
			parts[#parts + 1] = "[" .. serialize(k, path .. ".<key>", seen) .. "]="
				.. serialize(value[k], path .. "." .. tostring(k), seen)
		end
		seen[value] = nil
		return "{" .. table.concat(parts, ",") .. "}"
	end
	error("SavedVariables: " .. path .. " is a " .. t .. ", which cannot be saved", 0)
end
H.serialize = serialize

local function deserialize(text)
	local chunk = assert(loadstring("return " .. text, "=SavedVariables"))
	setfenv(chunk, {})
	return chunk()
end

local function characterKey(Mock)
	local player = Mock.world.player
	if player.realm == "" then return player.name .. "-" .. (player.surname or "") end
	return player.name .. "-" .. player.realm
end

local function disk(Mock)
	local d = Mock.world.disk
	if not d then
		d = { account = {}, chars = {} }
		Mock.world.disk = d
	end
	return d
end

-- The texts on the fake disk that the client would load for the current character: { VariableName = text }.
local function savedForCharacter(Mock)
	local d, out = disk(Mock), {}
	for name, text in pairs(d.account) do out[name] = text end
	for name, text in pairs(d.chars[characterKey(Mock)] or {}) do out[name] = text end
	return out
end

-- Puts SavedVariables on the fake disk before the addon loads (a setup of before_boot or T.boot), for example an old
-- schema: Mock.SetSavedVariables{ AzerothPrestigeDB = { schema = 0 } }. A per-character variable goes to the slot of
-- the current character; each name must be declared by the TOC.
local function setSavedVariables(Mock, values)
	local scope = {}
	for _, name in ipairs(cfg.accountVars) do scope[name] = "account" end
	for _, name in ipairs(cfg.charVars) do scope[name] = "char" end
	local d = disk(Mock)
	for name, value in pairs(values) do
		if not scope[name] then error("SetSavedVariables: the TOC does not declare " .. tostring(name), 2) end
		local slot = d.account
		if scope[name] == "char" then
			local key = characterKey(Mock)
			d.chars[key] = d.chars[key] or {}
			slot = d.chars[key]
		end
		slot[name] = serialize(value, name)
	end
end

-- Boot ---------------------------------------------------------------------------------------------------------------
-- Builds a client and loads the addon.
--   opts.carry     keep Mock.world (clock, player, group, chat, errors, disk): true on /reload and relog
--   opts.setups    functions called with Mock after the mock client is built, before the addon loads
--   opts.isReload  second argument of PLAYER_ENTERING_WORLD
-- Mock.world.beforeWorld, a function a test or a setup leaves there, runs once between PLAYER_LOGIN and
-- PLAYER_ENTERING_WORLD. Mock.world.afterLoad, a function(ns), runs at every boot when the addon's files are loaded and
-- before ADDON_LOADED: a test of one module puts there what keeps another one quiet.
--   opts.cache     compiled chunks shared between worlds (loadChunk)
--   opts.skip      function(fileName) -> true to leave out a file of the addon
--   opts.noGlobals no Mock.NewGlobals: the copy of all the globals is too much for a thousand worlds
local function bootWorld(E, Mock, reload, relog, opts)
	local world = opts.carry and Mock.world or {}

	setmetatable(E, nil)
	for k in pairs(E) do rawset(E, k, nil) end
	for k in pairs(Mock) do Mock[k] = nil end
	Mock.world = world

	E._G = E
	for _, name in ipairs(STD_GLOBALS) do E[name] = _G[name] end
	E.string, E.table, E.math, E.coroutine = copyTable(string), copyTable(table), copyTable(math), copyTable(coroutine)
	E.loadstring = function(source, name)
		local chunk, err = loadstring(source, name)
		if chunk then setfenv(chunk, E) end
		return chunk, err
	end

	for _, file in ipairs(cfg.mockFiles) do
		loadChunk(file.path, file.name, E, opts.cache)(Mock, H)
	end
	Mock.Reload = reload
	Mock.Relog = relog
	Mock.SetSavedVariables = function(values) return setSavedVariables(Mock, values) end
	Mock.player.loggedIn = false

	for _, setup in ipairs(opts.setups or {}) do setup(Mock, E) end

	local ns = {}
	Mock.ns = ns
	Mock.loadedFiles = {}
	local sourcePaths = {}
	-- The text of a file of the addon as it was loaded ("AzerothPrestige/Core/Init.lua"), for the source audits;
	-- nil for a name that was not loaded.
	function Mock.ReadSource(name)
		local path = sourcePaths[name]
		return path and readSource(path) or nil
	end

	local before   -- the globals that existed before the first file of the addon itself ran
	local libsPrefix = cfg.addonName .. "/Libs/"
	for _, entry in ipairs(cfg.plan) do
		if not (opts.skip and opts.skip(entry.name)) then
			if not opts.noGlobals and not before and entry.name:sub(1, #libsPrefix) ~= libsPrefix then before = copyTable(E) end
			Mock.loadedFiles[#Mock.loadedFiles + 1] = entry.name
			if entry.path then
				sourcePaths[entry.name] = entry.path
				loadChunk(entry.path, entry.name, E, opts.cache)(cfg.addonName, ns)
			else
				local chunk, err = loadstring(entry.code, "@" .. entry.name)
				if not chunk then error(err, 0) end
				setfenv(chunk, E)
				chunk(cfg.addonName, ns)
			end
		end
	end

	-- The globals created since the addon's own files started to load (login included), sorted.
	function Mock.NewGlobals()
		local names = {}
		for name in pairs(E) do
			if before and before[name] == nil then names[#names + 1] = tostring(name) end
		end
		table.sort(names)
		return names
	end

	-- The feature switches (Core/Features.lua) a test turns on or off: a setup writes
	-- Mock.features = { network = true }, and it holds from before ADDON_LOADED, through /reload too (Mock.world).
	if Mock.features then world.features = Mock.features end
	for name, on in pairs(world.features or {}) do
		if not ns.Features or type(ns.Features[name]) ~= "boolean" then
			error("Mock.features: there is no feature switch called " .. tostring(name), 0)
		end
		ns.Features[name] = on
	end

	if world.afterLoad then world.afterLoad(ns) end

	Mock.savedText = savedForCharacter(Mock)
	for name, text in pairs(Mock.savedText) do E[name] = deserialize(text) end

	Mock.Fire("ADDON_LOADED", cfg.addonName)
	Mock.player.loggedIn = true
	Mock.Fire("PLAYER_LOGIN")
	local beforeWorld = world.beforeWorld
	world.beforeWorld = nil
	if beforeWorld then beforeWorld() end
	Mock.Fire("PLAYER_ENTERING_WORLD", not opts.isReload, opts.isReload == true)
end

function H.boot(opts)
	bootWorld(E, Mock, H.reload, H.relog, opts or {})
end

-- Logout: PLAYER_LOGOUT, then the SavedVariables are written to the fake disk (a variable that is nil is removed).
local function logoutWorld(E, Mock)
	Mock.Fire("PLAYER_LOGOUT")
	local function write(names)
		local slot = {}
		for _, name in ipairs(names) do
			local value = E[name]
			if value ~= nil then slot[name] = serialize(value, name) end
		end
		return slot
	end
	local account, char = write(cfg.accountVars), write(cfg.charVars)   -- all of it first: an error writes nothing
	local d = disk(Mock)
	d.account, d.chars[characterKey(Mock)] = account, char
end

function H.logout() logoutWorld(E, Mock) end

-- A client that stands on its own, with a game environment and a mock of its own, for the network simulator
-- (Tests/sim/sim.lua, M4.7): nothing is swapped, its functions keep their own tables.
--   w:boot(opts)   as H.boot; with opts.carry the world (clock, chat, saved data) stays
--   w:logout()     as H.logout
function H.newWorld()
	local w = { E = {}, Mock = {} }
	local function again() error("a world of the simulator is reloaded by the simulator", 2) end
	function w:boot(opts) bootWorld(self.E, self.Mock, again, again, opts or {}) end
	function w:logout() logoutWorld(self.E, self.Mock) end
	return w
end

-- /reload: logout, then the Lua state rebuilt with the same character; the world (time, player, group, chat) is
-- untouched.
function H.reload()
	H.logout()
	H.boot({ carry = true, isReload = true })
end

-- Logout, `away` seconds out of the game, and a new login (not a /reload). `change` runs while out of the game, on the
-- world only: changing Mock.player.name or .realm there logs in with another character of the same account, which has
-- its own per-character SavedVariables.
function H.relog(away, change)
	H.logout()
	Mock.StepClock(away or 0)
	if change then change() end
	H.boot({ carry = true })
end

-- Two clients in one test (M4.5). Everything of a client is in E and Mock, whose functions never keep another table: so a
-- client is put aside by keeping what the two tables hold, and comes back when that is put in them again. Each one has its
-- own clock, chat, group and saved data; who carries the messages from one to the other is the test.
--   local first = T.client()             the client that runs, as a handle
--   local second = T.newClient(setup)    boots another one, with the setups of the test and this one; it runs now
--   T.switchTo(first)                    the other one waits, this one runs
local running
local function putAside()
	running.E, running.Mock, running.meta = copyTable(E), copyTable(Mock), getmetatable(E)
end

function H.switchTo(client)
	if client == running then return end
	putAside()
	setmetatable(E, nil)
	for k in pairs(E) do rawset(E, k, nil) end
	for k in pairs(Mock) do Mock[k] = nil end
	for k, v in pairs(client.E) do rawset(E, k, v) end
	for k, v in pairs(client.Mock) do Mock[k] = v end
	setmetatable(E, client.meta)
	running, client.E, client.Mock = client, nil, nil
end

-- Test files -------------------------------------------------------------------------------------------------------
-- Test files see: the assertion library, Mock, NS, the game's globals, and (while the game is not built, e.g. when the
-- file is first loaded) the plain Lua library.
local plainLua = { string = true, table = true, math = true, coroutine = true }
for _, name in ipairs(STD_GLOBALS) do plainLua[name] = true end

local testEnv = setmetatable({ T = T, Mock = Mock }, {
	__index = function(_, key)
		local v = T[key]
		if v ~= nil then return v end
		if key == "NS" then return Mock.ns end
		v = E[key]
		if v == nil and plainLua[key] then return _G[key] end
		return v
	end,
	__newindex = function(_, key, value) E[key] = value end,
})

-- The function and namespace paths of the WoW Forever API dump ({ ["C_Timer.After"] = true, ... }), or nil when the dump
-- is not next to the repository (CI): a test that needs it logs that it was skipped.
T.apiDump = cfg.apiNames

-- true when the long scenarios run too (run_tests.py --long, or AZPRES_LONG=1; the "Long tests" workflow): a test
-- checks it and logs that it was skipped otherwise.
T.long = cfg.long == true

-- A saved table of Tests/fixtures/<name>.lua (SPEC-04 §10.6 point 7: the data of an older schema), a fresh copy at
-- every call. The file is a plain table literal after `return`, evaluated with no globals at all.
T.fixture = function(name)
	if type(name) ~= "string" or not name:find("^[%w_]+$") then error("T.fixture: bad name " .. tostring(name), 2) end
	local path = cfg.fixturesDir .. "/" .. name .. ".lua"
	local ok, source = pcall(readSource, path)
	if not ok then error("T.fixture: cannot read Tests/fixtures/" .. name .. ".lua", 2) end
	local chunk, err = loadstring(source, "@Tests/fixtures/" .. name .. ".lua")
	if not chunk then error(err, 2) end
	setfenv(chunk, {})
	return chunk()
end

-- The text of a document of docs/ (e.g. "specs/SPEC-03-activity-catalog.md"), for the tests that check the code
-- against the specification (Tests/test_ruleset.lua reads the rule ids of SPEC-03). Only .md files under docs/, and the
-- .html prototypes (Tests/test_celebration_views.lua reads the timeline of docs/prototypes/celebrations.html).
T.doc = function(path)
	if type(path) ~= "string" or path:find("..", 1, true)
		or not (path:find("^[%w_%-/]+%.md$") or path:find("^prototypes/[%w_%-]+%.html$")) then
		error("T.doc: bad path " .. tostring(path), 2)
	end
	local ok, source = pcall(readSource, cfg.docsDir .. "/" .. path)
	if not ok then error("T.doc: cannot read docs/" .. path, 2) end
	return source
end

-- The bytes of a file of the addon's media, from the path the client would use
-- ("Interface\\AddOns\\AzerothPrestige\\Media\\..."), with the same case; nil when there is no such file.
T.media = function(path)
	local prefix = "Interface\\AddOns\\" .. cfg.addonName .. "\\Media\\"
	if type(path) ~= "string" or path:sub(1, #prefix) ~= prefix or path:find("..", 1, true) then
		error("T.media: bad path " .. tostring(path), 2)
	end
	local ok, data = pcall(cfg.readfile, cfg.mediaDir .. "/" .. path:sub(#prefix + 1):gsub("\\", "/"))
	if ok then return data end
	return nil
end

-- tools/gen_content.py on an export text and the Data sources { Encounters = text, Quests = ..., Zones = ...,
-- Secrets = ..., Professions = ... }: { ok = true, files = { [name] = new text of what changed }, report = { line } },
-- or { ok = false, error = text } (Tests/run_tests.py runs the Python function; M2.10).
T.genContent = function(exportText, sources)
	return cfg.genContent(exportText, sources)
end

-- An event name outside Bus.EVENTS is a warning in the game and an error here (SPEC-01 §9.7.4): the message for the
-- test that used one, or nil. The library keeps it in bus.errors with kind = "unknown", but only the last ten errors:
-- Core/EventBus.lua also counts them. A test that uses one on purpose empties errors and sets unknownCount to 0.
T.unknownEvents = function(bus)
	if not bus then return nil end
	local found = {}
	for _, entry in ipairs(bus.errors or {}) do
		if entry.kind == "unknown" then found[#found + 1] = entry.message end
	end
	local count = bus.unknownCount or 0
	if #found == 0 and count == 0 then return nil end
	if #found == 0 then found[1] = bus.lastUnknown end
	return ("the bus was used with an event that is not in Bus.EVENTS (%d): %s"):format(math.max(count, #found),
		table.concat(found, ", "))
end

local currentSetups = {}
T.log = function(...)
	local parts = { ... }
	for i = 1, select("#", ...) do parts[i] = tostring(parts[i]) end
	cfg.log("    " .. table.concat(parts, " ") .. "\n")
end

-- Boots a fresh client again inside a test (new world), keeping the setups of the enclosing groups. skip(fileName) -> true
-- leaves out a file of the addon.
T.boot = function(extraSetup, skip)
	local setups = { unpack(currentSetups) }
	if extraSetup then setups[#setups + 1] = extraSetup end
	H.boot({ setups = setups, skip = skip })
end

T.client = function() return running end
T.switchTo = H.switchTo
T.newClient = function(extraSetup)
	putAside()
	running = {}
	T.boot(extraSetup)
	return running
end

-- The network simulator (Tests/sim/sim.lua, M4.7), loaded when a test first asks for it.
local sim
T.sim = function()
	if not sim then sim = assert(loadstring(readSource(cfg.simPath), "@Tests/sim/sim.lua"))(H, T) end
	return sim
end

local function matchesFilter(name)
	local filter = cfg.filter
	return filter == "" or name:lower():find(filter:lower(), 1, true) ~= nil
end

local function handler(err)
	return { message = tostring(err), trace = debug.traceback("", 2) }
end

local function runTest(fullName, setups, fn, totals)
	currentSetups, running = setups, {}
	local ok, failure = xpcall(function()
		H.boot({ setups = setups })
		fn()
		local errors = Mock.errors
		if #errors > 0 then
			local extra = #errors > 1 and (" (+" .. (#errors - 1) .. " more)") or ""
			error("Lua error caught by the client's error handler" .. extra .. ": " .. errors[1].message .. "\n"
				.. errors[1].trace, 0)
		end
		local unknown = T.unknownEvents(Mock.ns and Mock.ns.Bus)
		if unknown then error(unknown, 0) end
	end, handler)
	if ok then
		totals.passed = totals.passed + 1
		cfg.log("  ok    " .. fullName .. "\n")
	else
		totals.failed = totals.failed + 1
		cfg.log("  FAIL  " .. fullName .. "\n")
		for line in (failure.message .. "\n"):gmatch("(.-)\n") do
			if line ~= "" then cfg.log("          " .. line .. "\n") end
		end
		if cfg.verbose then
			cfg.log("          " .. failure.trace:gsub("\n", "\n          ") .. "\n")
		end
	end
end

local function walk(node, path, setups, fileName, totals)
	local own = { unpack(setups) }
	for _, s in ipairs(node.setups) do own[#own + 1] = s end
	for _, child in ipairs(node.children) do
		local childPath = path
		if child.name ~= "" then childPath = (path ~= "" and path .. " > " or "") .. child.name end
		if child.kind == "group" then
			walk(child, childPath, own, fileName, totals)
		else
			local full = fileName .. " > " .. childPath
			if matchesFilter(full) then
				runTest(childPath, own, child.fn, totals)
			end
		end
	end
end

-- Runs every test file; returns passed, failed, files.
function H.run()
	local totals = { passed = 0, failed = 0 }
	local files = 0
	for _, file in ipairs(cfg.testFiles) do
		local root = T._reset()
		local ok, err = pcall(function() loadChunk(file.path, file.name, testEnv)() end)
		cfg.log(file.name .. "\n")
		files = files + 1
		if not ok then
			totals.failed = totals.failed + 1
			cfg.log("  FAIL  (could not load the file)\n          " .. tostring(err) .. "\n")
		else
			walk(root, "", {}, file.name, totals)
		end
	end
	if totals.passed + totals.failed == 0 then
		cfg.log(cfg.filter ~= "" and ("No test matches '" .. cfg.filter .. "'.\n") or "No tests found.\n")
	end
	return totals.passed, totals.failed, files
end

return H
