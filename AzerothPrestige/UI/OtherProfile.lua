-- OtherProfile: the Prestige page of another player, opened from the unit menu (SPEC-08 §14.2, SPEC-06 §12.3, M4.11,
-- Q39). Lua 5.1. New in Azeroth Prestige.
--
-- This file draws nothing: it holds whose page is open, asks for their profile and says what there is to show.
-- UI/ProfileView.lua draws it in place of the player's own.
--
--   OtherProfile.Can(key)          whether that player has a page: a player we know something about, never a character of
--                                  this account, and only with the switches "ui" and "network" on
--   OtherProfile.Open(key)         opens their page and asks for the whole profile, once for each opening (D-61); false
--                                  without a page
--   OtherProfile.Close()           back to the player's own profile
--   OtherProfile.key               whose page it is; nil = our own
--   OtherProfile.OnChange(fn)      fn("open") when another page is opened or closed, fn("data") when what it shows changed
--   OtherProfile.Read()            nil for our own, else what the header and the categories show (see below)
--   OtherProfile.Details(cat), OtherProfile.Timeline(cat), OtherProfile.Statistics()
--
-- What arrived is only read here, never saved by this file: nothing of our own is written from the network.
local _, ns = ...
local OtherProfile = {}
ns.OtherProfile, ns.modules = OtherProfile, ns.modules or {}
ns.modules.OtherProfile = OtherProfile

local L, Ladder, Config = ns.L, ns.Ladder, ns.Config
local type, ipairs, pairs = type, ipairs, pairs
local floor, max = math.floor, math.max
local tsort = table.sort

local DAY = 86400

local listeners = {}
local asked, reason            -- what Sync said when the page was opened
local listening = false

function OtherProfile.OnChange(fn) listeners[#listeners + 1] = fn end

local function changed(what)
	for _, fn in ipairs(listeners) do fn(what) end
end

local function listen()
	if listening then return end
	listening = true
	local function mine(key) if key == OtherProfile.key then changed("data") end end
	ns.Bus:On("PROFILE_CHANGED", mine)
	ns.Bus:On("PROFILE_QUESTION_ENDED", mine)
	-- a window that is really closed opens again on our own profile
	ns.MainFrame.OnClose(function()
		if OtherProfile.key then OtherProfile.Close() end
	end)
end

function OtherProfile.Can(key)
	if not (ns.Features.On("ui") and ns.Features.On("network")) then return false end
	if not Config.IsCharKey(key) or Config:IsMyChar(key) or Config:IsPlaying(key) then return false end
	return ns.ProfileStore:State(key) ~= nil
end

function OtherProfile.Open(key)
	if not OtherProfile.Can(key) then return false end
	listen()
	OtherProfile.key = key
	asked, reason = ns.Sync:Want(key, 2)
	changed("open")
	ns.MainFrame:Open("profile", "overview")
	return true
end

function OtherProfile.Close()
	if not OtherProfile.key then return end
	OtherProfile.key, asked, reason = nil, nil, nil
	changed("open")
end

-- The page of a player for who asks for it by its id (Core/Pages.lua): for the character playing it is our own profile.
ns.Pages.Add("player", function(key)
	return ns.Pages.Can("profile") and (Config:IsPlaying(key) or OtherProfile.Can(key))
end, function(key)
	if not Config:IsPlaying(key) then return OtherProfile.Open(key) end
	OtherProfile.Close()
	return ns.Pages.Ask("profile")
end)

---------------------------------------------------------------------------------------------------------------------
-- What there is to show
---------------------------------------------------------------------------------------------------------------------
local function profile()
	return OtherProfile.key and ns.ProfileStore:Get(OtherProfile.key) or nil
end

local function shares(p) return ns.Codec.HasFlag(p.fl, ns.Codec.FLAG_DETAIL) end

-- The sections of the detailed profile, only while its owner shares it: one they switched off is not shown again, even
-- if it came earlier in this session.
local function sectionsOf(p) return p and shares(p) and p.sections or nil end

-- Where the question for the details stands.
local function stateOf(p)
	if ns.Sync:Asking(p.key) then return "waiting" end
	if not shares(p) then return "private" end
	if p.sections then return "shown" end
	if not asked and reason == "TRIAL" then return "trial" end
	if not asked and reason == "UNHEARD" then return "unheard" end
	return "noanswer"
end

-- A category as ProfileView draws one: the rank of the peak (what their badge shows, SPEC-02 §6.6) and, once their head
-- arrived, the points.
local function category(p, cat)
	local entry = ns.ProfileView.StandingAt(p.peak[cat] or 1, p.head and p.head.pts[cat] or nil)
	entry.id, entry.name, entry.on = cat, Ladder.CATEGORY_NAMES[cat], true
	return entry
end

-- nil for our own profile. Else { key, name, state, flagged, imported, ... }: state = "gone" (nothing is kept about them any
-- more, and there is nothing else), "waiting", "private", "shown", "unheard", "trial" or "noanswer". With what is known:
-- global = the standing of the Global, vr, categories (pp nil without a head), detail
-- (the detailed profile is here), witnesses = { asked, yes } or nil, and from the head level, race, className,
-- classFile and guild.
function OtherProfile.Read()
	local key = OtherProfile.key
	if not key then return nil end
	local p = profile()
	local out = { key = key, name = Config.ShownName(key) }
	if not p then
		out.state = "gone"
		return out
	end
	out.state, out.flagged = stateOf(p), p.flagged
	out.imported = ns.Codec.HasFlag(p.fl, ns.Codec.FLAG_IMPORTED)
	out.global = ns.ProfileView.StandingAt(p.peak.GP or 1, p.gp, true)
	out.vr = p.vr
	out.categories = {}
	for i, cat in ipairs(Ladder.CATEGORIES) do out.categories[i] = category(p, cat) end
	local head = p.head
	if head then
		out.level = head.lvl
		out.className, out.classFile = ns.Compat.Creature.Class(head.cls)
		out.race = ns.Compat.Creature.Race(head.race)
		out.guild = head.gld ~= "" and head.gld or nil
	end
	out.detail = sectionsOf(p) ~= nil
	local verified = ns.Attestation:Verified(key)
	if verified and verified.asked > 0 then out.witnesses = verified end
	return out
end

-- The details of one of their categories; nil without their points.
function OtherProfile.Details(cat)
	local p = profile()
	if not (p and p.head) then return nil end
	return ns.ProfileView.DetailsOf(category(p, cat))
end

-- The ladder of one of their categories: the dates of their steps never travel.
function OtherProfile.Timeline(cat)
	local p = profile()
	return ns.ProfileView.TimelineAt(p and p.peak[cat] or 1, {})
end

-- The statistics as ProfileView.Statistics gives them, from what they share: { rules (last is nil when none of their
-- latest events is of that rule), weeks (without a main category), shares, total, confirmed = { { boss, t, who, yes } }
-- from the newest, alts = { names }, detail }. Without the detailed profile the lists are empty.
function OtherProfile.Statistics()
	local p = profile()
	local sections = sectionsOf(p)
	local out = { rules = {}, weeks = {}, shares = {}, total = 0, confirmed = {}, alts = {}, detail = sections ~= nil }
	local pts = p and p.head and p.head.pts or {}
	for _, cat in ipairs(Ladder.CATEGORIES) do out.total = out.total + (pts[cat] or 0) end
	for i, cat in ipairs(Ladder.CATEGORIES) do
		local pp = pts[cat] or 0
		out.shares[i] = { cat = cat, pp = pp, percent = out.total > 0 and floor(pp * 100 / out.total + 0.5) or 0 }
	end
	if not sections then return out end

	local lastDay = {}
	for _, event in ipairs(sections.E or {}) do lastDay[event.s] = max(lastDay[event.s] or 0, event.dy) end
	for i, row in ipairs(sections.S or {}) do
		out.rules[#out.rules + 1] = { id = row.r, name = ns.ProfileView.RuleName(row.r), cat = ns.Ledger.CategoryOf(row.r),
			count = row.n, pp = row.pp, last = lastDay[i] and lastDay[i] * DAY + DAY / 2 or nil }
	end
	for _, row in ipairs(sections.K or {}) do
		out.weeks[#out.weeks + 1] = { week = row.wk, monday = (row.wk * 7 - 3) * DAY + DAY / 2, pp = row.pp }
	end
	tsort(out.weeks, function(a, b)
		if a.pp ~= b.pp then return a.pp > b.pp end
		return a.week > b.week
	end)
	for i = #out.weeks, ns.ProfileView.WEEKS + 1, -1 do out.weeks[i] = nil end
	for _, row in ipairs(sections.W or {}) do
		out.confirmed[#out.confirmed + 1] = { boss = ns.HistoryView.Subject(row.k) or L["UI_STATS_OTHER_RULE"], t = row.t,
			who = Config.ShownName(row.w), yes = ns.Attestation:Said(OtherProfile.key, row) }
	end
	tsort(out.confirmed, function(a, b)
		if a.t ~= b.t then return a.t > b.t end
		return a.boss < b.boss
	end)
	for _, key in ipairs(sections.A or {}) do
		if type(key) == "string" and Config.IsCharKey(key) then out.alts[#out.alts + 1] = Config.ShownName(key) end
	end
	return out
end
