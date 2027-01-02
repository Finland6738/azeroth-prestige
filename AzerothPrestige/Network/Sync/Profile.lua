-- The player's own profile: what the others are told of this player (SPEC-06 §12.2.1, §12.2.3, §12.2.7, §12.7, M4.5). Lua 5.1.
-- New in Azeroth Prestige.
--
-- PRIVACY. This is the one file that reads the player's own data and puts it in a message. What leaves this computer about the
-- player is only what is written here, the table of §12.7:
--   assemble     the head of a PRF and the beacon (HEL)
--   sectionsOf   the sections S, E, K and W of the whole profile, only while the detail is shared
--   alts         its section A: the other characters that the player publishes
-- Beacons.lua sends the beacon as it is here, Answers.lua what DataFor gives. The other messages have no data of the player
-- but what they did with the group: Questions.lua sends the number 1 or 2, Witnesses.lua the confirmations. The specification
-- lists what must never leave; above all the other characters of the account, unless the player publishes them, and the SIM
-- events (Q22), which Ledger:Summary takes away from points and peaks.
local _, ns = ...
local Profile = {}
ns.SyncProfile, ns.modules = Profile, ns.modules or {}
ns.modules.SyncProfile = Profile

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local floor, max, min = math.floor, math.max, math.min
local tsort = table.sort
local Codec, Config, Compat, Common = ns.Codec, ns.Config, ns.Compat, ns.SyncCommon
local Client = LibStub("AzerothLib-Client-1.0")
local RATES, stats, sharesDetail = Common.RATES, Common.stats, Common.SharesDetail
local steadyNow = ns.Clock.Steady

local BUILD = "net.profile"
local CATEGORIES = ns.Ladder.CATEGORIES
local MOST = { S = 64, E = 40, K = 5, A = 10 }

-- A whole number between low and high: with high = math.huge, infinity passes. Celebrations/Queue refuses it.
local function wholeWithin(v, low, high) return type(v) == "number" and v >= low and v <= high and v == floor(v) end

-- mine = { at, key, v, hel, head, sections }: what leaves, ready for the codec
local mine
local versioned = false                -- this session has given the profile a version
local building, waiting = false, {}    -- who waits for a profile: fn(profile) or fn(nil, reason)

-- Why there is no profile to tell now, nil when there is one. Nothing is told before the client has said who the player is
-- (ADR 0021), nor before the recompute of the login. Data that is read only is of a later version of the addon, or its
-- migration failed: its numbers may mean something else.
function Profile.Blocked()
	if not Common.startedAt then return "OFF" end
	if Compat.Player.IsTrial() == true then return "TRIAL" end
	if not Compat.Player.Identified() or not Config.myKey or not ns.Ledger:IsRecounted() then return "WAIT" end
	if Config:IsReadOnly("char") then return "READONLY" end
	return nil
end

local function addonVersion()
	local a, b, c = tostring(ns.addon:Version()):match("^v?(%d+)%.(%d+)%.(%d+)")
	return { min(tonumber(a) or 0, 63), min(tonumber(b) or 0, 63), min(tonumber(c) or 0, 63) }
end

-- The category the player shows, 0 for the highest one.
local function featured(char)
	local chosen = type(char.settings) == "table" and char.settings.featuredCategory
	for i, cat in ipairs(CATEGORIES) do if cat == chosen then return i end end
	return 0
end

-- Whether the saved points are above those the ledger explains, by more than who receives forgives (SPEC-05 §11.5, C7, C8).
local function isUncovered(summary)
	local limits = ns.ProfileStore.LIMITS
	for _, cat in ipairs(CATEGORIES) do
		local pts = summary.points[cat]
		if pts - summary.covered[cat] > max(limits.SUM_PP, pts * limits.SUM_SHARE) then return true end
	end
	return false
end

local function level(v)
	if v == -1 then return Codec.LEVEL_SKULL end
	return wholeWithin(v, 1, Codec.LEVEL_SKULL - 1) and v or Codec.LEVEL_UNREAD
end

-- The counters, the last events and the best weeks. An event says its day, never its hour nor what it was about.
local function sectionsOf(summary)
	local S, E, K, rowOf = {}, {}, {}, {}
	for ruleId, rule in pairs(summary.rules) do
		if #ruleId <= 24 and ruleId:find("^[%w_]+$") then
			S[#S + 1] = { r = ruleId, n = min(rule.n, 64 ^ 4 - 1), pp = min(rule.pp, 64 ^ 5 - 1), pv = min(rule.pv, 64 ^ 5 - 1) }
		end
	end
	tsort(S, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.r < b.r
	end)
	for i = #S, MOST.S + 1, -1 do S[i] = nil end
	for i, row in ipairs(S) do rowOf[row.r] = i end
	for _, ev in ipairs(summary.recent) do
		if rowOf[ev.r] and #E < MOST.E then
			E[#E + 1] = { s = rowOf[ev.r], dy = ev.dy, pp = min(ev.pp, 64 ^ 4 - 1), pl = level(ev.pl), gmx = level(ev.gmx),
				tl = wholeWithin(ev.tl, 0, 3) and ev.tl or 0 }
		end
	end
	for week, pp in pairs(summary.weeks) do K[#K + 1] = { wk = week, pp = min(pp, 64 ^ 5 - 1) } end
	tsort(K, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.wk > b.wk
	end)
	for i = #K, MOST.K + 1, -1 do K[i] = nil end
	return { S = S, E = E, K = K, W = ns.Attestation.Rows(summary.confirmed) }
end

-- The other characters that the player publishes. Only if this one is published too: otherwise its profile would tell whose
-- character it is. Never a name of before a rename. Read when an answer leaves, so a change counts at once.
local function alts()
	local account, list = Config:Account(), {}
	local chars = account and account.myChars or {}
	local me = chars[Config.myKey]
	if type(me) ~= "table" or me.publicAlt ~= true then return nil end
	for key, entry in pairs(chars) do
		if key ~= Config.myKey and type(entry) == "table" and entry.publicAlt == true and entry.renamedTo == nil
			and Config.IsCharKey(key) then
			list[#list + 1] = key
		end
	end
	tsort(list)
	for i = #list, MOST.A + 1, -1 do list[i] = nil end
	return list[1] and list or nil
end

-- The version of a profile with this hash (§12.2.7). It rises when the hash changes, and at the first profile of a session:
-- after a crash, or on a second computer, the saved one is older than the one the others remember, and they would refuse the
-- beacon as old. One that is too far ahead comes from a clock that was wrong, and everybody would refuse it.
local function versionOf(char, hash)
	local minutes = max(floor((Compat.Time.Server() - Codec.VERSION_EPOCH) / 60), 0)
	local saved = char.profileVersion
	if not wholeWithin(saved, 1, minutes + Codec.VERSION_AHEAD - 1) then saved = nil end
	if versioned and saved and char.profileHash == hash then return saved end
	return max(minutes, (saved or 0) + 1)
end

-- The profile as it is now, or nil and the reason. In one go, after a job has read the ledger.
local function assemble()
	local why = Profile.Blocked()
	if why then return nil, why end
	local Player, Ruleset, char = Compat.Player, ns.Ruleset, Config:Char()
	local digest, summary = ns.Ledger:Digest(), ns.Ledger:Summary()
	if not digest then return nil, "HASH" end
	local ratio = ns.Attestation.RatioOf(summary)
	local head = {
		key = Config.myKey, v = 1,
		rv = Ruleset.Get(char.rv) and char.rv or Ruleset.Current(),
		cr = max(char.createdAt or Compat.Time.Server(), Codec.FIRST_START),
		pts = summary.points, peak = summary.peak, gp = summary.gp,
		fc = featured(char), vr = ratio.total, vrc = ratio,
		cls = Player.ClassID(), race = Player.RaceID(), lvl = Player.Level(), fac = Player.Faction() or "N",
		gld = (Client.Guild()) or "",
		fl = (sharesDetail() and Codec.FLAG_DETAIL or 0) + (isUncovered(summary) and Codec.FLAG_UNCOVERED or 0),
		av = addonVersion(), dn = digest.n, dh = digest.h,
	}
	local text, _, field = Codec.WriteFields("PRF", head)
	if not text and field == "gld" then   -- too long, or with a sign that would be a colour: as if there was none
		head.gld = ""
		text, _, field = Codec.WriteFields("PRF", head)
	end
	if not text then return nil, "FIELD " .. tostring(field) end   -- the client has not said the class, the race or the level
	local hash = Codec.HeadHash(head)
	head.v = versionOf(char, hash)
	char.profileVersion, char.profileHash, versioned = head.v, hash, true
	stats.built = stats.built + 1
	return { at = steadyNow(), key = head.key, v = head.v, head = head, sections = sharesDetail() and sectionsOf(summary) or nil,
		hel = { v = head.v, rv = head.rv, gp = head.gp, peak = head.peak, fc = head.fc, vr = head.vr, h = hash, fl = head.fl,
			av = head.av } }
end

local function built(profile, why)
	local list = waiting
	building, waiting, mine = false, {}, profile
	for _, fn in ipairs(list) do
		local ok, err = pcall(fn, profile, why)
		if not ok then ns.Log.Error("Sync", "after a profile: %s", tostring(err):sub(1, 160)) end
	end
end

-- The ledger is read in pieces, at most 4 ms of a frame and 1 ms in a fight; what it gives is kept there, so the rest is short.
local function build(yield)
	local Ledger = ns.Ledger
	while yield and not Ledger:IsRead() do   -- an event that comes meanwhile makes it start again
		if not Ledger:Digest(yield) then break end   -- no bit library: `assemble` says so
		Ledger:Summary(yield)
	end
	built(assemble())
end

local jobs = LibStub("AzerothLib-Jobs-1.0"):New("AzerothPrestige", { quietErrors = true, onError = function(err)
	ns.Log.Error("Sync", "the profile was not built: %s", tostring(err):sub(1, 160))
	built(nil, "ERROR")
end })

-- Calls fn with the profile, at once when it was built in the last minute.
function Profile.With(fn)
	local why, now = Profile.Blocked(), steadyNow()
	if why then return fn(nil, why) end
	if mine and mine.key == Config.myKey and now >= mine.at and now - mine.at < RATES.BUILD then return fn(mine) end
	waiting[#waiting + 1] = fn
	if building then return end
	building = true
	if not jobs:Run(build, BUILD, { combat = true }) then build() end
end

-- The data of the PRF that answers a question for the head (1) or for the whole (2).
function Profile.DataFor(profile, asked)
	local data = {}
	for name, value in pairs(profile.head) do data[name] = value end
	if asked == 2 and profile.sections and sharesDetail() then
		data.sections = { S = profile.sections.S, E = profile.sections.E, K = profile.sections.K, W = profile.sections.W, A = alts() }
	end
	return data
end

-- At once: the next one is built again, whatever its age.
function Profile.Forget() mine = nil end

-- When the one in hand was built, and its version; nil without one.
function Profile.BuiltAt() return mine and mine.at end
function Profile.Version() return mine and mine.v end
