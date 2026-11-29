-- Export: the content export behind /azp export content and the position behind /azp where, the development commands
-- of SPEC-11 Q22, Q28 and Q29 (SPEC-03 §7.12.8, step M2.10). Lua 5.1. New in Azeroth Prestige.
--
-- DEVELOPMENT BUILDS ONLY. Everything below sits between the debug markers: the BigWigs packager comments the block
-- out in every packaged build, so a release zip holds none of this code, and tools/check_package.py fails a package
-- where any of it stays active. The commands themselves are registered by Core/Commands.lua with { dev = true }, so a
-- release answers CMD_DEV_ONLY.
--
-- The export reads from the client only what it gives through Core/Compat.lua (every source 🔍 until the M0 probe):
-- the instances and encounters of the Encounter Journal, the LFG dungeons and their levels, the map tree with the map
-- sizes, a point inside every explored area of every zone (a grid scan), the flight nodes known on each continent, the
-- professions and the recipes of the player's own profession window. A secret or unreadable value is left out and
-- counted. The text it builds (format 1) is what tools/gen_content.py reads:
--
--   AZP-CONTENT 1
--   # a comment line
--   client <version> <build> <interface> <locale>
--   part <encounters | zones | recipes>                    one per part the export holds
--   I <instanceID> j=<journalID> raid=<0|1> # name         an instance of the journal
--   E <encounterID> i=<instanceID> n=<order> # name         its encounters, in the journal's order
--   L <lfgID> i=<instanceID> min=<l> max=<l> [size=<n>] # name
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

local type, ipairs, pairs, next, tostring = type, ipairs, pairs, next, tostring
local mathFloor, huge = math.floor, math.huge
local concat, tsort = table.concat, table.sort
local co = coroutine

Export.FORMAT = 1
Export.PARTS = { "encounters", "zones", "recipes" }
Export.GRID = 40            -- points per side of the scan of a zone: 1 600 points
Export.PROBE_STEP = 4       -- the probe reads every 4th point of the grid per side: 100 points
Export.MAX_LFG = 3000       -- the LFG ids tried
Export.MAX_DEPTH = 20       -- steps up the map tree
Export.SLICE_MS = 8         -- per frame: the game stays smooth
Export.SLICE_ITEMS = 5000
Export.PROGRESS_MS = 10000  -- a progress line every 10 seconds
Export.FEW_ZONES = 20       -- fewer zones with explored areas than this: the character has explored little
Export.TAG = "export"

local running, slice, finish, report   -- the coroutine, its slice, the callbacks
local lastReport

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
	local known, partial = nil, false
	if line then known, partial = P.Recipes() end
	if partial then stats.skipped = stats.skipped + 1 end
	local n = 0
	for _, recipeID in ipairs(sortedKeys(known or {})) do
		n = n + 1
		add(out, ("R %d p=%d learned=%d"):format(recipeID, line, known[recipeID].learned and 1 or 0),
			P.RecipeName(recipeID))
		tick()
	end
	stats.recipes, stats.professions = n, #list
	out[#out + 1] = "N professions " .. #list
	out[#out + 1] = "N recipes " .. n
end

local BUILD = { encounters = encounters, zones = zones, recipes = recipes }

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
		return finish(nil, ns.Diagnostics.CleanError(text))
	end
	if co.status(running) == "dead" then
		running, report = nil, nil
		return finish(text, stats)
	end
	ns.Scheduler.After(0, step, Export.TAG)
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
	ns.Scheduler.CancelTag(Export.TAG)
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
