-- The text of the export (SPEC-04 §10.9.1-10.9.5, ADR 0024): writing it, checking it, reading it, and the shape of every field.
-- Lua 5.1. New in Azeroth Prestige.
--
-- Pure (tools/check_layers.py): it knows only what it is given. Of ns.Config it takes the rules of a character and of an event
-- and the migrations; Deflate and Base64, the time and the ruleset of this version come from who calls (Backup.lua).
--
--   Take(char, summary, level)        a copy of the saved fields that go out, made in one go
--   Tidy(data, at [, pause])          the same, as the text wants it: without SIM events and broken values
--   Write(addon, at, data [, pause])  the JSON, with its check code
--   Pack(json, pack)                  what the player copies: the JSON, or AZP1: and its compressed form when it is long
--   Open(pasted, env [, pause])       what the text holds, or nil, a refusal code and the field it is about
--   Read(json [, pause])              the JSON alone, as a table, or nil
--
-- `pause`, the yield of a job of azeroth-lib's Jobs, is called between two pieces of work. Lua 5.1 cannot give way from inside a
-- pcall, so nothing here is read under one: a part that is not what we write gives nil, and the nil goes up to who asked.
local _, ns = ...
local Text = {}
ns.BackupText, ns.modules = Text, ns.modules or {}
ns.modules.BackupText = Text

local type, next, pairs, ipairs, tonumber, tostring = type, next, pairs, ipairs, tonumber, tostring
local floor, max, min, concat, char = math.floor, math.max, math.min, table.concat, string.char
local byte, find, format, match, sub = string.byte, string.find, string.format, string.match, string.sub
local Config, Hash, Values = ns.Config, ns.Hash, ns.Values
local finite, isWhole, copy, sortedKeys, sortedKeysIn = Values.Finite, Values.IsEpoch, Values.Copy, Values.SortedKeys,
	Values.SortedKeysInPieces
local keyOf = ns.LedgerEvents.Key

Text.VERSION = 1               -- of the format: `v`, and the number of AZP<n>:
Text.PLAIN_MAX = 30000         -- bytes of JSON shown as they are (Q51); longer ones are compressed
Text.PASTE_MAX = 1048576       -- bytes of a pasted text
Text.JSON_MAX = 4194304        -- bytes of JSON, once opened
Text.DEEP = 8                  -- tables one inside the other, the envelope included
Text.AHEAD = 86400             -- seconds `at` may be in the future: two clocks
local MAX_NUMBER = 32          -- characters of a number
local MAX_ADDON = 32           -- bytes of `addon`
local MAX_SUBJECT = 129        -- bytes of a key "ruleId:subject": two texts of 64 (Config.ValidateEvent)
local MAX_JOINED, MAX_WITNESSES = 20, 5
local EXACT = 2 ^ 53           -- every whole number below is exact
local BATCH = 200              -- pieces of text written between two pauses
local STEP = 25                -- values read or looked at between two pauses
local SLICE = 4096             -- bytes hashed between two pauses
local LONG = 100               -- keys sorted in one go

local HEAD = '{"format":"AzerothPrestige","v":'
local TAIL = '^,"check":"(%x%x%x%x%x%x%x%x)"}$'
local TAIL_BYTES = 20

local function nothing() end

-- A function to call at each value: it pauses at one in STEP.
local function stepsOf(pause)
	local n = 0
	return function()
		n = n + 1
		if n % STEP == 0 then pause() end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------------------------------------------------
-- The bytes that are never written as they are: blanks and controls, which reading takes away or a program may change, the two
-- that JSON keeps for itself, and "|", which the game reads as a colour.
local ESCAPED, PLAIN = {}, {}    -- ESCAPED[byte as text] = its six characters, and PLAIN the way back
for code = 0, 127 do
	local c = char(code)
	if code <= 32 or code == 127 or c == '"' or c == "\\" or c == "|" then
		ESCAPED[c] = format("\\u%04x", code)
		PLAIN[ESCAPED[c]] = c
	end
end
local TO_ESCAPE, AS_IS = '[%z\1-\32"\\|\127]', '^[^%z\1-\32"\\|\127]*'

local function textOf(s) return '"' .. s:gsub(TO_ESCAPE, ESCAPED) .. '"' end

-- Not %d, which stops at 32 bits in some clients. %.17g reads back the same number; the C library of the client decides how it
-- writes an exponent, so the + and the zeros go.
local function numberOf(n)
	if n == floor(n) and n < EXACT and n > -EXACT then return format("%.0f", n) end
	local text = format("%.17g", n)
	local digits, sign, exponent = match(text, "^(.-)e([+-]?)0*(%d+)$")
	return digits and digits .. "e" .. (sign == "-" and sign or "") .. exponent or text
end

-- How many entries a table has when its keys are 1..n and nothing else; nil for every other one, the empty one too.
local function lengthOfList(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	for i = 1, n do if t[i] == nil then return nil end end
	return n > 0 and n or nil
end

-- The text being written: the pieces of this batch, and the batches done.
local function put(out, piece)
	local n = out.n + 1
	out[n], out.n = piece, n
	if n < BATCH then return end
	out.done[#out.done + 1] = concat(out, "", 1, n)
	out.n = 0
	out.pause()
end

local function write(out, value)
	local kind = type(value)
	if kind == "string" then return put(out, textOf(value)) end
	if kind == "number" then return put(out, numberOf(value)) end
	if kind ~= "table" then return put(out, tostring(value)) end
	local length = lengthOfList(value)
	if length then
		for i = 1, length do
			put(out, i == 1 and "[" or ",")
			write(out, value[i])
		end
		return put(out, "]")
	end
	local keys, count = {}, 0        -- keys[as it is written] = the key
	for key in pairs(value) do
		keys[type(key) == "number" and numberOf(key) or key] = key
		count = count + 1
	end
	put(out, "{")
	for i, key in ipairs(count > LONG and sortedKeysIn(keys, LONG, out.pause) or sortedKeys(keys)) do
		put(out, (i == 1 and "" or ",") .. textOf(key) .. ":")
		write(out, value[keys[key]])
	end
	put(out, "}")
end

-- The check code of a text: it finds one that was cut or changed, and proves nothing (§10.9.3).
local function checkOf(body, pause)
	local h
	for from = 1, #body, SLICE do
		h = Hash.Fast(sub(body, from, from + SLICE - 1), h)
		pause()
	end
	h = h or Hash.Fast("")
	return format("%04x%04x", floor(h / 65536), h % 65536)
end

-- The JSON of `data`: finite numbers, texts, booleans and tables of them, as Tidy gives them.
function Text.Write(addon, at, data, pause)
	local rest = pause or nothing
	local out = { n = 0, done = {}, pause = function() rest() end }
	put(out, HEAD .. Text.VERSION .. ',"addon":' .. textOf(sub(addon, 1, MAX_ADDON)) .. ',"at":' .. numberOf(at) .. ',"data":')
	write(out, data)
	local body = concat(out.done) .. concat(out, "", 1, out.n)
	return body .. ',"check":"' .. checkOf(body, rest) .. '"}'
end

-- What goes in the box. pack(json) is the game's Deflate in Base64, nil when the client cannot: then the JSON, however long.
function Text.Pack(json, pack)
	local packed = #json > Text.PLAIN_MAX and pack(json)
	return packed and ("AZP%d:%s"):format(Text.VERSION, packed) or json
end

---------------------------------------------------------------------------------------------------------------------
-- Reading the JSON
---------------------------------------------------------------------------------------------------------------------
-- Strict: only what Write may write, with the keys in any order. No null, no other escape, no key twice, no blank, nothing
-- after the end. A key of digits alone is a number again.
function Text.Read(json, pause)
	local at, step = 1, stepsOf(pause or nothing)

	local function readText()
		if byte(json, at) ~= 34 then return nil end
		local from, parts = at + 1, nil
		local _, last = find(json, AS_IS, from)
		while byte(json, last + 1) == 92 do
			step()
			local plain = PLAIN[sub(json, last + 1, last + 6)]
			if not plain then return nil end
			parts = parts or {}
			parts[#parts + 1] = sub(json, from, last) .. plain
			from = last + 7
			_, last = find(json, AS_IS, from)
		end
		if byte(json, last + 1) ~= 34 then return nil end
		at = last + 2
		return parts and concat(parts) .. sub(json, from, last) or sub(json, from, last)
	end

	-- The end of what matches after `last`, or `last`.
	local function past(pattern, last)
		local _, stop = find(json, pattern, last + 1)
		return stop or last
	end
	local function readNumber()
		local last = past("^%-?%d+", at - 1)
		if last < at or find(json, "^%-?0%d", at) then return nil end
		last = past("^e%-?%d+", past("^%.%d+", last))
		if last - at >= MAX_NUMBER then return nil end
		local value = tonumber(sub(json, at, last))
		at = last + 1
		return finite(value) and value or nil
	end

	local readValue

	-- The entries of a table up to `close`: entry() reads one, and says whether it could.
	local function entries(close, entry)
		at = at + 1
		if byte(json, at) == close then
			at = at + 1
			return true
		end
		while entry() do
			local c = byte(json, at)
			at = at + 1
			if c == close then return true end
			if c ~= 44 then return false end
		end
		return false
	end

	local function readTable(close, deep)
		if deep > Text.DEEP then return nil end
		local out, n = {}, 0
		local whole = entries(close, close == 93 and function()
			n = n + 1
			out[n] = readValue(deep + 1)
			return out[n] ~= nil
		end or function()
			local key = readText()
			if key and find(key, "^%d+$") then key = #key <= 15 and not find(key, "^0%d") and tonumber(key) or nil end
			if key == nil or out[key] ~= nil or byte(json, at) ~= 58 then return false end
			at = at + 1
			out[key] = readValue(deep + 1)
			return out[key] ~= nil
		end)
		return whole and out or nil
	end

	function readValue(deep)
		step()
		local c = byte(json, at)
		if c == 34 then return readText() end
		if c == 123 then return readTable(125, deep) end
		if c == 91 then return readTable(93, deep) end
		for _, word in ipairs({ "true", "false" }) do
			if sub(json, at, at + #word - 1) == word then
				at = at + #word
				return word == "true"
			end
		end
		return readNumber()
	end

	local value = readValue(1)
	if at ~= #json + 1 then return nil end
	return value
end

---------------------------------------------------------------------------------------------------------------------
-- The fields (§10.9.2)
---------------------------------------------------------------------------------------------------------------------
-- Every field has two sides. `tidy` is for our own data, which the repair of Core/Config/Repair.lua lets be a little wider than the
-- text: what has no place in it is put right or left out, so that what we write can always be read. `read` is for a text that
-- may come from anywhere: it takes the value or refuses it, and never puts it right.
--   tidy(value, of) -> the value, nil when there is none
--   read(value, of) -> the value, or nil and where it is wrong
-- of = { at = the time of the export, step, sim = the one-time keys that SIM events used }
local function isBetween(v, least, most) return isWhole(v) and v >= least and v <= (most or v) end
local function wholeOr(v, other) return finite(v) and v >= 0 and floor(v) or other end
local function isId(v) return type(v) == "string" and #v <= 32 and find(v, "^%x+$") ~= nil end
local function isSubject(k) return type(k) == "string" and #k <= MAX_SUBJECT and find(k, "^[^:]+:") ~= nil end

-- Both sides of a field that is right or wrong as it stands.
local function exactly(isRight)
	local function same(v, of) if isRight(v, of) then return v end end
	return same, same
end

local EVENT = { "id", "t", "r", "k", "c", "pp", "rv", "tl", "w", "why", "src" }

-- An entry of the context of an event: flat. A name made of digits would be read again as a number.
local function isFact(k, v)
	return type(k) == "string" and not find(k, "^%d+$") and (type(v) == "string" or type(v) == "boolean" or finite(v))
end

local function tidyEvent(ev, of)
	if not Config.ValidateEvent(ev) then return nil end
	if ev.src == "SIM" then
		of.sim[keyOf(ev.r, ev.k)] = true
		return nil
	end
	local out = {}
	for _, name in ipairs(EVENT) do out[name] = ev[name] end
	if ev.src ~= "BF" then out.src = nil end
	if ev.c then
		out.c = {}
		for k, v in pairs(ev.c) do if isFact(k, v) then out.c[k] = v end end
	end
	if ev.w then
		out.w = {}
		for _, name in ipairs(ev.w) do
			if Config.IsCharKey(name) and #out.w < MAX_WITNESSES then out.w[#out.w + 1] = name end
		end
	end
	return out
end

local function readEvent(ev, of)
	if not Config.ValidateEvent(ev) or (ev.src ~= nil and ev.src ~= "BF") then return nil end
	local out = {}
	for _, name in ipairs(EVENT) do out[name] = ev[name] end
	for k, v in pairs(ev.c or {}) do
		of.step()
		if not isFact(k, v) then return nil end
	end
	if ev.w then
		if next(ev.w) ~= nil and (lengthOfList(ev.w) or MAX_WITNESSES + 1) > MAX_WITNESSES then return nil end
		for _, name in ipairs(ev.w) do if not Config.IsCharKey(name) then return nil end end
	end
	return out
end

local function tidyLedger(ledger, of)
	local out = {}
	for _, ev in ipairs(ledger) do
		of.step()
		out[#out + 1] = tidyEvent(ev, of)
	end
	return out
end

local function readLedger(ledger, of)
	if next(ledger) ~= nil and not lengthOfList(ledger) then return nil, "not a list" end
	local out = {}
	for i, ev in ipairs(ledger) do
		of.step()
		out[i] = readEvent(ev, of)
		if not out[i] then return nil, "event " .. i end
	end
	return out
end

-- A line of compact. The repair lets its times be missing, and its numbers have a fraction or a sign.
local function tidyLine(line)
	if type(line) ~= "table" then return nil end
	local t1, t2 = wholeOr(line.t1, nil), wholeOr(line.t2, nil)
	t1, t2 = t1 or t2 or 0, t2 or t1 or 0
	return { n = wholeOr(line.n, 0), pp = wholeOr(line.pp, 0), pv = line.pv and wholeOr(line.pv, 0), t1 = min(t1, t2),
		t2 = max(t1, t2) }
end

local function readLine(line)
	if type(line) ~= "table" or not (isWhole(line.n) and isWhole(line.pp) and isWhole(line.t1) and isWhole(line.t2))
		or line.t1 > line.t2 or not (line.pv == nil or isWhole(line.pv)) then
		return nil
	end
	return { n = line.n, pp = line.pp, pv = line.pv, t1 = line.t1, t2 = line.t2 }
end

-- The two sides of a table by "ruleId:subject": each entry by tidyEntry(value, key, of) or readEntry(value).
local function bySubject(tidyEntry, readEntry)
	return function(entries, of)
		local out = {}
		for key, value in pairs(entries) do
			of.step()
			if isSubject(key) then out[key] = tidyEntry(value, key, of) end
		end
		return out
	end, function(entries, of)
		local out = {}
		for key, value in pairs(entries) do
			of.step()
			out[key] = isSubject(key) and readEntry(value) or nil
			if out[key] == nil then return nil, "an entry" end
		end
		return out
	end
end

-- The two sides of the numbers by category, whole ones from `least` to `most`; `more` is a name besides the categories.
local function byCategory(least, most, more)
	local names = { more }
	for _, cat in ipairs(Config.CATEGORIES) do names[#names + 1] = cat end
	return function(values)
		local out = {}
		for _, name in ipairs(names) do out[name] = min(max(wholeOr(values[name], least), least), most or EXACT) end
		return out
	end, function(values)
		local out = {}
		for _, name in ipairs(names) do
			if not isBetween(values[name], least, most) then return nil, name end
			out[name] = values[name]
		end
		return out
	end
end

-- The ids of the other histories joined to this one: E.3 writes them (§10.9.6).
local function tidyJoined(list)
	local out = {}
	for _, id in ipairs(list) do if isId(id) then out[#out + 1] = id end end
	while #out > MAX_JOINED do table.remove(out, 1) end
	return out[1] and out or nil
end

local function readJoined(list)
	if next(list) ~= nil and (lengthOfList(list) or MAX_JOINED + 1) > MAX_JOINED then return nil end
	for _, id in ipairs(list) do if not isId(id) then return nil end end
	return list
end

-- What goes out, and nothing else does: a new saved field stays at home until it has a line here (§10.9.2 says why each of the
-- others does). The order is the one in which they are looked at; oneTime comes after the ledger, which says what SIM events
-- used. `need`: a text without it is refused. `is`: the type, looked at first.
local FIELDS = {}
local function field(name, is, need, tidy, read) FIELDS[#FIELDS + 1] = { name = name, is = is, need = need, tidy = tidy, read = read } end
field("schema", "number", true, exactly(function(v) return isBetween(v, 2) end))
field("rv", "number", true, exactly(function(v) return isBetween(v, 1) end))
field("id", "string", true, exactly(isId))
field("joined", "table", false, tidyJoined, readJoined)
field("charKey", "string", true, exactly(Config.IsCharKey))
field("level", "number", true, exactly(function(v) return isBetween(v, 1) end))
field("played", "number", false, function(v) return wholeOr(v, nil) end, function(v) if isWhole(v) then return v end end)
field("createdAt", "number", true, function(v, of) return min(wholeOr(v, of.at), of.at) end,
	function(v, of) if isBetween(v, 0, of.at) then return v end end)
field("points", "table", true, byCategory(0))
field("peak", "table", true, byCategory(1, Config.MAX_STEP, "GP"))
field("ledger", "table", true, tidyLedger, readLedger)
field("compact", "table", true, bySubject(tidyLine, readLine))
field("oneTime", "table", true, bySubject(function(t, key, of) return not of.sim[key] and wholeOr(t, 0) or nil end,
	function(t) return isWhole(t) and t or nil end))

-- A copy of the fields of the character `char` that go out, made in one go: what changes in the saved data afterwards is not in
-- it. The points and the peaks are those of Ledger:Summary, which leaves the SIM events out.
function Text.Take(char, summary, level)
	local out = {}
	for _, f in ipairs(FIELDS) do out[f.name] = copy(char[f.name]) end
	out.points, out.peak, out.level = copy(summary.points), copy(summary.peak), level
	return out
end

-- Every field of `data` by its side `side`: a new table, or nil and the name of the field that is wrong or missing.
local function each(data, side, of)
	local out = {}
	for _, f in ipairs(FIELDS) do
		local value, where = data[f.name], nil
		if value ~= nil then
			if type(value) == f.is then value, where = f[side](value, of) else value = nil end
			if value == nil and (side == "read" or f.need) then return nil, f.name .. (where and ", " .. where or "") end
		elseif f.need then
			return nil, f.name .. " is missing"
		end
		out[f.name] = value
	end
	return out
end

-- What Take gave as the text wants it, or nil and the field without which there is no text.
function Text.Tidy(data, at, pause) return each(data, "tidy", { at = at, step = stepsOf(pause or nothing), sim = {} }) end

---------------------------------------------------------------------------------------------------------------------
-- Opening a text (§10.9.4, §10.9.5 rows 5 to 13)
---------------------------------------------------------------------------------------------------------------------
-- The refusal for a text of the format `v`, nil for ours. No version wrote a 0.
local function formatRefused(v)
	v = tonumber(v)
	return v > Text.VERSION and "NEWER_TEXT" or v < 1 and "NOT_OURS" or nil
end

-- The JSON in a text without its blanks, or nil and why.
local function jsonOf(text, unpack)
	local v, packed = match(text, "^AZP(%d+):(.*)$")
	if not v then return text end
	local refused = formatRefused(v)
	if refused then return nil, refused end
	local json, why = unpack(packed)
	if not json then return nil, why == "MISSING" and "NO_TOOLS" or "CUT" end
	if #json > Text.JSON_MAX then return nil, "TOO_LONG" end
	return json
end

-- The fields of the envelope: nil when they are right, else the one that is wrong.
local function envelopeWrong(envelope, now)
	if envelope.v ~= Text.VERSION then return "v" end
	if type(envelope.addon) ~= "string" or #envelope.addon > MAX_ADDON then return "addon" end
	if not isBetween(envelope.at, 0, now + Text.AHEAD) then return "at" end
	if type(envelope.data) ~= "table" then return "data" end
	return nil
end

-- What a pasted text holds: { addon, at, data }, with the fields of §10.9.2 and no other. Else nil, the code of the first
-- refusal, and for the log what it is about: a name of ours, never a value. It changes nothing and never raises.
--   env = { now = the server's time, rv = Ruleset.Current(), unpack = Compat.Encoding.Unpack }
function Text.Open(pasted, env, pause)
	if type(pasted) ~= "string" or not find(pasted, "[^ \t\r\n]") then return nil, "EMPTY" end
	if #pasted > Text.PASTE_MAX then return nil, "TOO_LONG" end
	local rest = pause or nothing
	-- not %s, which in some clients takes a byte of an accented letter
	local json, refused = jsonOf((pasted:gsub("[ \t\r\n]+", "")), env.unpack)
	if not json then return nil, refused end
	rest()
	local v = match(json, "^" .. HEAD .. "(%d+)")
	refused = not v and "NOT_OURS" or formatRefused(v)
	if refused then return nil, refused end

	local check = match(sub(json, -TAIL_BYTES), TAIL)
	if not check then return nil, "CUT" end
	if checkOf(sub(json, 1, -TAIL_BYTES - 1), rest) ~= check then return nil, "CHANGED" end

	local envelope = Text.Read(json, rest)
	if type(envelope) ~= "table" then return nil, "DAMAGED", "the JSON" end
	local wrong = envelopeWrong(envelope, env.now)
	if wrong then return nil, "DAMAGED", wrong end
	-- The two versions come before the other fields, which a newer one may have changed; an older one is brought up to ours.
	local data = envelope.data
	local schema, rv = data.schema, data.rv
	if not isBetween(schema, 2) then return nil, "DAMAGED", "schema" end
	if not isBetween(rv, 1) then return nil, "DAMAGED", "rv" end
	if schema > Config.SCHEMA then return nil, "NEWER_TEXT", "schema" end
	if rv > env.rv then return nil, "NEWER_TEXT", "rv" end
	if schema < Config.SCHEMA and not Config.Migrate("char", data, schema, Config.SCHEMA, env.now) then
		return nil, "DAMAGED", "the migration"
	end
	rest()
	local fields, where = each(data, "read", { at = envelope.at, step = stepsOf(rest) })
	if not fields then return nil, "DAMAGED", where end
	return { addon = envelope.addon, at = envelope.at, data = fields }
end
