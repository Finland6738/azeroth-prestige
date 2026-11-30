-- Adapted from Azeroth Accord (Tests/test_theme.lua), same owner, GPL-3.0 (ADR 0013).
-- UI/Theme.lua, UI/Assets.lua and UI/Motion.lua (M3.2, ui-style §1-§3): the three themes and their tokens, the contrast
-- rules, switching without /reload, the settings, the fonts and the fallback, and the switch "ui" (ADR 0017).

local function Th() return NS.Theme end
local function on() before_boot(function(M) M.features = { ui = true } end) end

local function luminance(c)
	local function channel(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
	return 0.2126 * channel(c[1]) + 0.7152 * channel(c[2]) + 0.0722 * channel(c[3])
end
local function contrast(a, b)
	local la, lb = luminance(a), luminance(b)
	if la < lb then la, lb = lb, la end
	return (la + 0.05) / (lb + 0.05)
end
local function color(id, token) return Th().themes[id][token] end
local function near(a, b, msg) truthy(math.abs(a - b) < 1e-6, msg or (tostring(a) .. " ~= " .. tostring(b))) end
local function hex(id, token, value)
	local c = color(id, token)
	for i = 1, 3 do near(c[i], tonumber(value:sub(i * 2, i * 2 + 1), 16) / 255, id .. " " .. token) end
end
local function texture() return UIParent:CreateTexture(nil, "ARTWORK") end

describe("the themes", function()
	it("are three, Prestige the default (SPEC-11 Q14)", function()
		deepEq(Th().List(), { "prestige", "nebula", "aurora" })
		eq(Th().DEFAULT_THEME, "prestige")
		eq(Th().Current(), "prestige")
		falsy(Th().Has("accord"), "Accord is the sibling's")
		eq(Th().Name("prestige"), "Prestige")
		deepEq(NS.Config.THEMES, Th().List(), "the settings accept exactly these")
	end)

	it("define exactly the tokens of the tables", function()
		local expected = {}
		for _, token in ipairs(Th().TOKENS) do expected[token] = true end
		for id, t in pairs(Th().themes) do
			for token in pairs(expected) do truthy(t[token], id .. " lacks " .. token) end
			for key, value in pairs(t) do
				if type(value) == "table" then truthy(expected[key], id .. " has an unknown token " .. key) end
			end
			for _, token in ipairs(Th().TOKENS) do
				local c = t[token]
				eq(#c, 4, id .. " " .. token)
				for i = 1, 4 do truthy(c[i] >= 0 and c[i] <= 1, id .. " " .. token) end
			end
		end
		falsy(expected["quest-red"], "the quest tokens are Accord's")
	end)

	it("have the values of the spec for Prestige", function()
		hex("prestige", "bg", "#081619")
		hex("prestige", "surface-1", "#0F2226")
		hex("prestige", "text-1", "#EFE9DA")
		hex("prestige", "accent", "#D4A94F")
		hex("prestige", "accent-2", "#B07A3E")
		hex("prestige", "neon", "#7FE3B4")
		hex("prestige", "secondary-container", "#46371F")
		hex("prestige", "toast-accent", "#FF9A3D")
		near(color("prestige", "scrim")[4], 0.72)
		near(color("prestige", "border")[4], 0.14)
	end)

	it("keep Accord's values for Nebula and Aurora", function()
		hex("nebula", "accent", "#FC7E46")
		hex("aurora", "accent", "#0054B6")
		near(color("aurora", "border")[4], 0.13)
		truthy(Th().themes.nebula.dark)
		truthy(Th().themes.prestige.dark)
		falsy(Th().themes.aurora.dark)
	end)

	it("share the family and celebration colours", function()
		for _, token in ipairs(Th().COMMON_TOKENS) do
			for _, id in ipairs({ "nebula", "aurora" }) do deepEq(color(id, token), color("prestige", token), token) end
		end
		hex("prestige", "family-forge", "#F4F4F4")
		hex("prestige", "family-ascension", "#F58A1F")
		hex("prestige", "cel-gold", "#E8C46A")
		hex("prestige", "cel-demote", "#7D8A90")
	end)

	it("answer magenta for an unknown token, so a typo shows", function()
		deepEq({ Th().Color("no-such-token") }, { 1, 0, 1, 1 })
	end)
end)

-- The rules of ui-style §3.2, for every theme.
local RULES = {
	{ { "text-1", "text-2" }, { "bg", "surface-1", "surface-2", "surface-3", "raised" }, 4.5 },
	{ { "text-3" }, { "bg", "surface-1", "surface-2" }, 3 },
	{ { "accent-text" }, { "bg", "surface-1", "surface-2" }, 4.5 },
	{ { "on-accent" }, { "accent" }, 4.5 },
	{ { "ok", "warn", "err" }, { "surface-1" }, 4.5 },
	{ { "ok", "warn", "err" }, { "surface-3", "raised" }, 3 },
	{ { "accent" }, { "bg" }, 3 },
	{ { "on-secondary-container" }, { "secondary-container" }, 4.5 },
	{ { "secondary-container" }, { "surface-1" }, 1.3 },
	{ { "inverse-on-surface" }, { "inverse-surface" }, 4.5 },
	{ { "inverse-surface" }, { "bg" }, 3 },
	{ { "on-error" }, { "err" }, 4.5 },
	{ { "toast-text", "toast-accent" }, { "toast-surface" }, 4.5 },
	{ { "toast-on-accent" }, { "toast-accent" }, 4.5 },
	{ { "cel-text", "cel-text-2" }, { "cel-surface" }, 4.5 },
	{ { "family-forge", "family-noble", "family-crystal", "family-myth", "family-ascension" }, { "family-outline" }, 3 },
}

describe("contrast (ui-style §3.2, §3.3)", function()
	it("meets every rule in every theme", function()
		for id in pairs(Th().themes) do
			for _, rule in ipairs(RULES) do
				for _, front in ipairs(rule[1]) do
					for _, back in ipairs(rule[2]) do
						local ratio = contrast(color(id, front), color(id, back))
						truthy(ratio >= rule[3], ("%s %s on %s = %.2f"):format(id, front, back, ratio))
					end
				end
			end
		end
	end)
end)

describe("with the switches off", function()
	before_boot(function(M) M.features = { ui = false, celebrations = false } end)

	it("makes no font object, listens to nothing and reports nothing", function()
		falsy(NS.Features.On("ui"))
		eq(next(Th().fontObjects), nil)
		eq(_G.AzerothPrestigeFontBody, nil)
		eq(_G.AzerothPrestigeTooltip, nil)
		eq(NS.Bus:ListenerCount("CONFIG_CHANGED"), 0)
		eq(NS.Bus:ListenerCount("THEME_CHANGED"), 0)
		eq(Th().Start(), false)
		for _, section in ipairs(NS.addon.debugSections) do truthy(section.title ~= "Theme") end
		eq(AzerothPrestigeDB.settings.theme, nil, "nothing is written")
	end)

	it("a saved theme stays unread", function()
		truthy(NS.Config:Set("account.settings.theme", "aurora"))
		eq(Th().Current(), "prestige")
	end)

	it("the celebrations switch alone starts the theme too", function()
		NS.Features.celebrations = true
		eq(Th().Start(), true)
		truthy(Th().fontObjects.Body)
	end)
end)

describe("switching without /reload", function()
	on()

	it("recolours every registered region when the setting changes", function()
		local fill, line, label = texture(), texture(), Th().NewText(UIParent, "Body", "accent-text")
		Th().Tint(fill, "surface-1")
		Th().Fill(line, "border")
		local changed = {}
		NS.Bus:On("THEME_CHANGED", function(id) changed[#changed + 1] = id end)
		for _, id in ipairs({ "nebula", "aurora", "prestige" }) do
			truthy(NS.Config:Set("account.settings.theme", id))
			eq(Th().Current(), id)
			deepEq({ fill:GetVertexColor() }, color(id, "surface-1"))
			deepEq(line:GetTexture(), color(id, "border"))
			deepEq({ label:GetTextColor() }, color(id, "accent-text"))
		end
		deepEq(changed, { "nebula", "aurora", "prestige" })
		eq(#Mock.errors, 0)
	end)

	it("Set saves and applies, and refuses an unknown theme", function()
		eq(Th().Set("nebula"), true)
		eq(AzerothPrestigeDB.settings.theme, "nebula")
		eq(Th().Current(), "nebula")
		local ok, why = Th().Set("drago")
		falsy(ok)
		eq(why, "bad value")
		eq(select(2, NS.Config:Set("account.settings.theme", "drago")), "BAD_VALUE")
		eq(select(2, NS.Config:Set("account.settings.font", "comic")), "BAD_VALUE")
		eq(select(2, NS.Config:Set("account.settings.effects", "yes")), "BAD_VALUE")
		eq(AzerothPrestigeDB.settings.theme, "nebula")
	end)

	it("keeps the choice through a /reload", function()
		truthy(Th().Set("aurora"))
		Mock.Reload()
		eq(NS.Theme.Current(), "aurora")
	end)

	it("falls back to Prestige on a damaged value", function()
		AzerothPrestigeDB.settings.theme = "drago"
		Mock.Reload()
		eq(NS.Theme.Current(), "prestige")
	end)

	it("keeps the opacity of a state layer and the alpha of a tint", function()
		local layer, soft = texture(), texture()
		layer:SetAlpha(0.08)
		Th().Ink(layer, "text-1")
		Th().Tint(soft, "accent", 0.5)
		Th().Apply("aurora")
		near(layer:GetAlpha(), 0.08)
		near(select(4, soft:GetVertexColor()), 0.5)
	end)

	it("a region that fails to repaint never stops the others", function()
		local good = texture()
		Th().Call(texture(), function(_, id) if id == "aurora" then error("broken") end end)
		Th().Tint(good, "accent")
		truthy(Th().Apply("aurora"))
		deepEq({ good:GetVertexColor() }, color("aurora", "accent"))
		eq(Th().applyFailures, 1)
	end)

	it("the effects setting hides and shows the glows at once", function()
		local frame = CreateFrame("Frame", nil, UIParent)
		local glow = Th().Glow(frame, "glow_s", "accent")
		truthy(glow:IsShown())
		truthy(NS.Config:Set("account.settings.effects", false))
		falsy(glow:IsShown())
		truthy(NS.Config:Set("account.settings.effects", true))
		truthy(glow:IsShown())
	end)
end)

describe("fonts", function()
	on()

	it("are made from the files of Media/Fonts at login", function()
		for id in pairs(Th().fontSpecs) do
			eq(Th().fontStatus[id], "addon", id)
			truthy(_G[Th().FontName(id)], id)
			truthy(Th().Font(id):GetFont():find("AzerothPrestige\\Media\\Fonts\\", 1, true))
		end
		eq(Th().Font("title-large"), Th().Font("TitleLarge"))
	end)

	it("fall back to the game's font when a file does not load, or on request", function()
		Mock.missingFonts[NS.Assets.fonts.display.path] = true
		eq(Th().SetupFonts("addon"), 4, "the four display sizes (two of them for the celebration ribbons, M3.9)")
		eq(Th().fontStatus.Display, "game")
		eq(Th().fontStatus.Body, "addon")
		truthy(NS.Config:Set("account.settings.font", "game"))
		eq(Th().fontStatus.Body, "game")
	end)

	it("the debug section tells the look", function()
		local lines = table.concat(Th().DebugLines(), "\n")
		contains(lines, "theme prestige")
		local found = false
		for _, section in ipairs(NS.addon.debugSections) do found = found or section.title == "Theme" end
		truthy(found)
	end)
end)

describe("the shapes and the icons", function()
	on()

	it("maps the shape scale to the slices of the media", function()
		eq(Th().ShapeSlice("large"), "rr_fill_16")
		eq(Th().ShapeSlice("small", "ring"), "rr_ring_8")
		eq(Th().ShapeSlice("full"), "pill")
		eq(Th().ShapeSlice("none"), nil)
		local tex = Th().Slice(UIParent, "rr_fill_12", "surface-1")
		deepEq({ tex:GetTextureSliceMargins() }, { 12, 12, 12, 12 })
		for _, radius in ipairs({ 4, 8, 12, 16, 18, 20, 28 }) do
			truthy(NS.Assets.textures["rr_fill_" .. radius])
			truthy(NS.Assets.textures["rr_ring_" .. radius])
		end
	end)

	it("every icon name has its cell, inside the atlas", function()
		local A = NS.Assets
		for name in pairs(A.iconNames) do
			local l, r, t, b = A.IconCoords(name)
			truthy(l and r <= 1 and b <= 1 and l < r and t < b, name)
		end
		for _, glyph in ipairs(A.filledGlyphs) do
			truthy(A.IconCoords(glyph), glyph .. " has an outlined cell too")
			truthy(select(3, A.IconCoords(glyph, true)) ~= select(3, A.IconCoords(glyph))
				or A.IconCoords(glyph, true) ~= A.IconCoords(glyph), glyph)
		end
		eq(A.IconCoords("nope"), nil)
		eq(A.IconText("nope"), "")
		contains(A.IconText("warn", 14), "symbols.tga")
		local tex = texture()
		eq(A.SetIcon(tex, "nope"), false)
		eq(A.SetIcon(tex, "check"), true)
	end)
end)

describe("motion", function()
	on()

	it("animates a fade and settles at the end", function()
		local frame = CreateFrame("Frame", nil, UIParent)
		local done = false
		eq(NS.Motion.Fade(frame, 0.5, 0.2, function() done = true end), true)
		falsy(done)
		Mock.FinishAnimations()
		truthy(done)
		near(frame:GetAlpha(), 0.5)
	end)

	it("finishes at once with animations off", function()
		truthy(NS.Config:Set("account.settings.animations", false))
		local frame = CreateFrame("Frame", nil, UIParent)
		local done = false
		eq(NS.Motion.Fade(frame, 0.25, 0.2, function() done = true end), false)
		truthy(done)
		near(frame:GetAlpha(), 0.25)
	end)
end)
