-- Adapted from Azeroth Accord (Tests/mock/40_chat.lua), same owner, GPL-3.0 (ADR 0013).
-- Mock client, part 5: addon messages, with the chat lockdown and the throttle.
--
-- Imitates: C_ChatInfo.RegisterAddonMessagePrefix, IsAddonMessagePrefixRegistered, SendAddonMessage(Logged),
-- InChatMessagingLockdown, AreOutgoingAddonChatMessagesRestricted, SendChatMessage, C_BattleNet.SendGameData,
-- GetChannelName, JoinTemporaryChannel, LeaveChannelByName, ChatFrame_RemoveChannel, RemoveChatWindowChannel; the
-- CHAT_MSG_ADDON and CHAT_MSG_CHANNEL_NOTICE events.
-- Dump file: ../WoW-Addons/docs/api/Guild-Social-Chat/C_ChatInfo.md; the channel functions are api.json globals. The
-- result codes of SendAddonMessage are the retail values (see 00_core.lua).
--
-- The throttle is the one of SPEC-01 §3.1: per prefix, a burst of 10 messages and one more each second; whispers are
-- exempt outside instances. A trial account cannot send addon messages. The result a trial or throttled send returns
-- on Forever is not confirmed (probe checks V4 and V5).
--
-- A join is answered a moment later, with the number and a CHAT_MSG_CHANNEL_NOTICE, and the client shows the new channel
-- in the first chat window: the worst case for an addon that wants it hidden (to verify, V4). Delivery between two
-- clients arrives with M4.7.
--
-- Controls (all in Mock.chat, kept across Mock.Reload):
--   lockdown        InChatMessagingLockdown() result; while true, sends return AddOnMessageLockdown
--   restricted      AreOutgoingAddonChatMessagesRestricted() result (a trial account gives true too); while true, sends
--                   return AddOnMessageLockdown
--   throttle        false switches the throttle off; burst and refill are its numbers
--   forceResult     every send returns this code (and is not recorded as sent) until set back to nil
--   QueueResults(...)  the next sends return these codes, one each
--   AddChannel(name)   a channel the player is in; returns its number
--   joinIgnored     true: a join does nothing, as on a client with too many channels
--   joins           every name JoinTemporaryChannel was called with, in order
--   Showing(name)   true while the first chat window shows the channel
--   channelsRejectAddon  sends to a CHANNEL return InvalidChannel
--   sent            list of {prefix, message, chatType, target, time, result} of accepted sends; attempts: every send
local Mock, H = ...
local W = Mock.world
local Result = Enum.SendAddonMessageResult

W.chat = W.chat or {
	lockdown = false, restricted = false, forceResult = nil, queued = {}, channelsRejectAddon = false,
	throttle = true, burst = 10, refill = 1, buckets = {},
	sent = {}, attempts = {}, messages = {}, bnetSent = {}, channels = {}, maxPrefixes = 64,
	joinIgnored = false, joins = {}, shown = {},
}
local chat = W.chat
Mock.chat = chat

-- Prefixes are registered per session (a reload forgets them), so they live outside the world.
local prefixes, prefixCount = {}, 0

local CHAT_TYPES = {
	PARTY = true, RAID = true, GUILD = true, OFFICER = true, WHISPER = true, CHANNEL = true, INSTANCE_CHAT = true,
	SAY = true, YELL = true, BATTLEGROUND = true,
}

C_ChatInfo = {}

function C_ChatInfo.RegisterAddonMessagePrefix(prefix)
	if type(prefix) ~= "string" or prefix == "" or #prefix > 16 then
		return Enum.RegisterAddonMessagePrefixResult.InvalidPrefix
	end
	if prefixes[prefix] then return Enum.RegisterAddonMessagePrefixResult.DuplicatePrefix end
	if prefixCount >= chat.maxPrefixes then return Enum.RegisterAddonMessagePrefixResult.MaxPrefixes end
	prefixes[prefix] = true
	prefixCount = prefixCount + 1
	return Enum.RegisterAddonMessagePrefixResult.Success
end

function C_ChatInfo.IsAddonMessagePrefixRegistered(prefix) return prefixes[prefix] == true end
function C_ChatInfo.InChatMessagingLockdown() return chat.lockdown end
function C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()
	return chat.restricted == true or W.player.trial == true
end

function chat.QueueResults(...)
	for i = 1, select("#", ...) do chat.queued[#chat.queued + 1] = (select(i, ...)) end
end

function chat.AddChannel(name)
	for id, channel in pairs(chat.channels) do
		if channel:lower() == name:lower() then return id end
	end
	local id = 1
	while chat.channels[id] do id = id + 1 end
	chat.channels[id] = name
	return id
end

function GetChannelName(nameOrId)
	for id, channel in pairs(chat.channels) do
		if id == nameOrId or (type(nameOrId) == "string" and channel:lower() == nameOrId:lower()) then
			return id, channel, 0
		end
	end
	return 0, nil, 0
end

-- Channels, after Azeroth Accord's mock: one chat window (ChatFrame1) is enough here.
local function notice(kind, id, name)
	Mock.Fire("CHAT_MSG_CHANNEL_NOTICE", kind, "", "", id .. ". " .. name, "", 0, 0, id, name, 0, 0)
end

function JoinTemporaryChannel(name)
	chat.joins[#chat.joins + 1] = name
	if chat.joinIgnored or GetChannelName(name) ~= 0 then return end
	C_Timer.After(0.5, function()
		local id = chat.AddChannel(name)
		chat.shown[name:lower()] = true
		notice("YOU_JOINED", id, name)
	end)
end

function LeaveChannelByName(name)
	local id = GetChannelName(name)
	if id == 0 then return end
	chat.channels[id], chat.shown[name:lower()] = nil, nil
	notice("YOU_LEFT", id, name)
end

function ChatFrame_RemoveChannel(frame, name)
	if frame ~= ChatFrame1 then error("ChatFrame_RemoveChannel: bad chat frame", 2) end
	chat.shown[tostring(name):lower()] = nil
	return name
end

function RemoveChatWindowChannel(window, name)
	if window == 1 then chat.shown[tostring(name):lower()] = nil end
end

function chat.Showing(name) return chat.shown[name:lower()] == true end

-- The client's checks, in a plausible order: argument shape, lockdown, then the destination.
local function sendResult(prefix, message, chatType, target)
	if type(prefix) ~= "string" or prefix == "" or #prefix > 16 then return Result.InvalidPrefix end
	if type(message) ~= "string" or #message > 255 or message:find("%z") then return Result.InvalidMessage end
	if not CHAT_TYPES[chatType] then return Result.InvalidChatType end
	if chat.lockdown or C_ChatInfo.AreOutgoingAddonChatMessagesRestricted() then return Result.AddOnMessageLockdown end
	if chatType == "CHANNEL" then
		if chat.channelsRejectAddon or not chat.channels[tonumber(target) or -1] then return Result.InvalidChannel end
	elseif chatType == "WHISPER" then
		if type(target) ~= "string" or target == "" then return Result.InvalidChatType end
	elseif chatType == "GUILD" or chatType == "OFFICER" then
		if not IsInGuild() then return Result.GeneralError end
	elseif chatType == "PARTY" or chatType == "INSTANCE_CHAT" then
		if not IsInGroup() then return Result.NotInGroup end
	elseif chatType == "RAID" then
		if not IsInRaid() then return Result.NotInGroup end
	end
	return Result.Success
end

-- One token of the prefix's bucket, refilled with time; false when it is empty.
local function takeToken(prefix)
	local now = GetTime()
	local bucket = chat.buckets[prefix]
	if not bucket then
		bucket = { tokens = chat.burst, at = now }
		chat.buckets[prefix] = bucket
	end
	bucket.tokens = math.min(chat.burst, bucket.tokens + (now - bucket.at) * chat.refill)
	bucket.at = now
	if bucket.tokens < 1 - 1e-6 then return false end
	bucket.tokens = bucket.tokens - 1
	return true
end

function C_ChatInfo.SendAddonMessage(prefix, message, chatType, target)
	chatType = chatType and chatType:upper() or "PARTY"
	local entry = { prefix = prefix, message = message, chatType = chatType, target = target, time = GetTime() }
	local result = table.remove(chat.queued, 1) or chat.forceResult
	if not result then
		result = sendResult(prefix, message, chatType, target)
		local exempt = chatType == "WHISPER" and not IsInInstance()
		if result == Result.Success and chat.throttle and not exempt and not takeToken(prefix) then
			result = Result.AddonMessageThrottle
		end
	end
	entry.result = result
	chat.attempts[#chat.attempts + 1] = entry
	if result == Result.Success then
		chat.sent[#chat.sent + 1] = entry
	end
	return result
end
C_ChatInfo.SendAddonMessageLogged = C_ChatInfo.SendAddonMessage

-- Plain chat messages (ChatThrottleLib hooks this function); recorded in Mock.chat.messages, never delivered.
function C_ChatInfo.SendChatMessage(message, chatType, languageID, target)
	chat.messages[#chat.messages + 1] = { message = message, chatType = chatType, languageID = languageID, target = target }
end

-- Battle.net game data (ChatThrottleLib hooks it for its traffic accounting); recorded, never delivered.
C_BattleNet = C_BattleNet or {}
function C_BattleNet.SendGameData(gameAccountID, prefix, data)
	chat.bnetSent[#chat.bnetSent + 1] = { gameAccountID = gameAccountID, prefix = prefix, data = data }
	return Result.Success
end

-- Clears the record of sends (attempts and accepted ones).
function chat.ClearSent()
	for i = #chat.sent, 1, -1 do chat.sent[i] = nil end
	for i = #chat.attempts, 1, -1 do chat.attempts[i] = nil end
end

-- The accepted sends of one prefix, in order.
function chat.SentWithPrefix(prefix)
	local out = {}
	for _, e in ipairs(chat.sent) do if e.prefix == prefix then out[#out + 1] = e end end
	return out
end

-- Delivers an addon message from another player: fires CHAT_MSG_ADDON when the prefix is registered, as the client
-- does. `channelInfo` is {zoneChannelID, localID, name} for CHANNEL messages.
function chat.Receive(prefix, text, chatType, sender, target, channelInfo)
	if not prefixes[prefix] then return false end
	channelInfo = channelInfo or {}
	Mock.Fire("CHAT_MSG_ADDON", prefix, text, chatType, sender, target or "", channelInfo[1] or 0, channelInfo[2] or 0,
		channelInfo[3] or "", 0)
	return true
end
