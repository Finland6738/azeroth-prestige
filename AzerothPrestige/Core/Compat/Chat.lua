-- Compat, the chat (SPEC-01 §9.7.5): its lines and filters, the custom channels, and the texts the client writes. A
-- part of the door to the game: see Common.lua.
local _, ns = ...
local Compat = ns.Compat
local tools = Compat.tools
local api, first, field, call, str = tools.api, tools.first, tools.field, tools.call, tools.str
local id = tools.id
local Safe = LibStub("AzerothLib-Safe-1.0")
local type = type

api(90, {
	{ id = "Chat.Line", path = "DEFAULT_CHAT_FRAME", absent = true, note = "a FrameXML global" },
})
api(200, {
	{ id = "Text.Matches", path = "ERR_ZONE_EXPLORED", absent = true, note = "a FrameXML global string 🔍 I12" },
	{ id = "Text.Matches", path = "ERR_ZONE_EXPLORED_XP", absent = true, note = "a FrameXML global string 🔍 I12" },
	{ id = "Text.Matches", path = "ERR_NEWTAXIPATH", absent = true, note = "a FrameXML global string 🔍 I13" },
	{ id = "Text.MessageName", path = "GetGameMessageInfo", note = "the name of a message type 🔍 I12, I13" },
})
api(310, {
	{ id = "Channel.Join", path = "JoinTemporaryChannel", note = "🔍 V4" },
	{ id = "Channel.Leave", path = "LeaveChannelByName", note = "🔍 V4" },
	{ id = "Channel.Number", path = "GetChannelName", note = "🔍 V4" },
	{ id = "Channel.Hide", path = "ChatFrame_RemoveChannel", note = "🔍 V4" },
	{ id = "Channel.Hide", path = "RemoveChatWindowChannel", note = "where the first is not there 🔍 V4" },
})
api(330, {
	{ id = "Channel.Hide", path = "ChatFrame1", absent = true, note = "a FrameXML frame, and ChatFrame2 to ChatFrame10" },
	{ id = "Chat.Mute", path = "ChatFrame1", absent = true, note = "the same frames, which listen to TIME_PLAYED_MSG 🔍" },
})
api(350, {
	{ id = "Chat.AddFilter", path = "ChatFrameUtil.AddMessageEventFilter", absent = true, note = "FrameXML 🔍 V12" },
	{ id = "Chat.AddFilter", path = "ChatFrame_AddMessageEventFilter", note = "the older way, in the dump 🔍 V12" },
})

local Text = {}
Compat.Text = Text
local PATTERNS = {}   -- global name -> { format, pattern }

-- The grammar sequences of the client's strings, which it may resolve before it shows them: |4one:many; (plural),
-- |1a;b; (particle) and "|2 " (article) become any text, |3-6(%s) (declension) what it holds.
local function withoutGrammar(format)
	format = format:gsub("|3%-%d+(%b())", function(inside) return inside:sub(2, -2) end)
	return (format:gsub("|4[^;]*;", "\1"):gsub("|1[^;]*;[^;]*;", "\1"):gsub("|2 ", "\1"))
end

-- The Lua pattern of a format string of the client: the magic characters escaped, %s and %d (also %1$s) as captures,
-- the grammar sequences as any text.
function Text.Pattern(format)
	if type(format) ~= "string" or format == "" then return nil end
	local out = withoutGrammar(format):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
	out = out:gsub("%%%d?%%?%$?([sd])", function(kind) return kind == "d" and "(%d+)" or "(.+)" end)
	return "^" .. out:gsub("\1", ".-") .. "$"
end

-- The pattern of a global string, nil when text or the string is not readable.
local function patternOf(globalName, text)
	if type(globalName) ~= "string" or Safe.IsSecret(text) or type(text) ~= "string" then return nil end
	local format = Safe.Find(globalName)
	if Safe.IsSecret(format) or type(format) ~= "string" or format == "" then return nil end
	local cached = PATTERNS[globalName]
	if not cached or cached.format ~= format then
		cached = { format = format, pattern = Text.Pattern(format) }
		PATTERNS[globalName] = cached
	end
	return cached.pattern
end

-- true when text follows the format of the client's global string (ERR_ZONE_EXPLORED, ERR_ZONE_EXPLORED_XP,
-- ERR_NEWTAXIPATH, 🔍 I12, I13), false when not; nil when the string or the text is not readable.
function Text.Matches(globalName, text)
	local pattern = patternOf(globalName, text)
	if not pattern then return nil end
	return text:find(pattern) ~= nil
end

-- What the %s and %d of the client's global string are in text, in their order: { "The Old Mill" }; nil when text does
-- not follow the string or is not readable.
function Text.Captures(globalName, text)
	local pattern = patternOf(globalName, text)
	if not pattern or not text:find(pattern) then return nil end
	return { text:match(pattern) }
end

-- The name of a message type of UI_INFO_MESSAGE ("ERR_ZONE_EXPLORED"), the same in every language; nil when unknown.
function Text.MessageName(errorType)
	if Safe.IsSecret(errorType) or not id(errorType) then return nil end
	return str((first("GetGameMessageInfo", errorType)))
end

local Chat = {}
Compat.Chat = Chat

-- One line in the default chat frame; print() when the client has none. Returns true when the chat frame took it.
-- AddMessage is not protected: after "blocked" (another refused action, heard during the call) the line is already
-- there, so printing it would show it twice.
function Chat.Line(text)
	local frame = Safe.Find("DEFAULT_CHAT_FRAME")
	local add = field(frame, "AddMessage")
	local state = type(add) == "function" and Safe.Call(add, frame, text) or "missing"
	if state ~= "missing" and state ~= "error" then return true end
	print(text)
	return false
end

-- Has fn(chatFrame, event, ...) asked before a chat window shows a message of the event (the game's chat filters,
-- 🔍 V12: the newer way first, then the older one). false when the client has no such way or refuses.
function Chat.AddFilter(event, fn)
	local add = Safe.Find("ChatFrameUtil.AddMessageEventFilter") or Safe.Find("ChatFrame_AddMessageEventFilter")
	if type(add) ~= "function" then return false end
	return (Safe.Call(add, event, fn)) == "ok"
end

local WINDOWS, WINDOW = 10, "ChatFrame%d"   -- NUM_CHAT_WINDOWS, a FrameXML constant

-- Takes a game event from the chat windows that listen to it, so that they print nothing, and returns the function that gives
-- it back (safe to call twice). Nothing of the game is replaced. 🔍 that the windows listen to it themselves
-- Adapted from Azeroth Accord (Compat.Played.Mute), same owner, GPL-3.0 (ADR 0013).
function Chat.Mute(event)
	local muted = {}
	for i = 1, WINDOWS do
		local frame = Safe.Find(WINDOW:format(i))
		if type(frame) == "table" and frame.IsEventRegistered and frame.UnregisterEvent then
			local ok, listens = pcall(frame.IsEventRegistered, frame, event)
			if ok and listens == true and pcall(frame.UnregisterEvent, frame, event) then muted[#muted + 1] = frame end
		end
	end
	return function()
		for _, frame in ipairs(muted) do pcall(frame.RegisterEvent, frame, event) end
		muted = {}
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Custom channels (M4.3, Network/Discovery.lua) 🔍 V4
---------------------------------------------------------------------------------------------------------------------
local Channel = {}
Compat.Channel = Channel

-- Asks the client to join the channel until the logout. true when the client took the request: whether the player is in
-- it, Channel.Number says, a moment later.
function Channel.Join(name) return call("JoinTemporaryChannel", name) ~= nil end

-- true when the client took the request.
function Channel.Leave(name) return call("LeaveChannelByName", name) ~= nil end

-- The number of a channel the player is in, nil in no such channel. It changes when another channel is left.
function Channel.Number(name) return id((first("GetChannelName", name))) end

-- Takes the channel out of every chat window, so that nothing of it is ever shown. true when a window took the request.
function Channel.Hide(name)
	local taken = false
	for i = 1, WINDOWS do
		local frame = Safe.Find(WINDOW:format(i))
		local done = frame ~= nil and call("ChatFrame_RemoveChannel", frame, name) or call("RemoveChatWindowChannel", i, name)
		taken = taken or done ~= nil
	end
	return taken
end
