-- Rites: the reforging rite of each family (SPEC-09 §15.4, docs/specs/ui-style.md §7.3), played by the material panel
-- (one beat), the family scene (the whole rite) and the apex cinematic (Eternal Ascension). Lua 5.1. New in Azeroth
-- Prestige. The movements and the particles follow the approved prototype (docs/prototypes/celebrations.html, `build`
-- and `riteDraw`).
--
--   FORGE      the hammer strikes three times (one in a panel): sparks with gravity, dust, a 3-point shake, a flash at
--              30 %, the old emblem heats up
--   NOBLE      the molten stream pours, the new emblem fills the mould from the bottom (SetTexCoord), runes light up
--              around the ring, steam rises
--   CRYSTAL    six shards grow from the centre, three coloured refractions turn (ADD), shards of light fly out
--   MYTH       flames rise from below (flipbook), embers rise, a shock wave and a 4-point shake at the end
--   ASCENSION  the rays light up and turn, stars shine; the wings and the crown open at the reveal (Stage)
--
-- "Reduce effects" keeps the tool of the rite and removes particles, flashes, shakes, waves, turning rays and the
-- additive lights (ui-style §8.2).
local _, ns = ...

local Rites = {}
ns.CelebrationRites, ns.modules = Rites, ns.modules or {}
ns.modules.CelebrationRites = Rites

local ipairs, max, min, floor = ipairs, math.max, math.min, math.floor
local mcos, msin, pi = math.cos, math.sin, math.pi
local Fx = ns.CelebrationFx

Rites.FAMILIES = { "FORGE", "NOBLE", "CRYSTAL", "MYTH", "ASCENSION" }
Rites.RUNES, Rites.SHARDS, Rites.FLAMES, Rites.REFRACTIONS = 12, 6, 5, 3

local function smooth(t)
	t = max(0, min(1, t))
	return t * t * (3 - 2 * t)
end

-- Makes the tools of every rite on `stage.center` (an emblem of stage.size points), hidden: once per stage.
function Rites.Build(stage)
	local c, size = stage.center, stage.size
	local R = size / 2
	local tools = {}
	-- forge: the hammer, raised, its pivot right of the emblem; the heat over the old emblem; the light of a blow
	tools.hammer = Fx.Effect(c, "hammer", "OVERLAY", 1.68 * R, 1.68 * R, nil, nil, 3)
	tools.hammer:SetPoint("BOTTOM", c, "CENTER", 1.55 * R, -0.15 * R)   -- the pivot: the middle of the bottom edge
	tools.heat = Fx.Sheet(c, "blob_radial", "OVERLAY", "cel-heat", "ADD", 1)
	tools.heat:SetSize(1.8 * R, 1.8 * R); tools.heat:SetPoint("CENTER")
	tools.strike = Fx.Sheet(c, "blob_radial", "OVERLAY", "cel-spark", "ADD", 4)
	tools.strike:SetSize(2.4 * R, 2.4 * R); tools.strike:SetPoint("CENTER", c, "CENTER", 0.38 * R, 0.45 * R)
	-- noble: the stream from above, the runes around the ring
	tools.stream = Fx.Effect(c, "stream", "OVERLAY", 0.22 * R, 2.6 * R, nil, nil, 3)
	tools.stream:SetPoint("BOTTOM", c, "CENTER", 0, 0.85 * R)
	tools.runes = {}
	for i = 1, Rites.RUNES do
		local a = pi / 2 - (i - 1) * pi / 6
		local rune = Fx.Effect(c, "rune", "OVERLAY", 0.2 * R, 0.2 * R, "cel-rune", "ADD", 2)
		rune:SetPoint("CENTER", c, "CENTER", mcos(a) * 1.18 * R, msin(a) * 1.18 * R)
		rune:SetRotation(a - pi / 2)
		tools.runes[i] = rune
	end
	-- crystal: six shards and three refractions
	tools.shards = {}
	for i = 1, Rites.SHARDS do
		local a = -(pi / 12 + (i - 1) * pi / 3)
		local len = 1.35 * R
		local shard = Fx.Effect(c, "shard", "OVERLAY", 0.3 * R, len, nil, nil, 3)
		local mid = 0.2 * R + len / 2
		shard:SetPoint("CENTER", c, "CENTER", mcos(a) * mid, msin(a) * mid)
		shard:SetRotation(a - pi / 2)
		tools.shards[i] = shard
	end
	tools.refractions = {}
	for i = 1, Rites.REFRACTIONS do
		local ray = Fx.Effect(c, "rays", "BORDER", 6.4 * R, 6.4 * R, "cel-refract-" .. i, "ADD")
		ray:SetPoint("CENTER")
		tools.refractions[i] = ray
	end
	-- myth: flames along the bottom
	tools.flames = {}
	for i = 1, Rites.FLAMES do
		local x = (i - 3) / 2 * 1.05 * R
		local flame = Fx.Effect(c, "flame", "OVERLAY", 0.6 * R, 1.1 * R, nil, "ADD", 3)
		flame:SetPoint("BOTTOM", c, "CENTER", x, -0.95 * R)
		tools.flames[i] = flame
	end
	-- ascension: the rays behind everything (layer 3)
	tools.rays = Fx.Effect(c, "rays", "BACKGROUND", 8 * R, 8 * R, "cel-gold", "ADD", -1)
	tools.rays:SetPoint("CENTER")
	stage.tools = tools
	Rites.Hide(stage)
	return tools
end

-- Hides every tool (a stage is reused).
function Rites.Hide(stage)
	local t = stage.tools
	for _, region in ipairs({ t.hammer, t.heat, t.strike, t.stream, t.rays }) do region:Hide(); region:SetAlpha(1) end
	for _, list in ipairs({ t.runes, t.shards, t.refractions, t.flames }) do
		for _, region in ipairs(list) do region:Hide(); region:SetAlpha(1) end
	end
end

-- The regions of a family's tool, for the tests: { region, ... }.
function Rites.Tools(stage, family)
	local t = stage.tools
	if family == "FORGE" then return { t.hammer } end
	if family == "NOBLE" then
		local out = { t.stream }
		for _, r in ipairs(t.runes) do out[#out + 1] = r end
		return out
	end
	if family == "CRYSTAL" then
		local out = {}
		for _, r in ipairs(t.shards) do out[#out + 1] = r end
		return out
	end
	if family == "MYTH" then return t.flames end
	if family == "ASCENSION" then return { t.rays } end
	return {}
end

-- One blow of the hammer: wind up 0.27 s, strike 0.18 s, back to rest 0.25 s (the strike lands at `beat`).
local function blow(d, hammer)
	local g = hammer._blow
	if not g then
		local ag = hammer:CreateAnimationGroup()
		g = { group = ag, wind = ag:CreateAnimation("Rotation"), hit = ag:CreateAnimation("Rotation"),
			back = ag:CreateAnimation("Rotation") }
		g.wind:SetOrder(1); g.hit:SetOrder(2); g.back:SetOrder(3)
		g.wind:SetRadians(-0.4); g.wind:SetDuration(0.27); g.wind:SetSmoothing("OUT")
		g.hit:SetRadians(1.5); g.hit:SetDuration(0.18); g.hit:SetSmoothing("IN")
		g.back:SetRadians(-1.1); g.back:SetDuration(0.25); g.back:SetSmoothing("OUT")
		hammer._blow = g
	end
	for _, anim in ipairs({ g.wind, g.hit, g.back }) do anim:SetOrigin("BOTTOM", 0, 0) end
	g.group:Stop()
	d:Track(g.group):Play()
end

-- Schedules the rite of `family` on the director. tl = Timeline.Get(...); opts = { beat = true for one beat (the
-- panel), max = the particle cap of the form, reduce, seed }. Returns the times of the blows (forge) for the sounds.
function Rites.Play(stage, d, family, tl, opts)
	opts = opts or {}
	local t, c, R = stage.tools, stage.center, stage.size / 2
	local rite = tl.phases.rite
	if not rite then return {} end
	local rs, re = rite[1], rite[2]
	local rl = re - rs
	local reduce, cap, pool = opts.reduce, opts.max or 0, stage.particles
	local seed = opts.seed or 11
	local beats = {}

	if family == "FORGE" then
		beats = opts.beat and { rs + rl * 0.55 } or { rs + rl * 0.22, rs + rl * 0.5, rs + rl * 0.78 }
		d:At(rs, function() Fx.Alpha(d, t.hammer, 0, 1, 0.15) end)
		if not reduce then
			d:At(rs, function() Fx.Alpha(d, t.heat, 0, 0.35, rl) end)
			d:At(re, function() Fx.Alpha(d, t.heat, 0.35, 0, 0.2) end)
		end
		for i, b in ipairs(beats) do
			d:At(max(rs, b - 0.45), function() blow(d, t.hammer) end)
			if not reduce then
				d:At(b, function()
					Fx.Alpha(d, t.strike, 0.3, 0, 0.22)
					Fx.Shake(d, c, 3)
				end)
			end
			pool:Burst(d, { n = floor(cap / #beats * 0.75), at = b, x = 0.38 * R, y = 0.45 * R, a0 = 0.05 * pi,
				a1 = 0.95 * pi, s0 = 140, s1 = 440, g = 900, l0 = 0.45, l1 = 0.9, z0 = 1.5, z1 = 3, kind = "spark",
				tokens = { "cel-spark", "cel-ember", "cel-star" }, seed = seed + i })
			pool:Burst(d, { n = 4, at = b, x = 0.38 * R, y = 0.4 * R, a0 = 0, a1 = pi, s0 = 10, s1 = 40, l0 = 0.7,
				l1 = 1.1, z0 = 6, z1 = 10, kind = "dust", tokens = { "cel-dust" }, seed = seed + 10 + i })
		end
		d:At(re, function() Fx.Alpha(d, t.hammer, 1, 0, 0.2) end)

	elseif family == "NOBLE" then
		d:At(rs, function()
			Fx.Alpha(d, t.stream, 0, 1, rl * 0.1)
			Fx.Scale(d, t.stream, 0.02, rl * 0.18, "OUT", "TOP", 1)
		end)
		d:At(rs + rl * 0.92, function() Fx.Alpha(d, t.stream, 1, 0, rl * 0.08) end)
		for i, rune in ipairs(t.runes) do
			d:At(rs + rl * (0.2 + (i - 1) * 0.05), function() Fx.Alpha(d, rune, 0, 1, rl * 0.08) end)
			d:At(re, function() Fx.Alpha(d, rune, 1, 0, 0.3) end)
			rune:SetBlendMode(reduce and "BLEND" or "ADD")
		end
		-- the new emblem fills the mould from the bottom while the old one fades to 35 %
		d:At(rs + rl * 0.15, function()
			Fx.Alpha(d, stage.old.frame, 1, 0.35, rl * 0.75)
			Rites.Fill(stage.new, 0)
			stage.new.frame:Show()
			stage.new.frame:SetAlpha(1)
			stage.filling = true
		end)
		d:Every(function(_, now)
			if not stage.filling then return end
			local f = smooth((now - rs - rl * 0.15) / (rl * 0.75))
			Rites.Fill(stage.new, f)
			if f >= 1 then stage.filling = false end
		end)
		pool:Burst(d, { n = floor(cap * 0.7), at = rs + rl * 0.2, spread = rl * 0.75, x = 0, y = -0.2 * R,
			dx = 1.2 * R, a0 = 0.4 * pi, a1 = 0.6 * pi, s0 = 20, s1 = 60, l0 = 0.9, l1 = 1.5, z0 = 5, z1 = 9,
			kind = "steam", tokens = { "cel-steam" }, seed = seed })

	elseif family == "CRYSTAL" then
		for i, shard in ipairs(t.shards) do
			d:At(rs + rl * (0.08 + (i - 1) * 0.08), function()
				Fx.Alpha(d, shard, 0, 0.9, rl * 0.2)
				Fx.Scale(d, shard, 0.05, rl * 0.35, "OUT")
			end)
			d:At(rs + rl * 0.88, function() Fx.Alpha(d, shard, 0.9, 0, rl * 0.12) end)
		end
		if not reduce then
			for i, ray in ipairs(t.refractions) do
				d:At(rs, function()
					Fx.Alpha(d, ray, 0, 0.22, rl * 0.5)
					Fx.Rotate(d, ray, 2 * pi, 18 + i * 3, "CENTER", 0, 0, nil, true)
				end)
				d:At(re, function() Fx.Alpha(d, ray, 0.22, 0, 0.3) end)
			end
		end
		pool:Burst(d, { n = floor(cap * 0.8), at = rs + rl * 0.15, spread = rl * 0.8, dx = 0.6 * R, dy = 0.6 * R,
			a0 = 0, a1 = 2 * pi, s0 = 40, s1 = 160, l0 = 0.5, l1 = 1.0, z0 = 2, z1 = 4, kind = "shard",
			tokens = { "cel-shard", "cel-flash", "cel-refract-3" }, seed = seed })

	elseif family == "MYTH" then
		for i, flame in ipairs(t.flames) do
			flame:SetBlendMode(reduce and "BLEND" or "ADD")
			d:At(rs + (i - 1) * 0.05, function()
				Fx.Alpha(d, flame, 0, 1, rl * 0.15)
				Fx.Scale(d, flame, 0.1, rl * 0.15, "OUT", "BOTTOM", 1)
				Fx.FlipBook(d, flame, "flame", 0.8 + i * 0.07, true)
			end)
			d:At(re, function() Fx.Alpha(d, flame, 1, 0, 0.25) end)
		end
		pool:Burst(d, { n = floor(cap * 0.8), at = rs, spread = rl * 0.95, y = -0.8 * R, dx = 1.6 * R,
			a0 = 0.38 * pi, a1 = 0.62 * pi, s0 = 60, s1 = 170, g = -40, l0 = 0.8, l1 = 1.6, z0 = 1.5, z1 = 3,
			kind = "ember", tokens = { "cel-ember", "cel-spark", "family-myth" }, seed = seed })
		if not reduce then
			d:At(max(rs, re - 0.05), function()
				Fx.Shake(d, c, 4)
				stage:Shock(d)
			end)
		end

	elseif family == "ASCENSION" then
		local charge = tl.phases.charge
		local from = charge and charge[1] or rs
		d:At(from, function()
			Fx.Alpha(d, t.rays, 0, reduce and 0.3 or 0.35, (rs - from) + rl * 0.4)
			if not reduce then Fx.Rotate(d, t.rays, 2 * pi, 25, "CENTER", 0, 0, nil, true) end
		end)
		d:At(re, function() Fx.Alpha(d, t.rays, reduce and 0.3 or 0.35, reduce and 0.3 or 0.2, 0.5) end)
		local W = stage.root:GetWidth() > 0 and stage.root:GetWidth() or 1365
		local H = stage.root:GetHeight() > 0 and stage.root:GetHeight() or 768
		pool:Burst(d, { n = floor(cap * 0.55), at = rs, spread = rl, dx = W * 0.7, dy = H * 0.8, a0 = 0, a1 = 2 * pi,
			s0 = 0, s1 = 12, l0 = 1.2, l1 = 2.4, z0 = 2, z1 = 4.5, kind = "star",
			tokens = { "cel-star", "cel-legend-4", "cel-flash" }, seed = seed })
	end
	return beats
end

-- Shows the bottom `f` (0..1) of an emblem's layers: the mould filled by the noble rite. f = 1 restores them.
function Rites.Fill(emblem, f)
	f = max(0, min(1, f))
	for _, tex in ipairs(emblem.layers) do
		tex:ClearAllPoints()
		if f >= 1 then
			tex:SetAllPoints(emblem.frame)
			tex:SetTexCoord(0, 1, 0, 1)
		else
			tex:SetPoint("BOTTOMLEFT", emblem.frame, "BOTTOMLEFT", 0, 0)
			tex:SetPoint("BOTTOMRIGHT", emblem.frame, "BOTTOMRIGHT", 0, 0)
			tex:SetHeight(max(0.01, emblem.size * f))
			tex:SetTexCoord(0, 1, 1 - f, 1)
		end
	end
	emblem.fill = f
end
