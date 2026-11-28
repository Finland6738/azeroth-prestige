-- Compat: the only door to the game API (SPEC-01 §9.7.5). Every call is guarded: a missing, failing or secret-returning
-- API turns one feature off, never the addon. Code outside this file (and Core/Init.lua, which loads before it) never
-- calls the client directly (SPEC-01 §9.6); Tests/test_compat.lua checks it. Lua 5.1.
-- Adapted from Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013): Resolve, Call, the secret values,
-- Player, the time and the timers come from there; guild, club, LFG, professions, guild bank, calendar, BattleTag and
-- channels are left out; the chat restrictions moved to Core/Restrictions.lua; Client, Group.MemberLevels, Unit,
-- NamePlates, Auras, Instance, Quests and Reputation are new.
--
-- Every API used is listed in Compat.API, and Tests/test_compat.lua checks each path against the WoW Forever API dump
-- (../WoW-Addons/docs/api.json, read only, ADR 0002); the paths the dump lacks are marked `absent`. The M0 probe results
-- are not in yet: what depends on them is marked 🔍 with its check, and degrades to nil / false / {} without an error.
local ADDON, ns = ...
local Compat = {}
ns.Compat, ns.modules = Compat, ns.modules or {}
ns.modules.Compat = Compat

local AVAILABLE, MISSING, ERROR, RESTRICTED = "available", "missing", "error", "restricted"
Compat.AVAILABLE, Compat.MISSING, Compat.ERROR, Compat.RESTRICTED = AVAILABLE, MISSING, ERROR, RESTRICTED

local type, pcall, select, ipairs, tostring, unpack = type, pcall, select, ipairs, tostring, unpack
local floor, min = math.floor, math.min

-- The APIs this file (and Core/Restrictions.lua through Compat.Call) uses: { id = the accessor, path, note, absent }.
-- absent = true: not in the dump (a FrameXML global, or a name to verify in game).
Compat.API = {
	{ id = "Player.Name", path = "UnitName" },
	{ id = "Player.Realm", path = "GetNormalizedRealmName", note = "on Forever it may give nothing (Accord, 2026-11-27) 🔍" },
	{ id = "Player.Realm", path = "GetRealmName" },
	{ id = "Player.GUID", path = "UnitGUID" },
	{ id = "Player.Level", path = "UnitLevel" },
	{ id = "Player.MaxLevel", path = "GetMaxPlayerLevel" },
	{ id = "Player.ClassID", path = "UnitClass" },
	{ id = "Player.Faction", path = "UnitFactionGroup" },
	{ id = "Player.IsTrial", path = "IsTrialAccount" },
	{ id = "Player.IsTrial", path = "IsVeteranTrialAccount" },
	{ id = "Client.Locale", path = "GetLocale" },
	{ id = "Client.Build", path = "GetBuildInfo" },
	{ id = "Client.RealmType", path = "C_GameRules.IsHardcoreActive", note = "no API is known for PvP and RP realms 🔍 V17" },
	{ id = "Group.InGroup", path = "IsInGroup" },
	{ id = "Group.InRaid", path = "IsInRaid" },
	{ id = "Group.Units", path = "GetNumGroupMembers" },
	{ id = "Unit.IsPlayer", path = "UnitIsPlayer" },
	{ id = "Unit.IsUnit", path = "UnitIsUnit", note = "🔍 V21" },
	{ id = "Unit.InMyGroup", path = "UnitInParty" },
	{ id = "Unit.InMyGroup", path = "UnitInRaid" },
	{ id = "Unit.AffectingCombat", path = "UnitAffectingCombat" },
	{ id = "NamePlates.Units", path = "C_NamePlate.GetNamePlates", note = "the token is the FrameXML field namePlateUnitToken 🔍 V3" },
	{ id = "Auras.HelpfulOnPlayer", path = "C_UnitAuras.GetAuraDataByIndex", note = "🔍 V20" },
	{ id = "Instance.Info", path = "IsInInstance" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetNumQuestLogEntries", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetInfo", note = "🔍 V6" },
	{ id = "Quests.Progress", path = "C_QuestLog.GetQuestObjectives", note = "🔍 V6" },
	{ id = "Reputation.Standings", path = "C_Reputation.GetNumFactions", note = "collapsed headers hide rows 🔍" },
	{ id = "Reputation.Standings", path = "C_Reputation.GetFactionDataByIndex", note = "collapsed headers hide rows 🔍" },
	{ id = "Time.Server", path = "GetServerTime" },
	{ id = "Time.Monotonic", path = "GetTime" },
	{ id = "Time.RealmDate", path = "C_DateAndTime.GetCurrentCalendarTime", note = "the realm's calendar 🔍" },
	{ id = "Timer.After", path = "C_Timer.NewTimer" },
	{ id = "Timer.NewTicker", path = "C_Timer.NewTicker" },
	{ id = "Chat.Line", path = "DEFAULT_CHAT_FRAME", absent = true, note = "a FrameXML global" },
	{ id = "Errors.Handler", path = "geterrorhandler" },
	{ id = "Errors.SetHandler", path = "seterrorhandler" },
	{ id = "UI.CreateFrame", path = "CreateFrame" },
	{ id = "UI.Parent", path = "UIParent", absent = true, note = "a FrameXML global" },
	{ id = "Restrictions.combat", path = "InCombatLockdown" },
	{ id = "Restrictions.encounter", path = "C_InstanceEncounter.IsEncounterInProgress" },
	{ id = "Restrictions.chatLockdown", path = "C_ChatInfo.InChatMessagingLockdown", note = "🔍 V5" },
}

---------------------------------------------------------------------------------------------------------------------
-- Resolve, secret values, guarded calls
---------------------------------------------------------------------------------------------------------------------

local function index(value, part) return value[part] end   -- one function for every step: no closure per lookup
local PARTS = {}                                              -- path -> its names, split once (the paths are a fixed set)

-- "C_ChatInfo.InChatMessagingLockdown" -> the value in the global table, or nil. Never raises.
function Compat.Resolve(path)
	if type(path) ~= "string" or path == "" then return nil end
	local parts = PARTS[path]
	if not parts then
		parts = {}
		for part in path:gmatch("[^.]+") do parts[#parts + 1] = part end
		PARTS[path] = parts
	end
	local value = _G
	for i = 1, #parts do
		if type(value) ~= "table" then return nil end
		local ok, nextValue = pcall(index, value, parts[i])
		if not ok then return nil end
		value = nextValue
	end
	return value
end
local Resolve = Compat.Resolve

-- A secret value can be passed around but not read, compared or used in arithmetic: never look inside one. The client
-- functions are looked up on every call (tests replace them). Checked before type(): the client's type() answers the
-- type a secret hides.
function Compat.IsSecret(value)
	if value == nil then return false end
	local isSecret, canAccess = issecretvalue, canaccessvalue
	if type(isSecret) == "function" then
		local ok, secret = pcall(isSecret, value)
		if not ok or secret then return true end
	end
	if type(canAccess) == "function" then
		local ok, readable = pcall(canAccess, value)
		if not ok or not readable then return true end
	end
	return false
end
local IsSecret = Compat.IsSecret

-- true when the addon may read the value (nil included).
function Compat.Readable(value)
	return not IsSecret(value)
end

-- Runs fn(...) under pcall. Returns state, count, values-table. A secret result becomes nil and the state restricted;
-- an error is error; fn not a function is missing.
local function pack(...) return select("#", ...), { ... } end

local function run(fn, ...)
	if type(fn) ~= "function" then return MISSING, 0, {} end
	local n, packed = pack(pcall(fn, ...))
	if not packed[1] then return ERROR, 0, {} end
	local state, values, count = AVAILABLE, {}, n - 1
	for i = 1, count do
		local v = packed[i + 1]
		if IsSecret(v) then state, v = RESTRICTED, nil end
		values[i] = v
	end
	return state, count, values
end

-- Compat.Run(fn, ...) -> state, value1, value2, ...: the guard of Compat.Call for a function the caller holds
-- (Restrictions.SafeGet).
function Compat.Run(fn, ...)
	local state, count, values = run(fn, ...)
	return state, unpack(values, 1, count)
end

-- Compat.Call("C_ChatInfo.InChatMessagingLockdown", ...) -> state, value1, value2, ...; every secret value is nil.
function Compat.Call(path, ...)
	local state, count, values = run(Resolve(path), ...)
	return state, unpack(values, 1, count)
end

-- The values of a call that ran (secret ones as nil) as a table, plus the state; nil, state when it did not run.
local function call(path, ...)
	local state, _, values = run(Resolve(path), ...)
	if state == AVAILABLE or state == RESTRICTED then return values, state end
	return nil, state
end

-- The first value of a call that ran, else nil (secret: nil too).
local function first(path, ...)
	local values = call(path, ...)
	if values then return values[1] end
	return nil
end

-- A field of a table the client gave, or nil when the table or the field is secret or indexing it raises.
local function field(t, key)
	if IsSecret(t) or type(t) ~= "table" then return nil end
	local ok, v = pcall(index, t, key)
	if not ok or IsSecret(v) then return nil end
	return v
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and v == v and v or nil end
local function bool(v)
	if v == nil then return nil end
	return v and true or false
end

---------------------------------------------------------------------------------------------------------------------
-- Player
---------------------------------------------------------------------------------------------------------------------
local Player = {}
Compat.Player = Player

-- The character name without the realm, nil when unknown.
function Player.Name()
	return str(first("UnitName", "player"))
end

-- The normalized realm name (no spaces), else GetRealmName without spaces and hyphens; nil when the client has none.
-- Accord found on 2026-11-27 that on Forever the second result of UnitFullName is the character's surname, never a
-- realm: it is not used here. Whether GetNormalizedRealmName answers on the Forever mega-realms is to verify 🔍.
function Player.Realm()
	local v = str(first("GetNormalizedRealmName"))
	if v then return v end
	v = str(first("GetRealmName"))
	if v then v = str((v:gsub("[%s%-']", ""))) end
	return v
end

-- The realm's name as it is shown, spaces included (only to hide it in the debug report), or nil.
function Player.RealmName()
	return str(first("GetRealmName"))
end

-- "Name-Realm", the key of the character (SPEC-04 §10), or nil when either part is unknown.
function Player.CharKey()
	local name, realm = Player.Name(), Player.Realm()
	if not name or not realm then return nil end
	return name .. "-" .. realm
end

function Player.GUID()
	return str(first("UnitGUID", "player"))
end

function Player.Level()
	local v = num(first("UnitLevel", "player"))
	if v and v >= 1 then return v end
	return nil
end

-- The highest level of the game (GetMaxPlayerLevel); 60, the level cap of Forever, when the client does not say.
function Player.MaxLevel()
	local v = num(first("GetMaxPlayerLevel"))
	if v and v >= 1 and v <= 1000 and v == floor(v) then return v end
	return 60
end

function Player.ClassID()
	local values = call("UnitClass", "player")
	return values and num(values[3]) or nil
end

-- "A" or "H", nil when unknown (or neutral).
function Player.Faction()
	local v = first("UnitFactionGroup", "player")
	if v == "Horde" then return "H" end
	if v == "Alliance" then return "A" end
	return nil
end

-- true on a trial or veteran-trial account (no addon messages, SPEC-01 §3.1); nil when neither answer is readable.
function Player.IsTrial()
	local trial = call("IsTrialAccount")
	local veteran = call("IsVeteranTrialAccount")
	local a, b = trial and bool(trial[1]), veteran and bool(veteran[1])
	if a == nil and b == nil then return nil end
	return a == true or b == true
end

---------------------------------------------------------------------------------------------------------------------
-- Client
---------------------------------------------------------------------------------------------------------------------
local Client = {}
Compat.Client = Client

function Client.Locale()
	return str(first("GetLocale"))
end

-- The client version and build ("1.60.1", "70170"), nil when unknown.
function Client.Build()
	local values = call("GetBuildInfo")
	if not values then return nil end
	return str(values[1]), str(values[2])
end

-- The Interface number of the client (16001 on Forever 1.60.1), nil when unknown.
function Client.Interface()
	local values = call("GetBuildInfo")
	return values and num(values[4]) or nil
end

-- "hardcore" when the realm's game rules say so (C_GameRules.IsHardcoreActive); nil otherwise: no API is known that
-- tells normal, PvP, RP and RP-PvP realms apart 🔍 V17.
function Client.RealmType()
	if first("C_GameRules.IsHardcoreActive") == true then return "hardcore" end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- Group, units, nameplates, auras, instance
---------------------------------------------------------------------------------------------------------------------
local Group = {}
Compat.Group = Group

function Group.InGroup()
	return first("IsInGroup") == true
end

function Group.InRaid()
	return first("IsInRaid") == true
end

-- The unit tokens of the other members: "party1".."party4", or "raid1".."raid40" without the player.
function Group.Units()
	local units = {}
	local n = num(first("GetNumGroupMembers")) or 0
	if n <= 1 then return units end
	if Group.InRaid() then
		for i = 1, min(n, 40) do
			local unit = "raid" .. i
			if first("UnitIsUnit", unit, "player") ~= true then units[#units + 1] = unit end
		end
	else
		for i = 1, min(n - 1, 4) do units[#units + 1] = "party" .. i end
	end
	return units
end

-- One element per other member, in the order of Group.Units: the level, -1 (a "??" level, far above the player), or
-- false when it is secret or unknown 🔍 V19.
function Group.MemberLevels()
	local out = {}
	for i, unit in ipairs(Group.Units()) do
		local v = num(first("UnitLevel", unit))
		if v and (v >= 1 or v == -1) then out[i] = v else out[i] = false end
	end
	return out
end

local Unit = {}
Compat.Unit = Unit

-- The level of a unit (-1 for "??"), nil when secret or unknown.
function Unit.Level(unit)
	local v = num(first("UnitLevel", unit))
	if v and (v >= 1 or v == -1) then return v end
	return nil
end

function Unit.IsPlayer(unit)
	return bool(first("UnitIsPlayer", unit))
end

-- Whether two tokens are the same unit; nil when the answer is secret 🔍 V21.
function Unit.IsUnit(a, b)
	return bool(first("UnitIsUnit", a, b))
end

-- true when the unit is in the player's party or raid (UnitInRaid answers an index or nil); nil when an answer is
-- secret or missing and the other does not say yes.
function Unit.InMyGroup(unit)
	local party, partyState = call("UnitInParty", unit)
	local raid, raidState = call("UnitInRaid", unit)
	if (party and party[1]) or (raid and raid[1] ~= nil and raid[1] ~= false) then return true end
	if partyState == AVAILABLE and raidState == AVAILABLE then return false end
	return nil
end

function Unit.AffectingCombat(unit)
	return bool(first("UnitAffectingCombat", unit))
end

Compat.NamePlates = {}

-- The tokens ("nameplate3") of the nameplates the client shows and lets the addon touch (forbidden plates are not in
-- the answer of GetNamePlates 🔍 V3).
function Compat.NamePlates.Units()
	local out = {}
	local plates = first("C_NamePlate.GetNamePlates")
	if type(plates) ~= "table" then return out end
	for i = 1, 100 do
		local plate = field(plates, i)
		if plate == nil then break end
		local token = str(field(plate, "namePlateUnitToken"))
		if token and token:find("^nameplate%d+$") then out[#out + 1] = token end
	end
	return out
end

Compat.Auras = {}

-- The helpful auras on the player: { auraInstanceID, sourceUnit } per aura, sourceUnit nil when secret or absent
-- 🔍 V20. An aura whose id is secret is skipped.
Compat.Auras.MAX = 100
function Compat.Auras.HelpfulOnPlayer()
	local out = {}
	for i = 1, Compat.Auras.MAX do
		local values, state = call("C_UnitAuras.GetAuraDataByIndex", "player", i, "HELPFUL")
		if not values then break end
		local aura = values[1]
		if aura == nil and state ~= RESTRICTED then break end
		local id = num(field(aura, "auraInstanceID"))
		if id then out[#out + 1] = { auraInstanceID = id, sourceUnit = str(field(aura, "sourceUnit")) } end
	end
	return out
end

local Instance = {}
Compat.Instance = Instance

local INSTANCE_TYPES = { none = true, party = true, raid = true, pvp = true, arena = true, scenario = true }

-- inInstance, instanceType ("none" | "party" | "raid" | "pvp" | "arena" | "scenario"); nil, nil when unknown.
function Instance.Info()
	local values = call("IsInInstance")
	if not values then return nil, nil end
	local inside, kind = values[1], str(values[2])
	if inside == nil or not INSTANCE_TYPES[kind or ""] then return nil, nil end
	return inside and true or false, kind
end

---------------------------------------------------------------------------------------------------------------------
-- Quest log and reputation (the anti-boost flags of SPEC-02 §8.6.2)
---------------------------------------------------------------------------------------------------------------------
local Quests = {}
Compat.Quests = Quests
Quests.MAX = 50   -- more rows than the quest log can hold (25 quests and their headers)

-- The progress of every quest in the log: { [questID] = the objectives fulfilled, each finished objective counting one
-- more }. A quest whose id, or an objective whose numbers, are secret or unreadable is left out (its progress is not
-- known) 🔍 V6. Headers are skipped.
function Quests.Progress()
	local out = {}
	local n = num(first("C_QuestLog.GetNumQuestLogEntries")) or 0
	for i = 1, min(n, Quests.MAX) do
		local info = first("C_QuestLog.GetInfo", i)
		local id = num(field(info, "questID"))
		if id and id > 0 and field(info, "isHeader") ~= true then
			local objectives = first("C_QuestLog.GetQuestObjectives", id)
			local total, readable = 0, type(objectives) == "table" and not IsSecret(objectives)
			for j = 1, readable and 20 or 0 do
				local o = field(objectives, j)
				if o == nil then break end
				local done = num(field(o, "numFulfilled"))
				if not done then readable = false break end
				total = total + done + (field(o, "finished") == true and 1 or 0)
			end
			if readable then out[id] = total end
		end
	end
	return out
end

local Reputation = {}
Compat.Reputation = Reputation
Reputation.MAX = 300

-- { [factionID] = currentStanding } of the factions the reputation list shows (a collapsed header hides its rows 🔍);
-- headers without reputation and unreadable rows are left out.
function Reputation.Standings()
	local out = {}
	local n = num(first("C_Reputation.GetNumFactions")) or 0
	for i = 1, min(n, Reputation.MAX) do
		local data = first("C_Reputation.GetFactionDataByIndex", i)
		local id, standing = num(field(data, "factionID")), num(field(data, "currentStanding"))
		local header = field(data, "isHeader") == true and field(data, "isHeaderWithRep") ~= true
		if id and id > 0 and standing and not header then out[id] = standing end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Time, timers, chat
---------------------------------------------------------------------------------------------------------------------
local Time = {}
Compat.Time = Time

-- Seconds since the epoch, UTC (GetServerTime; the Lua clock when the client does not say).
function Time.Server()
	local v = num(first("GetServerTime"))
	if v then return v end
	return time()
end

-- Monotonic seconds with sub-second precision (GetTime); nil when the client does not say.
function Time.Monotonic()
	return num(first("GetTime"))
end

-- { year, month, day } of the realm's calendar (C_DateAndTime.GetCurrentCalendarTime 🔍), else the UTC date of
-- Time.Server.
function Time.RealmDate()
	local t = first("C_DateAndTime.GetCurrentCalendarTime")
	local year, month, day = num(field(t, "year")), num(field(t, "month")), num(field(t, "monthDay"))
	if year and month and day then return { year = year, month = month, day = day } end
	local d = date("!*t", Time.Server())
	return { year = d.year, month = d.month, day = d.day }
end

local Timer = {}
Compat.Timer = Timer

-- C_Timer handles with :Cancel(), or nil when the client has no timers (the caller does without the feature). Used
-- only by Core/Scheduler.lua.
function Timer.After(seconds, fn)
	local handle = first("C_Timer.NewTimer", seconds, fn)
	if type(handle) == "table" then return handle end
	return nil
end

function Timer.NewTicker(seconds, fn)
	local handle = first("C_Timer.NewTicker", seconds, fn)
	if type(handle) == "table" then return handle end
	return nil
end

local Chat = {}
Compat.Chat = Chat

-- One line in the default chat frame; print() when the client has none. Returns true when the chat frame took it.
function Chat.Line(text)
	local frame = Resolve("DEFAULT_CHAT_FRAME")
	local add = field(frame, "AddMessage")
	if type(add) == "function" and pcall(add, frame, text) then return true end
	print(text)
	return false
end

---------------------------------------------------------------------------------------------------------------------
-- The error handler and plain frames (Core/Diagnostics.lua)
---------------------------------------------------------------------------------------------------------------------
Compat.Errors = {}

-- The client's current Lua error handler, or nil.
function Compat.Errors.Handler()
	local fn = first("geterrorhandler")
	if type(fn) == "function" then return fn end
	return nil
end

-- Installs fn as the Lua error handler. false when fn is not a function or the client refuses.
function Compat.Errors.SetHandler(fn)
	if type(fn) ~= "function" then return false end
	return (Compat.Call("seterrorhandler", fn)) == AVAILABLE
end

Compat.UI = {}

-- A new unnamed frame of the kind (a template optional), or nil when the client cannot build it.
function Compat.UI.CreateFrame(kind, parent, template)
	local frame = first("CreateFrame", kind, nil, parent, template)
	if type(frame) == "table" then return frame end
	return nil
end

-- The frame new windows attach to, or nil.
function Compat.UI.Parent()
	local frame = Resolve("UIParent")
	if type(frame) == "table" then return frame end
	return nil
end
