-- The ledger, its events: what an event is called and where it stands. Its id, its keys, its day, its week and its category,
-- and the order (t, id) in which everybody counts (SPEC-02 §8.4, SPEC-04 §10.5, SPEC-01 §9.7.13). Lua 5.1.
--
-- Pure: it knows only what it is given, here and in the other parts but Ledger.lua: no game, no clock, no settings, no
-- saved data that it looks for by itself (tools/check_layers.py, Tests/test_ledger_parts.lua). `ns.Ledger` is the door.
local _, ns = ...
local Events = {}
ns.LedgerEvents, ns.modules = Events, ns.modules or {}
ns.modules.LedgerEvents = Events

local type, tonumber, tostring, ipairs = type, tonumber, tostring, ipairs
local mathFloor, concat, tsort = math.floor, table.concat, table.sort
local finite, epoch = ns.Values.Finite, ns.Values.IsEpoch

local DAY = 86400
Events.DAY = DAY
Events.BUCKET = 60                 -- §8.4: the time bucket of the eventId, in seconds

local CATEGORY = {}
for _, cat in ipairs(ns.Ladder.CATEGORIES) do CATEGORY[cat] = true end

---------------------------------------------------------------------------------------------------------------------
-- The id and the keys (SPEC-04 §10.5)
---------------------------------------------------------------------------------------------------------------------
-- The eventId: the first 16 hex characters of SHA-256(charKey \31 ruleId \31 k \31 bucket), bucket = floor(t / 60),
-- or "*" for a one-time rule. nil when a part is missing or the client cannot hash.
function Events.EventId(charKey, ruleId, k, t, once)
	if type(charKey) ~= "string" or charKey == "" or type(ruleId) ~= "string" or ruleId == "" then return nil end
	if k ~= nil and type(k) ~= "string" then return nil end
	local bucket = "*"
	if not once then
		if not finite(t) then return nil end
		bucket = tostring(mathFloor(t / Events.BUCKET))
	end
	return ns.Hash.Short(concat({ charKey, ruleId, k or "", bucket }, "\31"), 16)
end

-- The subject of a contextKey: the part before "#" (the occurrence). "" for nil.
local function subjectOf(k)
	if type(k) ~= "string" then return "" end
	return (k:match("^([^#]*)"))
end
Events.Subject = subjectOf

-- The key of the oneTime set and of the DR, and of compact but for a repeat: "ruleId:subject".
function Events.Key(ruleId, k)
	return tostring(ruleId) .. ":" .. subjectOf(k)
end

-- A one-time subject that ends with "@<time>" can come again at another time: a turn-in of a repeatable quest
-- ("qr:812@1764200000", SPEC-03 §7.4). Returns the time and the subject without it, or nil.
function Events.RepeatOf(k)
	local what, t = subjectOf(k):match("^(.+)@(%d+)$")
	if t then return tonumber(t), what end
end

-- The category of a ruleId: its prefix (Ruleset.Validate makes every id start with its category).
function Events.CategoryOf(ruleId)
	local cat = type(ruleId) == "string" and ruleId:match("^(%u+)_") or nil
	return CATEGORY[cat] and cat or nil
end

---------------------------------------------------------------------------------------------------------------------
-- Days and weeks
---------------------------------------------------------------------------------------------------------------------
-- Days since 1970-01-01 of a date { year, month, day } (days from civil, proleptic Gregorian). nil for a bad date.
function Events.DayIndex(date)
	if type(date) ~= "table" then return nil end
	local y, m, d = date.year, date.month, date.day
	if not (epoch(y) and epoch(m) and epoch(d)) or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
	if m <= 2 then y = y - 1 end
	local era = mathFloor(y / 400)
	local yoe = y - era * 400
	local mp = (m + 9) % 12
	local doy = mathFloor((153 * mp + 2) / 5) + d - 1
	local doe = yoe * 365 + mathFloor(yoe / 4) - mathFloor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

-- The week of a day index, weeks starting on Monday (SPEC-11 Q23). Day 0 (1970-01-01) was a Thursday, so the week
-- of day 4 (Monday 1970-01-05) is 1.
function Events.WeekIndex(dy)
	if not finite(dy) then return nil end
	return mathFloor((mathFloor(dy) + 3) / 7)
end

-- The UTC day of an event.
function Events.DayOf(ev) return mathFloor(ev.t / DAY) end

-- The realm's day index of the time t: today's index from the realm's calendar (`date`, read at `now`), and the whole days
-- from the realm's last midnight to t (#101). That midnight is now less the realm's time of day; the seconds are those of
-- now, because a realm is whole minutes away from UTC. Without a readable hour the days between now and t are those of UTC.
function Events.RealmDay(t, now, date)
	local today = Events.DayIndex(date)
	if not today then return mathFloor(t / DAY) end
	local midnight = mathFloor(now / DAY) * DAY
	if date.hour then midnight = now - (date.hour * 3600 + date.minute * 60 + now % 60) end
	return today + mathFloor((t - midnight) / DAY)
end

---------------------------------------------------------------------------------------------------------------------
-- The order of the ledger: (t, id)
---------------------------------------------------------------------------------------------------------------------
local function before(a, b)
	if a.t ~= b.t then return a.t < b.t end
	return a.id < b.id
end
Events.Before = before

-- Sorts the ledger by (t, id) when it is not sorted (data edited by hand, an old file). Returns true when sorted now.
function Events.Sort(ledger)
	for i = 2, #ledger do
		if before(ledger[i], ledger[i - 1]) then
			tsort(ledger, before)
			return true
		end
	end
	return false
end

-- The position of `ev` in the sorted ledger, or in the events of a window (binary search on (t, id)).
function Events.Position(ledger, ev)
	local lo, hi = 1, #ledger + 1
	while lo < hi do
		local mid = mathFloor((lo + hi) / 2)
		if before(ledger[mid], ev) then lo = mid + 1 else hi = mid end
	end
	return lo
end

-- The first event at or after the time t.
function Events.FirstFrom(ledger, t)
	local lo, hi = 1, #ledger + 1
	while lo < hi do
		local mid = mathFloor((lo + hi) / 2)
		if ledger[mid].t < t then lo = mid + 1 else hi = mid end
	end
	return lo
end
