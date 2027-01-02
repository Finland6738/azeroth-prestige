-- MainFrame: the window of the addon with its title bar and tabs (SPEC-08 §14.1, ui-style §4). Lua 5.1.
-- The size and position rules, the drag that follows the pointer and the resize grip are adapted from Azeroth Accord
-- (UI/Window.lua), same owner, GPL-3.0 (ADR 0013, ADR 0016); the title bar content, the tabs and the views are new.
--
-- * 820 x 560 at first, 720 x 480 at least, never larger than the screen and always entirely on it. It moves by its
--   title bar (or a free spot), resizes from the corner, closes with Esc and remembers { x, y, w, h } per character
--   (char.settings.window, offsets of its centre from the centre of the screen) and the view open last
--   (char.settings.lastView, "view" or "view:page").
-- * Views register at load time: MainFrame.AddView(id, def) and MainFrame.AddPage(viewId, pageId, def); a second call
--   with the same id replaces the first, so the step that builds a view replaces its placeholder. build(holder) runs the
--   first time the view or page is shown; a view that raises shows an error text and the others keep working.
-- * Only unprotected frames, so it may be opened, moved and closed in combat. With the switch "ui" off no frame is made.
local _, ns = ...

local MainFrame = {}
ns.MainFrame, ns.modules = MainFrame, ns.modules or {}
ns.modules.MainFrame = MainFrame

local L, Theme, Widgets = ns.L, ns.Theme, ns.Widgets
local type, tonumber, ipairs, pcall, tostring = type, tonumber, ipairs, pcall, tostring
local min, max, floor = math.min, math.max, math.floor

MainFrame.NAME = "AzerothPrestigeFrame"
MainFrame.WIDTH, MainFrame.HEIGHT = 820, 560
MainFrame.MIN_WIDTH, MainFrame.MIN_HEIGHT = 720, 480
MainFrame.TITLE_BAR, MainFrame.MARGIN = 52, 16
MainFrame.DEFAULT_VIEW = "profile"
local DRAG_TAG, DRAG_PERIOD = "ui.window.drag", 1 / 60

---------------------------------------------------------------------------------------------------------------------
-- Size and place (pure)
---------------------------------------------------------------------------------------------------------------------
-- A size inside the bounds and never larger than the screen (the screen wins over the minimum).
function MainFrame.FitSize(w, h, sw, sh)
	w = max(MainFrame.MIN_WIDTH, tonumber(w) or MainFrame.WIDTH)
	h = max(MainFrame.MIN_HEIGHT, tonumber(h) or MainFrame.HEIGHT)
	if sw then w = min(w, sw) end
	if sh then h = min(h, sh) end
	return w, h
end

-- The centre (offsets from the screen's centre) nearest to (x, y) that keeps a w x h window entirely on the screen.
function MainFrame.ClampCenter(x, y, w, h, sw, sh)
	x, y = tonumber(x) or 0, tonumber(y) or 0
	if sw then
		local room = max(0, (sw - w) / 2)
		x = max(-room, min(room, x))
	end
	if sh then
		local room = max(0, (sh - h) / 2)
		y = max(-room, min(room, y))
	end
	return x, y
end

local function screen()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	if type(sw) == "number" and type(sh) == "number" and sw > 0 and sh > 0 then return sw, sh end
	return nil
end

local function setCenter(f, x, y)
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", x, y)
	f.x, f.y = x, y
end

-- Back inside the screen: the size that fits and the nearest centre that keeps it all visible.
local function fit(f)
	local sw, sh = screen()
	local w, h = MainFrame.FitSize(f:GetWidth(), f:GetHeight(), sw, sh)
	f:SetSize(w, h)
	setCenter(f, MainFrame.ClampCenter(f.x, f.y, w, h, sw, sh))
end

local function save(f)
	if ns.Config then
		ns.Config:Set("char.settings.window", { x = f.x, y = f.y, w = f:GetWidth(), h = f:GetHeight() })
	end
end

local function place(f)
	local saved = ns.Config and ns.Config:Get("char.settings.window")
	if type(saved) ~= "table" then saved = {} end
	local sw, sh = screen()
	local w, h = MainFrame.FitSize(saved.w, saved.h, sw, sh)
	f:SetSize(w, h)
	setCenter(f, MainFrame.ClampCenter(saved.x, saved.y, w, h, sw, sh))
end

-- Moving: not the client's StartMoving, which keeps the grabbed spot and makes a window stick to the edges (Accord,
-- 2026-11-29). The window moves by what the pointer moves, held inside the screen.
local function cursor()
	local x, y = ns.Compat.UI.Cursor()
	local s = UIParent:GetEffectiveScale()
	if not x or type(s) ~= "number" or s <= 0 then return nil end
	return x / s, y / s
end

local function follow(f)
	local d = f.drag
	local cx, cy = cursor()
	local sw, sh = screen()
	if not (d and cx and sw) then return end
	local x, y = MainFrame.ClampCenter(f.x + (cx - d.cx), f.y + (cy - d.cy), f:GetWidth(), f:GetHeight(), sw, sh)
	d.cx, d.cy = cx, cy
	setCenter(f, x, y)
end

function MainFrame.BeginMove(f)
	if f.drag then return end
	local cx, cy = cursor()
	if not cx then return end
	f.drag = { cx = cx, cy = cy }
	-- a repetition while the drag lasts, never a script that runs every frame (SPEC-01 §17)
	ns.Timers:Every(DRAG_PERIOD, function() follow(f) end, DRAG_TAG)
end

function MainFrame.EndMove(f)
	if not f.drag then return end
	follow(f)
	f.drag = nil
	ns.Timers:Cancel(DRAG_TAG)
	save(f)
end

local function endSizing(f)
	if not f.sizing then return end
	f.sizing = nil
	f:StopMovingOrSizing()
	-- where the corner left it: the top left corner stayed, so the centre moved by half of the growth
	local w, h = f:GetWidth(), f:GetHeight()
	f.x, f.y = f.x + (w - f.sizeW) / 2, f.y - (h - f.sizeH) / 2
	fit(f)
	save(f)
end

---------------------------------------------------------------------------------------------------------------------
-- Views
---------------------------------------------------------------------------------------------------------------------
MainFrame.views = {}   -- { id, label, icon, order, build, pages = { { id, label, order, build } } }
MainFrame.closers = {}

-- fn() each time the window is closed.
function MainFrame.OnClose(fn) MainFrame.closers[#MainFrame.closers + 1] = fn end

local function byOrder(list, entry)
	local replaced = false
	for i, other in ipairs(list) do
		if other.id == entry.id then
			entry.pages = entry.pages or other.pages
			list[i], replaced = entry, true
		end
	end
	if not replaced then list[#list + 1] = entry end
	table.sort(list, function(a, b) return a.order < b.order end)
	return entry
end

local function find(list, id)
	for _, entry in ipairs(list or {}) do
		if entry.id == id then return entry end
	end
	return nil
end

-- def: label (translated), icon (an icon name of UI/Assets.lua), order, build(holder). Call it before the window is
-- first opened.
function MainFrame.AddView(id, def)
	return byOrder(MainFrame.views, { id = id, label = def.label, icon = def.icon, order = def.order or 100,
		build = def.build })
end

-- A page (sub-tab) of a view. def: label, order, build(holder).
function MainFrame.AddPage(viewId, pageId, def)
	local view = find(MainFrame.views, viewId)
	if not view then return nil end
	view.pages = view.pages or {}
	return byOrder(view.pages, { id = pageId, label = def.label, order = def.order or 100, build = def.build })
end

-- The text of a view that is not built yet.
function MainFrame.Placeholder(holder)
	local text = Widgets.Text(holder, "body-large", "text-3", "CENTER")
	text:SetPoint("CENTER", holder, "CENTER", 0, 0)
	text:SetText(L["UI_SOON"])
	holder.text = text
end

---------------------------------------------------------------------------------------------------------------------
-- The title bar's summary
---------------------------------------------------------------------------------------------------------------------
-- 66120 -> "66 120"
function MainFrame.Number(n)
	local s = tostring(floor(tonumber(n) or 0))
	local count
	repeat s, count = s:gsub("^(%-?%d+)(%d%d%d)", "%1 %2") until count == 0
	return s
end

-- "Global · Silver II · 66 120 GP" of the local character.
function MainFrame.Summary()
	local gp = ns.Ledger:GP()
	local rank = ns.Scoring.Rank(gp, true) or ns.Scoring.Rank(0, true)
	return L["UI_SUMMARY"]:format(L["RANK_" .. rank.tier], rank.division, MainFrame.Number(gp))
end

function MainFrame:Refresh()
	local f = self.frame
	if not f then return end
	f.titleBar.subtitle:SetText(MainFrame.Summary())
	f.titleBar.boost:SetShown(ns.BoostIndicator.State())
end

---------------------------------------------------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------------------------------------------------
local function buildTitleBar(f)
	local bar = Widgets.TitleBar(f, { title = L["ADDON_TITLE"]:upper(), subtitle = "", closeLabel = L["UI_CLOSE"],
		onClose = function() MainFrame:Close() end })
	bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
	bar.boost = ns.BoostIndicator.Tag(bar)
	bar.boost:SetPoint("RIGHT", bar.close, "LEFT", -12, 0)
	bar:EnableMouse(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function() MainFrame.BeginMove(f) end)
	bar:SetScript("OnDragStop", function() MainFrame.EndMove(f) end)
	f.titleBar = bar
end

local function buildGrip(f)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
	grip:SetFrameLevel((f:GetFrameLevel() or 1) + 30)   -- over the views in the body
	grip.icon = Widgets.Icon(grip, "dashed", 14, "text-3", "OVERLAY")
	grip.icon:SetAllPoints(grip)
	grip:SetScript("OnEnter", function(self) Theme.Tint(self.icon, "accent-text") end)
	grip:SetScript("OnLeave", function(self) Theme.Tint(self.icon, "text-3") end)
	Widgets.Tooltip.Attach(grip, L["UI_RESIZE"], "TOP")
	grip:SetScript("OnMouseDown", function()
		MainFrame.EndMove(f)
		local sw, sh = screen()
		if sw and f.SetResizeBounds then
			f:SetResizeBounds(min(MainFrame.MIN_WIDTH, sw), min(MainFrame.MIN_HEIGHT, sh), sw, sh)
		end
		f.sizing, f.sizeW, f.sizeH = true, f:GetWidth(), f:GetHeight()
		f:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function() endSizing(f) end)
	f.grip = grip
end

-- Draws build(holder) of a view or page; an error leaves a text in the holder and a line in the log.
local function draw(holder, build, id)
	local ok, err = pcall(build or MainFrame.Placeholder, holder)
	if ok then return end
	if ns.Log then ns.Log.Error("MainFrame", "view %s failed: %s", id, tostring(err):sub(1, 160)) end
	local text = Widgets.Text(holder, "body-large", "err", "CENTER")
	text:SetPoint("CENTER", holder, "CENTER", 0, 0)
	text:SetText(L["UI_VIEW_ERROR"])
	holder.errorText = text
end

local function holderOf(f, view, page)
	local key = page and (view.id .. ":" .. page.id) or view.id
	local holder = f.holders[key]
	if not holder then
		holder = CreateFrame("Frame", nil, f.body)
		local top = view.pages and Widgets.SUBTAB_HEIGHT or 0
		local m = MainFrame.MARGIN
		holder:SetPoint("TOPLEFT", f.body, "TOPLEFT", m, -(top + m))
		holder:SetPoint("BOTTOMRIGHT", f.body, "BOTTOMRIGHT", -m, m)
		holder:SetSize(MainFrame.WIDTH - 2 * m, MainFrame.HEIGHT - MainFrame.TITLE_BAR - Widgets.TAB_HEIGHT - top - 2 * m)
		f.holders[key] = holder
		draw(holder, (page or view).build, key)
	end
	return holder, key
end

local function subTabs(f, view)
	local bar = f.subBars[view.id]
	if not bar then
		local tabs = {}
		for _, page in ipairs(view.pages) do tabs[#tabs + 1] = { id = page.id, text = page.label } end
		bar = Widgets.Tabs(f.body, tabs, function(id) MainFrame:Select(view.id, id) end, { secondary = true })
		bar:SetPoint("TOPLEFT", f.body, "TOPLEFT", MainFrame.MARGIN, 0)
		bar:SetPoint("TOPRIGHT", f.body, "TOPRIGHT", -MainFrame.MARGIN, 0)
		f.subBars[view.id] = bar
	end
	return bar
end

local function build()
	local f = CreateFrame("Frame", MainFrame.NAME, UIParent)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:SetResizable(true)
	-- the addon saves the place itself, the client keeps none of its own
	if f.SetDontSavePosition then f:SetDontSavePosition(true) end
	f:EnableMouse(true)   -- clicks on the window do not fall through to the world
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) MainFrame.BeginMove(self) end)
	f:SetScript("OnDragStop", function(self) MainFrame.EndMove(self) end)
	f.x, f.y = 0, 0
	f.parts = Theme.Panel(f, { radius = 12, fill = "bg", border = "border", shadow = true, highlight = true })
	buildTitleBar(f)

	local tabs = {}
	for _, view in ipairs(MainFrame.views) do tabs[#tabs + 1] = { id = view.id, text = view.label, icon = view.icon } end
	f.tabs = Widgets.Tabs(f, tabs, function(id) MainFrame:Select(id) end)
	f.tabs:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -MainFrame.TITLE_BAR)
	f.tabs:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -MainFrame.TITLE_BAR)

	f.body = CreateFrame("Frame", nil, f)
	f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(MainFrame.TITLE_BAR + Widgets.TAB_HEIGHT))
	f.body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
	f.holders, f.subBars = {}, {}
	buildGrip(f)

	f:SetScript("OnShow", function(self)
		fit(self)
		self.tabs:Layout()
		MainFrame:Refresh()
	end)
	f:RegisterEvent("UI_SCALE_CHANGED")
	f:RegisterEvent("DISPLAY_SIZE_CHANGED")
	f:SetScript("OnEvent", function(self) if self:IsShown() then fit(self) end end)
	Widgets.CloseOnEscape(MainFrame.NAME)
	f:Hide()
	-- set after the Hide of the building, which is not a close
	f:SetScript("OnHide", function(self)
		-- hidden while it moves or resizes (Esc): it stops there
		MainFrame.EndMove(self)
		endSizing(self)
		-- closed, not only hidden with the whole interface (Alt-Z)
		if not self:IsShown() then
			for _, fn in ipairs(MainFrame.closers) do fn() end
		end
	end)
	place(f)
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------------------------------------------------
function MainFrame:Frame()
	if not ns.Features.On("ui") then return nil end
	if not self.frame then
		Theme.EnsureFonts()
		self.frame = build()
	end
	return self.frame
end

-- Shows a view (and one of its pages; without one, the page it showed last, else the first). Returns false for an
-- unknown view.
function MainFrame:Select(viewId, pageId)
	local f = self.frame
	local view = find(self.views, viewId)
	if not f or not view or self.selecting then return false end
	self.selecting = true
	f.tabs:Select(view.id)
	local page
	if view.pages then
		local bar = subTabs(f, view)
		page = find(view.pages, pageId) or find(view.pages, bar:Active()) or view.pages[1]
		bar:Select(page.id)
	end
	self.selecting = false
	local holder, key = holderOf(f, view, page)
	for _, other in pairs(f.holders) do
		if other ~= holder then other:Hide() end
	end
	for id, bar in pairs(f.subBars) do bar:SetShown(id == view.id) end
	holder:Show()
	if page then f.subBars[view.id]:Layout() end
	self.view, self.page, self.key = view.id, page and page.id or nil, key
	if ns.Config then ns.Config:Set("char.settings.lastView", key) end
	return true
end

-- Opens the window on a view; without one, on the view open last. nil while the switch "ui" is off.
function MainFrame:Open(viewId, pageId)
	local f = self:Frame()
	if not f then return nil end
	if not f:IsShown() then f:Show() end
	if f.Raise then f:Raise() end
	if not viewId then
		local saved = self.key or (ns.Config and ns.Config:Get("char.settings.lastView"))
		if type(saved) == "string" then viewId, pageId = saved:match("^([^:]+):?(.*)$") end
	end
	if not self:Select(viewId, pageId) then self:Select(MainFrame.DEFAULT_VIEW) end
	return f
end

function MainFrame:Close()
	if self.frame and self.frame:IsShown() then self.frame:Hide() end
end

function MainFrame:Toggle()
	if self:IsShown() then self:Close() return false end
	return self:Open() ~= nil
end

function MainFrame:IsShown() return self.frame ~= nil and self.frame:IsShown() end

-- PLAYER_LOGIN: the open window follows the points and the boost state. No frame is made here.
function MainFrame.Start()
	if MainFrame.started or not ns.Features.On("ui") then return false end
	MainFrame.started = true
	local function refresh() if MainFrame:IsShown() then MainFrame:Refresh() end end
	ns.Bus:On("POINTS_CHANGED", refresh)
	ns.Bus:On("LEDGER_RECOMPUTED", refresh)
	ns.BoostIndicator.OnChange(refresh)
	return true
end

-- The views of M3. UI/ProfileView.lua adds the pages of Profile (M3.5), UI/HistoryView.lua draws History (M3.6),
-- UI/Settings.lua the general settings (M3.7).
MainFrame.AddView("profile", { label = L["UI_TAB_PROFILE"], icon = "user", order = 10 })
MainFrame.AddView("history", { label = L["UI_TAB_HISTORY"], icon = "history", order = 20 })
MainFrame.AddView("settings", { label = L["UI_TAB_SETTINGS"], icon = "gear", order = 60 })
MainFrame.AddPage("settings", "general", { label = L["UI_PAGE_GENERAL"], order = 10 })

-- What the other parts may ask for without knowing the window (Core/Pages.lua); UI/OtherProfile.lua adds the page of a player
local function isOn() return ns.Features.On("ui") end
ns.Pages.Add("window", isOn, function() MainFrame:Toggle() end)
ns.Pages.Add("profile", isOn, function() MainFrame:Open("profile") end)

ns.OnEnable(MainFrame.Start)
