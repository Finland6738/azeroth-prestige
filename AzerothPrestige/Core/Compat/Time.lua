-- Compat, the time (SPEC-01 §9.7.5): the clocks of the client and the realm's date. A part of the door to the game:
-- see Common.lua.
-- Adapted from Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013).
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, num, int = tools.api, tools.first, tools.field, tools.num, tools.int

api(70, {
	{ id = "Time.Server", path = "GetServerTime" },
	{ id = "Time.Monotonic", path = "GetTime" },
	{ id = "Time.RealmDate", path = "C_DateAndTime.GetCurrentCalendarTime", note = "the realm's calendar and time of day 🔍 Q23" },
})
api(210, {
	{ id = "Time.Precise", path = "debugprofilestop" },
})

---------------------------------------------------------------------------------------------------------------------
-- Time
---------------------------------------------------------------------------------------------------------------------
local Time = {}
Compat.Time = Time

-- Seconds since the epoch, UTC (GetServerTime; the Lua clock when the client does not say).
function Time.Server()
	local v = num(first("GetServerTime"))
	if v then return v end
	return time()
end

-- Monotonic seconds with sub-second precision (GetTime); nil when the client does not say.
function Time.Monotonic()
	return num(first("GetTime"))
end

-- Milliseconds of a precise clock (debugprofilestop), else GetTime x 1000, else 0: the slices of the backfill.
function Time.Precise()
	local ms = num(first("debugprofilestop"))
	if ms then return ms end
	local s = Time.Monotonic()
	return s and s * 1000 or 0
end

-- { year, month, day, hour, minute } of the realm's calendar (C_DateAndTime.GetCurrentCalendarTime 🔍), else the UTC date
-- of Time.Server. hour and minute are both nil when one of them is not readable, and with the UTC date (#101).
function Time.RealmDate()
	local t = first("C_DateAndTime.GetCurrentCalendarTime")
	local year, month, day = num(field(t, "year")), num(field(t, "month")), num(field(t, "monthDay"))
	if year and month and day then
		local hour, minute = int(field(t, "hour")), int(field(t, "minute"))
		if not (hour and minute and hour < 24 and minute < 60) then hour, minute = nil, nil end
		return { year = year, month = month, day = day, hour = hour, minute = minute }
	end
	local d = date("!*t", Time.Server())
	return { year = d.year, month = d.month, day = d.day }
end

-- "2026-11-30": the date of the time t in the computer's time zone, or in UTC when `utc` is true.
function Time.Date(t, utc)
	return date(utc and "!%Y-%m-%d" or "%Y-%m-%d", t)
end

-- "2026-11-30 21:05": date and time of t in the computer's time zone, or in UTC when `utc` is true.
function Time.DateTime(t, utc)
	return date(utc and "!%Y-%m-%d %H:%M" or "%Y-%m-%d %H:%M", t)
end
