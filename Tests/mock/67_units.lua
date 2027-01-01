-- Mock client, part 7b: nameplates and the auras on the player. New in Azeroth Prestige (step M1.4).
--
-- Imitates: C_NamePlate.GetNamePlates, C_NamePlate.GetNamePlateForUnit, C_UnitAuras.GetAuraDataByIndex (filter
-- "HELPFUL" or "HARMFUL" on "player"), and UnitExists / UnitLevel / UnitIsPlayer / UnitIsUnit / UnitAffectingCombat /
-- UnitInParty / UnitInRaid for "nameplateN", "nameplateNtarget", "target" and "targettarget" (step M1.9; other units
-- keep the answers of Tests/mock/60_client.lua and 65_group.lua).
-- Dump: C_NamePlate and C_UnitAuras are api.json namespaces with these functions. The token field of a plate,
-- namePlateUnitToken, is set by the client's FrameXML, not documented in the dump (probe check V3); whether forbidden
-- plates are left out of GetNamePlates() in instances is V3 too, and whether sourceUnit is readable is V20.
--
-- Configure (kept across Mock.Reload):
--   Mock.nameplates.Set{ { level = 60, player = true, target = "player", forbidden = false, combat = true,
--                   inGroup = false }, ... }
--                   one plate per entry, tokens nameplate1..N; `target` is the unit it targets ("nameplateNtarget":
--                   "player", "target", "nameplate2", "party1"...); `combat` (default true) answers UnitAffectingCombat;
--                   `inGroup` answers UnitInParty / UnitInRaid; `name` answers UnitName ("Stranger") and `surname` its second result, as on WoW Forever; forbidden plates are only returned by
--                   GetNamePlates(true); fires NAME_PLATE_UNIT_ADDED. A forbidden plate raises when anything but
--                   IsForbidden is read on it; `handed = true` has GetNamePlateForUnit hand it out all the same
--   Mock.nameplates.Clear()
--   Mock.nameplates.Remove(i, silent)   the unit of nameplate<i> goes away: fires NAME_PLATE_UNIT_REMOVED, unless silent
--   Mock.nameplates.Add(i, entry, from)   another unit takes nameplate<i>, as the client reuses its plates: the frame is
--                   the one of nameplate<from> (default i), which is swapped; fires NAME_PLATE_UNIT_ADDED
--   Mock.nameplates.SetTarget(index)   the player's target is that plate ("target"; "targettarget" is what the plate
--                   targets); nil clears it; fires PLAYER_TARGET_CHANGED. Set and Clear keep it only while the plate
--                   exists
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

local function forbid(frame, on)
	local mt = { __index = frame._class, __newindex = nil }
	if on then
		mt.__index = function(_, key)
			if type(key) == "string" and key:sub(1, 1) == "_" then return nil end   -- the mock's own fields
			error("Attempt to access forbidden object from code tainted by an AddOn", 2)
		end
	end
	setmetatable(frame, mt)
end

local function rebuild()
	frames = {}
	for i, p in ipairs(plates.plates) do
		local frame = CreateFrame("Frame")
		frame.namePlateUnitToken = "nameplate" .. i
		frame._forbidden = p.forbidden == true
		function frame:IsForbidden() return self._forbidden end
		frame._class = getmetatable(frame).__index
		if frame._forbidden then forbid(frame, true) end
		frames[i] = frame
	end
end

local function plateFrom(p)
	return { level = p.level == nil and 60 or p.level, player = p.player == true, target = p.target,
		forbidden = p.forbidden == true, combat = p.combat ~= false, inGroup = p.inGroup == true,
		name = p.name, surname = p.surname, handed = p.handed == true }
end

function plates.Set(list)
	plates.plates = {}
	for i, p in ipairs(list or {}) do
		plates.plates[i] = plateFrom(p)
	end
	if plates.target and not plates.plates[plates.target] then plates.target = nil end
	rebuild()
	for i in ipairs(plates.plates) do Mock.Fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
end

function plates.Clear() plates.Set({}) end

function plates.Remove(i, silent)
	plates.plates[i].gone = true
	if not silent then Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i) end
end

function plates.Add(i, entry, from)
	from = from or i
	plates.plates[i] = plateFrom(entry)
	frames[i], frames[from] = frames[from], frames[i]
	rawset(frames[i], "namePlateUnitToken", "nameplate" .. i)
	rawset(frames[from], "namePlateUnitToken", "nameplate" .. from)
	frames[i]._forbidden = entry.forbidden == true
	forbid(frames[i], frames[i]._forbidden)
	Mock.Fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
end

-- The frame of nameplate<i>, forbidden or not.
function plates.Frame(i) return frames[i] end

function plates.SetTarget(index)
	if index ~= nil and not plates.plates[index] then error("Mock.nameplates.SetTarget: no plate " .. tostring(index), 2) end
	plates.target = index
	Mock.Fire("PLAYER_TARGET_CHANGED")
end

C_NamePlate = C_NamePlate or {}
function C_NamePlate.GetNamePlates(includeForbidden)
	local out = {}
	for i, frame in ipairs(frames) do
		if plates.plates[i].gone then
			-- nobody is there
		elseif includeForbidden or not frame._forbidden then out[#out + 1] = frame end
	end
	return out
end
function C_NamePlate.GetNamePlateForUnit(unit, includeForbidden)
	local i = type(unit) == "string" and tonumber(unit:match("^nameplate(%d+)$"))
	local frame = i and frames[i]
	if frame and not plates.plates[i].gone and (includeForbidden or not frame._forbidden or plates.plates[i].handed) then
		return frame
	end
	return nil
end

-- The token a unit leads to: "nameplateN" for a plate, the player's target or what a plate targets; the unit itself
-- for any other token; false when it leads to nothing (no target, a plate without a target, a plate that is gone).
local TARGETISH = { target = true, targettarget = true }
local function canon(unit, depth)
	if type(unit) ~= "string" then return unit end
	depth = depth or 0
	if depth > 4 then return false end
	if unit == "target" then
		return plates.target and ("nameplate" .. plates.target) or false
	end
	if unit == "targettarget" then
		local t = canon("target", depth + 1)
		if not t then return false end
		return canon(t .. "target", depth + 1)
	end
	local i, rest = unit:match("^nameplate(%d+)(.*)$")
	if not i then return unit end
	local p = plates.plates[tonumber(i)]
	if not p or p.gone then return false end
	if rest == "" then return unit end
	if rest == "target" then
		if not p.target then return false end
		return canon(p.target, depth + 1)
	end
	return false
end

local function isPlateish(unit)
	return type(unit) == "string" and (TARGETISH[unit] or unit:find("^nameplate%d") ~= nil)
end

local function plateOf(token)
	local i = type(token) == "string" and token:match("^nameplate(%d+)$")
	return i and plates.plates[tonumber(i)] or nil
end

-- Replaces a Unit function: answer(plate) for a token that leads to a plate, answer(nil) for one that leads to
-- nothing, the previous function for every other unit (a plate's target may be "player" or "party1").
local function forPlates(name, answer)
	local previous = _G[name]
	_G[name] = function(unit, ...)
		if not isPlateish(unit) then return previous(unit, ...) end
		local c = canon(unit)
		if not c then return answer(nil) end
		local p = plateOf(c)
		if p then return answer(p) end
		return previous(c, ...)
	end
end

forPlates("UnitExists", function(p) return p ~= nil end)
forPlates("UnitLevel", function(p) return p and p.level or 0 end)
forPlates("UnitName", function(p) if p then return p.name or "Stranger", p.surname end end)
forPlates("UnitIsPlayer", function(p) return p ~= nil and p.player end)
forPlates("UnitAffectingCombat", function(p) return p ~= nil and p.combat end)
forPlates("UnitInParty", function(p) return p ~= nil and p.inGroup end)
forPlates("UnitInRaid", function(p) return p ~= nil and p.inGroup and Mock.group.raid or nil end)

-- Two tokens are the same unit when they lead to the same plate, or (neither being a plate) to the same other unit.
local previousIsUnit = UnitIsUnit
function UnitIsUnit(a, b)
	local x = isPlateish(a) and canon(a) or a
	local y = isPlateish(b) and canon(b) or b
	if not x or not y then return false end
	if plateOf(x) or plateOf(y) then return x == y end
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
