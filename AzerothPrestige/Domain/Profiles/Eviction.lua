-- The profiles of the others, what stays when there is no room for all: who goes, and in which order (SPEC-04 §10.3, E1-E6, M4.4).
-- Lua 5.1. New in Azeroth Prestige.
--
-- First what cannot be read. Then as many as there are too many: a beacon alone, then one told by a single relay or flagged, then
-- the others, and last who was heard lately; in each group who was heard longest ago. Never the first `tops` of a category or of
-- the Global, nor a companion (guild, friends).
--
-- It reads thousands of lines, so it works in pieces: after each one it calls `pause`, which may give the frame back to the game.
-- Meanwhile profiles come and change: nothing read before a pause is believed after it without looking again.
--
-- Pure (see Plausibility.lua): it never writes. Who goes is told to `job.remove`; ProfileStore.lua is who takes them out.
local _, ns = ...
local Eviction = {}
ns.ProfileEviction, ns.modules = Eviction, ns.modules or {}
ns.modules.ProfileEviction = Eviction

local pairs, ipairs = pairs, ipairs
local floor, max = math.floor, math.max
local Codec, Line = ns.Codec, ns.ProfileLine
local CATEGORIES = ns.Ladder.CATEGORIES

Eviction.UNIT = 25                -- profiles of one piece of work
local UNIT = Eviction.UNIT

-- The order in which the profiles that may go do go: the group, then who was heard longest ago.
local function rankOf(line, now, recent)
	local seen, src, flagged, points = Line.Glance(line, now)
	if not seen then return 0 end
	local group = 3
	if seen > now - recent then group = 4
	elseif not points then group = 1
	elseif src == 3 or flagged then group = 2 end
	return group * 1e11 + seen
end

-- The `size` largest values that are put in, each with its item: a heap with the smallest on top.
local function newHeap(size) return { size = size, n = 0, value = {}, item = {} } end

local function put(heap, value, item)
	local values, items, n = heap.value, heap.item, heap.n
	local at
	if n < heap.size then
		at = n + 1
		heap.n = at
		while at > 1 do
			local up = floor(at / 2)
			if values[up] <= value then break end
			values[at], items[at] = values[up], items[up]
			at = up
		end
	else
		if n == 0 or value <= values[1] then return end
		at = 1
		while true do
			local down = 2 * at
			if down > n then break end
			if down < n and values[down + 1] < values[down] then down = down + 1 end
			if values[down] >= value then break end
			values[at], items[at] = values[down], items[down]
			at = down
		end
	end
	values[at], items[at] = value, item
end

-- job: { profiles = the saved table, now, target = how many may stay, tops, recent = seconds, companions = { [key] = true },
--        isKey(key), count() -> how many there are at that moment, remove(key) }
function Eviction.Run(job, pause)
	local profiles, now, remove = job.profiles, job.now, job.remove

	-- All the keys at once: a table that gets new keys cannot be walked in slices.
	local keys, n = {}, 0
	for key in pairs(profiles) do
		n = n + 1
		keys[n] = key
	end

	local number, tops, glance, isKey = Codec.ReadNumber, {}, Line.Glance, job.isKey
	local AT_GP, DIGITS = Line.AT_GP, Line.DIGITS
	for i = 1, #CATEGORIES + 1 do tops[i] = newHeap(job.tops) end
	for i = 1, n do
		local key = keys[i]
		local line = profiles[key]
		if line ~= nil then
			local seen, src, flagged, points = glance(line, now)
			if not seen or not isKey(key) then
				remove(key)
			elseif src ~= 3 and not flagged then
				local gp = number(line, AT_GP, DIGITS) or 0
				if gp > 0 then put(tops[#CATEGORIES + 1], gp, i) end
				for c = 1, points and #CATEGORIES or 0 do
					local pp = number(line, points + DIGITS * (c - 1), DIGITS) or 0
					if pp > 0 then put(tops[c], pp, i) end
				end
			end
		end
		if i % UNIT == 0 then pause() end
	end
	local kept = {}
	for _, heap in ipairs(tops) do
		for i = 1, heap.n do kept[heap.item[i]] = true end
		pause()
	end
	tops = nil

	-- Who goes: as many as there are too many, the first in the order of the groups.
	local leaving, companions, recent = newHeap(max(job.count() - job.target, 0)), job.companions, job.recent
	for i = 1, n do
		local key = keys[i]
		local line = profiles[key]
		if line ~= nil and not kept[i] and not companions[key] then put(leaving, -rankOf(line, now, recent), key) end
		if i % UNIT == 0 then pause() end
	end
	for i = 1, leaving.n do
		local key = leaving.item[i]
		local line = profiles[key]
		-- Not who was heard, or sent a head, while this was running.
		if line ~= nil and rankOf(line, now, recent) <= -leaving.value[i] then remove(key) end
		if i % UNIT == 0 then pause() end
	end
end
