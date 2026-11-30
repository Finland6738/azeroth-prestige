-- DemotionView: an apex rank lost at the weekly reset (SPEC-09 §15.4 "Discesa di un apex", D-49): the form of level 3
-- (a screen dimmed to 0.6), 6 s at the default duration. The emblem goes dark and loses its glow, the wings close, the
-- crown cracks and falls in slow fragments, the emblem of the lower rank forms (1 -> 0.94 -> 1, no bounce), and the
-- ribbon "<apex> lost · now <rank>" (ring cel-demote) with the points missing to take it back. Lua 5.1. New in Azeroth
-- Prestige. The layers are those of Celebrations/Stage.lua. "Reduce effects" removes the fragments (particles) and the
-- shrink.
local _, ns = ...

local DemotionView = { form = "DEMOTION" }
ns.CelebrationDemotion, ns.modules = DemotionView, ns.modules or {}
ns.modules.CelebrationDemotion = DemotionView

local floor, max, ipairs = math.floor, math.max, ipairs
local Fx, Timeline = ns.CelebrationFx, ns.Timeline
local L = ns.L

local stage

function DemotionView.Get()
	stage = stage or ns.CelebrationStage.Build(DemotionView.form)
	return stage
end

-- The points still missing to take back the lost apex: its threshold (x 8 for the Global) minus the points now.
function DemotionView.Missing(item, points)
	for _, apex in ipairs(ns.Ladder.APEX) do
		if apex.id == item.lost then
			local threshold = apex.threshold * (item.cat == "GP" and ns.Ladder.GLOBAL_FACTOR or 1)
			return max(0, threshold - (points or 0))
		end
	end
	return 0
end

function DemotionView.Play(d, celebration, ctx)
	local s = DemotionView.Get()
	local P, reduce = ctx.tl.phases, ctx.reduce
	local item = celebration.main
	local lost, now = ns.CelebrationStage.Ranks(item)
	local cap = reduce and 0 or Timeline.PARTICLES.DEMOTION
	s:Reset(cap)
	local oldInfo, why = s.old:Set(item.cat, lost)
	if not oldInfo then return nil, why end
	local newInfo
	newInfo, why = s.new:Set(item.cat, now)
	if not newInfo then return nil, why end
	s:Contrast(ctx.hc == true)
	local R = s.size / 2
	local e = s.old
	e.glow:SetAlpha(1)
	ns.Theme.Tint(e.glow, "cel-gold")
	e.wingR:Show(); e.wingL:Show(); e.crown:Show()
	e.wingR:SetAlpha(1); e.wingL:SetAlpha(1); e.crown:SetAlpha(1)

	s.root:Show()
	d:At(0, function() Fx.Alpha(d, s.root, 0, 1, P["in"][2], "OUT") end)
	-- it goes dark: the glow falls, the colours go out, the wings close
	local fs, fe = P.fade[1], P.fade[2]
	d:At(fs, function()
		Fx.Alpha(d, e.glow, 1, 0, fe - fs, "IN")
		Fx.Alpha(d, e.wingR, 1, 0, fe - fs, "IN")
		Fx.Alpha(d, e.wingL, 1, 0, fe - fs, "IN")
		if not reduce then
			Fx.Rotate(d, e.wingR, -0.44, fe - fs, "LEFT", 0, 0, 0.01)
			Fx.Rotate(d, e.wingL, 0.44, fe - fs, "RIGHT", 0, 0, 0.01)
		end
	end)
	d:At(fs + (fe - fs) * 0.4, function() e:Dim(true) end)
	-- it cracks: the crown breaks and falls in fragments
	local cs, ce = P.crack[1], P.crack[2]
	d:At(cs + (ce - cs) * 0.3, function() Fx.Alpha(d, e.crown, 1, 0, reduce and (ce - cs) * 0.5 or 0.1) end)
	s.particles:Burst(d, { n = floor(cap * 0.3), at = cs + (ce - cs) * 0.3, spread = 0.3, x = 0, y = 1.15 * R,
		dx = 0.8 * R, a0 = 0.25 * math.pi, a1 = 0.75 * math.pi, s0 = 20, s1 = 45, g = 260, l0 = 1.2, l1 = 1.6,
		z0 = 3, z1 = 5, kind = "shard", tokens = { "cel-demote" }, seed = 3 })
	-- it re-forms in the rank below
	local rs, re = P.reform[1], P.reform[2]
	d:At(rs, function() Fx.Alpha(d, e.frame, 1, 0, (re - rs) * 0.5) end)
	d:At(rs + (re - rs) * 0.3, function()
		s.new.frame:Show()
		s.new.glow:SetAlpha(0.25)
		Fx.Alpha(d, s.new.frame, 0, 1, (re - rs) * 0.7, "OUT")
		if not reduce then Fx.Scale(d, s.new.frame, 0.94, (re - rs) * 0.7, "IN_OUT") end
	end)
	-- the ribbon and what it takes to come back
	local ts, te = P.text[1], P.text[2]
	s.ribbon.text:SetText(L["CEL_DEMOTED"]:format(oldInfo.name, newInfo.label):upper())
	ns.Theme.Tint(s.ribbon.ring, "cel-demote")
	ns.Theme.Tint(s.ribbon.thick, "cel-demote")
	d:At(ts, function() Fx.OpenRibbon(d, s.ribbon, (te - ts) * 0.6) end)
	local missing = DemotionView.Missing(item, ctx.points and ctx.points(item) or 0)
	if missing > 0 then
		s.line:SetText(L["CEL_REGAIN"]:format(Fx.Points(missing)))
		d:At(ts + (te - ts) * 0.3, function() Fx.Alpha(d, s.line, 0, 1, (te - ts) * 0.5, "OUT") end)
	end
	if ctx.skip then d:At(Timeline.SKIP_AFTER, function() Fx.Alpha(d, s.skip, 0, 0.7, 0.3) end) end
	d:At(P.out[1], function() Fx.Alpha(d, s.root, 1, 0, P.out[2] - P.out[1], "IN") end)
	return newInfo
end

function DemotionView.Hide()
	if stage then stage:Hide() end
end

function DemotionView.Root()
	return stage and stage.root
end
