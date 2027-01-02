-- The messages of the profiles, what their parts share: the rates, the numbers of the session, and the questions about our own
-- settings and about the others that more than one part asks (SPEC-01 §9.19, M4.5). Lua 5.1. New in Azeroth Prestige.
-- The parts and what each does: Sync.lua, the door, which loads last. Nothing here puts anything in a message.
local _, ns = ...
local Common = {}
ns.SyncCommon, ns.modules = Common, ns.modules or {}
ns.modules.SyncCommon = Common

local Config, Compat, Discovery = ns.Config, ns.Compat, ns.Discovery

-- Every rate of SPEC-06 §12.2.8, in seconds unless it says otherwise.
Common.RATES = {
	BUILD = 60,                     -- a profile is used this long before it is built again
	FIRST = { 10, 40 },             -- the first beacon, after the login: at random, so that a realm does not speak at once
	EVERY = 15, JITTER = 0.2,       -- minutes between two beacons (Discovery.Interval on the channel), 20% more or less
	LOW = 2,                        -- times that interval, with the traffic level "low"
	PROMOTION = 5,                  -- after the last of some promotions
	GROUP = { 3, 10 },              -- after entering a group, or when somebody does
	AGAIN = 60,                     -- between two beacons for a promotion, and between two for a group
	RETRY = 5, RETRY_MOST = 300,    -- a beacon that could not leave: then twice as long each time
	ASK = 2,                        -- between two questions
	OPEN = 15,                      -- questions without an answer yet
	WAIT = { 30, 120 },             -- for an answer: the head, the whole
	SILENT = 600,                   -- who did not answer is not asked again
	SECOND = { 30, 90 },            -- but one of the group once more, after this: a message was lost, or they were busy
	HEARD = 4 / 3,                  -- of the interval of the channel: who was heard longer ago may be gone
	ANSWER = { 30, 120 },           -- between two answers to one player: the head, the whole
	KEPT = 200,                     -- players remembered for the two lines above, before those that are over are forgotten
	PIECES = 50, PIECES_IN = 60,    -- pieces of answers in all, in this time
	CONFIRM = 30, CONFIRM_IN = 60,  -- answers to an ATQ in all, in this time. The pace of ATT and ATQ: Attestation.LIMITS
}
local RATES = Common.RATES

-- When the messages started, on the steady clock: written by Sync:Start, and nil as long as the switch "network" is off.
Common.startedAt = nil

-- The numbers of this session: Sync.Stats gives a copy.
Common.stats = { built = 0, beacons = {}, asked = 0, answers = 0, failed = {}, sent = 0, ignored = {}, confirmed = 0 }

function Common.Between(range) return range[1] + math.random() * (range[2] - range[1]) end

function Common.SharesDetail() return Config:Setting("net.detail") ~= false end
function Common.IsLow() return Config:Setting("net.traffic") == "low" end

-- Whether who was heard at this time (Router.SenderOf) may still be there.
function Common.IsHeard(at)
	return at ~= nil and Compat.Time.Server() - at <= Discovery.Interval(Compat.Time.Server()) * 60 * RATES.HEARD
end
