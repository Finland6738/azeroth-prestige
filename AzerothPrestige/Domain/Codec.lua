-- Codec: writes and reads the messages between players (SPEC-06 §12.1.1, §12.1.2, §12.2; SPEC-01 §9.19, M4.2).
-- Lua 5.1. New in Azeroth Prestige.
--
-- A message is one line of text with fixed fields: "<ver:1><type:3><seq:2>", then the fields of its type in the order
-- of the tables below. Numbers are base 64 digits, texts have their length in front. No serializer, no compression: a
-- text that arrives can never grow when it is read.
--
-- A pure module: no game API, no state, no event, no timer. It sends nothing (Network/Comm.lua does, M4.3) and the
-- time is an argument. It is in Domain/ because the saved lines of Domain/Profiles/Line.lua have its fields too (SPEC-01
-- §9.19). Loaded whatever the switch "network" says; with the switch off nobody calls it.
--
-- Everything that arrives is hostile. Decode never raises an error, whatever the text: every read is inside the text,
-- every loop ends with the text or with a fixed number of rows. A secret value never gets here: the caller asks
-- Safe.IsSecret first (§12.6). Encode makes the same checks on what we write and refuses a value that does not fit:
-- it never cuts one.
--
-- How the format grows: new fields go at the end of a message, or in a new section of PRF, and this version skips what
-- it does not know. PROTOCOL rises only when a field that exists already changes.
--
-- Both return nil, a reason and the name of the field (nil for the whole message):
--   "RANGE"    a number that is missing, not whole, outside its limits, or with a digit outside the alphabet
--   "TEXT"     not a text, an empty one, or one with "|", a control character, invalid UTF-8 or the wrong form
--   "SIZE"     a text, a list or a message that is too long
--   "TYPE"     a type of message or a section we do not write, or a section that comes twice
-- and Decode also:
--   "VERSION"  another version of the protocol
--   "SHORT"    the text ends before its fields do
--   "SUM"      the checksum of PRF is wrong
--   "TIME"     a time or a profile version that cannot be true at the time `now`
local _, ns = ...
local Codec = {}
ns.Codec, ns.modules = Codec, ns.modules or {}
ns.modules.Codec = Codec

local type, ipairs, pairs = type, ipairs, pairs
local mathFloor, mathMin = math.floor, math.min
local byte, sub, find = string.byte, string.sub, string.find
local concat = table.concat

local Ladder, Hash = ns.Ladder, ns.Hash
-- The two forms of a character key, from their one place (ADR 0021).
local KEY_FORMS = ns.Config.rules["char.charKey"].patterns

Codec.PROTOCOL = 1

-- The longest message of each type that is read, with room for the fields of later versions (§12.2).
Codec.LIMITS = { HEL = 120, PRQ = 249, PRF = 6144, ATT = 249, ATQ = 249, ATA = 249 }
Codec.MAX_BYTES = 6144

-- The bits of `fl` in use; the others, 1 included, are reserved and who builds the data leaves them off. Decode keeps
-- them in the number, because HeadHash covers them.
Codec.FLAG_DETAIL, Codec.FLAG_UNCOVERED, Codec.FLAG_IMPORTED = 2, 4, 8
function Codec.HasFlag(fl, flag) return mathFloor(fl / flag) % 2 == 1 end

-- In a row of the section E: the highest level of the group was not read, or is "??".
Codec.LEVEL_UNREAD, Codec.LEVEL_SKULL = 0, 4095

Codec.VERSION_EPOCH = 1767225600    -- 2026-01-01 00:00 UTC: a profile version counts the minutes from here (§12.2.7)
Codec.VERSION_AHEAD = 1440          -- minutes a version may be ahead of now
Codec.FIRST_START = 1793491200      -- 2026-11-01 00:00 UTC: no character started before
Codec.START_AHEAD = 3600            -- seconds a start may be ahead of now
Codec.ATT_BEHIND, Codec.ATT_AHEAD = 32 * 60, 2 * 60

local ENVELOPE, SUM = 6, 6

---------------------------------------------------------------------------------------------------------------------
-- Numbers: N<k>, k digits in base 64, the highest first. Plain arithmetic, exact in Lua's doubles up to 64^6.
---------------------------------------------------------------------------------------------------------------------
local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local DIGIT, VALUE = {}, {}
for i = 1, 64 do
	local c = sub(ALPHABET, i, i)
	DIGIT[i - 1], VALUE[byte(c)] = c, i - 1
end

local function writeN(n, k)
	local digits = {}
	for i = k, 1, -1 do
		local d = n % 64
		digits[i], n = DIGIT[d], (n - d) / 64
	end
	return concat(digits)
end

-- The number of the k digits from `at`, all inside `s`; nil when one is not in the alphabet.
local function readN(s, at, k)
	local n = 0
	for i = at, at + k - 1 do
		local d = VALUE[byte(s, i)]
		if not d then return nil end
		n = n * 64 + d
	end
	return n
end

---------------------------------------------------------------------------------------------------------------------
-- Texts
---------------------------------------------------------------------------------------------------------------------
-- Whether `s` is well-formed UTF-8 (RFC 3629: no overlong form, no surrogate, nothing above U+10FFFF).
local function isUtf8(s)
	local i, n = 1, #s
	while i <= n do
		local a = byte(s, i)
		local more, low, high = 0, 128, 191   -- continuation bytes, and the limits of the first of them
		if a >= 128 then
			if a >= 194 and a <= 223 then more = 1
			elseif a >= 224 and a <= 239 then
				more = 2
				if a == 224 then low = 160 elseif a == 237 then high = 159 end
			elseif a >= 240 and a <= 244 then
				more = 3
				if a == 240 then low = 144 elseif a == 244 then high = 143 end
			else
				return false
			end
			for j = 1, more do
				local b = byte(s, i + j)
				if not b or b < low or b > high then return false end
				low, high = 128, 191
			end
		end
		i = i + 1 + more
	end
	return true
end

-- No "|" (it starts a colour, a picture or a link), no control character, valid UTF-8.
local function isClean(s)
	if find(s, "[%z\1-\31\127|]") then return false end
	return not find(s, "[\128-\255]") or isUtf8(s)
end

local function isCharKey(s)
	for _, form in ipairs(KEY_FORMS) do
		if find(s, form) then return true end
	end
	return false
end

-- A contextKey travels without its occurrence, the part from "#" on (SPEC-04 §10.5).
local function isContext(s) return not find(s, "#", 1, true) end
local function isAsciiContext(s) return isContext(s) and not find(s, "[\128-\255]") end

---------------------------------------------------------------------------------------------------------------------
-- The kinds of field. Each has
--   write(value) -> text | nil, reason
--   read(s, at, last) -> value, the position after it | nil, reason      (`last`: the last byte that may be read)
---------------------------------------------------------------------------------------------------------------------
local function number(k, low, high)
	low, high = low or 0, high or 64 ^ k - 1
	return {
		write = function(v)
			if type(v) ~= "number" or not (v >= low and v <= high) or v ~= mathFloor(v) then return nil, "RANGE" end
			return writeN(v, k)
		end,
		read = function(s, at, last)
			if at + k - 1 > last then return nil, "SHORT" end
			local v = readN(s, at, k)
			if not v or v < low or v > high then return nil, "RANGE" end
			return v, at + k
		end,
	}
end

-- S(m): the length in N2, then up to `max` bytes; empty only with `empty`. `form` is one more check of the text.
local function text(max, form, empty)
	local function check(v)
		if v == "" then return empty and true or nil, "TEXT" end
		if not isClean(v) or (form and not form(v)) then return nil, "TEXT" end
		return true
	end
	return {
		write = function(v)
			if type(v) ~= "string" then return nil, "TEXT" end
			if #v > max then return nil, "SIZE" end
			local ok, why = check(v)
			if not ok then return nil, why end
			return writeN(#v, 2) .. v
		end,
		read = function(s, at, last)
			if at + 1 > last then return nil, "SHORT" end
			local n = readN(s, at, 2)
			if not n then return nil, "RANGE" end
			if n > max then return nil, "SIZE" end
			if at + 1 + n > last then return nil, "SHORT" end
			local v = sub(s, at + 2, at + 1 + n)
			local ok, why = check(v)
			if not ok then return nil, why end
			return v, at + 2 + n
		end,
	}
end

-- A text of exactly `k` bytes that matches `pattern`.
local function fixed(k, pattern)
	return {
		write = function(v)
			if type(v) ~= "string" or #v ~= k or not find(v, pattern) then return nil, "RANGE" end
			return v
		end,
		read = function(s, at, last)
			if at + k - 1 > last then return nil, "SHORT" end
			local v = sub(s, at, at + k - 1)
			if not find(v, pattern) then return nil, "RANGE" end
			return v, at + k
		end,
	}
end

-- The same kind once for each of `keys`, as a table { [key] = value }.
local function each(keys, kind)
	return {
		write = function(v)
			if type(v) ~= "table" then return nil, "RANGE" end
			local out = {}
			for i, key in ipairs(keys) do
				local part, why = kind.write(v[key])
				if not part then return nil, why end
				out[i] = part
			end
			return concat(out)
		end,
		read = function(s, at, last)
			local v = {}
			for _, key in ipairs(keys) do
				local value, after = kind.read(s, at, last)
				if value == nil then return nil, after end
				v[key], at = value, after
			end
			return v, at
		end,
	}
end

-- A list with its count in front (N1), from 1 to `max` values.
local function counted(max, kind)
	local count = number(1, 1, max)
	return {
		write = function(v)
			if type(v) ~= "table" then return nil, "RANGE" end
			local head, why = count.write(#v)
			if not head then return nil, why end
			local out = { head }
			for i = 1, #v do
				local part, reason = kind.write(v[i])
				if not part then return nil, reason end
				out[i + 1] = part
			end
			return concat(out)
		end,
		read = function(s, at, last)
			local n, after = count.read(s, at, last)
			if not n then return nil, after end
			local v = {}
			for i = 1, n do
				local value, nextAt = kind.read(s, after, last)
				if value == nil then return nil, nextAt end
				v[i], after = value, nextAt
			end
			return v, after
		end,
	}
end

---------------------------------------------------------------------------------------------------------------------
-- The messages, field by field: { name in `data`, kind }, in the order of the tables of SPEC-06 §12.2
---------------------------------------------------------------------------------------------------------------------
local CATEGORIES = Ladder.CATEGORIES
local PEAKS = {}
for i, cat in ipairs(CATEGORIES) do PEAKS[i] = cat end
PEAKS[#PEAKS + 1] = "GP"

local PP, PERCENT, TIME = number(5), number(2, 0, 100), number(6)
local CHAR_KEY, CONTEXT = text(64, isCharKey), text(64, isContext)
local VERSION, RULESET, PEAK = number(4, 1), number(2, 1), each(PEAKS, number(2, 1, Ladder.STEPS))
local FEATURED, FLAGS, ADDON = number(1, 0, #CATEGORIES), number(1), each({ 1, 2, 3 }, number(1))

local HEAD = {
	{ "key", CHAR_KEY },
	{ "v", VERSION },
	{ "rv", RULESET },   -- HeadHash starts here
	{ "cr", number(6, Codec.FIRST_START) },
	{ "pts", each(CATEGORIES, PP) },
	{ "peak", PEAK },
	{ "gp", PP },
	{ "fc", FEATURED },
	{ "vr", PERCENT },
	{ "vrc", each(CATEGORIES, PERCENT) },
	{ "cls", number(1, 1) },
	{ "race", number(2, 1) },
	{ "lvl", number(2, 1) },
	{ "fac", fixed(1, "^[AHN]$") },
	{ "gld", text(96, nil, true) },
	{ "fl", FLAGS },
	{ "av", ADDON },
	{ "dn", number(4) },
	{ "dh", fixed(16, "^[0-9a-f]+$") },
}
local HASHED_FROM = 3

local FIELDS = {
	HEL = {
		{ "v", VERSION }, { "rv", RULESET }, { "gp", PP }, { "peak", PEAK }, { "fc", FEATURED }, { "vr", PERCENT },
		{ "h", number(6, 0, 4294967295) }, { "fl", FLAGS }, { "av", ADDON },
	},
	PRQ = { { "want", number(1, 1, 2) } },
	PRF = HEAD,
	ATT = { { "t", TIME }, { "k", counted(3, text(64, isAsciiContext)) } },
	ATQ = { { "who", CHAR_KEY }, { "t", TIME }, { "k", CONTEXT } },
	ATA = { { "a", number(1, 0, 1) } },
}

-- The types whose `seq` joins a question to its answer. In the others it is written 0 and not read.
local HAS_SEQ = { PRQ = true, PRF = true, ATQ = true, ATA = true }
local SEQ = number(2)

-- The sections of PRF, in the order they are written. A row is a table of fields; the section A is a list of texts.
local SECTIONS = {
	{ id = "S", max = 64, row = { { "r", text(24) }, { "n", number(4) }, { "pp", PP }, { "pv", PP } } },
	{ id = "E", max = 40, row = { { "s", number(2, 1) }, { "dy", number(3) }, { "pp", number(4) }, { "pl", number(2) },
		{ "gmx", number(2) }, { "tl", number(1, 0, 3) } } },
	{ id = "K", max = 5, row = { { "wk", number(3) }, { "pp", PP } } },
	{ id = "A", max = 10, value = CHAR_KEY },
	{ id = "W", max = 10, row = { { "k", CONTEXT }, { "t", TIME }, { "w", CHAR_KEY } } },
}
local SECTION = {}
for _, section in ipairs(SECTIONS) do SECTION[section.id] = section end

---------------------------------------------------------------------------------------------------------------------
-- Lists of fields and sections
---------------------------------------------------------------------------------------------------------------------
-- The fields of `list` from the one number `first`, as text; nil, the reason and the field that does not fit.
local function writeFields(list, data, first)
	local out = {}
	for i = first or 1, #list do
		local name = list[i][1]
		local part, why = list[i][2].write(data[name])
		if not part then return nil, why, name end
		out[#out + 1] = part
	end
	return concat(out)
end

-- The fields of `list` as a table, and the position after the last one; nil, the reason and the field.
local function readFields(list, s, at, last)
	local data = {}
	for _, field in ipairs(list) do
		local value, after = field[2].read(s, at, last)
		if value == nil then return nil, after, field[1] end
		data[field[1]], at = value, after
	end
	return data, at
end

-- A row of E names its rule by the number of a row of S of the same message.
local function rowsExist(sections)
	local rules = sections.S and #sections.S or 0
	for _, event in ipairs(sections.E or {}) do
		if event.s > rules then return false end
	end
	return true
end

local function writeSections(sections)
	if sections == nil then return "" end
	if type(sections) ~= "table" then return nil, "RANGE", "sections" end
	for id in pairs(sections) do
		if not SECTION[id] then return nil, "TYPE", id end
	end
	local out = {}
	for _, section in ipairs(SECTIONS) do
		local rows = sections[section.id]
		if rows ~= nil then
			if type(rows) ~= "table" then return nil, "RANGE", section.id end
			if #rows > section.max then return nil, "SIZE", section.id end
			local body = {}
			for i = 1, #rows do
				local part, why
				if section.value then
					part, why = section.value.write(rows[i])
				elseif type(rows[i]) == "table" then
					part, why = writeFields(section.row, rows[i])
				else
					why = "RANGE"
				end
				if not part then return nil, why, section.id end
				body[i] = part
			end
			body = concat(body)
			out[#out + 1] = section.id .. writeN(#body, 3) .. body
		end
	end
	if not rowsExist(sections) then return nil, "RANGE", "E" end
	return concat(out)
end

-- The sections between `at` and `last`, a table { [id] = rows } (empty without any). An unknown one is skipped.
local function readSections(s, at, last)
	local sections = {}
	while at <= last do
		if at + 3 > last then return nil, "SHORT", "sections" end
		local id, length = sub(s, at, at), readN(s, at + 1, 3)
		if not length then return nil, "RANGE", "sections" end
		local bodyLast = at + 3 + length
		if bodyLast > last then return nil, "SHORT", "sections" end
		local section = SECTION[id]
		if section then
			if sections[id] then return nil, "TYPE", id end
			local rows, n = {}, 0
			at = at + 4
			while at <= bodyLast do
				if n == section.max then return nil, "SIZE", id end
				local row, after
				if section.value then
					row, after = section.value.read(s, at, bodyLast)
				else
					row, after = readFields(section.row, s, at, bodyLast)
				end
				if row == nil then return nil, after, id end
				n = n + 1
				rows[n], at = row, after
			end
			sections[id] = rows
		end
		at = bodyLast + 1
	end
	if not rowsExist(sections) then return nil, "RANGE", "E" end
	return sections
end

---------------------------------------------------------------------------------------------------------------------
-- The checks that need the time
---------------------------------------------------------------------------------------------------------------------
-- Whether a profile may have this version now: one from the future would close the door to the true ones. The store asks it too,
-- for what is saved. Written so that a comparison with NaN refuses.
local function versionIsPossible(v, now)
	return v <= (now - Codec.VERSION_EPOCH) / 60 + Codec.VERSION_AHEAD
end
Codec.VersionIsPossible = versionIsPossible

local TIMED = {
	HEL = function(data, now)
		if not versionIsPossible(data.v, now) then return "v" end
	end,
	PRF = function(data, now)
		if not versionIsPossible(data.v, now) then return "v" end
		if not (data.cr <= now + Codec.START_AHEAD) then return "cr" end
	end,
	ATT = function(data, now)
		if not (data.t >= now - Codec.ATT_BEHIND and data.t <= now + Codec.ATT_AHEAD) then return "t" end
	end,
}

---------------------------------------------------------------------------------------------------------------------
-- The module
---------------------------------------------------------------------------------------------------------------------
-- The text of a message. `seq` is the number of the question in PRQ, PRF, ATQ and ATA; nil or 0 in the others. The
-- checks that need the time are left to who receives.
function Codec.Encode(kind, seq, data)
	local list = FIELDS[kind or ""]
	if not list then return nil, "TYPE" end
	if type(data) ~= "table" then return nil, "RANGE" end
	if not HAS_SEQ[kind] then
		if seq ~= nil and seq ~= 0 then return nil, "RANGE", "seq" end
		seq = 0
	end
	local seqText, why = SEQ.write(seq)
	if not seqText then return nil, why, "seq" end
	local fields, reason, name = writeFields(list, data)
	if not fields then return nil, reason, name end
	local message = writeN(Codec.PROTOCOL, 1) .. kind .. seqText .. fields
	if kind ~= "PRF" then return message end
	local sections, sectionReason, id = writeSections(data.sections)
	if not sections then return nil, sectionReason, id end
	message = message .. sections
	return message .. writeN(Hash.Fast(message), SUM)
end

-- The message in `s`, as { ver, type, seq, data }. `now` is the server's time in seconds: without it HEL, PRF and ATT
-- are refused, because their checks need it. The `data` of PRF has the fields of the head and `sections`, a table
-- { S, E, K, A, W } with the sections that came.
function Codec.Decode(s, now)
	if type(s) ~= "string" then return nil, "TEXT" end
	local size = #s
	if size > Codec.MAX_BYTES then return nil, "SIZE" end
	if size < ENVELOPE then return nil, "SHORT" end
	if readN(s, 1, 1) ~= Codec.PROTOCOL then return nil, "VERSION" end
	local kind = sub(s, 2, 4)
	local list = FIELDS[kind]
	if not list then return nil, "TYPE" end
	if size > Codec.LIMITS[kind] then return nil, "SIZE" end
	local seq = 0
	if HAS_SEQ[kind] then
		seq = readN(s, 5, 2)
		if not seq then return nil, "RANGE", "seq" end
	end

	local last = size
	if kind == "PRF" then
		last = size - SUM
		if last < ENVELOPE then return nil, "SHORT" end
		if readN(s, last + 1, SUM) ~= Hash.Fast(sub(s, 1, last)) then return nil, "SUM" end
	end
	local data, after, name = readFields(list, s, ENVELOPE + 1, last)
	if not data then return nil, after, name end
	if kind == "PRF" then
		local sections, why, id = readSections(s, after, last)
		if not sections then return nil, why, id end
		data.sections = sections
	end
	local timed = TIMED[kind]
	if timed then
		if type(now) ~= "number" then return nil, "TIME" end
		local wrong = timed(data, now)
		if wrong then return nil, "TIME", wrong end
	end
	return { ver = Codec.PROTOCOL, type = kind, seq = seq, data = data }
end

-- The fields of a type of message without the envelope, the sections and the checksum: what Domain/Profiles/ keeps
-- of a beacon ("HEL", 42 bytes) and of the head of a profile ("PRF", 288 at most) in its saved lines (SPEC-04 §10.2).
-- WriteFields refuses what Encode refuses. ReadFields reads from the byte `at` to `last` and gives the data and the byte
-- after them; it makes the checks of each field, not those that need the time.
function Codec.WriteFields(kind, data)
	local list = FIELDS[kind or ""]
	if not list then return nil, "TYPE" end
	if type(data) ~= "table" then return nil, "RANGE" end
	return writeFields(list, data)
end

function Codec.ReadFields(kind, s, at, last)
	local list = FIELDS[kind or ""]
	if not list then return nil, "TYPE" end
	if type(s) ~= "string" then return nil, "TEXT" end
	return readFields(list, s, at or 1, mathMin(last or #s, #s))
end

-- One number N<k>: as text, nil when it does not fit; and the number in the `k` digits from the byte `at`, nil when one
-- is missing or not in the alphabet.
function Codec.WriteNumber(n, k)
	if type(n) ~= "number" or not (n >= 0 and n < 64 ^ k) or n ~= mathFloor(n) then return nil end
	return writeN(n, k)
end
Codec.ReadNumber = readN

-- The hash of a profile, the `h` of HEL: Hash.Fast of the head of PRF from `rv` to its end (§12.2.1). Of a head that
-- arrived it gives the hash its owner gives. nil, the reason and the field when a value does not fit.
function Codec.HeadHash(data)
	if type(data) ~= "table" then return nil, "RANGE" end
	local head, why, name = writeFields(HEAD, data, HASHED_FROM)
	if not head then return nil, why, name end
	return Hash.Fast(head)
end
