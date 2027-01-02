-- What ns.Config is from outside, written down before the file was cut in parts (step S.5, docs/roadmap/S-code-structure.md):
-- its functions, its fixed values, the rule and the limits of every saved field and the default of every setting. The parts
-- of Core/Config/ must give the same. A new setting or a new saved field adds its lines here too, on purpose.

local FUNCTIONS = "Account Char CharKey Copy DebugLines EstimateSize Get IsCharKey IsMyChar IsPlaying IsReadOnly Issue KeyOfName "
	.. "Load LoadFailed Lowered MergeDefaults Migrate MyCharKey OwnCharacters PutBack PutHistory Raw RegisterCharacter Sanitize SayMoved "
	.. "SayRecreated Set SetAside SetAsideFormer SetPlayed SetPublicAlt Setting ShownName UpdateCharacter "
	.. "ValidateEvent Violation WarnReadOnly"

-- The fixed values, and those the cut added: Repair, the two functions that Load.lua takes from Repair.lua.
local VALUES = {
	SCHEMA = 2, DEV = true, MAX_STEP = 104, MAX_BAD = 100, CLOCK_DRIFT = 86400, MAX_ISSUES = 50, MAX_JOINED = 20, PLAYED_MARGIN = 120,
	DURATION_MIN = 3, DURATION_MAX = 15, DURATION_STEP = 0.5,
	BADGE_SIZE_MIN = 0.75, BADGE_SIZE_MAX = 1.75, BADGE_OPACITY_MIN = 0.3,
}
local LISTS = {
	SCOPES = "account char",
	CATEGORIES = "VAN DEL PAT ADV DIP ART MER STE",
	THEMES = "prestige nebula aurora",
	FONTS = "addon game",
	LOG_LEVELS = "debug info warn error",
	SOUND_CHANNELS = "Master SFX Dialog",
	SOUND_SETS = "discreet epic",
	CEL_CONDITIONS = "encounter npc panels map transport cinematic dead",
	BADGE_MODES = "both global none VAN DEL PAT ADV DIP ART MER STE",
	BADGE_SURFACES = "plates target group chat",
	BADGE_POSITIONS = "above left right",
	TRAFFIC_LEVELS = "low normal",
}
local OTHER_TABLES = { "PEAK_MAP_2", "Repair", "SETTING_DEFAULTS", "VARIABLES", "defaults", "migrations", "rules" }

-- What the session writes on ns.Config: `db` and the rest of the state. Nobody keeps one of these tables.
local STATE = { db = true, enabled = true, found = true, issueCount = true, issues = true, loaded = true, moved = true,
	myKey = true, readOnly = true, undecided = true }

-- The default of every setting, by its path below "account.settings."
local SETTINGS = {
	theme = "prestige", font = "addon", animations = true, effects = true, highContrast = false, reduceEffects = false,
	logLevel = "warn",
	["cel.duration"] = 7.5, ["cel.skip"] = true,
	["cel.wait.encounter"] = true, ["cel.wait.npc"] = true, ["cel.wait.panels"] = true, ["cel.wait.map"] = true,
	["cel.wait.transport"] = true, ["cel.wait.cinematic"] = true, ["cel.wait.dead"] = true,
	["sound.on"] = true, ["sound.channel"] = "SFX", ["sound.set"] = "discreet", ["sound.apex"] = true,
	["net.channel"] = true, ["net.detail"] = true, ["net.traffic"] = "normal",
	["badge.mode"] = "both", ["badge.size"] = 1, ["badge.position"] = "above", ["badge.opacity"] = 1,
	["badge.show.plates"] = true, ["badge.show.target"] = true, ["badge.show.group"] = true, ["badge.show.chat"] = true,
}

-- The rule of every path: each field of the rule, in alphabetical order.
local RULES = {
	"account.myChars | type=table",
	"account.profiles | optional=true type=table",
	"account.schema | integer=true minimum=0 type=number",
	"account.settings | type=table",
	"account.settings.animations | optional=true type=boolean",
	"account.settings.badge | optional=true type=table",
	"account.settings.badge.mode | optional=true type=string values=both,global,none,VAN,DEL,PAT,ADV,DIP,ART,MER,STE",
	"account.settings.badge.opacity | maximum=1 minimum=0.3 optional=true type=number",
	"account.settings.badge.position | optional=true type=string values=above,left,right",
	"account.settings.badge.show | optional=true type=table",
	"account.settings.badge.show.chat | optional=true type=boolean",
	"account.settings.badge.show.group | optional=true type=boolean",
	"account.settings.badge.show.plates | optional=true type=boolean",
	"account.settings.badge.show.target | optional=true type=boolean",
	"account.settings.badge.size | maximum=1.75 minimum=0.75 optional=true type=number",
	"account.settings.cel | optional=true type=table",
	"account.settings.cel.duration | maximum=15 minimum=3 optional=true type=number",
	"account.settings.cel.skip | optional=true type=boolean",
	"account.settings.cel.wait | optional=true type=table",
	"account.settings.cel.wait.cinematic | optional=true type=boolean",
	"account.settings.cel.wait.dead | optional=true type=boolean",
	"account.settings.cel.wait.encounter | optional=true type=boolean",
	"account.settings.cel.wait.map | optional=true type=boolean",
	"account.settings.cel.wait.npc | optional=true type=boolean",
	"account.settings.cel.wait.panels | optional=true type=boolean",
	"account.settings.cel.wait.transport | optional=true type=boolean",
	"account.settings.effects | optional=true type=boolean",
	"account.settings.font | optional=true type=string values=addon,game",
	"account.settings.highContrast | optional=true type=boolean",
	"account.settings.logLevel | optional=true type=string values=debug,info,warn,error",
	"account.settings.minimap | optional=true type=table",
	"account.settings.net | optional=true type=table",
	"account.settings.net.channel | optional=true type=boolean",
	"account.settings.net.detail | optional=true type=boolean",
	"account.settings.net.traffic | optional=true type=string values=low,normal",
	"account.settings.reduceEffects | optional=true type=boolean",
	"account.settings.sound | optional=true type=table",
	"account.settings.sound.apex | optional=true type=boolean",
	"account.settings.sound.channel | optional=true type=string values=Master,SFX,Dialog",
	"account.settings.sound.on | optional=true type=boolean",
	"account.settings.sound.set | optional=true type=string values=discreet,epic",
	"account.settings.theme | optional=true type=string values=prestige,nebula,aurora",
	"char.bad | type=table",
	"char.before | keepBad=true optional=true type=table",
	"char.boost | keepBad=true type=table",
	"char.boost.quests | keepBad=true type=table",
	"char.boost.reps | keepBad=true type=table",
	"char.boost.spans | keepBad=true type=table",
	"char.celebrationQueue | keepBad=true optional=true type=table",
	"char.charKey | maxLen=64 optional=true patterns=^[^%-]+%-[^%-]+$,^[^%-]+%-[^%-]+%-Forever$ type=string",
	"char.compact | keepBad=true type=table",
	"char.createdAt | optional=true type=timestamp",
	"char.former | keepBad=true optional=true type=table",
	"char.guid | maxLen=64 optional=true type=string",
	"char.id | maxLen=32 optional=true pattern=^%x+$ type=string",
	"char.imported | keepBad=true optional=true type=table",
	"char.joined | keepBad=true optional=true type=table",
	"char.ledger | keepBad=true type=table",
	"char.oneTime | keepBad=true type=table",
	"char.peak | type=table",
	"char.peak.ADV | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.ART | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.DEL | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.DIP | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.GP | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.MER | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.PAT | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.STE | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.peak.VAN | clamp=true integer=true maximum=104 minimum=1 type=number",
	"char.played | integer=true minimum=0 optional=true type=number",
	"char.points | type=table",
	"char.points.ADV | clamp=true integer=true minimum=0 type=number",
	"char.points.ART | clamp=true integer=true minimum=0 type=number",
	"char.points.DEL | clamp=true integer=true minimum=0 type=number",
	"char.points.DIP | clamp=true integer=true minimum=0 type=number",
	"char.points.MER | clamp=true integer=true minimum=0 type=number",
	"char.points.PAT | clamp=true integer=true minimum=0 type=number",
	"char.points.STE | clamp=true integer=true minimum=0 type=number",
	"char.points.VAN | clamp=true integer=true minimum=0 type=number",
	"char.profileHash | integer=true maximum=4294967295 minimum=0 optional=true type=number",
	"char.profileVersion | integer=true maximum=16777215 minimum=1 optional=true type=number",
	"char.rv | integer=true minimum=1 type=number",
	"char.schema | integer=true minimum=0 type=number",
	"char.settings | type=table",
	"char.settings.featuredCategory | optional=true type=string values=VAN,DEL,PAT,ADV,DIP,ART,MER,STE",
	"char.settings.historyFilter | optional=true type=table",
	"char.settings.lastView | maxLen=40 optional=true type=string",
	"char.settings.tableSort | optional=true type=table",
	"char.settings.window | optional=true type=table",
	"char.trackers | keepBad=true type=table",
	"char.witness | optional=true type=table",
	"char.witnessLog | optional=true type=table",
}

-- The files of Core/Config/ (S.5), in the order they load.
local PARTS = { "Rules", "Repair", "Migrations", "Load", "Access", "Character", "Report" }

local function path(name) return "AzerothPrestige/Core/Config/" .. name .. ".lua" end

describe("the shape of Config (S.5)", function()
	it("has the same functions", function()
		local names = {}
		for name, value in pairs(NS.Config) do
			if type(value) == "function" then names[#names + 1] = name end
		end
		table.sort(names)
		eq(table.concat(names, " "), FUNCTIONS)
	end)

	it("has the same fixed values, and nothing else but the state of the session", function()
		for name, value in pairs(VALUES) do eq(NS.Config[name], value, name) end
		for name, list in pairs(LISTS) do eq(table.concat(NS.Config[name], " "), list, name) end
		deepEq(NS.Config.VARIABLES, { account = "AzerothPrestigeDB", char = "AzerothPrestigeCharDB" })
		local known = {}
		for _, name in ipairs(OTHER_TABLES) do known[name] = true end
		for name, value in pairs(NS.Config) do
			truthy(type(value) == "function" or VALUES[name] ~= nil or LISTS[name] or known[name] or STATE[name],
				"Config." .. name .. " is not written here")
		end
	end)

	it("has the same rule, with the same limits, for every saved field", function()
		local found = {}
		for at, rule in pairs(NS.Config.rules) do
			local fields = {}
			for name, value in pairs(rule) do
				fields[#fields + 1] = name .. "=" .. (type(value) == "table" and table.concat(value, ",") or tostring(value))
			end
			table.sort(fields)
			found[#found + 1] = at .. " | " .. table.concat(fields, " ")
		end
		table.sort(found)
		for i = 1, math.max(#found, #RULES) do eq(found[i], RULES[i], "rule " .. i) end
	end)

	it("has the same default for every setting", function()
		deepEq(NS.Config.SETTING_DEFAULTS, SETTINGS)
	end)

	it("has one migration for each schema up to this one, in both variables", function()
		for _, scope in ipairs(NS.Config.SCOPES) do
			local numbers = {}
			for n, step in pairs(NS.Config.migrations[scope]) do
				eq(type(step), "function", scope .. " " .. tostring(n))
				numbers[#numbers + 1] = n
			end
			table.sort(numbers)
			deepEq(numbers, { 1, 2 }, scope)
			eq(numbers[#numbers], NS.Config.SCHEMA, scope)
		end
	end)
end)

-- What the pure parts may use of the game: nothing. Only the Lua library is in their world, and naming anything else, or
-- making a global, is an error.
local LUA = { "type", "pairs", "ipairs", "next", "select", "tostring", "tonumber", "pcall", "error", "string", "table", "math" }
local function bare()
	local world = {}
	for _, name in ipairs(LUA) do world[name] = _G[name] end
	return setmetatable(world, {
		__index = function(_, name) error("a pure part reads the global " .. tostring(name), 2) end,
		__newindex = function(_, name) error("a pure part writes the global " .. tostring(name), 2) end,
	})
end

-- The pure parts alone, without the client, and then a Config that lets nobody write on it nor read what is not theirs.
local function pure()
	local real = { Values = NS.Values, modules = {} }
	local world = bare()
	for _, name in ipairs({ "Rules", "Repair", "Migrations" }) do
		local chunk = assert(loadstring(Mock.ReadSource(path(name)), "@" .. path(name)))
		setfenv(chunk, world)("AzerothPrestige", real)
	end
	local Config, kept = real.Config, {}
	for name, value in pairs(Config) do
		kept[name] = value
		Config[name] = nil
	end
	setmetatable(Config, {
		__index = function(_, name)
			if kept[name] == nil then error("a pure part reads Config." .. tostring(name), 2) end
			return kept[name]
		end,
		__newindex = function(_, name) error("a pure part writes Config." .. tostring(name), 2) end,
	})
	return kept
end

-- Every kind of damage the repair knows, in one character and one account.
local function damaged()
	local event = function(id, t) return { id = id, t = t or 1764200000, r = "DEL_BOSS" } end
	local bad = {}
	for i = 1, 105 do bad[i] = { why = "OLD", at = i } end
	return {
		schema = 2, rv = 0, settings = { lastView = 4, tableSort = {} }, points = { DEL = "x", ADV = 12.7 }, peak = { GP = 500 },
		createdAt = 4000000000, guid = 5, boost = { spans = 3 }, trackers = "x", bad = bad,
		ledger = { event("a"), 7, { t = 1 }, [5] = event("b", 4000000000), x = event("c") },
		oneTime = { [3] = 1, ["A:1"] = "x", ["A:2"] = 4000000000 }, compact = { X = 4, ["A:1"] = { n = 1, pp = 5 } },
	}, {
		schema = 2, settings = { theme = "other", cel = { duration = 99 }, badge = 4 },
		myChars = { [4] = {}, A = "x", B = { guid = 4, firstSeen = 4000000000, lastSeen = -1, publicAlt = "no" } },
	}
end

describe("the parts of Config (S.5)", function()
	it("are all listed here, in the order they load", function()
		local found = {}
		for _, file in ipairs(Mock.loadedFiles) do
			local name = file:match("^AzerothPrestige/Core/Config/(%a+)%.lua$")
			if name then found[#found + 1] = name end
		end
		deepEq(found, PARTS)
	end)

	it("the repair and the migrations touch only what they are given: no global, no clock, nothing of Config but the rules", function()
		local Config = pure()
		local said, logged = {}, 0
		local function tell(text, logOnly)
			if logOnly then logged = logged + 1 else said[#said + 1] = text end
		end
		local char, account = damaged()
		local rules, defaults = NS.Config.Copy(Config.rules), NS.Config.Copy(Config.defaults)
		for scope, db in pairs({ char = char, account = account }) do
			Config.MergeDefaults(db, Config.defaults[scope])
			Config.Repair.Table(scope, db, 1767225600, tell)
		end
		truthy(#said >= 20, "the damage was found: " .. #said)
		truthy(logged > 0, "and the oldest of bad went")
		deepEq(Config.rules, rules, "the rules stay")
		deepEq(Config.defaults, defaults, "and the defaults")
		-- the same as through the door, with the same problems
		NS.Config.issues, NS.Config.issueCount = {}, 0
		local sameChar, sameAccount = damaged()
		for scope, db in pairs({ char = sameChar, account = sameAccount }) do
			NS.Config.MergeDefaults(db, NS.Config.defaults[scope])
			NS.Config.Sanitize(scope, db, 1767225600)
		end
		deepEq(char, sameChar)
		deepEq(account, sameAccount)
		eq(#said, NS.Config.issueCount)
		-- and the migrations
		local old = T.fixture("char_schema_1")
		local before = NS.Config.Copy(old)
		truthy(Config.Migrate("char", old, 1, 2, 1767225600, false))
		eq(old.schema, 2)
		isNil(Config.Lowered(before, old))
	end)

	it("a value set aside is the table that was given, and the line of the log goes to who calls", function()
		local Config = pure()
		local db, lines = { bad = {} }, {}
		for i = 1, 101 do
			Config.Repair.SetAside(db, "ledger", "DUP", i, 1000 + i, function(text, logOnly) lines[#lines + 1] = { text, logOnly } end)
		end
		eq(#db.bad, 100)
		deepEq(db.bad[100], { why = "DUP", at = 1101, from = "ledger", e = 101 })
		deepEq(lines, { { "char.bad: dropped the oldest entry (more than 100)", true } })
	end)

	it("keep neither Config.db nor one of its tables as they load: the character's can be replaced", function()
		for _, name in ipairs(PARTS) do
			for line in Mock.ReadSource(path(name)):gmatch("[^\n]+") do
				if line:find("^local") and not line:find("^local function") then
					falsy(line:find("Config%.db") or line:find("Config:Char%(") or line:find("Config:Account%("), name .. ": " .. line)
				end
			end
		end
	end)

	it("read the saved variables by name in two of them only", function()
		for _, name in ipairs(PARTS) do
			local code = Mock.ReadSource(path(name)):gsub("%-%-[^\n]*", "")
			eq(code:find("_G", 1, true) ~= nil, name == "Load" or name == "Character", name)
		end
	end)
end)
