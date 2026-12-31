-- Restrictions: the one place that knows whether the client restricts the addon now (SPEC-01 §3.2, §9.2, §9.7.7):
-- combat, boss encounter, chat lockdown, restricted map (dungeon, raid), trial account. Every change is published on
-- the bus as RESTRICTIONS_CHANGED(key, value). Lua 5.1. New in Azeroth Prestige (SPEC-01 §9.11), built on the chat
-- restriction functions of Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013).
--
-- Combat and chat lockdown are azeroth-lib's answer (AzerothLib-Client-1.0, ADR 0020): it hears the fight itself and
-- looks once a second while something it knows is restricted, so the addon has no timer of its own here. When the
-- client does not say, they count as restricted. Encounter, restricted map, trial and instance type are read here: the
-- library does not have them. Each of our events also makes the library look again, so that what began with them is
-- seen and followed to its end.
--
-- What the M0 probe has not confirmed yet (🔍 V5): when the chat lockdown starts and ends, whether battlegrounds count
-- as restricted maps, and ADDON_RESTRICTION_STATE_CHANGED. A lockdown that begins with none of these events, while the
-- library knows of nothing restricted, is seen only at the next one: whoever sends (M4) asks Client.Restricted("chat").
local ADDON, ns = ...
local Restrictions = {}
ns.Restrictions, ns.modules = Restrictions, ns.modules or {}
ns.modules.Restrictions = Restrictions

local pairs, ipairs, tostring = pairs, ipairs, tostring
local Compat = ns.Compat
local Safe = LibStub("AzerothLib-Safe-1.0")
local Client = LibStub("AzerothLib-Client-1.0")

Restrictions.KEYS = { "combat", "encounter", "chatLockdown", "restrictedMap", "trial" }
-- Instance types that make a restricted map; "pvp" (battlegrounds) waits for probe check V5 🔍 (SPEC-01 §9.7.7).
Restrictions.RESTRICTED_INSTANCES = { party = true, raid = true }
-- The kinds of azeroth-lib's Client that are ours, and their key here.
local CLIENT_KEYS = { combat = "combat", chat = "chatLockdown" }

local state = { combat = false, encounter = false, chatLockdown = false, restrictedMap = false, instanceType = "none",
	trial = false }
local changes, started = 0, false

---------------------------------------------------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------------------------------------------------

local function set(key, value)
	if state[key] == value then return end
	state[key] = value
	if key == "instanceType" then return end   -- not a restriction of its own: restrictedMap follows it
	changes = changes + 1
	ns.Log.Debug("Restrictions", "%s = %s", key, tostring(value))
	ns.Bus:Emit("RESTRICTIONS_CHANGED", key, value)
end

-- A copy of the state: { combat, encounter, chatLockdown, restrictedMap, instanceType, trial }.
function Restrictions.State()
	local copy = {}
	for k, v in pairs(state) do copy[k] = v end
	return copy
end

function Restrictions.InCombat() return state.combat end
function Restrictions.InEncounter() return state.encounter end
function Restrictions.ChatLockdown() return state.chatLockdown end
function Restrictions.RestrictedMap() return state.restrictedMap end
function Restrictions.IsTrial() return state.trial end

-- true while one of combat, encounter, restricted map or chat lockdown holds.
function Restrictions.AnyActive()
	return state.combat or state.encounter or state.restrictedMap or state.chatLockdown
end

-- A boolean answer of the client, or nil when it did not answer readably.
local function ask(path)
	local s, v = Safe.Call(path)
	if s == "ok" then return v and true or false end
	return nil, s
end

-- What the library tells: true, false, or nil when the client does not say, which counts as restricted.
local function onClient(what, value)
	local key = CLIENT_KEYS[what]
	if key then set(key, value ~= false) end
end

-- Listens to the library. Asked again (now = true), it looks at once, tells what changed and goes on looking while
-- something is restricted or unknown.
local function lookAtClient() Client.Listen(onClient, true) end

local function readMap()
	local _, kind = Compat.Instance.Info()
	if kind == nil then return end   -- unknown: keep what was known
	set("instanceType", kind)
	set("restrictedMap", Restrictions.RESTRICTED_INSTANCES[kind] == true)
end

-- Reads every state from the client again. An encounter or trial state the client does not answer readably keeps its
-- value; combat and chat then count as restricted.
function Restrictions.Refresh()
	lookAtClient()
	local encounter = ask("C_InstanceEncounter.IsEncounterInProgress")
	if encounter ~= nil then set("encounter", encounter) end
	readMap()
	local trial = Compat.Player.IsTrial()
	if trial ~= nil then set("trial", trial) end
end

---------------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------------

local handlers = {}

function handlers.ENCOUNTER_START()
	set("encounter", true)
	lookAtClient()
end

function handlers.ENCOUNTER_END()
	set("encounter", false)
	lookAtClient()
end

function handlers.PLAYER_ENTERING_WORLD() Restrictions.Refresh() end
function handlers.ZONE_CHANGED_NEW_AREA() Restrictions.Refresh() end
function handlers.ADDON_RESTRICTION_STATE_CHANGED() Restrictions.Refresh() end   -- 🔍 V5

Restrictions.EVENTS = { "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
	"ADDON_RESTRICTION_STATE_CHANGED" }

local events = LibStub("AceEvent-3.0"):Embed({})
Restrictions.registered = {}

-- Registers the events and reads the state (ns.OnEnable, at PLAYER_LOGIN). An event the client does not have is
-- skipped (the real client raises when registering one).
function Restrictions:Start()
	if started then return end
	started = true
	for _, event in ipairs(Restrictions.EVENTS) do
		local ok = pcall(events.RegisterEvent, events, event, function() handlers[event]() end)
		Restrictions.registered[event] = ok or nil
		if not ok then ns.Log.Warn("Restrictions", "event %s could not be registered", event) end
	end
	Restrictions.Refresh()
end

function Restrictions:DebugLines()
	local parts = {}
	for _, key in ipairs(Restrictions.KEYS) do parts[#parts + 1] = key .. "=" .. tostring(state[key]) end
	return {
		"State: " .. table.concat(parts, ", ") .. ", instanceType=" .. tostring(state.instanceType),
		("Changes: %d"):format(changes),
	}
end

ns.OnEnable(function() Restrictions:Start() end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Restrictions", function() return Restrictions:DebugLines() end)
end
