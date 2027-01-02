-- Config, the rules (SPEC-01 §9.7.8, SPEC-04 §10.1, §10.2): what the two SavedVariables are. The schema, the names, the
-- limits, the defaults, the rule of every field and of every setting, and the development flag. Only data: nothing here
-- reads or changes what is saved. Lua 5.1.
-- Adapted from Azeroth Accord (Core/Config.lua), same owner, GPL-3.0 (ADR 0013), as the other parts of Core/Config/: the
-- load, the migration runner, the read-only copy, the rules by path, Get / Set, EstimateSize and the debug block come from
-- there. Changed: the field is `schema` (not `schemaVersion`), the variables and defaults are those of SPEC-04 §10, the
-- ledger events are validated and the broken ones set aside in `bad`, `myChars` and the character key are new; the account
-- token, the per-guild tables and the views are left out.
--
-- One file for each job of ns.Config (S.5), in this order:
--   Rules       what the data is: schema, defaults, rules by path
--   Repair      brings a table within the rules; pure, it touches only the table it is given
--   Migrations  one function for each schema, and what runs them in order; pure
--   Load        both variables at ADDON_LOADED, read-only mode, the list of the problems
--   Access      reading and writing a value
--   Character   who is playing: the key, the id, myChars, a character made again with an old name
--   Report      sizes, what the player is told at login, the lines of /azp debug
-- A part takes from ns.Config what an earlier one put there, while the files load; what a later one has it asks when called.
-- The table of the character can be replaced during a session (SetAsideFormer, PutHistory): nobody keeps Config.db.char.
--
--   AzerothPrestigeDB      (account)   = { schema, myChars[charKey], settings, profiles[charKey] (M4.4) }
--   AzerothPrestigeCharDB  (character) = { schema, charKey, id, guid, played, createdAt, rv, points, peak, ledger,
--                                         compact, oneTime, boost, bad, settings, former (the deleted characters of this name),
--                                         joined, imported, before (the import of a text) }
local ADDON, ns = ...
local Config = {}
ns.Config, ns.modules = Config, ns.modules or {}
ns.modules.Config = Config

local ipairs = ipairs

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
Config.MAX_JOINED = 20     -- entries of char.joined (SPEC-04 §10.9.2)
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
		points = categories(0),   -- integers >= 0, a cache of the recompute (Domain/Ledger/, M1.8)
		peak = peakDefault,       -- ladder step 1..104 per category and for the Global, never lower
		ledger = {},              -- the events of SPEC-04 §10.4
		compact = {},             -- ["ruleId:subject"] = { n, pp, pv, t1, t2 }
		oneTime = {},             -- ["ruleId:subject"] = time it was used
		boost = { spans = {}, quests = {}, reps = {} },   -- the anti-boost state (Domain/Boost/, M1.9)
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
	-- M4.4: the profiles of the other players, [charKey] = one line of text (Domain/Profiles/Line.lua, which checks
	-- it when it is read). Absent until the first one and with the switch "network" off, so it has no default (ADR 0017).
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
	-- M4.5: the version of the player's own profile and the hash it had (Network/Sync/Profile.lua); absent until the first one
	-- and with the switch "network" off, so they have no default (ADR 0017).
	["char.profileVersion"] = { type = "number", optional = true, minimum = 1, maximum = 64 ^ 4 - 1, integer = true },
	["char.profileHash"] = { type = "number", optional = true, minimum = 0, maximum = 2 ^ 32 - 1, integer = true },
	-- M4.6: the witnesses of our events and the confirmations we sent (Domain/Attestation.lua, which checks the entries);
	-- absent until the first one and with the switch "network" off.
	["char.witness"] = { type = "table", optional = true },
	["char.witnessLog"] = { type = "table", optional = true },
	-- The characters that had this name before (Config:SetAsideFormer, D-65); absent until there is one
	["char.former"] = { type = "table", optional = true, keepBad = true },
	-- The import of a text (Domain/Backup/, SPEC-04 §10.9.6-10.9.8): the ids of the other histories that are in this one, the
	-- mark that the others see, and the history of before the last import. Absent until the first one; Repair.lua looks inside.
	["char.joined"] = { type = "table", optional = true, keepBad = true },
	["char.imported"] = { type = "table", optional = true, keepBad = true },
	["char.before"] = { type = "table", optional = true, keepBad = true },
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
