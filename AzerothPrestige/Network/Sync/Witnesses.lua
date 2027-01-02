-- The messages of the witnesses: ATT "I was there too" to the group, ATQ "was this player with you?" and its answer ATA (SPEC-06
-- §12.2.4 to §12.2.6, SPEC-05 §11.3, M4.6). Lua 5.1. New in Azeroth Prestige.
--
-- What they say, whom and when is decided in Domain/Attestation.lua, which knows nothing of the messages: here they only leave
-- and arrive, and it is decided how many answers leave. An ATT and an ATQ have what Attestation gives; an ATA has 1 or 0.
local _, ns = ...
local Witnesses = {}
ns.SyncWitnesses, ns.modules = Witnesses, ns.modules or {}
ns.modules.SyncWitnesses = Witnesses

local Net, Router, Common = ns.Net, ns.Router, ns.SyncCommon
local RATES, stats, sharesDetail, isHeard = Common.RATES, Common.stats, Common.SharesDetail, Common.IsHeard
local steadyNow, tally = ns.Clock.Steady, ns.Values.Tally

local confirmedFrom, confirmedCount = nil, 0   -- the answers to an ATQ of this minute

-- Whether we told the group of this event together with that player. It says with whom we played, so it follows the setting of
-- the detailed profile; without it there is no answer at all, which means the same as a no.
function Witnesses.OnQuestion(data, _, info)
	if not sharesDetail() then return tally(stats.ignored, "DETAIL") end
	local now = steadyNow()
	if not confirmedFrom or now - confirmedFrom >= RATES.CONFIRM_IN or now < confirmedFrom then
		confirmedFrom, confirmedCount = now, 0
	end
	if confirmedCount >= RATES.CONFIRM then return tally(stats.ignored, "MANY") end
	confirmedCount = confirmedCount + 1
	local ok, why = Net:Send("ATA", { a = ns.Attestation:Confirms(data.who, data.t, data.k) and 1 or 0 }, "WHISPER", info.sender,
		info.seq)
	if not ok then return tally(stats.ignored, why) end
	stats.confirmed = stats.confirmed + 1
end

-- What Attestation:Start gets: the three ways it has to reach the others.
Witnesses.LINK = {
	tell = function(data, dist, done) return Net:Send("ATT", data, dist, nil, nil, done) end,
	reach = function(key)
		local sender, at = Router.SenderOf(key)
		return sender ~= nil and isHeard(at)
	end,
	ask = function(key, data, done)
		local sender = Router.SenderOf(key)
		if not sender then return false, "UNHEARD" end
		return Net:Ask("ATQ", data, sender, RATES.WAIT[1], done)
	end,
}

-- An ATT: it comes from a group only (Router.CHANNELS).
function Witnesses.OnPresence(data, from) ns.Attestation:Heard(from, data.t, data.k) end
