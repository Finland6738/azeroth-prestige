-- Mock client, part 7b: nameplates and the auras on the player. New in Azeroth Prestige (step M1.4).
--
-- Imitates: C_NamePlate.GetNamePlates, C_NamePlate.GetNamePlateForUnit, C_UnitAuras.GetAuraDataByIndex (filter
-- "HELPFUL" or "HARMFUL" on "player"), and UnitExists / UnitLevel / UnitIsPlayer / UnitIsUnit for "nameplateN" tokens
-- (other units keep the answers of Tests/mock/60_client.lua and 65_group.lua).
-- Dump: C_NamePlate and C_UnitAuras are api.json namespaces with these functions. The token field of a plate,
-- namePlateUnitToken, is set by the client's FrameXML, not documented in the dump (probe check V3); whether forbidden
-- plates are left out of GetNamePlates() in instances is V3 too, and whether sourceUnit is readable is V20.
--
-- Configure (kept across Mock.Reload):
--   Mock.nameplates.Set{ { level = 60, player = true, target = "player", forbidden = false }, ... }
--                   one plate per entry, tokens nameplate1..N; `target` is the unit it targets ("nameplateNtarget");
--                   forbidden plates are only returned by GetNamePlates(true); fires NAME_PLATE_UNIT_ADDED
--   Mock.nameplates.Clear()
--   Mock.auras.Set{ { auraInstanceID = 1, spellId = 100, sourceUnit = "party1", harmful = false }, ... }
--                   the auras on the player; sourceUnit may be Mock.SECRET
local Mock, H = ...
local W = Mock.world

W.nameplates = W.nameplates or { plates = {} }
local plates = W.nameplates
Mock.nameplates = plates

W.auras = W.auras or { list = {} }
local auras = W.auras
Mock.auras = auras

-- The plate frames are rebuilt at every boot (frames do not survive a reload); the configuration does.
local frames = {}

local function rebuild()
	frames = {}
	for i, p in ipairs(plates.plates) do
		local frame = CreateFrame("Frame")
		frame.namePlateUnitToken = "nameplate" .. i
		frame._forbidden = p.forbidden == true
		function frame:IsForbidden() return self._forbidden end
		frames[i] = frame
	end
end

function plates.Set(list)
	plates.plates = {}
	for i, p in ipairs(list or {}) do
		plates.plates[i] = { level = p.level == nil and 60 or p.level, player = p.player == true, target = p.target,
			forbidden = p.forbidden == true }
	end
	rebuild()
	for i in ipairs(plates.plates) do Mock.Fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
end

function plates.Clear() plates.Set({}) end

C_NamePlate = C_NamePlate or {}
function C_NamePlate.GetNamePlates(includeForbidden)
	local out = {}
	for _, frame in ipairs(frames) do
		if includeForbidden or not frame._forbidden then out[#out + 1] = frame end
	end
	return out
end
function C_NamePlate.GetNamePlateForUnit(unit, includeForbidden)
	local i = type(unit) == "string" and tonumber(unit:match("^nameplate(%d+)$"))
	local frame = i and frames[i]
	if frame and (includeForbidden or not frame._forbidden) then return frame end
	return nil
end

-- The plate behind "nameplateN", or (for "nameplateNtarget") the unit it targets as a second result.
local function plateOf(unit)
	if type(unit) ~= "string" then return nil end
	local i, rest = unit:match("^nameplate(%d+)(.*)$")
	local p = i and plates.plates[tonumber(i)]
	if not p then return nil end
	if rest == "" then return p end
	if rest == "target" then return p, p.target or false end
	return nil
end

local function forPlates(name, answer)
	local previous = _G[name]
	_G[name] = function(unit, ...)
		local p, target = plateOf(unit)
		if target ~= nil then
			if target == false then return answer(nil) end
			return previous(target, ...)
		end
		if p then return answer(p) end
		return previous(unit, ...)
	end
end

forPlates("UnitExists", function(p) return p ~= nil end)
forPlates("UnitLevel", function(p) return p and p.level or 0 end)
forPlates("UnitIsPlayer", function(p) return p ~= nil and p.player end)

-- "nameplateNtarget" is the unit the plate targets; two plate tokens are the same unit only when they are equal.
local previousIsUnit = UnitIsUnit
function UnitIsUnit(a, b)
	local function resolve(u)
		local p, target = plateOf(u)
		if target ~= nil then return target or nil, false end
		if p then return u, true end
		return u, false
	end
	local x, xPlate = resolve(a)
	local y, yPlate = resolve(b)
	if x == nil or y == nil then return false end
	if xPlate or yPlate then return x == y end
	return previousIsUnit(x, y)
end

-- Auras ----------------------------------------------------------------------------------------------------------------
function auras.Set(list)
	auras.list = {}
	for i, a in ipairs(list or {}) do
		auras.list[i] = { auraInstanceID = a.auraInstanceID or i, spellId = a.spellId or (1000 + i),
			sourceUnit = a.sourceUnit, harmful = a.harmful == true, name = a.name or ("Aura " .. i) }
	end
	Mock.Fire("UNIT_AURA", "player", { isFullUpdate = true })
end

C_UnitAuras = C_UnitAuras or {}
function C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
	if unit ~= "player" then return nil end
	local harmful = type(filter) == "string" and filter:upper():find("HARMFUL", 1, true) ~= nil
	local n = 0
	for _, a in ipairs(auras.list) do
		if a.harmful == harmful then
			n = n + 1
			if n == index then
				return { auraInstanceID = a.auraInstanceID, spellId = a.spellId, sourceUnit = a.sourceUnit,
					isHelpful = not harmful, isHarmful = harmful, name = a.name }
			end
		end
	end
	return nil
end

rebuild()
