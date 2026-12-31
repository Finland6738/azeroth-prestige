-- Mock client, part 9: secret values and the restrictions of the Midnight engine (SPEC-01 §3.1). New in Azeroth
-- Prestige (SPEC-01 §9.11); the secret sentinel started from Azeroth Accord (Tests/mock/00_core.lua), same owner,
-- GPL-3.0 (ADR 0013). It is loaded last, so it can wrap every function of the other mock files.
--
-- Imitates: issecretvalue, issecrettable, hasanysecretvalues, canaccessvalue, canaccessallvalues, canaccesstable,
-- canaccesssecrets, scrubsecretvalues, InCombatLockdown, C_RestrictedActions.InCombatLockdown /
-- IsAddOnRestrictionActive / GetAddOnRestrictionState, C_InstanceEncounter.IsEncounterInProgress,
-- C_Secrets.HasSecretRestrictions / ShouldAurasBeSecret / ShouldUnitIdentityBeSecret; the events
-- PLAYER_REGEN_DISABLED / ENABLED, ENCOUNTER_START / END, ADDON_RESTRICTION_STATE_CHANGED.
-- Dump: all of them are in api.json (FrameScript, RestrictedActions, InstanceEncounter, Secrets). The enumerations are
-- retail values (see 00_core.lua).
--
-- A secret value is a userdata for which type() answers the type of the value it hides, as in the client. Arithmetic,
-- concatenation, ordering, indexing, assigning a field, calling it and its length raise an error, so code that forgets
-- issecretvalue fails its test. Lua 5.1 cannot intercept what the client also forbids: `==` with a value of another
-- type, a boolean test (a secret is truthy here) and its use as a table key. Never rely on those.
--
-- Controls:
--   Mock.SECRET                 one secret string, the same for the whole test (kept across Mock.Reload)
--   Mock.Secret(value)          a new secret hiding a value of that type
--   a refused action            no control: a test wraps a function and calls Mock.Fire("ADDON_ACTION_BLOCKED", addon,
--                               name) inside it, which azeroth-lib's Safe hears while the call runs
--   Mock.HideReturns(path, on)  every non-nil value the API at `path` ("UnitLevel", "C_ChatInfo.InChatMessagingLockdown")
--                               returns becomes secret; on = false restores it. Kept across Mock.Reload
--   Mock.SetCombat(on)          combat lockdown, with its events and the Combat restriction
--   Mock.StartEncounter(id, name, difficultyID, groupSize) / Mock.EndEncounter(success)
--   Mock.SetRestriction(kind, on)   one of Enum.AddOnRestrictionType by name, with ADDON_RESTRICTION_STATE_CHANGED
--   Mock.ForceRestrictions(on)  as the testing CVars do (probe check V16, not confirmed): every restriction active,
--                               the chat lockdown on and the C_Secrets predictions true
local Mock, H = ...
local W = Mock.world

local plainType = type

-- Secrets: userdata -> the type they hide, kept in the world so that a value handed out before a /reload stays secret.
W.secrets = W.secrets or setmetatable({}, { __mode = "k" })
local secrets = W.secrets

local function forbidden(what)
	return function() error("attempt to " .. what .. " a secret value", 2) end
end
local OPERATIONS = {
	__add = forbidden("perform arithmetic on"), __sub = forbidden("perform arithmetic on"),
	__mul = forbidden("perform arithmetic on"), __div = forbidden("perform arithmetic on"),
	__mod = forbidden("perform arithmetic on"), __pow = forbidden("perform arithmetic on"),
	__unm = forbidden("perform arithmetic on"), __concat = forbidden("concatenate"),
	__eq = forbidden("compare"), __lt = forbidden("compare"), __le = forbidden("compare"),
	__index = forbidden("index"), __newindex = forbidden("assign a field of"), __call = forbidden("call"),
	__len = forbidden("get the length of"),
}

function Mock.Secret(value)
	local secret = newproxy(true)
	local meta = getmetatable(secret)
	for name, fn in pairs(OPERATIONS) do meta[name] = fn end
	meta.__tostring = function() return "<secret>" end
	secrets[secret] = value == nil and "string" or type(value)
	return secret
end

function type(...)
	if select("#", ...) == 0 then return plainType() end
	local value = ...
	if plainType(value) == "userdata" and secrets[value] then return secrets[value] end
	return plainType(value)
end

W.SECRET = W.SECRET or Mock.Secret("secret")
Mock.SECRET = W.SECRET

local function isSecret(v) return plainType(v) == "userdata" and secrets[v] ~= nil end

local function anySecret(...)
	for i = 1, select("#", ...) do
		if isSecret((select(i, ...))) then return true end
	end
	return false
end

local function holdsSecret(t)
	if isSecret(t) then return true end
	if plainType(t) ~= "table" then return false end
	for k, v in pairs(t) do
		if isSecret(k) or isSecret(v) then return true end
	end
	return false
end

-- Addon code is tainted: it can access no secret.
function issecretvalue(v) return isSecret(v) end
function issecrettable(t) return holdsSecret(t) end
function hasanysecretvalues(...) return anySecret(...) end
function canaccessvalue(v) return not isSecret(v) end
function canaccessallvalues(...) return not anySecret(...) end
-- Only a table that is itself secret is closed: one with a secret field can be read field by field (azeroth-lib ADR 0006).
function canaccesstable(t) return not isSecret(t) end
function canaccesssecrets() return false end
function scrubsecretvalues(...)
	local n, values = select("#", ...), { ... }
	for i = 1, n do if isSecret(values[i]) then values[i] = nil end end
	return unpack(values, 1, n)
end

-- Functions that hand out secrets -------------------------------------------------------------------------------------
W.hidden = W.hidden or {}
local originals = {}

-- The table and the key behind a path such as "C_ChatInfo.InChatMessagingLockdown".
local function locate(path)
	local holder, key = _G, nil
	for part in path:gmatch("[^%.]+") do
		if key then holder = holder[key] end
		if plainType(holder) ~= "table" then return nil end
		key = part
	end
	if key and plainType(holder[key]) == "function" then return holder, key end
end

local function pack(...) return select("#", ...), { ... } end

function Mock.HideReturns(path, on)
	local holder, key = locate(path)
	if not holder then error("Mock.HideReturns: there is no function " .. tostring(path), 2) end
	if on == false then
		if originals[path] then holder[key] = originals[path] end
		originals[path], W.hidden[path] = nil, nil
		return
	end
	W.hidden[path] = true
	if originals[path] then return end
	local original = holder[key]
	originals[path] = original
	holder[key] = function(...)
		local n, values = pack(original(...))
		for i = 1, n do
			if values[i] ~= nil and not isSecret(values[i]) then values[i] = Mock.Secret(values[i]) end
		end
		return unpack(values, 1, n)
	end
end

-- Restrictions ---------------------------------------------------------------------------------------------------------
W.restrictions = W.restrictions or { states = {}, forced = false }
local restrictions = W.restrictions

function InCombatLockdown() return W.inCombat == true end

C_RestrictedActions = {}
C_RestrictedActions.InCombatLockdown = InCombatLockdown
function C_RestrictedActions.GetAddOnRestrictionState(kind)
	return restrictions.states[kind] or Enum.AddOnRestrictionState.Inactive
end
function C_RestrictedActions.IsAddOnRestrictionActive(kind)
	return C_RestrictedActions.GetAddOnRestrictionState(kind) ~= Enum.AddOnRestrictionState.Inactive
end

C_InstanceEncounter = {}
function C_InstanceEncounter.IsEncounterInProgress() return W.encounter ~= nil end

C_Secrets = {}
function C_Secrets.HasSecretRestrictions() return restrictions.forced end
function C_Secrets.ShouldAurasBeSecret() return restrictions.forced end
function C_Secrets.ShouldUnitIdentityBeSecret() return restrictions.forced end

function Mock.SetRestriction(name, on)
	local kind = Enum.AddOnRestrictionType[name]
	if not kind then error("Mock.SetRestriction: unknown restriction " .. tostring(name), 2) end
	local state = on and Enum.AddOnRestrictionState.Active or Enum.AddOnRestrictionState.Inactive
	if C_RestrictedActions.GetAddOnRestrictionState(kind) == state then return end
	restrictions.states[kind] = state
	Mock.Fire("ADDON_RESTRICTION_STATE_CHANGED", kind, state)
end

function Mock.SetCombat(on)
	on = on and true or false
	if (W.inCombat == true) == on then return end
	W.inCombat = on
	Mock.Fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
	Mock.SetRestriction("Combat", on)
end

function Mock.StartEncounter(id, name, difficultyID, groupSize)
	W.encounter = { id = id or 1, name = name or "Test Boss", difficultyID = difficultyID or 1,
		groupSize = groupSize or 5 }
	local e = W.encounter
	Mock.Fire("ENCOUNTER_START", e.id, e.name, e.difficultyID, e.groupSize)
	Mock.SetRestriction("Encounter", true)
end

function Mock.EndEncounter(success)
	local e = W.encounter or error("Mock.EndEncounter: no encounter is running", 2)
	W.encounter = nil
	Mock.Fire("ENCOUNTER_END", e.id, e.name, e.difficultyID, e.groupSize, success == false and 0 or 1)
	Mock.SetRestriction("Encounter", false)
end

function Mock.ForceRestrictions(on)
	on = on and true or false
	restrictions.forced = on
	Mock.chat.lockdown = on
	for _, name in ipairs({ "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }) do
		Mock.SetRestriction(name, on)
	end
end

-- What a test hid before a /reload stays hidden after it.
for path in pairs(W.hidden) do Mock.HideReturns(path, true) end
