-- UI/Settings (M3.7, SPEC-08 §14.6 and §18, SPEC-09 §15.3, ui-style §2, §5.6, §8, SPEC-11 Q35): the defaults, the
-- saved keys, every setting applied without /reload, the high contrast, the page in the window and in the game's
-- Settings window. New in Azeroth Prestige.

local function on() before_boot(function(M) M.features = { ui = true, celebrations = false } end) end
local function all() before_boot(function(M) M.features = { ui = true, celebrations = true } end) end
local function S() return NS.SettingsView end
local function C() return NS.Config end
local function T_() return NS.Theme end
local function W() return NS.MainFrame end
local function saved() return AzerothPrestigeDB.settings end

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

local function open()
	local f = W():Open("settings", "general")
	return f.holders["settings:general"].settings, f.holders["settings:general"]
end

-- a drag of the slider's thumb, as the client reports it
local function drag(slider, value)
	slider:SetValue(value)
	slider:GetScript("OnValueChanged")(slider, value, true)
end

local DEFAULTS = {
	theme = "prestige", font = "addon", animations = true, effects = true, minimap = true,
	highContrast = false, reduceEffects = false, logLevel = "warn",
	["cel.duration"] = 7.5, ["cel.skip"] = true,
	["cel.wait.encounter"] = true, ["cel.wait.npc"] = true, ["cel.wait.panels"] = true, ["cel.wait.map"] = true,
	["cel.wait.transport"] = true, ["cel.wait.cinematic"] = true, ["cel.wait.dead"] = true,
	["sound.on"] = true, ["sound.channel"] = "SFX", ["sound.set"] = "discreet", ["sound.apex"] = true,
}

describe("Settings with the switch off", function()
	before_boot(function(M) M.features = { ui = false } end)

	it("makes no frame, registers nothing and saves nothing", function()
		eq(#Mock.settingsCategories, 0)
		eq(AzerothPrestigeSettingsPanel, nil)
		eq(S().panel, nil)
		eq(#S().instances, 0)
		deepEq(saved(), {})
	end)
end)

describe("Settings, defaults (ui-style §2)", function()
	all()

	it("are those of the specification, and nothing is written until the player chooses", function()
		for key, value in pairs(DEFAULTS) do eq(S().Get(key), value, key) end
		local f = open()
		for key, value in pairs(DEFAULTS) do
			local control = f.controls[key]
			truthy(control, "no control for " .. key)
			if type(value) == "boolean" then
				eq(control:IsOn(), value, key)
			elseif key == "cel.duration" then
				eq(control:GetValue(), value)
			elseif control.Active then
				eq(control:Active(), value, key)
			else
				eq(control:Selected(), value, key)
			end
		end
		saved().minimap = nil   -- LibDBIcon's own table
		deepEq(saved(), {})
	end)

	it("names every key of the table of ui-style §2", function()
		local doc = T.doc("specs/ui-style.md")
		for key in pairs(C().SETTING_DEFAULTS) do
			local name = key:find("^cel%.wait%.") and "cel.wait.<condizione>" or key
			contains(doc, "`account.settings." .. name .. "`")
		end
	end)

	it("agrees with the modules that read them", function()
		eq(C().SETTING_DEFAULTS.theme, T_().DEFAULT_THEME)
		deepEq(C().LOG_LEVELS, NS.Log.LEVELS)
		for key, value in pairs(C().SETTING_DEFAULTS) do
			local rule = C().rules["account.settings." .. key]
			truthy(rule and rule.optional, key)
			eq(C().Violation(rule, value), nil, key)
		end
	end)
end)

describe("Settings, saved values (ADR 0006)", function()
	all()

	it("makes the nested tables when a key is first chosen", function()
		eq(saved().cel, nil)
		truthy(S().Set("cel.wait.map", false))
		eq(saved().cel.wait.map, false)
		truthy(S().Set("cel.duration", 12))
		truthy(S().Set("sound.channel", "Dialog"))
		Mock.Reload()
		eq(S().Get("cel.wait.map"), false)
		eq(S().Get("cel.duration"), 12)
		eq(S().Get("sound.channel"), "Dialog")
		eq(S().Get("cel.wait.npc"), true)
	end)

	it("refuses a value that breaks its rule, and writes nothing", function()
		for key, value in pairs({ ["cel.duration"] = 2.5, ["sound.channel"] = "Music", ["sound.set"] = "loud",
			logLevel = "trace", highContrast = "yes", ["cel.wait.encounter"] = 1 }) do
			local ok, why = S().Set(key, value)
			falsy(ok, key)
			eq(why, "BAD_VALUE", key)
		end
		falsy(S().Set("cel.duration", 15.5))
		falsy(S().Set("cel.wait.combat", false), "combat cannot be switched off")
		falsy(S().Set("cel.wait.loading", false), "nor the loading screen")
		saved().minimap = nil   -- LibDBIcon's own table
		deepEq(saved(), {})
	end)

	it("says SETTINGS_CHANGED with the key", function()
		local keys = {}
		NS.Bus:On("SETTINGS_CHANGED", function(key) keys[#keys + 1] = key end)
		S().Set("reduceEffects", true)
		S().Set("minimap", false)
		deepEq(keys, { "reduceEffects", "minimap" })
	end)
end)

describe("Settings, data saved before M3.7", function()
	before_boot(function(M)
		M.features = { ui = true, celebrations = true }
		M.SetSavedVariables{ AzerothPrestigeDB = { schema = 2, myChars = {},
			settings = { theme = "nebula", minimap = { hide = true, minimapPos = 12 } } } }
	end)

	it("needs no migration and keeps every saved value", function()
		eq(C().SCHEMA, 2)
		eq(C().issueCount, 0)
		eq(S().Get("theme"), "nebula")
		eq(S().Get("minimap"), false)
		eq(S().Get("cel.duration"), 7.5)
		truthy(S().Set("minimap", true))
		eq(saved().minimap.minimapPos, 12, "the place of the button is kept")
		eq(saved().minimap.hide, false)
	end)
end)

describe("Settings, damaged values", function()
	before_boot(function(M)
		M.features = { ui = true, celebrations = true }
		M.SetSavedVariables{ AzerothPrestigeDB = { schema = 2, myChars = {},
			settings = { cel = "broken", sound = { channel = "Music", set = "epic" }, highContrast = 3 } } }
	end)

	it("go back to the default one by one and can be chosen again", function()
		eq(S().Get("cel.duration"), 7.5)
		eq(S().Get("highContrast"), false)
		eq(S().Get("sound.channel"), "SFX")
		eq(S().Get("sound.set"), "epic")
		truthy(S().Set("cel.skip", false))
		eq(S().Get("cel.skip"), false)
	end)
end)

describe("Settings, data of a newer version", function()
	before_boot(function(M)
		M.features = { ui = true }
		M.SetSavedVariables{ AzerothPrestigeDB = { schema = 99, myChars = {}, settings = {} } }
	end)

	it("locks the controls and says why", function()
		local f, holder = open()
		contains(texts(holder), "read-only")
		falsy(f.controls.highContrast:IsEnabled())
		falsy(S().Set("highContrast", true))
		f.controls.highContrast:Click()
		eq(f.controls.highContrast:IsOn(), false)
	end)
end)

describe("Settings, the page", function()
	on()

	it("replaces the placeholder with the cards of M3; without celebrations no card for them", function()
		local f, holder = open()
		deepEq(f.order, { "appearance", "accessibility", "debug" })
		local shown = texts(holder)
		for _, word in ipairs({ "Appearance", "Accessibility", "Debug", "High contrast", "Reduce effects" }) do
			contains(shown, word)
		end
		falsy(shown:find("Celebrations", 1, true) and shown:find("Duration", 1, true))
		falsy(shown:find("Sounds", 1, true))
		falsy(shown:find("coming", 1, true))
		truthy(f.height > 0)
	end)

	it("changes the theme at once", function()
		local f = open()
		f.controls.theme.buttons.aurora:Click()
		eq(T_().Current(), "aurora")
		eq(saved().theme, "aurora")
		f.controls.theme.buttons.nebula:Click()
		eq(T_().Current(), "nebula")
	end)

	it("changes the font source at once", function()
		local f = open()
		eq(T_().fontStatus.Body, "addon")
		f.controls.font.buttons.game:Click()
		eq(T_().fontStatus.Body, "game")
		f.controls.font.buttons.addon:Click()
		eq(T_().fontStatus.Body, "addon")
	end)

	it("switches the animations and the glows at once", function()
		local f = open()
		truthy(NS.Motion.On())
		f.controls.animations:Click()
		falsy(NS.Motion.On())
		local glow = T_().Glow(f.holder, "glow_s", "accent")
		truthy(glow:IsShown())
		f.controls.effects:Click()
		falsy(T_().EffectsOn())
		falsy(glow:IsShown())
	end)

	it("hides and shows the minimap button at once", function()
		local f = open()
		local button = NS.MinimapButton.Button()
		truthy(button:IsShown())
		f.controls.minimap:Click()
		falsy(button:IsShown())
		eq(saved().minimap.hide, true)
		f.controls.minimap:Click()
		truthy(button:IsShown())
	end)

	it("flips a switch with a click on its line", function()
		local f = open()
		f.controls.reduceEffects:GetParent():Click()
		eq(S().Get("reduceEffects"), true)
		truthy(f.controls.reduceEffects:IsOn())
	end)

	it("sets the log level that the diagnostic report lists", function()
		local f = open()
		local function report() return table.concat(NS.Log:DebugLines(), "\n") end
		NS.Log.Clear()
		NS.Log.Info("Test", "a quiet line")
		NS.Log.Warn("Test", "a warning")
		falsy(report():find("a quiet line", 1, true))
		contains(report(), "a warning")
		f.controls.logLevel:Select("debug")
		contains(report(), "a quiet line")
		f.controls.logLevel:Select("error")
		falsy(report():find("a warning", 1, true))
	end)

	it("runs the statistics and the diagnostics from its buttons", function()
		local f = open()
		local ran = {}
		NS.addon:RegisterCommand("stats", function() ran[#ran + 1] = "stats" end, "HELP_STATS")
		NS.addon:RegisterCommand("debug", function() ran[#ran + 1] = "debug" end, "HELP_DEBUG")
		f.statsButton:Click()
		f.debugButton:Click()
		deepEq(ran, { "stats", "debug" })
	end)

	it("shows a change made elsewhere", function()
		local f = open()
		C():Set("account.settings.reduceEffects", true)
		truthy(f.controls.reduceEffects:IsOn())
	end)
end)

describe("Settings in Italian", function()
	before_boot(function(M)
		M.features = { ui = true }
		M.player.locale = "itIT"
	end)

	it("writes the words and the numbers in Italian", function()
		local _, holder = open()
		local shown = texts(holder)
		contains(shown, "Aspetto")
		contains(shown, "Alto contrasto")
		contains(shown, "Riduci effetti")
		eq(S().Seconds(7.5), "7,5")
		eq(S().Seconds(15), "15")
	end)
end)

describe("Settings, celebrations and sounds", function()
	all()

	it("shows the five cards in the order of the specification", function()
		local f = open()
		deepEq(f.order, { "appearance", "celebrations", "sounds", "accessibility", "debug" })
	end)

	it("sets the duration with the slider, in steps of half a second", function()
		local f = open()
		eq(f.durationValue:GetText(), "7.5 s")
		eq(NS.Timeline.Scale(), 1)
		local lo, hi = f.controls["cel.duration"]:GetMinMaxValues()
		eq(lo, 3)
		eq(hi, 15)
		drag(f.controls["cel.duration"], 15)
		eq(S().Get("cel.duration"), 15)
		eq(f.durationValue:GetText(), "15 s")
		eq(NS.Timeline.Scale(), 2)
		drag(f.controls["cel.duration"], 4.5)
		eq(f.durationValue:GetText(), "4.5 s")
		near(NS.Timeline.Scale(), 0.6)
	end)

	it("keeps combat and loading on and locked", function()
		local f = open()
		for _, id in ipairs({ "combat", "loading" }) do
			truthy(f.locked[id]:IsOn(), id)
			falsy(f.locked[id]:IsEnabled(), id)
			f.locked[id]:GetParent():Click()
			truthy(f.locked[id]:IsOn(), id)
		end
		deepEq(saved().cel, nil)
	end)

	it("saves every blocking condition, the skip and the sounds from their controls", function()
		local f = open()
		for _, id in ipairs(C().CEL_CONDITIONS) do
			f.controls["cel.wait." .. id]:Click()
			eq(S().Get("cel.wait." .. id), false, id)
		end
		f.controls["cel.skip"]:Click()
		eq(S().Get("cel.skip"), false)
		f.controls["sound.on"]:Click()
		f.controls["sound.apex"]:Click()
		f.controls["sound.channel"].buttons.Master:Click()
		f.controls["sound.set"].buttons.epic:Click()
		eq(S().Get("sound.on"), false)
		eq(S().Get("sound.apex"), false)
		eq(S().Get("sound.channel"), "Master")
		eq(S().Get("sound.set"), "epic")
	end)

	it("offers the preview: the command of the celebrations exists (M3.9)", function()
		local f = open()
		truthy(f.previewButton:IsEnabled())
		eq(f.previewNote:GetText(), "")
		local ran
		NS.addon:RegisterCommand("celebrate", function(args) ran = table.concat(args, " ") end, "HELP_HELP")
		f:Refresh()
		truthy(f.previewButton:IsEnabled())
		f.previewLevel:Select("legend")
		f.previewButton:Click()
		eq(ran, "test legend")
	end)
end)

describe("Timeline.Scale (Q35)", function()
	it("is duration / 7.5, and 1 for anything outside the setting's range", function()
		near(NS.Timeline.Scale(3), 0.4)
		eq(NS.Timeline.Scale(7.5), 1)
		eq(NS.Timeline.Scale(15), 2)
		eq(NS.Timeline.Scale(2), 1)
		eq(NS.Timeline.Scale(16), 1)
		eq(NS.Timeline.Scale("long"), 1)
		eq(NS.Timeline.Scale(), 1)
	end)
end)

describe("Settings, high contrast (ui-style §8.1)", function()
	on()

	it("swaps the tokens in every theme, one step only, and back", function()
		local theme = T_()
		for _, id in ipairs(theme.ORDER) do
			theme.Set(id)
			local function colour(token) return { theme.Color(token) } end
			local t3, t2 = colour("text-3"), colour("text-2")
			local border, strong = colour("border"), colour("border-strong")
			S().Set("highContrast", true)
			deepEq(colour("text-3"), t2, id)
			deepEq(colour("border-subtle"), border, id)
			deepEq(colour("border"), strong, id)
			S().Set("highContrast", false)
			deepEq(colour("text-3"), t3, id)
			deepEq(colour("border"), border, id)
		end
	end)

	it("repaints what is on the screen and thickens the thin bars", function()
		local f = open()
		local text = NS.Widgets.Text(f.holder, "Body", "text-3")
		local bar = NS.Widgets.ThinBar(f.holder, { width = 100 })
		local tall = NS.Widgets.ThinBar(f.holder, { width = 100, height = 8 })
		local before = { text:GetTextColor() }
		f.controls.highContrast:Click()
		deepEq({ text:GetTextColor() }, { T_().Color("text-2") })
		eq(bar:GetHeight(), 6)
		eq(tall:GetHeight(), 8)
		eq(NS.Widgets.ThinBar(f.holder, { width = 50 }):GetHeight(), 6, "a bar made later")
		f.controls.highContrast:Click()
		deepEq({ text:GetTextColor() }, before)
		eq(bar:GetHeight(), 4)
	end)

	it("uses the high contrast badges, unless the caller says otherwise", function()
		falsy(NS.Badges.Rank(1).highContrast)
		S().Set("highContrast", true)
		truthy(NS.Badges.Rank(1).highContrast)
		truthy(NS.Badges.Category("DEL").texture:find("_hc.tga", 1, true))
		truthy(NS.Badges.Seal("LEGEND").highContrast)
		falsy(NS.Badges.Rank(1, { highContrast = false }).highContrast)
	end)

	it("redraws the profile and labels the voided events of the history", function()
		local now = NS.Compat.Time.Server()
		truthy(NS.Ledger:Record("ADV_QUEST", "q:1", { l = 40, pl = 40 }, { t = now, why = "BOOST:G" }))
		local f = W():Open("profile", "overview")
		local card = f.holders["profile:overview"].profile.cards.ADV
		falsy(card.badge:GetTexture():find("_hc", 1, true))
		S().Set("highContrast", true)
		truthy(card.badge:GetTexture():find("_hc", 1, true))
		W():Select("history")
		local view = f.holders.history.history
		local row = view.table:VisibleRows()[1]
		contains(row.cells.what:GetText(), "VOIDED · Quest completed")
		S().Set("highContrast", false)
		falsy(row.cells.what:GetText():find("VOIDED", 1, true))
		falsy(row.emblem:GetTexture():find("_hc", 1, true))
	end)

	it("is applied from the start after a reload", function()
		S().Set("highContrast", true)
		Mock.Reload()
		truthy(T_().HighContrast())
	end)
end)

describe("Settings in the game's Settings window", function()
	on()

	it("registers one category and builds the page when it is first shown", function()
		eq(#Mock.settingsCategories, 1)
		local category = Mock.settingsCategories[1]
		eq(category.name, "Azeroth Prestige")
		local panel = category.frame
		eq(panel, AzerothPrestigeSettingsPanel)
		falsy(panel:IsShown())
		eq(panel.pager, nil)
		panel:Show()
		eq(panel.page, "general")
		contains(texts(panel), "Appearance")
		panel.pager.buttons.about:Click()
		eq(panel.page, "about")
		contains(texts(panel), "Created and designed by")
		falsy(panel.holders.general:IsShown())
		panel.pager.buttons.general:Click()
		truthy(panel.holders.general:IsShown())
	end)

	it("shows the same settings as the window", function()
		local f = open()
		local panel = AzerothPrestigeSettingsPanel
		panel:Show()
		local other = panel.holders.general.settings
		other.controls.reduceEffects:Click()
		truthy(f.controls.reduceEffects:IsOn())
		f.controls.theme.buttons.aurora:Click()
		eq(other.controls.theme:Active(), "aurora")
	end)

	-- UI/Settings.lua leaves a window of the game's own to ns.Timers:AfterCombat.
	it("after a reload in combat the category waits for the end of the fight", function()
		Mock.SetCombat(true)
		Mock.Reload()
		eq(#Mock.settingsCategories, 0)
		truthy(NS.Timers:Waiting("ui.settings"))
		Mock.SetCombat(false)
		eq(#Mock.settingsCategories, 1)
		falsy(NS.Timers:Waiting("ui.settings"))
	end)

	it("lives without the client's Settings window", function()
		Settings = nil
		eq(NS.Compat.UI.RegisterSettingsPanel(CreateFrame("Frame"), "x"), false)
	end)
end)
