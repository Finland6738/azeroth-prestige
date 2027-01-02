-- Compat: the only door to the game API (SPEC-01 §9.7.5). Every call is guarded: a missing, failing or secret-returning
-- API turns one feature off, never the addon. Code outside Core/Compat/ (and Core/Init.lua, which loads before it) never
-- calls the client directly (SPEC-01 §9.6); Tests/test_compat.lua checks it. The guard itself (missing, raising,
-- refused, secret) is azeroth-lib's Safe module (ADR 0020). Lua 5.1.
-- Adapted from Azeroth Accord (Core/Compat.lua), same owner, GPL-3.0 (ADR 0013): Player, the time and the timers
-- come from there; guild, club, LFG, professions, guild bank, calendar, BattleTag and
-- channels are left out; the chat restrictions moved to Core/Restrictions.lua; Client, Group.MemberLevels, Unit,
-- NamePlates, Auras, Instance, Quests and Reputation are new, and so are Map, Taxi, Professions, Text and PvP (M2.2)
-- and Journal (M2.10), and Cinematic, Unit.Speed and the frames of the blocking conditions (M3.8), and Group.Channel and
-- Channel (M4.3), and Guild and Friends (M4.4), and the frames of the game under a badge (M4.9).
--
-- Every API used is listed in Compat.API, and Tests/test_compat.lua checks each path against the WoW Forever API dump
-- (../WoW-Addons/docs/api.json, read only, ADR 0002); the paths the dump lacks are marked `absent`. The M0 probe results
-- are not in yet: what depends on them is marked 🔍 with its check, and degrades to nil / false / {} without an error.
--
-- One file for each subject of ns.Compat (S.4). This one is the common part: the list of the API and the tools that
-- guard every call, which the other parts take from Compat.tools (the library's Safe each takes from LibStub, as here).
-- A part uses these and no other part: what it needs of another it asks of ns.Compat when called, never while the files
-- load. Close.lua, the last one, takes the tools away.
local ADDON, ns = ...
local Compat = {}
ns.Compat, ns.modules = Compat, ns.modules or {}
ns.modules.Compat = Compat

local Safe = LibStub("AzerothLib-Safe-1.0")

local type, select = type, select
local floor, tinsert = math.floor, table.insert

-- The APIs Compat (and Core/Restrictions.lua through Safe.Call) uses: { id = the accessor, path, note, absent }.
-- absent = true: not in the dump (a FrameXML global, or a name to verify in game). Name, surname, realm and guild are read
-- by azeroth-lib's Client: their rows say what the addon needs of it. Only the tests read the list; /azp debug does not.
Compat.API = {}

-- The list keeps the order it had as one table: each part adds its lines in blocks, and the number of a block says where
-- it stands among the others, whatever the order the files load in.
local blocks = {}   -- blocks[i] = the number of the block of Compat.API[i]
local function api(block, lines)
	local at = #blocks
	while at > 0 and blocks[at] > block do at = at - 1 end
	for i = 1, #lines do
		tinsert(Compat.API, at + i, lines[i])
		tinsert(blocks, at + i, block)
	end
end

api(80, {
	{ id = "Timer.After", path = "C_Timer.NewTimer" },
	{ id = "Timer.NewTicker", path = "C_Timer.NewTicker" },
})
api(110, {
	{ id = "Restrictions.combat", path = "InCombatLockdown" },
})
api(140, {
	{ id = "Restrictions.encounter", path = "C_InstanceEncounter.IsEncounterInProgress" },
	{ id = "Restrictions.chatLockdown", path = "C_ChatInfo.InChatMessagingLockdown", note = "🔍 V5" },
})

---------------------------------------------------------------------------------------------------------------------
-- Guarded calls
---------------------------------------------------------------------------------------------------------------------
-- Safe.Call says what happened: "ok", "secret" (each secret result as nil), "missing", "error" (then the text of the
-- error), "blocked" (the client announced a refused action during the call). Only "ok" and "secret" give results.
-- Safe.Get gives EVERY result of those two and one nil otherwise, or nothing when the function returns nothing: where
-- only one value may pass, put it in parentheses.
local first, field = Safe.Get, Safe.Field

local function index(value, part) return value[part] end   -- for a pcall that must tell a secret entry from no entry

-- The results of a call that ran, secret ones as nil, as a table with their count, plus the state; nil, state when it
-- did not run.
local function pack(state, ...)
	if state == "ok" or state == "secret" then return { n = select("#", ...), ... }, state end
	return nil, state
end
local function call(path, ...)
	return pack(Safe.Call(path, ...))
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and v == v and v or nil end
local function bool(v)
	if v == nil then return nil end
	return v and true or false
end

local function int(v)
	v = num(v)
	if v and v >= 0 and v == floor(v) then return v end
	return nil
end
local function id(v)
	v = int(v)
	if v and v > 0 then return v end
	return nil
end

-- "Name Surname". A name that already holds a space has its surname: the client may give the two together.
local function shownName(name, surname)
	if not name or not surname or name:find(" ", 1, true) then return name end
	return name .. " " .. surname
end

Compat.tools = {
	api = api, first = first, field = field, index = index, call = call, str = str,
	num = num, bool = bool, int = int, id = id, shownName = shownName,
}
