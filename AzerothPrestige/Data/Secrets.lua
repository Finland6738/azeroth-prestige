-- Secrets: the curated hidden places of PAT_SECRET (SPEC-03 §7.12.4, §7.12.8, SPEC-01 §9.12). Lua 5.1. Pure data and
-- pure functions: no game API, no _G. New in Azeroth Prestige.
--
-- Curation notes (SPEC-11 Q28, risk R13): the owner chooses the secrets and their value (100-500 PP), and measures
-- each place in the game with a development command (/azp where: map and position, checklist M2); coordinates are
-- never taken from a third-party database. Until then the list is empty: PAT_SECRET gives no points and the position
-- polling never starts. An id is letters, digits and "_", unique, and never reused (it is the subject of PAT_SECRET).
-- Made-up sample data for the tests is in Tests/fixtures/content_sample.lua (never shipped). Raise `version` whenever
-- the content changes.
--
--   list = { { id, m = uiMapID, x, y = normalised point, r = radius in yards (5-50), v = PP (100-500), src }, ... }
--
-- SAMPLE entry, MADE UP, to show the format only (a comment, so it is never loaded):
--   { id = "s01", m = 9411, x = 0.4512, y = 0.3301, r = 15, v = 250, src = "obs" },
local _, ns = ...
local Secrets = { version = 1, list = {} }
ns.Secrets, ns.modules = Secrets, ns.modules or {}
ns.modules.Secrets = Secrets

local type, ipairs = type, ipairs

local byId, byMap = {}, {}   -- rebuilt by Set

local function index()
	byId, byMap = {}, {}
	for _, s in ipairs(Secrets.list) do
		if type(s) == "table" and s.id ~= nil then
			byId[s.id] = s
			if s.m ~= nil then
				byMap[s.m] = byMap[s.m] or {}
				byMap[s.m][#byMap[s.m] + 1] = s
			end
		end
	end
end

function Secrets.Get(id) return byId[id] end

-- The secrets of a map, in the order of the list; an empty list when none.
function Secrets.OnMap(mapID)
	local out = {}
	for i, s in ipairs(byMap[mapID] or {}) do out[i] = s end
	return out
end

-- true when a map has at least one secret (the coarse check of the polling, SPEC-01 §17).
function Secrets.HasMap(mapID) return byMap[mapID] ~= nil end

-- Replaces the content (the content block below, or a fixture in the tests).
function Secrets.Set(data)
	data = type(data) == "table" and data or {}
	Secrets.version = data.version or Secrets.version
	Secrets.list = type(data.list) == "table" and data.list or {}
	index()
end

-- @content-begin: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with
-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".
Secrets.Set({
	version = 1,
	list = {},
})
-- @content-end
