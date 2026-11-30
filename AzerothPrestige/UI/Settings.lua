-- Settings: the page "General" of the Settings view and its copy in the game's Settings window (SPEC-08 §14.6, §18,
-- ui-style §2, §5.6, §8). Lua 5.1.
-- The column of cards that scrolls, the labelled rows and the canvas page of the game's window are adapted from
-- Azeroth Accord (UI/Settings.lua and UI/SettingsModel.lua), same owner, GPL-3.0 (ADR 0013, ADR 0016); the options
-- are Prestige's own.
--
-- * Every setting is account.settings.* with a rule in Core/Config.lua; Config:Setting gives the saved value or the
--   default, so nothing is written until the player chooses. Settings.Set saves and says SETTINGS_CHANGED(key); whoever
--   uses a setting reads it again, so it applies without /reload. A new font file is the one thing the client may read
--   only when it starts.
-- * Cards: Appearance, Celebrations and Sounds (only with the switch "celebrations" on), Accessibility, Debug.
-- * One builder, Settings.Build(holder), serves the window and the canvas of the game's Settings window (registered at
--   login, with its own selector of General and About). With the switch "ui" off nothing is made or registered
--   (ADR 0017).
local _, ns = ...

local Settings = {}
ns.SettingsView, ns.modules = Settings, ns.modules or {}
ns.modules.SettingsView = Settings

local L, Widgets, Theme = ns.L, ns.Widgets, ns.Theme
local ipairs, pairs, type, tostring, max, min, floor = ipairs, pairs, type, tostring, math.max, math.min, math.floor

Settings.WIDTH = 520
Settings.PANEL_NAME = "AzerothPrestigeSettingsPanel"
Settings.PAGER_HEIGHT = 44
local PAD, GAP, WHEEL = 24, 16, 40
local INNER = Settings.WIDTH - 2 * PAD
local ROW = 32

-- The levels of the preview, the words of "/azp celebrate test <level>" (M3.9).
Settings.PREVIEWS = { "division", "material", "family", "apex", "legend", "demotion" }
-- Waited for always (SPEC-09 §15.3, ui-style §2): shown on and locked.
Settings.ALWAYS_WAIT = { "combat", "loading" }

Settings.instances = {}   -- every page built (the window, the game's Settings window): refreshed together
Settings.preview = "material"

---------------------------------------------------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------------------------------------------------
-- The value of a setting ("theme", "cel.wait.map"; "minimap" = the button is shown).
function Settings.Get(key)
	if key == "minimap" then
		local saved = ns.Config:Get("account.settings.minimap")
		return not (type(saved) == "table" and saved.hide == true)
	end
	return ns.Config:Setting(key)
end

-- Saves a setting. Returns true, or false and why (Config:Set: "READONLY", "BAD_VALUE", "BAD_PATH").
function Settings.Set(key, value)
	local ok, why
	if key == "minimap" then
		-- LibDBIcon's table: the whole table is saved, with the place of the button kept
		local saved = ns.Config:Get("account.settings.minimap")
		local copy = type(saved) == "table" and ns.Config.Copy(saved) or {}
		copy.hide = not value
		ok, why = ns.Config:Set("account.settings.minimap", copy)
	else
		ok, why = ns.Config:Set("account.settings." .. key, value)
	end
	if ok then ns.Bus:Emit("SETTINGS_CHANGED", key) end
	return ok, why
end

-- "7,5" in Italian, "7.5" in English; a whole number has no decimals.
function Settings.Seconds(value)
	local s = value == floor(value) and tostring(value) or ("%.1f"):format(value)
	return (s:gsub("%.", L["SET_DECIMAL"]))
end

-- The command of the preview exists from M3.9 on.
function Settings.CanPreview()
	for _, command in ipairs(ns.addon.commands) do
		if command.name == "celebrate" then return true end
	end
	return false
end

function Settings.Preview(level)
	if not Settings.CanPreview() then return false end
	ns.addon:OnSlashCommand("celebrate test " .. level)
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Small parts
---------------------------------------------------------------------------------------------------------------------
-- A card whose items stack from the top; card:Layout() places them and sets the card's height.
local function stackCard(page)
	local c = Widgets.Card(page, { width = Settings.WIDTH, height = 100 })
	c.items = {}
	function c:Add(region, gap)
		self.items[#self.items + 1] = { region = region, gap = gap or 8 }
		return region
	end
	function c:Layout()
		local y = PAD - 4
		for i, it in ipairs(self.items) do
			local r = it.region
			if i > 1 then y = y + it.gap end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -y)
			local h
			if r.GetObjectType and r:GetObjectType() == "FontString" then h = r:GetStringHeight() else h = r:GetHeight() end
			y = y + (h or 0)
		end
		self:SetHeight(y + PAD - 4)
		return self:GetHeight()
	end
	return c
end

local function text(card, font, token, str, gap)
	local fs = Widgets.Text(card, font, token, "LEFT")
	fs:SetWidth(INNER)
	fs:SetWordWrap(true)
	fs:SetText(str or "")
	return card:Add(fs, gap)
end

local function title(card, str) return text(card, "title-small", "text-1", str, 0) end

local function line(card, height, gap)
	local row = CreateFrame("Frame", nil, card)
	row:SetSize(INNER, height or ROW)
	return card:Add(row, gap)
end

-- A line (`row`, already in the card) with a label at the left and `control` at the right.
local function labelled(row, label, control, tip)
	control:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	row.label = Widgets.Text(row, "body-medium", "text-1", "LEFT")
	row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
	row.label:SetPoint("RIGHT", control, "LEFT", -12, 0)
	row.label:SetText(label)
	if tip then
		row:EnableMouse(true)
		Widgets.Tooltip.Attach(row, { label, tip }, "RIGHT")
	end
	return row
end

-- A switch bound to a setting; a click anywhere on the line flips it. Without a key the caller sets it.
local function switchRow(f, card, key, label, tip, gap)
	local row = CreateFrame("Button", nil, card)
	row:SetSize(INNER, ROW)
	card:Add(row, gap)
	local switch = Widgets.Switch(row, { onChange = function(on) if key then f:Change(key, on) end end })
	row.switch = switch
	labelled(row, label, switch, tip)
	row:SetScript("OnClick", function() switch:Click() end)
	if key then
		f.controls[key] = switch
		f.binds[#f.binds + 1] = function() switch:SetOn(Settings.Get(key), true) end
	end
	return row
end

-- A segmented choice bound to a setting; items = { { id, text } }.
local function segmentRow(f, card, key, label, items, tip)
	local row = line(card)
	local seg = Widgets.Segmented(row, items, function(id) f:Change(key, id) end)
	labelled(row, label, seg, tip)
	f.controls[key] = seg
	f.binds[#f.binds + 1] = function() seg:Select(Settings.Get(key)) end
	return row
end

---------------------------------------------------------------------------------------------------------------------
-- The cards
---------------------------------------------------------------------------------------------------------------------
local function appearance(f, card)
	title(card, L["SET_APPEARANCE"])
	local themes = {}
	for i, id in ipairs(Theme.List()) do themes[i] = { id = id, text = Theme.Name(id) } end
	segmentRow(f, card, "theme", L["SET_THEME"], themes)
	segmentRow(f, card, "font", L["SET_FONT"],
		{ { id = "addon", text = L["SET_FONT_ADDON"] }, { id = "game", text = L["SET_FONT_GAME"] } }, L["SET_FONT_TIP"])
	switchRow(f, card, "animations", L["SET_ANIMATIONS"], L["SET_ANIMATIONS_TIP"])
	switchRow(f, card, "effects", L["SET_EFFECTS"], L["SET_EFFECTS_TIP"])
	switchRow(f, card, "minimap", L["SET_MINIMAP"], L["SET_MINIMAP_TIP"])
end

local function duration(f, card)
	local Config = ns.Config
	local row = line(card, ROW, 12)
	row.label = Widgets.Text(row, "body-medium", "text-1", "LEFT")
	row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
	row.label:SetText(L["SET_DURATION"])
	local value = Widgets.Text(row, "Mono", "accent-text", "RIGHT")
	value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	value:SetWidth(56)
	local function show(seconds) value:SetText(L["SET_SECONDS"]:format(Settings.Seconds(seconds))) end
	local slider = Widgets.Slider(row, { min = Config.DURATION_MIN, max = Config.DURATION_MAX,
		step = Config.DURATION_STEP, width = 240, value = Settings.Get("cel.duration"),
		onChange = function(seconds, user)
			show(seconds)
			if user and seconds ~= Settings.Get("cel.duration") then f:Change("cel.duration", seconds) end
		end })
	slider:SetPoint("RIGHT", value, "LEFT", -12, 0)
	Widgets.Tooltip.Attach(slider, { L["SET_DURATION"], L["SET_DURATION_TIP"] }, "TOP")
	f.controls["cel.duration"], f.durationValue = slider, value
	f.binds[#f.binds + 1] = function()
		local seconds = Settings.Get("cel.duration")
		slider:Set(seconds)
		show(seconds)
	end
	text(card, "body-small", "text-3", L["SET_DURATION_NOTE"], 4)
end

local function celebrations(f, card)
	title(card, L["SET_CELEBRATIONS"])
	duration(f, card)
	switchRow(f, card, "cel.skip", L["SET_SKIP"], L["SET_SKIP_TIP"])

	text(card, "label-medium", "text-3", L["SET_WAIT"], 16)
	f.locked = {}
	for _, id in ipairs(Settings.ALWAYS_WAIT) do
		local row = switchRow(f, card, nil, L["SET_WAIT_" .. id:upper()], L["SET_WAIT_LOCKED_TIP"], 4)
		row.switch:SetOn(true, true)
		row.switch:SetEnabled(false)
		f.locked[id] = row.switch
	end
	for _, id in ipairs(ns.Config.CEL_CONDITIONS) do
		switchRow(f, card, "cel.wait." .. id, L["SET_WAIT_" .. id:upper()], nil, 4)
	end

	text(card, "label-medium", "text-3", L["SET_PREVIEW"], 16)
	local row = line(card, Widgets.HEIGHT.small, 8)
	local choices = {}
	for i, id in ipairs(Settings.PREVIEWS) do choices[i] = { id = id, text = L["SET_PREVIEW_" .. id:upper()] } end
	f.previewLevel = Widgets.Select(row, { width = 200, choices = choices, value = Settings.preview,
		onSelect = function(id) Settings.preview = id end })
	f.previewLevel:SetPoint("LEFT", row, "LEFT", 0, 0)
	f.previewButton = Widgets.Button(row, { style = "tonal", text = L["SET_PREVIEW_TRY"], height = Widgets.HEIGHT.small,
		width = 120, onClick = function() Settings.Preview(Settings.preview) end })
	f.previewButton:SetPoint("LEFT", f.previewLevel, "RIGHT", 12, 0)
	local note = text(card, "body-small", "text-3", "", 4)
	f.previewNote = note
	f.binds[#f.binds + 1] = function()
		local can = Settings.CanPreview()
		f.previewButton:SetEnabled(can)
		note:SetText(can and "" or L["SET_PREVIEW_LATER"])
	end
end

local function sounds(f, card)
	title(card, L["SET_SOUNDS"])
	switchRow(f, card, "sound.on", L["SET_SOUND_ON"], nil, 12)
	local channels = {}
	for i, id in ipairs(ns.Config.SOUND_CHANNELS) do channels[i] = { id = id, text = L["SET_CHANNEL_" .. id:upper()] } end
	segmentRow(f, card, "sound.channel", L["SET_CHANNEL"], channels, L["SET_CHANNEL_TIP"])
	local sets = {}
	for i, id in ipairs(ns.Config.SOUND_SETS) do sets[i] = { id = id, text = L["SET_SOUND_SET_" .. id:upper()] } end
	segmentRow(f, card, "sound.set", L["SET_SOUND_SET"], sets)
	switchRow(f, card, "sound.apex", L["SET_SOUND_APEX"], L["SET_SOUND_APEX_TIP"])
end

local function accessibility(f, card)
	title(card, L["SET_ACCESSIBILITY"])
	switchRow(f, card, "highContrast", L["SET_HIGH_CONTRAST"], L["SET_HIGH_CONTRAST_TIP"], 12)
	switchRow(f, card, "reduceEffects", L["SET_REDUCE_EFFECTS"], L["SET_REDUCE_EFFECTS_TIP"])
end

local function debugging(f, card)
	title(card, L["SET_DEBUG"])
	local row = line(card, ROW, 12)
	local choices = {}
	for i, id in ipairs(ns.Config.LOG_LEVELS) do choices[i] = { id = id, text = L["SET_LOG_" .. id:upper()] } end
	local select = Widgets.Select(row, { width = 160, choices = choices, value = Settings.Get("logLevel"),
		onSelect = function(id) f:Change("logLevel", id) end })
	labelled(row, L["SET_LOG_LEVEL"], select, L["SET_LOG_LEVEL_TIP"])
	f.controls.logLevel = select
	f.binds[#f.binds + 1] = function() select:Select(Settings.Get("logLevel"), true) end

	local buttons = line(card, Widgets.HEIGHT.small, 12)
	f.statsButton = Widgets.Button(buttons, { style = "outlined", text = L["SET_STATS"], height = Widgets.HEIGHT.small,
		onClick = function() ns.addon:OnSlashCommand("stats") end })
	f.statsButton:SetPoint("LEFT", buttons, "LEFT", 0, 0)
	f.debugButton = Widgets.Button(buttons, { style = "outlined", text = L["SET_DIAGNOSTICS"],
		height = Widgets.HEIGHT.small, onClick = function() ns.addon:OnSlashCommand("debug") end })
	f.debugButton:SetPoint("LEFT", f.statsButton, "RIGHT", 12, 0)
end

---------------------------------------------------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------------------------------------------------
-- Draws the page into `holder` and returns it (also holder.settings): .controls[key], .cards[id], .order,
-- :Refresh(), :Change(key, value).
function Settings.Build(holder)
	local scroll = CreateFrame("ScrollFrame", nil, holder)
	scroll:SetPoint("TOP", holder, "TOP", 0, 0)
	scroll:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
	scroll:SetWidth(Settings.WIDTH)
	local page = CreateFrame("Frame", nil, scroll)
	page:SetSize(Settings.WIDTH, 100)
	scroll:SetScrollChild(page)
	scroll:EnableMouseWheel(true)

	local f = { holder = holder, scroll = scroll, page = page, controls = {}, binds = {}, cards = {}, order = {} }
	holder.settings = f
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = max(0, (f.height or 0) - (self:GetHeight() or 0))
		self:SetVerticalScroll(min(range, max(0, (self:GetVerticalScroll() or 0) - delta * WHEEL)))
	end)

	f.readOnly = Widgets.Text(page, "body-medium", "warn", "LEFT")
	f.readOnly:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
	f.readOnly:SetWidth(Settings.WIDTH)
	f.readOnly:SetWordWrap(true)

	function f:Layout()
		local y = 0
		if (self.readOnly:GetText() or "") ~= "" then y = (self.readOnly:GetStringHeight() or 0) + GAP end
		for _, id in ipairs(self.order) do
			local c = self.cards[id]
			c:Layout()
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
			y = y + c:GetHeight() + GAP
		end
		self.height = y - GAP
		page:SetHeight(self.height)
	end

	-- Shows the saved values again; with read-only data the controls are locked and a line says why.
	function f:Refresh()
		self.refreshing = true   -- a control that is set here saves nothing
		for _, bind in ipairs(self.binds) do bind() end
		self.refreshing = false
		local locked = ns.Config:IsReadOnly("account")
		for _, control in pairs(self.controls) do
			if control.SetEnabled then control:SetEnabled(not locked) end
		end
		self.readOnly:SetText(locked and L["SET_READ_ONLY"] or "")
		self:Layout()
	end

	-- A choice of the player: saved, then every page shows what was saved (a refused one goes back).
	function f:Change(key, value)
		if self.refreshing then return end
		Settings.Set(key, value)
		Settings.Refresh()
	end

	local function add(id, fill)
		local card = stackCard(page)
		f.cards[id] = card
		f.order[#f.order + 1] = id
		fill(f, card)
	end
	add("appearance", appearance)
	if ns.Features.On("celebrations") then
		add("celebrations", celebrations)
		add("sounds", sounds)
	end
	add("accessibility", accessibility)
	add("debug", debugging)

	holder:SetScript("OnShow", function() f:Refresh() end)
	Settings.instances[#Settings.instances + 1] = f
	f:Refresh()
	return f
end

-- Every page that is visible shows the saved values again.
function Settings.Refresh()
	for _, f in ipairs(Settings.instances) do
		if f.holder:IsVisible() then f:Refresh() end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The page in the game's Settings window
---------------------------------------------------------------------------------------------------------------------
-- Draws the canvas the first time it is shown: the name, the selector of General and About, and the page chosen.
local function buildPanel(panel)
	Theme.EnsureFonts()
	panel.fill = panel:CreateTexture(nil, "BACKGROUND")
	panel.fill:SetAllPoints(panel)
	Theme.Fill(panel.fill, "bg")
	panel.title = Widgets.Text(panel, "DisplaySmall", "accent-text", "LEFT")
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
	panel.title:SetText(L["ADDON_TITLE"])

	local pages = {
		general = { label = L["UI_PAGE_GENERAL"], build = Settings.Build },
		about = { label = L["UI_PAGE_ABOUT"], build = ns.About.Build },
	}
	panel.holders = {}
	function panel:ShowPage(id)
		local def = pages[id]
		if not def then return false end
		self.page = id
		for _, other in pairs(self.holders) do other:Hide() end
		local holder = self.holders[id]
		if holder then
			holder:Show()
		else
			holder = CreateFrame("Frame", nil, self)
			holder:SetPoint("TOPLEFT", self, "TOPLEFT", 16, -(48 + Settings.PAGER_HEIGHT))
			holder:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -16, 8)
			self.holders[id] = holder
			def.build(holder)
		end
		return true
	end
	panel.pager = Widgets.Segmented(panel, { { id = "general", text = pages.general.label },
		{ id = "about", text = pages.about.label } }, function(id) panel:ShowPage(id) end)
	panel.pager:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -48)
	panel.pager:Select("general")
end

local function register()
	local panel = CreateFrame("Frame", Settings.PANEL_NAME, ns.Compat.UI.Parent())
	panel:Hide()
	panel:SetScript("OnShow", function(self)
		if not self.pager then buildPanel(self) end
	end)
	Settings.panel = panel
	Settings.registered = ns.Compat.UI.RegisterSettingsPanel(panel, L["ADDON_TITLE"])
end

-- PLAYER_LOGIN: adds the page to the game's Settings window. Returns false while the switch "ui" is off.
function Settings.Start()
	if Settings.started or not ns.Features.On("ui") then return false end
	Settings.started = true
	ns.Bus:On("CONFIG_CHANGED", function(path)
		if path:find("^account%.settings%.") then Settings.Refresh() end
	end)
	-- a window of the game's own: after a /reload in combat it waits for the end of the fight
	ns.Restrictions.OutOfCombat("ui.settings", register)
	return true
end

ns.MainFrame.AddPage("settings", "general", { label = L["UI_PAGE_GENERAL"], order = 10, build = Settings.Build })

ns.OnEnable(Settings.Start)
