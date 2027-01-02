-- Sync: the messages that carry the profiles (SPEC-01 §9.19, SPEC-06 §12.2, §12.3, §12.7, M4.5, M4.6). Lua 5.1. New in Azeroth
-- Prestige.
--
-- This file is the door: it starts the parts, tells them what changed in the game and in the settings, and reports. The parts,
-- loaded before it, in this order; the message that each one sends:
--   Common.lua               the rates (Sync.RATES) and what the others share
--   Profile.lua              the player's own profile. The one that decides what leaves this computer: its head says what
--   Beacons.lua       HEL    when the profile is announced, and where
--   Questions.lua     PRQ    whom we ask, and when
--   Answers.lua       PRF    who is answered, and how much in a minute
--   Witnesses.lua     ATT, ATQ, ATA   the confirmations of Domain/Attestation.lua
-- This file sends nothing. With the switch "network" off nothing of this folder runs: nothing is built, sent, timed or saved.
--
--   Sync:Want(key, level) -> true | false, reason   asks a player for the head (1: a page shows them in a list; never for a
--       badge, which needs only the beacon) or for the whole (2: their profile was opened, and only then). true: the question
--       waits its turn; what comes is told by PROFILE_CHANGED.
--       reasons: OFF, LEVEL, KEY (not a key), MINE (a character of this account), TRIAL (this account cannot send),
--       UNHEARD (not heard lately, so nobody we may write to), LOW (the traffic level: nothing but an opened profile),
--       FRESH (we have it), SILENT (did not answer a short while ago)
--   Sync:Asking(key) -> true while a question about this player waits its turn or its answer. Every question ends with
--       PROFILE_QUESTION_ENDED(key, why): no why when the answer came.
--   Sync.Stats()   Sync:DebugLines()
local _, ns = ...
local Sync = {}
ns.Sync, ns.modules = Sync, ns.modules or {}
ns.modules.Sync = Sync

local pcall = pcall
local Config, Compat, Net, Router, Common = ns.Config, ns.Compat, ns.Net, ns.Router, ns.SyncCommon
local Profile, Beacons, Questions, Answers, Witnesses = ns.SyncProfile, ns.SyncBeacons, ns.SyncQuestions, ns.SyncAnswers,
	ns.SyncWitnesses
local stats = Common.stats

Sync.RATES = Common.RATES

function Sync:Want(key, asked)
	if not Common.startedAt then return false, "OFF" end
	if asked ~= 1 and asked ~= 2 then return false, "LEVEL" end
	if not Config.IsCharKey(key) then return false, "KEY" end
	if Config:IsMyChar(key) then return false, "MINE" end
	if Compat.Player.IsTrial() == true then return false, "TRIAL" end
	return Questions.Want(key, asked)
end

function Sync:Asking(key) return Questions.IsAsking(key) end

---------------------------------------------------------------------------------------------------------------------
-- What changed
---------------------------------------------------------------------------------------------------------------------
local events = LibStub("AceEvent-3.0"):Embed({})

local function groupSize() return Compat.Group.Channel() and #Compat.Group.Units() + 1 or 0 end

local function onGroup()
	local size = groupSize()
	if size == 0 then Questions.OnGroupLeft() end
	Beacons.OnGroup(size)
end

local function onConfig(path)
	-- the category in evidence is in the beacon: told like a promotion, once after the last of some choices
	if path == "char.settings.featuredCategory" then return Beacons.OnPromotion() end
	local key = path:match("^account%.settings%.(.+)$")
	if key == "net" or key == "net.detail" then Profile.Forget() end   -- at once: nobody waits a minute to stop sharing
	if key == "net" or key == "net.traffic" then
		Questions.OnTraffic()
		Beacons.OnTraffic()
	end
	if key == "net" or key == "net.channel" then Beacons.OnChannel() end
end

local function onRegistered()
	Profile.Forget()
	Beacons.OnRegistered()
end

-- A trial account cannot send addon messages: said once in a session.
local trialSaid = false
local function warnTrial()
	if trialSaid or Compat.Player.IsTrial() ~= true then return end
	trialSaid = true
	ns.addon:Print(ns.L["TRIAL_NO_SEND"])
end

---------------------------------------------------------------------------------------------------------------------
-- Start and report
---------------------------------------------------------------------------------------------------------------------
function Sync:Start()
	if Common.startedAt then return end
	Common.startedAt = ns.Clock.Steady()
	warnTrial()
	ns.Bus:On("RESTRICTIONS_CHANGED", function(name) if name == "trial" then warnTrial() end end)
	Router:On("HEL", Questions.OnBeacon)
	Router:On("PRQ", Answers.OnQuestion)
	Router:On("ATT", Witnesses.OnPresence)
	Router:On("ATQ", Witnesses.OnQuestion)
	ns.Attestation:Start(Witnesses.LINK)
	ns.Bus:On("PROMOTION", Beacons.OnPromotion)
	ns.Bus:On("CONFIG_CHANGED", onConfig)
	ns.Bus:On("CHARACTER_REGISTERED", onRegistered)
	pcall(events.RegisterEvent, events, "GROUP_ROSTER_UPDATE", onGroup)
	Beacons.Start(groupSize())
end

-- A copy of the numbers of this session: { built, beacons, asked, answers, failed, sent, ignored, confirmed, version, wanted,
-- open }.
function Sync.Stats()
	local copy = Config.Copy(stats)
	copy.version, copy.wanted, copy.open = Profile.Version(), Questions.Counts()
	return copy
end

-- Part of the section "Network" of /azp debug (Network/Comm.lua). Numbers only: never the name of a player.
function Sync:DebugLines()
	if not Common.startedAt then return {} end
	local parts, why, version = Beacons.Next(), Profile.Blocked(), Profile.Version()
	local waits, open = Questions.Counts()
	return {
		("my profile: %s, built %d time(s)"):format(why and "none (" .. why .. ")" or version and "version " .. version or "not built yet",
			stats.built),
		("beacons: %s; next: %s"):format(Net.Counts(stats.beacons), parts[1] and table.concat(parts, ", ") or "none"),
		("questions: %d asked, %d answered, %d open, %d waiting; without an answer: %s"):format(stats.asked, stats.answers, open,
			waits, Net.Counts(stats.failed)),
		("answers: %d sent, %d for a witness, ignored: %s"):format(stats.sent, stats.confirmed, Net.Counts(stats.ignored)),
	}
end

ns.OnEnable(function()
	if Net:IsOn() then Sync:Start() end
end)
