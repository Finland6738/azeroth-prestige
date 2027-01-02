-- Badges/Chat: the small badge on a player's chat messages (SPEC-08 §14.4, M4.10). Lua 5.1. New in Azeroth Prestige.
--
--   [Yell] Jaina Ashgrove: [icon] the text of the message
--
--   Chat.Filter(chatFrame, event, ...) -> false | false, the arguments with the icon in the text     the game's filter
--   Chat.EVENTS                                                                   the events it is added to
--
-- The icon stands at the beginning of the message and not before the name: a filter can only change the arguments of the
-- event, and the name shown is the one argument the game also makes the link of (reply, ignore, invite, copy) from. So
-- that argument is never touched, and neither is any other but the text. One icon only: the Global, or the rank of the
-- category when the viewer chose a single one. On a whisper we sent the name shown is the one we wrote to, so the badge
-- is theirs.
--
-- The message stays as it came when the sender or any argument is secret, when the client says that the chat is locked or
-- does not say, for our own hidden channel, for an unknown player, when the surface is off, and when the filter fails. A
-- line that has our picture already gets no second one: each chat window asks the filter for itself. It never asks for
-- data (D-61). The texts of a rank are made once and kept, so a message makes no table. With the switch "badges" off no
-- filter is added.
local _, ns = ...
local Chat = {}
ns.Chat, ns.modules = Chat, ns.modules or {}
ns.modules.Chat = Chat

local Safe = LibStub("AzerothLib-Safe-1.0")
local Client = LibStub("AzerothLib-Client-1.0")
local type, ipairs, pcall, select, tostring = type, ipairs, pcall, select, tostring
local find, lower, match, sub = string.find, string.lower, string.match, string.sub
local Config, Compat, Features, Overlay = ns.Config, ns.Compat, ns.Features, ns.Overlay

Chat.ICON = 14                 -- points on screen (ui-style §6)
Chat.SETTING = "badge.show.chat"
-- Say, yell, guild, officer, party, raid, instance, whispers and channels. Battle.net whispers are not here: their
-- sender is an account, not a character.
Chat.EVENTS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
	"CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT",
	"CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL" }
Chat.stats = { added = 0, marked = 0, failed = 0 }

-- The beginning of every picture of ours in a text. A player cannot write it: the client escapes what they type.
local OURS = "|T" .. ns.Badges.ROOT .. "Badges\\"
local marks = { {}, {} }       -- [1 normal, 2 high contrast][rank] = "|T...:14|t "

local function mark(rank)
	local highContrast = Config:Setting("highContrast") == true
	local kept = marks[highContrast and 2 or 1]
	local text = kept[rank]
	if not text then
		local badge = ns.Badges.Rank(rank, { size = Chat.ICON, highContrast = highContrast })
		if not badge then return nil end
		text = "|T" .. badge.texture .. ":" .. Chat.ICON .. "|t "
		kept[rank] = text
	end
	return text
end

-- true for our own hidden channel (Core/HiddenChannel.lua), and for a channel whose name cannot be read.
local function notForUs(name)
	if Safe.IsSecret(name) or type(name) ~= "string" then return true end
	local ours = ns.HiddenChannel.Name()
	return ours and find(lower(name), lower(ours), 1, true) == 1 and match(sub(name, #ours + 1), "^%d+$") ~= nil
end

-- `...` are the arguments of the event after the sender; the channel's base name is the 9th of the event.
local function decide(event, text, sender, ...)
	if not Overlay.Wanted(Chat.SETTING) then return false end
	if Client.Restricted("chat") ~= false then return false end
	if Safe.IsSecret(text) or Safe.IsSecret(sender) or type(text) ~= "string" then return false end
	if find(text, OURS, 1, true) then return false end
	if event == "CHAT_MSG_CHANNEL" and notForUs((select(7, ...))) then return false end
	local global, _, rank = ns.Viewer.Shown(ns.Viewer.KeyOfName(sender))
	local icon = (global or rank) and mark(global or rank)
	if not icon then return false end
	for i = 1, select("#", ...) do   -- what we hand back to the game must be nothing the client hides
		if Safe.IsSecret((select(i, ...))) then return false end
	end
	Chat.stats.marked = Chat.stats.marked + 1
	-- every argument, or the game would lose those we leave out
	return false, icon .. text, sender, ...
end

local function answer(ok, ...)
	if ok then return ... end
	Chat.stats.failed = Chat.stats.failed + 1
	if Chat.stats.failed == 1 then ns.Log.Warn("Badges", "the chat filter failed: %s", tostring((...))) end
	return false
end

-- A filter that raises would lose the message: whatever happens here, it comes back as it was.
function Chat.Filter(_, event, ...)
	return answer(pcall(decide, event, ...))
end

ns.OnEnable(function()
	if not Features.On("badges") then return end
	for _, event in ipairs(Chat.EVENTS) do
		if Compat.Chat.AddFilter(event, Chat.Filter) then Chat.stats.added = Chat.stats.added + 1 end
	end
	if Chat.stats.added < #Chat.EVENTS then
		ns.Log.Warn("Badges", "%d chat filter(s) could not be added", #Chat.EVENTS - Chat.stats.added)
	end
end)

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Chat badges", function()
		if not Features.On("badges") then return { "off" } end
		local s = Chat.stats
		return { ("filters: %d of %d, %d line(s) with a badge, %d failure(s)"):format(s.added, #Chat.EVENTS, s.marked,
			s.failed) }
	end)
end
