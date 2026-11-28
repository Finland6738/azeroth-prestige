-- Scheduler: timers through C_Timer only (SPEC-01 §9.7.6). Lua 5.1. New in Azeroth Prestige (SPEC-01 §9.11), built on
-- the timer wrappers of Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013).
--
-- Never a permanent OnUpdate (SPEC-01 §17): every delay is a C_Timer through Compat.Timer. Each callback runs in pcall;
-- an error goes to Log.Error and the other timers go on. Without timers in the client every function returns nil and
-- the caller does without the feature.
local ADDON, ns = ...
local Scheduler = {}
ns.Scheduler, ns.modules = Scheduler, ns.modules or {}
ns.modules.Scheduler = Scheduler

local type, pcall, pairs, tostring = type, pcall, pairs, tostring

local active, count = {}, 0   -- handle -> true
local fired, failed = 0, 0

local function remove(handle)
	if active[handle] then
		active[handle] = nil
		count = count - 1
	end
end

local function runCallback(handle)
	fired = fired + 1
	local ok, err = pcall(handle.fn)
	if not ok then
		failed = failed + 1
		ns.Log.Error("Scheduler", "timer %s failed: %s", tostring(handle.tag or "-"), tostring(err):sub(1, 160))
	end
end

local function valid(seconds, fn)
	return type(seconds) == "number" and seconds == seconds and seconds >= 0 and seconds < 1e7 and type(fn) == "function"
end

local function start(seconds, fn, tag, repeating)
	if not valid(seconds, fn) then return nil end
	local handle = { fn = fn, tag = tag, every = repeating, seconds = seconds }
	local callback
	if repeating then
		callback = function() if active[handle] then runCallback(handle) end end
		handle.timer = ns.Compat.Timer.NewTicker(seconds, callback)
	else
		callback = function()
			if not active[handle] then return end
			remove(handle)
			runCallback(handle)
		end
		handle.timer = ns.Compat.Timer.After(seconds, callback)
	end
	if not handle.timer then return nil end
	active[handle] = true
	count = count + 1
	return handle
end

-- Runs fn once after `seconds`. `tag` (optional) names it for CancelTag and /azp debug. Returns the handle or nil.
function Scheduler.After(seconds, fn, tag)
	return start(seconds, fn, tag, false)
end

-- Runs fn every `seconds` until Cancel. Returns the handle or nil.
function Scheduler.Every(seconds, fn, tag)
	if type(seconds) == "number" and seconds <= 0 then return nil end
	return start(seconds, fn, tag, true)
end

-- Stops a timer of this module; false when it was not running.
function Scheduler.Cancel(handle)
	if type(handle) ~= "table" or not active[handle] then return false end
	remove(handle)
	if handle.timer then pcall(handle.timer.Cancel, handle.timer) end
	return true
end

-- Stops every timer with this tag; returns how many.
function Scheduler.CancelTag(tag)
	if tag == nil then return 0 end
	local n = 0
	for handle in pairs(active) do
		if handle.tag == tag and Scheduler.Cancel(handle) then n = n + 1 end
	end
	return n
end

-- One timer per tag: a new call cancels the waiting one, so fn runs once, `seconds` after the last call.
function Scheduler.Debounce(tag, seconds, fn)
	if tag == nil or not valid(seconds, fn) then return nil end
	Scheduler.CancelTag(tag)
	return Scheduler.After(seconds, fn, tag)
end

-- The running timers.
function Scheduler.Count()
	return count
end

-- true while a timer with this tag runs.
function Scheduler.Has(tag)
	for handle in pairs(active) do
		if handle.tag == tag then return true end
	end
	return false
end

function Scheduler:DebugLines()
	local tags = {}
	for handle in pairs(active) do
		local name = tostring(handle.tag or "-") .. (handle.every and " (every " .. handle.seconds .. " s)" or "")
		tags[#tags + 1] = name
	end
	table.sort(tags)
	local lines = { ("Timers: %d running, %d fired, %d failed"):format(count, fired, failed) }
	for _, name in ipairs(tags) do lines[#lines + 1] = "  " .. name end
	return lines
end

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Timers", function() return Scheduler:DebugLines() end)
end
