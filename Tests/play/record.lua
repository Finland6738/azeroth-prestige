-- What the plays of tools/compare_play.py have in common (step S.1, ADR 0023): the recorder, and what a player does.
-- New in Azeroth Prestige.
--
-- A play (Tests/play/play_<name>.lua) is a script: a character does things on the mock client, with the clock and the random
-- numbers of the play. The tool runs it on two versions of the addon and compares what was recorded, line by line:
--   chat   a line written in a chat window          sent   an addon message, with its channel, its target and its result
--   bus    an event of the addon's bus, in order    say    a chat message sent in the player's name
--   state  points, peaks, Global, size, digest, summary                      save   a field of a saved variable
--   box    a line of the copy box of /azp debug     see    what a play shows on purpose (a chat line with its badge)
-- A play says no expected value: it only has to reach the code. What must be right is the work of Tests/test_*.lua.
--
-- Plays use the game (Mock.*) wherever they can. The few names of the addon a play needs are in the group "the addon" below,
-- so a step that renames one of them changes this file in one place: it must work on both versions while the two differ.
local play = { wire = {} }   -- wire: the text of every message sent, for a play that sends one again
T.play = play

local lines = {}
local concat, sort = table.concat, table.sort

---------------------------------------------------------------------------------------------------------------------
-- The same random numbers in both versions: a generator of our own (MINSTD, exact in a Lua number), from the same seed at
-- the start of every scene. The game's math is a copy of this one, so it goes on through /reload.
---------------------------------------------------------------------------------------------------------------------
local seed = 1
math.random = function(a, b)
	seed = (seed * 48271) % 2147483647
	local x = (seed - 1) / 2147483646
	if not a then return x end
	if not b then a, b = 1, a end
	return a + math.floor(x * (b - a + 1))
end

---------------------------------------------------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------------------------------------------------
local function escaped(text)
	return (text:gsub("[%c\\]", function(c) return c == "\\" and "\\\\" or ("\\%d"):format(c:byte()) end))
end

local function write(who, clock, kind, text)
	lines[#lines + 1] = ("%s%.2f %-5s %s"):format(who, clock.now, kind, escaped(text))
end

local function sortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	sort(keys, function(a, b)
		local ta, tb = type(a), type(b)
		if ta ~= tb then return ta < tb end
		if ta == "number" or ta == "string" then return a < b end
		return tostring(a) < tostring(b)
	end)
	return keys
end

local function scalar(v)
	local t = type(v)
	if t == "number" then return ("%.17g"):format(v) end
	if t == "string" then return ("%q"):format(v) end
	if t == "boolean" or t == "nil" then return tostring(v) end
	return "<" .. t .. ">"   -- a function, a secret value
end

-- A value on one line, its keys in order.
local function inline(v, depth)
	if type(v) ~= "table" then return scalar(v) end
	if depth > 8 then return "<deep>" end
	local parts = {}
	for _, k in ipairs(sortedKeys(v)) do parts[#parts + 1] = "[" .. scalar(k) .. "]=" .. inline(v[k], depth + 1) end
	return "{" .. concat(parts, ",") .. "}"
end

-- A value with one line for each field: "<path> = <value>".
local function spread(out, path, v, depth)
	if type(v) ~= "table" then out(path .. " = " .. scalar(v)) return end
	if depth > 12 then out(path .. " = <deep>") return end
	local keys = sortedKeys(v)
	if #keys == 0 then out(path .. " = {}") end
	for _, k in ipairs(keys) do
		local name = type(k) == "string" and k:find("^[%a_][%w_]*$") and "." .. k or "[" .. scalar(k) .. "]"
		spread(out, path .. name, v[k], depth + 1)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The addon: everything a play needs of its insides
---------------------------------------------------------------------------------------------------------------------
-- The made-up content of Tests/fixtures/content_sample.lua, so that what the real tables hold does not matter.
local function content(ns)
	local sample = T.fixture("content_sample")
	ns.Encounters.Set(sample.encounters)
	ns.Quests.Set(sample.quests)
	ns.Zones.Set(sample.zones)
	ns.Secrets.Set(sample.secrets)
	ns.Professions.Set(sample.professions)
end

local function listen(ns, note)
	local bus = ns.Bus
	local emit = bus.Emit
	bus.Emit = function(self, event, ...)
		local parts = { tostring(event) }
		for i = 1, select("#", ...) do parts[#parts + 1] = inline((select(i, ...)), 0) end
		note("bus", concat(parts, " "))   -- before its listeners run: what they do comes after it
		return emit(self, event, ...)
	end
end

local function account(ns)
	local L = ns.Ledger
	local gp, categories = L:GP()
	return { points = L:Points(), peak = L:Peak(), gp = gp, categories = categories, size = L:Size(), digest = L:Digest(),
		summary = L:Summary() }
end

-- A recorded activity without its tracker: for the rules whose tracker does not exist yet, and for a past far away.
-- context "sample": the one the rule gives itself.
function play.record(ns, rule, key, context, opts)
	if context == "sample" then
		context = {}
		for k, v in pairs(ns.Ruleset.Rule(1, rule).sample or {}) do context[k] = v end
	end
	local ev, why = ns.Ledger:Record(rule, key, context, opts)
	play.note("see", ("record %s %s: %s"):format(rule, key, ev and ev.id or tostring(why)))
end

function play.rules(ns)
	local ids = { unpack(ns.Ruleset.RuleIds(1)) }
	sort(ids)
	return ids
end

function play.ask(c, key) c.ns.Sync:Want(key, 2) end   -- a profile opened by the player

-- The setting as the Settings page writes it.
function play.set(ns, key, value) ns.Config:Set("account.settings." .. key, value) end

local function boxLines(ns)
	local box = ns.Diagnostics.Box()
	return box and box.edit:GetText() or ""
end

---------------------------------------------------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------------------------------------------------
-- Calls note(text of each new entry) the moment the mock adds it to the list, so that chat lines, messages and events of the
-- bus are in the order they happened.
local function hook(list, kind, text, note)
	if getmetatable(list) then return end
	setmetatable(list, { __newindex = function(t, k, v)
		rawset(t, k, v)
		note(kind, text(v))
	end })
end

-- A setup: records what this client does, from before the addon loads. `who` is a prefix of its lines.
function play.watch(M, who)
	local world = M.world
	local clock = world.clock
	local function note(kind, text) write(who or "", clock, kind, text) end
	hook(world.output, "chat", tostring, note)
	hook(world.chat.attempts, "sent", function(e)
		play.wire[#play.wire + 1] = e.message
		return ("%s %s %s (result %s): %s"):format(e.prefix, e.chatType, tostring(e.target), tostring(e.result), e.message)
	end, note)
	hook(world.chat.messages, "say", function(e) return ("%s %s: %s"):format(tostring(e.chatType), tostring(e.target),
		tostring(e.message)) end, note)
	hook(world.chat.bnetSent, "sent", function(e) return ("battle.net %s: %s"):format(e.prefix, e.data) end, note)
	world.afterLoad = function(ns)
		content(ns)
		listen(ns, note)
	end
	return note
end

function play.note(kind, text) write("", Mock.clock, kind, text) end

-- The name of what comes next: the tool says it with the first difference.
function play.step(name) lines[#lines + 1] = "== " .. name end

-- What both saved variables hold, as a table in memory (client: one of the simulator, or none).
function play.saved(client)
	local M, E, who = client and client.Mock or Mock, client and client.E or _G, client and client.who or ""
	local function out(text) write(who, M.clock, "save", text) end
	spread(out, "account", E.AzerothPrestigeDB, 0)
	spread(out, "char", E.AzerothPrestigeCharDB, 0)
end

-- What is on the disk since the last logout: every character of the account.
function play.disk(client)
	local M, who = client and client.Mock or Mock, client and client.who or ""
	local function out(text) write(who, M.clock, "save", text) end
	local function read(path, slot)
		for _, name in ipairs(sortedKeys(slot)) do
			spread(out, path .. name, assert(loadstring("return " .. slot[name]))(), 0)
		end
	end
	read("disk ", M.world.disk.account)
	for _, key in ipairs(sortedKeys(M.world.disk.chars)) do read("disk " .. key .. " ", M.world.disk.chars[key]) end
end

function play.state(client)
	local M, who = client and client.Mock or Mock, client and client.who or ""
	spread(function(text) write(who, M.clock, "state", text) end, "ledger", account(M.ns), 0)
end

function play.commands(list)
	for _, line in ipairs(list) do
		play.step(line)
		Mock.Slash(line)
		if line == "/azp debug" then
			for text in boxLines(NS):gmatch("[^\n]+") do play.note("box", text) end
		end
	end
end

function play.reload()
	play.step("/reload")
	Mock.Reload()
end

function play.relog(away, change)
	play.step(("logout, %d s away, login"):format(away))
	Mock.Relog(away, change)
end

-- The end of a play: the last logout, and everything that was written.
function play.finish()
	play.step("the end: state, logout, saved data")
	play.state()
	Mock.Relog(0)
	play.disk()
end

-- Runs fn and gives the lines to the tool, with the error if there is one.
function play.run(fn)
	local ok, err = xpcall(fn, function(e) return tostring(e) .. debug.traceback("", 2) end)
	T.log(concat(lines, "\n"))
	if not ok then error(err, 0) end
end

-- One scene: a fresh client with `setup`, then fn().
function play.scene(name, setup, fn)
	describe("scene", function()
		before_boot(function(M)
			lines, seed = { "== scene: " .. name }, 20270102
			play.watch(M)
			setup(M)
		end)
		it(name, function() play.run(fn) end)
	end)
end

-- A scene in the network simulator: no client but the simulated ones, each with its prefix ("c1 ").
function play.meeting(name, opts, fn)
	local setup = opts.setup
	opts.setup = function(M, E, i)
		play.watch(M, "c" .. i .. " ")
		if setup then setup(M, E, i) end
	end
	it(name, function()
		lines, seed, play.wire = { "== scene: " .. name }, 20270102, {}
		play.run(function()
			local sim = T.sim().new(opts)
			for i, c in ipairs(sim.clients) do c.who = "c" .. i .. " " end
			fn(sim)
			sim:check()
		end)
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- What a player does, with the events in the order the client is expected to send them
---------------------------------------------------------------------------------------------------------------------
function play.accept(id, data, objectives)
	Mock.questData[id] = data or Mock.questData[id] or { l = 30 }
	local list = {}
	for _, q in ipairs(Mock.quests.list) do if q.questID ~= id then list[#list + 1] = q end end
	list[#list + 1] = { questID = id, level = Mock.questData[id].l or 0, objectives = objectives or { { numRequired = 8 } } }
	Mock.quests.Set(list)
	Mock.Fire("QUEST_ACCEPTED", id)
end

function play.turnIn(id)
	Mock.TurnIn(id, 100, 0)
	Mock.Fire("QUEST_REMOVED", id, false)
end

function play.abandon(id)
	Mock.quests.Remove(id)
	Mock.Fire("QUEST_REMOVED", id, false)
end

function play.quest(id, data)
	Mock.completed[id] = nil
	play.accept(id, data)
	Mock.Advance(2)
	play.turnIn(id)
	Mock.Advance(2)
end

-- The made-up instances of the sample content: a dungeon of five bosses and a raid of two.
play.DUNGEON, play.RAID = 9001, 9002
function play.enter(instanceID, extra)
	local raid = instanceID == play.RAID
	local details = { instanceID = instanceID, difficultyID = raid and 9 or 1, maxPlayers = raid and 40 or 5,
		type = raid and "raid" or "party" }
	for k, v in pairs(extra or {}) do details[k] = v end
	Mock.EnterInstance(details)
	Mock.Advance(1)
end

function play.leave()
	Mock.EnterInstance(nil)
	Mock.Advance(1)
end

function play.pull(id, success, seconds)
	Mock.Advance(20)
	Mock.SetCombat(true)
	Mock.StartEncounter(id)
	Mock.StepClock(seconds or 60)
	Mock.EndEncounter(success)
	Mock.SetCombat(false)
	Mock.Advance(2)
end

function play.stand(mapID, x, y, explored)
	local map = Mock.map
	map.best, map.x, map.y = mapID, x or 0.5, y or 0.5
	map.sizes[9411] = map.sizes[9411] or { 3200, 2133 }
	if explored then map.explored[mapID] = explored end
end

function play.discover(areaID, mapID)
	play.stand(mapID, 0.5, 0.5, Mock.map.explored[mapID] or {})
	Mock.Discover(areaID)
	Mock.Advance(3)
end

function play.party(...)
	local members = {}
	for i, level in ipairs({ ... }) do members[i] = { level = level } end
	Mock.group.Set({ members = members })
end

-- Saved data as an older version, or a fault, left it.
function play.found(saved)
	return function(M)
		M.player.level = 55
		M.SetSavedVariables(saved)
	end
end

-- Any function of the client that answers nothing but secret values from now on.
function play.hide(...)
	for _, path in ipairs({ ... }) do Mock.HideReturns(path) end
end
