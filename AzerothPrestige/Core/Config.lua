-- Config: the two SavedVariables, schema 2, defaults, validation, migrations, read-only mode and the account's own
-- characters (SPEC-01 §9.7.8, SPEC-04 §10.1, §10.2, §10.6, ADR 0006). Lua 5.1.
-- Adapted from Azeroth Accord (Core/Config.lua), same owner, GPL-3.0 (ADR 0013): the load, the migration runner, the
-- read-only copy, the rules by path, Get / Set, EstimateSize and the debug block come from there. Changed: the
-- field is `schema` (not `schemaVersion`), the variables and defaults are those of SPEC-04 §10, the ledger events are
-- validated and the broken ones set aside in `bad`, `myChars` and the character key are new; the account token, the
-- per-guild tables and the views are left out.
--
--   AzerothPrestigeDB      (account)   = { schema, myChars[charKey], settings, profiles[charKey] (M4.4) }
--   AzerothPrestigeCharDB  (character) = { schema, charKey, id, guid, played, createdAt, rv, points, peak, ledger,
--                                         compact, oneTime, boost, bad, settings, former (the deleted characters of this name) }
--
-- Load() runs at ADDON_LOADED (Init's OnInitialize) and does all its work on copies: the result goes back into the saved
-- tables at its end, both together, so a load that stops with an error has changed nothing (Config.loadError). Data
-- without a schema or with an older one is migrated first; data from a NEWER schema (or a failed migration) is never
-- rewritten: the addon goes on with the copy and refuses writes (Config:IsReadOnly). Missing defaults are added, values of
-- the wrong type are reset (or set aside in `bad`) and listed in Config.issues; nothing saved is thrown away.
-- UpdateCharacter() registers the character once the client has said who it is, and again when its key changes (Init asks
-- when azeroth-lib's Client tells it, at PLAYER_ENTERING_WORLD and a second later, ADR 0021). Game data is read through
-- ns.Compat only; the issues and the debug lines never hold a character name.
local ADDON, ns = ...
local Config = {}
ns.Config, ns.modules = Config, ns.modules or {}
ns.modules.Config = Config

local Safe = LibStub("AzerothLib-Safe-1.0")
local Client = LibStub("AzerothLib-Client-1.0")
local type, pairs, ipairs, pcall, tostring, next, select = type, pairs, ipairs, pcall, tostring, next, select
local mathFloor, huge, mathMax, mathMin = math.floor, math.huge, math.max, math.min
local tsort, concat, remove = table.sort, table.concat, table.remove

Config.SCHEMA = 2

-- Development build (SPEC-11 Q22). A checkout of the repository is one; the BigWigs packager comments out the block
-- between the debug markers below in every packaged build, so a release has DEV = false (tools/check_package.py).
Config.DEV = false
--@debug@
Config.DEV = true
--@end-debug@

Config.VARIABLES = { account = "AzerothPrestigeDB", char = "AzerothPrestigeCharDB" }
Config.SCOPES = { "account", "char" }   -- the load order: the account first, then the character (SPEC-04 §10.6)

-- The 8 categories in the fixed order of SPEC-02 (Data/Ladder.lua, M1.6, keeps the same order), and the ladder steps.
Config.CATEGORIES = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
Config.MAX_STEP = 104       -- 26 material ranks x 4 divisions (SPEC-02 §6.3)
Config.MAX_BAD = 100        -- entries kept in char.bad (SPEC-04 §10.3)
Config.CLOCK_DRIFT = 86400  -- seconds a saved event may be in the future before the report says so
Config.MAX_ISSUES = 50      -- Config.issues keeps the first ones; the rest are only counted

local function categories(value)
	local t = {}
	for _, cat in ipairs(Config.CATEGORIES) do t[cat] = value end
	return t
end

local peakDefault = categories(1)
peakDefault.GP = 1

Config.defaults = {
	account = {
		schema = Config.SCHEMA,
		myChars = {},        -- [charKey] = { guid, firstSeen, lastSeen, publicAlt, renamedTo }: the anti-alt rule (§8.5)
		settings = {},       -- the account's settings (M3)
	},
	char = {
		schema = Config.SCHEMA,
		-- charKey, guid, createdAt: nil until RegisterCharacter in the first session
		rv = 1,
		points = categories(0),   -- integers >= 0, a cache of the recompute (Domain/Ledger.lua, M1.8)
		peak = peakDefault,       -- ladder step 1..104 per category and for the Global, never lower
		ledger = {},              -- the events of SPEC-04 §10.4
		compact = {},             -- ["ruleId:subject"] = { n, pp, pv, t1, t2 }
		oneTime = {},             -- ["ruleId:subject"] = time it was used
		boost = { spans = {}, quests = {}, reps = {} },   -- the anti-boost state (Domain/Boost.lua, M1.9)
		trackers = {},            -- the state of the trackers, one table per tracker (Trackers/Base.lua, M2.2)
		bad = {},                 -- { why, at, from, e }: data that failed the validation, kept for debugging
		settings = {},            -- the character's settings (M3, M4)
	},
}

-- Rules by path (scope first). type: boolean | number | string | table | timestamp. number: minimum, maximum, integer, and
-- clamp = true (a finite number out of range or with a fraction is floored and clamped instead of reset: points and
-- peaks are never lowered for a rounding). string: pattern or patterns (any of the list), maxLen, values (the list of the
-- choices). optional: nil is allowed. A value that breaks its
-- rule is reset to its default (nil for optional values); with keepBad = true the old value goes to char.bad first.
-- timestamp: an integer epoch >= 0; one in the future is clamped to now.
Config.rules = {
	["account.schema"] = { type = "number", minimum = 0, integer = true },
	["account.myChars"] = { type = "table" },
	["account.settings"] = { type = "table" },
	-- M4.4: the profiles of the other players, [charKey] = one line of text (Domain/ProfileStore.lua, which checks each
	-- line when it reads it). Absent until the first one and with the switch "network" off, so it has no default (ADR 0017).
	["account.profiles"] = { type = "table", optional = true },
	["char.schema"] = { type = "number", minimum = 0, integer = true },
	-- The two forms of Config.CharKey: "Name-Realm", and "Name-Surname-Forever" of a WoW Forever character
	["char.charKey"] = { type = "string", optional = true, maxLen = 64,
		patterns = { "^[^%-]+%-[^%-]+$", "^[^%-]+%-[^%-]+%-Forever$" } },
	["char.guid"] = { type = "string", optional = true, maxLen = 64 },
	-- The character's own id (Config:SetAsideFormer, D-66) and the seconds it was played (Core/Played.lua); absent until the
	-- first registration and the first answer of the game
	["char.id"] = { type = "string", optional = true, pattern = "^%x+$", maxLen = 32 },
	["char.played"] = { type = "number", optional = true, minimum = 0, integer = true },
	["char.createdAt"] = { type = "timestamp", optional = true },
	["char.rv"] = { type = "number", minimum = 1, integer = true },
	["char.points"] = { type = "table" },
	["char.peak"] = { type = "table" },
	["char.ledger"] = { type = "table", keepBad = true },
	["char.compact"] = { type = "table", keepBad = true },
	["char.oneTime"] = { type = "table", keepBad = true },
	["char.boost"] = { type = "table", keepBad = true },
	["char.boost.spans"] = { type = "table", keepBad = true },
	["char.boost.quests"] = { type = "table", keepBad = true },
	["char.boost.reps"] = { type = "table", keepBad = true },
	["char.trackers"] = { type = "table", keepBad = true },
	["char.bad"] = { type = "table" },
	["char.settings"] = { type = "table" },
	-- M3.8: the celebrations that wait (Celebrations/Queue.lua, which checks the entries); absent while none does and
	-- with the switch "celebrations" off, so it has no default (ADR 0017).
	["char.celebrationQueue"] = { type = "table", optional = true, keepBad = true },
	-- M4.5: the version of the player's own profile and the hash it had (Network/Sync.lua); absent until the first one and
	-- with the switch "network" off, so they have no default (ADR 0017).
	["char.profileVersion"] = { type = "number", optional = true, minimum = 1, maximum = 64 ^ 4 - 1, integer = true },
	["char.profileHash"] = { type = "number", optional = true, minimum = 0, maximum = 2 ^ 32 - 1, integer = true },
	-- M4.6: the witnesses of our events and the confirmations we sent (Domain/Attestation.lua, which checks the entries);
	-- absent until the first one and with the switch "network" off.
	["char.witness"] = { type = "table", optional = true },
	["char.witnessLog"] = { type = "table", optional = true },
	-- The characters that had this name before (Config:SetAsideFormer, D-65); absent until there is one
	["char.former"] = { type = "table", optional = true, keepBad = true },
}
-- The settings of the interface (ui-style §2), all optional: an absent value is the default of the module that reads
-- it, so no migration is needed and nothing is written until the player chooses. M3.2: the look and the sort memory.
Config.THEMES = { "prestige", "nebula", "aurora" }   -- as Theme.ORDER (UI/Theme.lua); the tests compare them
Config.FONTS = { "addon", "game" }
Config.rules["account.settings.theme"] = { type = "string", optional = true, values = Config.THEMES }
Config.rules["account.settings.font"] = { type = "string", optional = true, values = Config.FONTS }
Config.rules["account.settings.animations"] = { type = "boolean", optional = true }
Config.rules["account.settings.effects"] = { type = "boolean", optional = true }
Config.rules["char.settings.tableSort"] = { type = "table", optional = true }
-- M3.4: the window ({ x, y, w, h } from the centre), the view open last ("view" or "view:page") and LibDBIcon's table.
Config.rules["char.settings.window"] = { type = "table", optional = true }
Config.rules["char.settings.lastView"] = { type = "string", optional = true, maxLen = 40 }
Config.rules["account.settings.minimap"] = { type = "table", optional = true }
-- M3.6: History's filter { category = a category id or "all", voided = boolean }; UI/HistoryView.lua reads it safely.
Config.rules["char.settings.historyFilter"] = { type = "table", optional = true }
-- M3.7: accessibility, celebrations, sounds and debug. The nested tables ("cel", "cel.wait", "sound") exist only once
-- one of their keys is chosen (Config:Set makes them); Sanitize resets one that is not a table.
Config.LOG_LEVELS = { "debug", "info", "warn", "error" }       -- as Log.LEVELS (the tests compare them)
Config.SOUND_CHANNELS = { "Master", "SFX", "Dialog" }
Config.SOUND_SETS = { "discreet", "epic" }
-- The blocking conditions the player may switch off (SPEC-09 §15.3); combat and loading screens are always waited for.
Config.CEL_CONDITIONS = { "encounter", "npc", "panels", "map", "transport", "cinematic", "dead" }
Config.DURATION_MIN, Config.DURATION_MAX, Config.DURATION_STEP = 3, 15, 0.5

-- The default of every setting, by its path below "account.settings." (ui-style §2). Read through Config:Setting, so
-- a setting nobody chose is never written.
Config.SETTING_DEFAULTS = {
	theme = "prestige", font = "addon", animations = true, effects = true,
	highContrast = false, reduceEffects = false, logLevel = "warn",
	["cel.duration"] = 7.5, ["cel.skip"] = true,
	["sound.on"] = true, ["sound.channel"] = "SFX", ["sound.set"] = "discreet", ["sound.apex"] = true,
	["net.channel"] = true,   -- M4.3: the channel of the realm (Q42)
	["net.detail"] = true,    -- M4.5: who opens my profile sees counters, last events and best weeks (Q39)
	["net.traffic"] = "normal",   -- M4.11: "low" sends less and asks less (SPEC-06 §12.2.8)
	["badge.mode"] = "both",  -- M4.8: which badges this screen shows of others (SPEC-08 §14.3)
	-- M4.9 and M4.10: the badges on the frames of the game and in the chat (SPEC-08 §14.6, ui-style §6)
	["badge.size"] = 1, ["badge.position"] = "above", ["badge.opacity"] = 1,
}
-- "both": the Global and the category in evidence; a category id: only that category, for everybody.
Config.BADGE_MODES = { "both", "global", "none" }
for _, cat in ipairs(Config.CATEGORIES) do Config.BADGE_MODES[#Config.BADGE_MODES + 1] = cat end
-- "target" is the focus too, "group" the compact frames and the portraits of the party, "chat" the messages (M4.10)
Config.BADGE_SURFACES = { "plates", "target", "group", "chat" }
Config.BADGE_POSITIONS = { "above", "left", "right" }     -- of the nameplate
Config.BADGE_SIZE_MIN, Config.BADGE_SIZE_MAX = 0.75, 1.75  -- times the size of each surface
Config.BADGE_OPACITY_MIN = 0.3                             -- to see none there is the mode "none"
Config.TRAFFIC_LEVELS = { "low", "normal" }
do
	local function rule(key, def)
		def.optional = true
		Config.rules["account.settings." .. key] = def
	end
	rule("highContrast", { type = "boolean" })
	rule("reduceEffects", { type = "boolean" })
	rule("logLevel", { type = "string", values = Config.LOG_LEVELS })
	rule("cel", { type = "table" })
	rule("cel.duration", { type = "number", minimum = Config.DURATION_MIN, maximum = Config.DURATION_MAX })
	rule("cel.skip", { type = "boolean" })
	rule("cel.wait", { type = "table" })
	for _, condition in ipairs(Config.CEL_CONDITIONS) do
		rule("cel.wait." .. condition, { type = "boolean" })
		Config.SETTING_DEFAULTS["cel.wait." .. condition] = true
	end
	rule("sound", { type = "table" })
	rule("sound.on", { type = "boolean" })
	rule("sound.channel", { type = "string", values = Config.SOUND_CHANNELS })
	rule("sound.set", { type = "string", values = Config.SOUND_SETS })
	rule("sound.apex", { type = "boolean" })
	rule("net", { type = "table" })
	rule("net.channel", { type = "boolean" })
	rule("net.detail", { type = "boolean" })
	rule("net.traffic", { type = "string", values = Config.TRAFFIC_LEVELS })
	rule("badge", { type = "table" })
	rule("badge.mode", { type = "string", values = Config.BADGE_MODES })
	rule("badge.show", { type = "table" })
	for _, surface in ipairs(Config.BADGE_SURFACES) do
		rule("badge.show." .. surface, { type = "boolean" })
		Config.SETTING_DEFAULTS["badge.show." .. surface] = true
	end
	rule("badge.size", { type = "number", minimum = Config.BADGE_SIZE_MIN, maximum = Config.BADGE_SIZE_MAX })
	rule("badge.position", { type = "string", values = Config.BADGE_POSITIONS })
	rule("badge.opacity", { type = "number", minimum = Config.BADGE_OPACITY_MIN, maximum = 1 })
end

for _, cat in ipairs(Config.CATEGORIES) do
	Config.rules["char.points." .. cat] = { type = "number", minimum = 0, integer = true, clamp = true }
	Config.rules["char.peak." .. cat] = { type = "number", minimum = 1, maximum = Config.MAX_STEP, integer = true, clamp = true }
end
Config.rules["char.peak.GP"] = { type = "number", minimum = 1, maximum = Config.MAX_STEP, integer = true, clamp = true }
-- M4.11: the category this character's badge shows beside the Global; absent = the one of the highest rank.
Config.rules["char.settings.featuredCategory"] = { type = "string", optional = true, values = Config.CATEGORIES }

-- Schema 2 (M2.11, map redone by M2.12): the ladder of 22 tiers x 4 divisions (88 steps, +6% per step, v0.1.0)
-- became 26 material ranks x 4 divisions (104 steps, SPEC-02 §6.3). PEAK_MAP_2[old step] is the lowest step of the
-- M2.12 ladder whose threshold is at least the old one, and never a lower index (the old Dragonite I, 263 460 PP,
-- is Orichalcum IV, 266 400), so no peak asks less than before. The Global peak keeps its step: the M2.12 Global
-- ladder is x 8 where the old one was x 4, so every step asks at least as much. Frozen here, never read from
-- Data/Ladder.lua (a migration uses no other module); Tests/test_config.lua checks it against both ladders.
-- Data saved under the Q31 ladder of M2.11 (schema 2, development builds only) needs no step: it has the same 104
-- steps, and M2.12 only raised their thresholds (from Iron I on, SPEC-04 §10.6 point 9).
Config.PEAK_MAP_2 = {
	1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 19, 20, 21, 22, 23, 24, 25, 27, 28, 29, 30, 31, 33, 34,
	35, 36, 37, 38, 40, 41, 42, 43, 44, 45, 46, 48, 49, 50, 51, 52, 53, 54, 55, 56, 58, 59, 60, 61, 62, 63, 64, 65,
	66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92,
	92, 93,
}

-- An old peak on the new ladder: a whole step 1..88 goes through PEAK_MAP_2 (a fraction is rounded up first); a value
-- above 88 stays as it is (Sanitize clamps it); anything that is not a finite number is left to Sanitize. The Global
-- peak (key GP) stays as it is.
local function mapPeak(v, key)
	if key == "GP" then return v end
	if type(v) ~= "number" or v ~= v or v == huge or v == -huge then return v end
	local old = mathMin(mathMax(math.ceil(v), 1), #Config.PEAK_MAP_2)
	return mathMax(Config.PEAK_MAP_2[old], v)
end

-- Migrations (SPEC-04 §10.6): Config.migrations[scope][n](db, now, damaged) brings a table from schema n - 1 to n. Each
-- step is pure (no game API, no other module, the time only as the argument) and idempotent. `damaged` = the saved schema
-- cannot be read: the data may be of any schema, so a step leaves what may be new already. Schema 1 is the first one: data
-- without a schema counts as 0 and only needs the defaults and the validation, so step 1 changes nothing. Step 2
-- (M2.11) moves the peaks to the ladder of 104 steps; points, ledger and one-time keys stay as they are, and the
-- recompute at login gives the same points (SPEC-04 §10.6 points 6 and 9).
Config.migrations = {
	account = { [1] = function(db, now) end, [2] = function(db, now) end },
	char = {
		[1] = function(db, now) end,
		[2] = function(db, now, damaged)
			-- The step marks its own result, so a second run changes nothing (idempotent): the runner sets 2 as well.
			if db.schema == 2 then return end
			-- With a damaged schema the peaks may be on the new ladder: moved again they would be ranks nobody earned. They
			-- stay, and the recompute at login raises them to the rank of the points.
			if type(db.peak) == "table" and not damaged then
				for k, v in pairs(db.peak) do db.peak[k] = mapPeak(v, k) end
			end
			db.schema = 2
		end,
	},
}

Config.issues = {}          -- the problems found by the last Load (English, no names)
Config.issueCount = 0       -- all of them, also those past MAX_ISSUES
Config.readOnly = {}        -- readOnly[scope] = "NEWER_SCHEMA" | "MIGRATION_FAILED": writes refused, never saved
Config.db = {}              -- Config.db.account / Config.db.char: the tables the addon works on
Config.found = {}           -- found[scope] = the schema found in the saved data (0 for none or damaged)
Config.moved = false        -- this load moved data of an older version of the addon to the schema of this one
Config.loadError = nil      -- the error that stopped the load, as text: nothing is loaded, nothing is written

local function L() return ns.L or {} end

---------------------------------------------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------------------------------------------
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

local function issue(text)
	Config.issueCount = Config.issueCount + 1
	if #Config.issues < Config.MAX_ISSUES then Config.issues[#Config.issues + 1] = text end
	if ns.Log then ns.Log.Warn("Config", "%s", text) end
end
Config.Issue = issue   -- a problem another module finds in the saved data (Trackers/Base.lua: a part of trackers)

local isFinite = ns.Values.Finite

local isEpoch = ns.Values.IsEpoch

local epochNow = ns.Clock.Epoch

local function split(path)
	local parts = {}
	for part in tostring(path):gmatch("[^.]+") do parts[#parts + 1] = part end
	return parts
end

-- The table that holds `path` (below the scope root) and the key: nil when a parent is missing or not a table.
local function locate(root, parts, from)
	local node = root
	for i = from, #parts - 1 do
		node = node[parts[i]]
		if type(node) ~= "table" then return nil end
	end
	return node, parts[#parts]
end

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
local function setAside(db, from, why, value, now)
	if type(db.bad) ~= "table" then db.bad = {} end
	local bad = db.bad
	bad[#bad + 1] = { why = why, at = now, from = from, e = value }
	while #bad > Config.MAX_BAD do
		remove(bad, 1)
		if ns.Log then ns.Log.Warn("Config", "char.bad: dropped the oldest entry (more than %d)", Config.MAX_BAD) end
	end
end

Config.SetAside = setAside   -- Domain/Ledger.lua sets aside the duplicates its recompute finds (M1.8)

local function optionalString(v, maxLen) return v == nil or (type(v) == "string" and #v <= (maxLen or 64)) end
local function optionalNumber(v) return v == nil or isFinite(v) end
local function optionalTable(v) return v == nil or type(v) == "table" end

-- A ledger event of SPEC-04 §10.4: true, or false and the reason ("NOT_TABLE", "BAD_ID", ...). Domain/Ledger.lua
-- (M1.8) uses it before an append too.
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
local function sanitizeLedger(db, now)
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
		if ok then kept[#kept + 1] = ev else setAside(db, "ledger", why, ev, now); moved = moved + 1 end
	end
	for _, k in ipairs(other) do
		setAside(db, "ledger", "BAD_INDEX", ledger[k], now)
		moved = moved + 1
	end
	local holes = #numeric > 0 and numeric[#numeric] ~= #numeric
	if moved > 0 or holes then
		for k in pairs(ledger) do ledger[k] = nil end
		for i, ev in ipairs(kept) do ledger[i] = ev end
	end
	if moved > 0 then issue(("char.ledger: %d broken event(s) set aside in char.bad"):format(moved)) end
	if holes then issue("char.ledger: gaps in the list closed, the order kept") end
	-- A wrong clock, or a file edited by hand. The time may be in the event's id (SPEC-04 §10.5), so it is not corrected.
	local ahead = 0
	for _, ev in ipairs(ledger) do if ev.t > now + Config.CLOCK_DRIFT then ahead = ahead + 1 end end
	if ahead > 0 and now > 0 then issue(("char.ledger: %d event(s) more than a day in the future, kept"):format(ahead)) end
end

-- oneTime: ["ruleId:subject"] = time. A used key is never freed (SPEC-11 Q13): a bad time becomes 0, still used.
local function sanitizeOneTime(db, now)
	local fixed, moved = 0, 0
	for key, t in pairs(db.oneTime) do
		if type(key) ~= "string" then
			db.oneTime[key] = nil
			setAside(db, "oneTime", "BAD_KEY", { k = key, t = t }, now)
			moved = moved + 1
		elseif not isEpoch(t) then
			db.oneTime[key] = 0
			fixed = fixed + 1
		elseif t > now and now > 0 then
			db.oneTime[key] = now
			fixed = fixed + 1
		end
	end
	if fixed > 0 then issue(("char.oneTime: %d time(s) fixed, the keys stay used"):format(fixed)) end
	if moved > 0 then issue(("char.oneTime: %d entry(ies) with a bad key set aside in char.bad"):format(moved)) end
end

-- compact: ["ruleId:subject"] = { n, pp, pv, t1, t2 }; a broken aggregate goes to bad.
local function sanitizeCompact(db, now)
	local moved = 0
	for key, agg in pairs(db.compact) do
		local ok = type(key) == "string" and type(agg) == "table" and isEpoch(agg.n) and isFinite(agg.pp)
			and agg.pp >= 0 and optionalNumber(agg.pv) and optionalNumber(agg.t1) and optionalNumber(agg.t2)
		if not ok then
			db.compact[key] = nil
			setAside(db, "compact", "BAD_AGGREGATE", { k = key, v = agg }, now)
			moved = moved + 1
		end
	end
	if moved > 0 then issue(("char.compact: %d broken aggregate(s) set aside in char.bad"):format(moved)) end
end

-- myChars: [charKey] = { guid, firstSeen, lastSeen, publicAlt, renamedTo }. An entry under a key that is a string is
-- repaired, never dropped (it would open a hole in the anti-alt rule); a key that is not a string cannot be a character.
local function sanitizeMyChars(db, now)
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
	if fixed > 0 then issue(("account.myChars: %d entry(ies) repaired"):format(fixed)) end
	if dropped > 0 then issue(("account.myChars: %d entry(ies) with a key that is not a character dropped"):format(dropped)) end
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

-- Brings `db` (the working table of `scope`) within the rules. Returns the number of problems found.
function Config.Sanitize(scope, db, now)
	local before = Config.issueCount
	now = isEpoch(now) and now or epochNow()
	if scope == "char" and type(db.bad) ~= "table" then
		if db.bad ~= nil then issue("char.bad: reset (expected table, got " .. type(db.bad) .. ")") end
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
				issue(path .. ": clamped (" .. why .. ")")
			elseif why then
				if rule.keepBad and value ~= nil and scope == "char" then
					setAside(db, path, "NOT_TABLE", value, now)
				end
				parent[key] = defaultAt(scope, parts)
				issue(path .. ": reset (" .. why .. ")")
			elseif rule.type == "timestamp" and value and now > 0 and value > now then
				parent[key] = now
				issue(path .. ": future time clamped")
			end
		end
	end
	if scope == "account" then
		sanitizeMyChars(db, now)
	else
		sanitizeLedger(db, now)
		sanitizeOneTime(db, now)
		sanitizeCompact(db, now)
		if #db.bad > Config.MAX_BAD then
			issue(("char.bad: %d entries, the oldest beyond %d dropped"):format(#db.bad, Config.MAX_BAD))
			while #db.bad > Config.MAX_BAD do remove(db.bad, 1) end
		end
	end
	return Config.issueCount - before
end

---------------------------------------------------------------------------------------------------------------------
-- Load and migrations (SPEC-04 §10.6)
---------------------------------------------------------------------------------------------------------------------
-- The schema of a saved table: an integer >= 0, 0 when absent, nil when damaged.
local function schemaOf(raw)
	local v = raw.schema
	if v == nil then return 0 end
	if isEpoch(v) then return v end
	return nil
end

local function isEmpty(t) return next(t) == nil end

-- The first value a migration lowered (points, peak, oneTime: never lowered, SPEC-04 §10.6 point 6), or nil.
function Config.Lowered(before, after)
	if type(before) ~= "table" then return nil end
	if type(after) ~= "table" then return "the whole table" end
	for _, field in ipairs({ "points", "peak" }) do
		local old, new = before[field], after[field]
		if type(old) == "table" then
			for k, v in pairs(old) do
				local w = type(new) == "table" and new[k] or nil
				if isFinite(v) and not (isFinite(w) and w >= v) then return field .. "." .. tostring(k) end
			end
		end
	end
	if type(before.oneTime) == "table" then
		for k in pairs(before.oneTime) do
			if type(after.oneTime) ~= "table" or after.oneTime[k] == nil then return "oneTime" end
		end
	end
	return nil
end

-- Runs the steps from + 1 .. target on `db` (a copy); `damaged` as above. Returns true, or false and the reason.
local function migrate(scope, db, from, target, now, damaged)
	local steps = Config.migrations[scope] or {}
	local before = scope == "char" and copyGraph(db) or nil
	for n = from + 1, target do
		local step = steps[n]
		if type(step) ~= "function" then return false, "step " .. n .. " is missing" end
		local ok, err = pcall(step, db, now, damaged)
		if not ok then return false, "step " .. n .. " failed: " .. tostring(err):sub(1, 100) end
		db.schema = n
	end
	local lowered = before and Config.Lowered(before, db)
	if lowered then return false, "it lowered " .. lowered end
	return true
end
Config.Migrate = migrate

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

-- The working tables (copies when read-only), nil before Load.
function Config:Account() return Config.db.account end
function Config:Char() return Config.db.char end

---------------------------------------------------------------------------------------------------------------------
-- Get / Set by path: "char.settings.featuredCategory"
---------------------------------------------------------------------------------------------------------------------
function Config:Get(path)
	if type(path) ~= "string" then return nil end
	local parts = split(path)
	local node = Config.db[parts[1]]
	for i = 2, #parts do
		if type(node) ~= "table" then return nil end
		node = node[parts[i]]
	end
	return node
end

-- The parts of each short path asked for: a setting is read on surfaces that are built many times a second (M4.8), and
-- reading it must make no table.
local settingParts = {}

-- The value of an account setting by its short path ("cel.duration"): the saved one, else its default.
function Config:Setting(key)
	local parts = settingParts[key]
	if not parts then
		parts = split(tostring(key))
		settingParts[key] = parts
	end
	local node = Config.db.account
	node = node and node.settings
	for i = 1, #parts do
		if type(node) ~= "table" then
			node = nil
			break
		end
		node = node[parts[i]]
	end
	if node == nil then return Config.SETTING_DEFAULTS[key] end
	return node
end

-- Validated write of a setting: only below "account.settings." or "char.settings.", and only a path with a rule in
-- Config.rules (each setting brings its own rule with its milestone). The data fields belong to their
-- modules (Ledger, Boost), which write them directly. Returns true, or false and "BAD_PATH" | "READONLY" | "BAD_VALUE".
function Config:Set(path, value)
	if type(path) ~= "string" then return false, "BAD_PATH" end
	local parts = split(path)
	local scope = parts[1]
	if not Config.db[scope] or #parts < 3 or parts[2] ~= "settings" then return false, "BAD_PATH" end
	local rule = Config.rules[concat(parts, ".")]
	if not rule then return false, "BAD_PATH" end
	if Config.readOnly[scope] then return false, "READONLY" end
	if Safe.IsSecret(value) or violation(rule, value) then return false, "BAD_VALUE" end
	-- the tables above a nested setting ("cel.wait.map") are made when it is first chosen
	if value ~= nil then
		local node = Config.db[scope]
		for i = 2, #parts - 1 do
			if node[parts[i]] == nil then node[parts[i]] = {} end
			node = node[parts[i]]
			if type(node) ~= "table" then break end
		end
	end
	local parent, leaf = locate(Config.db[scope], parts, 2)
	if not parent then
		if value == nil then return true end   -- nothing was chosen there: already the default
		return false, "BAD_PATH"
	end
	if rule.type == "timestamp" and value then value = mathMin(value, epochNow()) end
	parent[leaf] = value
	if ns.Bus then ns.Bus:Emit("CONFIG_CHANGED", concat(parts, ".")) end
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- The character key and the account's own characters (SPEC-02 §8.5, SPEC-04 §10.2)
---------------------------------------------------------------------------------------------------------------------
-- "Name-NormalizedRealm" (SPEC-02 §6.1), or "Name-Surname-Forever" with a surname (a WoW Forever character, whose
-- realm is Compat.Player.NO_REALM, SPEC-11 Q32): the realm is always after the last hyphen. nil when a part is missing
-- or cannot be a part of a key. The realm loses its spaces, hyphens and apostrophes, as GetNormalizedRealmName does;
-- the name and the surname are taken as they are.
function Config.CharKey(name, realm, surname)
	if type(name) ~= "string" or type(realm) ~= "string" then return nil end
	if surname == "" then surname = nil end
	if surname ~= nil and type(surname) ~= "string" then return nil end
	if Safe.IsSecret(name) or Safe.IsSecret(realm) or (surname and Safe.IsSecret(surname)) then return nil end
	realm = realm:gsub("[%s%-']", "")
	if name == "" or realm == "" or name:find("[%s%-]") then return nil end
	if surname and surname:find("[%s%-]") then return nil end
	local key = name .. (surname and ("-" .. surname) or "") .. "-" .. realm
	if #key > 64 then return nil end
	return key
end

-- The key of another player, from their name as the client or a message writes it: nil and "SECRET", or "NAME" for a first
-- name alone and for a text that can be read in two ways. The only place that turns such a name into a key: if the client
-- writes the names in another way 🔍 (SPEC-06 §12.8), this function changes alone. Router.KeyOf is its name for the senders.
function Config.KeyOfName(name)
	if Safe.IsSecret(name) then return nil, "SECRET" end
	local form = Config.rules["char.charKey"]
	if type(name) ~= "string" or name == "" or #name > 2 * form.maxLen then return nil, "NAME" end
	local key, why = Client.SavedName(name)
	if not key and why == "name only" and not name:find("[ %-]") then
		local realm = Client.Realm()   -- on a client with realms a name of ours comes without it
		if realm then key, why = Client.SavedName(name .. "-" .. realm) end
	end
	if why ~= nil or not Config.IsCharKey(key) then return nil, "NAME" end
	return key
end

-- A key as a screen shows it: "Name-Surname-Forever" is "Name Surname" and "Name-Forever" is "Name"; a key with a realm
-- stays as it is, and so does anything that is not a key.
function Config.ShownName(key)
	if type(key) ~= "string" then return "" end
	local name, surname = key:match("^([^%-]+)%-([^%-]+)%-Forever$")
	if name then return name .. " " .. surname end
	return (key:gsub("%-Forever$", ""))
end

-- Whether a text has one of the two forms of a character key, and nothing that could be a colour or a link.
function Config.IsCharKey(key)
	if type(key) ~= "string" or Safe.IsSecret(key) or key:find("[%z\1-\31\127|]") then return false end
	return violation(Config.rules["char.charKey"], key) == nil
end

-- Whether the saved key says more than what the client gives now (ADR 0021, point 4): the client has no realm and no
-- surname, and the saved key has the same first name with one of them. A surname that is the saved realm says nothing
-- new: a client whose realm is late may give it there. Not when both GUIDs can be read and differ: another character.
local function savedIsBetter(char, name, realm, surname, guid)
	if realm or type(char.charKey) ~= "string" then return false end
	local savedName, rest = char.charKey:match("^([^%-]+)%-(.+)$")
	if savedName ~= name or rest == ns.Compat.Player.NO_REALM then return false end
	if surname and surname ~= rest then return false end
	return not (guid and char.guid and guid ~= char.guid)
end

-- The key of the character playing: the one registered in this session; else what the client says, once it has said who
-- the player is (Compat.Player.Identified; on WoW Forever, which gives no realm name, with the surname and
-- Compat.Player.NO_REALM) and the saved key does not say more; else the one saved in the CharDB, else nil. nil too while
-- the saved data may be of a deleted character (Config.undecided, D-66): who needs a key waits for CHARACTER_REGISTERED, so
-- nothing is scored on the wrong side.
function Config:MyCharKey()
	if Config.myKey then return Config.myKey end
	if Config.undecided then return nil end
	local char = Config.db.char
	local saved = char and char.charKey or nil
	local Player = ns.Compat and ns.Compat.Player
	if not Player or not Player.Identified() then return saved end
	local name, realm, surname = Player.Name(), Player.Realm(), Player.Surname()
	if char and savedIsBetter(char, name, realm, surname, Player.GUID()) then return saved end
	return Config.CharKey(name, Player.RealmKey(), surname) or saved
end

-- Whether `key` is the character playing, also while myChars does not have it yet (IsMyChar, below, knows only who was
-- registered: renamed ones and the other characters of the account too).
function Config:IsPlaying(key)
	return key ~= nil and key == Config:MyCharKey()
end

-- The GUID of the character playing, nil when the client does not give one that can be read.
local function clientGUID()
	local Player = ns.Compat and ns.Compat.Player
	local guid = Player and Player.GUID() or nil
	if type(guid) ~= "string" or #guid > 64 then return nil end
	return guid
end

-- The highest level at which the character of this data is known to have been, and the time of its last event; nil without
-- any. Only what the addon recorded while it was played says it: an import has the level of its quest in `pl`.
local function highestLevel(char)
	local highest, last
	for _, ev in ipairs(char.ledger) do
		local pl = ev.src == nil and type(ev.c) == "table" and ev.c.pl
		if isEpoch(pl) and pl >= 1 and (not highest or pl > highest) then highest = pl end
		if not last or ev.t > last then last = ev.t end
	end
	return highest, last
end

-- Seconds by which the time played may be lower than the saved one and still be of the same character: between two answers
-- of the game the saved one is counted here (Core/Played.lua), and may run a little ahead.
Config.PLAYED_MARGIN = 120

-- Whether the saved data is of another character, which had this name and was deleted (D-66, SPEC-04 §10.2.1). The client
-- does not say that a character was deleted, and the GUID alone does not either: it may change when a character moves to
-- another realm or ruleset. What tells is what never goes down in the life of a character, the level and the time played:
--   "SAME"    the GUIDs are equal, or one of them cannot be read: nothing to decide
--   "OTHER"   another GUID, and a level lower than one the data has seen or less time played: a new character. The second
--             result is why, "LEVEL" or "PLAYED"; then the highest level and the time of the last event
--   "MOVED"   another GUID and no less time played: the same character, elsewhere
--   "DOUBT"   another GUID, and data with no time played, of before Config.played was kept: it stays
--   "WAIT"    the game has not said the time played yet, and it will decide
--   "LATER"   the level cannot be read yet, or the game gave no answer: decided when it can be
local function whoseData(char)
	local guid = clientGUID()
	if Config.readOnly.char or not guid or not char.guid or char.guid == guid then return "SAME" end
	local level, played = ns.Compat.Player.Level(), Config.played
	local highest, last = highestLevel(char)
	if level and highest and level < highest then return "OTHER", "LEVEL", highest, last end
	if char.played then
		if not played then return Config.noAnswer and "LATER" or "WAIT" end
		if played + Config.PLAYED_MARGIN < char.played then return "OTHER", "PLAYED", highest, last end
		return "MOVED"
	end
	return level and "DOUBT" or "LATER"
end

-- A new id for a character: 16 hexadecimal digits, made once and saved with its data. It names the character when its
-- GUID, realm and name cannot: it stays for its whole life, and a new character of the same name has another one (D-66).
-- nil when the client cannot hash: the next login tries again.
local made = 0
local function newId(...)
	made = made + 1
	local Time, parts = ns.Compat.Time, { "character", epochNow(), made }
	parts[#parts + 1] = Time.Precise()
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
	return ns.Hash and ns.Hash.Short(concat(parts, "\31"), 16) or nil
end

-- What stays with the name when a new character takes it: the player's settings, the version of the profile (the others
-- know it by the name, and refuse a lower one) and the list itself. Every other field goes, also one this version does
-- not know. A new field of the character's data belongs here only if it is the player's.
local STAYS = { schema = true, settings = true, profileVersion = true, former = true }

-- Puts the data of a deleted character aside, whole, in char.former and starts the new one from zero, with an id of its
-- own (D-65, D-66). Called at PLAYER_LOGIN before any module starts, and by RegisterCharacter for what the client says later.
-- The new table is made first and takes the place of the old one in one assignment, so an error on the way changes nothing;
-- the GUID is in it, so the next login finds nothing to do. Ledger, Boost and the queue see another table and read it; who
-- keeps more is told by CHARACTER_REGISTERED when they were running already. Returns true when it did.
function Config:SetAsideFormer(now)
	local old = Config.db.char
	if not old then return false end
	local whose, why, highest, last = whoseData(old)
	Config.undecided = whose == "WAIT"
	if whose ~= "OTHER" then return false end
	local data, new = {}, {}
	for key, value in pairs(old) do
		if STAYS[key] then new[key] = value else data[key] = value end
	end
	data.schema, data.profileVersion = old.schema, old.profileVersion
	local account = Config.db.account
	local entry = old.charKey and account and account.myChars[old.charKey]
	new.guid = clientGUID()
	new.id = newId(new.guid, old.id)
	new.former = {}
	for i, former in ipairs(old.former or {}) do new.former[i] = former end
	new.former[#new.former + 1] = { why = why, at = isEpoch(now) and now or epochNow(), guid = old.guid,
		id = old.id or newId(old.guid, old.charKey), charKey = old.charKey, level = highest, last = last,
		seen = entry and entry.guid == old.guid and entry.lastSeen or nil, data = data }
	mergeDefaults(new, Config.defaults.char)
	_G[Config.VARIABLES.char], Config.db.char = new, new

	issue(("char: another character had this name (another GUID, and %s): its %d event(s) put aside in char.former")
		:format(why == "LEVEL" and "a lower level" or "less time played", #data.ledger))
	Config.recreated = true
	if Config.enabled then
		Config.late = true
		Config:SayRecreated()
	end
	return true
end

-- Writes the character's entry in myChars (guid, firstSeen once, lastSeen) and the CharDB's charKey, guid and createdAt
-- (once), then emits CHARACTER_REGISTERED(charKey[, true]), true when SetAsideFormer ran with the modules running. An older
-- character's data is put aside first. A rename keeps the old entry, marked renamedTo: found by the GUID, or
-- by the charKey the CharDB had. When this session had registered another key, that one was wrong: its entry is marked
-- too, and an entry that pointed to it points to the new one. A character without an id gets one; one that moved (another
-- GUID) keeps its own. Returns true, or false and "NOT_LOADED" | "NO_CHARKEY" | "UNDECIDED" (Config.undecided). In
-- read-only mode it writes the working copies only, so the anti-alt rule still knows this character during the session.
function Config:RegisterCharacter(now)
	if not Config.db.account or not Config.db.char then return false, "NOT_LOADED" end
	now = isEpoch(now) and now or epochNow()
	Config:SetAsideFormer(now)
	local account, char = Config.db.account, Config.db.char
	if Config.undecided then
		Config.myKey = nil
		return false, "UNDECIDED"
	end
	local wrong = Config.myKey   -- of this session; wrong only if the key below is another one
	Config.myKey = nil
	local key = Config:MyCharKey()
	if not key then
		if not Config.keyIssue then issue("character key unknown at login: myChars not updated") end
		Config.keyIssue = true   -- once: UpdateCharacter asks again and again
		return false, "NO_CHARKEY"
	end
	local guid, whose = clientGUID(), whoseData(char)
	if ns.Log and whose == "DOUBT" then
		ns.Log.Warn("Config", "another GUID, and nothing that says another character: the data stays, with the new GUID")
	elseif ns.Log and whose == "MOVED" then
		ns.Log.Info("Config", "another GUID and no less time played: the same character, moved; it keeps its data and its id")
	end
	if guid and whose ~= "LATER" then char.guid = guid end   -- later: the saved one is what will tell
	guid = guid or char.guid
	if not char.id and not Config.readOnly.char then char.id = newId(guid, key) end

	local myChars = account.myChars
	local function renamed(oldKey)
		local old = myChars[oldKey]
		if oldKey ~= key and type(old) == "table" and old.renamedTo == nil then old.renamedTo = key end
	end
	if wrong and wrong ~= key then
		for _, entry in pairs(myChars) do
			if type(entry) == "table" and entry.renamedTo == wrong then entry.renamedTo = key end
		end
	end
	if char.charKey and char.charKey ~= key then renamed(char.charKey) end
	if guid then
		for otherKey, entry in pairs(myChars) do
			if type(entry) == "table" and entry.guid == guid then renamed(otherKey) end
		end
	end

	local entry = myChars[key]
	if type(entry) ~= "table" then
		entry = { firstSeen = now, publicAlt = false }
		myChars[key] = entry
	end
	-- The character playing is not renamed: after a wrong key, a rename and back, or a new character that took an old name
	entry.renamedTo = nil
	if guid then entry.guid = guid end
	if not isEpoch(entry.firstSeen) or entry.firstSeen == 0 then entry.firstSeen = now end
	entry.lastSeen = now
	if type(entry.publicAlt) ~= "boolean" then entry.publicAlt = false end

	char.charKey = key
	if not isEpoch(char.createdAt) then char.createdAt = now end
	Config.myKey = key
	local late = Config.late
	Config.late = nil
	if not ns.Bus then return true end
	if late then ns.Bus:Emit("CHARACTER_REGISTERED", key, true) else ns.Bus:Emit("CHARACTER_REGISTERED", key) end
	return true
end

-- Registers the character when the client has said who it is, and again when the key is no longer the one registered: a
-- realm or a surname that came late (ADR 0021, points 2 and 5). Returns true when the character is registered with its
-- key, or false and "WAIT" (the client has not said it: nothing is written) or a reason of RegisterCharacter.
function Config:UpdateCharacter(now)
	local Player = ns.Compat and ns.Compat.Player
	if not Player or not Player.Identified() then return false, "WAIT" end
	local registered = Config.myKey
	Config.myKey = nil
	local key = Config:MyCharKey()
	Config.myKey = registered
	local char = Config.db.char
	local whose = char and whoseData(char)
	if registered and key == registered and (whose == "SAME" or whose == "LATER") then return true end
	return Config:RegisterCharacter(now)
end

-- The seconds the character was played, as the game says them now (Core/Played.lua), or nil: the game gives no answer, and
-- nobody waits for it any longer. Decides what waited for it, then saves it with the data it belongs to. The GUID must be
-- readable: without it the saved one, which may be of a deleted character, stays to tell.
function Config:SetPlayed(seconds, now)
	local char = Config.db.char
	if not char then return false end
	local whole = type(seconds) == "number" and seconds >= 0 and seconds < huge and mathFloor(seconds) or nil
	if whole then Config.played = whole else Config.noAnswer = true end
	if whoseData(char) ~= "SAME" or Config.undecided then
		Config:UpdateCharacter(now)
		char = Config.db.char
	end
	local guid = clientGUID()
	if not whole or not guid or char.guid ~= guid or Config.readOnly.char then return false end
	char.played = whole
	return true
end

-- The anti-alt rule (SPEC-02 §8.5): true when `x`, a charKey or a GUID, is one of this account's characters, renamed
-- ones included.
function Config:IsMyChar(x)
	if type(x) ~= "string" or x == "" then return false end
	if Safe.IsSecret(x) then return false end
	local account = Config.db.account
	local myChars = account and account.myChars
	if type(myChars) ~= "table" then return false end
	if type(myChars[x]) == "table" then return true end
	for _, entry in pairs(myChars) do
		if type(entry) == "table" and entry.guid == x then return true end
	end
	return false
end

-- This account's characters as the settings list them (M4.11): { { key, current, publicAlt } }, the one playing first,
-- then by name. A name of before a rename is not a character any more.
function Config:OwnCharacters()
	local account = Config.db.account
	local list = {}
	for key, entry in pairs(account and type(account.myChars) == "table" and account.myChars or {}) do
		if type(entry) == "table" and entry.renamedTo == nil and Config.IsCharKey(key) then
			list[#list + 1] = { key = key, current = key == Config.myKey, publicAlt = entry.publicAlt == true }
		end
	end
	tsort(list, function(a, b)
		if a.current ~= b.current then return a.current end
		return a.key < b.key
	end)
	return list
end

-- Whether one of this account's characters is shown publicly as an alt (SPEC-06 §12.7), chosen one by one. Emits
-- CONFIG_CHANGED("account.myChars"). Returns true, or false and "NOT_LOADED" | "READONLY" | "BAD_KEY" | "BAD_VALUE".
function Config:SetPublicAlt(key, on)
	local account = Config.db.account
	if not account or type(account.myChars) ~= "table" then return false, "NOT_LOADED" end
	if Config.readOnly.account then return false, "READONLY" end
	local entry = Config.IsCharKey(key) and account.myChars[key]
	if type(entry) ~= "table" or entry.renamedTo ~= nil then return false, "BAD_KEY" end
	if type(on) ~= "boolean" then return false, "BAD_VALUE" end
	entry.publicAlt = on
	if ns.Bus then ns.Bus:Emit("CONFIG_CHANGED", "account.myChars") end
	return true
end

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

local entriesOrZero = ns.Values.EntriesOrZero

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
