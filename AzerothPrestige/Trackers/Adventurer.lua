-- Trackers/Adventurer: quest turn-ins, the traits of the quests, storylines and reputation standings (SPEC-03 §7.4,
-- §7.12.3, SPEC-02 §8.6.2, §8.7, SPEC-01 §9.12.2, SPEC-11 Q24, Q26, Q28, R11). Lua 5.1. New in Azeroth Prestige (step
-- M2.4), behind the switch "adventurer".
--
-- Every source is still an assumption (🔍 I6-I8, I10, SPEC-03 §7.12.10) until the M0 probe runs: the client is read
-- only through ns.Compat, a secret value is skipped, and only the primary sources are used (the fallback of the
-- turn-in, QUEST_REMOVED with the completed flag, waits for M0.9). Only a turn-in gives points: accepting or
-- abandoning a quest gives nothing. ADV_LEGACY has no code (🔍 V7, risk R11): no Legacy source is known until M0.9.
-- ADV_STORY needs the storylines of Data/Quests.lua, which ships empty until the owner chooses them (Q28).
--
-- The anti-boost flags are those of Domain/Boost/ (an objective advanced, or reputation gained, while BOOSTED): the
-- tracker passes the quest or the faction to the ledger, then clears the flag (turn-in, abandon, recorded standing).
--
-- The client sends many UPDATE_FACTION together and says nothing of what changed: the list is read once for all of them,
-- REP_DELAY seconds after the first (#96). A gain keeps the time and the group of its event, and whatever waits is read
-- before the boost state changes (Boost:BeforeChange) and at the logout, so the delay never changes a verdict.
--
-- Saved state, CharDB.trackers.adventurer (SPEC-04 §10.1):
--   log = { [questID] = { l, e, rp } }   the traits of the quests in the log (level, elite or group, repeatable),
--                                        dropped at the turn-in or the abandon
--   rep = { [factionID] = standing }     the baseline of the standings 1..8: the highest one seen, never lowered
local _, ns = ...
local Adventurer = {}
ns.Adventurer, ns.modules = Adventurer, ns.modules or {}
ns.modules.Adventurer = Adventurer

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, ipairs, next = type, pairs, ipairs, next
local mathMax, mathMin = math.max, math.min
local tsort = table.sort

Adventurer.ABANDON_WINDOW = 2      -- seconds between a quest leaving the log and its turn-in, in either order
Adventurer.SCAN_DELAY = 1          -- the quest log is read at most once in this many seconds
Adventurer.REP_DELAY = 1           -- and so is the reputation list
Adventurer.FIRST_STANDING = 5      -- Friendly: the first standing that gives points
Adventurer.LAST_STANDING = 8       -- Exalted
-- Enum.QuestTag: Group, Raid, Dungeon, Heroic, Raid10, Raid25 (🔍 I7)
Adventurer.GROUP_TAGS = { [1] = true, [62] = true, [81] = true, [85] = true, [88] = true, [89] = true }
-- Enum.QuestFrequency: Daily, Weekly (🔍 I7)
Adventurer.REPEATING = { [1] = true, [2] = true }
local SCAN_TAG, REMOVED_TAG, REP_TAG = "adventurer.scan", "adventurer.removed.", "adventurer.reputation"

-- What this session knows and does not save.
local session = {
	read = {},       -- questID -> true: its traits were read from the log since the login
	turnedIn = {},   -- questID -> the time of its turn-in
	removed = {},    -- questID -> true: it left the log and the turn-in may still come
	before = {},     -- questID -> was it flagged completed while it was in the log (nil: not known): a repeatable one done
	                 -- before, so the flag will not say how it left the log
	cleaned = false, -- the saved traits of quests no longer in the log were dropped
	gain = nil,      -- { t, pl, gmx } of the first UPDATE_FACTION whose reading still waits
}

local finite = ns.Values.Finite

-- A whole number above 0 that the client lets the addon read, else nil (a secret is never compared).
local positive = ns.Values.PositiveWholeOrNil

local serverNow, steadyNow = ns.Clock.Server, ns.Clock.Steady

---------------------------------------------------------------------------------------------------------------------
-- Pure
---------------------------------------------------------------------------------------------------------------------
-- A daily, weekly or repeatable quest. traits.rp, when it is there, is the answer (Data/Quests.lua, or what was saved);
-- else the client's `repeatable` and `frequency` (Compat.Quests.Traits).
function Adventurer.Repeatable(traits)
	if type(traits) ~= "table" then return false end
	if type(traits.rp) == "boolean" then return traits.rp end
	return traits.repeatable == true or Adventurer.REPEATING[traits.frequency or 0] == true
end

-- An elite or group quest. traits.e, when it is there, is the answer; else the client's `elite` and a group, dungeon or
-- raid tag.
function Adventurer.Elite(traits)
	if type(traits) ~= "table" then return false end
	if type(traits.e) == "boolean" then return traits.e end
	return traits.elite == true or Adventurer.GROUP_TAGS[traits.tag or 0] == true
end

-- L of a quest (SPEC-03 §7.12.7): the entry of Data/Quests.lua, else the level the client gave. nil = unknown: the
-- event is recorded without l and is worth the minimum of its rule, with no low-level divisor (Q26).
function Adventurer.Level(questID, traits)
	local entry = ns.Quests.Quest(questID)
	if entry and positive(entry.l) then return entry.l end
	return type(traits) == "table" and positive(traits.l) or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The traits of the quests
---------------------------------------------------------------------------------------------------------------------
-- state.log, the saved traits.
local function savedTraits(state)
	if type(state.log) ~= "table" then state.log = {} end
	return state.log
end

-- { l, e, rp } of a saved entry and a reading of the client (either may be nil). The level read now wins, or the saved
-- one with `keepLevel`; a quest seen once as elite or repeatable stays so (a flag that stops answering takes nothing
-- back).
local function combine(saved, now, keepLevel)
	saved = type(saved) == "table" and saved or {}
	now = now or {}
	local a, b = now, saved
	if keepLevel then a, b = saved, now end
	return {
		l = positive(a.l) or positive(b.l),
		e = saved.e == true or Adventurer.Elite(now),
		rp = saved.rp == true or Adventurer.Repeatable(now),
	}
end

local function read(quests, questID)
	local now = ns.Compat.Quests.Traits(questID)
	if not now then return end
	quests[questID] = combine(quests[questID], now)
end

-- The traits of the quest at its turn-in: what was saved while it was in the log (its level wins), filled with what the
-- client says now; the flags of Data/Quests.lua win over both (§7.12.3).
local function traitsAtTurnIn(quests, questID)
	local out = combine(quests[questID], ns.Compat.Quests.Traits(questID), true)
	local entry = ns.Quests.Quest(questID)
	if entry then
		if entry.e ~= nil then out.e = entry.e == true end
		if entry.rp ~= nil then out.rp = entry.rp == true end
	end
	return out
end

-- Reads the quests of the log that were not read yet this session (or whose level is still unknown). The first scan
-- that reads the whole log also drops the saved traits of the quests that are gone (turned in or abandoned unseen).
local function scan(tracker)
	local ids, whole = ns.Compat.Quests.InLog()
	if #ids == 0 then return end
	local quests = savedTraits(tracker:State())
	local listed = {}
	for _, questID in ipairs(ids) do
		listed[questID] = true
		if session.before[questID] == nil then session.before[questID] = ns.Compat.Quests.IsCompleted(questID) end
		local saved = quests[questID]
		if not (session.read[questID] and type(saved) == "table" and saved.l) then
			read(quests, questID)
			-- Only a reading of a listed quest counts: at QUEST_ACCEPTED the log may not show its frequency yet.
			session.read[questID] = true
		end
	end
	if session.cleaned or not whole then return end   -- a quest that was only not read keeps its traits
	session.cleaned = true
	for questID in pairs(quests) do
		if not listed[questID] and not session.removed[questID] then quests[questID] = nil end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Turn-in
---------------------------------------------------------------------------------------------------------------------
-- ADV_QUEST, or ADV_QUEST_ELITE in its place (Q24): once per quest, or once per turn-in of a repeatable one.
local function recordQuest(tracker, questID, traits, t)
	local Key = ns.Trackers.Key
	local k = Adventurer.Repeatable(traits) and Key("qr", questID, t) or Key("q", questID)
	if not k then return tracker:Skip("NO_DATA") end
	-- Both keys of the pair: an elite flag that changed never gives the quest twice.
	if tracker:Consumed("ADV_QUEST", k) or tracker:Consumed("ADV_QUEST_ELITE", k) then
		return tracker:Skip("CONSUMED")
	end
	local rule = Adventurer.Elite(traits) and "ADV_QUEST_ELITE" or "ADV_QUEST"
	tracker:Record(rule, k, { l = Adventurer.Level(questID, traits) }, { t = t, span = { quest = questID } })
end

-- true when every quest of the chain is completed; the one just turned in counts, flagged yet or not.
local function complete(chain, turnedIn)
	if type(chain) ~= "table" or type(chain.q) ~= "table" or #chain.q == 0 then return false end
	for _, questID in ipairs(chain.q) do
		if questID ~= turnedIn and ns.Compat.Quests.IsCompleted(questID) ~= true then return false end
	end
	return true
end

-- ADV_STORY for every storyline this turn-in completes (Data/Quests.lua, Q28).
local function recordStories(tracker, questID, t)
	for _, chainId in ipairs(ns.Quests.ChainsOf(questID)) do
		local chain = ns.Quests.Chain(chainId)
		local k = ns.Trackers.Key("st", chainId)
		if k and not tracker:Consumed("ADV_STORY", k) and complete(chain, questID) then
			if finite(chain.v) then
				tracker:Record("ADV_STORY", k, { v = chain.v }, { t = t, span = { quest = questID } })
			else
				tracker:Skip("NO_DATA")   -- without a value the key would be used for nothing
			end
		end
	end
end

local function onTurnedIn(tracker, id)
	local questID = positive(id)
	if not questID then return tracker:Skip("SECRET") end
	local t = serverNow()
	session.turnedIn[questID] = t
	if session.removed[questID] then
		session.removed[questID] = nil
		ns.Timers:Cancel(REMOVED_TAG .. questID)
	end
	local quests = savedTraits(tracker:State())
	local traits = traitsAtTurnIn(quests, questID)
	quests[questID], session.read[questID], session.before[questID] = nil, nil, nil
	recordQuest(tracker, questID, traits, t)
	recordStories(tracker, questID, t)
	if ns.Boost then ns.Boost:ClearQuest(questID) end   -- after the verdicts: the flag has served
end

---------------------------------------------------------------------------------------------------------------------
-- Abandon and accept
---------------------------------------------------------------------------------------------------------------------
-- A quest that left the log without a turn-in: abandoned. Its boost flag goes with its progress. One that the client says is
-- completed was turned in, and nobody told us: its flag stays for the turn-in. But of one done before it says so all the
-- time: there only the turn-in counts, and the wait for it is over. Unless it is in the log again (`again`: it was just
-- accepted, and what left was the one before).
local function abandon(tracker, questID, again)
	if not session.removed[questID] then return end
	session.removed[questID] = nil
	ns.Timers:Cancel(REMOVED_TAG .. questID)
	if not tracker:On() then return end
	local Quests = ns.Compat.Quests
	if Quests.IsCompleted(questID) == true
		and (session.before[questID] ~= true or (not again and Quests.IsOnQuest(questID) == true)) then return end
	savedTraits(tracker:State())[questID], session.read[questID], session.before[questID] = nil, nil, nil
	if ns.Boost then ns.Boost:ClearQuest(questID) end
end

-- Waits for the turn-in, then it was an abandon. When the wait took much longer the client was standing still, and the turn-in
-- may be in what it has not told yet: once more.
local function waitForTurnIn(tracker, questID)
	local from = steadyNow()
	ns.Timers:After(Adventurer.ABANDON_WINDOW, function()
		if steadyNow() - from > Adventurer.ABANDON_WINDOW + 1 then return waitForTurnIn(tracker, questID) end
		abandon(tracker, questID)
	end, REMOVED_TAG .. questID)
end

-- The order of QUEST_REMOVED and QUEST_TURNED_IN is not known (🔍 I6): the removal waits for the turn-in.
local function onRemoved(tracker, id)
	local questID = positive(id)
	if not questID then return tracker:Skip("SECRET") end
	local done = session.turnedIn[questID]
	if done and serverNow() - done <= Adventurer.ABANDON_WINDOW then return end
	session.removed[questID] = true
	waitForTurnIn(tracker, questID)
end

local function onAccepted(tracker, id)
	local questID = positive(id)
	if not questID then return tracker:Skip("SECRET") end
	abandon(tracker, questID, true)   -- taken again before the wait was over: the removal was an abandon
	if ns.Boost then ns.Boost:QuestAccepted(questID) end
	session.turnedIn[questID], session.read[questID] = nil, nil
	session.before[questID] = ns.Compat.Quests.IsCompleted(questID)
	local quests = savedTraits(tracker:State())
	quests[questID] = nil
	read(quests, questID)
end

---------------------------------------------------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------------------------------------------------
-- One ADV_REP_STANDING for each standing from Friendly up that a faction passed since its baseline. A faction seen for
-- the first time only gets its baseline, and the backfill imports what it already had (Q27). Without a character key
-- nothing moves: the gain would be lost. What waited for a later reading is read now, as of its event.
local function checkReputation(tracker)
	local gain = session.gain or { t = serverNow() }
	session.gain = nil
	ns.Timers:Cancel(REP_TAG)
	if not tracker:HasKey() then return end
	local current = ns.Compat.Reputation.Reactions()
	if next(current) == nil then return end
	local state = tracker:State()
	if type(state.rep) ~= "table" then state.rep = {} end
	local baseline = state.rep
	local ids, new = {}, false
	for factionID in pairs(current) do ids[#ids + 1] = factionID end
	tsort(ids)
	for _, factionID in ipairs(ids) do
		local standing, before = current[factionID], positive(baseline[factionID])
		if not before then
			baseline[factionID] = standing
			new = true
		elseif standing > before then
			baseline[factionID] = standing
			local from = mathMax(before + 1, Adventurer.FIRST_STANDING)
			local to = mathMin(standing, Adventurer.LAST_STANDING)
			if from <= to then
				-- The flag of this very gain, whichever handler of UPDATE_FACTION ran first.
				if ns.Boost then ns.Boost:SyncReputation() end
				for s = from, to do
					tracker:Record("ADV_REP_STANDING", ns.Trackers.Key("rep", factionID, s),
						{ s = s, pl = gain.pl, gmx = gain.gmx }, { t = gain.t, span = { faction = factionID } })
				end
				if ns.Boost then ns.Boost:ClearRep(factionID) end
			end
		end
	end
	if new and ns.Backfill then ns.Backfill:Late("reputation") end
end

-- UPDATE_FACTION: the list is read a moment later, once for all the events that come meanwhile.
local function onFaction(tracker)
	if session.gain then return end
	local context = ns.Boost and ns.Boost:Context() or {}
	session.gain = { t = serverNow(), pl = context.pl, gmx = context.gmx }
	ns.Timers:After(Adventurer.REP_DELAY, function() Adventurer.SettleReputation() end, REP_TAG)
end

-- Reads at once the reputation that waits, if any: before the boost state changes, at the logout, before an import.
function Adventurer.SettleReputation()
	if not session.gain then return end
	local tracker = Adventurer.tracker
	if tracker:On() then checkReputation(tracker) else session.gain = nil end
end

---------------------------------------------------------------------------------------------------------------------
-- The tracker
---------------------------------------------------------------------------------------------------------------------
local function start(tracker)
	tracker:Listen("QUEST_ACCEPTED", function(id) onAccepted(tracker, id) end)
	tracker:Listen("QUEST_TURNED_IN", function(id) onTurnedIn(tracker, id) end)
	tracker:Listen("QUEST_REMOVED", function(id) onRemoved(tracker, id) end)
	tracker:Listen("QUEST_LOG_UPDATE", function()
		if ns.Timers:Waiting(SCAN_TAG) then return end
		ns.Timers:After(Adventurer.SCAN_DELAY, function()
			if tracker:On() then scan(tracker) end
		end, SCAN_TAG)
	end)
	tracker:Listen("UPDATE_FACTION", function() onFaction(tracker) end)
	tracker:Listen("PLAYER_LOGOUT", Adventurer.SettleReputation)
	if ns.Boost then ns.Boost:BeforeChange(Adventurer.SettleReputation) end
	tracker:Listen("PLAYER_ENTERING_WORLD", function()
		scan(tracker)
		checkReputation(tracker)
	end)
	scan(tracker)
	checkReputation(tracker)
end

Adventurer.tracker = ns.Trackers.Register("adventurer", { switch = "adventurer", cat = "ADV", start = start,
	retry = checkReputation })
