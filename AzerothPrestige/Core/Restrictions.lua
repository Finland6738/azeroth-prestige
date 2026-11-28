-- Restrictions: the one place that knows whether the client restricts the addon now (SPEC-01 §3.2, §9.2, §9.7.7):
-- combat, boss encounter, chat lockdown, restricted map (dungeon, raid), trial account. Every change is published on
-- the bus as RESTRICTIONS_CHANGED(key, value). Lua 5.1. New in Azeroth Prestige (SPEC-01 §9.11), built on the chat
-- restriction functions of Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013).
--
-- What the M0 probe has not confirmed yet (🔍 V5): when the chat lockdown starts and ends, whether battlegrounds count
-- as restricted maps, and ADDON_RESTRICTION_STATE_CHANGED. Until then the chat lockdown is read again every second
-- while anything is restricted, and a lockdown answer that is secret or fails counts as a lockdown (the safe side).
local ADDON, ns = ...
local Restrictions = {}
ns.Restrictions, ns.modules = Restrictions, ns.modules or {}
ns.modules.Restrictions = Restrictions

local type, pairs, ipairs, select, tostring, unpack = type, pairs, ipairs, select, tostring, unpack
local Compat = ns.Compat

Restrictions.KEYS = { "combat", "encounter", "chatLockdown", "restrictedMap", "trial" }
-- Instance types that make a restricted map; "pvp" (battlegrounds) waits for probe check V5 🔍 (SPEC-01 §9.7.7).
Restrictions.RESTRICTED_INSTANCES = { party = true, raid = true }
Restrictions.POLL_SECONDS = 1
local POLL_TAG = "Restrictions.chatLockdown"

local state = { combat = false, encounter = false, chatLockdown = false, restrictedMap = false, instanceType = "none",
	trial = false }
local changes, started = 0, false
local pending, pendingOrder = {}, {}   -- OutOfCombat: tag -> fn, and the tags in the order they came

---------------------------------------------------------------------------------------------------------------------
-- SafeGet
---------------------------------------------------------------------------------------------------------------------

-- The values of fn(...) under pcall, with every secret value replaced by nil (the count of values is kept). An error,
-- or fn not a function, gives nil. Never raises, whatever the arguments.
local function pack(...) return select("#", ...), { ... } end

function Restrictions.SafeGet(fn, ...)
	local n, result = pack(Compat.Run(fn, ...))
	if result[1] ~= Compat.AVAILABLE and result[1] ~= Compat.RESTRICTED then return nil end
	return unpack(result, 2, n)
end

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
	local s, v = Compat.Call(path)
	if s == Compat.AVAILABLE then return v and true or false end
	return nil, s
end

local function readLockdown()
	local v, s = ask("C_ChatInfo.InChatMessagingLockdown")
	if v ~= nil then return v end
	if s == Compat.MISSING then return false end   -- nothing to read: the send results decide (M4)
	return true                                    -- secret or failing: the safe side
end

local poll

-- Starts the 1 s re-reading of the chat lockdown while something is restricted, and stops it when nothing is.
local function updatePoll()
	local running = ns.Scheduler.Has(POLL_TAG)
	if Restrictions.AnyActive() then
		if not running then ns.Scheduler.Every(Restrictions.POLL_SECONDS, poll, POLL_TAG) end
	elseif running then
		ns.Scheduler.CancelTag(POLL_TAG)
	end
end

poll = function()
	set("chatLockdown", readLockdown())
	updatePoll()
end

local function readMap()
	local _, kind = Compat.Instance.Info()
	if kind == nil then return end   -- unknown: keep what was known
	set("instanceType", kind)
	set("restrictedMap", Restrictions.RESTRICTED_INSTANCES[kind] == true)
end

-- Reads every state from the client again. A state the client does not answer readably keeps its value.
function Restrictions.Refresh()
	local combat = ask("InCombatLockdown")
	if combat ~= nil then set("combat", combat) end
	local encounter = ask("C_InstanceEncounter.IsEncounterInProgress")
	if encounter ~= nil then set("encounter", encounter) end
	readMap()
	local trial = Compat.Player.IsTrial()
	if trial ~= nil then set("trial", trial) end
	set("chatLockdown", readLockdown())
	updatePoll()
end

---------------------------------------------------------------------------------------------------------------------
-- Out of combat
---------------------------------------------------------------------------------------------------------------------

local function runSafely(tag, fn)
	local ok, err = pcall(fn)
	if not ok then ns.Log.Error("Restrictions", "out of combat %s failed: %s", tostring(tag), tostring(err):sub(1, 160)) end
end

-- Runs fn now when out of combat; in combat, once at PLAYER_REGEN_ENABLED (a second call with the same tag replaces
-- the first). For what touches protected frames (SPEC-01 §9.6).
function Restrictions.OutOfCombat(tag, fn)
	if type(fn) ~= "function" then return false end
	if tag == nil then tag = fn end
	if not state.combat then
		runSafely(tag, fn)
		return true
	end
	if pending[tag] == nil then pendingOrder[#pendingOrder + 1] = tag end
	pending[tag] = fn
	return true
end

local function runPending()
	local order, fns = pendingOrder, pending
	pending, pendingOrder = {}, {}
	for _, tag in ipairs(order) do runSafely(tag, fns[tag]) end
end

---------------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------------

local handlers = {}

-- The flag comes from the event: InCombatLockdown may still answer false while PLAYER_REGEN_DISABLED is delivered.
function handlers.PLAYER_REGEN_DISABLED()
	set("combat", true)
	updatePoll()
end

function handlers.PLAYER_REGEN_ENABLED()
	set("combat", false)
	set("chatLockdown", readLockdown())
	updatePoll()
	runPending()
end

function handlers.ENCOUNTER_START()
	set("encounter", true)
	updatePoll()
end

function handlers.ENCOUNTER_END()
	set("encounter", false)
	set("chatLockdown", readLockdown())
	updatePoll()
end

function handlers.PLAYER_ENTERING_WORLD() Restrictions.Refresh() end
function handlers.ZONE_CHANGED_NEW_AREA() Restrictions.Refresh() end
function handlers.ADDON_RESTRICTION_STATE_CHANGED() Restrictions.Refresh() end   -- 🔍 V5

Restrictions.EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END",
	"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ADDON_RESTRICTION_STATE_CHANGED" }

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
	local waiting = #pendingOrder
	return {
		"State: " .. table.concat(parts, ", ") .. ", instanceType=" .. tostring(state.instanceType),
		("Changes: %d; waiting for the end of combat: %d; lockdown polling: %s"):format(changes, waiting,
			ns.Scheduler.Has(POLL_TAG) and "on" or "off"),
	}
end

ns.OnEnable(function() Restrictions:Start() end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Restrictions", function() return Restrictions:DebugLines() end)
end
