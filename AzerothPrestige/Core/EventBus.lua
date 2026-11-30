-- Bus: the internal publish/subscribe (SPEC-01 §9.7.4, events §9.8). No dependency on the client. Lua 5.1.
-- Adapted from Azeroth Accord (Core/Bus.lua), same owner, GPL-3.0 (ADR 0013): On, Off, Emit, ListenerCount and the
-- error record are the same; the events are those of SPEC-01 §9.8, checked against Bus.EVENTS.
--
-- A listener that raises never stops the others: the error is caught with pcall, logged and kept for /azp debug.
-- Game events never pass through here (the adapters get them with AceEvent).
--
-- Events (arguments in order; a step that adds one adds it here, to Bus.EVENTS and to SPEC-01 §9.8):
--   CONFIG_LOADED(readOnly)               Core/Config.lua; the SavedVariables are loaded and migrated.
--   CONFIG_CHANGED(path)                  Core/Config.lua; Config:Set stored a value.
--   CORE_READY()                          Core/Init.lua; after the start functions of PLAYER_LOGIN.
--   RESTRICTIONS_CHANGED(key, value)      Core/Restrictions.lua; key: combat, encounter, chatLockdown, restrictedMap,
--                                         trial.
--   BOOST_CHANGED(boosted, trigger)       Domain/Boost.lua.
--   LEDGER_APPENDED(ev)                   Domain/Ledger.lua; the event table is saved data: never change it.
--   LEDGER_REJECTED(reason, ruleId)       Domain/Ledger.lua.
--   POINTS_CHANGED(cat, old, new)         Domain/Ledger.lua.
--   PROMOTION(cat, fromStep, toStep, t, src)  Domain/Ledger.lua; cat may be "GP"; src = "BF" when an event of the
--                                         backfill made the peak rise, nil otherwise (M2.7).
--   LEDGER_RECOMPUTED(points)             Domain/Ledger.lua.
--   LEDGER_COMPACTED(moved)               Domain/Ledger.lua.
--   SETTINGS_CHANGED(key)                 UI/Settings.lua; the player changed a setting, "cel.duration" (M3.7).
--   THEME_CHANGED(themeId)                UI/Theme.lua; after Theme.Apply has repainted (M3.2).
--   BACKFILL_DONE(n, points)              Trackers/Backfill.lua; the end of the import of the first start: the events
--                                         imported and their points by category (M2.7).
--   CELEBRATION_QUEUED(id, level)         Celebrations/Queue.lua; a celebration waits, or something joined it (M3.8).
--   CELEBRATION_STARTED(id, level)        Celebrations/Queue.lua; the player was told to show it.
--   CELEBRATION_ENDED(id, how)            Celebrations/Queue.lua; how: done, skip, expired (into the summary), error.
local ADDON, ns = ...
local Bus = {}
ns.Bus, ns.modules = Bus, ns.modules or {}
ns.modules.Bus = Bus

local pcall, type, tostring, ipairs, pairs = pcall, type, tostring, ipairs, pairs
local MAX_ERRORS, MAX_UNKNOWN = 10, 10

Bus.EVENTS = {
	CONFIG_LOADED = true, CONFIG_CHANGED = true, CORE_READY = true, RESTRICTIONS_CHANGED = true, BOOST_CHANGED = true,
	LEDGER_APPENDED = true, LEDGER_REJECTED = true, POINTS_CHANGED = true, PROMOTION = true, LEDGER_RECOMPUTED = true,
	LEDGER_COMPACTED = true, BACKFILL_DONE = true, THEME_CHANGED = true,
	SETTINGS_CHANGED = true,
	CELEBRATION_QUEUED = true, CELEBRATION_STARTED = true, CELEBRATION_ENDED = true,
}

local listeners = {}   -- event -> array of functions
Bus.errors = {}        -- the last MAX_ERRORS: { event = , message = }
Bus.errorCount = 0
-- Names used with On or Emit that are not in Bus.EVENTS (the last MAX_UNKNOWN). The test harness fails a test that
-- leaves one here, so a typo in an event name is an error in the tests and a warning in the game.
Bus.unknown = {}

local function checkName(event, where)
	if Bus.EVENTS[event] then return end
	local list = Bus.unknown
	list[#list + 1] = tostring(event)
	if #list > MAX_UNKNOWN then table.remove(list, 1) end
	if ns.Log then ns.Log.Warn("Bus", "%s of an unknown event %s", where, tostring(event)) end
end

-- Subscribes `fn` to `event`. The same function is registered once per event. Returns true when added.
function Bus:On(event, fn)
	if type(event) ~= "string" or type(fn) ~= "function" then return false end
	checkName(event, "On")
	local list = listeners[event]
	if not list then list = {} listeners[event] = list end
	for _, f in ipairs(list) do if f == fn then return false end end
	list[#list + 1] = fn
	return true
end

-- Unsubscribes `fn` (or every listener of `event` when `fn` is nil). Returns true when something was removed.
function Bus:Off(event, fn)
	local list = listeners[event]
	if not list then return false end
	if fn == nil then listeners[event] = nil return true end
	for i, f in ipairs(list) do
		if f == fn then
			table.remove(list, i)
			if #list == 0 then listeners[event] = nil end
			return true
		end
	end
	return false
end

local function record(event, message)
	message = tostring(message):sub(1, 160)
	Bus.errorCount = Bus.errorCount + 1
	Bus.errors[#Bus.errors + 1] = { event = event, message = message }
	if #Bus.errors > MAX_ERRORS then table.remove(Bus.errors, 1) end
	if ns.Log then ns.Log.Error("Bus", "listener of %s failed: %s", event, message) end
end

-- Calls every listener of `event` in subscription order; returns the number of listeners that ran without error.
-- The list is copied first, so a listener may subscribe or unsubscribe while the event is delivered.
function Bus:Emit(event, ...)
	if type(event) ~= "string" then return 0 end
	checkName(event, "Emit")
	local list = listeners[event]
	if not list then return 0 end
	local copy, ok = {}, 0
	for i, f in ipairs(list) do copy[i] = f end
	for _, f in ipairs(copy) do
		local success, err = pcall(f, ...)
		if success then ok = ok + 1 else record(event, err) end
	end
	return ok
end

function Bus:ListenerCount(event)
	local list = listeners[event]
	return list and #list or 0
end

function Bus:DebugLines()
	local lines, events = {}, 0
	for event, list in pairs(listeners) do
		events = events + 1
		lines[#lines + 1] = ("%s: %d listener(s)"):format(event, #list)
	end
	table.sort(lines)
	table.insert(lines, 1, ("Events: %d with listeners, %d listener error(s)"):format(events, Bus.errorCount))
	for _, e in ipairs(Bus.errors) do lines[#lines + 1] = ("  error in %s: %s"):format(e.event, e.message) end
	for _, name in ipairs(Bus.unknown) do lines[#lines + 1] = ("  unknown event: %s"):format(name) end
	return lines
end

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Events", function() return Bus:DebugLines() end)
end
