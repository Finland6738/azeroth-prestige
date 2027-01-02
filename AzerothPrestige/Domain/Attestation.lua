-- Attestation: who was there when a group event happened, and how much of a profile that confirms (SPEC-05 §11.2-§11.4,
-- SPEC-06 §12.2.4-§12.2.6, M4.6). Lua 5.1. New in Azeroth Prestige.
--
-- After a kill every client of the group records its own events and tells the group which ones (ATT). Who hears it and has
-- the same event writes the sender in the event, as a witness (`w`), and the event may rise to trust level 3. A witness
-- confirms that two players were there, not the points: it changes no points, no rank, no id and no digest.
--
--   Attestation.Level(ev) -> 0..3             the trust level an event counts with: that of its rule too, never written
--   Attestation.IsCorroborated(ruleId)        the server can confirm what this rule counts
--   Attestation.CountsCompacted()             the verified points of the lines of compact count: not with the mark "imported"
--   Attestation.RatioOf(summary) -> { total, [cat] }   whole percents, of Ledger:Summary()
--   Attestation:Ratio(done) -> the last one known | nil   the player's own. done(ratio), optional: as soon as the ledger is read
--   Attestation.Rows(events) -> section W of the own profile | nil
--   Attestation:Heard(from, t, keys)          an ATT of this player; only from a group, which who receives has checked
--   Attestation:Confirms(who, t, k) -> true | false   whether our ATT and theirs were about this event: the answer to ATQ
--   Attestation:Verify(key)                   asks some witnesses of a profile that has just been opened
--   Attestation:Verified(key) -> { asked, yes } | nil   what they said in this session. Silence and a no mean nothing
--   Attestation:Start(link)   .Stats()   :DebugLines()
--
-- It knows nothing of the messages: Network/Sync/ calls Start with three functions, and only with the switch "network" on:
--   link.tell(data, dist, done) -> ok, reason   an ATT to the group; done(nil) when it has left, else done(reason)
--   link.reach(key) -> true | false             this player was heard lately, so a question can go to them
--   link.ask(key, data, done) -> ok, reason     an ATQ; done(answer) or done(nil, reason)
--
-- Saved in the character, both absent until there is something (ADR 0017):
--   witness = { n, by = { [charKey] = events } }      the events with a witness, and how many each name made rise
--   witnessLog = { { t, k, { charKey, ... } }, ... }  the ATTs sent, by time, with who sent theirs for the same event
-- Names of players are there and in the events, never in the log of the addon nor in /azp debug.
local _, ns = ...
local Attestation = {}
ns.Attestation, ns.modules = Attestation, ns.modules or {}
ns.modules.Attestation = Attestation

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local tinsert, tremove, tsort = table.insert, table.remove, table.sort
local Config, Compat, Ledger, Ruleset = ns.Config, ns.Compat, ns.Ledger, ns.Ruleset
local CATEGORIES = ns.Ladder.CATEGORIES

-- Times in seconds.
Attestation.LIMITS = {
	WITHIN = 120,                  -- between two records of the same event
	SETTLE = 2,                    -- after the last event of a kill, before the ATT
	KEYS = 3,                      -- events in one ATT
	WITNESSES = 5,                 -- of one event
	SHARE = 0.2, FIRST = 5,        -- of the confirmed events, that one witness can make rise; the first ones always
	NAMES = 500,                   -- in witness.by
	EARLY = 300, EARLY_MOST = 50, EARLY_EACH = 5,   -- an ATT without an event of ours yet: how long, how many, of one player
	LOG = 3000, LOG_AGE = 90 * 86400, LOG_NAMES = 39,
	ROWS = 10,                     -- of section W
	ASK = 10, ASK_MOST = 3,        -- between two ATQ, and for one profile opened
	QUEUE = 30, PROFILES = 50,     -- questions that wait, and profiles whose answers are kept
}
local LIMITS = Attestation.LIMITS
local SEND, ASK, READ = "attest.send", "attest.ask", "attest.ratio"

local link                          -- nil: not started
local stats = { sent = 0, lost = {}, heard = 0, ignored = {}, names = 0, risen = 0, asked = 0, yes = 0 }

local steadyNow, tally = ns.Clock.Steady, ns.Values.Tally
-- A whole number a double holds exactly, 0 .. 2^53 - 1: a yes or no, without a look at secret values.
local function isExactCount(v) return type(v) == "number" and v >= 0 and v < 2 ^ 53 and v == floor(v) end

-- The character's saved data, nil while nothing may be written in it.
local function writable()
	if Config:IsReadOnly("char") then return nil end
	return Config:Char()
end

---------------------------------------------------------------------------------------------------------------------
-- Trust levels and the verified ratio
---------------------------------------------------------------------------------------------------------------------
-- The newest ruleset says it for events and aggregates alike (an aggregate does not say its ruleset): so a compaction
-- never changes the ratio.
function Attestation.IsCorroborated(ruleId)
	local rule = Ruleset.Rule(Ruleset.Current(), ruleId)
	return rule ~= nil and rule.backfill == true
end

-- While the character has the mark "imported" (SPEC-04 §10.9.8) the witnesses of what came with the text do not count: whoever
-- writes a text can write them too. The events are not touched, so they count again when the mark goes. The same holds for the
-- verified part of compact, where nobody can tell one event from another.
local function mark()
	local char = Config:Char()
	return char and char.imported
end

function Attestation.Level(ev)
	if ev.src == "SIM" then return 0 end
	local tl = isExactCount(ev.tl) and min(ev.tl, 3) or 1
	if tl == 3 then
		local imported = mark()
		if not imported or ev.t > imported.t then return 3 end
		tl = 1
	end
	if Attestation.IsCorroborated(ev.r) then return 2 end
	return tl
end

-- The verified part of a line of compact that no rule corroborates.
function Attestation.CountsCompacted() return not mark() end

local function share(verified, points)
	if not (points > 0) then return 0 end
	return min(floor(100 * verified / points), 100)
end

function Attestation.RatioOf(summary)
	local ratio, verified, points = {}, 0, 0
	for _, cat in ipairs(CATEGORIES) do
		ratio[cat] = share(summary.verified[cat], summary.points[cat])
		verified, points = verified + min(summary.verified[cat], summary.points[cat]), points + summary.points[cat]
	end
	ratio.total = share(verified, points)
	return ratio
end

-- The ledger is read by a job: a page that is drawn never waits for thousands of events.
local known, knownOf, reading, waiting = nil, nil, false, {}   -- knownOf: the saved table it was read from

-- The last one read, if the character's data is still the same: it may be replaced during a session (Config:SetAsideFormer).
local function lastKnown() return knownOf == Config:Char() and known or nil end

local function readDone()
	local list = waiting
	reading, waiting = false, {}
	for _, fn in ipairs(list) do
		local ok, err = pcall(fn, lastKnown())
		if not ok then ns.Log.Error("Attestation", "after the ratio: %s", tostring(err):sub(1, 160)) end
	end
end

local function read(yield)
	local summary = Ledger:Summary(yield)
	known, knownOf = summary and Attestation.RatioOf(summary) or nil, Config:Char()
	readDone()
end

local jobs = LibStub("AzerothLib-Jobs-1.0"):New("AzerothPrestige", { quietErrors = true, onError = function(err)
	ns.Log.Error("Attestation", "the ratio was not read: %s", tostring(err):sub(1, 160))
	readDone()
end })

function Attestation:Ratio(done)
	if type(done) == "function" then waiting[#waiting + 1] = done end
	if not reading then
		reading = true
		if not jobs:Run(read, READ, { combat = true }) then read() end
	end
	return lastKnown()
end

---------------------------------------------------------------------------------------------------------------------
-- The witnesses of our events
---------------------------------------------------------------------------------------------------------------------
-- An event that others can confirm: of a rule with `witness`, and not simulated.
local function isShared(ev)
	if ev.src == "SIM" then return false end
	local rule = Ruleset.Rule(ev.rv, ev.r)
	return rule ~= nil and rule.witness == true
end

local function bookOf(char)
	char.witness = char.witness or { n = 0, by = {} }
	return char.witness
end

-- One more event for this name. When the names are too many, the one with the fewest events leaves.
local function credit(book, name)
	local by = book.by
	if not by[name] then
		local names, least = 0, nil
		for other, events in pairs(by) do
			names = names + 1
			if not least or events < by[least] or events == by[least] and other < least then least = other end
		end
		if names >= LIMITS.NAMES then by[least] = nil end
	end
	by[name] = (by[name] or 0) + 1
end

-- Writes a witness in an event of ours. Decided once, when the name comes: the event rises for the witness who has made the
-- fewest rise, unless that one has a fifth of the confirmed events already (§11.3). An event without points keeps the name
-- and counts for nothing.
local function confirm(ev, from)
	local char = writable()
	if not char then return end
	local w, least = type(ev.w) == "table" and ev.w or {}, from
	for _, name in ipairs(w) do if name == from then return end end
	if #w >= LIMITS.WITNESSES then return end
	local tl
	if type(ev.pp) == "number" and ev.pp > 0 then
		local book = bookOf(char)
		if #w == 0 then book.n = book.n + 1 end
		if ev.tl ~= 3 then
			local function of(name) return book.by[name] or 0 end
			for _, name in ipairs(w) do
				if type(name) == "string" and (of(name) < of(least) or of(name) == of(least) and name < least) then least = name end
			end
			if of(least) < max(LIMITS.FIRST, floor(LIMITS.SHARE * book.n)) then
				credit(book, least)
				tl = 3
			end
		end
	end
	Ledger:Confirm(ev, from, tl)
	stats.names = stats.names + 1
	if tl then
		stats.risen = stats.risen + 1
		ns.Bus:Emit("LEDGER_WITNESSED", ev.id, tl)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- What we told, and who told the same
---------------------------------------------------------------------------------------------------------------------
-- An entry is { t, k, names }, in memory until its ATT has left: what the group did not get cannot be confirmed.
local fresh, leaving = {}, {}      -- the events of the last seconds, and those whose ATT waits to leave

-- The first entry of the log at or after the time t.
local function firstAt(log, t)
	local lo, hi = 1, #log + 1
	while lo < hi do
		local mid = floor((lo + hi) / 2)
		if log[mid][1] < t then lo = mid + 1 else hi = mid end
	end
	return lo
end

-- Calls fn with the names of every saved entry of this event, until it returns true.
local function inLog(t, k, fn)
	local char = writable()          -- read only data is of a later version: its log may mean something else
	local log = char and char.witnessLog or {}
	for i = firstAt(log, t - LIMITS.WITHIN), #log do
		if log[i][1] > t + LIMITS.WITHIN then return false end
		if log[i][2] == k and fn(log[i][3]) then return true end
	end
	return false
end

local function addName(names, from)
	if #names >= LIMITS.LOG_NAMES then return end
	for _, name in ipairs(names) do if name == from then return end end
	names[#names + 1] = from
end

local function remember(from, t, k)
	for _, list in ipairs({ fresh, leaving }) do
		for _, entry in ipairs(list) do
			if entry[2] == k and abs(entry[1] - t) <= LIMITS.WITHIN then addName(entry[3], from) end
		end
	end
	inLog(t, k, function(names) addName(names, from) end)
end

local function save(entry)
	local char = writable()
	if not char then return end
	char.witnessLog = char.witnessLog or {}
	local log = char.witnessLog
	local at = #log + 1
	while at > 1 and log[at - 1][1] > entry[1] do at = at - 1 end
	tinsert(log, at, entry)
	if #log > LIMITS.LOG then tremove(log, 1) end
end

local function take(list, entry)
	for i, other in ipairs(list) do
		if other == entry then
			tremove(list, i)
			return
		end
	end
end

-- One ATT: the events of one kill, three at most.
local function tell(entries, dist)
	local keys, over = {}, false
	for i, entry in ipairs(entries) do
		keys[i] = entry[2]
		leaving[#leaving + 1] = entry
	end
	local function ended(how)
		if over then return end
		over = true
		for _, entry in ipairs(entries) do
			take(leaving, entry)
			if how == nil then save(entry) end
		end
		if how == nil then stats.sent = stats.sent + 1 else tally(stats.lost, how) end
	end
	local ok, why = link.tell({ t = entries[1][1], k = keys }, dist, ended)
	if not ok then ended(why or "REFUSED") end
end

---------------------------------------------------------------------------------------------------------------------
-- What the others told
---------------------------------------------------------------------------------------------------------------------
local early = {}                   -- { at, from, t, k = the keys without an event of ours }, the oldest first

-- Gives the name to every event of ours that the ATT is about; returns the keys without one.
local function match(from, t, keys)
	local wanted, left = {}, {}
	for _, k in ipairs(keys) do wanted[k] = "missing" end
	for ev in Ledger:Near(t, LIMITS.WITHIN) do
		if isShared(ev) then
			local k = Ledger.Subject(ev.k)
			if wanted[k] then
				wanted[k] = "found"
				confirm(ev, from)
			end
		end
	end
	for k, how in pairs(wanted) do
		remember(from, t, k)
		if how == "missing" then left[#left + 1] = k end
	end
	return left
end

local function tooOld(one, now) return now - one.at >= LIMITS.EARLY or now < one.at end

-- Nobody fills the memory: a player has a few, and so have all together.
local function keepEarly(from, t, keys)
	local now, own, oldest = steadyNow(), 0, nil
	for i = #early, 1, -1 do
		if tooOld(early[i], now) then
			tremove(early, i)
			if oldest then oldest = oldest - 1 end
		elseif early[i].from == from then
			own, oldest = own + 1, i
		end
	end
	if own >= LIMITS.EARLY_EACH then tremove(early, oldest) end
	if #early >= LIMITS.EARLY_MOST then tremove(early, 1) end
	early[#early + 1] = { at = now, from = from, t = t, k = keys }
end

function Attestation:Heard(from, t, keys)
	if not link then return end
	if Config:IsMyChar(from) then return tally(stats.ignored, "MINE") end   -- never for our own account, an old name neither
	stats.heard = stats.heard + 1
	local left = match(from, t, keys)
	if left[1] then keepEarly(from, t, left) end
end

-- Two seconds after the last event of a kill: what came before our events finds them, then ours are told.
local function settle()
	local now = steadyNow()
	for i = #early, 1, -1 do
		local one = early[i]
		if not tooOld(one, now) then one.k = match(one.from, one.t, one.k) end
		if tooOld(one, now) or not one.k[1] then tremove(early, i) end
	end
	local entries, dist = fresh, Compat.Group.Channel()
	fresh = {}
	if not dist then return end        -- alone: nobody to tell
	local batch = {}
	for _, entry in ipairs(entries) do
		if batch[1] and (batch[1][1] ~= entry[1] or #batch >= LIMITS.KEYS) then
			tell(batch, dist)
			batch = {}
		end
		batch[#batch + 1] = entry
	end
	if batch[1] then tell(batch, dist) end
end

-- A key as our trackers write them. One changed by hand would make a message that is not written at all.
local function isPlain(k) return #k <= 64 and k:find("^[%w:_%-]+$") ~= nil end

local function onAppended(ev)
	if not isShared(ev) or Compat.Time.Server() - ev.t > LIMITS.WITHIN then return end
	local k = Ledger.Subject(ev.k)
	if not isPlain(k) then return end
	for _, entry in ipairs(fresh) do if entry[1] == ev.t and entry[2] == k then return end end
	fresh[#fresh + 1] = { ev.t, k, {} }
	ns.Timers:After(LIMITS.SETTLE, settle, SEND)
end

function Attestation:Confirms(who, t, k)
	return inLog(t, Ledger.Subject(k), function(names)
		for _, name in ipairs(names) do if name == who then return true end end
		return false
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The witnesses of a profile
---------------------------------------------------------------------------------------------------------------------
-- Section W: the newest confirmed events, each with one witness, as many different ones as there are; then others. `events`
-- are those of Ledger:Summary().confirmed, the newest first. Never a character of ours: it would tell whose it is.
function Attestation.Rows(events)
	local rows, done, seen, used = {}, {}, {}, {}
	local function add(ev, again)
		local k = Ledger.Subject(ev.k)
		if done[ev] or #rows >= LIMITS.ROWS or not isPlain(k) or not (ev.t < 2 ^ 32) then return end
		for _, name in ipairs(ev.w) do
			local id = ev.t .. "\31" .. k .. "\31" .. tostring(name)
			if not seen[id] and (again or not used[name]) and Config.IsCharKey(name) and not Config:IsMyChar(name) then
				done[ev], seen[id], used[name] = true, true, true
				rows[#rows + 1] = { k = k, t = ev.t, w = name }
				return
			end
		end
	end
	for _, ev in ipairs(events) do add(ev, false) end
	for _, ev in ipairs(events) do add(ev, true) end
	tsort(rows, function(a, b)
		if a.t ~= b.t then return a.t > b.t end
		if a.k ~= b.k then return a.k < b.k end
		return a.w < b.w
	end)
	return rows[1] and rows or nil
end

local questions, nextAsk = {}, 0   -- { key, w, t, k, row }, the next one first
local opened, openedCount, order = {}, 0, 0   -- key -> { yes = { [row] = true }, asked, order }

local function yes(one)
	local of = opened[one.key]
	if not of or of.yes[one.row] then return end
	of.yes[one.row] = true
	stats.yes = stats.yes + 1
	ns.Bus:Emit("PROFILE_CHANGED", one.key)
end

local function pump()
	while questions[1] do
		local now = steadyNow()
		if now < nextAsk then
			ns.Timers:After(nextAsk - now, pump, ASK)
			return
		end
		local one = tremove(questions, 1)
		local ok = link.ask(one.w, { who = one.key, t = one.t, k = one.k }, function(data)
			if data and data.a == 1 then yes(one) end
		end)
		if ok then
			nextAsk = now + LIMITS.ASK
			stats.asked = stats.asked + 1
			if opened[one.key] then opened[one.key].asked = opened[one.key].asked + 1 end
		end
	end
end

-- The answers of a profile, a new list when it has none: the one opened longest ago makes room.
local function answersOf(key)
	if not opened[key] then
		if openedCount >= LIMITS.PROFILES then
			local last
			for other, of in pairs(opened) do if not last or of.order < opened[last].order then last = other end end
			opened[last], openedCount = nil, openedCount - 1
		end
		opened[key], openedCount = { yes = {}, asked = 0 }, openedCount + 1
	end
	order = order + 1
	opened[key].order = order
	return opened[key]
end

function Attestation:Verify(key)
	if not link then return end
	local profile = ns.ProfileStore:Get(key)
	local rows = profile and profile.sections and profile.sections.W
	if not rows or not rows[1] then return end
	local of, new, asked, still = answersOf(key), {}, {}, {}
	for _, row in ipairs(rows) do
		local id = row.t .. "\31" .. row.k .. "\31" .. row.w
		still[id] = of.yes[id]
		local one = { key = key, w = row.w, t = row.t, k = row.k, row = id }
		if row.w == key or of.yes[id] then   -- nobody is their own witness
		elseif row.w == Config.myKey then
			if self:Confirms(key, row.t, row.k) then
				still[id] = true
				stats.yes = stats.yes + 1
			end
		elseif #new < LIMITS.ASK_MOST and not asked[row.w] and not Config:IsMyChar(row.w) and link.reach(row.w) then
			new[#new + 1], asked[row.w] = one, true
		end
	end
	of.yes = still                      -- a row that is not told any more is forgotten
	for _, one in ipairs(questions) do  -- the profile that is open now goes first
		if one.key ~= key and #new < LIMITS.QUEUE then new[#new + 1] = one end
	end
	questions = new
	pump()
end

-- Whether the witness of a row of section W of that player's profile said yes, in this session.
function Attestation:Said(key, row)
	local of = opened[key]
	return of ~= nil and of.yes[row.t .. "\31" .. row.k .. "\31" .. row.w] == true
end

function Attestation:Verified(key)
	local of = opened[key]
	if not of then return nil end
	local n = 0
	for _ in pairs(of.yes) do n = n + 1 end
	return { asked = of.asked, yes = n }
end

---------------------------------------------------------------------------------------------------------------------
-- Start and report
---------------------------------------------------------------------------------------------------------------------
-- The saved lists, which the player can have changed by hand: what cannot be read goes, and so does what is too old.
local function clean(char, now)
	local book = char.witness
	if book ~= nil then
		if type(book) ~= "table" then book = {} end
		local by = {}
		for name, events in pairs(type(book.by) == "table" and book.by or {}) do
			if type(name) == "string" and isExactCount(events) then by[name] = events end
		end
		char.witness = { n = isExactCount(book.n) and book.n or 0, by = by }
	end
	local log = char.witnessLog
	if log == nil then return end
	local kept, sorted = {}, true
	for _, entry in pairs(type(log) == "table" and log or {}) do
		if type(entry) == "table" and isExactCount(entry[1]) and type(entry[2]) == "string" and type(entry[3]) == "table"
			and entry[1] >= now - LIMITS.LOG_AGE and entry[1] <= now + 86400 then
			sorted = sorted and (not kept[1] or kept[#kept][1] <= entry[1])
			kept[#kept + 1] = entry
		end
	end
	if not sorted then tsort(kept, function(a, b) return a[1] < b[1] end) end
	local extra = #kept - LIMITS.LOG
	if extra > 0 then
		local newest = {}
		for i = extra + 1, #kept do newest[#newest + 1] = kept[i] end
		kept = newest
	end
	char.witnessLog = kept
end

function Attestation:Start(functions)
	if link then return end
	link = functions
	local char, now = writable(), Compat.Time.Server()
	if char and isExactCount(now) then clean(char, now) end
	ns.Bus:On("LEDGER_APPENDED", onAppended)
end

-- A copy of the numbers of this session: { sent, lost, heard, ignored, names, risen, asked, yes, early, leaving, questions }.
function Attestation.Stats()
	local copy = Config.Copy(stats)
	copy.early, copy.leaving, copy.questions = #early, #fresh + #leaving, #questions
	return copy
end

-- Not Values.Tallies: the numbers are written as they are, not with %d.
local function plainTallies(list)
	local parts = {}
	for name, n in pairs(list) do parts[#parts + 1] = name .. " " .. n end
	tsort(parts)
	return parts[1] and table.concat(parts, ", ") or "none"
end

-- Part of the section "Network" of /azp debug (Network/Comm.lua). Numbers only: never the name of a player.
function Attestation:DebugLines()
	if not link then return {} end
	local char = writable() or {}
	local book, log, ratio = char.witness, char.witnessLog, lastKnown()
	local names = 0
	for _ in pairs(book and book.by or {}) do names = names + 1 end
	return {
		("confirmations: %d told, %d waiting, not told: %s; %d heard, %d without an event yet, ignored: %s"):format(stats.sent,
			#fresh + #leaving, plainTallies(stats.lost), stats.heard, #early, plainTallies(stats.ignored)),
		("witnesses: %d name(s) written, %d event(s) confirmed now; saved: %d event(s) with one, %d name(s), %d told"):format(
			stats.names, stats.risen, book and book.n or 0, names, log and #log or 0),
		("questions to witnesses: %d asked, %d yes, %d waiting; verified: %s"):format(stats.asked, stats.yes, #questions,
			ratio and ratio.total .. "%" or "not read yet"),
	}
end
