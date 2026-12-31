-- Timers: delayed and repeated calls, and work kept for the end of combat (SPEC-01 §9.7.6). Lua 5.1.
-- The timers are azeroth-lib's AzerothLib-Timers-1.0 (embeds.xml, ADR 0020); here is only the wiring to the log.
--
-- ns.Timers is the library's object, called directly with a colon: After(seconds, fn, key), Every, AfterCombat(fn, key),
-- Cancel(key), Waiting(key), DebugLines, errors, errorCount.
--   One key holds one waiting call, for all of them (AfterCombat too): a call that may wait beside another one of the
--   same kind takes no key, or its own.
--   Never a permanent OnUpdate (SPEC-01 §17).
--   nil when the client has no timers: the caller does without the feature. Wrong arguments raise.
--   A callback that raises never stops the others, nor its own repetition: the error goes to the log.
local _, ns = ...

local function onError(err, key)
	ns.Log.Error("Timers", "timer %s failed: %s", tostring(key or "-"), tostring(err):sub(1, 160))
end

local timers = LibStub("AzerothLib-Timers-1.0"):New("AzerothPrestige", { quietErrors = true, onError = onError })
ns.Timers, ns.modules = timers, ns.modules or {}
ns.modules.Timers = timers

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Timers", function() return timers:DebugLines() end)
end
