-- Values (step S.2, SPEC-01 §9.7): the small questions about a value or a table that several files ask, each written once.
-- Pure: no game, no time, no saved data; only azeroth-lib's Safe, for the functions that refuse a secret value.
--
-- What does not say it refuses a secret value does not look: a secret number answers "number" to type() and raises when it
-- is compared. Give those only what Safe or Compat has already read.
--
-- Functions with a close meaning that are NOT one of these stay in their own file, under their own name: the difference
-- is written there.
local ADDON, ns = ...

local Values = {}
ns.Values = Values
ns.modules = ns.modules or {}
ns.modules.Values = Values

local Safe = LibStub("AzerothLib-Safe-1.0")
local type, pairs, tostring = type, pairs, tostring
local mathFloor, mathMax, mathMin, huge, tsort, concat = math.floor, math.max, math.min, math.huge, table.sort, table.concat

-- Whether v is a number that is neither NaN nor infinite. Negative numbers and fractions are; a number as text is not.
local function finite(v) return type(v) == "number" and v == v and v > -huge and v < huge end
Values.Finite = finite

-- Whether v is a whole number >= 0, as a timestamp or a day is. A boolean answer: it does not refuse a secret value.
function Values.IsEpoch(v) return finite(v) and v >= 0 and v == mathFloor(v) end

-- v when it is a whole number >= 0 that can be read, else nil. It refuses a secret value.
function Values.WholeOrNil(v)
	if Safe.IsSecret(v) or not finite(v) or v < 0 or v ~= mathFloor(v) then return nil end
	return v
end

-- v when it is a whole number >= 1 that can be read, else nil: an id. It refuses a secret value.
function Values.PositiveWholeOrNil(v)
	if Safe.IsSecret(v) or not finite(v) or v < 1 or v ~= mathFloor(v) then return nil end
	return v
end

-- A deep copy of plain data: the values are copied, the keys are not, no metatable. A table met twice is copied twice, and
-- one that holds itself overflows the stack. Config.Copy is the other one: it copes with both and copies the keys.
local function copy(value)
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in pairs(value) do out[k] = copy(v) end
	return out
end
Values.Copy = copy

-- The keys of a table in order, in a new list. Keys that cannot be compared with each other raise.
function Values.SortedKeys(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	tsort(keys)
	return keys
end

-- The same for a table of thousands of texts, one sort of which would be seen: `piece` keys at a time. After each piece it calls
-- `pause`, which may give the frame back to the game; when that answers true the keys are worth nothing any more, and it stops
-- and returns nil. The keys are read at the start, in one go: a table that may get new ones cannot be walked in pieces.
function Values.SortedKeysInPieces(t, piece, pause)
	local keys, count = {}, 0
	for key in pairs(t) do
		count = count + 1
		keys[count] = key
	end
	local runs = {}
	for first = 1, mathMax(count, 1), piece do
		local run = {}
		for i = first, mathMin(first + piece - 1, count) do run[#run + 1] = keys[i] end
		tsort(run)
		runs[#runs + 1] = run
		if pause() then return nil end
	end
	while #runs > 1 do
		local merged = {}
		for i = 1, #runs, 2 do
			local a, b = runs[i], runs[i + 1]
			if b then
				local out, x, y = {}, 1, 1
				for n = 1, #a + #b do
					if b[y] == nil or (a[x] ~= nil and a[x] < b[y]) then out[n], x = a[x], x + 1
					else out[n], y = b[y], y + 1 end
					if n % piece == 0 and pause() then return nil end
				end
				a = out
			end
			merged[#merged + 1] = a
		end
		runs = merged
	end
	return runs[1]
end

-- How many entries a table has. Anything that is not a table raises.
function Values.Entries(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

-- The same, and 0 for anything that is not a table: for saved data, that may be missing or damaged.
function Values.EntriesOrZero(t)
	local n = 0
	if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
	return n
end

-- One more under `name` in a list of counters. A name that is nil or NaN raises.
function Values.Tally(list, name) list[name] = (list[name] or 0) + 1 end

-- The counters as "A 3, B 1", in alphabetical order; "none" for an empty table. The numbers are written with %d: a
-- fraction loses its part. Attestation writes its own counters as they are.
function Values.Tallies(list)
	local parts = {}
	for name, n in pairs(list) do parts[#parts + 1] = ("%s %d"):format(name, n) end
	tsort(parts)
	return parts[1] and concat(parts, ", ") or "none"
end

-- t[name], after putting an empty table there when it holds anything else: it writes into t.
function Values.Subtable(t, name)
	if type(t[name]) ~= "table" then t[name] = {} end
	return t[name]
end

-- The parts of a path as "char.settings.window", in a new list. An empty part is skipped.
function Values.PathParts(path)
	local parts = {}
	for part in tostring(path):gmatch("[^.]+") do parts[#parts + 1] = part end
	return parts
end

-- The table that holds the last of `parts` and that last part, going down from `root` by the parts from number `from` on.
-- nil when a table on the way is missing or is not one. It makes nothing.
function Values.ParentOf(root, parts, from)
	local node = root
	for i = from, #parts - 1 do
		node = node[parts[i]]
		if type(node) ~= "table" then return nil end
	end
	return node, parts[#parts]
end
