-- HistoryView: the History tab of the window, the ledger of the local character made readable (SPEC-08 §14.1, §14.8,
-- SPEC-02 §8.5-§8.6, ui-style §5.5). Lua 5.1. New in Azeroth Prestige.
--
-- * A toolbar (one filter chip per category with its tracker on, the switch "Show voided", the count) over a table of
--   the events, newest first, then one row per rule for the old events kept as totals (Ledger:Compact).
-- * A voided event (it has a `why`) gives 0 points: its texts are struck through and the Status column says why in
--   words; the tooltip of a row explains its rule and the reason, with the reason's code.
-- * The first part is the model, pure reading of the Ledger; the second draws it. The table keeps a fixed pool of row
--   frames (Widgets.DataTable): a ledger of thousands of events scrolls without making anything. Names of subjects are
--   asked of the client only for the rows on screen.
-- * Frames are made the first time the view is shown. It reads the ledger again when it is shown and, at most once
--   every REFRESH_DELAY seconds, while the ledger changes. Nothing runs while the switch "ui" is off.
local _, ns = ...

local HistoryView = {}
ns.HistoryView, ns.modules = HistoryView, ns.modules or {}
ns.modules.HistoryView = HistoryView

local L, Theme, Widgets = ns.L, ns.Theme, ns.Widgets
local Ladder, MainFrame, ProfileView = ns.Ladder, ns.MainFrame, ns.ProfileView
local ipairs, type, tostring, tonumber = ipairs, type, tostring, tonumber
local min, max = math.min, math.max
local tsort = table.sort

HistoryView.REFRESH_DELAY = 0.2
HistoryView.ALL = "all"
HistoryView.POOL, HistoryView.MAX_POOL = 12, 40   -- row frames made at first, and at most

local function number(n) return MainFrame.Number(n) end

---------------------------------------------------------------------------------------------------------------------
-- Model
---------------------------------------------------------------------------------------------------------------------
-- The reasons that have their own words (WHY_<R> and UI_HIST_WHY_<R>); any other says "no points".
local REASONS = { BOOST_G = true, BOOST_A1 = true, BOOST_A2 = true, BOOST_A3 = true, BOOST_A4 = true, ALT = true,
	CAP = true, LIMIT = true, OFF = true, UNKNOWN_RULE = true }

-- The words of a reason: the short label of the Status column and the full sentence of the tooltip.
function HistoryView.Reason(why)
	local key = tostring(why):gsub(":", "_")
	if REASONS[key] then return L["UI_HIST_WHY_" .. key], L["WHY_" .. key] end
	return L["UI_HIST_WHY_OTHER"], L["WHY_OTHER"]
end

local function zoneName(id)
	local info = ns.Compat.Map.Info(id)
	return info and info.name
end
local function questName(id) return ns.Compat.Quests.Title(id) end

-- Per kind of contextKey (SPEC-04 §10.5): the client's name of the id, when it can give one.
local NAMES = {
	q = questName,
	qr = questName,
	rep = function(id) return ns.Compat.Reputation.Name(id) end,
	inst = function(id) return ns.Compat.Instance.Name(id) end,
	area = function(id) return ns.Compat.Map.AreaName(id) end,
	zone = zoneName,
	cont = zoneName,
	rc = function(id) return ns.Compat.Professions.RecipeName(id) end,
}

-- The kinds that say what the event was about, with the words used when there is no name (UI_HIST_SUBJECT_<KIND>).
local SUBJECTS = { enc = "ENC", inst = "INST", q = "QUEST", qr = "QUEST", rep = "REP", st = "STORY", area = "AREA",
	zone = "ZONE", cont = "CONTINENT", node = "NODE", sec = "SECRET", sk = "SKILL", skm = "SKILL", rc = "RECIPE" }

-- What a contextKey is about: the name of the boss, quest, zone... or "Quest #812"; nil for a key that names nothing.
function HistoryView.Subject(k)
	local kind, rest = tostring(ns.Ledger.Subject(k)):match("^(%a+):(.+)$")
	local label = kind and SUBJECTS[kind]
	if not label then return nil end
	local id = rest:match("^[^:@]+") or rest
	local n = tonumber(id)
	local name = n and NAMES[kind] and NAMES[kind](n)
	if name and name ~= "" then return name end
	return L["UI_HIST_SUBJECT_" .. label]:format(id)
end

-- The rows of the table for a filter { category = a category id or "all", voided = show the voided events }:
-- the events from the newest ({ t, cat, ruleId, pp, why, ev }), then one summary per rule of the events kept as totals
-- ({ summary = true, t, t1, cat, ruleId, n, pp }), newest first. The second result counts them:
-- { events = rows of events, compacted = events inside the summaries }.
function HistoryView.Rows(filter)
	filter = type(filter) == "table" and filter or {}
	local category = filter.category ~= HistoryView.ALL and filter.category or nil
	local showVoided = filter.voided ~= false
	local rows, counts = {}, { events = 0, compacted = 0 }
	local categoryOf = ns.Ledger.CategoryOf
	for ev in ns.Ledger:Iterate() do
		local cat = categoryOf(ev.r)
		if (not category or cat == category) and (showVoided or ev.why == nil) then
			counts.events = counts.events + 1
			rows[#rows + 1] = { t = ev.t, cat = cat, ruleId = ev.r, pp = ev.why == nil and ev.pp or 0, why = ev.why,
				ev = ev }
		end
	end
	local byRule, summaries = {}, {}
	for _, agg in ipairs(ns.Ledger:Aggregates()) do
		if not category or agg.cat == category then
			local s = byRule[agg.ruleId]
			if not s then
				s = { summary = true, cat = agg.cat, ruleId = agg.ruleId, n = 0, pp = 0, t = agg.t2 }
				byRule[agg.ruleId] = s
				summaries[#summaries + 1] = s
			end
			s.n, s.pp, s.t = s.n + agg.n, s.pp + agg.pp, max(s.t, agg.t2)
			if agg.t1 and (not s.t1 or agg.t1 < s.t1) then s.t1 = agg.t1 end
			counts.compacted = counts.compacted + agg.n
		end
	end
	tsort(summaries, function(a, b)
		if a.t ~= b.t then return a.t > b.t end
		return a.ruleId < b.ruleId
	end)
	for _, s in ipairs(summaries) do rows[#rows + 1] = s end
	return rows, counts
end

-- The text of the Activity column.
function HistoryView.Activity(row)
	local name = ProfileView.RuleName(row.ruleId)
	if row.summary then return L["UI_HIST_COMPACTED"]:format(name, number(row.n)) end
	local subject = HistoryView.Subject(row.ev.k)
	if subject then return name .. " · " .. subject end
	return name
end

-- The Status column: its words and the tone of its label, or nil for a plain counted event.
function HistoryView.Status(row)
	if row.summary then return L["UI_HIST_TOTAL"], "neutral" end
	if row.why ~= nil then return (HistoryView.Reason(row.why)), "void" end
	if row.ev.src == "BF" then return L["UI_HIST_IMPORTED"], "neutral" end
	if row.ev.src == "SIM" then return L["UI_HIST_SIMULATED"], "warn" end
	return nil
end

-- The rule of a row explained from the ruleset that scored it: a list of sentences.
function HistoryView.RuleNotes(ruleId, rv)
	local rule = ns.Ruleset.Rule(rv or ns.Ruleset.Current(), ruleId)
	local out = {}
	if not rule then return out end
	if rule.once then out[#out + 1] = L["UI_HIST_RULE_ONCE"] end
	if rule.cap then
		local text = rule.window == "week" and L["UI_HIST_RULE_CAP_WEEK"] or L["UI_HIST_RULE_CAP_DAY"]
		out[#out + 1] = text:format(number(rule.cap))
	end
	if rule.family then out[#out + 1] = L["UI_HIST_RULE_REPEAT"] end
	if rule.lowLevel then out[#out + 1] = L["UI_HIST_RULE_LOW_LEVEL"] end
	if rule.counterpart then out[#out + 1] = L["UI_HIST_RULE_ALT"] end
	out[#out + 1] = L["UI_HIST_RULE_BOOST"]
	return out
end

-- The tooltip of a row: the rule, its category, what it was about, when and how much, how the rule works and, for a
-- voided event, why it gives nothing, with the reason's code.
function HistoryView.Explain(row)
	local lines = { ProfileView.RuleName(row.ruleId) }
	local function add(text, token) lines[#lines + 1] = token and { text = text, token = token } or text end
	if row.cat then
		add(L["UI_HIST_CATEGORY"]:format(Ladder.CATEGORY_NAMES[row.cat], L["CAT_" .. row.cat .. "_DESC"]), "text-2")
	end
	if row.summary then
		add(L["UI_HIST_TOTAL_RANGE"]:format(number(row.n), ns.Compat.Time.Date(row.t1 or row.t),
			ns.Compat.Time.Date(row.t)))
		add(L["UI_PROFILE_PP"]:format(number(row.pp)), "accent-text")
		add(L["UI_HIST_TOTAL_NOTE"], "text-3")
		return lines
	end
	local subject = HistoryView.Subject(row.ev.k)
	if subject then add(subject) end
	add(ns.Compat.Time.DateTime(row.t) .. " · " .. L["UI_PROFILE_PP"]:format(number(row.pp)), "accent-text")
	for _, note in ipairs(HistoryView.RuleNotes(row.ruleId, row.ev.rv)) do add(note, "text-3") end
	if row.why ~= nil then
		local _, full = HistoryView.Reason(row.why)
		add(L["UI_HIST_NO_POINTS"]:format(full), "err")
		add(L["UI_HIST_CODE"]:format(tostring(row.why)), "text-3")
	end
	if row.ev.src == "BF" then add(L["UI_HIST_IMPORTED_NOTE"], "text-3") end
	return lines
end

-- The filter saved for the character, made safe: a category whose tracker is off (or an unknown one) shows all.
function HistoryView.Filter()
	local saved = ns.Config and ns.Config:Get("char.settings.historyFilter")
	saved = type(saved) == "table" and saved or {}
	local switch = ProfileView.TRACKERS[saved.category]
	local category = switch and ns.Features.On(switch) and saved.category or HistoryView.ALL
	return { category = category, voided = saved.voided ~= false }
end

local function saveFilter(filter)
	if ns.Config then
		ns.Config:Set("char.settings.historyFilter", { category = filter.category, voided = filter.voided })
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------------------------
local WIDTH, HEIGHT = 788, 392          -- the holder of a view at the default size (ui-style §4)
local GAP, LINE, COUNT_WIDTH = 8, 32, 230

local function sizeOf(holder)
	local w, h = holder:GetWidth(), holder:GetHeight()
	if not w or w <= 1 then w = WIDTH end
	if not h or h <= 1 then h = HEIGHT end
	return w, h
end

local function token(row) return row.why ~= nil and "text-3" or "text-1" end

-- A line of 1 point over a text (the game's fonts have no strike-through), as wide as what is written.
local function strike(line, cell, side, on)
	line:SetShown(on)
	if not on then return end
	local w = min(cell:GetStringWidth() or 0, cell:GetWidth() or 0)
	line:ClearAllPoints()
	line:SetPoint(side, cell, side, 0, 0)
	line:SetWidth(max(w, 1))
end

local function setupRow(r)
	r.total = r:CreateTexture(nil, "BACKGROUND", nil, -2)
	Theme.Fill(r.total, "surface-2")
	r.total:SetAllPoints(r)
	r.emblem = r:CreateTexture(nil, "ARTWORK")
	r.emblem:SetSize(16, 16)
	r.category = Widgets.Text(r, "Small", "text-2")
	r.category:SetPoint("LEFT", r.emblem, "RIGHT", 4, 0)
	r.status = Widgets.Badge(r, "", "neutral")
	r.strikes = {}
	for _, id in ipairs({ "when", "what", "pp" }) do
		local line = r:CreateTexture(nil, "OVERLAY", nil, 2)
		Theme.Fill(line, "text-3")
		Theme.Crisp(line)
		line:SetHeight(Theme.Px(1, r))
		line:Hide()
		r.strikes[id] = line
	end
	function r.tip(self)
		if self.data then Widgets.Tooltip.Show(self, HistoryView.Explain(self.data), "BOTTOM") end
	end
	r:HookScript("OnEnter", r.tip)
	r:HookScript("OnLeave", function() Widgets.Tooltip.Hide() end)
	r:HookScript("OnHide", function(self) if Widgets.Tooltip.Owner() == self then Widgets.Tooltip.Hide() end end)
end

-- What the cells cannot do alone; the row is a pooled one, so every part is set again.
local function updateRow(r, row)
	r.total:SetShown(row.summary == true)
	local voided = row.why ~= nil
	strike(r.strikes.when, r.cells.when, "LEFT", voided)
	strike(r.strikes.what, r.cells.what, "LEFT", voided)
	strike(r.strikes.pp, r.cells.pp, "RIGHT", voided)
	-- scrolled under the pointer: the tooltip follows the row's new event
	if Widgets.Tooltip.IsShown() and Widgets.Tooltip.Owner() == r then r.tip(r) end
end

local function columns()
	return {
		-- the longest text is "fino al 2026-11-30": 18 characters of Mono 13 (7.8 points each) and the cell's 8
		{ id = "when", title = L["UI_HIST_COL_WHEN"], width = 156, mono = true, token = token,
			value = function(row) return row.t end,
			text = function(row)
				if row.summary then return L["UI_HIST_UNTIL"]:format(ns.Compat.Time.Date(row.t)) end
				return ns.Compat.Time.DateTime(row.t)
			end },
		{ id = "cat", title = L["UI_HIST_COL_CATEGORY"], width = 76, value = function(row) return row.cat end,
			render = function(cell, row, r)
				cell:SetText("")
				r.emblem:ClearAllPoints()
				r.emblem:SetPoint("LEFT", cell, "LEFT", 0, 0)
				r.emblem:SetShown(row.cat ~= nil)
				if row.cat then
					local emblem = ns.Badges.Category(row.cat, { size = 16 })
					r.emblem:SetTexture(emblem.texture)
					local c = emblem.coords
					r.emblem:SetTexCoord(c[1], c[2], c[3], c[4])
				end
				r.category:SetText(row.cat or "")
				Theme.Text(r.category, row.why ~= nil and "text-3" or "text-2")
			end },
		{ id = "what", title = L["UI_HIST_COL_ACTIVITY"], flex = 1, token = token,
			-- sorted by the rule's name: a subject's name would ask the client for thousands of rows
			value = function(row) return ProfileView.RuleName(row.ruleId) end,
			text = function(row)
				-- in high contrast a voided event also says so in words, beside the strike (ui-style §8.1)
				if row.why ~= nil and Theme.HighContrast() then
					return L["UI_HIST_VOIDED"] .. " · " .. HistoryView.Activity(row)
				end
				return HistoryView.Activity(row)
			end },
		{ id = "pp", title = L["UI_HIST_COL_PP"], width = 64, align = "RIGHT", mono = true,
			token = function(row) return row.why ~= nil and "text-3" or "accent-text" end,
			value = function(row) return row.pp end, text = function(row) return number(row.pp) end },
		{ id = "status", title = L["UI_HIST_COL_STATUS"], width = 160,
			value = function(row) return (HistoryView.Status(row)) end,
			render = function(cell, row, r)
				cell:SetText("")
				local text, tone = HistoryView.Status(row)
				r.status:SetShown(text ~= nil)
				if not text then return end
				r.status:SetBadge(text, tone)
				r.status:ClearAllPoints()
				r.status:SetPoint("LEFT", cell, "LEFT", 0, 0)
			end },
	}
end

-- The summaries stay at the end whatever the order.
local function totalsLast(sorted)
	local events, totals = 0, {}
	for i = 1, #sorted do
		local row = sorted[i]
		if row.summary then
			totals[#totals + 1] = row
		else
			events = events + 1
			sorted[events] = row
		end
	end
	for i, row in ipairs(totals) do sorted[events + i] = row end
end

local function buildTable(holder)
	local opts = { pool = HistoryView.POOL, maxPool = HistoryView.MAX_POOL, memory = "history.table",
		rowSetup = setupRow, rowUpdate = updateRow, prepare = totalsLast }
	opts.sort = { id = "when", desc = true }   -- the first order: the newest first
	return Widgets.DataTable(holder, columns(), opts)
end

HistoryView.view = nil
local listening = false

function HistoryView.Refresh()
	local view = HistoryView.view
	if view and view.holder:IsVisible() then view:Read(true) end
end

local function listen()
	if listening then return end
	listening = true
	-- the import at the first start adds thousands of events in a row: one reading after the last
	local function later()
		if not MainFrame:IsShown() then return end
		if not ns.Scheduler.Debounce("ui.history", HistoryView.REFRESH_DELAY, HistoryView.Refresh) then
			HistoryView.Refresh()
		end
	end
	-- high contrast changes the emblems and labels the voided events (M3.7)
	ns.Bus:On("THEME_CHANGED", function()
		local view = HistoryView.view
		if view and view.holder:IsVisible() then view:Read(true) end
	end)
	ns.Bus:On("LEDGER_APPENDED", later)
	ns.Bus:On("LEDGER_RECOMPUTED", later)
	ns.Bus:On("LEDGER_COMPACTED", later)
end

function HistoryView.Build(holder)
	local view = { holder = holder, filter = HistoryView.Filter(), chips = {} }
	HistoryView.view, holder.history = view, view

	local function addChip(id, text)
		local chip = Widgets.Chip(holder, { text = text, onClick = function() view:SetCategory(id) end })
		chip.id = id
		view.chips[#view.chips + 1], view.chips[id] = chip, chip
	end
	addChip(HistoryView.ALL, L["UI_HIST_ALL"])
	for _, cat in ipairs(Ladder.CATEGORIES) do
		if ns.Features.On(ProfileView.TRACKERS[cat]) then addChip(cat, Ladder.CATEGORY_NAMES[cat]) end
	end
	view.toggle = Widgets.Switch(holder, { on = view.filter.voided, onChange = function(on) view:SetVoided(on) end })
	view.toggleLabel = Widgets.Text(holder, "Body", "text-2", "RIGHT")
	view.toggleLabel:SetText(L["UI_HIST_SHOW_VOIDED"])
	view.count = Widgets.Text(holder, "Small", "text-3", "RIGHT")
	view.table = buildTable(holder)

	-- The toolbar: the chips in as many lines as they need, the switch and the count after them when they fit.
	function view:Layout()
		local width, height = sizeOf(holder)
		for _, chip in ipairs(self.chips) do chip:SetSelected(chip.id == self.filter.category) end
		local used = 0
		for _, chip in ipairs(self.chips) do used = used + chip:GetWidth() + GAP end
		local tail = (self.toggleLabel:GetStringWidth() or 0) + 8 + 52 + 16 + COUNT_WIDTH
		local chipsHeight = Widgets.Flow(holder, self.chips, width, LINE, GAP, 0, 0)
		local y = (chipsHeight <= LINE and used + tail <= width) and 0 or chipsHeight + GAP
		self.count:ClearAllPoints()
		self.count:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -(y + 10))
		self.count:SetWidth(COUNT_WIDTH)
		self.toggle:ClearAllPoints()
		self.toggle:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -(COUNT_WIDTH + 16), -y)
		self.toggleLabel:ClearAllPoints()
		self.toggleLabel:SetPoint("RIGHT", self.toggle, "LEFT", -8, 0)
		local top = y + LINE + GAP
		self.top = top
		self.table:ClearAllPoints()
		self.table:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -top)
		self.table:SetSize(width, max(height - top, 64))
	end

	-- Reads the ledger again; keep = the table stays where it is scrolled to.
	function view:Read(keep)
		local rows, counts = HistoryView.Rows(self.filter)
		self.counts = counts
		local text = L["UI_HIST_COUNT"]:format(number(counts.events))
		if counts.compacted > 0 then
			text = L["UI_HIST_COUNT_TOTALS"]:format(number(counts.events), number(counts.compacted))
		end
		self.count:SetText(text)
		local filtered = self.filter.category ~= HistoryView.ALL or not self.filter.voided
		self.table:SetEmptyText(filtered and L["UI_HIST_EMPTY_FILTER"] or L["UI_HIST_EMPTY"])
		self.table:SetData(rows, keep)
	end

	function view:Apply()
		Widgets.Tooltip.Hide()
		saveFilter(self.filter)
		self:Layout()
		self:Read(false)
	end

	function view:SetCategory(id)
		self.filter.category = id
		self:Apply()
	end

	function view:SetVoided(on)
		self.filter.voided = on and true or false
		self.toggle:SetOn(self.filter.voided, true)
		self:Apply()
	end

	holder:SetScript("OnShow", function() view:Read(true) end)
	holder:SetScript("OnSizeChanged", function() view:Layout() end)
	listen()
	view:Layout()
	view:Read(false)
end

MainFrame.AddView("history", { label = L["UI_TAB_HISTORY"], icon = "history", order = 20, build = HistoryView.Build })
