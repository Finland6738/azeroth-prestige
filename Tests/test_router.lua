-- Network/Router.lua (M4.3, SPEC-06 §12.6): who sends, the budgets, the channels of each type, the answers, the dispatch.
-- Everything that arrives is hostile.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local JAINA, THRALL = "Jaina-Stormrage", "Thrall-Stormrage"
local JAINA_KEY = "Jaina-Stormrage-Forever"

-- WoW Forever: no realm, a surname. realm = true is a client with realms.
local function boot(realm)
	return function(M)
		M.features = { network = true, delver = false, adventurer = false, pathfinder = false, artisan = false,
			backfill = false, ui = false, celebrations = false }
		M.SetServerTime(NOW)
		M.world.afterLoad = function(ns) ns.Sync.Start = function() end end   -- it would ask and answer: test_sync.lua
		if realm then
			WOW_PROJECT_ID = WOW_PROJECT_MAINLINE
		else
			M.player.realm, M.player.surname = "", "Ashgrove"
		end
	end
end

local function each(value, global)
	local t = {}
	for _, cat in ipairs(CATS) do t[cat] = value end
	if global then t.GP = value end
	return t
end
local function hel()
	return { v = 526000, rv = 1, gp = 7, peak = each(3, true), fc = 0, vr = 50, h = 9, fl = 2, av = { 0, 4, 0 } }
end
local function head(key)
	return { key = key, v = 526000, rv = 1, cr = NOW, pts = each(5), peak = each(3, true), gp = 7, fc = 0, vr = 50,
		vrc = each(1), cls = 8, race = 25, lvl = 60, fac = "H", gld = "G", fl = 2, av = { 0, 4, 0 }, dn = 3,
		dh = "0123456789abcdef", sections = {} }
end
local function text(kind, seq)
	local data = ({ HEL = hel, PRF = function() return head(JAINA_KEY) end, PRQ = function() return { want = 1 } end,
		ATT = function() return { t = NOW, k = { "enc:1234" } } end, ATA = function() return { a = 1 } end,
		ATQ = function() return { who = JAINA_KEY, t = NOW, k = "enc:1" } end })[kind]()
	return (assert(NS.Codec.Encode(kind, seq or (kind == "HEL" or kind == "ATT") and 0 or 5, data)))
end

local function receive(...) NS.Router.Receive(...) end
local function refused(why) return NS.Router.Stats().refused[why] or 0 end
local function accepted(kind) return NS.Router.Stats().accepted[kind] or 0 end

describe("the key of a sender", function()
	describe("on WoW Forever", function()
		before_boot(boot())

		it("is a name with its surname, in any form the library knows", function()
			for _, sender in ipairs({ JAINA, "Jaina Stormrage", "Jaina-Stormrage-Forever" }) do
				deepEq({ NS.Router.KeyOf(sender) }, { JAINA_KEY }, sender)
			end
			eq(NS.Router.KeyOf("Zoë-Éclair"), "Zoë-Éclair-Forever")
		end)

		it("is not a first name alone, an unclear text or no text", function()
			for _, sender in ipairs({ "Jaina", "Jaina-Forever", "", " ", "-", "Unknown", "Jaina-Storm-Rage", 7, false, {},
				("J"):rep(40) .. "-" .. ("S"):rep(40), "Ja|ina-Stormrage", "Ja\nina-Storm\1rage", ("J"):rep(5000) }) do
				deepEq({ NS.Router.KeyOf(sender) }, { nil, "NAME" }, tostring(sender):sub(1, 30))
			end
			deepEq({ NS.Router.KeyOf(nil) }, { nil, "NAME" })
			deepEq({ NS.Router.KeyOf(Mock.Secret(JAINA)) }, { nil, "SECRET" })
		end)
	end)

	describe("on a client with realms", function()
		before_boot(boot(true))

		it("has the realm, ours when the sender has none", function()
			eq(NS.Router.KeyOf("Jaina-Stormrage"), "Jaina-Stormrage")
			eq(NS.Router.KeyOf("Jaina"), "Jaina-TestRealm")
			deepEq({ NS.Router.KeyOf("Jaina Stormrage") }, { nil, "NAME" })
			Mock.chat.Receive("AZPRES", text("HEL"), "GUILD", "Jaina-TestRealm")   -- the library takes the realm off
			eq(NS.Router.SenderOf("Jaina-TestRealm"), "Jaina")
			eq(NS.Router.Heard("Jaina"), "Jaina-TestRealm")
		end)

		it("our own messages that come back are ignored, also without the realm", function()
			receive(text("HEL"), "GUILD", "Testchar")
			receive(text("HEL"), "GUILD", "Testchar-TestRealm")
			eq(NS.Router.Stats().echo, 2)
			receive(text("HEL"), "GUILD", "Testchar-Stormrage")
			eq(accepted("HEL"), 1, "somebody with our name on another realm")
		end)
	end)
end)

describe("a message", function()
	before_boot(boot())

	local got
	local function listen(kind)
		got = {}
		truthy(NS.Router:On(kind, function(data, from, info) got[#got + 1] = { data = data, from = from, info = info } end))
	end

	it("goes to the function of its type, with the key of who sent it", function()
		listen("HEL")
		truthy(Mock.chat.Receive("AZPRES", text("HEL"), "GUILD", JAINA))
		eq(#got, 1)
		eq(got[1].from, JAINA_KEY)
		deepEq(got[1].info, { sender = JAINA, dist = "GUILD", seq = 0, from = JAINA_KEY })
		deepEq(got[1].data, hel())
		listen("PRQ")
		receive(text("PRQ", 77), "WHISPER", JAINA)
		eq(got[1].info.seq, 77)
	end)

	it("in pieces arrives whole", function()
		local data = head(JAINA_KEY)
		data.sections.K = {}
		data.gld = ("g"):rep(96)
		data.key = JAINA_KEY
		local long = NS.Codec.Encode("PRF", 5, data)
		truthy(#long > 249)
		for _, piece in ipairs(LibStub("AzerothLib-Comm-1.0").Frame(long, 249)) do
			Mock.chat.Receive("AZPRES", piece, "WHISPER", JAINA)
		end
		eq(refused("UNASKED"), 1, "one message, which nobody asked for")
	end)

	it("our own echo is counted apart", function()
		listen("HEL")
		for _, sender in ipairs({ "Testchar-Ashgrove", "Testchar Ashgrove", "Testchar-Ashgrove-Forever" }) do
			receive(text("HEL"), "GUILD", sender)
		end
		eq(#got, 0)
		eq(NS.Router.Stats().echo, 3)
		deepEq(NS.Router.Stats().refused, {})
	end)

	it("comes only from the channels of its type", function()
		Mock.Advance(20)   -- the channel of the realm
		local all = { "GUILD", "CHANNEL", "PARTY", "RAID", "INSTANCE_CHAT", "WHISPER", "OFFICER", "SAY", "" }
		local allowed = { HEL = "GUILD CHANNEL PARTY RAID INSTANCE_CHAT", ATT = "PARTY RAID INSTANCE_CHAT",
			PRQ = "WHISPER", PRF = "WHISPER", ATQ = "WHISPER", ATA = "WHISPER" }
		local n = 0
		for kind, list in pairs(allowed) do
			for _, dist in ipairs(all) do
				n = n + 1
				local before, unasked, ok = refused("CHANNEL"), refused("UNASKED"), accepted(kind)
				receive(text(kind), dist, ("P%s-Stormrage"):format(string.char(97 + n % 26, 97 + math.floor(n / 26))))
				if (" " .. list .. " "):find(" " .. dist .. " ", 1, true) then
					eq(accepted(kind) + refused("UNASKED"), ok + unasked + 1, kind .. " " .. dist)
				else
					eq(refused("CHANNEL"), before + 1, kind .. " " .. dist)
				end
			end
		end
	end)

	it("of the channel is not read while the player has switched the channel off", function()
		Mock.Advance(20)
		receive(text("HEL"), "CHANNEL", JAINA)
		eq(accepted("HEL"), 1)
		truthy(NS.Config:Set("account.settings.net.channel", false))
		receive(text("HEL"), "CHANNEL", JAINA)
		eq(refused("CHANNEL"), 1)
		receive(text("HEL"), "GUILD", JAINA)
		eq(accepted("HEL"), 2, "the guild goes on")
	end)

	it("with a higher version or an unknown type is ignored and counted", function()
		listen("HEL")
		receive("2" .. text("HEL"):sub(2), "GUILD", JAINA)
		receive("_NEW00" .. ("x"):rep(300), "GUILD", JAINA)
		receive("1NEW00", "GUILD", JAINA)
		receive("1hel00", "GUILD", JAINA)
		receive("1HEL", "GUILD", JAINA)
		receive("", "GUILD", JAINA)
		eq(#got, 0)
		deepEq(NS.Router.Stats().refused, { VERSION = 2, TYPE = 2, SHORT = 2 })
		eq(#Mock.errors, 0)
		eq(NS.Log.Counts().error, 0)
	end)

	it("with a field of the next version after the last one is read", function()
		receive(text("HEL") .. "more", "GUILD", JAINA)
		eq(accepted("HEL"), 1)
	end)

	it("with secret or wrong values is refused", function()
		receive(Mock.Secret(text("HEL")), "GUILD", JAINA)
		receive(text("HEL"), Mock.Secret("GUILD"), JAINA)
		receive(text("HEL"), "GUILD", Mock.Secret(JAINA))
		eq(refused("SECRET"), 3)
		receive(nil, "GUILD", JAINA)
		receive(text("HEL"), nil, JAINA)
		receive({}, {}, {})
		eq(refused("TEXT"), 3)
		receive(text("HEL"), "GUILD", nil)
		receive(text("HEL"), "GUILD", "Jaina")
		eq(refused("NAME"), 2)
	end)

	it("an answer without its question is refused before it is read", function()
		local read = 0
		local decode = NS.Codec.Decode
		NS.Codec.Decode = function(...)
			read = read + 1
			return decode(...)
		end
		receive(text("PRF"), "WHISPER", JAINA)
		receive(text("ATA"), "WHISPER", JAINA)
		eq(refused("UNASKED"), 2)
		eq(read, 0)
	end)

	-- SPEC-06 §12.4, G17
	it("a profile under another name is refused", function()
		Mock.Advance(20)
		receive(text("HEL"), "GUILD", THRALL)
		local answers = 0
		truthy(NS.Net:Ask("PRQ", { want = 1 }, THRALL, 30, function(data) if data then answers = answers + 1 end end))
		local seq = NS.Codec.Decode(Mock.chat.sent[1].message, GetServerTime()).seq
		receive(text("PRF", seq), "WHISPER", THRALL)   -- it says that it is Jaina
		eq(refused("KEY"), 1)
		eq(answers, 0)
		receive(NS.Codec.Encode("PRF", seq, head("Thrall-Stormrage-Forever")), "WHISPER", THRALL)
		eq(answers, 1)
	end)

	it("a function of ours that raises is counted and logged, and the next message arrives", function()
		local n = 0
		NS.Router:On("HEL", function()
			n = n + 1
			error("ours")
		end)
		receive(text("HEL"), "GUILD", JAINA)
		receive(text("HEL"), "GUILD", JAINA)
		eq(n, 2)
		eq(refused("HANDLER"), 2)
		eq(NS.Log.Counts().error, 2)
		eq(#Mock.errors, 0)
	end)

	it("only the types that are not answers have a function", function()
		local function f() end
		deepEq({ NS.Router:On("PRF", f) }, { false, "ANSWER" })
		deepEq({ NS.Router:On("XYZ", f) }, { false, "TYPE" })
		deepEq({ NS.Router:On(nil, f) }, { false, "TYPE" })
		deepEq({ NS.Router:On("HEL") }, { false, "HANDLER" })
	end)

	it("nothing that arrives can raise", function()
		Mock.Advance(20)
		local rnd = math.random
		local kinds = { "HEL", "PRQ", "PRF", "ATT", "ATQ", "ATA" }
		local dists = { "GUILD", "CHANNEL", "PARTY", "WHISPER" }
		local texts = {}
		for i, kind in ipairs(kinds) do texts[i] = text(kind) end
		local function noise(n)
			local t = {}
			for i = 1, n do t[i] = string.char(rnd(0, 255)) end
			return table.concat(t)
		end
		NS.Router.BUDGET.messages, NS.Router.BUDGET.bytes = 1e9, 1e9
		NS.Router.BUDGET.types = {}
		local total = 3000
		for i = 1, total do
			local s = texts[rnd(#texts)]
			local how = rnd(4)
			if how == 1 then
				s = noise(rnd(0, 60))
			elseif how == 2 then
				s = s:sub(1, rnd(0, #s))
			elseif how == 3 then
				local at = rnd(#s)
				s = s:sub(1, at - 1) .. noise(1) .. s:sub(at + 1)
			end
			receive(s, dists[rnd(4)], rnd(5) == 1 and noise(rnd(0, 30)) or JAINA)
		end
		eq(#Mock.errors, 0)
		eq(NS.Log.Counts().error, 0)
		local s, n = NS.Router.Stats(), 0
		for _, list in ipairs({ s.accepted, s.refused }) do
			for _, v in pairs(list) do n = n + v end
		end
		eq(n + s.echo, total, "each one is counted")
	end)
end)

describe("the budgets", function()
	before_boot(boot())

	it("30 messages a minute for each sender, of every type and good or not", function()
		for i = 1, 40 do receive(i % 2 == 0 and text("HEL") or "1XYZ00", "GUILD", JAINA) end
		eq(accepted("HEL"), 15)
		eq(refused("TYPE"), 15)
		eq(refused("BUDGET"), 10)
		receive(text("HEL"), "GUILD", THRALL)
		eq(accepted("HEL"), 16, "not for the others")
		Mock.Advance(61)
		receive(text("HEL"), "GUILD", JAINA)
		eq(accepted("HEL"), 17, "the next minute")
	end)

	it("the same person in two forms is one sender", function()
		for _ = 1, 20 do
			receive("1XYZ00", "GUILD", JAINA)
			receive("1XYZ00", "GUILD", "Jaina Stormrage")
		end
		eq(refused("BUDGET"), 10)
	end)

	it("16 KB a minute", function()
		local big = "1XYZ00" .. ("x"):rep(6000)
		for _ = 1, 3 do receive(big, "WHISPER", JAINA) end
		eq(refused("TYPE"), 2)
		eq(refused("BUDGET"), 1)
		receive("1XYZ00", "WHISPER", JAINA)
		eq(refused("TYPE"), 3, "what was too much is not counted")
	end)

	it("20 attestations and 6 questions about them", function()
		for _ = 1, 25 do receive(text("ATT"), "PARTY", JAINA) end
		eq(accepted("ATT"), 20)
		for _ = 1, 10 do receive(text("ATQ"), "WHISPER", THRALL) end
		eq(accepted("ATQ"), 6)
		eq(refused("BUDGET"), 9)
	end)

	it("a clock that goes back does not stop a sender", function()
		for _ = 1, 30 do receive(text("HEL"), "GUILD", JAINA) end
		Mock.SetServerTime(NOW - 3600)
		receive("1XYZ00", "GUILD", JAINA)
		eq(refused("TYPE"), 1)
	end)

	local function name(i)
		return "P" .. string.char(97 + i % 26, 97 + math.floor(i / 26) % 26, 97 + math.floor(i / 676)) .. "-Stormrage"
	end

	it("200 senders are followed: the one heard longest ago goes", function()
		for _ = 1, 30 do receive("1XYZ00", "GUILD", JAINA) end
		for i = 1, 199 do
			if i % 50 == 0 then Mock.StepClock(1) end
			receive("1XYZ00", "GUILD", name(i))
			if i % 50 == 1 then receive("1XYZ00", "GUILD", JAINA) end   -- who floods stays
		end
		eq(NS.Router.Stats().senders, 200)
		local over = refused("BUDGET")
		Mock.StepClock(1)
		for i = 200, 260 do receive("1XYZ00", "GUILD", name(i)) end
		eq(NS.Router.Stats().senders, 200)
		receive("1XYZ00", "GUILD", JAINA)
		eq(refused("BUDGET"), over + 1, "still over")
	end)

	it("who can be answered is remembered for a while, within a limit", function()
		NS.Router.ADDRESSES = 10
		for i = 1, 35 do receive(text("HEL"), "GUILD", name(i)) end
		local n = 0
		for i = 1, 35 do if NS.Router.Heard(name(i)) then n = n + 1 end end
		truthy(n >= 10 and n <= 20, n)
		truthy(NS.Router.Heard(name(35)))
		falsy(NS.Router.Heard(name(1)))
		eq(NS.Router.Stats().addresses, n)
	end)

	it("only who sent a good message can be answered, with the last text", function()
		receive("1XYZ00", "GUILD", JAINA)
		eq(NS.Router.Heard(JAINA), nil)
		eq(NS.Router.SenderOf(JAINA_KEY), nil)
		receive(text("HEL"), "GUILD", "Jaina Stormrage")
		eq(NS.Router.SenderOf(JAINA_KEY), "Jaina Stormrage")
		receive(text("HEL"), "GUILD", JAINA)
		eq(NS.Router.SenderOf(JAINA_KEY), JAINA)
		eq(NS.Router.Heard(JAINA), JAINA_KEY)
		eq(NS.Router.Heard("Jaina Stormrage"), nil)
		eq(NS.Router.SenderOf(nil), nil)
		eq(NS.Router.SenderOf(Mock.Secret("x")), nil)
	end)
end)

describe("the traffic", function()
	before_boot(boot())

	it("is counted for each channel in the last whole minute", function()
		receive(text("HEL"), "GUILD", JAINA)
		receive(text("HEL"), "GUILD", THRALL)
		receive(text("HEL"), "PARTY", THRALL)
		receive(text("HEL"), "SAY", THRALL)
		deepEq(NS.Router.Stats().perMinute, {})
		Mock.SetServerTime(NOW + 60)
		deepEq(NS.Router.Stats().perMinute, { GUILD = 2, PARTY = 1, other = 1 })
		receive(text("HEL"), "PARTY", THRALL)
		deepEq(NS.Router.Stats().perMinute, { GUILD = 2, PARTY = 1, other = 1 })
		Mock.SetServerTime(NOW + 180)
		deepEq(NS.Router.Stats().perMinute, {})
	end)
end)
