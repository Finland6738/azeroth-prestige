-- The answers (PRF): who gets the player's profile when they ask, and how much of it in a minute (SPEC-06 §12.2.3, §12.2.8, M4.5).
-- Lua 5.1. New in Azeroth Prestige.
-- What an answer says is decided in Profile.lua (DataFor), and sent here as it is.
local _, ns = ...
local Answers = {}
ns.SyncAnswers, ns.modules = Answers, ns.modules or {}
ns.modules.SyncAnswers = Answers

local pairs = pairs
local ceil, max = math.ceil, math.max
local Codec, Net, Common, Profile = ns.Codec, ns.Net, ns.SyncCommon, ns.SyncProfile
local RATES, stats, sharesDetail = Common.RATES, Common.stats, Common.SharesDetail
local steadyNow, tally = ns.Clock.Steady, ns.Values.Tally

local PIECE = { 249, 248 }             -- bytes of a message in one piece, and of each piece of a longer one (§12.1)

local answered, answeredCount = {}, 0    -- key -> { [level] = when a question of theirs was taken }
local spent = {}                         -- { at, pieces } of the answers of the last minute
local pending = 0                        -- answers that wait for the profile: each is a piece at least

local function spentUntil(now)
	local total = 0
	for i = #spent, 1, -1 do
		if now - spent[i].at >= RATES.PIECES_IN or now < spent[i].at then table.remove(spent, i)
		else total = total + spent[i].pieces end
	end
	return total
end

-- The pieces are counted here too, where their number is known: a question was taken when there was room for one.
local function reply(profile, asked, info)
	local data = Profile.DataFor(profile, asked)
	local text, why = Codec.Encode("PRF", info.seq, data)
	if not text then return tally(stats.ignored, why) end
	local pieces = #text <= PIECE[1] and 1 or ceil(#text / PIECE[2])
	local now = steadyNow()
	if spentUntil(now) + pieces > RATES.PIECES then return tally(stats.ignored, "MANY") end
	local ok, reason = Net:Send("PRF", data, "WHISPER", info.sender, info.seq)
	if not ok then return tally(stats.ignored, reason) end
	spent[#spent + 1] = { at = now, pieces = pieces }
	stats.sent = stats.sent + 1
end

-- Who asks too often, or when we have said enough, gets no answer. The limit for all goes first: so those we remember are few,
-- however many ask.
function Answers.OnQuestion(data, from, info)
	local asked = data.want == 2 and sharesDetail() and 2 or 1
	local now = steadyNow()
	if spentUntil(now) + pending >= RATES.PIECES then return tally(stats.ignored, "MANY") end
	local last = answered[from]
	if last and last[asked] and now - last[asked] < RATES.ANSWER[asked] and now >= last[asked] then
		return tally(stats.ignored, "OFTEN")
	end
	if not last then
		if answeredCount >= RATES.KEPT then
			for key, times in pairs(answered) do
				if now - max(times[1] or 0, times[2] or 0) >= RATES.ANSWER[2] then
					answered[key], answeredCount = nil, answeredCount - 1
				end
			end
		end
		last = {}
		answered[from], answeredCount = last, answeredCount + 1
	end
	last[asked] = now
	pending = pending + 1
	Profile.With(function(profile, why)
		pending = pending - 1
		if profile then reply(profile, asked, info) else tally(stats.ignored, why) end
	end)
end
