-- Conditions: what makes a celebration wait or stop (SPEC-09 §15.3, SPEC-11 Q6 and Q7, ui-style §2). Lua 5.1.
-- New in Azeroth Prestige.
--
--   combat     Restrictions.InCombat (PLAYER_REGEN_DISABLED / ENABLED); always waited for
--   loading    LOADING_SCREEN_ENABLED / DISABLED, PLAYER_LEAVING_WORLD / ENTERING_WORLD; always waited for
--   encounter  Restrictions.InEncounter (ENCOUNTER_START / END)
--   npc        the interaction manager's events, the older pairs of events (gossip, quest, merchant, mail, trade,
--              flight map) and the frames of those windows
--   panels     the UI panel slots and a list of big windows (character, spellbook, talents, quest log, professions)
--   map        the world map is shown (Q7)
--   transport  on a flight path, or carried while standing still: a ship or a zeppelin (Q6)
--   cinematic  a cinematic or a movie
--   dead       dead or a ghost
--
-- Every condition but combat and loading can be switched off (account.settings.cel.wait.<id>, Config.CEL_CONDITIONS).
-- The game is read through ns.Compat (every call under pcall); an answer that is missing, failing or secret never
-- blocks. None of this is confirmed in the real client yet 🔍 (V15 for the interaction manager); there is no known API
-- for ships and zeppelins, so that part is a heuristic 🔍. With the switch "celebrations" off nothing starts, so no
-- event is registered (ADR 0017).
local _, ns = ...

local Conditions = {}
ns.CelebrationConditions, ns.modules = Conditions, ns.modules or {}
ns.modules.CelebrationConditions = Conditions

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, tostring, pcall, next = type, pairs, ipairs, tostring, pcall, next
local mathAbs = math.abs
local Compat = ns.Compat

-- Every condition, in the order they are reported: the two that are always waited for, then those of the settings.
Conditions.ALWAYS = { "combat", "loading" }
Conditions.IDS = { "combat", "loading" }
for _, condition in ipairs(ns.Config.CEL_CONDITIONS) do Conditions.IDS[#Conditions.IDS + 1] = condition end
local always = {}
for _, id in ipairs(Conditions.ALWAYS) do always[id] = true end

Conditions.LOADING_FALLBACK = 10   -- seconds after entering the world at login without LOADING_SCREEN_DISABLED
Conditions.HEAL_AFTER = 1          -- a movie or cinematic whose frame is hidden this long after its start is over
Conditions.SAMPLE = 0.2            -- seconds between two position samples (ships, zeppelins)
Conditions.STALE = 2               -- an older sample is not compared with
Conditions.CARRIED_HOLD = 3        -- seconds a "carried" sample keeps holding
Conditions.MOVED = 0.000001        -- a change of the normalised map position that counts as moving

-- The windows of an NPC interaction: they hold "npc" while shown, even without an event.
Conditions.NPC_FRAMES = { "GossipFrame", "QuestFrame", "MerchantFrame", "MailFrame", "TradeFrame", "ClassTrainerFrame",
	"BankFrame", "GuildBankFrame", "AuctionHouseFrame", "AuctionFrame", "TaxiFrame", "FlightMapFrame", "PetStableFrame" }
-- Big windows that hold "panels", whether or not the client puts them in a UI panel slot 🔍.
Conditions.PANEL_FRAMES = { "CharacterFrame", "SpellBookFrame", "PlayerSpellsFrame", "PlayerTalentFrame",
	"ClassTalentFrame", "TalentFrame", "QuestLogFrame", "ProfessionsFrame", "TradeSkillFrame", "CraftFrame",
	"FriendsFrame", "CommunitiesFrame", "GuildFrame", "CollectionsJournal", "PVEFrame", "SettingsPanel",
	"GameMenuFrame" }
Conditions.PANEL_SLOTS = { "left", "center", "right", "doublewide", "fullscreen" }
-- A panel slot never counts for these: they have their own condition, which the player may switch off.
local NOT_A_PANEL = { WorldMapFrame = true }
for _, name in ipairs(Conditions.NPC_FRAMES) do NOT_A_PANEL[name] = true end

-- event that opens -> { key, event that closes }: the pairs of the older windows
local PAIRS = {
	{ key = "gossip", open = { "GOSSIP_SHOW" }, close = "GOSSIP_CLOSED" },
	{ key = "quest", open = { "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" },
		close = "QUEST_FINISHED" },
	{ key = "merchant", open = { "MERCHANT_SHOW" }, close = "MERCHANT_CLOSED" },
	{ key = "mail", open = { "MAIL_SHOW" }, close = "MAIL_CLOSED" },
	{ key = "trade", open = { "TRADE_SHOW" }, close = "TRADE_CLOSED" },
	{ key = "taximap", open = { "TAXIMAP_OPENED" }, close = "TAXIMAP_CLOSED" },
}
-- Events that change nothing here but ask for a new look at once.
local NUDGES = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
	"WORLD_MAP_OPEN" }

local state = {
	started = false,
	interactions = {},          -- key -> true: the NPC windows the events opened
	screen = false,             -- a loading screen is up
	away = false,               -- between leaving the world and entering it
	fallbackAt = nil,           -- at login: when the loading screen counts as gone anyway
	booting = false,
	cinematic = nil,            -- monotonic start of a cinematic
	movie = nil,                -- monotonic start of a movie
	ride = nil,                 -- the last position sample
	carriedUntil = nil,
}
local listener

local function now()
	return Compat.Time.Monotonic() or Compat.Time.Server()
end

---------------------------------------------------------------------------------------------------------------------
-- The conditions
---------------------------------------------------------------------------------------------------------------------
local function anyShown(names)
	for _, name in ipairs(names) do
		if Compat.UI.FrameShown(name) == true then return true end
	end
	return false
end

-- true while the position changes although the character stands still: carried by a ship or a zeppelin.
local function carried(t)
	local last = state.ride
	if not last or t - last.at >= Conditions.SAMPLE then
		local mapID = Compat.Map.Best()
		local x, y = Compat.Map.Position(mapID)
		local speed = Compat.Unit.Speed("player")
		if x and speed then
			if last and last.map == mapID and t - last.at <= Conditions.STALE and speed == 0
				and mathAbs(x - last.x) + mathAbs(y - last.y) > Conditions.MOVED then
				state.carriedUntil = t + Conditions.CARRIED_HOLD
			end
			state.ride = { map = mapID, x = x, y = y, at = t }
		else
			state.ride, state.carriedUntil = nil, nil
		end
	end
	return state.carriedUntil ~= nil and t < state.carriedUntil
end

local checks = {
	combat = function() return ns.Restrictions.InCombat() end,
	loading = function(t)
		if state.screen and state.fallbackAt and t >= state.fallbackAt then state.screen = false end
		return state.screen or state.away
	end,
	encounter = function() return ns.Restrictions.InEncounter() end,
	npc = function() return next(state.interactions) ~= nil or anyShown(Conditions.NPC_FRAMES) end,
	panels = function()
		for _, slot in ipairs(Conditions.PANEL_SLOTS) do
			local name = Compat.UI.Panel(slot)
			if name and not NOT_A_PANEL[name] then return true end
		end
		return anyShown(Conditions.PANEL_FRAMES)
	end,
	map = function() return Compat.UI.FrameShown("WorldMapFrame") == true end,
	transport = function(t)
		local ride = carried(t)   -- sampled every time, so the next look has something to compare with
		return Compat.Unit.OnTaxi("player") == true or ride
	end,
	cinematic = function(t)
		local playing = Compat.Cinematic.Playing()
		local scene = Compat.UI.FrameShown("CinematicFrame")
		local movie = Compat.UI.FrameShown("MovieFrame")
		-- a lost CINEMATIC_STOP or a movie that ended by itself: the client's frame says it is over
		if state.cinematic and playing == false and scene == false and t - state.cinematic >= Conditions.HEAL_AFTER then
			state.cinematic = nil
		end
		if state.movie and movie == false and t - state.movie >= Conditions.HEAL_AFTER then state.movie = nil end
		return state.cinematic ~= nil or state.movie ~= nil or playing == true or scene == true or movie == true
	end,
	dead = function() return Compat.Unit.IsDeadOrGhost("player") == true end,
}

-- Whether the condition holds now, whatever the settings say; false for an unknown id or a check that fails.
function Conditions.Holds(id)
	local check = checks[id]
	if not check then return false end
	local ok, holds = pcall(check, now())
	if not ok then
		ns.Log.Error("Celebrations", "condition %s failed: %s", tostring(id), tostring(holds):sub(1, 160))
		return false
	end
	return holds == true
end

-- Whether the celebrations wait for this condition (combat and loading always, the others by the setting).
function Conditions.Enabled(id)
	if always[id] then return true end
	return checks[id] ~= nil and ns.Config:Setting("cel.wait." .. id) == true
end

-- The waited-for conditions that hold now, in the order of Conditions.IDS; empty when nothing blocks.
function Conditions.Active()
	local out = {}
	for _, id in ipairs(Conditions.IDS) do
		if Conditions.Enabled(id) and Conditions.Holds(id) then out[#out + 1] = id end
	end
	return out
end

-- The first of Conditions.Active(), or nil: the queue's look, which reads no further than it has to (in combat only
-- the combat flag is read).
function Conditions.Blocking()
	for _, id in ipairs(Conditions.IDS) do
		if Conditions.Enabled(id) and Conditions.Holds(id) then return id end
	end
	return nil
end

-- fn() is called after every game event that may change a condition (one listener: the queue).
function Conditions.Listen(fn) listener = fn end

local function changed()
	if listener then listener() end
end

---------------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------------
local function closeAll() state.interactions = {} end

local handlers = {}

function handlers.LOADING_SCREEN_ENABLED()
	state.screen, state.fallbackAt = true, nil
	closeAll()
end

function handlers.LOADING_SCREEN_DISABLED()
	state.screen, state.fallbackAt, state.booting = false, nil, false
end

function handlers.PLAYER_LEAVING_WORLD()
	state.away = true
	closeAll()
end

function handlers.PLAYER_ENTERING_WORLD()
	state.away = false
	if state.booting and state.screen then state.fallbackAt = now() + Conditions.LOADING_FALLBACK end
	state.booting = false
end

function handlers.CINEMATIC_START() state.cinematic = now() end
function handlers.CINEMATIC_STOP() state.cinematic = nil end
function handlers.PLAY_MOVIE() state.movie = now() end
function handlers.STOP_MOVIE() state.movie = nil end

local function interactionKey(kind)
	if Safe.IsSecret(kind) or type(kind) ~= "number" then return nil end
	return "type:" .. tostring(kind)
end

function handlers.PLAYER_INTERACTION_MANAGER_FRAME_SHOW(kind)
	state.interactions[interactionKey(kind) or "type:?"] = true
end

function handlers.PLAYER_INTERACTION_MANAGER_FRAME_HIDE(kind)
	local key = interactionKey(kind)
	if key then
		state.interactions[key], state.interactions["type:?"] = nil, nil
		return
	end
	-- which window closed is unknown: every window of the manager counts as closed
	for other in pairs(state.interactions) do
		if other:find("^type:") then state.interactions[other] = nil end
	end
end

for _, pair in ipairs(PAIRS) do
	for _, event in ipairs(pair.open) do handlers[event] = function() state.interactions[pair.key] = true end end
	handlers[pair.close] = function() state.interactions[pair.key] = nil end
end

for _, event in ipairs(NUDGES) do handlers[event] = function() end end

Conditions.EVENTS = {}
for event in pairs(handlers) do Conditions.EVENTS[#Conditions.EVENTS + 1] = event end
table.sort(Conditions.EVENTS)

local events = LibStub("AceEvent-3.0"):Embed({})
Conditions.registered = {}

local function onRestriction(key)
	if key == "combat" or key == "encounter" then changed() end
end

-- Registers the events (the queue calls it at PLAYER_LOGIN, only with the switch on). An event the client does not
-- have is skipped.
function Conditions:Start()
	if state.started then return end
	state.started = true
	for _, event in ipairs(Conditions.EVENTS) do
		local ok = pcall(events.RegisterEvent, events, event, function(_, ...)
			handlers[event](...)
			changed()
		end)
		Conditions.registered[event] = ok or nil
		if not ok then ns.Log.Warn("Celebrations", "event %s could not be registered", event) end
	end
	-- At PLAYER_LOGIN the loading screen is still up; without the event that ends it, nothing waits for one.
	state.booting = true
	state.screen = Conditions.registered.LOADING_SCREEN_DISABLED == true
	ns.Bus:On("RESTRICTIONS_CHANGED", onRestriction)
end
