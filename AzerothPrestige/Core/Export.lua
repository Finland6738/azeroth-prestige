-- Export: the content export behind /azp export content and the position behind /azp where, the development commands
-- of SPEC-11 Q22, Q28 and Q29 (SPEC-03 §7.12.8, step M2.10), and the bosses observed while playing (step M2.13,
-- SPEC-11 Q33). Lua 5.1. New in Azeroth Prestige.
--
-- DEVELOPMENT BUILDS ONLY. Everything below sits between the debug markers: the BigWigs packager comments the block
-- out in every packaged build, so a release zip holds none of this code, and tools/check_package.py fails a package
-- where any of it stays active. The commands themselves are registered by Core/Commands.lua with { dev = true }, so a
-- release answers CMD_DEV_ONLY.
--
-- The export reads from the client only what it gives through Core/Compat.lua (every source 🔍 until the M0 probe):
-- the instances and encounters of the Encounter Journal, the LFG dungeons and their levels, the map tree with the map
-- sizes, a point inside every explored area of every zone (a grid scan), the flight nodes known on each continent, the
-- professions and the recipes of the player's own profession window, and the bosses this development build saw the
-- player finish (below). A secret or unreadable value is left out and counted. The text it builds (format 2, M2.13:
-- the C line and the part observed are new) is what tools/gen_content.py reads:
--
--   AZP-CONTENT 2
--   # a comment line
--   client <version> <build> <interface> <locale>
--   C <export id> [level=<n>]                              the exporting character: a random number kept in its own
--                                                          saved data, never its name, and its level (the zone proof)
--   part <encounters | observed | zones | recipes>         one per part the export holds
--   I <instanceID> j=<journalID> raid=<0|1> # name         an instance of the journal
--   E <encounterID> i=<instanceID> n=<order> # name         its encounters, in the journal's order
--   L <lfgID> i=<instanceID> min=<l> max=<l> [size=<n>] # name
--   V <instanceID> raid=<0|1> [size=<n>] [min=<l> max=<l>] # name          an instance with observed bosses
--   O <encounterID> i=<instanceID> kills=<n> wipes=<n> [bl=<l>] # name    an observed boss (bl: its boss level)
--   S <instanceID> <encounterID>,<encounterID>,...         the kills of its longest observed run, in their order
--   Z <uiMapID> [c=<continent uiMapID>] [w=<yards> h=<yards>] # name
--   A <areaID> z=<uiMapID> x=<0..1> y=<0..1> n=<grid hits> # name
--   T <continent uiMapID> <nodeID>,<nodeID>,...
--   P <skillLine> slot=<1..5> rank=<n> max=<n>
--   R <recipeID> p=<skillLine> learned=<0|1> # name
--   N <source> <count>                                     what each source gave; N skipped <n> = entries left out
--   END <lines> <hash>                                     the lines between the first and the last, Hash.Fast of them
--
-- The names are the client's own, in its language, only for the comments of the tables; they never hold a character
-- name. The work runs as a coroutine in slices (SLICE_MS ms per frame, at most SLICE_ITEMS steps), like
-- Trackers/Backfill.lua, and says how far it got every PROGRESS_MS; Export.Cancel stops it.
--
-- The zones part checks every zone of the map tree, about a thousand. A 40 x 40 grid on each was minutes of work, so a
-- zone gets the whole grid only when the character has explored something there: an explored overlay of the world
-- map, or a hit among the PROBE x PROBE points of the grid read first (they are points of the grid, kept for the full
-- scan). A zone without either keeps its Z line and gives no A lines, which is what the full grid gave too.
--@debug@
local ADDON, ns = ...
local Export = {}
ns.Export, ns.modules = Export, ns.modules or {}
ns.modules.Export = Export

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, ipairs, pairs, next, tostring = type, ipairs, pairs, next, tostring
local mathFloor, huge = math.floor, math.huge
local concat, tsort = table.concat, table.sort
local co = coroutine

Export.FORMAT = 2
Export.PARTS = { "encounters", "observed", "zones", "recipes" }
Export.GRID = 40            -- points per side of the scan of a zone: 1 600 points
Export.PROBE_STEP = 4       -- the probe reads every 4th point of the grid per side: 100 points
Export.MAX_LFG = 3000       -- the LFG ids tried
Export.MAX_DEPTH = 20       -- steps up the map tree
Export.SLICE_MS = 8         -- per frame: the game stays smooth
Export.SLICE_ITEMS = 5000
Export.PROGRESS_MS = 10000  -- a progress line every 10 seconds
Export.FEW_ZONES = 20       -- fewer zones with explored areas than this: the character has explored little
Export.TAG = "export"

Export.MAX_OBSERVED = 1000   -- observed encounters kept: more is never a list of bosses
Export.RUN_TIMEOUT = 4 * 3600 -- Delver's Q30 when Trackers/Delver.lua is not loaded
Export.BOSS_UNITS = 5

local running, slice, finish, report   -- the coroutine, its slice, the callbacks
local lastReport
local pending   -- the encounter in progress { e, bl }, for the boss levels read during it (memory only)

local function clock() return ns.Compat.Time.Precise() end

-- Gives the frame back once the slice is full.
local function tick()
	if not slice then return end
	slice.items = slice.items + 1
	if slice.items >= Export.SLICE_ITEMS or clock() - slice.start >= Export.SLICE_MS then co.yield() end
end

-- A name for a comment: one line, no "|" (it would start an escape sequence in the copy box).
local function clean(name)
	if type(name) ~= "string" then return nil end
	name = name:gsub("[%c|#]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	if name == "" then return nil end
	return name
end

local function add(out, text, name)
	local n = clean(name)
	out[#out + 1] = n and (text .. " # " .. n) or text
end

local function coord(v) return ("%.4f"):format(v) end

-- Tells the caller how far the export got: report(part, done, total, found); at most once per PROGRESS_MS unless
-- forced (the start of a part).
local function progress(part, done, total, found, force)
	if not report then return end
	local now = clock()
	if not force and lastReport and now - lastReport < Export.PROGRESS_MS then return end
	lastReport = now
	report(part, done, total, found)
end

local function sortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	tsort(keys)
	return keys
end

-- A whole number >= 0 the client lets the addon read, else nil (a secret is never compared).
local function whole(v)
	if Safe.IsSecret(v) or type(v) ~= "number" or v ~= v or v < 0 or v == huge or v ~= mathFloor(v) then
		return nil
	end
	return v
end

local function contains(list, value)
	for _, v in ipairs(list) do
		if v == value then return true end
	end
	return false
end

---------------------------------------------------------------------------------------------------------------------
-- Observed bosses (M2.13, SPEC-03 §7.12.8, SPEC-11 Q33)
---------------------------------------------------------------------------------------------------------------------
-- On WoW Forever the Encounter Journal is empty and the LFG dungeons give no instance id, so the encounters part finds
-- no boss. A development build records instead every encounter the player finishes in a dungeon or a raid. The list
-- is the same for every character, so it is saved account-wide, in AzerothPrestigeDB.dev.observed (development
-- builds only; Core/Config.lua has no rule for it and keeps it as it is):
--   instances[instanceID] = { name, raid, size, min, max, best = { encounterID, ... }, run = { d, b, kills } }
--     size = maxPlayers of GetInstanceInfo, min, max = the levels of its LFG dungeon when the client gives them,
--     best = the kills of its longest run in their order, run = its open run (difficulty, time of the last kill, kills)
--   encounters[encounterID] = { i, name, kills, wipes, bl }   bl = the highest boss-unit level read in its kills
--   skipped = the encounters left out: secret or unreadable values, the same boss in a second instance, beyond the cap
-- A run follows Delver's rule (Q30): the same instance and difficulty, no boss killed twice, at most RUN_TIMEOUT
-- between two kills. Every source is 🔍 (I1, I3, I5), read only through Core/Compat.lua. The part "observed" writes it
-- out and tools/gen_content.py turns it into Data/Encounters.lua (src = "obs").

-- The saved observations; nil when the development flag is off or the account data is not loaded or read-only.
local function store()
	local C = ns.Config
	local account = C and C.DEV and C.db and C.db.account
	if type(account) ~= "table" or C:IsReadOnly() then return nil end
	if type(account.dev) ~= "table" then account.dev = {} end
	local obs = account.dev.observed
	if type(obs) ~= "table" or type(obs.instances) ~= "table" or type(obs.encounters) ~= "table" then
		obs = { instances = {}, encounters = {}, skipped = 0 }
		account.dev.observed = obs
	end
	if not whole(obs.skipped) then obs.skipped = 0 end
	return obs
end

-- The highest level of the boss units now (UnitLevel of boss1 .. boss5, -1 and secrets left out), nil when none.
local function bossLevel()
	local best
	for i = 1, Export.BOSS_UNITS do
		local l = ns.Compat.Unit.BossLevel(i)
		if l and (not best or l > best) then best = l end
	end
	return best
end

local function onStart(encounterID)
	local id = whole(encounterID)
	pending = id and { e = id, bl = bossLevel() } or nil
end

local function onEngage()
	if not pending then return end
	local l = bossLevel()
	if l and (not pending.bl or l > pending.bl) then pending.bl = l end
end

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

-- The run of a kill of `id` at t in `inst`: the open one, or a new one (Q30).
local function runOf(inst, id, difficultyID, t)
	local run = inst.run
	local timeout = ns.Delver and ns.Delver.RUN_TIMEOUT or Export.RUN_TIMEOUT
	if type(run) ~= "table" or type(run.kills) ~= "table" or run.d ~= difficultyID or type(run.b) ~= "number"
		or t - run.b > timeout or contains(run.kills, id) then
		run = { d = difficultyID, kills = {} }
		inst.run = run
	end
	return run
end

-- ENCOUNTER_END (encounterID, name, difficultyID, groupSize, success) in a dungeon or a raid: the boss and its
-- instance, and for a kill its run. Returns the saved boss and the number of kills of its run (nil for a wipe), or nil
-- when nothing was recorded.
function Export.Observe(encounterID, name, _, _, success)
	local open = pending
	pending = nil
	local obs = store()
	if not obs then return nil end
	local at = ns.Compat.Instance.Details()
	if not (at and at.instanceType) then return nil end   -- outside a dungeon or a raid (a world boss)
	local id, result = whole(encounterID), whole(success)
	if not id or (result ~= 0 and result ~= 1) then
		obs.skipped = obs.skipped + 1
		return nil
	end
	local enc = obs.encounters[id]
	if not enc then
		if count(obs.encounters) >= Export.MAX_OBSERVED then
			obs.skipped = obs.skipped + 1
			return nil
		end
		enc = { i = at.instanceID, kills = 0, wipes = 0 }
		obs.encounters[id] = enc
	end
	if enc.i ~= at.instanceID then   -- the same boss in a second instance: the first one is kept
		obs.skipped = obs.skipped + 1
		return nil
	end
	enc.name = clean(name) or enc.name
	local inst = obs.instances[at.instanceID]
	if type(inst) ~= "table" then
		inst = {}
		obs.instances[at.instanceID] = inst
	end
	inst.name = clean(at.name) or inst.name
	inst.raid = at.instanceType == "raid"
	if at.maxPlayers and at.maxPlayers > 0 then inst.size = at.maxPlayers end
	local lo, hi = ns.Compat.Instance.DungeonLevels(at.lfgID)
	if lo then inst.min, inst.max = lo, hi end
	if result == 0 then
		enc.wipes = (whole(enc.wipes) or 0) + 1
		return enc
	end
	enc.kills = (whole(enc.kills) or 0) + 1
	local l = bossLevel()
	if open and open.e == id and open.bl and (not l or open.bl > l) then l = open.bl end
	if l and (not whole(enc.bl) or l > enc.bl) then enc.bl = l end
	local t = ns.Compat.Time.Server() or 0
	local run = runOf(inst, id, at.difficultyID, t)
	run.kills[#run.kills + 1] = id
	run.b = t
	if type(inst.best) ~= "table" or #run.kills > #inst.best then
		local best = {}
		for i, v in ipairs(run.kills) do best[i] = v end
		inst.best = best
	end
	return enc, #run.kills
end

do
	local frame = LibStub("AceEvent-3.0"):Embed({})
	local function listen(event, fn)
		pcall(frame.RegisterEvent, frame, event, function(_, ...)
			local ok, err = pcall(fn, ...)
			if not ok and ns.Log then ns.Log.Error("Export", "%s failed: %s", event, tostring(err)) end
		end)
	end
	listen("ENCOUNTER_START", onStart)
	listen("INSTANCE_ENCOUNTER_ENGAGE_UNIT", onEngage)
	listen("ENCOUNTER_END", function(...)
		local enc, n = Export.Observe(...)
		if enc and n and ns.addon and ns.L then
			ns.addon:Print(ns.L["CMD_EXPORT_BOSS_OBSERVED"]:format(enc.name or "?", n))
		end
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The parts
---------------------------------------------------------------------------------------------------------------------
local function encounters(out, stats)
	local J, I = ns.Compat.Journal, ns.Compat.Instance
	local tiers = J.Tiers()
	local seen, nInstances, nEncounters = {}, 0, 0
	for tier = 1, tiers or 1 do
		if tiers then J.SelectTier(tier) end
		for _, raid in ipairs({ false, true }) do
			local list, skipped = J.Instances(raid)
			stats.skipped = stats.skipped + skipped
			for _, inst in ipairs(list) do
				if not seen[inst.instanceID] then
					seen[inst.instanceID] = true
					nInstances = nInstances + 1
					add(out, ("I %d j=%d raid=%d"):format(inst.instanceID, inst.journalID, raid and 1 or 0), inst.name)
					local list2, skipped2 = J.Encounters(inst.journalID)
					stats.skipped = stats.skipped + skipped2
					for n, e in ipairs(list2) do
						nEncounters = nEncounters + 1
						add(out, ("E %d i=%d n=%d"):format(e.encounterID, inst.instanceID, n), e.name)
					end
				end
				tick()
			end
		end
	end
	local nLfg = 0
	for lfgID = 1, Export.MAX_LFG do
		local d = I.DungeonInfo(lfgID)
		if d and d.instanceID then
			nLfg = nLfg + 1
			add(out, ("L %d i=%d min=%d max=%d"):format(lfgID, d.instanceID, d.min, d.max)
				.. (d.size and (" size=" .. d.size) or ""), d.name)
		elseif d then
			stats.skipped = stats.skipped + 1
		end
		tick()
	end
	out[#out + 1] = "N journal " .. nInstances
	out[#out + 1] = "N encounters " .. nEncounters
	out[#out + 1] = "N lfg " .. nLfg
end

-- The bosses observed while playing (above): V, O and S lines, the instances in id order.
local function observed(out, stats)
	local obs = store() or { instances = {}, encounters = {}, skipped = 0 }
	local byInstance = {}
	for id, enc in pairs(obs.encounters) do
		if type(enc) == "table" and whole(id) and whole(enc.i) then
			byInstance[enc.i] = byInstance[enc.i] or {}
			byInstance[enc.i][#byInstance[enc.i] + 1] = id
		end
	end
	local nInstances, nEncounters = 0, 0
	for _, iid in ipairs(sortedKeys(obs.instances)) do
		local inst, list = obs.instances[iid], byInstance[iid]
		if type(inst) == "table" and whole(iid) and list then
			nInstances = nInstances + 1
			local text = ("V %d raid=%d"):format(iid, inst.raid and 1 or 0)
			if whole(inst.size) and inst.size > 0 then text = text .. " size=" .. inst.size end
			if whole(inst.min) and whole(inst.max) then text = text .. (" min=%d max=%d"):format(inst.min, inst.max) end
			add(out, text, inst.name)
			tsort(list)
			for _, id in ipairs(list) do
				local enc = obs.encounters[id]
				nEncounters = nEncounters + 1
				add(out, ("O %d i=%d kills=%d wipes=%d"):format(id, iid, whole(enc.kills) or 0, whole(enc.wipes) or 0)
					.. (whole(enc.bl) and (" bl=" .. enc.bl) or ""), enc.name)
			end
			local best = {}
			for _, id in ipairs(type(inst.best) == "table" and inst.best or {}) do
				if whole(id) then best[#best + 1] = id end
			end
			if #best > 0 then out[#out + 1] = ("S %d %s"):format(iid, concat(best, ",")) end
		end
		tick()
	end
	stats.skipped = stats.skipped + (whole(obs.skipped) or 0)
	stats.observed, stats.observedInstances = nEncounters, nInstances
	out[#out + 1] = "N observed " .. nEncounters
end

-- The top of the map tree above the player's map, nil when the client gives no map.
local function root(M)
	local node = M.Info(M.Best())
	for _ = 1, Export.MAX_DEPTH do
		if not (node and node.parent) then break end
		local up = M.Info(node.parent)
		if not up then break end
		node = up
	end
	return node
end

-- The explored areas at a point of the grid of a zone, read once (the probe and the full scan share them).
local function at(M, mapID, seen, gx, gy)
	local key = gx * 1024 + gy
	local set = seen[key]
	if set == nil then
		local G = Export.GRID
		set = M.ExploredAreas(mapID, (gx - 0.5) / G, (gy - 0.5) / G) or false
		seen[key] = set
		tick()
	end
	return set or nil
end

-- true when the character has explored something on the zone: an explored overlay, or a hit of the probe.
local function explored(M, mapID, seen)
	local overlays = M.ExploredOverlays(mapID)
	if overlays and next(overlays) then return true end
	local G, S = Export.GRID, Export.PROBE_STEP
	local first = mathFloor(S / 2)
	for gx = first, G, S do
		for gy = first, G, S do
			if next(at(M, mapID, seen, gx, gy) or {}) then return true end
		end
	end
	return false
end

-- The areas explored on a zone: { [areaID] = { n, x, y } }, the point of the grid closest to the middle of its hits;
-- empty without a scan (nothing explored there).
local function scan(M, mapID)
	local seen = {}
	if not explored(M, mapID, seen) then return {}, false end
	local hits, G = {}, Export.GRID
	for gx = 1, G do
		for gy = 1, G do
			local x, y = (gx - 0.5) / G, (gy - 0.5) / G
			for areaID in pairs(at(M, mapID, seen, gx, gy) or {}) do
				local h = hits[areaID] or { n = 0, sx = 0, sy = 0, points = {} }
				hits[areaID] = h
				h.n, h.sx, h.sy = h.n + 1, h.sx + x, h.sy + y
				h.points[#h.points + 1] = { x, y }
			end
		end
	end
	local out = {}
	for areaID, h in pairs(hits) do
		local cx, cy = h.sx / h.n, h.sy / h.n
		local best, bestD = nil, huge
		for _, p in ipairs(h.points) do
			local d = (p[1] - cx) ^ 2 + (p[2] - cy) ^ 2
			if d < bestD then best, bestD = p, d end
		end
		out[areaID] = { n = h.n, x = best[1], y = best[2] }
	end
	return out, true
end

local function zones(out, stats)
	local M, Taxi = ns.Compat.Map, ns.Compat.Taxi
	local top = root(M)
	local list, skipped
	if top then list, skipped = M.Children(top.mapID, M.TYPE_ZONE) end
	list = list or {}
	stats.skipped = stats.skipped + (skipped or 0)
	local cache = {}
	local function info(mapID)
		if cache[mapID] == nil then cache[mapID] = M.Info(mapID) or false end
		return cache[mapID] or nil
	end
	local function continentOf(zone)
		local node = zone
		for _ = 1, Export.MAX_DEPTH do
			local up = node.parent and info(node.parent)
			if not up then return nil end
			if up.mapType == M.TYPE_CONTINENT then return up.mapID end
			node = up
		end
		return nil
	end
	tsort(list, function(a, b) return a.mapID < b.mapID end)
	local continents, nZones, nAreas, nExplored = {}, 0, 0, 0
	progress("zones", 0, #list, 0, true)
	for _, zone in ipairs(list) do
		nZones = nZones + 1
		local c = continentOf(zone)
		if c then continents[c] = true end
		local w, h = M.WorldSize(zone.mapID)
		local text = "Z " .. zone.mapID .. (c and (" c=" .. c) or "")
		if w and h then text = text .. (" w=%d h=%d"):format(mathFloor(w + 0.5), mathFloor(h + 0.5)) end
		add(out, text, zone.name)
		local areas = scan(M, zone.mapID)
		if next(areas) then nExplored = nExplored + 1 end
		for _, areaID in ipairs(sortedKeys(areas)) do
			local a = areas[areaID]
			nAreas = nAreas + 1
			add(out, ("A %d z=%d x=%s y=%s n=%d"):format(areaID, zone.mapID, coord(a.x), coord(a.y), a.n),
				M.AreaName(areaID))
		end
		progress("zones", nZones, #list, nExplored)
		tick()
	end
	local nTaxi = 0
	for _, c in ipairs(sortedKeys(continents)) do
		local nodes = sortedKeys(Taxi.KnownOnMap(c) or {})
		if #nodes > 0 then
			nTaxi = nTaxi + #nodes
			out[#out + 1] = "T " .. c .. " " .. concat(nodes, ",")
		end
		tick()
	end
	out[#out + 1] = "N zones " .. nZones
	out[#out + 1] = "N areas " .. nAreas
	out[#out + 1] = "N taxi " .. nTaxi
	stats.zones, stats.explored, stats.areas = nZones, nExplored, nAreas
end

local function recipes(out, stats)
	local P = ns.Compat.Professions
	local list = P.List()
	for _, p in ipairs(list) do
		out[#out + 1] = ("P %d slot=%d rank=%d max=%d"):format(p.skillLine, p.slot, p.rank, p.max)
	end
	local line = P.OwnWindow() and P.OpenLine() or nil
	local ids, whole = nil, true
	if line then ids, whole = P.RecipeIDs() end
	local partial = ids ~= nil and not whole
	local listed, n = {}, 0
	for _, recipeID in ipairs(ids or {}) do listed[recipeID] = true end
	for _, recipeID in ipairs(sortedKeys(listed)) do
		local learned = P.Learned(recipeID)
		if learned == nil then
			partial = true
		else
			n = n + 1
			add(out, ("R %d p=%d learned=%d"):format(recipeID, line, learned and 1 or 0), P.RecipeName(recipeID))
		end
		tick()
	end
	if partial then stats.skipped = stats.skipped + 1 end
	stats.recipes, stats.professions = n, #list
	out[#out + 1] = "N professions " .. #list
	out[#out + 1] = "N recipes " .. n
end

local BUILD = { encounters = encounters, observed = observed, zones = zones, recipes = recipes }

-- The export id of this character (the C line): a random number saved in its own data the first time, so that the
-- generator tells two characters apart without a name (the zone proof, SPEC-11 Q34); nil without saved data.
local function exportID()
	local C = ns.Config
	local char = C and C.db and C.db.char
	if type(char) ~= "table" then return nil end
	if type(char.dev) ~= "table" then char.dev = {} end
	local v = whole(char.dev.exportID)
	if not v or v < 1 then
		v = math.random(1, 2147483646)
		char.dev.exportID = v
	end
	return v
end

---------------------------------------------------------------------------------------------------------------------
-- The text
---------------------------------------------------------------------------------------------------------------------
-- The export of the parts (a list, in the order of Export.PARTS), and its stats { lines, skipped, recipes }. Runs
-- inside the coroutine (tick yields), or straight through when no slice is set.
function Export.Build(parts)
	local C = ns.Compat
	local version, build = C.Client.Build()
	local body = {
		"# Azeroth Prestige content export: paste every line, from AZP-CONTENT to END, into the issue.",
		("client %s %s %s %s"):format(tostring(version or "unknown"), tostring(build or "unknown"),
			tostring(C.Client.Interface() or "unknown"), tostring(C.Client.Locale() or "unknown")),
	}
	local id = exportID()
	if id then
		local level = C.Player.Level()
		body[#body + 1] = "C " .. tostring(id) .. (level and (" level=" .. tostring(level)) or "")
	end
	local stats = { skipped = 0 }
	for _, part in ipairs(parts) do body[#body + 1] = "part " .. part end
	for _, part in ipairs(parts) do
		if part ~= "zones" then progress(part, 0, 0, 0, true) end
		BUILD[part](body, stats)
	end
	body[#body + 1] = "N skipped " .. stats.skipped
	local text = concat(body, "\n")
	stats.lines = #body
	-- tostring, not %d: the client's %d stops at 2^31 and the hash goes up to 2^32 ("integer overflow", in game)
	return ("AZP-CONTENT %d\n%s\nEND %d %s"):format(Export.FORMAT, text, #body, tostring(ns.Hash.Fast(text))), stats
end

-- The parts of a name ("encounters", ...), or all of them for nil; nil for an unknown name.
function Export.Parts(name)
	if name == nil then
		local all = {}
		for i, part in ipairs(Export.PARTS) do all[i] = part end
		return all
	end
	name = tostring(name):lower()
	for _, part in ipairs(Export.PARTS) do
		if part == name then return { part } end
	end
	return nil
end

function Export.Running() return running ~= nil end

local function step()
	slice = { items = 0, start = clock() }
	local ok, text, stats = co.resume(running)
	slice = nil
	if not ok then
		running, report = nil, nil
		return finish(nil, ns.Report:Clean(text))
	end
	if co.status(running) == "dead" then
		running, report = nil, nil
		return finish(text, stats)
	end
	ns.Timers:After(0, step, Export.TAG)
end

-- Starts the export of the parts; done(text, stats) at the end, or done(nil, reason) when it failed; onProgress(part,
-- done, total, found) (optional) when a part starts and every PROGRESS_MS. false, "BUSY" while another export runs.
function Export.Start(parts, done, onProgress)
	if running then return false, "BUSY" end
	finish, report, lastReport = done, onProgress, nil
	running = co.create(function() return Export.Build(parts) end)
	step()
	return true
end

-- Stops the running export: neither callback runs. false when none runs.
function Export.Cancel()
	if not running then return false end
	ns.Timers:Cancel(Export.TAG)
	running, finish, report = nil, nil, nil
	return true
end

-- Where the player stands: { mapID, name, x, y, areas = { areaID, ... } }; x, y nil without a position (inside an
-- instance), nil when the client gives no map.
function Export.Where()
	local M = ns.Compat.Map
	local mapID = M.Best()
	if not mapID then return nil end
	local info = M.Info(mapID)
	local x, y = M.Position(mapID)
	local areas = {}
	if x then areas = sortedKeys(M.ExploredAreas(mapID, x, y) or {}) end
	return { mapID = mapID, name = clean(info and info.name), x = x, y = y, areas = areas }
end

Export.Coord = coord
--@end-debug@
