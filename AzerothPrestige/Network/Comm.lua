-- Comm: what leaves for the other players, and the questions that wait for an answer (SPEC-06 §12.1, M4.3). Lua 5.1.
-- azeroth-lib's Comm registers the prefix, cuts long messages, sends them through ChatThrottleLib and says how each one
-- ended. Ours is the queue before it, written after the library's page "Send-Queue" (ADR 0020, the library has no module
-- for it): nothing is handed over while the chat is locked, or while the client does not say whether it is.
--
--   Net:Send(type, data, dist, target, seq, done) -> true | false, reason      a beacon, an attestation, an answer
--       dist     GUILD, PARTY, RAID, INSTANCE_CHAT, WHISPER, CHANNEL (the channel of the realm: no target)
--       target   of a WHISPER: the text of a sender that Router has heard in this session, never a name made by us
--       seq      of an answer (PRF, ATA): the number of its question
--       done(how)   optional, once, for a message that came to the queue: nil when it left, else why it did not
--                (REPLACED, EXPIRED, FULL, NO_TARGET, TRIAL, REFUSED, FAILED); it may be called before Send returns
--   Net:Ask(type, data, sender, timeout, done) -> true | false, reason   a question (PRQ, ATQ), by whisper
--       done(data, info)   the answer, with info = { sender, dist, seq, from }; or done(nil, reason): "TIMEOUT", or why the
--                          question did not leave. Once, always. The `timeout` seconds begin when the question has left
--   Net:Accept(type, key, seq) -> done | nil    Router.lua only: closes the question that this answer belongs to
--   Net:Asking(type, key)                       true while an answer of this type from this player can still be taken
--   Net:IsOn()   Net.Stats()   Net:DebugLines()
--
--   reasons: OFF (the switch is off, or the prefix was refused), TRIAL, CHANNEL (this type does not go there), NO_TARGET,
--   FULL, REFUSED (at once, by the client), QUESTION (a question goes through Ask, and only a question), BUSY (one open question of a type for each player),
--   TIMEOUT (a bad number), HANDLER (`done` is no function), and those of Codec.Encode.
--
-- Nothing is saved: a logout or a /reload empties the queue. With the switch "network" off nothing here runs: no prefix,
-- no listener, no timer. A timer exists only while something waits, and it has no name in its key: the keys are shown in
-- /azp debug.
local _, ns = ...
local Net = {}
ns.Net, ns.modules = Net, ns.modules or {}
ns.modules.Net = Net

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local lower = string.lower
local Codec = ns.Codec
local Compat = ns.Compat
local Comm = LibStub("AzerothLib-Comm-1.0")
local Client = LibStub("AzerothLib-Client-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")

Net.PREFIX = "AZPRES"
Net.OPTIONS = { maxBytes = Codec.MAX_BYTES, timeout = 120, maxStreams = 64 }   -- SPEC-06 §12.6

-- The queue (SPEC-06 §12.1.3). The numbers of V4 and V5, which only the game can confirm, are all here.
-- An answer with a profile is up to 23 pieces, and a minute has up to 50: as BULK it lets the short messages go by (M4.7b).
Net.PRIORITY = { ATT = "ALERT", HEL = "NORMAL", PRQ = "NORMAL", PRF = "BULK", ATQ = "NORMAL", ATA = "NORMAL" }
Net.LIFE = { ATT = 1800, HEL = 300, PRQ = 120, PRF = 120, ATQ = 120, ATA = 120 }   -- seconds in the queue
Net.LIMIT = 100
Net.RETRY = 5                                      -- seconds to the next try
Net.AGAIN = { [3] = "one", [8] = "one", [11] = "all" }   -- a result that means "later": for that place, or for every place
-- The questions
Net.ANSWER = { PRQ = "PRF", ATQ = "ATA" }
Net.MAX_OPEN = 50
Net.MAX_TIMEOUT = 600

local ORDER = { "ALERT", "NORMAL", "BULK" }        -- the last one is the first to lose messages
local TIMER = "net.queue"

local queue = { ALERT = {}, NORMAL = {}, BULK = {} }
local flying = {}            -- priority -> the message that the library has now
local resting = {}           -- place -> the time of its next try; "*" is every place
local open, opened = {}, {}  -- answer type -> player's key -> question; the questions in the order they were made
local nextSeq = math.random(0, 4095)
local started, refused = false, nil
local pumping, again = false, false
local stats = { queued = 0, sent = 0, retried = 0, results = {}, dropped = {}, types = {} }

local function count(list, name) list[name] = (list[name] or 0) + 1 end

-- The server's clock: it is never nil, and a second is precise enough here.
local function clock() return Compat.Time.Server() end

---------------------------------------------------------------------------------------------------------------------
-- The queue
---------------------------------------------------------------------------------------------------------------------
-- A message: { type, text, dist, target, place, prio, key, at, done, ended }

local function waiting()
	return #queue.ALERT + #queue.NORMAL + #queue.BULK
end

-- The end of a message: how is nil when it left, else why it did not. Only once.
local function finish(item, how)
	if item.ended then return end
	item.ended = how or "SENT"
	if how then
		count(stats.dropped, how)
		ns.Log.Debug("Net", "%s dropped: %s", item.type, how)
	else
		stats.sent = stats.sent + 1
		count(stats.types, item.type)
	end
	if not item.done then return end
	local ok, err = pcall(item.done, how)
	if not ok then ns.Log.Error("Net", "after a %s: %s", item.type, tostring(err):sub(1, 160)) end
end

local function drop(list, at, how)
	finish(table.remove(list, at), how)
end

-- The oldest message of the lowest priority goes, until the queue is within its limit.
local function trim()
	while waiting() > Net.LIMIT do
		for i = #ORDER, 1, -1 do
			local list = queue[ORDER[i]]
			if list[1] then
				local oldest = 1
				for at, item in ipairs(list) do if item.at < list[oldest].at then oldest = at end end
				drop(list, oldest, "FULL")
				break
			end
		end
	end
end

-- Messages too old to be of use, and places that may be tried again. A message "from the future" is one of before a
-- correction of the clock: it starts its life again.
local function expire(now)
	local old = {}   -- told after the walk: who hears it may send again
	for _, prio in ipairs(ORDER) do
		local list = queue[prio]
		for at = #list, 1, -1 do
			local item = list[at]
			if item.at > now then
				item.at = now
			elseif now - item.at >= Net.LIFE[item.type] then
				table.insert(old, 1, table.remove(list, at))
			end
		end
	end
	for _, item in ipairs(old) do finish(item, "EXPIRED") end
	for place, till in pairs(resting) do
		if now >= till or till - now > Net.RETRY then resting[place] = nil end
	end
end

local function dropAll(how)
	for _, prio in ipairs(ORDER) do
		local list = queue[prio]
		while list[1] do drop(list, 1, how) end
	end
end

-- The first message of a priority whose place is not resting: what waits behind another one for the same place stays
-- behind it, and the rest goes by.
local function nextOf(prio)
	if flying[prio] or resting["*"] then return nil end
	for at, item in ipairs(queue[prio]) do
		if not resting[item.place] then return at end
	end
	return nil
end

local pump

-- What the library says about a message it had: 0 when it left, a code of the client, or a text ("stalled", "error: ...").
local function land(item, result)
	if flying[item.prio] ~= item then return end   -- told twice
	flying[item.prio] = nil
	count(stats.results, type(result) == "number" and tostring(result) or tostring(result):match("^%a+") or "?")
	local rest = Net.AGAIN[result]
	if result == 0 then
		finish(item)
	elseif not rest then
		finish(item, type(result) == "number" and "REFUSED" or "FAILED")
	else
		resting[rest == "all" and "*" or item.place] = clock() + Net.RETRY
		local newer = false
		for _, other in ipairs(queue[item.prio]) do newer = newer or other.key == item.key end
		if newer then
			finish(item, "REPLACED")
		else
			stats.retried = stats.retried + 1
			table.insert(queue[item.prio], 1, item)
			trim()
		end
	end
	pump()
end

-- Gives one message to the library, which may answer before it returns.
local function hand(prio, at)
	local item = table.remove(queue[prio], at)
	local target = item.target
	if item.dist == "CHANNEL" then
		target = ns.Discovery.Target()   -- asked now: the number of a channel changes
		if not target then return finish(item, "NO_TARGET") end
	end
	flying[prio] = item
	local ok, err = pcall(Comm.Send, Comm, Net.PREFIX, item.text, item.dist, target, prio,
		function(result) land(item, result) end)
	if not ok then
		ns.Log.Error("Net", "send: %s", tostring(err):sub(1, 160))
		land(item, "error")
	end
end

-- Hands over what may leave, one message for each priority. The lockdown is asked before each one: no event is trusted
-- to say that it began, and no answer counts as locked. One that is called while it runs makes it look once more, so
-- that a library that answers at once does not pile up calls.
function pump()
	if pumping then
		again = true
		return
	end
	pumping = true
	repeat
		again = false
		expire(clock())
		if waiting() > 0 and Compat.Player.IsTrial() == true then dropAll("TRIAL") end
		for _, prio in ipairs(ORDER) do
			local at = nextOf(prio)
			if at and Client.Restricted("chat") == false then
				hand(prio, at)
				again = true
			end
		end
	until not again
	pumping = false
	if waiting() == 0 then
		ns.Timers:Cancel(TIMER)
	elseif not ns.Timers:Waiting(TIMER) then
		ns.Timers:After(Net.RETRY, pump, TIMER)
	end
end

local function enqueue(item)
	item.at, item.prio = clock(), Net.PRIORITY[item.type]
	item.place = item.dist .. "\t" .. lower(item.target or "")
	local list = queue[item.prio]
	stats.queued = stats.queued + 1
	local old
	for at, other in ipairs(list) do
		if other.key == item.key then
			old, list[at] = other, item
			break
		end
	end
	if old then
		finish(old, "REPLACED")
	else
		list[#list + 1] = item
		trim()
	end
	pump()
end

-- One beacon for each channel, one question or answer for each player and type, one attestation for each event: its text
-- is the event.
local function keyOf(kind, text, dist, target)
	if kind == "ATT" then return "ATT\t" .. dist .. "\t" .. text end
	return kind .. "\t" .. dist .. "\t" .. lower(target or "")
end

-- What Send and Ask have in common: the message as it will wait, or nil and why it cannot leave.
local function prepare(kind, data, dist, target, seq)
	if not started then return nil, "OFF" end
	if Compat.Player.IsTrial() == true then return nil, "TRIAL" end
	local allowed = type(kind) == "string" and ns.Router.CHANNELS[kind]
	if not allowed then return nil, "TYPE" end
	if Safe.IsSecret(dist) or type(dist) ~= "string" or not allowed[dist] then return nil, "CHANNEL" end
	if dist == "WHISPER" then
		if not ns.Router.Heard(target) then return nil, "NO_TARGET" end
	else
		target = nil
		if dist == "CHANNEL" and not ns.Discovery.Target() then return nil, "NO_TARGET" end
	end
	local text, why, where = Codec.Encode(kind, seq, data)
	if not text then
		count(stats.dropped, why)
		ns.Log.Warn("Net", "%s not written: %s %s", kind, why, tostring(where))
		return nil, why
	end
	return { type = kind, text = text, dist = dist, target = target, key = keyOf(kind, text, dist, target) }
end

function Net:Send(kind, data, dist, target, seq, done)
	if started and Net.ANSWER[kind or ""] then return false, "QUESTION" end
	local item, why = prepare(kind, data, dist, target, seq)
	if not item then return false, why end
	item.done = type(done) == "function" and done or nil
	enqueue(item)
	if item.ended and item.ended ~= "SENT" then return false, item.ended end
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- Questions
---------------------------------------------------------------------------------------------------------------------
-- A question: { answer = the type of its answer, key = the player asked, seq, done, due, timer }

local function close(question)
	local of = open[question.answer]
	if not of or of[question.key] ~= question then return false end
	of[question.key] = nil
	for at, other in ipairs(opened) do
		if other == question then
			table.remove(opened, at)
			break
		end
	end
	if question.timer then question.timer:Cancel() end
	return true
end

local function fail(question, why)
	if not close(question) then return end
	local ok, err = pcall(question.done, nil, why)
	if not ok then ns.Log.Error("Net", "after a question: %s", tostring(err):sub(1, 160)) end
end

-- Without timers a question ends the next time somebody looks.
local function sweep()
	local now = clock()
	for at = #opened, 1, -1 do
		local question = opened[at]
		if question and question.due and now > question.due then fail(question, "TIMEOUT") end
	end
end

function Net:Ask(kind, data, sender, timeout, done)
	if not started then return false, "OFF" end
	local answer = Net.ANSWER[type(kind) == "string" and kind or ""]
	if not answer then return false, "QUESTION" end
	if type(done) ~= "function" then return false, "HANDLER" end
	if type(timeout) ~= "number" or not (timeout > 0 and timeout <= Net.MAX_TIMEOUT) then return false, "TIMEOUT" end
	local key = ns.Router.Heard(sender)
	if not key then return false, "NO_TARGET" end
	sweep()
	open[answer] = open[answer] or {}
	if open[answer][key] then return false, "BUSY" end
	if #opened >= Net.MAX_OPEN then return false, "FULL" end
	local seq = nextSeq
	local item, why = prepare(kind, data, "WHISPER", sender, seq)
	if not item then return false, why end
	nextSeq = (nextSeq + 1) % 4096
	local question = { answer = answer, key = key, seq = seq, done = done }
	open[answer][key] = question
	opened[#opened + 1] = question
	function item.done(how)
		if how then return fail(question, how) end
		if open[answer][key] ~= question then return end   -- answered already
		question.due = clock() + timeout
		question.timer = ns.Timers:After(timeout, function() fail(question, "TIMEOUT") end)
	end
	enqueue(item)
	return true   -- from here on `done` tells everything
end

function Net:Asking(answer, key)
	local of = open[answer]
	return of ~= nil and of[key] ~= nil
end

function Net:Accept(answer, key, seq)
	sweep()
	local question = open[answer] and open[answer][key]
	if not question or question.seq ~= seq then return nil end
	close(question)
	return question.done
end

---------------------------------------------------------------------------------------------------------------------
-- Start and report
---------------------------------------------------------------------------------------------------------------------

-- Registers the prefix and listens to the restrictions (ns.OnEnable, at PLAYER_LOGIN, only with the switch on).
function Net:Start()
	if started then return end
	local ok, why, answer = Comm:Register(Net.PREFIX, function(text, dist, sender) ns.Router.Receive(text, dist, sender) end,
		Net.OPTIONS)
	if not ok then   -- "refused" comes with the client's answer: 3 when it has too many prefixes already
		refused = answer == nil and tostring(why) or ("%s (%s)"):format(tostring(why), tostring(answer))
		ns.Log.Warn("Net", "the prefix was refused: %s", refused)
		return
	end
	started = true
	ns.Bus:On("RESTRICTIONS_CHANGED", function()
		if waiting() > 0 then pump() end
	end)
end

-- True once the prefix is registered.
function Net:IsOn() return started end

-- A copy of the numbers of this session: { waiting, flying, open, queued, sent, retried, results, dropped, types }.
function Net.Stats()
	local copy = { waiting = waiting(), flying = 0, open = #opened, queued = stats.queued, sent = stats.sent,
		retried = stats.retried, results = {}, dropped = {}, types = {} }
	for _ in pairs(flying) do copy.flying = copy.flying + 1 end
	for _, name in ipairs({ "results", "dropped", "types" }) do
		for k, v in pairs(stats[name]) do copy[name][k] = v end
	end
	return copy
end

-- "A 3, B 1", in alphabetical order; "none" for an empty table.
function Net.Counts(list)
	local parts = {}
	for name, n in pairs(list) do parts[#parts + 1] = ("%s %d"):format(name, n) end
	table.sort(parts)
	return parts[1] and table.concat(parts, ", ") or "none"
end

-- The section "Network" of /azp debug. Numbers only: never the name of a player.
function Net:DebugLines()
	if not started then return { refused and "prefix refused: " .. refused or "off" } end
	local s = Net.Stats()
	local lines = {
		("queue: %d waiting, %d leaving, %d question(s) open"):format(s.waiting, s.flying, s.open),
		("sent %d of %d, %d tried again; by type: %s"):format(s.sent, s.queued, s.retried, Net.Counts(s.types)),
		"results: " .. Net.Counts(s.results),
		"not sent: " .. Net.Counts(s.dropped),
	}
	for _, line in ipairs(ns.Router:DebugLines()) do lines[#lines + 1] = line end
	for _, line in ipairs(ns.Discovery:DebugLines()) do lines[#lines + 1] = line end
	for _, line in ipairs(ns.Sync:DebugLines()) do lines[#lines + 1] = line end
	for _, line in ipairs(ns.Attestation:DebugLines()) do lines[#lines + 1] = line end
	return lines
end

ns.addon:AddDebugSection("Network", function() return Net:DebugLines() end)

ns.OnEnable(function()
	if ns.Features.On("network") then Net:Start() end
end)
