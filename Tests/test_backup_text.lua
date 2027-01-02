-- The text of the export, Domain/Backup/Text.lua (plan E, SPEC-04 §10.9): what is written, what is read and every refusal. The
-- names of the cases are those of §10.9.11, T1 to T18. New in Azeroth Prestige.
local AT = 1798803600                -- the time of the examples of §10.9.3
local DAY = 86400
local HEX = "3f9a0c51d27be846"

local function X() return NS.BackupText end
local function copy(t) return NS.Values.Copy(t) end

local EXAMPLES = {
	A = '{"format":"AzerothPrestige","v":1,"addon":"0.3.1","at":1798803600,"data":{"charKey":"Thrall-Stone-Forever","compact":{},"createdAt":1798800000,"id":"3f9a0c51d27be846","ledger":{},"level":1,"oneTime":{},"peak":{"ADV":1,"ART":1,"DEL":1,"DIP":1,"GP":1,"MER":1,"PAT":1,"STE":1,"VAN":1},"points":{"ADV":0,"ART":0,"DEL":0,"DIP":0,"MER":0,"PAT":0,"STE":0,"VAN":0},"rv":1,"schema":2},"check":"a0cca449"}',
	B = '{"format":"AzerothPrestige","v":1,"addon":"0.3.1","at":1798803600,"data":{"charKey":"Niccolò-Stone-Forever","compact":{},"createdAt":1798800000,"id":"3f9a0c51d27be846","ledger":[{"c":{"gmx":30,"l":30,"pl":30},"id":"97c2094f691329c1","k":"q:812","pp":45,"r":"ADV_QUEST","rv":1,"t":1798801000,"tl":1},{"c":{"d":1,"g":5,"gmx":30,"l":30,"pl":30},"id":"52ee908649f32f40","k":"enc:1234","pp":30,"r":"DEL_BOSS","rv":1,"t":1798802000,"tl":3,"w":["Jaina-Mare-Forever"]}],"level":30,"oneTime":{"ADV_QUEST:q:812":1798801000},"peak":{"ADV":1,"ART":1,"DEL":1,"DIP":1,"GP":1,"MER":1,"PAT":1,"STE":1,"VAN":1},"played":183600,"points":{"ADV":45,"ART":0,"DEL":30,"DIP":0,"MER":0,"PAT":0,"STE":0,"VAN":0},"rv":1,"schema":2},"check":"e41d5ed9"}',
	C = [[{"format":"AzerothPrestige","v":1,"addon":"dev","at":1,"data":{"empty":{},"f":12.34,"list":[1,2],"neg":-0.5,"s":"a\u0020b\u007c\u0022\u005cè","sparse":{"1":true,"3":false}},"check":"8734e4b1"}]],
}

local function zeros(n, more)
	local out = {}
	for _, cat in ipairs(NS.Config.CATEGORIES) do out[cat] = n end
	if more then out[more] = n end
	return out
end

-- The character of example A, with `changes` on top.
local function hero(changes)
	local data = { charKey = "Thrall-Stone-Forever", compact = {}, createdAt = AT - 3600, id = HEX, ledger = {}, level = 1,
		oneTime = {}, peak = zeros(1, "GP"), points = zeros(0), rv = 1, schema = 2 }
	for k, v in pairs(changes or {}) do data[k] = v end
	return data
end

local function event(changes)
	local ev = { id = "97c2094f691329c1", t = AT - 2600, r = "ADV_QUEST", k = "q:812", c = { l = 30, pl = 30, gmx = 30 }, pp = 45,
		rv = 1, tl = 1 }
	for k, v in pairs(changes or {}) do ev[k] = v end
	return ev
end

local function exampleB()
	return hero({ charKey = "Niccolò-Stone-Forever", level = 30, played = 183600,
		ledger = { event(), { id = "52ee908649f32f40", t = AT - 1600, r = "DEL_BOSS", k = "enc:1234",
			c = { l = 30, d = 1, g = 5, pl = 30, gmx = 30 }, pp = 30, rv = 1, tl = 3, w = { "Jaina-Mare-Forever" } } },
		oneTime = { ["ADV_QUEST:q:812"] = AT - 2600 },
		points = (function() local p = zeros(0) p.ADV, p.DEL = 45, 30 return p end)() })
end

-- One of everything the text may hold.
local function veteran()
	local data = exampleB()
	data.joined = { "aa11", "bb22" }
	data.ledger[3] = event({ id = "a1", k = "q:813", pp = 0, why = "BOOST:G" })
	data.ledger[4] = event({ id = "a2", k = "q:814", pp = 22, tl = 2, c = { l = 12, pl = 30, gmx = 60, half = true, f = 0.1 } })
	data.ledger[5] = event({ id = "a3", k = "q:815", src = "BF", c = {} })
	data.ledger[6] = event({ id = "a4", k = nil, r = "VAN_HK", t = AT - 100, w = { "Zoë-Marè-Forever", "Bob-TestRealm" } })
	data.ledger[7] = { id = "a5", t = AT - 50, r = "ART_CRAFT" }
	data.compact = { ["DEL_BOSS:enc:5"] = { n = 3, pp = 90, pv = 30, t1 = 5, t2 = 600 }, ["VAN_HK:"] = { n = 1, pp = 1, t1 = 7, t2 = 7 } }
	data.oneTime["PAT_AREA:area:1 | \"x\"\\"] = 0
	data.peak.GP, data.peak.DEL = 104, 3
	return data
end

-- The text again with the check code that its content asks for.
local function seal(text)
	local body = text:gsub(',"check":"%x+"}$', "")
	local h = NS.Hash.Fast(body)
	return body .. (',"check":"%04x%04x"}'):format(math.floor(h / 65536), h % 65536)
end

local function write(data, at, addon) return X().Write(addon or "0.3.1", at or AT, data) end

local function env(changes)
	local out = { now = AT + 60, rv = NS.Ruleset.Current(), unpack = NS.Compat.Encoding.Unpack }
	for k, v in pairs(changes or {}) do out[k] = v end
	return out
end

local function open(text, changes) return X().Open(text, env(changes)) end

local function refused(text, code, what, changes)
	local out, why, about = open(text, changes)
	isNil(out, "it must be refused: " .. (what or code))
	eq(why, code, what)
	return about
end

-- The character in JSON where `old` is replaced by `new`, both as they are written, with the right check code.
local function swapped(json, old, new)
	local first, last = json:find(old, 1, true)
	truthy(first, "the case cannot find " .. old)
	return seal(json:sub(1, first - 1) .. new .. json:sub(last + 1))
end

describe("text: the examples of the specification", function()
	it("text: example A", function()
		eq(write(hero()), EXAMPLES.A)
		deepEq(open(EXAMPLES.A), { addon = "0.3.1", at = AT, data = hero() })
	end)

	it("text: example B", function()
		eq(write(exampleB()), EXAMPLES.B)
		deepEq(open(EXAMPLES.B).data, exampleB())
		refused((EXAMPLES.B:gsub('"pp":45', '"pp":46')), "CHANGED")
		refused(EXAMPLES.B:sub(1, -2), "CUT")
	end)

	it("text: example C", function()
		local data = { s = 'a b|"\\è', list = { 1, 2 }, sparse = { [1] = true, [3] = false }, empty = {}, f = 12.34, neg = -0.5 }
		eq(write(data, 1, "dev"), EXAMPLES.C)
		local all = X().Read(EXAMPLES.C)
		deepEq(all.data, data)
		eq(all.check, "8734e4b1")
	end)
end)

describe("text: writing", function()
	it("text: numbers", function()
		local written = { { 0.5, "0.5" }, { 0.1, "0.10000000000000001" }, { 1e-7, "9.9999999999999995e-8" }, { 2 ^ 40, "1099511627776" },
			{ -3, "-3" }, { 0, "0" }, { 1e300, "1.0000000000000001e300" }, { 2 ^ 31, "2147483648" } }
		for _, case in ipairs(written) do contains(write({ n = case[1] }), '"data":{"n":' .. case[2] .. "}") end
		for _, n in ipairs({ 0, 1, -1, 0.1, 0.5, 1 / 3, -2.5, 12.34, 1e-7, 1e-300, -1e-10, 1e300, 1e15, 2 ^ 31, 2 ^ 40, 2 ^ 53 - 1, 2 ^ 53,
			2 ^ 60, 1798803600, 123456.789 }) do
			eq(X().Read(write({ n = n })).data.n, n, tostring(n))
		end
	end)

	it("text: round trip", function()
		local data = veteran()
		local tidy = X().Tidy(copy(data), AT)
		deepEq(tidy, data, "nothing of it has to be put right")
		deepEq(open(write(tidy)).data, data)
	end)

	it("text: empty, sparse and number-keyed tables", function()
		local cases = { { {}, "{}" }, { { 1 }, "[1]" }, { { {}, { {} } }, "[{},[{}]]" }, { { [2] = 5 }, '{"2":5}' },
			{ { 1, 2, nil, 4 }, '{"1":1,"2":2,"4":4}' }, { { 1, 2, x = 3 }, '{"1":1,"2":2,"x":3}' }, { { 1, nil, 3, x = 2 }, '{"1":1,"3":3,"x":2}' },
			{ { [69] = 6, [7] = 1 }, '{"69":6,"7":1}' } }
		for _, case in ipairs(cases) do
			local text = write(case[1])
			contains(text, '"data":' .. case[2] .. ',"check"')
			deepEq(X().Read(text).data, case[1], case[2])
		end
	end)

	it("text: the same data give the same text", function()
		local a, b = {}, {}
		for i = 1, 400 do a["ADV_QUEST:q:" .. i] = i end
		for i = 400, 1, -1 do b["ADV_QUEST:q:" .. i] = i end
		local one, two = write(hero({ oneTime = a })), write(hero({ oneTime = b }))
		truthy(one == two)
		local last = ""
		for key in one:match('"oneTime":{(.-)}'):gmatch('"([^"]+)"') do
			truthy(last < key, last .. " before " .. key)
			last = key
		end
	end)

	it("text: keys in another order are read", function()
		local text = swapped(EXAMPLES.B, '"gmx":30,"l":30,"pl":30', '"pl":30,"gmx":30,"l":30')
		text = swapped(text, '"id":"3f9a0c51d27be846",', "")
		text = swapped(text, '"data":{', '"data":{"id":"3f9a0c51d27be846",')
		deepEq(open(text).data, exampleB())
	end)

	it("text: spaces and new lines added by mail", function()
		local at = EXAMPLES.B:find("ò", 1, true)
		for _, text in ipairs({
			"  \r\n" .. EXAMPLES.B .. "\n\n\t ",
			(EXAMPLES.B:gsub(("."):rep(70), "%0\r\n")),
			EXAMPLES.B:sub(1, at + 1) .. " \n" .. EXAMPLES.B:sub(at + 2),
			EXAMPLES.B:sub(1, at - 1) .. "\t" .. EXAMPLES.B:sub(at),
		}) do
			deepEq(open(text).data, exampleB())
		end
		local packed = X().Pack(EXAMPLES.B .. (" "):rep(30000), NS.Compat.Encoding.Pack)
		eq(select(2, open(packed)), "CUT", "blanks inside the compressed form are not ours")
	end)
end)

describe("text: what goes out", function()
	it("text: simulated events, their points and their keys stay out", function()
		NS.Ledger:Record("ADV_QUEST", "q:812", { l = 60 })
		NS.Ledger:Record("PAT_FLIGHT", "node:5", nil, { src = "SIM" })
		NS.Ledger:Record("PAT_AREA", "area:9", nil, { src = "SIM" })
		local db = NS.Config:Char()
		truthy(db.points.PAT > 0)
		truthy(db.oneTime["PAT_FLIGHT:node:5"])
		local data = X().Tidy(X().Take(db, NS.Ledger:Summary(), 60), GetServerTime())
		eq(#data.ledger, 1)
		eq(data.ledger[1].k, "q:812")
		eq(data.points.PAT, 0)
		eq(data.points.ADV, db.points.ADV)
		eq(data.peak.PAT, 1)
		local keys = {}
		for key in pairs(data.oneTime) do keys[#keys + 1] = key end
		deepEq(keys, { "ADV_QUEST:q:812" })
		eq(#db.ledger, 3, "the saved data is as it was")
		falsy(write(data):find("SIM", 1, true))
	end)

	-- Every field saved for a character: whoever adds one says here whether it goes out (§10.9.2).
	local OUT = { schema = true, charKey = true, id = true, played = true, createdAt = true, rv = true, points = true, peak = true,
		ledger = true, compact = true, oneTime = true, joined = true }
	local STAYS = { "guid", "settings", "former", "bad", "dev", "boost", "trackers", "celebrationQueue", "witness", "witnessLog",
		"profileVersion", "profileHash", "imported", "before", "unknownField" }

	it("text: nothing that is left out is in the text", function()
		local stays = {}
		for _, name in ipairs(STAYS) do stays[name] = true end
		for path in pairs(NS.Config.rules) do
			local name = path:match("^char%.(%w+)")
			if name then truthy(OUT[name] or stays[name], "char." .. name .. ": does it go out?") end
		end
		local db = veteran()
		for i, name in ipairs(STAYS) do
			db[name] = { ["LEFTOUT" .. i] = "LEFTOUT", list = { "LEFTOUT", { LEFTOUT = 777000777 + i } } }
		end
		db.ledger[1].extra, db.ledger[1].c.deep = "LEFTOUT", { "LEFTOUT" }
		db.compact["DEL_BOSS:enc:5"].extra = "LEFTOUT"
		db.points.LEFTOUT, db.peak.LEFTOUT = 777000777, 50
		local data = X().Tidy(X().Take(db, db, 30), AT)
		local text = write(data)
		falsy(text:find("LEFTOUT", 1, true))
		falsy(text:find("777000", 1, true))
		local names = {}
		for name in pairs(data) do names[#names + 1] = name end
		table.sort(names)
		eq(table.concat(names, " "), "charKey compact createdAt id joined ledger level oneTime peak played points rv schema")
		for _, name in ipairs(STAYS) do falsy(text:find('"' .. name .. '"', 1, true), name) end
	end)

	it("text: what the saved data may hold and the text may not is put right", function()
		local db = hero({ createdAt = AT + 500, played = 12.7, joined = { "aa", "not an id", 5 } })
		for i = 1, 25 do db.joined[#db.joined + 1] = ("%02x"):format(i) end
		db.ledger = { event({ id = "a", src = "XX" }), event({ id = "b", c = { l = 1, t = {}, [5] = 1, ["12"] = 2, n = 1 / 0 } }), { id = "c" },
			event({ id = "d", w = { "A-TestRealm", 7, "nobody", "B-TestRealm", "C-TestRealm", "D-TestRealm", "E-TestRealm", "F-TestRealm" } }) }
		db.compact = { ["A:1"] = { n = 1, pp = 2.5, pv = -1 }, ["A:2"] = { n = 1, pp = 1, t2 = 9 }, ["A:3"] = { n = 1, pp = 1, t1 = 9, t2 = 4 },
			nokey = { n = 1, pp = 1 }, ["A:4"] = 5, [("x"):rep(200) .. ":1"] = { n = 1, pp = 1 } }
		db.oneTime = { ["A:1"] = -5, nokey = 1, ["A:2"] = 1.5 }
		local data = X().Tidy(X().Take(db, db, 1), AT)
		eq(data.createdAt, AT)
		eq(data.played, 12)
		eq(#data.joined, 20)
		eq(data.joined[20], "19", "the last ones")
		eq(#data.ledger, 3)
		isNil(data.ledger[1].src)
		deepEq(data.ledger[2].c, { l = 1 })
		deepEq(data.ledger[3].w, { "A-TestRealm", "B-TestRealm", "C-TestRealm", "D-TestRealm", "E-TestRealm" })
		deepEq(data.compact, { ["A:1"] = { n = 1, pp = 2, pv = 0, t1 = 0, t2 = 0 }, ["A:2"] = { n = 1, pp = 1, t1 = 9, t2 = 9 },
			["A:3"] = { n = 1, pp = 1, t1 = 4, t2 = 9 } })
		deepEq(data.oneTime, { ["A:1"] = 0, ["A:2"] = 1 })
		deepEq(open(write(data)).data, data, "and can be read")
		db.played, db.joined = "x", nil
		isNil(X().Tidy(copy(db), AT).played)
		db.id = nil
		local none, wrong = X().Tidy(copy(db), AT)
		isNil(none)
		contains(wrong, "id")
	end)

	it("text: plain up to 30,000 bytes, compressed above", function()
		local data = hero({ oneTime = { ["A:"] = 1 } })
		local function sized(n)      -- the same character in exactly n bytes: each key adds its length and 7 more
			data.oneTime = {}
			local i = 0
			while i < 1000 do
				local left = n - #write(data)
				if left == 0 then return write(data) end
				i = i + 1
				local long = math.min(left, 120)
				if left > 120 and left < 140 then long = 60 end
				local first = next(data.oneTime) == nil and 0 or 1
				data.oneTime[("A:%04d"):format(i) .. ("x"):rep(long - 4 - 6 - first)] = 1
			end
			error("no such length")
		end
		local pack = NS.Compat.Encoding.Pack
		local at, above = sized(30000), nil
		eq(#at, 30000)
		eq(X().Pack(at, pack), at)
		local same = copy(data)
		deepEq(open(at).data, same)
		above = sized(30001)
		local packed = X().Pack(above, pack)
		eq(packed:sub(1, 5), "AZP1:")
		truthy(#packed < 30001)
		falsy(packed:sub(6):find("[^%w+/=]"))
		deepEq(open(packed).data, data)
		deepEq(open(packed), open(above), "the two forms give the same data")
		deepEq(open((packed:gsub(("."):rep(64), "%0\n"))).data, data, "with new lines too")
	end)
end)

describe("text: refusals", function()
	it("refused: EMPTY", function()
		for _, text in ipairs({ "", " ", "\r\n\t  \n" }) do refused(text, "EMPTY") end
		refused(nil, "EMPTY", "nothing")
		refused(5, "EMPTY", "not a text")
	end)

	it("refused: TOO_LONG", function()
		refused(EXAMPLES.A .. ("x"):rep(1048576 - #EXAMPLES.A + 1), "TOO_LONG")
		refused(EXAMPLES.A .. ("x"):rep(1048576 - #EXAMPLES.A), "CUT", "at the limit")
		local bomb = NS.Compat.Encoding.Pack(("x"):rep(4194305))
		truthy(#bomb < 10000, "it was short when pasted")
		refused("AZP1:" .. bomb, "TOO_LONG")
		refused("AZP1:" .. NS.Compat.Encoding.Pack(("x"):rep(4194304)), "NOT_OURS", "at the limit")
	end)

	it("refused: NOT_OURS", function()
		for _, text in ipairs({ "hello", "{}", "[]", '{"a":1}', "null", '{"format":"Other","v":1}', '{"v":1,"format":"AzerothPrestige"}',
			'{"format":"AzerothPrestige","v":"1"}', '{"format":"AzerothPrestige","v":', '{"format":"AzerothPrestige","v":-1,', "AZP:abc", "AZPx:abc", "AZP1",
			"!WA:2!abcdef", "AZP-CONTENT 1 zones", '{"format":"AzerothPrestige","v":0,"addon":', "AZP0:abcd", "\0\0\0", ("("):rep(5000) }) do
			refused(text, "NOT_OURS", text:sub(1, 40))
		end
		refused("AZP1:" .. NS.Compat.Encoding.Pack('{"another":"json"}'), "NOT_OURS", "compressed")
	end)

	it("refused: NEWER_TEXT by format", function()
		refused(seal((EXAMPLES.A:gsub('"v":1', '"v":2'))), "NEWER_TEXT")
		refused('{"format":"AzerothPrestige","v":' .. ("9"):rep(400), "NEWER_TEXT")
	end)

	it("refused: NEWER_TEXT by prefix", function()
		refused("AZP2:whatever it is", "NEWER_TEXT")
		refused("AZP" .. ("9"):rep(400) .. ":", "NEWER_TEXT")
		refused("AZP1:" .. NS.Compat.Encoding.Pack((EXAMPLES.A:gsub('"v":1', '"v":2'))), "NEWER_TEXT", "inside")
	end)

	it("refused: NEWER_TEXT by schema", function()
		refused(swapped(EXAMPLES.A, '"schema":2', '"schema":3'), "NEWER_TEXT")
		refused(swapped(swapped(EXAMPLES.A, '"schema":2', '"schema":3'), '"level":1', '"level":"one"'), "NEWER_TEXT",
			"a field that a newer schema changed")
	end)

	it("refused: NEWER_TEXT by ruleset", function()
		refused(swapped(EXAMPLES.A, '"rv":1', '"rv":' .. NS.Ruleset.Current() + 1), "NEWER_TEXT")
		notNil(open(EXAMPLES.A, { rv = 7 }), "a lower one is counted with its own rules")
	end)

	it("refused: newer format wins over a wrong check code", function()
		refused((EXAMPLES.A:gsub('"v":1', '"v":2')), "NEWER_TEXT")
		refused('{"format":"AzerothPrestige","v":2,"sum":', "NEWER_TEXT", "another envelope")
	end)

	it("refused: NO_TOOLS", function()
		local packed = X().Pack(EXAMPLES.B .. ("x"):rep(30000), NS.Compat.Encoding.Pack)
		C_EncodingUtil = nil
		refused(packed, "NO_TOOLS")
		notNil(open(EXAMPLES.B), "a plain text needs none")
	end)

	it("refused: CUT at every length", function()
		for n = 1, #EXAMPLES.B - 1 do
			local ok, out, why = pcall(open, EXAMPLES.B:sub(1, n))
			truthy(ok, "it raised at " .. n .. ": " .. tostring(out))
			isNil(out, "cut at " .. n)
			eq(why, n <= #'{"format":"AzerothPrestige","v":' and "NOT_OURS" or "CUT", "cut at " .. n)
		end
	end)

	it("refused: CUT, compressed", function()
		local data = hero()
		for i = 1, 2000 do data.oneTime["ADV_QUEST:q:" .. i * 7] = AT - i end
		local packed = X().Pack(write(data), NS.Compat.Encoding.Pack)
		eq(packed:sub(1, 5), "AZP1:")
		notNil(open(packed))
		for n = 5, #packed - 1, 97 do refused(packed:sub(1, n), "CUT", "cut at " .. n) end
		refused("AZP1:####", "CUT")
		refused("AZP1:" .. C_EncodingUtil.EncodeBase64("not a deflate at all"), "CUT")
		refused(packed, "CUT", "a part came out", { unpack = function() return write(data):sub(1, 9000) end })
	end)

	it("refused: CHANGED", function()
		for _, case in ipairs({ { '"level":30', '"level":31' }, { "Jaina", "Jaima" }, { "183600", "186300" }, { "e41d5ed9", "e41d5ed8" },
			{ "e41d5ed9", "E41D5ED9" } }) do
			local first, last = EXAMPLES.B:find(case[1], 1, true)
			refused(EXAMPLES.B:sub(1, first - 1) .. case[2] .. EXAMPLES.B:sub(last + 1), "CHANGED", case[2])
		end
	end)
end)

describe("text: refused, DAMAGED", function()
	it("refused: DAMAGED, every field that is needed taken away", function()
		for _, name in ipairs({ "charKey", "compact", "createdAt", "id", "ledger", "level", "oneTime", "peak", "points", "rv", "schema" }) do
			local data = exampleB()
			data[name] = nil
			contains(refused(write(data), "DAMAGED", name), name)
		end
		for _, name in ipairs({ "addon", "at", "data" }) do
			local all = { addon = '"addon":"0.3.1",', at = '"at":1798803600,' }
			local text = all[name] and swapped(EXAMPLES.B, all[name], "") or seal(EXAMPLES.B:gsub('"data":', '"date":'))
			eq(refused(text, "DAMAGED", name), name)
		end
		for _, cat in ipairs(NS.Config.CATEGORIES) do
			for _, name in ipairs({ "points", "peak" }) do
				local data = exampleB()
				data[name][cat] = nil
				eq(refused(write(data), "DAMAGED", name .. cat), name .. ", " .. cat)
			end
		end
	end)

	it("refused: DAMAGED, every field of another type", function()
		for name in pairs(veteran()) do
			for _, value in ipairs({ true, "text, of no form", -1, 0.5, { { {} } } }) do
				local data = veteran()
				data[name] = value
				contains(refused(write(data), "DAMAGED", name .. " = " .. tostring(value)), name)
			end
		end
		for name, old in pairs({ addon = '"0.3.1"', at = "1798803600" }) do
			for _, new in ipairs({ "true", "{}", name == "at" and '"5"' or "5", name == "at" and "-1" or '"' .. ("x"):rep(33) .. '"' }) do
				eq(refused(swapped(EXAMPLES.B, '"' .. name .. '":' .. old, '"' .. name .. '":' .. new), "DAMAGED", new), name)
			end
		end
	end)

	-- Each of these has one thing wrong in a character that is right.
	local function wrong(name, change)
		local data = veteran()
		change(data)
		local text = write(data)
		contains(refused(text, "DAMAGED", name), name:match("^%w+"))
	end

	it("refused: DAMAGED, beyond the limits", function()
		wrong("id", function(d) d.id = ("a"):rep(33) end)
		wrong("id", function(d) d.id = "" end)
		wrong("joined", function(d) for i = 1, 21 do d.joined[i] = "ab" end end)
		wrong("joined", function(d) d.joined[2] = "not hex" end)
		wrong("joined", function(d) d.joined = { a = "ab" } end)
		wrong("charKey", function(d) d.charKey = "Nobody" end)
		wrong("charKey", function(d) d.charKey = "|cffff0000A-TestRealm" end)
		wrong("level", function(d) d.level = 0 end)
		wrong("createdAt", function(d) d.createdAt = AT + 1 end)
		wrong("rv", function(d) d.rv = 0 end)
		wrong("schema", function(d) d.schema = 1 end)
		wrong("peak, GP", function(d) d.peak.GP = 105 end)
		wrong("peak, GP", function(d) d.peak.GP = nil end)
		wrong("peak, VAN", function(d) d.peak.VAN = 0 end)
		wrong("points, VAN", function(d) d.points.VAN = 0.5 end)
		wrong("compact", function(d) d.compact["A:1"] = { n = 1, pp = 1, t1 = 2, t2 = 1 } end)
		wrong("compact", function(d) d.compact["A:1"] = { n = 1, pp = 1, t2 = 1 } end)
		wrong("compact", function(d) d.compact["A:1"] = { n = 1, pp = 1.5, t1 = 1, t2 = 1 } end)
		wrong("compact", function(d) d.compact["A:1"] = { n = 1, pp = 1, pv = -1, t1 = 1, t2 = 1 } end)
		wrong("compact", function(d) d.compact["A:1"] = 5 end)
		wrong("compact", function(d) d.compact.nokey = { n = 1, pp = 1, t1 = 1, t2 = 1 } end)
		wrong("oneTime", function(d) d.oneTime["A:1"] = -1 end)
		wrong("oneTime", function(d) d.oneTime[("x"):rep(128) .. ":1"] = 1 end)
		wrong("oneTime", function(d) d.oneTime = { 1, 2 } end)
	end)

	it("refused: DAMAGED, an event", function()
		for what, change in pairs({
			["no id"] = { "id" }, ["no rule"] = { "r" }, ["no time"] = { "t" },
			["points below zero"] = { "pp", -1 }, ["trust level 4"] = { "tl", 4 }, ["ruleset 0"] = { "rv", 0 },
			["an unknown source"] = { "src", "XX" }, ["a simulated one"] = { "src", "SIM" }, ["a deep context"] = { "c", { l = { 1 } } },
			["a context that is a list"] = { "c", { 1, 2 } }, ["six witnesses"] = { "w", { "A-B", "B-B", "C-B", "D-B", "E-B", "F-B" } },
			["a witness that is no key"] = { "w", { "nobody" } }, ["witnesses by name"] = { "w", { a = "A-B" } },
			["a long key"] = { "k", ("k"):rep(65) },
		}) do
			local data = exampleB()
			data.ledger[2][change[1]] = change[2]
			eq(refused(write(data), "DAMAGED", what), "ledger, event 2")
		end
		local data = exampleB()
		data.ledger = { [2] = event() }
		eq(refused(write(data), "DAMAGED"), "ledger, not a list")
		data.ledger = { true }
		eq(refused(write(data), "DAMAGED"), "ledger, event 1")
	end)

	it("refused: DAMAGED, a time in the future", function()
		notNil(open(EXAMPLES.A, { now = AT - DAY }), "a day of two clocks")
		eq(refused(EXAMPLES.A, "DAMAGED", nil, { now = AT - DAY - 1 }), "at")
	end)

	-- `json` in the place of the level, in a text whose check code is right.
	local function inside(json) return swapped(EXAMPLES.A, '"level":1', '"level":1,"z":' .. json) end

	it("refused: DAMAGED, what is not the JSON that we write", function()
		for _, json in ipairs({ "null", "nul", "tru", "True", "undefined", "01", "-", "+1", ".5", "1.", "1e", "0x10", "1e999", "-1e999", "NaN", "1E5",
			("1"):rep(33), "'a'", '"a', '"\\n"', '"\\u0041"', '"\\u00C9"', '"\\u007C"', '"\\u20ac"', '"\\"', '"a|b"', '"\1"', "{", "[", "[1", "[1,", "[1,]", "[,1]",
			"{1:2}", '{"a"}', '{"a":}', '{"a":1,}', '{"a":1,"a":2}', '{"5":1,"5":2}', '{"05":1}', '{a:1}', '{"a":1]', "[1}", "1,1", "{}{}", "]", "", "//", "1;" }) do
			eq(refused(inside(json), "DAMAGED", json), "the JSON", json)
		end
		notNil(open(inside('[1,-2.5e-7,1.5e300,"\\u0020\\u007c",true,false,{"5":1},[],{}]')), "and what we write passes")
		eq(refused(swapped(EXAMPLES.A, '"level":1', '"level":1,"level":1'), "DAMAGED"), "the JSON", "a key twice")
		eq(refused(seal(EXAMPLES.A:sub(1, -2) .. '}{"a":1'), "DAMAGED"), "the JSON", "after the end")
		eq(refused(seal(EXAMPLES.A .. "}"), "DAMAGED"), "the JSON", "two check codes")
	end)

	it("refused: DAMAGED, 9 levels", function()
		-- the envelope and `data` are the first two
		notNil(open(inside(("["):rep(6) .. "1" .. ("]"):rep(6))))
		refused(inside(("["):rep(7) .. "1" .. ("]"):rep(7)), "DAMAGED")
		refused(inside(('{"a":'):rep(7) .. "1" .. ("}"):rep(7)), "DAMAGED")
		refused(inside(("["):rep(200000)), "DAMAGED", "200 000 brackets")
		refused(inside(('{"a":'):rep(100000)), "DAMAGED", "100 000 tables")
	end)

	it("no text made of pieces of a good one raises", function()
		local seed = 11
		local function random(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n + 1 end
		local good = write(veteran())
		for i = 1, 400 do
			local a, b, c = random(#good), random(#good), random(60)
			local text = good:sub(1, a) .. good:sub(b, b + c) .. good:sub(a + random(30))
			for _, case in ipairs({ text, seal(text .. ',"check":"00000000"}'), seal(text) }) do
				local ok, out, why = pcall(open, case)
				truthy(ok, tostring(out))
				truthy(out ~= nil or type(why) == "string", "an answer, " .. i)
			end
		end
	end)
end)

describe("text: other versions", function()
	it("unknown fields are dropped", function()
		local data = exampleB()
		data.future, data.guid, data.settings = { 1, 2 }, "Player-1-1", { theme = "aurora" }
		data.ledger[1].future, data.compact["A:1"] = 5, { n = 1, pp = 1, t1 = 1, t2 = 1, future = true }
		data.points.NEW, data.peak.NEW = 5, 5
		local want = exampleB()
		want.compact["A:1"] = { n = 1, pp = 1, t1 = 1, t2 = 1 }
		deepEq(open(write(data)).data, want)
		deepEq(open(swapped(EXAMPLES.A, '"data":', '"more":[1],"data":')).data, hero(), "in the envelope too")
	end)

	it("an older schema is migrated on the copy", function()
		local Config = NS.Config
		local was, ran = Config.SCHEMA, 0
		Config.SCHEMA = 3
		Config.migrations.char[3] = function(db)
			ran = ran + 1
			db.points.VAN, db.oneTime, db.once = db.points.VAN + 5, db.once, nil
		end
		local text = swapped(EXAMPLES.B, '"oneTime"', '"once"')
		local data = open(text).data
		eq(ran, 1)
		eq(data.schema, 3)
		eq(data.points.VAN, 5)
		deepEq(data.oneTime, { ["ADV_QUEST:q:812"] = AT - 2600 }, "the fields are looked at after it")
		eq(NS.Config:Char().points.VAN, 0, "the saved data is not touched")
		Config.migrations.char[3] = function() error("broken") end
		eq(refused(text, "DAMAGED"), "the migration")
		Config.migrations.char[3] = nil
		eq(refused(text, "DAMAGED"), "the migration")
		Config.SCHEMA = was
	end)
end)

describe("text: in pieces", function()
	it("writing and opening give way often, and the result is the same", function()
		local data = veteran()
		for i = 1, 3000 do
			data.oneTime["ADV_QUEST:q:" .. i * 13 % 9001] = AT - i
			data.ledger[#data.ledger + 1] = event({ id = "x" .. i, k = "q:" .. i })
		end
		local whole = write(X().Tidy(copy(data), AT))
		local made, pauses = nil, 0
		local co = coroutine.create(function()
			local tidy = X().Tidy(copy(data), AT, coroutine.yield)
			local json = X().Write("0.3.1", AT, tidy, coroutine.yield)
			made = { json = json, out = X().Open(json, env(), coroutine.yield) }
		end)
		while coroutine.status(co) ~= "dead" do
			local ok, err = coroutine.resume(co)
			truthy(ok, tostring(err))
			pauses = pauses + 1
		end
		eq(made.json, whole)
		deepEq(made.out.data, data)
		truthy(pauses > 1000, "only " .. pauses .. " pieces")
	end)
end)
