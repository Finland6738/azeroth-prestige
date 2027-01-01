-- ProfileView: the Profile tab of the window (SPEC-08 §14.2, SPEC-11 Q3, ui-style §5.1-§5.4): the player's own
-- profile, and in its place that of the player whose page is open (M4.11, UI/OtherProfile.lua). Lua 5.1. New in Azeroth
-- Prestige.
--
-- * Three pages of the view "profile": Overview (the Global badge and the 8 categories), Titles (the roll of the apex
--   titles, empty until the switch "apex", M6) and Statistics (counters per rule, best weeks, distribution). A click
--   on a category opens its details in place of the Overview, with a button back: no third level of tabs.
-- * The first part is the model, pure reading of the Ledger and the Ladder; the second draws it. Badges, family
--   colours and pips come from Badges/Provider.lua, every colour from the theme.
-- * Frames are made the first time a page is shown and reused. A page refreshes when it is shown and, at most once
--   every REFRESH_DELAY seconds, while the points change. Nothing runs while the switch "ui" is off (MainFrame builds
--   no page then).
local _, ns = ...

local ProfileView = {}
ns.ProfileView, ns.modules = ProfileView, ns.modules or {}
ns.modules.ProfileView = ProfileView

local L, Theme, Widgets, Assets = ns.L, ns.Theme, ns.Widgets, ns.Assets
local Ladder, MainFrame = ns.Ladder, ns.MainFrame
local Client = LibStub("AzerothLib-Client-1.0")
local ipairs, pairs, type = ipairs, pairs, type
local floor, min, max = math.floor, math.min, math.max
local tsort, concat = table.sort, table.concat

local DAY = 86400
ProfileView.REFRESH_DELAY = 0.2
ProfileView.WEEKS = 5          -- the best weeks shown
ProfileView.NEXT_STEPS = 2     -- the steps still to reach shown by the timeline

-- The switch of each category's tracker: a category whose tracker is off is dimmed and does not open (ui-style §5.1).
ProfileView.TRACKERS = {
	VAN = "vanguard", DEL = "delver", PAT = "pathfinder", ADV = "adventurer",
	DIP = "diplomat", ART = "artisan", MER = "merchant", STE = "steward",
}

local function number(n) return MainFrame.Number(n) end

---------------------------------------------------------------------------------------------------------------------
-- Model
---------------------------------------------------------------------------------------------------------------------
-- The local character as the Overview shows it; a field the client does not give is nil.
function ProfileView.Character()
	local Player = ns.Compat.Player
	local className, classFile = Player.Class()
	return { name = Player.ShownName(), level = Player.Level(), race = Player.Race(), className = className,
		classFile = classFile, guild = (Client.Guild()) }
end

local function stepLabel(step)
	local _, divisionIndex, id = Ladder.StepInfo(step)
	return L["RANK_" .. id] .. " " .. Ladder.DIVISIONS[divisionIndex]
end
ProfileView.StepLabel = stepLabel

-- The rank of a total: { pp, step, label, toNext, nextLabel, fraction }. At the last step there is no next one and
-- the bar is full.
function ProfileView.Standing(pp, global)
	pp = pp or 0
	local rank = ns.Scoring.Rank(pp, global) or ns.Scoring.Rank(0, global)
	local out = { pp = pp, step = rank.step, label = stepLabel(rank.step), fraction = 1 }
	if rank.nextThreshold then
		out.toNext = rank.toNext
		out.nextLabel = stepLabel(rank.step + 1)
		out.fraction = (pp - rank.threshold) / (rank.nextThreshold - rank.threshold)
	end
	return out
end

-- The standing of a rank known by its step, for another player: the peak of their beacon and, once their head arrived,
-- their points. Without points there is no next step and no bar.
function ProfileView.StandingAt(step, pp, global)
	local out = { pp = pp, step = step, label = stepLabel(step), fraction = 0 }
	if not pp then return out end
	if step >= Ladder.STEPS then
		out.fraction = 1
		return out
	end
	local low, high = Ladder.Threshold(step, global), Ladder.Threshold(step + 1, global)
	out.toNext, out.nextLabel = max(high - pp, 0), stepLabel(step + 1)
	out.fraction = max(0, min(1, (pp - low) / (high - low)))
	return out
end

-- The 8 categories in the order of the ladder: ProfileView.Standing plus id, name and on (its tracker is switched on).
function ProfileView.Categories()
	local points, out = ns.Ledger:Points(), {}
	for i, id in ipairs(Ladder.CATEGORIES) do
		local entry = ProfileView.Standing(points[id])
		entry.id, entry.name = id, Ladder.CATEGORY_NAMES[id]
		entry.on = ns.Features.On(ProfileView.TRACKERS[id])
		out[i] = entry
	end
	return out
end

-- Adds to a standing with points the next material rank (the division IV of the following one: nextRank = { name,
-- toNext }) and the next apex threshold above the total (apex = { id, name, toNext }); nil past the last.
function ProfileView.DetailsOf(entry)
	local per = #Ladder.DIVISIONS
	local first = (floor((entry.step - 1) / per) + 1) * per + 1
	if first <= Ladder.STEPS then
		local _, _, id = Ladder.StepInfo(first)
		entry.nextRank = { name = L["RANK_" .. id], toNext = Ladder.Threshold(first) - entry.pp }
	end
	for _, apex in ipairs(Ladder.APEX) do
		if entry.pp < apex.threshold then
			entry.apex = { id = apex.id, name = L["RANK_" .. apex.id], toNext = apex.threshold - entry.pp }
			break
		end
	end
	return entry
end

-- The details of one of our categories.
function ProfileView.Details(cat)
	local entry = ProfileView.Standing(ns.Ledger:Points()[cat])
	entry.id, entry.name = cat, Ladder.CATEGORY_NAMES[cat]
	return ProfileView.DetailsOf(entry)
end

-- When the points of a category first passed the threshold of each step: { [step] = { t, by } }, from the saved
-- events in time order. The summaries of old events count at their newest time, so a step they reach was passed "by"
-- that date, not on it (by = true). A step the events do not explain, and step 1, have no entry.
function ProfileView.ReachDates(cat)
	local items = {}
	for _, agg in ipairs(ns.Ledger:Aggregates()) do
		if agg.cat == cat and agg.pp > 0 then items[#items + 1] = { t = agg.t2, pp = agg.pp, by = true } end
	end
	for ev in ns.Ledger:Iterate({ cat = cat }) do
		if (ev.pp or 0) > 0 then items[#items + 1] = { t = ev.t, pp = ev.pp } end
	end
	-- at the same second the summaries come first
	tsort(items, function(a, b)
		if a.t ~= b.t then return a.t < b.t end
		return a.by == true and not b.by
	end)
	local out, total, step = {}, 0, 2
	for _, item in ipairs(items) do
		total = total + item.pp
		while step <= Ladder.STEPS and total >= Ladder.Threshold(step) do
			out[step] = { t = item.t, by = item.by == true }
			step = step + 1
		end
	end
	return out
end

-- The timeline of a ladder from the top: the next NEXT_STEPS steps (state "next", with their threshold), the
-- current one ("current") and every step below it ("past"), each reached one with its date when `dates` has it.
function ProfileView.TimelineAt(current, dates)
	local out = {}
	for step = min(Ladder.STEPS, current + ProfileView.NEXT_STEPS), 1, -1 do
		local row = { step = step, label = stepLabel(step), threshold = Ladder.Threshold(step),
			state = step > current and "next" or step == current and "current" or "past" }
		if step <= current and dates[step] then row.t, row.by = dates[step].t, dates[step].by end
		out[#out + 1] = row
	end
	return out
end

-- The timeline of one of our categories.
function ProfileView.Timeline(cat)
	local current = ns.Scoring.Rank(ns.Ledger:Points()[cat] or 0).step
	return ProfileView.TimelineAt(current, ProfileView.ReachDates(cat))
end

-- The name of a rule (RULE_<ID>); a rule this version does not know is never shown by its id.
function ProfileView.RuleName(ruleId)
	if ns.Ruleset.Rule(ns.Ruleset.Current(), ruleId) then return L["RULE_" .. ruleId] end
	return L["UI_STATS_OTHER_RULE"]
end

-- The statistics: { rules = { { id, name, cat, count, pp, last } }, weeks = the best WEEKS ones { week, monday (the
-- epoch of its Monday at noon UTC), pp, cat (the category with most points) }, shares = { { cat, pp, percent } } in
-- the order of the ladder, total }.
-- A rule counts the events that gave points or could have (why == nil); a summary of old events counts all of its
-- events when it holds points. The weeks use the recent events only, without the imported ones.
function ProfileView.Statistics()
	local byRule, rules = {}, {}
	local function add(ruleId, cat, count, pp, t)
		local r = byRule[ruleId]
		if not r then
			r = { id = ruleId, name = ProfileView.RuleName(ruleId), cat = cat, count = 0, pp = 0, last = 0 }
			byRule[ruleId] = r
			rules[#rules + 1] = r
		end
		r.count, r.pp, r.last = r.count + count, r.pp + pp, max(r.last, t)
	end
	for _, agg in ipairs(ns.Ledger:Aggregates()) do
		if agg.pp > 0 then add(agg.ruleId, agg.cat, agg.n, agg.pp, agg.t2) end
	end
	local byWeek, weeks = {}, {}
	for ev in ns.Ledger:Iterate({ why = false }) do
		local cat = ns.Ledger.CategoryOf(ev.r)
		if cat then
			local pp = ev.pp or 0
			add(ev.r, cat, 1, pp, ev.t)
			if pp > 0 and ev.src ~= "BF" then
				local day = type(ev.c) == "table" and ev.c.dy or floor(ev.t / DAY)
				local index = ns.Ledger.WeekIndex(day)
				local w = byWeek[index]
				if not w then
					-- day 4 (1970-01-05) is the Monday of week 1
					w = { week = index, monday = (index * 7 - 3) * DAY + DAY / 2, pp = 0, cats = {} }
					byWeek[index] = w
					weeks[#weeks + 1] = w
				end
				w.pp = w.pp + pp
				w.cats[cat] = (w.cats[cat] or 0) + pp
			end
		end
	end
	tsort(rules, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.id < b.id
	end)
	tsort(weeks, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.week > b.week
	end)
	for i = #weeks, ProfileView.WEEKS + 1, -1 do weeks[i] = nil end
	for _, w in ipairs(weeks) do
		for _, cat in ipairs(Ladder.CATEGORIES) do
			if w.cats[cat] and (not w.cat or w.cats[cat] > w.cats[w.cat]) then w.cat = cat end
		end
	end
	local points, shares, total = ns.Ledger:Points(), {}, 0
	for _, cat in ipairs(Ladder.CATEGORIES) do total = total + (points[cat] or 0) end
	for i, cat in ipairs(Ladder.CATEGORIES) do
		local pp = points[cat] or 0
		shares[i] = { cat = cat, pp = pp, percent = total > 0 and floor(pp * 100 / total + 0.5) or 0 }
	end
	return { rules = rules, weeks = weeks, shares = shares, total = total }
end

---------------------------------------------------------------------------------------------------------------------
-- Drawing helpers
---------------------------------------------------------------------------------------------------------------------
local WIDTH, HEIGHT = 788, 392          -- the holder of a page at the default size (ui-style §4)
local GAP, LEFT = 12, 260

local function sizeOf(holder)
	local w, h = holder:GetWidth(), holder:GetHeight()
	if not w or w <= 1 then w = WIDTH end
	if not h or h <= 1 then h = HEIGHT end
	return w, h
end

-- A line of text cut with dots rather than wrapped.
local function line(parent, font, token, justify)
	local fs = Widgets.Text(parent, font, token, justify or "LEFT")
	if fs.SetWordWrap then fs:SetWordWrap(false) end
	if fs.SetMaxLines then fs:SetMaxLines(1) end
	return fs
end

local function paragraph(parent, font, token, justify)
	local fs = Widgets.Text(parent, font, token, justify or "LEFT")
	fs:SetWordWrap(true)
	return fs
end

local function put(region, parent, x, y, width)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
	if width then region:SetWidth(width) end
end

-- The dot of a family: its colour on the dark outline (the token comes from the badge, ui-style §3.3).
local function newDot(parent, size)
	local d = CreateFrame("Frame", nil, parent)
	d:SetSize(size, size)
	local function circle(layer, inset)
		local t = d:CreateTexture(nil, layer)
		t:SetTexture(Assets.textures.circle.path)
		t:SetPoint("TOPLEFT", d, "TOPLEFT", inset, -inset)
		t:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -inset, inset)
		return t
	end
	d.outline = circle("ARTWORK", 0)
	Theme.Tint(d.outline, "family-outline")
	d.fill = circle("OVERLAY", 1)
	function d:SetToken(token)
		self.token = token
		Theme.Tint(self.fill, token)
	end
	return d
end

local function show(texture, badge)
	texture:SetTexture(badge.texture)
	local c = badge.coords
	texture:SetTexCoord(c[1], c[2], c[3], c[4])
end

-- The composed badge of the large places: the rank at `size` with the category emblem at half of it over its bottom
-- left corner (ui-style §6).
local function newLargeBadge(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.rank = f:CreateTexture(nil, "ARTWORK")
	f.rank:SetAllPoints(f)
	f.emblem = f:CreateTexture(nil, "OVERLAY")
	function f:Set(category, step, size)
		self:SetSize(size, size)
		self.badge = ns.Badges.Rank(step, { size = size })
		show(self.rank, self.badge)
		show(self.emblem, ns.Badges.Category(category, { size = size / 2 }))
		self.emblem:SetSize(size / 2, size / 2)
		self.emblem:ClearAllPoints()
		self.emblem:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", -size / 8, -size / 16)
	end
	return f
end

local function newPanel(parent, kind)
	local f = CreateFrame(kind or "Frame", nil, parent)
	f.parts = Theme.Panel(f, { radius = "medium", fill = "surface-1", border = false, highlight = true })
	return f
end

-- "+40 PP to Wood III"; the Global counts GP.
local function nextText(entry, global)
	if not entry.toNext then return L["UI_PROFILE_TOP"] end
	local text = global and L["UI_PROFILE_TO_NEXT_GP"] or L["UI_PROFILE_TO_NEXT"]
	return text:format(number(entry.toNext), entry.nextLabel)
end

-- The line above the profile of another player: the way back to our own, their name and where their data stands. A
-- profile that fails a check (SPEC-05 §11.5) is said with a neutral sentence, never as an accusation.
local function newHeader(holder)
	local f = CreateFrame("Frame", nil, holder)
	f.back = Widgets.Button(f, { style = "tonal", text = L["UI_OTHER_MINE"], icon = "arrow_left", height = 32,
		onClick = function() ns.OtherProfile.Close() end })
	f.back:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	f.text = paragraph(f, "Small", "text-2")
	return f
end

local function headerText(other)
	local text = L["UI_OTHER_HEADER"]:format(other.name, L["UI_OTHER_STATE_" .. other.state:upper()])
	if other.flagged then text = text .. " " .. L["UI_OTHER_FLAGGED"] end
	return text
end

-- Puts the header of `other` over `body` (nothing for our own) and returns the height it takes.
local function headerOf(view, holder, body, other, width)
	local top = 0
	if other then
		if not view.header then view.header = newHeader(holder) end
		local f = view.header
		f:Show()
		put(f, holder, 0, 0, width)
		local x = (f.back:GetWidth() or 120) + 12
		f.text:SetText(headerText(other))
		put(f.text, f, x, 4, width - x)
		top = max(32, (f.text:GetStringHeight() or 0) + 8)
		f:SetHeight(top)
		top = top + 8
	elseif view.header then
		view.header:Hide()
	end
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -top)
	body:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
	return top
end

local function otherProfile()
	return ns.OtherProfile and ns.OtherProfile.Read() or nil
end

-- Registers a page: it draws now, again when it is shown or resized, and when the points change while it is visible.
ProfileView.pages = {}
local listening = false

function ProfileView.Refresh()
	for _, holder in pairs(ProfileView.pages) do
		if holder:IsVisible() then holder.refresh() end
	end
end

local function listen()
	if listening then return end
	listening = true
	-- the import at the first start changes the points thousands of times in a row: one drawing after the last
	local function later()
		if not MainFrame:IsShown() then return end
		if not ns.Timers:After(ProfileView.REFRESH_DELAY, ProfileView.Refresh, "ui.profile") then
			ProfileView.Refresh()
		end
	end
	-- the badges change their file in high contrast (M3.7): drawn again after a change of the look
	ns.Bus:On("THEME_CHANGED", ProfileView.Refresh)
	ns.Bus:On("POINTS_CHANGED", later)
	ns.Bus:On("LEDGER_RECOMPUTED", later)
	ns.Bus:On("LEDGER_COMPACTED", later)
	if ns.Features.On("network") then ns.Bus:On("LEDGER_WITNESSED", later) end
end

local function page(id, holder, refresh)
	holder.refresh = refresh
	ProfileView.pages[id] = holder
	holder:SetScript("OnShow", function() holder.refresh() end)
	holder:SetScript("OnSizeChanged", function() holder.refresh() end)
	listen()
	refresh()
end

---------------------------------------------------------------------------------------------------------------------
-- Overview
---------------------------------------------------------------------------------------------------------------------
local function buildMe(parent)
	local c = newPanel(parent)
	c.badge = newLargeBadge(c)
	c.name = line(c, "H1", "text-1", "CENTER")
	c.identity = line(c, "Body", "text-2", "CENTER")
	c.guild = line(c, "Small", "text-3", "CENTER")
	c.eyebrow = line(c, "Eyebrow", "accent-text", "CENTER")
	c.dot = newDot(c, 10)
	c.rank = line(c, "H1", "text-1", "CENTER")
	c.gp = line(c, "Mono", "accent-text", "CENTER")
	c.bar = Widgets.ThinBar(c, { width = LEFT - 32 })
	c.next = line(c, "Small", "text-3", "CENTER")
	c.vr = line(c, "Small", "text-3", "CENTER")
	c.apex = line(c, "Small", "text-3", "CENTER")
	return c
end

local function fillMe(c, height, other)
	local who = other or ProfileView.Character()
	local me = other and other.global or ProfileView.Standing(ns.Ledger:GP(), true)
	local size = height >= 360 and 96 or 64
	c.badge:Set(ns.Badges.GLOBAL, me.step, size)
	c.badge:ClearAllPoints()
	c.badge:SetPoint("TOP", c, "TOP", 0, -12)
	local y = 12 + size + 8
	local function row(region, h, gap)
		y = y + (gap or 0)
		put(region, c, 12, y, LEFT - 24)
		y = y + h
	end
	local name = who.name or L["UI_PROFILE_UNKNOWN"]
	c.bar:SetShown(me.pp ~= nil)
	c.name:SetText(who.level and (name .. " · " .. who.level) or name)
	row(c.name, 18)
	local identity = who.race or ""
	if who.className then identity = identity == "" and who.className or (identity .. " " .. who.className) end
	c.identity:SetText(identity)
	Widgets.PaintName(c.identity, who.classFile)
	row(c.identity, 15)
	c.guild:SetText(who.guild and ("<" .. who.guild .. ">") or "")
	row(c.guild, 15)
	c.eyebrow:SetText(ns.Badges.Category(ns.Badges.GLOBAL).label:upper())
	row(c.eyebrow, 14, 6)
	c.rank:SetText(me.label)
	row(c.rank, 18)
	c.dot:SetToken(c.badge.badge.dot)
	c.dot:ClearAllPoints()
	c.dot:SetPoint("RIGHT", c.rank, "CENTER", -((c.rank:GetStringWidth() or 0) / 2 + 6), 0)
	c.gp:SetText(me.pp and L["UI_PROFILE_GP"]:format(number(me.pp)) or "")
	row(c.gp, 16)
	put(c.bar, c, 16, y + 4)
	c.bar:SetFraction(me.fraction)
	y = y + 12
	c.next:SetText(me.pp and nextText(me, true) or "")
	row(c.next, 15)
	c.vr:SetText(L["UI_PROFILE_VR"])
	if other then
		c.vr:SetText(L["UI_PROFILE_VERIFIED"]:format(other.vr .. "%"))
	elseif ns.Features.On("network") then
		local function show(ratio) c.vr:SetText(L["UI_PROFILE_VERIFIED"]:format(ratio and ratio.total .. "%" or "—")) end
		show(ns.Attestation:Ratio(show))   -- the last one known, until the ledger is read again
	end
	row(c.vr, 15, 4)
	local said = other and other.witnesses
	c.apex:SetText(said and L["UI_OTHER_WITNESSES"]:format(said.yes, said.asked)
		or not other and L["UI_PROFILE_APEX_SEALS"] or "")
	row(c.apex, 15)
end

local function newCategoryCard(parent, onOpen)
	local c = newPanel(parent, "Button")
	c.over = Widgets.TrackState(c, Widgets.StateLayer(c, "text-1", { shape = "medium" }))
	-- a dimmed card is disabled and still says what its category measures
	if c.SetMotionScriptsWhileDisabled then c:SetMotionScriptsWhileDisabled(true) end
	c.content = CreateFrame("Frame", nil, c)
	c.content:SetAllPoints(c)
	local body = c.content
	c.emblem = body:CreateTexture(nil, "ARTWORK")
	c.badge = body:CreateTexture(nil, "ARTWORK")
	c.name = line(body, "H2", "text-1")
	c.dot = newDot(body, 8)
	c.rank = line(body, "Body", "text-2")
	c.pp = line(body, "Mono", "accent-text")
	c.bar = Widgets.ThinBar(body, { width = 100 })
	c.next = line(c, "Small", "text-3")   -- stays readable on a dimmed card
	c:SetScript("OnClick", function(self)
		if self.data and self.data.on and self.data.pp then onOpen(self.data.id) end
	end)
	Widgets.Tooltip.Attach(c, function(self)
		local d = self.data
		if not d then return nil end
		return { d.name, L["CAT_" .. d.id .. "_DESC"] }
	end, "TOP")
	return c
end

local function fillCard(c, data, width, height)
	c.data = data
	c:SetSize(width, height)
	local icon = (width >= 240 and height >= 86) and 48 or 32
	local opts = { size = icon }
	local badge = ns.Badges.Rank(data.step, opts)
	show(c.emblem, ns.Badges.Category(data.id, opts))
	show(c.badge, badge)
	c.emblem:SetSize(icon, icon)
	c.badge:SetSize(icon, icon)
	put(c.emblem, c, 8, 6)
	put(c.badge, c, 8 + icon, 6)
	local x = 8 + icon * 2 + 8
	local room = width - x - 8
	c.name:SetText(data.name)
	put(c.name, c, x, 4, room)
	c.dot:SetToken(badge.dot)
	put(c.dot, c, x, 21)
	c.rank:SetText(data.label)
	put(c.rank, c, x + 12, 18, room - 12)
	-- another player's card without their head has the rank alone: nothing to open yet
	c.pp:SetText(data.pp and L["UI_PROFILE_PP"]:format(number(data.pp)) or "")
	put(c.pp, c, x, 32, room)
	c.bar:ClearAllPoints()
	c.bar:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 8, 19)
	c.bar:SetWidth(width - 16)
	c.bar:SetFraction(data.fraction)
	c.bar:SetShown(data.on and data.pp ~= nil and height >= 70)
	c.next:ClearAllPoints()
	c.next:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 8, 4)
	c.next:SetWidth(width - 16)
	c.next:SetText(not data.on and L["UI_PROFILE_LATER"] or data.pp and nextText(data) or "")
	c.content:SetAlpha(data.on and 1 or Theme.STATE.disabledContent)
	c:SetEnabled(data.on and data.pp ~= nil)
	Widgets.SetState(c.over, Widgets.StateOf(c))
end

---------------------------------------------------------------------------------------------------------------------
-- Category details
---------------------------------------------------------------------------------------------------------------------
local TIMELINE_WIDTH = 360

local function dateOf(row)
	if row.state == "next" then return L["UI_PROFILE_PP"]:format(number(row.threshold)) end
	if not row.t then return "—" end
	local day = ns.Compat.Time.Date(row.t)
	if row.by then return L["UI_PROFILE_BY"]:format(day) end
	return day
end

local function timelineTable(parent)
	local function token(row) return row.state == "next" and "text-3" or "text-1" end
	return Widgets.DataTable(parent, {
		{ id = "icon", title = "", width = 52, sortable = false, render = function(cell, data, row)
			local badge = ns.Badges.Rank(data.step, { size = 24 })
			cell:SetText("")
			show(row.icon, badge)
			row.dot:SetToken(badge.dot)
		end },
		{ id = "rank", title = L["UI_PROFILE_COL_RANK"], flex = 1, sortable = false, token = token,
			text = function(row) return row.label end },
		-- the longest text is "entro il 2026-10-30": 19 characters of Mono 13 (7.8 points each) and the cell's 8
		{ id = "when", title = L["UI_PROFILE_COL_REACHED"], width = 168, align = "RIGHT", sortable = false, mono = true,
			token = token, text = dateOf },
	}, {
		pool = 12,
		isSelected = function(row) return row.state == "current" end,
		rowSetup = function(r)
			r.icon = r:CreateTexture(nil, "ARTWORK")
			r.icon:SetSize(24, 24)
			r.icon:SetPoint("LEFT", r, "LEFT", 8, 0)
			r.dot = newDot(r, 8)
			r.dot:SetPoint("LEFT", r, "LEFT", 40, 0)
		end,
	})
end

local function buildDetails(parent, onBack)
	local d = CreateFrame("Frame", nil, parent)
	d:SetAllPoints(parent)
	d.back = Widgets.Button(d, { style = "text", text = L["UI_PAGE_OVERVIEW"], icon = "arrow_left", height = 32,
		onClick = onBack })
	d.back:SetPoint("TOPLEFT", d, "TOPLEFT", 0, 0)
	d.title = line(d, "TitleLarge", "text-1")
	d.title:SetPoint("LEFT", d.back, "RIGHT", 12, 0)
	d.note = line(d, "Small", "text-3", "RIGHT")   -- another player: their dates never travel
	d.note:SetPoint("TOPRIGHT", d, "TOPRIGHT", 0, -8)
	local h = newPanel(d)
	d.header = h
	h.badge = newLargeBadge(h)
	h.rank = line(h, "TitleLarge", "text-1")
	h.dot = newDot(h, 10)
	h.family = line(h, "Body", "text-2")
	h.total = line(h, "Mono", "accent-text")
	h.nextDivision = line(h, "Body", "text-2")
	h.nextRank = line(h, "Body", "text-2")
	h.bar = Widgets.ThinBar(h, { width = 200 })
	d.timeline = timelineTable(d)
	local a = newPanel(d)
	d.apex = a
	a.title = line(a, "H2", "text-1")
	a.title:SetText(L["UI_PROFILE_RANKING_TITLE"])
	a.position = paragraph(a, "Body", "text-3")
	a.position:SetText(L["UI_PROFILE_POSITION"])
	a.threshold = paragraph(a, "Body", "text-1")
	a.band = paragraph(a, "Body", "text-3")
	a.band:SetText(L["UI_PROFILE_BAND"])
	a.rollTitle = line(a, "H2", "text-1")
	a.rollTitle:SetText(L["UI_PROFILE_ROLL"])
	a.roll = paragraph(a, "Small", "text-3")
	a.roll:SetText(L["UI_PROFILE_ROLL_EMPTY"])
	return d
end

local function fillDetails(d, cat, data, width, height, other)
	d.title:SetText(data.name)
	d.note:SetText(other and L["UI_OTHER_NO_DATES"] or "")
	d.note:SetWidth(width - 260)
	local h = d.header
	local tall = height >= 360
	local hh = tall and 128 or 104
	put(h, d, 0, 40, width)
	h:SetHeight(hh)
	local size = hh - 32
	h.badge:Set(cat, data.step, size)
	put(h.badge, h, 24, 16)
	local x = size + 48
	local half = floor((width - x - 16) / 2)
	h.rank:SetText(data.label)
	put(h.rank, h, x, 12, half)
	local badge = h.badge.badge
	h.dot:SetToken(badge.dot)
	put(h.dot, h, x, 38)
	h.family:SetText(badge.familyName)
	put(h.family, h, x + 16, 36, half - 16)
	h.total:SetText(L["UI_PROFILE_TOTAL"]:format(number(data.pp)))
	put(h.total, h, x, 58, half)
	h.nextDivision:SetText(data.toNext and L["UI_PROFILE_NEXT_DIVISION"]:format(number(data.toNext), data.nextLabel)
		or L["UI_PROFILE_NO_NEXT_DIVISION"])
	put(h.nextDivision, h, x + half, 36, half)
	h.nextRank:SetText(data.nextRank
		and L["UI_PROFILE_NEXT_RANK"]:format(number(data.nextRank.toNext), data.nextRank.name)
		or L["UI_PROFILE_NO_NEXT_RANK"])
	put(h.nextRank, h, x + half, 58, half)
	put(h.bar, h, x, hh - 18, width - x - 24)
	h.bar:SetFraction(data.fraction)

	local top = 40 + hh + 8
	local rows = height - top
	put(d.timeline, d, 0, top)
	d.timeline:SetSize(TIMELINE_WIDTH, rows)
	local list
	if other then list = ns.OtherProfile.Timeline(cat) else list = ProfileView.Timeline(cat) end
	local shown = (other and other.key or "") .. cat
	d.timeline:SetData(list, d.category == shown)
	d.category = shown

	local a = d.apex
	local aw = width - TIMELINE_WIDTH - GAP
	put(a, d, TIMELINE_WIDTH + GAP, top, aw)
	a:SetHeight(rows)
	a.threshold:SetText(data.apex
		and L["UI_PROFILE_APEX_NEXT"]:format(number(data.apex.toNext), data.apex.name)
		or L["UI_PROFILE_APEX_ALL"])
	a.roll:SetText(other and L["UI_OTHER_ROLL_EMPTY"] or L["UI_PROFILE_ROLL_EMPTY"])
	local y = 10
	for _, part in ipairs({ { a.title, 22 }, { a.threshold, 20 }, { a.position, 20 }, { a.band, 24 }, { a.rollTitle, 20 },
		{ a.roll, 28 } }) do
		put(part[1], a, 16, y, aw - 32)
		y = y + part[2]
	end
end

-- The Overview page: the grid, or the details of the category chosen in its place.
function ProfileView.BuildOverview(holder)
	local view = {}
	holder.profile = view
	view.body = CreateFrame("Frame", nil, holder)
	view.body:SetAllPoints(holder)
	view.grid = CreateFrame("Frame", nil, view.body)
	view.grid:SetAllPoints(view.body)
	view.me = buildMe(view.grid)
	view.cards = {}
	for i, id in ipairs(Ladder.CATEGORIES) do
		local card = newCategoryCard(view.grid, function(cat) view:Open(cat) end)
		view.cards[i], view.cards[id] = card, card
	end

	local function refresh()
		local width, height = sizeOf(holder)
		local other = otherProfile()
		height = height - headerOf(view, holder, view.body, other, width)
		-- nothing is kept about them any more: the header alone says so
		if other and other.state == "gone" then view.category = nil end
		local data
		if view.category then
			if other then data = ns.OtherProfile.Details(view.category) else data = ProfileView.Details(view.category) end
			if not data then view.category = nil end
		end
		if data then
			view.grid:Hide()
			view.details:Show()
			fillDetails(view.details, view.category, data, width, height, other)
			return
		end
		if view.details then view.details:Hide() end
		if other and other.state == "gone" then return view.grid:Hide() end
		view.grid:Show()
		put(view.me, view.grid, 0, 0, LEFT)
		view.me:SetHeight(height)
		fillMe(view.me, height, other)
		-- 2 columns of 4: the cards share the height that is there (96 points at most, ui-style §5.1)
		local gap = 8
		local cw = floor((width - LEFT - 2 * GAP) / 2)
		-- (lower under the header of another player's page, where a small card has no bar)
		local ch = max(other and 60 or 72, min(96, floor((height - 3 * gap) / 4)))
		for i, data in ipairs(other and other.categories or ProfileView.Categories()) do
			local card = view.cards[i]
			put(card, view.grid, LEFT + GAP + ((i - 1) % 2) * (cw + GAP), floor((i - 1) / 2) * (ch + gap))
			fillCard(card, data, cw, ch)
		end
	end

	-- The details of a category in place of the grid; false for a category that does not open.
	function view:Open(cat)
		if ns.OtherProfile.key then
			if not ns.OtherProfile.Details(cat) then return false end
		elseif not (ProfileView.TRACKERS[cat] and ns.Features.On(ProfileView.TRACKERS[cat])) then
			return false
		end
		if not self.details then self.details = buildDetails(self.body, function() view:Back() end) end
		Widgets.Tooltip.Hide()
		self.category = cat
		refresh()
		return true
	end

	function view:Back()
		self.category = nil
		refresh()
	end

	page("overview", holder, refresh)
end

---------------------------------------------------------------------------------------------------------------------
-- Titles (the roll of the apex titles)
---------------------------------------------------------------------------------------------------------------------
function ProfileView.BuildTitles(holder)
	holder.icon = Widgets.Icon(holder, "medal", 48, "text-3")
	holder.icon:SetPoint("CENTER", holder, "CENTER", 0, 32)
	holder.empty = paragraph(holder, "BodyLarge", "text-3", "CENTER")
	holder.empty:SetWidth(480)
	holder.empty:SetPoint("TOP", holder.icon, "BOTTOM", 0, -16)
	-- empty until the apex ranks exist (switch "apex", M6)
	local function refresh()
		holder.empty:SetText(ns.OtherProfile.key and L["UI_OTHER_ROLL_EMPTY"] or L["UI_PROFILE_ROLL_EMPTY"])
	end
	page("titles", holder, refresh)
end

---------------------------------------------------------------------------------------------------------------------
-- Statistics
---------------------------------------------------------------------------------------------------------------------
local WEEKS_WIDTH, SHARES_HEIGHT = 240, 76
local SWITCH_HEIGHT = 40       -- the choice between the activities and the confirmations of another player

local function rulesTable(parent)
	local opts = { pool = 12, memory = "profile.stats", emptyText = L["UI_STATS_EMPTY"] }
	opts.sort = { id = "pp", desc = true }   -- the first order: the most points first
	return Widgets.DataTable(parent, {
		{ id = "rule", title = L["UI_STATS_COL_RULE"], flex = 1, text = function(r) return r.name end },
		{ id = "cat", title = L["UI_STATS_COL_CATEGORY"], width = 90,
			text = function(r) return Ladder.CATEGORY_NAMES[r.cat] or "—" end },
		{ id = "count", title = L["UI_STATS_COL_COUNT"], width = 64, align = "RIGHT", mono = true,
			text = function(r) return number(r.count) end, value = function(r) return r.count end },
		{ id = "pp", title = L["UI_STATS_COL_PP"], width = 80, align = "RIGHT", mono = true,
			token = function() return "accent-text" end,
			text = function(r) return number(r.pp) end, value = function(r) return r.pp end },
		{ id = "last", title = L["UI_STATS_COL_LAST"], width = 96, align = "RIGHT", mono = true,
			text = function(r) return r.last and ns.Compat.Time.Date(r.last) or "—" end,
			value = function(r) return r.last or 0 end },
	}, opts)
end

-- The confirmed events another player tells about (Q39): the boss, when, and who of the group confirmed it.
local function confirmedTable(parent)
	return Widgets.DataTable(parent, {
		{ id = "boss", title = L["UI_OTHER_COL_BOSS"], flex = 1, text = function(r) return r.boss end },
		{ id = "t", title = L["UI_OTHER_COL_WHEN"], width = 140, align = "RIGHT", mono = true,
			text = function(r) return ns.Compat.Time.DateTime(r.t) end, value = function(r) return r.t end },
		{ id = "who", title = L["UI_OTHER_COL_WHO"], width = 140, text = function(r) return r.who end },
		{ id = "yes", title = L["UI_OTHER_COL_CHECKED"], width = 72, align = "RIGHT",
			text = function(r) return r.yes and L["UI_OTHER_YES"] or "—" end,
			value = function(r) return r.yes and 1 or 0 end },
	}, { pool = 12, emptyText = L["UI_OTHER_NO_CONFIRMED"] })
end

function ProfileView.BuildStatistics(parent)
	local view = { segments = {}, legend = {}, weeks = {}, list = "rules" }
	parent.stats = view
	local holder = CreateFrame("Frame", nil, parent)   -- under the header of another player, when there is one
	holder:SetAllPoints(parent)
	view.body = holder
	view.title = line(holder, "H2", "text-1")
	view.alts = line(holder, "Small", "text-3", "RIGHT")
	view.bar = CreateFrame("Frame", nil, holder)
	view.bar:SetHeight(10)
	view.track = view.bar:CreateTexture(nil, "BACKGROUND")
	Theme.Fill(view.track, "surface-3")
	view.track:SetAllPoints(view.bar)
	for i = 1, #Ladder.CATEGORIES do
		local token = Theme.SERIES[i]
		local segment = view.bar:CreateTexture(nil, "ARTWORK")
		Theme.Fill(segment, token)
		view.segments[i] = segment
		local key = { swatch = holder:CreateTexture(nil, "ARTWORK"), text = line(holder, "Small", "text-2") }
		Theme.Fill(key.swatch, token)
		key.swatch:SetSize(8, 8)
		view.legend[i] = key
	end
	view.table = rulesTable(holder)
	local card = newPanel(holder)
	view.card = card
	card.title = line(card, "H2", "text-1")
	card.title:SetText(L["UI_STATS_WEEKS"])
	card.none = paragraph(card, "Small", "text-3")
	card.none:SetText(L["UI_STATS_NO_WEEKS"])
	card.note = paragraph(card, "Small", "text-3")
	card.note:SetText(L["UI_STATS_WEEKS_NOTE"])
	for i = 1, ProfileView.WEEKS do
		view.weeks[i] = { date = line(card, "Body", "text-1"), detail = line(card, "Small", "text-3") }
	end

	-- The activities, or the confirmed events of another player.
	local function tables(other, stats, width, rows)
		local y = SHARES_HEIGHT
		local choose = other ~= nil and stats.detail
		if choose then
			if not view.choice then
				view.choice = Widgets.Segmented(holder, { { id = "rules", text = L["UI_OTHER_ACTIVITIES"] },
					{ id = "confirmed", text = L["UI_OTHER_CONFIRMED"] } }, function(id)
						if view.list == id then return end
						view.list = id
						parent.refresh()
					end)
				view.choice:Select(view.list)
			end
			put(view.choice, holder, 0, y)
			y, rows = y + SWITCH_HEIGHT, rows - SWITCH_HEIGHT
		end
		if view.choice then view.choice:SetShown(choose) end
		local confirmed = choose and view.list == "confirmed"
		local shown = view.table
		if confirmed then
			if not view.confirmed then view.confirmed = confirmedTable(holder) end
			shown = view.confirmed
		end
		view.table:SetShown(not confirmed)
		if view.confirmed then view.confirmed:SetShown(confirmed) end
		put(shown, holder, 0, y)
		shown:SetSize(width - WEEKS_WIDTH - GAP, rows)
		if not confirmed then
			view.table:SetEmptyText(other and not stats.detail and L["UI_OTHER_NO_DETAIL"] or L["UI_STATS_EMPTY"])
		end
		shown:SetData(confirmed and stats.confirmed or stats.rules, true)
	end

	local function refresh()
		local width, height = sizeOf(parent)
		local other = otherProfile()
		height = height - headerOf(view, parent, holder, other, width)
		if other and other.state == "gone" then return holder:Hide() end
		holder:Show()
		local stats
		if other then stats = ns.OtherProfile.Statistics() else stats = ProfileView.Statistics() end
		view.data = stats
		local alts = stats.alts and #stats.alts > 0 and L["UI_OTHER_ALTS"]:format(concat(stats.alts, ", ")) or ""
		view.title:SetText(other and L["UI_OTHER_DISTRIBUTION"] or L["UI_STATS_DISTRIBUTION"])
		view.alts:SetText(alts)
		put(view.alts, holder, floor(width / 2), 4, width - floor(width / 2))
		put(view.title, holder, 0, 0, alts == "" and width or floor(width / 2) - GAP)
		put(view.bar, holder, 0, 20, width)
		local x, column = 0, floor(width / 4)
		for i, share in ipairs(stats.shares) do
			local segment = view.segments[i]
			local w = stats.total > 0 and width * share.pp / stats.total or 0
			put(segment, view.bar, x, 0, max(w, 0.001))
			segment:SetHeight(10)
			segment:SetShown(w > 0)
			x = x + w
			local key = view.legend[i]
			local kx, ky = ((i - 1) % 4) * column, 38 + floor((i - 1) / 4) * 16
			put(key.swatch, holder, kx, ky + 2)
			key.text:SetText(L["UI_STATS_SHARE"]:format(Ladder.CATEGORY_NAMES[share.cat], share.percent))
			put(key.text, holder, kx + 14, ky, column - 18)
		end
		local rows = height - SHARES_HEIGHT
		tables(other, stats, width, rows)
		put(card, holder, width - WEEKS_WIDTH, SHARES_HEIGHT, WEEKS_WIDTH)
		card:SetHeight(rows)
		put(card.title, card, 12, 8, WEEKS_WIDTH - 24)
		local y = 32
		for i, row in ipairs(view.weeks) do
			local w = stats.weeks[i]
			-- a short window shows the weeks that fit
			local fits = w ~= nil and y + 32 <= rows
			row.date:SetShown(fits)
			row.detail:SetShown(fits)
			if fits then
				row.date:SetText(L["UI_STATS_WEEK"]:format(ns.Compat.Time.Date(w.monday, true)))
				put(row.date, card, 12, y, WEEKS_WIDTH - 24)
				-- another player's week comes without its main category
				row.detail:SetText(w.cat and L["UI_STATS_WEEK_LINE"]:format(number(w.pp), Ladder.CATEGORY_NAMES[w.cat])
					or L["UI_PROFILE_PP"]:format(number(w.pp)))
				put(row.detail, card, 12, y + 16, WEEKS_WIDTH - 24)
				y = y + 34
			end
		end
		card.none:SetShown(#stats.weeks == 0)
		put(card.none, card, 12, 32, WEEKS_WIDTH - 24)
		if #stats.weeks == 0 then y = y + 24 end
		card.note:SetShown(y + 40 <= rows)
		put(card.note, card, 12, y + 4, WEEKS_WIDTH - 24)
	end

	page("stats", parent, refresh)
end

-- Another player's page opened or closed, or what it shows changed.
if ns.OtherProfile then
	ns.OtherProfile.OnChange(function(what)
		local overview = ProfileView.pages.overview
		if what == "open" and overview then overview.profile.category = nil end
		ProfileView.Refresh()
	end)
end

MainFrame.AddPage("profile", "overview", { label = L["UI_PAGE_OVERVIEW"], order = 10, build = ProfileView.BuildOverview })
MainFrame.AddPage("profile", "titles", { label = L["UI_PAGE_TITLES"], order = 20, build = ProfileView.BuildTitles })
MainFrame.AddPage("profile", "stats", { label = L["UI_PAGE_STATS"], order = 30, build = ProfileView.BuildStatistics })
