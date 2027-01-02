-- Played: the time the character was played, the game's own count (D-66, SPEC-04 §10.2.1). Lua 5.1. New in Azeroth Prestige;
-- how the answer is kept out of the chat comes from Azeroth Accord (Data/Played.lua), same owner, GPL-3.0 (ADR 0013).
--
-- It never goes down, so it tells a character that moved to another realm from a new one that took the name of a deleted
-- one: Config decides (whoseData), this file only asks, counts and hands the seconds to Config:SetPlayed.
--   - One question per login or /reload, at the first PLAYER_ENTERING_WORLD. The answer, TIME_PLAYED_MSG, comes a moment
--     later; the chat windows do not print it. A /played of the player prints as usual and is heard too.
--   - Between the answers the time is counted here, a minute at a time, so that what is saved at the logout is near. A
--     minute that took longer (the computer slept) counts as one: the count may be behind, never far ahead.
--   - While Config waits for it (Config.undecided) the question is asked again every RETRY seconds, and after LIMIT the game
--     has no answer: the data stays where it is, and the next login asks again.
local _, ns = ...
local Played = {}
ns.Played, ns.modules = Played, ns.modules or {}
ns.modules.Played = Played

local Safe = LibStub("AzerothLib-Safe-1.0")
local Config, Compat = ns.Config, ns.Compat
local type, pcall, mathMin = type, pcall, math.min

Played.EVENT = "TIME_PLAYED_MSG"
Played.RETRY = 10    -- seconds between two questions, and the longest the chat windows are held
Played.LIMIT = 30    -- seconds Config may wait for the answer
Played.TICK = 60     -- seconds between two counts
local ASK, COUNT, QUIET = "played.ask", "played.count", "played.quiet"

local events = LibStub("AceEvent-3.0"):Embed({})
local state = { asked = 0, answers = 0 }   -- seconds, at: the last count and its moment; giveBack: the held chat windows

local function giveBack()
	if state.giveBack then state.giveBack() end
	state.giveBack = nil
end

local function steady() return Compat.Time.Monotonic() or 0 end

local function hand(seconds)
	Config:SetPlayed(seconds, Compat.Time.Server())
end

local function count()
	local now = steady()
	state.seconds = state.seconds + mathMin(now - state.at, Played.TICK + 5)
	state.at = now
	hand(state.seconds)
end

local function ask(waited)
	if waited >= Played.LIMIT then return hand(nil) end
	state.giveBack = Compat.Chat.Mute(Played.EVENT)
	if not Compat.Player.AskPlayed() then
		giveBack()
		return hand(nil)
	end
	state.asked = state.asked + 1
	ns.Timers:After(Played.RETRY, function()
		giveBack()
		if Config.undecided then ask(waited + Played.RETRY) else hand(nil) end
	end, ASK)
end

local function onAnswer(total)
	if Safe.IsSecret(total) or type(total) ~= "number" or not (total >= 0) then return end
	state.answers = state.answers + 1
	state.seconds, state.at = total, steady()
	ns.Timers:Cancel(ASK)
	ns.Timers:After(0, giveBack, QUIET)   -- not now: a window that gets the event back at once may still hear this one
	ns.Timers:Every(Played.TICK, count, COUNT)
	hand(total)
end

ns.OnEnable(function()
	if not pcall(events.RegisterEvent, events, Played.EVENT, function(_, total) onAnswer(total) end) then return hand(nil) end
	events:RegisterEvent("PLAYER_ENTERING_WORLD", function()
		events:UnregisterEvent("PLAYER_ENTERING_WORLD")
		ask(0)
	end)
end)

-- Never the seconds: only whether the game answers.
function Played:DebugLines()
	return { ("Time played: asked %d time(s), %d answer(s)%s"):format(state.asked, state.answers,
		Config.undecided and ", waiting to know whose the saved data is" or "") }
end

if ns.addon and ns.addon.AddDebugSection then
	ns.addon:AddDebugSection("Time played", function() return Played:DebugLines() end)
end
