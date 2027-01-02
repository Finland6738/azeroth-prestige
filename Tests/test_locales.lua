-- Adapted from Azeroth Accord (Tests/test_locales.lua), same owner, GPL-3.0 (ADR 0013).
-- The locale test of ADR 0010 point 7, with the rules of SPEC-01 §9.10: every Locales/*.lua has the keys of enUS.lua in
-- the same order and the same placeholders (%s and %d only), no string is empty, nothing is left untranslated by
-- accident, and every key the code reads exists in English. The first group runs the rules on the real files; the
-- second proves, on made-up files, that each mistake is caught.

local ADDON = "AzerothPrestige"
local BASE = "enUS"

-- Strings that are the same in every language on purpose: names.
-- STATS_EVENT*: only placeholders, punctuation and "PP". RANK_*: the rank names (ADR 0010 point 3, M2.11).
local RANKS = { "WOOD", "BONE", "STONE", "COPPER", "TIN", "BRONZE", "IRON", "STEEL", "SILVER", "GOLD", "PLATINUM",
	"MITHRIL", "TRUESILVER", "DARK_IRON", "THORIUM", "TOPAZ", "AMETHYST", "SAPPHIRE", "EMERALD", "RUBY", "DIAMOND",
	"OBSIDIAN", "ARCANITE", "ORICHALCUM", "ELEMENTIUM", "DRAGONITE",
	"CHALLENGER", "MASTER", "GRANDMASTER", "ASCENDANT", "ASPECT", "KEEPER", "TITAN", "CELESTIAL", "LEGEND" }
-- BADGE_EX: "Ex-<rank>" reads the same in Italian.
local SAME = { ADDON_TITLE = true, STATS_EVENT = true, STATS_EVENT_VOID = true, BADGE_EX = true }
for _, id in ipairs(RANKS) do SAME["RANK_" .. id] = true end
-- UI_SUMMARY, UI_TIP_GLOBAL: "Global", "Global Prestige" and "GP" are names (M3.4).
SAME.UI_SUMMARY, SAME.UI_TIP_GLOBAL = true, true
SAME.BADGE_TOOLTIP = true   -- "Prestige: %s": the addon's name for the line, in every language
-- UI_PROFILE_GP, UI_PROFILE_PP, UI_STATS_SHARE, UI_STATS_COL_PP: units, placeholders and punctuation;
-- UI_PROFILE_COL_RANK: "Rank" is the Italian word too (M3.5).
for _, key in ipairs({ "UI_PROFILE_GP", "UI_PROFILE_PP", "UI_STATS_SHARE", "UI_STATS_COL_PP", "UI_PROFILE_COL_RANK" }) do
	SAME[key] = true
end
-- RULE_*: the names the game itself uses in both languages (M3.5).
SAME.RULE_DEL_FULL_CLEAR = true
-- History (M3.6): words that are the same in both languages.
SAME.UI_HIST_COL_PP = true
SAME.UI_HIST_CATEGORY = true
-- Settings (M3.7): words that are the same in both languages, and the unit of the seconds.
for _, key in ipairs({ "SET_FONT", "SET_SECONDS", "SET_DEBUG", "SET_PREVIEW_APEX", "SET_PREVIEW_LEGEND",
	"SET_CHANNEL_MASTER", "SET_CHANNEL_SFX", "SET_CHANNEL_DIALOG" }) do
	SAME[key] = true
end
-- Celebrations (M3.9): units and placeholders only.
for _, key in ipairs({ "CEL_PP", "CEL_MORE", "CEL_HALL_LINE" }) do SAME[key] = true end
-- Badge, privacy and the page of another player (M4.11): words that are the same in both languages, and punctuation.
for _, key in ipairs({ "SET_BADGE", "SET_PRIVACY", "SET_PERCENT", "UI_OTHER_COL_BOSS", "UI_OTHER_HEADER" }) do
	SAME[key] = true
end
-- THEME_*: the theme names (ui-style §3).
for _, id in ipairs({ "PRESTIGE", "NEBULA", "AURORA" }) do SAME["THEME_" .. id] = true end

-- The only keys the code composes (SPEC-01 §9.10): { prefix, suffix, { values } }. Every member must exist in English.
-- The step that adds a family adds it here: CAT_<ID>_DESC with the categories (M1.6, M1.10), WHY_<REASON> with the
-- reasons of the ledger (M1.9), RANK_<ID> and FAMILY_<ID> with the ladder of 35 ranks (M2.11), CEL_APEX_<ID> and
-- CMD_CELEBRATE_<WHY> with the celebrations (M3.9).
local FAMILIES = {
	{ "CAT_", "_DESC", { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" } },
	{ "RANK_", "", RANKS },
	{ "THEME_", "", { "PRESTIGE", "NEBULA", "AURORA" } },
	{ "SET_WAIT_", "", { "COMBAT", "LOADING", "ENCOUNTER", "NPC", "PANELS", "MAP", "TRANSPORT", "CINEMATIC",
		"DEAD" } },
	{ "SET_PREVIEW_", "", { "DIVISION", "MATERIAL", "FAMILY", "APEX", "LEGEND", "DEMOTION" } },
	{ "SET_CHANNEL_", "", { "MASTER", "SFX", "DIALOG" } },
	{ "SET_SOUND_SET_", "", { "DISCREET", "EPIC" } },
	{ "SET_LOG_", "", { "DEBUG", "INFO", "WARN", "ERROR" } },
	{ "FAMILY_", "", { "FORGE", "NOBLE", "CRYSTAL", "MYTH", "ASCENSION" } },
	{ "CEL_APEX_", "", { "CHALLENGER", "MASTER", "GRANDMASTER", "ASCENDANT", "ASPECT", "KEEPER", "TITAN", "CELESTIAL",
		"LEGEND" } },
	{ "CMD_CELEBRATE_", "", { "USAGE", "COMBAT", "BUSY", "FAILED" } },
	{ "RULE_", "", {
		"VAN_BG_WIN", "VAN_BG_LOSS", "VAN_BG_FIRST", "VAN_KB", "VAN_HK",
		"VAN_WPVP_HK", "VAN_DUEL_WIN", "VAN_DUEL_LOSS", "VAN_DUEL_NEWOPP", "VAN_MIL_OBJ",
		"DEL_BOSS", "DEL_BOSS_RAID", "DEL_FIRST_KILL", "DEL_CLEAR", "DEL_FULL_CLEAR",
		"DEL_FIRST_FULL_CLEAR", "DEL_PROGRESS", "DEL_WIPE_LEARN", "PAT_AREA", "PAT_ZONE_FULL",
		"PAT_FLIGHT", "PAT_SECRET", "PAT_LEGACY", "PAT_CONTINENT", "ADV_QUEST",
		"ADV_QUEST_ELITE", "ADV_STORY", "ADV_REP_STANDING", "ADV_LEGACY", "DIP_HELP_LOW",
		"DIP_MENTOR", "DIP_COMMEND", "DIP_EVENT_ATTEND", "DIP_RP_EVENT", "DIP_GUILD_WELCOME",
		"ART_SKILL", "ART_SKILL_MAX", "ART_RECIPE", "ART_RECIPE_RARE", "ART_FIRST_CRAFT",
		"ART_CRAFT", "ART_CRAFT_FOR_OTHER", "MER_AH_SALE", "MER_AH_BUYER", "MER_TRADE",
		"MER_ITEM_VARIETY", "MER_STREAK", "MER_CONTRACT", "STE_EVENT_HOST", "STE_EVENT_SERIES",
		"STE_RECRUIT", "STE_GUILD_ROLE", "STE_COMMEND", "STE_GROUP_LEAD" } },
	{ "WHY_", "", { "BOOST_G", "BOOST_A1", "BOOST_A2", "BOOST_A3", "BOOST_A4", "ALT", "CAP", "LIMIT", "OFF",
		"UNKNOWN_RULE" } },
	{ "UI_HIST_WHY_", "", { "BOOST_G", "BOOST_A1", "BOOST_A2", "BOOST_A3", "BOOST_A4", "ALT",
		"CAP", "LIMIT", "OFF", "UNKNOWN_RULE", "OTHER" } },
	{ "SET_BADGE_MODE_", "", { "BOTH", "GLOBAL", "NONE", "ONE" } },
	{ "SET_BADGE_SHOW_", "", { "PLATES", "TARGET", "GROUP", "CHAT" } },
	{ "SET_BADGE_", "", { "ABOVE", "LEFT", "RIGHT" } },
	{ "SET_NET_TRAFFIC_", "", { "NORMAL", "LOW" } },
	{ "UI_OTHER_STATE_", "", { "WAITING", "SHOWN", "PRIVATE", "UNHEARD", "NOANSWER", "TRIAL", "GONE" } },
	-- plan E: the answers of Domain/Backup/; those of the import alone come with E.3
	{ "IMPORT_", "", { "NOT_READY", "COMBAT", "NO_BOX", "EMPTY", "TOO_LONG", "NOT_OURS", "NEWER_TEXT", "NO_TOOLS", "CUT", "CHANGED",
		"DAMAGED", "FAILED" } },
	{ "UI_HIST_SUBJECT_", "", { "ENC", "INST", "QUEST", "REP", "STORY", "AREA",
		"ZONE", "CONTINENT", "NODE", "SECRET", "SKILL", "RECIPE" } },
}

-- The rules --------------------------------------------------------------------------------------------------------

-- Runs one locale file against a stand-in for AceLocale: what NewLocale was asked, and the entries in file order.
local function readLocale(lang, source)
	local file = { lang = lang, order = {}, values = {}, twice = {} }
	local strings = setmetatable({}, { __newindex = function(_, key, value)
		if file.values[key] ~= nil then
			file.twice[#file.twice + 1] = tostring(key)
		else
			file.order[#file.order + 1] = key
			file.values[key] = value
		end
	end })
	local env = { LibStub = function()
		return { NewLocale = function(_, addon, language, default)
			file.addon, file.language, file.default = addon, language, default
			return strings
		end }
	end }
	local chunk = assert(loadstring(source, "@Locales/" .. lang .. ".lua"))
	setfenv(chunk, env)
	chunk(ADDON)
	return file
end

local function validKey(key)
	return type(key) == "string" and key:find("^[A-Z][A-Z0-9_]*$") ~= nil and key:find("_", 1, true) ~= nil
		and not key:find("__", 1, true) and key:sub(-1) ~= "_"
end

-- "%d of %s" -> "d s", in order (a literal %% is not a placeholder).
local function placeholders(value)
	local out = {}
	for kind in value:gsub("%%%%", ""):gmatch("%%(.?)") do out[#out + 1] = kind end
	return table.concat(out, " ")
end

-- ASCII only: %s follows the C locale, which may take the last byte of "à" for a space.
local function isSpaceByte(byte) return byte == 32 or (byte ~= nil and byte >= 9 and byte <= 13) end

local function sortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys)
	return keys
end

-- locales: { [language] = source of Locales/<language>.lua }; sources: { [file name] = source of an addon file }.
-- Returns the list of problems, empty when every rule holds.
local function localeProblems(locales, sources, families, same)
	local problems = {}
	local function report(text) problems[#problems + 1] = text end
	if not locales[BASE] then
		report("there is no " .. BASE .. ".lua")
		return problems
	end
	local files = {}
	for _, lang in ipairs(sortedKeys(locales)) do
		local file = readLocale(lang, locales[lang])
		files[lang] = file
		if file.addon ~= ADDON or file.language ~= lang or (file.default == true) ~= (lang == BASE) then
			report(lang .. ": NewLocale must name " .. ADDON .. " and " .. lang
				.. (lang == BASE and ", as the default" or ", not as the default"))
		end
		for _, key in ipairs(file.twice) do report(lang .. ": " .. key .. " is defined twice") end
		for _, key in ipairs(file.order) do
			local value = file.values[key]
			local at = lang .. ": " .. tostring(key)
			if not validKey(key) then report(at .. " is not an UPPER_SNAKE key of the form <AREA>_<NAME>") end
			if type(value) ~= "string" or not value:find("[^ \t\r\n]") then
				report(at .. " is not a non-empty string")
			else
				if isSpaceByte(value:byte(1)) or isSpaceByte(value:byte(-1)) then report(at .. " has a space at an end") end
				for kind in placeholders(value):gmatch("%S+") do
					if kind ~= "s" and kind ~= "d" then report(at .. " uses a placeholder other than %s and %d") end
				end
				if value:find("%%$") and not value:find("%%%%$") then report(at .. " ends with a lone %") end
				if value:find("|c%x%x%x%x%x%x%x%x") or value:find("|cn", 1, true) or value:find("|r", 1, true) then
					report(at .. " has a colour code (colours belong to the theme)")
				end
			end
		end
	end

	local base = files[BASE]
	for _, lang in ipairs(sortedKeys(files)) do
		local file = files[lang]
		if lang ~= BASE then
			for _, key in ipairs(base.order) do
				if file.values[key] == nil then report(lang .. ": " .. tostring(key) .. " is missing") end
			end
			local common = {}
			for _, key in ipairs(file.order) do
				local english, value = base.values[key], file.values[key]
				if english == nil then
					report(lang .. ": " .. tostring(key) .. " is not an English key")
				else
					common[#common + 1] = key
					if type(english) == "string" and type(value) == "string" then
						if placeholders(value) ~= placeholders(english) then
							report(lang .. ": " .. key .. " has other placeholders than the English string")
						end
						if value == english and not same[key] then
							report(lang .. ": " .. key .. " is identical to English: translate it or list it as intended")
						end
					end
				end
			end
			local expected = {}
			for _, key in ipairs(base.order) do
				if file.values[key] ~= nil then expected[#expected + 1] = key end
			end
			if table.concat(common, " ") ~= table.concat(expected, " ") then
				report(lang .. ": the keys are not in the order of " .. BASE)
			end
		end
	end

	for _, key in ipairs(sortedKeys(same)) do
		if base.values[key] == nil then report("the list of identical strings names an unknown key: " .. key) end
	end

	-- The keys the code reads: L["KEY"], and the help keys passed as strings to RegisterCommand.
	for _, name in ipairs(sortedKeys(sources)) do
		local source = sources[name]
		local used = {}
		for key in source:gmatch('L%["([^"]+)"%]') do used[key] = true end
		for key in source:gmatch('"(HELP_[A-Z0-9_]+)"') do used[key] = true end
		for _, key in ipairs(sortedKeys(used)) do
			if base.values[key] == nil then report(name .. " reads " .. key .. ", which has no English string") end
		end
	end
	for _, family in ipairs(families) do
		for _, member in ipairs(family[3]) do
			local key = family[1] .. member .. family[2]
			if base.values[key] == nil then report("the family key " .. key .. " has no English string") end
		end
	end
	return problems
end

-- The real files -----------------------------------------------------------------------------------------------------

local function realFiles()
	local locales, sources = {}, {}
	for _, name in ipairs(Mock.loadedFiles) do
		local lang = name:match("^AzerothPrestige/Locales/([^/]+)%.lua$")
		if lang then
			locales[lang] = Mock.ReadSource(name)
		elseif name:find("^AzerothPrestige/") and not name:find("^AzerothPrestige/Libs/") then
			sources[name] = Mock.ReadSource(name)
		end
	end
	return locales, sources
end

describe("the locale files of the addon", function()
	it("are all read: English, Italian and every other one in Locales/", function()
		local locales, sources = realFiles()
		notNil(locales.enUS)
		notNil(locales.itIT)
		notNil(sources["AzerothPrestige/Core/Init.lua"])
		local english = readLocale("enUS", locales.enUS)
		truthy(#english.order >= 6, "the table was really read")
		notNil(english.values.ADDON_TITLE)
	end)

	it("follow every rule", function()
		local locales, sources = realFiles()
		deepEq(localeProblems(locales, sources, FAMILIES, SAME), {})
	end)

	it("format with sample arguments in every language", function()
		for lang, source in pairs((realFiles())) do
			local file = readLocale(lang, source)
			for _, key in ipairs(file.order) do
				local value, args = file.values[key], {}
				for kind in placeholders(value):gmatch("%S+") do args[#args + 1] = kind == "s" and "x" or 7 end
				local ok, err = pcall(string.format, value, unpack(args))
				truthy(ok, lang .. " " .. key .. " does not format: " .. tostring(err))
			end
		end
	end)

	for _, lang in ipairs({ "enUS", "itIT", "deDE" }) do
		local shown = lang == "deDE" and "enUS" or lang
		it("a " .. lang .. " client reads the " .. shown .. " strings", function()
			T.boot(function(M) M.player.locale = lang end)
			local file = readLocale(shown, (realFiles())[shown])
			for _, key in ipairs(file.order) do eq(NS.L[key], file.values[key], key) end
		end)
	end

	it("a key without a string is also an error in the running game", function()
		eq(NS.L["NOPE_KEY"], "NOPE_KEY")
		eq(#Mock.errors, 1)
		contains(Mock.errors[1].message, "NOPE_KEY")
		Mock.ClearErrors()
	end)
end)

-- The rules' own cases -----------------------------------------------------------------------------------------------

local HEAD = 'local ADDON = ...\nlocal L = LibStub("AceLocale-3.0"):NewLocale(ADDON, "%s"%s)\nif not L then return end\n'

local function locale(lang, body)
	return HEAD:format(lang, lang == "enUS" and ", true" or "") .. body
end

local ENGLISH = 'L["A_ONE"] = "one %s of %d"\nL["HELP_TWO"] = "100%% two"\nL["ADDON_TITLE"] = "Name"\n'
local ITALIAN = 'L["A_ONE"] = "uno %s di %d"\nL["HELP_TWO"] = "100%% due"\nL["ADDON_TITLE"] = "Name"\n'
local CODE = 'print(L["A_ONE"], "HELP_TWO")\n'

-- The problems of the good pair of files with one change: change(locales, sources, families, same).
local function problemsWith(change)
	local locales = { enUS = locale("enUS", ENGLISH), itIT = locale("itIT", ITALIAN) }
	local sources, families, same = { ["Core/X.lua"] = CODE }, {}, { ADDON_TITLE = true }
	if change then change(locales, sources, families, same) end
	return localeProblems(locales, sources, families, same)
end

-- Replaces `old` (plain text) with `new` in the Italian file's body.
local function italian(old, new)
	return function(locales)
		local first, last = ITALIAN:find(old, 1, true)
		if not first then error("the case cannot find " .. old, 0) end
		locales.itIT = locale("itIT", ITALIAN:sub(1, first - 1) .. new .. ITALIAN:sub(last + 1))
	end
end

local function caught(change, expected)
	local problems = problemsWith(change)
	local text = table.concat(problems, "\n")
	truthy(text:find(expected, 1, true), "expected a problem containing '" .. expected .. "', got: " .. text)
end

describe("the locale rules", function()
	it("accept a good pair of files", function()
		deepEq(problemsWith(), {})
	end)

	it("catch a missing key", function()
		caught(italian('L["HELP_TWO"] = "100%% due"\n', ""), "itIT: HELP_TWO is missing")
	end)

	it("catch an unknown key", function()
		caught(function(locales) locales.itIT = locale("itIT", ITALIAN .. 'L["A_EXTRA"] = "x"\n') end,
			"itIT: A_EXTRA is not an English key")
	end)

	it("catch a missing placeholder", function()
		caught(italian("uno %s di %d", "uno %s"), "A_ONE has other placeholders")
	end)

	it("catch an extra placeholder", function()
		caught(italian("100%% due", "%s due"), "HELP_TWO has other placeholders")
	end)

	it("catch swapped placeholders", function()
		caught(italian("uno %s di %d", "uno %d di %s"), "A_ONE has other placeholders")
	end)

	it("catch a placeholder of another kind", function()
		caught(italian("uno %s di %d", "uno %s di %s"), "A_ONE has other placeholders")
		caught(italian("100%% due", "%.1f due"), "other than %s and %d")
		caught(italian("100%% due", "due %"), "ends with a lone %")
	end)

	it("catch an empty or blank string, and a value that is not a string", function()
		caught(italian('"100%% due"', '""'), "HELP_TWO is not a non-empty string")
		caught(italian('"100%% due"', '"   "'), "HELP_TWO is not a non-empty string")
		caught(italian('"100%% due"', "true"), "HELP_TWO is not a non-empty string")
	end)

	it("catch a space at either end, but not an accented last letter", function()
		caught(italian('"100%% due"', '"due "'), "has a space at an end")
		caught(italian('"100%% due"', '" due"'), "has a space at an end")
		deepEq(problemsWith(italian('"100%% due"', '"così sarà"')), {})
	end)

	it("catch a colour code", function()
		caught(italian('"100%% due"', '"|cffff0000due|r"'), "colour code")
	end)

	it("catch a key defined twice", function()
		caught(function(locales) locales.itIT = locale("itIT", ITALIAN .. 'L["HELP_TWO"] = "ancora"\n') end,
			"HELP_TWO is defined twice")
	end)

	it("catch a key that is not UPPER_SNAKE", function()
		for _, key in ipairs({ "lower_case", "NOAREA", "A__B", "A_B_" }) do
			caught(function(locales) locales.enUS = locale("enUS", ENGLISH .. 'L["' .. key .. '"] = "x"\n') end,
				key .. " is not an UPPER_SNAKE key")
		end
	end)

	it("catch another order of the keys", function()
		caught(function(locales)
			locales.itIT = locale("itIT",
				'L["HELP_TWO"] = "100%% due"\nL["A_ONE"] = "uno %s di %d"\nL["ADDON_TITLE"] = "Name"\n')
		end, "not in the order of enUS")
	end)

	it("catch a string left in English", function()
		caught(italian("uno %s di %d", "one %s of %d"), "A_ONE is identical to English")
		caught(function(_, _, _, same) same.A_GONE = true end, "unknown key: A_GONE")
	end)

	it("catch a wrong NewLocale", function()
		caught(function(locales) locales.itIT = HEAD:format("itIT", ", true") .. ITALIAN end, "not as the default")
		caught(function(locales) locales.enUS = HEAD:format("enUS", "") .. ENGLISH end, "as the default")
		caught(function(locales) locales.itIT = locale("frFR", ITALIAN) end, "NewLocale must name")
		caught(function(locales) locales.itIT = (locales.itIT:gsub("NewLocale%(ADDON", 'NewLocale("Other"')) end,
			"NewLocale must name")
	end)

	it("catch a missing English file", function()
		caught(function(locales) locales.enUS = nil end, "there is no enUS.lua")
	end)

	it("treat every other language the same way", function()
		caught(function(locales) locales.frFR = locale("frFR", 'L["A_ONE"] = "un %s"\n') end,
			"frFR: HELP_TWO is missing")
		caught(function(locales) locales.frFR = locale("frFR", 'L["A_ONE"] = "un %s"\n') end,
			"frFR: A_ONE has other placeholders")
	end)

	it("catch a key the code reads that has no English string", function()
		caught(function(_, sources) sources["Core/Y.lua"] = 'x(L["A_NONE"])\n' end,
			"Core/Y.lua reads A_NONE")
		caught(function(_, sources) sources["Core/Y.lua"] = 'x("y", "HELP_NONE")\n' end,
			"Core/Y.lua reads HELP_NONE")
	end)

	it("catch a missing member of a composed family", function()
		caught(function(_, _, families) families[1] = { "CAT_", "_DESC", { "VAN" } } end, "CAT_VAN_DESC")
		deepEq(problemsWith(function(_, _, families) families[1] = { "A_", "", { "ONE" } } end), {})
	end)
end)
