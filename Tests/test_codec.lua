-- Domain/Codec.lua (M4.2, SPEC-06 §12.1.1, §12.1.2, §12.2): the exact text of every message, the roundtrip, the sizes,
-- the limits of every field, and what a hostile message can do (nothing: it is refused, without an error).
--
-- The texts of "golden" and the hash were written by a separate script from the tables of SPEC-06, not by the codec.
local NOW = 1798800000                  -- 2027-01-01 05:20 UTC
local NOW_VERSION = 526240              -- minutes from 2026-01-01 to NOW: (NOW - 1767225600) / 60
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local TYPES = { "HEL", "PRQ", "PRF", "ATT", "ATQ", "ATA" }
local REASONS = { RANGE = true, TEXT = true, SIZE = true, TYPE = true, VERSION = true, SHORT = true, SUM = true, TIME = true }
local NAN = 0 / 0

local function C() return NS.Codec end

-- A generator of its own (Park-Miller), so a failure can be repeated: Forever has no math.randomseed.
local function generator(seed)
	local x = seed
	return function(low, high)
		x = x * 16807 % 2147483647
		return low + x % (high - low + 1)
	end
end

-- N<k> of SPEC-06 §12.1.2, written again here.
local function N(n, k)
	local out = ""
	for _ = 1, k do
		out = ALPHABET:sub(n % 64 + 1, n % 64 + 1) .. out
		n = math.floor(n / 64)
	end
	return out
end
local function S(t) return N(#t, 2) .. t end

-- The checksum of PRF, made again on a text without one.
local function sealed(body) return body .. N(NS.Hash.Fast(body), 6) end

local function byCat(values, global)
	local t = {}
	for i, cat in ipairs(CATS) do t[cat] = type(values) == "table" and values[i] or values end
	if global then t.GP = type(values) == "table" and values[9] or values end
	return t
end

local function copy(v)
	if type(v) ~= "table" then return v end
	local c = {}
	for k, x in pairs(v) do c[k] = copy(x) end
	return c
end

-- The messages of an ordinary player.
local function hel()
	return { v = 526000, rv = 1, gp = 1234567, peak = byCat({ 1, 2, 3, 104, 5, 64, 65, 8, 33 }, true), fc = 2, vr = 61,
		h = 2631042512, fl = 6, av = { 0, 4, 12 } }
end
local function head()
	return { key = "Jaina-Proudmoore-Forever", v = 526000, rv = 1, cr = NOW,
		pts = byCat({ 1200, 45000, 0, 7, 64, 4095, 262144, 1073741823 }),
		peak = byCat({ 1, 2, 3, 104, 5, 64, 65, 8, 33 }, true), gp = 1234567, fc = 2, vr = 61,
		vrc = byCat({ 0, 100, 50, 63, 64, 1, 2, 3 }), cls = 8, race = 25, lvl = 60, fac = "H", gld = "Les Éveillés",
		fl = 6, av = { 0, 4, 12 }, dn = 345, dh = "0123456789abcdef", sections = {} }
end
local function full()
	local data = head()
	data.sections = {
		S = { { r = "DEL_BOSS", n = 12, pp = 3400, pv = 1700 } },
		E = { { s = 1, dy = 20818, pp = 55, pl = 60, gmx = 4095, tl = 3 } },
		K = { { wk = 2974, pp = 15000 } },
		A = { "Thrall-Stone-Forever" },
		W = { { k = "enc:1234", t = NOW, w = "Zoë-Ashgrove" } },
	}
	return data
end
local function att() return { t = NOW, k = { "enc:1234", "inst:36" } } end
local function atq() return { who = "Jaina-Proudmoore-Forever", t = NOW, k = "enc:1234" } end
local SAMPLE = { HEL = hel, PRQ = function() return { want = 2 } end, PRF = full, ATT = att, ATQ = atq,
	ATA = function() return { a = 1 } end }
local SEQ = { HEL = 0, PRQ = 4095, PRF = 77, ATT = 0, ATQ = 4095, ATA = 1 }

-- The longest messages: every list full, every text at its maximum.
local KEY64 = ("N"):rep(31) .. "-" .. ("R"):rep(32)
local function list(n, fn)
	local t = {}
	for i = 1, n do t[i] = fn(i) end
	return t
end
local function longest()
	local data = head()
	data.key, data.gld = KEY64, ("g"):rep(96)
	data.sections = {
		S = list(64, function() return { r = ("R"):rep(24), n = 16777215, pp = 1073741823, pv = 1073741823 } end),
		E = list(40, function(i) return { s = i, dy = 262143, pp = 16777215, pl = 4095, gmx = 4095, tl = 3 } end),
		K = list(5, function() return { wk = 262143, pp = 1073741823 } end),
		A = list(10, function() return KEY64 end),
		W = list(10, function() return { k = ("k"):rep(64), t = 68719476735, w = KEY64 } end),
	}
	return data
end

local function encode(kind, data)
	local text, why, field = C().Encode(kind, SEQ[kind], data)
	if not text then T.fail(("%s not written: %s %s"):format(kind, tostring(why), tostring(field))) end
	return text
end

local function refused(reason, field, value, why, where)
	isNil(value, field)
	eq(why, reason, field)
	if field then eq(where, field) end
end

describe("the mark \"imported\" (SPEC-04 §10.9.8)", function()
	it("is bit 8 of fl, in the beacon and in the head, and the hash covers it", function()
		eq(C().FLAG_IMPORTED, 8)
		for kind, make in pairs({ HEL = hel, PRF = head }) do
			for _, fl in ipairs({ 0, 2, 4, 6 }) do
				local data = make()
				data.fl = fl + 8
				local back = assert(C().Decode(assert(C().Encode(kind, kind == "PRF" and 1 or 0, data)), NOW)).data
				eq(back.fl, fl + 8, kind)
				truthy(C().HasFlag(back.fl, C().FLAG_IMPORTED))
				falsy(C().HasFlag(fl, C().FLAG_IMPORTED))
				eq(C().HasFlag(back.fl, C().FLAG_DETAIL), fl % 4 >= 2)
				eq(C().HasFlag(back.fl, C().FLAG_UNCOVERED), fl >= 4)
			end
		end
		local marked = head()
		marked.fl = 14
		truthy(C().HeadHash(marked) ~= C().HeadHash(head()))
	end)

	it("an older client reads the profile: a bit it does not know stays in the number and is no check", function()
		local data = full()
		data.fl = 2 + 32                 -- to us, what bit 8 is to a client of before
		local back = assert(C().Decode(assert(C().Encode("PRF", 1, data)), NOW)).data
		eq(back.fl, 34)
		eq(C().HeadHash(back), C().HeadHash(data))
		falsy(C().HasFlag(back.fl, C().FLAG_IMPORTED))
		for _, check in ipairs(NS.Plausibility.CHECKS) do
			if check.n == 7 then
				for _, fl in ipairs({ 0, 2, 8, 10, 34 }) do falsy(check.fails({ fl = fl, sections = {} }), fl) end
			end
		end
	end)
end)

describe("the exact text", function()
	local HEAD = "1PRF1D0OJaina-Proudmoore-Forever20Qm011hDuA0000Im00A_8000000000700010000__01000_____0102031e051011080X04jQ72"
		.. "0z001a0o0_1001020380P0yH0ELes Éveillés604C005P0123456789abcdef"
	local GOLDEN = {
		HEL = "1HEL0020Qm0104jQ70102031e051011080X20z2SqeNG604C",
		PRQ = "1PRQ__2",
		PRF = HEAD .. "S00O08DEL_BOSS000C000r8000QaE00E0155I000t0y__3K0080kU003gOA00M0KThrall-Stone-Forever"
			.. "W00V08enc:12341hDuA00DZoë-Ashgrove1nSuO8",
		ATT = "1ATT001hDuA0208enc:123407inst:36",
		ATQ = "1ATQ__0OJaina-Proudmoore-Forever1hDuA008enc:1234",
		ATA = "1ATA011",
	}

	it("of every type is the one of the tables of SPEC-06", function()
		for _, kind in ipairs(TYPES) do eq(encode(kind, SAMPLE[kind]()), GOLDEN[kind], kind) end
		eq(encode("PRF", head()), HEAD .. "16QtFw", "a head alone")
	end)

	it("is read back as it was written", function()
		for _, kind in ipairs(TYPES) do
			deepEq(C().Decode(GOLDEN[kind], NOW), { ver = 1, type = kind, seq = SEQ[kind], data = SAMPLE[kind]() }, kind)
		end
		deepEq(C().Decode(HEAD .. "16QtFw", NOW).data, head(), "a head alone has no sections")
	end)

	it("of the head gives the hash of the profile, the same for who sends it and who receives it", function()
		eq(C().HeadHash(head()), 2631042512)
		eq(C().HeadHash(C().Decode(GOLDEN.PRF, NOW).data), 2631042512)
		local data = head()
		data.v, data.key = 1, "Other-Name"
		eq(C().HeadHash(data), 2631042512, "the key and the version are not in it")
		data.rv = 2
		ne(C().HeadHash(data), 2631042512)
		data = head()
		data.fl = 63
		eq(C().HeadHash(C().Decode(encode("PRF", data), NOW).data), C().HeadHash(data), "with bits not known yet")
		data.fl = 64
		refused("RANGE", "fl", C().HeadHash(data))
		refused("RANGE", nil, C().HeadHash(nil))
	end)
end)

describe("the fields alone, for the saved lines (M4.4)", function()
	it("are the message without its envelope, sections and checksum", function()
		local HEL = C().WriteFields("HEL", hel())
		eq(HEL, encode("HEL", hel()):sub(7))
		local data, after = C().ReadFields("HEL", "xx" .. HEL .. "yy", 3)
		deepEq(data, hel())
		eq(after, 45)
		local plain = head()
		plain.sections = nil
		local PRF = C().WriteFields("PRF", plain)
		eq(PRF, encode("PRF", plain):sub(7, -7))
		data, after = C().ReadFields("PRF", PRF)
		deepEq(data, plain)
		eq(after, #PRF + 1)
	end)

	it("are refused like those of a message", function()
		refused("TYPE", nil, C().WriteFields("XXX", {}))
		refused("TYPE", nil, C().WriteFields(nil, {}))
		refused("RANGE", nil, C().WriteFields("HEL", nil))
		refused("TYPE", nil, C().ReadFields("XXX", ""))
		refused("TEXT", nil, C().ReadFields("HEL", nil))
		local data = hel()
		data.v = 0
		refused("RANGE", "v", C().WriteFields("HEL", data))
		local HEL = C().WriteFields("HEL", hel())
		refused("SHORT", "av", C().ReadFields("HEL", HEL, 1, 41))
		refused("SHORT", "av", C().ReadFields("HEL", HEL:sub(1, 41), 1, 99))
	end)

	it("and the numbers are N<k>", function()
		eq(C().WriteNumber(0, 2), "00")
		eq(C().WriteNumber(4095, 2), "__")
		eq(C().ReadNumber("a__a", 2, 2), 4095)
		for _, n in ipairs({ 4096, -1, 1.5, 0 / 0, math.huge, "1" }) do isNil(C().WriteNumber(n, 2)) end
		isNil(C().WriteNumber(nil, 2))
		isNil(C().ReadNumber("0", 1, 2))
		isNil(C().ReadNumber("0|", 1, 2))
	end)
end)

describe("the sizes of SPEC-06 §12.2", function()
	it("are exact for each type at its longest, and every longest message is read", function()
		local att3 = { t = NOW, k = list(3, function() return ("k"):rep(64) end) }
		local longestHead = longest()
		longestHead.sections = nil
		local cases = {
			{ "HEL", hel(), 48 }, { "PRQ", { want = 2 }, 7 }, { "PRF", longestHead, 300 }, { "PRF", longest(), 5520 },
			{ "ATT", att3, 211 }, { "ATQ", { who = KEY64, t = 68719476735, k = ("k"):rep(64) }, 144 }, { "ATA", { a = 0 }, 7 },
		}
		for _, case in ipairs(cases) do
			local text = encode(case[1], case[2])
			eq(#text, case[3], case[1])
			local message, why, field = C().Decode(text, NOW)
			notNil(message, tostring(why) .. " " .. tostring(field))
			case[2].sections = case[1] == "PRF" and (case[2].sections or {}) or nil
			deepEq(message.data, case[2])
		end
	end)

	it("have a limit on arrival, one for each type", function()
		local limits = { HEL = 120, PRQ = 249, PRF = 6144, ATT = 249, ATQ = 249, ATA = 249 }
		deepEq(C().LIMITS, limits)
		eq(C().MAX_BYTES, 6144)
		for _, kind in ipairs(TYPES) do
			if kind ~= "PRF" then
				local text = encode(kind, SAMPLE[kind]())
				text = text .. ("x"):rep(limits[kind] - #text)
				notNil(C().Decode(text, NOW), kind .. " at its limit")
				refused("SIZE", nil, C().Decode(text .. "x", NOW))
			end
		end
		local body = encode("PRF", longest()):sub(1, -7)
		local room = 6144 - 6 - #body - 4
		notNil(C().Decode(sealed(body .. "Z" .. N(room, 3) .. ("x"):rep(room)), NOW), "PRF at its limit")
		refused("SIZE", nil, C().Decode(sealed(body .. "Z" .. N(room + 1, 3) .. ("x"):rep(room + 1)), NOW))
		refused("SIZE", nil, C().Decode(("1"):rep(1000000), NOW))
	end)
end)

describe("the numbers", function()
	-- The fields with their limits: { type, path in data, lowest, highest, where the digits are in the message }.
	local BIG5, BIG6 = 1073741823, 68719476735
	local FIELDS = {
		{ "HEL", "v", 1, 16777215, 7, 4 }, { "HEL", "rv", 1, 4095, 11, 2 }, { "HEL", "gp", 0, BIG5, 13, 5 },
		{ "HEL", "peak.VAN", 1, 104, 18, 2 }, { "HEL", "peak.GP", 1, 104, 34, 2 }, { "HEL", "fc", 0, 8, 36, 1 },
		{ "HEL", "vr", 0, 100, 37, 2 }, { "HEL", "h", 0, 4294967295, 39, 6 }, { "HEL", "fl", 0, 63, 45, 1 },
		{ "HEL", "av.1", 0, 63, 46, 1 }, { "HEL", "av.3", 0, 63, 48, 1 },
		{ "PRQ", "want", 1, 2, 7, 1 }, { "ATA", "a", 0, 1, 7, 1 }, { "ATT", "t", 0, BIG6, 7, 6 }, { "ATQ", "t", 0, BIG6, 33, 6 },
		-- PRF: the key takes 26 bytes (7..32) and the guild 16
		{ "PRF", "v", 1, 16777215, 33, 4 }, { "PRF", "rv", 1, 4095, 37, 2 }, { "PRF", "cr", 1793491200, BIG6, 39, 6 },
		{ "PRF", "pts.VAN", 0, BIG5, 45, 5 }, { "PRF", "pts.STE", 0, BIG5, 80, 5 }, { "PRF", "peak.VAN", 1, 104, 85, 2 },
		{ "PRF", "peak.GP", 1, 104, 101, 2 }, { "PRF", "gp", 0, BIG5, 103, 5 }, { "PRF", "fc", 0, 8, 108, 1 },
		{ "PRF", "vr", 0, 100, 109, 2 }, { "PRF", "vrc.VAN", 0, 100, 111, 2 }, { "PRF", "vrc.STE", 0, 100, 125, 2 },
		{ "PRF", "cls", 1, 63, 127, 1 }, { "PRF", "race", 1, 4095, 128, 2 }, { "PRF", "lvl", 1, 4095, 130, 2 },
		{ "PRF", "fl", 0, 63, 149, 1 }, { "PRF", "av.1", 0, 63, 150, 1 }, { "PRF", "dn", 0, 16777215, 153, 4 },
		-- The rows of the sections, after the head (172 bytes) and 4 bytes of sigla and length for each
		{ "PRF", "sections.S.1.n", 0, 16777215, 187, 4 }, { "PRF", "sections.S.1.pp", 0, BIG5, 191, 5 },
		{ "PRF", "sections.S.1.pv", 0, BIG5, 196, 5 }, { "PRF", "sections.E.1.s", 1, 1, 205, 2 },
		{ "PRF", "sections.E.1.dy", 0, 262143, 207, 3 }, { "PRF", "sections.E.1.pp", 0, 16777215, 210, 4 },
		{ "PRF", "sections.E.1.pl", 0, 4095, 214, 2 }, { "PRF", "sections.E.1.gmx", 0, 4095, 216, 2 },
		{ "PRF", "sections.E.1.tl", 0, 3, 218, 1 }, { "PRF", "sections.K.1.wk", 0, 262143, 223, 3 },
		{ "PRF", "sections.K.1.pp", 0, BIG5, 226, 5 }, { "PRF", "sections.W.1.t", 0, BIG6, 271, 6 },
	}

	local function set(data, path, value)
		local node, parts = data, {}
		for part in path:gmatch("[^.]+") do parts[#parts + 1] = tonumber(part) or part end
		for i = 1, #parts - 1 do node = node[parts[i]] end
		node[parts[#parts]] = value
		return data
	end
	local function get(data, path)
		for part in path:gmatch("[^.]+") do data = data[tonumber(part) or part] end
		return data
	end
	-- The name of the field, or of the section for a row
	local function nameOf(path) return path:match("^sections%.(%a)") or path:match("^[^.]+") end
	local function patched(text, at, digits)
		text = text:sub(1, at - 1) .. digits .. text:sub(at + #digits)
		return text:sub(2, 4) == "PRF" and sealed(text:sub(1, -7)) or text
	end
	-- A time at which every time and version of these tests is possible, but for the window of ATT
	local LATE = 68719476735

	it("are written at both limits and refused outside them, never cut", function()
		for _, f in ipairs(FIELDS) do
			local kind, path, low, high = f[1], f[2], f[3], f[4]
			for _, value in ipairs({ low, high }) do
				local text = encode(kind, set(SAMPLE[kind](), path, value))
				eq(text:sub(f[5], f[5] + f[6] - 1), N(value, f[6]), kind .. " " .. path)
			end
			local wrong = { low - 1, high + 1, low + 0.5, NAN, math.huge, -math.huge, tostring(low), true, {} }
			for _, value in ipairs(wrong) do
				refused("RANGE", nameOf(path), C().Encode(kind, SEQ[kind], set(SAMPLE[kind](), path, value)))
			end
			refused("RANGE", nameOf(path), C().Encode(kind, SEQ[kind], set(SAMPLE[kind](), path, nil)))
		end
	end)

	it("are read at both limits and refused outside them, or with a digit that does not exist", function()
		for _, f in ipairs(FIELDS) do
			local kind, path, low, high, at, k = f[1], f[2], f[3], f[4], f[5], f[6]
			local text = encode(kind, SAMPLE[kind]())
			for _, value in ipairs({ low, high }) do
				local now = kind == "ATT" and value or LATE
				local message, why = C().Decode(patched(text, at, N(value, k)), now)
				notNil(message, kind .. " " .. path .. " " .. tostring(why))
				eq(get(message.data, path), value, kind .. " " .. path)
			end
			if low > 0 then refused("RANGE", nameOf(path), C().Decode(patched(text, at, N(low - 1, k)), LATE)) end
			if high + 1 < 64 ^ k then refused("RANGE", nameOf(path), C().Decode(patched(text, at, N(high + 1, k)), LATE)) end
			for _, digit in ipairs({ " ", "+", "/", "=", ".", "|", "\0", "\127", "\128", "\255" }) do
				refused("RANGE", nameOf(path), C().Decode(patched(text, at + k - 1, digit), LATE))
			end
		end
	end)

	it("are right up to 64^6, past the 32 bits of the client", function()
		for _, t in ipairs({ 2147483647, 2147483648, 4294967295, 4294967296, 4294967297, 68719476734, 68719476735 }) do
			local text = encode("ATQ", { who = "A-B", t = t, k = "enc:1" })
			eq(text:sub(12, 17), N(t, 6))
			eq(C().Decode(text).data.t, t)
		end
	end)

	it("of the envelope: the sequence joins a question to its answer, and is 0 and not read elsewhere", function()
		for _, kind in ipairs({ "PRQ", "PRF", "ATQ", "ATA" }) do
			for _, seq in ipairs({ 0, 1, 64, 4095 }) do
				eq(C().Decode(C().Encode(kind, seq, SAMPLE[kind]()), NOW).seq, seq, kind)
			end
			for _, seq in ipairs({ -1, 4096, 1.5, NAN, "1" }) do refused("RANGE", "seq", C().Encode(kind, seq, SAMPLE[kind]())) end
			refused("RANGE", "seq", C().Encode(kind, nil, SAMPLE[kind]()))
			refused("RANGE", "seq", C().Decode(patched(encode(kind, SAMPLE[kind]()), 5, "|"), NOW))
		end
		for _, kind in ipairs({ "HEL", "ATT" }) do
			eq(C().Encode(kind, nil, SAMPLE[kind]()), encode(kind, SAMPLE[kind]()), kind .. " needs no sequence")
			refused("RANGE", "seq", C().Encode(kind, 5, SAMPLE[kind]()))
			eq(C().Decode(patched(encode(kind, SAMPLE[kind]()), 5, "|~"), NOW).seq, 0, kind)
		end
	end)
end)

describe("the texts", function()
	local BAD = {
		"a|cffff0000", "|", "a\0b", "a\nb", "a\31b", "a\127b",
		"\128", "a\191", "\194", "\192\175", "\193\191", "\224\159\191", "\226\130", "\237\160\128", "\240\143\191\191",
		"\244\144\128\128", "\245\128\128\128", "\255", "\195a",
	}
	local GOOD = { "\194\128", "\224\160\128", "\237\159\191", "\238\128\128", "\240\144\128\128", "\244\143\191\191", "Zoë", "日本" }

	-- Every text field: { type, maximum, build(value) -> data, raw(value) -> message, prefix and suffix of a good value }
	local function prf(key, guild, sections)
		local text = encode("PRF", head())
		return sealed("1PRF1D" .. key .. text:sub(33, 132) .. guild .. text:sub(149, -7) .. sections)
	end
	local KEY, GUILD = S("Jaina-Proudmoore-Forever"), S("Les Éveillés")
	local function section(id, body) return id .. N(#body, 3) .. body end
	local function withSection(id, rows)
		local data = head()
		data.sections[id] = rows
		return data
	end
	local function with(field, value)
		local data = head()
		data[field] = value
		return data
	end
	local function cases()
		return {
			{ "PRF", "key", 64, "", "-R", function(v) return with("key", v) end, function(v) return prf(S(v), GUILD, "") end },
			{ "PRF", "gld", 96, "", "", function(v) return with("gld", v) end, function(v) return prf(KEY, S(v), "") end },
			{ "PRF", "S", 24, "", "", function(v) return withSection("S", { { r = v, n = 1, pp = 1, pv = 1 } }) end,
				function(v) return prf(KEY, GUILD, section("S", S(v) .. "00010000100001")) end },
			{ "PRF", "A", 64, "", "-R", function(v) return withSection("A", { v }) end,
				function(v) return prf(KEY, GUILD, section("A", S(v))) end },
			{ "PRF", "W", 64, "opp:", "", function(v) return withSection("W", { { k = v, t = 1, w = "A-B" } }) end,
				function(v) return prf(KEY, GUILD, section("W", S(v) .. "00000103A-B")) end },
			{ "PRF", "W", 64, "", "-R", function(v) return withSection("W", { { k = "enc:1", t = 1, w = v } }) end,
				function(v) return prf(KEY, GUILD, section("W", "05enc:1000001" .. S(v))) end },
			{ "ATT", "k", 64, "enc:", "", function(v) return { t = NOW, k = { "enc:1", v } } end,
				function(v) return "1ATT00" .. N(NOW, 6) .. "205enc:1" .. S(v) end, true },
			{ "ATQ", "who", 64, "", "-R", function(v) return { who = v, t = NOW, k = "enc:1" } end,
				function(v) return "1ATQ__" .. S(v) .. N(NOW, 6) .. "05enc:1" end },
			{ "ATQ", "k", 64, "enc:", "", function(v) return { who = "A-B", t = NOW, k = v } end,
				function(v) return "1ATQ__03A-B" .. N(NOW, 6) .. S(v) end },
		}
	end

	it("refuse |, control characters and invalid UTF-8, when writing and when reading", function()
		for _, case in ipairs(cases()) do
			local kind, field, _, before, after, build, raw = unpack(case)
			for _, bad in ipairs(BAD) do
				local value = before .. bad .. after
				refused("TEXT", field, C().Encode(kind, SEQ[kind], build(value)))
				refused("TEXT", field, C().Decode(raw(value), NOW))
			end
			for _, bad in ipairs({ 12, true, {}, NAN }) do refused("TEXT", field, C().Encode(kind, SEQ[kind], build(bad))) end
		end
	end)

	it("take every other character, but for an ATT, which is ASCII", function()
		for _, case in ipairs(cases()) do
			local kind, field, _, before, after, build, raw, ascii = unpack(case)
			for _, good in ipairs(GOOD) do
				local value = before .. good .. after
				if ascii then
					refused("TEXT", field, C().Encode(kind, SEQ[kind], build(value)))
					refused("TEXT", field, C().Decode(raw(value), NOW))
				else
					eq(C().Encode(kind, SEQ[kind], build(value)), raw(value), kind .. " " .. field)
					notNil(C().Decode(raw(value), NOW), kind .. " " .. field)
				end
			end
		end
	end)

	it("have a length of their own, and only the guild may be empty", function()
		for _, case in ipairs(cases()) do
			local kind, field, max, before, after, build, raw = unpack(case)
			local value = before .. ("x"):rep(max - #before - #after) .. after
			eq(C().Encode(kind, SEQ[kind], build(value)), raw(value), kind .. " " .. field)
			notNil(C().Decode(raw(value), NOW))
			value = before .. "x" .. value:sub(#before + 1)
			refused("SIZE", field, C().Encode(kind, SEQ[kind], build(value)))
			refused("SIZE", field, C().Decode(raw(value), NOW))
			if field == "gld" then
				eq(C().Decode(C().Encode(kind, SEQ[kind], build("")), NOW).data.gld, "")
			else
				refused("TEXT", field, C().Encode(kind, SEQ[kind], build("")))
				refused("TEXT", field, C().Decode(raw(""), NOW))
			end
		end
	end)

	it("that name a character have one of our two forms (ADR 0021)", function()
		for _, good in ipairs({ "Jaina-Stone", "Jaina-Proudmoore-Forever", "Zoë-L'Été" }) do
			notNil(C().Decode(encode("ATQ", { who = good, t = NOW, k = "q:1" })), good)
		end
		for _, bad in ipairs({ "Jaina", "Jaina-", "-Stone", "-", "A-B-C", "A-B-C-Forever", "A--Forever" }) do
			refused("TEXT", "who", C().Encode("ATQ", 1, { who = bad, t = NOW, k = "q:1" }))
			refused("TEXT", "who", C().Decode("1ATQ01" .. S(bad) .. N(NOW, 6) .. "03q:1"))
		end
	end)

	it("that name an event have no occurrence: it stays at home", function()
		refused("TEXT", "k", C().Encode("ATQ", 1, { who = "A-B", t = NOW, k = "opp:Jaina-Stone#9913" }))
		refused("TEXT", "k", C().Encode("ATT", 0, { t = NOW, k = { "enc:1#2" } }))
		refused("TEXT", "k", C().Decode("1ATT00" .. N(NOW, 6) .. "1" .. S("enc:1#2"), NOW))
	end)

	it("of a fixed form: the faction and the digest", function()
		for _, good in ipairs({ "A", "H", "N" }) do eq(C().Decode(encode("PRF", with("fac", good)), NOW).data.fac, good) end
		for _, bad in ipairs({ "", "B", "a", "AH", "|", 1 }) do refused("RANGE", "fac", C().Encode("PRF", 1, with("fac", bad))) end
		for _, bad in ipairs({ "0123456789ABCDEF", "0123456789abcde", "0123456789abcdef0", "0123456789abcde|", 1 }) do
			refused("RANGE", "dh", C().Encode("PRF", 1, with("dh", bad)))
		end
		local text = encode("PRF", head()):sub(1, -7)
		refused("RANGE", "dh", C().Decode(sealed(text:sub(1, -2) .. "F"), NOW))
		refused("RANGE", "fac", C().Decode(sealed(text:sub(1, 131) .. "X" .. text:sub(133)), NOW))
	end)
end)

describe("the envelope", function()
	it("with another version is ignored, whatever follows", function()
		for _, text in ipairs({ "2HEL00", "_XXXXX", "0HEL00", "|HEL00", "\0HEL00", "2" .. encode("HEL", hel()):sub(2) }) do
			refused("VERSION", nil, C().Decode(text, NOW))
		end
	end)

	it("with an unknown type is ignored", function()
		for _, kind in ipairs({ "RLY", "hel", "HE|", "\0\0\0", "   " }) do
			refused("TYPE", nil, C().Decode("1" .. kind .. "00xxxx", NOW))
			refused("TYPE", nil, C().Encode(kind, 0, {}))
		end
		refused("TYPE", nil, C().Encode(nil, 0, {}))
		refused("TYPE", nil, C().Encode({}, 0, {}))
	end)

	it("needs a text, and data to write", function()
		for _, value in ipairs({ 1, true, {}, function() end }) do refused("TEXT", nil, C().Decode(value, NOW)) end
		refused("TEXT", nil, C().Decode(nil, NOW))
		for _, kind in ipairs(TYPES) do
			refused("RANGE", nil, C().Encode(kind, 0, nil))
			isNil(C().Encode(kind, 0, {}), kind)
		end
	end)
end)

describe("a message cut short", function()
	it("at any length is refused", function()
		for _, kind in ipairs(TYPES) do
			local text = encode(kind, SAMPLE[kind]())
			for n = 0, #text - 1 do
				local message, why = C().Decode(text:sub(1, n), NOW)
				isNil(message, kind .. " cut at " .. n)
				if kind == "PRF" and n >= 12 then eq(why, "SUM") else eq(why, "SHORT", kind .. " cut at " .. n) end
			end
		end
		local text = encode("PRF", longest())
		for n = #text - 1, 0, -7 do isNil(C().Decode(text:sub(1, n), NOW)) end
	end)

	it("with its checksum made again is read only when the cut is between two sections", function()
		local body = encode("PRF", full()):sub(1, -7)
		local ends, at = { [172] = true }, 172
		for _, length in ipairs({ 24, 14, 8, 22, 31 }) do
			at = at + 4 + length
			ends[at] = true
		end
		eq(at, #body)
		for n = 6, #body do
			local message, why = C().Decode(sealed(body:sub(1, n)), NOW)
			if ends[n] then notNil(message, "cut at " .. n) else
				isNil(message, "cut at " .. n)
				eq(why, "SHORT", "cut at " .. n)
			end
		end
	end)
end)

describe("what this version does not know", function()
	it("is skipped at the end of a message, whatever it is", function()
		for _, kind in ipairs(TYPES) do
			if kind ~= "PRF" then
				local text = encode(kind, SAMPLE[kind]())
				for _, more in ipairs({ "0", "04Zoe!", "|cffff0000\0\255" }) do
					deepEq(C().Decode(text .. more, NOW).data, SAMPLE[kind](), kind)
				end
			end
		end
	end)

	it("is skipped in PRF when it is a section, before, between or after the others", function()
		local head172, rest = encode("PRF", full()):sub(1, 172), encode("PRF", full()):sub(173, -7)
		local s, others = rest:sub(1, 28), rest:sub(29)
		local new = "H" .. N(5, 3) .. "|\0\255xy"
		for _, body in ipairs({ new .. s .. others, s .. new .. others, s .. others .. new, new .. new .. s .. others }) do
			deepEq(C().Decode(sealed(head172 .. body), NOW).data, full())
		end
		deepEq(C().Decode(sealed(head172 .. others .. s), NOW).data, full(), "the sections come in any order")
		deepEq(C().Decode(sealed(head172 .. ("Z000"):rep(1490)), NOW).data, head(), "a message full of them")
	end)

	it("is never written: an unknown section is a mistake of ours", function()
		local data = full()
		data.sections.Z = {}
		refused("TYPE", "Z", C().Encode("PRF", 1, data))
	end)
end)

describe("the sections of PRF", function()
	local function raw(sections) return sealed(encode("PRF", head()):sub(1, -7) .. sections) end
	local ROW = "01R00010000100001"   -- of S
	local EVENT = "01001" .. "0001" .. "00" .. "00" .. "0"

	it("may be there without any row, or not at all", function()
		local data = head()
		data.sections = { S = {}, E = {}, K = {}, A = {}, W = {} }
		eq(encode("PRF", data), raw("S000E000K000A000W000"))
		deepEq(C().Decode(raw("S000E000K000A000W000"), NOW).data, data)
		data.sections = nil
		eq(encode("PRF", data), raw(""))
		deepEq(C().Decode(raw(""), NOW).data.sections, {})
	end)

	it("have a maximum of rows", function()
		local most = { S = 64, E = 40, K = 5, A = 10, W = 10 }
		for id, max in pairs(most) do
			local data = longest()
			data.sections[id][max + 1] = copy(data.sections[id][1])
			refused("SIZE", id, C().Encode("PRF", 1, data))
		end
		local row = "000" .. "00001"   -- of K
		notNil(C().Decode(raw("K" .. N(40, 3) .. row:rep(5)), NOW))
		refused("SIZE", "K", C().Decode(raw("K" .. N(48, 3) .. row:rep(6)), NOW))
		notNil(C().Decode(raw("S" .. N(64 * 17, 3) .. ROW:rep(64)), NOW))
		refused("SIZE", "S", C().Decode(raw("S" .. N(65 * 17, 3) .. ROW:rep(65)), NOW))
	end)

	it("malformed throw the whole message away", function()
		refused("SHORT", "S", C().Decode(raw("S" .. N(16, 3) .. ROW), NOW))
		refused("SHORT", "S", C().Decode(raw("S" .. N(18, 3) .. ROW .. "0"), NOW))
		refused("SHORT", "sections", C().Decode(raw("S" .. N(18, 3) .. ROW), NOW))
		refused("SHORT", "sections", C().Decode(raw("S___" .. ROW), NOW))
		refused("SHORT", "sections", C().Decode(raw("S" .. N(4096 + 17, 3) .. ROW), NOW))
		refused("SHORT", "sections", C().Decode(raw("S00"), NOW))
		refused("SHORT", "sections", C().Decode(raw("Z___"), NOW))
		refused("RANGE", "sections", C().Decode(raw("Z00|"), NOW))
		refused("TYPE", "S", C().Decode(raw("S000S000"), NOW))
		refused("SHORT", "S", C().Decode(raw("S0011"), NOW))
	end)

	it("of the events name a rule of the section S of the same message, wherever it is", function()
		local events = "E" .. N(14, 3) .. EVENT
		refused("RANGE", "E", C().Decode(raw(events), NOW))
		refused("RANGE", "E", C().Decode(raw("S000" .. events), NOW))
		notNil(C().Decode(raw("S" .. N(17, 3) .. ROW .. events), NOW))
		notNil(C().Decode(raw(events .. "S" .. N(17, 3) .. ROW), NOW))
		local data = full()
		data.sections.E[1].s = 2
		refused("RANGE", "E", C().Encode("PRF", 1, data))
		data.sections.S = nil
		refused("RANGE", "E", C().Encode("PRF", 1, data))
	end)

	it("must be tables", function()
		local data = head()
		data.sections = 1
		refused("RANGE", "sections", C().Encode("PRF", 1, data))
		for _, id in ipairs({ "S", "E", "K", "A", "W" }) do
			data.sections = { [id] = 1 }
			refused("RANGE", id, C().Encode("PRF", 1, data))
			data.sections = { [id] = { 1 } }
			refused(id == "A" and "TEXT" or "RANGE", id, C().Encode("PRF", 1, data))
		end
	end)

	it("and the head are under the checksum, envelope included", function()
		local text = encode("PRF", full())
		for at = 5, #text do
			local other = text:byte(at) == 48 and "1" or "0"
			local message, why = C().Decode(text:sub(1, at - 1) .. other .. text:sub(at + 1), NOW)
			isNil(message, "byte " .. at)
			truthy(why == "SUM" or (why == "RANGE" and at < 7), "byte " .. at)
		end
		refused("SUM", nil, C().Decode(text:sub(1, 200) .. text:sub(249), NOW))
		refused("SUM", nil, C().Decode(text .. "0", NOW))
	end)
end)

describe("the time", function()
	local function at(kind, field, value, now)
		local data = SAMPLE[kind]()
		data[field] = value
		return C().Decode(encode(kind, data), now)
	end

	it("limits the version of a profile to a day ahead", function()
		for _, kind in ipairs({ "HEL", "PRF" }) do
			notNil(at(kind, "v", NOW_VERSION + 1440, NOW))
			refused("TIME", "v", at(kind, "v", NOW_VERSION + 1441, NOW))
			notNil(at(kind, "v", 1, NOW))
		end
	end)

	it("limits the start of a character from 2026-11-01 to an hour ahead", function()
		notNil(at("PRF", "cr", NOW + 3600, NOW))
		refused("TIME", "cr", at("PRF", "cr", NOW + 3601, NOW))
		notNil(at("PRF", "cr", 1793491200, NOW))
	end)

	it("of an ATT goes from 32 minutes ago to 2 minutes ahead", function()
		notNil(at("ATT", "t", NOW - 32 * 60, NOW))
		refused("TIME", "t", at("ATT", "t", NOW - 32 * 60 - 1, NOW))
		notNil(at("ATT", "t", NOW + 120, NOW))
		refused("TIME", "t", at("ATT", "t", NOW + 121, NOW))
	end)

	it("when it is not known refuses the messages that need it, and only those", function()
		for _, now in ipairs({ "x", NAN, -math.huge }) do
			for _, kind in ipairs({ "HEL", "PRF", "ATT" }) do
				local message, why = C().Decode(encode(kind, SAMPLE[kind]()), now)
				isNil(message)
				eq(why, "TIME")
			end
		end
		for _, kind in ipairs({ "HEL", "PRF", "ATT" }) do refused("TIME", nil, C().Decode(encode(kind, SAMPLE[kind]()))) end
		for _, kind in ipairs({ "PRQ", "ATQ", "ATA" }) do notNil(C().Decode(encode(kind, SAMPLE[kind]())), kind) end
	end)
end)

describe("random messages", function()
	local LETTERS = { "a", "B", "z", "é", "Ж", "日", "𝔸", "'", "7" }
	local function word(R, low, high)
		local out, size, want = {}, 0, R(low, high)
		while true do
			local c = LETTERS[R(1, #LETTERS)]
			if size + #c > want then
				if size == 0 then c = "a" else break end
			end
			out[#out + 1], size = c, size + #c
		end
		return table.concat(out)
	end
	local function charKey(R)
		if R(0, 1) == 0 then return word(R, 1, 31) .. "-" .. word(R, 1, 32) end
		return word(R, 1, 27) .. "-" .. word(R, 1, 28) .. "-Forever"
	end
	local function cats(R, low, high, global)
		local t = {}
		for _, cat in ipairs(CATS) do t[cat] = R(low, high) end
		if global then t.GP = R(low, high) end
		return t
	end
	local BIG5 = 1073741823
	local MAKE = {
		HEL = function(R)
			return { v = R(1, NOW_VERSION), rv = R(1, 4095), gp = R(0, BIG5), peak = cats(R, 1, 104, true), fc = R(0, 8),
				vr = R(0, 100), h = R(0, 2000000000) * 2, fl = R(0, 63), av = { R(0, 63), R(0, 63), R(0, 63) } }
		end,
		PRQ = function(R) return { want = R(1, 2) } end,
		PRF = function(R)
			local digest = {}
			for i = 1, 16 do digest[i] = ("%x"):format(R(0, 15)) end
			local data = { key = charKey(R), v = R(1, NOW_VERSION), rv = R(1, 4095), cr = R(1793491200, NOW),
				pts = cats(R, 0, BIG5), peak = cats(R, 1, 104, true), gp = R(0, BIG5), fc = R(0, 8), vr = R(0, 100),
				vrc = cats(R, 0, 100), cls = R(1, 63), race = R(1, 4095), lvl = R(1, 4095), fac = ({ "A", "H", "N" })[R(1, 3)],
				gld = R(0, 3) == 0 and "" or word(R, 1, 96), fl = R(0, 63), av = { R(0, 63), R(0, 63), R(0, 63) },
				dn = R(0, 16777215), dh = table.concat(digest), sections = {} }
			local s = data.sections
			if R(0, 3) > 0 then s.S = list(R(0, 64), function()
				return { r = word(R, 1, 24), n = R(0, 16777215), pp = R(0, BIG5), pv = R(0, BIG5) } end) end
			if s.S and #s.S > 0 then s.E = list(R(0, 40), function()
				return { s = R(1, #s.S), dy = R(0, 262143), pp = R(0, 16777215), pl = R(0, 4095), gmx = R(0, 4095), tl = R(0, 3) } end) end
			if R(0, 1) == 0 then s.K = list(R(0, 5), function() return { wk = R(0, 262143), pp = R(0, BIG5) } end) end
			if R(0, 1) == 0 then s.A = list(R(0, 10), function() return charKey(R) end) end
			if R(0, 1) == 0 then s.W = list(R(0, 10), function()
				return { k = word(R, 1, 64), t = R(0, 2000000000) * 34, w = charKey(R) } end) end
			return data
		end,
		ATT = function(R)
			return { t = R(NOW - 1920, NOW + 120), k = list(R(1, 3), function() return "enc:" .. R(1, 2000000000) end) }
		end,
		ATQ = function(R) return { who = charKey(R), t = R(0, 2000000000) * 34, k = word(R, 1, 64) } end,
		ATA = function(R) return { a = R(0, 1) } end,
	}
	local function asks(kind) return kind ~= "HEL" and kind ~= "ATT" end

	it("come back as they were written", function()
		for _, kind in ipairs(TYPES) do
			local R = generator(20270101)
			for i = 1, kind == "PRF" and 150 or 400 do
				local data, seq = MAKE[kind](R), asks(kind) and R(0, 4095) or 0
				local text, why, field = C().Encode(kind, seq, data)
				notNil(text, ("%s %d: %s %s"):format(kind, i, tostring(why), tostring(field)))
				local message, reason, where = C().Decode(text, NOW)
				notNil(message, ("%s %d: %s %s"):format(kind, i, tostring(reason), tostring(where)))
				deepEq(message, { ver = 1, type = kind, seq = seq, data = data }, kind .. " " .. i)
			end
		end
	end)

	-- Reads a hostile text. It must not raise; what it accepts must be a message we could have written ourselves, no
	-- longer than the text: nothing forbidden got through and nothing grew.
	local function hostile(text, note)
		local ok, message, why = pcall(C().Decode, text, NOW)
		truthy(ok, note .. ": " .. tostring(message))
		if not message then
			truthy(REASONS[why], note .. ": " .. tostring(why))
			return false
		end
		local again, reason, field = C().Encode(message.type, message.seq, message.data)
		notNil(again, ("%s: read but not written: %s %s"):format(note, tostring(reason), tostring(field)))
		truthy(#again <= #text, note .. ": it grew")
		deepEq(C().Decode(again, NOW), message, note)
		return true
	end

	local SPICE = { "0", "_", "|", "\0", "\n", "\127", "\128", "\255", "\195", "zz", "__", "S", "E", "W000", "Jaina-Stone" }
	local function spoiled(R, text)
		for _ = 1, R(1, 4) do
			local at, what = R(1, #text + 1), R(1, 6)
			if what == 1 then text = text:sub(1, at - 1) .. string.char(R(0, 255)) .. text:sub(at + 1)
			elseif what == 2 then text = text:sub(1, at - 1) .. SPICE[R(1, #SPICE)] .. text:sub(at)
			elseif what == 3 then text = text:sub(1, at - 1) .. text:sub(at + R(1, 9))
			elseif what == 4 then text = text:sub(1, at) .. text:sub(R(1, at))
			else   -- another digit in place of one: the message keeps its shape, so more of them are read
				local d = R(1, 64)
				text = text:sub(1, at - 1) .. ALPHABET:sub(d, d) .. text:sub(at + 1)
			end
		end
		return text
	end

	it("spoiled never raise an error and never let through what we would not write", function()
		for _, kind in ipairs(TYPES) do
			local R, read, times = generator(4020), 0, kind == "PRF" and 1500 or 2500
			for i = 1, times do
				local text = C().Encode(kind, asks(kind) and R(0, 4095) or 0, MAKE[kind](R))
				if kind == "PRF" then
					text = sealed(spoiled(R, text:sub(1, -7)))   -- past the checksum, which would stop nearly all of them
				else
					text = spoiled(R, text)
				end
				if hostile(text, ("%s %d"):format(kind, i)) then read = read + 1 end
			end
			truthy(read > 0 and read < times, kind .. ": some are read and some are not (" .. read .. ")")
		end
	end)

	it("made of random bytes never raise an error", function()
		local R = generator(777)
		for i = 1, 6000 do
			local out = {}
			for j = 1, R(0, 200) do
				local d = R(1, 64)
				out[j] = i % 2 == 0 and string.char(R(0, 255)) or ALPHABET:sub(d, d)
			end
			local text = table.concat(out)
			hostile(text, "bytes " .. i)
			local kind = TYPES[R(1, 6)]
			text = "1" .. kind .. text
			hostile(kind == "PRF" and sealed(text) or text, kind .. " bytes " .. i)
		end
	end)
end)

describe("the module", function()
	it("is loaded with the switches network and badges off, and needs nothing of the client", function()
		falsy(NS.Features.On("network"))
		falsy(NS.Features.On("badges"))
		eq(NS.modules.Codec, NS.Codec)
		bit, C_EncodingUtil, C_ChatInfo, GetServerTime = nil, nil, nil, nil
		for _, kind in ipairs(TYPES) do deepEq(C().Decode(encode(kind, SAMPLE[kind]()), NOW).data, SAMPLE[kind](), kind) end
	end)

	it("keeps nothing from one message to the next", function()
		local data = full()
		local before = copy(data)
		local text = encode("PRF", data)
		deepEq(data, before, "writing does not change what it is given")
		local one, two = C().Decode(text, NOW), C().Decode(text, NOW)
		ne(one.data, two.data)
		one.data.pts.VAN, one.data.sections.S[1].n = 0, 0
		deepEq(two.data, before)
	end)
end)
