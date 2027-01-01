-- Badges/Viewer: who a badge is for and which badges this screen shows of them (SPEC-08 §14.3, §14.4, M4.8). Lua 5.1.
-- New in Azeroth Prestige. The tooltip, the unit menu and the surfaces of M4.9 and M4.10 all decide here.
--
--   Viewer.Mode() -> "both" | "global" | "none" | a category id     the viewer's choice (account.settings.badge.mode)
--   Viewer.Shown(key) -> globalRank, category, categoryRank        what to show of the player `key`: nothing (nil) for an
--       unknown player, for another character of this account and with the mode "none"; globalRank is nil with a single
--       category, category and categoryRank are nil with "global". A rank is a ladder step 1..104, or (from M6) the id
--       of an apex rank. Not for a secret key.
--   Viewer.KeyOfUnit(unit) -> key | nil          a player's unit token
--   Viewer.KeyOfName(name, server) -> key | nil  a player the client names without a token (chat, friends)
--   Viewer.IsMine(key) -> boolean                the character playing
--
-- It asks nobody for anything (D-61): another player is what their last beacon said (Domain/ProfileStore.lua), the
-- character playing what the ledger says. The material rank is the peak: it never goes down (SPEC-02 §6.6). It makes no
-- table, so a tooltip rebuilt many times a second costs nothing.
local _, ns = ...
local Viewer = {}
ns.Viewer, ns.modules = Viewer, ns.modules or {}
ns.modules.Viewer = Viewer

local type, ipairs = type, ipairs
local Config, Ladder, Compat = ns.Config, ns.Ladder, ns.Compat
local CATEGORIES = Ladder.CATEGORIES

local IS_CATEGORY = {}
for _, id in ipairs(CATEGORIES) do IS_CATEGORY[id] = true end

function Viewer.Mode()
	local mode = Config:Setting("badge.mode")
	if mode == "global" or mode == "none" or IS_CATEGORY[mode] then return mode end
	return "both"
end

function Viewer.IsMine(key)
	return key ~= nil and key == Config:MyCharKey()
end

-- The category a player shows: the one they chose, else the highest (the first of the ladder among equals).
local function featured(peak, chosen)
	if chosen then return chosen end
	local best, step = CATEGORIES[1], 0
	for _, cat in ipairs(CATEGORIES) do
		local s = peak[cat] or 1
		if s > step then best, step = cat, s end
	end
	return best
end

-- The peaks of a player ({ VAN = step, ..., GP = step }, not to be changed) and the category they chose; nil when
-- nothing is known. One's own other characters are never in the profile store, and nothing else says what they are.
local function standing(key)
	if Viewer.IsMine(key) then
		local char = Config:Char()
		if not char or type(char.peak) ~= "table" then return nil end
		local chosen = type(char.settings) == "table" and char.settings.featuredCategory
		return char.peak, IS_CATEGORY[chosen] and chosen or nil
	end
	local peak, fc = ns.ProfileStore:Shown(key)
	if not peak then return nil end
	return peak, CATEGORIES[fc or 0]
end

function Viewer.Shown(key)
	local mode = Viewer.Mode()
	if mode == "none" or not key then return nil end
	local peak, chosen = standing(key)
	if not peak then return nil end
	if mode == "global" then return peak.GP or 1 end
	if mode == "both" then
		local cat = featured(peak, chosen)
		return peak.GP or 1, cat, peak[cat] or 1
	end
	return nil, mode, peak[mode] or 1
end

function Viewer.KeyOfName(name, server)
	if type(name) ~= "string" or name == "" then return nil end
	if type(server) == "string" and server ~= "" then
		name = name .. (Compat.Player.Realm() and "-" or " ") .. server
	end
	return (Config.KeyOfName(name))
end

function Viewer.KeyOfUnit(unit)
	if Compat.Unit.IsUnit(unit, "player") == true then return Config:MyCharKey() end
	if Compat.Unit.IsPlayer(unit) ~= true then return nil end
	local name, second = Compat.Unit.NameParts(unit)
	return Viewer.KeyOfName(name, second)
end
