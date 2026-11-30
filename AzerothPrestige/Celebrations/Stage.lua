-- Stage: the layers and the sequence shared by the material panel (L2), the family scene (L3), the apex cinematic (L4,
-- Legend) and the demotion (docs/specs/ui-style.md §7.1-§7.2, SPEC-09 §15.4 and §15.4.1). Lua 5.1. New in Azeroth
-- Prestige. The views (PanelView, SceneView, CinematicView, DemotionView) each own one stage of their form, built the
-- first time it is shown and reused (ui-style §7.1).
--
-- The sequence of a promotion: in -> charge (the old emblem pulses twice and lights up; an apex rises 18 points and the
-- rays light up) -> the rite of the new family (Celebrations/Rites.lua) -> flash (from L3 also the shock wave and the
-- burst of particles) -> reveal (0.6 -> 1.06 -> 1.0; L3 the family ring closes in; apex the wings and the crown open;
-- Legend the iridescent aura) -> sheen -> ribbon -> text (L4: the phrase, then the Hall of Prestige) -> hold -> out.
-- "Reduce effects" replaces the flash with a cross-fade of 0.2 s and the bounce with 0.9 -> 1.0, and removes particles,
-- shakes, waves, sheen, turning rays and the colour cycle of Legend (ui-style §8.2); the times stay the same.
local _, ns = ...

local Stage = {}
ns.CelebrationStage, ns.modules = Stage, ns.modules or {}
ns.modules.CelebrationStage = Stage

local type, ipairs, max, min, floor = type, ipairs, math.max, math.min, math.floor
local Fx, Rites, Timeline = ns.CelebrationFx, ns.CelebrationRites, ns.Timeline
local L = ns.L

-- Geometry of each form (ui-style §7.2): the strata, the emblem in points, the ribbon { w, h, font, below } (below = its
-- centre under the emblem's, in emblem radii), how far above the screen centre the emblem stands, the scrim, the mouse.
Stage.FORMS = {
	L2 = { strata = "DIALOG", emblem = 128, ribbon = { 300, 44, "Display18", 1.55 }, rise = 120, veil = true,
		skipBelow = 170 },
	L3 = { strata = "DIALOG", emblem = 192, ribbon = { 360, 52, "Display", 1.55 }, rise = 20, scrim = 0.6,
		skipBelow = 230 },
	L4 = { strata = "FULLSCREEN_DIALOG", emblem = 256, ribbon = { 440, 64, "Display28", 1.75 }, rise = 40,
		scrim = 0.75, vignette = true, mouse = true },
	LEGEND = { strata = "FULLSCREEN_DIALOG", emblem = 288, ribbon = { 440, 64, "Display28", 1.75 }, rise = 60,
		scrim = 0.75, vignette = true, mouse = true },
	DEMOTION = { strata = "DIALOG", emblem = 192, ribbon = { 420, 52, "Display18", 1.55 }, rise = 20, scrim = 0.6,
		skipBelow = 230 },
}
Stage.EXTRAS = 4          -- the other promotions of a combined celebration shown as badges under the ribbon (ui-style §7.4)
Stage.EXTRA_SIZE = 48
Stage.LEGEND_CYCLE = 0.4  -- seconds per colour of Legend's aura

local APEX_INDEX = {}
for i, apex in ipairs(ns.Ladder.APEX) do APEX_INDEX[apex.id] = i end

-- The ranks of an item of the queue: the one left and the one reached (a step or an apex id). An apex entered from the
-- ladder comes from its top step; a demotion goes from the lost apex to the rank held now.
function Stage.Ranks(item)
	if item.lost then return item.lost, item.apex or item.to end
	if item.apex then
		local i = APEX_INDEX[item.apex] or 1
		return i > 1 and ns.Ladder.APEX[i - 1].id or ns.Ladder.STEPS, item.apex
	end
	return item.from, item.to
end

local Proto = {}
Proto.__index = Proto

local function region(parent, w, h)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(w, h)
	return f
end

-- Builds the stage of a form, hidden.
function Stage.Build(form)
	local cfg = Stage.FORMS[form]
	local size = cfg.emblem
	local R = size / 2
	local s = setmetatable({ form = form, cfg = cfg, size = size }, Proto)
	local root = CreateFrame("Frame", nil, UIParent)
	root:SetAllPoints(UIParent)
	root:SetFrameStrata(cfg.strata)
	root:EnableMouse(cfg.mouse == true)   -- the cinematic takes the mouse (a click does nothing); the others let it through
	root:Hide()
	s.root = root
	-- layer 1: the scrim (and the vignette of the cinematic)
	s.scrim = root:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.scrim:SetAllPoints(root)
	ns.Theme.Fill(s.scrim, "cel-scrim", cfg.scrim or 0)
	s.scrim:SetShown(cfg.scrim ~= nil)
	if cfg.vignette then
		s.vignette = Fx.Effect(root, "vignette", "BACKGROUND", 256, 256, "cel-scrim", nil, -7)
		s.vignette:ClearAllPoints()
		s.vignette:SetAllPoints(root)
	end
	-- the centre of the emblem: every other layer is placed from it
	local center = region(root, size, size)
	center:SetPoint("CENTER", root, "CENTER", 0, cfg.rise)
	s.center = center
	if cfg.veil then
		s.veil = Fx.Sheet(center, "blob_radial", "BACKGROUND", "cel-surface", nil, -6)
		s.veil:SetSize(520, 520)
		s.veil:SetPoint("CENTER", center, "CENTER", 0, -30)
		s.veil:SetAlpha(0.7)
	end
	s.particles = Fx.Particles(center, 0)
	-- layers 2-8: the two emblems (glow, ring, frame, symbol, numeral, wings, crown)
	s.old = Fx.NewEmblem(center, size)
	s.old.frame:SetPoint("CENTER")
	s.new = Fx.NewEmblem(center, size)
	s.new.frame:SetPoint("CENTER")
	-- layer 9: the rite tools; layer 3 (the rays) is among them
	Rites.Build(s)
	-- the ring of the family that closes in (L3), the aura of Legend
	s.ring = Fx.Effect(center, "shock", "ARTWORK", 1.27 * size, 1.27 * size, "family-forge", nil, 6)
	s.ring:SetPoint("CENTER")
	s.aura = Fx.Effect(center, "aura", "BORDER", 1.6 * size, 1.6 * size, "cel-legend-1", "ADD")
	s.aura:SetPoint("CENTER")
	-- layer 10: the sheen, a band crossing the new emblem inside a frame that clips it
	local clip = region(s.new.frame, size, size)
	clip:SetPoint("CENTER")
	clip:SetClipsChildren(true)
	s.sheen = Fx.Effect(clip, "sheen", "OVERLAY", size * 0.5, size, nil, "ADD", 7)
	s.sheen:SetPoint("CENTER", clip, "CENTER", -0.7 * size, 0)
	-- layers 12 and 13: the shock wave and the flash
	s.shock = Fx.Effect(center, "shock", "OVERLAY", 2.27 * size, 2.27 * size, "cel-flash", nil, 5)
	s.shock:SetPoint("CENTER")
	local flash = (form == "L4" or form == "LEGEND") and 5 or 2.6
	s.flash = Fx.Sheet(center, "blob_radial", "OVERLAY", "cel-flash", "ADD", 6)
	s.flash:SetSize(flash * size, flash * size)
	s.flash:SetPoint("CENTER")
	-- layer 14: the ribbon
	local rb = cfg.ribbon
	s.ribbon = Fx.Ribbon(center, rb[1], rb[2], rb[3])
	s.ribbon:SetPoint("CENTER", center, "CENTER", 0, -R * rb[4])
	-- layer 15: the texts
	s.eyebrow = Fx.Text(center, "Eyebrow", "cel-text-2", true)
	s.eyebrow:SetPoint("BOTTOM", center, "TOP", 0, R * 0.3)
	s.dot = Fx.Sheet(center, "circle", "OVERLAY", "family-forge", nil, 3)
	s.dot:SetSize(10, 10)
	s.dot:SetPoint("RIGHT", s.eyebrow.fs, "LEFT", -8, 0)
	s.dotRing = Fx.Sheet(center, "circle", "OVERLAY", "family-outline", nil, 2)
	s.dotRing:SetSize(14, 14)
	s.dotRing:SetPoint("CENTER", s.dot, "CENTER")
	s.line = Fx.Text(center, (form == "L4" or form == "LEGEND") and "TitleLarge" or "H1", "cel-text", true)
	s.line:SetPoint("TOP", s.ribbon, "BOTTOM", 0, -16)
	s.more = Fx.Text(center, "Small", "cel-text-2", false)
	s.extras = {}
	for i = 1, Stage.EXTRAS do
		local badge = center:CreateTexture(nil, "OVERLAY")
		badge:SetSize(Stage.EXTRA_SIZE, Stage.EXTRA_SIZE)
		badge:SetPoint("TOP", s.line, "BOTTOM", (i - (Stage.EXTRAS + 1) / 2) * (Stage.EXTRA_SIZE + 8), -10)
		s.extras[i] = badge
	end
	s.more:SetPoint("TOP", s.line, "BOTTOM", 0, -16 - Stage.EXTRA_SIZE)
	s.hall = Fx.Text(center, "H1", "cel-gold", true)
	s.hall:SetPoint("TOP", s.line, "BOTTOM", 0, -26)
	s.hallLine = Fx.Text(center, "MonoMedium", "cel-text-2", false)
	s.hallLine:SetPoint("TOP", s.hall, "BOTTOM", 0, -8)
	-- layer 16: "Skip [ESC]"
	s.skip = Fx.Text(root, "Small", "cel-text-2", false)
	if cfg.skipBelow then
		s.skip:SetPoint("CENTER", center, "CENTER", 0, -cfg.skipBelow)
	else
		s.skip:SetPoint("BOTTOM", root, "BOTTOM", 0, 24)
	end
	s.skip:SetText(L["CEL_SKIP"])
	return s
end

-- Everything back to its first state (a stage is reused): hidden, in place, not animated.
function Proto:Reset(cap)
	local s = self
	for _, r in ipairs({ s.flash, s.shock, s.ring, s.aura, s.sheen, s.eyebrow, s.dot, s.dotRing, s.line, s.more,
		s.hall, s.hallLine, s.skip, s.ribbon }) do
		r:Hide()
		r:SetAlpha(0)
	end
	for _, badge in ipairs(s.extras) do badge:Hide() end
	for _, fs in ipairs({ s.eyebrow, s.line, s.hall }) do Fx.Plate(fs, false) end
	Rites.Hide(s)
	Rites.Fill(s.new, 1)
	s.filling = false
	s.old.frame:ClearAllPoints(); s.old.frame:SetPoint("CENTER")
	s.old.frame:SetAlpha(1); s.old.frame:Show()
	s.new.frame:SetAlpha(0); s.new.frame:Hide()
	s.old:Dim(false); s.new:Dim(false)
	s.particles:Reset(cap)
	s.root:SetAlpha(0)
end

-- The shock wave (layer 12): a thin ring from 0.3 to 2 emblem radii in 0.6 s (also the end of the myth rite).
function Proto:Shock(d)
	Fx.Alpha(d, self.shock, 1, 0, 0.6, "IN")
	Fx.Scale(d, self.shock, 0.15, 0.6, "OUT")
end

-- Shows the high-contrast plates and the thick ribbon ring (ui-style §8.1).
function Proto:Contrast(on)
	for _, fs in ipairs({ self.eyebrow, self.line, self.hall }) do Fx.Plate(fs, on) end
	self.ribbon.thick:SetShown(on)
	self.ribbon.ring:SetShown(not on)
end

-- Fades a text in at `at` for `duration` seconds.
local function textIn(d, fs, at, duration)
	d:At(at, function() Fx.Alpha(d, fs, 0, 1, duration, "OUT") end)
end

-- The other promotions of a combined celebration: badges under the line and "+N" (ui-style §7.4).
local function extras(self, d, celebration, at, duration)
	local items = celebration.items or {}
	if #items < 2 then return 0 end
	for i = 2, min(#items, Stage.EXTRAS + 1) do
		local _, rank = Stage.Ranks(items[i])
		local badge = ns.Badges.Rank(rank, { size = Stage.EXTRA_SIZE })
		local tex = self.extras[i - 1]
		if badge then
			tex:SetTexture(badge.texture)
			d:At(at, function() Fx.Alpha(d, tex, 0, 1, duration) end)
		end
	end
	self.more:SetText(L["CEL_MORE"]:format(#items - 1))
	textIn(d, self.more, at, duration)
	return #items - 1
end

-- Plays a promotion (L2, L3, L4, Legend) on the director. ctx = { tl (Timeline.Get), reduce, hc, skip (the hint is
-- shown), points = function(item) -> PP }. Returns the description of the new emblem (Badges.Emblem), or nil and why.
function Proto:Play(d, celebration, ctx)
	local s, tl, reduce = self, ctx.tl, ctx.reduce
	local P = tl.phases
	local main = celebration.main
	local fromRank, toRank = Stage.Ranks(main)
	local cap = reduce and 0 or (Timeline.PARTICLES[self.form] or 0)
	self:Reset(cap)
	local newInfo, why = s.new:Set(main.cat, toRank)
	if not newInfo then return nil, why end
	local oldInfo
	oldInfo, why = s.old:Set(main.cat, fromRank)
	if not oldInfo then return nil, why end
	self:Contrast(ctx.hc == true)
	local apex = self.form == "L4" or self.form == "LEGEND"
	local family = newInfo.family
	local token = apex and "cel-gold" or newInfo.dot
	local R = self.size / 2
	s.old.glow:SetAlpha(0.3)

	-- in: the whole scene fades in (the scrim with it)
	s.root:Show()
	d:At(0, function() Fx.Alpha(d, s.root, 0, 1, P["in"][2] - P["in"][1], "OUT") end)

	-- charge: two pulses and the glow; an apex rises 18 points
	local cs, ce = P.charge[1], P.charge[2]
	d:At(cs, function() Fx.Alpha(d, s.old.glow, 0.3, 1, ce - cs) end)
	if not reduce then
		d:At(cs, function() Fx.Scale(d, s.old.frame, 1.05, (ce - cs) / 2, "IN_OUT") end)
		d:At(cs + (ce - cs) / 2, function() Fx.Scale(d, s.old.frame, 1.05, (ce - cs) / 2, "IN_OUT") end)
	end
	if apex then
		d:At(cs, function()
			Fx.Move(d, s.old.frame, 0, 18, ce - cs, "OUT", nil, function()
				s.old.frame:ClearAllPoints()
				s.old.frame:SetPoint("CENTER", s.center, "CENTER", 0, 18)
			end)
		end)
		d:At(P.rite[1], function() Fx.Alpha(d, s.old.frame, 1, 0.3, P.rite[2] - P.rite[1]) end)
	end

	-- the rite of the family reached
	local beats = Rites.Play(s, d, family, tl, { beat = self.form == "L2", max = cap, reduce = reduce,
		seed = 17 + (celebration.id or 0) })

	-- flash, shock wave, burst; or the cross-fade of "Reduce effects"
	local fs, fe = P.flash[1], P.flash[2]
	local revealAt = fs + (fe - fs) * 0.5
	local rs, re = P.reveal[1], P.reveal[2]
	if reduce then
		d:At(fs, function()
			Fx.Alpha(d, s.old.frame, s.old.frame:GetAlpha(), 0, 0.2)
			Fx.Alpha(d, s.new.frame, 0, 1, 0.2)
			Fx.Scale(d, s.new.frame, 0.9, re - fs, "OUT")
		end)
	else
		d:At(fs, function() Fx.Alpha(d, s.flash, 0, apex and 0.95 or 0.8, (fe - fs) / 2, "OUT") end)
		d:At(fs + (fe - fs) / 2, function() Fx.Alpha(d, s.flash, apex and 0.95 or 0.8, 0, (fe - fs) / 2 + 0.2, "IN") end)
		if self.form ~= "L2" then
			ns.Theme.Tint(s.shock, token)
			d:At(fs, function() s:Shock(d) end)
		end
		s.particles:Burst(d, { n = floor(cap * 0.4), at = fs, a0 = 0, a1 = 2 * math.pi, s0 = 120, s1 = 380,
			g = family == "FORGE" and 500 or 0, l0 = 0.5, l1 = 1.1, z0 = 1.5, z1 = 3.5,
			kind = family == "CRYSTAL" and "shard" or "spark",
			tokens = family == "ASCENSION" and { "cel-legend-4", "cel-flash", "family-ascension" }
				or { "cel-flash", newInfo.dot }, seed = 5 })
		d:At(revealAt, function()
			s.old.frame:Hide()
			s.new.frame:Show()
			s.new.frame:SetAlpha(1)
			Fx.Pop(d, s.new.frame, 0.6, 1.06, re - revealAt)
		end)
	end
	d:At(revealAt, function() s.new.glow:SetAlpha(0.6) end)

	-- the reveal: the family ring (L3), the wings and the crown (apex), Legend's aura
	if self.form == "L3" then
		ns.Theme.Tint(s.ring, newInfo.dot)
		d:At(rs, function()
			Fx.Alpha(d, s.ring, 0, 1, re - rs, "OUT")
			Fx.Scale(d, s.ring, 1.6 / 1.12, re - rs, "OUT")
		end)
	end
	if apex then
		d:At(rs, function()
			local e = s.new
			Fx.Alpha(d, e.wingR, 0, 1, re - rs, "OUT")
			Fx.Alpha(d, e.wingL, 0, 1, re - rs, "OUT")
			Fx.Rotate(d, e.wingR, -0.44, 0.01, "LEFT", 0, 0, re - rs)
			Fx.Rotate(d, e.wingL, 0.44, 0.01, "RIGHT", 0, 0, re - rs)
		end)
		d:At(rs + (re - rs) * 0.3, function()
			Fx.Alpha(d, s.new.crown, 0, 1, (re - rs) * 0.7, "OUT")
			Fx.Scale(d, s.new.crown, 0.6, (re - rs) * 0.7, "OUT", "BOTTOM")
		end)
	end
	if self.form == "LEGEND" then
		ns.Theme.Tint(s.aura, "cel-legend-1")
		d:At(rs, function() Fx.Alpha(d, s.aura, 0, 0.8, re - rs, "OUT") end)
		if not reduce then
			local shown = 1
			d:Every(function(_, now)
				if now < rs then return end
				local i = floor((now - rs) / Stage.LEGEND_CYCLE) % 4 + 1
				if i ~= shown then
					shown = i
					ns.Theme.Tint(s.aura, "cel-legend-" .. i)
				end
			end)
		end
	end
	if not reduce then
		d:At(re, function()
			Fx.Alpha(d, s.sheen, 1, 0, 0.6, "IN")
			Fx.Move(d, s.sheen, 1.4 * self.size, 0, 0.6, "IN_OUT")
		end)
	end

	-- the ribbon, the texts, the Hall of Prestige
	local label = newInfo.label
	s.ribbon.text:SetText(label:upper())
	ns.Theme.Tint(s.ribbon.ring, token)
	ns.Theme.Tint(s.ribbon.thick, token)
	d:At(P.ribbon[1], function() Fx.OpenRibbon(d, s.ribbon, P.ribbon[2] - P.ribbon[1]) end)
	local points = ctx.points and ctx.points(main) or 0
	local textPhase = P.text or P.phrase
	local ts, te = textPhase[1], textPhase[2]
	if apex then
		s.line:SetText(L["CEL_APEX_" .. newInfo.rank])
		textIn(d, s.line, ts, te - ts)
		s.hall:SetText(L["CEL_HALL"])
		s.hallLine:SetText(L["CEL_HALL_LINE"]:format(newInfo.name, Fx.Points(points)))
		textIn(d, s.hall, P.hall[1], P.hall[2] - P.hall[1])
		textIn(d, s.hallLine, P.hall[1], P.hall[2] - P.hall[1])
	else
		local category = newInfo.categoryName
		if self.form == "L3" then
			s.eyebrow:SetText(L["CEL_NEW_FAMILY"]:format(newInfo.familyName):upper())
			ns.Theme.Tint(s.dot, newInfo.dot)
			textIn(d, s.dot, ts, te - ts)
			textIn(d, s.dotRing, ts, te - ts)
		else
			s.eyebrow:SetText(category:upper())
		end
		s.line:SetText(L["CEL_LINE"]:format(category, label, Fx.Points(points)))
		textIn(d, s.eyebrow, ts, te - ts)
		textIn(d, s.line, ts, te - ts)
	end
	extras(self, d, celebration, ts, te - ts)

	-- "Skip [ESC]" after 2 real seconds, then the way out
	if ctx.skip then d:At(Timeline.SKIP_AFTER, function() Fx.Alpha(d, s.skip, 0, 0.7, 0.3) end) end
	d:At(P.out[1], function() Fx.Alpha(d, s.root, 1, 0, P.out[2] - P.out[1], "IN") end)
	self.beats = beats
	return newInfo
end

-- Hides the stage at once (stop, suspend for good, end).
function Proto:Hide()
	self.root:Hide()
	self.particles:Reset()
end

-- Fades the stage out in `seconds` (a skip: SPEC-09 §15.4.1, 0.3 s), then hides it.
function Proto:FadeOut(d, seconds)
	Fx.Alpha(d, self.root, self.root:GetAlpha(), 0, seconds, "IN")
end
