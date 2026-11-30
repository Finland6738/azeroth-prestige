-- Fx: what the celebration views are made of (docs/specs/ui-style.md §7, SPEC-09 §15.4). Lua 5.1. New in Azeroth
-- Prestige.
--
--   Fx.TEXTURES     the effect textures of tools/make_effects.py (Media/Effects), with their sizes
--   Fx.Director     the clock of one scene: cues at given seconds, paused and resumed with the scene, a ticker of the
--                   Scheduler only while a scene plays (no OnUpdate, SPEC-01 §17)
--   Fx.Alpha ...    one-shot AnimationGroups (alpha, scale, pop, rotation, translation, flipbook) made once per region
--                   and reused; every one is tracked by the director, so a suspended scene pauses them all
--   Fx.Particles    a pool of particle textures with a cap per form; nothing is emitted with "Reduce effects"
--   Fx.NewEmblem    the emblem of a rank: the layers of Badges/Provider (ring, frame, symbol, numeral) in one frame,
--                   with the apex wings and crown
--
-- No frame-by-frame video: every moving part is a texture animated by the game (SPEC-09 §15.4 "Tecnica"). The theme,
-- the badges and the assets load after this file (TOC order), so they are read when a scene is built.
local _, ns = ...

local Fx = {}
ns.CelebrationFx, ns.modules = Fx, ns.modules or {}
ns.modules.CelebrationFx = Fx

local type, ipairs, pairs, max, floor, tostring = type, ipairs, pairs, math.max, math.floor, tostring
local mcos, msin, pi = math.cos, math.sin, math.pi
local insertAt, tsort = table.insert, table.sort

Fx.ROOT = "Interface\\AddOns\\AzerothPrestige\\Media\\Effects\\"
-- name -> { width, height[, flipbook columns, rows] }; tools/make_effects.py draws the same list (check_addon.py
-- compares the folder with it, Tests/test_celebration_views.lua compares this table with the folder).
Fx.TEXTURES = {
	rays = { 256, 256 }, wing = { 256, 256 }, crown = { 256, 128 }, sheen = { 128, 256 }, shock = { 256, 256 },
	aura = { 256, 256 }, vignette = { 256, 256 }, rune = { 32, 32 }, hammer = { 128, 128 }, stream = { 32, 256 }, shard = { 64, 128 },
	flame = { 256, 256, 4, 4 },
	p_spark = { 64, 64, 4, 4 }, p_ember = { 64, 64, 4, 4 }, p_shard = { 64, 64, 4, 4 }, p_star = { 64, 64, 4, 4 },
	p_dust = { 64, 64, 4, 4 }, p_steam = { 64, 64, 4, 4 },
}

-- The path of an effect texture, in the format of the emblem layers (Badges/Provider.LAYER_EXT: one switch for both).
function Fx.Path(name)
	local ext = (ns.Badges and ns.Badges.LAYER_EXT) or ".png"
	return Fx.ROOT .. name .. ext
end

-- "Reduce effects" (account.settings.reduceEffects, ui-style §8.2), read when a scene starts.
function Fx.Reduced()
	return ns.Config ~= nil and ns.Config:Setting("reduceEffects") == true
end

---------------------------------------------------------------------------------------------------------------------
-- Regions
---------------------------------------------------------------------------------------------------------------------
-- A texture of Media/Effects on `parent`, `w` x `h` points, tinted with `token` (nil: as drawn), blend "ADD" or nil.
function Fx.Effect(parent, name, layer, w, h, token, blend, sublevel)
	local tex = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
	tex:SetTexture(Fx.Path(name))
	tex:SetSize(w, h)
	if blend then tex:SetBlendMode(blend) end
	if token then ns.Theme.Tint(tex, token) end
	tex._effect = name
	return tex
end

-- A texture of the shared Media sheet (UI/Assets.lua: blob_radial, circle, rr_fill_8 ...) on `parent`.
function Fx.Sheet(parent, key, layer, token, blend, sublevel)
	local tex
	if ns.Assets.textures[key].slice then
		tex = ns.Theme.Slice(parent, key, nil, layer, nil)
	else
		tex = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
		tex:SetTexture(ns.Assets.textures[key].path)
	end
	if blend then tex:SetBlendMode(blend) end
	if token then ns.Theme.Tint(tex, token) end
	tex._asset = key
	return tex
end

---------------------------------------------------------------------------------------------------------------------
-- The director: the clock of a scene
---------------------------------------------------------------------------------------------------------------------
local Director = {}
Director.__index = Director

Fx.TICK = 0.02            -- seconds between two looks of the director at its clock while a scene plays
Fx.TAG = "Celebrations.scene"

local function clock()
	return ns.Compat.Time.Monotonic() or 0
end

-- A director drives one scene with a ticker of the Scheduler (tag Fx.TAG); nothing runs until Start.
function Fx.Director()
	return setmetatable({ cues = {}, groups = {}, tickers = {}, t = 0, running = false }, Director)
end

-- The ticker runs only while the scene plays and is not paused.
function Director:Tick(on)
	ns.Scheduler.CancelTag(Fx.TAG)
	if on then
		self.last = clock()
		ns.Scheduler.Every(Fx.TICK, function()
			local now = clock()
			local elapsed = now - (self.last or now)
			self.last = now
			self:Advance(elapsed > 0 and elapsed or 0)
		end, Fx.TAG)
	end
end

-- Forgets the cues and stops every animation of the previous scene.
function Director:Reset()
	self:StopAll()
	self.cues, self.tickers, self.t, self.next, self.running, self.paused = {}, {}, 0, 1, false, false
	self:Tick(false)
end

-- fn(d) runs when the clock reaches `at` seconds (cues at the same time run in the order they were added). A cue added
-- while the scene plays takes its place among those still to come.
function Director:At(at, fn)
	self.seq = (self.seq or 0) + 1
	local cue = { at = max(0, at), fn = fn, seq = self.seq }
	if not self.running then
		self.cues[#self.cues + 1] = cue
		return
	end
	local i = max(self.next, 1)
	while self.cues[i] and self.cues[i].at <= cue.at do i = i + 1 end
	insertAt(self.cues, i, cue)
end

-- fn(d, t) runs at every frame while the scene plays (the fill of the noble rite, the Legend aura).
function Director:Every(fn)
	self.tickers[#self.tickers + 1] = fn
end

function Director:Start()
	tsort(self.cues, function(a, b)
		if a.at ~= b.at then return a.at < b.at end
		return a.seq < b.seq
	end)
	self.t, self.next, self.running, self.paused = 0, 1, true, false
	self:Tick(true)
	self:Advance(0)
end

-- Moves the clock on by `elapsed` seconds: the cues that are due run, then the tickers.
function Director:Advance(elapsed)
	if not self.running or self.paused then return end
	self.t = self.t + (elapsed or 0)
	while self.running and self.cues[self.next] and self.cues[self.next].at <= self.t + 1e-6 do
		local cue = self.cues[self.next]
		self.next = self.next + 1
		cue.fn(self)
	end
	if not self.running then return end
	for _, fn in ipairs(self.tickers) do fn(self, self.t) end
end

-- Remembers a group that plays, so Pause, Resume and StopAll reach it.
function Director:Track(group)
	self.groups[group] = true
	return group
end

function Director:Pause()
	if not self.running or self.paused then return end
	self.paused = true
	self:Tick(false)
	for group in pairs(self.groups) do
		if group:IsPlaying() then group:Pause() end
	end
end

-- Goes on from where Pause stopped. `position` (the seconds already played, from the queue) moves the clock when it is
-- ahead: the cues it passes run at once.
function Director:Resume(position)
	if not self.running or not self.paused then return end
	self.paused = false
	for group in pairs(self.groups) do
		if group:IsPlaying() then group:Play() end
	end
	self:Tick(true)
	local ahead = (type(position) == "number" and position > self.t) and (position - self.t) or 0
	self:Advance(ahead)
end

-- Forgets the cues still to come and the tickers (a skip: only the fade out is left to play).
function Director:Clear()
	for i = #self.cues, self.next, -1 do self.cues[i] = nil end
	self.tickers = {}
end

function Director:StopAll()
	for group in pairs(self.groups) do group:Stop() end
	self.groups = {}
end

function Director:Stop()
	self.running = false
	self:Tick(false)
	self:StopAll()
end

---------------------------------------------------------------------------------------------------------------------
-- Animations: one group per region and kind, made once and reused (ui-style §7.1: layers are made once per level)
---------------------------------------------------------------------------------------------------------------------
local groups = setmetatable({}, { __mode = "k" })

local function group(region, kind, build)
	local own = groups[region]
	if not own then own = {}; groups[region] = own end
	local g = own[kind]
	if not g then
		g = { group = region:CreateAnimationGroup() }
		build(g, g.group)
		own[kind] = g
	end
	g.group:Stop()
	return g
end

-- Fades `region` from `from` to `to` in `duration` seconds and leaves it there (shown while above 0).
function Fx.Alpha(d, region, from, to, duration, smoothing)
	local g = group(region, "alpha", function(g, ag)
		g.anim = ag:CreateAnimation("Alpha")
		ag:SetScript("OnFinished", function()
			region:SetAlpha(g.to)
			if g.to <= 0 then region:Hide() end
		end)
	end)
	g.to = to
	region:Show()
	if duration <= 0 then
		region:SetAlpha(to)
		if to <= 0 then region:Hide() end
		return g.group
	end
	region:SetAlpha(from)
	g.anim:SetFromAlpha(from)
	g.anim:SetToAlpha(to)
	g.anim:SetDuration(duration)
	g.anim:SetSmoothing(smoothing or "NONE")
	d:Track(g.group):Play()
	return g.group
end

-- Grows or shrinks `region` from `from` times its size to its own size (a scale animation of the game does not stay:
-- every one here ends at 1). `origin` is a point of the region ("CENTER" by default).
function Fx.Scale(d, region, from, duration, smoothing, origin, fromY)
	local g = group(region, "scale", function(g, ag) g.anim = ag:CreateAnimation("Scale") end)
	g.anim:SetScaleFrom(from, fromY or from)
	g.anim:SetScaleTo(1, 1)
	g.anim:SetDuration(max(duration, 0.01))
	g.anim:SetSmoothing(smoothing or "OUT")
	g.anim:SetOrigin(origin or "CENTER", 0, 0)
	d:Track(g.group):Play()
	return g.group
end

-- A reveal with a bounce: `from` -> `peak` in 70 % of the time, then back to 1 (SPEC-09 §15.4.1: 0.6 -> 1.06 -> 1.0).
-- Without a peak above 1 it is a plain Scale.
function Fx.Pop(d, region, from, peak, duration)
	if not peak or peak <= 1 then return Fx.Scale(d, region, from, duration, "OUT") end
	local g = group(region, "pop", function(g, ag)
		g.up = ag:CreateAnimation("Scale")
		g.up:SetOrder(1)
		g.down = ag:CreateAnimation("Scale")
		g.down:SetOrder(2)
		g.up:SetOrigin("CENTER", 0, 0)
		g.down:SetOrigin("CENTER", 0, 0)
	end)
	-- the transforms of finished animations of a playing group add up: the second one undoes the peak
	g.up:SetScaleFrom(from, from); g.up:SetScaleTo(peak, peak)
	g.up:SetDuration(max(duration * 0.7, 0.01)); g.up:SetSmoothing("OUT")
	g.down:SetScaleFrom(1, 1); g.down:SetScaleTo(1 / peak, 1 / peak)
	g.down:SetDuration(max(duration * 0.3, 0.01)); g.down:SetSmoothing("IN_OUT")
	d:Track(g.group):Play()
	return g.group
end

-- Turns `region` by `radians` (counter-clockwise) around `origin` and back in `back` seconds when given (a hammer
-- blow). `loop` repeats it for ever (the rays).
function Fx.Rotate(d, region, radians, duration, origin, ox, oy, back, loop, smoothing)
	local g = group(region, "rotate", function(g, ag)
		g.turn = ag:CreateAnimation("Rotation")
		g.turn:SetOrder(1)
		g.back = ag:CreateAnimation("Rotation")
		g.back:SetOrder(2)
	end)
	g.turn:SetRadians(radians); g.turn:SetDuration(max(duration, 0.01))
	g.turn:SetOrigin(origin or "CENTER", ox or 0, oy or 0); g.turn:SetSmoothing(smoothing or "NONE")
	g.back:SetRadians(back and -radians or 0); g.back:SetDuration(back or 0.001)
	g.back:SetOrigin(origin or "CENTER", ox or 0, oy or 0); g.back:SetSmoothing("OUT")
	g.group:SetLooping(loop and "REPEAT" or "NONE")
	d:Track(g.group):Play()
	return g.group
end

-- Moves `region` by (dx, dy) in `duration` seconds; `back` seconds to return (a shake, a rise), else it ends where it
-- started (the game does not keep a translation): `stay` keeps the offset by moving the anchor at the end.
function Fx.Move(d, region, dx, dy, duration, smoothing, back, stay)
	local g = group(region, "move", function(g, ag)
		g.go = ag:CreateAnimation("Translation")
		g.go:SetOrder(1)
		g.ret = ag:CreateAnimation("Translation")
		g.ret:SetOrder(2)
		ag:SetScript("OnFinished", function()
			if g.stay then g.stay() end
		end)
	end)
	g.go:SetOffset(dx, dy); g.go:SetDuration(max(duration, 0.01)); g.go:SetSmoothing(smoothing or "OUT")
	g.ret:SetOffset(back and -dx or 0, back and -dy or 0); g.ret:SetDuration(back or 0.001)
	g.ret:SetSmoothing("IN_OUT")
	g.stay = stay
	d:Track(g.group):Play()
	return g.group
end

-- Plays the frames of a flipbook texture (columns x rows of the texture) once in `duration`, or for ever with `loop`.
function Fx.FlipBook(d, region, name, duration, loop)
	local def = Fx.TEXTURES[name]
	local g = group(region, "flip", function(g, ag) g.anim = ag:CreateAnimation("FlipBook") end)
	g.anim:SetFlipBookColumns(def[3]); g.anim:SetFlipBookRows(def[4])
	g.anim:SetFlipBookFrames(def[3] * def[4])
	g.anim:SetFlipBookFrameWidth(0); g.anim:SetFlipBookFrameHeight(0)
	g.anim:SetDuration(max(duration, 0.01))
	g.group:SetLooping(loop and "REPEAT" or "NONE")
	d:Track(g.group):Play()
	return g.group
end

-- A shake of the whole scene: `points` across and back, three times in 0.15 s (SPEC-09: 3 px for a blow, 4 for fire).
-- Not with "Reduce effects".
function Fx.Shake(d, region, points)
	if Fx.Reduced() then return nil end
	return Fx.Move(d, region, points, -points * 0.6, 0.05, "NONE", 0.1)
end

---------------------------------------------------------------------------------------------------------------------
-- Random numbers that are the same at every run (the scenes are deterministic, like the prototype)
---------------------------------------------------------------------------------------------------------------------
function Fx.Random(seed)
	local s = (seed or 1) % 2147483647
	if s <= 0 then s = s + 2147483646 end
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Particles (layer 11): a pool of textures per scene, never more than the cap of the form
---------------------------------------------------------------------------------------------------------------------
local Pool = {}
Pool.__index = Pool

-- A pool of particles on `parent` (a frame centred on the emblem), at most `cap` alive at once.
function Fx.Particles(parent, cap)
	return setmetatable({ parent = parent, cap = cap or 0, free = {}, all = {}, alive = 0, peak = 0, emitted = 0 },
		Pool)
end

function Pool:Reset(cap)
	for _, p in ipairs(self.all) do
		p.tex:Hide()
		p.busy = false
	end
	self.free, self.alive, self.peak, self.emitted = {}, 0, 0, 0
	for _, p in ipairs(self.all) do self.free[#self.free + 1] = p end
	self.cap = cap or self.cap
end

local function particleTexture(pool)
	local p = pool.free[#pool.free]
	if p then
		pool.free[#pool.free] = nil
		return p
	end
	if #pool.all >= pool.cap then return nil end
	local tex = pool.parent:CreateTexture(nil, "OVERLAY", nil, 2)
	tex:SetBlendMode("ADD")
	tex:Hide()
	p = { tex = tex }
	local ag = tex:CreateAnimationGroup()
	p.group = ag
	p.move = ag:CreateAnimation("Translation")
	p.fade = ag:CreateAnimation("Alpha")
	p.fade:SetFromAlpha(1); p.fade:SetToAlpha(0)
	p.flip = ag:CreateAnimation("FlipBook")
	p.flip:SetFlipBookColumns(4); p.flip:SetFlipBookRows(4); p.flip:SetFlipBookFrames(16)
	p.flip:SetFlipBookFrameWidth(0); p.flip:SetFlipBookFrameHeight(0)
	ag:SetScript("OnFinished", function()
		tex:Hide()
		if p.busy then
			p.busy = false
			pool.alive = pool.alive - 1
			pool.free[#pool.free + 1] = p
		end
	end)
	pool.all[#pool.all + 1] = p
	return p
end

-- Schedules a burst on the director (prototype: `burst`). spec = { n, at, spread (seconds over which they are born),
-- x, y (the centre, points from the pool's frame centre), dx, dy (the size of the area they are born in), a0, a1
-- (directions in radians, counter-clockwise from the right), s0, s1 (speed, points per second), g (points per second
-- squared, positive falls), l0, l1 (life in seconds), z0, z1 (radius in points), kind (spark, ember, shard, star,
-- dust, steam), tokens = { theme tokens }, seed }. Nothing with "Reduce effects".
function Pool:Burst(d, spec)
	if Fx.Reduced() or self.cap <= 0 then return 0 end
	local rnd = Fx.Random(spec.seed or 7)
	local n = spec.n or 0
	for _ = 1, n do
		local born = (spec.at or 0) + rnd() * (spec.spread or 0)
		local x = (spec.x or 0) + (rnd() - 0.5) * (spec.dx or 0)
		local y = (spec.y or 0) + (rnd() - 0.5) * (spec.dy or 0)
		local a = (spec.a0 or 0) + rnd() * ((spec.a1 or 2 * pi) - (spec.a0 or 0))
		local s = (spec.s0 or 0) + rnd() * ((spec.s1 or 0) - (spec.s0 or 0))
		local life = (spec.l0 or 1) + rnd() * ((spec.l1 or 1) - (spec.l0 or 1))
		local size = 2 * ((spec.z0 or 2) + rnd() * ((spec.z1 or 2) - (spec.z0 or 2)))
		local tokens = spec.tokens or { "cel-flash" }
		local token = tokens[floor(rnd() * #tokens) + 1]
		d:At(born, function()
			self:Emit(d, spec.kind or "spark", token, x, y, mcos(a) * s * life,
				msin(a) * s * life - 0.5 * (spec.g or 0) * life * life, life, size, (spec.g or 0) > 0)
		end)
	end
	return n
end

-- One particle now; false when the cap is reached.
function Pool:Emit(d, kind, token, x, y, dx, dy, life, size, falls)
	local p = particleTexture(self)
	if not p then return false end
	p.busy = true
	self.alive = self.alive + 1
	self.emitted = self.emitted + 1
	if self.alive > self.peak then self.peak = self.alive end
	local tex = p.tex
	tex:SetTexture(Fx.Path("p_" .. kind))
	ns.Theme.Tint(tex, token)
	tex:SetSize(size, size)
	tex:ClearAllPoints()
	tex:SetPoint("CENTER", self.parent, "CENTER", x, y)
	tex:SetAlpha(1)
	tex:Show()
	p.move:SetOffset(dx, dy); p.move:SetDuration(life); p.move:SetSmoothing(falls and "IN" or "OUT")
	p.fade:SetStartDelay(life * 0.55); p.fade:SetDuration(life * 0.45)
	p.flip:SetDuration(life)
	d:Track(p.group):Play()
	return true
end

function Pool:Alive() return self.alive end

---------------------------------------------------------------------------------------------------------------------
-- The emblem (layers 4-8 of ui-style §7.1)
---------------------------------------------------------------------------------------------------------------------
local Emblem = {}
Emblem.__index = Emblem

-- The category of a celebration item as the badges know it ("GP" is the Global).
function Fx.BadgeCategory(cat)
	return cat == "GP" and "GLOBAL" or cat
end

-- An emblem of `size` points on `parent`: a frame with the four layers, the back glow and, for the apex ranks, the two
-- wings and the crown (made once, shown when needed).
function Fx.NewEmblem(parent, size)
	local e = setmetatable({ size = size }, Emblem)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	e.frame = f
	e.glow = Fx.Sheet(f, "blob_radial", "BACKGROUND", nil, "ADD")
	e.glow:SetSize(size * 1.9, size * 1.9)
	e.glow:SetPoint("CENTER")
	e.layers = {}
	for i = 1, 4 do
		local tex = f:CreateTexture(nil, "ARTWORK", nil, i)
		tex:SetAllPoints(f)
		e.layers[i] = tex
	end
	-- the wings stand out from the emblem's sides and the crown above it (layer 8)
	e.wingR = Fx.Effect(f, "wing", "BORDER", size * 0.95, size * 0.95, "cel-gold")
	e.wingR:SetPoint("LEFT", f, "RIGHT", -size * 0.22, size * 0.12)
	e.wingL = Fx.Effect(f, "wing", "BORDER", size * 0.95, size * 0.95, "cel-gold")
	e.wingL:SetTexCoord(1, 0, 0, 1)
	e.wingL:SetPoint("RIGHT", f, "LEFT", size * 0.22, size * 0.12)
	e.crown = Fx.Effect(f, "crown", "OVERLAY", size * 0.62, size * 0.31, "cel-gold")
	e.crown:SetPoint("BOTTOM", f, "TOP", 0, -size * 0.12)
	e.wingR:Hide(); e.wingL:Hide(); e.crown:Hide()
	return e
end

-- Shows the emblem of `rank` (a ladder step or an apex id) in `category` (or "GP"). Returns the description of
-- Badges.Emblem (name, label, family, apex, ...), or nil and why.
function Emblem:Set(category, rank, glowToken)
	local info, why = ns.Badges.Emblem(Fx.BadgeCategory(category), rank, { highContrast = false })
	if not info then return nil, why end
	for i, tex in ipairs(self.layers) do
		local layer = info.layers[i]
		if layer then
			tex:SetTexture(layer.texture)
			tex:SetTexCoord(0, 1, 0, 1)
			tex:SetDesaturated(false)
			if layer.tint then ns.Theme.Tint(tex, layer.tint) else ns.Theme.Tint(tex, "cel-flash") end
			tex:Show()
		else
			tex:Hide()
		end
	end
	ns.Theme.Tint(self.glow, glowToken or info.dot)
	self.glow:SetAlpha(0.35)
	self.wingR:SetShown(false); self.wingL:SetShown(false); self.crown:SetShown(false)
	self.apex = info.apex
	self.info = info
	return info
end

-- The layer textures (for the fill of the noble rite and the tests).
function Emblem:Layers()
	local out = {}
	for _, tex in ipairs(self.layers) do
		if tex:IsShown() then out[#out + 1] = tex end
	end
	return out
end

-- Greys the emblem (the demotion): every layer desaturated, the ring tinted cel-demote.
function Emblem:Dim(on)
	for i, tex in ipairs(self.layers) do
		tex:SetDesaturated(on and true or false)
		if i == 1 and self.info then ns.Theme.Tint(tex, on and "cel-demote" or self.info.layers[1].tint) end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Texts
---------------------------------------------------------------------------------------------------------------------
-- A text of the celebrations (cel-text or cel-text-2, never the family colour: ui-style §7.2) in a frame of its own,
-- with the plate of high contrast behind it (ui-style §8.1) when `plate` is true: the frame is what fades, so the
-- plate fades with its text. holder:SetText(text), holder.fs is the FontString.
local function setText(holder, text)
	holder.fs:SetText(text)
end

function Fx.Text(parent, font, token, plate)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(1, 20)
	local fs = ns.Theme.NewText(holder, font, token or "cel-text", "OVERLAY")
	fs:SetPoint("CENTER")
	fs:SetJustifyH("CENTER")
	fs:SetWordWrap(false)
	holder.fs, holder.SetText = fs, setText
	if plate then
		local back = Fx.Sheet(holder, "rr_fill_8", "BACKGROUND", "cel-surface")
		local ring = Fx.Sheet(holder, "rr_ring_8", "BORDER", "cel-text-2")
		back:SetPoint("TOPLEFT", fs, "TOPLEFT", -12, 6); back:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 12, -6)
		ring:SetAllPoints(back)
		holder.plate = { back, ring }
		back:Hide(); ring:Hide()
	end
	return holder
end

-- Shows or hides the high-contrast plate of a text.
function Fx.Plate(holder, on)
	for _, region in ipairs(holder.plate or {}) do region:SetShown(on) end
end

-- The ribbon (layer 14): a 9-slice bar in cel-surface with a ring of the family colour (apex: cel-gold), the rank
-- name in the display font. w x h points.
function Fx.Ribbon(parent, w, h, font)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(w, h)
	r.fill = Fx.Sheet(r, "rr_fill_8", "BACKGROUND", "cel-surface")
	r.fill:SetAllPoints(r)
	r.ring = Fx.Sheet(r, "rr_ring_8", "BORDER", "cel-gold")
	r.ring:SetAllPoints(r)
	r.thick = Fx.Sheet(r, "rr_ring2_4", "BORDER", "cel-gold")   -- high contrast: the thicker ring (ui-style §8.1)
	r.thick:SetAllPoints(r)
	r.thick:Hide()
	r.text = ns.Theme.NewText(r, font, "cel-text", "OVERLAY")
	r.text:SetPoint("CENTER", r, "CENTER", 0, 1)
	r.text:SetWordWrap(false)
	return r
end

-- Opens a ribbon: it widens from a square to its width while it fades in; the name comes after 45 % of the time.
function Fx.OpenRibbon(d, ribbon, duration)
	local w, h = ribbon:GetSize()
	Fx.Alpha(d, ribbon, 0, 1, duration * 0.3)
	Fx.Scale(d, ribbon, h / max(w, 1), duration, "OUT", "CENTER", 1)
	ribbon.text:SetAlpha(0)
	d:At(d.t + duration * 0.45, function() Fx.Alpha(d, ribbon.text, 0, 1, duration * 0.4) end)
end

-- "1 234 567": the points with a thin space between thousands (as the prototype).
function Fx.Points(n)
	local s = tostring(floor((n or 0) + 0.5))
	local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (out:gsub("^ ", ""))
end
