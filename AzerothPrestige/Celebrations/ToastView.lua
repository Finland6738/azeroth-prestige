-- ToastView: level 1, a new division (and the summary of what waited more than 24 hours): a toast of 320 x 64 at the
-- top of the screen, 2 seconds, never in the way (docs/specs/ui-style.md §7.2 and §7.4, SPEC-09 §15.4.1). Lua 5.1. New
-- in Azeroth Prestige.
--
-- in (fade, down 24 points) -> the new pip pops (0 -> 1.3 -> 1) -> a sheen crosses the badge -> hold -> out. No skip:
-- it lasts 2 s and stops nothing. The mouse goes through it, except the summary, whose click opens the Profile when the
-- window exists (switch "ui"). "Reduce effects" removes the pop and the sheen.
local _, ns = ...

local ToastView = { form = "L1" }
ns.CelebrationToast, ns.modules = ToastView, ns.modules or {}
ns.modules.CelebrationToast = ToastView

local Fx = ns.CelebrationFx
local L = ns.L

ToastView.WIDTH, ToastView.HEIGHT, ToastView.TOP, ToastView.BADGE, ToastView.DROP = 320, 64, 96, 40, 24

local toast

-- The place of the new pip on a badge of `size` points (tools/make_badges.py `pips`: 6 across, 4 apart, y = 58 of 64).
function ToastView.PipOffset(count, size)
	local k = size / 64
	local total = count * 6 + (count - 1) * 4
	local x = 32 - total / 2 + 3 + (count - 1) * 10
	return (x - 32) * k, (32 - 58) * k
end

local function build()
	local t = {}
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetSize(ToastView.WIDTH, ToastView.HEIGHT)
	f:SetPoint("TOP", UIParent, "TOP", 0, -ToastView.TOP)
	f:SetFrameStrata("HIGH")
	f:EnableMouse(false)
	f:Hide()
	t.frame = f
	t.fill = Fx.Sheet(f, "rr_fill_16", "BACKGROUND", "cel-surface")
	t.fill:SetAllPoints(f)
	t.fill:SetAlpha(0.92)
	t.ring = Fx.Sheet(f, "rr_ring_16", "BORDER", "family-forge")
	t.ring:SetAllPoints(f)
	t.thick = Fx.Sheet(f, "rr_ring2_16", "BORDER", "family-forge")   -- high contrast (ui-style §8.1)
	t.thick:SetAllPoints(f)
	local holder = CreateFrame("Frame", nil, f)
	holder:SetSize(ToastView.BADGE, ToastView.BADGE)
	holder:SetPoint("LEFT", f, "LEFT", 16, 0)
	t.holder = holder
	t.badge = holder:CreateTexture(nil, "ARTWORK")
	t.badge:SetAllPoints(holder)
	t.pip = Fx.Sheet(holder, "circle", "OVERLAY", "cel-flash", "ADD")
	t.pip:SetSize(7, 7)
	local clip = CreateFrame("Frame", nil, holder)
	clip:SetAllPoints(holder)
	clip:SetClipsChildren(true)
	t.sheen = Fx.Effect(clip, "sheen", "OVERLAY", ToastView.BADGE * 0.5, ToastView.BADGE, nil, "ADD")
	t.sheen:SetPoint("CENTER", clip, "CENTER", -ToastView.BADGE * 0.7, 0)
	t.eyebrow = ns.Theme.NewText(f, "Eyebrow", "cel-text-2")
	t.eyebrow:SetPoint("TOPLEFT", f, "TOPLEFT", 70, -14)
	t.eyebrow:SetWordWrap(false)
	t.title = ns.Theme.NewText(f, "TitleLarge", "cel-text")
	t.title:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 70, 12)
	t.title:SetWordWrap(false)
	t.points = ns.Theme.NewText(f, "Mono", "cel-text-2")
	t.points:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14)
	f:SetScript("OnMouseUp", function()
		if t.summary and ns.MainFrame and ns.Features.On("ui") then ns.MainFrame:Open("profile") end
	end)
	return t
end

-- The toast is built once.
function ToastView.Get()
	toast = toast or build()
	return toast
end

-- Plays a division or a summary on the director (ctx as Stage: tl, reduce, hc, points). Returns the badge shown, or
-- nil and why.
function ToastView.Play(d, celebration, ctx)
	local t = ToastView.Get()
	local P, reduce = ctx.tl.phases, ctx.reduce
	local summary = celebration.level == "summary"
	local item = summary and celebration.best or celebration.main
	local info
	if item then
		local _, rank = ns.CelebrationStage.Ranks(item)
		local why
		info, why = ns.Badges.Rank(rank, { size = ToastView.BADGE })
		if not info then return nil, why end
		t.badge:SetTexture(info.texture)
		t.badge:Show()
		ns.Theme.Tint(t.ring, info.dot)
		ns.Theme.Tint(t.thick, info.dot)
	else
		t.badge:Hide()
		ns.Theme.Tint(t.ring, "cel-demote")
		ns.Theme.Tint(t.thick, "cel-demote")
	end
	t.ring:SetShown(not ctx.hc)
	t.thick:SetShown(ctx.hc == true)
	t.summary = summary
	t.frame:EnableMouse(summary and ns.Features.On("ui") and ns.MainFrame ~= nil)
	if summary then
		t.eyebrow:SetText(L["CEL_AWAY"]:format(celebration.count or 0):upper())
		t.title:SetText(info and L["CEL_AWAY_BEST"]:format(info.label) or "")
		t.points:SetText("")
	else
		local cat = Fx.BadgeCategory(item.cat)
		local name = cat == "GLOBAL" and "Global" or ns.Ladder.CATEGORY_NAMES[cat]
		t.eyebrow:SetText((name .. " · " .. L["CEL_NEW_DIVISION"]):upper())
		t.title:SetText(info.label)
		local more = #(celebration.items or {}) - 1
		t.points:SetText(more > 0 and L["CEL_MORE"]:format(more)
			or L["CEL_PP"]:format(Fx.Points(ctx.points and ctx.points(item) or 0)))
	end
	t.pip:Hide()
	t.sheen:Hide()
	t.frame:SetAlpha(0)
	t.frame:Show()
	d:At(0, function()
		Fx.Alpha(d, t.frame, 0, 1, P["in"][2], "OUT")
		Fx.Move(d, t.frame, 0, -ToastView.DROP, P["in"][2], "OUT", nil, function()
			t.frame:ClearAllPoints()
			t.frame:SetPoint("TOP", UIParent, "TOP", 0, -ToastView.TOP)
		end)
	end)
	t.frame:ClearAllPoints()
	t.frame:SetPoint("TOP", UIParent, "TOP", 0, -ToastView.TOP + ToastView.DROP)
	if not reduce and info and not info.apex and info.pips and info.pips > 0 and not summary then
		local x, y = ToastView.PipOffset(info.pips, ToastView.BADGE)
		t.pip:ClearAllPoints()
		t.pip:SetPoint("CENTER", t.holder, "CENTER", x, y)
		d:At(P.pip[1], function()
			Fx.Alpha(d, t.pip, 0.9, 0, (P.pip[2] - P.pip[1]) * 1.5, "IN")
			Fx.Pop(d, t.pip, 0.01, 1.3, P.pip[2] - P.pip[1])
		end)
	end
	if not reduce then
		d:At(P.sheen[1], function()
			Fx.Alpha(d, t.sheen, 1, 0, P.sheen[2] - P.sheen[1], "IN")
			Fx.Move(d, t.sheen, ToastView.BADGE * 1.4, 0, P.sheen[2] - P.sheen[1], "IN_OUT")
		end)
	end
	d:At(P.out[1], function() Fx.Alpha(d, t.frame, 1, 0, P.out[2] - P.out[1], "IN") end)
	return info
end

function ToastView.Hide()
	if toast then toast.frame:Hide() end
end

function ToastView.Root()
	return toast and toast.frame
end
