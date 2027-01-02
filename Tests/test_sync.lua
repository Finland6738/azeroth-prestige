-- Network/Sync/ (M4.5, SPEC-06 §12.2, §12.3, §12.7): the player's own profile, the beacons, the questions and the answers.
-- Two clients run in turns (T.newClient, Tests/lib/harness.lua) and `run` carries the messages from one to the other.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC, a Friday
local DAY = 86400
local PREFIX = "AZPRES"
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local OFF = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false, ui = false,
	celebrations = false }
local ALICE, BOB = "Testchar-Ashgrove", "Bob-Stormrage"
local A, B = ALICE .. "-Forever", BOB .. "-Forever"

local function config(features)
	return function(M)
		M.features = { network = true }
		for name, on in pairs(OFF) do M.features[name] = on end
		for name, on in pairs(features or {}) do M.features[name] = on end
		M.SetServerTime(NOW)
		M.player.guild = "Dawn"
		M.player.realm, M.player.surname = "", "Ashgrove"
	end
end

local function char() return AzerothPrestigeCharDB end
local function rates() return NS.Sync.RATES end
local function minutes(t) return math.floor((t - 1767225600) / 60) end
local function now() return GetServerTime() end

-- What this client sent, without the pieces of a long message but the first: { kind, dist, target, text, time }.
local function sent(kind, dist)
	local out = {}
	for _, e in ipairs(Mock.chat.SentWithPrefix(PREFIX)) do
		local k = e.message:match("^1(%u%u%u)") or e.message:match("^.1(%u%u%u)")
		if k and (kind == nil or k == kind) and (dist == nil or e.chatType == dist) then
			out[#out + 1] = { kind = k, dist = e.chatType, target = e.target, text = e.message, time = e.time }
		end
	end
	return out
end
local function beacons(dist)
	local out = {}
	for i, e in ipairs(sent("HEL", dist)) do out[i] = assert(NS.Codec.Decode(e.text, now() + DAY)).data end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Two clients
---------------------------------------------------------------------------------------------------------------------
-- both = { { client, sender, told }, ... }: how many of its messages were carried already.
local both

local function carry(from)
	local list, new = Mock.chat.SentWithPrefix(PREFIX), {}
	for i = from.told + 1, #list do new[#new + 1] = list[i] end
	from.told = #list
	for _, to in ipairs(both) do
		if to ~= from and new[1] then
			T.switchTo(to.client)
			for _, e in ipairs(new) do
				if e.chatType ~= "WHISPER" or e.target == to.sender then
					Mock.chat.Receive(PREFIX, e.message, e.chatType, from.sender)
				end
			end
		end
	end
end

local function run(seconds)
	local here = T.client()
	for _ = 1, seconds do
		for _, one in ipairs(both) do
			T.switchTo(one.client)
			Mock.Advance(1, 0.5)
			carry(one)
		end
	end
	T.switchTo(here)
end

-- The client of the test is Alice; Bob is booted beside her. `as` runs fn in the game of one of the two.
local function meet(alice)
	T.boot(alice)
	both = { { client = T.client(), sender = ALICE, told = 0 } }
	local bob = T.newClient(function(M)
		M.player.name, M.player.surname, M.player.guid = "Bob", "Stormrage", "Player-1-0000B002"
		M.SetSavedVariables{}
	end)
	both[2] = { client = bob, sender = BOB, told = 0 }
	T.switchTo(both[1].client)
end
-- The two enter the same group.
local function party()
	local here = T.client()
	for i, one in ipairs(both) do
		T.switchTo(one.client)
		Mock.group.Set{ members = { { name = both[3 - i].sender } } }
	end
	T.switchTo(here)
end
local function as(who, fn)
	local here = T.client()
	T.switchTo(both[who == ALICE and 1 or 2].client)
	fn()
	eq(#Mock.errors, 0)
	T.switchTo(here)
end

---------------------------------------------------------------------------------------------------------------------
-- One client, and players who are only messages
---------------------------------------------------------------------------------------------------------------------
local function each(value, global)
	local t = {}
	for _, cat in ipairs(CATS) do t[cat] = value end
	if global then t.GP = value end
	return t
end
local function name(i) return ("P%s-Stormrage"):format(string.char(97 + math.floor(i / 26), 97 + i % 26)) end
local function hear(sender, hash, dist, more)
	local hel = { v = minutes(now()), rv = 1, gp = 0, peak = each(1, true), fc = 0, vr = 0, h = hash or 9, fl = 2,
		av = { 0, 4, 0 } }
	for k, v in pairs(more or {}) do hel[k] = v end
	truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("HEL", 0, hel)), dist or "GUILD", sender))
end
local function asks(sender, want, seq)
	truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("PRQ", seq or 1, { want = want })), "WHISPER", sender))
end
-- Answers the last question to this player, with an honest empty profile.
local function answer(sender)
	local list = sent("PRQ")
	for i = #list, 1, -1 do
		if list[i].target == sender then
			local seq = assert(NS.Codec.Decode(list[i].text, now())).seq
			local data = { key = sender .. "-Forever", v = minutes(now()), rv = 1, cr = now(), pts = each(0), peak = each(1, true),
				gp = 0, fc = 0, vr = 0, vrc = each(0), cls = 8, race = 1, lvl = 10, fac = "A", gld = "", fl = 2, av = { 0, 4, 0 },
				dn = 0, dh = "0123456789abcdef", sections = { S = {}, E = {}, K = {} } }
			truthy(Mock.chat.Receive(PREFIX, assert(NS.Codec.Encode("PRF", seq, data)), "WHISPER", sender))
			return data
		end
	end
	error("no question to " .. sender, 2)
end
local function sentTo(sender, kind)
	local n = 0
	for _, e in ipairs(sent(kind)) do if e.target == sender then n = n + 1 end end
	return n
end
-- The profile as another player gets it: the text of the whole, read again.
local function told(want)
	local got
	local real = NS.Net.Send
	NS.Net.Send = function(_, kind, data, _, _, seq)
		if kind == "PRF" then got = assert(NS.Codec.Encode(kind, seq, data)) end
		return true
	end
	asks("Zed-Stormrage", want or 2)
	Mock.Advance(1)
	NS.Net.Send = real
	return assert(NS.Codec.Decode(assert(got, "no answer"), now())).data, got
end

describe("with the switch network off", function()
	before_boot(config({ network = false }))

	it("nothing is built, sent, timed or saved", function()
		local read = 0
		for _, what in ipairs({ "Digest", "Summary" }) do NS.Ledger[what] = function() read = read + 1 end end
		NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		Mock.group.Set{ members = { { name = "Ally" } } }
		NS.Config:Set("account.settings.net.detail", false)
		Mock.Advance(1200, 1)
		eq(read, 0)
		eq(#Mock.chat.attempts, 0)
		isNil(char().profileVersion)
		isNil(char().profileHash)
		for _, key in ipairs({ "net.beacon", "net.ask" }) do falsy(NS.Timers:Waiting(key)) end
		deepEq({ NS.Sync:Want(B, 2) }, { false, "OFF" })
		deepEq(NS.Sync:DebugLines(), {})
		eq(NS.Bus:Count("PROMOTION"), 0)
	end)
end)

describe("two clients", function()
	before_boot(config())

	it("see each other's badge, ask for the head alone in a group, and for the whole when a profile is opened", function()
		meet()
		NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		run(50)
		as(BOB, function()
			local p = NS.ProfileStore:Get(A)
			eq(p.gp, 5000)
			eq(p.peak.DEL, NS.Ladder.StepOf(5000), "the beacon of the guild is enough for the badge")
			isNil(p.head)
			eq(#sent("PRQ"), 0, "and starts no question (D-61)")
		end)
		party()
		run(20)
		for who, key in pairs({ [ALICE] = B, [BOB] = A }) do
			as(who, function()
				local p = NS.ProfileStore:Get(key)
				notNil(p, who)
				falsy(p.stale)
				falsy(p.flagged)
				eq(p.src, 1)
				isNil(p.sections, "nobody opened it")
				eq(#sent("PRQ"), 1)
				eq(NS.Codec.Decode(sent("PRQ")[1].text, now()).data.want, 1)
			end)
		end
		as(BOB, function()
			local p = NS.ProfileStore:Get(A)
			eq(p.gp, 5000)
			eq(p.head.pts.DEL, 5000)
			eq(p.head.gld, "Dawn")
			eq(p.head.race, 2)
			eq(p.head.cls, 1)
			eq(p.head.lvl, 60)
			eq(p.head.fac, "H")
			deepEq({ NS.Sync:Want(A, 1) }, { false, "FRESH" })
			deepEq({ NS.Sync:Want(A, 2) }, { true })
		end)
		run(6)
		as(BOB, function()
			local p = NS.ProfileStore:Get(A)
			deepEq(p.sections.S, { { r = "DEL_PROGRESS", n = 1, pp = 5000, pv = 0 } })
			deepEq(p.sections.E, { { s = 1, dy = NOW / DAY, pp = 5000, pl = 60, gmx = 60, tl = 1 } })
			deepEq(p.sections.K, { { wk = NS.Ledger.WeekIndex(NOW / DAY), pp = 5000 } })
			falsy(p.flagged)
			deepEq({ NS.Sync:Want(A, 2) }, { false, "FRESH" }, "opened again at once: what came is good")
		end)
	end)

	it("a new rank is seen after seconds, and the head follows when the profile is opened", function()
		meet()
		party()
		run(50)
		NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		run(75)
		as(BOB, function()
			local p = NS.ProfileStore:Get(A)
			eq(p.peak.DEL, NS.Ladder.StepOf(5000))
			eq(p.gp, 5000)
			truthy(p.stale, "the head is the one of when they met")
			eq(#sent("PRQ"), 1)
			truthy(NS.Sync:Want(A, 2))
		end)
		run(6)
		as(BOB, function()
			local p = NS.ProfileStore:Get(A)
			eq(p.head.pts.DEL, 5000)
			falsy(p.stale)
		end)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- An honest profile passes every check of another computer
---------------------------------------------------------------------------------------------------------------------
describe("an honest profile is never flagged:", function()
	before_boot(config())

	-- Alice as `alice` and `play` make her; Bob opens her profile. Returns it, as he has it.
	local function seen(alice, play)
		meet(alice)
		if play then play() end
		run(50)
		local p
		as(BOB, function()
			truthy(NS.Sync:Want(A, 2))
			run(8)
			p = NS.ProfileStore:Get(A)
			notNil(p and p.sections, "the whole came")
			falsy(p.stale)
			eq(NS.ProfileStore.Stats().rewritten, 0)
		end)
		return p
	end
	local function clean(p) falsy(p.flagged, "check C" .. tostring(p.why)) end

	it("a new character", function()
		local p = seen()
		clean(p)
		eq(p.gp, 0)
		deepEq(p.sections.S, {})
		eq(p.vr, 0)
	end)

	it("one with an imported history, and days of play", function()
		local p = seen(nil, function()
			local L = NS.Ledger
			for i = 1, 300 do L:Record("PAT_AREA", "area:" .. i, nil, { src = "BF" }) end
			for i = 1, 400 do L:Record("ADV_QUEST", "q:" .. i, { l = 30 }, { src = "BF" }) end
			for i = 1, 30 do L:Record("PAT_FLIGHT", "node:" .. i, nil, { src = "BF" }) end
			for i = 1, 20 do L:Record("DEL_BOSS", "enc:" .. i, { l = 60 }) end
		end)
		clean(p)
		eq(p.sections.S[1].r == "PAT_AREA" or p.sections.S[1].r == "ADV_QUEST", true)
		eq(#p.sections.E, 40)
	end)

	it("one of the old ladder, whose peaks are above today's points", function()
		local p = seen(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = T.fixture("char_schema_1") }
		end)
		clean(p)
		eq(p.head.pts.PAT, 300000)
		eq(p.peak.GP, 69)
		eq(p.head.cr, NS.Codec.FIRST_START, "no profile can say that it began before the addon")
	end)

	it("one whose saved points are a little above the recount", function()
		local p = seen(nil, function()
			NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
			char().points.DEL = 5400
			NS.Ledger:Recompute()
			deepEq(NS.Ledger.lowered, { "DEL" })
		end)
		clean(p)
		eq(p.head.pts.DEL, 5400, "the points the player sees")
	end)

	it("one with a compacted ledger", function()
		local p = seen(nil, function()
			for i = 1, 60 do
				NS.Ledger:Append({ id = ("c%015x"):format(i), t = NOW - 20 * DAY + i, r = "DEL_BOSS", k = "enc:" .. i % 7, rv = 1,
					c = { l = 60, pl = 60, gmx = 60 } }, NOW - 20 * DAY)
			end
			eq(NS.Ledger:Compact(NOW + 11 * DAY), 60)
			char().createdAt = NOW - 25 * DAY
			NS.Ledger:Record("DEL_BOSS", "enc:99", { l = 60 })
		end)
		clean(p)
		deepEq(p.sections.S, { { r = "DEL_BOSS", n = 61, pp = 61 * 60, pv = 0 } })
		eq(#p.sections.E, 1)
		eq(p.head.dn, 7 + 1)
	end)

	it("one played in a party with somebody of an unknown or a far higher level", function()
		local p = seen(nil, function()
			NS.Ledger:Append({ id = "a000000000000001", t = NOW, r = "DEL_BOSS", k = "enc:1", rv = 1, c = { l = 60, pl = 60 } }, NOW)
			NS.Ledger:Append({ id = "a000000000000002", t = NOW, r = "DEL_BOSS", k = "enc:2", rv = 1,
				c = { l = 60, pl = 60, gmx = -1 } }, NOW)
		end)
		clean(p)
		eq(p.sections.E[1].gmx, 4095)
		eq(p.sections.E[2].gmx, 0)
	end)

	it("one of a development build, with simulated points: they are not in it", function()
		local p = seen(nil, function()
			NS.Ledger:Record("DEL_BOSS", "enc:1", { l = 60 })
			for i = 1, 20 do NS.Ledger:Record("DEL_PROGRESS", "sim:" .. i, { g = 40 }, { src = "SIM", tl = 0 }) end
			NS.Ledger:Record("PAT_FLIGHT", "sim:node", nil, { src = "SIM", tl = 0 })
			truthy(char().points.DEL > 50000)
		end)
		clean(p)
		eq(p.head.pts.DEL, 60)
		eq(p.head.pts.PAT, 0)
		eq(p.gp, 60)
		eq(p.peak.DEL, 1)
		eq(p.peak.GP, 1)
		deepEq(p.sections.S, { { r = "DEL_BOSS", n = 1, pp = 60, pv = 0 } })
		eq(#p.sections.E, 1)
		eq(p.sections.K[1].pp, 60)
		eq(p.head.dn, 1)
		-- and when they are cleared nothing of what the others know goes down
		local v = char().profileVersion
		NS.Ledger:ClearSim()
		run(70)
		as(BOB, function()
			NS.Sync:Want(A, 2)
			run(10)
			clean(NS.ProfileStore:Get(A))
		end)
		eq(char().profileVersion, v, "the same profile")
	end)

	it("but one with points that nothing explains says so itself (C7, A6)", function()
		local p = seen(function(M)
			M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 2, points = { DEL = 100000 }, createdAt = NOW - 30 * DAY } }
		end)
		truthy(p.flagged)
		eq(p.why, 8, "the counters do not add up")
		as(BOB, function()
			eq(math.floor(p.fl / 4) % 2, 1, "and the beacon alone says it")
		end)
	end)
end)

-- Plan E: Alice loses her saved data and puts an export back (SPEC-04 §10.9). Bob has the real store of the profiles.
describe("one who lost the data and puts it back is not flagged:", function()
	before_boot(config())

	local function export()
		local Text = NS.BackupText
		return Text.Write("0.4.0", now(), Text.Tidy(Text.Take(char(), NS.Ledger:Summary(), NS.Compat.Player.Level()), now()))
	end
	local function press()
		local box = NS.AskBox.Box()
		box.buttons[1]:Click()
		Mock.Advance(1)
		return box
	end
	local function import(text)
		Mock.Slash("/azp import")
		NS.AskBox.Box().edit:SetText(text)
		local box = press()
		contains(box.note:GetText(), "Import it?")
		press()
		falsy(box:IsShown())
	end
	local function undo()
		Mock.Slash("/azp import undo")
		falsy(press():IsShown())
	end
	local function bosses(n, from, ago)
		for i = 1, n do
			local t = now() - (ago or 0) + i
			truthy(NS.Ledger:Append({ id = ("%016x"):format(from + i), t = t, r = "DEL_BOSS", k = "enc:" .. from + i, rv = 1,
				c = { l = 60, pl = 60, gmx = 60 } }, t))
		end
	end
	-- What Bob has of Alice when he opens her profile, after her next beacon of every 15 minutes: an import sends none at once.
	local function look()
		for _, one in ipairs(both) do
			T.switchTo(one.client)
			Mock.Advance(1100, 1)
			carry(one)
		end
		T.switchTo(both[1].client)
		local p
		as(BOB, function()
			truthy(NS.Sync:Want(A, 2))
			run(8)
			p = NS.ProfileStore:Get(A)
			falsy(p.stale, "stale")
			falsy(p.flagged, "check C" .. tostring(p.why))
			eq(NS.ProfileStore.Stats().rewritten, 0, "no profile under the same version twice")
		end)
		return p, NS.Codec.HasFlag(p.fl, NS.Codec.FLAG_IMPORTED)
	end

	-- Thirty days of play, part of it compacted; `seen`: when Bob looks.
	local function history(seen)
		meet(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 2, createdAt = NOW - 30 * DAY } } end)
		bosses(40, 100, 20 * DAY)
		bosses(30, 200, 2 * DAY)
		truthy(NS.Ledger:Compact(now() + 11 * DAY) > 0)
		for i = 1, 200 do NS.Ledger:Record("ADV_QUEST", "q:" .. i, { l = 30 }, { src = "BF" }) end
		NS.Ledger:Recompute()
		if seen.before then
			local p, mark = look()
			eq(p.head.pts.DEL, 70 * 60)
			falsy(mark)
		end
		local text, all = export(), NS.Ledger:Points()
		Mock.Relog(3600, function() Mock.world.disk.chars = {} end)
		as(BOB, function() Mock.Advance(3600, 1) end)   -- the same hour for both
		Mock.Advance(20)
		eq(NS.Ledger:GP(), 0)
		bosses(2, 300)
		if seen.after then
			local p, mark = look()
			eq(p.head.pts.DEL, 120, "the store follows the points down")
			falsy(mark)
		end
		return text, all
	end

	for name, seen in pairs({ ["seen before and after the loss"] = { before = true, after = true }, ["seen before it"] = { before = true },
		["seen after it"] = { after = true }, ["never seen"] = {} }) do
		it(name, function()
			local text, all = history(seen)
			import(text)
			local p, mark = look()
			truthy(mark, "the mark goes out with the head")
			eq(p.head.pts.DEL, all.DEL + 120)
			eq(p.head.pts.ADV, all.ADV)
			eq(p.gp, NS.Ledger:GP())
			eq(p.head.cr, NOW - 30 * DAY)
			eq(beacons("GUILD")[#beacons("GUILD")].fl, 2 + 8, "and with the beacon")
			-- and after the way back
			undo()
			p, mark = look()
			falsy(mark)
			eq(p.head.pts.DEL, 120)
			-- and the text again
			import(text)
			p, mark = look()
			truthy(mark)
			eq(p.head.pts.DEL, all.DEL + 120)
		end)
	end

	it("who has the detail switched off says the mark all the same", function()
		AzerothPrestigeDB.settings.net = { detail = false }
		char().imported = { at = now(), t = now(), points = each(0) }
		Mock.Advance(50)
		eq(beacons("GUILD")[1].fl, 8)
		eq(told(1).fl, 8)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- What leaves (§12.7)
---------------------------------------------------------------------------------------------------------------------
describe("what leaves this computer", function()
	before_boot(config())

	it("is the head of §12.2.3 and nothing else, with every field", function()
		NS.Ledger:Record("DEL_BOSS", "enc:1234", { l = 60 })
		NS.Config.rules["char.settings.featuredCategory"] = { type = "string", optional = true }
		char().settings.featuredCategory = "PAT"
		Mock.Advance(60)
		local data = told(1)
		deepEq(data, { key = A, v = char().profileVersion, rv = 1, cr = NOW, pts = NS.Ledger:Points(), peak = NS.Ledger:Peak(),
			gp = 60, fc = 3, vr = 0, vrc = each(0), cls = 1, race = 2, lvl = 60, fac = "H", gld = "Dawn", fl = 2,
			av = { 0, 0, 0 }, dn = 1, dh = NS.Ledger:Digest().h, sections = {} })
		local hel = beacons()[1]
		eq(hel.h, NS.Codec.HeadHash(data), "the beacon has the hash of this head")
		deepEq({ hel.v, hel.rv, hel.gp, hel.fc, hel.vr, hel.fl }, { data.v, 1, 60, 3, 0, 2 })
		eq(char().profileHash, hel.h)
	end)

	it("never has an old name, another character, a context, an hour, a voided or a simulated event", function()
		local chars = AzerothPrestigeDB.myChars
		chars["Oldname-Ashgrove-Forever"] = { guid = "Player-1-0000A001", firstSeen = 1, lastSeen = 1, publicAlt = true, renamedTo = A }
		chars["Secretalt-Ashgrove-Forever"] = { guid = "Player-1-0000A002", firstSeen = 1, lastSeen = 1, publicAlt = false }
		chars["Publicalt-Ashgrove-Forever"] = { guid = "Player-1-0000A003", firstSeen = 1, lastSeen = 1, publicAlt = true }
		chars[A].publicAlt = false
		local L = NS.Ledger
		L:Append({ id = "a000000000000001", t = NOW - 3 * DAY + 45296, r = "DEL_BOSS", k = "enc:4711", rv = 1,
			c = { l = 60, pl = 60, gmx = 60 }, w = { "Witness-Stormrage-Forever" } }, NOW)
		L:Record("VAN_DUEL_WIN", "opp:Foe-Stormrage-Forever", { o = "Foe-Stormrage-Forever" })
		L:Record("VAN_DUEL_WIN", "opp:Secretalt-Ashgrove-Forever", { o = "Secretalt-Ashgrove-Forever" })
		L:Record("DEL_BOSS", "enc:777", { l = 60 }, { why = "BOOST:G" })
		L:Record("PAT_FLIGHT", "sim:node", nil, { src = "SIM" })
		Mock.Advance(60)
		local data, text = told(2)
		eq(#data.sections.E, 2, "two events that counted")
		for _, ev in ipairs(data.sections.E) do
			local fields = {}
			for field in pairs(ev) do fields[#fields + 1] = field end
			table.sort(fields)
			deepEq(fields, { "dy", "gmx", "pl", "pp", "s", "tl" })
		end
		eq(data.sections.E[2].dy, NOW / DAY - 3)
		isNil(data.sections.A, "this character is not public: its link stays hidden")
		isNil(data.sections.W, "a name in an event that did not rise is not told")
		asks("Yan-Stormrage", 2)
		NS.Ledger:Record("DEL_PROGRESS", "raid:31", { g = 40 })
		Mock.Advance(1200, 1)
		truthy(#sent("PRF") >= 1)
		for _, e in ipairs(Mock.chat.attempts) do text = text .. "\n" .. e.message end
		for _, word in ipairs({ "Oldname", "Secretalt", "Publicalt", "Foe", "Witness", "4711", "777", "opp:", "enc:", "node",
			"raid:", "BOOST", "ALT", "SIM", "sim", "Player%-", "PAT_FLIGHT" }) do
			falsy(text:find(word), word)
		end
		falsy(text:find(NS.Codec.WriteNumber(NOW - 3 * DAY + 45296, 6), 1, true), "the moment of an event")
	end)

	it("has the alts that are public, when this character is too, and no name of before", function()
		local chars = AzerothPrestigeDB.myChars
		for i = 1, 12 do
			chars[("Alt%s-Ashgrove-Forever"):format(string.char(96 + i))] = { firstSeen = 1, lastSeen = 1, publicAlt = true }
		end
		chars["Hidden-Ashgrove-Forever"] = { firstSeen = 1, lastSeen = 1, publicAlt = false }
		chars["Before-Ashgrove-Forever"] = { firstSeen = 1, lastSeen = 1, publicAlt = true, renamedTo = A }
		chars["broken"] = { firstSeen = 1, lastSeen = 1, publicAlt = true }
		chars[A].publicAlt = true
		Mock.Advance(1)
		local data = told(2)
		eq(#data.sections.A, 10)
		eq(data.sections.A[1], "Alta-Ashgrove-Forever")
		eq(data.sections.A[10], "Altj-Ashgrove-Forever")
		chars[A].publicAlt = false
		Mock.Advance(125)
		isNil(told(2).sections.A, "at once")
		isNil(told(1).sections.A)
	end)

	it("with the detail off is the head alone, and the beacon says it", function()
		NS.Ledger:Record("DEL_BOSS", "enc:1", { l = 60 })
		notNil(told(2).sections.S)
		eq(NS.Config.SETTING_DEFAULTS["net.detail"], true, "Q39")
		Mock.Advance(1)
		NS.Config:Set("account.settings.net.detail", false)
		Mock.Advance(1)
		asks("Yan-Stormrage", 2)
		Mock.Advance(1)
		local list = sent("PRF")
		eq(#list, 1)
		truthy(#list[1].text <= 249, "at once, and not with the next profile")
		Mock.Advance(125)
		local data = told(2)
		deepEq(data.sections, {})
		eq(data.fl, 0)
		Mock.Advance(1100, 1)
		local hel = beacons("GUILD")
		eq(hel[#hel].fl, 0)
	end)

	it("a guild that cannot be written, an unknown faction and a build without a number do not stop it", function()
		T.boot(function(M) M.player.guild, M.player.faction = ("g"):rep(97), "Neutral" end)
		Mock.Advance(1)
		local data = told(1)
		eq(data.gld, "")
		eq(data.fac, "N")
		deepEq(data.av, { 0, 0, 0 })
		NS.addon.Version = function() return "1.23.456-beta2" end
		Mock.Advance(61)
		deepEq(told(2).av, { 1, 23, 63 })
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- When there is a profile at all, and its version
---------------------------------------------------------------------------------------------------------------------
describe("the profile", function()
	before_boot(config())

	it("waits until the client has said who the player is, and then leaves soon", function()
		T.boot(function(M) M.player.late = { name = true } end)
		Mock.Advance(300, 1)
		falsy(NS.Compat.Player.Identified())
		eq(#Mock.chat.attempts, 0)
		asks("Zed-Stormrage", 2)
		Mock.Advance(5)
		eq(#Mock.chat.attempts, 0)
		isNil(char().profileVersion)
		contains(table.concat(NS.Sync:DebugLines(), "\n"), "none (WAIT)")
		Mock.player.late = nil
		NS.Config:UpdateCharacter()
		Mock.Advance(20)
		eq(#sent("HEL", "GUILD"), 1)
		eq(#sent("HEL", "CHANNEL"), 1)
	end)

	it("waits for the recompute of the login, and is never that of data we may not write", function()
		NS.Ledger.IsRecounted = function() return false end
		Mock.Advance(60)
		eq(#Mock.chat.attempts, 0)
		T.boot(function(M) M.SetSavedVariables{ AzerothPrestigeCharDB = { schema = 99, points = { DEL = 5 } } } end)
		asks("Zed-Stormrage", 1)
		Mock.Advance(300, 1)
		eq(#Mock.chat.attempts, 0)
		eq(NS.Sync.Stats().ignored.READONLY, 1)
	end)

	it("waits for the class, the race and the level, and a trial account tells nothing", function()
		T.boot(function(M) M.player.raceId = nil end)
		Mock.Advance(60)
		eq(#Mock.chat.attempts, 0)
		Mock.player.raceId = 5
		Mock.Advance(90)
		eq(#sent("HEL", "GUILD"), 1)
		T.boot(function(M) M.player.trial = true end)
		asks("Zed-Stormrage", 2)
		hear(BOB)
		Mock.Advance(1200, 1)
		eq(#Mock.chat.attempts, 0)
		notNil(NS.ProfileStore:Get(B), "but it receives")
	end)

	it("is built at most once a minute, whoever asks, and the ledger is read in pieces", function()
		local calls = {}
		for _, what in ipairs({ "Digest", "Summary" }) do
			local real = NS.Ledger[what]
			NS.Ledger[what] = function(self, yield)
				calls[#calls + 1] = what .. " " .. type(yield)
				return real(self, yield)
			end
		end
		for i = 1, 40 do asks(name(i), 1) end
		Mock.Advance(30)
		eq(NS.Sync.Stats().built, 1)
		deepEq({ calls[1], calls[2] }, { "Digest function", "Summary function" })
		for i = 41, 70 do asks(name(i), 1) Mock.Advance(4) end
		truthy(NS.Sync.Stats().built <= 3)
		eq(#sent("PRF"), 70)
	end)

	it("an event that comes while the ledger is read is in the profile, and is not read in one go", function()
		for i = 1, 400 do NS.Ledger:Record("DEL_BOSS", "enc:" .. i, { l = 60 }) end
		local whole = {}
		for _, what in ipairs({ "Digest", "Summary" }) do
			local real = NS.Ledger[what]
			NS.Ledger[what] = function(self, yield)
				whole[#whole + 1] = yield == nil and not NS.Ledger:IsRead() and what or nil
				local late = yield and what == "Summary" and not whole.late
				return real(self, late and function()
					if not whole.late then
						whole.late = true
						NS.Ledger:Record("PAT_FLIGHT", "node:1")
					end
					yield()
				end or yield)
			end
		end
		asks("Zed-Stormrage", 1)
		Mock.Advance(1)
		truthy(whole.late)
		eq(#whole, 0)
	end)

	it("without a digest there is none, and nothing waits for it for ever", function()
		NS.Hash.Short = function() return nil end
		asks("Zed-Stormrage", 1)
		Mock.Advance(1)
		eq(NS.Sync.Stats().ignored.HASH, 1)
		eq(NS.Sync.Stats().built, 0)
	end)

	it("is told in a fight too, and a job that fails does not stop the next", function()
		Mock.Advance(6)   -- ChatThrottleLib holds back after the login
		Mock.SetCombat(true)
		asks("Zed-Stormrage", 1)
		Mock.Advance(1)
		eq(#sent("PRF"), 1)
		Mock.SetCombat(false)
		Mock.Advance(61)
		local real = NS.Ledger.Digest
		NS.Ledger.Digest = function() error("ours") end
		asks("Yan-Stormrage", 1)
		Mock.Advance(1)
		eq(#sent("PRF"), 1)
		eq(NS.Sync.Stats().ignored.ERROR, 1)
		NS.Ledger.Digest = real
		asks("Wes-Stormrage", 1)
		Mock.Advance(1)
		eq(#sent("PRF"), 2)
	end)

	it("has a version that rises when it changes, and at each login", function()
		Mock.Advance(45)
		local v = char().profileVersion
		eq(v, minutes(NOW))
		Mock.Advance(1100, 1)
		eq(beacons("GUILD")[2].v, v, "nothing changed")
		NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		Mock.Advance(70)
		v = char().profileVersion
		eq(v, beacons("GUILD")[3].v)
		truthy(v > minutes(NOW))
		Mock.Reload()
		Mock.Advance(45)
		truthy(char().profileVersion > v, "the others may know a later one than the saved one")
	end)

	it("never has a version that the others refuse", function()
		char().profileVersion = minutes(NOW) + 5000   -- of a clock that was wrong
		Mock.Advance(45)
		eq(char().profileVersion, minutes(now()))
		T.boot()
		char().profileVersion = minutes(NOW) + 1439
		Mock.Advance(45)
		eq(char().profileVersion, minutes(NOW) + 1440)
		T.boot()
		char().profileVersion = "x"
		Mock.Advance(45)
		eq(char().profileVersion, minutes(now()))
		T.boot(function(M) M.SetServerTime(1767225600 - 50) end)
		Mock.Advance(45)
		eq(char().profileVersion, 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The beacons
---------------------------------------------------------------------------------------------------------------------
describe("the beacons", function()
	before_boot(config())

	-- The seconds from the login of the beacons of a place.
	local start
	local function times(dist)
		local out = {}
		for i, e in ipairs(sent("HEL", dist)) do out[i] = e.time - start end
		return out
	end
	before_boot(function(M) start = M.clock.now end)
	local function between(v, low, high, what)
		truthy(v and v >= low - 1 and v <= high + 1, ("%s: %s is not in %d-%d"):format(what or "", tostring(v), low, high))
	end

	it("go to guild and channel 10 to 40 s after the login, then every 12 to 18 minutes", function()
		for _ = 1, 4 do
			T.boot()
			Mock.Advance(3 * 18 * 60 + 60, 1)
			for _, dist in ipairs({ "GUILD", "CHANNEL" }) do
				local at = times(dist)
				between(at[1], 10, dist == "GUILD" and 40 or 50, dist)
				for i = 2, #at do between(at[i] - at[i - 1], 720, 1080, dist) end
				truthy(#at >= 4)
			end
			eq(#sent("HEL"), #sent("HEL", "GUILD") + #sent("HEL", "CHANNEL"), "no group, no beacon there")
		end
	end)

	it("one that cannot leave because the channel is not joined leaves as soon as it is", function()
		T.boot(function(M) M.chat.joinIgnored = true end)
		Mock.Advance(60, 1)
		eq(#sent("HEL", "GUILD"), 1)
		eq(#sent("HEL", "CHANNEL"), 0)
		Mock.chat.joinIgnored = false
		Mock.Advance(70, 1)   -- the third try of Discovery
		eq(#sent("HEL", "CHANNEL"), 1)
		eq(#sent("HEL", "GUILD"), 1, "the others do not go again")
	end)

	it("with no channel at all tries slowly, and with the setting off not at all", function()
		T.boot(function(M) M.chat.joinIgnored = true end)
		local tries = 0
		local real = NS.Discovery.Target
		NS.Discovery.Target = function() tries = tries + 1 return real() end
		Mock.Advance(1800, 1)
		truthy(tries < 20, tries)
		NS.Config:Set("account.settings.net.channel", false)
		Mock.Advance(600, 1)
		tries = 0
		Mock.Advance(1800, 1)
		eq(tries, 0)
		Mock.chat.joinIgnored = false
		NS.Config:Set("account.settings.net.channel", true)
		Mock.Advance(20)
		eq(#sent("HEL", "CHANNEL"), 1, "switched on again")
	end)

	it("follow the interval of the channel, also when it changes after the plan", function()
		Mock.Advance(60)
		eq(#sent("HEL", "CHANNEL"), 1)
		NS.Discovery.Interval = function() return 60 end
		Mock.Advance(40 * 60, 2)
		eq(#sent("HEL", "CHANNEL"), 1)
		truthy(#sent("HEL", "GUILD") >= 3)
		Mock.Advance(40 * 60, 2)
		eq(#sent("HEL", "CHANNEL"), 2)
	end)

	it("without a guild none goes there, and one joined later is told", function()
		T.boot(function(M) M.player.guild = nil end)
		Mock.Advance(600, 1)
		for _, e in ipairs(Mock.chat.attempts) do ne(e.chatType, "GUILD") end
		Mock.player.guild = "Dawn"
		Mock.Advance(1080, 1)
		truthy(#sent("HEL", "GUILD") >= 1)
	end)

	it("a promotion goes out some seconds after the last one, with the new rank, and the next not within a minute", function()
		Mock.Advance(120)
		Mock.chat.ClearSent()
		start = GetTime()
		NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		Mock.Advance(3)
		NS.Ledger:Record("DEL_PROGRESS", "raid:2", { g = 40 })
		Mock.Advance(8)
		eq(#times("GUILD"), 1)
		between(times("GUILD")[1], 8, 8)
		eq(beacons("GUILD")[1].gp, NS.Ledger:GP())
		eq(beacons("GUILD")[1].peak.DEL, NS.Ladder.StepOf(10000))
		eq(#times("CHANNEL"), 1)
		NS.Ledger:Record("DEL_PROGRESS", "raid:3", { g = 40 })
		Mock.Advance(70)
		eq(#times("GUILD"), 2)
		eq(beacons("GUILD")[2].peak.DEL, NS.Ladder.StepOf(15000))
		between(times("GUILD")[2] - times("GUILD")[1], 60, 62)
		eq(beacons("GUILD")[2].gp, NS.Ledger:GP())
	end)

	it("a promotion just after a beacon waits until the profile can have it", function()
		Mock.Advance(45)
		eq(#sent("HEL", "GUILD"), 1)
		NS.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		Mock.Advance(65)
		eq(#sent("HEL", "GUILD"), 2)
		eq(beacons("GUILD")[2].gp, 5000)
	end)

	it("a promotion of simulated points says nothing, and the next beacon still comes in time", function()
		Mock.Advance(120)
		NS.Ledger:Record("DEL_PROGRESS", "sim:1", { g = 40 }, { src = "SIM" })
		Mock.Advance(120)
		eq(#sent("HEL", "GUILD"), 1)
		Mock.Advance(1000, 1)
		eq(#sent("HEL", "GUILD"), 2)
	end)

	it("a group hears us when we enter and when somebody does, never twice in a minute", function()
		Mock.Advance(120)
		start = GetTime()
		Mock.group.Set{ members = { { name = "Ally" } } }
		Mock.Advance(12)
		eq(#times("PARTY"), 1)
		between(times("PARTY")[1], 3, 10)
		Mock.Fire("GROUP_ROSTER_UPDATE")
		Mock.group.Set{ members = { { name = "Ally" }, { name = "Other" } } }
		Mock.Advance(30)
		eq(#times("PARTY"), 1)
		Mock.Advance(40)
		eq(#times("PARTY"), 2)
		between(times("PARTY")[2] - times("PARTY")[1], 60, 62)
		Mock.group.Set{ members = { { name = "Ally" } } }
		Mock.Advance(90)
		eq(#times("PARTY"), 2, "who leaves is no reason")
		Mock.group.instance = true
		Mock.group.Set{ members = { { name = "X" }, { name = "Y" }, { name = "Z" } } }
		Mock.Advance(12)
		eq(#times("INSTANCE_CHAT"), 1)
		Mock.group.Leave()
		Mock.Advance(1200, 1)
		eq(#times("INSTANCE_CHAT"), 1)
		eq(#times("GUILD"), 2, "the other places go on as planned")
	end)

	it("one lost in a long fight leaves when the lockdown ends", function()
		Mock.Advance(5)
		Mock.chat.lockdown = true
		Mock.Advance(900, 1)
		eq(#sent(), 0)
		Mock.chat.lockdown = false
		Mock.Advance(70, 1)
		eq(#sent("HEL", "GUILD"), 1)
		eq(#sent("HEL", "CHANNEL"), 1)
	end)

	it("one that the client refuses is tried more and more slowly", function()
		Mock.chat.forceResult = 9
		Mock.Advance(1800, 1)
		truthy(#Mock.chat.attempts >= 10 and #Mock.chat.attempts <= 30, #Mock.chat.attempts)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The questions
---------------------------------------------------------------------------------------------------------------------
describe("the questions", function()
	before_boot(config())

	-- The most messages of a kind in any `seconds` seconds.
	local function most(list, seconds)
		local best = 0
		for i, e in ipairs(list) do
			local n = 0
			for j = i, #list do if list[j].time < e.time + seconds - 0.01 then n = n + 1 end end
			best = math.max(best, n)
		end
		return best
	end

	local function key(i) return name(i) .. "-Forever" end
	-- In a raid with the players 1 to n (and Bob, when he is one), who are only messages.
	local function enter(n, bob)
		local members = bob and { { name = BOB } } or {}
		for i = 1, n do members[#members + 1] = { name = name(i) } end
		Mock.group.Set{ raid = true, members = members }
	end
	local function level(e) return NS.Codec.Decode(e.text, now()).data.want end

	it("no beacon of the guild or of the channel starts one: it is enough for the badge (D-61)", function()
		Mock.Advance(60)
		for i = 1, 100 do hear(name(i), i, i % 2 == 0 and "GUILD" or "CHANNEL", { peak = each(7, true) }) end
		Mock.Advance(300, 1)
		for i = 1, 100 do hear(name(i), 1000 + i, i % 2 == 0 and "GUILD" or "CHANNEL", { peak = each(8, true) }) end
		Mock.Advance(300, 1)
		eq(#sent("PRQ"), 0)
		eq(NS.Sync.Stats().wanted, 0)
		for i = 1, 100 do eq(NS.ProfileStore:Get(key(i)).peak.DEL, 8) end
	end)

	it("a raid of 40 at once: one every 2 s, 15 open at most, each once and once more when they do not answer", function()
		Mock.Advance(60)
		enter(39)
		for i = 1, 39 do hear(name(i), i, "RAID") end
		local highest = 0
		for _ = 1, 400 do
			Mock.Advance(1, 0.5)
			highest = math.max(highest, NS.Sync.Stats().open)
		end
		local list = sent("PRQ")
		eq(#list, 78)
		for i = 1, 39 do eq(sentTo(name(i), "PRQ"), 2) end
		eq(most(list, 2), 1)
		truthy(most(list, 60) <= 30)
		eq(highest, 15)
		for _, e in ipairs(list) do eq(level(e), 1) end
		for i = 1, 39 do hear(name(i), 100 + i, "RAID") end
		Mock.Advance(900, 1)
		eq(#sent("PRQ"), 78, "nobody is asked a third time")
	end)

	it("a raid is asked in an order of our own, or everybody in it would ask the same player at once", function()
		Mock.Advance(60)
		enter(39)
		for i = 1, 39 do hear(name(i), i, "RAID") end
		local answers = 0
		for _ = 1, 100 do   -- everybody answers, so that the order is the one of the first questions
			Mock.Advance(1, 0.5)
			local list = sent("PRQ")
			for i = answers + 1, #list do answer(list[i].target) end
			answers = #list
		end
		local number, up, down = {}, 0, 0
		for i = 1, 39 do number[name(i)] = i end
		local list = sent("PRQ")
		eq(#list, 39)
		for i = 3, #list do   -- the first left alone, when nobody else was known
			if number[list[i].target] > number[list[i - 1].target] then up = up + 1 else down = down + 1 end
		end
		truthy(up >= 8 and down >= 8, ("%d after one heard before, %d after one heard later"):format(up, down))
	end)

	it("of the group once for each stay of ours: a new hash asks nothing, nor does who comes back", function()
		Mock.Advance(60)
		enter(1, true)
		hear(BOB, 5, "RAID")
		hear(name(1), 5, "RAID")
		Mock.Advance(5)
		answer(BOB)
		answer(name(1))
		eq(#sent("PRQ"), 2)
		Mock.Advance(300, 1)
		hear(BOB, 6, "RAID")
		Mock.Advance(60)
		eq(sentTo(BOB, "PRQ"), 1, "the badge is new, the head is the one of when we met")
		truthy(NS.ProfileStore:Get(B).stale)
		enter(1)
		Mock.Advance(5)
		enter(1, true)
		hear(BOB, 6, "RAID")
		Mock.Advance(60)
		eq(sentTo(BOB, "PRQ"), 1, "they came back: the same stay of ours")
		Mock.group.Leave()
		Mock.Advance(5)
		enter(1, true)
		hear(BOB, 6, "RAID")
		hear(name(1), NS.ProfileStore:Get(key(1)).h, "RAID")
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 2, "we met again")
		eq(sentTo(name(1), "PRQ"), 1, "with nothing new")
	end)

	it("a raid where players come and go, with points that change, asks only who is new", function()
		Mock.Advance(60)
		enter(20)
		for i = 1, 20 do hear(name(i), i, "RAID") end
		for _ = 1, 60 do
			Mock.Advance(1, 0.5)
			for i = 1, 20 do
				if sentTo(name(i), "PRQ") == 1 and not (NS.ProfileStore:Get(key(i)) or {}).head then answer(name(i)) end
			end
		end
		eq(#sent("PRQ"), 20)
		for round = 1, 5 do   -- one leaves, another enters, and everybody says their new points again
			enter(19)
			Mock.Advance(10)
			Mock.group.Set{ raid = true, members = (function()
				local list = {}
				for i = 1, 19 do list[i] = { name = name(i) } end
				list[20] = { name = name(30 + round) }
				return list
			end)() }
			for i = 1, 19 do hear(name(i), 1000 * round + i, "RAID") end
			hear(name(30 + round), 1, "RAID")
			Mock.Advance(20)
			answer(name(30 + round))
			Mock.Advance(60)
			eq(#sent("PRQ"), 20 + round)
		end
		for i = 1, 20 do eq(sentTo(name(i), "PRQ"), 1) end
	end)

	it("a party that becomes a raid is the same stay, and in another group only those we have not met are asked", function()
		Mock.Advance(60)
		Mock.group.Set{ members = { { name = BOB } } }
		hear(BOB, 5, "PARTY")
		Mock.Advance(3)
		answer(BOB)
		enter(3, true)
		hear(BOB, 6, "RAID")
		for i = 1, 3 do hear(name(i), i, "RAID") end
		Mock.Advance(10)
		for i = 1, 3 do answer(name(i)) end
		eq(sentTo(BOB, "PRQ"), 1)
		eq(#sent("PRQ"), 4)
		Mock.EnterInstance{ instanceID = 9001, type = "pvp" }   -- straight into a battleground, where the others are not
		Mock.group.instance = true
		Mock.group.Set{ raid = true, members = { { name = name(11) }, { name = name(12) } } }
		for i = 11, 12 do hear(name(i), i, "INSTANCE_CHAT") end
		Mock.Advance(10)
		eq(#sent("PRQ"), 6)
		for i = 11, 12 do eq(sentTo(name(i), "PRQ"), 1) end
	end)

	it("of the group also when the guild told us the same before, and none to who left it with us", function()
		Mock.Advance(60)
		hear(BOB, 5, "GUILD")
		enter(20, true)
		hear(BOB, 5, "RAID")
		Mock.Advance(1)
		eq(sentTo(BOB, "PRQ"), 1)
		for i = 1, 20 do hear(name(i), i, "RAID") end
		Mock.Advance(7)
		local n = #sent("PRQ")
		truthy(n >= 4 and n <= 5, n)
		Mock.group.Leave()
		Mock.Advance(200, 1)
		eq(#sent("PRQ"), n)
		eq(NS.Sync.Stats().wanted, 0)
	end)

	it("a profile opened goes before a row of a page, and both before the group", function()
		Mock.Advance(60)
		enter(39)
		for i = 1, 39 do hear(name(i), i, "RAID") end
		hear("Row-Stormrage", 1)
		hear("Opened-Stormrage", 1)
		Mock.Advance(5, 0.5)
		local n = #sent("PRQ")
		truthy(NS.Sync:Want("Row-Stormrage-Forever", 1))
		truthy(NS.Sync:Want("Opened-Stormrage-Forever", 2))
		Mock.Advance(4, 0.5)
		local list = sent("PRQ")
		eq(list[n + 1].target, "Opened-Stormrage")
		eq(level(list[n + 1]), 2)
		eq(list[n + 2].target, "Row-Stormrage")
		eq(level(list[n + 2]), 1)
	end)

	it("one of the group who did not answer is asked at once when their profile is opened", function()
		Mock.Advance(60)
		enter(0, true)
		hear(BOB, 5, "RAID")
		Mock.Advance(33)
		eq(NS.Sync.Stats().failed.TIMEOUT, 1)
		eq(NS.Sync.Stats().wanted, 1, "waits for its second question")
		deepEq({ NS.Sync:Want(B, 2) }, { true })
		Mock.Advance(3)
		eq(sentTo(BOB, "PRQ"), 2)
		eq(level(sent("PRQ")[2]), 2)
	end)

	it("the same hash again asks nothing of a row, a new one asks", function()
		Mock.Advance(60)
		hear(BOB, 5)
		truthy(NS.Sync:Want(B, 1))
		eq(#sent("PRQ"), 1)
		local data = answer(BOB)
		falsy(NS.ProfileStore:Get(B).stale)
		local hash = NS.Codec.HeadHash(data)
		Mock.Advance(600, 1)
		hear(BOB, hash)
		deepEq({ NS.Sync:Want(B, 1) }, { false, "FRESH" })
		hear(BOB, hash + 1)
		deepEq({ NS.Sync:Want(B, 1) }, { true })
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 2)
	end)

	it("who answered is not asked again before they would answer: 30 s the head, 2 minutes the whole", function()
		Mock.Advance(60)
		hear(BOB, 5)
		NS.Sync:Want(B, 1)
		answer(BOB)
		hear(BOB, 6, nil, { v = minutes(now()) + 1 })
		truthy(NS.Sync:Want(B, 1))
		Mock.Advance(25)
		eq(sentTo(BOB, "PRQ"), 1)
		Mock.Advance(10)
		eq(sentTo(BOB, "PRQ"), 2)
		truthy(NS.Sync:Want(B, 2))
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 2, "one question at a time for each player")
		answer(BOB)
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 3)
		eq(level(sent("PRQ")[3]), 2)
	end)

	it("who does not answer a page is left alone for 10 minutes", function()
		Mock.Advance(60)
		hear(BOB, 5)
		NS.Sync:Want(B, 1)
		Mock.Advance(40)
		deepEq({ NS.Sync:Want(B, 2) }, { false, "SILENT" })
		Mock.Advance(500, 1)
		eq(sentTo(BOB, "PRQ"), 1, "the second question is only for the group")
		Mock.Advance(120, 1)
		deepEq({ NS.Sync:Want(B, 2) }, { true })
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 2)
	end)

	-- What the bus says of the end of the questions about Bob.
	local function endings()
		local list = {}
		NS.Bus:On("PROFILE_QUESTION_ENDED", function(who, why) if who == B then list[#list + 1] = why or "answered" end end)
		return list
	end

	it("nor does a question that waited behind the one they did not answer leave, and who waits is told once", function()
		for _, first in ipairs({ 1, 2 }) do
			T.boot(config())
			Mock.Advance(60)
			local told = endings()
			hear(BOB, 5)
			truthy(NS.Sync:Want(B, first))
			Mock.Advance(1)
			deepEq({ NS.Sync:Want(B, 2) }, { true })
			Mock.Advance(rates().WAIT[first] - 2)
			truthy(NS.Sync:Asking(B))
			deepEq(told, {})
			Mock.Advance(3)
			falsy(NS.Sync:Asking(B))
			deepEq(told, { "TIMEOUT" })
			eq(NS.Sync.Stats().wanted, 0)
			deepEq({ NS.Sync:Want(B, 2) }, { false, "SILENT" })
			Mock.Advance(rates().SILENT - 10, 1)
			eq(sentTo(BOB, "PRQ"), 1)
			Mock.Advance(10)
			deepEq({ NS.Sync:Want(B, 2) }, { true }, "after the wait, as always")
			eq(sentTo(BOB, "PRQ"), 2)
			deepEq(told, { "TIMEOUT" })
		end
	end)

	it("the same when the client refuses to write to them, not when our own lockdown kept the question", function()
		Mock.Advance(60)
		local told = endings()
		hear(BOB, 5)
		Mock.chat.lockdown = true
		NS.Sync:Want(B, 1)
		NS.Sync:Want(B, 2)
		Mock.chat.QueueResults(12)
		Mock.chat.lockdown = false
		Mock.Advance(10)
		eq(NS.Sync.Stats().failed.REFUSED, 1)
		deepEq(told, { "REFUSED" })
		eq(NS.Sync.Stats().asked, 1)
		deepEq({ NS.Sync:Want(B, 2) }, { false, "SILENT" })
		Mock.Advance(rates().SILENT, 1)
		hear(BOB, 5)
		Mock.chat.lockdown = true
		NS.Sync:Want(B, 1)
		NS.Sync:Want(B, 2)
		Mock.Advance(125)
		eq(NS.Sync.Stats().failed.EXPIRED, 1)
		truthy(NS.Sync:Asking(B), "the second one goes on")
		deepEq(told, { "REFUSED" })
	end)

	it("one of the group whose profile is opened while the first question is out is asked at once, then left alone", function()
		Mock.Advance(60)
		local told = endings()
		enter(0, true)
		hear(BOB, 5, "RAID")
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 1)
		deepEq({ NS.Sync:Want(B, 2) }, { true })
		Mock.Advance(28)
		eq(sentTo(BOB, "PRQ"), 2, "the second try of the group, for the whole")
		eq(level(sent("PRQ")[2]), 2)
		deepEq(told, {})
		Mock.Advance(rates().WAIT[2] + 5)
		deepEq(told, { "TIMEOUT" })
		Mock.Advance(rates().SILENT - 10, 1)
		eq(sentTo(BOB, "PRQ"), 2)
	end)

	it("one met again in another group while the question is out has the second one after its wait", function()
		Mock.Advance(60)
		enter(0, true)
		hear(BOB, 5, "RAID")
		Mock.Advance(2)
		Mock.group.Leave()
		enter(0, true)
		hear(BOB, 5, "RAID")
		eq(NS.Sync.Stats().wanted, 1)
		Mock.Advance(rates().WAIT[1] + rates().SECOND[1] - 5)
		eq(sentTo(BOB, "PRQ"), 1)
		Mock.Advance(rates().SECOND[2] - rates().SECOND[1] + 5)
		eq(sentTo(BOB, "PRQ"), 2)
		Mock.Advance(400, 1)
		eq(sentTo(BOB, "PRQ"), 2, "the second is the last")
	end)

	it("one of the group whose question waited behind one of a page is asked at a beacon after the wait", function()
		Mock.Advance(60)
		hear(BOB, 5)
		NS.Sync:Want(B, 1)
		enter(0, true)
		hear(BOB, 5, "RAID")
		eq(NS.Sync.Stats().wanted, 1)
		Mock.Advance(35)
		eq(NS.Sync.Stats().wanted, 0)
		hear(BOB, 5, "RAID")
		Mock.Advance(rates().SILENT, 1)
		eq(sentTo(BOB, "PRQ"), 1)
		hear(BOB, 5, "RAID")
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 2)
	end)

	it("a question that our own lockdown kept is not their fault, and the group is asked after it", function()
		Mock.Advance(60)
		enter(1, true)
		Mock.chat.lockdown = true
		hear(BOB, 5)
		hear(name(1), 5, "RAID")
		NS.Sync:Want(B, 1)
		Mock.Advance(130)
		eq(NS.Sync.Stats().failed.EXPIRED, 2)
		Mock.chat.lockdown = false
		deepEq({ NS.Sync:Want(B, 1) }, { true })
		Mock.Advance(130)
		truthy(sentTo(BOB, "PRQ") >= 1)
		truthy(sentTo(name(1), "PRQ") >= 1)
	end)

	it("one of the group not heard for long, in a long lockdown, is asked at their next beacon there", function()
		Mock.Advance(60)
		enter(0, true)
		Mock.chat.lockdown = true
		hear(BOB, 5, "RAID")
		Mock.Advance(25 * 60, 2)
		Mock.chat.lockdown = false
		Mock.Advance(300, 1)
		eq(sentTo(BOB, "PRQ"), 0)
		hear(BOB, 5, "RAID")
		Mock.Advance(5)
		eq(sentTo(BOB, "PRQ"), 1)
	end)

	it("only those heard in the last 20 minutes, and never one of ours", function()
		Mock.Advance(60)
		deepEq({ NS.Sync:Want(B, 2) }, { false, "UNHEARD" })
		deepEq({ NS.Sync:Want(A, 2) }, { false, "MINE" })
		deepEq({ NS.Sync:Want("Bob", 2) }, { false, "KEY" })
		for _, wrong in ipairs({ 0, 3, "1", false }) do deepEq({ NS.Sync:Want(B, wrong) }, { false, "LEVEL" }) end
		hear(BOB, 5)
		Mock.Advance(19 * 60, 2)
		truthy(NS.Sync:Want(B, 2))
		Mock.Advance(3)
		eq(sentTo(BOB, "PRQ"), 1)
		answer(BOB)
		Mock.Advance(21 * 60, 2)
		deepEq({ NS.Sync:Want(B, 2) }, { false, "UNHEARD" })
	end)

	it("of a player who keeps the detail for themself only the head is asked", function()
		Mock.Advance(60)
		hear(BOB, 5, "CHANNEL", { fl = 0 })
		NS.Sync:Want(B, 2)
		Mock.Advance(5)
		eq(#sent("PRQ"), 1)
		eq(level(sent("PRQ")[1]), 1)
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The answers
---------------------------------------------------------------------------------------------------------------------
describe("the answers", function()
	before_boot(config())

	local function pieces()
		local n = {}
		for _, e in ipairs(Mock.chat.SentWithPrefix(PREFIX)) do
			if e.chatType == "WHISPER" then n[#n + 1] = e end
		end
		return n
	end
	local function play()
		for _, id in ipairs(NS.Ruleset.RuleIds(1)) do
			local c = {}
			for k, v in pairs(NS.Ruleset.Rule(1, id).sample or {}) do c[k] = v end
			for i = 1, 3 do NS.Ledger:Record(id, "x:" .. i, c) end
		end
		Mock.Advance(20)
	end

	it("have the number of their question, and go only to who asked", function()
		Mock.Advance(20)
		asks(BOB, 1, 77)
		Mock.Advance(1)
		local list = sent("PRF")
		eq(#list, 1)
		eq(list[1].target, BOB)
		eq(list[1].dist, "WHISPER")
		eq(NS.Codec.Decode(list[1].text, now()).seq, 77)
	end)

	it("one player: a head every 30 s and a whole every 2 minutes, however often they ask", function()
		play()
		for i = 1, 100 do   -- 20 questions a minute: under the limit of the Router
			asks(BOB, i % 2 + 1, i)
			Mock.Advance(3)
		end
		local heads, wholes = 0, 0
		for _, e in ipairs(sent("PRF")) do
			if e.target == BOB then
				if e.text:find("^1PRF") then heads = heads + 1 else wholes = wholes + 1 end
			end
		end
		truthy(heads >= 8 and heads <= 10, heads)
		eq(wholes, 3)
		truthy(NS.Sync.Stats().ignored.OFTEN > 80)
	end)

	it("everybody together: 50 pieces a minute", function()
		play()
		for round = 1, 3 do
			for i = 1, 180 do asks(name(i), 2, i) end
			Mock.Advance(70)
		end
		local list, highest = pieces(), 0
		truthy(#list > 50)
		for i, e in ipairs(list) do
			local n = 0
			for j = i, #list do if list[j].time < e.time + 59 then n = n + 1 end end
			highest = math.max(highest, n)
		end
		truthy(highest <= 50, highest)
		truthy(highest > 40, highest)
		truthy(NS.Sync.Stats().ignored.MANY > 300)
	end)

	it("the report has numbers and no name", function()
		Mock.Advance(60)
		hear(BOB, 5)
		NS.Sync:Want(B, 1)
		asks("Zed-Stormrage", 2)
		Mock.Advance(5)
		local text = table.concat(NS.Net:DebugLines(), "\n")
		contains(text, "my profile: version ")
		contains(text, "beacons: CHANNEL 1, GUILD 1; next: GUILD in ")
		contains(text, "questions: 1 asked, 0 answered, 1 open, 0 waiting")
		contains(text, "answers: 1 sent, 0 for a witness, ignored: none")
		for _, word in ipairs({ "Bob", "Zed", "Stormrage", "Testchar" }) do falsy(text:find(word, 1, true), word) end
		for _, line in ipairs(NS.Timers:DebugLines()) do falsy(line:find("Bob", 1, true)) end
	end)
end)
