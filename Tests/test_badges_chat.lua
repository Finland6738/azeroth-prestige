-- Badges/Chat (M4.10, SPEC-08 §14.4): the small icon at the beginning of a player's message; every kind of message; who
-- gets none (unknown, secret, a locked chat, our own channel); that no argument the game uses changes but the text; two
-- chat windows and the filters of other addons; a failing filter; the viewer's mode and setting; the work for many
-- messages; and that with the switch "badges" off no filter is added. The filters of the mock are assumptions (FrameXML,
-- Tests/mock/79).

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local CATS = { "VAN", "DEL", "PAT", "ADV", "DIP", "ART", "MER", "STE" }
local MEDIA = "Interface\\AddOns\\AzerothPrestige\\Media\\Badges\\"
local JAINA = "Jaina-Ashgrove-Forever"
local EVENTS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
	"CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT",
	"CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL" }

local function config(M)
	M.features = { badges = true }
	M.SetServerTime(NOW)
	M.player.realm, M.player.surname = "", "Stormborn"
end
local function on(more)
	before_boot(function(M)
		config(M)
		if more then more(M) end
	end)
end

-- The beacon of the player `key`, with the Global, the Delver in evidence and the Adventurer.
local function heard(key, global, delver, adventurer)
	local peak = { GP = global }
	for _, cat in ipairs(CATS) do peak[cat] = 1 end
	peak.DEL, peak.ADV = delver or 1, adventurer or 1
	local ok, why = NS.ProfileStore:Beacon(key, { v = math.floor((NOW - 1767225600) / 60), rv = 1, gp = 0, peak = peak,
		fc = 2, vr = 0, h = 1, fl = 0, av = { 0, 4, 0 } }, NOW)
	truthy(ok, tostring(why))
end

-- The arguments of a chat event, as the client sends them; `more` replaces some of them by their position.
local function args(sender, text, channel, more)
	local t = { text or "hello", sender, "Common", channel and ("1. " .. channel) or "", sender, "", 0, channel and 1 or 0,
		channel or "", 7, 42, "Player-1-00000001", 0, false, false, false, false, nil }
	for i, v in pairs(more or {}) do t[i] = v end
	return t
end

-- One chat window shows the message: the arguments it would write.
local function window(event, t) return Mock.chatFilters.Show(event, unpack(t, 1, 18)) end
local function say(sender, text) return window("CHAT_MSG_SAY", args(sender, text)) end

local function mark(file) return "|T" .. MEDIA .. file .. ".tga:14|t " end
local GOLD = mark("rank_gold_iii_16")

-- Every argument as it came, but the text.
local function unchanged(out, t, text)
	eq(out.n, 18, "every argument goes on")
	truthy(rawequal(out[1], text == nil and t[1] or text), "the text: " .. tostring(out[1]))
	for i = 2, 18 do truthy(rawequal(out[i], t[i]), "argument " .. i) end
end

local function set(key, value) truthy(NS.Config:Set("account.settings.badge." .. key, value), key) end

describe("a message of a known player", function()
	on()

	it("is filtered on say, yell, guild, officer, party, raid, instance, whispers and channels", function()
		local added = {}
		for event in pairs(Mock.chatFilters.list) do added[#added + 1] = event end
		local expected = { unpack(EVENTS) }
		table.sort(added)
		table.sort(expected)
		deepEq(added, expected)
	end)

	it("gets the Global in front of its text, in every kind of message, and nothing else changes", function()
		heard(JAINA, 38, 81)
		for _, event in ipairs(EVENTS) do
			local channel = event == "CHAT_MSG_CHANNEL" and "Trade" or nil
			local t = args("Jaina Ashgrove", "hello", channel)
			local out = window(event, t)
			eq(out[1], GOLD .. "hello", event)
			unchanged(out, t, GOLD .. "hello")
		end
	end)

	it("keeps the name whole, and with it the link, the reply and the copy", function()
		heard(JAINA, 38)
		for _, sender in ipairs({ "Jaina Ashgrove", "Jaina-Ashgrove" }) do
			local out = say(sender, "look |Hitem:1|h[a sword]|h")
			eq(out[2], sender)
			eq(out[5], sender)
			eq(out[12], "Player-1-00000001")
			eq(out[1], GOLD .. "look |Hitem:1|h[a sword]|h")
			local link = ("|Hplayer:%s:%d|h[%s]|h: %s"):format(out[2], out[11], out[2], out[1])
			contains(link, "|Hplayer:" .. sender .. ":42|h[" .. sender .. "]|h: ")
		end
	end)

	it("is marked once in each of two windows, and once when it passes again", function()
		heard(JAINA, 38)
		local t = args("Jaina Ashgrove")
		local first, second = window("CHAT_MSG_SAY", t), window("CHAT_MSG_SAY", t)
		eq(first[1], GOLD .. "hello")
		eq(second[1], GOLD .. "hello")
		local again = window("CHAT_MSG_SAY", args("Jaina Ashgrove", first[1]))
		eq(again[1], GOLD .. "hello")
	end)

	it("of our own has our own rank", function()
		local char = NS.Config:Char()
		char.peak.GP = 38
		for _, sender in ipairs({ "Testchar Stormborn", "Testchar-Stormborn" }) do
			eq(say(sender)[1], GOLD .. "hello", sender)
		end
		-- a first name alone may be another Testchar: no key, as everywhere
		eq(say("Testchar")[1], "hello")
		eq(window("CHAT_MSG_WHISPER_INFORM", args("Jaina Ashgrove"))[1], "hello", "an unknown player written to")
		heard(JAINA, 3)
		eq(window("CHAT_MSG_WHISPER_INFORM", args("Jaina Ashgrove"))[1], mark("rank_wood_ii_16") .. "hello",
			"a whisper we sent shows who we wrote to")
	end)

	it("never asks for data (D-61)", function()
		heard(JAINA, 38)
		local calls, real = 0, NS.Sync.Want
		NS.Sync.Want = function(...) calls = calls + 1 return real(...) end
		say("Jaina Ashgrove")
		say("Thrall Ashgrove")
		NS.Sync.Want = real
		eq(calls, 0)
	end)
end)

describe("a player of a client with realms", function()
	before_boot(function(M)
		M.features = { badges = true }
		M.SetServerTime(NOW)
		WOW_PROJECT_ID = WOW_PROJECT_MAINLINE   -- not WoW Forever, which gives no realm
	end)

	it("is known with our realm or with another, and the name stays as it came", function()
		heard("Jaina-TestRealm", 38)
		heard("Arthas-ArgentDawn", 3)
		eq(say("Jaina")[1], GOLD .. "hello")
		eq(say("Jaina-TestRealm")[1], GOLD .. "hello")
		local out = say("Arthas-ArgentDawn")
		eq(out[1], mark("rank_wood_ii_16") .. "hello")
		eq(out[2], "Arthas-ArgentDawn")
		eq(say("Arthas")[1], "hello", "another Arthas, of our realm")
	end)
end)

describe("a message with no badge", function()
	on()

	it("of an unknown player, a first name alone or nobody, is as it came", function()
		heard(JAINA, 38)
		for _, sender in ipairs({ "Thrall Ashgrove", "Jaina", "", "Jaina Ashgrove Forever extra" }) do
			local t = args(sender)
			unchanged(window("CHAT_MSG_SAY", t), t)
		end
		local t = args(nil)
		unchanged(window("CHAT_MSG_SAY", t), t)
	end)

	it("of a secret sender, text or any other argument, is as it came, without an error", function()
		heard(JAINA, 38)
		for _, i in ipairs({ 1, 2, 5, 12, 11, 7 }) do
			local t = args("Jaina Ashgrove", "hello", nil, { [i] = Mock.SECRET })
			unchanged(window("CHAT_MSG_SAY", t), t)
		end
		local t = args(Mock.SECRET, Mock.SECRET, nil, { [12] = Mock.SECRET })
		unchanged(window("CHAT_MSG_CHANNEL", t), t)
		eq(#Mock.errors, 0)
		eq(NS.Chat.stats.failed, 0)
	end)

	it("is as it came while the chat is locked, or when the client does not say", function()
		heard(JAINA, 38)
		local t = args("Jaina Ashgrove")
		Mock.chat.lockdown = true
		unchanged(window("CHAT_MSG_PARTY", t), t)
		Mock.chat.lockdown = false
		eq(window("CHAT_MSG_PARTY", t)[1], GOLD .. "hello")
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", true)
		unchanged(window("CHAT_MSG_PARTY", t), t)
		Mock.HideReturns("C_ChatInfo.InChatMessagingLockdown", false)
	end)

	it("of our own hidden channel, or of a channel whose name is not given, is not touched", function()
		heard(JAINA, 38)
		for _, name in ipairs({ "AzPrestige1", "azprestige4" }) do
			local t = args("Jaina Ashgrove", "hello", name)
			unchanged(window("CHAT_MSG_CHANNEL", t), t)
		end
		local secret = args("Jaina Ashgrove", "hello", "Trade", { [9] = Mock.SECRET })
		unchanged(window("CHAT_MSG_CHANNEL", secret), secret)
		local t = args("Jaina Ashgrove", "hello", "Trade", { [9] = 5 })
		unchanged(window("CHAT_MSG_CHANNEL", t), t)
		eq(window("CHAT_MSG_CHANNEL", args("Jaina Ashgrove", "hello", "AzPrestigeFans"))[1], GOLD .. "hello")
	end)

	it("is as it came when the filter fails, and the failure is counted once in the log", function()
		heard(JAINA, 38)
		local real = NS.Viewer.Shown
		NS.Viewer.Shown = function() error("broken") end
		local t = args("Jaina Ashgrove")
		unchanged(window("CHAT_MSG_SAY", t), t)
		unchanged(window("CHAT_MSG_SAY", t), t)
		NS.Viewer.Shown = real
		eq(NS.Chat.stats.failed, 2)
		eq(window("CHAT_MSG_SAY", t)[1], GOLD .. "hello")
		eq(#Mock.errors, 0)
	end)
end)

describe("the filters of other addons", function()
	local seen = {}
	on(function()
		-- added before ours: it rewrites the text and gives every argument back
		Mock.chatFilters.Add("CHAT_MSG_SAY", function(_, _, text, ...)
			if text == "drop me" then return true end
			return false, "[x] " .. text, ...
		end)
	end)

	it("work before and after ours, and what they wrote stays", function()
		heard(JAINA, 38)
		Mock.chatFilters.Add("CHAT_MSG_SAY", function(_, event, text, sender, ...)
			seen[#seen + 1] = { event, text, sender }
			return false, text .. " (y)", sender, ...
		end)
		local t = args("Jaina Ashgrove")
		local out = window("CHAT_MSG_SAY", t)
		eq(out[1], GOLD .. "[x] hello (y)")
		unchanged(out, t, GOLD .. "[x] hello (y)")
		deepEq(seen[1], { "CHAT_MSG_SAY", GOLD .. "[x] hello", "Jaina Ashgrove" })
		isNil(say("Jaina Ashgrove", "drop me"))
	end)
end)

describe("the viewer's settings", function()
	on()

	it("one icon in every mode: the Global, the rank of a single category, nothing", function()
		heard(JAINA, 38, 81, 12)
		for _, case in ipairs({ { "both", "rank_gold_iii_16" }, { "global", "rank_gold_iii_16" },
			{ "DEL", "rank_diamond_iv_16" }, { "ADV", "rank_stone_i_16" } }) do
			set("mode", case[1])
			eq(say("Jaina Ashgrove")[1], mark(case[2]) .. "hello", case[1])
		end
		set("mode", "none")
		local t = args("Jaina Ashgrove")
		unchanged(window("CHAT_MSG_SAY", t), t)
	end)

	it("the surface can be switched off, and on again", function()
		heard(JAINA, 38)
		set("show.chat", false)
		local t = args("Jaina Ashgrove")
		unchanged(window("CHAT_MSG_SAY", t), t)
		set("show.chat", true)
		eq(window("CHAT_MSG_SAY", t)[1], GOLD .. "hello")
	end)

	it("the other surfaces do not turn the chat off", function()
		heard(JAINA, 38)
		set("show.group", false)
		set("show.plates", false)
		eq(say("Jaina Ashgrove")[1], GOLD .. "hello")
	end)

	it("high contrast takes the other icons, and back", function()
		heard(JAINA, 38)
		eq(say("Jaina Ashgrove")[1], GOLD .. "hello")
		truthy(NS.Config:Set("account.settings.highContrast", true))
		eq(say("Jaina Ashgrove")[1], mark("rank_gold_iii_16_hc") .. "hello")
		truthy(NS.Config:Set("account.settings.highContrast", false))
		eq(say("Jaina Ashgrove")[1], GOLD .. "hello")
	end)
end)

describe("the work for many messages", function()
	on()

	it("is one text a rank and contrast, and no table a message", function()
		local names = {}
		for i = 1, 20 do
			names[i] = "P" .. i .. " Ashgrove"
			heard("P" .. i .. "-Ashgrove-Forever", 38)
		end
		local made, real = 0, NS.Badges.Rank
		NS.Badges.Rank = function(...) made = made + 1 return real(...) end
		local frames = #Mock.frames
		local filter = NS.Chat.Filter
		local function round()
			for i = 1, 20 do
				filter(nil, "CHAT_MSG_SAY", "hello", names[i], "Common", "", names[i], "", 0, 0, "", 7, 42, "Player-1-1", 0,
					false, false, false, false, nil)
			end
		end
		round()
		collectgarbage("collect")
		collectgarbage("stop")
		local before = collectgarbage("count")
		for _ = 1, 50 do round() end
		local used = collectgarbage("count") - before
		collectgarbage("restart")
		NS.Badges.Rank = real
		eq(made, 1, "one text for the rank")
		eq(#Mock.frames, frames)
		log(("1000 messages: %.1f KB"):format(used))
		-- under 20 bytes a message: an empty table alone is more than that
		truthy(used < 20, ("%.1f KB for 1000 messages"):format(used))
		eq(NS.Chat.stats.marked, 20 * 51)
	end)
end)

describe("a client with the older way only", function()
	on(function() ChatFrameUtil = nil end)

	it("has the filters all the same", function()
		heard(JAINA, 38)
		eq(NS.Chat.stats.added, #EVENTS)
		eq(say("Jaina Ashgrove")[1], GOLD .. "hello")
	end)
end)

describe("a client with no chat filter", function()
	on(function() ChatFrameUtil, ChatFrame_AddMessageEventFilter = nil, nil end)

	it("has no badge in the chat and no error", function()
		heard(JAINA, 38)
		eq(NS.Chat.stats.added, 0)
		eq(say("Jaina Ashgrove")[1], "hello")
		eq(#Mock.errors, 0)
	end)
end)

describe("with the switch badges off", function()
	before_boot(function(M)
		config(M)
		M.features = { badges = false, network = false }
	end)

	it("no filter is added and nothing is read", function()
		eq(next(Mock.chatFilters.list), nil)
		eq(NS.Chat.stats.added, 0)
		local calls, real = 0, NS.Viewer.KeyOfName
		NS.Viewer.KeyOfName = function(...) calls = calls + 1 return real(...) end
		eq(say("Jaina Ashgrove")[1], "hello")
		NS.Viewer.KeyOfName = real
		eq(calls, 0)
		isNil(AzerothPrestigeDB.settings.badge)
	end)
end)
