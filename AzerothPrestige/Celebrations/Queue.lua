-- Queue: the celebrations waiting to be shown, their intensity level, and the states IDLE, QUEUED, WAITING, PLAYING
-- and SUSPENDED (SPEC-09 §15.2-§15.4, SPEC-11 Q4, SPEC-01 §9.18). Lua 5.1. New in Azeroth Prestige. No frame here:
-- the renderers (M3.9) are the "player" given to Queue.SetPlayer.
--
--   IDLE       nothing waits
--   QUEUED     something waits, nothing blocks: it starts when the combine window and the pause are over
--   WAITING    something waits and a condition blocks (Celebrations/Conditions.lua)
--   PLAYING    the player shows a celebration
--   SUSPENDED  a condition appeared while it played; it resumes from where it stopped
--
-- The saved data is AzerothPrestigeCharDB.celebrationQueue (absent while empty), a list of entries
--   { id = n, kind = "promo" | "demotion" | "summary", items = { item, ... } }
-- with the items
--   { cat, from, to, at, n }          a promotion on the ladder (cat may be "GP")
--   { cat, apex, at, n }              an entry into, or a rise within, the apex ranks
--   { cat, lost, apex | to, at, n }   an apex lost: `apex` or the step `to` is the rank now
-- The celebration that plays stays in the list until it ends, so a /reload or a logout shows it again.
--
-- Promotions come from the bus (PROMOTION; those of the backfill are skipped). The apex ranks come with M6, which
-- calls Queue.AddApex and Queue.AddDemotion. With the switch "celebrations" off nothing is listened to or saved
-- (ADR 0017).
--
-- The player: player:Start(celebration, done), player:Suspend(), player:Resume(position), player:Stop(). `position`
-- is the seconds already played; done("done" | "skip") ends the celebration, once. A player that raises loses the
-- celebration (logged), so one bad scene cannot hold the queue.
local _, ns = ...

local Queue = {}
ns.CelebrationQueue, ns.modules = Queue, ns.modules or {}
ns.modules.CelebrationQueue = Queue

local type, pairs, ipairs, tostring, pcall = type, pairs, ipairs, tostring, pcall
local floor, huge, max = math.floor, math.huge, math.max
local tsort, insertAt, removeAt, concat = table.sort, table.insert, table.remove, table.concat
local Config, Ladder, Conditions = ns.Config, ns.Ladder, ns.CelebrationConditions

Queue.COMBINE_WINDOW = 3    -- SPEC-11 Q4 (single point): promotions this close make one celebration
Queue.SETTLE = 1            -- seconds nothing starts or resumes after a block ends or a celebration ends
Queue.POLL = 0.25           -- how often the conditions are read while something waits or plays
Queue.EXPIRY = 24 * 3600    -- older than this in the queue: one summary toast
Queue.TAG = "Celebrations.poll"
Queue.STATES = { "IDLE", "QUEUED", "WAITING", "PLAYING", "SUSPENDED" }
-- The level of a celebration and how intense it is: the form it takes (SPEC-09 §15.4: 1 toast, 2 panel, 3 scene,
-- 4 cinematic). The demotion has the form of level 3, the summary of what expired that of level 1.
Queue.LEVELS = { division = 1, material = 2, family = 3, apex = 4, demotion = 3, summary = 1 }

local CATEGORY = { GP = 0 }
for i, cat in ipairs(Ladder.CATEGORIES) do CATEGORY[cat] = i end
local APEX = {}
for i, apex in ipairs(Ladder.APEX) do APEX[apex.id] = i end

local state = "IDLE"
local started = false
local player
local current            -- { entry, token, position, since } while PLAYING or SUSPENDED
local loaded             -- the character's table the queue was read from
local nextId = 1
local addedAt = {}       -- id -> monotonic time of the last promotion that joined the entry (not saved)
local wasBlocked = true  -- the first look after a start counts as the end of a block
local clearedAt, endedAt, blockedBy
local evaluating = false

local serverNow, steadyNow = ns.Clock.Server, ns.Clock.Steady

local function on()
	return ns.Features.On("celebrations") == true
end

-- A whole number between low and high, never infinity. Network/Sync's wholeWithin lets it pass when high is math.huge.
local function finiteWholeWithin(v, low, high)
	return type(v) == "number" and v == floor(v) and v >= low and v <= high and v < huge
end

---------------------------------------------------------------------------------------------------------------------
-- Items: pure helpers
---------------------------------------------------------------------------------------------------------------------
-- The level of one item: "demotion", "apex", else "family", "material" or "division" by what the promotion crossed.
function Queue.ItemLevel(item)
	if item.lost then return "demotion" end
	if item.apex then return "apex" end
	local fromTier, _, _, fromFamily = Ladder.StepInfo(item.from)
	local toTier, _, _, toFamily = Ladder.StepInfo(item.to)
	if fromFamily ~= toFamily then return "family" end
	if fromTier ~= toTier then return "material" end
	return "division"
end

-- How high the rank of an item is: an apex rank above every step.
local function importance(item)
	local apex = item.lost or item.apex
	if apex then return Ladder.STEPS + APEX[apex] end
	return item.to
end

-- The order of a celebration: the Global first, then the highest rank, then the order of the categories.
local function ordered(a, b)
	if (a.cat == "GP") ~= (b.cat == "GP") then return a.cat == "GP" end
	local ia, ib = importance(a), importance(b)
	if ia ~= ib then return ia > ib end
	if CATEGORY[a.cat] ~= CATEGORY[b.cat] then return CATEGORY[a.cat] < CATEGORY[b.cat] end
	return (a.lost and 1 or 0) < (b.lost and 1 or 0)
end

-- Adds the item to the list; the same category and the same sort of change become one item.
local function merge(items, item)
	for _, other in ipairs(items) do
		if other.cat == item.cat and (other.lost ~= nil) == (item.lost ~= nil)
			and (other.apex ~= nil and other.lost == nil) == (item.apex ~= nil and item.lost == nil) then
			if item.lost then
				if APEX[item.lost] > APEX[other.lost] then other.lost = item.lost end
				if item.at >= other.at then other.apex, other.to = item.apex, item.to end   -- the rank now: the newest
			elseif item.apex then
				if APEX[item.apex] > APEX[other.apex] then other.apex = item.apex end
			else
				if item.from < other.from then other.from = item.from end
				if item.to > other.to then other.to = item.to end
			end
			other.at = max(other.at, item.at)
			other.n = other.n + item.n
			return
		end
	end
	items[#items + 1] = item
end

-- A clean copy of a saved item, or nil. t: the time that replaces one in the future.
local function cleanItem(raw, t)
	if type(raw) ~= "table" or not CATEGORY[raw.cat] then return nil end
	if not finiteWholeWithin(raw.at, 0, huge) then return nil end
	local item = { cat = raw.cat, at = raw.at, n = finiteWholeWithin(raw.n, 1, 1000000) and raw.n or 1 }
	if t > 0 and item.at > t then item.at = t end
	if raw.lost ~= nil then
		if not APEX[raw.lost] then return nil end
		item.lost = raw.lost
		if APEX[raw.apex] then
			item.apex = raw.apex
		elseif finiteWholeWithin(raw.to, 1, Ladder.STEPS) then
			item.to = raw.to
		else
			return nil
		end
	elseif raw.apex ~= nil then
		if not APEX[raw.apex] then return nil end
		item.apex = raw.apex
	else
		if not (finiteWholeWithin(raw.from, 1, Ladder.STEPS) and finiteWholeWithin(raw.to, 1, Ladder.STEPS) and raw.from < raw.to) then
			return nil
		end
		item.from, item.to = raw.from, raw.to
	end
	return item
end

local function copyItem(item)
	local out = {}
	for k, v in pairs(item) do out[k] = v end
	return out
end

-- What the player gets, a copy of the entry: { id, level, intensity, items (in order, each with its level), main (the
-- first: the emblem of the scene) }; a summary has also count (the promotions it stands for) and best (the highest
-- rank reached, nil when it holds only lost ranks).
local function view(entry)
	local items = {}
	for i, item in ipairs(entry.items) do
		items[i] = copyItem(item)
		items[i].level = Queue.ItemLevel(item)
	end
	tsort(items, ordered)
	local level
	if entry.kind == "promo" then
		for _, item in ipairs(items) do
			if not level or Queue.LEVELS[item.level] > Queue.LEVELS[level] then level = item.level end
		end
	else
		level = entry.kind
	end
	local out = { id = entry.id, level = level, intensity = Queue.LEVELS[level], items = items, main = items[1] }
	if entry.kind == "summary" then
		out.count = 0
		for _, item in ipairs(items) do
			if not item.lost then
				out.count = out.count + item.n
				if not out.best or importance(item) > importance(out.best) then out.best = item end
			end
		end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- The saved list
---------------------------------------------------------------------------------------------------------------------
local KINDS = { promo = true, demotion = true, summary = true }

-- Reads the saved queue: broken entries and items go to char.bad, entries of the same kind become one (the
-- celebration a /reload interrupted joins what arrived after it).
local function load(db)
	local played = current
	loaded, current, addedAt, nextId = db, nil, {}, 1
	if played then   -- it was of the table before this one (Config:SetAsideFormer, Config:PutHistory)
		state = "QUEUED"
		if player and player.Stop then pcall(player.Stop, player) end
	end
	local raw = db.celebrationQueue
	if type(raw) ~= "table" then
		db.celebrationQueue = nil
		return
	end
	local t = serverNow()
	local keys = {}
	for k in pairs(raw) do keys[#keys + 1] = k end
	tsort(keys, function(a, b)
		if type(a) == "number" and type(b) == "number" then return a < b end
		return type(a) == "number" and type(b) ~= "number"
	end)
	local list, byKind = {}, {}
	for _, k in ipairs(keys) do
		local entry = raw[k]
		local bad = true
		if type(entry) == "table" and KINDS[entry.kind] and type(entry.items) == "table" then
			bad = false
			local target = byKind[entry.kind]
			for _, saved in ipairs(entry.items) do
				local item = cleanItem(saved, t)
				if item and (entry.kind == "summary" or (item.lost ~= nil) == (entry.kind == "demotion")) then
					if not target then
						target = { id = finiteWholeWithin(entry.id, 1, 1000000000) and entry.id or nil, kind = entry.kind, items = {} }
						byKind[entry.kind] = target
						list[#list + 1] = target
					end
					merge(target.items, item)
				else
					bad = true
				end
			end
		end
		if bad then Config.SetAside(db, "celebrationQueue", "BAD_CELEBRATION", entry, t) end
	end
	local used = {}
	for _, entry in ipairs(list) do
		if entry.id and not used[entry.id] then
			used[entry.id] = true
			nextId = max(nextId, entry.id + 1)
		else
			entry.id = nil
		end
	end
	for _, entry in ipairs(list) do
		if not entry.id then
			entry.id, nextId = nextId, nextId + 1
		end
	end
	db.celebrationQueue = #list > 0 and list or nil
end

local function database()
	local db = Config:Char()
	if db and db ~= loaded then load(db) end
	return db
end

local function entries()
	local db = database()
	return db and db.celebrationQueue or nil
end

local function remove(entry)
	local list = entries()
	if not list then return end
	for i, other in ipairs(list) do
		if other == entry then
			removeAt(list, i)
			break
		end
	end
	addedAt[entry.id] = nil
	if #list == 0 then loaded.celebrationQueue = nil end
end

-- The waiting entry of a kind (never the one that plays).
local function waiting(kind)
	for _, entry in ipairs(entries() or {}) do
		if entry.kind == kind and not (current and current.entry == entry) then return entry end
	end
	return nil
end

local function newEntry(kind, first)
	local db = database()
	local list = db.celebrationQueue
	if not list then
		list = {}
		db.celebrationQueue = list
	end
	local entry = { id = nextId, kind = kind, items = {} }
	nextId = nextId + 1
	if first then insertAt(list, 1, entry) else list[#list + 1] = entry end
	return entry
end

-- What is next: the summary of what expired, else the oldest waiting entry.
local function nextEntry()
	local summary = waiting("summary")
	if summary then return summary end
	for _, entry in ipairs(entries() or {}) do
		if not (current and current.entry == entry) then return entry end
	end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- Expiry (SPEC-09 §15.2): older than 24 h becomes one summary
---------------------------------------------------------------------------------------------------------------------
local function allOld(entry, t)
	for _, item in ipairs(entry.items) do
		if t - item.at <= Queue.EXPIRY then return false end
	end
	return true
end

local function expire()
	local list = entries()
	if not list then return end
	local t = serverNow()
	-- one that has waited suspended for a day is given up too (a scene that plays is left alone)
	if current and state == "SUSPENDED" and current.entry.kind ~= "summary" and allOld(current.entry, t) then
		current = nil
		state = "QUEUED"
		if player and player.Stop then pcall(player.Stop, player) end
	end
	local snapshot = {}
	for i, entry in ipairs(list) do snapshot[i] = entry end
	for _, entry in ipairs(snapshot) do
		if entry.kind ~= "summary" and not (current and current.entry == entry) then
			local kept, old = {}, {}
			for _, item in ipairs(entry.items) do
				local into = (t - item.at > Queue.EXPIRY) and old or kept
				into[#into + 1] = item
			end
			if #old > 0 then
				local summary = waiting("summary") or newEntry("summary", true)
				for _, item in ipairs(old) do merge(summary.items, item) end
				entry.items = kept
				if #kept == 0 then
					remove(entry)
					ns.Bus:Emit("CELEBRATION_ENDED", entry.id, "expired")
				end
				ns.Bus:Emit("CELEBRATION_QUEUED", summary.id, "summary")
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The state machine
---------------------------------------------------------------------------------------------------------------------
-- The conditions are read on a timer only while there is something to show and a player to show it.
local function updatePoll()
	local needed = started and player ~= nil and (current ~= nil or nextEntry() ~= nil)
	local running = ns.Timers:Waiting(Queue.TAG)
	if needed and not running then
		ns.Timers:Every(Queue.POLL, function() Queue.Evaluate() end, Queue.TAG)
	elseif running and not needed then
		ns.Timers:Cancel(Queue.TAG)
	end
end

local function finish(how)
	local entry = current.entry
	current = nil
	endedAt = steadyNow()
	remove(entry)
	state = nextEntry() and "QUEUED" or "IDLE"
	ns.Log.Debug("Celebrations", "celebration %d ended: %s", entry.id, how)
	ns.Bus:Emit("CELEBRATION_ENDED", entry.id, how)
	updatePoll()
end

-- Calls a method of the player; a failure ends the celebration.
local function tell(method, ...)
	local fn = player and player[method]
	if type(fn) ~= "function" then return end
	local token = current and current.token
	local ok, err = pcall(fn, player, ...)
	if not ok then
		ns.Log.Error("Celebrations", "the player failed in %s: %s", method, tostring(err):sub(1, 160))
		if current and current.token == token then finish("error") end
	end
end

local function start(entry)
	local token = {}
	current = { entry = entry, token = token, position = 0, since = steadyNow() }
	addedAt[entry.id] = nil
	state = "PLAYING"
	local celebration = view(entry)
	ns.Bus:Emit("CELEBRATION_STARTED", entry.id, celebration.level)
	tell("Start", celebration, function(how)
		if not current or current.token ~= token then return false end
		finish(how == "skip" and "skip" or "done")
		return true
	end)
end

local function ready(entry, t)
	if clearedAt and t - clearedAt < Queue.SETTLE then return false end
	if endedAt and t - endedAt < Queue.SETTLE then return false end
	local added = addedAt[entry.id]
	return not (added and t - added < Queue.COMBINE_WINDOW)
end

local function step()
	expire()
	if not current and not nextEntry() then
		state, blockedBy = "IDLE", nil
		return
	end
	local t = steadyNow()
	-- Not while the saved queue may be of a deleted character (D-66)
	blockedBy = Config.undecided and "character" or Conditions.Blocking()
	if blockedBy then
		wasBlocked, clearedAt = true, nil
	elseif wasBlocked then
		wasBlocked, clearedAt = false, t
	end
	if current then
		if state == "PLAYING" and blockedBy then
			current.position = current.position + max(t - current.since, 0)
			state = "SUSPENDED"
			tell("Suspend")
		elseif state == "SUSPENDED" and not blockedBy and t - clearedAt >= Queue.SETTLE then
			current.since = t
			state = "PLAYING"
			tell("Resume", current.position)
		end
	elseif blockedBy then
		state = "WAITING"
	else
		state = "QUEUED"
		local entry = nextEntry()
		if player and ready(entry, t) then start(entry) end
	end
end

-- Looks at the queue and the conditions and moves on. Called by the timer, by the events of the conditions and after
-- every addition; before Queue.Start it does nothing.
function Queue.Evaluate()
	if not started or evaluating then return state end
	evaluating = true
	local ok, err = pcall(step)
	evaluating = false
	if not ok then ns.Log.Error("Celebrations", "the queue failed: %s", tostring(err):sub(1, 160)) end
	updatePoll()
	return state
end

---------------------------------------------------------------------------------------------------------------------
-- Additions
---------------------------------------------------------------------------------------------------------------------
local function add(kind, item)
	if not on() then return false, "OFF" end
	if not database() then return false, "NOT_LOADED" end
	local t = serverNow()
	item.at, item.n = t, 1
	if not cleanItem(item, t) then return false, "BAD_CELEBRATION" end
	local entry = waiting(kind) or newEntry(kind)
	merge(entry.items, item)
	addedAt[entry.id] = steadyNow()
	if state == "IDLE" then state = "QUEUED" end
	ns.Bus:Emit("CELEBRATION_QUEUED", entry.id, view(entry).level)
	Queue.Evaluate()
	return true
end

-- A promotion of the ladder (the arguments of PROMOTION); src = "BF" (the import of the first start) is not
-- celebrated. Returns true, or false and "BACKFILL" | "OFF" | "NOT_LOADED" | "BAD_CELEBRATION".
function Queue.AddPromotion(cat, fromStep, toStep, _, src)
	if src == "BF" then return false, "BACKFILL" end
	return add("promo", { cat = cat, from = fromStep, to = toStep })
end

-- An entry into, or a rise within, the apex ranks (M6): `apex` is the id of Ladder.APEX.
function Queue.AddApex(cat, apex)
	if apex == nil then return false, "BAD_CELEBRATION" end
	return add("promo", { cat = cat, apex = apex })
end

-- An apex rank lost at the weekly reset (M6): `rank` is what the character holds now, an apex id or a ladder step.
function Queue.AddDemotion(cat, lost, rank)
	if lost == nil then return false, "BAD_CELEBRATION" end
	local item = { cat = cat, lost = lost }
	if type(rank) == "string" then item.apex = rank else item.to = rank end
	return add("demotion", item)
end

---------------------------------------------------------------------------------------------------------------------
-- Readers and the player
---------------------------------------------------------------------------------------------------------------------
function Queue.State() return state end

-- The first condition that blocked at the last look, or nil.
function Queue.BlockedBy() return blockedBy end

-- The celebration that plays or is suspended (a copy), or nil.
function Queue.Current()
	return current and view(current.entry) or nil
end

-- The celebrations that wait, the next one first (copies).
function Queue.Pending()
	local out = {}
	local first = nextEntry()
	if first then out[1] = view(first) end
	for _, entry in ipairs(entries() or {}) do
		if entry ~= first and not (current and current.entry == entry) then out[#out + 1] = view(entry) end
	end
	return out
end

-- Gives the queue the one that shows the celebrations (M3.9; the tests give a stub). nil takes it away: a
-- celebration that was playing waits again.
function Queue.SetPlayer(new)
	if new ~= nil and (type(new) ~= "table" or type(new.Start) ~= "function") then return false end
	if current and player and new ~= player then
		local old = player
		current = nil
		state = "QUEUED"
		if old.Stop then pcall(old.Stop, old) end
	end
	player = new
	Queue.Evaluate()
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------------------------------------------------
local function onPromotion(...) Queue.AddPromotion(...) end
local function onSetting(key)
	if type(key) == "string" and key:find("^cel%.") then Queue.Evaluate() end
end

-- The saved data is another one: what plays stops at once, before it can end and come again from the new queue.
local function onOtherData(_, late)
	if late then Queue.Evaluate() end
end

-- At ADDON_LOADED, with the switch on: reads the saved queue and listens to the promotions, so that those of the
-- recompute at login are not lost.
function Queue.Attach()
	if not on() then return false end
	database()
	ns.Bus:On("PROMOTION", onPromotion)
	ns.Bus:On("CHARACTER_REGISTERED", onOtherData)
	return true
end

-- At PLAYER_LOGIN, with the switch on: the conditions start and the queue begins to move.
function Queue.Start()
	if started or not on() then return false end
	Queue.Attach()
	started, wasBlocked = true, true
	Conditions:Start()
	Conditions.Listen(Queue.Evaluate)
	ns.Bus:On("SETTINGS_CHANGED", onSetting)
	Queue.Evaluate()
	return true
end

function Queue:DebugLines()
	if not on() then return { "Switch celebrations: off" } end
	local parts = {}
	for _, entry in ipairs(entries() or {}) do
		parts[#parts + 1] = ("%d %s (%d item(s))%s"):format(entry.id, view(entry).level, #entry.items,
			current and current.entry == entry and " current" or "")
	end
	local active = started and Conditions.Active() or {}
	return {
		("State: %s; player: %s; polling: %s"):format(state, player and "yes" or "none",
			ns.Timers:Waiting(Queue.TAG) and "on" or "off"),
		"Blocking now: " .. (#active > 0 and concat(active, ", ") or "nothing"),
		"Queue: " .. (#parts > 0 and concat(parts, "; ") or "empty"),
	}
end

ns.Bus:On("CONFIG_LOADED", function() Queue.Attach() end)
ns.OnEnable(function() Queue.Start() end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Celebrations", function() return Queue:DebugLines() end)
end
