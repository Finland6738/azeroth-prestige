-- The Badge, Network and Privacy settings, /azp privacy, the trial warning and the page of another player (M4.11,
-- SPEC-08 §14.2 and §14.6, SPEC-06 §12.2.8, §12.3 and §12.7, Q39, Q42, D-58, D-61). What a switch sends is proved on
-- complete clients in the network simulator (Tests/sim/sim.lua, T.sim).

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local ALT = "Alty-Ashgrove-Forever"

local function boot(features)
	return function(M)
		M.features = { ui = true, celebrations = false }
		for name, value in pairs(features or {}) do M.features[name] = value end
		M.SetServerTime(NOW)
		M.player.realm, M.player.surname = "", "Stormborn"
	end
end

local function texts(frame)
	local out = {}
	local function walk(f)
		for _, region in ipairs({ f:GetRegions() }) do
			if region.GetText and region:GetText() then out[#out + 1] = region:GetText() end
		end
		for _, child in ipairs({ f:GetChildren() }) do walk(child) end
	end
	walk(frame)
	return table.concat(out, "\n")
end

local function open()
	return NS.MainFrame:Open("settings", "general").holders["settings:general"].settings
end

local function printed(line)
	Mock.ClearOutput()
	truthy(Mock.Slash(line), line)
	return table.concat(Mock.PlainOutput(), "\n")
end

describe("with the switches badges and network off", function()
	before_boot(boot())

	it("shows no new card, no command and sends nothing", function()
		local f = open()
		deepEq(f.order, { "appearance", "accessibility", "debug" })
		local help = printed("/azp help")
		falsy(help:find("privacy", 1, true))
		contains(printed("/azp privacy"), "Unknown command")
		Mock.Advance(1200, 1)
		eq(#Mock.chat.attempts, 0)
	end)
end)

describe("the Badge, Network and Privacy cards", function()
	before_boot(boot({ badges = true }))

	it("appear with their switches, in this order", function()
		deepEq(open().order, { "appearance", "badge", "network", "privacy", "accessibility", "debug" })
	end)

	it("save each choice, and nothing before the player chooses", function()
		local before = NS.Config.Copy(AzerothPrestigeDB.settings)
		local f = open()
		deepEq(AzerothPrestigeDB.settings, before)
		local settings = AzerothPrestigeDB.settings
		f.controls["badge.mode"]:Select("DEL")
		eq(settings.badge.mode, "DEL")
		for _, surface in ipairs({ "plates", "target", "group", "chat" }) do
			f.controls["badge.show." .. surface]:Click()
			eq(settings.badge.show[surface], false, surface)
		end
		for key, value in pairs({ ["badge.size"] = 1.5, ["badge.opacity"] = 0.7 }) do
			local slider = f.controls[key]
			slider:SetValue(value)
			slider:GetScript("OnValueChanged")(slider, value, true)
		end
		eq(settings.badge.size, 1.5)
		eq(settings.badge.opacity, 0.7)
		f.controls["badge.position"]:Select("left")
		eq(settings.badge.position, "left")
		f.controls["net.channel"]:Click()
		eq(settings.net.channel, false)
		f.controls["net.traffic"]:Select("low")
		eq(settings.net.traffic, "low")
		f.controls["net.detail"]:Click()
		eq(settings.net.detail, false)
		eq(NS.Config:Setting("net.detail"), false)
	end)

	it("save the category in evidence with the character, and none for the highest rank", function()
		local f = open()
		eq(f.controls.featured:Selected(), "top")
		f.controls.featured:Select("ART")
		eq(AzerothPrestigeCharDB.settings.featuredCategory, "ART")
		f.controls.featured:Select("top")
		eq(AzerothPrestigeCharDB.settings.featuredCategory, nil)
		falsy(NS.Config:Set("char.settings.featuredCategory", "XYZ"))
	end)

	it("say that the others always see the badge: nothing here hides it (D-58)", function()
		local f = open()
		contains(texts(f.cards.badge), NS.L.SET_BADGE_OWN_NOTE)
		contains(texts(f.cards.network), NS.L.SET_NET_CHANNEL_NOTE)
	end)

	it("list the account's characters one by one, each off until turned on", function()
		local chars = NS.Config:Account().myChars
		chars[ALT] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false }
		chars["Old-Name-Forever"] = { firstSeen = NOW, lastSeen = NOW, publicAlt = true, renamedTo = ALT }
		local list = NS.Config:OwnCharacters()
		eq(#list, 2)
		truthy(list[1].current, "the one playing first")
		eq(list[2].key, ALT)
		local f = open()
		falsy(f.alts[ALT]:IsOn())
		falsy(f.alts[list[1].key]:IsOn())
		f.alts[ALT]:Click()
		eq(chars[ALT].publicAlt, true)
		eq(chars[list[1].key].publicAlt, false)
		contains(texts(f.cards.privacy), "Alty Ashgrove")
	end)

	it("refuse a character that is not one of ours, a renamed one and a value that is not yes or no", function()
		local function why(...) return (select(2, NS.Config:SetPublicAlt(...))) end
		eq(why("Nobody-Ashgrove-Forever", true), "BAD_KEY")
		NS.Config:Account().myChars[ALT] = { renamedTo = "Other-Ashgrove-Forever" }
		eq(why(ALT, true), "BAD_KEY")
		eq(why(NS.Config:MyCharKey(), "yes"), "BAD_VALUE")
	end)

	it("are locked on data of a newer version", function()
		T.boot(function(M) M.SetSavedVariables({ AzerothPrestigeDB = { schema = 99 } }) end)
		local f = open()
		falsy(f.controls["net.detail"]:IsEnabled())
		falsy(f.controls["badge.mode"]:IsEnabled())
		truthy(f.controls.featured:IsEnabled(), "saved with the character")
		for _, switch in pairs(f.alts) do falsy(switch:IsEnabled()) end
		eq(select(2, NS.Config:SetPublicAlt(NS.Config:MyCharKey(), true)), "READONLY")
		T.boot(function(M) M.SetSavedVariables({ AzerothPrestigeCharDB = { schema = 99 } }) end)
		f = open()
		falsy(f.controls.featured:IsEnabled())
		truthy(f.controls["net.detail"]:IsEnabled())
	end)

	it("have a button that says what leaves the computer", function()
		local f = open()
		Mock.ClearOutput()
		f.privacyButton:Click()
		contains(table.concat(Mock.PlainOutput(), "\n"), "Privacy: what leaves your computer")
	end)
end)

describe("/azp privacy", function()
	before_boot(boot({ network = true }))

	it("says what leaves, what never does and what stays, with the choices as they are", function()
		local text = printed("/azp privacy")
		contains(text, "realm channel")
		contains(text, "You cannot hide your badge")
		contains(text, "Detailed profile: shared")
		contains(text, "Never: your account")
		contains(text, "no command to make them forget it")
		contains(text, "Characters you show as alts: none")
		contains(printed("/azp help"), "/azp privacy")
		NS.Config:Set("account.settings.net.detail", false)
		NS.Config:Set("account.settings.net.channel", false)
		text = printed("/azp privacy")
		contains(text, "Detailed profile: not shared")
		contains(text, "the realm channel is off")
	end)

	it("names the other characters only when this one is public too and the detail is shared", function()
		NS.Config:Account().myChars[ALT] = { publicAlt = true }
		contains(printed("/azp privacy"), "alts: none")
		NS.Config:SetPublicAlt(NS.Config:MyCharKey(), true)
		contains(printed("/azp privacy"), "alts: Alty Ashgrove")
		NS.Config:Set("account.settings.net.detail", false)
		contains(printed("/azp privacy"), "alts: none")
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- What a switch sends, on complete clients
---------------------------------------------------------------------------------------------------------------------
local function new(opts) return T.sim().new(opts) end

local function history(c)
	local L = c.ns.Ledger
	for n = 1, 3 do L:Record("PAT_AREA", ("area:%d"):format(100 * c.index + n)) end
	L:Record("ADV_QUEST", "q:" .. c.index, { l = 30 })
	L:Record("DEL_BOSS", "enc:" .. (1000 + c.index), { l = 60 })
end

local function set(c, key, value) truthy(c.ns.SettingsView.Set(key, value), key) end

-- What `a` holds of `b`.
local function about(a, b) return a.ns.ProfileStore:Get(b.key) end

-- `a` opens `b`'s profile again and waits: long enough that `b` answers a second time.
local function reask(s, a, b)
	s:advance(130)
	truthy(a.ns.Sync:Want(b.key, 2))
	s:advance(60)
	return about(a, b)
end

local function sentOf(c, kind, dist)
	local of = c.sent[kind] and c.sent[kind][dist]
	return of and of.messages or 0
end

describe("the switches of Privacy and Network, on complete clients", function()
	it("send the detailed profile only while it is shared, and stop at once", function()
		local s = new({ clients = 2, seed = 11, ready = history })
		local a, b = s:client(1), s:client(2)
		s:advance(90)
		truthy(b.ns.Sync:Want(a.key, 2))
		s:advance(60)
		local p = about(b, a)
		truthy(p.sections and p.sections.S[1] and p.sections.E[1] and p.sections.K[1], "the detail came")

		s:advance(130)
		set(a, "net.detail", false)
		truthy(b.ns.Sync:Want(a.key, 2), "asked right after the switch, before any beacon said it")
		s:advance(30)
		p = about(b, a)
		eq(p.sections, nil)
		eq(p.fl % (2 * b.ns.Codec.FLAG_DETAIL) >= b.ns.Codec.FLAG_DETAIL, false)

		set(a, "net.detail", true)
		s:advance(900)
		truthy(reask(s, b, a).sections, "and back")
		s:check()
	end)

	it("name a character as an alt only when the player turned on both it and this one", function()
		local s = new({ clients = 2, seed = 12, ready = history })
		local a, b = s:client(1), s:client(2)
		a.ns.Config:Account().myChars[ALT] = { firstSeen = NOW, lastSeen = NOW, publicAlt = false }
		s:advance(90)
		local function alts() return reask(s, b, a).sections.A end
		eq(alts(), nil)
		truthy(a.ns.Config:SetPublicAlt(ALT, true))
		eq(alts(), nil, "not while the character playing is not public")
		truthy(a.ns.Config:SetPublicAlt(a.key, true))
		deepEq(alts(), { ALT })
		truthy(a.ns.Config:SetPublicAlt(ALT, false))
		eq(alts(), nil)
		s:check()
	end)

	it("send nothing on the realm channel while it is off: the guild still hears", function()
		local s = new({ clients = 3, seed = 13, ready = history,
			guild = function(i) return i == 2 and "Dusk" or "Dawn" end })
		local a, other, mate = s:client(1), s:client(2), s:client(3)
		s:advance(120)
		local first = about(other, a)
		truthy(first, "heard on the channel")
		set(a, "net.channel", false)
		s:advance(30)
		s:resetTraffic()
		a.ns.Ledger:Record("DEL_PROGRESS", "raid:1", { g = 40 })
		s:advance(300)
		eq(sentOf(a, "HEL", "CHANNEL"), 0)
		truthy(sentOf(a, "HEL", "GUILD") >= 1)
		eq(about(other, a).h, first.h, "the other guild still holds the old beacon")
		truthy(about(mate, a).h ~= first.h)
		set(a, "net.channel", true)
		s:advance(10)
		truthy(about(other, a).h ~= first.h, "at once, not at the next periodic time")
		s:resetTraffic()
		for _ = 1, 12 do
			set(a, "net.channel", false)
			set(a, "net.channel", true)
			s:advance(10)
		end
		local sent = sentOf(a, "HEL", "CHANNEL")
		truthy(sent >= 1 and sent <= 2, "a switch flipped for two minutes: one beacon a minute at most, " .. sent)
		s:check()
	end)

	it("tell the category in evidence in the next beacon", function()
		local s = new({ clients = 2, seed = 14, ready = history })
		local a, b = s:client(1), s:client(2)
		s:advance(120)
		eq(about(b, a).fc, 0)
		set(a, "featured", "DEL")
		s:advance(120)
		eq(about(b, a).fc, 2)
		s:check()
	end)

	it("send half as many beacons and ask for no profile of the group with the traffic level low", function()
		local function hour(level)
			local s = new({ clients = 6, seed = 15, ready = function(c)
				history(c)
				if level then set(c, "net.traffic", level) end
			end })
			s:group({ 1, 2, 3, 4, 5 })
			s:advance(3600)
			local beacons, questions = 0, 0
			for _, c in ipairs(s.clients) do
				beacons = beacons + sentOf(c, "HEL", "GUILD") + sentOf(c, "HEL", "CHANNEL") + sentOf(c, "HEL", "PARTY")
				questions = questions + sentOf(c, "PRQ", "WHISPER")
			end
			return s, beacons, questions
		end
		local _, normal, asked = hour()
		local s, low, none = hour("low")
		T.log(("one hour, 6 clients (5 in a group): HEL %d normal, %d low; PRQ %d normal, %d low"):format(normal, low, asked,
			none))
		truthy(asked >= 20, "the group asks for heads at the normal level")
		eq(none, 0)
		truthy(low <= normal * 0.65, ("%d of %d"):format(low, normal))
		local a, b = s:client(1), s:client(6)
		eq(select(2, a.ns.Sync:Want(b.key, 1)), "LOW")
		-- somebody heard lately can still be opened
		b.ns.Ledger:Record("DEL_PROGRESS", "raid:2", { g = 40 })
		s:advance(120)
		truthy(a.ns.Sync:Want(b.key, 2), "an opened profile is still asked for")
		s:advance(60)
		truthy(about(a, b).head)
		s:check()
	end)

	it("change the traffic level at once, in the middle of a session", function()
		local s = new({ clients = 2, seed = 16, ready = history })
		local a = s:client(1)
		s:advance(120)
		set(a, "net.traffic", "low")
		s:resetTraffic()
		s:advance(2 * 3600)
		local low = sentOf(a, "HEL", "GUILD")
		set(a, "net.traffic", "normal")
		s:resetTraffic()
		s:advance(2 * 3600)
		local normal = sentOf(a, "HEL", "GUILD")
		truthy(low >= 2 and low <= 5, "about one every half hour: " .. low)
		truthy(normal >= 6, "about one every quarter of an hour: " .. normal)
		s:check()
	end)

	it("send the same whatever the Badge settings say (D-58)", function()
		local function run(hide)
			local s = new({ clients = 3, seed = 17, trace = true, features = { badges = true, ui = true },
				ready = function(c)
					history(c)
					if hide and c.index == 1 then
						set(c, "badge.mode", "none")
						for _, surface in ipairs({ "plates", "target", "group", "chat" }) do
							set(c, "badge.show." .. surface, false)
						end
						set(c, "badge.opacity", 0.3)
						set(c, "badge.size", 0.75)
					end
				end })
			s:group({ 1, 2, 3 })
			s:advance(1200)
			s:check()
			return s.log
		end
		deepEq(run(true), run(false))
	end)

	it("say once that a trial account cannot send, and send nothing", function()
		local s = new({ clients = 2, seed = 18, trial = function(i) return i == 1 end, ready = history,
			features = { ui = true } })
		local a, b = s:client(1), s:client(2)
		s:advance(1200)
		local _, times = table.concat(a.Mock.PlainOutput(), "\n"):gsub("Trial accounts cannot send", "")
		eq(times, 1)
		eq(next(a.sent), nil)
		truthy(about(a, b), "but it still hears the others")
		eq(select(2, a.ns.Sync:Want(b.key, 2)), "TRIAL")
		truthy(a.ns.OtherProfile.Open(b.key))
		eq(a.ns.OtherProfile.Read().state, "trial")
		s:check()
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The page of another player
---------------------------------------------------------------------------------------------------------------------
local function pages(opts)
	opts.features = { ui = true, badges = true }
	opts.ready = opts.ready or history
	local s = new(opts)
	return s, s:client(1), s:client(2)
end

local function holder(c, page) return c.ns.MainFrame.frame.holders["profile:" .. (page or "overview")] end

local function counting(c)
	local calls = {}
	local real = c.ns.Sync.Want
	c.ns.Sync.Want = function(self, key, level)
		calls[#calls + 1] = level
		return real(self, key, level)
	end
	return calls
end

describe("the page of another player", function()
	it("shows the ranks of the beacon at once, then the points and the detail, asking once", function()
		local s, a, b = pages({ seed = 21 })
		s:group({ 1, 2 })
		s:advance(60)
		for _, c in ipairs({ a, b }) do c.ns.Ledger:Record("DEL_BOSS", "enc:42", { l = 60 }) end
		s:advance(300)
		s:ungroup(a.partners)
		-- a player of whom only the beacon is here
		local third = "Third-Ashgrove-Forever"
		local calls = counting(a)
		truthy(a.ns.OtherProfile.Can(b.key))
		s:advance(130)
		truthy(a.ns.OtherProfile.Open(b.key))
		deepEq(calls, { 2 })
		s:advance(60)
		local view = a.ns.OtherProfile.Read()
		eq(view.state, "shown")
		eq(view.name, b.name .. " Ashgrove")
		eq(view.className, "Warrior")
		truthy(view.detail)
		eq(view.global.pp, b.ns.Ledger:GP())
		eq(view.categories[2].pp, b.ns.Ledger:Points().DEL)

		local overview = holder(a).profile
		truthy(overview.header:IsShown())
		contains(overview.header.text:GetText(), b.name .. " Ashgrove")
		contains(texts(overview.grid), view.global.label)
		truthy(overview:Open("DEL"))
		contains(texts(overview.details), a.ns.L.UI_OTHER_NO_DATES)
		for _, row in ipairs(a.ns.OtherProfile.Timeline("DEL")) do eq(row.t, nil) end

		a.ns.MainFrame:Open("profile", "stats")
		local stats = holder(a, "stats").stats
		truthy(#stats.data.rules > 0)
		truthy(#stats.data.weeks > 0)
		eq(stats.data.confirmed[1].boss, a.ns.HistoryView.Subject("enc:42"))
		eq(stats.data.confirmed[1].who, a.name .. " Ashgrove")
		truthy(stats.data.confirmed[1].yes, "we were there ourselves")
		truthy(stats.data.confirmed[1].t >= NOW)
		stats.choice:Select("confirmed")
		truthy(stats.confirmed:IsShown())
		falsy(stats.table:IsShown())
		a.ns.MainFrame:Open("profile", "titles")
		eq(holder(a, "titles").empty:GetText(), a.ns.L.UI_OTHER_ROLL_EMPTY)
		deepEq(calls, { 2 }, "turning the pages asks nothing")
		falsy(a.ns.OtherProfile.Can(third))
		s:check()
	end)

	it("says with a sentence that somebody imported their data, and nothing of who did not", function()
		local s, a, b = pages({ seed = 24 })
		s:advance(90)
		truthy(a.ns.OtherProfile.Open(b.key))
		local header = holder(a).profile.header
		local words = "They imported their data from a text."
		falsy(header.text:GetText():find(words, 1, true))
		falsy(a.ns.OtherProfile.Read().imported)
		local char = b.E.AzerothPrestigeCharDB
		char.imported = { at = NOW, t = NOW, points = b.ns.Ledger:Points() }
		b.ns.Ledger:Record("DEL_PROGRESS", "raid:9", { g = 40 })
		s:advance(200)
		truthy(a.ns.OtherProfile.Read().imported, "the beacon alone says it")
		contains(header.text:GetText(), words)
		falsy(a.ns.OtherProfile.Read().flagged, "which is not an accusation")
		s:check()
	end)

	it("goes back to our own profile with the button and when the window is closed", function()
		local s, a, b = pages({ seed = 22 })
		s:advance(90)
		truthy(a.ns.OtherProfile.Open(b.key))
		local overview = holder(a).profile
		overview.header.back:Click()
		eq(a.ns.OtherProfile.key, nil)
		falsy(overview.header:IsShown())
		contains(texts(overview.grid), a.name)
		a.ns.OtherProfile.Open(b.key)
		a.ns.MainFrame:Close()
		eq(a.ns.OtherProfile.key, nil)
		s:check()
	end)

	it("with a beacon alone has ranks and no points, and no category opens", function()
		local s, a, b = pages({ seed = 23 })
		s:advance(90)
		truthy(a.ns.OtherProfile.Open(b.key))
		local view = a.ns.OtherProfile.Read()
		eq(view.state, "waiting")
		eq(view.categories[2].pp, nil)
		truthy(view.categories[2].label)
		falsy(holder(a).profile:Open("DEL"))
		contains(holder(a).profile.header.text:GetText(), a.ns.L.UI_OTHER_STATE_WAITING)
		s:advance(60)
		eq(a.ns.OtherProfile.Read().state, "shown")
		contains(holder(a).profile.header.text:GetText(), a.ns.L.UI_OTHER_STATE_SHOWN)
		truthy(holder(a).profile:Open("DEL"))
		s:check()
	end)

	it("says that the detail is not shared, and keeps the head", function()
		local s, a, b = pages({ seed = 24, ready = function(c)
			history(c)
			if c.index == 2 then set(c, "net.detail", false) end
		end })
		s:advance(90)
		truthy(a.ns.OtherProfile.Open(b.key))
		s:advance(60)
		local view = a.ns.OtherProfile.Read()
		eq(view.state, "private")
		eq(view.categories[2].pp, b.ns.Ledger:Points().DEL)
		falsy(view.detail)
		local stats = a.ns.OtherProfile.Statistics()
		eq(#stats.rules, 0)
		eq(#stats.confirmed, 0)
		truthy(stats.total > 0)
		s:check()
	end)

	it("says when there is no answer, and when the player is not heard any more", function()
		local s, a, b = pages({ seed = 25 })
		s:advance(90)
		b:logout()
		truthy(a.ns.OtherProfile.Open(b.key))
		eq(a.ns.OtherProfile.Read().state, "waiting")
		s:advance(200)
		eq(a.ns.OtherProfile.Read().state, "noanswer")
		truthy(a.ns.OtherProfile.Read().global.label)
		a.ns.OtherProfile.Close()
		s:advance(3600)
		truthy(a.ns.OtherProfile.Open(b.key))
		eq(a.ns.OtherProfile.Read().state, "unheard")
		s:check()
	end)

	it("shows a profile that fails a check with a neutral sentence", function()
		local s, a = pages({ seed = 26 })
		s:advance(30)
		local key, peak = "Odd-Ashgrove-Forever", { GP = 3 }
		for _, cat in ipairs(a.ns.Ladder.CATEGORIES) do peak[cat] = 2 end
		truthy(a.ns.ProfileStore:Beacon(key, { v = math.floor((NOW - 1767225600) / 60), rv = 1, gp = 0, peak = peak, fc = 0,
			vr = 0, h = 1, fl = a.ns.Codec.FLAG_UNCOVERED, av = { 0, 4, 0 } }, NOW))
		truthy(a.ns.OtherProfile.Open(key))
		truthy(a.ns.OtherProfile.Read().flagged)
		local text = holder(a).profile.header.text:GetText()
		contains(text, a.ns.L.UI_OTHER_FLAGGED)
		falsy(text:lower():find("cheat", 1, true))
		s:check()
	end)

	it("is not there for one's own characters or for a player nothing is known about", function()
		local s, a, b = pages({ seed = 27 })
		s:advance(90)
		local calls = counting(a)
		falsy(a.ns.OtherProfile.Open(a.key))
		falsy(a.ns.OtherProfile.Open("Nobody-Ashgrove-Forever"))
		falsy(a.ns.OtherProfile.Open("not a key"))
		a.ns.Config:Account().myChars[b.key] = { publicAlt = false }
		falsy(a.ns.OtherProfile.Open(b.key))
		eq(a.ns.OtherProfile.key, nil)
		eq(#calls, 0)
		s:check()
	end)

	it("says so when the profile goes out of the store while it is open, and saves nothing of our own", function()
		local s, a, b = pages({ seed = 28 })
		s:advance(90)
		local own = a.ns.Config.Copy(a:char().points)
		truthy(a.ns.OtherProfile.Open(b.key))
		s:advance(60)
		truthy(holder(a).profile:Open("DEL"))
		a.E.AzerothPrestigeDB.profiles[b.key] = nil
		a.ns.ProfileView.Refresh()
		eq(a.ns.OtherProfile.Read().state, "gone")
		contains(holder(a).profile.header.text:GetText(), a.ns.L.UI_OTHER_STATE_GONE)
		falsy(holder(a).profile.grid:IsShown())
		falsy(holder(a).profile.details:IsShown())
		a.ns.MainFrame:Open("profile", "stats")
		falsy(holder(a, "stats").stats.body:IsShown())
		deepEq(a:char().points, own)
		eq(a:char().settings.featuredCategory, nil)
		s:check()
	end)
end)
