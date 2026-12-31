-- Trackers/Base: the framework of the category trackers of M2 (SPEC-01 §9.12.1, SPEC-03 §7.12.1). Lua 5.1.
-- New in Azeroth Prestige.
--
-- A tracker registers itself with Trackers.Register(name, { switch, cat, start }) and is started at PLAYER_LOGIN
-- (ns.OnEnable, after Ledger:Start) only while its switch is on. It listens to the game through tracker:Listen, reads
-- the client only through ns.Compat and ns.Restrictions, and hands every Prestige event to tracker:Record, which
-- checks the switch, the category of the rule, the contextKey, the context fields and the one-time key, then calls
-- Ledger:Record. The Ledger adds the context fields pl, gmx and dy, gives the anti-boost verdict (Domain/Boost.lua)
-- and applies the anti-alt rule (SPEC-02 §8.5); Trackers.IsAlt is there for the trackers with counterparties (M5).
--
-- A tracker that compares the game with a saved baseline asks tracker:HasKey() before it moves it: without a character
-- key the ledger refuses the event, and a baseline moved first would lose it for ever (ADR 0021, point 3). The tracker's
-- def.retry looks again once the character is registered.
--
-- With the switch off a tracker registers no game event, runs no handler, writes no state and records nothing
-- (ADR 0017): the switch is read at the start and again at every event and every Record.
local _, ns = ...
local Trackers = {}
ns.Trackers, ns.modules = Trackers, ns.modules or {}
ns.modules.Trackers = Trackers

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, tostring, select, setmetatable, pcall = type, pairs, ipairs, tostring, select, setmetatable,
	pcall
local mathFloor, huge = math.floor, math.huge
local concat, tsort = table.concat, table.sort

Trackers.MAX_KEY = 64   -- SPEC-04 §10.5: a contextKey has at most 64 bytes

-- The kinds of contextKey of SPEC-03 §7.12 and how their parts are joined: n = the number of parts of the subject,
-- sep = the separator before each part after the first, occ = an optional occurrence after "#" (SPEC-04 §10.5).
Trackers.KINDS = {
	enc = { n = 1 }, inst = { n = 1 }, wk = { n = 1 },                            -- Delver
	q = { n = 1 }, qr = { n = 2, sep = "@" }, rep = { n = 2 }, st = { n = 1 },    -- Adventurer
	lg = { n = 1 }, area = { n = 1 }, ov = { n = 1 }, zone = { n = 1 }, cont = { n = 1 },
	node = { n = 1 }, sec = { n = 1 },                                            -- Pathfinder
	sk = { n = 2 }, skm = { n = 1 }, rc = { n = 1, occ = true },                  -- Artisan
}

-- The context fields a tracker of M2 may set (SPEC-03 §7.12.1: M2 adds no context field), plus pl and gmx, which the
-- Ledger fills when they are missing (the backfill sets pl = l, Q27).
Trackers.CONTEXT = { l = true, d = true, g = true, r = true, v = true, s = true, sec = true, rs = true, lp = true,
	pl = true, gmx = true }

local registry, order = {}, {}
Trackers.started = false

local function note(level, fmt, ...)
	local Log = ns.Log
	if Log and Log[level] then Log[level]("Trackers", fmt, ...) end
end

local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end

local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end

local function sortedCounts(counts)
	local out = {}
	for reason, n in pairs(counts) do out[#out + 1] = reason .. " " .. n end
	tsort(out)
	return #out > 0 and concat(out, ", ") or "none"
end

---------------------------------------------------------------------------------------------------------------------
-- Pure helpers
---------------------------------------------------------------------------------------------------------------------
-- nil when k is a valid contextKey (SPEC-04 §10.5), else the reason: a string of at most 64 bytes, "<kind>:<id>",
-- no control character (so no "\31"), "#" at most once and only as the separator of the occurrence.
function Trackers.CheckKey(k)
	if type(k) ~= "string" then return "not a string" end
	if k == "" or #k > Trackers.MAX_KEY then return "bad length" end
	if k:find("%c") then return "control character" end
	local _, hashes = k:gsub("#", "")
	if hashes > 1 then return "more than one #" end
	if not k:find("^%l+:[^#]") then return "not <kind>:<id>" end
	if hashes == 1 and k:find("#$") then return "empty occurrence" end
	return nil
end

-- A part of a key: an integer >= 0, or a short word of letters, digits and "_" (a chain or secret id, a hash).
local function part(v)
	if finite(v) and v >= 0 and v == mathFloor(v) then return ("%d"):format(v) end
	if type(v) == "string" and v:find("^[%w_]+$") then return v end
	return nil
end

-- Trackers.Key("enc", 1234) -> "enc:1234"; Key("qr", 812, t) -> "qr:812@<t>"; Key("rep", 69, 6) -> "rep:69:6";
-- Key("rc", 2329, "a1b2c3d4") -> "rc:2329#a1b2c3d4" (the occurrence is optional). nil, reason otherwise:
-- "BAD_KIND", "BAD_PART" or "BAD_KEY".
function Trackers.Key(kind, ...)
	local spec = Trackers.KINDS[kind]
	if not spec then return nil, "BAD_KIND" end
	local n = select("#", ...)
	if n < spec.n or n > spec.n + (spec.occ and 1 or 0) then return nil, "BAD_PART" end
	local parts = { kind, ":" }
	for i = 1, n do
		local p = part((select(i, ...)))
		if not p then return nil, "BAD_PART" end
		if i > 1 then parts[#parts + 1] = (i > spec.n) and "#" or (spec.sep or ":") end
		parts[#parts + 1] = p
	end
	local k = concat(parts)
	if Trackers.CheckKey(k) then return nil, "BAD_KEY" end
	return k
end

-- nil when every field of the context c is one a tracker of M2 may set, with a finite number, a string or a boolean;
-- else the name of the first bad field. With counterpart = true (a rule with a counterpart, M5) the field o, the
-- counterpart's charKey, is allowed too: the Ledger voids the event ("ALT") when o is one of this account's characters.
function Trackers.CheckContext(c, counterpart)
	if c == nil then return nil end
	if type(c) ~= "table" then return "c" end
	for key, v in pairs(c) do
		if not Trackers.CONTEXT[key] and not (counterpart and key == "o") then return tostring(key) end
		local t = type(v)
		if not (finite(v) or t == "string" or t == "boolean") then return tostring(key) end
	end
	return nil
end

-- The anti-alt rule (SPEC-02 §8.5): true when x, a charKey or a GUID, is one of this account's characters.
function Trackers.IsAlt(x)
	return ns.Config ~= nil and ns.Config:IsMyChar(x) == true
end

---------------------------------------------------------------------------------------------------------------------
-- Registry
---------------------------------------------------------------------------------------------------------------------
local Tracker = {}
Tracker.__index = Tracker
Trackers.Tracker = Tracker

local CATEGORY = {}
for _, cat in ipairs(ns.Ladder.CATEGORIES) do CATEGORY[cat] = true end

-- Adds the tracker `name` (lower case letters) with def = { switch, cat, start = function(self) end,
-- retry = function(self) end }; retry (optional) runs when the character is registered after a HasKey that said no.
-- Returns the tracker, or nil, reason: "DUP" for a name already registered, "BAD_TRACKER" for a bad name or definition.
function Trackers.Register(name, def)
	if type(name) ~= "string" or not name:find("^%l+$") or type(def) ~= "table" then return nil, "BAD_TRACKER" end
	if registry[name] then return nil, "DUP" end
	if type(def.switch) ~= "string" or not CATEGORY[def.cat] then return nil, "BAD_TRACKER" end
	if def.start ~= nil and type(def.start) ~= "function" then return nil, "BAD_TRACKER" end
	if def.retry ~= nil and type(def.retry) ~= "function" then return nil, "BAD_TRACKER" end
	local tracker = setmetatable({
		name = name, switch = def.switch, cat = def.cat, def = def,
		events = LibStub("AceEvent-3.0"):Embed({}),
		listening = {},      -- event -> true: the game events registered
		handlers = {},       -- event -> { fn, unit }
		counts = { events = 0, recorded = 0, voided = 0, errors = 0 },
		refused = {},        -- reason -> count: the Records that did not reach the ledger, or that it refused
		skipped = {},        -- reason -> count: the game events that were not eligible (Skip)
		waiting = false,     -- HasKey said no: def.retry runs when the character is registered
		session = nil,       -- the state of the session in read-only mode
	}, Tracker)
	registry[name] = tracker
	order[#order + 1] = name
	if ns.addon and ns.addon.AddDebugSection then
		ns.addon:AddDebugSection("Tracker " .. name, function() return tracker:DebugLines() end)
	end
	if Trackers.started then tracker:Start() end   -- registered after the login (tests, a late module)
	return tracker
end

function Trackers.Get(name) return registry[name] end

-- The names in the order of registration.
function Trackers.Names()
	local out = {}
	for i, name in ipairs(order) do out[i] = name end
	return out
end

-- Starts every registered tracker whose switch is on (ns.OnEnable, at PLAYER_LOGIN, after Ledger:Start).
function Trackers.StartAll()
	Trackers.started = true
	for _, name in ipairs(order) do registry[name]:Start() end
end

---------------------------------------------------------------------------------------------------------------------
-- A tracker
---------------------------------------------------------------------------------------------------------------------
-- true while the tracker's switch is on, read at every call.
function Tracker:On()
	return ns.Features ~= nil and ns.Features.On(self.switch) == true
end

-- Runs def.start once, only with the switch on; an error goes to the log. Returns true when the tracker runs.
function Tracker:Start()
	if self.running then return true end
	if not self:On() then return false end
	self.running = true
	if self.def.start then
		local ok, err = pcall(self.def.start, self)
		if not ok then
			self.counts.errors = self.counts.errors + 1
			note("Error", "%s: start failed: %s", self.name, tostring(err))
		end
	end
	return true
end

-- Registers the game event `event`; fn(...) gets the event's arguments, only while the switch is on, under pcall (an
-- error goes to Log.Error, never out). With `unit`, only the events whose first argument is that unit (AceEvent has no
-- RegisterUnitEvent); a secret unit is left out. An event the client does not have: Log.Warn and false. With the
-- switch off: false, nothing registered.
function Tracker:Listen(event, fn, unit)
	if type(event) ~= "string" or type(fn) ~= "function" then return false end
	if not self:On() then return false end
	self.handlers[event] = { fn = fn, unit = unit }
	if self.listening[event] then return true end
	local tracker = self
	local ok = pcall(self.events.RegisterEvent, self.events, event, function(_, ...)
		tracker:Dispatch(event, ...)
	end)
	if not ok then
		self.handlers[event] = nil
		note("Warn", "%s: event %s could not be registered", self.name, event)
		return false
	end
	self.listening[event] = true
	return true
end

-- Runs the handler of `event` (the frame of AceEvent calls it; tests may too).
function Tracker:Dispatch(event, ...)
	local h = self.handlers[event]
	if not h or not self:On() then return end
	if h.unit ~= nil then
		local unit = ...
		if Safe.IsSecret(unit) or unit ~= h.unit then return end   -- a secret one raises when compared
	end
	self.counts.events = self.counts.events + 1
	local ok, err = pcall(h.fn, ...)
	if not ok then
		self.counts.errors = self.counts.errors + 1
		note("Error", "%s: %s failed: %s", self.name, event, tostring(err))
	end
end

-- true when the character has a key, so the ledger can take what is recorded now. When it has none (the client has not
-- said who the player is, and nothing is saved) the caller leaves its baseline as it is, and def.retry looks again later.
function Tracker:HasKey()
	if ns.Config ~= nil and ns.Config:MyCharKey() ~= nil then return true end
	self.waiting = true
	self:Skip("NO_CHARKEY")
	return false
end

-- What HasKey put off, once the character is registered.
local function retry(self)
	if not self.waiting then return end
	self.waiting = false
	if not self.def.retry or not self:On() then return end
	local ok, err = pcall(self.def.retry, self)
	if not ok then
		self.counts.errors = self.counts.errors + 1
		note("Error", "%s: retry failed: %s", self.name, tostring(err))
	end
end

local function refuse(self, reason, ruleId)
	self.refused[reason] = (self.refused[reason] or 0) + 1
	note("Debug", "%s: %s not recorded: %s", self.name, tostring(ruleId), reason)
	return nil, reason
end

-- true when the one-time key ruleId:subject is consumed (Ledger:IsConsumed).
function Tracker:Consumed(ruleId, subject)
	return ns.Ledger:IsConsumed(ruleId, subject)
end

-- Hands a Prestige event to the ledger: the switch is on, ruleId is a rule of the tracker's category, k is a valid
-- contextKey, c has only the context fields of Trackers.CONTEXT, and a one-time rule is not consumed yet; then
-- Ledger:Record(ruleId, k, c, opts), which adds pl, gmx and dy and the anti-boost verdict. Returns the event the
-- ledger added, or nil, reason: "OFF_SWITCH" | "NO_RULE" | "WRONG_CAT" | "BAD_KEY" | "BAD_CONTEXT" | "CONSUMED", or
-- the reason of the ledger ("DUP", "ONCE", "READONLY", ...).
function Tracker:Record(ruleId, k, c, opts)
	if not self:On() then return refuse(self, "OFF_SWITCH", ruleId) end
	local Ruleset = ns.Ruleset
	local rule = type(ruleId) == "string" and Ruleset.Rule(Ruleset.Current() or 1, ruleId) or nil
	if not rule then return refuse(self, "NO_RULE", ruleId) end
	if rule.cat ~= self.cat then return refuse(self, "WRONG_CAT", ruleId) end
	if Trackers.CheckKey(k) then return refuse(self, "BAD_KEY", ruleId) end
	if Trackers.CheckContext(c, rule.counterpart == true) then return refuse(self, "BAD_CONTEXT", ruleId) end
	if rule.once and self:Consumed(ruleId, ns.Ledger.Subject(k)) then return refuse(self, "CONSUMED", ruleId) end
	local ev, reason = ns.Ledger:Record(ruleId, k, c, opts)
	if not ev then return refuse(self, reason or "LEDGER", ruleId) end
	self.counts.recorded = self.counts.recorded + 1
	if ev.why ~= nil then self.counts.voided = self.counts.voided + 1 end
	return ev
end

-- A game event that was not eligible (SPEC-03 §7.12.1): only a counter per reason, for /azp debug.
function Tracker:Skip(reason)
	reason = type(reason) == "string" and reason ~= "" and reason or "OTHER"
	self.skipped[reason] = (self.skipped[reason] or 0) + 1
end

-- The saved state of the tracker, CharDB.trackers[name], created when missing. A part of the wrong type comes back
-- empty, with an issue in Config.issues. In read-only mode, and with the switch off, a table of the session that is
-- never saved (a copy of the saved one in read-only mode).
function Tracker:State()
	local Config = ns.Config
	local db = Config and Config:Char()
	local readOnly = Config and Config:IsReadOnly("char")
	if not self:On() or not db or readOnly then
		if not self.session then
			local saved = db and type(db.trackers) == "table" and db.trackers[self.name]
			self.session = (readOnly and type(saved) == "table") and copy(saved) or {}
		end
		return self.session
	end
	self.session = nil
	if type(db.trackers) ~= "table" then db.trackers = {} end
	local mine = db.trackers[self.name]
	if mine ~= nil and type(mine) ~= "table" then
		if Config.Issue then Config.Issue(("char.trackers.%s: reset (expected table, got %s)"):format(self.name,
			type(mine))) end
		mine = nil
	end
	if mine == nil then
		mine = {}
		db.trackers[self.name] = mine
	end
	return mine
end

-- English lines without player names: the switch, the game events registered, the events recorded in the ledger,
-- the refusals and the skipped game events by reason.
function Tracker:DebugLines()
	local events = {}
	for event in pairs(self.listening) do events[#events + 1] = event end
	tsort(events)
	local c = self.counts
	return {
		("Switch %s: %s%s"):format(self.switch, self:On() and "on" or "off", self.running and ", running" or ""),
		"Game events: " .. (#events > 0 and concat(events, ", ") or "none"),
		("Handled %d, recorded %d (%d voided), errors %d"):format(c.events, c.recorded, c.voided, c.errors),
		"Not recorded: " .. sortedCounts(self.refused),
		"Skipped: " .. sortedCounts(self.skipped),
	}
end

if ns.Bus then
	ns.Bus:On("CHARACTER_REGISTERED", function()
		for _, name in ipairs(order) do retry(registry[name]) end
	end)
end

ns.OnEnable(function() Trackers.StartAll() end)
