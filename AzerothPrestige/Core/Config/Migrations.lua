-- Config, the migrations (SPEC-04 §10.6): one function for each schema, with its number, and what runs those a table
-- needs, in order, on a copy. Pure (S.5, tools/check_layers.py): a migration changes only the table it is given. A new schema adds its
-- function here and its number in Core/Config/Rules.lua; a migration that was released is never edited.
local ADDON, ns = ...
local Config = ns.Config

local type, pairs, ipairs, pcall, tostring = type, pairs, ipairs, pcall, tostring
local huge, mathMax, mathMin = math.huge, math.max, math.min
local copyGraph, isFinite = Config.Copy, ns.Values.Finite

-- Schema 2 (M2.11, map redone by M2.12): the ladder of 22 tiers x 4 divisions (88 steps, +6% per step, v0.1.0)
-- became 26 material ranks x 4 divisions (104 steps, SPEC-02 §6.3). PEAK_MAP_2[old step] is the lowest step of the
-- M2.12 ladder whose threshold is at least the old one, and never a lower index (the old Dragonite I, 263 460 PP,
-- is Orichalcum IV, 266 400), so no peak asks less than before. The Global peak keeps its step: the M2.12 Global
-- ladder is x 8 where the old one was x 4, so every step asks at least as much. Frozen here, never read from
-- Data/Ladder.lua (a migration uses no other module); Tests/test_config.lua checks it against both ladders.
-- Data saved under the Q31 ladder of M2.11 (schema 2, development builds only) needs no step: it has the same 104
-- steps, and M2.12 only raised their thresholds (from Iron I on, SPEC-04 §10.6 point 9).
Config.PEAK_MAP_2 = {
	1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 19, 20, 21, 22, 23, 24, 25, 27, 28, 29, 30, 31, 33, 34,
	35, 36, 37, 38, 40, 41, 42, 43, 44, 45, 46, 48, 49, 50, 51, 52, 53, 54, 55, 56, 58, 59, 60, 61, 62, 63, 64, 65,
	66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92,
	92, 93,
}

-- An old peak on the new ladder: a whole step 1..88 goes through PEAK_MAP_2 (a fraction is rounded up first); a value
-- above 88 stays as it is (Sanitize clamps it); anything that is not a finite number is left to Sanitize. The Global
-- peak (key GP) stays as it is.
local function mapPeak(v, key)
	if key == "GP" then return v end
	if type(v) ~= "number" or v ~= v or v == huge or v == -huge then return v end
	local old = mathMin(mathMax(math.ceil(v), 1), #Config.PEAK_MAP_2)
	return mathMax(Config.PEAK_MAP_2[old], v)
end

-- Migrations (SPEC-04 §10.6): Config.migrations[scope][n](db, now, damaged) brings a table from schema n - 1 to n. Each
-- step is pure (no game API, no other module, the time only as the argument) and idempotent. `damaged` = the saved schema
-- cannot be read: the data may be of any schema, so a step leaves what may be new already. Schema 1 is the first one: data
-- without a schema counts as 0 and only needs the defaults and the validation, so step 1 changes nothing. Step 2
-- (M2.11) moves the peaks to the ladder of 104 steps; points, ledger and one-time keys stay as they are, and the
-- recompute at login gives the same points (SPEC-04 §10.6 points 6 and 9).
Config.migrations = {
	account = { [1] = function(db, now) end, [2] = function(db, now) end },
	char = {
		[1] = function(db, now) end,
		[2] = function(db, now, damaged)
			-- The step marks its own result, so a second run changes nothing (idempotent): the runner sets 2 as well.
			if db.schema == 2 then return end
			-- With a damaged schema the peaks may be on the new ladder: moved again they would be ranks nobody earned. They
			-- stay, and the recompute at login raises them to the rank of the points.
			if type(db.peak) == "table" and not damaged then
				for k, v in pairs(db.peak) do db.peak[k] = mapPeak(v, k) end
			end
			db.schema = 2
		end,
	},
}

-- The first value a migration lowered (points, peak, oneTime: never lowered, SPEC-04 §10.6 point 6), or nil.
function Config.Lowered(before, after)
	if type(before) ~= "table" then return nil end
	if type(after) ~= "table" then return "the whole table" end
	for _, field in ipairs({ "points", "peak" }) do
		local old, new = before[field], after[field]
		if type(old) == "table" then
			for k, v in pairs(old) do
				local w = type(new) == "table" and new[k] or nil
				if isFinite(v) and not (isFinite(w) and w >= v) then return field .. "." .. tostring(k) end
			end
		end
	end
	if type(before.oneTime) == "table" then
		for k in pairs(before.oneTime) do
			if type(after.oneTime) ~= "table" or after.oneTime[k] == nil then return "oneTime" end
		end
	end
	return nil
end

-- Runs the steps from + 1 .. target on `db` (a copy); `damaged` as above. Returns true, or false and the reason.
local function migrate(scope, db, from, target, now, damaged)
	local steps = Config.migrations[scope] or {}
	local before = scope == "char" and copyGraph(db) or nil
	for n = from + 1, target do
		local step = steps[n]
		if type(step) ~= "function" then return false, "step " .. n .. " is missing" end
		local ok, err = pcall(step, db, now, damaged)
		if not ok then return false, "step " .. n .. " failed: " .. tostring(err):sub(1, 100) end
		db.schema = n
	end
	local lowered = before and Config.Lowered(before, db)
	if lowered then return false, "it lowered " .. lowered end
	return true
end
Config.Migrate = migrate
