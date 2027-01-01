-- Router: what arrives from the other players (SPEC-06 §12.6, M4.3). Lua 5.1.
-- Everything here is hostile until it has passed every check: a check that fails throws the message away and counts it by
-- reason. Nothing raises, and what is kept has a limit: the senders counted, the senders who can be answered.
--
--   Router.Receive(text, dist, sender)        called by azeroth-lib's Comm with a whole message
--   Router.KeyOf(sender) -> charKey | nil, reason     the only place that turns a sender into a key
--   Router:On(type, fn) -> true | false, reason       fn(data, from, { sender, dist, seq }); one function for each type. The
--                                             answers (PRF, ATA) go to the `done` of their question instead (Net:Ask)
--   Router.Heard(sender) -> charKey | nil     the key, when this exact text was the sender of a good message in this session
--   Router.SenderOf(charKey) -> sender | nil  the text a whisper to that player goes to
--   Router.Stats()   Router:DebugLines()
--
--   reasons of a message thrown away: SECRET, TEXT (not a text), NAME (the sender is no key), BUDGET, CHANNEL (this type
--   does not come from there), UNASKED (an answer without its question), KEY (a profile of somebody else), HANDLER (our
--   function failed), and those of Codec.Decode: SHORT, VERSION, TYPE, SIZE, RANGE, TEXT, SUM, TIME. Our own messages
--   that come back are counted apart.
local _, ns = ...
local Router = {}
ns.Router, ns.modules = Router, ns.modules or {}
ns.modules.Router = Router

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local byte, find, sub, floor = string.byte, string.find, string.sub, math.floor
local Codec = ns.Codec
local Compat = ns.Compat
local Config = ns.Config
local Client = LibStub("AzerothLib-Client-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")

-- Where each type may come from and go to (SPEC-06 §12.2). A type that is not here is not known.
local GROUP = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local WHISPER = { WHISPER = true }
Router.CHANNELS = {
	HEL = { GUILD = true, CHANNEL = true, PARTY = true, RAID = true, INSTANCE_CHAT = true },
	PRQ = WHISPER, PRF = WHISPER, ATQ = WHISPER, ATA = WHISPER,
	ATT = GROUP,
}
Router.ANSWERS = { PRF = true, ATA = true }
-- What one sender may send in `seconds`; `types` are smaller limits inside it.
Router.BUDGET = { seconds = 60, messages = 30, bytes = 16384, types = { ATT = 20, ATQ = 6 } }
Router.SENDERS = 200        -- senders counted; then the one heard longest ago goes
Router.ADDRESSES = 5000     -- senders who can be answered: at least this many of the last ones, at most twice
Router.KEY_MAX = 64

local VERSION = byte("1")
local KEY_FORMS = Config.rules["char.charKey"].patterns
local DISTS = { GUILD = true, CHANNEL = true, PARTY = true, RAID = true, INSTANCE_CHAT = true, WHISPER = true }

local handlers = {}
local senders, senderCount = {}, 0          -- key -> { start, last, messages, bytes, types }
local recent, before, recentCount = {}, {}, 0   -- key -> the text of its sender, in two generations
local stats = { accepted = {}, refused = {}, echo = 0 }
local minute = { at = 0, now = {}, last = {} }   -- messages by channel: in this minute and in the one before

local function count(list, name) list[name] = (list[name] or 0) + 1 end

---------------------------------------------------------------------------------------------------------------------
-- Who sends
---------------------------------------------------------------------------------------------------------------------

-- The key of a sender, in one of the two forms of Config.CharKey. Who sends a first name alone, or a text that can be read
-- in two ways, has no key. If the client writes the senders in another way 🔍 (SPEC-06 §12.8), this function changes alone.
function Router.KeyOf(sender)
	if Safe.IsSecret(sender) then return nil, "SECRET" end
	if type(sender) ~= "string" or sender == "" or #sender > 2 * Router.KEY_MAX then return nil, "NAME" end
	local key, why = Client.SavedName(sender)
	if not key and why == "name only" and not find(sender, "[ %-]") then
		local realm = Client.Realm()   -- on a client with realms Comm takes ours off the name
		if realm then key, why = Client.SavedName(sender .. "-" .. realm) end
	end
	if type(key) ~= "string" or why ~= nil or #key > Router.KEY_MAX or find(key, "[%z\1-\31\127|]") then
		return nil, "NAME"
	end
	for _, form in ipairs(KEY_FORMS) do
		if find(key, form) then return key end
	end
	return nil, "NAME"
end

-- Our own message, which guild, group and channel give back to us.
local function isEcho(sender, key)
	return Client.IsPlayer(sender) == true or key ~= nil and key == Config:MyCharKey()
end

-- Two generations instead of a list in order of age: when the recent one is full it becomes the one before, which is lost.
local function remember(key, sender)
	if recent[key] == nil then
		if recentCount >= Router.ADDRESSES then recent, before, recentCount = {}, recent, 0 end
		recentCount = recentCount + 1
	end
	recent[key] = sender
end

function Router.SenderOf(key)
	if Safe.IsSecret(key) or type(key) ~= "string" then return nil end
	return recent[key] or before[key]
end

function Router.Heard(sender)
	local key = Router.KeyOf(sender)
	if key and Router.SenderOf(key) == sender then return key end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- The budget of a sender
---------------------------------------------------------------------------------------------------------------------

local function forgetOne()
	local oldest
	for key, entry in pairs(senders) do
		if not oldest or entry.last < senders[oldest].last then oldest = key end
	end
	senders[oldest] = nil
	senderCount = senderCount - 1
end

-- The entry of a sender, with this message in it; nil when it is over its budget. What is over is not counted in it: the
-- next minute starts from zero.
local function spend(key, bytes, now)
	local budget, entry = Router.BUDGET, senders[key]
	if not entry then
		if senderCount >= Router.SENDERS then forgetOne() end
		entry = { start = now, messages = 0, bytes = 0, types = {} }
		senders[key] = entry
		senderCount = senderCount + 1
	elseif now - entry.start >= budget.seconds or now < entry.start then
		entry.start, entry.messages, entry.bytes, entry.types = now, 0, 0, {}
	end
	entry.last = now
	if entry.messages >= budget.messages or entry.bytes + bytes > budget.bytes then return nil end
	entry.messages, entry.bytes = entry.messages + 1, entry.bytes + bytes
	return entry
end

local function spendType(entry, kind)
	local limit = Router.BUDGET.types[kind]
	if not limit then return true end
	if (entry.types[kind] or 0) >= limit then return false end
	count(entry.types, kind)
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- A message
---------------------------------------------------------------------------------------------------------------------

local function measure(dist, now)
	local at = floor(now / 60)
	if at ~= minute.at then
		minute.last = at == minute.at + 1 and minute.now or {}
		minute.at, minute.now = at, {}
	end
	count(minute.now, DISTS[dist] and dist or "other")
	if dist == "CHANNEL" then ns.Discovery.Count(now) end
end

-- nil when the message was taken, else why it was not, in the order of SPEC-06 §12.6.
local function take(text, dist, sender)
	if Safe.IsSecret(text) or Safe.IsSecret(dist) or Safe.IsSecret(sender) then return "SECRET" end
	if type(text) ~= "string" or type(dist) ~= "string" then return "TEXT" end
	local now = Compat.Time.Server()
	measure(dist, now)
	local from, why = Router.KeyOf(sender)
	if isEcho(sender, from) then return "ECHO" end
	if not from then return why end
	local entry = spend(from, #text, now)
	if not entry then return "BUDGET" end
	if #text < 6 then return "SHORT" end
	if byte(text) ~= VERSION then return "VERSION" end
	local kind = sub(text, 2, 4)
	local allowed = Router.CHANNELS[kind]
	if not allowed then return "TYPE" end
	if not allowed[dist] or dist == "CHANNEL" and not ns.Discovery.Wanted() then return "CHANNEL" end
	if not spendType(entry, kind) then return "BUDGET" end
	local isAnswer = Router.ANSWERS[kind]
	if isAnswer and not ns.Net:Asking(kind, from) then return "UNASKED" end
	local message, wrong = Codec.Decode(text, now)
	if not message then return wrong end
	if kind == "PRF" and message.data.key ~= from then return "KEY" end
	local fn = handlers[kind]
	if isAnswer then
		fn = ns.Net:Accept(kind, from, message.seq)
		if not fn then return "UNASKED" end
	end
	remember(from, sender)
	count(stats.accepted, kind)
	if not fn then return nil end
	local info = { sender = sender, dist = dist, seq = message.seq, from = from }
	local ok, err
	if isAnswer then ok, err = pcall(fn, message.data, info) else ok, err = pcall(fn, message.data, from, info) end
	if not ok then
		ns.Log.Error("Router", "%s: %s", kind, tostring(err):sub(1, 160))
		return "HANDLER"
	end
	return nil
end

function Router.Receive(text, dist, sender)
	local why = take(text, dist, sender)
	if why == "ECHO" then
		stats.echo = stats.echo + 1
	elseif why then
		count(stats.refused, why)
	end
end

function Router:On(kind, fn)
	if type(kind) ~= "string" or not Router.CHANNELS[kind] then return false, "TYPE" end
	if Router.ANSWERS[kind] then return false, "ANSWER" end
	if type(fn) ~= "function" then return false, "HANDLER" end
	handlers[kind] = fn
	return true
end

-- A copy of the numbers of this session: { accepted, refused, echo, senders, addresses, perMinute }; perMinute is of the
-- last whole minute.
function Router.Stats()
	local copy = { accepted = {}, refused = {}, echo = stats.echo, senders = senderCount, addresses = recentCount,
		perMinute = {} }
	for key in pairs(before) do if recent[key] == nil then copy.addresses = copy.addresses + 1 end end
	for k, v in pairs(stats.accepted) do copy.accepted[k] = v end
	for k, v in pairs(stats.refused) do copy.refused[k] = v end
	local ago = floor(Compat.Time.Server() / 60) - minute.at
	local whole = ago == 0 and minute.last or ago == 1 and minute.now or {}
	for k, v in pairs(whole) do copy.perMinute[k] = v end
	return copy
end

-- Part of the section "Network" of /azp debug (Network/Comm.lua). Never the name of a player.
function Router:DebugLines()
	local s = Router.Stats()
	local Counts = ns.Net.Counts
	return {
		"received: " .. Counts(s.accepted),
		("refused: %s; our own: %d"):format(Counts(s.refused), s.echo),
		"in the last whole minute: " .. Counts(s.perMinute),
		("senders counted %d, who can be answered %d"):format(s.senders, s.addresses),
	}
end
