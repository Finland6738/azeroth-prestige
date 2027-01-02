-- What ns.Sync is from outside, written down before the file was cut in parts (step S.8, docs/roadmap/S-code-structure.md), and
-- what only many players show: how many of them are remembered, and which of the two counts of the 50 pieces holds what.
local NOW, DAY = 1798761600, 86400   -- 2027-01-01 00:00 UTC
local PREFIX = "AZPRES"

local FUNCTIONS = "Asking DebugLines Start Stats Want"
local RATES = { BUILD = 60, FIRST = { 10, 40 }, EVERY = 15, JITTER = 0.2, LOW = 2, PROMOTION = 5, GROUP = { 3, 10 }, AGAIN = 60,
	RETRY = 5, RETRY_MOST = 300, ASK = 2, OPEN = 15, WAIT = { 30, 120 }, SILENT = 600, SECOND = { 30, 90 }, HEARD = 4 / 3,
	ANSWER = { 30, 120 }, KEPT = 200, PIECES = 50, PIECES_IN = 60, CONFIRM = 30, CONFIRM_IN = 60 }

local function config(M)
	M.features = { network = true, delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false, ui = false,
		celebrations = false }
	M.SetServerTime(NOW)
	M.player.realm, M.player.surname = "", "Ashgrove"
end

local function now() return GetServerTime() end
local function name(i) return ("P%s-Stormrage"):format(string.char(97 + math.floor(i / 26), 97 + i % 26)) end
local function each(value, global)
	local t = {}
	for _, cat in ipairs(NS.Ladder.CATEGORIES) do t[cat] = value end
	if global then t.GP = value end
	return t
end
local function sent(kind)
	local out = {}
	for _, e in ipairs(Mock.chat.SentWithPrefix(PREFIX)) do
		if e.message:find("^1" .. kind) or e.message:find("^.1" .. kind) then out[#out + 1] = e end
	end
	return out
end
local function sentTo(sender, kind)
	local n = 0
	for _, e in ipairs(sent(kind)) do if e.target == sender then n = n + 1 end end
	return n
end
local function hear(sender, hash)
	truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("HEL", 0, { v = math.floor((now() - 1767225600) / 60), rv = 1, gp = 0,
		peak = each(1, true), fc = 0, vr = 0, h = hash, fl = 2, av = { 0, 4, 0 } })), "GUILD", sender))
end
local function asks(sender, want, seq)
	truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("PRQ", seq or 1, { want = want })), "WHISPER", sender))
end
local function answer(sender)
	local list = sent("PRQ")
	local last = list[#list]
	eq(last.target, sender)
	local data = { key = sender .. "-Forever", v = math.floor((now() - 1767225600) / 60), rv = 1, cr = now(), pts = each(0),
		peak = each(1, true), gp = 0, fc = 0, vr = 0, vrc = each(0), cls = 8, race = 1, lvl = 10, fac = "A", gld = "", fl = 2,
		av = { 0, 4, 0 }, dn = 0, dh = "0123456789abcdef", sections = {} }
	truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("PRF", NS.Codec.Decode(last.message, now()).seq, data)), "WHISPER", sender))
end

-- The table that a local of Network/Sync holds now: what is remembered of the others has no name outside. The functions are
-- followed from those that `ns` and the handlers of the Router have.
local function inside(wanted)
	local debug = getfenv(T.fail).debug
	local seen, found = {}, nil
	local function visit(value)
		if seen[value] or found then return end
		if type(value) == "table" then
			seen[value] = true
			for _, v in pairs(value) do if type(v) == "table" or type(v) == "function" then visit(v) end end
		elseif type(value) == "function" then
			seen[value] = true
			if not debug.getinfo(value, "S").source:find("AzerothPrestige/", 1, true) then return end
			for i = 1, 255 do
				local local_, v = debug.getupvalue(value, i)
				if not local_ then return end
				if local_ == wanted and debug.getinfo(value, "S").source:find("Network/Sync", 1, true) then
					found = function() return select(2, debug.getupvalue(value, i)) end
					return
				end
				if type(v) == "table" or type(v) == "function" then visit(v) end
			end
		end
	end
	visit(NS.Sync)
	visit(NS.Router)
	return assert(found, "no local " .. wanted .. " in Network/Sync")
end
local function size(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

describe("the shape of the questions (S.8)", function()
	before_boot(config)

	it("has the same functions and the same rates, and nothing else", function()
		local names = {}
		for key, value in pairs(NS.Sync) do
			if type(value) == "function" then names[#names + 1] = key else eq(key, "RATES") end
		end
		table.sort(names)
		eq(table.concat(names, " "), FUNCTIONS)
		deepEq(NS.Sync.RATES, RATES)
		eq(NS.modules.Sync, NS.Sync)
		local stats = {}
		for key in pairs(NS.Sync.Stats()) do stats[#stats + 1] = key end
		table.sort(stats)
		eq(table.concat(stats, " "), "answers asked beacons built confirmed failed ignored open sent wanted")
	end)
end)

describe("many players (S.8)", function()
	before_boot(config)

	it("OPEN: fifteen questions at once, however many profiles are opened while nobody answers", function()
		Mock.Advance(60)
		for i = 1, 20 do hear(name(i), i) end
		for i = 1, 20 do truthy(NS.Sync:Want(name(i) .. "-Forever", 2)) end
		Mock.Advance(60)
		deepEq({ NS.Sync.Stats().open, NS.Sync.Stats().wanted, #sent("PRQ") }, { 15, 5, 15 })
		Mock.Advance(62)
		deepEq({ NS.Sync.Stats().open, NS.Sync.Stats().wanted }, { 15, 4 }, "the first one is over, and the next leaves")
	end)

	it("KEPT: of those we asked 200 are remembered, then those that can be asked again are forgotten", function()
		Mock.Advance(60)
		local rest, most = inside("rest"), 0
		for i = 1, 230 do
			hear(name(i), i)
			truthy(NS.Sync:Want(name(i) .. "-Forever", 1))
			answer(name(i))
			most = math.max(most, size(rest()))
			if i == 200 then eq(size(rest()), 200, "nobody is forgotten before") end
			if i == 201 then truthy(size(rest()) < 20, "only the last thirty seconds are left") end
			Mock.Advance(2.5)
		end
		eq(most, 200)
	end)

	it("KEPT: and of those we answered, whose last whole is two minutes old", function()
		Mock.Advance(60)
		local answered, most = inside("answered"), 0
		for i = 1, 230 do
			asks(name(i), 1)
			Mock.Advance(2)
			most = math.max(most, size(answered()))
			if i == 200 then eq(size(answered()), 200) end
			if i == 201 then
				local n = size(answered())
				truthy(n >= 58 and n <= 62, n .. ": those of the last two minutes")
			end
		end
		eq(most, 200)
		eq(#sent("PRF"), 230)
	end)

	it("the 50 pieces, when a question comes: who asks then is not remembered, and is answered when there is room", function()
		Mock.Advance(60)
		for i = 1, 50 do asks(name(i), 1, i) end
		Mock.Advance(1)
		eq(NS.Sync.Stats().sent, 50)
		local answered, built = inside("answered"), NS.Sync.Stats().built
		for i = 51, 90 do asks(name(i), 2, i) end
		eq(NS.Sync.Stats().ignored.MANY, 40)
		eq(size(answered()), 50)
		Mock.Advance(58)
		asks(name(51), 2, 7)
		eq(NS.Sync.Stats().ignored.MANY, 41, "59 s after")
		Mock.Advance(1.5)
		asks(name(51), 2, 8)
		Mock.Advance(20)
		eq(sentTo(name(51), "PRF"), 1, "a minute after")
		isNil(NS.Sync.Stats().ignored.OFTEN)
		eq(NS.Sync.Stats().built, built + 1)
	end)

	it("the 50 pieces, when a question comes: those that wait for the profile count too", function()
		Mock.Advance(60)
		local answered = inside("answered")
		for i = 1, 60 do asks(name(i), 1, i) end   -- all before the profile is there
		eq(size(answered()), 50)
		eq(NS.Sync.Stats().ignored.MANY, 10)
		Mock.Advance(1)
		eq(NS.Sync.Stats().sent, 50)
	end)

	it("the 50 pieces, when an answer leaves: a whole that does not fit in what is left stays here", function()
		for _, id in ipairs(NS.Ruleset.RuleIds(1)) do
			for i = 1, 3 do NS.Ledger:Record(id, "x:" .. i, NS.Config.Copy(NS.Ruleset.Rule(1, id).sample or {})) end
		end
		Mock.Advance(60)
		local function pieces()
			local n = 0
			for _, e in ipairs(Mock.chat.SentWithPrefix(PREFIX)) do if e.chatType == "WHISPER" then n = n + 1 end end
			return n
		end
		asks(name(1), 2)
		Mock.Advance(20)
		local whole = pieces()
		truthy(whole > 5 and whole < 40, whole)
		for i = 2, 50 - whole do asks(name(i), 1, i) end   -- one place is left: the question is taken, the whole is not sent
		Mock.Advance(1)
		local before = NS.Sync.Stats().sent
		asks(name(60), 2)
		Mock.Advance(1)
		eq(NS.Sync.Stats().sent, before)
		deepEq(NS.Sync.Stats().ignored, { MANY = 1 })
		asks(name(61), 1)
		Mock.Advance(20)
		eq(NS.Sync.Stats().sent, before + 1, "a head fits")
		eq(pieces(), 50)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- What the tests of the questions did not see
---------------------------------------------------------------------------------------------------------------------
describe("what is told of this player (S.8)", function()
	before_boot(config)

	local function told(sender, want)
		asks(sender, want)
		Mock.Advance(10)
		local text = {}
		for _, e in ipairs(Mock.chat.SentWithPrefix(PREFIX)) do
			if e.target == sender then text[#text + 1] = e.message:gsub("^%c", "") end
		end
		return table.concat(text)
	end

	it("of the other characters only those the player publishes, when nothing else would leave them out", function()
		local chars, mine = AzerothPrestigeDB.myChars, NS.Config.myKey
		for name_, publicAlt in pairs({ Aalta = true, Bhidden = false, Cformer = true, Dalta = true }) do
			chars[name_ .. "-Ashgrove-Forever"] = { firstSeen = 1, lastSeen = 1, publicAlt = publicAlt,
				renamedTo = name_ == "Cformer" and mine or nil }
		end
		chars["Eunset-Ashgrove-Forever"] = { firstSeen = 1, lastSeen = 1 }
		chars[mine].publicAlt = true
		Mock.Advance(60)
		local text = told(name(1), 2)
		for word, is in pairs({ Aalta = true, Dalta = true, Bhidden = false, Cformer = false, Eunset = false }) do
			eq(text:find(word, 1, true) ~= nil, is, word)
		end
	end)

	it("BUILD: a profile is used for a minute, not a second less or more", function()
		Mock.Advance(300)
		asks(name(1), 1)
		Mock.Advance(0.1)
		local built = NS.Sync.Stats().built
		-- a new one now, whose moment is known
		NS.Config:Set("account.settings.net.detail", false)
		asks(name(2), 1)
		Mock.Advance(0.1)
		eq(NS.Sync.Stats().built, built + 1)
		Mock.Advance(59.8)
		asks(name(3), 1)
		Mock.Advance(0.05)
		eq(NS.Sync.Stats().built, built + 1)
		Mock.Advance(0.1)
		asks(name(4), 1)
		Mock.Advance(0.05)
		eq(NS.Sync.Stats().built, built + 2)
	end)
end)

describe("what the parts tell one another (S.8)", function()
	before_boot(config)

	it("a question that is not needed any more when its turn comes ends all the same: UNSENT", function()
		Mock.Advance(60)
		local ends = {}
		NS.Bus:On("PROFILE_QUESTION_ENDED", function(key, why) ends[#ends + 1] = key .. " " .. tostring(why) end)
		for i = 1, 2 do hear(name(i), i) end
		for i = 1, 2 do truthy(NS.Sync:Want(name(i) .. "-Forever", 1)) end
		local real = NS.ProfileStore.State
		NS.ProfileStore.State = function() return false, true end   -- its head came meanwhile
		Mock.Advance(2.5)
		NS.ProfileStore.State = real
		deepEq(ends, { name(2) .. "-Forever UNSENT" })
		eq(#sent("PRQ"), 1)
	end)

	it("with the traffic level low the rows that wait are dropped, and an opened profile is still asked for", function()
		Mock.Advance(60)
		for i = 1, 4 do hear(name(i), i) end
		for i = 1, 3 do truthy(NS.Sync:Want(name(i) .. "-Forever", 1)) end
		truthy(NS.Sync:Want(name(4) .. "-Forever", 2))
		eq(NS.Sync.Stats().wanted, 3)
		NS.Config:Set("account.settings.net.traffic", "low")
		eq(NS.Sync.Stats().wanted, 1)
		Mock.Advance(10)
		deepEq({ #sent("PRQ"), sentTo(name(4), "PRQ") }, { 2, 1 })
		deepEq({ NS.Sync:Want(name(2) .. "-Forever", 1) }, { false, "LOW" })
	end)

	it("an answer of 498 bytes is three pieces: each but one alone loses a byte to its number", function()
		Mock.Advance(60)
		asks(name(1), 1)
		Mock.Advance(70)
		local gone, encode, send = 0, NS.Codec.Encode, NS.Net.Send
		local questions = {}
		for i = 1, 30 do questions[i] = assert(encode("PRQ", i, { want = 1 })) end
		NS.Codec.Encode = function(kind, ...) if kind == "PRF" then return ("x"):rep(498) end return encode(kind, ...) end
		NS.Net.Send = function(_, kind) if kind == "PRF" then gone = gone + 1 end return true end
		for i = 1, 30 do Mock.chat.Receive(PREFIX, questions[i], "WHISPER", name(i + 1)) end
		Mock.Advance(1)
		NS.Codec.Encode, NS.Net.Send = encode, send
		eq(gone, 16, "48 of the 50 pieces")
	end)

	it("a witness can be asked for twenty minutes after they were heard", function()
		Mock.Advance(60)
		hear(name(1), 1)
		local reach = NS.SyncWitnesses.LINK.reach
		truthy(reach(name(1) .. "-Forever"))
		falsy(reach(name(2) .. "-Forever"))
		Mock.Advance(1199, 1)
		truthy(reach(name(1) .. "-Forever"))
		Mock.Advance(3, 1)
		falsy(reach(name(1) .. "-Forever"))
	end)

	it("a character that is registered again, with other data under the same key, has another profile at once", function()
		Mock.Advance(300)
		asks(name(1), 1)
		Mock.Advance(0.1)
		local built = NS.Sync.Stats().built
		asks(name(2), 1)
		Mock.Advance(0.1)
		eq(NS.Sync.Stats().built, built)
		NS.Bus:Emit("CHARACTER_REGISTERED", NS.Config.myKey, true)
		asks(name(3), 1)
		Mock.Advance(0.1)
		eq(NS.Sync.Stats().built, built + 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The parts, as they are in their files: what leaves this computer must be as easy to check as in one file
---------------------------------------------------------------------------------------------------------------------
describe("the parts of the questions (S.8)", function()
	before_boot(config)

	local PARTS = { "Common", "Profile", "Beacons", "Questions", "Answers", "Witnesses", "Sync" }
	local function code(part) return (Mock.ReadSource("AzerothPrestige/Network/Sync/" .. part .. ".lua"):gsub("%-%-[^\n]*", "")) end

	it("load in their order, the door last, and have one table of rates", function()
		local found = {}
		for _, file in ipairs(Mock.loadedFiles) do found[#found + 1] = file:match("^AzerothPrestige/Network/Sync/(%a+)%.lua$") end
		deepEq(found, PARTS)
		eq(NS.Sync.RATES, NS.SyncCommon.RATES)
		for i = 1, #PARTS - 1 do eq(NS.modules["Sync" .. PARTS[i]], NS["Sync" .. PARTS[i]]) end
	end)

	it("four of them send, each the messages that the head of Sync.lua says, and nobody else in the addon does", function()
		local sends = {}
		for _, file in ipairs(Mock.loadedFiles) do
			if file:find("^AzerothPrestige/") and not file:find("/Libs/", 1, true) then
				local source = Mock.ReadSource(file):gsub("%-%-[^\n]*", "")
				local _, calls = source:gsub("Net[:%.]Send%W", "")
				local _, asks_ = source:gsub("Net[:%.]Ask%W", "")
				local kinds = {}
				for kind in source:gmatch("Net:%a+%(\"(%u%u%u)\"") do kinds[#kinds + 1] = kind end
				if calls + asks_ > 0 and not file:find("Network/Comm.lua", 1, true) then
					eq(#kinds, calls + asks_, file .. ": every message with its name beside it")
					sends[file:match("([^/]+)%.lua$")] = table.concat(kinds, " ")
				end
			end
		end
		deepEq(sends, { Beacons = "HEL", Questions = "PRQ", Answers = "PRF", Witnesses = "ATA ATT ATQ" })
		for part, kinds in pairs(sends) do
			for kind in kinds:gmatch("%u+") do
				truthy(Mock.ReadSource("AzerothPrestige/Network/Sync/Sync.lua"):find(part .. "%.lua%s[^\n]*" .. kind), part .. " " .. kind)
			end
		end
	end)

	it("only Profile.lua reads the data of the player", function()
		local reads = {}
		for _, part in ipairs(PARTS) do
			local source = code(part)
			for _, name_ in ipairs({ "ns.Ledger", "Config:Char", "Config:Account", "myChars", "ClassID", "RaceID", "Level()", "Faction",
				"RatioOf", "Rows(" }) do
				if source:find(name_, 1, true) then reads[part] = true end
			end
		end
		deepEq(reads, { Profile = true })
	end)

	it("a secret text, channel or sender reaches neither the store nor the questions", function()
		Mock.Advance(60)
		local reached = 0
		for _, method in ipairs({ "Beacon", "Head", "Detail", "State" }) do
			local real = NS.ProfileStore[method]
			NS.ProfileStore[method] = function(...) reached = reached + 1 return real(...) end
		end
		local hel = assert(NS.Codec.Encode("HEL", 0, { v = math.floor((now() - 1767225600) / 60), rv = 1, gp = 0, peak = each(1, true),
			fc = 0, vr = 0, h = 5, fl = 2, av = { 0, 4, 0 } }))
		local prq = assert(NS.Codec.Encode("PRQ", 1, { want = 2 }))
		for _, text in ipairs({ hel, prq }) do
			local dist = text == hel and "GUILD" or "WHISPER"
			Mock.chat.Receive(PREFIX, Mock.Secret(text), dist, name(1))
			Mock.chat.Receive(PREFIX, text, Mock.Secret(dist), name(1))
			Mock.chat.Receive(PREFIX, text, dist, Mock.Secret(name(1)))
		end
		Mock.Advance(5)
		eq(reached, 0)
		eq(NS.Sync.Stats().sent, 0)
		deepEq(NS.Sync.Stats().ignored, {})
		Mock.chat.Receive(PREFIX, hel, "GUILD", name(1))
		truthy(reached > 0, "and the same in clear does")
	end)
end)
