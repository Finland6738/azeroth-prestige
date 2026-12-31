-- Adapted from Azeroth Accord (Tests/test_widgets.lua), same owner, GPL-3.0 (ADR 0013).
-- UI/Widgets (M3.2): every widget of the kit is built on the mock client, follows the theme without /reload and behaves
-- as the views of M3 need (ui-style §5, Accord's §9.6). With the switch "ui" off nothing of the kit makes a frame.

local function W() return NS.Widgets end
local function on() before_boot(function(M) M.features = { ui = true } end) end
local function host() return CreateFrame("Frame", nil, UIParent) end
local function colorOf(token) return { NS.Theme.Color(token) } end
local function run(frame, script, ...) Mock.RunScript(frame, script, ...) end

describe("the kit with the switch off", function()
	before_boot(function(M) M.features = { ui = false } end)

	it("is loaded and makes no frame of its own", function()
		truthy(W().Button)
		eq(_G.AzerothPrestigeTooltip, nil)
		eq(_G.AzerothPrestigeKitMenu, nil)
		eq(W().Menu.frame, nil)
		eq(W().Tooltip.Frame(), nil)
	end)
end)

describe("buttons", function()
	on()

	it("a button fits its text, clicks, and dims when disabled", function()
		local clicks = 0
		local b = W().Button(host(), { text = "A fairly long label", style = "filled", onClick = function() clicks = clicks + 1 end })
		truthy(b:GetWidth() > 64)
		eq(b:GetLabel(), "A fairly long label")
		b:Click()
		b:SetEnabled(false)
		b:Click()
		eq(clicks, 1)
		eq(b.label:GetAlpha(), NS.Theme.STATE.disabledContent)
	end)

	it("follows the theme without /reload", function()
		local b = W().Button(host(), { text = "OK", style = "filled" })
		for _, id in ipairs({ "nebula", "aurora", "prestige" }) do
			NS.Theme.Apply(id)
			deepEq({ b.fill:GetVertexColor() }, colorOf("accent"), id)
			deepEq({ b.label:GetTextColor() }, colorOf("on-accent"), id)
		end
	end)

	it("an icon button changes its icon", function()
		local b = W().IconButton(host(), { icon = "cross", tooltip = "Close" })
		b:SetIcon("check")
		run(b, "OnEnter")
		eq(W().Tooltip.Owner(), b)
		run(b, "OnLeave")
		falsy(W().Tooltip.IsShown())
	end)
end)

describe("containers and marks", function()
	on()

	it("a card, a divider, a badge, a title bar and a thin bar are made", function()
		local c = W().Card(host(), { width = 252, height = 96, hover = true, shadow = true })
		eq(c.pad, 16)
		truthy(W().Divider(c))
		local badge = W().Badge(c, "3")
		truthy(badge:GetWidth() >= 16)
		badge:SetBadge("", "ok")
		eq(badge:GetWidth(), 6)
		local bar = W().TitleBar(host(), { title = "AZEROTH PRESTIGE", closeLabel = "Close" })
		contains(bar.logo:GetTexture(), "logo_64")
		local thin = W().ThinBar(c, { width = 100 })
		thin:SetFraction(2)
		eq(thin:GetFraction(), 1)
		thin:SetFraction(0)
		falsy(thin.fill:IsShown())
	end)

	it("a dialog opens and closes, and Esc knows it", function()
		local d = W().Dialog(UIParent, "AzerothPrestigeTestDialog", {})
		d:SetTitle("Title")
		d:Open()
		truthy(d:IsShown())
		d:Close()
		falsy(d:IsShown())
		local found = false
		for _, name in ipairs(UISpecialFrames) do found = found or name == "AzerothPrestigeTestDialog" end
		truthy(found)
	end)

	it("a side sheet and a text area are made", function()
		local sheet = W().SideSheet(host(), { width = 900 })
		eq(sheet:GetWidth(), 400)
		local area = W().TextArea(host())
		local edit = CreateFrame("EditBox", nil, area)
		area:Track(edit)
		edit:SetFocus()
		truthy(area.focusRing:IsShown())
	end)
end)

describe("tabs and choices", function()
	on()

	it("primary tabs select, and move what does not fit into the menu", function()
		local picked
		local bar = W().Tabs(host(), { { id = "profile", text = "Profile", icon = "user" },
			{ id = "history", text = "History", icon = "history" }, { id = "settings", text = "Settings", icon = "gear" } },
			function(id) picked = id end, { moreText = "More" })
		bar:Select("history")
		eq(picked, "history")
		eq(bar:Active(), "history")
		bar:SetWidth(150)
		bar:Layout()
		truthy(#bar.overflow > 0)
		truthy(bar.buttons.history:IsShown(), "the active tab stays")
		bar:SetTabShown("history", false)
		truthy(bar:Active() ~= "history")
	end)

	it("a segmented button and a chip row select one", function()
		local got
		local seg = W().Segmented(host(), { { id = "a", text = "A" }, { id = "b", text = "B" } }, function(id) got = id end)
		seg:Select("b")
		eq(got, "b")
		eq(seg:Active(), "b")
		seg:Clear()
		eq(seg:Active(), nil)
		local row = W().ChipRow(host())
		row:SetItems({ { id = "all", text = "All" }, { id = "del", text = "Delver" } }, "all")
		truthy(row.buttons[1]:IsSelected())
		row.buttons[2]:Click()
		eq(row.active, "del")
		row:SetItems({ { id = "all", text = "All" } }, "all")
		falsy(row.buttons[2]:IsShown())
	end)

	it("a select, a choice list and a mode menu", function()
		local got = {}
		local sel = W().Select(host(), { choices = { { id = 1, text = "One" }, { id = 2, text = "Two" } },
			onSelect = function(id) got[#got + 1] = id end })
		sel:Open()
		truthy(sel:IsOpen())
		sel.list.rows[2]:Click()
		falsy(sel:IsOpen())
		deepEq(got, { 2 })
		eq(sel:Selected(), 2)
		local mode = W().ModeMenu(host(), nil, { label = "Show" })
		mode:SetItems({ { id = "x", text = "X" } }, "x")
		eq(mode.select:Selected(), "x")
	end)

	it("a switch and a slider report the player's change", function()
		local state, value
		local sw = W().Switch(host(), { onChange = function(v) state = v end })
		sw:Click()
		eq(state, true)
		truthy(sw:IsOn())
		sw:SetOn(false, true)
		eq(state, true, "silent")
		sw:SetEnabled(false)
		sw:Click()
		falsy(sw:IsOn())
		local slider = W().Slider(host(), { min = 3, max = 15, step = 0.5, value = 7.6, onChange = function(v) value = v end })
		eq(slider:GetValue(), 7.5)
		slider:Set(99)
		eq(slider:GetValue(), 15)
		run(slider, "OnValueChanged", 10, true)
		eq(value, 10)
	end)

	it("an edit box shows its placeholder while empty", function()
		local changed
		local box = W().EditBox(host(), { placeholder = "Search", onChange = function(t) changed = t end })
		truthy(box.placeholder:IsShown())
		Mock.TypeInto(box.edit, "abc")
		eq(changed, "abc")
		falsy(box.placeholder:IsShown())
		box:Clear()
		truthy(box.placeholder:IsShown())
		box:SetEnabled(false)
	end)
end)

describe("feedback", function()
	on()

	it("a menu opens one at a time and closes after a click", function()
		local clicked
		local anchor = host()
		W().Menu.Show(anchor, { { text = "Head", header = true }, { text = "One", onClick = function() clicked = true end } })
		truthy(W().Menu.IsOpen())
		W().Menu.frame.rows[2]:Click()
		truthy(clicked)
		falsy(W().Menu.IsOpen())
		truthy(_G.AzerothPrestigeKitMenu)
	end)

	it("a snackbar goes away by a timer", function()
		local sb = W().Snackbar(host())
		sb:Say("Saved", nil, 4)
		eq(sb:Message(), "Saved")
		truthy(sb:IsShown())
		Mock.Advance(5)
		Mock.FinishAnimations()
		falsy(sb:IsShown())
	end)

	-- Each snackbar is its own key: a shared one would leave the first on the screen.
	it("two snackbars do not stop each other", function()
		local first, second = W().Snackbar(host()), W().Snackbar(host())
		first:Say("One", nil, 4)
		second:Say("Two", nil, 4)
		Mock.Advance(5)
		Mock.FinishAnimations()
		falsy(first:IsShown())
		falsy(second:IsShown())
	end)

	it("a second message starts the wait of its snackbar again", function()
		local sb = W().Snackbar(host())
		sb:Say("One", nil, 4)
		Mock.Advance(3)
		sb:Say("Two", nil, 4)
		Mock.Advance(2)
		Mock.FinishAnimations()
		truthy(sb:IsShown())
		Mock.Advance(3)
		Mock.FinishAnimations()
		falsy(sb:IsShown())
	end)

	it("the tooltip is the addon's own, plain or rich", function()
		local owner = host()
		local f = W().Tooltip.Show(owner, "One line")
		falsy(f.isRich)
		W().Tooltip.Show(owner, { "Title", { text = "ok", token = "ok" } })
		truthy(f.isRich)
		deepEq(W().Tooltip.Lines(), { "Title", "ok" })
		W().Tooltip.Hide()
		falsy(W().Tooltip.IsShown())
	end)

	it("a skeleton pulses while shown, and a class mark takes a game colour", function()
		local s = W().Skeleton(host())
		s:Hide()
		s:Show()
		truthy(s.pulse.group:IsPlaying())
		local mark = W().ClassMark(host())
		W().PaintClassMark(mark, 1, 0.5, 0)
		truthy(mark:IsShown())
		W().ClearClassMark(mark)
		falsy(mark:IsShown())
	end)
end)

describe("the data table and the sheet", function()
	on()

	local COLUMNS = { { id = "name", title = "Rule" }, { id = "points", title = "PP", width = 60, align = "RIGHT", mono = true } }
	local function rows(n)
		local out = {}
		for i = 1, n do out[i] = { name = "rule " .. i, points = (i * 7) % 100 } end
		return out
	end
	local function columns()
		local out = {}
		for _, c in ipairs(COLUMNS) do
			local col = {}
			for k, v in pairs(c) do col[k] = v end
			col.text = function(d) return d[col.id] end
			out[#out + 1] = col
		end
		return out
	end

	it("sorts by a header, remembers it per character, and reuses its rows", function()
		local t = W().DataTable(host(), columns(), { pool = 10, memory = "test.table" })
		t:SetData(rows(500))
		local before = #Mock.frames
		t:Click("points")
		for i = 1, 30 do t:SetOffset(i * 10) end
		eq(#Mock.frames, before, "scrolling creates no region")
		deepEq(AzerothPrestigeCharDB.settings.tableSort["test.table"], { id = "points", desc = false })
		eq(t:GetData()[1].points, 0)
		t:Click("points")
		eq(t:GetData()[1].points, 99)
		local again = W().DataTable(host(), columns(), { memory = "test.table" })
		eq(select(1, again:GetSort()), "points")
	end)

	it("shows its empty text and selects a row", function()
		local t = W().DataTable(host(), columns(), { emptyText = "Nothing" })
		t:SetData({})
		truthy(t.empty:IsShown())
		local data = rows(3)
		t:SetData(data)
		t:SetSelected(data[2])
		truthy(t:IsSelected(data[2]))
	end)

	it("a sheet draws lines and tables, and a sort menu changes the order", function()
		local sheet = W().Sheet(host(), { tables = { t = { columns = { { id = "name", title = "Name" } } } } })
		sheet:SetHeight(200)
		sheet:SetLines({ { text = "Head" }, { table = "t", cells = { name = "a" } }, { table = "t", cells = { name = "b" } } })
		truthy(sheet:Table("t"))
		local got
		local menu = W().SortMenu(host(), { label = "Sort: %s", items = { { id = "a", text = "A" }, { id = "b", text = "B" } },
			onChange = function(id) got = id end })
		menu:Choose("b")
		eq(got, "b")
		menu:ShowMenu()
		truthy(W().Menu.IsOpen())
		eq(#Mock.errors, 0)
	end)
end)
