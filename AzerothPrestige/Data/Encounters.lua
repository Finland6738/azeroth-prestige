-- Encounters: the instances and their bosses, with the content levels L of Delver (SPEC-03 §7.12.2, §7.12.7, §7.12.8,
-- SPEC-01 §9.12). Lua 5.1. Pure data and pure functions: no game API, no _G. New in Azeroth Prestige.
--
-- Curation notes (SPEC-11 Q29, risk R13): nothing here is copied from a third-party database. The entries come from
-- the development export that the owner runs once in the game (src = "api", read from the client's own API) or from
-- what the owner observes in the game (src = "obs"): written by hand, or the bosses a development build records while
-- the owner plays (the part "observed" of the export, M2.13, SPEC-11 Q33; on WoW Forever the journal is empty). Until
-- that export exists the tables are empty: an encounter the table does not know falls back to the boss level or the
-- LFG levels the client gives, else no event (NO_LEVEL, Q26). The format and the checks are in Tests/test_content.lua, with made-up sample data in
-- Tests/fixtures/content_sample.lua (never shipped). Raise `version` whenever the content changes; a corrected value
-- counts only for the events after it (the context saves l).
--
--   instances[instanceID] = { l, g = 5|10|20|40, raid, last = encounterID, bosses = { encounterID, ... },
--                             optional = { encounterID, ... }, src }   -- l = the level of clear and full clear
--   encounters[encounterID] = { i = instanceID, l, src }
local _, ns = ...
local Encounters = { version = 1, instances = {}, encounters = {} }
ns.Encounters, ns.modules = Encounters, ns.modules or {}
ns.modules.Encounters = Encounters

local type, ipairs = type, ipairs

function Encounters.Instance(instanceID) return Encounters.instances[instanceID] end
function Encounters.Encounter(encounterID) return Encounters.encounters[encounterID] end

-- The level of a boss: its own l, else the l of its instance; nil when the table does not know it.
function Encounters.Level(encounterID)
	local e = Encounters.encounters[encounterID]
	if type(e) ~= "table" then return nil end
	if type(e.l) == "number" then return e.l end
	local inst = Encounters.instances[e.i]
	return type(inst) == "table" and inst.l or nil
end

-- The instanceID of an encounter, nil when unknown.
function Encounters.InstanceOf(encounterID)
	local e = Encounters.encounters[encounterID]
	return type(e) == "table" and e.i or nil
end

-- true when the boss is needed for the full clear of its instance (in `bosses`, not only in `optional`).
function Encounters.IsRequired(instanceID, encounterID)
	local inst = Encounters.instances[instanceID]
	if type(inst) ~= "table" or type(inst.bosses) ~= "table" then return false end
	for _, id in ipairs(inst.bosses) do
		if id == encounterID then return true end
	end
	return false
end

-- Replaces the content (the content block below, written by tools/gen_content.py, or a fixture in the tests).
function Encounters.Set(data)
	data = type(data) == "table" and data or {}
	Encounters.version = data.version or Encounters.version
	Encounters.instances = type(data.instances) == "table" and data.instances or {}
	Encounters.encounters = type(data.encounters) == "table" and data.encounters or {}
end

-- @content-begin: tools/gen_content.py rewrites the lines up to @content-end from a content export (entries with
-- src = "obs" are hand corrections and are kept). Edit an entry by hand only with src = "obs".
Encounters.Set({
	version = 1,
	instances = {},
	encounters = {},
})
-- @content-end
