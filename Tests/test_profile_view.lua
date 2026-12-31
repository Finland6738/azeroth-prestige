-- UI/ProfileView (M3.5, SPEC-08 §14.2, SPEC-11 Q3, ui-style §5.1-§5.4): the model of the profile and its three levels
-- (Overview, the details of a category, Statistics) with the page of the title roll, in both languages and in every
-- theme. New in Azeroth Prestige.

local function on() before_boot(function(M) M.features = { ui = true } end) end
local function V() return NS.ProfileView end
local function W() return NS.MainFrame end
local function L() return NS.Ladder end
local DAY = 86400

local function texts(frame)
	local out = {}
	local function walk(f)
		if f._type == "FontString" and f:IsShown() and f:GetText() and f:GetText() ~= "" then
			out[#out + 1] = f:GetText()
		end
		for _, r in ipairs(f._regions) do walk(r) end
		for _, c in ipairs(f._children) do if c:IsShown() then walk(c) end end
	end
	walk(frame)
	return table.concat(out, "\n")
end

local function now() return NS.Compat.Time.Server() end

-- One counted event of `ruleId`, `ago` seconds old.
local function record(ruleId, k, c, ago, src)
	local event, why = NS.Ledger:Record(ruleId, k, c, { t = now() - (ago or 0), src = src })
	truthy(event, tostring(why))
	return event
end
local function quest(id, level, ago, src) return record("ADV_QUEST", "q:" .. id, { l = level, pl = level }, ago, src) end

local function open(pageId)
	local f = W():Open("profile", pageId)
	return f.holders["profile:" .. (pageId or "overview")]
end
local function wait() Mock.Advance(V().REFRESH_DELAY + 0.1) end

local function shownRows(t)
	local out = {}
	for _, r in ipairs(t:VisibleRows()) do out[#out + 1] = r.data end
	return out
end

describe("with the switch off", function()
	before_boot(function(M) M.features = { ui = false } end)

	it("builds nothing of the profile", function()
		eq(W():Open("profile", "overview"), nil)
		eq(next(V().pages), nil)
		eq(AzerothPrestigeFrame, nil)
	end)
end)

describe("the model", function()
	on()

	it("reads a standing: step, label, points to the next division and the bar", function()
		local s = V().Standing(0)
		eq(s.step, 1)
		eq(s.label, "Wood IV")
		eq(s.toNext, L().Threshold(2))
		eq(s.nextLabel, "Wood III")
		eq(s.fraction, 0)
		local a, b = L().Threshold(10), L().Threshold(11)
		s = V().Standing(a + (b - a) / 2)
		eq(s.step, 10)
		near(s.fraction, 0.5, 0.001)
		local top = V().Standing(L().Threshold(L().STEPS) + 5)
		eq(top.label, "Dragonite I")
		eq(top.toNext, nil)
		eq(top.fraction, 1)
		eq(V().Standing(L().Threshold(2, true), true).label, "Wood III", "the Global ladder")
	end)

	it("lists the 8 categories with the switch of their trackers", function()
		quest(1, 40)
		local list = V().Categories()
		eq(#list, 8)
		for i, entry in ipairs(list) do eq(entry.id, L().CATEGORIES[i]) end
		eq(list[4].id, "ADV")
		eq(list[4].pp, 60)
		truthy(list[4].on and list[2].on and list[3].on and list[6].on)
		for _, i in ipairs({ 1, 5, 7, 8 }) do falsy(list[i].on, list[i].id) end
	end)

	it("gives the next division, the next material rank and the next apex threshold", function()
		NS.Config:Char().points.ADV = L().Threshold(2) + 1
		local d = V().Details("ADV")
		eq(d.label, "Wood III")
		eq(d.nextLabel, "Wood II")
		eq(d.nextRank.name, "Bone")
		eq(d.nextRank.toNext, L().Threshold(5) - d.pp)
		eq(d.apex.id, "CHALLENGER")
		eq(d.apex.toNext, L().APEX[1].threshold - d.pp)
		NS.Config:Char().points.ADV = L().APEX[1].threshold
		d = V().Details("ADV")
		eq(d.label, "Dragonite I")
		eq(d.nextRank, nil)
		eq(d.toNext, nil)
		eq(d.apex.id, "MASTER")
		NS.Config:Char().points.ADV = L().LEGEND_THRESHOLD
		eq(V().Details("ADV").apex, nil)
	end)

	it("dates every step reached from the events, in time order", function()
		quest(1, 60, 5 * DAY)   -- 90 PP
		quest(2, 60, 3 * DAY)   -- 180: Wood III (100)
		quest(3, 60, 1 * DAY)   -- 270: Wood II (200)
		local dates = V().ReachDates("ADV")
		eq(dates[1], nil)
		eq(dates[2].t, now() - 3 * DAY)
		eq(dates[2].by, false)
		eq(dates[3].t, now() - 1 * DAY)
		eq(dates[4], nil)
		eq(next(V().ReachDates("DEL")), nil)
	end)

	it("a step passed inside a summary of old events is dated 'by' its newest one", function()
		local db = NS.Config:Char()
		db.compact["ADV_QUEST:q:old"] = { n = 3, pp = 150, pv = 0, t1 = now() - 90 * DAY, t2 = now() - 60 * DAY }
		db.points.ADV = 150
		quest(9, 60, DAY)   -- 240: Wood II
		local dates = V().ReachDates("ADV")
		eq(dates[2].t, now() - 60 * DAY)
		eq(dates[2].by, true)
		eq(dates[3].by, false)
		local list = NS.Ledger:Aggregates()
		eq(#list, 1)
		eq(list[1].ruleId, "ADV_QUEST")
		eq(list[1].cat, "ADV")
		db.compact["BOGUS"] = { n = 1, pp = 1, t2 = 1 }
		db.compact["ADV_QUEST:q:bad"] = "no"
		eq(#NS.Ledger:Aggregates(), 1)
	end)

	it("makes a timeline: two steps to come, the current one and the ones below", function()
		quest(1, 60, 2 * DAY)
		quest(2, 60, DAY)
		local rows = V().Timeline("ADV")
		eq(#rows, 4)
		eq(rows[1].label, "Wood I")
		eq(rows[1].state, "next")
		eq(rows[1].threshold, L().Threshold(4))
		eq(rows[2].state, "next")
		eq(rows[3].state, "current")
		eq(rows[3].label, "Wood III")
		eq(rows[3].t, now() - DAY)
		eq(rows[4].state, "past")
		eq(rows[4].t, nil)
		NS.Config:Char().points.ADV = L().Threshold(L().STEPS)
		rows = V().Timeline("ADV")
		eq(#rows, L().STEPS)
		eq(rows[1].state, "current")
		eq(rows[2].t, nil, "points the events do not explain have no date")
	end)

	it("has a name for every rule, and never shows an id", function()
		for id in pairs(NS.Rulesets[NS.Ruleset.Current()].rules) do
			local name = V().RuleName(id)
			truthy(name ~= "" and name ~= id, id)
		end
		eq(V().RuleName("ADV_FUTURE"), "Other activity")
	end)

	it("counts per rule, with the summaries, without the voided events", function()
		quest(1, 40, 2 * DAY)
		quest(2, 40, DAY)
		record("PAT_AREA", "area:1", {})
		local voided = NS.Ledger:Record("PAT_AREA", "area:2", {}, { why = "BOOST:G" })
		eq(voided.why, "BOOST:G")
		NS.Config:Char().compact["ADV_QUEST:q:old"] = { n = 4, pp = 200, pv = 0, t1 = 1, t2 = now() - 60 * DAY }
		NS.Config:Char().compact["PAT_FLIGHT:n:1"] = { n = 1, pp = 0, pv = 0, t1 = 1, t2 = 2 }
		local stats = V().Statistics()
		eq(#stats.rules, 2)
		eq(stats.rules[1].id, "ADV_QUEST", "the most points first")
		eq(stats.rules[1].count, 6)
		eq(stats.rules[1].pp, 320)
		eq(stats.rules[1].last, now() - DAY)
		eq(stats.rules[2].id, "PAT_AREA")
		eq(stats.rules[2].count, 1)
		eq(stats.rules[2].pp, 25)
		eq(#stats.shares, 8)
		eq(stats.total, 145, "the shares are those of the saved points")
		eq(stats.shares[4].percent, 83)
		eq(stats.shares[3].percent, 17)
		eq(stats.shares[1].percent, 0)
	end)

	it("ranks the 5 best weeks, with their Monday and main category, without the import", function()
		for week = 1, 3 do quest(week, 20 + week * 10, week * 7 * DAY) end
		record("PAT_AREA", "area:1", {}, 7 * DAY)
		record("PAT_FLIGHT", "n:1", {}, 7 * DAY)
		record("ART_SKILL", "s:1", {}, 7 * DAY, "BF")
		local weeks = V().Statistics().weeks
		eq(#weeks, 3)
		eq(weeks[1].pp, 130, "45 + 25 + 60")
		eq(weeks[1].cat, "PAT")
		eq(weeks[2].pp, 75)
		eq(weeks[2].cat, "ADV")
		eq(date("!%w", weeks[1].monday), "1", "a Monday")
		for week = 4, 8 do quest(week, 10, week * 3 * DAY) end
		truthy(#V().Statistics().weeks <= V().WEEKS)
	end)

	it("reads the character, and copes with a client that says little", function()
		Mock.player.guild = "Invented Guild"
		local who = V().Character()
		eq(who.name, "Testchar")
		eq(who.level, 60)
		eq(who.race, "Orc")
		eq(who.className, "Warrior")
		eq(who.classFile, "WARRIOR")
		eq(who.guild, "Invented Guild")
		UnitRace, UnitClass, GetGuildInfo = nil, nil, nil
		who = V().Character()
		eq(who.race, nil)
		eq(who.className, nil)
		eq(who.guild, nil)
		Mock.player.guild = nil
		eq(V().Character().guild, nil, "a player without a guild")
	end)
end)

describe("the name of a WoW Forever character", function()
	on()
	before_boot(function(M) M.player.realm, M.player.surname = "", "Ashgrove" end)

	it("is shown as Name Surname, and saved as Name-Surname-Forever", function()
		eq(V().Character().name, "Testchar Ashgrove")
		contains(texts(open().profile.me), "Testchar Ashgrove · 60")
		eq(AzerothPrestigeCharDB.charKey, "Testchar-Ashgrove-Forever")
		truthy(AzerothPrestigeDB.myChars["Testchar-Ashgrove-Forever"])
	end)
end)

describe("the Overview", function()
	on()

	it("is the page the window opens on, under three pages", function()
		local f = W():Open()
		eq(W().view, "profile")
		eq(W().page, "overview")
		deepEq(f.subBars.profile.order, { "overview", "titles", "stats" })
		truthy(f.holders["profile:overview"].profile)
	end)

	it("shows the character, the Global badge and the placeholders of M4 and M6", function()
		Mock.player.guild = "Invented Guild"
		local view = open().profile
		local all = texts(view.me)
		contains(all, "Testchar · 60")
		contains(all, "Orc Warrior")
		contains(all, "<Invented Guild>")
		contains(all, "GLOBAL")
		contains(all, "Wood IV")
		contains(all, "0 GP")
		contains(all, "+" .. W().Number(L().Threshold(2, true)) .. " GP to Wood III")
		contains(all, "(vr): — (M4)")
		contains(all, "(M6)")
		eq(view.me.badge.rank:GetTexture(), NS.Badges.Rank(1).texture)
		eq(view.me.badge.emblem:GetTexture(), NS.Badges.Category("GLOBAL", { size = 48 }).texture)
		eq(view.me.badge:GetWidth(), 96)
		eq(view.me.dot.token, "family-forge")
	end)

	it("shows the 8 categories with badge, family dot, points and bar", function()
		quest(1, 40)
		local view = open().profile
		eq(#view.cards, 8)
		local card = view.cards.ADV
		local all = texts(card)
		contains(all, "Adventurer")
		contains(all, "Wood IV")
		contains(all, "60 PP")
		contains(all, "+40 PP to Wood III")
		near(card.bar:GetFraction(), 0.6, 0.001)
		eq(card.badge:GetTexture(), NS.Badges.Rank(1, { size = 48 }).texture)
		eq(card.emblem:GetTexture(), NS.Badges.Category("ADV", { size = 48 }).texture)
		eq(card.dot.token, "family-forge")
		eq(card.content:GetAlpha(), 1)
		truthy(card.bar:IsShown())
		eq(card:GetHeight(), 92)
		eq(card:GetWidth(), 252)
	end)

	it("dims a category that is not counted yet, and does not open it", function()
		local view = open().profile
		local card = view.cards.VAN
		near(card.content:GetAlpha(), NS.Theme.STATE.disabledContent, 0.001)
		contains(texts(card), "Not counted yet (M5)")
		falsy(card.bar:IsShown())
		falsy(card:IsEnabled())
		card:Click()
		eq(view.category, nil)
		falsy(view:Open("VAN"))
		falsy(view:Open("NONE"))
	end)

	it("says what a category measures when the pointer is over it", function()
		local view = open().profile
		Mock.RunScript(view.cards.DEL, "OnEnter")
		deepEq(NS.Widgets.Tooltip.Lines(), { "Delver", "dungeons and raids" })
	end)

	it("shrinks with the smallest window and stays inside it", function()
		local holder = open()
		holder:SetSize(688, 312)
		Mock.RunScript(holder, "OnSizeChanged")
		local view = holder.profile
		local card = view.cards.STE
		eq(card:GetHeight(), 72)
		eq(card:GetWidth(), 202)
		eq(card.badge:GetWidth(), 32)
		local _, _, _, x, y = card:GetPoint(1)
		truthy(x + card:GetWidth() <= 688)
		truthy(-y + card:GetHeight() <= 312)
		eq(view.me.badge:GetWidth(), 64)
	end)

	it("follows the points while it is open, once after many changes", function()
		local view = open().profile
		quest(1, 40)
		quest(2, 40)
		contains(texts(view.cards.ADV), "0 PP")
		truthy(NS.Timers:Waiting("ui.profile"))
		wait()
		contains(texts(view.cards.ADV), "120 PP")
		contains(texts(view.me), "120 GP")
	end)

	it("draws the new points when it is opened again, and does nothing while closed", function()
		local view = open().profile
		W():Close()
		quest(1, 40)
		falsy(NS.Timers:Waiting("ui.profile"))
		W():Open()
		contains(texts(view.cards.ADV), "60 PP")
	end)
end)

-- The timeline's date column holds "by <date>" whole. The mock has no font metrics, so the text has the width of the
-- client's: Mono is JetBrains Mono, whose every character advances 600 units of 1 000 (ui-style §5.2).
local MONO_ADVANCE = 0.6

local function byDateFits()
	local old = os.time({ year = 2025, month = 12, day = 28, hour = 12 })
	local db = NS.Config:Char()
	db.compact["ADV_QUEST:q:old"] = { n = 3, pp = 150, pv = 0, t1 = 1, t2 = old }
	db.points.ADV = 150
	local holder = open()
	local view = holder.profile
	view:Open("ADV")
	local t = view.details.timeline
	-- the default window and the smallest one
	for _, size in ipairs({ { 788, 392 }, { 688, 312 } }) do
		holder:SetSize(size[1], size[2])
		Mock.RunScript(holder, "OnSizeChanged")
		Mock.RunScript(t, "OnSizeChanged")
		eq(t.shrink, 1, "no column is shrunk")
		local cell = t:VisibleRows()[3].cells.when
		local text = cell:GetText()
		eq(text, NS.L["UI_PROFILE_BY"]:format(NS.Compat.Time.Date(old)))
		local width = #text * MONO_ADVANCE * NS.Theme.fontSpecs.Mono[2]
		truthy(width <= cell:GetWidth(), text .. ": " .. width .. " > " .. cell:GetWidth())
	end
end

describe("the details of a category", function()
	on()

	it("open in place of the Overview and go back", function()
		quest(1, 60, 2 * DAY)
		quest(2, 60, DAY)
		local holder = open()
		local view = holder.profile
		view.cards.ADV:Click()
		local d = view.details
		truthy(d:IsShown())
		falsy(view.grid:IsShown())
		eq(W().page, "overview", "no third level of tabs")
		local all = texts(d)
		contains(all, "Adventurer")
		contains(all, "Wood III")
		contains(all, "Forge Origins")
		contains(all, "180 PP in total")
		contains(all, "Next division: 20 PP to Wood II")
		contains(all, "Next rank: " .. W().Number(L().Threshold(5) - 180) .. " PP to Bone")
		contains(all, W().Number(L().APEX[1].threshold - 180) .. " PP to the Challenger apex threshold")
		contains(all, "Leaderboard position: — (M6)")
		contains(all, "No apex title yet")
		eq(d.header.badge.rank:GetTexture(), NS.Badges.Rank(2, { size = 96 }).texture)
		eq(d.header.dot.token, "family-forge")
		d.back:Click()
		truthy(view.grid:IsShown())
		falsy(d:IsShown())
		eq(view.category, nil)
	end)

	it("list the timeline with icons, dots, dates and the thresholds to come", function()
		quest(1, 60, 2 * DAY)
		quest(2, 60, DAY)
		local view = open().profile
		view:Open("ADV")
		local t = view.details.timeline
		local rows = shownRows(t)
		eq(#rows, 4)
		local current = t:VisibleRows()[3]
		truthy(current.selection:IsShown())
		eq(current.cells.rank:GetText(), "Wood III")
		eq(current.cells.when:GetText(), date("%Y-%m-%d", now() - DAY))
		eq(current.icon:GetTexture(), NS.Badges.Rank(2, { size = 24 }).texture)
		eq(current.dot.token, "family-forge")
		eq(t:VisibleRows()[1].cells.when:GetText(), W().Number(L().Threshold(4)) .. " PP")
		eq(t:VisibleRows()[4].cells.when:GetText(), "—")
	end)

	it("writes 'by' before a date taken from a summary", function()
		local db = NS.Config:Char()
		db.compact["ADV_QUEST:q:old"] = { n = 3, pp = 150, pv = 0, t1 = 1, t2 = now() - 60 * DAY }
		db.points.ADV = 150
		local view = open().profile
		view:Open("ADV")
		eq(view.details.timeline:VisibleRows()[3].cells.when:GetText(), "by " .. date("%Y-%m-%d", now() - 60 * DAY))
	end)

	it("show a date taken from a summary whole", byDateFits)

	it("say when there is nothing higher", function()
		NS.Config:Char().points.ADV = L().LEGEND_THRESHOLD
		local view = open().profile
		view:Open("ADV")
		local all = texts(view.details)
		contains(all, "No higher division")
		contains(all, "No higher material rank")
		contains(all, "Above every apex threshold")
	end)

	it("follow the points and fit the smallest window", function()
		local holder = open()
		local view = holder.profile
		view:Open("ADV")
		quest(1, 40)
		wait()
		contains(texts(view.details), "60 PP in total")
		holder:SetSize(688, 312)
		Mock.RunScript(holder, "OnSizeChanged")
		eq(view.details.header:GetHeight(), 104)
		eq(view.details.timeline:GetHeight() + 40 + 104 + 8, 312)
		eq(view.details.apex:GetWidth() + view.details.timeline:GetWidth() + 12, 688)
	end)
end)

describe("the title roll", function()
	on()

	it("is empty until the apex ranks", function()
		local holder = open("titles")
		contains(texts(holder), "No apex title yet")
		contains(texts(holder), "(M6)")
		eq(holder.icon:GetWidth(), 48)
	end)
end)

describe("Statistics", function()
	on()

	it("shows the counters per rule, the weeks and the distribution", function()
		quest(1, 40, 2 * DAY)
		quest(2, 40, DAY)
		record("PAT_AREA", "area:1", {}, DAY)
		local holder = open("stats")
		local view = holder.stats
		local rows = view.table:VisibleRows()
		eq(#rows, 2)
		eq(rows[1].cells.rule:GetText(), "Quest completed")
		eq(rows[1].cells.cat:GetText(), "Adventurer")
		eq(rows[1].cells.count:GetText(), "2")
		eq(rows[1].cells.pp:GetText(), "120")
		eq(rows[2].cells.rule:GetText(), "Area discovered")
		local all = texts(holder)
		contains(all, "Adventurer 83%")
		contains(all, "Pathfinder 17%")
		contains(all, "Vanguard 0%")
		contains(all, "Week of ")
		contains(all, "mostly Adventurer")
		truthy(view.segments[4]:IsShown())
		falsy(view.segments[1]:IsShown())
		near(view.segments[4]:GetWidth() + view.segments[3]:GetWidth(), 788, 0.01)
		eq(view.table:GetWidth(), 788 - 240 - 12)
	end)

	it("sorts the counters and remembers the choice", function()
		quest(1, 40)
		record("PAT_AREA", "area:1", {})
		record("PAT_AREA", "area:2", {})
		local view = open("stats").stats
		view.table:Click("count")
		view.table:Click("count")
		eq(view.table:VisibleRows()[1].cells.rule:GetText(), "Area discovered")
		eq(NS.Config:Get("char.settings.tableSort")["profile.stats"].id, "count")
	end)

	it("says when there is nothing yet", function()
		local holder = open("stats")
		local all = texts(holder)
		contains(all, "No counted activity yet.")
		contains(all, "No recent week with points.")
		contains(all, "Adventurer 0%")
		eq(#holder.stats.table:VisibleRows(), 0)
	end)

	it("follows the points while it is open", function()
		local view = open("stats").stats
		quest(1, 40)
		wait()
		eq(#view.table:VisibleRows(), 1)
	end)

	it("fits the smallest window", function()
		for week = 1, 4 do quest(week, 40, week * 7 * DAY) end
		quest(5, 40)
		local holder = open("stats")
		holder:SetSize(688, 312)
		Mock.RunScript(holder, "OnSizeChanged")
		local view = holder.stats
		eq(view.card:GetHeight(), 312 - 76)
		for _, row in ipairs(view.weeks) do
			if row.detail:IsShown() then
				local _, _, _, _, y = row.detail:GetPoint(1)
				truthy(-y < view.card:GetHeight())
			end
		end
	end)
end)

describe("in Italian", function()
	before_boot(function(M)
		M.player.locale = "itIT"
		M.features = { ui = true }
	end)

	it("shows a date taken from a summary whole", byDateFits)

	it("every level is translated", function()
		quest(1, 40)
		local view = open().profile
		contains(texts(view.me), "(vr): — (M4)")
		contains(texts(view.me), "Rank apex e sigilli")
		contains(texts(view.cards.ADV), "+40 PP per Wood III")
		contains(texts(view.cards.MER), "Non ancora contata (M5)")
		view:Open("ADV")
		local all = texts(view.details)
		contains(all, "Panoramica")
		contains(all, "Origini della Forgia")
		contains(all, "Divisione successiva")
		contains(all, "Albo dei titoli")
		contains(texts(open("titles")), "Nessun titolo apex")
		local stats = texts(open("stats"))
		contains(stats, "Quest completata")
		contains(stats, "Settimane migliori")
	end)
end)

describe("the themes", function()
	on()

	it("recolour the three levels without /reload", function()
		quest(1, 40)
		local overview = open()
		local view = overview.profile
		view:Open("ADV")
		local stats = open("stats").stats
		for _, id in ipairs(NS.Theme.ORDER) do
			NS.Theme.Apply(id)
			deepEq({ view.details.header.parts.fill:GetVertexColor() }, { NS.Theme.Color("surface-1", id) })
			deepEq({ view.cards.ADV.pp:GetTextColor() }, { NS.Theme.Color("accent-text", id) })
			deepEq({ view.cards.ADV.dot.fill:GetVertexColor() }, { NS.Theme.Color("family-forge", id) })
			deepEq({ stats.card.parts.fill:GetVertexColor() }, { NS.Theme.Color("surface-1", id) })
			notNil(stats.legend[8].swatch)
		end
	end)
end)
