-- The profiles of the others, how one is written: a line of text for each player (SPEC-04 §10.2, M4.4). Lua 5.1. New in Azeroth
-- Prestige. The line has the texts of Domain/Codec.lua:
--   byte 1       "1", the format
--   2-7    N6    seen: when its owner was heard last, 0 for second hand
--   8      N1    src: 1 first hand, 2 second hand from two relays, 3 from one
--   9      N1    chk: the check this version fails, the first one; but one of the sections (C8-C10) goes before; 0 none
--   10     N1    old: the check C4, C5 or C6 that an earlier version failed, 0 none
--   11-16  N6    until: how long `old` counts
--   17-58        the fields of HEL
--   59-60  N2    bytes of the head, 0 without one
--   61-          the head of PRF, then what a later version added, which is kept as it is
-- The player can edit the file by hand: whatever the line is, it is read or it is nil, and nothing raises. Who asks takes a
-- line that cannot be read away; it comes back with the next message of its owner.
--
-- A line that was read is a table, here `r`: { seen, src, chk, old, untilTime, beacon, hel, head (""), prf (nil without a head),
-- tail }. beacon and head are the texts, hel and prf their fields.
--
-- Pure (see Plausibility.lua): the time is an argument.
local _, ns = ...
local Line = {}
ns.ProfileLine, ns.modules = Line, ns.modules or {}
ns.modules.ProfileLine = Line

local type, sub = type, string.sub
local Codec, Plausibility = ns.Codec, ns.Plausibility
local LAST_CHECK, lowest = Plausibility.LAST, Plausibility.Lowest

local FORMAT = "1"
local AT_SEEN, AT_SRC, AT_CHK, AT_OLD, AT_UNTIL, AT_BEACON, AT_LENGTH, AT_HEAD = 2, 8, 9, 10, 11, 17, 59, 61
local KEY_TO_POINTS = 12          -- in the head, between the key and the points: `v`, `rv`, `cr`
Line.LAST_TIME = 64 ^ 6 - 1       -- the latest that fits
-- Where the Global of the beacon is, after `v` and `rv`, and the digits of it and of each of the points of a head, which follow
-- one another in the order of the categories from the place that Glance gives: for who reads thousands of lines.
Line.AT_GP, Line.DIGITS = AT_BEACON + 6, 5

-- A new one; `r` is the one it takes the place of: what a later version wrote at the end of its line stays.
function Line.New(src, r)
	return { seen = 0, src = src, chk = 0, old = 0, untilTime = 0, head = "", tail = r and r.tail or "" }
end

function Line.Read(key, line, now)
	if type(line) ~= "string" or sub(line, 1, 1) ~= FORMAT then return nil end
	local number = Codec.ReadNumber
	local r = { seen = number(line, AT_SEEN, 6), src = number(line, AT_SRC, 1), chk = number(line, AT_CHK, 1),
		old = number(line, AT_OLD, 1), untilTime = number(line, AT_UNTIL, 6) }
	local length = number(line, AT_LENGTH, 2)
	if not (r.seen and r.src and r.chk and r.old and r.untilTime and length) then return nil end
	if r.src < 1 or r.src > 3 or r.chk > LAST_CHECK or r.old > LAST_CHECK or #line < AT_HEAD - 1 + length then return nil end
	local hel, after = Codec.ReadFields("HEL", line, AT_BEACON, AT_LENGTH - 1)
	if not hel or after ~= AT_LENGTH or not Codec.VersionIsPossible(hel.v, now) then return nil end
	if length > 0 then
		local prf, last = Codec.ReadFields("PRF", line, AT_HEAD, AT_HEAD - 1 + length)
		if not prf or last ~= AT_HEAD + length or prf.key ~= key or prf.v > hel.v then return nil end
		r.prf = prf
	end
	r.hel, r.beacon = hel, sub(line, AT_BEACON, AT_LENGTH - 1)
	r.head, r.tail = sub(line, AT_HEAD, AT_HEAD - 1 + length), sub(line, AT_HEAD + length)
	return r
end

function Line.Write(r)
	local write = Codec.WriteNumber
	return FORMAT .. write(r.seen, 6) .. write(r.src, 1) .. write(r.chk, 1) .. write(r.old, 1)
		.. write(r.untilTime, 6) .. r.beacon .. write(#r.head, 2) .. r.head .. r.tail
end

-- What an eviction and the report need of a line, without reading all of it: seen, src, whether it is flagged, and where the
-- points start (nil without a head). nil when the line cannot be read.
function Line.Glance(line, now)
	if type(line) ~= "string" or sub(line, 1, 1) ~= FORMAT then return nil end
	local number = Codec.ReadNumber
	local seen, src, chk = number(line, AT_SEEN, 6), number(line, AT_SRC, 1), number(line, AT_CHK, 1)
	local old, untilTime = number(line, AT_OLD, 1), number(line, AT_UNTIL, 6)
	local length = number(line, AT_LENGTH, 2)
	if not (seen and src and chk and old and untilTime and length) then return nil end
	if src < 1 or src > 3 or chk > LAST_CHECK or old > LAST_CHECK then return nil end
	if seen > now + 86400 then seen = 0 end   -- not true: it would stay for ever
	local points
	if length > 0 then
		local key = number(line, AT_HEAD, 2)
		if not key then return nil end
		points = AT_HEAD + 2 + key + KEY_TO_POINTS
	end
	return seen, src, chk ~= 0 or old ~= 0 and now < untilTime, points
end

-- The check that a line which Glance can read fails now, 0 none.
function Line.Failed(line, now)
	local number = Codec.ReadNumber
	return lowest(number(line, AT_CHK, 1), now < number(line, AT_UNTIL, 6) and number(line, AT_OLD, 1))
end
