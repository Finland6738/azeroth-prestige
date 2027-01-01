-- The network simulator (M4.7, ADR 0011 point 4, SPEC-06 §12): N complete clients of the addon on one simulated clock,
-- who hear each other through guild, group, realm channel and whispers, with latency, loss, chat lockdown and trial
-- accounts. Loaded by Tests/lib/harness.lua (T.sim); Tests/test_sync_sim.lua is its test file.
-- Adapted from Azeroth Accord (Tests/sim/sim.lua), same owner, GPL-3.0 (ADR 0013): kept are the world of its own for each
-- client, the delivery in order for each pair of clients and the counting of the pieces by type; Accord's guild, officers
-- and engine are gone, and groups, the realm channel, the lockdown and a clock that starts in Prestige's season are new.
--
-- Every client is the real addon in an environment and a mock client of its own (H.newWorld), so it knows nothing about the
-- others except what arrives as CHAT_MSG_ADDON. The compiled chunks are shared, which keeps a thousand of them in memory.
-- Nothing reads a real clock and every random number has a fixed seed, so a run gives the same result every time.
--
--   local sim = T.sim().new{ clients = 50, seed = 7, loss = 0.05 }
--   sim:advance(600)                    seconds of simulated time
--   sim:jump(30 * 86400)                with everybody logged out
--   local a = sim:client(1)             a.ns, a.Mock, a.E, a.key, a.sender
--   a:logout(); a:login()               the saved variables are written and read back
--   a:lockdown(true)                    Mock.chat.lockdown
--   sim:group({ 1, 2, 3, 4, 5 })        a party (raid = true for a raid); sim:ungroup(g)
--   sim:traffic()                       what each client sent, by type and channel, and the peaks
--   sim:check()                         no Lua error, no error in the log, no broken handler in any client
--
-- Sim.new options, all optional:
--   clients       how many (default 2); client i is Sim.nameOf(i) "Ashgrove"
--   seed          of the simulator and of math.random inside each client (default 1)
--   latency       seconds a piece takes, a number or { min, max } (default { 0.05, 0.4 })
--   loss          probability that one delivery of a piece is lost (default 0); the echo to the sender never is
--   step          seconds of a frame (default 1)
--   features      feature switches to turn on or off besides network (which is on) and the trackers and interface (off)
--   guild         function(i) -> name | nil (default: everybody in "Dawn")
--   trial         function(i) -> true for a trial account
--   setup         function(Mock, E, i), after the mock client is built and before the addon loads
--   loginWithin   seconds: every client logs in at a random moment of this window (default: all at once, now)
--   ready         function(client), right after a client's first login
--   lean          leave out the files of the interface (Sim.LEAN) and the mock's secret values, of which the simulator has
--                 none: Tests/test_sync_sim.lua proves that a lean client sends and receives the same as a complete one
--   trace         keep every piece as a line (sim.log), to compare two runs
--   times         keep when each client sent each piece (client.wire), to check the rates
local H, T = ...

local Sim = {}
Sim.__index = Sim
local Client = {}
Client.__index = Client

local NOW = 1798761600   -- 2027-01-01 00:00 UTC
local PREFIX = "AZPRES"
local FIRST, NEXT, LAST = 1, 2, 3   -- the first byte of a piece of a long message (azeroth-lib's Comm)
local GROUPS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local OFF = { delver = false, adventurer = false, pathfinder = false, artisan = false, backfill = false, ui = false,
	celebrations = false }

-- What a lean client gets in place of the mock's emulation of secret values (Tests/mock/90_secrets.lua): every call of
-- `type` and of the checks of azeroth-lib's Safe costs a Lua function there.
local plainType = type
local function no() return false end
local function yes() return true end

-- The files a lean client leaves out: nothing there sends, receives or keeps a profile, they only draw.
Sim.LEAN = { "^AzerothPrestige/UI/", "^AzerothPrestige/Celebrations/", "^AzerothPrestige/Badges/",
	"^AzerothPrestige/Libs/LibDataBroker", "^AzerothPrestige/Libs/LibDBIcon" }

local chunks = {}   -- path -> compiled chunk, shared by every world of this run of the tests

local function isLean(name)
	for _, pattern in ipairs(Sim.LEAN) do if name:find(pattern) then return true end end
	return false
end

local function letters(i)
	local out = ""
	i = i - 1
	repeat
		out = string.char(97 + i % 26) .. out
		i = math.floor(i / 26) - 1
	until i < 0
	return out
end

-- "Sima", "Simb", …: a first name that the client would accept, unique for each i.
function Sim.nameOf(i) return "Sim" .. letters(i) end

-- A generator of its own for each use, so the number of files a client loads never moves anybody's numbers. MINSTD stays
-- exact in a Lua number.
local function generator(seed)
	local state = seed % 2147483646 + 1
	local function draw()
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	for _ = 1, 5 do draw() end
	return function(a, b)
		local x = draw()
		if not a then return x end
		if not b then a, b = 1, a end
		return a + math.floor(x * (b - a + 1))
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Clients
---------------------------------------------------------------------------------------------------------------------
local function setupOf(sim, c)
	return function(Mock, E)
		Mock.features = {}
		for name, on in pairs(OFF) do Mock.features[name] = on end
		Mock.features.network = true
		for name, on in pairs(sim.features) do Mock.features[name] = on end
		Mock.SetTime(1000 + sim.time)
		Mock.SetServerTime(NOW + sim.time)
		Mock.player.name, Mock.player.surname, Mock.player.realm = c.name, "Ashgrove", ""
		Mock.player.guid = ("Player-1-%08X"):format(0xA000 + c.index)
		Mock.player.guild = c.guild
		Mock.player.trial = c.trial == true
		E.math.random, E.math.randomseed = c.random, nil
		if sim.lean then
			E.type, E.issecretvalue, E.canaccessvalue, E.canaccesstable = plainType, no, yes, yes
		end
		if sim.setup then sim.setup(Mock, E, c.index) end
	end
end

local function boot(sim, c, again)
	c.world:boot({ setups = { setupOf(sim, c) }, cache = chunks, noGlobals = true, carry = again or nil,
		skip = sim.lean and isLean or nil })
	c.ns, c.online = c.Mock.ns, true
end

local function newClient(sim, i, opts)
	local world = H.newWorld()
	local name = Sim.nameOf(i)
	local guild = "Dawn"
	if opts.guild then guild = opts.guild(i) end
	return setmetatable({ sim = sim, index = i, name = name, sender = name .. "-Ashgrove",
		key = name .. "-Ashgrove-Forever", guild = guild, trial = opts.trial and opts.trial(i) == true or false,
		world = world, E = world.E, Mock = world.Mock, online = false, random = generator(sim.seed * 7919 + i),
		sent = {}, received = { pieces = 0, bytes = 0 }, attempts = 0, peak = 0, peak10 = 0, recent = {}, lanes = {},
		wire = opts.times and {} or nil }, Client)
end

function Client:char() return self.E.AzerothPrestigeCharDB end
function Client:lockdown(on) self.Mock.chat.lockdown = on == true end

function Client:logout()
	if not self.online then return end
	self.world:logout()
	self.online = false
	self.Mock.chat.ClearSent()
end

-- Logs in again with what it saved. The custom channels are left at a logout, so the channel is joined anew.
function Client:login()
	if self.online then return end
	local chat = self.Mock.chat
	for id in pairs(chat.channels) do chat.channels[id] = nil end
	for name in pairs(chat.shown) do chat.shown[name] = nil end
	chat.buckets.AZPRES = nil
	self.Mock.SetTime(1000 + self.sim.time)
	self.Mock.SetServerTime(NOW + self.sim.time)
	boot(self.sim, self, true)
	self:joinGroup()
end

-- The mock group of this client, from the group the simulator put it in.
function Client:joinGroup()
	local g = self.partners
	if not g then return end
	local members = {}
	for _, i in ipairs(g.members) do
		local other = self.sim.clients[i]
		if other ~= self then
			members[#members + 1] = { name = other.name, guid = ("Player-1-%08X"):format(0xA000 + i) }
		end
	end
	self.Mock.group.Set({ raid = g.raid, members = members })
end

---------------------------------------------------------------------------------------------------------------------
-- The network
---------------------------------------------------------------------------------------------------------------------
local function channelName(c, target)
	local name = c.Mock.chat.channels[tonumber(target) or -1]
	return name and name:lower()
end

local function isInChannel(c, name)
	for _, other in pairs(c.Mock.chat.channels) do
		if other:lower() == name then return true end
	end
	return false
end

-- Who hears a piece, the sender too where the client gives it back (guild, group, channel).
local function receivers(sim, from, entry)
	local out, kind = {}, entry.chatType
	if kind == "WHISPER" then
		local to = sim.bySender[entry.target]
		if to then out[1] = to end
	elseif kind == "GUILD" then
		if not from.guild then return out end
		for _, c in ipairs(sim.guilds[from.guild]) do out[#out + 1] = c end
	elseif GROUPS[kind] then
		if not from.partners then return out end
		for _, i in ipairs(from.partners.members) do out[#out + 1] = sim.clients[i] end
	elseif kind == "CHANNEL" then
		local name = channelName(from, entry.target)
		if not name then return out end
		for _, c in ipairs(sim.clients) do
			if c.online and isInChannel(c, name) then out[#out + 1] = c end
		end
	end
	return out
end

-- The type of the message a piece belongs to: read from a whole message or from the first piece of a long one.
local function typeOf(from, entry)
	local m = entry.message
	local first = m:byte(1)
	local lane = entry.chatType .. "\t" .. tostring(entry.target)
	if first == NEXT or first == LAST then return from.lanes[lane] or "?", false end
	local text = first == FIRST and m:sub(2) or m
	local kind = text:match("^1(%u%u%u)") or "?"
	from.lanes[lane] = kind
	return kind, true
end

-- One piece counted for its sender, with the busiest second and ten seconds.
local function countSent(sim, c, kind, dist, bytes, whole)
	local of = c.sent[kind]
	if not of then of = {} c.sent[kind] = of end
	local to = of[dist]
	if not to then to = { pieces = 0, messages = 0, bytes = 0 } of[dist] = to end
	to.pieces, to.bytes = to.pieces + 1, to.bytes + bytes
	if whole then to.messages = to.messages + 1 end
	local second = math.floor(sim.time)
	local recent = c.recent
	if recent[#recent] and recent[#recent].at == second then
		recent[#recent].n = recent[#recent].n + 1
	else
		recent[#recent + 1] = { at = second, n = 1 }
	end
	while recent[1].at <= second - 10 do table.remove(recent, 1) end
	local ten = 0
	for _, r in ipairs(recent) do ten = ten + r.n end
	c.peak = math.max(c.peak, recent[#recent].n)
	c.peak10 = math.max(c.peak10, ten)
end

local function send(sim, from, entry)
	if entry.prefix ~= PREFIX then return end
	local kind, whole = typeOf(from, entry)
	local dist, message = entry.chatType, entry.message
	countSent(sim, from, kind, dist, #message, whole)
	if from.wire then from.wire[#from.wire + 1] = { at = sim.time, kind = kind, dist = dist, first = whole, to = entry.target } end
	if sim.log then
		sim.log[#sim.log + 1] = ("%.2f %d %s %s %s"):format(sim.time, from.index, dist, tostring(entry.target), message)
	end
	local lost, latency = sim.loss, sim.latency
	for _, to in ipairs(receivers(sim, from, entry)) do
		if to ~= from and (not to.online or lost > 0 and sim.random() < lost) then
			sim.lost = sim.lost + 1
		else
			local delay = latency[1] + (latency[2] - latency[1]) * sim.random()
			local slot = math.max(math.ceil((sim.time + delay) / sim.step - 1e-9), sim.slot + 1)
			-- the pieces of a pair arrive in the order they left: a long message is put together again only then
			local pair = from.index * 100000 + to.index
			local before = sim.lastSlot[pair]
			if before and before > slot then slot = before end
			sim.lastSlot[pair] = slot
			local bucket = sim.inflight[slot]
			if not bucket then bucket = {} sim.inflight[slot] = bucket end
			bucket[#bucket + 1] = { to = to, from = from, dist = dist, message = message }
		end
	end
end

local function route(sim, c)
	local chat = c.Mock.chat
	local sent = chat.sent
	c.attempts = c.attempts + #chat.attempts
	for i = 1, #sent do send(sim, c, sent[i]) end
	if #chat.attempts > 0 then chat.ClearSent() end
end

local function deliver(sim, item)
	local to = item.to
	if not to.online then sim.lost = sim.lost + 1 return end
	if to ~= item.from then
		to.received.pieces, to.received.bytes = to.received.pieces + 1, to.received.bytes + #item.message
	end
	to.Mock.chat.Receive(PREFIX, item.message, item.dist, item.from.sender)
end

local function frame(sim)
	sim.slot = sim.slot + 1
	sim.time = sim.slot * sim.step
	-- the mock keeps every event it fired, with the text of each message: a long run would keep them all
	if sim.slot % 64 == 0 then
		for _, c in ipairs(sim.clients) do
			if c.ns then c.Mock.fired = {} end
		end
	end
	local due = sim.inflight[sim.slot]
	if due then
		sim.inflight[sim.slot] = nil
		for _, item in ipairs(due) do deliver(sim, item) end
	end
	local pending = sim.pending
	if pending[1] and pending[1].loginAt <= sim.time then
		while pending[1] and pending[1].loginAt <= sim.time do
			local c = table.remove(pending, 1)
			boot(sim, c)
			c:joinGroup()
			if sim.ready then sim.ready(c) end
			route(sim, c)
		end
	end
	local step = sim.step
	for _, c in ipairs(sim.clients) do
		if c.online then
			c.Mock.Advance(step, step)
			route(sim, c)
		elseif c.ns then
			c.Mock.StepClock(step)
		end
	end
end

function Sim:advance(seconds)
	for _ = 1, math.floor(seconds / self.step + 0.5) do frame(self) end
end

-- Runs until fn() is true, looked at every `every` seconds (default 60), at most `limit` seconds. Returns whether it
-- became true, and the simulated seconds that passed.
function Sim:advanceUntil(fn, limit, every)
	every = every or 60
	local start = self.time
	while self.time - start < limit do
		self:advance(every)
		if fn() then return true, self.time - start end
	end
	return false, self.time - start
end

-- Time passes with nobody online: nothing runs, and who logs in again finds the clock moved.
function Sim:jump(seconds)
	for _, c in ipairs(self.clients) do
		if c.online then error("Sim:jump with client " .. c.index .. " online", 2) end
		if c.ns then c.Mock.StepClock(seconds) end
	end
	self.slot = self.slot + math.floor(seconds / self.step + 0.5)
	self.time, self.inflight, self.lastSlot = self.slot * self.step, {}, {}
end

function Sim:client(i) return self.clients[i] end

-- A party, or a raid, of these clients. Who was in another group leaves it.
function Sim:group(members, raid)
	local g = { members = {}, raid = raid == true }
	for _, i in ipairs(members) do
		g.members[#g.members + 1] = i
		local c = self.clients[i]
		c.partners = g
	end
	for _, i in ipairs(members) do
		local c = self.clients[i]
		if c.online then c:joinGroup() end
	end
	return g
end

function Sim:ungroup(g)
	for _, i in ipairs(g.members) do
		local c = self.clients[i]
		c.partners = nil
		if c.online then c.Mock.group.Leave() end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- What happened
---------------------------------------------------------------------------------------------------------------------
-- The traffic since the start (or the last resetTraffic), over `seconds` of it (default: all the time since then):
--   byType[type][dist] = { pieces, messages, bytes } of all clients together
--   perClient = { avg = pieces/s of the average client, max = of the busiest, bytes = avg bytes/s, maxBytes,
--                 received = avg pieces/s heard from others, peak = busiest second of any client, peak10 }
function Sim:traffic(seconds)
	seconds = seconds or math.max(self.time - self.from, 1)
	local byType, total, most, bytes, mostBytes, heard, peak, peak10 = {}, 0, 0, 0, 0, 0, 0, 0
	for _, c in ipairs(self.clients) do
		local mine, mineBytes = 0, 0
		for kind, of in pairs(c.sent) do
			for dist, n in pairs(of) do
				byType[kind] = byType[kind] or {}
				local t = byType[kind][dist] or { pieces = 0, messages = 0, bytes = 0 }
				byType[kind][dist] = t
				t.pieces, t.messages, t.bytes = t.pieces + n.pieces, t.messages + n.messages, t.bytes + n.bytes
				mine, mineBytes = mine + n.pieces, mineBytes + n.bytes
			end
		end
		total, bytes, heard = total + mine, bytes + mineBytes, heard + c.received.pieces
		most, mostBytes = math.max(most, mine), math.max(mostBytes, mineBytes)
		peak, peak10 = math.max(peak, c.peak), math.max(peak10, c.peak10)
	end
	local n = #self.clients
	return { seconds = seconds, byType = byType, perClient = { avg = total / n / seconds, max = most / seconds,
		bytes = bytes / n / seconds, maxBytes = mostBytes / seconds, received = heard / n / seconds, peak = peak,
		peak10 = peak10 } }
end

function Sim:resetTraffic()
	self.from, self.lost = self.time, 0
	for _, c in ipairs(self.clients) do
		c.sent, c.received, c.peak, c.peak10, c.recent, c.attempts = {}, { pieces = 0, bytes = 0 }, 0, 0, {}, 0
		if c.wire then c.wire = {} end
	end
end

-- The lines of the traffic table, one for each type and channel, for a test to log.
function Sim:trafficLines(seconds)
	local t, lines = self:traffic(seconds), {}
	local kinds = {}
	for kind in pairs(t.byType) do kinds[#kinds + 1] = kind end
	table.sort(kinds)
	for _, kind in ipairs(kinds) do
		local dists = {}
		for dist in pairs(t.byType[kind]) do dists[#dists + 1] = dist end
		table.sort(dists)
		for _, dist in ipairs(dists) do
			local of = t.byType[kind][dist]
			lines[#lines + 1] = ("%s %-7s %7d messages %7d pieces %9d bytes"):format(kind, dist, of.messages, of.pieces, of.bytes)
		end
	end
	local p = t.perClient
	lines[#lines + 1] = ("per client, over %d s: %.3f pieces/s (busiest client %.3f), %.1f bytes/s (busiest %.1f); "
		.. "peak %d in a second, %d in ten; heard %.3f pieces/s"):format(t.seconds, p.avg, p.max, p.bytes, p.maxBytes,
		p.peak, p.peak10, p.received)
	return lines
end

-- No Lua error in any client, nothing in its log at the level "error", no handler of the network that failed.
function Sim:check()
	for _, c in ipairs(self.clients) do
		if c.ns then
			local errors = c.Mock.errors
			if #errors > 0 then
				error(("client %d: %d Lua error(s), first: %s"):format(c.index, #errors, errors[1].message), 2)
			end
			local counts = c.ns.Log.Counts()
			if counts.error > 0 then
				error(("client %d: %s"):format(c.index, table.concat(c.ns.Log.Lines(5, "error"), "\n")), 2)
			end
			local handler = c.ns.Router.Stats().refused.HANDLER
			if handler then error(("client %d: %d handler failure(s)"):format(c.index, handler), 2) end
			local unknown = T.unknownEvents(c.ns.Bus)
			if unknown then error(("client %d: %s"):format(c.index, unknown), 2) end
		end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------------------------------------------------
function Sim.new(opts)
	opts = opts or {}
	collectgarbage("collect")
	local latency = opts.latency or { 0.05, 0.4 }
	if type(latency) ~= "table" then latency = { latency, latency } end
	local seed = opts.seed or 1
	local sim = setmetatable({ time = 0, slot = 0, step = opts.step or 1, latency = latency, loss = opts.loss or 0,
		seed = seed, random = generator(seed), features = opts.features or {}, setup = opts.setup,
		lean = opts.lean == true, ready = opts.ready, log = opts.trace and {} or nil, clients = {}, bySender = {}, guilds = {},
		inflight = {}, lastSlot = {}, pending = {}, from = 0, lost = 0 }, Sim)
	for i = 1, opts.clients or 2 do
		local c = newClient(sim, i, opts)
		sim.clients[i] = c
		sim.bySender[c.sender] = c
		if c.guild then
			sim.guilds[c.guild] = sim.guilds[c.guild] or {}
			table.insert(sim.guilds[c.guild], c)
		end
		c.loginAt = opts.loginWithin and sim.random() * opts.loginWithin or 0
	end
	if opts.loginWithin then
		for _, c in ipairs(sim.clients) do sim.pending[#sim.pending + 1] = c end
		table.sort(sim.pending, function(a, b)
			if a.loginAt ~= b.loginAt then return a.loginAt < b.loginAt end
			return a.index < b.index
		end)
	else
		for _, c in ipairs(sim.clients) do
			boot(sim, c)
			if sim.ready then sim.ready(c) end
		end
	end
	return sim
end

return Sim
