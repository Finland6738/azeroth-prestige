-- Bus: the internal publish/subscribe (SPEC-01 §9.7.4, events §9.8). No dependency on the client. Lua 5.1.
-- The delivery is azeroth-lib's AzerothLib-Bus-1.0 (embeds.xml, ADR 0020); here are our events and the wiring to the log.
--
-- ns.Bus is the library's bus, called directly: On, Off(event, fn), Emit, Count, DebugLines, errors, errorCount.
-- A listener that raises never stops the others: the error is logged and kept for /azp debug.
-- Game events never pass through here (the adapters get them with AceEvent).
--
-- Events (arguments in order; a step that adds one adds it here, to Bus.EVENTS and to SPEC-01 §9.8):
--   CONFIG_LOADED(readOnly)               Core/Config/Load.lua; the SavedVariables are loaded and migrated.
--   CONFIG_CHANGED(path)                  Core/Config/Access.lua, Character.lua; Config:Set stored a value.
--   CHARACTER_REGISTERED(charKey, late)   Core/Config/Character.lua; the character has its key: at the login or when the
--                                         client says it, and again when a late answer changes it (ADR 0021). late = true:
--                                         the character's data is another one and the modules were running: that of a
--                                         deleted character was put aside (D-66), or an import put another history in its
--                                         place or took it back (Domain/Backup/Backup.lua, D-67). Else nil.
--   CORE_READY()                          Core/Init.lua; after the start functions of PLAYER_LOGIN.
--   RESTRICTIONS_CHANGED(key, value)      Core/Restrictions.lua; key: combat, encounter, chatLockdown, restrictedMap,
--                                         trial.
--   BOOST_CHANGED(boosted, trigger)       Domain/Boost/Boost.lua.
--   LEDGER_APPENDED(ev)                   Domain/Ledger/Ledger.lua; the event table is saved data: never change it.
--   LEDGER_REJECTED(reason, ruleId)       Domain/Ledger/Ledger.lua.
--   POINTS_CHANGED(cat, old, new)         Domain/Ledger/Ledger.lua.
--   PROMOTION(cat, fromStep, toStep, t, src)  Domain/Ledger/Ledger.lua; cat may be "GP"; src = "BF" when an event of
--                                         the backfill made the peak rise, nil otherwise (M2.7).
--   LEDGER_RECOMPUTED(points)             Domain/Ledger/Ledger.lua.
--   LEDGER_COMPACTED(moved)               Domain/Ledger/Ledger.lua.
--   LEDGER_WITNESSED(id, tl)              Domain/Attestation.lua; somebody who was there confirmed an event of ours, which
--                                         rose to this trust level (M4.6). Its points are the same.
--   PROFILE_CHANGED(charKey)              Domain/Profiles/ProfileStore.lua; the profile of another player is new or changed,
--                                         or its flag; at most once a second for each (M4.4). And Domain/Attestation.lua, when
--                                         a witness says yes (M4.6).
--   PROFILE_QUESTION_ENDED(charKey, why)  Network/Sync/Questions.lua; a question about another player's profile ended: no why
--                                         when the answer came, else why there is none ("TIMEOUT", "UNSENT", ...) (M4.11).
--   SETTINGS_CHANGED(key)                 UI/Settings.lua; the player changed a setting, "cel.duration" (M3.7).
--   THEME_CHANGED(themeId)                UI/Theme.lua; after Theme.Apply has repainted (M3.2).
--   BACKFILL_DONE(n, points)              Trackers/Backfill.lua; the end of the import of the first start: the events
--                                         imported and their points by category (M2.7), of the whole import, also when
--                                         a /reload split it.
--   CELEBRATION_QUEUED(id, level)         Celebrations/Queue.lua; a celebration waits, or something joined it (M3.8).
--   CELEBRATION_STARTED(id, level)        Celebrations/Queue.lua; the player was told to show it.
--   CELEBRATION_ENDED(id, how)            Celebrations/Queue.lua; how: done, skip, expired (into the summary), error.
local ADDON, ns = ...

local EVENTS = {
	CONFIG_LOADED = true, CONFIG_CHANGED = true, CHARACTER_REGISTERED = true, CORE_READY = true,
	RESTRICTIONS_CHANGED = true, BOOST_CHANGED = true,
	LEDGER_APPENDED = true, LEDGER_REJECTED = true, POINTS_CHANGED = true, PROMOTION = true, LEDGER_RECOMPUTED = true,
	LEDGER_COMPACTED = true, LEDGER_WITNESSED = true, BACKFILL_DONE = true, THEME_CHANGED = true,
	SETTINGS_CHANGED = true, PROFILE_CHANGED = true, PROFILE_QUESTION_ENDED = true,
	CELEBRATION_QUEUED = true, CELEBRATION_STARTED = true, CELEBRATION_ENDED = true,
}

local bus

-- Runs for a listener that raised and for a name that is not in EVENTS, just after the library kept it: the last
-- entry of bus.errors is that one, with its message already cut. An unknown name is a typo of ours: a warning in the
-- game, an error in the tests (the harness reads bus.errors and, after ten later errors pushed it out, the count).
local function onError(_, event)
	local entry = bus.errors[#bus.errors]
	local message = entry.message
	if entry.kind == "unknown" then
		bus.unknownCount, bus.lastUnknown = bus.unknownCount + 1, message
		if ns.Log then ns.Log.Warn("Bus", "%s", message) end
	elseif ns.Log then
		ns.Log.Error("Bus", "listener of %s failed: %s", event, message)
	end
end

bus = LibStub("AzerothLib-Bus-1.0"):New("AzerothPrestige", { events = EVENTS, quietErrors = true, onError = onError })
bus.EVENTS = EVENTS
bus.unknownCount = 0
ns.Bus, ns.modules = bus, ns.modules or {}
ns.modules.Bus = bus

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Events", function() return bus:DebugLines() end)
end
