-- Professions: the absolute skill cap, the secondary skill lines and the recipes with the skill they require, for
-- Artisan (SPEC-03 §7.6, §7.12.5, §7.12.8, SPEC-01 §9.12). Lua 5.1. Pure data and pure functions: no game API, no _G.
-- New in Azeroth Prestige.
--
-- Curation notes (SPEC-11 Q26, Q29, risk R13): nothing here is copied from a third-party database. The skill lines
-- and the recipes come from the development export (src = "api") or from what the owner observes in the game
-- (src = "obs"). Until then `lines` and `recipes` are empty: the position of a profession in GetProfessions says
-- whether it is secondary (`lines` is only the fallback, for M0.9), and a recipe without rs counts as rs = 0 (10 PP,
-- 50 if rare, Q26). Made-up sample data for the tests is in Tests/fixtures/content_sample.lua (never shipped). Raise
-- `version` whenever the content changes.
--
--   MAX_SKILL = 300 (🔍 V10)
--   lines[skillLineID] = { sec = secondary profession }
--   recipes[recipeID] = { rs = required skill 1..300, rare, src }
local _, ns = ...
local Professions = { version = 1, MAX_SKILL = 300, lines = {}, recipes = {} }
ns.Professions, ns.modules = Professions, ns.modules or {}
ns.modules.Professions = Professions

local type = type

function Professions.Recipe(recipeID) return Professions.recipes[recipeID] end

-- true or false when the table knows the skill line, nil when it does not. The fallback of the position in
-- GetProfessions (SPEC-03 §7.12.5): Trackers/Artisan.lua does not use it until M0.9 says so.
function Professions.IsSecondary(skillLineID)
	local line = Professions.lines[skillLineID]
	if type(line) ~= "table" then return nil end
	return line.sec == true
end

-- Replaces the content (the content block below, written by tools/gen_content.py, or a fixture in the tests).
function Professions.Set(data)
	data = type(data) == "table" and data or {}
	Professions.version = data.version or Professions.version
	Professions.MAX_SKILL = data.MAX_SKILL or Professions.MAX_SKILL
	Professions.lines = type(data.lines) == "table" and data.lines or {}
	Professions.recipes = type(data.recipes) == "table" and data.recipes or {}
end

-- @content-begin: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with
-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".
Professions.Set({
	version = 1,
	MAX_SKILL = 300,
	lines = {},
	recipes = {},
})
-- @content-end
