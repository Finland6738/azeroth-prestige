-- Badges/Overlay: the badge drawn over a frame of the game, shared by the nameplates, the portraits of target and focus
-- and the group frames (SPEC-08 §14.3, §14.4, ui-style.md §6, M4.9). Lua 5.1. New in Azeroth Prestige.
--
--   [Global rank]  [category emblem][category rank]
--
--   Overlay.Wanted(setting) -> boolean        whether the surface of that setting ("badge.show.plates") shows badges
--   Overlay.New(owner, anchor, place) -> overlay | nil, "LOCKED" | "REFUSED"
--       owner = the frame of the game that carries it, anchor = the frame or region it stands on (often the same),
--       place = { size = points at scale 1, single = true (one icon, the Global when there is one),
--                 At = fn() -> { point, pointOfTheAnchor, x, y } }
--   overlay:Paint(global, category, rank) -> true | false (locked: nothing changed)    what Viewer.Shown answers
--   overlay:Blank()                            draws nothing; allowed at any moment
--   Overlay.Listen(fn)                         fn(key): that player may show something else; fn(nil): everybody may
--   Overlay.WhenCalm(key, fn) -> wait          wait(): fn() a moment after the end of the fight, once
--   Overlay.Hear({ EVENT = fn })               the events of the game of a surface
--
-- The rule of the protected frames (SPEC-01 §9.6) is here, in one place: an overlay is made, anchored and sized only when
-- Compat.UI.MayTouch says so, so never in combat on a frame the game protects. It is a child of its owner, which hides,
-- moves and scales it with no call of ours, and it is never shown nor hidden: one with empty textures draws nothing.
-- Emptying a texture of ours touches no frame, so a badge that no longer belongs to who is there goes away in combat too.
-- Nothing is written on a frame of the game, and none of its functions is replaced. An overlay does not take the mouse.
-- Nothing moves, so "reduce effects" has nothing to take away.
local _, ns = ...
local Overlay = {}
Overlay.__index = Overlay
ns.Overlay, ns.modules = Overlay, ns.modules or {}
ns.modules.Overlay = Overlay

local pairs, ipairs, pcall, max, floor = pairs, ipairs, pcall, math.max, math.floor
local Config, Compat, Features = ns.Config, ns.Compat, ns.Features

Overlay.GAP = 4              -- points between the Global and the category
Overlay.EMBLEM = 12          -- the least size of the emblem, which is half of its rank
Overlay.LIFT = 10            -- levels above the owner: over its bars and its portrait
Overlay.DELAY = 0.1          -- seconds in which several changes become one

Overlay.stats = { made = 0, refused = 0, locked = 0 }

local look = 0               -- rises when a setting changes how a badge is drawn or where it stands

function Overlay.Wanted(setting)
	return Features.On("badges") and Config:Setting(setting) ~= false and ns.Viewer.Mode() ~= "none"
end

---------------------------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------------------------
-- The pictures of Badges/Provider.lua, each asked once: [file size and contrast][rank or category].
local pictures = { {}, {}, {}, {} }

local function draw(texture, id, size)
	if not id then
		texture:SetTexture(nil)
		return
	end
	local highContrast = Config:Setting("highContrast") == true
	local kept = pictures[(size <= ns.Badges.SMALL and 1 or 3) + (highContrast and 1 or 0)]
	local badge = kept[id]
	if not badge then
		local opts = { size = size, highContrast = highContrast }
		badge = ns.Badges.Rank(id, opts) or ns.Badges.Category(id, opts)
		if not badge then
			texture:SetTexture(nil)
			return
		end
		kept[id] = badge
	end
	local c = badge.coords
	texture:SetTexture(badge.texture)
	texture:SetTexCoord(c[1], c[2], c[3], c[4])
end

function Overlay.New(owner, anchor, place)
	if not Compat.UI.MayTouch(owner) then
		Overlay.stats.locked = Overlay.stats.locked + 1
		return nil, "LOCKED"
	end
	local frame = Compat.UI.CreateFrame("Frame", owner)
	if not frame then
		Overlay.stats.refused = Overlay.stats.refused + 1
		return nil, "REFUSED"
	end
	local self = setmetatable({ owner = owner, anchor = anchor, place = place, frame = frame, shown = false }, Overlay)
	local level = Compat.UI.LevelOf(owner)
	if level then frame:SetFrameLevel(level + Overlay.LIFT) end
	self.globalIcon = frame:CreateTexture(nil, "ARTWORK")
	self.globalIcon:SetPoint("LEFT", frame, "LEFT", 0, 0)
	self.rankIcon = frame:CreateTexture(nil, "ARTWORK")
	self.rankIcon:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
	self.emblem = frame:CreateTexture(nil, "ARTWORK")
	self.emblem:SetPoint("RIGHT", self.rankIcon, "LEFT", -1, 0)
	Overlay.stats.made = Overlay.stats.made + 1
	return self
end

-- The size of the rank icons now.
local function sizeOf(self)
	return floor(self.place.size * Config:Setting("badge.size") + 0.5)
end

-- Where the overlay stands and how large it is, for what it is about to show. false when the client refuses the anchor.
local function lay(self, size, emblem, global, category)
	if self.look ~= look then
		local at = self.place.At()
		if not Compat.UI.Anchor(self.frame, at[1], self.anchor, at[2], at[3], at[4]) then return false end
		self.frame:SetAlpha(Config:Setting("badge.opacity"))
		self.globalIcon:SetSize(size, size)
		self.rankIcon:SetSize(size, size)
		self.emblem:SetSize(emblem, emblem)
	end
	local width = global and size or 0
	if category then
		width = width + (global and Overlay.GAP or 0) + size + (self.place.single and 0 or emblem + 1)
	end
	self.frame:SetSize(width, size)
	return true
end

function Overlay:Blank()
	if not self.shown then return end
	self.shown, self.global, self.category, self.rank = false, nil, nil, nil
	self.globalIcon:SetTexture(nil)
	self.rankIcon:SetTexture(nil)
	self.emblem:SetTexture(nil)
end

function Overlay:Paint(global, category, rank)
	local single = self.place.single
	if single and global then category, rank = nil, nil end
	if self.shown and self.look == look and self.global == global and self.category == category and self.rank == rank then
		return true
	end
	if not Compat.UI.MayTouch(self.owner) then
		Overlay.stats.locked = Overlay.stats.locked + 1
		return false
	end
	local size = sizeOf(self)
	local emblem = max(Overlay.EMBLEM, floor(size / 2))
	if not lay(self, size, emblem, global, category) then
		self:Blank()
		return true   -- the client refuses: there is nothing to wait for
	end
	self.shown, self.look, self.global, self.category, self.rank = true, look, global, category, rank
	draw(self.globalIcon, global, size)
	draw(self.rankIcon, category and rank, size)
	draw(self.emblem, not single and category or nil, emblem)
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- What the surfaces share: the news, the events of the game and the end of the fight
---------------------------------------------------------------------------------------------------------------------
local listeners = {}

function Overlay.Listen(fn) listeners[#listeners + 1] = fn end

local function tell(key)
	for _, fn in ipairs(listeners) do fn(key) end
end

local function tellMine()
	local key = Config:MyCharKey()
	if key then tell(key) end
end
local function tellAll() tell(nil) end

-- Our own rank: told a moment later, because a promotion is announced while the peaks are still being written.
local function mine() ns.Timers:Within(Overlay.DELAY, tellMine, "badges.mine") end
local function all() ns.Timers:Within(Overlay.DELAY, tellAll, "badges.all") end

local function onSetting(path)
	if path == "char.settings.featuredCategory" then
		mine()
	elseif path == "account.settings.highContrast" or path:find("^account%.settings%.badge") then
		look = look + 1
		all()
	end
end

function Overlay.WhenCalm(key, fn)
	local calm = key .. ".calm"
	local function go() ns.Timers:Within(Overlay.DELAY, fn, key) end
	return function()
		-- a client that does not say whether there is a fight never says that one ended
		if Compat.UI.InLockdown() then ns.Timers:AfterCombat(go, calm) end
	end
end

-- An event the client does not have is skipped (the client raises when registering one).
function Overlay.Hear(handlers)
	local events = LibStub("AceEvent-3.0"):Embed({})
	for event, fn in pairs(handlers) do
		if not pcall(events.RegisterEvent, events, event, function(_, ...) fn(...) end) then
			ns.Log.Warn("Badges", "event %s could not be registered", event)
		end
	end
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	ns.Bus:On("PROFILE_CHANGED", tell)
	ns.Bus:On("PROMOTION", mine)
	ns.Bus:On("LEDGER_RECOMPUTED", mine)
	ns.Bus:On("CHARACTER_REGISTERED", all)
	ns.Bus:On("CONFIG_CHANGED", onSetting)
end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Badges", function()
		if not Features.On("badges") then return { "off" } end
		local s = Overlay.stats
		return { ("On the frames of the game: %d made, %d refused, %d time(s) put off by a fight"):format(s.made, s.refused,
			s.locked) }
	end)
end
