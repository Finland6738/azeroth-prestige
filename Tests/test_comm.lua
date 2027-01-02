-- Network/Comm.lua (M4.3, SPEC-06 §12.1): the queue that waits for the end of the chat lockdown, its lives, keys, limit and
-- retries, and the questions with their answers.

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local OTHERS = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false, ui = false,
	celebrations = false }

local function with(switches)
	before_boot(function(M)
		M.features = {}
		for name, on in pairs(OTHERS) do M.features[name] = on end
		for name, on in pairs(switches) do M.features[name] = on end
		M.SetServerTime(NOW)
		M.player.guild = "The Guild"
		M.player.realm, M.player.surname = "", "Ashgrove"   -- WoW Forever
		M.world.afterLoad = function(ns) ns.Sync.Start = function() end end   -- its beacons and questions: test_sync.lua
	end)
end

local function each(value, global)
	local t = {}
	for _, cat in ipairs(CATS) do t[cat] = value end
	if global then t.GP = value end
	return t
end
local function hel(gp)
	return { v = 526000, rv = 1, gp = gp or 7, peak = each(3, true), fc = 0, vr = 50, h = 9, fl = 2, av = { 0, 4, 0 } }
end
local function att(i) return { t = NOW + (i or 0), k = { "enc:1234" } } end
local function head(key, size)
	return { key = key, v = 526000, rv = 1, cr = NOW, pts = each(5), peak = each(3, true), gp = 7, fc = 0, vr = 50,
		vrc = each(1), cls = 8, race = 25, lvl = 60, fac = "H", gld = ("g"):rep(size or 5), fl = 2, av = { 0, 4, 0 },
		dn = 3, dh = "0123456789abcdef", sections = {} }
end
local function prf(key)   -- a long one: more than one piece
	local data = head(key, 96)
	data.sections.K = {}
	data.sections.S = {}
	for i = 1, 64 do data.sections.S[i] = { r = ("A_LONG_RULE_NAME_%d"):format(i), n = i, pp = i, pv = 0 } end
	return data
end

local Net, Chat
local JAINA = "Jaina-Stormrage"

-- Another player is heard: the only way to have somebody to whisper to.
local function hear(sender)
	truthy(Mock.chat.Receive("AZPRES", NS.Codec.Encode("HEL", 0, hel()), "GUILD", sender))
end
-- After the login and the first seconds, in which ChatThrottleLib holds back; the prefixes of the library's own are none.
local function ready()
	Net, Chat = NS.Net, Mock.chat
	Mock.Advance(20)
	hear(JAINA)
end
local function sent() return #Chat.SentWithPrefix("AZPRES") end
local function attempts() return #Chat.attempts end
local function dropped(why) return Net.Stats().dropped[why] or 0 end
local function waits() return NS.Timers:Waiting("net.queue") == true end

describe("with the switch network off", function()
	with({ network = false })

	it("no prefix, channel, listener or timer exists, nothing leaves and nothing is saved", function()
		local saved = { #AzerothPrestigeDB, next(AzerothPrestigeDB.settings or {}) }
		Mock.Advance(60)
		falsy(C_ChatInfo.IsAddonMessagePrefixRegistered("AZPRES"))
		deepEq(Mock.chat.joins, {})
		eq(NS.Bus:Count("CONFIG_CHANGED"), 0)
		NS.Timers:Cancel("played.count")   -- of Core/Played.lua, which every session has
		eq(NS.Timers:DebugLines()[1], "Timers: 0 waiting, 0 error(s)")
		falsy(NS.Net:IsOn())
		for _, kind in ipairs({ "HEL", "ATT", "PRQ" }) do
			deepEq({ NS.Net:Send(kind, hel(), "GUILD") }, { false, "OFF" }, kind)
		end
		deepEq({ NS.Net:Ask("PRQ", { want = 1 }, JAINA, 30, function() end) }, { false, "OFF" })
		falsy(Mock.chat.Receive("AZPRES", "1HEL00", "GUILD", JAINA))
		NS.Config:Set("account.settings.net.channel", false)
		NS.Config:Set("account.settings.net.channel", true)
		Mock.Advance(60)
		eq(#Mock.chat.attempts, 0)
		deepEq(Mock.chat.joins, {})
		deepEq(NS.Net:DebugLines(), { "off" })
		deepEq(saved, { 0, nil })
		falsy(ChatThrottleLib.Frame:IsShown())
	end)

	it("one more listener waits for the restrictions when it is on, and none when it is off", function()
		local off = NS.Bus:Count("RESTRICTIONS_CHANGED")
		T.boot(function(M) M.features.network = true end)
		eq(NS.Bus:Count("RESTRICTIONS_CHANGED"), off + 1)
		truthy(C_ChatInfo.IsAddonMessagePrefixRegistered("AZPRES"))
	end)
end)

describe("sending", function()
	with({ network = true })

	it("registers the prefix once, with the limits of SPEC-06 §12.6", function()
		ready()
		deepEq(Net.OPTIONS, { maxBytes = 6144, timeout = 120, maxStreams = 64 })
		Net:Start()
		truthy(Net:IsOn())
		eq(#Mock.errors, 0)
	end)

	it("is off when the client refuses the prefix, and the channel is not joined", function()
		T.boot(function(M) M.chat.maxPrefixes = 0 end)
		Mock.Advance(20)
		falsy(NS.Net:IsOn())
		deepEq({ NS.Net:Send("HEL", hel(), "GUILD") }, { false, "OFF" })
		eq(NS.Net:DebugLines()[1], "prefix refused: refused (3)")
		deepEq(Mock.chat.joins, {})
	end)

	it("is on when the client has the prefix already, as after another addon asked for it", function()
		T.boot(function() C_ChatInfo.RegisterAddonMessagePrefix("AZPRES") end)
		Mock.Advance(20)
		truthy(NS.Net:IsOn())
		eq(#Mock.errors, 0)
	end)

	it("sends nothing of its own", function()
		ready()
		Mock.Advance(1800, 5)
		eq(attempts(), 0)
		falsy(waits())
	end)

	it("a message leaves at once when nothing holds it, and no timer stays", function()
		ready()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		eq(sent(), 1)
		local m = Chat.sent[1]
		eq(m.message, NS.Codec.Encode("HEL", 0, hel()))
		eq(m.chatType, "GUILD")
		falsy(waits())
		deepEq(Net.Stats().types, { HEL = 1 })
		deepEq(Net.Stats().results, { ["0"] = 1 })
	end)

	it("the channel of the realm is a number asked at the moment of sending", function()
		ready()
		eq(GetChannelName("AzPrestige1"), 1)
		truthy(Net:Send("HEL", hel(), "CHANNEL", "a target of ours"))
		eq(Chat.sent[1].target, 1)
		Chat.lockdown = true
		truthy(Net:Send("HEL", hel(), "CHANNEL"))
		Chat.channels[4], Chat.channels[1] = Chat.channels[1], "General"   -- the client gave it another number
		Chat.lockdown = false
		Mock.Advance(6)
		eq(Chat.sent[2].target, 4)
	end)

	it("refuses what cannot leave, and says why", function()
		ready()
		for _, case in ipairs({
			{ "HEL", hel(), "WHISPER", JAINA, "CHANNEL" }, { "HEL", hel(), "SAY", nil, "CHANNEL" },
			{ "HEL", hel(), nil, nil, "CHANNEL" }, { "ATT", att(), "GUILD", nil, "CHANNEL" },
			{ "PRF", head("A-B"), "GUILD", nil, "CHANNEL" },
			{ "PRQ", { want = 1 }, "WHISPER", JAINA, "QUESTION" }, { "ATQ", {}, "WHISPER", JAINA, "QUESTION" },
			{ "XYZ", {}, "GUILD", nil, "TYPE" }, { 7, {}, "GUILD", nil, "TYPE" }, { nil, {}, "GUILD", nil, "TYPE" },
			{ "HEL", {}, "GUILD", nil, "RANGE" }, { "HEL", nil, "GUILD", nil, "RANGE" },
		}) do
			local ok, why = Net:Send(case[1], case[2], case[3], case[4])
			eq(ok, false, tostring(case[1]))
			eq(why, case[5], tostring(case[1]) .. " " .. tostring(case[3]))
		end
		eq(Net:Send("ATA", { a = 1 }, "WHISPER", JAINA), false, "an answer without the number of its question")
		eq(attempts(), 0)
	end)

	it("whispers only to the text of a sender heard in this session, never to a name made by us", function()
		ready()
		for _, target in ipairs({ "Thrall-Stormrage", "Jaina", "jaina-stormrage", "Jaina Stormrage", "", 7, false,
			"Jaina-Stormrage " }) do
			deepEq({ Net:Send("ATA", { a = 1 }, "WHISPER", target or nil, 5) }, { false, "NO_TARGET" }, tostring(target))
			deepEq({ Net:Ask("PRQ", { want = 1 }, target or nil, 30, function() end) }, { false, "NO_TARGET" })
		end
		truthy(Net:Send("ATA", { a = 1 }, "WHISPER", JAINA, 5))
		eq(Chat.sent[1].target, JAINA)
	end)

	it("no wrong argument raises", function()
		ready()
		local odd = { 0, -1, 0 / 0, true, "", "x", {}, function() end, Mock.SECRET }
		for _, a in ipairs(odd) do
			for _, b in ipairs(odd) do
				Net:Send(a, b, a, b, a)
				Net:Send("HEL", a, b, a, b)
				Net:Send("PRF", a, "WHISPER", JAINA, b)
				Net:Ask(a, b, a, b, a)
				Net:Ask("PRQ", a, JAINA, 30, b)
				Net:Ask("PRQ", a, JAINA, b, function() end)
			end
		end
		eq(#Mock.errors, 0)
		eq(attempts(), 0)
	end)
end)

describe("the lockdown", function()
	with({ network = true })

	it("holds everything, also when no event said that it began, and the queue empties when it ends with no event", function()
		ready()
		Mock.group.Set{ members = { { name = "Ally" } } }
		Chat.lockdown = true
		truthy(Net:Send("HEL", hel(), "GUILD"))
		truthy(Net:Send("ATT", att(), "PARTY"))
		Mock.Advance(60)
		eq(attempts(), 0, "not even tried")
		eq(Net.Stats().waiting, 2)
		truthy(waits())
		Chat.lockdown = false
		Mock.Advance(6)
		eq(sent(), 2)
		eq(Net.Stats().waiting, 0)
		falsy(waits(), "no timer with an empty queue")
	end)

	it("empties at once when an event says that it ended", function()
		ready()
		Chat.lockdown = true
		Mock.Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
		truthy(Net:Send("HEL", hel(), "GUILD"))
		eq(attempts(), 0)
		Chat.lockdown = false
		Mock.Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
		eq(sent(), 1)
	end)

	it("counts as on while the client does not say", function()
		for _, how in ipairs({ "secret", "raises" }) do
			T.boot()
			ready()
			local original = C_ChatInfo.InChatMessagingLockdown
			if how == "secret" then
				Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", true)
			else
				C_ChatInfo.InChatMessagingLockdown = function() error("no answer") end
			end
			truthy(Net:Send("HEL", hel(), "GUILD"))
			Mock.Advance(60)
			eq(attempts(), 0, how)
			if how == "secret" then
				Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", false)
			else
				C_ChatInfo.InChatMessagingLockdown = original
			end
			Mock.Advance(6)
			eq(sent(), 1, how)
		end
	end)

	it("on a client without the function there is none to ask about, and the result of the message still counts", function()
		ready()
		C_ChatInfo.InChatMessagingLockdown = nil
		Chat.QueueResults(11)
		truthy(Net:Send("HEL", hel(), "GUILD"))
		eq(sent(), 0)
		Mock.Advance(6)
		eq(sent(), 1)
	end)

	it("is asked before each message, not once for all of them", function()
		ready()
		Chat.lockdown = true
		truthy(Net:Send("HEL", hel(), "GUILD"))
		truthy(Net:Send("HEL", hel(), "CHANNEL"))
		Chat.lockdown = false
		local send = C_ChatInfo.SendAddonMessage
		C_ChatInfo.SendAddonMessage = function(...)
			local result = send(...)
			Chat.lockdown = true   -- it begins with the first message
			return result
		end
		Mock.Advance(30)
		eq(attempts(), 1)
		eq(Net.Stats().waiting, 1)
	end)
end)

describe("a trial account", function()
	with({ network = true })

	it("sends nothing and receives everything", function()
		T.boot(function(M) M.player.trial = true end)
		ready()
		deepEq({ Net:Send("HEL", hel(), "GUILD") }, { false, "TRIAL" })
		deepEq({ Net:Ask("PRQ", { want = 1 }, JAINA, 30, function() end) }, { false, "TRIAL" })
		eq(NS.Router.Stats().accepted.HEL, 1)
		eq(attempts(), 0)
	end)

	it("found out late also empties the queue; no answer of the client does not count as one", function()
		ready()
		Chat.lockdown = true
		truthy(Net:Send("HEL", hel(), "GUILD"))
		Mock.player.trial = true
		Chat.lockdown = false
		Mock.Advance(6)
		eq(attempts(), 0)
		eq(dropped("TRIAL"), 1)
		falsy(waits())
		IsTrialAccount, IsVeteranTrialAccount = nil, nil
		Mock.player.trial = false
		truthy(Net:Send("HEL", hel(), "GUILD"))
		eq(sent(), 1)
	end)
end)

describe("the queue", function()
	with({ network = true })

	local function locked()
		ready()
		Mock.group.Set{ members = { { name = "Ally" } } }
		Chat.lockdown = true
	end
	local function unlock()
		Chat.lockdown, Chat.throttle = false, false
		Mock.Advance(30, 0.1)
	end

	it("keeps a beacon 5 minutes, an attestation 30, an answer 2", function()
		locked()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		truthy(Net:Send("ATT", att(), "PARTY"))
		truthy(Net:Send("ATA", { a = 1 }, "WHISPER", JAINA, 1))
		Mock.Advance(115, 1)
		eq(dropped("EXPIRED"), 0)
		Mock.Advance(10, 1)
		eq(dropped("EXPIRED"), 1)
		Mock.Advance(170, 1)
		eq(dropped("EXPIRED"), 1)
		Mock.Advance(10, 1)
		eq(dropped("EXPIRED"), 2)
		Mock.Advance(1485, 1)
		eq(Net.Stats().waiting, 1, "1 790 s: the attestation is still there")
		Mock.Advance(15, 1)
		eq(Net.Stats().waiting, 0)
		falsy(waits())
		unlock()
		eq(attempts(), 0)
	end)

	it("a newer message with the same key takes the place of the one that waits", function()
		locked()
		hear("Thrall-Stormrage")
		for i = 1, 3 do truthy(Net:Send("HEL", hel(i), "GUILD")) end
		truthy(Net:Send("HEL", hel(4), "PARTY"))
		truthy(Net:Send("ATT", att(1), "PARTY"))
		truthy(Net:Send("ATT", att(2), "PARTY"))
		truthy(Net:Send("ATT", att(2), "PARTY"))
		for i = 1, 2 do truthy(Net:Send("ATA", { a = 1 }, "WHISPER", JAINA, i)) end
		truthy(Net:Send("ATA", { a = 0 }, "WHISPER", "Thrall-Stormrage", 3))
		eq(Net.Stats().waiting, 6, "one beacon for each channel, two events, one answer for each player")
		eq(dropped("REPLACED"), 4)
		unlock()
		eq(sent(), 6)
		local texts = {}
		for _, m in ipairs(Chat.sent) do texts[m.message] = true end
		truthy(texts[NS.Codec.Encode("HEL", 0, hel(3))], "the newest beacon")
		falsy(texts[NS.Codec.Encode("HEL", 0, hel(1))])
	end)

	it("the attestations leave first", function()
		locked()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		truthy(Net:Send("ATT", att(), "PARTY"))
		unlock()
		eq(Chat.sent[1].message:sub(2, 4), "ATT")
	end)

	it("holds 100 messages: the oldest of the lowest priority goes", function()
		locked()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		for i = 1, 99 do truthy(Net:Send("ATT", att(i), "PARTY")) end
		eq(Net.Stats().waiting, 100)
		eq(dropped("FULL"), 0)
		truthy(Net:Send("ATT", att(100), "PARTY"))
		eq(Net.Stats().waiting, 100)
		eq(dropped("FULL"), 1)
		truthy(Net:Send("ATT", att(101), "PARTY"))
		deepEq({ Net:Send("HEL", hel(), "GUILD") }, { false, "FULL" }, "itself the lowest")
		unlock()
		eq(sent(), 100)
		eq(Net.Stats().types.HEL, nil, "the beacon went first")
		eq(Chat.sent[1].message, NS.Codec.Encode("ATT", 0, att(2)), "then the oldest attestation")
	end)

	it("tries again after 5 s when the client says 8 or 11, and ChatThrottleLib tries again after a 3", function()
		for _, code in ipairs({ 8, 11 }) do
			T.boot()
			ready()
			Chat.QueueResults(code)
			truthy(Net:Send("HEL", hel(), "GUILD"))
			eq(attempts(), 1)
			Mock.Advance(4)
			eq(attempts(), 1, "not before")
			Mock.Advance(2)
			eq(sent(), 1, "code " .. code)
			eq(Net.Stats().retried, 1)
			falsy(waits())
		end
		T.boot()
		ready()
		Chat.QueueResults(3)
		truthy(Net:Send("HEL", hel(), "GUILD"))
		Mock.Advance(6, 0.1)
		eq(sent(), 1)
	end)

	it("after an 8 only that place waits, after an 11 every one", function()
		ready()
		Chat.QueueResults(8)
		truthy(Net:Send("HEL", hel(), "CHANNEL"))
		truthy(Net:Send("HEL", hel(), "GUILD"))
		eq(sent(), 1)
		eq(Chat.sent[1].chatType, "GUILD")
		Mock.Advance(6)
		eq(sent(), 2)
		Chat.QueueResults(11)
		truthy(Net:Send("HEL", hel(), "CHANNEL"))
		truthy(Net:Send("HEL", hel(), "GUILD"))
		eq(sent(), 2)
		Mock.Advance(6)
		eq(sent(), 4)
	end)

	it("drops and counts every other result", function()
		ready()
		for _, code in ipairs({ 5, 7, 9, 12 }) do
			Chat.QueueResults(code)
			Net:Send("HEL", hel(), "GUILD")
			eq(Net.Stats().results[tostring(code)], 1)
		end
		eq(dropped("REFUSED"), 4)
		Mock.Advance(20)
		eq(attempts(), 4)
		falsy(waits())
	end)

	it("a message refused for now gives way to a newer one with its key", function()
		ready()
		Chat.forceResult = 3   -- ChatThrottleLib keeps the first one
		truthy(Net:Send("HEL", hel(1), "GUILD"))
		truthy(Net:Send("HEL", hel(2), "GUILD"))
		eq(Net.Stats().waiting, 1)
		eq(Net.Stats().flying, 1)
		Chat.forceResult = nil
		Chat.QueueResults(11)
		Mock.Advance(10, 0.1)
		eq(dropped("REPLACED"), 1)
		eq(sent(), 1)
		eq(Chat.sent[1].message, NS.Codec.Encode("HEL", 0, hel(2)))
	end)

	it("the life ends also the tries", function()
		ready()
		Chat.forceResult = 11
		truthy(Net:Send("ATA", { a = 1 }, "WHISPER", JAINA, 1))
		Mock.Advance(130, 1)
		eq(dropped("EXPIRED"), 1)
		falsy(waits())
		truthy(attempts() <= 25)
	end)

	it("one message at a time for each priority: an attestation and a beacon do not wait for a long profile", function()
		ready()
		Mock.group.Set{ members = { { name = "Ally" } } }
		Mock.EnterInstance{ instanceID = 9001, type = "party" }   -- there the whispers are slowed too
		Chat.burst, Chat.refill = 1, 0.5
		truthy(Net:Send("PRF", prf("Testchar-Ashgrove-Forever"), "WHISPER", JAINA, 9))
		truthy(Net:Send("HEL", hel(), "GUILD"))
		truthy(Net:Send("ATT", att(), "PARTY"))
		truthy(Net:Send("HEL", hel(), "CHANNEL"))
		eq(Net.Stats().flying, 3)
		eq(Net.Stats().waiting, 1, "the second beacon: the same priority")
		Mock.Advance(60, 0.1)
		eq(Net.Stats().sent, 4)
		local order = {}
		for i, m in ipairs(Chat.sent) do order[m.chatType] = i end
		truthy(order.PARTY < order.WHISPER, "before the end of the profile")
		truthy(order.GUILD < order.WHISPER and order.CHANNEL < order.WHISPER, "and so do the beacons")
	end)

	-- The answers of a whole minute leave together, alone or beside another addon that sends all it can. The bandwidth is
	-- ChatThrottleLib's, for all the addons.
	it("the answers of a minute let the short messages go by, and still arrive in time", function()
		for _, busy in ipairs({ false, "NORMAL", "BULK" }) do
			T.boot()
			ready()
			local names = {}
			for i = 1, 7 do
				names[i] = ("P%s-Stormrage"):format(string.char(96 + i))
				hear(names[i])
			end
			for _ = 1, busy and 300 or 0 do
				ChatThrottleLib:SendAddonMessage(busy, "BUSY", ("x"):rep(240), "WHISPER", "Somebody")
			end
			local start, late = GetTime(), {}
			for i = 1, 4 do
				truthy(Net:Send("PRF", prf("Testchar-Ashgrove-Forever"), "WHISPER", names[i], i, function(how)
					isNil(how)
					late["answer " .. i] = GetTime() - start
				end))
			end
			Mock.Advance(5, 0.1)
			local label = "another addon: " .. tostring(busy)
			isNil(late["answer 4"], "the answers are still leaving")
			local from = GetTime()
			local function told(what) return function() late[what] = GetTime() - from end end
			truthy(Net:Send("HEL", hel(), "GUILD", nil, nil, told("beacon")))
			truthy(Net:Send("ATA", { a = 1 }, "WHISPER", names[5], 3, told("witness")))
			truthy(Net:Ask("PRQ", { want = 1 }, names[6], 30, function() end))
			ChatThrottleLib:SendAddonMessage("NORMAL", "OTHER", "hello", "GUILD", nil, nil, told("other"))
			Mock.Advance(60, 0.1)
			for _, e in ipairs(Chat.sent) do
				if e.target == names[6] and e.message:find("^1PRQ") then late.question = e.time - from end
			end
			truthy(late.beacon and late.beacon <= 2, label .. ", beacon " .. tostring(late.beacon))
			truthy(late.other and late.other <= 2, label .. ", other " .. tostring(late.other))
			for _, what in ipairs({ "witness", "question" }) do
				truthy(late[what] and late[what] <= 5, ("%s, %s %s"):format(label, what, tostring(late[what])))
			end
			truthy(late["answer 4"] and late["answer 4"] <= 40, "a whole profile is waited for 120 s")
		end
	end)

	it("a full queue loses its answers first, and no question or beacon for them", function()
		locked()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		for i = 1, 98 do truthy(Net:Send("ATT", att(i), "PARTY")) end
		truthy(Net:Send("PRF", head("Testchar-Ashgrove-Forever"), "WHISPER", JAINA, 1))
		truthy(Net:Send("ATA", { a = 1 }, "WHISPER", JAINA, 1))
		eq(dropped("FULL"), 1)
		unlock()
		eq(Net.Stats().types.PRF, nil)
		eq(Net.Stats().types.HEL, 1)
		eq(Net.Stats().types.ATA, 1)
	end)

	it("a beacon for a channel we have left is dropped", function()
		locked()
		truthy(Net:Send("HEL", hel(), "CHANNEL"))
		LeaveChannelByName("AzPrestige1")
		unlock()
		eq(attempts(), 0)
		eq(dropped("NO_TARGET"), 1)
		deepEq({ Net:Send("HEL", hel(), "CHANNEL") }, { false, "NO_TARGET" })
	end)

	it("survives a clock that goes back", function()
		locked()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		Mock.SetServerTime(NOW - 86400)
		unlock()
		eq(sent(), 1)
	end)

	it("is not saved", function()
		locked()
		truthy(Net:Send("HEL", hel(), "GUILD"))
		Mock.Reload()
		eq(NS.Net.Stats().waiting, 0)
		eq(AzerothPrestigeDB.net, nil)
		eq(AzerothPrestigeDB.settings.net, nil)
	end)
end)

describe("questions", function()
	with({ network = true })

	local answers
	local function ask(sender, timeout)
		return Net:Ask("PRQ", { want = 1 }, sender or JAINA, timeout or 30, function(data, info)
			answers[#answers + 1] = { data = data, info = info }
		end)
	end
	local function lastSeq() return NS.Codec.Decode(Chat.sent[#Chat.sent].message, GetServerTime()).seq end
	local function reply(seq, sender, key)
		Chat.Receive("AZPRES", NS.Codec.Encode("PRF", seq, head(key or (sender or JAINA) .. "-Forever")), "WHISPER", sender or JAINA)
	end
	local function begin()
		answers = {}
		ready()
	end

	it("the answer with the same number, from the same player, reaches `done` once", function()
		begin()
		truthy(ask())
		eq(Chat.sent[1].chatType, "WHISPER")
		eq(Chat.sent[1].target, JAINA)
		local seq = lastSeq()
		reply((seq + 1) % 4096)
		reply(seq, "Thrall-Stormrage")
		eq(#answers, 0)
		reply(seq)
		eq(#answers, 1)
		eq(answers[1].data.key, "Jaina-Stormrage-Forever")
		deepEq(answers[1].info, { sender = JAINA, from = "Jaina-Stormrage-Forever", dist = "WHISPER", seq = seq })
		reply(seq)
		Mock.Advance(60)
		eq(#answers, 1)
		eq(Net.Stats().open, 0)
		eq(NS.Router.Stats().refused.UNASKED, 3)
	end)

	it("the numbers go up by one from a random start", function()
		begin()
		local seen = {}
		for i = 1, 3 do
			truthy(ask(JAINA, 1))
			seen[i] = lastSeq()
			Mock.Advance(3)
		end
		eq(seen[2], (seen[1] + 1) % 4096)
		eq(seen[3], (seen[2] + 1) % 4096)
	end)

	it("one open question of a type for each player", function()
		begin()
		truthy(ask())
		deepEq({ ask() }, { false, "BUSY" })
		truthy(Net:Ask("ATQ", { who = "A-B-Forever", t = NOW, k = "enc:1" }, JAINA, 30, function() end))
		hear("Thrall-Stormrage")
		truthy(ask("Thrall-Stormrage"))
	end)

	it("the time begins when the question has left, and its end is told", function()
		begin()
		Chat.lockdown = true
		truthy(ask())
		Mock.Advance(100, 1)
		eq(#answers, 0)
		Chat.lockdown = false
		Mock.Advance(6, 1)
		eq(sent(), 1)
		Mock.Advance(20, 1)
		eq(#answers, 0)
		Mock.Advance(12, 1)
		deepEq(answers, { { info = "TIMEOUT" } })
		truthy(ask(), "the next one can go")
	end)

	it("a question that does not leave is told too", function()
		begin()
		Chat.lockdown = true
		truthy(ask())
		Mock.Advance(130, 1)
		deepEq(answers, { { info = "EXPIRED" } })
		Chat.lockdown = false
		Chat.QueueResults(12)
		truthy(ask())
		deepEq(answers[2], { info = "REFUSED" })
		eq(Net.Stats().open, 0)
	end)

	it("without timers the time still ends", function()
		begin()
		truthy(ask())
		NS.Timers.After = function() end
		answers = {}
		reply(lastSeq())
		truthy(ask())
		Mock.Advance(31, 1)
		reply(lastSeq())
		eq(answers[#answers].info, "TIMEOUT")
	end)

	it("at most 50 are open", function()
		begin()
		Chat.throttle = false
		local n = 0
		for i = 1, 60 do
			local sender = "P" .. string.char(97 + i % 26, 97 + math.floor(i / 26)) .. "-Stormrage"
			if i <= 58 then hear(sender) end
			if ask(sender, 600) then n = n + 1 end
		end
		eq(n, 50)
		eq(Net.Stats().open, 50)
		deepEq({ ask(JAINA) }, { false, "FULL" })
	end)

	it("refuses a wrong type, time or function", function()
		begin()
		local function f() end
		deepEq({ Net:Ask("HEL", hel(), JAINA, 30, f) }, { false, "QUESTION" })
		for _, t in ipairs({ 0, -1, 601, 0 / 0, "30" }) do
			deepEq({ Net:Ask("PRQ", { want = 1 }, JAINA, t, f) }, { false, "TIMEOUT" })
		end
		deepEq({ Net:Ask("PRQ", { want = 1 }, JAINA, 30) }, { false, "HANDLER" })
		deepEq({ Net:Ask("PRQ", { want = 3 }, JAINA, 30, f) }, { false, "RANGE" })
		eq(Net.Stats().open, 0)
	end)

	it("a `done` that raises is logged and stops nothing", function()
		begin()
		truthy(Net:Ask("PRQ", { want = 1 }, JAINA, 30, function() error("ours") end))
		Mock.Advance(40)
		truthy(Net:Ask("PRQ", { want = 1 }, JAINA, 30, function() error("ours") end))
		reply(lastSeq())
		eq(NS.Router.Stats().refused.HANDLER, 1)
		eq(NS.Log.Counts().error, 2)
		eq(#Mock.errors, 0)
		truthy(Net:Send("HEL", hel(), "GUILD"))
	end)
end)

describe("the section Network of /azp debug", function()
	with({ network = true })

	it("has the queue, the results, the refusals and the traffic, and no name", function()
		ready()
		Mock.group.Set{ members = { { name = "Ally" } } }
		Net:Ask("PRQ", { want = 1 }, JAINA, 30, function() end)
		Chat.Receive("AZPRES", "9HEL00", "GUILD", "Thrall-Stormrage")
		Chat.lockdown = true
		Net:Send("ATA", { a = 1 }, "WHISPER", JAINA, 3)
		Mock.Advance(65, 1)
		local text = table.concat(Net:DebugLines(), "\n")
		contains(text, "queue: 1 waiting, 0 leaving, 0 question(s) open")
		contains(text, "results: 0 1")
		contains(text, "refused: VERSION 1")
		contains(text, "received: HEL 1")
		contains(text, "in the last whole minute: GUILD 2")
		contains(text, "channel: joined")
		local timers = table.concat(NS.Timers:DebugLines(), "\n")
		for _, name in ipairs({ "Jaina", "Thrall", "Stormrage", "Ally" }) do
			falsy(text:find(name, 1, true), name)
			falsy(timers:find(name, 1, true), name)
		end
		Mock.ClearOutput()
		Mock.Slash("/azp debug")
		eq(#Mock.errors, 0)
	end)
end)
