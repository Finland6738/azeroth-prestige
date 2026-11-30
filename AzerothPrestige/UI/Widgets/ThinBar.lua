-- Widget kit, part 4: ThinBar, the progress bar (the Bank's fill, progress and timers): a track of 4 points in surface-3
-- and a flat fill in the accent (Accord's ui-style §9.6).
-- Adapted from Azeroth Accord (UI/Widgets/ThinBar.lua), same owner, GPL-3.0 (ADR 0013). Lua 5.1.
--   bar = Widgets.ThinBar(parent, { height = 4, width = 200 }); bar:SetFraction(0..1); bar:GetFraction()
local _, ns = ...
local Widgets, Theme = ns.Widgets, ns.Theme

Widgets.THIN_BAR_HC = 6

function Widgets.ThinBar(parent, opts)
	opts = opts or {}
	local bar = CreateFrame("Frame", nil, parent)
	local height = opts.height or 4
	bar:SetHeight(height)
	if opts.width then bar:SetWidth(opts.width) end
	bar.track = bar:CreateTexture(nil, "BACKGROUND")
	Theme.Fill(bar.track, "surface-3")
	bar.track:SetAllPoints(bar)
	bar.fill = bar:CreateTexture(nil, "ARTWORK")
	Theme.Fill(bar.fill, "accent")
	bar.fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
	bar.fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
	bar.fraction = 0

	local function paint()
		local w = bar:GetWidth() or 0
		if w <= 1 then w = opts.width or 200 end
		if bar.fraction <= 0 then bar.fill:Hide() else
			bar.fill:SetWidth(math.max(w * bar.fraction, 1))
			bar.fill:Show()
		end
	end
	function bar:SetFraction(f)
		f = tonumber(f) or 0
		self.fraction = math.min(math.max(f, 0), 1)
		paint()
	end
	function bar:GetFraction() return self.fraction end
	bar:SetScript("OnSizeChanged", paint)
	-- the thin bar of 4 points grows to 6 in high contrast (ui-style §8.1)
	if height == 4 then
		Theme.Call(bar, function(self) self:SetHeight(Theme.HighContrast() and Widgets.THIN_BAR_HC or height) end)
	end
	paint()
	return bar
end
