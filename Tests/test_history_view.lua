-- UI/HistoryView (M3.6, SPEC-08 §14.1, §14.8, SPEC-02 §8.5-§8.6, ui-style §5.5): the model of the History (rows,
-- filters, reasons, subjects, totals) and the view over a pooled table, with a ledger of 5 000 events, in both
-- languages and in every theme. New in Azeroth Prestige.

local function on() before_boot(function(M) M.features = { ui = true } end) end
local function V() return NS.HistoryView end
local function W() return NS.MainFrame end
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

local function record(ruleId, k, c, ago, why, src)
	local event, reason = NS.Ledger:Record(ruleId, k, c, { t = now() - (ago or 0), why = why, src = src })
	truthy(event, tostring(reason))
	return event
end
local function quest(id, ago, why, src) return record("ADV_QUEST", "q:" .. id, { l = 40, pl = 40 }, ago, why, src) end

local function open()
	local f = W():Open("history")
	return f.holders.history.history, f.holders.history
end
local function wait() Mock.Advance(V().REFRESH_DELAY + 0.1) end

local function rowOf(view, i) return view.table:VisibleRows()[i] end

-- The When column holds its longest texts whole. The mock has no font metrics, so each text has the width of the
-- client's: Mono is JetBrains Mono, whose every character advances 600 units of 1 000 (ui-style §5.5).
local MONO_ADVANCE = 0.6

local function whenFits()
	local late = os.time({ year = 2028, month = 12, day = 28, hour = 23, min = 58 })
	NS.Config:Char().compact["ADV_QUEST:q:1"] = { n = 2, pp = 80, pv = 0, t1 = late - 90 * DAY, t2 = late }
	record("ADV_QUEST", "q:2", { l = 40, pl = 40 }, now() - late)
	local view, holder = open()
	-- the default window and the smallest one
	for _, size in ipairs({ { 788, 392 }, { 688, 312 } }) do
		holder:SetSize(size[1], size[2])
		Mock.RunScript(holder, "OnSizeChanged")
		Mock.RunScript(view.table, "OnSizeChanged")
		eq(view.table.shrink, 1, "no column is shrunk")
		local rows = view.table:VisibleRows()
		eq(#rows, 2)
		eq(rows[1].cells.when:GetText(), NS.Compat.Time.DateTime(late))
		eq(rows[2].cells.when:GetText(), NS.L["UI_HIST_UNTIL"]:format(NS.Compat.Time.Date(late)))
		for _, row in ipairs(rows) do
			local text = row.cells.when:GetText()
			local width = #text * MONO_ADVANCE * NS.Theme.fontSpecs.Mono[2]
			truthy(width <= row.cells.when:GetWidth(), text .. ": " .. width .. " > " .. row.cells.when:GetWidth())
		end
	end
end

-- n events written straight into the saved ledger (recording thousands one by one only measures the hash).
local function fill(n)
	local db, t = NS.Config:Char(), now()
	for i = 1, n do
		local voided = i % 10 == 0
		db.ledger[i] = { id = ("%016x"):format(i), t = t - (n - i) * 60, r = i % 3 == 0 and "PAT_AREA" or "ADV_QUEST",
			k = (i % 3 == 0 and "area:" or "q:") .. i, c = {}, rv = 1, tl = 1, pp = voided and 0 or 5,
			why = voided and "BOOST:G" or nil }
	end
end

describe("History with the switch off", function()
	before_boot(function(M) M.features = { ui = false } end)

	it("builds nothing", function()
		eq(W():Open("history"), nil)
		eq(V().view, nil)
		eq(AzerothPrestigeFrame, nil)
	end)
end)

describe("History, the model", function()
	on()

	it("lists the events from the newest, with the points and the reason", function()
		quest(1, 120)
		quest(2, 60, "BOOST:G")
		record("PAT_AREA", "area:7", {}, 0)
		local rows, counts = V().Rows()
		eq(#rows, 3)
		eq(counts.events, 3)
		eq(rows[1].ruleId, "PAT_AREA")
		eq(rows[1].cat, "PAT")
		eq(rows[2].why, "BOOST:G")
		eq(rows[2].pp, 0)
		eq(rows[3].pp, 60)
	end)

	it("filters by category and hides the voided events", function()
		quest(1, 120)
		quest(2, 60, "BOOST:A1")
		record("PAT_AREA", "area:7", {}, 0)
		eq(#V().Rows({ category = "ADV" }), 2)
		eq(#V().Rows({ category = "PAT" }), 1)
		eq(#V().Rows({ category = "DEL" }), 0)
		eq(#V().Rows({ category = "all", voided = false }), 2)
		eq(#V().Rows({ category = "ADV", voided = false }), 1)
	end)

	it("adds the compacted totals at the end, one row per rule", function()
		local db = NS.Config:Char()
		db.compact["ADV_QUEST:q:1"] = { n = 2, pp = 80, pv = 0, t1 = now() - 90 * DAY, t2 = now() - 60 * DAY }
		db.compact["ADV_QUEST:q:2"] = { n = 1, pp = 40, pv = 0, t1 = now() - 70 * DAY, t2 = now() - 50 * DAY }
		db.compact["PAT_FLIGHT:node:1"] = { n = 1, pp = 25, pv = 0, t1 = now() - 80 * DAY, t2 = now() - 80 * DAY }
		quest(3, 0)
		local rows, counts = V().Rows()
		eq(#rows, 3)
		eq(counts.events, 1)
		eq(counts.compacted, 4)
		truthy(rows[2].summary)
		eq(rows[2].ruleId, "ADV_QUEST")
		eq(rows[2].n, 3)
		eq(rows[2].pp, 120)
		eq(rows[2].t, now() - 50 * DAY)
		eq(rows[2].t1, now() - 90 * DAY)
		eq(rows[3].ruleId, "PAT_FLIGHT")
		eq(#V().Rows({ category = "PAT" }), 1)
		eq(#V().Rows({ voided = false }), 3, "totals have no voided events to hide")
		eq(V().Activity(rows[2]), "Quest completed · compacted events: 3")
		local tip = V().Explain(rows[2])
		eq(tip[1], "Quest completed")
	end)

	it("says every reason in words", function()
		for _, why in ipairs({ "BOOST:G", "BOOST:A1", "BOOST:A2", "BOOST:A3", "BOOST:A4", "ALT", "CAP", "LIMIT", "OFF",
			"UNKNOWN_RULE" }) do
			local short, full = V().Reason(why)
			truthy(short ~= "" and short ~= why and short ~= "No points", why)
			truthy(full ~= "" and full ~= why, why)
		end
		eq(V().Reason("BOOST:G"), "Boost: in your group")
		eq(V().Reason("ALT"), "Your own character")
		eq(V().Reason("BAD_POINTS"), "No points")
		eq(V().Reason("SOMETHING:NEW"), "No points")
	end)

	it("names the subject when the client can, else its number", function()
		Mock.questTitles[812] = "An Invented Errand"
		Mock.factionNames[69] = "Invented Faction"
		Mock.instanceNames[33] = "Invented Keep"
		Mock.areaNames[7] = "Invented Hollow"
		Mock.maps[14] = { name = "Invented Vale" }
		eq(V().Subject("q:812"), "An Invented Errand")
		eq(V().Subject("qr:812@20000"), "An Invented Errand")
		eq(V().Subject("q:813"), "Quest #813")
		eq(V().Subject("rep:69:5"), "Invented Faction")
		eq(V().Subject("inst:33"), "Invented Keep")
		eq(V().Subject("area:7"), "Invented Hollow")
		eq(V().Subject("zone:14"), "Invented Vale")
		eq(V().Subject("cont:15"), "Continent #15")
		eq(V().Subject("enc:1234"), "Boss #1234")
		eq(V().Subject("rc:55#abcd"), "Recipe #55")
		eq(V().Subject("sk:165:20"), "Profession #165")
		eq(V().Subject("sec:s01"), "Secret s01")
		eq(V().Subject("wk:1"), nil)
		eq(V().Subject("nonsense"), nil)
		eq(V().Subject(nil), nil)
		C_QuestLog.GetTitleForQuestID = nil
		eq(V().Subject("q:812"), "Quest #812", "a client without the function")
	end)

	it("explains the rule of a row and the reason of a voided one", function()
		quest(1, 0, "BOOST:G")
		local row = V().Rows()[1]
		local out = {}
		for _, line in ipairs(V().Explain(row)) do out[#out + 1] = type(line) == "table" and line.text or line end
		local all = table.concat(out, "\n")
		contains(all, "Quest completed")
		contains(all, "Adventurer: quests and reputation")
		contains(all, "Quest #1")
		contains(all, "0 PP")
		contains(all, "much higher level player helps you")
		contains(all, "No points: a group member is 10 or more levels above you.")
		contains(all, "Reason code: BOOST:G")
		local notes = table.concat(V().RuleNotes("PAT_AREA"), "\n")
		contains(notes, "once for each character")
		eq(#V().RuleNotes("ADV_FUTURE"), 0)
		eq(#V().Explain({ ruleId = "ADV_FUTURE", t = now(), pp = 0, ev = { k = "x" } }), 2)
		for id, rule in pairs(NS.Rulesets[NS.Ruleset.Current()].rules) do
			truthy(#V().RuleNotes(id) >= 1, id)
			if rule.cap then contains(table.concat(V().RuleNotes(id), "\n"), "Limit:", id) end
		end
	end)

	it("keeps a safe filter", function()
		deepEq(V().Filter(), { category = "all", voided = true })
		NS.Config:Set("char.settings.historyFilter", { category = "PAT", voided = false })
		deepEq(V().Filter(), { category = "PAT", voided = false })
		NS.Config:Set("char.settings.historyFilter", { category = "MER", voided = "x" })
		deepEq(V().Filter(), { category = "all", voided = true }, "a tracker that is off")
		NS.Config:Set("char.settings.historyFilter", { category = 7 })
		eq(V().Filter().category, "all")
	end)
end)

describe("the History view", function()
	on()

	it("shows when, category, activity, points and status", function()
		quest(1, 60)
		quest(2, 0, nil, "BF")
		local view = open()
		local row = rowOf(view, 1)
		eq(row.cells.when:GetText(), NS.Compat.Time.DateTime(now()))
		eq(row.category:GetText(), "ADV")
		truthy(row.emblem:IsShown())
		eq(row.cells.what:GetText(), "Quest completed · Quest #2")
		eq(row.cells.pp:GetText(), "60")
		truthy(row.status:IsShown())
		eq(row.status.label:GetText(), "Imported")
		falsy(rowOf(view, 2).status:IsShown(), "a counted event has no label")
		eq(view.count:GetText(), "Events: 2")
	end)

	it("shows the date, the minutes and the until date whole", whenFits)

	it("keeps a long name on one line, for the client to cut with dots, and whole in the tooltip", function()
		local name = "The Very Long Errand of the Last Bell beneath the Drowned Tower of an Invented Valley"
		Mock.questTitles[812] = name
		quest(812, 0)
		local view = open()
		local row = rowOf(view, 1)
		eq(row.cells.what._wordWrap, false)
		truthy(row.cells.what:GetWidth() > 0, "a width, without which the client cannot cut the text")
		eq(row.cells.what:GetText(), "Quest completed · " .. name)
		Mock.RunScript(row, "OnEnter")
		contains(table.concat(NS.Widgets.Tooltip.Lines(), "\n"), name)
	end)

	it("strikes a voided event through and says why in words, with the code in the tooltip", function()
		quest(1, 60)
		quest(2, 0, "BOOST:G")
		local view = open()
		local voided, counted = rowOf(view, 1), rowOf(view, 2)
		for _, id in ipairs({ "when", "what", "pp" }) do
			truthy(voided.strikes[id]:IsShown(), id)
			falsy(counted.strikes[id]:IsShown(), id)
		end
		eq(voided.cells.pp:GetText(), "0")
		eq(voided.status.label:GetText(), "Boost: in your group")
		eq(voided.status.tone, "void")
		Mock.RunScript(voided, "OnEnter")
		local tip = table.concat(NS.Widgets.Tooltip.Lines(), "\n")
		contains(tip, "a group member is 10 or more levels above you")
		contains(tip, "BOOST:G")
		Mock.RunScript(voided, "OnLeave")
		falsy(NS.Widgets.Tooltip.IsShown())
	end)

	it("shows an alt event with its words", function()
		NS.Config:Char().ledger[1] = { id = "00000000000000aa", t = now(), r = "MER_TRADE", k = "opp:x", c = {}, rv = 1,
			tl = 1, pp = 0, why = "ALT" }
		local view = open()
		eq(rowOf(view, 1).status.label:GetText(), "Your own character")
	end)

	it("has a chip per category with a tracker, and the switch for the voided events", function()
		quest(1, 120)
		quest(2, 60, "BOOST:G")
		record("PAT_AREA", "area:7", {}, 0)
		local view = open()
		local ids = {}
		for _, chip in ipairs(view.chips) do ids[#ids + 1] = chip.id end
		deepEq(ids, { "all", "DEL", "PAT", "ADV", "ART" })
		truthy(view.chips.all:IsSelected())
		view.chips.ADV:Click()
		eq(#view.table:VisibleRows(), 2)
		truthy(view.chips.ADV:IsSelected())
		falsy(view.chips.all:IsSelected())
		view.toggle:Click()
		eq(#view.table:VisibleRows(), 1)
		falsy(view.toggle:IsOn())
		deepEq(NS.Config:Get("char.settings.historyFilter"), { category = "ADV", voided = false })
		view.chips.DEL:Click()
		eq(#view.table:VisibleRows(), 0)
		contains(texts(view.table), "No activity matches these filters.")
	end)

	it("says when there is nothing yet", function()
		local view = open()
		contains(texts(view.table), "No activity yet.")
		eq(view.count:GetText(), "Events: 0")
	end)

	it("shows the totals last, in any order", function()
		local db = NS.Config:Char()
		db.compact["ADV_QUEST:q:1"] = { n = 2, pp = 900, pv = 0, t1 = now() - 90 * DAY, t2 = now() - 60 * DAY }
		quest(1, 60)
		quest(2, 0)
		local view = open()
		eq(view.count:GetText(), "Events: 2 · 2 more in totals")
		local function last() return view.table:GetData()[#view.table:GetData()] end
		truthy(last().summary)
		local row = rowOf(view, 3)
		truthy(row.total:IsShown())
		eq(row.status.label:GetText(), "Total")
		eq(row.cells.when:GetText(), "until " .. NS.Compat.Time.Date(now() - 60 * DAY))
		eq(row.cells.pp:GetText(), "900")
		falsy(rowOf(view, 1).total:IsShown(), "the first row is an event")
		view.table:Click("pp")
		view.table:Click("pp")
		eq(view.table:GetSort(), "pp")
		truthy(last().summary)
		for _, id in ipairs({ "when", "cat", "what", "status" }) do
			view.table:Click(id)
			truthy(last().summary, id)
		end
		eq(NS.Config:Get("char.settings.tableSort")["history.table"].id, "status")
	end)

	it("follows the ledger while it is open, voided events too", function()
		local view = open()
		quest(1, 0)
		wait()
		eq(#view.table:VisibleRows(), 1)
		quest(2, 0, "BOOST:G")   -- no points change: only the ledger does
		wait()
		eq(#view.table:VisibleRows(), 2)
		W():Close()
		quest(3, 0)
		wait()
		eq(#view.table:GetData(), 2, "nothing is read while the window is closed")
		W():Open("history")
		eq(#view.table:GetData(), 3)
	end)

	it("wraps the toolbar and fits the smallest window", function()
		local view, holder = open()
		holder:SetSize(688, 312)
		Mock.RunScript(holder, "OnSizeChanged")
		eq(view.table:GetWidth(), 688)
		eq(view.table:GetHeight() + view.top, 312)
	end)

	it("comes back with the filter of last time", function()
		NS.Config:Set("char.settings.historyFilter", { category = "ADV", voided = false })
		local view = open()
		truthy(view.chips.ADV:IsSelected())
		falsy(view.toggle:IsOn())
	end)
end)

describe("a ledger of 5 000 events", function()
	on()

	-- Counts the frames and regions made while fn runs.
	local function made(fn)
		local n = 0
		local create = CreateFrame
		local probe = create("Frame")
		local meta = getmetatable(probe).__index
		local texture, font = meta.CreateTexture, meta.CreateFontString
		CreateFrame = function(...) n = n + 1 return create(...) end
		meta.CreateTexture = function(...) n = n + 1 return texture(...) end
		meta.CreateFontString = function(...) n = n + 1 return font(...) end
		local ok, err = pcall(fn)
		CreateFrame, meta.CreateTexture, meta.CreateFontString = create, texture, font
		assert(ok, err)
		return n
	end

	it("scrolls with a fixed pool of rows: nothing is made", function()
		fill(5000)
		local view = open()
		local t = view.table
		eq(#t:GetData(), 5000)
		eq(view.count:GetText(), "Events: 5 000")
		truthy(#t.rows <= V().MAX_POOL, #t.rows)
		eq(#t.rows, V().POOL)
		local capacity = t:Capacity()
		eq(#t:VisibleRows(), capacity)
		local newest = rowOf(view, 1).data
		eq(newest.t, now())
		-- a tooltip once, so that its own frame exists before the count
		Mock.RunScript(rowOf(view, 1), "OnEnter")
		local asked = 0
		local title = C_QuestLog.GetTitleForQuestID
		C_QuestLog.GetTitleForQuestID = function(...) asked = asked + 1 return title(...) end
		local steps = 0
		eq(made(function()
			while t.offset < #t:GetData() - capacity and steps < 5000 do
				Mock.RunScript(t.list, "OnMouseWheel", -1)
				steps = steps + 1
			end
		end), 0, "frames or regions made while scrolling")
		C_QuestLog.GetTitleForQuestID = title
		eq(t.offset, 5000 - capacity)
		eq(rowOf(view, capacity).data.t, now() - 4999 * 60, "the oldest at the bottom")
		truthy(asked <= (steps + 1) * (capacity + 1), "names are asked for the rows on screen only: " .. asked)
		eq(#t.rows, V().POOL)
	end)

	it("keeps its place when an event arrives, and goes to the top for a new filter", function()
		fill(5000)
		local view = open()
		view.table:SetOffset(2000)
		quest(900001, 0)
		wait()
		eq(view.table.offset, 2000)
		eq(#view.table:GetData(), 5001)
		view.chips.PAT:Click()
		eq(view.table.offset, 0)
		eq(#view.table:GetData(), 1666)
	end)

	it("never grows past the most rows, however tall the window", function()
		fill(5000)
		local view, holder = open()
		holder:SetSize(1600, 4000)
		Mock.RunScript(holder, "OnSizeChanged")
		view.table.list:SetSize(1600, 3900)
		Mock.RunScript(view.table, "OnSizeChanged")
		truthy(#view.table.rows <= V().MAX_POOL, #view.table.rows)
		truthy(#view.table.rows > V().POOL)
	end)
end)

describe("History in Italian and in every theme", function()
	before_boot(function(M)
		M.features = { ui = true }
		M.player.locale = "itIT"
	end)

	it("writes the words in Italian", function()
		quest(1, 0, "BOOST:G")
		local view = open()
		eq(rowOf(view, 1).status.label:GetText(), "Boost: nel gruppo")
		eq(view.toggleLabel:GetText(), "Mostra annullati")
		contains(texts(view.holder), "EVENTO")
		Mock.RunScript(rowOf(view, 1), "OnEnter")
		contains(table.concat(NS.Widgets.Tooltip.Lines(), "\n"), "un membro del gruppo ha 10 o più livelli")
	end)

	it("shows the date, the minutes and the until date whole", whenFits)

	it("switches theme without a reload", function()
		NS.Config:Char().ledger[1] = { id = "00000000000000ab", t = now(), r = "MER_TRADE", k = "opp:x", c = {}, rv = 1,
			tl = 1, pp = 0, why = "ALT" }
		local view = open()
		for _, id in ipairs(NS.Theme.ORDER) do
			NS.Config:Set("account.settings.theme", id)
			eq(rowOf(view, 1).status.label:GetText(), "Tuo personaggio", id)
		end
	end)
end)
